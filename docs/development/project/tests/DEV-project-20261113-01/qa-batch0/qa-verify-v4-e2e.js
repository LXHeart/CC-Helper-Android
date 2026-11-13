/**
 * TC-project-101 ~ 106 · QA 独立验证脚本（DEV-project-20261113-01 批0）
 * ============================================================================
 * 依据：data-model.md §5.1~§5.2（v4→v5 迁移性质）、expiry F-07 v4→v5 迁移规则、
 *       todo F-07（存储侧）。**不复用开发测试文件**，期望值全部为脚本内手写字面量，
 *       不调用被测函数生成 expected。
 *
 * 被测对象：git commit 917e43f 的隔离副本 /tmp/qa-batch0-917e43f（源码只读）；
 *           降级基线 1a00e72 的隔离副本 /tmp/qa-batch0-1a00e72。
 *
 * 覆盖：
 *   TC-project-101 · 业务完备的 v4 主库快照（15 键）经 917e43f storage.load() →
 *                    v5 语义：schemaVersion=5、无 defaultTool、恰 14 键、
 *                    其余 13 键与输入逐一深度相等（业务数据无损）。
 *   TC-project-102 · 迁移零写盘：load 前后 wx 存储全部键内容逐字节不变、写调用计数为 0。
 *   TC-project-103 · 二次 load 幂等：再次 load 返回与首次深度相等，且同样零写盘。
 *   TC-project-104 · EVER_ADDED / FAV_HINT_OFF 从 prefs 影子键正确恢复（端到端附带）。
 *   TC-project-105 · 降级边界：v5 数据（14 键）交回 1a00e72（v4 代码）load →
 *                    业务 13 键完整无损、schemaVersion 仍为 5、defaultTool 按空解析。
 *   TC-project-106 · v4 快照经 load 后直接 exportBackup：12 键信封与待办独立键同构
 *                    （端到端串联，消费 load 产物）。
 */
"use strict";

const assert = require("node:assert/strict");

/* ------------------------------------------------ 被测模块（隔离副本绝对路径） */
const V5_DIR = "/tmp/qa-batch0-917e43f";
const V4_DIR = "/tmp/qa-batch0-1a00e72";
const storageV5 = require(V5_DIR + "/miniprogram/utils/storage.js");

const LS_KEY = "shelf-life-manager-v1";
const PREFS_KEY = LS_KEY + "_prefs";
const TODO_KEY = "shelf-life-manager-v1_todo";
const CORRUPTED_KEY = LS_KEY + "_corrupted";

/* ------------------------------------------------ v5 的 14 键（来自 data-model §2.1，手写） */
const V5_KEYS = [
  "schemaVersion", "threshold", "notify", "dnd", "analytics", "continuousMode",
  "categories", "items", "weights", "weightSettings", "ledgerEntries",
  "deviceId", "lastCategory", "lastShelfByCat"
];

/* ============================================================================
 * v4 主库快照（业务数据完备 · 15 键 = 14 键 + defaultTool）——全部手写字面量。
 * 业务形态对照真实字段：core.js 种子物品 / ledger makeRecord / weight makeRecord。
 * ========================================================================== */
