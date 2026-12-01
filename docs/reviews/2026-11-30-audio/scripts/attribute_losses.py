#!/usr/bin/env python3
import os
"""Sequence-level attribution using fingerprints; does not reconstruct speech text."""
import json,csv
from pathlib import Path
p=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit') + '/results')
def read(name):return [json.loads(l) for l in (p/name).read_text().splitlines()]
def exact(ref,hyp):
 n,m=len(ref),len(hyp);d=[[0]*(m+1) for _ in range(n+1)]
 for i in range(n+1):d[i][0]=i
 for j in range(m+1):d[0][j]=j
 for i in range(1,n+1):
  for j in range(1,m+1):d[i][j]=min(d[i-1][j-1]+(ref[i-1]!=hyp[j-1]),d[i-1][j]+1,d[i][j-1]+1)
 i,j=n,m;correct=0
 while i or j:
  if i and j and d[i][j]==d[i-1][j-1]+(ref[i-1]!=hyp[j-1]):correct+=ref[i-1]==hyp[j-1];i-=1;j-=1
  elif i and d[i][j]==d[i-1][j]+1:i-=1
  else:j-=1
 return correct
rows=[]
for model in ['small','tiny']:
 base={r['id']:r for r in read('ayah-small.jsonl')}
 corpus={r['id']:r for r in json.loads((p/'corpus.json').read_text())}
 for r in read(f'pipeline-{model}.jsonl'):
  c=corpus[r['id']];refs=[];times=[]
  for a in c['ayahs']:
   b=base[f"{r['reciter']}-{r['surah']}-{a['ayah']}"]
   for w in b['words']:
    refs.append(w['expectedHash']);times.append((a['startMs']+w['startMs'],a['startMs']+w['lastTokenMs']))
  finals=[v for v in r['asr'] if v['final']];finaltokens=[w['hash'] for v in finals for w in v['words']];taken=[];partials=[];seg=None;segstart=None;emitted=[];conflicts=0;conflictingsegments=0
  for v in r['asr']:
   if seg!=v['segment']:seg=v['segment'];segstart=v['audioStartMs'];taken=[];partials=[]
   tokens=[w['hash'] for w in v['words']];slid=v['audioStartMs']>segstart
   if v['final']:
    bad=sum(a!=b for a,b in zip(tokens,taken));conflicts+=bad;conflictingsegments+=bad>0;stable=tokens
   else:
    partials.append((tokens,v['audioStartMs']));partials=partials[-2:]
    if len(partials)<2:continue
    stablelen=len(tokens)
    for prev,start in partials[:-1]:
     best=0
     for offset in range(1 if start==v['audioStartMs'] else len(prev)):
      n=0
      while offset+n<len(prev) and n<len(tokens) and prev[offset+n]==tokens[n]:n+=1
      best=max(best,n)
     stablelen=min(stablelen,best)
    stable=tokens[:stablelen]
   start=len(taken)
   if slid:
    start=0
    for n in range(min(len(taken),len(stable)),0,-1):
     if taken[-n:]==stable[:n]:start=n;break
   fresh=stable[start:];taken.extend(fresh);emitted.extend(fresh)
  covered=sum(any(v['audioStartMs']<=start and v['audioEndMs']>=end for v in finals) for start,end in times)
  uncovered=sum(not any(v['audioStartMs']<=end and v['audioEndMs']>=start for v in finals) for start,end in times)
  rows.append(dict(model=model,case=r['id'],words=len(refs),finalASRExact=exact(refs,finaltokens),stableStreamExact=exact(refs,emitted),stableFinalPrefixDisagreements=conflicts,segmentsWithPrefixDisagreement=conflictingsegments,wordCtcSpansFullyCaptured=covered,wordCtcSpansWhollyMissing=uncovered))
with (p/'loss-attribution.csv').open('w') as f:w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
print(rows[:2])
