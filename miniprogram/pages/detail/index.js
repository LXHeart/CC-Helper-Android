/**
 * P3 物品详情（PRD §5.3）
 * ============================================================================
 * **环形进度用 `<canvas type="2d">`**（§14.4「内联 <svg> → base64 PNG / iconfont」行：
 *   环形进度**只能用 canvas** 绘制）。
 * ⚠️ 环形语义 = **剩余保质期占一年保质期的比例**：`pct = clamp(remainingDays / 365, 0, 1)`。
 *   - 已过期 = **0% 空环**（靠**环形色（红）+ 中心文案**区分，**不靠弧长**）；
 *   - 剩余 ≥ 365 天 = **一律满环**（1 年与 5 年在环上无法区分 —— v1.0 已知取舍，§16.2 #11）。
 *
 * ⚠️ **删除必须二次确认**；删除成功后 toast「已删除 1 件物品」并回首页。
 *   ⚠️ **写盘失败不跳页、不谎报「已删除」**（DoD 60）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");

/**
 * **回保质期首页**（AS-1 方案 A · D-213 / T-project-003）。
 * ⚠️ **不再用「切 tab」的那个 API**：全仓已无 tab 页 → 它**必失败**（微信限制）。
 * ⚠️ **栈内有首页 → `navigateBack` 回到它**（`delta` = 当前页到首页的距离）
 *   → 首页 `onShow` 重算列表 → 刚删掉的那件**从列表里消失**；
 * ⚠️ **栈内没有首页** → `reLaunch` 直达首页 → 首页成为栈底 → 原生导航栏显示「返回首页」→ 回今日总览。
 * ⚠️ **不新建 utils 文件**（任务书约束）→ 本文件内联一份；添加页另有一份（同一套口径）。
 */
function backToExpiryHome(){
  const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
  let idx = -1;
  for (let i = 0; i < pages.length; i++){
    if (pages[i] && pages[i].route === "pages/home/index"){ idx = i; break; }
  }
  if (idx >= 0){
    const delta = pages.length - 1 - idx;
    if (delta > 0){ wx.navigateBack({ delta: delta }); return; }
  }
  wx.reLaunch({ url: "/pages/home/index" });
}

/**
 * **进入来源**（F-03-AC-03 / AC-05 · 需求 §4.2 `P3 -->|...| P1` / `P3 -->|...| P6`）。
 * ============================================================================
 * ⚠️ **判据 = 页面栈里本页的上一页**，不是「栈里有没有首页」——
 *   栈里可能**同时**有首页和提醒中心（首页 → 铃铛 → 提醒中心 → 详情）→
 *   按「有没有首页」判，用户从提醒中心进来却会被永远送回首页（回错来源）。
 * ⚠️ 判不出来（单页直达 / 测试桩无页面栈）→ 空串 → 由 `backToSource()` 兜底回首页。
 * @returns {string} "pages/home/index" / "pages/alert/index" / ""
 */
function detectSourceRoute(){
  const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
  const prev = pages[pages.length - 2];
  if (!prev || !prev.route) return "";
  if (prev.route === "pages/alert/index") return "pages/alert/index";
  if (prev.route === "pages/home/index") return "pages/home/index";
  return "";
}

