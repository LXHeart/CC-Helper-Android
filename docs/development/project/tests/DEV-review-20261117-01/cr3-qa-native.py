"""Execute one named/native step at a time. Keep the consent click outside CLI evaluation."""
import sys, pathlib, subprocess, re, json, datetime, hashlib
E=pathlib.Path(__file__).resolve().parent
step=sys.argv[1]
base=(E/'cr1-qa-ide.py').read_text().replace('cr1-qa-ide-events.jsonl','cr3-qa-native.jsonl').replace('cr1-qa-ide-','cr3-qa-ide-').replace('qa2_checkpoint','cr3_checkpoint')
exec(base[:base.index("if step=='pre':")]); inherited=base[base.index("if step=='pre':"):]
proj=E.parents[4]; sync=json.loads((E/'cr3-root-ide-sync.json').read_text()); digest=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert all(digest(proj/m['path'])==m['production'] and digest(lab/m['path'])==m['isolated'] for m in sync)
fi=identity['file_isolation']; assert digest(lab/'miniprogram'/fi['source'])==fi['lab_sha256']
window='/private/tmp/cc-helper-window-check.8Pe5qy/window'
def host(cmd):
    p=subprocess.run(cmd,capture_output=True,text=True); print(p.stdout or p.stderr,flush=True)
    with log.open('a') as f: print(json.dumps({'step':step,'end':datetime.datetime.now().astimezone().isoformat(),'tool':cmd[0],'args':cmd[1:],'rc':p.returncode,'output':p.stdout or p.stderr},ensure_ascii=False),file=f)
    assert not p.returncode;return p.stdout
if step in ['restart','pre','seed','cold','restore','prompt-only','prompt','confirmcheck','gridrelease','top','state']:
    exec(inherited)
elif step=='window':
    stat=host([window,'status']);assert lab.name in stat
    if 'frontmost=true' not in stat: host(['open','-a','/Applications/wechatwebdevtools.app']);host([window,'prepare'])
    number=re.search(r'id=(\d+)',stat)[1];host(['screencapture','-xo','-l',number,str(E/('cr3-qa-window-'+sys.argv[2]+'.png'))]);
elif step=='click': host([window,'click',sys.argv[2],sys.argv[3]])
elif step=='windowrestore': host([window,'restore'])
elif step=='hook':
    assert out(ev('''const a=getApp();if(a.__cr3)throw Error('existing probe');const s=a.__cr3={orig:{},events:[],faults:0};for(const k of ['showModal','setStorage','removeStorage'])s.orig[k]=wx[k];wx.showModal=o=>{s.dialog={title:o.title,content:o.content,confirm:o.confirmText};let cb=o.success;return s.orig.showModal.call(wx,{...o,success:r=>{s.events.push([o.title,!!r.confirm,!!r.cancel]);if(cb)cb(r);}});};for(const op of ['setStorage','removeStorage'])wx[op]=o=>{if(s.failOp===op&&o.key===s.failKey){s.faults++;s.failOp=null;return o.fail({errMsg:'fail synthetic isolated IO'});}if(s.hold&&op==='setStorage'&&o.key===K[3]){s.held=o;return;}return s.orig[op].call(wx,o);};return true;'''))
elif step=='open':
    kind=sys.argv[2]; url={'ledger':'/pages/ledger/detail?id=qa-cold-ledger','todo':'/pages/settings/index?focus=todo','all':'/pages/settings/index?focus=common','list':'/pages/todo/index'}[kind];nav(url)
elif step=='fail':
    k=sys.argv[2]; op,idx={'ledger':('setStorage',0),'todo':('removeStorage',3),'all':('removeStorage',1)}[k];out(ev('const s=getApp().__cr3;s.failOp='+json.dumps(op)+';s.failKey=K['+str(idx)+'];return {faults:s.faults};'))
elif step=='modal':
    kind=sys.argv[2]; s='.lg-act-del' if kind=='ledger' else '.row.tap.danger';out(ev('const s=getApp().__cr3,p=active();s.lastPage=p;s.before=K.map(k=>present(k)?{v:G(k)}:null);return {route:p.route,amount:p.data.amountText||null,count:G(K[3]).tasks?.length??null,events:s.events.length};'));tap(s);out(ev('const s=getApp().__cr3;return {dialog:s.dialog,events:s.events.length};'))
elif step=='read':
    out(ev('''const s=getApp().__cr3,p=active(),d=G(K[0]),rows=d?JSON.parse(d).ledgerEntries:[],todo=G(K[3]);return {route:p.route,same:p===s.lastPage,amount:p.data.amountText||null,notFound:!!p.data.notFound,count:todo?.tasks?.length??0,physical:K.map(present),unchanged:K.map((k,i)=>eq(s.before[i],present(k)?{v:G(k)}:null)),rawAmount:rows.find(r=>r.id==='qa-cold-ledger')?.amountFen??null,clearDone:!!p.data.clearDone,faults:s.faults,events:s.events,focus:p.focus||null,draft:!!p.aiKeyDraft};'''))
elif step=='back': run('automation_navigate','--action','navigateBack')
elif step=='hold':
    assert out(ev('getApp().__cr3.hold=true;return true;'));tap('.task-tick[data-id="qa-cold-task"]');out(ev('const s=getApp().__cr3,p=active();return {held:!!s.held,doneCount:p.data.doneCount,rows:p.data.sections.flatMap(s=>s.items).map(r=>[r.id,r.saving]),disk:G(K[3]).tasks.map(t=>[t.id,t.done])};'));shot('inline-saving')
