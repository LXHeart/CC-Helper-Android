/**
 * 记账（ledger）· 语音 / 识图抽取层（`utils/ledger-ai.js`）
 * ============================================================================
 * **只做三件事**：给出**发给模型的抽取提示词**、把模型返回的**原始对象归一化**、
 * 以及大模型失败时的**规则兜底**。
 *
 * ⚠️ **本文件的纪律（第四闸会精确核对）**：
 *   - **中文只允许出现在「发给模型的抽取提示词」这一段**（机器指令，用户永远看不到）。
 *     → 其它一切中文（分类名、日期词、关键词表）**一律从 `../i18n/ledger-data.js` 取**
 *       （与农历 / 亲属称谓词表同一口径：**中文词表必须住在 i18n 目录**）。
 *   - **不得出现 `wx.request` / `wx.uploadFile`**（识别通道只允许在 `utils/ai.js`）→
 *     本文件**不发任何请求**，只提供**提示词常量**与**纯函数**。
 *   - **零 DOM / 零存储**（`Date` 除外 —— 相对日期必须按**设备本地日期**算）。
 *
 * ⚠️ **为什么提示词自带一份、不复用保质期管家的那份**：
 *   两边要抽的字段**完全不同**（那边是名称 / 生产日期 / 保质期，这边是金额 / 收支 / 分类 / 日期 / 备注），
 *   共用一份提示词 = 两边互相污染 → 故本文件**自带提示词**。
 *
 * ⚠️ **「抽不准就留空」是硬底线**（PRD §6.1 / 项目总 PRD §16.1）：
 *   任何字段抽不准 → **留空 + 在 `reasons` 里说明**，
 *   **绝不**填一个「看起来很合理的错值」。
 *   集外分类 → 映射到兜底类并置 `categoryMapped = true`（B2.7），
 *   未来日期 → **丢弃该字段留空** + `date_future`（B3.4）。
 */
"use strict";

const ledger = require("./ledger.js");
const core = require("./core.js");
const DATA = require("../i18n/ledger-data.js");

/* ==========================================================================
 * 0. 词表（**全部来自 i18n** —— 本文件不写任何中文词）
 * ========================================================================== */

/** 分类 id → 分类名（**名字只在 i18n**）。 */
const CAT = DATA.cat || {};
/** 分类关键词 → 分类 id。 */
const CAT_ALIAS = (DATA.word && DATA.word.catAlias) || {};
/** 相对日期词。 */
const DATE_WORD = (DATA.word && DATA.word.dateWord) || {};
/** 收入关键词。 */
const INCOME_WORD = (DATA.word && DATA.word.incomeWord) || [];
/** 金额单位词。 */
const AMOUNT_UNIT = (DATA.word && DATA.word.amountUnit) || [];
/** 备注清理要抹掉的虚词。 */
const FILLER_WORD = (DATA.word && DATA.word.fillerWord) || [];

/**
 * 分类名 → 分类 id（反查表；模型给的是**中文分类名**）。
 */
const CAT_BY_NAME = (function(){
  const m = {};
  for (const k in CAT){
    if (Object.prototype.hasOwnProperty.call(CAT, k)) m[String(CAT[k])] = k;
  }
  return m;
})();

/**
 * 可用于匹配分类的词（**分类名 + 别名**），按**长度降序**。
 * ⚠️ **最长匹配优先**：「买衣服」必须先于「衣」命中；「买菜」与「买花」互不吞并。
 */
const CAT_WORDS = (function(){
  const arr = [];
  for (const k in CAT){
    if (!Object.prototype.hasOwnProperty.call(CAT, k)) continue;
    arr.push({ word: String(CAT[k]), id: k });
  }
  for (const w in CAT_ALIAS){
    if (!Object.prototype.hasOwnProperty.call(CAT_ALIAS, w)) continue;
    arr.push({ word: String(w), id: String(CAT_ALIAS[w]) });
  }
  arr.sort(function(a, b){ return b.word.length - a.word.length; });
  return arr;
})();

/** 金额单位字符（拼成正则字符类用）。 */
const UNIT_CHARS = AMOUNT_UNIT.map(function(u){ return String(u); }).join("");

/**
 * 中文数字字符集（**Unicode 转义**写死 —— 源码里不出现中文字面量）。
 * ⚠️ 码位与 `utils/core.js` 的 `CN_DIGIT` 同源（r52 教训：手抄码位容易写错）。
 */
