/**
 * P31 记账 · 设置（F-06）
 * ============================================================================
 * **本页是「统一应用设置中心 → 记账组」的业务子页**（D-210 / T-project-004）：
 *   ① **识别与隐私**（**只读**：密钥状态 + 本模块的隐私去向说明）
 *   ② **清空账目**（**只清账目**，保质期台账不受影响 · F-06-AC-07）
 *   ③ **关于记账**
 *
 * ⚠️ **共用项只此一份**（D-210 · F-06-AC-05 / ledger F-06「不再在业务子页重复输入/保存」）：
 *   **识别密钥的配置与清除**、**使用数据开关**、**隐私说明与版本**都**只在中心通用组**维护一份
 *   → T-project-004 已删除本页的「重新配置密钥 / 清除密钥 / 使用数据开关」三处共用项入口。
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
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ai = require("../../utils/ai.js");

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态。 */
    loading: true,
    /** 密钥状态文案（**掩码**；**只读** —— 配置与清除在中心通用组）。 */
    aiKeyText: "",
    /** 账目条数（**>0 才允许清空**）。 */
    entryCount: 0,
    /** 账目条数的展示文案（**B3 · 读真实条数**）。 */
    entryCountText: ""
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
      // ⚠️ **密钥只显示掩码**（绝不显示明文）；**只读** —— 配置与清除在中心通用组（D-210）。
      aiKeyText: hasKey ? i18n.fmt(L.settings.aiKeyConfigured, { mask: ai.maskKey() }) : L.settings.aiKeyNotConfigured,
      entryCount: entries.length,
      // ⚠️ **B3 · 本机账目数量行**：读**真实条数**（不写死、不估）。
      entryCountText: i18n.fmt(L.settings.entryCountValue, { n: entries.length })
    });
  },

  /* ---------------- 动作 ---------------- */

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
