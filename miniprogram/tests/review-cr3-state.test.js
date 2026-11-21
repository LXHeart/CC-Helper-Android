'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {make,task} = require('./_review-a2-fixture.cjs');
const {fixture} = require('./_review-a1-fixture.cjs');
function clear(h,p){
  let modal;
  h.w.showModal = o => { modal=o; };
  p.onClear(); assert.ok(modal); modal.success({confirm:true});
}

for (const fault of ['none','read error','unequal raw']) {
  test(`CR3 AD001 rollback preserves restricted permissions (${fault})`, async t => {
    const h=make(); t.after(()=>h.stop()); await h.seedAll();
    const [main,prefs]=h.keys, db=JSON.parse(h.w.store[main]);
    db.ledgerEntries={bad:'synthetic'}; h.w.store[main]=JSON.stringify(db);
    assert.equal((await h.storage.load()).writable,false);
    const p=await h.page('pages/settings/index.js'), before=h.raw();
    p.onAiKeyInput({detail:{value:'unsaved'}}); global.getCurrentPages=()=>[p];
    let restored=false, hits=0;
    h.hook(e=>{
      if(e.type==='remove' && e.key===prefs){ e.o.fail({}); return true; }
      if(e.type==='remove' && e.key===h.journal) restored=true;
      if(restored && fault!=='none' && e.type==='get' && e.key===main){
        hits++; if(fault==='read error') e.o.fail({}); else e.o.success({data:before[main]+' '});
        return true;
      }
      return false;
    });
    let result=await h.storage.clearAll(); assert.equal(restored,true);
    if(fault!=='none'){
      assert.equal(result.status,'recoveryRequired'); await h.assertBlocked();
      assert.equal((await h.storage.recoverPendingClear()).status,'recoveryRequired');
      assert.ok(hits>=2); await h.assertBlocked(); h.hook(); result=await h.storage.recoverPendingClear();
    }
    h.hook(); assert.equal(result.status,'failed'); assert.deepEqual(h.raw(),before);
    assert.equal(h.storage.getMaintenanceState().blocked,false);
    assert.deepEqual((await h.app.globalData.ready).moduleErrors,{ledgerEntries:'invalidCollection'});
    assert.equal(h.storage.getEverAdded(),7); assert.equal(p.aiKeyDraft,'unsaved');
    assert.equal(await h.storage.commit(()=>h.storage.save(h.core.getDB(),true)),false);
    assert.equal(h.w.store[main],before[main]);
    assert.equal((await h.todo.mutate(rows=>rows.concat(task('after-restore')))).ok,true);
    const cold=await h.cold(); assert.equal(cold.main.writable,false);
    assert.deepEqual(cold.todo.tasks.map(r=>r.id),['todo-1','after-restore']);
    clear(h,p); await h.H.tick(3); assert.ok(p.data.clearDone); assert.equal(Object.hasOwn(h.w.store,main),false);
  });
}

for(const op of ['complete','undo','uncomplete']){
  test(`CR3 AD005 ${op} keeps committed groups, count and repeat child until write succeeds`,async t=>{
    const h=make(); t.after(()=>h.stop()); await h.seed(fixture(),[task('repeat',{repeat:'weekly'}),task('sibling')]);
    const p=await h.page('pages/todo/index.js'), event={currentTarget:{dataset:{id:'repeat'}}};
    if(op!=='complete') assert.equal(await p.onToggle(event),true);
    const key=h.todo.TODO_KEY, before=structuredClone(h.w.store[key]);
    const ids=rows=>rows.map(r=>r.id).sort();
    function checkTabs(expected,saving){
      const seen=[];
      for(const key of ['today','later','done']){
        p.onTab({currentTarget:{dataset:{key}}});
        const rows=p.data.sections.flatMap(s=>s.items); seen.push(...rows);
        if(key==='done') assert.deepEqual(ids(rows),ids(expected.filter(r=>r.done)));
      }
      assert.deepEqual(ids(seen),ids(expected)); assert.equal(p.data.doneCount,expected.filter(r=>r.done).length);
      assert.deepEqual(ids(seen.filter(r=>r.saving)),saving?['repeat']:[]);
    }
    const act=()=>op==='complete'?p.onToggle(event):op==='undo'?p.onUndo():p.onUncomplete(event);
    const gate=h.hold(key);
    for(const success of [false,true]){
      const pending=act(); await h.H.tick(); assert.equal(gate.pending.length,1); assert.equal(act(),undefined);
      checkTabs(before.tasks,true); assert.deepEqual(h.w.store[key],before);
      gate.release(success); assert.equal(await pending,success);
      if(!success){ checkTabs(before.tasks,false); assert.deepEqual(h.w.store[key],before); }
    }
    gate.stop(); const committed=h.w.store[key].tasks;
    assert.equal(committed.find(r=>r.id==='repeat').done,op==='complete');
    assert.equal(committed.length,op==='undo'?2:3);
    if(op==='uncomplete') assert.deepEqual(ids(committed),ids(before.tasks));
    checkTabs(committed,false); assert.deepEqual((await h.cold()).todo.tasks,committed);
  });
}

for(const mode of ['disable','add items','zero','unknown']){
  test(`CR3 AD010 counts from durable consent after draining accepted writes (${mode})`,async t=>{
    const h=make(); t.after(()=>h.stop()); await h.seed(fixture());
    const p=await h.page('pages/settings/index.js'), main=h.keys[0], snapshots=[], counts=[], payloads=[];
    h.w.reportEvent=(name,params)=>{if(name==='data_clear'){counts.push(params.count);payloads.push({...params});}};
    if(mode==='unknown') h.w.store[main]=JSON.stringify(fixture({analytics:null}));
    h.hook(e=>{
      if(e.type==='set'&&e.key===h.journal){const saved=JSON.parse(h.w.store[main]); snapshots.push([saved.analytics,saved.items.length]);}
      return false;
    });
    const queued=mode==='disable'||mode==='add items';
    const append=id=>h.storage.commit(()=>{h.core.getDB().items.push({id,name:'QA'});return h.storage.save(h.core.getDB(),true);});
    const gate=queued?h.hold(main):null;
    if(queued){append('first'); await h.H.tick(); assert.equal(gate.pending.length,1);
      if(mode==='disable') p.onToggleAnalytics({detail:{value:false}}); else append('second');}
    clear(h,p);
    if(queued){assert.equal(h.storage.getMaintenanceState().blocked,true); assert.deepEqual(snapshots,[]);
      gate.release(); await h.H.tick(); assert.deepEqual(snapshots,[]); gate.release(); gate.stop();}
    await h.H.tick(3); assert.ok(p.data.clearDone);
    assert.deepEqual(snapshots, [mode==='disable'?[false,1]:mode==='add items'?[true,2]:mode==='zero'?[true,0]:[null,0]]);
    assert.deepEqual(counts,mode==='add items'?[2]:mode==='zero'?[0]:[]);
    assert.deepEqual(payloads.map(p=>p.item_count),mode==='add items'||mode==='zero'?[0]:[],'AD020 current post-clear item_count differs from pre-clear business count');
    await p.onRecoverClear(); assert.deepEqual(counts,mode==='add items'?[2]:mode==='zero'?[0]:[]);
  });
}
