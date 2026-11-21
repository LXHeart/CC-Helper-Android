/**
 * L1 单测 · 统一写队列与清空/清理语义（2026-10-25 审查批次 1 回归）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/` 的缺陷探针场景
 * （defect-probes.cjs 的 CLEAR_FAILURE_LOSES_DATA_ON_NEXT_SAVE / OVERLAPPING_COMMITS_DIVERGE，
 *  additional-probes.cjs 的 BACKUP_RETAINED_AFTER_SUCCESSFUL_WRITE）——
 * 探针断言的是**旧缺陷行为**；这里断言的是**期望行为**（CR-001 / CR-002 / CR-015）：
 *
 * - **CR-001**：清空的主键删除失败 → 内存 / 磁盘 / 累计添加数 / 提示状态全部保持原状；
 *   紧接着的保存不丢物品；与待处理保存交错时不把已清空数据写回。
 * - **CR-002**：所有写入排进串行队列；每个操作基于出队时的确定快照计算下一状态；
 *   失败只回滚自己的改动。覆盖 成功/成功、失败/成功、成功/失败、失败/失败 四种交错，
 *   核对主键、影子键、内存与模块级计数；后台扫描静默保存与用户提交交错不互相覆盖。
 * - **CR-002（r1 复审 · 反向交错）**：用户任务的写在飞窗口内发生后台扫描 ——
 *   扫描的乐观置位会被失败回滚连带抹掉，**排队复核任务必须基于出队时的确定状态补回
 *   并落盘**（去重位 / handledAt 丢失 = 同档位重复提醒、终局重复提示）；
 *   仅扫描发生（无其他写者）时去重事实也必须到达磁盘。
 * - **CR-015**：主键成功写入后按约定清理 `_corrupted` 副本；主键失败不得提前删；
 *   清理失败不撤销已成功的主保存、不谎报已删，下次成功保存会重试。
 *   损坏副本写（writeCorruptedCopy）本身也排进队列 —— 在飞期间清空必须等它完成，
 *   副本不得在「已清空」之后落地（隐私：副本含物品名/日期/备注）。
 *
 * 桩设计：`setStorage` / `removeStorage` **不自动完成** —— 请求进 `pending`，
 * 由测试手动触发 success / fail（可控交错），队列推进用 `setImmediate` 排空微任务。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const storage = require("../utils/storage.js");
const core = require("../utils/core.js");

/* ---------- 可控时序的 wx 桩 ---------- */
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
    setStorage(arg){ pending.writes.push(arg); },          // 不自动完成 → 测试手动 gate
    setStorageSync(key, data){ store[key] = data; },
    removeStorage(arg){
      // 不存在的键即时返回平台缺键；有值删除仍由测试 gate，保留删除交错判据。
      if (!Object.prototype.hasOwnProperty.call(store, arg.key)){
        arg.fail && arg.fail({errMsg:"removeStorage:fail data not found"});
        return;
      }
      pending.removes.push(arg);
    },
    getStorageSync(key){ return store[key] === undefined ? "" : store[key]; },
    removeStorageSync(key){ delete store[key]; },
    showToast(arg){ pending.toasts.push(arg.title); },
    reportEvent(){},
    setNavigationBarTitle(){}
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

async function loadFixture(wx, db){
  wx.store[storage.LS_KEY]=JSON.stringify(db);
  const state=await storage.load();
  assert.equal(state.writable,true,"queue fixtures must qualify through real load");
}

const tick = function(){ return new Promise(function(r){ setImmediate(r); }); };

/** 精确完成**当前一个**挂起写（不排空 —— 后续任务的写还在队列里没发起，不能误伤）。 */
async function settleOneWrite(wx, verdict){
  assert.ok(wx.pending.writes.length > 0, "settleOneWrite：当前没有挂起的写");
  const w = wx.pending.writes.shift();
  if (verdict === "fail"){ w.fail && w.fail({ errMsg: "injected quota" }); }
  else { wx.store[w.key] = w.data; w.success && w.success({}); }
  await tick(); await tick();
}

/** 逐个完成挂起的主键写。decide(w) -> "ok" | "fail"（或整批统一传 "ok"/"fail"）。 */
async function settleWrites(wx, decide){
  while (wx.pending.writes.length){
    const w = wx.pending.writes.shift();
    const verdict = (typeof decide === "function") ? decide(w) : decide;
    if (verdict === "fail"){ w.fail && w.fail({ errMsg: "injected quota" }); }
    else { wx.store[w.key] = w.data; w.success && w.success({}); }
    await tick(); await tick();       // 排空「主键成功 → 副本清理 → resolve → 队列放行」整条链
  }
}

