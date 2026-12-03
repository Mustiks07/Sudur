import json,sys
def load(p): return {r['name']:r for r in (json.loads(l) for l in open(p)) if 'name' in r}
a,b=load(sys.argv[1]),load(sys.argv[2])
def lcs(x,y):
  prev=[0]*(len(y)+1)
  for u in x:
    cur=[0]
    for j,v in enumerate(y): cur.append(prev[j]+1 if u==v else max(prev[j+1],cur[j]))
    prev=cur
  return prev[-1]
kinds={}
for n,r in b.items():
  k=r['kind']; kinds.setdefault(k,[]).append(n)
print('| Вариант | Записей | Речь в отрезках VAD | Честно до (main) | Честно после | Молча потеряно до → после | Слова ASR: VAD | Слова ASR: VAD + резервный путь (после) |')
print('|---|---|---|---|---|---|---|---|')
for k,names in kinds.items():
  if k=='control': continue
  sp=sum(b[n]['speechMs'] for n in names)
  seg=sum(b[n]['segmentedSpeechMs'] for n in names)/sp
  ha=sum(a[n]['honestSpeechMs'] for n in names)/sp
  hb=sum(b[n]['honestSpeechMs'] for n in names)/sp
  ref=0;mv=0;mf=0
  for n in names:
    rr=b[n.split('-')[0]+'-clean']['vadWords'];ref+=len(rr)
    mv+=lcs(rr,b[n]['vadWords']);mf+=lcs(rr,b[n]['fallbackWords'])
  print(f'| {k} | {len(names)} | {seg:.1%} | {ha:.1%} | {hb:.1%} | {1-ha:.1%} → {1-hb:.1%} | {mv/ref:.1%} | {mf/ref:.1%} |')
print()
print('| Контроль без речи | Отрезков VAD, мс | «Тихо» до, мс | «Тихо» после, мс | Слов ASR в резервном пути |')
print('|---|---|---|---|---|')
for n in kinds['control']:
  print(f"| {n} | {b[n]['segmentMs']} | {a[n]['flaggedMs']} | {b[n]['flaggedMs']} | {len(b[n]['fallbackWords'])} |")
ca=[a[n]['processingMsPerAudioSecond'] for n in a];cb=[b[n]['processingMsPerAudioSecond'] for n in b]
print(f"\nСтоимость VAD+конвейер, мс на секунду звука: до {sum(ca)/len(ca):.2f}, после {sum(cb)/len(cb):.2f}")
