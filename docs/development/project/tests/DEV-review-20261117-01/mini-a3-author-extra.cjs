'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const root=path.resolve(__dirname,'../../../../..');
const {harness,fixture}=require(path.join(root,'miniprogram/tests/_review-a1-fixture.cjs'));
(async()=>{
 const h=harness();await h.seed(fixture({weightSettings:{unit:'jin'}}));const p=await h.page('pages/weight/add.js');
 p.onValueInput({detail:{value:'135'}});let modal;
 h.w.showModal=o=>{modal=o;};p.onPickUnit({currentTarget:{dataset:{key:'kg'}}});modal.success({confirm:false});assert.equal(p.data.form.unit,'jin');assert.equal(p.valueDraft,'135');
 p.onPickUnit({currentTarget:{dataset:{key:'kg'}}});modal.success({confirm:true});h.core.getDB().weightSettings.unit='lb';p.onShow();await h.H.tick(2);assert.equal(p.data.form.unit,'kg');assert.equal(p.valueDraft,'135');console.log('PASS explicit unit cancel unchanged; confirmed reinterpretation survives onShow');
 const raw=h.w.store[h.storage.LS_KEY],realSet=h.w.setStorage;
 h.w.setStorage=o=>o.key===h.storage.LS_KEY?o.fail({errMsg:'synthetic write failure'}):realSet(o);
 p.onSave();await h.H.tick(3);assert.equal(p.data.saving,false);assert.equal(p.valueDraft,'135');assert.equal(p.data.form.unit,'kg');assert.equal(h.w.store[h.storage.LS_KEY],raw);assert.equal(h.core.getDB().weights.length,0);console.log('PASS save failure preserves paired draft and raw');
 h.w.setStorage=realSet;p.onSave();await h.H.tick(3);assert.equal((await h.cold()).main.db.weights[0].weightG,135000);console.log('PASS retry commits exactly one confirmed unit record');
 console.log(JSON.stringify({result:'PASS',scenarioGroups:3}));
})().catch(e=>{console.error(e);process.exitCode=1;});
