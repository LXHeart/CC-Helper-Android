/**
 * L1 单测 · 静音物品的普通提醒 + 终局提示的免打扰调度（CR-007 / CR-008）
 * ============================================================================
 * 改写自审查探针 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `MUTED_STILL_TRIGGERS_NEW_ALERT` 与 `FINAL_IGNORES_DND` 两个场景 ——
 * 探针断言的是**旧缺陷行为**（静音物品仍触发新提醒 / 终局提示绕过免打扰且提前归档），
 * 这里改写为断言**期望行为**：
 *
 *   - **CR-007**：已「先别提醒」（`ackAt`）或已终局归档（`handledAt`）的物品
 *     **不再产生普通提醒**（否则「提示说有 1 件新提醒、角标却是 0」自相矛盾），
 *     但档位去重位 `alerted` **照常置位**（「恢复提醒」后不补发静默期间越过的历史档位）；
 *     终局逻辑由 `scanFinals()` 单独处理。
 *   - **CR-008**：终局提示纳入**统一免打扰调度** —— 免打扰期间普通与终局提示均不弹、
 *     静默挂起，且**绝不提前写 `handledAt`**（提前归档 = 丢失唯一一次终局提示机会）；
 *     退出时段后的下一次扫描**补提示恰好一次**再归档。首页与提醒页两条 toast 出口都覆盖。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");

const core = require("../utils/core.js");
const storage = require("../utils/storage.js");
const alerts = require("../utils/alerts.js");
// IF09 v1: preview is not a committed notification; retain original business assertions.
async function settledScan(kind){
  let preview; const done=new Promise(resolve=>{ preview=alerts[kind](resolve); });
  assert.ok(kind==='scanAll'?Array.isArray(preview.alerts):Array.isArray(preview));
  const result=await done; assert.equal(result.ok,true);
  return kind==='scanAll'?result:result[kind==='scanAlerts'?'alerts':'finals'];
}
async function settledRender(page){ page.render(); await new Promise(r=>setTimeout(r,0)); }


/* ---------- wx 桩（隔离模拟）：扫描会调 storage.save(db, true)（quiet 静默写） ---------- */
function makeWx(){
  const store = {};
  const toasts = [];
  return {
    store: store,
    toasts: toasts,
    getStorageSync: function(key){ return store[key] === undefined ? "" : store[key]; },
    setStorageSync: function(key, data){ store[key] = data; },
    setStorage: function(arg){ store[arg.key]=arg.data; if (arg.success) arg.success({}); },
    getStorage: function(arg){ if (Object.hasOwn(store,arg.key)) arg.success({data:store[arg.key]}); else arg.fail({errMsg:"getStorage:fail"}); },
    getStorageInfo: function(arg){ arg.success({keys:Object.keys(store)}); },
    removeStorage: function(arg){ if (arg && arg.success) arg.success({}); },
    showToast: function(t){ toasts.push(t.title); },
    reportEvent: function(){},
    setNavigationBarTitle: function(){}
  };
}

async function loadFixture(wx,db){
  wx.store[storage.LS_KEY]=JSON.stringify(db);
  assert.equal((await storage.load()).writable,true);
}

function withWx(wx, fn){
  const prev = global.wx, prevGetApp = global.getApp;
  global.wx = wx;
  const app={globalData:{loadError:false,ready:Promise.resolve()}};
  global.getApp=()=>app;
  return Promise.resolve().then(fn).then(
    async function(v){ await storage.load(); global.wx = prev; global.getApp=prevGetApp; return v; },
    function(e){ global.wx = prev; global.getApp=prevGetApp; throw e; }
  );
}

/** 免打扰不是真等时钟到 22 点 —— **patch `core.inDND`**（alerts.js 调 `core.inDND()` 属性查找），
 *  用完必须还原。 */
function withDND(v, fn){
  const orig = core.inDND;
  core.inDND = function(){ return v; };
  return Promise.resolve().then(fn).then(
    function(r){ core.inDND = orig; return r; },
    function(e){ core.inDND = orig; throw e; }
  );
}

function baseDB(items, patch){
  return Object.assign({
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true, deviceId: "d-test",
    categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
    lastCategory: null, lastShelfByCat: {}, items: items || []
  }, patch || {});
}

/** 造一件「还剩 days 天到期」的物品（直填到期日形态，字段最少最稳）。 */
function itemInDays(days, extra){
  return Object.assign({
    id: "i1", name: "测试物品", cat: "c_food",
    prod: "", shelfVal: "", shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m",
    directExpiry: core.toISO(core.addDays(core.today(), days)),
    note: "", createdAt: Date.now(), alerted: "", ackAt: null, handledAt: null
  }, extra || {});
}

