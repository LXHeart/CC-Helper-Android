'use strict';
// TC-review-006 / DQ001: actual page methods, external wx IO/modal/network only.
const test=require('node:test'),assert=require('node:assert/strict');
const {make,copy,own}=require('./_review-a2-fixture.cjs');
async function pages(h){
  const ledger=await h.page('pages/ledger/add.js',{from:'overview'}),weight=await h.page('pages/weight/add.js'),expiry=await h.page('pages/add/index.js'),todo=await h.page('pages/todo/add.js'),list=await h.page('pages/todo/index.js'),exp=await h.page('pages/todo/export.js'),settings=await h.page('pages/settings/index.js',{focus:'todo'});
  ledger.onAmountInput({detail:{value:'123.45'}});weight.onValueInput({detail:{value:'67.5'}});expiry.onNameInput({detail:{value:'保留草稿'}});todo.onTitleInput({detail:{value:'待办草稿'}});
  h.todo.setDraft('off-stack',{title:'栈外草稿',note:'keep'});h.app.globalData.ledgerVoiceFill={amountFen:333};h.app.globalData.todoVoiceFill={title:'合成待回填'};h.app.globalData.todoLocate={id:'todo-1'};
  const handoff=require('../utils/weight-handoff.js');handoff.setPending({text:'68',unit:'kg'});
  global.getCurrentPages=()=>[ledger,weight,expiry,todo,list,exp,settings];
  return {ledger,weight,expiry,todo,list,exp,settings,handoff};
}
function draftState(p,h){return {ledger:copy(p.ledger.data.form),amount:p.ledger.amountText,weight:copy(p.weight.data.form),value:p.weight.valueDraft,expiry:copy(p.expiry.data.form),todo:copy(p.todo.draft),off:copy(h.todo.getDraft('off-stack')),ledgerFill:copy(h.app.globalData.ledgerVoiceFill),todoFill:copy(h.app.globalData.todoVoiceFill),locate:copy(h.app.globalData.todoLocate),weightPending:p.handoff.hasPending(),stamp:p.expiry.formVersion};}
for(const scope of ['todo','all'])for(const result of ['cancel','fail','success'])test(`TC006 ${scope} ${result}: real input, modal callback, raw values and same-instance return`,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await pages(h);const before=h.raw(),draft=draftState(p,h);let modal;
  h.w.showModal=o=>{modal=o;};
  if(result==='fail')h.hook(e=>e.type==='remove'&&e.key===(scope==='todo'?h.keys[3]:h.keys[2])?(e.o.fail({}),true):false);
  const events=h.events.length;(scope==='todo'?p.settings.onClearTodo():p.settings.onClear());assert(modal,'confirmation requested');
  assert.deepEqual(h.raw(),before,'opening modal cannot mutate storage');assert.deepEqual(draftState(p,h),draft,'opening modal cannot invalidate drafts');
  modal.success({confirm:result!=='cancel',cancel:result==='cancel'});await h.H.tick(3);
  if(result!=='success'){
    assert.deepEqual(h.raw(),before);assert.deepEqual(draftState(p,h),draft);assert.equal(p.settings.data.clearDone,'');
    if(result==='cancel')assert.equal(h.events.slice(events).some(e=>['set','remove','setSync','removeSync'].includes(e.type)),false);
  }else if(scope==='todo'){
    h.keys.forEach((k,i)=>i===3?assert.equal(own(h.w.store,k),false):assert.deepEqual(h.w.store[k],before[k]));
    assert.deepEqual(p.ledger.data.form,draft.ledger);assert.equal(p.ledger.amountText,'123.45');assert.deepEqual(p.weight.data.form,draft.weight);assert.equal(p.weight.valueDraft,'67.5');assert.deepEqual(p.expiry.data.form,draft.expiry);
    assert.deepEqual(h.app.globalData.ledgerVoiceFill,draft.ledgerFill);assert.equal(p.handoff.hasPending(),true);assert.equal(p.expiry.formVersion,draft.stamp);
    assert.equal(p.todo.draft.title,'');assert.equal(h.todo.getDraft('off-stack'),null);assert.equal(h.app.globalData.todoVoiceFill,null);assert.equal(h.app.globalData.todoLocate,null);assert.equal(p.exp.data.hasTasks,false);
  }else{
    assert.deepEqual(h.raw(),{});assert.equal(p.ledger.amountText,'');assert.equal(p.ledger.data.form.amount,'');assert.equal(p.weight.valueDraft,'');assert.equal(p.expiry.data.form.name,'');assert.equal(p.todo.draft.title,'');assert.equal(h.todo.getDraft('off-stack'),null);
    assert.equal(h.app.globalData.ledgerVoiceFill,null);assert.equal(h.app.globalData.todoVoiceFill,null);assert.equal(p.handoff.hasPending(),false);assert.notEqual(p.expiry.formVersion,draft.stamp);assert(p.settings.data.clearDone);assert.equal(p.exp.data.hasTasks,false);
  }
  // Return to the same ledger page object (no reconstruction), without consuming unrelated voice handoff.
  const voice=h.app.globalData.ledgerVoiceFill;h.app.globalData.ledgerVoiceFill=null;p.ledger.onShow();await h.H.tick();h.app.globalData.ledgerVoiceFill=voice;
  assert.equal(p.ledger.data.form.amount,result==='success'&&scope==='all'?'':'123.45');
});
for(const scope of ['todo','all'])for(const result of ['fail','success'])test(`TC006 ${scope} ${result}: real completion undo context stays on failure, invalidates on success`,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const list=await h.page('pages/todo/index.js');global.getCurrentPages=()=>[list];
  await list.onToggle({currentTarget:{dataset:{id:'todo-1'}}});await h.H.tick();assert(list.undoState);const before=h.raw(),undo=list.undoState;
  if(result==='fail')h.hook(e=>e.type==='remove'&&e.key===(scope==='todo'?h.keys[3]:h.keys[2])?(e.o.fail({}),true):false);
  const r=scope==='todo'?await h.todo.clear():await h.storage.clearAll();assert.equal(typeof r==='boolean'?r:r.ok,result==='success');
  if(result==='fail'){assert.equal(list.undoState,undo);assert.deepEqual(h.raw(),before);h.hook();await list.onUndo();assert.equal((await h.todo.loadState()).tasks[0].done,false);}
  else{assert.equal(list.undoState,null);const n=h.events.length;await list.onUndo();assert.equal(h.events.slice(n).some(e=>e.type==='set'),false);assert.equal((await h.todo.loadState()).tasks.length,0);}
});
for(const route of ['pages/settings/index.js','pages/overview/index.js'])test(`DQ ${route} explicit recovery retry preserves AI input and never performs new clear`,async t=>{
  const h=make(),before=await h.seedAll();t.after(()=>h.stop());const p=await h.page(route);if(p.onAiKeyInput)p.onAiKeyInput({detail:{value:'sk-SYNTHETIC-DRAFT'}});
  let rollback=false;h.hook(e=>{if(e.type==='remove'&&e.key===h.journal){rollback=true;e.o.fail({});return true;}if(rollback&&e.type==='set'&&e.key===h.keys[0]){e.o.fail({});return true;}return false;});
  assert.equal((await h.storage.clearAll()).status,'recoveryRequired');p.onShow();await h.H.tick();assert.equal(p.data.maintenance,true);assert.equal(p.data.maintenanceBusy,false);assert.equal(p.data.loading,false);
  const n=h.events.length;await h.app.reloadData({readOnly:true});assert.equal(h.events.slice(n).some(e=>['set','remove'].includes(e.type)),false);
  h.hook();const start=h.events.length;await p.onRecoverClear();await h.H.tick();assert.deepEqual(h.raw(),before);assert.equal(p.data.maintenance,false);assert.equal(p.data.loadError,false);
  assert.deepEqual(h.events.slice(start).filter(e=>e.type==='remove').map(e=>e.key),[h.journal]);
  if(p.onAiKeyInput){assert.equal(p.aiKeyDraft,'sk-SYNTHETIC-DRAFT');assert.equal(p.data.aiKeyInputValue,'sk-SYNTHETIC-DRAFT');assert.equal(p.data.clearDone,'');}
});
for(const clearResult of ['fail','success'])test(`DQ late real network extraction ${clearResult}: failure preserves valid callback; success rejects stale callback`,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/add/index.js');global.getCurrentPages=()=>[p];let request;
  h.w.request=o=>{request=o;};p.applyVoice('牛奶',1000);await h.H.tick();assert(request,'real ai.extract reached external request');
  if(clearResult==='fail')h.hook(e=>e.type==='remove'&&e.key===h.keys[2]?(e.o.fail({}),true):false);
  assert.equal((await h.storage.clearAll()).ok,clearResult==='success');request.success({statusCode:200,data:{choices:[{message:{content:JSON.stringify({name:'迟到牛奶'})}}]}});await h.H.tick();
  assert.equal(p.data.form.name,clearResult==='success'?'':'迟到牛奶');if(clearResult==='success')assert.equal(p.data.voiceResult,null);
});
test('DQ maintenance prohibits both exports, normal exports exclude journal/secret after recovery',async t=>{
  const h=make(),before=await h.seedAll();t.after(()=>h.stop());const exp=await h.page('pages/todo/export.js');global.getCurrentPages=()=>[exp];
  let pause;h.hook(e=>e.type==='remove'&&e.key===h.keys[0]?(pause=e,true):false);const pending=h.storage.clearAll();await h.H.tick();assert(pause);
  assert.equal((await exp.buildExport()).ok,false);assert.equal((await h.storage.exportBackup()).json,null);h.hook();pause.o.fail({});assert.equal((await pending).status,'failed');assert.deepEqual(h.raw(),before);
  const app=await h.storage.exportBackup(),todo=await exp.buildExport();assert.equal(app.ok,true);assert.equal(todo.ok,true);assert.equal(Object.keys(JSON.parse(app.json)).length,12);
  for(const json of [app.json,todo.json]){assert(!json.includes('sk-SYNTHETIC'));assert(!json.includes('clearAllUndo'));assert(!json.includes('synthetic damaged raw'));}
});

