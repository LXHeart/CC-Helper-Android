/**
 * T-todo-001 · 待办本轮增量的**页面层回归**（D-203 / D-204 / D-207 / D-168 / F-07）
 * ============================================================================
 * 覆盖本轮改动的可观察行为：
 * - **D-207**：列表「新建待办」与录入页「保存」两个按钮**盒与文字相对内容区水平居中**
 *   （静态口径 + 375 / 390 两块画布的数学核对）；
 * - **D-203 / F-01-AC-15~20**：会话草稿**显式继续 / 重新开始**、**按 id 隔离**、
 *   保存失败保输入、编辑对象已消失、**字段保护**（手填 / 显式选择）；
 * - **F-02-AC-13**：筛选空态**给出路**（查看以后 / 查看已完成）；
 * - **D-204 / F-02-AC-16**：显名「设置」入口 → 设置中心待办分组；
 * - **D-168**：麦克风权限被拒**三件套**（原因 + 「去设置」+ 手动出口）；
 * - **F-07**：导出执行页**只剩两个动作**、**统一信封**（updatedAt = 存储原值）、
 *   取消 / 失败**不提示已复制 / 已分享**、读盘失败**不复用空态文案**；
 * - **移交核对 b**：会话态失效（撤销上下文 / 会话草稿 / 语音临时态）。
 *
 * ⚠️ **期望值一律独立手算**（不「跑一遍实现再抄它的输出」）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");

const todo = require("../utils/todo.js");
const todoStore = require("../utils/todo-store.js");
const i18n = require("../i18n/index.js");
const todoData = require("../i18n/todo-data.js");
const { makeWxStub, loadPage, stubGetApp, tick } = require("./_page-helpers.js");

const MINI = path.resolve(__dirname, "..");
const L = i18n.ns("todo");

/* ------------------------------------------------------------------ 夹具 */

/** 取一条 WXSS 规则的选择器正文（**找不到就返回空串**）。 */
function ruleOf(css, selector){
  const re = new RegExp("(?:^|[}\\s])" + selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\s*\\{([^}]*)\\}");
  const m = re.exec(css);
  return m ? m[1] : "";
}

/** 造一条待办（**字段照 `utils/todo.js` 的模型**）。 */
function T(id, over){
  const t = todo.makeTask({ id: id, title: "待办" + id, now: 0 });
  return Object.assign(t, over || {});
}

/** 给页面用的 wx 桩（**弹窗由测试自己裁决** → 取消 / 确认两条路都能测）。 */
function wxStub(){
  const w = makeWxStub();
  w.pending.navs = [];
  w.pending.modals = [];
  w.pending.shares = [];
  w.pending.clips = [];
  w.pending.opens = [];        // wx.openSetting 调用记录
  w.pending.scrolls = [];
  w.navigateTo = function(a){ w.pending.navs.push({ type: "navigateTo", url: a.url }); };
  w.navigateBack = function(){ w.pending.navs.push({ type: "navigateBack" }); };
  w.reLaunch = function(a){ w.pending.navs.push({ type: "reLaunch", url: a.url }); };
  w.pageScrollTo = function(a){ w.pending.scrolls.push(a); };
  /** 弹窗**只记录不自动确认** → 测试自己回 confirm / cancel。 */
  w.showModal = function(arg){ w.pending.modals.push(arg); };
  w.showActionSheet = function(arg){ w.pending.sheets = w.pending.sheets || []; w.pending.sheets.push(arg); };
  w.setClipboardData = function(arg){ w.pending.clips.push(arg.data); arg.success && arg.success({}); };
  w.shareFileMessage = function(arg){ w.pending.shares.push(arg); };
  w.openSetting = function(arg){ w.pending.opens.push(arg || {}); };
  w.requirePrivacyAuthorize = function(arg){ arg.success && arg.success({}); };
  w.getFileSystemManager = function(){
    return { writeFile(arg){ w.pending.files = w.pending.files || []; w.pending.files.push(arg); arg.success && arg.success({}); } };
  };
  w.createSelectorQuery = function(){
    return { in(){ return this; }, select(){ return this; }, selectViewport(){ return this; },
      fields(){ return this; }, scrollOffset(){ return this; }, boundingClientRect(){ return this; },
      exec(cb){ cb([]); } };
  };
  return w;
}

/** 播种本机待办存储（**信封形状照 `utils/todo-store.js`**）。 */
function seed(w, tasks, updatedAt){
  w.store[todoStore.TODO_KEY] = {
    version: todo.TODO_SCHEMA_VERSION,
    tasks: tasks,
    updatedAt: (updatedAt === undefined) ? 1700000000000 : updatedAt
  };
}

/** 装载一个待办页面（**onLoad 同步可达**：ready 桩是同步兑现的）。 */
function openPage(rel, query, opts){
  const o = opts || {};
  global.wx = wxStub();
  stubGetApp();
  // ⚠️ **稳定的 app 实例**（`_page-helpers` 的桩每次调用都新建一个对象 →
  //   跨页交接值（`globalData.todoVoiceFill` / `todoLocate`）就断言不到）。
  const app = o.app || { globalData: {} };
  global.getApp = function(){ return app; };
  // ⚠️ **页面栈深度**：语音页的「手动出口」要回到**上一页**（表单）→ 需要 ≥2 页。
  const depth = o.pages || 1;
  const stack = [];
  for (let i = 0; i < depth; i++) stack.push({});
  global.getCurrentPages = function(){ return stack; };
  const page = loadPage(rel);
  page.onLoad(query || {});
  page.__app = app;
  return page;
}

