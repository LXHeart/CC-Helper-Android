'use strict';
// Production Page methods and callbacks; expected results come from listed ACs, not helper output.
const test=require('node:test'),assert=require('node:assert/strict');
const {harness,fixture,task,clone}=require('./_review-a1-fixture.cjs');
const event=id=>({currentTarget:{dataset:{id}}});
const entry=()=>({id:'A',type:'expense',amountFen:12300,categoryId:'food',date:new Date().toLocaleDateString('en-CA'),source:'manual',createdAt:1});
async function finished(h){await h.todo.loadState();await h.H.tick(2);}

test('TC-review-002 ledger confirm/fail -> unrelated successful write -> production cold load; real successful deletion control',async()=>{
  const h=harness();await h.seed(fixture({ledgerEntries:[entry()]}));const p=await h.page('pages/ledger/detail.js',{id:'A'});
  const write=h.w.setStorage;let failed=0;h.w.setStorage=o=>{if(o.key===h.storage.LS_KEY&&!failed++){o.fail({});return;}write(o);};
  p.onDelete();await h.H.tick(3);assert.equal(failed,1,'injected failure must be reached');assert.equal(h.core.getDB().ledgerEntries.length,1);assert.equal(JSON.parse(h.w.store[h.storage.LS_KEY]).ledgerEntries.length,1);
  assert(h.w.pending.toasts.includes('保存失败，请重试'));assert.equal(await h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB());}),true);
  const raw=h.w.store[h.storage.LS_KEY];assert.equal((await h.cold()).main.db.ledgerEntries[0].amountFen,12300);h.stop();
  const good=harness();good.w.store[good.storage.LS_KEY]=raw;await good.app.onLaunch();const detail=await good.page('pages/ledger/detail.js',{id:'A'});detail.onDelete();await good.H.tick(3);
  assert.equal((await good.cold()).main.db.ledgerEntries.length,0);
  // Production deletion navigates after 600ms; settle it before replacing global wx.
  await new Promise(resolve=>setTimeout(resolve,650));good.stop();
});
for(const failFirst of [false,true]) test(`TC-review-004 independent list A/detail B competition, first write failure=${failFirst}`,async()=>{
  const h=harness();await h.seed(fixture(),[task('A'),task('B')]);const a=await h.page('pages/todo/index.js'),b=await h.page('pages/todo/detail.js',{id:'B'});
  const gate=h.hold(h.todo.TODO_KEY);const p=a.onToggle(event('A'));await h.H.tick();assert.equal(gate.pending.length,1);
  const readCount=h.calls.reads.length,events=h.w.pending.events.length;b.onComplete();await h.H.tick();assert.equal(h.calls.reads.length,readCount,'second page reached action but read waits for first write');assert.equal(h.w.pending.events.length,events,'no success event before commit');
  gate.release(!failFirst);await h.H.tick(2);assert.equal(gate.pending.length,1);gate.release();gate.stop();await p;await finished(h);
  const out=(await h.cold()).todo.tasks;assert.deepEqual(out.map(t=>[t.id,t.done]),[['A',!failFirst],['B',true]]);h.stop();
});
test('TC-review-004 pending repeated completion then undo targets actual generated child, preserves B',async()=>{
  const h=harness();await h.seed(fixture(),[task('A',{repeat:'weekly'}),task('B')]);const p=await h.page('pages/todo/index.js');
  const gate=h.hold(h.todo.TODO_KEY);const done=p.onToggle(event('A'));await h.H.tick();assert.equal(gate.pending.length,1);const n=h.calls.reads.length;
  assert.equal(p.data.undo.committing,true);
  const writes=h.calls.writes.length;
  await p.onUndo();await h.H.tick();assert.equal(h.calls.reads.length,n);assert.equal(h.calls.writes.length,writes);assert.equal(gate.pending.length,1);
  gate.release();await done;await h.H.tick();assert.equal(gate.pending.length,0);
  const committed=(await h.todo.loadState()).tasks;
  const children=committed.filter(x=>x.id!=='A'&&x.id!=='B');assert.equal(children.length,1);assert.equal(p.undoState.generatedId,children[0].id);assert.equal(committed.find(x=>x.id==='A').done,true);
  const undo=p.onUndo();await h.H.tick();gate.release();gate.stop();assert.equal(await undo,true);
  const out=(await h.cold()).todo.tasks;assert.deepEqual(out.map(x=>[x.id,x.done]),[['A',false],['B',false]]);h.stop();
});
test('TC-review-004 cancel-complete and clear-done serialize as actions against latest tasks',async()=>{
  const h=harness();await h.seed(fixture(),[task('A',{done:true,doneAt:Date.now()}),task('B',{done:true,doneAt:Date.now()}),task('C')]);
  const a=await h.page('pages/todo/index.js'),b=await h.page('pages/todo/index.js');const gate=h.hold(h.todo.TODO_KEY);
  const p=a.onUncomplete(event('A'));await h.H.tick();const n=h.calls.reads.length;b.onClearDone();await h.H.tick();assert.equal(h.calls.reads.length,n);assert.equal(h.w.pending.modals.length,1);
  gate.release();await h.H.tick(2);gate.release();gate.stop();await p;await finished(h);assert.deepEqual((await h.cold()).todo.tasks.map(x=>[x.id,x.done]),[['A',false],['C',false]]);h.stop();
});
for(const order of ['editThenClear','clearThenEdit'])test(`TC-review-004 ${order}: no stale edit resurrects cleared tasks`,async()=>{
  const h=harness();await h.seed(fixture(),[task('A'),task('B')]);const edit=await h.page('pages/todo/add.js',{id:'A'});edit.onTitleInput({detail:{value:'edited-A'}});
  if(order==='editThenClear'){
    const gate=h.hold(h.todo.TODO_KEY);edit.onSave();await h.H.tick();assert.equal(gate.pending.length,1);const c=h.todo.clear();await h.H.tick();assert(Object.hasOwn(h.w.store,h.todo.TODO_KEY));gate.release();gate.stop();assert.equal(await c,true);await finished(h);
  }else{
    const remove=h.w.removeStorage;let pending;h.w.removeStorage=o=>{if(o.key===h.todo.TODO_KEY){pending=o;return;}remove(o);};const c=h.todo.clear();await h.H.tick();assert(pending);edit.onSave();await h.H.tick();remove(pending);assert.equal(await c,true);await finished(h);
  }
  assert.equal((await h.cold()).todo.tasks.length,0);h.stop();
});
test('TC-review-004 todo new form positive control, write failure keeps input; legitimate retry writes once',async()=>{
  const h=harness();await h.seed(fixture(),[task('existing')]);const p=await h.page('pages/todo/add.js');p.onTitleInput({detail:{value:'new task'}});
  const write=h.w.setStorage;let n=0;h.w.setStorage=o=>o.key===h.todo.TODO_KEY&&!n++?o.fail({}):write(o);p.onSave();await finished(h);assert.equal(n,1);assert.equal(p.draft.title,'new task');assert.equal(h.w.store[h.todo.TODO_KEY].tasks.length,1);
  p.onSave();await finished(h);const out=(await h.cold()).todo.tasks;assert.equal(out.length,2);assert.equal(out.filter(x=>x.title==='new task').length,1);assert(out.some(x=>x.id==='existing'));h.stop();
});
for(const names of [['custom','custom'],['custom','other']])test(`TC-review-009 category/add actual competition ${names.join('/')}`,async()=>{
  const h=harness();await h.seed();const cat=await h.page('pages/category/index.js'),add=await h.page('pages/add/index.js');cat.onOpenNew();cat.onInput({detail:{value:names[0]}});add.onOpenNewCat();add.onNewCatInput({detail:{value:names[1]}});
  const gate=h.hold(h.storage.LS_KEY);const p=cat.onConfirm();await h.H.tick();assert.equal(gate.pending.length,1);const q=add.onCreateCat();await h.H.tick();assert.equal(add._creatingCategory,true);assert.equal(gate.pending.length,1);
  gate.release();await h.H.tick(2);if(names[0]!==names[1])gate.release();gate.stop();assert.equal(await p,true);assert.equal(await q,names[0]!==names[1]);
  const out=(await h.cold()).main.db.categories;assert.equal(out.filter(x=>x.name==='custom').length,1);assert.equal(out.filter(x=>x.name==='other').length,names[0]===names[1]?0:1);if(names[0]===names[1])assert.equal(add.data.newCatName,'custom');h.stop();
});
test('TC-review-009 same-page double confirm one write; failed create preserves input and allows retry',async()=>{
  const h=harness();await h.seed();const cat=await h.page('pages/category/index.js');cat.onOpenNew();cat.onInput({detail:{value:'retry'}});const gate=h.hold(h.storage.LS_KEY);
  const p=cat.onConfirm(),repeat=cat.onConfirm();assert.equal(repeat,undefined);await h.H.tick();gate.release(false);assert.equal(await p,false);assert.equal(cat.data.inputName,'retry');
  const q=cat.onConfirm();await h.H.tick();gate.release();gate.stop();assert.equal(await q,true);assert.equal((await h.cold()).main.db.categories.filter(x=>x.name==='retry').length,1);h.stop();
});
test('TC-review-009 two existing categories renamed to same name compete inside commit, loser unchanged',async()=>{
  const h=harness();await h.seed(fixture({categories:[{id:'a',name:'A',def:false},{id:'b',name:'B',def:false}]}));const a=await h.page('pages/category/index.js'),b=await h.page('pages/category/index.js');
  a.onStartRename(event('a'));a.onInput({detail:{value:'shared'}});b.onStartRename(event('b'));b.onInput({detail:{value:'shared'}});const gate=h.hold(h.storage.LS_KEY);const p=a.onConfirm();await h.H.tick();const q=b.onConfirm();await h.H.tick();assert.equal(b._submitting,true);assert.equal(gate.pending.length,1);
  gate.release();gate.stop();assert.equal(await p,true);assert.equal(await q,false);assert.equal(b.data.inputName,'shared');const out=(await h.cold()).main.db.categories;assert.deepEqual(out.map(x=>[x.id,x.name]),[['a','shared'],['b','B']]);h.stop();
});
const retryPages=['overview/index','home/index','detail/index','add/index','category/index','alert/index','settings/index','ledger/index','ledger/stats','weight/index','weight/list','weight/stats'];
for(const name of retryPages)test(`TC-review-010 ${name} error -> page retry performs new read, clears shared error, zero business writes`,async()=>{
  const h=harness();await h.seed();const read=h.w.getStorage;h.w.getStorage=o=>o.key===h.storage.LS_KEY?o.fail({}):read(o);await h.app.reloadData({readOnly:true});const p=await h.page('pages/'+name+'.js');
  assert.equal(h.app.globalData.loadError,true);assert.equal(p.data.loadError,true,'must reach page error branch');h.w.getStorage=read;const n=h.calls.reads.length,w=h.calls.writes.length,sy=h.calls.syncWrites.length;await p.onRetry();await h.H.tick();
  assert(h.calls.reads.length>n);assert.equal(h.app.globalData.loadError,false);assert.equal(p.data.loadError,false);assert.equal(h.calls.writes.length,w);assert.equal(h.calls.syncWrites.length,sy);h.stop();
});
test('TC-review-001/010 alerts and track cannot mutate/report an old view while load qualification is unknown; positive controls survive',async()=>{
  const h=harness();const today=new Date().toLocaleDateString('en-CA');await h.seed(fixture({items:[{id:'alert-old',name:'x',cat:'c_food',directExpiry:today,prod:'',shelfVal:'',shelfUnit:'d',openDate:'',openVal:'',openUnit:'m',alerted:'',createdAt:1}]}));
  const alerts=require('../utils/alerts.js'),track=require('../utils/track.js');const read=h.w.getStorage;h.w.getStorage=o=>o.key===h.storage.LS_KEY?o.fail({}):read(o);await h.app.reloadData({readOnly:true});const before=clone(h.core.getDB()),writes=h.calls.writes.length,events=h.w.pending.events.length;
  assert.deepEqual(alerts.scanAll(),{alerts:[],finals:[]});assert.equal(track.track('home_view',{}),false);assert.deepEqual(h.core.getDB(),before);assert.equal(h.calls.writes.length,writes);assert.equal(h.w.pending.events.length,events);
  h.w.getStorage=read;await h.app.reloadData({readOnly:true});assert.equal(track.track('home_view',{}),true);assert.equal(alerts.scanAlerts().length,1);await h.H.tick(3);assert(h.calls.writes.length>writes);assert.equal((await h.cold()).main.db.items[0].alerted.length>0,true);
});