/** 加载一个页面定义（global.Page 捕获；探针同款方式，require 前清缓存保证可重复加载）。 */
function loadPageDef(rel){
  let def;
  global.Page = function(p){ def = p; };
  const abs = path.join(__dirname, "..", rel);
  delete require.cache[require.resolve(abs)];
  require(abs);
  return def;
}

/** 页面实例壳：data 深拷贝 + 探针同款 setData shim。 */
function pageInstance(def){
  return Object.assign({}, def, {
    data: structuredClone(def.data),
    setData: function(values){
      for (const [k, v] of Object.entries(values)){
        const parts = k.split(".");
        let o = this.data;
        for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
        o[parts[parts.length - 1]] = v;
      }
    }
  });
}

/* ==================================================================== CR-007 */

test("CR-007 · 已「先别提醒」的物品跨入新档位：**不产生普通提醒**，角标与提示一致", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    // 探针场景 MUTED_STILL_TRIGGERS_NEW_ALERT 的期望行为版：
    // 已静音（ackAt）+ T7 档已记录，剩余 1 天 → 新到达 1 / 3 两个档位
    let it = itemInDays(1, { ackAt: Date.now() - 1000, alerted: "T7" });
    await loadFixture(wx,baseDB([it]));
    it=core.getDB().items[0];
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 0,
      "已静音物品不得产生普通提醒（CR-007），实得 " + fresh.length + " 条");
    assert.equal(core.unreadAlerts().length, 0,
      "角标应为 0 —— 提示数与角标必须一致，实得 " + core.unreadAlerts().length);
    await new Promise(function(r){ setTimeout(r, 0); });   // 让 quiet 写盘走完
  });
});

test("CR-007 · 静音物品的新档位**照常置位去重位**（档位到达/去重记录 与 是否发通知分离）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemInDays(1, { ackAt: Date.now() - 1000, alerted: "T7" });
    await loadFixture(wx,baseDB([it]));
    it=core.getDB().items[0];
    (await settledScan("scanAlerts"));
    assert.ok(core.hasBit(it.alerted, "1") && core.hasBit(it.alerted, "3"),
      "静音期间越过的 1 / 3 档必须**照常置位**（否则恢复提醒后会补发历史提醒），实得 alerted=" + it.alerted);
    assert.ok(core.hasBit(it.alerted, "T7"), "既有 T7 档不得丢失，实得 alerted=" + it.alerted);
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

test("CR-007 · 已终局归档（handledAt）的物品同样不产生普通提醒", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemInDays(1, { ackAt: Date.now() - 2000, handledAt: Date.now() - 1000, alerted: "T7" });
    await loadFixture(wx,baseDB([it]));
    it=core.getDB().items[0];
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 0,
      "已归档物品不得产生普通提醒（CR-007），实得 " + fresh.length + " 条");
    assert.ok(core.hasBit(it.alerted, "1"),
      "归档物品的新档位仍照常置位（去重记录连续），实得 alerted=" + it.alerted);
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

test("CR-007 · 静音与正常物品同库：正常物品**仍按档位提醒一次**（不误伤）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    const muted = itemInDays(1, { id: "m1", name: "静音件", ackAt: Date.now() - 1000, alerted: "T7" });
    const normal = itemInDays(1, { id: "n1", name: "正常件" });
    await loadFixture(wx,baseDB([muted, normal]));
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 1,
      "同库的正常物品应照常触发 1 条普通提醒，实得 " + fresh.length + " 条");
    assert.equal(fresh[0].id, "n1", "触发的应是正常物品，实得 " + fresh[0].id);
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

test("CR-007 · 「恢复提醒」后**不补发**静默期间越过的档位，到达新档位才再提醒", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemInDays(1, { ackAt: Date.now() - 1000, alerted: "T7" });
    await loadFixture(wx,baseDB([it]));
    it=core.getDB().items[0];
    (await settledScan("scanAlerts"));                          // 静默期间 1 / 3 档已置位
    it.ackAt = null;                              // 用户点「恢复提醒」
    assert.equal((await settledScan("scanAlerts")).length, 0,
      "恢复提醒后**不得补发**静默期间已越过并置位的 1 / 3 档（与 DoD 13「重开不补发」同语义）");
    it.directExpiry = core.toISO(core.today());   // 走到「今天到期」（0 档 = 新档位）
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 1,
      "恢复提醒后到达**新**档位（0 档）应正常提醒一次，实得 " + fresh.length + " 条");
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

/* ==================================================================== CR-008 */

test("CR-008 · 免打扰期间：终局提示**不弹、不提前归档**，物品保留「已停止提醒」待终局状态", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    // 探针场景 FINAL_IGNORES_DND 的期望行为版：
    // 曾「先别提醒」+ 已过期 + 免打扰生效
    let it = itemInDays(-3, { ackAt: Date.now() - 5000 });
    await loadFixture(wx,baseDB([it], { dnd: true }));
    it=core.getDB().items[0];
    await withDND(true, async function(){
      const scan = (await settledScan("scanAll"));
      assert.equal(scan.finals.length, 0,
        "免打扰期间不得产生终局提示（CR-008），实得 " + scan.finals.length + " 条");
      assert.equal(it.handledAt, null,
        "免打扰期间**绝不提前写 handledAt** —— 提前归档 = 丢失唯一一次终局提示机会，实得 " + it.handledAt);
      assert.equal(core.unreadAlerts().length, 0, "静音物品本就不进角标");
    });
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

test("CR-008 · 退出时段后：下一次扫描**补提示恰好一次**并归档，之后不再重复", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemInDays(-3, { ackAt: Date.now() - 5000 });
    await loadFixture(wx,baseDB([it], { dnd: true }));
    it=core.getDB().items[0];
    await withDND(true, async function(){ (await settledScan("scanAll")); });   // 免打扰期间：挂起
    await withDND(false, async function(){                          // 退出时段（08:00 后）
      const scan = (await settledScan("scanAll"));
      assert.equal(scan.finals.length, 1,
        "退出时段后的下一次扫描应补终局提示恰好 1 次，实得 " + scan.finals.length + " 条");
      assert.ok(it.handledAt, "补提示后必须写 handledAt 归档（DoD 16）");
      assert.equal((await settledScan("scanAll")).finals.length, 0,
        "终局提示只给一次，归档后不得再补（DoD 16）");
    });
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});

test("CR-008 · 首页 `showScanTips`：免打扰期间普通与终局提示均不弹，退出时段后终局补弹", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    const home = loadPageDef("pages/home/index.js");
    const d = core.decorate(itemInDays(-3, { ackAt: Date.now() - 5000 }));
    await loadFixture(wx,baseDB([itemInDays(-3, { ackAt: Date.now() - 5000 })], { dnd: true }));
    await withDND(true, async function(){
      wx.toasts.length = 0;
      home.showScanTips({ finals: [d], alerts: [] });
      assert.equal(wx.toasts.length, 0,
        "免打扰期间终局提示不得弹 toast（CR-008 统一调度），实得 " + JSON.stringify(wx.toasts));
      home.showScanTips({ finals: [], alerts: [core.decorate(itemInDays(1))] });
      assert.equal(wx.toasts.length, 0,
        "免打扰期间普通提醒提示同样不得弹（§5.5 既有口径），实得 " + JSON.stringify(wx.toasts));
    });
    await withDND(false, async function(){
      wx.toasts.length = 0;
      home.showScanTips({ finals: [d], alerts: [] });
      assert.equal(wx.toasts.length, 1,
        "退出时段后终局提示应弹一次，实得 " + JSON.stringify(wx.toasts));
      assert.ok(String(wx.toasts[0]).indexOf(d.name) >= 0,
        "终局提示必须带物品名，实得 " + JSON.stringify(wx.toasts[0]));
    });
  });
});