/** 逐个完成挂起的删除。decide(r) -> "ok" | "fail"；键已不在时默认模拟平台 not found。 */
async function settleRemoves(wx, decide){
  while (wx.pending.removes.length || wx.pending.writes.length){
    // IF03v2: drain the new journal and any compensating writes, preserving real queue code.
    await settleWrites(wx, "ok");
    if (!wx.pending.removes.length) continue;
    const r = wx.pending.removes.shift();
    const verdict = (typeof decide === "function")
      ? decide(r)
      : (decide || (wx.store[r.key] === undefined ? "fail" : "ok"));
    if (verdict === "ok"){ delete wx.store[r.key]; r.success && r.success({}); }
    else { r.fail && r.fail({ errMsg: "removeStorage:fail data not found" }); }
    await tick(); await tick();       // fail 分支后有「复查键是否仍在」的 getStorage 链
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

function resetModuleState(){
  storage.setEverAdded(0);
  storage.setFavHintOff(false);
}

function diskDB(wx){
  return JSON.parse(wx.store[storage.LS_KEY]);
}

function prefs(wx){
  return JSON.parse(wx.store[storage.PREFS_KEY]);
}

/* ============================================================ CR-001：清空失败不丢原数据 */

test("CR-001：主键删除失败 → 返回 {ok:false, mainDeleted:false}，内存/磁盘/计数/提示位全部保持原状", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
      await loadFixture(wx, db);
      wx.store[storage.LS_KEY] = JSON.stringify(db);
      storage.setEverAdded(4);
      storage.setFavHintOff(true);

      const p = storage.clearAll();
      await tick();
      // 任务已出队：主键删除已发起（挂起）→ 注入失败（键保留 = 真没删掉）
      await settleRemoves(wx, function(r){ return r.key === storage.LS_KEY ? "fail" : "ok"; });
      const res = await p;

      assert.equal(res.ok, false, "主键删除失败不得报告成功");
      assert.equal(res.mainDeleted, false);
      assert.deepEqual(res.failures, [storage.LS_KEY]);

      assert.equal(core.getDB().items.length, 1, "内存物品必须保留（旧实现清空失败后内存已被清成空库）");
      assert.equal(storage.getEverAdded(), 4, "累计添加数必须保留");
      assert.equal(storage.getFavHintOff(), true, "引导条关闭位必须保留");
      assert.equal(diskDB(wx).items.length, 1, "磁盘主键必须原样");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-001：清空失败后紧接着保存设置 → 不丢物品（下一次保存仍基于完整原库）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
      await loadFixture(wx, db);
      wx.store[storage.LS_KEY] = JSON.stringify(db);
      storage.setEverAdded(4);

      const pClear = storage.clearAll();
      await tick();
      await settleRemoves(wx, function(r){ return r.key === storage.LS_KEY ? "fail" : "ok"; });
      const res = await pClear;
      assert.equal(res.ok, false);

      const pSave = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();
      await settleWrites(wx, "ok");       // 这一次保存成功
      assert.equal(await pSave, true);

      const onDisk = diskDB(wx);
      assert.equal(onDisk.items.length, 1, "保存设置绝不能把空库覆盖到磁盘（旧实现这里物品数变 0）");
      assert.equal(onDisk.threshold, 15, "新设置已生效");
      assert.equal(core.getDB().items.length, 1);
      assert.equal(storage.getEverAdded(), 4);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-001/CR-002：待处理保存在前、清空在后 → 清空成功后不再有旧写挂起（不会把已清空数据写回）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]));

      // 用户提交先入队（写发起后**故意不触发**），清空随后入队（必须排队等待）
      const pSave = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      const pClear = storage.clearAll();
      await tick();

      // 先完成用户提交的写，再让清空出队删主键
      await settleWrites(wx, "ok");
      assert.equal(await pSave, true);
      await settleRemoves(wx, "ok");
      const res = await pClear;

      assert.equal(res.ok, true);
      assert.equal(wx.store[storage.LS_KEY], undefined, "清空后主键必须不存在");
      assert.equal(core.getDB().items.length, 0);
      assert.equal(wx.pending.writes.length, 0, "清空完成后不得再有挂起的旧写（否则会把已清空数据写回磁盘）");
      assert.equal(wx.pending.removes.length, 0);
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ CR-002：交错写入四组合 */

