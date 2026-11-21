'use strict';
// TC-review-008: actual App -> storage reader -> page render -> export.
// Expected invalid/valid fields come from architecture 3.6 and existing L1 contracts.
const test=require('node:test'),assert=require('node:assert/strict');
const {make}=require('./_review-a2-fixture.cjs');
const {fixture}=require('./_review-a1-fixture.cjs');
const day=()=>{const d=new Date();return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');};
const ledger=()=>({id:'qa-a3-ledger',type:'expense',date:day(),amountFen:12345});
const weight=()=>({id:'qa-a3-weight',date:day(),weightG:67500,unit:'kg',createdAt:1});
const valid=()=>fixture({analytics:false,ledgerEntries:[ledger()],weights:[weight()]});
const writes=h=>h.events.filter(e=>['set','setSync','remove','removeSync'].includes(e.type));
async function runBad(collection,bad,label){
 const h=make(),db=valid();db[collection]=bad;const raw=JSON.stringify(db);h.w.store[h.storage.LS_KEY]=raw;
 const result=await h.app.onLaunch(),p=await h.page('pages/overview/index.js');await h.H.tick(2);
 assert.equal(!!result.loadError,false,label+' should isolate the card, not the full page');
 assert.equal(p.data.ledgerError,collection==='ledgerEntries',label);assert.equal(p.data.weightError,collection==='weights',label);
 assert.equal(p.data.itemError,false);assert.equal(p.data.todoError,false);assert.equal(p.data[collection==='weights'?'weightValue':'ledgerExpense'],'');
 if(collection==='weights')assert.match(p.data.ledgerExpense,/123\.45/);else assert.equal(p.data.weightValue,'67.5');
 const out=await h.storage.exportBackup();assert.equal(out.ok,false);assert.equal(out.json,null,'no fake complete backup');assert.equal(writes(h).length,0);assert.equal(h.w.store[h.storage.LS_KEY],raw,'raw must remain byte-identical');
 if(Array.isArray(bad))assert.deepEqual(h.core.getDB()[collection],bad,'loader must not filter bad records');
 else{assert.equal(result.moduleErrors[collection],'invalidCollection');assert.equal(await h.storage.save(h.core.getDB()),false);assert.equal(writes(h).length,0);}
 // Recovery reads fresh bytes and same page retries, not merely memory re-render.
 const good=valid();h.w.store[h.storage.LS_KEY]=JSON.stringify(good);const reads=h.events.filter(e=>e.type==='get'&&e.key===h.storage.LS_KEY).length;
 await p.onRetry();assert.ok(h.events.filter(e=>e.type==='get'&&e.key===h.storage.LS_KEY).length>reads);
 assert.equal(p.data.ledgerError,false);assert.equal(p.data.weightError,false);assert.equal(p.data.weightValue,'67.5');assert.match(p.data.ledgerExpense,/123\.45/);
 assert.equal((await h.storage.exportBackup()).ok,true);assert.equal(writes(h).length,0);h.stop();
}
const cases=[
 ...[null,'12345',0,-1,1.5,1000000000,Number.MAX_SAFE_INTEGER+1].map(v=>['ledgerEntries',[{...ledger(),amountFen:v}],'amountFen='+v]),
 ...[{id:''},{id:'  '},{type:'other'},{date:'2026-02-30'},{date:null}].map(v=>['ledgerEntries',[{...ledger(),...v}],JSON.stringify(v)]),
 ['ledgerEntries',[null],'null item'],['ledgerEntries',{},'object collection'],['ledgerEntries',null,'null collection'],
 ...[null,'67500',9999,500001,67500.5,Number.MAX_SAFE_INTEGER+1].map(v=>['weights',[{...weight(),weightG:v}],'weightG='+v]),
 ...[{id:''},{id:'  '},{date:'2026-02-30'},{createdAt:null},{createdAt:'1'},{createdAt:-1},{createdAt:1.5},{unit:'stone'}].map(v=>['weights',[{...weight(),...v}],JSON.stringify(v)]),
 ['weights',[null],'null item'],['weights',{},'object collection'],['weights','broken','string collection']
];
for(const [c,bad,label] of cases)test('TC008 '+c+' '+label+' isolates raw/export and recovers via new read',()=>runBad(c,bad,label));

for(const mode of ['empty','integers','lower-bounds','upper-bounds','old-schema'])test('TC008 valid positive control '+mode,async()=>{
 const h=make(),db=valid();if(mode==='empty'){db.ledgerEntries=[];db.weights=[];}
 if(mode==='lower-bounds'){db.ledgerEntries[0].amountFen=1;db.weights[0].weightG=10000;db.weights[0].createdAt=0;}
 if(mode==='upper-bounds'){db.ledgerEntries[0].amountFen=999999999;db.weights[0].weightG=500000;}
 if(mode==='old-schema'){db.schemaVersion=2;delete db.ledgerEntries;delete db.weights;delete db.weightSettings;}
 const raw=JSON.stringify(db);h.w.store[h.storage.LS_KEY]=raw;await h.app.onLaunch();const p=await h.page('pages/overview/index.js');await h.H.tick(2);
 assert.equal(p.data.ledgerError,false);assert.equal(p.data.weightError,false);assert.equal(p.data.itemError,false);assert.equal(p.data.todoError,false);assert.equal((await h.storage.exportBackup()).ok,true);
 if(mode==='integers'){assert.match(p.data.ledgerExpense,/123\.45/);assert.equal(p.data.weightValue,'67.5');}
 if(mode==='lower-bounds'){assert.match(p.data.ledgerExpense,/0\.01/);assert.equal(p.data.weightValue,'10');}
 if(mode==='upper-bounds'){assert.match(p.data.ledgerExpense,/9999999\.99/);assert.equal(p.data.weightValue,'500');}
 assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(writes(h).length,0);h.stop();
});

test('TC008 existing key IO_ERROR stays page error until actual retry obtains valid bytes',async()=>{
 const h=make();h.w.store[h.storage.LS_KEY]=JSON.stringify(valid());let hits=0;
 h.hook(e=>{if(e.type==='get'&&e.key===h.storage.LS_KEY){hits++;e.o.fail({errMsg:'synthetic IO_ERROR'});return true;}});
 const r=await h.app.onLaunch(),p=await h.page('pages/overview/index.js');assert.equal(r.loadError,true);assert.equal(p.data.loadError,true);assert.ok(hits>0);assert.equal((await h.storage.exportBackup()).json,null);assert.equal(writes(h).length,0);
 h.hook();const n=h.events.length;await p.onRetry();assert.ok(h.events.slice(n).some(e=>e.type==='get'&&e.key===h.storage.LS_KEY));assert.equal(p.data.loadError,false);assert.equal(p.data.weightValue,'67.5');assert.match(p.data.ledgerExpense,/123\.45/);assert.equal(writes(h).length,0);h.stop();
});
