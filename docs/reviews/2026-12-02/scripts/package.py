#!/usr/bin/env python3
"""Curated text-only delivery; inputs remain private. No network operations."""
import json,shutil,re,hashlib,zipfile,csv
from pathlib import Path
root=Path(__file__).resolve().parent.parent;audio=Path('/workspace/audio-rerun-2026-12-02');old=Path('/workspace/audio-rerun-2026-12-01');dest=Path('/workspace/Sudur-review-2026-12-02-package')
if dest.exists():shutil.rmtree(dest)
dest.mkdir()
def copy(src,rel):
 target=dest/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,target)
def write(rel,data):
 target=dest/rel;target.parent.mkdir(parents=True,exist_ok=True);target.write_text(data)
for name in ['REPORT.ru.md','FINDINGS.md','CLOSURE-MATRIX.md','CODE-VERDICTS.md','ADR-REVIEW.md','TASKS.md','AUDIO-REPORT.md','REPRODUCE.md','START-HERE.md']:copy(root/name,name)
for folder in ['patches','integration','evidence','results']:
 for p in (root/folder).rglob('*'):
  if p.is_file():copy(p,p.relative_to(root))
for name in ['integrate.py','run_regressions.py','compare_tests.py','check_all.py','producer_consumer_test.dart','package.py']:copy(root/'scripts'/name,Path('scripts')/name)
logs=['analyze.log','analyze-with-regressions.log','dependencies.log','format.log','format-after-merge.log','format-with-regressions.log','flutter-doctor.log','new-regression-run.log','original-test-comparison.log','producer-consumer.log','integration-reproduction.log','native-asr.log','native-audio.log','reference-eval.log','pub-get.log','audio-pub-get.log','resolve-33.log']
logs += [p.name for pattern in ['tests-*.log','merge-*.log','dec02-*.log'] for p in (root/'logs').glob(pattern)]
for name in sorted(set(logs)):copy(root/'logs'/name,Path('logs')/name)
for name in ['heads.json','ci-jobs.json']:copy(root/'inputs'/name,Path('inputs')/name)
for pattern in ['pr*.md','000*.md']:
 for p in (root/'inputs').glob(pattern):copy(p,Path('inputs')/p.name)
# Only executed configs and the base configs used by reproduction.
names=json.loads((audio/'evidence/planned-batches.json').read_text())+[x['config'] for x in json.loads((audio/'results/control-status.json').read_text())]
config_names=set(names+[f'{stem}-{m}' for stem in ['pipeline','performance','realtime'] for m in ['small','tiny']])
scripts=['audio_audit.dart','requirements.txt','reproduce.py','run_dec02.py','run_controls_dec02.py','validate_outputs.py','analyze_round3.py','summarize.py','prepare_corpus.py','prepare_extra.py','make_experiments.py','make_extra_experiments.py','prepare_donor_controls.py','prepare_long_robustness.py']
for name in scripts:copy(audio/'scripts'/name,Path('audio/scripts')/name)
for name in sorted(config_names):copy(audio/'scripts'/f'{name}.json',Path('audio/scripts')/f'{name}.json')
for p in (audio/'evidence').iterdir():
 if p.is_file():copy(p,Path('audio/evidence')/p.name)
for name in sorted(set(names+['analysis-round3','validation','finish-rerun','accuracy-retry'])):
 p=audio/'logs'/f'{name}.log'
 if p.exists():copy(p,Path('audio/logs')/p.name)
# Preserve private initial transport failure separately as an explained excerpt,
# no recognizer payload. Final batch logs are the authoritative status.
write('audio/logs/TRANSPORT-NOTE.txt','The original isolated-ayah harness sent >8 s in one acceptAudio and hit the new queue bound. It was changed only to bounded chunks with drain. Final reruns succeeded; 906/906 final evidence records match Dec01. Initial failed runs are not included as final application failures. The environment restarted once; completed case ids were verified before resuming.\n')
for p in (audio/'results').glob('round3-*.csv'):copy(p,Path('audio/results')/p.name)
copy(audio/'results/validated-runs.csv','audio/results/validated-runs.csv')
for name in ['run-status.json','control-status.json','validation.json']:copy(audio/'results'/name,Path('audio/results')/name)
for p in (audio/'analysis').rglob('*.csv'):copy(p,Path('audio/analysis')/p.relative_to(audio/'analysis'))
# Frozen recipes are ground truth. Remove even canonical token hashes, retaining
# only keys, edit recipes, source/file checksums and numeric alignment bounds.
def strip_hash_tokens(v):
 if isinstance(v,dict):return {k:strip_hash_tokens(x) for k,x in v.items() if k not in ['targetHash','donorHash']}
 if isinstance(v,list):return [strip_hash_tokens(x) for x in v]
 return v
