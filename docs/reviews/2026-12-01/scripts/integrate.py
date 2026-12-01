#!/usr/bin/env python3
"""Local review assembly; no push. Source must contain the pinned PR objects."""
import argparse,json,subprocess,shutil
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--source',required=True);p.add_argument('--destination',required=True);a=p.parse_args()
root=Path(__file__).resolve().parent.parent;manifest=json.loads((root/'integration/manifest.json').read_text());dest=Path(a.destination).resolve()
if dest.exists():raise SystemExit('Destination must not exist')
subprocess.run(['git','clone','--shared','--no-checkout',str(Path(a.source).resolve()),str(dest)],check=True)
def git(*args,check=True):return subprocess.run(['git',*args],cwd=dest,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,check=check)
git('checkout','--detach',manifest['main'])
for step in manifest['steps']:
 sha=step['sha'];git('cat-file','-e',sha+'^{commit}')
 result=git('-c','user.name=Local Reviewer','-c','user.email=local-review@example.invalid','merge','--no-ff','--no-commit',sha,check=False)
 conflicts=set(git('diff','--name-only','--diff-filter=U').stdout.splitlines())
 if conflicts!=set(step['resolvedPaths']):raise RuntimeError(f'Unexpected conflicts at PR {step["pr"]}: {conflicts}\n{result.stdout}')
 if result.returncode and not conflicts:raise RuntimeError(result.stdout)
 for rel in step['resolvedPaths']:shutil.copyfile(root/'integration'/f'pr{step["pr"]}'/rel,dest/rel);git('add','--',rel)
 tree=git('write-tree').stdout.strip()
 if tree!=step['tree']:raise RuntimeError(f'Tree mismatch at PR {step["pr"]}: {tree}')
 git('-c','user.name=Local Reviewer','-c','user.email=local-review@example.invalid','commit','-m',f'Local review integration PR {step["pr"]}')
 print(f'PR {step["pr"]}: tree {tree}',flush=True)
assert git('rev-parse','HEAD^{tree}').stdout.strip()==manifest['tree']
print('Exact reviewed tree reproduced. Merge commit SHA may differ (local timestamps). No remote write.')
