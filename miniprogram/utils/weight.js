/**
 * 瘦了么（体重记录）—— L1 纯逻辑层（`utils/weight.js`）
 * ============================================================================
 * **零中文 / 零宿主 API**（可裸 `require`）：
 *   - 所有**字符串字面量**全 ASCII（`tools/minicheck.js` 的 A5 断言会剥注释后扫中文字面量）；
 *     用户可见文案一律在 `miniprogram/i18n/`。
 *   - 本文件**不碰** `wx.*`、不碰存储、不碰页面 —— 只有纯函数与常量。
 *
 * ⚠️ **为什么单独一个文件，不并进 `utils/core.js`**：
 *   A2 断言钉死 `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
 *   （老 H5 原型与另一会话并发改动中）→ 动 L1 就要连老原型一起动 → 冲突。
 *   故本模块**自成模块**（与 `utils/lunar.js` 同构）。
 *
 * ⚠️ **规格来源**：`docs/requirements/weight/prd.md` §6 + `requirements/F-0*.md`
 *   （主文档 B1.x / B2.x / B3.x / B5.x / B6.x 逐条落成函数，注释里标注对应编号）。
 *
 * ⚠️ **本轮钉死的两处口径歧义**（规格自己要求「写死」）：
 *   ① **精度取整 = 四舍五入到 0.1 kg**（2026-11-03 用户拍板，D-164，取代 r52 的截断口径）：
 *      主文档 B1.5 说「按 0.1 kg 取整」，F-02-AC-08 的期望值是 `67.55 → 67.6`
 *      （截断会给 67.5）→ 取**四舍五入**到 100 g 的整数倍（与原型 roundToTenth 一致）。
 *      ⚠️ **只对「输入超过 1 位小数」生效**：无小数输入**不取整**
 *      （F-02-AC-05：148 磅 → 67132 g，不是 67100 g）。
 *   ② **磅 → 克四舍五入到克**（B1.3）：148 × 453.59237 = 67131.67 → **67132**。
 *      → 换算用**整数化公式**（放大 10 倍再乘整数系数），避免浮点误差在边界上抖。
 *
 * ⚠️ **与 `utils/kit.js` 的单位换算同源核对**（不是两套真相）：
 *   `kit.js` 的 `UNITS.weight` 里 `lb.k = 0.45359237`、`jin.k = 0.5`
 *   → 与本文件的 `453.59237 g/lb`、`500 g/jin` **完全一致**（单测里有一条交叉断言钉住）。
 */
"use strict";

/* ==========================================================================
 * 0. 常量（全部 ASCII）
 * ========================================================================== */

/** 支持的**录入单位**（B1.2：kg / 斤 / lb —— 不含「克」，克只是存储基准）。 */
const WT_UNITS = ["kg", "jin", "lb"];

/** 存储基准 = 千克，落盘用**整数克**（B1.1：不用浮点累加）。 */
const WT_UNIT_KG = "kg";
const WT_UNIT_JIN = "jin";
const WT_UNIT_LB = "lb";

/** 记录合法区间（B1.4：10.0 kg ~ 500.0 kg，含端点）。 */
const WT_MIN_G = 10000;
const WT_MAX_G = 500000;

/** 目标体重上界（F05-B3：> 0 且 ≤ 500 kg，**不套记录区间**）。 */
const WT_TARGET_MAX_G = 500000;
const WT_TARGET_MIN_G = 1;

/** 身高区间（F-07-AC-05：50 ~ 250 cm）。 */
const WT_HEIGHT_MIN_CM = 50;
const WT_HEIGHT_MAX_CM = 250;

/** 换算系数（B1.3，固定写死）：1 斤 = 500 g；1 lb = 453.59237 g。 */
const WT_G_PER_JIN = 500;
const WT_G_PER_LB_NUM = 45359237;   // 453.59237 g/lb 的整数尾数
const WT_G_PER_LB_DEN = 100000;     // …… / 100000（= 5 位小数）
const WT_G_PER_KG = 1000;

/** 精度粒度（B1.5：0.1 kg = 100 g）。 */
const WT_PRECISION_G = 100;

/** 备注长度上限（§6.6 字段表：≤ 50 字）。 */
const WT_NOTE_MAX = 50;

/** 记录来源（B3.3）。 */
const WT_SOURCE_MANUAL = "manual";
const WT_SOURCE_VOICE = "voice";

/** 错误码（页面层拿它去 i18n 取文案；**不在这里写中文**）。 */
/**
 * 瘦了么的工具描述（**今日总览「瘦了么」概览卡用**）。
 * ⚠️ **不进 `core.TOOLS`**（同百宝箱）：A2 断言钉死 `utils/core.js` 是 `prototype/core.js`
 *   的**逐字节副本** → 动它就得连老原型一起动 → 瘦了么的工具描述由本模块自己导出。
 * ⚠️ **D-187 ·「默认工具」机制整体删除**（2026-11-03 产品决定）：
 *   冷启动落点**恒定**（由 `app.js` 决定）→ 瘦了么是**独立工具**（6 个页面）→
 *   「可否设为默认」这个标记**随之删除**（它描述的那个机制已不存在）。
 * ⚠️ **本对象零中文字面量**（L1 纪律）：展示名与描述走 i18n 命名空间 `weight`。
 */
const WT_TOOL = {
  id: "weight",
  page: "/pages/weight/index",
  status: "live"
};

const WT_ERR = {
  EMPTY: "E_WT_EMPTY",        // 空输入
  CHARS: "E_WT_CHARS",        // 非法字符 / 多个小数点 / 负号
  UNIT: "E_WT_UNIT",          // 单位不识别
  RANGE: "E_WT_RANGE",        // 换算后越出 10.0~500.0 kg
  ROUNDED: "E_WT_ROUNDED",    // 精度取整（**提示**，不是错误）
  DATE: "E_WT_DATE",          // 日期格式非法
  FUTURE: "E_WT_FUTURE",      // 未来日期（B2.3）
  TARGET: "E_WT_TARGET",      // 目标越界（F05-B3）
  HEIGHT: "E_WT_HEIGHT",      // 身高越界
  NOTE: "E_WT_NOTE"           // 备注超长
};

/* ==========================================================================
 * 1. 数值：解析 / 换算 / 校验（B1.x）
 * ========================================================================== */

/**
 * 解析用户输入的数值（B1.6：**不静默过滤** → 非法就报错）。
 * @param {string} text 原始输入
 * @returns {{ok:boolean, value?:number, decimals?:number, code?:string}}
 */
