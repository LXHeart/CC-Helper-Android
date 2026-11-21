'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const root=path.resolve(__dirname,'../../../../..');
const {make}=require(path.join(root,'miniprogram/tests/_review-a2-fixture.cjs'));
const {fixture}=require(path.join(root,'miniprogram/tests/_review-a1-fixture.cjs'));
const day=n=>{const d=new Date();d.setDate(d.getDate()-n);return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');};
let passed=0;const done=s=>{passed++;console.log('PASS '+s);};
async function start(){const h=make();await h.seed(fixture({analytics:false,weightSettings:{unit:'jin'}}));h.events.length=0;return {h,p:await h.page('pages/weight/add.js')};}
const pick=(p,key)=>p.onPickUnit({currentTarget:{dataset:{key}}});
const input=(p,value)=>p.onValueInput({detail:{value}});
const note=(p,value)=>p.onNoteInput({detail:{value}});
async function voice(h,p,data){require(path.join(root,'miniprogram/utils/weight-handoff.js')).setPending(data);p.onShow();await h.H.tick(3);}
const writes=h=>h.events.filter(e=>['set','setSync','remove','removeSync'].includes(e.type));
(async()=>{
 for(const chosen of ['jin','kg','lb'])for(const candidate of [chosen,chosen==='kg'?'lb':'kg']){
  const {h,p}=await start();pick(p,chosen);const raw=h.raw();await voice(h,p,{text:'67.5',unit:candidate,date:day(1),note:'independent voice note'});
  assert.deepEqual([p.valueDraft,p.data.form.text,p.data.form.unit,p.data.canSave],['','',chosen,false]);assert.equal(p.data.form.note,'independent voice note');assert.equal(p.data.form.date,day(1));assert.equal(p.noteTouched,false);assert.deepEqual(h.raw(),raw);p.onSave();await h.H.tick(2);assert.equal(writes(h).length,0);done('locked empty '+chosen+' + candidate '+candidate+' keeps entire group, independent fields fill');h.stop();
 }
 for(const value of ['','   ','manual note']){
  const {h,p}=await start();input(p,'135');note(p,'to clear');note(p,value);p.onPickDate({detail:{value:day(0)}});pick(p,'jin');
  const raw=h.raw(),changed=JSON.parse(h.w.store[h.storage.LS_KEY]);changed.weightSettings.unit='lb';h.w.store[h.storage.LS_KEY]=JSON.stringify(changed);await h.app.reloadData({readOnly:true});await voice(h,p,{text:'67.5',unit:'kg',note:'should not restore',date:day(1)});
  assert.deepEqual([p.valueDraft,p.data.form.unit,p.data.form.note,p.data.form.date],['135','jin',value,day(0)]);assert.equal(p.noteTouched,true);
  h.hook(e=>{if(e.type==='set'&&e.key===h.storage.LS_KEY){e.o.fail({errMsg:'synthetic quota'});return true;}});p.onSave();await h.H.tick(3);assert.equal(p.data.saving,false);assert.equal(p.noteTouched,true);assert.equal(p.data.form.note,value);assert.equal(h.core.getDB().weights.length,0);h.hook();await voice(h,p,{note:'retry replacement'});assert.equal(p.data.form.note,value);p.onSave();await h.H.tick(3);const cold=make();Object.assign(cold.w.store,h.raw());await cold.app.onLaunch();const rows=cold.core.getDB().weights;assert.equal(rows.length,1);assert.equal(rows[0].weightG,67500);assert.equal(rows[0].note,value);done('note '+JSON.stringify(value)+' survives reread/voice/save failure/retry + cold 67500g');h.stop();
 }
 {
  const {h,p}=await start();p.onToggleNote();p.onToggleNote();p.onOpenUnit();p.onCloseUnit();await voice(h,p,{text:'67.5',unit:'kg',note:'untouched accepted',date:day(1)});assert.equal(p.noteTouched,false);assert.equal(p.data.form.note,'untouched accepted');assert.equal(p.valueDraft,'67.5');assert.equal(p.data.form.unit,'kg');assert.equal(p.data.form.date,day(1));
  note(p,'');pick(p,'kg');p.invalidateSessionState();assert.equal(p.noteTouched,false);assert.equal(p.unitTouched,false);await voice(h,p,{text:'67.5',unit:'kg',note:'after invalidation',date:day(1)});assert.equal(p.data.form.note,'after invalidation');assert.equal(p.valueDraft,'67.5');const n=await h.page('pages/weight/add.js');assert.equal(n.noteTouched,false);assert.equal(n.unitTouched,false);await voice(h,n,{text:'67.5',unit:'kg',note:'new accepted'});assert.equal(n.data.form.note,'new accepted');assert.equal(n.valueDraft,'67.5');done('open/close creates no intent; success invalidation and new page reset flags');h.stop();
 }
 for(const candidate of [undefined,'','2026-02-30','9999-01-01']){
  const {h,p}=await start();await voice(h,p,{date:candidate});assert.equal(p.data.form.date,day(0));assert.equal(p.dateTouched,false);assert.equal(writes(h).length,0);done('missing/invalid/future candidate date preserves default '+String(candidate));h.stop();
 }
 for(const chosen of [day(0),day(2)]){
  const {h,p}=await start();p.onPickDate({detail:{value:chosen}});await voice(h,p,{date:day(1)});assert.equal(p.data.form.date,chosen);assert.equal(p.dateTouched,true);done('explicit date protected '+chosen);h.stop();
 }
 for(const payload of [{text:'9.999',unit:'kg'},{text:'oops',unit:'kg'},{text:'67.5',unit:'stone'},{text:'',unit:'kg'}]){
  const {h,p}=await start();await voice(h,p,payload);assert.equal(p.valueDraft,'');assert.equal(p.data.form.unit,'jin');assert.equal(p.data.canSave,false);done('invalid/missing candidate weight does not claim group '+JSON.stringify(payload));h.stop();
 }
 console.log(JSON.stringify({result:'PASS',scenarioGroups:passed,node:process.version}));
})().catch(e=>{console.error(e);process.exitCode=1;});
