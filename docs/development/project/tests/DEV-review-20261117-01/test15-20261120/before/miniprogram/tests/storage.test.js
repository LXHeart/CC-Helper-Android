/**
 * L1 单测 · 异步存储层（PRD §14.4 ①③④⑤ —— 最易错的一节）
 * ============================================================================
 * 用一个 `wx` 桩把小程序存储 API **打桩**，在 Node 里直接跑存储层。
 * 覆盖 A3 的每一条：
 * - 主键走 **异步** `wx.setStorage`；影子键走 **同步** `wx.setStorageSync`（顺序可保证）；
 * - 写盘失败 → 弹「保存失败，请重试」（`icon:'none'`），**不**弹成功提示；
 * - `quiet` 写 → 失败**不弹 toast**，但**必须 console.warn**；
 * - `commit()` → Promise 化；`okMsg` **只在 success 分支**弹；
 * - 回滚是**快照式**（取操作前的值，**不是自减**）；模块级 `EVER_ADDED` 一并回滚；
 * - 「清空全部数据」**同时删掉 `_corrupted` 副本**。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

/* ---------- wx 桩 ---------- */
function makeWx(opts){
  const o = opts || {};
  const store = {};
  const calls = { toasts: [], asyncWrites: [], syncWrites: [], removes: [], warns: [] };
  return {
    store: store,
    calls: calls,
    getStorage(arg){
      if (store[arg.key] === undefined){ if (arg.fail) arg.fail({ errMsg: "getStorage:fail" }); return; }
      if (arg.success) arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){ arg.success({ keys: Object.keys(store) }); },
    setStorage(arg){
      calls.asyncWrites.push(arg.key);
      if (o.failKey && o.failKey === arg.key){ if (arg.fail) arg.fail({ errMsg: "setStorage:fail" }); return; }
      store[arg.key] = arg.data;
      if (arg.success) arg.success({});
    },
    setStorageSync(key, data){
      calls.syncWrites.push(key);
      if (o.failKeySync && o.failKeySync === key) throw new Error("sync quota exceeded");
      store[key] = data;
    },
    removeStorage(arg){
      calls.removes.push(arg.key);
      delete store[arg.key];
      if (arg.success) arg.success({});
    },
    showToast(arg){ calls.toasts.push({ title: arg.title, icon: arg.icon }); }
  };
}

function withWx(wx, fn){
  const prev = global.wx;
  global.wx = wx;
  // ⚠️ storage.js 在 require 时就会拿住 `wx` 引用吗？不会 —— 它在**调用时**才用全局 `wx`
  return Promise.resolve()
    .then(fn)
    .then(function(v){ global.wx = prev; return v; },
          function(e){ global.wx = prev; throw e; });
}

/* ---------- 重新载入模块（桩必须在 require 之前就位？—— 不必，storage 只在调用时取 wx） ---------- */
const storage = require("../utils/storage.js");
const core = require("../utils/core.js");

function baseDB(items){
  return {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true,
    categories: [{ id: "c_cos", name: "化妆品", def: true, order: 1 }],
    lastCategory: null, lastShelfByCat: {}, deviceId: "d-test",
    items: items || []
  };
}

async function loadFixture(wx, db){
  wx.store[storage.LS_KEY] = JSON.stringify(db || baseDB());
  const state = await storage.load();
  assert.equal(state.writable, true, "write fixtures must pass production load");
}

test("save：主键走**异步** wx.setStorage，影子键走**同步** wx.setStorageSync", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    await loadFixture(wx);
    const ok = await storage.save(core.getDB());
    assert.equal(ok, true);
    assert.ok(wx.calls.asyncWrites.includes(storage.LS_KEY), "主键必须用 wx.setStorage（异步）");
    assert.ok(wx.calls.syncWrites.includes(storage.PREFS_KEY), "影子键必须用 wx.setStorageSync（同步）");
  });
});

test("save：**影子键写入在主键成功之后**（顺序是可保证的事实）", async () => {
  const wx = makeWx();
  const order = [];
  const origSet = wx.setStorage.bind(wx);
  const origSync = wx.setStorageSync.bind(wx);
  wx.setStorage = function(arg){ order.push("async:" + arg.key); return origSet(arg); };
  wx.setStorageSync = function(k, d){ order.push("sync:" + k); return origSync(k, d); };
  await withWx(wx, async function(){
    await loadFixture(wx);
    await storage.save(core.getDB());
    assert.ok(order.indexOf("async:" + storage.LS_KEY) < order.indexOf("sync:" + storage.PREFS_KEY),
              "影子键必须**后**写：" + order.join(" → "));
  });
});

