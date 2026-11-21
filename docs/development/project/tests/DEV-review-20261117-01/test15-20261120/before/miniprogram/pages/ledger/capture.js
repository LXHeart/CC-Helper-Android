/**
 * P27 记账 · 采集页（**语音 / 识图共用一页** · F-03 / F-04）
 * ============================================================================
 * **一页两模式**：路由 `?mode=voice|image` 切（范式照抄 `pages/kit/photo.js` 的 `?mode=`）。
 *   - `mode=voice`：示例 → 录音 → 识别中 → 核对浮层 → 回填
 *   - `mode=image`：选图 → 识别中 → 核对浮层 → 回填
 *
 * ⚠️ **两条通道都只写全局交接字段，不落库**（契约 §8.3）：
 *   确认 → `getApp().globalData.ledgerVoiceFill = { amountFen, categoryId, date, note }`
 *   → `wx.navigateBack()`；**记一笔页在 `onShow` 里读它、只填空字段、读完即清空**。
 *   → 本页**不碰 `db.ledgerEntries`**（落库是记一笔页的事）。
 *
 * ⚠️ **判据只有 L1 一份**（`utils/ledger.js`）：金额解析、分类归一化、日期校验、
 *   占比与汇总**一律走 L1** → 页面层自己算一遍 = 两套真相。
 *
 * ⚠️ **未配密钥 = 通道不启动**（B4.1）：语音**不申请麦克风**、识图**不弹选图器**。
 *
 * ⚠️ **上报恰好 1 次**（B4.6）：`ledger_voice_result` / `ledger_image_result` 的上报点
 *   在「结算」那一刻（成功 / 兜底 / 空结果 / 通道失败各一次）；**不报金额、不报原文**
 *   （只报 `result`、`text_len`、`kind`）。
 *
 * ⚠️ **两级异步防串**：ASR / OCR / 抽取是好几跳，回来时必须确认「还是当前这一次」
 *   → `formVersion` + `recogSeq` 两重 stamp（模式照抄 `pages/weight/voice.js`）。
 *
 * ⚠️ **录音监听随页面生命周期注销**：RecorderManager 是 App 级全局单例且官方**没有
 *   offXxx 注销 API** → 离页时把回调顶成空函数 + 置存活标志。
 */
