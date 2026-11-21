import datetime, hashlib, json, pathlib, re, subprocess, sys, time
E=pathlib.Path(__file__).resolve().parent
lab=pathlib.Path((E/'cr1-ide-location.txt').read_text().strip())
identity=json.loads((lab/'lab-identity.json').read_text()); prefix=identity['prefix']; assert lab.name.startswith('cc-helper-cr1-ide-')
keys={}
for name,meta in identity['key_changes'].items():
    src=(lab/'miniprogram'/name).read_bytes();assert hashlib.sha256(src).hexdigest()==meta['lab_sha256']
    key=re.search(r'const '+meta['constant']+r' = "(.*?)";',src.decode())[1];assert key.startswith(prefix);keys[meta['constant']]=key
main=keys['LS_KEY']; vals=[main,main+'_prefs',keys['KEY_STORAGE'],keys['TODO_KEY'],main+'_corrupted',main+'_clear_undo']; assert all(k.startswith(prefix) for k in vals)
head='const prefix='+json.dumps(prefix)+',K='+json.dumps(vals)+',B=prefix+"qa2_checkpoint", G=k=>wx.getStorageSync(k), S=(k,v)=>wx.setStorageSync(k,v), D=k=>wx.removeStorageSync(k), present=k=>wx.getStorageInfoSync().keys.includes(k), eq=(a,b)=>JSON.stringify(a)===JSON.stringify(b), active=()=>getCurrentPages().slice(-1)[0];'
step=sys.argv[1];log=E/'cr1-qa-ide-events.jsonl'
def run(tool,*args):
    start=datetime.datetime.now().astimezone().isoformat();cmd=['wechatide','-c','Codex',tool,'--project',str(lab),*args]
    try:
        p=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=35);res=json.loads(p.stdout);rc=p.returncode
    except Exception as ex:res={'ok':False,'error':type(ex).__name__};rc=1
    record={'step':step,'start':start,'end':datetime.datetime.now().astimezone().isoformat(),'tool':tool,'args':list(args) if '--fn-source' not in args else ['--fn-source','SHA256 '+hashlib.sha256(args[1].encode()).hexdigest()],'rc':rc,'response':res}
    with log.open('a') as f: print(json.dumps(record,ensure_ascii=False),file=f)
    assert not rc and res.get('ok') and res.get('result',{}).get('success') is not False,str(res)[:300];return res['result']
def ev(code):return run('automation_evaluate','--fn-source','function(){'+head+code+'}')['result']['result']
def action(action,sel,*extra):return run('automation_element_action','--action',action,'--selector',sel,'--wait-for-selector',sel,*extra)
def tap(sel):return action('tap',sel)
def nav(url):return run('automation_navigate','--action','navigateTo','--url',url)
def shot(label):return run('simulator_screenshot','--path',str(E/('cr1-qa-ide-'+label+'.png')),'--optimize','false')
def out(x):print(json.dumps(x,ensure_ascii=False),flush=True);return x
if step=='pre':
    run('automation_runtime_info','--action','currentPage');res=out(ev('return {sdk:wx.getAppBaseInfo().SDKVersion,hasMain:present(K[0]),backup:present(B),route:active().route,busy:!!active().data.exporting};'));assert res['hasMain'] and not res['backup']
elif step=='seed':
    res=ev('''if(present(B)||!present(K[0])||present(K[5]))throw Error('unexpected baseline');const original=K.map(k=>present(k)?{present:true,value:G(k)}:{present:false});
    const db=JSON.parse(G(K[0]));db.items=[{id:'qa-cold-exp',name:'冷启动样例',cat:'c_food',directExpiry:'2026-11-22',createdAt:1}];db.ledgerEntries=[{id:'qa-cold-ledger',amountFen:12345,type:'expense',date:'2026-11-18',categoryId:'food',createdAt:1}];db.weights=[{id:'qa-cold-w',weightG:67500,unit:'kg',date:'2026-11-17',createdAt:1}];db.analytics=false;
    const slots=['main','prefs','aiKey','todo','corrupted'];const synthetic=[JSON.stringify(db),'{ "everAdded":3,"favHintOff":true }','sk-'+'qa-cold-sample-'.repeat(3),{version:1,updatedAt:1,tasks:[{id:'qa-cold-task',title:'原待办',dueISO:'',note:'',repeat:'',done:false,createdAt:1}]},'synthetic damaged raw'];
    const mark='qa-'+Date.now();S(B,{original,synthetic,mark});synthetic.forEach((v,i)=>S(K[i],v));const journal={version:1,kind:'clearAllUndo',createdAt:Date.now(),operationId:mark,entries:slots.map((slot,i)=>({slot,present:true,value:synthetic[i]}))};S(K[5],JSON.stringify(journal));D(K[0]);D(K[3]);getApp().__cr1Epoch=mark;
    return {markerSet:getApp().__cr1Epoch===G(B).mark,hasJournal:present(K[5]),operationMatch:JSON.parse(G(K[5])).operationId===G(B).mark,keysPresent:K.slice(0,5).map(present),route:active().route};''');out(res);assert res['markerSet'] and res['operationMatch'] and res['keysPresent']==[False,True,True,False,True]
