#!/usr/bin/env python3
"""Linux reproduction. Never uploads audio or modifies production source files."""
import argparse,hashlib,json,os,shutil,subprocess,sys,urllib.parse,platform
from pathlib import Path
P=argparse.ArgumentParser();P.add_argument('--repo',required=True);P.add_argument('--output',required=True);P.add_argument('--private',required=True);P.add_argument('--flutter',required=True);args=P.parse_args()
archive=Path(__file__).resolve().parent.parent;repo=Path(args.repo).resolve();out=Path(args.output).resolve();private=Path(args.private).resolve();flutter=Path(args.flutter).resolve();dart=flutter.parent/'dart'
if out==archive or (out/'results').exists():raise SystemExit('Use a fresh output directory, not the delivered archive or an existing run.')
sha=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip()
if sha!='c7a8b5b8d25abb80b6e3021bdb76584203805df0':raise SystemExit('Check out the reviewed commit from combined.bundle first.')
for p in [out/'scripts',out/'results',out/'logs',out/'evidence',private/'models',private/'eval']:p.mkdir(parents=True,exist_ok=True)
for source in (archive/'scripts').glob('*.py'):shutil.copy2(source,out/'scripts'/source.name)
shutil.copy2(archive/'scripts/audio_audit.dart',repo/'packages/audio_capture/tool/audio_audit.dart')
shutil.copy2(archive/'FINDINGS.md',out/'FINDINGS.md')
env=os.environ.copy();env.update(AUDIT_ROOT=str(out),AUDIT_PRIVATE=str(private),AUDIT_REPO=str(repo),AUDIT_DART=str(dart),SUDUR_ASR_CACHE_ROOT=str(private/'models'),SUDUR_ASR_EVAL_DIR=str(private/'eval'))
def cmd(command,log,cwd=repo,expected=0):
 with (out/'logs'/log).open('w') as f:r=subprocess.run(list(map(str,command)),cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT)
 if r.returncode!=expected:raise RuntimeError(f'{log}: exit {r.returncode}, expected {expected}')
 print(log,flush=True)
def py(name):cmd([sys.executable,out/'scripts'/name],name+'.log')
cmd([flutter,'pub','get','--enforce-lockfile'],'pub-get.log')
(out/'evidence/host.json').write_text(json.dumps({'platform':platform.platform(),'machine':platform.machine(),'python':platform.python_version(),'cpu_count':os.cpu_count(),'affinity_count':len(os.sched_getaffinity(0)),'lscpu':subprocess.check_output(['lscpu','-J'],text=True)},indent=2))
(out/'evidence/flutter-version.txt').write_text(subprocess.check_output([str(flutter),'--version'],text=True,env=env))
(out/'evidence/ffmpeg-version.txt').write_text(subprocess.check_output(['ffmpeg','-version'],text=True))
(out/'evidence/reviewed-commit.txt').write_text(sha+'\n')

config=json.loads((repo/'.dart_tool/package_config.json').read_text());package=next(x for x in config['packages'] if x['name']=='sherpa_onnx_linux');uri=urllib.parse.urlparse(package['rootUri']);native=Path(urllib.parse.unquote(uri.path)) if uri.scheme=='file' else (repo/'.dart_tool'/package['rootUri']).resolve();native=native/'linux/x64'
if not (native/'libsherpa-onnx-c-api.so').exists():raise RuntimeError(f'Native library missing in {native}')
env['AUDIT_NATIVE_LIBS']=str(native)+(':'+env['LD_LIBRARY_PATH'] if env.get('LD_LIBRARY_PATH') else '');env['LD_LIBRARY_PATH']=env['AUDIT_NATIVE_LIBS']
modelHashes={'small':'88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0','tiny':'58de6db034bb4f6516b3bc1c68e7a0ac4e77abffe603a550ee87b39dcd0c7ac6'}
for model in ['small','tiny']:
 (private/'eval'/f'{model}.json').write_text(json.dumps(dict(status='notEvaluated',stage='prototype',reason='Audit reproduction only; not a human quality acceptance.',groups={})))
 target=private/'models'/f'quran-asr-{model}'
 if not target.exists():cmd(['bash',repo/'packages/asr_sherpa/tool/download_models.sh',model],f'download-{model}.log')
 if hashlib.sha256((target/'model.int8.onnx').read_bytes()).hexdigest()!=modelHashes[model]:raise RuntimeError('Pinned model SHA mismatch')
