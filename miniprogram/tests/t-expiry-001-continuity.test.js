/**
 * L1 单测 · T-expiry-001 保质期七功能有限优化（连续操作与返程链路）
 * ============================================================================
 * 覆盖本轮新增 AC：
 *   - F-01-AC-11 筛选摘要**同时**显示分类与状态（含已处理后缀）
 *   - F-01-AC-12 / F-04-AC-05 分类被删 → 筛选回「全部」+ 一次说明
 *   - F-01-AC-13 「已处理」入口**前置**到列表标题附近
 *   - F-02-AC-22 新建表单三组日期/期限与名称都不带上一笔
 *   - F-02-AC-25 新记录不匹配当前筛选 → 给「查看刚保存的物品」出口，**原筛选保留**
 *   - F-03-AC-03 编辑保存 → **先回同一 id 详情**（不回首页）
 *   - F-03-AC-05 删除成功 → 回**进入来源**（提醒中心 / 首页），并重算
 *   - F-03-AC-06 日期无效 → 显示「日期无效」+ 修正入口，**无恢复提醒入口**
 *   - F-04-AC-03 分类新建浮层：取消不动草稿；写盘失败**保留名称**可重试
 *   - F-06-AC-06 队列为空时**不得**写「所有物品都有效」类文案
 *
 * ⚠️ 页面栈（`getCurrentPages`）在本文件里**显式打桩** —— 返程链路的判据就是
 *   「回到哪一页」，没有栈就测不了。生产代码对栈缺失一律有兜底（`backToSource` / `backToExpiryHome`）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const core = require("../utils/core.js");
const storage = require("../utils/storage.js");
const helpers = require("./_page-helpers.js");

/** 给 wx 桩补上导航记录（`_page-helpers.js` 的桩不含导航 API）。 */
function withNav(stub){
  stub.navs = [];
  stub.navigateTo = function(a){ stub.navs.push({ type: "navigateTo", url: a.url }); a.success && a.success({}); };
  stub.navigateBack = function(a){ stub.navs.push({ type: "navigateBack", delta: (a && a.delta) || 1 }); a.success && a.success({}); };
  stub.reLaunch = function(a){ stub.navs.push({ type: "reLaunch", url: a.url }); a.success && a.success({}); };
  stub.redirectTo = function(a){ stub.navs.push({ type: "redirectTo", url: a.url }); a.success && a.success({}); };
  // —— 详情页要画环形进度（canvas）→ 桩里给一个「什么都画不出来」的实现 ——
  stub.createSelectorQuery = function(){
    return { in: function(){ return this; }, select: function(){ return this; },
             fields: function(){ return this; }, exec: function(cb){ cb && cb([]); } };
  };
  return stub;
}

/** 给页面实例补上路由（真实小程序由框架注入；桩里没有 → 页面栈判据会失效）。 */
function asRoute(page, route){
  page.route = route;
  return page;
}

/** 打桩页面栈（页面实例 → 路由）。 */
function setStack(stack){
  global.getCurrentPages = function(){ return stack; };
}

/** 一件合法的自定义分类物品。 */
function itemOf(over){
  return Object.assign({
    id: "i_1", name: "牛奶", cat: "c_food",
    prod: core.toISO(core.today()), shelfVal: 6, shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
    createdAt: Date.now(), alerted: "", ackAt: null, handledAt: null, demo: false
  }, over || {});
}

/** 三类默认分类 + 一个自定义分类。 */
function catsDB(over){
  return helpers.baseDB(Object.assign({
    categories: [
      { id: "c_cos", name: "化妆品", def: true, order: 1 },
      { id: "c_food", name: "食品", def: true, order: 2 },
      { id: "c_med", name: "药品", def: true, order: 3 },
      { id: "c_user1", name: "母婴", def: false, order: 4 }
    ]
  }, over || {}));
}

/* ============================================================ F-01 首页 */