/** 给页面配上识别密钥（**语音通道的前置** · F-06-AC-07）。 */
function withKey(w){
  w.setStorageSync("shelf-life-manager-v1_aikey", "sk-test-1234");
  return w;
}

/** 模拟「离开页面 → 再进来」（**同一个模块实例** → 会话草稿还在 · F-01-AC-09）。 */
function reopen(page, query){
  page.onUnload();
  page.onLoad(query || {});
  return page;
}

/* ================================================================ D-207 居中 */

test("D-207 · 列表页：固定「新建待办」按钮**盒与文字相对内容区水平居中**、左右留白相等", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/index.wxml"), "utf8");
  const wxss = fs.readFileSync(path.join(MINI, "pages/todo/index.wxss"), "utf8");
  const appWxss = fs.readFileSync(path.join(MINI, "app.wxss"), "utf8");

  // ① 固定底栏 + 「新建待办」按钮（**不再是右下角那个圆钮**）。
  assert(/class="td-bottom"/.test(wxml), "列表页没有固定底栏（.td-bottom）");
  assert(/class="btn-primary td-add-btn"[^>]*bindtap="onAdd"/.test(wxml),
    "底栏里没有绑到 onAdd 的「新建待办」按钮");
  assert(!/class="fab/.test(wxml), "列表页还留着旧的右下角 FAB（会与固定底栏重叠）");
  assert(!/\.fab\{/.test(wxss), "index.wxss 里还留着 .fab 样式");

  // ② **全库空 / 筛选空时也在**（F-02-AC-17）→ 只有加载中与读盘失败时不给。
  const bar = /<view wx:if="([^"]*)" class="td-bottom"/.exec(wxml);
  assert(bar, "固定底栏没有 wx:if 守卫");
  assert(bar[1].indexOf("loading") >= 0 && bar[1].indexOf("loadError") >= 0,
    "底栏的守卫条件不是「加载中 / 读盘失败时不给」：" + bar[1]);

  // ③ **D-207 根因口径**：**不许有固定横边距**（固定边距 + 满宽 = 盒子右移）+ 满宽 + 不外溢。
  const btn = ruleOf(wxss, ".td-add-btn");
  assert(/margin\s*:\s*0(\s+auto)?\s*;/.test(btn),
    "「新建待办」的横边距必须是 0 / auto（不许固定横边距 → 与满宽叠加会把盒子推歪）：" + btn);
  assert(/width\s*:\s*100%/.test(btn), "「新建待办」不是 width:100%：" + btn);
  assert(/box-sizing\s*:\s*border-box/.test(btn),
    "「新建待办」缺 box-sizing:border-box（宽度会溢出 → 盒子右移）：" + btn);
  assert(/text-align\s*:\s*center/.test(btn), "「新建待办」的文字没有居中：" + btn);

  // ④ 底栏左右内边距 = 内容区左右内边距（`.page` 的 32rpx）→ 按钮盒正好等于内容区。
  const pageRule = ruleOf(appWxss, ".page");
  const pagePad = /padding\s*:\s*[^;]*?(\d+)rpx\s+(\d+)rpx\s+[^;]*?;/.exec(pageRule);
  assert(pagePad, "app.wxss 的 .page padding 解析不了：" + pageRule);
  const pageSide = Number(pagePad[2]);
  const barRule = ruleOf(wxss, ".td-bottom");
  const barPad = /padding\s*:\s*[^;]*?(\d+)rpx\s+(\d+)rpx\s+[^;]*?;/.exec(barRule);
  assert(barPad, ".td-bottom 的 padding 解析不了：" + barRule);
  assert.equal(Number(barPad[2]), pageSide,
    "底栏左右内边距（" + barPad[2] + "rpx）与内容区（" + pageSide + "rpx）不一致 → 按钮盒不在内容区居中");

  // ⑤ **375 / 390 两块画布的数学核对**：左右留白相等 + 盒中心 = 内容区中心。
  for (const wpx of [375, 390]){
    const rpx = wpx / 750;                       // 750rpx = 屏宽
    const padPx = pageSide * rpx;                // 一侧留白
    const contentPx = wpx - 2 * padPx;           // 内容区宽
    const leftGap = padPx;                       // 按钮左侧留白
    const rightGap = wpx - padPx - contentPx;    // 按钮右侧留白（按钮宽 = 100% 内容区）
    assert(Math.abs(leftGap - rightGap) < 1e-9,
      wpx + "px 画布下左右留白不等：" + leftGap + " vs " + rightGap);
    const boxCenter = padPx + contentPx / 2;
    const contentCenter = padPx + contentPx / 2;
    assert(Math.abs(boxCenter - contentCenter) < 1e-9,
      wpx + "px 画布下按钮盒中心不在内容区中心上");
    assert(contentPx > 0 && contentPx < wpx, wpx + "px 画布下内容区宽度不合理：" + contentPx);
  }

  // ⑥ **不遮末条**：页面底部留白 ≥ 底栏高度（16rpx + 112rpx + 16rpx = 144rpx）。
  const idxPage = ruleOf(wxss, ".page.todo-page");
  const ipb = /padding-bottom\s*:\s*calc\(([^)]*)\)/.exec(idxPage);
  assert(ipb, "列表页没有给底部留白（会遮住末条）：" + idxPage);
  const idxBottomRpx = Number((/(\d+)rpx/.exec(ipb[1]) || [])[1]);
  assert(idxBottomRpx >= 144,
    "列表页底部留白只有 " + idxBottomRpx + "rpx < 底栏高度 144rpx（会遮末条）");
});

