'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {make, own} = require('./_review-a2-fixture.cjs');
const {fixture} = require('./_review-a1-fixture.cjs');
const input = value => ({detail:{value}});
const tap = key => ({currentTarget:{dataset:{key}}});
const isWrite = e => ['set','remove','setSync','removeSync'].includes(e.type);
const template = route => fs.readFileSync(path.join(__dirname,'..',route+'.wxml'),'utf8');

// Observe the result at the real settings callback without replacing its behavior.
function observe(settings){
  const results=[], show=settings.showClearResult;
  settings.showClearResult=function(result){results.push(result);return show.call(this,result);};
  return results;
}
function confirm(h,settings,scope,answer){
  let modal;h.w.showModal=o=>{modal=o;};
  if(scope==='todo')settings.onClearTodo();else settings.onClear();
  assert(modal);modal.success({confirm:answer,cancel:!answer});
}
function safeRawEqual(actual,expected){return require('node:util').isDeepStrictEqual(actual,expected);}

test('CR1 AD001 rollback restored, last business read and explicit retry fail, next retry qualifies actual unrelated write',async t=>{
  const h=make();const before=await h.seedAll();t.after(()=>h.stop());
  const p=await h.page('pages/settings/index.js');const results=observe(p);
  p.onAiKeyInput(input('sk-QA-local-fixture'));global.getCurrentPages=()=>[p];
  let snapshotRestored=false, triggers=0, reads=0;
  h.hook(e=>{
    if(e.type==='remove'&&e.key===h.keys[1]){triggers++;e.o.fail({});return true;}
    if(e.type==='remove'&&e.key===h.journal){e.normal();snapshotRestored=safeRawEqual(h.raw(),before);return true;}
    if(snapshotRestored&&e.type==='get'&&e.key===h.keys[0]){reads++;e.o.fail({});return true;}
    return false;
  });
  confirm(h,p,'all',true);await h.H.tick(3);assert.equal(triggers,1);assert(snapshotRestored);
  const checkpoint=h.events.length;
  for(let i=0;i<2;i++){
    if(i)await p.onRecoverClear();
    assert.equal(results[i].ok,false);assert.equal(results[i].status,'recoveryRequired');assert.equal(results[i].reason,'restoreReadFailed');
    assert.equal(reads,i+1);assert.equal((await h.app.globalData.ready).writable,false);assert.equal(h.storage.getReadState().writable,false);
    assert(safeRawEqual(h.raw(),before));assert.equal(p.data.clearDone,'');assert(p.aiKeyDraft==='sk-QA-local-fixture');assert.equal(h.core.getDB().ledgerEntries[0].amountFen,12345);await h.assertBlocked();
  }
  h.hook();const pos=h.events.length;await p.onRecoverClear();assert.equal(results[2].ok,false);assert.equal(results[2].status,'failed');
  assert(h.events.slice(pos).some(e=>e.type==='get'&&e.key===h.keys[0]));assert.equal(h.events.slice(checkpoint).filter(isWrite).length,0);
  assert.equal((await h.app.globalData.ready).writable,true);assert.equal(h.storage.getMaintenanceState().blocked,false);assert(safeRawEqual(h.raw(),before));
  assert.equal(p.data.clearDone,'');assert(p.aiKeyDraft==='sk-QA-local-fixture');await h.secondWrite();
});

