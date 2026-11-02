/**
 * 「原型优化」三项功能的**专项验证**（r66 · A / B / C 项）
 * ============================================================================
 * **为什么单独一个文件**（而不是塞进 `tools/selfcheck.js`）：
 *   `selfcheck.js` 是**逐字节副本闸 + 文档对账闸**的宿主 —— 它的每一条断言都参与
 *   「L1 未被改动」「文档数字未漂移」的对账；往里加**依赖具体实现细节**的新断言
 *   会让「改了功能实现」与「改了闸门」两件事纠缠在一起 → 回归时难以定位。
 *   → 本文件只做**行为验证**，不碰任何「规格 ↔ 实现」的对账口径。
 *
 * **它验什么**（对应 `docs/requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md` 的验收标准）：
 *   - A1  总览页存在、`renderOverview()` 挂在 `window.__APP__` 上
 *   - A2  总览页**不渲染「设为默认」**，且**不能**被设为默认工具
 *   - A3  评分卡数字**由真实数据算出**；全空数据时**不显示假分**
 *   - A4  「即将过期」区条数 = 首页统计卡「已到期 + 即将到期」之和
 *   - A5  物品名经 `escapeHTML` 转义
 *   - A6  每条临期物品的倒计时与首页**同源同口径**
 *   - A8  无数据源的工具显示「仅小程序端」引导态，**不显示假数据**
 *   - A9  总览页每个入口都能到达目标（无死链）
 *   - B1  工具箱页含 **4 段**结构
 *   - B2  **6 个工具全部可见**
 *   - B3  分组表里的每个工具 id 都真实存在（防漂移）
 *   - B4  占位工具不可点、无「设为默认」、标「开发中」
 *   - B5  DoD 94 引导文案恒显
 *   - B7  工具箱页**不渲染底部导航**
 *   - C1  7 日日历条 7 列等宽、今天反白、**不横溢**
 *   - C2  「当天到期件数」= `decorate()` 后按 `expiryISO` 分桶的实际计数
 *   - G4  本次**没有碰 L1**（`core.js` 逐字节副本仍在）
 *
 * ⚠️ **判定口径**：本文件**不要求全绿**才算通过 —— 它是**新增功能的行为验证**，
 *   任何一条红都意味着「本次引入的功能有缺陷」→ **必须全绿**。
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

/* ---------- 极简 DOM stub（与 selfcheck 同款语义，独立一份避免耦合）---------- */
let store = {};
function makeEl(tag){
  return {
    tagName: (tag || "div").toUpperCase(), children: [], dataset: {}, style: {}, _html: "", _text: "",
    classList: { _s: new Set(), add(c){ this._s.add(c); }, remove(c){ this._s.delete(c); },
                 contains(c){ return this._s.has(c); }, toggle(c,f){ f ? this._s.add(c) : this._s.delete(c); } },
    get innerHTML(){ return this._html; }, set innerHTML(v){ this._html = String(v); },
    get textContent(){ return this._text; }, set textContent(v){ this._text = String(v); },
    appendChild(c){ this.children.push(c); return c; },
    removeChild(c){ this.children = this.children.filter(x=>x!==c); },
    addEventListener(){}, removeEventListener(){}, focus(){}, click(){},
    querySelector(){ return makeEl("div"); }, querySelectorAll(){ return []; }, closest(){ return null; },
    getBoundingClientRect(){ return { top:0,left:0,width:390,height:844 }; },
    value: "", type: "", id: "", name: ""
  };
}
const viewport = makeEl("div"), tabSlot = makeEl("div"), toastEl = makeEl("div");
const modalEl = makeEl("div"), maskEl = makeEl("div"), clockEl = makeEl("span");
const toastHistory = [];
{
  let _t = "";
  Object.defineProperty(toastEl, "textContent", {
    configurable: true,
    get(){ return _t; }, set(v){ _t = String(v); toastHistory.push(_t); }
  });
}
const elCache = {};
const doc = {
  documentElement: { style: { setProperty(){}, removeProperty(){} } },
  getElementById(id){
    if (elCache[id]) return elCache[id];
    const known = { viewport, "tabbar-slot":tabSlot, toast:toastEl, modal:modalEl, mask:maskEl, clock:clockEl };
    if (known[id]) return known[id];
    return (elCache[id] = makeEl("div"));
  },
  createElement(t){ return makeEl(t); },
  querySelector(){ return makeEl("div"); },
  addEventListener(){}, removeEventListener(){}
};
const sandbox = {
  console, setTimeout: (fn) => { fn(); return 0; }, clearTimeout: () => 0,
  setInterval: () => 0, clearInterval: () => 0,
  document: doc, innerWidth: 1440, innerHeight: 900,
  localStorage: {
    getItem: k => (k in store ? store[k] : null),
    setItem: (k,v) => { store[k] = String(v); },
    removeItem: k => { delete store[k]; }
  },
  Blob: class { constructor(a){ this.parts = a; } },
  URL: { createObjectURL: () => "blob:x", revokeObjectURL(){} },
  Date, Math, JSON, Number, String, Array, Object, isNaN, parseInt, parseFloat
};
sandbox.window = sandbox; sandbox.globalThis = sandbox;
sandbox.addEventListener = function(){}; sandbox.removeEventListener = function(){};

