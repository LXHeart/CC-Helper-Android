/**
 * L1 单测 · 日历边界补位格不可选（2026-10-25 审查批次 3 回归 · CR-016）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/additional-probes.cjs` 的
 * `CALENDAR_BOUNDARY_SELECTABLE` 场景 —— 探针断言的是**旧缺陷行为**
 * （`monthCells(1900, 0)` 里 `1899-12-31` 这格 `disabled === false`，可选）；
 * 这里断言**期望行为**（交接文档 CR-016 验收）：
 *
 * - 每个日历格**同时**检查年份范围 [1900, 9999] 与字段日期规则：
 *   `1900-01` 视图里 1899 年的补位格、`9999-12` 视图里 10000 年的补位格一律 disabled；
 * - 合法补位格（相邻月、年份在界内）保持可用；
 * - 生产 / 开封目标禁止未来、直填目标允许未来的规则**不变**；
 * - 选择处理（`onCalPick`）有独立于格子 `disabled` 标记的防御判读：越界 ISO 不回填、不关层。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const cal = require("../utils/calendar.js");
const helpers = require("./_page-helpers.js");

const yearOf = iso => Number(String(iso).split("-")[0]);

test("CR-016 · 探针场景改写：1900-01 视图里 1899 年的补位格全部 disabled（旧行为：可选）", () => {
  const cells = cal.monthCells(1900, 0, { allowFuture: false });
  assert.equal(cells.length, 42, "仍是 6 行 × 7 列");
  const below = cells.filter(c => yearOf(c.iso) < cal.MIN_YEAR);
  assert.ok(below.length > 0, "1900-01-01 不是周日 → 视图里一定有 1899 年的补位格（否则本断言空转）");
  assert.ok(below.some(c => c.iso === "1899-12-31"), "探针点名的 1899-12-31 必须在补位格里");
  for (const c of below){
    assert.equal(c.disabled, true, c.iso + " 越过年份下界必须 disabled（探针旧行为：false）");
    assert.ok(/\bdisabled\b/.test(c.cls), c.iso + " 的类名必须带 disabled（样式置灰与数据一致）");
  }
  // 本月格（1900 年）是过去日期 → 生产 / 开封目标允许选过去 → 不得被误禁
  const inMonth = cells.filter(c => c.inMonth);
  assert.equal(inMonth.length, 31, "1900 年 1 月 31 天");
  assert.ok(inMonth.every(c => c.disabled === false), "界内的本月格保持可用（不能把整月一起禁掉）");
});

test("CR-016 · 上界：9999-12 视图里 10000 年的补位格 disabled（直填允许未来也不例外）", () => {
  const cells = cal.monthCells(9999, 11, { allowFuture: true });
  const above = cells.filter(c => yearOf(c.iso) > cal.MAX_YEAR);
  assert.ok(above.length > 0, "9999-12-31 之后一定有补位格（否则本断言空转）");
  for (const c of above){
    assert.equal(c.disabled, true, c.iso + " 越过年份上界必须 disabled（旧行为：直填目标下可选，且 ISO 是 5 位年份串）");
  }
  // 界内的格子（9999 年 11 月补位 + 12 月本月）在直填目标下允许未来 → 必须可用
  const inRange = cells.filter(c => yearOf(c.iso) <= cal.MAX_YEAR);
  assert.ok(inRange.length >= 31 + 1, "至少有本月 31 格加上月补位格");
  assert.ok(inRange.every(c => c.disabled === false), "界内格子在直填目标下保持可用（允许未来的规则不变）");
});

test("CR-016 · 字段日期规则不变：生产 / 开封目标禁未来，直填目标允许未来；界内补位格保持可用", () => {
  const today = core.today();
  const todayISO = core.toISO(today);
  const y = today.getFullYear(), m = today.getMonth();
  const prodCells = cal.monthCells(y, m, { allowFuture: false });
  const directCells = cal.monthCells(y, m, { allowFuture: true });
  for (const c of prodCells){
    const expect = c.iso > todayISO;
    assert.equal(c.disabled, expect, "生产目标：" + c.iso + (expect ? " 是未来 → disabled" : " 不是未来 → 可用"));
  }
  assert.ok(directCells.every(c => c.disabled === false), "直填目标：当前月视图全部可用（含未来与相邻月补位）");
  // 相邻月的界内补位格：上月补位一定是过去 → 生产目标下也可用（合法补位格不被误禁）
  const prevPad = prodCells.filter(c => !c.inMonth && c.iso < todayISO);
  if (prevPad.length) assert.ok(prevPad.every(c => c.disabled === false), "上月补位格（过去）在生产目标下可用");
});

test("CR-016 · isSelectable：与格子 disabled 同源的防御判读", () => {
  const todayISO = core.toISO(core.today());
  const tomorrow = core.toISO(core.addDays(core.today(), 1));
  assert.equal(cal.isSelectable("1899-12-31", { allowFuture: false }), false, "年份下界之外");
  assert.equal(cal.isSelectable("10000-01-01", { allowFuture: true }), false, "5 位年份串（上界之外）");
  assert.equal(cal.isSelectable("2026-02-30", { allowFuture: true }), false, "不存在的日历日");
  assert.equal(cal.isSelectable(todayISO, { allowFuture: false }), true, "今天对生产 / 开封可选");
  assert.equal(cal.isSelectable(tomorrow, { allowFuture: false }), false, "明天对生产 / 开封不可选");
  assert.equal(cal.isSelectable(tomorrow, { allowFuture: true }), true, "明天对直填可选");
  assert.equal(cal.isSelectable("1900-01-01", { allowFuture: false }), true, "下界本身可选");
  assert.equal(cal.isSelectable("9999-12-31", { allowFuture: true }), true, "上界本身对直填可选");
});

test("CR-016 · 页面 onCalPick：越界 ISO 即使格子数据被改成可选也不回填、不关层", () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules();
    const page = helpers.openAddPage(wxStub);
    // 直填目标翻到 9999-12（上界）
    page.onTapMode({ currentTarget: { dataset: { mode: "direct" } } });
    page.openCalFor("direct", 9999, 11);
    assert.equal(page.data.calOpen, true);
    const bad = page.data.calCells.filter(c => yearOf(c.iso) > cal.MAX_YEAR);
    assert.ok(bad.length > 0 && bad.every(c => c.disabled), "上界补位格渲染为 disabled");
    page.onCalPick({ currentTarget: { dataset: { iso: bad[0].iso } } });
    assert.equal(page.data.form.directExpiry, "", "disabled 格点击不回填");
    assert.equal(page.data.calOpen, true, "disabled 格点击不关层");
    // 篡改镜像数据：把越界格标成可选 → 防御判读仍拦
    bad[0].disabled = false;
    page.onCalPick({ currentTarget: { dataset: { iso: bad[0].iso } } });
    assert.equal(page.data.form.directExpiry, "", "越界 ISO 不依赖格子 disabled 标记，照样不回填");
    assert.equal(page.data.calOpen, true, "照样不关层");
    // 直填目标：界内的 9999-12-31 可选 → 回填 + 关层
    page.onCalPick({ currentTarget: { dataset: { iso: "9999-12-31" } } });
    assert.equal(page.data.form.directExpiry, "9999-12-31", "界内上界日期对直填可选");
    assert.equal(page.data.calOpen, false, "选中有效日期后关层");

    // 生产目标翻到 1900-01（下界）
    page.onTapMode({ currentTarget: { dataset: { mode: "shelf" } } });
    page.openCalFor("prod", 1900, 0);
    const low = page.data.calCells.filter(c => c.iso === "1899-12-31")[0];
    assert.ok(low && low.disabled, "1899-12-31 渲染为 disabled");
    low.disabled = false;
    page.onCalPick({ currentTarget: { dataset: { iso: "1899-12-31" } } });
    assert.equal(page.data.form.prod, "", "下界之外的日期不回填");
    assert.equal(page.data.calOpen, true, "不关层");
    page.onCalPick({ currentTarget: { dataset: { iso: "1900-01-01" } } });
    assert.equal(page.data.form.prod, "1900-01-01", "下界本身对生产目标可选（过去日期合法）");
    assert.equal(page.data.calOpen, false);

    // 生产目标：未来日期（明天）即使格子被标成可选也拦（字段日期规则的防御）
    page.openCalFor("prod", core.today().getFullYear(), core.today().getMonth());
    const tomorrow = core.toISO(core.addDays(core.today(), 1));
    const tCell = page.data.calCells.filter(c => c.iso === tomorrow)[0];
    if (tCell) tCell.disabled = false;
    page.onCalPick({ currentTarget: { dataset: { iso: tomorrow } } });
    assert.equal(page.data.form.prod, "1900-01-01", "生产日期不得被改成明天");
    assert.equal(page.data.calOpen, true);
  } finally { global.wx = prevWx; }
});