test("save：主键失败 → 返回 false + 弹「保存失败，请重试」（icon:'none'），且**不弹成功提示**", async () => {
  const wx = makeWx({ failKey: storage.LS_KEY });
  await withWx(wx, async function(){
    await loadFixture(wx);
    const ok = await storage.save(core.getDB());
    assert.equal(ok, false);
    assert.equal(wx.calls.toasts.length, 1);
    assert.equal(wx.calls.toasts[0].title, "保存失败，请重试");
    assert.equal(wx.calls.toasts[0].icon, "none", "8 字提示必须走 icon:'none'");
    assert.ok(!wx.calls.toasts.some(function(t){ return t.title.indexOf("已保存") >= 0; }),
              "失败时不得出现「已保存」");
  });
});

test("save(quiet)：失败**不弹 toast**，但**必须 console.warn**", async () => {
  const wx = makeWx({ failKey: storage.LS_KEY });
  const warns = [];
  const prevWarn = console.warn;
  console.warn = function(){ warns.push(Array.prototype.slice.call(arguments).join(" ")); };
  try {
    await withWx(wx, async function(){
      await loadFixture(wx);
      const ok = await storage.save(core.getDB(), true);
      assert.equal(ok, false);
    });
  } finally { console.warn = prevWarn; }
  assert.equal(wx.calls.toasts.length, 0, "quiet 写失败不得弹 toast");
  assert.ok(warns.length > 0, "quiet 写失败必须 console.warn 留痕");
});

test("commit：成功 → 只在 success 分支弹 okMsg", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    await loadFixture(wx);
    const ok = await storage.commit(function(){
      const db = core.getDB();
      db.threshold = 30;
      return storage.save(db);
    }, function(){ return "已改成 30 天"; });
    assert.equal(ok, true);
    assert.equal(wx.calls.toasts.length, 1);
    assert.equal(wx.calls.toasts[0].title, "已改成 30 天");
    assert.equal(core.getDB().threshold, 30);
  });
});

test("commit：失败 → 回滚（**快照式**）+ 不弹 okMsg + 弹失败提示", async () => {
  const wx = makeWx({ failKey: storage.LS_KEY });
  await withWx(wx, async function(){
    await loadFixture(wx);
    const before = core.getDB().threshold;
    const ok = await storage.commit(function(){
      const db = core.getDB();
      db.threshold = 30;
      return storage.save(db);
    }, function(){ return "已改成 30 天"; });
    assert.equal(ok, false);
    assert.equal(core.getDB().threshold, before, "写盘失败必须回滚到操作前的值");
    assert.ok(!wx.calls.toasts.some(function(t){ return t.title === "已改成 30 天"; }),
              "失败时不得弹成功提示");
    assert.ok(wx.calls.toasts.some(function(t){ return t.title === "保存失败，请重试"; }),
              "失败时必须弹失败提示");
  });
});

test("commit：回滚是**快照式**，不是自减（EVER_ADDED 从 7 被改成 100 → 回滚后仍是 7）", async () => {
  const wx = makeWx({ failKey: storage.LS_KEY });
  await withWx(wx, async function(){
    await loadFixture(wx);
    storage.setEverAdded(7);
    const ok = await storage.commit(function(){
      storage.setEverAdded(100);            // ⚠️ **不是** 7 + 1
      return storage.save(core.getDB());
    }, null);
    assert.equal(ok, false);
    assert.equal(storage.getEverAdded(), 7, "模块级 EVER_ADDED 必须一并回滚到操作前的值");
  });
});

test("commit：apply 抛异常 → 同样回滚 + 弹失败提示（不吞异常、不崩页面）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    await loadFixture(wx);
    const before = core.getDB().threshold;
    const ok = await storage.commit(function(){
      const db = core.getDB();
      db.threshold = 15;
      throw new Error("boom");
    }, null);
    assert.equal(ok, false);
    assert.equal(core.getDB().threshold, before);
    assert.ok(wx.calls.toasts.some(function(t){ return t.title === "保存失败，请重试"; }));
  });
});

