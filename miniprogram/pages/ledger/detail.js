/**
 * P30 记账 · 账目详情（查看 / 编辑 / 删除 · F-01）
 * ============================================================================
 * **这一页只展示一条账目的全部字段**，并给出「编辑」「删除」两个动作。
 *
 * ⚠️ **删除必须二次确认，且确认文案必须写明「不可恢复」**（B5.4 · 一期无回收站）：
 *   → 确认弹窗用 `detail.deleteBody`（原文含「删除后不可恢复」）。
 *
 * ⚠️ **删除的是「最后一条」也不能白屏**（F-01-AC-10）：
 *   → 删完 `reLaunch` 回记账首页 → 首页读盘发现集合为空 → 走**空态**分支（有引导、无汇总卡）。
 *
 * ⚠️ **口径一律走 L1**（`utils/ledger.js`）：金额换算、分类合法性、日期标签都不在页面层自己算。
 *
 * ⚠️ **编辑跳「记一页」而不是本页改**（`/pages/ledger/add?id=`）：
 *   新增与编辑**共用同一套表单与同一套校验** → 少一套逻辑、少一处漂移。
 *
 * ⚠️ **id 缺失 / 查不到 → 如实说「该账目已不存在」并给返回入口**：
 *   不白屏、不崩、不假装还有这条账目。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledger = require("../../utils/ledger.js");

/** 从账目数组里按 id 找一条（**找不到返 null**，不抛异常）。 */
function findEntry(list, id){
  const arr = Array.isArray(list) ? list : [];
  for (let i = 0; i < arr.length; i++){
    if (arr[i] && String(arr[i].id) === String(id)) return arr[i];
  }
  return null;
}

/**
 * 日期 → 展示文案（**当年只显示月日，跨年带年份** · 与列表页同一口径）。
 * @param {string} iso `YYYY-MM-DD`
 * @param {Object} L i18n 命名空间
 * @returns {string}
 */
