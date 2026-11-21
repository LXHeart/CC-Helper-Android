'use strict';
// TEST15-DATA-FIX-01: expectations from source AC and T-review-001-test15-contract v1.
// Replace only wx persistence/telemetry boundaries; business modules and queues are real.
const test=require('node:test'),assert=require('node:assert/strict');
const {harness,fixture,task,clone}=require('./_review-a1-fixture.cjs');
const tick=()=>new Promise(r=>setImmediate(r));
function setup(t){
 const h=harness(); t.after(()=>h.stop()); const w=h.w;
 h.ops=[];h.failKey='';h.holdKey='';h.held=[];
 w.getStorage=o=>{h.ops.push(['read',o.key]);setImmediate(()=>Object.hasOwn(w.store,o.key)?o.success({data:clone(w.store[o.key])}):o.fail({errMsg:'controlled absent'}));};
 w.getStorageInfo=o=>setImmediate(()=>o.success({keys:Object.keys(w.store)}));
 w.setStorage=o=>{const data=clone(o.data);h.ops.push(['write',o.key]);const done=()=>{if(h.failKey===o.key){h.failKey='';h.ops.push(['fail',o.key]);o.fail({errMsg:'controlled write fail'});}else{w.store[o.key]=data;o.success({});}};if(h.holdKey===o.key)h.held.push(done);else setImmediate(done);};
 w.removeStorage=o=>{h.ops.push(['remove',o.key]);setImmediate(()=>{delete w.store[o.key];o.success({});});};
 w.setStorageSync=(k,v)=>{h.ops.push(['sync',k]);w.store[k]=clone(v);};
 w.reportEvent=(n,p)=>h.ops.push(['event',n,clone(p)]);
 h.disk=()=>JSON.parse(w.store[h.storage.LS_KEY]);
 h.seedData=async(db=fixture({analytics:false}),tasks=[])=>h.seed(db,tasks);
 // Queue barrier must not reload disk: a reload could mask failed in-memory rollback.
 h.drain=async()=>{await h.storage.commitInternal(()=>true);await tick();};
 h.scan=async kind=>{const a=require('../utils/alerts.js');let result;const preview=a[kind||'scanAll'](r=>result=r);await h.drain();return {preview,result};};
 return h;
}
function item(h,final=false){return {id:'QA-SCAN-A',name:'合成牛奶',cat:'c_food',directExpiry:h.core.toISO(h.core.addDays(h.core.today(),final?-2:1)),createdAt:1,alerted:'',ackAt:final?1:null,handledAt:null};}

