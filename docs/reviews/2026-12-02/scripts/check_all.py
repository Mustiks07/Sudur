import subprocess,os,json,time,argparse
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--repo',required=True);p.add_argument('--out',required=True);a=p.parse_args();r=Path(a.repo).resolve();out=Path(a.out).resolve();(out/'logs').mkdir(parents=True,exist_ok=True);(out/'results').mkdir(exist_ok=True);env=os.environ.copy();rows=[]

def run(name,args,cwd=r):
 t=time.monotonic()
 with (out/'logs'/f'{name}.log').open('w') as f:p=subprocess.run(args,cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT)
 rows.append(dict(name=name,command=args,cwd=str(cwd),exit=p.returncode,seconds=round(time.monotonic()-t,3)));(out/'results/check-status.json').write_text(json.dumps(rows,indent=2));print(rows[-1],flush=True)
run('format',['dart','format','--output=none','--set-exit-if-changed','.'])
run('analyze',['flutter','analyze'])
run('dependencies',['bash','tools/check_deps.sh'])
for d in sorted(list((r/'packages').iterdir())+list((r/'tools').iterdir())+[r/'app']):
 if not (d/'test').is_dir():continue
 flutter='sdk: flutter' in (d/'pubspec.yaml').read_text()
 run('tests-'+d.name,['flutter' if flutter else 'dart','test','--reporter','expanded'],d)
run('reference-eval',['dart','run','tools/eval/bin/eval.dart','--corpus','tools/eval/reference/corpus','--model','synthetic','--normalizer','packages/testing/fixtures/models/normalizer.abdou.json','--baseline','tools/eval/reference/report.json','--out','build/eval/reference','--ci'])

raise SystemExit(1 if any(x["exit"] for x in rows) else 0)