/** 构造两个交错的 commit：A 改 threshold=15，B 改 dnd=true（B 在 apply 里同时动模块级计数）。 */
function overlappingPair(){
  const pA = storage.commit(function(){
    core.getDB().threshold = 15;
    return storage.save(core.getDB());
  }, null);
  const pB = storage.commit(function(){
    core.getDB().dnd = true;
    storage.setEverAdded(storage.getEverAdded() + 1);
    return storage.save(core.getDB());
  }, null);
  return { pA: pA, pB: pB };
}

test("CR-002：成功/成功 → 内存与磁盘含两次修改，主键/影子键/计数一致", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      storage.setEverAdded(7);
      wx.store[storage.LS_KEY] = JSON.stringify(core.getDB());

      const pair = overlappingPair();
      await tick();
      await settleWrites(wx, "ok"); await settleWrites(wx, "ok");
      assert.equal(await pair.pA, true);
      assert.equal(await pair.pB, true);

      assert.equal(core.getDB().threshold, 15);
      assert.equal(core.getDB().dnd, true);
      const onDisk = diskDB(wx);
      assert.equal(onDisk.threshold, 15, "磁盘必须含 A 的修改");
      assert.equal(onDisk.dnd, true, "磁盘必须含 B 的修改");
      assert.equal(prefs(wx).threshold, 15, "影子键与主键一致");
      assert.equal(prefs(wx).dnd, true, "影子键与主键一致");
      assert.equal(storage.getEverAdded(), 8);
      assert.equal(prefs(wx).everAdded, 8, "影子键里的累计数与内存一致");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002：失败/成功 → A 回滚自己的改动，B 的成功不被旧快照回滚（内存=磁盘=B 的状态）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      storage.setEverAdded(7);

      const pair = overlappingPair();
      await tick();
      // A 的写失败 → A 回滚；B 才出队（旧实现：A 的整库回滚发生在共享内存上，B 已改的 dnd 一起被抹掉）
      await settleOneWrite(wx, "fail");
      assert.equal(await pair.pA, false);
      await tick();                       // B 出队、发起写
      await settleOneWrite(wx, "ok");
      assert.equal(await pair.pB, true);

      assert.equal(core.getDB().threshold, 7, "A 失败 → threshold 回滚到旧值");
      assert.equal(core.getDB().dnd, true, "B 成功 → dnd 保留（不得被 A 的失败回滚抹掉）");
      const onDisk = diskDB(wx);
      assert.equal(onDisk.threshold, 7, "磁盘不含 A 的改动");
      assert.equal(onDisk.dnd, true, "磁盘含 B 的改动");
      assert.equal(prefs(wx).threshold, 7, "影子键与最终内存一致");
      assert.equal(prefs(wx).dnd, true, "影子键与最终内存一致");
      assert.equal(storage.getEverAdded(), 8, "B 的计数保留");
      assert.equal(prefs(wx).everAdded, 8);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002：成功/失败 → A 的成功保留，B 只回滚自己的改动", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      storage.setEverAdded(7);

      const pair = overlappingPair();
      await tick();
      await settleOneWrite(wx, "ok");
      assert.equal(await pair.pA, true);
      await tick();                       // B 出队、发起写
      await settleOneWrite(wx, "fail");
      assert.equal(await pair.pB, false);

      assert.equal(core.getDB().threshold, 15, "A 已成功 → 保留");
      assert.equal(core.getDB().dnd, false, "B 失败 → 回滚自己的 dnd");
      assert.equal(diskDB(wx).threshold, 15);
      assert.equal(diskDB(wx).dnd, false);
      assert.equal(storage.getEverAdded(), 7, "B 失败 → 计数一并回滚");
      assert.equal(prefs(wx).threshold, 15);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002：失败/失败 → 内存与磁盘回到原状，模块级计数一并回滚", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const original = baseDB();
      await loadFixture(wx, original);
      wx.store[storage.LS_KEY] = JSON.stringify(original);
      storage.setEverAdded(7);
      const diskBefore = wx.store[storage.LS_KEY];

      const pair = overlappingPair();
      await tick();
      await settleWrites(wx, "fail");
      assert.equal(await pair.pA, false);
      await settleWrites(wx, "fail");
      assert.equal(await pair.pB, false);

      assert.equal(core.getDB().threshold, 7);
      assert.equal(core.getDB().dnd, false);
      assert.equal(storage.getEverAdded(), 7);
      assert.equal(wx.store[storage.LS_KEY], diskBefore, "磁盘主键未被任何失败的写碰过");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002：后台扫描静默保存与用户提交交错 → 互不覆盖，置位与用户修改都落盘", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const alerts = require("../utils/alerts.js");
      const item = {
        id: "i1", name: "牛奶", cat: "c_cos",
        prod: core.toISO(core.addDays(core.today(), -1)), shelfVal: 1, shelfUnit: "d",
        openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
        createdAt: Date.now(), alerted: "", ackAt: null, handledAt: null
      };
      await loadFixture(wx, baseDB([item]));
      wx.store[storage.LS_KEY] = JSON.stringify(core.getDB());

      // 扫描同步置位去重位 + 静默落盘入队；用户的阈值修改随后入队
      const fresh = alerts.scanAlerts();
      assert.equal(fresh.length, 1, "前置：应触发一条提醒");
      const pUser = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();

      // 队列顺序：扫描的静默写先完成，用户的写后完成
      await settleWrites(wx, "ok");
      await settleWrites(wx, "ok");
      assert.equal(await pUser, true);

      const onDisk = diskDB(wx);
      assert.ok(onDisk.items[0].alerted, "扫描的置位必须落盘（alerted 非空）");
      assert.equal(onDisk.threshold, 15, "用户的修改必须落盘");
      assert.equal(core.getDB().items[0].alerted, onDisk.items[0].alerted, "内存与磁盘的去重位一致");
      assert.equal(core.getDB().threshold, 15);
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ r1 复审：反向交错（用户写在飞 → 扫描插入 → 用户写失败） */

/** 造一件「今天到期」的物品：days=0 → 到达 0/1/3/T7 四个档位（alerted 将置为 "0|1|3|T7"）。 */
function expiringItem(extra){
  return Object.assign({
    id: "i1", name: "牛奶", cat: "c_cos",
    prod: core.toISO(core.addDays(core.today(), -1)), shelfVal: 1, shelfUnit: "d",
    openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
    createdAt: Date.now(), alerted: "", ackAt: null, handledAt: null
  }, extra || {});
}

test("CR-002（r1）：用户写失败回滚不得丢掉在飞窗口内扫描置位的去重位（反向交错）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const alerts = require("../utils/alerts.js");
      await loadFixture(wx, baseDB([expiringItem()]));
      wx.store[storage.LS_KEY] = JSON.stringify(core.getDB());

      // 用户阈值修改先出队、写在飞（= 真实环境的「回调未回」窗口）
      const pA = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();
      assert.equal(wx.pending.writes.length, 1, "前置：A 的写已发起");

      // —— 反向交错：A 的写在飞期间后台扫描（同步段乐观置位 + 排队复核任务）——
      const fresh = alerts.scanAlerts();
      assert.equal(fresh.length, 1, "同步段：本次应提示 1 条");
      assert.equal(core.getDB().items[0].alerted, "", "IF09：同步预览不得改共享去重位，提交后再发布");

      // A 的写失败 → 快照式回滚（窗口内的乐观置位即使被连带抹掉，也由排队复核任务补回）
      await settleOneWrite(wx, "fail");
      assert.equal(await pA, false);

      // 复核任务出队：基于确定状态补置位 + 静默落盘
      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 1, "复核任务必须发起落盘写");
      await settleWrites(wx, "ok");

      assert.ok(core.getDB().items[0].alerted, "复核任务必须把被抹掉的去重位补回");
      const onDisk = diskDB(wx);
      assert.ok(core.hasBit(onDisk.items[0].alerted, "T7"), "磁盘必须含档位去重位，实得 " + onDisk.items[0].alerted);
      assert.equal(onDisk.items[0].alerted, core.getDB().items[0].alerted, "内存与磁盘的去重位一致");
      assert.equal(onDisk.threshold, 7, "磁盘不含 A 的失败改动");

      // 去重闭环：同档位不得重复提醒（去重位丢失时这里会再弹 1 条）
      const fresh2 = alerts.scanAlerts();
      assert.equal(fresh2.length, 0, "去重位已持久 → 同物品同档位不得重复提醒");
      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 0, "无新置位 → 不得再产生内部写");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002（r1）：终局归档（handledAt）在同样的反向交错中不丢失", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const alerts = require("../utils/alerts.js");
      // 曾「先别提醒」+ 已过期 3 天（dnd:false → inDND() 恒 false，测试与运行时钟无关）
      await loadFixture(wx, baseDB([expiringItem({
        directExpiry: core.toISO(core.addDays(core.today(), -3)),
        prod: "", shelfVal: "", shelfUnit: "m",
        ackAt: Date.now() - 5000, alerted: "0|1|3|T7"
      })]));
      wx.store[storage.LS_KEY] = JSON.stringify(core.getDB());

      const pA = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();

      const finals = alerts.scanFinals();
      assert.equal(finals.length, 1, "同步段：终局提示 1 条");
      assert.equal(core.getDB().items[0].handledAt, null, "IF09：同步预览不得提前归档");

      await settleOneWrite(wx, "fail");
      assert.equal(await pA, false);

      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 1, "复核任务必须发起落盘写");
      await settleWrites(wx, "ok");

      assert.ok(core.getDB().items[0].handledAt, "复核任务必须补回归档");
      assert.ok(diskDB(wx).items[0].handledAt, "磁盘必须含归档时间戳");
      assert.equal(diskDB(wx).threshold, 7);

      // 终局只提示一次：归档保住后不得再补
      assert.equal(alerts.scanFinals().length, 0, "handledAt 已持久 → 终局不得重复提示");
      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 0);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002（r1）：仅扫描发生（无其他写者）→ 去重位必须落盘（冷启动后不得重复提醒）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const alerts = require("../utils/alerts.js");
      await loadFixture(wx, baseDB([expiringItem()]));
      wx.store[storage.LS_KEY] = JSON.stringify(core.getDB());

      const fresh = alerts.scanAlerts();
      assert.equal(fresh.length, 1);
      await tick(); await tick();               // 排队复核任务出队
      assert.equal(wx.pending.writes.length, 1, "无其他写者时复核任务也必须发起落盘写");
      await settleWrites(wx, "ok");

      const onDisk = diskDB(wx);
      assert.ok(core.hasBit(onDisk.items[0].alerted, "T7"),
        "扫描是唯一写者时去重位也必须到磁盘（旧语义 save-on-changed 的等价保障）");
      assert.equal(onDisk.items[0].alerted, core.getDB().items[0].alerted);
      assert.equal(wx.pending.writes.length, 0);
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ CR-015：损坏副本清理 */

