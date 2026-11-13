/* Independent reviewer scenarios, expectations frozen in round-1-plan.md first.
 * Node/jsdom isolated state/DOM only; no browser, network, layout or platform claim.
 * Fixture setup writes only in-memory state. Product handlers are executed unchanged.
 */
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('node:assert/strict'),crypto=require('crypto');
const {JSDOM,VirtualConsole}=require('jsdom');
const root=path.resolve(__dirname,'../../../../..');
const source=fs.readFileSync(path.join(root,'prototype/index.html'),'utf8');
const code=[...source.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1];
const results=[];
function setup(){
 const errors=[],downloads=[],vc=new VirtualConsole();vc.on('jsdomError',e=>errors.push(e.message));
 const dom=new JSDOM(source.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,''),{url:'https://review.invalid/',runScripts:'outside-only',virtualConsole:vc});
 const c=dom.getInternalVMContext(),doc=c.document;let now=Date.parse('2026-11-06T10:00:00+08:00'),id=0;const timers=new Map(),RealDate=Date;
 c.Date=class extends RealDate{constructor(...args){super(...(args.length?args:[now]));}static now(){return now;}};
 c.setTimeout=(fn,ms)=>{timers.set(++id,{fn,at:now+(Number(ms)||0)});return id;};c.clearTimeout=n=>timers.delete(n);c.setInterval=()=>0;c.clearInterval=()=>{};
 c.Blob=class{constructor(parts){this.parts=parts;}};c.URL.createObjectURL=b=>{downloads.push(b.parts.join(''));return 'blob:isolated-review';};c.URL.revokeObjectURL=()=>{};
 const nativeClick=c.HTMLElement.prototype.click;c.HTMLElement.prototype.click=function(){if(this.tagName==='A'&&this.download)return;return nativeClick.call(this);};
 vm.runInContext(fs.readFileSync(path.join(root,'prototype/core.js'),'utf8'),c);vm.runInContext(code,c);
 // outside-only keeps scripts/network inert. Invoke observed inline event handlers explicitly
 // in this VM, equivalent to dispatching these function calls, never browser click evidence.
 function el(q,scope=doc){const n=scope.querySelector(q);assert.ok(n,'test setup selector missing: '+q);return n;}
 function hit(q,scope=doc){const n=el(q,scope);if(n.disabled)return;const inline=n.getAttribute('onclick');if(inline)vm.runInContext(inline,c);else n.click();return n;}
 function input(q,value,scope=doc){const n=el(q,scope);n.value=value;const inline=n.getAttribute('oninput');if(inline){c.__reviewInput=n;vm.runInContext('(function(){'+inline+'}).call(__reviewInput)',c);delete c.__reviewInput;}else n.dispatchEvent(new c.Event('input',{bubbles:true}));return n;}
 function advance(ms){const end=now+ms;for(;;){const due=[...timers].filter(([,t])=>t.at<=end).sort((a,b)=>a[1].at-b[1].at)[0];if(!due)break;now=due[1].at;timers.delete(due[0]);due[1].fn();}now=end;}
 const g=c.__APP__,l=c.__M_LEDGER__,t=c.__M_TODO__,w=c.__M_WEIGHT__,vp=doc.querySelector('#viewport'),lp=doc.querySelector('#pg-ledger');
 function expiry(){c.__MERGE_NAV__.exit();g.DB.items=[];g.DB.continuousMode=false;g.DB.notify=true;g.UI.page='home';g.UI.catFilter='all';g.UI.statusFilter='all';g.UI.showHandled=false;g.render();}
 function item(id,cat=g.DB.categories[0].id,directExpiry='2026-11-07'){return{id,name:'独立物品'+id,cat,prod:'',shelfVal:'',shelfUnit:'m',openDate:'',openVal:'',openUnit:'m',directExpiry,note:'',createdAt:now};}
 function fillItem(name){g.UI.form.cat=g.DB.categories[0].id;g.UI.form.name=name;g.UI.form.mode='direct';g.UI.form.directExpiry='2026-11-07';g.render();}
 function failStore(){const original=c.Storage.prototype.setItem;c.Storage.prototype.setItem=function(k,v){if(k==='shelf-life-manager-v1')throw Error('review simulated storage failure');return original.call(this,k,v);};return()=>c.Storage.prototype.setItem=original;}
 return{dom,c,doc,g,l,t,w,vp,lp,el,hit,input,advance,expiry,item,fillItem,failStore,errors,downloads};
}
function check(id,fn){const s=setup();try{assert.deepEqual(Array.from(s.c.__MERGE_MODULE_ERRORS__||[]),[]);fn(s);assert.deepEqual(s.errors,[]);results.push({id,status:'PASS'});console.log('PASS '+id);}catch(e){results.push({id,status:'FAIL',message:e.message});console.log('FAIL '+id+'\n'+e.stack);}finally{s.dom.window.close();}}
console.log('Reviewer / Node jsdom only / source SHA256 '+crypto.createHash('sha256').update(source).digest('hex'));
check('I01 cross-child visits retain todo origin and independent new draft',({c,t,w,g,hit,vp})=>{
 t.resetSession();t.S.view='list';t.S.tab='future';t.S.newDraft={title:'独立草稿A',note:'保留'};t.render();t.setScroll(143);c.__MERGE_NAV__.show('todo');
 hit('[onclick="__M_TODO__.openSettings()"]');hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'ledger\')"]');hit('#pg-ledger [data-act=back]');hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'weight\')"]');hit('[onclick="__M_WEIGHT__.backSettings()"]');hit('[data-act=back]',vp);
 assert.equal(c.__MERGE_NAV__.current(),'todo');assert.equal(t.S.tab,'future');assert.equal(t.getScroll(),143);assert.equal(t.S.newDraft.title,'独立草稿A');
 c.__MERGE_NAV__.exit();w.S.view='stats';w.S.statsRange=90;w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});w.openSettings();hit('[data-act=back]',vp);assert.equal(c.__MERGE_NAV__.current(),'weight');assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,90);
});
check('I02 height draft survives common-settings excursion',({c,w,hit,input,vp})=>{
 w.S.settings.heightCm=170;w.S.view='stats';w.S.statsRange=90;w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});w.openSettings();hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'weight\')"]');input('#weight-height','175');
 hit('[onclick="__M_WEIGHT__.backSettings()"]');hit('[onclick="__MODULE_SETTINGS__.focusGroup(\'common\')"]');hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'weight\')"]');
 console.log('OBS I02 persisted='+w.S.settings.heightCm+' draft='+w.S.heightDraft);assert.equal(String(w.S.heightDraft),'175','未提交175经共用设置返回应保留');
});
check('I02b cancelled target never becomes saved target',({c,w,hit})=>{
 w.S.settings.targetWeightG=60000;w.S.view='home';w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});w.openSettings();hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'weight\')"]');w.openTarget();w.setTargetW('72');w.cancelTarget();w.openTarget();assert.equal(w.S.settings.targetWeightG,60000);assert.equal(Number(w.S.tmpTargetW),60);
});
check('I03 note return cancels then empty confirmation remains through settings',({c,l,lp,hit,input,vp})=>{
 c.__MERGE_NAV__.show('ledger');hit('[data-act=go-add]',lp);l.S.form.amount='6.20';l.S.form.cat='c_food';l.S.form.note='A';l.render();const n=l.S.entries.length;
 hit('[data-act=toggle-note]',lp);input('#ledgerNoteDraft','B',lp);l.ACTS.back();assert.equal(l.S.form.note,'A');assert.equal(l.S.page,'add');hit('[data-act=toggle-note]',lp);assert.equal(l.S.noteDraft,'A');input('#ledgerNoteDraft','',lp);hit('[data-act=note-confirm]',lp);assert.equal(l.S.form.note,'');assert.equal(l.S.entries.length,n);
 l.ACTS['go-key-settings']();hit('[data-act=back]',vp);assert.equal(l.S.form.note,'');assert.equal(l.S.form.amount,'6.20');assert.equal(lp.querySelectorAll('[data-mnav]').length,0);
});
check('I04 ledger noncurrent income category survives shared settings',({c,l,hit,vp})=>{
 c.__MERGE_NAV__.show('ledger');l.S.statsMonth='2026-09';l.S.statsType='income';l.S.drill='c_salary';l.go('catDetail');l.VP.scrollTop=221;c.__MODULE_SETTINGS__.enter('ledger');hit('[onclick="__MODULE_SETTINGS__.openBusiness(\'ledger\')"]');hit('#pg-ledger [data-act=back]');hit('[data-act=back]',vp);assert.equal(l.S.page,'catDetail');assert.equal(l.S.statsMonth,'2026-09');assert.equal(l.S.statsType,'income');assert.equal(l.S.drill,'c_salary');assert.equal(l.VP.scrollTop,221);
});
check('I05 source form repairs deleted selected category on return',({g,hit,input,vp,expiry,fillItem})=>{
 expiry();g.DB.categories.push({id:'review-empty',name:'评审分类',def:false,order:9});g.DB.lastCategory='review-empty';g.render();hit('[data-page=add]');fillItem('保留物品草稿');g.UI.form.cat='review-empty';g.render();hit('[data-page=settings]',vp);hit('[data-page=categories]',vp);hit('[data-act=del-cat][data-id=review-empty]',vp);hit('[data-act=back]',vp);hit('[data-act=back]',vp);
 console.log('OBS I05 form.cat='+g.UI.form.cat+' lastCategory='+g.DB.lastCategory+' saveDisabled='+vp.querySelector('[data-act=save]').disabled);assert.equal(g.UI.page,'add');assert.equal(g.UI.form.name,'保留物品草稿');assert.ok(!g.UI.form.cat,'已删分类应清为未选，返回立即提示重选');assert.equal(g.DB.lastCategory,null);
});
check('I06 overview new save uses default list after earlier filtered visit',({g,c,hit,vp,expiry,fillItem})=>{
 expiry();g.UI.catFilter=g.DB.categories[1].id;g.UI.statusFilter='expired';g.UI.showHandled=true;g.render();hit('[data-act=back]',vp);assert.equal(g.UI.page,'overview');hit('[data-act=quick-add]',vp);fillItem('总览新记录');hit('[data-act=save]',vp);
 console.log('OBS I06 return='+g.UI.page+' cat='+g.UI.catFilter+' status='+g.UI.statusFilter+' handled='+g.UI.showHandled);assert.equal(g.UI.page,'home');assert.equal(g.UI.catFilter,'all','总览快捷保存应使用默认列表条件，不继承旧模块筛选');assert.equal(g.UI.statusFilter,'all');assert.equal(g.UI.showHandled,false);
});
check('I07 alert source edit moves result, delete failure retains detail',({g,hit,input,vp,expiry,item,failStore})=>{
 expiry();g.DB.items=[item('alert')];g.render();hit('[data-act=bell]',vp);vp.scrollTop=123;hit('[data-act=detail]',vp);hit('[data-act=edit]',vp);g.UI.form.directExpiry='2027-06-01';g.render();hit('[data-act=save]',vp);assert.equal(g.UI.page,'detail');assert.equal(g.UI.detailId,'alert');hit('[data-act=delete]',vp);const restore=failStore();hit('#modal [data-act=confirm-del]');restore();assert.equal(g.DB.items.length,1);assert.equal(g.UI.page,'detail');hit('#modal [data-act=cancel]');hit('[data-act=back]',vp);assert.equal(g.UI.page,'alerts');assert.equal(vp.scrollTop,123);assert.match(vp.textContent,/当前没有待提醒物品/);
});
check('I08 rename failure retains input; occupied category cannot delete',({g,hit,input,vp,expiry,item,failStore})=>{
 expiry();g.DB.categories.push({id:'review-busy',name:'有人用',def:false,order:9});g.DB.items=[item('busy','review-busy')];g.render();hit('[data-page=settings]');hit('[data-page=categories]',vp);hit('[data-act=del-cat][data-id=review-busy]',vp);assert.ok(g.DB.categories.some(x=>x.id==='review-busy'));hit('[data-act=rename-cat][data-id=review-busy]',vp);input('#rnInput','重命名草稿');const restore=failStore();hit('#modal [data-act=confirm-rename]');restore();assert.equal(g.DB.categories.find(x=>x.id==='review-busy').name,'有人用');assert.equal(vp.ownerDocument.querySelector('#rnInput').value,'重命名草稿');
});
check('I09 disabled reminders do not claim new item joined queue',({g,hit,vp,doc,expiry,fillItem})=>{
 expiry();g.DB.notify=false;g.render();hit('[data-page=add]');fillItem('关闭提醒的新物品');hit('[data-act=save]',vp);const text=doc.querySelector('#toast').textContent;console.log('OBS I09 toast='+text);assert.doesNotMatch(text,/已加入提醒/,'关闭提醒时不应声称进入提醒队列');
});
check('I10 known unreadable module blocks complete export',({c,g,t,hit,vp,downloads})=>{
 t.S.readFailure=true;t.S.tasks=[];c.__MODULE_SETTINGS__.enter('todo');hit('[data-act=export]',vp);console.log('OBS I10 downloads='+downloads.length+' complete='+g.UI.settingsComplete);assert.equal(downloads.length,0,'读取失败不能下载把该模块当空数组的全量备份');assert.doesNotMatch(g.UI.settingsComplete||'',/已导出/);
});
check('I10b shared key configured via todo refreshes other module capability',({c,g,t,w,hit,input,vp,doc})=>{
 t.S.view='list';t.render();c.__MERGE_NAV__.show('todo');t.openSettings();input('#aiKeyInput','sk-independent-review-dummy');hit('[data-act=ai-key-save]',vp);hit('[data-act=back]',vp);c.__MERGE_NAV__.exit();hit('[data-act=overview-view][data-target-module=weight]',vp);
 console.log('OBS I10b globalConfigured='+Boolean(g.UI.aiKey)+' weightReady='+w.S.aiKeyReady);assert.equal(w.S.aiKeyReady,true,'共用密钥经待办配置后，瘦了么入口应刷新');
});
check('I11 global clear cancel/failure/success preserves then invalidates all',({c,g,l,t,w,hit,vp,expiry,item,failStore,advance})=>{
 expiry();g.DB.items=[item('clear')];g.UI.aiKey='sk-independent-review-dummy';t.S.view='list';t.S.tab='future';t.S.newDraft={title:'不可提前清'};w.S.tmpTargetW='73';w.S.records=[{id:'rw',weightG:70000,unit:'kg',date:'2026-11-05',createdAt:'2026-11-05T10:00:00Z'}];l.S.form.amount='42';l.finishVoice();const n=l.S.entries.length;c.__MODULE_SETTINGS__.enter('todo');hit('[data-act=clear]',vp);hit('#modal [data-act=cancel]');assert.equal(t.S.newDraft.title,'不可提前清');hit('[data-act=clear]',vp);const restore=failStore();hit('#modal [data-act=confirm-clear]');restore();assert.equal(t.S.newDraft.title,'不可提前清');assert.equal(w.S.tmpTargetW,'73');assert.equal(l.S.entries.length,n);assert.equal(g.DB.items.length,1);hit('#modal [data-act=confirm-clear]');advance(2000);assert.equal(g.UI.page,'settings');assert.equal(t.S.newDraft,null);assert.equal(w.S.tmpTargetW,undefined);assert.equal(l.S.entries.length,0);assert.equal(g.DB.items.length,0);assert.equal(g.UI.aiKey,'');assert.equal(l.OV.innerHTML,'');hit('[data-act=back]',vp);assert.equal(c.__MERGE_NAV__.current(),'todo');assert.equal(t.S.view,'list');assert.equal(t.S.tasks.length,0);
});
check('I12 static local button contract only; visual not verified',()=>{assert.match(source,/#pg-todo \.td-bottom > button\{margin:0;width:100%;box-sizing:border-box;min-height:48px\}/);assert.match(source,/#pg-ledger \.note-dialog\{[^}]*max-width:360px/);});
console.log(JSON.stringify({kind:'ISOLATED_ONLY',passed:results.filter(x=>x.status==='PASS').length,failed:results.filter(x=>x.status==='FAIL').length,results},null,2));
process.exitCode=results.some(x=>x.status==='FAIL')?1:0;
