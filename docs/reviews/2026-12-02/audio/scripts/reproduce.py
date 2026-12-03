#!/usr/bin/env python3
"""Recreate frozen input locally, verify hashes, run new outputs. No upload/push."""
import argparse,hashlib,json,os,shutil,subprocess,sys,urllib.parse
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--repo',required=True);p.add_argument('--output',required=True);p.add_argument('--private',required=True);p.add_argument('--flutter',required=True);p.add_argument('--previous',help='Optional complete private Dec01 audit directory');a=p.parse_args()
archive=Path(__file__).resolve().parent.parent;repo=Path(a.repo).resolve();out=Path(a.output).resolve();private=Path(a.private).resolve();flutter=Path(a.flutter).resolve();dart=flutter.parent/'dart'
if out.exists():raise SystemExit('Use a fresh output directory')
tree=subprocess.check_output(['git','rev-parse','HEAD^{tree}'],cwd=repo,text=True).strip()
if tree!='21ce787e77867f28b657d2f88213268419be6d27':raise SystemExit('First reproduce the reviewed tree with ../scripts/integrate.py')
for folder in [out/'scripts',out/'results',out/'logs',out/'evidence',private/'models',private/'eval']:folder.mkdir(parents=True,exist_ok=True)
for f in (archive/'scripts').glob('*.py'):shutil.copy2(f,out/'scripts'/f.name)
env=dict(os.environ,AUDIT_ROOT=str(out),AUDIT_PRIVATE=str(private),AUDIT_REPO=str(repo),AUDIT_DART=str(dart),SUDUR_ASR_CACHE_ROOT=str(private/'models'),SUDUR_ASR_EVAL_DIR=str(private/'eval'))
if a.previous:env['AUDIT_PREVIOUS']=str(Path(a.previous).resolve())
def cmd(args,log,cwd=repo):
 with (out/'logs'/log).open('w') as f:r=subprocess.run(list(map(str,args)),cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT)
 if r.returncode:raise RuntimeError(f'{log}: exit {r.returncode}')
 print(log,flush=True)
def py(name):cmd([sys.executable,out/'scripts'/name],name+'.log')
cmd([flutter,'pub','get','--enforce-lockfile'],'pub-get.log')
(repo/'packages/audio_capture/tool').mkdir(exist_ok=True);shutil.copy2(archive/'scripts/audio_audit.dart',repo/'packages/audio_capture/tool/audio_audit.dart')
config=json.loads((repo/'.dart_tool/package_config.json').read_text());pkg=next(x for x in config['packages'] if x['name']=='sherpa_onnx_linux');uri=urllib.parse.urlparse(pkg['rootUri']);native=(Path(urllib.parse.unquote(uri.path)) if uri.scheme=='file' else (repo/'.dart_tool'/pkg['rootUri']).resolve())/'linux/x64'
if not (native/'libsherpa-onnx-c-api.so').exists():raise RuntimeError('Install native sherpa Linux library')
# sqlite3's development symlink may be required by Flutter/Dart packages.
env['AUDIT_NATIVE_LIBS']=str(native)+(':'+env['LD_LIBRARY_PATH'] if env.get('LD_LIBRARY_PATH') else '');env['LD_LIBRARY_PATH']=env['AUDIT_NATIVE_LIBS']
for model,sha in [('small','88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0'),('tiny','58de6db034bb4f6516b3bc1c68e7a0ac4e77abffe603a550ee87b39dcd0c7ac6')]:
 target=private/'models'/f'quran-asr-{model}';(private/'eval'/f'{model}.json').write_text(json.dumps(dict(status='notEvaluated',stage='prototype',reason='Local audit only; not release evidence',groups={})))
 if not target.exists():cmd(['bash',repo/'packages/asr_sherpa/tool/download_models.sh',model],f'download-{model}.log')
 if hashlib.sha256((target/'model.int8.onnx').read_bytes()).hexdigest()!=sha:raise RuntimeError('Pinned ASR SHA mismatch')
