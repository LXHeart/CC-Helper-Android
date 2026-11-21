import json,pathlib,datetime,calendar,decimal
p=pathlib.Path(__file__).parent
rows=[]
checks=json.loads((p/'TC031-checks.json').read_text())
def plus(s,n,u):
 if not s or n in ['',None]:return None
 try:
  d=datetime.date.fromisoformat(s);n=int(n)
  if u=='d':return d+datetime.timedelta(days=n)
  months=d.year*12+d.month-1+n*(12 if u=='y' else 1)
  y,m=divmod(months,12);m+=1
  return datetime.date(y,m,min(d.day,calendar.monthrange(y,m)[1]))
 except (ValueError,TypeError,OverflowError):return None
def obj(v):return json.loads(v) if isinstance(v,str) else v
def fmt1(x):return str(decimal.Decimal(str(x)).quantize(decimal.Decimal('0.1'),rounding=decimal.ROUND_HALF_UP))
for old in checks:
 n=old['name'];s=json.loads((p/(n+'.json')).read_text());a=s['data'];D=datetime.datetime.fromisoformat(s['time'].replace('Z','+00:00')).astimezone(datetime.timezone(datetime.timedelta(hours=8))).date();ds=D.isoformat()
 db=obj(s['storage'][0]['value']) if s['storage'][0]['exists'] else {}
 todo=obj(s['storage'][2]['value']) if s['storage'][2]['exists'] else {'tasks':[]}
 its=[]
 for it in db.get('items',[]):
  if it.get('handledAt'):continue
  ex=[plus(it.get('prod'),it.get('shelfVal'),it.get('shelfUnit')),plus(it.get('openDate'),it.get('openVal'),it.get('openUnit'))]
  if it.get('directExpiry'):ex.append(datetime.date.fromisoformat(it['directExpiry']))
  ex=[x for x in ex if x];e=min(ex) if ex else None
  status='invalid' if e is None else 'expired' if e<D else 'expiring' if e<=D+datetime.timedelta(days=db.get('threshold',7)) else 'normal'
  its.append({'id':it['id'],'expiry':e.isoformat() if e else None,'status':status})
 items={'expired':sum(x['status']=='expired' for x in its),'expiring':sum(x['status']=='expiring' for x in its),'active':len(its)}
 ledger=[x for x in db.get('ledgerEntries',[]) if x['date']==ds]
 ts=todo.get('tasks',[]);ws=sorted(db.get('weights',[]),key=lambda x:(x['date'],x['createdAt']),reverse=True)
 unit=db.get('weightSettings',{}).get('unit','jin');scale={'jin':500,'kg':1000,'lb':453.59237}[unit];label={'jin':'斤','kg':'公斤','lb':'磅'}[unit]
 latest=ws[0] if ws else None;delta=(ws[0]['weightG']-ws[1]['weightG'])/scale if len(ws)>1 else None
 expected={'businessDate':ds,'items':items,'itemDetails':its,'expenseFen':sum(x['amountFen'] for x in ledger if x['type']=='expense'),'incomeFen':sum(x['amountFen'] for x in ledger if x['type']=='income'),'ledgerCount':len(ledger),'todoDue':sum(not x['done'] and x.get('dueISO')==ds for x in ts),'todoOverdue':sum(not x['done'] and bool(x.get('dueISO')) and x['dueISO']<ds for x in ts),'latestId':latest['id'] if latest else None,'latestDate':latest['date'] if latest else None,'weightValue':fmt1(latest['weightG']/scale) if latest else '', 'delta':None if delta is None else fmt1(delta),'unit':unit}
 actual={k:a.get(k) for k in ['itemExpired','itemExpiring','itemActive','ledgerExpense','ledgerIncome','ledgerCountText','todoDue','todoOverdue','weightValue','weightUnit','weightDate','weightDeltaText','weightLabel','weightHint']}
 match={'items':a['itemExpired']==items['expired'] and a['itemExpiring']==items['expiring'] and a['itemActive']==items['active'],'expense':a['ledgerExpense']=='¥'+format(expected['expenseFen']/100,'.2f'),'income':a['ledgerIncome']=='今日收入 ¥'+format(expected['incomeFen']/100,'.2f'),'count':a['ledgerCountText']==f'今日 {len(ledger)} 笔','todo':a['todoDue']==expected['todoDue'] and a['todoOverdue']==expected['todoOverdue'],'weight':(a['weightValue']=='' if latest is None else float(a['weightValue'])==float(expected['weightValue'])),'delta':(a['weightDeltaText']=='' if delta is None else a['weightDeltaText'].startswith('较上次 ') and a['weightDeltaText'].endswith(' '+label) and float(a['weightDeltaText'].split(' ')[1])==float(fmt1(delta))),'unit':not latest or a['weightUnit']==label,'date':not latest or a['weightDate']==f'{int(latest["date"][5:7])}月{int(latest["date"][8:10])}日'}
 rows.append({'source':n+'.json','expected':expected,'actual':actual,'match':match,'allMatch':all(match.values())})
out={'time':datetime.datetime.now(datetime.timezone.utc).isoformat(),'oracleSources':['docs/requirements/project/prd.md#F9.3','docs/requirements/expiry/prd.md#6.1-6.2'],'correction':'Historical first six independent itemActive expectations incorrectly used normal status instead of all unhandled. Raw historical evidence retained. This file independently recomputes every raw snapshot using its captured Asia/Shanghai business day and full calendar expiry rules. No business module imported.','count':len(rows),'allMatch':all(x['allMatch'] for x in rows),'rows':rows}
(p/'TC031-reconciled-checks.json').write_text(json.dumps(out,ensure_ascii=False,indent=2))
print(json.dumps({'count':len(rows),'allMatch':out['allMatch'],'mismatches':[(x['source'],x['match']) for x in rows if not x['allMatch']]},ensure_ascii=False))
