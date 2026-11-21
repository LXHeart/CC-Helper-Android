"""AD016 only. The harness borrows the frozen CLI helpers and key isolation checks."""
import pathlib, sys, json, hashlib, subprocess, datetime
E=pathlib.Path(__file__).resolve().parent
base=(E/'cr1-qa-ide.py').read_text().replace('cr1-qa-ide-events.jsonl','cr3-qa-ledger-draft.jsonl').replace('qa2_checkpoint','cr3_ledger_draft_checkpoint')
exec(base[:base.index("if step=='pre':")]); original_steps=base[base.index("if step=='pre':"):]
project=E.parents[4]
files=json.loads((E/'cr3-recheck-baseline.json').read_text())['files']; hashes={f['path']:f['sha256'] for f in files}; sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest(); sync={f['path']:f for f in json.loads((E/'cr3-root-ide-sync.json').read_text())}
selected=['miniprogram/'+s for s in ['pages/ledger/add.js','pages/ledger/add.wxml','pages/settings/index.js','pages/settings/index.wxml','utils/todo-store.js','utils/storage-runtime.js','utils/storage.js','utils/ai.js']]
for name in selected:
    assert sha(project/name)==hashes[name]
    mapped=identity['key_changes'].get(name.removeprefix('miniprogram/')); assert sha(lab/name)==(mapped['lab_sha256'] if mapped else hashes[name]); assert not mapped or mapped['original_sha256']==hashes[name]
for name,row in sync.items(): assert sha(project/name)==row['production'] and sha(lab/name)==row['isolated']
fi=identity['file_isolation'];assert sha(lab/'miniprogram'/fi['source'])==fi['lab_sha256']
read_state='''const a=getApp(),s=a.__ledgerQA,p=active(),items=JSON.parse(G(K[0])).ledgerEntries;return {same:s.form===p,route:p.route,editing:!!p.data.editing,formAmount:p.data.form.amount,instanceAmount:p.amountText,entries:items.map(x=>[x.id,x.amountFen]),matches:K.map((k,i)=>eq(s.before[i],present(k)?{v:G(k)}:null)),tasks:present(K[3])?G(K[3]).tasks.length:0,tokenPresent:present(K[2]),faults:s.faults,removes:s.removes,dialogs:s.dialogs,feedback:s.feedback.slice(-1)};'''
if step=='pre':
    state=out(ev('return {route:active().route,sdk:wx.getAppBaseInfo().SDKVersion,main:present(K[0]),backup:present(B),journal:present(K[5]),probe:!!getApp().__ledgerQA};'));assert state=={'route':'pages/overview/index','sdk':'3.18.0','main':True,'backup':False,'journal':False,'probe':False}
elif step=='seed':
    assert out(ev('''if(present(B)||present(K[5])||!present(K[0]))throw Error('unexpected baseline');const original=K.map(k=>present(k)?{present:true,value:G(k)}:{present:false}), db=JSON.parse(G(K[0]));db.analytics=false;db.ledgerEntries=[{id:'qa-older',amountFen:980,type:'expense',date:'2026-11-17',categoryId:'food',createdAt:1}];db.items=[{id:'qa-item',name:'保留样本',cat:'c_food',createdAt:1}];db.weights=[{id:'qa-weight',weightG:64000,unit:'kg',date:'2026-11-17',createdAt:1}];S(B,{original});S(K[0],JSON.stringify(db));S(K[1],'{ "everAdded":4 }');D(K[2]);S(K[3],{version:1,updatedAt:1,tasks:[{id:'sample',title:'待清除样本',dueISO:'',done:false,createdAt:1}]});S(K[4],'qa-quarantine');return present(B);'''));run('simulator_refresh')
elif step=='form':
    ready=out(ev('return getApp().globalData.ready.then(r=>({route:active().route,backup:present(B),writable:r.writable,ready:JSON.parse(G(K[0])).ledgerEntries[0].amountFen===980}));'));assert ready['ready'] and ready['backup'] and ready['writable'];tap('.q-ledger');action('input','.value-input','--value','123.45');r=out(ev('const p=active();getApp().__ledgerQA={form:p,dialogs:[],feedback:[],faults:0,removes:0};return {route:p.route,editing:!!p.data.editing,formAmount:p.data.form.amount,instanceAmount:p.amountText};'));assert r=={'route':'pages/ledger/add','editing':False,'formAmount':'123.45','instanceAmount':'123.45'};tap('.quick-note-go')
