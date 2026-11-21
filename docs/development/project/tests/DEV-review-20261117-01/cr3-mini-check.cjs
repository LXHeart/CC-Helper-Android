// Author checks on the repaired source. All IO goes to the in-memory wx fixture.
'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const path = require('node:path');
const base = path.resolve(__dirname, '../../../../../miniprogram/tests');
const { make, task } = require(path.join(base, '_review-a2-fixture.cjs'));
const { fixture } = require(path.join(base, '_review-a1-fixture.cjs'));
const event = id => ({ currentTarget: { dataset: { id } } });
const tab = key => ({ currentTarget: { dataset: { key } } });
function confirm(h,p,yes){
  let dialog;
  h.w.showModal = modal => { dialog = modal; };
  p.onClear(); assert(dialog); dialog.success({confirm:yes});
}
for (const restricted of [false,true]) for (const fault of ['none','io','mismatch']) {
  test(`AD001 ${restricted?'restricted':'healthy'}; last read ${fault}`, async t=>{
    const h=make();t.after(()=>h.stop());await h.seedAll();
    const [key,prefs]=h.keys;
    if(restricted){const d=JSON.parse(h.w.store[key]);d.ledgerEntries={count:1};h.w.store[key]=JSON.stringify(d);}
    const loaded=await h.storage.load();assert.equal(loaded.writable,!restricted);
    const p=await h.page('pages/settings/index.js');global.getCurrentPages=()=>[p];
    p.onAiKeyInput({detail:{value:'synthetic unsaved draft'}});
    const before=h.raw();let restored=false;
    h.hook(e=>{
      if(e.type==='remove'&&e.key===prefs){e.o.fail({});return true;}
      if(e.type==='remove'&&e.key===h.journal){e.normal();restored=true;return true;}
      if(restored&&e.type==='get'&&e.key===key&&fault!=='none'){
        if(fault==='io')e.o.fail({});else e.o.success({data:' '+before[key]});return true;
      }return false;
    });
    let result=await h.storage.clearAll();
    if(fault!=='none'){
      assert.equal(result.status,'recoveryRequired');await h.assertBlocked();
      assert.equal((await h.storage.recoverPendingClear()).status,'recoveryRequired');await h.assertBlocked();
      h.hook();result=await h.storage.recoverPendingClear();
    }
    assert.equal(result.status,'failed');assert.deepEqual(h.raw(),before);h.hook();
    const state=await h.app.globalData.ready;assert.equal(state.writable,!restricted);
    assert.deepEqual(state.moduleErrors,restricted?{ledgerEntries:'invalidCollection'}:{});
    assert.equal(h.storage.getMaintenanceState().blocked,false);assert.equal(h.storage.getEverAdded(),7);
    assert.equal(p.aiKeyDraft,'synthetic unsaved draft');
    assert.equal(await h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB(),true);}),!restricted);
    if(restricted)assert.equal(h.w.store[key],before[key]);
    assert.equal((await h.todo.mutate(a=>a.concat(task('new')))).ok,true);
    const cold=await h.cold();assert(cold.todo.tasks.some(t=>t.id==='new'));assert.equal(cold.main.writable,!restricted);
    if(!restricted)assert.equal(cold.main.db.dnd,true);
    confirm(h,p,true);await h.H.tick(3);assert(p.data.clearDone);
  });
}
for(const action of ['toggle','undo','uncomplete'])test('AD005 '+action+' held/fail/retry/commit',async t=>{
  const h=make();t.after(()=>h.stop());await h.seed(fixture(),[task('A',{repeat:'weekly'}),task('B')]);
  const p=await h.page('pages/todo/index.js');const key=h.todo.TODO_KEY;
  if(action!=='toggle')assert.equal(await p.onToggle(event('A')),true);
  const before=structuredClone(h.w.store[key].tasks);const baselineDone=action==='toggle'?0:1;
  const run=()=>action==='toggle'?p.onToggle(event('A')):action==='undo'?p.onUndo():p.onUncomplete(event('A'));
  const ids=[...before.map(t=>t.id)].sort();const gate=h.hold(key);
  for(const success of [false,true]){
    const pending=run();await h.H.tick();assert.equal(gate.pending.length,1);assert.equal(run(),undefined);
    assert.equal(p.data.doneCount,baselineDone);assert.deepEqual(p.tasks.map(t=>t.id).sort(),ids);
    const seen=[];for(const k of ['today','later','done']){p.onTab(tab(k));const rows=p.data.sections.flatMap(s=>s.items);seen.push(...rows.map(t=>t.id));
      if(k==='done')assert.deepEqual(rows.map(t=>t.id),baselineDone?['A']:[]);
    }
    assert.deepEqual(seen.sort(),ids);assert.deepEqual(h.w.store[key].tasks,before);
    gate.release(success);assert.equal(await pending,success);
    if(!success){assert.deepEqual(h.w.store[key].tasks,before);assert.equal(p.data.doneCount,baselineDone);}
  }gate.stop();const committed=h.w.store[key].tasks;
  assert.deepEqual(p.tasks.map(t=>[t.id,t.done]),committed.map(t=>[t.id,t.done]));assert.equal(p.data.doneCount,1-baselineDone);
  assert.equal(committed.length,action==='undo'?2:3);if(action!=='toggle')assert.equal(p.data.tab,'today');
});
for(const mode of ['queued-off','queued-count','zero','missing','bad-flag','unreadable','snapshot-io','missing-count','cancel','failed','unknown-recovered'])test('AD010 '+mode,async t=>{
  const h=make();t.after(()=>h.stop());const d=fixture();if(mode==='missing')delete d.analytics;
  if(mode==='bad-flag')d.analytics='true';await h.seed(d);const p=await h.page('pages/settings/index.js');
  const reports=[];h.w.reportEvent=(name,params)=>{if(name==='data_clear')reports.push(params.count);};
  const [key]=h.keys;let work=null,gate=null;let verifiedDrain=false,journalGone=false;
  if(mode.startsWith('queued')){
    gate=h.hold(key);work=h.storage.commit(()=>{h.core.getDB().items.push({id:'i1',name:'sample'});return h.storage.save(h.core.getDB(),true);});
    await h.H.tick();assert.equal(gate.pending.length,1);
    if(mode==='queued-off')p.onToggleAnalytics({detail:{value:false}});
    else h.storage.commit(()=>{h.core.getDB().items.push({id:'i2',name:'sample'});return h.storage.save(h.core.getDB(),true);});
  }
  h.hook(e=>{
    if(e.type==='set'&&e.key===h.journal&&gate){const old=JSON.parse(h.w.store[key]);assert.equal(old.analytics,mode!=='queued-off');assert.equal(old.items.length,mode==='queued-off'?1:2);verifiedDrain=true;}
    if(mode==='snapshot-io'&&e.type==='get'&&e.key===key){e.o.fail({});return true;}
    if(mode==='failed'&&e.type==='remove'&&e.key===key){e.o.fail({});return true;}
    if(mode==='unknown-recovered'&&e.type==='remove'&&e.key===h.journal){journalGone=true;delete h.w.store[h.journal];e.o.fail({});return true;}
    if(mode==='unknown-recovered'&&journalGone&&e.type==='info'){e.o.fail({});return true;}
    return false;
  });
  if(mode==='unreadable')h.w.store[key]='{';
  if(mode==='missing-count')h.w.store[key]=JSON.stringify({analytics:true});
  confirm(h,p,mode!=='cancel');
  if(gate){assert(h.storage.getMaintenanceState().blocked);gate.release();await work;await h.H.tick();gate.release();gate.stop();}
  await h.H.tick(3);if(gate)assert(verifiedDrain);
  if(mode==='unknown-recovered'){assert.equal(h.storage.getMaintenanceState().status,'outcomeUnknown');h.hook();await p.onRecoverClear();assert(p.data.clearDone);}
  else assert.equal(!!p.data.clearDone,!['cancel','failed','snapshot-io'].includes(mode));
  assert.deepEqual(reports,mode==='zero'?[0]:mode==='queued-count'?[2]:[]);
  console.log(`local counter ${mode} = ${JSON.stringify(reports)}`);
});
