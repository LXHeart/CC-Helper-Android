/** 2026-11-05-4 ledger专项：仅 Node VM + jsdom，不启动浏览器、不访问网络。
 * 通过DOM事件验证当前源码的逻辑；不构成真实点击、视觉、真机或存储验证。
 * node docs/requirements/ledger/history/walkthroughs/2026-11-05-ledger-check.js
 */
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('node:assert/strict');
const {JSDOM,VirtualConsole}=require('jsdom');
const root=path.resolve(__dirname,'../../../../..');
const html=fs.readFileSync(path.join(root,'prototype/index.html'),'utf8');
const code=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1];
const errors=[],vc=new VirtualConsole();vc.on('jsdomError',e=>errors.push(e.message));
const dom=new JSDOM(html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,''),{url:'http://prototype.local/',runScripts:'dangerously',pretendToBeVisual:true,virtualConsole:vc});
const ctx=dom.getInternalVMContext(),doc=dom.window.document,timers=new Map();let tid=0;
ctx.setTimeout=(fn,ms)=>{timers.set(++tid,{fn,ms:Number(ms)||0});return tid;};ctx.clearTimeout=id=>timers.delete(id);ctx.setInterval=()=>0;ctx.clearInterval=()=>{};
vm.runInContext(fs.readFileSync(path.join(root,'prototype/core.js'),'utf8'),ctx,{filename:'core.js'});
vm.runInContext(code,ctx,{filename:'prototype.js'});
const l=ctx.__M_LEDGER__,S=l.S,pg=doc.getElementById('pg-ledger');
let passes=0,failures=[];
function check(name,fn){try{fn();passes++;console.log('PASS '+name);}catch(e){failures.push(name+': '+e.message);console.log('FAIL '+name+': '+e.stack);}}
function hit(selector,scope=pg){const el=scope.querySelector(selector);assert.ok(el,'missing '+selector);el.dispatchEvent(new ctx.MouseEvent('click',{bubbles:true,cancelable:true}));return el;}
function flush(ms=500){for(const [id,t] of [...timers])if(t.ms<=ms){timers.delete(id);t.fn();}}
function fixture(entries){S.entries=entries;S.page='home';S.form=l.m_blankForm();S.editingId=null;S.statsMonth=l.THIS_MONTH;S.statsType='expense';S.savedMonth=null;S.detailFrom='home';S.readFailure=false;S.failNextSave=false;S.saveError='';S.saving=false;S.noteOpen=false;S.aiKey=true;l.render();}
function entry(id,fen,cat='c_food',date=l.TODAY,type='expense',extra={}){return {id,date,type,amountFen:fen,categoryId:cat,note:'',source:'manual',edited:false,createdAt:1000,...extra};}
function key(text){for(const k of text)hit('[data-act="key"][data-key="'+k+'"]');}
function choose(cat){hit('[data-act="pick-cat"]');hit('[data-act="pick-cat-val"][data-cat="'+cat+'"]');}
function save(){hit('[data-act="save"]');flush();}

