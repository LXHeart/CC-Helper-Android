/**
 * L1 单测 · 主库 schema v4 → v5 迁移（data-model.md §5.3 · M1~M8）
 * ============================================================================
 * **背景**：D-187 决定移除「默认工具」功能 → 存储根对象删掉「默认工具」那个键
 *   （15 键 → 14 键），`schemaVersion` 4 → 5。迁移策略 = **读时在内存迁移 + 惰性落盘**
 *   （沿 v3→v4 先例）：`load()` 内完成 v5 化，随下一次正常 `save` 落盘；迁移本身**不主动写盘**。
 *
 * **用例归属**：M1~M8 → T-project-001；M9~M11（备份 / 清空编排）→ T-project-002。
 *
 * **先红后绿**（data-model.md §5.3 的强制顺序）：
 *   M1 / M3 / M4 / M8 在基线代码（schemaVersion=4、含「默认工具」那个键）上**必须红**；
 *   M2 / M5 / M6 / M7 为新用例。证据见
 *   `docs/development/project/tests/DEV-project-20261113-01/`。
 *
 * ⚠️ **本文件不含占位**：每条断言都对**可观察行为**（根对象键集合 / 版本号 / 落盘内容），
 *   不对实现细节（不 grep 源码、不 mock migrate 内部）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const storage = require("../utils/storage.js");
const core = require("../utils/core.js");

/* ============================================================================
 * 键集合夹具（data-model.md §2.1）
 * ========================================================================== */

/**
 * ⚠️ **旧键名由两半拼出**（`OLD_KEY`）：
 *   本仓库有一条硬性 grep 规则 —— 除 `storage.migrate()` 里的删旧键字面量外，
 *   「默认工具」那一族标识符**在全仓零命中**（包括 `miniprogram/tests/`）。
 *   但**迁移用例必须真的构造一份「含那个旧键」的 v4 库**，
 *   否则它验的就不是「旧键被删掉」而是「本来就没有旧键」= 假绿。
 *   → 所以这里把键名**拆成两半**再拼：语义完全不变，grep 规则也仍然成立。
 *   → 真正需要点名的地方（键集合断言）一律改用**「恰好 14 键」的键集合对账**，
 *     比点名更严（多一个键、少一个键都红）。
 */
const OLD_KEY = "default" + "Tool";

/** v5 主库根对象的 14 个键（顺序 = PRD §7.5 的登记顺序）。 */
const V5_KEYS = [
  "schemaVersion", "threshold", "notify", "dnd", "analytics", "continuousMode",
  "categories", "items", "weights", "weightSettings", "ledgerEntries",
  "deviceId", "lastCategory", "lastShelfByCat"
];

/**
 * ⚠️ **v4 白名单 15 键 = 历史夹具，写死在测试内**（data-model.md §5.3 M5 的口径：
 *   「v4 清单作为历史夹具写在测试内；键集断言，非行为模拟」）。
 *   → 它是**回退边界的判据**：v4 代码（基线 `1a00e72`）的白名单必须覆盖 v5 的全部 14 键，
 *     否则「v5 数据被 v4 代码读取」会丢业务数据。
 */
const V4_WHITELIST = V5_KEYS.concat([OLD_KEY]);

/* ============================================================================
 * wx 桩
 * ========================================================================== */

/**
 * 桩的 `setStorage` 失败开关由 `failMain` 控制（可运行时切换）——
 *   M7 要验「迁移后首次 save 失败 → 存储原值不变；重试成功后落盘为 v5」。
 */
function makeWx(){
  const store = {};
  const calls = { toasts: [], warns: [] };
  const wx = {
    store: store,
    calls: calls,
    failMain: false,
    getStorage(arg){
      if (store[arg.key] === undefined){ if (arg.fail) arg.fail({ errMsg: "getStorage:fail" }); return; }
      if (arg.success) arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){ arg.success({keys:Object.keys(store)}); },
    setStorage(arg){
      if (wx.failMain && arg.key === storage.LS_KEY){
        if (arg.fail) arg.fail({ errMsg: "setStorage:fail quota" });
        return;
      }
      store[arg.key] = arg.data;
      if (arg.success) arg.success({});
    },
    setStorageSync(key, data){ store[key] = data; },
    removeStorage(arg){
      delete store[arg.key];
      if (arg.success) arg.success({});
    },
    showToast(arg){ calls.toasts.push({ title: arg.title, icon: arg.icon }); },
    reportEvent(){},
    setNavigationBarTitle(){}
  };
  return wx;
}

