/**
 * T-ledger-001 · 记账本轮增量的**页面层回归**（D-200 / D-201 / D-206）
 * ============================================================================
 * 覆盖本轮改动的可观察行为：
 * - 首页：摘要卡**不绑跳转** / 唯一主操作 / 往月入口**前置** / 上月支出判据（expenseFen > 0）；
 * - 记一笔：备注**弹窗**（取消·遮罩·确定·空文本·上限截断）/ 缺项原因顺序（金额 → 分类）；
 * - 统计：逐月浏览**边界三情形**（最早月 / 相邻月不可达 / 「查看有账月份」显式恢复）
 *   + 趋势**以所选月为基准**；
 * - 详情：主编辑次删除（静态结构）+ 删除后回来源；
 * - 记账设置：B3 两行（本机账目数量 / 备份说明，**不承诺恢复**）。
 *
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」。
 * ⚠️ **相对当前月构造数据**（`ledger.todayISO()`）→ 断言不随跑测日期漂移。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");

const core = require("../utils/core.js");
const ledger = require("../utils/ledger.js");
const i18n = require("../i18n/index.js");
const ledgerData = require("../i18n/ledger-data.js");
const { makeWxStub, loadPage, stubGetApp } = require("./_page-helpers.js");

const MINI = path.resolve(__dirname, "..");
const L = i18n.ns("ledger");

/* ------------------------------------------------------------------ 夹具 */

/** 当前月 / 往前若干月（`YYYY-MM`）。 */
const CUR = ledger.monthKey(ledger.todayISO());
/** 往前 n 个月的 `YYYY-MM`。 */
function back(n){ return ledger.monthKey(ledger.addMonthsISO(CUR + "-01", -n)); }
/** 往后 n 个月的 `YYYY-MM`。 */
function fwd(n){ return ledger.monthKey(ledger.addMonthsISO(CUR + "-01", n)); }

/** 造一条账目（**字段照契约 §3.3 逐字**）。 */
function E(id, type, amountFen, categoryId, date, over){
  return Object.assign({
    id: id, type: type, amountFen: amountFen, categoryId: categoryId,
    date: date, note: "", source: "manual", edited: false, rawText: "", createdAt: 1
  }, over || {});
}

/** 只含记账所需字段的库。 */
function dbWith(entries){
  return {
    schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: false, deviceId: "d-test-00000001",
    categories: [], items: [], lastCategory: null, lastShelfByCat: {},
    weights: [], weightSettings: {}, ledgerEntries: entries
  };
}

/** 给页面用的 wx 桩（记账这六页要用的都在这儿）。 */
function wxStub(){
  const w = makeWxStub();
  w.pending.navs = [];
  w.navigateTo = function(a){ w.pending.navs.push({ type: "navigateTo", url: a.url }); };
  w.redirectTo = function(a){ w.pending.navs.push({ type: "redirectTo", url: a.url }); };
  w.reLaunch = function(a){ w.pending.navs.push({ type: "reLaunch", url: a.url }); };
  w.navigateBack = function(a){ w.pending.navs.push({ type: "navigateBack" }); };
  w.nextTick = function(fn){ fn(); };
  w.createSelectorQuery = function(){
    return { in(){ return this; }, select(){ return this; }, fields(){ return this; },
      exec(cb){ cb([]); } };
  };
  return w;
}

/** 装载一个记账页面（**onLoad 同步可达**：ready 桩是同步兑现的）。 */
function openPage(rel, entries, query){
  global.wx = wxStub();
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  core.setDB(dbWith(entries || []));
  const page = loadPage(rel);
  page.onLoad(query || {});
  return page;
}

/* ================================================================ 首页（F-01） */

test("首页 · 摘要卡**不绑跳转**，只有卡内那个明确的「查看统计」按钮能跳（F-01-AC-07 / F01-B8）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/index.wxml"), "utf8");
  // 摘要卡那一行（class="card sum-card"）里**不允许**出现 bindtap。
  const m = /<view[^>]*class="card sum-card"[^>]*>/.exec(wxml);
  assert(m, "首页找不到摘要卡（class=\"card sum-card\"）");
  assert(!/bindtap/.test(m[0]),
    "摘要卡整卡绑了跳转 → 点金额/背景会跳统计（F-01-AC-07：数字与背景不可点）：" + m[0]);
  // 「查看统计」按钮本身**必须**能点。
  assert(/class="card-more"[^>]*bindtap="onSummary"/.test(wxml),
    "摘要卡里的「查看统计」按钮没有 bindtap → 用户没有进入统计的明确出口");
});

