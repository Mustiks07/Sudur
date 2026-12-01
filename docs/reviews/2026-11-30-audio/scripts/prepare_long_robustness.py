#!/usr/bin/env python3
import os
import hashlib,json,subprocess,wave
from pathlib import Path
import numpy as np
from scipy import signal
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));dest=Path(os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private') + '/audio/experiments');sources=json.loads((root/'results/sources.json').read_text());cases=[]
def read(p):
 with wave.open(str(p)) as f:return np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(float)/32768
def write(p,x):
 with wave.open(str(p),'wb') as f:f.setparams((1,2,16000,0,'NONE','not compressed'));f.writeframes(np.clip(np.rint(x*32768),-32768,32767).astype('<i2').tobytes())
for rec in ['alafasy','husary','sudais']:
 rows=[r for r in sources if r['reciter']==rec and r['surah']==78 and 18<=r['ayah']<=24];x=np.concatenate([read(r['wav']) for r in rows]);source=dest/(rec+'-long-source.wav');write(source,x)
 variants={'clean-control':x,'gain-minus12':x*10**(-12/20),'gain-minus24':x*10**(-24/20),'telephone':signal.sosfilt(signal.butter(6,[300,3400],btype='bandpass',fs=16000,output='sos'),x)}
 voiced=x[np.abs(x)>max(.005,np.max(np.abs(x))*.04)];rms=np.sqrt(np.mean(voiced**2));noise=np.random.default_rng(20261130).normal(size=len(x));noise/=np.sqrt(np.mean(noise**2))
 for snr in [20,10,0]:variants[f'white-snr{snr}']=x+noise*rms*10**(-snr/20)
 for tempo in [.8,1.2]:
  temp=dest/f'{rec}-long-tempo-{tempo}.wav';subprocess.run(['ffmpeg','-v','error','-y','-i',str(source),'-af',f'atempo={tempo}','-ar','16000',str(temp)],check=True);variants[f'tempo-{tempo}']=read(temp)
 for cond,y in variants.items():
  scale=min(1,.98/max(.98,np.max(np.abs(y))));y=y*scale;id=f'{rec}-robust-long-{cond}';path=dest/(id+'.wav');write(path,np.concatenate([y,np.zeros(16000)]));cases.append(dict(id=id,reciter=rec,surah=78,fromAyah=18,toAyah=24,condition=cond,wav=str(path),durationMs=(len(y)+16000)/16,wav_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),antiClippingScale=scale,noiseReference='RMS of source samples above max(0.005,4% peak); fixed-seed white noise'))
(root/'results/long-robustness.json').write_text(json.dumps(cases,indent=2));print({'clips':len(cases),'minutes':sum(c['durationMs'] for c in cases)/60000})
