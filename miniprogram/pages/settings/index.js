/**
 * P4 设置（PRD §5.5）
 * ============================================================================
 * **「使用数据」开关是隐私透明度的唯一实质手段** —— 关掉后不再上报任何功能使用统计，
 * **唯一例外**是「关掉」这个动作本身（`analytics_toggle`）：**先落盘成功、再强制上报**。
 * ⚠️ **落盘失败则根本不上报** —— 「先上报后置位」会让后台误判设备已关埋点，而用户的开关实际回滚了。
 * ⚠️ **绝不临时改 `DB.analytics`** —— 那是「改用户的真实状态去凑一次上报」→ 隐私承诺被自己弄假。
 *
 * ⚠️ **示例数据入口靠「入口可见性」隔离**（§5.5）：
 *   小程序端用 `wx.getAccountInfoSync().miniProgram.envVersion` 判断
 *   （`develop`/`trial` 渲染，`release` **不渲染该入口**）。
 *   ⚠️ **不靠运行时过滤** —— 正式用户**不可能存在示例物品**。
 *
 * ⚠️ **导出必须由用户主动触发**（§14.1 数据不出设备）。
 *
 * ⚠️ **清空全部数据必须同时删掉 `_corrupted` 副本**（DoD 63）→ 走 `storage.clearAll()`。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
// ⚠️ **必须 require** —— `onShow` 里用 `fmt.setNavTitle()`（设置导航栏标题）。
//   漏了它 → `fmt is not defined` → **onShow 抛异常 → 设置页整页渲染不出来**
//   （实测 L2 抓到的真 bug：不报错、不崩溃，只是页面一直是白的）。
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
/* ⚠️ **识别通道与密钥**（PRD §5.5 / §14.6 · r27）——
   密钥**只落设备本地**，**不并进 `DB`** → 结构上进不了导出（DoD 98）。 */
