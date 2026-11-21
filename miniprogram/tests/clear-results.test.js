/**
 * L1 单测 · 删除结果如实上报（2026-10-25 审查批次 1 回归 · CR-009）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * CLEAR_SUCCESS_WITH_SECRETS_REMAINING / CLEAR_KEY_FALSE_SUCCESS 探针场景 ——
 * 探针断言**旧缺陷行为**；这里断言**期望行为**：
 *
 * - **场景 A（清空附属键）**：主键删成后，附属键（影子键 / 损坏副本 / 识别密钥）
 *   **逐个删除并等待真实结果**，逐一注入失败 → 不得谎报「已清空全部数据」；
 *   IF03 v2 / D-221：任一失败完整回滚；恢复完毕后新的确认清空才允许删除。
 * - **场景 B（单独清密钥）**：设置页 `onClearAiKey` 必须核对 `ai.clearKey()` 的真实结果；
 *   底层删除失败 → 提示「清除失败」并展示**真实**配置状态（仍已配置）；
 *   重试成功 → 「已清除」+ 未配置状态。日志/提示不含密钥内容。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const storage = require("../utils/storage.js");
const core = require("../utils/core.js");
const ai = require("../utils/ai.js");

/* ---------- 可控时序的 wx 桩（删除不自动完成 → 测试注入成败） ---------- */
function makeGateWx(){
  const store = {};
  const pending = { writes: [], removes: [], toasts: [], warns: [] };
  const prevWarn = console.warn;
  console.warn = function(){
    pending.warns.push(Array.prototype.slice.call(arguments).join(" "));
  };
  return {
    store: store,
    pending: pending,
    restoreWarn(){ console.warn = prevWarn; },
    getStorage(arg){
      if (store[arg.key] === undefined){ arg.fail && arg.fail({ errMsg: "getStorage:fail data not found" }); return; }
      arg.success && arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){ arg.success({keys:Object.keys(store)}); },
    setStorage(arg){ pending.writes.push(arg); },
    setStorageSync(key, data){ store[key] = data; },
    removeStorage(arg){ pending.removes.push(arg); },
    getStorageSync(key){ return store[key] === undefined ? "" : store[key]; },
    removeStorageSync(key){
      if (store[key] === undefined) return;
      delete store[key];               // 可被测试替换成抛错来注入失败
    },
    showToast(arg){ pending.toasts.push(arg.title); },
    reportEvent(){},
    getAccountInfoSync(){ return { miniProgram: { envVersion: "develop" } }; },
    setNavigationBarTitle(){}
  };
}

function withWx(wx, fn){
  const prev = global.wx, prevGetApp = global.getApp;
  global.wx = wx;
  const app={globalData:{loadError:false,ready:Promise.resolve()}};
  global.getApp=()=>app;
  return Promise.resolve()
    .then(fn)
    .then(function(v){ global.wx = prev; global.getApp=prevGetApp; return v; },
          function(e){ global.wx = prev; global.getApp=prevGetApp; throw e; });
}

const tick = function(){ return new Promise(function(r){ setImmediate(r); }); };

/** 逐个完成挂起的删除；decide(r) -> "ok" | "fail"；不传则「键在→删成功，不在→平台 not found」。 */
async function settleRemoves(wx, decide){
  while (wx.pending.removes.length || wx.pending.writes.length){
    // D-221 adds a journal preparation write and rollback writes; drive actual IO, not business mocks.
    await settleWrites(wx);
    if (!wx.pending.removes.length) continue;
    const r = wx.pending.removes.shift();
    const verdict = (typeof decide === "function")
      ? decide(r)
      : (decide || (wx.store[r.key] === undefined ? "fail" : "ok"));
    if (verdict === "ok"){ delete wx.store[r.key]; r.success && r.success({}); }
    else { r.fail && r.fail({ errMsg: "removeStorage:fail" }); }
    await tick(); await tick();
  }
}