const CN_NUM_CLASS = [0x96F6, 0x3007, 0x4E00, 0x4E8C, 0x4E24, 0x4E09, 0x56DB, 0x4E94, 0x516D,
                      0x4E03, 0x516B, 0x4E5D, 0x5341, 0x767E, 0x5343, 0x4E07]
  .map(function(c){ return String.fromCharCode(c); }).join("");

/* ==========================================================================
 * 1. 提示词（**本文件唯一允许出现中文的地方**）
 * ========================================================================== */

/**
 * 记账的**语音**抽取提示词（中文，机器指令）。
 *
 * ⚠️ **五条硬要求**（缺一条就会出现一类静默错误）：
 *   ① **只输出 JSON 对象**，不要解释、不要 Markdown 代码块；
 *   ② **抽不到就留空**，绝对不要推测或补全（错值比空值危险）；
 *   ③ **相对日期不要换算**（基准是设备本地日期，由客户端算）；
 *   ④ **分类只能从这 16 类里选**（集外分类 → 客户端映射到兜底类并显式说明 · B2.7）；
 *   ⑤ **金额原样输出**，不要换算单位。
 *
 * ⚠️ **分类名这一段是「写死的中文」**（不是从 i18n 拼的）→ 单测里有一条断言钉住
 *   「提示词里的 16 个分类名 == i18n 的 `cat`** → 改名时测试会红，不会悄悄漂。
 */
const LEDGER_EXTRACT_PROMPT = [
  "你从一段中文口语里抽取记账信息。只输出一个 JSON 对象，不要解释、不要 Markdown 代码块。",
  "字段：type(收入还是支出，只能是 expense 或 income)、amount(金额数字或字符串，没有就留空字符串)、",
  "category(分类名称，只能从下面这 16 个里选：餐饮、交通、购物、日用、居家、医疗、娱乐、通信、学习、人情、其他支出、工资、奖金、兼职、理财、其他收入；听不出来就留空字符串)、",
  "date(明确说出的日期，格式 YYYY-MM-DD；听到「今天」「昨天」「前天」这类相对日期就留空字符串，不要换算；没有就留空字符串)、",
  "note(备注字符串，没有就留空字符串)。",
  "规则：只输出听到的内容，抽不到的字段一律留空，绝对不要推测或补全；",
  "相对日期不要换算成具体日期；金额原样输出，不要换算单位；一次只记一笔。"
].join("");

/**
 * 记账的**识图**抽取提示词（中文，机器指令）。
 *
 * ⚠️ **小票必须取「合计 / 实付 / 应付」**（F04-B10：行金额之和 ≠ 应付金额）——
 *   这是本功能**最容易做错**的一条 → 提示词里明写。
 * ⚠️ **不是账单就直说**（F-04-AC-12：风景照 → `kind` = `unknown`，其余字段留空，**不编金额**）。
 */
const LEDGER_IMAGE_PROMPT = [
  "你从一张账单图片里抽取记账信息。只输出一个 JSON 对象，不要解释、不要 Markdown 代码块。",
  "字段：kind(素材类型，只能是 screenshot、receipt、unknown 之一)、",
  "type(收入还是支出，只能是 expense 或 income)、amount(金额数字或字符串，没有就留空字符串)、",
  "merchant(商户名称，没有就留空字符串)、",
  "category(分类名称，只能从下面这 16 个里选：餐饮、交通、购物、日用、居家、医疗、娱乐、通信、学习、人情、其他支出、工资、奖金、兼职、理财、其他收入；认不出来就留空字符串)、",
  "date(图片上的日期，格式 YYYY-MM-DD；没有就留空字符串)、",
  "note(备注字符串，没有就留空字符串)。",
  "规则：只输出图片里看得到的内容，抽不到的字段一律留空，绝对不要推测或补全；",
  "小票要取「合计」「实付」「应付」这类总额，不要把明细行金额加起来；",
  "如果图里没有账单信息，kind 输出 unknown，其余字段留空。"
].join("");

/** 取语音抽取提示词。 */
function buildExtractPrompt(){
  return LEDGER_EXTRACT_PROMPT;
}

/** 取识图抽取提示词。 */
function buildImagePrompt(){
  return LEDGER_IMAGE_PROMPT;
}

/* ==========================================================================
 * 2. 枚举与原因码
 * ========================================================================== */

/** 结算结果枚举（**与埋点白名单 `result` 逐字一致** → 跨源对账断言钉住）。 */
const LEDGER_RESULT = {
  OK: "ok",            // 模型主路径抽出字段
  FALLBACK: "fallback",// 模型失败 → 规则兜底抽出字段（**≠ 识别失败**）
  EMPTY: "empty",      // 识别成功但一个字段都没抽到（**不报 error**）
  ERROR: "error"       // **识别通道本身失败**（ASR / 网络）—— 由页面层上报
};

