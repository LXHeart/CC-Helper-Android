/**
 * P31 记账 · 设置（F-06）
 * ============================================================================
 * **本页只放「记账自己的设置」**：
 *   ① **AI 识别组**（掩码密钥 + 重新配置 + 清除）
 *   ② **使用数据开关**（复用 `db.analytics`）
 *   ③ **清空账目**（**只清账目**，保质期台账不受影响 · F-06-AC-07）
 *   ④ **关于记账 + 隐私说明**
 *
 * ⚠️ **密钥只有一处**（`utils/ai.js` 的 `getKey/hasKey/setKey/clearKey/maskKey`）：
 *   本页**不新增第二个密钥输入框** → 「重新配置」跳到**既有的 App 级密钥设置页**
 *   （`/pages/settings/index`），与保质期管家共用同一份（R-1 / ADR-003）。
 *   → 密钥**绝不写进 `db`**（它不是业务数据；进了备份就等于分享出去）。
 *
 * ⚠️ **清空账目 ≠ 清空全部数据**（F-06-AC-07）：
 *   只把 `db.ledgerEntries` 清成空数组 → **保质期管家的物品完全不受影响**。
 *   二次确认文案必须写明**不可恢复**。
 *   账目本来就没有时 → 按钮**禁用**（不是隐藏：隐藏会让人以为这个功能不存在）。
 *
 * ⚠️ **隐私说明必须写清去向**（F-06-AC-08 / R-04）：
 *   「账目只存在这台设备上；只有语音识别与图片识别时，你说的那句话或那张图会发给识别服务」
 *   —— 账号、金额**一个字都不出设备**（除用户主动用识别通道的那一次请求）。
 *
 * ⚠️ **埋点复用既有事件**（**不新增**）：使用数据开关走 `analytics_toggle`
 *   （与主设置页同一口径：**先落盘成功、再强制上报**）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ai = require("../../utils/ai.js");

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态。 */
    loading: true,
    /** 「使用数据」开关当前状态。 */
    analyticsOn: true,
    /** 密钥状态文案（**掩码** / 「未配置 · 去设置」）。 */
    aiKeyText: "",
    /** 账目条数（**>0 才允许清空**）。 */
    entryCount: 0
  },

  onLoad(){
    this.setData({ L: i18n.ns("ledger") });
    fmt.setNavTitle("ledger.settings.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){ this.setData({ loading: false }); return; }
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false }); });
  },

  onShow(){
    fmt.setNavTitle("ledger.settings.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); }).catch(function(){});
  },

  /* ---------------- 渲染 ---------------- */

  render(){
    const L = i18n.ns("ledger");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    const entries = db && Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
    const hasKey = ai.hasKey();
    this.setData({
      loading: false,
      analyticsOn: !db || db.analytics !== false,
      // ⚠️ **密钥只显示掩码**（绝不显示明文）。
      aiKeyText: hasKey ? i18n.fmt(L.settings.aiKeyConfigured, { mask: ai.maskKey() }) : L.settings.aiKeyNotConfigured,
      entryCount: entries.length
    });
  },

  /* ---------------- 动作 ---------------- */

  /** 「重新配置密钥」→ 跳**既有的 App 级密钥设置页**（不新增第二个输入框）。 */
  onConfigKey(){
    // ⚠️ **AS-1 方案 A（D-213）· 设置页不再是 tab 页** → 改用 `navigateTo`
    //   （「切 tab」的 API 会清掉全部非 tab 页 → 来源页实例不存活；方案 A 靠页面栈保活）。
    //   ⚠️ `focus=common` 指到设置中心的**通用组**（共用识别密钥）；T-project-004 重写前该参数被忽略。
    wx.navigateTo({ url: "/pages/settings/index?focus=common" });
  },

  /** 「清除密钥」→ 清的是 **App 级那一份**（与保质期管家共用 · R-1）。 */
  onClearKey(){
    const L = i18n.ns("ledger");
    if (!ai.hasKey()){
      wx.showToast({ title: i18n.t("toast.aiKeyNone"), icon: "none" });
      return;
    }
    ai.clearKey();
    wx.showToast({ title: i18n.t("toast.aiKeyCleared"), icon: "none" });
    this.render();
  },

  /**
   * 「使用数据」开关 —— **唯一例外事件**（`analytics_toggle`），
   * 且必须「**先落盘成功、再强制上报**」（与主设置页同一口径）。
   */
  onToggleAnalytics(e){
    const next = !!e.detail.value;
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      db.analytics = next;
      return storage.save(db);
    }, function(){ return next ? i18n.t("toast.analyticsOn") : i18n.t("toast.analyticsOff"); })
      .then(function(ok){
        if (!ok) return;                       // ⚠️ 落盘失败 → **不上报**
        track.track("analytics_toggle", { enabled: next }, { force: true, omitItemCount: true });
        self.render();
      });
  },

  /**
   * 「清空账目」→ **二次确认** → **只清账目**（保质期台账不受影响 · F-06-AC-07）。
   * ⚠️ 账目为空 → **禁用**（不弹确认框，也不假装清过）。
   */
  onClearEntries(){
    const self = this;
    const L = i18n.ns("ledger");
    const db = core.getDB();
    const entries = db && Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
    if (!entries.length) return;
    wx.showModal({
      title: L.settings.clearTitle,
      content: L.settings.clearBody,
      confirmText: i18n.t("common.confirm"),
      cancelText: i18n.t("common.cancel"),
      success: function(res){
        if (!res.confirm) return;
        storage.commit(function(){
          const d = core.getDB();
          // ⚠️ **只清账目** —— 保质期管家的 `items` / `categories` 一个都不动（F-06-AC-07）。
          d.ledgerEntries = [];
          return storage.save(d);
        }, "")
          .then(function(ok){
            if (!ok) return;                    // ⚠️ 落盘失败 → **不假装清成功**（commit 内部已弹失败提示）
            wx.showToast({ title: L.settings.cleared, icon: "none" });
            self.render();
          });
      }
    });
  }
});
