'use strict';
// F03-AC02/03/06/11/12 and IF05: assertions are against persisted task identity,
// visible retry lifetime, successful second operation, and safe diagnostics.
const test=require('node:test'),assert=require('node:assert/strict');
const {harness,fixture,task,clone}=require('./_review-a1-fixture.cjs');
const event=id=>({currentTarget:{dataset:{id}}});

// External timer scheduler only. Advancing time does not call business methods.
function clock(){
  const realSet=global.setTimeout,realClear=global.clearTimeout;let now=0,id=0;const jobs=[];
  global.setTimeout=(fn,delay)=>{const job={id:++id,fn,at:now+delay,canceled:false};jobs.push(job);return job;};
  global.clearTimeout=job=>{if(job)job.canceled=true;};
  return {jobs,advance(ms){now+=ms;for(;;){const next=jobs.filter(j=>!j.canceled&&j.at<=now).sort((a,b)=>a.at-b.at)[0];if(!next)break;next.canceled=true;next.fn();}},restore(){global.setTimeout=realSet;global.clearTimeout=realClear;}};
}
async function start(){
  const h=harness();await h.seed(fixture(),[task('A',{repeat:'weekly'}),task('B',{repeat:'weekly'})]);
  const p=await h.page('pages/todo/index.js'),time=clock();await p.onToggle(event('A'));
  const original=clone((await h.todo.loadState()).tasks);assert.equal(original.length,3);
  return {h,p,time,original,finish(){h.stop();time.restore();}};
}

test('TC-review-004-A102-01 slow failed undo preserves same child and 5-second retry, double click sends one operation',async()=>{
  const f=await start(),{h,p,time,original}=f;
  try {
    const old=p.undoTimer,st=p.undoState,child=st.generatedId,gate=h.hold(h.todo.TODO_KEY),events=h.w.pending.events.length;
    const pending=p.onUndo();await h.H.tick();assert.equal(gate.pending.length,1);const n=h.calls.reads.length;
    assert.equal(p.onUndo(),undefined);await h.H.tick();assert.equal(h.calls.reads.length,n);assert.equal(gate.pending.length,1);
    time.advance(7000);old.fn(); // already queued old callback must not remove pending object
    assert.equal(p.undoState,st);assert(p.data.undo);assert.equal(h.w.pending.events.length,events);
    gate.release(false);gate.stop();assert.equal(await pending,false);
    assert.deepEqual((await h.todo.loadState()).tasks,original);assert.equal(p.undoState,st);assert.equal(st.generatedId,child);assert.equal(st.pending,false);
    time.advance(4999);assert(p.data.undo,'fresh retry window remains through 4999ms');
    assert.equal(await p.onUndo(),true);assert.equal(p.data.undo,null);assert.equal(p.undoState,null);
    const out=(await h.cold()).todo.tasks;assert.deepEqual(out.map(x=>[x.id,x.done]),[['A',false],['B',false]]);
    assert.equal(h.w.pending.events.length,events+1,'only successful retry emits undo');
  } finally {f.finish();}
});

test('TC-review-004-A102-02 failed undo retry expires at five seconds without another write',async()=>{
  const f=await start(),{h,p,time,original}=f;
  try {
    const gate=h.hold(h.todo.TODO_KEY),pending=p.onUndo();await h.H.tick();time.advance(6200);gate.release(false);gate.stop();assert.equal(await pending,false);
    const writes=h.calls.writes.length;time.advance(4999);assert(p.data.undo);time.advance(1);
    assert.equal(p.data.undo,null);assert.equal(p.undoState,null);assert.equal(p.onUndo(),undefined);
    assert.equal(h.calls.writes.length,writes);assert.deepEqual((await h.cold()).todo.tasks,original);
  } finally {f.finish();}
});

for(const oldSuccess of [false,true])test(`TC-review-004-A102-03 older undo success=${oldSuccess} cannot replace or clear newer B undo`,async()=>{
  const f=await start(),{h,p,time}=f;
  try {
    const oldTimer=p.undoTimer,gate=h.hold(h.todo.TODO_KEY),a=p.onUndo();await h.H.tick();assert.equal(gate.pending.length,1);
    const b=p.onToggle(event('B')),current=p.undoState;assert.equal(current.taskId,'B');await h.H.tick();assert.equal(gate.pending.length,1);
    oldTimer.fn();assert.equal(p.undoState,current);assert(p.data.undo);
    gate.release(oldSuccess);await h.H.tick(2);assert.equal(gate.pending.length,1);gate.release();gate.stop();
    assert.equal(await a,oldSuccess);assert.equal(await b,true);assert.equal(p.undoState,current);assert(p.data.undo);
    oldTimer.fn();assert.equal(p.undoState,current);assert.equal(await p.onUndo(),true);
    const out=(await h.cold()).todo.tasks;assert.equal(out.find(x=>x.id==='B').done,false);assert.equal(out.find(x=>x.id==='A').done,!oldSuccess);
    assert.equal(out.length,oldSuccess?2:3,'B undo removes only B generated child');
  } finally {f.finish();}
});