test("首页 · 唯一主操作是整宽「记一笔」，识别两入口是次级（D-200）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/index.wxml"), "utf8");
  assert(/class="quick-item quick-primary"[^>]*bindtap="onAddManual"/.test(wxml),
    "首页没有整宽主按钮（quick-primary）→ 主操作不唯一");
  assert(/class="quick-item \{\{voiceOff \? 'quick-off' : ''\}\}"[^>]*bindtap="onVoice"/.test(wxml),
    "首页的「说一句」不是次级按钮");
  assert(/class="quick-item \{\{imageOff \? 'quick-off' : ''\}\}"[^>]*bindtap="onImage"/.test(wxml),
    "首页的「拍一张」不是次级按钮");
  // 缺密钥 → 共享原因 + 可点的「去设置」。
  assert(/bindtap="onGoKeySetting"/.test(wxml), "缺密钥时没有「去设置」出口");
});

test("首页 · 往月入口**在列表之前**（D-200 / F-01-AC-11）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/index.wxml"), "utf8");
  const headAt = wxml.indexOf('class="list-head"');
  const listAt = wxml.indexOf('list-card');
  const moreAt = wxml.indexOf('bindtap="onToStats"');
  assert(headAt > 0 && listAt > 0 && moreAt > 0, "首页缺了列表标题行或往月入口");
  assert(moreAt < listAt,
    "往月入口出现在列表之后 → 长列表要滚到尾部才找得到（F-01-AC-11）");
  assert(headAt < listAt, "「本月明细 · N 笔」标题行不在列表之前");
});

test("首页 · 上月支出只在**上月确有支出**时出现（F-01-AC-16 · 判据 = expenseFen > 0）", () => {
  // 上月**只有收入** → 不写「上月支出 ¥0.00」（上月没支出 → 整行不显示）。
  const page = openPage("pages/ledger/index.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "income", 5000, "salary", back(1) + "-05")
  ]);
  assert.equal(page.data.summary.prevText, "",
    "上月只有收入时仍写了「上月支出」行：" + page.data.summary.prevText);

  // 上月**有支出** → 出现「上月支出 ¥X」。
  const page2 = openPage("pages/ledger/index.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("c", "expense", 2340, "food", back(1) + "-05")
  ]);
  assert(page2.data.summary.prevText.indexOf("23.40") >= 0,
    "上月有支出却没显示上月支出金额：" + page2.data.summary.prevText);
});

test("首页 · 摘要写明月份、结余口径与笔数（D-200 / F-01 §入口与交互 2）", () => {
  const page = openPage("pages/ledger/index.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "income", 5000, "salary", CUR + "-03")
  ]);
  assert(page.data.monthText.indexOf(String(Number(CUR.slice(0, 4)))) >= 0,
    "摘要头没有写明当前年月：" + page.data.monthText);
  assert(page.data.summary.countText.indexOf("2") >= 0,
    "摘要笔数不是全部收支笔数：" + page.data.summary.countText);
  assert(ledgerData.home.balanceNote.indexOf("不代表账户余额") >= 0,
    "结余口径说明没写「不代表账户余额」");
});

/* ================================================================ 记一笔（F-02） */

test("记一笔 · 备注弹窗：取消 / 遮罩**不写表单**，原备注保持不变（F-02-AC-22）", () => {
  const page = openPage("pages/ledger/add.js", []);
  page.setData({ "form.note": "A" });
  page.onOpenNote();
  assert.equal(page.data.noteDialogOpen, true, "备注弹窗没打开");
  assert.equal(page.data.noteDraft, "A", "弹窗起稿不是表单里的值");
  page.onNoteDraftInput({ detail: { value: "B" } });
  assert.equal(page.data.noteDraft, "B", "临时值没进弹窗");
  assert.equal(page.data.form.note, "A", "临时值写进了表单（取消语义被破坏）");
  page.onCancelNote();
  assert.equal(page.data.noteDialogOpen, false, "取消后弹窗还开着");
  assert.equal(page.data.form.note, "A", "取消后表单备注被改了");
  assert.equal(page.data.noteDraft, "", "取消后临时值残留");
  // 重新打开 → 读到的还是表单里的值（**不残留 B** · F-02-AC-22）。
  page.onOpenNote();
  assert.equal(page.data.noteDraft, "A", "重新打开弹窗读到了残留的临时值");
});

