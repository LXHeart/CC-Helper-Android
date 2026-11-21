import json,datetime,re
from pathlib import Path
p=Path(__file__).resolve().parent
rows=[]
def val(x):return json.loads(x) if isinstance(x,str) else x
def number(s):
 m=re.search(r'-?\d+(?:\.\d+)?',str(s));return float(m.group()) if m else None
for f in sorted(set(p.glob('*-overview.json'))|set(p.glob('*-saved-cold-read.json'))|set(p.glob('*-direct-mixed-cold-read.json'))):
 if f.name.startswith('TC017'):continue
 s=json.loads(f.read_text());
 if s['path']!='pages/overview/index':continue
 a=s['data'];st=s['storage'];db=val(st[0]['value']) if st[0]['exists'] else {'items':[],'weights':[],'ledgerEntries':[]};t=val(st[2]['value'])['tasks'] if st[2]['exists'] else [];day=datetime.datetime.fromisoformat(s['time'].replace('Z','+00:00')).astimezone(datetime.timezone(datetime.timedelta(hours=8))).date();d=day.isoformat();matches={};expected={};notes=[]
 items=db.get('items',[])
 if any(x is None for x in items):matches['itemGuard']=a['itemError'] is True;expected['itemError']=True
 else:
  active=[x for x in items if not x.get('handledAt')];dates=[x.get('directExpiry') for x in active if x.get('directExpiry')];future=(day+datetime.timedelta(days=db.get('threshold',7))).isoformat();expected['items']={'itemActive':len(active),'itemExpired':sum(x<d for x in dates),'itemExpiring':sum(d<=x<=future for x in dates)};matches['items']=all(a[k]==v for k,v in expected['items'].items())
 entries=db.get('ledgerEntries',[])
 if any(not isinstance(x.get('amountFen'),(int,float)) or x.get('date','')=='not-a-date' for x in entries):matches['ledgerGuard']=a['ledgerError'] is True;expected['ledgerError']=True
 else:
  current=[x for x in entries if x['date']==d];exp=sum(x['amountFen'] for x in current if x['type']=='expense')/100;inc=sum(x['amountFen'] for x in current if x['type']=='income')/100;expected['ledger']={'expense':exp,'income':inc,'count':len(current)};matches['ledger']=number(a['ledgerExpense'])==exp and number(a['ledgerIncome'])==inc and number(a['ledgerCountText'])==len(current)
 if any(x is None for x in t):notes.append('todo含null：错误态已归017/todo001；此时不以过滤后的数值核销031有效聚合')
 else:
  due=sum(not x['done'] and x.get('dueISO')==d for x in t);over=sum(bool(not x['done'] and x.get('dueISO') and x['dueISO']<d) for x in t);expected['todo']={'due':due,'overdue':over};matches['todo']=a['todoDue']==due and a['todoOverdue']==over
 weights=db.get('weights',[])
 if any(not isinstance(x.get('weightG'),(int,float)) for x in weights):matches['weightGuard']=a['weightError'] is True;expected['weightError']=True
 elif not weights:matches['weightEmpty']=a['weightValue']=='' and a['weightDeltaText']==''
 else:notes.append('本批合法多体重聚合原C031/E1048同参贡献，当前不另造排序预期')
 rows.append({'file':f.name,'at':s['time'],'expected':expected,'matches':matches,'allApplicableMatch':all(matches.values()),'notes':notes})
out={'asOf':datetime.datetime.now(datetime.timezone.utc).isoformat(),'observations':len(rows),'allApplicableMatch':all(x['allApplicableMatch'] for x in rows),'rows':rows};(p/'TC031-E2-aggregate-checks.json').write_text(json.dumps(out,ensure_ascii=False,indent=2));print(json.dumps({'observations':len(rows),'allApplicableMatch':out['allApplicableMatch'],'mismatches':[x['file'] for x in rows if not x['allApplicableMatch']]}))
