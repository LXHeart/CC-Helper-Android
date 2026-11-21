/**
 * L1 单测 · CR-007 / CR-008 补充回归：探针原样链路 + 落盘一致性 + 通知关闭 + 跨日/重复进入
 * ============================================================================
 * 改写自审查探针 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `MUTED_STILL_TRIGGERS_NEW_ALERT`（CR-007）与 `FINAL_IGNORES_DND`（CR-008）——
 * 探针断言**旧缺陷行为**，这里断言**期望行为**。与 `alerts-muted-dnd.test.js` 互补
 * （那里覆盖扫描层返回值与两页 toast 闸门的单点行为），本文件补齐交接文档 §7 批次 4 点名的
 * 「提示、角标和**状态落盘**的一致性」与「通知关闭、跨日、重复进入」：
 *
 *   ① **原探针链迁移**：原 `home.showScanTips(alerts.scanAll())` 按 IF09 改为完成结果再提示，原红保留于 TEST15 qa-data-old-before.log；
 *   ② **落盘一致性**：去重位 `alerted` / 归档 `handledAt` 经 `storage.commitInternal` 队列
 *      出队后，磁盘主键（`LS_KEY`）与内存一致；免打扰挂起期间**磁盘上也绝不出现** handledAt；
 *   ③ **首页 `onShow` 真实路径**：静音物品跨档不进 toast，toast 件数与铃铛角标同口径；
 *   ④ **通知关闭**：终局既不提示也不归档（机会不丢），重开后补提示恰好一次；
 *   ⑤ **跨日 / 重复进入**：静音物品跨 T7→3→1→0→E 全程无普通提醒，到期后终局恰好一次。
 *
 * 免打扰不等真实时钟：patch `core.inDND`（alerts.js 与两页都经 `core.inDND()` 属性查找），
 * `db.dnd` 仍置 true 模拟用户开着开关、只是时段进出。用完必须还原。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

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

const H = require("./_page-helpers.js");

/* ------------------------------------------------------------------ 夹具 */

/** 造一件「还剩 days 天到期」的物品（直填到期日形态；days 为负 = 已过期 |days| 天）。 */
function itemInDays(days, extra){
  return Object.assign({
    id: "i1", name: "测试物品", cat: "c_food",
    prod: "", shelfVal: "", shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m",
    directExpiry: core.toISO(core.addDays(core.today(), days)),
    note: "", createdAt: 1, alerted: "", ackAt: null, handledAt: null
  }, extra || {});
}

/** 种库：内存 DB + 预置磁盘主键（保证「读磁盘」永远有东西可读，不因无写发生而读到 undefined）。 */
async function seed(wx, items, patch){
  const db = H.baseDB(Object.assign({ items: items }, patch || {}));
  H.resetModules(db);
  await H.loadStoredDB(wx,db);
  return core.getDB();
}

/** 读磁盘主键里的某件物品（JSON 串 → 对象）。 */
function diskItem(wx, id){
  const raw = wx.store[storage.LS_KEY];
  assert.ok(raw, "磁盘主键 " + storage.LS_KEY + " 应存在");
  const d = JSON.parse(raw);
  return d.items.filter(function(x){ return x.id === id; })[0];
}

/** 在隔离 wx + 可控免打扰下跑一段；结束一律还原 global.wx / core.inDND。 */
async function withEnv(wx, fn){
  const prevWx = global.wx, prevDND = core.inDND;
  global.wx = wx;
  H.stubGetApp();
  const dnd = { on: false };
  core.inDND = function(){ return dnd.on; };
  try { await fn(dnd); }
  finally { await storage.load(); global.wx = prevWx; core.inDND = prevDND; }
}

/* ============================================================ CR-007 */

test("CR-007 · 探针 MUTED_STILL_TRIGGERS_NEW_ALERT 期望行为：静音跨档 → 0 条普通提醒、角标 0，且去重位**落盘**", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(){
    // 探针原样数据：ackAt=1、alerted='T7'、明天到期（剩 1 天 → 新到达 3 / 1 两档）
    let it = itemInDays(1, { ackAt: 1, alerted: "T7" });
    await seed(wx, [it]);
    it=core.getDB().items[0];

    const fresh = (await settledScan("scanAlerts"));
    assert.equal(fresh.length, 0, "静音物品不得产生普通提醒，实得 " + fresh.length);
    assert.equal(core.unreadAlerts().length, 0, "角标应为 0（提示数与角标同口径）");

    await H.tick(3);                                        // 排空 commitInternal 队列
    const onDisk = diskItem(wx, "i1");
    assert.ok(core.hasBit(onDisk.alerted, "T7") && core.hasBit(onDisk.alerted, "3") && core.hasBit(onDisk.alerted, "1"),
      "去重位必须到达磁盘（否则冷启动后同档位再提醒一次），磁盘 alerted=" + onDisk.alerted);
    assert.equal(onDisk.alerted, it.alerted, "磁盘与内存的 alerted 必须一致");
    assert.equal(onDisk.ackAt, 1, "扫描不得改动 ackAt");
    assert.equal(onDisk.handledAt, null, "普通扫描不得写 handledAt（终局另走 scanFinals）");
    assert.equal(wx.pending.toasts.length, 0, "内部静默写不得弹任何 toast");
  });
});