elif step=='baseline':
    # Save an ephemeral synthetic marker through the form once before testing the three branches.
    action('input','.ai-key-input','--value','sk-' + 'qa-ledger-isolated-sample-123456');tap('.key-btn');r=out(ev('''const s=getApp().__ledgerQA,p=active();return {route:p.route,inSettings:p.focus==='common',keySet:present(K[2])&&G(K[2])==='sk-' + 'qa-ledger-isolated-sample-123456',entries:JSON.parse(G(K[0])).ledgerEntries.map(x=>x.amountFen)};'''));assert r['inSettings'] and r['keySet'] and r['entries']==[980]
    assert out(ev('''const s=getApp().__ledgerQA;s.before=K.map(k=>present(k)?{v:G(k)}:null);s.orig={showModal:wx.showModal,removeStorage:wx.removeStorage,showToast:wx.showToast};wx.showModal=o=>{if(active().route!=='pages/settings/index'||active().focus!=='todo'||!o.content.includes('只清待办')||s.modal)throw Error('unexpected dialog');s.modal=o;};wx.removeStorage=o=>{if(o.key===K[3]){s.removes++;if(s.fail){s.fail=false;s.faults++;o.fail({errMsg:'removeStorage:fail synthetic'});return;}}return s.orig.removeStorage.call(wx,o);};wx.showToast=o=>{s.feedback.push(o.title);return s.orig.showToast.call(wx,o);};return true;'''))
elif step in ['cancel','failure','success']:
    if step!='cancel': nav('/pages/settings/index?focus=common')
    tap('.chip[data-key="todo"]');tap('.row.tap.danger');confirm=step!='cancel'; fail=step=='failure'
    r=out(ev('const s=getApp().__ledgerQA,p=active(),o=s.modal;if(!o||!o.content.includes("1 条待办"))throw Error("missing dialog");s.modal=null;s.fail='+json.dumps(fail)+';s.dialogs.push('+json.dumps(step)+');o.success({confirm:'+json.dumps(confirm)+',cancel:'+json.dumps(not confirm)+'});return {route:p.route,title:o.title,content:o.content,channel:"controlled-callback"};'));assert r['route']=='pages/settings/index';
    statuses={'cancel':(0,0,1),'failure':(1,1,1),'success':(1,2,0)};faults,attempts,n=statuses[step]
    r=out(ev('const s=getApp().__ledgerQA,p=active();return {total:p.data.todoTotal,empty:!!p.data.todoEmpty,removes:s.removes,faults:s.faults,feedback:s.feedback.slice(-1)};'));assert (r['faults'],r['removes'],r['total'])==(faults,attempts,n)
    run('automation_navigate','--action','navigateBack');r=out(ev(read_state));assert r['same'] and not r['editing'] and r['route']=='pages/ledger/add' and r['formAmount']==r['instanceAmount']=='123.45';assert r['tokenPresent'] and r['matches']==[True,True,True,step!='success',True,True] and r['entries']==[['qa-older',980]] and r['tasks']==n
    ret=action('property','.value-input','--name','value');print('rendered input:',ret);assert ret=='123.45' or isinstance(ret,dict) and '123.45' in str(ret)
elif step=='restore':
    r=out(ev('const a=getApp(),s=a.__ledgerQA;if(s&&s.orig){Object.keys(s.orig).forEach(k=>wx[k]=s.orig[k]);if(!Object.keys(s.orig).every(k=>wx[k]===s.orig[k]))throw Error("restore probes");}delete a.__ledgerQA;return !a.__ledgerQA;'));assert r;exec(original_steps)
elif step=='release':
    r=out(ev('return getApp().globalData.ready.then(()=>({stack:getCurrentPages().map(p=>p.route),probe:!!getApp().__ledgerQA,backup:present(B),journal:present(K[5]),busy:!!active().data.saving,loadError:!!getApp().globalData.loadError,maintenance:!!active().data.maintenance}));'));assert r['stack']==['pages/overview/index'] and not any(v for k,v in r.items() if k!='stack')