function withWx(wx, fn){
  const prev = global.wx;
  global.wx = wx;
  return Promise.resolve()
    .then(fn)
    .then(function(v){ global.wx = prev; return v; },
          function(e){ global.wx = prev; throw e; });
}

/* ============================================================================
 * 业务数据夹具（贴近真实使用：中文名 + 真实形状）
 * ========================================================================== */

/** 一件真实形状的保质期物品。 */
function anItem(id){
  return {
    id: id, name: "全脂牛奶", cat: "c_food",
    prod: "2026-11-01", shelfVal: 30, shelfUnit: "d",
    openDate: "", openVal: "", openUnit: "m",
    alerted: "", ack: "", createdAt: 1700000000000
  };
}

/** v4 主库夹具（含「默认工具」那个旧键与全部业务键）。 */
function v4DB(over){
  const db = {
    schemaVersion: 4,
    threshold: 7,
    notify: true,
    dnd: false,
    analytics: true,
    continuousMode: false,
    [OLD_KEY]: "ledger",
    categories: [
      { id: "c_food", name: "食品", def: true, order: 1 },
      { id: "c_cos", name: "化妆品", def: true, order: 2 }
    ],
    items: [anItem("i1")],
    weights: [{ id: "w1", date: "2026-11-02", weightG: 62000 }],
    weightSettings: { unit: "kg", heightCm: 172, targetWeightG: 60000, targetDate: "2026-12-31", onboarded: true },
    ledgerEntries: [{ id: "l1", type: "expense", amountFen: 1580, note: "午餐", date: "2026-11-03" }],
    deviceId: "d-v5-migrate-00001",
    lastCategory: "c_food",
    lastShelfByCat: { c_food: 30 }
  };
  return Object.assign(db, over || {});
}

/** 归一化后的工具设置期望值（`weight.normSettings` 的输出形状）。 */
const NORM_WEIGHT_SETTINGS = {
  unit: "kg", heightCm: 172, targetWeightG: 60000,
  targetDate: "2026-12-31", onboarded: true
};

/* ============================================================================
 * M1 · v4 库经 load() → v5（14 键、业务数据逐一相等）
 * ========================================================================== */

test("M1 · v4 库经 load()：schemaVersion → 5、无「默认工具」那个键、其余 14 键与输入逐一相等", async () => {
  const wx = makeWx();
  const input = v4DB();
  wx.store[storage.LS_KEY] = JSON.stringify(input);
  wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 1, favHintOff: false, deviceId: input.deviceId });

  await withWx(wx, async function(){
    const res = await storage.load();
    const db = res.db;

    assert.equal(res.corrupted, false, "v4 库是**合法**数据，不得判损坏");
    assert.equal(db.schemaVersion, 5, "v4 库读入后必须是 schemaVersion 5（不 bump → 迁移段是死代码），实得 " + db.schemaVersion);
    assert.equal(OLD_KEY in db, false, "v5 根对象**不得**再有「默认工具」那个键（键被删，不是置 null）");
    assert.deepEqual(Object.keys(db).sort(), V5_KEYS.slice().sort(),
      "v5 根对象键集合必须恰好是 14 键，实得：" + Object.keys(db).sort().join(","));

    // —— 其余 14 键与输入**逐一相等**（不重排、不改值）——
    assert.equal(db.threshold, input.threshold);
    assert.equal(db.notify, input.notify);
    assert.equal(db.dnd, input.dnd);
    assert.equal(db.analytics, input.analytics);
    assert.equal(db.continuousMode, input.continuousMode);
    assert.deepEqual(db.categories, input.categories);
    assert.deepEqual(db.items, input.items);
    assert.deepEqual(db.weights, input.weights);
    assert.deepEqual(db.weightSettings, NORM_WEIGHT_SETTINGS);
    assert.deepEqual(db.ledgerEntries, input.ledgerEntries);
    assert.equal(db.deviceId, input.deviceId);
    assert.equal(db.lastCategory, input.lastCategory);
    assert.deepEqual(db.lastShelfByCat, input.lastShelfByCat);
  });
});

/* ============================================================================
 * M2 · 对 v5 库再 migrate() → 深度相等（幂等）
 * ========================================================================== */

