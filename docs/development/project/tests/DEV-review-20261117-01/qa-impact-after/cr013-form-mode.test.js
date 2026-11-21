/**
 * L1 单测 · 录入方式状态一致性（2026-10-25 审查批次 2 回归 · CR-013）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/additional-probes.cjs` 的
 * `NAME_ONLY_RESETS_SELECTED_MODE` 场景 —— 探针断言的是**旧缺陷行为**（手动切换只更新
 * 根级 `mode`，识别结束把 `form.mode`（默认 shelf）复制回根级 → 页面跳回生产日期组）；
 * 这里断言**期望行为**：录入方式状态在**手动切换、编辑初始化、识别回填、连续录入重置**
 * 四处一致维护，根级 `mode` 是 `form.mode` 的镜像：
 *
 * - 三种模式下「仅识别到名称」都**不动当前分组**（PRD §5.2「只识别到名称，不动当前分组」）；
 * - 识别到有效日期组按规则切换（§5.2 F2.7.8③）；语音与 OCR 两个通道同口径；
 * - 编辑初始化与连续录入重置后，根级 / 表单级状态一致。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");

/** 让 ai.extract 立即返回指定 raw（识别回填的主路径）。 */
function stubExtract(raw){
  const ai = require("../utils/ai.js");
  const orig = ai.extract;
  ai.extract = function(){ return Promise.resolve({ raw: raw }); };
  return function restore(){ ai.extract = orig; };
}

test("CR-013 · 探针场景改写：三种模式下「仅识别到名称」均保留当前分组", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "牛奶" });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    for (const mode of ["shelf", "open", "direct"]){
      const page = helpers.openAddPage(wxStub);
      page.onTapMode({ currentTarget: { dataset: { mode: mode } } });
      assert.equal(page.data.mode, mode, "手动切换生效（" + mode + "）");
      assert.equal(page.data.form.mode, mode, "form.mode 同步（探针旧行为：停在默认 shelf）");
      page.applyVoice("牛奶", 100);                       // 只识别到名称
      await helpers.tick(4);
      assert.equal(page.data.mode, mode, "仅名称识别不得动当前分组（" + mode + "；探针旧行为：跳回 shelf）");
      assert.equal(page.data.form.mode, mode, "form.mode 同样保留");
      assert.equal(page.data.form.name, "牛奶", "名称照常回填");
      // OCR 通道同口径
      const page2 = helpers.openAddPage(wxStub);
      page2.onTapMode({ currentTarget: { dataset: { mode: mode } } });
      page2.applyOcr("包装上的名称：牛奶");
      await helpers.tick(4);
      assert.equal(page2.data.mode, mode, "OCR 仅名称识别同样保留分组（" + mode + "）");
      assert.equal(page2.data.form.name, "牛奶", "OCR 名称照常回填");
    }
  } finally {
    restore();
    global.wx = prevWx;
  }
});

test("CR-013 · 识别到有效日期组仍按规则切换（不因修 CR-013 而失去 F2.7.8③）", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "酸奶", openDate: core.toISO(core.addDays(core.today(), -1)), openVal: 3, openUnit: "m" });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    assert.equal(page.data.mode, "shelf", "初始在生产组");
    page.applyVoice("酸奶开封日期" + core.toISO(core.addDays(core.today(), -1)) + "开封后能放3个月", 100);
    await helpers.tick(4);
    assert.equal(page.data.mode, "open", "识别到开封组 → 切到开封组（根级）");
    assert.equal(page.data.form.mode, "open", "form.mode 同步");
    assert.equal(page.data.form.openVal, "3", "开封期限回填");
    // 直填组
    const restore2 = stubExtract({ name: "药膏", directDate: core.toISO(core.addDays(core.today(), 300)) });
    const page2 = helpers.openAddPage(wxStub);
    page2.applyVoice("药膏有效期至" + core.toISO(core.addDays(core.today(), 300)), 100);
    await helpers.tick(4);
    assert.equal(page2.data.mode, "direct", "识别到直填组 → 切到直填组");
    restore2();
  } finally {
    restore();
    global.wx = prevWx;
  }
});

test("CR-013 · 编辑初始化：根级 mode 与推断结果一致（form.mode 同步）", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    const onlyDirect = helpers.baseDB({ items: [{
      id: "i_d", name: "只填直填", cat: "c_food",
      prod: "", shelfVal: "", shelfUnit: "m", openDate: "", openVal: "", openUnit: "m",
      directExpiry: core.toISO(core.addDays(core.today(), 10)), note: "",
      createdAt: 1700000000000, alerted: "", ackAt: null, handledAt: null
    }] });
    helpers.resetModules(onlyDirect);
    let page = helpers.openAddPage(wxStub, { id: "i_d" });
    assert.equal(page.data.editing, true);
    assert.equal(page.data.mode, "direct", "只填直填组 → 编辑态推断 direct");
    assert.equal(page.data.form.mode, "direct", "form.mode 同步（识别回填结算时不会再把它顶回去）");
    // 只填开封组 → open
    const onlyOpen = helpers.baseDB({ items: [{
      id: "i_o", name: "只填开封", cat: "c_food",
      prod: "", shelfVal: "", shelfUnit: "m",
      openDate: core.toISO(core.addDays(core.today(), -1)), openVal: 3, openUnit: "m",
      directExpiry: "", note: "",
      createdAt: 1700000000000, alerted: "", ackAt: null, handledAt: null
    }] });
    helpers.resetModules(onlyOpen);
    page = helpers.openAddPage(wxStub, { id: "i_o" });
    assert.equal(page.data.mode, "open", "只填开封组 → 编辑态推断 open");
    assert.equal(page.data.form.mode, "open", "form.mode 同步");
  } finally { global.wx = prevWx; }
});

test("CR-013 · 连续录入重置：新表单的根级 mode 与 form.mode 一起回默认", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();                          // continuousMode 默认开
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: a memory object is not write qualification.
    const page = helpers.openAddPage(wxStub);
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });
    assert.equal(page.data.mode, "direct");
    page.data.form = Object.assign({}, core.blankForm(), {
      cat: "c_food", name: "直填件", directExpiry: core.toISO(core.addDays(core.today(), 5))
    });
    page.onSave();
    await helpers.tick(8);
    assert.equal(core.getDB().items.length, 1, "已保存第一件");
    assert.equal(page.data.form.name, "", "表单清空（连续录入契约）");
    assert.equal(page.data.mode, "shelf", "根级 mode 随新表单回默认（旧行为：停在 direct）");
    assert.equal(page.data.form.mode, "shelf", "form.mode 同步回默认");
    // 切换不清空其他组（F2.4 零破坏不回归）
    page.data.form.prod = core.toISO(core.today());
    page.data.form.shelfVal = "6";
    page.onTapMode({ currentTarget: { dataset: { mode: "open" } } });
    assert.equal(page.data.form.prod, core.toISO(core.today()), "切换不清空生产组已填值（F2.4）");
    assert.equal(page.data.form.shelfVal, "6", "切换不清空保质期");
  } finally { global.wx = prevWx; }
});