test("CR-015：主键成功写入 → `_corrupted` 副本按约定删除", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      wx.store[storage.CORRUPTED_KEY] = "private raw backup";

      const p = storage.save(core.getDB());
      await tick();
      await settleWrites(wx, "ok");
      await settleRemoves(wx, "ok");
      assert.equal(await p, true);
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined,
        "主键成功写入后损坏副本必须删除（旧实现一直保留，内含物品名/日期/备注）");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-015：主键写入失败 → 副本必须保留（它可能是唯一线索，绝不能提前删）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      wx.store[storage.CORRUPTED_KEY] = "private raw backup";

      const p = storage.save(core.getDB());
      await tick();
      await settleWrites(wx, "fail");
      assert.equal(await p, false);
      assert.equal(wx.store[storage.CORRUPTED_KEY], "private raw backup", "主键失败时副本必须原样保留");
      assert.equal(wx.pending.removes.length, 0, "主键失败路径上不得发起任何副本删除");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-015：副本清理失败 → 不撤销已成功的主保存、不谎报已删（留痕），下次成功保存重试删除", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      wx.store[storage.CORRUPTED_KEY] = "private raw backup";

      // 第一次保存：主键成功，但副本删除失败（键仍真在 → 复查确认残留）
      const p1 = storage.save(core.getDB());
      await tick();
      await settleWrites(wx, "ok");
      await settleRemoves(wx, function(r){ return r.key === storage.CORRUPTED_KEY ? "fail" : "ok"; });
      assert.equal(await p1, true, "清理失败不得撤销已成功的主保存");
      assert.equal(wx.store[storage.CORRUPTED_KEY], "private raw backup", "副本确实还在（不得谎报已删）");
      assert.ok(wx.pending.warns.some(function(w){ return w.indexOf("损坏副本清理失败") >= 0; }),
        "清理失败必须 console.warn 留痕");

      // 第二次保存成功且删除放行 → 副本被清（重试语义）
      const p2 = storage.save(core.getDB());
      await tick();
      await settleWrites(wx, "ok");
      await settleRemoves(wx, "ok");
      assert.equal(await p2, true);
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined, "下次成功保存后副本必须清掉");
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ 复审补充：在飞窗口的排队（异步回调期间入队） */

