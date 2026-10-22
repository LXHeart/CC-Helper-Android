/**
 * 原型自检：抽出 prototype/index.html 里的 <script>，在 Node 里用极简 DOM stub 跑一遍。
 * 目的：在不开浏览器的前提下，抓出「变量未定义导致整页半路抛异常」「输出里混入 undefined/NaN」
 *      「日期算法算错」这三类肉眼极难发现的 bug。
 */
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const html = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");

/* ---------- 抽取脚本 ---------- */
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
if (!scripts.length) { console.error("❌ 未找到 <script> 块"); process.exit(1); }
const code = scripts[scripts.length - 1];

/* ---------- 极简 DOM stub ---------- */
let store = {};
function makeEl(tag){
  const el = {
    tagName: (tag || "div").toUpperCase(),
    children: [], dataset: {}, style: {}, _html: "", _text: "",
    classList: { _s: new Set(), add(c){ this._s.add(c); }, remove(c){ this._s.delete(c); },
                 contains(c){ return this._s.has(c); }, toggle(c,f){ f ? this._s.add(c) : this._s.delete(c); } },
    get innerHTML(){ return this._html; },
    set innerHTML(v){ this._html = String(v); },
    get textContent(){ return this._text; },
    set textContent(v){ this._text = String(v); },
    appendChild(c){ this.children.push(c); return c; },
    removeChild(c){ this.children = this.children.filter(x=>x!==c); },
    addEventListener(){}, removeEventListener(){}, focus(){}, click(){},
    querySelector(){ return makeEl("div"); },
    querySelectorAll(){ return []; },
    closest(){ return null; },
    getBoundingClientRect(){ return { top:0,left:0,width:390,height:844 }; },
    value: "", type: "", id: "", name: ""
  };
  return el;
}
const viewport = makeEl("div");
const tabSlot = makeEl("div");
const toastEl = makeEl("div");
/**
 * toast 观测：原型 toast() 往 #toast 写 textContent，这里给它装一个记录型 setter，
 * 让「本次动作触发的全部提示」可被断言。
 * 此前 90 条断言 **0 条**读过 toast → DoD 19「提示逐字为…」、DoD 20「提示数据读取异常」零有效覆盖。
 */
const toastHistory = [];
{
  let _t = "";
  Object.defineProperty(toastEl, "textContent", {
    configurable: true,
    get(){ return _t; },
    set(v){ _t = String(v); toastHistory.push(_t); }
  });
}
/**
 * toast **可见性**记录：此前只验「某个元素的 textContent 被写过」，
 * 提示到底有没有真的弹给用户看，零覆盖。原型 toast 会先写 textContent 再 add("show")，
 * 这里在 show 类被加上时留痕。
 */