test("CR-007 · 首页 onShow 真实路径：静音物品跨档不进 toast，toast 件数 = 铃铛角标 = 仅正常物品", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(){
    const muted = itemInDays(1, { id: "m1", name: "静音牛奶", ackAt: 1, alerted: "T7" });
    const normal = itemInDays(1, { id: "n1", name: "正常酸奶" });
    await seed(wx, [muted, normal]);

    const home = H.loadPage("pages/home/index.js");
    home.onLoad();
    home.onShow(); await H.tick(3);                                          // scanAll → render → showScanTips

    assert.equal(wx.pending.toasts.length, 1, "应恰好弹 1 条聚合提示，实得 " + JSON.stringify(wx.pending.toasts));
    const msg = String(wx.pending.toasts[0]);
    assert.ok(msg.indexOf("1 件") === 0, "聚合提示件数应为 1（只数正常物品），实得 " + msg);
    assert.ok(msg.indexOf("静音牛奶") < 0, "提示不得提到静音物品");
    assert.equal(home.data.badge, 1, "铃铛角标应为 1（与 toast 件数同口径），实得 " + home.data.badge);

    await H.tick(3);
    assert.ok(core.hasBit(diskItem(wx, "m1").alerted, "1"), "静音物品的新档位照常置位并落盘");
    assert.ok(core.hasBit(diskItem(wx, "n1").alerted, "1"), "正常物品的新档位置位并落盘");
  });
});

/* ============================================================ CR-008 */

test("CR-008 · 探针 FINAL_IGNORES_DND 期望行为：免打扰期间 `home.showScanTips(alerts.scanAll())` 不弹、内存与磁盘均无 handledAt；退出后补提示恰好一次并落盘", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(dnd){
    let it = itemInDays(-3, { ackAt: 1 });                // 曾「先别提醒」且已过期 3 天
    await seed(wx, [it], { dnd: true });
    it=core.getDB().items[0];
    const home = H.loadPage("pages/home/index.js");
    home.onLoad();

    // —— 免打扰生效（探针原样调用链）——
    dnd.on = true;
    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 0, "免打扰期间终局提示不得弹，实得 " + JSON.stringify(wx.pending.toasts));
    assert.equal(it.handledAt, null, "免打扰期间内存不得写 handledAt");
    await H.tick(3);
    assert.equal(diskItem(wx, "i1").handledAt, null, "免打扰期间**磁盘**也不得出现 handledAt（提前归档 = 丢失唯一一次终局提示）");
    assert.equal(diskItem(wx, "i1").ackAt, 1, "挂起期间 ackAt 保持（物品留在「已停止提醒」分区）");

    // —— 退出时段（用户开关仍开，只是过了 08:00）——
    dnd.on = false;
    wx.pending.toasts.length = 0;
    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 1, "退出时段后应补终局提示恰好 1 次，实得 " + JSON.stringify(wx.pending.toasts));
    assert.ok(String(wx.pending.toasts[0]).indexOf("测试物品") >= 0, "终局提示必须带物品名");
    assert.ok(it.handledAt, "补提示后内存写 handledAt 归档");
    await H.tick(3);
    assert.equal(diskItem(wx, "i1").handledAt, it.handledAt, "归档时间戳必须落盘且与内存一致");

    // —— 再进一次：不重复 ——
    wx.pending.toasts.length = 0;
    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 0, "归档后不得重复终局提示");
  });
});

