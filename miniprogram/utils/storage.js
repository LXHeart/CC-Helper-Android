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
const i18n = require("../i18n/index.js");
/* ⚠️ **识别密钥的 storage key 只有一个定义处**（§7.3 / DoD 98）——
   `ai.js` 是唯一权威；这里直接引它，**不复制字符串常量**（复制 = 迟早漂移）。 */
const ai = require("./ai.js");

/** 主键（与原型同一个 key —— 将来若做 H5↔小程序数据互导，可直接复用）。 */
const LS_KEY = "shelf-life-manager-v1";
/** 偏好影子键（§7.5）：主键整份损坏时用它把用户的关键选择救回来。 */
const PREFS_KEY = LS_KEY + "_prefs";
/** 损坏副本（§14.4 ④ / DoD 63）：检测到主键损坏时留一份供事后诊断；
 *  **「清空全部数据」必须同时删掉它** —— 否则用户以为清干净了，设备上还留着完整副本。 */
const CORRUPTED_KEY = LS_KEY + "_corrupted";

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
function setEverAdded(v){ EVER_ADDED = Number(v) || 0; return EVER_ADDED; }
function getFavHintOff(){ return FAV_HINT_OFF; }
function setFavHintOff(v){ FAV_HINT_OFF = !!v; return FAV_HINT_OFF; }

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
 * 「读不到」在 v1.0 的语义是「首次启动或数据损坏」，不是「程序出错」。
 */
function readMain(){
  return new Promise(function(resolve){
    wx.getStorage({
      key: LS_KEY,
      success: function(res){ resolve({ ok:true, raw: res.data }); },
      fail: function(){ resolve({ ok:false, raw:null }); }
    });
  });
}

/** 异步读影子键（同为主键**异步**读 —— 官方「注意」里同步读写会拖慢启动）。 */
function readPrefs(){
  return new Promise(function(resolve){
    wx.getStorage({
      key: PREFS_KEY,
      success: function(res){
        let p = {};
        try{ p = (typeof res.data === "string" ? JSON.parse(res.data) : res.data) || {}; }catch(e){ p = {}; }
        resolve(p);
      },
      fail: function(){ resolve({}); }
    });
  });
}

/**
 * 读取并归一化整库。
 * @returns {Promise<{db:Object, corrupted:boolean}>}
 */
function load(){
  return Promise.all([readMain(), readPrefs()]).then(function(r){
    const main = r[0], prefs = r[1];
    let parsed = null, raw = null, corrupted = false;
    if (main.ok && main.raw !== null && main.raw !== undefined && main.raw !== ""){
      raw = typeof main.raw === "string" ? main.raw : JSON.stringify(main.raw);
      try{ parsed = JSON.parse(raw); }
      catch(e){ console.warn("读取本地数据失败:", e && e.message); corrupted = true; }
    }
    // ⚠️ **合法 JSON ≠ 合法数据库**：结构错（items 不是数组等）同样是「数据损坏」，
    //   必须走同一条兜底路径（留副本 + 提示），不能静默清空用户真实数据（§6.5 / DoD 20）
    if (!corrupted && raw){
      const structurallyBad = !(parsed && typeof parsed === "object" && !Array.isArray(parsed)
        && Array.isArray(parsed.items)
        && (parsed.categories === undefined || Array.isArray(parsed.categories)));
      if (structurallyBad) corrupted = true;
    }
    if (!corrupted && parsed && Array.isArray(parsed.items)){
      // 「曾录入件数」**只在主键有效时恢复**：数据损坏被重置 ≠「用户删光了」——
      //   此时对用户说「你删掉了 N 件物品」，是**把用户没做过的事说成他做过**。
      EVER_ADDED = Number(prefs.everAdded) || 0;
      FAV_HINT_OFF = !!prefs.favHintOff;
      // ⚠️ **白名单合并**，不是整体搬 parsed —— 导出产物比存储多一个 `exportedAt`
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
          ? parsed.lastShelfByCat : {},
        // ⚠️ `defaultTool` 必须**过容错解析**（§4.4.2 末行 / DoD 68②）：
        //   脏值（不存在 / 指向占位工具）→ 归一化为 null，**不得**被当成有效默认。
        defaultTool: core.resolveDefaultTool(parsed.defaultTool)
      };
      migrate(db);
      return { db: db, corrupted: false, rawDefaultTool: parsed.defaultTool };
    }
    // ⚠️ **恢复用户的关键选择**（§7.5 / DoD 58）—— 主键坏了不等于用户的选择作废。
    //   尤其 `analytics`：它是隐私开关，静默复位为「开启」= 用户在不知情下重新开始上报。
    EVER_ADDED = 0;
    FAV_HINT_OFF = !!prefs.favHintOff;
    const fresh = {
      schemaVersion: core.DEFAULTS.schemaVersion,
      threshold: THRESHOLD_SET.indexOf(prefs.threshold) >= 0 ? prefs.threshold : core.DEFAULTS.threshold,
      notify: prefs.notify !== undefined ? prefs.notify : core.DEFAULTS.notify,
      dnd: prefs.dnd !== undefined ? prefs.dnd : core.DEFAULTS.dnd,
      analytics: prefs.analytics !== undefined ? prefs.analytics : core.DEFAULTS.analytics,
      continuousMode: prefs.continuousMode !== undefined ? prefs.continuousMode : core.DEFAULTS.continuousMode,
      lastCategory: null,
      lastShelfByCat: {},
      // ⚠️ 损坏重置后 `defaultTool` 归空（§7.5）：它**不进影子键**
      defaultTool: null,
      // ⚠️ **沿用旧 `deviceId`，不得重新生成**（DoD 64）
      deviceId: prefs.deviceId || newDeviceId(),
      categories: core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),
      items: [],
      // ⚠️ **r55 · 瘦了么体重记录**：损坏重置的**新库**也必须带 `weights` 与 `weightSettings`
      //   → 否则存储根对象键集合**按路径而异**（正常读盘 15 键 / 损坏重置 15 键）→
      //   §7.5「恒为 15 键」这条不变量就退化成伪不变量（DoD 58）。
      weights: [],
      weightSettings: weight.normSettings(null),
      // ⚠️ **r62 · 记账账目**：损坏重置的**新库**也必须带 `ledgerEntries` 键
      //   → 否则存储根对象键集合**按路径而异**（正常读盘 15 键 / 损坏重置 15 键）→
      //   §7.5「恒为 15 键」这条不变量就退化成伪不变量（DoD 58）。
      ledgerEntries: []
    };
    return { db: fresh, corrupted: corrupted, raw: raw, rawDefaultTool: null };
  });
}

