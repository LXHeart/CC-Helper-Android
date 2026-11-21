import datetime, hashlib, json, pathlib, re, subprocess, sys, time
E=pathlib.Path(__file__).resolve().parent
lab=pathlib.Path((E/'cr1-ide-location.txt').read_text().strip()); ident=json.loads((lab/'lab-identity.json').read_text()); prefix=ident['prefix']; assert lab.name.startswith('cc-helper-cr1-ide-') and lab.is_dir()
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
for name,meta in ident['key_changes'].items():assert sha(lab/'miniprogram'/name)==meta['lab_sha256']
f=ident['file_isolation'];assert sha(lab/'miniprogram'/f['source'])==f['lab_sha256']
manifest=json.loads((E/'cr2-mini-source-baseline.json').read_text());assert all(sha(lab/f['path'])==f['sha256'] for f in manifest['files'])
main=re.search(r'const LS_KEY = "(.*?)";', (lab/'miniprogram/utils/storage.js').read_text())[1]; assert main.startswith(prefix)
step=sys.argv[1]
def do(tool,*args,code=''):
    cmd=['wechatide','-c','Codex',tool,'--project',str(lab),*(('--fn-source',code) if code else args)];p=subprocess.run(cmd,capture_output=True,text=True,timeout=35);d=json.loads(p.stdout)
    rec={'step':step,'time':datetime.datetime.now().astimezone().isoformat(),'tool':tool,'args':list(args),'fn_sha':hashlib.sha256(code.encode()).hexdigest() if code else None,'result':d}
    with (E/'cr2-mini-ide-events.jsonl').open('a') as out:print(json.dumps(rec,ensure_ascii=False),file=out)
    assert p.returncode==0 and d['ok'] and (not isinstance(d['result'],dict) or d['result'].get('success') is not False),str(d)[:800];return d['result']
def ev(js):return do('automation_evaluate',code='function(){const p=getCurrentPages().slice(-1)[0],a=getApp(),K='+json.dumps(main)+',P='+json.dumps(prefix)+';'+js+'}')['result']['result']
def act(op,sel,*args):return do('automation_element_action','--action',op,'--selector',sel,'--wait-for-selector',sel,*args)
def tap(sel):return act('tap',sel)
def key(k):return tap('.number-key[data-key="'+k+'"]')
def shot(name):return do('simulator_screenshot','--path',str(E/('cr2-mini-ide-'+name+'.png')),'--optimize','false')
def form():return ev('return {text:p.data.form.text,unit:p.data.form.unit,note:p.data.form.note,canSave:p.data.canSave,open:p.data.unitOpen,route:p.route};')
def layout():return ev('''const q=wx.createSelectorQuery(),sels=['.number-key','.save-btn','.save-bar','#f-date','#f-note','.field-input'];sels.forEach(s=>q.selectAll(s).boundingClientRect());return new Promise(r=>q.exec(rows=>r({keys:rows[0],save:rows[1][0],dock:rows[2][0],date:rows[3][0],note:rows[4][0],input:rows[5][0]||null,h:p.data.noteKeyboardHeight,viewport:[wx.getWindowInfo().windowWidth,wx.getWindowInfo().windowHeight]})));''')
def checklayout(x):
    keys=x['keys'];assert [b['dataset']['key'] for b in keys]==list('123456789.0')+['delete'];assert len(set(round(b['top']) for b in keys))==4;assert all(b['width']>=44 and b['height']>=44 and b['left']>=0 and b['right']<=x['viewport'][0] for b in keys);assert all(keys[i]['right']<=keys[i+1]['left'] for i in (0,1,3,4,6,7,9,10));assert x['save']['height']>=48 and x['save']['bottom']<=x['viewport'][1] and keys[-1]['bottom']<=x['save']['top'];return True
def jslog(x): print(json.dumps(x,ensure_ascii=False),flush=True)
if step=='open':
    do('automation_navigate','--action','reLaunch','--url','/pages/overview/index');tap('.q-weight');r=form();assert r['route']=='pages/weight/add' and r['text']=='' and r['unit']=='kg';x=layout();jslog({'viewport':x['viewport'],'first':x['keys'][0],'save':x['save']});checklayout(x);shot('form')
