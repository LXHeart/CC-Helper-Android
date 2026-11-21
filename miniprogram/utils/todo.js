/**
 * 待办（todo）—— L1 纯逻辑层（`utils/todo.js`）
 * ============================================================================
 * **零中文 / 零宿主 API**（可裸 `require`）：
 *   - 所有**字符串字面量**全 ASCII（`tools/minicheck.js` 的 A5 断言会剥注释后扫中文字面量）；
 *     用户可见文案一律在 `miniprogram/i18n/todo-data.js`。
 *   - 本文件**不碰** `wx.*`、不碰存储、不碰页面 —— 只有纯函数与常量。
 *
 * ⚠️ **为什么单独一个文件，不并进 `utils/core.js`**：
 *   A2 断言钉死 `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
 *   → 动 L1 就要连老原型一起动 → 冲突。故本模块**自成模块**（与 `utils/weight.js` 同构）。
 *
 * ⚠️ **规格来源**：`docs/requirements/todo/prd.md` + `requirements/F-0*.md`
 *   + `docs/requirements/todo/tools/date-assert.js`（**日期算法的回归真相**）。
 *   注释里逐条标注对应编号，便于日后规格改动时**逐条对账**。
 *
 * ⚠️ **日期算法是最容易出错的一处**，三条硬要求：
 *   ① **月末对齐**：目标月没有对应日 → 取该月最后一天（1-31 → 2-28/29）；
 *      但**对齐只发生在目标月这一次**（见 ②）。
 *   ② **逾期顺延必须「始终基于原到期日」推算**：
 *      候选日 = `原到期日 + k × 周期`（k = 1, 2, 3…），**每次都从原到期日重算**；
 *      若在上一步的**对齐结果**上继续推进 → 1 月 31 日的月度任务日号会**永久漂移成 28 号**
 *      （F-05-AC-11 / date-assert 的「逾期不漂移」用例）。
 *   ③ **一次完成只生成一条**：下一条 = **今天（含）之后最近的**那一次，
 *      **不补齐所有漏掉的周期**（F-05-AC-03：逾期 3 周的每周任务 → 只生成 1 条）。
 *
 * ⚠️ **本文件与「记账」模块零重叠**：待办**不存金额、不存分类**（PRD §1.4 / A-01）。
 */
"use strict";

/* ==========================================================================
 * 0. 常量（全部 ASCII）
 * ========================================================================== */

/** 重复规则：不重复（**用空串表示「没有」**，契约 §5.1 写死）。 */
const TODO_REPEAT_NONE = "";
const TODO_REPEAT_DAILY = "daily";
const TODO_REPEAT_WEEKLY = "weekly";
const TODO_REPEAT_MONTHLY = "monthly";
const TODO_REPEAT_YEARLY = "yearly";

/** 重复规则四档（A-04 / PRD §9.3 反馈 3：**每年**是第四档）。 */
const TODO_REPEATS = ["daily", "weekly", "monthly", "yearly"];

/** 来源标记（**列表不展示**，只在详情页可见 · F-02-AC-11 / F-02-AC-12）。 */
const TODO_SOURCE_MANUAL = "manual";
const TODO_SOURCE_VOICE = "voice";
const TODO_SOURCE_REPEAT = "repeat";

/** 标题上限（契约 §5.1：50 字）。 */
const TODO_TITLE_MAX = 50;
/** 备注上限（契约 §5.1：200 字）。 */
const TODO_NOTE_MAX = 200;
/** 已完成只保留最近 7 天（A-05）。 */
const TODO_DONE_KEEP_DAYS = 7;
/** 撤销窗口 5 秒（F-03-AC-02 / F-03-AC-03）。 */
const TODO_UNDO_MS = 5000;

/** 本地存储与导出的结构版本（契约 §2.2：`{ version, tasks, updatedAt }`）。 */
const TODO_SCHEMA_VERSION = 1;

/**
 * 错误码（页面拿它去 i18n 取文案；**不在这里写中文**）。
 * ⚠️ 键名**逐字照抄**契约 §5.2。
 */
const TODO_ERR = {
  titleEmpty: "title_empty",        // 标题为空（F-01-AC-04）
  titleTooLong: "title_too_long",    // 标题超长
  repeatNeedDue: "repeat_need_due",  // 选了重复但没设到期日（F-01-AC-05 / F-05-AC-06）
  dateInvalid: "date_invalid"        // 到期日不是真实日历日
};

/** 抽取 / 兜底结果的「留空原因」码（**不是** TODO_ERR，是解释用的备注）。 */
const TODO_REASON = {
  titleEmpty: "title_empty",        // 没抽到要做的事
  titleTooLong: "title_too_long",    // 抽到的标题超长（已裁剪）
  dateInvalid: "date_invalid",      // 日期非法 → 留空
  dateUnresolved: "date_unresolved",// 相对日期**认不出** → 留空（绝不猜）
  repeatInvalid: "repeat_invalid",  // 重复规则不在四档内 → 留空
  noteTooLong: "note_too_long",     // 备注超长（已裁剪）
  parseFailed: "parse_failed"       // 模型返回的不是可解析的 JSON
};