test('DATA-A01 / todo001–003: pure/mixed bad records reject read, both export constructors and all mutate callbacks; raw exact',async t=>{
 const h=setup(t),model=require('../utils/todo.js');await h.seedData();
 for(const tasks of [[null],[null,task('B')],[false],[{title:''}]]){
  const raw=JSON.stringify({version:1,tasks,updatedAt:123});h.w.store[h.todo.TODO_KEY]=raw;
  const s=await h.todo.loadState();assert.equal(s.state,'corrupted');assert.equal(s.envelope,null);
  let invoked=0;const at=h.ops.length;
  for(const action of ['add','edit','complete','undo','uncomplete','clearDone']){
   const r=await h.todo.mutate(xs=>{invoked++;return xs;});assert.equal(r.reason,'readFailed',action);
  }
  assert.equal(invoked,0);assert.equal(h.ops.slice(at).filter(x=>x[0]==='write').length,0);
  assert.equal((await h.storage.exportBackup()).ok,false);assert.throws(()=>model.exportTasksPayload(tasks));
  assert.equal(h.w.store[h.todo.TODO_KEY],raw);
 }
});
test('DATA-A02 / IF06: no-loss legacy compatibility stays readable and read-only; failed edit then independent completion and cold',async t=>{
 const h=setup(t);await h.seedData();
 const variants=[[],[task('A',{dueISO:null})],{version:1,tasks:[task('A',{dueISO:''})],updatedAt:123},{version:1,tasks:[{title:' legacy ',repeat:'bad',dueISO:'bad'}],updatedAt:123}];
 for(const v of variants){h.w.store[h.todo.TODO_KEY]=clone(v);const at=h.ops.length;assert.equal((await h.todo.loadState()).state,'ok');assert.deepEqual(h.w.store[h.todo.TODO_KEY],v);assert.equal(h.ops.slice(at).some(x=>x[0]==='write'),false);}
 await h.seedData(fixture({analytics:false}),[task('A'),task('B')]);h.failKey=h.todo.TODO_KEY;
 assert.equal((await h.todo.mutate(xs=>xs.map(x=>x.id==='A'?{...x,note:'FAILED'}:x))).ok,false);
 assert.equal((await h.todo.mutate(xs=>xs.map(x=>x.id==='B'?{...x,done:true,doneAt:'2026-11-20T00:00:00Z'}:x))).ok,true);
 const cold=await h.cold();assert.equal(cold.todo.tasks.find(x=>x.id==='A').note,'');assert.equal(cold.todo.tasks.find(x=>x.id==='B').done,true);assert.equal(h.ops.filter(x=>x[0]==='fail').length,1);
});
test('DATA-A03 / todo002: each export independently rejects pure/mixed loss instead of returning a shortened success',async t=>{
 const h=setup(t),model=require('../utils/todo.js');await h.seedData();
 for(const tasks of [[null],[null,task('B')]]){
  const raw=JSON.stringify({version:1,tasks,updatedAt:123});h.w.store[h.todo.TODO_KEY]=raw;
  const app=await h.storage.exportBackup();assert.equal(app.ok,false);assert.equal(app.json,null);
  assert.throws(()=>model.exportTasksPayload(tasks));assert.equal(h.w.store[h.todo.TODO_KEY],raw);
 }
});
test('DATA-A04 / todo003: damaged-source public mutate denies callback and next ordinary write, preserving bytes on cold read',async t=>{
 const h=setup(t);await h.seedData();const raw=JSON.stringify({version:1,tasks:[null,task('B'),task('C')],updatedAt:123});h.w.store[h.todo.TODO_KEY]=raw;let callbacks=0;const at=h.ops.length;
 for(const id of ['B','C'])assert.equal((await h.todo.mutate(xs=>{callbacks++;return xs.map(x=>x.id===id?{...x,done:true}:x);})).reason,'readFailed');
 assert.equal(callbacks,0);assert.equal(h.ops.slice(at).some(x=>x[0]==='write'),false);assert.equal(h.w.store[h.todo.TODO_KEY],raw);assert.equal((await h.cold()).todo.state,'corrupted');assert.equal(h.w.store[h.todo.TODO_KEY],raw);
});
for(const final of [false,true])test('DATA-B01 / expiry003 '+(final?'finals':'ordinary')+': failed scan cannot be carried by next unrelated write/cold',async t=>{
 const h=setup(t);const db=fixture({analytics:false,notify:true,dnd:false});db.items=[item(h,final)];await h.seedData(db);
 const before=clone(h.core.getDB());h.failKey=h.storage.LS_KEY;
 const {result}=await h.scan(final?'scanFinals':'scanAlerts');assert.equal(h.ops.filter(x=>x[0]==='fail').length,1);
 assert.deepEqual(h.core.getDB().items,before.items,'failed scan rollback');assert.deepEqual(result,{ok:false,alerts:[],finals:[]});
 assert.equal(await h.storage.commit(()=>{h.core.getDB().threshold=15;return h.storage.save(h.core.getDB());}),true);
 const cold=await h.cold();assert.deepEqual(cold.main.db.items,before.items);assert.equal(cold.main.db.threshold,15);
});
test('DATA-B02 / IF09: duplicate previews do not prewrite shared DB; settled notifications exactly once',async t=>{
 const h=setup(t);await h.seedData(fixture({analytics:false,items:[item(h)]}));const a=require('../utils/alerts.js'),before=clone(h.core.getDB()),results=[];
 const p1=a.scanAll(x=>results.push(x)),p2=a.scanAll(x=>results.push(x));assert.equal(p1.alerts.length,1);assert.equal(p2.alerts.length,1);assert.deepEqual(h.core.getDB(),before);
 p1.alerts[0].name='mutated consumer copy';await h.drain();assert.equal(results.length,2);assert.equal(results.flatMap(x=>x.alerts).length,1);assert.equal(h.disk().items[0].name,'合成牛奶');assert.equal(h.ops.filter(x=>x[0]==='write'&&x[1]===h.storage.LS_KEY).length,1);
});
for(const mode of ['false','throw','reject'])test('DATA-B03 / IF09 '+mode+': internal rollback includes counters; next transaction remains live',async t=>{
 const h=setup(t);await h.seedData();const before=clone(h.core.getDB()),ever=h.storage.getEverAdded(),fav=h.storage.getFavHintOff();
 assert.equal(await h.storage.commitInternal(()=>{h.core.getDB().threshold=30;h.storage.setEverAdded(999);h.storage.setFavHintOff(!fav);if(mode==='throw')throw Error('controlled');return mode==='reject'?Promise.reject(Error('controlled')):false;}),false);
 assert.deepEqual(h.core.getDB(),before);assert.equal(h.storage.getEverAdded(),ever);assert.equal(h.storage.getFavHintOff(),fav);assert.equal(await h.storage.commit(()=>h.storage.save(h.core.getDB())),true);assert.deepEqual(h.disk(),before);
});
for(const fail of [false,true])test('DATA-B04 / IF09: admitted user write '+(fail?'fails':'succeeds')+' then scan recalculates and persists',async t=>{
 const h=setup(t);await h.seedData(fixture({analytics:false,items:[item(h)]}));h.holdKey=h.storage.LS_KEY;if(fail)h.failKey=h.storage.LS_KEY;
 const p=h.storage.commit(()=>{h.core.getDB().threshold=15;return h.storage.save(h.core.getDB());});await tick();await tick();assert.equal(h.held.length,1);
 const a=require('../utils/alerts.js');let result;assert.equal(a.scanAll(x=>result=x).alerts.length,1);assert.equal(h.core.getDB().items[0].alerted,'');h.holdKey='';h.held.shift()();assert.equal(await p,!fail);await h.drain();assert.equal(result.ok,true);assert.equal(result.alerts.length,1);assert.equal(h.disk().threshold,fail?7:15);assert.ok(h.disk().items[0].alerted.includes(fail?'T7':'T15'));assert.equal((await h.scan()).result.alerts.length,0);
});
for(const name of ['home','alert'])test('DATA-B06 / '+name+': actual consumer waits for commit, hides late tips, catches final render failure',async t=>{
 const h=setup(t);await h.seedData(fixture({analytics:false,items:[item(h,true)]}));h.holdKey=h.storage.LS_KEY;
 const p=await h.page('pages/'+name+'/index.js');assert.equal(h.held.length,1);assert.equal(h.w.pending.toasts.length,0);assert.equal(h.disk().items[0].handledAt,null);
 h.holdKey='';h.held.shift()();await h.drain();assert.ok(h.disk().items[0].handledAt);assert.equal(h.w.pending.toasts.length,1);assert.equal(p.data.loadError,false);if(name==='alert'){assert.equal(p.data.finals.length,1);assert.equal(p.data.muted.length,0);}
 await h.seedData(fixture({analytics:false,items:[item(h,true)]}));h.w.pending.toasts.length=0;h.holdKey=h.storage.LS_KEY;p.onShow();await tick();await tick();assert.equal(h.held.length,1);p.onHide();h.holdKey='';h.held.shift()();await h.drain();assert.equal(h.w.pending.toasts.length,0);
 await h.seedData(fixture({analytics:false,items:[item(h,true)]}));h.holdKey=h.storage.LS_KEY;p.onShow();await tick();await tick();assert.equal(h.held.length,1);p.render=()=>{throw Error('controlled render');};h.holdKey='';h.held.shift()();await h.drain();assert.equal(p.data.loadError,true);
});
for(const field of ['amountFen','date'])test('DATA-C01 / expiry001 '+field+': each export re-reads main; repaired third succeeds without business writes',async t=>{
 const h=setup(t);const entry={id:'A',type:'expense',amountFen:12345,categoryId:'food',date:'2026-11-20',createdAt:1},db=fixture({analytics:false,ledgerEntries:[entry]});await h.seedData(db,[task('T')]);
 const broken=clone(db);broken.ledgerEntries[0][field]='bad';h.w.store[h.storage.LS_KEY]=JSON.stringify(broken);await h.app.reloadData({readOnly:true});const at=h.ops.length;
 assert.equal((await h.storage.exportBackup()).ok,false);assert.equal((await h.storage.exportBackup()).ok,false);h.w.store[h.storage.LS_KEY]=JSON.stringify(db);
 const r=await h.storage.exportBackup(123);assert.equal(r.ok,true);const p=JSON.parse(r.json);assert.equal(Object.keys(p).length,12);assert.deepEqual(p.ledgerEntries,[entry]);assert.equal(p.todo.tasks.length,1);assert.equal(p.todo.updatedAt,1);for(const key of ['deviceId','aiKey','recoveryJournal'])assert.equal(Object.hasOwn(p,key),false);
 const ops=h.ops.slice(at);assert.equal(ops.filter(x=>x[0]==='read'&&x[1]===h.storage.LS_KEY).length,3);assert.equal(ops.some(x=>['write','sync','remove'].includes(x[0])),false);
});
test('DATA-C02 / IF01: maintenance requested during admitted export read drains without a partial artifact or deadlock',async t=>{
 const h=setup(t);await h.seedData();const get=h.w.getStorage;let held;
 h.w.getStorage=o=>{if(o.key===h.storage.LS_KEY&&!held){held=o;return;}get(o);};
 const exporting=h.storage.exportBackup();await tick();assert.ok(held);
 const clearing=h.storage.clearAll();await tick();assert.equal(h.ops.some(x=>x[0]==='remove'),false,'clear waits for admitted export');h.w.getStorage=get;get(held);
 const r=await exporting;assert.equal(r.ok,false);assert.equal(r.json,null);assert.equal((await clearing).ok,true);assert.equal(Object.hasOwn(h.w.store,h.storage.LS_KEY),false);
});
test('DATA-B05 / IF09: actual maintenance rejects scan with no write, failed clear restores and normal scan remains usable',async t=>{
 const h=setup(t);await h.seedData(fixture({analytics:false,items:[item(h)]}));const raw=h.w.store[h.storage.LS_KEY],remove=h.w.removeStorage;let held;
 h.w.removeStorage=o=>{if(o.key===h.storage.LS_KEY&&!held){held=o;return;}remove(o);};const clearing=h.storage.clearAll();for(let n=0;n<30&&!held;n++)await tick();assert.ok(held,'clear reached primary removal barrier after journal preparation');const at=h.ops.length;
 const a=require('../utils/alerts.js');let result;assert.deepEqual(a.scanAll(x=>result=x),{alerts:[],finals:[]});await tick();assert.deepEqual(result,{ok:false,alerts:[],finals:[]});assert.equal(h.ops.slice(at).some(x=>x[0]==='write'),false);
 h.w.removeStorage=remove;held.fail({errMsg:'controlled remove failure'});assert.equal((await clearing).ok,false);assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal((await h.scan()).result.ok,true);
});
test('DATA-B07 / IF09: real alert ack, restore and all keep records and refresh after committed writes',async t=>{
 const h=setup(t);const one=item(h),two={...one,id:'QA-SCAN-B'};await h.seedData(fixture({analytics:false,items:[one,two]}));const p=await h.page('pages/alert/index.js');await h.drain();
 p.onAck({currentTarget:{dataset:{id:one.id}}});await h.drain();assert.ok(h.disk().items[0].ackAt);assert.equal(p.data.muted.length,1);
 p.onRestore({currentTarget:{dataset:{id:one.id}}});await h.drain();assert.equal(h.disk().items[0].ackAt,null);assert.equal(p.data.muted.length,0);
 p.onAckAll();await h.drain();assert.equal(h.disk().items.length,2);assert.ok(h.disk().items.every(x=>x.ackAt));assert.equal(p.data.muted.length,2);
});
test('DATA-C03 / IF01: export is serialized after prior write and before following write',async t=>{
 const h=setup(t);await h.seedData();h.holdKey=h.storage.LS_KEY;
 const first=h.storage.commit(()=>{h.core.getDB().threshold=15;return h.storage.save(h.core.getDB());});await tick();await tick();const at=h.ops.length;
 const exp=h.storage.exportBackup();const last=h.storage.commit(()=>{h.core.getDB().threshold=30;return h.storage.save(h.core.getDB());});await tick();assert.equal(h.ops.slice(at).some(x=>x[0]==='read'),false);
 h.holdKey='';h.held.shift()();assert.equal(await first,true);assert.equal(JSON.parse((await exp).json).threshold,15);assert.equal(await last,true);assert.equal(h.disk().threshold,30);
});
test('DATA-C04 / expiry004: mixed close hold/failure/success; three-field payload, no items access, event throw does not stop UI',async t=>{
 const h=setup(t),db=fixture({analytics:true,items:[null,item(h)]});await h.seedData(db);const p=await h.page('pages/settings/index.js',{focus:'common'});const eventCount=()=>h.ops.filter(x=>x[0]==='event'&&x[1]==='analytics_toggle').length;
 h.holdKey=h.storage.LS_KEY;h.failKey=h.storage.LS_KEY;p.onToggleAnalytics({detail:{value:false}});await tick();await tick();assert.equal(h.held.length,1);assert.equal(eventCount(),0);h.holdKey='';h.held.shift()();await h.drain();assert.equal(h.disk().analytics,true);assert.equal(p.data.analytics,true);assert.equal(eventCount(),0);
 p.onToggleAnalytics({detail:{value:false}});await h.drain();assert.equal(p.data.analytics,false);assert.equal(eventCount(),1);const ev=h.ops.find(x=>x[0]==='event'&&x[1]==='analytics_toggle');assert.deepEqual(Object.keys(ev[2]).sort(),['device_id','enabled','session_id']);assert.equal(ev[2].enabled,'false');assert.deepEqual(h.disk().items,db.items);
 const track=require('../utils/track.js'),items=h.core.getDB().items;let itemsAccesses=0;Object.defineProperty(h.core.getDB(),'items',{configurable:true,get(){itemsAccesses++;throw Error('items must not be read');}});assert.equal(track.track('analytics_toggle',{enabled:false,item_count:999,foreign:'forbidden',session_id:'override',device_id:'override'},{force:true,omitItemCount:true}),true);assert.equal(itemsAccesses,0,'toggle must not inspect items');const guarded=h.ops.filter(x=>x[0]==='event').at(-1)[2];assert.deepEqual(Object.keys(guarded).sort(),['device_id','enabled','session_id']);assert.notEqual(guarded.session_id,'override');assert.notEqual(guarded.device_id,'override');Object.defineProperty(h.core.getDB(),'items',{configurable:true,writable:true,value:items});
 h.w.reportEvent=()=>{throw Error('platform report rejected');};p.onToggleAnalytics({detail:{value:true}});await h.drain();assert.equal(p.data.analytics,true);p.onToggleAnalytics({detail:{value:false}});await h.drain();assert.equal(p.data.analytics,false);
 assert.equal(await h.storage.commit(()=>{h.core.getDB().threshold=15;return h.storage.save(h.core.getDB());}),true);assert.equal((await h.cold()).main.db.analytics,false);
});