elif step=='units':
    for unit,following in [('kg','jin'),('jin','lb'),('lb','kg')]:
        if not form()['open']:tap('.value-unit')
        r=ev('const q=wx.createSelectorQuery();q.selectAll(".unit-current").boundingClientRect().selectAll(".unit-mark").boundingClientRect().selectAll(".unit-opt").boundingClientRect();return new Promise(r=>q.exec(r));');jslog({'unit':unit,'selected':r[0],'marks':len(r[1]),'options':[b['width'] for b in r[2]]});assert len(r[0])==len(r[1])==1 and r[0][0]['dataset']['key']==unit and all(b['height']>=44 and b['width']>=300 for b in r[2]);labels=[act('attribute','.unit-opt[data-key="'+u+'"]','--name','aria-label') for u in ('kg','jin','lb')];jslog(labels);assert ['当前选中' in str(t) for t in labels]==[u==unit for u in ('kg','jin','lb')];shot('unit-'+unit);tap('.unit-opt[data-key="'+following+'"]');r=form();assert r['unit']==following and r['open'] is False
elif step=='numbers':
    for k in '0123456789':
        key(k);assert form()['text']==k;key('delete');assert form()['text']==''
    key('.');assert form()['text']=='0.';key('delete');key('delete')
    for k in '67.5':key(k)
    r=form();assert r['text']=='67.5' and r['canSave'];key('.');shot('duplicate');assert form()==r;key('delete');assert form()['text']=='67.';key('5');assert form()==r
elif step=='note':
    ev('return new Promise(r=>wx.pageScrollTo({scrollTop:10000,duration:0,complete:()=>r(true)}));');tap('.note-toggle');ev('return new Promise(r=>wx.pageScrollTo({scrollTop:10000,duration:0,complete:()=>r(true)}));');x=layout();checklayout(x);assert 0<=x['input']['top']<x['input']['bottom']<=x['dock']['top'];tap('.field-input');act('input','.field-input','--value','隔离验证');x=layout();jslog({'keyboardHeight':x['h'],'input':x['input'],'dock':x['dock']});checklayout(x);assert form()['note']=='隔离验证';shot('note');key('delete');key('5');assert form()['text']=='67.5' and form()['note']=='隔离验证'
elif step=='save':
    assert form()['text']=='67.5';assert ev('if(a.__cr2Mini||!wx.getStorageInfoSync().keys.includes(K)||wx.getStorageInfoSync().keys.includes(K+"_clear_undo"))throw Error("invalid baseline");a.__cr2Mini=wx.getStorageSync(K);return typeof a.__cr2Mini==="string";');tap('.save-btn');r=ev('const orig=JSON.parse(a.__cr2Mini).weights||[],now=JSON.parse(wx.getStorageSync(K)).weights||[];const n=now.find(x=>!orig.some(y=>y.id===x.id));return {delta:now.length-orig.length,weightG:n&&n.weightG,unit:n&&n.unit,note:n&&n.note,route:p.route};');jslog(r);assert r['delta']==1 and r['weightG']==67500 and r['unit']=='kg' and r['note']=='隔离验证' and r['route']=='pages/weight/index'
elif step=='restore':
    r=ev('if(!a.__cr2Mini)throw Error("missing checkpoint");wx.setStorageSync(K,a.__cr2Mini);const exact=wx.getStorageSync(K)===a.__cr2Mini;if(exact)delete a.__cr2Mini;return exact;');assert r;do('simulator_refresh')
elif step=='release':
    do('automation_navigate','--action','reLaunch','--url','/pages/overview/index');r=ev('return a.globalData.ready.then(()=>({stack:getCurrentPages().map(p=>p.route),sdk:wx.getAppBaseInfo().SDKVersion,journal:wx.getStorageInfoSync().keys.includes(K+"_clear_undo"),backup:!!a.__cr2Mini||wx.getStorageInfoSync().keys.includes(P+"qa2_checkpoint"),busy:!!p.data.saving||!!p.data.exporting,maintenance:!!p.data.maintenance,probe:!!a.__buttonQA||!!a.__qaB2}));');jslog(r);assert r['stack']==['pages/overview/index'] and not any(r[k] for k in ('journal','backup','busy','maintenance','probe'))
