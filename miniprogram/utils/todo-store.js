/**
 * 待办（todo）的**宿主存储层**（`utils/todo-store.js`）
 * ============================================================================
 * **为什么单独一个文件**（待办模块 PRD §6.1 / F-07）：
 *   待办**用独立的 storage key**，**不并进**保质期管家的存储根对象 →
 *   - 「清空待办」**不影响**保质期管家的台账（F-07-AC-04）；
 *   - 待办**不并进**保质期管家的导出（§6.1）→ 导出内容里**没有**待办，
 *     也没有识别密钥 / 默认工具 / 其他工具数据（F-07-AC-08 / F-08-AC-06）；
 *   - 「清空全部数据」时待办**也不受影响**（它根本不在那个根对象里）→ 这一点在
 *     记账设置页的「清空账目」文案里必须说清楚，否则用户以为清干净了。
 *
 * ⚠️ **与记账的差别**：账目**与保质期台账共用根对象**（记账模块 PRD B5.6：
 *   「清空全部数据时账目与台账一并清空」）→ 账目走 `storage.js`，**不在本文件**。
 *
 * ⚠️ **零中文字面量**（第四闸 A5：页面层零中文，用户可见文案一律走 i18n）：
 *   本文件只产出**数据**与**错误码**，任何提示文案由页面层从 i18n 取。
 *
 * ⚠️ **只用异步读写**（§14.4 ① / A3）：
 *   `wx.setStorage` 是异步的，立即返回「已受理」，**真失败在 fail 回调里** →
 *   照抄 `if (!save())` 就是死代码（布尔恒真 → 永不回滚）。
 *   ⚠️ **不得用 `wx.getStorageSync`**（A3 断言：同步读拖慢启动 + 违反「零全量读」）。
 *
 * ⚠️ **写入串行化**（同 `storage.js` 的写队列语义）：
 *   「完成一条 → 立刻再完成一条」这类连点会让两次 `wx.setStorage` **并发发起** →
 *   完成顺序不保证 → 后落盘的一方可能序列化的是**旧快照** → 丢数据。
 *   → 本文件维护一条串行链，前一个写完成（成或败）才放行下一个。
 */
"use strict";

/** 待办的**独立** storage key（§6.1：与保质期管家的台账**不同的键**）。 */
const TODO_KEY = "shelf-life-manager-v1_todo";

/**
 * L1 纯逻辑层（归一化在这里做，**唯一一份**）。
 * ⚠️ 本文件**不碰**业务规则 → 只负责「读出来 / 写回去 / 清空」三件事。
 */
const todo = require("./todo.js");

/**
 * 本机待办数据的结构版本（形状变了要 bump → 读盘时按版本兜底）。
 * ⚠️ **唯一来源是 L1 的 `TODO_SCHEMA_VERSION`**（导出信封用的是同一个常量）→
 *   这里**不再另写一份字面量**（两份常量迟早漂 → 导出的信封版本号与存储的对不上）。
 */
const TODO_VERSION = todo.TODO_SCHEMA_VERSION;

/* ---------------------------------------------------------------- 会话草稿表 */
/**
 * **会话草稿表**（**进程内内存**；不落盘 → 备份里不会带出用户没确认过的待办）。
 * ============================================================================
 * ⚠️ **为什么放在这里**（BUG-QA2-2 · 2026-11-15）：
 *   此前草稿表是 `pages/todo/add.js` 的**模块级**变量 →
 *   只有**栈内**那个 add 页实例的 `invalidateSessionState()` 能清它；
 *   设置中心「清空待办」只遍历 `getCurrentPages()` → **栈外**（已返回、页面已卸载）
 *   的草稿**清不掉** → 用户清空待办后再进「新建待办」，仍看到「继续上一笔草稿」+ 旧标题
 *   （违反 F-07-AC-10「草稿全清、新增空表」）。
 *   → 草稿表挪到**模块自己的存储层**（就像 `utils/weight-handoff.js` 那样，
 *     设置中心直接调模块 API 失效，**不依赖页面栈**）。
 *
 * ⚠️ **按 key 存**（与原实现同口径）：键 = 编辑 id 或 `"new"` → 新建草稿与编辑草稿互不串值。
 * ⚠️ **零中文字面量**（第四闸 A5）：本表只存数据，不产出任何文案。
 */
