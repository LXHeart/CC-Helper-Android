const assert = require('node:assert/strict');
const path = require('node:path');
const root = process.cwd();
const todo = require(path.join(root,'miniprogram/utils/todo.js'));
const store = require(path.join(root,'miniprogram/utils/todo-store.js'));
const values = new Map(); let writes=0, callbacks=0, failNext=false;
const clone=v=>JSON.parse(JSON.stringify(v));
global.wx={getStorage:o=>setImmediate(()=>values.has(o.key)?o.success({data:clone(values.get(o.key))}):o.fail({errMsg:'absent'})),getStorageInfo:o=>setImmediate(()=>o.success({keys:[...values.keys()]})),setStorage:o=>{writes++;setImmediate(()=>{if(failNext){failNext=false;o.fail({errMsg:'controlled'});}else{values.set(o.key,clone(o.data));o.success({});}})},removeStorage:o=>setImmediate(()=>{values.delete(o.key);o.success({})})};
const task={id:'G1-B',title:'采购纸张',dueISO:null,repeat:'',note:'',done:false,source:'manual',createdAt:'2026-11-20T00:00:00.000Z'};
(async()=>{
for(const tasks of [[null],[task,null],['bad'],[{title:''}],[task,42]]){
 const raw={version:1,tasks,updatedAt:123};values.set(store.TODO_KEY,clone(raw));
 const n=writes; const state=await store.loadState(); assert.equal(state.state,'corrupted');assert.equal(state.envelope,null);
 for(let i=0;i<2;i++)assert.equal((await store.mutate(t=>{callbacks++;return t})).reason,'readFailed');
 assert.equal(writes,n);assert.deepEqual(values.get(store.TODO_KEY),raw);assert.throws(()=>todo.exportTasksPayload(tasks));
}
assert.equal(callbacks,0);
for(const raw of [[],[task],{version:1,tasks:[{...task,dueISO:''}],updatedAt:123},{version:1,tasks:[{title:' 无id兼容 ',repeat:'bad',dueISO:'bad'}]}]){
 values.set(store.TODO_KEY,clone(raw)); assert.equal((await store.loadState()).state,'ok');
}
values.delete(store.TODO_KEY);assert.equal((await store.loadState()).state,'empty');
assert.equal((await store.mutate(()=>[task])).ok,true);
failNext=true;assert.equal((await store.mutate(ts=>ts.map(t=>({...t,note:'must rollback'})))).ok,false);
assert.equal((await store.mutate(ts=>ts.map(t=>({...t,done:true})))).ok,true);
const cold=await store.loadState();assert.equal(cold.tasks[0].note,'');assert.equal(cold.tasks[0].done,true);
console.log(JSON.stringify({result:'PASS',negativeSources:5,compatibleSources:4,callbacksOnBroken:callbacks,asyncValueIsolated:true,failedWriteThenIndependentSuccess:true}));
})().catch(e=>{console.error(e);process.exitCode=1});