test("F-01-AC-11 · 筛选摘要**同时**显示分类与状态（展开已处理再追加「含已处理」）", () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [itemOf()] }));
    helpers.stubGetApp();
    const page = helpers.loadPage("pages/home/index.js");
    page.onLoad({});

    // —— 分类 + 状态同时生效 → 摘要必须**两个都在** ——
    page.catFilter = "c_med";
    page.statusFilter = "expiring";
    page.render();
    const t1 = page.data.filterText;
    assert.ok(t1.indexOf("药品") >= 0, "摘要必须含当前分类，实得 " + JSON.stringify(t1));
    assert.ok(t1.indexOf("即将到期") >= 0, "摘要必须含当前状态，实得 " + JSON.stringify(t1));

    // —— 只按状态筛选 → 分类位显示「全部」 ——
    page.catFilter = "all";
    page.render();
    assert.ok(page.data.filterText.indexOf("全部") >= 0, "未按分类筛选时摘要应显示「全部」");

    // —— 展开已处理 → 追加「含已处理」 ——
    page.showHandled = true;
    page.render();
    assert.ok(page.data.filterText.indexOf("含已处理") >= 0,
      "展开已处理归档时摘要必须写明「含已处理」，实得 " + JSON.stringify(page.data.filterText));

    // —— 筛选空态的说明用**同一份摘要**（两套文案会漂）——
    page.catFilter = "c_user1";
    page.statusFilter = "expired";
    page.render();
    assert.ok(page.data.emptyKind === "filtered", "有筛选但无结果 → 必须是筛选空态");
    assert.ok(page.data.emptyDesc.indexOf("药品") >= 0 || page.data.emptyDesc.indexOf("母婴") >= 0,
      "筛选空态说明必须带当前筛选，实得 " + JSON.stringify(page.data.emptyDesc));
  } finally { global.wx = prevWx; }
});

test("F-01-AC-12 / F-04-AC-05 · 分类被删 → 首页筛选回「全部」并给**一次**说明（不显示失效筛选）", () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [] }));
    helpers.stubGetApp();
    const page = helpers.loadPage("pages/home/index.js");
    page.onLoad({});
    page.catFilter = "c_user1";                       // 选中自定义分类

    // —— 分类被删（分类管理页删除 / 设置中心清空数据都会走到这一步）——
    const db = core.getDB();
    db.categories = db.categories.filter(function(c){ return c.id !== "c_user1"; });

    wxStub.pending.toasts.length = 0;
    page.render();
    assert.equal(page.catFilter, "all", "失效分类筛选必须修正为「全部」（不得显示失效筛选）");
    assert.equal(wxStub.pending.toasts.length, 1, "必须给一次说明，实得 " + JSON.stringify(wxStub.pending.toasts));
    assert.ok(String(wxStub.pending.toasts[0]).indexOf("已显示全部分类") >= 0,
      "说明必须讲清「已显示全部分类」，实得 " + JSON.stringify(wxStub.pending.toasts[0]));

    // —— **只提示一次**（不是每次渲染都弹）——
    wxStub.pending.toasts.length = 0;
    page.render();
    assert.equal(wxStub.pending.toasts.length, 0, "说明只给一次，不重复打扰");
  } finally { global.wx = prevWx; }
});

test("F-01-AC-13 · 「已处理」入口**前置**到列表标题附近（不在整页末尾）", () => {
  const wxml = fs.readFileSync(path.join(helpers.ROOT, "pages/home/index.wxml"), "utf8");
  const listIdx = wxml.indexOf('class="listhead"');
  const toggleIdx = wxml.indexOf('class="handled-toggle"');
  const itemsIdx = wxml.indexOf('class="items"');
  assert.ok(listIdx >= 0, "首页应仍有列表标题");
  assert.ok(toggleIdx >= 0, "首页应仍有「已处理」入口");
  assert.ok(itemsIdx >= 0, "首页应仍有物品列表");
  assert.ok(toggleIdx > listIdx, "「已处理」入口必须在列表标题**之后**（可发现性）");
  assert.ok(toggleIdx < itemsIdx, "「已处理」入口必须在物品列表**之前**（不许埋在长列表末尾）");
});

/* ============================================================ F-02 添加 */

test("F-02-AC-22 · 再次进入新建表单：名称与三组日期/期限**都不带上一笔**", () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ lastCategory: "c_food" }));
    const page = helpers.openAddPage(wxStub);
    const today = core.toISO(core.today());
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "上一笔的名字", prod: today, shelfVal: "6",
        openDate: today, openVal: "3", directExpiry: today });

    // —— 退出后再次点新建 = 全新页面实例 ——
    const page2 = helpers.openAddPage(wxStub);
    assert.equal(page2.data.form.name, "", "名称不得带上一笔");
    assert.equal(page2.data.form.prod, "", "生产日期不得带上一笔");
    assert.equal(page2.data.form.shelfVal, "", "保质期不得带上一笔");
    assert.equal(page2.data.form.openDate, "", "开封日期不得带上一笔");
    assert.equal(page2.data.form.openVal, "", "开封后期限不得带上一笔");
    assert.equal(page2.data.form.directExpiry, "", "直填到期日不得带上一笔");
  } finally { global.wx = prevWx; }
});

