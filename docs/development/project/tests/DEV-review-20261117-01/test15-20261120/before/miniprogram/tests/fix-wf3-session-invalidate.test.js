/**
 * L1 单测 · WF3 修复轮（R-1 / R-2）· 清空之后的会话态失效与清空口径
 * ============================================================================
 * **R-1（正确性审查 REVISE）**：清空成功后，**栈内表单草稿与识别临时态必须失效**
 *   - expiry F-07:141「全量清空……使**四模块**旧详情、**表单草稿**、识别临时结果和迟到回调失效」
 *     / F-07-AC-14「旧详情/草稿/回调不复活」；
 *   - ledger B5.6「清空账目只清 ledger 及其临时态」/ F-06:28「成功清空只清本模块记录
 *     **及账目表单/详情/识别临时态**」。
 *   ⚠️ 修复前只有**待办 ×5 页 + 瘦了么 ×6 页**实现了失效钩子 → **保质期新增页**、
 *     **记账记一笔页**、**记账采集页**是三个缺口。
 *
 * **R-2（正确性审查 REVISE）**：设置中心「清空待办」在**本机 0 条**时不得谎报失败
 *   （平台删不存在的键也走 fail → 界面弹「清空失败」而目标早已达成 · F-07-AC-07）。
 *   → ① `todoStore.clear()` **空库幂等成功**（与 `storage.removeKeyReliably` 同一口径）；
 *     ② 入口在 **0 条**时置灰 + 如实说明（与记账子页「账目为空 → 按钮禁用」同一口径）。
 *
 * ⚠️ **期望值一律独立手算**（不「跑一遍实现再抄它的输出」）。
 * ⚠️ **本文件全部走真实页面实例**（不是手搓的假页面）→ 断言的是**用户看得见的结果**。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const todoStore = require("../utils/todo-store.js");
const i18n = require("../i18n/index.js");
const helpers = require("./_page-helpers.js");

/* ------------------------------------------------------------------ 夹具 */

/** `ready` 同步兑现的 app 桩（**稳定实例** → 跨页交接值断言得到）。 */
function appStub(extra){
  const ready = { then(fn){ fn(); return ready; }, catch(){ return ready; } };
  const app = { globalData: Object.assign({ ready: ready }, extra || {}) };
  global.getApp = function(){ return app; };
  return app;
}

/** 只含记账所需字段的库。 */
function dbWith(entries){
  return {
    schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: false, deviceId: "d-test-00000001",
    categories: [], items: [], lastCategory: null, lastShelfByCat: {},
    weights: [], weightSettings: {}, ledgerEntries: entries || []
  };
}

/** 平台「删一个不存在的键也走 fail」的 wx 桩（R-2 的真实平台行为）。 */
function wxNotFound(){
  return {
    getStorage(arg){ if (arg.fail) arg.fail({ errMsg: "getStorage:fail data not found" }); },
    getStorageInfo(arg){ arg.success({keys:[]}); }, // IF05: only successful enumeration establishes absence
    setStorage(arg){ arg.success && arg.success({}); },
    removeStorage(arg){ if (arg.fail) arg.fail({ errMsg: "removeStorage:fail data not found" }); }
  };
}

/* ================================================================ R-1 · 保质期 */

test("R-1 · 全量清空 → **保质期新增页的表单草稿失效**（F-07:141 / F-07-AC-14）", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.resetModules(helpers.baseDB({ items: [] }));
    helpers.stubGetApp();
    const add = helpers.openAddPage(w, {});
    // —— 用户填了一半（**不保存** → 这就是「表单草稿」）——
    add.setData({ "form.name": "牛奶", "form.prod": "纯牛奶", "form.shelfVal": "6", "form.cat": "c_food" });
    add.setData({ fromVoice: { name: "voice" } });
    const v0 = add.formVersion;
    assert.equal(add.data.form.name, "牛奶", "前置条件：表单里确实有草稿");

    // —— 模拟设置中心「清空全部数据」成功后的失效链路（**逐页调同名方法**）——
    global.getCurrentPages = function(){ return [add]; };
    const st = helpers.loadPage("pages/settings/index.js");
    st.invalidateSessionState();

    assert.equal(add.data.form.name, "", "全量清空后保质期新增页的表单草稿还在（F-07-AC-14：旧草稿不复活）");
    assert.equal(add.data.form.shelfVal, "", "全量清空后保质期新增页的保质期草稿还在");
    assert.equal(add.data.form.cat, "", "全量清空后保质期新增页的分类选择还在");
    assert.deepEqual(add.data.fromVoice, {}, "全量清空后「来自语音」的标记还在");
    assert.ok(add.formVersion > v0, "全量清空后在飞的识别结果没有作废（F-07-AC-14：迟到回调不复活）");
  } finally { global.wx = prevWx; }
});

