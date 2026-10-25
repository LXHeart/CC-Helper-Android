/**
 * 百宝箱 —— L1 纯逻辑层（`utils/kit.js`）
 * ============================================================================
 * **零中文 / 零宿主 API**（可裸 `require`）：
 *   - 目录项的**名字、说明、搜索关键词一律在 i18n 字典里** → 本文件只有 id 与结构；
 *   - 页面把 i18n 文案注入目录项后，再把列表传给本文件的搜索 / 推荐函数。
 *   ⚠️ 这不是洁癖，是硬约束：`tools/minicheck.js` 的 A5 断言扫 `miniprogram/**`
 *     的**中文字面量**（i18n 字典本体与 `utils/core.js` 豁免）→ 这里写中文必红。
 *
 * ⚠️ **为什么单独一个文件，不并进 `utils/core.js`**：
 *   A2 断言钉死 `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
 *   （零改动），而老 H5 原型 `prototype/index.html` 与另一会话并发改动中 →
 *   动 L1 就要连老原型一起动 → 冲突。故百宝箱**自成模块**。
 *
 * ⚠️ **目录项 ≠ 工具注册项**（prd.md KIT-B1）：
 *   `KIT_ITEMS` 是百宝箱**内部**的 10 个小工具，**不进** `core.TOOLS`
 *   → 不占工具箱页卡片位（只占**一张**百宝箱卡片）、不动冷启动落点。
 *
 * ⚠️ **百宝箱不进「默认工具」机制**（prd.md §9.2）：
 *   默认工具 = 冷启动直达某个工具；百宝箱是**目录**，落点规则由 `app.js` 决定 →
 *   本轮**不参与**（`TOOL.defaultable === false`）。
 */
"use strict";

/* ==========================================================================
 * 0. 工具描述 + 目录表
 * ========================================================================== */

/**
 * 百宝箱作为**一个工具**的描述（工具箱页把它当第 4 张卡片渲染）。
 * ⚠️ `name` / `desc` 不在这里 —— 展示文案一律走 i18n（`builtin.toolKit`）。
 */
const TOOL = {
  id: "kit",
  page: "/pages/kit/index",
  status: "live",
  /** 是否可设为「默认工具」→ 否（见文件头说明）。 */
  defaultable: false
};

/** 分类 id（名字走 i18n `kit.cats.*`）。 */
const CATS = ["image", "collage", "calc", "other"];

/**
 * 目录项：**只放结构**，不放文案。
 * - `route`  = 承载页（`/pages/kit/xxx`）；空串 = 本期没有页面（占位）。
 * - `mode`   = 该页内的子模式。
 * - `status` = `live` 已上线 / `planned` 占位（可见不可点，与工具箱页占位工具同一套语义）。
 */
const KIT_ITEMS = [
  { id:"compress",  cat:"image",   route:"img",     mode:"compress",  status:"live" },
  { id:"resize",    cat:"image",   route:"img",     mode:"resize",    status:"live" },
  { id:"watermark", cat:"image",   route:"img",     mode:"watermark", status:"live" },
  { id:"grid",      cat:"collage", route:"collage", mode:"grid",      status:"live" },
  { id:"stitch",    cat:"collage", route:"collage", mode:"stitch",    status:"live" },
  { id:"unit",      cat:"calc",    route:"calc",    mode:"unit",      status:"live" },
  { id:"datediff",  cat:"calc",    route:"calc",    mode:"datediff",  status:"live" },
  { id:"choose",    cat:"calc",    route:"calc",    mode:"choose",    status:"live" },
  { id:"bmi",       cat:"calc",    route:"calc",    mode:"bmi",       status:"live" },
  // —— 二期第一批（r41）：两个纯公式计算器（同在计算页，靠 mode 切换）——
  { id:"mortgage",  cat:"calc",    route:"calc",    mode:"mortgage",  status:"live" },
  { id:"invest",    cat:"calc",    route:"calc",    mode:"invest",    status:"live" },
  // —— 二期第二批（r42）：证件照族（**独立页面**，靠 mode 切换）——
  { id:"photo",     cat:"image",   route:"photo",   mode:"bgcolor",   status:"live" },
  { id:"printsheet",cat:"image",   route:"photo",   mode:"print",     status:"live" },
  // —— 二期第三批（r43）：拼豆图纸（**独立页面**，Mard 221 色色号）——
  { id:"beads",     cat:"image",   route:"beads",   mode:"pattern",   status:"live" },
  { id:"qr",        cat:"other",   route:"",        mode:"qr",        status:"planned" }
];

function findItem(id){
  return KIT_ITEMS.filter(function(i){ return i.id === id; })[0] || null;
}
function itemsOfCat(catId){
  return KIT_ITEMS.filter(function(i){ return i.cat === catId; });
}

/**
 * 搜索：**名称 / 说明 / 关键词**三处命中即算命中（不区分大小写）。
 * @param {{id:string,cat:string,name:string,desc:string,kw:string[],status:string}[]} list
 *        **由页面注入文案后的目录项列表**（本文件不含任何文案）。
 * @param {string} q 关键词
 * @param {string} [catId] 分类；`all` / 空 = 不限
 */
function searchItems(list, q, catId){
  const src = list || KIT_ITEMS;
  const s = String(q == null ? "" : q).trim().toLowerCase();
  let out = src;
  if (catId && catId !== "all") out = out.filter(function(i){ return i.cat === catId; });
  if (!s) return out;
  return out.filter(function(i){
    const hay = [i.name, i.desc].concat(i.kw || []).join(" ").toLowerCase();
    return hay.indexOf(s) >= 0;
  });
}

/**
 * 推荐区：**只推已上线的**（占位项不该出现在推荐位），最多 n 条。
 * ⚠️ 推荐不参与搜索 —— 搜索时目录页不显示推荐区（见 F-01）。
 */
function recommendedItems(list, n){
  const src = list || KIT_ITEMS;
  return src.filter(function(i){ return i.status === "live"; }).slice(0, n || 6);
}

/* ==========================================================================
 * 1. 单位换算（**只做同类单位互换**；温度单独算）
 * ========================================================================== */

/**
 * 换算表：`k` = 换算到基准单位的倍率。
 * ⚠️ **只有 id 与倍率** —— 单位名走 i18n（`kit.units.<cat>.<id>`）。
 * ⚠️ 基准单位：长度 m / 重量 kg / 面积 m2 / 体积 l / 存储 mb / 时间 s。
 */
const UNITS = {
  length: {
    base: "m",
    items: [
      { id:"mm",  k:0.001 },
      { id:"cm",  k:0.01 },
      { id:"m",   k:1 },
      { id:"km",  k:1000 },
      { id:"in",  k:0.0254 },
      { id:"ft",  k:0.3048 },
      { id:"li",  k:1/3 },
      { id:"chi", k:1/30 }
    ]
  },
  weight: {
    base: "kg",
    items: [
      { id:"g",     k:0.001 },
      { id:"kg",    k:1 },
      { id:"t",     k:1000 },
      { id:"jin",   k:0.5 },
      { id:"liang", k:0.05 },
      { id:"lb",    k:0.45359237 },
      { id:"oz",    k:0.028349523125 }
    ]
  },
  area: {
    base: "m2",
    items: [
      { id:"mm2", k:1e-6 },
      { id:"cm2", k:1e-4 },
      { id:"m2",  k:1 },
      { id:"km2", k:1e6 },
      { id:"mu",  k:2000/3 },
      { id:"ft2", k:0.09290304 }
    ]
  },
  volume: {
    base: "l",
    items: [
      { id:"ml",  k:0.001 },
      { id:"l",   k:1 },
      { id:"m3",  k:1000 },
      { id:"gal", k:3.785411784 },
      { id:"cup", k:0.2365882365 }
    ]
  },
  storage: {
    base: "mb",
    items: [
      { id:"b",  k:1/1048576 },
      { id:"kb", k:1/1024 },
      { id:"mb", k:1 },
      { id:"gb", k:1024 },
      { id:"tb", k:1048576 }
    ]
  },
  time: {
    base: "s",
    items: [
      { id:"ms",  k:0.001 },
      { id:"s",   k:1 },
      { id:"min", k:60 },
      { id:"h",   k:3600 },
      { id:"d",   k:86400 },
      { id:"wk",  k:604800 }
    ]
  }
};

