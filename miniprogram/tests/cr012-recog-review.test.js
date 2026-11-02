/**
 * L1 单测 · 识别结果的结构化核对清单（2026-10-25 审查批次 3 回归 · CR-012）
 * ============================================================================
 * 交接文档 CR-012 是「代码证据确认」（无探针脚本）：结果浮层只展示原文 / 结果状态 / 组合期限警告 / 重试，
 * 没有完整的结构化清单（PRD §5.2 F2.7.8 ⑥：「原文只证明听到了什么，证明不了理解成了什么」）。
 * 这里按交接文档验收断言**期望行为**：
 *
 * - 成功 / 部分识别 / 组合期限 / 字段已有值 / 无可用字段五种情形都能核对；
 * - 清单展示：理解成什么、实际回填值、未采用字段及原因、采用的分组；**与最终表单一致**；
 * - 语音与 OCR 两个通道同一结构；
 * - 每一行可点 → 关浮层并定位到表单字段（切组 + 日期字段开日历）；点行**不会**被容器冒泡关掉再丢上下文；
 * - **没有分类建议行**（F2.7.8 ④：不恢复已取消的自动分类能力）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");
const W = require("./_wxml-events.js");

const daysAgo = n => core.toISO(core.addDays(core.today(), -n));
const daysLater = n => core.toISO(core.addDays(core.today(), n));

function stubExtract(raw, fail){
  const ai = require("../utils/ai.js");
  const orig = ai.extract;
  ai.extract = function(){ return fail ? Promise.reject(new Error("extract down")) : Promise.resolve({ raw: raw }); };
  return function restore(){ ai.extract = orig; };
}
const rowOf = (r, key) => r.rows.filter(x => x.key === key)[0];
const KEYS = ["name", "prod", "shelf", "openDate", "openVal", "directExpiry"];

test("CR-012 · 成功识别：每个字段「理解成 / 实际填了 / 原因 / 分组」可核对，且与最终表单一致", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "纯牛奶", prodDate: daysAgo(10), shelfVal: 6, shelfUnit: "m" });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });      // 先停在直填组 → 识别后应切到生产组
    const text = "纯牛奶生产日期" + daysAgo(10) + "保质期6个月";
    page.applyVoice(text, 1200);
    await helpers.tick(4);
    const r = page.data.voiceResult;
    assert.ok(r, "有结果浮层");
    assert.equal(r.kind, "filled");
    assert.equal(r.text, text, "原文照常展示（听到）");
    assert.deepEqual(r.rows.map(x => x.key), KEYS, "清单覆盖六个字段，顺序固定");
    assert.ok(!r.rows.some(x => /cat/i.test(x.key)), "没有分类建议行（F2.7.8 ④）");
    // 已填入的三项
    const f = page.data.form;
    assert.deepEqual([rowOf(r, "name").status, rowOf(r, "name").val], ["filled", "纯牛奶"]);
    assert.deepEqual([rowOf(r, "prod").status, rowOf(r, "prod").val], ["filled", daysAgo(10)]);
    assert.equal(rowOf(r, "shelf").status, "filled");
    assert.equal(rowOf(r, "shelf").val, "6月", "期限带单位展示");
    assert.equal(rowOf(r, "shelf").got, "6月", "理解成也带单位");
    // 与最终表单一致
    assert.equal(f.name, rowOf(r, "name").val);
    assert.equal(f.prod, rowOf(r, "prod").val);
    assert.equal(f.shelfVal, "6"); assert.equal(f.shelfUnit, "m");
    // 未识别到的三项
    for (const k of ["openDate", "openVal", "directExpiry"]){
      assert.equal(rowOf(r, k).status, "none", k + " 未识别到");
      assert.equal(rowOf(r, k).val, "", k + " 表单现值为空");
      assert.ok(rowOf(r, k).reason, k + " 给出原因");
    }
    // 采用的分组
    assert.equal(r.groupKey, "shelf");
    assert.equal(r.groupLabel, page.data.L.modeShelf, "分组名与分段控件逐字同源");
    assert.equal(r.groupChanged, true, "从直填切到了生产组 → 标记已切换");
    assert.equal(page.data.mode, "shelf");
    assert.equal(r.n, 3);
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · 字段已有值（no_field）：理解成的值可见、表单原值不被覆盖、原因写明", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "纯牛奶" });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.onNameInput({ detail: { value: "我的牛奶" } });
    page.applyVoice("纯牛奶", 300);
    await helpers.tick(4);
    const r = page.data.voiceResult;
    assert.equal(r.kind, "no_field");
    const row = rowOf(r, "name");
    assert.equal(row.status, "kept");
    assert.equal(row.got, "纯牛奶", "理解成什么要展示出来");
    assert.equal(row.val, "我的牛奶", "表单现值 = 用户手填的原值（只填空字段）");
    assert.ok(row.reason.indexOf("纯牛奶") >= 0 && row.reason.indexOf("未覆盖") >= 0, "原因写明：" + row.reason);
    assert.equal(page.data.form.name, "我的牛奶", "最终表单未被覆盖");
    assert.equal(r.groupChanged, false, "只识别到名称 → 不动分组");
    assert.equal(r.groupLabel, page.data.L.modeShelf);
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · 组合期限：该字段行标 compound 并说明留空原因；其他字段照常", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract(null, true);                 // 大模型不可用 → 走规则兜底
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.applyVoice("牛奶保质期两年三个月", 500);
    await helpers.tick(4);
    const r = page.data.voiceResult;
    assert.equal(r.compound, true, "组合期限警告仍在");
    const sh = rowOf(r, "shelf");
    assert.equal(sh.status, "compound");
    assert.equal(sh.val, "", "保质期留空");
    assert.ok(sh.reason.indexOf("组合期限") >= 0, "原因说「组合期限」：" + sh.reason);
    assert.deepEqual([rowOf(r, "name").status, rowOf(r, "name").val], ["filled", "牛奶"]);
    assert.equal(page.data.form.shelfVal, "", "表单一致：保质期未填");
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · 无可用字段（not_extracted）：六行全部「未识别到」，仍可核对", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({});
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    // 「250mL」：无汉字 → 规则兜底也抽不出名称；大模型桩返回空对象 → 一个字段都没抽到
    page.applyVoice("250mL", 200);
    await helpers.tick(4);
    const r = page.data.voiceResult;
    assert.equal(r.kind, "not_extracted");
    assert.equal(r.rows.length, 6);
    assert.ok(r.rows.every(x => x.status === "none" && x.val === "" && x.reason), "全部未识别到且有原因");
    assert.equal(r.groupChanged, false);
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · OCR 通道同一结构（部分识别：直填组）", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "药膏", directDate: daysLater(200) });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.applyOcr("药膏 有效期至 " + daysLater(200));
    await helpers.tick(4);
    const r = page.data.ocrResult;
    assert.ok(r && Array.isArray(r.rows), "OCR 结果也有清单");
    assert.deepEqual(r.rows.map(x => x.key), KEYS, "字段集合与语音一致");
    assert.deepEqual([rowOf(r, "directExpiry").status, rowOf(r, "directExpiry").val], ["filled", daysLater(200)]);
    assert.equal(rowOf(r, "directExpiry").group, "direct");
    assert.equal(r.groupKey, "direct");
    assert.equal(r.groupLabel, page.data.L.modeDirect);
    assert.equal(r.groupChanged, true);
    assert.equal(page.data.mode, "direct");
    assert.equal(page.data.form.directExpiry, daysLater(200), "与表单一致");
    assert.equal(rowOf(r, "prod").status, "none");
    assert.equal(page.data.voiceResult, null, "不串到语音浮层");
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · 点一行 → 关浮层（照常反馈）并定位到字段：切组 + 日期字段开日历；名称行只切回表单", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const restore = stubExtract({ name: "酸奶", openDate: daysAgo(1), openVal: 3, openUnit: "m" });
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    page.applyVoice("酸奶开封日期" + daysAgo(1) + "开封后能放3个月", 800);
    await helpers.tick(4);
    assert.equal(page.data.mode, "open");
    // 用户想改「生产日期」这一行（它在生产组、未识别到）
    const r = page.data.voiceResult;
    const prodRow = rowOf(r, "prod");
    page.onReviewRowTap({ currentTarget: { dataset: { key: prodRow.key, group: prodRow.group, src: "voice" } } });
    assert.equal(page.data.voiceResult, null, "浮层已关");
    assert.ok(wxStub.pending.toasts.length === 1 && /请核对后再保存/.test(wxStub.pending.toasts[0]),
      "关浮层照常给「请核对后再保存」反馈：" + JSON.stringify(wxStub.pending.toasts));
    assert.equal(page.data.mode, "shelf", "切到该字段所在的组");
    assert.equal(page.data.form.mode, "shelf");
    assert.equal(page.data.calOpen, true, "日期字段 → 日历直接打开");
    assert.equal(page.data.calTarget, "prod");
    assert.equal(page.data.form.openDate, daysAgo(1), "切组不清空开封组已填值");
    page.onCloseCal();
    // OCR：名称行 → 只关浮层，不切组、不开日历
    page.data.ocrResult = { kind: "filled", n: 1, compound: false, text: "x", rows: [], groupKey: "shelf" };
    page.onReviewRowTap({ currentTarget: { dataset: { key: "name", group: "", src: "ocr" } } });
    assert.equal(page.data.ocrResult, null);
    assert.equal(page.data.mode, "shelf");
    assert.equal(page.data.calOpen, false, "名称行不开日历");
    assert.equal(wxStub.pending.toasts.length, 2, "OCR 关浮层也有反馈");
  } finally { restore(); global.wx = prevWx; }
});

test("CR-012 · WXML：两个结果浮层都渲染清单且每行可点；点行按冒泡语义不会被容器关层再丢上下文", async () => {
  const root = W.loadWxml("pages/add/index.wxml");
  const i18n = require("../i18n/index.js");
  const L = i18n.ns("add");
  for (const k of ["reviewTitle", "reviewGroup", "reviewGroupChanged", "reviewGroupKept", "reviewFilled",
                   "reviewKept", "reviewCompound", "reviewNotFound", "reviewBlank", "reviewTapHint"]){
    assert.ok(L[k], "add 命名空间缺 " + k);
  }
  for (const src of ["voice", "ocr"]){
    const key = src === "voice" ? "voiceResult" : "ocrResult";
    const mask = W.find(root, n => W.hasClass(n, "mask") && n.attrs["wx:if"] === "{{" + key + "}}");
    assert.ok(mask, "找不到 " + key + " 浮层");
    const sheet = W.find(mask, n => W.hasClass(n, "sheet"));
    assert.ok(!/^onClose/.test(sheet.attrs.catchtap || ""), src + " 容器不得把关闭绑成默认动作（否则点清单任一行先关层）");
    assert.ok(mask.attrs.bindtap, src + " 遮罩要能关层（容器不再关 → 必须有别的关闭入口）");
    const rows = W.findAll(sheet, n => n.attrs.catchtap === "onReviewRowTap");
    assert.equal(rows.length, 1, src + " 浮层里有清单行（wx:for 渲染）");
    assert.equal(rows[0].attrs["wx:for"], "{{" + key + ".rows}}", src + " 清单行遍历 " + key + ".rows");
    assert.equal(rows[0].attrs["data-src"], src);
    // 清单内容：理解成 / 原因 / 分组 都要渲染出来（字典里有 ≠ 用户看得见）
    const sheetSrc = JSON.stringify(sheet, (k, v) => (k === "parent" ? undefined : v));
    for (const t of ["item.val", "item.reason", key + ".groupLabel", "L.reviewTitle", "L.reviewTapHint"]){
      assert.ok(sheetSrc.indexOf(t) >= 0, src + " 浮层必须渲染 " + t);
    }
    // 原文仍在（听到 / 读到）
    assert.ok(sheetSrc.indexOf(key + ".text") >= 0, src + " 原文仍展示");
    // 冒泡语义：点一行 → 只触发 onReviewRowTap（catch 阻断），容器 / 遮罩的关闭不再触发
    const wxStub = helpers.makeWxStub();
    const prevWx = global.wx;
    const restore = stubExtract({ name: "牛奶", prodDate: daysAgo(2), shelfVal: 1, shelfUnit: "d" });
    global.wx = wxStub;
    try{
      helpers.resetModules();
      const page = helpers.openAddPage(wxStub);
      if (src === "voice") page.applyVoice("牛奶", 100); else page.applyOcr("牛奶");
      await helpers.tick(4);
      const fired = W.tap(page, rows[0], { key: "prod", group: "shelf", src: src });
      assert.deepEqual(fired, ["onReviewRowTap"], src + " 冒泡链只有 onReviewRowTap");
      assert.equal(page.data.calOpen, true, src + " 定位到生产日期 → 日历打开");
      assert.equal(page.data.calTarget, "prod");
    } finally { restore(); global.wx = prevWx; }
  }
});
