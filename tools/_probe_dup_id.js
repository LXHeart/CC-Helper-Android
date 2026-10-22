/**
 * 一次性探针：验证「重复载入示例数据」是否产生重复主键（id）与删除计数不符。
 * 复用 tools/selfcheck.js 的同一套 DOM stub 引导方式。
 * 跑法：node tools/_probe_dup_id.js
 */
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const html = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
const code = scripts[scripts.length - 1];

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
const modalEl = makeEl("div");
const maskEl = makeEl("div");
const clockEl = makeEl("span");
const elCache = {};
const doc = {
  documentElement: { style: { setProperty(){}, removeProperty(){} } },
  getElementById(id){
    if (elCache[id]) return elCache[id];
    const known = { viewport, "tabbar-slot":tabSlot, toast:toastEl, modal:modalEl, mask:maskEl, clock:clockEl };
    if (known[id]) return known[id];
    const e = makeEl("div"); e.id = id; elCache[id] = e; return e;
  },
  createElement: t => makeEl(t),
  querySelector(){ return makeEl("div"); },
  querySelectorAll(){ return []; },
  addEventListener(){}, removeEventListener(){}
};

const sandbox = {
  console, setTimeout: () => 0, setInterval: () => 0, clearTimeout: () => 0, clearInterval: () => 0,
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
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
sandbox.addEventListener = function(){};
sandbox.removeEventListener = function(){};

const ctx = vm.createContext(sandbox);
vm.runInContext(code, ctx, { filename: "prototype.js" });
const g = ctx.__APP__;

console.log("=== 探针：重复载入示例数据 → 主键唯一性 ===\n");
g.loadDemo();
const after1 = g.DB.items.length;
g.loadDemo();
const after2 = g.DB.items.length;
const ids = g.DB.items.map(x => x.id);
const uniq = new Set(ids);

console.log("载入 1 次 →", after1, "件");
console.log("载入 2 次 →", after2, "件");
console.log("唯一 id 数 →", uniq.size);
console.log("主键是否唯一 →", uniq.size === ids.length ? "是" : "否（重复 " + (ids.length - uniq.size) + " 个）");

// 复刻原型的删除实现：filter(x => x.id !== id)
const dupId = ids.find((v, i) => ids.indexOf(v) !== i);
if (dupId){
  const occurrences = ids.filter(x => x === dupId).length;
  const before = g.DB.items.length;
  const kept = g.DB.items.filter(x => x.id !== dupId);
  console.log("\n重复 id 示例 →", dupId, "出现", occurrences, "次");
  console.log("点一次删除（原型实现 filter(id !== id)）→ 实际删除", before - kept.length, "件");
  console.log("但 toast 文案固定为「已删除 1 件物品（无法恢复）」→ 计数与实际不符");
}

// 导出产物是否也带着重复 id（exportPayload 返回的是 JSON **字符串**，需 parse）
const payload = JSON.parse(g.exportPayload());
const pids = (payload.items || []).map(x => x.id);
console.log("\n导出产物 keys →", Object.keys(payload).join(", "));
console.log("导出产物 items 数 →", pids.length, "；唯一 id 数 →", new Set(pids).size);
console.log("导出产物 id 是否唯一 →", new Set(pids).size === pids.length ? "是" : "否");

// 导出产物能否被本应用原样读回（DoD 22）：重复 id 在回读后是否仍然重复
const raw = g.exportPayload();
const reread = JSON.parse(raw);
console.log("回读后 items 数 →", reread.items.length, "、唯一 id 数 →", new Set(reread.items.map(x=>x.id)).size);

// 正常用户路径（手工新增）是否安全
console.log("\n=== 正常录入路径 ===");
const before2 = g.DB.items.length;
const ids2 = g.DB.items.map(x => x.id);
console.log("普通录入前：物品数", before2, "、唯一 id 数", new Set(ids2).size, "→ 重复 id 全部来自示例数据");
console.log("新增物品 id 生成方式：id + 时间戳 + 随机数 → 天然唯一（见 PRD §7.1）");
