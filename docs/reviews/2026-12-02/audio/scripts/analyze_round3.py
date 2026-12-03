#!/usr/bin/env python3
"""Recompute numeric/key-only tables; raw hypotheses stay in the private workspace."""
import os,json,csv,collections,subprocess,sys
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-rerun-2026-12-02'));old=Path(os.environ.get('AUDIT_PREVIOUS','/workspace/audio-rerun-2026-12-01'));out=root/'results';variants=[(300,500),(500,1000),(700,500)]
def jl(p):return [json.loads(l) for l in p.read_text().splitlines()] if p.exists() else []
def table(p):return list(csv.DictReader(p.open()))
def write(name,rows):
 if rows:
  with (out/name).open('w') as f:w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
def total(a,k):return sum(float(r[k]) for r in a)
def p95(a):return float(np.percentile(a,95)) if a else None
def checks(r):return list({e['id']:e for e in r['events'] if e['type']=='CheckEvent'}.values())
def mistakes(r):return [e for e in checks(r) if e['kind'] in ['omission','substitution','insertion','jump'] and e['state'] in ['confirmed','disputed']]
def reveals(r):return {e['word'] for e in r['events'] if e['type']=='WordRevealed' and e['reason']=='heard'}
# Reuse the exact Dec01 metric definitions for paired comparisons.
clean=[];edited=[];robust=[];i2=[];details=[];deltas=[];equivalence=[];evaldeltas=[]
for pause,partial in variants:
 variant=f'p{pause}-i{partial}-s10';view=root/'analysis'/variant;vout=view/'results';vout.mkdir(parents=True,exist_ok=True)
 for p in out.glob('*.json'):
  if not (vout/p.name).exists():(vout/p.name).symlink_to(p)
 for model in ['small','tiny']:
  for stem in ['pipeline','experiments-pipeline','extra-pipeline','long-robustness']:
   link=vout/f'{stem}-{model}.jsonl';target=out/f'{stem}-{model}-{variant}.jsonl'
   if not link.exists():link.symlink_to(target)
  for stem in ['ayah','experiments-ayah','extra-ayah','donor-controls']:
   link=vout/f'{stem}-{model}.jsonl'
   if not link.exists():link.symlink_to(out/f'{stem}-{model}.jsonl')
 subprocess.run([sys.executable,str(root/'scripts/summarize.py')],env=dict(os.environ,AUDIT_ROOT=str(view)),check=True)
 for model in ['small','tiny']:
  raw=jl(out/f'pipeline-{model}-{variant}.jsonl');prior={r['id']:r for r in jl(old/'results'/f'factor-{model}-{variant}.jsonl')};cs=[r for r in table(vout/'clean.csv') if r['model']==model];delay=[];audiodelay=[]
  for r in table(vout/'word-openings.csv'):
   if r['model']==model:delay.append(float(r['delayVsNextStartMs']));audiodelay.append(float(r['openedAudioMs'])-float(r['nextCtcStartMs']))
  states=collections.Counter(w['outcome'] for r in raw for w in r['finished']['words']);n=total(cs,'words');opened=total(cs,'revealed');false=total(cs,'confirmedFalse')
  c=dict(model=model,pauseMs=pause,partialMs=partial,vadMinSilenceMs=10,cases=len(cs),words=int(n),opened=int(opened),openedPct=100*opened/n,falseConfirmed=int(false),falsePer1000=false*1000/n,early=int(total(cs,'early')),explicitUnverified=int(total(cs,'unverifiedWords')),unverifiedOrNotRead=states['unverified']+states['notRead'],evalFalseConfirmed=int(total(cs,'evalConfirmedFalse')),finalErrorWords=int(total(cs,'finalErrorWords')),suitable=sum(r['finished']['audioWasSuitable'] for r in raw),p95AudioClockDelayMs=p95(audiodelay),p95SimulatedReadyDelayMs=p95(delay),decodeCalls=sum(len(r['asr']) for r in raw),partialCalls=sum(not a['final'] for r in raw for a in r['asr']),redecodedAudioMultiplier=sum(a['audioEndMs']-a['audioStartMs'] for r in raw for a in r['asr'])/sum(r['durationMs'] for r in raw),segmentMismatchGt40ms=int(total(cs,'segmentBoundaryMismatchGt40ms')));clean.append(c)
  for row in cs:details.append(dict(pauseMs=pause,partialMs=partial,**row))
  ers=[r for r in table(vout/'edited-cases.csv') if r['model']==model and '-robust-' not in r['case']]
  for cond in ['ALL']+sorted({r['condition'] for r in ers}):
   a=[r for r in ers if cond=='ALL' or r['condition']==cond];tp=total(a,'trueConfirmed');count=total(a,'confirmed');gold=sum(r['condition'] in ['omission','substitution','jump'] for r in a);sc=[r for r in a if r['selfCorrected'] in ['True','False']]
   edited.append(dict(model=model,pauseMs=pause,partialMs=partial,condition=cond,cases=len(a),errorCases=gold,confirmed=int(count),trueLocationConfirmed=int(tp),falseConfirmed=int(total(a,'falseConfirmed')),precisionLocationPct=tp*100/count if count else None,recallLocationPct=tp*100/gold if gold else None,sameKindDetected=sum(r['foundSameKind']=='True' or r['jumpFound']=='True' for r in a),openedBad=int(total(a,'openedBad')),selfCorrectionEligible=len(sc),selfCorrected=sum(r['selfCorrected']=='True' for r in sc)))
  rr=[r for r in table(vout/'robustness.csv') if r['model']==model]
  for cond in sorted({r['condition'] for r in rr}):
   a=[r for r in rr if r['condition']==cond];N=total(a,'words');robust.append(dict(model=model,pauseMs=pause,partialMs=partial,condition=cond,cases=len(a),words=int(N),opened=int(total(a,'opened')),openedPct=total(a,'opened')*100/N,falseConfirmed=int(total(a,'falseConfirmed')),unverifiedWords=int(total(a,'unverifiedWords')),suitable=sum(r['audioWasSuitable']=='True' for r in a)))
  if pause==300:
   ii=[r for r in table(vout/'i2.csv') if r['model']==model]
   for group in ['ALL']+sorted({r['group'] for r in ii}):
    a=[r for r in ii if group=='ALL' or r['group']==group];i2.append(dict(model=model,group=group,cases=len(a),shamExact=sum(r['shamExact']=='True' for r in a),donorIsolatedExact=sum(r['donorIsolatedExact']=='True' for r in a),restoredExpected=sum(r['category']=='restoredExpected' for r in a),heardDonor=sum(r['category']=='heardDonor' for r in a),otherOrOmitted=sum(r['category'] not in ['restoredExpected','heardDonor'] for r in a),restoredWithExactDonorControl=sum(r['category']=='restoredExpected' and r['donorIsolatedExact']=='True' for r in a)))
  for r in raw:
   b=prior[r['id']];deltas.append(dict(model=model,pauseMs=pause,partialMs=partial,case=r['id'],oldOpened=len(reveals(b)),newOpened=len(reveals(r)),oldFalse=len(mistakes(b)),newFalse=len(mistakes(r)),sameRevealKeys=reveals(b)==reveals(r),sameSegments=b['segments']==r['segments'],sameFinishedWords=b['finished']['words']==r['finished']['words']))
  pairs=[('clean',raw,prior)]
  if pause==300:
   for stem in ['experiments-pipeline','extra-pipeline','long-robustness']:
    pairs.append((stem,jl(out/f'{stem}-{model}-{variant}.jsonl'),{r['id']:r for r in jl(old/'results'/f'{stem}-{model}.jsonl')}))
  for label,rs,prev in pairs:
   for r in rs:
    b=prev[r['id']]
    for key,value in r['eval']['metrics'].items():
     before=b['eval']['metrics'].get(key)
     if value!=before:evaldeltas.append(dict(model=model,pauseMs=pause,partialMs=partial,group=label,case=r['id'],metric=key,old=before,new=value))
    # Ignore runtime cost/ready/delivery, retain acoustic evidence and algorithm outputs.
    def stable_events(row):return [{k:v for k,v in e.items() if k not in ['readyMs','wallDeliveryMs']} for e in row['events']]
    equivalence.append(dict(model=model,variant=variant,group=label,case=r['id'],sameAcousticEvents=stable_events(r)==stable_events(b),sameFinalWords=r['finished']['words']==b['finished']['words'],sameSegments=r['segments']==b['segments']))
