/**
 * 异步存储层（PRD §14.4 ①③④⑤ —— 最易错的一节）
 * ============================================================================
 * **这个文件是「原型 → 小程序」迁移的承重墙**。
 * 原型跑在 H5，`localStorage.setItem` 是**同步**的，抛异常即失败 → `if (!save(db))` 是活代码；
 * 小程序的 `wx.setStorage` 是**异步**的，立即返回「已受理」，**真失败在 fail 回调里**
 * → 照抄 `if (!save(db))` 就是**死代码**（布尔恒真 → 永不回滚）。
 *
 * 本文件的三条硬纪律（`tools/minicheck.js` 的 A3 组断言逐条守着）：
 *
 *   ① **零同步布尔回滚** —— 没有 `if (!save)` / `if (!apply)` / `if(!commit)`；
 *      一切写盘都走 Promise，`then(ok => …)` / 失败分支分别处理。
 *   ② **每处写盘都有 success / fail 双分支** —— 只有 success 分支允许弹「已保存」；
 *      fail 分支弹「保存失败，请重试」（`icon:'none'`，8 字）、**不跳页、不清空表单**。
 *   ③ **计数回滚是快照式** —— 回滚值取**操作前的快照**，不用自减；
 *      且模块级 `EVER_ADDED` **不在 `DB` 里** → 必须**单独快照**（DoD 60）。
 *
 * **写入顺序（§14.4 ③，竞态）**：
 *   主键 `wx.setStorage`（异步，大对象，要处理失败）
 *     → 成功回调里再 `wx.setStorageSync` 写影子键（同步，8 个标量，体积极小）
 *   → 「主键落盘成功 → 影子键写入」因此是**可保证的事实**，而不是「意图」。
 *   ⚠️ **禁止两个都异步** —— 两次 `wx.setStorage` 并发发起，完成顺序不保证 → 竞态。
 *   ⚠️ 影子键**只用于兜底**（主键整份坏掉时救回用户的关键选择），它不是真相源。
 *
 * **读取一律异步**：主键用 `wx.getStorage`（异步）。
 * ⚠️ 官方「注意」：启动过程中过多的**同步**读写存储会显著影响启动耗时 → 读也用异步。
 */
"use strict";

const core = require("./core.js");
/**
 * ⚠️ **r55 · 瘦了么（体重记录）的工具设置归一化**（模块 PRD §6.6 · F-05 / F-07）——
 *   归一化的**唯一一份**在瘦了么自己的 L1（`utils/weight.js` 的 `normSettings`）。
 *   ⚠️ **原型侧（`prototype/index.html`）不做归一化**：它裸加载 `core.js`、**不能 require** 小程序端模块，
 *   且**原型没有瘦了么界面** → 那边的设置项只做「有就用、没有就用默认值」的兜底。
 */
const weight = require("./weight.js");
const ledger = require("./ledger.js");
const i18n = require("../i18n/index.js");
/* ⚠️ **识别密钥的 storage key 只有一个定义处**（§7.3 / DoD 98）——
   `ai.js` 是唯一权威；这里直接引它，**不复制字符串常量**（复制 = 迟早漂）。 */
const ai = require("./ai.js");
/* ⚠️ **待办（独立 storage key）**：组合备份要带它、全量清空要清它
   （IF-project-01 / IF-project-03）→ 这里直接引它的存储层，**不复制键名常量**。
   ⚠️ **依赖方向**：`storage → todo-store → todo`（无环 · 已核）——
   `todo-store.js` 只 require `./todo.js`（纯 L1），**不回头 require 本文件**。 */
const todo = require("./todo.js");
const todoStore = require("./todo-store.js");
const runtime = require("./storage-runtime.js");

let readState = "initializing";
let moduleErrors = {};
function canWrite(){ return (runtime.isOpen() || inSyncNest) && (readState === "ok" || readState === "empty") && !Object.keys(moduleErrors).length; }
function getReadState(){ return { state: readState, writable: canWrite(), moduleErrors: moduleErrors }; }
function readFailure(state){
  readState = state;
  return { db: core.getDB() || JSON.parse(JSON.stringify(core.DEFAULTS)), state: state,
    writable: false, loadError: true, corrupted: state === "corrupted", deviceIdFresh: false, moduleErrors: moduleErrors };
}

/** 主键（与原型同一个 key —— 将来若做 H5↔小程序数据互导，可直接复用）。 */
const LS_KEY = "shelf-life-manager-v1";
/** 偏好影子键（§7.5）：主键整份损坏时用它把用户的关键选择救回来。 */
const PREFS_KEY = LS_KEY + "_prefs";
/** 损坏副本（§14.4 ④ / DoD 63）：检测到主键损坏时留一份供事后诊断；
 *  **「清空全部数据」必须同时删掉它** —— 否则用户以为清干净了，设备上还留着完整副本。 */
const CORRUPTED_KEY = LS_KEY + "_corrupted";
const CLEAR_UNDO_KEY = LS_KEY + "_clear_undo";

/** 提醒阈值的合法闭集（§6.2 / §16.2 #1）：只有这四个值合法。 */
const THRESHOLD_SET = [3, 7, 15, 30];

/* ---------------------------------------------------------------- 模块级状态
 * ⚠️ **这两个是模块级可变状态**（§14.4 ②）：
 *   原型里它们在页面层，页面切换后**不会**重置（同一份 JS 上下文）；
 *   小程序端页面是独立实例 → 必须放在**模块级**（本文件），
 *   否则「曾录入件数」在页面切换后归零 → **空态分叉错误**。
 */

/** 曾成功录入的件数（**只增不减**）。区分「从来没有过物品」与「有过、后来被删光了」。 */
let EVER_ADDED = 0;
/** 「添加到我的小程序」引导条的关闭位（§5.1 F1.8 / DoD 93）。 */
let FAV_HINT_OFF = false;

function getEverAdded(){ return EVER_ADDED; }
/** ⚠️ **必须走 `setEverAdded` 而不是自减** —— 回滚要的是「操作前的值」，不是「减一」。 */
function setEverAdded(v){ if (runtime.isOpen() || inSyncNest) EVER_ADDED = Number(v) || 0; return EVER_ADDED; }
function getFavHintOff(){ return FAV_HINT_OFF; }
function setFavHintOff(v){ if (runtime.isOpen() || inSyncNest) FAV_HINT_OFF = !!v; return FAV_HINT_OFF; }

/** 本地随机设备内标识（§12）：小程序逻辑层**没有 Web Crypto** → 用 `Math.random()`。
 *  它是**去重标识、不是安全令牌**，无需密码学强度。 */
function newDeviceId(){
  let s = "";
  for (let i = 0; i < 8; i++) s += Math.floor(Math.random() * 16).toString(16);
  return "d-" + s;
}

