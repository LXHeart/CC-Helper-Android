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
  OUTPUT_FORMATS: OUTPUT_FORMATS,
  isOutputFormat: isOutputFormat
};