/* ==========================================================================
 * 1. 日期工具（设备本地 · 纯函数）
 * ========================================================================== */

const MS_PER_DAY = 86400000;

/**
 * 解析 "YYYY-MM-DD" 的三段数字（**不做日历合法性判断**）。
 * @returns {{y:number,m:number,d:number}|null}
 */
function parseISOParts(iso){
  if (typeof iso !== "string") return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!m) return null;
  return { y: +m[1], m: +m[2], d: +m[3] };
}

/**
 * 某年某月的天数（**闰年规则**：能被 4 整除且（不被 100 整除**或**能被 400 整除））。
 * @param {number} y 年
 * @param {number} m 月（1-12）
 */
function daysInMonth(y, m){
  if (m === 2){
    const leap = (y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0);
    return leap ? 29 : 28;
  }
  return [31,28,31,30,31,30,31,31,30,31,30,31][m - 1] || 0;
}

/** 三段数字 → "YYYY-MM-DD"。 */
function fmtISO(y, m, d){
  return String(y) + "-" + (m < 10 ? "0" : "") + m + "-" + (d < 10 ? "0" : "") + d;
}

/**
 * "YYYY-MM-DD" 是否是**真实日历日**（2026-02-30 → false）。
 * @param {string} iso
 */
function isRealDate(iso){
  const p = parseISOParts(iso);
  if (!p) return false;
  if (p.m < 1 || p.m > 12) return false;
  if (p.d < 1) return false;
  return p.d <= daysInMonth(p.y, p.m);
}

/**
 * 任意时间输入 → Date（**设备本地**）。
 * ⚠️ 裸日期串 "YYYY-MM-DD" 按**本地**解析（不是 UTC）——
 *    否则 UTC+8 以外时区会差一天。
 * @param {Date|number|string} now
 * @returns {Date|null}
 */
function toDate(now){
  if (now instanceof Date) return isNaN(now.getTime()) ? null : now;
  if (typeof now === "number" && isFinite(now)) return new Date(now);
  if (typeof now === "string" && now){
    const p = parseISOParts(now);
    if (p) return new Date(p.y, p.m - 1, p.d);
    const d = new Date(now);
    return isNaN(d.getTime()) ? null : d;
  }
  return null;
}

/**
 * 设备本地日期 → "YYYY-MM-DD"（**今天以设备本地日期为准** · F-02 §关键业务规则）。
 * @param {Date|number|string} [now] 缺省取当前时间
 * @returns {string} 非法输入 → ""
 */
function todayISO(now){
  const d = toDate(now == null ? Date.now() : now);
  if (!d) return "";
  return fmtISO(d.getFullYear(), d.getMonth() + 1, d.getDate());
}

/**
 * 任意时间输入 → ISO 时间戳串（"2026-10-25T08:00:00.000Z"）。
 * @param {Date|number|string} v
 * @returns {string} 非法输入 → ""
 */
function toTimestamp(v){
  const d = toDate(v);
  return d ? d.toISOString() : "";
}

/**
 * 任意时间输入 → 毫秒数（无法解析 → 0）。
 * @param {Date|number|string} v
 */
function toMillis(v){
  const d = toDate(v);
  return d ? d.getTime() : 0;
}

/**
 * 日期加减天（**按 UTC 日历算**，不受夏令时影响）。
 * @param {string} iso "YYYY-MM-DD"
 * @param {number} n 天数（可负）
 * @returns {string} 非法输入 → ""
 */
function addDaysISO(iso, n){
  const p = parseISOParts(iso);
  if (!p) return "";
  const dt = new Date(0);
  dt.setUTCFullYear(p.y, p.m - 1, p.d);
  dt.setUTCHours(0, 0, 0, 0);
  dt.setUTCDate(dt.getUTCDate() + n);
  return fmtISO(dt.getUTCFullYear(), dt.getUTCMonth() + 1, dt.getUTCDate());
}

/**
 * 日期加减月（**月末对齐**：目标月没有对应日 → 取该月最后一天）。
 * ⚠️ **日号永远取自原日期**（`p.d`），**不是**上一步的对齐结果 → 日号不漂移。
 * @param {string} iso "YYYY-MM-DD"
 * @param {number} n 月数（可负）
 * @returns {string} 非法输入 → ""
 */
