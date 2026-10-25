/**
 * 百宝箱 · L1 纯逻辑层（原型用 · 可裸 require）
 * ============================================================================
 * **约束（与项目既有分层纪律同源）**：
 * - ❌ 不碰 DOM（没有 document / window / canvas）
 * - ❌ 不碰 `wx`（微信小程序 API）
 * - ❌ 不设定时器（没有 setTimeout / setInterval / requestAnimationFrame）
 * - ✅ 只做纯计算：查表、算数、几何、随机
 * → 于是它**可以**被 `node -e "require('./core.js')"` 直接加载并写断言
 *
 * ⚠️ **这一层是「唯一事实源」**：页面层只能读这里的表与函数，
 *    不得在页面里另写一份换算表 / BMI 阈值 / 切图算法（两份 = 两套真相 → 必然漂移）。
 *
 * ⚠️ **口径对齐**：BMI 分级用中国成人标准 WS/T 428-2013
 *    （见本模块《调研底账》K-04：央视网 / 央广网 / 江门市江海区政府三方一致）。
 *
 * ⚠️ **加载方式（UMD）**：同一份文件要能被 **Node 直接 require**（写断言）
 *    **和** 浏览器 `<script src>` 直接加载（原型页面层）→ 这里用最小 UMD 包装。
 *    包装只碰 `globalThis`（纯 JS 全局），**不碰 DOM / wx / 定时器** → L1 纪律不破。
 */
"use strict";