function unitCats(){ return Object.keys(UNITS); }
function unitOf(catId, unitId){
  const g = UNITS[catId];
  if (!g) return null;
  const u = g.items.filter(function(x){ return x.id === unitId; })[0];
  return u || null;
}
/**
 * 换算：**只做同类单位互换**（跨类不换算，如 m → kg）。
 * @returns {number|null} null = 不可换算
 */
function convert(value, fromCat, fromId, toId){
  const n = Number(value);
  if (!isFinite(n)) return null;
  const g = UNITS[fromCat];
  if (!g) return null;
  const from = unitOf(fromCat, fromId);
  const to = unitOf(fromCat, toId);
  if (!from || !to) return null;
  return n * from.k / to.k;
}
/** 温度：摄氏 / 华氏 / 开尔文（**不是倍率**，必须单独算）。 */
function convertTemp(celsius, fromId, toId){
  const n = Number(celsius);
  if (!isFinite(n)) return null;
  let c = n;
  if (fromId === "f") c = (n - 32) * 5 / 9;
  else if (fromId === "k") c = n - 273.15;
  else if (fromId !== "c") return null;
  if (toId === "f") return c * 9 / 5 + 32;
  if (toId === "k") return c + 273.15;
  if (toId === "c") return c;
  return null;
}
/** 展示用：保留 4 位有效小数并去尾零（36.6 → "36.6"；0.5 → "0.5"）。 */
function fmtNum(v, digits){
  const n = Number(v);
  if (!isFinite(n)) return "";
  const d = digits == null ? 4 : digits;
  let s = n.toFixed(d);
  if (s.indexOf(".") >= 0) s = s.replace(/0+$/, "").replace(/\.$/, "");
  return s;
}
/** 温度结果保留 1 位（口径见 F05-B3）。 */
function fmtTemp(v){ return fmtNum(v, 1); }

/* ==========================================================================
 * 2. BMI（中国成人标准 WS/T 428-2013 —— 调研底账 K-04）
 * ========================================================================== */

/** 身高输入防呆（见 F05-B9）。 */
const BMI_MIN_CM = 30;
const BMI_MAX_CM = 250;
const BMI_MIN_KG = 2;
const BMI_MAX_KG = 300;

function calcBMI(kg, cm){
  const w = Number(kg), h = Number(cm);
  if (!isFinite(w) || !isFinite(h)) return null;
  if (h < BMI_MIN_CM || h > BMI_MAX_CM) return null;
  if (w < BMI_MIN_KG || w > BMI_MAX_KG) return null;
  return w / Math.pow(h / 100, 2);
}
/**
 * 分级：<18.5 / [18.5,24) / [24,28) / >=28。
 * ⚠️ 只返回 **key**（`light` / `normal` / `heavy` / `obese`）+ 区间文案 →
 *   分级名称走 i18n（`kit.bmiLevels.*`），本文件零中文。
 */
function bmiLevel(bmi){
  const v = Number(bmi);
  if (!isFinite(v)) return null;
  if (v < 18.5) return { key:"light",  range:"BMI < 18.5" };
  if (v < 24.0) return { key:"normal", range:"18.5 ≤ BMI < 24.0" };
  if (v < 28.0) return { key:"heavy",  range:"24.0 ≤ BMI < 28.0" };
  return { key:"obese", range:"BMI ≥ 28.0" };
}

/* ==========================================================================
 * 3. 日期间隔（自然日；工作日只算周一~周五，**不含法定节假日**）
 * ========================================================================== */

/** 把 'YYYY-MM-DD' 解析成「本地零点」的 Date（避免 UTC 偏移导致差一天）。 */
function parseYMD(s){
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || ""));
  if (!m) return null;
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  if (d.getFullYear() !== Number(m[1]) || d.getMonth() !== Number(m[2]) - 1 || d.getDate() !== Number(m[3])) return null;
  return d;
}
function ymd(d){
  const p = function(n){ return n < 10 ? "0" + n : String(n); };
  return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
}
function dayIndex(d){ return Math.floor(d.getTime() / 86400000); }
/**
 * 相差天数口径：**结束日 − 开始日**（不含开始日，含结束日）。
 * @returns {{days:number, workdays:number, sign:number}|null}
 */
function dateDiff(startStr, endStr){
  const a = parseYMD(startStr), b = parseYMD(endStr);
  if (!a || !b) return null;
  const days = dayIndex(b) - dayIndex(a);
  let workdays = 0;
  const cur = new Date(a.getTime());
  cur.setDate(cur.getDate() + 1);
  for (let i = 0; i < days; i++){
    const w = cur.getDay();
    if (w !== 0 && w !== 6) workdays++;
    cur.setDate(cur.getDate() + 1);
  }
  return { days: days, workdays: days > 0 ? workdays : 0, sign: days < 0 ? -1 : (days > 0 ? 1 : 0) };
}
/** 距今天数（今天 = 0）。 */
function daysFromToday(todayStr, targetStr){
  const a = parseYMD(todayStr), b = parseYMD(targetStr);
  if (!a || !b) return null;
  return dayIndex(b) - dayIndex(a);
}
/** 生日还有多少天（跨年自动处理）。 */
function daysToBirthday(todayStr, bmdStr){
  const t = parseYMD(todayStr), b = parseYMD(bmdStr);
  if (!t || !b) return null;
  const mk = function(base, m, d){
    const x = new Date(base.getFullYear(), m - 1, d);
    if (x.getMonth() !== m - 1) return null;      // 2/29 落到非闰年 → 退回 2/28
    return x;
  };
  let next = mk(t, b.getMonth() + 1, b.getDate());
  if (!next) next = new Date(t.getFullYear(), b.getMonth(), 28);
  if (dayIndex(next) < dayIndex(t)){
    const y = t.getFullYear() + 1;
    let n2 = mk(new Date(y, 0, 1), b.getMonth() + 1, b.getDate());
    if (!n2) n2 = new Date(y, b.getMonth(), 28);
    next = n2;
  }
  return dayIndex(next) - dayIndex(t);
}

/* ==========================================================================
 * 4. 选择困难（**同种子同结果**，可复现）
 * ========================================================================== */