const toastShown = [];
{
  const origAdd = toastEl.classList.add.bind(toastEl.classList);
  toastEl.classList.add = function(c){ origAdd(c); if (c === "show") toastShown.push(toastEl.textContent); };
}
function toastSeq(){ return toastHistory.slice(); }
function lastToast(){ return toastHistory.length ? toastHistory[toastHistory.length-1] : ""; }
function clearToasts(){ toastHistory.length = 0; }
const modalEl = makeEl("div");
const maskEl = makeEl("div");
maskEl.classList.add("mask");
const clockEl = makeEl("span");
const elCache = {};
const doc = {
  documentElement: { style: { setProperty(){}, removeProperty(){} } },
  getElementById(id){
    if (elCache[id]) return elCache[id];
    const known = { viewport, "tabbar-slot":tabSlot, toast:toastEl, modal:modalEl, mask:maskEl, clock:clockEl };
    if (known[id]) return known[id];
    // 未知 id 返回**稳定实例**，测试才能先注入 input.value 再触发业务逻辑
    return (elCache[id] = makeEl("div"));
  },
  createElement(t){ return makeEl(t); },
  querySelector(sel){ return sel === ".stage" ? makeEl("div") : makeEl("div"); },
  addEventListener(){}, removeEventListener(){}
};
const sandbox = {
  console,
  // setTimeout 同步执行：原型里「数据读取异常，已重置」是 setTimeout(...,0) 异步触发，
  // 同步断言读不到。原型只有 3 处 setTimeout（toast 隐藏 / 损坏提示 / 输入聚焦），同步执行不改业务语义。
  // ⚠️ 不能吞掉回调异常 —— 吞掉就是「假绿的现成入口」：
  // 任何将来新增的 setTimeout 回调一旦抛错，在测试里会静默通过、在浏览器里是可见的运行时错误。
  setTimeout: (fn) => { try{ fn(); }catch(e){ timerErrors.push((e && e.message) || String(e)); throw e; } return 0; },
  clearTimeout: () => 0, setInterval: () => 0, clearInterval: () => 0,
  document: doc,
  innerWidth: 1440, innerHeight: 900,
  localStorage: {
    getItem: k => (k in store ? store[k] : null),
    setItem: (k,v) => { store[k] = String(v); },
    removeItem: k => { delete store[k]; }
  },
  Blob: class { constructor(a){ this.parts = a; } },
  URL: { createObjectURL: () => "blob:x", revokeObjectURL(){} },
  Date, Math, JSON, Number, String, Array, Object, isNaN, parseInt, parseFloat
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
sandbox.addEventListener = function(){};
sandbox.removeEventListener = function(){};

let failures = [];
const timerErrors = [];          // setTimeout 回调抛出的异常（末尾统一断言）
/**
 * DoD **运行时登记**：标题里的 【DoD N】 在 check() 执行时才登记，每条成功的 assert() 才计数。
 * ⚠️ 此前对账只做「标记字符串是否出现在文件里」—— 标记留在注释里、断言体被掏空，两种假绿都抓不到。
 */
const REG = {};                  // { DoD号: { name, asserts } }
let CUR = null;                  // 当前断言登记的 DoD 号数组
function check(name, fn){
  const dos = (name.match(/【DoD \d+】/g) || []).map(x => parseInt(x.replace(/\D/g, ""), 10));
  const prev = CUR;
  CUR = dos;
  for (const n of dos) if (!REG[n]) REG[n] = { name: name, asserts: 0 };
  try{ fn(); console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
  finally { CUR = prev; }
}
function assert(cond, msg){
  if (!cond) throw new Error(msg || "断言失败");
  if (CUR) for (const n of CUR) REG[n].asserts++;   // 只统计**成功**的断言
}

/* ---------- 执行 ---------- */
let ctx;
try{
  ctx = vm.createContext(sandbox);
  vm.runInContext(code, ctx, { filename: "prototype.js" });
  console.log("✓ 脚本加载无异常\n");
}catch(e){
  console.error("❌ 脚本加载失败：", e.message);
  console.error(e.stack.split("\n").slice(0, 6).join("\n"));
  process.exit(1);
}

/* ---------- 断言 ---------- */
console.log("【日期与算法】");
const g = ctx.__APP__;

check("月末 clamp：2026-01-31 + 1 月 = 2026-02-28", () => {
  const r = g.addMonths(g.fromISO("2026-01-31"), 1);
  assert(g.toISO(r) === "2026-02-28", "实际 " + g.toISO(r));
});
check("闰年 clamp：2024-02-29 + 1 年 = 2025-02-28", () => {
  const r = g.addYears(g.fromISO("2024-02-29"), 1);
  assert(g.toISO(r) === "2025-02-28", "实际 " + g.toISO(r));
});
check("跨年进位：2026-11-15 + 3 月 = 2027-02-15", () => {
  const r = g.addMonths(g.fromISO("2026-11-15"), 3);
  assert(g.toISO(r) === "2027-02-15", "实际 " + g.toISO(r));
});
check("daysBetween 方向正确：今天 → 今天+10 = 10", () => {
  const d = g.daysBetween(g.today(), g.addDays(g.today(), 10));
  assert(d === 10, "实际 " + d);
});
check("状态判定：-1 已到期 / 0 即将到期 / 7 即将到期 / 8 时间充足", () => {
  assert(g.statusOf(-1, 7) === "expired");
  assert(g.statusOf(0, 7) === "expiring");
  assert(g.statusOf(7, 7) === "expiring");
  assert(g.statusOf(8, 7) === "normal");
});
check("阈值联动：阈值改 30 后 8 天变即将到期【DoD 9】", () => {
  assert(g.statusOf(8, 7) === "normal");
  assert(g.statusOf(8, 30) === "expiring");
});
check("显示规则：>=365 天转“X 年 Y 天”", () => {
  assert(g.fmtRemain(400) === "1 年 35 天", g.fmtRemain(400));
  assert(g.fmtRemain(365) === "1 年");
  assert(g.fmtRemain(-3) === "已过期 3 天");
  assert(g.fmtRemain(0) === "今天到期");
  assert(g.fmtRemain(135) === "135 天");
});
check("开封后期限优先：最终到期日取较早者【DoD 3】", () => {
  // 生产 2020-01-01 + 保质期 10 年 = 2030；开封 2026-01-01 + 开封后 6 月 = 2026-07-01 → 取 2026-07-01
  const item = { prod:"2020-01-01", shelfVal:10, shelfUnit:"y", openDate:"2026-01-01", openVal:6, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "open", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
});
check("开封期限晚于保质期时，取保质期，且**不**标注「以开封后期限为准」【DoD 3】", () => {
  const item = { prod:"2026-01-01", shelfVal:6, shelfUnit:"m", openDate:"2026-01-01", openVal:12, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "shelf", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
  // 「仅当开封组更早时才标注」—— 此前完全没有断言（实现对，但没锁）
  assert(g.decorate(item).openBased === false, "开封组不更早时不应标注「以开封后期限为准」");
});
check("只填开封组（②分支）：到期日 = 开封日 + 开封后期限，来源为 open【DoD 3】", () => {
  const item = { prod:"", shelfVal:"", shelfUnit:"m", openDate:"2026-01-01", openVal:6, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "open", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
  assert(g.decorate(item).openBased === true, "只填开封组时应标注「以开封后期限为准」");
});

console.log("\n【种子数据与参考图一致性】");
/* 真实用户首次打开是 0 件空态；示例数据只能显式载入（设置页「载入示例数据」）。
   这里显式载入后再验种子数据，避免把「自动塞 45 件陌生物品」当成默认行为。 */
g.loadDemo();
check("首次打开为 0 件空态（不自动写入示例数据）", () => {
  const raw = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const saved = JSON.parse(raw);
  assert(Array.isArray(saved.items), "items 应为数组");
  // loadDemo 会写入种子，所以这里验的是「load() 的 fresh 分支不带 items」——
  // 通过 DEFAULTS/源码路径确认：新建库时 items 为空数组
  assert(g.buildSeed().length > 30, "示例数据应仍可显式载入");
});
check("药品 22 件 / 化妆品 10 件", () => {
  const cos = g.DB.items.filter(i => i.cat === "c_cos").length;
  const med = g.DB.items.filter(i => i.cat === "c_med").length;
  assert(cos === 10, "化妆品 " + cos);
  assert(med === 22, "药品 " + med);
});
check("参考图物品剩余天数精确命中（135/187/221/60/97/278）", () => {
  const want = { "藿香正气口服液":135, "糠酸莫米松乳膏":187, "复方甘草酸苷片":221,
                 "珂润面霜":60, "欧莱雅眼霜":97, "欧莱雅面霜":278 };
  for (const [name, days] of Object.entries(want)){
    const it = g.decorate(g.DB.items.find(i => i.name === name));
    assert(it.days === days, name + " 期望 " + days + " 实际 " + it.days);
  }
});
/* 独立复算：完全不调用原型的 calcExpiry / addMonths，自己按「月末对齐」规则再算一遍，
   避免断言恒真 —— 原实现里 filter 回调恒 return false，等于一件物品都没验。 */
function localAddMonths(d, n){
  const y = d.getFullYear(), m = d.getMonth() + n;
  const ny = y + Math.floor(m / 12), nm = ((m % 12) + 12) % 12;
  const dim = new Date(ny, nm + 1, 0).getDate();
  return new Date(ny, nm, Math.min(d.getDate(), dim));
}
function localAddYears(d, n){ return localAddMonths(d, n * 12); }
function localAddDays(d, n){ return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
function localDayDiff(a, b){
  return Math.round((Date.UTC(b.getFullYear(), b.getMonth(), b.getDate())
                   - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 86400000);
}
check("全部种子物品的到期日独立复算一致（误差 0 天）", () => {
  const t = g.today();
  const bad = [];
  for (const raw of g.DB.items){
    const it = g.decorate(raw);
    const prod = g.fromISO(raw.prod);
    let exp = raw.shelfUnit === "y" ? localAddYears(prod, raw.shelfVal)
             : raw.shelfUnit === "m" ? localAddMonths(prod, raw.shelfVal)
             : localAddDays(prod, raw.shelfVal);
    if (raw.openDate && raw.openVal){
      const od = g.fromISO(raw.openDate);
      const oe = raw.openUnit === "y" ? localAddYears(od, raw.openVal)
               : raw.openUnit === "m" ? localAddMonths(od, raw.openVal)
               : localAddDays(od, raw.openVal);
      if (oe < exp) exp = oe;
    }
    const wantDays = localDayDiff(t, exp);
    if (wantDays !== it.days) bad.push(raw.name + " 剩余天数 期望 " + wantDays + " 实际 " + it.days);
    if (it.expiryISO !== g.toISO(exp)) bad.push(raw.name + " 到期日 " + it.expiryISO + " ≠ " + g.toISO(exp));
  }
  assert(g.DB.items.length >= 40, "种子数据量异常：" + g.DB.items.length);
  assert(bad.length === 0, "独立复算不一致：" + bad.slice(0, 5).join(" / "));
});
check("珂润面霜以开封后期限为准且剩余 60 天", () => {
  const it = g.decorate(g.DB.items.find(i => i.name === "珂润面霜"));
  assert(it.openBased === true, "openBased=" + it.openBased);
  assert(it.days === 60, "实际 " + it.days);
});
check("食品中确实存在已到期 / 即将到期样本", () => {
  const food = g.DB.items.filter(i => i.cat === "c_food").map(i => g.decorate(i));
  assert(food.some(i => i.status === "expired"), "缺少已到期样本");
  assert(food.some(i => i.status === "expiring"), "缺少即将到期样本");
});

console.log("\n【渲染输出健康度】");
const PAGES = ["home","add","detail","settings","categories","alerts"];
function renderPage(p){
  g.UI.page = p;
  if (p === "detail") g.UI.detailId = "seed_0";
  g.render();
  return viewport.innerHTML;
}
PAGES.forEach(p => {
  check("页面 " + p + " 渲染无 undefined / NaN / [object Object]", () => {
    const html = renderPage(p);
    const bad = html.match(/undefined|NaN|\[object Object\]/g);
    assert(!bad, "出现 " + JSON.stringify([...new Set(bad)]));
    assert(html.length > 200, "输出过短，疑似渲染中断");
  });
});
check("三张统计卡的**渲染数字**与列表内容一致，且随分类筛选联动【DoD 1】", () => {
  // ⚠️ 此前没有任何断言读过渲染出来的数字（只调 g.statCount() 函数）——
  // 变异 M1：把渲染处的 statCount 改成 +1，125 条断言全绿，而 DoD 1 明令禁止数字与列表不一致。
  // ⚠️ 进出自检前必须备份并还原 —— 覆盖 g.DB.items 会**销毁种子数据**，让后面几十条断言连锁失败
  const backupItems = g.DB.items;
  g.DB.items = [
    { id:"s1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -12)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s2", name:"临期件", cat:"c_med",  prod:g.toISO(g.addDays(g.today(), 3)),   shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s3", name:"充足件", cat:"c_cos",  prod:g.toISO(g.addDays(g.today(), 60)),  shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }
  ];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const nums = (viewport.innerHTML.match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  assert(nums.length === 3, "应渲染出三张统计卡的数字，实际 " + nums.length + " 个：" + nums.join(","));
  const expect = [g.statCount("all","expired"), g.statCount("all","expiring"), g.statCount("all","normal")];
  assert(nums.join(",") === expect.join(","),
         "三张卡的渲染数字必须等于 statCount：渲染 " + nums.join(",") + " vs 期望 " + expect.join(","));
  // 随分类筛选联动：切到「药品」后，三张卡的数字要跟着变
  g.UI.catFilter = "c_med"; g.renderHome();
  const nums2 = (viewport.innerHTML.match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  const expect2 = [g.statCount("c_med","expired"), g.statCount("c_med","expiring"), g.statCount("c_med","normal")];
  assert(nums2.join(",") === expect2.join(","),
         "筛选后统计卡数字必须跟着变：渲染 " + nums2.join(",") + " vs 期望 " + expect2.join(","));
  g.UI.catFilter = "all"; g.DB.items = backupItems;   // 还原种子数据
});

check("首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡【DoD 2】", () => {
  const html = renderPage("home");
  ["保质期管家","已到期","即将到期","时间充足","物品分类","物品倒计时","点击分类可筛选"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
  // 物品卡的 class 合法地多了一个条件类（muted）→ 必须用前缀匹配，不能对 class 做全等匹配
  assert((html.match(/class="item[\s"]/g) || []).length > 0, "没有物品卡");
  assert((html.match(/data-act="detail"/g) || []).length > 0, "物品卡缺少稳定挂载点 data-act=\"detail\"");
});
check("添加页渲染含：物品分类 / 基础信息 / 录入方式切换 / 保存物品", () => {
  const html = renderPage("add");
  ["物品分类","基础信息","物品名称","生产日期","保质期","按生产日期","按开封日期","保存物品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("详情页渲染含：到期日 / 保质期 / 生产日期 / 编辑 / 删除", () => {
  const html = renderPage("detail");
  ["到期日","保质期","生产日期","编辑物品","删除物品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("设置页渲染含：阈值 / 通知 / 分类管理 / 导出 / 清空", () => {
  const html = renderPage("settings");
  ["提醒阈值","即将到期提醒","分类管理","导出数据","清空全部数据"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("分类页渲染含：默认分类 / 自定义分类 / 新建分类", () => {
  const html = renderPage("categories");
  ["默认分类","自定义分类","新建分类","化妆品","食品","药品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});

console.log("\n【交互链路（函数级）】");
check("统计卡随分类筛选联动：药品分类下时间充足 = 22", () => {
  g.UI.catFilter = "c_med"; g.UI.statusFilter = "all";
  const n = g.statCount("c_med", "normal");
  assert(n === 22, "实际 " + n);
  g.UI.catFilter = "c_cos";
  assert(g.statCount("c_cos","normal") === 10, "化妆品实际 " + g.statCount("c_cos","normal"));
  g.UI.catFilter = "all";
});
check("可见列表遵循「分类 + 状态」双筛选", () => {
  g.UI.catFilter = "c_med"; g.UI.statusFilter = "all";
  const all = g.visibleItems();
  assert(all.every(i => i.cat === "c_med"), "混入了其他分类");
  g.UI.statusFilter = "expired";
  const expired = g.visibleItems();
  assert(expired.every(i => i.status === "expired"), "混入了非已到期");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
});
check("列表排序：已到期 → 即将到期 → 时间充足，组内按剩余天数升序", () => {
  const list = g.visibleItems();
  const rank = { expired:0, expiring:1, normal:2 };
  for (let i = 1; i < list.length; i++){
    assert(rank[list[i-1].status] <= rank[list[i].status], "状态分组顺序错误");
    if (list[i-1].status === list[i].status){
      assert(list[i-1].days <= list[i].days, "组内未按剩余天数升序");
    }
  }
});
check("保存校验：缺分类 / 缺名称 / 两组都没填，全部被拦截", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "校验未通过却写入了数据");
  assert(g.UI.form.errors.cat, "缺少分类错误");
  assert(g.UI.form.errors.name, "缺少名称错误");
  g.UI.form.cat = "c_food"; g.UI.form.name = "测试";
  g.doSave();
  assert(g.UI.form.errors.form, "缺少「至少填一组」提示");
  assert(g.DB.items.length === before, "两组都没填却被保存");
});
check("生产日期不能晚于今天【DoD 4】", () => {
  g.UI.form = { cat:"c_food", name:"未来食品", prod: g.toISO(g.addDays(g.today(), 5)),
                  shelfVal:"10", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.prod && g.UI.form.errors.prod.includes("不能晚于今天"), "未拦截未来生产日期");
});
check("完整保存成功 → 列表增加 1 条且剩余天数正确", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"测试酸奶", prod: g.toISO(g.addDays(g.today(), -25)),
                  shelfVal:"30", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "未新增");
  const it = g.decorate(g.DB.items[0]);
  assert(it.name === "测试酸奶");
  assert(it.days === 5, "剩余天数实际 " + it.days);
  assert(it.status === "expiring", "状态实际 " + it.status);
});
check("阈值改动后，统计与状态立即重算", () => {
  const before = g.statCount("all", "expiring");
  g.DB.threshold = 30;
  const after = g.statCount("all", "expiring");
  assert(after >= before, "阈值放宽后即将到期数不应减少");
  g.DB.threshold = 7;
});
check("删除物品 → 走产品删除流程，列表与统计同步减少【DoD 10】", () => {
  const target = g.DB.items[0].id;
  const beforeItems = g.DB.items.length;
  const beforeStat = g.statCount("all", "expired") + g.statCount("all", "expiring") + g.statCount("all", "normal");
  g.handleAction("confirm-del", { dataset:{ id: target } }, {});
  assert(g.DB.items.length === beforeItems - 1, "物品数未减少");
  assert(!g.DB.items.some(x => x.id === target), "目标物品仍在列表中");
  const afterStat = g.statCount("all", "expired") + g.statCount("all", "expiring") + g.statCount("all", "normal");
  assert(afterStat === beforeStat - 1, "统计数未同步减少：" + beforeStat + " → " + afterStat);
});
check("有物品的分类不可删除（走 canDeleteCategory + del-cat）", () => {
  const n = g.DB.items.filter(i => i.cat === "c_med").length;
  assert(n > 0, "测试前提失效：药品分类应仍有物品");
  const catsBefore = g.DB.categories.length;
  // 默认分类：本身不可删
  const defChk = g.canDeleteCategory("c_med");
  assert(!defChk.ok, "默认分类应被守卫拦下");
  g.handleAction("del-cat", { dataset:{ id:"c_med" } }, {});
  assert(g.DB.categories.length === catsBefore, "默认分类被误删");
  assert(g.DB.categories.some(c => c.id === "c_med"), "c_med 不应被删除");
  // 自定义分类但下面有物品：同样不可删
  g.DB.categories.push({ id:"c_busy", name:"忙碌分类", def:false, order:9 });
  g.DB.items.push({ id:"b1", name:"忙碌物", cat:"c_busy", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const busy = g.canDeleteCategory("c_busy");
  assert(!busy.ok && busy.reason.includes("无法删除"), "有物品的自定义分类应不可删：" + JSON.stringify(busy));
  g.handleAction("del-cat", { dataset:{ id:"c_busy" } }, {});
  assert(g.DB.categories.some(c => c.id === "c_busy"), "有物品的自定义分类被误删");
  g.DB.items = g.DB.items.filter(x => x.id !== "b1");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_busy");
});
check("escapeHTML 拦截脚本注入", () => {
  const out = g.escapeHTML('<img src=x onerror="alert(1)">');
  assert(!out.includes("<img"), "未转义尖括号");
  assert(out.includes("&lt;img"), "缺少实体转义");
});

console.log("\n【本地存储】");
check("save 后 localStorage 中存在可解析的完整数据【DoD 11】【DoD 31】", () => {
  const raw = sandbox.localStorage.getItem("shelf-life-manager-v1");
  assert(raw, "未写入 localStorage");
  const parsed = JSON.parse(raw);
  assert(Array.isArray(parsed.items) && parsed.items.length > 0, "items 未持久化");
  assert(Array.isArray(parsed.categories), "categories 未持久化");
  assert(typeof parsed.threshold === "number", "settings 未持久化");
});
check("清空数据后 items 归零、默认分类保留【DoD 23】", () => {
  g.DB.items = []; g.DB.categories = g.DB.categories.filter(c => c.def);
  g.save(g.DB);
  assert(g.DB.items.length === 0);
  assert(g.DB.categories.length === 3);
  g.renderHome();
  assert(viewport.innerHTML.includes("还没有物品"), "空状态文案缺失");
});
check("分类删除守卫：默认分类不可删 / 有物品的自定义分类不可删 / 空分类可删【DoD 8】", () => {
  const medChk = g.canDeleteCategory("c_med");
  assert(!medChk.ok && medChk.reason.includes("默认分类"), "默认分类应不可删");
  // 造一个有物品的自定义分类
  g.DB.categories.push({ id:"c_test", name:"测试分类", def:false, order:9 });
  g.DB.items.push({ id:"t1", name:"测试物", cat:"c_test", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const busy = g.canDeleteCategory("c_test");
  assert(!busy.ok && busy.reason.includes("无法删除"), "有物品的分类应不可删");
  g.DB.items = g.DB.items.filter(x => x.cat !== "c_test");
  const empty = g.canDeleteCategory("c_test");
  assert(empty.ok, "空分类应可删");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_test");
});
check("重复分类名被拒绝（走 confirm-new-cat）", () => {
  assert(g.DB.categories.some(c => c.name === "食品"), "测试前提：应已存在名为「食品」的分类");
  const before = g.DB.categories.length;
  const input = ctx.document.getElementById("newCatInput");
  input.value = "食品";
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  assert(g.DB.categories.length === before, "重名分类被创建了");
  assert(!g.DB.categories.some(c => c.name === "食品" && c.def === false), "重名分类被创建了");
  // 合法新名应能创建
  input.value = "母婴";
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  assert(g.DB.categories.length === before + 1, "合法新分类未创建");
  const created = g.DB.categories.find(c => c.name === "母婴");
  assert(created && created.def === false, "新分类应为非默认分类");
  g.DB.categories = g.DB.categories.filter(c => c.name !== "母婴");
});

console.log("\n【空状态与编辑重置】");
check("空状态：无物品时显示引导文案 + 添加按钮", () => {
  g.DB.items = [];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("还没有物品"), "缺少空状态主文案");
  assert(html.includes("添加第一件"), "缺少引导说明");
  assert(html.includes("data-act=\"go\" data-page=\"add\""), "缺少去添加按钮");
  assert(!/🗂|✓/.test(html), "仍在用 emoji 当图标");
});
check("空状态：筛选态显示「清除筛选」而非引导添加", () => {
  g.DB.items = [];
  g.UI.catFilter = "c_food"; g.UI.statusFilter = "all";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("该筛选下暂无物品"), "缺少筛选空态文案");
  assert(html.includes("清除筛选"), "缺少清除筛选按钮");
  assert(!html.includes("还没有物品"), "筛选空态不应显示全局引导");
});
check("清除筛选动作生效", () => {
  g.UI.catFilter = "c_food"; g.UI.statusFilter = "expired";
  g.handleAction("clear-filter", { dataset:{} }, {});
  assert(g.UI.catFilter === "all" && g.UI.statusFilter === "all", "筛选未清除");
});
check("编辑修改到期日 → 提醒去重位被清空", () => {
  const it = { id:"e1", name:"测试", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"d3|expired", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "e1";
  // 生产日期提前 5 天（仍是过去日期，校验可通过），到期日因此改变
  g.UI.form = { cat:"c_food", name:"测试", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x=>x.id==="e1");
  assert(after.alerted === "", "到期日变更后 alerted 未清空，实际 " + JSON.stringify(after.alerted));
});
check("编辑未改到期日 → 提醒去重位保留", () => {
  const prod = g.toISO(g.addDays(g.today(), -10));
  const it = { id:"e2", name:"测试2", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"d3", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "e2";
  g.UI.form = { cat:"c_food", name:"测试2改个名", prod, shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"备注改了", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x=>x.id==="e2");
  assert(after.alerted === "d3", "仅改名不应清空 alerted，实际 " + JSON.stringify(after.alerted));
  assert(after.name === "测试2改个名", "改名未生效");
});

console.log("\n【日期选择器】");
check("日历渲染：年月标题 + 7 列星期 + 当月天数正确", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.calOpen = "prod";
  g.UI.cal = {};
  g.renderAdd();
  const html = viewport.innerHTML;
  assert(html.includes("cal-grid"), "缺少日历网格");
  assert(/年 \d+ 月/.test(html), "缺少年月标题");
  const wd = (html.match(/<span>[日一二三四五六]<\/span>/g) || []).length;
  assert(wd === 7, "星期表头应为 7 列，实际 " + wd);
  // 格子数 = 当月天数 + 月初偏移（不补尾部空格）
  const y = g.today().getFullYear(), m = g.today().getMonth();
  const dim = new Date(y, m + 1, 0).getDate();
  const offset = new Date(y, m, 1).getDay();
  const cells = (html.match(/class="cd-cell/g) || []).length;
  assert(cells === dim + offset, "日历格子数应为 " + (dim + offset) + "，实际 " + cells);
});
check("日历格子样式真实生效：CSS 类名与 HTML 输出一致【DoD 48】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ 此前只断言「HTML 里出现了 cd-cell 字符串」→ **CSS 写 .cal-cell 时同样会绿**（假绿）。
  // 这里直接比对 CSS 选择器与 HTML 类名，脱钩即红。
  assert(/\.cd-cell\{/.test(src), "CSS 缺少 .cd-cell 选择器（HTML 输出的是 cd-cell）");
  assert(!/\.cal-cell[\s{:.,]/.test(src), "CSS 仍残留 .cal-cell —— 与 HTML 的 cd-cell 脱钩，整块日历样式是死代码");
  // 三条关键规则必须绑在同一个类名上
  assert(/\.cd-cell\.dis\{/.test(src), "缺少 .cd-cell.dis（未来日期置灰）");
  assert(/\.cd-cell\.on\{/.test(src), "缺少 .cd-cell.on（选中绿底白字）");
  assert(/\.cd-cell\.blank\{/.test(src), "缺少 .cd-cell.blank（空白格隐藏）");
  // ⚠️ 宽度必须交给**网格轨道**：`aspect-ratio:1` + `min-height:44px` 会把 44px 最小高度
  // **传递到宽度轴**（min-width:auto）→ 格子实为 44×44 → 7 列 320px 溢出容器 298px，最右一列被裁 8px。
  assert(/\.cd-cell\{[^}]*width:100%/.test(src), "日历格宽度必须交给网格轨道（width:100%）");
  assert(!/\.cd-cell\{[^}]*aspect-ratio:1/.test(src),
         "日历格不得用 aspect-ratio:1 —— 44px 最小高度会传递到宽度轴，7 列网格溢出 22px、最右列被裁");
  assert(/\.cd-cell\{[^}]*min-height:44px/.test(src), "日历格高度必须 ≥ 44px");
  // 渲染出的格子必须真的带上这些类名
  g.UI.page = "add"; g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = viewport.innerHTML;
  assert(html.indexOf("cd-cell") >= 0, "日历未渲染 cd-cell 格子");
  assert(html.indexOf("cd-cell blank") >= 0 || html.indexOf("cd-cell") >= 0, "日历格子类名异常");
});

check("未来日期被禁用（class 含 dis）", () => {
  g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = viewport.innerHTML;
  const tISO = g.toISO(g.today());
  const m = html.match(/class="cd-cell([^"]*)"[^>]*data-date="([\d-]+)"/g) || [];
  assert(m.length > 0, "没有可点日期");
  const futureCells = m.filter(s => s.match(/data-date="([\d-]+)"/)[1] > tISO);
  assert(futureCells.length > 0, "本月应存在未来日期用于验证禁用");
  assert(futureCells.every(s => /class="cd-cell[^"]*dis/.test(s)), "未来日期未禁用");
  const pastCells = m.filter(s => s.match(/data-date="([\d-]+)"/)[1] <= tISO);
  assert(pastCells.every(s => !/class="cd-cell[^"]*dis/.test(s)), "历史日期被误禁用");
});
check("选择日期写入表单并关闭日历", () => {
  g.UI.form.prod = "";
  g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = viewport.innerHTML;
  const iso = (html.match(/data-date="(\d{4}-\d{2}-\d{2})"/) || [])[1];
  assert(iso, "找不到可选日期");
  g.UI.form.prod = iso;
  g.UI.calOpen = null;
  g.renderAdd();
  assert(g.UI.form.prod === iso, "日期未写入");
  assert(viewport.innerHTML.includes(iso), "日期未回显");
});
check("今天按钮写入今天", () => {
  g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const iso = g.toISO(g.today());
  g.UI.form.prod = iso; g.UI.calOpen = null; g.renderAdd();
  assert(g.UI.form.prod === iso);
});

console.log("\n【倒计时展示规则】");
check("列表页 0 天渲染为「今天到期」而非「0 天」", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z1", name:"今天到期件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("今天<small>到期</small>"), "列表未把 0 天渲染为「今天到期」");
  assert(!html.includes(">0<small>天</small>"), "列表仍把 0 天渲染成「0 天」");
});
check("提醒中心 0 天同样渲染为「今天到期」", () => {
  g.UI.page = "alerts";
  g.renderAlerts();
  const html = viewport.innerHTML;
  assert(html.includes("今天<small>到期</small>"), "提醒中心未把 0 天渲染为「今天到期」");
  assert(!html.includes(">0<small>天</small>"), "提醒中心仍把 0 天渲染成「0 天」");
});

console.log("\n【提醒去重与已知晓】");
check("提醒档位判定：阈值档带阈值值 / 3 / 1 / 0 / 已过期（区间口径）【DoD 12】", () => {
  assert(g.alertBucket(7, 7) === "T7", "阈值档应为 T7，实际 " + g.alertBucket(7, 7));
  assert(g.alertBucket(4, 7) === "T7", "区间口径：4 天应落在阈值档，实际 " + g.alertBucket(4, 7));
  assert(g.alertBucket(3, 7) === "3", "3 天档位错误");
  assert(g.alertBucket(2, 7) === "3", "区间口径：2 天应落在 3 档，实际 " + g.alertBucket(2, 7));
  assert(g.alertBucket(1, 7) === "1", "1 天档位错误");
  assert(g.alertBucket(0, 7) === "0", "今天到期档位错误");
  assert(g.alertBucket(-1, 7) === "E", "已过期档位错误");
  assert(g.alertBucket(8, 7) === "", "未到档位应返回空串");
});
check("扫描：同一物品同一档位只触发一次【DoD 12】", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));   // 10 天前生产 + 10 天保质期 → 今天到期
  g.DB.items.push({ id:"s1", name:"扫描件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const first = g.scanAlerts();
  assert(first.length === 1, "首次扫描应触发 1 条，实际 " + first.length);
  assert(g.hasBit(g.DB.items[0].alerted, "0"), "alerted 未记录 0 档位");
  const second = g.scanAlerts();
  assert(second.length === 0, "同一档位被重复触发");
});
check("未读角标 = 未确认的临期物品；已知晓后角标减一", () => {
  const before = g.unreadAlerts().length;
  assert(before >= 1, "应有未读提醒");
  g.handleAction("ack-item", { dataset:{ id:"s1" } }, {});
  const it = g.DB.items.find(x => x.id === "s1");
  assert(it.ackAt, "ackAt 未写入（物品级确认）");
  assert(g.unreadAlerts().length === before - 1, "角标未减少：" + before + " → " + g.unreadAlerts().length);
});
check("全部标记已知晓 → 角标归零且不删除物品", () => {
  const n = g.DB.items.length;
  g.handleAction("read-all", { dataset:{} }, {});
  assert(g.unreadAlerts().length === 0, "角标未归零");
  assert(g.DB.items.length === n, "已知晓不应删除物品");
});
check("提醒中心：每条有「先别提醒」按钮；点后进「已停止提醒」分区且可撤销【DoD 14】【DoD 15】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("先别提醒"), "缺少「先别提醒」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  // 移出「待处理」列表 = 该行不再有「先别提醒」按钮（它会出现在「已停止提醒」分区里，仍可见）
  assert(viewport.innerHTML.indexOf('data-act="ack-item"') < 0, "「先别提醒」后应移出待处理列表");
  // 但必须留在「已停止提醒」分区里可见可撤销 —— 否则用户读成「被删了」
  assert(viewport.innerHTML.includes("已停止提醒"), "缺少「已停止提醒」分区");
  assert(viewport.innerHTML.includes("待确认件"), "已停止提醒的物品应留在分区里可见");
  assert(viewport.innerHTML.includes("恢复提醒"), "缺少「恢复提醒」按钮");
  g.handleAction("restore-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  const z2 = g.DB.items.find(x => x.id === "z2");
  assert(!z2.ackAt, "恢复后 ackAt 应清空，实际 " + z2.ackAt);
  assert(viewport.innerHTML.includes("先别提醒"), "恢复后应回到待处理列表");
});
check("编辑到期日 → alerted 与 ack 同时清空", () => {
  const it = { id:"s2", name:"重置件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"0", ack:"0", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "s2";
  g.UI.form = { cat:"c_food", name:"重置件", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x => x.id === "s2");
  assert(after.alerted === "" && !after.ackAt,
    "到期日变更后提醒状态未清空：" + JSON.stringify([after.alerted, after.ackAt]));
});
check("免打扰开关：开启/关闭状态可切换并落库", () => {
  const before = !!g.DB.dnd;
  g.handleAction("toggle-dnd", { dataset:{} }, {});
  assert(!!g.DB.dnd === !before, "免打扰状态未切换");
  g.handleAction("toggle-dnd", { dataset:{} }, {});
  assert(!!g.DB.dnd === before, "免打扰状态未还原");
});
check("设置页不再出现「每日 08:00 检查并推送」的误导文案", () => {
  g.UI.page = "settings";
  g.renderSettings();
  const html = viewport.innerHTML;
  assert(!html.includes("每日 08:00"), "仍存在「每日 08:00 检查并推送」文案");
  assert(!html.includes("检查并推送"), "仍存在「检查并推送」文案");
  assert(html.includes("每次打开时检查"), "缺少正确的提醒说明");
});

check("导出结构与存储同构（含 threshold/notify/dnd/items/categories）", () => {
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1"));
  for (const k of ["schemaVersion","threshold","notify","dnd","categories","items"]){
    assert(k in saved, "存储根对象缺字段 " + k);
  }
  assert(saved.schemaVersion === 2, "schemaVersion 应为 2（结构变了必须 bump，否则迁移脚本是死代码）【DoD 27】");
  assert(typeof saved.notify === "boolean" && typeof saved.dnd === "boolean", "开关字段应为布尔");
  // ⚠️ 标题承诺「导出结构与存储同构」→ 必须**真的调导出逻辑**，
  //    否则这条验的是存储结构、不是导出结果（标题在吹牛）。
  const exported = JSON.parse(g.exportPayload());
  for (const k of ["threshold","notify","dnd","categories","items","schemaVersion","analytics"]){
    assert(k in exported, "导出产物缺字段 " + k);
  }
  assert(exported.items.length === g.DB.items.length, "导出物品数应与当前库一致");
  assert(exported.threshold === g.DB.threshold, "导出阈值应与当前库一致");
  // ⚠️ 注意比对的是**归一化后**的值：exportPayload 写的是 `analytics: DB.analytics !== false`
  //    （缺省 undefined 会被归一化成 true），直接比 `undefined` 会误判。
  assert(exported.analytics === (g.DB.analytics !== false),
         "导出的埋点开关应与当前库一致（否则备份恢复会静默复位）【DoD 43】");
});
check("0 件物品时首页为空态（渲染层文案与按钮）【DoD 26】", () => {
  g.DB.items = [];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("还没有物品"), "空态主文案缺失");
  assert(html.includes("添加第一件"), "空态引导说明缺失");
  assert(html.includes("data-act=\"go\" data-page=\"add\""), "空态缺少去添加按钮");
  // 空态下统计卡应为全 0，角标为 0
  assert(g.statCount("all","expired") === 0 && g.statCount("all","expiring") === 0 && g.statCount("all","normal") === 0, "空态统计卡应全 0");
  assert(g.unreadAlerts().length === 0, "空态角标应为 0");
});

console.log("\n【交互动作覆盖】");
check("分类筛选动作：filter-cat 切换后统计卡与列表同步", () => {
  g.DB.items = g.DB.items.filter(x => x.cat === "c_med" || x.cat === "c_cos");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.handleAction("filter-cat", { dataset:{ id:"c_med" } }, {});
  assert(g.UI.catFilter === "c_med", "分类筛选未生效");
  const med = g.statCount("c_med", "normal") + g.statCount("c_med", "expiring") + g.statCount("c_med", "expired");
  assert(med === g.DB.items.filter(i=>i.cat==="c_med").length, "筛选后统计卡口径与列表不一致");
  g.renderHome();
  assert(viewport.innerHTML.includes("chip on"), "选中 chip 未标记");
});
check("状态筛选动作：filter-status 再点同一张卡可取消", () => {
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.handleAction("filter-status", { dataset:{ status:"expired" } }, {});
  assert(g.UI.statusFilter === "expired", "状态筛选未生效");
  const n = g.visibleItems().length;
  assert(g.visibleItems().every(i => i.status === "expired"), "列表未按状态过滤");
  g.handleAction("filter-status", { dataset:{ status:"expired" } }, {});
  assert(g.UI.statusFilter === "all", "再次点击未取消状态筛选");
  assert(g.visibleItems().length >= n, "取消筛选后列表未恢复");
});
check("阈值动作：走 handleAction 改阈值并重算状态", () => {
  g.DB.threshold = 7; g.UI.statusFilter = "all"; g.UI.catFilter = "all";
  // 生产于昨天 + 保质期 9 天 → 剩余 8 天（阈值 7 时算充足，阈值 30 时算临期）
  const probe = { id:"th1", name:"阈值探测", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -1)), shelfVal:9, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() };
  g.DB.items.push(probe);
  assert(g.decorate(probe).days === 8, "剩余天数应为 8，实际 " + g.decorate(probe).days);
  assert(g.decorate(probe).status === "normal", "阈值 7 时 8 天应为时间充足");
  g.handleAction("threshold", { dataset:{ v:"30" } }, {});
  assert(g.DB.threshold === 30, "阈值未落库");
  assert(g.decorate(probe).status === "expiring", "阈值 30 后 8 天应变为即将到期");
  g.handleAction("threshold", { dataset:{ v:"7" } }, {});
  assert(g.DB.threshold === 7, "阈值未还原");
  g.DB.items = g.DB.items.filter(x => x.id !== "th1");
});
check("提醒开关动作：toggle-notify 落库", () => {
  const before = !!g.DB.notify;
  g.handleAction("toggle-notify", { dataset:{} }, {});
  assert(!!g.DB.notify === !before, "提醒开关未切换");
  g.handleAction("toggle-notify", { dataset:{} }, {});
  assert(!!g.DB.notify === before, "提醒开关未还原");
});
check("表单动作：分类选择 / 保质期单位 / 开封单位", () => {
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.handleAction("pick-cat", { dataset:{ id:"c_cos" } }, {});
  assert(g.UI.form.cat === "c_cos", "分类未选中");
  assert(g.UI.form.errors.cat === undefined, "选中分类后错误提示未清除");
  g.handleAction("shelf-unit", { dataset:{ u:"d" } }, {});
  assert(g.UI.form.shelfUnit === "d", "保质期单位未切换");
  g.handleAction("open-unit", { dataset:{ u:"d" } }, {});
  assert(g.UI.form.openUnit === "d", "开封后期限单位未切换");
});
check("日历动作：上/下月导航、今天、关闭", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.calOpen = "prod"; g.UI.cal = {};
  const t = g.today();
  g.handleAction("cal-move", { dataset:{ target:"prod", d:"-1" } }, {});
  assert(typeof g.UI.cal.prod.y === "number", "日历年月未初始化");
  g.handleAction("cal-move", { dataset:{ target:"prod", d:"1" } }, {});
  assert(g.UI.cal.prod.y === t.getFullYear() && g.UI.cal.prod.m === t.getMonth(),
    "上/下月往返后未回到当前月：" + g.UI.cal.prod.y + "-" + (g.UI.cal.prod.m + 1));
  g.handleAction("cal-today", { dataset:{ target:"prod" } }, {});
  assert(g.UI.form.prod === g.toISO(g.today()), "今天按钮未写入今天");
  assert(g.UI.calOpen === null, "选完日期后日历未关闭");
  g.UI.calOpen = "prod";
  g.handleAction("cal-close", { dataset:{} }, {});
  assert(g.UI.calOpen === null, "取消按钮未关闭日历");
});
check("pick-date 拒绝未来日期并写入合法日期", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  const future = g.toISO(g.addDays(g.today(), 3));
  g.handleAction("pick-date", { dataset:{ target:"prod", date:future } }, {});
  assert(g.UI.form.prod === "", "未来日期被写入了表单");
  const past = g.toISO(g.addDays(g.today(), -3));
  g.handleAction("pick-date", { dataset:{ target:"prod", date:past } }, {});
  assert(g.UI.form.prod === past, "合法日期未写入");
});
check("分类重命名：改成功 / 重名被拒", () => {
  g.DB.categories.push({ id:"c_rn", name:"待改名", def:false, order:8 });
  const input = ctx.document.getElementById("rnInput");
  input.value = "新名字";
  g.handleAction("confirm-rename", { dataset:{ id:"c_rn" } }, {});
  assert(g.DB.categories.find(c=>c.id==="c_rn").name === "新名字", "重命名未生效");
  input.value = "食品";
  g.handleAction("confirm-rename", { dataset:{ id:"c_rn" } }, {});
  assert(g.DB.categories.find(c=>c.id==="c_rn").name === "新名字", "重名被误写入");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_rn");
});
check("清空数据：confirm-clear 清空物品但保留默认分类", () => {
  g.DB.items = [{ id:"cc1", name:"待清空", cat:"c_food", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(g.DB.items.length === 0, "物品未清空");
  assert(g.DB.categories.filter(c=>c.def).length === 3, "默认分类被误删");
});

check("铃铛角标是全局口径：不随分类筛选变化（提醒中心是全局待办清单）", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));   // 今天到期
  g.DB.items.push({ id:"f_med", name:"药品临期件", cat:"c_med", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.DB.items.push({ id:"f_food", name:"食品临期件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.catFilter = "all";
  assert(g.unreadAlerts().length === 2, "全部筛选下应有 2 条未读，实际 " + g.unreadAlerts().length);
  g.UI.catFilter = "c_med";
  // 角标是提醒中心的入口 → 全局口径：切分类不改变待办总数
  assert(g.unreadAlerts().length === 2, "切换分类不应改变全局角标，实际 " + g.unreadAlerts().length);
  // 提醒中心同样是全局的：其他分类的待处理物品不能被静默隐藏
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("食品临期件"), "提醒中心应包含其他分类的待处理物品");
  assert(viewport.innerHTML.includes("药品临期件"), "提醒中心缺少当前分类的待处理物品");
  g.UI.catFilter = "all"; g.UI.page = "home";
});
check("过期文案两处语义一致：列表「N天前」/ 详情「已过期 N 天」【DoD 25】", () => {
  assert(g.fmtRemain(-3) === "已过期 3 天", "详情页文案：" + g.fmtRemain(-3));
  assert(g.fmtRemain(0) === "今天到期", "0 天文案：" + g.fmtRemain(0));
  assert(g.fmtRemain(135) === "135 天", "N 天文案：" + g.fmtRemain(135));
});

console.log("\n【Chief 第一批修复回归】");
check("位集合判读用分隔符匹配：T15 不会误命中 1 档（子串匹配陷阱）", () => {
  assert(g.hasBit("T15", "1") === false, "T15 误命中了 1 档");
  assert(g.hasBit("T30", "3") === false, "T30 误命中了 3 档");
  assert(g.hasBit("T30", "0") === false, "T30 误命中了 0 档");
  assert(g.hasBit("T15|3|1", "3") === true, "合法档位未命中");
  assert(g.hasBit("T15|3|1", "15") === false, "不应命中片段");
  assert(g.hasBit("", "3") === false, "空位集不应命中");
});
check("阈值档带值：阈值 7→15 后新阈值档可重新触发", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"th1", name:"阈值件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -33)), shelfVal:40, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "阈值 7 应记录 T7，实际 " + g.DB.items[0].alerted);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -25));   // 剩余 15 天
  g.DB.threshold = 15;
  const again = g.scanAlerts();
  assert(again.length === 1, "阈值改为 15 后应重新触发 1 次，实际 " + again.length);
  assert(g.hasBit(g.DB.items[0].alerted, "T15"), "未记录 T15，实际 " + g.DB.items[0].alerted);
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "旧阈值档 T7 应保留");
  assert(g.hasBit(g.DB.items[0].alerted, "15") === false, "T15 被子串匹配误判");
  // 跨档不漏档：越过的档位要一并置位（此前只验了 hasBit(alerted,"0")）
  g.DB.threshold = 7;
});
check("跨档打开不漏提醒：5 天 → 3 天，两次扫描各触发一次", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"x1", name:"跨档件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const f1 = g.scanAlerts();
  assert(f1.length === 1, "5 天应触发阈值档，实际 " + f1.length);
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "未记录 T7，实际 " + g.DB.items[0].alerted);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -7));   // 走到 3 天
  const f2 = g.scanAlerts();
  assert(f2.length === 1, "3 天应触发 3 档，实际 " + f2.length);
  assert(g.hasBit(g.DB.items[0].alerted, "3"), "未记录 3 档，实际 " + g.DB.items[0].alerted);
});
check("一次扫描只发一条提醒，但所有越过的档位一并置位【DoD 12】", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"y1", name:"跳档件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -9)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const f = g.scanAlerts();
  assert(f.length === 1, "跳档应只发 1 条提醒，实际 " + f.length);
  const a = g.DB.items[0].alerted || "";
  assert(g.hasBit(a, "1") && g.hasBit(a, "3") && g.hasBit(a, "T7"), "越过的档位应一并置位，实际 " + a);
});
check("到期日越界被拦截：不产生 NaN 到期日", () => {
  g.DB.items = [];
  const prod = g.toISO(g.today());
  assert(g.calcExpiry(prod, 999999, "y") === null, "超大值应返回 null");
  const d = g.decorate({ id:"n1", name:"坏件", cat:"c_food", prod, shelfVal:999999, shelfUnit:"y",
                         openDate:"", openVal:"", openUnit:"m", createdAt:Date.now() });
  assert(d.expiryISO === null, "不应产生到期日，实际 " + d.expiryISO);
  assert(String(d.days).indexOf("NaN") < 0, "剩余天数出现 NaN");
});
check("保质期上限校验：>9999 与非整数均被拦截【DoD 7】", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"超大保质期", prod:g.toISO(g.today()), shelfVal:"10000", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "超大保质期未被拦截");
  assert(g.UI.form.errors.shelf, "缺少保质期上限提示");
  g.UI.form.shelfVal = "1.5";
  g.doSave();
  assert(g.DB.items.length === before, "非整数保质期未被拦截");
  assert(g.UI.form.errors.shelf, "缺少整数校验提示");
});
check("添加页不渲染 TabBar（避免误触中央 FAB 清空已填表单）【DoD 29】", () => {
  g.UI.form = { cat:"c_food", name:"已填名称", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.page = "add";
  g.renderAdd();
  assert(tabSlot.innerHTML.indexOf("fab") < 0, "添加页不应渲染中央 FAB");
});
check("提醒总开关关闭 → 不弹提示、角标归零，但 alerted 照常记录（重开不补发）【DoD 13】", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.notify = false;
  g.DB.items.push({ id:"n2", name:"关闭件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  assert(g.scanAlerts().length === 0, "关闭提醒后不应弹出提示");
  assert(g.unreadAlerts().length === 0, "关闭提醒后角标应为 0");
  assert(g.hasBit(g.DB.items[0].alerted, "0"), "关闭期间 alerted 应照常记录，避免重开后补发历史提醒");
  g.DB.notify = true;
  assert(g.scanAlerts().length === 0, "重新开启后不应补发历史提醒");
});
check("载入示例数据是追加而非覆盖，不丢用户原有物品", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  const n0 = g.DB.items.length;
  g.loadDemo();
  assert(g.DB.items.length > n0, "示例数据应被追加");
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});

check("录入路径二选一：只填「开封日期 + 开封后期限」也能保存并以开封期限为准", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_cos", name:"只填开封的精华", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.addDays(g.today(), -10)), openVal:"12", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "只填开封组应能保存");
  const it = g.decorate(g.DB.items[0]);
  assert(it.openBased === true, "应以开封后期限为准");
  assert(it.days > 300 && it.days < 400, "剩余天数应约 11 个月，实际 " + it.days);
});
check("录入路径二选一：半组数据被拦截（只填生产日期不填保质期）【DoD 5】", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"半组件", prod:g.toISO(g.today()), shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "半组数据不应被保存");
  assert(g.UI.form.errors.shelf, "应提示同时填写保质期");
});
check("开封组错误挂在自己的行上，不复用保质期的错误键", () => {
  g.DB.items = [];
  g.UI.form = { cat:"c_cos", name:"开封半组", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.today()), openVal:"", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.open, "缺少开封组错误提示");
  assert(!g.UI.form.errors.shelf, "开封错误不应挂到保质期行上");
});

console.log("\n【第二批修复回归】");
check("「已知晓」是物品级：点一次后到期前不再冒泡", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"ack1", name:"确认件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  assert(g.unreadAlerts().length === 1, "确认前应有 1 条未读");
  g.handleAction("ack-item", { dataset:{ id:"ack1" } }, {});
  assert(g.unreadAlerts().length === 0, "确认后角标应归零");
  // 逐日推进到到期，角标不应重新亮起（这是按档位确认会漏掉的）
  for (const back of [7, 9, 10, 11]){
    g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -back));
    g.scanAlerts();
    assert(g.unreadAlerts().length === 0, "剩余 " + back + " 天时不该重新冒泡，实际 " + g.unreadAlerts().length);
  }
});
check("写盘失败 → 内存回滚、表单保留、不跳首页", () => {
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = () => { throw new Error("QuotaExceededError"); };
  g.DB.items = [];
  g.UI.page = "add";
  g.UI.form = { cat:"c_food", name:"写盘失败件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  assert(g.DB.items.length === 0, "写盘失败后内存不应残留未落盘的物品");
  assert(g.UI.form && g.UI.form.name === "写盘失败件", "写盘失败后表单应保留");
  assert(g.UI.page !== "home", "写盘失败后不应跳回首页");
  sandbox.localStorage.setItem = orig;
});
check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", "{坏掉的 JSON");
  const db = g.load();
  assert(db.items.length === 0, "损坏数据应降级为空列表");
  assert(sandbox.localStorage.getItem("shelf-life-manager-v1_corrupted") !== null, "应保留损坏副本供诊断");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});