function parseNumber(text){
  if (text == null) return { ok:false, code:WT_ERR.EMPTY };
  let s = String(text).trim();
  if (!s) return { ok:false, code:WT_ERR.EMPTY };
  // 允许「1.」这种刚打完的状态（补一个 0 再判），但「1.2.3」必须报非法。
  if (/\.$/.test(s)) s = s.slice(0, -1);
  if (!/^\d+(\.\d+)?$/.test(s)) return { ok:false, code:WT_ERR.CHARS };
  const dot = s.indexOf(".");
  const decimals = dot < 0 ? 0 : s.length - dot - 1;
  return { ok:true, value:parseFloat(s), decimals: decimals };
}

/**
 * 数值 → 整数克（B1.1 / B1.3）。
 * ⚠️ 磅走**整数化公式**（放大 10 倍 × 整数系数），避免浮点在边界上抖。
 * @returns {number|null} 整数克；单位不认识 → null
 */
function toGrams(value, unit){
  const n = Number(value);
  if (!isFinite(n)) return null;
  if (unit === WT_UNIT_KG) return Math.round(n * WT_G_PER_KG);
  if (unit === WT_UNIT_JIN) return Math.round(n * WT_G_PER_JIN);
  if (unit === WT_UNIT_LB){
    const scaled = Math.round(n * 10);           // 放大 10 倍 → 整数
    return Math.round(scaled * WT_G_PER_LB_NUM / (WT_G_PER_LB_DEN * 10));
  }
  return null;
}

/**
 * 整数克 → 展示数值（B1.7：切换显示单位**不重算历史数据**，只改展示）。
 * @param {number} weightG 整数克
 * @param {string} unit 展示单位
 * @param {number} [decimals] 小数位；缺省 kg/jin = 1、lb = 2
 */
function fromGrams(weightG, unit, decimals){
  const g = Number(weightG);
  if (!isFinite(g)) return null;
  let v = null;
  if (unit === WT_UNIT_KG) v = g / WT_G_PER_KG;
  else if (unit === WT_UNIT_JIN) v = g / WT_G_PER_JIN;
  else if (unit === WT_UNIT_LB) v = g * WT_G_PER_LB_DEN / WT_G_PER_LB_NUM;
  else return null;
  const d = decimals == null ? (unit === WT_UNIT_LB ? 2 : 1) : decimals;
  const f = Math.pow(10, d);
  return Math.round(v * f) / f;
}

/**
 * **录入归一化**：输入文本 + 单位 → 可落盘的整数克（B1.4 / B1.5 / B1.6）。
 * @param {string} text 用户输入
 * @param {string} unit 录入单位
 * @returns {{ok:boolean, grams?:number, value?:number, unit?:string,
 *            rounded?:boolean, code?:string}}
 *   - `rounded === true` → 触发了 0.1 kg 取整（**页面必须提示**，B1.5「不静默丢弃」）
 */
function normalizeWeightInput(text, unit){
  if (WT_UNITS.indexOf(unit) < 0) return { ok:false, code:WT_ERR.UNIT };
  const p = parseNumber(text);
  if (!p.ok) return { ok:false, code:p.code };
  let grams = toGrams(p.value, unit);
  if (grams == null) return { ok:false, code:WT_ERR.UNIT };

  // ① 精度取整：**只在输入超过 1 位小数时**发生，四舍五入到 0.1 kg（100 g 的整数倍；D-164）。
  const rounded = p.decimals > 1;
  if (rounded) grams = Math.round(grams / WT_PRECISION_G) * WT_PRECISION_G;

  // ② 区间校验查的是**真正要落库的那个值**（取整之后再查）。
  if (grams < WT_MIN_G || grams > WT_MAX_G) return { ok:false, code:WT_ERR.RANGE };

  return {
    ok:true, grams: grams, value: fromGrams(grams, unit),
    unit: unit, rounded: rounded
  };
}

/* ==========================================================================
 * 2. 日期（B2.x）
 * ========================================================================== */