for(const condition of ['ioError','present'])test('CR1 AD014 journal gone, one protected target '+condition+' on recovery, release only on confirmed five absences',async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/settings/index.js'),results=observe(p);
  const detail=await h.page('pages/ledger/detail.js',{id:'ledger-1'});const stack=[detail,p];global.getCurrentPages=()=>stack;
  p.onAiKeyInput(input('sk-QA-local-fixture'));let invalidations=0;const clear=p.clearKeyDraft;
  p.clearKeyDraft=function(){invalidations++;return clear.call(this);};
  let landed=false,initialChecks=0;
  h.hook(e=>{
    if(e.type==='remove'&&e.key===h.journal){landed=true;delete h.w.store[e.key];e.o.fail({});return true;}
    if(landed&&e.type==='get'&&e.key===h.journal){initialChecks++;e.o.fail({});return true;}
    if(landed&&e.type==='info'){e.o.fail({});return true;}return false;
  });
  confirm(h,p,'all',true);await h.H.tick(3);assert(landed&&initialChecks>0);assert.equal(own(h.w.store,h.journal),false);
  let targetReads=0, targetInfo=0, needsInfo=false;const key=h.keys[3];
  if(condition==='present')h.w.store[key]={version:1,updatedAt:1,tasks:[]};
  h.hook(e=>{
    if(e.type==='get'&&e.key===key){targetReads++;if(condition==='ioError'){needsInfo=true;e.o.fail({});return true;}}
    if(needsInfo&&e.type==='info'){needsInfo=false;targetInfo++;e.o.fail({});return true;}return false;
  });
  await p.onRecoverClear();assert.equal(targetReads,1);assert.equal(targetInfo,condition==='ioError'?1:0);
  for(const result of results){assert.equal(result.ok,false);assert.equal(result.status,'outcomeUnknown');}assert.equal(results.length,2);
  assert.deepEqual(results[1].failures,['todo']);assert.equal(invalidations,0);assert.equal(detail.data.amountText,'123.45');assert.equal(h.core.getDB().ledgerEntries[0].amountFen,12345);
  assert.equal(p.data.clearDone,'');assert(p.aiKeyDraft==='sk-QA-local-fixture');assert.equal(h.w.pending.toasts.length,0);await h.assertBlocked();
  const successText=require('../i18n/index').t('toast.cleared');assert(!h.w.pending.toasts.includes(successText));
  h.hook();delete h.w.store[key];const start=h.events.length;await p.onRecoverClear();assert.equal(results[2].status,'cleared');assert.equal(results[2].ok,true);
  assert.deepEqual(h.events.slice(start).filter(e=>e.type==='get').slice(0,6).map(e=>e.key),[h.journal,...h.keys]);assert.equal(invalidations,1);
  assert.deepEqual(h.raw(),{});assert.equal(p.aiKeyDraft,'');assert.equal(h.w.pending.toasts.filter(x=>x===successText).length,1);detail.onShow();await h.H.tick();assert.equal(detail.data.notFound,true);
  assert.equal(h.storage.getMaintenanceState().blocked,false);await h.storage.recoverPendingClear();assert.equal(invalidations,1);
});

for(const mode of ['cancel','fail','todo','all'])test('CR1 AD002/003/016 dual settings, selected weight date/unit and four live details '+mode,async t=>{
  t.mock.timers.enable({apis:['Date'],now:new Date(2026,10,18,12).getTime()});
  const h=make();const before=await h.seedAll();t.after(()=>h.stop());
  const date='2026-11-10',ids=['expiry-1','ledger-1','weight-1','todo-1'];const routes=['pages/detail/index','pages/ledger/detail','pages/weight/detail','pages/todo/detail'];
  const details=[];for(let i=0;i<routes.length;i++)details.push(await h.page(routes[i]+'.js',{id:ids[i]}));
  const form=await h.page('pages/weight/add.js');form.onPickDate(input(date));form.onPickUnit(tap('jin'));assert.equal(form.data.form.unit,'jin');
  const first=await h.page('pages/settings/index.js'),second=await h.page('pages/settings/index.js');
  const stack=[...details,form,first,second];global.getCurrentPages=()=>stack;
  const settings=[first,second];const drafts=settings.map((p,i)=>'sk-QA-synthetic-'+i);
  settings.forEach((p,i)=>{p.onAiKeyInput(input(drafts[i]));p.onShow();});await h.H.tick();
  assert(settings.every((p,i)=>p.aiKeyDraft===drafts[i]&&p.data.aiKeyInputValue===drafts[i]));assert.match(template('pages/settings/index'),/password[^>]*value="{{aiKeyInputValue}}"|value="{{aiKeyInputValue}}"[^>]*password/);
  function visible(i){const p=details[i];assert.equal(p.data.notFound,false);const value=[()=>p.data.item.id,()=>p.entryId,()=>p.data.rec.id,()=>p.data.task.id][i]();assert.equal(value,ids[i]);if(i===1)assert.equal(p.data.amountText,'123.45');}
  details.forEach((p,i)=>visible(i));const failKey=h.keys[1];let failures=0;
  if(mode==='fail')h.hook(e=>{if(e.type==='remove'&&e.key===failKey){failures++;e.o.fail({});return true;}return false;});
  confirm(h,second,mode==='todo'?'todo':'all',mode!=='cancel');await h.H.tick(3);assert.equal(failures,mode==='fail'?1:0);
  const reads=h.events.length;
  for(const p of stack){p.onShow();await h.H.tick();}
  assert(h.events.slice(reads).some(e=>e.type==='get'&&e.key===h.keys[3]));
  for(const [i,p] of details.entries()){
    if(mode==='all'||(i===3&&mode==='todo')){
      assert.equal(p.data.loading,false);assert.equal(p.data.notFound,true);
      const xml=template(routes[i]), unavailable=xml.indexOf('wx:elif="{{notFound}}"'),actions=xml.indexOf('<block wx:else>',unavailable);
      assert(unavailable>=0&&actions>unavailable);assert.doesNotMatch(xml.slice(unavailable,actions),/bindtap="on(?:Edit|Modify|Delete|Complete)/);
      assert.match(xml.slice(actions),/bindtap="onDelete"/);
    }else visible(i);
  }
  for(const [i,p] of settings.entries()){
    assert(p.aiKeyDraft===(mode==='all'?'':drafts[i]));assert(p.data.aiKeyInputValue===(mode==='all'?'':drafts[i]));
  }
  assert.equal(form.data.form.date,mode==='all'?'2026-11-18':date);assert.equal(form.data.form.unit,mode==='all'?'kg':'jin');
  if(mode==='all'){
    for(const p of settings)p.onSaveAiKey();assert.equal(own(h.w.store,h.keys[2]),false);assert.deepEqual(h.raw(),{});
    form.onValueInput(input('67.5'));form.onSave();await h.H.tick(3);const saved=(await h.cold()).main.db;
    assert.deepEqual(saved.weights.map(x=>[x.date,x.weightG]),[['2026-11-18',67500]]);assert.equal(saved.items.length+saved.ledgerEntries.length,0);assert.equal(own(h.w.store,h.keys[3]),false);
  }else {const expected={...before};if(mode==='todo')delete expected[h.keys[3]];assert(safeRawEqual(h.raw(),expected));}
});

for(const mode of ['absentConsent','committed','cancel','failure'])test('CR1 AD010 pre-clear consent and actual clear result determine event '+mode,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/settings/index.js');
  if(mode!=='absentConsent'){p.onToggleAnalytics(input(true));await h.H.tick(3);}
  const events=[];h.w.reportEvent=(name,params)=>events.push({name,params});let hit=0;
  if(mode==='failure')h.hook(e=>{if(e.type==='remove'&&e.key===h.keys[0]){hit++;e.o.fail({});return true;}return false;});
  confirm(h,p,'all',mode!=='cancel');await h.H.tick(3);assert.equal(hit,mode==='failure'?1:0);
  assert.deepEqual(events.map(e=>e.name),mode==='committed'?['data_clear']:[]);if(events.length){assert.equal(events[0].params.count,1);assert.equal(events[0].params.item_count,0,'AD020 clear common count uses post-clear items, not pre-clear business count');}
  assert.equal(!!p.data.clearDone,['absentConsent','committed'].includes(mode));
});

