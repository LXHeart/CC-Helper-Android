/** 2026-11-05-4 自动修订1四问题回归：仅 Node VM + jsdom，不启动浏览器、不访问网络。
 * 通过DOM事件验证当前源码的逻辑；不构成真实点击、视觉、真机或存储验证。
 * node docs/requirements/ledger/history/walkthroughs/2026-11-05-ledger-revision-1-check.js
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
function fixture(entries){S.entries=entries;S.page='home';S.form=l.m_blankForm();S.editingId=null;S.addFrom=null;S.statsMonth=l.THIS_MONTH;S.statsType='expense';S.savedMonth=null;S.detailFrom='home';S.readFailure=false;S.failNextSave=false;S.saveError='';S.saving=false;S.noteOpen=false;S.aiKey=true;l.render();}
function entry(id,fen,cat='c_food',date=l.TODAY,type='expense',extra={}){return {id,date,type,amountFen:fen,categoryId:cat,note:'',source:'manual',edited:false,createdAt:1000,...extra};}
function key(text){for(const k of text)hit('[data-act="key"][data-key="'+k+'"]');}
function choose(cat){hit('[data-act="pick-cat"]');hit('[data-act="pick-cat-val"][data-cat="'+cat+'"]');}
function save(){hit('[data-act="save"]');flush();}


console.log('Source SHA-256 '+require('crypto').createHash('sha256').update(html).digest('hex'));
check('R-01 首页新语音/图片会话不继承取消金额；录入内识别继续保护本次值',()=>{
  const observed=[];
  for(const channel of ['voice','image']){
    fixture([]);hit('[data-act="go-add"]');key('29');choose('c_food');hit('[data-act="back"]');
    hit('[data-act="go-'+channel+'"]');const openAmount=S.form.amount;
    if(channel==='voice'){S.scnVoice='normal';hit('[data-act="start-record"]');hit('[data-act="stop-record"]');flush(650);}
    else{S.scnImage='normal';hit('[data-act="pick-image"][data-kind="screenshot"]');flush(500);}
    const recognized=(channel==='voice'?S.voice.fields:S.image.fields).amountFen;
    hit('[data-act="apply-'+channel+'"]');save();observed.push({channel,openAmount,recognized,saved:S.entries[0].amountFen});
  }
  console.log('New-session result '+JSON.stringify(observed));
  assert.ok(observed.every(x=>x.openAmount===''&&x.saved===x.recognized),'取消草稿不能成为新识别会话手填值');
  for(const channel of ['voice','image']){
    for(const editing of [false,true]){
      fixture(editing?[entry('edit',2900)]:[]);
      if(editing){hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');}else{hit('[data-act="go-add"]');key('29');}
      const amountBefore=S.form.amount;
      hit('[data-act="go-'+channel+'"]');
      if(channel==='voice'){hit('[data-act="start-record"]');hit('[data-act="stop-record"]');flush(650);}else{hit('[data-act="pick-image"][data-kind="screenshot"]');flush(500);}
      hit('[data-act="apply-'+channel+'"]');assert.equal(S.form.amount,amountBefore);assert.equal(S.editingId,editing?'edit':null);
    }
  }
});
check('R-02 历史空月收入新增取消恢复原页/月/类型；总览和编辑取消不回归',()=>{
  fixture([entry('old',100,'c_food',l.m_addMonths(l.THIS_MONTH,-4)+'-01'),entry('now',100)]);
  S.statsMonth=l.m_addMonths(l.THIS_MONTH,-3);S.statsType='income';S.page='stats';l.render();const month=S.statsMonth,count=S.entries.length;pg.querySelector('#VP').scrollTop=224;
  hit('[data-act="go-add"]');key('12');hit('[data-act="back"]');assert.equal(S.page,'stats');assert.equal(S.statsMonth,month);assert.equal(S.statsType,'income');assert.equal(S.entries.length,count);assert.equal(pg.querySelector('#VP').scrollTop,224);assert.equal(S.form.amount,'');
  ctx.__MERGE_NAV__.exit();hit('[data-act="quick-ledger"]',doc);key('19');hit('[data-act="back"]');assert.equal(ctx.__MERGE_NAV__.current(),null);assert.equal(S.entries.length,count);
  fixture([entry('edit',500)]);hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');key('⌫9');hit('[data-act="back"]');assert.equal(S.page,'detail');assert.equal(S.entries[0].amountFen,500);
});
check('R-03 D-201 旧月空态禁用越界相邻月，显式恢复到有账月份并保留类型',()=>{
  const old=l.m_addMonths(l.THIS_MONTH,-4);fixture([entry('old',100,'c_salary',old+'-01','income'),entry('now',200)]);
  S.statsMonth=old;S.statsType='income';S.page='stats';l.render();hit('.rankrow');hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');S.form.date=l.TODAY;l.render();save();hit('[data-act="back"]');hit('[data-act="back-stats"]');assert.equal(S.statsMonth,old);assert.equal(S.statsType,'income');
  assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,true);assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);assert.match(pg.textContent,/这个月还没有账目/);
  hit('[data-act="month"][data-d="1"]');assert.equal(S.statsMonth,old,'禁用下一月不得暗跳');
  const recover=hit('[data-act="view-first-month"]');assert.equal(recover.textContent.trim(),'查看有账月份 ›');assert.equal(S.statsMonth,l.THIS_MONTH);assert.equal(S.statsType,'income');assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,true);assert.equal(pg.querySelector('[data-act="view-first-month"]'),null);
  // 恰好相邻即新最早月时仍按一个自然月前进；正常范围内空月不被跳过。
  fixture([entry('now',200)]);S.statsMonth=l.m_addMonths(l.THIS_MONTH,-1);S.statsType='income';S.page='stats';l.render();assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,false);hit('[data-act="month"][data-d="1"]');assert.equal(S.statsMonth,l.THIS_MONTH);assert.equal(S.statsType,'income');
  fixture([entry('old',100,'c_food',old+'-01'),entry('now',200)]);S.statsMonth=old;S.page='stats';l.render();hit('[data-act="month"][data-d="1"]');assert.equal(S.statsMonth,l.m_addMonths(old,1));assert.match(pg.textContent,/这个月还没有账目/);
});
check('R-04 仅当月/全空/仅往月的明细标题均可进入统计，不伪造历史月',()=>{
  for(const entries of [[entry('today',100)],[],[entry('older',100,'c_food',l.m_addMonths(l.THIS_MONTH,-1)+'-01')]]){
    fixture(entries);assert.ok(pg.querySelector('.section-head [data-act="go-stats"]'),'明细标题必须有查看往月');hit('.section-head [data-act="go-stats"]');assert.equal(S.page,'stats');assert.equal(S.statsMonth,l.THIS_MONTH);assert.equal(S.statsType,'expense');
    if(!entries.length){assert.match(pg.textContent,/还没有账目/);assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);}
  }
});
console.log('\nResult: '+passes+' passed / '+failures.length+' failed. Revision 1 targeted regression; isolated JS/DOM only.');
for(const failure of failures)console.error(failure);
dom.window.close();process.exitCode=failures.length?1:0;
