/**
 * P22 瘦了么 · 记录详情（F-06）
 * ============================================================================
 * **看 + 改 + 删**三件事：
 * - 体重值 / 日期 / 备注 / 来源标记（语音原文区**本批不显示** —— 没有语音记录）；
 * - **编辑**走**同一套录入表单**（`/pages/weight/add?id=…`）→ 编辑后 `source` 保留、`edited` 置真；
 * - **删除**走**二次确认**，确认框**必须写明「删除后不可恢复」**（F06-B7：一期无回收站）。
 *
 * ⚠️ **删除后立即消失**：落盘成功后回列表；列表 / 首页 / 趋势都在 `onShow` 里
 *   **重新读库现算**（B5.1 / F06-B8）→ **不缓存** → 不会残留旧数字。
 *
 * ⚠️ **不提供分享 / 导出单项 / 上传**（F06-B10 · O10 / O1）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");

/** 日期 → 「{m} 月 {d} 日」/ 跨年带年份。 */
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
    loadError: false,
    /** 记录已不存在（被删了 / id 不对）。 */
    notFound: false,
    /** 记录内容。 */
    rec: null,
    /** 是否有语音原文（本批没有 → false → 整块不显示）。 */
    hasRaw: false,
    /** 语音原文。 */
    rawText: ""
  },

  onLoad(query){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.detail.title");
    this.recId = (query && query.id) || "";
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  onShow(){
    fmt.setNavTitle("weight.detail.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  onRetry(){
    this.setData({ loading: true, loadError: false });
    return getApp().reloadData({ readOnly: true }).then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    if (!db || getApp().globalData.loadError || getApp().globalData.corrupted || storage.getReadState().moduleErrors.weights || !Array.isArray(db.weights)){
      this.setData({ loading: false, loadError: true, notFound: false }); return;
    }
    this.setData({ loadError: false });

    const settings = weight.normSettings(db.weightSettings);
    const unit = settings.unit;
    const records = db.weights || [];

    let rec = null;
    for (let i = 0; i < records.length; i++){
      if (records[i] && records[i].id === this.recId){ rec = records[i]; break; }
    }
    if (!rec){
      // ⚠️ **记录已不存在** → 显示提示 + 回列表出口，**不报错崩溃**。
      this.setData({ loading: false, notFound: true, rec: null, hasRaw: false, rawText: "" });
      return;
    }

    if (!weight.isReadableRecord(rec)){
      this.setData({ loading: false, loadError: true, notFound: false }); return;
    }
    const pair = weight.formatPair(rec.weightG, unit);
    const primary = String(pair.primary.value) + " " + L.unit[pair.primary.unit];
    const secondary = String(pair.secondary.value) + " " + L.unit[pair.secondary.unit];
    let tag = "";
    if (rec.edited) tag = L.list.edited;
    else if (rec.source === weight.WT_SOURCE_VOICE) tag = L.list.fromVoice;
    // ⚠️ 语音原文区**只在本机、只在本页可见**（F06-B9）；本批没有语音记录 → 整块不显示。
    const hasRaw = rec.source === weight.WT_SOURCE_VOICE && !!(rec.rawText && rec.rawText.length);

    this.setData({
      loading: false,
      notFound: false,
      rec: {
        id: rec.id,
        valueText: i18n.fmt(L.list.pairFormat, { p: primary, s: secondary }),
        dateText: dateText(rec.date, L),
        note: rec.note || "",
        tag: tag
      },
      hasRaw: hasRaw,
      rawText: hasRaw ? rec.rawText : ""
    });
  },

  /* ---------------- 动作 ---------------- */

  /**
   * 编辑（**走同一套录入表单** · F06-B5）。
   * ⚠️ **带定位字段**（D-204）：从「编辑」进来 → 表单定位到**体重**那一行。
   */
  onEdit(){
    if (!this.recId) return;
    wx.navigateTo({ url: "/pages/weight/add?id=" + this.recId + "&focus=weight" });
  },

  /**
   * **字段「修改」入口**（D-204 · 每个可改字段一个可见入口）。
   * ⚠️ 进的是**同一套表单**，只是**定位到那一项**（用户不用再找一遍）。
   * @param {{currentTarget:{dataset:{field:string}}}} e 事件（`data-field` = weight / date / note）
   */
  onModify(e){
    if (!this.recId) return;
    const field = (e && e.currentTarget && e.currentTarget.dataset) ? String(e.currentTarget.dataset.field || "") : "";
    if (!field) return;
    wx.navigateTo({ url: "/pages/weight/add?id=" + this.recId + "&focus=" + field });
  },

  /**
   * 删除（**二次确认** · F06-B7）。
   * ⚠️ 确认框**必须写明「删除后不可恢复」** —— 一期**无回收站**，这句话不能省。
   */
  onDelete(){
    const L = i18n.ns("weight");
    const self = this;
    let source = weight.WT_SOURCE_MANUAL;
    try{
      const db = core.getDB();
      const records = db.weights || [];
      for (let i = 0; i < records.length; i++){
        if (records[i] && records[i].id === this.recId){ source = records[i].source; break; }
      }
    }catch(e){ /* 读不到就按手动处理 */ }
    const id = this.recId;

    wx.showModal({
      title: L.detail.deleteTitle,
      content: L.detail.deleteBody,
      confirmText: L.common.delete,
      cancelText: L.common.cancel,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;                 // ⚠️ 取消 → 记录仍在（未被删除）
        storage.commit(function(){
          const db = core.getDB();
          if (!Array.isArray(db.weights)) db.weights = [];
          db.weights = db.weights.filter(function(r){ return !r || r.id !== id; });
          return storage.save(db);
        }, "")
          .then(function(ok){
            if (!ok) return;                       // 失败：commit 内部已弹失败提示，记录还在
            track.track("weight_record_delete", { source: source });
            wx.showToast({ title: L.detail.deleted, icon: "none", duration: 2000 });
            // ⚠️ **告诉来源页「这条没了」**（F-06-AC-15）→ 列表回到**相邻行**（不是空白页）。
            self.notifyPrevDeleted(id);
            self.goList();
          });
      }
    });
  },

  /**
   * 通知来源页（「这条记录被删了」）—— **进程内**（同一次页面栈里）。
   * @param {string} id 被删的记录 id
   */
  notifyPrevDeleted(id){
    const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
    const prev = pages[pages.length - 2];
    if (!prev || typeof prev.onRecordDeleted !== "function") return;
    try{ prev.onRecordDeleted(id); }catch(e){}
  },

  /** 回列表。 */
  goList(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/weight/list" });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 → **已显示的旧详情作废**
   *   （F-07-AC-16 / AC-19：「旧详情失效」→ 不许再显示清空前那条记录）。
   */
  invalidateSessionState(){
    this.setData({ loading: true, notFound: true, rec: null, hasRaw: false, rawText: "" });
  }
});
