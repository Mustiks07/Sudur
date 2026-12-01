#!/usr/bin/env python3
import os,json,hashlib,csv
from pathlib import Path
root=Path(os.environ.get('AUDIT_ROOT','/workspace/audio-rerun-2026-12-01'));p=root/'results';rows=[]
statuses=json.loads((p/'run-status.json').read_text());serial=json.loads((p/'serial-run-status.json').read_text());candidate=json.loads((p/'candidate-run-status.json').read_text())
names=[x['config'] for x in statuses]+[f"{x['mode']}-{x['model']}" for x in serial]+[x['config'] for x in candidate]
assert len(names)==76 and all(x.get('exit',x.get('exitCode'))==0 for x in statuses+serial+candidate)
for name in names:
 cfg=json.loads((root/'scripts'/f'{name}.json').read_text());items=json.loads(Path(cfg['input']).read_text());select=cfg.get('ids');expected=[str(c.get('id',f"{c['reciter']}-{c['surah']}-{c.get('ayah')}")) for c in items];expected=[x for x in expected if select is None or x in select];rs=[json.loads(l) for l in Path(cfg['output']).read_text().splitlines()];ids=[r['id'] for r in rs]
 assert len(ids)==len(set(ids)) and ids==expected,(name,len(ids),len(expected))
 errors=sum(len(r.get('errors',[])) for r in rs);assert errors==0,(name,errors)
 if cfg.get('mode')!='ayah':assert all(r.get('finished') is not None for r in rs),name
 rows.append(dict(config=name,cases=len(rs),errors=errors,inputSha256=hashlib.sha256(Path(cfg['input']).read_bytes()).hexdigest(),configSha256=hashlib.sha256((root/'scripts'/f'{name}.json').read_bytes()).hexdigest(),outputSha256=hashlib.sha256(Path(cfg['output']).read_bytes()).hexdigest()))
with (p/'validated-runs.csv').open('w') as f:w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
summary=dict(batches=len(rows),cases=sum(r['cases'] for r in rows),errors=0,duplicateIds=0,incompleteSessions=0,outputs='private local full traces; public copies redact ASR payloads')
(p/'validation.json').write_text(json.dumps(summary,indent=2));print(summary)