/** 素材类型枚举（**与埋点白名单 `kind` 逐字一致**）。 */
const LEDGER_KIND = {
  SCREENSHOT: "screenshot",
  RECEIPT: "receipt",
  UNKNOWN: "unknown"
};

/** 抽取原因码（页面拿它去 i18n 取文案 · **不在 L1 写中文**）。 */
const LEDGER_REASON = {
  AMOUNT_EMPTY: "amount_empty",
  AMOUNT_FORMAT: "amount_format",
  AMOUNT_RANGE: "amount_range",
  CATEGORY_MAPPED: "category_mapped",
  DATE_FUTURE: "date_future",
  DATE_INVALID: "date_invalid",
  NOTE_TOO_LONG: "note_too_long"
};

/* ==========================================================================
 * 3. 归一化的零件（纯函数）
 * ========================================================================== */

/** 模型返回 → 对象（**坏结构就当没抽到**，绝不抛异常）。 */
function toObject(raw){
  if (raw && typeof raw === "object" && !Array.isArray(raw)) return raw;
  if (typeof raw === "string"){
    let s = raw.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/, "").trim();
    const i = s.indexOf("{");
    const j = s.lastIndexOf("}");
    if (i >= 0 && j > i) s = s.slice(i, j + 1);
    try {
      const o = JSON.parse(s);
      if (o && typeof o === "object" && !Array.isArray(o)) return o;
    } catch(e){ /* 坏结构 → 走空值 */ }
  }
  return null;
}

/** 全角数字 / 全角标点 → 半角（**码位用转义写** → 源码里不出现任何中文）。 */
function toHalfWidth(s){
  const src = String(s);
  let out = "";
  for (let i = 0; i < src.length; i++){
    const c = src.charCodeAt(i);
    if (c >= 0xFF01 && c <= 0xFF5E) out += String.fromCharCode(c - 0xFEE0);   // 全角 ASCII → 半角
    else if (c === 0x3000) out += " ";                                          // 全角空格 → 半角空格
    else out += src.charAt(i);
  }
  return out;
}

/**
 * 货币符号的**码位**（`$` `€` `£` `¥` `￥`）。
 * ⚠️ **码位写成数字** → 源码里不出现任何非 ASCII 字面量。
 */
const CURRENCY_CODES = [0x24, 0x20AC, 0xA3, 0xA5, 0xFFE5];

/**
 * 金额清洗（**只清格式，不改数值** · F04-B5）。
 *   - 去货币符号与单位词 → `"¥1,288.00"` → `"1288.00"` → **128800 分**；
 *   - 去千分位逗号；
 *   - 全角数字 → 半角；
 *   - 纯中文数字 → 用 `core.cnToNum` 换算（ASR 会把数字转成中文 · F03-B6）。
 * @returns {string} 清洗后的金额文本（**不代表一定合法** → 还要过 `ledger.parseAmount`）
 */
function cleanAmountText(v){
  if (v == null) return "";
  let s = toHalfWidth(String(v));
  // 货币符号（**人民币符号也要去** · F04-B5）。
  for (let i = 0; i < CURRENCY_CODES.length; i++){
    s = s.split(String.fromCharCode(CURRENCY_CODES[i])).join("");
  }
  // 货币 / 单位词（**从 i18n 取**，本文件不写中文）。
  const words = AMOUNT_UNIT.concat((DATA.word && DATA.word.currencyWord) || []);
  for (let i = 0; i < words.length; i++){
    const w = String(words[i] || "");
    if (w) s = s.split(w).join("");
  }
  // 千分位与空白。
  s = s.replace(/,/g, "").replace(/\s+/g, "");
  // 纯中文数字 → 阿拉伯数字。
  if (s && new RegExp("^[" + CN_NUM_CLASS + "]+$").test(s)){
    const v2 = core.cnToNum(s);
    if (v2 != null) s = String(v2);
  }
  return s;
}

/**
 * 文本里的分类（**最长匹配优先**；同一个位置命中多个 → 取更长的那个）。
 * @returns {string} 分类 id；没找到 → `""`
 */
function matchCategory(text){
  const s = String(text == null ? "" : text);
  if (!s) return "";
  let bestId = "";
  let bestIdx = -1;
  let bestLen = 0;
  for (let i = 0; i < CAT_WORDS.length; i++){
    const w = CAT_WORDS[i];
    if (!w.word) continue;
    const idx = s.indexOf(w.word);
    if (idx < 0) continue;
    if (bestIdx < 0 || idx < bestIdx || (idx === bestIdx && w.word.length > bestLen)){
      bestId = w.id;
      bestIdx = idx;
      bestLen = w.word.length;
    }
  }
  return bestId;
}

