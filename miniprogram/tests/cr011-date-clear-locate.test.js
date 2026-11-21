/**
 * L1 单测 · 日期可清除 + 隐藏组错误可定位（2026-10-25 审查批次 3 回归 · CR-011）
 * ============================================================================
 * 交接文档 CR-011 是「代码证据确认」（无探针脚本）：`onClearDate()` 未绑定任何 UI、日期不是自由输入；
 * 三组只渲染当前一组 → 隐藏组的半组校验错误藏在没显示的分组里，保存按钮「没反应」且无法就地修正。
 * 这里按交接文档的触发路径与验收断言**期望行为**：
 *
 * - 误选生产日期不填期限 → 切直填填有效到期日 → 保存：**仍被拦**（不以忽略隐藏组校验掩盖），
 *   但界面切到出错的生产组、错误可见；点「清除」清掉误选日期后可保存正确的直填组；
 * - 编辑多组同填的物品，可「清空这一组」移除指定组，**不误删其他组**；
 * - 当前组自己有错 → 不切走；只有分类 / 名称错 → 不切组；
 * - 清除日期同时清掉该字段的「来自语音 / 图片」标记；
 * - WXML 里三组日期都绑了清除入口（`catchtap`，不冒泡到整行的开日历）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");
const W = require("./_wxml-events.js");

const daysAgo = n => core.toISO(core.addDays(core.today(), -n));
const daysLater = n => core.toISO(core.addDays(core.today(), n));

test("CR-011 · 触发路径：隐藏的生产组半组错误 → 保存被拦并切到生产组；清除误选日期后直填组可保存", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: valid save precondition.
    const page = helpers.openAddPage(wxStub);
    page.onTapCat({ currentTarget: { dataset: { id: "c_food" } } });
    page.onNameInput({ detail: { value: "误选生产日期的物品" } });
    // ① 在生产组误选了生产日期（不填保质期）
    page.onOpenCal({ currentTarget: { dataset: { target: "prod" } } });
    page.onCalPick({ currentTarget: { dataset: { iso: daysAgo(3) } } });
    assert.equal(page.data.form.prod, daysAgo(3), "生产日期已选");
    // ② 切到直填组，填一个有效到期日
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });
    page.onOpenCal({ currentTarget: { dataset: { target: "direct" } } });
    page.onCalPick({ currentTarget: { dataset: { iso: daysLater(30) } } });
    assert.equal(page.data.form.directExpiry, daysLater(30));
    assert.equal(page.data.mode, "direct");
    // ③ 保存 → 半组校验**必须仍拦**（不得以忽略隐藏组掩盖），且界面切到出错的生产组
    page.onSave();
    await helpers.tick(4);
    assert.equal(core.getDB().items.length, 0, "半组仍拦下，未保存（不得通过忽略隐藏组校验放行）");
    assert.ok(page.data.err.shelf, "生产组的半组错误存在：" + JSON.stringify(page.data.err));
    assert.equal(page.data.mode, "shelf", "保存失败后切到第一个出错的组（旧行为：停在直填组，错误不可见）");
    assert.equal(page.data.form.mode, "shelf", "form.mode 同步（CR-013 契约）");
    assert.equal(page.data.form.directExpiry, daysLater(30), "切组不清空直填组已填值（F2.4 零破坏）");
    // ④ 清除误选的生产日期 → 回直填组 → 保存成功
    page.onClearDate({ currentTarget: { dataset: { target: "prod" } } });
    assert.equal(page.data.form.prod, "", "生产日期已清除");
    assert.equal(page.data.err.prod, "", "清除后生产日期行错误清掉");
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });
    page.onSave();
    await helpers.tick(6);
    assert.equal(core.getDB().items.length, 1, "清除误选日期后可以保存");
    const it = core.getDB().items[0];
    assert.equal(it.prod, "", "落盘的生产日期为空");
    assert.equal(it.directExpiry, daysLater(30), "落盘的是直填组");
  } finally { global.wx = prevWx; }
});

test("CR-011 · 多组编辑：「清空这一组」移除开封组，生产组原样保留；直填组单字段清除即清组", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    const item = { id: "i_multi", name: "多组物品", cat: "c_food",
      prod: daysAgo(100), shelfVal: 12, shelfUnit: "m",
      openDate: daysAgo(10), openVal: 3, openUnit: "m",
      directExpiry: daysLater(400), note: "", createdAt: 1700000000000, alerted: "", ackAt: null, handledAt: null };
    helpers.resetModules(helpers.baseDB({ items: [item] }));
    await helpers.loadStoredDB(wxStub, core.getDB());
    const page = helpers.openAddPage(wxStub, { id: "i_multi" });
    assert.equal(page.data.editing, true);
    assert.equal(page.data.mode, "shelf", "多组同填 → 编辑态按生产日期");
    assert.equal(page.data.multiGroupHint, true);
    // 切到开封组 → 清空这一组
    page.onTapMode({ currentTarget: { dataset: { mode: "open" } } });
    page.onClearGroup({ currentTarget: { dataset: { group: "open" } } });
    assert.equal(page.data.form.openDate, "", "开封日期清空");
    assert.equal(page.data.form.openVal, "", "开封后期限清空");
    assert.equal(page.data.form.prod, daysAgo(100), "生产日期不受影响（不误删其他组）");
    assert.equal(page.data.form.shelfVal, "12", "保质期不受影响");
    assert.equal(page.data.form.directExpiry, daysLater(400), "直填组不受影响");
    // 直填组：清除日期 = 清整组
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });
    page.onClearDate({ currentTarget: { dataset: { target: "direct" } } });
    assert.equal(page.data.form.directExpiry, "", "直填到期日清空");
    // 保存 → 只剩生产组
    page.onSave();
    await helpers.tick(6);
    const saved = core.getDB().items.filter(x => x.id === "i_multi")[0];
    assert.ok(saved, "编辑保存成功");
    assert.equal(saved.openDate, "", "开封组已移除");
    assert.equal(saved.openVal, "", "开封组已移除（期限）");
    assert.equal(saved.directExpiry, "", "直填组已移除");
    assert.equal(saved.prod, daysAgo(100), "生产组保留");
    assert.equal(saved.shelfVal, 12, "生产组保留（期限）");
    assert.equal(core.getDB().items.length, 1, "编辑不新增物品");
  } finally { global.wx = prevWx; }
});

test("CR-011 · 清空生产组：日期 + 保质期值一起清，开封 / 直填不动；清除同时清「来自语音」标记", () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), {
      cat: "c_food", name: "x", prod: daysAgo(5), shelfVal: "6", shelfUnit: "d",
      openDate: daysAgo(2), openVal: "3", openUnit: "m", directExpiry: daysLater(9)
    });
    page.data.fromVoice = { prod: true, shelf: true, openDate: true, directExpiry: true };
    page.onClearGroup({ currentTarget: { dataset: { group: "shelf" } } });
    assert.equal(page.data.form.prod, "");
    assert.equal(page.data.form.shelfVal, "");
    assert.equal(page.data.form.shelfUnit, "d", "单位保留（不是值，不参与组完整性）");
    assert.equal(page.data.form.openDate, daysAgo(2), "开封组不动");
    assert.equal(page.data.form.openVal, "3");
    assert.equal(page.data.form.directExpiry, daysLater(9), "直填组不动");
    assert.equal(page.data.fromVoice.prod, false, "空字段下不得再挂「来自语音」");
    assert.equal(page.data.fromVoice.shelf, false);
    assert.equal(page.data.fromVoice.openDate, true, "其他组的标记不动");
    page.onClearDate({ currentTarget: { dataset: { target: "open" } } });
    assert.equal(page.data.form.openDate, "");
    assert.equal(page.data.form.openVal, "3", "只清日期不清期限（整组清用 onClearGroup）");
    assert.equal(page.data.fromVoice.openDate, false);
    assert.equal(page.data.fromVoice.directExpiry, true);
  } finally { global.wx = prevWx; }
});

test("CR-011 · 定位规则：当前组自己有错不切走；只有分类 / 名称错不切组；第一个有错的隐藏组按 生产→开封→直填", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    // 当前在直填组且直填本身有错（不存在的日历日），同时生产组也半组 → 留在直填组
    page.data.form = Object.assign({}, core.blankForm(), {
      cat: "c_food", name: "x", mode: "direct", prod: daysAgo(3), directExpiry: "2026-02-30"
    });
    page.data.mode = "direct";
    page.onSave();
    await helpers.tick(2);
    assert.ok(page.data.err.direct && page.data.err.shelf, "两组都报错：" + JSON.stringify(page.data.err));
    assert.equal(page.data.mode, "direct", "当前组自己有错 → 不切走");
    // 只有分类 + 名称错 → 不切组（它们常显）
    page.data.form = Object.assign({}, core.blankForm(), { mode: "open", directExpiry: daysLater(3) });
    page.data.mode = "open";
    page.onSave();
    await helpers.tick(2);
    assert.ok(page.data.err.cat && page.data.err.name, JSON.stringify(page.data.err));
    assert.equal(page.data.mode, "open", "分类 / 名称错不切组");
    // 在直填组，生产组与开封组各自半组 → 切到生产组（顺序第一个）
    page.data.form = Object.assign({}, core.blankForm(), {
      cat: "c_food", name: "x", mode: "direct", shelfVal: "6", openVal: "3", directExpiry: daysLater(3)
    });
    page.data.mode = "direct";
    page.onSave();
    await helpers.tick(2);
    assert.ok(page.data.err.prod && page.data.err.open, JSON.stringify(page.data.err));
    assert.equal(page.data.mode, "shelf", "切到第一个有错的隐藏组（生产）");
    assert.equal(core.getDB().items.length, 0, "全部未保存");
    // 纯函数：locateErrorGroup
    page.data.mode = "shelf";
    assert.equal(page.locateErrorGroup({ open: "x" }), "open");
    assert.equal(page.locateErrorGroup({ direct: "x" }), "direct");
    assert.equal(page.locateErrorGroup({ cat: "x", form: "y" }), "");
    assert.equal(page.locateErrorGroup({ shelf: "x", open: "y" }), "shelf", "当前组有错优先");
  } finally { global.wx = prevWx; }
});

test("CR-011 · WXML：三组日期都有清除入口（catchtap，不冒泡到整行开日历）；生产 / 开封组有「清空这一组」", () => {
  const root = W.loadWxml("pages/add/index.wxml");
  const i18n = require("../i18n/index.js");
  const L = i18n.ns("add");
  assert.equal(L.clearDate, "清除");
  assert.ok(L.clearGroup, "字典里要有 clearGroup");
  const clears = W.findAll(root, n => n.attrs.catchtap === "onClearDate" || n.attrs.bindtap === "onClearDate");
  const targets = clears.map(n => n.attrs["data-target"]).sort();
  assert.deepEqual(targets, ["direct", "open", "prod"], "三组日期各一个清除入口");
  for (const c of clears){
    assert.equal(c.attrs.catchtap, "onClearDate", "清除必须用 catchtap（否则冒泡到整行的 onOpenCal → 一点就开日历）");
    // 它确实嵌在「点整行开日历」的那个元素里 → 冒泡语义必须被阻断
    let p = c.parent, insideDate = false;
    while (p && p.tag !== "#root"){ if (p.attrs.bindtap === "onOpenCal") insideDate = true; p = p.parent; }
    assert.ok(insideDate, "清除入口位于开日历的日期行内（data-target=" + c.attrs["data-target"] + "）");
  }
  const groups = W.findAll(root, n => n.attrs.bindtap === "onClearGroup" || n.attrs.catchtap === "onClearGroup")
    .map(n => n.attrs["data-group"]).sort();
  assert.deepEqual(groups, ["open", "shelf"], "生产组 / 开封组各有「清空这一组」");
  // 冒泡语义：点「清除」只触发 onClearDate，不触发 onOpenCal
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.data.form.prod = daysAgo(1);
    const prodClear = clears.filter(n => n.attrs["data-target"] === "prod")[0];
    const fired = W.tap(page, prodClear);
    assert.deepEqual(fired, ["onClearDate"], "冒泡链只有 onClearDate");
    assert.equal(page.data.form.prod, "", "日期已清");
    assert.equal(page.data.calOpen, false, "没有顺带打开日历");
  } finally { global.wx = prevWx; }
});
