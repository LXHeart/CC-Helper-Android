/**
 * L1 单测 · 已删分类的悬空引用（2026-10-25 审查批次 2 回归 · CR-010）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `DELETED_CATEGORY_ACCEPTED` 场景 —— 探针断言的是**旧缺陷行为**（`lastCategory`
 * 指向已删分类时，初始化直接采用、校验只判非空，保存后物品挂已删分类、显示「未分类」）；
 * 这里断言**期望行为**：
 *
 * - 删除分类时清理 `lastCategory` / `lastShelfByCat` 等引用；
 * - 添加页初始化与保存入口做防御校验：悬空引用不预填、不通过校验、不静默建新分类；
 * - 构造旧悬空缓存同样安全；合法分类的预填与建议不受影响。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");

function customCatDB(over){
  return helpers.baseDB(Object.assign({
    categories: [
      { id: "c_food", name: "食品", def: true, order: 2 },
      { id: "c_med", name: "药品", def: true, order: 3 },
      { id: "c_user1", name: "母婴", def: false, order: 4 }
    ]
  }, over || {}));
}

test("CR-010 · 删除分类时清理 lastCategory 与 lastShelfByCat 引用", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(customCatDB({
      lastCategory: "c_user1",
      lastShelfByCat: { c_user1: { v: 6, u: "m", at: Date.now(), name: "旧物" },
                        c_food: { v: 12, u: "m", at: Date.now(), name: "食品件" } }
    }));
    await helpers.loadStoredDB(wxStub, core.getDB());
    helpers.stubGetApp();
    const cat = helpers.loadPage("pages/category/index.js");
    cat.onLoad({});
    cat.onDelete({ currentTarget: { dataset: { id: "c_user1" } } });   // showModal 桩自动确认
    await helpers.tick(8);                             // commit → save 链落定
    const db = core.getDB();
    assert.equal(db.categories.some(c => c.id === "c_user1"), false, "分类已删");
    assert.equal(db.lastCategory, null, "lastCategory 引用被清理（不再指向已删 id）");
    assert.equal("c_user1" in db.lastShelfByCat, false, "该分类的保质期建议引用被清理");
    assert.equal("c_food" in db.lastShelfByCat, true, "其他分类的建议不受影响");
    // 落盘同步核对（不是只改了内存）
    const disk = JSON.parse(wxStub.store[require("../utils/storage.js").LS_KEY]);
    assert.equal(disk.lastCategory, null, "磁盘上的 lastCategory 也已清理");
    assert.equal("c_user1" in disk.lastShelfByCat, false, "磁盘上的建议引用也已清理");
  } finally { global.wx = prevWx; }
});

test("CR-010 · 探针场景改写：悬空 lastCategory 不被采用、保存被拦、不静默建分类", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    // 构造「旧悬空缓存」：分类早已不存在，lastCategory 仍指向它（探针 DELETED_CATEGORY_ACCEPTED 的前置）
    helpers.resetModules(customCatDB({ lastCategory: "c_deleted" }));
    const page = helpers.openAddPage(wxStub);
    assert.equal(page.data.form.cat, "", "初始化不得预填已删分类（探针旧行为：直接采用 c_deleted）");
    // 直接把悬空 id 塞进表单（模拟旧版本残留 / 异常路径），保存必须拦
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_deleted", name: "孤立分类物品", directExpiry: core.toISO(core.addDays(core.today(), 3)) });
    assert.equal(page.validate(), false, "保存校验必须要求分类真实存在");
    assert.equal(page.lastErr.cat, "请选择物品分类", "行内提示「请选择物品分类」");
    page.onSave();
    await helpers.tick(4);
    assert.equal(core.getDB().items.length, 0, "不得落库");
    assert.equal(core.getDB().categories.length, 3, "不得静默新建分类");
  } finally { global.wx = prevWx; }
});

test("CR-010 · 完整操作链：新建分类 → 录入 → 删物品 → 删分类 → 连续录入下一件不选中已删分类", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(customCatDB());
    await helpers.loadStoredDB(wxStub, core.getDB());
    const page = helpers.openAddPage(wxStub);
    // ① 在自定义分类下保存一件
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_user1", name: "母婴件", prod: core.toISO(core.today()), shelfVal: "6", shelfUnit: "m" });
    page.onSave();
    await helpers.tick(8);
    assert.equal(core.getDB().items.length, 1);
    assert.equal(core.getDB().lastCategory, "c_user1", "连续录入记下本次分类（既有契约）");
    // ② 删物品（直接走 DB 状态：删除路径不是本缺陷的对象）
    core.getDB().items = [];
    // ③ 删分类（分类页真实路径）
    helpers.stubGetApp();
    const cat = helpers.loadPage("pages/category/index.js");
    cat.onLoad({});
    cat.onDelete({ currentTarget: { dataset: { id: "c_user1" } } });
    await helpers.tick(8);
    assert.equal(core.getDB().categories.some(c => c.id === "c_user1"), false, "分类已删");
    // ④ 连续录入下一件：重新进添加页 → 不选中已删分类
    const page2 = helpers.openAddPage(wxStub);
    assert.equal(page2.data.form.cat, "", "下一件不得自动选中已删分类（探针旧行为：仍选中）");
    assert.equal(page2.data.cats.filter(c => c.id === "c_user1").length, 0, "chips 不渲染已删分类");
    // 合法路径不回归：手选合法分类后保存成功
    page2.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "正常件", prod: core.toISO(core.today()), shelfVal: "6", shelfUnit: "m" });
    page2.onSave();
    await helpers.tick(8);
    assert.equal(core.getDB().items.filter(x => x.name === "正常件").length, 1, "合法分类保存不受影响");
  } finally { global.wx = prevWx; }
});

test("CR-010 · 合法分类的预填与建议仍有效（防御不误伤）", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(customCatDB({
      lastCategory: "c_food",
      lastShelfByCat: { c_food: { v: 6, u: "m", at: Date.now(), name: "牛奶" } }
    }));
    const page = helpers.openAddPage(wxStub);
    assert.equal(page.data.form.cat, "c_food", "合法 lastCategory 照常预填");
    page.renderSuggest();
    assert.ok(page.data.suggestText.indexOf("牛奶") >= 0, "合法分类的保质期建议照常展示（来源可见）");
    assert.equal(page.data.suggestVal, "6", "建议值正确");
  } finally { global.wx = prevWx; }
});

test("CR-010 · 共享层 applyBatchDefaults：悬空 lastCategory 不预填（两端同一实现）", () => {
  helpers.resetModules(customCatDB({ lastCategory: "c_gone" }));
  const f1 = core.applyBatchDefaults(core.blankForm());
  assert.equal(f1.cat, "", "悬空引用不预填");
  core.getDB().lastCategory = "c_food";
  const f2 = core.applyBatchDefaults(core.blankForm());
  assert.equal(f2.cat, "c_food", "合法引用照常预填");
  // continuousMode 关闭时不预填（既有规则不回归）
  core.getDB().continuousMode = false;
  const f3 = core.applyBatchDefaults(core.blankForm());
  assert.equal(f3.cat, "", "连续录入关闭时不预填");
});
