#!/usr/bin/env python3
import os
import concurrent.futures,hashlib,json,subprocess,unicodedata,urllib.request,wave
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));private=Path(os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private'));repo=Path(os.environ.get('AUDIT_REPO', '/workspace/Sudur-audio-audit'))
q=json.loads((repo/'packages/testing/fixtures/quran_text.json').read_text());normal=json.loads((private/'models/quran-asr-small/normalizer.json').read_text());ranges=[(int(r['from'],16),int(r['to'],16)) for r in normal['removeRanges']]
def norm(w):
 w=unicodedata.normalize('NFC',w);w=''.join(c for c in w if not any(lo<=ord(c)<=hi for lo,hi in ranges))
 for r in normal['replace']:w=w.replace(r['from'],r['to'])
 return w.replace(' ','')
canon={f'{s}:{a}:{i+1}':norm(w) for s,a,ws in q['ayahs'] for i,w in enumerate(ws)};lengths={(s,a):len(ws) for s,a,ws in q['ayahs']};allkeys=list(canon)
prefix={}
for k,w in canon.items():
 if len(w)>=4:prefix.setdefault(w[:-1],[]).append(k)
rows=[json.loads(l) for l in (root/'results/ayah-small.jsonl').read_text().splitlines()];plan=[]
for rec in ['alafasy','husary','sudais']:
 used=set()
 for row in rows:
  if row['reciter']!=rec:continue
  for i,word in enumerate(row['words']):
   k=word['key'];w=canon[k]
   if i<1 or i>len(row['words'])-3 or len(w)<4 or not word['exact'] or word.get('startMs') is None:continue
   pool=[d for d in prefix.get(w[:-1],[]) if canon[d]!=w]
   if not pool or (row['surah'],row['ayah']) in used:continue
   donor=min(pool,key=lambda d:(lengths[tuple(map(int,d.split(':')[:2]))],d))
   plan.append(dict(reciter=rec,targetKey=k,donorKey=donor));used.add((row['surah'],row['ayah']));break
  if len(used)>=4:break
pairs=[]
for indexes in json.loads((repo/'packages/testing/fixtures/derived.json').read_text())['similarPairs']:
 ks=[allkeys[i-1] for i in indexes]
 if ks[2] in ['78:37:1','78:35:1','78:38:8'] and not any(p['expectedKey']==ks[2] for p in pairs):pairs.append(dict(indexes=indexes,expectedKey=ks[2],donorKey=ks[0]))
requests={(p['reciter'],*map(int,p['donorKey'].split(':')[:2])) for p in plan}
for p in pairs:
 for rec in ['alafasy','husary','sudais']:requests.add((rec,*map(int,p['donorKey'].split(':')[:2])))
folders={'alafasy':'Alafasy_128kbps','husary':'Husary_128kbps','sudais':'Abdurrahmaan_As-Sudais_192kbps'}
def fetch(args):
 rec,s,a=args;p=private/'audio'/rec/f'{s:03}{a:03}.mp3';url=f'https://everyayah.com/data/{folders[rec]}/{p.name}'
 if not p.exists():
  with urllib.request.urlopen(url,timeout=60) as resp:p.write_bytes(resp.read())
 wav=p.with_suffix('.wav')
 if not wav.exists():subprocess.run(['ffmpeg','-v','error','-y','-i',str(p),'-ac','1','-ar','16000',str(wav)],check=True)
 with wave.open(str(wav)) as f:n=f.getnframes()
 return dict(reciter=rec,surah=s,ayah=a,url=url,wav=str(wav),samples=n,source_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),wav_sha256=hashlib.sha256(wav.read_bytes()).hexdigest())
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:sources=list(ex.map(fetch,sorted(requests)))
(root/'results/extra-plan.json').write_text(json.dumps(dict(endings=plan,jumps=pairs),indent=2));(root/'results/extra-sources.json').write_text(json.dumps(sources,indent=2));print({'endings':len(plan),'pairs':len(pairs),'downloads':len(sources)})
