import json, hashlib, pathlib, datetime, re
B=pathlib.Path(__file__).resolve().parent
F=B.parent
R=B.parent.parent/'rounds/regress-test15/results-mini-segment3-20261120.md'
inputs=[
('ledger-new','regress-test15-segment1/R15-002-L01-overview.json'),
('todo-initial','regress-test15-segment1/R15-003-T01-overview-initial.json'),
('todo-done','regress-test15-segment1/R15-003-T01-overview-done.json'),
('weight-one','regress-test15-segment1/R15-004-W01-overview.json'),
('scan-fail-threshold-cold','regress-test15-segment2/R15-047-E01-cold-read.json'),
('ledger-repair-not-a-date','regress-test15-segment3/R15-043-L01-overview-after.json'),
('ledger-repair-impossible-date','regress-test15-segment3/R15-043-L02-overview-after.json'),
('weight-new-many','regress-test15-segment3/R15-029-W01-overview-after.json'),
('weight-edit','regress-test15-segment3/R15-029-W02-overview-after.json'),
('weight-history','regress-test15-segment3/R15-029-W07-stats-initial.json'),
('weight-history-new','regress-test15-segment3/R15-029-W07-stats-overview-after.json'),
('weight-delete-bad-side','regress-test15-segment3/R15-048-W01-overview-delete.json'),
('todo-undo','regress-test15-segment3/R15-031-M01-undo-supp-overview.json'),
('allclear','regress-test15-segment3/R15-031-M01-allclear-supp-overview.json')]
def parse(x,default):
 if not x['exists']:return default
 return json.loads(x['value']) if isinstance(x['value'],str) else x['value']
def date(s):
 try:return datetime.date.fromisoformat(s) if isinstance(s,str) and re.fullmatch(r'\d{4}-\d{2}-\d{2}',s) else None
 except ValueError:return None
def integer(x):return isinstance(x,int) and not isinstance(x,bool)
def main(source):
 o=json.loads(source.read_text()); today=datetime.datetime.fromisoformat(o['time'].replace('Z','+00:00')).astimezone(datetime.timezone(datetime.timedelta(hours=8))).date(); db=parse(o['storage'][0],{}); todo=parse(o['storage'][2],{'tasks':[]}); ts=todo if isinstance(todo,list) else todo['tasks']; a=o['data']; checks={'actualOverview':o['path']=='pages/overview/index'}; expected={}; values={}
 items=db.get('items',[]); active=[i for i in items if not i.get('handledAt')]; exp=[(date(i.get('directExpiry')),i) for i in active]; expected.update(itemError=False,itemActive=len(active),itemExpired=sum(d is not None and d<today for d,i in exp),itemExpiring=sum(d is not None and 0<=(d-today).days<=db.get('threshold',7) for d,i in exp))
 led=db.get('ledgerEntries',[]); bad=any(not integer(x.get('amountFen')) or not date(x.get('date')) for x in led); expected['ledgerError']=bad
 if not bad:
  rows=[x for x in led if date(x['date'])==today];expense=sum(x['amountFen'] for x in rows if x['type']=='expense'); income=sum(x['amountFen'] for x in rows if x['type']=='income');expected.update(ledgerExpense=f'¥{expense//100}.{expense%100:02d}',ledgerIncome=f'今日收入 ¥{income//100}.{income%100:02d}',ledgerCountText=f'今日 {len(rows)} 笔');values['ledgerIntegerFen']={'expense':expense,'income':income,'todayCount':len(rows),'historyCount':len(led)-len(rows)}
 expected.update(todoError=False,todoDue=sum(not t['done'] and date(t.get('dueISO'))==today for t in ts),todoOverdue=sum(not t['done'] and date(t.get('dueISO')) is not None and date(t.get('dueISO'))<today for t in ts))
 ws=db.get('weights',[]); bad=any(not integer(w.get('weightG')) or not date(w.get('date')) for w in ws);expected['weightError']=bad
 if not bad:
  ws=sorted(ws,key=lambda w:(w['date'],w.get('createdAt',0)),reverse=True)
  if not ws:expected.update(weightValue='',weightDeltaText='')
  else:
   unit=db.get('weightSettings',{}).get('unit','kg');factor=500 if unit=='jin' else 1000;expected['weightUnit']='斤' if unit=='jin' else '公斤';expected['weightLabel']='今日体重' if date(ws[0]['date'])==today else '上次体重';num=round(ws[0]['weightG']/factor,1);checks['weightValueFromGrams']=float(a['weightValue'])==num;values['weightLatestId']=ws[0]['id'];values['weightG']=ws[0]['weightG'];values['weightValue']=num
   if len(ws)>1:
    diff=ws[0]['weightG']-ws[1]['weightG'];want=round(diff/factor,1);got=re.search(r'[+\-−]?\d+(?:\.\d+)?',a['weightDeltaText']);checks['weightDeltaFromGramDifference']=bool(got) and float(got.group().replace('−','-'))==want;values['deltaG']=diff;values['deltaValue']=want
   else:expected['weightDeltaText']=''
 for k,v in expected.items():checks[k]=a.get(k)==v
 return {'source':str(source),'sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'time':o['time'],'localDate':str(today),'pageId':o['pageId'],'expected':expected,'actual':{k:a.get(k) for k in expected},'independentValues':values,'checks':checks,'status':'PASS' if all(checks.values()) else 'FAIL'}
results=[]
for member,path in inputs:
 r=main(F/path);r['member']=member;results.append(r)
 out=B/('R15-031-M01-'+member+'-oracle.json');out.write_text(json.dumps(r,ensure_ascii=False,indent=2))
 with R.open('a') as f:f.write(f"\n|R15-031-M01/{member}/independent-four-cards|{r['time']} / reuse actual run|离线独立按当时原wx同键新读计算；真实overview原件|{json.dumps(r['checks'],ensure_ascii=False)}|{r['status']}|{out.name}; {path}|\n")
(B/'R15-031-M01-oracle-index.json').write_text(json.dumps({'method':'原始存储独立计算，未调用生产聚合；金额整数分、体重业务日期与createdAt排序后克相减；当前真实总览对照','results':results},ensure_ascii=False,indent=2))
print(json.dumps([{'member':r['member'],'status':r['status'],'false':[k for k,v in r['checks'].items() if not v]} for r in results],ensure_ascii=False,indent=2))