function addMonthsISO(iso, n){
  const p = parseISOParts(iso);
  if (!p) return "";
  const total = p.y * 12 + (p.m - 1) + n;
  const y = Math.floor(total / 12);
  const m = total - y * 12 + 1;
  const d = Math.min(p.d, daysInMonth(y, m));
  return fmtISO(y, m, d);
}

/** 两个 "YYYY-MM-DD" 相差几天（b - a）。 */
function dayDiffISO(a, b){
  const pa = parseISOParts(a);
  const pb = parseISOParts(b);
  if (!pa || !pb) return 0;
  const ta = Date.UTC(pa.y, pa.m - 1, pa.d);
  const tb = Date.UTC(pb.y, pb.m - 1, pb.d);
  return Math.round((tb - ta) / MS_PER_DAY);
}

/**
 * 时间戳 → **本地日期** "YYYY-MM-DD"（已完成窗口按本地自然日算）。
 * @param {Date|number|string} v
 */
function localDateOf(v){
  const d = toDate(v);
  if (!d) return "";
  return fmtISO(d.getFullYear(), d.getMonth() + 1, d.getDate());
}

/* ==========================================================================
 * 2. 归一化（枚举 / 字段）
 * ========================================================================== */

/**
 * 重复规则归一化（**集外 → 不重复**；"none" 与 "" 同义 —— 存储层两种写法都见过）。
 * @param {*} r
 * @returns {string} "" | "daily" | "weekly" | "monthly" | "yearly"
 */
function normalizeRepeat(r){
  if (r == null) return TODO_REPEAT_NONE;
  const s = String(r).trim().toLowerCase();
  if (!s || s === "none") return TODO_REPEAT_NONE;
  return TODO_REPEATS.indexOf(s) >= 0 ? s : TODO_REPEAT_NONE;
}

/**
 * 来源归一化（**集外 → 手动**）。
 * @param {*} s
 */
function normalizeSource(s){
  const v = s == null ? "" : String(s).trim().toLowerCase();
  if (v === TODO_SOURCE_VOICE || v === TODO_SOURCE_REPEAT) return v;
  return TODO_SOURCE_MANUAL;
}

/** 去首尾空白 + 折叠内部连续空白。 */
function tidyText(s){
  if (s == null) return "";
  return String(s).replace(/\s+/g, " ").trim();
}

/** 裁剪到上限（**按字符数**，中文一字一字符）。 */
function clip(s, max){
  const v = String(s == null ? "" : s);
  return v.length > max ? v.slice(0, max) : v;
}

/**
 * 重复规则 → i18n 键后缀（**空串 = 不重复**）。
 * @param {string} repeat
 * @returns {string} "" | "daily" | "weekly" | "monthly" | "yearly"
 */
function repeatLabelKey(repeat){
  return normalizeRepeat(repeat);
}

/* ==========================================================================
 * 3. 建条目 / 改条目 / 校验
 * ========================================================================== */

/** 同毫秒内建多条也不会撞号的自增序号（**只影响 id**）。 */
let SEQ = 0;

/**
 * 校验录入 / 编辑输入（**页面拿它去 i18n 取文案** → 本层只给错误码，不给中文）。
 * ⚠️ 检查顺序固定：标题空 → 标题超长 → 到期日非法 → 重复缺到期日。
 * @param {{title?:string, dueISO?:string, repeat?:string, note?:string}} input
 * @returns {{ok:boolean, err?:string}}
 */
function validateTask(input){
  const o = input || {};
  const title = tidyText(o.title);
  if (!title) return { ok: false, err: TODO_ERR.titleEmpty };
  if (title.length > TODO_TITLE_MAX) return { ok: false, err: TODO_ERR.titleTooLong };
  const dueISO = o.dueISO == null || o.dueISO === "" ? "" : String(o.dueISO);
  if (dueISO && !isRealDate(dueISO)) return { ok: false, err: TODO_ERR.dateInvalid };
  const repeat = normalizeRepeat(o.repeat);
  if (repeat !== TODO_REPEAT_NONE && !dueISO) return { ok: false, err: TODO_ERR.repeatNeedDue };
  return { ok: true };
}

/**
 * 建一条待办（**不做校验**，校验用 `validateTask` —— 页面先校验、再建条目）。
 * ⚠️ **重复规则必须有到期日**才生效：没有到期日 → 重复规则被**清空**（不生效）。
 * @param {{title:string, dueISO?:string, repeat?:string, note?:string, source?:string, now?:*, id?:string, rawText?:string}} input
 * @returns {{id:string, title:string, dueISO:string, repeat:string, note:string, source:string, done:boolean, doneAt:(string|null), createdAt:string, rawText?:string}}
 */
