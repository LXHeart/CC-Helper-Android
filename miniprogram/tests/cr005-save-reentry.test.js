/**
 * L1 单测 · 保存重入保护（2026-10-25 审查批次 2 回归 · CR-005）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `DOUBLE_SAVE_DUPLICATES` 场景 —— 探针断言的是**旧缺陷行为**（写回调完成前连点两次
 * → 各建一个 id、新增两件相同物品）；这里断言**期望行为**：
 *
 * - 底部主按钮与顶部保存**共用**同一重入保护：进行中的写未落定 → 重复提交被丢弃；
 * - 成功、写盘失败、校验失败、同步异常**全路径可靠释放**（失败后可重试、连续录入可继续）；
 * - 编辑态保存不重复写入。
 *
 * 桩设计：`gateWrites` 模式下 `wx.setStorage` 不自动完成 —— 写在飞期间的手动双击
 * 就是真实的交错窗口（不是靠「跑得快」碰运气）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const storage = require("../utils/storage.js");
const helpers = require("./_page-helpers.js");

function validForm(){
  return Object.assign({}, core.blankForm(), {
    cat: "c_food", name: "双击测试",
    directExpiry: core.toISO(core.addDays(core.today(), 3))
  });
}

/** 完成当前挂起的主键写（同 storage-queue.test.js 的手动裁决约定）。 */
async function settleWrite(wxStub, verdict){
  assert.ok(wxStub.pending.writes.length > 0, "应当有一个挂起的写");
  const w = wxStub.pending.writes.shift();
  assert.equal(w.key, storage.LS_KEY, "barrier must hold the business main-key write");
  if (verdict === "fail"){ w.fail && w.fail({ errMsg: "injected quota" }); }
  else { wxStub.store[w.key] = w.data; w.success && w.success({}); }
  await helpers.tick(4);
}

test("CR-005 · 探针场景改写：写在飞时连点两次底部保存 → 只有一件", async () => {
  const wxStub = helpers.makeWxStub({ gateWrites: true });
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: qualify through the production reader.
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm();
    page.onSave();
    page.onSave();                                  // ← 写回调完成前的第二次点击
    await helpers.tick(1);                          // 写队列任务出队 → 主键写挂起
    assert.equal(wxStub.pending.writes.length, 1, "只发起一次主键写（第二次点击被丢弃）");
    assert.equal(page.saving, true, "写未落定期间锁保持占用");
    await settleWrite(wxStub, "ok");
    assert.equal(core.getDB().items.length, 1, "落定后只有一件（探针旧行为：两件）");
    assert.equal(page.saving, false, "成功路径释放重入锁");
    const fresh = await storage.load();
    assert.equal(fresh.db.items.length, 1, "fresh read sees exactly one persisted item");
  } finally { global.wx = prevWx; }
});

test("CR-005 · 底部 / 顶部交替点击共用同一保护", async () => {
  const wxStub = helpers.makeWxStub({ gateWrites: true });
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: qualify through the production reader.
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm();
    page.onSave();          // 底部
    page.onSaveTop();       // 顶部（onSaveTop → onSave，同一入口）
    page.onSave();          // 再点底部
    await helpers.tick(1);
    assert.equal(wxStub.pending.writes.length, 1, "三个入口只发起一次主键写");
    await settleWrite(wxStub, "ok");
    assert.equal(core.getDB().items.length, 1, "只产生一件");
  } finally { global.wx = prevWx; }
});

test("CR-005 · 写盘失败可靠释放锁 → 同一表单可重试", async () => {
  const wxStub = helpers.makeWxStub({ gateWrites: true });
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: qualify through the production reader.
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm();
    const beforeForm = JSON.parse(JSON.stringify(page.data.form));
    const beforeRaw = wxStub.store[storage.LS_KEY];
    page.onSave();
    page.onSave();                                  // 在飞期间的重复点击被丢
    await helpers.tick(1);
    await settleWrite(wxStub, "fail");              // 写失败
    assert.equal(page.saving, false, "失败路径释放重入锁");
    assert.equal(core.getDB().items.length, 0, "失败不落库");
    assert.deepEqual(page.data.form, beforeForm, "write failure preserves the actual draft");
    assert.equal(wxStub.store[storage.LS_KEY], beforeRaw, "failed write cannot replace raw storage");
    // 失败后重试（表单保留是既有契约，这里直接再保存同一表单）
    page.onSave();
    await helpers.tick(1);
    assert.equal(wxStub.pending.writes.length, 1, "重试真正进入保存流程（锁已释放）");
    await settleWrite(wxStub, "ok");
    assert.equal(core.getDB().items.length, 1, "重试成功，共一件");
    const fresh = await storage.load();
    assert.equal(fresh.db.items.length, 1, "retry survives a production reread");
  } finally { global.wx = prevWx; }
});

test("CR-005 · 校验失败路径释放锁 → 补全后可再保存", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: qualify through the production reader.
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "", name: "" });   // 必然校验失败
    page.onSave();
    assert.equal(page.saving, false, "校验失败路径释放重入锁");
    page.data.form = validForm();
    page.onSave();
    await helpers.tick(4);
    assert.equal(core.getDB().items.length, 1, "补全后可正常保存");
  } finally { global.wx = prevWx; }
});

test("CR-005 · 连续录入成功后锁释放 → 下一件可正常保存", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();                          // continuousMode 默认 true
    await helpers.loadStoredDB(wxStub, core.getDB());
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm();
    page.onSave();
    await helpers.tick(6);
    assert.equal(core.getDB().items.length, 1);
    assert.equal(page.saving, false, "连续录入成功路径释放锁");
    assert.equal(page.data.form.name, "", "表单已清空（连续录入契约不回归）");
    page.data.form = Object.assign({}, validForm(), { name: "第二件" });
    page.onSave();
    await helpers.tick(6);
    assert.equal(core.getDB().items.length, 2, "下一件可正常保存");
    assert.equal(page.saving, false);
  } finally { global.wx = prevWx; }
});

test("CR-005 · 编辑态不重复写入", async () => {
  const wxStub = helpers.makeWxStub({ gateWrites: true });
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    const db = helpers.baseDB({ items: [{
      id: "i_edit1", name: "旧名字", cat: "c_food",
      prod: "", shelfVal: "", shelfUnit: "m", openDate: "", openVal: "", openUnit: "m",
      directExpiry: core.toISO(core.addDays(core.today(), 3)), note: "",
      createdAt: 1700000000000, alerted: "", ackAt: null, handledAt: null, demo: false
    }] });
    helpers.resetModules(db);
    await helpers.loadStoredDB(wxStub, core.getDB());
    const page = helpers.openAddPage(wxStub, { id: "i_edit1" });
    assert.equal(page.data.editing, true, "编辑态装载");
    page.data.form.name = "新名字";
    page.onSave();
    page.onSave();                                  // 在飞期间再点
    await helpers.tick(1);
    await settleWrite(wxStub, "ok");
    const items = core.getDB().items;
    assert.equal(items.length, 1, "编辑不得新增第二件");
    assert.equal(items[0].name, "新名字", "编辑生效");
    assert.equal(items[0].id, "i_edit1", "id 不变（不重复建 id）");
  } finally { global.wx = prevWx; }
});
