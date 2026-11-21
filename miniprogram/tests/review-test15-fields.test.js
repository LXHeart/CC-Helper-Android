'use strict';
// TEST15-FIELDS-FIX-01. Expected values: ledger F01-AC09/F02-AC10,
// weight F01-AC14/F02-AC17/19/22, finite contract v1.0 sections 2.2/2.3.
// Only asynchronous wx IO and absent canvas are controlled; page/commit logic is real.
const test=require('node:test'),assert=require('node:assert/strict');
const {harness,fixture,clone}=require('./_review-a1-fixture.cjs');
const tick=()=>new Promise(r=>setImmediate(r));
async function ready(p){for(let i=0;i<20&&p.data.loading;i++)await tick();assert.equal(p.data.loading,false,'page lifecycle settled');return p;}
const today=()=>{const d=new Date();return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');};
const L=(id,extra={})=>({id,type:'expense',amountFen:12345,categoryId:'food',date:today(),createdAt:1,source:'voice',rawText:'unchanged source',note:'original',edited:false,...extra});
const W=(id,extra={})=>({id,weightG:67500,unit:'jin',date:today(),createdAt:1,source:'voice',rawText:'unchanged source',note:'original',edited:false,...extra});
function setup(t){
 const h=harness();t.after(()=>h.stop());h.io=[];h.fail=0;h.nav=[];
 h.w.createSelectorQuery=()=>({in(){return this;},select(){return this;},fields(){return this;},boundingClientRect(){return this;},exec(cb){if(cb)cb([]);}});
 h.w.getStorage=o=>{h.io.push({op:'get',key:o.key});setImmediate(()=>Object.hasOwn(h.w.store,o.key)?o.success({data:clone(h.w.store[o.key])}):o.fail({errMsg:'absent'}));};
 h.w.getStorageInfo=o=>setImmediate(()=>o.success({keys:Object.keys(h.w.store)}));
 h.w.setStorage=o=>{const value=clone(o.data);h.io.push({op:'set',key:o.key});setImmediate(()=>{if(h.fail&&o.key===h.storage.LS_KEY){h.fail--;h.io.push({op:'failed',key:o.key});o.fail({errMsg:'TEST15 controlled failure'});}else{h.w.store[o.key]=value;o.success({});}});};
 for(const k of ['navigateBack','redirectTo','navigateTo','reLaunch'])h.w[k]=o=>h.nav.push({method:k,url:o&&o.url});
 h.drain=async()=>{await h.storage.commitInternal(()=>true);await tick();};
 h.rows=key=>JSON.parse(h.w.store[h.storage.LS_KEY])[key];
 h.unrelated=()=>h.storage.commit(()=>{h.core.getDB().threshold=15;return h.storage.save(h.core.getDB());});
 return h;
}
for(const mixed of [false,true])test('TF01 ledger bad amounts '+(mixed?'mixed':'single')+' error without fake summaries; healthy other module',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,weights:[W('healthy')]}));
 for(const value of ['bad',null,'',false,{},NaN,Infinity,1.5,0,1000000000]){
  h.core.getDB().ledgerEntries=[L('bad',{amountFen:value}),...(mixed?[L('good')]:[])];
  const before=clone(h.core.getDB().ledgerEntries);
  for(const name of ['index','stats','detail']){const p=await h.page('pages/ledger/'+name+'.js',{id:'bad'});assert.equal(p.data.loadError,true,name+' '+String(value));if(name==='index'){assert.equal(p.data.summary,null);assert.equal(p.data.monthCountText,'');assert.deepEqual(p.data.groups,[]);}}
  assert.deepEqual(clone(h.core.getDB().ledgerEntries),before);
 }
 assert.equal((await h.page('pages/weight/index.js')).data.loadError,false);
 assert.equal(h.io.filter(x=>x.op==='set').length,0);
});
test('TF02 reliable ledger numeric string gives module123.45 but strict overview/export refuse without rewriting',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,ledgerEntries:[L('string',{amountFen:'12345'})],weights:[W('ok')]}));const raw=h.w.store[h.storage.LS_KEY];
 const p=await h.page('pages/ledger/index.js');assert.equal(p.data.loadError,false);assert.equal(p.data.summary.expenseText,'123.45');
 const ov=await ready(await h.page('pages/overview/index.js'));assert.equal(ov.data.ledgerError,true);assert.equal(ov.data.weightError,false);
 const out=await h.storage.exportBackup();assert.equal(out.ok,false);assert.equal(out.json,null);assert.equal(h.w.store[h.storage.LS_KEY],raw);
});
test('TF02 ledger healthy integer bounds accepted, invalid sorting identity refused',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false}));
 for(const amountFen of [1,12345,999999999]){h.core.getDB().ledgerEntries=[L('ok',{amountFen})];assert.equal((await h.page('pages/ledger/index.js')).data.loadError,false);}
 for(const fields of [{createdAt:'bad'},{createdAt:-1},{createdAt:1.5},{id:''},{type:'invalid'}]){h.core.getDB().ledgerEntries=[L('bad',fields)];assert.equal((await h.page('pages/ledger/index.js')).data.loadError,true);}
});
test('TF03 both impossible dates bottom/current/history, excluded count and total; edit empty date and cancel zero writes',async t=>{
 const h=setup(t),rows=[L('unknown-a',{date:'not-a-date'}),L('normal'),L('unknown-b',{date:'2026-02-30'}),L('history',{date:'2025-10-01',amountFen:100})];
 await h.seed(fixture({analytics:false,ledgerEntries:rows}));const raw=h.w.store[h.storage.LS_KEY];
 const p=await h.page('pages/ledger/index.js');assert.equal(p.data.groups.at(-1).label,'日期未知');assert.deepEqual(p.data.groups.at(-1).items.map(x=>x.id).sort(),['unknown-a','unknown-b']);assert.equal(p.data.summary.expenseText,'123.45');assert.match(p.data.monthCountText,/1/);
 const stats=await h.page('pages/ledger/stats.js');stats.setData({monthKey:'2025-10'});stats.render();assert.equal(stats.data.unknownEntries.length,2);assert.equal(stats.data.summary.mainText,'¥1.00');
 for(const id of ['unknown-a','unknown-b']){const p=await h.page('pages/ledger/add.js',{id});assert.equal(p.data.form.date,'');assert.equal(p.data.canSave,false);p.onSave();await h.drain();p.goBack();}
 assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(h.io.filter(x=>x.op==='set').length,0);
});
for(const badDate of ['not-a-date','2026-02-30'])test('TF04 explicit date failure -> unrelated write -> cold preserves '+badDate,async t=>{
 const h=setup(t),rows=[L('target',{date:badDate}),L('side',{date:'not-a-date',rawText:'side metadata'})];await h.seed(fixture({analytics:false,ledgerEntries:rows}));
 const p=await h.page('pages/ledger/add.js',{id:'target'});p.onQuickDate({currentTarget:{dataset:{iso:today()}}});h.fail=1;p.onSave();await h.drain();
 assert.equal(h.io.filter(x=>x.op==='failed').length,1);assert.equal(p.data.saving,false);assert.equal(p.data.form.date,today());assert.deepEqual(h.core.getDB().ledgerEntries,rows);assert.deepEqual(h.rows('ledgerEntries'),rows);assert.equal(h.nav.length,0);
 assert.equal(await h.unrelated(),true);const cold=await h.cold();assert.equal(cold.main.db.threshold,15);assert.deepEqual(cold.main.db.ledgerEntries,rows);
});
for(const mode of ['metadata','deleted'])test('TF05 queued ledger edit uses latest target: '+mode,async t=>{
 const h=setup(t),rows=[L('target',{date:'not-a-date'}),L('side',{date:'2026-02-30'})];await h.seed(fixture({analytics:false,ledgerEntries:rows}));const p=await h.page('pages/ledger/add.js',{id:'target'});p.onQuickDate({currentTarget:{dataset:{iso:today()}}});
 const gate=h.hold(h.storage.LS_KEY),barrier=h.unrelated();await tick();assert.equal(gate.pending.length,1);const prior=h.storage.commit(()=>{if(mode==='metadata')h.core.getDB().ledgerEntries[0].rawText='new metadata';else h.core.getDB().ledgerEntries.splice(0,1);return h.storage.save(h.core.getDB());});p.onSave();gate.stop();gate.release();await barrier;await prior;await h.drain();
 const out=h.rows('ledgerEntries');if(mode==='deleted'){assert.deepEqual(out,[rows[1]]);assert.equal(p.data.saving,false);assert.equal(h.nav.length,0);}else{assert.deepEqual(out,[{...rows[0],date:today(),rawText:'new metadata',edited:true},rows[1]]);assert.equal(h.nav.length,1);}
});
test('TF06 ledger save/cancel routes overview, home, history, edit independently',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,ledgerEntries:[L('edit')]}));
 for(const route of ['pages/overview/index','pages/ledger/index','pages/ledger/stats']){const p=await h.page('pages/ledger/add.js');global.getCurrentPages=()=>[{route},p];p.backHome();assert.deepEqual(h.nav.pop(),route==='pages/ledger/index'?{method:'navigateBack',url:undefined}:{method:'redirectTo',url:'/pages/ledger/index'});p.goBack();assert.equal(h.nav.pop().method,'navigateBack');}
 const edit=await h.page('pages/ledger/add.js',{id:'edit'});global.getCurrentPages=()=>[{route:'pages/ledger/detail'},edit];edit.backHome();assert.equal(h.nav.pop().method,'navigateBack');
});
for(const badIndex of [0,1])test('TF07 weight bad '+(badIndex?'latest':'previous')+' rejects every consumer; same page retry reads130/-5',async t=>{
 const h=setup(t),good=[W('prev'),W('latest',{weightG:65000,createdAt:2})],bad=clone(good);bad[badIndex].weightG='bad';await h.seed(fixture({analytics:false,weights:bad,weightSettings:{unit:'jin'}}));const raw=h.w.store[h.storage.LS_KEY];let home;
 for(const name of ['index','list','stats','detail']){const p=await h.page('pages/weight/'+name+'.js',{id:bad[badIndex].id});assert.equal(p.data.loadError,true,name);if(name==='index'){home=p;assert.equal(p.data.card,null);}}
 assert.equal(h.w.store[h.storage.LS_KEY],raw);const db=JSON.parse(raw);db.weights=good;h.w.store[h.storage.LS_KEY]=JSON.stringify(db);const n=h.io.length;await home.onRetry();assert.equal(h.io.slice(n).filter(x=>x.op==='get'&&x.key===h.storage.LS_KEY).length,1);assert.equal(home.data.card.value,'130');assert.match(home.data.deltaText,/-5.*斤/);assert.equal(home.data.loadError,false);assert.equal(h.io.filter(x=>x.op==='set').length,0);
});
test('TF08 weight 0/1/multiple and kg/jin positive views, string MA7 numeric; strict overview/export unchanged',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,weightSettings:{unit:'jin'}}));let p=await h.page('pages/weight/index.js');assert.equal(p.data.empty,true);assert.equal(p.data.card,null);
 for(const [unit,value,delta] of [['jin','130',/-5.*斤/],['kg','65',/-2\.5.*公斤/]]){h.core.getDB().weightSettings.unit=unit;h.core.getDB().weights=[W('a')];p=await h.page('pages/weight/index.js');assert.equal(p.data.deltaText,'');h.core.getDB().weights.push(W('b',{weightG:65000,createdAt:2}));p.render();assert.equal(p.data.card.value,value);assert.match(p.data.deltaText,delta);}
 const rows=[W('a',{weightG:'67500'}),W('b',{weightG:'65000',createdAt:2})],db=fixture({analytics:false,weights:rows,weightSettings:{unit:'jin'}});h.w.store[h.storage.LS_KEY]=JSON.stringify(db);await h.app.reloadData({readOnly:true});p=await h.page('pages/weight/index.js');assert.equal(p.data.loadError,false);assert.equal(p.data.card.value,'130');assert.equal(require('../utils/weight.js').ma7(rows),66250);
 assert.equal((await ready(await h.page('pages/overview/index.js'))).data.weightError,true);assert.equal((await h.storage.exportBackup()).json,null);assert.deepEqual(h.rows('weights'),rows);
});
test('TF09 weight source routes return list/home/stats/edit; overview saves home and cancellation stays origin',async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,weights:[W('edit')]}));
 for(const from of ['', 'home','list','stats']){const p=await h.page('pages/weight/add.js',{from});global.getCurrentPages=()=>[{route:from?'pages/weight/'+from:'pages/overview/index'},p];p.goBackBySource();assert.equal(h.nav.pop().method,from?'navigateBack':'redirectTo');p.onCancel();assert.equal(h.nav.pop().method,'navigateBack');}
 const edit=await h.page('pages/weight/add.js',{id:'edit'});global.getCurrentPages=()=>[{route:'pages/weight/detail'},edit];edit.goBackBySource();assert.equal(h.nav.pop().method,'navigateBack');
});
for(const editing of [false,true])test('TF11 notes0/50/51/60 preserve fields, feedback and cancel zero write '+(editing?'edit':'new'),async t=>{
 const h=setup(t);await h.seed(fixture({analytics:false,weights:[W('edit')],weightSettings:{unit:'jin'}}));const raw=h.w.store[h.storage.LS_KEY],p=await h.page('pages/weight/add.js',editing?{id:'edit'}:{});p.onValueInput('135');const initial=clone(p.data.form);
 for(const n of [0,50,51,60]){const before=h.w.pending.toasts.length;const returned=p.onNoteInput({detail:{value:'字'.repeat(n)}});assert.equal(returned,'字'.repeat(Math.min(50,n)));assert.equal(p.data.form.note,returned);for(const key of ['text','unit','date'])assert.equal(p.data.form[key],initial[key]);assert.equal(h.w.pending.toasts.length-before,n>50?1:0);assert.equal(p.data.canSave,true);}
 p.onCancel();assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(h.io.filter(x=>x.op==='set').length,0);
});
test('TF12 weight edited note fail -> unrelated write -> cold keeps bad neighbor and metadata exact',async t=>{
 const h=setup(t),rows=[W('edit'),W('bad',{weightG:'bad',rawText:'bad neighbor'})];await h.seed(fixture({analytics:false,weights:rows}));const p=await h.page('pages/weight/add.js',{id:'edit'});p.onNoteInput({detail:{value:'改'.repeat(60)}});h.fail=1;p.onSave();await h.drain();assert.equal(h.io.filter(x=>x.op==='failed').length,1);assert.equal(p.data.saving,false);assert.equal(p.data.form.note,'改'.repeat(50));assert.equal(h.nav.length,0);assert.deepEqual(h.core.getDB().weights,rows);assert.equal(await h.unrelated(),true);assert.deepEqual((await h.cold()).main.db.weights,rows);
});
test('TF10/12 fail then retry same-id fifty note, then clear; unique record, latest metadata and neighbors survive cold',async t=>{
 const h=setup(t),rows=[W('edit'),W('side',{createdAt:2})];await h.seed(fixture({analytics:false,weights:rows}));const p=await h.page('pages/weight/add.js',{id:'edit'});p.onNoteInput({detail:{value:'改'.repeat(50)}});h.fail=1;p.onSave();await h.drain();assert.deepEqual(h.rows('weights'),rows);assert.equal(p.data.canSave,true);p.onSave();await h.drain();assert.deepEqual(h.rows('weights'),[{...rows[0],note:'改'.repeat(50),edited:true},rows[1]]);
 const clear=await h.page('pages/weight/add.js',{id:'edit'});clear.onNoteInput({detail:{value:''}});const gate=h.hold(h.storage.LS_KEY),prior=h.storage.commit(()=>{h.core.getDB().weights[0].rawText='latest metadata';return h.storage.save(h.core.getDB());});await tick();assert.equal(gate.pending.length,1);clear.onSave();gate.stop();gate.release();await prior;await h.drain();const expected=[{...rows[0],rawText:'latest metadata',note:'',edited:true},rows[1]];assert.deepEqual(h.rows('weights'),expected);assert.deepEqual((await h.cold()).main.db.weights,expected);
});
