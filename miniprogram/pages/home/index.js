/**
 * P1 首页（PRD §5.1）
 * ============================================================================
 * **三态统计卡**（§5.1 F1.2）—— 卡片是**当前筛选下**的概览：
 *   「日期无效」与「已处理」的物品**不计入任何一张卡**。
 *
 * **角标与提醒中心是全局口径**，**不跟随分类筛选**（§5.6）：
 *   角标是提醒中心的入口，语义是「不管你看哪个分类，还有 N 件要处理」；
 *   统计卡才是当前视图的状态概览。**刻意与统计卡解耦**。
 *
 * ⚠️ **列表分片**（§14.4「innerHTML 整页渲染 → WXML + setData」）：
 *   `setData` 单次数据不能超过 **1024kB**；一次性塞 1000 条会**直接超限失败**。
 *   → 首屏 **20 条**，每次 `onReachBottom` 再追加 **20 条**。
 *   → 全部渲染逻辑在 L1/页面层算好，**页面只做增量 setData**。
 *
 * ⚠️ **加载态 ≠ 空态**（§14.5 / DoD 47）：
 *   读盘是异步的 → 首帧只显示**加载态**；`home_view` **不得**在加载态上报。
 *
 * ⚠️ **筛选后为空 ≠ 没有物品**：两套文案，不可混用（§5.1 F1.6）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const alerts = require("../../utils/alerts.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");

/** 列表分片大小（§14.4）。 */
const CHUNK = 20;

