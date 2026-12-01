#!/usr/bin/env python3
import os,csv
from pathlib import Path
import numpy as np
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-audit'));rows=list(csv.DictReader((root/'results/edited-cases.csv').open()));out=[];rng=np.random.default_rng(20261130)
def num(r,k):return int(float(r[k])) if r[k] else 0
conditions=['sham','omission','substitution','selfCorrection','repetition','pause','restart','jump']
for model in ['small','tiny']:
 people=[]
 for person in ['alafasy','husary','sudais']:
  rs=[r for r in rows if r['model']==model and r['case'].startswith(person+'-') and r['condition'] in conditions]
  om=[r for r in rs if r['condition']=='omission'];sub=[r for r in rs if r['condition']=='substitution'];sc=[r for r in rs if r['condition']=='selfCorrection' and r['selfCorrected']!=''];j=[r for r in rs if r['condition']=='jump'];bad=om+sub
  people.append([sum(num(r,'trueConfirmed') for r in rs),sum(num(r,'trueConfirmed')+num(r,'falseConfirmed') for r in rs),sum(r['foundSameKind']=='True' for r in om),len(om),sum(r['foundSameKind']=='True' for r in sub),len(sub),sum(r['selfCorrected']=='True' for r in sc),len(sc),sum(r['jumpFound']=='True' for r in j),len(j),sum(num(r,'openedBad') for r in bad),sum(num(r,'opened') for r in bad)])
 a=np.array(people);samples=a[rng.integers(0,3,(10000,3))].sum(axis=1);pooled=a.sum(axis=0)
 for name,i in [('precision',0),('omissionRecall',2),('substitutionRecall',4),('selfCorrectionRecall',6),('jumpRecall',8),('extraOpeningRate',10)]:
  valid=samples[samples[:,i+1]>0];vals=valid[:,i]/valid[:,i+1]*100
  out.append(dict(model=model,metric=name,numerator=int(pooled[i]),denominator=int(pooled[i+1]),percent=float(pooled[i]/pooled[i+1]*100),ciLow=float(np.percentile(vals,2.5)),ciHigh=float(np.percentile(vals,97.5)),people=3,bootstrapSamples=10000,validSamples=len(valid)))
with (root/'results/edited-person-ci.csv').open('w') as f:w=csv.DictWriter(f,fieldnames=list(out[0]));w.writeheader();w.writerows(out)