test("R-1 · 全量清空 → **编辑态的新增页不留旧 id**（保存不会去改一条不存在的记录）", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.resetModules(helpers.baseDB({
      items: [{ id: "i_1", name: "牛奶", cat: "c_food", prod: core.toISO(core.today()),
                shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", openUnit: "m",
                directExpiry: "", note: "", createdAt: 1, alerted: "", ackAt: null,
                handledAt: null, demo: false }]
    }));
    helpers.stubGetApp();
    const add = helpers.openAddPage(w, { id: "i_1" });
    assert.equal(add.data.editing, true, "前置条件：进的是编辑态");

    global.getCurrentPages = function(){ return [add]; };
    const st = helpers.loadPage("pages/settings/index.js");
    st.invalidateSessionState();

    assert.equal(add.editingId, "", "全量清空后编辑态还留着旧 id → 保存会「改一条不存在的记录」");
    assert.equal(add.data.editing, false, "全量清空后编辑态没退出");
    assert.equal(add.data.form.name, "", "全量清空后编辑态的表单值还在");
  } finally { global.wx = prevWx; }
});

test("R-1 附带 · 全量清空后 **编辑态的标题跟着回「添加」**（标题不许还写着「编辑」）", () => {
  const w = helpers.makeWxStub();
  const titles = [];
  w.setNavigationBarTitle = function(arg){ titles.push(arg.title); };
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.resetModules(helpers.baseDB({
      items: [{ id: "i_1", name: "牛奶", cat: "c_food", prod: core.toISO(core.today()),
                shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", openUnit: "m",
                directExpiry: "", note: "", createdAt: 1, alerted: "", ackAt: null,
                handledAt: null, demo: false }]
    }));
    helpers.stubGetApp();
    const add = helpers.openAddPage(w, { id: "i_1" });
    assert.equal(add.data.editing, true, "前置条件：进的是编辑态");

    global.getCurrentPages = function(){ return [add]; };
    const st = helpers.loadPage("pages/settings/index.js");
    st.invalidateSessionState();
    assert.equal(add.data.editing, false, "清空后本页已不是编辑态");

    // —— 回到本页（onShow）→ 标题必须跟着回「添加」——
    titles.length = 0;
    add.onShow();
    const L = i18n.ns("add");
    assert(titles.length > 0 && titles[titles.length - 1] === L.title,
      "回到本页后导航栏标题还是「编辑物品」：" + JSON.stringify(titles) + "（应回「" + L.title + "」）");
  } finally { global.wx = prevWx; }
});

/* ================================================================ R-1 · 记账 */

test("R-1 · 全量清空 → **记账「记一笔」的表单草稿失效**（ledger B5.6 / F-07-AC-14）", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    core.setDB(dbWith([]));
    const app = appStub();
    const add = helpers.loadPage("pages/ledger/add.js");
    add.onLoad({});
    add.setData({ "form.amount": "12.50", "form.categoryId": "c_food", "form.note": "午饭" });
    add.amountText = "12.50";
    // —— 采集页回填的**跨页交接值**（识别结果还没被读走）——
    app.globalData.ledgerVoiceFill = { amountFen: 1250 };

    global.getCurrentPages = function(){ return [add]; };
    const st = helpers.loadPage("pages/settings/index.js");
    st.invalidateSessionState();

    assert.equal(add.data.form.amount, "", "全量清空后记账表单的金额草稿还在");
    assert.equal(add.data.form.note, "", "全量清空后记账表单的备注草稿还在");
    assert.equal(add.data.canSave, false, "全量清空后记账表单仍可保存");
    assert.equal(app.globalData.ledgerVoiceFill, null,
      "全量清空后识别结果的跨页交接值还在 → 它会回填到空表单上（旧结果复活）");
  } finally { global.wx = prevWx; }
});

