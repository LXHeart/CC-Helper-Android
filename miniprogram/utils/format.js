/**
 * 展示层格式化（页面层专用；**纯函数**，不依赖 `wx`）
 * ============================================================================
 * ⚠️ **为什么要有这一层**：
 *   L1 纯逻辑层（`utils/core.js`）里带中文（`fmtRemain` / `daysParts` / `TOOLS` …），
 *   而 A2 钉死它**零改动**（必须是 `prototype/core.js` 的逐字节副本）。
 *   → 页面层**不直接渲染** L1 的中文字符串，而是用这里的函数 + **i18n 字典**重新拼装，
 *   这样「用户可见文案全走 i18n 字典」这条纪律不被 L1 层破掉。
 *
 * ⚠️ **漂移风险**：这里的 `remainParts` 与 L1 的 `daysParts` 是同一套规则的两份实现 →
 *   `miniprogram/tests/format.test.js` 有一条断言**逐日比对两者输出**，
 *   规则一改而另一边没跟上 → **单测立刻红**。
 *
 * ⚠️ **所有函数都是纯函数**（同样的入参永远得到同样的结果）→ 可直接测。
 */
"use strict";

const core = require("./core.js");
const i18n = require("../i18n/index.js");

/** 取 i18n 命名空间（页面用）。 */
function ns(name){ return i18n.ns(name); }

/**
 * 设置导航栏标题（**文案走 i18n**）。
 * ⚠️ `app.json` 的 `navigationBarTitleText` 只是**默认值**（平台清单是静态 JSON，
 *   没法调函数）→ 每个页面在 onLoad 时用 i18n 覆盖一次，
 *   这样「用户可见文案全走 i18n 字典」这条纪律在标题上也成立。
 */
function setNavTitle(key){
  try{ wx.setNavigationBarTitle({ title: i18n.t(key) }); }catch(e){}
}

/**
 * 剩余天数的呈现拆分（与 L1 `daysParts` 同规则，文案来自 i18n）。
 * @param {number|null} d 剩余天数
 * @param {Object} L `i18n.ns("unit")`
 * @returns {{num:string, unit:string}}
 */
function remainParts(d, L){
  const u = L || i18n.ns("unit");
  // ⚠️ **形状必须与 L1 的 `daysParts` 逐字一致**（数字位 + 单位位）：
  //   无效日期 = 数字位「—」+ 单位位「日期无效」（`miniprogram/tests/` 逐条比对守着）。
  if (d === null || d === undefined) return { num: u.dash, unit: u.invalid };
  if (d < 0) return { num: String(Math.abs(d)), unit: u.daysAgo };
  if (d === 0) return { num: u.today, unit: u.dueToday };
  if (d >= 365){
    const y = Math.floor(d / 365), r = d % 365;
    return { num: String(y), unit: r ? (u.year + r + u.day) : u.year };
  }
  return { num: String(d), unit: u.day };
}

/**
 * 剩余天数的**副标题**（对应 L1 的 `fmtRemain`；PRD DoD 25② / §5.3）。
 * ⚠️ **页面层不直接渲染 L1 的中文字符串**（见文件头）→ 这里用 i18n 字典重新拼装。
 * ⚠️ **口径必须与 L1 `fmtRemain` 逐条一致**（L1 侧那份带中文、不能直接用）：
 *   无效 → 「日期无效」；过期 → 「已过期 N 天」；今天到期 → 「今天到期」；
 *   ≥365 天 → 「N 年 M 天」（整年 → 「N 年」）；否则 → 「N 天」。
 * ⚠️ **空格也在规格里**（原型 `fmtRemain` = `"已过期 " + n + " 天"`）→
 *   字典里必须自带空格，不能靠拼接时补（DoD 25：出现第四种措辞即判不通过）。
 * @param {number|null} d 剩余天数
 * @param {Object} [L] `i18n.ns("unit")`
 * @returns {string}
 */
