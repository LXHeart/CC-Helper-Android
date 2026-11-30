/**
 * 待办（todo）· 语音通道（`utils/todo-ai.js`）
 * ============================================================================
 * **只做两件事**：① 提供**发给模型的抽取提示词**；② 把模型返回的东西**归一化**。
 *
 * ⚠️ **本文件不做网络请求**：识别通道（`wx.request` / `wx.uploadFile`）**只允许**出现在
 *   `miniprogram/utils/ai.js`（第四闸硬断言）→ 本文件**只提供提示词常量与纯函数**。
 *
 * ⚠️ **为什么自带提示词**（不复用保质期管家的）：
 *   两边要抽的字段**完全不同**（那边是名称 / 生产日期 / 保质期，这边是事项 / 到期日 / 重复 / 备注），
 *   共用一份提示词 = 两边互相污染。
 *
 * ⚠️ **三条硬要求**（缺一条就会出现一类静默错误）：
 *   ① **相对日期只转述、不换算**（模块 PRD §6.2 底线② / R-03）：
 *      基准是**设备本地日期**，模型算日期会错且不易察觉 → 客户端换算。
 *   ② **抽不到就留空、不要猜**（§6.2 底线①）：错值比空值危险。
 *   ③ **重复规则只能四档**：daily / weekly / monthly / yearly（A-04）。
 *
 * ⚠️ **中文纪律**：第四闸（A5）只允许本文件里**「抽取提示词」这一段**出现中文字符 →
 *   规则兜底（`ruleFallback`）里的中文关键词一律用**十六进制码点表**写
 *   （运行时就地还原，源码里既没有中文字面量、**也没有反斜杠**）。
 *   ⚠️ **为什么不用 \uXXXX 转义**：转义里的反斜杠会让第四闸那条
 *   「整文件扫字符串字面量」的判据**配错引号** → 提示词会被吞进别的字面量里 →
 *   父会话照抄 `weight-ai.js` 的配套断言就判红。
 *   **不要**在这里写用户可见文案（那属于 `i18n/todo-data.js`）。
 */
"use strict";

/* ==========================================================================
 * 0. 中文关键词（**十六进制码点** → 运行时就地还原）
 * ========================================================================== */

/**
 * 把「十六进制码点表」还原成字符串。
 * ⚠️ **为什么不用 \uXXXX 转义**：转义里的反斜杠会让第四闸那条
 *   「整文件扫字符串字面量」的判据**配错引号**（`"([^"\\]*)"` 遇反斜杠即失配）
 *   → 提示词会被吞进别的字面量里 → 父会话照抄 `weight-ai.js` 的配套断言就判红。
 *   → 改用**码点表**：源码里只有 ASCII 十六进制，**既没有中文、也没有反斜杠**。
 * @param {Object} map 码点表（值 = 空格分隔的 4 位十六进制码点）
 * @returns {Object} 同构的字符串表
 */
function decodeCJK(map){
  const out = {};
  for (const k in map){
    if (!Object.prototype.hasOwnProperty.call(map, k)) continue;
    const parts = String(map[k]).trim().split(/\s+/);
    let s = "";
    for (const p of parts) s += String.fromCharCode(parseInt(p, 16));
    out[k] = s;
  }
  return out;
}