test("R-1 · 全量清空 → **记账采集页的识别临时态失效**（在飞识别 / 核对浮层 / 草稿）", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    core.setDB(dbWith([]));
    appStub();
    const cap = helpers.loadPage("pages/ledger/capture.js");
    cap.onLoad({ mode: "voice" });
    cap.amountDraft = "12.50";
    cap.amountFen = 1250;
    cap.noteDraft = "午饭";
    cap.categoryId = "c_food";
    cap.setData({ stage: "review", review: { amount: "12.50" }, recording: false });
    const v0 = cap.formVersion;

    global.getCurrentPages = function(){ return [cap]; };
    const st = helpers.loadPage("pages/settings/index.js");
    st.invalidateSessionState();

    assert.equal(cap.data.stage, "example", "全量清空后采集页还停在旧的核对态（旧结果复活）");
    assert.equal(cap.data.review, null, "全量清空后采集页的核对浮层还在");
    assert.equal(cap.amountDraft, "", "全量清空后采集页的金额草稿还在");
    assert.equal(cap.amountFen, 0, "全量清空后采集页的金额还在");
    assert.equal(cap.noteDraft, "", "全量清空后采集页的备注草稿还在");
    assert.ok(cap.formVersion > v0, "全量清空后在飞的识别结果没有作废");
  } finally { global.wx = prevWx; }
});

test("R-1 · 记账模块级「清空账目」→ **只清账目模块的会话态**（待办草稿不动 · F-06-AC-07）", async () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    await helpers.loadStoredDB(w,dbWith([{ id: "e_1", type: "expense", amountFen: 1250, categoryId: "c_food",
                         date: "2026-01-01", note: "", source: "manual", edited: false,
                         rawText: "", createdAt: 1 }]));
    appStub();
    // —— 待办模块的会话草稿（**不属于账目范围** → 不许被「清空账目」带走）——
    todoStore.setDraft("new", { title: "待办草稿" });
    const add = helpers.loadPage("pages/ledger/add.js");
    add.onLoad({});
    add.setData({ "form.amount": "12.50", "form.note": "午饭" });

    global.getCurrentPages = function(){ return [add]; };
    const st = helpers.loadPage("pages/ledger/settings.js");
    st.onClearEntries();
    await helpers.tick(5);

    assert.equal(add.data.form.amount, "", "「清空账目」成功后记账表单草稿还在（ledger F-06:28）");
    assert.equal(add.data.form.note, "", "「清空账目」成功后记账备注草稿还在");
    assert.ok(todoStore.getDraft("new"),
      "「清空账目」把**待办**的会话草稿也清了 → 越界（F-06-AC-07：只清账目，不动别的模块）");
    todoStore.deleteDraft("new");
  } finally { global.wx = prevWx; }
});

/* ================================================================ R-1 附带 · 失效链路不许自递归 */

/**
 * **R-1 修复轮实测抓到的连带缺陷**：设置中心的失效链路会**调自己**
 * ============================================================================
 * ⚠️ **原现象**：设置中心的 `invalidateSessionState()` 遍历页面栈逐页调同名方法，
 *   **它自己也在页面栈里** → 自递归 → 每层都重跑一遍失效逻辑 → 递归到栈溢出。
 *   修复前那点代价看不出来（各页的实现很轻）；**R-1 给保质期新增页补上失效逻辑后**，
 *   每一层都要重画一遍表单（setData + 分类 + 建议）→ **「清空全部数据」卡住十几秒**
 *   （模拟器实测：清空动作后 20 秒才恢复响应）。
 * ⚠️ **判据**：栈里只有设置中心自己时，跑一遍失效链路**不许自递归**（调用次数 ≤ 2）。
 */
test("R-1 附带 · 设置中心的失效链路**不许自递归**（否则「清空全部数据」会卡住十几秒）", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.stubGetApp();
    const st = helpers.loadPage("pages/settings/index.js");
    let calls = 0;
    const orig = st.invalidateSessionState.bind(st);
    st.invalidateSessionState = function(){ calls++; return orig(); };
    // ⚠️ **页面栈里只有设置中心自己**（最坏情形：自递归）
    global.getCurrentPages = function(){ return [st]; };
    const t0 = Date.now();
    st.invalidateSessionState();
    const ms = Date.now() - t0;
    assert(calls <= 2, "设置中心的失效链路自递归了 " + calls + " 次（页面栈里只有它自己）");
    assert(ms < 1000, "设置中心的失效链路耗时 " + ms + "ms（自递归会把「清空全部数据」卡住）");
  } finally { global.wx = prevWx; }
});

