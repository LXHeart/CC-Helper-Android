/**
 * L1 单测 · 首次设备标识的可靠持久化（2026-10-25 审查批次 1 回归 · CR-014）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/additional-probes.cjs` 的
 * DEVICE_ID_NOT_PERSISTED 探针场景 —— 探针断言**旧缺陷行为**（两次空存储加载生成不同
 * deviceId、首次加载不写存储）；这里断言**期望行为**：
 *
 * - 全新存储上首次加载会**新生成**标识（`deviceIdFresh: true`），app 启动链必须
 *   **立刻把它落盘**（排队进统一写队列）→ 仅浏览、从不保存物品的用户冷启动后标识稳定；
 * - 损坏恢复路径**沿用影子键里的既有标识**，且**不覆盖用户的隐私偏好**（analytics 等）；
 * - 存储失败有明确降级：console.warn 留痕，后续任何成功写盘都会带上该标识。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const storage = require("../utils/storage.js");
const core = require("../utils/core.js");

/* ---------- wx 桩（读写自动完成，设备盘口 store 模拟「同一台设备」跨冷启动） ---------- */
function makeDiskWx(disk){
  const d = disk || {};
  const calls = { writes: [], toasts: [], warns: [] };
  const prevWarn = console.warn;
  console.warn = function(){
    calls.warns.push(Array.prototype.slice.call(arguments).join(" "));
  };
  return {
    disk: d,
    calls: calls,
    restoreWarn(){ console.warn = prevWarn; },
    getStorage(arg){
      if (d[arg.key] === undefined){ arg.fail && arg.fail({ errMsg: "getStorage:fail data not found" }); return; }
      arg.success && arg.success({ data: d[arg.key] });
    },
    getStorageInfo(arg){ arg.success({keys:Object.keys(d)}); },
    setStorage(arg){
      calls.writes.push(arg.key);
      if (arg.key === "__fail__"){ arg.fail && arg.fail({ errMsg: "injected" }); return; }
      d[arg.key] = arg.data;
      arg.success && arg.success({});
    },
    setStorageSync(key, data){ d[key] = data; },
    removeStorage(arg){ delete d[arg.key]; arg.success && arg.success({}); },
    getStorageSync(key){ return d[key] === undefined ? "" : d[key]; },
    removeStorageSync(key){ delete d[key]; },
    showToast(arg){ calls.toasts.push(arg.title); },
    reportEvent(){},
    reLaunch(arg){ (calls.reLaunches = calls.reLaunches || []).push(arg && arg.url); }
  };
}

function withWx(wx, fn){
  const prev = global.wx;
  global.wx = wx;
  return Promise.resolve()
    .then(fn)
    .then(function(v){ global.wx = prev; return v; },
          function(e){ global.wx = prev; throw e; });
}

const tick = function(){ return new Promise(function(r){ setImmediate(r); }); };
async function drain(){ await tick(); await tick(); await tick(); }

/** 把 app.js 当一次「冷启动」跑：App 桩捕获定义 → onLaunch → 等 ready + 写队列排空。 */
async function coldLaunch(){
  let appCfg = null;
  global.App = function(o){ appCfg = o; };
  const p = require.resolve("../app.js");
  delete require.cache[p];
  require("../app.js");
  appCfg.onLaunch.call(appCfg);
  const ready = await appCfg.globalData.ready;
  await drain();
  return { app: appCfg, ready: ready };
}