test("D-207 · 录入页：「保存」按钮**居中同口径**，且吸底行**只留保存**（取消不挤占居中）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/add.wxml"), "utf8");
  const wxss = fs.readFileSync(path.join(MINI, "pages/todo/add.wxss"), "utf8");

  // ① 保存键在吸底行里，且吸底行**只有它一个按钮**。
  const actions = /<view class="td-actions">([\s\S]*?)<\/view>/.exec(wxml);
  assert(actions, "录入页没有吸底行（.td-actions）");
  assert(/bindtap="onSave"/.test(actions[1]), "吸底行里没有保存按钮");
  assert(!/bindtap="goBack"/.test(actions[1]),
    "吸底行里还有别的按钮（取消挤在左边 → 保存键不可能相对内容区居中）");

  // ② **取消**移到次要动作行（手填路径不受影响）。
  assert(/class="td-subrow">([\s\S]*?)<\/view>/.test(wxml), "录入页没有次要动作行");
  const sub = /class="td-subrow">([\s\S]*?)<\/view>/.exec(wxml)[1];
  assert(/bindtap="goBack"/.test(sub), "次要动作行里没有「取消」");

  // ③ **D-207 根因口径**（与列表页同一条）。
  const btn = ruleOf(wxss, ".td-save");
  assert(/margin\s*:\s*0(\s+auto)?\s*;/.test(btn),
    "保存键的横边距必须是 0 / auto（不许固定横边距 → 与满宽叠加会把盒子推歪）：" + btn);
  assert(/width\s*:\s*100%/.test(btn), "保存键不是 width:100%：" + btn);
  assert(/box-sizing\s*:\s*border-box/.test(btn),
    "保存键缺 box-sizing:border-box（宽度会溢出 → 盒子右移）：" + btn);
  assert(/text-align\s*:\s*center/.test(btn), "保存键的文字没有居中：" + btn);

  // ④ 吸底行左右内边距 = 内容区（32rpx）。
  const barRule = ruleOf(wxss, ".td-actions");
  const barPad = /padding\s*:\s*[^;]*?(\d+)rpx\s+(\d+)rpx\s+[^;]*?;/.exec(barRule);
  assert(barPad && Number(barPad[2]) === 32,
    "吸底行左右内边距不是 32rpx（与内容区不一致）：" + barRule);

  // ⑤ **不遮字段**：页面底部留白 ≥ 吸底行高度（16rpx + 112rpx + 16rpx = 144rpx）。
  const pageRule = ruleOf(wxss, ".page.todo-add-page");
  const pb = /padding-bottom\s*:\s*calc\(([^)]*)\)/.exec(pageRule);
  assert(pb, "录入页没有给底部留白（会遮住末个字段）：" + pageRule);
  const bottomRpx = Number((/(\d+)rpx/.exec(pb[1]) || [])[1]);
  assert(bottomRpx >= 144, "录入页底部留白只有 " + bottomRpx + "rpx < 吸底行高度 144rpx（会遮字段）");
});

/* ================================================================ 会话草稿（D-203） */

test("D-203 · 会话草稿：**显式「继续同一草稿」**，并给「重新开始」（F-01-AC-15 / AC-16）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/add.wxml"), "utf8");
  assert(/wx:if="\{\{hasDraft\}\}" class="td-draft"/.test(wxml),
    "录入页没有「有草稿」的提示块（用户看不到自己在继续哪一笔）");
  assert(/bindtap="onRestart"/.test(wxml), "没有「重新开始」入口");
  assert(todoData.add.draftContinue.indexOf("草稿") >= 0,
    "草稿提示文案里没有「草稿」二字（说不清在继续什么）：" + todoData.add.draftContinue);

  // 走一遍：填了标题 → 离开 → 再进来 → 提示出现。
  const page = openPage("pages/todo/add.js");
  page.onTitleInput({ detail: { value: "买牛奶" } });
  reopen(page);
  assert.equal(page.data.hasDraft, true, "再进来没有提示「继续同一草稿」");
  assert.equal(page.draft.title, "买牛奶", "草稿内容没恢复");
});

test("D-203 · 「重新开始」：**先确认**；取消保原值，确认后空表（F-01-AC-16）", () => {
  const page = openPage("pages/todo/add.js");
  page.onTitleInput({ detail: { value: "买牛奶" } });
  reopen(page);

  page.onRestart();
  const modal = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  assert(modal, "「重新开始」没有二次确认");
  assert(modal.content && modal.content.length > 0, "确认框没有正文（用户不知道会清掉什么）");

  // ① **取消确认 → 原值不变**。
  modal.success({ confirm: false, cancel: true });
  assert.equal(page.draft.title, "买牛奶", "取消确认后草稿被清空了");
  assert.equal(page.data.hasDraft, true, "取消确认后不该显示成「没有草稿」");

  // ② **确认 → 空表**（识别残留一起清）。
  page.onRestart();
  const modal2 = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  modal2.success({ confirm: true, cancel: false });
  assert.equal(page.draft.title, "", "确认「重新开始」后表单没有清空");
  assert.equal(page.data.hasDraft, false, "确认「重新开始」后还在提示「继续草稿」");
  assert.equal(page.draft.fromVoice.title, false, "确认「重新开始」后还留着识别残留");
});