for(const end of ['onUnload','invalidateSessionState'])for(const success of [false,true])test(`TC-review-004-A102-04 ${end} prevents late undo success=${success} from restoring page or timer`,async()=>{
  const f=await start(),{h,p,time,original}=f;
  try {
    const gate=h.hold(h.todo.TODO_KEY),pending=p.onUndo();await h.H.tick();assert.equal(gate.pending.length,1);
    p[end]();let renders=0;const set=p.setData;p.setData=function(v){renders++;set.call(this,v);};const timers=time.jobs.length;
    gate.release(success);gate.stop();assert.equal(await pending,success);await h.H.tick();
    assert.equal(p.undoState,null);assert.equal(renders,0,'late callback must not render an unloaded/invalidated page');assert.equal(time.jobs.length,timers,'no retry timer resurrected');
    time.advance(10000);assert.equal(renders,0);const out=(await h.cold()).todo.tasks;
    if(success)assert.deepEqual(out.map(x=>[x.id,x.done]),[['A',false],['B',false]]);else assert.deepEqual(out,original);
  } finally {f.finish();}
});

test('TC-review-004-A102-05 clear-done behind failed undo removes target and invalidates old retry',async()=>{
  const f=await start(),{h,p}=f;
  try {
    await h.todo.mutate(tasks=>tasks.map(x=>x.id==='B'?{...x,done:true,doneAt:Date.now()}:x));
    p.tasks=(await h.todo.loadState()).tasks;p.render();const gate=h.hold(h.todo.TODO_KEY),undo=p.onUndo();await h.H.tick();
    p.onClearDone();await h.H.tick();assert.equal(h.w.pending.modals.length,1);assert.equal(gate.pending.length,1);
    gate.release(false);await h.H.tick(2);assert.equal(gate.pending.length,1);gate.release();gate.stop();assert.equal(await undo,false);await h.todo.loadState();await h.H.tick(2);
    assert.equal(p.undoState,null);assert.equal(p.data.undo,null);const before=clone((await h.cold()).todo.tasks);assert(!before.some(x=>x.id==='A'||x.id==='B'));
    assert.equal(p.onUndo(),undefined);assert.deepEqual((await h.todo.loadState()).tasks,before);
  } finally {f.finish();}
});

for(const kind of ['main','prefs','corrupted','aikey'])test(`TC-review-A1-LOG-A102-01 ${kind} failure emits safe code/key only and never raw values/error body`,async()=>{
  const h=harness(),warn=console.warn,logs=[];console.warn=(...a)=>logs.push(a);
  try {
    await h.seed(fixture({items:[{id:'kept',name:'SYNTHETIC_PRIVATE_VALUE'}]}));
    const key={main:h.storage.LS_KEY,prefs:h.storage.PREFS_KEY,corrupted:h.storage.CORRUPTED_KEY,aikey:require('../utils/ai.js').KEY_STORAGE}[kind];
    if(kind!=='main')h.w.store[key]='SYNTHETIC_PRIVATE_VALUE';const before=clone(h.w.store[key]),remove=h.w.removeStorage;
    h.w.removeStorage=o=>o.key===key?o.fail({errMsg:'SYNTHETIC_PRIVATE_ERROR_BODY',message:'SYNTHETIC_PRIVATE_MESSAGE'}):remove(o);
    const r=await h.storage.clearAll();assert.equal(r.ok,false);assert(r.failures.includes(key));assert.deepEqual(h.w.store[key],before);
    assert(logs.some(a=>a.length===2&&a[0]==='storageRemoveFailed'&&a[1]===key));
    assert(!JSON.stringify(logs).includes('SYNTHETIC_PRIVATE'),'neither storage raw nor upstream error enters diagnostics');
  } finally {console.warn=warn;h.stop();}
});

test('TC-review-A1-LOG-A102-02 confirmed missing deletion stays idempotent without failure warnings',async()=>{
  const h=harness(),warn=console.warn,logs=[];console.warn=(...a)=>logs.push(a);
  try {
    await h.seed();const remove=h.w.removeStorage;
    h.w.removeStorage=o=>Object.hasOwn(h.w.store,o.key)?remove(o):o.fail({errMsg:'SYNTHETIC_PRIVATE_ABSENT'});
    const r=await h.storage.clearAll();assert.equal(r.ok,true);assert.deepEqual(r.failures,[]);assert.deepEqual(logs,[]);
  } finally {console.warn=warn;h.stop();}
});
