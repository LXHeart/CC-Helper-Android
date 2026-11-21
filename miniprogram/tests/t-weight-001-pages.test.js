/**
 * T-weight-001 · 瘦了么本轮增量的**页面层回归**（D-203 / D-204 / D-168 / D-182 维持）
 * ============================================================================
 * 覆盖本轮改动的**可观察行为**（页面层）：
 * - **F-01-AC-15/16（D-204 · T-004 移交项）**：首页双通道固定可达、**设置入口常驻**
 *   （空态也够得着）、趋势 / 记录次级、**有目标无记录**说清楚且不显示假进度；
 * - **F-02-AC-22/23/24**：**按来源保存 / 取消**、**原值越界拒绝（不被取整救活）**、
 *   改期后定位并说清去了哪；
 * - **F-03-AC-17/18 · D-168**：两条语音路径**提交方式不同**、**缺日期禁直存（不暗补今天）**、
 *   **权限三件套**（原因 + 「去设置」+ 手动出口）、缺密钥返回**流程态保留**；
 * - **F-04-AC-16/17/18**：**次数随窗口**、**窗口空态**（不称全库空 + 有恢复出口）、**缺测断线**；
 * - **F-05-AC-15/16**：**目标草稿隔离**、**取消**、**清除目标二次确认**；
 * - **F-06-AC-14/15 · D-204**：详情**字段「修改」入口**、阅读顺序、**删除独立区域**、
 *   删除后回列表**相邻行**；
 * - **F-07-AC-14/16/17/19**：**设置往返保留滚动**、**七个页面都有 `invalidateSessionState`**；
 *   ⚠️ **E2E-BUG-weight-001 修复轮（2026-11-16）补**：**「趋势→设置」来源链路**
 *   （趋势页顶栏「设置」入口 + 落点分组 + 返回回**原窗口与原滚动**）
 *   —— 此前只测了**首页**来源，趋势来源是盲区（③实测缺陷落在这里）。
 *
 * ⚠️ **期望值一律独立手算**（不「跑一遍实现再抄它的输出」）。
 * ⚠️ **取整口径不回归**（D-164）：135.55 斤 → 67800 g 且提示；148 lb → 67132 g 不量化。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");

const core = require("../utils/core.js");
const weight = require("../utils/weight.js");
const i18n = require("../i18n/index.js");
const weightData = require("../i18n/weight-data.js");
const handoff = require("../utils/weight-handoff.js");
const { makeWxStub, loadPage, stubGetApp, loadStoredDB, tick } = require("./_page-helpers.js");

const MINI = path.resolve(__dirname, "..");
const L = i18n.ns("weight");

/* ------------------------------------------------------------------ 夹具 */

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天（页面层用同一个口径）。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 今天往前 n 天（`YYYY-MM-DD`）。 */
function backDays(n){
  const d = new Date(todayISO() + "T00:00:00");
  d.setDate(d.getDate() - n);
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 造一条体重记录（**字段照 `utils/weight.js` 的模型**）。 */
function R(id, grams, date, over){
  return Object.assign({
    id: id, weightG: grams, unit: "kg", date: date, note: "",
    source: "manual", edited: false, rawText: "", createdAt: 1
  }, over || {});
}

/** 只含体重所需字段的库。 */
function dbWith(records, settings){
  return {
    schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: false, deviceId: "d-test-00000001",
    categories: [], items: [], lastCategory: null, lastShelfByCat: {},
    weights: records || [], weightSettings: settings || {}
  };
}

/** 给页面用的 wx 桩（**导航 / 弹窗 / 权限 / 画布** 都可观测）。 */
function wxStub(opts){
  opts = opts || {};
  const w = makeWxStub();
  w.pending.navs = [];
  w.pending.modals = [];
  w.pending.opens = [];
  w.pending.scrolls = [];
  w.pending.authorizes = 0;
  w.pending.ctx = { strokes: 0, moves: 0, lines: 0, dash: [], strokeStyle: "", strokeLog: [] };
  w.navigateTo = function(a){ w.pending.navs.push({ type: "navigateTo", url: a.url }); };
  w.redirectTo = function(a){ w.pending.navs.push({ type: "redirectTo", url: a.url }); };
  w.reLaunch = function(a){ w.pending.navs.push({ type: "reLaunch", url: a.url }); };
  w.navigateBack = function(a){ w.pending.navs.push({ type: "navigateBack" }); };
  w.nextTick = function(fn){ fn(); };
  w.pageScrollTo = function(a){ w.pending.scrolls.push(a); };
  /** 弹窗**只记录不自动确认** → 测试自己回 confirm / cancel。 */
  w.showModal = function(arg){ w.pending.modals.push(arg); };
  w.openSetting = function(arg){ w.pending.opens.push(arg || {}); };
  /** 已配置识别密钥（`opts.hasKey`）→ 通道可启动（F03-B1 的判据就是有没有密钥）。 */
  if (opts.hasKey) w.setStorageSync("shelf-life-manager-v1_aikey", "sk-test");
  /** 麦克风权限：默认**成功**；`opts.denyAuth` 时**失败**（模拟用户拒绝）。 */
  w.authorize = function(arg){
    w.pending.authorizes++;
    if (opts.denyAuth){ arg.fail && arg.fail({}); return; }
    arg.success && arg.success({});
  };
  /** 画布桩：**记录**绘制调用（断线测试数的是**曲线起笔**次数，不是总 stroke 数
   *  —— 网格线也会 stroke）。
   *  ⚠️ **BUG-QA2-4（2026-11-15）**：MA7 参考线要用 `save()/restore()/setLineDash()` →
   *   桩里必须补上这三个 API（真实 canvas 有），并**记下每次 stroke 时的虚线样式与颜色**
   *   → 单测才能断言「那条线真的是虚线、真的是 --chart-art 色」。 */
  const ctx = w.pending.ctx;
  const fakeCtx = {
    scale(){}, clearRect(){}, beginPath(){},
    // ⚠️ **只数「曲线起笔」**：曲线用 `--primary`（#4d3045）；
    //   网格线是 #ded5c8、MA7 参考线是 #cdc2b4（虚线）→ 都不算进段数。
    moveTo(x){ if (x > 0 && ctx.strokeStyle === "#4d3045") ctx.moves++; }, lineTo(){ ctx.lines++; },
    arc(){}, fill(){}, stroke(){ ctx.strokes++; ctx.strokeLog.push({ dash: ctx.dash.join(","), style: ctx.strokeStyle }); },
    save(){ ctx.saved = (ctx.saved || 0) + 1; },
    restore(){ ctx.restored = (ctx.restored || 0) + 1; ctx.dash = []; },
    setLineDash(arr){ ctx.dash = Array.isArray(arr) ? arr.slice() : []; },
    set strokeStyle(v){ ctx.strokeStyle = v; }, set fillStyle(v){ ctx.fillStyle = v; }, set lineWidth(v){ ctx.lineWidth = v; }
  };
  const node = { width: 0, height: 0, getContext(){ return fakeCtx; } };
  /**
   * 选择器查询桩。
   * ⚠️ **`scrollOffset(cb)` 必须真的回调**（E2E-BUG-weight-001 修复轮 · 2026-11-16）：
   *   原桩把 `scrollOffset` 的**回调丢掉**了 → 页面层的 `saveScroll()` 永远拿不到滚动位置
   *   → 「离页记位置 / 回来放回原处」这条链路在单测里**根本测不到**（假绿：
   *   断言只能靠手工塞 `page.savedScrollTop` 绕过去 → 保存路径一旦真的坏掉，测不出来）。
   *   → 现在按真机语义：`scrollOffset(cb)` 登记回调 → `exec()` 时用 `opts.scrollTop` 兑现。
   *   ⚠️ `opts.scrollTop` 缺省 0 → 其余用例的滚动行为与改动前一致（0 = 不恢复）。
   */
  w.createSelectorQuery = function(){
    const q = {
      in(){ return q; }, select(){ return q; }, selectViewport(){ return q; },
      fields(){ return q; }, boundingClientRect(){ return q; },
      scrollOffset(cb){ q._scrollCb = cb; return q; },
      exec(cb){
        const res = [{ node: node, width: 300, height: 240, top: 100,
                       scrollTop: (opts.scrollTop || 0) }];
        if (q._scrollCb) q._scrollCb(res[0]);
        if (cb) cb(res);
      }
    };
    return q;
  };
  return w;
}

/** 装载一个瘦了么页面（**onLoad 同步可达**：ready 桩是同步兑现的）。 */
function openPage(rel, records, settings, query, opts){
  opts = opts || {};
  global.wx = wxStub(opts);
  stubGetApp();
  global.getCurrentPages = function(){ return opts.pages || [{}, {}]; };
  core.setDB(dbWith(records || [], settings));
  const page = loadPage(rel);
  page.onLoad(query || {});
  return page;
}

/** 页面栈里**上一页**（用于「通知来源页」）。 */
function prevPage(extra){
  return Object.assign({ onRecordSaved: function(){}, onRecordDeleted: function(){} }, extra || {});
}

/* ================================================================ 首页（F-01） */

test("首页 · **设置入口常驻**（空态 / 加载态 / 错误态都够得着）· T-004 移交项（F-01-AC-16）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/index.wxml"), "utf8");
  const topAt = wxml.indexOf('class="topbar"');
  const loadAt = wxml.indexOf('wx:if="{{loading}}"');
  const elseAt = wxml.indexOf("<block wx:else>");
  assert(topAt > 0, "首页找不到顶栏");
  assert(loadAt > 0, "首页找不到加载态分支");
  assert(topAt < loadAt,
    "顶栏排在加载态之后 → 空态 / 加载态 / 错误态下设置入口不可达（F-01-AC-16：目标仍可在设置清除）");
  assert(topAt < elseAt,
    "顶栏落在 `wx:else`（有记录态）分支里 → 空态时没有设置入口（T-004 移交项的缺口）");
  assert(/class="topbar-btn"[^>]*bindtap="onSettings"/.test(wxml), "顶栏没有设置入口");
});

