#!/usr/bin/env python3
import os
"""Download locally, decode and concatenate EveryAyah files; never bundle audio."""
import argparse, concurrent.futures, hashlib, json, subprocess, time, urllib.request, wave
from pathlib import Path
import numpy as np
P=argparse.ArgumentParser();P.add_argument('--private',default=os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private'));P.add_argument('--out',default=os.environ.get('AUDIT_ROOT', '/workspace/audio-audit') + '/results');args=P.parse_args()
root=Path(args.private);out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
reciters={'alafasy':'Alafasy_128kbps','husary':'Husary_128kbps','sudais':'Abdurrahmaan_As-Sudais_192kbps'}
surahs={78:40,87:19,97:5,112:4,113:5}
def fetch(item):
 r,folder,s,a=item;d=root/'audio'/r;d.mkdir(parents=True,exist_ok=True);mp3=d/f'{s:03}{a:03}.mp3';wav=mp3.with_suffix('.wav');url=f'https://everyayah.com/data/{folder}/{s:03}{a:03}.mp3'
 if not mp3.exists():
  for attempt in range(4):
   try:
    with urllib.request.urlopen(url,timeout=60) as resp: blob=resp.read()
    tmp=mp3.with_suffix('.tmp');tmp.write_bytes(blob);tmp.replace(mp3);break
   except Exception:
    if attempt==3:raise
    time.sleep(attempt+1)
 if not wav.exists():subprocess.run(['ffmpeg','-v','error','-y','-i',str(mp3),'-ac','1','-ar','16000','-c:a','pcm_s16le',str(wav)],check=True)
 with wave.open(str(wav)) as f:n=f.getnframes()
 return dict(reciter=r,surah=s,ayah=a,url=url,source_sha256=hashlib.sha256(mp3.read_bytes()).hexdigest(),wav_sha256=hashlib.sha256(wav.read_bytes()).hexdigest(),samples=n,wav=str(wav))
jobs=[(r,f,s,a) for r,f in reciters.items() for s,n in surahs.items() for a in range(1,n+1)]
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:records=list(pool.map(fetch,jobs))
(out/'sources.json').write_text(json.dumps(records,indent=2))
clips=[]
for r in reciters:
 for s in surahs:
  rows=[v for v in records if v['reciter']==r and v['surah']==s];pcm=[];offset=0;ayahs=[]
  for row in rows:
   with wave.open(row['wav']) as f:b=f.readframes(f.getnframes())
   pcm.append(b);ayahs.append({'ayah':row['ayah'],'startMs':offset/16,'endMs':(offset+row['samples'])/16});offset+=row['samples']
  # Original file silence is preserved, no invented inter-ayah gap. 1s EOF flush.
  pcm.append(bytes(32000));path=root/'audio'/r/f'surah-{s}.wav'
  with wave.open(str(path),'wb') as f:f.setparams((1,2,16000,0,'NONE','not compressed'));f.writeframes(b''.join(pcm))
  clips.append(dict(id=f'{r}-{s}',reciter=r,surah=s,fromAyah=1,toAyah=surahs[s],wav=str(path),durationMs=(offset+16000)/16,ayahs=ayahs,condition='clean'))
(out/'corpus.json').write_text(json.dumps(clips,indent=2));print(json.dumps({'files':len(records),'clips':len(clips),'duration_minutes':sum(c['durationMs'] for c in clips)/60000}))