/* ---------------------------------------------------------------- 读：异步 */

/**
 * 异步读主键。**失败也要 resolve**（不能 reject）——
 * IF-project-05 区分缺键、内容与 IO 未知；失败不授予普通写资格。
 */
function readMain(){ return runtime.readRaw(LS_KEY); }

function readPrefs(){ return runtime.readRaw(PREFS_KEY); }

function load(options){
  return enqueueWrite(function(){
    return loadNow().then(function(res){
      if (res.state === "corrupted" && options && options.recoverCorrupted){
        return recoverCorruptedNow(res);
      }
      return res;
    }).catch(function(){ return readFailure("ioError"); });
  }, maintenanceRead);
}

function maintenanceRead(){
  return { db: core.getDB(), state: readState === "initializing" ? "ioError" : readState, writable: false, moduleErrors: moduleErrors,
    loadError: readState !== "ok" && readState !== "empty", maintenance: runtime.status(), deviceIdFresh: false };
}

/**
 * 读取并归一化整库。
 * @returns {Promise<{db:Object, corrupted:boolean, deviceIdFresh:boolean}>}
 *   `deviceIdFresh`：本次加载**新生成**了设备标识（主键与影子键里都没有）——
 *   调用方（app.js）必须立刻把它落盘，否则下次冷启动会再生成一个新标识（CR-014）。
 */
function loadNow(verifyRestored){
  readState = "initializing";
  return Promise.all([readMain(), readPrefs()]).then(function(r){
    const main = r[0], prefsRead = r[1];
    moduleErrors = {};
    if (main.state === runtime.IO_ERROR || prefsRead.state === runtime.IO_ERROR) return readFailure("ioError");
    if (verifyRestored && (!runtime.sameRaw(main, runtime.view(LS_KEY)) || !runtime.sameRaw(prefsRead, runtime.view(PREFS_KEY)))) return readFailure("ioError");
    let prefs = {};
    if (prefsRead.state === runtime.PRESENT){
      try{ prefs = typeof prefsRead.raw === "string" ? JSON.parse(prefsRead.raw) : prefsRead.raw; }catch(e){}
      if (!prefs || typeof prefs !== "object" || Array.isArray(prefs)) prefs = {};
    }
    let parsed = null, raw = null, corrupted = false;
    if (main.state === runtime.PRESENT){
      raw = main.raw;
      try{ parsed = typeof raw === "string" ? JSON.parse(raw) : raw; }
      catch(e){ corrupted = true; }
      if (!parsed || typeof parsed !== "object") corrupted = true;
    }
    if (!corrupted && parsed && parsed.schemaVersion !== undefined
        && (!Number.isInteger(Number(parsed.schemaVersion)) || Number(parsed.schemaVersion) < 1
          || Number(parsed.schemaVersion) > core.DEFAULTS.schemaVersion)) return readFailure("badVersion");
    // ⚠️ **合法 JSON ≠ 合法数据库**：结构错（items 不是数组等）同样是「数据损坏」，
    //   必须走同一条兜底路径（留副本 + 提示），不能静默清空用户真实数据（§6.5 / DoD 20）
    if (!corrupted && main.state === runtime.PRESENT){
      const structurallyBad = !(parsed && typeof parsed === "object" && !Array.isArray(parsed)
        && Array.isArray(parsed.items)
        && (parsed.categories === undefined || Array.isArray(parsed.categories)));
      if (structurallyBad) corrupted = true;
    }

    if (!corrupted && parsed && Array.isArray(parsed.items)){
      ["weights", "ledgerEntries"].forEach(function(key){
        if (parsed[key] !== undefined && !Array.isArray(parsed[key])) moduleErrors[key] = "invalidCollection";
      });
      // 「曾录入件数」**只在主键有效时恢复**：数据损坏被重置 ≠「用户删光了」——
      //   此时对用户说「你删掉了 N 件物品」，是**把用户没做过的事说成他做过**。
      EVER_ADDED = Number(prefs.everAdded) || 0;
      FAV_HINT_OFF = !!prefs.favHintOff;
      // ⚠️ **白名单合并**，不是整体搬 parsed —— 导出产物比存储多一个 `exportedAt`
      const hadDeviceId = !!parsed.deviceId;
      const db = {
        schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : core.DEFAULTS.schemaVersion,
        threshold: THRESHOLD_SET.indexOf(parsed.threshold) >= 0 ? parsed.threshold : core.DEFAULTS.threshold,
        notify: parsed.notify !== undefined ? parsed.notify : core.DEFAULTS.notify,
        dnd: !!parsed.dnd,
        analytics: parsed.analytics !== undefined ? parsed.analytics : core.DEFAULTS.analytics,
        continuousMode: parsed.continuousMode !== undefined ? parsed.continuousMode : core.DEFAULTS.continuousMode,
        categories: parsed.categories && parsed.categories.length
          ? parsed.categories
          : core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),
        items: parsed.items,
        // ⚠️ **r55 · 瘦了么体重记录**（模块 PRD B6.1）：体重与台账**同一个存储根对象**
        //   → 白名单合并时**必须显式带出**（漏了 → 用户记的体重在冷启动后**凭空消失**）。
        weights: Array.isArray(parsed.weights) ? parsed.weights : [],
        // ⚠️ **r62 · 记账（ledger）账目**（记账模块 PRD B5.1~B5.6）：
        //   账目与台账**同一个存储根对象** → 白名单合并时**必须显式带出**
        //   （漏了 → 用户记的账在冷启动后**凭空消失** = 静默失败）。
        ledgerEntries: Array.isArray(parsed.ledgerEntries) ? parsed.ledgerEntries : [],
        // ⚠️ **r55 · 瘦了么的工具设置**（F07-B8：目标/身高/单位随备份导出 → 必须在根对象里）
        //   → 白名单合并时同样**必须显式带出**，且**要归一化**（脏值不得进库）。
        weightSettings: weight.normSettings(parsed.weightSettings),
        // ⚠️ 这三个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5）
        deviceId: parsed.deviceId || newDeviceId(),
        lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,
        lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === "object")
          ? parsed.lastShelfByCat : {}
      };
      migrate(db);
      readState = "ok";
      core.setDB(db);
      return { db: db, state: readState, writable: canWrite(), moduleErrors: moduleErrors,
        corrupted: false, deviceIdFresh: !hadDeviceId };
    }
    // ⚠️ **恢复用户的关键选择**（§7.5 / DoD 58）—— 主键坏了不等于用户的选择作废。
    //   尤其 `analytics`：它是隐私开关，静默复位为「开启」= 用户在不知情下重新开始上报。
    if (!corrupted){ EVER_ADDED = 0; FAV_HINT_OFF = !!prefs.favHintOff; }
    const freshFromPrefs = !prefs.deviceId;
    const fresh = {
      schemaVersion: core.DEFAULTS.schemaVersion,
      threshold: THRESHOLD_SET.indexOf(prefs.threshold) >= 0 ? prefs.threshold : core.DEFAULTS.threshold,
      notify: prefs.notify !== undefined ? prefs.notify : core.DEFAULTS.notify,
      dnd: prefs.dnd !== undefined ? prefs.dnd : core.DEFAULTS.dnd,
      analytics: prefs.analytics !== undefined ? prefs.analytics : core.DEFAULTS.analytics,
      continuousMode: prefs.continuousMode !== undefined ? prefs.continuousMode : core.DEFAULTS.continuousMode,
      lastCategory: null,
      lastShelfByCat: {},
      // ⚠️ **沿用旧 `deviceId`，不得重新生成**（DoD 64）
      deviceId: prefs.deviceId || newDeviceId(),
      categories: core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),
      items: [],
      // ⚠️ **r55 · 瘦了么体重记录**：损坏重置的**新库**也必须带 `weights` 与 `weightSettings`
      //   → 否则存储根对象键集合**按路径而异**（正常读盘 14 键 / 损坏重置 14 键）→
      //   §7.5「恒为 14 键」这条不变量就退化成伪不变量（DoD 58）。
      weights: [],
      weightSettings: weight.normSettings(null),
      // ⚠️ **r62 · 记账账目**：损坏重置的**新库**也必须带 `ledgerEntries` 键
      //   → 否则存储根对象键集合**按路径而异**（正常读盘 14 键 / 损坏重置 14 键）→
      //   §7.5「恒为 14 键」这条不变量就退化成伪不变量（DoD 58）。
      ledgerEntries: []
    };
    readState = corrupted ? "corrupted" : "empty";
    if (!corrupted) core.setDB(fresh);
    return { db: corrupted ? (core.getDB() || fresh) : fresh, recoveryDB: corrupted ? fresh : null,
      state: readState, writable: canWrite(), moduleErrors: moduleErrors, loadError: corrupted, recoveryFavHintOff: !!prefs.favHintOff,
      corrupted: corrupted, raw: raw, deviceIdFresh: !corrupted && freshFromPrefs };
  });
}