let failures = [];
let passes = 0;
function check(name, fn){
  try{ fn(); passes++; console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
}
function assert(cond, msg){ if (!cond) throw new Error(msg || "断言失败"); }

const ctx = vm.createContext(sandbox);
vm.runInContext(coreSrc, ctx, { filename: "core.js" });
vm.runInContext(code, ctx, { filename: "prototype.js" });
const g = ctx.__APP__;
const vis = () => String(viewport.innerHTML);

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
const backup = { items: g.DB.items, defaultTool: g.DB.defaultTool, everAdded: g.everAdded };

console.log("【A · 今日总览聚合页】");

check("A1 · 原型存在 overview 页，renderOverview 挂在 window.__APP__ 上", () => {
  assert(typeof g.renderOverview === "function", "renderOverview 未挂到 __APP__");
  g.UI.page = "overview";
  g.render();
  assert(g.UI.page === "overview", "渲染分发链里没有 overview 分支");
  assert(vis().indexOf("今日总览") >= 0, "总览页未渲染出标题");
});

check("A2 · 总览页不渲染「设为默认」，且不能被设为默认工具", () => {
  const before = g.DB.defaultTool;
  g.UI.page = "overview"; g.render();
  assert(vis().indexOf('data-act="set-default"') < 0, "总览页不得渲染「设为默认」");
  assert(vis().indexOf("设为默认") < 0, "总览页不得出现「设为默认」文案");
  // ① 总览**这个非工具对象**不得成为默认工具
  assert(g.resolveDefaultTool("overview") === null, "overview 不是工具，不得被 resolveDefaultTool 认成有效默认");
  g.handleAction("set-default", { dataset:{ tool:"overview" } });
  assert(g.DB.defaultTool === before, "overview 不得被设为默认工具，实际：" + g.DB.defaultTool);
  // ② **在总览页语境下**，不得通过任何路径把别的工具设为默认（验收原文「不能通过任何路径」）
  g.handleAction("set-default", { dataset:{ tool:"expiry" } });
  assert(g.DB.defaultTool === before, "总览页路径不得让任何工具被设为默认，实际：" + g.DB.defaultTool);
});

check("A3 · 评分卡分数由真实数据算出；全空数据时不显示假分", () => {
  // ① 全空 → 不给分
  g.DB.items = [];
  const emptyScore = g.overviewScore();
  assert(emptyScore === null, "全空数据时 overviewScore 必须返回 null（不得给假分），实得：" + JSON.stringify(emptyScore));
  g.UI.page = "overview"; g.render();
  const h = vis();
  assert(h.indexOf("还没有数据") >= 0, "全空时必须显示「还没有数据」");
  assert(!/\/ 100/.test(h), "全空时不得显示「/ 100」这种分数形态");
  assert(h.indexOf("记下第一件物品") >= 0, "全空时必须给出「记下第一件物品」的出口");
  // ② 有数据 → 分数随数据变化
  seedItems([itemDueIn(3), itemDueIn(10)]);
  const s1 = g.overviewScore();
  assert(s1 && typeof s1.score === "number", "有数据时必须给出分数");
  seedItems([itemDueIn(3), itemDueIn(10), itemDueIn(-2)]);
  const s2 = g.overviewScore();
  assert(s2.score < s1.score, "新增一件过期物品后分数必须下降（说明分数真由数据算出），" + s1.score + " → " + s2.score);
});

check("A4 · 「即将过期」区条数 = 首页统计卡「已到期 + 即将到期」之和", () => {
  seedItems([itemDueIn(-1), itemDueIn(2), itemDueIn(3), itemDueIn(40), itemDueIn(50)]);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.UI.page = "overview"; g.render();
  const h = vis();
  const expect = g.statCount("all","expired") + g.statCount("all","expiring");
  assert(expect === 3, "夹具前提：应有 3 件临期，实得 " + expect);
  // 总览页的 hint 文案里带的件数必须等于 expect
  assert(h.indexOf(expect + " 件要处理") >= 0, "总览页「即将过期」区的件数必须与统计卡同源，实得：" + expect);
  // 列表里渲染的条数 = min(expiring, 5)
  const n = (h.match(/class="ovitem"/g) || []).length;
  assert(n === Math.min(expect, 5), "临期列表条数应为 min(" + expect + ", 5)，实得 " + n);
});

check("A5 · 物品名经 escapeHTML 转义", () => {
  seedItems([itemDueIn(2, { name: "<img src=x onerror=alert(1)>" })]);
  g.UI.page = "overview"; g.render();
  const h = vis();
  assert(h.indexOf("<img src=x") < 0, "物品名里的标签必须被转义");
  assert(h.indexOf("&lt;img src=x") >= 0, "转义后的实体应出现在渲染结果里");
});

check("A6 · 临期物品的倒计时与首页列表同源同口径（同一件物品完全一致）", () => {
  seedItems([itemDueIn(2, { name: "同源验证品" })]);
  g.UI.page = "overview"; g.render();
  const ovHtml = vis();
  g.UI.page = "home"; g.render();
  const homeHtml = vis();
  // 抽取同一件物品在两处的倒计时片段
  const grab = (h) => {
    const i = h.indexOf("同源验证品");
    assert(i >= 0, "两处都必须渲染这件物品");
    const seg = h.slice(i, i + 700);
    const m = seg.match(/class="cd[^"]*"[^>]*>([\s\S]{0,40}?)<\/div>/);
    return m ? m[1].replace(/<[^>]*>/g, "").trim() : "";
  };
  const a = grab(ovHtml), b = grab(homeHtml);
  assert(a && b, "两处都必须渲染出倒计时格（总览：" + a + " / 首页：" + b + "）");
  assert(a === b, "同一件物品的倒计时在两处必须完全一致，总览：" + a + " / 首页：" + b);
});

check("A8 · 无数据源的工具显示「仅小程序端」引导态，不显示假数据", () => {
  seedItems([itemDueIn(2)]);
  g.UI.page = "overview"; g.render();
  const h = vis();
  assert(h.indexOf("待办仅在小程序端提供") >= 0, "待办块必须显示「仅小程序端」引导态");
  assert(h.indexOf("还没记过账") >= 0, "收支块必须显示空态引导（不显示假数据）");
  // ⚠️ 不得出现任何金额形态的数字（原型没有账目 → 出现金额就是假数据）
  assert(!/¥\s*\d/.test(h), "原型没有账目数据，不得出现金额（界面说谎）");
});

check("A9 · 总览页每个入口都能到达目标（无死链）", () => {
  seedItems([itemDueIn(2)]);
  g.UI.page = "overview"; g.render();
  // ① 工具箱入口卡 → 总览页
  g.UI.page = "tools"; g.render();
  assert(vis().indexOf('data-act="open-overview"') >= 0, "工具箱页必须有「今日总览」入口");
  g.handleAction("open-overview", { dataset:{} });
  assert(g.UI.page === "overview", "点入口卡必须进入总览页");
  // ② 快速开始「记下一件物品」→ 添加页
  g.handleAction("quick-add", { dataset:{} });
  assert(g.UI.page === "add", "「记下一件物品」必须进添加页");
  // ③ 快速开始其余三格 → 明确告知「仅在小程序端」（不跳到别的工具）
  toastHistory.length = 0;
  for (const act of ["quick-ledger", "quick-todo", "quick-weight"]){
    g.UI.page = "overview"; g.render();
    g.handleAction(act, { dataset:{} });
    assert(g.UI.page === "overview", act + " 不得跳到别的工具页（那是界面说谎）");
  }
  assert(toastHistory.length === 3, "三格都必须各给一条提示，实得 " + toastHistory.length);
  for (const t of toastHistory) assert(t.indexOf("仅在小程序端") >= 0, "提示必须说清「仅在小程序端」：" + t);
  // ④ 返回 → 工具箱页
  g.UI.page = "overview"; g.render();
  g.handleAction("back", { dataset:{} });
  assert(g.UI.page === "tools", "总览页返回必须回工具箱页");
});

check("A10 · 焦点管理：切页后焦点必须落在新页标题上（r66 · 质量审查 P0-1）", () => {
  seedItems([itemDueIn(2)]);
  g.UI.page = "overview"; g.render();
  const src = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
  // ① 总览页必须有 `tabindex="-1"` 的标题元素作为焦点落点
  assert(/<h1 id="ovTitle" tabindex="-1">/.test(src),
    "总览页必须有 `<h1 id=\"ovTitle\" tabindex=\"-1\">` 作为焦点落点（读屏要念出「今日总览 标题」）");
  // ② `renderOverview()` 必须**返回**焦点落点 id（渲染只声明，不自己落焦）
  const r = g.renderOverview();
  assert(r === "ovTitle", "renderOverview() 必须返回焦点落点 id「ovTitle」，实得 " + JSON.stringify(r));
  // ③ `render()` 必须消费这个返回值并落焦（只在 overview 页）
  assert(/focusId\s*=\s*renderOverview\(\)/.test(src), "render() 必须接收 renderOverview() 的返回值作为焦点落点");
  assert(/el\.focus\(\)/.test(src), "render() 必须真的调用 focus() 落焦（只声明不落焦 = 没修）");
  // ④ ⚠️ **r66 · 焦点管理口径最终裁决（推翻第一版断言）**
  //    第一版断言「3 个「仅在小程序端」的宫格必须 tabindex="-1"」—— **这个断言本身在奖励缺陷**：
  //    ① 那 3 个宫格点击后会弹 toast「该工具仅在小程序端提供」→ **有诚实反馈**，不是死按钮
  //       → 移出 Tab 序 = 键盘用户比鼠标用户少 3 个可操作项 = **制造新的能力不对等**；
  //    ② 更严重：第一版还误伤了 `.emptyaction`（「记下第一件物品」→ 添加页，是**真入口**）
  //       → 移出 Tab 序 = 键盘用户**到不了一个真能用的按钮**。
  //    → 现在口径：**全部留在 Tab 序 + 如实 aria-label**，并**禁止** aria-disabled（语义与行为矛盾）。
  const ov = g.renderOverview ? (function(){
    g.UI.page = "overview"; g.render(); return vis();
  })() : "";
  const quickBtns = (ov.match(/class="quickaction[^"]*"[^>]*>/g) || []);
  assert(quickBtns.length === 4, "快速开始应有 4 个宫格，实得 " + quickBtns.length);
  const noTab = quickBtns.filter(b => /tabindex="-1"/.test(b)).length;
  assert(noTab === 0,
    "4 个宫格都必须留在 Tab 序（它们都有响应：1 个进添加页，3 个弹诚实提示）→ "
    + "移出 Tab 序会让键盘用户能力不对等，实得 " + noTab + " 个被移出");
  // ⑤ 真入口「记下一件物品」必须留在 Tab 序（**它能真的进添加页**）
  const addBtn = (ov.match(/class="quickaction q-plum"[^>]*>/) || [""])[0];
  assert(addBtn.indexOf('tabindex="-1"') < 0,
    "「记下一件物品」是**真入口**（能进添加页）→ 不得移出 Tab 序");
  // ⑤' ⚠️ **空态的「记下第一件物品」也是真入口** → 不得被误伤
  //    ⚠️ **必须切到空态再断言**：当前夹具 `seedItems([itemDueIn(2)])` 有数据
  //    → 空态分支**根本没渲染** → 直接在有数据的 DOM 里找它必然落空（这是我第一版的错，
  //    属于「断言没走到被测分支」而不是「实现有缺陷」）。
  const savedItems = g.DB.items.slice();
  g.DB.items = [];
  g.UI.page = "overview"; g.render();
  const ovEmpty = vis();
  const emptyBtn = (ovEmpty.match(/class="emptyaction"[^>]*>/) || [""])[0];
  assert(emptyBtn, "空态必须渲染「记下第一件物品」按钮");
  assert(emptyBtn.indexOf('tabindex="-1"') < 0,
    "空态的「记下第一件物品」是**真入口**（能进添加页）→ 不得被误移出 Tab 序");
  g.DB.items = savedItems;
  g.UI.page = "overview"; g.render();
  // ⑤'' 不得用 aria-disabled 伪装禁用态（它们**有响应**，标 disabled = 语义与行为矛盾）
  assert(ov.indexOf('aria-disabled') < 0,
    "「仅在小程序端」的宫格**有响应**（弹 toast）→ 不得标 aria-disabled（那是禁用态语义）");
  // ⑥ 那 3 个非落点宫格必须有 aria-label **如实说明**「仅在小程序端」
  for (const act of ["quick-ledger", "quick-todo", "quick-weight"]){
    const re = new RegExp('data-act="' + act + '"[\\s\\S]{0,220}?aria-label="([^"]*)"');
    const m = ov.match(re);
    assert(m, act + " 必须有 aria-label");
    assert(m[1].indexOf("仅在小程序端") >= 0,
      act + " 的 aria-label 必须**如实说明**「仅在小程序端」（读屏用户不该白点），实得：" + m[1]);
    // ⚠️ WCAG 2.5.3「Label in Name」：aria-label 必须**包含可见文字** → 语音控制能命中
    const visTxt = act === "quick-ledger" ? "记一笔" : (act === "quick-todo" ? "排日程" : "记体重");
    assert(m[1].indexOf(visTxt) >= 0,
      act + " 的 aria-label 必须包含可见文字「" + visTxt + "」（WCAG 2.5.3 Label in Name），实得：" + m[1]);
  }
});

check("A·埋点 · 总览页不得上报 home_view（北极星分子只算保质期管家首页）", () => {
  seedItems([itemDueIn(2)]);
  const n0 = g.EVENT_LOG.length;
  g.UI.page = "overview"; g.render();
  g.handleAction("open-overview", { dataset:{} });
  const fired = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(fired.indexOf("home_view") < 0, "总览页不得上报 home_view，实得：" + fired.join(","));
});

console.log("【B · 工具箱分组导航】");

check("B1 · 工具箱页含品牌头 + 总览入口 + 分组导航 + 引导文案 4 段", () => {
  g.UI.page = "tools"; g.render();
  const h = vis();
  assert(h.indexOf('class="brandbox"') >= 0, "缺品牌头");
  assert(h.indexOf('data-act="open-overview"') >= 0, "缺今日总览入口");
  assert(h.indexOf('class="grouphead"') >= 0, "缺分组导航（分区标题）");
  assert(h.indexOf("挑一个开始用。设为默认后，下次打开就直接进它。") >= 0, "缺底部引导文案");
});

check("B2 · 6 个工具全部可见", () => {
  g.UI.page = "tools"; g.render();
  const h = vis();
  for (const name of ["保质期管家", "记账", "待办", "瘦了么", "百宝箱", "倒计时"]){
    assert(h.indexOf(name) >= 0, "工具箱页缺少工具：" + name);
  }
  const n = (h.match(/class="toolcard/g) || []).length;
  assert(n === 6, "应有 6 张工具卡，实得 " + n);
});

check("B3 · 分组表里的每个工具 id 都真实存在（防漂移）", () => {
  const regIds = g.TOOLS.map(t => t.id);
  // 百宝箱与瘦了么不在注册表（它们在小程序端合并渲染）→ 允许，但必须在小程序端存在
  const miniIds = ["kit", "weight"];
  for (const grp of g.TOOL_GROUPS){
    assert(grp.title && grp.title.trim(), "分组标题不得为空");
    assert(grp.tools.length > 0, "空分组不得渲染：" + grp.id);
    for (const t of grp.tools){
      assert(t.id && t.name && t.desc, "分组项字段不全：" + JSON.stringify(t));
      const known = regIds.indexOf(t.id) >= 0 || miniIds.indexOf(t.id) >= 0;
      assert(known, "分组表里的工具 id 不存在：" + t.id);
    }
  }
  // ⚠️ 注册表里的每个工具都必须出现在某个分组里（漏了 = 用户在工具箱页看不到它）
  for (const id of regIds){
    let found = false;
    for (const grp of g.TOOL_GROUPS) if (grp.tools.some(t => t.id === id)) found = true;
    assert(found, "注册表工具未出现在任何分组里：" + id);
  }
});

check("B4 · 占位工具不可点、无「设为默认」、标「开发中」", () => {
  g.UI.page = "tools"; g.render();
  const h = vis();
  assert(h.indexOf('data-act="open-tool" data-tool="countdown"') < 0, "占位工具不得有可点入口");
  assert(h.indexOf('data-act="set-default" data-tool="countdown"') < 0, "占位工具不得有「设为默认」");
  assert(h.indexOf("开发中") >= 0, "占位工具必须标「开发中」");
  // ⚠️ 「仅小程序端」的工具同样不可点、不可设为默认
  for (const id of ["ledger", "todo", "kit", "weight"]){
    assert(h.indexOf('data-act="open-tool" data-tool="' + id + '"') < 0, id + " 在原型里不得有可点入口");
    assert(h.indexOf('data-act="set-default" data-tool="' + id + '"') < 0, id + " 在原型里不得有「设为默认」");
  }
  assert(h.indexOf("仅小程序端") >= 0, "必须标注「仅小程序端」");
});

check("B5 · DoD 94 引导文案恒显（设与未设默认两种状态）", () => {
  const LINE = "挑一个开始用。设为默认后，下次打开就直接进它。";
  g.DB.defaultTool = null;
  g.UI.page = "tools"; g.render();
  assert(vis().indexOf(LINE) >= 0, "未设默认时必须显示引导文案");
  g.DB.defaultTool = "expiry";
  g.UI.page = "tools"; g.render();
  assert(vis().indexOf(LINE) >= 0, "已设默认时必须显示引导文案");
  g.DB.defaultTool = null;
});

check("B7 · 工具箱页不渲染底部导航", () => {
  g.UI.page = "tools"; g.render();
  assert(tabSlot.innerHTML.indexOf("tabbar") < 0, "工具箱页不得渲染底部导航（§4.3）");
  // ⚠️ 总览页**要**渲染底部导航（它归属项目外壳层）
  g.UI.page = "overview"; g.render();
  assert(tabSlot.innerHTML.indexOf("tabbar") >= 0, "总览页应渲染底部导航");
  // 且首项是「总览」本身
  assert(tabSlot.innerHTML.indexOf('data-page="overview"') >= 0, "总览页底部导航首项应是「总览」");
});

console.log("【C · 7 日日历条】");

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

/* ---------- 收尾 ---------- */
g.DB.items = backup.items;
g.DB.defaultTool = backup.defaultTool;
g.everAdded = backup.everAdded;

console.log("\n==============================================");
if (failures.length){
  console.log("❌ 专项验证失败 " + failures.length + " 项（通过 " + passes + " 项）");
  for (const f of failures) console.log("   - " + f);
  process.exit(1);
}
console.log("✅ 专项验证全部通过（" + passes + " 项）");
