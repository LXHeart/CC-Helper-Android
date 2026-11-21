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
const storage = require("../../utils/storage.js");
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

/** 日期 → 「{m} 月 {d} 日」/ 跨年带年份（**提示改期去了哪**时用）。 */
function dateText(iso, L){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return "";
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (y !== new Date().getFullYear()) return i18n.fmt(L.date.dateWithYear, { y: y, m: m, d: d });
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
    app.globalData.ready.then(function(){
      self.render();
      // ⚠️ **定位优先于恢复滚动**（F-02-AC-23 / F-06-AC-14 · F-07-AC-17）：
      //   有「刚变了的那条」就滚到它；没有才恢复上次的滚动位置。
      self.applyPending();
    })
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  /**
   * 离页 → **记下滚动位置**（F-07-AC-17 · 设置中心往返后**状态原样**）。
   */
  onHide(){ this.saveScroll(); },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  render(){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    // ⚠️ **r39 · 拿不到库 = 读盘失败**（不是「没有记录」）→ 走错误态，**不许**置 `empty:true`。
    if (!db || storage.getReadState().moduleErrors.weights){ this.setData({ loading: false, loadError: true, empty: false, groups: [] }); return; }
    const records = db.weights || [];
    if (!weight.isReadableRecords(records)){
      this.setData({ loading: false, loadError: true, empty: false, card: null, goal: null, recent: [], groups: [], points: [], hasChart: false, trendHas: false });
      return;
    }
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

    // ⚠️ **改期检测**（F-02-AC-23 / F-06-AC-14）：上一次渲染的日期 vs 这次的日期
    //   → 有一条的日期变了 → 回列表要**定位到它**并说清它去了哪。
    const newMap = {};
    records.forEach(function(r){ newMap[r.id] = r.date; });
    if (this.dateMap){
      for (const id in newMap){
        if (this.dateMap[id] && this.dateMap[id] !== newMap[id]){
          this.pendingLocate = id;
          this.pendingMoved = newMap[id];
          break;
        }
      }
    }
    this.dateMap = newMap;
    // ⚠️ **列表顺序**（F-06-AC-15 · 删除后回到**相邻行**用）。
    this.orderIds = [];
    groups.forEach(function(g){ g.items.forEach(function(it){ this.orderIds.push(it.id); }.bind(this)); }.bind(this));

    this.setData({ loading: false, empty: records.length === 0, groups: groups, unit: unit });
  },

  /**
   * **来源页通知：「有一条记录变了」**（F-02-AC-23 · F-06-AC-14）。
   * ⚠️ 录入页保存后调用本页 → 回列表**定位到那一条**（用户不用自己找）。
   * @param {Object} record 刚保存的记录
   */
  onRecordSaved(record){
    if (!record || !record.id) return;
    this.pendingLocate = record.id;
    const old = this.dateMap ? this.dateMap[record.id] : "";
    if (old && old !== record.date) this.pendingMoved = record.date;
  },

  /**
   * **来源页通知：「这条记录被删了」**（F-06-AC-15）。
   * ⚠️ 回列表要落在**相邻行**（不是空白页、不是回到顶部）→ 用删除前的顺序取下一条。
   * @param {string} id 被删的记录 id
   */
  onRecordDeleted(id){
    if (!id) return;
    const ids = this.orderIds || [];
    const i = ids.indexOf(id);
    if (i < 0) return;
    // ⚠️ **相邻行**：删掉的那条的**下一条**；没有下一条就取**上一条**；都没有就不定位。
    const next = ids[i + 1] || ids[i - 1] || "";
    if (next) this.pendingLocate = next;
  },

  /**
   * **定位优先 / 其次恢复滚动**（F-02-AC-23 / F-07-AC-17）。
   */
  applyPending(){
    const id = this.pendingLocate;
    if (id){
      this.pendingLocate = "";
      const moved = this.pendingMoved;
      this.pendingMoved = "";
      this.locateRow(id);
      if (moved){
        const L = i18n.ns("weight");
        wx.showToast({ title: i18n.fmt(L.list.movedHint, { d: dateText(moved, L) }), icon: "none", duration: 2000 });
      }
      return;                              // 定位了 → **不再**恢复滚动（两处打架）
    }
    this.restoreScroll();
  },

  /**
   * 滚到指定的那一条（F-02-AC-23 / F-06-AC-14）。
   * ⚠️ 小程序端**没有稳定的行锚点** → 用「滚到该行 + 提示」近似（已登记为 Q3）。
   */
  locateRow(id){
    if (!id) return;
    const self = this;
    const go = function(){
      try{
        wx.createSelectorQuery().in(self).selectViewport().scrollOffset(function(off){
          const top = (off && off.scrollTop) ? off.scrollTop : 0;
          wx.createSelectorQuery().in(self).select("#row-" + id).boundingClientRect(function(rect){
            if (!rect || rect.top == null) return;
            wx.pageScrollTo({ scrollTop: Math.max(0, top + rect.top - 96), duration: 200 });
          }).exec();
        }).exec();
      }catch(e){}
    };
    if (typeof wx.nextTick === "function") wx.nextTick(go); else go();
  },

  /** 记下当前滚动位置（F-07-AC-17）。 */
  saveScroll(){
    try{
      wx.createSelectorQuery().in(this).selectViewport().scrollOffset(function(off){
        if (off && typeof off.scrollTop === "number") this.savedScrollTop = off.scrollTop;
      }.bind(this)).exec();
    }catch(e){}
  },

  /** 恢复滚动位置（**没记过就不动**）。 */
  restoreScroll(){
    const top = this.savedScrollTop;
    if (typeof top !== "number" || top <= 0) return;
    try{ wx.pageScrollTo({ scrollTop: top, duration: 0 }); }catch(e){}
  },

  /** 点一条 → 详情页。 */
  onDetail(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/weight/detail?id=" + id });
  },

  /**
   * 空态的「记一笔」。
   * ⚠️ **带来源标记 `?from=list`**（F-02-AC-22）：保存后**回列表并定位新条目**。
   */
  onAdd(){ wx.navigateTo({ url: "/pages/weight/add?from=list" }); },

  /** 空态的「回到首页」（D-204 · **空列表也要有出口**）。 */
  onHome(){ wx.navigateTo({ url: "/pages/weight/index" }); },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 → 列表**重新读库现算**
   *   （F-07-AC-16 / AC-19：旧记录不残留）。
   */
  invalidateSessionState(){
    this.pendingLocate = "";
    this.pendingMoved = "";
    this.dateMap = null;
    this.setData({ loading: true, loadError: false, empty: false, groups: [] });
    this.render();
  }
});
