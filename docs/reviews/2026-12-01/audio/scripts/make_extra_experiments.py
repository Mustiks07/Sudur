#!/usr/bin/env python3
import os
import hashlib,json,wave
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));private=Path(os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private'));dest=private/'audio/experiments';plan=json.loads((root/'results/extra-plan.json').read_text())
def jl(p):return [json.loads(l) for l in p.read_text().splitlines()]
sources={(r['reciter'],r['surah'],r['ayah']):r for name in ['sources.json','extra-sources.json'] for r in json.loads((root/'results'/name).read_text())}
models={m:{r['id']:r for name in [f'ayah-{m}.jsonl',f'extra-baseline-{m}.jsonl'] for r in jl(root/'results'/name)} for m in ['small','tiny']}
def data(r):
 with wave.open(r['wav']) as f:return np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(float)/32768

def bounds(rec,key):
 s,a,i=map(int,key.split(':'));r=models['small'][f'{rec}-{s}-{a}'];w=r['words'][i-1];t=models['tiny'][r['id']]['words'][i-1]
 if not w['exact'] or not t['exact'] or w.get('startMs') is None or t.get('startMs') is None or abs(w['startMs']-t['startMs'])>160:return None
 lo=0 if i==1 else (r['words'][i-2]['lastTokenMs']+w['startMs'])/2;hi=(w['lastTokenMs']+w['nextStartMs'])/2
 return round(lo*16),round(hi*16),w['hash']
def smooth(parts):
 out=[]
 for x in parts:
  x=x.copy();n=min(80,len(x)//2)
  if n:x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n)
  out.append(x)
 return np.concatenate(out)
clips=[];excluded=[]
def emit(meta,x):
 x=np.concatenate([x,np.zeros(16000)]);path=dest/f"{meta['id']}.wav"
 with wave.open(str(path),'wb') as f:f.setparams((1,2,16000,0,'NONE','not compressed'));f.writeframes(np.clip(np.rint(x*32768),-32768,32767).astype('<i2').tobytes())
 meta.update(wav=str(path),durationMs=len(x)/16,wav_sha256=hashlib.sha256(path.read_bytes()).hexdigest());clips.append(meta)
for n,p in enumerate(plan['endings']):
 rec=p['reciter'];s,a,i=map(int,p['targetKey'].split(':'));ds,da,di=map(int,p['donorKey'].split(':'));b=bounds(rec,p['targetKey']);db=bounds(rec,p['donorKey'])
 if b is None or db is None:excluded.append(dict(**p,reason='two-model baseline or timing agreement failed'));continue
 lo,hi,targetHash=b;dlo,dhi,donorHash=db;x=data(sources[(rec,s,a)]);donor=data(sources[(rec,ds,da)])[dlo:dhi];donor*=np.sqrt(np.mean(x[lo:hi]**2)+1e-12)/np.sqrt(np.mean(donor**2)+1e-12)
 for kind,mid in [('sham',x[lo:hi]),('substitution',donor)]:
  emit(dict(id=f'{rec}-ending-extra-{n:02}-{kind}',reciter=rec,surah=s,ayah=a,fromAyah=a,toAyah=a,condition=kind,editGroup='ending-one-normalized-letter',targetKey=p['targetKey'],donorKey=p['donorKey'],targetHash=targetHash,donorHash=donorHash,editStartMs=lo/16,originalEndMs=hi/16,editEndMs=(lo+len(mid))/16,donorStartMs=dlo/16,donorEndMs=dhi/16,statuses={p['targetKey']:'substituted'} if kind=='substitution' else {},boundarySource='agreement-small-tiny-CTC-starts-not-human'),smooth([x[:lo],mid,x[hi:]]))
for rec in ['alafasy','husary','sudais']:
 for n,p in enumerate(plan['jumps']):
  s,a,i=map(int,p['expectedKey'].split(':'));ds,da,di=map(int,p['donorKey'].split(':'));x=data(sources[(rec,s,a-1)]);y=data(sources[(rec,ds,da)])
  # Deliberately jump into the complete matching ayah; pair keys prove similarity but onset may precede the shared phrase.
  emit(dict(id=f'{rec}-similar-jump-{n}',reciter=rec,surah=s,fromAyah=a-1,toAyah=a,condition='jump',similarPairIndexes=p['indexes'],similarExpectedKey=p['expectedKey'],similarDonorKey=p['donorKey'],jumpTarget=f'{ds}:{da}:1',jumpStartMs=len(x)/16,jumpEndMs=(len(x)+len(y))/16,statuses={w['key']:'omitted' for w in models['small'][f'{rec}-{s}-{a}']['words']}),np.concatenate([x,y]))
(root/'results/extra-experiments.json').write_text(json.dumps(clips,indent=2));(root/'results/extra-excluded.json').write_text(json.dumps(excluded,indent=2));print({'clips':len(clips),'excluded':len(excluded),'minutes':sum(c['durationMs'] for c in clips)/60000})