/**
 * 损坏副本（§14.4 ④ / DoD 63）：把读坏的原始内容另存一份，供事后诊断。
 * ⚠️ **「清空全部数据」必须同时删掉它**（见 `clearAll`）——
 *   否则用户以为「清空了全部数据」，设备上却还留着完整台账的副本 → **隐私承诺的漏洞**。
 * ⚠️ **必须排进统一写队列**（CR-002 统一语义的收尾）：损坏冷启动时 `ready` 先于副本写兑现
 *   → 用户可能在副本写还在飞时执行清空；不排队的话 `clearAll` 先删掉 `_corrupted`、
 *   副本写随后落地 → 已报告「全部清除」的设备上残留含用户数据的副本（DoD 63 的隐私漏洞）。
 *   排队后顺序可保证：副本写完成 → 清空才出队（或反过来），不再交叉。
 */
function copyCorruptedNow(raw){
  return runtime.writeRaw(CORRUPTED_KEY, raw).then(function(ok){
    if (!ok) return false;
    return runtime.readRaw(CORRUPTED_KEY).then(function(copy){
      return copy.state === runtime.PRESENT && runtime.sameRaw(copy.raw, raw);
    });
  });
}

function writeCorruptedCopy(raw){
  return enqueueWrite(function(){
    if (readState !== "corrupted") return false;
    return readMain().then(function(main){
      if (main.state !== runtime.PRESENT || !runtime.sameRaw(main.raw, raw)) return false;
      return copyCorruptedNow(raw);
    });
  });
}

function recoverCorruptedNow(res){
  return copyCorruptedNow(res.raw).then(function(copied){
    if (!copied) return res;
    return runtime.writeRaw(LS_KEY, JSON.stringify(res.recoveryDB)).then(function(written){
      if (!written) return res;
      core.setDB(res.recoveryDB);
      EVER_ADDED = 0;
      FAV_HINT_OFF = res.recoveryFavHintOff;
      readState = "ok";
      writePrefs();
      return { db: core.getDB(), state: readState, writable: true, moduleErrors: {},
        corrupted: true, recovered: true, loadError: false, deviceIdFresh: false };
    });
  });
}

/** 数据版本迁移（PRD §5.7 v1 → v2）：与原型同口径，**只改数据形状，不改业务规则**。 */
function migrate(db){
  const v = Number(db.schemaVersion) || 1;
  if (v < 2){
    const th = Number(db.threshold) || core.DEFAULTS.threshold;
    for (const it of db.items){
      // 旧档位编码是裸 "T" → 换成带阈值值的 "T{threshold}"
      if (typeof it.alerted === "string" && it.alerted){
        it.alerted = it.alerted.split("|").map(function(tok){
          return tok === "T" ? ("T" + th) : tok;
        }).join("|");
      }
      // 旧 ack（档位集合字符串）→ 新 ackAt（物品级时间戳）
      if (!("ackAt" in it)){
        if (it.ack) it.ackAt = Date.now();
        delete it.ack;
      }
      if (typeof it.demo !== "boolean") it.demo = false;
      // 半组必须**整组清空**（§7.1 组约束）
      if (!core.groupComplete(it.prod, it.shelfVal)){ it.prod = ""; it.shelfVal = ""; }
      if (!core.groupComplete(it.openDate, it.openVal)){ it.openDate = ""; it.openVal = ""; }
      if (!it.shelfUnit) it.shelfUnit = "m";
      if (!it.openUnit) it.openUnit = "m";
    }
    db.schemaVersion = 2;
  }
  // ⚠️ **r55 · v2 → v3：新增 `weights` 顶层数组**（模块 PRD B6.1~B6.3 · DoD 27）——
  //   ⚠️ **迁移脚本的触发条件就是版本号变化** → 不 bump `schemaVersion`，这一段就是死代码，
  //   老用户（v2 库）永远拿不到 `weights` 键 → 第一次记体重就炸。
  //   ⚠️ **用 `Array.isArray` 兜底**：脏值（`weights` 不是数组）不能被直接带进 DB。
  if (v < 3){
    db.weights = Array.isArray(db.weights) ? db.weights : [];
    // ⚠️ **工具设置也要归一化**（F05-B3 / F07-B7）：脏值（目标 0 / 身高 999 / 非法日期）
    //   必须在**进库前**收敛 → 页面层拿到的永远是合法设置。
    db.weightSettings = weight.normSettings(db.weightSettings);
    db.schemaVersion = 3;
  }
  // ⚠️ **r62 · v3 → v4：新增 `ledgerEntries` 顶层数组**（记账模块 PRD B5.1~B5.6 · DoD 21/22）——
  //   ⚠️ **迁移脚本的触发条件就是版本号变化** → 不 bump `schemaVersion`，这一段就是死代码，
  //     老用户（v3 库）永远拿不到 `ledgerEntries` 键 → 第一次记账就炸。
  //   ⚠️ **用 `Array.isArray` 兜底**：脏值（`ledgerEntries` 不是数组）不能被直接带进 DB。
  if (v < 4){
    db.ledgerEntries = Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
    db.schemaVersion = 4;
  }
  // ⚠️ **D-187 · v4 → v5：删掉「默认工具」那个键**（2026-11-03 产品决定）——
  //   「设为默认工具」这个功能**整体删除** → 该字段**不再有语义** → 存储根对象 15 键 → 14 键。
  //   ⚠️ **迁移脚本的触发条件就是版本号变化** → 不 bump `schemaVersion`，这一段就是死代码，
  //     老用户（v4 库）永远拿不到 v5 形状 → 第一条断言就红。
  //   ⚠️ **只删这一个键**：其余 14 键原样透传（不重排、不改值）。
  //   ⚠️ **幂等**：v5 库再进这里时 `v < 5` 不成立 → 什么都不做（重复迁移结果不变）。
  //   ⚠️ **零写盘**：迁移只在内存里做，随下一次正常保存惰性落盘（写失败 → 存储原 JSON 不变）。
  if (v < 5){
    delete db.defaultTool;
    db.schemaVersion = 5;
  }
  if (!db.deviceId) db.deviceId = newDeviceId();
  return db;
}