test("首页 · 空态也有「全部记录」出口 + 底部双通道固定可达（F-01-AC-15 · D-204）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/index.wxml"), "utf8");
  assert(/class="empty-records"[^>]*bindtap="onList"/.test(wxml),
    "空态没有「全部记录」入口 → 0 条时这个去处就断了（F-01-AC-15）");
  // 底部固定双通道：**记一笔**（主）+ **说一句**（次）。
  assert(/class="wt-actions"/.test(wxml), "首页没有底部固定动作区（双通道要固定可达）");
  assert(/class="btn-primary wt-action-main"[^>]*bindtap="onAdd"/.test(wxml), "底部没有主通道「记一笔」");
  assert(/class="quick-item[^"]*"[^>]*bindtap="onVoice"/.test(wxml), "底部没有次通道「说一句」");
  // 趋势 / 记录是**次级卡**（不是首屏的大深色块）。
  assert(/class="card trend-card"/.test(wxml), "趋势缩略不是次级卡");
  assert(/class="card recent-card"/.test(wxml), "最近记录不是次级卡");
});

test("首页 · **有目标但一条记录都没有** → 说清楚，且**不显示假进度**（F-01-AC-16）", () => {
  // 0 条记录 + 已存目标。
  const page = openPage("pages/weight/index.js", [], { targetWeightG: 60000, unit: "kg" });
  assert.equal(page.data.empty, true, "0 条记录没进空态");
  assert.equal(page.data.goalSaved, true, "有目标没记录时没有告诉用户「目标已存」");
  assert.equal(page.data.goal, null, "0 条记录却渲染出了进度块（= 假进度）");
  // 有记录 → 目标块照常出现。
  const page2 = openPage("pages/weight/index.js", [R("a", 67000, todayISO())], { targetWeightG: 60000, unit: "kg" });
  assert.equal(page2.data.goalSaved, true, "有目标时 goalSaved 应为真");
  assert(page2.data.goal, "有记录 + 有目标却没有进度块");
});