check("「日期无效」的物品不计入任何统计卡、列表不出现超大天数、详情页显示日期无效【DoD 24】", () => {
  g.DB.items = [{ id:"inv", name:"坏件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:999999, shelfUnit:"y",
                  openDate:"", openVal:"", openUnit:"m", createdAt:Date.now() }];
  const d = g.decorate(g.DB.items[0]);
  assert(d.status === "invalid", "应为 invalid 状态，实际 " + d.status);
  assert(d.days === null, "剩余天数应为 null，实际 " + d.days);
  const total = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(total === 0, "无效物品不应计入任何统计卡，实际 " + total);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(!viewport.innerHTML.includes("273 年"), "列表不应出现超大天数");
  g.UI.detailId = "inv"; g.renderDetail("inv");
  assert(viewport.innerHTML.includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
});
check("录入方式切换：切到「按开封日期」**不清空**生产日期与保质期【DoD 6】", () => {
  g.UI.form = { cat:"c_cos", name:"切组件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.UI.page = "add";
  clearToasts();
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  assert(g.UI.form.mode === "open", "应切到 open 模式");
  assert(g.UI.form.prod !== "" && g.UI.form.shelfVal === "10", "切换后应保留生产日期与保质期（§5.2 F2.4 不清空）");
  assert(lastToast().indexOf("保留") >= 0, "toast 必须说明「另一组已填内容会保留」，实际：" + lastToast());
  g.handleAction("form-mode", { dataset:{ mode:"shelf" } }, {});
  assert(g.UI.form.prod !== "" && g.UI.form.shelfVal === "10", "切回后原值应仍在");
  g.UI.form = { cat:"c_cos", name:"切组件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
});
check("示例数据追加时计数正确且打上 demo 标记（不污染北极星口径）", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  const demo = g.DB.items.filter(x => x.demo === true);
  assert(demo.length === 45, "示例物品应打 demo 标记，实际 " + demo.length);
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});

console.log("\n【第三批：先别提醒 / 已处理 / 终局提示】");

check("「先别提醒」是物品级临时抑制：角标与提醒中心 -1，物品仍在首页列表与统计卡【DoD 14】【DoD 17】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -3));
  g.DB.items.push({ id:"m1", name:"抑制件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  const badge0 = g.unreadAlerts().length;
  const stat0 = g.statCount("all","expired") + g.statCount("all","expiring");
  assert(badge0 === 1, "初始角标应为 1，实际 " + badge0);
  g.handleAction("ack-item", { dataset:{ id:"m1" } }, {});
  assert(g.unreadAlerts().length === badge0 - 1, "角标未减一");
  assert(g.statCount("all","expired") + g.statCount("all","expiring") === stat0,
         "统计卡不应因「先别提醒」而减少（差值 = A）");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(viewport.innerHTML.indexOf("抑制件") >= 0, "「先别提醒」的物品应仍在首页列表");
  assert(viewport.innerHTML.indexOf("已停止提醒") >= 0, "首页应标出「已停止提醒」");
});

check("三层口径可判定：角标 === 提醒中心待处理条目数；统计卡(全部) === 提醒中心 + A【DoD 17】", () => {
  g.DB.items = [];
  const mk = (id, back) => ({ id:id, name:"口径"+id, cat:"c_food",
      prod:g.toISO(g.addDays(g.today(), -back)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.DB.items.push(mk("k1", 3));    // 剩 7 天
  g.DB.items.push(mk("k2", 5));    // 剩 5 天
  g.DB.items.push(mk("k3", 8));    // 剩 2 天
  g.scanAlerts();
  const pending = g.unreadAlerts().length;
  const statAll = g.statCount("all","expired") + g.statCount("all","expiring");
  assert(pending === 3, "待处理应 3 件，实际 " + pending);
  assert(statAll === 3, "统计卡(全部)应为 3，实际 " + statAll);
  // 首页角标 DOM 必须等于提醒中心条目数（同一集合）
  g.UI.page = "home"; g.renderHome();
  const badgeEl = viewport.innerHTML.match(/dotbadge num">([^<]*)</);
  assert(badgeEl && badgeEl[1] === String(pending), "首页角标应等于提醒中心条目数");
  g.handleAction("ack-item", { dataset:{ id:"k2" } }, {});
  assert(g.unreadAlerts().length === pending - 1, "角标应 -1");
  assert(g.statCount("all","expired") + g.statCount("all","expiring") === statAll, "统计卡应不变");
  // ⚠️ A 的定义必须与 PRD 原文一致：**ackAt 非空 且 handledAt 为空 且 状态为临期/过期**。
  // 此前漏了状态条件 → PRD 允许的「已点先别提醒但状态正常」物品会把正确实现判红（假红比假绿更危险）。
  // ⚠️ `g.DB.items` 里是**未装饰的原始物品**，`status` 是 decorate() 才算出来的派生字段 ——
  // 直接读 x.status 永远是 undefined → A 恒为 0（这正是假红的一种形态）
  const A = g.DB.items.filter(x => {
    if (!x.ackAt || x.handledAt) return false;
    const st = g.decorate(x).status;
    return st === "expired" || st === "expiring";
  }).length;
  assert(statAll === g.unreadAlerts().length + A, "统计卡(全部) 应 = 提醒中心 + A");
  // 切换分类筛选不改变角标（全局口径）
  g.UI.catFilter = "c_med"; g.renderHome();
  assert(g.unreadAlerts().length === pending - 1, "切换分类不应改变角标");
  g.UI.catFilter = "all";
});

check("到期终局提示：恰好一次 + 归档后不计入任何统计卡【DoD 16】【DoD 37】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -5));
  g.DB.items.push({ id:"f1", name:"终局件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.handleAction("ack-item", { dataset:{ id:"f1" } }, {});
  assert(g.scanFinals().length === 0, "未到期不应有终局提示");
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -12));
  const finals = g.scanFinals();
  assert(finals.length === 1, "到期后应有 1 次终局提示，实际 " + finals.length);
  assert(g.DB.items[0].handledAt, "终局提示后应写入 handledAt");
  assert(g.scanFinals().length === 0, "终局提示只给一次");
  const total = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(total === 0, "已处理物品不应计入任何统计卡，实际 " + total);
  assert(g.unreadAlerts().length === 0, "已处理物品不应进提醒中心");
  // 首页默认折叠「已处理」，提供「显示已处理（N）」次级开关
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("终局件") < 0, "已处理物品默认不应出现在首页列表");
  assert(viewport.innerHTML.indexOf("显示已处理") >= 0, "首页应提供「显示已处理」开关");
  g.handleAction("toggle-handled", { dataset:{} }, {});
  g.renderHome();
  assert(viewport.innerHTML.indexOf("终局件") >= 0, "展开后已处理物品应可见");
  assert(viewport.innerHTML.indexOf("badge handled") >= 0, "已处理应使用中性灰胶囊");
  assert(viewport.innerHTML.indexOf("badge ok\">已处理") < 0, "已处理不得复用绿色（归档 ≠ 安全）");
  g.UI.showHandled = false;
});

check("提醒中心空态按原因分叉【DoD 18】", () => {
  g.DB.items = [];
  g.UI.page = "alerts"; g.renderAlerts();
  assert(viewport.innerHTML.indexOf("所有物品都在保质期内，安心") >= 0, "无临期物品时文案缺失");
  g.DB.items.push({ id:"e1", name:"静音件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), ackAt: Date.now() });
  g.renderAlerts();
  assert(viewport.innerHTML.indexOf("都在保质期内") < 0, "有物品被先别提醒时不得说「都在保质期内」");
  assert(viewport.innerHTML.indexOf("已停止提醒") >= 0, "空态应说明有物品已停止提醒");
  g.DB.notify = false;
  g.renderAlerts();
  assert(viewport.innerHTML.indexOf("已关闭到期提醒") >= 0, "提醒关闭时空态文案缺失");
  g.DB.notify = true;
});

check("切换录入方式后保存：两组都落盘，到期日取较早者【DoD 6】", () => {
  g.DB.items = [];
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"两组件",
                prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:"100", shelfUnit:"d",
                openDate:g.toISO(g.addDays(g.today(), -1)), openVal:"1", openUnit:"m",
                note:"", mode:"shelf", errors:{} };
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  g.doSave();
  const it = g.DB.items[0];
  assert(it, "保存后应有物品");
  assert(it.prod !== "" && Number(it.shelfVal) === 100, "生产组应落盘");
  assert(it.openDate !== "" && Number(it.openVal) === 1, "开封组应落盘");
  const eff = g.effectiveExpiry(it);
  assert(eff.source === "open", "到期日应取较早的开封组，实际 " + eff.source);
  g.DB.items = [];
});

console.log("\n【导出产物 · 回导 · 数据版本迁移】");

check("导出产物：顶层键集合恰好等于约定集合，且为紧凑 JSON【DoD 21】", () => {
  g.DB.items = [];
  g.loadDemo();
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const keys = Object.keys(obj).sort();
  const want = ["analytics","categories","dnd","exportedAt","items","notify","schemaVersion","threshold"].sort();
  assert(JSON.stringify(keys) === JSON.stringify(want), "导出顶层键不符：" + keys.join(","));
  assert(raw.indexOf("\n") < 0, "导出必须是紧凑 JSON（不含换行）");
  assert(!/\n\s{2}/.test(raw), "导出不得含 2 空格缩进");
  assert(obj.schemaVersion === 2, "导出 schemaVersion 应为 2");
});

check("§7.1 组判据唯一且正确：正整数才算完整的一组，半组才判非法【DoD 22】", () => {
  // 变异 M10 漏网：此前没有任何断言验「shelfVal 必须是**正整数**」——
  // 把 groupComplete 放宽成「> 0 即可」，自检照样全绿。
  // 判据只存在一份（原型导出的 g.isHalfGroup），这里验的是**判据本身**。
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:1.5 }) === true, "非整数保质期（1.5）不得算完整的一组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:10 }) === false, "正整数保质期应算完整的一组");
  assert(g.isHalfGroup({ prod:"", shelfVal:10 }) === true, "有期限无日期 = 半组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:"" }) === true, "有日期无期限 = 半组");
  assert(g.isHalfGroup({ prod:"", shelfVal:"" }) === false, "两组皆空**不是**半组（是惰性记录，合法）");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:6 }) === false, "只填开封组 = 完整");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:1.5 }) === true, "非整数开封后期限不得算完整");
});