/* ---------------------------------------------------------------- 写：统一队列（CR-002 / CR-009） */
/**
 * **串行写队列**（2026-10-25 审查 CR-002 / CR-001 / CR-009 的统一修复机制）。
 * ============================================================================
 * 旧实现的问题：每个调用方各自「改共享 DB → 发起 `wx.setStorage` → 失败把内存整库回滚」。
 * 两个写操作交错时（用户提交 + 提醒扫描静默保存 + 初始化恢复 + 清空）：
 *   - 前一个失败会用**它启动前的旧快照**整库回滚 → 把后一个已成功落盘的修改在内存里抹掉；
 *   - 后落盘的一方序列化的是**旧引用** → 把前一个的修改在磁盘里抹掉。
 *   内存与磁盘从此各执一词（`OVERLAPPING_COMMITS_DIVERGE`）。
 *
 * 新语义：**所有写（含删除）排进同一条队列**，逐个执行：
 *   1. 任务**出队时**才基于当时**确定的**内存状态（`core.getDB()`）计算下一状态 ——
 *      前序任务无论成败都已完成，内存不再有「进行中」的中间态；
 *   2. 任务完成（成功或失败）后才放行下一个 —— `wx.setStorage` 的发起顺序 = 完成顺序；
 *   3. 失败只回滚**本次任务自己**的改动（快照在出队时取），不再无条件整库回滚。
 *
 * ⚠️ **临界区内不重排队**：`commit` 的任务里会调 `save` ——
 *   若 `save` 再排到队尾，就是「任务等 save、save 等任务完成」的死锁；
 *   临界区内的写**就是当前任务的一部分**，直接执行（顺序已由外层任务保证）。
 */
let writeChain = Promise.resolve();
/**
 * ⚠️ **只在队列任务的「同步执行段」内为 true**（r38 复审修正）：
 * 旧版（布尔跨整个任务生命周期，含等待 `wx.setStorage` 异步回调的窗口）会让
 * 「A 的写在飞期间新入队的 B」误判为嵌套而**直接执行** → 与 A 并发在飞 → CR-002 复发。
 * 现在只有**同一同步调用栈**的嵌套（`commit` 的任务同步段里 `apply()` → `save()`）
 * 才直接执行（排队反而死锁：任务等 save、save 排在任务后）；
 * 任务一旦 yield（等平台回调），标志已由 `finally` 复位 → 后来者一律排队。
 */
let inSyncNest = false;

function swallow(){ /* 只用于把队列尾部接续成「永不 reject」—— 断链会让所有后续写卡死 */ }

/**
 * 把一个写任务排入串行队列。
 * @param {Function} task () => Promise<result>（任务自身不得 reject；内部错误自行 catch）
 * @returns {Promise<result>} 任务的结果
 */
function enqueueWrite(task, rejected){
  function invoke(){
    inSyncNest = true;
    try{ return task(); }finally{ inSyncNest = false; }
  }
  if (inSyncNest) return Promise.resolve().then(invoke);
  const release = runtime.admit();
  if (!release) return Promise.resolve(typeof rejected === "function" ? rejected() : false);
  const run = writeChain.then(invoke);
  const settled = run.then(function(v){ release(); return v; }, function(e){ release(); throw e; });
  writeChain = settled.then(swallow, swallow);
  return settled;
}

/** 复查一个键是否仍存在（删除失败后的幂等确认；**只探测存在性，不读内容**）。 */
function keyStillExists(key){
  return runtime.readRaw(key).then(function(res){
    return res.state === runtime.ABSENT ? false : (res.state === runtime.PRESENT ? true : null);
  });
}

function removeKeyReliably(key){
  return runtime.removeRaw(key).then(function(ok){
    if (!ok) console.warn("storageRemoveFailed", key);
    return ok;
  });
}

function cleanupCorruptedQuiet(){
  return removeKeyReliably(CORRUPTED_KEY).then(function(ok){
    if (!ok) console.warn("损坏副本清理失败: storageRemoveFailed");
    return ok;
  });
}

/* ---------------------------------------------------------------- 写：主键异步 + 影子键同步 */

/**
 * 落盘（PRD §14.4 ①③⑤ · CR-002/CR-015 修订）。
 *
 * @param {Object} db  要落盘的根对象（**应为当时的 `core.getDB()`**）
 * @param {boolean} [quiet] true = 静默写（fail 分支**不弹 toast**，但**必须 console.warn**）
 * @param {Object} [opts] { keepCorrupted: true } = 跳过损坏副本清理
 *   （**仅限「损坏恢复」路径使用**：它刚写下的 `_corrupted` 副本是本次损坏的唯一原始线索，
 *   重置落盘不是 PRD §6.5 说的「下一次成功写入主键」—— 验收场景①明确「冷启动…损坏副本保留」；
 *   之后的**用户正常保存**（不传 opts）才按约定清理副本）
 * @returns {Promise<boolean>} true = 主键**已成功落盘**
 *
 * ⚠️ **「已受理」不等于「已落盘」** —— `wx.setStorage` 立即返回，真失败在 fail 回调里。
 *   所以**成功提示只能在 success 分支弹**（否则界面说「已保存」而数据没落盘 → DoD 60）。
 * ⚠️ **落盘内容在出队时以 `core.getDB()` 为真相源序列化**（CR-002）——
 *   排队期间调用方持有的旧引用可能已被回滚换掉，序列化旧引用会把「已撤销的状态」写回磁盘。
 */