test("首页 · 双通道与设置入口**都带对来源**（F-02-AC-22 · D-210）", () => {
  const page = openPage("pages/weight/index.js", [], {});
  page.onAdd();
  page.onSettings();
  page.onList();
  const navs = global.wx.pending.navs;
  assert.equal(navs[0].url, "/pages/weight/add?from=home",
    "首页「记一笔」没带来源标记 → 保存后回不到首页（F-02-AC-22「按来源返回」）");
  assert.equal(navs[1].url, "/pages/settings/index?focus=weight",
    "设置入口没走统一设置中心的瘦了么分组（D-210 / T-004 接线）");
  assert.equal(navs[2].url, "/pages/weight/list", "「全部记录」入口跳错了页面");
});

/* ================================================================ 记一笔（F-02） */

test("记一笔 · **原值越界拒绝**，不被取整「救活」（F-02-AC-24）", () => {
  const page = openPage("pages/weight/add.js", [], {});
  // 9.999 kg → 取整后是 10 kg（合法）→ 但**原值**越界 → 拒绝。
  page.onValueInput({ detail: { value: "9.999" } });
  assert.equal(page.data.canSave, false, "9.999 kg 被取整救活成 10 kg（F-02-AC-24）");
  assert.equal(page.data.form.err, L.err.E_WT_RANGE, "9.999 kg 没给区间错误：" + page.data.form.err);
  // 500.001 kg → 同理。
  page.onValueInput({ detail: { value: "500.001" } });
  assert.equal(page.data.canSave, false, "500.001 kg 被取整救活成 500 kg（F-02-AC-24）");
  // 10 / 500 kg **含端点** → 合法。
  page.onValueInput({ detail: { value: "10" } });
  assert.equal(page.data.canSave, true, "10 kg（端点）被拒了");
  page.onValueInput({ detail: { value: "500" } });
  assert.equal(page.data.canSave, true, "500 kg（端点）被拒了");
});

test("记一笔 · **取整口径不回归**（D-164）：135.55 斤 → 67800 g 且提示；148 磅 → 67132 g 不量化", () => {
  const page = openPage("pages/weight/add.js", [], {});
  page.onPickUnit({ currentTarget: { dataset: { key: "jin" } } });
  page.onValueInput({ detail: { value: "135.55" } });
  assert.equal(page.data.canSave, true, "135.55 斤被判非法");
  // ⚠️ **四舍五入到 0.1 kg**（D-164）：67775 g → **67800 g**（不是截断的 67700）。
  assert.equal(weight.normalizeWeightInput("135.55", "jin").grams, 67800,
    "135.55 斤没有四舍五入到 67800 g（D-164 取整口径回归）");
  assert(page.data.form.notice.indexOf("135.6") >= 0,
    "135.55 斤没有提示 0.1 kg 取整结果：" + page.data.form.notice);
  page.onPickUnit({ currentTarget: { dataset: { key: "lb" } } });
  page.onValueInput({ detail: { value: "148" } });
  assert.equal(page.data.canSave, true, "148 磅被判非法");
  assert.equal(page.data.form.notice, "", "148 磅不该触发取整提示（D-164：只对超过 1 位小数生效）");
});

test("记一笔 · **取消**按来源回，且**不落库**（F-02-AC-22 · D-203）", () => {
  // 来源 = 首页 → 回上一页（首页）。
  const page = openPage("pages/weight/add.js", [], {}, { from: "home" });
  page.onCancel();
  const navs = global.wx.pending.navs;
  assert.equal(navs.length, 1, "取消没有产生导航");
  assert.equal(navs[0].type, "navigateBack", "来源=首页时取消应回上一页：" + navs[0].type);
  assert.equal(core.getDB().weights.length, 0, "取消却写了一条记录");
  // F-02-AC-22 来源表：总览取消回原实例；保存才去体重首页。
  const page2 = openPage("pages/weight/add.js", [], {}, {});
  page2.onCancel();
  const navs2 = global.wx.pending.navs;
  assert.equal(navs2[0].type, "navigateBack", "总览来源取消应回原实例：" + navs2[0].type);
  assert.equal(core.getDB().weights.length, 0, "总览取消却写了一条记录");
});

