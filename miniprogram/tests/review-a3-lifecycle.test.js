'use strict';
// TC-review-003/007. Real App/Page/reader; only wx IO/navigation are controlled.
// Oracles: F02 source table + AC03/04/11/22/23, F03 B9/AC19, architecture 3.5.
const test=require('node:test'),assert=require('node:assert/strict');
const {make}=require('./_review-a2-fixture.cjs');
const {fixture}=require('./_review-a1-fixture.cjs');
const day=n=>{const d=new Date();d.setDate(d.getDate()-n);return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');};
const input=(p,v)=>p.onValueInput({detail:{value:v}});
const pick=(p,key)=>p.onPickUnit({currentTarget:{dataset:{key}}});
const old=()=>({id:'voice-old',weightG:67500,unit:'jin',date:day(1),note:'original',source:'voice',rawText:'synthetic raw',edited:false,createdAt:1});
async function start(extra={}){const h=make();await h.seed(fixture({analytics:false,weightSettings:{unit:'jin'},...extra}));h.events.length=0;h.nav=[];for(const method of ['navigateBack','redirectTo','navigateTo'])h.w[method]=o=>h.nav.push({method,url:o&&o.url});return h;}
function fill(v){require('../utils/weight-handoff.js').setPending(v);}
const writes=h=>h.events.filter(e=>['set','setSync','remove','removeSync'].includes(e.type));
async function cold(h){const state=h.raw();h.stop();const fresh=make();Object.assign(fresh.w.store,state);await fresh.app.onLaunch();return fresh.core.getDB();}

for(const timing of ['before-reader-ready','after-loaded'])test('TC003 voice kg + jin preference survives full lifecycle '+timing,async()=>{
 const h=make();h.nav=[];h.w.redirectTo=o=>h.nav.push(o.url);h.w.store[h.storage.LS_KEY]=JSON.stringify(fixture({analytics:false,weightSettings:{unit:'jin'}}));
 let release;h.hook(e=>{if(timing==='before-reader-ready'&&e.type==='get'&&e.key===h.storage.LS_KEY&&!release){release=e.normal;return true;}});
 const boot=h.app.onLaunch();let p;
 if(timing==='before-reader-ready'){
  p=await h.page('pages/weight/add.js');assert.equal(p.data.loaded,false);
  fill({text:'67.5',unit:'kg',date:day(1),note:'voice note'});p.onShow();assert.equal(p.data.loaded,false);
  assert.equal(typeof release,'function','fault barrier reached production main reader');h.hook();release();await boot;
 }else{await boot;p=await h.page('pages/weight/add.js');fill({text:'67.5',unit:'kg',date:day(1),note:'voice note'});p.onShow();}
 await h.H.tick(3);p.onShow();await h.H.tick(2);
 assert.equal(p.valueDraft,'67.5');assert.equal(p.data.form.unit,'kg');assert.equal(p.data.form.date,day(1));assert.equal(p.data.form.note,'voice note');
 assert.equal(require('../utils/weight-handoff.js').hasPending(),false);p.onSave();await h.H.tick(3);
 assert.equal(h.nav.at(-1),'/pages/weight/index');const db=await cold(h);assert.equal(db.weights.length,1);assert.equal(db.weights[0].weightG,67500);assert.equal(db.weights[0].source,'voice');
});

test('TC003 manual numeric-unit/date/note survive voice and actual preference reread; key refresh remains',async()=>{
 const h=await start(),p=await h.page('pages/weight/add.js');input(p,'135');p.onPickDate({detail:{value:day(1)}});p.onNoteInput({detail:{value:'manual note'}});
 const next=JSON.parse(h.w.store[h.storage.LS_KEY]);next.weightSettings.unit='lb';h.w.store[h.storage.LS_KEY]=JSON.stringify(next);await h.app.reloadData({readOnly:true});h.ai.setKey('sk-QA-SYNTHETIC-A3');
 fill({text:'67.5',unit:'kg',date:day(0),note:'voice replacement'});p.onShow();await h.H.tick(3);
 assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.date,p.data.form.note],['135','jin',day(1),'manual note']);assert.equal(p.data.voiceOff,false);
 h.ai.clearKey();p.onShow();await h.H.tick(2);assert.equal(p.data.voiceOff,true);p.onSave();await h.H.tick(3);assert.equal((await cold(h)).weights[0].weightG,67500);
});

test('TC003 pristine preference refresh and explicit same/different empty unit survive onShow',async()=>{
 const h=await start(),p=await h.page('pages/weight/add.js');h.core.getDB().weightSettings.unit='kg';p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'kg');
 pick(p,'kg');h.core.getDB().weightSettings.unit='lb';p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'kg');
 pick(p,'jin');p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'jin');assert.equal(p.valueDraft,'');assert.equal(writes(h).length,0);h.stop();
});

