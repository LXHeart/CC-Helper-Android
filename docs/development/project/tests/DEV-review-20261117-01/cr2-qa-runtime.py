import datetime, hashlib, json, pathlib, re, subprocess, sys
E=pathlib.Path(__file__).resolve().parent
lab=pathlib.Path((E/'cr1-ide-location.txt').read_text().strip()); ident=json.loads((lab/'lab-identity.json').read_text())
for file in json.loads((E/'cr2-mini-source-baseline.json').read_text())['files']:
    assert hashlib.sha256((lab/file['path']).read_bytes()).hexdigest()==file['sha256']
for name,meta in [*ident['key_changes'].items(),(ident['file_isolation']['source'],ident['file_isolation'])]:
    assert hashlib.sha256((lab/'miniprogram'/name).read_bytes()).hexdigest()==meta['lab_sha256']
main=re.search(r'const LS_KEY = "(.*?)";', (lab/'miniprogram/utils/storage.js').read_text())[1];assert main.startswith(ident['prefix']); step=sys.argv[1]
def run(tool,*args):
    p=subprocess.run(['wechatide','-c','Codex',tool,'--project',str(lab),*args],capture_output=True,text=True,timeout=30);d=json.loads(p.stdout)
    with (E/'cr2-qa-runtime.jsonl').open('a') as f:print(json.dumps(dict(time=datetime.datetime.now().astimezone().isoformat(),step=step,tool=tool,args=list(args),exit=p.returncode,result=d),ensure_ascii=False),file=f)
    assert p.returncode==0 and d['ok'] and (not isinstance(d['result'],dict) or d['result'].get('success') is not False),str(d)[:250];return d['result']
def ev(code):return run('automation_evaluate','--fn-source','function(){const p=getCurrentPages().slice(-1)[0],a=getApp(),K='+json.dumps(main)+',read=()=>wx.getStorageSync(K);'+code+'}')['result']['result']
def action(op,s,*other):return run('automation_element_action','--action',op,'--selector',s,'--wait-for-selector',s,*other)
def tap(s):return action('tap',s)
def key(k):tap('.number-key[data-key="'+k+'"]')
def shot(n):run('simulator_screenshot','--path',str(E/('cr2-qa-'+n+'.png')),'--optimize','false')
def data():return ev('return {text:p.data.form.text,unit:p.data.form.unit,date:p.data.form.date,note:p.data.form.note,save:p.data.canSave,open:p.data.unitOpen,same:a.__cr2QA.page===p};')
def layout():return ev('''const q=wx.createSelectorQuery().in(p);['.number-key','.save-btn','.save-bar','#f-date','.field-input'].forEach(s=>q.selectAll(s).boundingClientRect());return new Promise(r=>q.exec(v=>r({keys:v[0].map(x=>[x.dataset.key,x.left,x.top,x.width,x.height]),save:v[1][0],dock:v[2][0],date:v[3][0],input:v[4][0]||null,viewport:[wx.getWindowInfo().windowWidth,wx.getWindowInfo().windowHeight],keyboard:p.data.noteKeyboardHeight})));''')
def grid(x):
    keys=x['keys'];assert [k[0] for k in keys]==list('123456789.0')+['delete'];xs=sorted({round(k[1],1) for k in keys});ys=sorted({round(k[2],1) for k in keys});assert len(xs)==3 and len(ys)==4
    for i,(_,left,top,w,h) in enumerate(keys):
        assert w>=44 and h>=44 and left>=0 and top>=0 and left+w<=x['viewport'][0] and top+h<=x['save']['top'];assert i%3==2 or left+w<=keys[i+1][1];assert i>=9 or top+h<=keys[i+3][2]
    assert x['save']['bottom']<=x['viewport'][1] and x['save']['height']>=48
if step=='init':
    run('automation_runtime_info','--action','currentPage');r=ev('if(a.__cr2QA||a.__cr2Mini||!read()||p.route!=="pages/overview/index"||a.globalData.loadError||a.globalData.maintenance)throw Error("not ready");a.__cr2QA={before:read()};return {route:p.route,sdk:wx.getAppBaseInfo().SDKVersion,keysIdentified:true};');print(r);tap('.q-weight');assert ev('a.__cr2QA.page=p;return p.route;')=='pages/weight/add';assert data()['text']=='';grid(layout());shot('form')