/**
 * 损坏副本（§14.4 ④ / DoD 63）：把读坏的原始内容另存一份，供事后诊断。
 * ⚠️ **「清空全部数据」必须同时删掉它**（见 `clearAll`）——
 *   否则用户以为「清空了全部数据」，设备上却还留着完整台账的副本 → **隐私承诺的漏洞**。
 */
function writeCorruptedCopy(raw){
  return new Promise(function(resolve){
    wx.setStorage({
      key: CORRUPTED_KEY,
      data: raw || "",
      success: function(){ resolve(true); },
      fail: function(err){
        console.warn("损坏副本写入失败:", err && (err.errMsg || err.message));
        resolve(false);
      }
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
  if (!db.deviceId) db.deviceId = newDeviceId();
  return db;
}

/* ---------------------------------------------------------------- 写：主键异步 + 影子键同步 */

/**
 * 落盘（PRD §14.4 ①③⑤）。
 *
 * @param {Object} db  要落盘的根对象
 * @param {boolean} [quiet] true = 静默写（fail 分支**不弹 toast**，但**必须 console.warn**）
 * @returns {Promise<boolean>} true = 主键**已成功落盘**
 *
 * ⚠️ **「已受理」不等于「已落盘」** —— `wx.setStorage` 立即返回，真失败在 fail 回调里。
 *   所以**成功提示只能在 success 分支弹**（否则界面说「已保存」而数据没落盘 → DoD 60）。
 */
function save(db, quiet){
  core.setDB(db);
  return new Promise(function(resolve){
    wx.setStorage({
      key: LS_KEY,
      data: JSON.stringify(db),      // ⚠️ 显式存 JSON 串 → 与原型的「主键是 JSON 文本」完全同构
      success: function(){
        // ── 主键落盘成功 → 影子键写入（**同步** → 顺序是可保证的事实，不是意图）──
        try{
          wx.setStorageSync(PREFS_KEY, JSON.stringify({
            analytics: db.analytics !== false,
            continuousMode: db.continuousMode !== false,
            notify: db.notify !== false,
            dnd: !!db.dnd,
            threshold: db.threshold,
            everAdded: EVER_ADDED,
            favHintOff: FAV_HINT_OFF,
            deviceId: db.deviceId
          }));
        }catch(e){
          // ⚠️ 影子键写失败**不影响本次保存**（主键才是真相源），但**必须留痕**：
          //   原型的 `catch(e){}` 完全无日志 → 影子键长期陈旧且无人知晓（§14.4 ①）。
          console.warn("偏好影子键写入失败:", e && e.message);
        }
        resolve(true);
      },
      fail: function(err){
        console.warn("保存失败:", err && (err.errMsg || err.message));
        if (!quiet) toastFail();
        resolve(false);
      }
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
 * @param {Function} apply 改动内存并调用 `save()`，返回 `save()` 的 Promise
 * @param {string|Function} [okMsg] 成功提示（**只在 success 分支弹**）
 * @param {string} [snap] 可选：内存快照（调用方须在**任何改动之前**取）
 * @returns {Promise<boolean>}
 */
function commit(apply, okMsg, snap){
  const s = (snap !== undefined) ? snap : JSON.stringify(core.getDB());
  const everBefore = EVER_ADDED;        // ⚠️ 模块级计数单独快照（不在 DB 里）
  let p;
  try{ p = apply(); }
  catch(e){
    console.warn("写操作异常:", e && e.message);
    core.setDB(JSON.parse(s));
    EVER_ADDED = everBefore;
    toastFail();
    return Promise.resolve(false);
  }
  return Promise.resolve(p).then(function(ok){
    if (!ok){
      core.setDB(JSON.parse(s));         // 快照式回滚（不是自减）
      EVER_ADDED = everBefore;           // 模块级计数一并回滚
      return false;
    }
    const msg = (typeof okMsg === "function") ? okMsg() : okMsg;
    if (msg) wx.showToast({ title: msg, icon: "none", duration: 2000 });
    return true;
  });
}

/**
 * 「清空全部数据」（§5.7 / §6.5 / DoD 63）。
 * ⚠️ **必须同时删掉 `_corrupted` 副本** —— 否则用户以为清干净了，
 *   设备上却还留着完整台账的副本（这是**隐私承诺的漏洞**，不是单纯的清理问题，§14.4 ④）。
 */
function clearAll(){
  core.setDB({
    schemaVersion: core.DEFAULTS.schemaVersion,
    threshold: core.DEFAULTS.threshold,
    notify: core.DEFAULTS.notify,
    dnd: core.DEFAULTS.dnd,
    analytics: core.DEFAULTS.analytics,
    continuousMode: core.DEFAULTS.continuousMode,
    defaultTool: null,
    lastCategory: null,
    lastShelfByCat: {},
    deviceId: (core.getDB() && core.getDB().deviceId) || newDeviceId(),
    categories: core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),
    items: [],
    // ⚠️ **r55 · 瘦了么体重记录**（模块 PRD B6.3）：清空数据时，
    //   体重记录与保质期管家台账**一并清空**（同一存储根对象的语义）→
    //   漏了 → 用户以为「清空了全部数据」，设备上还留着体重记录 = **隐私承诺的漏洞**（同 DoD 63 的口径）。
    weights: [],
    // ⚠️ 工具设置（目标 / 身高 / 显示单位）**一并清空** → 清空后回到「未设目标」的出厂态
    weightSettings: weight.normSettings(null)
  });
  EVER_ADDED = 0;
  FAV_HINT_OFF = false;
  return new Promise(function(resolve){
    // ⚠️ **先删主键**（真相源），再删影子键与损坏副本。
    wx.removeStorage({
      key: LS_KEY,
      success: function(){
        removeQuiet(PREFS_KEY);
        removeQuiet(CORRUPTED_KEY);      // ⚠️ DoD 63：损坏副本必须一起删
        // ⚠️ **识别密钥必须一起清**（r27 / DoD 98）——
        //   「清空全部数据」若把密钥留在设备上 = **清了台账却留了一把能花钱的钥匙**
        //   （用户以为已经清干净 → 设备被人拿到时密钥仍可用）。
        removeQuiet(ai.KEY_STORAGE);
        resolve(true);
      },
      fail: function(err){
        console.warn("清空失败:", err && (err.errMsg || err.message));
        toastFail();
        resolve(false);
      }
    });
  });
}

/** 删一个键；失败只留痕，不影响主流程（清空的主键已成功）。 */
function removeQuiet(key){
  try{
    wx.removeStorage({
      key: key,
      success: function(){},
      fail: function(err){ console.warn("删除 " + key + " 失败:", err && (err.errMsg || err.message)); }
    });
  }catch(e){ console.warn("删除 " + key + " 失败:", e && e.message); }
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
  catch(e){ console.warn("偏好影子键写入失败:", e && e.message); }
}

/**
 * 引导条关闭位等**只在影子键**里的设备状态 —— 单独落盘（quiet 写，§5.1 F1.8）。
 * ⚠️ 走 quiet：最坏后果是重启后引导条重现一次，属**可接受降级**；
 *   但 quiet 的 fail 分支**必须 console.warn**（不能静默）。
 */
function savePrefsQuiet(extra){
  writePrefs(extra);
}

module.exports = {
  LS_KEY: LS_KEY,
  PREFS_KEY: PREFS_KEY,
  CORRUPTED_KEY: CORRUPTED_KEY,
  THRESHOLD_SET: THRESHOLD_SET,
  load: load,
  migrate: migrate,
  save: save,
  commit: commit,
  clearAll: clearAll,
  writeCorruptedCopy: writeCorruptedCopy,
  newDeviceId: newDeviceId,
  getEverAdded: getEverAdded,
  setEverAdded: setEverAdded,
  getFavHintOff: getFavHintOff,
  setFavHintOff: setFavHintOff,
  savePrefsQuiet: savePrefsQuiet
};