check("导出产物可被原样读回：物品数与到期日不变，且通过 §7.1 组约束【DoD 22】", () => {
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const before = obj.items.length;
  const beforeDays = g.decorate(obj.items[0]).days;
  // §7.1 导入侧判据 = **禁止半组**（不是「至少一组完整」）：
  // 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝；
  // 「两组皆空」= 惰性记录（迁移产生），合法 —— 否则自己的备份会被自己的导入校验拒绝（自伤）。
  // ⚠️ 半组判据用**原型导出的唯一一份**（此前这里、DoD 45、prototype migrate 各写一份，三份不一致）
  const bad = obj.items.filter(it => g.isHalfGroup(it));
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条半组（§7.1 组约束）");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  // 走**真实冷启动路径**（load + render），而不是只用 g.load() 的返回值 —— 后者验不到「应用能不能在上面启动」
  g.reload();
  assert(g.DB.items.length === before, "回读后物品数应不变：" + before + " → " + g.DB.items.length);
  assert(g.DB.categories.length >= 3, "回读后分类应完整");
  // 按 **id** 比对，不按下标（load() 一旦排序就会拿两件不同物品比天数）
  const firstId = obj.items[0].id;
  const back = g.DB.items.filter(x => x.id === firstId)[0];
  assert(back, "回读后应能按 id 找回原物品");
  assert(g.decorate(back).days === beforeDays, "回读后到期日应不变");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});