/** 是否是真实存在的日历日（拒 2 月 30 日 / 4 月 31 日 / 非闰年 2 月 29 日）。 */
function isRealDate(y, mo, d){
  if (mo < 1 || mo > 12) return false;
  const dim = [31, (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0 ? 29 : 28,
               31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return d >= 1 && d <= dim[mo - 1];
}

/**
 * 校验记录日期（B2.1 默认今天 · B2.2 允许回填 · B2.3 **禁止未来**）。
 * @param {string} dateISO `YYYY-MM-DD`
 * @param {string} todayISO 设备本地的「今天」
 * @returns {{ok:boolean, code?:string}}
 */
function validateDate(dateISO, todayISO){
  const s = String(dateISO == null ? "" : dateISO);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return { ok:false, code:WT_ERR.DATE };
  const y = parseInt(s.slice(0, 4), 10);
  const mo = parseInt(s.slice(5, 7), 10);
  const d = parseInt(s.slice(8, 10), 10);
  if (!isRealDate(y, mo, d)) return { ok:false, code:WT_ERR.DATE };
  if (todayISO && s > String(todayISO)) return { ok:false, code:WT_ERR.FUTURE };
  return { ok:true };
}

/**
 * 相对日期 → 绝对日期（B2.5：**在客户端按设备本地日期解析**，不交给模型算）。
 * @param {string} token 相对日期词（今天 / 昨天 / 前天 / 明天）
 * @param {string} todayISO 设备本地的「今天」
 * @returns {string|null} `YYYY-MM-DD`；不认识 → null
 */
function relativeDate(token, todayISO){
  if (!todayISO) return null;
  const t = String(token == null ? "" : token).trim();
  const map = {
    "\u4eca\u5929": 0,    // 今天
    "\u6628\u5929": -1,   // 昨天
    "\u524d\u5929": -2,   // 前天
    "\u660e\u5929": 1     // 明天（**未来的事由 validateDate 拒** → 字段丢弃留空）
  };
  if (!Object.prototype.hasOwnProperty.call(map, t)) return null;
  const d = new Date(String(todayISO) + "T00:00:00");
  if (!isFinite(d.getTime())) return null;
  d.setDate(d.getDate() + map[t]);
  const p = n => (n < 10 ? "0" + n : String(n));
  return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
}

/* ==========================================================================
 * 3. 记录：构造 / 编辑（B3.x · §6.6 字段表）
 * ========================================================================== */

/** 校验备注长度（§6.6：≤ 50 字；**超长报错，不静默截断**）。 */
function validateNote(note){
  if (note == null || note === "") return { ok:true };
  const s = String(note);
  if (s.length > WT_NOTE_MAX) return { ok:false, code:WT_ERR.NOTE };
  return { ok:true };
}

/** 模块兼容可靠数字字符串；不改原记录，聚合持久资格另行判断。 */
function isReadableRecord(record){
  if (!record || typeof record !== "object" || Array.isArray(record)) return false;
  const value = record.weightG;
  if (typeof value !== "number" && (typeof value !== "string" || !value.trim())) return false;
  const grams = Number(value);
  return typeof record.id === "string" && !!record.id.trim()
    && typeof record.date === "string" && validateDate(record.date).ok
    && Number.isSafeInteger(record.createdAt) && record.createdAt >= 0
    && Number.isSafeInteger(grams) && grams >= WT_MIN_G && grams <= WT_MAX_G
    && WT_UNITS.indexOf(record.unit) >= 0;
}

function isReadableRecords(records){
  if (!Array.isArray(records)) return false;
  const ids = new Set();
  return records.every(function(record){
    if (!isReadableRecord(record) || ids.has(record.id)) return false;
    ids.add(record.id);
    return true;
  });
}

/** 总览排序、单位显示与差值所需的持久字段；不把坏值转换成 null/零。 */
function isValidSummaryRecord(record){
  return !!record && typeof record === "object" && !Array.isArray(record)
    && typeof record.id === "string" && !!record.id.trim()
    && typeof record.date === "string" && validateDate(record.date).ok
    && Number.isSafeInteger(record.createdAt) && record.createdAt >= 0
    && Number.isSafeInteger(record.weightG) && record.weightG >= WT_MIN_G && record.weightG <= WT_MAX_G
    && WT_UNITS.indexOf(record.unit) >= 0;
}

/**
 * 构造一条记录（B3.1 **一天多条** → 同一天再次记录**直接新增，不询问、不覆盖**）。
 * @param {{text:string, unit:string, date:string, today:string, source?:string,
 *          note?:string, createdAt?:number, id?:string}} p
 */
function makeRecord(p){
  const src = p.source === WT_SOURCE_VOICE ? WT_SOURCE_VOICE : WT_SOURCE_MANUAL;
  const n = normalizeWeightInput(p.text, p.unit);
  if (!n.ok) return { ok:false, code:n.code };
  const dv = validateDate(p.date, p.today);
  if (!dv.ok) return { ok:false, code:dv.code };
  const nv = validateNote(p.note);
  if (!nv.ok) return { ok:false, code:nv.code };
  return {
    ok:true,
    record: {
      id: p.id == null ? "" : String(p.id),
      weightG: n.grams,
      unit: n.unit,
      date: p.date,
      note: p.note == null ? "" : String(p.note),
      source: src,
      edited: false,
      rawText: "",
      createdAt: p.createdAt == null ? 0 : p.createdAt
    },
    rounded: n.rounded
  };
}

/**
 * 编辑一条记录（B3.4：**`source` 保留、`edited` 置真** —— 不改来源）。
 */
function editRecord(rec, changes){
  const out = Object.assign({}, rec);
  if (changes && changes.text != null && changes.unit != null){
    const n = normalizeWeightInput(changes.text, changes.unit);
    if (!n.ok) return { ok:false, code:n.code };
    out.weightG = n.grams;
    out.unit = n.unit;
  }
  if (changes && changes.date != null) out.date = changes.date;
  if (changes && changes.note != null) out.note = String(changes.note);
  out.edited = true;
  return { ok:true, record: out, source: rec.source };
}

/**
 * 校验目标体重（F05-B3：**不套记录区间**（60 kg 合法）→ 只要求 **> 0 且 ≤ 500 kg**；
 * F-05-AC-08：填 0 → 拒绝；F-05-AC-09：填 600 kg → 拒绝；F-05-AC-10：填 60 kg → 接受）。
 * @param {number} grams 目标体重（整数克）
 * @returns {{ok:boolean, code?:string}}
 */
function validateTarget(grams){
  const t = grams == null ? null : Number(grams);
  if (t == null || !isFinite(t)) return { ok:false, code:WT_ERR.TARGET };
  if (t <= 0 || t > WT_TARGET_MAX_G) return { ok:false, code:WT_ERR.TARGET };
  return { ok:true };
}

/**
 * 校验身高（F-07-AC-05：50 ~ 250 cm；**可空** —— 不设就不显示 BMI 区块）。
 * @param {number|null} cm
 * @returns {{ok:boolean, code?:string}}
 */
function validateHeight(cm){
  if (cm == null || cm === "") return { ok:true };     // 可空
  const v = Number(cm);
  if (!isFinite(v) || v < WT_HEIGHT_MIN_CM || v > WT_HEIGHT_MAX_CM) return { ok:false, code:WT_ERR.HEIGHT };
  return { ok:true };
}

/* ==========================================================================
 * 4. 排序与分组（B3.1 · F06-B1/B2）
 * ========================================================================== */

/** 趋势口径的**唯一顺序**（B5.1：统计永远从记录列表现算）：`date` 升序 → `createdAt` 升序 → `id` 升序。 */
function canonicalOrder(records){
  return (records || []).slice().sort(function(a, b){
    if (a.date !== b.date) return a.date < b.date ? -1 : 1;
    if ((a.createdAt || 0) !== (b.createdAt || 0)) return (a.createdAt || 0) - (b.createdAt || 0);
    return String(a.id || "") < String(b.id || "") ? -1 : (String(a.id || "") > String(b.id || "") ? 1 : 0);
  });
}

/** 列表口径：**记录时间倒序**（B3.1：列表按记录时间倒序）。 */
function listOrder(records){
  return (records || []).slice().sort(function(a, b){
    if ((b.createdAt || 0) !== (a.createdAt || 0)) return (b.createdAt || 0) - (a.createdAt || 0);
    return String(b.id || "") < String(a.id || "") ? -1 : (String(b.id || "") > String(a.id || "") ? 1 : 0);
  });
}

/**
 * 列表分组（F06-B1：按 `date` 分组、组内 `createdAt` 倒序）。
 * @returns {Array<{date:string, key:string, items:Array}>}
 *   `key` 是**给 i18n 的键**（today / yesterday / date / dateWithYear），
 *   跨年的组必须用 `dateWithYear`（F06-B2：`2026-12-31` 与 `2027-12-31` 不可长得一样）。
 */
function groupByDate(records, todayISO){
  const byDate = {};
  (records || []).forEach(function(r){
    if (!byDate[r.date]) byDate[r.date] = [];
    byDate[r.date].push(r);
  });
  const dates = Object.keys(byDate).sort().reverse();
  const today = String(todayISO || "");
  const yesterday = (function(){
    if (!today) return "";
    const d = new Date(today + "T00:00:00");
    if (!isFinite(d.getTime())) return "";
    d.setDate(d.getDate() - 1);
    const p = n => (n < 10 ? "0" + n : String(n));
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
  })();
  const thisYear = today ? today.slice(0, 4) : "";
  return dates.map(function(date){
    const items = listOrder(byDate[date]);
    let key = "date";
    if (date === today) key = "today";
    else if (date === yesterday) key = "yesterday";
    else if (thisYear && date.slice(0, 4) !== thisYear) key = "dateWithYear";
    return { date: date, key: key, items: items };
  });
}

/* ==========================================================================
 * 5. 首页与统计（B5.x · F01 / F04）
 * ========================================================================== */

/**
 * 今日卡片（F01-B1：**今日体重 = 当日最新一条**（按 `createdAt` 取最大）；
 * 当日无记录 → `latest === null`）。
 * @returns {{latest:object|null, countToday:number}}
 */
function todayCard(records, todayISO){
  const today = String(todayISO || "");
  const todays = (records || []).filter(function(r){ return r.date === today; });
  const sorted = listOrder(todays);
  return { latest: sorted.length ? sorted[0] : null, countToday: sorted.length };
}

/**
 * 变化量 Δ（B5.3：最近一条 − 上一条；**没有上一条就不显示**，返回 null）。
 * @returns {{grams:number, from:object, to:object}|null}
 */
function delta(records){
  const ord = canonicalOrder(records);
  if (ord.length < 2) return null;
  const to = ord[ord.length - 1], from = ord[ord.length - 2];
  return { grams: to.weightG - from.weightG, from: from, to: to };
}

/**
 * MA7（B5.4：**最近 7 条**记录的均值；不足 7 条按实际条数；**不足 2 条不显示**）。
 * @returns {number|null} 整数克
 */
function ma7(records){
  const ord = canonicalOrder(records);
  if (ord.length < 2) return null;
  const tail = ord.slice(-7);
  let sum = 0;
  for (let i = 0; i < tail.length; i++) sum += Number(tail[i].weightG);
  return Math.round(sum / tail.length);
}

/**
 * 区间过滤（F04-AC-09：30 / 90 / 全部）。
 * ⚠️ **窗口口径**：`days` 天窗口 = **含今天在内的最近 N 个自然日**（date ≥ today-(N-1)）。
 * @param {number|null} days null = 全部
 */
function inRange(records, days, todayISO){
  const ord = canonicalOrder(records);
  if (days == null) return ord;
  const today = String(todayISO || "");
  if (!today) return ord;
  const d = new Date(today + "T00:00:00");
  if (!isFinite(d.getTime())) return ord;
  d.setDate(d.getDate() - (days - 1));
  const p = n => (n < 10 ? "0" + n : String(n));
  const from = d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
  return ord.filter(function(r){ return r.date >= from; });
}

/**
 * 区间变化（B5.5：区间内**最晚一条 − 最早一条**；**只含 1 条时不显示** → null）。
 * @returns {{grams:number, first:object, last:object, count:number}|null}
 */
function rangeChange(records, days, todayISO){
  const inr = inRange(records, days, todayISO);
  if (inr.length < 2) return null;
  const first = inr[0], last = inr[inr.length - 1];
  return { grams: last.weightG - first.weightG, first: first, last: last, count: inr.length };
}

/**
 * 趋势点（F04-AC-10：**同一天 2 条 → 画 2 个点**，不取平均、不合并；
 * B5.2：**缺测不补零** → 没有记录的日期不画点、不插值、不连线）。
 */
function trendPoints(records, days, todayISO){
  return inRange(records, days, todayISO).map(function(r){
    return { id: r.id, date: r.date, createdAt: r.createdAt || 0, grams: r.weightG };
  });
}

/**
 * BMI（B5.6：体重(kg) ÷ 身高(m)²；**未设身高 → 整块不显示** → null）。
 * ⚠️ BMI 分级只给**色阶序号**（B5.7：中性色阶，**不出现评价性结论标签**）
 *   → 措辞一律在 i18n，本文件不写「超重 / 肥胖」这类词。
 * @param {number|null} heightCm 身高（cm）；null / 越界 → null
 * @returns {{value:number, band:number}|null}
 */
function bmi(records, heightCm){
  if (heightCm == null) return null;
  const cm = Number(heightCm);
  if (!isFinite(cm) || cm < WT_HEIGHT_MIN_CM || cm > WT_HEIGHT_MAX_CM) return null;
  const ord = canonicalOrder(records);
  if (!ord.length) return null;
  const kg = ord[ord.length - 1].weightG / WT_G_PER_KG;
  const m = cm / 100;
  const v = kg / (m * m);
  const band = v < 18.5 ? 0 : v < 24 ? 1 : v < 28 ? 2 : v < 32 ? 3 : 4;
  return { value: Math.round(v * 10) / 10, band: band };
}

/**
 * 坐标轴刻度（B5.8：**必须有刻度与单位**；无数据的区间显示空白，不画 0 线）。
 * @returns {Array<number>} 整数克，升序，含覆盖首尾的刻度
 */
function axisTicks(minG, maxG, count){
  let lo = Number(minG), hi = Number(maxG);
  if (!isFinite(lo) || !isFinite(hi)) return [];
  if (lo > hi){ const t = lo; lo = hi; hi = t; }
  const n = Math.max(2, count || 4);
  const range = hi - lo || WT_PRECISION_G;
  const raw = range / (n - 1);
  // 步长阶梯：1 / 2 / 2.5 / 5 / 10 × 10^k（k 以 100 g 为底 → 最小 0.1 kg）。
  const ladder = [1, 2, 2.5, 5, 10];
  let step = WT_PRECISION_G;
  for (let k = -1; k <= 6; k++){
    for (let i = 0; i < ladder.length; i++){
      const cand = ladder[i] * Math.pow(10, k + 2);
      if (cand >= raw){ step = cand; k = 99; break; }
    }
    if (step !== WT_PRECISION_G || raw <= WT_PRECISION_G) break;
    if (k === 6) break;
  }
  if (step < WT_PRECISION_G) step = WT_PRECISION_G;   // 刻度不得细于 0.1 kg（数据精度就是它）
  let start = Math.floor(lo / step) * step;
  let end = Math.ceil(hi / step) * step;
  // 全部数据同值（lo === hi）→ 上下各扩一格，**至少 2 个刻度**（单刻度的坐标轴没法画线）。
  if (start === end){ start -= step; end += step; }
  const out = [];
  for (let v = start; v <= end + step / 2; v += step) out.push(Math.round(v));
  return out;
}

/* ==========================================================================
 * 6. 目标与进度（F05）
 * ========================================================================== */

/**
 * 目标进度（F05-AC-03/04：进度 = (起始 − 当前) ÷ (起始 − 目标)；
 * **达 100% 即止**，不显示「超出 2 kg」；F05-AC-14：起始值 = **最早一条记录**，删首条即重算）。
 * @param {Array} records 记录列
 * @param {number|null} targetG 目标体重（整数克）；null → 无目标 → null
 * @returns {{percent:number, reached:boolean, remainingG:number,
 *            startG:number, currentG:number}|null}
 */
function goalProgress(records, targetG){
  const t = targetG == null ? null : Number(targetG);
  if (t == null || !isFinite(t) || t <= 0) return null;
  const ord = canonicalOrder(records);
  if (!ord.length) return null;
  const startG = ord[0].weightG, currentG = ord[ord.length - 1].weightG;
  if (startG === t) return { percent:100, reached:true, remainingG:0, startG:startG, currentG:currentG };
  const span = startG - t;
  let pct = span === 0 ? 100 : (startG - currentG) / span * 100;
  if (span < 0) pct = (currentG - startG) / (-span) * 100;   // 增重目标
  if (pct < 0) pct = 0;
  if (pct > 100) pct = 100;
  const reached = pct >= 100;
  return {
    percent: Math.round(pct), reached: reached,
    remainingG: reached ? 0 : Math.abs(t - currentG),
    startG: startG, currentG: currentG
  };
}

/**
 * 剩余天数（F05-AC-07：目标日期 − 今天，**N ≥ 0**；没填目标日期 → null；
 * **目标日期已过去 → null**（不显示「还差 −6 天」这种负数））。
 */
function daysToTarget(targetDateISO, todayISO){
  if (!targetDateISO || !todayISO) return null;
  const a = new Date(String(targetDateISO) + "T00:00:00");
  const b = new Date(String(todayISO) + "T00:00:00");
  if (!isFinite(a.getTime()) || !isFinite(b.getTime())) return null;
  const diff = Math.round((a.getTime() - b.getTime()) / 86400000);
  return diff < 0 ? null : diff;
}

/* ==========================================================================
 * 7. 展示（F06-B3 双单位 · B1.7 显示单位）
 * ========================================================================== */

/**
 * 双单位展示（F06-B3：**公斤为主、括号里给「斤」**；显示单位是「斤」→ 括号里给「公斤」）。
 * @returns {{primary:{value:number,unit:string}, secondary:{value:number,unit:string}}}
 */
function formatPair(grams, displayUnit){
  const u = WT_UNITS.indexOf(displayUnit) >= 0 ? displayUnit : WT_UNIT_KG;
  // 括注单位：显示「公斤」→ 括注「斤」；显示「斤」或「磅」→ 括注「公斤」。
  const other = u === WT_UNIT_KG ? WT_UNIT_JIN : WT_UNIT_KG;
  return {
    primary: { value: fromGrams(grams, u), unit: u },
    secondary: { value: fromGrams(grams, other), unit: other }
  };
}

/* ==========================================================================
 * 8. 语音兜底抽取（F03-B4：大模型抽取为主，**规则兜底**补空）
 * ========================================================================== */

/**
 * 规则兜底：从口语原文里抽「数值 + 单位」。
 * ⚠️ **只抽数值与单位，不猜**（F03-B9：抽不准就留空，不填「看起来很合理的错值」）。
 *   - 中文单位词一律用 **Unicode 转义**写（源码里不出现中文字面量 → A5 不误伤）。
 *   - 中文数字（如「六百」）走 `core.cnToNum`（与保质期管家同款口径）。
 * ⚠️ **按文本先后找第一个单位词**（不是按固定顺序）：
 *   「135 斤，2 公斤」按固定顺序会先撞上「公斤」→ 抽成「2 公斤」→ **差 2 倍**。
 *   → 必须**从左往右扫**，且**同一位置先长后短**（「公斤」含「斤」→ 位置相同时先匹「公斤」）。
 * @returns {{value:number, unit:string}|null}
 */
function extractWeightFallback(text, cnToNum){
  if (text == null) return null;
  const s = String(text);
  const units = [
    { key: WT_UNIT_KG, word: "\u516c\u65a4" },   // 公斤
    { key: WT_UNIT_JIN, word: "\u65a4" },        // 斤
    { key: WT_UNIT_LB, word: "\u78c5" },         // 磅（码位取自 i18n 既有字典，勿手抄）
    { key: "g", word: "\u514b" }                // 克
  ];
  let hit = null;
  for (let i = 0; i < s.length && !hit; i++){
    for (let u = 0; u < units.length; u++){
      const w = units[u].word;
      if (s.slice(i, i + w.length) === w){ hit = { idx: i, unit: units[u] }; break; }
    }
  }
  if (!hit) return null;
  // 取单位词**前面**最近的一段数字（阿拉伯数字或中文数字）。
  const head = s.slice(0, hit.idx);
  const m = head.match(/(\d+(?:\.\d+)?)\s*$/);
  let value = null;
  if (m) value = parseFloat(m[1]);
  else {
    const cm = head.match(/([\u96f6\u3007\u4e00\u4e8c\u4e24\u4e09\u56db\u4e94\u516d\u4e03\u516b\u4e5d\u5341\u767e\u5343\u4e07]+)\s*$/);
    if (cm && typeof cnToNum === "function") value = cnToNum(cm[1]);
  }
  if (value == null || !isFinite(value)) return null;
  return { value: value, unit: hit.unit.key };
}

/* ==========================================================================
 * 8.1 语音结算（F03-B4 ~ B14 · 模块 PRD §9.2.5）
 * --------------------------------------------------------------------------
 * ⚠️ **为什么单独一节**：语音的**换算、相对日期、区间、未来日期**四件事
 *   **全部在客户端做**（F03-B6 / F03-B8 / F03-B13 / F03-B14）——
 *   交给模型算就是「差 2 倍」和「静默算错」两种事故。
 *   → 本节是**唯一一份**实现，页面层只调它，不自己算。
 * ========================================================================== */

/** 语音结算结果枚举（**与埋点白名单 `weight_voice_result.result` 逐字一致** → 跨源对账断言钉住）。 */
const WT_VOICE_RESULT = {
  OK: "ok",          // 模型主路径抽出字段
  FALLBACK: "fallback", // 模型失败 → 规则兜底抽出字段（**≠ 识别失败**）
  EMPTY: "empty",    // 识别成功但一个字段都没抽到（**不报 error**）
  ERROR: "error"     // **识别通道本身失败**（ASR 失败）—— 由页面层上报
};

/** 结果枚举的**有序取值**（跨源对账用这个数组）。 */
const WT_VOICE_RESULT_VALUES = ["ok", "fallback", "empty", "error"];

/** 录音时长上限（毫秒）（F03-B3 / B4.3：30 秒 · ADR-002 成本闸门）。 */
const WT_VOICE_MAX_MS = 30000;

/**
 * 可识别的单位词 → 规范单位（F03-B6：模型**只转述**单位，换算在客户端）。
 * ⚠️ 模型可能回英文或中文，**两边都要认**；克不是录入单位（B1.2），
 *   但**允许被听到**（→ 客户端直接当克换算）。
 */
const VOICE_UNIT_MAP = {
  "kg": WT_UNIT_KG, "kgs": WT_UNIT_KG, "kilogram": WT_UNIT_KG, "kilograms": WT_UNIT_KG,
  "\u516c\u65a4": WT_UNIT_KG, "\u5343\u514b": WT_UNIT_KG,                 // 公斤 / 千克
  "jin": WT_UNIT_JIN, "\u65a4": WT_UNIT_JIN,                             // 斤
  "lb": WT_UNIT_LB, "lbs": WT_UNIT_LB, "pound": WT_UNIT_LB, "pounds": WT_UNIT_LB,
  "\u78c5": WT_UNIT_LB,                                                 // 磅
  "g": "g", "gram": "g", "grams": "g", "\u514b": "g"                     // 克
};

/**
 * 相对日期词表（**与 `relativeDate` 的词表逐字一致** → 不能各写一份）。
 * ⚠️ 「明天」也在这里 —— 它会被 `validateDate` 判成未来 → **字段丢弃留空**（F03-B14 / AC-08）。
 */
const VOICE_REL_TOKENS = [
  "\u4eca\u5929",   // 今天
  "\u6628\u5929",   // 昨天
  "\u524d\u5929",   // 前天
  "\u660e\u5929"    // 明天
];

/**
 * 归一化语音里的单位（F03-B6 的第一道：先把「听到的单位」认准，再谈换算）。
 * @param {*} u 模型或原文里的单位
 * @returns {string|null} `"kg"` / `"jin"` / `"lb"` / `"g"`；不认识 → null
 */
function normalizeVoiceUnit(u){
  if (u == null) return null;
  const s = String(u).trim().toLowerCase();
  if (!s) return null;
  if (Object.prototype.hasOwnProperty.call(VOICE_UNIT_MAP, s)) return VOICE_UNIT_MAP[s];
  return null;
}

/**
 * 原文里扫相对日期词（F03-B8：**客户端按设备本地日期解析**）。
 * ⚠️ 取**出现位置最靠前**的那个（多个词时以先说的为准）。
 * @returns {string|null} 今天 / 昨天 / 前天 / 明天；没有 → null
 */
function extractWeightRelativeToken(text){
  if (text == null) return null;
  const s = String(text);
  let best = null, bestIdx = -1;
  for (let i = 0; i < VOICE_REL_TOKENS.length; i++){
    const idx = s.indexOf(VOICE_REL_TOKENS[i]);
    if (idx >= 0 && (bestIdx < 0 || idx < bestIdx)){ best = VOICE_REL_TOKENS[i]; bestIdx = idx; }
  }
  return best;
}

/**
 * 原文里的**明确日期**（`YYYY-MM-DD` / `YYYY/MM/DD` / `M 月 D 日`）。
 * ⚠️ `M 月 D 日` **补当前年份**（`todayISO` 的年份）—— 补完若落在未来 → 由 `validateDate` 判成未来 →
 *   **字段丢弃留空**（宁可留空也不静默算错 · B9）。
 * @param {string} text 原文
 * @param {string} [todayISO] 设备本地今天（**用于取年份**）
 * @returns {string|null}
 */
function extractWeightISODate(text, todayISO){
  if (text == null) return null;
  const s = String(text);
  let m = s.match(/(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})/);
  if (m) return normalizeVoiceISODate(m[1] + "-" + m[2] + "-" + m[3], todayISO);
  m = s.match(/(\d{1,2})\s*[\u6708]\s*(\d{1,2})\s*[\u65e5\u53f7]/);   // M月D日 / M月D号
  if (m) return normalizeVoiceISODate(m[1] + "\u6708" + m[2] + "\u65e5", todayISO);
  return null;
}

/**
 * 模型给的日期 → 合法 ISO（**客户端只做归一与校验，不做换算**）。
 * ⚠️ 「M 月 D 日」**补当前年份**（模型拿得到设备日期 → 它省略年份是格式问题，不是缺信息）；
 *   补完若落在未来 → 由 `validateDate` 判成未来 → **字段丢弃留空**。
 * @param {*} raw 模型给的日期
 * @param {string} todayISO 设备本地今天（**用于取年份**）
 */
function normalizeVoiceISODate(raw, todayISO){
  if (raw == null) return null;
  const s = String(raw).trim();
  if (!s) return null;
  let m = s.match(/^(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})$/);
  if (m){
    const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
    if (!isRealDate(y, mo, d)) return null;
    const p = n => (n < 10 ? "0" + n : String(n));
    return y + "-" + p(mo) + "-" + p(d);
  }
  m = s.match(/^(\d{1,2})\s*[\u6708]\s*(\d{1,2})\s*[\u65e5\u53f7]$/);   // M月D日 / M月D号
  if (m && todayISO){
    const y = Number(String(todayISO).slice(0, 4));
    const mo = Number(m[1]), d = Number(m[2]);
    if (!isRealDate(y, mo, d)) return null;
    const p = n => (n < 10 ? "0" + n : String(n));
    return y + "-" + p(mo) + "-" + p(d);
  }
  return null;
}

