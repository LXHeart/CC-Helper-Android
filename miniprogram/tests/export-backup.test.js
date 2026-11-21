/**
 * L1 单测 · App 组合备份 + 全量清空编排 + 待办信封（data-model.md §5.3 · M9~M11）
 * ============================================================================
 * 覆盖三件事（全部是**存储侧**能力，页面接线归 T-project-004 / T-todo-001）：
 *
 * ① **M9 · 组合备份 `storage.exportBackup(now)`**（IF-project-01 / D-167）：
 *    - 输出 = `core.exportPayload()` 的 11 键 + 顶层 `todo` = **12 键**；
 *    - `todo` 值与**待办存储信封同构**（`version` / `tasks` / `updatedAt`），
 *      `updatedAt` 取**存储原值**（数据最后更新时间），不是导出时刻；
 *    - **不含**识别密钥、不含任何其他工具的私有字段。
 *
 * ② **M10 · 待办读盘两态**（IF-project-01）：
 *    - **错误态**（损坏 / 版本不认识）→ **备份失败退出**，
 *      **不得**以空数组冒充完整备份（那会让用户以为「备份里没有待办」→ 静默丢数据）；
 *    - **合法空态**（本机没有待办）→ 备份成功，`tasks` 为空数组。
 *
 * ③ **M11 · 全量清空 `storage.clearAll()`**（IF-project-03）：
 *    - 含待办数据时全量清空 → **待办独立键也被清掉**（它不在主库根对象里，
 *      漏清 = 用户以为清干净了、设备上还留着待办 = 隐私承诺的漏洞）；
 *    - 待办键删除失败 → `failures` **如实**列出该项且 `ok` 为假（不得谎报全部清除）。
 *
 * ④ **待办信封语义**（IF-project-04 / ARCH-02 方案 a · D-214 已裁定）：
 *    - 独立导出 = `{version, updatedAt, exportedAt, tasks}`：
 *      `updatedAt` = **数据更新时间**（存储原值），`exportedAt` = **导出时刻**；
 *    - 组合备份的 `todo` 键 = **同一构造函数**的产物（少一个 `exportedAt`，
 *      因为组合备份的顶层 `exportedAt` 已经承载导出时刻）。
 *
 * ⚠️ **先红后绿**（data-model.md §5.3 的强制顺序）：M9 / M10 / M11 在基线代码上**必须红**
 *   （`exportBackup` 尚不存在 / `clearAll` 不清待办键）；
 *   证据见 `docs/development/project/tests/DEV-project-20261113-01/`。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const storage = require("../utils/storage.js");
const core = require("../utils/core.js");
const todo = require("../utils/todo.js");
const todoStore = require("../utils/todo-store.js");

/* ============================================================================
 * wx 桩（与真机同口径：键不存在 → getStorage **fail**；删除可注入失败）
 * ========================================================================== */