test("记一笔 · 保存**按来源返回**并**落一条**（F-02-AC-22 / F-02-AC-25）", async () => {
  const page = openPage("pages/weight/add.js", [], {}, { from: "list" });
  await loadStoredDB(global.wx, core.getDB()); // IF05: production read qualifies this write.
  page.onValueInput({ detail: { value: "67.5" } });
  page.onSave();
  await tick(3);
  assert.equal(core.getDB().weights.length, 1, "保存后没有落一条记录");
  assert.equal(core.getDB().weights[0].weightG, 67500, "落库克数不对：" + core.getDB().weights[0].weightG);
  const navs = global.wx.pending.navs;
  assert.equal(navs.length, 1, "保存后没有导航");
  assert.equal(navs[0].type, "navigateBack", "来源=列表时保存应回列表：" + navs[0].type);
});

/* ================================================================ 语音（F-03 / D-168） */

test("语音 · **权限被拒三件套**：原因 + 「去设置」+ 手动出口，且**不反复申请**（D-168）", () => {
  const page = openPage("pages/weight/voice.js", [], {}, { from: "home" }, { denyAuth: true, hasKey: true });
  page.onStart();
  assert.equal(page.data.recordDenied, true, "权限被拒后入口没有置灰（D-168「入口状态」）");
  const modal = global.wx.pending.modals[0];
  assert(modal, "权限被拒没有给原因说明");
  assert.equal(modal.title, L.voice.permissionDenied, "弹窗标题没有说清原因");
  assert.equal(modal.confirmText, L.voice.goSetting, "弹窗没有「去设置」出口（D-168 三件套②）");
  assert.equal(modal.cancelText, L.voice.manual, "弹窗没有手动出口（D-168 三件套③）");
  // 确认 → 打开小程序设置页（`wx.openSetting`）。
  modal.success({ confirm: true, cancel: false });
  assert.equal(global.wx.pending.opens.length, 1, "「去设置」没有调用 wx.openSetting");
  // ⚠️ **再点「开始录音」不再申请权限**（不反复弹权限框）。
  page.onStart();
  assert.equal(global.wx.pending.authorizes, 1, "被拒后还在反复申请麦克风权限（D-168）");
});

test("语音 · 权限被拒的**手动出口**回手填（D-168 三件套③ · F-03-AC-17）", () => {
  const page = openPage("pages/weight/voice.js", [], {}, { from: "home" }, { denyAuth: true, hasKey: true });
  page.onStart();
  const modal = global.wx.pending.modals[0];
  modal.success({ confirm: false, cancel: true });
  const navs = global.wx.pending.navs;
  assert.equal(navs.length, 1, "手动出口没有产生导航");
  assert.equal(navs[0].url, "/pages/weight/add", "手动出口没回手填页：" + navs[0].url);
});

test("语音 · **首页直存必须有日期**，**不暗补今天**（F-03-AC-18 · D-204）", () => {
  const page = openPage("pages/weight/voice.js", [], {}, { from: "home" });
  // 模拟「听到 135 斤但没说日期」→ 核对浮层有体重、**没有日期**。
  page.weightDraft = "67.5";
  page.noteDraft = "";
  page.setData({ stage: "review", review: {
    weightText: "67.5", weightUnit: L.unit.kg, dateISO: "", dateText: "",
    noteText: "", dateMissing: true, canSave: false
  }});
  page.onConfirm();
  assert.equal(core.getDB().weights.length, 0, "没日期却落了一条记录（暗补今天 = 界面说谎）");
  const toasts = global.wx.pending.toasts;
  assert(toasts.length > 0 && toasts[toasts.length - 1] === L.voice.needDate,
    "缺日期时没有提示要补日期：" + JSON.stringify(toasts));
});

test("语音 · **两条路径的提交方式不同**（F-03-AC-17 · D-204）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/voice.wxml"), "utf8");
  assert(/from === 'add' \? L\.voice\.confirmFill : L\.voice\.confirm/.test(wxml),
    "确认按钮没有按来源换文案（D-204：首页「确认并保存」/ 表单「确认回填」）");
  assert(weightData.voice.confirm !== weightData.voice.confirmFill,
    "两条路径的确认文案相同 → 用户以为已经记好了");
  // 表单来源 → **只回填不落库**。
  const page = openPage("pages/weight/voice.js", [], {}, { from: "add" });
  page.weightDraft = "67.5";
  page.noteDraft = "";
  page.setData({ stage: "review", review: {
    weightText: "67.5", weightUnit: L.unit.kg, dateISO: todayISO(), dateText: "",
    noteText: "", dateMissing: false, canSave: true
  }});
  page.onConfirm();
  assert.equal(core.getDB().weights.length, 0, "表单来源竟然落了库（应只回填）");
  assert(handoff.hasPending(), "表单来源没有把结果交回录入页");
  const navs = global.wx.pending.navs;
  assert.equal(navs[0].type, "navigateBack", "表单来源确认后没回录入页：" + navs[0].type);
});

test("语音 · **缺密钥返回后流程态保留**（T-003 接线）：`stage` 不变，只刷密钥状态", () => {
  const page = openPage("pages/weight/voice.js", [], {}, { from: "home" });
  page.setData({ stage: "review", hasKey: false });
  // 用户在设置中心配好了密钥 → 回来时 `hasKey` 应刷新，**但流程态不动**。
  global.wx.setStorageSync("shelf-life-manager-v1_aikey", "sk-test");
  page.onShow();
  assert.equal(page.data.hasKey, true, "从设置中心回来后密钥状态没刷新（用户配好了却仍说没配）");
  assert.equal(page.data.stage, "review", "从设置中心回来后流程态被重置（用户要重新说一遍）");
});