const DRAFTS = Object.create(null);

/**
 * 取一份会话草稿（**没有就是 null**）。
 * @param {string} key 草稿键（`"new"` 或条目 id）
 * @returns {Object|null}
 */
function getDraft(key){
  return DRAFTS[key] || null;
}

/**
 * 存一份会话草稿（同 key 覆盖）。
 * @param {string} key 草稿键
 * @param {Object} draft 草稿内容
 */
function setDraft(key, draft){
  DRAFTS[key] = draft;
}

/**
 * 删掉一份会话草稿（**只删这一格** → 别的 key 的草稿不受影响）。
 * @param {string} key 草稿键
 */
function deleteDraft(key){
  delete DRAFTS[key];
}

/**
 * **清空整张会话草稿表**（设置中心「清空待办 / 清空全部数据」之后的失效入口）。
 * ⚠️ **不依赖页面栈** → 栈外残留的草稿也一并作废（F-07-AC-10 / AC-14）。
 */
function clearDrafts(){
  for (const k of Object.keys(DRAFTS)) delete DRAFTS[k];
}

/**
 * 「本机没有待办」时的信封副本（**合法空态**，不是错误态）。
 * ⚠️ `updatedAt = 0`：本机没有待办数据 → **没有「最后更新时间」** → 记 0（未知），
 *   不是「刚刚」（那会让备份文件看起来像刚刚同步过）。
 */
function emptyEnvelope(){
  return { version: TODO_VERSION, tasks: [], updatedAt: 0 };
}

/* ---------------------------------------------------------------- 串行写队列 */

/** 写链尾部（Promise 链）。所有写操作排进同一条链，逐个执行。 */
let writeChain = Promise.resolve();

/**
 * 把一个写任务排进串行队列。
 * @param {Function} task () => Promise<result>（任务自身不得 reject）
 * @returns {Promise<result>} 任务的结果
 */
function enqueueWrite(task){
  const run = writeChain.then(function(){ return Promise.resolve(task()); });
  // 断链会让后续写全部卡死 → 尾部接续成「永不 reject」
  writeChain = run.then(function(){}, function(){});
  return run;
}

/* ---------------------------------------------------------------- 读盘状态（四态） */

/**
 * ⚠️ **为什么必须分四态**（待办模块 PRD F-07 异常表 / F-08 异常表）：
 *   「本机没有待办」与「本机有、但读不出来」**是两件事** ——
 *   - 读不出来却显示成空态 → 用户以为待办没了 → **界面说谎**
 *     （PRD 原文：「存储损坏 / 版本不认识 → 提示「数据读取失败」并给「重试 / 清空」出口；**不静默清空**」）；
 *   - 所以读盘必须把四种状态**分开报**，页面据此决定显示空态，还是
 *     **错误态 + 重试 / 清空出口**。
 */
const READ_EMPTY = "empty";             // 本机没有待办（首次使用 / 清空之后）
const READ_OK = "ok";                   // 正常读到
const READ_CORRUPTED = "corrupted";     // 内容坏了（JSON 解析失败 / 结构不对）
const READ_BAD_VERSION = "badVersion";  // 版本不认识（形状可能变了 → **不猜**）

/* ---------------------------------------------------------------- 读 */

/**
 * 异步读本机待办的**原始内容**（**不解析**）。
 * ⚠️ **失败也要 resolve**（不能 reject）：「读不到」不是「程序出错」。
 * ⚠️ **解析失败必须能被发现** → 所以这里**不吞解析异常**，把原始值原样交出去。
 * @returns {Promise<{ok:boolean, data:*}>}
 */
function readRaw(){
  return new Promise(function(resolve){
    wx.getStorage({
      key: TODO_KEY,
      success: function(res){ resolve({ ok:true, data: res.data }); },
      fail: function(){ resolve({ ok:false, data:null }); }
    });
  });
}