test("CR-002（复审）：A 的写在飞期间 B 入队 → B 不发起写；A 失败回滚后 B 基于回滚态成功 → 无分叉", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      storage.setEverAdded(7);

      // A 出队、A 的写挂起（= 真实环境的「回调未完成」窗口）
      const pA = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();
      assert.equal(wx.pending.writes.length, 1, "前置：A 的写已发起");

      // —— 在飞窗口内 B 入队（此处已脱离 A 的同步执行栈 = 模拟用户在 A 落盘前发起新操作）——
      const pB = storage.commit(function(){
        core.getDB().dnd = true;
        storage.setEverAdded(storage.getEverAdded() + 1);
        return storage.save(core.getDB());
      }, null);
      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 1,
        "B 必须排队等待：A 的写在飞期间 B 不得并发发起（旧 inWriteTask 快速路径会让 B 直接执行）");

      // A 的写失败 → A 只回滚自己（B 的改动尚未发生，无损失）
      await settleOneWrite(wx, "fail");
      assert.equal(await pA, false);
      assert.equal(core.getDB().threshold, 7, "A 回滚了自己的改动");

      // B 才出队：基于回滚后的确定状态 → 成功 → 内存 = 磁盘 = B 的状态
      await tick();
      await settleOneWrite(wx, "ok");
      assert.equal(await pB, true);
      assert.equal(core.getDB().threshold, 7);
      assert.equal(core.getDB().dnd, true);
      assert.equal(storage.getEverAdded(), 8);
      const onDisk = diskDB(wx);
      assert.equal(onDisk.threshold, 7, "磁盘不含 A 的失败改动");
      assert.equal(onDisk.dnd, true, "磁盘含 B 的改动");
      assert.equal(prefs(wx).dnd, true, "影子键与内存一致");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002（复审）：真实 setTimeout 回调在飞期间入队的新写同样排队（不与在飞写并发）", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());
      const launched = [];

      // A 的写：平台回调延迟 10ms（真实异步回调，不由测试手动 gate）
      wx.setStorage = function(arg){
        launched.push(arg.key);
        setTimeout(function(){ wx.store[arg.key] = arg.data; arg.success && arg.success({}); }, 10);
      };
      const pA = storage.commit(function(){
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick();
      assert.equal(launched.length, 1, "A 的写已发起（回调未回）");

      // 在 A 的异步回调在飞期间（真实宏任务间隙）入队 B
      const pB = storage.commit(function(){
        core.getDB().dnd = true;
        return storage.save(core.getDB());
      }, null);
      await new Promise(function(r){ setTimeout(r, 3); });   // 仍在 A 的 10ms 窗口内
      assert.equal(launched.length, 1,
        "A 回调在飞期间 B 的写不得发起（必须等 A 整个任务完成）");

      await pA; await pB;
      assert.equal(launched.length, 2, "B 在 A 完成后才发起");
      assert.equal(core.getDB().threshold, 15);
      assert.equal(core.getDB().dnd, true);
      assert.equal(diskDB(wx).dnd, true);
    });
  } finally { wx.restoreWarn(); }
});