test("CR-008 · 提醒页 `render`：免打扰期间不弹终局 toast、挂起物品留在「已停止提醒」分区；退出时段后补弹并归档", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    const alertDef = loadPageDef("pages/alert/index.js");
    const page = pageInstance(alertDef);
    let it = itemInDays(-3, { ackAt: Date.now() - 5000 });
    await loadFixture(wx,baseDB([it], { dnd: true }));
    it=core.getDB().items[0];

    await withDND(true, async function(){
      wx.toasts.length = 0;
      await settledRender(page);
      assert.equal(wx.toasts.length, 0,
        "免打扰期间提醒页不得弹终局 toast（CR-008），实得 " + JSON.stringify(wx.toasts));
      assert.equal(page.data.finals.length, 0,
        "免打扰期间提醒页不应展示终局横幅（静默挂起），实得 " + page.data.finals.length);
      assert.equal(it.handledAt, null, "提醒页路径同样不得提前写 handledAt");
      assert.equal(page.data.muted.length, 1,
        "挂起物品应保留在「已停止提醒」分区（ackAt 且未归档），实得 " + page.data.muted.length);
      assert.equal(page.data.muted[0].id, it.id, "挂起物品就是那件静音过期物品");
    });

    await withDND(false, async function(){
      wx.toasts.length = 0;
      await settledRender(page);
      assert.equal(wx.toasts.length, 1,
        "退出时段后提醒页应补终局 toast 一次，实得 " + JSON.stringify(wx.toasts));
      assert.ok(it.handledAt, "补提示后归档（写 handledAt）");
      assert.equal(page.data.finals.length, 1, "退出时段后终局横幅展示本次补提示的物品");
      wx.toasts.length = 0;
      await settledRender(page);
      assert.equal(wx.toasts.length, 0, "归档后不得重复终局提示（DoD 16）");
    });
    await new Promise(function(r){ setTimeout(r, 0); });
  });
});
