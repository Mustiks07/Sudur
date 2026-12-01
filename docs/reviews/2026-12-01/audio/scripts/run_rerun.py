"""Repeat frozen 30-Nov cases; new output paths only. No downloads/uploads."""
import os,json,subprocess,time,concurrent.futures,hashlib,platform
from pathlib import Path
root=Path(__file__).resolve().parent.parent
repo=Path(os.environ.get('AUDIT_REPO','/workspace/Sudur-audio-dec01'))
env=dict(os.environ,LD_LIBRARY_PATH=os.environ.get('AUDIT_NATIVE_LIBS',os.environ.get('LD_LIBRARY_PATH','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64')))
dart=os.environ.get('AUDIT_DART','/workspace/flutter/bin/dart')
for model,h in [('small','88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0'),('tiny','58de6db034bb4f6516b3bc1c68e7a0ac4e77abffe603a550ee87b39dcd0c7ac6')]:
 c=json.loads((root/'scripts'/f'pipeline-{model}.json').read_text())
 assert hashlib.sha256((Path(c['model'])/'model.int8.onnx').read_bytes()).hexdigest()==h
 for pause in [300,500,700]:
  for partial in [500,1000]:
   for silence in [10,100]:
    name=f'factor-{model}-p{pause}-i{partial}-s{silence}'
    (root/'scripts'/f'{name}.json').write_text(json.dumps(dict(c,pauseMs=pause,partialMs=partial,vadMinSilenceMs=silence,output=str(root/'results'/f'{name}.jsonl')),indent=2))
inputs={}
for f in (root/'results').glob('*.json'):
 try:data=json.loads(f.read_text())
 except Exception:continue
 if isinstance(data,list):
  for r in data:
   if isinstance(r,dict) and isinstance(r.get('wav'),str):
    p=Path(r['wav']);inputs[str(p)]=hashlib.sha256(p.read_bytes()).hexdigest()
(root/'evidence/frozen-input-sha256.json').write_text(json.dumps(inputs,indent=2))
(root/'evidence/host.json').write_text(json.dumps(dict(platform=platform.platform(),cpuQuota=Path('/sys/fs/cgroup/cpu.max').read_text().strip(),cpuAffinity=len(os.sched_getaffinity(0)),repo=str(repo),head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip()),indent=2))
names=[]
for prefix in ['ayah','pipeline','extra-baseline','experiments-ayah','experiments-pipeline','extra-ayah','extra-pipeline','donor-controls','long-robustness','robustness-ayah','oracle']:
 for m in ['small','tiny']:names.append(prefix+'-'+m)
names += [p.stem for p in sorted((root/'scripts').glob('sweep-*.json'))]
names += ['vad-study-silence100','vad-study-threshold03']
names += [p.stem for p in sorted((root/'scripts').glob('factor-*.json'))]
status=[]
def run(name):
 t=time.monotonic()
 with (root/'logs'/f'{name}.log').open('w') as f:
  r=subprocess.run([dart,'run','packages/audio_capture/tool/audio_audit.dart',str(root/'scripts'/f'{name}.json')],cwd=repo,env=env,stdout=f,stderr=subprocess.STDOUT)
 return dict(config=name,exit=r.returncode,wallSeconds=round(time.monotonic()-t,3))
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
 for result in pool.map(run,names):
  status.append(result);(root/'results/run-status.json').write_text(json.dumps(status,indent=2));print(result,flush=True)
if any(s['exit'] for s in status):raise SystemExit('Some acoustic batches failed; inspect logs')
# Performance and real-time controls run serially after all accuracy work.
import resource
serial=[]
for model in ['small','tiny']:
 for mode in ['performance','serial','realtime']:
  name=f'{mode}-{model}';start=time.monotonic()
  with (root/'logs'/f'{name}.log').open('w') as f:
   proc=subprocess.Popen([dart,'run','packages/audio_capture/tool/audio_audit.dart',str(root/'scripts'/f'{name}.json')],cwd=repo,env=env,stdout=f,stderr=subprocess.STDOUT)
   _,st,usage=os.wait4(proc.pid,0);code=os.waitstatus_to_exitcode(st)
  serial.append(dict(model=model,mode=mode,wallSeconds=time.monotonic()-start,exitCode=code,maxRssKiB=usage.ru_maxrss,userSeconds=usage.ru_utime,systemSeconds=usage.ru_stime))
  print(serial[-1],flush=True);(root/'results/serial-run-status.json').write_text(json.dumps(serial,indent=2))
  if code:raise SystemExit(code)