test("记一笔 · **语音回填：数值与单位同进同出**，且**不覆盖已手填**（F-03-AC-19 · F03-B9）", () => {
  const page = openPage("pages/weight/add.js", [], {}, { from: "home" });
  // 用户**已经手填** 135 斤 → 语音回填**不许覆盖**（也不许把 135 解释成公斤）。
  page.onPickUnit({ currentTarget: { dataset: { key: "jin" } } });   // 空值时直接切单位
  page.onValueInput({ detail: { value: "135" } });
  page.pendingVoice = { text: "67.5", unit: "kg", date: backDays(1), note: "" };
  page.applyPendingVoice();
  assert.equal(page.valueDraft, "135", "语音回填覆盖了用户手填的数值（F-03-AC-19）");
  assert.equal(page.data.form.unit, "jin", "语音回填把用户手填的单位改了（数值与单位必须同进同出）");
  // 用户**没填** → 数值与单位**一起**进（不能只进数值、留着旧单位）。
  const page2 = openPage("pages/weight/add.js", [], {}, { from: "home" });
  page2.pendingVoice = { text: "135", unit: "jin", date: backDays(1), note: "" };
  page2.applyPendingVoice();
  assert.equal(page2.valueDraft, "135", "语音回填没填数值");
  assert.equal(page2.data.form.unit, "jin", "语音回填没把单位一起带进来（数值与单位必须同进同出）");
  // ⚠️ **日期**：用户自己动过 → 语音不许覆盖（F03-B9 的「已手填」判定）。
  const page3 = openPage("pages/weight/add.js", [], {}, { from: "home" });
  page3.onQuickDate({ currentTarget: { dataset: { iso: backDays(2) } } });
  page3.pendingVoice = { text: "135", unit: "jin", date: backDays(1), note: "" };
  page3.applyPendingVoice();
  assert.equal(page3.data.form.date, backDays(2), "语音回填覆盖了用户自己选的日期（F03-B9）");
});

/* ================================================================ 趋势（F-04） */

test("趋势 · **记录次数随窗口**（F-04-AC-16 · D-204：标签写明口径）", () => {
  const recs = [R("a", 67000, todayISO()), R("b", 68000, backDays(10)), R("c", 69000, backDays(40))];
  const page = openPage("pages/weight/stats.js", recs, {});
  assert.equal(page.data.freqText, "近 30 天记了 2 次", "30 天窗口的次数不对：" + page.data.freqText);
  page.onRange({ currentTarget: { dataset: { key: "90" } } });
  assert.equal(page.data.freqText, "近 90 天记了 3 次", "90 天窗口的次数不对：" + page.data.freqText);
  page.onRange({ currentTarget: { dataset: { key: "all" } } });
  assert.equal(page.data.freqText, "全部记了 3 次", "全部窗口的次数不对：" + page.data.freqText);
});

test("趋势 · **窗口空态**不称全库空，且**有恢复出口**（F-04-AC-17 · D-203）", () => {
  const recs = [R("a", 67000, backDays(40))];       // 只有 40 天前的历史
  const page = openPage("pages/weight/stats.js", recs, {});
  assert.equal(page.data.empty, false, "有历史却进了全库空态");
  assert.equal(page.data.hasChart, false, "窗口里没有记录却画了图");
  assert.equal(page.data.windowEmptyTitle, "近 30 天没有记录",
    "窗口空态没说清是哪个窗口：" + page.data.windowEmptyTitle);
  assert(page.data.windowEmptyTitle.indexOf(L.stats.emptyTitle) < 0,
    "窗口空态说了「还没有记录」—— 那是**全库为空**的说法（F-04-AC-17）");
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/stats.wxml"), "utf8");
  assert(/bindtap="onViewAllRange"/.test(wxml), "窗口空态没有「查看全部」出口");
  assert(/bindtap="onViewAllRecords"/.test(wxml), "窗口空态没有「查看全部记录」出口");
  assert(/bindtap="onAdd"/.test(wxml), "窗口空态没有「记一笔」出口");
});

test("趋势 · **缺测断线**：两点之间缺了日 → 画成两段（F-04-AC-18）", () => {
  const recs = [R("a", 67000, backDays(10)), R("b", 68000, backDays(2))];   // 中间缺了 8 天
  const page = openPage("pages/weight/stats.js", recs, {});
  const ctx = global.wx.pending.ctx;
  assert.equal(ctx.moves, 2,
    "缺测的两点被连成了一段（应为 2 段）：实际 " + ctx.moves + " 段");
});

test("趋势 · **同日两条照常连**（缺测 ≠ 同一天两条 · F-04-AC-10）", () => {
  const recs = [R("a", 67000, backDays(3)), R("b", 68000, backDays(3))];
  const page = openPage("pages/weight/stats.js", recs, {});
  const ctx = global.wx.pending.ctx;
  assert.equal(ctx.moves, 1, "同一天两条被断开了（那是同一天两次称重，不是缺测）：" + ctx.moves);
});

/**
 * **BUG-QA2-4（2026-11-15 · QA批2 D11）· 主图的 MA7 虚线参考线 + 图例**
 * ============================================================================
 * ⚠️ **原缺陷**：`drawChart()` 只画网格 / 实线 / 数据点 → **没有 MA7 虚线、也没有图例**
 *   （F-04 §「主图」第 ③ 条「虚线 = MA7（最近 7 条均值；不足 2 条不画）」；原型 `chartSVG()` 有
 *   `stroke-dasharray="4 3"` 的参考线 + `.legendline` 图例「最近7次参考均值」）。
 * ⚠️ **判据**：
 *   ① 画布上有一条**虚线**参考线（`setLineDash([4,3])`）且颜色 = `--chart-art`（#cdc2b4）；
 *   ② 图例有两条：实线「每次记录」+ 虚线「最近7次参考均值」（文案来自 i18n 字典）；
 *   ③ **不足 2 条 → 不画那条线、图例里也没有它**（F-04 §「主图」第 ③ 条）。
 */
