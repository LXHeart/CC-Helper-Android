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
            // ⚠️ **账目模块的会话临时态一并作废**（ledger B5.6「清空账目只清 ledger 及其临时态」/
            //   F-06:28「成功清空只清本模块记录及账目表单/详情/识别临时态」）：
            //   栈内的「记一笔」表单草稿 / 采集页的在飞识别 / 识别结果的跨页交接值都不许复活。
            self.invalidateLedgerSessionState();
            wx.showToast({ title: L.settings.cleared, icon: "none" });
            self.render();
          });
      }
    });
  },

  /**
   * **让账目模块的会话临时态失效**（模块级「清空账目」成功后调用）。
   * ⚠️ **只清账目范围**（F-06-AC-07 / ledger B5.6）：**不许**调设置中心那个
   *   `invalidateSessionState()`（它清的是**全应用**的临时态：待办草稿、共享交接值……）。
   * ⚠️ **只对记账模块自己的页面调**（用**模块专属方法名**判定，不靠页面路径猜）→
   *   待办 / 保质期 / 瘦了么的会话态**一律不受影响**。
   */
  invalidateLedgerSessionState(){
    // ⚠️ **识别结果的跨页交接值作废**（采集页 → 记一页；不清 → 旧结果回填到空表单上）。
    const app = (typeof getApp === "function") ? getApp() : null;
    if (app && app.globalData) app.globalData.ledgerVoiceFill = null;
    try{
      if (typeof getCurrentPages === "function"){
        const pages = getCurrentPages();
        for (let i = 0; i < pages.length; i++){
          const p = pages[i];
          // ⚠️ **不许调自己**（本页也在页面栈里 → 自递归 → 每层重跑一遍失效逻辑）。
          if (!p || p === this) continue;
          if (typeof p.invalidateLedgerSessionState === "function"){
            try{ p.invalidateLedgerSessionState(); }catch(e){}
          }
        }
      }
    }catch(e){}
  }
});