Page({
  data: {
    loading: true,
    L: {},
    /** 三张统计卡。 */
    stats: [],
    /** 分类 chip。 */
    chips: [],
    /** 当前筛选说明。 */
    filterText: "",
    /** 已渲染的列表（分片）。 */
    list: [],
    /** 总条数 / 是否还有更多。 */
    total: 0,
    hasMore: false,
    /** 空态类型：""（有数据）/ none / deleted / handled / filtered。 */
    emptyKind: "",
    emptyTitle: "",
    emptyDesc: "",
    emptyHint: "",
    /** 铃铛角标（全局口径）。 */
    badge: 0,
    /** 「添加到我的小程序」引导条。 */
    showFav: false,
    /** 已归档（已处理）件数 + 展开开关。 */
    handledCount: 0,
    showHandled: false,
    /** 「显示已处理（N）」开关的文案。 */
    handledToggleText: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("home") });
    // ⚠️ 页面级状态放 this（不是 data）—— 放 data 会跟着每次 setData 一起序列化，浪费带宽。
    this.catFilter = "all";
    this.statusFilter = "all";
    this.allItems = [];
    // ⚠️ **「已处理」展开位必须在这里初始化** —— 不初始化就是 `undefined`，
    //   `render()` 里的 `setData({ showHandled: this.showHandled })` 就会把 **undefined** 传给框架 →
    //   框架报「Setting data field "showHandled" to undefined is invalid」并**抛 MiniProgramError** →
    //   **整条 Promise 链断掉**（实测：保存物品后首页渲染报错 → toast 不弹 → 用户以为没保存成功）。
    this.showHandled = false;
  },

  onShow(){
    fmt.setNavTitle("home.title");
    const app = getApp();
    const tb = this.getTabBar && this.getTabBar();
    if (tb && tb.setSelected) tb.setSelected("home");
    if (!app.globalData.ready) return;
    app.globalData.ready.then(() => {
      // ⚠️ **打开时全量扫描**（§5.6）：置位提醒去重位 + 终局提示。
      //   扫描要写盘 → 属存储层（`utils/alerts.js`），这里只负责**展示**提示。
      const scan = alerts.scanAll();
      this.render();
      // ⚠️ **home_view 只在数据就绪后上报**（DoD 47：加载态不得上报）
      track.track("home_view", {
        filter: this.catFilter,
        expired: core.statCount(this.catFilter, "expired", true),
        expiring: core.statCount(this.catFilter, "expiring", true),
        normal: core.statCount(this.catFilter, "normal", true),
        // ⚠️ **未读提醒数**（§1.5「提醒中心点击率」的分母 = 「存在未读提醒的会话数」）——
        //   此前 `home_view` 不带这个字段 → **该分母算不出来**（r29 补上）。口径 = 全局（与铃铛角标同源）。
        unread_count: core.unreadAlerts().length
      });
      this.showScanTips(scan);
    });
  },

  /**
   * 扫描后的提示（§5.6）：
   * - **终局提示优先**（用户曾「先别提醒」的物品真的过期了 —— 这是产品存在的理由）；
   * - 其次是新提醒提示（**免打扰时段内不弹**，只静默计入角标）。
   */
  showScanTips(scan){
    const L = i18n.ns("home");
    if (scan.finals.length){
      const f0 = scan.finals[0];
      const msg = scan.finals.length > 1
        ? i18n.fmt(i18n.t("toast.finalExpiredMore"), { name: f0.name, n: scan.finals.length - 1 })
        : i18n.fmt(i18n.t("toast.finalExpired"), { name: f0.name });
      wx.showToast({ title: msg, icon: "none", duration: 2500 });
      return;
    }
    if (scan.alerts.length && core.getDB().notify && !core.inDND()){
      const hasExpired = scan.alerts.some(function(f){ return f.status === "expired"; });
      // ⚠️ **一次最多聚合 5 条**（§10.2，与原型 `enterExpiryTool()` 同一口径）——
      //   载入 45 件示例数据后会一次弹「22 件物品…」→ 只看到一个吓人的大数字；超出的部分进提醒中心。
      const shown = Math.min(scan.alerts.length, 5);
      const more = scan.alerts.length - shown;
      const msg = more > 0
        ? (hasExpired ? i18n.t("toast.alertsExpiredNMore") : i18n.t("toast.alertsNMore"))
        : (hasExpired ? i18n.t("toast.alertsExpiredN") : i18n.t("toast.alertsN"));
      wx.showToast({ title: i18n.fmt(msg, { n: shown, m: more }), icon: "none", duration: 2500 });
    }
  },

  onPullDownRefresh(){
    this.render();
    wx.stopPullDownRefresh();
  },

  /** 重算 + 重渲染（§5.1 F1.7：onShow 时重算剩余天数，跨天场景）。 */
  render(){
    const db = core.getDB();
    const L = i18n.ns("home");
    const U = i18n.ns("unit");

    // —— 统计卡（跟随分类筛选）——
    const mkStat = function(key, label, n){
      return { key: key, label: label, n: n, zero: n === 0 };
    };
    const stats = [
      mkStat("expired", L.statExpired, core.statCount(this.catFilter, "expired")),
      mkStat("expiring", L.statExpiring, core.statCount(this.catFilter, "expiring")),
      mkStat("normal", L.statNormal, core.statCount(this.catFilter, "normal"))
    ];

    // —— 「其中 N 件按开封后期限计算」（PRD DoD 85 / §16.2 #18 / §8.3）——
    // ⚠️ **N 的口径必须与三张统计卡一致**（当前分类筛选 + 剔除已处理），
    //    且**必须等于列表里显示「开封后倒计时」的卡片数**（DoD 85②）→ N=0 时**不得**出现这行。
    //    `openBased` 来自 `decorate()`（与卡片上那行「开封后倒计时」**同源**）→ N 天然等于卡片数。
    const openBasedCount = db.items.map(core.decorate).filter(function(it){
      return !it.handledAt && (this.catFilter === "all" || it.cat === this.catFilter) && it.openBased;
    }, this).length;

    // —— 分类 chip ——
    const cats = db.categories.slice().sort(function(a, b){ return (a.order || 0) - (b.order || 0); });
    const chips = [{ id: "all", name: L.all, on: this.catFilter === "all" }]
      .concat(cats.map(function(c){
        return { id: c.id, name: fmt.catName(c), on: c.id === this.catFilter };
      }, this));

    // —— 列表（装饰 + 筛选 + 排序）——
    const decorated = db.items.map(core.decorate);
    const shown = fmt.visibleItems(decorated, this.catFilter, this.statusFilter);
    const handledCount = decorated.filter(function(it){ return !!it.handledAt; }).length;
    // ⚠️ **「已处理」（终局归档）默认不显示**（§5.6）—— 列表底部有「显示已处理（N）」开关
    const visible = this.showHandled ? shown : shown.filter(function(it){ return !it.handledAt; });
    this.allItems = visible;

    // —— 空态分叉（§5.1 F1.6，三种）——
    const filtered = !(this.catFilter === "all" && this.statusFilter === "all");
    let emptyKind = "", emptyTitle = "", emptyDesc = "", emptyHint = "";
    if (!visible.length){
      if (filtered){
        emptyKind = "filtered";
        emptyTitle = L.emptyFilteredTitle;
        emptyDesc = i18n.fmt(L.emptyFilteredDesc, { x: this.filterTextValue(L) });
      } else if (handledCount > 0){
        emptyKind = "handled";
        emptyTitle = i18n.fmt(L.emptyHandledTitle, { n: handledCount });
        emptyDesc = L.emptyHandledDesc + "\n" + L.emptyDesc;
      } else if (storage.getEverAdded() > 0){
        emptyKind = "deleted";
        emptyTitle = L.emptyDeletedTitle;
        emptyDesc = L.emptyDeletedDesc + "\n" + L.emptyDeletedHint + "\n" + L.emptyDesc;
      } else {
        emptyKind = "none";
        emptyTitle = L.emptyTitle;
        emptyDesc = L.emptyHint + "\n" + L.emptyDesc;
      }
    }

    // —— 铃铛角标（**全局口径**，与提醒中心恒等）——
    const badge = core.unreadAlerts().length;

    this.setData({
      loading: false,
      stats: stats,
      chips: chips,
      filterText: this.filterTextValue(L),
      emptyKind: emptyKind,
      emptyTitle: emptyTitle,
      emptyDesc: emptyDesc,
      emptyHint: emptyHint,
      badge: badge > 99 ? "99+" : badge,
      showFav: storage.getEverAdded() >= 1 && !storage.getFavHintOff(),
      handledCount: handledCount,
      showHandled: this.showHandled,
      handledToggleText: this.showHandled
        ? L.hideHandled
        : i18n.fmt(L.showHandled, { n: handledCount }),
      // ⚠️ **DoD 85③：N=0 时不得出现这行** → 空串（不是 "0 件…"）
      openNote: openBasedCount ? i18n.fmt(L.statNoteOpen, { n: openBasedCount }) : "",
      total: visible.length,
      hasMore: visible.length > CHUNK
    });

    this.appendChunk(true);
  },

  /** 筛选说明文案。 */
  filterTextValue(L){
    if (this.statusFilter !== "all"){
      const key = fmt.statusKey(this.statusFilter);
      return L[key] || this.statusFilter;
    }
    if (this.catFilter !== "all"){
      const db = core.getDB();
      const c = db.categories.filter(function(x){ return x.id === this.catFilter; }, this)[0];
      return c ? fmt.catName(c) : L.all;
    }
    return L.all;
  },

  /** 追加一片列表（**分片**：首屏 20 条，之后每次 +20）。 */
  appendChunk(reset){
    if (reset) this.chunkAt = 0;
    const from = this.chunkAt || 0;
    const to = Math.min(from + CHUNK, this.allItems.length);
    const U = i18n.ns("unit");
    const L = i18n.ns("home");
    const slice = this.allItems.slice(from, to).map(function(it){
      const dp = fmt.remainParts(it.days, U);
      return {
        id: it.id,
        name: it.name,
        catName: fmt.catName({ id: it.cat, name: it.catName }),
        demo: it.demo === true,
        handled: !!it.handledAt,
        muted: !!(it.ackAt && !it.handledAt),
        num: dp.num,
        unit: dp.unit,
        status: it.status,
        statusLabel: L[fmt.statusKey(it.status)],
        source: this.sourceLabel(it, L),
        cls: it.status
      };
    }, this);
    this.chunkAt = to;
    this.setData({
      list: reset ? slice : this.data.list.concat(slice),
      hasMore: to < this.allItems.length
    });
  },

  /** 到期日来源说明（§5.1 F1.4：保质期倒计时 / 开封后倒计时 / 到期日直填）。 */
  sourceLabel(it, L){
    if (it.directBased) return L.sourceDirect;
    if (it.openBased) return L.sourceOpen;
    return L.sourceShelf;
  },

  /** 滚到底 → 追加下一片。 */
  onReachBottom(){
    if (!this.data.hasMore) return;
    this.appendChunk(false);
  },

  /** 点分类 chip → 切分类筛选。 */
  onTapChip(e){
    const id = e.currentTarget.dataset.id;
    if (!id || id === this.catFilter) return;
    this.catFilter = id;
    track.track("filter_tap", { filter_type: "cat", filter_value: id });
    this.render();
  },

  /** 点统计卡 → 按状态筛选列表（再点一次取消）。 */
  onTapStat(e){
    const key = e.currentTarget.dataset.key;
    if (!key) return;
    if (this.statusFilter === key){
      this.statusFilter = "all";
      track.track("filter_clear", { from_filter: "status" });
    } else {
      this.statusFilter = key;
      track.track("filter_tap", { filter_type: "status", filter_value: key });
    }
    this.render();
  },

  /** 清除筛选（空态里的按钮）。 */
  onClearFilter(){
    this.catFilter = "all";
    this.statusFilter = "all";
    track.track("filter_clear", { from_filter: "cat" });
    this.render();
  },

  /** 点列表项 → 详情页。 */
  onTapItem(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/detail/index?id=" + id });
  },

  /** 点铃铛 → 提醒中心。 */
  onTapBell(){
    track.track("bell_click", { unread_count: core.unreadAlerts().length });
    wx.navigateTo({ url: "/pages/alert/index" });
  },

  /** 返回工具箱（§5.1 F1.1：工具首页的上一层是工具箱页）。 */
  onBackToTools(){
    wx.reLaunch({ url: "/pages/tools/index" });
  },

  /** 空态的「添加物品」按钮。 */
  onGoAdd(){
    wx.navigateTo({ url: "/pages/add/index?from=fab" });
  },

  /** 关闭「添加到我的小程序」引导条（落影子键，quiet 写）。 */
  onCloseFav(){
    storage.setFavHintOff(true);
    storage.savePrefsQuiet({ favHintOff: true });
    this.setData({ showFav: false });
  },

  /** 展开/收起「已处理」归档。 */
  onToggleHandled(){
    this.showHandled = !this.showHandled;
    this.render();
  }
});