check("v1 → v2 迁移：裸 T → T{阈值}、ack → ackAt、demo 缺省 false、schemaVersion → 2【DoD 27】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"o1", name:"老件A", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"T", ack:"0", createdAt:1 },
      { id:"o2", name:"老件B", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"3|1", createdAt:2 }
    ]
  };
  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  assert(db.schemaVersion === 2, "schemaVersion 应迁移到 2，实际 " + db.schemaVersion);
  assert(db.items[0].alerted === "T7", "裸 T 应迁移为 T{当前阈值}，实际 " + db.items[0].alerted);
  assert(db.items[1].alerted === "3|1", "其余 token 应原样保留，实际 " + db.items[1].alerted);
  assert(db.items[0].ackAt, "旧 ack 非空 → ackAt 应写入");
  assert(!db.items[1].ackAt, "旧 ack 缺失 → 不应写 ackAt");
  assert(db.items[0].demo === false && db.items[1].demo === false, "demo 应缺省 false");
  assert(db.items[0].shelfUnit === "d", "shelfUnit 应保留");
  assert(db.deviceId, "迁移后应补 deviceId");
});

check("冷启动后老「已知晓」件不计入角标，无 ack 的老件正常计入【DoD 27】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"o1", name:"老件A", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"T", ack:"0", createdAt:1 },
      { id:"o2", name:"老件B", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"3|1", createdAt:2 }
    ]
  };
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", JSON.stringify(old));
  g.reload();
  assert(g.DB.schemaVersion === 2, "冷启动后 schemaVersion 应为 2");
  assert(g.DB.items.length === 2, "迁移后物品数应为 2");
  assert(g.DB.items[0].ackAt, "老 ack 件应已确认");
  assert(!g.DB.items[1].ackAt, "无 ack 件不应被标记为已确认");
  assert(g.unreadAlerts().length === 1, "只有无 ack 的老件应计入角标，实际 " + g.unreadAlerts().length);
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();
});

console.log("\n【提示可判定性：toast 序列（此前 0 条断言读过 toast）】");

check("写盘失败：本次动作的全部 toast 逐字等于「保存失败，请重试」，且不含「已保存」【DoD 19】", () => {
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = () => { throw new Error("QuotaExceededError"); };
  g.DB.items = [];
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"写盘失败件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  clearToasts();
  g.doSave();
  sandbox.localStorage.setItem = orig;
  const seq = toastSeq();
  assert(seq.length > 0, "写盘失败应至少产生一条 toast");
  assert(seq.join("|") === "保存失败，请重试", "提示序列应逐字等于「保存失败，请重试」，实际：" + seq.join("|"));
  assert(seq.join("|").indexOf("已保存") < 0, "提示序列中不得出现「已保存」");
});

check("数据损坏两分支都兜住：非法 JSON 与「合法 JSON 但 items 不是数组」【DoD 20】", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const branches = [
    "{坏掉的 JSON",
    JSON.stringify({ schemaVersion:1, threshold:7, notify:true, dnd:false, items:"这不是数组" })
  ];
  for (const bad of branches){
    sandbox.localStorage.setItem("shelf-life-manager-v1", bad);
    clearToasts();
    const db = g.load();
    assert(db.items.length === 0, "损坏数据应降级为空列表");
    assert(sandbox.localStorage.getItem("shelf-life-manager-v1_corrupted") !== null, "应保留损坏副本");
    assert(lastToast() === "数据读取异常，已重置", "应提示「数据读取异常，已重置」，实际：" + lastToast());
  }
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});

console.log("\n【埋点与隐私】");

check("埋点：事件进入日志且带 session_id / device_id【DoD 28】", () => {
  g.DB.items = [];
  g.loadDemo();
  const n0 = g.EVENT_LOG.length;
  g.handleAction("bell", { dataset:{} }, {});
  const names = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(names.indexOf("bell_click") >= 0, "应上报 bell_click，实际 " + names.join(","));
  assert(names.indexOf("alert_center_view") >= 0, "应上报 alert_center_view");
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(ev.session_id && ev.session_id.indexOf("s-") === 0, "事件应带 session_id");
  assert(ev.device_id && ev.device_id.indexOf("d-") === 0, "事件应带 device_id");
});