/** 文本里找相对日期词（**最早出现的那个**）。 */
function matchRelativeWord(text){
  const s = String(text == null ? "" : text);
  if (!s) return null;
  const list = [
    { w: DATE_WORD.today, off: 0 },
    { w: DATE_WORD.yesterday, off: -1 },
    { w: DATE_WORD.dayBefore, off: -2 },
    { w: DATE_WORD.tomorrow, off: 1 }
  ];
  let best = null;
  let bestIdx = -1;
  for (let i = 0; i < list.length; i++){
    const it = list[i];
    if (!it.w) continue;
    const idx = s.indexOf(it.w);
    if (idx >= 0 && (bestIdx < 0 || idx < bestIdx)){ best = it; bestIdx = idx; }
  }
  return best;
}

/** 相对日期词 → 绝对日期（**按设备本地日期换算**）。 */
function shiftDate(iso, days){
  if (!ledger.isRealDate(iso)) return "";
  const d = new Date(String(iso) + "T00:00:00");
  if (!isFinite(d.getTime())) return "";
  d.setDate(d.getDate() + days);
  const p = function(n){ return (n < 10 ? "0" + n : String(n)); };
  return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
}

/** 拼一个合法 ISO（**不合法就返回空串** —— 宁可留空也不填假日期）。 */
function composeISO(y, mo, d){
  const yy = parseInt(y, 10);
  const mm = parseInt(mo, 10);
  const dd = parseInt(d, 10);
  if (!isFinite(yy) || !isFinite(mm) || !isFinite(dd)) return "";
  const p = function(n){ return (n < 10 ? "0" + n : String(n)); };
  const iso = yy + "-" + p(mm) + "-" + p(dd);
  return ledger.isRealDate(iso) ? iso : "";
}

/**
 * 模型给的日期 → 合法 ISO（**只做归一与校验，不做相对日期换算**）。
 *   - `"2026-10-24"` / `"2026/10/24"` / `"2026年10月24日"` → 原样；
 *   - `"10月24日"` → **补当前年份**（模型拿得到设备日期 → 它省略年份是格式问题，不是缺信息）；
 *   - 相对日期词 → **留空**（由客户端按设备本地日期算）。
 */
function normalizeISODate(s, todayISO){
  const str = String(s == null ? "" : s).trim();
  if (!str) return "";
  let m = str.match(/^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$/);
  if (m) return composeISO(m[1], m[2], m[3]);
  m = str.match(/^(\d{4})\u5e74(\d{1,2})\u6708(\d{1,2})\u65e5$/);
  if (m) return composeISO(m[1], m[2], m[3]);
  m = str.match(/^(\d{1,2})\u6708(\d{1,2})\u65e5$/);
  if (m){
    const y = todayISO ? String(todayISO).slice(0, 4) : "";
    if (!y) return "";
    return composeISO(y, m[1], m[2]);
  }
  return "";
}

/**
 * 文本里扫**绝对日期**（`2026-10-24` / `2026/10/24` / `10月24日`）。
 * ⚠️ **不锚定整句** —— 原文是口语（「10月24日买了50块」），日期只是其中一段。
 * @returns {{iso:string, text:string}} `text` = 命中的那段（备注清理要用）
 */
function findISODateInText(text, todayISO){
  const s = String(text == null ? "" : text);
  if (!s) return { iso:"", text:"" };
  let m = s.match(/(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})/);
  if (m) return { iso: composeISO(m[1], m[2], m[3]), text: m[0] };
  m = s.match(/(\d{1,2})\s*[\u6708]\s*(\d{1,2})\s*[\u65e5\u53f7]/);
  if (m){
    const y = todayISO ? String(todayISO).slice(0, 4) : "";
    if (!y) return { iso:"", text:"" };
    return { iso: composeISO(y, m[1], m[2]), text: m[0] };
  }
  return { iso:"", text:"" };
}

/**
 * 解析日期（**相对日期由客户端算；未来日期一律丢弃留空** · B3.4）。
 * @param {string} rawDate 模型给的日期（可能是空串 / 相对日期词）
 * @param {string} todayISO 设备本地的「今天」
 * @param {string} rawText 识别原文（模型没给日期时，用它扫相对日期词）
 * @returns {{date:string, code:string}} `code` 非空 → 有原因要跟用户说
 */