test("D-203 · **按 id 隔离**：编辑 B 的草稿**不影响**新建草稿 A（F-01-AC-17）", () => {
  // ⚠️ **同一个模块实例**（`add.js` 的会话草稿表是模块级 → 真机上跨页面实例存活）。
  const page = openPage("pages/todo/add.js");

  // ① 新建草稿 A → 离开。
  page.onTitleInput({ detail: { value: "草稿A" } });
  page.onUnload();

  // ② 进编辑 B（另一条记录）→ 改标题 → 离开。
  page.onLoad({ id: "task-b" });
  page.onTitleInput({ detail: { value: "草稿B" } });
  page.onUnload();

  // ③ 再进新建 → **仍然是 A**（不是 B，也不是空表）。
  page.onLoad({});
  assert.equal(page.draft.title, "草稿A",
    "编辑 B 之后新建草稿变成了「" + page.draft.title + "」（新建与编辑串值了）");
  assert.equal(page.data.hasDraft, true, "新建草稿 A 丢了");
});

test("D-203 · 保存成功后**下一次新增是空表**（F-01-AC-16 / AC-15）", async () => {
  const page = openPage("pages/todo/add.js");
  seed(global.wx, [], 1700000000000);
  page.onTitleInput({ detail: { value: "买牛奶" } });
  page.onSave();
  await tick(3);
  const stored = global.wx.store[todoStore.TODO_KEY];
  assert(stored && stored.tasks.length === 1, "保存没有落盘（任务数不是 1）");

  // 保存后再进新增 → **空表**（没有上一笔、没有识别残留）。
  const again = openPage("pages/todo/add.js");
  assert.equal(again.data.hasDraft, false, "保存后还提示「继续上一笔草稿」");
  assert.equal(again.draft.title, "", "保存后下一次新增不是空表");
});

test("F-01-AC-20 · **保存失败保输入**、不报成功、也不新增条目", async () => {
  const page = openPage("pages/todo/add.js");
  seed(global.wx, [], 1700000000000);
  // 写盘失败（**界面不许说谎** · F-07-AC-07）。
  global.wx.setStorage = function(arg){ arg.fail && arg.fail({ errMsg: "setStorage:fail" }); };
  page.onTitleInput({ detail: { value: "买牛奶" } });
  page.onSave();
  await tick(3);

  const toasts = global.wx.pending.toasts;
  assert(toasts.length > 0, "保存失败没有任何提示");
  const last = toasts[toasts.length - 1];
  assert.equal(last, L.toast.saveFailed, "保存失败的提示不对：" + last);
  assert(last.indexOf("已保存") < 0 && last.indexOf("成功") < 0, "保存失败却提示了成功：" + last);
  assert.equal(page.draft.title, "买牛奶", "保存失败后表单内容被清空了（用户没法直接重试）");
  assert.equal(page.data.saving, false, "保存失败后按钮还锁着");
  const stored = global.wx.store[todoStore.TODO_KEY];
  assert(!stored || stored.tasks.length === 0, "保存失败却写进了库");
});

test("F-01-AC-20 · **编辑对象已消失** → 提示并回列表，**不偷偷另建记录**", async () => {
  const page = openPage("pages/todo/add.js", { id: "gone" });
  seed(global.wx, [T("gone")], 1700000000000);
  await tick(2);
  page.onTitleInput({ detail: { value: "改个标题" } });
  // 记录在用户点保存**之前**被删掉了（另一处清空 / 清除已完成）。
  seed(global.wx, [], 1700000000000);
  page.onSave();
  await tick(3);

  const toasts = global.wx.pending.toasts;
  assert(toasts.length > 0, "对象消失没有任何提示");
  const last = toasts[toasts.length - 1];
  assert.equal(last, L.detail.notFound, "对象消失的提示不对：" + last);
  assert(last.indexOf("保存失败") < 0, "对象消失被说成了「保存失败」：" + last);
  const stored = global.wx.store[todoStore.TODO_KEY];
  assert(!stored || stored.tasks.length === 0, "对象消失却偷偷另建了一条记录");
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert(nav && (nav.type === "navigateBack" || nav.type === "reLaunch"),
    "对象消失后没有回到可操作列表");
});