elif step=='units':
    for current,nextUnit in [('kg','lb'),('lb','jin'),('jin','jin')]:
        if not data()['open']:tap('.value-unit')
        s=ev('const q=wx.createSelectorQuery().in(p);[".unit-current",".unit-mark",".unit-opt"].forEach(x=>q.selectAll(x).boundingClientRect());return new Promise(r=>q.exec(v=>r({selected:v[0].map(x=>x.dataset.key),marks:v[1].length,options:v[2].map(x=>x.dataset.key)})));');assert s['selected']==[current] and s['marks']==1 and sorted(s['options'])==['jin','kg','lb']
        for u in ('kg','jin','lb'):
            a=action('attribute','.unit-opt[data-key="'+u+'"]','--name','aria-label');assert ('当前选中' in str(a))==(current==u)
        shot('unit-'+current);tap('.unit-opt[data-key="'+nextUnit+'"]');r=data();assert r['unit']==nextUnit and not r['open'] and r['same']
elif step=='numbers':
    for value in ['789','406','2153']:
        for k in value:key(k)
        assert data()['text']==value
        for k in value:key('delete')
        assert data()['text']==''
    key('.');assert data()['text']=='0.';key('delete');key('delete');
    for k in '135.6':key(k)
    key('.');shot('repeat-dot');assert data()['text']=='135.6';key('delete');assert data()['text']=='135.';key('4');assert data()['text']=='135.4' and data()['save'];print('12 keys, threshold and decimal controls passed')
elif step=='fields':
    run('automation_viewport_action','--action','pageScrollTo','--scroll-top','470');r=ev('return p.data.dateOptions.map(x=>({label:x.label,iso:x.iso}));');date=r[1]['iso'];tap('.qdate[data-iso="'+date+'"]');assert data()['date']==date;tap('.note-toggle');run('automation_viewport_action','--action','pageScrollTo','--scroll-top','620');action('input','.field-input','--value','独立回归');x=layout();grid(x);assert x['input'] and 0<=x['input']['top']<x['input']['bottom']<=x['dock']['top'];shot('note');print('field and bottom bar',x['input']['bottom'],x['dock']['top']);
    run('automation_navigate','--action','navigateTo','--url','/pages/weight/list');run('automation_navigate','--action','navigateBack');r=data();assert r['text']=='135.4' and r['unit']=='jin' and r['note']=='独立回归' and r['date']==date and r['same'];assert ev('a.__cr2QA.date=p.data.form.date;return read()===a.__cr2QA.before;')
elif step=='save':
    assert data()['same'] and data()['text']=='135.4';tap('.save-btn');r=ev('''const s=a.__cr2QA,orig=JSON.parse(s.before).weights,now=JSON.parse(read()).weights,news=now.filter(row=>!orig.some(old=>old.id===row.id));return {delta:now.length-orig.length,newCount:news.length,grams:news[0]&&news[0].weightG,unit:news[0]&&news[0].unit,note:news[0]&&news[0].note,dateMatch:news[0]&&news[0].date===s.date,date:news[0]&&news[0].date,oldIntact:orig.every(old=>now.some(row=>JSON.stringify(row)===JSON.stringify(old))),route:p.route};''');print(r);assert r['delta']==r['newCount']==1 and r['grams']==67700 and r['unit']=='jin' and r['note']=='独立回归' and r['dateMatch'] and r['oldIntact']
elif step=='restore':
    r=ev('const s=a.__cr2QA;if(!s||!s.before)throw Error("missing snapshot");wx.setStorageSync(K,s.before);const exact=read()===s.before;if(exact)delete a.__cr2QA;return {exact,removed:!a.__cr2QA};');assert r=={'exact':True,'removed':True};print(r);run('simulator_refresh')
elif step=='release':
    r=ev('return a.globalData.ready.then(()=>({stack:getCurrentPages().map(p=>p.route),busy:!!p.data.saving,probe:!!a.__cr2QA||!!a.__cr2Mini,maintenance:!!a.globalData.maintenance,loadError:!!a.globalData.loadError}));');print(r);assert r=={'stack':['pages/overview/index'],'busy':False,'probe':False,'maintenance':False,'loadError':False}
