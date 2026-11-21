'use strict';
// QA D-221 fixture: only external wx storage boundaries replaced; expected journal
// shape and recovered values are authored from model v2.0, not production helpers.
const assert=require('node:assert/strict');
const {harness,fixture,task,clone}=require('./_review-a1-fixture.cjs');
const own=(o,k)=>Object.prototype.hasOwnProperty.call(o,k);
const copy=x=>structuredClone(x);
const slots=['main','prefs','aiKey','todo','corrupted'];
function make(){
  const h=harness(),{w,storage:s}=h;
  const ai=require('../utils/ai.js');
  const keys=[s.LS_KEY,s.PREFS_KEY,ai.KEY_STORAGE,h.todo.TODO_KEY,s.CORRUPTED_KEY];
  const journal=s.CLEAR_UNDO_KEY,events=[];
  let hook=()=>false;
  function io(type,key,data,normal,o){
    events.push({type,key});
    if(!hook({type,key,data,o,normal}))normal();
  }
  w.getStorage=o=>io('get',o.key,undefined,()=>own(w.store,o.key)?o.success({data:copy(w.store[o.key])}):o.fail({errMsg:'synthetic absent'}),o);
  w.getStorageInfo=o=>io('info','',undefined,()=>o.success({keys:Object.keys(w.store)}),o);
  w.setStorage=o=>io('set',o.key,o.data,()=>{w.store[o.key]=copy(o.data);o.success({});},o);
  w.removeStorage=o=>io('remove',o.key,undefined,()=>{delete w.store[o.key];o.success({});},o);
  w.setStorageSync=(k,v)=>io('setSync',k,v,()=>{w.store[k]=copy(v);});
  w.removeStorageSync=k=>io('removeSync',k,undefined,()=>{delete w.store[k];});
  w.getStorageSync=k=>own(w.store,k)?copy(w.store[k]):'';
  w.getStorageInfoSync=()=>({keys:Object.keys(w.store)});
  h.ai=ai;h.keys=keys;h.journal=journal;h.events=events;h.hook=fn=>{hook=fn||(()=>false);};
  h.raw=()=>copy(w.store);
  h.journalOf=(state)=>JSON.stringify({version:1,kind:'clearAllUndo',operationId:'qa-independent-001',createdAt:1,entries:keys.map((key,i)=>own(state,key)?{slot:slots[i],present:true,value:copy(state[key])}:{slot:slots[i],present:false})});
  h.seedAll=async()=>{
    await h.seed(fixture({analytics:false,items:[{id:'expiry-1',name:'保留物品',cat:'c_food',prod:'2026-11-01',shelfVal:2,shelfUnit:'m',createdAt:1}],ledgerEntries:[{id:'ledger-1',type:'expense',date:'2026-11-17',amountFen:12345,category:'food',note:'合成账目',createdAt:1}],weights:[{id:'weight-1',date:'2026-11-17',weightG:67500,unit:'kg',createdAt:1}]}),[task('todo-1')]);
    w.store[s.PREFS_KEY]='{ "deviceId":"d-qa-a1", "everAdded":7, "favHintOff":true, "custom":"原始空格" }';
    w.store[ai.KEY_STORAGE]='sk-SYNTHETIC-QA-A2';w.store[s.CORRUPTED_KEY]='{synthetic damaged raw';
    s.setEverAdded(7);s.setFavHintOff(true);events.length=0;return h.raw();
  };
  h.assertBlocked=async()=>{
    const n=events.length;let applied=0;
    assert.equal(await s.commit(()=>{applied++;return s.save(h.core.getDB());}),false);
    assert.equal(await s.commitInternal(()=>{applied++;return s.save(h.core.getDB());}),false);
    assert.equal(await s.savePrefsQuiet({analytics:true}),false);
    assert.equal((await h.todo.mutate(a=>{applied++;return a.concat(task('forbidden'));})).ok,false);
    assert.equal(await h.todo.clear(),false);assert.equal(ai.setKey('sk-REJECTED').ok,false);assert.equal(ai.clearKey(),false);
    assert.equal((await s.clearAll()).ok,false);assert.equal((await s.exportBackup()).json,null);
    assert.equal(applied,0);assert.equal(events.slice(n).some(e=>['set','remove','setSync','removeSync'].includes(e.type)),false);
  };
  h.secondWrite=async()=>{
    assert.equal(await s.commit(()=>{h.core.getDB().dnd=true;return s.save(h.core.getDB(),true);}),true);
    assert.equal((await h.todo.mutate(a=>a.concat(task('new-valid')))).ok,true);
    const fresh=make();Object.assign(fresh.w.store,h.raw());assert.equal((await fresh.app.onLaunch()).writable,true);
    assert.equal(fresh.core.getDB().items[0].id,'expiry-1');assert.equal(fresh.core.getDB().ledgerEntries[0].amountFen,12345);assert.equal(fresh.core.getDB().weights[0].weightG,67500);
    assert.deepEqual((await fresh.todo.loadState()).tasks.map(x=>x.id),['todo-1','new-valid']);assert.equal(fresh.core.getDB().dnd,true);assert.equal(own(fresh.w.store,journal),false);
  };
  return h;
}
module.exports={make,own,copy,slots,task};
