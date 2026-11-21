/**
 * L1 单测 · 待办存储层（待办模块 PRD F-07 异常表 / F-08 异常表）
 * ============================================================================
 * 这一层只干一件事：**把「本机没有待办」与「本机有、但读不出来」分开报**。
 *
 * ⚠️ **为什么要测它**（r62 自审实测抓到的真缺陷）：
 *   原实现只有一个 `load()`，读失败与读出来是空数组**都返回 `[]`** →
 *   页面据此显示「还没有待办」→ **用户的待办其实还在设备上，界面却在说「没有」**
 *   → 违反 PRD 原文「存储损坏 / 版本不认识 → 提示「数据读取失败」并给「重试 / 清空」出口；
 *   **不静默清空**」。
 *
 * 覆盖的五态（IF-project-05）：
 * - `empty`      —— 成功枚举确认键不存在 → **不是错误态**（新用户第一次进不该看到「读取失败」）
 * - `ok`         —— 正常读到（条目已归一化）
 * - `corrupted`  —— JSON 解析失败 / 结构不对 → **不是空态**
 * - `ioError`    —— 读取失败且无法确认不存在 → 拒写
 * - `badVersion` —— 版本不认识 → **不是空态**（形状可能变了 → 不猜）
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

/* ---------- wx 桩 ---------- */
function makeWx(opts){
  const o = opts || {};
  const store = {};
  const calls = { writes: [], removes: [] };
  return {
    store: store,
    calls: calls,
    getStorage(arg){
      if (store[arg.key] === undefined){
        // ⚠️ **与真机同口径**：键不存在 → fail（不是 success + undefined）
        if (arg.fail) arg.fail({ errMsg: "getStorage:fail data not found" });
        return;
      }
      if (arg.success) arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){
      if (o.failInfo){ arg.fail({ errMsg: "getStorageInfo:fail synthetic" }); return; }
      arg.success({ keys: Object.keys(store) });
    },
    setStorage(arg){
      calls.writes.push(arg.key);
      if (o.failKey && o.failKey === arg.key){
        if (arg.fail) arg.fail({ errMsg: "setStorage:fail" });
        return;
      }
      store[arg.key] = arg.data;
      if (arg.success) arg.success({});
    },
    removeStorage(arg){
      calls.removes.push(arg.key);
      delete store[arg.key];
      if (arg.success) arg.success({});
    },
    console: { warn: function(){} }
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

const todoStore = require("../utils/todo-store.js");
const todo = require("../utils/todo.js");

/** 一条合法待办（字段与 `utils/todo.js` 的模型一致）。 */
function oneTask(id){
  return { id: id || "t1", title: "买菜", dueISO: "2026-10-30", repeat: "", note: "", done: false, source: "manual" };
}

test("读盘状态 · 键不存在 → **empty**（不是错误态：新用户第一次进不该看到「读取失败」）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_EMPTY);
    assert.equal(res.state, "empty");
    assert.deepEqual(res.tasks, []);
  });
});

test("读盘状态 · 正常数据 → **ok** + 条目已归一化", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_OK);
    assert.equal(res.tasks.length, 1);
    assert.equal(res.tasks[0].title, "买菜");
  });
});

test("读盘状态 · **JSON 解析失败 → corrupted**（绝不能落到 empty：那是在说谎）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = "{ 不是 JSON";
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_CORRUPTED);
    assert.equal(res.state, "corrupted");
    assert.notEqual(res.state, todoStore.READ_EMPTY, "损坏不得被当成「没有待办」");
    assert.deepEqual(res.tasks, []);
  });
});

test("读盘状态 · **结构不对（tasks 不是数组）→ corrupted**（合法 JSON ≠ 合法待办数据）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: "这不是数组" };
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_CORRUPTED);
    assert.notEqual(res.state, todoStore.READ_EMPTY);
  });
});

test("读盘状态 · **版本不认识 → badVersion**（形状可能变了 → 不猜、不当空）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION + 99, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_BAD_VERSION);
    assert.equal(res.state, "badVersion");
    assert.notEqual(res.state, todoStore.READ_EMPTY, "版本不认识不得被当成「没有待办」");
  });
});

test("读盘状态 · 旧格式（裸数组）→ **ok**（向后兼容，不误判成损坏）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = [oneTask("t1")];
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_OK);
    assert.equal(res.tasks.length, 1);
  });
});