elif step=='restart':out(run('simulator_refresh'))
elif step=='cold':
    r=out(ev('''if(!present(B))throw Error('checkpoint unavailable');return getApp().globalData.ready.then(r=>({oldEpochGone:typeof getApp().__cr1Epoch==='undefined',samePhysicalCheckpoint:!!G(B).mark,writable:r.writable,loadError:!!r.loadError,journalGone:!present(K[5]),exact:K.slice(0,5).map((k,i)=>present(k)&&eq(G(k),G(B).synthetic[i])),amount:r.db.ledgerEntries[0].amountFen,route:active().route}));'''));assert r['oldEpochGone'] and r['journalGone'] and r['samePhysicalCheckpoint'] and r['writable'] and all(r['exact']) and r['amount']==12345
elif step=='write':
    nav('/pages/todo/add');run('automation_page_action','--action','querySelectorAll','--selector','input');action('input','input.td-input','--value','冷启后的新待办');tap('.td-save')
elif step=='writecheck':
    r=out(ev('''const c=G(B),v=G(K[3]);return {journalGone:!present(K[5]),keys:K.slice(0,5).map((k,i)=>i===3?null:eq(G(k),c.synthetic[i])),tasks:v.tasks.length,oldTask:v.tasks.some(x=>x.id==='qa-cold-task'),newTask:v.tasks.some(x=>x.title==='冷启后的新待办'),route:active().route};'''));assert r['keys']==[True,True,True,None,True] and r['oldTask'] and r['newTask'] and r['tasks']==2 and r['journalGone']
elif step=='restore':
    r=out(ev('''const c=G(B);if(!c||!c.original)throw Error('no backup');c.original.forEach((v,i)=>v.present?S(K[i],v.value):D(K[i]));const exact=c.original.map((v,i)=>present(K[i])===v.present&&(!v.present||eq(v.value,G(K[i]))));if(exact.every(Boolean))D(B);return {exact,backupGone:!present(B)};'''));assert all(r['exact']) and r['backupGone'];run('simulator_refresh')
elif step=='grid':
    source=(E/'qa-b2-native-fixture.js').read_text().replace("'/qa-b2-'",json.dumps('/'+prefix+'qa2-')+'+Date.now()+"-"')
    run('automation_evaluate','--fn-source',source,'--args-file',str(E/'qa-b2-small-args.json'))
    nav('/pages/kit/collage?mode=grid');run('automation_page_action','--action','querySelector','--selector','.empty .btn-primary');tap('.empty .btn-primary');tap('.btn-primary:not(.disabled)')
elif step in ['grid1','grid2']:
    n=9 if step=='grid1' else 18
    x=out(ev('''const s=getApp().__qaB2,p=active(),fs=wx.getFileSystemManager();const probe=path=>{try{fs.accessSync(path);return 'present';}catch(e){return /no such file|not found|ENOENT/i.test(e.errMsg||e.message)?'absent':'unknown';}};
    return {summary:p.data.exportSummary,tasks:p.data.exportResults.map(x=>[x.index,x.status]),exports:s.exports.map(x=>[x.path,probe(x.path)]),album:s.saves.map(x=>[x.path,probe(x.path),x.result]),source:probe(s.sources.G),busy:p.data.exporting};'''))
    assert len(x['exports'])==len(x['album'])==n and not x['busy'] and x['source']=='present';assert all(a[1]=='absent' for a in x['exports']) and all('/'+prefix+'work/work-' in a[0] and a[1]=='absent' for a in x['album']);assert [z[0] for z in x['tasks']]==list(range(1,10));assert [z[1] for z in x['tasks']]==['failed' if step=='grid1' and i==3 else 'saved' for i in range(1,10)];shot(step)
    if step=='grid1':tap('.btn-primary:not(.disabled)')