function makeTask(input){
  const o = input || {};
  const title = clip(tidyText(o.title), TODO_TITLE_MAX);
  let dueISO = (o.dueISO == null || o.dueISO === "") ? "" : String(o.dueISO);
  if (!isRealDate(dueISO)) dueISO = "";
  const repeat = normalizeRepeat(o.repeat);
  const note = clip(tidyText(o.note), TODO_NOTE_MAX);
  const createdAt = toTimestamp(o.now);
  const task = {
    id: o.id ? String(o.id) : ("t" + (toMillis(o.now) || 0) + "n" + (SEQ++)),
    title: title,
    dueISO: dueISO,
    /** 重复规则**只在有到期日时生效** → 否则清空（重复缺到期日 = 规则不生效）。 */
    repeat: (repeat !== TODO_REPEAT_NONE && !dueISO) ? TODO_REPEAT_NONE : repeat,
    note: note,
    source: normalizeSource(o.source),
    done: false,
    doneAt: null,
    createdAt: createdAt
  };
  if (typeof o.rawText === "string" && o.rawText) task.rawText = o.rawText;
  return task;
}

/**
 * 改一条待办（**id / createdAt 不变**；未提及的字段保持原样）。
 * ⚠️ 改完照样走归一化：标题裁剪、非法重复清空、重复缺到期日 → 清空重复。
 * @param {object} task 原条目
 * @param {object} patch 要改的字段（title / note / dueISO / repeat / done / doneAt）
 */
function editTask(task, patch){
  const t = normTask(task) || {
    id: (task && task.id) ? String(task.id) : "",
    title: "", dueISO: "", repeat: TODO_REPEAT_NONE, note: "",
    source: TODO_SOURCE_MANUAL, done: false, doneAt: null, createdAt: ""
  };
  const p = patch || {};
  const next = {
    id: t.id,
    title: p.title === undefined ? t.title : clip(tidyText(p.title), TODO_TITLE_MAX),
    dueISO: p.dueISO === undefined ? t.dueISO : (isRealDate(p.dueISO) ? String(p.dueISO) : ""),
    repeat: p.repeat === undefined ? t.repeat : normalizeRepeat(p.repeat),
    note: p.note === undefined ? t.note : clip(tidyText(p.note), TODO_NOTE_MAX),
    source: t.source,
    done: p.done === undefined ? t.done : !!p.done,
    doneAt: p.doneAt === undefined ? t.doneAt : (p.doneAt ? toTimestamp(p.doneAt) : null),
    createdAt: t.createdAt
  };
  if (t.rawText) next.rawText = t.rawText;
  if (next.repeat !== TODO_REPEAT_NONE && !next.dueISO) next.repeat = TODO_REPEAT_NONE;
  return next;
}

/**
 * 单条归一化（**脏数据收敛**）。
 * @param {*} raw
 * @param {number} [seq] 生成兜底 id 时用的序号
 * @param {*} [now] 缺 createdAt 时用它兜底
 * @returns {object|null} 非法条目（不是对象 / 无标题）→ null
 */
function normTask(raw, seq, now){
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const title = clip(tidyText(raw.title), TODO_TITLE_MAX);
  if (!title) return null;
  let dueISO = (raw.dueISO == null || raw.dueISO === "") ? "" : String(raw.dueISO);
  if (!isRealDate(dueISO)) dueISO = "";
  const repeat = normalizeRepeat(raw.repeat);
  const done = raw.done === true;
  const createdAt = raw.createdAt ? toTimestamp(raw.createdAt) : toTimestamp(now);
  const task = {
    id: raw.id ? String(raw.id) : ("t_auto_" + String(seq || 0)),
    title: title,
    dueISO: dueISO,
    repeat: (repeat !== TODO_REPEAT_NONE && !dueISO) ? TODO_REPEAT_NONE : repeat,
    note: clip(tidyText(raw.note), TODO_NOTE_MAX),
    source: normalizeSource(raw.source),
    done: done,
    doneAt: done ? (raw.doneAt ? toTimestamp(raw.doneAt) : null) : null,
    createdAt: createdAt
  };
  if (typeof raw.rawText === "string" && raw.rawText) task.rawText = raw.rawText;
  return task;
}

/**
 * 脏数据归一化（**读盘的入口**；父会话的 `todo-store.js` 必须走这里）。
 * - 去非法条目（非对象 / 无标题）；
 * - 去非法 repeat（集外 → 不重复）；
 * - 裁剪标题（≤50）/ 备注（≤200）；
 * - 保证 id / createdAt；
 * - 非法到期日 → 当作**没定日期**。
 * @param {Array} arr 原始数组
 * @param {*} [now] 缺 createdAt 时用它兜底
 * @returns {Array} 新数组（**不改原数组**）
 */
function normTasks(arr, now){
  const out = [];
  if (!Array.isArray(arr)) return out;
  const used = {};
  for (let i = 0; i < arr.length; i++){
    const t = normTask(arr[i], out.length, now);
    if (!t) continue;
    let id = t.id;
    while (used[id]) id = id + "_";
    used[id] = true;
    t.id = id;
    out.push(t);
  }
  return out;
}