test("BUG-QA2-4 · 趋势主图有 **MA7 虚线参考线 + 图例**（F-04 §主图③ · 不足 2 条不画）", () => {
  const recs = [R("a", 67000, backDays(2)), R("b", 68000, backDays(1)), R("c", 69000, todayISO())];
  const page = openPage("pages/weight/stats.js", recs, {});
  const ctx = global.wx.pending.ctx;

  // —— ① 画布上那条**虚线**参考线（--chart-art 色 + [4,3] 间隔）——
  const dashed = ctx.strokeLog.filter(function(s){ return s.dash === "4,3"; });
  assert.equal(dashed.length, 1, "主图上没有画 MA7 虚线参考线（BUG-QA2-4）：" + JSON.stringify(ctx.strokeLog));
  assert.equal(dashed[0].style, "#cdc2b4",
    "MA7 参考线不是 --chart-art 色（design-tokens「MA7 沿既有 --chart-art 虚线」）：" + dashed[0].style);

  // —— ② 图例：实线「每次记录」+ 虚线「最近7次参考均值」（文案走 i18n 字典）——
  const L = i18n.ns("weight");
  assert.equal(page.data.legend.length, 2, "图例应有两条（每次记录 / 最近7次参考均值）：" + JSON.stringify(page.data.legend));
  assert.equal(page.data.legend[0].kind, "solid", "图例第一条应是实线（每次记录）");
  assert.equal(page.data.legend[1].kind, "ma", "图例第二条应是虚线（最近7次参考均值）");
  assert.equal(page.data.legend[0].text, L.stats.legendRecord, "图例「每次记录」文案不对");
  assert.equal(page.data.legend[1].text, L.stats.legendMa7, "图例「最近7次参考均值」文案不对");
  // ⚠️ **标签必须写「参考均值」**（F-04:74「不冒称逐点移动平均走势」）——
  assert.equal(L.stats.legendMa7.indexOf("参考均值") >= 0, true, "MA7 图例文案没写明是「参考均值」");
  assert.equal(L.stats.legendMa7.indexOf("移动平均") >= 0, false, "MA7 图例文案冒称「移动平均」");

  // —— ③ **不足 2 条 → 不画那条线**（F-04 §主图③）——
  const one = openPage("pages/weight/stats.js", [R("a", 67000, todayISO())], {});
  const ctx1 = global.wx.pending.ctx;
  assert.equal(ctx1.strokeLog.filter(function(s){ return s.dash === "4,3"; }).length, 0,
    "只有 1 条记录时不该画 MA7 参考线（不足 2 条不画）");
  assert.equal(one.data.legend.filter(function(x){ return x.kind === "ma"; }).length, 0,
    "只有 1 条记录时图例里不该有 MA7 条目（不许承诺一条不存在的线）");
});

/* ================================================================ 设置（F-05 / F-07） */

/**
 * **E2E-BUG-weight-001（2026-11-16 修复轮）· 趋势页的「设置」入口**
 * ============================================================================
 * ⚠️ **原缺陷**：`pages/weight/stats.wxml` **全文无设置入口 / 无顶栏**
 *   → ①批准原型 `prototype/index.html:12384` 已定义的趋势顶栏「设置」入口**缺失**（实现遗漏）
 *   → AC **F-07-AC-14/17**「从趋势进设置中心 → 返回回**原来源、趋势窗口和滚动**」的来源链路**整体不可达**。
 * ⚠️ **失效点 = 入口缺失**（③已验：恢复机制本体 `saveScroll`/`restoreScroll` 存在且有效，
 *   身高 / 单位变更后重算正常）→ 本组用例只补**入口 + 来源链路**，
 *   **不改动恢复机制本体**（改动它 = 超出本缺陷范围）。
 * ⚠️ **期望值独立推导**：入口位置（状态分支之外）、导航 URL、滚动/窗口的保存与恢复，
 *   都从 AC 与真机语义推出，**不抄实现输出**。
 */
test("E2E-BUG-weight-001 · 趋势页有**「设置」入口**，且**常驻**（不在状态分支里 · F-07-AC-17）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/stats.wxml"), "utf8");
  // ① 入口存在，且**绑在页面自己的处理函数上**（绑错名字 = 真机点了没反应）。
  assert(/bindtap="onSettings"/.test(wxml),
    "趋势页没有「设置」入口（①原型已定义 · F-07-AC-17：从趋势进设置中心）");
  // ② 入口**显名**（用户看得出那是设置）+ 文案走 i18n 字典（页面层零中文字面量）。
  assert(/L\.stats\.settingsEntry/.test(wxml), "趋势页的设置入口文案没走 i18n 字典");
  assert.equal(typeof weightData.stats.settingsEntry, "string",
    "i18n 字典里没有 stats.settingsEntry（趋势页顶栏入口的文案）");
  assert(weightData.stats.settingsEntry.length > 0, "stats.settingsEntry 是空文案（顶栏会是个空按钮）");
  // ③ **入口必须在状态分支之外** → 加载态 / 读盘失败态 / 空态下**同样够得着**
  //    （与首页顶栏「设置入口常驻」的既有纪律同款 · D-204）。
  const entryAt = wxml.indexOf('bindtap="onSettings"');
  const loadingAt = wxml.indexOf('wx:if="{{loading}}"');
  const errAt = wxml.indexOf('wx:elif="{{loadError}}"');
  const emptyAt = wxml.indexOf('wx:elif="{{empty}}"');
  assert(entryAt > 0 && loadingAt > 0, "趋势页找不到设置入口或状态分支");
  assert(entryAt < loadingAt,
    "设置入口排在加载态分支之后 → 加载 / 读盘失败 / 空态下够不着设置（设置入口必须常驻）");
  assert(errAt > loadingAt && emptyAt > errAt,
    "趋势页的状态分支顺序变了（loading → loadError → empty）");
  // ④ 页面必须有接住这个入口的处理函数（否则点了没反应 = 白给一个入口）。
  const page = openPage("pages/weight/stats.js", [R("a", 67000, todayISO())], {});
  assert.equal(typeof page.onSettings, "function",
    "趋势页没有 onSettings 处理函数（顶栏入口点了没反应）");
});

