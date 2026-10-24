/**
 * 提醒扫描（PRD §5.6 / §7.4）—— **存储层**（它要写盘）
 * ============================================================================
 * ⚠️ **判定部分在 L1**（`reachedBuckets` / `alertBucket` / `hasBit` / `addBit`），
 *   这里只做「**扫描 + 置位 + 落盘**」—— 因为置位会改 `item.alerted` → **必须写盘**。
 *
 * **档位用「区间」而非「点集」**（§5.6）：剩余天数 ≤ 档位值即视为到达该档位。
 *   - 同一物品同一档位**只提醒一次**（去重位持久化在 `item.alerted`）；
 *   - 一次扫描**只发一条**提醒（取最紧迫档位），越过的档位**一并置位**、**不补发**。
 *   → 跨档打开不会漏提醒，也不会轰炸。
 *
 * ⚠️ **内部状态写入是静默的**（`save(db, true)`）：
 *   失败时宁可下次多提醒一次（**宁可多提醒不可漏提醒**），
 *   也不要让用户仅因为打开应用就弹一条「保存失败，请重试」（那是在说一件用户没做的事）。
 *   ⚠️ quiet 的 fail 分支**必须 console.warn**（`storage.save` 已保证）。
 */
"use strict";

const core = require("./core.js");
const storage = require("./storage.js");

/**
 * 扫描提醒（置位去重位，返回**本次新触发**的提醒列表）。
 * @returns {Array} 新触发的提醒（装饰后的物品）
 */
function scanAlerts(){
  const db = core.getDB();
  const fresh = [];
  let changed = false;
  // 提醒关闭时：照常记录 alerted（保证重新开启后**不补发历史提醒**），但不产生任何提示
  for (const it of db.items){
    const d = core.decorate(it);
    if (d.status === "invalid") continue;
    const reached = core.reachedBuckets(d.days, db.threshold);
    if (!reached.length) continue;
    let fire = null;
    for (const ch of reached){                 // 顺序：最紧迫在前
      if (core.hasBit(it.alerted, ch)) continue;
      it.alerted = core.addBit(it.alerted, ch);
      changed = true;
      if (!fire) fire = ch;                     // 一次扫描只发一条提醒（取最紧迫档位）
    }
    if (fire && db.notify) fresh.push(d);       // 其余越过的档位静默置位，不补发
  }
  if (changed) storage.save(db, true);          // ⚠️ 静默写（内部状态）
  return fresh;
}

/**
 * 扫描终局提示（对「先别提醒」过、且已过期的物品做**一次**终局提示，然后归档）。
 * @returns {Array} 终局提示列表
 */
function scanFinals(){
  const db = core.getDB();
  const finals = [];
  if (!db.notify) return finals;
  let changed = false;
  for (const it of db.items){
    if (!it.ackAt) continue;                    // 只对「先别提醒」过的物品做终局提示
    if (it.handledAt) continue;                 // 已提示过 → 不再提示
    const d = core.decorate(it);
    if (d.status !== "expired") continue;       // 还没到期 → 等到期那天
    it.handledAt = Date.now();
    changed = true;
    finals.push(d);
  }
  if (changed) storage.save(db, true);          // ⚠️ 静默写（内部状态）
  return finals;
}

/**
 * 进入工具时的一次性提醒流程（对应原型的 `enterExpiryTool`）。
 *
 * ⚠️ **必须是同步的**（原型 `enterExpiryTool()` 就是同步的：`scanAlerts()` → `scanFinals()`）：
 *   这里**曾经**把结果包成 Promise 返回，而**两个页面都当同步对象用**
 *   （`scan.finals.length` / `scan.finals.map(...)`）→
 *   `scan.finals` 是 **undefined** → `.map` / `.length` 直接抛
 *   → **提醒中心页整页渲染不出来**、首页的扫描提示也抛异常（实测 L2 抓到的真 bug）。
 *
 * @returns {{alerts:Array, finals:Array}} 本次新触发的提醒 + 终局提示
 */
function scanAll(){
  const freshAlerts = scanAlerts();
  const freshFinals = scanFinals();
  return { alerts: freshAlerts, finals: freshFinals };
}

module.exports = {
  scanAlerts: scanAlerts,
  scanFinals: scanFinals,
  scanAll: scanAll
};