(function (root, factory) {
  if (typeof module === "object" && module.exports) module.exports = factory();
  else root.K = factory();
})(typeof globalThis !== "undefined" ? globalThis : this, function () {

/* ==========================================================================
 * 1. 目录表（目录项 ≠ 工具注册项 —— 见 prd.md KIT-B1）
 * ========================================================================== */

const CATS = [
  { id: "image",   name: "图片" },
  { id: "collage", name: "拼图" },
  { id: "calc",    name: "计算" },
  { id: "other",   name: "其他" }
];

/**
 * 目录项。`status:"planned"` = 占位（可见但不可点，与工具箱页占位工具同一套语义）。
 * `route` 为空 = 该目录项尚未有页面（占位）。
 */
const KIT_ITEMS = [
  { id:"compress",  name:"图片压缩",  cat:"image",   desc:"压到你要的大小",      kw:["压缩","压","体积","kb","大小"], route:"img",    mode:"compress", status:"live" },
  { id:"resize",    name:"尺寸格式",  cat:"image",   desc:"改宽高与输出格式",    kw:["尺寸","宽高","格式","jpg","png","webp","证件照","一寸","二寸"], route:"img", mode:"resize", status:"live" },
  { id:"watermark", name:"加水印",    cat:"image",   desc:"给证件和材料加用途水印", kw:["水印","文字水印","证件","用途"], route:"img", mode:"watermark", status:"live" },
  { id:"grid",      name:"九宫格切图", cat:"collage", desc:"一键切朋友圈九宫格",  kw:["切图","九宫格","切分","朋友圈"], route:"collage", mode:"grid", status:"live" },
  { id:"stitch",    name:"长图拼接",  cat:"collage", desc:"聊天记录拼成一张长图", kw:["拼接","长图","合并","截图","聊天记录"], route:"collage", mode:"stitch", status:"live" },
  { id:"unit",      name:"单位换算",  cat:"calc",    desc:"长度面积体积温度",    kw:["换算","单位","米","厘米","斤","公斤","温度"], route:"calc", mode:"unit", status:"live" },
  { id:"datediff",  name:"日期间隔",  cat:"calc",    desc:"差多少天 / 工作日",    kw:["日期","间隔","天数","工作日","倒计时","差多少"], route:"calc", mode:"datediff", status:"live" },
  { id:"choose",    name:"选择困难",  cat:"calc",    desc:"纠结就让它替您选",    kw:["选择","纠结","决定","随机","帮我选"], route:"calc", mode:"choose", status:"live" },
  { id:"bmi",       name:"BMI",       cat:"calc",    desc:"体重指数与中国标准分级", kw:["bmi","体重","身高","肥胖","超重","胖瘦"], route:"calc", mode:"bmi", status:"live" },
  // —— 二期第一批（r41）：两个纯公式计算器（同在计算页，靠 mode 切换）——
  { id:"mortgage",  name:"房贷计算",  cat:"calc",    desc:"月供多少 · 总利息多少", kw:["房贷","月供","贷款","利息","还款","等额本息","等额本金"], route:"calc", mode:"mortgage", status:"live" },
  { id:"invest",    name:"复利定投",  cat:"calc",    desc:"每月投多少能到目标",   kw:["定投","复利","理财","储蓄","目标","每月投"], route:"calc", mode:"invest", status:"live" },
  { id:"qr",        name:"二维码生成", cat:"other",   desc:"文本一键生成二维码",  kw:["二维码","qr","条码","链接"], route:"", mode:"qr", status:"planned" }
];

function findItem(id){
  return KIT_ITEMS.filter(function(i){ return i.id === id; })[0] || null;
}
function catName(catId){
  const c = CATS.filter(function(x){ return x.id === catId; })[0];
  return c ? c.name : "";
}
function itemsOfCat(catId){
  return KIT_ITEMS.filter(function(i){ return i.cat === catId; });
}
/** 搜索：名称 / 描述 / 关键词三处命中即算命中（不区分大小写）。 */
function searchItems(q, catId){
  const s = String(q == null ? "" : q).trim().toLowerCase();
  let list = KIT_ITEMS;
  if (catId && catId !== "all") list = list.filter(function(i){ return i.cat === catId; });
  if (!s) return list;
  return list.filter(function(i){
    const hay = [i.name, i.desc].concat(i.kw || []).join(" ").toLowerCase();
    return hay.indexOf(s) >= 0;
  });
}
/** 推荐区：未搜索且在「全部」分类时取前 N 个（视图，不是另一份数据）。 */
function recommendedItems(catId, n){
  if (catId && catId !== "all") return [];
  const s = searchItems("", "all").filter(function(i){ return i.status === "live"; });
  return s.slice(0, n || 6);
}

/* ==========================================================================
 * 2. 单位换算表（基准值 → 目标值；**不含汇率**，汇率要联网）
 * ========================================================================== */

/** 每类单位：以「基准单位」为 1，其余用倍率表示。温度是例外（单独处理）。 */
const UNITS = {
  length: {
    name: "长度",
    base: "m",
    items: [
      { id:"mm", name:"毫米", k:0.001 },
      { id:"cm", name:"厘米", k:0.01 },
      { id:"m",  name:"米",   k:1 },
      { id:"km", name:"千米", k:1000 },
      { id:"in", name:"英寸", k:0.0254 },
      { id:"ft", name:"英尺", k:0.3048 },
      { id:"li", name:"市尺", k:1/3 },
      { id:"chi",name:"市寸", k:1/30 }
    ]
  },
  weight: {
    name: "重量",
    base: "kg",
    items: [
      { id:"g",  name:"克",     k:0.001 },
      { id:"kg", name:"千克",   k:1 },
      { id:"t",  name:"吨",     k:1000 },
      { id:"jin",name:"斤",     k:0.5 },
      { id:"liang",name:"两",   k:0.05 },
      { id:"lb", name:"磅",     k:0.45359237 },
      { id:"oz", name:"盎司",   k:0.028349523125 }
    ]
  },
  area: {
    name: "面积",
    base: "m2",
    items: [
      { id:"mm2", name:"平方毫米", k:1e-6 },
      { id:"cm2", name:"平方厘米", k:1e-4 },
      { id:"m2",  name:"平方米",   k:1 },
      { id:"km2", name:"平方千米", k:1e6 },
      { id:"mu",  name:"亩",       k:2000/3 },
      { id:"ft2", name:"平方英尺", k:0.09290304 }
    ]
  },
  volume: {
    name: "体积",
    base: "l",
    items: [
      { id:"ml", name:"毫升",   k:0.001 },
      { id:"l",  name:"升",     k:1 },
      { id:"m3", name:"立方米", k:1000 },
      { id:"gal",name:"加仑(美)",k:3.785411784 },
      { id:"cup",name:"杯(美)", k:0.2365882365 }
    ]
  },
  storage: {
    name: "存储",
    base: "mb",
    items: [
      { id:"b",   name:"字节",     k:1/1048576 },
      { id:"kb",  name:"KB",       k:1/1024 },
      { id:"mb",  name:"MB",       k:1 },
      { id:"gb",  name:"GB",       k:1024 },
      { id:"tb",  name:"TB",       k:1048576 }
    ]
  },
  time: {
    name: "时间",
    base: "s",
    items: [
      { id:"ms", name:"毫秒", k:0.001 },
      { id:"s",  name:"秒",   k:1 },
      { id:"min",name:"分钟", k:60 },
      { id:"h",  name:"小时", k:3600 },
      { id:"d",  name:"天",   k:86400 },
      { id:"wk", name:"周",   k:604800 }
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
 * 温度单独处理（不是倍率关系）。
 * @returns {number|null} null = 不可换算
 */
function convert(value, fromCat, fromId, toId){
  const n = Number(value);
  if (!isFinite(n)) return null;
  const g = UNITS[fromCat];
  if (!g) return null;
  if (fromCat === "temp") return convertTemp(n, fromId, toId);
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
  if (!isFinite(n)) return "—";
  const d = digits == null ? 4 : digits;
  let s = n.toFixed(d);
  if (s.indexOf(".") >= 0) s = s.replace(/0+$/, "").replace(/\.$/, "");
  return s;
}
/** 温度结果保留 1 位（口径见 F05-B3）。 */
function fmtTemp(v){ return fmtNum(v, 1); }

/* ==========================================================================
 * 3. BMI（中国成人标准 WS/T 428-2013 —— 调研底账 K-04）
 * ========================================================================== */

/** 身高输入防呆：< 30cm 视为非法（见 F05-B9）。 */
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
/** 分级：<18.5 体重过轻 / [18.5,24) 正常 / [24,28) 超重 / ≥28 肥胖 */
function bmiLevel(bmi){
  const v = Number(bmi);
  if (!isFinite(v)) return null;
  if (v < 18.5) return { key:"light",   label:"体重过轻", range:"BMI < 18.5" };
  if (v < 24.0) return { key:"normal",  label:"正常",     range:"18.5 ≤ BMI < 24.0" };
  if (v < 28.0) return { key:"heavy",   label:"超重",     range:"24.0 ≤ BMI < 28.0" };
  return { key:"obese", label:"肥胖", range:"BMI ≥ 28.0" };
}

/* ==========================================================================
 * 3.5 日常计算器（房贷 / 复利定投）—— 二期第一批（r41）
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
 * 4. 日期间隔（自然日；工作日只算周一~周五，**不含法定节假日**）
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
  // 工作日：从开始日往后数（含结束日，不含开始日），只算周一~周五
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
  if (dayIndex(next) < dayIndex(t)) {
    const y = t.getFullYear() + 1;
    let n2 = mk(new Date(y, 0, 1), b.getMonth() + 1, b.getDate());
    if (!n2) n2 = new Date(y, b.getMonth(), 28);
    next = n2;
  }
  return dayIndex(next) - dayIndex(t);
}

/* ==========================================================================
 * 5. 选择困难（**同种子同结果**，可复现）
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
 * 从候选项里挑一个：**同候选序列 + 同种子 → 同结果**。
 * 候选会先去重（保序）。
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
 * 6. 图片几何（降采样 / 切图 / 拼接）—— **纯计算**，不碰 canvas
 * ========================================================================== */

const MAX_SIDE = 4096;   // 长边上限（prd.md KIT-B5）
const MAX_STITCH_H = 8000; // 拼接总高上限（F04-B6）

/**
 * 降采样：长边 > MAX_SIDE 时等比缩小。
 * @returns {{w:number,h:number,scale:number,shrunk:boolean}}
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
 * @returns {{x,y,w,h,row,col,index}[]}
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
 * @param {{gap?:number, bg?:string, width?:number}} opts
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
/** 常用尺寸预设（**必须集中在常量表**，见 F03-B9）。 */
const SIZE_PRESETS = [
  { id:"p1",  name:"一寸照", w:295, h:413 },
  { id:"p2",  name:"二寸照", w:413, h:579 },
  { id:"av",  name:"头像",   w:640, h:640 },
  { id:"wall",name:"手机壁纸", w:1170, h:2532 }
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

return {
  CATS: CATS,
  KIT_ITEMS: KIT_ITEMS,
  findItem: findItem,
  catName: catName,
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
  BMI_MIN_CM: BMI_MIN_CM, BMI_MAX_CM: BMI_MAX_CM, BMI_MIN_KG: BMI_MIN_KG, BMI_MAX_KG: BMI_MAX_KG,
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
});