test("F-02-AC-25 · 新记录不匹配当前筛选 → 首页给「查看刚保存的物品」出口，**原筛选保留**", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const home = asRoute(helpers.loadPage("pages/home/index.js"), "pages/home/index");
    home.onLoad({});
    home.catFilter = "c_med";                          // 当前筛选：药品

    const add = helpers.openAddPage(wxStub);
    setStack([home, asRoute(add, "pages/add/index")]);
    core.getDB().continuousMode = false;               // 非连续录入 → 保存后回列表
    const today = core.toISO(core.today());
    add.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "新件", prod: today, shelfVal: "6" });
    add.onSave();
    await helpers.tick(8);

    // —— 保存后回的是**物品列表**（首页），不是详情 ——
    assert.equal(wxStub.navs.length, 1, "保存后应有一次导航，实得 " + JSON.stringify(wxStub.navs));
    assert.equal(wxStub.navs[0].type, "navigateBack", "应回到栈内的首页");

    // —— 首页拿到刚保存的 id ——
    assert.ok(home.savedItemId, "首页应收到刚保存的物品 id");
    // —— 渲染后给「查看刚保存的物品」提示（原筛选不动）——
    home.render();
    assert.equal(home.data.savedNotice, true, "新物品不匹配当前筛选 → 必须给可见提示");
    assert.equal(home.catFilter, "c_med", "**原筛选保留**（系统不替用户清筛选）");
    assert.equal(home.data.filterText.indexOf("药品") >= 0, true, "摘要仍显示当前筛选");
  } finally { global.wx = prevWx; }
});

/**
 * **BUG-QA2-1（2026-11-15 · QA批2 A4-2 复现）· 连续录入路径的「刚保存未显示」提示条**
 * ============================================================================
 * ⚠️ **原缺陷**：连续录入模式（**默认开**）保存成功的分支里**提前 `return`** →
 *   `notifyHomeSaved(item.id)` 根本没执行 → 首页的 `savedItemId` 永远是空 →
 *   用户点「完成」回首页时，新物品不匹配当前筛选却**没有任何提示**（静默消失 · F-02-AC-25）。
 * ⚠️ **判据**：
 *   ① 连续录入保存后**不跳页**（仍留在添加页）；
 *   ② 但**首页已经拿到刚保存的 id**（交接与「是否跳页」解耦）；
 *   ③ 用户点「完成」回首页 → 首页重绘 → `savedNotice` 为真（不匹配当前筛选时给提示条）；
 *   ④ **原筛选保留**（系统不替用户清筛选）。
 */
test("BUG-QA2-1 · **连续录入**保存后首页也拿到刚保存的 id → 点「完成」回首页给提示（F-02-AC-25）", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const home = asRoute(helpers.loadPage("pages/home/index.js"), "pages/home/index");
    home.onLoad({});
    home.catFilter = "c_med";                          // 当前筛选：药品

    const add = helpers.openAddPage(wxStub);
    setStack([home, asRoute(add, "pages/add/index")]);
    core.getDB().continuousMode = true;                // ⚠️ **连续录入模式（默认开）**
    const today = core.toISO(core.today());
    add.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "新件", prod: today, shelfVal: "6" });
    add.onSave();
    await helpers.tick(8);

    // —— ① 连续录入：保存后**留在添加页**（不跳页）——
    assert.equal(wxStub.navs.length, 0, "连续录入保存后不该跳页（应留在添加页）：" + JSON.stringify(wxStub.navs));
    // —— ② **首页已经拿到刚保存的 id**（此前被连续录入分支的 return 跳过）——
    assert.ok(home.savedItemId, "连续录入保存后首页没收到刚保存的物品 id（BUG-QA2-1）");
    // —— ③ 用户点「完成」回首页 → 首页重绘 → 给「刚保存未显示」提示条 ——
    add.onFinish();
    assert.equal(wxStub.navs.length, 1, "点「完成」应回首页一次");
    assert.equal(wxStub.navs[0].type, "navigateBack", "点「完成」应回到栈内的首页");
    home.render();
    assert.equal(home.data.savedNotice, true,
      "点「完成」回首页后没有「刚保存未显示」提示条（BUG-QA2-1：新物品不匹配当前筛选却被静默吞掉）");
    // —— ④ **原筛选保留**（系统不替用户清筛选）——
    assert.equal(home.catFilter, "c_med", "**原筛选保留**（系统不替用户清筛选）");
  } finally { global.wx = prevWx; }
});

