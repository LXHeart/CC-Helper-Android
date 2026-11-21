'use strict';
// Expected behavior: architecture/model v2.0 IF05/06; qa-intake TC001/002/005/010.
const test=require('node:test'),assert=require('node:assert/strict');
const {harness,fixture,task,clone}=require('./_review-a1-fixture.cjs');
const kept=()=>fixture({items:[{id:'item-old',name:'old'}],ledgerEntries:[{id:'ledger-old',amountFen:12300}],weights:[{id:'weight-old',weightG:67500}]});
for(const prefs of [false,true]) for(const mode of ['fail','throw']) {
  test(`TC-review-001 main ${mode}, prefs=${prefs}: startup and second write cannot replace old data; retry/cold read`,async()=>{
    const h=harness(),{w,storage:s,core,app}=h;const raw=JSON.stringify(kept());w.store[s.LS_KEY]=raw;
    if(prefs)w.store[s.PREFS_KEY]=JSON.stringify({deviceId:'d-qa-a1',analytics:false});
    const read=w.getStorage;w.getStorage=o=>{if(o.key===s.LS_KEY){if(mode==='throw')throw Error('synthetic');return o.fail({errMsg:'data not found is not proof'});}read(o);};
    const r=await app.onLaunch();assert.equal(r.state,'ioError');assert.equal(r.writable,false);
    let applied=false;assert.equal(await s.commit(()=>{applied=true;core.getDB().dnd=true;return s.save(core.getDB());}),false);
    assert.equal(applied,false);assert.equal(await s.save(core.getDB(),true),false);
    assert.equal(await s.savePrefsQuiet({analytics:true}),false);assert.equal(h.calls.writes.length,0);assert.equal(h.calls.syncWrites.length,0);assert.equal(w.store[s.LS_KEY],raw);
    w.getStorage=read;const n=h.calls.reads.length;assert.equal((await app.reloadData({readOnly:true})).writable,true);assert(h.calls.reads.length>n);assert.equal(h.calls.writes.length,0);
    assert.equal(await s.commit(()=>{core.getDB().dnd=true;return s.save(core.getDB());}),true);
    const cold=await h.cold();assert.deepEqual(cold.main.db.items,kept().items);assert.deepEqual(cold.main.db.ledgerEntries,kept().ledgerEntries);assert.deepEqual(cold.main.db.weights,kept().weights);assert.equal(cold.main.db.dnd,true);
  });
}
test('TC-review-001 absence requires successful enumeration; empty startup/new todo positive controls',async()=>{
  const h=harness();const r=await h.app.onLaunch();assert.equal(r.state,'empty');assert.equal(r.writable,true);assert(h.calls.infos>0);
  assert.equal(await h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB());}),true);
  assert.equal((await h.todo.mutate(a=>a.concat(task('new')))).ok,true);
  assert.equal((await h.cold()).todo.tasks[0].id,'new');
});
for(const info of ['fail','missing','malformed']) test(`TC-review-001 unknown absence (${info}) refuses main/todo writes`,async()=>{
  const h=harness();if(info==='missing')delete h.w.getStorageInfo;
  else h.w.getStorageInfo=o=>info==='fail'?o.fail({}):o.success({keys:null});
  assert.equal((await h.app.onLaunch()).state,'ioError');assert.equal(await h.storage.save(h.core.getDB(),true),false);
  let called=false;const r=await h.todo.mutate(a=>{called=true;return a.concat(task('new'));});assert.equal(r.reason,'recoveryRequired');assert.equal(called,false);assert.equal(h.calls.writes.length,0); // D-221: startup cannot establish journal absence
});
for(const raw of ['',null,42]) test(`TC-review-001 success content ${JSON.stringify(raw)} is damaged, never absent`,async()=>{
  const h=harness();h.w.store[h.storage.LS_KEY]=raw;h.w.store[h.todo.TODO_KEY]=raw;
  assert.equal((await h.storage.load()).state,'corrupted');assert.equal((await h.todo.loadState()).state,'corrupted');
  assert.equal(await h.storage.save(h.core.getDB(),true),false);assert.equal((await h.todo.mutate(a=>a)).ok,false);assert.equal(h.calls.writes.length,0);
});
test('TC-review-001 todo IO failure preserves existing, recovered legitimate addition retains both on cold read',async()=>{
  const h=harness();await h.seed(fixture(),[task('existing')]);const raw=clone(h.w.store[h.todo.TODO_KEY]),read=h.w.getStorage;
  h.w.getStorage=o=>o.key===h.todo.TODO_KEY?o.fail({errMsg:'system'}):read(o);
  assert.equal((await h.todo.mutate(a=>a.concat(task('new')))).reason,'readFailed');assert.deepEqual(h.w.store[h.todo.TODO_KEY],raw);
  h.w.getStorage=read;assert.equal((await h.todo.mutate(a=>a.concat(task('new')))).ok,true);assert.deepEqual((await h.cold()).todo.tasks.map(x=>x.id),['existing','new']);
});
test('TC-review-001 remove failure + unknown verification never reports success (main and todo); absent is idempotent',async()=>{
  const h=harness();await h.seed(kept(),[task('existing')]);const before=clone(h.w.store);const read=h.w.getStorage,remove=h.w.removeStorage;
  h.w.removeStorage=o=>o.fail({errMsg:'system'});h.w.getStorage=o=>o.fail({errMsg:'system'});h.w.getStorageInfo=o=>o.fail({errMsg:'system'});
  assert.equal(await h.todo.clear(),false);const r=await h.storage.clearAll();assert.equal(r.ok,false);assert.equal(r.mainDeleted,false);assert.deepEqual(h.w.store,before);
  h.w.getStorage=read;h.w.getStorageInfo=o=>o.success({keys:Object.keys(h.w.store)});delete h.w.store[h.todo.TODO_KEY];assert.equal(await h.todo.clear(),false,'unknown journal keeps maintenance closed');
  assert.equal((await h.storage.recoverPendingClear()).reason,'noPendingClear');assert.equal(await h.todo.clear(),true);h.w.removeStorage=remove;
});
for(const fault of ['backupWrite','backupRead','mismatch','mainWrite']) test(`TC-review-005 ${fault}: retain raw, block second write, protected recovery and cold read`,async()=>{
  const h=harness(),s=h.storage,w=h.w;const raw='{ "items":[{"id":"recoverable-fragment"}';w.store[s.LS_KEY]=raw;w.store[s.PREFS_KEY]=JSON.stringify({deviceId:'d-old',analytics:false});
  const write=w.setStorage,read=w.getStorage;
  w.setStorage=o=>((fault==='backupWrite'&&o.key===s.CORRUPTED_KEY)||(fault==='mainWrite'&&o.key===s.LS_KEY))?o.fail({}):write(o);
  w.getStorage=o=>o.key===s.CORRUPTED_KEY&&fault==='backupRead'?o.fail({}):o.key===s.CORRUPTED_KEY&&fault==='mismatch'?o.success({data:'not-the-original'}):read(o);
  const r=await h.app.onLaunch();assert.equal(r.writable,false);assert.equal(w.store[s.LS_KEY],raw);assert.equal(await s.save(h.core.getDB(),true),false);assert.equal(w.store[s.LS_KEY],raw);
  w.setStorage=write;w.getStorage=read;const ro=await h.app.reloadData({readOnly:true});assert.equal(ro.writable,false);assert.equal(w.store[s.LS_KEY],raw);
  const fixed=await s.load({recoverCorrupted:true});assert.equal(fixed.writable,true);assert.equal(w.store[s.CORRUPTED_KEY],raw);assert.equal(fixed.db.deviceId,'d-old');assert.equal(fixed.db.analytics,false);
  const cold=await h.cold();assert.equal(cold.main.state,'ok');assert.equal(w.store[s.CORRUPTED_KEY],raw);
});
test('TC-review-005 object raw retains type/structure; ready waits for backup + verification + reset; quiet preserves copy',async()=>{
  const h=harness(),s=h.storage,w=h.w;const raw={items:'broken',fragment:{keep:['x',2]}};w.store[s.LS_KEY]=clone(raw);
  const gate=h.hold(s.CORRUPTED_KEY);let ready=false;const p=h.app.onLaunch().then(r=>{ready=true;return r;});await h.H.tick();assert.equal(ready,false);assert.deepEqual(w.store[s.LS_KEY],raw);
  assert.equal(await s.save(h.core.getDB(),true),false);gate.release();gate.stop();assert.equal((await p).writable,true);assert.deepEqual(w.store[s.CORRUPTED_KEY],raw);
  assert.equal(await s.save(h.core.getDB(),true),true);assert.deepEqual(w.store[s.CORRUPTED_KEY],raw);
  assert.equal(await s.save(h.core.getDB()),true);assert.equal(Object.hasOwn(w.store,s.CORRUPTED_KEY),false);
});
test('TC-review-002 Promise reject rolls back DB and counters, queue allows next unrelated write and cold read',async()=>{
  const h=harness();await h.seed(kept());h.storage.setEverAdded(7);h.storage.setFavHintOff(true);
  const r=await h.storage.commit(()=>{h.core.getDB().ledgerEntries=[];h.storage.setEverAdded(99);h.storage.setFavHintOff(false);return Promise.reject(Error('synthetic'));});
  assert.equal(r,false);assert.equal(h.core.getDB().ledgerEntries[0].amountFen,12300);assert.equal(h.storage.getEverAdded(),7);assert.equal(h.storage.getFavHintOff(),true);
  assert.equal(await h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB());}),true);assert.equal((await h.cold()).main.db.ledgerEntries[0].amountFen,12300);
});
test('TC-review-010 in-flight main commit and readonly reload serialize; concurrent retries coalesce, later retry reads again',async()=>{
  const h=harness();await h.seed(kept());const gate=h.hold(h.storage.LS_KEY);
  const p=h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB());});await h.H.tick();assert.equal(gate.pending.length,1);
  const n=h.calls.reads.length;const r1=h.app.reloadData({readOnly:true}),r2=h.app.reloadData({readOnly:true});assert.equal(r1,r2);await h.H.tick();assert.equal(h.calls.reads.length,n);
  gate.release();gate.stop();assert.equal(await p,true);assert.equal((await r1).db.dnd,true);const writes=h.calls.writes.length,reads=h.calls.reads.length;
  await h.app.reloadData({readOnly:true});assert(h.calls.reads.length>reads);assert.equal(h.calls.writes.length,writes);assert.equal((await h.cold()).main.db.dnd,true);
});
test('TC-review-001/010 export refuses unknown main/todo; recovered complete backup uses existing envelope',async()=>{
  // architecture 3.6 / IF01: recovered export needs valid required record fields.
  // Other kept() callers intentionally preserve sparse raw records and stay unchanged.
  const db=kept(),date='2026-11-01';db.ledgerEntries[0]={...db.ledgerEntries[0],type:'expense',date};db.weights[0]={...db.weights[0],unit:'kg',date,createdAt:1};
  const h=harness();await h.seed(db,[task('existing')]);const read=h.w.getStorage,raw=h.w.store[h.storage.LS_KEY];let mainFaults=0,todoFaults=0;
  h.w.getStorage=o=>o.key===h.storage.LS_KEY?(mainFaults++,o.fail({})):read(o);await h.app.reloadData({readOnly:true});assert.equal(mainFaults,1);assert.equal((await h.storage.exportBackup()).json,null);
  h.w.getStorage=read;const reads=h.calls.reads.length;await h.app.reloadData({readOnly:true});assert(h.calls.reads.length>reads);h.w.getStorage=o=>o.key===h.todo.TODO_KEY?(todoFaults++,o.fail({})):read(o);assert.equal((await h.storage.exportBackup()).json,null);assert.equal(todoFaults,1,'valid main must reach the independent todo read failure');
  h.w.getStorage=read;const r=await h.storage.exportBackup();assert.equal(r.ok,true);const p=JSON.parse(r.json);assert.equal(p.ledgerEntries[0].amountFen,12300);assert.equal(p.weights[0].weightG,67500);assert.equal(p.todo.tasks[0].id,'existing');assert.equal(Object.keys(p).length,12);assert.equal(Object.hasOwn(p,'deviceId'),false);assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(h.calls.writes.length,0);assert.equal(h.calls.syncWrites.length,0);
});
