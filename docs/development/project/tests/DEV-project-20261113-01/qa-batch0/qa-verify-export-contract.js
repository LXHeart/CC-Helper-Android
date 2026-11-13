/**
 * TC-project-107 ~ 111 · QA 独立验证脚本（DEV-project-20261113-01 批0）
 * ============================================================================
 * exportBackup 契约行为（黑盒，data-model §2.3 / §3 · expiry F-07-AC-12/13 ·
 * todo F-07-AC-03/05/08/13 存储侧）+ clearAll 待办编排（IF-project-03）。
 *
 * 期望值来源：需求/数据模型手写（todo 信封 {version, tasks, updatedAt}、
 * 错误态失败退出、failures 如实列出），不调用被测函数生成 expected。
 *
 *   TC-project-107 · 成功路径：12 键 JSON 可解析、todo 恰 3 键与存储同构、
 *                    不含密钥字段且不读取密钥键。
 *   TC-project-108 · 待办损坏态：ok:false、reason:"todoReadFailed"、json:null、
 *                    todoState:"corrupted"（版本不认识 → "badVersion" 同路径）。
 *   TC-project-109 · 合法空态：ok:true、todoState:"empty"、todo.tasks 为空数组。
 *   TC-project-110 · clearAll 全量清空：主库/prefs/损坏副本/密钥/待办键全删、
 *                    内存重置为恰 14 键、ok:true。
 *   TC-project-111 · clearAll 待办键删除失败：failures 含待办键、ok:false、
 *                    mainDeleted:true（不得谎报清空完成）。
 */
"use strict";
const assert = require("node:assert/strict");

const V5_DIR = "/tmp/qa-batch0-917e43f";
const storage = require(V5_DIR + "/miniprogram/utils/storage.js");
const core = require(V5_DIR + "/miniprogram/utils/core.js");
const ai = require(V5_DIR + "/miniprogram/utils/ai.js");

const LS_KEY = storage.LS_KEY;
const PREFS_KEY = storage.PREFS_KEY;
const CORRUPTED_KEY = storage.CORRUPTED_KEY;
const TODO_KEY = "shelf-life-manager-v1_todo";

const results = [];
function record(tc, name, ok, detail){
  results.push({ tc, name, ok, detail });
  console.log((ok ? "PASS" : "FAIL") + "\t" + tc + "\t" + name + (detail ? "\t" + detail : ""));
}

function makeWx(opts){
  const o = opts || {};
  const store = new Map();
  const calls = { set: [], remove: [], readKeys: [] };
  return {
    __store: store, __calls: calls,
    getStorage(arg){
      calls.readKeys.push(arg.key);
      if (!store.has(arg.key)){ if (arg.fail) arg.fail({ errMsg: "getStorage:fail data not found" }); return; }
      if (arg.success) arg.success({ data: store.get(arg.key) });
    },
    getStorageSync(key){ return store.has(key) ? store.get(key) : ""; },
    setStorage(arg){ calls.set.push(arg.key); store.set(arg.key, arg.data); if (arg.success) arg.success({}); },
    setStorageSync(key, data){ store.set(key, data); },
    removeStorage(arg){
      if (o.failRemoveKey === arg.key){
        calls.remove.push(arg.key + "(FAIL)");
        if (arg.fail) arg.fail({ errMsg: "removeStorage:fail mock" });
        return;
      }
      calls.remove.push(arg.key); store.delete(arg.key); if (arg.success) arg.success({});
    },
    removeStorageSync(key){ store.delete(key); },
    showToast(arg){ calls.toast = arg; }
  };
}

/** v5 最小合法主库（14 键；items 等 4 个业务键带内容）。 */
function v5MainDB(){
  return {
    schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: false,
    continuousMode: true,
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
    items: [{ id: "i_1", name: "纯牛奶", cat: "c_food", prod: "2026-11-01",
      shelfVal: 30, shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
      directExpiry: "", note: "", createdAt: 1763059200000 }],
    weights: [{ id: "w_1", weightG: 72400, unit: "kg", date: "2026-11-10", note: "",
      source: "manual", edited: false, rawText: "", createdAt: 1762713600000 }],
    weightSettings: { unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false },
    ledgerEntries: [{ id: "l_1", type: "expense", amountFen: 1580, categoryId: "food",
      date: "2026-11-10", note: "午餐", source: "manual", edited: false, rawText: "", createdAt: 1762713600000 }],
    deviceId: "d-abcdef01", lastCategory: null, lastShelfByCat: {}
  };
}