function resolveDate(rawDate, todayISO, rawText){
  const today = String(todayISO || "");
  const s = String(rawDate == null ? "" : rawDate).trim();
  // ① 模型给的是相对日期词 → 客户端换算（**模型不该换算，但模型偶尔会** → 兜住）。
  if (s){
    const rel = matchRelativeWord(s);
    if (rel){
      const iso = shiftDate(today, rel.off);
      if (!iso) return { date:"", code:LEDGER_REASON.DATE_INVALID };
      if (iso > today) return { date:"", code:LEDGER_REASON.DATE_FUTURE };
      return { date: iso, code:"" };
    }
  }
  // ② 模型给了绝对日期。
  if (s){
    const iso = normalizeISODate(s, today);
    if (!iso) return { date:"", code:LEDGER_REASON.DATE_INVALID };
    if (iso > today) return { date:"", code:LEDGER_REASON.DATE_FUTURE };
    return { date: iso, code:"" };
  }
  // ③ 模型没给 → 扫原文（**相对日期词优先，其次绝对日期**；基准是设备本地日期）。
  const rel2 = matchRelativeWord(rawText);
  if (rel2){
    const iso = shiftDate(today, rel2.off);
    if (!iso) return { date:"", code:LEDGER_REASON.DATE_INVALID };
    if (iso > today) return { date:"", code:LEDGER_REASON.DATE_FUTURE };
    return { date: iso, code:"" };
  }
  const abs2 = findISODateInText(rawText, today);
  if (abs2.iso){
    if (abs2.iso > today) return { date:"", code:LEDGER_REASON.DATE_FUTURE };
    return { date: abs2.iso, code:"" };
  }
  return { date:"", code:"" };
}

/**
 * 解析分类（**集外 → 兜底类 + `mapped = true`** · B2.7）。
 *   ① 模型直接给分类 id → 用它；
 *   ② 模型给分类名（中文）→ 查 i18n 的 `cat`；
 *   ③ 模型给的名字里含某个分类名 / 别名 → 用它；
 *   ④ 模型**没给** → 扫原文关键词；
 *   ⑤ 还是没有 → **映射到兜底类**（`otherExpense` / `otherIncome`）。
 */
function resolveCategory(rawCat, type, rawText){
  const s = String(rawCat == null ? "" : rawCat).trim();
  if (s){
    if (ledger.isCategory(s, type)) return { id: s, mapped: false };
    const byName = CAT_BY_NAME[s];
    if (byName && ledger.isCategory(byName, type)) return { id: byName, mapped: false };
    const hit = matchCategory(s);
    if (hit && ledger.isCategory(hit, type)) return { id: hit, mapped: false };
    // ⚠️ **集外分类 → 兜底**（不猜、不写集外分类）。
    return ledger.normalizeCategory("", type);
  }
  const hit2 = matchCategory(rawText);
  if (hit2 && ledger.isCategory(hit2, type)) return { id: hit2, mapped: false };
  return ledger.normalizeCategory("", type);
}

/** 备注归一（**超长就留空**，不静默截断）。 */
function normalizeNote(rawNote){
  const s = String(rawNote == null ? "" : rawNote).trim();
  if (!s) return { text:"", code:"" };
  if (s.length > ledger.LEDGER_NOTE_MAX) return { text:"", code:LEDGER_REASON.NOTE_TOO_LONG };
  return { text: s, code:"" };
}

/* ==========================================================================
 * 4. 归一化：模型返回 → 可回填的字段
 * ========================================================================== */

/**
 * 语音抽取结果归一化（**大模型主路径**）。
 *
 * @param {Object|string} raw 模型返回的**原始**对象（或 JSON 字符串；坏结构 → 全部留空）
 * @param {string} [todayISO] 设备本地的「今天」（**相对日期按它算**；缺省 = 当前时刻）
 * @param {string} [rawText] 识别原文（**模型没给日期时用它扫相对日期词**）
 * @returns {{type:string, amountFen:number, categoryId:string, categoryMapped:boolean,
 *            date:string, note:string, rawText:string,
 *            reasons:Array<{field:string, code:string}>}}
 *   - `amountFen` = 0 → **没抽到**（页面显示留空 + 说明原因）
 *   - `categoryMapped` = true → 集外 / 没抽到分类，**已归到兜底类**（B2.7）
 *   - `date` = `""` → 没抽到 / 是未来日期（**丢弃留空** · B3.4）
 */
function parseExtract(raw, todayISO, rawText){
  return parseCommon(raw, todayISO, rawText, false);
}

