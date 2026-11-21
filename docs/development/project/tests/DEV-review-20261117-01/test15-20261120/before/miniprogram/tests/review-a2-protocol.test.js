'use strict';
// TC-review-DQ-001: expiry F05 AC11/12, F07 AC13/14; IF03 v2, D-221.
const test=require('node:test'),assert=require('node:assert/strict');
const {make,own,copy,slots,task}=require('./_review-a2-fixture.cjs');
const writes=h=>h.events.filter(e=>['set','remove','setSync','removeSync'].includes(e.type));

test('DQ success: complete immutable journal precedes deletion; six absences before invalidation and opening gate',async()=>{
  const h=make(),before=await h.seedAll();let observedJournal,invalidated=0;
  global.getCurrentPages=()=>[{route:'pages/ledger/add',invalidateSessionState(){invalidated++;assert.equal(h.storage.getMaintenanceState().blocked,true);for(const k of [...h.keys,h.journal])assert.equal(own(h.w.store,k),false);}}];
  h.hook(e=>{if(e.type==='set'&&e.key===h.journal){observedJournal=JSON.parse(e.data);assert.deepEqual(observedJournal.entries,h.keys.map((k,i)=>({slot:slots[i],present:true,value:before[k]})));}if(e.type==='remove'&&e.key!==h.journal){assert(observedJournal);assert.deepEqual(JSON.parse(h.w.store[h.journal]),observedJournal);}return false;});
  const result=await h.storage.clearAll();assert.equal(result.status,'cleared');assert.equal(result.ok,true);assert.equal(invalidated,1);assert.equal(h.storage.getMaintenanceState().blocked,false);
  assert.deepEqual(writes(h).map(e=>[e.type,e.key]),[['set',h.journal],...h.keys.map(k=>['remove',k]),['remove',h.journal]]);
  assert.equal(h.core.getDB().items.length,0);assert.equal(h.storage.getEverAdded(),0);assert.equal(h.storage.getFavHintOff(),false);assert.equal((await h.app.globalData.ready).state,'empty');
  assert.equal((await h.storage.exportBackup()).ok,true);assert.equal((await h.todo.loadState()).state,'empty');
});
for(let i=0;i<5;i++)test(`DQ snapshot read fault ${slots[i]}: zero deletion and no journal`,async()=>{
  const h=make(),before=await h.seedAll();let hit=0;
  h.hook(e=>e.type==='get'&&e.key===h.keys[i]?(hit++,e.o.fail({}),true):false);
  assert.equal((await h.storage.clearAll()).status,'failed');assert(hit);assert.deepEqual(h.raw(),before);assert.deepEqual(writes(h),[]);assert.equal(h.storage.getMaintenanceState().blocked,false);
});
for(const mode of ['perKeyQuota','totalQuota','throw','reportedFailAfterWrite','verifyUnknown','verifyMismatch'])test(`DQ journal prepare ${mode}: zero original deletion; no unsupported success`,async()=>{
  const h=make(),before=await h.seedAll();let writesSeen=0,readFault=false,hit=0;
  const perKeyMax=Math.max(...Object.values(before).map(x=>Buffer.byteLength(JSON.stringify(x))))+20;
  const totalMax=Object.values(before).reduce((n,x)=>n+Buffer.byteLength(JSON.stringify(x)),0)+100;
  h.hook(e=>{
    if(e.type==='set'&&e.key===h.journal){writesSeen++;if(mode==='perKeyQuota'||mode==='totalQuota'){const bytes=Buffer.byteLength(JSON.stringify(e.data));assert(mode==='perKeyQuota'?bytes>perKeyMax:bytes+totalMax-100>totalMax);hit++;e.o.fail({errMsg:'synthetic quota'});return true;}if(mode==='throw'){hit++;throw Error('synthetic IO');}if(mode==='reportedFailAfterWrite'){hit++;h.w.store[e.key]=copy(e.data);e.o.fail({});return true;}}
    if(writesSeen&&e.type==='get'&&e.key===h.journal&&mode==='verifyUnknown'){hit++;readFault=true;e.o.fail({});return true;}
    if(readFault&&e.type==='info'){e.o.fail({});return true;}
    if(writesSeen&&e.type==='get'&&e.key===h.journal&&mode==='verifyMismatch'){hit++;e.o.success({data:'synthetic mismatch'});return true;}return false;
  });
  const r=await h.storage.clearAll();assert(hit);assert.equal(r.ok,false);assert.equal(h.events.some(e=>e.type==='remove'&&h.keys.includes(e.key)),false);
  h.keys.forEach(k=>assert.deepEqual(h.w.store[k],before[k]));
  if(mode==='verifyUnknown'||mode==='verifyMismatch'){assert.equal(r.status,'recoveryRequired');assert(own(h.w.store,h.journal));await h.assertBlocked();h.hook();assert.equal((await h.storage.recoverPendingClear()).status,'failed');}
  else assert.equal(r.status,'failed');
  assert.deepEqual(h.raw(),before);assert.equal(h.storage.getMaintenanceState().blocked,false);await h.secondWrite();
});
for(const value of [undefined,NaN,Infinity,-0,1n,new Date('2026-01-01'),{bad:undefined}])test(`DQ non-JSON-preservable raw ${String(value)} (${typeof value}) fails before writes`,async()=>{
  const h=make();await h.seedAll();h.w.store[h.keys[4]]=value;const before=h.raw();const r=await h.storage.clearAll();assert.equal(r.reason,'snapshotUnsupported');assert.deepEqual(h.raw(),before);assert.deepEqual(writes(h),[]);
});
for(let i=0;i<5;i++)test(`DQ original delete failure ${slots[i]} restores all exact raw values and next legitimate writes survive cold read`,async()=>{
  const h=make(),before=await h.seedAll();let hit=0,invalidated=0;
  global.getCurrentPages=()=>[{route:'pages/ledger/add',invalidateSessionState(){invalidated++;}}];
  h.hook(e=>e.type==='remove'&&e.key===h.keys[i]?(hit++,e.o.fail({}),true):false);
  const r=await h.storage.clearAll();assert.equal(hit,1);assert.equal(r.status,'failed');assert.deepEqual(r.failures,[h.keys[i]]);assert.deepEqual(h.raw(),before);assert.equal(invalidated,0);assert.equal(h.storage.getEverAdded(),7);assert.equal(h.storage.getFavHintOff(),true);
  assert.deepEqual(h.events.filter(e=>e.type==='remove'&&h.keys.includes(e.key)).map(e=>e.key),h.keys.slice(0,i+1));
  h.hook();await h.secondWrite();
});
for(let i=0;i<5;i++)for(const failure of ['restoreWrite','restoreVerify'])test(`DQ ${failure} ${slots[i]} keeps complete journal and gate until explicit recovery`,async()=>{
  const h=make(),before=await h.seedAll();let journalRemove=0,restorePhase=false,hit=0;
  h.hook(e=>{
    if(e.type==='remove'&&e.key===h.journal&&!journalRemove++){restorePhase=true;e.o.fail({});return true;}
    if(restorePhase&&e.key===h.keys[i]){
      if(failure==='restoreWrite'&&e.type==='set'){hit++;e.o.fail({});return true;}
      if(failure==='restoreVerify'&&e.type==='get'&&own(h.w.store,e.key)){hit++;e.o.success({data:'synthetic read mismatch'});return true;}
    }return false;
  });
  const r=await h.storage.clearAll();assert(hit>0);assert.equal(r.status,'recoveryRequired');const journal=h.w.store[h.journal];assert.deepEqual(JSON.parse(journal).entries,h.keys.map((k,n)=>({slot:slots[n],present:true,value:before[k]})));
  assert.equal(h.core.getDB().ledgerEntries[0].amountFen,12345);assert.equal(h.storage.getEverAdded(),7);await h.assertBlocked();assert.equal(h.w.store[h.journal],journal);
  h.hook();assert.equal((await h.storage.recoverPendingClear()).status,'failed');assert.deepEqual(h.raw(),before);await h.secondWrite();
});
test('DQ rollback journal cleanup failure retains old data and blocks new writes; later recovery does not clear data',async()=>{
  const h=make(),before=await h.seedAll();let hit=0;
  h.hook(e=>e.type==='remove'&&(e.key===h.keys[2]||e.key===h.journal)?(hit++,e.o.fail({}),true):false);
  const r=await h.storage.clearAll();assert.equal(hit,2);assert.equal(r.reason,'journalCleanupFailed');h.keys.forEach(k=>assert.deepEqual(h.w.store[k],before[k]));await h.assertBlocked();h.hook();assert.equal((await h.storage.recoverPendingClear()).status,'failed');assert.deepEqual(h.raw(),before);await h.secondWrite();
});
for(const landed of [false,true])test(`DQ final delete unknown landed=${landed}: keep view and gate; retry resolves by actual existence`,async()=>{
  const h=make(),before=await h.seedAll();let fault=false,invalidated=0;
  global.getCurrentPages=()=>[{route:'pages/ledger/add',invalidateSessionState(){invalidated++;}}];
  h.hook(e=>{if(e.type==='remove'&&e.key===h.journal){fault=true;if(landed)delete h.w.store[e.key];e.o.fail({});return true;}if(fault&&e.type==='get'&&e.key===h.journal){e.o.fail({});return true;}if(fault&&e.type==='info'){e.o.fail({});return true;}return false;});
  const r=await h.storage.clearAll();assert.equal(r.status,'outcomeUnknown');assert.equal(r.ok,false);assert.equal(invalidated,0);assert.equal(h.core.getDB().items[0].id,'expiry-1');await h.assertBlocked();
  h.hook();const recovered=await h.storage.recoverPendingClear();assert.equal(recovered.status,landed?'cleared':'failed');assert.equal(invalidated,landed?1:0);assert.equal(h.storage.getMaintenanceState().blocked,false);assert.deepEqual(h.raw(),landed?{}:before);
});
for(let cut=0;cut<=5;cut++)test(`DQ cold runtime after journal plus ${cut} original deletes restores before normal load/seed`,async()=>{
  const h=make(),before=await h.seedAll();let snapshot;let removed=0;
  h.hook(e=>{if((cut===0&&e.type==='set'&&e.key===h.journal)||(e.type==='remove'&&h.keys.includes(e.key)&&++removed===cut)){e.normal();snapshot=h.raw();return true;}return false;});
  assert.equal((await h.storage.clearAll()).ok,true);assert(snapshot&&snapshot[h.journal]);
  const cold=make();Object.assign(cold.w.store,snapshot);assert.equal((await cold.app.onLaunch()).writable,true);assert.deepEqual(cold.raw(),before);
  assert.deepEqual(cold.events[0],{type:'get',key:cold.journal});assert.equal(cold.events.filter(e=>e.type==='set'&&e.key===cold.journal).length,0);assert.equal(cold.events.filter(e=>e.type==='remove').at(-1).key,cold.journal);await cold.secondWrite();
});
for(const kind of ['ioUnknown','badJSON','badVersion','duplicateSlot','missingValue','absentWithValue','unknownSlot'])test(`DQ cold ${kind} journal remains untouched; no seed/business writes`,async()=>{
  const h=make(),before=await h.seedAll(),cold=make();Object.assign(cold.w.store,before);let j=JSON.parse(cold.journalOf(before));
  if(kind==='badVersion')j.version=9;if(kind==='duplicateSlot')j.entries[1].slot='main';if(kind==='missingValue')delete j.entries[0].value;if(kind==='absentWithValue')j.entries[0].present=false;if(kind==='unknownSlot')j.entries[0].slot='arbitrary-user-key';
  cold.w.store[cold.journal]=kind==='badJSON'?'{broken':JSON.stringify(j);const raw=cold.raw();
  if(kind==='ioUnknown')cold.hook(e=>e.type==='get'&&e.key===cold.journal?(e.o.fail({}),true):false);
  const r=await cold.app.onLaunch();assert.equal(r.writable,false);assert.equal(cold.storage.getMaintenanceState().blocked,true);assert.deepEqual(cold.raw(),raw);assert.deepEqual(writes(cold),[]);await cold.assertBlocked();assert.deepEqual(cold.raw(),raw);
});
test('DQ preserves absent/null/empty/object raw including corrupted slot across rollback',async()=>{
  const h=make();await h.seedAll();delete h.w.store[h.keys[1]];h.w.store[h.keys[2]]='';h.w.store[h.keys[3]]=null;h.w.store[h.keys[4]]={nested:[null,0,''],keep:true};const before=h.raw();
  h.hook(e=>e.type==='remove'&&e.key===h.keys[4]?(e.o.fail({}),true):false);assert.equal((await h.storage.clearAll()).status,'failed');assert.deepEqual(h.raw(),before);assert.equal(own(h.w.store,h.keys[1]),false);
});