test('CR1 AD013 ordinary ledger onShow during enabling, rollback and committed positive control',async t=>{
  const h=make();await h.seed(fixture({analytics:false,items:[{id:'ordinary',name:'QA',cat:'c_food',directExpiry:'2099-01-01',createdAt:1},{id:'demo',name:'QA demo',cat:'c_food',directExpiry:'2099-01-01',createdAt:1,demo:true}]}));t.after(()=>h.stop());const settings=await h.page('pages/settings/index.js'),p=await h.page('pages/ledger/index.js');
  const key=h.storage.LS_KEY,events=[];h.w.reportEvent=(name,params)=>events.push({name,params});const persisted=()=>JSON.parse(h.w.store[key]).analytics;
  const gate=h.hold(key);settings.onToggleAnalytics(input(true));await h.H.tick();assert.equal(gate.pending.length,1);assert.equal(persisted(),false);
  p.onShow();await h.H.tick(2);assert.equal(events.length,0);assert.equal(persisted(),false);console.log('AD013 enabling held / same ledger onShow / ordinary=0');
  gate.release(false);await h.H.tick(2);p.onShow();await h.H.tick();assert.equal(events.length,0);assert.equal(persisted(),false);console.log('AD013 fail callback / same ledger onShow / ordinary=0');
  settings.onToggleAnalytics(input(true));await h.H.tick();gate.release();gate.stop();await h.H.tick();assert.equal(persisted(),true);
  p.onShow();await h.H.tick();assert.deepEqual(events.map(e=>e.name),['analytics_toggle','ledger_home_view']);console.log('AD013 successful write / analytics_toggle / same ledger onShow / ledger_home_view=1');
  assert.equal(events[1].params.item_count,1,'AD020 consented ledger event needs non-demo common count');assert.equal(events[1].params.entry_count,0,'module entry_count is independent of common item_count');
  settings.onToggleAnalytics(input(false));await h.H.tick(2);assert.equal(persisted(),false);const disabled=events.at(-1);assert.equal(disabled.name,'analytics_toggle');assert.deepEqual(Object.keys(disabled.params).sort(),['device_id','enabled','session_id']);assert.equal(disabled.params.enabled,'false');
  const n=events.length;p.onShow();await h.H.tick();assert.equal(events.length,n);
});

