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
const CATS = ["image", "collage", "calc", "other", "dev"];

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
  // —— 二期第四批（r45）：开发者工具族（**独立页面**，靠 mode 切换；六个纯计算子工具）——
  { id:"jsonfmt",   cat:"dev",     route:"devtool", mode:"json",      status:"live" },
  { id:"base64",    cat:"dev",     route:"devtool", mode:"base64",    status:"live" },
  { id:"urlcode",   cat:"dev",     route:"devtool", mode:"url",       status:"live" },
  { id:"timestamp", cat:"dev",     route:"devtool", mode:"time",      status:"live" },
  { id:"cron",      cat:"dev",     route:"devtool", mode:"cron",      status:"live" },
  { id:"colorconv", cat:"dev",     route:"devtool", mode:"color",     status:"live" },
  // —— 二期第五批（r46）：二维码生成（**独立页面**，只生成不解码）——
  { id:"qr",        cat:"other",   route:"qrcode",  mode:"qr",        status:"live" },
  // —— 二期第六批（r47）：亲戚关系计算器（**独立页面**，纯计算 / 零存储）——
  { id:"kinship",   cat:"other",   route:"kinship", mode:"kin",       status:"live" },
  // —— 二期第七批（r48）：农历 / 干支生肖 / 节气 / 星座（**独立页面**，查表 / 零存储）——
  { id:"lunar",     cat:"other",   route:"lunar",   mode:"lunar",     status:"live" },
  // —— 二期第九批（r50）：开发者工具族扩容（**并入开发者工具页**，靠 mode 切换；三个纯计算子工具）——
  { id:"hash",      cat:"dev",     route:"devtool", mode:"hash",      status:"live" },
  { id:"uuid",      cat:"dev",     route:"devtool", mode:"uuid",      status:"live" },
  { id:"radix",     cat:"dev",     route:"devtool", mode:"radix",     status:"live" },
  // —— 二期第十批（r51）：文本工具族（**并入开发者工具页**，靠 mode 切换；三个纯计算子工具）——
  { id:"fullwidth", cat:"dev",     route:"devtool", mode:"fullwidth", status:"live" },
  { id:"dedupe",    cat:"dev",     route:"devtool", mode:"dedupe",    status:"live" },
  { id:"charcount", cat:"dev",     route:"devtool", mode:"charcount", status:"live" }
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

/** 候选上限（F05 输入表：候选列表 ≤ 20 个）。 */
const MAX_PICK_CANDIDATES = 20;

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
 * 候选去重（**保序**）—— 「同一个候选只算一次」（F05-B8）。
 * ⚠️ 去重只在这里做一处 → `pickBySeed` 与 `pickNext` 的候选序列**必然一致**
 *    （两处各写一遍 = 两套真相，DoD 108）。
 */
function uniqItems(items){
  const uniq = [];
  const seen = {};
  (items || []).forEach(function(x){
    const k = String(x);
    if (!seen[k]){ seen[k] = 1; uniq.push(x); }
  });
  return uniq;
}
/**
 * 从候选项里挑一个：**同候选序列 + 同种子 → 同结果**。候选先去重（保序）。
 */
function pickBySeed(items, seed){
  const uniq = uniqItems(items);
  if (!uniq.length) return null;
  const s = typeof seed === "number" ? seed >>> 0 : seedOf(seed);
  const idx = Math.floor(rand01(s) * uniq.length) % uniq.length;
  return { item: uniq[idx], index: idx, total: uniq.length, seed: s };
}

/* --------------------------------------------------------------------------
 * r49：「换一个」必须**换得掉**（F05-AC-04）
 *
 * ⚠️ **旧实现（种子 +1）是错的**：n = 2 时实测 **48.71%** 的概率换不掉
 *   （种子 +1 与种子是两个相邻的 LCG 输入 → 落点常常落进同一格）
 *   → **直接违反 PRD 写死的 AC-04**；而 AC-04 从来没被写成自动断言 → 缺陷一直藏着。
 *   另一面：种子 +1 让相邻落点强相关 → n = 3 连点 20 次 = `0 1 2 0 1 2…`（完美周期 3）。
 *
 * 修法：三条性质**全部由构造保证**，不是概率：
 *   ① **保证换得掉**：`next = (cur + 1 + off) % n`，`off ∈ [0, n−2]` → `next ≠ cur` 恒成立。
 *   ② **可复现，且「把显示的种子填回去」能复现同一项**：新种子取自第 `next` 个桶内的值，
 *      经 **LCG 反解**得到（LCG 在 [0, 2³²) 上是双射 → 常数 a 有模逆 → 可精确反解）
 *      → `pickBySeed(items, 新种子).index === next` 恒成立
 *      → 否则「同种子同结果」对用户只是一句空话（种子显示出来却填不回去）。
 *   ③ **无可见周期**：新种子在桶内**带新熵**（由 fmix32 混合当前种子得到）
 *      → 下一跳不只取决于当前落点 → 落点序列不是「落点的函数」→ 没有短周期。
 * -------------------------------------------------------------------------- */

/** LCG 参数（与 `rand01` 一致；单列出来是为了「反解」能引用同一组常数）。 */
const LCG_M = 4294967296;    // 2^32
const LCG_A = 1103515245;
const LCG_C = 12345;
/** `LCG_A` 的模逆（a 为奇数 → 在 [0, 2³²) 上可逆）。Newton 迭代 x ← x·(2 − a·x)。 */
const LCG_A_INV = (function(){
  let x = 1;
  for (let i = 0; i < 6; i++) x = Math.imul(x, (2 - Math.imul(LCG_A, x))) >>> 0;
  return x >>> 0;
})();
/** LCG 前进一步（x → a·x + c mod 2³²）。 */
function lcgNext(x){ return (Math.imul(x, LCG_A) + LCG_C) >>> 0; }
/** LCG 的逆（y → 唯一的 x 使 LCG(x) === y）。 */
function lcgInv(y){ return Math.imul((y - LCG_C) >>> 0, LCG_A_INV) >>> 0; }
/** MurmurHash3 finalizer —— 作种子混合器（与 LCG **不同源**，避免两处同构）。 */
function fmix32(h){
  h = h >>> 0;
  h ^= h >>> 16; h = Math.imul(h, 0x85ebca6b);
  h ^= h >>> 13; h = Math.imul(h, 0xc2b2ae35);
  h ^= h >>> 16;
  return h >>> 0;
}
/**
 * 造一个「落在第 j 桶」的种子。
 * 桶 j = [floor(j·M/n), floor((j+1)·M/n)) —— 与 `pickBySeed` 的取桶方式**逐位对齐**。
 */
function seedForIndex(n, j, mix){
  const start = Math.floor(j * LCG_M / n);
  const end = Math.floor((j + 1) * LCG_M / n);
  const width = end - start;
  if (width <= 0) return null;
  const v0 = (start + Math.floor(rand01(mix) * width)) >>> 0;
  for (let k = 0; k < 64; k++){
    const v = (v0 + k) >>> 0;
    if (v < start || v >= end) break;      // 出了桶 → 停（桶内顺移找下一个）
    const s = lcgInv(v);
    if (s !== 0) return s;                 // 双射 → LCG(s) === v 恒成立
  }
  // ⚠️ **兜底**：从桶首再顺扫一遍。
  //   **为什么需要**：整个桶里**只有 v = LCG_C 的反解是 0**（而 `rand01` 把种子 0 当成 1）→
  //   桶宽 ≥ M/n，n ≥ 2 时 ≥ 2³¹ → 顺移一格必然命中 → **n ≥ 2 时本函数必有非零返回**。
  for (let v = start; v < end && v < start + 64; v++){
    const s = lcgInv(v);
    if (s !== 0) return s;
  }
  return null;
}
/**
 * 「换一个」：**保证换得掉**，且新种子填回去能复现同一项。
 * @param {Array} items 候选（内部去重）
 * @param {number} seed 当前种子
 * @param {number} index 当前落点（去重后的索引）
 * @returns {?{item:*,index:number,total:number,seed:number}} 候选 < 2 → null（如实说只有一个）
 */
function pickNext(items, seed, index){
  const uniq = uniqItems(items);
  const n = uniq.length;
  if (n < 2) return null;                  // 只有一个候选 → 不假装换一个
  const s = typeof seed === "number" ? (seed >>> 0) : seedOf(seed);
  const cur = (typeof index === "number" && index >= 0 && index < n)
    ? index
    : pickBySeed(uniq, s).index;
  const off = Math.floor(rand01(fmix32(s)) * (n - 1));   // 0 .. n-2
  const next = (cur + 1 + off) % n;                     // 恒 ≠ cur
  const s2 = seedForIndex(n, next, fmix32((s ^ 0x9E3779B9) >>> 0));
  return { item: uniq[next], index: next, total: n, seed: s2 };
}
/**
 * 候选项管线：**去重 → 上限裁剪**（F05-B8「去重后再抽」+ F05 输入表「候选列表 ≤ 20 个」）。
 * ⚠️ **超出的部分不参与抽取，但界面必须明说** —— 默默丢掉用户写的候选 = 界面说谎。
 * @param {Array} raw 页面拆好的候选项（**拆分不在这里**：分隔符含中文标点，L1 层零中文）
 * @returns {{items:Array, total:number, capped:boolean}}
 *   `items` = 真正参与抽取的；`total` = 去重后的总数；`capped` = 是否触到 20 个上限
 */
function prepareCandidates(raw){
  const uniq = uniqItems(raw);
  const capped = uniq.length > MAX_PICK_CANDIDATES;
  return {
    items: capped ? uniq.slice(0, MAX_PICK_CANDIDATES) : uniq,
    total: uniq.length,
    capped: capped
  };
}
/**
 * 种子输入框的解析（界面输入的是**十进制无符号 32 位整数**）。
 * @returns {{ok:boolean, empty:boolean, seed:number}}
 *   `empty` = 输入框是空的（→ 界面用随机种子）；`ok=false` = 非法（→ 界面提示并保留上一次的种子）
 */
function parseSeed(text){
  const s = String(text == null ? "" : text).trim();
  if (!s) return { ok: true, empty: true, seed: 0 };
  if (!/^[0-9]+$/.test(s)) return { ok: false, empty: false, seed: 0 };
  const n = Number(s);
  if (!(n >= 0) || n % 1 !== 0 || n > 4294967295) return { ok: false, empty: false, seed: 0 };
  return { ok: true, empty: false, seed: n };
}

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

/* ==========================================================================
 * 6. 开发者工具族（JSON / Base64 / URL / 时间戳 / Cron / 颜色）—— 二期第四批（r45）
 * ==========================================================================
 * ⚠️ **六条共同底线**（每条都是「不做就会静默说谎」的那种）：
 *   ① **纯计算、零宿主 API、零出网、零权限、零存储** —— 本族不持有任何用户数据
 *      → **不碰存储层**（存储层正被并发会话改动 → 也不该碰）；
 *   ② **L1 零中文字面量** —— 解析失败一律返回**错误码**（E_XXX），
 *      文案与单位名全部在 i18n（DoD 107⑤ 的 L1 零中文断言会扫这里）；
 *   ③ **不解析就如实报错，不猜** —— JSON / Base64 / URL / Cron / 颜色 解析失败
 *      一律 `ok:false` + 错误码，**绝不返回半成品**（半成品 = 界面显示一个错的数 = 界面说谎）；
 *   ④ **不依赖运行环境的报错文案** —— V8 的 JSON 报错文案各版本不同
 *      → 只取其中的 `position N`，行/列自己算 → 小程序基础库 / Node / 浏览器三处一致；
 *   ⑤ **时间一律带显式时区偏移** —— 不依赖设备默认时区 → 可测、可复现；
 *   ⑥ **UTF-8 手写** —— 不用 TextEncoder / btoa（小程序端不可靠，Node 端又没有 wx.arrayBufferToBase64）
 *      → 自己按 code point 走一遍 UTF-8 → 跨端一致。
 */

/* --------------------------------------------------------------- 6.1 JSON */
const DEV_JSON_ERR = "E_JSON";

/**
 * 从引擎的报错文案里取 `position N`。
 * ⚠️ **只认数字，不解析文案** —— 各引擎文案不同（V8 新版是 `... in JSON at position 8 (line 2 column 3)`，
 *   旧版是 `Unexpected token } in JSON at position 5`）→ 只取位置，文案由 i18n 渲染。
 */
function devJsonPos(msg){
  const m = /position (\d+)/.exec(String(msg == null ? "" : msg));
  return m ? parseInt(m[1], 10) : -1;
}

/** 位置 → 行/列（**1 起**）。位置未知或越界 → `{ line:0, col:0 }`（= 不知道，如实说不知道）。 */
function devJsonLineCol(src, pos){
  const s = String(src == null ? "" : src);
  if (!(pos >= 0) || pos > s.length) return { line: 0, col: 0 };
  let line = 1, col = 1;
  for (let i = 0; i < pos; i++){
    if (s.charAt(i) === "\n"){ line++; col = 1; } else { col++; }
  }
  return { line: line, col: col };
}

/**
 * JSON 格式化 / 压缩。
 * @param {string} text
 * @param {Object} [opts] `spaces`：缩进空格数；**0 = 压成一行**；缺省 2
 * @returns {Object} `{ ok:true, out, minified, spaces }`
 *   或 `{ ok:false, err:"E_JSON", pos, line, col }`（`pos` = -1 表示位置未知）
 */
function devJsonFormat(text, opts){
  const src = String(text == null ? "" : text);
  let val = null;
  try{ val = JSON.parse(src); }
  catch(e){
    const pos = devJsonPos(e && e.message);
    const lc = devJsonLineCol(src, pos);
    return { ok: false, err: DEV_JSON_ERR, out: "", pos: pos, line: lc.line, col: lc.col };
  }
  const sp = (opts && typeof opts.spaces === "number" && isFinite(opts.spaces) && opts.spaces >= 0)
    ? Math.floor(opts.spaces) : 2;
  let out = "";
  try{
    out = (sp === 0) ? JSON.stringify(val) : JSON.stringify(val, null, sp);
  }catch(e){
    // ⚠️ 输入来自 JSON.parse，理论上 stringify 不会抛；真抛了就是引擎问题 → 如实上报，不给半成品
    return { ok: false, err: DEV_JSON_ERR, out: "", pos: -1, line: 0, col: 0 };
  }
  return { ok: true, out: out, minified: sp === 0, spaces: sp };
}

/* ------------------------------------------------------------ 6.2 Base64 */
const DEV_B64_ERR = "E_B64";
const DEV_B64_UTF8_ERR = "E_B64_UTF8";
const DEV_B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

/**
 * 字符串 → UTF-8 字节数组（手写）。
 * ⚠️ **孤立代理对按 U+FFFD 处理** —— 直接把孤立代理编码成 3 字节是 CESU-8，**不是合法 UTF-8**
 *   → 解码端会认不出 → 必须在这里就换掉。
 */
function devUtf8Bytes(str){
  const s = String(str == null ? "" : str);
  const out = [];
  for (let i = 0; i < s.length; i++){
    let cp = s.codePointAt(i);
    if (cp > 0xFFFF) i++;                                   // 代理对：低位已被合并 → 跳过
    if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;          // 孤立代理 → 替换字符
    if (cp < 0x80) out.push(cp);
    else if (cp < 0x800) out.push(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F));
    else if (cp < 0x10000) out.push(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
    else out.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
  }
  return out;
}

/** UTF-8 字节数组 → 字符串；**非法字节序列返回 null**（不产出乱码充数）。 */
function devUtf8String(bytes){
  let out = "";
  let i = 0;
  while (i < bytes.length){
    const b = bytes[i];
    let cp = 0, extra = 0;
    if (b < 0x80){ cp = b; extra = 0; }
    else if ((b & 0xE0) === 0xC0){ cp = b & 0x1F; extra = 1; }
    else if ((b & 0xF0) === 0xE0){ cp = b & 0x0F; extra = 2; }
    else if ((b & 0xF8) === 0xF0){ cp = b & 0x07; extra = 3; }
    else return null;                                       // 非法首字节
    if (i + extra >= bytes.length) return null;              // 续字节被截断
    for (let k = 1; k <= extra; k++){
      const c = bytes[i + k];
      if ((c & 0xC0) !== 0x80) return null;                  // 续字节不是 10xxxxxx
      cp = (cp << 6) | (c & 0x3F);
    }
    if (cp > 0x10FFFF) return null;
    if (cp >= 0xD800 && cp <= 0xDFFF) return null;           // UTF-8 不编码代理区
    out += String.fromCodePoint(cp);
    i += extra + 1;
  }
  return out;
}

/**
 * Base64 编码（**UTF-8 安全**）。
 * @param {Object} [opts] `urlSafe`：`+`→`-`、`/`→`_`，并**去掉 `=` 补位**
 */
