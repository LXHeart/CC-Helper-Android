'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const root=path.resolve(__dirname,'../../../../..');
const {harness,fixture}=require(path.join(root,'miniprogram/tests/_review-a1-fixture.cjs'));
(async()=>{
 const h=harness();h.H.resetModules();const before=h.storage.getReadState();assert.equal(before.writable,false);
 const track=require(path.join(root,'miniprogram/utils/track.js'));assert.equal(track.track('voice_result',{result:'empty',text_len:0}),false);assert.equal(h.w.pending.events.length,0);
 const page=h.H.openAddPage(h.w);page.data.form=Object.assign({},h.core.blankForm(),{cat:'c_food',name:'synthetic',directExpiry:'2026-12-01'});page.onSave();await h.H.tick(3);assert.equal(h.calls.writes.length,0);assert.equal(h.core.getDB().items.length,0);
 const r=await h.H.loadStoredDB(h.w,h.core.getDB());assert.equal(r.writable,true);assert.equal(track.track('voice_result',{result:'empty',text_len:0}),true);assert.equal(h.w.pending.events.filter(x=>x.name==='voice_result').length,1);
 page.onSave();await h.H.tick(3);assert.equal(h.core.getDB().items.length,1);console.log(JSON.stringify({case:'read-qualification',before,after:h.storage.getReadState(),beforeWrites:0,afterMainWrites:h.calls.writes.filter(k=>k===h.storage.LS_KEY).length,afterItems:h.core.getDB().items.length,reportEvents:1}));h.stop();
 const x=harness();const db=fixture({items:[{id:'item-old',name:'old'}],ledgerEntries:[{id:'ledger-old',amountFen:12300}],weights:[{id:'weight-old',weightG:67500}]});await x.seed(db);
 let todoReads=0;const read=x.w.getStorage;x.w.getStorage=o=>{if(o.key===x.todo.TODO_KEY)todoReads++;read(o);};const bad=await x.storage.exportBackup();assert.equal(bad.ok,false);assert.equal(todoReads,0,'invalid main record prevents reaching todo IO fault');
 db.ledgerEntries[0]={...db.ledgerEntries[0],type:'expense',date:'2026-11-01'};db.weights[0]={...db.weights[0],date:'2026-11-01',unit:'kg',createdAt:1};x.w.store[x.storage.LS_KEY]=JSON.stringify(db);await x.app.reloadData({readOnly:true});const good=await x.storage.exportBackup();assert.equal(good.ok,true);assert.equal(todoReads,1);assert.equal(Object.keys(JSON.parse(good.json)).length,12);
 console.log(JSON.stringify({case:'invalid-positive-export-fixture',originalResult:bad.reason,originalTodoReads:0,repairedResult:good.ok,repairedTodoReads:todoReads,envelopeKeys:12,recordsKept:{amountFen:12300,weightG:67500}}));x.stop();
})().catch(e=>{console.error(e);process.exitCode=1;});
