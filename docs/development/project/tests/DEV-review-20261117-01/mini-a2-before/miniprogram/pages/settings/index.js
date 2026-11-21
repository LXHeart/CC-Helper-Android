/**
 * P4 应用设置中心（D-208 / D-210 · T-project-004）
 * ============================================================================
 * **本页是「统一应用设置中心」**（D-210）：按**模块分组**，一次只显示一个分组。
 *   - 分组 chips：保质期 / 记账 / 待办 / 瘦了么 / 通用；
 *   - `?focus={expiry|ledger|todo|weight|common}` 直达对应分组（IF-project-02；
 *     **未带或未知值落默认分组，不报错**）；
 *   - 切分组 = **不换页**（页面栈保活 · 方案 A / D-213）→ 来源页的筛选 / tab / 滚动 / 草稿原样。
 *
 * ⚠️ **共用项只此一份**（D-210）：识别密钥 / 使用数据 / 隐私说明 / 版本 / 全量数据管理
 *   **只在「通用」组**维护一次 → 各模块不再各设一份。
 *   记账与瘦了么的**业务设置**保留为**中心子页**（`pages/ledger/settings` / `pages/weight/settings`），
 *   子页只放业务项（「去应用设置」入口已删）。
 *
 * ⚠️ **「使用数据」开关是隐私透明度的唯一实质手段** —— 关掉后不再上报任何功能使用统计，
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
/* ⚠️ **待办存储**（T-project-004）：待办组要显示**本机条数**、并能**清空待办**
   （只清待办范围 · todo F-07「清空粒度」行）。 */
const todoStore = require("../../utils/todo-store.js");
/* ⚠️ **瘦了么语音交接的临时值**（T-project-004 · IF-project-03）：全量清空后必须失效
   （「还没保存的体重」绝不能被清空动作之外的东西带出去）。 */
const weightHandoff = require("../../utils/weight-handoff.js");

/**
 * 分组键（**同时是 `?focus=` 的合法值** · IF-project-02）。
 * ⚠️ **顺序 = chips 的显示顺序**（保质期 → 记账 → 待办 → 瘦了么 → 通用）。
 */
const GROUP_KEYS = ["expiry", "ledger", "todo", "weight", "common"];
/**
 * 默认分组（**未带 `focus` / 传了未知值**时落这里 · IF-project-02「未带或未知值落默认分组，不报错」）。
 * ⚠️ **取「通用」**：原型 `mp-app-settings` 的 `focusGroup()` 对未知分组也落到**通用·识别**；
 *   且通用组正是各模块「去设置」入口（`?focus=common`）指向的那一组
 *   → 参数写错时用户仍停在正确的地方。
 */
const DEFAULT_GROUP = "common";