elif step=='unhold':
    out(ev('const s=getApp().__cr3;s.hold=false;if(!s.held)throw Error("missing held write");s.held.fail({errMsg:"fail test"});s.held=null;return true;'));out(ev('const p=active();return {doneCount:p.data.doneCount,rows:p.data.sections.flatMap(s=>s.items).map(r=>[r.id,r.saving]),disk:G(K[3]).tasks.map(t=>[t.id,t.done])};'))
elif step=='weight':
    tap('.q-weight');out(ev('const p=active(),s=getApp().__cr3;s.form=p;s.weightRaw=G(K[0]);s.source=getCurrentPages()[0];return {route:p.route,stack:getCurrentPages().length};'));tap('.value-unit');tap('.unit-opt[data-key="jin"]');
    for k in '135':tap('.number-key[data-key="'+k+'"]')
    tap('.value-unit');tap('.unit-opt[data-key="kg"]');out(ev('const p=active(),s=getApp().__cr3;s.oldDate=p.data.form.date;return {dialog:s.dialog,events:s.events.length,form:p.data.form};'))
elif step=='weightread':
    out(ev('const p=active(),s=getApp().__cr3;return {route:p.route,stack:getCurrentPages().length,same:p===s.form,source:p===s.source,form:p.data.form,rawSame:G(K[0])===s.weightRaw,open:!!p.data.unitOpen,last:s.events.at(-1)||null};'))
elif step=='tap':tap(sys.argv[2]);
elif step=='scroll':run('automation_viewport_action','--action','pageScrollTo','--scroll-top',sys.argv[2])
elif step=='rect':out(ev('const q=wx.createSelectorQuery().in(active());q.select('+json.dumps(sys.argv[2])+').boundingClientRect();q.selectViewport().scrollOffset();return new Promise(r=>q.exec(r));'))
elif step=='unhook':out(ev('const a=getApp(),s=a.__cr3;if(s){Object.keys(s.orig).forEach(k=>wx[k]=s.orig[k]);if(!Object.keys(s.orig).every(k=>s.orig[k]===wx[k]))throw Error("restore failed");delete a.__cr3;}return {clean:!a.__cr3,album:!!a.__qaB2};'))
elif step=='reseed':
    assert out(ev('const c=G(B);if(!c||!c.synthetic||present(K[5]))throw Error("unexpected seed state");c.synthetic.forEach((v,i)=>S(K[i],v));return true;'));run('simulator_refresh')
elif step=='stack':
    nav('/pages/ledger/detail?id=qa-cold-ledger');out(ev('const s=getApp().__cr3;s.ledger=active();return s.ledger.data.amountText;'));nav('/pages/todo/detail?id=qa-cold-task');out(ev('const s=getApp().__cr3;s.task=active();return {route:s.task.route,found:!s.task.data.notFound};'));nav('/pages/weight/add?from=overview');tap('.qdate:nth-child(2)') if False else None
    val=ev('return active().data.dateOptions[1].iso;');tap('.qdate[data-iso="'+val+'"]');tap('.number-key[data-key="9"]');out(ev('const s=getApp().__cr3;s.form=active();s.date=s.form.data.form.date;s.today=s.form.data.today;return {date:s.date,today:s.today,value:s.form.data.form.text};'));nav('/pages/settings/index?focus=common');action('input','.ai-key-input','--value','QA-local-draft');out(ev('const s=getApp().__cr3;s.settings=active();return {draft:s.settings.aiKeyDraft==="QA-local-draft"};'))
elif step=='stackread':
    out(ev('''const s=getApp().__cr3,stack=getCurrentPages();return {stack:stack.map(p=>p.route),same:[s.ledger,s.task,s.form,s.settings].map(p=>stack.includes(p)),ledger:[s.ledger.data.amountText,!!s.ledger.data.notFound],taskNotFound:!!s.task.data.notFound,form:[s.form.data.form.text,s.form.data.form.date],sameDate:s.form.data.form.date===s.date,today:s.form.data.form.date===s.today,originalDraft:s.settings.aiKeyDraft==='QA-local-draft',activeSame:active()===s.lastPage};'''))
elif step=='monitor':
    out(ev('''const s=getApp().__cr3;s.source=active();s.writes=0;s.weightRaw=G(K[0]);s.writeOrig={};for(const k of ['setStorage','removeStorage','setStorageSync','removeStorageSync']){const fn=s.writeOrig[k]=wx[k];wx[k]=function(...args){if(K.includes(args[0]?.key||args[0]))s.writes++;return fn.apply(wx,args);};}return {route:s.source.route,writes:s.writes};'''))
elif step=='enter':out(ev('const s=getApp().__cr3,p=active();s.form=p;return {route:p.route,stack:getCurrentPages().length};'))
elif step=='monstate':out(ev('const s=getApp().__cr3,p=active();return {route:p.route,sameSource:p===s.source,sameForm:p===s.form,writes:s.writes,rawEqual:G(K[0])===s.weightRaw,open:!!p.data.unitOpen,form:p.data.form};'))
elif step=='unmonitor':out(ev('const s=getApp().__cr3;for(const k of Object.keys(s.writeOrig))wx[k]=s.writeOrig[k];return Object.keys(s.writeOrig).every(k=>wx[k]===s.writeOrig[k]);'))
