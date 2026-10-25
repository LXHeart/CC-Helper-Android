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
  // —— 二期第二批（r42）：证件照族（换底色 / 相纸排版，同在证件照页，靠 mode 切换）——
  { id:"photo",     name:"证件照换底色", cat:"image", desc:"纯色背景换成证件底色", kw:["证件照","底色","换底色","蓝底","白底","红底","背景"], route:"photo", mode:"bgcolor", status:"live" },
  { id:"printsheet",name:"相纸排版",     cat:"image", desc:"排到相纸上打印",     kw:["排版","相纸","打印","五寸","六寸","A4","裁切线","证件照"], route:"photo", mode:"print", status:"live" },
  // —— 二期第三批（r43）：拼豆图纸（**独立页面**，Mard 221 色色号）——
  { id:"beads",     name:"拼豆图纸",     cat:"image", desc:"出图纸 + 色号用量清单", kw:["拼豆","豆子","图纸","色号","色卡","Mard","拼图","珠","像素图"], route:"beads", mode:"pattern", status:"live" },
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

/* ==========================================================================
 * 7. 证件照族（标准尺寸 / 底色替换 / 相纸排版）—— 二期第二批（r42）
 * ============================================================================
 * ⚠️ **只做「纯色背景 → 目标色」的替换，不做人像抠图**：
 *   人像分割需要模型（要么拖后端，要么把大模型塞进小程序包）→ 与零后端铁律冲突；
 *   而「用户在纯色墙/布前拍 → 把那片底色换成证件底色」是**纯像素计算**，本地就能做完。
 * ⚠️ **尺寸只存 mm，像素按 300dpi 现算** → 单一事实源（改 dpi 不会与像素值打架）。
 * ⚠️ **本文件的函数体与 `miniprogram/utils/kit.js` 同源**（刻意的）→ 由
 *    `tools/kit-cross-check.js` 对拍守着，两边不会各自漂移。
 *    与实现侧的唯一差别：这里的常量表**带中文 name**（原型是给人看的评审物）。
 * ========================================================================== */

/** 打印分辨率：证件照**单张**导出按 300dpi（行业标准）。 */
const PHOTO_DPI = 300;

/**
 * 相纸排版的**导出分辨率**：150dpi。
 * ⚠️ **为什么不是 300dpi**：整张 A4 按 300dpi 是 2480×3508 px（≈870 万像素）→
 *   画布后备存储 + ImageData 副本 ≈ 70MB → 小程序端容易内存吃紧甚至白屏。
 *   → 相纸按 150dpi（A4 = 1240×1754 ≈ 217 万像素）导出；
 *   ⚠️ **物理尺寸不受影响**（相纸还是那张相纸，照片还是那个 mm 尺寸），
 *   只是打印 dpi 从 300 降到 150 —— 照片冲印的常规档位。
 *   ⚠️ **张数由 mm 决定，但 px 是四舍五入出来的** → 两档 dpi 算出的张数**大多数一致、
 *   个别会差一列**（例：A4 + 二寸 35mm，150dpi 是 207px/张 → 6×207 = 1242 > 相纸宽 1240
 *   → 只排得下 5 列 = 30 张；300dpi 是 413px/张 → 6×413 = 2478 ≤ 2480 → 6 列 = 36 张）。
 *   → 断言里**两档张数分别钉死**，改 dpi 要同步改断言。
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

/** 证件照标准尺寸（**只存 mm**；像素按 300dpi 现算）。 */
const PHOTO_SIZES = [
  { id:"p1",     name:"一寸照", mmW:25, mmH:35 },
  { id:"p15",    name:"小一寸", mmW:22, mmH:32 },
  { id:"p2",     name:"二寸照", mmW:35, mmH:49 },
  { id:"p25",    name:"小二寸", mmW:33, mmH:48 },
  { id:"idcard", name:"身份证", mmW:26, mmH:32 },
  { id:"visa",   name:"签证照", mmW:33, mmH:48 },
  { id:"dl",     name:"驾照照", mmW:22, mmH:32 }
];

/** 相纸尺寸（**只存 mm**；像素按 300dpi 现算）。 */
const PHOTO_PAPERS = [
  { id:"p5",  name:"五寸", mmW:127, mmH:89 },
  { id:"p6",  name:"六寸", mmW:152, mmH:102 },
  { id:"a4",  name:"A4",   mmW:210, mmH:297 }
];

/** 底色目标色板（**只存 RGB**）。 */
const PHOTO_COLORS = [
  { id:"white", name:"白底", r:255, g:255, b:255 },
  { id:"blue",  name:"蓝底", r:67,  g:142, b:219 },
  { id:"red",   name:"红底", r:255, g:0,   b:0 },
  { id:"gray",  name:"灰底", r:192, g:192, b:192 }
];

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
 * ⚠️ **张数由 mm 决定**（rows×cols），但 px 是**四舍五入**出来的 → 两档 dpi 的张数
 *   大多数一致、个别差一列（A4 + 二寸：150dpi 30 张 / 300dpi 36 张）→ 断言两档分别钉死。
 * ⚠️ **导出按 PHOTO_SHEET_DPI（150dpi）**，避免 A4 在 300dpi 下把画布内存撑爆。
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
  const geo = layoutPhotoSheet({
    photoW: tileW, photoH: tileH, paperW: sheetW, paperH: sheetH, gap: gap
  });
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
 * 8. 拼豆族（Mard 221 色色号 / 图纸生成 / 用量清单）—— 二期第三批（r43）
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
 * ⚠️ **名称全在 i18n**（实现侧 L1 零中文）：221 个色名不现实 → 界面只展示
 *   **色号 + 色块**（色号本来就是豆子包装上的标识）。
 * ⚠️ **本文件的函数体与 `miniprogram/utils/kit.js` 同源**（刻意的）→ 由
 *    `tools/kit-cross-check.js` 对拍守着，两边不会各自漂移。
 *    与实现侧的唯一差别：这里的**色卡不带中文色名 / 板型不带中文名**
 *    （评审物看的是色号与色块，中文名由页面层负责）。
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
 *   页面负责先用画布缩放（r42 教训：原图动辄千万像素 → 直接逐像素处理会卡住界面）。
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
  PHOTO_DPI: PHOTO_DPI,
  PHOTO_SHEET_DPI: PHOTO_SHEET_DPI,
  mmToPx: mmToPx,
  mmToPxAt: mmToPxAt,
  PHOTO_SIZES: PHOTO_SIZES,
  PHOTO_PAPERS: PHOTO_PAPERS,
  PHOTO_COLORS: PHOTO_COLORS,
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
});
