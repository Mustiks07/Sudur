import os,json,subprocess,time,concurrent.futures,hashlib,platform
from pathlib import Path
root=Path(__file__).resolve().parent.parent;repo=Path(os.environ.get('AUDIT_REPO','/workspace/Sudur-audio-dec02'));dart=os.environ.get('AUDIT_DART','/workspace/flutter/bin/dart');env=dict(os.environ,LD_LIBRARY_PATH=os.environ.get('AUDIT_NATIVE_LIBS','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64'))
provenance={}
for model in ['small','tiny']:
 c=json.loads((root/'scripts'/f'pipeline-{model}.json').read_text())
 for f in [Path(c['model'])/'model.int8.onnx',Path(c['model'])/'tokens.txt',Path(c['vad']),Path(c['canon'])]:provenance[str(f)]=hashlib.sha256(f.read_bytes()).hexdigest()
(root/'evidence/model-canon-sha256.json').write_text(json.dumps(provenance,indent=2));(root/'evidence/host.json').write_text(json.dumps(dict(platform=platform.platform(),cpuQuota=Path('/sys/fs/cgroup/cpu.max').read_text().strip(),head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip()),indent=2))
names=json.loads((root/'evidence/planned-batches.json').read_text());status=[]
previous={x['config']:x for x in json.loads((root/'results/run-status.json').read_text())} if (root/'results/run-status.json').exists() else {}
remaining=[]
for name in names:
 c=json.loads((root/'scripts'/f'{name}.json').read_text())
 try:
  rows=[json.loads(l) for l in Path(c['output']).read_text().splitlines()]
  items=json.loads(Path(c['input']).read_text())
  expected=[str(x.get('id',f"{x['reciter']}-{x['surah']}-{x.get('ayah')}")) for x in items]
  if c.get('ids'):expected=[x for x in expected if x in c['ids']]
  assert [x['id'] for x in rows]==expected
  assert all(not x.get('errors') and (c['mode']=='ayah' or x.get('finished') is not None) for x in rows)
  status.append(previous.get(name,dict(config=name,exit=0,wallSeconds=None,recoveredAfterEnvironmentRestart=True)))
 except (AssertionError,ValueError,KeyError,FileNotFoundError):remaining.append(name)
print('Verified completed',len(status),'remaining',len(remaining),flush=True)
names=remaining
def run(name):
 start=time.monotonic()
 with (root/'logs'/f'{name}.log').open('w') as f:r=subprocess.run([dart,'run','packages/audio_capture/tool/audio_audit.dart',str(root/'scripts'/f'{name}.json')],cwd=repo,env=env,stdout=f,stderr=subprocess.STDOUT)
 return dict(config=name,exit=r.returncode,wallSeconds=round(time.monotonic()-start,3))
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
 for result in pool.map(run,names):
  status.append(result);(root/'results/run-status.json').write_text(json.dumps(status,indent=2));print(result,flush=True)
if any(s['exit'] for s in status):raise SystemExit('Some batches failed: inspect logs')