/**
 * 读本机待办 + **读盘状态**（四态 · F-07 异常表）。
 * ⚠️ **这一层是「有没有数据」的唯一判据** —— 页面层不许自己猜：
 *   `state` 决定显示空态还是错误态，`tasks` 只在 `state === READ_OK` 时有内容。
 *
 * ⚠️ **`envelope` = 待办存储信封的可用副本**（ARCH-02 方案 a / IF-project-04）：
 *   组合备份（`storage.exportBackup()`）要的是「与存储信封**同构**的副本」→
 *   而信封里的 `updatedAt`（**数据最后更新时间**）**只有这里知道** → 必须带出来。
 *   ⚠️ **只增字段，不改既有字段**：`state` / `tasks` 的形状与含义一个字没动。
 *   - `READ_EMPTY` → `{version, tasks: [], updatedAt: 0}`（本机没有待办 → 没有更新时间）
 *   - `READ_OK` → `{version, tasks: 已归一化的条目, updatedAt: 存储原值}`
 *   - `READ_CORRUPTED` / `READ_BAD_VERSION` → `null`（**读不出来 → 没有可用信封**）
 * @returns {Promise<{state:string, tasks:Array, envelope:(Object|null)}>}
 */
function loadState(){
  return readRaw().then(function(r){
    // ⚠️ **「键不存在」与「读不到」在本层同口径**：与主库一致（`utils/storage.js` 的 fresh 分支）
    //   → 首次使用 = 空态，**不是错误态**（否则新用户第一次进待办就看到「读取失败」）。
    if (!r.ok || r.data === null || r.data === undefined || r.data === ""){
      return { state: READ_EMPTY, tasks: [], envelope: emptyEnvelope() };
    }
    let parsed = null;
    let broken = false;
    try{
      parsed = (typeof r.data === "string" ? JSON.parse(r.data) : r.data);
    }catch(e){
      broken = true;                 // ⚠️ **JSON 解析失败 = 数据坏了**（不是「没有待办」）
    }
    let list = null;
    if (!broken){
      if (Array.isArray(parsed)){
        list = parsed;               // 旧格式：裸数组（无版本号）→ 照旧认
      }else if (parsed && typeof parsed === "object" && Array.isArray(parsed.tasks)){
        list = parsed.tasks;
      }else{
        broken = true;               // ⚠️ **合法 JSON ≠ 合法待办数据**（结构不对 = 坏了）
      }
    }
    if (broken) return { state: READ_CORRUPTED, tasks: [], envelope: null };
    // ⚠️ **版本不认识**（F-07 异常表）：形状可能变了 → **不猜、不静默当空**。
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)
        && parsed.version !== undefined && Number(parsed.version) !== TODO_VERSION){
      return { state: READ_BAD_VERSION, tasks: [], envelope: null };
    }
    // ⚠️ **归一化必须走 L1 的 `normTasks`**（唯一一份）：脏数据（非法 repeat、
    //   超长标题、缺 id）必须在**进内存前**收敛 → 页面层拿到的永远是合法条目。
    const tasks = todo.normTasks(list);
    // ⚠️ **信封的 `updatedAt` = 存储原值**（数据最后更新时间）：
    //   裸数组的旧格式没有信封 → `updatedAt` 记 0（**未知**，不是「刚刚」）。
    const envelope = {
      version: TODO_VERSION,
      tasks: tasks,
      updatedAt: (parsed && typeof parsed === "object" && !Array.isArray(parsed))
        ? (Number(parsed.updatedAt) || 0) : 0
    };
    return { state: READ_OK, tasks: tasks, envelope: envelope };
  }).catch(function(){
    // ⚠️ **兜底也是「坏了」而不是「空」** —— 读盘链路自己出错时更不能显示空态。
    return { state: READ_CORRUPTED, tasks: [], envelope: null };
  });
}

/**
 * 读本机待办（**已归一化**；**不区分状态**）。
 * ⚠️ **只给「不需要区分空 / 损坏」的场景用**（角标计数、导出前的取数）。
 *   要区分的页面（列表页 / 导出页）**必须用 `loadState()`** ——
 *   否则「读不出来」会被当成「没有待办」→ 界面说谎（F-07 异常表）。
 * @returns {Promise<Array>} 读失败时返回空数组
 */
function load(){
  return loadState().then(function(r){ return r.tasks; });
}