test('DQ both admitted queues drain; new main/todo/key/prefs/alerts calls are refused before first await',async()=>{
  const h=make();await h.seedAll();const pending=[];let block=true,journal;
  h.hook(e=>{if(block&&e.type==='set'&&[h.keys[0],h.keys[3]].includes(e.key)){pending.push(e);return true;}if(e.type==='set'&&e.key===h.journal)journal=JSON.parse(e.data);return false;});
  const a=h.storage.commit(()=>{h.core.getDB().dnd=true;return h.storage.save(h.core.getDB(),true);});const b=h.todo.mutate(ts=>ts.concat(task('admitted')));await h.H.tick();assert.equal(pending.length,2);
  const clear=h.storage.clearAll();assert.equal(h.storage.getMaintenanceState().blocked,true);assert.equal(h.ai.setKey('sk-LATE').ok,false);await h.assertBlocked();assert.equal(journal,undefined);
  const alerts=require('../utils/alerts.js'),old=copy(h.core.getDB());assert.deepEqual(alerts.scanAlerts(),[]);assert.deepEqual(alerts.scanFinals(),[]);assert.deepEqual(h.core.getDB(),old);
  block=false;pending[0].normal();await h.H.tick();assert.equal(journal,undefined);pending[1].normal();assert.equal(await a,true);assert.equal((await b).ok,true);assert.equal((await clear).ok,true);
  assert.equal(JSON.parse(journal.entries[0].value).dnd,true);assert.deepEqual(journal.entries[3].value.tasks.map(t=>t.id),['todo-1','admitted']);assert.deepEqual(h.raw(),{});
});

