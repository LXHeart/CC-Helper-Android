'use strict';
const path=require('node:path'),root=process.env.CC_REVIEW_ROOT || path.resolve(__dirname, '../../..');const H=require(path.join(root,'miniprogram/tests/_page-helpers.js')),core=require(path.join(root,'miniprogram/utils/core.js')),storage=require(path.join(root,'miniprogram/utils/storage.js'));
async function main(){
 global.wx=H.makeWxStub();core.setDB(H.baseDB({schemaVersion:5,weights:[],weightSettings:{unit:'kg'},ledgerEntries:[{id:'A',type:'expense',amountFen:12300,categoryId:'food',date:'2026-11-17',source:'manual',createdAt:1}]}));wx.store[storage.LS_KEY]=JSON.stringify(core.getDB());const app={globalData:{ready:Promise.resolve({db:core.getDB()})}};global.getApp=()=>app;global.getCurrentPages=()=>[{},{}];
 const origSet=wx.setStorage;let fail=true;wx.setStorage=o=>{if(fail&&o.key===storage.LS_KEY){fail=false;o.fail({errMsg:'setStorage:fail quota exceeded'});}else origSet(o);};
 const p=H.loadPage('pages/ledger/detail.js');p.onLoad({id:'A'});await H.tick();p.onDelete();await H.tick(4);const afterFail={inMemory:core.getDB().ledgerEntries.length,onDisk:JSON.parse(wx.store[storage.LS_KEY]).ledgerEntries.length};
 await storage.commit(()=>{const d=core.getDB();d.dnd=true;return storage.save(d);});console.log(JSON.stringify({id:'R15-ledger-failed-delete',afterFail,afterUnrelatedSave:JSON.parse(wx.store[storage.LS_KEY]).ledgerEntries.length,toasts:wx.pending.toasts}));
}
main().catch(e=>{console.error(e);process.exitCode=1});