function makeWx(opts){
  const o = opts || {};
  const store = {};
  const calls = { removes: [], warns: [] };
  return {
    store: store,
    calls: calls,
    /** 注入「这个键删不掉」（M11 的失败分支用）。 */
    failRemoveKey: o.failRemoveKey || null,
    getStorage(arg){
      if (store[arg.key] === undefined){
        if (arg.fail) arg.fail({ errMsg: "getStorage:fail data not found" });
        return;
      }
      if (arg.success) arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){ arg.success({keys:Object.keys(store)}); },
    setStorage(arg){
      if (o.failKey && o.failKey === arg.key){
        if (arg.fail) arg.fail({ errMsg: "setStorage:fail" });
        return;
      }
      store[arg.key] = arg.data;
      if (arg.success) arg.success({});
    },
    setStorageSync(key, data){ store[key] = data; },
    removeStorage(arg){
      calls.removes.push(arg.key);
      // ⚠️ **与真机同口径**：键不存在 → fail（不是 success）。
      //   主键一定存在（测试自己塞进去）；附属键可能不存在 → 走 fail。
      const missing = store[arg.key] === undefined;
      if (o.failRemoveKey && arg.key === o.failRemoveKey){
        if (arg.fail) arg.fail({ errMsg: "removeStorage:fail" });
        return;
      }
      if (missing){
        if (arg.fail) arg.fail({ errMsg: "removeStorage:fail data not found" });
        return;
      }
      delete store[arg.key];
      if (arg.success) arg.success({});
    },
    showToast(){},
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

/* ============================================================================
 * 夹具
 * ========================================================================== */

/** L1 主库（v5 形状，14 键）。 */
function baseDB(items){
  return {
    schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: items || [],
    weights: [],
    weightSettings: { unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false },
    ledgerEntries: [],
    deviceId: "d-backup-00000001",
    lastCategory: null, lastShelfByCat: {}
  };
}

/** 一条合法待办（字段与 `utils/todo.js` 的模型一致）。 */
function oneTask(id){
  return todo.makeTask({ id: id, title: "交周报", dueISO: "2026-10-26", now: 0 });
}

/** 待办存储信封（**生产形**：`version` / `tasks` / `updatedAt` · 键名冻结）。 */
function todoEnvelope(tasks, updatedAt){
  return { version: 1, tasks: tasks, updatedAt: updatedAt };
}

/** 组合备份的 12 个键（L1 的 11 键 + `todo`）。 */
const BACKUP_KEYS = [
  "schemaVersion", "exportedAt", "threshold", "notify", "dnd", "analytics",
  "categories", "items", "weights", "weightSettings", "ledgerEntries", "todo"
].sort();

/* ============================================================================
 * M9 · 组合备份：12 键 + `todo` 与存储信封同构
 * ========================================================================== */

test("M9 · exportBackup：输出恰 12 键（L1 的 11 键 + todo），todo 与待办存储信封同构、不含密钥", async () => {
  const wx = makeWx();
  const updatedAt = 1700000000000;
  const tasks = [oneTask("t1"), oneTask("t2"), oneTask("t3")];
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB([{ id: "i1", name: "牛奶", cat: "c_food" }]));
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  wx.store[todoStore.TODO_KEY] = todoEnvelope(tasks, updatedAt);

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB([{ id: "i1", name: "牛奶", cat: "c_food" }]));
    const res = await storage.exportBackup(1767225600000);

    assert.equal(res.ok, true, "备份必须成功（待办读盘正常）");
    assert.equal(res.reason, "");
    assert.equal(typeof res.json, "string", "备份必须给出 JSON 文本（页面拿去写剪贴板）");

    const parsed = JSON.parse(res.json);
    assert.equal(Object.keys(parsed).length, 12, "组合备份必须恰 12 键，实得 " + Object.keys(parsed).length);
    assert.deepEqual(Object.keys(parsed).sort(), BACKUP_KEYS, "组合备份键集合不符");

    // —— `todo` 值与**待办存储信封同构**（`version` / `tasks` / `updatedAt`）——
    assert.deepEqual(Object.keys(parsed.todo).sort(), ["tasks", "updatedAt", "version"],
      "todo 键必须与存储信封同构（version / tasks / updatedAt），实得：" + Object.keys(parsed.todo).sort().join(","));
    assert.equal(parsed.todo.version, 1, "todo.version 必须是结构版本 1");
    assert.equal(parsed.todo.tasks.length, 3, "todo.tasks 必须是本机的 3 条待办");
    assert.equal(parsed.todo.updatedAt, updatedAt,
      "todo.updatedAt 必须取**存储原值**（数据最后更新时间），不是导出时刻，实得 " + parsed.todo.updatedAt);

    // —— L1 的 11 键原样带出（业务数据必须完整）——
    assert.equal(parsed.schemaVersion, 5);
    assert.equal(parsed.items.length, 1);
    assert.equal(parsed.items[0].name, "牛奶");

    // —— 顶层 `exportedAt` = 导出时刻（**唯一**承载导出时刻的地方）——
    assert.equal(parsed.exportedAt, new Date(1767225600000).toISOString(),
      "顶层 exportedAt 必须是导出时刻，实得 " + parsed.exportedAt);

    // —— 不含识别密钥 / 其他工具的私有字段 ——
    const s = res.json;
    assert.equal(s.indexOf("apiKey"), -1, "备份不得含识别密钥");
    assert.equal(s.indexOf("sk-"), -1, "备份不得含识别密钥");
    assert.equal("deviceId" in parsed, false, "设备标识不进导出（§2.3）");
  });
});

