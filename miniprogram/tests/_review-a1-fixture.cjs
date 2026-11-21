'use strict';
// Only external wx IO is replaced. All business/queue/read qualification code is real.
const path = require('node:path');
const assert = require('node:assert/strict');
const mini = path.resolve(__dirname, '..');
const clone = x => x === undefined ? undefined : JSON.parse(JSON.stringify(x));
function task(id, extra={}) {
  return {id,title:id,dueISO:new Date().toLocaleDateString('en-CA'),repeat:'',note:'',done:false,source:'manual',createdAt:1,...extra};
}
function fixture(extra={}) {
  return {schemaVersion:5,threshold:7,notify:true,dnd:false,analytics:true,continuousMode:false,
    categories:[{id:'c_food',name:'食品',def:true,order:1}],items:[],weights:[],weightSettings:{unit:'kg'},
    ledgerEntries:[],lastCategory:null,lastShelfByCat:{},deviceId:'d-qa-a1',...extra};
}
function harness() {
  for(const k of Object.keys(require.cache)) if(k.startsWith(path.join(mini,'utils')+path.sep) || k===path.join(__dirname,'_page-helpers.js') || k===path.join(mini,'app.js')) delete require.cache[k];
  const H=require('./_page-helpers.js');
  const core=require('../utils/core.js'), storage=require('../utils/storage.js'), todo=require('../utils/todo-store.js');
  const w=H.makeWxStub(); const calls={reads:[],infos:0,writes:[],removes:[],syncWrites:[]};
  w.getStorage=o=>{calls.reads.push(o.key); if(!Object.hasOwn(w.store,o.key)) return o.fail({errMsg:'synthetic read failure'}); o.success({data:clone(w.store[o.key])});};
  w.getStorageInfo=o=>{calls.infos++;o.success({keys:Object.keys(w.store)});};
  w.setStorage=o=>{calls.writes.push(o.key);w.store[o.key]=clone(o.data);o.success({});};
  w.setStorageSync=(k,v)=>{calls.syncWrites.push(k);w.store[k]=clone(v);};
  w.removeStorage=o=>{calls.removes.push(o.key);delete w.store[o.key];o.success({});};
  w.navigateBack=()=>{};w.redirectTo=()=>{};w.navigateTo=()=>{};w.reLaunch=()=>{};w.nextTick=f=>f();
  global.wx=w;global.getCurrentPages=()=>[{}];
  let app;global.App=x=>app=x;require('../app.js');global.getApp=()=>app;
  const pages=[];
  async function seed(db=fixture(), tasks) {
    w.store[storage.LS_KEY]=JSON.stringify(db);
    if(tasks) w.store[todo.TODO_KEY]={version:1,tasks:clone(tasks),updatedAt:1};
    const r=await app.onLaunch();assert.equal(r.writable,true);return r;
  }
  async function page(name,query={}) {
    const p=H.loadPage(name);p.route=name.replace(/\.js$/,'');pages.push(p);
    if(p.onLoad)p.onLoad(query);if(p.onShow)p.onShow();await H.tick(2);return p;
  }
  function hold(key) {
    const original=w.setStorage;const pending=[];let enabled=true;
    w.setStorage=o=>{if(enabled&&o.key===key){pending.push(o);return;}original(o);};
    return {pending,release(ok=true){assert.equal(pending.length,1,'exactly one write at barrier');const o=pending.shift();if(ok)original(o);else o.fail({errMsg:'synthetic quota failure'});},stop(){enabled=false;}};
  }
  async function cold() {
    for(const rel of ['storage.js','core.js','todo-store.js','storage-runtime.js']) delete require.cache[require.resolve('../utils/'+rel)];
    const s=require('../utils/storage.js'),ts=require('../utils/todo-store.js');
    return {main:await s.load(),todo:await ts.loadState()};
  }
  function stop(){for(const p of pages)if(p.onUnload)p.onUnload();}
  return {H,core,storage,todo,w,calls,app,seed,page,hold,cold,stop};
}
module.exports={harness,fixture,task,clone};