/**
 * 识图抽取结果归一化（**大模型主路径**）。
 *
 * ⚠️ **比语音多两件事**：
 *   ① 返回 `kind`（素材类型：账单截图 / 纸质小票 / 不确定）；
 *   ② **备注带出商户名**（`note` 为空且有 `merchant` 时 → 备注 = 商户名 · F-04-AC-07）。
 *
 * @param {Object|string} raw 模型返回的原始对象
 * @param {string} [todayISO]
 * @param {string} [rawText]
 * @returns {Object} 同 `parseExtract`，**外加 `kind`**
 */
function parseImageExtract(raw, todayISO, rawText){
  return parseCommon(raw, todayISO, rawText, true);
}

/** `parseExtract` / `parseImageExtract` 的共同实现。 */
function parseCommon(raw, todayISO, rawText, isImage){
  const src = toObject(raw);
  const today = String(todayISO || ledger.todayISO());
  const text = (rawText == null) ? "" : String(rawText);
  const reasons = [];
  const out = {
    type: ledger.LEDGER_TYPE_EXPENSE,
    amountFen: 0,
    categoryId: ledger.defaultCategoryId(ledger.LEDGER_TYPE_EXPENSE),
    categoryMapped: false,
    date: "",
    note: "",
    rawText: text,
    reasons: reasons
  };
  if (isImage) out.kind = LEDGER_KIND.UNKNOWN;
  // ⚠️ **坏结构 → 当作「什么都没抽到」**（字段全留空 + 说明原因），**不抛异常**。
  const model = src || {};

  // ① 收支（B1.1：认不出来按「支出」—— 与手动表单的默认值一致）。
  const t = String(model.type == null ? "" : model.type).trim().toLowerCase();
  out.type = (t === "income") ? ledger.LEDGER_TYPE_INCOME : ledger.LEDGER_TYPE_EXPENSE;

  // ② 金额（**抽不准就留空** → `amountFen = 0` + 原因）。
  const amtText = cleanAmountText(model.amount);
  if (!amtText){
    reasons.push({ field:"amount", code:LEDGER_REASON.AMOUNT_EMPTY });
  } else {
    const p = ledger.parseAmount(amtText);
    if (p.ok) out.amountFen = p.fen;
    else reasons.push({ field:"amount", code:p.err });
  }

  // ③ 分类（**集外 → 兜底类 + mapped** · B2.7）。
  const cat = resolveCategory(model.category, out.type, text);
  out.categoryId = cat.id;
  out.categoryMapped = cat.mapped;
  if (cat.mapped) reasons.push({ field:"category", code:LEDGER_REASON.CATEGORY_MAPPED });

  // ④ 日期（**未来日期丢弃留空** · B3.4）。
  const dv = resolveDate(model.date, today, text);
  out.date = dv.date;
  if (dv.code) reasons.push({ field:"date", code:dv.code });

  // ⑤ 备注（**超长留空**；识图时**商户名兜底** · F-04-AC-07）。
  let note = normalizeNote(model.note);
  if (!note.text && isImage){
    const merchant = String(model.merchant == null ? "" : model.merchant).trim();
    if (merchant) note = normalizeNote(merchant);
  }
  out.note = note.text;
  if (note.code) reasons.push({ field:"note", code:note.code });

  // ⑥ 素材类型（**闭集**：screenshot / receipt / unknown）。
  if (isImage){
    const k = String(model.kind == null ? "" : model.kind).trim().toLowerCase();
    if (k === LEDGER_KIND.SCREENSHOT || k === LEDGER_KIND.RECEIPT) out.kind = k;
    else out.kind = LEDGER_KIND.UNKNOWN;
  }
  return out;
}

/* ==========================================================================
 * 5. 规则兜底（大模型失败 / 坏结构时接管 · B4.4 / F03-B14）
 * ========================================================================== */

/** 把日期片段摘掉（**否则「2026-10-24」里的数字会被当成金额**）。 */
function stripDateParts(text){
  let t = String(text == null ? "" : text);
  t = t.replace(/\d{4}\s*[-/]\s*\d{1,2}\s*[-/]\s*\d{1,2}/g, " ");        // 2026-10-24
  t = t.replace(/\d{1,2}\s*[\u6708]\s*\d{1,2}\s*[\u65e5\u53f7]/g, " ");    // 10月25日
  t = t.replace(/\d{1,2}\s*[\u6708\u5e74]/g, " ");                        // 10月 / 2026年
  return t;
}

/**
 * 匹配片段后面若紧跟单位词（「五十**块**」）→ 一并算进「抽到的金额片段」。
 * ⚠️ **备注清理要用**：只抹掉「五十」而留下「块」→ 备注变成「买花 块」（脏）。
 */