/* ==========================================================================
 * 4. 归段 / 排序 / 计数
 * ========================================================================== */

/** 只留下「能看」的条目（**不改写**条目本身 —— 不动 id，免得页面认不出条目）。 */
function usableTasks(tasks){
  const out = [];
  if (!Array.isArray(tasks)) return out;
  for (const t of tasks){
    if (!t || typeof t !== "object" || Array.isArray(t)) continue;
    if (!tidyText(t.title)) continue;
    out.push(t);
  }
  return out;
}

/** 录入顺序比较（createdAt 升序 → 数组下标升序；**createdAt 缺失的排最前**）。 */
function byCreatedAt(a, b, ia, ib){
  const ta = toMillis(a.createdAt);
  const tb = toMillis(b.createdAt);
  if (ta !== tb) return ta - tb;
  return ia - ib;
}

/** 到期日升序 + 录入顺序（later / overdue 用）。 */
function byDueThenCreated(a, b, ia, ib){
  const da = a.dueISO || "";
  const db = b.dueISO || "";
  if (da !== db) return da < db ? -1 : 1;
  return byCreatedAt(a, b, ia, ib);
}

/**
 * 到期状态（**列表右侧文案用它**）。
 * @param {string} iso 到期日（"" = 没定日期）
 * @param {string} todayISO 今天
 * @returns {{status:string, days:number}}
 *   - status: "overdue" | "today" | "later" | "none"
 *   - days: **距今天的天数**（逾期 = 已逾期几天；今天 = 0；以后 = 还有几天）
 *   ⚠️ **没定日期 → status = "none"**（契约 §5.3 的三个取值只覆盖「有日期」的情形）。
 */
function dueStatus(iso, todayISO){
  if (!isRealDate(iso)) return { status: "none", days: 0 };
  if (!isRealDate(todayISO)) return { status: "later", days: 0 };
  const diff = dayDiffISO(todayISO, iso);
  if (diff < 0) return { status: "overdue", days: -diff };
  if (diff === 0) return { status: "today", days: 0 };
  return { status: "later", days: diff };
}

/**
 * 分组（**唯一的分组真相** · F-02 §分段规则）。
 * ⚠️ **「没定日期」归在 someday 段，但「今天」tab 要显示它**（A-02 / F-02-AC-08）
 *    → 页面拼 tab 时 = `overdue + today + someday`。
 * @param {Array} tasks 待办数组
 * @param {string} todayISO 今天
 * @returns {{overdue:Array, today:Array, someday:Array, later:Array, done:Array}}
 *   - overdue: dueISO < 今天（到期日升序）
 *   - today:   dueISO = 今天（录入顺序）
 *   - someday: 没有到期日（录入顺序）
 *   - later:   dueISO > 今天（到期日升序）
 *   - done:    done = true 且完成于**最近 7 天**（完成时间倒序）
 */
function groupTasks(tasks, todayISO){
  const list = usableTasks(tasks);
  const out = { overdue: [], today: [], someday: [], later: [], done: [] };
  const today = isRealDate(todayISO) ? todayISO : "";
  /** 已完成窗口的起始日（本地自然日）：今天 − 7 天（对齐原型 7×24h 滚动窗口）。 */
  const keepFrom = today ? addDaysISO(today, -TODO_DONE_KEEP_DAYS) : "";
  for (let i = 0; i < list.length; i++){
    const t = list[i];
    if (t.done === true){
      const d = localDateOf(t.doneAt);
      if (!keepFrom || !d || d >= keepFrom) out.done.push({ t: t, i: i });
      continue;
    }
    const due = t.dueISO ? String(t.dueISO) : "";
    if (!due) out.someday.push({ t: t, i: i });
    else if (!today || due < today) out.overdue.push({ t: t, i: i });
    else if (due === today) out.today.push({ t: t, i: i });
    else out.later.push({ t: t, i: i });
  }
  out.overdue.sort(function(a, b){ return byDueThenCreated(a.t, b.t, a.i, b.i); });
  out.later.sort(function(a, b){ return byDueThenCreated(a.t, b.t, a.i, b.i); });
  out.today.sort(function(a, b){ return byCreatedAt(a.t, b.t, a.i, b.i); });
  out.someday.sort(function(a, b){ return byCreatedAt(a.t, b.t, a.i, b.i); });
  out.done.sort(function(a, b){
    const ta = toMillis(a.t.doneAt);
    const tb = toMillis(b.t.doneAt);
    if (ta !== tb) return tb - ta;               // 完成时间倒序
    return byCreatedAt(a.t, b.t, a.i, b.i);
  });
  return {
    overdue: out.overdue.map(function(x){ return x.t; }),
    today: out.today.map(function(x){ return x.t; }),
    someday: out.someday.map(function(x){ return x.t; }),
    later: out.later.map(function(x){ return x.t; }),
    done: out.done.map(function(x){ return x.t; })
  };
}

