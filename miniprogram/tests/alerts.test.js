/**
 * L1 单测 · 提醒扫描层（`utils/alerts.js` —— **小程序端自己重写的模块**）
 * ============================================================================
 * ⚠️ **为什么这组单测必须存在**：
 *   `alerts.js` 是小程序端**自己重写**的扫描逻辑（原型那边是 inline 在 `index.html` 里的），
 *   → **原型侧的 selfcheck 结构上覆盖不到它**（跑的是另一套代码、另一套渲染栈）。
 *   → 它守着的三条规格在小程序端一度**一条守卫都没有**：
 *   - **DoD 16**：到期终局提示**恰好一次** + 归档（`handledAt`）后不再出现在提醒中心、不计入任何统计卡
 *   - **DoD 13**：提醒总开关关闭 → **不弹提示**，但 `alerted` **照常记录**（重开**不补发**）
 *   - **§5.6**：一次扫描**只发一条**提醒（取最紧迫档位），越过的档位**一并置位、不补发**
 *
 * 判定部分在 L1（`reachedBuckets` / `hasBit` / `addBit`）→
 * 这里守的是**扫描 + 置位 + 落盘**这一层（`alerts.js` 自己）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const alerts = require("../utils/alerts.js");
const storage = require("../utils/storage.js");
// IF09 v1: preserve synchronous preview shape; assert business effects only after commit.
async function settledScan(kind){
  let preview; const done=new Promise(resolve=>{ preview=alerts[kind](resolve); });
  assert.ok(kind==='scanAll'?Array.isArray(preview.alerts):Array.isArray(preview));
  const result=await done; assert.equal(result.ok,true);
  return kind==='scanAll'?result:result[kind==='scanAlerts'?'alerts':'finals'];
}

/* ---------- wx 桩：扫描会调 `storage.save(db, true)`（quiet 写）→ 必须有 setStorage / setStorageSync ---------- */
function makeWx(){
  const store = {};
  return {
    store: store,
    getStorageSync: function(key){ return store[key] === undefined ? "" : store[key]; },
    setStorageSync: function(key, data){ store[key] = data; },
    setStorage: function(arg){ store[arg.key]=arg.data; if (arg && arg.success) arg.success({}); },
    getStorage: function(arg){ if (Object.hasOwn(store,arg.key)) arg.success({data:store[arg.key]}); else arg.fail({ errMsg: "getStorage:fail" }); },
    getStorageInfo: function(arg){ arg.success({keys:Object.keys(store)}); },
    removeStorage: function(arg){ if (arg && arg.success) arg.success({}); },
    showToast: function(){}
  };
}

function withWx(wx, fn){
  const prev = global.wx;
  global.wx = wx;
  return Promise.resolve().then(fn).then(
    async function(v){ await storage.load(); global.wx = prev; return v; },
    function(e){ global.wx = prev; throw e; }
  );
}

async function loadFixture(wx, db){
  wx.store[storage.LS_KEY]=JSON.stringify(db);
  const r=await storage.load();
  assert.equal(r.writable,true);
  return r.db.items[0];
}

function baseDB(items, patch){
  return Object.assign({
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true, deviceId: "d-test",
    categories: [{ id: "c_med", name: "药品", def: true, order: 1 }],
    lastCategory: null, lastShelfByCat: {}, items: items || []
  }, patch || {});
}

/** 造一件「还剩 days 天到期」的物品（保质期 1 天，生产日期往回推 days-1 天）。
 *  ⚠️ **用 `core.addDays`（本地日历日）而不是「毫秒加减」** —— 后者跨夏令时会让日期偏一天
 *    → 造出来的物品会莫名其妙变成「已过期」（实测踩过）。 */
function itemExpiringIn(days, extra){
  const prod = core.addDays(core.today(), days - 1);
  return Object.assign({
    id: "i1", name: "牛奶", cat: "c_med", prod: core.toISO(prod),
    shelfVal: 1, shelfUnit: "d",
    openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
    createdAt: Date.now(), alerted: ""
  }, extra || {});
}

/** 把某件物品的到期日改到「还剩 days 天」（模拟日子一天天过去）。 */
function setDays(it, days){
  it.prod = core.toISO(core.addDays(core.today(), days - 1));
  it.shelfVal = 1;
  it.shelfUnit = "d";
  return it;
}

test("扫描：一次**只发一条**提醒（取最紧迫档位），越过的档位**一并置位、不补发**（§5.6）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    // 还剩 1 天 → 区间口径下到达 `1` / `3` / `T7` **三个**档位
    let it = itemExpiringIn(1);
    it = await loadFixture(wx, baseDB([it]));
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 1,
      "一次扫描只应发一条提醒（取最紧迫档位），实得 " + fresh.length + " 条（§5.6）");
    assert.ok(core.hasBit(it.alerted, "T7"), "越过的 T7 档位必须**一并置位**（§5.6），实得 alerted=" + it.alerted);
    assert.ok(core.hasBit(it.alerted, "3"), "越过的 3 档位必须**一并置位**（§5.6），实得 alerted=" + it.alerted);
    assert.ok(core.hasBit(it.alerted, "1"), "1 档位必须置位（§5.6），实得 alerted=" + it.alerted);
    // 第二次扫描 → 一条都不再发（去重位已落在 item.alerted 上）
    const again = (await settledScan("scanAlerts"));
    assert.equal(again.length, 0,
      "同一物品同一档位只提醒一次（去重位持久化在 item.alerted），实得 " + again.length + " 条");
  });
});