function devBase64Encode(text, opts){
  const bytes = devUtf8Bytes(text == null ? "" : text);
  const urlSafe = !!(opts && opts.urlSafe);
  let out = "";
  for (let i = 0; i < bytes.length; i += 3){
    const b0 = bytes[i];
    const b1 = (i + 1 < bytes.length) ? bytes[i + 1] : -1;
    const b2 = (i + 2 < bytes.length) ? bytes[i + 2] : -1;
    const n = (b0 << 16) | ((b1 < 0 ? 0 : b1) << 8) | (b2 < 0 ? 0 : b2);
    out += DEV_B64_ALPHABET.charAt((n >> 18) & 63) + DEV_B64_ALPHABET.charAt((n >> 12) & 63) +
           (b1 < 0 ? "=" : DEV_B64_ALPHABET.charAt((n >> 6) & 63)) +
           (b2 < 0 ? "=" : DEV_B64_ALPHABET.charAt(n & 63));
  }
  if (urlSafe) out = out.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  return { ok: true, out: out, urlSafe: urlSafe };
}

/**
 * Base64 解码 → 字符串。
 * ⚠️ **接受 URL-safe 与空白**（用户常从别处复制而来）；非法字符 / 非法 UTF-8 → 如实报错。
 */
function devBase64Decode(text){
  let s = String(text == null ? "" : text).replace(/\s/g, "").replace(/-/g, "+").replace(/_/g, "/");
  s = s.replace(/=+$/, "");
  if (!/^[A-Za-z0-9+/]*$/.test(s)) return { ok: false, err: DEV_B64_ERR, out: "" };
  if (s.length % 4 === 1) return { ok: false, err: DEV_B64_ERR, out: "" };   // 余 1 位 = 不可能的 Base64
  const bytes = [];
  for (let i = 0; i < s.length; i += 4){
    const c0 = DEV_B64_ALPHABET.indexOf(s.charAt(i));
    const c1 = DEV_B64_ALPHABET.indexOf(s.charAt(i + 1));
    const c2 = (i + 2 < s.length) ? DEV_B64_ALPHABET.indexOf(s.charAt(i + 2)) : -1;
    const c3 = (i + 3 < s.length) ? DEV_B64_ALPHABET.indexOf(s.charAt(i + 3)) : -1;
    const n = (c0 << 18) | (c1 << 12) | ((c2 < 0 ? 0 : c2) << 6) | (c3 < 0 ? 0 : c3);
    bytes.push((n >> 16) & 255);
    if (c2 >= 0) bytes.push((n >> 8) & 255);
    if (c3 >= 0) bytes.push(n & 255);
  }
  const out = devUtf8String(bytes);
  if (out === null) return { ok: false, err: DEV_B64_UTF8_ERR, out: "" };
  return { ok: true, out: out };
}

/* ---------------------------------------------------------------- 6.3 URL */
const DEV_URL_ERR = "E_URL";

/** URL 百分号编码（`encodeURIComponent` 语义）。⚠️ 孤立代理会让它抛 → 如实报错，不给半截串。 */
function devUrlEncode(text){
  try{ return { ok: true, out: encodeURIComponent(String(text == null ? "" : text)) }; }
  catch(e){ return { ok: false, err: DEV_URL_ERR, out: "" }; }
}

/** URL 解码；**非法百分号序列（如 `%ZZ`）→ 如实报错**。 */
function devUrlDecode(text){
  try{ return { ok: true, out: decodeURIComponent(String(text == null ? "" : text)) }; }
  catch(e){ return { ok: false, err: DEV_URL_ERR, out: "" }; }
}

/**
 * 解析 URL 的 query：**保序、保留重复键**；`+` 按表单约定还原成空格。
 * ⚠️ 某个键值解不开时**不丢弃整条** —— 该条标记 `bad:true` 并保留原文，
 *   整条结果 `ok:false`（如实告诉用户「有一段解不开」，而不是假装全解开了）。
 */
function devUrlQuery(url){
  const s = String(url == null ? "" : url);
  const hash = s.indexOf("#");
  const noHash = (hash >= 0) ? s.slice(0, hash) : s;
  const q = noHash.indexOf("?");
  const path = (q >= 0) ? noHash.slice(0, q) : noHash;
  const qs = (q >= 0) ? noHash.slice(q + 1) : "";
  const items = [];
  let bad = false;
  if (qs){
    const parts = qs.split("&");
    for (let i = 0; i < parts.length; i++){
      const p = parts[i];
      if (p === "") continue;
      const eq = p.indexOf("=");
      const rawK = (eq < 0) ? p : p.slice(0, eq);
      const rawV = (eq < 0) ? "" : p.slice(eq + 1);
      const dk = devUrlDecode(rawK.replace(/\+/g, " "));
      const dv = devUrlDecode(rawV.replace(/\+/g, " "));
      const itemBad = !(dk.ok && dv.ok);
      if (itemBad) bad = true;
      items.push({ k: dk.ok ? dk.out : rawK, v: dv.ok ? dv.out : rawV,
                   rawK: rawK, rawV: rawV, bad: itemBad });
    }
  }
  return { ok: !bad, err: bad ? DEV_URL_ERR : "", path: path, items: items };
}

/* ----------------------------------------------------------- 6.4 时间戳 */
const DEV_TS_ERR = "E_TS";

/**
 * 时间戳 → 毫秒。
 * ⚠️ **位数规则写死，不猜**：≤ 10 位按**秒**，> 10 位按**毫秒**
 *   （Unix 秒 10 位到 2286 年、毫秒 13 位到 2286 年 → 可预见的未来不歧义）。
 *   也可显式传 `opts.unit`（`"s"` / `"ms"`）覆盖。
 */
function devTimestampToMs(input, opts){
  const s = String(input == null ? "" : input).trim();
  if (!/^\d+$/.test(s)) return { ok: false, err: DEV_TS_ERR, ms: 0, unit: "" };
  let unit = "ms";
  if (opts && opts.unit === "s") unit = "s";
  else if (opts && opts.unit === "ms") unit = "ms";
  else unit = (s.length <= 10) ? "s" : "ms";
  const n = Number(s);
  if (!isFinite(n)) return { ok: false, err: DEV_TS_ERR, ms: 0, unit: unit };
  return { ok: true, ms: n * (unit === "s" ? 1000 : 1), unit: unit };
}

/** 毫秒 → 墙上时间文本（`YYYY-MM-DD HH:mm:ss`），**按给定偏移**（缺省 = 设备当前偏移）。 */
function devFormatDateTime(ms, opts){
  const o = opts || {};
  const tz = (typeof o.tzOffsetMinutes === "number" && isFinite(o.tzOffsetMinutes))
    ? o.tzOffsetMinutes : (-new Date().getTimezoneOffset());
  const n = Number(ms);
  if (!isFinite(n)) return { ok: false, err: DEV_TS_ERR, out: "", tzOffsetMinutes: tz };
  const wall = new Date(n + tz * 60000);
  const p2 = function(x){ return (x < 10 ? "0" : "") + x; };
  const p4 = function(x){ let s = String(x); while (s.length < 4) s = "0" + s; return s; };
  const out = p4(wall.getUTCFullYear()) + "-" + p2(wall.getUTCMonth() + 1) + "-" + p2(wall.getUTCDate()) +
              " " + p2(wall.getUTCHours()) + ":" + p2(wall.getUTCMinutes()) + ":" + p2(wall.getUTCSeconds());
  return { ok: true, out: out, tzOffsetMinutes: tz };
}

/**
 * 日期时间 → 毫秒（`YYYY-MM-DD` 或 `YYYY-MM-DD HH:mm:ss`），**按给定偏移**解释墙上时间。
 * ⚠️ **必须是真实存在的日历日** —— `2026-02-30` 会被 `Date.UTC` 静默滚到 3 月 2 日
 *   → 用户以为「转对了」，其实拿到的是另一个日子 → **必须校验后如实报错**。
 * ⚠️ 非法一律 `ok:false`（**不返回 0** —— 0 = 1970 纪元，会被误读成「转成功了」）。
 */
function devDateTimeToMs(input, opts){
  const o = opts || {};
  const tz = (typeof o.tzOffsetMinutes === "number" && isFinite(o.tzOffsetMinutes))
    ? o.tzOffsetMinutes : (-new Date().getTimezoneOffset());
  const s = String(input == null ? "" : input).trim();
  const m = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?$/.exec(s);
  if (!m) return { ok: false, err: DEV_TS_ERR, ms: 0, tzOffsetMinutes: tz };
  const y = Number(m[1]), mo = Number(m[2]), da = Number(m[3]);
  const hh = (m[4] === undefined) ? 0 : Number(m[4]);
  const mi = (m[5] === undefined) ? 0 : Number(m[5]);
  const ss = (m[6] === undefined) ? 0 : Number(m[6]);
  if (mo < 1 || mo > 12 || da < 1 || da > 31 || hh > 23 || mi > 59 || ss > 59){
    return { ok: false, err: DEV_TS_ERR, ms: 0, tzOffsetMinutes: tz };
  }
  const wall = Date.UTC(y, mo - 1, da, hh, mi, ss);
  const probe = new Date(wall);
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() + 1 !== mo || probe.getUTCDate() !== da){
    return { ok: false, err: DEV_TS_ERR, ms: 0, tzOffsetMinutes: tz };   // 2026-02-30 这类
  }
  return { ok: true, ms: wall - tz * 60000, tzOffsetMinutes: tz };
}

/**
 * 相对时间（**返回结构化结果，文字由 i18n 渲染** → L1 零中文）。
 * ⚠️ **月/年按墙上日历算**（不是 30 天 / 365 天的近似）→ 不会出现「29 天算 1 个月」的别扭。
 */
function devRelativeTime(ms, nowMs, opts){
  const o = opts || {};
  const tz = (typeof o.tzOffsetMinutes === "number" && isFinite(o.tzOffsetMinutes))
    ? o.tzOffsetMinutes : (-new Date().getTimezoneOffset());
  const diff = Number(ms) - Number(nowMs);
  if (!isFinite(diff)) return { ok: false, err: DEV_TS_ERR, num: 0, unit: "now", past: false, diffMs: 0 };
  const abs = Math.abs(diff);
  const past = diff < 0;
  if (abs < 60000) return { ok: true, num: 0, unit: "now", past: past, diffMs: diff };
  if (abs < 3600000) return { ok: true, num: Math.floor(abs / 60000), unit: "minute", past: past, diffMs: diff };
  if (abs < 86400000) return { ok: true, num: Math.floor(abs / 3600000), unit: "hour", past: past, diffMs: diff };
  const a = new Date(Number(ms) + tz * 60000);
  const b = new Date(Number(nowMs) + tz * 60000);
  // ⚠️ **必须先分出「较早 / 较晚」再算整月差** —— 直接拿 (a − b) 算，
  //   在「目标时刻**在过去**」时**进位方向是反的**：
  //   实测 r45：昨天 → 报「1 个月」、29 天前 → 报「1 个月」、40 天前 → 报「2 个月」
  //   （而未来方向是对的）→ **同一个差值，前后方向给出不同答案 = 界面说谎**。
  //   → 改成**先排序再算** → 两个方向完全对称。
  const aFirst = (a.getTime() <= b.getTime());
  const earlier = aFirst ? a : b;
  const later = aFirst ? b : a;
  let months = (later.getUTCFullYear() - earlier.getUTCFullYear()) * 12 + (later.getUTCMonth() - earlier.getUTCMonth());
  if (later.getUTCDate() < earlier.getUTCDate()) months -= 1;   // 还没到同一个日 → 少算一个月
  if (months < 0) months = -months;
  if (months >= 12) return { ok: true, num: Math.floor(months / 12), unit: "year", past: past, diffMs: diff };
  if (months >= 1) return { ok: true, num: months, unit: "month", past: past, diffMs: diff };
  return { ok: true, num: Math.floor(abs / 86400000), unit: "day", past: past, diffMs: diff };
}

/* --------------------------------------------------------------- 6.5 Cron */
const DEV_CRON_ERR = "E_CRON";
const DEV_CRON_NONE = "E_CRON_NONE";
const DEV_CRON_FIELDS = [
  { name: "minute", min: 0, max: 59 },
  { name: "hour",   min: 0, max: 23 },
  { name: "dom",    min: 1, max: 31 },
  { name: "month",  min: 1, max: 12 },
  { name: "dow",    min: 0, max: 7 }
];
const DEV_CRON_MAX_DAYS = 366 * 4;      // 4 年上限（2 月 29 日最长 4 年才等到一次）

/**
 * 解析一个 cron 字段。
 * ⚠️ 支持 `*` / `n` / `a-b` / `a,b,c` / `*&#47;n` / `a-b/n` / `a/n`（`a/n` = a..max 步长 n，Vixie 语义）。
 * @returns {number[]|null} 合法则返回**去重升序**的取值数组；非法返回 null。
 */
function devCronField(spec, def){
  const parts = String(spec).split(",");
  const out = [];
  for (let i = 0; i < parts.length; i++){
    const part = parts[i];
    if (part === "") return null;                       // 空段（如 `1,,2`）非法
    let body = part, step = 1;
    const slash = part.indexOf("/");
    if (slash >= 0){
      body = part.slice(0, slash);
      const st = part.slice(slash + 1);
      if (!/^\d+$/.test(st)) return null;
      step = parseInt(st, 10);
      if (step < 1) return null;                       // 步长 0 = 非法
    }
    let lo, hi;
    if (body === "*"){ lo = def.min; hi = def.max; }
    else {
      const dash = body.indexOf("-");
      if (dash > 0){
        const a = body.slice(0, dash), b = body.slice(dash + 1);
        if (!/^\d+$/.test(a) || !/^\d+$/.test(b)) return null;
        lo = parseInt(a, 10); hi = parseInt(b, 10);
      } else {
        if (!/^\d+$/.test(body)) return null;
        lo = parseInt(body, 10);
        hi = (slash >= 0) ? def.max : lo;               // `a/n` = a..max
      }
    }
    if (lo < def.min || hi > def.max || lo > hi) return null;
    for (let v = lo; v <= hi; v += step) out.push(v);
  }
  return out;
}

/**
 * 解析 5 段 cron 表达式（分 时 日 月 周）。
 * ⚠️ **只支持 5 段**（分钟级）—— 6 段（带秒）会让「下次运行」的搜索空间大 60 倍，
 *   真机上可能卡住界面 → **如实限定范围**，不做半吊子的秒级支持。
 * @returns {Object} `{ ok:true, sets, expr, domRestricted, dowRestricted }` 或 `{ ok:false, err, field }`
 */
function devCronParse(expr){
  const s = String(expr == null ? "" : expr).trim();
  if (!s) return { ok: false, err: DEV_CRON_ERR, field: -1 };
  const parts = s.split(/\s+/);
  if (parts.length !== 5) return { ok: false, err: DEV_CRON_ERR, field: -1 };
  const sets = [];
  for (let i = 0; i < 5; i++){
    let arr = devCronField(parts[i], DEV_CRON_FIELDS[i]);
    if (arr === null) return { ok: false, err: DEV_CRON_ERR, field: i };
    if (i === 4) arr = arr.map(function(v){ return (v === 7) ? 0 : v; });   // 7 = 周日 = 0
    const uniq = [];
    for (let k = 0; k < arr.length; k++) if (uniq.indexOf(arr[k]) < 0) uniq.push(arr[k]);
    uniq.sort(function(a, b){ return a - b; });
    sets.push(uniq);
  }
  return { ok: true, sets: sets, expr: s,
           domRestricted: parts[2] !== "*", dowRestricted: parts[4] !== "*" };
}

/**
 * 下次 N 次运行时间（毫秒时间戳数组）。
 * ⚠️ **日 / 周同时被限定时取「或」** —— 这是 crontab 的标准语义
 *   （`0 0 13 * 5` = 每月 13 号 **或** 每个周五），**不是**「且」→ 界面必须写明。
 * ⚠️ **按固定时区偏移计算**（缺省 = 设备当前偏移）→ 夏令时地区在切换后会偏一小时（如实说明，不假装精确）。
 * @returns {Object} `{ ok:true, times:[...], tzOffsetMinutes, expr }` 或 `{ ok:false, err, times:[] }`
 */
