#!/usr/bin/env python3
import os
import hashlib,json,wave
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));dest=Path(os.environ.get('AUDIT_PRIVATE', '/workspace/audio-audit-private') + '/audio/experiments');cases=[]
for file in ['experiments.json','extra-experiments.json']:
 for c in json.loads((root/'results'/file).read_text()):
  if c['condition']!='substitution':continue
  with wave.open(c['wav']) as f:x=np.frombuffer(f.readframes(f.getnframes()),dtype='<i2')
  lo=round(c['editStartMs']*16);hi=round(c['editEndMs']*16);y=np.concatenate([np.zeros(4800,dtype='<i2'),x[lo:hi],np.zeros(4800,dtype='<i2')]);path=dest/(c['id']+'-donor-control.wav')
  with wave.open(str(path),'wb') as f:f.setparams((1,2,16000,0,'NONE','not compressed'));f.writeframes(y.astype('<i2').tobytes())
  cases.append(dict(id=c['id']+'-donor-control',parent=c['id'],reciter=c['reciter'],surah=int(c['donorKey'].split(':')[0]),fromKey=c['donorKey'],toKey=c['donorKey'],condition='isolated-donor-payload',wav=str(path),wav_sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
(root/'results/donor-controls.json').write_text(json.dumps(cases,indent=2));print(len(cases))