/**
 * 只说数字、没带单位时，从原文里抽那个数字（**用设置里的显示单位**）。
 * ⚠️ **先把日期片段剥掉** —— 否则「10 月 25 日称的」里的「10」会被当成体重。
 * @returns {number|null}
 */
function extractWeightBareNumber(text, cnToNum){
  if (text == null) return null;
  let s = String(text);
  s = s.replace(/\d{4}\s*[-/]\s*\d{1,2}\s*[-/]\s*\d{1,2}/g, " ");              // 2026-10-25
  s = s.replace(/\d{1,2}\s*[\u6708]\s*\d{1,2}\s*[\u65e5\u53f7]/g, " ");          // 10月25日 / 10月25号
  s = s.replace(/\d{1,2}\s*[\u6708\u5e74]/g, " ");                              // 10月 / 2026年
  const m = s.match(/(\d+(?:\.\d+)?)/);
  if (m) return parseFloat(m[1]);
  const cm = s.match(/([\u96f6\u3007\u4e00\u4e8c\u4e24\u4e09\u56db\u4e94\u516d\u4e03\u516b\u4e5d\u5341\u767e\u5343\u4e07]+)/);
  if (cm && typeof cnToNum === "function"){
    const v = cnToNum(cm[1]);
    if (v != null && isFinite(v)) return v;
  }
  return null;
}