const core = require("../../utils/core.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledger = require("../../utils/ledger.js");
const ledgerAi = require("../../utils/ledger-ai.js");
const ai = require("../../utils/ai.js");

/**
 * ⚠️ **RecorderManager 注销用的共享空函数** —— 官方**没有 offXxx 注销 API**
 *   → onUnload 时只能用「再注册一个空函数」把本页回调顶掉。
 */
const REC_NOOP = function(){};

/** 录音时长上限（**30 秒** · B4.3；与保质期管家同一个上限）。 */
const VOICE_MAX_MS = 30000;

/** 模式常量（**同一页两用**）。 */
const MODE_VOICE = "voice";
const MODE_IMAGE = "image";

/** 交接字段名（**与记一笔页约定好的全局字段**；逐字照抄，不另起一套）。 */
const FILL_KEY = "ledgerVoiceFill";

/** 日期 → 「{m} 月 {d} 日」/ 跨年时「{y} 年 {m} 月 {d} 日」（**走 i18n**）。 */
function dateText(iso, L){
  const s = String(iso || "");
  if (!ledger.isRealDate(s)) return "";
  const y = Number(s.slice(0, 4)), m = Number(s.slice(5, 7)), d = Number(s.slice(8, 10));
  const thisYear = String(ledger.todayISO()).slice(0, 4);
  if (String(y) !== thisYear) return i18n.fmt(L.dateLabel.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.dateLabel.date, { m: m, d: d });
}

/**
 * 抽取原因码 → 可读文案（**页面不自己编原因**；缺原因码就返回空串 = 不显示那行）。
 * @param {string} code `ledger-ai` 的 `reasons[].code`
 * @param {Object} L `i18n.ns("ledger")`
 * @param {string} name 归到的分类名（`category_mapped` 用）
 * @param {boolean} isImage 识图通道（文案口径与语音不同：不是「听」出来的）
 */
function reasonText(code, L, name, isImage){
  if (code === ledgerAi.LEDGER_REASON.AMOUNT_EMPTY) return L.reason.amount_empty;
  if (code === ledgerAi.LEDGER_REASON.AMOUNT_FORMAT) return L.reason.amount_format;
  if (code === ledgerAi.LEDGER_REASON.AMOUNT_RANGE) return L.err.amount_range;
  if (code === ledgerAi.LEDGER_REASON.CATEGORY_MAPPED){
    return isImage
      ? i18n.fmt(L.image.reasonCategory, { name: name })
      : i18n.fmt(L.reason.category_mapped, { name: name });
  }
  if (code === ledgerAi.LEDGER_REASON.DATE_FUTURE){
    return isImage ? L.image.reasonDateFuture : L.reason.date_future;
  }
  if (code === ledgerAi.LEDGER_REASON.DATE_INVALID){
    return isImage ? L.image.reasonDateInvalid : L.reason.date_invalid;
  }
  if (code === ledgerAi.LEDGER_REASON.NOTE_TOO_LONG) return L.reason.note_too_long;
  return "";
}

/** 素材类型 → 展示名（**闭集**：screenshot / receipt / unknown）。 */
function kindLabel(kind, L){
  if (kind === ledgerAi.LEDGER_KIND.SCREENSHOT) return L.image.kindScreenshot;
  if (kind === ledgerAi.LEDGER_KIND.RECEIPT) return L.image.kindReceipt;
  return L.image.kindUnknown;
}

/**
 * 这次抽取**到底有没有拿到东西**（**判据只有一份**）。
 * ⚠️ 「分类落到兜底类」= **没认出来** → 不算拿到东西（否则会拿一个兜底值冒充识别成功）。
 */
function hasAnything(r){
  if (!r) return false;
  if (Number(r.amountFen) > 0) return true;
  if (r.date) return true;
  if (r.note) return true;
  if (r.categoryId && !r.categoryMapped) return true;
  return false;
}

/**
 * 阶段 → 读屏状态名（**无障碍 · UX-A-16 · 体验规范 §2.4 C-01**）。
 * ⚠️ **不用 `aria-live`**（小程序不支持）→ 状态名挂在**随状态更新的元素**的
 *   `aria-label` 上 → 读屏聚焦到该元素时能听到当前状态。
 * ⚠️ **值全部来自 i18n 字典**（`voice.state*` / `image.state*`）→ 页面层不写中文字面量。
 * ⚠️ **键与 `stage` 的取值一一对应** → WXML 里 `stageNames[stage]` 直接取，
 *   不用在每个 `setData` 点同步一份字符串 → **不会漏、不会漂**。
 * ⚠️ **识图通道的 `example` 不存在**（识图从 `pick` 起）→ 这里给个占位（取不到就是空串）。
 * @param {Object} L `i18n.ns("ledger")`
 * @param {boolean} isImage 识图通道
 * @returns {Object} 阶段 → 读屏状态名
 */
function stageNames(L, isImage){
  if (isImage){
    return {
      pick: L.image.statePick,
      extracting: L.image.stateExtracting,
      review: L.image.stateReview,
      error: L.image.stateError,
      empty: L.image.stateEmpty
    };
  }
  return {
    example: L.voice.stateExample,
    recording: L.voice.stateRecording,
    extracting: L.voice.stateExtracting,
    review: L.voice.stateReview,
    error: L.voice.stateError,
    empty: L.voice.stateEmpty
  };
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 模式：voice / image。 */
    mode: MODE_VOICE,
    /** 是否已配置识别密钥（**未配置 → 通道不启动** · B4.1）。 */
    hasKey: false,
    /** 阶段：example / pick / recording / extracting / review / error / empty。 */
    stage: "example",
    /**
     * ⚠️ **无障碍 · UX-A-16（§2.4 C-01）**：阶段 → 读屏状态名。
     * ⚠️ **键与 `stage` 的取值一一对应** → WXML 用 `stageNames[stage]` 取，
     *   **不在每个 `setData` 点同步字符串** → 少一处更新 = 少一处漏。
     */
    stageNames: {},
    /** 设备本地今天。 */
    today: "",
    /** 日期选择器下界。 */
    minDate: "2000-01-01",
    /** 录音中。 */
    recording: false,
    /** 已录秒数。 */
    recSeconds: 0,
    /** 计时文案（**带占位符 → 先 fmt 再渲染**）。 */
    timerText: "0",
    /** 失败态标题。 */
    errTitle: "",
    /** 失败态说明（已 fmt）。 */
    errHint: "",
    /** 空结果态标题。 */
    emptyTitle: "",
    /** 核对浮层数据（**null = 还没进核对态**）。 */
    review: null,
    /** 正在改哪个字段（"" / amount / type / category / date / note）。 */
    editing: "",
    /** 编辑器的初始值（**只设一次** → 输入中不回写，避免光标跳到末尾）。 */
    editValue: "",
    /** 日期选择器的当前值。 */
    pickDate: "",
    /** 分类选择器的选项（**按当前收支类型给**）。 */
    catOptions: [],
    /** 分类选择器是否展开。 */
    catPickerOpen: false,
    /** 图片缩略（**识图通道**：核对浮层里要给用户对照原图）。 */
    imgPath: ""
  },

  onLoad(query){
    this.setData({ L: i18n.ns("ledger") });
    const mode = (query && query.mode === MODE_IMAGE) ? MODE_IMAGE : MODE_VOICE;
    const today = ledger.todayISO();
    this.setData({
      mode: mode,
      hasKey: ai.hasKey(),
      today: today,
      minDate: "2000-01-01",
      stage: mode === MODE_IMAGE ? "pick" : "example",
      stageNames: stageNames(i18n.ns("ledger"), mode === MODE_IMAGE)
    });
    if (mode === MODE_IMAGE) fmt.setNavTitle("ledger.image.title");
    else fmt.setNavTitle("ledger.voice.title");
    // —— 双重失效标识（防串）：表单生命周期版本 / 识别请求序号 ——
    this.formVersion = 0;
    this.recogSeq = 0;
    this._recAlive = true;
    this._recBound = false;
    this.timerId = null;
    this.maxTimerId = null;
    /** 识别原文（**仅本机、不上报**）。 */
    this.heard = "";
    /** 金额草稿（**原始文本**，不走 data → 输入时不回写）。 */
    this.amountDraft = "";
    /** 金额（整数分；**判据走 L1**）。 */
    this.amountFen = 0;
    /** 收支类型。 */
    this.typeKey = ledger.LEDGER_TYPE_EXPENSE;
    /** 分类 id。 */
    this.categoryId = "";
    /** 日期。 */
    this.dateISO = "";
    /** 备注草稿。 */
    this.noteDraft = "";
    /** 逐字段的原因（**抽不准就留空并说明**）。 */
    this.reasonAmount = "";
    this.reasonCategory = "";
    this.reasonDate = "";
    this.reasonNote = "";
    /** 素材类型（识图通道）。 */
    this.kind = "";
    /** 取消过（**取消 → 不发识别请求、不上报**）。 */
    this.canceled = false;
    // ⚠️ **示例前置是硬前置**（B4.2）：语音进页面先展示示例，**绝不直接开录**。
    if (mode === MODE_VOICE) this.showExample(true);
  },

  onShow(){
    // ⚠️ **回来时重读一次密钥**：用户可能刚在设置页配好（**通道要能立刻用上**）。
    this.setData({ hasKey: ai.hasKey() });
    if (this.data.mode === MODE_IMAGE) fmt.setNavTitle("ledger.image.title");
    else fmt.setNavTitle("ledger.voice.title");
  },

  onUnload(){
    // ⚠️ 卸载后页面实例的 setData 无效且危险 → 版本 +1 使所有在飞回调失效。
    this.bumpFormVersion();
    this.stopTimer();
    this._recAlive = false;
    try{
      const rec = wx.getRecorderManager();
      rec.onStart(REC_NOOP); rec.onError(REC_NOOP); rec.onStop(REC_NOOP);
      if (this.data.recording) rec.stop();
    }catch(e){ /* 拿不到单例时只能依赖存活标志 */ }
  },

  /* ---------------- 会话态失效（F-06 / F-07） ---------------- */

  /**
   * **让账目模块的会话临时态失效**（模块级「清空账目」/ 全量清空成功后调用）。
   * ⚠️ **只清账目范围**（ledger B5.6「清空账目只清 ledger 及其临时态」/ F-06-AC-07）：
   *   别的模块（待办草稿 / 保质期表单 / 瘦了么交接值）**一律不受影响**。
   * ⚠️ 本页的会话临时态 = **在飞识别 + 识别结果 + 核对浮层里的草稿**
   *   （ledger F-06:28「成功清空只清本模块记录及账目表单/详情/识别临时态」）。
   */
  invalidateLedgerSessionState(){
    this.bumpFormVersion();                 // ⚠️ 在飞识别结果作废（回来也不回填 · CR-006）
    this.stopTimer();
    this.canceled = true;                   // ⚠️ 不让停止事件再发识别请求
    this.heard = "";
    this.amountDraft = "";
    this.amountFen = 0;
    this.typeKey = ledger.LEDGER_TYPE_EXPENSE;
    this.categoryId = "";
    this.dateISO = "";
    this.noteDraft = "";
    this.reasonAmount = "";
    this.reasonCategory = "";
    this.reasonDate = "";
    this.reasonNote = "";
    this.kind = "";
    this.setData({
      // ⚠️ **回到本页的初始态**（语音 = 示例态；识图 = 选图态）→ 旧结果不许复活。
      stage: this.data.mode === MODE_IMAGE ? "pick" : "example",
      recording: false,
      recSeconds: 0,
      timerText: "0",
      review: null,
      editing: "",
      editValue: "",
      pickDate: "",
      catOptions: [],
      catPickerOpen: false,
      imgPath: "",
      errTitle: "",
      errHint: "",
      emptyTitle: ""
    });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」成功后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：设置中心遍历页面栈逐页调同名方法。
   */
  invalidateSessionState(){
    this.invalidateLedgerSessionState();
  },

  /* ---------------- 双重失效标识（防串） ---------------- */

  /** 使所有在飞的识别结果失效（换流程 / 离页时调用）。 */
  bumpFormVersion(){
    this.formVersion = (this.formVersion || 0) + 1;
  },

  /** 发起一次识别请求时取 stamp（**回填 / 弹浮层前必须先 `isRecogCurrent`**）。 */
  stampRecog(){
    this.recogSeq = (this.recogSeq || 0) + 1;
    return { seq: this.recogSeq, v: this.formVersion || 0 };
  },

  /** stamp 是否仍代表「当前这一次请求」。 */
  isRecogCurrent(stamp){
    return !!stamp && stamp.seq === (this.recogSeq || 0) && stamp.v === (this.formVersion || 0);
  },

  /* ---------------- 通用：核对浮层的渲染数据 ---------------- */

  /**
   * 草稿 → 核对浮层数据（**唯一一份渲染来源**；字段值一律从草稿现算）。
   */
  buildReview(){
    const L = i18n.ns("ledger");
    const isImage = this.data.mode === MODE_IMAGE;
    const amountFen = Number(this.amountFen) || 0;
    const catId = this.categoryId || "";
    const catName = catId ? (L.cat[catId] || "") : "";
    return {
      title: isImage ? L.image.reviewTitle : L.voice.reviewTitle,
      hint: isImage ? L.image.reviewHint : L.voice.reviewHint,
      editTitle: isImage ? L.image.editTitle : L.voice.editTitle,
      editDone: isImage ? L.image.editDone : L.voice.editDone,
      heard: this.heard || "",
      imgPath: this.imgPath || "",
      kindText: this.kind ? kindLabel(this.kind, L) : "",
      typeKey: this.typeKey || ledger.LEDGER_TYPE_EXPENSE,
      typeLabel: (this.typeKey === ledger.LEDGER_TYPE_INCOME) ? L.type.income : L.type.expense,
      amountText: amountFen > 0 ? (L.currency + ledger.formatFen(amountFen)) : "",
      categoryId: catId,
      categoryName: catName || L.add.categoryEmpty,
      dateISO: this.dateISO || "",
      dateText: this.dateISO ? dateText(this.dateISO, L) : "",
      noteText: this.noteDraft || "",
      reasonAmount: this.reasonAmount || "",
      reasonCategory: this.reasonCategory || "",
      reasonDate: this.reasonDate || "",
      reasonNote: this.reasonNote || ""
    };
  },

  /** 刷新核对浮层（**改一个字段只改一个字段**，其余不受影响）。 */
  refreshReview(){
    this.setData({ review: this.buildReview() });
  },

  /* ---------------- 语音：示例态 ---------------- */

  /**
   * 展示示例态（**示例前置是硬前置** · B4.2）。
   * ⚠️ **示例曝光每次展示报一次**（「再说一次」回到示例 → 又展示了一次 → 又报一次）。
   */
  showExample(first){
    if (first) this.setData({ stage: "example" });
    else this.setData({ stage: "example", recording: false, review: null, editing: "", errHint: "", emptyTitle: "" });
    track.track("ledger_voice_example_view");
  },

  /** 开始录音（**示例已看过** —— 硬前置在示例态）。 */
  onStart(){
    const L = i18n.ns("ledger");
    // ⚠️ **未配密钥 = 通道不启动**（B4.1）：不申请麦克风、不发请求。
    if (!ai.hasKey()){
      this.setData({ hasKey: false });
      wx.showToast({ title: L.voice.needKeyHint, icon: "none", duration: 2000 });
      return;
    }
    this.authorizeRecord();
  },

  /** 申请录音权限（**拒绝 → 提示 + 不反复弹权限框**）。 */
  authorizeRecord(){
    const self = this;
    const L = i18n.ns("ledger");
    const start = function(){ self.startRecording(); };
    try{
      wx.authorize({
        scope: "scope.record",
        success: start,
        fail: function(){
          // ⚠️ **拒绝路径**：给一句可读说明 + 「改用手动填」的出口，**不阻断手填**。
          wx.showModal({
            title: L.voice.permissionDenied,
            content: L.voice.permissionGuide,
            confirmText: L.voice.manual,
            cancelText: L.voice.cancel,
            success: function(res){
              if (res.confirm) self.onManual();
            }
          });
        }
      });
    }catch(e){ start(); }
  },

  /** 去设置（**AS-1 方案 A：设置页不再是 tab 页 → `navigateTo`**；来源页实例保活）。 */
  onGoSetting(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /* ---------------- 语音：录音态 ---------------- */

  /** 开始录音（**录音参数照抄保质期管家**）。 */
  startRecording(){
    const rec = wx.getRecorderManager();
    // ⚠️ **监听必须先注册、再 start()**（官方示例的顺序：先 start 后注册有丢事件风险）。
    this.bindRecorderListeners(rec);
    rec.start({
      duration: VOICE_MAX_MS,        // 30 秒（B4.3）
      sampleRate: 8000,
      encodeBitRate: 48000,
      numberOfChannels: 2,
      format: "aac",
      audioSource: "voice_recognition"
    });
    this.canceled = false;
    this.setData({ stage: "recording", recording: true, recSeconds: 0, timerText: "0" });
    this.startTimer();
    track.track("ledger_voice_record");
  },

  /**
   * ⚠️ **录音监听的稳定绑定**：RecorderManager 是 **App 级全局单例**、官方**没有
   *   offXxx 注销 API** → ① 回调是页面实例上的**稳定引用**且每个生命周期**只注册一次**
   *   （反复「开始说话」不重复注册 → 一次停止事件至多一次识别请求）；
   *   ② 回调先验存活标志 → 旧页面的回调整体 no-op。
   */
  bindRecorderListeners(rec){
    if (this._recBound) return;
    this._recBound = true;
    const self = this;
    this._recHandlers = {
      onStart: function(){ if (!self._recAlive) return; self.setData({ recording: true }); },
      onError: function(){
        if (!self._recAlive) return;
        self.setData({ recording: false });
        self.stopTimer();
        // ⚠️ **录音这一步就失败了** → 识别通道本身没跑起来 → 属「通道失败」。
        self.finishVoiceError("unknown");
      },
      onStop: function(res){
        if (!self._recAlive) return;
        self.setData({ recording: false });
        self.stopTimer();
        self.recognize(res);
      }
    };
    rec.onStart(this._recHandlers.onStart);
    rec.onError(this._recHandlers.onError);
    rec.onStop(this._recHandlers.onStop);
  },

  /** 录音计时（**用 setTimeout 递归，不用 setInterval**）。 */
  startTimer(){
    const self = this;
    this.stopTimer();
    this.recStartedAt = Date.now();
    const tick = function(){
      if (!self.data.recording) return;
      const s = Math.floor((Date.now() - self.recStartedAt) / 1000);
      const L = i18n.ns("ledger");
      self.setData({ recSeconds: s, timerText: i18n.fmt(L.voice.timerText, { s: s }) });
      self.timerId = setTimeout(tick, 250);
    };
    this.timerId = setTimeout(tick, 250);
    // ⚠️ **30 秒到点自动结束**（B4.3）：录音器自己也会到点停，这里再兜一层。
    this.maxTimerId = setTimeout(function(){
      if (!self.data.recording) return;
      const L = i18n.ns("ledger");
      self.setData({ errHint: L.voice.maxHint });
      try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时靠录音器自己到点停 */ }
    }, VOICE_MAX_MS);
  },

  stopTimer(){
    if (this.timerId){ clearTimeout(this.timerId); this.timerId = null; }
    if (this.maxTimerId){ clearTimeout(this.maxTimerId); this.maxTimerId = null; }
  },

  /** 说完了（手动结束录音 → 进入识别）。 */
  onStopRecord(){
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时什么都不做 */ }
  },

  /* ---------------- 取消（**不产生任何副作用**） ---------------- */

  /**
   * 取消（**回上一屏 / 回到示例；已手填内容一条都不动；不落库、不上报**）。
   * ⚠️ 录音中取消 → **停止录音**，且**不提交任何数据**。
   */
  onCancel(){
    // ⚠️ **先置取消标志** → 录音器 stop 触发的 onStop 回调**不会**发起识别请求。
    this.canceled = true;
    this.bumpFormVersion();
    this.stopTimer();
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时忽略 */ }
    if (this.data.stage === "recording"){
      // ⚠️ **录音中取消 → 回到示例浮层**（不提交任何数据）。
      this.setData({ stage: "example", recording: false });
      return;
    }
    this.backToForm();
  },

  /** 回记一笔页（**表单内容完全不变** —— 本页没写过任何东西）。 */
  backToForm(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/ledger/add" });
  },

  /* ---------------- 语音：识别与结算 ---------------- */

  /** 录音结束 → 走 ASR（**第一跳**）。 */
  recognize(res){
    const self = this;
    // ⚠️ **取消过 → 不发请求**（取消不是一次语音尝试）。
    if (this.canceled) return;
    const stamp = this.stampRecog();
    this.setData({ stage: "extracting" });
    const path = (res && res.tempFilePath) || "";
    if (!path){ this.finishVoiceError("unknown"); return; }
    ai.asr(path, "aac").then(function(r){
      if (!self.isRecogCurrent(stamp)) return;      // 迟到结果不回填、不弹旧浮层
      const text = (r && r.text) ? String(r.text) : "";
      self.extractAndSettle(text, stamp);
    }).catch(function(err){
      if (!self.isRecogCurrent(stamp)) return;      // 旧请求的失败也不覆盖新状态
      // ⚠️ **ASR 失败 = 真失败**（`error` 只在这里报）。
      self.finishVoiceError(err && err.message);
    });
  },

  /**
   * 识别原文 → 抽取 + 结算（**第二跳**）。
   * ⚠️ **模型抽取失败 → 静默回落规则兜底**（B4.4）：**不得**报 `error`、
   *   **不得**说「识别失败」→ 否则用户以为服务坏了 → 放弃这个通道。
   */
  extractAndSettle(text, stamp){
    const self = this;
    const today = ledger.todayISO();
    const settle = function(model, usedFallback){
      if (!self.isRecogCurrent(stamp)) return;
      const r = usedFallback
        ? ledgerAi.ruleFallback(text, today)
        : ledgerAi.parseExtract(model, today, text);
      self.finishVoiceSettle(r, text, usedFallback);
    };
    // ⚠️ **识别成功但没有内容** → 直接走兜底（结果就是 empty）。
    if (!text || !text.trim()){ settle(null, true); return; }
    ai.extract(text, ledgerAi.buildExtractPrompt()).then(function(res){
      if (res && res.raw) settle(res.raw, false);
      else settle(null, true);
    }).catch(function(){
      // ⚠️ **抽取失败 ≠ 识别失败** → 静默回落规则兜底。
      settle(null, true);
    });
  },

  /** ASR 失败（**唯一会报 `error` 的地方**）。 */
  finishVoiceError(code){
    const L = i18n.ns("ledger");
    // ⚠️ **错误码 → 分类走 L1**（`core.classifyAiError`）：页面层不私藏映射表。
    const kind = core.classifyAiError(code || "");
    const reason = (L.aiErr && L.aiErr[kind]) || L.aiErr.unknown;
    // ⚠️ **上报点**：识别通道失败 → `error`；**只报长度，不报原文**。
    track.track("ledger_voice_result", { result: ledgerAi.LEDGER_RESULT.ERROR, text_len: 0 });
    this.setData({
      stage: "error",
      recording: false,
      review: null,
      errTitle: L.voice.errorTitle,
      errHint: i18n.fmt(L.voice.errorHint, { r: reason })
    });
  },

  /** 结算（**上报点** · B4.6：每次尝试**恰好 1 次**）。 */
  finishVoiceSettle(r, text, usedFallback){
    const L = i18n.ns("ledger");
    const got = hasAnything(r);
    let result = usedFallback ? ledgerAi.LEDGER_RESULT.FALLBACK : ledgerAi.LEDGER_RESULT.OK;
    // ⚠️ **一个字段都没抽到 → 空结果态**（**不是失败** → 不报 error）。
    if (!got) result = ledgerAi.LEDGER_RESULT.EMPTY;
    track.track("ledger_voice_result", {
      result: result,
      text_len: String(text || "").length
    });
    if (!got){
      this.setData({ stage: "empty", recording: false, review: null, emptyTitle: L.voice.emptyHint });
      return;
    }
    this.applyResult(r, text, "");
  },

  /* ---------------- 识图：选图与结算 ---------------- */

  /** 拍一张 / 选一张（**未配密钥 → 连选图器都不弹** · B4.1）。 */
  onPick(){
    const L = i18n.ns("ledger");
    if (!ai.hasKey()){
      this.setData({ hasKey: false });
      wx.showToast({ title: L.image.needKeyHint, icon: "none", duration: 2000 });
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
      fail: function(err){ self.onPickFail(err); }
    });
  },

  /**
   * 选图失败：**按失败原因给提示**（F-04 异常表 · LP-02 · D-165）。
   *   - 用户取消 → 什么都不做（不报错、不弹 toast）；
   *   - 权限被拒 → 说明原因 +「去设置」，另一个出口是「改用手动填」（**手填不受影响**）；
   *   - 其他失败 → 一句可读原因，提示重试。
   * ⚠️ `wx.openSetting` 需由用户点击触发：放在弹窗「去设置」的确认回调里（真机行为待 L3 验 · LP-02）。
   */
  onPickFail(err){
    const self = this;
    const L = i18n.ns("ledger");
    const kind = ledger.classifyPickFail(err);
    if (kind === ledger.LEDGER_PICK_FAIL_CANCEL) return;
    if (kind === ledger.LEDGER_PICK_FAIL_DENIED){
      wx.showModal({
        title: L.image.permissionDenied,
        content: L.image.permissionGuide,
        confirmText: L.image.goSetting,
        cancelText: L.image.manual,
        success: function(res){
          if (res.confirm) wx.openSetting({});
          else if (res.cancel) self.onManual();
        }
      });
      return;
    }
    wx.showToast({ title: L.image.pickFailed, icon: "none", duration: 2000 });
  },

  /**
   * 压缩 → 读 base64 → 识别。
   * ⚠️ **必须先压缩**（手机随手一张 3–5 MB → base64 再涨 1/3 → 请求体过大且极慢）。
   */
  recognizeImage(path){
    const self = this;
    const stamp = this.stampRecog();
    this.canceled = false;
    this.setData({ stage: "extracting", imgPath: path });
    wx.compressImage({
      src: path,
      quality: 80,
      success: function(c){
        self.readAndRecognize((c && c.compressedFilePath) ? c.compressedFilePath : path, stamp);
      },
      fail: function(){
        // ⚠️ **压缩失败 ≠ 识别失败** → 用原图再试一次。
        self.readAndRecognize(path, stamp);
      }
    });
  },

  /** 读文件 → base64 → OCR。 */
  readAndRecognize(path, stamp){
    const self = this;
    wx.getFileSystemManager().readFile({
      filePath: path,
      success: function(data){
        const b64 = wx.arrayBufferToBase64(data.data);
        ai.ocr(b64, "image/jpeg").then(function(r){
          if (!self.isRecogCurrent(stamp)) return;
          const text = (r && r.text) ? String(r.text) : "";
          // ⚠️ **HTTP 200 但正文为空 → 判定为失败**（F-04-AC-11），
          //   **不得**静默当成「识别到 0 笔」。
          if (!text || !text.trim()){ self.finishImageError("bad_response"); return; }
          self.extractImage(text, stamp);
        }).catch(function(err){
          if (!self.isRecogCurrent(stamp)) return;
          self.finishImageError(err && err.message);
        });
      },
      fail: function(){
        if (!self.isRecogCurrent(stamp)) return;
        // ⚠️ **本地没读到图片** → 不是笼统的「识别失败」。
        self.finishImageError("no_image");
      }
    });
  },

  /** OCR 文本 → 语义抽取 → 结算。 */
  extractImage(text, stamp){
    const self = this;
    const today = ledger.todayISO();
    ai.extract(text, ledgerAi.buildImagePrompt()).then(function(res){
      if (!self.isRecogCurrent(stamp)) return;
      if (res && res.raw){
        self.finishImageSettle(ledgerAi.parseImageExtract(res.raw, today, text), text, false);
        return;
      }
      // ⚠️ **抽取失败 → 规则兜底**（B4.4 / F04-B6）。
      self.finishImageSettle(null, text, true);
    }).catch(function(){
      if (!self.isRecogCurrent(stamp)) return;
      self.finishImageSettle(null, text, true);
    });
  },

  /** 识图通道失败（**HTTP 200 但正文为空也走这里**）。 */
  finishImageError(code){
    const L = i18n.ns("ledger");
    const kind = core.classifyAiError(code || "");
    const reason = (L.aiErr && L.aiErr[kind]) || L.aiErr.unknown;
    track.track("ledger_image_result", {
      result: ledgerAi.LEDGER_RESULT.ERROR,
      kind: ledgerAi.LEDGER_KIND.UNKNOWN
    });
    this.setData({
      stage: "error",
      review: null,
      errTitle: L.image.errorTitle,
      errHint: i18n.fmt(L.image.errorHint, { r: reason })
    });
  },

  /** 识图结算（**上报点** · B4.6：每次尝试**恰好 1 次**）。 */
  finishImageSettle(r, text, usedFallback){
    const L = i18n.ns("ledger");
    const today = ledger.todayISO();
    const res = r || ledgerAi.ruleFallback(text, today);
    const fb = usedFallback || !r;
    const kind = res.kind || ledgerAi.LEDGER_KIND.UNKNOWN;
    const got = hasAnything(res);
    let result = fb ? ledgerAi.LEDGER_RESULT.FALLBACK : ledgerAi.LEDGER_RESULT.OK;
    if (!got) result = ledgerAi.LEDGER_RESULT.EMPTY;
    track.track("ledger_image_result", { result: result, kind: kind });
    if (!got){
      // ⚠️ **不是账单 / 没抽到字段 → 明确说明，**不编造金额**（F-04-AC-12）。
      this.setData({
        stage: "empty",
        review: null,
        emptyTitle: (kind === ledgerAi.LEDGER_KIND.UNKNOWN) ? L.image.notBill : L.image.emptyHint
      });
      return;
    }
    this.applyResult(res, text, kind);
  },

  /* ---------------- 结算落草稿（**两个通道共用**） ---------------- */

  /**
   * 抽取结果 → 草稿 → 核对浮层。
   * ⚠️ **抽不准的字段留空 + 写明原因**（B4.5 / B4.7）→ **绝不填一个看起来合理的错值**。
   */
  applyResult(r, text, kind){
    const L = i18n.ns("ledger");
    const isImage = this.data.mode === MODE_IMAGE;
    this.heard = text || "";
    this.kind = kind || "";
    this.typeKey = r.type || ledger.LEDGER_TYPE_EXPENSE;
    this.amountDraft = "";
    this.amountFen = Number(r.amountFen) || 0;
    this.categoryId = r.categoryId || "";
    this.dateISO = r.date || "";
    this.noteDraft = r.note || "";
    // —— 逐字段的原因 ——
    const catName = this.categoryId ? (L.cat[this.categoryId] || "") : "";
    this.reasonAmount = "";
    this.reasonCategory = "";
    this.reasonDate = "";
    this.reasonNote = "";
    (r.reasons || []).forEach(function(d){
      const t = reasonText(d.code, L, catName, isImage);
      if (!t) return;
      if (d.field === "amount") this.reasonAmount = t;
      else if (d.field === "category") this.reasonCategory = t;
      else if (d.field === "date") this.reasonDate = t;
      else if (d.field === "note") this.reasonNote = t;
    }, this);
    // ⚠️ **识图通道**：没找到金额 → 说清楚「没找到金额」（F-04-AC-11 那条「不编造」）。
    if (isImage && !this.amountFen && !this.reasonAmount) this.reasonAmount = L.image.emptyHint;
    this.setData({ stage: "review", recording: false, editing: "", catPickerOpen: false, review: this.buildReview() });
  },

  /* ---------------- 核对浮层：改字段 ---------------- */

  /** 点金额行 → 打开金额编辑器。 */
  onEditAmount(){
    this.setData({ editing: "amount", editValue: this.amountDraft, catPickerOpen: false });
  },

  /** 金额输入（**判据走 L1**；非法值 → 留空 + 行内说明，不写脏值）。 */
  onAmountInput(e){
    const L = i18n.ns("ledger");
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.amountDraft = v;
    const p = ledger.parseAmount(v.trim());
    this.amountFen = p.ok ? p.fen : 0;
    // ⚠️ **非法输入 → 金额行留空 + 写明原因**（不静默丢弃，也不弹 toast 打断输入）。
    this.reasonAmount = p.ok ? "" : (L.err[p.err] || L.err.amount_format);
    this.refreshReview();
  },

  /** 点收支行 → 打开收支选择。 */
  onEditType(){
    this.setData({ editing: "type", catPickerOpen: false });
  },

  /**
   * 改收支类型。
   * ⚠️ **切类型 → 已选分类清空**（与记一笔页同一口径 · B1.1）：
   *   收入分类用在支出上（或反过来）= 集外分类 → 不写脏值。
   */
  onSetType(e){
    const key = String(e.currentTarget.dataset.key || "");
    if (key !== ledger.LEDGER_TYPE_EXPENSE && key !== ledger.LEDGER_TYPE_INCOME) return;
    this.typeKey = key;
    this.categoryId = "";
    this.reasonCategory = "";
    this.setData({ editing: "" });
    this.refreshReview();
  },

  /** 点分类行 → 打开分类选择器（**按当前收支类型给选项**）。 */
  onEditCategory(){
    const L = i18n.ns("ledger");
    const ids = ledger.categoriesFor(this.typeKey);
    const options = ids.map(function(id){ return { id: id, name: L.cat[id] || id }; });
    this.setData({ editing: "", catPickerOpen: true, catOptions: options });
  },

  /** 选一个分类（**单击即选中并关闭**）。 */
  onPickCategory(e){
    const id = String(e.currentTarget.dataset.id || "");
    if (!ledger.isCategory(id, this.typeKey)) return;
    this.categoryId = id;
    this.reasonCategory = "";
    this.setData({ catPickerOpen: false });
    this.refreshReview();
  },

  /** 点日期行 → 打开日期选择（**禁未来**：选择器上界就是今天 · B3.3）。 */
  onEditDate(){
    this.setData({ editing: "date", pickDate: this.dateISO || this.data.today, catPickerOpen: false });
  },

  onDateChange(e){
    const L = i18n.ns("ledger");
    const iso = String(e.detail.value || "");
    const dv = ledger.validateDate(iso, ledger.todayISO());
    if (!dv.ok){
      wx.showToast({ title: L.err[dv.err] || L.err.date_invalid, icon: "none", duration: 1500 });
      return;
    }
    this.dateISO = dv.date;
    this.reasonDate = "";
    this.setData({ editing: "" });
    this.refreshReview();
  },

  /** 点备注行 → 打开备注编辑器。 */
  onEditNote(){
    this.setData({ editing: "note", editValue: this.noteDraft, catPickerOpen: false });
  },

  /** 备注输入（**立即回显**；超 50 字不写进草稿）。 */
  onNoteInput(e){
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.noteDraft = v.length > ledger.LEDGER_NOTE_MAX ? v.slice(0, ledger.LEDGER_NOTE_MAX) : v;
    this.refreshReview();
  },

  /** 收起编辑器。 */
  onCloseEdit(){ this.setData({ editing: "", catPickerOpen: false }); },

  /* ---------------- 核对浮层：确认 / 重来 ---------------- */

  /**
   * 确认 → **只回填空字段**给记一笔页（**不直接落库**）。
   * ⚠️ **交接字段名逐字固定**（与记一笔页约定好的全局字段）：
   *   `{ amountFen, categoryId, date, note }`；**没抽到的字段给空值**（0 / ""）
   *   → 记一笔页据此判断「这个字段要不要填」。
   */
  onConfirm(){
    const app = getApp();
    const fill = {
      amountFen: Number(this.amountFen) > 0 ? Number(this.amountFen) : 0,
      categoryId: this.categoryId || "",
      date: this.dateISO || "",
      note: this.noteDraft || ""
    };
    if (app && app.globalData) app.globalData[FILL_KEY] = fill;
    this.backToForm();
  },

  /** 再说一次（**回到示例态** —— 示例前置是硬前置）。 */
  onAgain(){
    this.bumpFormVersion();
    this.stopTimer();
    this.showExample(false);
  },

  /** 换一张（**回选图器；已填内容不变** · F-04-AC-13）。 */
  onAgainImage(){
    this.bumpFormVersion();
    this.onPick();
  },

  /** 改用手动填（**两条路都不清空任何已填内容**）。 */
  onManual(){
    this.bumpFormVersion();
    this.stopTimer();
    this.backToForm();
  }
});