test("记一笔 · 备注弹窗：确定才写表单；确定空文本 = 清备注；**保存才落库**（F-02-AC-23）", () => {
  const page = openPage("pages/ledger/add.js", []);
  page.setData({ "form.note": "A" });
  page.onOpenNote();
  page.onNoteDraftInput({ detail: { value: "B" } });
  page.onConfirmNote();
  assert.equal(page.data.form.note, "B", "确定没有更新表单");
  assert.equal(page.data.noteDialogOpen, false, "确定后弹窗还开着");
  // 确定空文本 → 清掉备注。
  page.onOpenNote();
  page.onNoteDraftInput({ detail: { value: "" } });
  page.onConfirmNote();
  assert.equal(page.data.form.note, "", "确定空文本没有清掉备注");
  // ⚠️ **只更新表单**：落库由「保存账目」负责 → 这里账目集合必须还是空的。
  assert.equal(core.getDB().ledgerEntries.length, 0, "弹窗确定竟然写了库");
});

test("记一笔 · 备注上限：`LEDGER_NOTE_MAX` 截断并提示（F-02-AC-14 · 截断行为不回归）", () => {
  const page = openPage("pages/ledger/add.js", []);
  page.onOpenNote();
  const long = "字".repeat(60);
  page.onNoteDraftInput({ detail: { value: long } });
  assert.equal(page.data.noteDraft.length, ledger.LEDGER_NOTE_MAX,
    "超长备注没有截断到 LEDGER_NOTE_MAX");
  assert(global.wx.pending.toasts.length > 0, "截断没有当场提示");
  assert(global.wx.pending.toasts[global.wx.pending.toasts.length - 1].indexOf("50") >= 0,
    "截断提示里没写上限");
  assert.equal(page.data.form.note, "", "截断时写了表单");
});

test("记一笔 · 缺项原因在按钮旁：先金额、再分类（**按钮固定叫「保存账目」** · F-02-AC-16）", () => {
  const page = openPage("pages/ledger/add.js", []);
  // ① 全空 → 先说金额。
  assert.equal(page.data.saveReason, L.err.amount_empty,
    "金额分类都空时缺项原因不是「请输入金额」：" + page.data.saveReason);
  assert.equal(page.data.canSave, false, "缺项时保存按钮可点");
  // ② 填了金额、还没选分类 → 说分类。
  page.onAmountInput({ detail: { value: "38.50" } });
  assert.equal(page.data.saveReason, L.err.category_invalid,
    "金额填了、分类没选时缺项原因不是「请选择分类」：" + page.data.saveReason);
  // ③ 都齐了 → 显示「确认金额、分类和日期后保存」。
  page.setData({ "form.categoryId": "food" });
  page.refresh();
  assert.equal(page.data.saveReason, L.add.saveHint,
    "条件齐了之后的缺项原因不对：" + page.data.saveReason);
  assert.equal(page.data.canSave, true, "条件齐了但保存按钮不可点");
  // ④ 保存按钮**固定叫「保存账目」**（D-200）。
  assert.equal(L.add.save, "保存账目", "保存按钮的文案不是「保存账目」：" + L.add.save);
});

test("记一笔 · 缺密钥时「去设置」进的是设置中心的**通用**组（F-02-AC-21 / D-210）", () => {
  const page = openPage("pages/ledger/add.js", []);
  page.onGoSetting();
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert.equal(nav.type, "navigateTo", "去设置不是 navigateTo（设置页不再是 tab 页）");
  assert.equal(nav.url, "/pages/settings/index?focus=common",
    "去设置没有指向设置中心通用组：" + nav.url);
});

/* ================================================================ 统计（F-05 / D-201） */

test("统计 · 逐月浏览边界：正常范围 = [最早有账月, 当前月]（F-05-AC-07 / AC-08）", () => {
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "expense", 1000, "food", back(2) + "-02")
  ]);
  // 最早有账月 = back(2)。
  assert.equal(page.data.earliestKey, back(2), "最早有账月算错了");
  // 当月：上一月可去，下一月不可去（不能翻到未来月）。
  assert.equal(page.data.canPrev, true, "当月的上一月（在范围内）却禁用了");
  assert.equal(page.data.canNext, false, "当月的下一月（未来月）却可用了");
  // 往回翻到 back(1)：两边都可用。
  page.onPrevMonth();
  assert.equal(page.data.monthKey, back(1), "没有恰好翻一个自然月");
  assert.equal(page.data.canPrev, true, "back(1) 的上一月 = back(2) = 最早有账月，应可用");
  assert.equal(page.data.canNext, true, "back(1) 的下一月 = 当月，应可用");
  // 翻到最早有账月：上一月越界 → 禁用。
  page.onPrevMonth();
  assert.equal(page.data.monthKey, back(2), "没有翻到最早有账月");
  assert.equal(page.data.canPrev, false, "最早有账月的上一月越界却可用了");
  assert.equal(page.data.canNext, true, "最早有账月的下一月应可用");
});

