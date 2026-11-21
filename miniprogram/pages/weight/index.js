/**
 * P18 瘦了么 · 首页（体重记录 · F-01）
 * ============================================================================
 * **这一页只回答两个问题**：「今天（或上次）多少」+「怎么记一笔」。
 *
 * ⚠️ **口径全部走 L1**（`utils/weight.js`）：判定 / 换算 / 统计**一律不自己算**
 *   —— 页面层自己算一遍 = 两套真相，改一边另一边就漂。
 *
 * ⚠️ **「最近一条 ≠ 今天」**（F-01-AC-04）：
 *   今天没记但有历史 → 卡片标题必须是「**上次记录**」+ 那天的日期，
 *   **不许把上一次的数字冒充成「今日体重」**（界面说谎 = 最贵的 bug）。
 *
 * ⚠️ **变化量只写「数值 + 方向」**（F01-B3 / F-01-AC-11）：
 *   不出现「涨了 / 反弹 / 超标」这类评价词；**没有上一条就整行不显示**（不显示「—」）。
 *
 * ⚠️ **加载态 ≠ 空态**（§14.5 DoD 47）：
 *   读盘未就绪 → 只显示加载态；**读盘失败 → 错误态 + 重试**，**不许显示空态**
 *   （空态与失败态混同 = 用户以为「我没记过」，其实只是读不出来）。
 *
 * ⚠️ **首启引导只出现一次**：看完（或跳过）把 `settings.onboarded` 落盘
 *   —— 标记写在**设置**里（不是单独的键），跟工具设置同一个存储位。
 *
 * ⚠️ **语音入口按密钥解灰**（阶段三 · §9.2.1 / F03-B1）：
 *   **已配置识别密钥** → 入口可点 → 进语音示例页；
 *   **未配置** → 入口**置灰**，点击**不跳转、不申请麦克风、不发请求**，只给一句实话。
 *   ⚠️ **解灰 ≠ 自动开始录音**：进后仍必须先过**示例前置**（F03-B2）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");
const ai = require("../../utils/ai.js");

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天（本地时区；**不用 locale 格式化接口** —— 小程序端禁 H5 写法）。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 日期 → 「{m} 月 {d} 日」/ 跨年时「{y} 年 {m} 月 {d} 日」（F06-B2）。 */
function dateText(iso, L){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return "";
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (y !== new Date().getFullYear()) return i18n.fmt(L.date.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.date.monthDay, { m: m, d: d });
}

/** 整数克 → 「67.5 公斤」（**单位名走 i18n**）。 */
function unitText(grams, unit, L){
  return String(weight.fromGrams(grams, unit)) + " " + L.unit[unit];
}

/** 变化量 → 「+0.4」/「-0.4」/「0」（**只写数值与方向**）。 */
function signedValue(grams, unit){
  const v = weight.fromGrams(Math.abs(grams), unit);
  if (grams > 0) return "+" + String(v);
  if (grams < 0) return "-" + String(v);
  return String(v);
}

/** 日期 → 天序号（**只用于把点摆到横轴上**，不参与任何业务口径）。 */
function dayIndex(iso){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return 0;
  return Math.floor(Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2])) / 86400000);
}

/**
 * 相邻两点的**日差**（F-04-AC-18 · **缺测断线**）。
 * ⚠️ **日差 > 1 → 断开**（不补点、不插值）：中间没有记录的那几天**没有数据**，
 *   连成一条线 = 谎报「这几天是连着的」。
 * ⚠️ 同一天多条记录日差 = 0 → **照常连**（那不是缺测，是同一天两次称重）。
 */
function dayGap(a, b){
  return Math.abs(dayIndex(b.date) - dayIndex(a.date));
}

/**
 * 点的横坐标（同一天多条记录**各画一个点** · F-04-AC-10）：
 * 同日的点按当天次序**横向错开**，否则两条会叠成一个点 = 「合并了」。
 */
function layoutX(points){
  const perDay = {};
  points.forEach(function(p){
    const d = dayIndex(p.date);
    perDay[d] = (perDay[d] || 0) + 1;
  });
  const seen = {};
  return points.map(function(p){
    const d = dayIndex(p.date);
    seen[d] = (seen[d] || 0) + 1;
    const n = perDay[d];
    return d + (n > 1 ? (seen[d] - 1) / n : 0);
  });
}

