#!/usr/bin/env python3
"""Run only after the original serial controls have completed. No concurrency."""
import os,json,subprocess,time
from pathlib import Path
root=Path(__file__).resolve().parent.parent;repo=Path(os.environ.get('AUDIT_REPO','/workspace/Sudur-audio-dec01'));dart=os.environ.get('AUDIT_DART','/workspace/flutter/bin/dart');env=dict(os.environ,LD_LIBRARY_PATH=os.environ.get('AUDIT_NATIVE_LIBS',os.environ.get('LD_LIBRARY_PATH','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64')))
status=json.loads((root/'results/serial-run-status.json').read_text());assert len(status)==6 and all(r['exitCode']==0 for r in status)
rows=[]
for model in ['small','tiny']:
 for pause,partial in [(500,1000),(700,500)]:
  for mode in ['performance','realtime']:
   name=f'candidate-{model}-p{pause}-i{partial}-{mode}';cfg=json.loads((root/'scripts'/f'{mode}-{model}.json').read_text());cfg.update(pauseMs=pause,partialMs=partial,vadMinSilenceMs=10,output=str(root/'results'/f'{name}.jsonl'));path=root/'scripts'/f'{name}.json';path.write_text(json.dumps(cfg,indent=2));t=time.monotonic()
   with (root/'logs'/f'{name}.log').open('w') as f:
    child=subprocess.Popen([dart,'run','packages/audio_capture/tool/audio_audit.dart',str(path)],cwd=repo,env=env,stdout=f,stderr=subprocess.STDOUT);_,st,usage=os.wait4(child.pid,0);code=os.waitstatus_to_exitcode(st)
   row=dict(config=name,model=model,pauseMs=pause,partialMs=partial,mode=mode,exit=code,wallSeconds=time.monotonic()-t,maxRssKiB=usage.ru_maxrss,userSeconds=usage.ru_utime,systemSeconds=usage.ru_stime);rows.append(row);print(row,flush=True);(root/'results/candidate-run-status.json').write_text(json.dumps(rows,indent=2))
   if code:raise SystemExit(code)