/* ============================================================ F-03 详情 */

test("F-03-AC-03 · 编辑保存 → **先回同一 id 详情**（不回首页），再由详情回原来源", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [itemOf({ id: "i_edit" })] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const home = asRoute(helpers.loadPage("pages/home/index.js"), "pages/home/index");
    home.onLoad({});
    const detail = asRoute(helpers.loadPage("pages/detail/index.js"), "pages/detail/index");
    setStack([home, detail]);
    detail.onLoad({ id: "i_edit" });
    const add = helpers.openAddPage(wxStub, { id: "i_edit", from: "edit" });
    setStack([home, detail, asRoute(add, "pages/add/index")]);

    const today = core.toISO(core.today());
    add.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "牛奶改", prod: today, shelfVal: "6" });
    add.onSave();
    await helpers.tick(8);

    // —— 必须是「回详情」而不是「回首页」——
    assert.equal(wxStub.navs.length, 1, "编辑保存只应有一次导航，实得 " + JSON.stringify(wxStub.navs));
    assert.equal(wxStub.navs[0].type, "navigateBack", "编辑保存应回栈内的详情页");
    assert.equal(wxStub.navs[0].delta, 1, "回退一层即到详情页");
    assert.ok(wxStub.navs[0].type !== "reLaunch", "不得重建页面（会丢来源上下文）");
  } finally { global.wx = prevWx; }
});

test("F-03-AC-05 · 删除成功 → 回**进入来源**（从提醒中心进来就回提醒中心）", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [itemOf({ id: "i_del" })] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const home = asRoute(helpers.loadPage("pages/home/index.js"), "pages/home/index");
    home.onLoad({});
    const alert = asRoute(helpers.loadPage("pages/alert/index.js"), "pages/alert/index");
    alert.onLoad({});
    const detail = asRoute(helpers.loadPage("pages/detail/index.js"), "pages/detail/index");
    setStack([home, alert, detail]);                   // 从提醒中心进入详情
    detail.onLoad({ id: "i_del" });
    assert.equal(detail.sourceRoute, "pages/alert/index", "详情页必须记住进入来源");

    detail.onDelete({});                                // showModal 桩自动确认
    await helpers.tick(8);

    assert.equal(core.getDB().items.length, 0, "物品已删除");
    assert.equal(wxStub.navs.length, 1, "删除成功只应有一次导航，实得 " + JSON.stringify(wxStub.navs));
    assert.equal(wxStub.navs[0].type, "navigateBack", "应回栈内的来源页");
    assert.equal(wxStub.navs[0].delta, 1, "回退一层即到提醒中心");
  } finally { global.wx = prevWx; }
});

test("F-03-AC-04 · 删除取消 / 写盘失败 → **留在详情**，不谎报已删除", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [itemOf({ id: "i_keep" })] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const home = asRoute(helpers.loadPage("pages/home/index.js"), "pages/home/index");
    home.onLoad({});
    const detail = asRoute(helpers.loadPage("pages/detail/index.js"), "pages/detail/index");
    setStack([home, detail]);
    detail.onLoad({ id: "i_keep" });

    // —— 写盘失败：fault counter proves the real commit reached external IO. ——
    const write = wxStub.setStorage, raw = wxStub.store[storage.LS_KEY];
    let faultHits = 0;
    wxStub.setStorage = function(arg){ assert.equal(arg.key, storage.LS_KEY); faultHits++; arg.fail && arg.fail({ errMsg: "setStorage:fail" }); };
    detail.onDelete({});
    await helpers.tick(8);
    assert.equal(faultHits, 1, "delete negative must reach exactly one main write failure");
    assert.equal(core.getDB().items.length, 1, "写盘失败时物品不得消失");
    assert.equal(wxStub.navs.length, 0, "写盘失败不得跳页（实得 " + JSON.stringify(wxStub.navs) + "）");
    assert.ok(detail.data.item && detail.data.item.id === "i_keep", "详情页数据仍在");
    assert.equal(wxStub.store[storage.LS_KEY], raw, "failed delete retains persisted raw");
    assert.equal((await storage.load()).db.items[0].id, "i_keep", "fresh read still has the retained item");
    wxStub.setStorage = write;
    detail.onDelete({});
    await helpers.tick(8);
    assert.equal((await storage.load()).db.items.length, 0, "same-instance retry really persists deletion");
    assert.equal(wxStub.navs.length, 1, "successful retry returns only once");
  } finally { global.wx = prevWx; }
});