test('DQ slow todo export page read admitted before clear cannot republish old count after successful clear',async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/todo/export.js');global.getCurrentPages=()=>[p];let held,once=true;
  h.hook(e=>{if(once&&e.type==='get'&&e.key===h.keys[3]){once=false;held=e;return true;}return false;});p.load();await h.H.tick();assert(held);const clear=h.storage.clearAll();await h.H.tick();assert.equal(own(h.w.store,h.journal),false,'clear waits for admitted read');held.normal();assert.equal((await clear).ok,true);await h.H.tick();assert.equal(p.data.hasTasks,false);assert.match(p.data.countText,/0/);assert.equal((await p.buildExport()).count,0);
});
test('DQ app read started in final-delete callback cannot overwrite the new ready result',async()=>{
  const h=make();await h.seedAll();let oldReload;
  h.hook(e=>{if(e.type==='remove'&&e.key===h.journal)oldReload=h.app.reloadData({readOnly:true});return false;});assert.equal((await h.storage.clearAll()).ok,true);assert(oldReload);await oldReload;await h.H.tick();const ready=await h.app.globalData.ready;assert.equal(ready.state,'empty');assert.equal(ready.writable,true);assert.equal(h.app.globalData.loadError,false);assert.equal(h.app.globalData.maintenance,null);
});
