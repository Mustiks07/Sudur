#!/usr/bin/env python3
import os
"""All persisted speech is represented only by keys and fingerprints, not text."""
import csv,json,collections
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT', '/workspace/audio-audit'));out=root/'results'
def jl(name):
 p=out/name
 return [json.loads(l) for l in p.read_text().splitlines()] if p.exists() else []
def csvwrite(name,rows):
 if not rows:return
 with (out/name).open('w') as f:
  w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
def finalchecks(r,offline=False):return list({e['id']:e for e in (r['eval']['checks'] if offline else r['events']) if offline or e['type']=='CheckEvent'}.values())
def mistakes(r,offline=False):return [e for e in finalchecks(r,offline) if e['kind'] in ('omission','substitution','jump','insertion') and e['state'] in ('confirmed','disputed')]
def revealed(r):return {e['word'] for e in r['events'] if e['type']=='WordRevealed' and e['reason']=='heard'}
def pct(n,d):return n*100/d if d else None
def q95(xs):return float(np.percentile(xs,95)) if xs else None
corpus={r['id']:r for r in json.loads((out/'corpus.json').read_text())};meta={r['id']:r for r in json.loads((out/'experiments.json').read_text())} if (out/'experiments.json').exists() else {}
if (out/'extra-experiments.json').exists():meta.update({r['id']:r for r in json.loads((out/'extra-experiments.json').read_text())})
if (out/'long-robustness.json').exists():meta.update({r['id']:r for r in json.loads((out/'long-robustness.json').read_text())})
baselines={model:{r['id']:r for r in jl(f'ayah-{model}.jsonl')} for model in ('small','tiny')}
rows=[];delays=[];segrows=[]
for model in ('small','tiny'):
 for r in jl(f'pipeline-{model}.jsonl'):
  c=corpus[r['id']];isolated=[v for v in baselines[model].values() if v['reciter']==r['reciter'] and v['surah']==r['surah']];timings={}
  for a in c['ayahs']:
   b=baselines['small'][f"{r['reciter']}-{r['surah']}-{a['ayah']}"]
   for w in b['words']:
    if w['exact'] and w.get('startMs') is not None:timings[w['key']]={k:a['startMs']+w[k] for k in ['startMs','lastTokenMs','nextStartMs']}|{'fileEndMs':a['endMs']}
  early=[];nextdel=[];lastdel=[];ayahdel=[]
  for e in r['events']:
   if e['type']!='WordRevealed' or e['word'] not in timings:continue
   t=timings[e['word']];earlyflag=e['inputMs']<t['startMs']-250
   if earlyflag:early.append(e['word'])
   nextdel.append(e['readyMs']-t['nextStartMs']);lastdel.append(e['readyMs']-t['lastTokenMs']);ayahdel.append(e['readyMs']-t['fileEndMs'])
   delays.append(dict(model=model,case=r['id'],key=e['word'],openedAudioMs=e['inputMs'],simulatedReadyMs=e['readyMs'],ctcStartMs=t['startMs'],ctcLastStartMs=t['lastTokenMs'],nextCtcStartMs=t['nextStartMs'],ayahFileEndMs=t['fileEndMs'],earlyBy250ms=earlyflag,delayVsNextStartMs=nextdel[-1]))
  fs=finalchecks(r);uv={w for e in fs if e['state']=='unverified' for w in e['words']};N=len(r['expectedKeys']);R=revealed(r)
  finals={x['segment']:x for x in r['asr'] if x['final']};mismatch=[]
  for s in r['segments']:
   if s['id'] in finals:
    f=finals[s['id']];delta=f['audioEndMs']-s['audioEndMs'];mismatch.append(delta);segrows.append(dict(model=model,case=r['id'],segment=s['id'],selectedStartMs=s['audioStartMs'],selectedEndMs=s['audioEndMs'],asrStartMs=f['audioStartMs'],asrEndMs=f['audioEndMs'],endDifferenceMs=delta))
  rows.append(dict(model=model,case=r['id'],reciter=r['reciter'],surah=r['surah'],words=N,isolatedExact=sum(x['exact'] for x in isolated),revealed=len(R),revealedPct=pct(len(R),N),early=len(early),confirmedFalse=len(mistakes(r)),falsePer1000=len(mistakes(r))*1000/N,unverifiedWords=len(uv),refusalPct=pct(len(uv),N),evalConfirmedFalse=len(mistakes(r,True)),finalErrorWords=sum(w['outcome']=='error' for w in r['finished']['words']),p95ProxyDelayVsNextStartMs=q95(nextdel),p95ProxyDelayVsLastCtcMs=q95(lastdel),p95DelayVsAyahFileEndMs=q95(ayahdel),badQualityTransitions=sum(q['level']!='ok' for q in r['quality']),audioWasSuitable=r['finished']['audioWasSuitable'],segmentBoundaryMismatchGt40ms=sum(abs(x)>40 for x in mismatch),maxBoundaryMismatchMs=max(mismatch,default=0)))
csvwrite('clean.csv',rows);csvwrite('word-openings.csv',delays);csvwrite('segment-boundaries.csv',segrows)
# Per-person bootstrap: exploratory only, three professional reciters, not target-language users.
ci=[];rng=np.random.default_rng(20261130)
for model in ('small','tiny'):
 people=[]
 for rec in ('alafasy','husary','sudais'):
  rs=[r for r in rows if r['model']==model and r['reciter']==rec];people.append([sum(r['words'] for r in rs),sum(r['revealed'] for r in rs),sum(r['confirmedFalse'] for r in rs)])
 a=np.array(people);samples=a[rng.integers(0,3,(10000,3))].sum(axis=1)
 for name,values in [('openedPct',samples[:,1]/samples[:,0]*100),('falsePer1000',samples[:,2]/samples[:,0]*1000)]:ci.append(dict(model=model,metric=name,low=float(np.percentile(values,2.5)),high=float(np.percentile(values,97.5)),people=3,bootstrapSamples=10000))