test("CR-001 / D-221：clearAll 删除在飞时的新 save 被拒绝；完成后新提交才可保存", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
      await loadFixture(wx, db);
      wx.store[storage.LS_KEY] = JSON.stringify(db);

      const pClear = storage.clearAll();
      await tick();
      await settleWrites(wx,"ok"); // journal first, then hold main removal
      assert.equal(wx.pending.removes[0].key,storage.LS_KEY);

      // D-221: new operations after maintenance admission closes are rejected, not replayed.
      let applied=false;
      const pSave = storage.commit(function(){
        applied=true;
        core.getDB().threshold = 15;
        return storage.save(core.getDB());
      }, null);
      await tick(); await tick();
      assert.equal(wx.pending.writes.length, 0,
        "清空的删除在飞期间不得发起主键写（旧快速路径会把主键写回，与删除竞态）");

      await settleRemoves(wx, "ok");                  // 删主键 + 附属键全部完成
      const res = await pClear;
      assert.equal(res.ok, true);
      assert.equal(wx.store[storage.LS_KEY], undefined);

      assert.equal(await pSave,false);
      assert.equal(applied,false,"rejected old callback never runs");
      assert.equal(wx.pending.writes.length,0);
      // A separate legitimate request after success remains supported.
      const pSaveAfter=storage.commit(function(){core.getDB().threshold=15;return storage.save(core.getDB());});
      await tick();
      await settleWrites(wx, "ok");
      assert.equal(await pSaveAfter, true);
      const onDisk = diskDB(wx);
      assert.equal(onDisk.items.length, 0, "清空后到达的保存不得把旧库写回");
      assert.equal(onDisk.threshold, 15, "该保存自身的改动正常生效");
    });
  } finally { wx.restoreWarn(); }
});