test("F-03-AC-06 · 日期无效物品：显示「日期无效」+ 修正入口，**不显示虚构倒计时**，无恢复提醒入口", () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    // —— 一件没有任何有效日期的物品 ——
    const bad = itemOf({ id: "i_inv", prod: "", shelfVal: "", openDate: "", openVal: "", directExpiry: "" });
    helpers.resetModules(catsDB({ items: [bad] }));
    helpers.stubGetApp();
    const detail = helpers.loadPage("pages/detail/index.js");
    detail.onLoad({ id: "i_inv" });

    assert.equal(detail.data.invalidDate, true, "日期无效物品必须进入「日期无效」态");
    assert.equal(detail.data.num, "—", "不得显示虚构的剩余天数（数字位应为「—」），实得 " + detail.data.num);
    assert.equal(detail.data.unit, "日期无效", "单位位应写明「日期无效」");

    // —— 修正入口在页面上 ——
    const wxmlRaw = fs.readFileSync(path.join(helpers.ROOT, "pages/detail/index.wxml"), "utf8");
    // ⚠️ **剥掉注释再扫**（注释里会写「不得新增恢复提醒」这类说明 → 不能算成入口）
    const wxml = wxmlRaw.replace(/<!--[\s\S]*?-->/g, "");
    assert.ok(wxml.indexOf("invalidFixBtn") >= 0, "详情页必须有「编辑修正」入口");
    // —— **不得新增「恢复提醒」入口**（D-173 归 v1.1）——
    assert.ok(wxml.indexOf("restore") < 0 && wxml.indexOf("恢复提醒") < 0,
      "详情页不得出现「恢复提醒」入口（D-173 归 v1.1）");
  } finally { global.wx = prevWx; }
});

/* ============================================================ F-04 分类 */

test("F-04-AC-03 · 分类新建浮层：取消**不动草稿**；写盘失败**保留名称**可重试", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    const page = helpers.openAddPage(wxStub);
    const today = core.toISO(core.today());
    page.data.form = Object.assign({}, core.blankForm(),
      { cat: "c_food", name: "牛奶", prod: today, shelfVal: "6" });

    // —— 取消（点遮罩 / 点「取消」都走这一个出口）——
    page.onOpenNewCat();
    page.setData({ newCatName: "母婴" });
    page.onCancelNewCat();
    assert.equal(page.data.newCatOpen, false, "取消后浮层关闭");
    assert.equal(page.data.form.name, "牛奶", "取消**不得**清掉物品草稿");
    assert.equal(page.data.form.prod, today, "取消**不得**清掉已填的日期");
    assert.equal(page.data.form.cat, "c_food", "取消**不得**改已选分类");
    assert.equal(core.getDB().categories.length, 4, "取消**不得**创建分类");

    // —— 创建失败 → 保留名称可重试，不创建分类 ——
    const write = wxStub.setStorage, raw = wxStub.store[storage.LS_KEY];
    let faultHits = 0;
    wxStub.setStorage = function(arg){ assert.equal(arg.key, storage.LS_KEY); faultHits++; arg.fail && arg.fail({ errMsg: "setStorage:fail" }); };
    page.onOpenNewCat();
    page.setData({ newCatName: "饮品" });
    page.onCreateCat();
    await helpers.tick(8);
    assert.equal(faultHits, 1, "category negative must reach the actual write fault, not duplicate validation");
    assert.equal(page.data.newCatOpen, true, "写盘失败时浮层**不关**（用户可直接重试）");
    assert.equal(page.data.newCatName, "饮品", "写盘失败时**保留分类名称**");
    assert.equal(core.getDB().categories.length, 4, "写盘失败**不得**创建分类");
    assert.equal(page.data.form.cat, "c_food", "写盘失败**不得**改已选分类");
    assert.equal(wxStub.store[storage.LS_KEY], raw, "failed category creation preserves raw");
    assert.equal((await storage.load()).db.categories.length, 4, "fresh read has no phantom category");
    wxStub.setStorage = write;
    page.onCreateCat();
    await helpers.tick(8);
    const db = (await storage.load()).db;
    assert.equal(db.categories.length, 5, "retry persists exactly one new category");
    assert.equal(page.data.newCatOpen, false, "successful retry closes layer");
    assert.equal(db.categories.at(-1).id, page.data.form.cat, "new category immediately selected");
    assert.equal(page.data.form.name, "牛奶", "retry preserves item draft");
  } finally { global.wx = prevWx; }
});