/**
 * 未完成条数（今日总览「待办」概览卡角标用 · F-04-AC-06）。
 * @returns {Promise<number>}
 */
function countPending(){
  return load().then(function(tasks){
    return todo.pendingCount(tasks);
  }).catch(function(){ return 0; });
}

/**
 * **「读不出来」的唯一定义**（页面层不许自己写 `state !== READ_OK`）。
 * ⚠️ **r63 实测踩到的真缺陷**：四态定下来了，但消费者又用 `!== READ_OK` **塌回两态** →
 *   **`READ_EMPTY`（本机没有待办 = 新设备首访的正常态）被当成「读取失败」** →
 *   ① 列表页给的是**错误态**而不是空态 → 新用户第一次进待办看到「读取失败」；
 *   ② `mutate()` **一律不写** → **新用户一条待办都存不进去**（空库 = 没有东西可覆盖 → 允许写）；
 *   ③ 录入页弹「读取失败」并**把用户弹回上一页** → **新建入口根本走不通**。
 *   → 根因不在存储层（四态是对的），在**消费端把四态当两态用** →
 *     所以判据必须**只有一份**：`isReadError()`。
 * @param {string} state 读盘状态
 * @returns {boolean} true = 读不出来
 *   ⚠️ **只有 `ok` 与 `empty` 不算**；**不认识的状态一律算「读不出来」**（**不猜**）——
 *   与本层 `.catch()` 兜底成 `corrupted` 的哲学一致：宁可让用户看到「读取失败 + 重试 / 清空」，
 *   也不要在一个不认识的状态上**显示空态**（那是在说谎）或**照写**（那可能覆盖掉数据）。
 */
function isReadError(state){
  return !(state === READ_OK || state === READ_EMPTY);
}

/**
 * **读 → 改 → 写** 的安全封装（**写路径唯一入口**）。
 * ⚠️ **为什么必须有它**（r62 自审实测抓到的真缺陷）：
 *   写路径若用宽容版 `load()` → **读不出来时拿到 `[]`** → 再 `save()` 回去
 *   = **把用户原有的待办整份覆盖掉**（删一条 → 其余全部消失；
 *     版本不认识时旧数据其实还在，只是形状变了 → 这一下**真的删没了**）
 *   → 违反 PRD 原文「**不静默清空**」。
 *   → 所以：**读不出来时一律不写**（宁可什么都不做，也不覆盖用户的数据）。
 * ⚠️ **r63 更正**：判据是 **`isReadError()`**，**不是** `state !== READ_OK` ——
 *   `READ_EMPTY`（本机没有待办）**必须允许写**：空库里**没有任何东西可覆盖** →
 *   拒绝写 = **新用户永远存不进第一条待办**（r63 实测：L2 冒烟开 `/pages/todo/add` 时卡死，
 *   根因就是这一条把「空」当成了「读不出来」）。
 * @param {Function} fn (tasks) => Array|null（返回要写回的数组；**返回 `null` = 不写**）
 * @returns {Promise<{ok:boolean, reason:string, tasks:Array}>}
 *   `reason`：`""`（成功）/ `"readFailed"`（读不出来 → **没写**）/ `"notFound"`（`fn` 返回 `null`）/ `"saveFailed"`（写失败）
 */
function mutate(fn){
  return loadState().then(function(res){
    if (isReadError(res.state)){
      // ⚠️ **读不出来 → 一律不写**（宁可什么都不做，也不覆盖用户的数据）
      return { ok:false, reason:"readFailed", tasks:[] };
    }
    // ⚠️ **`READ_EMPTY` 走这里**：本机没有待办 → `res.tasks` 是空数组 → 直接写新数据
    //   （空库没有「用户原有数据」可丢 → 写是安全的，也是**必须的**）。
    const next = fn(res.tasks);
    if (next === null || next === undefined) return { ok:false, reason:"notFound", tasks:[] };
    return save(next).then(function(written){
      return { ok:!!written, reason: written ? "" : "saveFailed", tasks: next };
    });
  });
}

/* ---------------------------------------------------------------- 写 */

