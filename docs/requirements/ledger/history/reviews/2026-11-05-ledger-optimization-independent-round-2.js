/* Targeted independent re-review, round 2, same reviewer. No browser, network, file URL, screenshot or real click.
 * Expectations were recorded before implementation was read in independent-plan.md.
 * Run: TZ=Asia/Shanghai node docs/requirements/ledger/history/reviews/2026-11-05-ledger-optimization-independent-round-2.js
 */
'use strict';
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const assert = require('node:assert/strict'), crypto = require('node:crypto');
const { JSDOM, VirtualConsole } = require('jsdom');
const root = path.resolve(__dirname, '../../../../..');
const src = fs.readFileSync(path.join(root, 'prototype/index.html'), 'utf8');
const hash = crypto.createHash('sha256').update(src).digest('hex');
const scripts = [...src.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)].filter(m => !/\bsrc\s*=/.test(m[1]));
const errors = [], vc = new VirtualConsole();
vc.on('jsdomError', e => errors.push(e.message));
// The URL supplies an in-memory storage origin only. resources is not enabled; no navigation or fetch occurs.
const dom = new JSDOM(src.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ''), {
  url:'https://independent-review.invalid/', runScripts:'outside-only', virtualConsole:vc
});
const ctx = dom.getInternalVMContext(), doc = dom.window.document;
const NativeDate = ctx.Date, fixed = new NativeDate('2026-11-05T12:00:00+08:00').getTime();
ctx.Date = class extends NativeDate { constructor(...a) { super(...(a.length ? a : [fixed])); } static now() { return fixed; } };
let timerId = 0;
const queue = new Map();
ctx.setTimeout = (fn, ms) => { queue.set(++timerId, {fn, ms}); return timerId; };
ctx.clearTimeout = id => queue.delete(id);
ctx.setInterval = () => 0; ctx.clearInterval = () => {};
vm.runInContext(fs.readFileSync(path.join(root,'prototype/core.js'),'utf8'), ctx, {filename:'current-core.js'});
for (const s of scripts) vm.runInContext(s[2], ctx, {filename:'frozen-prototype-inline.js'});
assert.ok(ctx.__M_LEDGER__, 'ledger API initialized');
const ledger = ctx.__M_LEDGER__, S = ledger.S, pg = doc.getElementById('pg-ledger');
const results = [];
function run(id, title, fn) {
  try { fn(); results.push({id,title,status:'PASS'}); console.log('PASS '+id+' '+title); }
  catch (e) { results.push({id,title,status:'FAIL',detail:e.message}); console.log('FAIL '+id+' '+title+'\n  '+e.message); }
}
function hit(selector, base = pg) {
  const el = base.querySelector(selector); assert.ok(el, 'missing control '+selector);
  el.dispatchEvent(new ctx.MouseEvent('click',{bubbles:true,cancelable:true})); return el;
}
function action(name, attrs={}) {
  const el = doc.createElement('button');
  for (const [k,v] of Object.entries(attrs)) el.setAttribute('data-'+k,v);
  ledger.ACTS[name](el);
}
function flush(ms = 200) {
  for (const [id,t] of [...queue]) if (t.ms <= ms) { queue.delete(id); t.fn(); }
}
function entry(id, date, fen, cat='c_food', type='expense', extra={}) {
  return {id,date,amountFen:fen,categoryId:cat,type,note:'',source:'manual',edited:false,rawText:'',createdAt:1,...extra};
}
function reset(entries) {
  queue.clear(); ctx.__MERGE_NAV__.exit();
  Object.assign(S,{entries:JSON.parse(JSON.stringify(entries)),page:'home',overlay:null,editingId:null,sel:null,drill:null,
    form:ledger.m_blankForm(),aiKey:true,statsMonth:'2026-11',statsType:'expense',settingsFrom:null,detailFrom:'home',detailScroll:0,
    savedMonth:null,savedType:null,savedId:null,readFailure:false,failNextSave:false,failNextDelete:false,saveError:'',deleteError:'',saving:false,noteOpen:false});
  ledger.render();ctx.__MERGE_NAV__.show('ledger',{skipOnboard:true});
}
function stats(month, type='expense') { S.statsMonth=month; S.statsType=type; ledger.go('stats'); }
function metric(name) { return pg.querySelector('[data-metric="'+name+'"]').textContent; }
function digits(s) { for (const k of s) hit('[data-act="key"][data-key="'+k+'"]'); }
function category(id) { hit('[data-act="pick-cat"]'); hit('[data-act="pick-cat-val"][data-cat="'+id+'"]'); }
function save() { hit('[data-act="save"]'); flush(); }
const normal = [entry('jul','2026-07-01',50),entry('sep1','2026-09-30',100000),entry('sep2','2026-09-01',25000,'c_transit'),entry('sepinc','2026-09-30',200000,'c_salary','income'),entry('nov','2026-11-05',123)];
console.log('Source SHA256 '+hash+'\nFixed local date 2026-11-05; TZ '+process.env.TZ+'\nScope isolated jsdom/source only.');