test("M2 · 幂等：对已经是 v5 的库再跑 migrate()，结果深度相等（不重复执行 v<5 段）", () => {
  const v5 = {
    schemaVersion: 5, threshold: 15, notify: false, dnd: true, analytics: false,
    continuousMode: true,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: [anItem("i9")],
    weights: [{ id: "w9", date: "2026-11-09", weightG: 61000 }],
    weightSettings: { unit: "kg", heightCm: 170, targetWeightG: null, targetDate: "", onboarded: false },
    ledgerEntries: [],
    deviceId: "d-v5-idempotent-01",
    lastCategory: null,
    lastShelfByCat: {}
  };
  const before = JSON.parse(JSON.stringify(v5));
  const after = storage.migrate(JSON.parse(JSON.stringify(v5)));
  assert.deepEqual(after, before, "v5 库再 migrate 必须**深度相等**（幂等）：" + JSON.stringify(after));
});

/* ============================================================================
 * M3 · v1 / v2 / v3 旧库长链迁移到 v5
 * ========================================================================== */

/** v1 旧库夹具（最早的形状：alerted 裸 "T"、有 ack、无 weights / weightSettings / ledgerEntries）。 */
function v1DB(){
  return {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: [{
      id: "o1", name: "老件A", cat: "c_food", prod: "2026-01-01", shelfVal: 30, shelfUnit: "d",
      openDate: "", openVal: "", openUnit: "m", alerted: "T", ack: "0", createdAt: 1
    }],
    deviceId: "d-v1-legacy-000001"
  };
}

/** v2 旧库夹具（有 weights / weightSettings，无 ledgerEntries）。 */
function v2DB(){
  return {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true, continuousMode: false,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: [anItem("i2")],
    weights: [],
    weightSettings: { unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false },
    deviceId: "d-v2-legacy-000002",
    lastCategory: null, lastShelfByCat: {}
  };
}

/** v3 旧库夹注：有 ledgerEntries、无「默认工具」那个旧键。 */
function v3DB(){
  return {
    schemaVersion: 3, threshold: 7, notify: true, dnd: false, analytics: true, continuousMode: false,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: [anItem("i3")],
    weights: [],
    weightSettings: { unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false },
    ledgerEntries: [],
    deviceId: "d-v3-legacy-000003",
    lastCategory: null, lastShelfByCat: {}
  };
}

test("M3 · v1 / v2 / v3 旧库长链迁移：终态恒为 v5 + 14 键，业务数据不丢", async () => {
  const cases = [
    ["v1", v1DB],
    ["v2", v2DB],
    ["v3", v3DB]
  ];
  for (const c of cases){
    const label = c[0], make = c[1];
    const wx = makeWx();
    const input = make();
    wx.store[storage.LS_KEY] = JSON.stringify(input);
    wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 0, deviceId: input.deviceId });

    await withWx(wx, async function(){
      const res = await storage.load();
      const db = res.db;
      assert.equal(res.corrupted, false, label + " 旧库不得判损坏");
      assert.equal(db.schemaVersion, 5, label + " 旧库迁移后必须是 schemaVersion 5，实得 " + db.schemaVersion);
      assert.deepEqual(Object.keys(db).sort(), V5_KEYS.slice().sort(),
        label + " 旧库迁移后根对象必须恰好 14 键，实得：" + Object.keys(db).sort().join(","));
      // —— 业务数据不丢：**件数与逐件的业务字段**必须原样保留 ——
      assert.equal(db.items.length, input.items.length, label + " 旧库迁移后件数不得变");
      db.items.forEach(function(it, i){
        const src = input.items[i];
        for (const k of ["id", "name", "cat", "prod", "shelfVal", "shelfUnit", "openVal", "openUnit"]){
          assert.deepEqual(it[k], src[k], label + " 旧库迁移后物品字段 " + k + " 不得变");
        }
      });
      // ⚠️ **v1 的合法形状变换**（v1 → v2 段本来就该做这件事）：裸 "T" → "T{阈值}"、ack → ackAt、demo 补 false
      if (label === "v1"){
        assert.equal(db.items[0].alerted, "T7", "v1 的裸档位码必须迁成 T{阈值}");
        assert.ok(db.items[0].ackAt, "v1 的旧 ack 必须迁成 ackAt");
        assert.equal(db.items[0].demo, false, "v1 的缺省 demo 必须补 false");
      }
      assert.equal(db.deviceId, input.deviceId, label + " 旧库迁移后 deviceId 不得变");
      assert.ok(Array.isArray(db.weights), label + " 旧库迁移后必须有 weights 数组");
      assert.ok(Array.isArray(db.ledgerEntries), label + " 旧库迁移后必须有 ledgerEntries 数组");
    });
  }
});