test("跨档打开（5 天 → 3 天 → 1 天）**不漏档、也不重复**（§5.6 / §7.4）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(5);
    it = await loadFixture(wx, baseDB([it]));
    assert.equal((await settledScan("scanAlerts")).length, 1, "剩 5 天应触发 T7 一条");
    setDays(it, 3);
    assert.equal((await settledScan("scanAlerts")).length, 1, "剩 3 天应触发 3 档一条（T7 不再重复）");
    setDays(it, 1);
    assert.equal((await settledScan("scanAlerts")).length, 1, "剩 1 天应触发 1 档一条（3 / T7 不再重复）");
    assert.ok(core.hasBit(it.alerted, "T7") && core.hasBit(it.alerted, "3") && core.hasBit(it.alerted, "1"),
      "三个档位都应置位，实得 alerted=" + it.alerted);
    assert.equal((await settledScan("scanAlerts")).length, 0, "档位全用过之后不应再发");
  });
});

test("提醒总开关关闭 → **不弹提示**，但 `alerted` **照常记录**，重开**不补发**（DoD 13）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(1);
    it = await loadFixture(wx, baseDB([it], { notify: false }));
    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 0,
      "提醒总开关关闭时不得产生任何提醒，实得 " + fresh.length + " 条（DoD 13）");
    assert.ok(core.hasBit(it.alerted, "T7"),
      "关闭状态下 `alerted` 仍要**照常记录**（否则重开会补发历史提醒，DoD 13），实得 alerted=" + it.alerted);
    // 重新开启 → **不补发**
    it = await loadFixture(wx, baseDB([it], { notify: true }));
    const after = (await settledScan("scanAlerts"));
    assert.equal(after.length, 0,
      "重新开启提醒后**不补发**历史提醒（DoD 13），实得 " + after.length + " 条");
  });
});

test("终局提示**恰好一次**：先别提醒过 + 已过期 → 提示一次并归档（DoD 16）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(-1, { ackAt: Date.now() - 1000 });   // 已过期 + 曾「先别提醒」
    it = await loadFixture(wx, baseDB([it]));
    const scan = (await settledScan("scanAll"));
    assert.equal(scan.finals.length, 1,
      "到期终局提示应出现**恰好 1 次**，实得 " + scan.finals.length + " 次（DoD 16）");
    assert.ok(it.handledAt, "提示后该物品必须写入 `handledAt`（归档，DoD 16）");
    // 第二次扫描 → 不再提示
    const again = (await settledScan("scanAll"));
    assert.equal(again.finals.length, 0,
      "终局提示只能出现**恰好一次**，第二次又出现了 " + again.finals.length + " 次（DoD 16）");
  });
});

test("归档后（`handledAt`）：不再出现在提醒中心、**不计入任何统计卡**（DoD 16）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(-1, { ackAt: Date.now() - 1000 });
    it = await loadFixture(wx, baseDB([it]));
    (await settledScan("scanAll"));                                   // 触发归档
    assert.equal(core.unreadAlerts().length, 0,
      "归档后不应再出现在提醒中心（DoD 16），实得 " + core.unreadAlerts().length + " 条");
    assert.equal(core.statCount("all", "expired", true), 0,
      "归档后**不计入**「已到期」统计卡（DoD 16），实得 " + core.statCount("all", "expired", true));
    assert.equal(core.statCount("all", "expiring", true), 0,
      "归档后不计入「即将到期」统计卡（DoD 16）");
  });
});

test("终局提示**只对「先别提醒过」的物品**；没先别提醒过的过期物品不产生终局提示（DoD 16）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(-1);                       // 过期，但**没有** ackAt
    it = await loadFixture(wx, baseDB([it]));
    const scan = (await settledScan("scanAll"));
    assert.equal(scan.finals.length, 0,
      "没「先别提醒」过的物品不应产生终局提示（DoD 16），实得 " + scan.finals.length + " 条");
    assert.ok(!it.handledAt, "没有终局提示就不该写 `handledAt`（否则物品凭空被归档）");
  });
});

test("提醒总开关关闭 → **不产生终局提示**（DoD 13 / DoD 16）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let it = itemExpiringIn(-1, { ackAt: Date.now() - 1000 });
    it = await loadFixture(wx, baseDB([it], { notify: false }));
    const scan = (await settledScan("scanAll"));
    assert.equal(scan.finals.length, 0,
      "提醒总开关关闭时不得产生终局提示，实得 " + scan.finals.length + " 条（DoD 13）");
  });
});

test("扫描会**静默落盘**（quiet 写）：不弹任何 toast（用户没做任何操作，不该看到保存失败）", async () => {
  const wx = makeWx();
  const toasts = [];
  wx.showToast = function(t){ toasts.push(t); };
  await withWx(wx, async function(){
    let it = itemExpiringIn(1);
    it = await loadFixture(wx, baseDB([it]));
    (await settledScan("scanAll"));
    await new Promise(function(r){ setTimeout(r, 0); });      // 让 quiet 写盘走完
    assert.equal(toasts.length, 0,
      "扫描的内部写盘是 quiet 的，不该弹任何 toast，实得 " + toasts.length + " 条");
  });
});