test("CR-002/CR-015（复审）：损坏副本写（writeCorruptedCopy）在飞期间清空 → 清空必须排队等它完成，副本不得在「已清空」之后落地", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      const db = baseDB([{ id: "i1", name: "牛奶", cat: "c_cos" }]);
      await loadFixture(wx, db);
      wx.store[storage.LS_KEY] = JSON.stringify(db);

      // 损坏冷启动链路的第一步：副本写发起（挂起 = 真实环境「回调未回」窗口）
      wx.store[storage.LS_KEY] = "raw private snapshot";
      assert.equal((await storage.load()).state,"corrupted");
      const pCopy = storage.writeCorruptedCopy("raw private snapshot");
      await tick();
      assert.equal(wx.pending.writes.length, 1, "前置：副本写已发起");

      // —— 直接维护原语竞争；当前启动ready已等待恢复，不再声称UI可先于ready清空 ——
      const pClear = storage.clearAll();
      await tick(); await tick();
      assert.equal(wx.pending.removes.length, 0,
        "清空的删除必须排队等副本写完成（旧实现不排队：删除与副本写并发，" +
        "清空先删掉 _corrupted、副本写随后落地 → 已报告「全部清除」的设备上残留用户数据副本）");

      // 副本写完成 → 清空才出队 → 主键与附属键（含刚写下的副本）全部删净
      await settleWrites(wx, "ok");
      await settleRemoves(wx, "ok");
      const res = await Promise.all([pCopy, pClear]).then(function(v){ return v[1]; });
      assert.equal(res.ok, true);
      assert.equal(res.mainDeleted, true);
      assert.equal(wx.store[storage.LS_KEY], undefined);
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined,
        "清空完成后不得有任何副本写再落地");
      assert.equal(wx.pending.writes.length, 0);
      assert.equal(wx.pending.removes.length, 0);
    });
  } finally { wx.restoreWarn(); }
});

/* ============================================================ 复审补充：损坏恢复路径不清理刚写下的副本（CR-015） */

test("CR-015（复审）：save(db, quiet, {keepCorrupted:true}) 成功后副本保留；之后的正常保存才按约定清理", async () => {
  const wx = makeGateWx();
  try {
    await withWx(wx, async function(){
      resetModuleState();
      await loadFixture(wx, baseDB());

      // 损坏恢复路径的落盘：keepCorrupted 豁免（副本是本次损坏的唯一线索，PRD §6.5 验收场景①）
      // 顺序与 app.js 一致：先 writeCorruptedCopy（此处直接预置），再 save(..., {keepCorrupted:true})
      wx.store[storage.CORRUPTED_KEY] = "raw corrupted snapshot";
      const p1 = storage.save(core.getDB(), true, { keepCorrupted: true });
      await tick();
      await settleWrites(wx, "ok");
      await settleRemoves(wx, "ok");
      assert.equal(await p1, true);
      assert.equal(wx.store[storage.CORRUPTED_KEY], "raw corrupted snapshot",
        "恢复落盘绝不能删掉刚写下的诊断副本");
      assert.equal(wx.pending.removes.length, 0, "keepCorrupted 路径不得发起任何副本删除");

      // 用户之后的正常保存（不带 opts）→ 按 PRD §6.5 清理副本
      const p2 = storage.save(core.getDB(), false);
      await tick();
      await settleWrites(wx, "ok");
      await settleRemoves(wx, "ok");
      assert.equal(await p2, true);
      assert.equal(wx.store[storage.CORRUPTED_KEY], undefined, "下一次成功写入主键后副本按约定清理");
    });
  } finally { wx.restoreWarn(); }
});