for (const moduleName of ['ledger','weight']) test(`CR1 AD004 ${moduleName} broken collection on overview View, affected consumers and per-page retry`,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());
  const key=h.storage.LS_KEY,original=h.w.store[key],collection=moduleName==='ledger'?'ledgerEntries':'weights';
  const damaged=JSON.parse(original);damaged[collection]={};const raw=JSON.stringify(damaged);
  h.w.store[key]=raw;await h.app.reloadData({readOnly:true});const overview=await h.page('pages/overview/index.js');
  h.w.createSelectorQuery=()=>({in(){return this;},select(){return this;},fields(){return this;},exec(done){done([]);}});
  const checks=moduleName==='ledger'?['index','stats']:['index','list','stats'];
  const handler=moduleName==='ledger'?'onViewLedger':'onViewWeight';assert.match(template('pages/overview/index'),new RegExp('bindtap="'+handler+'"'));
  assert.equal(overview.data[moduleName+'Error'],true);assert.equal(overview.data[moduleName==='ledger'?'weightError':'ledgerError'],false);
  assert.equal(overview.data.itemError,false);assert.equal(overview.data.todoError,false);
  let url;h.w.navigateTo=o=>{url=o.url;};overview[handler]();assert.equal(url,'/pages/'+moduleName+'/index');
  for(const screen of checks){
    h.w.store[key]=raw;await h.app.reloadData({readOnly:true});
    const p=await h.page(screen==='index'?url.slice(1)+'.js':`pages/${moduleName}/${screen}.js`);
    const emptyFlag=moduleName==='ledger'&&screen==='stats'?'neverUsed':'empty';
    assert.equal(p.data.loadError,true);assert.equal(p.data[emptyFlag],false);assert.equal(h.w.store[key],raw);
    h.w.store[key]=original;const pos=h.events.length;await p.onRetry();await h.H.tick(2);
    assert(h.events.slice(pos).some(e=>e.type==='get'&&e.key===key));assert.equal(p.data.loadError,false);assert.equal(p.data[emptyFlag],false);
    const empty=JSON.parse(original);empty[collection]=[];h.w.store[key]=JSON.stringify(empty);await p.onRetry();await h.H.tick();assert.equal(p.data.loadError,false);assert.equal(p.data[emptyFlag],true);
  }
  assert.equal(h.events.filter(isWrite).length,0);
});

for(const ms of [4999,5000])test(`CR1 AD005/006 slow commit across midnight, undo at ${ms} ms and exact row`,async t=>{
  const {harness,task}=require('./_review-a1-fixture.cjs');
  const dayBefore=new Date(2026,10,18,23,59,56).getTime();t.mock.timers.enable({apis:['Date','setTimeout'],now:dayBefore});
  const h=harness();await h.seed(fixture(),[task('A',{dueISO:'2026-11-18'}),task('B',{dueISO:'2026-11-19'})]);t.after(()=>h.stop());
  const p=await h.page('pages/todo/index.js');const set=p.setData;
  p.setData=function(values,done){set.call(this,values);if(done)done();};
  const selectors=[],scrolls=[];
  h.w.createSelectorQuery=()=>({select(id){selectors.push(id);return this;},boundingClientRect(){return this;},selectViewport(){return this;},scrollOffset(){return this;},exec(done){done([{top:250},{scrollTop:100}]);}});
  h.w.pageScrollTo=o=>scrolls.push(o.scrollTop);
  const gate=h.hold(h.todo.TODO_KEY);const pending=p.onToggle({currentTarget:{dataset:{id:'A'}}});await h.H.tick();assert.equal(gate.pending.length,1);
  t.mock.timers.tick(12000);assert.equal(p.data.undo.committing,true);assert.equal(p.onUndo(),undefined);gate.release();gate.stop();assert.equal(await pending,true);
  p.onTab(tap('done'));assert.deepEqual(p.data.sections[0].items.map(row=>row.id),['A']);
  t.mock.timers.tick(ms);const writes=h.calls.writes.length;
  if(ms===5000){assert.equal(p.data.undo,null);assert.equal(p.onUndo(),undefined);assert.equal(h.calls.writes.length,writes);assert.deepEqual(selectors,[]);}
  else{assert(p.data.undo);assert.equal(await p.onUndo(),true);assert.equal(p.data.tab,'today');assert.deepEqual(p.data.sections.map(s=>[s.key,s.items.map(row=>row.id)]),[['overdue',['A']],['today',['B']]]);assert.deepEqual(selectors,['#td-row-A']);assert.deepEqual(scrolls,[254]);}
  assert.deepEqual((await h.cold()).todo.tasks.map(x=>[x.id,x.done]),[['A',ms===5000],['B',false]]);
});