/** 画布像素比。 */
function pixelRatio(){
  try{
    const info = wx.getWindowInfo ? wx.getWindowInfo() : wx.getSystemInfoSync();
    return (info && info.pixelRatio) || 1;
  }catch(e){ return 1; }
}

Page({
  data: {
    /** ⚠️ **加载态 ≠ 空态**：读盘未就绪时只显示加载态。 */
    loading: true,
    /** 读取失败（**错误态**，与空态严格区分）。 */
    loadError: false,
    /** 0 条记录 → 空态（**不展示任何示例数据**）。 */
    empty: false,
    /** 首启引导是否显示。 */
    onboard: false,
    /** i18n 文案。 */
    L: {},
    /** 今日 / 上次 卡片。 */
    card: null,
    /** 较上次变化量（**没有上一条时为空字符串 → 整行不显示**）。 */
    deltaText: "",
    /** 趋势缩略是否有曲线（< 2 条 → 空态，不画折线与坐标轴）。 */
    trendHas: false,
    /** 趋势缩略的点（画布用）。 */
    trendPts: [],
    /**
     * ⚠️ **语音入口是否置灰**（**由布尔字段驱动** · 阶段三 · §9.2.1）：
     *   `true` = 没配识别密钥 → 置灰 + 点不动；
     *   `false` = 配了 → 可点 → 进语音示例页。
     */
    voiceOff: true,
    /** 目标进度（**未设目标 → null → 整块不显示**）。 */
    goal: null,
    /**
     * ⚠️ **有目标但一条记录都没有**（F-01-AC-16 · D-203）：
     *   目标**已经存着**，只是还没有首条记录 → 空态要说清楚，
     *   **但绝不显示假进度 / 0%**（那是不存在的进度）。
     */
    goalSaved: false,
    /** 最近 3 条。 */
    recent: []
  },

  onLoad(){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.title");
    this.refreshVoiceEntry();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  onShow(){
    fmt.setNavTitle("weight.title");
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshVoiceEntry();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){
      self.render();
      // ⚠️ **埋点只报笔数**（§6.7）：体重数值是敏感个人信息，**一个字都不许进上报字段**。
      track.track("weight_home_view", { entry_count: countRecords() });
    }).catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  /* ---------------- 渲染 ---------------- */

  /**
   * 语音入口的置灰状态（**唯一判据 = 有没有识别密钥** · §9.2.1）。
   * ⚠️ **瘦了么不新增密钥设置项** —— 与保质期管家**共用同一份**（`ai.hasKey()`）。
   */
  refreshVoiceEntry(){
    this.setData({ voiceOff: !ai.hasKey() });
  },

  render(){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    // ⚠️ **读盘失败 → 错误态**，不许落到空态（F-01-AC-14）。
    if (!db || storage.getReadState().moduleErrors.weights || (db.weights !== undefined && !Array.isArray(db.weights))){
      this.setData({ loading: false, loadError: true, empty: false, card: null, goal: null, recent: [], trendHas: false });
      return;
    }
    const records = db.weights || [];
    if (!weight.isReadableRecords(records)){
      this.setData({ loading: false, loadError: true, empty: false, card: null, goal: null, recent: [], groups: [], points: [], hasChart: false, trendHas: false });
      return;
    }
    let settings = null;
    try{ settings = weight.normSettings(db.weightSettings); }catch(e){ settings = null; }
    if (!settings){
      this.setData({ loading: false, loadError: true });
      return;
    }

    const today = todayISO();
    const unit = settings.unit;

    // —— 今日 / 上次 卡片（F01-B1 / F-01-AC-04）——
    const tc = weight.todayCard(records, today);
    const ordered = weight.listOrder(records);
    let card = null;
    let deltaText = "";
    if (records.length){
      const main = tc.latest || ordered[0];
      card = {
        title: main.date === today ? L.home.todayTitle : L.home.lastTitle,
        value: String(weight.fromGrams(main.weightG, unit)),
        unit: L.unit[unit],
        dateText: dateText(main.date, L),
        // ⚠️ **只有当天多条时才提示次数**（F-01-AC-03）。
        countText: tc.countToday > 1 ? i18n.fmt(L.home.todayCount, { n: tc.countToday }) : "",
        notToday: tc.latest ? "" : L.home.notRecordedToday
      };
      // ⚠️ **只有 1 条记录 → 整行不显示**（F01-B2：不显示「—」以外的任何替代值）。
      const d = weight.delta(records);
      if (d) deltaText = i18n.fmt(L.home.deltaText, { v: signedValue(d.grams, unit), u: L.unit[unit] });
    }

    // —— 趋势缩略（**固定最近 30 天** · F01-B4；< 2 个点 → 空态）——
    const pts = weight.trendPoints(records, 30, today);
    const trendPts = pts.map(function(p){
      return { id: p.id, date: p.date, grams: p.grams, v: weight.fromGrams(p.grams, unit) };
    });

    // —— 目标进度（**未设目标整块不显示** · F01-B6）——
    let goal = null;
    const gp = weight.goalProgress(records, settings.targetWeightG);
    if (gp){
      const days = weight.daysToTarget(settings.targetDate, today);
      goal = {
        currentText: i18n.fmt(L.home.goalCurrent, { v: String(weight.fromGrams(gp.currentG, unit)), u: L.unit[unit] }),
        targetText: i18n.fmt(L.home.goalTarget, { v: String(weight.fromGrams(settings.targetWeightG, unit)), u: L.unit[unit] }),
        // ⚠️ 达成 → 只说达成，**不显示超出量**（F05-B7）。
        remainText: gp.reached
          ? L.home.goalReached
          : i18n.fmt(L.home.goalRemain, { v: String(weight.fromGrams(gp.remainingG, unit)), u: L.unit[unit] }),
        percent: gp.percent,
        daysText: (days === null || days === undefined) ? "" : i18n.fmt(L.home.goalDays, { n: days })
      };
    }

    // —— 最近 3 条（次级）——
    const recent = ordered.slice(0, 3).map(function(r){
      return { id: r.id, valueText: unitText(r.weightG, unit, L), dateText: dateText(r.date, L) };
    });

    this.setData({
      loading: false,
      loadError: false,
      empty: records.length === 0,
      onboard: !settings.onboarded,
      card: card,
      deltaText: deltaText,
      trendHas: trendPts.length >= 2,
      trendPts: trendPts,
      goal: goal,
      // ⚠️ **目标已存但 0 条记录** → 空态给一句实话（**不显示假进度** · F-01-AC-16）。
      goalSaved: settings.targetWeightG != null,
      recent: recent
    });
    // ⚠️ **画布要等视图层更新完再取节点**（`wx:if` 刚翻成真时节点还没建好）→ nextTick。
    if (trendPts.length >= 2){
      const self = this;
      if (typeof wx.nextTick === "function") wx.nextTick(function(){ self.drawTrend(); });
      else this.drawTrend();
    }
  },

  /** 迷你趋势曲线（**只画线与点**；坐标轴是趋势页的事）。 */
  drawTrend(){
    const pts = this.data.trendPts;
    if (!pts || pts.length < 2) return;
    const xs = layoutX(pts);
    const self = this;
    wx.createSelectorQuery().in(this).select("#trendCv").fields({ node: true, size: true }).exec(function(res){
      const item = res && res[0];
      if (!item || !item.node) return;
      const w = item.width || 300, h = item.height || 120;
      const dpr = pixelRatio();
      const cv = item.node;
      cv.width = Math.round(w * dpr);
      cv.height = Math.round(h * dpr);
      const ctx = cv.getContext("2d");
      ctx.scale(dpr, dpr);
      ctx.clearRect(0, 0, w, h);
      let min = Infinity, max = -Infinity;
      pts.forEach(function(p){ if (p.v < min) min = p.v; if (p.v > max) max = p.v; });
      if (max - min < 0.001){ min = min - 1; max = max + 1; }
      let x0 = xs[0], x1 = xs[xs.length - 1];
      if (x1 - x0 < 0.001) x1 = x0 + 1;
      const pad = 10;
      const px = function(i){ return pad + (w - pad * 2) * (xs[i] - x0) / (x1 - x0); };
      const py = function(v){ return h - pad - (h - pad * 2) * (v - min) / (max - min); };
      ctx.strokeStyle = "#4d3045";
      ctx.lineWidth = 2;
      ctx.beginPath();
      // ⚠️ **缺测断线**（F-04-AC-18）：相邻两点日差 > 1 → **断开**（不补点、不插值）。
      pts.forEach(function(p, i){
        const x = px(i), y = py(p.v);
        if (i === 0){ ctx.moveTo(x, y); return; }
        if (dayGap(pts[i - 1], p) > 1){
          ctx.stroke();                 // 收掉上一段
          ctx.beginPath();              // 另起一段（**中间不补点**）
          ctx.moveTo(x, y);
          return;
        }
        ctx.lineTo(x, y);
      });
      ctx.stroke();
      ctx.fillStyle = "#4d3045";
      pts.forEach(function(p, i){
        ctx.beginPath();
        ctx.arc(px(i), py(p.v), 3, 0, Math.PI * 2);
        ctx.fill();
      });
    });
  },

  /* ---------------- 交互 ---------------- */

  /**
   * 记一笔（**全页唯一的强主行动**）。
   * ⚠️ **带来源标记 `?from=home`**（F-02-AC-22 · D-203）：
   *   录入页据此**按来源返回**（保存 / 取消都回本页），
   *   缺省来源（总览快捷入口）才是「保存后回瘦了么首页」那条路。
   */
  onAdd(){ wx.navigateTo({ url: "/pages/weight/add?from=home" }); },

  /** 设置（**T-project-004 · D-210**：进**统一应用设置中心**的「瘦了么」分组，
   *  再由中心进入瘦了么业务子页 —— 共用项只维护一份）。 */
  onSettings(){ wx.navigateTo({ url: "/pages/settings/index?focus=weight" }); },

  /** 趋势页。 */
  onStats(){ wx.navigateTo({ url: "/pages/weight/stats" }); },

  /** 记录列表。 */
  onList(){ wx.navigateTo({ url: "/pages/weight/list" }); },

  /** 记录详情。 */
  onDetail(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/weight/detail?id=" + id });
  },

  /**
   * 语音入口（阶段三 · §9.2.1）：
   *   **已配密钥** → 进语音示例页（**示例前置是硬前置** → 进页面先看示例，不直接开录）；
   *   **未配密钥** → **不跳转、不申请麦克风、不发请求**，只给一句实话（F03-B1）。
   */
  onVoice(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true });
      wx.showToast({ title: i18n.ns("weight").home.voiceUnavailable, icon: "none", duration: 2000 });
      return;
    }
    wx.navigateTo({ url: "/pages/weight/voice?from=home" });
  },

  /** 重试（读盘失败 → 重新读一遍，**不许显示空态**）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  /** 跳过首启引导（**落盘标记**，否则下次进来又弹一遍）。 */
  onSkipOnboard(){
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      const s = Object.assign({}, db.weightSettings);
      s.onboarded = true;
      db.weightSettings = s;
      return storage.save(db);
    }, "")
      .then(function(ok){ if (ok) self.setData({ onboard: false }); });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：设置中心清空成功后遍历页面栈调用本方法
   *   → **旧数据不得继续显示**（F-07-AC-16 / AC-19：
   *   记录 / 目标**真实为空**，首页不再显示清空前的那几个数字）。
   * ⚠️ 本页的会话临时态 = **已渲染出来的旧数据**（卡片 / 趋势 / 目标 / 最近记录）。
   */
  invalidateSessionState(){
    this.setData({
      loading: true, loadError: false, empty: false, card: null, goal: null,
      goalSaved: false, recent: [], trendHas: false, trendPts: [], deltaText: ""
    });
    // ⚠️ **重新读库现算**（不缓存）→ 清空后的库是空的 → 首页就是真空态。
    this.render();
  }
});

/** 记录条数（埋点用；**只报数字**）。 */
function countRecords(){
  try{
    const db = core.getDB();
    return (db.weights || []).length;
  }catch(e){ return 0; }
}