function remainSub(d, L){
  const u = L || i18n.ns("unit");
  if (d === null || d === undefined) return u.invalid;
  if (d < 0) return i18n.fmt(u.subExpired, { n: Math.abs(d) });
  if (d === 0) return u.subToday;
  if (d >= 365){
    const y = Math.floor(d / 365), r = d % 365;
    return r ? i18n.fmt(u.subYears, { y: y, d: r }) : i18n.fmt(u.subYearsOnly, { y: y });
  }
  return i18n.fmt(u.subDays, { n: d });
}

/**
 * 内置分类的展示名（**默认三类走 i18n**；用户自建分类用用户自己的名字）。
 * @param {Object} cat 分类对象
 */
function catName(cat){
  if (!cat) return i18n.ns("builtin").unclassified;
  const B = i18n.ns("builtin");
  if (cat.id === "c_cos") return B.catCos;
  if (cat.id === "c_food") return B.catFood;
  if (cat.id === "c_med") return B.catMed;
  return cat.name || B.unclassified;
}

/**
 * 内置工具的展示名与说明（**工具注册表在 L1，展示文案走 i18n**）。
 * @param {Object} tool `core.TOOLS` 里的一条
 */
function toolText(tool){
  const B = i18n.ns("builtin");
  if (!tool) return { name: "", desc: "" };
  if (tool.id === "expiry") return { name: B.toolExpiry.name, desc: B.toolExpiry.desc };
  if (tool.id === "ledger") return { name: B.toolLedger.name, desc: B.toolLedger.desc };
  // ⚠️ **r62 · 待办**（待办模块 PRD F-08）：工具箱卡片要用 i18n 里的展示名，
  //   **不得**直接用注册表里的中文（L1 层的展示名只作兜底）。
  if (tool.id === "todo") return { name: B.toolTodo.name, desc: B.toolTodo.desc };
  if (tool.id === "countdown") return { name: B.toolCountdown.name, desc: B.toolCountdown.desc };
  return { name: tool.name || "", desc: tool.desc || "" };
}

/** 期限文案的单位后缀（保质期 / 开封后期限）。 */
function shelfText(v, u, L){
  const u2 = L || i18n.ns("unit");
  const n = Number(v || 0);
  if (u === "y") return n + u2.year;
  if (u === "m") return n + u2.month;
  return n + u2.day;
}

/**
 * 列表可见性 + 排序（§5.1 F5）：
 * ① 已到期 → 即将到期 → 时间充足（分组置顶，组内按剩余天数升序）；
 * ② 剩余天数相同按创建时间倒序；
 * ③ 「日期无效」排最后。
 */
function visibleItems(items, catFilter, statusFilter){
  const rank = { expired: 0, expiring: 1, normal: 2, invalid: 3 };
  return items.filter(function(it){
    if (catFilter && catFilter !== "all" && it.cat !== catFilter) return false;
    if (statusFilter && statusFilter !== "all" && it.status !== statusFilter) return false;
    return true;
  }).sort(function(a, b){
    const ra = rank[a.status] === undefined ? 3 : rank[a.status];
    const rb = rank[b.status] === undefined ? 3 : rank[b.status];
    if (ra !== rb) return ra - rb;
    const da = a.days === null || a.days === undefined ? Number.MAX_SAFE_INTEGER : a.days;
    const db = b.days === null || b.days === undefined ? Number.MAX_SAFE_INTEGER : b.days;
    if (da !== db) return da - db;
    return (b.createdAt || 0) - (a.createdAt || 0);
  });
}

/** 状态 → i18n 文案键（页面用 `L[... ]` 取）。 */
function statusKey(st){
  if (st === "expired") return "statusExpired";
  if (st === "expiring") return "statusExpiring";
  if (st === "normal") return "statusNormal";
  return "statusInvalid";
}

module.exports = {
  ns: ns,
  setNavTitle: setNavTitle,
  remainParts: remainParts,
  remainSub: remainSub,
  catName: catName,
  toolText: toolText,
  shelfText: shelfText,
  visibleItems: visibleItems,
  statusKey: statusKey,
  core: core
};