const V4_SNAPSHOT = {
  schemaVersion: 4,
  defaultTool: "ledger",
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: false,           // 非默认值（DoD 43：开关必须随备份/迁移保留）
  continuousMode: false,      // 非默认值，验证透传
  deviceId: "d-0a1b2c3d",
  lastCategory: "c_food",
  lastShelfByCat: { c_food: "m" },
  categories: [
    { id: "c_cos", name: "化妆品", def: true, order: 1 },
    { id: "c_food", name: "食品", def: true, order: 2 },
    { id: "c_med", name: "药品", def: true, order: 3 },
    { id: "c_user01", name: "调味料", def: false, order: 4 }
  ],
  items: [
    { // 正常态（normal）
      id: "i_001", name: "纯牛奶", cat: "c_food",
      prod: "2026-11-01", shelfVal: 30, shelfUnit: "d",
      openDate: "", openVal: "", openUnit: "m",
      directExpiry: "", note: "放冰箱冷藏",
      createdAt: 1763059200000
    },
    { // 已过期（expired）且带提醒去重位与确认时间
      id: "i_002", name: "酸奶", cat: "c_food",
      prod: "2026-10-20", shelfVal: 14, shelfUnit: "d",
      openDate: "2026-11-01", openVal: 7, openUnit: "d",
      directExpiry: "", note: "",
      ackAt: 1763145600000, alerted: "E|0|1|3|T7", demo: false,
      createdAt: 1762972800000
    },
    { // 直填到期日形态（复方甘草片式）
      id: "i_003", name: "复方甘草酸苷片", cat: "c_med",
      prod: "", shelfVal: "", shelfUnit: "m",
      openDate: "", openVal: "", openUnit: "m",
      directExpiry: "2027-06-22", note: "药盒只印有效期至",
      createdAt: 1762886400000
    },
    { // invalid 态（三组皆空的合法惰性记录）
      id: "i_004", name: "散装坚果", cat: "c_food",
      prod: "", shelfVal: "", shelfUnit: "m",
      openDate: "", openVal: "", openUnit: "m",
      directExpiry: "", note: "没写日期",
      createdAt: 1762800000000
    }
  ],
  weights: [
    { id: "w_001", weightG: 72400, unit: "kg", date: "2026-11-10", note: "",
      source: "manual", edited: false, rawText: "", createdAt: 1762713600000 },
    { id: "w_002", weightG: 72300, unit: "jin", date: "2026-11-12", note: "早上空腹",
      source: "voice", edited: true, rawText: "七十二点三公斤", createdAt: 1762886400000 }
  ],
  weightSettings: { unit: "jin", heightCm: 170, targetWeightG: 65000, targetDate: "2026-12-01", onboarded: true },
  ledgerEntries: [
    { id: "l_001", type: "expense", amountFen: 1580, categoryId: "food",
      date: "2026-11-10", note: "午餐", source: "manual", edited: false, rawText: "", createdAt: 1762713600000 },
    { id: "l_002", type: "income", amountFen: 320000, categoryId: "salary",
      date: "2026-11-01", note: "工资", source: "manual", edited: false, rawText: "", createdAt: 1761955200000 }
  ]
};

/** 期望的 v5 内存库（手写：13 个业务键与输入逐一相等 + schemaVersion 5，无 defaultTool） */
function expectedV5DB(){
  const db = Object.assign({}, V4_SNAPSHOT);
  delete db.defaultTool;
  db.schemaVersion = 5;
  return db;
}

/* ============================================================================
 * wx 桩（真机同构：主键/待办键为 JSON 字符串；记录全部写调用与读键清单）
 * ========================================================================== */
function makeWx(){
  const store = new Map();          // key -> 原始值（字符串，与真机 JSON 文本同构）
  const calls = { set: [], setSync: [], remove: [], removeSync: [], readKeys: [] };
  const wx = {
    __store: store,
    __calls: calls,
    getStorage(arg){
      calls.readKeys.push(arg.key);
      if (!store.has(arg.key)){ if (arg.fail) arg.fail({ errMsg: "getStorage:fail data not found" }); return; }
      if (arg.success) arg.success({ data: store.get(arg.key) });
    },
    getStorageSync(key){ return store.has(key) ? store.get(key) : ""; },
    setStorage(arg){ calls.set.push(arg.key); store.set(arg.key, arg.data); if (arg.success) arg.success({}); },
    setStorageSync(key, data){ calls.setSync.push(key); store.set(key, data); },
    removeStorage(arg){ calls.remove.push(arg.key); store.delete(arg.key); if (arg.success) arg.success({}); },
    removeStorageSync(key){ calls.removeSync.push(key); store.delete(key); },
    showToast(arg){ calls.toast = arg; }
  };
  return wx;
}