async function settleWrites(wx){
  while (wx.pending.writes.length){
    const w = wx.pending.writes.shift();
    wx.store[w.key] = w.data;
    w.success && w.success({});
    await tick(); await tick();
  }
}

function baseDB(items){
  return {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true,
    categories: [{ id: "c_cos", name: "化妆品", def: true, order: 1 }],
    lastCategory: null, lastShelfByCat: {}, deviceId: "d-test",
    items: items || []
  };
}

/** 预置一个「什么都有」的设备：主库、影子键、损坏副本、识别密钥（**合成假值**，非真实密钥）。 */
async function seedAllKeys(wx){
  const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
  wx.store[storage.LS_KEY] = JSON.stringify(db);
  wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 4, deviceId: "d-test" });
  wx.store[storage.CORRUPTED_KEY] = "raw corrupted snapshot";
  wx.store[ai.KEY_STORAGE] = "sk-test-fake-key-0001";   // 合成桩值：仅用于验证「删没删掉」
  assert.equal((await storage.load()).writable,true);
  storage.setEverAdded(4);
  storage.setFavHintOff(false);
}

/* ============================================================ 场景 A：clearAll 附属键逐键失败 */

for (const stuck of [storage.PREFS_KEY, storage.CORRUPTED_KEY, ai.KEY_STORAGE]){
  test("CR-009A：主键删成但「" + stuck + "」删除失败 → ok=false、failures 精确点名、不谎报已清空", async () => {
    const wx = makeGateWx();
    try {
      await withWx(wx, async function(){
        await seedAllKeys(wx);
        const before = structuredClone(wx.store);
        const p = storage.clearAll();
        await tick();
        await settleRemoves(wx, function(r){ return r.key === stuck ? "fail" : "ok"; });
        const res = await p;

        assert.equal(res.mainDeleted, false, "IF03v2: failed restores main; diagnostic is not success");
        assert.equal(res.status, "failed");
        assert.deepEqual(wx.store, before, "all raw keys and journal absence restored");
        assert.equal(res.ok, false, "有附属键残留 → 整体不得报告成功");
        assert.deepEqual(res.failures, [stuck], "failures 必须精确点名残留键（实得 " + JSON.stringify(res.failures) + "）");
        assert.equal(wx.store[storage.LS_KEY], before[storage.LS_KEY], "主键已恢复原文");
        assert.notEqual(wx.store[stuck], undefined, "被注入失败的键确实还在");
        assert.ok(wx.pending.warns.some(function(w){ return w.indexOf(stuck) >= 0; }),
          "删除失败必须 console.warn 留痕（只含键名）");
      });
    } finally { wx.restoreWarn(); }
  });
}