/**
 * 语音体重值 → 整数克（**客户端换算** · F03-B6）。
 * ⚠️ 克（`g`）**不在录入单位里**（B1.2），但**允许被听到** → 直接当克算。
 * @returns {number|null} 整数克；单位不认识 / 值非法 → null
 */
function voiceGrams(value, unit){
  const u = normalizeVoiceUnit(unit);
  if (!u) return null;
  const n = Number(value);
  if (!isFinite(n)) return null;
  if (u === "g") return Math.round(n);
  return toGrams(n, u);
}

/**
 * ⚠️ **语音抽取的结算入口**（F03-B4 ~ B14 · 模块 PRD §9.2.5）。
 *
 * **职责**：把「模型抽的 + 规则兜底的」合并成一份**可落库**的结果，
 * 并在客户端做**换算 / 区间 / 未来日期**三件事（模型不做）。
 *
 * @param {string} text 识别原文（**仅本机、绝不上报** · F03-B15）
 * @param {Object} o
 * @param {Object|null} o.model 模型抽取的**原始**对象（主路径）；null / 坏结构 → 全走规则兜底
 * @param {string} o.todayISO 设备本地今天（`YYYY-MM-DD`）
 * @param {function} o.cnToNum 中文数字 → 数字（`core.cnToNum`）
 * @param {string} [o.defaultUnit] 设置里的显示单位（**只说数字时用**；缺省 → kg）
 * @returns {{
 *   result:string, heard:string,
 *   heardValue:number|null, heardUnit:string|null, usedUnit:string|null,
 *   weightG:number|null, storeValue:number|null, storeUnit:string,
 *   dateISO:string|null, dateToken:string|null, note:string,
 *   dropped:Array<{field:string, code:string}>
 * }}
 *   - `result`：`ok`（模型主路径） / `fallback`（规则兜底） / `empty`（**没抽到体重**）
 *   - `heardUnit`：**真正听到的单位**（没听到 → null → 页面不显示换算说明）；
 *     `usedUnit` = 听到的单位 → 设置里的显示单位（**换算实际用它**）
 *   - `dropped`：被**丢弃**的字段与原因（越界 / 未来 / 单位不识别）→ 页面照实说明
 */