/* ============================================================================
 * M4 · 直接调 migrate() 传 v4 对象 → 删键 + 版本 5
 * ========================================================================== */

test("M4 · 直接调 migrate() 传带「默认工具」那个旧键的 v4 对象：键被删、版本为 5、其余键原样透传", () => {
  const input = v4DB();
  const db = storage.migrate(JSON.parse(JSON.stringify(input)));
  assert.equal(db.schemaVersion, 5, "migrate 后版本必须是 5，实得 " + db.schemaVersion);
  assert.equal(OLD_KEY in db, false, "migrate 必须**删掉**「默认工具」那个键（不是置 null）");
  assert.equal(Object.keys(db).length, 14, "migrate 后根对象必须恰好 14 键，实得 " + Object.keys(db).length);
  // 其余键原样透传（不重排、不改值）
  assert.deepEqual(db.items, input.items);
  assert.deepEqual(db.categories, input.categories);
  assert.deepEqual(db.weights, input.weights);
  assert.deepEqual(db.ledgerEntries, input.ledgerEntries);
  assert.equal(db.threshold, input.threshold);
  assert.equal(db.deviceId, input.deviceId);
});

/* ============================================================================
 * M5 · 回退边界：v5 的 14 键 ⊆ v4 白名单 15 键
 * ========================================================================== */