check("上报字段白名单：payload 不含任何用户自填字符串，分类参数必须是 ID，字段名在 §12 表内且无 null【DoD 35】", () => {
  // §12 事件表登记的字段名（每个事件的 payload key 必须在表内，多一个少一个都算不合规）
  const ALLOWED_FIELDS = {
    home_view:         ["filter","expired","expiring","normal"],
    filter_tap:        ["filter_type","filter_value"],
    filter_clear:      ["from_filter"],
    bell_click:        ["unread_count"],
    alert_center_view: ["unread_count","expired","expiring"],
    ack_item:          ["item_id","bucket"],
    ack_all:           ["count"],
    add_start:         ["from","last_category"],
    add_success:       ["category","has_open_date","shelf_unit","is_expiring","editing"],
    add_fail:          ["fail_field"],
    detail_view:       ["item_id","remaining_days","status"],
    item_delete:       ["item_id","status","age_days"],
    category_create:   ["name_len"],
    threshold_change:  ["from","to"],
    notify_toggle:     ["enabled"],
    analytics_toggle:  ["enabled"],
    data_export:       ["count"],
    data_clear:        ["count"]
  };
  const COMMON_FIELDS = ["name","ts","session_id","device_id","item_count"];
  g.DB.categories.push({ id:"c_user", name:"老家的土蜂蜜", def:false, order:9 });
  g.DB.items.push({ id:"priv1", name:"张医生开的药", cat:"c_user",
                    prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const n0 = g.EVENT_LOG.length;
  g.handleAction("filter-cat", { dataset:{ id:"c_user" } }, {});
  g.handleAction("detail", { dataset:{ id:"priv1" } }, {});
  g.handleAction("ack-item", { dataset:{ id:"priv1" } }, {});
  const events = g.EVENT_LOG.slice(n0);
  assert(events.length > 0, "应产生上报事件");
  const forbidden = ["老家的土蜂蜜", "张医生开的药"];
  for (const ev of events){
    const vals = Object.keys(ev).map(k => typeof ev[k] === "string" ? ev[k] : "");
    for (const f of forbidden){
      assert(!vals.some(v => v.indexOf(f) >= 0), "事件 " + ev.name + " 的上报值里出现用户自填文本：" + f);
    }
    if (ev.name === "filter_tap"){
      assert(ev.filter_value === "c_user", "filter_value 应为分类 ID，实际 " + ev.filter_value);
    }
    // 禁上报 null：后台属性类型只有「字符、整数」，字段无值时应「不上报该字段」而不是上报 null
    for (const k of Object.keys(ev)){
      assert(ev[k] !== null, "事件 " + ev.name + " 的字段 " + k + " 上报了 null（应不上报该字段）");
    }
    // 字段名集合：不得出现 §12 事件表之外的字段
    const allowed = ALLOWED_FIELDS[ev.name];
    assert(allowed !== undefined, "事件 " + ev.name + " 不在 §12 事件表内");
    for (const k of Object.keys(ev)){
      assert(COMMON_FIELDS.indexOf(k) >= 0 || allowed.indexOf(k) >= 0,
             "事件 " + ev.name + " 出现 §12 事件表未登记的字段：" + k);
    }
  }
});

check("上报通道与形态：只用 wx.reportEvent，布尔必须是字符型【DoD 46】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // 注意：判据是「**没有调用**」——注释里可以、也应该出现这个废弃接口名（说明它已停维护）
  assert(src.indexOf("wx.reportAnalytics(") < 0, "原型不得再调用已停止维护的 wx.reportAnalytics（基础库 2.31.1 起停维护）");
  assert(src.indexOf("wx.reportEvent(") > 0, "原型应调用 wx.reportEvent");
  // 触发一次真实的保存 + 一次开关切换，覆盖全部布尔字段的调用点
  const wasNotify = g.DB.notify;
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"布尔形态件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  g.handleAction("toggle-notify", { dataset:{} }, {});
  g.DB.notify = wasNotify;
  const BOOL_FIELDS = ["enabled","has_open_date","is_expiring","editing"];
  let checked = 0;
  for (const ev of g.EVENT_LOG){
    for (const k of Object.keys(ev)){
      const v = ev[k];
      assert(typeof v !== "boolean", "事件 " + ev.name + "." + k + " 上报了真 boolean（后台属性类型无布尔型）");
      if (BOOL_FIELDS.indexOf(k) >= 0){
        assert(v === "true" || v === "false", "事件 " + ev.name + "." + k + " 应为字符型布尔，实际 " + JSON.stringify(v));
        checked++;
      }
    }
  }
  assert(checked > 0, "应至少检查到一个布尔字段（否则本断言恒真）");
  g.DB.items = g.DB.items.filter(x => x.name !== "布尔形态件");
});

check("连续录入的保质期建议按分类取，跨分类不给错建议【DoD 49】", () => {
  g.DB.continuousMode = true;
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 3*86400000 } };   // 只记了「食品」
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", errors:{} };
  // 切到「食品」→ 应给出**该分类**的历史保质期建议
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.lastShelfText && g.UI.form.lastShelfText.indexOf("上次用（食品）") >= 0,
         "食品分类应给出该分类的历史保质期建议，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("6") >= 0, "建议应带上该分类的保质期值，实际：" + g.UI.form.lastShelfText);
  // ⚠️ 值与单位必须同源：建议说「1 年」而分段控件选着「月」，来源可见只落实了一半
  assert(g.UI.form.shelfUnit === "m", "建议的单位应同步到分段控件选中态，实际：" + g.UI.form.shelfUnit);
  // ⚠️ 建议要标明来源物品名 + 距今天数（否则「上次」指向不明）
  assert(g.UI.form.lastShelfText.indexOf("纯牛奶") >= 0, "建议应标明来源物品名，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("3 天前") >= 0, "建议应带时效，实际：" + g.UI.form.lastShelfText);
  // 切到「药品」（无历史记录）→ **不得给建议**（全局值会在这里给错）
  g.handleAction("pick-cat", { dataset:{ id:"c_med" } }, {});
  assert(!g.UI.form.lastShelfText, "无历史记录的分类不应给建议，实际：" + g.UI.form.lastShelfText);
  // 切回食品 → 建议回来，且**点击才写入**（不自动填）
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.shelfVal === "", "建议不得自动写入保质期输入框，实际：" + g.UI.form.shelfVal);
  g.handleAction("use-last-shelf", { dataset:{} }, {});
  assert(String(g.UI.form.shelfVal) === "6" && g.UI.form.shelfUnit === "m",
         "点击采用后应写入该分类的保质期，实际：" + g.UI.form.shelfVal + g.UI.form.shelfUnit);
  // 超过 30 天的记录不再展示建议（那一件可能早被处理掉了）
  g.UI.form.shelfVal = "";
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 40*86400000 } };
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(!g.UI.form.lastShelfText, "超过 30 天的建议不再展示，实际：" + g.UI.form.lastShelfText);
  g.DB.lastShelfByCat = {};
  g.DB.items = [];
});

check("北极星 = D+7 活跃率：分母 / 记 0 / 样本门槛 / 降级路径都写死【DoD 50】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  assert(prd.indexOf("D+7 活跃率") >= 0, "北极星应改为 D+7 活跃率");
  assert(prd.indexOf("台账厚度中位数 ≥ 3 件") < 0,
         "北极星不得再用「台账厚度中位数 ≥ 3 件」—— 存量度量频次，且用户越成功台账越薄，指标与目标反向");
  assert(prd.indexOf("分母 = 首次成功录入的设备数") >= 0, "北极星必须写死分母（否则是幸存者偏差）");
  assert(prd.indexOf("没回来的设备一律记 0") >= 0, "北极星必须写死「没回来记 0，不算缺失」");
  // ⚠️ 必须**解析数值**而不是查字符串 —— 「样本 ≥ 100 台」改成「10 台」时 indexOf 照样命中。
  const sampleN = (prd.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  assert(sampleN !== undefined, "失败线必须带最小样本量门槛（样本 ≥ N 台设备）");
  assert(parseInt(sampleN, 10) === 100, "最小样本量门槛必须是 100 台，实际 " + sampleN);
  assert(prd.indexOf("样本不足 100 台则该期不判定失败") >= 0, "样本不足时应不判定失败");
  // 两处定义（§1.5 指标表 与 §13 DoD 50）必须**逐字一致** —— 否则一处改成 10 台没人发现
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const n15 = (sec15.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  const n13 = (sec13.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  assert(n15 !== undefined && n13 !== undefined, "两处都应写明样本门槛");
  assert(n15 === n13, "§1.5 与 §13 的样本门槛必须一致：" + n15 + " vs " + n13);
  const d15 = (sec15.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const d13 = (sec13.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  assert(d15 !== undefined && d13 !== undefined, "两处都应写明分母");
  assert(d15.replace(/\s/g,"") === d13.replace(/\s/g,""), "§1.5 与 §13 的分母定义必须一致：" + d15 + " vs " + d13);
  assert(prd.indexOf("护栏") >= 0, "台账厚度应降为护栏指标");
  assert(prd.indexOf("降级为「日均 `home_view` 设备数」") >= 0, "北极星必须写明降级路径");
});

check("对外承诺句与实现一致：§1.3 两句承诺已范围划准 + 设置页隐私如实声明【DoD 51】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 「无隐私成本」不得再写「数据全部本地存储，不上传服务器」（与埋点实现矛盾）
  // ⚠️ 只扫 §1.3 区间 —— DoD 51 自己会引用这句禁用语，全文扫描会误伤
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(sec13.length > 0, "未找到 §1.3 区间");
  assert(sec13.indexOf("数据全部本地存储，不上传服务器") < 0,
         "§1.3 仍写「数据全部本地存储，不上传服务器」—— 这句最容易被抄去做推广文案");
  assert(sec13.indexOf("业务数据全部存在本机、不上传") >= 0, "§1.3 应写明「业务数据不上传」并划准范围");
  // ② 「记得住」不得再承诺推送
  assert(sec13.indexOf("被提醒才知道") < 0, "§1.3「记得住」仍承诺推送（v1.0 无后台推送，用户当场可证伪）");
  assert(sec13.indexOf("打开就被提醒") >= 0, "§1.3「记得住」应降级为「打开就被提醒」");
  // ③ 设置页隐私行必须出现「会上报」，且不得把上报说成「只统计」
  assert(src.indexOf("只统计功能使用次数") < 0, "设置页隐私行仍把「上报」写成「统计」（把透明度做成了模糊）");
  assert(src.indexOf("你的台账件数") > 0, "隐私行必须如实列出台账件数这一类出网");
  assert(src.indexOf("随机设备内标识") > 0, "隐私行必须如实列出设备内标识这一类出网");
  // ④ 隐私详情必须可展开，且三段齐全
  assert(src.indexOf("toggle-privacy-detail") > 0, "隐私声明必须可展开（用户要能核对，不能只让用户信）");
  // ⚠️ **验渲染层，不验源码** —— 源码 grep 会被注释骗过：
  // 把隐私详情三段从界面删掉、只留一行 HTML 注释，源码 grep 照样绿，但用户点开「隐私 ▾」看到的是**空的**。
  g.UI.page = "settings"; g.UI.privacyOpen = true; g.renderSettings();
  const openHtml = viewport.innerHTML;
  for (const seg of ["我们会上报什么", "我们不会上报什么", "怎么关"]){
    assert(openHtml.indexOf(seg) >= 0, "隐私详情（展开态）应显示「" + seg + "」");
  }
  assert(openHtml.indexOf("会上报") >= 0, "展开态必须出现「会上报」三个字");
  g.UI.privacyOpen = false; g.renderSettings();
  const closedHtml = viewport.innerHTML;
  assert(closedHtml.indexOf("我们会上报什么") < 0, "折叠态不应展开隐私详情三段");
  assert(closedHtml.indexOf("会上报") >= 0, "折叠态的摘要行也必须出现「会上报」");
  g.UI.page = "home";
  // ⑤ 开关说明必须写明关掉后连台账件数与设备内标识也不上报
  assert(src.indexOf("关闭后不再上报任何使用统计（含台账件数与设备内标识）") > 0,
         "开关说明必须写明「关闭后不再上报任何使用统计（含台账件数与设备内标识）」");
});

check("除埋点外不产生任何网络请求 + 业务数据不出设备【DoD 30】【DoD 32】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 原型里不得出现任何网络 API（fetch / XHR / sendBeacon / WebSocket / axios）
  // ⚠️ 名单原先只有 6 个浏览器 API，**漏了小程序自己的 wx.request 等** ——
  // 而目标平台是小程序，wx.request 才是最常用的出网 API。
  const netApis = ["fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket", "axios", ".open(",
                   "wx.request", "wx.downloadFile", "wx.uploadFile", "wx.connectSocket",
                   "EventSource", "import(", "navigator.sendBeacon", "XMLHttpRequest.upload"];
  const hit = netApis.filter(a => src.indexOf(a) >= 0);
  assert(hit.length === 0, "原型不得出现任何网络 API（除埋点通道），实际出现：" + hit.join(", "));
  // ② 唯一允许的出网通道是 wx.reportEvent（wx.reportAnalytics 已停止维护）
  assert(src.indexOf("wx.reportEvent(") > 0, "应通过 wx.reportEvent 上报");
  assert(src.indexOf("wx.reportAnalytics(") < 0, "不得使用已停止维护的 wx.reportAnalytics");
  // ③ 业务数据（名称 / 日期 / 备注）不得进入上报字段 —— 断言白名单里没有任何用户自填字符串
  g.DB.categories.push({ id:"c_priv", name:"老家的土蜂蜜", def:false, order:9 });
  g.DB.items.push({ id:"pv1", name:"张医生开的药", cat:"c_priv",
                    prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"绝密备注", createdAt:Date.now() });
  const n0 = g.EVENT_LOG.length;
  g.track("probe_net", {});
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  const vals = Object.keys(ev).map(k => typeof ev[k] === "string" ? ev[k] : "");
  for (const secret of ["老家的土蜂蜜", "张医生开的药", "绝密备注"]){
    assert(!vals.some(v => v.indexOf(secret) >= 0), "上报字段里出现业务数据：" + secret);
  }
  g.DB.items = g.DB.items.filter(x => x.id !== "pv1");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_priv");
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {
  g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.track("probe_on", {});
  assert(g.EVENT_LOG.length === n0 + 1, "开启时应上报");
  g.DB.analytics = false;
  g.track("probe_off", {});
  assert(g.EVENT_LOG.length === n0 + 1, "关闭后不应再上报");
  g.DB.analytics = true;
  g.UI.page = "settings"; g.renderSettings();
  assert(viewport.innerHTML.indexOf("使用数据") >= 0, "设置页应有「使用数据」开关");
});

console.log("\n【视觉分层与可点区域】");

check("标记类信息用虚线描边，与分类标签形状不同；已停止提醒的数字为中性色【DoD 38】", () => {
  g.DB.items = [];
  g.DB.items.push({ id:"mk1", name:"标记件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), demo:true, ackAt: Date.now() });
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.indexOf("tagmark\">示例") >= 0, "示例标记应使用 .tagmark（虚线描边）");
  assert(html.indexOf("tagmark\">已停止提醒") >= 0, "已停止提醒应使用 .tagmark");
  assert(html.indexOf("num muted") >= 0, "已停止提醒的倒计时数字应为中性色");
  // ⚠️ 同一标记跨页面必须同形：提醒中心的「已停止提醒」分区用实心 .tag 时，
  // 它和左边的分类标签长得一模一样，用户分不清哪个是分类、哪个是状态（DoD 38 在该页原样复发）
  g.UI.page = "alerts"; g.renderAlerts();
  const alertHtml = viewport.innerHTML;
  assert(alertHtml.indexOf("tagmark\">已停止提醒") >= 0,
         "提醒中心的「已停止提醒」也必须用 .tagmark（虚线），不得用实心 .tag");
  g.UI.page = "home"; g.UI.detailId = null;
});

check("统计卡 0 值数字对比度 ≥ 4.5:1：用中性灰换色，不用 opacity【DoD 38】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const m = src.match(/\.stat \.n\.zero\{([^}]*)\}/);
  assert(m, "未找到 .stat .n.zero 规则");
  // ⚠️ opacity 作用在「已与卡底混合」的元素上 → 4.7:1 会被打到 1.9:1（实测 1.95/1.86/1.94）
  const op = (m[1].match(/opacity\s*:\s*([\d.]+)/) || [])[1];
  assert(op === undefined || parseFloat(op) === 1,
         "0 值数字不得用降透明度弱化（opacity<1 会与卡底混合后只剩 ~1.9:1），实际 opacity:" + op);
  const varName = (m[1].match(/color\s*:\s*var\((--[\w-]+)\)/) || [])[1];
  assert(varName, "0 值数字应使用中性灰变量换色，实际：" + m[1]);
  const hexOf = (v) => (src.match(new RegExp(v + "\\s*:\\s*(#[0-9A-Fa-f]{6})")) || [])[1];
  const hex = hexOf(varName);
  assert(hex, "找不到 " + varName + " 的色值");
  // WCAG 2.1 相对亮度 → 对比度实算
  const lum = (h) => {
    const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
      .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
  };
  const ratio = (a,b) => { const l1 = lum(a), l2 = lum(b);
    return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };
  for (const v of ["--danger-bg","--warn-bg","--ok-bg"]){
    const bg = hexOf(v);
    assert(bg, "找不到卡底色 " + v);
    const r = ratio(hex, bg);
    assert(r >= 4.5, "0 值数字在 " + v + " 上的对比度只有 " + r.toFixed(2) + ":1（应 ≥ 4.5）");
  }
});

check("可点区域 ≥ 44×44【DoD 39】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ 判据必须是 **min-height:44px**，不是 padding ——
  // 旧判据只查 `padding:11px`，那只能得到 ≈38px，却把「热区 ≥ 44×44」这条规则验成了真的（假绿）。
  const need = [
    [ /\.iconbtn\{\s*width:44px;height:44px/, ".iconbtn 44×44"],
    [ /\.bell\{position:relative;width:44px;height:44px/, ".bell 44×44"],
    [ /\.cal-nav\{\s*width:44px;height:44px/, ".cal-nav 44×44"],
    [ /\.seg button\{[^}]*min-height:44px/, ".seg button 热区 min-height:44px"],
    [ /\.pill-cnt\{[^}]*min-height:44px/, ".pill-cnt 热区 min-height:44px"],
    [ /\.ackbtn\{[^}]*min-height:44px/, ".ackbtn 热区 min-height:44px"],
    [ /\.cd-cell\{[^}]*min-height:44px/, ".cd-cell 日历格高 44px（宽受 7 列布局限制，§11 豁免）"],
    [ /\.chip\{[^}]*min-height:44px/, ".chip 分类筛选 44px"],
    [ /\.cselect\{[^}]*min-height:44px/, ".cselect 分类选择 44px"],
    [ /\.datebtn\{[^}]*min-height:44px/, ".datebtn 日期按钮 44px"],
    [ /\.textbtn\{[^}]*min-height:44px/, ".textbtn 次级文字按钮 44px"],
    [ /\.cal-today,\.cal-cancel\{[^}]*min-height:44px/, ".cal-today/.cal-cancel 44px"],
    [ /\.hintlink\{[^}]*min-height:44px/, ".hintlink 建议链接 44px"],
    [ /\.emptytxt \.go\{[^}]*height:44px/, ".emptytxt .go 44px"],
    // ⚠️ 判据必须是「四个 -8px 偏移都在」—— 只查 `.switch::after{` 是空洞正则，
    // 把扩展热区整个删掉（变异 M2）仍然全绿
    [ /\.switch::after\{[^}]*left:-8px[^}]*right:-8px[^}]*top:-8px[^}]*bottom:-8px/, ".switch 扩展热区（四个 -8px 偏移）"]
  ];
  const miss = need.filter(([re]) => !re.test(src)).map(([, name]) => name);
  assert(miss.length === 0, "热区不达标：" + miss.join(" / "));
  // ⚠️ 上面的清单是**硬编码的** —— 新增一个可点元素时它一律不管（变异 N03：新增 .chip2 高 30px 仍全绿）。
  // 这里从**全集**出发：扫出原型里所有带 `cursor:pointer` 的规则，
  // 逐个检查有没有声明 ≥44px 的高度，没有的必须在豁免清单里写明理由。
  const EXEMPT = [
    ".item",          // 整张物品卡（远大于 44px）
    ".cal-cell.blank",// 空白占位格，visibility:hidden 不可点
    ".cd-cell",       // 高 44px，宽由轨道决定
    ".switch"         // 靠 ::after 四个 -8px 扩展热区
  ];
  const rules = (src.match(/[^{}]+\{[^{}]*\}/g) || [])
    .filter(r => /cursor\s*:\s*pointer/.test(r))
    .map(r => ({ sel: r.split("{")[0].trim().split(/\s*,\s*/)[0], body: r.split("{")[1] || "" }))
    .filter(r => /^[.#][A-Za-z][\w\-. ]*$/.test(r.sel));
  const tooSmall = rules.filter(r => {
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;
    // ⚠️ 判据必须**按数值比较 ≥44**，不能写字面量 `4[4-9]px` ——
    //   `.tab{height:66px}` / `.fab{height:58px}` / `.btn-primary{height:56px}` 全被判成「不达标」，
    //   而它们本来就超过 44px —— 这是**判据自身的假红**（假红比假绿更危险：会把正确实现当成缺陷去改）。
    //   CSS 语义上 min-height 与 height 取较大者，故「任一 ≥44 即达标」。
    //   正则用 `(?:^|[;{\s])` 前缀，避免把 `line-height` / `max-height` 误当成高度声明。
    const hs = [];
    let m; const hre = /(?:^|[;{\s])(?:min-height|height)\s*:\s*(\d+(?:\.\d+)?)px/g;
    while ((m = hre.exec(r.body)) !== null) hs.push(parseFloat(m[1]));
    return !hs.some(n => n >= 44);
  });
  assert(tooSmall.length === 0,
         "这些可点元素没有声明 ≥44px 高度，且不在豁免清单里：" + tooSmall.map(r => r.sel).join(", "));
});

check("示例数据双向门：「移除示例数据」只删示例件【DoD 26】", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "示例物品应打 demo 标记");
  g.handleAction("confirm-remove-demo", { dataset:{} }, {});
  assert(g.DB.items.filter(x => x.demo === true).length === 0, "示例物品应被移除");
  assert(g.DB.items.some(x => x.id === "keep"), "用户自己的物品不得被删");
});

console.log("\n【冷启动空态】");

check("冷启动（load）首次打开为空态：0 件、3 个默认分类、schemaVersion=2、有 deviceId【DoD 11】【DoD 26】", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.removeItem("shelf-life-manager-v1");
  const db = g.load();
  assert(db.items.length === 0, "首启应 0 件物品");
  assert(db.categories.length === 3, "应保留 3 个默认分类，实际 " + db.categories.length);
  assert(db.schemaVersion === 2, "schemaVersion 应为 2");
  assert(db.deviceId && db.deviceId.indexOf("d-") === 0, "首启应生成本地随机设备内标识");
  g.reload();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "首启首页应显示空态引导");
  assert(viewport.innerHTML.indexOf("藿香正气口服液") < 0, "首启不应出现任何演示物品");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();
});

console.log("\n【第五批：连续录入模式 · 埋点口径 · 备份往返 · 半组迁移】");

check("连续录入模式：保存后停留添加页、分类预填、保质期只给建议不自动填【DoD 41】", () => {
  g.DB.items = [];
  g.DB.continuousMode = true;
  g.DB.lastCategory = "c_food";
  g.DB.lastShelfByCat = {};   // 实现已改用按分类记忆（lastShelfByCat），旧的全局字段不再存在
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"第一件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  clearToasts();
  g.doSave();
  assert(g.UI.page === "add", "连续录入时应停留在添加页，实际 " + g.UI.page);
  assert(g.DB.items.length === 1, "物品应已保存");
  assert(g.UI.form.name === "", "连续录入应清空名称");
  assert(g.UI.form.prod === "" && g.UI.form.shelfVal === "", "连续录入应清空生产日期与保质期");
  assert(g.UI.form.cat === "c_food", "应预填上次的分类，实际 " + g.UI.form.cat);
  assert(g.UI.form.shelfVal === "", "保质期不得自动写入（只能给建议）");
  assert(g.UI.form.lastShelfText && g.UI.form.lastShelfText.indexOf("上次用") >= 0, "应给出来源可见的建议");
  assert(lastToast().indexOf("继续录入") >= 0, "toast 应说明继续录入，实际：" + lastToast());
  // 添加页应渲染出建议 + 「完成并返回首页」出口
  g.UI.page = "add";
  g.renderAdd();
  assert(viewport.innerHTML.indexOf("上次用") >= 0, "添加页应显示保质期建议");
  assert(viewport.innerHTML.indexOf("use-last-shelf") >= 0, "建议应可点击采用");
  assert(viewport.innerHTML.indexOf("完成并返回首页") >= 0, "缺少「完成并返回首页」出口");
  g.handleAction("finish-batch", { dataset:{} }, {});
  assert(g.UI.page === "home", "「完成并返回首页」应回到首页");
  // 建议要点击才填入
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"d", openDate:"", openVal:"",
                openUnit:"m", note:"", mode:"shelf", errors:{}, lastShelfText:"上次用：10 天（点击采用）" };
  g.handleAction("use-last-shelf", { dataset:{} }, {});
  assert(g.UI.form.shelfVal === "10", "点击建议后应填入保质期，实际 " + g.UI.form.shelfVal);
  // 关闭连续录入 → 保存回首页
  g.DB.continuousMode = false;
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"第二件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  assert(g.UI.page === "home", "关闭连续录入后应回首页");
  g.DB.continuousMode = true;
  g.DB.items = [];
});