vad=private/'models/silero_vad.onnx'
if not vad.exists():
 cached=repo/'third_party_cache/audio_capture/silero_vad.onnx'
 if not cached.exists():cmd(['bash',repo/'packages/audio_capture/tool/download_silero_vad.sh'],'download-vad.log')
 shutil.copy2(cached,vad)
if hashlib.sha256(vad.read_bytes()).hexdigest()!='9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6':raise RuntimeError('Pinned Silero SHA mismatch')
rep=[('/workspace/Sudur-audio-dec02',str(repo)),('/workspace/audio-rerun-2026-12-02',str(out)),('/workspace/review-models/quran-asr-tiny',str(private/'models/quran-asr-tiny')),('/workspace/review-models/silero_vad.onnx',str(vad)),('/workspace/audio-audit-private',str(private)),('/workspace/Sudur-audio-dec01',str(repo)),('/workspace/Sudur-audio-audit',str(repo)),('/workspace/audio-rerun-2026-12-01',str(out)),('/workspace/audio-audit',str(out))]
def relocate(x):
 if isinstance(x,str):
  for old,new in rep:x=x.replace(old,new)
  return x
 if isinstance(x,list):return [relocate(v) for v in x]
 if isinstance(x,dict):return {k:relocate(v) for k,v in x.items()}
 return x
for f in (archive/'scripts').glob('*.json'):(out/'scripts'/f.name).write_text(json.dumps(relocate(json.loads(f.read_text())),indent=2))
def run(name):cmd([dart,'run','packages/audio_capture/tool/audio_audit.dart',out/'scripts'/f'{name}.json'],f'{name}.log')
py('prepare_corpus.py')
for model in ['small','tiny']:run(f'ayah-{model}')
py('prepare_extra.py')
for model in ['small','tiny']:run(f'extra-baseline-{model}')
for filename in ['sources.json','extra-sources.json']:
 fields=lambda rows:{(r['reciter'],r['surah'],r['ayah']):(r['source_sha256'],r['wav_sha256']) for r in rows}
 if fields(json.loads((archive/'frozen-inputs'/filename).read_text()))!=fields(json.loads((out/'results'/filename).read_text())):raise RuntimeError('Source corpus changed: '+filename)
for name in ['make_experiments.py','make_extra_experiments.py','prepare_donor_controls.py','prepare_long_robustness.py']:py(name)
cases=[c for c in json.loads((out/'results/experiments.json').read_text()) if '-robust-' in c['id']]+json.loads((out/'results/long-robustness.json').read_text());(out/'results/robustness-input.json').write_text(json.dumps(cases,indent=2))
expected=relocate(json.loads((archive/'evidence/frozen-input-sha256.json').read_text()))
# JSON object keys are paths, so relocate keys explicitly.
for filename,sha in expected.items():
 actual=Path(relocate(filename))
 if hashlib.sha256(actual.read_bytes()).hexdigest()!=sha:raise RuntimeError('Frozen PCM mismatch: '+str(actual))
print('All 477 frozen PCM inputs match; starting full replay.',flush=True)
names=[]
for model in ['small','tiny']:
 for pause,partial in [(300,500),(500,1000),(700,500)]:
  for stem in ['pipeline','experiments-pipeline','extra-pipeline','long-robustness']:names.append(f'{stem}-{model}-p{pause}-i{partial}-s10')
 for stem in ['ayah','experiments-ayah','extra-ayah','donor-controls','robustness-ayah','extra-baseline','oracle']:names.append(f'{stem}-{model}')
(out/'evidence/planned-batches.json').write_text(json.dumps(names,indent=2))
py('run_dec02.py')
py('run_controls_dec02.py')
py('validate_outputs.py')
if a.previous:py('analyze_round3.py')
print('Complete. Audio/models remain private. No upload/push. Full paired analysis requires --previous with the private Dec01 results.')