function save(db, quiet, opts){
  if (!canWrite()){ if (!quiet) toastFail(); return Promise.resolve(false); }
  // Only a user save retires the recovery copy; internal reminder/seed writes retain it.
  const keepCorrupted = !!quiet || !!(opts && opts.keepCorrupted);
  return enqueueWrite(function(){
    if (!canWrite()) return false;
    const dbNow = core.getDB() || db;   // 出队时的确定状态（队列串行 → 不含后续任务的改动）
    const grantAnalytics = !!(opts && opts.grantAnalytics);
    return new Promise(function(resolve){
      try{ wx.setStorage({
        key: LS_KEY,
        data: JSON.stringify(grantAnalytics ? Object.assign({}, dbNow, { analytics: true }) : dbNow),
        success: function(){
          if (grantAnalytics) dbNow.analytics = true;
          // ── 主键落盘成功 → 影子键写入（**同步** → 顺序是可保证的事实，不是意图）──
          try{
            wx.setStorageSync(PREFS_KEY, JSON.stringify({
              analytics: dbNow.analytics !== false,
              continuousMode: dbNow.continuousMode !== false,
              notify: dbNow.notify !== false,
              dnd: !!dbNow.dnd,
              threshold: dbNow.threshold,
              everAdded: EVER_ADDED,
              favHintOff: FAV_HINT_OFF,
              deviceId: dbNow.deviceId
            }));
          }catch(e){
            // ⚠️ 影子键写失败**不影响本次保存**（主键才是真相源），但**必须留痕**：
            //   原型的 `catch(e){}` 完全无日志 → 影子键长期陈旧且无人知晓（§14.4 ①）。
            console.warn("prefsWriteFailed");
          }
          // ── 主键成功 → 按约定清理损坏副本（CR-015；恢复路径 keepCorrupted 豁免）；
          //    清理完才放行队列（可确定性验证）──
          const done = keepCorrupted ? Promise.resolve(true) : cleanupCorruptedQuiet();
          done.then(function(){ resolve(true); }, function(){ resolve(true); });
        },
        fail: function(err){
          console.warn("保存失败: storageWriteFailed");
          if (!quiet) toastFail();
          resolve(false);
        }
      }); }catch(e){ if (!quiet) toastFail(); resolve(false); }
    });
  });
}

/** 唯一的失败提示（8 个汉字 → 必须 `icon:'none'`，官方 `icon:'success'` 上限 7 字，§14.4）。 */
function toastFail(){
  wx.showToast({ title: i18n.t("toast.saveFailed"), icon: "none", duration: 2000 });
}

/**
 * 用户可见的写操作统一入口：**落盘失败就回滚，且绝不谎报成功**（PRD §6.5 / DoD 60）。
 *
 * ⚠️ **回滚必须是快照式**：取**操作前**的值，不能靠自减。
 * ⚠️ **`EVER_ADDED` 是模块级变量、不在根对象里** → `JSON.stringify(DB)` 的快照**覆盖不到它**
 *   → 必须**单独快照这个计数**，否则写盘失败后内存计数变了、磁盘影子键还是旧值 → 两侧不一致。
 *
 * ⚠️ **排队语义（CR-002 修订）**：`apply` **在任务出队时才执行**（不再是入队时同步执行）——
 *   出队时前序写任务均已完成，`apply` 读到的 `core.getDB()` 是**确定状态**；
 *   失败回滚的是「本次任务出队时」的快照，**只撤销自己的改动**，不会把别的已成功
 *   落盘的修改一起抹掉。调用方拿到的仍是 `Promise<boolean>`，只是兑现晚到队列里那一站。
 *
 * @param {Function} apply 改动内存并调用 `save()`，返回 `save()` 的 Promise
 * @param {string|Function} [okMsg] 成功提示（**只在 success 分支弹**）
 * @returns {Promise<boolean>}
 */
function commit(apply, okMsg){
  if (!canWrite()){ toastFail(); return Promise.resolve(false); }
  return enqueueWrite(function(){
    if (!canWrite()){ toastFail(); return false; }
    const s = JSON.stringify(core.getDB());
    const everBefore = EVER_ADDED;        // ⚠️ 模块级计数单独快照（不在 DB 里）
    const favBefore = FAV_HINT_OFF;       // 引导条关闭位同理（模块级，不在 DB 里）
    let p;
    try{ p = apply(); }
    catch(e){
      console.warn("写操作异常:", e && e.message);
      core.setDB(JSON.parse(s));
      EVER_ADDED = everBefore;
      FAV_HINT_OFF = favBefore;
      toastFail();
      return Promise.resolve(false);
    }
    return Promise.resolve(p).then(function(ok){
      if (!ok){
        FAV_HINT_OFF = favBefore;          // 引导条关闭位一并回滚（同为模块级状态）
        core.setDB(JSON.parse(s));         // 快照式回滚（不是自减）
        EVER_ADDED = everBefore;           // 模块级计数一并回滚
        return false;
      }
      const msg = (typeof okMsg === "function") ? okMsg() : okMsg;
      if (msg) wx.showToast({ title: msg, icon: "none", duration: 2000 });
      return true;
    }, function(){
      core.setDB(JSON.parse(s));
      EVER_ADDED = everBefore;
      FAV_HINT_OFF = favBefore;
      toastFail();
      return false;
    });
  });
}

/**
 * 内部状态写（提醒扫描置位 / 终局归档）的统一排队入口（CR-002 收口 · r1 复审）。
 * ============================================================================
 * 背景：`alerts.scanAlerts() / scanFinals()` 必须**同步返回**提示列表（两个页面都把
 * 返回值当同步对象用，改成 Promise 是实测抓过的整页渲染 bug），但置位若只做
 * 「同步改共享内存 + 把 save 排队」，它就成了**唯一在队列任务外改内存的写**——
 * 任意用户任务的在飞窗口内一旦发生，该任务失败回滚快照时会把置位**连带抹掉**
 * （去重位丢失 → 同物品同档位下次扫描重复提醒；终局则是 handledAt 丢失 → 重复终局提示）。
 *
 * 收口方式（**乐观更新 + 出队复核重放**，即 CR-002 建议里的「明确版本和失败重放策略」）：
 *   ① 扫描**同步**置位（乐观）：页面与既有同步契约立即可见；
 *   ② 落盘经本入口排进队列：任务**出队时幂等复核** —— 若乐观置位已被前序任务的失败
 *      回滚抹掉，基于出队时的确定状态**补置位**再落盘（失败重放），且**必然落盘**——
 *      扫描是唯一写者时去重事实也必须到达磁盘（否则冷启动后同档位再提醒一次）；
 *   ③ 写盘失败**不回滚**置位（与旧 quiet 语义一致：内存保留「已经提示过」的事实，
 *      避免会话内重复提示；落盘由下次扫描/任何成功写盘补上）。
 *
 * @param {Function} apply () => Promise<boolean>|boolean（改内存 + 返回 save 的 Promise；不得弹 toast）
 * @returns {Promise<boolean>} 落盘结果
 */