for(const authorization of ['missing','throw','deny','agree'])test('CR1 AD011 first copy attempt requires privacy consent '+authorization,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/todo/export.js');
  const xml=template('pages/todo/export');assert.match(xml,/<button[^>]*open-type="agreePrivacyAuthorization"[^>]*bindagreeprivacyauthorization="onAgreePrivacy"[^>]*bindtap="onCopy"/);assert.match(xml,/<button[^>]*bindtap="onShare"/);
  let calls=0,action;const copies=[];h.w.setClipboardData=o=>{copies.push(o.data);o.success({});};
  if(authorization==='missing')delete h.w.requirePrivacyAuthorize;
  else h.w.requirePrivacyAuthorize=o=>{calls++;if(authorization==='throw')throw Error('unavailable');action=o;};
  p.onCopy();await h.H.tick();assert.equal(copies.length,0);assert.equal(calls,authorization==='missing'?0:1);
  if(authorization==='deny'){p.onAgreePrivacy({detail:{event:'disagree'}});action.fail({errMsg:'denied'});}
  if(authorization==='agree'){p.onAgreePrivacy({detail:{event:'agree'}});assert.equal(copies.length,0);action.success({});}
  await h.H.tick(2);assert.equal(p.data.hasTasks,true);
  if(authorization==='agree'){assert.equal(copies.length,1);assert.deepEqual(JSON.parse(copies[0]).tasks.map(row=>row.id),['todo-1']);}
  else{assert.deepEqual(copies,[]);assert.deepEqual(h.w.pending.toasts,[require('../i18n/index').ns('todo').export.privacyDenied]);}
});

for(const outcome of ['unavailable','success','cancel','failure','restart'])test('CR1 AD012 application share file lifecycle '+outcome,async t=>{
  const h=make();await h.seedAll();t.after(()=>h.stop());const p=await h.page('pages/todo/export.js');
  const dir='/qa-private/cc-helper-work',borrowed=dir+'/borrowed.json',sent='/outside/user-shared.json';
  const files=new Map([[borrowed,'unrelated']]),dirs=new Set(),created=[],removed=[];let shared;
  const install=w=>{w.env={USER_DATA_PATH:'/qa-private'};w.getFileSystemManager=()=>({
    accessSync(path){if(!dirs.has(path))throw Error('ENOENT');},mkdirSync(path){dirs.add(path);},
    writeFile(o){assert.equal(path.dirname(o.filePath),dir);created.push(o.filePath);files.set(o.filePath,o.data);o.success({});},
    unlink(o){assert(files.delete(o.filePath));removed.push(o.filePath);o.success({});},
    readdir(o){assert.equal(o.dirPath,dir);o.success({files:[...files.keys()].filter(p=>path.dirname(p)===dir).map(p=>path.basename(p))});}
  });};install(h.w);
  if(outcome==='unavailable')delete h.w.shareFileMessage;else h.w.shareFileMessage=o=>{shared=o;};
  p.onShare();await h.H.tick(2);
  if(outcome==='unavailable'){assert.deepEqual(created,[]);assert.equal(shared,undefined);assert.equal(h.w.pending.toasts.length,1);return;}
  assert(shared);assert.deepEqual(created,[shared.filePath]);assert.equal(JSON.parse(files.get(shared.filePath)).tasks[0].id,'todo-1');
  if(outcome==='restart'){
    const newProcess=make();install(newProcess.w);Object.assign(newProcess.w.store,h.raw());await newProcess.app.onLaunch();assert.equal(removed.length,1);
  }else{
    p.onUnload();assert(files.has(shared.filePath));assert.deepEqual(removed,[]);
    if(outcome==='success'){files.set(sent,files.get(shared.filePath));shared.success({});}else shared.fail({errMsg:outcome==='cancel'?'shareFileMessage:fail cancel':'shareFileMessage:fail network'});
    await h.H.tick();assert.equal(h.w.pending.toasts.length,outcome==='failure'?1:0);
  }
  assert.equal(files.has(shared.filePath),false);assert.deepEqual(removed,created);assert.equal(files.get(borrowed),'unrelated');if(outcome==='success')assert(files.has(sent));
});