test("R-1 附带 · 记账设置页的模块级失效**不许自递归**", () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    core.setDB(dbWith([]));
    appStub();
    const st = helpers.loadPage("pages/ledger/settings.js");
    let calls = 0;
    const orig = st.invalidateLedgerSessionState.bind(st);
    st.invalidateLedgerSessionState = function(){ calls++; return orig(); };
    global.getCurrentPages = function(){ return [st]; };
    st.invalidateLedgerSessionState();
    assert(calls <= 2, "记账设置页的模块级失效自递归了 " + calls + " 次（页面栈里只有它自己）");
  } finally { global.wx = prevWx; }
});

/* ================================================================ R-2 · 清空口径 */

test("R-2 · `todoStore.clear()`：**空库幂等成功**（不许谎报「清空失败」）", async () => {
  const prevWx = global.wx;
  const prevWarn = console.warn;
  global.wx = wxNotFound();
  console.warn = function(){};
  try{
    const ok = await todoStore.clear();
    assert.equal(ok, true,
      "空库清空待办返回失败 → 设置中心弹「清空失败」，而目标（没有待办）早已达成（界面说谎 · F-07-AC-07）");
  } finally { global.wx = prevWx; console.warn = prevWarn; }
});

test("R-2 · `todoStore.clear()`：**键真的还在** → 必须报失败（不许把真失败说成成功）", async () => {
  const prevWx = global.wx;
  const prevWarn = console.warn;
  global.wx = {
    getStorage(arg){ arg.success && arg.success({ data: { version: 1, tasks: [] } }); },
    setStorage(arg){ arg.success && arg.success({}); },
    removeStorage(arg){ if (arg.fail) arg.fail({ errMsg: "removeStorage:fail" }); }
  };
  console.warn = function(){};
  try{
    const ok = await todoStore.clear();
    assert.equal(ok, false, "键还在却报成功 → 真失败被吞掉（用户以为清干净了，其实还在）");
  } finally { global.wx = prevWx; console.warn = prevWarn; }
});

test("R-2 · 设置中心「清空待办」：**本机 0 条 → 入口置灰 + 不弹确认框 + 如实说明**", async () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.stubGetApp();
    const st = helpers.loadPage("pages/settings/index.js");
    st.onLoad({ focus: "todo" });
    await helpers.tick(3);
    assert.equal(st.data.todoTotal, 0, "前置条件：本机 0 条待办");
    assert.equal(st.data.todoEmpty, true, "空库时没有把清空入口置灰（R-2）");

    const modalsBefore = w.pending.modals.length;
    st.onClearTodo();
    assert.equal(w.pending.modals.length, modalsBefore, "0 条时还弹确认框（那个动作必然无意义）");
    const L = i18n.ns("settings");
    assert.ok(w.pending.toasts.indexOf(L.todoClearEmptyHint) >= 0, "0 条时没有给一句如实说明");
    assert.equal(w.pending.toasts.indexOf(L.todoCleared), -1, "0 条时谎报「已清空待办」");
  } finally { global.wx = prevWx; }
});

test("R-2 · 设置中心「清空待办」：**有 1 条 → 入口可点**（不许把正常路径也置灰）", async () => {
  const w = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = w;
  try{
    helpers.stubGetApp();
    // —— 播种一条待办（**信封形状照 `utils/todo-store.js`**）——
    w.store[todoStore.TODO_KEY] = {
      version: 1,
      tasks: [{ id: "t_1", title: "买牛奶", done: false, createdAt: 1 }],
      updatedAt: 1700000000000
    };
    const st = helpers.loadPage("pages/settings/index.js");
    st.onLoad({ focus: "todo" });
    await helpers.tick(3);
    assert.equal(st.data.todoTotal, 1, "前置条件：本机 1 条待办");
    assert.equal(st.data.todoEmpty, false, "有 1 条时把清空入口置灰了（R-2：正常路径不许受影响）");
  } finally { global.wx = prevWx; }
});
