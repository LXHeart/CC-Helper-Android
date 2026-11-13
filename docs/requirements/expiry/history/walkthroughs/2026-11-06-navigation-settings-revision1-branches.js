/** C-014 revision1 author impact checks. Reuses the independent review's isolated setup unchanged.
 * Node VM/jsdom only; no browser, layout, real download or clipboard evidence.
 */
'use strict';
const fs=require('fs'),path=require('path');
const review=path.resolve(__dirname,'../reviews/2026-11-06-navigation-settings-expiry-round-1-check.js');
const harness=fs.readFileSync(review,'utf8').split("console.log('Reviewer /")[0].replace("fs.readFileSync(path.join(root,'prototype/index.html'),'utf8')","fs.readFileSync(process.env.PROTOTYPE_FILE||path.join(root,'prototype/index.html'),'utf8')");
function branches(){
check('B01 every failed, malformed or missing module blocks export without changing data',s=>{
 const {c,g,l,t,w,hit,vp,downloads}=s;c.__MERGE_MODULE_ERRORS__=[];c.__MODULE_SETTINGS__.enter('expiry');
 const cases=[['expiry flag',()=>g.UI.readFailure=true,()=>g.UI.readFailure=false],['expiry array',()=>g.DB.items={},()=>g.DB.items=[]],['ledger flag',()=>l.S.readFailure=true,()=>l.S.readFailure=false],['ledger array',()=>l.S.entries={},()=>l.S.entries=[]],['todo array',()=>t.S.tasks={},()=>t.S.tasks=[]],['weight fault',()=>w.S.fault=true,()=>w.S.fault=false],['weight array',()=>w.S.records={},()=>w.S.records=[]],['missing todo',()=>c.__M_TODO__=undefined,()=>c.__M_TODO__=t],['module init error',()=>c.__MERGE_MODULE_ERRORS__.push('ledger:failed'),()=>c.__MERGE_MODULE_ERRORS__.pop()]];
 for(const [name,breakState,restore]of cases){breakState();const before=JSON.stringify([g.DB,l.S.entries,t.S.tasks,w.S.records]);hit('[data-act=export]',vp);assert.equal(downloads.length,0,name);assert.doesNotMatch(g.UI.settingsComplete,/已导出/,name);assert.equal(JSON.stringify([g.DB,l.S.entries,t.S.tasks,w.S.records]),before,name);restore();}
});
check('B02 legal empty modules export four complete collections',({c,g,l,t,w,hit,vp,downloads})=>{
 g.DB.items=[];l.S.entries=[];t.S.tasks=[];w.S.records=[];c.__MODULE_SETTINGS__.enter('expiry');hit('[data-act=export]',vp);assert.equal(downloads.length,1);const d=JSON.parse(downloads[0]);for(const list of[d.items,d.ledgerEntries,d.todo.tasks,d.weights])assert.deepEqual(list,[]);assert.match(g.UI.settingsComplete,/已导出/);
});
check('B03 independent todo open and both copy paths recheck failures',({c,g,t,doc})=>{
 let copies=0;c.navigator.clipboard={writeText(){copies++;return Promise.resolve();}};c.__MODULE_SETTINGS__.enter('todo');c.__MODULE_SETTINGS__.openTodoExport();assert.ok(doc.querySelector('#moduleTodoJSON'));t.S.readFailure=true;c.__MODULE_SETTINGS__.copyTodo();t.copyJSON();assert.equal(copies,0);assert.throws(()=>t.exportJSON(),/读取失败/);c.__MODULE_SETTINGS__.openTodoExport();assert.equal(doc.querySelector('#mask').classList.contains('open'),false);assert.match(g.UI.settingsComplete,/读取失败/);
});
check('B04 shared configure and clear refresh every module without recognition',({c,g,l,t,w,hit,input,vp,doc})=>{
 t.openVoice();c.__MODULE_SETTINGS__.enter('todo');input('#aiKeyInput','sk-revision-dummy');hit('[data-act=ai-key-save]',vp);assert.equal(l.S.aiKey,true);assert.equal(w.S.aiKeyReady,true);assert.equal(doc.querySelector('#pg-todo [onclick="__M_TODO__.startRec()"]').disabled,false);assert.equal(t.S.voice.step,'idle');assert.notEqual(w.S.voice.step,'recording');hit('[data-act=ai-key-clear]',vp);assert.equal(g.UI.aiKey,'');assert.equal(l.S.aiKey,false);assert.equal(w.S.aiKeyReady,false);assert.equal(doc.querySelector('#pg-todo [onclick="__M_TODO__.startRec()"]').disabled,true);t.startRec();assert.equal(t.S.voice.step,'idle');assert.equal(doc.querySelector('#pg-ledger [data-act=go-voice]').disabled,true);assert.equal(doc.querySelector('#pg-weight [onclick="__M_WEIGHT__.openVoice()"]').disabled,true);
});
check('B05 height failure preserves draft through common and true exit discards',({c,w,hit,input,vp})=>{
 w.S.settings.heightCm=170;w.openSettings();c.__MODULE_SETTINGS__.openBusiness('weight');input('#weight-height','175');w.S.failNextWrite=true;w.saveHeight();assert.equal(w.S.settings.heightCm,170);w.backSettings();c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(w.S.heightDraft,'175');w.saveHeight();assert.equal(w.S.settings.heightCm,175);input('#weight-height','180');w.backSettings();hit('[data-act=back]',vp);w.openSettings();c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(w.S.heightDraft,175);input('#weight-height','185');w.backSettings();hit('[data-act=clear]',vp);hit('#modal [data-act=confirm-clear]');assert.equal(w.S.heightDraft,undefined);c.__MODULE_SETTINGS__.openBusiness('weight');assert.equal(w.S.heightDraft,'');
});
check('B06 category deletion preserves other fields and disables both save controls',({g,hit,input,vp,expiry,fillItem})=>{
 expiry();g.DB.categories.push({id:'empty',name:'临时',def:false,order:9});g.render();hit('[data-page=add]');fillItem('保留名字');g.UI.form.cat='empty';g.render();hit('[data-page=settings]',vp);hit('[data-page=categories]',vp);hit('[data-act=del-cat][data-id=empty]',vp);assert.equal(g.UI.form.cat,'');hit('[data-act=back]',vp);hit('[data-act=back]',vp);assert.equal(g.UI.form.directExpiry,'2026-11-07');assert.equal(g.UI.form.name,'保留名字');assert.match(vp.textContent,/原分类已删除，请重新选择/);assert.equal(vp.querySelectorAll('[data-act=save]:disabled').length,2);hit('[data-act=pick-cat]',vp);assert.equal(vp.querySelectorAll('[data-act=save]:disabled').length,0);input('#nameInput','');assert.equal(vp.querySelectorAll('[data-act=save]:disabled').length,2);
});
check('B07 overview cancel and continuous finish use their own destinations',({g,c,hit,vp,expiry,fillItem})=>{
 expiry();g.UI.catFilter=g.DB.categories[1].id;g.UI.statusFilter='expired';g.UI.showHandled=true;g.render();hit('[data-act=back]',vp);hit('[data-act=quick-add]',vp);hit('[data-act=back]',vp);assert.equal(g.UI.page,'overview');g.DB.continuousMode=true;hit('[data-act=quick-add]',vp);fillItem('连续新增');hit('[data-act=save]',vp);assert.equal(g.UI.page,'add');hit('[data-act=finish-batch]',vp);assert.equal(g.UI.page,'home');assert.equal(g.UI.catFilter,'all');assert.equal(g.UI.statusFilter,'all');assert.equal(g.UI.showHandled,false);assert.match(vp.textContent,/连续新增/);
});
for(const notify of[false,true])for(const mode of[false,true])for(const date of['2026-11-05','2026-11-07','2027-06-01'])check('B08 reminder feedback '+notify+'/'+mode+'/'+date,({c,g,hit,vp,doc,expiry,fillItem})=>{
 expiry();g.DB.notify=notify;g.DB.continuousMode=mode;hit('[data-page=add]');fillItem('提醒矩阵');g.UI.form.directExpiry=date;g.render();hit('[data-act=save]',vp);const text=doc.querySelector('#toast').textContent;const queued=c.__APP__.unreadAlerts().some(it=>it.id===g.DB.items[0].id);if(mode)assert.equal(text,'已保存，继续录入下一件');else if(date<'2026-11-06')assert.equal(text,'已保存，该物品已过期');else assert.equal(text,queued?'已保存，已加入提醒':'已保存');assert.equal(queued,notify&&date<'2027');
});
console.log(JSON.stringify({kind:'AUTHOR_ISOLATED_ONLY',passed:results.filter(r=>r.status==='PASS').length,failed:results.filter(r=>r.status==='FAIL').length,results},null,2));process.exitCode=results.some(r=>r.status==='FAIL')?1:0;
}
new Function('require','__dirname','process',harness+'\n('+branches.toString()+')();')(require,path.dirname(review),process);