test('DQ existing valid journal at clear entry is recovered without initiating another deletion',async()=>{
  const h=make(),before=await h.seedAll();h.w.store[h.journal]=h.journalOf(before);delete h.w.store[h.keys[0]];h.events.length=0;
  assert.equal((await h.storage.clearAll()).status,'failed');assert.deepEqual(h.raw(),before);assert.deepEqual(h.events.filter(e=>e.type==='remove').map(e=>e.key),[h.journal]);
});
test('DQ maintenance reads retain confirmed todo/key/main after physical deletion, then fail rollback retains them',async()=>{
  const h=make(),before=await h.seedAll();await h.todo.loadState();let pending;
  h.hook(e=>e.type==='remove'&&e.key===h.keys[4]?(pending=e,true):false);const clear=h.storage.clearAll();await h.H.tick();assert(pending);assert.equal(own(h.w.store,h.keys[2]),false);assert.equal(own(h.w.store,h.keys[3]),false);
  assert.equal(h.ai.getKey(),before[h.keys[2]]);assert.equal((await h.todo.loadState()).tasks[0].id,'todo-1');assert.equal((await h.storage.load()).db.items[0].id,'expiry-1');h.hook();pending.o.fail({});assert.equal((await clear).status,'failed');assert.deepEqual(h.raw(),before);
});
test('DQ explicit restoration of originally absent key handles remove failure, preserves journal until confirmed absent',async()=>{
  const h=make();await h.seedAll();delete h.w.store[h.keys[4]];const before=h.raw();h.w.store[h.journal]=h.journalOf(before);h.w.store[h.keys[4]]='synthetic interrupted mismatch';let hit=0;
  h.hook(e=>e.type==='remove'&&e.key===h.keys[4]?(hit++,e.o.fail({}),true):false);assert.equal((await h.storage.recoverPendingClear()).status,'recoveryRequired');assert.equal(hit,1);assert(own(h.w.store,h.journal));await h.assertBlocked();h.hook();assert.equal((await h.storage.recoverPendingClear()).status,'failed');assert.deepEqual(h.raw(),before);
});
test('DQ cold after commit marker removed starts empty and never replays deleted records',async()=>{
  const h=make();await h.seedAll();assert.equal((await h.storage.clearAll()).status,'cleared');const after=h.raw(),cold=make();Object.assign(cold.w.store,after);const r=await cold.app.onLaunch();assert.equal(r.state,'empty');assert.equal(r.writable,true);assert.equal(cold.core.getDB().items.length,0);assert.equal((await cold.todo.loadState()).tasks.length,0);assert.equal(own(cold.w.store,cold.journal),false);
});
