import re,json,difflib
from pathlib import Path
TOK=re.compile(r'''//[^\n]*|/\*[\s\S]*?\*/|r?(?:"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|[a-zA-Z_$][\w$]*|\d+(?:\.\d+)?|[^\s]''')
def tests(s):
 ts=[m[0] for m in TOK.finditer(s) if not m[0].startswith(('//','/*'))]; out={}
 for i,t in enumerate(ts[:-2]):
  if t not in ['test','testWidgets'] or ts[i+1]!='(':continue
  j=i+2;title=''
  while j<len(ts) and ts[j].startswith(("'",'"')):title+=ts[j][1:-1];j+=1
  if not title:continue
  depth=1;k=i+2
  while k<len(ts):
   depth+= (ts[k]=='(')-(ts[k]==')')
   if not depth:break
   k+=1
  norm=[x for x in ts[j:k] if x!=','];out[title]=norm
 return out
old=Path('/workspace/Sudur');new=Path('/workspace/Sudur-review-dec01');audio=Path('/workspace/Sudur-audio-audit');rows=[];diffs=[]
for f in list(old.glob('**/*test.dart')):
 if any(x in f.parts for x in ['.dart_tool','build']):continue
 rel=f.relative_to(old); target=new/rel
 if not target.exists():continue
 before=tests(f.read_text());after=tests(target.read_text())
 for title,tokens in before.items():
  if not title.startswith('REVIEW '):continue
  other=after.get(title);rows.append({'file':str(rel),'test':title,'unchangedAssertionsAndBody':tokens==other})
  if tokens!=other:diffs.append({'file':str(rel),'test':title,'diff':list(difflib.unified_diff(tokens,other or []))})
for f in audio.glob('**/audio_audit_regression_test.dart'):
 rel=f.relative_to(audio); target=new/rel
 if not target.exists():continue
 before=tests(f.read_text());after=tests(target.read_text())
 for title,tokens in before.items():
  other=after.get(title);rows.append({'file':str(rel),'test':title,'unchangedAssertionsAndBody':tokens==other})
  if tokens!=other:diffs.append({'file':str(rel),'test':title,'diff':list(difflib.unified_diff(tokens,other or []))})
Path('/workspace/review-2026-12-01/results/original-tests-comparison.json').write_text(json.dumps({'tests':rows,'differences':diffs},ensure_ascii=False,indent=2));print(len(rows),'tests;',len(diffs),'differences');print(json.dumps(diffs,ensure_ascii=False,indent=2))
