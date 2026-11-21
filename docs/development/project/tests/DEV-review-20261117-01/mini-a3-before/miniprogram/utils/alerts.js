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
 * **置位与落盘的时序（CR-002 收口 · r1 复审）—— 乐观更新 + 排队复核重放**：
 *   `scanAlerts()/scanFinals()` 必须同步返回提示列表（页面当同步对象用），但「同步置位 +
 *   只把 save 排队」曾是全仓唯一在队列任务外改共享内存的写：用户任务失败回滚快照时会把
 *   置位连带抹掉（去重位/handledAt 丢失 → 重复提醒）。现在置位分两段：
 *   ① **同步段**（`passAlerts`/`passFinals`）乐观置位并给出本次提示列表（幂等，可重入）；
 *   ② **排队段**（`storage.commitInternal`）出队时**幂等复核**——被回滚抹掉就基于出队时的
 *      确定状态补置位（失败重放）——然后**必然落盘**（扫描是唯一写者时去重事实也要到磁盘）。
 *   内部写仍**静默**（quiet）：失败时宁可下次多提醒一次（**宁可多提醒不可漏提醒**），
 *   也不要让用户仅因为打开应用就弹一条「保存失败，请重试」（那是在说一件用户没做的事）。
 *   ⚠️ quiet 的 fail 分支**必须 console.warn**（`storage.save` 已保证）。
 */
"use strict";

const core = require("./core.js");
const storage = require("./storage.js");

/**
 * 一趟「普通提醒」扫描：对新到达且未记录的档位**置位去重位**，收集本次要提示的物品。
 * 幂等（已置的档位跳过）—— `scanAlerts` 的同步段与排队复核段共用同一份逻辑。
 * @returns {boolean} 本次是否置位了任何新档位
 */
function passAlerts(db, freshOut){
  let changed = false;
  // 提醒关闭时：照常记录 alerted（保证重新开启后**不补发历史提醒**），但不产生任何提示
  for (const it of db.items){
    const d = core.decorate(it);
    if (d.status === "invalid") continue;
    const reached = core.reachedBuckets(d.days, db.threshold);
    if (!reached.length) continue;
    const silenced = !!it.ackAt || !!it.handledAt;   // 静音/已处理：只置位，不提醒（CR-007）
    let fire = false;
    for (const ch of reached){                 // 顺序：最紧迫在前
      if (core.hasBit(it.alerted, ch)) continue;
      it.alerted = core.addBit(it.alerted, ch);
      changed = true;
      fire = true;                             // 到达了从未记录过的档位
    }
    if (fire && !silenced && db.notify) freshOut.push(d);  // 其余越过的档位静默置位，不补发
  }
  return changed;
}

/**
 * 扫描提醒（置位去重位，返回**本次新触发**的提醒列表）。
 *
 * ⚠️ **档位到达/去重记录 与 是否发通知是两件事**（CR-007）：
 *   已「先别提醒」（`ackAt`）或已终局归档（`handledAt`）的物品 ——
 *   ① **照常置位** `alerted`（与「提醒关闭时照常记录」同一语义：
 *      「恢复提醒」后不补发静默期间越过的历史档位，只从下一个新档位开始提醒）；
 *   ② 但**不产生普通提醒**（不进 `fresh`）—— 否则会出现「提示说有 1 件新提醒、
 *      角标却是 0」的自相矛盾（角标 `unreadAlerts()` 本来就排除静音/已处理物品）。
 *   已静音物品的到期终局提示由 `scanFinals()` **单独**处理。
 *
 * @returns {Array} 新触发的提醒（装饰后的物品；同步返回，页面当同步对象用）
 */
function scanAlerts(){
  if (!storage.canWrite()) return [];
  const fresh = [];
  const changed = passAlerts(core.getDB(), fresh);  // ① 同步段：乐观置位（幂等）
  if (changed){
    storage.commitInternal(function(){              // ② 排队段：复核（被回滚抹掉则补置位）+ 必然落盘
      const repair = [];                            //    （复核不再产生提示 —— 提示已在同步段给过）
      passAlerts(core.getDB(), repair);
      return storage.save(core.getDB(), true);      //    静默写（内部状态）
    });
  }
  return fresh;
}

/**
 * 一趟「终局」扫描：对曾静音且已过期的物品写一次 `handledAt` 归档并收集终局提示。幂等。
 * 免打扰期间**静默挂起**：不提示也**绝不写 handledAt**（CR-008，详见 scanFinals）。
 * @returns {boolean} 本次是否归档了任何物品
 */
function passFinals(db, finalsOut){
  if (!db.notify) return false;
  const dnd = core.inDND();
  let changed = false;
  for (const it of db.items){
    if (!it.ackAt) continue;                    // 只对「先别提醒」过的物品做终局提示
    if (it.handledAt) continue;                 // 已提示过 → 不再提示
    const d = core.decorate(it);
    if (d.status !== "expired") continue;       // 还没到期 → 等到期那天
    if (dnd) continue;                          // 免打扰：静默挂起，不提示也不归档（CR-008）
    it.handledAt = Date.now();
    changed = true;
    finalsOut.push(d);
  }
  return changed;
}

/**
 * 扫描终局提示（对「先别提醒」过、且已过期的物品做**一次**终局提示，然后归档）。
 *
 * ⚠️ **免打扰期间静默挂起**（CR-008，与普通提醒同一调度口径）：
 *   `inDND()` 为真时**不弹终局提示、也绝不提前写 `handledAt`** ——
 *   提前归档 = 把唯一一次终局提示机会丢掉（物品退出「已停止提醒」分区、
 *   退出时段后谁也不会再提示它）。挂起的物品保留在 muted 分区（`ackAt` 且未归档），
 *   退出时段后的下一次扫描仍会命中 → **补提示恰好一次**再归档
 *   （普通提醒同口径：免打扰期间不弹但角标照常计数，提示机会不因免打扰而丢失）。
 *
 * @returns {Array} 终局提示列表（同步返回，页面当同步对象用）
 */
function scanFinals(){
  if (!storage.canWrite()) return [];
  const finals = [];
  const changed = passFinals(core.getDB(), finals); // ① 同步段：乐观归档（幂等）
  if (changed){
    storage.commitInternal(function(){              // ② 排队段：复核补归档 + 必然落盘
      const repair = [];
      passFinals(core.getDB(), repair);
      return storage.save(core.getDB(), true);      // 静默写（内部状态）
    });
  }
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
