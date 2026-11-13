/* Independent reviewer C-013; cases chosen in independent-plan.md before author tests were read.
 * Harness technique (full inline JS in jsdom, fake clock) follows the project's author harness.
 * Assertions/sequences below are reviewer-authored. No browser/render/network or real-device evidence.
 */
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('node:assert/strict'),crypto=require('crypto');
const {JSDOM,VirtualConsole}=require('jsdom');
const root=path.resolve(__dirname,'../../../../..'),file=path.join(root,'prototype/index.html'),html=fs.readFileSync(file,'utf8');
const faults=[],vc=new VirtualConsole();vc.on('jsdomError',e=>faults.push(e.message));
const dom=new JSDOM(html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,''),{url:'https://review.invalid/',runScripts:'dangerously',virtualConsole:vc});
const c=dom.getInternalVMContext(),doc=c.document;let clock=Date.parse('2026-11-06T12:00:00+08:00'),counter=0;const pending=new Map(),RealDate=Date;
c.Date=class extends RealDate{constructor(...args){super(...(args.length?args:[clock]));}static now(){return clock;}};
c.setTimeout=(fn,delay)=>{const id=++counter;pending.set(id,{fn,at:clock+Number(delay||0)});return id;};c.clearTimeout=id=>pending.delete(id);c.setInterval=()=>0;c.clearInterval=()=>{};
vm.runInContext(fs.readFileSync(path.join(root,'prototype/core.js'),'utf8'),c);
vm.runInContext([...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1],c);
const t=c.__M_TODO__,w=c.__M_WEIGHT__,tp=doc.querySelector('#pg-todo'),wp=doc.querySelector('#pg-weight');let passed=0,failed=0;
function test(name,fn){try{fn();passed++;console.log('PASS '+name);}catch(e){failed++;console.log('FAIL '+name+'\n  '+e.message);}}
function pick(scope,selector){const e=scope.querySelector(selector);assert.ok(e,'missing DOM '+selector);return e;}
function press(scope,member,args=''){const ns=scope===tp?'TODO':'WEIGHT';pick(scope,'[onclick="__M_'+ns+'__.'+member+'('+args+')"]').click();}
function enter(scope,selector,value,event='input'){const e=pick(scope,selector);e.value=value;e.dispatchEvent(new c.Event(event,{bubbles:true}));}
function tick(ms){clock+=ms;for(const [id,v] of [...pending])if(v.at<=clock){pending.delete(id);v.fn();}}
function init(module,rows=[]){pending.clear();c.__MERGE_NAV__.exit();vm.runInContext('MODULE_SETTINGS_RETURN=null',c);if(module==='todo'){t.resetSession();t.S.tasks=rows;t.S.tab='today';t.S.view='list';t.S.readFailure=false;t.render();c.__MERGE_NAV__.show('todo');}else{w.resetSession();w.S.records=rows;w.S.settings={displayUnit:'kg',heightCm:170,targetWeightG:null,targetDate:null};w.S.view='home';w.S.tab='home';w.S.statsRange=30;w.S.fault=false;w.S.aiKeyReady=true;w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});}}
function task(id,due=null,more={}){return {id,title:id,note:'',dueISO:due,repeat:'none',done:false,doneAt:null,createdAt:'2026-11-01T00:00:00Z',source:'manual',rawText:null,...more};}
function record(id,date='2026-11-06',weightG=67500,more={}){return {id,date,weightG,unit:'kg',note:'',source:'manual',rawText:null,edited:false,createdAt:'2026-11-06T00:00:00Z',...more};}