test("统计 · D-201 情形①：最早月被移走后**保留原月**，相邻月**箭头禁用**（F-05-AC-08）", () => {
  // 全库只剩当月那一条（最早 7 月那条被改到 11 月的等效场景）。
  const page = openPage("pages/ledger/stats.js", [ E("a", "expense", 1000, "food", CUR + "-02") ]);
  // 模拟「用户当时停在更早的月份」（页实例状态保留 → 渲染仍是那个月）。
  page.setData({ monthKey: back(4) });
  page.render();
  assert.equal(page.data.monthKey, back(4), "保留月被静默换掉了（不许静默跳月）");
  assert.equal(page.data.canPrev, false, "保留月的上一月越界却可用了");
  assert.equal(page.data.canNext, false, "保留月的下一月越界却可用了");
  assert.equal(page.data.monthEmpty, true, "保留月应显示空态（不是假数据）");
  assert.equal(page.data.needsRecovery, true, "没有给「查看有账月份」的显式出口");
});

test("统计 · D-201 情形②：相邻月不可达时**不静默跳月**，只给一句话（F-05-AC-08）", () => {
  const page = openPage("pages/ledger/stats.js", [ E("a", "expense", 1000, "food", CUR + "-02") ]);
  page.setData({ monthKey: back(4) });
  page.render();
  global.wx.pending.toasts.length = 0;
  page.onNextMonth();
  assert.equal(page.data.monthKey, back(4), "越界时仍然跳了月（静默跳月）");
  assert.equal(global.wx.pending.toasts.length, 1, "越界时没有给一句话");
  assert.equal(global.wx.pending.toasts[0], L.stats.noNextOut, "越界提示文案不对");
});

test("统计 · D-201 情形③：「查看有账月份」**显式**恢复到最早有账月，收支类型不变（F-05-AC-13 / AC-18）", () => {
  // 全库最早有账月 = 当月，且**那个月只有支出**（恢复过去后收入侧是空的）。
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 1000, "food", CUR + "-02")
  ]);
  page.setData({ monthKey: back(4), type: ledger.LEDGER_TYPE_INCOME });
  page.render();
  assert.equal(page.data.needsRecovery, true, "没有恢复出口");
  page.onViewHasMonth();
  assert.equal(page.data.monthKey, CUR, "恢复动作没有跳到全库最早有账月");
  assert.equal(page.data.type, ledger.LEDGER_TYPE_INCOME,
    "恢复动作把收支类型也换掉了（应保持不变）");
  // 那边只有支出 → 仍显示**收入空态**（不自动切到有账的类型 · F-05-AC-18）。
  assert.equal(page.data.typeEmpty, true, "恢复后没有显示收入空态");
});

test("统计 · 趋势**以所选月为基准**（所选月 + 向前 5 个自然月 · F-05-AC-06 / D-200）", () => {
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "expense", 120000, "food", back(1) + "-02")   // 1200.00 元
  ]);
  // 翻到上一个月 → 趋势窗口应当是 [上上月-4 … 上个月]，共 6 格。
  page.onPrevMonth();
  const sel = back(1);
  assert.equal(page.data.trend.length, 6, "趋势不是 6 格");
  assert.equal(page.data.trend[5].key, sel, "趋势最后一格不是所选月");
  assert.equal(page.data.trend[0].key, back(6), "趋势第一格不是所选月往前 5 个自然月");
  // 选中的那一格高亮。
  assert.equal(page.data.trend.filter(function(t){ return t.on; }).length, 1,
    "趋势里高亮的格子不是 1 个");
  assert.equal(page.data.trend[5].on, true, "高亮的不是所选月");
});

