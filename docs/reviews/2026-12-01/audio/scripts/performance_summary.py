#!/usr/bin/env python3
import os,json,csv
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-audit'));p=root/'results'
def rows(name):
 f=p/name
 return [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []
def out(name,data):
 if data:
  with (p/name).open('w') as f:w=csv.DictWriter(f,fieldnames=list(data[0]));w.writeheader();w.writerows(data)
def percentile(x):return float(np.percentile(x,95)) if x else None
status=json.loads((p/'serial-run-status.json').read_text()) if (p/'serial-run-status.json').exists() else []
corpus={r['id']:r for r in json.loads((p/'corpus.json').read_text())};base={r['id']:r for r in rows('ayah-small.jsonl')}
perf=[];lat=[];details=[]
for model in ['small','tiny']:
 for r in rows(f'performance-{model}.jsonl')+rows(f'serial-{model}.jsonl'):
  asr=r['asr'];dur=r['durationMs'];st=next((s for s in status if s['model']==model and s['mode']==('performance' if r['id'].endswith('-78') else 'serial')),None)
  perf.append(dict(model=model,case=r['id'],durationMs=dur,totalDecodeMs=r['decodeMs'],decodeWorkloadRTF=r['decodeMs']/dur,wallMsIncludingLoad=r['wallMs'],decodeCalls=len(asr),partialCalls=sum(not x['final'] for x in asr),p95SingleDecodeRTF=percentile([x['decodeMs']/max(1,x['audioEndMs']-x['audioStartMs']) for x in asr]),redecodedAudioMultiplier=sum(x['audioEndMs']-x['audioStartMs'] for x in asr)/dur,maxSimulatedQueueLagMs=max(x['simulatedReadyMs']-x['inputMs'] for x in asr),processMaxRssMiB=st['maxRssKiB']/1024 if st else None))
 serial={r['id']:r for r in rows(f'serial-{model}.jsonl')}
 for r in rows(f'realtime-{model}.jsonl'):
  c=corpus[r['id']];timings={}
  for a in c['ayahs']:
   for w in base[f"{c['reciter']}-{c['surah']}-{a['ayah']}"]['words']:
    if w['exact'] and w.get('startMs') is not None:timings[w['key']]={name:w[name]+a['startMs'] for name in ['startMs','lastTokenMs','nextStartMs']}|{'fileEndMs':a['endMs']}
  events=[e for e in r['events'] if e['type']=='WordRevealed'];ds=[];last=[];fileends=[]
  for e in events:
   if e['word'] not in timings:continue
   t=timings[e['word']];d=e['wallDeliveryMs']-t['nextStartMs'];ds.append(d);last.append(e['wallDeliveryMs']-t['lastTokenMs']);fileends.append(e['wallDeliveryMs']-t['fileEndMs']);details.append(dict(model=model,case=r['id'],key=e['word'],wallDeliveryMs=e['wallDeliveryMs'],proxyDelayVsNextCtcStartMs=d,proxyDelayVsLastCtcStartMs=last[-1],delayVsAyahFileEndMs=fileends[-1]))
  def eventkeys(x):return [e['word'] for e in x['events'] if e['type']=='WordRevealed']
  def checkstates(x):return {e['id']:(e['kind'],e['state'],tuple(e['words'])) for e in x['events'] if e['type']=='CheckEvent'}
  old=serial.get(r['id'])
  lat.append(dict(model=model,case=r['id'],words=len(r['expectedKeys']),opened=len(events),sameOpeningSequenceAsAccelerated=eventkeys(r)==eventkeys(old) if old else None,sameFinalChecksAsAccelerated=checkstates(r)==checkstates(old) if old else None,p95ProxyDelayVsNextCtcStartMs=percentile(ds),p95ProxyDelayVsLastCtcStartMs=percentile(last),p95DelayVsAyahFileEndMs=percentile(fileends),wallMs=r['wallMs'],durationMs=r['durationMs'],errors=len(r['errors'])))
out('performance.csv',perf);out('realtime.csv',lat);out('realtime-word-openings.csv',details)
print({'performanceCases':len(perf),'realTimeCases':len(lat)})
