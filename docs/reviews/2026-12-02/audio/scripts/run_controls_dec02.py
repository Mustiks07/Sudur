#!/usr/bin/env python3
"""Serial controls: do not run any competing inference during this script."""
import os,json,subprocess,time
from pathlib import Path
root=Path(__file__).resolve().parent.parent;repo=Path(os.environ['AUDIT_REPO']);dart=os.environ['AUDIT_DART'];rows=[]
for model in ['small','tiny']:
 for pause,partial in [(300,500),(500,1000),(700,500)]:
  for mode in ['performance','realtime']:
   name=f'control-{model}-p{pause}-i{partial}-{mode}';cfg=json.loads((root/'scripts'/f'{mode}-{model}.json').read_text());cfg.update(pauseMs=pause,partialMs=partial,vadMinSilenceMs=10,output=str(root/'results'/f'{name}.jsonl'));(root/'scripts'/f'{name}.json').write_text(json.dumps(cfg,indent=2));start=time.monotonic()
   with (root/'logs'/f'{name}.log').open('w') as log:
    child=subprocess.Popen([dart,'run','packages/audio_capture/tool/audio_audit.dart',str(root/'scripts'/f'{name}.json')],cwd=repo,stdout=log,stderr=subprocess.STDOUT);_,status,usage=os.wait4(child.pid,0);code=os.waitstatus_to_exitcode(status)
   rows.append(dict(config=name,model=model,pauseMs=pause,partialMs=partial,mode=mode,exit=code,wallSeconds=time.monotonic()-start,maxRssKiB=usage.ru_maxrss,userSeconds=usage.ru_utime,systemSeconds=usage.ru_stime));(root/'results/control-status.json').write_text(json.dumps(rows,indent=2));print(rows[-1],flush=True)
   if code:raise SystemExit(code)