test("统计 · 趋势柱标：1200 元 → `1.2k`（**不是 12k**）且写明 k = 千元（F-05-AC-17）", () => {
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 120000, "food", CUR + "-02")     // 1200.00 元
  ]);
  const cur = page.data.trend[page.data.trend.length - 1];
  assert.equal(cur.valueText, "1.2k", "1200 元的缩写不对：" + cur.valueText);
  assert(page.data.trendRangeText.indexOf("k = 千元") >= 0,
    "趋势区没写明 k = 千元：" + page.data.trendRangeText);
  // 完整金额在趋势说明里可读（缩写之外还有原文）。
  // ⚠️ **完整金额按 L1 的 `formatFen` 口径**（不加千分位 · 全工程同一份口径）。
  assert(page.data.trendSelText.indexOf("1200.00") >= 0,
    "趋势里读不到所选月的完整金额：" + page.data.trendSelText);
});

test("统计 · 收支分段**始终可见**，类型空时也能一键换向（F-05-AC-16）", () => {
  // 该月**只有支出** → 切到收入是类型空态（分段仍在 · F-05-AC-16）。
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 1000, "food", CUR + "-02")
  ]);
  assert.equal(page.data.typeOptions.length, 2, "收支分段不是两项");
  // 该月只有支出 → 切到收入是类型空态（分段仍在）。
  page.onType({ currentTarget: { dataset: { key: "income" } } });
  assert.equal(page.data.typeEmpty, true, "切到收入后没有类型空态");
  assert.equal(page.data.typeOptions.length, 2, "类型空态时收支分段消失了");
  assert(page.data.typeEmptyLinkText.indexOf("支出") >= 0,
    "类型空态没有换向出口：" + page.data.typeEmptyLinkText);
});

test("统计 · 分类下钻 → 详情 → 返回：**月份 / 收支 / 分类**三个条件都还在（F-01-AC-12 / F-05-AC-13）", () => {
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "expense", 2000, "food", CUR + "-03")
  ]);
  page.openDrill("food");
  assert.equal(page.data.drill.items.length, 2, "下钻里没有条目");
  // 从下钻点进详情 → 带来源标记。
  page.onDrillEntry({ currentTarget: { dataset: { id: "a" } } });
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert(nav.url.indexOf("/pages/ledger/detail?id=a") >= 0, "下钻没有进详情：" + nav.url);
  assert(nav.url.indexOf("from=stats") >= 0, "详情页没带来源标记（删除后会回错地方）");
  // 返回（重新渲染）→ 分类条件仍在，条目按原筛选重算。
  page.render();
  assert.equal(page.data.drill.items.length, 2, "返回后分类明细丢了");
  assert.equal(page.data.monthKey, CUR, "返回后月份变了");
});


/* ================================================================ 统计 · 回归护栏 */

test("统计 · 摘要卡与「分类占比」区**不在同一条 if/else 链**上（否则有账时占比卡整块不渲染）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/stats.wxml"), "utf8");
  // ⚠️ **缺陷签名**：摘要卡用 `wx:if`、月空态用 `wx:elif` → 二者同链 →
  //   **摘要存在时整条 else 分支（类型分段 + 分类占比卡）被跳过** → 环形图与排行榜不渲染。
  assert(!/wx:elif="\{\{monthEmpty\}\}"/.test(wxml),
    "月空态又挂在摘要卡的 wx:if 同链上（wx:elif）→ 有账时「分类占比」卡不渲染");
  assert(/wx:if="\{\{monthEmpty\}\}"/.test(wxml), "月空态没有独立的 wx:if");
  // 收支分段必须在**月份栏下方常驻**（月空 / 类型空都不隐藏 · F-05-AC-16）。
  const typesAt = wxml.indexOf('class="st-types"');
  const shareAt = wxml.indexOf('class="card st-card"');
  assert(typesAt > 0 && shareAt > typesAt, "收支分段的位置不对（应在分类占比区之前）");
});

test("统计 · 有账时**分类占比数据齐备**（环形图扇区 + 排行榜行 · F-05-AC-02）", () => {
  const page = openPage("pages/ledger/stats.js", [
    E("a", "expense", 3850, "food", CUR + "-02"),
    E("b", "expense", 1200, "transport", CUR + "-03"),
    E("c", "income", 800000, "salary", CUR + "-05")
  ]);
  assert.equal(page.data.hasRing, true, "有账时没有环形图数据");
  assert(page.data.sectors.length > 0, "环形图没有扇区");
  assert.equal(page.data.shares.length, 2, "排行榜行数不对（支出两类）");
  assert.equal(page.data.shares[0].amountFen, 3850, "排行榜没按金额降序");
  assert(page.data.shares[0].percentText.indexOf("%") >= 0, "排行榜没有百分比");
  // ⚠️ **手算**：当月支出 = 3850 + 1200 = 5050 分 → ¥50.50；收入 = 800000 分 → ¥8000.00
  assert.equal(page.data.summary.mainText, "¥50.50", "摘要主值不是当前类型的金额");
  assert.equal(page.data.summary.otherText, "¥8000.00", "摘要次值不是另一类型的金额");
});