test('TC003 F03 B9 explicit cleared note remains empty after confirmed voice return',async()=>{
 const h=await start(),p=await h.page('pages/weight/add.js');input(p,'135');p.onNoteInput({detail:{value:'will clear'}});p.onNoteInput({detail:{value:''}});
 fill({text:'67.5',unit:'kg',date:day(0),note:'voice must not restore note'});p.onShow();await h.H.tick(3);
 assert.equal(p.data.form.note,'','explicit empty is protected by F02 source rules/F03 B9');assert.equal(p.valueDraft,'135');assert.equal(p.data.form.unit,'jin');assert.equal(writes(h).length,0);h.stop();
});

test('TC003 F02 explicit empty unit choice remains protected against voice fill',async()=>{
 const h=await start(),p=await h.page('pages/weight/add.js');pick(p,'lb');fill({text:'67.5',unit:'kg',date:day(0)});p.onShow();await h.H.tick(3);
 assert.equal(p.data.form.unit,'lb','explicit selection must remain protected; numeric/unit pair may only fill consistently');assert.equal(writes(h).length,0);
 // Architecture v2.1 clarification: protect the entire group, even if the candidate unit matches.
 assert.equal(p.valueDraft,'');assert.equal(p.data.form.text,'');assert.equal(p.data.canSave,false);h.stop();
});

test('TC003 AC11 unit switch cancel retains 135jin; confirm persists 135kg only after retry',async()=>{
 const h=await start(),p=await h.page('pages/weight/add.js');input(p,'135');p.onNoteInput({detail:{value:'keep'}});let modal;h.w.showModal=o=>modal=o;
 pick(p,'kg');assert.ok(modal);modal.success({confirm:false,cancel:true});p.onShow();await h.H.tick(2);assert.deepEqual([p.valueDraft,p.data.form.unit],['135','jin']);assert.equal(writes(h).length,0);
 pick(p,'kg');modal.success({confirm:true,cancel:false});p.onShow();await h.H.tick(2);assert.deepEqual([p.valueDraft,p.data.form.unit],['135','kg']);
 let hit=0;h.hook(e=>{if(e.type==='set'&&e.key===h.storage.LS_KEY){hit++;e.o.fail({errMsg:'synthetic quota'});return true;}});p.onSave();await h.H.tick(3);
 assert.equal(hit,1);assert.equal(p.data.saving,false);assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note],['135','kg','keep']);assert.equal(h.nav.length,0);assert.equal(h.core.getDB().weights.length,0);
 h.hook();p.onSave();await h.H.tick(3);const db=await cold(h);assert.equal(db.weights.length,1);assert.equal(db.weights[0].weightG,135000);
});

for(const source of ['', 'home','list','stats','edit'])test('TC007 source '+(source||'overview')+' cancel/child/save/new isolation',async()=>{
 const h=await start({weights:source==='edit'?[old()]:[]}),p=await h.page('pages/weight/add.js',source==='edit'?{id:'voice-old'}:{from:source});
 let notification;const origin={route:source==='edit'?'pages/weight/detail':'pages/'+(source||'overview'),scrollTop:219,window:'90',onRecordSaved:r=>notification=r};
 global.getCurrentPages=()=>[origin,p];const raw=h.raw();p.onOpenUnit();p.onCancel();assert.equal(p.data.unitOpen,false);assert.equal(h.nav.length,0);
 input(p,'136');p.onCancel();assert.equal(h.nav.at(-1).method,'navigateBack');assert.deepEqual(h.raw(),raw);assert.equal(writes(h).length,0);assert.equal(origin.scrollTop,219);assert.equal(origin.window,'90');
 // New instance after cancel proves cancelled draft cannot leak into new/edit entry.
 const fresh=await h.page('pages/weight/add.js',source==='edit'?{id:'voice-old'}:{from:source});global.getCurrentPages=()=>[origin,fresh];assert.equal(fresh.valueDraft,source==='edit'?'135':'');
 input(fresh,'136');fresh.onPickDate({detail:{value:day(2)}});fresh.onSave();await h.H.tick(3);
 assert.equal(h.nav.at(-1).method,source?'navigateBack':'redirectTo');if(!source)assert.equal(h.nav.at(-1).url,'/pages/weight/index');assert.equal(notification.id,h.core.getDB().weights[0].id);
 const record=h.core.getDB().weights[0];assert.equal(record.weightG,68000);assert.equal(record.date,day(2));
 if(source==='edit')for(const key of ['id','source','rawText','createdAt'])assert.equal(record[key],old()[key]);
 if(source==='edit')assert.equal(record.edited,true);
 const anew=await h.page('pages/weight/add.js');assert.equal(anew.editingId,'');assert.equal(anew.valueDraft,'');assert.equal(anew.data.form.note,'');assert.equal(anew.pendingVoice,null);assert.equal(anew.data.unitOpen,false);assert.equal(anew.data.form.date,day(0));
 assert.equal((await cold(h)).weights.length,1);
});

test('TC007 isolated overview cancel fallback has zero writes and reaches overview',async()=>{const h=await start(),p=await h.page('pages/weight/add.js');global.getCurrentPages=()=>[p];p.onCancel();assert.equal(h.nav.at(-1).url,'/pages/overview/index');assert.equal(writes(h).length,0);h.stop();});