test("CR-008 · 提醒页重复进入：免打扰期间多次 render 始终挂起（无 toast、无横幅、留在 muted、磁盘无 handledAt）；退出后恰好一次", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(dnd){
    let it = itemInDays(-2, { ackAt: 1 });
    await seed(wx, [it], { dnd: true });
    it=core.getDB().items[0];
    const page = H.loadPage("pages/alert/index.js");

    dnd.on = true;
    for (let i = 1; i <= 3; i++){                            // 模拟免打扰窗口内反复进出提醒中心
      await settledRender(page);
      await H.tick(3);
      assert.equal(wx.pending.toasts.length, 0, "第 " + i + " 次进入：免打扰期间不得弹 toast");
      assert.equal(page.data.finals.length, 0, "第 " + i + " 次进入：不展示终局横幅");
      assert.equal(page.data.muted.length, 1, "第 " + i + " 次进入：挂起物品留在「已停止提醒」分区");
      assert.equal(it.handledAt, null, "第 " + i + " 次进入：内存无 handledAt");
      assert.equal(diskItem(wx, "i1").handledAt, null, "第 " + i + " 次进入：磁盘无 handledAt");
    }

    dnd.on = false;
    await settledRender(page);
    assert.equal(wx.pending.toasts.length, 1, "退出时段后补终局 toast 恰好 1 次，实得 " + JSON.stringify(wx.pending.toasts));
    assert.equal(page.data.finals.length, 1, "退出时段后终局横幅展示本次补提示的物品");
    assert.equal(page.data.muted.length, 0, "归档后离开「已停止提醒」分区");
    await H.tick(3);
    assert.equal(diskItem(wx, "i1").handledAt, it.handledAt, "归档落盘与内存一致");

    wx.pending.toasts.length = 0;
    await settledRender(page);
    assert.equal(wx.pending.toasts.length, 0, "再进入不重复终局提示");
    assert.equal(page.data.finals.length, 0, "再进入无终局横幅");
  });
});

test("CR-008 · 通知关闭：终局既不提示也不归档（机会不丢）；重开提醒后补提示恰好一次", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(){
    let it = itemInDays(-1, { ackAt: 1 });
    const db = await seed(wx, [it], { notify: false });
    it=core.getDB().items[0];
    const home = H.loadPage("pages/home/index.js");
    home.onLoad();

    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 0, "提醒关闭时不得弹终局提示");
    assert.equal(it.handledAt, null, "提醒关闭时不得归档（否则重开后终局提示永远不来）");
    await H.tick(3);
    assert.equal(diskItem(wx, "i1").handledAt, null, "磁盘同样无 handledAt");

    db.notify = true;                                       // 用户重开提醒总开关
    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 1, "重开后补终局提示恰好 1 次，实得 " + JSON.stringify(wx.pending.toasts));
    assert.ok(it.handledAt, "补提示后归档");
    wx.pending.toasts.length = 0;
    home.showScanTips((await settledScan("scanAll")));
    assert.equal(wx.pending.toasts.length, 0, "不重复");
  });
});

/* ============================================================ 跨日：CR-007 与终局分离 */

test("CR-007/008 · 跨日推进：静音物品 T7→3→1→0→E 全程 0 条普通提醒、角标 0，到期当天终局恰好一次，去重位连续落盘", async () => {
  const wx = H.makeWxStub();
  await withEnv(wx, async function(){
    let it = itemInDays(5, { ackAt: 1 });                  // 剩 5 天：先进 T7 档
    await seed(wx, [it]);
    it=core.getDB().items[0];

    // 用「改到期日」模拟日历推进（不改系统时钟）
    const steps = [5, 3, 1, 0];
    for (const d of steps){
      it.directExpiry = core.toISO(core.addDays(core.today(), d));
      const scan = (await settledScan("scanAll"));
      assert.equal(scan.alerts.length, 0, "剩 " + d + " 天：静音物品不得产生普通提醒");
      assert.equal(scan.finals.length, 0, "剩 " + d + " 天：未到期不得终局");
      assert.equal(core.unreadAlerts().length, 0, "剩 " + d + " 天：角标 0");
      assert.equal(it.handledAt, null, "剩 " + d + " 天：未归档");
    }
    await H.tick(3);
    const bits = diskItem(wx, "i1").alerted;
    ["T7", "3", "1", "0"].forEach(function(ch){
      assert.ok(core.hasBit(bits, ch), "跨日越过的 " + ch + " 档必须已置位并落盘，磁盘 alerted=" + bits);
    });

    // 过期第 1 天：终局恰好一次
    it.directExpiry = core.toISO(core.addDays(core.today(), -1));
    const scan = (await settledScan("scanAll"));
    assert.equal(scan.alerts.length, 0, "过期后静音物品仍不产生普通提醒（终局另走）");
    assert.equal(scan.finals.length, 1, "到期后终局提示恰好 1 次，实得 " + scan.finals.length);
    assert.equal(scan.finals[0].id, "i1");
    assert.ok(it.handledAt, "终局后归档");
    await H.tick(3);
    const onDisk = diskItem(wx, "i1");
    assert.equal(onDisk.handledAt, it.handledAt, "归档落盘");
    assert.ok(core.hasBit(onDisk.alerted, "E"), "过期档 E 也照常置位落盘，磁盘 alerted=" + onDisk.alerted);

    // 再推进一天：一切静默
    it.directExpiry = core.toISO(core.addDays(core.today(), -2));
    const again = (await settledScan("scanAll"));
    assert.equal(again.alerts.length + again.finals.length, 0, "归档后再无任何提示");
  });
});
