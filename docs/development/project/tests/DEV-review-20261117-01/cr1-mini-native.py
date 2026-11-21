import datetime, json, pathlib, subprocess, sys

folder = pathlib.Path(__file__).resolve().parent
base = ["wechatide", "-c", "Codex"]
def run(tool, *args):
    command = base + [tool, "--project", str(pathlib.Path.cwd()/"miniprogram"), *args]
    result = subprocess.run(command, capture_output=True, text=True, timeout=40)
    response = json.loads(result.stdout)
    with (folder/"cr1-mini-native.jsonl").open("a") as output:
        print(json.dumps(dict(time=datetime.datetime.now().astimezone().isoformat(), command=command, response=response, stderr=result.stderr, exit=result.returncode), ensure_ascii=False), file=output)
    assert result.returncode == 0 and response.get("ok") and response["result"].get("success") is not False, response
    print(tool, str(response["result"])[:580], flush=True)
    return response["result"]

def evaluate(source): return run("automation_evaluate", "--fn-source", source)
def tap(selector): return run("automation_element_action", "--action", "tap", "--selector", selector, "--wait-for-selector", selector)
def shot(name): return run("simulator_screenshot", "--path", str(folder/("cr1-mini-"+name+".png")), "--optimize", "false")

action = sys.argv[1]
if action == 'module':
    evaluate((folder/'mini-a3-native-fixture.js').read_text())
    evaluate("function(){const a=getApp(),s=a._miniA3;s.map[s.keys[0]]=JSON.stringify(Object.assign({},s.db,{ledgerEntries:{}}));return a.reloadData({readOnly:true}).then(r=>{getCurrentPages()[0].onShow();return r.moduleErrors;});}")
    run('automation_page_action','--action','querySelectorAll','--selector','.ovview')
elif action == 'view':
    tap('.ovcard:nth-child(4) .ovview')
elif action == 'ledger':
    evaluate("function(){return wx.navigateTo({url:'/pages/ledger/index'});}")
elif action == 'module-check':
    state = evaluate("function(){const p=getCurrentPages().slice(-1)[0];return {route:p.route,failed:p.data.loadError,empty:p.data.empty};}")
    assert state['result']['result'] == dict(route='pages/ledger/index', failed=True, empty=False)
    shot('ledger-invalid')
    evaluate("function(){const s=getApp()._miniA3;s.map[s.keys[0]]=JSON.stringify(s.db);return true;}")
    tap('.retry-btn')
    state=evaluate("function(){const p=getCurrentPages().slice(-1)[0];return {failed:p.data.loadError,count:p.monthCount};}")
    assert state['result']['result']['failed'] is False
elif action == 'module-release':
    evaluate((folder/'mini-a3-native-restore.js').read_text())
    evaluate("function(){wx.reLaunch({url:'/pages/overview/index'});return true;}")
elif action == 'grid':
    script = (folder/'qa-b2-native-fixture.js').read_text().replace("'/qa-b2-'", "'/cr1-mini-20261118-'+Date.now()+'-'")
    run('automation_evaluate','--fn-source',script,'--args-file',str(folder/'qa-b2-small-args.json'))
    evaluate("function(){wx.navigateTo({url:'/pages/kit/collage?mode=grid'});return true;}")
    tap('.empty .btn-primary')
    tap('.btn-primary:not(.disabled)')
elif action == 'grid-again': tap('.btn-primary:not(.disabled)')
elif action == 'grid-check':
    state=evaluate("function(){const s=getApp().__qaB2,p=getCurrentPages().slice(-1)[0],fs=wx.getFileSystemManager();function exists(path){try{fs.accessSync(path);return 'present';}catch(e){return /no such file|not found|ENOENT/i.test(e.errMsg||e.message)?'absent':'unknown';}}return {route:p.route,summary:p.data.exportSummary,busy:p.data.exporting,tmp:s.exports.map(e=>exists(e.path)),work:s.saves.map(e=>[e.path.includes('/cc-helper-work/work-'),exists(e.path)]),source:exists(s.sources.G),plan:s.exports.map(e=>[e.destWidth,e.destHeight])};}")['result']['result']
    count=int(sys.argv[2]); assert len(state['tmp'])==count and state['tmp']==['absent']*count and state['work']==[[True,'absent']]*count and state['source']=='present' and not state['busy'], state
    shot('grid-'+str(count))
elif action == 'grid-release':
    evaluate("function(){const a=getApp(),s=a.__qaB2;Object.keys(s.original).forEach(k=>wx[k]=s.original[k]);Object.values(s.sources).forEach(p=>wx.getFileSystemManager().unlinkSync(p));delete a.__qaB2;wx.reLaunch({url:'/pages/overview/index'});return true;}")