/**
 * 未完成条数（今日总览「待办」概览卡角标用 · PRD §5.2）。
 * @param {Array} tasks
 * @returns {number}
 */
function pendingCount(tasks){
  let n = 0;
  const list = usableTasks(tasks);
  for (const t of list){
    if (t.done !== true) n++;
  }
  return n;
}

/**
 * 到期或逾期的未完成条数（**聚合提示条的数字** · PRD §5.2 / F-04）。
 * ⚠️ N = 0 时**不显示**提示条（页面判断）。
 * @param {Array} tasks
 * @param {string} todayISO
 * @returns {number}
 */
function dueSoonCount(tasks, todayISO){
  const g = groupTasks(tasks, todayISO);
  return g.overdue.length + g.today.length;
}

/* ==========================================================================
 * 5. 重复规则：下一条的到期日（**日期算法的心脏**）
 * ========================================================================== */

/**
 * 候选日 = `原到期日 + k × 周期`（**每次都从原到期日重算** → 日号不漂移）。
 * @param {string} iso 原到期日
 * @param {string} repeat 四档之一
 * @param {number} k 周期数（k ≥ 1）
 */
function stepDue(iso, repeat, k){
  if (repeat === TODO_REPEAT_DAILY) return addDaysISO(iso, k);
  if (repeat === TODO_REPEAT_WEEKLY) return addDaysISO(iso, 7 * k);
  if (repeat === TODO_REPEAT_MONTHLY) return addMonthsISO(iso, k);
  if (repeat === TODO_REPEAT_YEARLY) return addMonthsISO(iso, 12 * k);
  return "";
}

/**
 * 下一条的到期日（**基于原到期日推算**）。
 * - 不重复 → **原样返回**（不生成下一条）；
 * - 没有到期日 → ""（重复规则不生效 · F-05 §必须有到期日）；
 * - 逾期 → **顺延到今天（含）之后最近的**那一次（**只生成一条**，不补齐历史周期）。
 * ⚠️ 「每年」= **+12 个月**（2 月 29 日 → 2 月 28 日 · F-05-AC-10）。
 * @param {string} iso 原到期日 "YYYY-MM-DD"
 * @param {string} repeat 四档之一（"" = 不重复）
 * @param {string} todayISO 今天
 * @returns {string} 下一条的到期日；不生成 → ""
 */
function nextDue(iso, repeat, todayISO){
  if (!isRealDate(iso)) return "";
  const r = normalizeRepeat(repeat);
  if (r === TODO_REPEAT_NONE) return iso;              // 不重复 → 原样返回（不生成）
  const today = isRealDate(todayISO) ? todayISO : "";
  let k = 1;
  let cand = stepDue(iso, r, k);
  let guard = 0;
  // ⚠️ 顺延：**始终基于原到期日**推进（不是在上一步的对齐结果上继续加）→ 日号不漂移。
  while (cand && today && cand < today && guard < 20000){
    k++;
    cand = stepDue(iso, r, k);
    guard++;
  }
  return cand || "";
}

/**
 * 重复任务的**下一条**（自动生成用）。
 * @param {object} task 原条目
 * @param {string} todayISO 今天
 * @param {*} [now] 新条目的 createdAt
 * @returns {object|null} 不重复 / 没有到期日 → null
 */
function spawnRepeatTask(task, todayISO, now){
  if (!task || typeof task !== "object") return null;
  const repeat = normalizeRepeat(task.repeat);
  if (repeat === TODO_REPEAT_NONE) return null;
  const due = nextDue(task.dueISO, repeat, todayISO);
  if (!due) return null;
  const next = makeTask({
    title: task.title,
    dueISO: due,
    repeat: repeat,
    note: task.note,
    source: TODO_SOURCE_REPEAT,     // 自动生成（F-05 §完成时生成下一条）
    now: now
  });
  next.source = TODO_SOURCE_REPEAT;
  return next;
}

/* ==========================================================================
 * 6. 完成 / 撤销 / 取消完成（**纯逻辑，不碰存储**）
 * ========================================================================== */

/**
 * 完成一条待办（**1 步、无确认弹窗** · F-03-AC-07）。
 * ⚠️ 重复任务完成时**自动生成下一条**（`source = "repeat"` · F-03-AC-04 / F-05-AC-01）。
 * @param {Array} tasks 待办数组
 * @param {string} taskId 要完成的条目 id
 * @param {string} todayISO 今天
 * @param {*} [now] 完成时间
 * @returns {{ok:boolean, err?:string, tasks?:Array, task?:object, generated?:object|null}}
 */