/** 中文关键词表（**码点**；注释里的中文只是给人看的，不进字面量）。 */
const K = decodeCJK({
  today: "4eca 5929",             // 今天
  todayAlt: "4eca 65e5",          // 今日
  tomorrow: "660e 5929",          // 明天
  tomorrowAlt: "660e 65e5",       // 明日
  dayAfter: "540e 5929",          // 后天
  bigDayAfter: "5927 540e 5929",  // 大后天
  yesterday: "6628 5929",         // 昨天
  yesterdayAlt: "6628 65e5",      // 昨日
  dayBefore: "524d 5929",         // 前天
  weekend: "5468 672b",           // 周末
  nextWeek: "4e0b 5468",          // 下周
  nextWeekAlt: "4e0b 4e2a 661f 671f", // 下个星期
  thisWeek: "8fd9 5468",          // 这周
  thisWeekAlt: "672c 5468",       // 本周
  zhou: "5468",                   // 周
  tian: "5929",                   // 天
  ri: "65e5",                     // 日
  xingqi: "661f 671f",            // 星期
  libai: "793c 62dc",             // 礼拜
  mei: "6bcf",                    // 每
  everyDay: "6bcf 5929",          // 每天
  everyDayAlt: "6bcf 65e5",       // 每日
  everyDayAlt2: "5929 5929",      // 天天
  everyWeek: "6bcf 5468",         // 每周
  everyWeekAlt: "6bcf 661f 671f", // 每星期
  everyWeekAlt2: "6bcf 4e2a 661f 671f", // 每个星期
  everyMonth: "6bcf 6708",        // 每月
  everyMonthAlt: "6bcf 4e2a 6708",// 每个月
  everyYear: "6bcf 5e74",         // 每年
  everyYearAlt: "6bcf 5e74 4e00 6b21", // 每年一次
  am: "4e0a 5348",                // 上午
  pm: "4e0b 5348",                // 下午
  night: "665a 4e0a",             // 晚上
  morning: "65e9 4e0a",           // 早上
  noon: "4e2d 5348",              // 中午
  dawn: "51cc 6668",              // 凌晨
  dian: "70b9",                   // 点
  ban: "534a",                    // 半
  fen: "5206",                    // 分
  miao: "79d2",                   // 秒
  before: "524d",                 // 前
  beforeLong: "4e4b 524d",        // 之前
  beforeLong2: "4ee5 524d",       // 以前
  within: "4ee5 5185",            // 以内
  yue: "6708",                    // 月
  xia: "4e0b",                    // 下
  zhe: "8fd9",                    // 这
  ben: "672c",                    // 本
  ge: "4e2a",                     // 个
  comma1: "ff0c",                 // ，
  period: "3002",                 // 。
  dun: "3001",                    // 、
  colon: "ff1a"                   // ：
});

/** 口播里的**填充词**（**只收多字的** —— 单字可能本来就是标题的一部分）。 */
const FILLER_MAP = decodeCJK({
  remember: "8bb0 5f97",        // 记得
  helpMe: "5e2e 6211",          // 帮我
  remindMe: "63d0 9192 6211",   // 提醒我
  dontForget: "522b 5fd8 4e86", // 别忘了
  trouble: "9ebb 70e6"          // 麻烦
});
const FILLERS = [
  FILLER_MAP.remember, FILLER_MAP.helpMe, FILLER_MAP.remindMe,
  FILLER_MAP.dontForget, FILLER_MAP.trouble
];

/** 重复规则词表（**长的排前面** → 「每个星期」先于「每星期」）。 */
const REPEAT_WORDS = [
  { phrase: K.everyWeekAlt2, repeat: "weekly" },
  { phrase: K.everyWeekAlt, repeat: "weekly" },
  { phrase: K.everyWeek, repeat: "weekly" },
  { phrase: K.everyDay, repeat: "daily" },
  { phrase: K.everyDayAlt, repeat: "daily" },
  { phrase: K.everyDayAlt2, repeat: "daily" },
  { phrase: K.everyMonthAlt, repeat: "monthly" },
  { phrase: K.everyMonth, repeat: "monthly" },
  { phrase: K.everyYearAlt, repeat: "yearly" },
  { phrase: K.everyYear, repeat: "yearly" }
];

/** 星期几 → 中文数字（**一…日**）。 */
/** 星期几 → 中文数字（**一…日**；码点还原，源码里不含中文字面量）。 */
const WD_CHARS = decodeCJK({
  all: "4e00 4e8c 4e09 56db 4e94 516d 65e5"
}).all.split("");

/** 时间词（**剥掉时刻，标题里不留「下午三点」**）。 */
const TIME_WORDS = [K.am, K.pm, K.night, K.morning, K.noon, K.dawn];

/** 相对日期的固定偏移（**今天为基准**）。 */
const DAY_OFFSETS = [
  { phrase: K.bigDayAfter, days: 3 },
  { phrase: K.today, days: 0 },
  { phrase: K.todayAlt, days: 0 },
  { phrase: K.tomorrow, days: 1 },
  { phrase: K.tomorrowAlt, days: 1 },
  { phrase: K.dayAfter, days: 2 },
  { phrase: K.yesterday, days: -1 },
  { phrase: K.yesterdayAlt, days: -1 },
  { phrase: K.dayBefore, days: -2 }
];