/**
 * 落盘本机待办。
 * ⚠️ **失败必须 resolve 成 false**（不 reject）：调用方据此提示「保存失败，请重试」
 *   且**不假装成功**（F-07-AC-07：界面不说谎）。
 * @param {Array} tasks 已归一化的待办数组
 * @returns {Promise<boolean>} true = 真的写成功了
 */
function save(tasks){
  const list = Array.isArray(tasks) ? tasks : [];
  return enqueueWrite(function(){
    return new Promise(function(resolve){
      wx.setStorage({
        key: TODO_KEY,
        data: { version: TODO_VERSION, tasks: list, updatedAt: Date.now() },
        success: function(){ resolve(true); },
        fail: function(err){
          // ⚠️ 只留痕**分类**，不落上游返回体 / 错误堆栈（可能含用户数据）
          console.warn("待办写入失败:", err && (err.errMsg || err.message));
          resolve(false);
        }
      });
    });
  });
}

/**
 * 清空本机待办（**只清待办**：不动识别密钥、不动其他工具的数据 · F-07-AC-04）。
 * ⚠️ **空库必须算成功**（R-2 · 与 `storage.removeKeyReliably` 同一口径）：
 *   平台删一个**不存在的键**也可能走 fail（errMsg 带 data not found）→
 *   那**不是失败**（清一台本来就没有待办的设备不算失败）→ 复查键是否真的还在，
 *   不在了 = 幂等成功 → 调用方（设置中心）才不必弹「清空失败」（界面不许说谎 · F-07-AC-07）。
 * @returns {Promise<boolean>} true = 该键已确认不存在
 */
function clear(){
  return enqueueWrite(function(){
    return new Promise(function(resolve){
      wx.removeStorage({
        key: TODO_KEY,
        success: function(){ resolve(true); },
        fail: function(err){
          keyStillExists().then(function(exists){
            if (exists){
              // ⚠️ **复查仍在才留痕**（not-found 是幂等成功，先 warn 会把排障者带偏）。
              console.warn("待办清空失败:", err && (err.errMsg || err.message));
              resolve(false);                     // 复查仍在 = 真没删掉
            } else {
              resolve(true);                      // 平台 not found → 幂等成功
            }
          });
        }
      });
    });
  });
}

/**
 * 复查待办键是否仍存在（删除失败后的幂等确认；**只探测存在性，不读内容**）。
 * ⚠️ **本文件不能 require `storage.js`**（`storage.js` require 本文件 → 循环依赖）→
 *   这里自己写一份最小实现（与 `storage.keyStillExists` 同一判据、同一形状）。
 */
function keyStillExists(){
  return new Promise(function(resolve){
    wx.getStorage({
      key: TODO_KEY,
      success: function(){ resolve(true); },
      fail: function(){ resolve(false); }
    });
  });
}

module.exports = {
  TODO_KEY: TODO_KEY,
  TODO_VERSION: TODO_VERSION,
  // ⚠️ **四态常量随读盘状态一起导出** —— 页面层要判「空 / 损坏 / 版本不认识」，
  //   **不许自己写字符串**（写字符串 = 判据散落两处 → 一改就漂）。
  READ_EMPTY: READ_EMPTY,
  READ_OK: READ_OK,
  READ_CORRUPTED: READ_CORRUPTED,
  READ_BAD_VERSION: READ_BAD_VERSION,
  // ⚠️ **页面层判「读不出来」只能用这一个函数**（不许自己写 `state !== READ_OK` ——
  //   那样会把 `READ_EMPTY`（本机没有待办 = 正常态）当成错误 → 新用户看到「读取失败」，
  //   且写路径一律拒绝 → **新设备上待办整个不可用**。r63 实测的 P0 缺陷。
  isReadError: isReadError,
  load: load,
  loadState: loadState,
  mutate: mutate,
  save: save,
  clear: clear,
  countPending: countPending,
  // ⚠️ **会话草稿表**（进程内内存 · 不落盘）—— BUG-QA2-2：
  //   设置中心清空后由设置页直接调 `clearDrafts()` → **栈外**残留草稿也作废。
  getDraft: getDraft,
  setDraft: setDraft,
  deleteDraft: deleteDraft,
  clearDrafts: clearDrafts
};