test("CR-014：仅浏览（不录任何物品）→ 首次冷启动标识已落盘，第二次冷启动标识稳定", async () => {
  const wx = makeDiskWx();          // 全新设备：空存储
  try {
    await withWx(wx, async function(){
      // —— 第一次冷启动：空存储 → load 生成新 deviceId（fresh）→ app 必须立刻落盘 ——
      const first = await coldLaunch();
      assert.ok(first.ready.db.deviceId, "首次启动必须已有设备标识");
      assert.notEqual(wx.disk[storage.LS_KEY], undefined,
        "仅浏览也必须把含 deviceId 的库落盘（旧实现首次加载不写存储）");
      assert.equal(JSON.parse(wx.disk[storage.LS_KEY]).deviceId, first.ready.db.deviceId,
        "落盘的主键里必须有同一个 deviceId");
      assert.ok(wx.calls.writes.indexOf(storage.LS_KEY) >= 0, "确实发生过主键写");

      // —— 第二次冷启动（同一块「磁盘」）→ 标识必须稳定 ——
      const second = await coldLaunch();
      assert.equal(second.ready.db.deviceId, first.ready.db.deviceId,
        "冷启动后设备标识必须稳定（旧实现每次空加载都换新标识）");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-014：storage.load 契约 —— 空存储返回 deviceIdFresh:true；落盘后再 load 同一标识且 fresh:false", async () => {
  const wx = makeDiskWx();
  try {
    await withWx(wx, async function(){
      const r1 = await storage.load();
      assert.equal(r1.deviceIdFresh, true, "空存储首次加载必然是新标识");
      core.setDB(r1.db);

      // app 启动链对 fresh 的响应：立刻落盘（quiet）
      const ok = await storage.save(r1.db, true);
      assert.equal(ok, true);

      const r2 = await storage.load();
      assert.equal(r2.db.deviceId, r1.db.deviceId, "落盘后再读必须是同一个标识");
      assert.equal(r2.deviceIdFresh, false, "已有标识不得再标记为 fresh（也不应重新生成）");

      const r3 = await storage.load();
      assert.equal(r3.db.deviceId, r1.db.deviceId, "再读仍稳定");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-014：损坏恢复 → 沿用影子键里的既有标识与隐私偏好，重置落盘后仍保留", async () => {
  const wx = makeDiskWx();
  try {
    await withWx(wx, async function(){
      wx.disk[storage.LS_KEY] = "{ 这不是 JSON";          // 主键损坏
      wx.disk[storage.PREFS_KEY] = JSON.stringify({ deviceId: "d-old", analytics: false, notify: false });

      const readonly = await storage.load();
      assert.equal(readonly.corrupted,true);
      assert.equal(readonly.writable,false);
      const r1 = await storage.load({recoverCorrupted:true});
      assert.equal(r1.corrupted, true);
      assert.equal(r1.db.deviceId, "d-old", "损坏恢复必须沿用旧标识（DoD 64）");
      assert.equal(r1.db.analytics, false, "损坏恢复不得把隐私开关复位为「开启」（§7.5）");
      assert.equal(r1.db.notify, false, "通知开关同样从影子键恢复");
      assert.equal(r1.deviceIdFresh, false, "影子键里已有标识 → 不是新设备");

      // v2: 受保护恢复已完成原文副本校验及重置，不能手动绕过写资格。
      assert.equal(r1.writable,true);
      assert.equal(wx.disk[storage.CORRUPTED_KEY],"{ 这不是 JSON");

      const r2 = await storage.load();
      assert.equal(r2.corrupted, false, "重置落盘后主键有效");
      assert.equal(r2.db.deviceId, "d-old", "标识在恢复落盘后保持");
      assert.equal(r2.db.analytics, false, "隐私偏好在恢复落盘后保持");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-015（复审）：损坏冷启动（app.onLaunch 全链路）完成后 `_corrupted` 副本仍在；之后的正常保存才清理", async () => {
  const wx = makeDiskWx();
  try {
    await withWx(wx, async function(){
      wx.disk[storage.LS_KEY] = "{ 这不是 JSON";          // 冷启动前主键已损坏
      wx.disk[storage.PREFS_KEY] = JSON.stringify({ deviceId: "d-old" });

      const launched = await coldLaunch();
      assert.equal(launched.ready.corrupted, true, "前置：本次启动走了损坏恢复分支");
      assert.equal(launched.ready.db.deviceId, "d-old");
      assert.ok(wx.disk[storage.CORRUPTED_KEY],
        "冷启动完成后损坏副本必须仍在（PRD §6.5 验收场景①「冷启动…损坏副本保留」；"
        + "旧实现 save 成功即清副本，把刚写下的唯一诊断线索删掉）");
      assert.notEqual(wx.disk[storage.LS_KEY], undefined, "重置后的空库已落盘");

      // 保留期上界：用户之后的正常保存（不带 keepCorrupted）→ 副本按约定清理
      core.setDB(launched.ready.db);
      const ok = await storage.save(core.getDB(), false);
      assert.equal(ok, true);
      assert.equal(wx.disk[storage.CORRUPTED_KEY], undefined,
        "下一次成功写入主键（用户正常保存）后副本按 PRD §6.5 清理");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-014：全新设备但影子键已有隐私偏好 → 初始化落盘不覆盖用户选择", async () => {
  const wx = makeDiskWx();
  try {
    await withWx(wx, async function(){
      wx.disk[storage.PREFS_KEY] = JSON.stringify({ analytics: false });   // 用户关过埋点，主键还没有

      const r1 = await storage.load();
      assert.equal(r1.deviceIdFresh, true, "主键缺失 → 标识是新生的");
      assert.equal(r1.db.analytics, false, "隐私偏好仍从影子键恢复");

      core.setDB(r1.db);
      await storage.save(r1.db, true);       // 初始化落盘（app 的 fresh-save）

      const r2 = await storage.load();
      assert.equal(r2.db.analytics, false, "初始化落盘绝不能把隐私开关写回默认开启");
      assert.equal(r2.db.deviceId, r1.db.deviceId);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-014：首次落盘失败 → console.warn 留痕（有明确降级路径，不静默）", async () => {
  const wx = makeDiskWx();
  try {
    await withWx(wx, async function(){
      const r1 = await storage.load();
      core.setDB(r1.db);
      // 注入主键写失败（模拟初始化落盘失败）
      wx.disk["__fail__"] = "";
      const prevLS = storage.LS_KEY;
      const origSet = wx.setStorage;
      wx.setStorage = function(arg){
        if (arg.key === prevLS){ arg.fail && arg.fail({ errMsg: "setStorage:fail quota" }); return; }
        return origSet(arg);
      };
      const ok = await storage.save(r1.db, true);
      wx.setStorage = origSet;
      delete wx.disk["__fail__"];
      assert.equal(ok, false, "落盘确实失败了");
      assert.ok(wx.calls.warns.some(function(w){ return w.indexOf("保存失败") >= 0; }),
        "失败必须 console.warn 留痕（降级路径可观测），实得 " + JSON.stringify(wx.calls.warns));
      // 降级：后续任何一次成功写盘都会带上该标识（内存里的 db.deviceId 仍在）
      const ok2 = await storage.save(core.getDB(), true);
      assert.equal(ok2, true);
      assert.equal(JSON.parse(wx.disk[storage.LS_KEY]).deviceId, r1.db.deviceId,
        "下次成功写盘会补上设备标识的持久化");
    });
  } finally { wx.restoreWarn(); }
});