test("F-04-AC-05 · 删除空分类：清理悬空引用（lastCategory / 保质期建议）", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({
      lastCategory: "c_user1",
      lastShelfByCat: { c_user1: { v: 6, u: "m", at: Date.now(), name: "旧物" } }
    }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: actual reader establishes write eligibility.
    helpers.stubGetApp();
    const cat = helpers.loadPage("pages/category/index.js");
    cat.onLoad({});
    cat.onDelete({ currentTarget: { dataset: { id: "c_user1" } } });
    await helpers.tick(8);
    const db = core.getDB();
    assert.equal(db.categories.some(function(c){ return c.id === "c_user1"; }), false, "分类已删");
    assert.equal(db.lastCategory, null, "lastCategory 不得再指向已删分类");
    assert.equal("c_user1" in db.lastShelfByCat, false, "保质期建议引用一并清理");
  } finally { global.wx = prevWx; }
});

/* ============================================================ F-06 提醒 */

test("F-06-AC-06 · 队列为空**不得**写「所有物品都有效」类文案（已归档 / 日期无效也在内）", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    // —— 库里有一件**已过期且已归档**的物品 → 队列空，但并不是「所有物品都有效」——
    helpers.resetModules(catsDB({ items: [itemOf({ id: "i_old", handledAt: Date.now() })] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: establish the actual reader state.
    helpers.stubGetApp();
    const alert = helpers.loadPage("pages/alert/index.js");
    alert.onLoad({});
    alert.onShow();
    await helpers.tick(8); // IF09: queued scan settles before its callback renders the confirmed state.

    assert.equal(alert.data.emptyKind, "normal", "队列空且无静音物品 → 普通空态");
    assert.equal(alert.data.emptyText, "当前没有待提醒物品",
      "普通空态必须写「当前没有待提醒物品」，实得 " + JSON.stringify(alert.data.emptyText));
    assert.ok(alert.data.emptyText.indexOf("保质期内") < 0,
      "不得写「所有物品都在保质期内」（那是谎报：库里还有已归档 / 日期无效的物品）");
  } finally { global.wx = prevWx; }
});

test("F-06-AC-06 · 队列空但有已停止提醒物品 → 空态**带件数**，仍不推断全部有效", async () => {
  const wxStub = withNav(helpers.makeWxStub());
  const prevWx = global.wx;
  global.wx = wxStub;
  try{
    helpers.resetModules(catsDB({ items: [itemOf({ id: "i_mute", ackAt: Date.now() })] }));
    await helpers.loadStoredDB(wxStub, core.getDB()); // IF05: establish the actual reader state.
    helpers.stubGetApp();
    const alert = helpers.loadPage("pages/alert/index.js");
    alert.onLoad({});
    alert.onShow();
    await helpers.tick(8); // IF09: queued scan settles before its callback renders the confirmed state.

    assert.equal(alert.data.emptyKind, "muted", "有静音物品 → 静音空态");
    assert.ok(alert.data.emptyText.indexOf("1") >= 0, "静音空态必须带件数，实得 " + alert.data.emptyText);
    assert.ok(alert.data.emptyText.indexOf("保质期内") < 0, "静音空态同样不得推断所有物品都有效");
    assert.equal(alert.data.muted.length, 1, "已停止提醒分区仍列出该物品（可恢复）");
  } finally { global.wx = prevWx; }
});
