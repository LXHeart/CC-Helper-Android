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
 *    （见本模块调研底账 [research.md](research.md) K-04：央视网 / 央广网 / 江门市江海区政府三方一致）。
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
  { id: "other",   name: "其他" },
  { id: "dev",     name: "开发" }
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
  // —— 二期第四批（r45）：开发者工具族（**独立页面**，靠 mode 切换；六个纯计算子工具）——
  { id:"jsonfmt",   name:"JSON 格式化",  cat:"dev", desc:"排版 JSON 并定位语法错误", kw:["json","格式化","美化","缩进","美化工具","转义","校验"], route:"devtool", mode:"json",   status:"live" },
  { id:"base64",    name:"Base64",       cat:"dev", desc:"Base64 编解码",       kw:["base64","编码","解码","utf8","url-safe"],       route:"devtool", mode:"base64", status:"live" },
  { id:"urlcode",   name:"URL 编解码",   cat:"dev", desc:"URL 编码 / query 解析", kw:["url","编码","解码","query","参数","百分号"], route:"devtool", mode:"url",    status:"live" },
  { id:"timestamp", name:"时间戳",       cat:"dev", desc:"时间戳 ⇄ 日期时间",     kw:["时间戳","日期","时间","unix","毫秒","秒","时区"], route:"devtool", mode:"time",   status:"live" },
  { id:"cron",      name:"Cron 解析",    cat:"dev", desc:"看懂 crontab 表达式",   kw:["cron","crontab","定时","表达式","下次运行","分钟"], route:"devtool", mode:"cron",   status:"live" },
  { id:"colorconv", name:"颜色转换",     cat:"dev", desc:"HEX / RGB / HSL 互转", kw:["颜色","色值","hex","rgb","hsl","取色","对比色"], route:"devtool", mode:"color",  status:"live" },
  // —— 二期第五批（r46）：二维码生成（**独立页面**，只生成不解码）——
  { id:"qr",        name:"二维码生成", cat:"other",   desc:"文本一键生成二维码",  kw:["二维码","qr","条码","链接"], route:"qrcode", mode:"qr", status:"live" },
  // —— 二期第六批（r47）：亲戚关系计算器（**独立页面**，纯计算 / 零存储）——
  { id:"kinship",   name:"亲戚关系", cat:"other",   desc:"算清楚该叫什么",      kw:["亲戚","称呼","关系","辈分","伯父","叔叔","姑姑","舅舅","姨妈","堂","表","七大姑八大姨"], route:"kinship", mode:"kin", status:"live" },
  // —— 二期第七批（r48）：农历 / 干支生肖 / 节气 / 星座（**独立页面**，纯查表 / 零存储）——
  { id:"lunar",     name:"农历干支", cat:"other",   desc:"查农历、干支、节气与星座", kw:["农历","阴历","干支","生肖","属相","节气","星座","二十四节气","正月","立春"], route:"lunar", mode:"lunar", status:"live" },
  // —— 二期第九批（r50）：开发者工具族扩容（**并入开发者工具页**，靠 mode 切换）——
  { id:"hash",      name:"哈希校验", cat:"dev", desc:"算 MD5 / SHA-1 / SHA-256", kw:["哈希","hash","md5","sha1","sha256","摘要","指纹","散列"], route:"devtool", mode:"hash", status:"live" },
  { id:"uuid",      name:"UUID",     cat:"dev", desc:"生成随机唯一标识", kw:["uuid","guid","唯一标识","唯一id","标识符"], route:"devtool", mode:"uuid", status:"live" },
  { id:"radix",     name:"进制转换", cat:"dev", desc:"二进制 / 八进制 / 十六进制互转", kw:["进制","二进制","八进制","十进制","十六进制","hex","binary","octal"], route:"devtool", mode:"radix", status:"live" },
  // —— 二期第十批（r51）：文本工具族（**并入开发者工具页**，靠 mode 切换）——
  { id:"fullwidth", name:"全角半角", cat:"dev", desc:"全角与半角互转", kw:["全角","半角","全角半角","全角转半角","半角转全角","全角空格"], route:"devtool", mode:"fullwidth", status:"live" },
  { id:"dedupe",    name:"去重排序", cat:"dev", desc:"按行去重并排序", kw:["去重","去重排序","重复行","行去重"], route:"devtool", mode:"dedupe", status:"live" },
  { id:"charcount", name:"字数统计", cat:"dev", desc:"字、词、行、字节一次数清", kw:["字数","字数统计","字符数","字符统计","词数"], route:"devtool", mode:"charcount", status:"live" }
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
 * 3. BMI（中国成人标准 WS/T 428-2013 —— 调研底账 [research.md](research.md) K-04）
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
 * ⚠️ 去重只在这里做一处 → `pickBySeed` 与 `pickNext` 的候选序列**必然一致**。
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
 * 从候选项里挑一个：**同候选序列 + 同种子 → 同结果**。
 * 候选会先去重（保序）。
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
 *   → **直接违反 PRD 写死的 AC-04**；且 n = 3 连点 20 次 = `0 1 2 0 1 2…`（完美周期 3）。
 *
 * 修法：三条性质**全部由构造保证**，不是概率：
 *   ① **保证换得掉**：`next = (cur + 1 + off) % n`，`off ∈ [0, n−2]` → `next ≠ cur` 恒成立。
 *   ② **可复现，且「把显示的种子填回去」能复现同一项**：新种子取自第 `next` 个桶内的值，
 *      经 **LCG 反解**得到（LCG 在 [0, 2³²) 上是双射 → 常数 a 有模逆 → 可精确反解）。
 *   ③ **无可见周期**：新种子在桶内**带新熵** → 下一跳不只取决于当前落点 → 没有短周期。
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

/* ==========================================================================
 * 9. 开发者工具族（二期第四批 · r45）：JSON / Base64 / URL / 时间戳 / Cron / 颜色
 * ============================================================================
 * ⚠️ **六个子工具都是「纯计算」**：不联网、不读文件、不碰 DOM / 宿主 API / 定时器。
 * ⚠️ **失败一律 `ok:false` + 错误码**，**绝不返回半成品**（页面只按错误码显示 →
 *    评审时能直接对着规格看，不用猜「到底哪一步错了」）。
 * ⚠️ **错误码是「跨端一致」的字符串**（`E_JSON` / `E_B64` / `E_B64_UTF8` / `E_URL` /
 *    `E_TS` / `E_CRON` / `E_CRON_NONE` / `E_COLOR`）；实现侧的常量名是 `DEV_*_ERR`
 *    （**值一样** → 对拍时比值不比名）。
 * ⚠️ **这里的实现与 `miniprogram/utils/kit.js` 是两份独立实现**（不是抄）→
 *    由 `tools/kit-cross-check.js` 对拍守着：两边各算各的，谁错了当场抓出来。
 * ========================================================================== */

/** 错误码常量（原型侧命名；**值**与实现侧一致）。 */
const E_JSON = "E_JSON";
const E_B64 = "E_B64";
const E_B64_UTF8 = "E_B64_UTF8";
const E_URL = "E_URL";
const E_TS = "E_TS";
const E_CRON = "E_CRON";
const E_CRON_NONE = "E_CRON_NONE";
const E_COLOR = "E_COLOR";
/** 与实现侧**同名**的别名（值一样）→ 对拍器可以直接比常量。 */
const DEV_JSON_ERR = E_JSON;
const DEV_B64_ERR = E_B64;
const DEV_B64_UTF8_ERR = E_B64_UTF8;
const DEV_URL_ERR = E_URL;
const DEV_TS_ERR = E_TS;
const DEV_CRON_ERR = E_CRON;
const DEV_COLOR_ERR = E_COLOR;

/* --------------------------------------------------------------------------
 * 9-1 JSON 格式化
 * -------------------------------------------------------------------------- */

/**
 * 从引擎报错文案里取 `position N` 的**数字**。
 * ⚠️ **只认数字**：各引擎文案不同（V8 有的写 `at position 12`，有的压根不给位置）→
 *   取不到就返回 -1（**不猜**位置）。
 * @param {string} msg 引擎报错文案
 * @returns {number} 位置（0 起）；取不到 = -1
 */
function devJsonPos(msg){
  const m = /position\s+(\d+)/i.exec(String(msg == null ? "" : msg));
  return m ? parseInt(m[1], 10) : -1;
}

/**
 * 字节偏移 → 行列（**1 起**；与 V8 报的 `line L column C` 同一口径）。
 * ⚠️ **位置越界（< 0 或 > 长度）→ `line:0, col:0`**（表示「不知道在哪」）。
 * @param {string} src 原始文本
 * @param {number} pos 0 起的字节偏移
 * @returns {{line:number, col:number}}
 */
function devJsonLineCol(src, pos){
  const s = String(src == null ? "" : src);
  const p = Number(pos);
  if (!isFinite(p) || p < 0 || p > s.length) return { line:0, col:0 };
  let line = 1, col = 1;
  for (let i = 0; i < p; i++){
    if (s.charAt(i) === "\n"){ line++; col = 1; }
    else { col++; }
  }
  return { line: line, col: col };
}

/**
 * JSON 格式化 / 压缩。
 * @param {string} text 待解析的 JSON 文本
 * @param {{spaces?:number}} [opts] `spaces` = 缩进空格数（**0 = 压成一行**；缺省 2）
 * @returns {{ok:boolean, out?:string, minified?:boolean, spaces?:number,
 *            err?:string, pos?:number, line?:number, col?:number}}
 *          `minified` = **输出是不是压成了一行**（= `spaces === 0`）
 */
function devJsonFormat(text, opts){
  const o = opts || {};
  let spaces = (o.spaces == null || o.spaces === "") ? 2 : Number(o.spaces);
  if (!isFinite(spaces) || spaces < 0) spaces = 2;
  spaces = Math.floor(spaces);
  const src = String(text == null ? "" : text);
  let val;
  try {
    val = JSON.parse(src);
  } catch (err){
    const msg = (err && err.message) ? String(err.message) : String(err);
    const pos = devJsonPos(msg);
    const lc = devJsonLineCol(src, pos);
    return { ok:false, err:E_JSON, out:"", pos:pos, line:lc.line, col:lc.col };
  }
  return { ok:true, out: JSON.stringify(val, null, spaces), minified: spaces === 0, spaces: spaces };
}

/* --------------------------------------------------------------------------
 * 9-2 Base64（**UTF-8 安全**）
 * -------------------------------------------------------------------------- */

/**
 * 字符串 → UTF-8 字节数组（**自己按 code point 走**；不用 btoa / TextEncoder）。
 * ⚠️ **孤立代理（`\uD800` 这类）按 U+FFFD 处理**（不是 CESU-8）→ 与 Node 的
 *   `Buffer.from(s,"utf8")` 行为一致（两边对拍才对得上）。
 * @param {string} str
 * @returns {number[]} 字节（0–255）
 */
function devUtf8Bytes(str){
  const s = String(str == null ? "" : str);
  const bytes = [];
  for (let i = 0; i < s.length; i++){
    let cp = s.charCodeAt(i);
    if (cp >= 0xD800 && cp <= 0xDBFF){
      const nx = (i + 1 < s.length) ? s.charCodeAt(i + 1) : -1;
      if (nx >= 0xDC00 && nx <= 0xDFFF){
        cp = 0x10000 + ((cp - 0xD800) << 10) + (nx - 0xDC00);
        i++;
      } else {
        cp = 0xFFFD;          // 孤立高代理 → U+FFFD
      }
    } else if (cp >= 0xDC00 && cp <= 0xDFFF){
      cp = 0xFFFD;            // 孤立低代理 → U+FFFD
    }
    if (cp < 0x80) bytes.push(cp);
    else if (cp < 0x800) bytes.push(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F));
    else if (cp < 0x10000) bytes.push(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
    else bytes.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
  }
  return bytes;
}

/**
 * UTF-8 字节数组 → 字符串；**不是合法 UTF-8 就返回 null**。
 * ⚠️ **不替换成 U+FFFD 蒙混过关**（那会把「编码坏了」伪装成「解码成功」）→ 由调用方报 E_B64_UTF8。
 * @param {number[]} bytes
 * @returns {?string} 字符串；非法 = null
 */
function devUtf8String(bytes){
  let out = "";
  let i = 0;
  const n = bytes.length;
  while (i < n){
    const b0 = bytes[i];
    let cp = 0, need = 0;
    if (b0 <= 0x7F){ cp = b0; need = 0; }
    else if (b0 >= 0xC2 && b0 <= 0xDF){ cp = b0 & 0x1F; need = 1; }
    else if (b0 >= 0xE0 && b0 <= 0xEF){ cp = b0 & 0x0F; need = 2; }
    else if (b0 >= 0xF0 && b0 <= 0xF4){ cp = b0 & 0x07; need = 3; }
    else return null;                       // 0x80–0xBF 当首字节 / 0xC0–0xC1 / 0xF5+ → 非法
    if (i + need >= n) return null;         // 截断
    for (let k = 1; k <= need; k++){
      const b = bytes[i + k];
      if (b < 0x80 || b > 0xBF) return null;
      cp = (cp << 6) | (b & 0x3F);
    }
    /* 过长编码 / 代理区 → 非法 */
    if (need === 2 && (cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF))) return null;
    if (need === 3 && (cp < 0x10000 || cp > 0x10FFFF)) return null;
    if (cp <= 0xFFFF) out += String.fromCharCode(cp);
    else {
      const v = cp - 0x10000;
      out += String.fromCharCode(0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF));
    }
    i += need + 1;
  }
  return out;
}

/** Base64 字母表（**标准**；URL-safe 变体在编码后再替换）。 */
const DEV_B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

/**
 * Base64 编码（**UTF-8 安全**）。
 * @param {string} text
 * @param {{urlSafe?:boolean}} [opts] `urlSafe` → `+`→`-`、`/`→`_`、**去掉 `=` 补位**
 * @returns {{ok:boolean, out:string, urlSafe:boolean}}
 */
function devBase64Encode(text, opts){
  const o = opts || {};
  const bytes = devUtf8Bytes(text);
  let out = "";
  let i = 0;
  while (i + 3 <= bytes.length){
    const v = (bytes[i] << 16) | (bytes[i+1] << 8) | bytes[i+2];
    out += DEV_B64_CHARS.charAt((v >> 18) & 63) + DEV_B64_CHARS.charAt((v >> 12) & 63)
         + DEV_B64_CHARS.charAt((v >> 6) & 63) + DEV_B64_CHARS.charAt(v & 63);
    i += 3;
  }
  const rest = bytes.length - i;
  if (rest === 1){
    const v = bytes[i] << 16;
    out += DEV_B64_CHARS.charAt((v >> 18) & 63) + DEV_B64_CHARS.charAt((v >> 12) & 63) + "==";
  } else if (rest === 2){
    const v = (bytes[i] << 16) | (bytes[i+1] << 8);
    out += DEV_B64_CHARS.charAt((v >> 18) & 63) + DEV_B64_CHARS.charAt((v >> 12) & 63)
         + DEV_B64_CHARS.charAt((v >> 6) & 63) + "=";
  }
  const urlSafe = !!o.urlSafe;
  if (urlSafe){
    out = out.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }
  return { ok:true, out: out, urlSafe: urlSafe };
}

/**
 * Base64 解码。
 * ⚠️ **接受 URL-safe 字符与空白**（用户常从别处复制带换行 / `-_` 的串）。
 * @param {string} text
 * @returns {{ok:boolean, out:string, err?:string}} 非法字符 / 长度非法 → E_B64；
 *          解出来的字节不是合法 UTF-8 → E_B64_UTF8
 */
function devBase64Decode(text){
  const raw = String(text == null ? "" : text);
  /* ① 去空白 + URL-safe 还原；② 去掉**末尾**的补位（`=` 只允许出现在末尾）；
        ③ 剩下的必须是字母表内的字符；④ 长度 % 4 === 1 → 非法。 */
  let s = raw.replace(/\s/g, "").replace(/-/g, "+").replace(/_/g, "/");
  s = s.replace(/=+$/, "");
  if (!/^[A-Za-z0-9+/]*$/.test(s)) return { ok:false, err:E_B64, out:"" };
  if (s.length % 4 === 1) return { ok:false, err:E_B64, out:"" };
  const bytes = [];
  let acc = 0, bits = 0;
  for (let i = 0; i < s.length; i++){
    const idx = DEV_B64_CHARS.indexOf(s.charAt(i));
    if (idx < 0) return { ok:false, err:E_B64, out:"" };
    acc = ((acc << 6) | idx) & 0xFFFFFF;     // 只留低 24 位（避免 32 位溢出）
    bits += 6;
    if (bits >= 8){
      bits -= 8;
      bytes.push((acc >> bits) & 0xFF);
    }
  }
  const out = devUtf8String(bytes);
  if (out === null) return { ok:false, err:E_B64_UTF8, out:"" };
  return { ok:true, out: out };
}

/* --------------------------------------------------------------------------
 * 9-3 URL 编解码 / query 解析
 * -------------------------------------------------------------------------- */

/**
 * URL 编码（语义同 `encodeURIComponent`；含孤立代理时抛错 → E_URL）。
 * @param {string} text
 * @returns {{ok:boolean, out:string, err?:string}}
 */
function devUrlEncode(text){
  const s = String(text == null ? "" : text);
  try { return { ok:true, out: encodeURIComponent(s) }; }
  catch (e){ return { ok:false, err:E_URL, out:"" }; }
}

/**
 * URL 解码（语义同 `decodeURIComponent`；非法百分号序列 → E_URL）。
 * @param {string} text
 * @returns {{ok:boolean, out:string, err?:string}}
 */
function devUrlDecode(text){
  const s = String(text == null ? "" : text);
  try { return { ok:true, out: decodeURIComponent(s) }; }
  catch (e){ return { ok:false, err:E_URL, out:"" }; }
}

/** query 的一个分量：`+` 还原成空格（表单编码语义），再解百分号。 */
function devUrlDecodePart(s){
  return decodeURIComponent(String(s == null ? "" : s).replace(/\+/g, " "));
}

/**
 * 解析 URL 的 query。
 * ⚠️ **保序、重复键保留**（`a=1&a=2` → 两条，不合并）。
 * ⚠️ **`#` 之后不算 query**（片段）。
 * ⚠️ **某段解不开 → 该条 `bad:true` 且保留原文**，整条结果 `ok:false`（**不丢弃整条**）。
 * @param {string} url
 * @returns {{ok:boolean, err:string, path:string,
 *            items:Array<{k:string,v:string,rawK:string,rawV:string,bad:boolean>}}}
 *          `err` 恒存在（成功 = ""，失败 = E_URL）
 */
function devUrlQuery(url){
  const s = String(url == null ? "" : url);
  const hashAt = s.indexOf("#");
  const head = hashAt >= 0 ? s.slice(0, hashAt) : s;
  const qAt = head.indexOf("?");
  const path = qAt >= 0 ? head.slice(0, qAt) : head;
  const qs = qAt >= 0 ? head.slice(qAt + 1) : "";
  const items = [];
  let ok = true;
  if (qs !== ""){
    const parts = qs.split("&");
    for (let i = 0; i < parts.length; i++){
      const seg = parts[i];
      if (seg === "") continue;              // 空分量（`a=1&&b=2`）忽略
      const eqAt = seg.indexOf("=");
      const rawK = eqAt >= 0 ? seg.slice(0, eqAt) : seg;
      const rawV = eqAt >= 0 ? seg.slice(eqAt + 1) : "";
      let k = rawK, v = rawV, bad = false;
      try {
        k = devUrlDecodePart(rawK);
        v = devUrlDecodePart(rawV);
      } catch (e){
        bad = true; ok = false;               // 解不开 → 保留原文，不丢整条
      }
      items.push({ k:k, v:v, rawK:rawK, rawV:rawV, bad:bad });
    }
  }
  if (!ok) return { ok:false, err:E_URL, path:path, items:items };
  return { ok:true, err:"", path:path, items:items };
}

