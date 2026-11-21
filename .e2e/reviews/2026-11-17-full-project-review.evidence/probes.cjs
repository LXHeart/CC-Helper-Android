'use strict';
const path = require('node:path');
const root = process.env.CC_REVIEW_ROOT || path.resolve(__dirname, '../../..');
const H = require(path.join(root,'miniprogram/tests/_page-helpers.js'));
const core = require(path.join(root,'miniprogram/utils/core.js'));
const storage = require(path.join(root,'miniprogram/utils/storage.js'));
const todo = require(path.join(root,'miniprogram/utils/todo.js'));
const ts = require(path.join(root,'miniprogram/utils/todo-store.js'));
const ai = require(path.join(root,'miniprogram/utils/ai.js'));
function db(){ return H.baseDB({schemaVersion:5, weights:[], weightSettings:{unit:'kg'}, ledgerEntries:[]}); }
function task(id){ return todo.makeTask({id,title:id,dueISO:'2026-11-17',now:1}); }
function runtime(g={}){ const app={globalData:{ready:Promise.resolve({db:core.getDB()}),...g}};global.getApp=()=>app;return app; }
function log(id,evidence){console.log(JSON.stringify({id,...evidence}));}
async function main(){
 global.wx=H.makeWxStub();
 const original=db();original.items=[{id:'keep',name:'existing item'}];original.ledgerEntries=[{id:'old-ledger',amountFen:100,date:'2026-11-17'}];original.weights=[{id:'old-weight',weightG:60000,date:'2026-11-17'}];
 wx.store[storage.LS_KEY]=JSON.stringify(original);
 const read=wx.getStorage;let fault=true;
 wx.getStorage=o=>{if(o.key===storage.LS_KEY&&fault){fault=false;o.fail({errMsg:'getStorage:fail system error'});}else read(o);};
 let appDef;global.App=x=>appDef=x;require(path.join(root,'miniprogram/app.js'));global.getApp=()=>appDef;
 appDef.onLaunch();const result=await appDef.globalData.ready;await H.tick(3);
 const disk=JSON.parse(wx.store[storage.LS_KEY]);
 log('R1-main-read-failure',{initialItems:1,loadError:result.loadError||false,afterStartupItems:disk.items.length,afterStartupLedger:disk.ledgerEntries.length,afterStartupWeight:disk.weights.length,corrupted:result.corrupted});

 global.wx=H.makeWxStub();core.setDB(db());runtime();wx.store[ts.TODO_KEY]={version:1,tasks:[task('existing')],updatedAt:1};
 const read2=wx.getStorage;wx.getStorage=o=>o.key===ts.TODO_KEY?o.fail({errMsg:'getStorage:fail system error'}):read2(o);
 const change=await ts.mutate(tasks=>tasks.concat(task('new')));
 log('R1-todo-read-failure',{ok:change.ok,diskIds:wx.store[ts.TODO_KEY].tasks.map(x=>x.id)});

 global.wx=H.makeWxStub();core.setDB(db());runtime();wx.store[ts.TODO_KEY]={version:1,tasks:[task('existing')],updatedAt:1};
 const add=H.loadPage('pages/ledger/add.js');add.route='pages/ledger/add';add.onLoad({});await H.tick();
 add.onAmountInput({detail:{value:'123.45'}});add.onPickCategory({currentTarget:{dataset:{id:'food'}}});
 const settings=H.loadPage('pages/settings/index.js');settings.onLoad({focus:'todo'});await H.tick(2);global.getCurrentPages=()=>[add,settings];
 const before=add.data.form.amount;settings.onClearTodo();await H.tick(5);
 log('R2-todo-clear-cross-module',{beforeLedgerAmount:before,afterLedgerAmount:add.data.form.amount,todoRemoved:!wx.store[ts.TODO_KEY]});

 global.wx=H.makeWxStub();core.setDB(db());runtime();
 const add2=H.loadPage('pages/ledger/add.js');add2.route='pages/ledger/add';add2.onLoad({});await H.tick();add2.onAmountInput({detail:{value:'456.78'}});add2.onPickCategory({currentTarget:{dataset:{id:'food'}}});
 wx.store[storage.LS_KEY]=JSON.stringify(core.getDB());wx.store[ai.KEY_STORAGE]='sk-review-fixture';
 const remove=wx.removeStorage;wx.removeStorage=o=>o.key===ai.KEY_STORAGE?o.fail({errMsg:'removeStorage:fail system error'}):remove(o);
 const settings2=H.loadPage('pages/settings/index.js');settings2.onLoad({focus:'common'});await H.tick();global.getCurrentPages=()=>[add2,settings2];wx.navigateBack=()=>{};
 settings2.onClear();await H.tick(5);
 const partial={failures:settings2.data.clearFailures,afterClearCount:core.getDB().ledgerEntries.length,retainedDraft:add2.data.form.amount};
 add2.onSave();await H.tick(5);log('R3-partial-clear-stale-draft',{...partial,afterOldSave:core.getDB().ledgerEntries.length});

 global.wx=H.makeWxStub({gateWrites:true});core.setDB(db());runtime();wx.store[ts.TODO_KEY]={version:1,tasks:[task('A'),task('B')],updatedAt:1};
 const list=H.loadPage('pages/todo/index.js');list.onLoad();list.onShow();await H.tick();list.onToggle({currentTarget:{dataset:{id:'A'}}});await H.tick();
 const detail=H.loadPage('pages/todo/detail.js');detail.onLoad({id:'B'});await H.tick();detail.onComplete();await H.tick();
 const w1=wx.pending.writes.shift();wx.store[w1.key]=w1.data;w1.success({});await H.tick(3);
 const w2=wx.pending.writes.shift();wx.store[w2.key]=w2.data;w2.success({});await H.tick(3);
 log('R4-todo-stale-rmw',{finalTasks:wx.store[ts.TODO_KEY].tasks.map(t=>({id:t.id,done:t.done})),toasts:wx.pending.toasts});list.onUnload();
}
main().catch(e=>{console.error(e);process.exitCode=1;});
