/**
 * 程序级今日总览专项验证（2026-11-05-3 / project F-01，D-194～D-198）。
 * Node VM + jsdom 只执行本地脚本与隔离DOM事件，不启动浏览器、不验证视觉。
 * 覆盖四概览真实口径、独立快捷、左抽屉、来源返回、失败隔离、跨日及expiry 7日条。
 * 任何红项必须说明并修复；与selfcheck文档规模闸分工独立。
 */
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = path.join(__dirname, "..");
const html = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
const coreSrc = fs.readFileSync(path.join(ROOT, "prototype", "core.js"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
const code = scripts[scripts.length - 1];

/* ---------- Node VM + jsdom：只执行脚本/DOM 事件，不启动浏览器或渲染 ---------- */
const { JSDOM, VirtualConsole } = require("jsdom");
const vmErrors = [];
const vc = new VirtualConsole();
vc.on("jsdomError", e => vmErrors.push(String(e.message || e)));
const dom = new JSDOM(html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ""), {
  url:"http://prototype.local/", runScripts:"dangerously", pretendToBeVisual:true, virtualConsole:vc
});
const ctx = dom.getInternalVMContext(), doc = dom.window.document;
ctx.setTimeout = fn => { fn(); return 0; }; ctx.clearTimeout = () => {};
ctx.setInterval = () => 0; ctx.clearInterval = () => {};
const viewport = doc.getElementById("viewport"), tabSlot = doc.getElementById("tabbar-slot");
let failures = [], passes = 0;
function check(name, fn){
  try{ fn(); passes++; console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
}
function assert(cond, msg){ if(!cond) throw new Error(msg || "断言失败"); }
vm.runInContext(coreSrc, ctx, {filename:"core.js"});
vm.runInContext(code, ctx, {filename:"prototype.js"});
const g = ctx.__APP__;
const vis = () => String(viewport.innerHTML);
const hit = selector => { const el = doc.querySelector(selector); assert(el, "未找到控件：" + selector); el.click(); return el; };
const keys = (key, shiftKey) => doc.dispatchEvent(new ctx.KeyboardEvent("keydown", {key,shiftKey:!!shiftKey,bubbles:true,cancelable:true}));
const counts = () => [g.DB.items.length,ctx.__M_LEDGER__.S.entries.length,ctx.__M_TODO__.S.tasks.length,ctx.__M_WEIGHT__.S.records.length].join(",");

/* ---------- 测试夹具 ---------- */
/**
 * ⚠️ **字段名必须与 L1 `core.js` 完全一致**（这是本脚本第一版的真实 bug）：
 *   L1 `effectiveExpiry()` 只认三组字段 —— `prod` + `shelfVal` / `openDate` + `openVal` / `directExpiry`。
 *   第一版夹具写的是 `prodISO` / `expiryDate`（**L1 里根本不存在这两个字段**）
 *   → `effectiveExpiry()` 全部返回 null → `decorate()` 给出 `expiryISO = null`、`status = "invalid"`
 *   → 临期 / 过期 / 倒计时 / 7 日条计数**全部算成 0**。
 *   → 夹具改用 `directExpiry` 单字段成组（§6.1.6：**单字段成组，无半组形态**），
 *     并把 `prod` / `shelfVal` / `openDate` / `openVal` 全部清空 →
 *     保证 `expiryISO` 就是夹具想要的那一天，没有第二来源抢优先级。
 */
function seedItems(specs){
  g.DB.items = specs.map((s, i) => Object.assign({
    id: "it_" + i, cat: "c_food", name: "物品" + i,
    prod: "", shelfVal: "", shelfUnit: "d",
    openDate: "", openVal: "", openUnit: "",
    directExpiry: "", handledAt: null, ackAt: null, alerted: "", demo: false,
    createdAt: 1700000000000 + i
  }, s));
}
/** 造一件「N 天后到期」的物品（相对今天） */
function itemDueIn(days, extra){
  const d = g.addDays(g.today(), days);
  return Object.assign({
    id: "d" + days + "_" + Math.random().toString(36).slice(2, 7),
    cat: "c_food", name: "测试品",
    prod: "", shelfVal: "", shelfUnit: "d",
    openDate: "", openVal: "", openUnit: "",
    directExpiry: g.toISO(d), handledAt: null, ackAt: null, alerted: "", demo: false,
    createdAt: Date.now()
  }, extra || {});
}
// ⚠️ **D-187**：存储根对象**已无** `defaultTool` 键 → 收尾恢复时**不得**把它写回去
//   （`g.DB.defaultTool = undefined` 仍会**新增一个键** → 根对象键集合被污染 → 后续断言假红）。
const backup = { items: g.DB.items, hadDefaultTool: ("defaultTool" in g.DB), everAdded: g.everAdded };

console.log("【A · 今日总览聚合页】");

check("A1 · 原型存在 overview 页，renderOverview 挂在 window.__APP__ 上", () => {
  assert(typeof g.renderOverview === "function", "renderOverview 未挂到 __APP__");
  g.UI.page = "overview";
  g.render();
  assert(g.UI.page === "overview", "渲染分发链里没有 overview 分支");
  assert(vis().indexOf("今日总览") >= 0, "总览页未渲染出标题");
});

check("A2 · 「设为默认工具」已移除（D-187）：总览页不渲染任何设默认入口，存储也无该键", () => {
  // ⚠️ **口径反转**：旧口径是「总览页不能被设为默认工具」；
  //   D-187 把**整个功能**删掉了 → 现在的判据是「**这个功能不存在**」：
  //   界面上没有入口、存储里没有键 —— 不是「有入口但被拦住」。
  g.UI.page = "overview"; g.render();
  assert(vis().indexOf('data-act="set-default"') < 0, "总览页不得渲染「设为默认」");
  assert(vis().indexOf("设为默认") < 0, "总览页不得出现「设为默认」文案");
  assert(vis().indexOf("取消默认") < 0, "总览页不得出现「取消默认」文案");
  assert(vis().indexOf("当前默认") < 0, "总览页不得出现「当前默认」状态");
  // ⚠️ 存储根对象里**没有**该键（D-187）
  assert(!("defaultTool" in g.DB),
    "存储根对象不得有 defaultTool 键（D-187），实得键集合：" + Object.keys(g.DB).sort().join(","));
});

check("A3 · 物品三指标同源；空/历史/无效日期不误报新鲜，无评分", () => {
  seedItems([itemDueIn(-1),itemDueIn(2),itemDueIn(40),itemDueIn(-3,{handledAt:Date.now()}),itemDueIn(4,{directExpiry:""})]);
  g.UI.page="overview";g.UI.catFilter="c_med";g.UI.statusFilter="normal";g.render();
  const stat=k=>doc.querySelector('[data-stat="'+k+'"] .value').textContent.trim();
  assert(stat("expired")==="1件"&&stat("expiring")==="1件"&&stat("active")==="4件", "三指标应来自未处理全集、含无效日期且不受分类筛选影响");
  assert(g.UI.catFilter==="c_med"&&g.UI.statusFilter==="normal", "查看总览不得改写原筛选");
  assert(!/今日指数|score-ring|herocard|\/ 100/.test(vis()), "不得保留评分");
  seedItems([itemDueIn(-3,{handledAt:Date.now()})]);g.render();
  assert(vis().includes("当前没有待处理的物品")&&!vis().includes("还没有物品记录"), "全已处理不能误称全库为空");
  seedItems([itemDueIn(3,{directExpiry:""})]);g.render();
  assert(stat("active")==="1件"&&!vis().includes("都还新鲜"), "无效日期纳入管理中、不能声称新鲜");
  seedItems([]);g.render();
  assert(vis().includes("还没有物品记录")&&stat("active")==="0件", "真空库准确提示");
  assert(doc.querySelector('#ovQuick [data-act="quick-add"]'), "空态有独立记物品入口");
});

check("A4 · 查看物品清旧筛选，完整未处理列表与全部历史均可达并保留返回来源", () => {
  seedItems(Array.from({length:6},(_,i)=>itemDueIn(-i-1,{name:"到期食品"+i})).concat(itemDueIn(40),itemDueIn(-7,{handledAt:Date.now()})));
  g.UI.page="overview";g.UI.catFilter="c_med";g.UI.statusFilter="normal";g.UI.showHandled=true;g.render();
  viewport.scrollTop=155;hit('#ovItemsView');
  assert(g.UI.page==="home"&&g.UI.catFilter==="all"&&g.UI.statusFilter==="all"&&!g.UI.showHandled, "查看物品必须清除旧筛选并进入未处理全集");
  assert(g.visibleItems().length===7&&doc.querySelectorAll('#viewport .item').length===7,"六条到期与一条充足都应可达");
  hit('#viewport [data-act="all-items"]');assert(g.visibleItems().length===8&&g.UI.showHandled,"模块全部物品应包含已处理历史");
  hit('#viewport [data-act="back"]');
  assert(g.UI.page==="overview"&&viewport.scrollTop===155&&doc.activeElement.id==="ovItemsView","返回总览恢复查看物品来源焦点与滚动");
});

check("A5 · 总览不暴露物品明细，进入物品列表后名称仍按文字转义", () => {
  seedItems([itemDueIn(2,{name:"<img src=x onerror=alert(1)>"})]);g.UI.page="overview";g.render();
  assert(!vis().includes("&lt;img src=x")&&!doc.querySelector('#viewport img'),"总览不铺物品长列表");
  hit('#ovItemsView');
  assert(!vis().includes("<img src=x")&&vis().includes("&lt;img src=x"),"物品列表名称必须转义");
  hit('#viewport [data-act="back"]');
});

check("A6 · 四卡只读当前模块会话状态，管理入口返回刷新且恢复对应来源", () => {
  seedItems([itemDueIn(2)]);g.UI.page="overview";g.render();
  const ledger=ctx.__M_LEDGER__,todo=ctx.__M_TODO__,weight=ctx.__M_WEIGHT__;
  ledger.S.statsMonth="2001-01";todo.S.tab="future";weight.S.settings.displayUnit="jin";
  const before=JSON.stringify([ledger.S,todo.S,weight.S]);g.render();
  assert(JSON.stringify([ledger.S,todo.S,weight.S])===before,"只查看总览不得改筛选、单位、tab或业务数据");
  for(const [id,button] of [['ledger','ovLedgerView'],['todo','ovTodoView'],['weight','ovWeightView']]){
    const n=counts();viewport.scrollTop=211;hit('#'+button);
    assert(ctx.__MERGE_NAV__.current()===id&&counts()===n,"查看按钮仅导航，不写记录："+id);
    if(id==="todo")assert(todo.S.tab==="today","明确查看待办应到今天tab");
    if(id==="ledger")assert(ledger.S.statsMonth==="2001-01","查看账目不重置统计月份");
    if(id==="weight")assert(weight.S.settings.displayUnit==="jin","查看体重不重置单位");
    ctx.__MERGE_NAV__.exit();
    assert(g.UI.page==="overview"&&viewport.scrollTop===211&&doc.activeElement.id===button,"模块返回恢复对应查看来源："+id);
  }
});

check("A8 · 四卡有真实来源与各自查看按钮，四快捷为独立分区，kit仅导航", () => {
  g.UI.page="overview";g.render();
  assert(doc.querySelectorAll('.ov-cards > .ov-paper,.ov-pair > .ov-paper').length===4,"恰好四模块概览");
  assert(doc.querySelectorAll('#viewport .ov-demo').length===3,"三会话模块均标演示数据");
  assert(doc.querySelectorAll('#ovQuick button').length===4&&!doc.querySelector('#ovSummary #ovQuick'),"四快捷独立于物品卡");
  assert(!doc.querySelector('#ovSoon,#ovAll,#ovWeek,[data-view="project-overview-kit"]'),"总览不铺物品长列表、七日条或kit概览");
  assert(!doc.querySelector('#viewport .ov-paper[data-act]')&&!doc.querySelector('#viewport button button'),"卡片不做嵌套整卡按钮");
});

check("A9 · 五模块到根页、四快捷到新增，日期子层返回保留草稿且取消不写记录", () => {
  seedItems([itemDueIn(2)]);g.UI.page="overview";g.render();
  const homes={expiry:"home",ledger:"home",todo:"list",weight:"home",kit:"home"};
  for(const id of Object.keys(homes)){
    hit('#ovModulesButton');hit('#moduleDrawer [data-module="'+id+'"]');
    assert(doc.getElementById("moduleDrawerLayer").hidden, "导航前必须收起抽屉");
    if(id === "expiry"){ assert(g.UI.page === "home", "保质期管家入口必须到首页");g.handleAction("back",{dataset:{}}); }
    else {
      assert(ctx.__MERGE_NAV__.current()===id, "模块容器未显示："+id);
      const api=ctx['__M_'+id.toUpperCase()+'__'];
      assert((id==="todo"||id==="weight"?api.S.view:api.S.page)===homes[id], "模块入口误落残留子页："+id);
      ctx.__MERGE_NAV__.exit();
    }
  }
  const cases=[['quick-add','expiry','add','[data-act="back"]'],['quick-ledger','ledger','mp-ledger-add','#pg-ledger [data-view="mp-ledger-add"] [data-act="back"]'],['quick-todo','todo','mp-todo-add','#pg-todo [data-view="mp-todo-add"] .iconbtn'],['quick-weight','weight','mp-weight-add','#pg-weight [data-view="mp-weight-add"] .back']];
  for(const [act,id,view,cancel] of cases){
    const before=counts();viewport.scrollTop=121;
    hit('#ovQuick [data-act="'+act+'"]');
    assert(counts()===before, "仅打开表单不得生成记录："+act);
    if(id==="expiry") assert(g.UI.page==="add", "记物品必须直达录入");
    else assert(doc.querySelector('#pg-'+id+' [data-view="'+view+'"]'), "快捷未到新增表单："+act);
    hit(cancel);
    assert(g.UI.page==="overview" && ctx.__MERGE_NAV__.current()===null, "取消应直接回总览："+act);
    assert(counts()===before, "取消不得保存记录："+act);
    assert(viewport.scrollTop===121, "取消应恢复总览滚动");
    assert(doc.activeElement.dataset.act===act, "取消应返回来源快捷焦点");
  }
  const before=counts();hit('#ovQuick [data-act="quick-add"]');
  const name=doc.getElementById('nameInput');name.value="日历返回草稿";name.dispatchEvent(new ctx.Event('input',{bubbles:true}));
  hit('#viewport [data-act="prod-cal"]');assert(g.UI.calOpen==="prod", "夹具应打开日期子层");
  hit('#viewport [data-act="back"]');
  assert(g.UI.page==="add" && !g.UI.calOpen && g.UI.form.name==="日历返回草稿" && doc.getElementById('nameInput').value==="日历返回草稿", "首次返回仅关闭日期子层，并保留录入草稿");
  assert(counts()===before, "关闭日期子层不得自动保存");
  hit('#viewport [data-act="back"]');
  assert(g.UI.page==="overview" && counts()===before, "第二次返回才取消快捷录入，且不保存");
  assert(!html.includes("go('toolbox')")&&!html.includes('go("toolbox")'), "不得复活工具箱死导航");
});
check("A11 · 今日记账按业务日期整数分分别汇总，历史/长金额/空态准确", () => {
  const api=ctx.__M_LEDGER__,saved=api.S.entries,iso=g.toISO(g.today()),yesterday=g.toISO(g.addDays(g.today(),-1));
  try{
    api.S.entries=[{date:iso,type:"expense",amountFen:10},{date:iso,type:"expense",amountFen:20},{date:iso,type:"income",amountFen:123456789},{date:yesterday,type:"expense",amountFen:999999999}];
    g.UI.page="overview";g.render();
    assert(doc.querySelector('#ovLedger [data-metric="expense"]').textContent==="¥0.30","支出以整数分汇总");
    assert(doc.querySelector('#ovLedger [data-metric="income"]').textContent==="¥1,234,567.89","收入独立展示完整长金额");
    assert(doc.querySelector('#ovLedger [data-metric="entries"]').textContent==="3","今日笔数含全部收支、排除昨日");
    api.S.entries=[{date:yesterday,type:"expense",amountFen:100}];g.render();
    assert(doc.querySelector('#ovLedger').textContent.includes("今天还没有账目")&&doc.querySelector('#ovLedger [data-metric="entries"]').textContent==="0","历史有账但今日无账显示有效零值");
    api.S.entries=[];g.render();assert(doc.querySelector('#ovLedger').dataset.state==="ready","真空数组是空态、不是失败");
  }finally{api.S.entries=saved;g.render();}
});
check("A12 · 待办只计未完成今日与逾期，无日期/未来/已完成不混入", () => {
  const api=ctx.__M_TODO__,saved=api.S.tasks,iso=g.toISO(g.today());
  try{
    api.S.tasks=[{done:false,dueISO:iso},{done:false,dueISO:g.toISO(g.addDays(g.today(),-1))},{done:false,dueISO:null},{done:false,dueISO:g.toISO(g.addDays(g.today(),1))},{done:true,dueISO:iso}];
    g.UI.page="overview";g.render();
    assert(doc.querySelector('#ovTodo [data-metric="due-today"]').textContent==="1项"&&doc.querySelector('#ovTodo [data-metric="overdue"]').textContent==="1","今日和逾期应分开且排除已完成");
    api.S.tasks=[{done:false,dueISO:null}];g.render();assert(doc.querySelector('#ovTodo').textContent.includes("另有其他待办")&&!doc.querySelector('#ovTodo').textContent.includes("还没有待办"),"无日期不冒称无待办");
    api.S.tasks=[];g.render();assert(doc.querySelector('#ovTodo').textContent.includes("还没有待办"),"真空库提示");
  }finally{api.S.tasks=saved;g.render();}
});
check("A13 · 体重按业务日/同日创建时间选最新，单位差值/历史/单条/空态准确", () => {
  const api=ctx.__M_WEIGHT__,saved=api.S.records,unit=api.S.settings.displayUnit,iso=g.toISO(g.today()),old=g.toISO(g.addDays(g.today(),-1));
  try{
    api.S.records=[{date:iso,weightG:69500,createdAt:iso+'T09:00:00',unit:'kg'},{date:old,weightG:70000,createdAt:iso+'T10:00:00',unit:'kg'},{date:iso,weightG:69300,createdAt:iso+'T08:00:00',unit:'kg'}];api.S.settings.displayUnit="kg";
    g.UI.page="overview";g.render();
    assert(doc.querySelector('#ovWeight [data-metric="weight"]').textContent==="69.5kg"&&doc.querySelector('#ovWeight [data-metric="weight-delta"]').textContent.includes('+0.2 kg'),"同日后创建记录优先，差值是最近两条整数克差");
    api.S.settings.displayUnit="jin";g.render();assert(doc.querySelector('#ovWeight [data-metric="weight"]').textContent==="139.0斤"&&doc.querySelector('#ovWeight [data-metric="weight-delta"]').textContent.includes('+0.4 斤'),"复用当前斤单位");
    api.S.settings.displayUnit="lb";g.render();assert(doc.querySelector('#ovWeight').dataset.state==="ready"&&doc.querySelector('#ovWeight [data-metric="weight"]').textContent.endsWith('lb'),"磅单位同样可用");
    api.S.records=[{date:old,weightG:70000,createdAt:old+'T09:00:00',unit:'kg'}];g.render();
    assert(doc.querySelector('#ovWeight').textContent.includes("上次记录")&&doc.querySelector('#ovWeight').textContent.includes("今天还没记")&&doc.querySelector('#ovWeight [data-metric="weight-date"]').textContent===old&&!doc.querySelector('#ovWeight [data-metric="weight-delta"]'),"单条历史保留真实日期、无假差值");
    api.S.records=[];g.render();assert(doc.querySelector('#ovWeight').textContent.includes("还没有体重记录")&&!doc.querySelector('#ovWeight [data-metric="weight"]'),"空库不显示0体重");
  }finally{api.S.records=saved;api.S.settings.displayUnit=unit;g.render();}
});
check("A14 · 单卡坏数组/混坏日期/缺接口/故障隔离，失败不假0且可恢复", () => {
  g.UI.page="overview";g.render();assert(!doc.querySelector('[data-state="pending"]'),"模块注册后首次总览不得永久准备中");
  for(const [id,key] of [['ledger','entries'],['todo','tasks'],['weight','records']]){
    const api=ctx['__M_'+id.toUpperCase()+'__'],saved=api.S[key],title=id==='ledger'?'ovLedger':id==='todo'?'ovTodo':'ovWeight';
    try{
      for(const broken of [null,[...saved,null],[id==='ledger'?{date:'2026-02-31',type:'expense',amountFen:1}:id==='todo'?{done:false,dueISO:'2026-02-31'}:{date:'2026-02-31',weightG:70000,createdAt:'2026-02-01T09:00:00'}]]){
        api.S[key]=broken;g.render();assert(doc.getElementById(title).dataset.state==="error"&&!doc.querySelector('#'+title+' [data-metric]'),"损坏卡不能静默过滤后显示0："+id);
        assert(doc.querySelector('#'+title+' .ov-view')&&doc.querySelectorAll('.ov-cards section[data-state="error"]').length===1,"失败只影响单卡且保留出口");
      }
      api.S[key]=saved;ctx['__M_'+id.toUpperCase()+'__']=null;g.render();assert(doc.getElementById(title).dataset.state==="error","注册后接口缺失应失败");
    }finally{ctx['__M_'+id.toUpperCase()+'__']=api;api.S[key]=saved;g.render();}
  }
  const weight=ctx.__M_WEIGHT__;weight.S.fault=true;g.render();assert(doc.getElementById('ovWeight').dataset.state==="error","已有fault必须尊重");weight.S.fault=false;
  const errors=ctx.__MERGE_MODULE_ERRORS__;ctx.__MERGE_MODULE_ERRORS__=['ledger: simulated'];g.render();assert(doc.getElementById('ovLedger').dataset.state==="error","已有模块初始化错误应如实失败");ctx.__MERGE_MODULE_ERRORS__=errors;g.render();
  assert(doc.querySelectorAll('.ov-cards section[data-state="ready"]').length===4,"恢复数据后下一次渲染恢复四卡");
});
check("A15 · 再次渲染按当前本地日跨日重算，不复用模块初始化日常量", () => {
  const ledger=ctx.__M_LEDGER__,todo=ctx.__M_TODO__,savedL=ledger.S.entries,savedT=todo.S.tasks,OriginalDate=ctx.Date;
  const date=g.today(),iso=g.toISO(date),next=g.toISO(g.addDays(date,1)),stamp=g.addDays(date,1).getTime()+60000;
  try{
    ledger.S.entries=[{date:iso,type:'expense',amountFen:100},{date:next,type:'income',amountFen:200}];todo.S.tasks=[{done:false,dueISO:iso},{done:false,dueISO:next}];
    ctx.Date=class extends OriginalDate{constructor(...args){super(...(args.length?args:[stamp]));}static now(){return stamp;}};
    g.UI.page="overview";g.render();
    assert(doc.querySelector('#ovLedger [data-metric="expense"]').textContent==='¥0.00'&&doc.querySelector('#ovLedger [data-metric="income"]').textContent==='¥2.00',"跨日账目归属按新业务日");
    assert(doc.querySelector('#ovTodo [data-metric="due-today"]').textContent==='1项'&&doc.querySelector('#ovTodo [data-metric="overdue"]').textContent==='1',"跨日今日任务重分桶");
  }finally{ctx.Date=OriginalDate;ledger.S.entries=savedL;todo.S.tasks=savedT;g.render();}
});

check("A16 · 模块真实保存/完成/撤销后返回，总览重新读取会话记录", () => {
  const ledger=ctx.__M_LEDGER__,todo=ctx.__M_TODO__,weight=ctx.__M_WEIGHT__,savedL=ledger.S.entries,savedT=todo.S.tasks,savedW=weight.S.records,unit=weight.S.settings.displayUnit,iso=g.toISO(g.today());
  try{
    ledger.S.entries=[];todo.S.tasks=[];weight.S.records=[];g.UI.page="overview";g.render();
    hit('#ovQuick [data-act="quick-ledger"]');Object.assign(ledger.S.form,{type:'expense',amount:'12.34',cat:'c_food',date:iso,note:'',source:'manual'});ledger.render();
    hit('#pg-ledger [data-act="save"]');ctx.__MERGE_NAV__.exit();
    assert(doc.querySelector('#ovLedger [data-metric="expense"]').textContent==='¥12.34'&&doc.querySelector('#ovLedger [data-metric="entries"]').textContent==='1',"记账保存后返回应显示新金额与笔数");
    todo.S.tasks=[{id:'aggregate-todo',title:'今天测试待办',dueISO:iso,done:false,repeat:'none',note:'',createdAt:new Date().toISOString(),source:'manual'}];g.render();hit('#ovTodoView');todo.complete('aggregate-todo');ctx.__MERGE_NAV__.exit();
    assert(doc.querySelector('#ovTodo [data-metric="due-today"]').textContent==='0项',"完成后应剔除今日到期");
    hit('#ovTodoView');todo.undo();ctx.__MERGE_NAV__.exit();assert(doc.querySelector('#ovTodo [data-metric="due-today"]').textContent==='1项',"撤销完成后恢复计数");
    weight.S.settings.displayUnit='kg';hit('#ovQuick [data-act="quick-weight"]');Object.assign(weight.S,{addText:'67.5',addUnit:'kg',addDate:iso});weight.render();
    hit('#pg-weight [onclick="__M_WEIGHT__.saveRecord()"]');ctx.__MERGE_NAV__.exit();
    assert(doc.querySelector('#ovWeight [data-metric="weight"]').textContent==='67.5kg'&&doc.querySelector('#ovWeight [data-metric="weight-date"]').textContent===iso,"体重保存后返回应显示真实新记录");
  }finally{ledger.S.entries=savedL;todo.S.tasks=savedT;weight.S.records=savedW;weight.S.settings.displayUnit=unit;ctx.__MERGE_NAV__.exit();}
});

check("A17 · R-APP-01源字段门禁遵守金额/体重端点与类型，空日期准确且故障恢复不seed", () => {
  const ledger=ctx.__M_LEDGER__,todo=ctx.__M_TODO__,weight=ctx.__M_WEIGHT__,savedL=ledger.S.entries,savedT=todo.S.tasks,savedW=weight.S.records,unit=weight.S.settings.displayUnit,iso=g.toISO(g.today()),future=g.toISO(g.addDays(g.today(),1));
  const validLedger={date:iso,type:'expense',amountFen:1},validTodo={done:false,dueISO:null},validWeight={date:iso,weightG:10000,unit:'kg',createdAt:iso+'T08:00:00.000Z'};
  const expectFailed=(id,records,title,label)=>{
    const api=ctx['__M_'+id.toUpperCase()+'__'],key=id==='ledger'?'entries':id==='todo'?'tasks':'records';
    api.S[key]=records;const before=JSON.stringify(records);g.render();
    assert(doc.getElementById(title).dataset.state==='error'&&!doc.querySelector('#'+title+' [data-metric]'),'非法字段必须让对应卡失败，不假0：'+label);
    assert(doc.querySelectorAll('.ov-cards section[data-state="error"]').length===1,'其他三卡不受非法字段影响：'+label);
    assert(JSON.stringify(api.S[key])===before,'读取失败不得清理/转换/seed原数组：'+label);
  };
  try{
    ledger.S.entries=[validLedger];todo.S.tasks=[validTodo];weight.S.records=[validWeight];weight.S.settings.displayUnit='kg';g.UI.page='overview';g.render();
    for(const value of [1,999999999]){ledger.S.entries=[{...validLedger,amountFen:value}];g.render();assert(doc.getElementById('ovLedger').dataset.state==='ready'&&doc.querySelector('#ovLedger [data-metric="expense"]').textContent===(value===1?'¥0.01':'¥9,999,999.99'),'合法金额端点应保留：'+value);}
    for(const value of [0,-1,1000000000,1.5,'1',NaN,Infinity,null,false,undefined])expectFailed('ledger',[{...validLedger,amountFen:value}],'ovLedger','amountFen='+String(value));
    for(const value of [future,'2026-02-31',0,null])expectFailed('ledger',[{...validLedger,date:value}],'ovLedger','ledger.date='+String(value));
    ledger.S.entries=[validLedger];
    for(const value of [null,'',iso,future]){todo.S.tasks=[{...validTodo,dueISO:value}];g.render();assert(doc.getElementById('ovTodo').dataset.state==='ready','合法无日期/日期保留：'+String(value));}
    for(const value of [0,false,undefined,{},[],'2026-02-31'])expectFailed('todo',[{...validTodo,dueISO:value}],'ovTodo','dueISO='+String(value));
    todo.S.tasks=[validTodo];
    for(const value of [10000,500000]){weight.S.records=[{...validWeight,weightG:value}];g.render();assert(doc.getElementById('ovWeight').dataset.state==='ready'&&doc.querySelector('#ovWeight [data-metric="weight"]').textContent===(value===10000?'10.0kg':'500.0kg'),'合法体重端点应保留：'+value);}
    for(const value of [0,1,9999,500001,-1,10000.5,'10000',NaN,Infinity,null,false,undefined])expectFailed('weight',[{...validWeight,weightG:value}],'ovWeight','weightG='+String(value));
    for(const value of ['kg','jin','lb']){weight.S.records=[{...validWeight,unit:value}];g.render();assert(doc.getElementById('ovWeight').dataset.state==='ready','记录原始单位合法枚举：'+value);}
    for(const value of ['',null,undefined,'KG',0,false])expectFailed('weight',[{...validWeight,unit:value}],'ovWeight','record.unit='+String(value));
    for(const value of [future,'2026-02-31',0,null])expectFailed('weight',[{...validWeight,date:value}],'ovWeight','weight.date='+String(value));
    for(const value of [0,Date.now(),iso+'T09:00:00',iso+'T09:00:00.000Z']){weight.S.records=[{...validWeight,createdAt:value}];g.render();assert(doc.getElementById('ovWeight').dataset.state==='ready','排序时间保留现有ISO/毫秒时间戳：'+String(value));}
    for(const value of [null,false,undefined,'','1','not-time','2026-02-31T09:00:00Z',NaN,Infinity,{},[]])expectFailed('weight',[{...validWeight,createdAt:value}],'ovWeight','createdAt='+String(value));
    ledger.S.entries=[];todo.S.tasks=[];weight.S.records=[];g.render();
    assert(doc.querySelectorAll('.ov-cards section[data-state="ready"]').length===4&&ledger.S.entries.length===0&&todo.S.tasks.length===0&&weight.S.records.length===0,'清空恢复后合法空态，不自动seed');
  }finally{ledger.S.entries=savedL;todo.S.tasks=savedT;weight.S.records=savedW;weight.S.settings.displayUnit=unit;g.render();}
});

check("A10 · 抽屉默认关闭、遮罩/关闭/ESC恢复焦点，Tab循环且背景不可交互", () => {
  g.UI.page="overview";g.render();
  const layer=doc.getElementById("moduleDrawerLayer"),trigger=doc.getElementById("ovModulesButton");
  assert(layer.hidden, "抽屉默认必须隐藏");
  assert(doc.activeElement.id==="ovTitle", "总览切页焦点应落标题");
  for(const close of [()=>hit('#ovDrawerClose'),()=>hit('.ov-drawer-backdrop'),()=>keys('Escape'),()=>g.handleAction('back',{dataset:{}})]){
    viewport.scrollTop=97;hit('#ovModulesButton');
    assert(doc.activeElement.id==="ovDrawerClose", "打开时焦点必须进入抽屉");
    assert(viewport.inert===true && viewport.getAttribute('aria-hidden')==='true', "背景必须禁止交互并隐藏于读屏");
    assert(doc.getElementById('tabbar-slot').inert===true, "底栏也必须禁止交互");
    const last=doc.querySelector('#moduleDrawer [data-module="kit"]');
    last.focus();keys('Tab');assert(doc.activeElement.id==='ovDrawerClose', "Tab 应从末项回到关闭");
    keys('Tab',true);assert(doc.activeElement===last, "Shift+Tab 应从关闭回到末项");
    trigger.focus();assert(doc.activeElement.id==='ovDrawerClose', "外部脚本焦点也必须被约束");
    close();assert(layer.hidden&&!viewport.inert, "关闭后恢复背景交互");
    assert(doc.activeElement===trigger && viewport.scrollTop===97, "关闭后恢复来源焦点与原滚动");
    assert(trigger.getAttribute('aria-expanded')==='false', "关闭后展开语义恢复");
  }
  assert(/width:min\(320px,calc\(100% - 40px\)\)/.test(html), "抽屉宽度必须限制在手机内容区");
  assert(/#moduleDrawer \.ov-drawer-list\{[^}]*overflow-y:auto/.test(html), "长内容必须独立滚动");
  assert(/#moduleDrawerLayer \.ov-drawer-backdrop\{[^}]*background:var\(--mask\)/.test(html), "遮罩复用已定令牌");
});

check("A·埋点 · 总览页不得上报 home_view（北极星分子只算保质期管家首页）", () => {
  seedItems([itemDueIn(2)]);
  const n0 = g.EVENT_LOG.length;
  g.UI.page = "overview"; g.render();
  g.handleAction("open-overview", { dataset:{} });
  const fired = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(fired.indexOf("home_view") < 0, "总览页不得上报 home_view，实得：" + fired.join(","));
});

console.log("【B · 程序总览与左侧模块抽屉（D-198）】");

check("B1 · 左页头、独立快捷、物品/记账整宽与待办/体重并排顺序正确", () => {
  g.UI.page="overview";g.render();
  const header=doc.querySelector('.ov-header');assert(header.firstElementChild.id==="ovModulesButton","模块按钮应位于标题左侧");
  assert(doc.querySelector('[data-view="project-overview-quick"]').nextElementSibling.className==="ov-cards","快捷与概览组是兄弟区");
  assert([...doc.querySelectorAll('.ov-cards section')].map(x=>x.id).join(',')==='ovSummary,ovLedger,ovTodo,ovWeight',"四概览顺序固定");
  assert(doc.querySelectorAll('.ov-pair > section').length===2,"待办和体重并排紧凑卡");
  assert(!doc.querySelector('#viewport [data-module]'),"五模块导航只在抽屉");
  assert(/#moduleDrawer\{[^}]*left:0[^}]*translateX\(-100%\)/.test(html),"抽屉须从左侧负X进入");
  assert(/#viewport \.ov-main-value\{[^}]*overflow-wrap:anywhere/.test(html),"长数值必须允许换行");
});

check("B2 · 抽屉五个同级模块行完整，待办角标读当前状态", () => {
  g.UI.page="overview";g.render();hit('#ovModulesButton');
  const rows=doc.querySelectorAll('#moduleDrawer [data-module]');
  assert(rows.length===5, "抽屉必须恰好五模块");
  assert([...rows].map(x=>x.dataset.module).join(',')==='expiry,ledger,todo,weight,kit', "五模块顺序应固定");
  for(const name of ['保质期管家','记账','待办','瘦了么','百宝箱'])assert(doc.getElementById('moduleDrawer').textContent.includes(name), "缺模块："+name);
  const n=ctx.__M_TODO__.unfinished().length,badge=doc.querySelector('#moduleDrawer [data-module="todo"] .toolbadge');
  assert(n?badge&&badge.textContent===(n>99?'99+':String(n)):!badge, "待办角标必须来自当前未完成数据");
  hit('#ovDrawerClose');
});
check("B3 · 入口表里的每个模块 id 都真实存在（防漂移）", () => {
  const regIds = g.TOOLS.map(t => t.id);
  // 百宝箱与瘦了么不在注册表（它们在小程序端合并渲染）→ 允许，但必须在小程序端存在
  const miniIds = ["kit", "weight"];
  assert(Array.isArray(g.MODULE_ENTRIES) && g.MODULE_ENTRIES.length === 5,
    "入口表必须导出且恰好 5 条，实得 " + (g.MODULE_ENTRIES ? g.MODULE_ENTRIES.length : "undefined"));
  for (const m of g.MODULE_ENTRIES){
    assert(m.id && m.name && m.desc, "入口项字段不全：" + JSON.stringify(m));
    const known = regIds.indexOf(m.id) >= 0 || miniIds.indexOf(m.id) >= 0;
    assert(known, "入口表里的模块 id 不存在：" + m.id);
  }
  // ⚠️ 注册表里的每个 **live** 工具都必须出现在入口表里（漏了 = 用户在总览页看不到它）
  for (const id of regIds){
    const t = g.findTool(id);
    if (!t || t.status !== "live") continue;      // 占位工具本轮已随 D-185 移除（生产端删除断 ②）
    assert(g.MODULE_ENTRIES.some(m => m.id === id), "注册表工具未出现在入口表里：" + id);
  }
});

check("B4 · 无占位卡、无「设为默认」入口；每个入口卡都可点且如实标注", () => {
  g.UI.page = "overview"; g.render();
  g.openModuleDrawer(doc.getElementById("ovModulesButton"));
  const h = doc.getElementById("moduleDrawer").innerHTML;
  // ⚠️ **D-185**：占位工具整体移除 → 不得再出现「开发中」占位卡
  assert(h.indexOf("开发中") < 0, "不得出现「开发中」占位卡（D-185 占位工具已移除）");
  assert(h.indexOf('data-module="countdown"') < 0, "不得出现那个占位工具的入口卡（D-185）");
  // ⚠️ **D-187**：「设为默认」功能整体移除 → 不得有任何设默认入口
  assert(h.indexOf('data-act="set-default"') < 0, "不得出现「设为默认」动作（D-187 已移除）");
  assert(h.indexOf("设为默认") < 0, "不得出现「设为默认」文案（D-187 已移除）");
  assert(h.indexOf("取消默认") < 0, "不得出现「取消默认」文案（D-187 已移除）");
  // ⚠️ **D-188（2026-11-04）**：四个模块的页面**已并入本原型** → 「只在小程序端提供」的标注
  //   **必须清零**（留着 = 界面说谎：点进去真有页面）；入口卡仍**必须可点**（不是死按钮）。
  assert(h.indexOf("仅在小程序端") < 0 && h.indexOf("仅小程序端") < 0,
    "模块页面已并入本原型 → 入口卡不得再标「只在小程序端提供」（留着 = 界面说谎）");
  const cards = h.match(/<button[^>]*class="toolcard[^"]*"[^>]*>/g) || [];
  assert(cards.length === 5, "五张入口卡都必须是可点的 <button>（整卡可点），实得 " + cards.length + " 张");
  g.closeModuleDrawer();
});

check("B5 · 无「设为默认」引导文案（D-187 · 旧口径反转）", () => {
  // ⚠️ 旧口径是「引导文案恒显」（设与未设默认两种状态都显示）→ 该功能已整体删除 → 口径**反转**：
  //   任何页面都不得再出现这句文案（出现了 = 功能没删干净）。
  const LINE = "挑一个开始用。设为默认后，下次打开就直接进它。";
  g.UI.page = "overview"; g.render();
  assert(vis().indexOf(LINE) < 0, "总览页不得再出现「挑一个开始用。设为默认后…」引导文案（D-187 已移除）");
  g.UI.page = "home"; g.render();
  assert(vis().indexOf(LINE) < 0, "工具首页也不得再出现该引导文案（D-187 已移除）");
});

check("B7 · 程序总览清空expiry底栏，模块内部保留自己的导航", () => {
  g.UI.page="overview";g.render();assert(tabSlot.innerHTML==="","程序总览不得渲染expiry专属底栏");
  g.UI.page="home";g.render();assert(tabSlot.innerHTML.includes('data-page="home"'),"expiry模块仍保留底栏");
});
console.log("【C · expiry首页保留7日日历条】");

check("C1 · 7 日日历条 7 列等宽、今天反白、不横溢", () => {
  seedItems([itemDueIn(0), itemDueIn(2)]);
  g.UI.page = "home"; g.render();
  const h = vis();
  const strip = h.slice(h.indexOf('class="weekstrip"'));
  const seg = strip.slice(0, strip.indexOf("</div>") + 6);
  const n = (seg.match(/class="weekday/g) || []).length;
  assert(n === 7, "7 日条应有 7 列，实得 " + n);
  assert((seg.match(/today/g) || []).length === 1, "今天那一列必须唯一反白");
  // ⚠️ 不得有横向滚动容器（手机端禁止 overflow:auto）
  assert(h.indexOf("weekstrip") >= 0 && !/weekstrip[^}]*overflow\s*:\s*auto/.test(h), "7 日条不得横溢");
  // ⚠️ **r66 · 质量审查 P0-2 守卫**：必须**同时有过去列和未来列**。
  //   原实现是「过去 6 天 + 今天」→ future 一格都不出现 → 我为 future 写的「实线描边」
  //   **永远是死代码** → 规格与实现永久分叉。
  //   → 口径：前后各 3 天 + 今天 → 过去 3 列 + 未来 3 列 + 今天 1 列。
  const pastCols = (seg.match(/weekday past/g) || []).length;
  const futureCols = (seg.match(/weekday future/g) || []).length;
  assert(pastCols === 3, "7 日条应有 3 列过去日期（前后各 3 天），实得 " + pastCols);
  assert(futureCols === 3, "7 日条应有 3 列未来日期（前后各 3 天）—— "
    + "若为 0，说明 future 的非颜色线索是死代码（规格与实现分叉）");
  // ⚠️ **未来列必须真的出现「实线描边」线索**（否则 P0-2 只是数字变了，线索仍失效）
  const cssAll = (fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8")
    .match(/<style>([\s\S]*?)<\/style>/) || ["",""])[1].replace(/\/\*[\s\S]*?\*\//g, "");
  assert(/\.weekday\.future\{[^}]*border-style\s*:\s*solid/.test(cssAll),
    "未来列的实线描边线索必须存在（配合 P0-2 的口径改动才生效）");
});

check("C2 · 「当天到期件数」= decorate() 后按 expiryISO 分桶的实际计数", () => {
  seedItems([itemDueIn(0), itemDueIn(0), itemDueIn(1), itemDueIn(3)]);
  const todayISO = g.toISO(g.today());
  const expectToday = g.DB.items.map(g.decorate).filter(it => it.expiryISO === todayISO).length;
  assert(expectToday === 2, "夹具前提：今天应有 2 件到期，实得 " + expectToday);
  g.UI.page = "home"; g.render();
  const h = vis();
  const strip = h.slice(h.indexOf('class="weekstrip"'));
  const seg = strip.slice(0, strip.indexOf("</div>") + 6);
  // 今天那一格里必须写「2 件」
  const todayCell = seg.slice(seg.indexOf("today"));
  const cellEnd = todayCell.indexOf("</button>");
  const cell = todayCell.slice(0, cellEnd);
  assert(cell.indexOf(expectToday + " 件") >= 0, "今天列必须显示「" + expectToday + " 件」，实得：" + cell.replace(/\s+/g, " "));
});

check("C·非颜色线索 · 过去 / 未来日期必须有非颜色线索（DoD 38 / UX-A-28）", () => {
  seedItems([itemDueIn(0)]);
  const src = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
  const css = (src.match(/<style>([\s\S]*?)<\/style>/) || ["",""])[1].replace(/\/\*[\s\S]*?\*\//g, "");
  // ⚠️ **r66 · 视觉走查改版后的正确口径**：过去 = **虚线**，未来 = **实线**。
  //   ⚠️ **旧口径要求两者都是虚线 → 那等于「没有形状区分度」** → 只剩颜色能区分
  //   → 等于把「只靠颜色区分」当成了合规，这条断言是在**奖励缺陷**。已改。
  assert(/\.weekday\.past\{[^}]*border-style\s*:\s*dashed/.test(css),
    "过去日期必须有**虚线**描边（非颜色线索 · 虚/实是纯形状差异）");
  assert(/\.weekday\.future\{[^}]*border-style\s*:\s*solid/.test(css),
    "未来日期必须是**实线**描边 —— 若与过去同为虚线，两者形状无差异 → 线索失效");
  assert(/\.weekday\.past \.wnum\{[^}]*text-decoration\s*:\s*line-through/.test(css),
    "过去日期的数字必须有**删除线**（第二条非颜色线索）");
  assert(/\.weekday\.today \.wnum\{[^}]*text-decoration\s*:\s*none/.test(css),
    "今天那一列**不得**画删除线（反白块上的横杠会被读成「已划掉」）");
  // ⚠️ **角标必须已被移除**：r66 第一版用 9px 的「—」/「+」角标 → 高倍实拍证明
  //   ① 贴在数字左侧 = 读成「−23」的负号；② 24px 网格里几乎不可见。
  //   → 角标类名必须从 CSS 和渲染里**同时消失**（留一半 = 视觉走查的问题没真修好）。
  assert(!/\.weekday \.wmark\{/.test(css), "旧的 `.wmark` 角标样式必须删除（实拍证明不可见且歧义）");
  assert(!/class="wmark"/.test(src), "旧的 `wmark` 角标元素必须删除（实拍证明不可见且歧义）");
  // 且渲染里带状态文字线索（虚线/删除线对读屏无效）
  g.UI.page = "home"; g.render();
  const h = vis();
  const strip = h.slice(h.indexOf('class="weekstrip"'));
  assert(strip.indexOf("已过") >= 0, "过去日期必须有**文字**线索「已过」（虚线/删除线对读屏无效）");
  assert(strip.indexOf("aria-label") >= 0, "7 日条每格必须有 aria-label（读屏线索）");
});

console.log("【G · 本次未碰 L1】");

check("G4 · L1 仍是逐字节副本（本次没动 core.js）", () => {
  const a = fs.readFileSync(path.join(ROOT, "prototype", "core.js"), "utf8");
  const b = fs.readFileSync(path.join(ROOT, "miniprogram", "utils", "core.js"), "utf8");
  assert(a === b, "prototype/core.js 与 miniprogram/utils/core.js 不再是逐字节副本");
});

check("VM 模块初始化和事件无异常（不代表真实浏览器点击/视觉通过）",()=>{assert(!ctx.__MERGE_MODULE_ERRORS__||ctx.__MERGE_MODULE_ERRORS__.length===0,"模块初始化错误："+JSON.stringify(ctx.__MERGE_MODULE_ERRORS__));assert(!ctx.__LAST_ERROR__,"全局事件错误："+ctx.__LAST_ERROR__);assert(vmErrors.length===0,"VM DOM 错误："+vmErrors.join("；"));});

/* ---------- 收尾 ---------- */
g.DB.items = backup.items;
if (backup.hadDefaultTool) g.DB.defaultTool = backup.defaultTool;   // D-187：该键已不存在 → 不复活
g.everAdded = backup.everAdded;

dom.window.close();
console.log("\n==============================================");
if (failures.length){
  console.log("❌ 专项验证失败 " + failures.length + " 项（通过 " + passes + " 项）");
  for (const f of failures) console.log("   - " + f);
  process.exit(1);
}
console.log("✅ 专项验证全部通过（" + passes + " 项）");