test("CR-009A / D-221：首个附属删除失败即停止并回滚；新确认清空后全部清掉", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);

      const before = structuredClone(wx.store);
      // IF03v2: first reached failure stops deleting; all values roll back.
      const p1 = storage.clearAll();
      await tick();
      await settleRemoves(wx, function(r){
        return r.key === storage.LS_KEY ? "ok"
          : (r.key === storage.PREFS_KEY || r.key === storage.CORRUPTED_KEY || r.key === ai.KEY_STORAGE)
            ? "fail" : "ok";
      });
      const res1 = await p1;
      assert.equal(res1.ok, false);
      assert.equal(res1.mainDeleted, false);
      assert.equal(res1.status,"failed");
      assert.deepEqual(res1.failures,[storage.PREFS_KEY]);
      assert.deepEqual(wx.store,before);

      // New confirmed clear after full rollback; no residual/partial-clear state.
      const p2 = storage.clearAll();
      await tick();
      await settleRemoves(wx, "ok");
      const res2 = await p2;

      assert.equal(res2.ok, true, "重试后必须全部清干净（实得 failures=" + JSON.stringify(res2.failures) + "）");
      assert.equal(res2.mainDeleted, true, "主键已不存在时重试仍视为已清（幂等）");
      assert.deepEqual(res2.failures, []);
      assert.equal(wx.store[storage.LS_KEY], undefined);
      assert.equal(wx.store[storage.PREFS_KEY], undefined);
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined, "残留的损坏副本在重试后必须消失");
      assert.equal(wx.store[ai.KEY_STORAGE], undefined, "残留的识别密钥在重试后必须消失");
      assert.equal(core.getDB().items.length, 0, "重试时内存保持清空态（不会因主键缺失而反复重置）");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-009A：主键删除失败 → failures=[主键]，全部附属键都还在（不得先删附属再删主键）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      const p = storage.clearAll();
      await tick();
      // 只让主键删除失败；若实现先删了附属键，settle 时它们的请求会一起出现并成功 → 断言抓到
      await settleRemoves(wx, function(r){ return r.key === storage.LS_KEY ? "fail" : "ok"; });
      const res = await p;

      assert.equal(res.ok, false);
      assert.equal(res.mainDeleted, false);
      assert.deepEqual(res.failures, [storage.LS_KEY]);
      assert.notEqual(wx.store[storage.PREFS_KEY], undefined, "主键失败时影子键必须还在");
      assert.notEqual(wx.store[storage.CORRUPTED_KEY], undefined, "主键失败时损坏副本必须还在");
      assert.notEqual(wx.store[ai.KEY_STORAGE], undefined, "主键失败时识别密钥必须还在");
      assert.equal(core.getDB().items.length, 1, "主键失败时内存原库保留（CR-001）");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-009A：删除留痕不泄漏密钥内容（warn 只含键名与错误码）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      const p = storage.clearAll();
      await tick();
      await settleRemoves(wx, function(r){ return r.key === ai.KEY_STORAGE ? "fail" : "ok"; });
      await p;
      for (const w of wx.pending.warns){
        assert.ok(w.indexOf("sk-test-fake-key") < 0, "日志不得出现密钥内容，实得：" + w);
      }
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ 场景 B：单独清除识别密钥 */

/** 载入一个页面定义（Page 桩捕获），带最小 setData shim（与探针同型）。 */
function loadPage(name){
  let def;
  global.Page = function(d){ def = d; };
  const path = require.resolve("../pages/" + name + "/index.js");
  delete require.cache[path];
  require(path);
  const page = Object.assign({}, def);
  page.data = JSON.parse(JSON.stringify(def.data || {}));
  page.setData = function(values){
    for (const [k, v] of Object.entries(values)){
      const parts = k.split(".");
      let o = page.data;
      for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
      o[parts[parts.length - 1]] = v;
    }
  };
  return page;
}

