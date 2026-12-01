#!/usr/bin/env python3
import os,json,csv,re
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-rerun-2026-12-01'));p=root/'results'
def jl(name):
 f=p/name;return [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []
def q(a):return float(np.percentile(a,95)) if a else None
corpus={r['id']:r for r in json.loads((p/'corpus.json').read_text())};base={r['id']:r for r in jl('ayah-small.jsonl')};rows=[];status=json.loads((p/'candidate-run-status.json').read_text())
for st in status:
 model=st['model'];pause=st['pauseMs'];partial=st['partialMs'];mode=st['mode'];fast={r['id']:r for r in jl(f'factor-{model}-p{pause}-i{partial}-s10.jsonl')}
 for r in jl(st['config']+'.jsonl'):
  timings={}
  for a in corpus[r['id']]['ayahs']:
   for w in base[f"{r['reciter']}-{r['surah']}-{a['ayah']}"]['words']:
    if w['exact'] and w.get('startMs') is not None:timings[w['key']]=(w['nextStartMs']+a['startMs'],w['lastTokenMs']+a['startMs'])
  openings=[e for e in r['events'] if e['type']=='WordRevealed'];checks=lambda x:{e['id']:(e['kind'],e['state'],tuple(e['words'])) for e in x['events'] if e['type']=='CheckEvent'}
  final=checks(r);false=sum(kind in ['omission','substitution','insertion','jump'] and state=='confirmed' for kind,state,keys in final.values())
  rows.append(dict(model=model,pauseMs=pause,partialMs=partial,vadMinSilenceMs=10,mode=mode,case=r['id'],words=len(r['expectedKeys']),opened=len(openings),falseConfirmed=false,p95WallDelayVsNextCtcMs=q([e['wallDeliveryMs']-timings[e['word']][0] for e in openings if e['word'] in timings]) if mode=='realtime' else None,p95WallDelayVsLastCtcMs=q([e['wallDeliveryMs']-timings[e['word']][1] for e in openings if e['word'] in timings]) if mode=='realtime' else None,sameOpeningSequenceAsAccelerated=[e['word'] for e in openings]==[e['word'] for e in fast[r['id']]['events'] if e['type']=='WordRevealed'],sameFinalChecksAsAccelerated=final==checks(fast[r['id']]),durationMs=r['durationMs'],decodeWorkloadRTF=r['decodeMs']/r['durationMs'],decodeCalls=len(r['asr']),partialCalls=sum(not e['final'] for e in r['asr']),redecodedAudioMultiplier=sum(e['audioEndMs']-e['audioStartMs'] for e in r['asr'])/r['durationMs'],processMaxRssMiB=st['maxRssKiB']/1024,errors=len(r['errors'])))
with (p/'candidate-controls.csv').open('w') as f:
 w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
print(len(rows),'candidate control rows')