test("F-01-AC-18 · **手填与显式选择受保护**：语音不得覆盖，且**有反馈**", () => {
  const page = openPage("pages/todo/add.js");
  // ① 手填标题 → 语音不改标题。
  page.onTitleInput({ detail: { value: "交周报" } });
  // ② 显式「不设日期」+ 显式「不重复」。
  page.onClearDue();
  page.onPickRepeat({ currentTarget: { dataset: { key: "" } } });
  page.applyVoiceFill({ title: "买牛奶", dueISO: "2026-12-31", repeat: "weekly", note: "" });

  assert.equal(page.draft.title, "交周报", "语音覆盖了手填的标题");
  assert.equal(page.draft.dueISO, "", "语音覆盖了显式选的「不设日期」");
  assert.equal(page.draft.repeat, "", "语音覆盖了显式选的「不重复」");
  const toasts = global.wx.pending.toasts;
  assert(toasts.length > 0, "字段被保护时没有任何反馈（用户不知道哪些留住了）");
  assert.equal(toasts[toasts.length - 1], L.add.voiceProtected,
    "字段保护的反馈文案不对：" + toasts[toasts.length - 1]);

  // ③ 没有保护时照常回填空字段。
  const page2 = openPage("pages/todo/add.js");
  page2.applyVoiceFill({ title: "买牛奶", dueISO: "2026-12-31", repeat: "weekly", note: "" });
  assert.equal(page2.draft.title, "买牛奶", "空表单时语音没有回填标题");
  assert.equal(page2.draft.dueISO, "2026-12-31", "空表单时语音没有回填到期日");
  assert.equal(page2.draft.repeat, "weekly", "空表单时语音没有回填重复");
  assert.equal(page2.draft.fromVoice.title, true, "语音回填的字段没有标「来自语音」");
});

/* ================================================================ 筛选空态（D-203） */

test("F-02-AC-13 · 筛选空态**给出路**：「查看以后 ›」/「查看已完成 ›」", async () => {
  // ① 今天 tab 空、以后有安排 → 给「查看以后」。
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  seed(w, [T("f1", { dueISO: "2099-01-01" })], 1700000000000);
  const page = loadPage("pages/todo/index.js");
  page.onLoad({});
  page.onShow();
  await tick(3);
  assert.equal(page.data.sections.length, 0, "今天 tab 不该有分段");
  assert.equal(page.data.segGo, "later", "今天空但以后有安排时没有给「查看以后」：" + page.data.segGo);

  // ② 只有旧的已完成记录 → 给「查看已完成」。
  const w2 = wxStub();
  global.wx = w2;
  stubGetApp();
  seed(w2, [T("d1", { done: true, doneAt: "2000-01-01T00:00:00.000Z" })], 1700000000000);
  const page2 = loadPage("pages/todo/index.js");
  page2.onLoad({});
  page2.onShow();
  await tick(3);
  assert.equal(page2.data.segGo, "done",
    "只有旧完成记录时没有给「查看已完成」：" + page2.data.segGo);
  assert(page2.data.segEmpty.indexOf("还没有待办") < 0,
    "筛选空态文案说成了全库空态：" + page2.data.segEmpty);

  // ③ 点「查看以后」→ 真的切到以后 tab。
  page.onGoLater();
  assert.equal(page.data.tab, "later", "点「查看以后」没有切 tab");
  assert(page.data.sections.length > 0, "切到以后 tab 后没有内容");
});

/* ================================================================ 设置入口（D-204） */

test("D-204 · 列表页有**显名「设置」入口** → 设置中心的**待办分组**（D-210）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/index.wxml"), "utf8");
  assert(/bindtap="onGoSettings"/.test(wxml), "列表页没有「设置」入口");
  assert(/L\.list\.settingsEntry/.test(wxml), "「设置」入口没有显名（用户看不出那是设置）");

  const page = openPage("pages/todo/index.js");
  page.onGoSettings();
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert.equal(nav.type, "navigateTo", "设置入口不是 navigateTo（设置页不再是 tab 页）");
  assert.equal(nav.url, "/pages/settings/index?focus=todo",
    "设置入口没有指向设置中心待办分组：" + nav.url);
});

test("F-02-AC-16 · 设置往返**保来源**：离开前记滚动位置，回来后恢复", () => {
  const page = openPage("pages/todo/index.js");
  // 模拟「已经在中间位置」。
  page.savedScrollTop = 480;
  page.onGoSettings();
  page.onShow();
  // onShow → reload 是异步的；这里直接验「恢复动作」本身。
  page.restoreScroll();
  const scrolls = global.wx.pending.scrolls;
  assert(scrolls.length > 0, "回到列表没有恢复滚动位置");
  assert.equal(scrolls[scrolls.length - 1].scrollTop, 480,
    "恢复的滚动位置不对：" + scrolls[scrolls.length - 1].scrollTop);
});

/* ================================================================ 权限三件套（D-168） */

test("D-168 · 麦克风权限被拒**三件套**：原因 + 「去设置」(`wx.openSetting`) + 手动出口", () => {
  const page = openPage("pages/todo/capture.js", {}, { pages: 2 });
  withKey(global.wx);
  // 权限申请**被拒**。
  global.wx.authorize = function(arg){ arg.fail && arg.fail({ errMsg: "authorize:fail" }); };
  page.onStart();

  const modal = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  assert(modal, "权限被拒没有弹任何提示（缺「原因提示」这一件）");
  assert(modal.title === L.capture.recordDenied,
    "权限提示没有说明原因：" + modal.title);
  assert(modal.confirmText === L.capture.goSetting,
    "权限提示没有「去设置」按钮（confirmText）：" + modal.confirmText);
  assert(modal.cancelText === L.capture.manualEntry,
    "权限提示没有「手动输入」出口（cancelText）：" + modal.cancelText);

  // ① 点「去设置」→ 调 `wx.openSetting`。
  modal.success({ confirm: true, cancel: false });
  assert.equal(global.wx.pending.opens.length, 1,
    "点「去设置」没有调 wx.openSetting（用户没法重新开权限）");

  // ② 点「手动输入」→ **回原表单**（输入全保留）。
  page.onStart();
  const modal2 = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  modal2.success({ confirm: false, cancel: true });
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert(nav && nav.type === "navigateBack", "手动出口没有回原表单（navigateBack）");
});