/* ============================================================================
 * M10 · 待办读盘两态：错误态失败退出 / 合法空态可导出空 tasks
 * ========================================================================== */

test("M10 · exportBackup：待办读盘**错误态**（损坏）→ 备份失败退出，不得以空数组冒充完整备份", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  wx.store[todoStore.TODO_KEY] = "{ 这不是合法 JSON";

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB());
    const res = await storage.exportBackup(1767225600000);
    assert.equal(res.ok, false, "待办读不出来时备份**必须失败**（不得假装成功）");
    assert.equal(res.json, null, "失败时**不得**给出 JSON（页面会把它写进剪贴板）");
    assert.equal(res.reason, "todoReadFailed", "失败原因码必须是 todoReadFailed（页面据此给提示）");
    assert.equal(res.todoState, todoStore.READ_CORRUPTED, "必须如实报出读盘状态");
  });
});

test("M10 · exportBackup：待办**版本不认识** → 同样失败退出（形状变了不猜）", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  wx.store[todoStore.TODO_KEY] = { version: 99, tasks: [oneTask("t1")], updatedAt: 1700000000000 };

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB());
    const res = await storage.exportBackup(1767225600000);
    assert.equal(res.ok, false, "版本不认识时备份**必须失败**");
    assert.equal(res.json, null);
    assert.equal(res.reason, "todoReadFailed");
    assert.equal(res.todoState, todoStore.READ_BAD_VERSION);
  });
});

test("M10 · exportBackup：待办**合法空态**（本机没有待办）→ 备份成功，tasks 为空数组", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  // ⚠️ **不塞待办键** → 读盘是合法空态（不是错误态）

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB());
    const res = await storage.exportBackup(1767225600000);
    assert.equal(res.ok, true, "合法空态**可以**备份（它是正常态，不是错误）");
    assert.equal(res.reason, "");
    assert.equal(res.todoState, todoStore.READ_EMPTY, "必须如实报出读盘状态");
    const parsed = JSON.parse(res.json);
    assert.equal(Object.keys(parsed).length, 12, "空态备份同样必须是 12 键");
    assert.deepEqual(parsed.todo.tasks, [], "合法空态导出空 tasks");
    assert.equal(typeof parsed.todo.updatedAt, "number", "空态也要有 updatedAt 字段（时间未知 = 0）");
    assert.equal(parsed.todo.version, 1);
  });
});

test("exportBackup：失效缓存不能替代真实读取；健康盘恢复，非法JSON读取结构化拒绝", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(null);
    const recovered = await storage.exportBackup(1767225600000);
    assert.equal(recovered.ok,true,"IF01 v3: actual healthy storage repairs stale cache");
    assert.equal(Object.keys(JSON.parse(recovered.json)).length,12);
    wx.store[storage.LS_KEY] = "{invalid json";
    const res = await storage.exportBackup(1767225600000);
    assert.equal(res.ok,false);
    assert.equal(res.json,null);
    assert.equal(res.reason,"mainReadFailed");
    assert.equal(wx.store[storage.LS_KEY],"{invalid json","read-only export must not reset corrupt source");
  });
});

/* ============================================================================
 * M11 · 全量清空：清待办独立键 + 失败如实报告
 * ========================================================================== */

test("M11 · clearAll：全量清空**必须连待办独立键一起清掉**（它不在主库根对象里）", async () => {
  const wx = makeWx();
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB([{ id: "i1", name: "牛奶", cat: "c_food" }]));
  wx.store[storage.PREFS_KEY] = JSON.stringify({ everAdded: 1 });
  wx.store[storage.CORRUPTED_KEY] = "{\"items\":[]}";
  wx.store[todoStore.TODO_KEY] = todoEnvelope([oneTask("t1")], 1700000000000);

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB([{ id: "i1", name: "牛奶", cat: "c_food" }]));
    const res = await storage.clearAll();

    assert.equal(res.ok, true, "全量清空必须成功");
    assert.equal(res.mainDeleted, true);
    assert.deepEqual(res.failures, []);
    assert.equal(wx.store[todoStore.TODO_KEY], undefined, "待办独立键必须被清掉（漏清 = 隐私承诺的漏洞）");
    assert.equal(wx.store[storage.LS_KEY], undefined, "主键必须被清掉");
    assert.equal(wx.store[storage.PREFS_KEY], undefined, "影子键必须被清掉");
    assert.equal(wx.store[storage.CORRUPTED_KEY], undefined, "损坏副本必须被清掉");
    // 清空后内存库是 v5 的 14 键（与 load() 的键集一致）
    assert.equal(Object.keys(core.getDB()).length, 14, "清空后根对象必须恒为 14 键");
  });
});