elif step=='held':
    ev('const s=getApp().__qaB2;s.heldCalls=0;wx.saveImageToPhotosAlbum=o=>{s.held=o;s.heldCalls++;};return true;');tap('.btn-primary:not(.disabled)');r=out(ev('const s=getApp().__qaB2;wx.getFileSystemManager().accessSync(s.held.filePath);return {inUse:true,held:s.heldCalls};'));assert r=={'inUse':True,'held':1};run('automation_navigate','--action','navigateBack');r=out(ev('const s=getApp().__qaB2;wx.getFileSystemManager().accessSync(s.held.filePath);s.held.success({});return {route:active().route,retainedUntilCallback:true};'));assert r['route']=='pages/overview/index';r=out(ev('''const s=getApp().__qaB2,fs=wx.getFileSystemManager();fs.accessSync(s.sources.G);try{fs.accessSync(s.held.filePath);return {removed:false};}catch(e){return {removed:/no such file|not found|ENOENT/i.test(e.errMsg||e.message),source:true,held:s.heldCalls,exports:s.exports.length};}'''));assert r=={'removed':True,'source':True,'held':1,'exports':19}
elif step=='prompt':
    ev('''const s=getApp().__qaB2;s.denied=0;s.opens=0;s.modals=0;s.original.openSetting=wx.openSetting;s.original.showModal=wx.showModal;wx.showModal=o=>{s.modals++;s.modalSeen={confirmText:o.confirmText,content:o.content};return s.original.showModal.call(wx,o);};wx.openSetting=o=>{s.opens++;s.openObserved=true;};wx.saveImageToPhotosAlbum=o=>{s.denied++;if(s.denied===3)o.fail({errMsg:'saveImageToPhotosAlbum:fail auth deny'});else o.success({});};return true;''');nav('/pages/kit/collage?mode=grid');tap('.empty .btn-primary');tap('.btn-primary:not(.disabled)');r=out(ev('const s=getApp().__qaB2,p=active();return {denied:s.denied,opens:s.opens,modals:s.modals,confirm:s.modalSeen.confirmText,result:p.data.exportResults.map(r=>r.status),source:p.img.path===s.sources.G};'));assert r['denied']==3 and r['opens']==0 and r['modals']==1 and r['result']==['saved','saved','failed']+['unattempted']*6;shot('setting-prompt')
elif step=='gridrelease':
    r=out(ev('''const a=getApp(),s=a.__qaB2,fs=wx.getFileSystemManager();const n=Object.keys(s.sources).length;Object.keys(s.original).forEach(k=>wx[k]=s.original[k]);const restored=Object.keys(s.original).every(k=>wx[k]===s.original[k]);Object.values(s.sources).forEach(p=>{if(!p.includes('/'+prefix+'qa2-'))throw Error('foreign source');fs.unlinkSync(p);});const gone=Object.values(s.sources).every(path=>{try{fs.accessSync(path);return false;}catch(e){return /no such file|not found|ENOENT/i.test(e.errMsg||e.message);}});delete a.__qaB2;return {count:n,gone,restored};'''));assert r['gone'] and r['restored']
elif step=='recover-prepare':
    r=out(ev('''if(!present(B)||present(K[5]))throw Error('unexpected journal');S(K[5],'synthetic unreadable journal');return {journalPresent:present(K[5])};'''));assert r['journalPresent'];run('simulator_refresh')
elif step=='recover-visual':
    r=out(ev('''return getApp().globalData.ready.then(()=>{const p=active();return new Promise(resolve=>{wx.createSelectorQuery().in(p).select('.retry-btn').boundingClientRect().exec(v=>resolve({route:p.route,maintenance:p.data.maintenance,busy:p.data.maintenanceBusy,rect:v[0],viewport:[wx.getWindowInfo().windowWidth,wx.getWindowInfo().windowHeight]}));});});'''));assert r['maintenance'] and not r['busy'];shot('recovery');assert r['rect']['width']>=44 and r['rect']['height']>=44
elif step=='recover-release':
    assert out(ev('''if(G(K[5])!=='synthetic unreadable journal')throw Error('unexpected journal');D(K[5]);return !present(K[5]);'''));tap('.retry-btn');out(ev('return {maintenance:active().data.maintenance,route:active().route};'))
elif step=='top':run('automation_navigate','--action','reLaunch','--url','/pages/overview/index')
elif step=='state':out(ev('return {route:active().route,stack:getCurrentPages().map(p=>p.route),busy:!!(active().data.exporting||active().data.saving),labMain:present(K[0]),backup:present(B),journal:present(K[5]),probe:!!getApp().__qaB2,recovery:!!active().data.maintenance};'))
elif step=='weightopen':
    out(ev('''const a=getApp();a.__buttonQA={shown:0,events:[],original:wx.showModal};const s=a.__buttonQA;wx.showModal=o=>{s.shown++;s.last={title:o.title,confirm:o.confirmText};const cb=o.success;return s.original.call(wx,Object.assign({},o,{success:r=>{s.events.push({confirm:!!r.confirm,cancel:!!r.cancel});if(cb)cb(r);}}));};return true;'''));nav('/pages/weight/add?from=overview');shot('form');tap('.unit-pick');shot('unit');tap('.unit-opt[data-key="jin"]');action('input','.value-input','--value','135');tap('.unit-pick');tap('.unit-opt[data-key="kg"]');r=out(ev('const s=getApp().__buttonQA,p=active();s.page=p;s.raw=G(K[0]);s.date=p.data.form.date;return {shown:s.shown,modal:s.last,date:s.date,unit:p.data.form.unit,value:p.valueDraft};'));assert r['shown']==1 and r['unit']=='jin' and r['value']=='135';shot('weight-confirm')