elif action == 'held-save':
    evaluate("function(){const s=getApp().__qaB2;s.heldCalls=0;wx.saveImageToPhotosAlbum=o=>{s.held=o;s.heldCalls++;};return true;}")
    tap('.btn-primary:not(.disabled)')
    state=evaluate("function(){const s=getApp().__qaB2;wx.getFileSystemManager().accessSync(s.held.filePath);wx.navigateBack();return {started:s.heldCalls,held:true};}")['result']['result']
    assert state['started']==1
    evaluate("function(){const s=getApp().__qaB2;wx.getFileSystemManager().accessSync(s.held.filePath);s.held.success({});return true;}")
    state=evaluate("function(){const s=getApp().__qaB2,fs=wx.getFileSystemManager();fs.accessSync(s.sources.G);try{fs.accessSync(s.held.filePath);return 'present';}catch(e){return {removed:/no such file|not found|ENOENT/i.test(e.errMsg||e.message),calls:s.heldCalls,source:true};}}")['result']['result']
    assert state==dict(removed=True,calls=1,source=True)
elif action == 'stitch':
    import base64, struct, zlib
    def png(width):
        def chunk(name, data): return struct.pack('>I',len(data))+name+data+struct.pack('>I',zlib.crc32(name+data))
        header=struct.pack('>IIBBBBB',width,100,8,2,0,0,0)
        return base64.b64encode(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)+chunk(b'IDAT',zlib.compress((b'\0'+b'\xb0\xa0\xc0'*width)*100))+chunk(b'IEND',b'')).decode()
    data=json.dumps([png(100),png(500)])
    evaluate("function(){const s=getApp().__qaB2,fs=wx.getFileSystemManager();const bits="+data+";['A','B'].forEach((k,i)=>fs.writeFileSync(s.sources[k],bits[i],'base64'));s.selection=['A','B'];wx.saveImageToPhotosAlbum=o=>{wx.getImageInfo({src:o.filePath,success:r=>{s.stitchSize=[r.width,r.height];o.success({});},fail:o.fail});};wx.navigateTo({url:'/pages/kit/collage?mode=stitch'});return true;}")
    tap('.empty .btn-primary')
    tap('.op-btn.danger')
    state=evaluate("function(){const p=getCurrentPages().slice(-1)[0];return {input:p.data.stitchWidth,plan:p.plan().totalHeight,count:p.data.imgs.length};}")['result']['result']
    assert state==dict(input=500,plan=100,count=1), state
    tap('.btn-primary:not(.disabled)')
    state=evaluate("function(){return getApp().__qaB2.stitchSize;}")['result']['result']
    assert state==[500,100],state
    shot('stitch-single')
elif action == 'status':
    evaluate("function(){const a=getApp(),p=getCurrentPages();return {routes:p.map(x=>x.route),sdk:wx.getAppBaseInfo().SDKVersion,probe:!!(a.__qaB2||a._miniA3),busy:p.some(x=>x.data.saving||x.data.exporting||x.data.compressing)};}")
elif action == 'todo':
    evaluate((folder/'mini-a3-native-fixture.js').read_text())
    evaluate("function(){const s=getApp()._miniA3;s.map[s.keys[3]]={version:1,updatedAt:1,tasks:[{id:'cr1-check',title:'整理明天的文件',dueISO:'',repeat:'',note:'',done:false,source:'manual',createdAt:1}]};s.write=wx.setStorage;wx.setStorage=o=>{if(o.key===s.keys[3]&&!s.granted){s.held=o;return;}s.write(o);};wx.navigateTo({url:'/pages/todo/index'});return true;}")
    tap('.task-tick[data-id="cr1-check"]')
elif action == 'todo-tap': tap('.task-tick[data-id="cr1-check"]')
elif action == 'todo-check':
    state=evaluate("function(){const s=getApp()._miniA3,p=getCurrentPages().slice(-1)[0];return {held:!!s.held,undo:p.data.undo};}")['result']['result']
    assert state['held'] and state['undo']['committing'],state
    shot('todo-writing')
    evaluate("function(){const s=getApp()._miniA3;s.granted=true;s.write(s.held);s.held=null;return true;}")
    tap('.tab[data-key="done"]')
    tap('.undo-btn')
    state=evaluate("function(){const p=getCurrentPages().slice(-1)[0];return {tab:p.data.tab,ids:p.data.sections.flatMap(s=>s.items.map(i=>i.id)),undo:p.data.undo};}")['result']['result']
    assert state==dict(tab='today',ids=['cr1-check'],undo=None),state
    shot('todo-restored')