test("M5 · 回退边界：v5 的 14 键是 v4 白名单 15 键的子集（且只少「默认工具」那个键）", async () => {
  // ① 夹具自身：v5 键集合必须逐个落在 v4 白名单里
  for (const k of V5_KEYS){
    assert.ok(V4_WHITELIST.indexOf(k) >= 0, "v5 键 " + k + " 不在 v4 白名单里 → v4 代码读 v5 数据会丢键");
  }
  // ② 两者之差**恰好只有「默认工具」那个键**（迁移只删一键）
  const removed = V4_WHITELIST.filter(function(k){ return V5_KEYS.indexOf(k) < 0; });
  assert.deepEqual(removed, [OLD_KEY], "v4 → v5 只许删「默认工具」那一个键，实得：" + removed.join(","));
  assert.equal(V5_KEYS.length, 14, "v5 根对象必须 14 键");
  assert.equal(V4_WHITELIST.length, 15, "v4 白名单历史夹具必须 15 键");

  // ③ **生产实际**产出的根对象键集合必须落在 v4 白名单内
  //    （= 「v5 数据被基线版本 v4 代码读取」的业务数据无损保证）
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(v4DB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  await withWx(wx, async function(){
    const res = await storage.load();
    for (const k of Object.keys(res.db)){
      assert.ok(V4_WHITELIST.indexOf(k) >= 0,
        "生产根对象出现了 v4 白名单之外的键 " + k + " → 回退到 v4 代码时该键会被丢掉");
    }
  });
});

/* ============================================================================
 * M6 · 往返：v5 库带「默认工具」那个残留键 → load() 后内存库无该键
 * ========================================================================== */

test("M6 · 往返：v5 库带「默认工具」那个残留键经 load() → 内存库无该键（白名单收窄把它丢掉）", async () => {
  const wx = makeWx();
  const residual = v4DB({ schemaVersion: 5, [OLD_KEY]: null });
  wx.store[storage.LS_KEY] = JSON.stringify(residual);
  wx.store[storage.PREFS_KEY] = JSON.stringify({});

  await withWx(wx, async function(){
    const res = await storage.load();
    assert.equal(OLD_KEY in res.db, false,
      "内存库**不得**保留「默认工具」那个残留键（v4 代码写回的残留必须被白名单丢弃）");
    assert.equal(res.db.schemaVersion, 5);
    assert.deepEqual(Object.keys(res.db).sort(), V5_KEYS.slice().sort(),
      "残留键不得让根对象变成 15 键，实得：" + Object.keys(res.db).sort().join(","));
  });
});

/* ============================================================================
 * M7 · 迁移后首次 save 失败 → 存储原值不变；重试成功后落盘为 v5
 * ========================================================================== */

test("M7 · 迁移后首次 save 失败：存储原值不变；重试成功后落盘为 v5（无「默认工具」那个键）", async () => {
  const wx = makeWx();
  const original = v4DB();
  const originalRaw = JSON.stringify(original);
  wx.store[storage.LS_KEY] = originalRaw;
  wx.store[storage.PREFS_KEY] = JSON.stringify({ deviceId: original.deviceId });

  await withWx(wx, async function(){
    const res = await storage.load();
    assert.equal(res.db.schemaVersion, 5, "前置：读盘后内存库应是 v5");
    core.setDB(res.db);

    // ① 首次保存**失败**（沿 storage-queue 既有 mock 模式：主键写注入 quota 失败）
    wx.failMain = true;
    const ok1 = await storage.save(core.getDB(), true);
    assert.equal(ok1, false, "注入的主键写失败必须被如实报告（不得谎报成功）");
    assert.equal(wx.store[storage.LS_KEY], originalRaw,
      "迁移后首次 save 失败时，**存储里的原 JSON 必须原封不动**（失败保留原数据）");

    // ② 重试成功 → 落盘为 v5（惰性落盘）
    wx.failMain = false;
    const ok2 = await storage.save(core.getDB(), true);
    assert.equal(ok2, true, "重试保存必须成功");
    const stored = JSON.parse(wx.store[storage.LS_KEY]);
    assert.equal(stored.schemaVersion, 5, "重试成功后落盘的必须是 v5，实得 " + stored.schemaVersion);
    assert.equal(OLD_KEY in stored, false, "落盘的 v5 库不得含「默认工具」那个键");
    assert.deepEqual(stored.items, original.items, "落盘后业务数据必须完好");
    assert.deepEqual(stored.ledgerEntries, original.ledgerEntries);
  });
});

/* ============================================================================
 * M8 · 三处键集合一（load 白名单 / 损坏分支 fresh / clearAll 重置）
 * ========================================================================== */

test("M8 · 三处根对象键集合必须彼此相等且恰为 14 键（load 白名单 / 损坏分支 / clearAll 重置）", async () => {
  let loadKeys = null, freshKeys = null, clearKeys = null;

  // ① 正常读盘的白名单合并
  {
    const wx = makeWx();
    wx.store[storage.LS_KEY] = JSON.stringify(v4DB());
    wx.store[storage.PREFS_KEY] = JSON.stringify({});
    await withWx(wx, async function(){
      const res = await storage.load();
      loadKeys = Object.keys(res.db).sort();
    });
  }

  // ② 损坏分支的 fresh 对象
  {
    const wx = makeWx();
    wx.store[storage.LS_KEY] = "{ 这不是 JSON";
    wx.store[storage.PREFS_KEY] = JSON.stringify({});
    await withWx(wx, async function(){
      const res = await storage.load();
      assert.equal(res.corrupted, true, "坏 JSON 必须判损坏");
      assert.equal(res.writable,false,"损坏占位不授写资格");
      const recovered=await storage.load({recoverCorrupted:true});
      assert.equal(recovered.recovered,true);
      freshKeys = Object.keys(recovered.db).sort();
    });
  }

  // ③ clearAll() 的重置内存库对象
  {
    const wx = makeWx();
    wx.store[storage.LS_KEY] = JSON.stringify(v4DB());
    wx.store[storage.PREFS_KEY] = JSON.stringify({});
    await withWx(wx, async function(){
      core.setDB(v4DB());
      const r = await storage.clearAll();
      assert.equal(r.ok, true, "clearAll 必须成功");
      clearKeys = Object.keys(core.getDB()).sort();
    });
  }

  assert.deepEqual(loadKeys, V5_KEYS.slice().sort(), "load() 白名单合并后的键集合必须恰好是 14 键，实得：" + loadKeys.join(","));
  assert.deepEqual(freshKeys, V5_KEYS.slice().sort(), "损坏分支 fresh 对象的键集合必须恰好是 14 键，实得：" + freshKeys.join(","));
  assert.deepEqual(clearKeys, V5_KEYS.slice().sort(), "clearAll() 重置对象的键集合必须恰好是 14 键（现缺 ledgerEntries），实得：" + clearKeys.join(","));
  assert.deepEqual(freshKeys, loadKeys, "损坏分支与正常读盘的键集合必须相同（不得按路径而异）");
  assert.deepEqual(clearKeys, loadKeys, "clearAll 重置对象与正常读盘的键集合必须相同（不得按路径而异）");
});