test("E2E-BUG-weight-001 · **「趋势→设置」来源链路**：去设置中心 → 返回回**原窗口与原滚动**（F-07-AC-14 / AC-17）", () => {
  const recs = [R("a", 67000, backDays(10)), R("b", 68000, backDays(2))];
  // 模拟「用户已经把趋势页滚到 120」（选择器查询回报的视口滚动位置）。
  const page = openPage("pages/weight/stats.js", recs, {}, {}, { scrollTop: 120 });
  // —— 用户先切到 **90 天**窗口（趋势窗口 = 页面实例状态，不随跳转丢）——
  page.onRange({ currentTarget: { dataset: { key: "90" } } });
  assert.equal(page.data.rangeKey, "90", "切到 90 天窗口失败：" + page.data.rangeKey);
  // —— 从**趋势页**进设置中心 ——
  page.onSettings();
  const navs = global.wx.pending.navs;
  assert.equal(navs.length, 1, "趋势页的设置入口没有产生导航");
  assert.equal(navs[0].type, "navigateTo",
    "设置中心应**压在本页之上**（navigateTo → 页面栈保活 → 返回回原来源）：" + navs[0].type);
  assert.equal(navs[0].url, "/pages/settings/index?focus=weight",
    "设置入口没进统一设置中心的「瘦了么」分组（D-210 / IF-project-02）：" + navs[0].url);
  // —— 离页 → **保存**滚动位置（保存链路仍接通）——
  // ⚠️ **先清掉「进设置前」存的那份** → 才能证明**是 `onHide` 自己**在存
  //   （否则 `onSettings` 里那次保存会把这个断言顶过去 = 恒真的假绿）。
  page.savedScrollTop = undefined;
  page.onHide();
  assert.equal(page.savedScrollTop, 120,
    "离页（onHide）没有记下滚动位置（保存链路断了）：" + page.savedScrollTop);
  // —— 回来 → **恢复**滚动位置 + 趋势窗口原样（恢复链路仍接通）——
  global.wx.pending.scrolls.length = 0;
  page.onShow();
  assert.equal(page.data.rangeKey, "90",
    "返回后趋势窗口没保留（回落成默认窗口了）：" + page.data.rangeKey);
  assert.equal(global.wx.pending.scrolls.length, 1,
    "返回后没有把滚动位置放回原处（恢复链路断了）：" + JSON.stringify(global.wx.pending.scrolls));
  assert.equal(global.wx.pending.scrolls[0].scrollTop, 120,
    "恢复的滚动位置不对：" + JSON.stringify(global.wx.pending.scrolls[0]));
});

test("E2E-BUG-weight-001 · 设置入口的**落点分组**正确（`?focus=weight` → 设置中心的「瘦了么」组 · IF-project-02）", () => {
  // —— 落点页把 `?focus=weight` 落到「瘦了么」分组（未知值落默认组、不报错）——
  const st = openPage("pages/settings/index.js", [], {}, { focus: "weight" });
  assert.equal(st.focus, "weight",
    "设置中心没有落到「瘦了么」分组（来源页点「设置」却停在别的组）：" + st.focus);
});



test("设置 · **目标草稿隔离**：改身高 / 切单位**不许冲掉**目标草稿（F-05-AC-15 · D-203）", async () => {
  const page = openPage("pages/weight/settings.js", [], { targetWeightG: 60000, targetDate: "2026-12-01", unit: "kg" });
  assert.equal(page.data.targetText, "60", "已保存的目标没回显：" + page.data.targetText);
  // 用户把目标改成 55（草稿）。
  page.onTargetInput({ detail: { value: "55" } });
  // 顺手改身高 → 触发 render() → **草稿不许被冲掉**。
  page.onHeightInput({ detail: { value: "170" } });
  page.onSaveHeight();
  await tick(3);
  assert.equal(page.data.targetText, "55", "改身高把目标草稿冲掉了（F-05-AC-15）");
});

test("设置 · **取消目标编辑**丢草稿、回已保存值（**绝不提交** · F-05-AC-15）", () => {
  const page = openPage("pages/weight/settings.js", [], { targetWeightG: 60000, targetDate: "2026-12-01", unit: "kg" });
  page.onTargetInput({ detail: { value: "55" } });
  page.onCancelTarget();
  assert.equal(page.data.targetText, "60", "取消后目标没回已保存值：" + page.data.targetText);
  assert.equal(core.getDB().weightSettings.targetWeightG, 60000, "取消把目标改了（F-05-AC-15）");
});

