/**
 * 记账（ledger）—— L1 纯逻辑层（`utils/ledger.js`）
 * ============================================================================
 * **零中文 / 零宿主 API**（可裸 `require`）：
 *   - 所有**字符串字面量**全 ASCII（`tools/minicheck.js` 的 A5 断言会剥注释后扫中文字面量）；
 *     用户可见文案一律在 `miniprogram/i18n/ledger-data.js`（**分类名只在那里**）。
 *   - 本文件**不碰** `wx.*`、不碰存储、不碰页面、不 `require` 任何东西 —— 只有纯函数与常量。
 *
 * ⚠️ **为什么单独一个文件**（与 `utils/weight.js` / `utils/lunar.js` 同构）：
 *   `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**（A2 断言钉死）→
 *   动它就得连老 H5 原型一起动 → 冲突。故本模块**自成模块**。
 *
 * ⚠️ **规格来源**：`docs/requirements/ledger/prd.md` §6.1 ~ §6.6 +
 *   `requirements/F-01…F-06`（业务规则 B1.x ~ B5.x 逐条落成函数，注释里标注对应编号）
 *   + 实现契约 `/tmp/cch/r62/contract.md` §3。
 *
 * ⚠️ **本轮钉死的三处口径歧义**（规格自己要求「写死」）：
 *   ① **金额一律用整数「分」**（B1.2）：`amountFen: 3850` = 38.50 元。
 *      → 解析与累加**全程整数运算**，**不碰浮点**（0.1 + 0.2 那类误差在账目里不可接受）。
 *   ② **分类固定 16 类**（B2.1 ~ B2.7）：**分类名不进 L1** → L1 只有 id + type。
 *      集外分类一律 `normalizeCategory()` 映射到兜底类并置 `mapped = true`（B2.7）。
 *   ③ **占比合计必须 = 100.0%**（F-05-AC-03）：百分比按**整数「十分位」**算，
 *      四舍五入造成的尾差由**最大项**吸收 → 各项相加恰好 100.0（不是 99.9 也不是 100.1）。
 *
 * ⚠️ **两个函数的返回形状（与契约逐字一致，页面层照此调用）**：
 *   - `makeEntry(...)` → **直接返回账目对象**（契约 §3.3：「-> entry」），
 *     **不是** `{ok, entry}` 包装 → 校验请先用 `validateEntry()` / `parseAmount()` / `validateDate()`。
 *     账目本身不合法时返回 `null`（**不返回半条脏账目**，也不抛异常）。
 *   - `editEntry(entry, patch)` → **直接返回新账目对象**；`source` 保留、`edited` 置真、
 *     `id` / `createdAt` 不变（B5.3）。patch 里**不合法**的字段**保留原值**（不写脏值）。
 */
"use strict";

/* ==========================================================================
 * 0. 常量（全部 ASCII）
 * ========================================================================== */

/** 收支类型（B1.1：一笔记一笔，不可同时为两者）。 */
const LEDGER_TYPE_EXPENSE = "expense";
const LEDGER_TYPE_INCOME = "income";

/** 账目来源（B5.2 / §6.6 字段表）。 */
const LEDGER_SOURCE_MANUAL = "manual";
const LEDGER_SOURCE_VOICE = "voice";
const LEDGER_SOURCE_IMAGE = "image";

/** 金额下界（1 分 = 0.01 元）。 */
const LEDGER_MIN_FEN = 1;
/** 金额上界（999,999,999 分 = 9,999,999.99 元 · B1.3）。 */
const LEDGER_MAX_FEN = 999999999;

/** 备注长度上限（§6.6 字段表：≤ 50 字）。 */
const LEDGER_NOTE_MAX = 50;

/** 统计页排行榜只留前 5 类，其余进「其他（合并）」桶（F05-B5）。 */
const LEDGER_TOP_CATEGORIES = 5;

/** 近 6 个月趋势（F05-B6）。 */
const LEDGER_TREND_MONTHS = 6;

/**
 * 固定 16 类（**只有 id 与 type**；**名称走 i18n 的 `ledger.cat.<id>`** · §7.1）。
 * ⚠️ **顺序即选择器里的默认顺序**（F-02 分类选择器：最近使用置顶 → 其余按固定顺序）。
 * ⚠️ **兜底类固定在最后**（B2.4 / F-02：选分类时「其他支出 / 其他收入」不参与「最近使用」）。
 */
const LEDGER_CATEGORIES = [
  { id:"food",          type:"expense" },
  { id:"transport",     type:"expense" },
  { id:"shopping",      type:"expense" },
  { id:"daily",         type:"expense" },
  { id:"housing",       type:"expense" },
  { id:"medical",       type:"expense" },
  { id:"entertainment", type:"expense" },
  { id:"telecom",       type:"expense" },
  { id:"study",         type:"expense" },
  { id:"social",        type:"expense" },
  { id:"otherExpense",  type:"expense" },
  { id:"salary",        type:"income"  },
  { id:"bonus",         type:"income"  },
  { id:"parttime",      type:"income"  },
  { id:"invest",        type:"income"  },
  { id:"otherIncome",   type:"income"  }
];