console.log('Round 2 targeted impact / SHA256 '+crypto.createHash('sha256').update(html).digest('hex'));
// Expectations: F05 target integer grams and save/cancel/date isolation; F02 record endpoints and unit confirmation;
// F07 integer height; F01 <2 thumbnail vs F04 single-point; F02/F07 clear all done scope.
test('R-TW-01 three-unit targets 1g/60000g/500000g survive date-only change and failed retry',()=>{
  for(const unit of ['kg','jin','lb'])for(const grams of [1,60000,500000]){
    init('weight');w.S.settings.targetWeightG=grams;w.S.settings.targetDate='2026-11-20';press(wp,'openSettings');press(wp,'setUnit',"'"+unit+"'");press(wp,'openTarget');
    const text=pick(wp,'#tg-w').value;assert.equal(w.toGrams(Number(text),unit),grams);assert.ok(Number(text)>0);enter(wp,'#tg-d','2026-12-01','change');
    w.S.failNextWrite=true;press(wp,'saveTarget');assert.equal(w.S.settings.targetWeightG,grams);assert.equal(w.S.settings.targetDate,'2026-11-20');assert.equal(pick(wp,'#tg-w').value,text);
    press(wp,'saveTarget');assert.equal(w.S.settings.targetWeightG,grams);assert.equal(w.S.settings.targetDate,'2026-12-01');assert.equal(w.S.records.length,0);
  }
});
test('R-TW-01 cancelled target -> unit change -> reentry uses stored value; real edit is committed',()=>{
  init('weight');w.S.settings.targetWeightG=60000;press(wp,'openSettings');press(wp,'openTarget');enter(wp,'#tg-w','55');enter(wp,'#tg-d','2026-12-03','change');press(wp,'cancelTarget');
  press(wp,'setUnit',"'jin'");press(wp,'openTarget');assert.equal(pick(wp,'#tg-w').value,'120');assert.equal(pick(wp,'#tg-d').value,'');enter(wp,'#tg-w','130');press(wp,'saveTarget');assert.equal(w.S.settings.targetWeightG,65000);
});
test('R-TW-02 legal lb boundary edits preserve grams through unit cancel, date change and failure',()=>{
  for(const grams of [10000,500000]){
    const original=record('edge','2026-11-05',grams,{unit:'lb',source:'voice',rawText:'边界来源'});init('weight',[original]);press(wp,'go',"'list'");pick(wp,'[data-record-id=edge]').click();press(wp,'openEdit',"'edge'");
    const text=w.S.addText;assert.equal(w.toGrams(Number(text),'lb'),grams);assert.equal(pick(wp,'button.save').classList.contains('gray'),false);
    w.pickUnit('kg');press(wp,'cancelUnitChange');assert.equal(w.S.addUnit,'lb');assert.equal(w.S.addText,text);w.setAddNote('仅改备注');w.pickDate('2026-11-04');
    w.S.failNextWrite=true;press(wp,'saveRecord');assert.equal(original.note,'');assert.equal(original.date,'2026-11-05');assert.equal(w.S.addText,text);
    press(wp,'saveRecord');assert.equal(original.weightG,grams);assert.equal(original.unit,'lb');assert.equal(original.note,'仅改备注');assert.equal(original.date,'2026-11-04');assert.equal(original.source,'voice');assert.equal(original.rawText,'边界来源');assert.equal(original.createdAt,'2026-11-06T00:00:00Z');assert.equal(w.S.view,'detail');
  }
});
test('R-TW-03 height endpoints accepted; decimals/outside rejected without dropping draft; blank clears',()=>{
  init('weight');press(wp,'openSettings');
  for(const val of ['50','250']){enter(wp,'#weight-height',val);press(wp,'saveHeight');assert.equal(w.S.settings.heightCm,Number(val));}
  for(const val of ['49','251','170.5']){enter(wp,'#weight-height',val);press(wp,'saveHeight');assert.equal(w.S.settings.heightCm,250);assert.equal(pick(wp,'#weight-height').value,val);assert.match(wp.textContent,/整数/);}
  enter(wp,'#weight-height','');w.S.failNextWrite=true;press(wp,'saveHeight');assert.equal(w.S.settings.heightCm,250);assert.equal(pick(wp,'#weight-height').value,'');press(wp,'saveHeight');assert.equal(w.S.settings.heightCm,null);
});
test('R-TW-04 home 0/1/2 current-window records differs from valid trend singleton',()=>{
  init('weight');assert.equal(wp.querySelectorAll('svg.spark').length,0);assert.match(wp.textContent,/第一次体重/);
  w.S.records=[record('old','2026-09-01')];w.render();assert.equal(wp.querySelectorAll('svg.spark').length,0);assert.match(wp.textContent,/近 30 天没有记录/);
  w.S.records.push(record('today'));w.render();assert.equal(wp.querySelectorAll('svg.spark').length,0);assert.match(wp.textContent,/记 2 条/);press(wp,'go',"'stats'");assert.equal(wp.querySelectorAll('svg.chart circle').length,1);assert.equal(wp.querySelectorAll('svg.chart polyline').length,0);
  w.S.records.push(record('yesterday','2026-11-05'));press(wp,'goTab',"'home'");assert.equal(wp.querySelectorAll('svg.spark').length,1);assert.equal(wp.querySelectorAll('svg.spark circle').length,2);
});
test('R-TW-05 bulk done clear states total+irreversibility; cancel/fail/success preserves draft and unfinished',()=>{
  init('todo',[task('old',null,{done:true,doneAt:'2026-10-01T00:00:00Z'}),task('now'),task('keep')]);press(tp,'openAdd');enter(tp,'#f-title','独立新建草稿');press(tp,'cancelAdd');press(tp,'complete',"'now'");press(tp,'setTab',"'done'");press(tp,'clearDone');
  assert.match(pick(tp,'.mask .sheet').textContent,/全部 2 条.*不可恢复/s);press(tp,'cancelConfirm');assert.equal(t.S.tasks.length,3);assert.ok(t.S.undo);
  press(tp,'clearDone');t.S.failNextWrite=true;press(tp,'doClear');assert.equal(t.S.tasks.length,3);assert.equal(t.S.newDraft.title,'独立新建草稿');assert.ok(t.S.overlay);
  press(tp,'doClear');assert.deepEqual(Array.from(t.S.tasks,x=>x.id),['keep']);assert.equal(t.S.newDraft.title,'独立新建草稿');assert.equal(t.S.undo,null);assert.equal(t.S.tab,'done');t.undo();assert.deepEqual(Array.from(t.S.tasks,x=>x.id),['keep']);
});
test('ERROR collection no unhandled errors in targeted impacts',()=>assert.deepEqual(faults,[]));
console.log('RESULT '+passed+' passed; '+failed+' failed. Targeted isolated JS/DOM; no real UI or visuals.');dom.window.close();process.exitCode=failed?1:0;