function commitInternal(apply){
  if (!canWrite()) return Promise.resolve(false);
  return enqueueWrite(function(){
    if (!canWrite()) return false;
    let p;
    try{ p = apply(); }
    catch(e){
      console.warn("内部写操作异常:", e && e.message);
      return Promise.resolve(false);
    }
    return Promise.resolve(p).catch(function(){ return false; });
  });
}

/** D-221: one immutable, complete undo journal; its removal commits the clear. */
const CLEAR_SLOTS = [
  { slot: "main", key: LS_KEY }, { slot: "prefs", key: PREFS_KEY },
  { slot: "aiKey", key: ai.KEY_STORAGE }, { slot: "todo", key: todoStore.TODO_KEY },
  { slot: "corrupted", key: CORRUPTED_KEY }
];
let maintenancePending = null;
let unresolved = "";
let memoryBeforeClear = null;

function clearResult(status, reason, failures){
  return { ok: status === "cleared", mainDeleted: status === "cleared", status: status, reason: reason || "",
    failures: failures || [], recoveryRequired: status === "recoveryRequired" || status === "outcomeUnknown" };
}
function pendingResult(status, reason, failures){
  runtime.setPhase(status);
  return clearResult(status, reason, failures);
}
function getMaintenanceState(){ return runtime.status(); }
function removeForClear(key){
  return runtime.removeRawState(key).then(function(state){
    if (state !== runtime.ABSENT) console.warn("storageRemoveFailed", key);
    return state;
  });
}

function decodeJournal(raw){
  let journal;
  try{ journal = typeof raw === "string" ? JSON.parse(raw) : raw; }catch(e){ return null; }
  if (!journal || journal.version !== 1 || journal.kind !== "clearAllUndo"
      || typeof journal.operationId !== "string" || !journal.operationId
      || !Number.isFinite(journal.createdAt) || !Array.isArray(journal.entries)
      || journal.entries.length !== CLEAR_SLOTS.length) return null;
  for (let i = 0; i < CLEAR_SLOTS.length; i++){
    const entry = journal.entries[i];
    if (!entry || entry.slot !== CLEAR_SLOTS[i].slot || typeof entry.present !== "boolean"
        || Object.prototype.hasOwnProperty.call(entry, "value") !== entry.present) return null;
  }
  // Reject values that cannot survive the single JSON journal unchanged.
  try{ if (!runtime.sameRaw(journal, JSON.parse(JSON.stringify(journal)))) return null; }
  catch(e){ return null; }
  return journal;
}
function rememberJournal(journal){
  journal.entries.forEach(function(entry, i){
    runtime.remember(CLEAR_SLOTS[i].key, entry.present
      ? { state: runtime.PRESENT, raw: entry.value } : { state: runtime.ABSENT });
  });
}
function matchesEntry(read, entry){
  return entry.present ? read.state === runtime.PRESENT && runtime.sameRaw(read.raw, entry.value)
    : read.state === runtime.ABSENT;
}