/* ================================================================ 详情（F-01） */

test("详情 · **主编辑次删除**（D-200）：编辑是主按钮，删除是低强调次动作", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/detail.wxml"), "utf8");
  assert(/class="btn-primary lg-act-primary"[^>]*bindtap="onEdit"/.test(wxml),
    "详情页的「编辑账目」不是主按钮");
  assert(/class="lg-act-del"[^>]*bindtap="onDelete"/.test(wxml),
    "详情页的「删除账目」不是低强调次动作");
  assert(!/btn-primary[^>]*bindtap="onDelete"/.test(wxml), "删除被做成了主按钮");
  assert.equal(L.detail.edit, "编辑账目", "编辑动作的文案不对");
  assert.equal(L.detail.delete, "删除账目", "删除动作的文案不对");
});

test("详情 · 删除成功后**回来源页**（从统计进来 → 回统计，不回首页 · F-01-AC-13）", async () => {
  const page = openPage("pages/ledger/detail.js", [ E("a", "expense", 1000, "food", CUR + "-02") ],
    { id: "a", from: "stats" });
  await require("./_page-helpers.js").loadStoredDB(global.wx, core.getDB());
  assert.equal(page.source, "stats", "详情页没记住来源");
  // 页面栈：统计页在下面一层（统计 → 详情）→ 删除后回**统计**，不是回首页。
  global.getCurrentPages = function(){ return [{}, {}]; };
  // 二次确认 → 删除 → 回来源。
  global.wx.showModal({ title: "t", content: "c", success: function(r){ r.confirm = true; } });
  page.onDelete();
  // 落盘是异步的（storage.commit）→ 等一拍再断言导航。
  return new Promise(function(resolve){
    setTimeout(function(){
      const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
      assert(nav && nav.type === "navigateBack", "删除后没有回来源页（navigateBack）：" + JSON.stringify(nav));
      resolve();
    }, 900);
  });
});

/* ================================================================ 记账设置（F-06 / B3） */

test("记账设置 · B3 两行：本机账目数量读**真实条数**，备份说明**不承诺恢复**（D-210）", () => {
  const page = openPage("pages/ledger/settings.js", [
    E("a", "expense", 1000, "food", CUR + "-02"),
    E("b", "expense", 2000, "food", CUR + "-03")
  ]);
  assert.equal(page.data.entryCount, 2, "账目条数不是真实条数");
  assert(page.data.entryCountText.indexOf("2") >= 0, "数量行的文案不对：" + page.data.entryCountText);
  // ⚠️ **不承诺恢复**（v1.0 只能导出、不能导回 · DoD 61）—— 且不出现「可恢复 / 可导回」。
  // ⚠️ **与第四闸的承诺词判据同口径**（否定前缀不算违规：「暂不支持导回」是**不承诺**）。
  const PROMISE = /(?<!不|未|无|无法|暂不|尚不|不能|不会|不再)(可恢复|能恢复|可以恢复|一键恢复|随时恢复|可还原|能还原|支持导回|可以导回|可导回|能导回)/g;
  assert(!PROMISE.test(ledgerData.settings.backupNote),
    "备份说明承诺了能恢复：" + ledgerData.settings.backupNote);
  assert(ledgerData.settings.backupNote.indexOf("导出") >= 0,
    "备份说明没提导出（口径应与设置中心通用数据组一致）");
  const wxml = fs.readFileSync(path.join(MINI, "pages/ledger/settings.wxml"), "utf8");
  assert(wxml.indexOf("L.settings.entryCountLabel") >= 0, "设置子页没有「本机账目数量」行");
  assert(wxml.indexOf("L.settings.backupLabel") >= 0, "设置子页没有「备份说明」行");
});

/* ================================================================ i18n 纪律 */

test("i18n · 记账命名空间里**不许出现**内部术语「台账」（DoD 95）", () => {
  for (const k of Object.keys(ledgerData)){
    const walk = function(v, path2){
      if (typeof v === "string"){
        assert(v.indexOf("台账") < 0, "i18n 文案「" + path2 + "」出现「台账」");
        return;
      }
      if (v && typeof v === "object"){
        for (const kk of Object.keys(v)) walk(v[kk], path2 + "." + kk);
      }
    };
    walk(ledgerData[k], k);
  }
});