function settleWeightVoice(text, o){
  const opts = o || {};
  const src = text == null ? "" : String(text);
  const todayISO = String(opts.todayISO || "");
  const cnToNum = typeof opts.cnToNum === "function" ? opts.cnToNum : null;
  const model = (opts.model && typeof opts.model === "object" && !Array.isArray(opts.model)) ? opts.model : null;

  const du = normalizeVoiceUnit(opts.defaultUnit);
  const defaultUnit = (du === WT_UNIT_KG || du === WT_UNIT_JIN || du === WT_UNIT_LB) ? du : WT_UNIT_KG;

  const out = {
    result: WT_VOICE_RESULT.EMPTY,
    heard: src,
    heardValue: null,
    heardUnit: null,
    usedUnit: null,
    weightG: null,
    storeValue: null,
    storeUnit: WT_UNIT_KG,
    dateISO: null,
    dateToken: null,
    note: "",
    dropped: []
  };

  /* ---- ① 体重：模型主路径优先 → 规则兜底补空（**换算在客户端**） ---- */
  const textPair = extractWeightFallback(src, cnToNum);   // **只认带单位词的说法**
  let value = null, heardUnit = null, fromModel = false;

  if (model){
    const mv = pickModelNumber(model.value);
    if (mv != null){
      const mu = normalizeVoiceUnit(model.unit);
      if (mu){
        // 模型把「值 + 单位」成对给全了 → **以模型为准**（它理解的是整句话）。
        value = mv; heardUnit = mu; fromModel = true;
      } else if (textPair){
        // ⚠️ **模型给了值却没给单位** → 改用原文那一对（**值与单位必须自洽**）：
        //   拿模型的单个值去配原文的单位，可能把「135 斤」算成 135 公斤（**差 2 倍**）。
        value = textPair.value; heardUnit = textPair.unit;
      } else {
        value = mv; fromModel = true;      // 原文也没有单位 → 用设置里的显示单位
      }
    }
  }
  if (value == null && textPair){
    value = textPair.value; heardUnit = textPair.unit;
  }
  if (value == null){
    const bare = extractWeightBareNumber(src, cnToNum);  // 只说数字
    if (bare != null) value = bare;
  }
  // **用的单位** = 听到的单位 → 设置里的显示单位（**没听到单位就不显示换算说明**）。
  const usedUnit = heardUnit || defaultUnit;

  if (value != null){
    const grams = voiceGrams(value, usedUnit);
    if (grams == null){
      out.dropped.push({ field: "weight", code: WT_ERR.UNIT });
    } else if (grams < WT_MIN_G || grams > WT_MAX_G){
      // ⚠️ **越界 → 丢弃该字段并留空**（F03-B13 / AC-07）：填一个「看起来很合理的错值」更糟。
      out.dropped.push({ field: "weight", code: WT_ERR.RANGE });
    } else {
      out.heardValue = value;
      out.heardUnit = heardUnit;
      out.usedUnit = usedUnit;
      out.weightG = grams;
      out.storeValue = fromGrams(grams, WT_UNIT_KG);
      out.storeUnit = WT_UNIT_KG;
    }
  }

  /* ---- ② 日期：客户端解析（F03-B8 · 模块 PRD §9.2.5 的四级优先序） ---- */
  let dateToken = null;
  if (model && model.relDate != null){
    const t = String(model.relDate).trim();
    if (VOICE_REL_TOKENS.indexOf(t) >= 0) dateToken = t;
  }
  if (!dateToken) dateToken = extractWeightRelativeToken(src);
  if (dateToken){
    out.dateToken = dateToken;
    out.dateISO = relativeDate(dateToken, todayISO);
  } else if (model && model.date != null){
    out.dateISO = normalizeVoiceISODate(model.date, todayISO);
  } else {
    out.dateISO = extractWeightISODate(src, todayISO);
  }
  if (out.dateISO){
    const dv = validateDate(out.dateISO, todayISO);
    if (!dv.ok){
      // ⚠️ **未来日期 → 丢弃该字段并留空**（F03-B14 / AC-08）。
      out.dropped.push({ field: "date", code: dv.code });
      out.dateISO = null;
    }
  }

  /* ---- ③ 备注：模型抽的，抽不准 / 超长就留空（F03-B5 / B9） ---- */
  if (model && model.note != null){
    const n = String(model.note).trim();
    if (n && n.length <= WT_NOTE_MAX) out.note = n;
  }

  /* ---- ④ 结算：报什么结果（F03-B12：兜底 ≠ 识别失败 → **不报 error**） ---- */
  if (out.weightG == null){
    // ⚠️ **体重没抽到就是「没听清要记什么」** —— 只抽到一个日期不算「记到了什么」。
    out.result = WT_VOICE_RESULT.EMPTY;
  } else {
    // 「ok」= 模型主路径**至少贡献了一个字段**；否则 = 规则兜底顶上。
    const modelHelped = fromModel || (out.dateISO != null && model != null) || (out.note != "");
    out.result = modelHelped ? WT_VOICE_RESULT.OK : WT_VOICE_RESULT.FALLBACK;
  }
  return out;
}