function withTrailingUnit(t, m, unitList){
  const idx = m.index;
  const after = t.slice(idx + m[0].length);
  for (let i = 0; i < unitList.length; i++){
    const u = String(unitList[i] || "");
    if (u && after.indexOf(u) === 0) return m[0] + u;
  }
  return m[0];
}

/**
 * 兜底抽金额（**中文口语**：「二十三块五」= 23.5 元）。
 * ⚠️ **顺序很重要**：「23块5」这种「块 + 一位数字」= 23.5（口语里「块五」= 5 毛），
 *   认错了会差 10 倍 → 所以**先试它**，再试普通数字。
 * @returns {{fen:number, seen:boolean, code:string, text:string}}
 */
function fallbackAmount(text){
  const t = stripDateParts(text);
  if (!t.trim()) return { fen:0, seen:false, code:"", text:"" };
  const cnClass = CN_NUM_CLASS;
  const unitCls = UNIT_CHARS;
  // ① 「23块5」/「23块 5」→ 23.5
  if (unitCls){
    const reBlock = new RegExp("(\\d+)\\s*([" + unitCls + "])\\s*(\\d)");
    let m = t.match(reBlock);
    if (m){
      const dec = m[1] + "." + m[3];
      const p = ledger.parseAmount(dec);
      return { fen: p.ok ? p.fen : 0, seen:true, code: p.ok ? "" : p.err, text: withTrailingUnit(t, m, AMOUNT_UNIT) };
    }
    // ② 「二十三块五」→ 23.5
    const reCn = new RegExp("([" + cnClass + "]+)\\s*([" + unitCls + "])\\s*([" + cnClass + "])");
    m = t.match(reCn);
    if (m){
      const base = core.cnToNum(m[1]);
      const digit = core.cnToNum(m[3]);
      if (base != null && digit != null && digit >= 0 && digit < 10){
        const dec = String(base) + "." + String(digit);
        const p = ledger.parseAmount(dec);
        return { fen: p.ok ? p.fen : 0, seen:true, code: p.ok ? "" : p.err, text: withTrailingUnit(t, m, AMOUNT_UNIT) };
      }
    }
  }
  // ③ 阿拉伯数字。
  let m = t.match(/(\d+(?:\.\d+)?)/);
  if (m){
    const p = ledger.parseAmount(m[1]);
    return { fen: p.ok ? p.fen : 0, seen:true, code: p.ok ? "" : p.err, text: withTrailingUnit(t, m, AMOUNT_UNIT) };
  }
  // ④ 中文数字（「五十」= 50 · F03-B6：ASR 会把数字转成中文）。
  m = t.match(new RegExp("([" + cnClass + "]+)"));
  if (m){
    const v = core.cnToNum(m[1]);
    if (v != null){
      const p = ledger.parseAmount(String(v));
      return { fen: p.ok ? p.fen : 0, seen:true, code: p.ok ? "" : p.err, text: withTrailingUnit(t, m, AMOUNT_UNIT) };
    }
  }
  return { fen:0, seen:false, code:"", text:"" };
}

/** 原文里是不是在讲收入。 */
function matchIncome(text){
  const s = String(text == null ? "" : text);
  for (let i = 0; i < INCOME_WORD.length; i++){
    const w = String(INCOME_WORD[i] || "");
    if (w && s.indexOf(w) >= 0) return true;
  }
  return false;
}

/**
 * 备注里要抹掉的标点（**码位写成数字** → 源码里不出现任何中文标点）。
 * ⚠️ 包含中文标点（，、。！？…）与常见 ASCII 标点 → 抹掉后只留内容。
 */
const NOTE_PUNCT = (function(){
  const codes = [0x2C, 0x2E, 0x21, 0x3F, 0x3B, 0x3A, 0x27, 0x22, 0x28, 0x29, 0x5B, 0x5D, 0x7B, 0x7D,
                 0xFF0C, 0x3002, 0xFF01, 0xFF1F, 0xFF1B, 0xFF1A, 0x3001,
                 0x201C, 0x201D, 0x2018, 0x2019, 0x300A, 0x300B, 0x3010, 0x3011, 0xFF08, 0xFF09];
  const set = {};
  codes.forEach(function(c){ set[String.fromCharCode(c)] = true; });
  return set;
})();

/** 抹掉标点与多余空白（**只影响备注**）。 */
function stripNotePunct(s){
  const src = String(s);
  let out = "";
  for (let i = 0; i < src.length; i++){
    const cc = src.charCodeAt(i);
    if (cc === 32 || cc === 9 || cc === 10 || cc === 13){ out += " "; continue; }
    if (NOTE_PUNCT[src.charAt(i)]){ out += " "; continue; }
    out += src.charAt(i);
  }
  return out.trim();
}