function completeTask(tasks, taskId, todayISO, now){
  const list = usableTasks(tasks).slice();
  const idx = list.findIndex(function(t){ return t.id === taskId; });
  if (idx < 0) return { ok: false, err: "not_found" };
  if (list[idx].done === true) return { ok: false, err: "already_done" };
  const done = editTask(list[idx], { done: true, doneAt: toTimestamp(now) });
  list[idx] = done;
  const generated = spawnRepeatTask(list[idx], todayISO, now);
  if (generated) list.push(generated);
  return { ok: true, tasks: list, task: done, generated: generated };
}

/**
 * 撤销完成（**5 秒窗口内**；F-03-AC-02）。
 * ⚠️ **自动生成的下一条一并撤销**（F-03-AC-06 / F-05-AC-02）。
 * @param {Array} tasks 待办数组
 * @param {string} taskId 刚完成的那条 id
 * @param {string} [generatedId] 自动生成的那条 id（一并删掉）
 * @returns {{ok:boolean, err?:string, tasks?:Array, task?:object}}
 */
function undoComplete(tasks, taskId, generatedId){
  const list = usableTasks(tasks).filter(function(t){
    if (generatedId && t.id === generatedId) return false;   // 下一条一并撤销
    return true;
  });
  const idx = list.findIndex(function(t){ return t.id === taskId; });
  if (idx < 0) return { ok: false, err: "not_found" };
  const back = editTask(list[idx], { done: false, doneAt: null });
  list[idx] = back;
  return { ok: true, tasks: list, task: back };
}

/**
 * 取消完成（已完成段 → 回到未完成段，**按其 dueISO 归段** · F-03-AC-05）。
 * @param {Array} tasks
 * @param {string} taskId
 * @returns {{ok:boolean, err?:string, tasks?:Array, task?:object}}
 */
function uncompleteTask(tasks, taskId){
  const list = usableTasks(tasks).slice();
  const idx = list.findIndex(function(t){ return t.id === taskId; });
  if (idx < 0) return { ok: false, err: "not_found" };
  const back = editTask(list[idx], { done: false, doneAt: null });
  list[idx] = back;
  return { ok: true, tasks: list, task: back };
}

/**
 * 清除已完成（**只删已完成**；未完成条目不受影响 · F-02-AC-07 / F-07-AC-03）。
 * @param {Array} tasks
 * @returns {Array} 新数组
 */
function clearDone(tasks){
  return usableTasks(tasks).filter(function(t){ return t.done !== true; });
}

/**
 * 撤销条是否还有效（**5 秒窗口** · F-03-AC-03）。
 * @param {{ts:number}} state 撤销状态
 * @param {*} [now] 当前时间
 * @returns {boolean}
 */
function undoActive(state, now){
  if (!state || typeof state.ts !== "number") return false;
  const t = toMillis(now == null ? Date.now() : now);
  if (!t) return false;
  return (t - state.ts) < TODO_UNDO_MS;
}

/* ==========================================================================
 * 7. 导出（**与本地存储同构** · F-07-AC-05）
 * ========================================================================== */

/**
 * **待办信封构造（唯一一份 · IF-project-01 / IF-project-04 · ARCH-02 方案 a）**。
 * ============================================================================
 * ⚠️ **为什么必须抽成函数**：组合备份（`storage.exportBackup()` 的顶层 `todo` 键）
 *   与独立导出（`pages/todo/export`）**要产出同一个信封** →
 *   各拼一份 = 迟早漂（键名 / 版本号 / 两个时间字段的语义各写各的 → 备份与导出文件对不上）。
 *   → **页面层不许自己拼 JSON**，一律走这里（data-model.md §2.3 末句）。
 *
 * ⚠️ **两个时间字段各归其位**（ARCH-02 / D-214 已裁定）：
 *   - `updatedAt` = **数据最后更新时间**（取**存储信封原值**）→ 本机待办上次写入的时刻；
 *   - `exportedAt` = **导出时刻** → **只给独立导出**；
 *     组合备份的**顶层** `exportedAt` 已经承载导出时刻 → 它的 `todo` 键**不带**这个字段
 *     （否则同一个「导出时刻」在同一个文件里出现两次 → 将来两者不一致时无法判断哪个对）。
 *
 * @param {Array} tasks 待办数组（会再过一次 `normTasks` 兜底 → 导出的条目一定是合法的）
 * @param {Object} [opts]
 *   - `updatedAt`：**数据最后更新时间**（毫秒）→ 缺省 `null`（**未知**，不是 0）
 *   - `exportedAt`：**导出时刻**（毫秒）→ 缺省**不带这个键**
 *   - `now`：条目缺 `createdAt` 时的兜底时刻（缺省 → 走 `updatedAt`，再缺省 → 空串）
 * @returns {Object} `{version, updatedAt, tasks[, exportedAt]}`
 */