/** 3 条待办（生产落盘形状：repeat 空串=无重复、rawText 仅非空字符串）。 */
function todoEnvelope(){
  return {
    version: 1,
    tasks: [
      { id: "t_1", title: "交周报", note: "", dueISO: "2026-11-20", repeat: "weekly",
        done: false, doneAt: null, createdAt: "2026-11-10T08:12:33.000Z",
        source: "voice", rawText: "每周五交周报" },
      { id: "t_2", title: "取快递", note: "", dueISO: "", repeat: "",
        done: true, doneAt: "2026-11-12T10:00:00.000Z", createdAt: "2026-11-11T09:00:00.000Z",
        source: "manual" },
      { id: "t_3", title: "续缴费", note: "水电费", dueISO: "2026-11-25", repeat: "monthly",
        done: false, doneAt: null, createdAt: "2026-11-12T09:00:00.000Z",
        source: "repeat" }
    ],
    updatedAt: 1763059200000
  };
}

const EXPECT_TOP12 = ["schemaVersion", "exportedAt", "threshold", "notify", "dnd", "analytics",
  "categories", "items", "weights", "weightSettings", "ledgerEntries", "todo"];

async function main(){
  /* ---- TC-107：成功路径 ---- */
  try{
    const wx = makeWx();
    globalThis.wx = wx;
    const db = v5MainDB();
    const secret = "sk-secret-aigroup-9f8e7d6c";
    wx.__store.set(LS_KEY, JSON.stringify(db));
    wx.__store.set(ai.KEY_STORAGE, secret);   // 密钥真实存在本机
    wx.__store.set(TODO_KEY, JSON.stringify(todoEnvelope()));
    core.setDB(db);                            // app.js:50-52 真实接线
    const r = await storage.exportBackup(1791113600000);
    assert.strictEqual(r.ok, true, "应成功");
    assert.strictEqual(r.reason, "", "成功时 reason 应为空串");
    assert.strictEqual(r.todoState, "ok");
    const payload = JSON.parse(r.json);
    assert.deepStrictEqual(Object.keys(payload).sort(), EXPECT_TOP12.slice().sort(), "应恰 12 键");
    assert.deepStrictEqual(Object.keys(payload.todo).sort(), ["tasks", "updatedAt", "version"],
      "todo 应恰 3 键（version/tasks/updatedAt）");
    assert.strictEqual(payload.todo.version, 1);
    assert.strictEqual(payload.todo.updatedAt, 1763059200000, "updatedAt 取存储原值");
    assert.strictEqual(payload.todo.tasks.length, 3);
    const expTasks = todoEnvelope().tasks;    // 期望 = 手写同构字面量
    assert.deepStrictEqual(payload.todo.tasks, expTasks, "tasks 与存储同构");
    assert.strictEqual(payload.exportedAt, new Date(1791113600000).toISOString(),
      "顶层 exportedAt = 导出时刻");
    assert.strictEqual(payload.items.length, 1);
    assert.strictEqual(payload.ledgerEntries.length, 1);
    assert.strictEqual(payload.weights.length, 1);
    assert.ok(!r.json.includes("aiKey") && !r.json.includes("apiKey") && !r.json.includes(secret),
      "JSON 全文不含密钥字段与密钥值");
    assert.ok(!wx.__calls.readKeys.includes(ai.KEY_STORAGE), "exportBackup 不得读取密钥键");
    record("TC-project-107", "exportBackup 成功路径：12 键 + todo 3 键同构 + 密钥零泄漏", true);
  }catch(e){
    record("TC-project-107", "exportBackup 成功路径：12 键 + todo 3 键同构 + 密钥零泄漏", false, e.message);
  }

  /* ---- TC-108：损坏态 / 版本不认识 ---- */
  try{
    const wx = makeWx();
    globalThis.wx = wx;
    const db = v5MainDB();
    wx.__store.set(LS_KEY, JSON.stringify(db));
    wx.__store.set(TODO_KEY, "{broken json!!");
    core.setDB(db);
    const r1 = await storage.exportBackup(1791113600000);
    assert.deepStrictEqual(
      { ok: r1.ok, reason: r1.reason, json: r1.json, todoState: r1.todoState },
      { ok: false, reason: "todoReadFailed", json: null, todoState: "corrupted" },
      "损坏态契约");
    // 版本不认识 → 同一失败路径（形状变了不猜）
    const wx2 = makeWx();
    globalThis.wx = wx2;
    wx2.__store.set(LS_KEY, JSON.stringify(db));
    wx2.__store.set(TODO_KEY, JSON.stringify({ version: 999, tasks: [], updatedAt: 1 }));
    core.setDB(db);
    const r2 = await storage.exportBackup(1791113600000);
    assert.strictEqual(r2.ok, false);
    assert.strictEqual(r2.reason, "todoReadFailed");
    assert.strictEqual(r2.json, null);
    assert.strictEqual(r2.todoState, "badVersion");
    record("TC-project-108", "待办损坏/版本不认识 → todoReadFailed 失败退出，不给 json", true);
  }catch(e){
    record("TC-project-108", "待办损坏/版本不认识 → todoReadFailed 失败退出，不给 json", false, e.message);
  }

  /* ---- TC-109：合法空态 ---- */
  try{
    const wx = makeWx();
    globalThis.wx = wx;
    const db = v5MainDB();
    wx.__store.set(LS_KEY, JSON.stringify(db));
    // 不放 TODO_KEY（本机没有待办）
    core.setDB(db);
    const r = await storage.exportBackup(1791113600000);
    assert.strictEqual(r.ok, true, "合法空态是正常态，应成功");
    assert.strictEqual(r.todoState, "empty");
    const payload = JSON.parse(r.json);
    assert.deepStrictEqual(Object.keys(payload.todo).sort(), ["tasks", "updatedAt", "version"]);
    assert.deepStrictEqual(payload.todo.tasks, [], "空态导出空 tasks");
    assert.strictEqual(payload.todo.updatedAt, 0, "空态 updatedAt = 0（无更新时间）");
    assert.strictEqual(payload.todo.version, 1);
    record("TC-project-109", "待办合法空态 → 成功导出空 tasks，todoState=empty", true);
  }catch(e){
    record("TC-project-109", "待办合法空态 → 成功导出空 tasks，todoState=empty", false, e.message);
  }

  /* ---- TC-110：clearAll 全量清空（含待办键） ---- */
  try{
    const wx = makeWx();
    globalThis.wx = wx;
    wx.__store.set(LS_KEY, JSON.stringify(v5MainDB()));
    wx.__store.set(PREFS_KEY, JSON.stringify({ analytics: false, threshold: 7, deviceId: "d-abcdef01" }));
    wx.__store.set(CORRUPTED_KEY, "旧损坏副本原文");
    wx.__store.set(ai.KEY_STORAGE, "sk-secret-aigroup-9f8e7d6c");
    wx.__store.set(TODO_KEY, JSON.stringify(todoEnvelope()));
    const r = await storage.clearAll();
    assert.deepStrictEqual(
      { ok: r.ok, mainDeleted: r.mainDeleted, failures: r.failures },
      { ok: true, mainDeleted: true, failures: [] }, "全部键删除成功");
    const left = Array.from(wx.__store.keys());
    assert.deepStrictEqual(left.sort(), [], "存储应清空（含待办键与密钥键）");
    const dbNow = core.getDB();
    assert.strictEqual(dbNow.items.length, 0, "内存 items 归零");
    assert.strictEqual(dbNow.ledgerEntries.length, 0, "内存 ledgerEntries 归零");
    assert.strictEqual(dbNow.weights.length, 0, "内存 weights 归零");
    assert.strictEqual(Object.keys(dbNow).length, 14, "重置对象应恰 14 键");
    assert.strictEqual("defaultTool" in dbNow, false, "重置对象无 defaultTool");
    assert.ok(dbNow.deviceId, "deviceId 保留");
    record("TC-project-110", "clearAll：主库+prefs+损坏副本+密钥+待办键全清，内存重置 14 键", true);
  }catch(e){
    record("TC-project-110", "clearAll：主库+prefs+损坏副本+密钥+待办键全清，内存重置 14 键", false, e.message);
  }

  /* ---- TC-111：clearAll 待办键删除失败 ---- */
  try{
    const wx = makeWx({ failRemoveKey: TODO_KEY });
    globalThis.wx = wx;
    wx.__store.set(LS_KEY, JSON.stringify(v5MainDB()));
    wx.__store.set(TODO_KEY, JSON.stringify(todoEnvelope()));
    const r = await storage.clearAll();
    assert.strictEqual(r.mainDeleted, true, "主键应已删除");
    assert.strictEqual(r.ok, false, "待办键删不掉 → ok 必须为假");
    assert.ok(r.failures.includes(TODO_KEY), "failures 应如实列出待办键");
    assert.ok(wx.__store.has(TODO_KEY), "待办键仍在（未谎报清除）");
    assert.ok(!wx.__store.has(LS_KEY), "主键已删");
    record("TC-project-111", "clearAll 待办键删除失败：failures 含待办键、ok=false", true);
  }catch(e){
    record("TC-project-111", "clearAll 待办键删除失败：failures 含待办键、ok=false", false, e.message);
  }

  const fails = results.filter(r => !r.ok);
  console.log("\n==== SUMMARY: " + (results.length - fails.length) + "/" + results.length + " PASS ====");
  if (fails.length){
    process.exitCode = 1;
    for (const f of fails) console.error("FAILED: " + f.tc + " " + f.name + " :: " + f.detail);
  }
}

main().catch(e => { console.error("SCRIPT-ERROR:", e && e.stack || e); process.exitCode = 2; });