csvwrite('exploratory-person-ci.csv',ci)
# Isolated model I-2: align against original passage, with sham control requirement.
i2=[]
for model in ('small','tiny'):
 rr={r['id']:r for r in jl(f'experiments-ayah-{model}.jsonl')+jl(f'extra-ayah-{model}.jsonl')}
 controls={r['id'].removesuffix('-donor-control'):r['exact']==1 for r in jl(f'donor-controls-{model}.jsonl')}
 for id,r in rr.items():
  c=meta[id]
  if c['condition']!='substitution':continue
  sham=rr.get(id.replace('-substitution','-sham'));sw=next((w for w in sham['words'] if w['key']==c['targetKey']),None) if sham else None
  w=next((w for w in r['words'] if w['key']==c['targetKey']),None);shamOK=bool(sw and sw['exact']);category='omitted'
  if w and w['hypIndex'] is not None:
   category='restoredExpected' if w['hash']==c['targetHash'] else 'heardDonor' if w['hash']==c['donorHash'] else 'other'
  donorAnywhere=any(w['hash']==c['donorHash'] for w in r['heard'])
  i2.append(dict(model=model,case=id,group=c['editGroup'],targetKey=c['targetKey'],donorKey=c['donorKey'],shamExact=shamOK,category=category,donorAnywhere=donorAnywhere,donorIsolatedExact=controls.get(id)))
csvwrite('i2.csv',i2)
# Session precision/recall on exact known edited location. An alarm elsewhere is false.
errs=[];robust=[]
for model in ('small','tiny'):
 for r in jl(f'experiments-pipeline-{model}.jsonl')+jl(f'extra-pipeline-{model}.jsonl')+jl(f'long-robustness-{model}.jsonl'):
  c=meta[r['id']];N=len(r['expectedKeys']);R=revealed(r);M=mistakes(r);key=c.get('targetKey');cond=c['condition'];unclear=cond=='selfCorrection' and not c.get('correctionWindowCertain',True);ignored=sum(unclear and key in e['words'] for e in M);M=[e for e in M if not (unclear and key in e['words'])];kind={'omission':'omission','substitution':'substitution'}.get(cond)
  # Repetitions and self-corrections are not mistakes. For jump match actual edited span and declared destination surah/ayah.
  def true(e):
   if cond=='jump':return e['kind']=='jump' and e['endMs']>=c['jumpStartMs'] and e['startMs']<=c['jumpEndMs'] and e['jumpTo'].split(':')[:2]==c['jumpTarget'].split(':')[:2]
   return kind is not None and key in e['words']
  good=[e for e in M if true(e)];uniqueTrue=min(1,len(good));uv={w for e in finalchecks(r) if e['state']=='unverified' for w in e['words']};badkeys={key} if kind else {w for w in r['expectedKeys'] if int(w.split(':')[1])==c['toAyah']} if cond=='jump' else set();correct=set(r['expectedKeys'])-badkeys-({key} if cond=='selfCorrection' else set());corrected=any(e['state']=='corrected' and key in e['words'] for e in finalchecks(r))
  errs.append(dict(model=model,case=r['id'],condition=cond,group=c.get('editGroup',''),targetKey=key,words=N,correctWords=len(correct),openedCorrect=len(R&correct),openedBad=len(R&badkeys),opened=len(R),confirmed=len(M),trueConfirmed=uniqueTrue,duplicateConfirmed=max(0,len(good)-1),falseConfirmed=len(M)-uniqueTrue,foundSameKind=any(e['kind']==kind and key in e['words'] for e in M) if kind else None,jumpFound=bool(good) if cond=='jump' else None,selfCorrected=corrected if cond=='selfCorrection' and not unclear else None,unclearCorrectionWindow=unclear,ignoredConfirmedOnUnclear=ignored,unverifiedWords=len(uv),audioWasSuitable=r['finished']['audioWasSuitable'],finalErrorWords=sum(w['outcome']=='error' for w in r['finished']['words'])))
  if '-robust-' in r['id']:robust.append(dict(model=model,case=r['id'],condition=cond,words=N,opened=len(R),openedPct=pct(len(R),N),falseConfirmed=len(M),unverifiedWords=len(uv),audioWasSuitable=r['finished']['audioWasSuitable'],badQualityTransitions=sum(q['level']!='ok' for q in r['quality']),decodeMs=r['decodeMs'],durationMs=r['durationMs']))
csvwrite('edited-cases.csv',errs);csvwrite('robustness.csv',robust)
sweeps=[]
for p in sorted(out.glob('sweep-*.jsonl')):
 for r in jl(p.name):
  sweeps.append(dict(variant=p.stem.removeprefix('sweep-'),case=r['id'],words=len(r['expectedKeys']),opened=len(revealed(r)),falseConfirmed=len(mistakes(r)),evalFalseConfirmed=len(mistakes(r,True)),decodeMs=r['decodeMs'],durationMs=r['durationMs']))
csvwrite('parameter-sweep.csv',sweeps)
print(json.dumps({'cleanCases':len(rows),'editedCases':len(errs),'I2':len(i2),'sweepCases':len(sweeps)}))
