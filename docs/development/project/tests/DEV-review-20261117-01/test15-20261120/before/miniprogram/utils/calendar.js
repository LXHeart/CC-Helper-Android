/**
 * 自绘日历（纯函数层，PRD §5.2 F2.2 / §14.4「自建日历 display:grid + gap」）
 * ============================================================================
 * ⚠️ **为什么不用原生 `<picker mode="date">`**：
 *   原型的日历是**自绘**的（`.cd-cell` 类名、翻页年界 [1900, 9999]、生产/开封目标拒绝未来日期、
 *   直填目标允许未来日期、允许早于今天）。这些口径**在原生 picker 里表达不出来**
 *   → 直接照搬原型实现（flex 逐格计算），而不是换成原生控件。
 *
 * ⚠️ **WXSS 没有 grid 的稳定支持**（§14.4：改 flex 布局逐格计算）→
 *   这里**只产出数据**，布局由 WXML 用 flex 渲染。
 *
 * ⚠️ **年界 [1900, 9999]**（§6.4 / §14.5 L3 第 11 行）：
 *   翻页到 1900 之前 → 夹回 1900-01；9999 之后 → 夹回 9999-12。
 *
 * ⚠️ **类名必须叫 `.cd-cell`**（不是 `.cal-cell` —— 那是早期脱钩的旧名，DoD 48）。
 *
 * ⚠️ 本文件**不依赖 `wx`**（纯函数）→ 可在 Node 里直接测。
 */
"use strict";

const core = require("./core.js");

/** 年下界 / 上界（§6.4）。 */
const MIN_YEAR = 1900;
const MAX_YEAR = 9999;

/**
 * 生成某个月的日历格子（**6 行 × 7 列**，共 42 格，含上下月补位）。
 *
 * @param {number} year
 * @param {number} month 0–11
 * @param {Object} opts `{selectedISO, allowFuture, allowPast}`
 *   - `allowFuture`：是否允许选未来日期（生产 / 开封日期 → false；直填到期日 → true）
 *   - `allowPast`：是否允许选过去的日期（直填到期日 → true，可如实记录已过期；生产/开封 → 也允许，
 *                    因为「生产日期在昨天」是合法的；真正被禁的是**未来**）
 * @returns {Array<{iso:string, d:number, inMonth:boolean, selected:boolean, disabled:boolean, cls:string}>}
 */
function monthCells(year, month, opts){
  const o = opts || {};
  const todayISO = core.toISO(core.today());
  const first = new Date(year, month, 1);
  const startWd = first.getDay();                       // 0 = 周日
  const daysInMonth = new Date(year, month + 1, 0).getDate();
  const prevDays = new Date(year, month, 0).getDate();
  const cells = [];
  for (let i = 0; i < 42; i++){
    const dayIdx = i - startWd + 1;                     // 本月第几天（可能 ≤0 或 >月末）
    let d, m, y;
    if (dayIdx < 1){
      d = prevDays + dayIdx; m = month - 1; y = year;    // 上月补位
    } else if (dayIdx > daysInMonth){
      d = dayIdx - daysInMonth; m = month + 1; y = year; // 下月补位
    } else {
      d = dayIdx; m = month; y = year;
    }
    if (m < 0){ m += 12; y -= 1; }
    if (m > 11){ m -= 12; y += 1; }
    const date = new Date(y, m, d);
    const iso = core.toISO(date);
    const future = iso > todayISO;
    // ⚠️ **每一格同时查「年份界」与「字段日期规则」**（2026-10-25 审查 CR-016）：
    //   翻页被夹在 [1900, 9999]，但**补位格**属于相邻月 → `1900-01` 视图里的 `1899-12-31`、
    //   `9999-12` 视图里的 `10000-01-01…` 此前只按「未来」判 disabled → 下界补位格可选、
    //   直填目标（允许未来）的上界补位格也可选 → 选出去的是**越界日期**
    //   （`10000-01-01` 还是 5 位年份串，`validDirectExpiry` 的 `^\d{4}` 直接拒 → 保存时才报
    //   「该日期不存在」，用户在日历里却看不出哪里不对）。
    //   → 越界年份**无论目标**一律 disabled；「未来」规则仍只对生产 / 开封目标生效。
    const outOfRange = y < MIN_YEAR || y > MAX_YEAR;
    const disabled = outOfRange || ((o.allowFuture === false) ? future : false);
    cells.push({
      iso: iso,
      d: d,
      inMonth: (m === month && y === year),
      selected: o.selectedISO === iso,
      disabled: disabled,
      // ⚠️ **类名与 WXML 输出一致**（DoD 48）：`.cd-cell` + 状态类
      cls: "cd-cell" + (o.selectedISO === iso ? " on" : "") + (disabled ? " disabled" : "") +
           ((m === month && y === year) ? "" : " out")
    });
  }
  return cells;
}

/**
 * 翻页（返回新的年 / 月；**夹在 [1900, 9999] 内**）。
 * @param {number} year @param {number} month @param {number} delta -1 / +1
 */
function shiftMonth(year, month, delta){
  let y = year, m = month + delta;
  while (m < 0){ m += 12; y -= 1; }
  while (m > 11){ m -= 12; y += 1; }
  if (y < MIN_YEAR) return { year: MIN_YEAR, month: 0 };
  if (y > MAX_YEAR) return { year: MAX_YEAR, month: 11 };
  return { year: y, month: m };
}

/** 翻页是否还能继续（到边界就停）。 */
function canShift(year, month, delta){
  if (delta < 0) return !(year <= MIN_YEAR && month === 0);
  return !(year >= MAX_YEAR && month === 11);
}

/**
 * 某个 ISO 日期在给定目标规则下**能否被选中**（CR-016 · 选择处理的防御判读）。
 * ⚠️ 与 `monthCells` 的 disabled 口径**同源**：真实日历日 + 年 ∈ [1900, 9999] + 字段日期规则
 *   （`allowFuture === false` → 不得晚于今天）。页面的 `onCalPick` 在查格子 `disabled` 之外
 *   再调一次本函数 —— 格子数据来自 setData 镜像，防御判读不依赖它。
 * @param {string} iso
 * @param {Object} opts `{allowFuture}`
 */
function isSelectable(iso, opts){
  const o = opts || {};
  if (!core.validDirectExpiry(iso)) return false;          // 非真实日历日 / 年份越界 / 5 位年份串
  if (o.allowFuture === false && iso > core.toISO(core.today())) return false;
  return true;
}

module.exports = {
  MIN_YEAR: MIN_YEAR,
  MAX_YEAR: MAX_YEAR,
  monthCells: monthCells,
  shiftMonth: shiftMonth,
  canShift: canShift,
  isSelectable: isSelectable
};
