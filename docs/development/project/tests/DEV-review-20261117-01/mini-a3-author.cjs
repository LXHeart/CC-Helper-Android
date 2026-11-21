'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const root=path.resolve(__dirname,'../../../../..');
const {harness,fixture}=require(path.join(root,'miniprogram/tests/_review-a1-fixture.cjs'));
let count=0;const done=name=>{count++;console.log('PASS '+name);};
const date=new Date().toLocaleDateString('en-CA');
const rec={id:'w-1',date,weightG:67500,unit:'kg',createdAt:1};
const entry={id:'l-1',date,type:'expense',amountFen:12345};
async function make(extra={}){const h=harness();await h.seed(fixture(extra));h.nav=[];for(const method of ['navigateBack','redirectTo','navigateTo'])h.w[method]=o=>h.nav.push({method,url:o&&o.url});return h;}
(async()=>{
 for(const timing of ['before-ready','loaded']){
  const h=await make({weightSettings:{unit:'jin'}});const handoff=require(path.join(root,'miniprogram/utils/weight-handoff.js'));
  let page;
  if(timing==='before-ready'){let ready;h.app.globalData.ready=new Promise(r=>ready=r);page=h.H.loadPage('pages/weight/add.js');page.onLoad({});handoff.setPending({text:'67.5',unit:'kg',date,note:'合成语音'});page.onShow();ready({state:'ok'});await h.H.tick(3);}
  else{page=await h.page('pages/weight/add.js');handoff.setPending({text:'67.5',unit:'kg',date,note:'合成语音'});page.onShow();await h.H.tick(3);}
  assert.equal(page.valueDraft,'67.5');assert.equal(page.data.form.unit,'kg');page.onSave();await h.H.tick(3);assert.equal((await h.cold()).main.db.weights[0].weightG,67500);done('voice '+timing+' onShow+ready persists 67500g');h.stop();
 }
 {
  const h=await make({weightSettings:{unit:'jin'}}),p=await h.page('pages/weight/add.js');p.onValueInput({detail:{value:'135'}});p.onNoteInput({detail:{value:'合成备注'}});p.onPickDate({detail:{value:'2026-11-16'}});h.core.getDB().weightSettings.unit='lb';p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'jin');assert.equal(p.data.form.date,'2026-11-16');assert.equal(p.data.form.note,'合成备注');p.onSave();await h.H.tick(3);assert.equal((await h.cold()).main.db.weights[0].weightG,67500);done('manual 135 jin survives preference/date/note return and cold reads 67500g');
 }
 {
  const h=await make(),p=await h.page('pages/weight/add.js');h.core.getDB().weightSettings.unit='jin';p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'jin');p.onPickUnit({currentTarget:{dataset:{key:'kg'}}});h.core.getDB().weightSettings.unit='lb';require(path.join(root,'miniprogram/utils/ai.js')).setKey('sk-AUTHOR-SYNTHETIC');p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'kg');assert.equal(p.data.voiceOff,false);assert.equal(p.valueDraft,'');done('pristine preference refresh, explicit empty unit survives, key availability refresh');
 }
 for(const source of ['', 'home','list','stats','edit']){
  const h=await make({weights:source==='edit'?[rec]:[]}),q=source==='edit'?{id:rec.id}:{from:source},p=await h.page('pages/weight/add.js',q),origin={route:source||'pages/overview/index',scroll:217,focus:'weight'};global.getCurrentPages=()=>[origin,p];
  const raw=h.w.store[h.storage.LS_KEY];p.onOpenUnit();p.onCancel();assert.equal(p.data.unitOpen,false);assert.equal(h.nav.length,0);p.onValueInput({detail:{value:'68'}});p.onCancel();assert.equal(h.nav.pop().method,'navigateBack');assert.equal(origin.scroll,217);assert.equal(origin.focus,'weight');assert.equal(h.w.store[h.storage.LS_KEY],raw);p.onShow();await h.H.tick(2);if(source==='edit')assert.equal(p.data.form.unit,'kg');p.onSave();await h.H.tick(3);assert.equal(h.nav.pop().method,source?'navigateBack':'redirectTo');assert.equal((await h.cold()).main.db.weights.length,1);done('cancel closes unit then preserves '+(source||'overview')+' instance; save route/count');
 }
 const cases=[
  ...[null,'12345',0,-1,1.5,Infinity,NaN].map(x=>['ledgerEntries',{...entry,amountFen:x},'amountFen '+x]),
  ...[{...entry,id:''},{...entry,type:'other'},{...entry,date:'2026-02-30'},{...entry,date:null},null].map(x=>['ledgerEntries',x,'id/type/date/object '+JSON.stringify(x)]),
  ...[null,'67500',0,-1,67500.5,Infinity,NaN].map(x=>['weights',{...rec,weightG:x},'weightG '+x]),
  ...[{...rec,id:''},{...rec,date:'2026-02-30'},{...rec,unit:'stone'},{...rec,createdAt:null},{...rec,createdAt:'1'},null].map(x=>['weights',x,'id/date/unit/createdAt/object '+JSON.stringify(x)])
 ];
 const h=await make({weights:[rec],ledgerEntries:[entry]}),p=await h.page('pages/overview/index.js');
 for(const [key,bad,label] of cases){
  const db=fixture({weights:[rec],ledgerEntries:[entry],[key]:[bad]});const raw=JSON.stringify(db);h.w.store[h.storage.LS_KEY]=raw;
  const writes=h.calls.writes.length, sync=h.calls.syncWrites.length;const result=await h.app.reloadData({readOnly:true});assert.equal(!!result.loadError,false);await p.loadTodo();p.render();
  assert.equal(p.data.ledgerError,key==='ledgerEntries');assert.equal(p.data.weightError,key==='weights');assert.equal(p.data.itemError,false);assert.equal(p.data.todoError,false);assert.equal(p.data[key==='weights'?'weightValue':'ledgerExpense'],'');assert.equal((await h.storage.exportBackup()).json,null);assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(h.calls.writes.length,writes);assert.equal(h.calls.syncWrites.length,sync);done('reader/card/export preserve raw '+key+' '+label);
 }
 for(const key of ['weights','ledgerEntries']){const raw=JSON.stringify(fixture({weights:[rec],ledgerEntries:[entry],[key]:{bad:true}}));h.w.store[h.storage.LS_KEY]=raw;const r=await h.app.reloadData({readOnly:true});p.render();assert.equal(r.moduleErrors[key],'invalidCollection');assert.equal(p.data[key==='weights'?'weightError':'ledgerError'],true);assert.equal((await h.storage.exportBackup()).json,null);assert.equal(await h.storage.save(h.core.getDB()),false);assert.equal(h.w.store[h.storage.LS_KEY],raw);done('present invalid collection '+key+' keeps raw, card error, rejects lossy write/export');}
 for(const control of ['integers','empty','old-schema']){const db=fixture({weights:control==='integers'?[rec]:[],ledgerEntries:control==='integers'?[entry]:[]});if(control==='old-schema'){db.schemaVersion=2;delete db.weights;delete db.ledgerEntries;}h.w.store[h.storage.LS_KEY]=JSON.stringify(db);await h.app.reloadData({readOnly:true});p.render();assert.equal(p.data.ledgerError,false);assert.equal(p.data.weightError,false);assert.equal((await h.storage.exportBackup()).ok,true);if(control==='integers'){assert.match(p.data.weightValue,/67.5/);assert.match(p.data.ledgerExpense,/123.45/);}done('positive '+control+' and error recovery');}
 console.log(JSON.stringify({result:'PASS',scenarioGroups:count,node:process.version}));
})().catch(e=>{console.error(e);process.exitCode=1;});
