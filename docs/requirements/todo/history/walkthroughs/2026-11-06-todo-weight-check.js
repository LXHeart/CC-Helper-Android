/** 2026-11-06-1 / D-203. Isolated Node VM + jsdom only.
 * Expected results derive from todo/weight F/AC, not from current implementation.
 * No browser, screenshot, network, real storage, microphone, or layout evidence.
 * Run: TZ=Asia/Shanghai node docs/requirements/todo/history/walkthroughs/2026-11-06-todo-weight-check.js
 */
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('node:assert/strict'),crypto=require('crypto');
const {JSDOM,VirtualConsole}=require('jsdom');
const root=path.resolve(__dirname,'../../../../..');
const file=process.env.PROTOTYPE_FILE||path.join(root,'prototype/index.html');const html=fs.readFileSync(file,'utf8'),code=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1];
const errors=[],vc=new VirtualConsole();vc.on('jsdomError',e=>errors.push(e.message));
const dom=new JSDOM(html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,''),{url:'http://prototype.local/',runScripts:'dangerously',virtualConsole:vc});
const c=dom.getInternalVMContext(),doc=dom.window.document;let now=Date.parse('2026-11-06T10:00:00+08:00'),tid=0,timers=new Map();const RealDate=Date;
c.Date=class extends RealDate{constructor(...args){super(...(args.length?args:[now]));}static now(){return now;}};
c.setTimeout=(fn,ms)=>{timers.set(++tid,{fn,at:now+(Number(ms)||0)});return tid;};c.clearTimeout=id=>timers.delete(id);c.setInterval=()=>0;c.clearInterval=()=>{};
vm.runInContext(fs.readFileSync(path.join(root,'prototype/core.js'),'utf8'),c,{filename:'core.js'});vm.runInContext(code,c,{filename:'prototype.js'});
const t=c.__M_TODO__,w=c.__M_WEIGHT__,tp=doc.querySelector('#pg-todo'),wp=doc.querySelector('#pg-weight');let passed=0,failed=[];
function check(name,fn){try{fn();passed++;console.log('PASS '+name);}catch(e){failed.push(name+': '+e.message);console.log('FAIL '+name+'\n'+e.stack);}}
function el(q,scope=doc){const e=scope.querySelector(q);assert.ok(e,'missing '+q);return e;}
function hit(q,scope=doc){const e=el(q,scope);e.click();return e;}
function callButton(name,scope,args=''){return hit('[onclick="__M_'+(scope===tp?'TODO':'WEIGHT')+'__.'+name+'('+args+')"]',scope);}
function input(q,value,scope,event='input'){const e=el(q,scope);e.value=value;e.dispatchEvent(new c.Event(event,{bubbles:true}));}
function advance(ms){const end=now+ms;while(true){const due=[...timers].filter(([,t])=>t.at<=end).sort((a,b)=>a[1].at-b[1].at)[0];if(!due)break;now=due[1].at;timers.delete(due[0]);due[1].fn();}now=end;}
function base(){timers.clear();now=Date.parse('2026-11-06T10:00:00+08:00');c.__MERGE_NAV__.exit();vm.runInContext('MODULE_SETTINGS_RETURN=null',c);}
function todo(tasks=[]){base();t.resetSession();t.S.tasks=tasks;t.S.view='list';t.S.tab='today';t.S.toast=null;t.S.scenario='std';t.render();c.__MERGE_NAV__.show('todo');}
function weight(records=[]){base();w.resetSession();w.S.records=records;w.S.view='home';w.S.tab='home';w.S.statsRange=30;w.S.fault=false;w.S.toast=null;w.S.scenario='std';w.S.aiKeyReady=true;w.S.settings={heightCm:null,displayUnit:'kg',targetWeightG:null,targetDate:null};w.render();c.__MERGE_NAV__.show('weight',{skipOnboard:true});}
function task(id,dueISO=null,more={}){return {id,title:'任务 '+id,note:'',dueISO,repeat:'none',done:false,doneAt:null,createdAt:'2026-10-01T00:00:00Z',source:'manual',rawText:null,...more};}
function record(id,date='2026-11-06',g=67000,more={}){return {id,date,weightG:g,unit:'kg',note:'',source:'manual',rawText:null,edited:false,createdAt:'2026-11-06T00:00:00Z',...more};}
function title(s){input('#f-title',s,tp);}
function key(s){for(const k of s)callButton('key',wp,JSON.stringify(k).replaceAll('"',"'"));}
function newWeight(s){callButton('openAdd',wp);key(s);}
function wVoice(scenario='std'){w.S.scenario=scenario;callButton('startRec',wp);callButton('stopRec',wp);advance(700);}
function tVoice(scenario='std'){t.S.scenario=scenario;callButton('startRec',tp);callButton('stopRec',tp);advance(450);}
console.log('Version 2026-11-06-1 / SHA-256 '+crypto.createHash('sha256').update(html).digest('hex'));
check('BOOT inline modules initialize without errors',()=>{assert.ok(t&&w);assert.deepEqual(Array.from(c.__MERGE_MODULE_ERRORS__||[]),[]);});
check('TODO F01-15/16 draft resumes explicitly; restart cancel/confirm; saved next session blank',()=>{
  todo([task('future','2026-11-09')]);callButton('setTab',tp,"'future'");t.setScroll(230);callButton('openAdd',tp);title('草稿 A');callButton('cancelAdd',tp);assert.equal(t.S.tab,'future');assert.equal(t.getScroll(),230);callButton('openAdd',tp);assert.equal(el('#f-title',tp).value,'草稿 A');assert.match(tp.textContent,/继续草稿/);callButton('askRestart',tp);callButton('cancelConfirm',tp);assert.equal(t.S.draft.title,'草稿 A');callButton('askRestart',tp);callButton('doClear',tp);assert.equal(t.S.draft.title,'');title('正式任务');callButton('save',tp);assert.equal(t.S.tasks.length,2);callButton('openAdd',tp);assert.equal(t.S.draft.title,'');assert.equal(t.S.draft.rawText,null);
});
check('TODO F01-17 editing uses independent copy; cancel does not write; date move preserves identity/source',()=>{
  const b=task('b','2026-11-06',{source:'voice',rawText:'原文 B'});todo([b]);callButton('openAdd',tp);title('独立草稿 A');callButton('cancelAdd',tp);hit('[data-task-id="b"] .task-open',tp);callButton('openEdit',tp,"'b'");title('编辑但取消');callButton('cancelAdd',tp);assert.equal(b.title,'任务 b');assert.equal(t.S.view,'detail');callButton('openEdit',tp,"'b'");input('input[type=date]','2026-11-10',tp,'change');callButton('save',tp);assert.equal(t.S.tasks.length,1);assert.equal(b.source,'voice');assert.equal(b.rawText,'原文 B');assert.equal(b.createdAt,'2026-10-01T00:00:00Z');assert.equal(t.S.view,'detail');callButton('backDetail',tp);assert.equal(t.S.tab,'future');assert.ok(el('[data-task-id=b]',tp));callButton('openAdd',tp);assert.equal(t.S.draft.title,'独立草稿 A');
});
check('TODO F01-18/19 F06-13/15 voice auxiliary return protects explicit empty values and source',()=>{
  todo([task('f','2026-11-10')]);callButton('setTab',tp,"'future'");t.setScroll(170);callButton('openAdd',tp);title('我手填的标题');callButton('setDraft',tp,"'dueISO', null");callButton('setDraft',tp,"'repeat','none'");callButton('openVoice',tp);callButton('cancelVoice',tp);assert.equal(t.S.view,'add');callButton('openVoice',tp);callButton('startRec',tp);callButton('cancelVoice',tp);assert.equal(t.S.draft.title,'我手填的标题');callButton('openVoice',tp);tVoice();assert.match(tp.textContent,/已保留你填写或选择的/);callButton('applyVoice',tp);assert.equal(t.S.draft.title,'我手填的标题');assert.equal(t.S.draft.dueISO,null);assert.equal(t.S.draft.repeat,'none');assert.equal(t.S.tasks.length,1);callButton('cancelAdd',tp);assert.equal(t.S.tab,'future');assert.equal(t.getScroll(),170);
});
check('TODO F06-14 cancelled delayed result cannot resurrect review or overwrite next session',()=>{
  todo();callButton('openVoice',tp);callButton('startRec',tp);callButton('stopRec',tp);callButton('cancelVoice',tp);title('下一段手填');callButton('openVoice',tp);advance(450);assert.equal(t.S.voice.step,'idle');assert.equal(t.S.overlay,null);assert.equal(t.S.draft.title,'下一段手填');assert.equal(t.S.tasks.length,0);
});
check('TODO F06-16 empty recognition and permission denial have manual routes',()=>{
  for(const scenario of ['empty','fail','permission','noKey']){todo();callButton('openVoice',tp);t.S.scenario=scenario;callButton('startRec',tp);if(!['permission','noKey'].includes(scenario)){callButton('stopRec',tp);advance(450);}if(scenario==='permission')assert.match(tp.textContent,/去设置（演示）/);callButton('cancelVoice',tp);title('手动记录');callButton('save',tp);assert.equal(t.S.tasks.length,1);}
});
check('TODO F02-13/15 empty filter is not empty library; rolling168h endpoints and old clear count',()=>{
  todo([task('f','2026-11-12')]);assert.match(tp.textContent,/今天没有待办/);assert.equal(tp.querySelectorAll('.tabs button').length,3);const records=[task('atStart',null,{done:true,doneAt:new Date(now-168*3600000).toISOString()}),task('before',null,{done:true,doneAt:new Date(now-168*3600000-1).toISOString()}),task('now',null,{done:true,doneAt:new Date(now).toISOString()}),task('after',null,{done:true,doneAt:new Date(now+1).toISOString()})];t.S.tasks=records;t.render();callButton('setTab',tp,"'done'");assert.equal(tp.querySelectorAll('.task').length,2);callButton('clearDone',tp);assert.equal(t.S.overlay.n,4);
});
check('TODO F03-10/11/12 repeated completion, latest undo, failure, deletion invalidation',()=>{
  todo([task('a','2026-10-16',{repeat:'weekly'}),task('b','2026-11-06')]);callButton('complete',tp,"'a'");assert.equal(t.S.tasks.filter(x=>x.source==='repeat')[0].dueISO,'2026-11-06');callButton('complete',tp,"'b'");callButton('undo',tp);assert.equal(t.S.tasks.find(x=>x.id==='a').done,true);assert.equal(t.S.tasks.find(x=>x.id==='b').done,false);t.S.failNextWrite=true;callButton('complete',tp,"'b'");assert.equal(t.S.tasks.find(x=>x.id==='b').done,false);callButton('complete',tp,"'b'");callButton('setTab',tp,"'done'");callButton('clearDone',tp);callButton('doClear',tp);assert.equal(t.S.undo,null);t.undo();assert.equal(t.S.tasks.some(x=>x.id==='a'||x.id==='b'),false);
});
check('TODO F03-10 undo window 4999ms succeeds, 5000ms expires',()=>{
  todo([task('one','2026-11-06')]);callButton('complete',tp,"'one'");assert.match(tp.textContent,/今天没有待办/);advance(4999);callButton('undo',tp);assert.equal(t.S.tasks[0].done,false);callButton('complete',tp,"'one'");advance(5000);assert.equal(tp.querySelector('.undobar'),null);assert.equal(t.S.tasks[0].done,true);
});
check('TODO F01-20 new/edit write failures preserve fields; vanished edit returns legal list',()=>{
  todo([task('b')]);callButton('openAdd',tp);title('待保存');t.S.failNextWrite=true;callButton('save',tp);assert.equal(t.S.tasks.length,1);assert.equal(t.S.draft.title,'待保存');callButton('save',tp);assert.equal(t.S.tasks.length,2);hit('[data-task-id=b] .task-open',tp);callButton('openEdit',tp,"'b'");title('待修改');t.S.failNextWrite=true;callButton('save',tp);assert.equal(t.S.tasks.find(x=>x.id==='b').title,'任务 b');t.S.tasks=t.S.tasks.filter(x=>x.id!=='b');callButton('save',tp);assert.equal(t.S.view,'list');assert.equal(t.S.tasks.length,1);
});
check('TODO F04-10/11 alert targets today when no overdue; current local day refreshes',()=>{
  todo([task('one','2026-11-06')]);callButton('setTab',tp,"'future'");callButton('jumpToday',tp);assert.ok(el('[data-task-id=one].flash',tp));now=Date.parse('2026-11-07T01:00:00+08:00');c.dispatchEvent(new c.Event('focus'));assert.match(tp.textContent,/逾期 1 天/);assert.match(tp.textContent,/已逾期/);
});
check('TODO F07-09/10 F08-10 App settings and export cancel restore filter/scroll; module clear respects failure',()=>{
  todo([task('f','2026-11-10')]);callButton('setTab',tp,"'future'");t.setScroll(260);callButton('openAdd',tp);title('保留草稿');callButton('cancelAdd',tp);const weights=w.S.records.length;callButton('openSettings',tp);assert.equal(c.__MERGE_NAV__.current(),null);hit('#moduleTodoSettings [onclick="__MODULE_SETTINGS__.openTodoExport()"]');assert.match(el('#moduleTodoJSON').value,/任务 f/);hit('#modal [data-act=cancel]');hit('#viewport [data-act=back]');assert.equal(t.S.tab,'future');assert.equal(t.getScroll(),260);callButton('openSettings',tp);hit('#moduleTodoSettings [onclick="__MODULE_SETTINGS__.askClearTodo()"]');t.S.failNextWrite=true;hit('#modal [onclick="__MODULE_SETTINGS__.clearTodo()"]');assert.equal(t.S.tasks.length,1);assert.equal(t.S.newDraft.title,'保留草稿');hit('#modal [onclick="__MODULE_SETTINGS__.clearTodo()"]');assert.equal(t.S.tasks.length,0);assert.equal(t.S.newDraft,null);assert.equal(w.S.records.length,weights);hit('#viewport [data-act=back]');callButton('openAdd',tp);assert.equal(t.S.draft.title,'');
});
check('TODO F08-09 overview quick returns overview and resumes same explicit draft from list',()=>{
  todo();c.__MERGE_NAV__.exit();hit('[data-act=quick-todo]');title('来自总览');callButton('openVoice',tp);callButton('cancelVoice',tp);assert.equal(t.S.view,'add');callButton('cancelAdd',tp);assert.equal(c.__MERGE_NAV__.current(),null);hit('[data-act=overview-view][data-target-module=todo]');callButton('openAdd',tp);assert.equal(t.S.draft.title,'来自总览');assert.match(tp.textContent,/继续草稿/);
});
check('WEIGHT F01-15/16 home dates, empty target and all-record entry',()=>{
  weight([record('old','2026-11-05')]);assert.match(wp.textContent,/今天还没记/);assert.match(wp.textContent,/上次记录 · 2026-11-05/);assert.equal(wp.querySelector('.weight-actions').children.length,2);w.S.records=[];w.S.settings.targetWeightG=60000;w.render();assert.match(wp.textContent,/目标已保存/);callButton('go',wp,"'list'");assert.match(wp.textContent,/还没有记录/);assert.ok(el('[onclick="__M_WEIGHT__.openAdd()"]',wp));
});
check('WEIGHT F02-22 list source cancel/save and next session blank; overview save home',()=>{
  weight([record('old','2026-11-05')]);callButton('go',wp,"'list'");w.setScroll(210);newWeight('61.2');callButton('cancelAdd',wp);assert.equal(w.S.view,'list');assert.equal(w.getScroll(),210);newWeight('62.3');callButton('saveRecord',wp);assert.equal(w.S.view,'list');assert.equal(w.S.records.length,2);callButton('openAdd',wp);assert.equal(w.S.addText,'');assert.equal(w.S.addDate,'2026-11-06');callButton('cancelAdd',wp);c.__MERGE_NAV__.exit();hit('[data-act=quick-weight]');key('64');callButton('saveRecord',wp);assert.equal(w.S.view,'home');assert.equal(w.S.records.length,3);
});
check('WEIGHT F02-23 F06-14 edit cancellation/isolation preserves provenance and relocated identity',()=>{
  const r=record('v','2026-11-05',67132,{unit:'lb',source:'voice',rawText:'148磅'});weight([r]);callButton('go',wp,"'list'");hit('[data-record-id=v]',wp);callButton('openEdit',wp,"'v'");key('9');callButton('cancelAdd',wp);assert.equal(r.weightG,67132);callButton('openEdit',wp,"'v'");w.S.addDate='2026-11-04';callButton('saveRecord',wp);assert.equal(w.S.view,'detail');assert.equal(r.id,'v');assert.equal(r.source,'voice');assert.equal(r.rawText,'148磅');assert.equal(r.createdAt,'2026-11-06T00:00:00Z');assert.equal(r.edited,true);callButton('backDetail',wp);assert.equal(w.S.view,'list');assert.equal(w.S.records.length,1);callButton('openAdd',wp);assert.equal(w.S.addText,'');assert.equal(w.S.editingId,null);
});
check('WEIGHT F02-24/25 unit quantization, integer lb, endpoints, raw out-of-range and retry',()=>{
  for(const [text,unit,expected] of [['135.55','jin',67800],['148','lb',67132],['10','kg',10000],['500','kg',500000],['9.999','kg',null],['500.001','kg',null]]){weight();callButton('openAdd',wp);w.S.addText=text;w.S.addUnit=unit;w.render();callButton('saveRecord',wp);if(expected===null){assert.equal(w.S.records.length,0);assert.equal(w.S.addText,text);}else assert.equal(w.S.records[0].weightG,expected);}
  weight();newWeight('67.55');w.S.failNextWrite=true;callButton('saveRecord',wp);assert.equal(w.S.records.length,0);assert.equal(w.S.addText,'67.55');callButton('saveRecord',wp);assert.equal(w.S.records.length,1);assert.equal(w.S.records[0].weightG,67600);
});
check('WEIGHT F03-17/19 form voice return preserves entered value+unit/date/note and cancels to source',()=>{
  weight([record('old')]);callButton('go',wp,"'list'");newWeight('135');w.S.addUnit='jin';w.S.addDate='2026-11-05';w.S.addDateTouched=true;w.S.addNote='手填备注';w.S.addNoteOpen=true;w.render();callButton('openVoiceFromAdd',wp);callButton('cancelVoice',wp);assert.equal(w.S.view,'add');callButton('openVoiceFromAdd',wp);wVoice();assert.match(wp.textContent,/已保留你填写或选择的体重和单位、日期、备注/);callButton('applyVoice',wp);assert.equal(w.S.addText,'135');assert.equal(w.S.addUnit,'jin');assert.equal(w.S.addDate,'2026-11-05');assert.equal(w.S.addNote,'手填备注');assert.equal(w.S.records.length,1);callButton('cancelAdd',wp);assert.equal(w.S.view,'list');
});
check('WEIGHT F03-18 missing/future voice date blocks home commit; edited valid date saves once',()=>{
  for(const scenario of ['noDate','future']){weight();callButton('openVoice',wp);wVoice(scenario);const save=el('[onclick="__M_WEIGHT__.applyVoice()"]',wp);assert.equal(save.disabled,true);save.click();assert.equal(w.S.records.length,0);callButton('editVoiceField',wp,"'date'");input('input[type=date]','2026-11-05',wp,'change');callButton('closeVoiceEdit',wp);callButton('applyVoice',wp);assert.equal(w.S.records.length,1);assert.equal(w.S.records[0].date,'2026-11-05');assert.equal(w.S.records[0].weightG,67500);assert.match(wp.textContent,/今天还没记/);}
});
check('WEIGHT F03-20 cancelled delayed callback and direct-save failure retain session integrity',()=>{
  weight();newWeight('61');callButton('openVoiceFromAdd',wp);callButton('startRec',wp);callButton('stopRec',wp);callButton('cancelVoice',wp);callButton('openVoiceFromAdd',wp);advance(700);assert.equal(w.S.voice.step,'example');assert.equal(w.S.addText,'61');callButton('cancelVoice',wp);callButton('cancelAdd',wp);callButton('openVoice',wp);wVoice();w.S.failNextWrite=true;callButton('applyVoice',wp);assert.equal(w.S.records.length,0);assert.equal(w.S.voice.step,'review');callButton('applyVoice',wp);assert.equal(w.S.records.length,1);
});
check('WEIGHT voice failure/permission have explicit manual outlet without clearing original form',()=>{
  for(const scenario of ['fail','empty','outOfRange','permission']){weight();newWeight('63');callButton('openVoiceFromAdd',wp);w.S.scenario=scenario;if(scenario==='permission'){callButton('startRec',wp);assert.match(wp.textContent,/去设置（演示）/);}else wVoice(scenario);callButton('manualFillFromVoice',wp);assert.equal(w.S.view,'add');assert.equal(w.S.addText,'63');assert.equal(w.S.records.length,0);}
});
check('WEIGHT F04-16/18 window endpoints vs full-record indicators, gaps and one-point graph',()=>{
  weight([record('edge','2026-10-08',60000),record('out','2026-10-07',59000),record('today','2026-11-06',62000)]);callButton('go',wp,"'stats'");assert.equal(w.statsData().list.length,2);assert.equal(w.statsData().delta,2000);assert.equal(wp.querySelectorAll('svg.chart circle').length,2);assert.equal(wp.querySelectorAll('svg.chart polyline[stroke="#4d3045"]').length,0);assert.match(wp.textContent,/当前体重（全记录）/);callButton('setRange',wp,'90');assert.equal(w.statsData().list.length,3);
  w.S.records=[record('old','2026-09-01',60000),record('one','2026-11-06',62000)];w.S.statsRange=30;w.render();assert.equal(wp.querySelectorAll('svg.chart circle').length,1);assert.equal(wp.querySelectorAll('svg.chart polyline').length,0);assert.equal(w.statsData().interval,null);assert.equal(w.statsData().ma,61000);
});
check('WEIGHT F04-17 historical-only empty window has recovery; add cancel/save preserves range',()=>{
  weight([record('old','2026-09-01')]);callButton('go',wp,"'stats'");assert.match(wp.textContent,/近 30 天没有记录/);callButton('setRange',wp,'0');assert.equal(w.statsData().list.length,1);callButton('setRange',wp,'30');w.setScroll(120);newWeight('65');callButton('cancelAdd',wp);assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,30);assert.equal(w.getScroll(),120);newWeight('66');w.S.addDate='2026-09-02';callButton('saveRecord',wp);assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,30);assert.match(wp.textContent,/近 30 天没有记录/);
});
check('WEIGHT F05-15/16/17 target temporary values cancel, fail/retry, empty-record clear confirm',()=>{
  weight();w.S.settings.targetWeightG=60000;w.S.settings.targetDate='2026-11-20';w.render();callButton('openSettings',wp);callButton('openTarget',wp);input('#tg-w','55',wp);input('#tg-d','2026-12-01',wp,'change');callButton('cancelTarget',wp);callButton('openTarget',wp);assert.equal(el('#tg-w',wp).value,'60');assert.equal(el('#tg-d',wp).value,'2026-11-20');input('#tg-w','58',wp);w.S.failNextWrite=true;callButton('saveTarget',wp);assert.equal(w.S.settings.targetWeightG,60000);assert.equal(w.S.tmpTargetW,'58');callButton('saveTarget',wp);assert.equal(w.S.settings.targetWeightG,58000);callButton('clearTarget',wp);hit('.dialog .btn.gray',wp);assert.equal(w.S.settings.targetWeightG,58000);callButton('clearTarget',wp);callButton('confirmClearTarget',wp);assert.equal(w.S.settings.targetWeightG,null);assert.equal(w.S.records.length,0);
});
check('WEIGHT F06-15 last deletion cancel/fail/success returns source with target editable',()=>{
  weight([record('only')]);w.S.settings.targetWeightG=60000;w.render();hit('[data-record-id=only]',wp);callButton('askDelete',wp,"'only'");hit('.dialog .btn.gray',wp);assert.equal(w.S.records.length,1);callButton('askDelete',wp,"'only'");w.S.failNextWrite=true;callButton('doDelete',wp,"'only'");assert.equal(w.S.records.length,1);assert.equal(w.S.view,'detail');callButton('doDelete',wp,"'only'");assert.equal(w.S.view,'home');assert.equal(w.S.records.length,0);assert.match(wp.textContent,/目标已保存/);callButton('openSettings',wp);assert.ok(el('[onclick="__M_WEIGHT__.clearTarget()"]',wp));
});
check('WEIGHT F07-14/15 settings returns 90-day source; full height input validates on save',()=>{
  weight([record('one')]);callButton('go',wp,"'stats'");callButton('setRange',wp,'90');w.setScroll(160);callButton('openSettings',wp);for(const v of ['0','251']){input('#weight-height',v,wp);callButton('saveHeight',wp);assert.equal(w.S.settings.heightCm,null);assert.equal(el('#weight-height',wp).value,v);}input('#weight-height','250',wp);w.S.failNextWrite=true;callButton('saveHeight',wp);assert.equal(w.S.settings.heightCm,null);callButton('saveHeight',wp);assert.equal(w.S.settings.heightCm,250);callButton('setUnit',wp,"'jin'");callButton('backSettings',wp);assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,90);assert.equal(w.getScroll(),160);assert.equal(w.S.records[0].weightG,67000);
});
check('BRIDGE F07 backup contains current todo+weight; successful App clear invalidates sessions/callbacks',()=>{
  todo([task('t')]);callButton('openAdd',tp);title('旧草稿');callButton('cancelAdd',tp);weight([record('w')]);t.S.tasks=[task('t')];t.S.newDraft=t.blankDraft();t.S.newDraft.title='旧草稿';newWeight('63');callButton('openVoiceFromAdd',wp);callButton('startRec',wp);callButton('stopRec',wp);c.__MODULE_SETTINGS__.enter('weight','data');const backup=JSON.parse(c.__MODULE_SETTINGS__.backup());assert.equal(backup.todo.tasks[0].id,'t');assert.equal(backup.weights[0].id,'w');assert.equal(backup.weightSettings.displayUnit,'kg');assert.equal('aiKey' in backup,false);hit('#viewport [data-act=clear]');hit('#modal [data-act=confirm-clear]');advance(700);assert.equal(t.S.tasks.length,0);assert.equal(t.S.newDraft,null);assert.equal(w.S.records.length,0);assert.notEqual(w.S.voice.step,'review');hit('#viewport [data-act=back]');assert.equal(w.S.view,'home');callButton('openAdd',wp);assert.equal(w.S.addText,'');
});
check('TODO F07-11 clearing only old completed keeps unrelated unfinished and new draft',()=>{
  todo([task('old1',null,{done:true,doneAt:'2026-10-01T00:00:00Z'}),task('old2',null,{done:true,doneAt:'2026-10-02T00:00:00Z'}),task('keep')]);callButton('openAdd',tp);title('草稿 A');callButton('cancelAdd',tp);callButton('setTab',tp,"'done'");assert.equal(tp.querySelectorAll('.task').length,0);callButton('clearDone',tp);assert.equal(t.S.overlay.n,2);callButton('doClear',tp);assert.equal(t.S.tasks.length,1);assert.equal(t.S.tasks[0].id,'keep');assert.equal(t.S.newDraft.title,'草稿 A');
});
check('WEIGHT F06-16 backfilled record keeps date-group ordering and equal-key deterministic order',()=>{
  weight([record('old','2026-11-01',64000,{createdAt:'2026-11-06T02:00:00Z'}),record('newer','2026-11-05',65000,{createdAt:'2026-11-05T01:00:00Z'})]);callButton('go',wp,"'list'");assert.deepEqual([...wp.querySelectorAll('.entry')].map(x=>x.dataset.recordId),['newer','old']);hit('[data-record-id=old]',wp);callButton('openEdit',wp,"'old'");w.S.addDate='2026-11-05';callButton('saveRecord',wp);callButton('backDetail',wp);assert.deepEqual([...wp.querySelectorAll('.entry')].map(x=>x.dataset.recordId),['old','newer']);
});
check('WEIGHT F02-23 changing only note/date preserves original exact stored grams',()=>{
  weight([record('legacy','2026-11-04',67550)]);callButton('go',wp,"'list'");hit('[data-record-id=legacy]',wp);callButton('openEdit',wp,"'legacy'");w.S.addDate='2026-11-05';callButton('saveRecord',wp);assert.equal(w.S.records[0].weightG,67550);
});
check('WEIGHT F05-17 target date past/today/tomorrow gives hidden/0/1 day',()=>{
  weight([record('one','2026-11-06',67000)]);w.S.settings.targetWeightG=60000;for(const [date,days] of [['2026-11-05',null],['2026-11-06',0],['2026-11-07',1]]){w.S.settings.targetDate=date;w.render();assert.equal(w.targetProgress().daysLeft,days);}
});
check('BRIDGE F07-14 project AI settings return restores module settings then trend origin',()=>{
  weight([record('one')]);callButton('go',wp,"'stats'");callButton('setRange',wp,'90');w.setScroll(160);callButton('openSettings',wp);hit('[onclick="__MODULE_SETTINGS__.enter(\'weight\',\'ai\')"]',wp);assert.ok(el('#moduleAISettings'));hit('#viewport [data-act=back]');assert.equal(w.S.view,'settings');callButton('backSettings',wp);assert.equal(w.S.view,'stats');assert.equal(w.S.statsRange,90);assert.equal(w.getScroll(),160);
});
check('BRIDGE F07-16 global clear failure retains data and confirmation for retry',()=>{
  weight([record('one')]);callButton('openSettings',wp);hit('[onclick="__MODULE_SETTINGS__.enter(\'weight\',\'data\')"]',wp);hit('#viewport [data-act=clear]');const proto=Object.getPrototypeOf(c.localStorage),save=proto.setItem;proto.setItem=function(){throw new Error('simulated full storage');};hit('#modal [data-act=confirm-clear]');assert.equal(w.S.records.length,1);assert.ok(el('#modal [data-act=confirm-clear]'));proto.setItem=save;hit('#modal [data-act=confirm-clear]');assert.equal(w.S.records.length,0);
});
check('STRUCTURE 500-task primary controls and fixed footer exist; hidden review tools remain closed',()=>{
  todo(Array.from({length:500},(_,i)=>task('t'+i,null,{title:'长标题测试'.repeat(10)})));assert.equal(tp.querySelectorAll('.task').length,500);assert.ok(el('.td-bottom [onclick="__M_TODO__.openAdd()"]',tp));assert.ok(el('.td-top-actions [onclick="__M_TODO__.openVoice()"]',tp));assert.ok(el('[onclick="__M_TODO__.openSettings()"]',tp));assert.equal(doc.querySelector('#revbox-todo').open,false);assert.equal(doc.querySelector('#revbox-weight').open,false);assert.match(html,/#pg-todo \.td-bottom\{position:static;flex:0 0 auto/);assert.match(html,/#pg-weight \.weight-actions\{flex:0 0 auto/);
});
check('ERROR COLLECTION no uncaught module/DOM errors in exercised sequences',()=>{assert.deepEqual(errors,[]);assert.deepEqual(Array.from(c.__MERGE_MODULE_ERRORS__||[]),[]);});
console.log('\nResult '+passed+' passed / '+failed.length+' failed. Isolated JS/DOM only; browser behavior and visual layout NOT-VERIFIED.');
failed.forEach(x=>console.error(x));dom.window.close();process.exitCode=failed.length?1:0;