function invalidateSessionState(scope){
  scope = scope || "all";
  const all = scope === "all";
  const app = typeof getApp === "function" ? getApp() : null;
  if (all || scope === "todo"){
    todoStore.clearDrafts();
    if (app && app.globalData){ app.globalData.todoVoiceFill = null; app.globalData.todoLocate = null; }
  }
  if (all || scope === "ledger"){
    if (app && app.globalData) app.globalData.ledgerVoiceFill = null;
  }
  if (all) require("./weight-handoff.js").takePending();
  if (typeof getCurrentPages !== "function") return;
  getCurrentPages().forEach(function(page){
    const route = String(page && page.route || "").replace(/^\//, "");
    if (!page) return;
    if (!all && route.indexOf("pages/" + scope + "/") !== 0) return;
    if (typeof page.clearKeyDraft === "function") page.clearKeyDraft();
    else if (typeof page.invalidateSessionState === "function") page.invalidateSessionState();
  });
}
runtime.setSessionInvalidator(invalidateSessionState);

function publishReady(res){
  const app = typeof getApp === "function" ? getApp() : null;
  if (!app || !app.globalData) return;
  // Invalidate any previous read's publication before releasing maintenance.
  app._dataVersion = (app._dataVersion || 0) + 1;
  app.globalData.loadError = !!res.loadError;
  app.globalData.corrupted = !!res.corrupted;
  app.globalData.maintenance = res.maintenance || null;
  app.globalData.ready = Promise.resolve(res);
}
function finishCleared(){
  core.setDB({
    schemaVersion: core.DEFAULTS.schemaVersion, threshold: core.DEFAULTS.threshold,
    notify: core.DEFAULTS.notify, dnd: core.DEFAULTS.dnd, analytics: core.DEFAULTS.analytics,
    continuousMode: core.DEFAULTS.continuousMode, lastCategory: null, lastShelfByCat: {},
    deviceId: (core.getDB() && core.getDB().deviceId) || newDeviceId(),
    categories: core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),
    items: [], weights: [], weightSettings: weight.normSettings(null), ledgerEntries: []
  });
  EVER_ADDED = 0;
  FAV_HINT_OFF = false;
  readState = "empty";
  moduleErrors = {};
  CLEAR_SLOTS.forEach(function(target){ runtime.remember(target.key, { state: runtime.ABSENT }); });
  publishReady({ db: core.getDB(), state: "empty", writable: true, moduleErrors: {}, loadError: false });
  // The gate remains closed until all old callbacks and page drafts are invalidated.
  invalidateSessionState("all");
  unresolved = "";
  memoryBeforeClear = null;
  runtime.open();
  return clearResult("cleared");
}
async function finishRestored(reason, failures){
  // A real reread refreshes read qualification; never write/seed here.
  const res = await loadNow(true);
  if (memoryBeforeClear){
    core.setDB(memoryBeforeClear.db);
    EVER_ADDED = memoryBeforeClear.ever;
    FAV_HINT_OFF = memoryBeforeClear.fav;
    res.db = core.getDB();
  }
  // loadNow(true) has verified the original bytes. A known invalid collection
  // still restricts whole-DB writes, but must not lock the independent todo key.
  if (res.state !== "ok" && res.state !== "empty"){
    const pending = pendingResult("recoveryRequired", "restoreReadFailed", ["main", "prefs"]);
    publishReady(Object.assign(readFailure("ioError"), { maintenance: runtime.status() }));
    return pending;
  }
  res.writable = !Object.keys(res.moduleErrors).length;
  publishReady(res);
  unresolved = "";
  memoryBeforeClear = null;
  runtime.open();
  return clearResult("failed", reason || "restored", failures);
}
async function restoreJournal(journal, reason, failures){
  runtime.setPhase("rollingBack");
  rememberJournal(journal);
  unresolved = "rollback";
  for (let i = 0; i < CLEAR_SLOTS.length; i++){
    const entry = journal.entries[i], key = CLEAR_SLOTS[i].key;
    let read = await runtime.readRaw(key);
    if (!matchesEntry(read, entry)){
      // A reported failed write may still have landed; only readback decides equivalence.
      if (entry.present) await runtime.writeRaw(key, entry.value);
      else await runtime.removeRawState(key);
      read = await runtime.readRaw(key);
    }
    if (!matchesEntry(read, entry)) return pendingResult("recoveryRequired", "restoreFailed", [entry.slot]);
  }
  const removed = await removeForClear(CLEAR_UNDO_KEY);
  if (removed !== runtime.ABSENT) return pendingResult("recoveryRequired", "journalCleanupFailed", ["journal"]);
  return finishRestored(reason, failures);
}
async function recoverNow(){
  const log = await runtime.readRaw(CLEAR_UNDO_KEY);
  if (log.state === runtime.IO_ERROR) return pendingResult(unresolved === "commit" ? "outcomeUnknown" : "recoveryRequired", "journalReadFailed", ["journal"]);
  if (log.state === runtime.PRESENT){
    const journal = decodeJournal(log.raw);
    if (!journal) return pendingResult("recoveryRequired", "journalInvalid", ["journal"]);
    return restoreJournal(journal);
  }
  if (unresolved === "commit"){
    for (const target of CLEAR_SLOTS){
      if ((await runtime.readRaw(target.key)).state !== runtime.ABSENT){
        return pendingResult("outcomeUnknown", "clearUnconfirmed", [target.slot]);
      }
    }
    return finishCleared();
  }
  if (unresolved === "rollback") return finishRestored();
  unresolved = "";
  runtime.open();
  return clearResult("failed", "noPendingClear");
}
function maintenanceRun(next, action){
  if (maintenancePending) return Promise.resolve(clearResult("busy", "busy"));
  // Synchronous closure is deliberately before the first await.
  const idle = runtime.close(next);
  const run = idle.then(action).catch(function(){
    return pendingResult(unresolved === "commit" ? "outcomeUnknown" : "recoveryRequired", "maintenanceFailed", ["journal"]);
  });
  maintenancePending = run;
  run.then(function(){ if (maintenancePending === run) maintenancePending = null; });
  return run;
}
function recoverPendingClear(){ return maintenanceRun("rollingBack", recoverNow); }

function consentedClearCount(main){
  if (!main.present) return null;
  try{
    const db = typeof main.value === "string" ? JSON.parse(main.value) : main.value;
    return db && db.analytics === true && Array.isArray(db.items) ? db.items.length : null;
  }catch(e){ return null; }
}

function clearAll(){
  if (!runtime.isOpen() || maintenancePending) return Promise.resolve(clearResult("busy", runtime.reason()));
  // Preserve the key's confirmed read view before any physical deletion.
  ai.getKey();
  return maintenanceRun("preparing", async function(){
    const prior = await runtime.readRaw(CLEAR_UNDO_KEY);
    if (prior.state !== runtime.ABSENT) return recoverNow();
    memoryBeforeClear = { db: JSON.parse(JSON.stringify(core.getDB())), ever: EVER_ADDED, fav: FAV_HINT_OFF };
    const entries = [];
    for (const target of CLEAR_SLOTS){
      const read = await runtime.readRaw(target.key);
      if (read.state === runtime.IO_ERROR){
        memoryBeforeClear = null;
        runtime.open();
        return clearResult("failed", "snapshotReadFailed", [target.slot]);
      }
      entries.push(read.state === runtime.PRESENT
        ? { slot: target.slot, present: true, value: read.raw } : { slot: target.slot, present: false });
    }
    // Only this invocation may report. Recovery consumes the journal without reporting.
    const reportCount = consentedClearCount(entries[0]);
    const journal = { version: 1, kind: "clearAllUndo",
      operationId: "clear-" + Date.now() + "-" + Math.random().toString(16).slice(2), createdAt: Date.now(), entries: entries };
    let serialized;
    try{
      serialized = JSON.stringify(journal);
      if (!decodeJournal(journal) || !runtime.sameRaw(journal, JSON.parse(serialized))) throw new Error("unserializable");
    }catch(e){ memoryBeforeClear = null; runtime.open(); return clearResult("failed", "snapshotUnsupported"); }
    rememberJournal(journal);
    unresolved = "prepare";
    const written = await runtime.writeRaw(CLEAR_UNDO_KEY, serialized);
    const verified = await runtime.readRaw(CLEAR_UNDO_KEY);
    if (verified.state === runtime.ABSENT){
      unresolved = "";
      memoryBeforeClear = null;
      runtime.open();
      return clearResult("failed", "journalWriteFailed", ["journal"]);
    }
    if (verified.state !== runtime.PRESENT || !runtime.sameRaw(verified.raw, serialized)){
      return pendingResult("recoveryRequired", "journalVerifyFailed", ["journal"]);
    }
    if (!written) return restoreJournal(journal, "journalWriteFailed", ["journal"]);
    runtime.setPhase("deleting");
    for (const target of CLEAR_SLOTS){
      if ((await removeForClear(target.key)) !== runtime.ABSENT){
        return restoreJournal(journal, "deleteFailed", [target.key]);
      }
    }
    runtime.setPhase("committing");
    unresolved = "commit";
    const removed = await removeForClear(CLEAR_UNDO_KEY);
    if (removed === runtime.IO_ERROR) return pendingResult("outcomeUnknown", "commitUnconfirmed", ["journal"]);
    if (removed === runtime.PRESENT) return restoreJournal(journal, "journalDeleteFailed", ["journal"]);
    const result = finishCleared();
    if (reportCount !== null) result.reportCount = reportCount;
    return result;
  });
}