for (const action of ['undo','uncomplete']) test(`TC-review-004 F03-AC12 ${action} write failure preserves task/child/count and permits retry`,async()=>{
  const h=harness();
  try {
    await h.seed(fixture(),[task('A',{repeat:'weekly'}),task('B')]);
    const p=await h.page('pages/todo/index.js');await p.onToggle(event('A'));
    const before=clone((await h.todo.loadState()).tasks),doneBefore=p.data.doneCount,eventsBefore=h.w.pending.events.length;
    assert.equal(before.length,3,'positive control generated one repeat child');
    const write=h.w.setStorage;let failures=0;
    h.w.setStorage=o=>{if(o.key===h.todo.TODO_KEY&&!failures++){o.fail({errMsg:'synthetic quota'});return;}write(o);};
    const run=()=>action==='undo'?p.onUndo():p.onUncomplete(event('A'));
    assert.equal(await run(),false);assert.equal(failures,1,'must reach actual failing storage callback');
    assert.deepEqual((await h.todo.loadState()).tasks,before);assert.deepEqual(p.tasks,before);assert.equal(p.data.doneCount,doneBefore);
    assert.equal(h.w.pending.events.length,eventsBefore,'failed action must not report success');
    assert(h.w.pending.toasts.includes('保存失败，请重试'));
    h.w.setStorage=write;
    if(action==='undo')assert(p.undoState&&p.data.undo,'F03-AC12: failed undo must retain a usable retry for the same task and generated child');
    assert.equal(await run(),true);const out=(await h.cold()).todo.tasks;
    assert.equal(out.find(x=>x.id==='A').done,false);assert.equal(out.find(x=>x.id==='B').done,false);
    assert.equal(out.length,action==='undo'?2:3);
  } finally {h.stop();}
});