/**
 * 模型给的数值 → 数字（**只收合法数值**；抽不出 → null）。
 * ⚠️ 模型可能回字符串（「135.0」）→ 走 `parseNumber` 同一份判读。
 */
function pickModelNumber(raw){
  if (raw == null) return null;
  if (typeof raw === "number") return isFinite(raw) ? raw : null;
  const p = parseNumber(String(raw));
  return p.ok ? p.value : null;
}

/* ==========================================================================
 * 9. 工具设置：归一化（§6.6 · F-05 / F-07）
 * ========================================================================== */

/**
 * 工具设置归一化（§6.6 · F05-B3 / F07-B5 / F07-B6 / F07-B7）。
 * @param {Object} raw 原始设置（可能来自本机存储 → **可能已被改坏**）
 * @returns {{unit:string, heightCm:number|null, targetWeightG:number|null,
 *            targetDate:string, onboarded:boolean}}
 *   - `unit`：显示单位 → 非法 → `"kg"`（F07-B5：只改展示，不重算历史数据）
 *   - `heightCm`：身高 → 越界/非数 → `null`（= 未设 → **不显示 BMI 区块**，F07-B6）
 *   - `targetWeightG`：目标体重（**整数克**）→ 非法 → `null`
 *     ⚠️ **不套记录区间**（F05-B3：60 kg 合法；只要求 > 0 且 ≤ 500 kg）
 *   - `targetDate`：`YYYY-MM-DD` → 非**真实日历日** → `""`（F05：允许过去，不校验未来）
 *   - `onboarded`：首启引导是否已看过 → 非 `true` → `false`
 *
 * ⚠️ **脏值一律收敛，不抛错**：设置项来自本机存储（可能被外部改坏）
 *   → 读盘时归一化 → **页面层拿到的永远是合法设置**。
 * ⚠️ **每次都返回新对象** → 落库时不会污染任何共享默认值。
 */