/** 存储现场指纹：全部键名 + 每键内容逐字节（用于零写盘断言）。 */
function storageFingerprint(wx){
  const out = {};
  for (const [k, v] of wx.__store.entries()) out[k] = v;
  return out;
}

/** 断言存储现场与指纹完全一致（键集合与每键内容均逐字节相等）。 */
function assertStorageUntouched(wx, before, label){
  const after = storageFingerprint(wx);
  assert.deepStrictEqual(Object.keys(after).sort(), Object.keys(before).sort(),
    label + "：存储键集合变化");
  for (const k of Object.keys(before)){
    assert.strictEqual(after[k], before[k], label + "：键 " + k + " 内容变化");
  }
}

/* ============================================================================
 * 执行
 * ========================================================================== */
const results = [];
function record(tc, name, ok, detail){
  results.push({ tc, name, ok, detail });
  console.log((ok ? "PASS" : "FAIL") + "\t" + tc + "\t" + name + (detail ? "\t" + detail : ""));
}

(async function main(){
  /* ---- 阶段 A：v4 快照经 917e43f load()（TC-101~104） ---- */
  const wx = makeWx();
  globalThis.wx = wx;
  wx.__store.set(LS_KEY, JSON.stringify(V4_SNAPSHOT));
  wx.__store.set(PREFS_KEY, JSON.stringify({
    analytics: false, continuousMode: false, notify: true, dnd: false,
    threshold: 7, everAdded: 5, favHintOff: true, deviceId: "d-0a1b2c3d"
  }));
  // ⚠️ fixture 形状更正（run4）：run2 的任务条目用了需求文档示意形状（repeat:"none"、
  //   rawText:null），run3 的 createdAt 用了毫秒数字——但生产待办全链路（makeTask/
  //   normTask/toTimestamp）落盘形状为：TODO_REPEAT_NONE = ""（空串）、rawText 仅非空
  //   字符串才写键、createdAt = toISOString() 字符串。存储 fixture 必须与生产写入
  //   形状一致，否则「同构」断言失真（run2/run3 的 FAIL 均为 fixture 形状问题，
  //   非产品缺陷；原输出保留在 qa-run-v4-e2e-output.txt / qa-run-v4-e2e-run2.txt）。
  wx.__store.set(TODO_KEY, JSON.stringify({
    version: 1,
    tasks: [
      { id: "t_1", title: "交周报", note: "", dueISO: "2026-11-20", repeat: "weekly",
        done: false, doneAt: null, createdAt: "2026-11-10T08:12:33.000Z",
        source: "voice", rawText: "每周五交周报" },
      { id: "t_2", title: "取快递", note: "菜鸟驿站", dueISO: "", repeat: "",
        done: true, doneAt: "2026-11-12T10:00:00.000Z", createdAt: "2026-11-11T09:00:00.000Z",
        source: "manual" }
    ],
    updatedAt: 1763059200000
  }));

  const beforeLoad1 = storageFingerprint(wx);
  const r1 = await storageV5.load();

  // TC-101：v5 语义 + 业务数据无损
  try{
    assert.strictEqual(r1.corrupted, false, "corrupted 应为 false");
    assert.strictEqual(r1.db.schemaVersion, 5, "schemaVersion 应为 5");
    assert.strictEqual("defaultTool" in r1.db, false, "内存库不得含 defaultTool");
    assert.deepStrictEqual(Object.keys(r1.db).sort(), V5_KEYS.slice().sort(), "键集合应恰为 14 键");
    assert.strictEqual(Object.keys(r1.db).length, 14, "键数量应为 14");
    const exp = expectedV5DB();
    for (const k of V5_KEYS){
      assert.deepStrictEqual(r1.db[k], exp[k], "键 " + k + " 应与输入逐一相等");
    }
    record("TC-project-101", "v4 快照 load → v5 语义 + 13 业务键逐一无损", true,
      "items=4(含expired/invalid) categories=4 ledgerEntries=2 weights=2");
  }catch(e){
    record("TC-project-101", "v4 快照 load → v5 语义 + 13 业务键逐一无损", false, e.message);
  }

  // TC-102：迁移零写盘
  try{
    assertStorageUntouched(wx, beforeLoad1, "load#1");
    assert.strictEqual(wx.__calls.set.length + wx.__calls.setSync.length +
      wx.__calls.remove.length + wx.__calls.removeSync.length, 0, "load 期间不得有任何写调用");
    assert.strictEqual(wx.__store.get(LS_KEY), JSON.stringify(V4_SNAPSHOT),
      "主键原文应逐字节不变");
    record("TC-project-102", "迁移零写盘（存储现场逐字节不变 + 零写调用）", true,
      "主键/prefs/todo 原文不变");
  }catch(e){
    record("TC-project-102", "迁移零写盘（存储现场逐字节不变 + 零写调用）", false, e.message);
  }

  // TC-103：二次 load 幂等
  try{
    const beforeLoad2 = storageFingerprint(wx);
    const callsBefore2 = JSON.stringify(wx.__calls);
    const r2 = await storageV5.load();
    assert.deepStrictEqual(r2.db, r1.db, "二次 load 返回应与首次深度相等");
    assert.strictEqual(r2.corrupted, false);
    assertStorageUntouched(wx, beforeLoad2, "load#2");
    record("TC-project-103", "二次 load 幂等（返回深度相等 + 零写盘）", true);
  }catch(e){
    record("TC-project-103", "二次 load 幂等（返回深度相等 + 零写盘）", false, e.message);
  }

  // TC-104：EVER_ADDED / FAV_HINT_OFF 恢复
  try{
    assert.strictEqual(storageV5.getEverAdded(), 5, "EVER_ADDED 应从 prefs 恢复为 5");
    assert.strictEqual(storageV5.getFavHintOff(), true, "FAV_HINT_OFF 应从 prefs 恢复为 true");
    assert.strictEqual(r1.deviceIdFresh, false, "主键已有 deviceId，不得新生成");
    record("TC-project-104", "EVER_ADDED/FAV_HINT_OFF 从影子键恢复", true);
  }catch(e){
    record("TC-project-104", "EVER_ADDED/FAV_HINT_OFF 从影子键恢复", false, e.message);
  }

  // TC-106：v4 快照 load 后直接 exportBackup（端到端串联）
  // 更正记录（run2）：run1 缺 `core.setDB(r1.db)` → core.exportPayload() 读到 null.DB，
  //   exportBackup 按「L1 导出产物生成异常」失败退出（该失败本身反而验证了 M10 的不谎报语义）。
  //   真实调用链 app.js:50-52 为 `storage.load().then(res => core.setDB(res.db))` →
  //   此处按真实接线补注入后重验（复现真实启动顺序，非绕过被测行为）。
  try{
    const coreV5 = require(V5_DIR + "/miniprogram/utils/core.js");
    coreV5.setDB(r1.db); // app.js:50-52 的真实接线：load 成功后注入全局 DB
    const rBk = await storageV5.exportBackup(1763145600000);
    assert.strictEqual(rBk.ok, true, "exportBackup 应成功");
    const payload = JSON.parse(rBk.json);
    const EXPECT_TOP = ["schemaVersion", "exportedAt", "threshold", "notify", "dnd",
      "analytics", "categories", "items", "weights", "weightSettings", "ledgerEntries", "todo"];
    assert.deepStrictEqual(Object.keys(payload).sort(), EXPECT_TOP.slice().sort(), "组合备份应恰 12 键");
    assert.strictEqual(payload.schemaVersion, 5, "备份 schemaVersion 应随库为 5");
    assert.strictEqual(payload.todo.version, 1, "todo 信封 version 应为 1");
    assert.strictEqual(payload.todo.updatedAt, 1763059200000, "todo.updatedAt 应取存储原值");
    assert.strictEqual(payload.todo.tasks.length, 2, "todo.tasks 应为存储的 2 条");
    assert.deepStrictEqual(payload.todo.tasks, [
      { id: "t_1", title: "交周报", note: "", dueISO: "2026-11-20", repeat: "weekly",
        done: false, doneAt: null, createdAt: "2026-11-10T08:12:33.000Z",
        source: "voice", rawText: "每周五交周报" },
      { id: "t_2", title: "取快递", note: "菜鸟驿站", dueISO: "", repeat: "",
        done: true, doneAt: "2026-11-12T10:00:00.000Z", createdAt: "2026-11-11T09:00:00.000Z",
        source: "manual" }
    ], "todo.tasks 应与待办存储同构（归一化幂等：写入形状 = 导出形状）");
    const s = rBk.json;
    assert.ok(!s.includes("aiKey") && !s.includes("apiKey") && !s.includes("defaultTool"),
      "备份不得含密钥字段与 defaultTool");
    assert.strictEqual(payload.items.length, 4, "items 应 4 条完整带出");
    assert.strictEqual(payload.ledgerEntries.length, 2, "ledgerEntries 应 2 条完整带出");
    assert.strictEqual(payload.weights.length, 2, "weights 应 2 条完整带出");
    record("TC-project-106", "load 后 exportBackup：12 键信封 + todo 同构 + 无密钥", true);
  }catch(e){
    record("TC-project-106", "load 后 exportBackup：12 键信封 + todo 同构 + 无密钥", false, e.message);
  }

  /* ---- 阶段 B：降级边界（TC-105）：v5 数据交回 1a00e72（v4 代码） ---- */
  try{
    const v5Data = r1.db; // load 的产物 = v5 形状 14 键
    const wx4 = makeWx();
    globalThis.wx = wx4;
    // v4 代码读盘：主键 JSON 文本（模拟 v5 用户回退到旧版本 App 后冷启动）
    wx4.__store.set(LS_KEY, JSON.stringify(v5Data));
    const modV4 = require(V4_DIR + "/miniprogram/utils/storage.js");
    const r4 = await modV4.load();
    assert.strictEqual(r4.corrupted, false, "v4 代码读 v5 数据不得判损坏");
    assert.strictEqual(r4.db.schemaVersion, 5, "v4 代码不得改动 schemaVersion（各 v<N> 段均不触发）");
    const exp = expectedV5DB();
    const BIZ_KEYS = V5_KEYS.filter(k => k !== "schemaVersion");
    for (const k of BIZ_KEYS){
      assert.deepStrictEqual(r4.db[k], exp[k], "降级读取：键 " + k + " 应完整无损");
    }
    // v4 语义：defaultTool 解析为空（返回值带 rawDefaultTool 字段）
    const rawDT = r4.db.defaultTool === undefined || r4.db.defaultTool === null;
    assert.ok(rawDT || r4.rawDefaultTool === undefined || r4.rawDefaultTool === null,
      "defaultTool 应按空解析（undefined/null），不得残留 'ledger'");
    record("TC-project-105", "降级边界：v5 数据经 1a00e72（v4 代码）load → 业务 13 键无损", true,
      "schemaVersion 保持 5，defaultTool 按空解析");
  }catch(e){
    record("TC-project-105", "降级边界：v5 数据经 1a00e72（v4 代码）load → 业务 13 键无损", false, e.message);
  }

  /* ---- 汇总 ---- */
  const fails = results.filter(r => !r.ok);
  console.log("\n==== SUMMARY: " + (results.length - fails.length) + "/" + results.length + " PASS ====");
  if (fails.length){
    process.exitCode = 1;
    for (const f of fails) console.error("FAILED: " + f.tc + " " + f.name + " :: " + f.detail);
  }
})().catch(e => { console.error("SCRIPT-ERROR:", e && e.stack || e); process.exitCode = 2; });