/**
 * 兜底抽备注（**只抹日期词、金额片段与虚词** —— 用户自己说的内容一律留着）。
 */
function fallbackNote(text, amountText, dateWord){
  let t = String(text == null ? "" : text);
  if (dateWord) t = t.split(dateWord).join(" ");
  if (amountText) t = t.split(amountText).join(" ");
  for (let i = 0; i < FILLER_WORD.length; i++){
    const w = String(FILLER_WORD[i] || "");
    if (w) t = t.split(w).join(" ");
  }
  t = stripNotePunct(t);
  if (!t) return "";
  if (t.length > ledger.LEDGER_NOTE_MAX) return "";   // 太长 → 留空（抽不准就留空）
  return t;
}

/**
 * 规则兜底：从中文口语文本里抽金额 / 日期 / 分类 / 备注。
 * ⚠️ **抽不准就留空** —— 绝不填「看起来很合理的错值」。
 *
 * @param {string} text 识别原文
 * @param {string} [todayISO] 设备本地的「今天」（**相对日期按它算**；缺省 = 当前时刻）
 * @returns {{type:string, amountFen:number, categoryId:string, categoryMapped:boolean,
 *            date:string, note:string, reasons:Array}}
 *   - `amountFen` = 0 → 没抽到金额；
 *   - `categoryId` = 兜底类且 `categoryMapped = true` → 没认出分类（B2.7）。
 */
function ruleFallback(text, todayISO){
  const s = String(text == null ? "" : text);
  const today = String(todayISO || ledger.todayISO());
  const reasons = [];
  const out = {
    type: ledger.LEDGER_TYPE_EXPENSE,
    amountFen: 0,
    categoryId: ledger.defaultCategoryId(ledger.LEDGER_TYPE_EXPENSE),
    categoryMapped: false,
    date: "",
    note: "",
    reasons: reasons
  };
  if (!s.trim()) return out;

  // ① 收支。
  out.type = matchIncome(s) ? ledger.LEDGER_TYPE_INCOME : ledger.LEDGER_TYPE_EXPENSE;

  // ② 金额。
  const amt = fallbackAmount(s);
  out.amountFen = amt.fen;
  if (!amt.fen){
    reasons.push({ field:"amount", code: amt.seen ? (amt.code || LEDGER_REASON.AMOUNT_FORMAT) : LEDGER_REASON.AMOUNT_EMPTY });
  }

  // ③ 分类（**认不出就归兜底类** · B2.7）。
  const hit = matchCategory(s);
  if (hit && ledger.isCategory(hit, out.type)){
    out.categoryId = hit;
  } else {
    out.categoryId = ledger.defaultCategoryId(out.type);
    out.categoryMapped = true;
    reasons.push({ field:"category", code:LEDGER_REASON.CATEGORY_MAPPED });
  }

  // ④ 日期（**相对日期按设备本地日期算；未来日期丢弃** · B3.4）。
  const rel = matchRelativeWord(s);
  let dateWord = "";
  let dateText = "";
  if (rel){
    dateWord = rel.w;
    const iso = shiftDate(today, rel.off);
    if (!iso) reasons.push({ field:"date", code:LEDGER_REASON.DATE_INVALID });
    else if (iso > today) reasons.push({ field:"date", code:LEDGER_REASON.DATE_FUTURE });
    else out.date = iso;
  } else {
    const abs = findISODateInText(s, today);
    if (abs.iso){
      dateText = abs.text;
      if (abs.iso > today) reasons.push({ field:"date", code:LEDGER_REASON.DATE_FUTURE });
      else out.date = abs.iso;
    }
  }

  // ⑤ 备注。
  out.note = fallbackNote(s, amt.text, dateWord || dateText);
  return out;
}

module.exports = {
  // 提示词
  LEDGER_EXTRACT_PROMPT: LEDGER_EXTRACT_PROMPT,
  LEDGER_IMAGE_PROMPT: LEDGER_IMAGE_PROMPT,
  buildExtractPrompt: buildExtractPrompt,
  buildImagePrompt: buildImagePrompt,
  // 归一化
  parseExtract: parseExtract,
  parseImageExtract: parseImageExtract,
  // 规则兜底
  ruleFallback: ruleFallback,
  // 枚举与原因码（**供埋点与 i18n 对账**）
  LEDGER_RESULT: LEDGER_RESULT,
  LEDGER_KIND: LEDGER_KIND,
  LEDGER_REASON: LEDGER_REASON
};
