#!/usr/bin/env python3
import os,json,csv
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-audit'));p=root/'results';rows=[]
def jl(name):
 f=p/name
 return [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []
def coverage(spans):
 end=-1;total=0
 for start,stop in sorted(spans):
  total+=max(0,stop-max(start,end));end=max(end,stop)
 return total
for model in ['small','tiny']:
 for r in jl(f'experiments-pipeline-{model}.jsonl')+jl(f'long-robustness-{model}.jsonl'):
  if '-robust-' not in r['id']:continue
  spans=[(v['audioStartMs'],v['audioEndMs']) for v in r['asr'] if v['final']];rows.append(dict(model=model,case=r['id'],condition=r['condition'],durationMs=r['durationMs'],asrUnionMs=coverage(spans),asrSegments=len(spans),qualityTransitions=len(r['quality']),badQualityTransitions=sum(v['level']!='ok' for v in r['quality']),audioWasSuitable=r['finished']['audioWasSuitable']))
with (p/'vad-coverage.csv').open('w') as f:w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
studies=[]
for name in ['silence100','threshold03']:
 for r in jl('vad-study-'+name+'.jsonl'):
  events={e['id']:e for e in r['events'] if e['type']=='CheckEvent'};false=sum(e['kind'] in ['omission','substitution','insertion','jump'] and e['state']=='confirmed' for e in events.values());studies.append(dict(variant=name,case=r['id'],condition=r['condition'],words=len(r['expectedKeys']),opened=len({e['word'] for e in r['events'] if e['type']=='WordRevealed'}),falseConfirmed=false,segments=len(r['segments'])))
with (p/'vad-parameters.csv').open('w') as f:
 if studies:w=csv.DictWriter(f,fieldnames=list(studies[0]));w.writeheader();w.writerows(studies)
print({'coverageCases':len(rows),'parameterCases':len(studies)})
