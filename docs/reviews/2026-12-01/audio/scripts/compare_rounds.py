#!/usr/bin/env python3
"""Numeric/key-only comparison; never writes recognized text."""
import os,json,csv,re,collections
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-rerun-2026-12-01'));old=Path(os.environ.get('AUDIT_PREVIOUS','/workspace/audio-audit'));out=root/'results'
def jl(p):return [json.loads(l) for l in p.read_text().splitlines()] if p.exists() else []
def table(p):return list(csv.DictReader(p.open())) if p.exists() else []
def write(name,rows):
 if rows:
  with (out/name).open('w') as f:w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
def checks(r):return list({e['id']:e for e in r['events'] if e['type']=='CheckEvent'}.values())
def mistakes(r):return [e for e in checks(r) if e['kind'] in ['omission','substitution','insertion','jump'] and e['state'] in ['confirmed','disputed']]
def reveals(r):return {e['word'] for e in r['events'] if e['type']=='WordRevealed' and e['reason']=='heard'}
def total(rows,key):return sum(float(r[key]) for r in rows)
def p95(a):return float(np.percentile(a,95)) if a else None
comparisons=[];edited=[];i2=[];robust=[];vad=[];typed=[]
for date,base in [('2026-11-30',old),('2026-12-01',root)]:
 p=base/'results';clean=table(p/'clean.csv');err=table(p/'edited-cases.csv');rr=table(p/'robustness.csv');ii=table(p/'i2.csv')
 meta={c['id']:c for name in ['experiments.json','extra-experiments.json'] for c in json.loads((p/name).read_text())}
 for m in ['small','tiny']:
  cs=[r for r in clean if r['model']==m];raw=jl(p/f'pipeline-{m}.jsonl');n=total(cs,'words');opened=total(cs,'revealed');false=total(cs,'confirmedFalse');states=collections.Counter(w['outcome'] for r in raw for w in r['finished']['words'])
  comparisons.append(dict(date=date,model=m,cases=len(cs),words=n,isolatedExact=total(cs,'isolatedExact'),opened=opened,openedPct=100*opened/n,falseConfirmed=false,falsePer1000=false*1000/n,early=total(cs,'early'),explicitUnverified=total(cs,'unverifiedWords'),unverifiedOrNotRead=states['unverified']+states['notRead'],evalFalseConfirmed=total(cs,'evalConfirmedFalse'),finalErrorWords=total(cs,'finalErrorWords'),suitableRecordings=sum(r['finished']['audioWasSuitable'] for r in raw),segmentMismatchGt40ms=total(cs,'segmentBoundaryMismatchGt40ms')))
  ers=[r for r in err if r['model']==m and '-robust-' not in r['case']]
  for cond in ['ALL']+sorted({r['condition'] for r in ers}):
   group=[r for r in ers if cond=='ALL' or r['condition']==cond];tc=total(group,'trueConfirmed');cc=total(group,'confirmed');errorcases=sum(r['condition'] in ['omission','substitution','jump'] for r in group);sc=[r for r in group if r['selfCorrected'] in ['True','False']]
   edited.append(dict(date=date,model=m,condition=cond,cases=len(group),errorCases=errorcases,confirmed=cc,trueLocationConfirmed=tc,falseConfirmed=total(group,'falseConfirmed'),precisionLocationPct=tc*100/cc if cc else None,recallLocationPct=tc*100/errorcases if errorcases else None,sameKindDetected=sum(r['foundSameKind']=='True' or r['jumpFound']=='True' for r in group),openedBad=total(group,'openedBad'),selfCorrectionEligible=len(sc),selfCorrected=sum(r['selfCorrected']=='True' for r in sc)))
  for groupname in ['ALL']+sorted({r['group'] for r in ii}):
   a=[r for r in ii if r['model']==m and (groupname=='ALL' or r['group']==groupname)]
   i2.append(dict(date=date,model=m,group=groupname,cases=len(a),shamExact=sum(r['shamExact']=='True' for r in a),donorExact=sum(r['donorIsolatedExact']=='True' for r in a),restoredExpected=sum(r['category']=='restoredExpected' for r in a),heardDonor=sum(r['category']=='heardDonor' for r in a),otherOrOmitted=sum(r['category'] not in ['restoredExpected','heardDonor'] for r in a),restoredWithExactDonorControl=sum(r['category']=='restoredExpected' and r['donorIsolatedExact']=='True' for r in a)))
  for cond in sorted({r['condition'] for r in rr}):
   a=[r for r in rr if r['model']==m and r['condition']==cond];N=total(a,'words');robust.append(dict(date=date,model=m,condition=cond,cases=len(a),words=N,opened=total(a,'opened'),openedPct=total(a,'opened')*100/N,falseConfirmed=total(a,'falseConfirmed'),suitableRecordings=sum(r['audioWasSuitable']=='True' for r in a)))
