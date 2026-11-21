'use strict';
// A3-02 formal oracles: architecture v2.1 3.5 / architecture-A3-clarification,
// F02:82 and F03 B9. Real reader, Page producer/consumer and complete onShow+ready.
const test=require('node:test'),assert=require('node:assert/strict');
const {make}=require('./_review-a2-fixture.cjs');
const {fixture}=require('./_review-a1-fixture.cjs');
const date=n=>{const d=new Date();d.setDate(d.getDate()-n);return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');};
const choose=(p,key)=>p.onPickUnit({currentTarget:{dataset:{key}}});
const note=(p,value)=>p.onNoteInput({detail:{value}});
const writes=h=>h.events.filter(e=>['set','setSync','remove','removeSync'].includes(e.type));
async function setup(t,unit='jin'){
 const h=make();await h.seed(fixture({analytics:false,weightSettings:{unit}}));t.after(()=>h.stop());
 h.nav=[];for(const method of ['navigateBack','navigateTo','redirectTo'])h.w[method]=o=>h.nav.push({method,url:o&&o.url});
 const p=await h.page('pages/weight/add.js');global.getCurrentPages=()=>[p];h.events.length=0;return {h,p};
}
async function consume(h,p,payload){require('../utils/weight-handoff.js').setPending(payload);p.onShow();await h.H.tick(3);p.onShow();await h.H.tick(2);assert.equal(require('../utils/weight-handoff.js').hasPending(),false);}
// Actual voice onConfirm is the handoff producer. finishSettle supplies a synthetic
// recognized candidate, not a real ASR result; no app method is replaced.
async function confirm(h,p,over={}){
 const v=await h.page('pages/weight/voice.js',{from:'add'});global.getCurrentPages=()=>[p,v];
 v.finishSettle({result:'ok',weightG:67500,storeValue:67.5,heardUnit:'kg',heardValue:67.5,dateISO:date(1),note:'candidate note',dropped:[],...over},'QA synthetic');
 const n=writes(h).length;v.onConfirm();assert.equal(h.nav.at(-1).method,'navigateBack');assert.equal(writes(h).length,n,'from=add confirmation itself cannot persist');
 global.getCurrentPages=()=>[p];p.onShow();await h.H.tick(3);p.onShow();await h.H.tick(2);return v;
}
async function reread(h,p,unit='lb'){const db=JSON.parse(h.w.store[h.storage.LS_KEY]);db.weightSettings.unit=unit;h.w.store[h.storage.LS_KEY]=JSON.stringify(db);await h.app.reloadData({readOnly:true});p.onShow();await h.H.tick(3);}
async function cold(h){const raw=h.raw(),fresh=make();Object.assign(fresh.w.store,raw);await fresh.app.onLaunch();return fresh.core.getDB();}

for(const chosen of ['kg','jin','lb'])for(const matching of [true,false])test(`TC003-02 explicit ${chosen} candidate ${matching?'same':'different'} locks empty whole group`,async t=>{
 const {h,p}=await setup(t,chosen);choose(p,chosen);assert.equal(p.unitTouched,true,'clicking current unit establishes intent');
 await reread(h,p,chosen==='lb'?'jin':'lb');
 const other=chosen==='kg'?'jin':'kg';await consume(h,p,{text:matching?(chosen==='jin'?'135':chosen==='lb'?'148':'67.5'):'67.5',unit:matching?chosen:other,date:date(1),note:'independent note'});
 assert.deepEqual([p.valueDraft,p.data.form.text,p.data.form.unit,p.data.canSave],['','',chosen,false]);assert.equal(p.data.form.date,date(1));assert.equal(p.data.form.note,'independent note');
 p.onSave();await h.H.tick(2);assert.equal(h.core.getDB().weights.length,0);assert.equal(writes(h).length,0);
});

for(const mode of ['cleared','whitespace','existing','untouched'])test('TC003-02 note '+mode+' survives real confirm, setting return, retry and cold saved record',async t=>{
 const {h,p}=await setup(t);let expected='candidate note';
 if(mode==='cleared'){note(p,'old user note');note(p,'');expected='';}
 if(mode==='whitespace'){note(p,'old user note');note(p,'   ');expected='   ';}
 if(mode==='existing'){note(p,'user note');expected='user note';}
 p.onToggleNote();p.onToggleNote();assert.equal(p.noteTouched,mode!=='untouched');
 await confirm(h,p);assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note],['67.5','kg',expected]);assert.equal(p.noteTouched,mode!=='untouched');assert.equal(writes(h).length,0);
 await reread(h,p);await confirm(h,p,{note:'second candidate',dateISO:date(0)});assert.equal(p.data.form.note,expected);
 let hits=0;h.hook(e=>{if(e.type==='set'&&e.key===h.storage.LS_KEY){hits++;e.o.fail({errMsg:'synthetic quota'});return true;}});const navs=h.nav.length;p.onSave();await h.H.tick(3);
 assert.equal(hits,1,'actual commit fault reached');assert.equal(p.data.saving,false);assert.equal(h.nav.length,navs);assert.equal(p.data.form.note,expected);assert.equal(p.noteTouched,mode!=='untouched');assert.equal(h.core.getDB().weights.length,0);
 h.hook();await confirm(h,p,{note:'retry candidate'});assert.equal(p.data.form.note,expected);p.onSave();await h.H.tick(3);
 const db=await cold(h);assert.equal(db.weights.length,1);assert.equal(db.weights[0].weightG,67500);assert.equal(db.weights[0].note,expected);assert.equal(db.weights[0].source,'voice');
});