test("M11 · clearAll：待办键**删除失败** → failures 如实列出该项、ok 为假（不得谎报清空完成）", async () => {
  const wx = makeWx({ failRemoveKey: todoStore.TODO_KEY });
  wx.store[storage.LS_KEY] = JSON.stringify(baseDB());
  wx.store[storage.PREFS_KEY] = JSON.stringify({});
  wx.store[todoStore.TODO_KEY] = todoEnvelope([oneTask("t1")], 1700000000000);

  await withWx(wx, async function(){
    assert.equal((await storage.load()).writable,true);
    core.setDB(baseDB());
    const before=structuredClone(wx.store);
    const res = await storage.clearAll();

    assert.equal(res.ok, false, "有删除失败项时**不得**报成功");
    assert.equal(res.mainDeleted, false, "IF03v2 / D-221: restored main is not a partial success");
    assert.equal(res.status,"failed");
    assert.deepEqual(wx.store,before,"M11 now proves all original values restored, no journal remains");
    assert.deepEqual(res.failures, [todoStore.TODO_KEY],
      "failures 必须如实列出待办键，实得：" + JSON.stringify(res.failures));
    assert.equal(wx.store[todoStore.TODO_KEY] !== undefined, true, "待办键还在（删失败）");
  });
});

/* ============================================================================
 * 待办信封语义（IF-project-04 / ARCH-02 方案 a · D-214 已裁定）
 * ========================================================================== */

test("独立导出：updatedAt = **数据更新时间**（存储原值），exportedAt = **导出时刻**（两者各归其位）", () => {
  const tasks = [oneTask("t1")];
  const storedUpdatedAt = 1700000000000;   // 本机待办最后一次写入的时刻
  const exportedAt = 1767225600000;         // 导出动作发生的时刻
  const out = JSON.parse(todo.exportTasksJSON(tasks, { updatedAt: storedUpdatedAt, exportedAt: exportedAt }));

  assert.equal(out.version, 1);
  assert.equal(out.updatedAt, storedUpdatedAt, "updatedAt 必须是**数据更新时间**，不是导出时刻");
  assert.equal(out.exportedAt, exportedAt, "exportedAt 必须是导出时刻");
  assert.notEqual(out.updatedAt, out.exportedAt, "两个时间字段不得混为一谈");
  assert.equal(out.tasks.length, 1);
  assert.deepEqual(Object.keys(out).sort(), ["exportedAt", "tasks", "updatedAt", "version"],
    "独立导出信封必须恰 4 键，实得：" + Object.keys(out).sort().join(","));
});

test("信封构造是**同一份**（组合备份的 todo 与独立导出共用 `exportTasksPayload`）", () => {
  const tasks = [oneTask("t1")];
  const storedUpdatedAt = 1700000000000;
  const exportedAt = 1767225600000;

  // ① 独立导出 = 构造函数产物（+ exportedAt）
  const fromCtor = todo.exportTasksPayload(tasks, { updatedAt: storedUpdatedAt, exportedAt: exportedAt });
  const fromJson = JSON.parse(todo.exportTasksJSON(tasks, { updatedAt: storedUpdatedAt, exportedAt: exportedAt }));
  assert.deepEqual(fromJson, fromCtor, "独立导出必须就是信封构造函数的产物（页面层不许各拼一份）");

  // ② 组合备份的 todo = 同一构造函数（**少一个 exportedAt**：顶层已承载导出时刻）
  const backupTodo = todo.exportTasksPayload(tasks, { updatedAt: storedUpdatedAt });
  assert.deepEqual(Object.keys(backupTodo).sort(), ["tasks", "updatedAt", "version"],
    "组合备份的 todo 键集合必须与存储信封同构（不带 exportedAt）");
  assert.equal(backupTodo.updatedAt, storedUpdatedAt);
});