write('comparison-clean.csv',comparisons);write('comparison-edited.csv',edited);write('comparison-i2.csv',i2);write('comparison-robustness.csv',robust)
corpus={r['id']:r for r in json.loads((out/'corpus.json').read_text())};baselines={r['id']:r for r in jl(out/'ayah-small.jsonl')};times={}
for id,c in corpus.items():
 t={}
 for a in c['ayahs']:
  for w in baselines[f"{c['reciter']}-{c['surah']}-{a['ayah']}"]['words']:
   if w['exact'] and w.get('startMs') is not None:t[w['key']]=(a['startMs']+w['startMs'],a['startMs']+w['nextStartMs'])
 times[id]=t
factors=[];details=[]
for p in sorted(out.glob('factor-*.jsonl')):
 model,pause,partial,silence=re.fullmatch(r'factor-(small|tiny)-p(\d+)-i(\d+)-s(\d+)',p.stem).groups();rs=jl(p);ds=[];early=0
 for r in rs:
  d=[];e=0
  for v in r['events']:
   if v['type']=='WordRevealed' and v['reason']=='heard' and v['word'] in times[r['id']]:
    start,nxt=times[r['id']][v['word']];d.append(v['inputMs']-nxt);e+=v['inputMs']<start-250
  ds+=d;early+=e;N=len(r['expectedKeys']);states=collections.Counter(w['outcome'] for w in r['finished']['words'])
  details.append(dict(model=model,pauseMs=int(pause),partialMs=int(partial),vadMinSilenceMs=int(silence),case=r['id'],words=N,opened=len(reveals(r)),falseConfirmed=len(mistakes(r)),unverifiedOrNotRead=states['unverified']+states['notRead'],early=e,p95AudioClockDelayVsNextCtcMs=p95(d),decodeCalls=len(r['asr']),partialCalls=sum(not x['final'] for x in r['asr']),redecodedAudioMs=sum(x['audioEndMs']-x['audioStartMs'] for x in r['asr']),durationMs=r['durationMs']))
 a=[r for r in details if r['model']==model and r['pauseMs']==int(pause) and r['partialMs']==int(partial) and r['vadMinSilenceMs']==int(silence)];n=total(a,'words');opened=total(a,'opened');false=total(a,'falseConfirmed')
 factors.append(dict(model=model,pauseMs=pause,partialMs=partial,vadMinSilenceMs=silence,cases=len(rs),words=n,opened=opened,openedPct=100*opened/n,falseConfirmed=false,falsePer1000=false*1000/n,unverifiedOrNotRead=total(a,'unverifiedOrNotRead'),early=early,p95AudioClockDelayVsNextCtcMs=p95(ds),decodeCalls=total(a,'decodeCalls'),partialCalls=total(a,'partialCalls'),redecodedAudioMultiplier=total(a,'redecodedAudioMs')/total(a,'durationMs')))
write('factor.csv',factors);write('factor-cases.csv',details)
print(json.dumps(dict(clean=len(comparisons),edited=len(edited),i2=len(i2),robust=len(robust),factorConfigurations=len(factors),factorCases=len(details))))