/* --------------------------------------------------------------------------
 * 9-4 时间戳 ⇄ 日期时间
 * -------------------------------------------------------------------------- */

/** 设备当前时区偏移（分钟，**东为正**；UTC+8 = 480）。 */
function devLocalTzOffset(){
  return -new Date().getTimezoneOffset();
}

/** 取时区偏移：显式给了就用给定的，否则用设备当前偏移。 */
function devTzOffset(opts){
  const o = opts || {};
  let tz = o.tzOffsetMinutes;
  if (tz == null || tz === "") tz = devLocalTzOffset();
  else tz = Number(tz);
  if (!isFinite(tz)) tz = 0;
  return tz;
}

/**
 * 时间戳 → 毫秒。
 * ⚠️ **位数规则写死**：**≤ 10 位按秒，> 10 位按毫秒**（用户不用选单位）。
 * @param {string|number} input 十进制整数（**不带负号**；负号 → E_TS）
 * @param {{unit?:string}} [opts] `unit` 可显式覆盖 `"s"` / `"ms"`
 * @returns {{ok:boolean, ms:number, unit:string, err?:string}} 成功时**不返回 err 字段**
 */
function devTimestampToMs(input, opts){
  const o = opts || {};
  const s = String(input == null ? "" : input).trim();
  if (!/^\d+$/.test(s)) return { ok:false, err:E_TS, ms:0, unit:"" };
  const v = parseInt(s, 10);
  if (!isFinite(v)) return { ok:false, err:E_TS, ms:0, unit:"" };
  let unit = (o.unit === "s" || o.unit === "ms") ? o.unit : "";
  if (!unit){
    const digits = s.length;
    unit = digits <= 10 ? "s" : "ms";
  }
  return { ok:true, ms: unit === "s" ? v * 1000 : v, unit: unit };
}

/**
 * 毫秒 → `YYYY-MM-DD HH:mm:ss`。
 * @param {number} ms
 * @param {{tzOffsetMinutes?:number}} [opts] 缺省 = 设备当前偏移（**结果里会回报实际用的偏移**）
 * @returns {{ok:boolean, out:string, tzOffsetMinutes:number, err?:string}}
 */
function devFormatDateTime(ms, opts){
  const tz = devTzOffset(opts);
  const t = Number(ms);
  if (!isFinite(t)) return { ok:false, err:E_TS, out:"", tzOffsetMinutes: tz };
  const d = new Date(t + tz * 60000);
  const p = function(n){ return (n < 10 ? "0" : "") + n; };
  const y = d.getUTCFullYear();
  const ys = (y < 0 ? "-" : "") + p(y < 0 ? -y : y);
  const out = ys + "-" + p(d.getUTCMonth()+1) + "-" + p(d.getUTCDate()) + " "
            + p(d.getUTCHours()) + ":" + p(d.getUTCMinutes()) + ":" + p(d.getUTCSeconds());
  return { ok:true, out: out, tzOffsetMinutes: tz };
}

/** 某年某月的天数（`mo` 是 1 起；用来挡 `2026-02-30` 这种「不存在」的日期）。 */
function devDaysInMonth(y, mo){
  const d = new Date(0);
  d.setUTCFullYear(y, mo, 0);      // monthIndex = mo → 上一个月 → day 0 = 本月最后一天
  return d.getUTCDate();
}

/**
 * 日期时间 → 毫秒。
 * ⚠️ **必须是真实存在的日历日**（`2026-02-30` 直接报错）——
 *   `Date.UTC` 会把它静默滚到 3 月 2 日 → 界面就会显示一个**用户没写的日期**。
 * @param {string} input `YYYY-MM-DD` 或 `YYYY-MM-DD HH:mm:ss`（`T` 分隔也接受）
 * @param {{tzOffsetMinutes?:number}} [opts]
 * @returns {{ok:boolean, ms:number, tzOffsetMinutes:number, err?:string}} 失败时 `ms` 必须是 0
 */
function devDateTimeToMs(input, opts){
  const tz = devTzOffset(opts);
  const s = String(input == null ? "" : input).trim();
  const m = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?$/.exec(s);
  if (!m) return { ok:false, err:E_TS, ms:0, tzOffsetMinutes: tz };
  const y = +m[1], mo = +m[2], da = +m[3];
  const hh = m[4] ? +m[4] : 0, mi = m[5] ? +m[5] : 0, ss = m[6] ? +m[6] : 0;
  if (mo < 1 || mo > 12 || da < 1 || da > 31) return { ok:false, err:E_TS, ms:0, tzOffsetMinutes: tz };
  if (hh > 23 || mi > 59 || ss > 59) return { ok:false, err:E_TS, ms:0, tzOffsetMinutes: tz };
  if (da > devDaysInMonth(y, mo)) return { ok:false, err:E_TS, ms:0, tzOffsetMinutes: tz };
  const d = new Date(0);
  d.setUTCFullYear(y, mo - 1, da);
  d.setUTCHours(hh, mi, ss, 0);
  return { ok:true, ms: d.getTime() - tz * 60000, tzOffsetMinutes: tz };
}

/**
 * 相对时间（“3 天前 / 2 个月前”）。
 * ⚠️ **月 / 年按墙上日历算**（不是 30 天 / 365 天近似）→ 跨月那几天不会算错。
 *    口径 = **日历月差 + 日序进位**（`now` 的日 > 目标的日 → 进 1 个月）。
 *    ⚠️ 这条口径的**已知副作用**：同一个月内「昨天」也会算成 **1 个月**（日历进位）→
 *    实现侧同口径（已上报，等产品确认是否要改）。
 * ⚠️ **不足 60 秒 → `now`**。
 * @param {number} ms 目标时刻
 * @param {number} nowMs 当前时刻
 * @param {{tzOffsetMinutes?:number}} [opts]
 * @returns {{ok:boolean, num:number, unit:string, past:boolean, diffMs:number, err?:string}}
 *          `unit` ∈ now / minute / hour / day / month / year；
 *          `diffMs` = **目标 − 现在**（正数 = 未来）；`past` = 目标是过去
 */
function devRelativeTime(ms, nowMs, opts){
  const o = opts || {};
  const t = Number(ms), now = Number(nowMs);
  if (!isFinite(t) || !isFinite(now)) return { ok:false, err:E_TS, num:0, unit:"now", past:false, diffMs:0 };
  const diff = t - now;                      // 正数 = 未来
  const abs = Math.abs(diff);
  const past = diff < 0;
  if (abs < 60000) return { ok:true, num:0, unit:"now", past:past, diffMs:diff };
  if (abs < 3600000) return { ok:true, num: Math.floor(abs/60000), unit:"minute", past:past, diffMs:diff };
  if (abs < 86400000) return { ok:true, num: Math.floor(abs/3600000), unit:"hour", past:past, diffMs:diff };
  /* 月 / 年：**墙上日历**算（固定偏移 → 没有夏令时问题）。 */
  const tz = devTzOffset(o);
  const a = new Date(t + tz * 60000), b = new Date(now + tz * 60000);
  /* ⚠️ **必须先分出「较早 / 较晚」再算整月差** —— 直接拿 (b − a) 算，
     在「目标时刻**在过去**」时**进位方向是反的**：
     实测 r45：昨天 → 报「1 个月」、29 天前 → 报「1 个月」、40 天前 → 报「2 个月」
     （而未来方向是对的）→ **同一个差值，前后方向给出不同答案 = 界面说谎**。
     → 改成**先排序再算** → 两个方向完全对称。 */
  const aFirst = (a.getTime() <= b.getTime());
  const earlier = aFirst ? a : b, later = aFirst ? b : a;
  let months = (later.getUTCFullYear() - earlier.getUTCFullYear()) * 12
             + (later.getUTCMonth() - earlier.getUTCMonth());
  if (later.getUTCDate() < earlier.getUTCDate()) months -= 1;   // 还没到同一个日 → 少算一个月
  if (months < 0) months = 0;
  if (months < 1) return { ok:true, num: Math.floor(abs/86400000), unit:"day", past:past, diffMs:diff };
  if (months < 12) return { ok:true, num: months, unit:"month", past:past, diffMs:diff };
  return { ok:true, num: Math.floor(months/12), unit:"year", past:past, diffMs:diff };
}

/* --------------------------------------------------------------------------
 * 9-5 Cron 解析 / 下次运行
 * -------------------------------------------------------------------------- */

/** Cron 的 5 段（**只支持 5 段**：分 时 日 月 周）。 */
const DEV_CRON_FIELDS = [
  { name:"minute", min:0, max:59 },
  { name:"hour",   min:0, max:23 },
  { name:"dom",    min:1, max:31 },
  { name:"month",  min:1, max:12 },
  { name:"dow",    min:0, max:7 }
];

/** 往后最多找 4 年（1464 天）→ 找不到匹配就报 E_CRON_NONE（**不无限循环**）。 */
const DEV_CRON_MAX_DAYS = 366 * 4;

/**
 * 解析 cron 的**一段**。
 * 支持：`*` / `n` / `a-b` / `a,b,c` / `*&#47;n` / `a-b/n` / `a/n`
 * （`a/n` = **a..max 步长 n**，Vixie 语义）。
 * ⚠️ 越界、反向区间（`5-1`）、步长 0 → **返回 null**（不猜）。
 * @param {string} text 一段文本
 * @param {{name:string,min:number,max:number}} spec 该段的取值范围
 * @returns {?number[]} 去重升序的取值；非法 = null
 */
function devCronField(text, spec){
  const out = [];
  const parts = String(text == null ? "" : text).split(",");
  for (let i = 0; i < parts.length; i++){
    const part = parts[i];
    if (part === "") return null;
    let step = 1, rangeText = part;
    const slash = part.indexOf("/");
    if (slash >= 0){
      rangeText = part.slice(0, slash);
      const stepText = part.slice(slash + 1);
      if (!/^\d+$/.test(stepText)) return null;
      step = parseInt(stepText, 10);
      if (step < 1) return null;                 // 步长 0 → 非法
    }
    let lo, hi;
    if (rangeText === "*"){
      lo = spec.min; hi = spec.max;
    } else {
      const dash = rangeText.indexOf("-");
      if (dash >= 0){
        const a = rangeText.slice(0, dash), b = rangeText.slice(dash + 1);
        if (!/^\d+$/.test(a) || !/^\d+$/.test(b)) return null;
        lo = parseInt(a, 10); hi = parseInt(b, 10);
        if (lo > hi) return null;                // 反向区间 → 非法
      } else {
        if (!/^\d+$/.test(rangeText)) return null;
        lo = parseInt(rangeText, 10);
        hi = (slash >= 0) ? spec.max : lo;       // `a/n` = a..max
      }
    }
    if (lo < spec.min || lo > spec.max || hi < spec.min || hi > spec.max) return null;   // 越界
    for (let v = lo; v <= hi; v += step) out.push(v);
  }
  if (!out.length) return null;
  /* 周 7 = 周日 → 归一成 0 */
  if (spec.name === "dow"){
    for (let i = 0; i < out.length; i++) if (out[i] === 7) out[i] = 0;
  }
  /* 去重 + 升序 */
  const uniq = [];
  for (let i = 0; i < out.length; i++) if (uniq.indexOf(out[i]) < 0) uniq.push(out[i]);
  uniq.sort(function(a,b){ return a - b; });
  return uniq;
}

/**
 * 解析 crontab 表达式（**只支持 5 段**：分 时 日 月 周）。
 * @param {string} expr
 * @returns {{ok:boolean, sets?:number[][], expr?:string, domRestricted?:boolean, dowRestricted?:boolean,
 *            err?:string, field?:number}}
 *          失败时 `field` = 出错的段序号（**0 起**）；段数不对 = -1
 */
function devCronParse(expr){
  const s = String(expr == null ? "" : expr).trim();
  const parts = s.split(/\s+/).filter(function(x){ return x !== ""; });
  if (parts.length !== 5) return { ok:false, err:E_CRON, field:-1 };
  const sets = [];
  for (let i = 0; i < 5; i++){
    const set = devCronField(parts[i], DEV_CRON_FIELDS[i]);
    if (!set) return { ok:false, err:E_CRON, field:i };
    sets.push(set);
  }
  return { ok:true, sets:sets, expr:s, domRestricted: parts[2] !== "*", dowRestricted: parts[4] !== "*" };
}

/**
 * 下次运行时间（往后找 `n` 个）。
 * ⚠️ **日 / 周同时被限定时取「或」**（crontab 标准语义：`0 0 13 * 5` = 每月 13 号
 *   **或** 每个周五）→ 与 Vixie cron 一致。
 * ⚠️ **起点是 `from` 之后的下一分钟**（同一分钟内不重复）。
 * @param {string} expr crontab 表达式
 * @param {number} fromMs 起算时刻
 * @param {number} [n] 要几个（缺省 1）
 * @param {{tzOffsetMinutes?:number}} [opts]
 * @returns {{ok:boolean, times?:number[], tzOffsetMinutes?:number, expr?:string,
 *            err?:string, field?:number}}
 *          4 年内找不到匹配 → E_CRON_NONE（`field` = -1）；表达式本身非法 → E_CRON
 */
function devCronNext(expr, fromMs, n, opts){
  const o = opts || {};
  const tz = devTzOffset(o);
  const parsed = devCronParse(expr);
  if (!parsed.ok) return { ok:false, err:E_CRON, field:-1, times:[] };
  let count = (n == null) ? 1 : Math.floor(Number(n));
  if (!isFinite(count) || count < 1) count = 1;
  const from = Number(fromMs);
  if (!isFinite(from)) return { ok:false, err:E_CRON, field:-1, times:[] };
  const minuteSet = parsed.sets[0], hourSet = parsed.sets[1];
  const domSet = parsed.sets[2], monthSet = parsed.sets[3], dowSet = parsed.sets[4];
  /* 起点 = from 之后的**下一分钟**（同一分钟内不重复） */
  const localFrom = from + tz * 60000;
  const startLocal = Math.floor(localFrom / 60000) * 60000 + 60000;
  const startDay = Math.floor(startLocal / 86400000) * 86400000;
  const times = [];
  for (let day = 0; day < DEV_CRON_MAX_DAYS; day++){
    const dayStart = startDay + day * 86400000;
    const d = new Date(dayStart);
    if (monthSet.indexOf(d.getUTCMonth() + 1) < 0) continue;
    const domOk = domSet.indexOf(d.getUTCDate()) >= 0;
    const dowOk = dowSet.indexOf(d.getUTCDay()) >= 0;
    const dayOk = (parsed.domRestricted && parsed.dowRestricted) ? (domOk || dowOk)
               : parsed.domRestricted ? domOk
               : parsed.dowRestricted ? dowOk : true;
    if (!dayOk) continue;
    for (let hi = 0; hi < hourSet.length; hi++){
      for (let mi = 0; mi < minuteSet.length; mi++){
        const local = dayStart + hourSet[hi] * 3600000 + minuteSet[mi] * 60000;
        if (local < startLocal) continue;        // 已过去的分钟不算
        times.push(local - tz * 60000);
        if (times.length >= count) return { ok:true, times:times, tzOffsetMinutes:tz, expr:parsed.expr };
      }
    }
  }
  /* 4 年窗口内**至少命中过一次** → 就把命中的都返回（可能少于 n）；
     一个都没命中 → E_CRON_NONE。 */
  if (times.length) return { ok:true, times:times, tzOffsetMinutes:tz, expr:parsed.expr };
  return { ok:false, err:E_CRON_NONE, field:-1, times:[] };
}

/* --------------------------------------------------------------------------
 * 9-6 颜色转换（HEX / RGB / HSL）
 * -------------------------------------------------------------------------- */

/** 0–255 归一（超范围截断；非数 → 0）。 */
function devClamp255(v){
  const n = Math.round(Number(v));
  if (!isFinite(n)) return 0;
  return Math.max(0, Math.min(255, n));
}

/**
 * RGB → `#RRGGBB`（**大写**；不足两位补 0；超范围截断）。
 * @param {number} r @param {number} g @param {number} b
 * @returns {string}
 */
function devRgbToHex(r, g, b){
  const p = function(v){
    const s = devClamp255(v).toString(16).toUpperCase();
    return s.length < 2 ? "0" + s : s;
  };
  return "#" + p(r) + p(g) + p(b);
}

/**
 * RGB → HSL（`[h, s, l]`；h 0–360，s/l 0–100，**整数**）。
 * @param {number} r @param {number} g @param {number} b
 * @returns {number[]}
 */
function devRgbToHsl(r, g, b){
  const R = devClamp255(r)/255, G = devClamp255(g)/255, B = devClamp255(b)/255;
  const mx = Math.max(R,G,B), mn = Math.min(R,G,B);
  const l = (mx + mn)/2;
  let h = 0, s = 0;
  if (mx !== mn){
    const dd = mx - mn;
    s = (l > 0.5) ? dd / (2 - mx - mn) : dd / (mx + mn);
    if (mx === R) h = (G - B)/dd + (G < B ? 6 : 0);
    else if (mx === G) h = (B - R)/dd + 2;
    else h = (R - G)/dd + 4;
    h = h * 60;
  }
  return [Math.round(h), Math.round(s*100), Math.round(l*100)];
}

/**
 * HSL → RGB（`[r, g, b]`；0–255 整数；h 归一到 0–360，s/l 截断到 0–100）。
 * @param {number} h @param {number} s @param {number} l
 * @returns {number[]}
 */
function devHslToRgb(h, s, l){
  let H = Number(h); if (!isFinite(H)) H = 0;
  H = ((H % 360) + 360) % 360;
  let S = Number(s); if (!isFinite(S)) S = 0; S = Math.max(0, Math.min(100, S));
  let L = Number(l); if (!isFinite(L)) L = 0; L = Math.max(0, Math.min(100, L));
  const C = (1 - Math.abs(2*L/100 - 1)) * S/100;
  const X = C * (1 - Math.abs((H/60) % 2 - 1));
  const m = L/100 - C/2;
  let r1 = 0, g1 = 0, b1 = 0;
  if (H < 60){ r1 = C; g1 = X; }
  else if (H < 120){ r1 = X; g1 = C; }
  else if (H < 180){ g1 = C; b1 = X; }
  else if (H < 240){ g1 = X; b1 = C; }
  else if (H < 300){ r1 = X; b1 = C; }
  else { r1 = C; b1 = X; }
  return [ Math.round((r1+m)*255), Math.round((g1+m)*255), Math.round((b1+m)*255) ];
}

/**
 * 解析颜色（`#RGB` / `#RRGGBB` / 无 `#` 的 hex / `rgb(r,g,b)` / `hsl(h,s%,l%)`）。
 * ⚠️ **非法一律报错**（**不猜**）；`rgb()` 分量 > 255、`hsl()` 的 s/l > 100 → 报错。
 * @param {string} input
 * @returns {{ok:boolean, hex:string, rgb:?number[], hsl:?number[], err?:string}}
 */
