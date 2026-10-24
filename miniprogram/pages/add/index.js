/**
 * P2 添加物品（PRD §5.2）
 * ============================================================================
 * **三组到期日**（§6.1.6 / r24）：「生产日期 + 保质期」/「开封日期 + 开封后期限」/「直填到期日」，
 * **三组平级**，保存时对已填各组取**最早者**。
 *
 * ⚠️ **切换录入方式不清空其他组的已填值**（§5.2 F2.4）：
 *   三组的值都在表单状态里，切换只控制**渲染哪一组** → 零破坏、不需要二次确认。
 *
 * ⚠️ **半组必须拦截**（§6.4）：有日期无期限 / 有期限无日期 → 行内逐字提示。
 *   判据**只用 L1 的 `groupComplete` / `groupHasValue` / `isHalfGroup`**（§7.1 唯一一份）。
 *
 * ⚠️ **数字范围校验由 JS 承担**（§14.4「input 的 min/max/step」行）：
 *   小程序 input **没有** `min`/`max`/`step`（照搬会被静默忽略）→
 *   1–9999 的整数校验**必须**写在保存逻辑里；且 `e.detail.value` 是**字符串** → 比较前 `Number()`。
 *
 * ⚠️ **输入框是受控组件**：小程序 input 的 `setData` 回写 `value` 会让**中文输入法组合态光标跳到末尾**。
 *   → 输入过程中**不**回写 `value` 到 data（只读、不改），保存时再取值。
 *
 * ⚠️ **保存失败不跳页、不清空表单**（§14.4 ① / DoD 60）：
 *   写盘失败 → 提示「保存失败，请重试」，**表单内容原样保留**，用户可直接重试。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const cal = require("../../utils/calendar.js");
const i18n = require("../../i18n/index.js");
/* ⚠️ **识别通道**（PRD §5.2 F2.7 / F2.8 / §14.6 · r27）——
   **设备直连 MiniMax**（零云函数，DoD 97）；密钥由用户自己在设置页配置、存在设备本地（DoD 98）。 */
const ai = require("../../utils/ai.js");

