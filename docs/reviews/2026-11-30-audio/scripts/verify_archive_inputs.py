#!/usr/bin/env python3
import os,json,re,hashlib
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-audit'));results=root/'results';counts={};fail=[]
expected={}
for m in ['small','tiny']:
 expected.update({f'ayah-{m}':219,f'pipeline-{m}':15,f'experiments-ayah-{m}':94,f'experiments-pipeline-{m}':130,f'extra-baseline-{m}':21,f'extra-ayah-{m}':33,f'extra-pipeline-{m}':33,f'donor-controls-{m}':32,f'long-robustness-{m}':27,f'robustness-ayah-{m}':54,f'oracle-{m}':3,f'performance-{m}':1,f'serial-{m}':3,f'realtime-{m}':3})
for file in (root/'scripts').glob('sweep-*.json'):expected[file.stem]=3
for name in ['silence100','threshold03']:expected['vad-study-'+name]=18
for stem,N in expected.items():
 file=results/(stem+'.jsonl');rows=[json.loads(line) for line in file.read_text().splitlines()];counts[stem]=len(rows)
 if len(rows)!=N:fail.append(f'{stem}: {len(rows)} != {N}')
 if len({r['id'] for r in rows})!=N:fail.append(f'{stem}: duplicate/missing id')
 for r in rows:
  if r.get('errors'):fail.append(f"{stem}/{r['id']}: recognizer errors")
  if 'finished' in r and r['finished'] is None:fail.append(f"{stem}/{r['id']}: no SessionFinished")
for path in root.rglob('*'):
 if not path.is_file() or '__pycache__' in path.parts:continue
 if path.suffix.lower() in ['.wav','.mp3','.flac','.ogg','.m4a','.aac','.onnx']:fail.append('Forbidden payload: '+str(path))
 if path.suffix in ['.py','.dart','.md','.txt','.json','.jsonl','.csv','.log','.patch']:
  text=path.read_text()
  if re.search('[\u0600-\u06ff\u0750-\u077f\u08a0-\u08ff]',text):fail.append('Arabic payload outside unchanged git bundle: '+str(path))
  if re.search(r'-----BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{30,}|sk_live_[A-Za-z0-9]{20,}',text):fail.append('Potential secret: '+str(path))
summary=dict(expectedDatasetFiles=len(expected),modelCaseExecutions=sum(counts.values()),counts=counts,failures=fail)
(root/'evidence/completeness-and-privacy.json').write_text(json.dumps(summary,indent=2));print(json.dumps(summary,indent=2));raise SystemExit(bool(fail))
