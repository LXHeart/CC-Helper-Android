/**
 * L1 单测 · 日历翻月不关层（2026-10-25 审查批次 3 回归 · CR-004）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/l2.log` 的 C9 实际点击探针
 * （`CALENDAR_PROBE {"beforeMonth":9,"afterMonth":8,"open":false}` —— 探针断言的是**旧缺陷行为**：
 *   翻月按钮 `bindtap` 处理完后冒泡到容器 `catchtap="onCloseCal"` → 月份变了、层也关了）；
 * 这里按**微信事件语义**（bind 冒泡 / catch 阻断，见 `_wxml-events.js`）在真实 WXML 节点树上
 * 模拟 tap，断言**期望行为**（交接文档 CR-004 验收）：
 *
 * - 连续翻月保持打开；点标题 / 星期表头 / 容器空白不关闭；
 * - 关闭**只**由三处触发：遮罩、「关闭」按钮、选中一个有效日期；
 * - 选中日期正确回填；禁用日期点击不意外关闭、不回填。
 *
 * ⚠️ 这是**冒泡路径证明**，不替代开发者工具的真实点击走查（那一项单独记录）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");
const W = require("./_wxml-events.js");

function calendarTree(){
  const root = W.loadWxml("pages/add/index.wxml");
  const mask = W.find(root, n => n.tag === "view" && W.hasClass(n, "mask") && n.attrs["wx:if"] === "{{calOpen}}");
  assert.ok(mask, "找不到日历遮罩（class=mask 且 wx:if={{calOpen}}）");
  const sheet = W.find(mask, n => W.hasClass(n, "sheet") && W.hasClass(n, "cal"));
  assert.ok(sheet, "找不到日历容器（class=sheet cal）");
  const navs = W.findAll(sheet, n => W.hasClass(n, "cal-nav"));
  const prev = navs.filter(n => n.attrs["data-delta"] === "-1")[0];
  const next = navs.filter(n => n.attrs["data-delta"] === "1")[0];
  const title = W.find(sheet, n => W.hasClass(n, "cal-title"));
  const weekday = W.find(sheet, n => W.hasClass(n, "cd-wd"));
  const cell = W.find(sheet, n => n.attrs.bindtap === "onCalPick" || n.attrs.catchtap === "onCalPick");
  const closeBtn = W.find(sheet, n => W.hasClass(n, "cal-ok"));
  for (const [k, v] of Object.entries({ prev, next, title, weekday, cell, closeBtn })) assert.ok(v, "日历里找不到 " + k);
  return { root, mask, sheet, prev, next, title, weekday, cell, closeBtn };
}

function openProdCal(wxStub){
  helpers.resetModules();
  const page = helpers.openAddPage(wxStub);
  page.onOpenCal({ currentTarget: { dataset: { target: "prod" } } });
  assert.equal(page.data.calOpen, true, "日历已打开");
  return page;
}

test("CR-004 · 静态：容器的 catchtap 不再是 onCloseCal，且该处理函数不动 calOpen", () => {
  const t = calendarTree();
  assert.notEqual(t.sheet.attrs.catchtap, "onCloseCal", "容器 catchtap 不得绑关闭动作（探针旧行为）");
  assert.ok(t.sheet.attrs.catchtap, "容器必须有 catchtap（否则点容器空白会冒泡到遮罩 → 关层）");
  assert.equal(t.sheet.attrs.bindtap, undefined, "容器不得用 bindtap（必须阻断冒泡）");
  assert.equal(t.mask.attrs.bindtap, "onCloseCal", "遮罩是关闭入口之一");
  assert.equal(t.closeBtn.attrs.bindtap || t.closeBtn.attrs.catchtap, "onCloseCal", "「关闭」按钮是关闭入口之一");
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    const page = openProdCal(wxStub);
    const snap = JSON.stringify({ y: page.data.calYear, m: page.data.calMonth, cells: page.data.calCells.length });
    page[t.sheet.attrs.catchtap]({ currentTarget: { dataset: {} } });
    assert.equal(page.data.calOpen, true, "容器处理函数只阻断冒泡，不关层");
    assert.equal(JSON.stringify({ y: page.data.calYear, m: page.data.calMonth, cells: page.data.calCells.length }), snap,
      "容器处理函数不改日历状态");
  } finally { global.wx = prevWx; }
});

test("CR-004 · 探针场景改写：按微信冒泡语义连续翻月，日历保持打开（旧行为：月份变了同时 calOpen=false）", () => {
  const t = calendarTree();
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    const page = openProdCal(wxStub);
    const y0 = page.data.calYear, m0 = page.data.calMonth;
    // 上一月
    let fired = W.tap(page, t.prev);
    assert.ok(fired[0] === "onCalShift", "翻月按钮自己的处理函数先执行，实得 " + fired.join(">"));
    assert.ok(fired.indexOf("onCloseCal") < 0, "冒泡链上不得出现 onCloseCal，实得 " + fired.join(">"));
    assert.equal(page.data.calOpen, true, "翻到上一月后日历仍打开（探针旧行为：false）");
    const expect1 = (m0 === 0) ? { y: y0 - 1, m: 11 } : { y: y0, m: m0 - 1 };
    assert.deepEqual({ y: page.data.calYear, m: page.data.calMonth }, expect1, "月份确实往前翻了一格");
    // 连续再翻两次上一月
    W.tap(page, t.prev); W.tap(page, t.prev);
    assert.equal(page.data.calOpen, true, "连续翻月仍打开");
    // 下一月翻回
    for (let i = 0; i < 3; i++) W.tap(page, t.next);
    assert.equal(page.data.calOpen, true, "翻回后仍打开");
    assert.deepEqual({ y: page.data.calYear, m: page.data.calMonth }, { y: y0, m: m0 }, "翻回原月");
    // 点标题 / 星期表头 / 容器空白 → 都不关
    fired = W.tap(page, t.title);
    assert.ok(fired.indexOf("onCloseCal") < 0 && page.data.calOpen === true, "点标题不关层，链 " + fired.join(">"));
    fired = W.tap(page, t.weekday);
    assert.ok(fired.indexOf("onCloseCal") < 0 && page.data.calOpen === true, "点星期表头不关层，链 " + fired.join(">"));
    fired = W.tap(page, t.sheet);
    assert.ok(fired.indexOf("onCloseCal") < 0 && page.data.calOpen === true, "点容器空白不关层，链 " + fired.join(">"));
  } finally { global.wx = prevWx; }
});

test("CR-004 · 关闭只由三处触发：遮罩 / 关闭按钮 / 选中有效日期；禁用日期不关闭不回填", () => {
  const t = calendarTree();
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    // ① 遮罩
    let page = openProdCal(wxStub);
    let fired = W.tap(page, t.mask);
    assert.deepEqual(fired, ["onCloseCal"], "点遮罩 → 只触发 onCloseCal");
    assert.equal(page.data.calOpen, false, "遮罩关层");
    // ② 关闭按钮
    page = openProdCal(wxStub);
    fired = W.tap(page, t.closeBtn);
    assert.ok(fired[0] === "onCloseCal", "关闭按钮自己的处理函数先执行，实得 " + fired.join(">"));
    assert.equal(page.data.calOpen, false, "关闭按钮关层");
    // ③ 禁用日期（生产目标：明天是未来 → disabled）
    page = openProdCal(wxStub);
    const todayISO = core.toISO(core.today());
    const tomorrow = core.toISO(core.addDays(core.today(), 1));
    const disabledCell = page.data.calCells.filter(c => c.iso === tomorrow)[0];
    // 月末时明天可能不在当前视图的 42 格内 → 退而取视图里第一格 disabled 的
    const dis = disabledCell || page.data.calCells.filter(c => c.disabled)[0];
    if (dis){
      fired = W.tap(page, t.cell, { iso: dis.iso });
      assert.ok(fired[0] === "onCalPick" && fired.indexOf("onCloseCal") < 0, "禁用格链 " + fired.join(">"));
      assert.equal(page.data.calOpen, true, "点禁用日期不意外关闭");
      assert.equal(page.data.form.prod, "", "禁用日期不回填");
    }
    // ④ 有效日期（今天）→ 回填 + 关层
    const okCell = page.data.calCells.filter(c => c.iso === todayISO)[0];
    assert.ok(okCell && !okCell.disabled, "今天在当前视图内且可选");
    fired = W.tap(page, t.cell, { iso: todayISO });
    assert.ok(fired[0] === "onCalPick", "选中日期走 onCalPick");
    assert.equal(page.data.form.prod, todayISO, "选中日期正确回填到生产日期");
    assert.equal(page.data.calOpen, false, "选中有效日期后关层");
  } finally { global.wx = prevWx; }
});

test("CR-004 · 页面上再没有任何弹层容器把「关闭」绑成 catchtap 的默认动作", () => {
  const root = W.loadWxml("pages/add/index.wxml");
  const sheets = W.findAll(root, n => W.hasClass(n, "sheet"));
  assert.ok(sheets.length >= 4, "添加页至少有日历 / 录音 / 示例 / 结果 4 类浮层容器，实得 " + sheets.length);
  for (const s of sheets){
    const h = s.attrs.catchtap || "";
    assert.ok(!/^onClose/.test(h),
      "浮层容器 class=\"" + s.attrs["class"] + "\" 的 catchtap=" + JSON.stringify(h) +
      " 把关闭绑成了容器默认动作 → 内部任何 bindtap 元素处理完都会把层关掉（CR-004 同类病）");
  }
});