Page({
  data: {
    loading: true,
    L: {},
    /** 分类 chips。 */
    cats: [],
    /** 是否编辑态。 */
    editing: false,
    /** 表单值（**输入过程中不回写**，见文件头说明）。 */
    form: { cat: "", name: "", prod: "", shelfVal: "", shelfUnit: "m",
             openDate: "", openVal: "", openUnit: "m", directExpiry: "" },
    /** 当前录入方式：shelf / open / direct。 */
    mode: "shelf",
    /** 行内错误提示（键：cat/name/prod/shelf/open/direct/form）。 */
    err: {},
    /** 语音 / 图片识别填入的字段（标来源）。 */
    fromVoice: {},
    /**
     * ⚠️ **当前识别来源**："voice" | "ocr" | ""（PRD §5.2 F2.8.3）
     * —— **来源是「这一次动作」的属性，不是字段的属性** → 由页面层记录，
     * **不进 L1 解析器**（`applyVoiceToForm` 只管「只填空字段」）。
     */
    fromSource: "",
    /** 日历。 */
    calOpen: false,
    calTarget: "",
    calYear: 2026,
    calMonth: 0,
    calTitle: "",
    calCells: [],
    calPrev: true,
    calNext: true,
    /** 星期表头（**文案走 i18n**，不写在 WXML 里）。 */
    weekdays: [],
    /** 语音示例浮层。 */
    voiceSheet: false,
    /** 录音态。 */
    recording: false,
    /** 语音「识别中…」波纹（**6 个**，逐个延迟 → 代替 `:nth-child(n)`）。 */
    waveBars: [],
    /** 语音结果浮层。 */
    voiceResult: null,
    /** 图片识别「识别中…」。 */
    ocrBusy: false,
    /** 图片识别结果浮层。 */
    ocrResult: null,
    /** 新建分类的内联输入。 */
    newCatOpen: false,
    newCatName: "",
    /** 编辑态下「多组同填」的提示。 */
    multiGroupHint: false,
    /** 连续录入模式（§3.1 / DoD 41）：决定是否显示「完成并返回首页」出口。 */
    continuousMode: false,
    /** 连续录入：上次用过的保质期建议。 */
    suggestText: "",
    suggestVal: "",
    suggestUnit: "m"
  },

  onLoad(query){
    const L = i18n.ns("add");
    this.setData({ L: L });
    // ⚠️ **6 个波纹，逐个延迟 0.1s**（原型是 `.wave i:nth-child(2)…(7)`，
    //   WXSS 不支持带参数的伪类 → 改成 `wx:for` + `animation-delay`，§14.4）
    const waveBars = [];
    for (let i = 0; i < 6; i++) waveBars.push({ i: i, delay: (i * 0.1).toFixed(1) });
    this.setData({ waveBars: waveBars });
    this.editingId = (query && query.id) || "";
    this.from = (query && query.from) || "fab";
    getApp().globalData.ready.then(() => this.init());
  },

  onShow(){
    const tb = this.getTabBar && this.getTabBar();
    if (tb && tb.hide) tb.hide();      // 添加页不是 tabBar 页 → 无底部导航
  },

  init(){
    const db = core.getDB();
    const L = i18n.ns("add");
    const form = Object.assign({}, core.blankForm());
    let mode = "shelf";
    let editing = false;

    if (this.editingId){
      const it = db.items.filter(function(x){ return x.id === this.editingId; }, this)[0];
      if (it){
        editing = true;
        form.cat = it.cat;
        form.name = it.name;
        form.prod = it.prod || "";
        form.shelfVal = it.shelfVal === undefined || it.shelfVal === null ? "" : String(it.shelfVal);
        form.shelfUnit = it.shelfUnit || "m";
        form.openDate = it.openDate || "";
        form.openVal = it.openVal === undefined || it.openVal === null ? "" : String(it.openVal);
        form.openUnit = it.openUnit || "m";
        form.directExpiry = it.directExpiry || "";
        // ⚠️ **编辑态的录入方式推断规则**（§5.2 F2.4，写死）：
        //   只填直填组 → 直填；只填开封组 → 按开封日期；**其余（含多组同填）→ 按生产日期**。
        const hasShelf = core.groupComplete(form.prod, form.shelfVal);
        const hasOpen = core.groupComplete(form.openDate, form.openVal);
        const hasDirect = !!core.validDirectExpiry(form.directExpiry);
        if (hasDirect && !hasShelf && !hasOpen) mode = "direct";
        else if (hasOpen && !hasShelf && !hasDirect) mode = "open";
        else mode = "shelf";
        this.multiGroup = (hasShelf && (hasOpen || hasDirect)) || (hasOpen && hasDirect);
      }
    } else {
      // 连续录入模式 → 预填上次的分类（§3.1 / DoD 41）
      if (db.continuousMode !== false && db.lastCategory) form.cat = db.lastCategory;
    }

    this.setData({
      loading: false,
      editing: editing,
      form: form,
      mode: mode,
      cats: this.buildCats(form),
      multiGroupHint: !!this.multiGroup,
      // ⚠️ **连续录入模式开关（§3.1 / DoD 41）** —— 「完成并返回首页」是**连续录入时唯一的离开路径**，
      //   所以模式关着时**不得显示**它（原型：`!editing && DB.continuousMode !== false` 才渲染）。
      continuousMode: db.continuousMode !== false,
      weekdays: i18n.ns("common").weekdays.split(","),
      err: {},
      fromVoice: {}
    });
    wx.setNavigationBarTitle({ title: editing ? L.titleEdit : L.title });
    this.renderSuggest();
    // 埋点：进入添加页（§12）
    track.track("add_start", {
      from: this.editingId ? "edit" : "fab",
      last_category: form.cat || ""
    });
  },

  /** 分类 chips（含「+ 添加分类」）。
   *  ⚠️ 可传入 `f`（要渲染的表单）：`init()` 的 setData 里，`this.data.form` 还是**旧值**
   *     （setData 的参数在执行前求值）→ 不传参时编辑态 / 连续录入预填的 chip **不会高亮**（r37 修）。 */
  buildCats(f){
    const db = core.getDB();
    const cats = db.categories.slice().sort(function(a, b){ return (a.order || 0) - (b.order || 0); });
    const fd = f || this.data.form;
    return cats.map(function(c){
      return { id: c.id, name: fmt.catName(c), on: c.id === fd.cat };
    });
  },

  /** 保质期建议（**来源可见**，不自动填 —— §16.1「到期日算错比不录入更糟」）。 */
  renderSuggest(){
    const db = core.getDB();
    const catId = this.data.form.cat;
    const s = core.lastShelfOf(catId);
    if (!s) { this.setData({ suggestText: "", suggestVal: "", suggestUnit: "m" }); return; }
    const cat = db.categories.filter(function(x){ return x.id === catId; }, this)[0];
    const L = i18n.ns("add");
    const U = i18n.ns("unit");
    const txt = i18n.fmt(L.suggestTemplate, {
      item: s.name || fmt.catName(cat),
      shelf: fmt.shelfText(s.v, s.u, U),
      rel: core.relDays(s.at)
    });
    this.setData({
      suggestText: txt,
      suggestVal: String(s.v),
      suggestUnit: s.u || "m"
    });
  },

  /* ---------------- 输入 ---------------- */

  onNameInput(e){
    this.setData({ "form.name": e.detail.value });
  },

  onShelfValInput(e){
    this.setData({ "form.shelfVal": e.detail.value });
  },

  onOpenValInput(e){
    this.setData({ "form.openVal": e.detail.value });
  },

  onTapCat(e){
    const id = e.currentTarget.dataset.id;
    this.setData({ "form.cat": id, "err.cat": "" });
    this.setData({ cats: this.buildCats() });
    this.renderSuggest();
  },

  onTapUnit(e){
    const which = e.currentTarget.dataset.which;      // shelf / open
    const u = e.currentTarget.dataset.u;
    if (which === "shelf") this.setData({ "form.shelfUnit": u, "err.shelf": "" });
    else this.setData({ "form.openUnit": u, "err.open": "" });
  },

  /** 切换录入方式（**不清空其他组的值**）。 */
  onTapMode(e){
    const m = e.currentTarget.dataset.mode;
    if (!m || m === this.data.mode) return;
    this.setData({ mode: m });
  },

  /* ---------------- 日历 ---------------- */

  onOpenCal(e){
    const target = e.currentTarget.dataset.target;
    const f = this.data.form;
    const cur = target === "prod" ? f.prod : (target === "open" ? f.openDate : f.directExpiry);
    const base = cur ? core.fromISO(cur) : core.today();
    const y = Math.min(Math.max(base.getFullYear(), cal.MIN_YEAR), cal.MAX_YEAR);
    const m = base.getMonth();
    this.openCalFor(target, y, m);
  },

  openCalFor(target, y, m){
    const f = this.data.form;
    const selected = target === "prod" ? f.prod : (target === "open" ? f.openDate : f.directExpiry);
    // ⚠️ **生产 / 开封目标拒绝未来日期；直填目标允许未来**（§5.2 F2.2 / §6.1.6）
    const allowFuture = (target === "direct");
    this.setData({
      calOpen: true,
      calTarget: target,
      calYear: y,
      calMonth: m,
      calTitle: y + "-" + String(m + 1).padStart(2, "0"),
      calCells: cal.monthCells(y, m, { selectedISO: selected, allowFuture: allowFuture }),
      calPrev: cal.canShift(y, m, -1),
      calNext: cal.canShift(y, m, 1)
    });
  },

  onCalShift(e){
    const delta = Number(e.currentTarget.dataset.delta);
    const next = cal.shiftMonth(this.data.calYear, this.data.calMonth, delta);
    this.openCalFor(this.data.calTarget, next.year, next.month);
  },

  onCalPick(e){
    const iso = e.currentTarget.dataset.iso;
    if (!iso) return;
    const cell = this.data.calCells.filter(function(c){ return c.iso === iso; }, this)[0];
    if (cell && cell.disabled) return;
    const target = this.data.calTarget;
    if (target === "prod") this.setData({ "form.prod": iso, "err.prod": "", "err.shelf": "" });
    else if (target === "open") this.setData({ "form.openDate": iso, "err.open": "" });
    else this.setData({ "form.directExpiry": iso, "err.direct": "" });
    this.setData({ calOpen: false });
  },

  onClearDate(e){
    const target = e.currentTarget.dataset.target;
    if (target === "prod") this.setData({ "form.prod": "", "err.prod": "" });
    else if (target === "open") this.setData({ "form.openDate": "", "err.open": "" });
    else this.setData({ "form.directExpiry": "", "err.direct": "" });
  },

  onCloseCal(){
    this.setData({ calOpen: false });
  },

  /** 点「点击采用」→ 采用建议的保质期（**来源可见**，用户主动点击才填）。 */
  onApplySuggest(){
    const v = this.data.suggestVal, u = this.data.suggestUnit;
    if (!v) return;
    this.setData({ "form.shelfVal": v, "form.shelfUnit": u, "err.shelf": "" });
  },

  /* ---------------- 语音 ---------------- */

  /** 语音入口 → **先展示示例浮层**（硬前置，§5.2 F2.7.1）。 */
  onVoiceEntry(){
    track.track("voice_example_view");
    this.setData({ voiceSheet: true });
  },

  onCloseVoiceSheet(){
    this.setData({ voiceSheet: false });
  },

  /** 「开始录音」/「跳过示例，直接录」→ 进入录音态。 */
  onStartRecording(e){
    const skipped = e.currentTarget.dataset.skipped === "1";
    this.setData({ voiceSheet: false });
    track.track("voice_record", { skipped_example: skipped });
    // ⚠️ **语音通道未启用时，不得去申请麦克风、更不得开始录音**（§14.6 / DoD 76）——
    //   用户点了录音却什么都没发生、或录完 30 秒才报错，都是「看起来有、实则不可用」
    //   （与 r26 批次⑳⑥ 的「添加页单位选择器整排空白」同一类病）。
    //   → 直接给**准确**的文案，并**保留手填**（不跳页、不清表单、不禁用保存）。
    if (!this.aiEnabled()){
      // ⚠️ **r33（DoD 104⑤）：这次尝试也必须上报** ——
      //   「点了语音却用不了」是最需要被看见的一种失败（用户不会查后台，只会说「这功能点不动」）→
      //   后台必须能数出「多少设备点了语音但没配密钥」。
      this.reportVoice("error", "no_key", "", 0);
      this.showVoiceResult("disabled");
      return;
    }
    // ⚠️ **麦克风权限必须先申请，且拒绝时必须能继续手填**（§14.4 / DoD 76）——
    //   拒绝**不得**禁用保存按钮、**不得**清空已填内容、**不得**卡死流程。
    this.authorizeRecord(skipped);
  },

  /** 申请录音权限（拒绝 → 给「去设置」引导 + 表单仍可手填）。 */
  authorizeRecord(skipped){
    const self = this;
    const L = i18n.ns("add");
    const start = function(){ self.startRecording(); };
    try{
      wx.authorize({
        scope: "scope.record",
        success: start,
        fail: function(){
          // ⚠️ **拒绝路径**：提示 + 引导去设置，**不阻断手填**
          wx.showModal({
            title: L.voicePermissionDenied,
            content: L.voicePermissionGuide,
            confirmText: L.goSetting,
            cancelText: L.cancelBtn,
            success: function(res){
              if (res.confirm){
                wx.openSetting({ complete: function(){ self.setData({ recording: false }); } });
              }
            },
            fail: function(){ self.setData({ recording: false }); }
          });
        }
      });
    }catch(e){ start(); }
  },

  startRecording(){
    const self = this;
    const rec = wx.getRecorderManager();
    // ⚠️ **监听必须先注册、再 start()**（官方示例的顺序，r37 修）——
    //   先 start 后注册在回调极快触发时序上有丢事件风险（onStart 不置位 → 录音态不显示）。
    rec.onStart(function(){ self.setData({ recording: true }); });
    rec.onError(function(err){
      self.setData({ recording: false });
      // ⚠️ **r33（DoD 104①）：本地没录到 → `empty`（「没听清」），不是 `error`** ——
      //   `error` 的语义是「请求或服务失败」（§5.2 F2.7.3）；
      //   压根没录到声音却说「识别失败」= **误诊**（用户会以为服务坏了，从而放弃这个通道）。
      self.reportVoice("empty", "", "", 0);
      self.showVoiceResult("empty");
    });
    rec.onStop(function(res){
      self.setData({ recording: false });
      self.recognize(res);
    });
    // ⚠️ **录音参数照抄官方默认**（§14.4 / 官方口径 OF-10）：
    //   采样率与编码码率必须成对取值，否则**直接录音失败**（不是音质差）。
    rec.start({
      duration: 30000,
      sampleRate: 8000,
      encodeBitRate: 48000,
      numberOfChannels: 2,
      format: "aac",
      audioSource: "voice_recognition"
    });
  },

  onStopRecording(){
    wx.getRecorderManager().stop();
  },

  /**
   * 识别通道是否可用（**用户在设置页配了密钥**）。
   * ⚠️ r27：此前是「云环境已配置且 `wx.cloud.init` 成功」→ 零云函数后**改为看密钥**（DoD 98）。
   */
  aiEnabled(){
    return ai.hasKey();
  },

  /**
   * 音频 → 纯文本（**设备直连 MiniMax**，§14.6）。
   * ⚠️ **用 `wx.uploadFile` 直接传临时文件路径** —— 不再需要 base64
   *   （base64 是云函数时代的老做法：`wx.request` 的 JSON 序列化会毁掉二进制，
   *   但 `wx.uploadFile` 走 multipart，**原文件直接传**，少一次 base64 编解码）。
   */
  recognize(res){
    const self = this;
    // ⚠️ **录音时长**（§12 的 `duration_ms` = 音频时长毫秒）——
    //   `RecorderManager.onStop` 回调自带 `duration`；此前恒上报 0 = **假字段**（后台会读成「时长 0 毫秒」）。
    const duration = Number(res && res.duration) || 0;
    ai.asr(res.tempFilePath, "aac").then(function(r){
      const text = r && r.text;
      // ⚠️ **r33（DoD 104①）：上游返回空文本 = `empty`（「没听清」），不是 `error`** ——
      //   上游**成功返回了**，只是没给字 → 判成「识别失败」是**误诊**（用户会以为服务坏了）。
      //   ⚠️ **r33 前**：这里判成 `error` → 与**同一页面**的 OCR 端判成 `empty` 自相矛盾。
      if (!text){
        self.reportVoice("empty", "", "", duration);
        self.showVoiceResult("empty");
        return;
      }
      self.applyVoice(text, duration);
    }).catch(function(err){
      // ⚠️ **r33（DoD 104③④）：失败必须按原因给因** ——
      //   底层错误码 → 分类（`core.classifyAiError`）→ 用户能看懂的原因与下一步动作。
      //   此前一律「识别失败，请手填」→ 用户**永远不知道自己撞上了没配域名的版本**。
      const kind = core.classifyAiError(err && err.message);
      self.reportVoice("error", kind, "", duration);
      self.showVoiceResult("error", kind);
    });
  },

  /**
   * 语音结果上报（**每次尝试恰好一次** · r33 · DoD 104⑤）。
   * ⚠️ **`err` 只报分类**（枚举闭集）——**绝不报上游返回体 / 错误堆栈 / 密钥 / 识别文本**（DoD 104⑥）。
   * ⚠️ **`duration_ms` 必须是真实采集值**（r29）：失败路径也要报真实时长，
   *   恒报 0 = 假字段（后台读成「时长 0 毫秒」）。
   * @param {string} result   filled / no_field / empty / error
   * @param {string} err      失败原因分类（**仅失败时给**）
   * @param {string} text     识别文本（**只用来算长度，绝不原样上报**）
   * @param {number} duration 音频时长毫秒
   * @param {number} [filled] 实际填入字段数
   */
  reportVoice(result, err, text, duration, filled){
    const p = {
      result: result,
      text_len: text ? String(text).length : 0,
      duration_ms: Number(duration) || 0,
      filled: Number(filled) || 0
    };
    if (err) p.err = err;
    track.track("voice_result", p);
  },

  /**
   * 识别结果 → 回填（**只填空字段、不猜值**，§5.2 F2.7.4）。
   *
   * ⚠️ **r36：语义抽取 + 规则保底**（§16.2 #23 已决 A）——
   *   **主路径**：大模型语义抽取 → `core.normalizeExtracted`（**客户端校验**，F2.7.4 三条底线）；
   *   **兜底路径**：大模型**不可用 / 超时 / 坏结构** → `core.parseVoiceText`（规则解析器）。
   *   两条路径的结果由 `core.mergeExtracted` 合并（**主路径优先，兜底补空**）。
   *
   * ⚠️ **抽取失败 ≠ 识别失败**：ASR 已经成功（用户的话已经听到了）→
   *   抽取失败只是**退回兜底**，**不得**上报 `error`、**不得**报「识别失败」——
   *   否则用户会以为服务坏了 → 放弃语音通道（§5.2 F2.7.3 `error` 的语义是「请求或服务失败」）。
   */
  applyVoice(text, duration){
    const self = this;
    const fallback = core.parseVoiceText(text);
    // ⚠️ **r36 修正（真 bug）**：此前是「**兜底先行 → 先回填 → 再用大模型结果覆盖**」——
    //   那条路走不通：**兜底先把字段占住了**，大模型抽到的更准值**再也填不进去**
    //   （`applyVoiceToForm` 只填空字段）→ 与规格「主路径优先、兜底补空」**正好相反**。
    //   → 改为「**等抽取结算 → 合并 → 一次性回填**」。
    // ⚠️ **一次尝试只回填一次、只上报 1 次** —— 此前回填与上报各发生两次
    //   （兜底一次、合并一次）→ 后台会看到**两条 result 不同的 voice_result**，
    //   且第二条的 `filled` 只数「第二次新填的」→ 计数偏小（r36 修正）。
    const settle = function(parsed){
      const form = Object.assign({}, self.data.form);
      const filled = core.applyVoiceToForm(form, parsed);
      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**
      const result = core.classifyVoiceResult(parsed, filled, !!text);
      // ⚠️ **r33：上报走同一个出口**（`reportVoice`）→
      //   「每次尝试恰好上报 1 次」这条不变量**只有一处实现**（新增路径时不可能漏报或多报）。
      self.reportVoice(result, "", text, duration, filled.length);
      // ⚠️ **根级 `mode` 必须随回填同步**（F2.7.8③ / DoD 74③）——
      //   `applyVoiceToForm` 更新的是 `form.mode`，而 WXML 分段控件渲染的是**根级** `mode`
      //   → 不同步 = 识别到开封/直填组但分段不动、字段不渲染（规格违反，r37 修）。
      self.setData({
        form: form,
        mode: form.mode,
        fromVoice: form.fromVoice || {},
        fromSource: "voice",
        voiceResult: { kind: result, n: filled.length, compound: !!(parsed.compoundShelf || parsed.compoundOpen),
                       text: text || "" }
      });
    };
    // ⚠️ **主路径**：大模型语义抽取 → 客户端校验（F2.7.4 三条底线）→ 与兜底合并（主路径优先、兜底补空）
    ai.extract(text).then(function(r){
      settle(core.mergeExtracted(core.normalizeExtracted(r && r.raw), fallback));
    }).catch(function(err){
      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（ASR 已成功，识别没失败）
      //   → 回落规则解析器的结果并**上报 1 次**（分类按兜底结果算，不谎报）。
      //   保留 `err` 变量引用是为了将来加诊断埋点时不被 lint 判为未使用。
      void err;
      settle(fallback);
    });
  },

  /**
   * 结果浮层（**按失败原因给因** · r33 · DoD 104③）。
   * ⚠️ **兜底**：原因不在闭集里 → 回落到「识别失败，请手填」——
   *   **不得**让浮层出现空白标题（用户会看到一句根本没有解释的话）。
   * @param {string} kind filled / no_field / empty / error / disabled
   * @param {string} [err] 失败原因分类（**仅 `error` 时有意义**）
   */
  showVoiceResult(kind, err){
    const L = this.data.L || i18n.ns("add");
    const k = (kind === "error") ? (err || "unknown") : "";
    this.setData({ voiceResult: {
      kind: kind, n: 0, compound: false, text: "",
      err: k,
      errTitle: k ? ((L.aiErrTitle && L.aiErrTitle[k]) || L.voiceResultError) : "",
      errHint: k ? ((L.aiErrHint && L.aiErrHint[k]) || "") : "",
      needSetting: !!(k && L.aiErrNeedSetting && L.aiErrNeedSetting.indexOf(k) >= 0)
    } });
  },

  onCloseVoiceResult(){
    // ⚠️ **关闭浮层必须给一条反馈**（与原型 `voice-done` 同一口径）——
    //   原型关闭时弹「已填入 N 项，请核对后再保存」→ 那句「请核对」是 §16.1 底线
    //   （到期日按一句假话算错，比不录入更糟）。小程序端此前**什么都不弹** → 用户收不到核对信号。
    const r = this.data.voiceResult;
    this.setData({ voiceResult: null });
    if (!r) return;
    if (r.kind === "filled") wx.showToast({ title: i18n.fmt(i18n.t("toast.voiceFilledToast"), { n: r.n }), icon: "none" });
    else if (r.kind === "no_field") wx.showToast({ title: i18n.t("toast.voiceNoFieldToast"), icon: "none" });
    else if (r.kind === "not_extracted") wx.showToast({ title: i18n.t("toast.voiceNotExtractedToast"), icon: "none" });
    else if (r.kind === "empty") wx.showToast({ title: i18n.t("toast.voiceEmptyToast"), icon: "none" });
    // ⚠️ **r33：失败时用「具体原因」收尾**，不要退回笼统的「识别失败，请手填」——
    //   浮层里刚说过「网络不通」，关掉又变成「识别失败」= 用户收到两套说法。
    else if (r.kind === "error") wx.showToast({ title: r.errTitle || i18n.t("toast.voiceErrorToast"), icon: "none" });
  },

  /* ---------------- 图片识别 / OCR（PRD §5.2 F2.8 · r27） ---------------- */

  /**
   * 图片识别入口。
   * ⚠️ **未配置密钥时不得发请求**（DoD 98）—— 所以在**选图之前**就拦：
   *   免得用户白拍一张照片才发现用不了（与语音「不申请麦克风」同一原则，DoD 76 / 98）。
   */
  onOcrEntry(){
    if (!this.aiEnabled()){
      // ⚠️ **r33（DoD 104⑤）：与语音同一条规则** —— 这次尝试也必须上报，
      //   否则后台数不出「多少设备点了拍照但没配密钥」。
      this.reportOcr("error", "no_key", "", 0);
      this.showOcrResult("disabled");
      return;
    }
    const self = this;
    wx.chooseMedia({
      count: 1,
      mediaType: ["image"],
      sourceType: ["album", "camera"],
      success: function(res){
        const f = res.tempFiles && res.tempFiles[0];
        if (!f || !f.tempFilePath) return;
        self.recognizeImage(f.tempFilePath);
      },
      fail: function(){ /* ⚠️ **用户取消 = 什么都不做**：不报错、不弹 toast、不清表单（DoD 99②） */ }
    });
  },

  /**
   * 压缩 → 读 base64 → 直连 M3.1-Flash。
   * ⚠️ **必须先压缩**（§5.2 F2.8.1）：手机随手一张 3–5 MB → base64 再涨 1/3 → 请求体过大且极慢。
   */
  recognizeImage(path){
    const self = this;
    this.setData({ ocrBusy: true });
    wx.compressImage({
      src: path,
      quality: 80,
      success: function(c){
        self.readAndRecognize((c && c.compressedFilePath) ? c.compressedFilePath : path);
      },
      fail: function(){
        // ⚠️ **压缩失败 ≠ 识别失败** → 用原图再试一次（别让用户白拍一张）
        self.readAndRecognize(path);
      }
    });
  },

  /** 读文件 → base64 → 调识别 → 解析回填。 */
  readAndRecognize(path){
    const self = this;
    wx.getFileSystemManager().readFile({
      filePath: path,
      success: function(data){
        const b64 = wx.arrayBufferToBase64(data.data);
        ai.ocr(b64, "image/jpeg").then(function(r){
          self.setData({ ocrBusy: false });
          // ⚠️ **r33（DoD 104①⑤）：返回空文本 = 「没识别出文字」= `empty`，
          //   且**必须上报**（此前**既不报埋点也不分类** → `empty` 是死枚举）。
          if (!r || !r.text){
            self.reportOcr("empty", "", "", 0);
            self.showOcrResult("empty");
            return;
          }
          self.applyOcr(r.text);
        }).catch(function(err){
          self.setData({ ocrBusy: false });
          // ⚠️ **r33（DoD 104③④）：失败必须按原因给因**（同语音通道）。
          const kind = core.classifyAiError(err && err.message);
          self.reportOcr("error", kind, "", 0);
          self.showOcrResult("error", kind);
        });
      },
      fail: function(){
        self.setData({ ocrBusy: false });
        // ⚠️ **本地没读到图片** → `no_image`（「重新拍一张」）——
        //   不是笼统的「识别失败」（用户拍完照点一下就被告知「服务坏了」= 误诊）。
        self.reportOcr("error", "no_image", "", 0);
        self.showOcrResult("error", "no_image");
      }
    });
  },

  /**
   * 识别文本 → 回填（**复用语音那套抽取器**，§5.2 F2.8.3 / §16.2 #23 已决 A · r36）。
   * ⚠️ **r36：两个通道共用同一套抽取器** —— 图片只负责「图 → 文字」，
   *   **字段抽取走同一个入口**（语义抽取 + 规则保底）→ **不新增第二套抽取路径**。
   * ⚠️ **抽取失败 ≠ 识别失败**（与语音同）：图片已经识别出来了 → 抽取失败只是退回兜底。
   */
  applyOcr(text){
    const self = this;
    const fallback = core.parseVoiceText(text);
    // ⚠️ **r36**：与语音**同一套抽取器、同一套时机**（§5.2 F2.8.3）——
    //   **结算后一次性回填**（主路径优先、兜底补空）、**一次尝试只上报 1 次**。
    const settle = function(parsed){
      const form = Object.assign({}, self.data.form);
      const filled = core.applyVoiceToForm(form, parsed);
      // ⚠️ **五类判定**（r36）：与语音同一口径
      const result = core.classifyVoiceResult(parsed, filled, !!text);
      // ⚠️ **只报长度与枚举，绝不报识别文本、绝不报图片**（§12 白名单）
      //   ⚠️ **r33：走同一个出口**（`reportOcr`）→ 「每次尝试恰好上报 1 次」只有一处实现。
      self.reportOcr(result, "", text, filled.length);
      // ⚠️ **同语音：根级 `mode` 必须随回填同步**（F2.7.8③ / DoD 74③，两通道同一口径）。
      self.setData({
        form: form,
        mode: form.mode,
        fromVoice: form.fromVoice || {},
        fromSource: "ocr",
        ocrResult: { kind: result, n: filled.length, compound: !!(parsed.compoundShelf || parsed.compoundOpen),
                     text: text || "" }
      });
    };
    // ⚠️ **主路径**：大模型语义抽取（与语音同一个入口）→ 客户端校验 → 与兜底合并
    ai.extract(text).then(function(r){
      settle(core.mergeExtracted(core.normalizeExtracted(r && r.raw), fallback));
    }).catch(function(err){
      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（识别已成功）
      void err;
      settle(fallback);
    });
  },

  /**
   * 图片识别结果上报（**每次尝试恰好一次** · r33 · DoD 104⑤）。
   * ⚠️ **与 `reportVoice` 同构**（§12：`ocr_result` 比 `voice_result` 少一个 `duration_ms` ——
   *   图片识别**没有音频时长** → **不得**补一个 `duration_ms: 0` 上去，那是假字段）。
   */
  reportOcr(result, err, text, filled){
    const p = {
      result: result,
      text_len: text ? String(text).length : 0,
      filled: Number(filled) || 0
    };
    if (err) p.err = err;
    track.track("ocr_result", p);
  },

  /**
   * 图片识别结果浮层（**按失败原因给因** · r33 · DoD 104③）。
   * ⚠️ **与 `showVoiceResult` 同一套文案** → 两个入口不许给出两套语义（DoD 104②）。
   */
  showOcrResult(kind, err){
    const L = this.data.L || i18n.ns("add");
    const k = (kind === "error") ? (err || "unknown") : "";
    this.setData({ ocrResult: {
      kind: kind, n: 0, compound: false, text: "",
      err: k,
      errTitle: k ? ((L.aiErrTitle && L.aiErrTitle[k]) || L.ocrResultError) : "",
      errHint: k ? ((L.aiErrHint && L.aiErrHint[k]) || "") : "",
      needSetting: !!(k && L.aiErrNeedSetting && L.aiErrNeedSetting.indexOf(k) >= 0)
    } });
  },

  onCloseOcrResult(){
    // ⚠️ 同语音：关闭时必须给反馈（原型 `ocr-done` 弹「已填入 N 项，请核对后再保存」）。
    const r = this.data.ocrResult;
    this.setData({ ocrResult: null });
    if (!r) return;
    if (r.kind === "filled") wx.showToast({ title: i18n.fmt(i18n.t("toast.ocrFilledToast"), { n: r.n }), icon: "none" });
    else if (r.kind === "no_field") wx.showToast({ title: i18n.t("toast.ocrNoFieldToast"), icon: "none" });
    else if (r.kind === "not_extracted") wx.showToast({ title: i18n.t("toast.ocrNotExtractedToast"), icon: "none" });
    else if (r.kind === "empty") wx.showToast({ title: i18n.t("toast.ocrEmptyToast"), icon: "none" });
    // ⚠️ **r33：失败时用「具体原因」收尾**（同语音通道）。
    else if (r.kind === "error") wx.showToast({ title: r.errTitle || i18n.t("toast.ocrErrorToast"), icon: "none" });
  },

  /** 「再录一次」：关掉结果浮层后重新进入示例浮层（示例是**硬前置**，两条路径都必须先展示过示例）。 */
  onVoiceAgain(){
    this.setData({ voiceResult: null });
    this.onVoiceEntry();
  },

  /** 「再拍一张」：关掉结果浮层后重新选图（图片通道没有示例浮层）。 */
  onOcrAgain(){
    this.setData({ ocrResult: null });
    this.onOcrEntry();
  },

  /**
   * 「去设置页检查密钥」→ 跳设置页（r33 · DoD 104③：失败必须给**下一步动作**）。
   * ⚠️ **设置页是 tabBar 页** → 必须用 `switchTab`，用 `navigateTo` 会失败（小程序不允许 navigateTo 到 tabBar 页）。
   * ⚠️ **只对「配置类失败」给这个入口**（`no_key` / `auth`）——
   *   网络不通、限流、上游异常去设置页**解决不了**，给个没用的按钮只会让用户白点一次。
   */
  onGoAiSetting(){
    wx.switchTab({ url: "/pages/settings/index" });
  },

  /* ---------------- 新建分类 ---------------- */

  onOpenNewCat(){
    this.setData({ newCatOpen: true, newCatName: "" });
  },

  onNewCatInput(e){
    this.setData({ newCatName: e.detail.value });
  },

  onCancelNewCat(){
    this.setData({ newCatOpen: false, newCatName: "" });
  },

  onCreateCat(){
    const L = i18n.ns("category");
    const name = (this.data.newCatName || "").trim();
    if (!name) { wx.showToast({ title: L.nameEmpty, icon: "none" }); return; }
    if (name.length > 10) { wx.showToast({ title: L.nameTooLong, icon: "none" }); return; }
    const db = core.getDB();
    const dup = db.categories.some(function(c){ return c.name === name; });
    if (dup) { wx.showToast({ title: L.nameDup, icon: "none" }); return; }
    const self = this;
    const id = "c_" + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    storage.commit(function(){
      const d = core.getDB();
      d.categories = d.categories.concat([{ id: id, name: name, def: false, order: d.categories.length + 1 }]);
      return storage.save(d);
    }, function(){ return i18n.fmt(L.created, { name: name }); })
      .then(function(ok){
        if (!ok) return;
        self.setData({ "form.cat": id, newCatOpen: false, newCatName: "" });
        self.setData({ cats: self.buildCats() });
        track.track("category_create", { name_len: name.length });
      });
  },

  /* ---------------- 校验与保存 ---------------- */

  /** 校验（§6.4）：分类 → 名称 → 三组合法性 → 组内数值范围。 */
  validate(){
    const f = this.data.form;
    const L = i18n.ns("add");
    const err = {};
    const todayISO = core.toISO(core.today());

    if (!f.cat) err.cat = L.errCat;
    if (!String(f.name || "").trim()) err.name = L.errName;
    else if (String(f.name).trim().length > 30) err.name = L.errNameLong;

    // —— 组内数值：1–9999 的整数（⚠️ input 的值是字符串 → 必须 Number() 转换）——
    // ⚠️ `groupHasValue` 要求 **正整数**（§7.1）→ 「0 / 负数」按「**没填**」处理，
    //    与原型 `doSave()` 的 `hasShelfVal`（`sv > 0`）**同义** → 不能改成 `!== ""`。
    const shelfHasVal = core.groupHasValue(f.shelfVal);
    const openHasVal = core.groupHasValue(f.openVal);
    // ⚠️ **「有输入」与「值合法」必须分开**（r29，与原型 `doSave()` 同一口径）——
    //   `groupHasValue` 把 `0` / 负数判成「没填」→ 用户明明填了保质期，界面却说
    //   「已选生产日期，请同时填写保质期」→ 反复点输入框也找不到原因（§6.4 要求 1–9999）。
    //   ⚠️ `shelfHasVal` 的**语义不变**（组完整性判据照旧）；只是**另立 raw** 区分「没填」与「填了但非法」。
    const shelfRaw = f.shelfVal !== "" && f.shelfVal !== null && f.shelfVal !== undefined;
    const openRaw = f.openVal !== "" && f.openVal !== null && f.openVal !== undefined;

    // —— 生产组：生产日期 + 保质期（**同生共死**）——
    // ⚠️ **逐条照抄原型 `doSave()` 的判定顺序与归属键**（PRD §6.4 表的「失败提示」列）：
    //   ① else-if 链 → 「生产日期为未来」**优先于**半组提示（同一组只报一条）；
    //   ② 「已填写保质期，请同时选择生产日期」挂在**生产日期行**（err.prod），不是保质期行；
    //   ③ 生产组 / 开封组**各自独立** → 两组都错时**两条都报**（原型就是两条）。
    if (f.prod && f.prod > todayISO) err.prod = L.errProdFuture;
    else if (f.prod && !shelfHasVal) err.shelf = L.errShelfHalf;
    else if (!f.prod && shelfHasVal) err.prod = L.errShelfHalf2;
    if (shelfRaw){
      const n = Number(f.shelfVal);
      if (!Number.isInteger(n)) err.shelf = L.errShelfInt;
      else if (n <= 0) err.shelf = L.errShelfRangeLow;
      else if (n > 9999) err.shelf = L.errShelfRange;
    }

    // —— 开封组：开封日期 + 开封后期限（**同生共死**；错误挂自己的行，不复用保质期的错误键）——
    if (f.openDate && f.openDate > todayISO) err.open = L.errOpenFuture;
    else if (f.openDate && !openHasVal) err.open = L.errOpenHalf;
    else if (!f.openDate && openHasVal) err.open = L.errOpenHalf2;
    if (openRaw){
      const n = Number(f.openVal);
      if (!Number.isInteger(n)) err.open = L.errOpenInt;
      else if (n <= 0) err.open = L.errOpenRangeLow;
      else if (n > 9999) err.open = L.errOpenRange;
    }

    // —— 直填到期日：v1.0 **不做校验** ——
    //    §6.4 表：直填值只能来自**有界自绘日历** → 天然合法；原型 `doSave()` 也没有这一条；
    //    PRD §6.4 注：「该日期不存在」在 v1.0 **不可达**，不要为它写校验。
    //    脏值（导入 / 旧数据 / 损坏副本）由**落盘侧**归一化（见 onSave）→ 按「未填」处理，不猜、不规范化。

    // —— 三组至少一组完整（§6.4③）——
    // ⚠️ 原型口径：**只有「一个组都没成、且没有别的错误」时**才提示「至少填一组」
    //    （`!hasShelfGroup && !hasOpenGroup && !hasDirect && !errs.prod && !errs.shelf && !errs.open`）——
    //    否则会出现「明明填了一组，却提示至少填一组」的**假报错**。
    const shelfGroup = !!f.prod && shelfHasVal;
    const openGroup = !!f.openDate && openHasVal;
    const directOk = !!core.validDirectExpiry(f.directExpiry);
    if (!shelfGroup && !openGroup && !directOk &&
        !err.prod && !err.shelf && !err.open){
      err.form = L.errAllEmpty;
    }
    this.setData({ err: err });
    // ⚠️ **把错误对象留在实例上**—— `onSave()` 要靠它判断「是哪个字段没过」→ `fail_field`。
    //   （不读 `this.data.err`：那是 `setData` 的镜像，依赖平台时序；这里要确定性。）
    this.lastErr = err;
    return Object.keys(err).length === 0;
  },

  /** 保存（**success 才提示、才跳页**；失败保留表单）。 */
  onSave(){
    const self = this;
    const L = i18n.ns("add");
    // ⚠️ **校验失败也要上报 `add_fail`**（§12：`add_fail` = 「保存失败」，
    //   `fail_field` = 出错字段，枚举 `cat`/`name`/`prod`/`shelf`/`open`/`form`）——
    //   此前小程序端**只在写盘失败时报**（恒为 "form"）→ 枚举里 5 个取值全是**死值**，
    //   后台按字段分桶分析不出「用户反复填错哪个字段」。原型侧一直有这条 → 两端对齐。
    if (!this.validate()){
      const errKeys = Object.keys(this.lastErr || {});
      const first = errKeys[0] || "form";
      const ff = ["cat", "name", "prod", "shelf", "open"].indexOf(first) >= 0 ? first : "form";
      track.track("add_fail", { fail_field: ff });
      return;
    }
    const f = this.data.form;
    const db = core.getDB();
    const editing = this.editingId;
    const editingItem = editing ? db.items.filter(function(x){ return x.id === editing; }, this)[0] : null;

    const now = Date.now();
    const item = {
      id: editing ? editing : ("i_" + now.toString(36) + Math.random().toString(36).slice(2, 6)),
      name: String(f.name).trim(),
      cat: f.cat,
      prod: f.prod || "",
      // ⚠️ **落盘归一化（与原型 `doSave()` 逐条一致）**：
      //   原型是 `shelfVal: hasShelfVal ? sv : ""` / `openVal: hasOpenVal ? ov : ""` /
      //   `directExpiry: hasDirect ? f.directExpiry : ""` → **非法值一律按「未填」落盘**，
      //   不把「0 / -1 / 2026-02-30」这种脏值写进台账（原型侧不猜、不规范化）。
      shelfVal: core.groupHasValue(f.shelfVal) ? Number(f.shelfVal) : "",
      shelfUnit: f.shelfUnit || "m",
      openDate: f.openDate || "",
      openVal: core.groupHasValue(f.openVal) ? Number(f.openVal) : "",
      openUnit: f.openUnit || "m",
      directExpiry: core.validDirectExpiry(f.directExpiry) ? f.directExpiry : "",
      note: "",
      createdAt: editingItem ? editingItem.createdAt : now,
      alerted: "",
      ackAt: null,
      handledAt: null,
      demo: editingItem ? (editingItem.demo === true) : false
    };
    // ⚠️ **到期日真的变了才清**（§7.4：因为到期日变了，档位与状态都需要重新走）。
    //   ⚠️ 与原型**同一判据**（共享层 `effectiveExpiry()` 比最终到期日）→ 两端不会漂。
    //   此前小程序端**无条件沿用**旧值 → 改了到期日也不清（与原型方向相反的第二个 bug）。r29 修正。
    if (editingItem){
      //   ⚠️ **必须比 ISO 字符串，不能比 Date 引用** —— `effectiveExpiry()` 返回的 `date` 是
      //     **Date 对象** → 直接比引用会恒相等 / 恒不等（取决于写法）→ 判据失真。
      const oldExp = core.effectiveExpiry(editingItem);
      const newExp = core.effectiveExpiry(item);
      const oldDate = oldExp ? core.toISO(oldExp.date) : "";
      const newDate = newExp ? core.toISO(newExp.date) : "";
      if (oldDate === newDate){
        item.alerted = editingItem.alerted || "";
        item.ackAt = editingItem.ackAt || null;
        item.handledAt = editingItem.handledAt || null;
      }
    }

    const isExpiring = this.itemIsExpiring(item);
    const self2 = this;
    storage.commit(function(){
      const d = core.getDB();
      if (editing){
        d.items = d.items.map(function(x){ return x.id === item.id ? item : x; });
      } else {
        d.items = d.items.concat([item]);
        // ⚠️ **曾录入件数只增不减**（§7.5）—— 用**操作前的值 + 1**，不是自增自减
        storage.setEverAdded(storage.getEverAdded() + 1);
      }
      // 连续录入模式 → 记下这次的分类与保质期（供下次建议，§3.1 / DoD 41）
      d.lastCategory = item.cat;
      if (core.groupComplete(item.prod, item.shelfVal)){
        d.lastShelfByCat = d.lastShelfByCat || {};
        d.lastShelfByCat[item.cat] = { v: Number(item.shelfVal), u: item.shelfUnit, at: now, name: item.name };
      }
      return storage.save(d);
    }, null)
      .then(function(ok){
        if (!ok){
          // ⚠️ **写盘失败：提示已由 storage 内部弹出；这里不跳页、不清空表单**
          track.track("add_fail", { fail_field: "form" });
          return;
        }
        track.track("add_success", {
          category: item.cat,
          has_open_date: String(!!item.openDate),
          has_direct_expiry: String(!!core.validDirectExpiry(item.directExpiry)),
          shelf_unit: item.shelfUnit,
          is_expiring: String(!!isExpiring),
          editing: String(!!editing)
        });
        const d = core.getDB();
        if (!editing && d.continuousMode !== false){
          // ⚠️ **连续录入模式：停留在添加页**，预填上次的分类（不预填保质期真值）
          wx.showToast({ title: i18n.t("toast.savedContinue"), icon: "none" });
          const nf = Object.assign({}, core.blankForm());
          nf.cat = item.cat;
          self2.setData({
            form: nf, err: {}, fromVoice: {},
            cats: self2.buildCats(nf)
          });
          self2.renderSuggest();
          return;
        }
        wx.showToast({ title: i18n.t("toast.saved"), icon: "none" });
        // 保存成功 → 回首页（**不跳详情**）
        wx.switchTab({ url: "/pages/home/index" });
      });
  },

  /** 该物品是否落入「即将到期 / 已到期」。 */
  itemIsExpiring(item){
    const db = core.getDB();
    const d = core.decorate(item);
    return d.status === "expired" || d.status === "expiring";
  },

  /** 顶部右上角「保存」= 底部主按钮（§4.3）。 */
  onSaveTop(){ this.onSave(); },

  /** 连续录入模式下的「完成并返回首页」出口。 */
  onFinish(){
    wx.switchTab({ url: "/pages/home/index" });
  }
});