function devColorParse(input){
  const s = String(input == null ? "" : input).trim();
  let rgb = null;
  if (/^#?[0-9A-Fa-f]{3}$/.test(s)){
    const h = s.replace(/^#/, "");
    rgb = [ parseInt(h.charAt(0)+h.charAt(0), 16),
            parseInt(h.charAt(1)+h.charAt(1), 16),
            parseInt(h.charAt(2)+h.charAt(2), 16) ];
  } else if (/^#?[0-9A-Fa-f]{6}$/.test(s)){
    const h = s.replace(/^#/, "");
    rgb = [ parseInt(h.slice(0,2),16), parseInt(h.slice(2,4),16), parseInt(h.slice(4,6),16) ];
  } else {
    const m = /^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$/i.exec(s);
    if (m){
      const a = +m[1], b = +m[2], c = +m[3];
      if (a > 255 || b > 255 || c > 255) return { ok:false, err:E_COLOR, hex:"", rgb:null, hsl:null };
      rgb = [a, b, c];
    } else {
      const h = /^hsl\(\s*(-?\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)%\s*,\s*(\d+(?:\.\d+)?)%\s*\)$/i.exec(s);
      if (!h) return { ok:false, err:E_COLOR, hex:"", rgb:null, hsl:null };
      const ss = +h[2], ll = +h[3];
      if (ss > 100 || ll > 100) return { ok:false, err:E_COLOR, hex:"", rgb:null, hsl:null };
      rgb = devHslToRgb(+h[1], ss, ll);
    }
  }
  return { ok:true, hex: devRgbToHex(rgb[0], rgb[1], rgb[2]), rgb: rgb,
           hsl: devRgbToHsl(rgb[0], rgb[1], rgb[2]) };
}

/**
 * 对比色（色相 + 180°）。
 * @param {string} input
 * @returns {{ok:boolean, hex:string, rgb:?number[], hsl:?number[], err?:string}}
 */
function devColorComplement(input){
  const p = devColorParse(input);
  if (!p.ok) return { ok:false, err:E_COLOR, hex:"", rgb:null, hsl:null };
  const rgb = devHslToRgb((p.hsl[0] + 180) % 360, p.hsl[1], p.hsl[2]);
  return { ok:true, hex: devRgbToHex(rgb[0], rgb[1], rgb[2]), rgb: rgb,
           hsl: devRgbToHsl(rgb[0], rgb[1], rgb[2]) };
}

/**
 * 最接近的 Mard 色号（**复用色卡与 ΔE76**；不重写色卡）。
 * ⚠️ `delta` 是**真实的 Lab ΔE76**（输入色 vs 该色号），不是 0。
 * @param {string} input
 * @returns {{ok:boolean, bead:?{id:string,s:string,hex:string}, delta:number, index:number, err?:string}}
 */
function devColorNearestBead(input){
  const p = devColorParse(input);
  if (!p.ok) return { ok:false, err:E_COLOR, bead:null, delta:-1 };
  const idx = nearestBead(p.rgb[0], p.rgb[1], p.rgb[2]);
  if (idx < 0) return { ok:false, err:E_COLOR, bead:null, delta:-1 };
  const bead = BEAD_PALETTE[idx];
  const a = rgbToLab(p.rgb[0], p.rgb[1], p.rgb[2]);
  const b = rgbToLab(hexToRgb(bead.hex)[0], hexToRgb(bead.hex)[1], hexToRgb(bead.hex)[2]);
  const dl = a[0]-b[0], da = a[1]-b[1], db = a[2]-b[2];
  return { ok:true, bead: { id: bead.id, s: bead.s, hex: bead.hex },
           delta: Math.sqrt(dl*dl + da*da + db*db), index: idx };
}

/* ==========================================================================
 * 9.5 哈希族 / UUID v4 / 进制转换（二期第九批 · r50 · 底账 R-22 的第 1、2、3 项）
 * ============================================================================
 * ⚠️ **这里的实现与 `miniprogram/utils/kit.js` 是两份独立实现**（不是抄）→
 *   两边由 `docs/requirements/kit/tools/kit-cross-check.js` **大批量对拍**，
 *   漂了就当场判红（r50 的实测：3000 组大整数往返 + 哈希逐字节 + 进制往返，全一致）。
 * ⚠️ **参照物是一手标准文本，不抄任何一边的输出**：
 *   MD5 = RFC 1321 §3 + 附录 A.5；SHA-1 = RFC 3174 §4/§5/§6.1；SHA-256 = RFC 6234 §6；
 *   UUID = RFC 9562 §5.4 + RFC 4122 §4.1.1。
 * ⚠️ **长度字段的字节序**：MD5 = 小端；SHA-1 / SHA-256 = **大端**（RFC 3174 §4.c 的例子
 *   `00000000 00000028`）→ 三个算法共用一套填充时**必须分别传**，写死一种 = 三个全错。
 */

/** 哈希族错误码 / UUID 族错误码 / 进制族错误码（**跨端一致的字符串**）。 */
const E_HASH_ALG = "E_HASH_ALG";
const E_UUID = "E_UUID";
const E_RADIX = "E_RADIX";

/** 支持的哈希算法（**顺序即界面展示顺序**）。 */
const DEV_HASH_ALGS = ["md5", "sha1", "sha256"];
/** 支持的进制（**顺序 = 界面展示顺序**）。 */
const DEV_RADIX_BASES = [2, 8, 10, 16, 32, 36];
/** 十六进制数字表（**小写** —— 与 RFC 1321 附录 A.5 的向量写法一致）。 */
const HEX_LOWER = "0123456789abcdef";
/** 大于 10 的进制用字母表示（**大写** —— 经典数位写法，如 `0xFF`）。 */
const RADIX_ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";
/** 输入字符数上限（**防大数把界面卡住**）。 */
const DEV_RADIX_MAX_INPUT = 512;
/** 中间十进制数字数组的位数上限。 */
const DEV_RADIX_MAX_DEC = 1024;
/** 输出位数上限。 */
const DEV_RADIX_MAX_OUT = 4096;

/**
 * MD5 的 T 表（RFC 1321 §3：`T[i] = floor(2^32 × |sin(i)|)`，i = 1..64，单位弧度）。
 * ⚠️ **硬编码，不在运行时算 sin** —— 运行时 `Math.sin` 的舍入在不同 JS 引擎上未必逐位一致。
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

/** MD5 每步的循环左移位数（RFC 1321 §3）。 */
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
  const lo = (len << 3) >>> 0;
  const hi = Math.floor(len / 536870912) >>> 0;
  const zeros = (56 - ((len + 1) % 64) + 64) % 64;
  const out = bytes.slice();
  out.push(0x80);
  for (let i = 0; i < zeros; i++) out.push(0);
  if (bigEndianLen){
    out.push((hi >>> 24) & 255, (hi >>> 16) & 255, (hi >>> 8) & 255, hi & 255);
    out.push((lo >>> 24) & 255, (lo >>> 16) & 255, (lo >>> 8) & 255, lo & 255);
  } else {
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
 * @returns {{ok:boolean, alg:string, hex:string, bytes:number, digest:?number[], err?:string}}
 */
function devHash(text, alg){
  const a = String(alg == null ? "" : alg).toLowerCase();
  if (DEV_HASH_ALGS.indexOf(a) < 0) return { ok:false, err:E_HASH_ALG, alg:a, hex:"", bytes:0 };
  const bytes = devUtf8Bytes(text == null ? "" : text);
  let digest;
  if (a === "md5") digest = devMd5Bytes(bytes);
  else if (a === "sha1") digest = devSha1Bytes(bytes);
  else digest = devSha256Bytes(bytes);
  return { ok:true, alg:a, hex:devBytesToHex(digest), bytes:bytes.length, digest:digest };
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

/**
 * UUID v4：16 字节随机 → `8-4-4-4-12`（RFC 9562 §5.4）。
 * ⚠️ **版本位与变体位由本函数钉死**（第 7 字节高 4 位 = 4；第 9 字节高 2 位 = `10`）。
 * @param {number[]} bytes **恰好 16 个** 0~255 的整数
 * @returns {{ok:boolean, uuid:string, version:number, variant:string, err?:string}}
 */
function devUuidV4(bytes){
  if (!Array.isArray(bytes) || bytes.length !== 16) return { ok:false, err:E_UUID, uuid:"" };
  const b = [];
  for (let i = 0; i < 16; i++){
    const v = bytes[i];
    if (typeof v !== "number" || !isFinite(v) || Math.floor(v) !== v || v < 0 || v > 255){
      return { ok:false, err:E_UUID, uuid:"" };
    }
    b.push(v);
  }
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  const hex = devBytesToHex(b);
  return {
    ok:true,
    uuid: hex.slice(0, 8) + "-" + hex.slice(8, 12) + "-" + hex.slice(12, 16) +
          "-" + hex.slice(16, 20) + "-" + hex.slice(20, 32),
    version: 4,
    variant: "10"
  };
}

/**
 * 校验一个字符串**结构上**是不是 UUID v4（格式 + 版本位 + 变体位）。
 * ⚠️ **判不了「值对不对」** —— UUID 的值是随机的 → 只能验结构。
 */
function devUuidIsV4(str){
  const t = String(str == null ? "" : str).trim().toLowerCase();
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(t)) return false;
  if (t.charAt(14) !== "4") return false;
  if ("89ab".indexOf(t.charAt(19)) < 0) return false;
  return true;
}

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
  return { q:devDecTrim(out), r:rem };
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
  return { digits:devDecTrim(d), neg:neg };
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
 * ⚠️ **只做整数**；⚠️ **任意精度**（内部用**十进制数字数组**算，不经过 `Number`）。
 * @returns {{ok:boolean, from:number, negative:boolean, digits:number, list:{base:number, idx:number, value:string}[], err?:string}}
 */
function devRadixConvert(text, fromBase){
  const base = Number(fromBase);
  if (DEV_RADIX_BASES.indexOf(base) < 0) return { ok:false, err:E_RADIX, list:[] };
  const parsed = devRadixParse(text, base);
  if (!parsed) return { ok:false, err:E_RADIX, list:[] };
  const isZero = (parsed.digits.length === 1 && parsed.digits[0] === 0);
  const list = [];
  for (let i = 0; i < DEV_RADIX_BASES.length; i++){
    const b = DEV_RADIX_BASES[i];
    const s = devRadixFormat(parsed.digits, b);
    if (s === null) return { ok:false, err:E_RADIX, list:[] };
    list.push({ base:b, idx:i, value:(parsed.neg && !isZero) ? ("-" + s) : s });
  }
  return { ok:true, from:base, negative:parsed.neg, digits:parsed.digits.length, list:list };
}

/** 进制转换（只取一个目标进制）。 */
function devRadixConvertTo(text, fromBase, toBase){
  const r = devRadixConvert(text, fromBase);
  if (!r.ok) return { ok:false, err:E_RADIX, value:"" };
  const t = Number(toBase);
  for (let i = 0; i < r.list.length; i++){
    if (r.list[i].base === t) return { ok:true, value:r.list[i].value };
  }
  return { ok:false, err:E_RADIX, value:"" };
}

/* ==========================================================================
 * 10. 二维码生成（二期第五批 · r46）：文本 → 二维码矩阵（**只生成，不解码**）
 * ============================================================================
 * ⚠️ **只做生成，不做解码**（r46 的口径决策）：
 *   - **生成** = 纯计算（位流 → RS 纠错 → 掩模 → 矩阵）→ **零出网 / 零权限 / 零存储**；
 *   - **解码** = 要相机 + 图像识别 → 真机不可验 → **明确不做**。
 * ⚠️ **只做字节模式**（UTF-8，模式指示符 0100），**不自动切数字 / 字母模式**：
 *   字节模式对**任意 UTF-8 文本**都成立 → 行为可预测、可测。
 * ⚠️ **不偷偷升纠错等级**：用户选 L 就是 L（参考实现 nayuki 默认会 `boostecl` 升 L→M→Q→H，
 *   **裁判侧已关掉**，对拍时也必须关掉 → 两边口径才一致）。
 * ⚠️ **装不下就如实报错**（`E_QR_TOO_LONG`），**绝不截断内容**（截断 = 界面说谎）。
 * ⚠️ **这里的实现与 `miniprogram/utils/kit.js` 是两份独立实现**（不是抄）→
 *   由 `tools/kit-cross-check.js` 对拍守着：两边各算各的，谁错了当场抓出来。
 * ⚠️ **期望值不得抄本实现的输出**（r45 确立的「参照物原则」）→ 断言里的期望值来自
 *   **nayuki/QR-Code-generator（MIT）** 的 Python 参考实现（`boostecl=False`）。
 * ========================================================================== */

/** 二维码错误码（2 个；**值**与实现侧一致 → 对拍时比值不比名）。 */
const E_QR_EMPTY = "E_QR_EMPTY";
const E_QR_TOO_LONG = "E_QR_TOO_LONG";
/** 与实现侧**同名**的别名（值一样）→ 对拍器可以直接比常量。 */
const DEV_QR_EMPTY_ERR = E_QR_EMPTY;
const DEV_QR_ERR = E_QR_TOO_LONG;

/** 版本上限（本轮只做 1..10；超出 → 如实报错，不截断） */
const DEV_QR_MAX_VERSION = 10;

/**
 * **容量登记表**（ISO/IEC 18004；单位：**字节**，字节模式 UTF-8）。
 * 索引 0 是占位（版本从 1 起）。
 * ⚠️ **这份表是「登记值」（一手核对过官方表）** → 页面用来显示「这一版最多能放多少字节」。
 */
const DEV_QR_CAPACITY = {
  L: [0, 17, 32, 53, 78, 106, 134, 154, 192, 230, 271],
  M: [0, 14, 26, 42, 62, 84, 106, 122, 152, 180, 213]
};

/**
 * **静默区**（quiet zone）：二维码四周必须留的空白模块数。
 * ⚠️ **ISO/IEC 18004 要求至少 4 个模块** —— 少了会显著降低识别率。
 * ⚠️ **放在 L1 而不是页面层**：它是**规格的一部分** → 页面自己写就可能写小。
 */
const DEV_QR_QUIET = 4;

/** 导出时每个模块的像素边长（px）—— 印出来也扫得出。 */
const DEV_QR_EXPORT_CELL = 10;

/**
 * 二维码在画布上的**布局**（几何一律在 L1，页面不得自己算）。
 * ⚠️ **模块宽必须取整**：缩成小数倍 → 边缘被插值 → 部分扫码器扫不出。
 * ⚠️ **必须装得下**：`span`（含静默区的实际占边长）**不得**超过 `stage`。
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

/**
 * 文本 → 二维码矩阵（**字节模式 / UTF-8**；只生成，不解码）。
 * @param {string} text 文本（空 → E_QR_EMPTY）
 * @param {{ecc?: "L"|"M"}} [opts] opts.ecc 默认 "L"（**不偷偷升等级**）
 * @returns {{ok:true,size:number,version:number,ecc:string,mask:number,modules:number[][]}
 *          |{ok:false,err:string}}
 */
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
 * 11. 亲戚关系计算器（二期第六批 · r47）：关系链 → 亲属称谓（+ 反向）
 * ============================================================================
 * 目标：把「爸爸的哥哥的儿子」这种**关系链**翻译成中文亲属称谓，
 *      并能反查「他该叫我什么」。
 *
 * ⚠️ **与实现侧的关系**：`miniprogram/utils/kit.js` 第 8 节是**另一份实现**
 *    （不跨目录 require）→ 两边各算各的，由 `tools/kit-cross-check.js` 对拍盯着漂移。
 *    期望值在 `tools/kit-assert.js` 里**写死**（不抄任何一边的输出）。
 *
 * ⚠️ **原型侧 L1 允许中文**（与实现侧不同）：
 *    实现侧 L1 必须**零中文字面量**（称谓词表在 `miniprogram/i18n/kinship-data.js`）；
 *    而原型侧 L1 本来就带中文表（`UNITS` / `PHOTO_SIZES` / `bmiLevel` 的 label）→
 *    所以称谓词表 `KIN_TERMS` **直接放在本节**（原型是给人看的评审物）。
 *    ⚠️ **页面层仍然不许自己算称谓**：一律调 `kinshipResolve` + 查 `KIN_TERMS`。
 *
 * ⚠️ **口径（照抄实现侧已冻结的契约，不自行改设计）**：
 *    - **通称优先**（母亲的哥哥 → 「舅舅」，不是「大舅」）；
 *    - **「外」标记挂在母系环节上**（`f,m,f` = 曾外祖父、`m,f,f` = 外曾祖父）；
 *    - **归并**：同一父母的兄弟姐妹共享父母（`f,ob,m` = 奶奶，不是「伯奶奶」）；
 *    - **家族假设**（写进界面文案，不藏着）：继亲 / 重组家庭不在本工具的假设内。
 *
 * ⚠️ **算法是「生成式」的，不是查表式的**：
 *    ① 先把关系链**归并**成一条**规范链**；
 *    ② 再判**角色**（辈分差 / 血缘线 / 性别 / 长幼）；
 *    ③ 最后按角色查**词条 id**。
 *    ⚠️ **为什么不用「链 → 词」的平铺表**：平铺表把「外」字挂在哪一环、
 *       「伯/叔」和「大/小」怎么分，全部塞进数据里 → 数据一大就自相矛盾
 *       （实测：两份独立实现对「外曾外祖父」的反向叫法**互相打架**）。
 *
 * ⚠️ **反向（对方叫我什么）本轮只做一部分**：
 *    - **曾祖辈的反向本轮明确不做** → `reverseOk=false` / `reverseIds=[]`
 *      （两份独立实现对「外」挂在「曾」前还是后互相矛盾 → **不猜**，如实留空）；
 *    - **长幼未知时，两种读法的反向都要算**（`xb` 的反向 = 弟弟 + 哥哥）。
 * ========================================================================== */

/* ---------- 原子表（12 个）---------- */

/**
 * 原子：性别 / 辈分差 / 长幼 / 是否配偶。
 * ⚠️ **键必须与词表 `KIN_ATOM_LABELS` 一一对应**（守卫钉死在断言里）。
 */
const KIN_ATOMS = {
  f:  { sex:1, gen: 1, ord:null },            // 父
  m:  { sex:0, gen: 1, ord:null },            // 母
  s:  { sex:1, gen:-1, ord:null },            // 子
  d:  { sex:0, gen:-1, ord:null },            // 女
  h:  { sex:1, gen: 0, ord:null, spouse:1 }, // 夫
  w:  { sex:0, gen: 0, ord:null, spouse:1 }, // 妻
  ob: { sex:1, gen: 0, ord:"e" },             // 兄（年长）
  lb: { sex:1, gen: 0, ord:"y" },             // 弟（年幼）
  os: { sex:0, gen: 0, ord:"e" },             // 姐（年长）
  ls: { sex:0, gen: 0, ord:"y" },             // 妹（年幼）
  xb: { sex:1, gen: 0, ord:null },            // 兄弟（长幼未知）
  xs: { sex:0, gen: 0, ord:null }             // 姐妹（长幼未知）
};

/** 原子分类（判定用；**页面不碰这一层**）。 */
const KIN_UP     = { f:1, m:1 };               // 直系长辈
const KIN_DOWN   = { s:1, d:1 };               // 直系晚辈
const KIN_SIB    = { ob:1, lb:1, os:1, ls:1, xb:1, xs:1 };  // 兄弟姐妹
const KIN_SPOUSE = { h:1, w:1 };               // 配偶

/** 原子 → 中文（拼「关系链」用：爸爸的哥哥）。 */
const KIN_ATOM_LABELS = {
  f:"爸爸", m:"妈妈",
  ob:"哥哥", lb:"弟弟", os:"姐姐", ls:"妹妹",
  xb:"兄弟", xs:"姐妹",
  h:"老公", w:"老婆",
  s:"儿子", d:"女儿"
};

/** 关系链的连接词（「爸爸**的**哥哥」）。 */
const KIN_CHAIN_JOIN = "的";

/* ---------- 词表（75 条）---------- */

/**
 * 词条 id → 中文称谓。
 * ⚠️ **与实现侧 `miniprogram/i18n/kinship-data.js` 的 `terms` 一一对应**（75 条）：
 *   少一条 → 那一项渲染成空白；多一条 → L1 根本不会返回它（死数据）。
 *   两端都有守卫钉死（断言 + 对拍）。
 */
const KIN_TERMS = {
  // —— 自己 / 父母 ——
  "K.SELF": "自己",
  "K.FATHER": "爸爸",
  "K.MOTHER": "妈妈",
  // —— 祖辈（**「外」标记挂在母系环节上**：f→m 的那一环是母系 → 挂一个「外」）——
  "K.ANC_FF": "爷爷",
  "K.ANC_FM": "奶奶",
  "K.ANC_MF": "外公",
  "K.ANC_MM": "外婆",
  "K.ANC_FFF": "曾祖父",
  "K.ANC_FFM": "曾祖母",
  "K.ANC_FMF": "曾外祖父",
  "K.ANC_FMM": "曾外祖母",
  "K.ANC_MFF": "外曾祖父",
  "K.ANC_MFM": "外曾祖母",
  "K.ANC_MMF": "外曾外祖父",
  "K.ANC_MMM": "外曾外祖母",
  // —— 旁系长辈 ——
  "K.PAT_UNCLE_E": "伯父",
  "K.PAT_UNCLE_Y": "叔叔",
  "K.PAT_AUNT": "姑姑",
  "K.JIU_UNCLE": "舅舅",
  "K.YI_AUNT": "姨妈",
  "K.PAT_UNCLE_W_E": "伯母",
  "K.PAT_UNCLE_W_Y": "婶婶",
  "K.GU_AUNT_H": "姑父",
  "K.JIU_UNCLE_W": "舅妈",
  "K.YI_AUNT_H": "姨父",
  // —— 平辈 ——
  "K.SIB_M_E": "哥哥",
  "K.SIB_M_Y": "弟弟",
  "K.SIB_F_E": "姐姐",
  "K.SIB_F_Y": "妹妹",
  "K.C_PAT_M_E": "堂哥",
  "K.C_PAT_M_Y": "堂弟",
  "K.C_PAT_F_E": "堂姐",
  "K.C_PAT_F_Y": "堂妹",
  "K.C_GU_M_E": "姑表哥",
  "K.C_GU_M_Y": "姑表弟",
  "K.C_GU_F_E": "姑表姐",
  "K.C_GU_F_Y": "姑表妹",
  "K.C_JIU_M_E": "舅表哥",
  "K.C_JIU_M_Y": "舅表弟",
  "K.C_JIU_F_E": "舅表姐",
  "K.C_JIU_F_Y": "舅表妹",
  "K.C_YI_M_E": "姨表哥",
  "K.C_YI_M_Y": "姨表弟",
  "K.C_YI_F_E": "姨表姐",
  "K.C_YI_F_Y": "姨表妹",
  // —— 晚辈 ——
  "K.SON": "儿子",
  "K.DAUGHTER": "女儿",
  "K.NEPHEW": "侄子",
  "K.NIECE": "侄女",
  "K.MAT_NEPHEW": "外甥",
  "K.MAT_NIECE": "外甥女",
  "K.GRANDSON": "孙子",
  "K.GRANDDAUGHTER": "孙女",
  "K.MAT_GRANDSON": "外孙",
  "K.MAT_GRANDDAUGHTER": "外孙女",
  // —— 姻亲 ——
  "K.HUSBAND": "老公",
  "K.WIFE": "老婆",
  "K.FATHER_IN_LAW": "公公",
  "K.MOTHER_IN_LAW": "婆婆",
  "K.FATHER_IN_LAW_W": "岳父",
  "K.MOTHER_IN_LAW_W": "岳母",
  "K.SIB_M_W_E": "嫂子",
  "K.SIB_M_W_Y": "弟媳",
  "K.SIB_F_H_E": "姐夫",
  "K.SIB_F_H_Y": "妹夫",
  "K.DAUGHTER_IN_LAW": "儿媳",
  "K.SON_IN_LAW": "女婿",
  // —— 反向用词（对方叫我：小叔子 / 大伯子 / 小舅子 / 大舅子 …）——
  "K.IW_SIB_M_E": "小叔子",
  "K.IW_SIB_M_Y": "大伯子",
  "K.IW_SIB_F_E": "小舅子",
  "K.IW_SIB_F_Y": "大舅子",
  "K.IW_SIB_M_E_F": "小姑子",
  "K.IW_SIB_M_Y_F": "大姑子",
  "K.IW_SIB_F_E_F": "小姨子",
  "K.IW_SIB_F_Y_F": "大姨子"
};

/**
 * 词条 id → 规范关系链（供「关系链」展示；中文由 `KIN_ATOM_LABELS` 拼）。
 * ⚠️ **键必须与 `KIN_TERMS` 一一对应**（75 条，守卫钉死）。
 */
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

/** 错误码（**只有这 4 个**；与实现侧同名同值 → 对拍时比值不比名）。 */
const KIN_ERR = {
  E_KIN_CHAIN: "E_KIN_CHAIN",          // 入参不是字符串 / 数组
  E_KIN_ATOM: "E_KIN_ATOM",            // 关系里有不认识的部分
  E_KIN_DEPTH: "E_KIN_DEPTH",          // 层数超过上限
  E_KIN_UNSUPPORTED: "E_KIN_UNSUPPORTED" // 形态算不了（如「老公的儿子」）
};

/**
 * 错误码 → 中文原因（**页面不许显示机器码** → 原型侧把中文放在 L1，页面只查表）。
 */
const KIN_ERR_TEXT = {
  E_KIN_CHAIN: "关系格式不对",
  E_KIN_ATOM: "关系里有不认识的部分",
  E_KIN_DEPTH: "层数太深了",
  E_KIN_UNSUPPORTED: "这种关系算不了"
};

/** 关系链的最大层数（超过就算不了，如实报错）。 */
const KIN_MAX_DEPTH = 4;

/* ---------- 第一步：把链归并成「规范链」 ---------- */

/**
 * 归并：**同一父母的兄弟姐妹共享父母** → `[长辈, 兄弟姐妹, 长辈…]` 折成 `[长辈, 长辈…]`。
 * 例：`f,ob,m`（爸爸的哥哥的妈妈）→ `f,m`（奶奶）；`f,ob,f` → `f,f`（爷爷）。
 * ⚠️ **折完后面必须全是直系长辈** —— 否则这个形态算不了（如实报错，不猜）。
 * @returns {string[]|null} 规范链；null = 形态不支持
 */
function kinFold(chain){
  if (chain.length < 3) return chain;
  if (!KIN_UP[chain[0]] || !KIN_SIB[chain[1]] || !KIN_UP[chain[2]]) return chain;
  const rest = chain.slice(3);
  for (let i = 0; i < rest.length; i++) if (!KIN_UP[rest[i]]) return null;
  return [chain[0], chain[2]].concat(rest);
}

/* ---------- 第二步：判角色 ---------- */

/**
 * 角色描述。
 * ⚠️ **「链必须被完整消费」铁律（r47 实测踩到的最严重缺陷）**：
 *   每个分支只认**固定段数**（2 段或 3 段）→ 链更长时**必须返回 null（算不了）**，
 *   **不许只答前缀**（那等于给了一个不对应的称呼 = **界面说谎**，
 *   违反 DoD 113⑥「算不了就如实说算不了」）。
 *   例：`ob,s,f`（哥哥→儿子→父亲）曾被答成「侄子」—— 那是 2 段链的答案；
 *        `h,f,f`（丈夫→父亲→父亲）曾被答成「公公」—— 那是 2 段链的答案。
 *   ⚠️ **不受此限的两条**（它们**本来就消费整条链**）：
 *     · **直系祖先**（全是 up 的链）· **归并**（`(up, sibling, up…)`）。
 * @typedef {Object} KinRole
 * @property {string} kind   角色名（self/parent/ancestor/uncle/uncleSpouse/cousin/
 *                            sibling/sibAmb/sibSpouse/nephew/child/grandchild/spouse/
 *                            inlawParent/childInlaw/inlawSib）
 * @property {number} gen    辈分差（正 = 长辈 / 0 = 平辈 / 负 = 晚辈）
 * @property {string} line   血缘线（pat 父系 / gu 姑系 / jiu 舅系 / yi 姨系 / mat 母系直系 / self 本支）
 * @property {number} sex    对方性别（1 男 / 0 女 / -1 未知）
 * @property {string|null} ord 长幼（"e" 年长 / "y" 年幼 / null 未知）
 */
function kinClassify(c){
  if (!c.length) return { kind:"self", gen:0, line:"self", sex:-1, ord:null };

  const a0 = c[0];

  /* —— ① 直系长辈（父母 / 祖辈 / 曾祖辈）—— */
  if (KIN_UP[a0]){
    if (c.length === 1) return { kind:"parent", gen:1, line:a0 === "f" ? "pat" : "mat", sex:a0 === "f" ? 1 : 0, ord:null };
    const a1 = c[1];
    if (KIN_UP[a1]){
      for (let i = 1; i < c.length; i++) if (!KIN_UP[c[i]]) return null;   // 后面必须全是长辈
      return { kind:"ancestor", gen:c.length, line:a0 === "f" ? "pat" : "mat",
               ups:c.slice(), sex:c[c.length - 1] === "f" ? 1 : 0, ord:null };
    }
    if (KIN_SIB[a1]){
      const sib = KIN_ATOMS[a1];
      /* 血缘线：父系的男 → 伯/叔线；父系的女 → 姑线；母系的男 → 舅线；母系的女 → 姨线。 */
      const line = a0 === "f" ? (sib.sex === 1 ? "pat" : "gu") : (sib.sex === 1 ? "jiu" : "yi");
      if (c.length === 2) return { kind:"uncle", gen:1, line:line, sex:sib.sex, ord:sib.ord };
      const a2 = c[2];
      if (KIN_SPOUSE[a2]){
        /* 旁系长辈的配偶：伯/叔+妻 → 伯母/婶婶；姑+夫 → 姑父；舅+妻 → 舅妈；姨+夫 → 姨父
         * ⚠️ 本分支只认 **3 段**（up, sibling, spouse）→ 更长的链**不许只答前缀** → 算不了。 */
        if (c.length > 3) return null;
        const sp = KIN_ATOMS[a2];
        if (line === "pat" && sp.sex === 0) return { kind:"uncleSpouse", gen:1, line:line, base:"pat", sex:0, ord:sib.ord };
        if (line === "gu"  && sp.sex === 1) return { kind:"uncleSpouse", gen:1, line:line, base:"gu",  sex:1, ord:sib.ord };
        if (line === "jiu" && sp.sex === 0) return { kind:"uncleSpouse", gen:1, line:line, base:"jiu", sex:0, ord:sib.ord };
        if (line === "yi"  && sp.sex === 1) return { kind:"uncleSpouse", gen:1, line:line, base:"yi",  sex:1, ord:sib.ord };
        return null;
      }
      if (KIN_DOWN[a2]){
        /* 表兄弟姐妹 —— ⚠️ 本分支只认 **3 段**（up, sibling, down）→ 更长的链**不许只答前缀** → 算不了。 */
        if (c.length > 3) return null;
        return { kind:"cousin", gen:0, line:line, sex:KIN_ATOMS[a2].sex, ord:null };
      }
      return null;
    }
    return null;
  }

  /* —— ② 同辈血亲（兄弟姐妹）—— */
  if (KIN_SIB[a0]){
    const sib = KIN_ATOMS[a0];
    if (c.length === 1) return { kind:"sibling", gen:0, line:"self", sex:sib.sex, ord:sib.ord };
    const a1 = c[1];
    if (KIN_DOWN[a1]){
      /* 侄 / 外甥：**是不是外甥看兄弟姐妹的性别**（姐妹的子女 = 外甥）
       * ⚠️ `baseOrd`：**中间那代**（哥哥 / 弟弟）的长幼 → 反向称呼要用它定「伯父 / 叔叔」
       *   （哥哥的儿子叫我叔叔、弟弟的儿子叫我伯父）→ 不带这个信息就只能两个都列。
       * ⚠️ 本分支只认 **2 段**（sibling, down）→ 更长的链**不许只答前缀** → 算不了。 */
      if (c.length > 2) return null;
      return { kind:"nephew", gen:-1, line:"self", sex:KIN_ATOMS[a1].sex, ord:null,
               mat:sib.sex === 0, baseOrd:sib.ord };
    }
    if (KIN_SPOUSE[a1]){
      /* 兄弟姐妹的配偶（嫂子 / 姐夫 …）—— ⚠️ 本分支只认 **2 段** → 更长的链算不了。 */
      if (c.length > 2) return null;
      return { kind:"sibSpouse", gen:0, line:"self", sex:KIN_ATOMS[a1].sex, ord:sib.ord, baseSex:sib.sex };
    }
    if (KIN_SIB[a1]){
      /* 兄弟姐妹的兄弟姐妹 → 可能是自己，也可能是兄弟姐妹（长幼未知）
       * ⚠️ 本分支只认 **2 段** → 更长的链算不了。 */
      if (c.length > 2) return null;
      return { kind:"sibAmb", gen:0, line:"self", sex:sib.sex, ord:null };
    }
    return null;
  }

  /* —— ③ 子女 —— */
  if (KIN_DOWN[a0]){
    if (c.length === 1) return { kind:"child", gen:-1, line:"self", sex:KIN_ATOMS[a0].sex, ord:null };
    const a1 = c[1];
    if (KIN_DOWN[a1]){
      /* 孙子 / 孙女 —— ⚠️ 本分支只认 **2 段**（down, down）→ 更长的链算不了。 */
      if (c.length > 2) return null;
      return { kind:"grandchild", gen:-2, line:"self", sex:KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    if (KIN_SPOUSE[a1]){
      /* 儿媳 / 女婿 —— ⚠️ 本分支只认 **2 段**（down, spouse）→ 更长的链算不了。 */
      if (c.length > 2) return null;
      return { kind:"childInlaw", gen:-1, line:"self", sex:KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    return null;
  }

  /* —— ④ 配偶 —— */
  if (KIN_SPOUSE[a0]){
    if (c.length === 1) return { kind:"spouse", gen:0, line:"self", sex:KIN_ATOMS[a0].sex, ord:null };
    const a1 = c[1];
    if (KIN_UP[a1]){
      /* 公公 / 婆婆 / 岳父 / 岳母 —— ⚠️ 本分支只认 **2 段**（spouse, up）→ 更长的链算不了。 */
      if (c.length > 2) return null;
      return { kind:"inlawParent", gen:1, line:"self", sex:KIN_ATOMS[a1].sex, ord:null, base:a0 };
    }
    return null;
  }

  return null;
}

/* ---------- 第三步：角色 → 词条 id ---------- */

/** 旁系长辈：line + 性别 + 长幼 → 词条 id。 */
function kinUncleIds(line, sex, ord){
  if (line === "pat"){
    if (sex === 1){
      if (ord === "e") return ["K.PAT_UNCLE_E"];
      if (ord === "y") return ["K.PAT_UNCLE_Y"];
      return ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"];       // 长幼未知 → 两种都列
    }
    return ["K.PAT_AUNT"];
  }
  if (line === "gu")  return ["K.PAT_AUNT"];
  if (line === "jiu") return ["K.JIU_UNCLE"];
  if (line === "yi")  return ["K.YI_AUNT"];
  return [];
}

/** 旁系长辈的配偶：base + 长幼 → 词条 id。 */
function kinUncleSpouseIds(base, ord){
  if (base === "pat"){
    if (ord === "e") return ["K.PAT_UNCLE_W_E"];
    if (ord === "y") return ["K.PAT_UNCLE_W_Y"];
    return ["K.PAT_UNCLE_W_E","K.PAT_UNCLE_W_Y"];
  }
  if (base === "jiu") return ["K.JIU_UNCLE_W"];
  if (base === "gu")  return ["K.GU_AUNT_H"];
  if (base === "yi")  return ["K.YI_AUNT_H"];
  return [];
}

/**
 * 同辈兄弟姐妹：性别 + 长幼 → 词条 id。
 * ⚠️ **性别未知（sex=-1）→ 男女两档都列**（只列一档 = 漏解；
 *   裁判 `relationship.js` 实测：「兄弟」的反向在性别未知时给「弟弟、妹妹、哥哥、姐姐」四档）。
 */
function kinSiblingIds(sex, ord){
  const male = ord === "e" ? ["K.SIB_M_E"] : ord === "y" ? ["K.SIB_M_Y"] : ["K.SIB_M_E","K.SIB_M_Y"];
  if (sex === 1) return male;
  const female = ord === "e" ? ["K.SIB_F_E"] : ord === "y" ? ["K.SIB_F_Y"] : ["K.SIB_F_E","K.SIB_F_Y"];
  if (sex === 0) return female;
  return male.concat(female);
}

/**
 * 表兄弟姐妹：line + 性别 + 长幼 → 词条 id（堂 / 姑表 / 舅表 / 姨表**必须分清**）。
 * ⚠️ **性别未知（sex=-1）→ 男女两档都列**（裁判实测：「爸爸的兄弟的儿子」在性别未知时
 *   给「堂哥、堂弟、堂姐、堂妹」四档）。
 */
function kinCousinIds(line, sex, ord){
  const pre = line === "pat" ? "K.C_PAT" : line === "gu" ? "K.C_GU" : line === "jiu" ? "K.C_JIU" : line === "yi" ? "K.C_YI" : "";
  if (!pre) return [];
  const one = function(s){
    return ord === "e" ? [pre + "_" + s + "_E"] : ord === "y" ? [pre + "_" + s + "_Y"] : [pre + "_" + s + "_E", pre + "_" + s + "_Y"];
  };
  if (sex === 1) return one("M");
  if (sex === 0) return one("F");
  return one("M").concat(one("F"));
}

/** 兄弟姐妹的配偶：兄弟姐妹的性别 + 长幼 → 词条 id（嫂子 / 弟媳 / 姐夫 / 妹夫）。 */
function kinSibSpouseIds(baseSex, ord){
  if (baseSex === 1){
    if (ord === "e") return ["K.SIB_M_W_E"];
    if (ord === "y") return ["K.SIB_M_W_Y"];
    return ["K.SIB_M_W_E","K.SIB_M_W_Y"];
  }
  if (ord === "e") return ["K.SIB_F_H_E"];
  if (ord === "y") return ["K.SIB_F_H_Y"];
  return ["K.SIB_F_H_E","K.SIB_F_H_Y"];
}

/**
 * 对方的「小叔子 / 大伯子 / 小舅子 / 大舅子」（我方性别决定「叔/姑」还是「舅/姨」）。
 * ⚠️ **性别未知（sex=-1）→ 男女两套都列**（只列一套 = 漏解）。
 * @param {number} sex 我方性别（1 男 / 0 女 / -1 未知）
 */
function kinInlawSibIds(baseSex, ord, sex){
  const fem = (sex === 0);
  const unk = (sex === -1);
  const pick = function(m, f){ return fem ? f : (unk ? m.concat(f) : m); };
  if (baseSex === 1){
    if (ord === "e") return pick(["K.IW_SIB_M_E"], ["K.IW_SIB_M_E_F"]);
    if (ord === "y") return pick(["K.IW_SIB_M_Y"], ["K.IW_SIB_M_Y_F"]);
    return pick(["K.IW_SIB_M_E","K.IW_SIB_M_Y"], ["K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"]);
  }
  if (ord === "e") return pick(["K.IW_SIB_F_E"], ["K.IW_SIB_F_E_F"]);
  if (ord === "y") return pick(["K.IW_SIB_F_Y"], ["K.IW_SIB_F_Y_F"]);
  return pick(["K.IW_SIB_F_E","K.IW_SIB_F_Y"], ["K.IW_SIB_F_E_F","K.IW_SIB_F_Y_F"]);
}

/** 角色 → 词条 id 列表。 */
function kinTermsOf(d){
  if (!d) return null;
  switch (d.kind){
    case "self":   return ["K.SELF"];
    case "parent": return d.sex === 1 ? ["K.FATHER"] : d.sex === 0 ? ["K.MOTHER"] : ["K.FATHER","K.MOTHER"];
    case "ancestor": return ["K.ANC_" + d.ups.join("").toUpperCase()];
    case "uncle":  return kinUncleIds(d.line, d.sex, d.ord);
    case "uncleSpouse": return kinUncleSpouseIds(d.base, d.ord);
    case "cousin": return kinCousinIds(d.line, d.sex, d.ord);
    case "sibling": return kinSiblingIds(d.sex, d.ord);
    case "sibAmb": return kinSiblingIds(d.sex, null).concat(["K.SELF"]);
    case "sibSpouse": return kinSibSpouseIds(d.baseSex, d.ord);
    case "nephew":
      if (d.mat) return d.sex === 1 ? ["K.MAT_NEPHEW"] : d.sex === 0 ? ["K.MAT_NIECE"] : ["K.MAT_NEPHEW","K.MAT_NIECE"];
      return d.sex === 1 ? ["K.NEPHEW"] : d.sex === 0 ? ["K.NIECE"] : ["K.NEPHEW","K.NIECE"];
    case "child":
      return d.sex === 1 ? ["K.SON"] : d.sex === 0 ? ["K.DAUGHTER"] : ["K.SON","K.DAUGHTER"];
    case "grandchild":
      if (d.base === "s") return d.sex === 1 ? ["K.GRANDSON"] : d.sex === 0 ? ["K.GRANDDAUGHTER"] : ["K.GRANDSON","K.GRANDDAUGHTER"];
      return d.sex === 1 ? ["K.MAT_GRANDSON"] : d.sex === 0 ? ["K.MAT_GRANDDAUGHTER"] : ["K.MAT_GRANDSON","K.MAT_GRANDDAUGHTER"];
    case "spouse":
      return d.sex === 1 ? ["K.HUSBAND"] : d.sex === 0 ? ["K.WIFE"] : ["K.HUSBAND","K.WIFE"];
    case "inlawParent":
      if (d.base === "h") return d.sex === 1 ? ["K.FATHER_IN_LAW"] : d.sex === 0 ? ["K.MOTHER_IN_LAW"] : ["K.FATHER_IN_LAW","K.MOTHER_IN_LAW"];
      return d.sex === 1 ? ["K.FATHER_IN_LAW_W"] : d.sex === 0 ? ["K.MOTHER_IN_LAW_W"] : ["K.FATHER_IN_LAW_W","K.MOTHER_IN_LAW_W"];
    case "childInlaw":
      return d.sex === 1 ? ["K.SON_IN_LAW"] : d.sex === 0 ? ["K.DAUGHTER_IN_LAW"] : ["K.SON_IN_LAW","K.DAUGHTER_IN_LAW"];
    case "inlawSib":
      return kinInlawSibIds(d.baseSex, d.ord, d.sex);
    default: return null;
  }
}

/* ---------- 第四步：反向（对方叫我什么）---------- */

/**
 * 反向：角色 → 角色列表（**结构对偶**）。
 * ⚠️ **可能返回 2 个**：长幼未知时（「兄弟」「堂哥」都可能是年长或年幼）
 *   → 反向要把**两种读法的反向都算上**（否则会漏掉「哥哥」那一档）。
 * @param {number} mySex 我方性别（1 男 / 0 女 / -1 未知）
 * @returns {Array|null} null = 这一层**不支持反查**（如实留空，不猜）
 */
function kinReverse(d, mySex){
  if (!d) return null;
  const me = (mySex === 0 || mySex === 1) ? mySex : -1;
  switch (d.kind){
    case "parent":
      // 父母叫我 → 儿子 / 女儿
      return [{ kind:"child", gen:-1, line:"self", sex:me, ord:null }];
    case "ancestor":
      if (d.gen === 1) return [{ kind:"child", gen:-1, line:"self", sex:me, ord:null }];
      if (d.gen === 2) return [{ kind:"grandchild", gen:-2, line:"self", sex:me, ord:null,
                                base: d.line === "mat" ? "d" : "s" }];
      /* 曾祖辈：反向**本轮不支持**（两份独立实现对「外」挂在「曾」前还是后互相矛盾 → 如实留空，不猜） */
      return null;
    case "uncle":
      // 伯叔姑叫我 → 侄子 / 侄女；舅舅姨妈叫我 → 外甥 / 外甥女
      return [{ kind:"nephew", gen:-1, line:"self", sex:me, ord:null,
                mat: (d.line === "jiu" || d.line === "yi") }];
    case "uncleSpouse":
      return [{ kind:"nephew", gen:-1, line:"self", sex:me, ord:null,
                mat: (d.base === "jiu" || d.base === "yi") }];
    case "cousin":
      // 表兄弟姐妹叫我 → 同一条血缘线、年龄反过来、性别换成我方
      if (d.ord === null){
        return [{ kind:"cousin", gen:0, line:d.line, sex:me, ord:"y" },
                { kind:"cousin", gen:0, line:d.line, sex:me, ord:"e" }];
      }
      return [{ kind:"cousin", gen:0, line:d.line, sex:me, ord: d.ord === "y" ? "e" : "y" }];
    case "sibling":
      // 兄弟姐妹叫我 → 同辈反过来、性别换成我方
      if (d.ord === null){
        return [{ kind:"sibling", gen:0, line:"self", sex:me, ord:"y" },
                { kind:"sibling", gen:0, line:"self", sex:me, ord:"e" }];
      }
      return [{ kind:"sibling", gen:0, line:"self", sex:me, ord: d.ord === "y" ? "e" : "y" }];
    case "nephew":
      /* **侄子辈**叫我：
       *   我是男 → 伯父 / 叔叔（**按中间那代的长幼取反**：哥哥的儿子叫我叔叔、弟弟的儿子叫我伯父）；
       *   我是女 → 姑姑（哥哥的儿子管我叫姑姑）；
       *   性别未知 → 两种都列。 */
      if (d.mat){
        /* **外甥辈**叫我：我是男 → 舅舅；我是女 → 姨妈；性别未知 → 两个都列。 */
        if (me === 0) return [{ kind:"uncle", gen:1, line:"yi", sex:0, ord:null }];
        if (me === -1) return [{ kind:"uncle", gen:1, line:"jiu", sex:1, ord:null },
                               { kind:"uncle", gen:1, line:"yi",  sex:0, ord:null }];
        return [{ kind:"uncle", gen:1, line:"jiu", sex:1, ord:null }];
      }
      {
        const patOrd = d.baseOrd ? (d.baseOrd === "y" ? "e" : "y") : null;
        if (me === 0) return [{ kind:"uncle", gen:1, line:"pat", sex:0, ord:null }];
        if (me === -1) return [{ kind:"uncle", gen:1, line:"pat", sex:1, ord:patOrd },
                               { kind:"uncle", gen:1, line:"pat", sex:0, ord:null }];
        return [{ kind:"uncle", gen:1, line:"pat", sex:1, ord:patOrd }];
      }
    case "child":
      // 我是他的孩子 → 他叫我 爸爸 / 妈妈
      return [{ kind:"parent", gen:1, line: me === 0 ? "mat" : "pat", sex:me, ord:null }];
    case "grandchild":
      // 孙辈叫我 → 爷爷 / 外公
      return [{ kind:"ancestor", gen:2, line: d.base === "s" ? "pat" : "mat",
                ups: d.base === "s" ? ["f","f"] : ["m","f"], sex:me, ord:null }];
    case "spouse":
      // 配偶互相 → 老公 ↔ 老婆
      return [{ kind:"spouse", gen:0, line:"self",
                sex: d.sex === 1 ? 0 : d.sex === 0 ? 1 : -1, ord:null }];
    case "inlawParent":
      // 公公 / 婆婆 → 他们叫我 儿媳；岳父 / 岳母 → 他们叫我 女婿（我是男）或 儿媳（我是女）
      if (d.base === "h") return [{ kind:"childInlaw", gen:-1, line:"self", sex:0, ord:null, base:"s" }];
      return [{ kind:"childInlaw", gen:-1, line:"self", sex:me, ord:null, base: me === 0 ? "d" : "s" }];
    case "sibSpouse":
      // 嫂子 / 姐夫 …… → 对方叫我 小叔子 / 大伯子 / 小舅子 / 大舅子
      return [{ kind:"inlawSib", gen:0, line:"self", sex:me, ord:d.ord, baseSex:d.baseSex }];
    case "childInlaw":
      // 儿媳（我儿子的妻子）→ 她叫我 公公 / 婆婆；女婿（我女儿的丈夫）→ 他叫我 岳父 / 岳母
      return [{ kind:"inlawParent", gen:1, line:"self", sex:me, ord:null, base: d.base === "s" ? "h" : "w" }];
    default: return null;   // 自己 / 「兄弟姐妹的兄弟姐妹」→ 反向不支持
  }
}

/* ---------- 对外 API ---------- */

/**
 * 解析关系链 → 称谓（**词条 id**；中文查 `KIN_TERMS`）。
 * @param {string|string[]} chainInput "f,xb" 或 ["f","xb"]
 * @param {{mySex?:number}} [opts] mySex: 1 男 / 0 女 / -1 未知（默认 -1）
 * @returns {{ok:boolean, err?:string, gen?:number, line?:string, kind?:string,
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

  const folded = kinFold(chain);
  if (!folded) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };

  const role = kinClassify(folded);
  if (!role) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };

  const termIds = kinTermsOf(role);
  if (!termIds || !termIds.length) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };

  /* ⚠️ **算得出 id ≠ 算得出称呼** → 以词表为准：
   *   词表只到**曾祖辈**（3 层），而深度上限是 4 → 「爸爸的爸爸的爸爸的爸爸」算得出 id
   *   `K.ANC_FFFF`，但**词表里没有这一条** → 界面会渲染成**一片空白**（比报错更糟：用户以为坏了）。
   *   → **如实报错**，不补词条（两份独立实现在这一层**没有共识**：原子模型直接没有，
   *   平铺表给「外曾外曾外祖母」这类极不统一的方言名 → 补上去就是再赌一次「外」的位置）。 */
  for (let i = 0; i < termIds.length; i++){
    /* ⚠️ **必须判「键不存在」，不能判「值为假」** —— 「自己」（`K.SELF`）的规范链是**空串**
     *   → 用 falsy 判断会把**自己**误判成「词表里没有」→ 空链 /「兄弟姐妹的兄弟姐妹」被误报算不了
     *   （r47 实测踩过：两侧一起错 → 对拍照样绿）。 */
    if (KIN_ROLE_CHAINS[termIds[i]] === undefined) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };
  }

  /* 反向：把反向角色也过一遍词条表 → 词条 id（**去重、保持顺序**）。 */
  const rroles = kinReverse(role, mySex);
  const reverseIds = [];
  if (rroles){
    for (let i = 0; i < rroles.length; i++){
      const ids = kinTermsOf(rroles[i]) || [];
      for (let k = 0; k < ids.length; k++){
        /* ⚠️ 同上：反向的词条也必须在词表里 → 不在就**跳过**（宁可少一档，也不给空白）。 */
        if (KIN_ROLE_CHAINS[ids[k]] === undefined) continue;
        if (reverseIds.indexOf(ids[k]) < 0) reverseIds.push(ids[k]);
      }
    }
  }

  /* 关系链：取第一个词条 id 的规范链（归并后的链 → 用户看得懂为什么是「奶奶」）。 */
  const roleChain = KIN_ROLE_CHAINS[termIds[0]];

  return {
    ok: true,
    gen: role.gen,
    line: role.line,
    kind: role.kind,
    sex: role.sex,
    ord: role.ord,
    termIds: termIds,
    reverseIds: reverseIds,
    reverseOk: !!rroles,
    chain: roleChain,
    mySex: mySex
  };
}

/**
 * 词条 id → 规范关系链（取不到给空串）。
 * @param {string} termId 如 "K.PAT_UNCLE_E"
 */
function kinshipChainOfTerm(termId){
  const v = KIN_ROLE_CHAINS[termId];
  return typeof v === "string" ? v : "";
}

/**
 * 规范链 → 中文（「爸爸的哥哥」）。
 * ⚠️ 页面**不许自己拼**关系链 → 一律走这里。
 * @param {string} chainStr 如 "f,ob"
 */
function kinshipChainText(chainStr){
  const s = String(chainStr == null ? "" : chainStr).trim();
  if (!s) return "";
  return s.split(",").map(function(k){ return KIN_ATOM_LABELS[k] || k; }).join(KIN_CHAIN_JOIN);
}

/* ==========================================================================
 * 12. 农历 / 干支生肖 / 节气 / 星座（二期第七批 · r48）
 * ============================================================================
 * 目标：给一个公历日期 → 农历日期（**含闰月标注**）、干支三柱、生肖、十二星座，
 *      以及「今天是不是节气 / 上一个节气 / 下一个节气」。
 *
 * ⚠️ **与实现侧的关系**：`miniprogram/utils/lunar.js` 是**另一份实现**
 *    （不跨目录 require）→ 两边各算各的，由 `tools/kit-cross-check.js`
 *    在 **1901-01-01 ~ 2100-12-31（73049 天）× 13 个字段** 上逐日对拍盯着漂移。
 *    期望值在 `tools/kit-assert.js` 里**写死**（手算 + 第三方口径，不抄任何一边的输出）。
 *
 * ⚠️ **口径（照抄实现侧已冻结的契约，不自行改设计）**：
 *    ① **农历年 / 干支年 / 生肖以正月初一为界**（不是立春）→ 与国标 GB/T 33661-2017
 *       （ICU `en-u-ca-chinese` 的中国历）一致。
 *       ⚠️ 每年立春~正月初一之间，**年柱与月柱的年界不同**（年柱按正月、月柱按节气）→ 界面写明。
 *    ② **干支月 = 节气月柱（八字口径）**：农历本身**没有**干支月，干支月只有节气月这一种
 *       有定义的算法（八字 / 通书 / `lunar-javascript` 的 `getMonthInGanZhi()` 都用它）→
 *       月支由**节气**定（立春→寅、惊蛰→卯、清明→辰、立夏→巳、芒种→午、小暑→未、
 *       立秋→申、白露→酉、寒露→戌、立冬→亥、大雪→子、小寒→丑），
 *       月天干由**五虎遁**定（起于**立春年**干支的寅月天干）。
 *    ③ **日干支**：以 **1900-01-01 = 甲戌（序号 10）** 为基准。
 *    ④ **星座**：主流口径的分界日（1/20 水瓶 … 12/22 摩羯）→ **必须按「月/日」比**，
 *       不能按年内第几天（闰年 2/29 之后 doy 整体 +1 → 整体错位一天）。
 *    ⑤ **节气索引顺序 = 公历年内时间序**（0 小寒 · 1 大寒 · 2 立春 … 23 冬至），
 *       **不是**「立春起」的顺序（差一位就整表错位）。
 *
 * ⚠️ **只查表，不自己算天文**：表覆盖 1900-01-31 ~ 2100-12-31，
 *    超出范围**如实报错**（`E_LUNAR_RANGE`），不外推、不猜。
 *
 * ⚠️ **原型侧 L1 允许中文**（与实现侧不同：实现侧 L1 必须零中文，中文在 `i18n/`）→
 *    干支 60 / 生肖 12 / 节气 24 / 月名 12 / 日名 30 / 星座 12 这些中文表**直接放在本节**
 *    （原型是给人看的评审物）。
 *    ⚠️ **页面层仍然不许自己算农历**：一律调 `lunarFromDate` / `lunarView`。
 * ========================================================================== */

/* ---------- ① 表（Base64 → 字节数组） ---------- */

/** 表的首尾年（覆盖 1900-01-31 ~ 2100-12-31）。 */
const LUNAR_Y0 = 1900;
const LUNAR_Y1 = 2100;

/** ① 月首表：每个农历年 **13 个槽位**的月首公历日期（年偏移 1B + 月 1B + 日 1B）。
 *    有闰月就 13 个月首（正月..十二月，闰月插在对应月之后）；没有则 12 个 + 下一年正月初一占位。 */
const LUNAR_MONTHS_B64 = "AAEfAAMBAAMfAAQdAAUcAAYbAAcaAAgZAAkYAAoXAAsWAAwWAQEUAQITAQMUAQQTAQUSAQYQAQcQAQgOAQkNAQoMAQsLAQwLAgEKAgIIAgIIAgMKAgQIAgUI\
AgYGAgcFAggEAgkCAgoCAgofAgseAgweAwEdAwEdAwIbAwMdAwQbAwUbAwYZAwcYAwgXAwkVAwoUAwsTAwwTBAERBAIQBAMRBAQQBAUPBAYOBAcNBAgLBAkK\
BAoJBAsHBAwHBQEGBQIEBQIEBQMGBQQFBQUEBQYDBQcDBQgBBQgeBQkdBQocBQsbBQwaBgEZBgEZBgIXBgMZBgQYBgUXBgYWBgcVBggUBgkSBgoSBgsQBgwQ\
BwEOBwINBwMOBwQNBwUMBwYLBwcKBwgJBwkIBwoHBwsGBwwFCAEECAICCAICCAMDCAQBCAQeCAUeCAYdCAccCAgbCAkZCAoZCAsYCAwXCQEWCQEWCQIUCQMW\
CQQUCQUTCQYSCQcRCQgQCQkOCQoOCQsNCQwNCgELCgIKCgMLCgQKCgUJCgYHCgcHCggFCgkECgoDCgsCCgwCCwEBCwEeCwEeCwMBCwMeCwQdCwUcCwYaCwca\
CwgYCwkWCwoWCwsVCwwUDAETDAISDAMTDAQRDAURDAYPDAcODAgNDAkLDAoKDAsJDAwJDQEHDQIGDQIGDQMIDQQHDQUGDQYFDQcEDQgCDQkBDQkeDQodDQsc\
DQwbDgEaDgEaDgIZDgMbDgQZDgUZDgYXDgcXDggVDgkUDgoTDgsRDgwRDwEPDwIODwMQDwQODwUODwYNDwcMDwgLDwkJDwoJDwsHDwwHEAEFEAIDEAIDEAME\
EAQDEAUCEAYBEAYeEAceEAgdEAkbEAobEAsZEAwZEQEXEQEXEQIWEQMXEQQVEQUVEQYTEQcTEQgSEQkQEQoQEQsPEQwOEgENEgILEgMNEgQLEgUKEgYJEgcI\
EggHEgkFEgoFEgsEEgwDEwECEwIBEwIBEwMCEwQBEwQeEwUdEwYcEwcbEwgZEwkYEwoYEwsWEwwWFAEVFAIUFAMUFAQTFAUSFAYQFAcQFAgOFAkMFAoMFAsK\
FAwKFQEJFQIIFQIIFQMKFQQIFQUIFQYGFQcFFQgEFQkCFQoBFQofFQsdFQwdFgEcFgEcFgIbFgMcFgQbFgUbFgYZFgcYFggXFgkVFgoUFgsTFgwSFwERFwIQ\
FwMRFwQQFwUQFwYOFwcOFwgMFwkLFwoKFwsIFwwIGAEGGAIFGAIFGAMFGAQEGAUEGAYCGAcCGAgBGAgeGAkdGAocGAsbGAwaGQEYGQEYGQIXGQMYGQQXGQUW\
GQYVGQcVGQgTGQkSGQoSGQsQGQwQGgEOGgINGgMOGgQMGgUMGgYKGgcKGggIGgkHGgoHGgsFGgwFGwEEGwICGwICGwMEGwQCGwUBGwUfGwYdGwcdGwgbGwka\
GwoZGwsYGwwYHAEXHAEXHAIVHAMWHAQUHAUTHAYSHAcRHAgPHAkOHAoNHAsMHAwMHQELHQIKHQMLHQQKHQUJHQYHHQcHHQgFHQkDHQoDHQsBHQwBHQwfHgEe\
HgEeHgIcHgMeHgQdHgUcHgYaHgcaHggYHgkWHgoWHgsUHgwUHwETHwIRHwMTHwQSHwURHwYQHwcPHwgOHwkMHwoLHwsKHwwJIAEIIAIGIAIGIAMHIAQGIAUG\
IAYEIAcEIAgCIAkBIAkeIAodIAscIAwbIQEaIQEaIQIYIQMaIQQZIQUYIQYXIQcXIQgVIQkUIQoTIQsSIQwRIgEPIgIOIgMPIgQOIgUNIgYMIgcMIggKIgkJ\
IgoIIgsHIgwHIwEFIwIEIwIEIwMFIwQDIwUDIwYBIwcBIwceIwgdIwkcIwobIwsaIwwaJAEYJAEYJAIXJAMXJAQVJAUVJAYTJAcSJAgRJAkQJAoPJAsOJAwO\
JQENJQILJQMNJQQLJQUKJQYJJQcIJQgGJQkFJQoEJQsDJQwDJgECJgEfJgEfJgMCJgQBJgQeJgUdJgYcJgcbJggZJgkYJgoXJgsWJgwWJwEUJwITJwMVJwQU\
JwUTJwYRJwcRJwgPJwkNJwoNJwsLJwwLKAEJKAIIKAIIKAMJKAQIKAUHKAYGKAcFKAgEKAkCKAoBKAofKAsdKAwdKQEbKQEbKQIaKQMcKQQaKQUaKQYZKQcY\
KQgXKQkVKQoUKQsTKQwSKgERKgIPKgMRKgQPKgUPKgYOKgcNKggMKgkKKgoKKgsIKgwIKwEGKwIFKwIFKwMGKwQFKwUEKwYDKwcCKwgBKwgfKwkdKwodKwsb\
KwwbLAEZLAEZLAIYLAMYLAQXLAUWLAYVLAcULAgTLAkRLAoRLAsQLAwPLQEOLQINLQMOLQQMLQUMLQYKLQcJLQgILQkGLQoGLQsFLQwFLgEDLgICLgICLgME\
LgQCLgUBLgUfLgYdLgccLggbLgkZLgoZLgsYLgwXLwEWLwEWLwIVLwMXLwQVLwUULwYTLwcSLwgQLwkPLwoOLwsNLwwMMAELMAIKMAMLMAQJMAUJMAYHMAcH\
MAgFMAkDMAoDMAsBMAwBMAweMQEdMQEdMQIcMQMdMQQcMQUcMQYaMQcaMQgYMQkWMQoWMQsUMQwUMgESMgIRMgMSMgQRMgURMgYPMgcPMggOMgkMMgoLMgsK\
MgwJMwEIMwIGMwIGMwMIMwQGMwUGMwYFMwcEMwgDMwkBMwoBMwoeMwsdMwwcNAEbNAEbNAIZNAMaNAQYNAUYNAYWNAcWNAgUNAkTNAoTNAsRNAwRNQEPNQIO\
NQMPNQQONQUNNQYLNQcLNQgKNQkINQoINQsHNQwGNgEFNgIDNgIDNgMFNgQDNgUDNgYBNgYeNgceNggcNgkbNgobNgsZNgwZNwEYNwEYNwIWNwMYNwQWNwUW\
NwYUNwcTNwgSNwkQNwoQNwsONwwOOAENOAIMOAMMOAQLOAUKOAYJOAcIOAgGOAkFOAoEOAsDOAwCOQEBOQEfOQEfOQMCOQMfOQQeOQUdOQYcOQcbOQgZOQkY\
OQoXOQsWOQwVOgEUOgISOgMUOgQTOgUTOgYROgcROggPOgkNOgoNOgsLOgwLOwEJOwIIOwIIOwMJOwQIOwUIOwYGOwcGOwgEOwkDOwoCOwsBOwseOwwePAEc\
PAEcPAIbPAMbPAQaPAUZPAYYPAcYPAgWPAkVPAoUPAsTPAwSPQERPQIPPQMRPQQPPQUPPQYNPQcNPQgLPQkKPQoKPQsIPQwIPgEGPgIFPgIFPgMGPgQFPgUE\
PgYCPgcCPgcfPggePgkdPgocPgsbPgwbPwEZPwEZPwIYPwMZPwQYPwUXPwYVPwcVPwgTPwkSPwoRPwsQPwwQQAEPQAINQAMOQAQMQAUMQAYKQAcJQAgIQAkG\
QAoGQAsEQAwEQQEDQQICQQICQQMDQQQCQQUBQQUfQQYdQQccQQgbQQkZQQoYQQsXQQwXQgEVQgEVQgIUQgMWQgQVQgUUQgYTQgcSQggQQgkPQgoOQgsMQgwM\
QwELQwIJQwMLQwQKQwUJQwYIQwcIQwgGQwkEQwoEQwsCQwwCQwwfRAEeRAEeRAIcRAMdRAQbRAUbRAYaRAcZRAgYRAkWRAoWRAsURAwURQESRQIRRQMSRQQR\
RQUQRQYPRQcORQgNRQkMRQoLRQsKRQwJRgEIRgIGRgIGRgMIRgQGRgUFRgYERgcDRggCRgkBRgkeRgoeRgsdRgwcRwEbRwEbRwIZRwMbRwQZRwUYRwYXRwcW\
RwgVRwkTRwoTRwsSRwwSSAEQSAIPSAMPSAQOSAUNSAYLSAcLSAgJSAkISAoHSAsGSAwGSQEESQIDSQIDSQMFSQQDSQUDSQYBSQYeSQceSQgcSQkaSQoaSQsZ\
SQwYSgEXSgEXSgIWSgMYSgQWSgUWSgYUSgcTSggSSgkQSgoPSgsOSgwOSwEMSwILSwMNSwQMSwULSwYKSwcJSwgHSwkGSwoFSwsDSwwDTAEBTAEfTAEfTAMB\
TAMfTAQdTAUdTAYbTAcbTAgZTAkYTAoXTAsVTAwVTQETTQISTQMUTQQSTQUSTQYRTQcQTQgPTQkNTQoNTQsLTQwLTgEJTgIHTgIHTgMJTgQHTgUHTgYGTgcF\
TggETgkDTgoCTgsBTgseTgweTwEcTwEcTwIbTwMcTwQaTwUaTwYYTwcYTwgXTwkVTwoVTwsUTwwTUAESUAIQUAMRUAQPUAUOUAYNUAcMUAgLUAkJUAoJUAsI\
UAwHUQEGUQIFUQIFUQMGUQQFUQUEUQYCUQcCUQcfUQgdUQkcUQocUQsaUQwaUgEZUgEZUgIYUgMZUgQYUgUXUgYVUgcVUggTUgkRUgoRUgsPUgwPUwEOUwIN\
UwMPUwQNUwUNUwYLUwcKUwgJUwkHUwoGUwsFUwwEVAEDVAICVAICVAMDVAQBVAUBVAUfVAYdVAccVAgbVAkZVAoYVAsXVAwWVQEVVQIUVQMVVQQUVQUUVQYS\
VQcSVQgQVQkPVQoOVQsMVQwMVgEKVgIJVgIJVgMKVgQJVgUJVgYHVgcHVggGVgkEVgoEVgsCVgwCVgwfVwEdVwEdVwIcVwMdVwQcVwUbVwYaVwcaVwgYVwkX\
VwoXVwsVVwwVWAETWAIRWAMSWAQQWAUQWAYOWAcOWAgMWAkLWAoLWAsJWAwJWQEIWQIGWQIGWQMIWQQGWQUFWQYEWQcDWQgCWQgfWQkeWQodWQscWQwcWgEb\
WgEbWgIZWgMbWgQZWgUYWgYXWgcWWggUWgkTWgoSWgsRWgwRWwEQWwIPWwMQWwQPWwUOWwYMWwcMWwgKWwkIWwoIWwsGWwwGXAEFXAIEXAIEXAMEXAQDXAUD\
XAYBXAYeXAceXAgcXAkaXAoaXAsYXAwYXQEXXQEXXQIVXQMXXQQWXQUVXQYUXQcTXQgSXQkQXQoPXQsOXQwNXgEMXgIKXgMMXgQLXgULXgYJXgcJXggHXgkG\
XgoFXgsDXgwDXwEBXwEfXwEfXwMBXwMfXwQeXwUdXwYcXwcbXwgaXwkZXwoYXwsWXwwWYAEUYAITYAMTYAQSYAURYAYQYAcQYAgOYAkNYAoMYAsLYAwLYQEJ\
YQIHYQIHYQMJYQQHYQUHYQYFYQcFYQgDYQkCYQoCYQofYQseYQweYgEcYgEcYgIbYgMcYgQaYgUaYgYYYgcXYggWYgkVYgoUYgsTYgwTYwERYwIQYwMSYwQQ\
YwUPYwYOYwcNYwgLYwkKYwoJYwsIYwwIZAEHZAIFZAIFZAMGZAQFZAUEZAYCZAcCZAcfZAgdZAkcZAobZAsaZAwaZQEYZQEYZQIXZQMZZQQXZQUXZQYVZQcV\
ZQgTZQkRZQoRZQsPZQwPZgENZgIMZgMOZgQNZgUMZgYLZgcKZggJZgkHZgoGZgsFZgwEZwEDZwIBZwIBZwMDZwQCZwUBZwUfZwYeZwcdZwgcZwkaZwoZZwsY\
ZwwXaAEWaAEWaAIUaAMVaAQTaAUTaAYSaAcRaAgQaAkOaAoOaAsMaAwMaQEKaQIJaQMKaQQJaQUIaQYHaQcGaQgFaQkEaQoDaQsCaQwBaQwfagEdagEdagIc\
agMdagQcagUbagYaagcZaggYagkWagoWagsVagwUawETawISawMTawQRawURawYPawcOawgNawkLawoLawsKawwKbAEIbAIHbAIHbAMIbAQGbAUFbAYEbAcD\
bAgBbAgfbAkdbAodbAscbAwbbQEabQEabQIZbQMbbQQZbQUYbQYXbQcWbQgUbQkTbQoSbQsRbQwQbgEPbgIObgMQbgQObgUObgYMbgcMbggKbgkIbgoIbgsG\
bgwGbwEEbwIDbwIDbwMFbwQDbwUDbwYCbwcBbwcfbwgdbwkbbwobbwsZbwwZcAEXcAEXcAIWcAMWcAQVcAUVcAYTcAcTcAgRcAkQcAoPcAsOcAwNcQEMcQIK\
cQMMcQQKcQUKcQYIcQcIcQgHcQkFcQoFcQsDcQwDcgEBcgEfcgEfcgMBcgMfcgQdcgUdcgYbcgcbcggZcgkYcgoYcgsWcgwWcwEUcwITcwMUcwQTcwUScwYQ\
cwcQcwgOcwkNcwoNcwsMcwwLdAEKdAIIdAIIdAMJdAQHdAUHdAYFdAcEdAgDdAkBdAoBdAofdAsddAwddQEcdQEcdQIadQMcdQQadQUadQYYdQcXdQgWdQkU\
dQoUdQsSdQwSdgERdgIQdgMRdgQQdgUPdgYOdgcNdggLdgkKdgoJdgsIdgwHdwEGdwIFdwIFdwMHdwQFdwUFdwYDdwcDdwgBdwgedwkddwocdwsadwwaeAEZ\
eAEZeAIXeAMYeAQXeAUXeAYVeAcVeAgTeAkReAoReAsPeAwPeQENeQIMeQMNeQQMeQUMeQYKeQcKeQgIeQkHeQoGeQsFeQwEegEDegIBegIBegMDegQBegUB\
egUeegYdegcdeggbegkaegoZegsYegwXewEWewEWewIUewMWewQUewUTewYSewcSewgQewkPewoPewsNewwNfAELfAIKfAMKfAQJfAUIfAYGfAcGfAgEfAkD\
fAoDfAsBfAwBfAwffQEdfQEdfQIcfQMdfQQcfQUbfQYZfQcZfQgXfQkWfQoVfQsUfQwUfgETfgIRfgMTfgQRfgURfgYPfgcOfggNfgkLfgoKfgsJfgwJfwEI\
fwIGfwIGfwMIfwQHfwUGfwYFfwcEfwgCfwkBfwkefwodfwscfwwcgAEagAEagAIZgAMagAQZgAUYgAYXgAcWgAgUgAkTgAoSgAsQgAwQgQEPgQINgQMPgQQO\
gQUNgQYMgQcLgQgKgQkIgQoIgQsGgQwFggEEggIDggIDggMEggQDggUCggYBggcBggcegggdggkbggobggsZggwZgwEXgwEXgwIVgwMXgwQWgwUVgwYUgwcT\
gwgSgwkRgwoQgwsPgwwOhAENhAILhAMMhAQKhAUJhAYIhAcHhAgGhAkFhAoEhAsDhAwDhQEBhQEfhQEfhQMBhQMfhQQdhQUchQYbhQcahQgZhQkXhQoXhQsW\
hQwWhgEUhgIThgMUhgQThgUShgYQhgcQhggOhgkNhgoMhgsLhgwLhwEJhwIIhwIIhwMKhwQIhwUIhwYGhwcFhwgEhwkChwoBhwofhwsehwwdiAEciAEciAIb\
iAMciAQaiAUaiAYYiAcXiAgWiAkUiAoTiAsSiAwRiQEQiQIPiQMRiQQQiQUPiQYOiQcNiQgLiQkKiQoJiQsHiQwHigEFigIEigIEigMGigQFigUEigYDigcC\
iggBiggeigkdigocigsaigwaiwEYiwEYiwIXiwMZiwQXiwUXiwYWiwcViwgUiwkSiwoSiwsQiwwQjAEOjAIMjAMNjAQLjAULjAYKjAcJjAgIjAkGjAoGjAsF\
jAwEjQEDjQIBjQIBjQMCjQQBjQQejQUejQYcjQccjQgbjQkZjQoZjQsYjQwXjgEWjgEWjgIUjgMWjgQUjgUTjgYSjgcRjggQjgkOjgoOjgsNjgwMjwELjwIK\
jwMLjwQKjwUJjwYHjwcHjwgFjwkDjwoDjwsCjwwBjwwfkAEekAEekAIdkAMdkAQckAUbkAYZkAcZkAgXkAkVkAoVkAsTkAwTkQESkQIRkQMTkQQRkQURkQYP\
kQcOkQgNkQkLkQoKkQsJkQwIkgEHkgIGkgIGkgMIkgQGkgUGkgYEkgcEkggCkgkBkgkekgodkgsckgwbkwEakwEakwIZkwMakwQZkwUZkwYXkwcXkwgVkwkU\
kwoTkwsRkwwRlAEPlAIOlAMOlAQNlAUNlAYLlAcLlAgKlAkIlAoIlAsGlAwFlQEElQIClQIClQMElQQClQUClQUflQYelQcelQgclQkblQoblQsZlQwZlgEX\
lgEXlgIVlgMXlgQVlgUVlgYTlgcTlggRlgkQlgoQlgsOlgwOlwENlwILlwMNlwQLlwUKlwYJlwcIlwgGlwkFlwoFlwsDlwwDmAECmAIBmAIBmAMBmAMfmAQd\
mAUcmAYbmAcamAgYmAkXmAoWmAsVmAwVmQEUmQITmQMUmQQTmQUSmQYQmQcQmQgOmQkMmQoMmQsKmQwKmgEJmgIImgIImgMJmgQImgUImgYGmgcFmggEmgkC\
mgoBmgofmgsdmgwdmwEcmwEcmwIamwMcmwQbmwUamwYZmwcYmwgXmwkVmwoUmwsTmwwSnAERnAIPnAMQnAQPnAUPnAYNnAcNnAgLnAkKnAoJnAsHnAwHnQEF\
nQIEnQIEnQMFnQQEnQUEnQYCnQcCnQcfnQgenQkdnQocnQsanQwangEYngEYngIXngMYngQXngUWngYVngcUnggTngkSngoRngsQngwQnwEOnwIMnwMOnwQM\
nwUMnwYKnwcKnwgInwkHnwoGnwsFnwwFoAEEoAICoAICoAMDoAQBoAQeoAUeoAYcoAcboAgaoAkYoAoYoAsXoAwXoQEVoQEVoQIUoQMWoQQUoQUToQYSoQcR\
oQgPoQkOoQoNoQsMoQwMogELogIJogMLogQKogUJogYHogcHoggFogkDogoDogsBogwBogwfowEdowEdowIcowMeowQcowUcowYaowcaowgYowkWowoWowsU\
owwUpAESpAIRpAMSpAQRpAUQpAYPpAcOpAgNpAkLpAoKpAsJpAwIpQEHpQIFpQIFpQMHpQQGpQUFpQYEpQcEpQgCpQkBpQkepQodpQscpQwbpgEapgEapgIY\
pgMapgQYpgUYpgYXpgcWpggVpgkTpgoTpgsRpgwRpwEPpwIOpwMPpwQOpwUNpwYMpwcLpwgKpwkJpwoIpwsHpwwGqAEFqAIDqAIDqAMEqAQCqAUCqAUfqAYd\
qAcdqAgcqAkaqAoaqAsZqAwYqQEXqQEXqQIVqQMXqQQVqQUVqQYTqQcSqQgRqQkPqQoPqQsOqQwOqgEMqgILqgMMqgQLqgUKqgYJqgcIqggGqgkFqgoEqgsD\
qgwDqwEBqwEfqwEfqwMCqwMfqwQeqwUdqwYcqwcbqwgZqwkYqwoXqwsWqwwVrAEUrAITrAMUrAQSrAUSrAYQrAcQrAgOrAkMrAoMrAsKrAwKrQEIrQIHrQIH\
rQMJrQQHrQUHrQYGrQcFrQgErQkCrQoBrQofrQsdrQwdrgEbrgEbrgIargMbrgQargUargYYrgcYrggWrgkVrgoUrgsTrgwSrwERrwIPrwMRrwQPrwUPrwYN\
rwcNrwgMrwkKrwoKrwsIrwwIsAEGsAIFsAIFsAMFsAQEsAUDsAYCsAcBsAcfsAgdsAkcsAocsAsasAwasQEYsQEYsQIXsQMYsQQXsQUWsQYUsQcUsQgSsQkR\
sQoRsQsQsQwPsgEOsgIMsgMOsgQMsgUMsgYKsgcJsggIsgkGsgoGsgsFsgwEswEDswICswICswMDswQCswUBswUfswYdswccswgbswkZswoZswsXswwXtAEW\
tAEWtAIVtAMVtAQUtAUTtAYStAcRtAgPtAkOtAoNtAsLtAwLtQEKtQIJtQMKtQQJtQUJtQYHtQcHtQgFtQkDtQoDtQsBtQsetQwetgEdtgEdtgIbtgMdtgQc\
tgUctgYatgcZtggYtgkWtgoWtgsUtgwTtwEStwIRtwMStwQRtwURtwYPtwcPtwgNtwkMtwoLtwsKtwwJuAEIuAIGuAIGuAMHuAQFuAUFuAYDuAcDuAgCuAgf\
uAkeuAoduAscuAwbuQEauQEauQIYuQMauQQYuQUXuQYWuQcWuQgUuQkTuQoTuQsRuQwRugEPugIOugMPugQOugUNugYLugcLuggJugkIugoIugsGugwGuwEF\
uwIDuwIDuwMFuwQDuwUDuwYBuwYeuwceuwgcuwkbuwoauwsZuwwZvAEYvAEYvAIWvAMXvAQVvAUVvAYTvAcSvAgRvAkPvAoOvAsNvAwNvQEMvQIKvQMMvQQL\
vQUKvQYJvQcIvQgGvQkEvQoEvQsCvQwCvgEBvgEevgEevgMBvgMfvgQevgUdvgYcvgcbvggZvgkYvgoXvgsVvgwVvwEUvwISvwMUvwQTvwUSvwYRvwcQvwgP\
vwkNvwoNvwsLvwwKwAEJwAIHwAIHwAMIwAQHwAUGwAYFwAcFwAgDwAkCwAoBwAofwAsdwAwdwQEbwQEbwQIZwQMbwQQawQUZwQYYwQcXwQgWwQkVwQoUwQsT\
wQwSwgERwgIPwgMQwgQPwgUOwgYNwgcMwggLwgkKwgoJwgsIwgwIwwEGwwIFwwIFwwMGwwQFwwUEwwYCwwcCwwcfwwgewwkcwwocwwsbwwwbxAEZxAEZxAIY\
xAMYxAQXxAUWxAYUxAcUxAgSxAkQxAoQxAsPxAwPxQENxQIMxQMOxQQMxQUMxQYKxQcJxQgHxQkGxQoFxQsExQwExgECxgIBxgIBxgMDxgQCxgUBxgUfxgYd\
xgccxggaxgkZxgoYxgsXxgwWxwEVxwEVxwIUxwMWxwQUxwUUxwYTxwcSxwgQxwkPxwoOxwsMxwwMyAEKyAIJyAMLyAQKyAUJyAYIyAcHyAgGyAkEyAoEyAsC\
yAwByAwfyQEd";
/** ② 闰月表：每个农历年的**闰月月份**（0 = 无闰月）1B。 */
const LUNAR_LEAP_B64 = "CAAABQAABAAAAgAGAAAFAAACAAcAAAUAAAQAAAIABgAABQAAAwAHAAAGAAAEAAACAAcAAAUAAAMACAAABgAABAAAAwAHAAAFAAAEAAgAAAYAAAQACgAABgAA\
BQAAAwAIAAAFAAAEAAACAAcAAAUAAAQACQAABgAABAAAAgAGAAAFAAADAAsAAAYAAAUAAAIABwAABQAAAwAIAAAGAAAEAAADAAcAAAUAAAQACAAABgAABAAA\
AwAHAAAFAAAEAAgAAAYAAAQAAAIA";
/** ③ 节气表：每个**公历年**的 24 个节气的「年内第几天」。
 *    每年开头 1B 是条数，其后每个节气 **2B** —— ⚠️ 年内第几天最大 366，
 *    只存 1B 会被截断成 366 % 256 = 110 → **静默错值**。 */
const LUNAR_TERMS_B64 = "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";

/** 纯 JS 解 Base64（不依赖 Buffer → 浏览器与 Node 都能跑）。 */
function lunarB64ToBytes(s){
  const CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const out = [];
  let buf = 0, bits = 0;
  for (let i = 0; i < s.length; i++){
    const c = s.charAt(i);
    if (c === "=") break;
    const v = CHARS.indexOf(c);
    if (v < 0) continue;              // 续行反斜杠 / 换行 / 缩进等非表字符直接跳过
    buf = (buf << 6) | v;
    bits += 6;
    if (bits >= 8){
      bits -= 8;
      out.push((buf >> bits) & 0xFF);
      buf &= (1 << bits) - 1;          // ⚠️ 必须把已消费的位清掉，否则后续字节全错
    }
  }
  return out;
}

const LUNAR_MONTH_BYTES = lunarB64ToBytes(LUNAR_MONTHS_B64);   // (Y1-Y0+1) * 13 * 3
const LUNAR_LEAP_BYTES  = lunarB64ToBytes(LUNAR_LEAP_B64);      // (Y1-Y0+1)
const LUNAR_TERM_BYTES  = lunarB64ToBytes(LUNAR_TERMS_B64);    // 逐年 [条数, 节气日 × 24（2B/个）]

/* ---------- ② 错误码（**只有这两个**） ---------- */

const LUNAR_ERR = {
  E_LUNAR_DATE:  "E_LUNAR_DATE",     // 不是合法公历日期（2026-02-30 之类）
  E_LUNAR_RANGE: "E_LUNAR_RANGE"     // 超出表的覆盖范围
};

/** 错误码 → 中文原因（页面**只显示中文**，不显示机器码）。 */
const LUNAR_ERR_TEXT = {
  E_LUNAR_DATE:  "这一天不存在，换个日期看看",
  E_LUNAR_RANGE: "只支持 1900 年到 2100 年之间的日期"
};
/** 兜底文案（理论上到不了 → 也要有话说，不能留空白）。 */
const LUNAR_ERR_TEXT_UNKNOWN = "算不出来，换个日期试试";

/* ---------- ③ 日期工具（纯算术 → 不受时区影响） ---------- */

const LUNAR_MDAYS = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
/** 闰年判定（⚠️ **1900 与 2100 不是闰年** → 百年能被 4 整除还不够，得能被 400 整除）。 */
function lunarIsLeapYear(y){ return (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0; }
function lunarDaysInMonth(y, m){ return (m === 2 && lunarIsLeapYear(y)) ? 29 : LUNAR_MDAYS[m - 1]; }
/** 距 1900-01-01 的天数（1900-01-01 = 0）。 */
function lunarDaysFromEpoch(y, m, d){
  let days = 0, yy;
  if (y >= 1900){
    for (yy = 1900; yy < y; yy++) days += lunarIsLeapYear(yy) ? 366 : 365;
  } else {
    for (yy = y; yy < 1900; yy++) days -= lunarIsLeapYear(yy) ? 366 : 365;
  }
  for (let mm = 1; mm < m; mm++) days += lunarDaysInMonth(y, mm);
  return days + d - 1;
}
/** 1970-01-01 = 0 的天数（用于与 Date 互转）。 */
function lunarDaysFromUnix(y, m, d){ return lunarDaysFromEpoch(y, m, d) - lunarDaysFromEpoch(1970, 1, 1); }
/** 年内第几天（1..366）。 */
function lunarDayOfYear(y, m, d){
  let doy = d;
  for (let mm = 1; mm < m; mm++) doy += lunarDaysInMonth(y, mm);
  return doy;
}
/** 校验公历日期是否真实存在。 */
function lunarIsValidYmd(y, m, d){
  if (!Number.isInteger(y) || !Number.isInteger(m) || !Number.isInteger(d)) return false;
  if (m < 1 || m > 12 || d < 1) return false;
  return d <= lunarDaysInMonth(y, m);
}

/* ---------- ④ 表读取 ---------- */

/** 节气表逐年偏移（懒建一次）。 */
let LUNAR_TERM_OFFSET = null;
function lunarTermOffsets(){
  if (LUNAR_TERM_OFFSET) return LUNAR_TERM_OFFSET;
  const offs = [];
  let p = 0;
  for (let gy = LUNAR_Y0; gy <= LUNAR_Y1; gy++){
    offs.push(p);
    p += 1 + (LUNAR_TERM_BYTES[p] || 0) * 2;   // ⚠️ 每个节气 2 字节
  }
  LUNAR_TERM_OFFSET = offs;
  return offs;
}

/**
 * 某农历年的 13 个槽位 → [{gy,gm,gd,start}]（月首公历日期 + 距 1900-01-01 的天数）。
 * ⚠️ 无效槽位（占位）start = -1 → 参与比较会错 → 用的时候必须先判 `start >= 0`。
 */
function lunarYearSlots(ly){
  const base = (ly - LUNAR_Y0) * 13 * 3;
  const slots = [];
  for (let i = 0; i < 13; i++){
    const o = base + i * 3;
    const gy = LUNAR_MONTH_BYTES[o] + LUNAR_Y0;
    const gm = LUNAR_MONTH_BYTES[o + 1];
    const gd = LUNAR_MONTH_BYTES[o + 2];
    const valid = (gm >= 1 && gm <= 12 && gd >= 1);
    slots.push({ gy: gy, gm: gm, gd: gd, start: valid ? lunarDaysFromEpoch(gy, gm, gd) : -1 });
  }
  return slots;
}
/** 某农历年的闰月月份（0 = 无闰月）。 */
function lunarYearLeap(ly){ return LUNAR_LEAP_BYTES[ly - LUNAR_Y0] || 0; }

/**
 * 某农历年 13 个槽位各自的**月号与是否闰月**。
 * ⚠️ 规则：月号按时间顺序 1..12；若有闰月 M，则**紧随 M 月之后**的那个槽位是**闰 M 月**（月号仍是 M）。
 *    （⚠️ 差一位就错：槽 5 = 六月，槽 6 才是闰六月。）
 *    无闰月时第 13 个槽位是**占位**（月号 13）→ 不是真的「正月十三」。
 */
function lunarYearMonthMap(ly){
  const leap = lunarYearLeap(ly);
  const map = [];
  let month = 1, leapPending = false;
  for (let i = 0; i < 13; i++){
    if (leapPending){
      map.push({ month: month, isLeap: true });   // 闰 M 月（月号与 M 相同）
      leapPending = false;
      month++;
      continue;
    }
    const isLeapTarget = (leap > 0 && month === leap);
    map.push({ month: month, isLeap: false });
    if (isLeapTarget) leapPending = true;         // 下一个槽位才是闰 M 月
    else month++;
  }
  return map;
}

/** 某公历年的 24 个节气 → 当年的「年内第几天」数组；不在范围内 → null。 */
function lunarGregYearTerms(gy){
  const base = gy - LUNAR_Y0;
  if (base < 0 || base > LUNAR_Y1 - LUNAR_Y0) return null;
  const off = lunarTermOffsets()[base];
  const n = LUNAR_TERM_BYTES[off];
  const out = [];
  // ⚠️ **年内第几天最大 366 → 必须 2 字节**（只存 1 字节会被截断成 366 % 256 = 110 → 静默错值）
  for (let i = 0; i < n; i++){
    out.push(LUNAR_TERM_BYTES[off + 1 + i * 2] | (LUNAR_TERM_BYTES[off + 2 + i * 2] << 8));
  }
  return out;
}

/* ---------- ⑤ 干支 / 生肖 ---------- */

/**
 * 干支序号（0..59）→ 由「天干 g（0..9）+ 地支 z（0..11）」求。
 * ⚠️ 公式 **n = (g - z) * 6 + z (mod 60)** —— 甲子=0 · 乙丑=1 · … · 甲戌=10 · 己亥=35 · 庚子=36。
 */
function lunarGanzhiIndex(g, z){ return (((g - z) * 6 + z) % 60 + 60) % 60; }
/** 年干支序号 —— 公元 4 年为甲子年；以**农历年**（正月初一）为界。 */
function lunarGanzhiYearIndex(lunarYear){ return (((lunarYear - 4) % 60) + 60) % 60; }

/**
 * 节气月柱的**月支起始节气**（表里的下标；表序 = 公历年内时间序）。
 * 小寒→丑 · 立春→寅 · 惊蛰→卯 · 清明→辰 · 立夏→巳 · 芒种→午
 * 小暑→未 · 立秋→申 · 白露→酉 · 寒露→戌 · 立冬→亥 · 大雪→子
 */
const LUNAR_TERM_MONTH_STARTS = [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22];

/**
 * 五虎遁：年干（0..9）→ 寅月天干。
 * ⚠️ 映射是 **`年干 % 5`**（甲己→丙 / 乙庚→戊 / 丙辛→庚 / 丁壬→壬 / 戊癸→甲），
 *    **不是** `floor(年干/2)` —— 后者在年干为乙·丁·己·辛·癸时全错。
 */
function lunarFirstMonthGan(yearGan){ return [2, 4, 6, 8, 0][yearGan % 5]; }

/**
 * 月干支 —— **节气月柱（八字口径）**：月支由**节气**定，月天干由**五虎遁**定。
 * @param {number} gy 公历年 @param {number} gm 公历月 @param {number} gd 公历日
 * @returns {number} 干支序号（0..59）；不在表范围内 → -1
 */
function lunarGanzhiMonthByTerm(gy, gm, gd){
  const terms = lunarGregYearTerms(gy);
  if (!terms) return -1;
  const today = lunarDayOfYear(gy, gm, gd);
  // 本年内最后一个已到的「节月起始节气」（表里 24 节气 = 公历年内时间序：0 小寒 · 2 立春 … 23 冬至）
  let startTerm = null;
  for (let i = 0; i < LUNAR_TERM_MONTH_STARTS.length; i++){
    const t = LUNAR_TERM_MONTH_STARTS[i];
    if (terms[t] <= today) startTerm = t;
  }
  if (startTerm === null) startTerm = 22;             // 还没到小寒 → 属子月（起于**上一年**大雪）
  const offFromYin = (startTerm / 2 - 1 + 12) % 12;    // 0 = 寅月 … 10 = 子月，11 = 丑月
  const zhi = (2 + offFromYin) % 12;                   // 子=0 … 寅=2
  const lichunYear = today >= terms[2] ? gy : gy - 1; // 立春为界（五虎遁用**立春年**）
  const yearGan = (((lichunYear - 4) % 60) + 60) % 60 % 10;
  const gan = (lunarFirstMonthGan(yearGan) + offFromYin) % 10;
  return lunarGanzhiIndex(gan, zhi);
}
/** 日干支序号 —— 以 **1900-01-01 = 甲戌（序号 10）** 为基准。 */
function lunarGanzhiDayIndex(days){ return (((days + 10) % 60) + 60) % 60; }

/* ---------- ⑥ 星座 ---------- */

/**
 * 十二星座的「月/日」分界 → 索引 0..11（**0 = 白羊**，按黄道顺序）。
 * ⚠️ **口径**：主流口径的分界日；各星座网站在**边界那一天**偶有差异 → 界面注明「以主流口径为准」。
 * ⚠️ **必须比「月/日」而不是「年内第几天」**：闰年 2/29 之后年内第几天整体 +1 →
 *    用 doy 会把闰年的分界整体提前一天（2024-03-20 会被判成白羊，实际是双鱼）。
 */
const LUNAR_CONSTELLATION_BOUNDS = [
  [1, 20, 10],   // 1/20 水瓶
  [2, 19, 11],   // 2/19 双鱼
  [3, 21, 0],    // 3/21 白羊
  [4, 20, 1],    // 4/20 金牛
  [5, 21, 2],    // 5/21 双子
  [6, 22, 3],    // 6/22 巨蟹
  [7, 23, 4],    // 7/23 狮子
  [8, 23, 5],    // 8/23 处女
  [9, 23, 6],    // 9/23 天秤
  [10, 24, 7],   // 10/24 天蝎
  [11, 23, 8],   // 11/23 射手
  [12, 22, 9]    // 12/22 摩羯
];
function lunarConstellationIndex(y, m, d){
  let res = 9;                       // 1/1 ~ 1/19 → 摩羯
  for (let i = 0; i < LUNAR_CONSTELLATION_BOUNDS.length; i++){
    const b = LUNAR_CONSTELLATION_BOUNDS[i];
    if (m > b[0] || (m === b[0] && d >= b[1])) res = b[2];
  }
  return res;
}
/** 星期几（0 = 周日）。纯算术 → 不受时区 / Date 解析差异影响（1970-01-01 = 星期四）。 */
function lunarWeekdayIndex(y, m, d){
  const days = lunarDaysFromUnix(y, m, d);
  return ((days + 4) % 7 + 7) % 7;
}

/* ---------- ⑦ 主入口 ---------- */

/**
 * 公历 → 农历 / 干支 / 生肖 / 节气 / 星座。
 * @param {number} y 公历年 @param {number} m 公历月 @param {number} d 公历日
 * @returns {{ok:boolean, err?:string}}
 */
function lunarFromDate(y, m, d){
  if (!lunarIsValidYmd(y, m, d)) return { ok: false, err: LUNAR_ERR.E_LUNAR_DATE };
  const days = lunarDaysFromEpoch(y, m, d);
  // 表的覆盖范围：1900-01-31 ~ 2100-12-31
  if (days < lunarDaysFromEpoch(1900, 1, 31) || days > lunarDaysFromEpoch(2100, 12, 31)){
    return { ok: false, err: LUNAR_ERR.E_LUNAR_RANGE };
  }

  // ① 找农历年：正月初一序列上二分（正月初一单调递增）
  let lo = LUNAR_Y0, hi = LUNAR_Y1;
  while (lo < hi){
    const mid = (lo + hi + 1) >> 1;
    if (lunarYearSlots(mid)[0].start <= days) lo = mid; else hi = mid - 1;
  }
  const ly = lo;
  const slots = lunarYearSlots(ly);
  const map = lunarYearMonthMap(ly);

  // ② 找落在哪个月（slots 单调递增 → 取最后一个 start <= days）
  let idx = 0;
  for (let i = 0; i < 13; i++){
    if (slots[i].start >= 0 && slots[i].start <= days) idx = i;
  }
  const lunarMonth = map[idx].month;
  const isLeapMonth = map[idx].isLeap;

  // ③ 干支 / 生肖
  const gzY = lunarGanzhiYearIndex(ly);
  const gzM = lunarGanzhiMonthByTerm(y, m, d);   // ⚠️ 月柱按**节气**（八字口径），不是农历月序
  const gzD = lunarGanzhiDayIndex(days);
  const zodiac = gzY % 12;

  // ④ 节气（**按公历年**查表：节气是太阳黄经，与农历月无关）
  const doy = lunarDayOfYear(y, m, d);
  const terms = lunarGregYearTerms(y);
  let termIndex = -1, nextTerm = -1, nextTermDays = -1, prevTerm = -1, prevTermDays = -1;
  if (terms){
    for (let t = 0; t < terms.length; t++){
      if (terms[t] === doy){ termIndex = t; break; }
    }
    for (let t2 = 0; t2 < terms.length; t2++){
      if (terms[t2] > doy){ nextTerm = t2; nextTermDays = terms[t2] - doy; break; }
    }
    for (let t3 = terms.length - 1; t3 >= 0; t3--){
      if (terms[t3] < doy){ prevTerm = t3; prevTermDays = doy - terms[t3]; break; }
    }
  }

  return {
    ok: true,
    gregorian: { y: y, m: m, d: d },
    lunarYear: ly,
    lunarMonth: lunarMonth,
    lunarDay: days - slots[idx].start + 1,
    isLeapMonth: isLeapMonth,
    ganzhiYear: gzY,
    ganzhiMonth: gzM,
    ganzhiDay: gzD,
    zodiac: zodiac,
    termIndex: termIndex,
    nextTermIndex: nextTerm,
    nextTermDays: nextTermDays,
    prevTermIndex: prevTerm,
    prevTermDays: prevTermDays,
    constellation: lunarConstellationIndex(y, m, d),
    days: days
  };
}

/* ---------- ⑧ 中文表（原型侧允许中文；**索引必须与上面的表序对齐**） ---------- */

/** 干支 60（0 = 甲子）。 */
const LUNAR_GANZHI = [
  "甲子","乙丑","丙寅","丁卯","戊辰","己巳","庚午","辛未","壬申","癸酉",
  "甲戌","乙亥","丙子","丁丑","戊寅","己卯","庚辰","辛巳","壬午","癸未",
  "甲申","乙酉","丙戌","丁亥","戊子","己丑","庚寅","辛卯","壬辰","癸巳",
  "甲午","乙未","丙申","丁酉","戊戌","己亥","庚子","辛丑","壬寅","癸卯",
  "甲辰","乙巳","丙午","丁未","戊申","己酉","庚戌","辛亥","壬子","癸丑",
  "甲寅","乙卯","丙辰","丁巳","戊午","己未","庚申","辛酉","壬戌","癸亥"
];

/** 生肖 12（0 = 鼠；= 干支序号 % 12）。 */
const LUNAR_ZODIAC = ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"];

/** 节气 24 —— ⚠️ **公历年内时间序**（0 小寒 · 1 大寒 · 2 立春 … 23 冬至）。 */
const LUNAR_TERM_NAMES = [
  "小寒","大寒","立春","雨水","惊蛰","春分",
  "清明","谷雨","立夏","小满","芒种","夏至",
  "小暑","大暑","立秋","处暑","白露","秋分",
  "寒露","霜降","立冬","小雪","大雪","冬至"
];

/** 农历月名（下标 = 农历月号 1..12）：正月…十月，十一月 = 冬月，十二月 = 腊月。 */
const LUNAR_MONTH_NAMES = [
  "", "正月","二月","三月","四月","五月","六月",
  "七月","八月","九月","十月","冬月","腊月"
];

/** 农历日名（下标 = 农历日号 1..30）：初一…初十、十一…十九、二十、廿一…廿九、三十。 */
const LUNAR_DAY_NAMES = [
  "", "初一","初二","初三","初四","初五","初六","初七","初八","初九","初十",
  "十一","十二","十三","十四","十五","十六","十七","十八","十九","二十",
  "廿一","廿二","廿三","廿四","廿五","廿六","廿七","廿八","廿九","三十"
];

/** 十二星座（0 = 白羊，按黄道顺序）。 */
const LUNAR_CONSTELLATIONS = [
  "白羊","金牛","双子","巨蟹","狮子","处女","天秤","天蝎","射手","摩羯","水瓶","双鱼"
];

/** 星期（0 = 周日）。 */
const LUNAR_WEEKDAYS = ["星期日","星期一","星期二","星期三","星期四","星期五","星期六"];

/** 闰月前缀。 */
const LUNAR_LEAP_PREFIX = "闰";

/**
 * 口径说明（**必须写进界面** → 否则用户会拿别的 App 的口径来对）。
 * ⚠️ 三条分别对应「年界 / 月柱口径 / 覆盖范围 / 不做什么」。
 */
const LUNAR_NOTES = {
  scope: "农历年与生肖以正月初一为界；干支月按节气（八字口径），年柱与月柱的年界不同。星座分界按主流口径，边界日各网站略有差异。",
  source: "数据表覆盖 1900-01-31 ~ 2100-12-31，逐年逐日核对过官方农历对照表与国标历法，超出范围会如实报不支持。",
  noYiJi: "只给日期、干支、生肖、节气与星座；宜忌、八字、择日这类民俗内容没有权威依据，不做。"
};

/* ---------- ⑨ 组装（给页面用；**页面不许自己算农历**） ---------- */

/**
 * 公历 → 页面直接能贴的中文结果。
 * ⚠️ **页面层只调这一个**（或 `lunarFromDate` 自己查表）→ 页面里不再出现任何农历算式。
 * @param {number} y 公历年 @param {number} m 公历月 @param {number} d 公历日
 */
function lunarView(y, m, d){
  const res = lunarFromDate(y, m, d);
  if (!res.ok){
    return { ok: false, err: res.err, errText: LUNAR_ERR_TEXT[res.err] || LUNAR_ERR_TEXT_UNKNOWN };
  }
  const monthName = LUNAR_MONTH_NAMES[res.lunarMonth] || "";
  const dayName = LUNAR_DAY_NAMES[res.lunarDay] || "";
  const lunarDayText = (res.isLeapMonth ? LUNAR_LEAP_PREFIX : "") + monthName + dayName;
  return {
    ok: true,
    gregText: y + "年" + m + "月" + d + "日",
    weekday: LUNAR_WEEKDAYS[lunarWeekdayIndex(y, m, d)],
    lunarYear: res.lunarYear,
    lunarMonth: res.lunarMonth,
    lunarDay: res.lunarDay,
    isLeapMonth: res.isLeapMonth,
    lunarDayText: lunarDayText,
    lunarText: res.lunarYear + "年" + lunarDayText,
    ganzhiYear: LUNAR_GANZHI[res.ganzhiYear],
    ganzhiMonth: LUNAR_GANZHI[res.ganzhiMonth],
    ganzhiDay: LUNAR_GANZHI[res.ganzhiDay],
    zodiac: LUNAR_ZODIAC[res.zodiac],
    constellation: LUNAR_CONSTELLATIONS[res.constellation],
    termToday: res.termIndex >= 0 ? LUNAR_TERM_NAMES[res.termIndex] : "",
    nextTermText: res.nextTermIndex >= 0
      ? (LUNAR_TERM_NAMES[res.nextTermIndex] + " · 还有 " + res.nextTermDays + " 天") : "",
    prevTermText: res.prevTermIndex >= 0
      ? (LUNAR_TERM_NAMES[res.prevTermIndex] + " · 已过 " + res.prevTermDays + " 天") : "",
    raw: res
  };
}

/* ==========================================================================
 * 9.6 文本工具族：全角半角 / 去重排序 / 字数统计（二期第十批 · r51 · 底账 R-22 的第 4、5、6 项）
 * ============================================================================
 * ⚠️ **与 `miniprogram/utils/kit.js` 是两份独立实现**（不是抄）→ 两边由
 *   `docs/requirements/kit/tools/kit-cross-check.js` 大批量对拍，漂了就当场判红。
 * ⚠️ **写法刻意与小程序端不同**（否则对拍只是「同一份代码抄两遍」）：
 *   - 码位展开用 `Array.from`（小程序端是手写循环）；
 *   - 码位还原用 `String.fromCodePoint`（小程序端是手写 `fromCharCode`）；
 *   - 汉字区间用**二分查找**（小程序端是线性扫描）；
 *   - 空白集合用 `Set`（小程序端是显式码位表 + 查找表）。
 *   → 「同一个错」两边都犯的概率低 → 对拍才有区分力。
 * ⚠️ **口径（与小程序端必须一字不差）**：
 *   ① 全角/半角只认 **U+FF01–U+FF5E** 与 **U+3000** 两组映射（逐条钉死）；
 *   ② 去重排序按 **Unicode 码位序**（不是本地化排序，也不是 UTF-16 码元序）；
 *   ③ 字数统计一次给八个口径，「字数」= **Unicode 码点数**。
 */

/** 文本工具族错误码（**输入太长**）。 */
const E_TEXT = "E_TEXT";
/** 输入上限（UTF-16 码元数）。 */
const DEV_TEXT_MAX_INPUT = 100000;
/** 全角半角的两个方向（**下标 = 方向语义**；页面与 i18n 的名字数组必须同序）。 */
const DEV_FW_DIRS = ["toHalf", "toFull"];
/** 全角区间的偏移量。 */
const DEV_FULL_OFFSET = 0xFEE0;
/** 空白码位集合（= JavaScript `\s` 的全集）。 */
const DEV_WS_CP = new Set([
  0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680,
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A,
  0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF
]);
/**
 * 汉字（**CJK 表意文字**）区间 —— 12 段。
 * ⚠️ **来源 = Unicode 官方 `PropList-18.0.0.txt`** 的 `Ideographic` 属性里属于 CJK 的部分
 *   （统一表意文字基本区 + 扩展 A/B/C/D/E/F/G/H/I + 兼容表意文字 + 兼容表意文字补充）。
 * ⚠️ **不含**部首、々、〇、杭州数字、唐古特 / 女书 / 女真 / 西夏 / 小篆。
 */
const DEV_HAN_RANGES = [
  [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
  [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
  [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]
];

/** 码位是不是汉字（**二分查找** —— 与小程序端的线性扫描是两种写法）。 */
function devIsHanCp(cp){
  let lo = 0, hi = DEV_HAN_RANGES.length - 1;
  while (lo <= hi){
    const mid = (lo + hi) >> 1;
    const r = DEV_HAN_RANGES[mid];
    if (cp < r[0]) hi = mid - 1;
    else if (cp > r[1]) lo = mid + 1;
    else return true;
  }
  return false;
}

/** 码位序比较（比较两个**码位数组**；不是 UTF-16 码元序，也不是本地化排序）。 */
function devCmpCp(a, b){
  const len = Math.min(a.length, b.length);
  for (let i = 0; i < len; i++){
    if (a[i] === b[i]) continue;
    return a[i] < b[i] ? -1 : 1;
  }
  if (a.length === b.length) return 0;
  return a.length < b.length ? -1 : 1;
}

/** 去首尾空白（用上面那套码位集合）。 */
function devTrimWs(s){
  const cps = Array.from(String(s == null ? "" : s));
  let a = 0, b = cps.length;
  while (a < b && DEV_WS_CP.has(cps[a].codePointAt(0))) a++;
  while (b > a && DEV_WS_CP.has(cps[b - 1].codePointAt(0))) b--;
  return cps.slice(a, b).join("");
}

/**
 * 全角 → 半角（**只认 U+FF01–U+FF5E 与 U+3000 两组映射**）。
 * ⚠️ **表意空格单独一条**：它**不在**区间内（区间判断覆盖不到），且减去偏移量会**下溢**。
 */
function devFullToHalf(text){
  const src = String(text == null ? "" : text);
  if (src.length > DEV_TEXT_MAX_INPUT){
    return { ok:false, err:E_TEXT, text:"", changed:0, count:0 };
  }
  const cps = Array.from(src);
  let changed = 0;
  const out = cps.map(function(ch){
    let cp = ch.codePointAt(0);
    if (cp >= 0xFF01 && cp <= 0xFF5E){ cp -= DEV_FULL_OFFSET; changed++; }
    else if (cp === 0x3000){ cp = 0x0020; changed++; }
    return String.fromCodePoint(cp);
  });
  return { ok:true, text:out.join(""), changed:changed, count:cps.length };
}

/** 半角 → 全角（反向映射；ASCII 字母数字也会变 —— 与中文输入法一致）。 */
function devHalfToFull(text){
  const src = String(text == null ? "" : text);
  if (src.length > DEV_TEXT_MAX_INPUT){
    return { ok:false, err:E_TEXT, text:"", changed:0, count:0 };
  }
  const cps = Array.from(src);
  let changed = 0;
  const out = cps.map(function(ch){
    let cp = ch.codePointAt(0);
    if (cp >= 0x0021 && cp <= 0x007E){ cp += DEV_FULL_OFFSET; changed++; }
    else if (cp === 0x0020){ cp = 0x3000; changed++; }
    return String.fromCodePoint(cp);
  });
  return { ok:true, text:out.join(""), changed:changed, count:cps.length };
}

/**
 * 去重 + 排序（**按行**）。
 * ⚠️ **口径**：行尾先规范化（`\r\n` / `\r` → `\n`）→ 去首尾空白（默认开）→ 丢空行
 *   → 忽略大小写去重（默认开，保留第一次出现的）→ **按码位序**排（排序键 = 去重键）。
 */
function devDedupeSort(text, opts){
  const o = opts || {};
  const ignoreCase = (o.ignoreCase === undefined) ? true : !!o.ignoreCase;
  const doTrim = (o.trim === undefined) ? true : !!o.trim;
  const src = String(text == null ? "" : text);
  if (src.length > DEV_TEXT_MAX_INPUT){
    return { ok:false, err:E_TEXT, lines:[], total:0, blank:0, dup:0, unique:0 };
  }
  const raw = src.replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n");
  const kept = [], keys = [], seen = new Set();
  let blank = 0, dup = 0;
  for (let i = 0; i < raw.length; i++){
    const line = doTrim ? devTrimWs(raw[i]) : raw[i];
    if (line === ""){ blank++; continue; }
    const key = ignoreCase ? line.toLowerCase() : line;
    if (seen.has(key)){ dup++; continue; }
    seen.add(key);
    kept.push(line);
    keys.push(Array.from(key).map(function(c){ return c.codePointAt(0); }));
  }
  const order = kept.map(function(_, i){ return i; });
  order.sort(function(a, b){ return devCmpCp(keys[a], keys[b]); });
  return {
    ok:true,
    lines: order.map(function(i){ return kept[i]; }),
    total: raw.length, blank: blank, dup: dup, unique: kept.length
  };
}

/**
 * 字数统计（**八个口径**）。
 * ⚠️ 「字数」= **Unicode 码点数**（emoji 算 1）；UTF-16 长度里 emoji 算 2；
 *   「汉字」只算表意文字；行数 = 换行符个数 + 1（空串 = 0 行）。
 */
function devCharCount(text){
  const src = String(text == null ? "" : text);
  if (src.length > DEV_TEXT_MAX_INPUT){
    return { ok:false, err:E_TEXT, codePoints:0, utf16:0, chars:0,
             spaces:0, words:0, han:0, lines:0, bytes:0 };
  }
  const cps = Array.from(src);
  let spaces = 0, han = 0, words = 0, inWord = false;
  for (let i = 0; i < cps.length; i++){
    const cp = cps[i].codePointAt(0);
    if (DEV_WS_CP.has(cp)){ spaces++; inWord = false; continue; }
    if (!inWord){ inWord = true; words++; }
    if (devIsHanCp(cp)) han++;
  }
  const norm = src.replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  // UTF-8 字节数（**手写**：小程序端没有 TextEncoder → 自己算）
  // ⚠️ **孤立代理对按 U+FFFD 的 3 字节算** —— 与 `miniprogram/utils/kit.js` 的 `devUtf8Bytes`
  //   以及 Node 的 `Buffer.byteLength` **同一口径**（把孤立代理编码成 3 字节是 CESU-8，不是合法 UTF-8）
  let bytes = 0;
  for (let i = 0; i < cps.length; i++){
    let cp = cps[i].codePointAt(0);
    if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;
    if (cp < 0x80) bytes += 1;
    else if (cp < 0x800) bytes += 2;
    else if (cp < 0x10000) bytes += 3;
    else bytes += 4;
  }
  return {
    ok:true,
    codePoints: cps.length,
    utf16: src.length,
    chars: cps.length - spaces,
    spaces: spaces,
    words: words,
    han: han,
    lines: (src.length === 0) ? 0 : norm.split("\n").length,
    bytes: bytes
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
  // —— 开发者工具族（二期第四批 · r45）——
  E_JSON: E_JSON, E_B64: E_B64, E_B64_UTF8: E_B64_UTF8, E_URL: E_URL,
  E_TS: E_TS, E_CRON: E_CRON, E_CRON_NONE: E_CRON_NONE, E_COLOR: E_COLOR,
  DEV_JSON_ERR: DEV_JSON_ERR, DEV_B64_ERR: DEV_B64_ERR, DEV_B64_UTF8_ERR: DEV_B64_UTF8_ERR,
  DEV_URL_ERR: DEV_URL_ERR, DEV_TS_ERR: DEV_TS_ERR, DEV_CRON_ERR: DEV_CRON_ERR,
  DEV_COLOR_ERR: DEV_COLOR_ERR,
  DEV_HASH_ALGS: DEV_HASH_ALGS,
  DEV_HASH_ERR: E_HASH_ALG,
  E_HASH_ALG: E_HASH_ALG,
  E_UUID: E_UUID,
  E_RADIX: E_RADIX,
  devHash: devHash,
  devHashAll: devHashAll,
  devMd5Bytes: devMd5Bytes,
  devSha1Bytes: devSha1Bytes,
  devSha256Bytes: devSha256Bytes,
  DEV_UUID_ERR: E_UUID,
  devUuidV4: devUuidV4,
  devUuidIsV4: devUuidIsV4,
  DEV_RADIX_BASES: DEV_RADIX_BASES,
  DEV_RADIX_ERR: E_RADIX,
  DEV_RADIX_MAX_INPUT: DEV_RADIX_MAX_INPUT,
  devRadixConvert: devRadixConvert,
  devRadixConvertTo: devRadixConvertTo,
  // —— 文本工具族（二期第十批 · r51）——
  E_TEXT: E_TEXT,
  DEV_TEXT_MAX_INPUT: DEV_TEXT_MAX_INPUT,
  DEV_FW_DIRS: DEV_FW_DIRS,
  DEV_FULL_OFFSET: DEV_FULL_OFFSET,
  DEV_WS_CP: Array.from(DEV_WS_CP),
  DEV_HAN_RANGES: DEV_HAN_RANGES,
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
  devLocalTzOffset: devLocalTzOffset,
  devTimestampToMs: devTimestampToMs,
  devFormatDateTime: devFormatDateTime,
  devDateTimeToMs: devDateTimeToMs,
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
  // —— 二维码生成（二期第五批 · r46）——
  E_QR_EMPTY: E_QR_EMPTY, E_QR_TOO_LONG: E_QR_TOO_LONG,
  DEV_QR_EMPTY_ERR: DEV_QR_EMPTY_ERR, DEV_QR_ERR: DEV_QR_ERR,
  DEV_QR_MAX_VERSION: DEV_QR_MAX_VERSION,
  DEV_QR_CAPACITY: DEV_QR_CAPACITY,
  DEV_QR_QUIET: DEV_QR_QUIET,
  DEV_QR_EXPORT_CELL: DEV_QR_EXPORT_CELL,
  devQrLayout: devQrLayout,
  devQrEncode: devQrEncode,
  OUTPUT_FORMATS: OUTPUT_FORMATS,
  isOutputFormat: isOutputFormat,
  // —— 亲戚关系计算器（二期第六批 · r47）——
  KIN_ATOMS: KIN_ATOMS,
  KIN_ATOM_LABELS: KIN_ATOM_LABELS,
  KIN_CHAIN_JOIN: KIN_CHAIN_JOIN,
  KIN_TERMS: KIN_TERMS,
  KIN_ROLE_CHAINS: KIN_ROLE_CHAINS,
  KIN_ERR: KIN_ERR,
  KIN_ERR_TEXT: KIN_ERR_TEXT,
  KIN_MAX_DEPTH: KIN_MAX_DEPTH,
  kinshipResolve: kinshipResolve,
  kinshipChainOfTerm: kinshipChainOfTerm,
  kinshipChainText: kinshipChainText,
  // —— 农历 / 干支生肖 / 节气 / 星座（二期第七批 · r48）——
  LUNAR_Y0: LUNAR_Y0, LUNAR_Y1: LUNAR_Y1,
  LUNAR_ERR: LUNAR_ERR,
  LUNAR_ERR_TEXT: LUNAR_ERR_TEXT,
  LUNAR_ERR_TEXT_UNKNOWN: LUNAR_ERR_TEXT_UNKNOWN,
  LUNAR_MDAYS: LUNAR_MDAYS,
  LUNAR_GANZHI: LUNAR_GANZHI,
  LUNAR_ZODIAC: LUNAR_ZODIAC,
  LUNAR_TERM_NAMES: LUNAR_TERM_NAMES,
  LUNAR_MONTH_NAMES: LUNAR_MONTH_NAMES,
  LUNAR_DAY_NAMES: LUNAR_DAY_NAMES,
  LUNAR_CONSTELLATIONS: LUNAR_CONSTELLATIONS,
  LUNAR_WEEKDAYS: LUNAR_WEEKDAYS,
  LUNAR_CONSTELLATION_BOUNDS: LUNAR_CONSTELLATION_BOUNDS,
  LUNAR_TERM_MONTH_STARTS: LUNAR_TERM_MONTH_STARTS,
  LUNAR_LEAP_PREFIX: LUNAR_LEAP_PREFIX,
  LUNAR_NOTES: LUNAR_NOTES,
  lunarIsLeapYear: lunarIsLeapYear,
  lunarDaysInMonth: lunarDaysInMonth,
  lunarDaysFromEpoch: lunarDaysFromEpoch,
  lunarDaysFromUnix: lunarDaysFromUnix,
  lunarDayOfYear: lunarDayOfYear,
  lunarIsValidYmd: lunarIsValidYmd,
  lunarYearSlots: lunarYearSlots,
  lunarYearLeap: lunarYearLeap,
  lunarYearMonthMap: lunarYearMonthMap,
  lunarGregYearTerms: lunarGregYearTerms,
  lunarGanzhiIndex: lunarGanzhiIndex,
  lunarGanzhiYearIndex: lunarGanzhiYearIndex,
  lunarGanzhiMonthByTerm: lunarGanzhiMonthByTerm,
  lunarFirstMonthGan: lunarFirstMonthGan,
  lunarGanzhiDayIndex: lunarGanzhiDayIndex,
  lunarConstellationIndex: lunarConstellationIndex,
  lunarWeekdayIndex: lunarWeekdayIndex,
  lunarFromDate: lunarFromDate,
  lunarView: lunarView
  };
});
