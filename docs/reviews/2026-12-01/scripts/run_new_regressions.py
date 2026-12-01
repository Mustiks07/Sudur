import subprocess,os,json
from pathlib import Path
root=Path(os.environ.get('REVIEW_REPO','/workspace/Sudur-review-dec01'));out=Path(__file__).resolve().parent.parent
cases=[('content','packages/content','dart',['test/config_test.dart','--name','DEC01']),('follow','packages/follow','dart',['test/dec01_regression_test.dart']),('storage','packages/storage','flutter',['test/data_archive_test.dart','--name','DEC01']),('eval','tools/eval','dart',['test/dec01_regression_test.dart']),('app','app','flutter',['test/ui/read/view_models/dec01_regression_test.dart','test/ui/read/views/dec01_semantics_test.dart']),('privacy','app','flutter',['test/data/models/dec01_failure_reason_test.dart']),('repository','app','flutter',['test/data/repositories/app_user_repository_test.dart','--name','DEC01'])]
env=dict(os.environ,LD_LIBRARY_PATH=os.environ.get('LD_LIBRARY_PATH','/workspace/native-libs:/home/agent/.pub-cache/hosted/pub.dev/sherpa_onnx_linux-2.0.1/linux/x64'));rows=[]
for label,pkg,tool,args in cases:
 with (out/'logs'/f'dec01-{label}.log').open('w') as f:r=subprocess.run([str(Path(os.environ.get('REVIEW_FLUTTER_BIN','/workspace/flutter/bin'))/tool),'test',*args,'--reporter','expanded'],cwd=root/pkg,env=env,stdout=f,stderr=subprocess.STDOUT)
 rows.append(dict(label=label,exit=r.returncode));print(rows[-1],flush=True)
(out/'results/new-test-results.json').write_text(json.dumps(rows,indent=2))