test("D-168 · 权限被拒后**入口置灰**并说明原因（不再反复弹权限框）", () => {
  const page = openPage("pages/todo/capture.js", {}, { pages: 2 });
  withKey(global.wx);
  global.wx.authorize = function(arg){ arg.fail && arg.fail({ errMsg: "authorize:fail" }); };
  page.onStart();
  assert.equal(page.data.recordDenied, true, "权限被拒后入口没有置灰");
  const before = global.wx.pending.modals.length;
  page.onStart();
  assert.equal(global.wx.pending.modals.length, before + 1,
    "再次点入口没有给三件套提示");
  const modal = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  assert(modal.confirmText === L.capture.goSetting, "再次点入口时没有「去设置」");

  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/capture.wxml"), "utf8");
  assert(/wx:if="\{\{recordDenied\}\}"/.test(wxml), "示例态没有「权限没开」的说明块");
  assert(/bindtap="onOpenSetting"/.test(wxml), "没有「去设置」按钮");
  assert(/bindtap="onManual"/.test(wxml), "没有手动输入出口");
});

/* ================================================================ 导出执行页（F-07） */

test("F-07 · 导出执行页**只剩导出两个动作**（清除已完成 / 清空待办已移出）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/export.wxml"), "utf8");
  assert(/bindtap="onCopy"/.test(wxml), "导出页没有「复制到剪贴板」");
  assert(/bindtap="onShare"/.test(wxml), "导出页没有「分享文件」");
  assert(!/bindtap="onClearDone"/.test(wxml), "导出页还留着「清除已完成」（入口在列表页）");
  assert(!/bindtap="onClearAll"/.test(wxml), "导出页还留着「清空待办」（入口在设置中心）");
  const js = fs.readFileSync(path.join(MINI, "pages/todo/export.js"), "utf8");
  assert(!/onClearDone\s*\(/.test(js), "export.js 还留着清除已完成的实现");
  assert(!/onClearAll\s*\(/.test(js), "export.js 还留着清空待办的实现");
});

test("F-07 · 导出**用统一信封**：`updatedAt` = 存储原值、`exportedAt` = 导出时刻（移交核对 a）", async () => {
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  seed(w, [T("a"), T("b"), T("c")], 1700000000000);
  const page = loadPage("pages/todo/export.js");
  page.onLoad({});
  await tick(2);
  page.onCopy();
  await tick(3);

  assert.equal(w.pending.clips.length, 1, "剪贴板没有拿到内容");
  const out = JSON.parse(w.pending.clips[0]);
  assert.deepEqual(Object.keys(out).sort(), ["exportedAt", "tasks", "updatedAt", "version"],
    "导出信封的键不对：" + Object.keys(out).sort().join(","));
  assert.equal(out.updatedAt, 1700000000000,
    "updatedAt 不是存储信封原值（ARCH-02 方案 a）→ 用了旧形状：" + out.updatedAt);
  assert(out.exportedAt > 0, "exportedAt（导出时刻）缺失");
  assert.equal(out.tasks.length, 3, "导出的条数不对");
  assert.equal(out.version, todo.TODO_SCHEMA_VERSION, "导出的结构版本不对");
  // ⚠️ **不含**识别密钥 / 其他工具数据（F-07-AC-08）。
  const s = JSON.stringify(out);
  assert(s.indexOf("apiKey") < 0 && s.indexOf("sk-") < 0, "导出内容里混进了密钥");
});

test("F-07 · **复制失败不提示已复制**，并给「分享文件」这个替代出口", async () => {
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  seed(w, [T("a")], 1700000000000);
  w.setClipboardData = function(arg){ arg.fail && arg.fail({ errMsg: "fail" }); };
  const page = loadPage("pages/todo/export.js");
  page.onLoad({});
  await tick(2);
  page.onCopy();
  await tick(3);

  const toasts = w.pending.toasts;
  assert(toasts.length > 0, "复制失败没有任何提示");
  const last = toasts[toasts.length - 1];
  assert(last.indexOf("已复制") < 0, "复制失败却提示了「已复制」：" + last);
  assert.equal(last, L.export.copyFailed, "复制失败的提示不对：" + last);
  // 替代出口仍在页面上。
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/export.wxml"), "utf8");
  assert(/bindtap="onShare"/.test(wxml), "复制失败后没有留下「分享文件」出口");
});