vad=private/'models/silero_vad.onnx'
if not vad.exists():
 cached=repo/'third_party_cache/audio_capture/silero_vad.onnx'
 if not cached.exists():cmd(['bash',repo/'packages/audio_capture/tool/download_silero_vad.sh'],'download-vad.log')
 shutil.copy2(cached,vad)
if hashlib.sha256(vad.read_bytes()).hexdigest()!='9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6':raise RuntimeError('Pinned VAD SHA mismatch')
replacements=[('/workspace/review-models/quran-asr-tiny',str(private/'models/quran-asr-tiny')),('/workspace/review-models/silero_vad.onnx',str(vad)),('/workspace/audio-audit-private',str(private)),('/workspace/Sudur-audio-audit',str(repo)),('/workspace/audio-audit',str(out))]
def relocate(value):
 if isinstance(value,str):
  for old,new in replacements:value=value.replace(old,new)
  return value
 if isinstance(value,list):return [relocate(x) for x in value]
 if isinstance(value,dict):return {k:relocate(v) for k,v in value.items()}
 return value
for f in (archive/'scripts').glob('*.json'):(out/'scripts'/f.name).write_text(json.dumps(relocate(json.loads(f.read_text())),indent=2))
def run(name):cmd([dart,'run','packages/audio_capture/tool/audio_audit.dart',out/'scripts'/f'{name}.json'],f'{name}.log')
py('prepare_corpus.py')
for model in ['small','tiny']:
 run(f'ayah-{model}');run(f'pipeline-{model}')
py('prepare_extra.py')
for model in ['small','tiny']:run(f'extra-baseline-{model}')
for filename in ['sources.json','extra-sources.json']:
 expected={(r['reciter'],r['surah'],r['ayah']):(r['source_sha256'],r['wav_sha256']) for r in json.loads((archive/'results'/filename).read_text())}
 actual={(r['reciter'],r['surah'],r['ayah']):(r['source_sha256'],r['wav_sha256']) for r in json.loads((out/'results'/filename).read_text())}
 if expected!=actual:raise RuntimeError(f'{filename}: EveryAyah source or selection changed; do not compare as the same dataset')
for name in ['make_experiments.py','make_extra_experiments.py','prepare_donor_controls.py','prepare_long_robustness.py']:py(name)
cases=[c for c in json.loads((out/'results/experiments.json').read_text()) if '-robust-' in c['id']]+json.loads((out/'results/long-robustness.json').read_text());(out/'results/robustness-input.json').write_text(json.dumps(cases,indent=2))
for model in ['small','tiny']:
 for prefix in ['experiments-ayah','experiments-pipeline','extra-ayah','extra-pipeline','donor-controls','long-robustness','robustness-ayah','oracle']:run(f'{prefix}-{model}')
for configfile in sorted((out/'scripts').glob('sweep-*.json')):run(configfile.stem)
for name in ['silence100','threshold03']:run('vad-study-'+name)
py('run_serial_measurements.py')
for name in ['summarize.py','attribute_losses.py','edited_bootstrap.py','normalization_census.py','performance_summary.py','vad_summary.py','build_report.py']:py(name)
# Test additions are optional: apply regressions/audio-audit.patch first.
for package in ['packages/follow','packages/session','tools/eval','app']:
 test='test/ui/read/view_models/audio_audit_regression_test.dart' if package=='app' else 'test/audio_audit_regression_test.dart'
 if (repo/package/test).exists():cmd([flutter if package=='app' else dart,'test',test,'--reporter','expanded'],f'regression-{Path(package).name}.log',cwd=repo/package,expected=1)
print('Done. Audio and models are private. No upload or git push was performed.')