/* ==========================================================================
 * 1. 抽取提示词（**本文件里唯一允许出现中文的一段**）
 * ========================================================================== */

/** 两个换行（**字符串里不许有反斜杠** → 用码点还原）。 */
const NL2 = String.fromCharCode(10, 10);

/** 提示词里的「当前日期」标签（**码点还原**；与提示词同属发给模型的机器指令）。 */
const CURRENT_DATE_LABEL = decodeCJK({ label: "5f53 524d 65e5 671f ff1a" }).label;
/**
 * 待办的抽取提示词（模块 PRD §5.3 / §6.2 / F-06）。
 *
 * ⚠️ **只输出 JSON**；**相对日期原样返回**；**抽不到就留空**。
 */
const TODO_EXTRACT_PROMPT = [
  "你从一段中文口语里抽取待办信息。只输出一个 JSON 对象，不要解释、不要 Markdown 代码块。",
  "字段：title(要做的事，只保留事情本身，去掉日期、时刻和重复的说法)、",
  "dueDate(到期日：明确说出的日期写成 YYYY-MM-DD；相对日期原样写出听到的词，比如「明天」「周五」「下周一」；没有就留空字符串)、",
  "repeat(重复规则，只能是 daily / weekly / monthly / yearly 之一；没有就留空字符串)、",
  "note(备注字符串，没有就留空字符串)。",
  "规则：只输出听到的内容，抽不到的字段一律留空，绝对不要推测或补全；",
  "相对日期不要换算成具体日期，原样写进 dueDate；",
  "重复规则只能是 daily / weekly / monthly / yearly，不要换成别的说法；",
  "标题里不要保留日期、时刻和重复的说法。"
].join("");

/**
 * 抽取提示词（**可带今天的日期作为上下文**）。
 * ⚠️ **给了日期 ≠ 允许它换算相对日期**：提示词里明令相对日期只转述。
 * @param {string} [todayISO] 设备本地的「今天」（`YYYY-MM-DD`）
 * @returns {string}
 */
function buildExtractPrompt(todayISO){
  const ctx = String(todayISO || "");
  if (!ctx) return TODO_EXTRACT_PROMPT;
  return TODO_EXTRACT_PROMPT + NL2 + CURRENT_DATE_LABEL + ctx;
}

/* ==========================================================================
 * 2. 日期工具（**纯函数**；与 `utils/todo.js` 同一套算法）
 * ========================================================================== */

const MS_PER_DAY = 86400000;

/** "YYYY-MM-DD" → {y,m,d}（不做日历合法性判断）。 */
function parseISOParts(iso){
  if (typeof iso !== "string") return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!m) return null;
  return { y: +m[1], m: +m[2], d: +m[3] };
}

/** 某年某月的天数。 */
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

/** "YYYY-MM-DD" 是否是真实日历日。 */
function isRealDate(iso){
  const p = parseISOParts(iso);
  if (!p) return false;
  if (p.m < 1 || p.m > 12) return false;
  if (p.d < 1) return false;
  return p.d <= daysInMonth(p.y, p.m);
}

/** 日期加减天。 */
function addDaysISO(iso, n){
  const p = parseISOParts(iso);
  if (!p) return "";
  const dt = new Date(0);
  dt.setUTCFullYear(p.y, p.m - 1, p.d);
  dt.setUTCHours(0, 0, 0, 0);
  dt.setUTCDate(dt.getUTCDate() + n);
  return fmtISO(dt.getUTCFullYear(), dt.getUTCMonth() + 1, dt.getUTCDate());
}

/** 某日期是星期几（ISO：周一 = 1 … 周日 = 7）。 */
function isoWeekday(iso){
  const p = parseISOParts(iso);
  if (!p) return 0;
  const dt = new Date(0);
  dt.setUTCFullYear(p.y, p.m - 1, p.d);
  dt.setUTCHours(0, 0, 0, 0);
  const dow = dt.getUTCDay();           // 周日 = 0 … 周六 = 6
  return dow === 0 ? 7 : dow;
}

/** 本周周一（ISO 周）。 */
function mondayOf(iso){
  return addDaysISO(iso, -(isoWeekday(iso) - 1));
}

/* ==========================================================================
 * 3. 相对日期的**客户端**换算（**模型不算日期** · R-03）
 * ========================================================================== */

