import argparse,subprocess,json,os,time
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--repo',default='/workspace/Sudur-review-dec02');p.add_argument('--out',default='/workspace/review-2026-12-02');a=p.parse_args();repo=Path(a.repo);out=Path(a.out);(out/'logs').mkdir(parents=True,exist_ok=True);(out/'results').mkdir(exist_ok=True)
flutter=os.environ.get('FLUTTER','/workspace/flutter/bin/flutter');dart=os.environ.get('DART','/workspace/flutter/bin/dart');env=os.environ.copy();env['LD_LIBRARY_PATH']=os.environ.get('AUDIT_NATIVE_LIBS','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64')
commands=[('content','packages/content',[dart,'test','test/config_test.dart','--name','DEC02','--reporter','expanded']),('follow','packages/follow',[dart,'test','test/dec02_regression_test.dart','--reporter','expanded']),('app','app',[flutter,'test','test/config/dec02_overload_regression_test.dart','test/config/session_params_snapshot_test.dart','test/data/repositories/app_user_repository_test.dart','test/ui/read/view_models/release_gate_test.dart','--name','DEC02','--reporter','expanded']),('eval','tools/eval',[dart,'test','test/report_test.dart','--name','DEC02','--reporter','expanded'])]
rows=[]
for label,cwd,cmd in commands:
 t=time.monotonic()
 with (out/'logs'/f'dec02-{label}.log').open('w') as log:r=subprocess.run(cmd,cwd=repo/cwd,env=env,stdout=log,stderr=subprocess.STDOUT)
 rows.append(dict(label=label,command=cmd,exit=r.returncode,seconds=round(time.monotonic()-t,3)));print(rows[-1],flush=True)
(out/'results/new-regression-status.json').write_text(json.dumps(rows,indent=2))
raise SystemExit(1 if any(x['exit'] for x in rows) else 0)
