#!/usr/bin/env python3
import os
"""Deterministic acoustic edits. Canonical strings remain in process memory only."""
import argparse,hashlib,json,subprocess,unicodedata,wave
from pathlib import Path
import numpy as np
from scipy import signal
P=argparse.ArgumentParser();P.add_argument('--root',default=os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));P.add_argument('--private',default=os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private'));P.add_argument('--repo',default=os.environ.get('AUDIT_REPO', '/workspace/Sudur-audio-audit'));a=P.parse_args()
root=Path(a.root);private=Path(a.private);repo=Path(a.repo);dest=private/'audio'/'experiments';dest.mkdir(exist_ok=True)
def read(p):
 with wave.open(str(p)) as f:return np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(np.float64)/32768

def write(p,x):
 with wave.open(str(p),'wb') as f:f.setparams((1,2,16000,0,'NONE','not compressed'));f.writeframes(np.clip(np.rint(x*32768),-32768,32767).astype('<i2').tobytes())
def load(p):return json.loads(Path(p).read_text())
def jl(p):return [json.loads(l) for l in Path(p).read_text().splitlines()]
normal=load(private/'models/quran-asr-small/normalizer.json');ranges=[(int(r['from'],16),int(r['to'],16)) for r in normal['removeRanges']]
def norm(w):
 w=unicodedata.normalize('NFC',w);w=''.join(c for c in w if not any(lo<=ord(c)<=hi for lo,hi in ranges))
 for r in normal['replace']:w=w.replace(r['from'],r['to'])
 return w.replace(normal['wordSeparator'],'').replace(' ','')
canon={f'{s}:{ay}:{i+1}':norm(w) for s,ay,ws in load(repo/'packages/testing/fixtures/quran_text.json')['ayahs'] for i,w in enumerate(ws)}
allkeys=list(canon);corpus=load(root/'results/corpus.json');sources=load(root/'results/sources.json');src={(r['reciter'],r['surah'],r['ayah']):r for r in sources}
small={r['id']:r for r in jl(root/'results/ayah-small.jsonl')};tiny={r['id']:r for r in jl(root/'results/ayah-tiny.jsonl')}
assert len(small)==len(sources)==len(tiny),'Finish the 219-ayah baseline for both models first'
cache={}
def audio(r):
 p=r['wav']
 if p not in cache:cache[p]=read(p)
 return cache[p]
# Agreement narrows the boundary uncertainty, but is NOT human annotation.
entries=[]
for r in small.values():
 tr=tiny[r['id']];tw={w['key']:w for w in tr['words']}
 for i,w in enumerate(r['words']):
  t=tw[w['key']]
  if not w['exact'] or not t['exact'] or w.get('startMs') is None or t.get('startMs') is None:continue
  if abs(w['startMs']-t['startMs'])>160:continue
  start=0 if i==0 else (r['words'][i-1].get('lastTokenMs',w['startMs'])+w['startMs'])/2 if r['words'][i-1].get('lastTokenMs') is not None else w['startMs']
  end=(w['lastTokenMs']+w['nextStartMs'])/2
  if end-start<160 or end-start>2600:continue
  entries.append(dict(key=w['key'],row=r,startMs=start,endMs=end,index=i,n=len(r['words'])))
def part(e):return audio(src[(e['row']['reciter'],e['row']['surah'],e['row']['ayah'])])[round(e['startMs']*16):round(e['endMs']*16)].copy()
def smooth_join(parts):
 # 5ms fade on each side, no time compression or hidden expected audio.
 out=[]
 for x in parts:
  x=x.copy();n=min(80,len(x)//2)
  if n:x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n)
  out.append(x)
 return np.concatenate(out)
def donor_for(e,ending=False):
 pool=[d for d in entries if d['row']['reciter']==e['row']['reciter'] and canon[d['key']]!=canon[e['key']] and d['row']['ayah']!=e['row']['ayah']]
 if ending:
  w=canon[e['key']];pool=[d for d in pool if len(w)>=4 and len(canon[d['key']])>=4 and w[:-2]==canon[d['key']][:-2] and w[:3]==canon[d['key']][:3]]
 if not pool:return None
 return min(pool,key=lambda d:(abs((d['endMs']-d['startMs'])-(e['endMs']-e['startMs'])),d['key']))
clips=[];edits=[]
def emit(meta,x):
 path=dest/(meta['id']+'.wav');write(path,np.concatenate([x,np.zeros(16000)]));meta.update(wav=str(path),durationMs=(len(x)+16000)/16,wav_sha256=hashlib.sha256(path.read_bytes()).hexdigest());clips.append(meta)
for rec in ['alafasy','husary','sudais']:
 candidates=[e for e in entries if e['row']['reciter']==rec and e['index']>=1 and e['index']<=e['n']-4 and e['row']['surah'] in (78,87,97)]
 selected=[];used=set()
 for e in candidates:
  ra=(e['row']['surah'],e['row']['ayah'])
  if ra not in used and donor_for(e):selected.append(e);used.add(ra)
  if len(selected)==6:break
 ending=[]
 for e in candidates:
  if donor_for(e,True) and e['key'] not in {x['key'] for x in ending}:ending.append(e)
  if len(ending)==6:break
 for group,targets in [('lexical',selected),('ending',ending)]:
  for number,e in enumerate(targets):
   r=e['row'];s=r['surah'];ay=r['ayah'];d=donor_for(e,group=='ending');x=audio(src[(rec,s,ay)]);lo=round(e['startMs']*16);hi=round(e['endMs']*16);replacement=part(d)
   # Match target RMS; clamp only at PCM export. Keep same reciter.
   replacement*=np.sqrt(np.mean(x[lo:hi]**2)+1e-12)/np.sqrt(np.mean(replacement**2)+1e-12)
   kinds=['sham','substitution','omission','selfCorrection','repetition'] if group=='lexical' else ['sham','substitution']
   for kind in kinds:
    mid={'sham':x[lo:hi],'substitution':replacement,'omission':np.array([]),'selfCorrection':smooth_join([replacement,np.zeros(1600),x[lo:hi]]),'repetition':smooth_join([x[lo:hi],x[lo:hi]])}[kind]
    y=smooth_join([x[:lo],mid,x[hi:]])
    status={'substitution':'substituted','omission':'omitted','selfCorrection':'selfCorrected','repetition':'repeated'}.get(kind)
    meta=dict(id=f'{rec}-{group}-{number:02}-{kind}',reciter=rec,surah=s,ayah=ay,fromAyah=ay,toAyah=ay,condition=kind,editGroup=group,targetKey=e['key'],donorKey=d['key'],editStartMs=lo/16,originalEndMs=hi/16,editEndMs=(lo+len(mid))/16,donorStartMs=d['startMs'],donorEndMs=d['endMs'],statuses={e['key']:status} if status else {},targetHash=hashlib.sha256(canon[e['key']].encode()).hexdigest()[:20],donorHash=hashlib.sha256(canon[d['key']].encode()).hexdigest()[:20],boundarySource='agreement-small-tiny-CTC-starts-not-human')
    if kind=='selfCorrection':
     meta.update(correctionAfterWords=1,correctionStartAfterMs=(len(replacement)+1600)/16,correctionAfterMs=(len(replacement)+1600+hi-lo)/16)
     meta['correctionWindowCertain']=meta['correctionAfterMs']<=2500
     if not meta['correctionWindowCertain']:meta['statuses'][e['key']]='unclear'
    emit(meta,y)
 # Robustness on a complete short surah, including natural internal silences.
 base=next(c for c in corpus if c['id']==f'{rec}-112');x=read(base['wav'])[:-16000];rng=np.random.default_rng(20261130)
 variants={'clean-control':x,'gain-minus12':x*10**(-12/20),'gain-minus24':x*10**(-24/20),'telephone':signal.sosfilt(signal.butter(6,[300,3400],btype='bandpass',fs=16000,output='sos'),x)}
 voiced=x[np.abs(x)>max(.005,np.max(np.abs(x))*.04)];rms=np.sqrt(np.mean(voiced**2))
 noise=rng.normal(size=len(x));noise/=np.sqrt(np.mean(noise**2))
 for snr in [20,10,0]:variants[f'white-snr{snr}']=x+noise*rms*10**(-snr/20)
 for tempo in [.8,1.2]:
  path=dest/f'{rec}-tempo-{tempo}.wav';subprocess.run(['ffmpeg','-v','error','-y','-i',base['wav'],'-af',f'atempo={tempo}','-ac','1','-ar','16000',str(path)],check=True);variants[f'tempo-{tempo}']=read(path)[:round(len(x)/tempo)]
 for name,y in variants.items():emit(dict(id=f'{rec}-robust-{name}',reciter=rec,surah=112,fromAyah=1,toAyah=4,condition=name,sourceId=base['id'],noiseReference='RMS of source samples above max(0.005,4% peak); fixed-seed white noise',clippedSamples=int(np.sum(np.abs(y)>1))),y)
 # Pauses and restart, exact copied canonical recordings; no artificial words.
 e=selected[-1];r=e['row'];x=audio(src[(rec,r['surah'],r['ayah'])]);cut=round(e['endMs']*16)
 for duration in [1000,3000]:emit(dict(id=f'{rec}-pause-{duration}',reciter=rec,surah=r['surah'],fromAyah=r['ayah'],toAyah=r['ayah'],condition='pause',pauseStartMs=cut/16,pauseMs=duration),smooth_join([x[:cut],np.zeros(duration*16),x[cut:]]))
 emit(dict(id=f'{rec}-restart',reciter=rec,surah=r['surah'],fromAyah=r['ayah'],toAyah=r['ayah'],condition='restart',restartMs=cut/16),smooth_join([x[:cut],np.zeros(4800),x]))
# Use actual similar_pair entries whose two ranges have downloaded audio.
pairs=load(repo/'packages/testing/fixtures/derived.json')['similarPairs'];selectedpairs=[]
for pair in pairs:
 ka,kb,kc,kd=[allkeys[i-1] for i in pair];aa=tuple(map(int,ka.split(':')[:2]));bb=tuple(map(int,kc.split(':')[:2]))
 if aa==bb:continue
 if all(('alafasy',*z) in src for z in [aa,bb]) and aa[0] in (78,87,97,112,113):
  if (aa,bb) not in {(x[1],x[2]) for x in selectedpairs}:selectedpairs.append((pair,aa,bb))
 if len(selectedpairs)==2:break
for rec in ['alafasy','husary','sudais']:
 for n,(pair,aa,bb) in enumerate(selectedpairs):
  # Read expected first ayah then jump to a similar ayah, staying outside expected passage.
  x=audio(src[(rec,*aa)]);y=audio(src[(rec,*bb)]);lastayah=aa[1]+1 if (rec,aa[0],aa[1]+1) in src else aa[1]
  emit(dict(id=f'{rec}-similar-jump-{n}',reciter=rec,surah=aa[0],fromAyah=aa[1],toAyah=lastayah,condition='jump',similarPairIndexes=pair,jumpTarget=f'{bb[0]}:{bb[1]}:1',jumpStartMs=len(x)/16,jumpEndMs=(len(x)+len(y))/16),np.concatenate([x,y]))
(root/'results/experiments.json').write_text(json.dumps(clips,indent=2));print(json.dumps({'clips':len(clips),'durationMinutes':sum(c['durationMs'] for c in clips)/60000,'endingTargets':sum(c.get('editGroup')=='ending' and c['condition']=='substitution' for c in clips),'similarPairs':len(selectedpairs)}))