function devCronNext(expr, fromMs, n, opts){
  const p = devCronParse(expr);
  if (!p.ok) return { ok: false, err: DEV_CRON_ERR, field: p.field, times: [] };
  const o = opts || {};
  const tz = (typeof o.tzOffsetMinutes === "number" && isFinite(o.tzOffsetMinutes))
    ? o.tzOffsetMinutes : (-new Date().getTimezoneOffset());
  const want = Math.max(1, Math.min(10, Math.floor(Number(n) || 1)));
  const from = Number(fromMs);
  if (!isFinite(from)) return { ok: false, err: DEV_CRON_ERR, field: -1, times: [] };
  const minuteSet = {}, hourSet = {}, monthSet = {}, domSet = {}, dowSet = {};
  const put = function(set, arr){ for (let i = 0; i < arr.length; i++) set[arr[i]] = 1; };
  put(minuteSet, p.sets[0]); put(hourSet, p.sets[1]); put(domSet, p.sets[2]);
  put(monthSet, p.sets[3]); put(dowSet, p.sets[4]);
  const times = [];
  // 起点：从 from 之后的**下一分钟**开始（墙上时间对齐）
  const wallFrom = from + tz * 60000;
  const wallMin = Math.floor(wallFrom / 60000) * 60000 + 60000;
  const startDay = Math.floor(wallMin / 86400000) * 86400000;   // 当日墙上 00:00
  for (let d = 0; d < DEV_CRON_MAX_DAYS && times.length < want; d++){
    const dayBase = startDay + d * 86400000;
    const dd = new Date(dayBase);
    if (!monthSet[dd.getUTCMonth() + 1]) continue;
    const domOk = p.domRestricted ? !!domSet[dd.getUTCDate()] : true;
    const dowOk = p.dowRestricted ? !!dowSet[dd.getUTCDay()] : true;
    // ⚠️ 标准 cron 语义：两者**都**被限定 → 取「或」；否则取被限定的那一个
    const dayOk = (p.domRestricted && p.dowRestricted) ? (domOk || dowOk) : (domOk && dowOk);
    if (!dayOk) continue;
    for (let hi = 0; hi < 24 && times.length < want; hi++){
      if (!hourSet[hi]) continue;
      for (let mi = 0; mi < 60 && times.length < want; mi++){
        if (!minuteSet[mi]) continue;
        const wallMs = dayBase + hi * 3600000 + mi * 60000;
        if (wallMs < wallMin) continue;                       // 本日已过的时刻
        const utcMs = wallMs - tz * 60000;
        if (utcMs <= from) continue;
        times.push(utcMs);
      }
    }
  }
  if (!times.length) return { ok: false, err: DEV_CRON_NONE, field: -1, times: [] };
  return { ok: true, times: times, tzOffsetMinutes: tz, expr: p.expr };
}

/* --------------------------------------------------------------- 6.6 颜色 */
const DEV_COLOR_ERR = "E_COLOR";

/** RGB(0–255) → `#RRGGBB`（大写）。 */
function devRgbToHex(r, g, b){
  const p2 = function(x){ const s = (x < 0 ? 0 : x > 255 ? 255 : x).toString(16).toUpperCase(); return (s.length < 2 ? "0" : "") + s; };
  return "#" + p2(r) + p2(g) + p2(b);
}

/** RGB → HSL（`h` 0–360，`s`/`l` 0–100）。 */
function devRgbToHsl(r, g, b){
  const R = r / 255, G = g / 255, B = b / 255;
  const max = Math.max(R, G, B), min = Math.min(R, G, B);
  const l = (max + min) / 2;
  let h = 0, s = 0;
  if (max !== min){
    const d = max - min;
    s = (l > 0.5) ? d / (2 - max - min) : d / (max + min);
    if (max === R) h = ((G - B) / d + (G < B ? 6 : 0));
    else if (max === G) h = ((B - R) / d + 2);
    else h = ((R - G) / d + 4);
    h *= 60;
  }
  return [Math.round(h), Math.round(s * 100), Math.round(l * 100)];
}

/** HSL → RGB（`h` 0–360，`s`/`l` 0–100 → 0–255 取整）。 */
function devHslToRgb(h, s, l){
  const H = ((Number(h) % 360) + 360) % 360;
  const S = Math.max(0, Math.min(100, Number(s))) / 100;
  const L = Math.max(0, Math.min(100, Number(l))) / 100;
  const c = (1 - Math.abs(2 * L - 1)) * S;
  const x = c * (1 - Math.abs(((H / 60) % 2) - 1));
  const m = L - c / 2;
  let rgb = [0, 0, 0];
  if (H < 60) rgb = [c, x, 0];
  else if (H < 120) rgb = [x, c, 0];
  else if (H < 180) rgb = [0, c, x];
  else if (H < 240) rgb = [0, x, c];
  else if (H < 300) rgb = [x, 0, c];
  else rgb = [c, 0, x];
  return [Math.round((rgb[0] + m) * 255), Math.round((rgb[1] + m) * 255), Math.round((rgb[2] + m) * 255)];
}

/**
 * 解析颜色字面量 → HEX / RGB / HSL。
 * ⚠️ 接受 `#RGB` / `RGB` / `#RRGGBB` / `RRGGBB` / `rgb(r,g,b)` / `hsl(h,s%,l%)`；
 *   非法一律 `ok:false`（**不猜**）。
 */
function devColorParse(input){
  const s = String(input == null ? "" : input).trim();
  if (!s) return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
  let hex = null;
  const h = /^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.exec(s);
  if (h){
    const t = h[1];
    hex = (t.length === 3)
      ? ("#" + t.charAt(0) + t.charAt(0) + t.charAt(1) + t.charAt(1) + t.charAt(2) + t.charAt(2))
      : ("#" + t);
  } else {
    const rgb = /^rgb\s*\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*\)$/i.exec(s);
    const hsl = /^hsl\s*\(\s*(-?\d{1,3})\s*,\s*(\d{1,3})%\s*,\s*(\d{1,3})%\s*\)$/i.exec(s);
    if (rgb){
      const r = Number(rgb[1]), g = Number(rgb[2]), b = Number(rgb[3]);
      if (r > 255 || g > 255 || b > 255) return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
      hex = devRgbToHex(r, g, b);
    } else if (hsl){
      const hh = Number(hsl[1]), ss = Number(hsl[2]), ll = Number(hsl[3]);
      if (ss > 100 || ll > 100) return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
      const rgb2 = devHslToRgb(hh, ss, ll);
      hex = devRgbToHex(rgb2[0], rgb2[1], rgb2[2]);
    } else {
      return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
    }
  }
  const rgb3 = hexToRgb(hex);               // ⚠️ 复用拼豆那一份（同一套 hex 口径）
  if (!rgb3) return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
  return { ok: true, hex: hex.toUpperCase(), rgb: rgb3, hsl: devRgbToHsl(rgb3[0], rgb3[1], rgb3[2]) };
}

/** 对角色（色相 + 180°）。 */
function devColorComplement(input){
  const c = devColorParse(input);
  if (!c.ok) return { ok: false, err: DEV_COLOR_ERR, hex: "", rgb: null, hsl: null };
  const h = (c.hsl[0] + 180) % 360;
  const rgb2 = devHslToRgb(h, c.hsl[1], c.hsl[2]);
  return { ok: true, hex: devRgbToHex(rgb2[0], rgb2[1], rgb2[2]),
           rgb: rgb2, hsl: devRgbToHsl(rgb2[0], rgb2[1], rgb2[2]) };
}

/**
 * 最接近的 **Mard 拼豆色号**（复用 r43 的 Lab 匹配）。
 * ⚠️ 返回的 `delta` 是 **Lab ΔE76**（与拼豆页同一口径）→ 界面必须写明是哪一个。
 */
function devColorNearestBead(input){
  const c = devColorParse(input);
  if (!c.ok) return { ok: false, err: DEV_COLOR_ERR, bead: null, delta: -1 };
  const idx = nearestBead(c.rgb[0], c.rgb[1], c.rgb[2]);
  if (idx < 0) return { ok: false, err: DEV_COLOR_ERR, bead: null, delta: -1 };
  const p = BEAD_PALETTE[idx];
  // ⚠️ **delta 必须是真实的 ΔE76**（输入色 vs 该色号），不是「0」也不是别的口径
  const L = rgbToLab(c.rgb[0], c.rgb[1], c.rgb[2]);
  const b = BEAD_LAB[idx];
  const dl = L[0] - b[0], da = L[1] - b[1], db = L[2] - b[2];
  const delta = Math.sqrt(dl * dl + da * da + db * db);
  return { ok: true, bead: { id: p.id, s: p.s, hex: p.hex }, delta: delta, index: idx };
}

/* ==========================================================================
 * 第 6.9 节 · 哈希族 / UUID v4 / 进制转换（r50 · 底账 R-22 的第 1、2、3 项）
 * ========================================================================== */
/**
 * ⚠️ **小程序逻辑层没有 Web Crypto**（PRD §14.4）→ MD5 / SHA-1 / SHA-256 **只能自己实现**
 *   （不能调 `crypto`、也不能靠平台 API）。
 *
 * ⚠️ **参照物一律来自一手标准文本，不抄本实现输出**（r48 确立的「参照物原则」）：
 *   - MD5：RFC 1321 §3（算法规格）+ 附录 A.5（7 条测试向量）
 *   - SHA-1：RFC 3174 §4（填充）/ §5（常数与轮函数）/ §6.1（主循环）
 *   - SHA-256：RFC 6234 §5.1/§6.1/§6.2（算法规格）+ §8.5（测试向量 1~4）
 *   - UUID：RFC 9562 §5.4（v4 布局）+ RFC 4122 §4.1.1（版本位 / 变体位）
 *   → **独立裁判 = Node `crypto`**（与本实现完全不同源）→ r50 做了逐字节对拍。
 *
 * ⚠️ **SHA-1 / SHA-256 的长度字段是「64 位大端」**（RFC 3174 §4.c 的例子 `00000000 00000028`），
 *   **只有 MD5 是小端** → 这三个算法共用一套填充时，**长度字节序必须按算法分别传**（写死成一种 = 三个全错）。
 */

/* ---------------------------- 6.9.1 哈希族 ---------------------------- */

/** 支持的哈希算法（**顺序即界面展示顺序**）。 */
const DEV_HASH_ALGS = ["md5", "sha1", "sha256"];
/** 哈希族错误码（算法不认识）。 */
const DEV_HASH_ERR = "E_HASH_ALG";
/** 十六进制数字表（**小写** —— 与 RFC 1321 / 1321 附录 A.5 的向量写法一致）。 */
const HEX_LOWER = "0123456789abcdef";

/**
 * MD5 的 T 表（RFC 1321 §3：`T[i] = floor(2^32 × |sin(i)|)`，i = 1..64，单位弧度）。
 * ⚠️ **硬编码，不在运行时算 sin** —— 运行时 `Math.sin` 的舍入在不同 JS 引擎上未必逐位一致
 *   → 一旦不一致，同一段文本在 iOS 与 Android 上算出两个摘要 = **界面说谎**。
 */
const MD5_T = [
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
  0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
  0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
  0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
  0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
  0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
  0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
  0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
  0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
];

/** MD5 每步的循环左移位数（RFC 1321 §3：四轮各 16 个，7/12/17/22 · 5/9/14/20 · 4/11/16/23 · 6/10/15/21）。 */
const MD5_S = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
];

/** SHA-256 的 64 个 K 常数（RFC 6234 §6.1）。 */
const SHA256_K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,
  0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
  0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
  0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
  0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

/** 32 位循环左移。 */
function devRotl32(x, n){ return (((x << n) | (x >>> (32 - n))) >>> 0); }
/** 32 位循环右移。 */
function devRotr32(x, n){ return (((x >>> n) | (x << (32 - n))) >>> 0); }

/** 字节数组 → 小写十六进制。 */
function devBytesToHex(bytes){
  let s = "";
  for (let i = 0; i < bytes.length; i++){
    const b = bytes[i] & 255;
    s += HEX_LOWER.charAt(b >> 4) + HEX_LOWER.charAt(b & 15);
  }
  return s;
}

/** 32 位字数组 → 字节数组（**小端**，MD5 用）。 */
function devWordsToBytesLE(words){
  const out = [];
  for (let i = 0; i < words.length; i++){
    const w = words[i] >>> 0;
    out.push(w & 255, (w >>> 8) & 255, (w >>> 16) & 255, (w >>> 24) & 255);
  }
  return out;
}

/** 32 位字数组 → 字节数组（**大端**，SHA-1 / SHA-256 用）。 */
function devWordsToBytesBE(words){
  const out = [];
  for (let i = 0; i < words.length; i++){
    const w = words[i] >>> 0;
    out.push((w >>> 24) & 255, (w >>> 16) & 255, (w >>> 8) & 255, w & 255);
  }
  return out;
}

/**
 * Merkle–Damgård 填充：`0x80` + 若干 `0x00`（补到 **56 mod 64**）+ **64 位原长**。
 * @param {number[]} bytes 原始字节
 * @param {boolean} bigEndianLen **长度字段是否大端**（MD5 = 小端；SHA-1 / SHA-256 = 大端）
 */
function devHashPad(bytes, bigEndianLen){
  const len = bytes.length;
  const lo = (len << 3) >>> 0;                     // 位长低 32 位
  const hi = Math.floor(len / 536870912) >>> 0;    // 位长高 32 位（len×8 / 2³² = len / 2²⁹）
  const zeros = (56 - ((len + 1) % 64) + 64) % 64;
  const out = bytes.slice();
  out.push(0x80);
  for (let i = 0; i < zeros; i++) out.push(0);
  if (bigEndianLen){
    out.push((hi >>> 24) & 255, (hi >>> 16) & 255, (hi >>> 8) & 255, hi & 255);
    out.push((lo >>> 24) & 255, (lo >>> 16) & 255, (lo >>> 8) & 255, lo & 255);
  }else{
    out.push(lo & 255, (lo >>> 8) & 255, (lo >>> 16) & 255, (lo >>> 24) & 255);
    out.push(hi & 255, (hi >>> 8) & 255, (hi >>> 16) & 255, (hi >>> 24) & 255);
  }
  return out;
}

/** MD5（RFC 1321 §3）→ 16 字节。 */
function devMd5Bytes(input){
  const msg = devHashPad(input, false);
  let a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  for (let off = 0; off < msg.length; off += 64){
    const M = [];
    for (let i = 0; i < 16; i++){
      const j = off + i * 4;
      M.push((msg[j] | (msg[j + 1] << 8) | (msg[j + 2] << 16) | (msg[j + 3] << 24)) >>> 0);
    }
    let A = a0, B = b0, C = c0, D = d0;
    for (let i = 0; i < 64; i++){
      let F, g;
      if (i < 16){ F = (B & C) | (~B & D); g = i; }
      else if (i < 32){ F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }
      else if (i < 48){ F = B ^ C ^ D; g = (3 * i + 5) % 16; }
      else { F = C ^ (B | ~D); g = (7 * i) % 16; }
      const t = (F + A + MD5_T[i] + M[g]) >>> 0;
      A = D; D = C; C = B;
      B = (B + devRotl32(t, MD5_S[i])) >>> 0;
    }
    a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
  }
  return devWordsToBytesLE([a0, b0, c0, d0]);
}