test("设置 · **清除目标**先取消再确认：取消保目标，确认清空（F-05-AC-16）", async () => {
  const page = openPage("pages/weight/settings.js", [], { targetWeightG: 60000, targetDate: "2026-12-01", unit: "kg" });
  await loadStoredDB(global.wx, core.getDB()); // IF05: direct setDB alone is not write eligibility.
  page.onClearTarget();
  const modal = global.wx.pending.modals[0];
  assert(modal, "清除目标没有二次确认（F-05-AC-16）");
  // 取消 → 目标与草稿都不动。
  modal.success({ confirm: false, cancel: true });
  await tick(3);
  assert.equal(core.getDB().weightSettings.targetWeightG, 60000, "取消却把目标清了");
  // 确认 → 清值 / 日期 / 草稿。
  page.onClearTarget();
  global.wx.pending.modals[1].success({ confirm: true, cancel: false });
  await tick(3);
  assert.equal(core.getDB().weightSettings.targetWeightG, null, "确认后目标没清空");
  assert.equal(core.getDB().weightSettings.targetDate, "", "确认后目标日期没清空");
  assert.equal(page.data.targetText, "", "确认后草稿还留着（F-05-AC-16）");
});

test("设置 · **清空输入框再「保存目标」也走二次确认**（不许绕过 F-05-AC-16 静默清目标）", async () => {
  const page = openPage("pages/weight/settings.js", [], { targetWeightG: 60000, targetDate: "2026-12-01", unit: "kg" });
  // 用户把目标体重清空 → 点「保存目标」→ **不能**直接清掉，必须先确认。
  page.onTargetInput({ detail: { value: "" } });
  page.onSaveTarget();
  const modal = global.wx.pending.modals[0];
  assert(modal, "清空目标后保存没有二次确认（F-05-AC-16：清除必须先取消再确认）");
  assert.equal(modal.title, L.settings.targetClearTitle, "二次确认标题不对：" + modal.title);
  // 取消 → 目标还在。
  modal.success({ confirm: false, cancel: true });
  await tick(3);
  assert.equal(core.getDB().weightSettings.targetWeightG, 60000, "取消却把目标清了");
});

/* ================================================================ 详情与列表（F-06 / D-204） */

test("详情 · **每个可改字段都有可见的「修改」入口**（D-204 · 字段核对）", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages/weight/detail.wxml"), "utf8");
  const mods = wxml.match(/data-field="(\w+)"/g) || [];
  assert(mods.length >= 3, "详情页的字段「修改」入口少于 3 个（体重 / 日期 / 备注）：" + JSON.stringify(mods));
  assert(/data-field="weight"/.test(wxml), "体重没有「修改」入口");
  assert(/data-field="date"/.test(wxml), "日期没有「修改」入口");
  assert(/data-field="note"/.test(wxml), "备注没有「修改」入口");
  // ⚠️ **删除在下方独立区域**（D-204「删除位于下方独立区域且二次确认」）。
  assert(/class="danger-zone"/.test(wxml), "删除没有独立区域（与普通动作并排 = 误触）");
  assert(/class="danger-hint"/.test(wxml), "删除区没有「不可恢复」的说明");
});

test("详情 · 「修改」进**同一套表单**并**定位到那一项**（D-204）", () => {
  const rec = R("r1", 67500, todayISO());
  const page = openPage("pages/weight/detail.js", [rec], {}, { id: "r1" });
  page.onModify({ currentTarget: { dataset: { field: "date" } } });
  const navs = global.wx.pending.navs;
  assert(navs.length === 1, "「修改」没有产生导航");
  assert.equal(navs[0].url, "/pages/weight/add?id=r1&focus=date",
    "「修改」没有进同一套表单 / 没有定位字段：" + navs[0].url);
});

test("列表 · **改期后定位并说清去了哪**（F-02-AC-23 / F-06-AC-14）", () => {
  const rec = R("r1", 67500, backDays(3));
  const page = openPage("pages/weight/list.js", [rec], {});
  // 用户在详情页把它改到了别的日期 → 回到列表。
  core.setDB(dbWith([R("r1", 67500, backDays(1))], {}));
  page.onShow();
  const toasts = global.wx.pending.toasts;
  assert(toasts.length > 0 && toasts[toasts.length - 1].indexOf(L.list.movedHint.split("{")[0]) >= 0,
    "改期后没有说清它去了哪：" + JSON.stringify(toasts));
});

test("列表 · 删除后回**相邻行**，不是空白页（F-06-AC-15）", () => {
  const recs = [R("a", 67000, backDays(2)), R("b", 68000, backDays(1))];
  const page = openPage("pages/weight/list.js", recs, {});
  page.onRecordDeleted("a");
  assert.equal(page.pendingLocate, "b", "删除后没有定位到相邻行：" + page.pendingLocate);
});

/* ================================================================ 会话态失效（F-07） */

test("F-07-AC-16/19 · **七个页面都实现 `invalidateSessionState`**（设置中心清空后旧态失效）", () => {
  const PAGES = ["index", "add", "stats", "list", "detail", "settings", "voice"];
  for (const p of PAGES){
    const page = loadPage(path.join("pages/weight", p + ".js"));
    assert.equal(typeof page.invalidateSessionState, "function",
      "pages/weight/" + p + ".js 没有实现 invalidateSessionState" +
      " → 设置中心「清空全部数据」后，本页的旧草稿 / 旧详情 / 旧核对候选不会失效（F-07-AC-16）");
  }
});