test('TC003-02 unit layer and note toggles without selection/input leave fill eligibility',async t=>{
 const {h,p}=await setup(t);p.onOpenUnit();p.onCloseUnit();p.onToggleNote();p.onToggleNote();assert.equal(p.unitTouched,false);assert.equal(p.noteTouched,false);
 await confirm(h,p);assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note,p.data.canSave],['67.5','kg','candidate note',true]);assert.equal(p.noteTouched,false);assert.equal(writes(h).length,0);
});

test('TC003-02 truly new form restores eligibility after cancelled intent-protected form',async t=>{
 const {h,p}=await setup(t);choose(p,'lb');note(p,'');p.onPickDate({detail:{value:date(0)}});p.onCancel();
 const next=await h.page('pages/weight/add.js');assert.deepEqual([next.unitTouched,next.noteTouched,next.dateTouched],[false,false,false]);assert.equal(next.valueDraft,'');
 await confirm(h,next);assert.deepEqual([next.valueDraft,next.data.form.unit,next.data.form.note,next.data.form.date],['67.5','kg','candidate note',date(1)]);assert.equal(writes(h).length,0);
});

for(const outcome of ['cancel','fail','success'])test('TC003-02 full-clear '+outcome+' only success resets intent via production invalidation',async t=>{
 const {h,p}=await setup(t);choose(p,'lb');note(p,'');p.onPickDate({detail:{value:date(0)}});
 const settings=await h.page('pages/settings/index.js');global.getCurrentPages=()=>[p,settings];let modal;h.w.showModal=o=>modal=o;let faults=0;
 if(outcome==='fail')h.hook(e=>{if(e.type==='remove'&&e.key===h.keys[0]){faults++;e.o.fail({errMsg:'synthetic remove failure'});return true;}});
 const before=h.raw();settings.onClear();assert.ok(modal);assert.deepEqual([p.unitTouched,p.noteTouched,p.dateTouched],[true,true,true]);modal.success({confirm:outcome!=='cancel',cancel:outcome==='cancel'});await h.H.tick(4);
 if(outcome==='success'){assert.deepEqual([p.unitTouched,p.noteTouched,p.dateTouched],[false,false,false]);assert.equal(p.data.form.note,'');assert.equal(p.valueDraft,'');assert.ok(settings.data.clearDone);}
 else{assert.deepEqual([p.unitTouched,p.noteTouched,p.dateTouched],[true,true,true]);assert.deepEqual(h.raw(),before);if(outcome==='fail')assert.equal(faults,1);else assert.equal(writes(h).length,0);}
 h.hook();const n=writes(h).length;await confirm(h,p);assert.equal(writes(h).length,n);
 if(outcome==='success')assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note],['67.5','kg','candidate note']);
 else assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note,p.data.canSave],['','lb','',false]);
});

test('TC003-02 unrelated successful todo clear cannot reset weight intent',async t=>{
 const {h,p}=await setup(t);choose(p,'lb');note(p,' ');global.getCurrentPages=()=>[p];assert.equal(await h.todo.clear(),true);assert.equal(p.noteTouched,true);assert.equal(p.unitTouched,true);
 await confirm(h,p);assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note],['','lb',' ']);
});

for(const mode of ['default-valid','missing','invalid','future','explicit-today','explicit-history','invalid-selection','protected-then-invalid'])test('TC003-02 date '+mode+' respects independent selection eligibility',async t=>{
 const {h,p}=await setup(t);let expected=date(1),candidate=date(1);
 if(mode==='missing')candidate=undefined;
 if(mode==='invalid')candidate='2026-02-30';
 if(mode==='future')candidate=date(-1);
 if(['missing','invalid','future'].includes(mode)){await consume(h,p,{date:date(2)});expected=date(2);assert.equal(p.dateTouched,false);}
 if(mode==='explicit-today'){p.onPickDate({detail:{value:date(0)}});expected=date(0);}
 if(mode==='explicit-history'){p.onQuickDate({currentTarget:{dataset:{iso:date(3)}}});expected=date(3);}
 if(mode==='invalid-selection'){p.onPickDate({detail:{value:'2026-02-30'}});assert.equal(p.dateTouched,false);}
 if(mode==='protected-then-invalid'){p.onPickDate({detail:{value:date(3)}});p.onPickDate({detail:{value:'2026-02-30'}});expected=date(3);assert.equal(p.dateTouched,true);}
 await consume(h,p,{text:'67.5',unit:'kg',date:candidate,note:'other field'});assert.equal(p.data.form.date,expected);assert.equal(p.data.form.note,'other field');assert.equal(p.valueDraft,'67.5');assert.equal(writes(h).length,0);
});

for(const [label,text,unit] of [['missing',undefined,'kg'],['invalid','oops','kg'],['raw-below-min','9.999','kg'],['unknown-unit','67.5','stone']])test('TC003-02 invalid candidate group '+label+' does not acquire intent or clear independent fields',async t=>{
 const {h,p}=await setup(t);await consume(h,p,{text,unit,date:date(1),note:'independent'});assert.deepEqual([p.valueDraft,p.data.form.unit,p.unitTouched,p.data.canSave],['','jin',false,false]);assert.equal(p.data.form.note,'independent');assert.equal(p.data.form.date,date(1));assert.equal(writes(h).length,0);
 await consume(h,p,{text:'67.5',unit:'kg',date:date(0)});assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.canSave],['67.5','kg',true]);
});