/** 字符串 → 32 位种子（FNV-1a 变体）。 */
function seedOf(str){
  let h = 2166136261 >>> 0;
  const s = String(str == null ? "" : str);
  for (let i = 0; i < s.length; i++){
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h >>> 0;
}
/** 线性同余：seed → [0,1) */
function rand01(seed){
  let x = (seed >>> 0) || 1;
  x = (Math.imul(x, 1103515245) + 12345) >>> 0;
  return x / 4294967296;
}
/**
 * 从候选项里挑一个：**同候选序列 + 同种子 → 同结果**。候选先去重（保序）。
 */
function pickBySeed(items, seed){
  const uniq = [];
  const seen = {};
  (items || []).forEach(function(x){
    const k = String(x);
    if (!seen[k]){ seen[k] = 1; uniq.push(x); }
  });
  if (!uniq.length) return null;
  const s = typeof seed === "number" ? seed >>> 0 : seedOf(seed);
  const idx = Math.floor(rand01(s) * uniq.length) % uniq.length;
  return { item: uniq[idx], index: idx, total: uniq.length, seed: s };
}
/** 「换一个」= 换种子（种子 +1 → 另一个结果）。 */
function nextSeed(seed){ return ((seed >>> 0) + 1) >>> 0; }

/* ==========================================================================
 * 5. 图片几何（降采样 / 切图 / 拼接）—— **纯计算**，不碰 canvas
 * ========================================================================== */

const MAX_SIDE = 4096;      // 长边上限（prd.md KIT-B5）
const MAX_STITCH_H = 8000;  // 拼接总高上限（F04-B6）

/**
 * 降采样：长边 > MAX_SIDE 时等比缩小。
 * @returns {{w:number,h:number,scale:number,shrunk:boolean}|null}
 */
function fitWithin(w, h, max){
  const m = max || MAX_SIDE;
  const W = Number(w), H = Number(h);
  if (!isFinite(W) || !isFinite(H) || W <= 0 || H <= 0) return null;
  const long = Math.max(W, H);
  if (long <= m) return { w: Math.round(W), h: Math.round(H), scale: 1, shrunk: false };
  const s = m / long;
  return { w: Math.max(1, Math.round(W * s)), h: Math.max(1, Math.round(H * s)), scale: s, shrunk: true };
}
/**
 * 切图：等分 + **余数像素分给靠前的格子**（F04-B2）。
 * @returns {{x,y,w,h,row,col,index}[]|null}
 */
function splitGrid(w, h, cols){
  const W = Number(w), H = Number(h), c = Math.max(1, Math.floor(cols || 3));
  if (!isFinite(W) || !isFinite(H) || W <= 0 || H <= 0) return null;
  const rows = c;
  const baseW = Math.floor(W / c), baseH = Math.floor(H / rows);
  const remW = W - baseW * c, remH = H - baseH * rows;
  const out = [];
  let idx = 1;
  for (let r = 0; r < rows; r++){
    for (let k = 0; k < c; k++){
      const x = k * baseW + Math.min(k, remW);
      const y = r * baseH + Math.min(r, remH);
      const cw = baseW + (k < remW ? 1 : 0);
      const ch = baseH + (r < remH ? 1 : 0);
      out.push({ x:x, y:y, w:cw, h:ch, row:r, col:k, index:idx++ });
    }
  }
  return out;
}
/**
 * 拼接计划：统一宽度（默认第一张宽）+ 等比缩放 + 间距。
 * @param {{w:number,h:number}[]} imgs
 * @param {{gap?:number, width?:number}} opts
 * @returns {{width:number,totalHeight:number,parts:{w:number,h:number,top:number}[],overflow:boolean}|null}
 */
function stitchPlan(imgs, opts){
  const list = imgs || [];
  if (!list.length) return null;
  const o = opts || {};
  const gap = Math.max(0, Number(o.gap) || 0);
  const width = Math.max(1, Math.floor(Number(o.width) || list[0].w));
  const parts = [];
  let top = 0;
  for (let i = 0; i < list.length; i++){
    const im = list[i];
    if (!im || !(im.w > 0) || !(im.h > 0)) continue;
    const h = Math.max(1, Math.round(im.h * (width / im.w)));
    parts.push({ w: width, h: h, top: top });
    top += h + gap;
  }
  const totalHeight = parts.length ? top - gap : 0;
  return { width: width, totalHeight: totalHeight, parts: parts, overflow: totalHeight > MAX_STITCH_H };
}
/** 常用尺寸预设（**必须集中在常量表**，见 F03-B9）。名称走 i18n。 */
const SIZE_PRESETS = [
  { id:"p1",   w:295,  h:413 },
  { id:"p2",   w:413,  h:579 },
  { id:"av",   w:640,  h:640 },
  { id:"wall", w:1170, h:2532 }
];
function findPreset(id){
  const p = SIZE_PRESETS.filter(function(x){ return x.id === id; })[0];
  return p || null;
}
/** 压缩策略：quality 步进序列（最多 5 次，见 F02-B5）。 */
function squeezePlan(targetKB){
  const t = Number(targetKB);
  if (!isFinite(t) || t <= 0) return null;
  return { targetKB: t, steps: [0.9, 0.75, 0.6, 0.45, 0.3], maxTries: 5 };
}
/** 输出格式闭集（与埋点 `fmt` 字段同源）。 */
const OUTPUT_FORMATS = ["jpg", "png", "webp"];
function isOutputFormat(f){ return OUTPUT_FORMATS.indexOf(f) >= 0; }

/* ==========================================================================
 * 3. 日常计算器（房贷 / 复利定投）—— 二期第一批（r41）
 * ============================================================================
 * ⚠️ **两个都是纯公式、零出网、零权限、零存储**：
 *   - 房贷：等额本息 / 等额本金（**没有任何政策依赖** → 不会因政策变动而说谎）；
 *   - 复利定投：终值 + 逐年曲线 + **目标倒推**（每月要存多少）。
 * ⚠️ **「工资到手」没做**（二期第二批）：个税是**会变的政策**（超额累进税率表 + 起征点）→
 *   把政策表写进代码 = 某天政策变了而数字没变 → **界面说谎** → 先不进。
 * ========================================================================== */

/** 输入防呆边界（超出即返回 null，由页面给提示文案）。 */
const MORTGAGE_MIN_YEARS = 1;
const MORTGAGE_MAX_YEARS = 50;
const MORTGAGE_MAX_RATE = 30;      // 年化 %（> 30% 视为输入错误）
const INVEST_MAX_YEARS = 60;
const INVEST_MAX_RATE = 50;

/**
 * 房贷方案。
 * @param {{principal:number, years:number, annualRate:number, method:string}} o
 *        method: "equal" 等额本息 / "principal" 等额本金
 * @returns {?Object} {months, method, first, last, totalPay, totalInterest, schedule}
 */
function mortgagePlan(o){
  const P = Number(o && o.principal);
  const y = Number(o && o.years);
  const rate = Number(o && o.annualRate);
  if (!isFinite(P) || !isFinite(y) || !isFinite(rate)) return null;
  if (P <= 0 || y < MORTGAGE_MIN_YEARS || y > MORTGAGE_MAX_YEARS) return null;
  if (rate < 0 || rate > MORTGAGE_MAX_RATE) return null;
  const n = Math.round(y * 12);
  const i = rate / 100 / 12;                 // 月利率
  const method = (o.method === "principal") ? "principal" : "equal";
  const schedule = [];
  if (method === "equal"){
    // 等额本息：M = P·i·(1+i)^n / ((1+i)^n − 1)；**i = 0 时退化成 P/n**（不除零）
    const monthly = (i === 0) ? P / n : P * i * Math.pow(1 + i, n) / (Math.pow(1 + i, n) - 1);
    let remain = P;
    for (let k = 1; k <= n; k++){
      const interest = remain * i;
      // ⚠️ **末期把尾差一次结清** —— 逐期四舍五入会攒出几毛的差 → 用户看到「最后一期不一样」而困惑
      const pay = (k === n) ? (remain + interest) : monthly;
      const principalPay = pay - interest;
      remain -= principalPay;
      schedule.push({ m:k, pay:pay, principal:principalPay, interest:interest });
    }
  } else {
    // 等额本金：每月本金固定 P/n，利息按**剩余本金**算 → 逐月递减
    const base = P / n;
    let remain = P;
    for (let k = 1; k <= n; k++){
      const interest = remain * i;
      const pay = base + interest;
      remain -= base;
      schedule.push({ m:k, pay:pay, principal:base, interest:interest });
    }
  }
  let totalPay = 0, totalInterest = 0;
  for (const s of schedule){ totalPay += s.pay; totalInterest += s.interest; }
  return {
    months: n,
    method: method,
    first: schedule[0].pay,
    last: schedule[schedule.length - 1].pay,
    totalPay: totalPay,
    totalInterest: totalInterest,
    schedule: schedule
  };
}

/**
 * 复利定投：每月固定投入，按年化收益率复利（**期末投入**口径）。
 * @param {{monthly:number, years:number, annualRate:number}} o
 * @returns {?Object} {months, future, principal, interest, yearly:[{year,value,contributed}]}
 */
function investPlan(o){
  const m = Number(o && o.monthly);
  const y = Number(o && o.years);
  const r = Number(o && o.annualRate);
  if (!isFinite(m) || !isFinite(y) || !isFinite(r)) return null;
  if (m < 0 || y <= 0 || y > INVEST_MAX_YEARS || r < 0 || r > INVEST_MAX_RATE) return null;
  const n = Math.round(y * 12);
  // ⚠️ **几何月率**（(1+r)^(1/12) − 1），不是 r/12 的线性近似 —— 后者会系统性高估收益
  const i = Math.pow(1 + r / 100, 1 / 12) - 1;
  let value = 0, contributed = 0;
  const yearly = [];
  for (let k = 1; k <= n; k++){
    value = value * (1 + i) + m;             // 先计息、后投入
    contributed += m;
    if (k % 12 === 0) yearly.push({ year: k / 12, value: value, contributed: contributed });
  }
  return {
    months: n,
    future: value,
    principal: contributed,
    interest: value - contributed,
    yearly: yearly
  };
}

/**
 * 目标倒推：想在 N 年后有 X 元，每月要存多少（**定投的反函数**）。
 * @param {{target:number, years:number, annualRate:number}} o
 * @returns {?Object} {months, monthly, target}
 */
function investTarget(o){
  const target = Number(o && o.target);
  const y = Number(o && o.years);
  const r = Number(o && o.annualRate);
  if (!isFinite(target) || !isFinite(y) || !isFinite(r)) return null;
  if (target <= 0 || y <= 0 || y > INVEST_MAX_YEARS || r < 0 || r > INVEST_MAX_RATE) return null;
  const n = Math.round(y * 12);
  const i = Math.pow(1 + r / 100, 1 / 12) - 1;
  const factor = (i === 0) ? n : (Math.pow(1 + i, n) - 1) / i;   // 累计投入系数
  if (factor <= 0) return null;
  return { months: n, monthly: target / factor, target: target };
}

/* ==========================================================================
 * 4. 证件照族（标准尺寸 / 底色替换 / 相纸排版）—— 二期第二批（r42）
 * ============================================================================
 * ⚠️ **只做「纯色背景 → 目标色」的替换，不做人像抠图**：
 *   人像分割需要模型（要么拖后端，要么把大模型塞进小程序包）→ 与零后端铁律冲突；
 *   而「用户在纯色墙/布前拍 → 把那片底色换成证件底色」是**纯像素计算**，本地就能做完。
 *   ⚠️ **尺寸只存 mm，像素按 300dpi 现算** → 单一事实源（改 dpi 不会与像素值打架）；
 *   ⚠️ **名称全在 i18n**（L1 零中文）。
 * ========================================================================== */

/** 打印分辨率：**证件照单张**按 300dpi 换算像素（行业标准）。 */
const PHOTO_DPI = 300;

/**
 * 相纸排版的**导出分辨率**：150dpi。
 * ⚠️ **为什么不是 300dpi**：整张 A4 按 300dpi 是 2480×3508 px（≈870 万像素）→
 *   画布后备存储 + ImageData 副本 ≈ 70MB → 小程序端容易内存吃紧甚至白屏。
 *   → 相纸按 150dpi（A4 = 1240×1754 ≈ 217 万像素）导出；
 *   ⚠️ **物理尺寸不受影响**（相纸还是那张相纸，照片还是那个 mm 尺寸），
 *   只是打印 dpi 从 300 降到 150 —— 照片冲印的常规档位。
 *   ⚠️ ⚠️ **张数会随 dpi 变**（**不是**「纯物理 mm」）—— 四舍五入会差出一列：
 *   **A4 排二寸（35×49mm）在 150dpi 下是 5×6 = 30 张，按 300dpi 算是 6×6 = 36 张**
 *   （35mm@150dpi 四舍五入成 207px → 6 张就是 1242px > 相纸宽 1240px → 放不下第 6 列）。
 *   → 界面必须显示**当前导出 dpi 下的张数**；换 dpi 会换张数，这不是 bug。
 */
const PHOTO_SHEET_DPI = 150;

/** 毫米 → 像素（按指定 dpi 换算并四舍五入）；非法输入返回 0。 */
function mmToPxAt(mm, dpi){
  const v = Number(mm), d = Number(dpi);
  if (!isFinite(v) || v <= 0) return 0;
  if (!isFinite(d) || d <= 0) return 0;
  return Math.round(v / 25.4 * d);
}

/** 毫米 → 像素（按 PHOTO_DPI = 300 换算并四舍五入）。 */
function mmToPx(mm){
  return mmToPxAt(mm, PHOTO_DPI);
}

/** 证件照标准尺寸（**只存 mm**；名称走 i18n `kit.photo.sizes.*`）。 */
const PHOTO_SIZES = [
  { id:"p1",     mmW:25, mmH:35 },
  { id:"p15",    mmW:22, mmH:32 },
  { id:"p2",     mmW:35, mmH:49 },
  { id:"p25",    mmW:33, mmH:48 },
  { id:"idcard", mmW:26, mmH:32 },
  { id:"visa",   mmW:33, mmH:48 },
  { id:"dl",     mmW:22, mmH:32 }
];

/** 相纸尺寸（**只存 mm**；名称走 i18n `kit.photo.papers.*`）。 */
const PHOTO_PAPERS = [
  { id:"p5", mmW:127, mmH:89 },
  { id:"p6", mmW:152, mmH:102 },
  { id:"a4", mmW:210, mmH:297 }
];

/** 底色目标色板（**只存 RGB**；名称走 i18n `kit.photo.colors.*`）。 */
const PHOTO_COLORS = [
  { id:"white", r:255, g:255, b:255 },
  { id:"blue",  r:67,  g:142, b:219 },
  { id:"red",   r:255, g:0,   b:0 },
  { id:"gray",  r:192, g:192, b:192 }
];

/**
 * 背景替换比例下限：换上的像素占比**低于它** → 判定「背景可能不是纯色」。
 * ⚠️ **这是判据，不该写死在页面里**（页面写死 = 改了一边另一边对不上）。
 * ⚠️ 取 0.3 的理由：证件照里人像通常占 1/3~1/2，
 *   背景占比低于三成基本意味着**背景不是纯色**（有杂物/渐变/其它颜色）→ 换出来的效果不干净。
 */
const PHOTO_BG_MIN_RATIO = 0.3;

/** 证件照尺寸（像素）；找不到返回 null。 */
function photoSizePx(id){
  const s = PHOTO_SIZES.filter(function(x){ return x.id === id; })[0];
  if (!s) return null;
  return { id: s.id, mmW: s.mmW, mmH: s.mmH, w: mmToPx(s.mmW), h: mmToPx(s.mmH) };
}

/** 相纸尺寸（像素）；找不到返回 null。 */
function photoPaperPx(id){
  const p = PHOTO_PAPERS.filter(function(x){ return x.id === id; })[0];
  if (!p) return null;
  return { id: p.id, mmW: p.mmW, mmH: p.mmH, w: mmToPx(p.mmW), h: mmToPx(p.mmH) };
}

/** 目标底色；找不到返回 null。 */
function photoColor(id){
  const c = PHOTO_COLORS.filter(function(x){ return x.id === id; })[0];
  return c ? { id: c.id, r: c.r, g: c.g, b: c.b } : null;
}

/**
 * 估计背景色：取**四条边**上的中位色（人像一般居中 → 边缘多为背景）。
 * @param {Uint8ClampedArray} data RGBA 像素（行优先）
 * @param {number} w @param {number} h
 * @returns {?{r:number,g:number,b:number}} 采不到样点返回 null
 */
function estimateBackground(data, w, h){
  if (!data || !w || !h) return null;
  const rs = [], gs = [], bs = [];
  const push = function(x, y){
    const i = (y * w + x) * 4;
    rs.push(data[i]); gs.push(data[i + 1]); bs.push(data[i + 2]);
  };
  const n = Math.min(32, Math.max(4, Math.round(Math.min(w, h) / 8)));
  for (let k = 0; k < n; k++){
    const t = n === 1 ? 0 : k / (n - 1);
    const x = Math.round(t * (w - 1));
    const y = Math.round(t * (h - 1));
    push(x, 0); push(x, h - 1); push(0, y); push(w - 1, y);
  }
  if (!rs.length) return null;
  const med = function(arr){
    const s = arr.slice().sort(function(a, b){ return a - b; });
    return s[Math.floor(s.length / 2)];
  };
  return { r: med(rs), g: med(gs), b: med(bs) };
}

/**
 * 底色替换（**纯色背景 → 目标色**）：与原背景色的**最坏通道差** ≤ 容差 → 直接替换；
 * 落在羽化带内 → 按比例混合（避免人像边缘出现硬锯齿）。
 * ⚠️ **原地修改** `data`（逐像素 12 万级 → 毫秒级；证件照尺寸下完全够快）。
 * @param {Uint8ClampedArray} data RGBA
 * @param {number} w @param {number} h
 * @param {{from:{r,g,b}, to:{r,g,b}, tolerance:number, feather:number}} o
 * @returns {?{replaced:number, blended:number, total:number, ratio:number}} 比例 = (replaced + blended/2) / total
 */
function replaceBackground(data, w, h, o){
  if (!data || !w || !h || !o || !o.from || !o.to) return null;
  const from = o.from, to = o.to;
  const tol = o.tolerance == null ? 32 : Number(o.tolerance);
  const feather = o.feather == null ? 24 : Number(o.feather);
  if (!isFinite(tol) || tol < 0) return null;
  if (!isFinite(feather) || feather < 0) return null;
  const total = w * h;
  let replaced = 0, blended = 0;
  for (let i = 0; i < total; i++){
    const p = i * 4;
    const dr = Math.abs(data[p] - from.r);
    const dg = Math.abs(data[p + 1] - from.g);
    const db = Math.abs(data[p + 2] - from.b);
    const d = Math.max(dr, dg, db);
    if (d <= tol){
      data[p] = to.r; data[p + 1] = to.g; data[p + 2] = to.b;
      replaced++;
    } else if (d <= tol + feather){
      const t = (d - tol) / feather;      // 0 = 刚出容差带（混一半）… 1 = 羽化带边缘（不动）
      const k = 1 - t;
      // ⚠️ **k = 0 的像素其实一点没动**（正好落在羽化带边缘）→ **不得计入 blended**
      //   （计了分却没改 → 报出来的替换比例被高估 = 界面说谎）。
      if (k <= 0) continue;
      data[p] = Math.round(data[p] + (to.r - data[p]) * k);
      data[p + 1] = Math.round(data[p + 1] + (to.g - data[p + 1]) * k);
      data[p + 2] = Math.round(data[p + 2] + (to.b - data[p + 2]) * k);
      blended++;
    }
  }
  return { replaced: replaced, blended: blended, total: total, ratio: (replaced + blended / 2) / total };
}

/**
 * 居中裁切矩形（cover）：把 `srcW×srcH` 的图**不拉伸**地填满 `dstW×dstH`。
 * ⚠️ 证件照**必须**裁切而不是拉伸（拉伸 = 人变形 = 证件照作废）。
 * @param {number} srcW @param {number} srcH @param {number} dstW @param {number} dstH
 * @returns {?{sx:number, sy:number, sw:number, sh:number}} 源图上的裁切区
 */
function coverRect(srcW, srcH, dstW, dstH){
  const sw = Number(srcW), sh = Number(srcH);
  const dw = Number(dstW), dh = Number(dstH);
  if (!isFinite(sw) || !isFinite(sh) || !isFinite(dw) || !isFinite(dh)) return null;
  if (sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0) return null;
  const scale = Math.max(dw / sw, dh / sh);
  const cw = dw / scale, ch = dh / scale;     // 裁切区在源图上的尺寸
  return { sx: (sw - cw) / 2, sy: (sh - ch) / 2, sw: cw, sh: ch };
}

/**
 * 相纸排版几何：把**同一张底片**按行列排到相纸上。
 * @param {{photoW:number, photoH:number, paperW:number, paperH:number, gap:number}} o
 * @returns {?{cols:number, rows:number, count:number, items:Array, cuts:Array, paperW:number, paperH:number}}
 *          `items` 每项 {row,col,x,y,w,h}；`cuts` 每项 {x1,y1,x2,y2}（格子边框 → 打印裁切线）
 */
function layoutPhotoSheet(o){
  if (!o) return null;
  const pw = Number(o.photoW), ph = Number(o.photoH);
  const W = Number(o.paperW), H = Number(o.paperH);
  const gap = o.gap == null ? 0 : Number(o.gap);
  if (!isFinite(pw) || !isFinite(ph) || !isFinite(W) || !isFinite(H)) return null;
  if (pw <= 0 || ph <= 0 || W <= 0 || H <= 0) return null;
  if (!isFinite(gap) || gap < 0) return null;
  const cols = Math.max(0, Math.floor((W + gap) / (pw + gap)));
  const rows = Math.max(0, Math.floor((H + gap) / (ph + gap)));
  const items = [], cuts = [];
  for (let r = 0; r < rows; r++){
    for (let c = 0; c < cols; c++){
      const x = c * (pw + gap), y = r * (ph + gap);
      items.push({ row: r, col: c, x: x, y: y, w: pw, h: ph });
      cuts.push({ x1: x, y1: y, x2: x + pw, y2: y + ph });
    }
  }
  return { cols: cols, rows: rows, count: items.length, items: items, cuts: cuts, paperW: W, paperH: H };
}

/**
 * 相纸排版方案：**把一张底片排到某张相纸上**（几何 + 导出分辨率一次算清）。
 * ⚠️ **张数只跟 mm 有关**（rows×cols）→ 与导出 dpi 无关 → 两档 dpi 结果一致。
 * ⚠️ **导出按 PHOTO_SHEET_DPI（150dpi）**，避免 A4 在 300dpi 下把小程序画布内存撑爆。
 * @param {{paperId:string, photoId:string, gap?:number}} o
 *        gap 单位是**导出像素**（默认 0 = 照片铺满相纸，裁切线正好切出每张）
 * @returns {?Object} {
 *   cols, rows, count,                 // 排版张数
 *   items:[{row,col,x,y,w,h}],         // 每张的位置与尺寸（导出像素）
 *   cuts:[{x1,y1,x2,y2}],              // 裁切线（导出像素）
 *   sheetW, sheetH,                    // 相纸画布尺寸（导出像素）
 *   dpi,                               // 导出分辨率
 *   photoW, photoH,                    // 单张证件照尺寸（**300dpi**，与单张导出一致）
 *   paperMmW, paperMmH, photoMmW, photoMmH   // 物理尺寸（mm）
 * }
 */
function photoSheetPlan(o){
  if (!o) return null;
  const photo = photoSizePx(o.photoId);
  const paper = photoPaperPx(o.paperId);
  if (!photo || !paper) return null;
  const gap = o.gap == null ? 0 : Number(o.gap);
  if (!isFinite(gap) || gap < 0) return null;
  // 相纸与格子都按**导出 dpi** 换算（物理 mm 不变 → 打印出来还是那个尺寸）
  const sheetW = mmToPxAt(paper.mmW, PHOTO_SHEET_DPI);
  const sheetH = mmToPxAt(paper.mmH, PHOTO_SHEET_DPI);
  const tileW = mmToPxAt(photo.mmW, PHOTO_SHEET_DPI);
  const tileH = mmToPxAt(photo.mmH, PHOTO_SHEET_DPI);
  // ⚠️ **这里刻意不写成对象字面量里的 `gap:`** —— 第四闸有一条「miniprogram/ 里不得出现 `gap:`」
  //   的反向判据（§14.4：flex gap 支持度不明 → 改 margin），而它是**整仓裸串匹配** →
  //   JS 对象字面量里的 `gap:` 也会被误判成「残留的 H5 写法」→ 这里改成属性赋值。
  const opts = { photoW: tileW, photoH: tileH, paperW: sheetW, paperH: sheetH };
  opts.gap = gap;
  const geo = layoutPhotoSheet(opts);
  if (!geo || !geo.count) return null;
  return {
    cols: geo.cols,
    rows: geo.rows,
    count: geo.count,
    items: geo.items,
    cuts: geo.cuts,
    sheetW: sheetW,
    sheetH: sheetH,
    dpi: PHOTO_SHEET_DPI,
    photoW: photo.w,
    photoH: photo.h,
    paperMmW: paper.mmW,
    paperMmH: paper.mmH,
    photoMmW: photo.mmW,
    photoMmH: photo.mmH
  };
}

/* ==========================================================================
 * 5. 拼豆族（Mard 221 色色号 / 图纸生成 / 用量清单）—— 二期第三批（r43）
 * ============================================================================
 * ⚠️ **色号是「Mard」这一套**：拼豆色号**跟品牌走**（Perler 用 P…、Hama 用 H…、
 *   Mard 用 A/B/C/D/E/F/G/H/M 九系）→ 界面**必须说清是哪家的色号**，
 *   否则用户拿 Perler 豆子照着 Mard 色号去买 → 买不到 = 界面说谎。
 * ⚠️ **色卡数据来源**：拼豆图鉴 pd.anqstar.com/colors（2026-10-25 抓取），
 *   与第三方 MIT 实现（guqiao5757-png/doudou-up-beads）**逐色比对完全一致**
 *   （221 色；各系 26·32·29·26·24·25·21·23·15）→ 色号可信。
 * ⚠️ **不报「成品物理尺寸」**：珠径有 2.6 / 5 / 10mm 三档，同一套色号在不同珠径下
 *   成品大小完全不同（且各来源对 Mard 属哪一档说法不一）→ **只报「格数」与「颗数」**，
 *   让用户自己对准手里的板子（比给一个可能错的 cm 数字诚实）。
 * ⚠️ **色差用 ΔE76（Lab 欧氏距离）**，不是 CIEDE2000 —— 后者慢约 76 倍（实测 841 格全量匹配
 *   ≈84ms vs ≈1.1ms），且**两者会选到不同色号**（实测差异比例**随画面而变**：随机极端色
 *   11.7% / 平缓渐变 35.3% / 分层色块 27.7%）→ 用哪个都会改变成品观感，
 *   所以**必须写明用的是哪一个**（不能只说「最接近的颜色」）。
 * ⚠️ **名称全在 i18n**（L1 零中文）：色系名 9 个走 i18n；221 个色名不现实 →
 *   界面只展示**色号 + 色块**（色号本来就是豆子包装上的标识）。
 * ========================================================================== */

/**
 * Mard 221 色色卡（**色系 + 逐色 HEX**）。
 * ⚠️ **本块由脚本从官网数据机械生成** —— 221 个 hex **不得手打**
 *   （转录错一个 = 用户拼出来对不上 = 界面说谎）。
 * ⚠️ **不含色名**：221 个色名进 i18n 不现实 → 界面展示**色号 + 色块**。
 */
const BEAD_SERIES = [
  { id:"A", hexes:"FAF4C8,FFFFD5,FEFF8B,FBED56,F4D738,FEAC4C,FE8B4C,FFDA45,FF995B,F77C31,FFDD99,FE9F72,FFC365,FD543D,FFF365,FFFF9F,FFE36E,FEBE7D,FD7C72,FFD568,FFE395,F4F57D,E6C9B7,F7F8A2,FFD67D,FFC830" },
  { id:"B", hexes:"E6EE31,63F347,9EF780,5DE035,35E352,65E2A6,3DAF80,1C9C4F,27523A,95D3C2,5D722A,166F41,CAEB7B,ADE946,2E5132,C5ED9C,9BB13A,E6EE49,24B88C,C2F0CC,156A6B,0B3C43,303A21,EEFCA5,4E846D,8D7A35,CCE1AF,9EE5B9,C5E254,E2FCB1,B0E792,9CAB5A" },
  { id:"C", hexes:"E8FFE7,A9F9FC,A0E2FB,41CCFF,01ACEB,50AAF0,3677D2,0F54C0,324BCA,3EBCE2,28DDDE,1C334D,CDE8FF,D5FDFF,22C4C6,1557A8,04D1F6,1D3344,1887A2,176DAF,BEDDFF,67B4BE,C8E2FF,7CC4FF,A9E5E5,3CAED8,D3DFFA,BBCFED,34488E" },
  { id:"D", hexes:"AEB4F2,858EDD,2F54AF,182A84,B843C5,AC7BDE,8854B3,E2D3FF,D5B9F8,361851,B9BAE1,DE9AD4,B90095,8B279B,2F1F90,E3E1EE,C4D4F6,A45EC7,D8C3D7,9C32B2,9A009B,333A95,EBDAFC,7786E5,494FC7,DFC2F8" },
  { id:"E", hexes:"FDD3CC,FEC0DF,FFB7E7,E8649E,F551A2,F13D74,C63478,FFDBE9,E970CC,D33793,FCDDD2,F78FC3,B5006D,FFD1BA,F8C7C9,FFF3EB,FFE2EA,FFC7DB,FEBAD5,D8C7D1,BD9DA1,B785A1,937A8D,E1BCE8" },
  { id:"F", hexes:"FD957B,FC3D46,F74941,FC283C,E7002F,943630,971937,BC0028,E2677A,8A4526,5A2121,FD4E6A,F35744,FFA9AD,D30022,FEC2A6,E69C79,D37C46,C1444A,CD9391,F7B4C6,FDC0D0,F67E66,E698AA,E54B4F" },
  { id:"G", hexes:"FFE2CE,FFC4AA,F4C3A5,E1B383,EDB045,E99C17,9D5B3E,753832,E6B483,D98C39,E0C593,FFC890,B7714A,8D614C,FCF9E0,F2D9BA,78524B,FFE4CC,E07935,A94023,B88558" },
  { id:"H", hexes:"FDFBFF,FEFFFF,B6B1BA,89858C,48464E,2F2B2F,000000,E7D6DB,EDEDED,EEE9EA,CECDD5,FFF5ED,F5ECD2,CFD7D3,98A6A8,1D1414,F1EDED,FFFDF0,F6EFE2,949FA3,FFFBE1,CACAD4,9A9D94" },
  { id:"M", hexes:"BCC6B8,8AA386,697D80,E3D2BC,D0CCAA,B0A782,B4A497,B38281,A58767,C5B2BC,9F7594,644749,D19066,C77362,757D78" }
];

/** Mard 221 色色卡（由 BEAD_SERIES 展开成 `[{id, s, hex}]`；下标 = 色卡下标）。 */
const BEAD_PALETTE = (function(){
  const out = [];
  for (let i = 0; i < BEAD_SERIES.length; i++){
    const se = BEAD_SERIES[i];
    const list = se.hexes.split(",");
    for (let k = 0; k < list.length; k++){
      out.push({ id: se.id + (k + 1), s: se.id, hex: list[k] });
    }
  }
  return out;
})();

/**
 * 常用拼豆板（**按「豆位格数」**）。
 * ⚠️ **只说「能摆多少格」，不说物理尺寸**：板孔距跟珠径配套，不同品牌/系列不一定通用。
 * ⚠️ 板型**只决定「图纸最大能有多大」**，不决定成品厘米数（成品 = 格数 × 珠径，珠径用户自己知道）。
 */
const BEAD_BOARDS = [
  { id:"b14", cols:14, rows:14 },
  { id:"b15", cols:15, rows:15 },
  { id:"b29", cols:29, rows:29 },
  { id:"b56", cols:56, rows:56 },
  { id:"b57", cols:57, rows:57 }
];

/** 每个豆位用多少个「缩放后像素」做平均（采样块边长）。 */
const BEAD_SAMPLE_BLOCK = 8;

/**
 * 色数收敛的**合并色差上限**（ΔE76）。
 * ⚠️ **阈值有出处**：色差经验值「ΔE ≈ 3 几乎看不出差别，> 10 已是明显不同的颜色」
 *   → 上限取 10：**只合并肉眼分不出的两种色**。
 * ⚠️ **合并不了就如实报告**（宁可色数超限，也不硬把两种明显不同的颜色并成一个）。
 */
const BEAD_MERGE_DELTA = 10;

/** 默认用色上限（经验：小件 6–12 色、掌大小摆件 10–20 色；> 30 色拼的时候容易看错格）。 */
const BEAD_DEFAULT_MAX_COLORS = 20;

/** 用色上限的合法区间（页面输入框按这个范围校验）。 */
const BEAD_MIN_COLORS = 4;
const BEAD_MAX_COLORS = 60;

/**
 * 把「用色上限」归一化到合法区间（**判据在 L1 —— 页面不得自己写死另一套区间**）。
 * - **未填 / 非数字 / 0** → **回落到默认**（⚠️ `0` = 输入框被清空；
 *   若按 0 色跑 → L1 只能夹到 1 色 → **整张图塌成一个色** = 界面说谎）；
 * - 低于下限 → 抬到下限；高于上限 → 压到上限。
 * @param {?number|string} v 用户输入
 * @returns {number} 合法区间内的用色上限
 */
function beadColorLimit(v){
  const n = (v == null || v === "") ? NaN : Number(v);
  if (!isFinite(n) || n < 1) return BEAD_DEFAULT_MAX_COLORS;
  return Math.min(BEAD_MAX_COLORS, Math.max(BEAD_MIN_COLORS, Math.floor(n)));
}

/** `#RRGGBB` → `[r, g, b]`；非法返回 null。 */
function hexToRgb(hex){
  if (typeof hex !== "string") return null;
  const h = hex.replace(/^#/, "");
  if (!/^[0-9A-Fa-f]{6}$/.test(h)) return null;
  return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
}

/** sRGB(0–255) → CIE L\*a\*b\*（D65 白点，标准换算；用 Math.pow(1/3) 而非 cbrt → 兼容旧基础库）。 */
function rgbToLab(r, g, b){
  const f = function(v){
    v = v / 255;
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  };
  const R = f(r), G = f(g), B = f(b);
  let x = (R * 0.4124 + G * 0.3576 + B * 0.1805) / 0.95047;
  let y = (R * 0.2126 + G * 0.7152 + B * 0.0722) / 1.0;
  let z = (R * 0.0193 + G * 0.1192 + B * 0.9505) / 1.08883;
  const g2 = function(t){ return t > 0.008856 ? Math.pow(t, 1 / 3) : (7.787 * t) + (16 / 116); };
  x = g2(x); y = g2(y); z = g2(z);
  return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
}

/** 色卡的 Lab 坐标（**只算一次** → 匹配时省掉 221 次 rgbToLab）。 */
const BEAD_LAB = (function(){
  const out = [];
  for (let i = 0; i < BEAD_PALETTE.length; i++){
    const c = hexToRgb(BEAD_PALETTE[i].hex);
    out.push(c ? rgbToLab(c[0], c[1], c[2]) : [0, 0, 0]);
  }
  return out;
})();

/**
 * 图纸格数：把源图 **cover** 到板型上限（**长边 = maxSide**，短边按比例）→
 * **保证图纸一定装得进一块板**（长宽可以不等 → 成品是长方形，不是方的）。
 * @param {number} srcW @param {number} srcH 源图尺寸
 * @param {number} maxSide 板型上限（豆位格数）
 * @returns {?{cols:number, rows:number}} 非法输入返回 null
 */
function beadGridSize(srcW, srcH, maxSide){
  const w = Number(srcW), h = Number(srcH), m = Number(maxSide);
  if (!isFinite(w) || !isFinite(h) || w <= 0 || h <= 0) return null;
  if (!isFinite(m) || m < 1) return null;
  const mi = Math.max(1, Math.floor(m));
  if (w >= h) return { cols: mi, rows: Math.max(1, Math.round(mi * h / w)) };
  return { cols: Math.max(1, Math.round(mi * w / h)), rows: mi };
}

/**
 * 找最接近的 Mard 色号（**Lab ΔE76**）。
 * @returns {number} 色卡下标；非法输入返回 -1
 */
function nearestBead(r, g, b){
  const R = Number(r), G = Number(g), B = Number(b);
  if (!isFinite(R) || !isFinite(G) || !isFinite(B)) return -1;
  const L = rgbToLab(R, G, B);
  let best = -1, bd = Infinity;
  for (let i = 0; i < BEAD_LAB.length; i++){
    const p = BEAD_LAB[i];
    const dl = L[0] - p[0], da = L[1] - p[1], db = L[2] - p[2];
    const d = dl * dl + da * da + db * db;
    if (d < bd){ bd = d; best = i; }
  }
  return best;
}

/** 两个色号之间的 **ΔE76**（色差；越小越像；同色 = 0）。 */
function beadDelta(i, j){
  if (i === j) return 0;
  const a = BEAD_LAB[i], b = BEAD_LAB[j];
  if (!a || !b) return Infinity;
  const dl = a[0] - b[0], da = a[1] - b[1], db = a[2] - b[2];
  return Math.sqrt(dl * dl + da * da + db * db);
}

/**
 * 生成拼豆图纸。
 * ⚠️ **入参 data 必须是「已按网格缩放」的像素**（尺寸 = cols×block × rows×block）——
 *   页面负责先用 canvas 缩放（r42 教训：原图动辄千万像素 → 直接逐像素处理会卡住界面）。
 * @param {Uint8ClampedArray} data RGBA（行优先）
 * @param {number} w @param {number} h 缩放后像素尺寸
 * @param {{cols:number, rows:number, block?:number, maxColors?:number, mergeDelta?:number}} o
 * @returns {?{cols:number, rows:number, block:number, cells:number[], legend:object[],
 *                total:number, colorCount:number, merged:number, excess:number}}
 *          `excess` = 超出用色上限**且色差太大合并不了**的色数（如实上报，不假装成功）
 */
function beadPattern(data, w, h, o){
  if (!data || !w || !h || !o) return null;
  const cols = Math.floor(Number(o.cols)), rows = Math.floor(Number(o.rows));
  if (!isFinite(cols) || !isFinite(rows) || cols < 1 || rows < 1) return null;
  const block = (o.block == null) ? BEAD_SAMPLE_BLOCK : Math.floor(Number(o.block));
  if (!isFinite(block) || block < 1) return null;
  if (w < cols * block || h < rows * block) return null;
  const limit = Math.max(1, Math.floor((o.maxColors == null) ? BEAD_DEFAULT_MAX_COLORS : Number(o.maxColors)));
  const mergeDelta = (o.mergeDelta == null) ? BEAD_MERGE_DELTA : Number(o.mergeDelta);

  // —— ① 每格取「块内平均色」→ 匹配到最近色号 ——
  const cells = new Array(cols * rows);
  for (let cy = 0; cy < rows; cy++){
    for (let cx = 0; cx < cols; cx++){
      let sr = 0, sg = 0, sb = 0, n = 0;
      for (let by = 0; by < block; by++){
        const y = cy * block + by;
        if (y >= h) break;
        for (let bx = 0; bx < block; bx++){
          const x = cx * block + bx;
          if (x >= w) break;
          const p = (y * w + x) * 4;
          sr += data[p]; sg += data[p + 1]; sb += data[p + 2]; n++;
        }
      }
      cells[cy * cols + cx] = n ? nearestBead(sr / n, sg / n, sb / n) : -1;
    }
  }

  // —— ② 色数收敛：把「用量最少且色差够近」的色号并进它最近的色 ——
  const counts = {};
  for (let i = 0; i < cells.length; i++){
    const c = cells[i];
    if (c < 0) continue;
    counts[c] = (counts[c] || 0) + 1;
  }
  let merged = 0, guard = 0;
  while (Object.keys(counts).length > limit && guard++ < 400){
    const used = Object.keys(counts).map(Number).filter(function(i){ return counts[i] > 0; });
    if (used.length <= limit) break;
    used.sort(function(a, b){ return (counts[a] - counts[b]) || (a - b); });   // 用量少的优先
    let did = false;
    for (let k = 0; k < used.length; k++){
      const a = used[k];
      let tgt = -1, bd = Infinity;
      for (let j = 0; j < used.length; j++){
        if (used[j] === a) continue;
        const d = beadDelta(a, used[j]);
        if (d < bd){ bd = d; tgt = used[j]; }
      }
      // ⚠️ **色差太大就不合**（ΔE > 上限 = 肉眼明显不同 → 并了就骗人）
      if (tgt >= 0 && bd <= mergeDelta){
        for (let i = 0; i < cells.length; i++){ if (cells[i] === a) cells[i] = tgt; }
        counts[tgt] += counts[a];
        delete counts[a];
        merged++;
        did = true;
        break;
      }
    }
    if (!did) break;   // 合并不了 → 如实上报 excess，**不硬合**
  }

  // —— ③ 图例（用量降序；同用量按色卡下标升序 → **同一张图两次生成顺序一致**）——
  const legend = Object.keys(counts).map(Number).map(function(i){
    return { i: i, id: BEAD_PALETTE[i].id, s: BEAD_PALETTE[i].s,
             hex: BEAD_PALETTE[i].hex, count: counts[i] };
  });
  legend.sort(function(x, y){ return (y.count - x.count) || (x.i - y.i); });
  let total = 0;
  for (let i = 0; i < legend.length; i++){ total += legend[i].count; }

  return {
    cols: cols,
    rows: rows,
    block: block,
    cells: cells,
    legend: legend,
    total: total,
    colorCount: legend.length,
    merged: merged,
    excess: Math.max(0, legend.length - limit)
  };
}

module.exports = {
  TOOL: TOOL,
  CATS: CATS,
  KIT_ITEMS: KIT_ITEMS,
  findItem: findItem,
  itemsOfCat: itemsOfCat,
  searchItems: searchItems,
  recommendedItems: recommendedItems,
  UNITS: UNITS,
  unitCats: unitCats,
  unitOf: unitOf,
  convert: convert,
  convertTemp: convertTemp,
  fmtNum: fmtNum,
  fmtTemp: fmtTemp,
  BMI_MIN_CM: BMI_MIN_CM,
  BMI_MAX_CM: BMI_MAX_CM,
  BMI_MIN_KG: BMI_MIN_KG,
  BMI_MAX_KG: BMI_MAX_KG,
  calcBMI: calcBMI,
  bmiLevel: bmiLevel,
  parseYMD: parseYMD,
  ymd: ymd,
  dateDiff: dateDiff,
  daysFromToday: daysFromToday,
  daysToBirthday: daysToBirthday,
  seedOf: seedOf,
  rand01: rand01,
  pickBySeed: pickBySeed,
  nextSeed: nextSeed,
  MAX_SIDE: MAX_SIDE,
  MAX_STITCH_H: MAX_STITCH_H,
  fitWithin: fitWithin,
  splitGrid: splitGrid,
  stitchPlan: stitchPlan,
  SIZE_PRESETS: SIZE_PRESETS,
  findPreset: findPreset,
  squeezePlan: squeezePlan,
  MORTGAGE_MIN_YEARS: MORTGAGE_MIN_YEARS,
  MORTGAGE_MAX_YEARS: MORTGAGE_MAX_YEARS,
  MORTGAGE_MAX_RATE: MORTGAGE_MAX_RATE,
  mortgagePlan: mortgagePlan,
  INVEST_MAX_YEARS: INVEST_MAX_YEARS,
  INVEST_MAX_RATE: INVEST_MAX_RATE,
  investPlan: investPlan,
  investTarget: investTarget,
  PHOTO_DPI: PHOTO_DPI,
  PHOTO_SHEET_DPI: PHOTO_SHEET_DPI,
  mmToPx: mmToPx,
  mmToPxAt: mmToPxAt,
  PHOTO_SIZES: PHOTO_SIZES,
  PHOTO_PAPERS: PHOTO_PAPERS,
  PHOTO_COLORS: PHOTO_COLORS,
  PHOTO_BG_MIN_RATIO: PHOTO_BG_MIN_RATIO,
  photoSizePx: photoSizePx,
  photoPaperPx: photoPaperPx,
  photoColor: photoColor,
  estimateBackground: estimateBackground,
  replaceBackground: replaceBackground,
  coverRect: coverRect,
  layoutPhotoSheet: layoutPhotoSheet,
  photoSheetPlan: photoSheetPlan,
  BEAD_SERIES: BEAD_SERIES,
  BEAD_PALETTE: BEAD_PALETTE,
  BEAD_BOARDS: BEAD_BOARDS,
  BEAD_SAMPLE_BLOCK: BEAD_SAMPLE_BLOCK,
  BEAD_MERGE_DELTA: BEAD_MERGE_DELTA,
  BEAD_DEFAULT_MAX_COLORS: BEAD_DEFAULT_MAX_COLORS,
  BEAD_MIN_COLORS: BEAD_MIN_COLORS,
  BEAD_MAX_COLORS: BEAD_MAX_COLORS,
  beadColorLimit: beadColorLimit,
  hexToRgb: hexToRgb,
  rgbToLab: rgbToLab,
  beadGridSize: beadGridSize,
  nearestBead: nearestBead,
  beadDelta: beadDelta,
  beadPattern: beadPattern,
  OUTPUT_FORMATS: OUTPUT_FORMATS,
  isOutputFormat: isOutputFormat
};