/** 错误码（页面拿它去 i18n 取文案；**不在 L1 写中文** · 契约 §3.2）。 */
const LEDGER_ERR = {
  amountEmpty:    "amount_empty",     // 未输入金额
  amountFormat:   "amount_format",    // 非法字符 / 多个小数点 / 超过 2 位小数
  amountRange:    "amount_range",     // 越界（0.01 ~ 9,999,999.99）
  dateFuture:     "date_future",      // 不能记未来的账（B3.3）
  dateInvalid:    "date_invalid",     // 日期格式非法 / 不是真实日历日
  categoryInvalid:"category_invalid", // 分类不在固定集里
  noteTooLong:    "note_too_long",    // 备注超 50 字
  titleEmpty:     "title_empty"       // 内容为空
};

/** 账目 id 的自增序号（**同一毫秒内连建多条**也要各有各的 id → 用序号兜底）。 */
let ENTRY_SEQ = 0;

/* ==========================================================================
 * 1. 金额（解析 / 格式化 / 校验）—— 全程整数「分」（B1.2 ~ B1.4）
 * ========================================================================== */

/**
 * 解析用户输入的金额（B1.4：**只接受数字与至多一个小数点，最多 2 位小数**；
 * **非法字符不静默丢弃** → 直接报错）。
 *
 * ⚠️ **全程整数运算，不经过浮点**：
 *   `"38.5"` → 整数部分 38 × 100 + 小数部分 50 = **3850 分**（不是 `parseFloat("38.5") * 100`）。
 *   浮点那条路在 `"0.07"` 这类值上会给出 `7.000000000000001` → 账目金额出现零头。
 *
 * @param {string|number} str 用户输入
 * @returns {{ok:true, fen:number}|{ok:false, err:string}}
 *   - `""` / `null` → `amount_empty`
 *   - `"abc"` / `"1.2.3"` / `"38.555"` / `"-"` → `amount_format`
 *   - `"0"` → `amount_range`（0 元不是一笔账）
 *   - `"10000000"` → `amount_range`（超过 9,999,999.99）
 */
function parseAmount(str){
  if (str == null) return { ok:false, err:LEDGER_ERR.amountEmpty };
  if (typeof str === "number"){
    if (!isFinite(str)) return { ok:false, err:LEDGER_ERR.amountFormat };
    str = String(str);
  }
  // 只去掉空白（**不删任何非空白字符** → 非法字符照样判错）。
  const s = String(str).replace(/[\s　]/g, "");   // 全角空格（U+3000）也算空白
  if (!s) return { ok:false, err:LEDGER_ERR.amountEmpty };
  // 允许至多一个小数点；小数部分可为空（"38." 是刚打完的状态）。
  const m = /^(\d*)(?:\.(\d*))?$/.exec(s);
  if (!m) return { ok:false, err:LEDGER_ERR.amountFormat };
  const intRaw = m[1] || "";
  const frac = m[2] || "";
  if (!intRaw && !frac) return { ok:false, err:LEDGER_ERR.amountFormat };   // 光一个「.」
  if (frac.length > 2) return { ok:false, err:LEDGER_ERR.amountFormat };   // 「38.555」→ 3 位小数
  // 前导零先去掉（"00000038.5" 与 "38.5" 等价 → 不能因位数判它越界）。
  const intPart = intRaw.replace(/^0+(?=\d)/, "");
  // 上界是 9,999,999.99 元 → 整数部分最多 7 位；再长必然越界（**先判长度再取值**，避免精度问题）。
  if (intPart.length > 7) return { ok:false, err:LEDGER_ERR.amountRange };
  const yuan = intPart === "" ? 0 : parseInt(intPart, 10);
  // ⚠️ **小数必须补齐到 2 位再取**（"5" → "50"，不是 "500"）—— 否则 38.5 会算成 4300 分。
  const cent = frac === "" ? 0 : parseInt((frac + "00").slice(0, 2), 10);
  const fen = yuan * 100 + cent;
  if (fen < LEDGER_MIN_FEN) return { ok:false, err:LEDGER_ERR.amountRange };
  if (fen > LEDGER_MAX_FEN) return { ok:false, err:LEDGER_ERR.amountRange };
  return { ok:true, fen: fen };
}

/**
 * 整数分 → 展示字符串（**始终 2 位小数** · F-02-AC-03：`3850` → `"38.50"`，不是 `"38.5"`）。
 * ⚠️ **负数照常带负号**（结余可能为负）。
 */
function fenToYuanString(fen){
  const n = Number(fen);
  if (!isFinite(n)) return "0.00";
  const neg = n < 0;
  const abs = Math.round(Math.abs(n));
  const yuan = Math.floor(abs / 100);
  const cent = abs % 100;
  return (neg ? "-" : "") + String(yuan) + "." + (cent < 10 ? "0" : "") + String(cent);
}