function dateText(iso, L){
  if (!ledger.isRealDate(iso)) return L.dateLabel.unknown;
  const p = String(iso || "").split("-");
  if (p.length !== 3) return String(iso || "");
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  const thisYear = Number(String(ledger.todayISO()).slice(0, 4));
  if (y !== thisYear) return i18n.fmt(L.dateLabel.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.dateLabel.date, { m: m, d: d });
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    loadError: false,
    /** 这条账目不存在（id 缺失 / 已被删除）。 */
    notFound: false,
    /** 金额（**符号与数字分开** → 渲染成 `-¥12.30` 而不是 `¥-12.30`）。 */
    sign: "",
    amountText: "",
    /** 收支。 */
    typeText: "",
    /** 分类名。 */
    catName: "",
    /** 日期。 */
    dateText: "",
    /** 备注（**空则显示「（无）」**，不显示空白行）。 */
    noteText: "",
    /** 来源。 */
    sourceText: "",
    /** 是否已编辑（**编辑过只显示「已修改」** · B5.3）。 */
    edited: false,
    /** 识别原文（**只在本机保存**，用于核对）。 */
    rawText: "",
    hasRaw: false
  },

  onLoad(query){
    this.setData({ L: i18n.ns("ledger") });
    fmt.setNavTitle("ledger.detail.title");
    this.entryId = (query && query.id) ? String(query.id) : "";
    // ⚠️ **来源**（`from=stats` = 从统计的分类明细进来的 · F-01-AC-13 / F-05-AC-13）：
    //   删除成功后**回来源页**（分类明细 → 回该月/类型/分类空态），**不回首页**。
    this.source = (query && query.from) ? String(query.from) : "";
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){ this.setData({ loading: false, loadError: true }); return; }
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  onShow(){
    // ⚠️ **编辑完返回** → 重新读一次（详情页可能已经变了）。
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); }).catch(function(){});
  },

  /* ---------------- 渲染 ---------------- */

  onRetry(){
    this.setData({ loading: true, loadError: false });
    return getApp().reloadData({ readOnly: true }).then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const L = i18n.ns("ledger");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    if (!db || getApp().globalData.loadError || getApp().globalData.corrupted || storage.getReadState().moduleErrors.ledgerEntries || !Array.isArray(db.ledgerEntries)){
      this.setData({ loading: false, loadError: true, notFound: false }); return;
    }
    this.setData({ loadError: false });
    const entries = db && Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
    const e = this.entryId ? findEntry(entries, this.entryId) : null;
    if (!e){
      this.setData({ loading: false, loadError: false, notFound: true });
      return;
    }
    if (!ledger.isReadableEntry(e)){
      this.setData({ loading: false, loadError: true, notFound: false }); return;
    }
    const income = e.type === ledger.LEDGER_TYPE_INCOME;
    const money = ledger.formatFen(Number(e.amountFen));
    // ⚠️ **收入带「+」**（与首页列表同一口径：`-¥12.30` / `+¥12.30`）→ 符号与数字**分开渲染**。
    const signed = income ? "+" + money : money;
    // ⚠️ **分类 id 不在 16 类里**（数据异常）→ 归到兜底类照常显示，**不得整页报错**。
    const rawCat = String(e.categoryId || "");
    const catId = ledger.isCategory(rawCat, e.type) ? rawCat : ledger.defaultCategoryId(e.type);
    const raw = String(e.rawText || "");
    this.setData({
      loading: false,
      notFound: false,
      sign: signed.charAt(0) === "-" ? "-" : (signed.charAt(0) === "+" ? "+" : ""),
      amountText: signed.replace(/^[+-]/, ""),
      typeText: income ? L.type.income : L.type.expense,
      catName: L.cat[catId] || L.cat[ledger.defaultCategoryId(e.type)],
      dateText: dateText(e.date, L),
      noteText: String(e.note || "") ? String(e.note) : L.detail.noteEmpty,
      // ⚠️ **编辑过 → 只显示「已修改」**（不再显示「来自语音 / 来自图片」· B5.3）。
      sourceText: e.edited
        ? L.edited
        : (e.source === ledger.LEDGER_SOURCE_VOICE ? L.source.voice
          : (e.source === ledger.LEDGER_SOURCE_IMAGE ? L.source.image : L.source.manual)),
      edited: !!e.edited,
      rawText: raw,
      hasRaw: !!raw
    });
  },

  /* ---------------- 动作 ---------------- */

  /** 编辑 → 跳「记一页」（**新增与编辑共用一套表单**）。 */
  onEdit(){
    if (!this.entryId) return;
    wx.navigateTo({ url: "/pages/ledger/add?id=" + this.entryId });
  },

  /**
   * 删除 → **二次确认**（文案写明不可恢复 · B5.4）→ 落盘 → **回来源页**。
   * ⚠️ **回来源，不回首页**（F-01-AC-13 / F-05-AC-13）：
   *   从统计的分类明细进来的 → 回**统计页**（该分类空态 + 可返回原统计）；
   *   从记账首页进来的 → 回**首页**（全空态 / 月空态）。
   */
  onDelete(){
    const self = this;
    const L = i18n.ns("ledger");
    if (!this.entryId) return;
    wx.showModal({
      title: L.detail.deleteTitle,
      content: L.detail.deleteBody,
      confirmText: i18n.t("common.confirm"),
      cancelText: i18n.t("common.cancel"),
      success: function(res){
        if (!res.confirm) return;
        let target;
        storage.commit(function(){
          const db = core.getDB();
          const arr = Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
          target = findEntry(arr, self.entryId);
          if (!target){ wx.showToast({ title: L.detail.notFound, icon: "none" }); return false; }
          db.ledgerEntries = arr.filter(function(entry){ return !entry || String(entry.id) !== String(self.entryId); });
          return storage.save(db);
        }, "")
          .then(function(ok){
            if (!ok) return;                       // ⚠️ 失败：commit 内部已弹失败提示，这条账目还在
            track.track("ledger_entry_delete", { source: String(target.source || ledger.LEDGER_SOURCE_MANUAL) });
            wx.showToast({ title: L.detail.deleted, icon: "none", duration: 1200 });
            setTimeout(function(){ self.backToSource(); }, 600);
          });
      }
    });
  },

  /**
   * 回来源页（**删完账目后**）。
   * ⚠️ **栈里有上一页 → `navigateBack`**（来源页自己重算：首页回空态 / 统计回分类空态）；
   *   没有上一页（详情页被直接打开）→ 兜底回记账首页，**不许白屏**（F-01-AC-10）。
   */
  backToSource(){
    const pages = getCurrentPages();
    if (pages && pages.length > 1){ wx.navigateBack(); return; }
    if (this.source === "stats"){ wx.redirectTo({ url: "/pages/ledger/stats" }); return; }
    wx.reLaunch({ url: "/pages/ledger/index" });
  },

  /** 返回（**详情页可能被直接打开** → 没有上一页时回记账模块首页）。 */
  onBack(){
    const pages = getCurrentPages();
    if (pages && pages.length > 1){ wx.navigateBack(); return; }
    wx.reLaunch({ url: "/pages/ledger/index" });
  }
});