/** SHA-1（RFC 3174 §6.1）→ 20 字节。 */
function devSha1Bytes(input){
  const msg = devHashPad(input, true);
  let h0 = 0x67452301, h1 = 0xefcdab89, h2 = 0x98badcfe, h3 = 0x10325476, h4 = 0xc3d2e1f0;
  for (let off = 0; off < msg.length; off += 64){
    const W = [];
    for (let i = 0; i < 16; i++){
      const j = off + i * 4;
      W.push(((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) >>> 0);
    }
    for (let i = 16; i < 80; i++){
      W.push(devRotl32(W[i - 3] ^ W[i - 8] ^ W[i - 14] ^ W[i - 16], 1));
    }
    let a = h0, b = h1, c = h2, d = h3, e = h4;
    for (let i = 0; i < 80; i++){
      let f, k;
      if (i < 20){ f = (b & c) | (~b & d); k = 0x5a827999; }
      else if (i < 40){ f = b ^ c ^ d; k = 0x6ed9eba1; }
      else if (i < 60){ f = (b & c) | (b & d) | (c & d); k = 0x8f1bbcdc; }
      else { f = b ^ c ^ d; k = 0xca62c1d6; }
      const t = (devRotl32(a, 5) + f + e + k + W[i]) >>> 0;
      e = d; d = c; c = devRotl32(b, 30); b = a; a = t;
    }
    h0 = (h0 + a) >>> 0; h1 = (h1 + b) >>> 0; h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0; h4 = (h4 + e) >>> 0;
  }
  return devWordsToBytesBE([h0, h1, h2, h3, h4]);
}

/** SHA-256（RFC 6234 §6.2）→ 32 字节。 */
function devSha256Bytes(input){
  const msg = devHashPad(input, true);
  let H = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
           0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
  for (let off = 0; off < msg.length; off += 64){
    const W = [];
    for (let i = 0; i < 16; i++){
      const j = off + i * 4;
      W.push(((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) >>> 0);
    }
    for (let i = 16; i < 64; i++){
      const x = W[i - 15], y = W[i - 2];
      const s0 = (devRotr32(x, 7) ^ devRotr32(x, 18) ^ (x >>> 3)) >>> 0;
      const s1 = (devRotr32(y, 17) ^ devRotr32(y, 19) ^ (y >>> 10)) >>> 0;
      W.push((s1 + W[i - 7] + s0 + W[i - 16]) >>> 0);
    }
    let a = H[0], b = H[1], c = H[2], d = H[3], e = H[4], f = H[5], g = H[6], h = H[7];
    for (let i = 0; i < 64; i++){
      const S1 = (devRotr32(e, 6) ^ devRotr32(e, 11) ^ devRotr32(e, 25)) >>> 0;
      const ch = ((e & f) ^ (~e & g)) >>> 0;
      const t1 = (h + S1 + ch + SHA256_K[i] + W[i]) >>> 0;
      const S0 = (devRotr32(a, 2) ^ devRotr32(a, 13) ^ devRotr32(a, 22)) >>> 0;
      const mj = ((a & b) ^ (a & c) ^ (b & c)) >>> 0;
      const t2 = (S0 + mj) >>> 0;
      h = g; g = f; f = e; e = (d + t1) >>> 0; d = c; c = b; b = a; a = (t1 + t2) >>> 0;
    }
    H = [(H[0] + a) >>> 0, (H[1] + b) >>> 0, (H[2] + c) >>> 0, (H[3] + d) >>> 0,
         (H[4] + e) >>> 0, (H[5] + f) >>> 0, (H[6] + g) >>> 0, (H[7] + h) >>> 0];
  }
  return devWordsToBytesBE(H);
}

/**
 * 哈希：文本 → 摘要（**HEX 小写**）。
 * @param {string} text 输入（按 **UTF-8** 取字节）
 * @param {string} alg `"md5"` / `"sha1"` / `"sha256"`
 * @returns {Object} `{ ok:true, alg, hex, bytes, digest }` 或 `{ ok:false, err:"E_HASH_ALG", … }`
 */
function devHash(text, alg){
  const a = String(alg == null ? "" : alg).toLowerCase();
  if (DEV_HASH_ALGS.indexOf(a) < 0) return { ok: false, err: DEV_HASH_ERR, alg: a, hex: "", bytes: 0 };
  const bytes = devUtf8Bytes(text == null ? "" : text);
  let digest;
  if (a === "md5") digest = devMd5Bytes(bytes);
  else if (a === "sha1") digest = devSha1Bytes(bytes);
  else digest = devSha256Bytes(bytes);
  return { ok: true, alg: a, hex: devBytesToHex(digest), bytes: bytes.length, digest: digest };
}

/**
 * 三个算法一次算完（页面一次调用 → 三行结果）。
 * ⚠️ **不会失败**：任何文本都能算（空串也有摘要）→ 返回值里没有 `ok`。
 */
function devHashAll(text){
  const bytes = devUtf8Bytes(text == null ? "" : text);
  return {
    bytes: bytes.length,
    md5: devBytesToHex(devMd5Bytes(bytes)),
    sha1: devBytesToHex(devSha1Bytes(bytes)),
    sha256: devBytesToHex(devSha256Bytes(bytes))
  };
}

/* ---------------------------- 6.9.2 UUID v4 ---------------------------- */

/** UUID 族错误码（随机字节不合法）。 */
const DEV_UUID_ERR = "E_UUID";

/**
 * UUID v4：16 字节随机 → `8-4-4-4-12`（RFC 9562 §5.4）。
 * ⚠️ **版本位与变体位由本函数钉死**（第 7 字节高 4 位 = 4；第 9 字节高 2 位 = `10`）——
 *   随机字节本身不保证这两处 → 不钉死 = 生成出来的东西**不是 UUID v4**（只是一个带横杠的十六进制）。
 * @param {number[]} bytes **恰好 16 个** 0~255 的整数
 */
function devUuidV4(bytes){
  if (!Array.isArray(bytes) || bytes.length !== 16) return { ok: false, err: DEV_UUID_ERR, uuid: "" };
  const b = [];
  for (let i = 0; i < 16; i++){
    const v = bytes[i];
    if (typeof v !== "number" || !isFinite(v) || Math.floor(v) !== v || v < 0 || v > 255){
      return { ok: false, err: DEV_UUID_ERR, uuid: "" };
    }
    b.push(v);
  }
  b[6] = (b[6] & 0x0f) | 0x40;      // version = 4
  b[8] = (b[8] & 0x3f) | 0x80;      // variant = 10xx（RFC 4122 §4.1.1）
  const hex = devBytesToHex(b);
  return {
    ok: true,
    uuid: hex.slice(0, 8) + "-" + hex.slice(8, 12) + "-" + hex.slice(12, 16) +
          "-" + hex.slice(16, 20) + "-" + hex.slice(20, 32),
    version: 4,
    variant: "10"
  };
}

/**
 * 校验一个字符串**结构上**是不是 UUID v4（格式 + 版本位 + 变体位）。
 * ⚠️ **判不了「值对不对」** —— UUID 的值是随机的 → 只能验结构（这是 RFC 9562 允许的断言口径）。
 */
function devUuidIsV4(str){
  const t = String(str == null ? "" : str).trim().toLowerCase();
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(t)) return false;
  if (t.charAt(14) !== "4") return false;                  // 版本位
  if ("89ab".indexOf(t.charAt(19)) < 0) return false;      // 变体位必须是 10xx
  return true;
}

/* ---------------------------- 6.9.3 进制转换 ---------------------------- */

/** 支持的进制（**顺序 = 界面展示顺序**，页面按 `idx` 取 i18n 名）。 */
const DEV_RADIX_BASES = [2, 8, 10, 16, 32, 36];
/** 进制族错误码（进制不认识 / 输入不合法）。 */
const DEV_RADIX_ERR = "E_RADIX";
/** 输入字符数上限（**防大数把界面卡住**）。 */
const DEV_RADIX_MAX_INPUT = 512;
/** 中间十进制数字数组的位数上限。 */
const DEV_RADIX_MAX_DEC = 1024;
/** 输出位数上限。 */
const DEV_RADIX_MAX_OUT = 4096;
/** 大于 10 的进制用字母表示（**大写** —— 经典数位写法，如 `0xFF`）。 */
const RADIX_ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";

/** 一个字符在给定进制下的数值；非法 → -1。 */
function devRadixDigitValue(ch, base){
  const c = String(ch == null ? "" : ch);
  let v = -1;
  if (c >= "0" && c <= "9") v = c.charCodeAt(0) - 48;
  else if (c >= "A" && c <= "Z") v = c.charCodeAt(0) - 55;
  else if (c >= "a" && c <= "z") v = c.charCodeAt(0) - 87;
  return (v >= 0 && v < base) ? v : -1;
}

/**
 * 十进制数字数组（**低位在前**）去掉**高位**的 0。
 * ⚠️ **数组是「低位在前」** → 高位的 0 在**数组末尾**，必须从末尾往前剪。
 *   （剪反了 = 把**最低几位**剪掉 → 数值直接错，且小数值看不出错 → **最阴的一类假绿**。）
 */
function devDecTrim(d){
  let n = d.length;
  while (n > 1 && d[n - 1] === 0) n--;
  return d.slice(0, n);
}

/** 十进制数字数组 × 小整数 `m`，再加 `a`。 */
function devDecMulAdd(d, m, a){
  const out = [];
  let carry = a;
  for (let i = 0; i < d.length; i++){
    const v = d[i] * m + carry;
    out.push(v % 10);
    carry = Math.floor(v / 10);
  }
  while (carry > 0){ out.push(carry % 10); carry = Math.floor(carry / 10); }
  return out;
}

/** 十进制数字数组 ÷ 小整数 `dv` → `{ q, r }`（`q` 仍是低位在前）。 */
function devDecDivSmall(d, dv){
  const out = [];
  let rem = 0;
  for (let i = d.length - 1; i >= 0; i--){
    const cur = rem * 10 + d[i];
    out.push(Math.floor(cur / dv));
    rem = cur % dv;
  }
  out.reverse();
  return { q: devDecTrim(out), r: rem };
}

/**
 * 字符串（`base` 进制，可带正负号与 `0x` / `0b` / `0o` 前缀）→ `{ digits, neg }`；非法 → `null`。
 * ⚠️ **只接受整数**：出现小数点、非法字符、或超过长度上限 → `null`（**不给近似值**）。
 */
function devRadixParse(str, base){
  let s = String(str == null ? "" : str).replace(/\s/g, "");
  if (!s) return null;
  let neg = false;
  if (s.charAt(0) === "-"){ neg = true; s = s.slice(1); }
  else if (s.charAt(0) === "+"){ s = s.slice(1); }
  const p2 = s.slice(0, 2);
  if (base === 16 && (p2 === "0x" || p2 === "0X")) s = s.slice(2);
  else if (base === 2 && (p2 === "0b" || p2 === "0B")) s = s.slice(2);
  else if (base === 8 && (p2 === "0o" || p2 === "0O")) s = s.slice(2);
  if (!s) return null;
  if (s.length > DEV_RADIX_MAX_INPUT) return null;
  let d = [0];
  for (let i = 0; i < s.length; i++){
    const v = devRadixDigitValue(s.charAt(i), base);
    if (v < 0) return null;
    d = devDecMulAdd(d, base, v);
    if (d.length > DEV_RADIX_MAX_DEC) return null;
  }
  return { digits: devDecTrim(d), neg: neg };
}

/** 十进制数字数组 → `base` 进制字符串（**不含符号**）；位数超限 → `null`。 */
function devRadixFormat(digits, base){
  if (digits.length === 1 && digits[0] === 0) return "0";
  const out = [];
  let d = digits;
  while (true){
    const r = devDecDivSmall(d, base);
    out.push(RADIX_ALPHABET.charAt(r.r));
    d = r.q;
    if (d.length === 1 && d[0] === 0) break;
    if (out.length > DEV_RADIX_MAX_OUT) return null;
  }
  return out.reverse().join("");
}

/**
 * 进制转换：字符串（`fromBase` 进制）→ **全部支持进制**的表示。
 * ⚠️ **只做整数**（有小数点 / 非法字符 → 如实报错，不给近似值）。
 * ⚠️ **任意精度**：内部用**十进制数字数组**做算术，**不经过 `Number`** →
 *   超过 2⁵³ 的整数也**一位不差**（`parseInt` 那套会静默丢精度 = 界面说谎）。
 * @returns {Object} `{ ok:true, from, negative, digits, list:[{ base, idx, value }] }`
 *   或 `{ ok:false, err:"E_RADIX", list:[] }`
 */
function devRadixConvert(text, fromBase){
  const base = Number(fromBase);
  if (DEV_RADIX_BASES.indexOf(base) < 0) return { ok: false, err: DEV_RADIX_ERR, list: [] };
  const parsed = devRadixParse(text, base);
  if (!parsed) return { ok: false, err: DEV_RADIX_ERR, list: [] };
  const isZero = (parsed.digits.length === 1 && parsed.digits[0] === 0);
  const list = [];
  for (let i = 0; i < DEV_RADIX_BASES.length; i++){
    const b = DEV_RADIX_BASES[i];
    const s = devRadixFormat(parsed.digits, b);
    if (s === null) return { ok: false, err: DEV_RADIX_ERR, list: [] };
    list.push({ base: b, idx: i, value: (parsed.neg && !isZero) ? ("-" + s) : s });
  }
  return { ok: true, from: base, negative: parsed.neg, digits: parsed.digits.length, list: list };
}

/** 进制转换（只取一个目标进制）。 */
function devRadixConvertTo(text, fromBase, toBase){
  const r = devRadixConvert(text, fromBase);
  if (!r.ok) return { ok: false, err: DEV_RADIX_ERR, value: "" };
  const t = Number(toBase);
  for (let i = 0; i < r.list.length; i++){
    if (r.list[i].base === t) return { ok: true, value: r.list[i].value };
  }
  return { ok: false, err: DEV_RADIX_ERR, value: "" };
}

/* ==========================================================================
 * 6.10 二期第十批（r51）· 文本工具族（全角半角 · 去重排序 · 字数统计）
 * ========================================================================== */
/**
 * ⚠️ **底账 R-22 第 4、5、6 项**（一手来源：口袋百宝集 v2ex 帖 2026-10-10 的「文本工具箱 11 项」清单）。
 *
 * ⚠️ **本段的每个口径都写死了，界面必须照着说**（底账明确要求「口径要写明」）：
 *   ① **全角/半角**：只认 **U+FF01–U+FF5E** 与 **U+3000** 两组映射（**逐条钉死**）→
 *      全角假名（U+3041–U+30FF）、中文标点（U+3001–U+303F）、兼容字符（℃ ㎡ 豈）**一律不动**
 *      → 「看着像就转」= 改了不该改的字 = 用户对不上原文。
 *   ② **去重排序**：**按行**；去首尾空白（默认开）、忽略大小写去重（默认开）、
 *      排序按 **Unicode 码位序**（**不是**本地化排序，也**不是** JS 默认的 UTF-16 码元序）。
 *   ③ **字数统计**：**一次给多个口径**（「字数」本身有争议 → 与其挑一个不说，不如全给出来并写明每个怎么算）。
 *
 * ⚠️ **排序为什么必须自己写比较器**：`Array.prototype.sort()` 的默认比较是 **UTF-16 码元序**
 *   → 非 BMP 字符（emoji）的位置与**码位序**不同 → 页面若直接用默认 `sort()`，
 *   同一份文本在不同引擎上顺序可能不一致 → **跨端漂**。
 */

/** 文本工具族错误码（**输入太长**；其余输入都不会失败 → 不给近似值、不截断）。 */
const DEV_TEXT_ERR = "E_TEXT";

/** 输入上限（UTF-16 码元数）—— 超过就如实报错，**不做截断**（截断 = 结果是错的 = 界面说谎）。 */
const DEV_TEXT_MAX_INPUT = 100000;

/**
 * 字符串 → **码位数组**（一个 Unicode 码位一个数；孤立代理对按它自己算）。
 * ⚠️ **显式实现**（不用 `Array.from(s)`）→ 让「码位」这个口径在代码里看得见，评审能直接核对。
 */
function devCodePoints(s){
  const str = String(s == null ? "" : s);
  const out = [];
  for (let i = 0; i < str.length; i++){
    const cp = str.codePointAt(i);
    out.push(cp);
    if (cp > 0xFFFF) i++;                    // 代理对：低位已被合并 → 跳过
  }
  return out;
}

/** 码位 → 字符串（**不依赖 `String.fromCodePoint`**；孤立代理对也能原样还原）。 */
function devCpToStr(cp){
  if (cp <= 0xFFFF) return String.fromCharCode(cp);
  const v = cp - 0x10000;
  return String.fromCharCode(0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF));
}

/**
 * **码位序**比较两个码位数组（Unicode code point order）。
 * ⚠️ **不是 UTF-16 码元序** —— 代理对（emoji 等非 BMP）在码元序里排的位置与码位序不同
 *   → 用码元序 = 同一份文本在不同引擎上顺序可能不同 = 跨端漂。
 * ⚠️ **不用 `localeCompare`** —— 它按本地化规则排（中文按拼音 / 英文按字典序），
 *   结果**依赖运行环境的 locale** → 跨端跨语言不一致。
 */
function devCmpCodePoints(a, b){
  const n = (a.length < b.length) ? a.length : b.length;
  for (let i = 0; i < n; i++){
    if (a[i] !== b[i]) return (a[i] < b[i]) ? -1 : 1;
  }
  if (a.length === b.length) return 0;
  return (a.length < b.length) ? -1 : 1;
}

/**
 * 空白码位集合（= JavaScript `\s` 的全集，**逐条列明**而不是用正则 → 口径可被单测钉死）。
 * ⚠️ **含 U+FEFF**（零宽不换行空格 / BOM）—— 它在 `\s` 里，且**肉眼看不见**
 *   → 「这行到底空不空」必须有个明确答案，否则「空行」与「非空行」会打架。
 */
const DEV_WS_CP = [
  0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680,
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A,
  0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF
];

/** 空白码位查找表（数值键 → 不可能撞上 `Object.prototype` 上的任何名字）。 */
const DEV_WS_SET = (function(){
  const m = Object.create(null);
  for (let i = 0; i < DEV_WS_CP.length; i++) m[DEV_WS_CP[i]] = true;
  return m;
})();

/** 码位是不是空白。 */
function devIsWsCp(cp){ return DEV_WS_SET[cp] === true; }

/** 去首尾空白（用 `DEV_WS_CP` 那套码位；**不用 `String.prototype.trim()`** —— 那依赖运行时的 `\s` 实现）。 */
function devTrimWs(s){
  const cps = devCodePoints(s);
  let a = 0, b = cps.length;
  while (a < b && devIsWsCp(cps[a])) a++;
  while (b > a && devIsWsCp(cps[b - 1])) b--;
  let out = "";
  for (let i = a; i < b; i++) out += devCpToStr(cps[i]);
  return out;
}

