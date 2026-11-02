/**
 * P21 瘦了么 · 记录管理列表（F-06）
 * ============================================================================
 * **按日期分组**（F06-B1）：今天 → 昨天 → 更早；组内**按记录时间倒序**。
 * ⚠️ **跨年的分组头必须带年份**（F06-B2）：
 *   `2026-12-31` 与 `2027-12-31` 长得一样 → 用户会误判「没变化」→ 走查就废了。
 *
 * ⚠️ **双单位显示**（F06-B3 · 风险 R-7）：
 *   `67.5 公斤（135 斤）` —— 单位记错时（斤/公斤差 2 倍）用户能**一眼看出**。
 *
 * ⚠️ **来源标记**（F06-B4 / F-06-AC-05）：
 *   编辑过的记录显示「已修改」（**不是**「来自语音」）→ 两者同时成立时以「已修改」为准；
 *   `source` 本身**保留不变**（B3.4）。
 *
 * ⚠️ **列表不提供分享 / 导出单项 / 上传**（F06-B10 · O10 / O1）：
 *   体重随既有导出备份一起走，**不在列表里另开导出入口**。
 *
 * ⚠️ **底部显示「没有更多了」**（F06 §5）：数据全在本机，**不显示「加载更多」**。
 */
const core = require("../../utils/core.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 毫秒时间戳 → 「{hh}:{mm}」。 */
function timeText(ms, L){
  const d = new Date(Number(ms) || 0);
  if (!isFinite(d.getTime())) return "";
  return i18n.fmt(L.date.time, { hh: pad(d.getHours()), mm: pad(d.getMinutes()) });
}

/** 分组头（**key 由 L1 判好**：today / yesterday / date / dateWithYear）。 */
function headerOf(g, L){
  if (g.key === "today") return L.date.today;
  if (g.key === "yesterday") return L.date.yesterday;
  const p = String(g.date).split("-");
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (g.key === "dateWithYear") return i18n.fmt(L.date.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.date.monthDay, { m: m, d: d });
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.4 A-02 / §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   本页此前把读盘失败**当成空态**（`.catch` 里 `empty:true`）→
     *   界面对用户说「还没有记录」= **谎报**（用户以为是自己没记过）
     *   → 独立的 `loadError` 态 + 可点的「重试」。
     */
    loadError: false,
    /** 0 条记录 → 空态。
     *  ⚠️ **只允许由「记录数为 0」决定**（判据 D-6 / UX-A-09）
     *   —— **绝不**挂在读盘失败路径上。 */
    empty: false,
    /** 分组（今天 → 昨天 → 更早）。 */
    groups: [],
    /** 当前显示单位。 */
    unit: "kg"
  },

  onLoad(){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.list.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      // ⚠️ **r39 · 禁止置 `empty:true`**（体验规范 §2.4 A-02 / 判据 D-6 / UX-A-09）
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  onShow(){
    fmt.setNavTitle("weight.list.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  render(){
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    // ⚠️ **r39 · 拿不到库 = 读盘失败**（不是「没有记录」）→ 走错误态，**不许**置 `empty:true`。
    if (!db){ this.setData({ loading: false, loadError: true, empty: false }); return; }
    const records = db.weights || [];
    const settings = weight.normSettings(db.weightSettings);
    const unit = settings.unit;
    const today = todayISO();

    const groups = weight.groupByDate(records, today).map(function(g){
      // ⚠️ **同一天多条时才显示时刻**（F06 §3：只有一条时显示时刻是噪音）。
      const showTime = g.items.length > 1;
      const items = g.items.map(function(r){
        const pair = weight.formatPair(r.weightG, unit);
        const primary = String(pair.primary.value) + " " + L.unit[pair.primary.unit];
        const secondary = String(pair.secondary.value) + " " + L.unit[pair.secondary.unit];
        // ⚠️ **编辑过的显示「已修改」**（不是「来自语音」）· F-06-AC-05
        let tag = "";
        if (r.edited) tag = L.list.edited;
        else if (r.source === weight.WT_SOURCE_VOICE) tag = L.list.fromVoice;
        return {
          id: r.id,
          valueText: i18n.fmt(L.list.pairFormat, { p: primary, s: secondary }),
          timeText: showTime ? timeText(r.createdAt, L) : "",
          tag: tag,
          note: r.note || ""
        };
      });
      return { key: g.key + "_" + g.date, header: headerOf(g, L), items: items };
    });

    this.setData({ loading: false, empty: records.length === 0, groups: groups, unit: unit });
  },

  /** 点一条 → 详情页。 */
  onDetail(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/weight/detail?id=" + id });
  },

  /** 空态的「记一笔」。 */
  onAdd(){ wx.navigateTo({ url: "/pages/weight/add" }); }
});
