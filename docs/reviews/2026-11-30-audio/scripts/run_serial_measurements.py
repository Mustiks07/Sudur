#!/usr/bin/env python3
import os
"""Wait for audit accuracy workers, then measure without competing audit inference."""
import json,os,subprocess,time,resource
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));repo=Path(os.environ.get('AUDIT_REPO', '/workspace/Sudur-audio-audit'))
def others():
 found=[]
 for path in Path('/proc').glob('[0-9]*/cmdline'):
  try:cmd=path.read_bytes().split(b'\0')
  except (FileNotFoundError,PermissionError,ProcessLookupError):continue
  if cmd and cmd[0].endswith(b'/dartvm') and any(b'audio_audit.dart' in c for c in cmd):found.append(int(path.parent.name))
 return found
quiet=0
while quiet<3:
 time.sleep(2);quiet=quiet+1 if not others() else 0
print('No competing audit inference; serial benchmark starts',flush=True)
env=os.environ.copy();env['LD_LIBRARY_PATH']=os.environ.get('AUDIT_NATIVE_LIBS','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64')
summary=[]
for model in ['small','tiny']:
 for mode in ['performance','serial','realtime']:
  cfg=root/'scripts'/f'{mode}-{model}.json';start=time.monotonic()
  with (root/'logs'/f'{mode}-{model}.log').open('w') as log:
   proc=subprocess.Popen([os.environ.get('AUDIT_DART', '/workspace/flutter/bin/dart'),'run','packages/audio_capture/tool/audio_audit.dart',str(cfg)],cwd=repo,env=env,stdout=log,stderr=subprocess.STDOUT)
   _,status,usage=os.wait4(proc.pid,0);proc.returncode=os.waitstatus_to_exitcode(status)
  summary.append(dict(model=model,mode=mode,wallSeconds=time.monotonic()-start,exitCode=proc.returncode,maxRssKiB=usage.ru_maxrss,userSeconds=usage.ru_utime,systemSeconds=usage.ru_stime));print(summary[-1],flush=True)
  if proc.returncode:raise SystemExit(proc.returncode)
(root/'results/serial-run-status.json').write_text(json.dumps(summary,indent=2))
