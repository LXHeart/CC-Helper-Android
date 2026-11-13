'use strict';
// Independent impact branches. Reuse our own frozen round1 harness, not author cases.
const fs=require('fs'),path=require('path'),assert=require('node:assert/strict'),vm=require('vm'),crypto=require('crypto');
const previous=fs.readFileSync(path.join(__dirname,'2026-11-06-navigation-settings-expiry-round-1-check.js'),'utf8');
const prelude=previous.slice(0,previous.indexOf("console.log('Reviewer /"));
const {check,results,source}=new Function('require','__dirname',prelude+'\nreturn {check,results,source};')(require,__dirname);
console.log('Round2 independent impact / source SHA256 '+crypto.createHash('sha256').update(source).digest('hex'));
check('B01 shared config then clear across source modules',({c,g,l,t,w,hit,input,vp,expiry})=>{
 expiry();c.__MODULE_SETTINGS__.enter('expiry');input('#aiKeyInput','sk-round2-independent-dummy');hit('[data-act=ai-key-save]',vp);assert.equal(l.S.aiKey,true);assert.equal(w.S.aiKeyReady,true);assert.notEqual(w.S.view,'voice');
 hit('[data-act=back]',vp);c.__MERGE_NAV__.exit();t.S.view='list';t.render();c.__MERGE_NAV__.show('todo');t.openSettings();hit('[data-act=ai-key-clear]',vp);assert.equal(g.UI.aiKey,'');assert.equal(l.S.aiKey,false);assert.equal(w.S.aiKeyReady,false);hit('[data-act=back]',vp);assert.equal(c.__MERGE_NAV__.current(),'todo');c.__MERGE_NAV__.exit();hit('[data-act=overview-view][data-target-module=ledger]',vp);assert.equal(l.S.aiKey,false);assert.ok(l.VP.querySelector('[data-act=go-key-settings]'));
});
check('B02 todo configure from voice preserves draft and does not record',({c,g,t,hit,input,vp,doc})=>{
 c.__MERGE_NAV__.show('todo');t.openAdd();t.S.draft.title='只保留草稿';t.openVoice();assert.equal(t.S.view,'voice');assert.ok(doc.querySelector('#pg-todo [onclick="__M_TODO__.startRec()"]').disabled);hit('[onclick="__MODULE_SETTINGS__.enter(\'todo\',\'ai\')"]');input('#aiKeyInput','sk-round2-independent-dummy');hit('[data-act=ai-key-save]',vp);hit('[data-act=back]',vp);assert.equal(t.S.view,'voice');assert.equal(t.S.voice.step,'idle');assert.equal(t.S.draft.title,'只保留草稿');t.cancelVoice();assert.equal(t.S.view,'add');assert.equal(t.S.draft.title,'只保留草稿');
});
check('B03 all valid empty modules export full envelope',({c,g,l,t,w,hit,vp,expiry,downloads})=>{
 expiry();l.S.entries=[];t.S.tasks=[];w.S.records=[];c.__MODULE_SETTINGS__.enter('expiry');hit('[data-act=export]',vp);assert.equal(downloads.length,1);const d=JSON.parse(downloads[0]);assert.equal(Object.keys(d).length,12);for(const k of ['items','ledgerEntries','weights'])assert.deepEqual(d[k],[]);assert.deepEqual(d.todo.tasks,[]);for(const k of ['aiKey','deviceId','defaultTool'])assert.equal(d[k],undefined);
});
check('B04 missing module and read failures block until restored',({c,g,l,w,hit,vp,expiry,downloads})=>{
 expiry();c.__MODULE_SETTINGS__.enter('expiry');const saved=c.__M_LEDGER__;c.__M_LEDGER__=undefined;assert.equal(vm.runInContext('window.__M_LEDGER__',c),undefined,'missing-module fixture must be visible inside product VM');hit('[data-act=export]',vp);assert.equal(downloads.length,0);assert.match(g.UI.settingsComplete,/记账.*未导出/);c.__M_LEDGER__=saved;
 w.S.fault=true;hit('[data-act=export]',vp);assert.equal(downloads.length,0);assert.match(g.UI.settingsComplete,/体重.*未导出/);w.S.fault=false;
 vm.runInContext('EXPIRY_READ_FAILURE=true',c);hit('[data-act=export]',vp);assert.equal(downloads.length,0);assert.match(g.UI.settingsComplete,/物品.*未导出/);vm.runInContext('EXPIRY_READ_FAILURE=false',c);hit('[data-act=export]',vp);assert.equal(downloads.length,1);
});
check('B05 todo read failure after preview prevents copy',({c,t,g,hit,vp,doc})=>{
 let writes=0;Object.defineProperty(c.navigator,'clipboard',{value:{writeText(){writes++;return Promise.resolve();}},configurable:true});c.__MODULE_SETTINGS__.enter('todo');c.__MODULE_SETTINGS__.openTodoExport();assert.ok(doc.querySelector('#moduleTodoJSON'));t.S.readFailure=true;c.__MODULE_SETTINGS__.copyTodo();assert.equal(writes,0);assert.match(g.UI.settingsComplete,/待办.*未导出/);assert.equal(doc.querySelector('#mask').classList.contains('open'),false);
});
check('B06 height survives key save and failure but ends with center session',({c,w,hit,input,vp})=>{
 w.S.settings.heightCm=170;w.S.view='stats';w.S.statsRange=90;w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});w.openSettings();c.__MODULE_SETTINGS__.openBusiness('weight');input('#weight-height','175');w.backSettings();input('#aiKeyInput','sk-round2-independent-dummy');hit('[data-act=ai-key-save]',vp);c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(String(w.S.heightDraft),'175');w.S.failNextWrite=true;w.saveHeight();assert.equal(w.S.settings.heightCm,170);assert.equal(String(w.S.heightDraft),'175');w.backSettings();c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(String(w.S.heightDraft),'175');w.backSettings();hit('[data-act=back]',vp);assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,90);w.openSettings();c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(String(w.S.heightDraft),'170');
});
check('B07 category delete failure preserves then success disables source form',({c,g,hit,vp,expiry,fillItem,failStore})=>{
 expiry();g.DB.categories.push({id:'round2-cat',name:'临时分类',def:false,order:9});g.render();hit('[data-page=add]');fillItem('仍保名称');g.UI.form.cat='round2-cat';g.render();hit('[data-page=settings]',vp);hit('[data-page=categories]',vp);const restore=failStore();hit('[data-act=del-cat][data-id=round2-cat]',vp);restore();assert.equal(g.UI.form.cat,'round2-cat');assert.ok(g.DB.categories.some(x=>x.id==='round2-cat'));hit('[data-act=del-cat][data-id=round2-cat]',vp);assert.equal(g.UI.form.cat,'');hit('[data-act=back]',vp);hit('[data-act=back]',vp);assert.equal(g.UI.form.name,'仍保名称');assert.equal(g.UI.form.directExpiry,'2026-11-07');assert.equal(vp.querySelector('[data-act=save]').disabled,true);assert.match(vp.textContent,/原分类已删除，请重新选择/);
});
check('B08 overview continuous completion defaults list after prior filter',({g,hit,vp,expiry,fillItem})=>{
 expiry();g.UI.catFilter=g.DB.categories[1].id;g.UI.statusFilter='expired';g.UI.showHandled=true;g.DB.continuousMode=true;g.render();hit('[data-act=back]',vp);hit('[data-act=quick-add]',vp);fillItem('总览连续物品');hit('[data-act=save]',vp);assert.equal(g.UI.page,'add');for(const k of ['name','prod','shelfVal','openDate','openVal','directExpiry'])assert.equal(g.UI.form[k],'');hit('[data-act=finish-batch]',vp);assert.equal(g.UI.catFilter,'all');assert.equal(g.UI.statusFilter,'all');assert.equal(g.UI.showHandled,false);assert.equal(g.UI.page,'home');
});
check('B09 module continuous completion retains its filter',({g,hit,vp,expiry,fillItem})=>{
 expiry();const cat=g.DB.categories[1].id;g.UI.catFilter=cat;g.UI.statusFilter='expired';g.UI.showHandled=true;g.DB.continuousMode=true;g.render();hit('[data-page=add]');fillItem('模块连续物品');hit('[data-act=save]',vp);hit('[data-act=finish-batch]',vp);assert.equal(g.UI.catFilter,cat);assert.equal(g.UI.statusFilter,'expired');assert.equal(g.UI.showHandled,true);assert.equal(g.UI.page,'home');
});
check('B10 reminder feedback on off across expiry states',({g,hit,vp,doc,expiry,fillItem})=>{
 for(const notify of [true,false])for(const [date,kind]of [['2026-11-05','expired'],['2026-11-06','expiring'],['2027-01-01','normal']]){expiry();g.DB.notify=notify;g.render();hit('[data-page=add]');fillItem('通知状态'+notify+kind);g.UI.form.directExpiry=date;g.render();hit('[data-act=save]',vp);const text=doc.querySelector('#toast').textContent;if(kind==='expired')assert.match(text,/已过期/);else if(notify&&kind==='expiring')assert.match(text,/已加入提醒/);else assert.doesNotMatch(text,/已加入提醒/);assert.equal(g.DB.items.length,1);}
});
console.log(JSON.stringify({kind:'ISOLATED_ONLY',passed:results.filter(x=>x.status==='PASS').length,failed:results.filter(x=>x.status==='FAIL').length,results},null,2));process.exitCode=results.some(x=>x.status==='FAIL')?1:0;