function exportTasksPayload(tasks, opts){
  const o = opts || {};
  const normalized = normTasks(tasks, o.now == null ? o.updatedAt : o.now);
  if (!Array.isArray(tasks) || normalized.length !== tasks.length){
    throw new Error("todo_export_incomplete");
  }
  const payload = {
    version: TODO_SCHEMA_VERSION,
    updatedAt: o.updatedAt == null ? null : toMillis(o.updatedAt),
    tasks: normalized
  };
  if (o.exportedAt !== undefined && o.exportedAt !== null){
    payload.exportedAt = toMillis(o.exportedAt);
  }
  return payload;
}

/**
 * 导出 JSON 字符串（**字段名与本地存储同构**，不另起一套 · F-07-AC-05）。
 * ⚠️ 信封用**存储层同一套键**（`version` / `tasks` / `updatedAt` · 契约 §2.2）→
 *   导出文件与本机存储是**同一个形状**，导入回去不用改字段名。
 * ⚠️ **不含**识别密钥、默认工具、其他工具数据（F-07-AC-08）。
 * ⚠️ **ARCH-02 方案 a（D-214 已裁定）**：`updatedAt` 回归「**数据更新时间**」原义，
 *   导出时刻另由 `exportedAt` 承载 → **两个字段不得混为一谈**。
 *
 * @param {Array} tasks 待办数组
 * @param {Object|number|null} [opts]
 *   - **对象形状（现行）**：`{ updatedAt, exportedAt, now }`
 *     → `updatedAt` = 存储信封原值、`exportedAt` = 导出时刻；
 *   - **数字形状（过渡兼容）**：视为「导出时刻」→ 落到 `exportedAt`，
 *     `updatedAt` 留 `null`（数据更新时间**未知**）。
 *     ⚠️ **页面层必须改用对象形状**（把存储信封的 `updatedAt` 传进来）→ 见 T-todo-001。
 * @returns {string} JSON 字符串
 */
function exportTasksJSON(tasks, opts){
  const legacy = (typeof opts === "number");
  const o = (opts && typeof opts === "object") ? opts : {};
  const payload = exportTasksPayload(tasks, {
    updatedAt: legacy ? null : o.updatedAt,
    exportedAt: legacy ? opts : o.exportedAt,
    now: legacy ? opts : o.now
  });
  return JSON.stringify(payload, null, 2);
}

/* ==========================================================================
 * 8. 导出
 * ========================================================================== */

module.exports = {
  // 常量
  TODO_REPEAT_NONE: TODO_REPEAT_NONE,
  TODO_REPEAT_DAILY: TODO_REPEAT_DAILY,
  TODO_REPEAT_WEEKLY: TODO_REPEAT_WEEKLY,
  TODO_REPEAT_MONTHLY: TODO_REPEAT_MONTHLY,
  TODO_REPEAT_YEARLY: TODO_REPEAT_YEARLY,
  TODO_REPEATS: TODO_REPEATS,
  TODO_SOURCE_MANUAL: TODO_SOURCE_MANUAL,
  TODO_SOURCE_VOICE: TODO_SOURCE_VOICE,
  TODO_SOURCE_REPEAT: TODO_SOURCE_REPEAT,
  TODO_TITLE_MAX: TODO_TITLE_MAX,
  TODO_NOTE_MAX: TODO_NOTE_MAX,
  TODO_DONE_KEEP_DAYS: TODO_DONE_KEEP_DAYS,
  TODO_UNDO_MS: TODO_UNDO_MS,
  TODO_SCHEMA_VERSION: TODO_SCHEMA_VERSION,
  TODO_ERR: TODO_ERR,
  TODO_REASON: TODO_REASON,

  // 日期工具
  isRealDate: isRealDate,
  todayISO: todayISO,
  addDaysISO: addDaysISO,
  addMonthsISO: addMonthsISO,
  dayDiffISO: dayDiffISO,
  daysInMonth: daysInMonth,
  toTimestamp: toTimestamp,

  // 条目
  validateTask: validateTask,
  normTasks: normTasks,
  makeTask: makeTask,
  editTask: editTask,

  // 分组 / 计数
  groupTasks: groupTasks,
  dueStatus: dueStatus,
  pendingCount: pendingCount,
  dueSoonCount: dueSoonCount,
  repeatLabelKey: repeatLabelKey,

  // 重复
  nextDue: nextDue,
  spawnRepeatTask: spawnRepeatTask,

  // 完成 / 撤销
  completeTask: completeTask,
  undoComplete: undoComplete,
  uncompleteTask: uncompleteTask,
  clearDone: clearDone,
  undoActive: undoActive,

  // 导出
  exportTasksPayload: exportTasksPayload,
  exportTasksJSON: exportTasksJSON
};