/**
 * **App 组合备份**（IF-project-01 / D-167 · PRD §5.7 / §7.3）。
 * ============================================================================
 * 输出 = `core.exportPayload()` 的 **11 键**（L1 信封）+ 顶层 `todo` = **12 键**。
 * ⚠️ **`todo` 值 = 待办存储信封的同构副本**（`version` / `tasks` / `updatedAt`）→
 *   `updatedAt` 取**存储原值**（数据最后更新时间），**不是**导出时刻；
 *   导出时刻**只由顶层 `exportedAt` 承载**（同一个文件里出现两次「导出时刻」→ 将来对不上时无法判断哪个对）。
 * ⚠️ **信封由 `utils/todo.js` 的 `exportTasksPayload()` 构造（唯一一份）** →
 *   组合备份与独立导出（`pages/todo/export`）**形状必然一致**（各拼一份 = 迟早漂）。
 * ⚠️ **待办读不出来 → 备份失败退出**（**不得**以空数组冒充完整备份）：
 *   那会让用户拿着一份「备份里没有待办」的文件去换机 → **用户的待办静默丢失**。
 * ⚠️ **合法空态**（本机没有待办）→ 正常导出，`tasks` 为空数组（这是**正常态**，不是失败）。
 *
 * @param {*} [now] 导出时刻（毫秒；缺省 → 用 L1 信封自带的 `exportedAt`）
 * @returns {Promise<{ok:boolean, reason:string, json:(string|null), todoState:(string|null)}>}
 *   - `ok:true` → `json` = 12 键 JSON 文本（页面拿去写剪贴板），`reason:""`
 *   - `ok:false` → `json:null`，`reason` ∈ {`"todoReadFailed"`, `"exportFailed"`}
 *     （**页面据此给用户提示**，不许把失败当成功）
 *   - `todoState` = 待办读盘状态（`ok`/`empty`/`corrupted`/`badVersion`）→ 排查用
 */
function exportBackup(now){
  return enqueueWrite(function(){
    if (!canWrite()) return { ok: false, reason: "mainReadFailed", json: null, todoState: null };
    const db = core.getDB();
    if (!db) return { ok: false, reason: "exportFailed", json: null, todoState: null };
    if (!Array.isArray(db.weights) || !db.weights.every(weight.isValidSummaryRecord)
        || !Array.isArray(db.ledgerEntries) || !db.ledgerEntries.every(ledger.isValidSummaryEntry)){
      return { ok: false, reason: "mainReadFailed", json: null, todoState: null };
    }
    return todoStore.loadState().then(function(res){
    // ⚠️ **错误态 → 失败退出**（`isReadError` 是唯一判据 · 页面层不许自己写 `state !== READ_OK`）
    if (todoStore.isReadError(res.state)){
      // ⚠️ **日志里用函数名**（`exportBackup`）而不是中文功能名 → 第四闸 DoD 61 的
      //   「不得用『备份』一词」文本守卫扫的是**去注释后的源码**（用户可见文案不许承诺备份功能）。
      console.warn("exportBackup 失败：待办读盘状态 " + res.state);
      return { ok: false, reason: "todoReadFailed", json: null, todoState: res.state };
    }
    let payload = null;
    try{
      // ⚠️ **L1 信封是唯一事实源**（本文件不另拼一份 11 键）
      payload = JSON.parse(core.exportPayload());
    }catch(e){
      console.warn("exportBackup 失败：L1 导出产物生成异常:", e && e.message);
      return { ok: false, reason: "exportFailed", json: null, todoState: res.state };
    }
    // ⚠️ **顶层 `exportedAt` = 导出时刻**（调用方给了 `now` 就用它 → 单测可确定）
    const t = Number(now);
    if (isFinite(t)) payload.exportedAt = new Date(t).toISOString();
    // ⚠️ **`todo` = 存储信封的同构副本**（`updatedAt` 取存储原值）
    payload.todo = todo.exportTasksPayload(res.tasks, {
      updatedAt: (res.envelope && res.envelope.updatedAt) || 0
    });
    return { ok: true, reason: "", json: JSON.stringify(payload), todoState: res.state };
    });
  }, function(){ return { ok: false, reason: runtime.reason(), json: null, todoState: null }; });
}

/** 写影子键（**同步**）：只在主键成功之后调用。 */
function writePrefs(extra){
  const db = core.getDB() || {};
  const payload = {
    analytics: db.analytics !== false,
    continuousMode: db.continuousMode !== false,
    notify: db.notify !== false,
    dnd: !!db.dnd,
    threshold: db.threshold,
    everAdded: EVER_ADDED,
    favHintOff: FAV_HINT_OFF,
    deviceId: db.deviceId
  };
  Object.assign(payload, extra || {});
  try{ wx.setStorageSync(PREFS_KEY, JSON.stringify(payload)); }
  catch(e){ console.warn("prefsWriteFailed"); }
}

/**
 * 引导条关闭位等**只在影子键**里的设备状态 —— 单独落盘（quiet 写，§5.1 F1.8）。
 * ⚠️ 走 quiet：最坏后果是重启后引导条重现一次，属**可接受降级**；
 *   但 quiet 的 fail 分支**必须 console.warn**（不能静默）。
 * ⚠️ **排进统一写队列**（CR-002）：影子键是整份覆盖写 —— 不排队的话，
 *   它会和队列里 `save` 的影子键写入互相覆盖（后写的赢 → 丢掉先写的那份偏好）。
 */
function savePrefsQuiet(extra){
  if (!canWrite()) return Promise.resolve(false);
  return enqueueWrite(function(){
    if (!canWrite()) return false;
    writePrefs(extra);
    return true;
  });
}

module.exports = {
  LS_KEY: LS_KEY,
  PREFS_KEY: PREFS_KEY,
  CORRUPTED_KEY: CORRUPTED_KEY,
  THRESHOLD_SET: THRESHOLD_SET,
  load: load,
  canWrite: canWrite,
  getReadState: getReadState,
  migrate: migrate,
  save: save,
  commit: commit,
  commitInternal: commitInternal,
  clearAll: clearAll,
  recoverPendingClear: recoverPendingClear,
  getMaintenanceState: getMaintenanceState,
  invalidateSessionState: invalidateSessionState,
  CLEAR_UNDO_KEY: CLEAR_UNDO_KEY,
  /** App 组合备份（12 键 · IF-project-01）：调用方 = 设置中心导出按钮。 */
  exportBackup: exportBackup,
  writeCorruptedCopy: writeCorruptedCopy,
  newDeviceId: newDeviceId,
  getEverAdded: getEverAdded,
  setEverAdded: setEverAdded,
  getFavHintOff: getFavHintOff,
  setFavHintOff: setFavHintOff,
  savePrefsQuiet: savePrefsQuiet
};
