const assert=require('node:assert/strict'),path=require('node:path');
const root=process.cwd(),u=n=>require(path.join(root,'miniprogram/utils/'+n+'.js'));
const storage=u('storage'),core=u('core'),alerts=u('alerts'),todo=u('todo-store'),track=u('track');
const copy=v=>JSON.parse(JSON.stringify(v)),values=new Map(),calls=[];let failures=0,hold=null,waiting=null;
const app={globalData:{},_dataVersion:0};global.getApp=()=>app;
global.wx={getStorage:o=>{calls.push(['read',o.key]);setImmediate(()=>values.has(o.key)?o.success({data:copy(values.get(o.key))}):o.fail({errMsg:'absent'}));},getStorageInfo:o=>setImmediate(()=>o.success({keys:[...values.keys()]})),setStorage:o=>{calls.push(['write',o.key]);const run=()=>{if(failures>0){failures--;o.fail({errMsg:'controlled'});}else{values.set(o.key,copy(o.data));o.success({});}};if(hold){waiting=()=>{hold=null;waiting=null;run()};hold();}else setImmediate(run);},setStorageSync:(k,v)=>{calls.push(['syncWrite',k]);values.set(k,copy(v));},removeStorage:o=>{calls.push(['remove',o.key]);setImmediate(()=>{values.delete(o.key);o.success({})})},showToast:o=>calls.push(['toast',o.title]),reportEvent:(n,p)=>calls.push(['event',n,copy(p)])};
const base=()=>({...copy(core.DEFAULTS),schemaVersion:5,analytics:false,notify:true,dnd:false,deviceId:'mini-data-control',weights:[],ledgerEntries:[],weightSettings:{unit:'jin',heightCm:null,targetWeightG:null,targetDate:'',onboarded:true},lastCategory:null,lastShelfByCat:{}});
const item=(final=false)=>({id:'scan-A',name:'合成牛奶',cat:'c_food',prod:core.toISO(core.addDays(core.today(),final?-3:2)),shelfVal:1,shelfUnit:'d',openDate:'',openVal:'',openUnit:'m',directExpiry:'',note:'',createdAt:123,alerted:'',ackAt:final?123:null,handledAt:null});
const cold=()=>JSON.parse(values.get(storage.LS_KEY));
const seed=async(db)=>{values.set(storage.LS_KEY,JSON.stringify(db));await storage.load();};
const scan=(kind='scanAll')=>new Promise(resolve=>{const preview=alerts[kind](resolve);assert.ok(kind==='scanAll'?Array.isArray(preview.alerts):Array.isArray(preview));});
const tick=()=>new Promise(r=>setImmediate(r));
(async()=>{
for(const final of [false,true]){
 const db=base();db.items=[item(final)];await seed(db);const before=copy(core.getDB());failures=1;
 const done=new Promise(resolve=>{const preview=alerts[final?'scanFinals':'scanAlerts'](resolve);assert.equal(preview.length,1);assert.deepEqual(core.getDB(),before,'sync preview cannot mutate');});
 assert.deepEqual(await done,{ok:false,alerts:[],finals:[]});assert.deepEqual(core.getDB(),before);assert.deepEqual(cold().items,db.items);
 assert.equal(await storage.commit(()=>{core.getDB().threshold=15;return storage.save(core.getDB())}),true);await storage.load();assert.deepEqual(core.getDB().items,db.items,'second write cannot commit failed scan');
 const result=await scan(final?'scanFinals':'scanAlerts');assert.equal(result.ok,true);assert.equal((final?result.finals:result.alerts).length,1);assert.equal((final?(await scan('scanFinals')).finals:(await scan('scanAlerts')).alerts).length,0);
}
for(const fail of [true,false]){
 const db=base();db.items=[item()];await seed(db);let reached;const blocked=new Promise(r=>reached=r);hold=reached;failures=fail?1:0;
 const a=storage.commit(()=>{core.getDB().threshold=15;return storage.save(core.getDB())});await blocked;
 const preview=alerts.scanAll();assert.equal(preview.alerts.length,1);assert.equal(core.getDB().items[0].alerted,'');waiting();assert.equal(await a,!fail);
 await storage.load();assert.equal(core.getDB().threshold,fail?7:15);assert.notEqual(core.getDB().items[0].alerted,'');assert.equal((await scan()).alerts.length,0);
}
for(const mode of ['false','throw','reject']){
 await seed(base());const before=copy(core.getDB()),ever=storage.getEverAdded(),fav=storage.getFavHintOff();
 assert.equal(await storage.commitInternal(()=>{core.getDB().threshold=30;storage.setEverAdded(999);storage.setFavHintOff(!fav);if(mode==='throw')throw Error('controlled');return mode==='reject'?Promise.reject(Error('controlled')):false}),false);
 assert.deepEqual(core.getDB(),before);assert.equal(storage.getEverAdded(),ever);assert.equal(storage.getFavHintOff(),fav);assert.equal(await storage.commit(()=>storage.save(core.getDB())),true);
}
await seed(base());values.set(todo.TODO_KEY,{version:1,tasks:[],updatedAt:111});
const valid=copy(cold());const invalid=copy(valid);invalid.ledgerEntries=[{id:'bad',type:'expense',amountFen:'bad',dateISO:'2026-11-20',createdAt:'2026-11-20T00:00:00Z'}];
let at=calls.length;values.set(storage.LS_KEY,JSON.stringify(invalid));assert.equal((await storage.exportBackup()).ok,false);assert.equal((await storage.exportBackup()).ok,false);
values.set(storage.LS_KEY,JSON.stringify(valid));const exported=await storage.exportBackup(123);assert.equal(exported.ok,true);assert.equal(Object.keys(JSON.parse(exported.json)).length,12);assert.equal(JSON.parse(exported.json).todo.updatedAt,111);
assert.equal(calls.slice(at).filter(c=>c[0]==='read'&&c[1]===storage.LS_KEY).length,3);assert.equal(calls.slice(at).filter(c=>['write','syncWrite','remove'].includes(c[0])).length,0);
values.set(todo.TODO_KEY,{version:1,tasks:[null],updatedAt:111});assert.equal((await storage.exportBackup()).reason,'todoReadFailed');
values.set(todo.TODO_KEY,{version:1,tasks:[],updatedAt:111});values.set(storage.LS_KEY,'{broken');assert.equal((await storage.exportBackup()).ok,false);values.set(storage.LS_KEY,JSON.stringify(valid));assert.equal((await storage.exportBackup()).ok,true);assert.equal(app.globalData.loadError,false);
const mixed=base();mixed.analytics=true;mixed.items=[null,item()];await seed(mixed);at=calls.length;
assert.equal(await storage.commit(()=>{core.getDB().analytics=false;return storage.save(core.getDB())}),true);assert.equal(track.track('analytics_toggle',{enabled:false,item_count:99},{force:true,omitItemCount:true}),true);
const event=calls.slice(at).filter(c=>c[0]==='event');assert.equal(event.length,1);assert.deepEqual(Object.keys(event[0][2]).sort(),['device_id','enabled','session_id']);assert.equal(event[0][2].enabled,'false');assert.deepEqual(cold().items,mixed.items);assert.equal(cold().analytics,false);
console.log(JSON.stringify({result:'PASS',scanFailureBranches:2,rollbackModes:3,userWriteScanInterleavings:2,mainReadPerExport:true,exportZeroBusinessWrites:true,corruptReadRecovery:true,mixedToggleWhitelist:true}));
})().catch(e=>{console.error(e);process.exitCode=1});