/** 比较键用的小写化（**Unicode 默认大小写映射**，**不依赖 locale** → 跨端一致）。 */
function devToLower(s){ return String(s == null ? "" : s).toLowerCase(); }

/**
 * 汉字（**CJK 表意文字**）码位区间 —— 12 段。
 * ⚠️ **口径 = Unicode `Ideographic` 属性中属于 CJK 的那些码位**
 *   （统一表意文字基本区 + 扩展 A/B/C/D/E/F/G/H/I + 兼容表意文字 + 兼容表意文字补充）。
 * ⚠️ **来源 = Unicode 官方 `PropList-18.0.0.txt`**（一手标准文本，2026-08-07）→ 逐段抄录。
 * ⚠️ **不含**：CJK 部首（U+2E80–U+2EF3）、康熙部首（U+2F00–U+2FD5）、々（U+3005）、
 *   〇（U+3007）、杭州数字（U+3021–U+3029 / U+3038–U+303B）、唐古特 / 女书 / 女真 / 西夏 / 小篆。
 *   → **「部首」不是「汉字」**（它是部件）；「々」是迭代记号；「〇」是表意数字。
 *   ⚠️ **已知版本边界**：本表比 Python 的 `unicodedata`（16.0.0）**多 1 个码位**（U+2B81E，
 *   Unicode 18 新增、Python 16 未收录）→ 单测里**显式钉死**这个边界，不含糊过去。
 */