test("脏条目必须在**进内存前**归一化（走 L1 的 `normTasks`，唯一一份）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = {
    version: todoStore.TODO_VERSION,
    tasks: [{ id: "t1", title: "x", repeat: "每周三", dueISO: "不是日期" }]
  };
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_OK);
    assert.equal(res.tasks[0].repeat, "", "非法 repeat 必须被归一化掉");
    assert.equal(res.tasks[0].dueISO, "", "非法到期日必须被归一化掉");
  });
});

test("`load()` 是**宽容版**：坏数据也返回数组（角标计数等场景用），但**状态仍由 `loadState()` 给**", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = "{ 坏了";
  await withWx(wx, async function(){
    const list = await todoStore.load();
    assert.ok(Array.isArray(list));
    assert.equal(list.length, 0);
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_CORRUPTED);
  });
});

test("写入：**独立 key** + 带版本号（`version` / `tasks` / `updatedAt`）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    const result = await todoStore.mutate(() => [oneTask("t1")]);
    assert.equal(result.ok, true);
    assert.ok(wx.calls.writes.includes(todoStore.TODO_KEY), "必须写待办那一个 key");
    const saved = wx.store[todoStore.TODO_KEY];
    assert.equal(saved.version, todoStore.TODO_VERSION);
    assert.equal(saved.tasks.length, 1);
    assert.ok(typeof saved.updatedAt === "number");
    // ⚠️ **写出来的必须是能读回去的形状**（自己写的、自己读的）
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_OK);
    assert.equal(res.tasks.length, 1);
  });
});

test("写入失败 → **返回 false**（页面据此提示「保存失败」，不假装成功）", async () => {
  const wx = makeWx({ failKey: todoStore.TODO_KEY });
  await withWx(wx, async function(){
    const result = await todoStore.mutate(() => [oneTask("t1")]);
    assert.equal(result.ok, false);
    assert.equal(result.reason, "saveFailed");
    assert.equal(wx.calls.writes.length, 1, "必须确实到达写失败分支");
  });
});

test("清空：**只删待办那一个 key**（其他工具的数据与识别密钥不受影响 · F-07-AC-04）", async () => {
  const wx = makeWx();
  wx.store["别的工具的键"] = "别人的数据";
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const ok = await todoStore.clear();
    assert.equal(ok, true);
    assert.equal(wx.store[todoStore.TODO_KEY], undefined, "待办那个 key 必须被删掉");
    assert.equal(wx.store["别的工具的键"], "别人的数据", "别的 key 一个都不许动");
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_EMPTY, "清空后是空态，不是错误态");
  });
});

test("角标计数：`countPending()` 只数**未完成**（今日总览概览卡用）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = {
    version: todoStore.TODO_VERSION,
    tasks: [oneTask("t1"), Object.assign(oneTask("t2"), { done: true })]
  };
  await withWx(wx, async function(){
    const n = await todoStore.countPending();
    assert.equal(n, 1);
  });
});

test("**L1 口径对拍**：存储层归一化出来的条目，与 L1 `normTasks` 的结果逐字相同", async () => {
  const wx = makeWx();
  const raw = [{ id: "t9", title: "取快递", dueISO: "2026-10-30", repeat: "daily", note: "楼下", done: false, source: "voice" }];
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: raw };
  await withWx(wx, async function(){
    const res = await todoStore.loadState();
    assert.deepEqual(res.tasks, todo.normTasks(raw));
  });
});

/* ---------- 写路径安全封装 `mutate`（r62 自审补的真缺陷守卫） ---------- */

test("`mutate`：读盘**正常** → 改完写回（写路径的正常闭环）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const out = await todoStore.mutate(function(tasks){
      tasks.push(oneTask("t2"));
      return tasks;
    });
    assert.equal(out.ok, true);
    assert.equal(out.reason, "");
    const res = await todoStore.loadState();
    assert.equal(res.tasks.length, 2);
  });
});

test("⚠️ **`mutate`：存储坏了 → 一条都不许写**（否则「删一条」会把它余下的全覆盖掉）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = "{ 坏了";
  await withWx(wx, async function(){
    let called = false;
    const out = await todoStore.mutate(function(tasks){
      called = true;                     // ⚠️ **改写函数根本不该被调用**
      return tasks;
    });
    assert.equal(out.ok, false);
    assert.equal(out.reason, "readFailed");
    assert.equal(called, false, "读不出来时连改写函数都不许跑");
    assert.deepEqual(wx.calls.writes, [], "读不出来时**一次写入都不许发生**");
    assert.equal(wx.store[todoStore.TODO_KEY], "{ 坏了", "原内容必须原封不动");
  });
});