check('L01 真实入口DOM链：总览查看账目→记账首页，摘要独立统计按钮与三个导航',()=>{
  hit('#ovLedgerView',doc);assert.equal(ctx.__MERGE_NAV__.current(),'ledger');
  assert.ok(pg.querySelector('[data-view="mp-ledger-home"]'));
  assert.equal(pg.querySelectorAll('.record-actions [data-act="go-add"]').length,1);
  assert.equal(pg.querySelectorAll('#TAB [data-act="go-add"]').length,0);
  assert.equal(pg.querySelectorAll('#TAB .tab').length,3);
  assert.equal(pg.querySelector('.sumcard').hasAttribute('data-act'),false);
  const list=S.entries.filter(e=>e.date.slice(0,7)===l.THIS_MONTH);
  assert.equal(pg.querySelector('[data-metric="expense"]').textContent,l.fmtMoney(list.filter(e=>e.type==='expense').reduce((a,e)=>a+e.amountFen,0)));
  assert.match(pg.textContent,/结余 = 收入 − 支出，不代表账户余额/);
  hit('.sumcard [data-act="go-stats"]');assert.equal(S.page,'stats');hit('[data-act="back"]');assert.equal(S.page,'home');
});
check('L02 全空/月空/读取失败分别表达，重试不重置记录',()=>{
  fixture([]);assert.equal(pg.querySelector('.sumcard'),null);assert.equal(pg.querySelectorAll('.record-actions button').length,3);
  const old=entry('older',500,'c_food',l.m_addMonths(l.THIS_MONTH,-2)+'-01');fixture([old]);
  assert.ok(pg.querySelector('.sumcard'));assert.match(pg.textContent,/这个月还没有账目/);assert.ok(pg.querySelector('.section-head [data-act="go-stats"]'));
  hit('[data-act="review-read-failure"]',doc);assert.match(pg.textContent,/账目读取失败/);assert.equal(pg.querySelector('.sumcard'),null);
  hit('[data-act="retry-read"]');assert.equal(S.entries.length,1);assert.equal(S.entries[0].id,'older');
  fixture([entry('broken-date',500,'c_food','2026-02-31')]);assert.match(pg.textContent,/日期未知/);assert.equal(pg.querySelector('[data-metric="expense"]').textContent,'¥0.00');
  fixture([entry('broken-fen',0)]);assert.match(pg.textContent,/账目读取失败/);assert.equal(pg.querySelector('.sumcard'),null);
});
check('L03 AI禁用有设置出口，表单草稿往返保留',()=>{
  fixture([]);S.aiKey=false;l.render();const voice=pg.querySelector('[data-act="go-voice"]');assert.equal(voice.disabled,true);
  hit('[data-act="go-voice"]');assert.equal(l.OV.classList.contains('on'),false);
  hit('[data-act="go-add"]');key('12');hit('[data-act="go-key-settings"]');assert.equal(S.page,'settings');hit('[data-act="back"]');assert.equal(S.page,'add');assert.equal(S.form.amount,'12');
});
check('L04 手动录入金额分类与保存中防重，按业务日期分组',()=>{
  fixture([entry('today',500)]);hit('[data-act="go-add"]');assert.equal(pg.querySelector('[data-act="save"]').disabled,true);assert.equal(pg.querySelector('[data-act="save"]').textContent,'保存账目');assert.match(pg.querySelector('#ledgerSaveReason').textContent,/金额/);
  key('38.50');assert.match(pg.querySelector('#ledgerSaveReason').textContent,/分类/);choose('c_food');
  hit('[data-act="pick-date"]');hit('[data-act="pick-date-val"][data-d="'+l.daysAgo(1)+'"]');
  hit('[data-act="save"]');assert.equal(S.saving,true);assert.equal(pg.querySelector('[data-act="save"]').disabled,true);hit('[data-act="save"]');flush();
  assert.equal(S.entries.length,2);assert.equal(S.entries[0].amountFen,3850);assert.equal(S.page,'home');
  assert.equal(pg.querySelector('.eitem').dataset.id,'today');assert.equal(pg.querySelectorAll('.entry-paper').length,2);
});
check('L05 备注计数/50字提示/焦点保留，金额键盘跟随备注焦点',()=>{
  fixture([]);hit('[data-act="go-add"]');hit('[data-act="toggle-note"]');const input=pg.querySelector('[data-act="note"]');input.focus();assert.ok(l.VP.classList.contains('note-editing'));
  input.value='甲'.repeat(60);input.dispatchEvent(new ctx.Event('input',{bubbles:true}));assert.equal(S.form.note.length,50);assert.equal(pg.querySelector('#ledgerNoteCount').textContent,'50/50');assert.equal(doc.activeElement,input);assert.equal(pg.querySelector('[data-act="note"]'),input);assert.match(l.TOAST.textContent,/50/);
  hit('[data-act="note-done"]');assert.equal(l.VP.classList.contains('note-editing'),false);hit('[data-act="toggle-note"]');assert.equal(pg.querySelector('[data-act="note"]'),null);assert.match(pg.textContent,/已填 · 展开/);
});
check('L06 收支清分类保金额、日历可翻月与取消、未来禁用',()=>{
  fixture([entry('recent',100)]);hit('[data-act="go-add"]');key('99');choose('c_food');hit('[data-act="type"][data-type="income"]');assert.equal(S.form.cat,'');assert.equal(S.form.amount,'99');
  hit('[data-act="pick-cat"]');assert.equal(l.OV.querySelectorAll('[data-act="pick-cat-val"]').length,5);assert.equal(l.OV.querySelectorAll('[data-act="pick-cat-val"]')[4].dataset.cat,'c_other_inc');hit('[data-act="close-ov"]');
  hit('[data-act="pick-date"]');const prev=l.m_addMonths(l.THIS_MONTH,-1);hit('[data-act="date-month"][data-d="-1"]');assert.match(l.OV.textContent,new RegExp(Number(prev.slice(5))+' 月'));
  hit('[data-act="close-ov"]');assert.equal(S.form.date,l.TODAY);hit('[data-act="pick-date"]');assert.equal(l.OV.querySelector('[data-act="date-month"][data-d="1"]').disabled,true);
  for(const cell of l.OV.querySelectorAll('.calcell.off'))assert.equal(cell.disabled,true);
  hit('[data-act="close-ov"]');
});
check('L07 保存失败保留表单可重试，补记往月有对应月份出口',()=>{
  fixture([]);hit('[data-act="go-add"]');hit('[data-act="type"][data-type="income"]');key('25');choose('c_salary');hit('[data-act="pick-date"]');hit('[data-act="date-month"][data-d="-1"]');const old=l.m_addMonths(l.THIS_MONTH,-1)+'-01';hit('[data-act="pick-date-val"][data-d="'+old+'"]');
  hit('[data-act="review-save-failure"]',doc);save();assert.equal(S.page,'add');assert.equal(S.entries.length,0);assert.equal(S.form.amount,'25');assert.match(pg.querySelector('.save-error').textContent,/保存失败/);save();assert.equal(S.entries.length,1);assert.equal(S.entries[0].date,old);
  assert.equal(pg.querySelectorAll('.eitem').length,0);hit('[data-act="view-saved-month"]');assert.equal(S.page,'stats');assert.equal(S.statsMonth,old.slice(0,7));assert.equal(S.statsType,'income');assert.equal(pg.querySelector('[data-metric="income"]').textContent,'¥25.00');
});
check('L08 占比100.0与固定顺序吸收尾差，合并桶说明等于真实类目占比之和',()=>{
  fixture([entry('c',1,'c_shopping'),entry('b',1,'c_transit'),entry('a',1,'c_food')]);hit('[data-act="go-stats"]');
  const ps=[...pg.querySelectorAll('.rankrow .pc')].map(n=>Number(n.textContent.replace('%','')));assert.deepEqual(ps,[33.4,33.3,33.3]);assert.equal(pg.querySelector('.rankrow').dataset.cat,'c_food');
  const cats=['c_food','c_transit','c_shopping','c_daily','c_home','c_medical','c_fun','c_other_exp'];fixture(cats.map((c,i)=>entry('m'+i,8-i,c)));hit('[data-act="go-stats"]');
  const all=[...pg.querySelectorAll('.rankrow .pc')].map(n=>Math.round(parseFloat(n.textContent)*10));assert.equal(all.reduce((a,x)=>a+x,0),1000);assert.match(pg.querySelector('.donutnote').textContent,new RegExp((all.slice(5).reduce((a,x)=>a+x,0)/10).toFixed(1)+'%'));assert.equal(pg.querySelectorAll('.donut [data-act="drill"]').length,5);assert.equal(pg.querySelectorAll('.donutnote [data-act]').length,0);
});
check('L09 扇区/排行下钻，编辑移出筛选与删除失败/成功按来源返回',()=>{
  const month=l.m_addMonths(l.THIS_MONTH,-1),e=entry('v',1234,'c_food',month+'-02','expense',{source:'voice'});fixture([e,entry('keep',100,'c_salary',l.TODAY,'income')]);hit('[data-act="go-stats"]');hit('[data-act="month"][data-d="-1"]');
  hit('.donut [data-act="drill"]');assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,month);hit('[data-act="open-entry"]');assert.equal(S.page,'detail');hit('[data-act="edit-entry"]');key('⌫5');save();assert.equal(S.page,'detail');assert.equal(S.entries[0].amountFen,1235);assert.equal(S.entries[0].source,'voice');assert.equal(S.entries[0].edited,true);
  hit('[data-act="back"]');assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,month);assert.equal(S.drill,'c_food');hit('[data-act="back-stats"]');hit('.rankrow');hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');choose('c_daily');hit('[data-act="pick-date"]');hit('[data-act="pick-date-val"][data-d="'+l.TODAY+'"]');save();hit('[data-act="back"]');assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,month);assert.equal(pg.querySelectorAll('.eitem').length,0);assert.match(pg.textContent,/这个分类暂无账目/);
  hit('[data-act="back-stats"]');hit('[data-act="month"][data-d="1"]');hit('.rankrow');hit('[data-act="open-entry"]');hit('[data-act="review-delete-failure"]',doc);hit('[data-act="del-entry"]');assert.match(l.OV.textContent,/日用.*12.35/);assert.doesNotMatch(l.OV.textContent,/<b>/);hit('[data-act="do-del"]');assert.equal(S.entries.length,2);assert.equal(S.page,'detail');assert.match(pg.textContent,/删除失败/);hit('[data-act="del-entry"]');hit('[data-act="close-ov"]');assert.equal(S.entries.length,2);hit('[data-act="del-entry"]');hit('[data-act="do-del"]');assert.equal(S.entries.length,1);assert.equal(S.page,'catDetail');assert.equal(pg.querySelectorAll('.eitem').length,0);
  fixture([entry('last',1)]);hit('[data-act="open-entry"]');hit('[data-act="del-entry"]');hit('[data-act="do-del"]');assert.equal(S.page,'home');assert.equal(S.entries.length,0);assert.match(pg.textContent,/还没有账目/);
});
check('L10 月份上下界、空月可达、所选月向前六自然月及千元单位准确',()=>{
  const old=l.m_addMonths(l.THIS_MONTH,-2);fixture([entry('old',100000,'c_food',old+'-01')]);hit('[data-act="go-stats"]');assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,true);hit('[data-act="month"][data-d="-1"]');assert.match(pg.textContent,/这个月还没有账目/);assert.equal(pg.querySelectorAll('.barcol').length,6);assert.match(pg.querySelector('.trend-range').textContent,new RegExp(l.monthLabel(S.statsMonth)));
  assert.equal([...pg.querySelectorAll('.barcol .v')].find(n=>n.textContent==='1.0k')?.textContent,'1.0k');
  for(const b of pg.querySelectorAll('.empty-bar'))assert.equal(b.style.height,'0px');
  hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,old);assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);
});
check('L11 收入摘要不重复漏支出、当前类型空有切换、最大金额完整和来源备注转义',()=>{
  fixture([entry('i',999999999,'c_salary',l.TODAY,'income',{note:'<img src=x onerror=alert(1)>',source:'image'})]);assert.equal(pg.querySelectorAll('.entry-meta img').length,0);assert.ok(pg.querySelector('.amount-long'));assert.match(pg.querySelector('.amt').textContent,/9,999,999.99/);assert.ok(pg.querySelector('.summary-secondary.wide'));
  hit('[data-act="go-stats"]');assert.equal(pg.querySelector('.donut'),null);hit('.type-empty [data-act="stype"]');assert.equal(S.statsType,'income');assert.equal(pg.querySelectorAll('[data-metric="income"]').length,1);assert.equal(pg.querySelector('[data-metric="expense"]').textContent,'¥0.00');assert.equal(pg.querySelectorAll('.donut [data-act="drill"]').length,1);
});
check('L12 共享表单的语音/图片仍须核对，已手填金额保留后才保存',()=>{
  fixture([]);hit('[data-act="go-add"]');key('88.8');hit('[data-act="go-voice"]');hit('[data-act="start-record"]');hit('[data-act="stop-record"]');flush(650);assert.match(l.OV.textContent,/已保留你手填的金额/);hit('[data-act="apply-voice"]');assert.equal(S.page,'add');assert.equal(S.form.amount,'88.8');assert.equal(S.form.source,'voice');assert.equal(S.entries.length,0);save();assert.equal(S.entries.length,1);
  fixture([]);hit('[data-act="go-add"]');key('88');hit('[data-act="go-image"]');hit('[data-act="pick-image"][data-kind="screenshot"]');flush();assert.match(l.OV.textContent,/已保留你手填的金额/);hit('[data-act="apply-image"]');assert.equal(S.form.amount,'88');assert.equal(S.form.source,'image');assert.equal(S.entries.length,0);save();assert.equal(S.entries.length,1);
});
check('L13 评审工具默认隐藏、重置可用、源码初始和事件无异常',()=>{
  assert.equal(doc.getElementById('revbox-ledger').open,false);hit('[data-act="review-reset"]',doc);assert.equal(S.page,'home');assert.equal(S.entries.length,l.seed().length);assert.equal(S.statsType,'expense');assert.equal(S.statsMonth,l.THIS_MONTH);
  assert.equal((ctx.__MERGE_MODULE_ERRORS__||[]).length,0);assert.deepEqual(errors,[]);
});
console.log('\nResult: '+passes+' passed / '+failures.length+' failed. Scope: isolated JS/DOM only; real UI and visual NOT-VERIFIED.');
for(const failure of failures)console.error(failure);
dom.window.close();process.exitCode=failures.length?1:0;