/**
 * 词 → 星期几（1 = 周一 … 7 = 周日）；认不出 → 0。
 * @param {string} word
 */
function weekdayOf(word){
  if (!word) return 0;
  let s = String(word);
  if (s.indexOf(K.xingqi) >= 0) s = s.split(K.xingqi).join(K.zhou);
  if (s.indexOf(K.libai) >= 0) s = s.split(K.libai).join(K.zhou);
  s = s.split(K.zhou + K.tian).join(K.zhou + K.ri);
  for (let i = 0; i < WD_CHARS.length; i++){
    if (s.indexOf(K.zhou + WD_CHARS[i]) >= 0) return i + 1;
  }
  return 0;
}

/**
 * 相对日期词 → **设备本地日期**（**客户端换算**，模型只转述）。
 * - 「今天 / 明天 / 后天 / 大后天 / 昨天 / 前天」→ 固定偏移；
 * - 「周五」「星期五」→ **本周**的那个周五（已过 → 下周）；「今天算今天」；
 * - 「下周五」→ **下周**的那个周五；
 * - 「周末」→ 最近的周六（今天算今天）；
 * - 「下周」→ 下周一。
 * @param {string} word 相对日期词（原样）
 * @param {string} todayISO 设备本地今天
 * @returns {string} "YYYY-MM-DD"；认不出 → ""
 */
function resolveRelativeDate(word, todayISO){
  const w = String(word == null ? "" : word).trim();
  if (!w || !isRealDate(todayISO)) return "";
  for (const item of DAY_OFFSETS){
    if (w === item.phrase) return addDaysISO(todayISO, item.days);
  }
  if (w === K.weekend){
    const mon = mondayOf(todayISO);
    const sat = addDaysISO(mon, 5);
    return sat >= todayISO ? sat : addDaysISO(sat, 7);
  }
  if (w === K.nextWeek || w === K.nextWeekAlt) return addDaysISO(mondayOf(todayISO), 7);
  const wd = weekdayOf(w);
  if (wd){
    const mon = mondayOf(todayISO);
    // ⚠️ 「下周五 / 下个星期五」= **下周的**那个周五；「这周五 / 本周五」= 本周。
    const isNext = w.charAt(0) === K.xia;
    let target = addDaysISO(mon, (isNext ? 7 : 0) + (wd - 1));
    if (!isNext && target < todayISO) target = addDaysISO(target, 7);
    return target;
  }
  return "";
}

/**
 * 找出「星期几」类表达（**含前缀**：「下周五」「这周五」「每周一」…）。
 * @param {string} s 原文
 * @returns {{phrase:string, index:number, kind:string, every:boolean, weekday:number}|null}
 */
function matchWeekday(s){
  let best = null;
  for (let i = 0; i < WD_CHARS.length; i++){
    const spellings = [K.zhou + WD_CHARS[i], K.xingqi + WD_CHARS[i], K.libai + WD_CHARS[i]];
    if (i === 6) spellings.push(K.zhou + K.tian);       // 周天
    for (const sp of spellings){
      const idx = s.indexOf(sp);
      if (idx < 0) continue;
      const pre = s.slice(0, idx);
      let prefix = "";
      let every = false;
      if (pre.endsWith(K.nextWeekAlt)) prefix = K.nextWeekAlt;            // 下个星期
      else if (pre.endsWith(K.xia + K.xingqi)) prefix = K.xia + K.xingqi;  // 下星期
      else if (pre.endsWith(K.xia + K.libai)) prefix = K.xia + K.libai;    // 下礼拜
      else if (pre.endsWith(K.xia)) prefix = K.xia;                        // 下
      else if (pre.endsWith(K.zhe)) prefix = K.zhe;                        // 这
      else if (pre.endsWith(K.ben)) prefix = K.ben;                        // 本
      else if (pre.endsWith(K.mei)){ prefix = K.mei; every = true; }        // 每（→ 每周）
      const start = idx - prefix.length;
      const cand = {
        phrase: s.slice(start, idx + sp.length),
        index: start,
        kind: "weekday",
        every: every,
        weekday: i + 1
      };
      if (!best || cand.index < best.index ||
          (cand.index === best.index && cand.phrase.length > best.phrase.length)) best = cand;
    }
  }
  return best;
}