test("⚠️ **`mutate`：版本不认识 → 一条都不许写**（旧数据其实还在，只是形状变了）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION + 99, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const out = await todoStore.mutate(function(tasks){ return tasks; });
    assert.equal(out.ok, false);
    assert.equal(out.reason, "readFailed");
    assert.deepEqual(wx.calls.writes, [], "版本不认识时**一次写入都不许发生**");
  });
});

test("`mutate`：改写函数返回 `null` → **不写**（找不到那条 → 什么都不做）", async () => {
  const wx = makeWx();
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const out = await todoStore.mutate(function(){ return null; });
    assert.equal(out.ok, false);
    assert.equal(out.reason, "notFound");
    assert.deepEqual(wx.calls.writes, []);
  });
});

test("`mutate`：写盘失败 → `ok=false` / `reason='saveFailed'`（界面据此提示，不假装成功）", async () => {
  const wx = makeWx({ failKey: todoStore.TODO_KEY });
  // ⚠️ **键必须先存在**（读要成功）→ 只让**写**失败 → 才测得到「写盘失败」这一路
  wx.store[todoStore.TODO_KEY] = { version: todoStore.TODO_VERSION, tasks: [oneTask("t1")] };
  await withWx(wx, async function(){
    const out = await todoStore.mutate(function(tasks){ return tasks; });
    assert.equal(out.ok, false);
    assert.equal(out.reason, "saveFailed");
  });
});

/* ---------- 「读不出来」的**唯一判据**（r63 实测抓到的 P0 缺陷守卫） ---------- */

/**
 * ⚠️ **r63 实测的 P0 缺陷**：四态在**存储层**定对了，但**消费端**用 `state !== READ_OK`
 *   **塌回两态** → `READ_EMPTY`（本机没有待办 = 新设备首访的**正常态**）被当成「读取失败」→
 *   ① 列表页 / 导出页给的是**错误态**而不是空态；
 *   ② `mutate()` **一律不写** → **新用户一条待办都存不进去**；
 *   ③ 录入页弹「读取失败」并**把用户弹回上一页** → **新建入口根本走不通**
 *      （L2 页面级冒烟实测：打开 `/pages/todo/add` 会让 automator 通道卡死）。
 *
 * ⚠️ **为什么上面那些测试没抓到**：它们覆盖了 ok / corrupted / badVersion，
 *   **唯独漏了 empty** → 「空库能不能写」这条**最要命的路径**没人守。
 */
test("`isReadError()`：**corrupted / badVersion / ioError 算「读不出来」**（empty / ok 都不算）", () => {
  assert.equal(todoStore.isReadError(todoStore.READ_EMPTY), false, "空 = 本机没有待办 = 正常态，不是错误");
  assert.equal(todoStore.isReadError(todoStore.READ_OK), false, "正常读到 = 不是错误");
  assert.equal(todoStore.isReadError(todoStore.READ_CORRUPTED), true, "内容坏了 = 读不出来");
  assert.equal(todoStore.isReadError(todoStore.READ_BAD_VERSION), true, "版本不认识 = 读不出来");
  assert.equal(todoStore.isReadError(todoStore.READ_IO_ERROR), true);
  assert.equal(todoStore.isReadError(""), true, "不认识的状态一律当「读不出来」（**不猜**）");
});

test("⚠️ **`mutate`：空库（键不存在）→ 必须能写**（r63 P0：否则新用户一条待办都存不进去）", async () => {
  const wx = makeWx();
  // ⚠️ **键不存在** = 新设备第一次用 = 最常见的路径
  assert.equal(wx.store[todoStore.TODO_KEY], undefined);
  await withWx(wx, async function(){
    const out = await todoStore.mutate(function(tasks){
      assert.deepEqual(tasks, [], "空库读到的是空数组");
      tasks.push(oneTask("t1"));
      return tasks;
    });
    assert.equal(out.ok, true, "空库必须允许写（空库里**没有任何东西可覆盖**）");
    assert.equal(out.reason, "");
    assert.equal(wx.calls.writes.length, 1, "必须真的写了一次");
    const res = await todoStore.loadState();
    assert.equal(res.state, todoStore.READ_OK);
    assert.equal(res.tasks.length, 1, "写进去的那条必须能读回来");
    assert.equal(res.tasks[0].title, "买菜");
  });
});

test("⚠️ **`mutate`：空库时改写函数**必须被调用**（不许被「读不出来」的分支提前挡掉）", async () => {
  const wx = makeWx();
  await withWx(wx, async function(){
    let called = false;
    const out = await todoStore.mutate(function(tasks){ called = true; return tasks; });
    assert.equal(called, true, "空库不是读不出来 → 改写函数必须跑");
    assert.equal(out.ok, true);
  });
});