/** `?focus=` 的值 → 合法分组键（**未知值落默认组，不报错**）。 */
function normalizeGroup(raw){
  const key = String(raw == null ? "" : raw).trim();
  return GROUP_KEYS.indexOf(key) >= 0 ? key : DEFAULT_GROUP;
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
    /** 当前分组（**页面状态**：切组不换页 → 来源页保活）。 */
    focus: DEFAULT_GROUP,
    /** 分组 chips（`{key,label,on}`）。 */
    groups: [],
    /** 各分组是否渲染（**一次只渲染一个分组** · D-210「子页先回中心对应分组」）。 */
    showExpiry: false,
    showLedger: false,
    showTodo: false,
    showWeight: false,
    showCommon: false,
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
    privacyDetail: [],
    /** 待办组：条数行（**四态** —— 读不出来是错误态，**不是「0 条」**）。 */
    todoLoading: true,
    todoReadFailed: false,
    todoCountText: "",
    /** 本机待办总条数（清空确认框要写明「全部 N 条」）。 */
    todoTotal: 0,
    /**
     * ⚠️ **本机确实没有待办**（R-2）—— **读成功了、且一条都没有**才为 true。
     * ⚠️ **读不出来时必须为 false**（`todoReadFailed`）：那不是「没有待办」，
     *   那是「读不出来」→ 此时**不许**把清空入口置灰（用户恰恰需要它来清掉损坏数据）。
     */
    todoEmpty: false,
    /** 全量清空的完成状态（**只有全部成功才有**）。 */
    clearDone: "",
    /** 全量清空的失败明细（**有失败项时不显示完成状态**）。 */
    clearFailures: []
  },

  onLoad(query){
    this.setData({ L: i18n.ns("settings") });
    // ⚠️ **`?focus=` 直达**（IF-project-02）：未知值 / 未带 → 落**默认分组**，**不报错**。
    this.focus = normalizeGroup(query && query.focus);
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onShow(){
    fmt.setNavTitle("settings.title");
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213）：全仓已无 tab 页 → 框架不再挂载 TabBar
    //   → 原来的「同步选中态」是**空操作**（那个 API 恒返回 null）→ 直接删。
    // ⚠️ **本设置页已重写为「统一应用设置中心」**（T-project-004）：分组由 `this.focus` 决定，
    //   **onShow 不得重置它**（从子页返回时必须回到**同一个分组** · D-210）。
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
    const L = i18n.ns("settings");
    // ⚠️ **示例数据入口按包版本决定**（develop / trial 才渲染）
    let envVersion = "develop";
    try{
      const info = wx.getAccountInfoSync();
      envVersion = (info && info.miniProgram && info.miniProgram.envVersion) || "develop";
    }catch(e){}
    const focus = this.focus || DEFAULT_GROUP;
    this.setData({
      loading: false,
      focus: focus,
      groups: [
        { key: "expiry", label: L.groupExpiry, on: focus === "expiry" },
        { key: "ledger", label: L.groupLedger, on: focus === "ledger" },
        { key: "todo", label: L.groupTodo, on: focus === "todo" },
        { key: "weight", label: L.groupWeight, on: focus === "weight" },
        { key: "common", label: L.groupCommon, on: focus === "common" }
      ],
      showExpiry: focus === "expiry",
      showLedger: focus === "ledger",
      showTodo: focus === "todo",
      showWeight: focus === "weight",
      showCommon: focus === "common",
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
    // ⚠️ **待办条数只在待办组可见时读**（其余分组不必付这次读盘）。
    if (focus === "todo") this.loadTodo();
  },

  /* ---------------- 分组切换 ---------------- */

  /**
   * 切分组（**不换页** → 来源页仍在页面栈里保活 · 方案 A / D-213）。
   * ⚠️ **未知分组值直接忽略**（不许把页面切到一个不存在的分组）。
   */
  onSelectGroup(e){
    const key = e.currentTarget.dataset.key;
    if (GROUP_KEYS.indexOf(key) < 0) return;
    this.focus = key;
    this.render();
  },

  /* ---------------- 待办组（D-167 · view-id `mp-todo-export`） ---------------- */

  /**
   * 读本机待办条数（**四态** · todo F-07 异常表）。
   * ⚠️ **读不出来 ≠ 「0 条」** → 独立的错误态（**不复用空态文案** —— 说「没有」= 谎报）。
   */
  loadTodo(){
    const self = this;
    const L = i18n.ns("settings");
    this.setData({ todoLoading: true, todoReadFailed: false });
    todoStore.loadState().then(function(res){
      if (todoStore.isReadError(res.state)){
        self.setData({ todoLoading: false, todoReadFailed: true, todoCountText: "", todoTotal: 0, todoEmpty: false });
        return;
      }
      const tasks = res.tasks || [];
      let done = 0;
      for (let i = 0; i < tasks.length; i++){
        if (tasks[i] && tasks[i].done === true) done++;
      }
      const text = done > 0
        ? i18n.fmt(L.todoCountWithDone, { n: tasks.length, m: done })
        : i18n.fmt(L.todoCount, { n: tasks.length });
      // ⚠️ **`todoEmpty` 只在「读成功且一条都没有」时为 true**（R-2）——
      //   空库时清空入口置灰（别让用户点一个必然无意义的动作）。
      self.setData({ todoLoading: false, todoReadFailed: false, todoCountText: text,
                     todoTotal: tasks.length, todoEmpty: tasks.length === 0 });
    }).catch(function(){
      self.setData({ todoLoading: false, todoReadFailed: true, todoCountText: "", todoTotal: 0, todoEmpty: false });
    });
  },

  /** 待办组 → **导出执行页**（`pages/todo/export` 保留；本任务不改那一页）。 */
  onGoTodoExport(){
    wx.navigateTo({ url: "/pages/todo/export" });
  },

  /**
   * 清空待办（**只清待办范围** · todo F-07「清空粒度」行）。
   * ⚠️ **二次确认**（清理类操作一律二次确认）。
   * ⚠️ **文案必须与「清空全部数据」区分开范围**（两者的键不同、影响不同、恢复方式不同）。
   * ⚠️ **本机确实没有待办 → 不弹确认框、不假装清过**（R-2 · 与 ledger F-06-AC-08 同一口径）：
   *   界面上那个入口此时是**置灰**的；这里是**兜底**（行仍绑着 tap，防手滑 / 防外部调用）。
   */
  onClearTodo(){
    const self = this;
    const L = i18n.ns("settings");
    if (this.data.todoEmpty){
      wx.showToast({ title: L.todoClearEmptyHint, icon: "none", duration: 2000 });
      return;
    }
    wx.showModal({
      title: L.todoClearTitle,
      content: i18n.fmt(L.todoClearBody, { n: this.data.todoTotal }),
      confirmText: i18n.ns("common").confirm,
      cancelText: i18n.ns("common").cancel,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;                 // ⚠️ 取消 → 什么都不动
        todoStore.clear().then(function(cleared){
          // ⚠️ **变量不叫 `ok`**：`todoStore.clear()` **不会**像 `storage.commit()` 那样自己弹提示
          //   → 失败时**必须由本页给一条可读提示**（界面不许说谎 · F-07-AC-07）。
          if (!cleared){
            wx.showToast({ title: L.todoClearFailed, icon: "none", duration: 2000 });
            return;
          }
          self.invalidateSessionState();
          wx.showToast({ title: L.todoCleared, icon: "none" });
          self.loadTodo();
        }).catch(function(){
          wx.showToast({ title: L.todoClearFailed, icon: "none", duration: 2000 });
        });
      }
    });
  },

  /* ---------------- 业务子页（记账 / 瘦了么） ---------------- */

  /**
   * 记账组 → **业务子页**（子页只放业务项；共用项回到中心通用组）。
   * ⚠️ **先记住分组** → 从子页返回时落在**同一个分组**（D-210「子页先回中心对应分组」）。
   */
  onGoLedgerSettings(){
    this.focus = "ledger";
    wx.navigateTo({ url: "/pages/ledger/settings" });
  },

  /** 瘦了么组 → **业务子页**（同上）。 */
  onGoWeightSettings(){
    this.focus = "weight";
    wx.navigateTo({ url: "/pages/weight/settings" });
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

  /**
   * 真正写剪贴板（**只在隐私授权通过之后**才走这里）。
   * ⚠️ **App 组合备份（12 键 · IF-project-01）** —— 走 `storage.exportBackup()`：
   *   **不自己拼 JSON**（拼一份 = 与存储信封迟早漂）；**失败必须给失败提示**，
   *   **绝不弹「已导出」**（那会让用户拿着一份「备份里没有待办」的文件去换机 → 待办静默丢失）。
   */
  copyExport(){
    const L = i18n.ns("settings");
    const self = this;
    storage.exportBackup(Date.now()).then(function(res){
      if (!res || !res.ok){
        // ⚠️ **两种失败形态分开说**（`reason`）：待办读不出来 / 导出本身失败。
        const msg = (res && res.reason === "todoReadFailed") ? L.exportFailTodo : L.exportFail;
        wx.showToast({ title: msg, icon: "none", duration: 2000 });
        return;                       // ⚠️ 失败 → **不写剪贴板、不埋点、不给成功反馈**
      }
      const count = core.getDB().items.length;
      wx.setClipboardData({
        data: res.json,
        success: function(){
          track.track("data_export", { count: count });
          // ⚠️ **本机没有待办也是成功**（合法空态）→ 如实说明「导出成功，但里面没有待办」。
          wx.showToast({ title: (res.todoState === "empty") ? L.exportDoneNoTodo : L.exportDone, icon: "none" });
        },
        fail: function(){
          wx.showToast({ title: L.exportFail, icon: "none" });
        }
      });
    }).catch(function(){
      wx.showToast({ title: L.exportFail, icon: "none", duration: 2000 });
    });
  },

  /** 同意按钮的结果回调（DoD 52②）。
   * ⚠️ **v1.0 方案 A 下没有 resolve 可调**（不注册监听 → **没有回调可 resolve**）
   *     → 这里只**记录**用户的选择；导出本体走 `onExport` 里的 `requirePrivacyAuthorize`。
   * ⚠️ **不得在这里再导一次**（会与 `onExport` 的路径重复 → 同一动作写两次剪贴板）。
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

  /** 清空全部数据（**二次确认**；覆盖四模块 + 共享密钥 + 会话临时态）。
   *  ⚠️ **按真实删除结果如实提示**（CR-009）：主键删成但附属键有残留 → 「部分未能清除」，
   *    **不显示完成状态**，改显示失败明细与重试（重试入口就是**再次点击清空**，`clearAll` 幂等）；
   *    主键删除失败 → 原数据完好，只报失败，不埋点、不谎报「已清空」。 */
  onClear(){
    const self = this;
    const L = i18n.ns("settings");
    wx.showModal({
      title: i18n.ns("common").confirmClearTitle,
      // ⚠️ **确认框用它自己的文案**（`confirmClearBody`）→ 里面写明「不可恢复，也暂时无法从导出的文件找回」
      //   （DoD 61③：删除是**单向门**）；**不要**用行内提示 `clearHint` 顶替（那是「清除缓存不会删数据」那一句）。
      // ⚠️ **T-project-004**：文案已扩到**四模块 + 共享密钥 + 会话临时态**的全量范围（expiry F-07-AC-11）。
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
          const failures = result.failures || [];
          if (!result.ok || failures.length){
            // ⚠️ **有失败项 → 绝不显示完成状态**（界面说「已清空」= 说谎 · expiry F-07-AC-12~14）。
            self.setData({
              clearDone: "",
              clearFailures: failures.map(function(k){ return { name: self.failureLabel(k) }; })
            });
            // ⚠️ **toast 沿用既有口径**（`toast.clearPartial`：明说「部分未能清除」+ 重试入口）。
            wx.showToast({ title: i18n.t("toast.clearPartial"), icon: "none", duration: 2000 });
            self.render();                  // 主库已清，界面回到空态；残留键等用户重试
            return;
          }
          track.track("data_clear", { count: count });
          self.invalidateSessionState();
          self.setData({ clearDone: L.clearDone, clearFailures: [] });
          wx.showToast({ title: i18n.t("toast.cleared"), icon: "none" });
          self.render();
        });
      }
    });
  },

  /** 失败键名 → 人话标签（**只给键名，绝不给任何数据内容 / 密钥**）。 */
  failureLabel(key){
    const L = i18n.ns("settings");
    if (key === storage.LS_KEY) return L.clearFailMain;
    if (key === storage.PREFS_KEY) return L.clearFailPrefs;
    if (key === storage.CORRUPTED_KEY) return L.clearFailCorrupted;
    if (key === ai.KEY_STORAGE) return L.clearFailKey;
    if (key === todoStore.TODO_KEY) return L.clearFailTodo;
    return String(key);
  },

  /**
   * 让**本次会话**里残留的临时态失效（清空待办 / 全量清空之后）。
   *
   * ⚠️ **挂接点契约**（T-project-004 定；各模块任务在模块侧实现）：
   *   ① **应用级临时态**（语音识别结果的跨页交接）：本页**直接清**（`globalData` 里拿得到）；
   *   ② **模块级临时态**（瘦了么语音交接值）：走模块自己的 API（`weightHandoff.takePending()`）；
   *   ③ **页面实例上的会话草稿 / 撤销上下文**：待办相关页面实现 `invalidateSessionState()`
   *      时由本页调用；**还没实现时跳过**（不得抛错、不得因此放弃清空）。
   */
  invalidateSessionState(){
    // ⚠️ **`getApp()` 在闸门 / 单测桩里可能不存在** → 必须容错（不许让清空动作因取不到 app 而崩）。
    const app = (typeof getApp === "function") ? getApp() : null;
    if (app && app.globalData){
      app.globalData.todoVoiceFill = null;
      app.globalData.ledgerVoiceFill = null;
      // ⚠️ **「保存后定位」的交接值也要作废**（BUG-QA2-2 同类点）：
      //   它指向一条**刚被清掉的**待办 → 列表页会照着它切 tab + 提示「已移至以后」
      //   → 用户看见一条根本不存在的条目的去向提示（界面说谎）。
      app.globalData.todoLocate = null;
    }
    weightHandoff.takePending();
    // ⚠️ **待办的会话草稿表**（BUG-QA2-2）：草稿表在 `todoStore` 里（模块级）→
    //   **栈外**残留的草稿（页面已卸载、只留在内存里）也必须作废 →
    //   否则清空待办后再进「新建待办」仍显示「继续上一笔草稿」+ 旧标题（F-07-AC-10）。
    todoStore.clearDrafts();
    try{
      if (typeof getCurrentPages === "function"){
        const pages = getCurrentPages();
        for (let i = 0; i < pages.length; i++){
          const p = pages[i];
          // ⚠️ **不许调自己**（R-1 修复轮实测）：**本页也在页面栈里** →
          //   自己调自己 → 每层都重跑一遍失效逻辑 → 递归到栈溢出（几千层）。
          //   轻则白跑几千层；**重则把「清空全部数据」卡住十几秒**（每一层都跟着
          //   重画一遍栈内页面的表单）→ 用户以为界面死了。
          if (!p || p === this) continue;
          if (typeof p.invalidateSessionState === "function"){
            try{ p.invalidateSessionState(); }catch(e){}
          }
        }
      }
    }catch(e){}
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