input_names={Path(json.loads((audio/'scripts'/f'{n}.json').read_text())['input']).name for n in config_names}
input_names.update(['sources.json','extra-sources.json','extra-plan.json'])
for name in sorted(input_names):
 p=audio/'results'/name
 if not p.exists():p=old/'results'/name
 if p.exists():write(Path('audio/frozen-inputs')/name,json.dumps(strip_hash_tokens(json.loads(p.read_text())),ensure_ascii=False,indent=2)+'\n')
for name in names:
 p=audio/'results'/f'{name}.jsonl';rows=[]
 for line in p.read_text().splitlines():
  r=json.loads(line);safe={k:r[k] for k in ['id','reciter','surah','condition','mode','durationMs','expectedKeys','events','segments','quality','finished','errors','decodeMs','wallMs'] if k in r};safe['traceRedaction']='ASR hypotheses, tokens, recognized hashes and alignments omitted'
  if 'asr' in r:safe['asrTiming']=[{k:v for k,v in a.items() if k in ['segment','final','audioStartMs','audioEndMs','inputMs','decodeMs','simulatedReadyMs','wallDeliveryMs']} for a in r['asr']]
  if 'exact' in r:safe['isolatedExact']=r['exact']
  rows.append(json.dumps(safe,ensure_ascii=False))
 write(Path('audio/traces')/p.name,'\n'.join(rows)+'\n')
for name in ['clean.csv','edited-cases.csv','i2.csv','robustness.csv','factor.csv','factor-cases.csv','performance.csv','realtime.csv','candidate-controls.csv','exploratory-person-ci.csv','edited-person-ci.csv']:
 p=old/'results'/name
 if p.exists():copy(p,Path('audio/previous-2026-12-01')/name)
# Fail closed on binary/private artifacts. Unicode escapes in JSON are decoded
# recursively too, not only scanned as literal source bytes.
arabic=re.compile('[\u0600-\u06ff\u0750-\u077f\u0870-\u08ff\ufb50-\ufdff\ufe70-\ufeff\U00010ec0-\U00010eff\U0001ee00-\U0001eeff]')
secret=re.compile(r'(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)')
for p in dest.rglob('*'):
 if not p.is_file():continue
 if p.suffix.lower() in ['.wav','.mp3','.m4a','.flac','.aac','.ogg','.onnx','.bin','.sqlite','.db','.bundle','.zip','.tar','.gz','.pyc']:raise RuntimeError('Forbidden artifact '+str(p))
 s=p.read_text()
 if arabic.search(s):raise RuntimeError('Arabic characters in '+str(p))
 if secret.search(s):raise RuntimeError('Secret-like content in '+str(p))
 def inspect(v,trace=False):
  if isinstance(v,str):
   if arabic.search(v):raise RuntimeError('Encoded Arabic in '+str(p))
  elif isinstance(v,dict):
   for k,x in v.items():
    if trace and k in ['heardText','recognizedText','text','tokens','heard','hypothesis','asr','hash','targetHash','donorHash','canonicalText']:raise RuntimeError(f'Private trace field {k} in {p}')
    inspect(k,trace);inspect(x,trace)
  elif isinstance(v,list):
   for x in v:inspect(x,trace)
 if p.suffix=='.json':inspect(json.loads(s))
 elif p.suffix=='.jsonl':
  for line in s.splitlines():inspect(json.loads(line),True)
write('PACKAGE-CHECK.txt','All delivered files decode as UTF-8 text.\nNo audio/model/database/archive payloads.\nNo Arabic characters, including decoded JSON strings.\nNo private-key/access-token patterns found.\nPublic traces exclude hypotheses, token strings, recognized hashes and alignments.\nGround-truth token hashes also removed from frozen recipes.\nMANIFEST.sha256 covers every file except itself, including this check report.\nAll ZIP members verified against the manifest after creation.\n')
manifest={str(p.relative_to(dest)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(dest.rglob('*')) if p.is_file()}
write('MANIFEST.sha256',''.join(f'{sha}  {name}\n' for name,sha in manifest.items()))
zpath=Path('/workspace/Sudur-review-2026-12-02.zip')
with zipfile.ZipFile(zpath,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for p in sorted(dest.rglob('*')):
  if p.is_file():z.write(p,Path(dest.name)/p.relative_to(dest))
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 for name,sha in manifest.items():assert hashlib.sha256(z.read(dest.name+'/'+name)).hexdigest()==sha,name
sha=hashlib.sha256(zpath.read_bytes()).hexdigest();zpath.with_suffix('.zip.sha256').write_text(f'{sha}  {zpath.name}\n')
# This is the cloud user's Downloads, not a mounted folder on the owner's PC.
downloads=Path('/home/agent/Downloads');downloads.mkdir(exist_ok=True)
for p in [zpath,zpath.with_suffix('.zip.sha256')]:shutil.copy2(p,downloads/p.name)
print(json.dumps(dict(path=str(zpath),cloudDownloads=str(downloads/zpath.name),bytes=zpath.stat().st_size,sha256=sha,files=len(manifest)+1),indent=2))