/**
 * 整数分 → 展示字符串（**别名**，与 `fenToYuanString` 同一份实现 · 契约 §3.3）。
 * 页面层两个名字都能用，避免「到底是哪个」的分叉。
 */
function formatFen(fen){
  return fenToYuanString(fen);
}

/* ==========================================================================
 * 2. 分类（固定 16 类 · B2.1 ~ B2.7）
 * ========================================================================== */

/**
 * 某个收支类型下的分类 id 列表（**支出 11 个 / 收入 5 个**）。
 * ⚠️ **类型不认得时按「支出」处理**（与 `defaultCategoryId` 同一口径，不搞两套真相）。
 * @param {string} type `"expense"` / `"income"`
 * @returns {string[]}
 */
function categoriesFor(type){
  const t = (type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  return LEDGER_CATEGORIES.filter(function(c){ return c.type === t; }).map(function(c){ return c.id; });
}

/**
 * 某个 id 是不是该收支类型下的合法分类（B2.6：分类固定集、只读）。
 * @param {string} id 分类 id
 * @param {string} [type] 省略时 → 在全部 16 类里查
 * @returns {boolean}
 */
function isCategory(id, type){
  const s = (id == null) ? "" : String(id);
  if (!s) return false;
  if (type == null || type === ""){
    return LEDGER_CATEGORIES.some(function(c){ return c.id === s; });
  }
  const t = (type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  return LEDGER_CATEGORIES.some(function(c){ return c.id === s && c.type === t; });
}

/**
 * 该收支类型的兜底分类（B2.4：「其他支出」/「其他收入」）。
 * @param {string} type
 * @returns {string} `"otherExpense"` / `"otherIncome"`
 */
function defaultCategoryId(type){
  return (type === LEDGER_TYPE_INCOME) ? "otherIncome" : "otherExpense";
}

/**
 * 分类归一化（B2.7：**集外分类一律映射到兜底类并置 `mapped = true`**）。
 * ⚠️ **宁可落到「其他」，也不许写集外分类** —— 界面上不存在的分类 = 列表渲染成空白。
 * ⚠️ **收入类 id 用在支出上**（或反过来）也算集外 → 同样映射。
 * @param {string} id 模型 / 页面给的分类
 * @param {string} type
 * @returns {{id:string, mapped:boolean}}
 */
function normalizeCategory(id, type){
  const t = (type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  const s = (id == null) ? "" : String(id);
  if (s && isCategory(s, t)) return { id: s, mapped: false };
  return { id: defaultCategoryId(t), mapped: true };
}

/* ==========================================================================
 * 3. 日期（B3.x）
 * ========================================================================== */

/** 某年某月的天数（闰年判定：4 年一闰、百年不闰、四百年再闰）。 */
function daysInMonth(y, mo){
  const dim = [31, ((y % 4 === 0 && y % 100 !== 0) || y % 400 === 0) ? 29 : 28,
               31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  if (mo < 1 || mo > 12) return 0;
  return dim[mo - 1];
}

/**
 * 是否是真实存在的日历日（拒 2 月 30 日 / 4 月 31 日 / 非闰年 2 月 29 日 / `"2026-2-1"`）。
 * @param {string} iso `"YYYY-MM-DD"`
 * @returns {boolean}
 */
function isRealDate(iso){
  const s = (iso == null) ? "" : String(iso);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return false;
  const y = parseInt(s.slice(0, 4), 10);
  const mo = parseInt(s.slice(5, 7), 10);
  const d = parseInt(s.slice(8, 10), 10);
  if (mo < 1 || mo > 12) return false;
  if (y < 1000 || y > 9999) return false;
  return d >= 1 && d <= daysInMonth(y, mo);
}

/**
 * 校验记账日期（B3.1 默认今天 · B3.3 **不允许未来日期**）。
 * @param {string} iso `"YYYY-MM-DD"`
 * @param {string} todayISO 设备本地的「今天」
 * @returns {{ok:true, date:string}|{ok:false, err:string}}
 */
function validateDate(iso, todayISO){
  const s = (iso == null) ? "" : String(iso);
  if (!isRealDate(s)) return { ok:false, err:LEDGER_ERR.dateInvalid };
  if (todayISO && s > String(todayISO)) return { ok:false, err:LEDGER_ERR.dateFuture };
  return { ok:true, date: s };
}

/**
 * 设备本地日期 → `"YYYY-MM-DD"`（**用本地时区**，不是 UTC —— 跨零点时差一天是经典事故）。
 * @param {Date|number} [now] 缺省 = 当前时刻
 * @returns {string} 非法输入 → `""`
 */
function todayISO(now){
  let d;
  if (now instanceof Date) d = new Date(now.getTime());
  else if (now == null) d = new Date();
  else d = new Date(Number(now));
  if (!isFinite(d.getTime())) return "";
  const p = function(n){ return (n < 10 ? "0" + n : String(n)); };
  return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
}

/**
 * `"YYYY-MM-DD"` → `"YYYY-MM"`（月键；非法日期 → `""`）。
 */
function monthKey(iso){
  const s = (iso == null) ? "" : String(iso);
  if (!isRealDate(s)) return "";
  return s.slice(0, 7);
}

/**
 * 加减月份（**月末对齐**：`2026-01-31` + 1 月 → `2026-02-28`；闰年 → `2024-02-29`）。
 * @param {string} iso `"YYYY-MM-DD"`
 * @param {number} n 月数（可负）
 * @returns {string} 非法日期 → `""`
 */
function addMonthsISO(iso, n){
  const s = (iso == null) ? "" : String(iso);
  if (!isRealDate(s)) return "";
  const y = parseInt(s.slice(0, 4), 10);
  const mo = parseInt(s.slice(5, 7), 10);
  const d = parseInt(s.slice(8, 10), 10);
  const step = Number(n);
  if (!isFinite(step)) return "";
  const total = y * 12 + (mo - 1) + Math.trunc(step);
  const ny = Math.floor(total / 12);
  const nm = ((total % 12) + 12) % 12 + 1;
  const dim = daysInMonth(ny, nm);
  const nd = (d > dim) ? dim : d;
  const p = function(x){ return (x < 10 ? "0" + x : String(x)); };
  return ny + "-" + p(nm) + "-" + p(nd);
}

/* ==========================================================================
 * 4. 账目：构造 / 编辑（§6.6 字段表 · B5.1 ~ B5.3）
 * ========================================================================== */

/** 把任意输入规整成**整数分**（不合法的 → `null`）。 */
function toIntFen(v){
  if (typeof v !== "number" && (typeof v !== "string" || !v.trim())) return null;
  const n = Number(v);
  return Number.isSafeInteger(n) && n >= LEDGER_MIN_FEN && n <= LEDGER_MAX_FEN ? n : null;
}

/**
 * 校验一条账目的入参（**页面在保存前调它** → 拿到错误码去 i18n 取文案）。
 * @param {Object} p 同 `makeEntry` 的入参
 * @param {string} [todayISO] 给了就顺带查未来日期（B3.3）
 * @returns {{ok:true}|{ok:false, err:string}}
 */
function validateEntry(p, todayISO){
  const o = p || {};
  const type = (o.type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  const fen = toIntFen(o.amountFen);
  if (fen == null || fen < LEDGER_MIN_FEN || fen > LEDGER_MAX_FEN) return { ok:false, err:LEDGER_ERR.amountRange };
  const date = (o.date == null) ? "" : String(o.date);
  const dv = validateDate(date, todayISO);
  if (!dv.ok) return { ok:false, err:dv.err };
  const note = (o.note == null) ? "" : String(o.note);
  if (note.length > LEDGER_NOTE_MAX) return { ok:false, err:LEDGER_ERR.noteTooLong };
  if (o.categoryId != null && String(o.categoryId) !== "" && !isCategory(String(o.categoryId), type)){
    // ⚠️ **集外分类不静默放过**（B2.7）→ 页面要么改用 `normalizeCategory` 兜底，要么报这个码。
    return { ok:false, err:LEDGER_ERR.categoryInvalid };
  }
  return { ok:true };
}

/** 模块允许可靠数字字符串与待校正日期；总览仍使用严格持久记录资格。 */
function isReadableEntry(entry){
  return !!entry && typeof entry === "object" && !Array.isArray(entry)
    && typeof entry.id === "string" && !!entry.id.trim()
    && (entry.type === LEDGER_TYPE_EXPENSE || entry.type === LEDGER_TYPE_INCOME)
    && Number.isSafeInteger(entry.createdAt) && entry.createdAt >= 0
    && toIntFen(entry.amountFen) !== null;
}

function isReadableEntries(entries){
  if (!Array.isArray(entries)) return false;
  const ids = new Set();
  return entries.every(function(entry){
    if (!isReadableEntry(entry) || ids.has(entry.id)) return false;
    ids.add(entry.id);
    return true;
  });
}

/** 持久记录的聚合字段必须原本合法，不对坏金额取整、转型或补零。 */
function isValidSummaryEntry(entry){
  return !!entry && typeof entry === "object" && !Array.isArray(entry)
    && typeof entry.id === "string" && !!entry.id.trim()
    && (entry.type === LEDGER_TYPE_EXPENSE || entry.type === LEDGER_TYPE_INCOME)
    && typeof entry.date === "string" && validateDate(entry.date).ok
    && Number.isSafeInteger(entry.amountFen)
    && entry.amountFen >= LEDGER_MIN_FEN && entry.amountFen <= LEDGER_MAX_FEN;
}

/**
 * 构造一条账目（§6.6 字段表 · 字段名逐字照抄）。
 *
 * ⚠️ **返回形状**：**直接返回账目对象**（契约 §3.3：「-> entry」），**不是** `{ok, entry}`。
 *   入参不合法（金额越界 / 日期不是真实日历日 / 备注超长）→ 返回 `null`（**不落脏账目**）。
 *
 * @param {Object} p
 * @param {string} [p.type] `"expense"`（默认） / `"income"`
 * @param {number} p.amountFen 整数分
 * @param {string} p.categoryId 分类 id（集外 → 自动映射到兜底类）
 * @param {string} p.date `"YYYY-MM-DD"`
 * @param {string} [p.note] ≤ 50 字
 * @param {string} [p.source] 缺省 `"manual"`（B5.2）
 * @param {string} [p.rawText] 语音 / 识图原文（**仅本机、不上报**）
 * @param {number} [p.now] 毫秒时间戳（缺省 = 当前时刻）→ `createdAt`
 * @param {string} [p.id] 缺省自动生成
 * @returns {Object|null}
 */
function makeEntry(p){
  const o = p || {};
  const type = (o.type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  const fen = toIntFen(o.amountFen);
  if (fen == null || fen < LEDGER_MIN_FEN || fen > LEDGER_MAX_FEN) return null;
  const date = (o.date == null) ? "" : String(o.date);
  if (!isRealDate(date)) return null;
  const note = (o.note == null) ? "" : String(o.note);
  if (note.length > LEDGER_NOTE_MAX) return null;
  const cat = normalizeCategory(o.categoryId, type);
  const source = (o.source === LEDGER_SOURCE_VOICE || o.source === LEDGER_SOURCE_IMAGE)
    ? o.source : LEDGER_SOURCE_MANUAL;
  const now = (o.now == null) ? Date.now() : Number(o.now);
  const createdAt = isFinite(now) ? now : Date.now();
  const id = (o.id != null && String(o.id) !== "") ? String(o.id) : ("led_" + createdAt + "_" + (++ENTRY_SEQ));
  return {
    id: id,
    type: type,
    amountFen: fen,
    categoryId: cat.id,
    date: date,
    note: note,
    source: source,
    edited: false,
    rawText: (o.rawText == null) ? "" : String(o.rawText),
    createdAt: createdAt
  };
}

/**
 * 编辑一条账目（B5.3：**`source` 保留、`edited` 置真**；**不改 `id` / `createdAt`**）。
 *
 * ⚠️ **返回形状**：**直接返回新账目对象**（契约 §3.3：「-> 新 entry」）。
 *   patch 里**不合法**的字段（金额越界 / 日期不是真实日历日 / 备注超长）→ **保留原值**
 *   （宁可不改，也不写脏值）；页面应先用 `validateEntry()` 把错误提示给用户。
 *
 * @param {Object} entry 原账目
 * @param {Object} patch 待改字段（`type` / `amountFen` / `categoryId` / `date` / `note`）
 * @returns {Object} 新账目
 */
function editEntry(entry, patch){
  const src = entry || {};
  const p = patch || {};
  const out = Object.assign({}, src);
  const type = (p.type === LEDGER_TYPE_INCOME || p.type === LEDGER_TYPE_EXPENSE)
    ? p.type : (src.type || LEDGER_TYPE_EXPENSE);
  out.type = type;
  if (p.amountFen != null){
    const fen = toIntFen(p.amountFen);
    if (fen != null && fen >= LEDGER_MIN_FEN && fen <= LEDGER_MAX_FEN) out.amountFen = fen;
  }
  if (p.categoryId != null){
    out.categoryId = normalizeCategory(p.categoryId, type).id;
  }
  if (p.date != null){
    const d = String(p.date);
    if (isRealDate(d)) out.date = d;
  }
  if (p.note != null){
    const n = String(p.note);
    if (n.length <= LEDGER_NOTE_MAX) out.note = n;
  }
  out.id = src.id;                    // 不改 id
  out.createdAt = src.createdAt;      // 不改创建时间（B5.1：只增不改历史）
  out.source = src.source;            // **来源保留**（B5.3）
  out.edited = true;                  // 编辑标记
  return out;
}

/* ==========================================================================
 * 5. 排序与分组（F01-B3 / F01-B4 · B5.1）
 * ========================================================================== */

/**
 * 列表排序（F01-B3：**日期倒序**；**同一天内按创建时间倒序**）。
 * @param {Array} entries
 * @returns {Array} 新数组（不改原数组）
 */
function entryListOrder(entries){
  return (entries || []).slice().sort(function(a, b){
    const da = String((a && a.date) || "");
    const db = String((b && b.date) || "");
    if (da !== db) return da < db ? 1 : -1;                 // 日期降序
    const ta = Number((a && a.createdAt) || 0);
    const tb = Number((b && b.createdAt) || 0);
    if (ta !== tb) return tb - ta;                           // 同日：新的在前
    const ia = String((a && a.id) || "");
    const ib = String((b && b.id) || "");
    if (ia === ib) return 0;
    return ia < ib ? 1 : -1;                                 // 兜底：保证顺序稳定
  });
}

/**
 * 按日期分组（F01-B4：组头显示当日支出合计与笔数）。
 * ⚠️ **只含当月由调用方过滤**（契约 §3.3）→ 本函数对传入的**全部**账目分组。
 * ⚠️ **分组顺序 = 日期倒序** → 今天自然在最上（F-01-AC-03）。
 *
 * @param {Array} entries
 * @param {string} todayISO 设备本地的「今天」（用来算「今天 / 昨天」的组标签 `key`）
 * @returns {Array<{date:string, key:string, items:Array, expenseFen:number, count:number}>}
 *   `key` ∈ `today` / `yesterday` / `date` / `dateWithYear`（跨年的组必须带年份）。
 */
function groupByDate(entries, todayISO){
  const byDate = {};
  (entries || []).forEach(function(e){
    const d = String((e && e.date) || "");
    if (!byDate[d]) byDate[d] = [];
    byDate[d].push(e);
  });
  const today = String(todayISO || "");
  const yesterday = (function(){
    if (!today || !isRealDate(today)) return "";
    const d = new Date(today + "T00:00:00");
    if (!isFinite(d.getTime())) return "";
    d.setDate(d.getDate() - 1);
    const p = function(n){ return (n < 10 ? "0" + n : String(n)); };
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
  })();
  const thisYear = today ? today.slice(0, 4) : "";
  return Object.keys(byDate).sort().reverse().map(function(date){
    const items = entryListOrder(byDate[date]);
    let expenseFen = 0;
    items.forEach(function(e){
      if (e && e.type === LEDGER_TYPE_EXPENSE) expenseFen += Number(e.amountFen);
    });
    let key = "date";
    if (date && date === today) key = "today";
    else if (date && date === yesterday) key = "yesterday";
    else if (thisYear && date.slice(0, 4) !== thisYear) key = "dateWithYear";
    return { date: date, key: key, items: items, expenseFen: expenseFen, count: items.length };
  });
}

/**
 * 某个月的账目（首页 / 统计页都按月取数 · F01-B1）。
 * @param {Array} entries
 * @param {string} mKey `"YYYY-MM"`
 * @returns {Array}
 */
function monthEntries(entries, mKey){
  const k = (mKey == null) ? "" : String(mKey);
  if (!/^\d{4}-\d{2}$/.test(k)) return [];
  return (entries || []).filter(function(e){
    return !!e && monthKey(e.date) === k;
  });
}

/**
 * 月度汇总（B1.5：**结余 = 收入合计 − 支出合计**）。
 * ⚠️ **汇总永远从账目列表现算**（F01-B2 / F05-B1：与首页汇总卡同源同口径，不缓存）。
 * @param {Array} entries
 * @param {string} mKey `"YYYY-MM"`
 * @returns {{expenseFen:number, incomeFen:number, balanceFen:number, count:number}}
 */
function monthSummary(entries, mKey){
  const list = monthEntries(entries, mKey);
  let expenseFen = 0;
  let incomeFen = 0;
  list.forEach(function(e){
    const v = Number(e.amountFen);
    if (e && e.type === LEDGER_TYPE_INCOME) incomeFen += v;
    else expenseFen += v;
  });
  return {
    expenseFen: expenseFen,
    incomeFen: incomeFen,
    balanceFen: incomeFen - expenseFen,
    count: list.length
  };
}

/**
 * 某一天的汇总（**今日记账卡用** · project prd §5.9 F9.3 · T-project-003）。
 * ⚠️ **归属按业务日期 `date`**（不是 `createdAt`）→ 零点前后记的账**算在它记的那天**。
 * ⚠️ **整数分累加**（`amountFen`）→ 不用浮点元累加（与 `monthSummary` 同口径）。
 * ⚠️ **收支分别累加**（不抵成一个净额）→ 支出与收入各自成列（F9.3「不抵扣为一个净额」）。
 * ⚠️ **笔数含收入与支出**（同一今日集合的记录总数）。
 * @param {Array} entries
 * @param {string} dateISO `"YYYY-MM-DD"`（设备本地日历日）
 * @returns {{expenseFen:number, incomeFen:number, count:number}}
 */
function daySummary(entries, dateISO){
  const d = String(dateISO || "");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) return { expenseFen: 0, incomeFen: 0, count: 0 };
  const list = (entries || []).filter(function(e){
    return String((e && e.date) || "").slice(0, 10) === d;
  });
  let expenseFen = 0;
  let incomeFen = 0;
  list.forEach(function(e){
    const v = Number(e.amountFen);
    if (e && e.type === LEDGER_TYPE_INCOME) incomeFen += v;
    else expenseFen += v;
  });
  return { expenseFen: expenseFen, incomeFen: incomeFen, count: list.length };
}

/* ==========================================================================
 * 6. 统计（F05-B3 ~ F05-B7）
 * ========================================================================== */

/**
 * 分类占比（F-05-AC-02 / AC-03）。
 *
 * ⚠️ **默认只统计支出**（F05-B3：占比默认看支出；收入占比是切换出来的）→
 *   第三个参数 `type` 省略时按 `"expense"` 算；要看收入占比就传 `"income"`。
 * ⚠️ **按金额降序**（F-05-AC-02）。
 * ⚠️ **百分比保留 1 位小数**（F05-B7），且**各项相加恰好 = 100.0**（F-05-AC-03）：
 *   内部按**整数「十分位」**算（四舍五入），尾差由**最大项**吸收。
 *
 * @param {Array} entries
 * @param {string} mKey `"YYYY-MM"`
 * @param {string} [type] `"expense"`（默认） / `"income"`
 * @returns {Array<{categoryId:string, amountFen:number, count:number, percent:number}>}
 */
function categoryShare(entries, mKey, type){
  const t = (type === LEDGER_TYPE_INCOME) ? LEDGER_TYPE_INCOME : LEDGER_TYPE_EXPENSE;
  const list = monthEntries(entries, mKey).filter(function(e){ return e && e.type === t; });
  const byCat = {};
  list.forEach(function(e){
    const id = String((e && e.categoryId) || "");
    if (!byCat[id]) byCat[id] = { categoryId: id, amountFen: 0, count: 0 };
    byCat[id].amountFen += Number(e.amountFen);
    byCat[id].count += 1;
  });
  const rows = Object.keys(byCat).map(function(k){ return byCat[k]; });
  rows.sort(function(a, b){
    if (b.amountFen !== a.amountFen) return b.amountFen - a.amountFen;   // 金额降序
    return a.categoryId < b.categoryId ? -1 : 1;                            // 同额按 id 排序（顺序稳定）
  });
  let total = 0;
  rows.forEach(function(r){ total += r.amountFen; });
  if (!total) return [];
  // 百分比：整数「十分位」→ 舍入误差只可能落在最后一位，尾差由最大项吸收 → 合计恰好 100.0。
  const tenths = rows.map(function(r){ return Math.round(r.amountFen * 1000 / total); });
  let sum = 0;
  tenths.forEach(function(t2){ sum += t2; });
  let maxIdx = 0;
  for (let i = 1; i < rows.length; i++){
    if (rows[i].amountFen > rows[maxIdx].amountFen) maxIdx = i;
  }
  tenths[maxIdx] += 1000 - sum;
  rows.forEach(function(r, i){ r.percent = tenths[i] / 10; });
  return rows;
}

/**
 * Top 5 + 「其他（合并 N 类）」桶（F05-B5 / F-05-AC-14 / AC-15）。
 *
 * ⚠️ **合并桶是「图表分组」，不是分类**：不可下钻、**不得**与兜底分类「其他支出」同名同色
 *   （页面用 `merged.kind === "merged"` 区分，渲染文案走 i18n 的独立键）。
 * ⚠️ **「其他支出」参与占比**（F05-B4：它是 16 类里的真实分类，可下钻）。
 * ⚠️ **`names` 里放的是分类 id**（L1 零中文 → 没有中文名）→ 页面用命名空间的 `cat[id]` 取名；
 *   同值的 `categoryIds` 一并给出，避免误用。
 *
 * @param {Array} shares `categoryShare()` 的结果（已按金额降序）
 * @returns {{top:Array, merged:{amountFen:number, count:number, percent:number, names:string[], categoryIds:string[], kind:string}}}
 */
function mergeCategoryShare(shares){
  const list = (shares || []).slice();
  const top = list.slice(0, LEDGER_TOP_CATEGORIES);
  const rest = list.slice(LEDGER_TOP_CATEGORIES);
  const merged = {
    amountFen: 0,
    count: 0,
    percent: 0,
    names: [],
    categoryIds: [],
    kind: "merged"
  };
  rest.forEach(function(r){
    merged.amountFen += Number(r.amountFen) || 0;
    merged.count += Number(r.count) || 0;
    merged.percent = Math.round((merged.percent + (Number(r.percent) || 0)) * 10) / 10;
    const id = String(r.categoryId || "");
    merged.names.push(id);
    merged.categoryIds.push(id);
  });
  return { top: top, merged: merged };
}

/**
 * 近 6 个月趋势（F05-B6：**含当前月**，按时间升序；**无数据月 = 0**）。
 * @param {Array} entries
 * @param {string} todayISO 设备本地的「今天」
 * @returns {Array<{monthKey:string, expenseFen:number, incomeFen:number}>}
 */
function trendMonths(entries, todayISO){
  const today = String(todayISO || "");
  if (!today || !isRealDate(today)) return [];
  const cur = parseInt(today.slice(0, 4), 10) * 12 + parseInt(today.slice(5, 7), 10) - 1;
  const list = entries || [];
  const out = [];
  for (let i = LEDGER_TREND_MONTHS - 1; i >= 0; i--){
    const total = cur - i;
    const y = Math.floor(total / 12);
    const m = ((total % 12) + 12) % 12 + 1;
    const key = y + "-" + (m < 10 ? "0" : "") + m;
    let expenseFen = 0;
    let incomeFen = 0;
    list.forEach(function(e){
      if (!e) return;
      if (monthKey(e.date) !== key) return;
      const v = Number(e.amountFen);
      if (e.type === LEDGER_TYPE_INCOME) incomeFen += v;
      else expenseFen += v;
    });
    out.push({ monthKey: key, expenseFen: expenseFen, incomeFen: incomeFen });
  }
  return out;
}

/* ==========================================================================
 * 选图失败分类（F-04 异常表 · LP-02 · D-165）
 * ========================================================================== */

/** 用户自己取消选图。 */
const LEDGER_PICK_FAIL_CANCEL = "cancel";
/** 相册 / 相机权限被拒（含系统级权限关闭）。 */
const LEDGER_PICK_FAIL_DENIED = "denied";
/** 其余失败（系统错误、存储不足等）。 */
const LEDGER_PICK_FAIL_OTHER = "other";

/**
 * 把 `wx.chooseMedia` 的 fail 回调归成三类，页面按类给不同提示：
 *   - `cancel` → 什么都不做（用户自己点了取消，不打扰）；
 *   - `denied` → 提示「需要相册权限」+「去设置」，**手填仍可用**（F-04 异常表）；
 *   - `other`  → 给一句可读原因，提示重试。
 * ⚠️ 只看 `errMsg` 关键词；**拿不到 errMsg 时按 cancel 处理**（保持原有的静默行为，不误报）。
 * ⚠️ 先判 cancel 再判权限：「fail cancel」里没有权限关键词，但反过来的顺序更不易误伤。
 *
 * @param {{errMsg?:string}} [err]
 * @returns {"cancel"|"denied"|"other"}
 */
function classifyPickFail(err){
  const msg = (err && typeof err.errMsg === "string") ? err.errMsg.toLowerCase() : "";
  if (!msg || /cancel/.test(msg)) return LEDGER_PICK_FAIL_CANCEL;
  if (/auth|permission|privacy|deny|denied|scope/.test(msg)) return LEDGER_PICK_FAIL_DENIED;
  return LEDGER_PICK_FAIL_OTHER;
}

module.exports = {
  // 常量
  LEDGER_TYPE_EXPENSE: LEDGER_TYPE_EXPENSE,
  LEDGER_TYPE_INCOME: LEDGER_TYPE_INCOME,
  LEDGER_SOURCE_MANUAL: LEDGER_SOURCE_MANUAL,
  LEDGER_SOURCE_VOICE: LEDGER_SOURCE_VOICE,
  LEDGER_SOURCE_IMAGE: LEDGER_SOURCE_IMAGE,
  LEDGER_MIN_FEN: LEDGER_MIN_FEN,
  LEDGER_MAX_FEN: LEDGER_MAX_FEN,
  LEDGER_NOTE_MAX: LEDGER_NOTE_MAX,
  LEDGER_TOP_CATEGORIES: LEDGER_TOP_CATEGORIES,
  LEDGER_TREND_MONTHS: LEDGER_TREND_MONTHS,
  LEDGER_CATEGORIES: LEDGER_CATEGORIES,
  LEDGER_ERR: LEDGER_ERR,
  // 金额
  parseAmount: parseAmount,
  formatFen: formatFen,
  fenToYuanString: fenToYuanString,
  // 分类
  categoriesFor: categoriesFor,
  isCategory: isCategory,
  defaultCategoryId: defaultCategoryId,
  normalizeCategory: normalizeCategory,
  // 日期
  isRealDate: isRealDate,
  validateDate: validateDate,
  todayISO: todayISO,
  monthKey: monthKey,
  addMonthsISO: addMonthsISO,
  // 账目
  validateEntry: validateEntry,
  isValidSummaryEntry: isValidSummaryEntry,
  isReadableEntry: isReadableEntry,
  isReadableEntries: isReadableEntries,
  makeEntry: makeEntry,
  editEntry: editEntry,
  // 列表与统计
  entryListOrder: entryListOrder,
  groupByDate: groupByDate,
  monthEntries: monthEntries,
  monthSummary: monthSummary,
  daySummary: daySummary,
  categoryShare: categoryShare,
  mergeCategoryShare: mergeCategoryShare,
  trendMonths: trendMonths,
  // 选图失败分类（LP-02）
  LEDGER_PICK_FAIL_CANCEL: LEDGER_PICK_FAIL_CANCEL,
  LEDGER_PICK_FAIL_DENIED: LEDGER_PICK_FAIL_DENIED,
  LEDGER_PICK_FAIL_OTHER: LEDGER_PICK_FAIL_OTHER,
  classifyPickFail: classifyPickFail
};