test("clearAll：**同时删掉 `_corrupted` 副本**（DoD 63 / §14.4 ④；CR-009：返回结构化结果）", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = "{}";
  wx.store[storage.PREFS_KEY] = "{}";
  wx.store[storage.CORRUPTED_KEY] = '{"items":[...]}';
  await withWx(wx, async function(){
    core.setDB(baseDB());
    const res = await storage.clearAll();
    // ⚠️ r38（CR-009）契约：返回 { ok, mainDeleted, failures }，不再是一枚布尔
    assert.equal(res.ok, true);
    assert.equal(res.mainDeleted, true);
    assert.deepEqual(res.failures, []);
    assert.ok(wx.calls.removes.includes(storage.LS_KEY));
    assert.ok(wx.calls.removes.includes(storage.PREFS_KEY));
    assert.ok(wx.calls.removes.includes(storage.CORRUPTED_KEY), "损坏副本必须一起删");
    assert.equal(wx.store[storage.CORRUPTED_KEY], undefined);
  });
});

test("clearAll：items **归零**，但**默认分类保留**（DoD 23）——清空后应用仍可用", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    core.setDB(baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]));
    const res = await storage.clearAll();
    assert.equal(res.ok, true);
    const db = core.getDB();
    assert.equal(db.items.length, 0, "清空后物品必须归零");
    assert.ok(db.categories.length > 0,
      "清空后**默认分类必须保留**（DoD 23）—— 否则用户清个数据就得把分类重建一遍");
    assert.ok(db.categories.some(function(c){ return c.def === true; }),
      "清空后必须仍有**默认分类**（DoD 23）");
    // ⚠️ **D-187**：默认工具那个字段已随功能整体删除 → 清空后根对象**恒为 14 键**（§7.5）
    assert.equal(Object.keys(db).length, 14, "清空后根对象必须恒为 14 键（§7.5），实得 " + Object.keys(db).length + " 键");
    assert.ok(db.deviceId, "清空后 device_id 必须保留（否则同一台设备被当成新设备）");
  });
});

test("load：主键有效 → 恢复物品与设置；`everAdded` 从影子键恢复", async () => {
  const wx = makeWx();
  const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
  db.threshold = 15;
  wx.store[storage.LS_KEY] = JSON.stringify(db);
  wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 5, favHintOff: true, deviceId: "d-test" });
  await withWx(wx, async function(){
    const res = await storage.load();
    assert.equal(res.corrupted, false);
    assert.equal(res.db.items.length, 1);
    assert.equal(res.db.threshold, 15);
    assert.equal(storage.getEverAdded(), 5, "曾录入件数从影子键恢复");
    assert.equal(storage.getFavHintOff(), true);
  });
});

test("load：损坏只读不可写；受保护恢复成功才重置并沿用 deviceId（IF-project-05 / DoD 64）", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = "{ 不是 JSON";
  wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 0, deviceId: "d-old" });
  await withWx(wx, async function(){
    const res = await storage.load();
    assert.equal(res.corrupted, true);
    assert.equal(res.writable, false);
    assert.equal(wx.store[storage.LS_KEY], "{ 不是 JSON", "只读load不能覆盖坏原文");
    assert.equal(wx.calls.asyncWrites.length, 0);
    const recovered = await storage.load({ recoverCorrupted: true });
    assert.equal(recovered.recovered, true);
    assert.equal(recovered.writable, true);
    assert.equal(recovered.db.items.length, 0);
    assert.equal(recovered.db.deviceId, "d-old", "恢复成功时不得重新生成deviceId");
    assert.equal(wx.store[storage.CORRUPTED_KEY], "{ 不是 JSON");
    assert.equal(storage.getEverAdded(), 0, "已确认恢复重置才归零");
  });
});

test("load：JSON 合法但**结构错**（items 不是数组）→ 同样判损坏", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify({ schemaVersion: 2, items: "不是数组" });
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  await withWx(wx, async function(){
    const res = await storage.load();
    assert.equal(res.corrupted, true);
  });
});

/* ⚠️ **D-187**：原「主键缺 / 脏值 → 按未设默认处理」那两条用例**随功能整体退役**
 *   （被测字段已不存在）。
 *   → 迁移后的等价口径（v4 库读入后键集合恒为 14 键 / 残留键被白名单丢弃 /
 *     旧库长链升到 v5）由 `schema-v5-migration.test.js` 的 M1 / M3 / M6 / M8 守住。 */
