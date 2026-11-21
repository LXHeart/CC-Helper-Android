/**
 * L1 单测 · 共享严格日期校验（2026-10-25 审查批次 2 回归 · CR-003）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `DATE_INVALID_ACCEPTED` 场景 —— 探针断言的是**旧缺陷行为**（`2026-02-30` 通过识别、
 * 回填、校验、落盘，到期日被归一化成另一天）；这里断言**期望行为**：
 *
 * - 共享层（core.js，两端逐字节同源）：`isoFromCn`（中文规则解析）、`normalizeExtracted`
 *   （模型 ISO 归一）、`parseVoiceText`、`validDirectExpiry` 全部走同一份严格判读：
 *   闰年 2/29 接受；2/30、4/31、非闰 2/29 拒绝；
 * - 保存入口（add 页 validate）：生产 / 开封 / 直填**三组**就地上报「该日期不存在」，
 *   不依赖日期选择器保证合法，也不静默把脏值滚成另一天 / 按「未填」落盘；
 * - 合法到期算法不回归（闰年加减仍准确）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");

test("CR-003 · isoFromCn：中文规则解析拒绝不存在的日历日，接受闰年 2/29", () => {
  assert.equal(core.isoFromCn("2026", "2", "30"), "", "2026-02-30 不存在 → 留空");
  assert.equal(core.isoFromCn("2026", "4", "31"), "", "2026-04-31 不存在 → 留空");
  assert.equal(core.isoFromCn("2027", "2", "29"), "", "2027 非闰年 → 2/29 不存在");
  assert.equal(core.isoFromCn("2100", "2", "29"), "", "2100 被 100 整除且不被 400 整除 → 非闰年");
  assert.equal(core.isoFromCn("2028", "2", "29"), "2028-02-29", "2028 闰年 → 2/29 接受");
  assert.equal(core.isoFromCn("2024", "2", "29"), "2024-02-29", "2024 闰年 → 2/29 接受");
  assert.equal(core.isoFromCn("2000", "2", "29"), "2000-02-29", "2000 被 400 整除 → 闰年");
  assert.equal(core.isoFromCn("2026", "4", "30"), "2026-04-30", "正常的 4/30 接受");
  assert.equal(core.isoFromCn("2026", "13", "1"), "", "月 13 拒绝（既有规则不回归）");
});

test("CR-003 · normalizeExtracted：模型 ISO 与中文日期同样走严格判读", () => {
  assert.equal(core.normalizeExtracted({ prodDate: "2026-02-30" }).prod, "", "模型给 2026-02-30 → 拒");
  assert.equal(core.normalizeExtracted({ prodDate: "2026-04-31" }).prod, "", "模型给 2026-04-31 → 拒");
  assert.equal(core.normalizeExtracted({ openDate: "2027-2-29" }).openDate, "", "非闰 2/29（未补零写法）→ 拒");
  assert.equal(core.normalizeExtracted({ prodDate: "2028-02-29" }).prod, "2028-02-29", "闰 2/29 → 接受");
  assert.equal(core.normalizeExtracted({ prodDate: "2026年2月30日" }).prod, "", "模型给中文 2/30 → 拒");
  assert.equal(core.normalizeExtracted({ directDate: "2026-02-30" }).direct, "", "直填组同样拒");
  // 抽出计数：被拒的字段不计数（not_extracted 判定不受影响）
  const r = core.normalizeExtracted({ prodDate: "2026-02-30" });
  assert.equal(r.extracted, 0, "拒掉的字段不计入抽出计数");
});

test("CR-003 · parseVoiceText：语音规则解析不再产出非法日期", () => {
  const p = core.parseVoiceText("牛奶生产日期2026年2月30日保质期6个月");
  assert.equal(p.prod, "", "2026年2月30日 → 不产出");
  assert.equal(p.shelfVal, 6, "期限值不受影响");
  const ok = core.parseVoiceText("牛奶生产日期2028年2月29日保质期6个月");
  assert.equal(ok.prod, "2028-02-29", "闰年 2/29 正常产出");
});

test("CR-003 · validDirectExpiry：直填判读保持严格（闰 2/29 过，2/30 拒）", () => {
  assert.equal(core.validDirectExpiry("2026-02-30"), null);
  assert.equal(core.validDirectExpiry("2027-02-29"), null);
  assert.equal(core.toISO(core.validDirectExpiry("2024-02-29")), "2024-02-29");
  assert.equal(core.validDirectExpiry("2026-02-28").getDate(), 28);
});

test("CR-003 · 探针场景改写：识别返回 2026-02-30 → 回填不到表单、保存不落库、不变成另一天", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    ai.extract = function(){ return Promise.resolve({ raw: { name: "测试牛奶", prodDate: "2026-02-30", shelfVal: 1, shelfUnit: "d" } }); };
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "c_food" });
    page.applyVoice("测试牛奶生产日期2026年2月30日保质期1天", 0);
    await helpers.tick(3);
    // 期望行为 ①：非法日期**不回填**（探针旧行为：回填了 2026-02-30 且 validate 通过）
    assert.equal(page.data.form.prod, "", "非法 prodDate 不得回填进表单");
    assert.equal(page.data.form.name, "测试牛奶", "名称照常回填（只填空字段不回归）");
    assert.equal(page.data.form.shelfVal, "1", "期限照常回填");
    // 期望行为 ②：即便脏值经其他路径进了表单，保存入口也拦下（不依赖选择器 / 回填的善意）
    page.data.form.prod = "2026-02-30";
    assert.equal(page.validate(), false, "脏生产日期必须被拦");
    assert.equal(page.lastErr.prod, "该日期不存在", "行内提示「该日期不存在」");
    page.onSave();
    await helpers.tick(3);
    assert.equal(core.getDB().items.length, 0, "不得落库");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-003 · 保存入口三组统一：直填 / 开封的非法日历日就地上报，不静默清组", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    const L = require("../i18n/index.js").ns("add");
    // 直填组
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "直填脏值", directExpiry: "2026-02-30" });
    assert.equal(page.validate(), false);
    assert.equal(page.lastErr.direct, L.errDirectInvalid, "直填脏值 → 「该日期不存在」（不再是组级「至少填一组」）");
    assert.equal(page.lastErr.form, undefined, "同组只报一条，不叠组级提示");
    page.onSave();
    await helpers.tick(3);
    assert.equal(core.getDB().items.length, 0, "直填脏值不得入库");
    // 开封组
    page.saving = false;
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "开封脏值", openDate: "2026-02-30", openVal: "6" });
    assert.equal(page.validate(), false);
    assert.equal(page.lastErr.open, L.errOpenInvalid, "开封脏值 → 「该日期不存在」");
    // 生产组的「未来」优先级不被破坏：合法日历日 + 未来 → 仍是「不能晚于今天」
    const future = core.toISO(core.addDays(core.today(), 30));
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "未来件", prod: future, shelfVal: "6" });
    assert.equal(page.validate(), false);
    assert.equal(page.lastErr.prod, L.errProdFuture, "合法日期的未来值仍报「不能晚于今天」");
  } finally { global.wx = prevWx; }
});

test("CR-003 · 合法到期算法不回归：闰年生产日 + 期限仍准确", () => {
  // 2028-02-29 + 1 天 → 2028-03-01（不是 2/30、也不漂移）
  assert.equal(core.toISO(core.calcExpiry("2028-02-29", 1, "d")), "2028-03-01");
  // 2028-02-28 + 1 月 → 月末对齐 2028-03-28
  assert.equal(core.toISO(core.calcExpiry("2028-02-28", 1, "m")), "2028-03-28");
  // 2027 非闰年 2 月底 + 1 月 → 2027-03-28
  assert.equal(core.toISO(core.calcExpiry("2027-02-28", 1, "m")), "2027-03-28");
  // 探针里被归一化的旧例：2026-02-30 本就不该存在 —— 现在 calcExpiry 收不到它（入口已拦），
  // 但防御性断言：即便直接调，也不会静默产出「另一天」的假日期（fromISO 滚动是既定行为，
  // 这里锁的是**入口不放入**，由上面三条用例保证）。
  assert.equal(core.validDirectExpiry("2026-02-30"), null);
});

test("CR-003 · 两端同源：miniprogram 与 prototype 的 core.js 逐字节一致", () => {
  const fs = require("node:fs");
  const path = require("node:path");
  const a = fs.readFileSync(path.join(helpers.ROOT, "utils", "core.js"));
  const b = fs.readFileSync(path.join(helpers.ROOT, "..", "prototype", "core.js"));
  assert.ok(a.equals(b), "共享严格校验必须两端逐字节一致（prototype/core.js 是同一份）");
});