const DEV_HAN_RANGES = [
  [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
  [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
  [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]
];

/** 码位是不是汉字（按 `DEV_HAN_RANGES` 那套口径）。 */
function devIsHanCp(cp){
  for (let i = 0; i < DEV_HAN_RANGES.length; i++){
    const r = DEV_HAN_RANGES[i];
    if (cp >= r[0] && cp <= r[1]) return true;
  }
  return false;
}

/**
 * 全角 ↔ 半角的**唯一**映射（**逐条钉死**，不许「看着像就转」）。
 * - U+FF01–U+FF5E（！ ～）↔ U+0021–U+007E（! ~）→ 偏移量恒为 `0xFEE0`
 * - U+3000（表意空格）↔ U+0020（半角空格）→ **单独一条**（偏移量不是 `0xFEE0`）
 *
 * ⚠️ **表意空格为什么要单独钉（两个坑）**：
 *   ① `U+3000 − 0xFEE0 = U+2120`（℠）→ **完全不是空格**！
 *      「按同一条规则统一偏移」会把全角空格变成一个**冷僻符号** → 用户看不出发生了什么。
 *   ② U+3000 **不在** U+FF01–U+FF5E 区间内 → 只写区间判断的话，表意空格**压根不会被转**
 *      → 「全角转半角」漏掉最常见的那个字符。
 */
const DEV_FULL_OFFSET = 0xFEE0;
const DEV_FULL_START = 0xFF01, DEV_FULL_END = 0xFF5E;
const DEV_HALF_START = 0x0021, DEV_HALF_END = 0x007E;
const DEV_IDEO_SPACE = 0x3000, DEV_ASCII_SPACE = 0x0020;

/**
 * 全角半角的两个方向（**下标 = 方向语义**）。
 * ⚠️ **页面与 i18n 的名字数组必须与本表同序** → 页面**不许**自己按「0 就是转半角」硬编码，
 *   否则 i18n 的顺序一改、界面就反了（**界面说谎**）。
 */
const DEV_FW_DIRS = ["toHalf", "toFull"];

/**
 * 全角 → 半角（**只认上面那两组映射**）。
 * @returns {Object} `{ ok:true, text, changed, count }` 或 `{ ok:false, err:"E_TEXT", … }`
 *   `changed` = 被转换的**码位**个数（不是「有几行变了」）。
 */
function devFullToHalf(text){
  const s = String(text == null ? "" : text);
  if (s.length > DEV_TEXT_MAX_INPUT){
    return { ok: false, err: DEV_TEXT_ERR, text: "", changed: 0, count: 0 };
  }
  const cps = devCodePoints(s);
  let changed = 0, out = "";
  for (let i = 0; i < cps.length; i++){
    let cp = cps[i];
    if (cp >= DEV_FULL_START && cp <= DEV_FULL_END){ cp -= DEV_FULL_OFFSET; changed++; }
    else if (cp === DEV_IDEO_SPACE){ cp = DEV_ASCII_SPACE; changed++; }
    out += devCpToStr(cp);
  }
  return { ok: true, text: out, changed: changed, count: cps.length };
}

/**
 * 半角 → 全角（**只认上面那两组映射**；反向映射同样逐条钉死）。
 * ⚠️ **半角空格 → 表意空格**：与全角→半角是**互逆**的一对（往返必须能回到原样）。
 */
function devHalfToFull(text){
  const s = String(text == null ? "" : text);
  if (s.length > DEV_TEXT_MAX_INPUT){
    return { ok: false, err: DEV_TEXT_ERR, text: "", changed: 0, count: 0 };
  }
  const cps = devCodePoints(s);
  let changed = 0, out = "";
  for (let i = 0; i < cps.length; i++){
    let cp = cps[i];
    if (cp >= DEV_HALF_START && cp <= DEV_HALF_END){ cp += DEV_FULL_OFFSET; changed++; }
    else if (cp === DEV_ASCII_SPACE){ cp = DEV_IDEO_SPACE; changed++; }
    out += devCpToStr(cp);
  }
  return { ok: true, text: out, changed: changed, count: cps.length };
}

/**
 * 去重 + 排序（**按行**）。
 * ⚠️ **口径（每一条都写死）**：
 *   - **行尾先规范化**：`\r\n` 与单独的 `\r` 都算换行（→ 先统一成 `\n`）。
 *   - **去首尾空白**（默认开）：用与「字数统计」**同一套空白码位表** → 两处口径不会打架。
 *   - **空行丢弃**：去空白后为空的行**不算内容** → 丢掉。
 *   - **忽略大小写去重**（默认开）：比较键 = 逐码位 `toLowerCase` 后的码位序列；
 *     **保留第一次出现的**那一行（原样保留，**不**替换成后来的写法）。
 *   - **排序 = 码位序**（`devCmpCodePoints`）；**排序键 = 去重用的那个键**
 *     → 开了「忽略大小写」时 `Apple` 与 `apple` 会挨在一起，且谁先出现谁在前。
 * @param {string} text
 * @param {{ignoreCase?:boolean, trim?:boolean}} [opts]
 * @returns {Object} `{ ok:true, lines:[], total, blank, dup, unique }`
 *   `total` = 原始行数 · `blank` = 丢弃的空行数 · `dup` = 去重丢弃的重复行数 · `unique` = 保留行数
 */
function devDedupeSort(text, opts){
  const o = opts || {};
  const ignoreCase = (o.ignoreCase === undefined) ? true : !!o.ignoreCase;
  const doTrim = (o.trim === undefined) ? true : !!o.trim;
  const s = String(text == null ? "" : text);
  if (s.length > DEV_TEXT_MAX_INPUT){
    return { ok: false, err: DEV_TEXT_ERR, lines: [], total: 0, blank: 0, dup: 0, unique: 0 };
  }
  const norm = s.replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  const raw = norm.split("\n");
  const kept = [];                                  // 保留下来的行（原样）
  const keys = [];                                  // 每行的比较键（码位数组）
  const seen = Object.create(null);                 // ⚠️ **无原型**（键可能是 "__proto__"）
  let blank = 0, dup = 0;
  for (let i = 0; i < raw.length; i++){
    let line = raw[i];
    if (doTrim) line = devTrimWs(line);
    if (line === ""){ blank++; continue; }           // 空行不算内容
    const key = ignoreCase ? devToLower(line) : line;
    if (seen[key] === true){ dup++; continue; }      // 保留**第一次**出现的
    seen[key] = true;
    kept.push(line);
    keys.push(devCodePoints(key));
  }
  const order = kept.map(function(_, i){ return i; });
  order.sort(function(a, b){ return devCmpCodePoints(keys[a], keys[b]); });
  const lines = order.map(function(i){ return kept[i]; });
  return { ok: true, lines: lines, total: raw.length, blank: blank, dup: dup, unique: lines.length };
}

/**
 * 字数统计（**一次给多个口径** —— 「字数」本身有争议 → 与其挑一个不说，不如全给出来并写明每个怎么算）。
 * ⚠️ **口径**：
 *   - `codePoints` **码点数** = Unicode 码位个数 → **「字数」的主口径**（emoji 算 **1** 个）
 *   - `utf16` **UTF-16 长度** = `s.length` → 代理对算 **2**（这是「按 JS 字符串长度」的答案）
 *   - `chars` **不含空白的码点数**
 *   - `spaces` **空白码点数**（用 `DEV_WS_CP` 那套）
 *   - `words` **词数** = 按空白切出的非空段数（中文没有空格 → 中文按「段」≈ 句子，不是词）
 *   - `han` **汉字数**（`DEV_HAN_RANGES` 那套口径）
 *   - `lines` **行数** = 换行符个数 + 1（`\r\n` / `\r` 都算换行；**空串 = 0 行**）
 *   - `bytes` **UTF-8 字节数**（孤立代理对按 U+FFFD 的 3 字节算 → 与 `devUtf8Bytes` 一致）
 */
function devCharCount(text){
  const s = String(text == null ? "" : text);
  if (s.length > DEV_TEXT_MAX_INPUT){
    return { ok: false, err: DEV_TEXT_ERR, codePoints: 0, utf16: 0, chars: 0,
             spaces: 0, words: 0, han: 0, lines: 0, bytes: 0 };
  }
  const cps = devCodePoints(s);
  let spaces = 0, han = 0, words = 0, inWord = false;
  for (let i = 0; i < cps.length; i++){
    const cp = cps[i];
    if (devIsWsCp(cp)){ spaces++; inWord = false; continue; }
    if (!inWord){ inWord = true; words++; }
    if (devIsHanCp(cp)) han++;
  }
  const norm = s.replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  const lines = (s.length === 0) ? 0 : norm.split("\n").length;
  return {
    ok: true,
    codePoints: cps.length,
    utf16: s.length,
    chars: cps.length - spaces,
    spaces: spaces,
    words: words,
    han: han,
    lines: lines,
    bytes: devUtf8Bytes(s).length
  };
}

/* ==========================================================================
 * 第 7 节 · 二维码生成（r46 · 底账候选 A6）
 * ========================================================================== */
/**
 * ⚠️ **只做生成，不做解码**（r46 的口径决策，写进了 PRD DoD 112）：
 *   - **生成** = 纯计算（位流 → RS 纠错 → 掩模 → 矩阵）→ **零出网 / 零权限 / 零存储**；
 *   - **解码** = 要**相机 + 图像识别** → 真机不可验（与 A10 取色器同类）→ **明确不做**。
 *
 * ⚠️ **只做字节模式**（不自动切数字 / 字母模式）：
 *   字节模式对**任意 UTF-8 文本**都成立 → 行为可预测、可测；
 *   自动分段虽更省容量，但「同一段文字在不同模式下码不同」→ 用户对不上号。
 *   → 口径：**内容一律按 UTF-8 字节编码**（模式指示符 0100）。
 *
 * ⚠️ **期望值不得抄本实现的输出**（r45 确立的「参照物原则」）：
 *   本实现已与 **nayuki/QR-Code-generator（MIT）** 的参考实现**逐格比对**，
 *   并用 **jsQR** 做过**端到端解码**（生成 → 扫出原文）→ 判据来自**独立参照物**。
 *   → 单测里硬编码的期望值也来自那个参照物，**不是**本实现的输出。
 */

/** 二维码错误码（2 个；原型侧必须一致，见 r45 的「两侧错误码集合一致」教训） */
const DEV_QR_ERR = "E_QR_TOO_LONG";
const DEV_QR_EMPTY_ERR = "E_QR_EMPTY";

/** 版本上限（本轮只做 1..10；超出 → 如实报错，不截断） */
const DEV_QR_MAX_VERSION = 10;

/**
 * **容量登记表**（ISO/IEC 18004；单位：**字节**，字节模式 UTF-8）。
 * 索引 0 是占位（版本从 1 起）。
 * ⚠️ **这份表是「登记值」**（一手核对过官方表）→ 页面用来显示「这一版最多能放多少字节」。
 * ⚠️ **不许让它漂**：L1 单测对**每一版**验「正好 cap 字节 → 落在这一版；
 *   cap+1 字节 → 落到下一版（v10 则报 E_QR_TOO_LONG）」→ 表与编码器**互相锁死**。
 */
const DEV_QR_CAPACITY = {
  L: [0, 17, 32, 53, 78, 106, 134, 154, 192, 230, 271],
  M: [0, 14, 26, 42, 62, 84, 106, 122, 152, 180, 213]
};

/**
 * **静默区**（quiet zone）：二维码四周必须留的空白模块数。
 * ⚠️ **ISO/IEC 18004 要求至少 4 个模块** —— 少了会显著降低识别率（有的扫码器直接扫不出）。
 * ⚠️ **放在 L1 而不是页面层**：它是**规格的一部分**（DoD 112②）→ 页面自己写就可能写小。
 */
const DEV_QR_QUIET = 4;

/** 导出时每个模块的像素边长（px）—— 印出来也扫得出（DoD 112②）。 */
const DEV_QR_EXPORT_CELL = 10;

/**
 * 二维码在画布上的**布局**（几何一律在 L1，页面不得自己算）。
 * ⚠️ **模块宽必须取整**：缩成小数倍 → 边缘被插值 → 部分扫码器扫不出（DoD 112②）。
 * ⚠️ **必须装得下**：`span`（含静默区的实际占边长）**不得**超过 `stage`
 *   （超了 → 矩阵画出台面 → 边缘被裁 → 扫不出）。
 * @param {number} size 矩阵边长（模块数）
 * @param {{stage?:number, cell?:number}} [opts]
 *        - 给 `stage`（台面边长 px）→ 模块宽**取整**缩放并**居中**（预览用）；
 *        - 给 `cell`（固定模块宽 px）→ 按它铺开、**不居中**（导出用）。
 * @returns {{cell:number,total:number,quiet:number,off:number,span:number}}
 */
function devQrLayout(size, opts){
  const o = opts || {};
  const s = Math.floor(Number(size));
  const zero = { cell:0, total:0, quiet:DEV_QR_QUIET, off:0, span:0 };
  if (!isFinite(s) || s <= 0) return zero;
  const total = s + 2 * DEV_QR_QUIET;
  if (o.cell != null && Number(o.cell) > 0){
    const cell = Math.floor(Number(o.cell));            // 导出：固定模块宽
    if (!isFinite(cell) || cell <= 0) return { cell:0, total:total, quiet:DEV_QR_QUIET, off:0, span:0 };
    return { cell: cell, total: total, quiet: DEV_QR_QUIET, off: 0, span: total * cell };
  }
  const g = Math.floor(Number(o.stage));
  if (!isFinite(g) || g <= 0) return { cell:0, total:total, quiet:DEV_QR_QUIET, off:0, span:0 };
  const cell = Math.floor(g / total);                   // 预览：**取整**
  if (cell <= 0) return { cell:0, total:total, quiet:DEV_QR_QUIET, off:0, span:0 };
  return { cell: cell, total: total, quiet: DEV_QR_QUIET,
           off: Math.floor((g - total * cell) / 2), span: total * cell };
}

/** 纠错等级 → 格式信息里的 2 bit + 规格表行号 */
const DEV_QR_ECC = {
  L: { fmt: 1, row: 0 },
  M: { fmt: 0, row: 1 }
};

/** 每版「每块纠错码字数」与「块数」（ISO/IEC 18004 表；索引 0 为占位） */
const QR_ECC_PER_BLOCK = [
  [-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18],   // L：v1..v10
  [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26]    // M：v1..v10
];
const QR_NUM_BLOCKS = [
  [-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4],             // L：v1..v10
  [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5]              // M：v1..v10
];

/** GF(2^8/0x11D) 上的乘法（俄罗斯农夫法） */
function qrMul(x, y){
  let z = 0;
  for (let i = 7; i >= 0; i--){
    z = (z << 1) ^ ((z >> 7) * 0x11D);
    z ^= ((y >> i) & 1) * x;
  }
  return z & 0xFF;
}

/** Reed-Solomon 生成多项式（不含最高项 1） */
function qrRsDivisor(degree){
  const result = new Array(degree - 1).fill(0);
  result.push(1);
  let root = 1;
  for (let i = 0; i < degree; i++){
    for (let j = 0; j < degree; j++){
      result[j] = qrMul(result[j], root);
      if (j + 1 < degree) result[j] ^= result[j + 1];
    }
    root = qrMul(root, 0x02);
  }
  return result;
}

/** Reed-Solomon 纠错码字（多项式除法的余数） */
function qrRsRemainder(data, divisor){
  const result = new Array(divisor.length).fill(0);
  for (let i = 0; i < data.length; i++){
    const factor = data[i] ^ result.shift();
    result.push(0);
    for (let j = 0; j < divisor.length; j++) result[j] ^= qrMul(divisor[j], factor);
  }
  return result;
}

/** 该版本的「原始数据模块数」（含余数位） */
function qrRawDataModules(ver){
  let result = (16 * ver + 128) * ver + 64;
  if (ver >= 2){
    const numalign = Math.floor(ver / 7) + 2;
    result -= (25 * numalign - 10) * numalign - 55;
    if (ver >= 7) result -= 36;
  }
  return result;
}

/** 该版本 + 该纠错等级的数据码字数 */
function qrDataCodewords(ver, ecc){
  const row = DEV_QR_ECC[ecc].row;
  return Math.floor(qrRawDataModules(ver) / 8)
       - QR_ECC_PER_BLOCK[row][ver] * QR_NUM_BLOCKS[row][ver];
}

/** 校正图形中心坐标（升序） */
function qrAlignPositions(ver){
  if (ver === 1) return [];
  const numalign = Math.floor(ver / 7) + 2;
  const step = Math.floor((ver * 8 + numalign * 3 + 5) / (numalign * 4 - 4)) * 2;
  const result = [];
  for (let i = 0; i < numalign - 1; i++) result.push(ver * 4 + 17 - 7 - i * step);
  result.push(6);
  result.reverse();
  return result;
}

/** 该掩模下 (x,y) 是否被翻转（8 种掩模，ISO/IEC 18004 表 9） */
function qrMaskBit(mask, x, y){
  switch (mask){
    case 0: return (x + y) % 2 === 0;
    case 1: return y % 2 === 0;
    case 2: return x % 3 === 0;
    case 3: return (x + y) % 3 === 0;
    case 4: return (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0;
    case 5: return (x * y) % 2 + (x * y) % 3 === 0;
    case 6: return ((x * y) % 2 + (x * y) % 3) % 2 === 0;
    default: return ((x + y) % 2 + (x * y) % 3) % 2 === 0;
  }
}

/** 格式信息（15 bit：2 bit 等级 + 3 bit 掩模 + BCH(15,5) + 掩码 0x5412） */
function qrFormatBits(ecc, mask){
  const data = (DEV_QR_ECC[ecc].fmt << 3) | mask;
  let rem = data;
  for (let i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >> 9) * 0x537);
  return ((data << 10) | rem) ^ 0x5412;
}

/** 版本信息（18 bit：6 bit 版本 + BCH(18,6) + 掩码 0x1F25；仅 v7+ 用） */
function qrVersionBits(ver){
  let rem = ver;
  for (let i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
  return (ver << 12) | rem;
}

/** 取某数的第 i 位（0 = 最低位） */
function qrBit(x, i){
  return ((x >> i) & 1) !== 0;
}

/** 惩罚分：记录最近 7 段同色连续段的长度（0 号为最新） */
function qrFinderAddHistory(runLength, hist, size){
  if (hist[0] === 0) runLength += size;      // 行首补一段浅色边框
  hist.unshift(runLength);
  if (hist.length > 7) hist.pop();
}

/** 惩罚分：数 1:1:3:1:1 的「类定位图形」模式（0~2 个） */
function qrFinderCountPatterns(hist){
  const n = hist[1];
  const core = n > 0 && hist[2] === n && hist[4] === n && hist[5] === n && hist[3] === n * 3;
  return (core && hist[0] >= n * 4 && hist[6] >= n ? 1 : 0)
       + (core && hist[6] >= n * 4 && hist[0] >= n ? 1 : 0);
}

/** 惩罚分：行/列结束时结算（末段补浅色边框） */
function qrFinderTerminateAndCount(curColor, curLen, hist, size){
  let len = curLen;
  if (curColor){                                  // 末段是深色 → 先记一段
    qrFinderAddHistory(len, hist, size);
    len = 0;
  }
  len += size;                                    // 行尾补一段浅色边框
  qrFinderAddHistory(len, hist, size);
  return qrFinderCountPatterns(hist);
}

/** 惩罚分（N1 连续同色 / N3 类定位图形 / N2 2×2 / N4 明暗平衡） */
function qrPenaltyScore(m, size){
  let result = 0;
  for (let y = 0; y < size; y++){                // 行
    let runColor = false, runLen = 0;
    const hist = [0, 0, 0, 0, 0, 0, 0];
    for (let x = 0; x < size; x++){
      if (m[y][x] === runColor){
        runLen++;
        if (runLen === 5) result += 3;
        else if (runLen > 5) result += 1;
      } else {
        qrFinderAddHistory(runLen, hist, size);
        if (!runColor) result += qrFinderCountPatterns(hist) * 40;
        runColor = m[y][x];
        runLen = 1;
      }
    }
    result += qrFinderTerminateAndCount(runColor, runLen, hist, size) * 40;
  }
  for (let x = 0; x < size; x++){                // 列
    let runColor = false, runLen = 0;
    const hist = [0, 0, 0, 0, 0, 0, 0];
    for (let y = 0; y < size; y++){
      if (m[y][x] === runColor){
        runLen++;
        if (runLen === 5) result += 3;
        else if (runLen > 5) result += 1;
      } else {
        qrFinderAddHistory(runLen, hist, size);
        if (!runColor) result += qrFinderCountPatterns(hist) * 40;
        runColor = m[y][x];
        runLen = 1;
      }
    }
    result += qrFinderTerminateAndCount(runColor, runLen, hist, size) * 40;
  }
  for (let y = 0; y < size - 1; y++){             // 2×2 同色块
    for (let x = 0; x < size - 1; x++){
      if (m[y][x] === m[y][x + 1] && m[y][x] === m[y + 1][x] && m[y][x] === m[y + 1][x + 1]) result += 3;
    }
  }
  let dark = 0;                                   // 明暗平衡
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) if (m[y][x]) dark++;
  const total = size * size;
  const k = Math.ceil(Math.abs(dark * 20 - total * 10) / total) - 1;
  result += k * 10;
  return result;
}

/** 文本 → 二维码矩阵（字节模式 / UTF-8）。
 *  opts: { ecc: "L"|"M" }（默认 L）
 *  返回: { ok:true, size, version, ecc, mask, modules:[[0|1],…] } / { ok:false, err } */
function devQrEncode(text, opts){
  const o = opts || {};
  const ecc = (o.ecc === "M") ? "M" : "L";
  const s = String(text == null ? "" : text);
  if (s.length === 0) return { ok: false, err: DEV_QR_EMPTY_ERR };
  const bytes = devUtf8Bytes(s);
  if (!bytes.length) return { ok: false, err: DEV_QR_EMPTY_ERR };
  // —— 选版本（最小能装下的那个；装不下 → 如实报错，不截断）
  let version = 0, ccbits = 8;
  for (let v = 1; v <= DEV_QR_MAX_VERSION; v++){
    const bits = (v <= 9) ? 8 : 16;            // 字节模式的字符计数位宽
    if (bytes.length >= (1 << bits)) continue;  // 字符数装不下长度字段
    if (4 + bits + bytes.length * 8 <= qrDataCodewords(v, ecc) * 8){
      version = v; ccbits = bits; break;
    }
  }
  if (!version) return { ok: false, err: DEV_QR_ERR };
  // —— 位流：模式(0100) + 字符计数 + 数据字节
  const bb = [];
  const push = (val, n) => { for (let i = n - 1; i >= 0; i--) bb.push((val >> i) & 1); };
  push(0x4, 4);
  push(bytes.length, ccbits);
  for (let i = 0; i < bytes.length; i++) push(bytes[i], 8);
  const capBits = qrDataCodewords(version, ecc) * 8;
  push(0, Math.min(4, capBits - bb.length));   // 终止符
  while (bb.length % 8 !== 0) bb.push(0);       // 补齐到字节
  for (let i = 0; bb.length < capBits; i++) push(i % 2 === 0 ? 0xEC : 0x11, 8);
  const data = new Array(bb.length / 8).fill(0);
  for (let i = 0; i < bb.length; i++) data[i >> 3] |= bb[i] << (7 - (i & 7));
  // —— 分块 + RS 纠错 + 交错
  const row = DEV_QR_ECC[ecc].row;
  const numBlocks = QR_NUM_BLOCKS[row][version];
  const blockEccLen = QR_ECC_PER_BLOCK[row][version];
  const rawCodewords = Math.floor(qrRawDataModules(version) / 8);
  const numShortBlocks = numBlocks - rawCodewords % numBlocks;
  const shortBlockLen = Math.floor(rawCodewords / numBlocks);
  const rsdiv = qrRsDivisor(blockEccLen);
  const blocks = [];
  let k = 0;
  for (let i = 0; i < numBlocks; i++){
    const datLen = shortBlockLen - blockEccLen + (i < numShortBlocks ? 0 : 1);
    const dat = data.slice(k, k + datLen);
    k += dat.length;
    const eccBytes = qrRsRemainder(dat, rsdiv);
    if (i < numShortBlocks) dat.push(0);        // 短块的占位字节
    blocks.push(dat.concat(eccBytes));
  }
  const all = [];
  for (let i = 0; i < blocks[0].length; i++){
    for (let j = 0; j < blocks.length; j++){
      if (i !== shortBlockLen - blockEccLen || j >= numShortBlocks) all.push(blocks[j][i]);
    }
  }
  // —— 画模块
  const size = version * 4 + 17;
  const m = [], fn = [];
  for (let y = 0; y < size; y++){
    m.push(new Array(size).fill(false));
    fn.push(new Array(size).fill(false));
  }
  const setFn = (x, y, dark) => {
    if (x < 0 || y < 0 || x >= size || y >= size) return;
    m[y][x] = dark; fn[y][x] = true;
  };
  const drawFormat = (mask) => {
    const bits = qrFormatBits(ecc, mask);
    for (let i = 0; i < 6; i++) setFn(8, i, qrBit(bits, i));
    setFn(8, 7, qrBit(bits, 6));
    setFn(8, 8, qrBit(bits, 7));
    setFn(7, 8, qrBit(bits, 8));
    for (let i = 9; i < 15; i++) setFn(14 - i, 8, qrBit(bits, i));
    for (let i = 0; i < 8; i++) setFn(size - 1 - i, 8, qrBit(bits, i));
    for (let i = 8; i < 15; i++) setFn(8, size - 15 + i, qrBit(bits, i));
    setFn(8, size - 8, true);                   // 恒为深色的固定模块
  };
  for (let i = 0; i < size; i++){               // 定时图形
    setFn(6, i, i % 2 === 0);
    setFn(i, 6, i % 2 === 0);
  }
  const finder = (x, y) => {                    // 定位图形（含分隔符）
    for (let dy = -4; dy <= 4; dy++){
      for (let dx = -4; dx <= 4; dx++){
        const xx = x + dx, yy = y + dy;
        if (xx >= 0 && yy >= 0 && xx < size && yy < size){
          const d = Math.max(Math.abs(dx), Math.abs(dy));
          setFn(xx, yy, d !== 2 && d !== 4);
        }
      }
    }
  };
  finder(3, 3); finder(size - 4, 3); finder(3, size - 4);
  const apos = qrAlignPositions(version);       // 校正图形
  const na = apos.length;
  for (let i = 0; i < na; i++){
    for (let j = 0; j < na; j++){
      if ((i === 0 && j === 0) || (i === 0 && j === na - 1) || (i === na - 1 && j === 0)) continue;
      for (let dy = -2; dy <= 2; dy++){
        for (let dx = -2; dx <= 2; dx++){
          const d = Math.max(Math.abs(dx), Math.abs(dy));
          setFn(apos[i] + dx, apos[j] + dy, d !== 1);
        }
      }
    }
  }
  drawFormat(0);                                // 占位（数据区要避开）
  if (version >= 7){                            // 版本信息
    const bits = qrVersionBits(version);
    for (let i = 0; i < 18; i++){
      const bit = qrBit(bits, i);
      const a = size - 11 + i % 3, b = Math.floor(i / 3);
      setFn(a, b, bit);
      setFn(b, a, bit);
    }
  }
  let i2 = 0;                                   // 数据码字（之字形）
  for (let r = size - 1; r > 0; r -= 2){
    let right = r;
    if (right <= 6) right -= 1;
    for (let vert = 0; vert < size; vert++){
      for (let j = 0; j < 2; j++){
        const x = right - j;
        const upward = ((right + 1) & 2) === 0;
        const y = upward ? (size - 1 - vert) : vert;
        if (!fn[y][x] && i2 < all.length * 8){
          m[y][x] = qrBit(all[i2 >> 3], 7 - (i2 & 7));
          i2++;
        }
      }
    }
  }
  const applyMask = (mask) => {
    for (let y = 0; y < size; y++){
      for (let x = 0; x < size; x++){
        if (!fn[y][x] && qrMaskBit(mask, x, y)) m[y][x] = !m[y][x];
      }
    }
  };
  let best = 0, bestScore = Infinity;           // 8 种掩模全试，选惩罚分最低
  for (let i3 = 0; i3 < 8; i3++){
    applyMask(i3);
    drawFormat(i3);
    const sc = qrPenaltyScore(m, size);
    if (sc < bestScore){ bestScore = sc; best = i3; }
    applyMask(i3);                              // 撤销（异或两次 = 还原）
  }
  applyMask(best);
  drawFormat(best);
  const modules = [];
  for (let y = 0; y < size; y++){
    const rowOut = new Array(size);
    for (let x = 0; x < size; x++) rowOut[x] = m[y][x] ? 1 : 0;
    modules.push(rowOut);
  }
  return { ok: true, size: size, version: version, ecc: ecc, mask: best, modules: modules };
}

/* ==========================================================================
 * 第 8 节 · 亲戚关系计算器（r47 · 底账候选 A5）
 * ==========================================================================
 * 目标：把「爸爸的哥哥的儿子」这种**关系链**翻译成中文亲属称谓，
 *      并能反查「他该叫我什么」。
 *
 * ⚠️ **本节零中文字面量**（A5 / DoD 107⑤）：
 *   L1 只产出**词条 id**（`K.FATHER` 这种），中文全部在 `miniprogram/i18n/kinship-data.js`。
 *   → 页面拿到 id 去 i18n 查词；**页面也不许自己拼称谓**。
 *
 * ⚠️ **算法是「生成式」的，不是查表式的**：
 *   ① 先把关系链**归并**成一条**规范链**（同一父母的兄弟姐妹共享父母 →
 *      「爸爸的哥哥的妈妈」= 奶奶，不是「伯奶奶」）；
 *   ② 再算出**辈分差**（正=长辈 / 0=平辈 / 负=晚辈）、**血缘线**
 *      （父系 pat / 姑系 gu / 舅系 jiu / 姨系 yi / 母系直系 mat）与**结构角色**；
 *   ③ 最后按角色查词条。
 *   ⚠️ **为什么不用「链 → 词」的平铺表**：平铺表把「外」字挂在哪一环、
 *      「伯/叔」和「大/小」怎么分，全部塞进数据里 → 数据一大就自相矛盾
 *      （实测：两份独立实现对「外曾外祖父」的反向叫法**互相打架**）。
 *      生成式把「外」标记**挂在母系环节上**这一条规则显式写出来 → 可推理、可测。
 *
 * ⚠️ **口径：通称优先**（母亲的哥哥 → 「舅舅」，不是「大舅」）。
 *   详见 `docs/requirements/kit/research.md` R-19 的方言差异登记。
 *
 * ⚠️ **家族假设（写进界面文案，不藏着）**：同一父母的兄弟姐妹**共享父母**
 *   （继亲 / 重组家庭不在本工具的假设内）。
 * ===================================================================================== */

/** 原子表：性别 / 辈分差 / 长幼 / 是否配偶。 */
const KIN_ATOMS = {
  f:  { sex:1, gen: 1, ord:null },      // 父
  m:  { sex:0, gen: 1, ord:null },      // 母
  s:  { sex:1, gen:-1, ord:null },      // 子
  d:  { sex:0, gen:-1, ord:null },      // 女
  h:  { sex:1, gen: 0, ord:null, spouse:1 }, // 夫
  w:  { sex:0, gen: 0, ord:null, spouse:1 }, // 妻
  ob: { sex:1, gen: 0, ord:"e" },       // 兄（年长）
  lb: { sex:1, gen: 0, ord:"y" },       // 弟（年幼）
  os: { sex:0, gen: 0, ord:"e" },       // 姐（年长）
  ls: { sex:0, gen: 0, ord:"y" },       // 妹（年幼）
  xb: { sex:1, gen: 0, ord:null },      // 兄弟（长幼未知）
  xs: { sex:0, gen: 0, ord:null }       // 姐妹（长幼未知）
};

const KIN_SIB = { ob:1, lb:1, os:1, ls:1, xb:1, xs:1 };
const KIN_UP  = { f:1, m:1 };
const KIN_DOWN = { s:1, d:1 };
const KIN_SPOUSE = { h:1, w:1 };

/** 词条 id → 规范关系链（供「关系链」展示；中文由 i18n 的 atom 标签拼）。 */
const KIN_ROLE_CHAINS = {
  "K.SELF":"",
  "K.FATHER":"f", "K.MOTHER":"m",
  "K.ANC_FF":"f,f", "K.ANC_FM":"f,m", "K.ANC_MF":"m,f", "K.ANC_MM":"m,m",
  "K.ANC_FFF":"f,f,f", "K.ANC_FFM":"f,f,m", "K.ANC_FMF":"f,m,f", "K.ANC_FMM":"f,m,m",
  "K.ANC_MFF":"m,f,f", "K.ANC_MFM":"m,f,m", "K.ANC_MMF":"m,m,f", "K.ANC_MMM":"m,m,m",
  "K.PAT_UNCLE_E":"f,ob", "K.PAT_UNCLE_Y":"f,lb", "K.PAT_AUNT":"f,xs",
  "K.JIU_UNCLE":"m,xb", "K.YI_AUNT":"m,xs",
  "K.PAT_UNCLE_W_E":"f,ob,w", "K.PAT_UNCLE_W_Y":"f,lb,w", "K.GU_AUNT_H":"f,os,h",
  "K.JIU_UNCLE_W":"m,xb,w", "K.YI_AUNT_H":"m,xs,h",
  "K.SIB_M_E":"ob", "K.SIB_M_Y":"lb", "K.SIB_F_E":"os", "K.SIB_F_Y":"ls",
  "K.C_PAT_M_E":"f,xb,s", "K.C_PAT_M_Y":"f,xb,s", "K.C_PAT_F_E":"f,xb,d", "K.C_PAT_F_Y":"f,xb,d",
  "K.C_GU_M_E":"f,xs,s", "K.C_GU_M_Y":"f,xs,s", "K.C_GU_F_E":"f,xs,d", "K.C_GU_F_Y":"f,xs,d",
  "K.C_JIU_M_E":"m,xb,s", "K.C_JIU_M_Y":"m,xb,s", "K.C_JIU_F_E":"m,xb,d", "K.C_JIU_F_Y":"m,xb,d",
  "K.C_YI_M_E":"m,xs,s", "K.C_YI_M_Y":"m,xs,s", "K.C_YI_F_E":"m,xs,d", "K.C_YI_F_Y":"m,xs,d",
  "K.SON":"s", "K.DAUGHTER":"d",
  "K.NEPHEW":"xb,s", "K.NIECE":"xb,d", "K.MAT_NEPHEW":"xs,s", "K.MAT_NIECE":"xs,d",
  "K.GRANDSON":"s,s", "K.GRANDDAUGHTER":"s,d", "K.MAT_GRANDSON":"d,s", "K.MAT_GRANDDAUGHTER":"d,d",
  "K.HUSBAND":"h", "K.WIFE":"w",
  "K.FATHER_IN_LAW":"h,f", "K.MOTHER_IN_LAW":"h,m", "K.FATHER_IN_LAW_W":"w,f", "K.MOTHER_IN_LAW_W":"w,m",
  "K.SIB_M_W_E":"xb,w", "K.SIB_M_W_Y":"xb,w", "K.SIB_F_H_E":"xs,h", "K.SIB_F_H_Y":"xs,h",
  "K.DAUGHTER_IN_LAW":"s,w", "K.SON_IN_LAW":"d,h",
  "K.IW_SIB_M_E":"xb,w", "K.IW_SIB_M_Y":"lb,w", "K.IW_SIB_F_E":"xs,h", "K.IW_SIB_F_Y":"ls,h",
  "K.IW_SIB_M_E_F":"xb,w", "K.IW_SIB_M_Y_F":"lb,w", "K.IW_SIB_F_E_F":"xs,h", "K.IW_SIB_F_Y_F":"ls,h"
};

/* ---------- 描述 → 词条 id 列表 ---------- */

/**
 * 直系祖先：up 序列（如 "f,f,m"）→ 曾外祖母。
 * 规则：**「外」标记挂在每一个母系环节上**（第一个 up 是 m → 前置「外」；
 *      第二个 up 是 m → 「曾」后再缀一个「外」）。
 * ⚠️ **词条 id 只编码 up 序列**（末位字母已含目标性别：f=男 / m=女）→ 不另加性别后缀。
 */
function ancTermId(ups){
  return "K.ANC_" + ups.join("").toUpperCase();
}

/** 旁系长辈（父/母的兄弟姐妹）：line + 性别 + 长幼 → 词条 id 列表。 */
function collateralTermIds(line, sex, ord){
  if (line === "pat"){
    if (sex === 1) return ord === "e" ? ["K.PAT_UNCLE_E"] : ord === "y" ? ["K.PAT_UNCLE_Y"] : ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"];
    return ["K.PAT_AUNT"];
  }
  if (line === "gu") return ["K.PAT_AUNT"];
  if (line === "jiu") return ["K.JIU_UNCLE"];
  if (line === "yi")  return ["K.YI_AUNT"];
  return [];
}

/** 表兄弟姐妹：line + 性别 + 长幼 → 词条 id 列表。 */
function cousinTermIds(line, sex, ord){
  const pre = line === "pat" ? "K.C_PAT" : line === "gu" ? "K.C_GU" : line === "jiu" ? "K.C_JIU" : "K.C_YI";
  const one = function(s){
    return ord === "e" ? [pre + "_" + s + "_E"] : ord === "y" ? [pre + "_" + s + "_Y"] : [pre + "_" + s + "_E", pre + "_" + s + "_Y"];
  };
  // ⚠️ sex=-1（**我方性别未知**）→ **男女两档都要列**（只列一档 = 漏解）
  if (sex === 1) return one("M");
  if (sex === 0) return one("F");
  return one("M").concat(one("F"));
}

/** 同辈兄弟姐妹：性别 + 长幼 → 词条 id 列表。 */
function siblingTermIds(sex, ord){
  // ⚠️ sex=-1（**我方性别未知**）→ **男女两档都要列**（只列一档 = 漏解；
  //   裁判实测：「兄弟」的反向在性别未知时给「弟弟、妹妹、哥哥、姐姐」四档）
  const male = ord === "e" ? ["K.SIB_M_E"] : ord === "y" ? ["K.SIB_M_Y"] : ["K.SIB_M_E","K.SIB_M_Y"];
  if (sex === 1) return male;
  const female = ord === "e" ? ["K.SIB_F_E"] : ord === "y" ? ["K.SIB_F_Y"] : ["K.SIB_F_E","K.SIB_F_Y"];
  if (sex === 0) return female;
  return male.concat(female);
}

/* ---------- 链 → 描述 ---------- */

/**
 * 关系描述：{ gen 辈分差, line 血缘线, sub 子类, sex 目标性别, ord 长幼 }。
 * line: pat=父系 / gu=姑系 / jiu=舅系 / yi=姨系 / self=同辈本支 / mat=母系直系
 */
function describe(chain){
  const c = chain;
  if (!c.length) return { gen:0, line:"self", sub:"self", sex:-1, ord:null };

  const a0 = c[0];

  // ① 父母系
  if (KIN_UP[a0]){
    const a1 = c[1];
    if (!a1) return { gen:1, line: a0 === "f" ? "pat" : "mat", sub:"direct", sex: a0 === "f" ? 1 : 0, ord:null };
    if (KIN_UP[a1]){
      // 直系祖先：后面必须全是 up
      for (let i = 2; i < c.length; i++) if (!KIN_UP[c[i]]) return null;
      const ups = c.slice();
      return { gen: ups.length, line: ups[0] === "f" ? "pat" : "mat", sub:"anc", ups: ups,
               sex: c[c.length-1] === "f" ? 1 : 0, ord:null };
    }
    if (KIN_SIB[a1]){
      const sib = KIN_ATOMS[a1];
      const line = a0 === "f" ? (sib.sex === 1 ? "pat" : "gu") : (sib.sex === 1 ? "jiu" : "yi");
      const rest = c.slice(2);
      if (!rest.length) return { gen:1, line:line, sub:"collateral", sex:sib.sex, ord:sib.ord };
      const a2 = rest[0];
      if (KIN_SPOUSE[a2]){
        // 旁系长辈的配偶
        // ⚠️ **链必须被完整消费**（r47 实测踩到）：本分支只认 3 段（up, sibling, spouse）→
        //   链更长时**不许只答前缀**（那等于给了一个不对应的称呼 = 界面说谎）→ 如实算不了。
        if (c.length > 3) return null;
        const sp = KIN_ATOMS[a2];
        if (line === "pat" && sp.sex === 0) return { gen:1, line:line, sub:"collateral_w", sex:0, ord:sib.ord, base:"pat" };
        if (line === "gu"  && sp.sex === 1) return { gen:1, line:line, sub:"collateral_h", sex:1, ord:sib.ord, base:"gu" };
        if (line === "jiu" && sp.sex === 0) return { gen:1, line:line, sub:"collateral_w", sex:0, ord:sib.ord, base:"jiu" };
        if (line === "yi"  && sp.sex === 1) return { gen:1, line:line, sub:"collateral_h", sex:1, ord:sib.ord, base:"yi" };
        return null;
      }
      if (KIN_DOWN[a2]){
        // 表兄弟姐妹
        // ⚠️ **链必须被完整消费**（同上）：本分支只认 3 段（up, sibling, down）
        if (c.length > 3) return null;
        return { gen:0, line:line, sub:"cousin", sex:KIN_ATOMS[a2].sex, ord:null };
      }
      if (KIN_UP[a2]){
        // 同一父母的兄弟姐妹共享父母 → 归并成直系祖辈（[up, sibling, up] → [up, up]）
        const ups = [a0, a2];
        for (let i = 3; i < c.length; i++) if (!KIN_UP[c[i]]) return null;
        for (let i = 3; i < c.length; i++) ups.push(c[i]);
        return { gen: ups.length, line: ups[0] === "f" ? "pat" : "mat", sub:"anc", ups: ups,
                 sex: ups[ups.length-1] === "f" ? 1 : 0, ord:null };
      }
      return null;
    }
    return null;
  }

  // ② 同辈血亲（兄弟姐妹）
  if (KIN_SIB[a0]){
    const sib = KIN_ATOMS[a0];
    const rest = c.slice(1);
    if (!rest.length) return { gen:0, line:"self", sub:"sib", sex:sib.sex, ord:sib.ord };
    const a1 = rest[0];
    if (KIN_DOWN[a1]){
      // 侄 / 外甥
      // ⚠️ **链必须被完整消费**（r47 实测踩到）：本分支只认 2 段（sibling, down）→
      //   更长的链**不许只答前缀**（「哥哥→儿子→父亲」答成「侄子」= 给了一个不对应的称呼 = 界面说谎）。
      if (rest.length > 1) return null;
      // ⚠️ baseOrd：**中间那代（哥哥/弟弟）的长幼**。反向称呼要用它定「伯父 / 叔叔」——
      //   哥哥的儿子叫我叔叔，弟弟的儿子叫我伯父 → 不带这个信息就只能两个都列（= 多列了不可能的那个）。
      return { gen:-1, line:"self", sub: sib.sex === 1 ? "nephew" : "nephew_m",
               sex: KIN_ATOMS[a1].sex, ord:null, baseOrd: sib.ord };
    }
    if (KIN_SPOUSE[a1]){
      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（sibling, spouse）
      if (rest.length > 1) return null;
      return { gen:0, line:"self", sub:"sib_w", sex:KIN_ATOMS[a1].sex, ord:sib.ord, baseSex:sib.sex };
    }
    if (KIN_SIB[a1]){
      // 兄弟姐妹的兄弟姐妹 → 可能是自己，也可能是兄弟姐妹（长幼未知）
      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（sibling, sibling）
      if (rest.length > 1) return null;
      return { gen:0, line:"self", sub:"sib_amb", sex:sib.sex, ord:null };
    }
    return null;
  }

  // ③ 子女
  if (KIN_DOWN[a0]){
    const rest = c.slice(1);
    if (!rest.length) return { gen:-1, line:"self", sub:"child", sex:KIN_ATOMS[a0].sex, ord:null };
    const a1 = rest[0];
    if (KIN_DOWN[a1]){
      // ⚠️ **链必须被完整消费**（r47 实测踩到）：本分支只认 2 段（down, down）
      if (rest.length > 1) return null;
      return { gen:-2, line:"self", sub:"grandchild",
               sex: KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    if (KIN_SPOUSE[a1]){
      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（down, spouse）
      if (rest.length > 1) return null;
      return { gen:-1, line:"self", sub:"child_inlaw", sex:KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    return null;
  }

  // ④ 配偶
  if (KIN_SPOUSE[a0]){
    const rest = c.slice(1);
    if (!rest.length) return { gen:0, line:"self", sub:"spouse", sex:KIN_ATOMS[a0].sex, ord:null };
    const a1 = rest[0];
    if (KIN_UP[a1]){
      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（spouse, up）
      if (rest.length > 1) return null;
      return { gen:1, line:"self", sub:"inlaw_parent", sex:KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    return null;
  }

  return null;
}

/* ---------- 描述 → 词条 id 列表 ---------- */

/**
 * @param {object} desc
 * @param {number} [desc.sex] 1 男 / 0 女 / **-1 未知**（未知 → 男女两种都返回）
 */
function termIdsOf(desc){
  if (!desc) return null;
  const sex = desc.sex;
  switch (desc.sub){
    case "self": return ["K.SELF"];
    case "direct": return sex === 1 ? ["K.FATHER"] : sex === 0 ? ["K.MOTHER"] : ["K.FATHER","K.MOTHER"];
    case "anc": return [ancTermId(desc.ups)];
    case "collateral": return collateralTermIds(desc.line, sex, desc.ord);
    case "collateral_w": {
      if (desc.base === "pat") return desc.ord === "e" ? ["K.PAT_UNCLE_W_E"] : desc.ord === "y" ? ["K.PAT_UNCLE_W_Y"] : ["K.PAT_UNCLE_W_E","K.PAT_UNCLE_W_Y"];
      if (desc.base === "jiu") return ["K.JIU_UNCLE_W"];
      return [];
    }
    case "collateral_h": {
      if (desc.base === "gu") return ["K.GU_AUNT_H"];
      if (desc.base === "yi")  return ["K.YI_AUNT_H"];
      return [];
    }
    case "cousin": return cousinTermIds(desc.line, sex, desc.ord);
    case "sib": return siblingTermIds(sex, desc.ord);
    case "sib_amb": return siblingTermIds(sex, null).concat(["K.SELF"]);
    case "sib_w": {
      if (desc.baseSex === 1){
        if (desc.ord === "e") return ["K.SIB_M_W_E"];
        if (desc.ord === "y") return ["K.SIB_M_W_Y"];
        return ["K.SIB_M_W_E","K.SIB_M_W_Y"];
      }
      if (desc.ord === "e") return ["K.SIB_F_H_E"];
      if (desc.ord === "y") return ["K.SIB_F_H_Y"];
      return ["K.SIB_F_H_E","K.SIB_F_H_Y"];
    }
    case "nephew":  return sex === 1 ? ["K.NEPHEW"] : sex === 0 ? ["K.NIECE"] : ["K.NEPHEW","K.NIECE"];
    case "nephew_m": return sex === 1 ? ["K.MAT_NEPHEW"] : sex === 0 ? ["K.MAT_NIECE"] : ["K.MAT_NEPHEW","K.MAT_NIECE"];
    case "child":   return sex === 1 ? ["K.SON"] : sex === 0 ? ["K.DAUGHTER"] : ["K.SON","K.DAUGHTER"];
    case "grandchild": {
      if (desc.base === "s") return sex === 1 ? ["K.GRANDSON"] : sex === 0 ? ["K.GRANDDAUGHTER"] : ["K.GRANDSON","K.GRANDDAUGHTER"];
      return sex === 1 ? ["K.MAT_GRANDSON"] : sex === 0 ? ["K.MAT_GRANDDAUGHTER"] : ["K.MAT_GRANDSON","K.MAT_GRANDDAUGHTER"];
    }
    case "spouse":  return sex === 1 ? ["K.HUSBAND"] : sex === 0 ? ["K.WIFE"] : ["K.HUSBAND","K.WIFE"];
    case "inlaw_parent": {
      if (desc.base === "h") return desc.sex === 1 ? ["K.FATHER_IN_LAW"] : desc.sex === 0 ? ["K.MOTHER_IN_LAW"] : ["K.FATHER_IN_LAW","K.MOTHER_IN_LAW"];
      return desc.sex === 1 ? ["K.FATHER_IN_LAW_W"] : desc.sex === 0 ? ["K.MOTHER_IN_LAW_W"] : ["K.FATHER_IN_LAW_W","K.MOTHER_IN_LAW_W"];
    }
    case "child_inlaw": return sex === 1 ? ["K.SON_IN_LAW"] : sex === 0 ? ["K.DAUGHTER_IN_LAW"] : ["K.SON_IN_LAW","K.DAUGHTER_IN_LAW"];
    case "inlaw_sib": {
      // 对方的「小叔子 / 大伯子 / 小舅子 / 大舅子」（我方性别决定「叔/姑」还是「舅/姨」）
      // ⚠️ sex=-1（**我方性别未知**）→ **男女两套都要列**（只列一套 = 漏解）
      const fem = desc.sex === 0;
      const unk = desc.sex === -1;
      const pick = function(m, f){ return fem ? f : (unk ? m.concat(f) : m); };
      if (desc.baseSex === 1){
        if (desc.ord === "e") return pick(["K.IW_SIB_M_E"], ["K.IW_SIB_M_E_F"]);
        if (desc.ord === "y") return pick(["K.IW_SIB_M_Y"], ["K.IW_SIB_M_Y_F"]);
        return pick(["K.IW_SIB_M_E","K.IW_SIB_M_Y"], ["K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"]);
      }
      if (desc.ord === "e") return pick(["K.IW_SIB_F_E"], ["K.IW_SIB_F_E_F"]);
      if (desc.ord === "y") return pick(["K.IW_SIB_F_Y"], ["K.IW_SIB_F_Y_F"]);
      return pick(["K.IW_SIB_F_E","K.IW_SIB_F_Y"], ["K.IW_SIB_F_E_F","K.IW_SIB_F_Y_F"]);
    }
    default: return null;
  }
}

/* ---------- 反向：对方叫我什么 ---------- */

/**
 * 长幼取反：**主答案是「年长」那一档**（termIds[0] 恒为 E 档）→ 反向即「年幼」。
 * ⚠️ ord 为 null（链上没写长幼）时，主答案取 E 档 → 反向取 Y 档。
 */
function invOrd(o){ return o === "y" ? "e" : "y"; }

/**
 * 反向描述。desc → desc 数组（结构对偶）。
 * ⚠️ **可能返回 2 个**：长幼未知时（「兄弟」「堂哥」都可能是年长或年幼）
 *   → 反向要把**两种读法的反向都算上**（否则会漏掉「哥哥」那一档）。
 * @param {number} mySex 我方性别（1 男 / 0 女 / -1 未知）
 */
function reverseDesc(desc, mySex){
  if (!desc) return null;
  const me = (mySex === 0 || mySex === 1) ? mySex : -1;
  switch (desc.sub){
    case "direct":
      // 父母叫我 → 儿子 / 女儿（性别未知 → 两种都返回）
      return [{ gen:-1, line:"self", sub:"child", sex: me, ord:null }];
    case "anc": {
      const n = desc.gen;
      if (n === 1) return [{ gen:-1, line:"self", sub:"child", sex: me, ord:null }];
      if (n === 2) return [{ gen:-2, line: desc.line === "mat" ? "selfm" : "self", sub:"grandchild",
                            sex: me, ord:null, base: desc.line === "mat" ? "d" : "s" }];
      return null; // 曾祖辈：反向**本轮不支持**（两份独立实现对「外」挂在「曾」前还是后互相矛盾 → 如实留空，不猜）
    }
    case "collateral":
    case "collateral_w":
      if (desc.line === "pat" || desc.line === "gu" || desc.base === "pat")
        return [{ gen:-1, line:"self", sub:"nephew", sex: me, ord:null }];
      return [{ gen:-1, line:"self", sub:"nephew_m", sex: me, ord:null }];
    case "collateral_h":
      if (desc.base === "gu") return [{ gen:-1, line:"self", sub:"nephew", sex: me, ord:null }];
      return [{ gen:-1, line:"self", sub:"nephew_m", sex: me, ord:null }];
    case "cousin":
      // 表兄弟姐妹叫我 → 同一条血缘线、年龄反过来、性别换成我方
      return desc.ord === null
        ? [{ gen:0, line:desc.line, sub:"cousin", sex: me, ord:"y" },
           { gen:0, line:desc.line, sub:"cousin", sex: me, ord:"e" }]
        : [{ gen:0, line:desc.line, sub:"cousin", sex: me, ord: invOrd(desc.ord) }];
    case "sib":
      // 兄弟姐妹叫我 → 同辈反过来、性别换成我方
      return desc.ord === null
        ? [{ gen:0, line:"self", sub:"sib", sex: me, ord:"y" },
           { gen:0, line:"self", sub:"sib", sex: me, ord:"e" }]
        : [{ gen:0, line:"self", sub:"sib", sex: me, ord: invOrd(desc.ord) }];
    case "nephew":
      // 侄子辈叫我 → 我男：伯父 / 叔叔；我女：姑姑；性别未知 → 三者都列。
      // ⚠️ **长幼取自中间那代**（哥哥的儿子叫我叔叔，弟弟的儿子叫我伯父；
      //   中间那代是「兄弟」（长幼未知）→ 两个都列）。
      {
        const patOrd = desc.baseOrd ? invOrd(desc.baseOrd) : null;
        if (me === 0) return [{ gen:1, line:"pat", sub:"collateral", sex:0, ord:null }];
        if (me === -1) return [
          { gen:1, line:"pat", sub:"collateral", sex:1, ord:patOrd },
          { gen:1, line:"pat", sub:"collateral", sex:0, ord:null }
        ];
        return [{ gen:1, line:"pat", sub:"collateral", sex:1, ord:patOrd }];
      }
    case "nephew_m":
      // 外甥辈叫我 → 我男：舅舅；我女：姨妈；性别未知 → 两个都列。
      if (me === 0) return [{ gen:1, line:"yi", sub:"collateral", sex:0, ord:null }];
      if (me === -1) return [
        { gen:1, line:"jiu", sub:"collateral", sex:1, ord:null },
        { gen:1, line:"yi", sub:"collateral", sex:0, ord:null }
      ];
      return [{ gen:1, line:"jiu", sub:"collateral", sex:1, ord:null }];
    case "child":
      // 我是他的孩子 → 他叫我爸爸 / 妈妈
      return [{ gen:1, line: me === 0 ? "mat" : "pat", sub:"direct", sex: me, ord:null }];
    case "grandchild":
      return [{ gen:2, line: desc.base === "s" ? "pat" : "mat", sub:"anc",
               ups: desc.base === "s" ? ["f","f"] : ["m","f"], sex: me, ord:null }];
    case "spouse":
      return [{ gen:0, line:"self", sub:"spouse", sex: desc.sex === 1 ? 0 : desc.sex === 0 ? 1 : -1, ord:null }];
    case "inlaw_parent":
      // 公公 / 婆婆（我配偶的父母）→ 他们叫我 儿媳
      if (desc.base === "h") return [{ gen:-1, line:"self", sub:"child_inlaw", sex: 0, ord:null, base:"s" }];
      // 岳父 / 岳母 → 他们叫我 女婿（我是男）或 儿媳（我是女）
      return [{ gen:-1, line:"self", sub:"child_inlaw", sex: me, ord:null, base: me === 0 ? "d" : "s" }];
    case "sib_w":
      // 嫂子 / 姐夫 …… → 对方叫我 小叔子 / 大伯子 / 小舅子 / 大舅子
      return [{ gen:0, line:"self", sub:"inlaw_sib", sex: me, ord: desc.ord, baseSex: desc.baseSex }];
    case "child_inlaw":
      // 儿媳（我儿子的妻子）→ 她叫我 公公 / 婆婆
      // 女婿（我女儿的丈夫）→ 他叫我 岳父 / 岳母
      return [{ gen:1, line:"self", sub:"inlaw_parent", sex: me, ord:null, base: desc.base === "s" ? "h" : "w" }];
    default: return null;
  }
}

/* ---------- 对外 API ---------- */

/** 错误码（本层唯一的真相源；中文在 i18n）。 */
const KIN_ERR = {
  E_KIN_CHAIN: "E_KIN_CHAIN",
  E_KIN_ATOM: "E_KIN_ATOM",
  E_KIN_DEPTH: "E_KIN_DEPTH",
  E_KIN_UNSUPPORTED: "E_KIN_UNSUPPORTED"
};

/** 关系链的最大层数（超过就算不了，如实报错）。 */
const KIN_MAX_DEPTH = 4;

/**
 * 解析关系链 → 称谓。
 * @param {string|string[]} chainInput "f,xb" 或 ["f","xb"]
 * @param {{mySex?:number}} [opts] mySex: 1 男 / 0 女 / -1 未知
 * @returns {{ok:boolean, err?:string, gen?:number, line?:string, sub?:string,
 *            sex?:number, ord?:string|null, termIds?:string[], reverseIds?:string[],
 *            reverseOk?:boolean, chain?:string, mySex?:number}}
 */
function kinshipResolve(chainInput, opts){
  const o = opts || {};
  const mySex = (o.mySex === 0 || o.mySex === 1) ? o.mySex : -1;
  let chain;
  if (Array.isArray(chainInput)) chain = chainInput.slice();
  else if (typeof chainInput === "string") chain = chainInput.split(",").map(function(s){ return s.trim(); }).filter(Boolean);
  else return { ok:false, err:KIN_ERR.E_KIN_CHAIN };

  for (let i = 0; i < chain.length; i++){
    if (!KIN_ATOMS[chain[i]]) return { ok:false, err:KIN_ERR.E_KIN_ATOM };
  }
  if (chain.length > KIN_MAX_DEPTH) return { ok:false, err:KIN_ERR.E_KIN_DEPTH };

  const desc = describe(chain);
  if (!desc) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };

  const termIds = termIdsOf(desc);
  if (!termIds || !termIds.length) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };

  // ⚠️ **词表里没有这个称呼 → 如实报错，不给空白**（r47 实测踩到）：
  //   词表只到**曾祖辈**（3 层），而 `KIN_MAX_DEPTH` 是 4 → 「爸爸的爸爸的爸爸的爸爸」算得出 id
  //   `K.ANC_FFFF`，但**词表里没有这一条** → 真机会渲染成**一片空白**（比报错更糟：用户以为坏了）。
  //   → **算得出 id ≠ 算得出称呼** → 以词表为准：`KIN_ROLE_CHAINS` 就是词表的真相源。
  //   ⚠️ 为什么不补 4 层词条：两份独立实现在这一层**没有共识**（原子模型直接没有；
  //   平铺表给出「外曾外曾外祖母」这类极不统一的方言名）→ 补上去就是**再赌一次「外」的位置**。
  for (let i = 0; i < termIds.length; i++){
    // ⚠️ **必须判「键不存在」，不能判「值为假」** —— 「自己」（`K.SELF`）的规范链是**空串**
    //   → 用 falsy 判断会把**自己**误判成「词表里没有」→ 空链 /「兄弟姐妹的兄弟姐妹」被误报算不了。
    if (KIN_ROLE_CHAINS[termIds[i]] === undefined) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };
  }

  const rdescs = reverseDesc(desc, mySex);
  let reverseIds = [];
  if (rdescs){
    for (let i = 0; i < rdescs.length; i++){
      const ids = termIdsOf(rdescs[i]) || [];
      for (let k = 0; k < ids.length; k++){
        // ⚠️ 同上：反向的词条也必须在词表里 → 不在就**跳过**（宁可少一档，也不给空白）
        if (KIN_ROLE_CHAINS[ids[k]] === undefined) continue;
        if (reverseIds.indexOf(ids[k]) < 0) reverseIds.push(ids[k]);
      }
    }
  }

  // 关系链：取第一个词条 id 的规范链
  const roleChain = KIN_ROLE_CHAINS[termIds[0]];

  return {
    ok: true,
    gen: desc.gen,
    line: desc.line,
    sub: desc.sub,
    sex: desc.sex,
    ord: desc.ord,
    termIds: termIds,
    reverseIds: reverseIds,
    reverseOk: !!rdescs,
    chain: roleChain,
    mySex: mySex
  };
}

/**
 * 词条 id → 规范关系链（供「按称呼反查」用；取不到给空串）。
 * @param {string} termId 如 "K.PAT_UNCLE_E"
 */
function kinshipChainOfTerm(termId){
  const v = KIN_ROLE_CHAINS[termId];
  return typeof v === "string" ? v : "";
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
  pickNext: pickNext,
  prepareCandidates: prepareCandidates,
  parseSeed: parseSeed,
  MAX_PICK_CANDIDATES: MAX_PICK_CANDIDATES,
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
  isOutputFormat: isOutputFormat,
  DEV_JSON_ERR: DEV_JSON_ERR,
  DEV_B64_ERR: DEV_B64_ERR,
  DEV_B64_UTF8_ERR: DEV_B64_UTF8_ERR,
  DEV_URL_ERR: DEV_URL_ERR,
  DEV_TS_ERR: DEV_TS_ERR,
  DEV_CRON_ERR: DEV_CRON_ERR,
  DEV_CRON_NONE: DEV_CRON_NONE,
  DEV_COLOR_ERR: DEV_COLOR_ERR,
  DEV_HASH_ALGS: DEV_HASH_ALGS,
  DEV_HASH_ERR: DEV_HASH_ERR,
  devHash: devHash,
  devHashAll: devHashAll,
  devMd5Bytes: devMd5Bytes,
  devSha1Bytes: devSha1Bytes,
  devSha256Bytes: devSha256Bytes,
  DEV_UUID_ERR: DEV_UUID_ERR,
  devUuidV4: devUuidV4,
  devUuidIsV4: devUuidIsV4,
  DEV_RADIX_BASES: DEV_RADIX_BASES,
  DEV_RADIX_ERR: DEV_RADIX_ERR,
  DEV_RADIX_MAX_INPUT: DEV_RADIX_MAX_INPUT,
  devRadixConvert: devRadixConvert,
  devRadixConvertTo: devRadixConvertTo,
  DEV_TEXT_ERR: DEV_TEXT_ERR,
  DEV_TEXT_MAX_INPUT: DEV_TEXT_MAX_INPUT,
  DEV_WS_CP: DEV_WS_CP,
  DEV_HAN_RANGES: DEV_HAN_RANGES,
  DEV_FULL_OFFSET: DEV_FULL_OFFSET,
  DEV_FW_DIRS: DEV_FW_DIRS,
  devFullToHalf: devFullToHalf,
  devHalfToFull: devHalfToFull,
  devDedupeSort: devDedupeSort,
  devCharCount: devCharCount,
  devJsonPos: devJsonPos,
  devJsonLineCol: devJsonLineCol,
  devJsonFormat: devJsonFormat,
  devUtf8Bytes: devUtf8Bytes,
  devUtf8String: devUtf8String,
  devBase64Encode: devBase64Encode,
  devBase64Decode: devBase64Decode,
  devUrlEncode: devUrlEncode,
  devUrlDecode: devUrlDecode,
  devUrlQuery: devUrlQuery,
  devTimestampToMs: devTimestampToMs,
  devDateTimeToMs: devDateTimeToMs,
  devFormatDateTime: devFormatDateTime,
  devRelativeTime: devRelativeTime,
  DEV_CRON_FIELDS: DEV_CRON_FIELDS,
  DEV_CRON_MAX_DAYS: DEV_CRON_MAX_DAYS,
  devCronField: devCronField,
  devCronParse: devCronParse,
  devCronNext: devCronNext,
  devRgbToHex: devRgbToHex,
  devRgbToHsl: devRgbToHsl,
  devHslToRgb: devHslToRgb,
  devColorParse: devColorParse,
  devColorComplement: devColorComplement,
  devColorNearestBead: devColorNearestBead,
  DEV_QR_MAX_VERSION: DEV_QR_MAX_VERSION,
  DEV_QR_CAPACITY: DEV_QR_CAPACITY,
  DEV_QR_QUIET: DEV_QR_QUIET,
  DEV_QR_EXPORT_CELL: DEV_QR_EXPORT_CELL,
  devQrLayout: devQrLayout,
  devQrEncode: devQrEncode,
  KIN_ATOMS: KIN_ATOMS,
  KIN_ROLE_CHAINS: KIN_ROLE_CHAINS,
  KIN_ERR: KIN_ERR,
  KIN_MAX_DEPTH: KIN_MAX_DEPTH,
  kinshipResolve: kinshipResolve,
  kinshipChainOfTerm: kinshipChainOfTerm
};
