#!/usr/bin/env python3
import os
import collections,json,unicodedata
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));q=json.loads(Path(os.environ.get('AUDIT_REPO', '/workspace/Sudur-audio-audit') + '/packages/testing/fixtures/quran_text.json').read_text());n=json.loads(Path(os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private') + '/models/quran-asr-small/normalizer.json').read_text());ranges=[(int(r['from'],16),int(r['to'],16)) for r in n['removeRanges']]
def norm(w):
 w=unicodedata.normalize('NFC',w);w=''.join(c for c in w if not any(lo<=ord(c)<=hi for lo,hi in ranges))
 for r in n['replace']:w=w.replace(r['from'],r['to'])
 return w.replace(' ','')
words={f'{s}:{a}:{i+1}':w for s,a,ws in q['ayahs'] for i,w in enumerate(ws)};forms={k:norm(w) for k,w in words.items()};groups=collections.defaultdict(list);deletions={};pairs=[]
for k,w in forms.items():groups[w].append(k)
# Explicit non-identical canonical forms that normalization makes indistinguishable.
collisions=[]
for ks in groups.values():
 distinct={words[k]:k for k in ks}
 if len(distinct)>1:collisions.append(list(distinct.values())[:2])
for k,w in forms.items():
 if len(w)<7:continue
 for i in range(len(w)):
  code=(len(w),i,w[:i]+w[i+1:]);other=deletions.get(code)
  if other and forms[other]!=w and (int(k.split(':')[0]) in [78,87,97,112,113] or len(pairs)<10):pairs.append(dict(expected=k,donor=other,length=len(w),similarity=1-1/len(w),differentPosition=i))
  else:deletions[code]=k
(root/'results/normalization-census.json').write_text(json.dumps(dict(canonicalWordOccurrences=len(words),distinctNormalizedForms=len(groups),collisionGroupsWithDifferentCanonicalForms=len(collisions),collisionExamples=collisions[:10],strongNonExactPairs=pairs[:50]),indent=2));print({'collisions':len(collisions),'strongPairs':len(pairs)})