function recognize(channel) {
  hit('[data-act="go-'+channel+'"]');
  if(channel==='voice'){S.scnVoice='normal';hit('[data-act="start-record"]');hit('[data-act="stop-record"]');flush(650);}
  else{S.scnImage='normal';hit('[data-act="pick-image"][data-kind="screenshot"]');flush(500);}
  const candidate=(channel==='voice'?S.voice.fields:S.image.fields).amountFen;
  hit('[data-act="apply-'+channel+'"]');return candidate;
}
run('R01-a','取消旧29元后首页语音与识图各用新候选',()=>{
  const evidence=[];
  for(const channel of ['voice','image']){
    reset([]);hit('[data-act="go-add"]');digits('29');category('c_food');hit('[data-act="back"]');
    const candidate=recognize(channel);assert.equal(Number(S.form.amount)*100,candidate);save();
    assert.equal(S.entries.length,1);assert.equal(S.entries[0].amountFen,candidate);assert.notEqual(S.entries[0].amountFen,2900);
    evidence.push({channel,candidate,saved:S.entries[0].amountFen});
  }console.log('  '+JSON.stringify(evidence));
});
run('R01-b','录入内识别仍保护本次金额/类型/日期/分类/备注',()=>{
  for(const channel of ['voice','image']){
    reset([]);hit('[data-act="go-add"]');digits('47.89');hit('[data-act="type"][data-type="income"]');category('c_salary');
    action('pick-date-val',{d:'2026-09-30',src:'form'});S.form.note='本次手填';ledger.render();const count=S.entries.length;
    recognize(channel);assert.equal(S.form.amount,'47.89');assert.equal(S.form.type,'income');assert.equal(S.form.cat,'c_salary');assert.equal(S.form.date,'2026-09-30');assert.equal(S.form.note,'本次手填');assert.equal(S.entries.length,count);
  }
});
run('R01-c','取消识别不写账且当前手填保留，首页新识别再取消不污染',()=>{
  for(const channel of ['voice','image']){
    reset([]);hit('[data-act="go-add"]');digits('12');category('c_food');const before=JSON.stringify(S.form);
    hit('[data-act="go-'+channel+'"]');hit('[data-act="close-ov"]');assert.equal(JSON.stringify(S.form),before);assert.equal(S.entries.length,0);
    hit('[data-act="back"]');hit('[data-act="go-'+channel+'"]');assert.equal(S.form.amount,'');hit('[data-act="close-ov"]');assert.equal(S.entries.length,0);assert.equal(S.page,'home');
  }
});
run('R02-a','8月收入空态新增取消恢复原月/类型/滚动数值',()=>{
  reset(normal);stats('2026-08','income');ledger.VP.scrollTop=127;hit('[data-act="go-add"]');digits('12');hit('[data-act="back"]');
  assert.equal(S.page,'stats');assert.equal(S.statsMonth,'2026-08');assert.equal(S.statsType,'income');assert.equal(ledger.VP.scrollTop,127);assert.equal(S.entries.length,normal.length);
  assert.equal(S.form.amount,'');assert.equal(S.addFrom,null);
});
run('R02-b','统计发起新增经设置往返后取消来源仍正确',()=>{
  reset(normal);stats('2026-08','income');hit('[data-act="go-add"]');digits('21');category('c_food');S.aiKey=false;ledger.render();
  hit('[data-act="go-key-settings"]');hit('[data-act="back"]');assert.equal(S.form.amount,'21');assert.equal(S.form.cat,'c_food');
  hit('[data-act="back"]');assert.equal(S.page,'stats');assert.equal(S.statsMonth,'2026-08');assert.equal(S.statsType,'income');
});
run('R02-c','统计新增保存仍回首页，往月查看到对应类型',()=>{
  reset(normal);stats('2026-08','income');hit('[data-act="go-add"]');digits('63.21');hit('[data-act="type"][data-type="income"]');category('c_salary');action('pick-date-val',{d:'2026-08-31',src:'form'});save();
  assert.equal(S.page,'home');assert.equal(S.addFrom,null);assert.equal(S.entries[0].amountFen,6321);hit('[data-act="view-saved-month"]');assert.equal(S.statsMonth,'2026-08');assert.equal(S.statsType,'income');
});
run('R02-d','总览快捷取消、编辑取消的原路径保持',()=>{
  reset(normal);ctx.__MERGE_NAV__.exit();hit('[data-act="quick-ledger"]',doc);digits('22');hit('[data-act="back"]');assert.equal(ctx.__MERGE_NAV__.current(),null);assert.equal(S.entries.length,normal.length);
  reset(normal);stats('2026-09','income');hit('.rankrow');hit('[data-act="open-entry"]');const before=JSON.stringify(S.entries);hit('[data-act="edit-entry"]');
  S.form.amount='71.81';ledger.render();hit('[data-act="back"]');assert.equal(S.page,'detail');assert.equal(S.sel,'sepinc');assert.equal(JSON.stringify(S.entries),before);assert.equal(S.editingId,null);
  hit('[data-act="back"]');assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,'2026-09');assert.equal(S.statsType,'income');
});
function mutateOld(mode,oldMonth='2026-07',newMonth='2026-11') {
  reset([entry('old',oldMonth+'-01',100,'c_salary','income'),entry('new',newMonth+'-01',200,'c_food','expense')]);
  stats(oldMonth,'income');hit('.rankrow');hit('[data-act="open-entry"]');
  if(mode==='edit'){
    hit('[data-act="edit-entry"]');hit('[data-act="type"][data-type="expense"]');category('c_food');action('pick-date-val',{d:newMonth+'-02',src:'form'});save();hit('[data-act="back"]');
  }else{hit('[data-act="del-entry"]');hit('[data-act="do-del"]');}
  assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,oldMonth);assert.equal(S.statsType,'income');assert.equal(S.drill,'c_salary');assert.match(pg.textContent,/这个分类暂无账目/);hit('[data-act="back-stats"]');
}
run('R03-a','D201编辑7月移空：禁用越界箭头，显式到新最早月保留收入',()=>{
  mutateOld('edit');assert.equal(S.statsMonth,'2026-07');assert.equal(S.statsType,'income');
  for(const d of [-1,1]){assert.equal(pg.querySelector('[data-act="month"][data-d="'+d+'"]').disabled,true);hit('[data-act="month"][data-d="'+d+'"]');assert.equal(S.statsMonth,'2026-07');action('month',{d:String(d)});assert.equal(S.statsMonth,'2026-07');}
  hit('[data-act="view-first-month"]');assert.equal(S.statsMonth,'2026-11');assert.equal(S.statsType,'income');assert.ok(pg.querySelector('.type-empty'));assert.equal(metric('expense'),'¥3.00');assert.equal(metric('income'),'¥0.00');assert.equal(pg.querySelector('[data-act="view-first-month"]'),null);
});
run('R03-b','D201删除7月最后记录同样可显式恢复，趋势跟随目标月',()=>{
  mutateOld('delete');assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,true);assert.match(pg.querySelector('.trend-range').textContent,/2026 年 2 月 — 2026 年 7 月/);
  hit('[data-act="view-first-month"]');assert.equal(S.statsMonth,'2026-11');assert.equal(S.statsType,'income');assert.match(pg.querySelector('.trend-range').textContent,/2026 年 6 月 — 2026 年 11 月/);
});
run('R03-c','D201相邻最早月仍可自然前往，不暗跳月份',()=>{
  mutateOld('delete','2026-10');assert.equal(S.statsMonth,'2026-10');assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,false);
  hit('[data-act="month"][data-d="1"]');assert.equal(S.statsMonth,'2026-11');assert.equal(S.statsType,'income');
  reset(normal);stats('2026-11');hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,'2026-10');assert.equal(pg.querySelector('[data-act="view-first-month"]'),null);hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,'2026-09');
});
run('R03-d','删全库最后一笔回全空且无不存在的恢复出口',()=>{
  reset([entry('only','2026-07-01',100,'c_salary','income')]);stats('2026-07','income');hit('.rankrow');hit('[data-act="open-entry"]');hit('[data-act="del-entry"]');hit('[data-act="do-del"]');
  assert.equal(S.page,'home');assert.equal(S.entries.length,0);hit('.section-head [data-act="go-stats"]');assert.equal(S.statsMonth,'2026-11');assert.equal(pg.querySelector('[data-act="view-first-month"]'),null);assert.equal(pg.querySelector('.bars'),null);assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);assert.equal(pg.querySelector('[data-act="month"][data-d="1"]').disabled,true);
});
run('R04-a','仅本月30笔的前置往月入口进入当前统计',()=>{
  reset(Array.from({length:30},(_,i)=>entry('t'+i,'2026-11-05',100)));const section=pg.querySelector('.section-head');assert.match(section.textContent,/30 笔/);assert.ok(section.querySelector('[data-act="go-stats"]'));hit('.section-head [data-act="go-stats"]');assert.equal(S.page,'stats');assert.equal(S.statsMonth,'2026-11');assert.equal(S.statsType,'expense');assert.equal(metric('expense'),'¥30.00');
});
run('R04-b','全空/月空入口存在且不造历史/零值图',()=>{
  reset([]);assert.equal(pg.querySelector('.sumcard'),null);hit('.section-head [data-act="go-stats"]');assert.equal(S.statsMonth,'2026-11');assert.equal(pg.querySelector('.bars'),null);
  reset([entry('history','2026-09-01',100)]);assert.equal(metric('expense'),'¥0.00');assert.match(pg.textContent,/这个月还没有账目/);hit('.section-head [data-act="go-stats"]');assert.equal(S.statsMonth,'2026-11');hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,'2026-10');
});
console.log('\nInitialization/event errors '+JSON.stringify(errors));
console.log('RESULT '+results.filter(x=>x.status==='PASS').length+' passed / '+results.filter(x=>x.status==='FAIL').length+' failed');
console.log(JSON.stringify({version:'2026-11-05-4 revision 1',sha256:hash,scope:'targeted-isolated-jsdom-only',errors,results},null,2));
dom.window.close();process.exitCode=results.some(x=>x.status==='FAIL')?1:0;