const ai = require("../../utils/ai.js");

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
    /** 开关状态。 */
    notify: true,
    dnd: false,
    continuousMode: true,
    analytics: true,
    /** 阈值（3/7/15/30）。 */
    threshold: 7,
    thresholds: [],
    /** 隐私折叠态摘要。 */
    privacySummary: "",
    privacyOpen: false,
    /** 示例数据入口是否渲染（**按包版本**，不按运行时过滤）。 */
    showDemo: false,
    /** 识别密钥的**状态文案**（已配置 → 掩码；未配置 → 明确说不可用）。 */
    aiKeyStatus: "",
    /** 识别通道状态文案（已启用 / 未启用）。 */
    aiChannelStatus: "",
    /** 密钥输入框的值（**只在「清除」时回写** —— 输入过程中回写会让中文输入法光标跳到末尾）。 */
    aiKeyInputValue: "",
    /** 隐私三段（展开时可见）。 */
    privacyDetail: []
  },

  onLoad(){
    this.setData({ L: i18n.ns("settings") });
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onShow(){
    fmt.setNavTitle("settings.title");
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213）：全仓已无 tab 页 → 框架不再挂载 TabBar
    //   → 原来的「同步选中态」是**空操作**（那个 API 恒返回 null）→ 直接删。
    //   ⚠️ **本设置页在 T-project-004 重写为「统一应用设置中心」前保持原样**（本任务只做导航改造）。
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const db = core.getDB();
    const L = i18n.ns("settings");
    // ⚠️ **示例数据入口按包版本决定**（develop / trial 才渲染）
    let envVersion = "develop";
    try{
      const info = wx.getAccountInfoSync();
      envVersion = (info && info.miniProgram && info.miniProgram.envVersion) || "develop";
    }catch(e){}
    this.setData({
      loading: false,
      notify: db.notify !== false,
      dnd: !!db.dnd,
      continuousMode: db.continuousMode !== false,
      analytics: db.analytics !== false,
      threshold: db.threshold,
      thresholds: storage.THRESHOLD_SET.map(function(n){ return { n: n, on: n === db.threshold }; }),
      privacySummary: L.privacySummary,
      // ⚠️ **识别密钥状态**（DoD 98）：已配置 → **掩码**（绝不明文回显）；未配置 → **明说不可用**
      aiKeyStatus: ai.hasKey() ? i18n.fmt(L.aiKeyConfigured, { mask: ai.maskKey() }) : L.aiKeyNotConfigured,
      aiChannelStatus: ai.hasKey() ? L.aiChannelOn : L.aiChannelOff,
      aiKeyInputValue: "",
      showDemo: envVersion === "develop" || envVersion === "trial",
      privacyDetail: [
        { t: L.privacyDetailTitle, b: L.privacyDetail1 },
        { t: L.privacyDetailTitle2, b: L.privacyDetail2 },
        { t: L.privacyDetailTitle3, b: L.privacyDetail3 }
      ]
    });
  },

  /* ---------------- 开关 ---------------- */

  /** 通用开关写盘（**success 才提示**；失败保留原状态）。
   *  ⚠️ 返回落盘结果（`ok`）—— 调用方的**埋点必须等它**：
   *     写盘失败会回滚，开关实际还是旧值 → 立即上报 `enabled = 新值` = 把没发生的事报上去（r37 修）。 */
  setFlag(key, next, okMsg){
    const self = this;
    return storage.commit(function(){
      const db = core.getDB();
      db[key] = next;
      return storage.save(db);
    }, function(){ return okMsg; })
      .then(function(ok){ if (ok) self.render(); return ok; });
  },

  onToggleNotify(e){
    const next = !!e.detail.value;
    this.setFlag("notify", next, next ? i18n.t("toast.notifyOn") : i18n.t("toast.notifyOff"))
      .then(function(ok){
        // ⚠️ **只在落盘成功后上报**（与 threshold_change / analytics_toggle 同一口径）
        if (ok) track.track("notify_toggle", { enabled: next });
      });
  },

  onToggleDnd(e){
    const next = !!e.detail.value;
    this.setFlag("dnd", next, next ? i18n.t("toast.dndOn") : i18n.t("toast.dndOff"));
  },

  onToggleContinuous(e){
    const next = !!e.detail.value;
    this.setFlag("continuousMode", next, next ? i18n.t("toast.continuousOn") : i18n.t("toast.continuousOff"));
  },

  /** 「使用数据」开关 —— **唯一例外事件**，且必须「先落盘成功、再强制上报」。 */
  onToggleAnalytics(e){
    const next = !!e.detail.value;
    const self = this;
    const from = core.getDB().analytics !== false;
    storage.commit(function(){
      const db = core.getDB();
      db.analytics = next;
      return storage.save(db);
    }, function(){ return next ? i18n.t("toast.analyticsOn") : i18n.t("toast.analyticsOff"); })
      .then(function(ok){
        if (!ok) return;                      // ⚠️ 落盘失败 → **不上报**
        // ⚠️ **只带 device_id，不带 item_count**（§12：否则对外承诺是假的）
        track.track("analytics_toggle", { enabled: next }, { force: true, omitItemCount: true });
        self.render();
      });
  },

  /* ---------------- 识别密钥（PRD §5.5 / §14.6） ---------------- */

  /**
   * 密钥输入（**只进草稿**，要按「保存」才生效）。
   * ⚠️ **输入过程中不 `setData` 回写 `value`** —— 小程序 input 的 `setData` 回写会让
   * **中文输入法组合态光标跳到末尾**（添加页踩过同一个坑，见 `pages/add/index.js` 文件头）。
   * → 草稿存在**页面实例**上，保存时才读。
   */
  onAiKeyInput(e){
    this.aiKeyDraft = e.detail.value;
  },

  /** 保存密钥（**只落设备本地**；格式不对必须给**可读**提示，不得静默失败）。 */
  onSaveAiKey(){
    const r = ai.setKey(this.aiKeyDraft);
    if (!r.ok){
      const L = i18n.ns("settings");
      const msg = r.msg === "empty" ? i18n.t("toast.aiKeyEmpty")
                : (r.msg === "format" ? i18n.t("toast.aiKeyInvalid")
                : i18n.t("toast.aiKeyWriteFailed"));
      wx.showToast({ title: msg, icon: "none", duration: 2000 });
      return;
    }
    this.aiKeyDraft = "";
    wx.showToast({ title: i18n.t("toast.aiKeySaved"), icon: "none" });
    this.render();
  },

  /** 清除密钥（**一键清除**；清完立刻回到「未配置」状态）。
   *  ⚠️ **必须核对真实清除结果**（CR-009）：底层同步删除可能抛错 ——
   *    旧实现忽略 `clearKey()` 的返回值，失败也提示「已清除」= 界面说了一件没发生的事。
   *    失败时提示重试，且 `render()` 回读真实配置状态（仍是「已配置」）。 */
  onClearAiKey(){
    // ⚠️ **未配置时不得谎报「已清除」**（r29）——
    //   根本没有密钥可清 → 界面说了一件没发生的事。与原型同一分支。
    if (!ai.hasKey()){
      wx.showToast({ title: i18n.t("toast.aiKeyNone"), icon: "none" });
      return;
    }
    const cleared = ai.clearKey();          // 返回「密钥是否真的不在了」
    this.aiKeyDraft = "";
    this.setData({ aiKeyInputValue: "" });
    if (!cleared){
      wx.showToast({ title: i18n.t("toast.aiKeyClearFailed"), icon: "none", duration: 2000 });
      this.render();                        // 回读真实状态：仍显示「已配置」
      return;
    }
    wx.showToast({ title: i18n.t("toast.aiKeyCleared"), icon: "none" });
    this.render();
  },

  /* ---------------- 阈值 ---------------- */

  onTapThreshold(e){
    const n = Number(e.currentTarget.dataset.n);
    if (storage.THRESHOLD_SET.indexOf(n) < 0) return;
    const self = this;
    const from = core.getDB().threshold;
    storage.commit(function(){
      const db = core.getDB();
      db.threshold = n;
      return storage.save(db);
    }, function(){ return i18n.fmt(i18n.t("toast.thresholdChanged"), { n: n }); })
      .then(function(ok){
        if (!ok) return;
        track.track("threshold_change", { from: from, to: n });
        self.render();
      });
  },

  /* ---------------- 数据 ---------------- */

  onGoCategory(){
    wx.navigateTo({ url: "/pages/category/index" });
  },

  /** 导出（**用户主动触发**；导出内容只在本机剪贴板）。
   *
   * ⚠️ **隐私链路（DoD 52 v1.0 方案 A）** —— 剪贴板是**隐私接口**（官方用词「剪切板」）：
   *   ① 必须在调 `wx.setClipboardData` **之前**先过 `wx.requirePrivacyAuthorize`，
   *      且**必须等它 resolve 之后**再调剪贴板接口（**不得并发调、不得直接调**）；
   *   ② reject 时**必须给可读提示**（**不得静默失败**）——
   *      真实原因多半是后台《小程序用户隐私保护指引》**未声明「剪切板」**（errno 112）→ **重试没用**；
   *   ③ v1.0 **不注册** `wx.onNeedPrivacyAuthorization`（那是 v1.1 方案 B，见 §14.3「方案 A / B 裁决」）。
   *
   * ⚠️ **为什么按钮上还要带 `open-type="agreePrivacyAuthorization"`**：
   *   用户主动点它 → 官方「**已轻触即免注册**」例外成立 → 授权这一步**当场就满足**，
   *   `requirePrivacyAuthorize` 于是**立即 resolve**（不弹窗）→ 剪贴板接口放行。
   */
  onExport(){
    const self = this;
    this._privacyRejected = false;            // 每次动作重新计一条 toast（不变量 10：同一动作只允许一条 toast）
    wx.requirePrivacyAuthorize({
      success: function(){ self.copyExport(); },
      fail: function(){ self.toastPrivacyRejected(); }
    });
  },

  /** 真正写剪贴板（**只在隐私授权通过之后**才走这里）。 */
  copyExport(){
    const L = i18n.ns("settings");
    const payload = core.exportPayload();
    const count = core.getDB().items.length;
    wx.setClipboardData({
      data: payload,
      success: function(){
        track.track("data_export", { count: count });
        wx.showToast({ title: L.exportDone, icon: "none" });
      },
      fail: function(){
        wx.showToast({ title: L.exportFail, icon: "none" });
      }
    });
  },

  /** 同意按钮的结果回调（DoD 52②）。
   *  ⚠️ **v1.0 方案 A 下没有 resolve 可调**（不注册监听 → **没有回调可 resolve**）
   *     → 这里只**记录**用户的选择；导出本体走 `onExport` 里的 `requirePrivacyAuthorize`。
   *  ⚠️ **不得在这里再导一次**（会与 `onExport` 的路径重复 → 同一动作写两次剪贴板）。
   */
  onAgreePrivacy(res){
    this.privacyEvent = (res && res.event) ? res.event : "";
    if (this.privacyEvent === "disagree") this.toastPrivacyRejected();
  },

  /** 隐私授权被拒 → **可读提示**（不得静默失败），且**同一动作只弹一条**。 */
  toastPrivacyRejected(){
    if (this._privacyRejected) return;        // ⚠️ 拒绝事件与 requirePrivacyAuthorize 的 fail 可能**同时**到 → 只弹一条
    this._privacyRejected = true;
    wx.showToast({ title: i18n.ns("settings").privacyRejected, icon: "none", duration: 2000 });
  },

  /** 清空全部数据（**二次确认**；连 `_corrupted` 副本一起删）。
   *  ⚠️ **按真实删除结果如实提示**（CR-009）：主键删成但附属键有残留 → 「部分未能清除」，
   *    重试入口就是**再次点击清空**（`clearAll` 幂等：主键已不在则只清残留）；
   *    主键删除失败 → 原数据完好，只报失败，不埋点、不谎报「已清空」。 */
  onClear(){
    const self = this;
    const L = i18n.ns("settings");
    wx.showModal({
      title: i18n.ns("common").confirmClearTitle,
      // ⚠️ **确认框用它自己的文案**（`confirmClearBody`）→ 里面写明「不可恢复，也暂时无法从导出的文件找回」
      //   （DoD 61③：删除是**单向门**）；**不要**用行内提示 `clearHint` 顶替（那是「清除缓存不会删数据」那一句）。
      content: i18n.ns("common").confirmClearBody,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;
        const count = core.getDB().items.length;
        storage.clearAll().then(function(result){
          if (!result.mainDeleted){
            wx.showToast({ title: i18n.t("toast.clearFailed"), icon: "none", duration: 2000 });
            return;                         // 主键没删成：数据还在，什么都不谎报
          }
          if (!result.ok){
            wx.showToast({ title: i18n.t("toast.clearPartial"), icon: "none", duration: 2000 });
            self.render();                  // 主库已清，界面回到空态；残留键等用户重试
            return;
          }
          track.track("data_clear", { count: count });
          wx.showToast({ title: i18n.t("toast.cleared"), icon: "none" });
          self.render();
        });
      }
    });
  },

  /** 载入示例数据（**追加**，绝不覆盖用户数据）。 */
  onLoadDemo(){
    const self = this;
    const L = i18n.ns("settings");
    wx.showModal({
      title: L.demoLoadBtn,
      content: L.demoConfirm,
      success: function(res){
        if (!res.confirm) return;
        const added = core.buildSeed().map(function(it){ return Object.assign({}, it, { demo: true }); });
        storage.commit(function(){
          const db = core.getDB();
          db.items = added.concat(db.items);
          core.applySeedDemo();
          return storage.save(db);
        }, function(){ return i18n.fmt(L.demoLoaded, { n: added.length }); })
          .then(function(ok){ if (ok) self.render(); });
      }
    });
  },

  /** 移除示例数据（**只删 `demo: true` 的物品**，绝不碰用户自己的数据）。 */
  onRemoveDemo(){
    const self = this;
    const L = i18n.ns("settings");
    const n = core.getDB().items.filter(function(x){ return x.demo === true; }).length;
    if (!n){ wx.showToast({ title: L.demoNone, icon: "none" }); return; }
    wx.showModal({
      title: L.demoRemoveBtn,
      content: L.demoRemoveConfirm,
      success: function(res){
        if (!res.confirm) return;
        storage.commit(function(){
          const db = core.getDB();
          db.items = db.items.filter(function(x){ return x.demo !== true; });
          return storage.save(db);
        }, function(){ return i18n.fmt(L.demoRemoved, { n: n }); })
          .then(function(ok){ if (ok) self.render(); });
      }
    });
  },

  onTogglePrivacy(){
    this.setData({ privacyOpen: !this.data.privacyOpen });
  }
});