Page({
  data: {
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   读盘失败**必须**显示独立错误态，**不许**落进任何空态分支
     *   （对用户说「还没有」= 谎报 = 用户以为是自己没记过）。
     */
    loadError: false,
    L: {},
    /** 详情条目（装饰后）。 */
    item: null,
    /** 环形进度：0–1。 */
    pct: 0,
    /** 环形色（随状态）。 */
    ringColor: "#4d3045",
    /** 剩余天数（拆成 数字 + 单位）。 */
    num: "",
    unit: "",
    /** 剩余天数的**副标题**（PRD DoD 25②：过期 →「已过期 N 天」）。 */
    sub: "",
    /** 状态胶囊文案。 */
    statusLabel: "",
    /** 到期日全称。 */
    expiryText: "",
    /** 信息行（标签 + 值）。 */
    rows: [],
    /** 开封组胜出提示 / 直填胜出提示。 */
    openWins: false,
    directWins: false,
    /** 找不到物品。 */
    notFound: false,
    /** 日期无效（无有效到期日）→ 顶部给告警行 + 修正入口（F-03-AC-06）。 */
    invalidDate: false
  },

  onLoad(query){
    this.setData({ L: i18n.ns("detail") });
    this.itemId = (query && query.id) || "";
    /**
     * ⚠️ **进入来源**（F-03-AC-05）：记住「我是从首页列表还是从提醒中心进来的」→
     *   删除成功后回**那个来源**（此前一律回首页 → 从提醒中心进来时用户被扔回首页）。
     */
    this.sourceRoute = detectSourceRoute();
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onShow(){
    fmt.setNavTitle("detail.title");
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213）：全仓已无 tab 页 → 框架不再挂载 TabBar
    //   → 原来的「隐藏底栏」是**空操作** → 直接删（详情页本就无底栏）。
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    const db = core.getDB();
    const raw = db.items.filter(function(x){ return x.id === this.itemId; }, this)[0];
    if (!raw){
      this.setData({ loading: false, notFound: true });
      return;
    }
    const it = core.decorate(raw);
    const L = i18n.ns("detail");
    const U = i18n.ns("unit");
    const dp = fmt.remainParts(it.days, U);

    const rows = [];
    rows.push({ k: L.catLabel, v: fmt.catName({ id: it.cat, name: it.catName }) });
    if (it.prod) rows.push({ k: L.prodLabel, v: it.prod });
    if (core.groupComplete(it.prod, it.shelfVal)) rows.push({ k: L.shelfLabel, v: fmt.shelfText(it.shelfVal, it.shelfUnit, U) });
    if (it.expiryISO) rows.push({ k: L.expiryLabel, v: it.expiryISO });
    if (it.openDate) rows.push({ k: L.openDateLabel, v: it.openDate });
    if (core.groupComplete(it.openDate, it.openVal)) rows.push({ k: L.openShelfLabel, v: fmt.shelfText(it.openVal, it.openUnit, U) });
    if (it.directExpiry) rows.push({ k: L.directLabel, v: it.directExpiry });
    rows.push({ k: L.createdLabel, v: core.relDays(it.createdAt) });

    // 环形：pct = clamp(days / 365, 0, 1)
    const days = (it.days === null || it.days === undefined) ? 0 : it.days;
    const pct = Math.max(0, Math.min(1, days / 365));
    let color = "#436d54";
    if (it.status === "expired") color = "#a5463d";
    else if (it.status === "expiring") color = "#7e5e34";
    else if (it.status === "invalid") color = "#6a635a";

    this.setData({
      loading: false,
      notFound: false,
      /**
       * ⚠️ **日期无效**（F-03-AC-06）：不显示虚构倒计时（数字位是「—」），
       *   且**给得出修正入口**（页面顶部的「编辑修正」）。
       *   ⚠️ **不得新增「恢复提醒」**（D-173 归 v1.1）→ 这里只给编辑修正。
       */
      invalidDate: it.status === "invalid",
      item: { id: it.id, name: it.name, demo: it.demo === true, handled: !!it.handledAt, muted: !!it.ackAt },
      pct: pct,
      ringColor: color,
      num: dp.num,
      unit: dp.unit,
      // ⚠️ **副标题**（PRD DoD 25② / §5.3）：过期 → 「已过期 N 天」；今天到期 → 「今天到期」；
      //   日期无效 → 「日期无效」。原型用 L1 的 `fmtRemain` 出这句，小程序端走 i18n 重建（口径逐条一致）。
      sub: fmt.remainSub(it.days, U),
      statusLabel: i18n.ns("home")[fmt.statusKey(it.status)],
      expiryText: it.expiryISO || "",
      rows: rows,
      // ⚠️ **仅在胜出时标注**（§5.3：开封组更早 / 直填更早才显示；其余不显示）
      openWins: !!it.openBased,
      directWins: !!it.directBased
    });
    this.drawRing(pct, color);
    // ⚠️ **字段无值时不上报该字段**（§12 总则：禁上报 null）——
    //   「日期无效」没有剩余天数 → **不上报 `remaining_days`**（上报 0 会被读成「剩余 0 天」）。
    //   原型侧一直是这么做的（r29 对齐两端）。
    //   ⚠️ 变量名**不能叫 `dp`** —— 本函数上方已有 `const dp = fmt.remainParts(...)`
    //     → 同作用域重复声明 = SyntaxError → **整个详情页打不开**（r29 实测）。
    const dpayload = { item_id: it.id, status: it.status };
    if (it.days !== null && it.days !== undefined) dpayload.remaining_days = it.days;
    track.track("detail_view", dpayload);
  },

  /** 画环形进度（`<canvas type="2d">`，§14.4）。 */
  drawRing(pct, color){
    const self = this;
    wx.createSelectorQuery().in(this).select("#ring").fields({ node: true, size: true }).exec(function(res){
      const box = res && res[0];
      if (!box || !box.node) return;
      const canvas = box.node;
      const ctx = canvas.getContext("2d");
      const dpr = wx.getWindowInfo ? wx.getWindowInfo().pixelRatio : 2;
      canvas.width = box.width * dpr;
      canvas.height = box.height * dpr;
      ctx.scale(dpr, dpr);
      const cx = box.width / 2, cy = box.height / 2, r = Math.min(cx, cy) - 8;
      // 轨道
      ctx.beginPath();
      ctx.lineWidth = 12;
      ctx.strokeStyle = "#ded5c8";
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.stroke();
      // 弧
      ctx.beginPath();
      ctx.lineWidth = 12;
      ctx.lineCap = "round";
      ctx.strokeStyle = color;
      ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct);
      ctx.stroke();
      self.setData({ ringReady: true });
    });
  },

  /** 编辑 → 复用添加页（编辑态）。 */
  onEdit(){
    wx.navigateTo({ url: "/pages/add/index?id=" + this.itemId + "&from=edit" });
  },

  /**
   * **回进入来源**（F-03-AC-05）：删除成功后回来源列表并**重算**筛选与提醒角标。
   * ⚠️ 栈内有来源页 → `navigateBack` 回它（页面实例保活 → 来源页 `onShow` 重算列表与角标）；
   *   栈内没有（单页直达）→ 兜底回首页（首页是模块内栈底 → 原生返回键回今日总览）。
   */
  backToSource(){
    const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
    if (this.sourceRoute){
      for (let i = pages.length - 1; i >= 0; i--){
        const p = pages[i];
        if (p && p.route === this.sourceRoute){
          const delta = pages.length - 1 - i;
          if (delta > 0){ wx.navigateBack({ delta: delta }); return; }
        }
      }
    }
    backToExpiryHome();
  },

  /** 删除（**二次确认** → 落盘 → 成功才提示并回来源）。 */
  onDelete(){
    const self = this;
    const L = i18n.ns("detail");
    wx.showModal({
      title: i18n.ns("common").confirmDeleteTitle,
      content: i18n.ns("common").confirmDeleteBody,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;
        const db = core.getDB();
        const raw = db.items.filter(function(x){ return x.id === self.itemId; }, this)[0];
        const dec = raw ? core.decorate(raw) : null;
        storage.commit(function(){
          const d = core.getDB();
          d.items = d.items.filter(function(x){ return x.id !== self.itemId; });
          return storage.save(d);
        }, function(){ return i18n.fmt(i18n.t("toast.deleted"), { n: 1 }); })
          .then(function(ok){
            if (!ok) return;      // ⚠️ 失败：不跳页、不谎报「已删除」
            track.track("item_delete", {
              item_id: self.itemId,
              status: dec ? dec.status : "normal",
              age_days: raw ? Math.max(0, Math.floor((Date.now() - (raw.createdAt || Date.now())) / 86400000)) : 0
            });
            // ⚠️ **AS-1 方案 A · 回来源**（F-03-AC-05）：
            //   回**进入来源**（首页列表 / 提醒中心）→ 由来源页 `onShow` 重算筛选与提醒角标。
            //   此前一律回首页 → 从提醒中心进来时用户被扔回首页（回错来源）。
            self.backToSource();
          });
      }.bind(this)
    });
  },

  onBack(){
    wx.navigateBack({ delta: 1 });
  }
});
