// 一次性排查：设置页开关类操作在写盘失败时是否谎报成功
// 复用 selfcheck 的抽脚本 + DOM stub 思路（简化版）
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, '..', 'prototype', 'index.html'), 'utf8');
const code = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]).pop();

const toasts = [];
function makeEl(tag){
  const el = { tagName:(tag||"div").toUpperCase(), children:[], dataset:{}, style:{}, _html:"", _text:"",
    classList:{_s:new Set(), add(c){this._s.add(c)}, remove(c){this._s.delete(c)}, contains(c){return this._s.has(c)}, toggle(c,f){f?this._s.add(c):this._s.delete(c)}},
    get innerHTML(){return this._html}, set innerHTML(v){this._html=String(v)},
    get textContent(){return this._text}, set textContent(v){this._text=String(v); toasts.push(String(v))},
    appendChild(c){this.children.push(c); return c}, removeChild(c){this.children=this.children.filter(x=>x!==c)},
    addEventListener(){}, removeEventListener(){}, focus(){}, click(){},
    querySelector(){return makeEl("div")}, querySelectorAll(){return []}, closest(){return null},
    getBoundingClientRect(){return {top:0,left:0,width:390,height:844}}, value:"", type:"", id:"", name:"" };
  return el;
}
const viewport = makeEl("div"), tabSlot = makeEl("div"), toastEl = makeEl("span"), modalEl = makeEl("div"), maskEl = makeEl("div");
const elCache = {};
const sandbox = {
  console, setTimeout, clearTimeout, setInterval: () => 0, clearInterval(){}, Math, Date, JSON, Object, Array, String, Number, Boolean, Error, RegExp, isNaN, parseInt, parseFloat,
  localStorage: { _d:{}, getItem(k){ return Object.prototype.hasOwnProperty.call(this._d,k) ? this._d[k] : null },
    setItem(k,v){ this._d[k]=String(v) }, removeItem(k){ delete this._d[k] } },
  document: { documentElement:{style:{setProperty(){},removeProperty(){}}},
    getElementById(id){ if(elCache[id]) return elCache[id];
      const known={viewport,"tabbar-slot":tabSlot,toast:toastEl,modal:modalEl,mask:maskEl};
      if(known[id]) return known[id]; elCache[id]=makeEl("div"); return elCache[id]; },
    createElement(t){ return makeEl(t) }, addEventListener(){},
    querySelector(){ return makeEl("div") }, querySelectorAll(){ return [] } },
  navigator:{ userAgent:"node" }, location:{ href:"http://localhost/" }
};
sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
sandbox.addEventListener = () => {};
sandbox.removeEventListener = () => {};
vm.createContext(sandbox);
vm.runInContext(code, sandbox, { filename:"proto.js" });
const g = sandbox.__APP__;

function probe(name, act){
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = (k,v) => { if (k === "shelf-life-manager-v1") throw new Error("QuotaExceededError"); return orig.call(sandbox.localStorage,k,v); };
  toasts.length = 0;
  g.DB.analytics = true;
  g.handleAction(act, { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  console.log(name.padEnd(18) + " toasts=[" + toasts.join(" | ") + "]  内存 DB.analytics=" + g.DB.analytics);
  // 再看落盘后的值
  const raw = sandbox.localStorage.getItem("shelf-life-manager-v1");
  let onDisk = "n/a";
  try { onDisk = JSON.parse(raw).analytics; } catch(e){}
  console.log("  ".padEnd(18) + " 落盘 analytics=" + onDisk + "   影子键=" + sandbox.localStorage.getItem("shelf-life-manager-v1_prefs"));
  return { toasts: toasts.slice(), onDisk };
}

console.log("=== 写盘失败时各开关的表现 ===");
probe("toggle-analytics", "toggle-analytics");
probe("toggle-dnd", "toggle-dnd");
probe("toggle-notify", "toggle-notify");
probe("threshold", "threshold");