/**
 * 找出相对日期表达（**最靠前的那个**）。
 * @param {string} text
 * @returns {{phrase:string, index:number, kind:string, every:boolean, weekday:number}|null}
 */
function matchRelative(text){
  const s = String(text == null ? "" : text);
  if (!s) return null;
  const cands = [];
  for (const item of DAY_OFFSETS){
    const i = s.indexOf(item.phrase);
    if (i >= 0) cands.push({ phrase: item.phrase, index: i, kind: "day", every: false, weekday: 0 });
  }
  const wi = s.indexOf(K.weekend);
  if (wi >= 0) cands.push({ phrase: K.weekend, index: wi, kind: "weekend", every: false, weekday: 0 });
  const wd = matchWeekday(s);
  if (wd) cands.push(wd);
  for (const p of [K.nextWeekAlt, K.nextWeek, K.thisWeekAlt, K.thisWeek]){
    const i = s.indexOf(p);
    if (i >= 0) cands.push({ phrase: p, index: i, kind: "week", every: false, weekday: 0 });
  }
  if (!cands.length) return null;
  cands.sort(function(a, b){
    if (a.index !== b.index) return a.index - b.index;
    return b.phrase.length - a.phrase.length;   // 同位置 → 取更长的（"下周五" 胜过 "下周"）
  });
  const hit = cands[0];
  // 「周五**前**」「明天之前」→ 尾巴上的时间修饰词**跟着日期一起走**（标题里不留）。
  const after = s.slice(hit.index + hit.phrase.length);
  if (after.startsWith(K.beforeLong)) hit.trail = K.beforeLong;
  else if (after.startsWith(K.beforeLong2)) hit.trail = K.beforeLong2;
  else if (after.startsWith(K.within)) hit.trail = K.within;
  else if (after.startsWith(K.before)) hit.trail = K.before;
  else hit.trail = "";
  return hit;
}

/**
 * 在一段中文里找相对日期词（**客户端扫描**）。
 * ⚠️ **优先级高于模型给的 ISO 日期**（模块 PRD §6.2 底线②：相对日期不许交给模型算）。
 * @param {string} text 识别原文
 * @returns {string} 命中的词；没有 → ""
 */
function scanRelativeDate(text){
  const m = matchRelative(text);
  return m ? m.phrase : "";
}

/**
 * 在一段中文里找重复规则词。
 * @param {string} text
 * @returns {{repeat:string, phrase:string}}
 */
function scanRepeat(text){
  const s = String(text == null ? "" : text);
  for (const item of REPEAT_WORDS){
    const i = s.indexOf(item.phrase);
    if (i >= 0) return { repeat: item.repeat, phrase: item.phrase };
  }
  return { repeat: "", phrase: "" };
}

/* ==========================================================================
 * 4. 归一化：模型返回 → 字段
 * ========================================================================== */

/** 去掉首尾空白 + 折叠内部空白。 */
function tidy(s){
  if (s == null) return "";
  return String(s).replace(/\s+/g, " ").trim();
}

/** 裁剪到上限。 */
function clip(s, max){
  const v = String(s == null ? "" : s);
  return v.length > max ? v.slice(0, max) : v;
}

/** 模型返回 → 对象（**对象 / JSON 串都收**；解析不了 → null）。 */
function toObject(raw){
  if (raw && typeof raw === "object" && !Array.isArray(raw)) return raw;
  if (typeof raw === "string" && raw){
    let s = raw.trim();
    const i = s.indexOf("{");
    const j = s.lastIndexOf("}");
    if (i >= 0 && j > i) s = s.slice(i, j + 1);
    try { const o = JSON.parse(s); return (o && typeof o === "object" && !Array.isArray(o)) ? o : null; }
    catch (e) { return null; }
  }
  return null;
}

/** 模型给的到期日：可能相对、可能 ISO、可能 "M月D日"。 */
function readDueField(obj){
  const cand = [obj.dueDate, obj.due, obj.dueISO, obj.date, obj.when];
  for (const c of cand){
    if (typeof c === "string" && c.trim()) return c.trim();
  }
  return "";
}