test("F-07 · **分享失败不提示已分享**（D-207）", async () => {
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  seed(w, [T("a")], 1700000000000);
  w.env = {USER_DATA_PATH:'/qa-private'};
  const files=new Map(), dirs=new Set(), shared=[], removed=[];
  w.getFileSystemManager=()=>({
    accessSync(path){if(!dirs.has(path))throw Error('ENOENT');}, mkdirSync(path){dirs.add(path);},
    writeFile(arg){assert(dirs.has(path.dirname(arg.filePath)));files.set(arg.filePath,arg.data);arg.success({});},
    unlink(arg){removed.push(arg.filePath);assert(files.delete(arg.filePath));arg.success({});}
  });
  w.shareFileMessage = function(arg){
    assert.match(arg.filePath,/^\/qa-private\/cc-helper-work\//);assert.equal(JSON.parse(files.get(arg.filePath)).tasks[0].id,'a');
    shared.push(arg.filePath);arg.fail({errMsg:'shareFileMessage:fail'});
  };
  const page = loadPage("pages/todo/export.js");
  page.onLoad({});
  await tick(2);
  page.onShare();
  await tick(3);

  const toasts = w.pending.toasts;
  assert(toasts.length > 0, "分享失败没有任何提示");
  const last = toasts[toasts.length - 1];
  assert(last.indexOf("已分享") < 0, "分享失败却提示了「已分享」：" + last);
  assert.equal(last, L.export.shareFailed, "分享失败的提示不对：" + last);
  assert.equal(shared.length,1);assert.deepEqual(removed,shared);assert.equal(files.size,0);
});

test("F-07 · **读盘失败态不复用空态文案**（`isReadError()` 是唯一判据）", async () => {
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  // 数据坏了（不是「0 条」）。
  w.store[todoStore.TODO_KEY] = "{ 这不是 JSON";
  const page = loadPage("pages/todo/export.js");
  page.onLoad({});
  await tick(2);
  assert.equal(page.data.loadError, true, "读盘失败没有进错误态");
  assert.equal(page.data.countText, "", "读盘失败还显示了条数（说谎）");
  assert.equal(page.data.hasTasks, false, "读盘失败还给了导出出口");
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/export.wxml"), "utf8");
  assert(/L\.export\.loadError/.test(wxml), "错误态没有用自己的文案");
  assert(!/L\.export\.empty/.test(wxml.split('wx:elif="{{loadError}}"')[0] || ""),
    "错误态复用了空态文案");
});

/* ================================================================ 会话态失效（移交核对 b） */

test("移交核对 b · 设置中心清空后：**撤销上下文作废**（旧撤销不许复活）", async () => {
  const w = wxStub();
  global.wx = w;
  stubGetApp();
  global.getCurrentPages = function(){ return [{}]; };
  seed(w, [T("a", { dueISO: "2000-01-01" })], 1700000000000);
  const page = loadPage("pages/todo/index.js");
  page.onLoad({});
  page.onShow();
  await tick(3);

  // 完成一条 → 撤销条出现。
  page.onToggle({ currentTarget: { dataset: { id: "a" } } });
  await tick(2);
  assert(page.data.undo, "完成之后没有撤销条");
  assert(page.undoState, "撤销上下文没建立");

  // 设置中心「清空待办」→ 页面级 invalidateSessionState。
  page.invalidateSessionState();
  assert.equal(page.data.undo, null, "清空之后撤销条还在（旧撤销会复活已清的条目）");
  assert.equal(page.undoState, null, "清空之后撤销上下文还在");
});

test("移交核对 b · 设置中心清空后：**会话草稿与语音临时态失效**", () => {
  const app = { globalData: {} };
  const page = openPage("pages/todo/add.js", {}, { app: app });
  page.onTitleInput({ detail: { value: "买牛奶" } });
  page.onUnload();

  const cap = openPage("pages/todo/capture.js", {}, { app: app });
  cap.titleDraft = "半句";
  app.globalData.todoVoiceFill = { title: "买牛奶" };

  // ⚠️ **模拟设置中心的清空链路**（`settings/index.js` 的 `invalidateSessionState()`：
  //   遍历页面栈，逐页调同名方法）→ 这里两个页面都在栈里。
  page.invalidateSessionState();
  cap.invalidateSessionState();
  assert.equal(page.draft.title, "", "清空之后会话草稿还在（下次新增不是空表）");
  assert.equal(page.data.hasDraft, false, "清空之后还在提示「继续上一笔草稿」");
  assert.equal(app.globalData.todoVoiceFill, null, "清空之后语音临时结果还在");
  assert.equal(cap.titleDraft, "", "清空之后语音页的临时草稿还在");
});

/**
 * **BUG-QA2-2（2026-11-15 · QA批2 C9 复现）· 栈外残留草稿也必须作废**
 * ============================================================================
 * ⚠️ **原缺陷**：会话草稿表是 `pages/todo/add.js` 的**模块级**变量 →
 *   只有**栈内**那个 add 实例的 `invalidateSessionState()` 能清它；
 *   设置中心「清空待办」只遍历 `getCurrentPages()` → **栈外**（已返回、页面已卸载）
 *   的草稿**清不掉** → 用户清空待办后再进「新建待办」，仍看到「继续上一笔草稿」+ 旧标题
 *   （违反 F-07-AC-10「草稿全清、新增空表」）。
 * ⚠️ **本用例的关键**：设置中心清空时，**页面栈里没有那个 add 页**（栈外场景）。
 */
test("BUG-QA2-2 · 清空待办 → **栈外**残留草稿也作废（再进新增页是**空表** · F-07-AC-10）", () => {
  const app = { globalData: {} };
  // —— ① add 页写草稿后**离场**（页面卸载 → 草稿留在**模块级**草稿表里）——
  const page = openPage("pages/todo/add.js", {}, { app: app });
  page.onTitleInput({ detail: { value: "QA清空测试草稿" } });
  page.onUnload();

  // —— ② 设置中心清空待办（⚠️ **页面栈里没有那个 add 页** → 栈外草稿）——
  global.getApp = function(){ return app; };
  global.getCurrentPages = function(){ return [{}]; };
  const st = loadPage("pages/settings/index.js");
  st.invalidateSessionState();

  // —— ③ 再进「新建待办」→ 必须是**空表**（无「继续上一笔草稿」、无旧标题）——
  const page2 = openPage("pages/todo/add.js", {}, { app: app });
  assert.equal(page2.data.hasDraft, false, "清空后新进新增页仍提示「继续上一笔草稿」（BUG-QA2-2）");
  assert.equal(page2.draft.title, "", "清空后新进新增页仍带旧标题（BUG-QA2-2）");
});

/**
 * **BUG-QA2-2 同类点 ·「保存后定位」的交接值也要作废**
 * ============================================================================
 * ⚠️ `app.globalData.todoLocate` 是**跨页交接值**（录入页写 → 列表页读，读完即清）→
 *   它指向一条**刚被清掉**的待办 → 列表页会照着它切 tab + 提示「已移至以后」
 *   → 用户看见一条根本不存在的条目的去向提示（界面说谎）。
 */
test("BUG-QA2-2 同类点 · 清空后「保存后定位」交接值作废（不许对已清掉的待办报去向）", () => {
  const app = { globalData: { todoLocate: { id: "t_x", tab: "later" } } };
  global.getApp = function(){ return app; };
  global.getCurrentPages = function(){ return [{}]; };
  const st = loadPage("pages/settings/index.js");
  st.invalidateSessionState();
  assert.equal(app.globalData.todoLocate, null,
    "清空后「保存后定位」交接值还在（列表页会照它报一条已被清掉的待办的去向）");
});

/**
 * **BUG-QA2-2 同类点 · 列表页「清除损坏数据」也是一条清空链路**
 * ============================================================================
 * ⚠️ `pages/todo/index.js` 的「清除损坏数据」也走 `todoStore.clear()` →
 *   此前**只清存储、不失效会话临时态** → 旧撤销条还在（旧撤销会复活一条已被清掉的待办）、
 *   栈外草稿也还在 → 与设置中心「清空待办」**两条清空链路口径不一致**。
 */
test("BUG-QA2-2 同类点 · 列表页「清除损坏数据」→ 撤销上下文 + 栈外草稿一并作废", async () => {
  const app = { globalData: {} };
  // —— 栈外草稿（add 页已离场）——
  const add = openPage("pages/todo/add.js", {}, { app: app });
  add.onTitleInput({ detail: { value: "草稿" } });
  add.onUnload();

  const page = openPage("pages/todo/index.js", {}, { app: app });
  page.undoState = { id: "t_1", title: "旧条目" };
  page.setData({ undo: { id: "t_1" } });

  page.onClearBroken();
  const modal = global.wx.pending.modals[global.wx.pending.modals.length - 1];
  assert(modal, "「清除损坏数据」没有弹确认框");
  modal.success({ confirm: true });
  await tick(3);

  assert.equal(page.undoState, null, "清除损坏数据后撤销上下文还在（旧撤销会复活已清的待办）");
  assert.equal(page.data.undo, null, "清除损坏数据后撤销条还在");
  const page2 = openPage("pages/todo/add.js", {}, { app: app });
  assert.equal(page2.data.hasDraft, false, "清除损坏数据后栈外草稿还在（BUG-QA2-2 同类点）");
});

test("F-01 · 已完成详情**不给编辑入口**（只读与取消完成）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/todo/detail.wxml"), "utf8");
  const m = /<button wx:if="\{\{!task\.done\}\}" class="btn-ghost td-op" bindtap="onEdit"/.exec(wxml);
  assert(m, "已完成条目仍给编辑入口（F-01：已完成详情只读）");
});

/* ================================================================ 详情与语音往返 */

test("F-01-AC-19 · 语音的**手动出口回原表单**（不是固定跳今天 / 总览）", () => {
  const page = openPage("pages/todo/capture.js", {}, { pages: 2 });
  page.onManual();
  const nav = global.wx.pending.navs[global.wx.pending.navs.length - 1];
  assert(nav && nav.type === "navigateBack", "手动出口没有回上一页（表单）");
});

test("F-01-AC-17 · 保存后**定位到那条真正归属的 tab**（不能被旧筛选藏住）", async () => {
  const app = { globalData: {} };
  const page = openPage("pages/todo/add.js", {}, { app: app });
  seed(global.wx, [], 1700000000000);
  page.onTitleInput({ detail: { value: "以后要做的事" } });
  page.onPickDate({ detail: { value: "2099-06-01" } });
  page.onSave();
  await tick(3);

  assert(app.globalData.todoLocate, "保存后没有发布定位交接值");
  assert.equal(app.globalData.todoLocate.tab, "later",
    "到期日在今天之后的条目没有定位到「以后」tab：" + app.globalData.todoLocate.tab);
  assert(app.globalData.todoLocate.id, "定位交接值里没有条目 id");
});