test("CR-009B：onClearAiKey 底层删除失败 → 提示「清除失败」且界面仍显示已配置（真实状态）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      assert.equal(ai.hasKey(), true, "前置：已配置密钥");

      // 注入：底层同步删除抛错（探针场景：removeStorageSync 直接 throw）
      const origRemoveSync = wx.removeStorageSync;
      wx.removeStorageSync = function(){ throw new Error("injected sync remove failure"); };

      const page = loadPage("settings");
      page.render(); // real entry renders before user taps; failure preserves existing status/input
      page.onClearAiKey();

      assert.ok(wx.pending.toasts.indexOf("密钥清除失败，请重试") >= 0,
        "失败必须如实提示可重试，实得 toasts=" + JSON.stringify(wx.pending.toasts));
      assert.equal(ai.hasKey(), true, "密钥实际还在");
      assert.equal(wx.store[ai.KEY_STORAGE], "sk-test-fake-key-0001", "磁盘上密钥未被删");
      // render 回读真实状态：仍显示「已配置」（掩码），不得谎报成未配置
      assert.ok(String(page.data.aiKeyStatus).indexOf("sk-") >= 0,
        "界面必须展示真实配置状态（仍为已配置/掩码），实得 " + JSON.stringify(page.data.aiKeyStatus));
      assert.equal(page.data.aiKeyInputValue, "");

      // 重试（不再注入）→ 真正清除成功
      wx.removeStorageSync = origRemoveSync;
      page.onClearAiKey();
      assert.ok(wx.pending.toasts.indexOf("已清除识别密钥") >= 0, "重试成功必须如实提示");
      assert.equal(ai.hasKey(), false);
      assert.equal(wx.store[ai.KEY_STORAGE], undefined);
      assert.ok(String(page.data.aiKeyStatus).indexOf("sk-") < 0, "界面回到未配置状态");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-009B：未配置密钥时点清除 → 提示「还没有配置密钥」（不得谎报已清除）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      delete wx.store[ai.KEY_STORAGE];      // 未配置
      const page = loadPage("settings");
      page.onClearAiKey();
      assert.ok(wx.pending.toasts.indexOf("还没有配置密钥") >= 0);
      assert.equal(wx.pending.toasts.indexOf("已清除识别密钥") < 0, true);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-009B / D-221：onClear 删除失败完整回滚、提示保留、不弹已清空不埋点", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      const tracked = [];
      wx.reportEvent = function(name, payload){ tracked.push([name, payload]); };
      let modalCb = null;
      wx.showModal = function(arg){ modalCb = arg; };   // 捕获确认框，手动放行 confirm

      const page = loadPage("settings");
      page.onClear();
      assert.ok(modalCb, "清空必须先过二次确认");
      modalCb.success({ confirm: true });

      await tick();
      // 主键与影子键删成，损坏副本删除失败（键保留）
      await settleRemoves(wx, function(r){ return r.key === storage.CORRUPTED_KEY ? "fail" : "ok"; });
      await tick();

      assert.ok(wx.pending.toasts.indexOf("原有数据与草稿已保留") >= 0,
        "失败须如实显示原数据保留，实得 " + JSON.stringify(wx.pending.toasts));
      assert.equal(wx.pending.toasts.indexOf("已清空全部数据") < 0, true, "部分失败不得弹「已清空全部数据」");
      assert.deepEqual(tracked, [], "部分失败不得上报 data_clear（那是「全部清除成功」的事件）");
      assert.equal(core.getDB().items.length, 1, "失败后主库保持旧视图");
      assert.equal(JSON.parse(wx.store[storage.LS_KEY]).items.length,1);
      assert.equal(wx.store[storage.CLEAR_UNDO_KEY],undefined);
      assert.notEqual(wx.store[storage.CORRUPTED_KEY], undefined, "损坏副本残留（如实可见）");

      // 重试（不再注入失败）→ 完全成功 → 「已清空全部数据」+ 埋点
      page.onClear();
      modalCb.success({ confirm: true });
      await tick();
      await settleRemoves(wx, "ok");
      await tick();
      assert.ok(wx.pending.toasts.indexOf("已清空全部数据") >= 0, "重试成功后如实提示");
      assert.equal(tracked.length, 1, "完全成功才上报 data_clear");
      assert.equal(tracked[0][0], "data_clear");
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-009B：onClear 主键删除失败 → 「清空失败」提示，原数据完好、不埋点", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      await seedAllKeys(wx);
      const tracked = [];
      wx.reportEvent = function(name, payload){ tracked.push([name, payload]); };
      let modalCb = null;
      wx.showModal = function(arg){ modalCb = arg; };

      const page = loadPage("settings");
      page.onClear();
      modalCb.success({ confirm: true });
      await tick();
      await settleRemoves(wx, function(r){ return r.key === storage.LS_KEY ? "fail" : "ok"; });
      await tick();

      assert.ok(wx.pending.toasts.indexOf("原有数据与草稿已保留") >= 0);
      assert.deepEqual(tracked, [], "主键失败不上报 data_clear");
      assert.equal(core.getDB().items.length, 1, "原库完好");
    });
  } finally { wx.restoreWarn(); }
});