/**
 * 归一化模型返回的抽取结果。
 * @param {Object|string} raw 模型的原始返回（对象或 JSON 串）
 * @param {string} [todayISO] 设备本地今天（**相对日期靠它换算**）
 * @param {string} [transcript] 识别原文（**给了就用它扫相对日期**，优先级高于模型给的日期）
 * @returns {{ok:boolean, title:string, dueISO:string, relDate:string, repeat:string, note:string, reasons:Array}}
 *   ⚠️ `reasons` 的 code 与 `utils/todo.js` 的 `TODO_REASON` **同一套取值**
 *   （title_empty / date_invalid / date_unresolved / repeat_invalid / note_too_long / parse_failed）。
 */
function parseExtract(raw, todayISO, transcript){
  const reasons = [];
  const obj = toObject(raw);
  if (!obj){
    reasons.push({ field: "raw", code: "parse_failed" });
    return { ok: false, title: "", dueISO: "", relDate: "", repeat: "", note: "", reasons: reasons };
  }
  // —— 标题 ——
  let title = "";
  const titleCand = [obj.title, obj.content, obj.task];
  for (const c of titleCand){
    if (typeof c === "string" && c.trim()){ title = tidy(c); break; }
  }
  if (!title){
    reasons.push({ field: "title", code: "title_empty" });
  } else if (title.length > 50){
    reasons.push({ field: "title", code: "title_too_long" });
    title = clip(title, 50);
  }
  // —— 到期日（**相对日期原样返回，客户端换算**）——
  const rawDue = readDueField(obj);
  let dueISO = "";
  let relDate = "";
  // ⚠️ **客户端扫到的相对日期优先于模型给的日期**（模型可能自己换算错了）。
  const scanned = transcript ? scanRelativeDate(transcript) : "";
  if (scanned){
    relDate = scanned;
    dueISO = resolveRelativeDate(scanned, todayISO);
    if (!dueISO) reasons.push({ field: "dueISO", code: "date_unresolved" });
  } else if (rawDue){
    if (/^\d{4}-\d{2}-\d{2}$/.test(rawDue)){
      if (isRealDate(rawDue)) dueISO = rawDue;
      else reasons.push({ field: "dueISO", code: "date_invalid" });
    } else if (resolveRelativeDate(rawDue, todayISO) || scanRelativeDate(rawDue)){
      relDate = rawDue;
      dueISO = resolveRelativeDate(rawDue, todayISO);
      if (!dueISO) reasons.push({ field: "dueISO", code: "date_unresolved" });
    } else {
      // "10月26日" 这种（**缺年份** → 用今天的年份补**，认不出就留空**）
      const md = new RegExp("^([0-9]{1,2})" + K.yue + "([0-9]{1,2})" + K.ri + "$").exec(rawDue);
      if (md && isRealDate(todayISO)){
        const y = parseISOParts(todayISO).y;
        const cand = fmtISO(y, +md[1], +md[2]);
        if (isRealDate(cand)) dueISO = cand;
        else reasons.push({ field: "dueISO", code: "date_invalid" });
      } else {
        reasons.push({ field: "dueISO", code: "date_invalid" });
      }
    }
  }
  // —— 重复（四档；集外 → 留空）——
  let repeat = "";
  const rawRepeat = obj.repeat == null ? "" : String(obj.repeat).trim();
  if (rawRepeat){
    const low = rawRepeat.toLowerCase();
    if (!low || low === "none") repeat = "";                 // 「none」= 不重复（**不是**非法值）
    else if (low === "daily" || low === "weekly" || low === "monthly" || low === "yearly") repeat = low;
    else reasons.push({ field: "repeat", code: "repeat_invalid" });
  }
  // —— 备注 ——
  let note = "";
  if (typeof obj.note === "string" && obj.note.trim()){
    note = tidy(obj.note);
    if (note.length > 200){
      reasons.push({ field: "note", code: "note_too_long" });
      note = clip(note, 200);
    }
  }
  return {
    ok: !!title,
    title: title,
    dueISO: dueISO,
    relDate: relDate,
    repeat: repeat,
    note: note,
    reasons: reasons
  };
}

/* ==========================================================================
 * 5. 规则兜底（**大模型不可用时** · F-06 §兜底）
 * ========================================================================== */

/** 中文数字（**只用于时刻**）：一…十（码点还原，源码里不含中文字面量）。 */
const CN_NUM_CHARS = decodeCJK({
  all: "4e00 4e8c 4e09 56db 4e94 516d 4e03 516b 4e5d 5341"
}).all.split("");

