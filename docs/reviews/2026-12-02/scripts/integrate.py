#!/usr/bin/env python3
"""Reproduce the reviewed tree locally. Never pushes or merges on GitHub."""
import argparse,json,subprocess,shutil
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--repo',required=True);p.add_argument('--out',required=True);a=p.parse_args();repo=Path(a.repo).resolve();out=Path(a.out).resolve();root=Path(__file__).resolve().parent.parent;m=json.load(open(root/'integration/manifest.json'))
def git(*args,cwd=repo,check=True):
 return subprocess.run(['git','-c','user.name=Local Reviewer','-c','user.email=local-review@example.invalid','-c','commit.gpgsign=false',*args],cwd=cwd,check=check,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
for sha in [m['main']]+[s['sha'] for s in m['steps']]:
 if git('cat-file','-e',sha+'^{commit}',check=False).returncode:git('fetch','origin',sha)
git('worktree','add','--detach',str(out),m['main'])
for s in m['steps']:
 result=git('merge','--no-ff','--no-edit',s['sha'],cwd=out,check=False)
 if result.returncode:
  conflicts=git('diff','--name-only','--diff-filter=U',cwd=out).stdout.splitlines()
  if sorted(conflicts)!=sorted(s.get('resolvedPaths',[])):raise RuntimeError(f"Unexpected conflict in PR{s['pr']}: {result.stdout}")
  for name in conflicts:shutil.copyfile(root/'integration/resolutions'/str(s['pr'])/name,out/name)
  git('add','--',*conflicts,cwd=out);git('commit','--no-edit',cwd=out)
 tree=git('rev-parse','HEAD^{tree}',cwd=out).stdout.strip()
 if tree!=s['tree']:raise RuntimeError(f"Tree mismatch after PR{s['pr']}: {tree}")
 print(s['pr'],s['sha'],tree,flush=True)
git('apply',str(root/'integration/format.patch'),cwd=out)
git('add','--','app/lib/data/models/reading_models.dart','app/lib/data/repositories/app_user_repository.dart',cwd=out)
git('commit','-m','Format local integration conflict resolutions',cwd=out)
tree=git('rev-parse','HEAD^{tree}',cwd=out).stdout.strip();assert tree==m['formattedTree'],tree
git('apply','--check',str(root/'patches/regressions.patch'),cwd=out)
print('VERIFIED TREE',tree,'REGRESSION PATCH APPLIES',flush=True)