function normSettings(raw){
  const s = (raw && typeof raw === "object" && !Array.isArray(raw)) ? raw : {};
  const unit = WT_UNITS.indexOf(s.unit) >= 0 ? s.unit : WT_UNIT_KG;

  let heightCm = null;
  if (s.heightCm !== null && s.heightCm !== undefined && s.heightCm !== ""){
    const h = Number(s.heightCm);
    if (isFinite(h) && h >= WT_HEIGHT_MIN_CM && h <= WT_HEIGHT_MAX_CM) heightCm = h;
  }

  let targetWeightG = null;
  if (s.targetWeightG !== null && s.targetWeightG !== undefined && s.targetWeightG !== ""){
    const t = Number(s.targetWeightG);
    if (isFinite(t) && t > 0 && t <= WT_TARGET_MAX_G) targetWeightG = Math.round(t);
  }

  let targetDate = "";
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(s.targetDate || ""))){
    const y = parseInt(s.targetDate.slice(0, 4), 10);
    const mo = parseInt(s.targetDate.slice(5, 7), 10);
    const d = parseInt(s.targetDate.slice(8, 10), 10);
    // ⚠️ **必须是真实存在的日历日**（2 月 30 日 → 留空）：否则剩余天数会算出一个不存在的日子
    if (isRealDate(y, mo, d)) targetDate = String(s.targetDate);
  }

  return {
    unit: unit, heightCm: heightCm, targetWeightG: targetWeightG,
    targetDate: targetDate, onboarded: s.onboarded === true
  };
}

/* ==========================================================================
 * 10. 导出
 * ========================================================================== */

module.exports = {
  WT_UNITS: WT_UNITS,
  WT_UNIT_KG: WT_UNIT_KG,
  WT_UNIT_JIN: WT_UNIT_JIN,
  WT_UNIT_LB: WT_UNIT_LB,
  WT_MIN_G: WT_MIN_G,
  WT_MAX_G: WT_MAX_G,
  WT_TARGET_MIN_G: WT_TARGET_MIN_G,
  WT_TARGET_MAX_G: WT_TARGET_MAX_G,
  WT_HEIGHT_MIN_CM: WT_HEIGHT_MIN_CM,
  WT_HEIGHT_MAX_CM: WT_HEIGHT_MAX_CM,
  WT_G_PER_JIN: WT_G_PER_JIN,
  WT_G_PER_LB_NUM: WT_G_PER_LB_NUM,
  WT_G_PER_LB_DEN: WT_G_PER_LB_DEN,
  WT_G_PER_KG: WT_G_PER_KG,
  WT_PRECISION_G: WT_PRECISION_G,
  WT_NOTE_MAX: WT_NOTE_MAX,
  WT_SOURCE_MANUAL: WT_SOURCE_MANUAL,
  WT_SOURCE_VOICE: WT_SOURCE_VOICE,
  WT_ERR: WT_ERR,
  WT_TOOL: WT_TOOL,

  parseNumber: parseNumber,
  toGrams: toGrams,
  fromGrams: fromGrams,
  normalizeWeightInput: normalizeWeightInput,
  isRealDate: isRealDate,
  validateDate: validateDate,
  relativeDate: relativeDate,
  validateNote: validateNote,
  isValidSummaryRecord: isValidSummaryRecord,
  isReadableRecord: isReadableRecord,
  isReadableRecords: isReadableRecords,
  validateTarget: validateTarget,
  validateHeight: validateHeight,
  makeRecord: makeRecord,
  editRecord: editRecord,
  canonicalOrder: canonicalOrder,
  listOrder: listOrder,
  groupByDate: groupByDate,
  todayCard: todayCard,
  delta: delta,
  ma7: ma7,
  inRange: inRange,
  rangeChange: rangeChange,
  trendPoints: trendPoints,
  bmi: bmi,
  axisTicks: axisTicks,
  goalProgress: goalProgress,
  daysToTarget: daysToTarget,
  formatPair: formatPair,
  extractWeightFallback: extractWeightFallback,
  WT_VOICE_RESULT: WT_VOICE_RESULT,
  WT_VOICE_RESULT_VALUES: WT_VOICE_RESULT_VALUES,
  WT_VOICE_MAX_MS: WT_VOICE_MAX_MS,
  normalizeVoiceUnit: normalizeVoiceUnit,
  extractWeightRelativeToken: extractWeightRelativeToken,
  extractWeightISODate: extractWeightISODate,
  normalizeVoiceISODate: normalizeVoiceISODate,
  extractWeightBareNumber: extractWeightBareNumber,
  voiceGrams: voiceGrams,
  settleWeightVoice: settleWeightVoice,
  normSettings: normSettings
};
