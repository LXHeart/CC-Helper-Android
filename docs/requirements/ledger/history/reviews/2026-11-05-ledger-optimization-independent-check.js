/* Independent review, round 1. No browser, network, file URL, screenshot or real click.
 * Expectations were recorded before implementation was read in independent-plan.md.
 * Run: TZ=Asia/Shanghai node docs/requirements/ledger/history/reviews/2026-11-05-ledger-optimization-independent-check.js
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

run('I-01','月份/类型/整数分与结余独立数据',()=>{
  reset(normal); stats('2026-09'); assert.equal(metric('expense'),'¥1,250.00');assert.equal(metric('income'),'¥2,000.00');assert.equal(metric('balance'),'¥750.00');
  hit('[data-act="stype"][data-type="income"]');assert.equal(metric('expense'),'¥1,250.00');assert.equal(metric('income'),'¥2,000.00');assert.equal(metric('balance'),'¥750.00');
  ledger.go('home');assert.equal(metric('expense'),'¥1.23');assert.equal(pg.querySelectorAll('.eitem').length,1);
});
run('I-02','逐月包含空档、最早/月末界限',()=>{
  reset(normal);stats('2026-09');hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,'2026-08');assert.match(pg.textContent,/这个月还没有账目/);
  hit('[data-act="month"][data-d="-1"]');assert.equal(S.statsMonth,'2026-07');assert.equal(pg.querySelector('[data-act="month"][data-d="-1"]').disabled,true);
  action('month',{d:'-1'});assert.equal(S.statsMonth,'2026-07');stats('2026-11');action('month',{d:'1'});assert.equal(S.statsMonth,'2026-11');
});
run('I-03','所选月决定六个月趋势，空柱为零',()=>{
  reset(normal);stats('2026-09');const labels=[...pg.querySelectorAll('.barcol')].map(x=>x.getAttribute('aria-label'));
  assert.equal(labels.length,6);assert.match(labels[0],/2026 年 4 月/);assert.match(labels[5],/2026 年 9 月/);
  assert.match(pg.querySelector('.trend-range').textContent,/2026 年 4 月 — 2026 年 9 月/);
  assert.ok([...pg.querySelectorAll('.empty-bar')].every(x=>x.style.height==='0px'));
});
run('I-04','类型空/月空/全库空语义',()=>{
  reset([entry('salary','2026-10-05',500000,'c_salary','income')]);stats('2026-10');assert.ok(pg.querySelector('.type-empty'));assert.equal(pg.querySelector('.donut'),null);
  hit('[data-act="stype"][data-type="income"]');assert.equal(metric('income'),'¥5,000.00');stats('2026-11');assert.match(pg.textContent,/这个月还没有账目/);assert.ok(pg.querySelector('.bars'));
  reset([]);stats('2026-11');assert.match(pg.textContent,/还没有账目/);assert.equal(pg.querySelector('.bars'),null);
});
run('I-05','合法金额端点/精确分值/k值',()=>{
  reset([]);hit('[data-act="go-add"]');digits('9999999.99');category('c_food');save();assert.equal(S.entries[0].amountFen,999999999);
  hit('[data-act="go-add"]');digits('0.01');category('c_food');save();assert.equal(S.entries[0].amountFen,1);
  hit('[data-act="go-add"]');digits('0');assert.equal(pg.querySelector('[data-act="save"]').disabled,true);
  reset([entry('k','2026-11-05',100050)]);stats('2026-11');assert.equal(pg.querySelector('.barcol.cur .v').textContent,'1.0k');assert.match(pg.querySelector('.barcol.cur').getAttribute('aria-label'),/¥1,000.50/);
});
run('I-06a','同额尾差与固定排序，合并相加一致',()=>{
  reset([entry('c','2026-11-01',100,'c_shopping'),entry('b','2026-11-01',100,'c_transit'),entry('a','2026-11-01',100,'c_food')]);stats('2026-11');
  assert.deepEqual([...pg.querySelectorAll('.rankrow .pc')].map(x=>x.textContent),['33.4%','33.3%','33.3%']);
  const cats=['c_food','c_transit','c_shopping','c_daily','c_home','c_medical','c_other_exp'];
  reset(cats.map((c,i)=>entry('c'+i,'2026-11-02',(7-i)*100,c)));stats('2026-11');
  const rows=[...pg.querySelectorAll('.rankrow')];assert.equal(rows.length,7);
  const pct=rows.map(x=>Math.round(Number(x.querySelector('.pc').textContent.replace('%',''))*10));assert.equal(pct.reduce((a,b)=>a+b,0),1000);
  assert.match(pg.querySelector('.donutnote').textContent,new RegExp(((pct[5]+pct[6])/10).toFixed(1).replace('.','\\.')+'%'));
  assert.match(pg.querySelector('.donutnote').textContent,/¥3.00/);assert.equal(pg.querySelector('.donutnote [data-act]'),null);
  hit('.rankrow[data-cat="c_other_exp"]');assert.equal(S.drill,'c_other_exp');assert.match(pg.textContent,/1 笔/);
});
run('I-06b','其他类阈值恰30%与超过30%',()=>{
  reset([entry('o','2026-11-01',3000,'c_other_exp'),entry('f','2026-11-01',7000)]);stats('2026-11');assert.equal(pg.querySelector('.notebox'),null);
  S.entries[0].amountFen=3001;ledger.render();assert.match(pg.querySelector('.notebox').textContent,/1 笔/);
});
run('I-07a','收入历史分类编辑到另月支出后保留返程',()=>{
  reset(normal);stats('2026-09','income');hit('.rankrow[data-cat="c_salary"]');hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');
  hit('[data-act="type"][data-type="expense"]');category('c_transit');S.form.date='2026-08-31';ledger.render();save();
  assert.equal(S.page,'detail');assert.equal(S.sel,'sepinc');const edited=S.entries.find(x=>x.id==='sepinc');assert.equal(edited.createdAt,1);assert.equal(edited.source,'manual');assert.equal(edited.edited,true);
  hit('[data-act="back"]');assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,'2026-09');assert.equal(S.statsType,'income');assert.equal(S.drill,'c_salary');assert.match(pg.textContent,/这个分类暂无账目/);
  hit('[data-act="back-stats"]');assert.equal(S.statsMonth,'2026-09');assert.equal(S.statsType,'income');
});
run('I-07b','最早月移空后的下一月有可执行结果',()=>{
  reset([entry('jul','2026-07-01',100),entry('nov','2026-11-01',200)]);stats('2026-07');hit('.rankrow');hit('[data-act="open-entry"]');hit('[data-act="edit-entry"]');
  S.form.date='2026-11-02';ledger.render();save();hit('[data-act="back"]');hit('[data-act="back-stats"]');assert.equal(S.statsMonth,'2026-07');
  const next=pg.querySelector('[data-act="month"][data-d="1"]');
  if(!next.disabled){hit('[data-act="month"][data-d="1"]');
    assert.notEqual(S.statsMonth,'2026-07','enabled next-month must move from preserved July empty state (new earliest November)');}
});
run('I-08','删除取消/失败/成功与原分类空态',()=>{
  reset([entry('old','2026-09-03',500,'c_transit'),entry('now','2026-11-01',100)]);stats('2026-09');hit('.rankrow');hit('[data-act="open-entry"]');
  hit('[data-act="del-entry"]');hit('[data-act="close-ov"]');assert.equal(S.entries.length,2);
  S.failNextDelete=true;hit('[data-act="del-entry"]');hit('[data-act="do-del"]');assert.equal(S.entries.length,2);assert.equal(S.page,'detail');
  hit('[data-act="del-entry"]');hit('[data-act="do-del"]');assert.equal(S.entries.length,1);assert.equal(S.page,'catDetail');assert.equal(S.statsMonth,'2026-09');assert.match(pg.textContent,/这个分类暂无账目/);
});
run('I-09a','补记往月明确业务归属及入口',()=>{
  reset([entry('now','2026-11-01',1)]);hit('[data-act="go-add"]');digits('38.50');category('c_food');S.form.date='2026-09-30';ledger.render();save();
  assert.equal(S.entries[0].amountFen,3850);assert.equal(S.entries[0].date,'2026-09-30');assert.equal(pg.querySelectorAll('.eitem').length,1);
  hit('[data-act="view-saved-month"]');assert.equal(S.statsMonth,'2026-09');assert.equal(S.statsType,'expense');assert.equal(metric('expense'),'¥38.50');
});
run('I-09b','总览快捷取消返回且不写记录',()=>{
  reset([]);ctx.__MERGE_NAV__.exit();hit('[data-act="quick-ledger"]',doc);assert.equal(S.page,'add');digits('19');
  hit('[data-act="back"]');assert.equal(ctx.__MERGE_NAV__.current(),null);assert.equal(S.entries.length,0);
});
run('I-09c','历史空月新增取消回原统计',()=>{
  reset(normal);stats('2026-08','income');hit('[data-act="go-add"]');digits('12');hit('[data-act="back"]');
  assert.equal(S.page,'stats','F-02 says unsaved add returns original entry');assert.equal(S.statsMonth,'2026-08');assert.equal(S.statsType,'income');assert.equal(S.entries.length,normal.length);
});
run('I-10','缺项/切类型/保存失败/防重复',()=>{
  reset([]);hit('[data-act="go-add"]');assert.match(pg.querySelector('#ledgerSaveReason').textContent,/请输入金额/);digits('1.23');assert.match(pg.querySelector('#ledgerSaveReason').textContent,/请选择分类/);category('c_food');
  hit('[data-act="type"][data-type="income"]');assert.equal(S.form.amount,'1.23');assert.equal(S.form.cat,'');category('c_salary');S.failNextSave=true;save();assert.equal(S.entries.length,0);assert.equal(S.form.amount,'1.23');assert.equal(S.form.cat,'c_salary');
  hit('[data-act="save"]');hit('[data-act="save"]');flush();assert.equal(S.entries.length,1);
});
run('I-11a','AI禁用/设置返程保留表单',()=>{
  reset([]);S.aiKey=false;ledger.render();assert.equal(pg.querySelector('[data-act="go-voice"]').disabled,true);assert.equal(pg.querySelector('[data-act="go-image"]').disabled,true);
  hit('[data-act="go-add"]');digits('29');category('c_food');hit('[data-act="go-key-settings"]');hit('[data-act="back"]');assert.equal(S.page,'add');assert.equal(S.form.amount,'29');assert.equal(S.form.cat,'c_food');
});
run('I-11b','首页新识别入口不继承已取消的上次手填',()=>{
  const observed=[];
  for(const channel of ['voice','image']){
    reset([]);hit('[data-act="go-add"]');digits('29');category('c_food');hit('[data-act="back"]');assert.equal(S.page,'home');
    hit('[data-act="go-'+channel+'"]');const openAmount=S.form.amount;
    if(channel==='voice'){S.scnVoice='normal';hit('[data-act="start-record"]');hit('[data-act="stop-record"]');flush(650);}
    else{S.scnImage='normal';hit('[data-act="pick-image"][data-kind="screenshot"]');flush(500);}
    const recognizedFen=(channel==='voice'?S.voice.fields:S.image.fields).amountFen;
    hit('[data-act="apply-'+channel+'"]');const appliedAmount=S.form.amount;save();
    observed.push({channel,openAmount,recognizedFen,appliedAmount,savedFen:S.entries[0].amountFen});
  }
  console.log('  Recognition new-session evidence '+JSON.stringify(observed));
  assert.ok(observed.every(x=>x.openAmount===''&&x.savedFen===x.recognizedFen),'home recognition inherited canceled input: '+JSON.stringify(observed));
});
run('I-12','日历浏览取消与未来日期防护',()=>{
  reset([]);hit('[data-act="go-add"]');hit('[data-act="pick-date"]');hit('[data-act="date-month"][data-d="-1"]');hit('[data-act="close-ov"]');assert.equal(S.form.date,'2026-11-05');
  hit('[data-act="pick-date"]');assert.equal(pg.querySelector('[data-act="date-month"][data-d="1"]').disabled,true);const future=pg.querySelector('[aria-label="2026-11-06"]');assert.equal(future.disabled,true);
  action('pick-date-val',{d:'2026-11-06',src:'form'});assert.equal(S.form.date,'2026-11-05');
});
run('I-13','备注50字符/输入节点稳定（不验证实际布局）',()=>{
  reset([]);hit('[data-act="go-add"]');hit('[data-act="toggle-note"]');const input=pg.querySelector('[data-act="note"]');input.focus();input.value='汉'.repeat(48)+'😀😀😀';input.dispatchEvent(new ctx.Event('input',{bubbles:true}));
  assert.equal(Array.from(S.form.note).length,50);assert.equal(pg.querySelector('[data-act="note"]'),input);assert.equal(doc.activeElement,input);assert.equal(pg.querySelector('#ledgerNoteCount').textContent,'50/50');
});
run('I-02b','仅有当月账仍有明细标题往月入口',()=>{
  reset(Array.from({length:30},(_,i)=>entry('today'+i,'2026-11-05',100)));assert.ok(pg.querySelector('.section-head [data-act="go-stats"]'),'F-01-AC-11 and layout item 5 require the visible title-area action');
});
console.log('\nInitialization/event errors '+JSON.stringify(errors));
console.log('RESULT '+results.filter(x=>x.status==='PASS').length+' passed / '+results.filter(x=>x.status==='FAIL').length+' failed');
console.log(JSON.stringify({version:'2026-11-05-4',sha256:hash,scope:'isolated-jsdom-only',errors,results},null,2));
dom.window.close();
process.exitCode = results.some(x=>x.status==='FAIL') ? 1 : 0;