elif step=='weightcheck':
    result=out(ev('const s=getApp().__buttonQA,p=active();return {same:s.page===p,unit:p.data.form.unit,value:p.valueDraft,dateUnchanged:p.data.form.date===s.date,rawUnchanged:G(K[0])===s.raw,events:s.events};'));assert result==dict(same=True,unit='jin',value='135',dateUnchanged=True,rawUnchanged=True,events=[{'confirm':False,'cancel':True}])
elif step=='postnative':out(ev('const s=getApp().__buttonQA;return {events:s.events,route:active().route};'));shot('after-native-cancel')
elif step=='navback-prepare':
    run('automation_navigate','--action','reLaunch','--url','/pages/overview/index');q=ev('return new Promise(res=>wx.createSelectorQuery().selectAll(".quick-item").fields({dataset:true}).exec(res));');out(q)
elif step=='unit-back-pre':
    run('automation_page_action','--action','querySelector','--selector','.q-weight');tap('.q-weight');out(ev('const p=active();getApp().__qaBeforeBack=p;return {route:p.route,count:getCurrentPages().length};'));tap('.unit-pick');out(ev('return {open:active().data.unitOpen};'))
elif step=='unit-back-post':out(ev('const p=active();return {route:p.route,same:getApp().__qaBeforeBack===p,open:!!p.data.unitOpen,stack:getCurrentPages().length};'));shot('back-after')
elif step in ['ledgerdialog','tododialog','alldialog']:
    run('automation_navigate','--action','reLaunch','--url','/pages/overview/index');ev('''const a=getApp();if(!a.__buttonQA){a.__buttonQA={shown:0,events:[],original:wx.showModal};const s=a.__buttonQA;wx.showModal=o=>{s.shown++;s.last={title:o.title,content:o.content};const cb=o.success;return s.original.call(wx,Object.assign({},o,{success:r=>{s.events.push({confirm:!!r.confirm,cancel:!!r.cancel});if(cb)cb(r);}}));};}return true;''');
    if step=='ledgerdialog':nav('/pages/ledger/detail?id=qa-cold-ledger');tap('.lg-act-del')
    else:
        nav('/pages/settings/index?focus='+('todo' if step=='tododialog' else 'common'));tap('.row.tap.danger')
    r=out(ev('const s=getApp().__buttonQA,p=active();return {valid:s.shown>0,scope:s.last,actualRoute:p.route,amount:p.data.amountText||null,rawOldAmount:JSON.parse(G(K[0])).ledgerEntries[0].amountFen,todoCount:G(K[3]).tasks.length,responses:s.events.length};'));shot(step)
elif step=='cleanup-ui':
    out(ev('''const a=getApp(),s=a.__buttonQA;if(s){wx.showModal=s.original;delete a.__buttonQA;}delete a.__qaBeforeBack;return {instrumentationGone:!a.__buttonQA};'''));run('automation_navigate','--action','reLaunch','--url','/pages/overview/index')
elif step=='date':
    tap('.q-weight');tap('.unit-pick');tap('.unit-opt[data-key="jin"]');action('input','.value-input','--value','135');tap('picker.field-pick');out(ev('const p=active();return {route:p.route,date:p.data.form.date,unit:p.data.form.unit,text:p.valueDraft};'));shot('date-picker')
elif step=='prompt-only':
    source=(E/'qa-b2-native-fixture.js').read_text().replace("'/qa-b2-'",json.dumps('/'+prefix+'qa2-')+'+Date.now()+"-"');run('automation_evaluate','--fn-source',source,'--args-file',str(E/'qa-b2-small-args.json'))
elif step=='confirmcheck':
    r=out(ev('const s=getApp().__qaB2,p=active();return {modals:s.modals,opens:s.opens,result:p.data.exportResults.map(r=>r.status),source:p.img.path===s.sources.G};'));shot('after-native-confirm');assert r['modals']==1 and r['opens']==1 and r['source'] and r['result']==['saved','saved','failed']+['unattempted']*6