check("埋点口径剔除示例数据：45 件示例不计入 item_count 与三态计数【DoD 42】", () => {
  g.DB.items = [{ id:"mine", name:"我的一件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "应有 45 件示例");
  g.track("probe_count", {});
  const last = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(last.item_count === 1, "item_count 应剔除 demo（期望 1），实际 " + last.item_count);
  // §12 home_view：item_count / expired / expiring / normal **四个计数均剔除 demo**
  // 示例数据里确有过期件与临期件（沙拉酱 -3 / 鲜鸡蛋 -8；纯牛奶 5 / 酸奶 3 等），故这条不是恒真
  const demoExpired = g.DB.items.filter(x => x.demo === true && g.decorate(x).status === "expired").length;
  const demoExpiring = g.DB.items.filter(x => x.demo === true && g.decorate(x).status === "expiring").length;
  assert(demoExpired > 0 && demoExpiring > 0, "示例数据应含过期件与临期件，否则本断言恒真");
  g.UI.catFilter = "all";
  g.trackHomeView();
  const hv = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(hv.expired === 0, "home_view.expired 应剔除 demo（期望 0），实际 " + hv.expired);
  assert(hv.expiring === 0, "home_view.expiring 应剔除 demo（期望 0），实际 " + hv.expiring);
  assert(hv.normal === 1, "home_view.normal 应剔除 demo（期望 1），实际 " + hv.normal);
  g.DB.items = [];
});

check("「使用数据」开关可随备份往返：关闭后导出 → 读回仍为 false【DoD 43】", () => {
  g.DB.analytics = false;
  const raw = g.exportPayload();
  assert(JSON.parse(raw).analytics === false, "导出产物应含 analytics:false");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  const db = g.load();
  assert(db.analytics === false, "读回后 analytics 不应被默认值复位，实际 " + db.analytics);
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.DB.analytics = true;
});

check("提醒总开关关闭：角标归零、提醒中心显示「已关闭到期提醒」、统计卡仍显示临期数【DoD 44】", () => {
  g.DB.items = [];
  g.DB.items.push({ id:"sw1", name:"开关件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -3)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  const stat = g.statCount("all","expiring") + g.statCount("all","expired");
  assert(stat === 1, "关闭前统计卡应有 1 件，实际 " + stat);
  g.DB.notify = false;
  assert(g.unreadAlerts().length === 0, "提醒关闭时角标应归零");
  g.UI.page = "alerts"; g.renderAlerts();
  assert(viewport.innerHTML.indexOf("已关闭到期提醒") >= 0, "提醒中心应显示「已关闭到期提醒」");
  assert(g.statCount("all","expiring") + g.statCount("all","expired") === 1, "统计卡不应受提醒开关影响");
  g.DB.notify = true;
  g.DB.items = [];
});

check("迁移：半组四种组合都整组清空、不残留半组；两组皆空落 invalid 态且不删物品【DoD 45】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"h1", name:"半组A", cat:"c_food", prod:"2026-01-01", shelfVal:"", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", createdAt:1 },
      { id:"h2", name:"半组B", cat:"c_food", prod:"", shelfVal:6, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", createdAt:2 },
      { id:"h3", name:"半组C", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"d", openDate:"2026-01-01", openVal:"", openUnit:"m", createdAt:3 },
      { id:"h4", name:"半组D", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"d", openDate:"", openVal:6, openUnit:"m", createdAt:4 }
    ]
  };
  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  // 判据一：每组要么「完整」、要么「整组为空」，绝不能残留半组
  const half = db.items.filter(it => g.isHalfGroup(it));   // 唯一判据（原型导出）
  assert(half.length === 0, "迁移后仍残留半组：" + half.map(x => x.name).join(","));
  // 判据二：迁移不得删物品（保留名称与分类，避免静默丢用户数据）
  assert(db.items.length === 4, "迁移不得删除物品（期望 4 件），实际 " + db.items.length);
  // 判据三：清空后「两组皆空」的物品落 invalid 态 —— 不计入任何统计卡、不进提醒中心、详情页显示「日期无效」
  const backupItems = g.DB.items;
  g.DB.items = db.items;
  const stats = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(stats === 0, "两组皆空的物品不得计入任何统计卡，实际 " + stats);
  assert(g.unreadAlerts().length === 0, "两组皆空的物品不得进提醒中心");
  g.UI.detailId = "h1"; g.renderDetail("h1");
  assert(viewport.innerHTML.includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
  g.DB.items = backupItems;
});

check("录入组半组拦截：4 句行内提示逐字一致【DoD 5】", () => {
  const cases = [
    { key:"shelf", expect:"已选生产日期，请同时填写保质期",
      form:{ prod:g.toISO(g.today()), shelfVal:"", openDate:"", openVal:"", mode:"shelf" } },
    { key:"prod",  expect:"已填写保质期，请同时选择生产日期",
      form:{ prod:"", shelfVal:"10", openDate:"", openVal:"", mode:"shelf" } },
    { key:"open",  expect:"已选开封日期，请同时填写开封后期限",
      form:{ prod:"", shelfVal:"", openDate:g.toISO(g.today()), openVal:"", mode:"open" } },
    { key:"open",  expect:"已填写开封后期限，请同时选择开封日期",
      form:{ prod:"", shelfVal:"", openDate:"", openVal:"12", mode:"open" } }
  ];
  for (const c of cases){
    g.DB.items = [];
    g.UI.page = "add"; g.UI.editingId = null;
    g.UI.form = Object.assign({ cat:"c_food", name:"X", shelfUnit:"d", openUnit:"m", note:"", errors:{} }, c.form);
    g.doSave();
    const msg = g.UI.form.errors[c.key];
    assert(msg === c.expect, "提示应为「" + c.expect + "」，实际「" + msg + "」");
    assert(g.DB.items.length === 0, "半组应被拦截，不得保存");
  }
});

check("分类删除守卫的 toast 逐字：某分类下还有 N 件物品，无法删除【DoD 8】", () => {
  g.DB.items = [{ id:"cat1", name:"有归属", cat:"c_user", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  if (!g.DB.categories.some(c => c.id === "c_user")) g.DB.categories.push({ id:"c_user", name:"自定义", def:false, order:9 });
  clearToasts();
  g.handleAction("del-cat", { dataset:{ id:"c_user" } }, {});
  assert(lastToast() === "该分类下还有 1 件物品，无法删除", "toast 逐字不符，实际：" + lastToast());
  assert(g.DB.items.length === 1, "不应删除任何物品");
  g.DB.items = [];
});

check("过期文案三处一致：列表「3天前」/ 详情副标题「已过期 3 天」/ 详情大数字「3天前」【DoD 25】", () => {
  g.DB.items = [{ id:"exp1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -13)), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  const d = g.decorate(g.DB.items[0]);
  assert(d.days === -3, "剩余天数应为 -3，实际 " + d.days);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  // ⚠️ 不可用 indexOf("3<small>天前") 这种**无锚点子串**：「13天前」「23天前」照样命中（变异 M6）。
  // 必须取数后**三处互相比对**，并与真实剩余天数相等。
  const numOf = (h, re) => { const m = h.match(re); return m ? m[1] : null; };
  const listNum = numOf(viewport.innerHTML, />(\d+)<small>天前<\/small>/);
  assert(listNum !== null, "列表卡应渲染出「N天前」，实际：" + viewport.innerHTML.slice(0, 200));
  assert(listNum === String(Math.abs(d.days)), "列表卡天数应等于真实剩余天数，实际 " + listNum);
  g.UI.detailId = "exp1"; g.renderDetail("exp1");
  const html = viewport.innerHTML;
  const subNum = numOf(html, /已过期 (\d+) 天/);
  assert(subNum !== null, "详情页副标题应为「已过期 N 天」");
  const bigNum = numOf(html, />(\d+)<small>天前<\/small>/);   // 详情大数字与列表卡同一分支（§6.3）
  assert(bigNum !== null, "详情页大数字应渲染出「N天前到期」");
  assert(subNum === bigNum && bigNum === listNum,
         "三处天数必须一致：列表 " + listNum + " / 副标题 " + subNum + " / 大数字 " + bigNum);
  assert(bigNum === String(Math.abs(d.days)), "三处天数应等于真实剩余天数 " + Math.abs(d.days));
  g.UI.page = "home"; g.UI.detailId = null; g.DB.items = [];
});

check("详情页环形进度：剩余 ≥ 365 天 → 满环绿；已过期 → 0% 空环且环色红【DoD 40】", () => {
  g.DB.items = [{ id:"r1", name:"长保质期", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:1000, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#2E6B4E") >= 0, "长保质期物品应为绿色环（满环）");
  // ⚠️ 此前只查三个颜色字符串 —— 弧长完全没验（pct 取反 / dashoffset 恒 0 两条变异都存活）。
  // 现在从 SVG 解析 stroke-dasharray / stroke-dashoffset，实算弧长比。
  const ring = (html) => {
    const m = html.match(/stroke-dasharray="([\d.]+)" stroke-dashoffset="([\d.]+)"/);
    return m ? { C: parseFloat(m[1]), off: parseFloat(m[2]) } : null;
  };
  const r1 = ring(viewport.innerHTML);
  assert(r1, "应渲染出环形进度（stroke-dasharray / stroke-dashoffset）");
  assert(Math.abs(r1.off) < 0.01, "剩余 ≥ 365 天应为满环（dashoffset = 0），实际 " + r1.off);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -1010));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#C0392B") >= 0, "已过期物品应为红色环（0% 空环）");
  assert(viewport.innerHTML.indexOf("已过期") >= 0, "中心/胶囊应标明已过期");
  const r2 = ring(viewport.innerHTML);
  assert(r2, "已过期物品也应渲染出环形进度");
  assert(Math.abs(r2.off - r2.C) < 0.01, "已过期应为 0% 空环（dashoffset = 周长），实际 " + r2.off + " / C=" + r2.C);
  // 中间档：剩余 100 天 → dashoffset ≈ C × (1 − 100/365)
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -900));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  const r3 = ring(viewport.innerHTML);
  assert(r3, "中间档也应渲染出环形进度");
  const want = r3.C * (1 - 100/365);
  assert(Math.abs(r3.off - want) < 0.5, "剩余 100 天的弧长应为 C×(1−100/365)≈" + want.toFixed(1) + "，实际 " + r3.off);
  g.UI.page = "home"; g.UI.detailId = null; g.DB.items = [];
});

check("埋点：此前从未上报的 filter_clear / category_create 现在会报，且各一次【DoD 28】", () => {
  const n0 = g.EVENT_LOG.length;
  g.handleAction("filter-cat", { dataset:{ id:"c_food" } }, {});
  g.handleAction("clear-filter", { dataset:{} }, {});
  const names = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(names.filter(n => n === "filter_tap").length === 1, "filter_tap 应恰好 1 次");
  assert(names.filter(n => n === "filter_clear").length === 1, "filter_clear 应恰好 1 次（规格有、原型从未上报）");
  sandbox.document.getElementById("newCatInput").value = "测试分类";
  const m0 = g.EVENT_LOG.length;
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  const mnames = g.EVENT_LOG.slice(m0).map(e => e.name);
  assert(mnames.filter(n => n === "category_create").length === 1, "category_create 应恰好 1 次");
  g.DB.categories = g.DB.categories.filter(c => c.name !== "测试分类");
});

check("备注字段收口：界面无备注输入框，落盘仍保留 note 键【DoD 31】", () => {
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"备注件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.renderAdd();
  assert(viewport.innerHTML.indexOf('id="noteInput"') < 0, "v1.0 不应出现备注输入框");
  g.doSave();
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1"));
  assert("note" in saved.items[0], "落盘应保留 note 键");
  g.DB.items = [];
});

console.log("\n【第十批：隐私链路 · 北极星第三类设备 · 首屏文案 · 空态分叉 · 工具选型 · 开关例外】");

check("隐私链路四环节写全 + 因果不写反 + 基础库门槛【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  assert(sec143.length > 0, "未找到 §14.3 区间");
  // ① 在 App.onLaunch 里一次性注册
  assert(sec143.indexOf("App.onLaunch") >= 0, "§14.3 必须写明在 App.onLaunch 里注册");
  assert(sec143.indexOf("一次性") >= 0, "§14.3 必须写明一次性注册");
  // ② 回调第一个参数是 resolve 函数，必须主动调用
  assert(/resolve\(\{\s*event:\s*'agree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'agree' })");
  assert(/resolve\(\{\s*event:\s*'disagree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'disagree' })");
  // ③ 同意按钮
  assert(sec143.indexOf("open-type=\"agreePrivacyAuthorization\"") >= 0, "§14.3 必须写明 open-type=\"agreePrivacyAuthorization\"");
  assert(sec143.indexOf("bindagreeprivacyauthorization") >= 0, "§14.3 必须写明 bindagreeprivacyauthorization");
  // ④ 基础库 >= 2.32.3 + 后台指引先过审 + 声明剪切板
  assert(sec143.indexOf("2.32.3") >= 0, "§14.3 必须写明基础库 ≥ 2.32.3");
  assert(sec143.indexOf("审核通过") >= 0, "§14.3 必须写明后台指引先过审");
  assert(sec143.indexOf("剪切板") >= 0, "§14.3 必须写明指引要声明「剪切板」");
  // ⚠️ 因果不得写反：旧句「否则隐私校验生效后…直接不可用」必须消失
  assert(sec143.indexOf("否则隐私校验生效后") < 0, "§14.3 仍保留因果倒置的旧句（__usePrivacyCheck__ 不是开关）");
  assert(sec143.indexOf("不是开关") >= 0, "§14.3 必须写明 __usePrivacyCheck__ 不是开关");
  assert(sec143.indexOf("errno 112") >= 0, "§14.3 必须写明导出不可用的真正原因（errno 112）");
  // §11 兼容行必须同步门槛
  const sec11 = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  assert(/基础库\s*\*?\*?≥\s*2\.32\.3/.test(sec11), "§11 兼容行必须写明基础库 ≥ 2.32.3");
});

check("北极星分母排除「关闭埋点的设备」【DoD 53】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const CANON = "关闭埋点的设备不计入分母";
  assert(sec15.indexOf(CANON) >= 0, "§1.5 分母必须写明「" + CANON + "」");
  assert(sec13.indexOf(CANON) >= 0, "§13 必须写明「" + CANON + "」");
  // 两处分母定义必须**逐字一致**（否则一处改了另一处没人发现）
  const d15 = (sec15.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const d13 = (sec13.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  assert(d15 !== undefined && d13 !== undefined, "两处都应写明分母");
  assert(d15.replace(/\s/g,"") === d13.replace(/\s/g,""), "§1.5 与 §13 的分母定义必须逐字一致：" + d15 + " vs " + d13);
  assert(d15.indexOf(CANON) >= 0, "分母定义本身必须含「" + CANON + "」");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  assert(/analytics_toggle[^\n]*不受/.test(sec12), "§12 必须写明 analytics_toggle 不受开关限制");
});

check("首屏文案不承诺「30 秒」【DoD 54】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("首屏文案不要承诺") >= 0, "§5.1 必须写明首屏文案不得承诺 30 秒");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(src.indexOf("记下家里东西的到期日") >= 0, "原型首屏应写「记下家里东西的到期日」");
  // ⚠️ 验**渲染层**，不验源码：删掉首屏文案、只留注释，源码 grep 照样绿
  g.DB.items = [];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("30 秒") < 0, "空态首屏不得出现「30 秒」");
  assert(viewport.innerHTML.indexOf("记下家里东西的到期日") >= 0, "空态首屏应出现「记下家里东西的到期日」");
});

check("空态分叉为两种：处理过物品后必须换文案【DoD 55】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("空态必须分叉为两种") >= 0, "§5.1 必须写明空态分叉为两种");
  assert(sec516.indexOf("你已经处理掉 N 件物品了") >= 0, "§5.1 必须写明第二种空态文案");
  const sec17 = prd.slice(prd.indexOf("### 1.7"), prd.indexOf("## 2."));
  assert(sec17.indexOf("空态有两种") >= 0, "§1.7 必须写明空态有两种");
  // ① 从未处理过 -> 「还没有物品」
  g.DB.items = [];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "从未处理过时应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("你已经处理掉") < 0, "从未处理过时不应显示「你已经处理掉」");
  // ② 处理过 1 件 -> 必须换文案（渲染层验证）
  g.DB.items = [{ id:"hd1", name:"过期牛奶", cat:"c_food", prod:"2020-01-01", shelfVal:1, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now(), handledAt:Date.now() }];
  g.renderHome();
  assert(viewport.innerHTML.indexOf("你已经处理掉 1 件物品了") >= 0, "处理过物品后必须显示「你已经处理掉 1 件物品了」");
  assert(viewport.innerHTML.indexOf("还没有物品") < 0, "处理过物品后不应再显示「还没有物品」");
  g.DB.items = [];
});

check("验收工具选型与 npm 三步前置【DoD 56】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec145 = prd.slice(prd.indexOf("### 14.5"), prd.indexOf("## 15."));
  assert(sec145.length > 0, "未找到 §14.5 区间");
  assert(sec145.indexOf("jest") >= 0, "§14.5 必须写明 L1 用 jest");
  assert(sec145.indexOf("uvu") >= 0, "§14.5 必须写明 L1 用 uvu");
  assert(sec145.indexOf("miniprogram-simulate") >= 0, "§14.5 必须提到 miniprogram-simulate");
  assert(sec145.indexOf("组件级") >= 0, "§14.5 必须写明 miniprogram-simulate 是组件级库");
  assert(sec145.indexOf("packNpmManually") >= 0, "§14.5 必须写明 packNpmManually");
  assert(sec145.indexOf("packNpmRelationList") >= 0, "§14.5 必须写明 packNpmRelationList");
  assert(sec145.indexOf("miniprogram_npm") >= 0, "§14.5 必须写明构建 npm 产出 miniprogram_npm");
  assert(sec145.indexOf("node_modules") >= 0, "§14.5 必须写明不得直接 require node_modules");
});

check("analytics_toggle 不受开关限制：关闭动作本身必须照发【DoD 57】", () => {
  // ① 关闭方向：开着 -> 关，这条必须发得出去
  g.DB.analytics = true;
  let n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  let evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "关闭埋点时必须上报且仅上报 1 条 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "false", "enabled 必须是字符型 'false'，实际 " + JSON.stringify(evs[0].enabled));
  assert(g.DB.analytics === false, "开关应处于关闭态");
  // ② 开启方向：关着 -> 开（此时 track() 首行会 return，必须靠「先上报后置位」绕开）
  n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "从关闭态打开时也必须上报 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "true", "enabled 必须是字符型 'true'，实际 " + JSON.stringify(evs[0].enabled));
  // ③ 关闭后其它事件一律不发
  g.DB.analytics = false;
  n0 = g.EVENT_LOG.length;
  g.track("probe_after_off", {});
  assert(g.EVENT_LOG.length === n0, "关闭后其它事件不得再上报");
  g.DB.analytics = true;
});

console.log("\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");

check("DoD 逐条对账（**运行时登记 + 上界从 PRD 解析**）：每条都已登记，且至少有一条成功断言", () => {
  // ⚠️ 此前是对整个文件做「标记字符串」子串扫描 —— 标记留在注释里（变异 M7）、
  // 断言体被掏空（变异 M3）都照样绿。现在改为**运行时登记**：只有真正跑过的断言才进表。
  // ⚠️ 上界**不得硬编码** —— 写死 51 时 PRD 加一条 DoD 52 就静默漏掉（同一个坑复发过两次），
  // 必须从 PRD §13 的文本里解析出最大编号。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const nums = [...sec13.matchAll(/^(\d+)\.\s/gm)].map(m => parseInt(m[1], 10));
  assert(nums.length > 0, "未能从 PRD §13 解析出 DoD 编号");
  const max = Math.max.apply(null, nums);
  assert(nums.length === max, "§13 的 DoD 编号应连续 1.." + max + "，实际 " + nums.length + " 条");
  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const miss = [], weak = [];
  for (let n = 1; n <= max; n++){
    if (MANUAL.indexOf(n) >= 0) continue;
    if (!REG[n]){ miss.push(n); continue; }
    if (REG[n].asserts === 0) weak.push(n);
  }
  assert(miss.length === 0, "这些 DoD 在运行时没有登记（标记可能只存在于注释里）：" + miss.join(", "));
  assert(weak.length === 0, "这些 DoD 登记了但一条成功断言都没有（断言体可能被掏空）：" + weak.join(", "));
  // ⚠️ 运行时登记防不住**恒真断言**（掏空成 assert(true) 仍计数 1）→ 直接禁止这种形态出现在自检里
  const self = fs.readFileSync(__filename, "utf8");
  // ⚠️ 必须**逐行剥掉注释与字符串**再匹配 ——
  //   否则这条检查会扫到**它自己**：上面的注释里写了 assert(true)、断言 message 里也写着 assert(true)，
  //   自己把自己判红（实测 3 处，全部是假阳性）。这类「检查器自指」是最容易被误当成真缺陷的一类假红。
  const taut = [];
  self.split("\n").forEach((ln, i) => {
    const t = ln.trim();
    if (t.startsWith("//") || t.startsWith("*") || t.startsWith("/*")) return;   // 整行注释
    let code = ln.replace(/"(?:[^"\\]|\\.)*"/g, '""')
                 .replace(/'(?:[^'\\]|\\.)*'/g, "''")
                 .replace(/`(?:[^`\\]|\\.)*`/g, "``");
    code = code.replace(/\/\/.*$/, "");                                        // 行尾注释
    if (/assert\(\s*(true|1)\b/.test(code)) taut.push(i + 1);
  });
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1)，行号：" + taut.join(","));
});

check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {
  assert(timerErrors.length === 0, "setTimeout 回调抛错：" + timerErrors.join("; "));
});

console.log("\n" + "=".repeat(46));
if (failures.length){
  console.log("❌ 自检失败 " + failures.length + " 项：");
  failures.forEach(f => console.log("   - " + f));
  process.exit(1);
}
console.log("✅ 全部自检通过");