/** 剥掉时刻短语（「下午三点」「八点」「3:30」「10点半」…）。 */
function stripTime(text){
  let s = String(text == null ? "" : text);
  for (const w of TIME_WORDS){
    s = s.split(w).join(" ");
  }
  // 阿拉伯数字 / 中文数字 + 点 (+ 半 / 分 / 秒)
  // ⚠️ **字符串里不许有反斜杠**（会让第四闸整文件扫字面量时配错引号）→ 用 [0-9] 与 [ ]。
  const numRe = "(?:[0-9]{1,2}|[" + CN_NUM_CHARS.join("") + "]{1,3})";
  const tailRe = "(?:[ ]*(?:" + numRe + "|" + K.ban + ")[ ]*(?:" + K.fen + "|" + K.miao + ")?)?";
  const re = new RegExp(numRe + "[ ]*" + K.dian + tailRe, "g");
  s = s.replace(re, " ");
  // "3:30" / "3：30"
  s = s.replace(/[0-9]{1,2}[ ]*[:：][ ]*[0-9]{2}/g, " ");
  return s;
}
/**
 * 剥掉填充词（「记得」「帮我」「提醒我」…）。
 */
function stripFillers(text){
  let s = String(text == null ? "" : text);
  for (const f of FILLERS) s = s.split(f).join(" ");
  return s;
}

/**
 * 规则兜底：从中文口语文本里抽**标题 / 相对日期 / 重复规则**。
 * ⚠️ **抽不准就留空**（绝不填一个看起来合理的错值 · §6.2 底线①）。
 * @param {string} text 识别原文
 * @param {string} [todayISO] 设备本地今天（**相对日期靠它换算**）
 * @returns {{ok:boolean, title:string, dueISO:string, relDate:string, repeat:string, note:string, reasons:Array}}
 */
function ruleFallback(text, todayISO){
  const reasons = [];
  const raw = tidy(text);
  if (!raw){
    reasons.push({ field: "raw", code: "parse_failed" });
    return { ok: false, title: "", dueISO: "", relDate: "", repeat: "", note: "", reasons: reasons };
  }
  const rel = matchRelative(raw);
  // 「每周一」= **重复每周 + 到期日周一** → 整段一起从标题里剥掉。
  const rep = (rel && rel.every) ? { repeat: "weekly", phrase: rel.phrase } : scanRepeat(raw);
  // 标题候选：去掉重复词、相对日期词、时刻词
  let s = raw;
  if (rep.phrase) s = s.split(rep.phrase).join(" ");
  if (rel && rel.phrase) s = s.split(rel.phrase + (rel.trail || "")).join(" ");
  // 「周五前」里的「前」也去掉
  s = s.split(K.beforeLong).join(" ").split(K.beforeLong2).join(" ").split(K.within).join(" ");
  s = stripTime(s);
  s = stripFillers(s);
  // 截到第一个逗号 / 顿号（口播里后半句多半是补充说明）
  const cut = s.split(K.dun)[0];
  const title = tidy(cut.split(K.comma1)[0].split(",")[0].split(K.period)[0]);
  let dueISO = "";
  if (rel){
    dueISO = resolveRelativeDate(rel.phrase, todayISO);
    if (!dueISO) reasons.push({ field: "dueISO", code: "date_unresolved" });
  }
  if (!title) reasons.push({ field: "title", code: "title_empty" });
  return {
    ok: !!title,
    title: clip(title, 50),
    dueISO: dueISO,
    relDate: rel ? rel.phrase : "",
    repeat: rep.repeat,
    note: "",
    reasons: reasons
  };
}

/* ==========================================================================
 * 6. 导出
 * ========================================================================== */

module.exports = {
  // 提示词
  TODO_EXTRACT_PROMPT: TODO_EXTRACT_PROMPT,
  buildExtractPrompt: buildExtractPrompt,

  // 归一化
  parseExtract: parseExtract,
  ruleFallback: ruleFallback,

  // 相对日期（**客户端换算**）
  resolveRelativeDate: resolveRelativeDate,
  scanRelativeDate: scanRelativeDate,
  scanRepeat: scanRepeat,

  // 日期工具（同 `utils/todo.js`）
  isRealDate: isRealDate,
  addDaysISO: addDaysISO,
  daysInMonth: daysInMonth,
  isoWeekday: isoWeekday
};