# Confirm chunking the isolated input did not change any final model hypothesis/alignment.
isolated=[]
for model in ['small','tiny']:
 for stem in ['ayah','experiments-ayah','extra-ayah','robustness-ayah','donor-controls','extra-baseline']:
  prior={r['id']:r for r in jl(old/'results'/f'{stem}-{model}.jsonl')}
  for r in jl(out/f'{stem}-{model}.jsonl'):
   b=prior[r['id']];keys=[k for k in ['heard','words','exact','expectedKeys'] if k in r];isolated.append(dict(model=model,group=stem,case=r['id'],sameFinalEvidence=all(r[k]==b[k] for k in keys)))
write('round3-clean.csv',clean);write('round3-clean-cases.csv',details);write('round3-edited.csv',edited);write('round3-robustness.csv',robust);write('round3-i2.csv',i2);write('round3-paired-clean.csv',deltas);write('round3-eval-metric-changes.csv',evaldeltas);write('round3-event-equivalence.csv',equivalence);write('round3-isolated-equivalence.csv',isolated)
# Serial host performance and paced source, independently from accuracy runs.
perf=[];lat=[];wordlat=[];control=out/'control-status.json';statuses=json.loads(control.read_text()) if control.exists() else [];corpus={r['id']:r for r in json.loads((out/'corpus.json').read_text())};base={r['id']:r for r in jl(out/'ayah-small.jsonl')}
for st in statuses:
 if st['exit']:continue
 for r in jl(out/f"{st['config']}.jsonl"):
  if st['mode']=='performance':
   a=r['asr'];perf.append(dict(model=st['model'],pauseMs=st['pauseMs'],partialMs=st['partialMs'],case=r['id'],durationMs=r['durationMs'],decodeMs=r['decodeMs'],decodeWorkloadRTF=r['decodeMs']/r['durationMs'],decodeCalls=len(a),partialCalls=sum(not x['final'] for x in a),redecodedAudioMultiplier=sum(x['audioEndMs']-x['audioStartMs'] for x in a)/r['durationMs'],maxRssMiB=st['maxRssKiB']/1024))
  else:
   c=corpus[r['id']];times={}
   for ay in c['ayahs']:
    for w in base[f"{c['reciter']}-{c['surah']}-{ay['ayah']}"]['words']:
     if w['exact'] and w.get('startMs') is not None:times[w['key']]=(w['startMs']+ay['startMs'],w['nextStartMs']+ay['startMs'])
   ds=[]
   for e in r['events']:
    if e['type']=='WordRevealed' and e['word'] in times:
     start,nxt=times[e['word']];d=e['wallDeliveryMs']-nxt;ds.append(d);wordlat.append(dict(model=st['model'],pauseMs=st['pauseMs'],partialMs=st['partialMs'],case=r['id'],key=e['word'],wallDeliveryMs=e['wallDeliveryMs'],nextCtcStartMs=nxt,proxyDelayMs=d))
   lat.append(dict(model=st['model'],pauseMs=st['pauseMs'],partialMs=st['partialMs'],case=r['id'],words=len(r['expectedKeys']),opened=len(reveals(r)),p95ProxyDelayMs=p95(ds),negativeProxySamples=sum(x<0 for x in ds),samples=len(ds),errors=len(r['errors'])))
write('round3-performance.csv',perf);write('round3-realtime.csv',lat);write('round3-realtime-word-openings.csv',wordlat)
print(json.dumps(dict(cleanConfigs=len(clean),pairedCases=len(equivalence),sameAcousticEvents=sum(x['sameAcousticEvents'] for x in equivalence),sameFinalWords=sum(x['sameFinalWords'] for x in equivalence),isolatedCases=len(isolated),identicalIsolated=sum(x['sameFinalEvidence'] for x in isolated),metricChanges=len(evaldeltas),performanceCases=len(perf),realtimeCases=len(lat))))
