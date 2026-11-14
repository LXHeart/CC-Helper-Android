/**
 * P33 待办 · 语音抽取与核对（F-06）
 * ============================================================================
 * **一页四态 + 一个核对浮层**：示例 → 录音 → 识别 → 核对；外加失败 / 空结果两个终态。
 *
 * ⚠️ **示例前置是硬前置**（F-06-AC-01）：进页面**先展示示例**，绝不直接开录 →
 *   没看过示例就录不了。
 *
 * ⚠️ **未配密钥 = 通道不启动**（F-06-AC-07）：`ai.hasKey()` 为假 → **不申请麦克风、
 *   不发请求**，只给一句实话 + 「手动输入」出口。
 *
 * ⚠️ **相对日期由客户端换算**（F-06-AC-04 / AC-12）：基准是**设备本地日期**
 *   （`todo.todayISO()`）→ 模型只转述「明天 / 周五」→ `utils/todo-ai.js` 换算成绝对日期
 *   （12 月 31 日说「明天」= 次年 1 月 1 日）。**页面层不自己算日期**。
 *
 * ⚠️ **大模型不可用 → 静默回落规则兜底**（F-06-AC-09）：**不得**报 `error`、
 *   **不得**说「服务坏了」→ 那是兜底路径，不是一条失败。
 *
 * ⚠️ **上报恰好 1 次**（埋点契约）：上报点在「结算」那一刻；
 *   **识别原文与标题一律不上报**（只报 `result` 与 `text_len`）。
 *
 * ⚠️ **不直接创建待办**（A-06 / F-06-AC-06）：确认后**只把结果交给录入页**
 *   （写 `getApp().globalData.todoVoiceFill` → `wx.navigateBack()`），
 *   **列表里此时还没有新待办**。
 *
 * ⚠️ **录音监听随页面生命周期注销**：RecorderManager 是 App 级全局单例且
 *   **官方没有 offXxx 注销 API** → 离页时把回调顶成空函数 + 置存活标志。
 */
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const core = require("../../utils/core.js");
const ai = require("../../utils/ai.js");
const todo = require("../../utils/todo.js");
const todoAi = require("../../utils/todo-ai.js");

/** 录音时长上限（毫秒）—— **到点自动停**（F-06：最长 30 秒）。 */
const MAX_REC_MS = 30000;

/**
 * ⚠️ **RecorderManager 注销用的共享空函数** —— 官方**没有 offXxx 注销 API**
 *   → onUnload 时只能用「再注册一个空函数」把本页回调顶掉。
 *   共享同一引用，反复进出页面不新增闭包。
 */
const REC_NOOP = function(){};

/**
 * 重复规则 → 显示名（**四档判定走 L1** · 页面层不自己判）。
 * @param {string} repeat
 * @param {Object} L
 * @returns {string}
 */
function repeatText(repeat, L){
  const key = todo.repeatLabelKey(repeat);
  if (!key) return L.add.repeatNone;
  return L.repeat[key] || L.add.repeatNone;
}

/**
 * 核对浮层里的重复下拉选项（**顺序：先「不重复」，再四档**）。
 * @param {Object} L
 * @returns {Array<{key:string,label:string}>}
 */
function repeatOptions(L){
  return [
    { key: todo.TODO_REPEAT_NONE, label: L.add.repeatNone },
    { key: todo.TODO_REPEAT_DAILY, label: L.repeat.daily },
    { key: todo.TODO_REPEAT_WEEKLY, label: L.repeat.weekly },
    { key: todo.TODO_REPEAT_MONTHLY, label: L.repeat.monthly },
    { key: todo.TODO_REPEAT_YEARLY, label: L.repeat.yearly }
  ];
}

/**
 * 到期日 → 完整日期（**带年份** → 跨年的那天不会看错）。
 * ⚠️ 命名空间的**占位符闭集只有 {n}{m}{d}{name}**（L1 单测钉死）→ 这里 {n}=年 · {m}=月 · {d}=日。
 * @param {string} iso "YYYY-MM-DD"
 * @param {Object} L
 * @returns {string}
 */
function dueText(iso, L){
  if (!todo.isRealDate(iso)) return "";
  const p = String(iso).split("-");
  return i18n.fmt(L.due.fullDate, { n: Number(p[0]), m: Number(p[1]), d: Number(p[2]) });
}

/**
 * 阶段 → 读屏状态名（**无障碍 · UX-A-16 · 体验规范 §2.4 C-01**）。
 * ⚠️ **不用 `aria-live`**（小程序不支持）→ 状态名挂在**随状态更新的元素**的
 *   `aria-label` 上 → 读屏聚焦到该元素时能听到当前状态。
 * ⚠️ **值全部来自 i18n 字典**（`capture.state*`）→ 页面层不写中文字面量。
 * ⚠️ **键与 `stage` 的取值一一对应** → WXML 里 `stageNames[stage]` 直接取，
 *   不用在每个 `setData` 点同步一份字符串 → **不会漏、不会漂**。
 * @param {Object} L `i18n.ns("todo")`
 * @returns {Object} 阶段 → 读屏状态名
 */
function stageNames(L){
  return {
    example: L.capture.stateExample,
    recording: L.capture.stateRecording,
    extracting: L.capture.stateExtracting,
    review: L.capture.stateReview,
    error: L.capture.stateError,
    empty: L.capture.stateEmpty
  };
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 阶段：example / recording / extracting / review / error / empty。 */
    stage: "example",
    /**
     * ⚠️ **无障碍 · UX-A-16（§2.4 C-01）**：阶段 → 读屏状态名。
     * ⚠️ **键与 `stage` 的取值一一对应** → WXML 用 `stageNames[stage]` 取，
     *   **不在每个 `setData` 点同步字符串** → 少一处更新 = 少一处漏。
     */
    stageNames: {},
    /** 是否已配置识别密钥（**未配置 → 通道不启动** · F-06-AC-07）。 */
    hasKey: false,
    /**
     * ⚠️ **麦克风权限被拒过**（D-168「入口状态」那一件：语音入口**置灰**并说明原因）。
     *   → 被拒后再点入口**不再反复弹权限框**，直接给「原因 + 去设置 + 手动出口」。
     */
    recordDenied: false,
    /** 设备本地今天（**相对日期的基准**）。 */
    today: "",
    /** 日期选择器下界。 */
    minDate: "2000-01-01",
    /** 重复下拉的选项（**「不重复」+ 四档**）。 */
    repeatOptions: [],
    /** 重复下拉的当前下标。 */
    repeatIndex: 0,
    /** 录音中。 */
    recording: false,
    /** 已录秒数。 */
    recSeconds: 0,
    /** 计时文案（**带占位符 → 先 fmt 再渲染**）。 */
    timerText: "0",
    /** 失败态的原因（已 fmt）。 */
    errHint: "",
    /** 核对浮层数据（**null = 还没进核对态**）。 */
    review: null,
    /** 正在改哪个字段（"" / title / due / repeat / note）。 */
    editing: "",
    /** 编辑器的初始值（**只设一次** → 输入中不回写，避免光标跳到末尾）。 */
    editValue: "",
    /** 日期选择器的当前值。 */
    pickDate: ""
  },

  onLoad(query){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.capture.title");
    const L = i18n.ns("todo");
    const today = todo.todayISO();
    this.setData({
      stage: "example",
      stageNames: stageNames(L),
      hasKey: ai.hasKey(),
      today: today,
      pickDate: today,
      repeatOptions: repeatOptions(L)
    });
    // —— 双重失效标识（防串）：表单生命周期版本 / 识别请求序号 ——
    this.formVersion = 0;
    this.recogSeq = 0;
    this._recAlive = true;
    this._recBound = false;
    this.timerId = null;
    this.maxTimerId = null;
    /** 标题草稿（**落库用的原始文本**，不走 data → 输入时不回写）。 */
    this.titleDraft = "";
    /** 备注草稿。 */
    this.noteDraft = "";
    /** 取消过（**取消 → 不发识别请求、不上报**）。 */
    this.canceled = false;
    // ⚠️ **示例前置是硬前置**：进页面先展示示例，**绝不直接开录**。
    this.showExample(true);
  },

  onShow(){
    fmt.setNavTitle("todo.capture.title");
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

  onUnload(){
    // ⚠️ 卸载后页面实例的 setData 无效且危险 → 版本 +1 使所有在飞回调失效。
    this.bumpFormVersion();
    this.stopTimer();
    // ⚠️ **录音监听随页面销毁注销**（官方**没有 offXxx API**）：
    //   ① 存活标志置假 → 本页回调整体 no-op；
    //   ② 共享空函数覆盖注册 → 断开全局单例对本页闭包的引用；
    //   ③ 录音进行中离页 → 主动 stop（不留后台录音）。
    this._recAlive = false;
    try{
      const rec = wx.getRecorderManager();
      rec.onStart(REC_NOOP); rec.onError(REC_NOOP); rec.onStop(REC_NOOP);
      if (this.data.recording) rec.stop();
    }catch(e){ /* 拿不到单例时只能依赖存活标志 */ }
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空待办」/「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后**语音临时结果与在飞识别必须失效**
   *   （F-07-AC-10 / AC-14：「旧草稿、识别结果、撤销引用失效」）。
   * ⚠️ 本页的会话临时态 = **标题 / 备注草稿 + 在飞识别请求**。
   */
  invalidateSessionState(){
    this.bumpFormVersion();                 // ⚠️ 在飞识别结果作废（回来也不回填）
    this.stopTimer();
    this.canceled = true;                   // ⚠️ 不让停止事件再发识别请求
    this.titleDraft = "";
    this.noteDraft = "";
    this.setData({ stage: "example", recording: false, review: null, editing: "", errHint: "" });
  },

  /* ---------------- 示例态 ---------------- */

  /**
   * 展示示例态（**示例前置是硬前置** · F-06-AC-01）。
   * ⚠️ **示例曝光每次展示报一次**（「再说一次」回到示例 → 又展示了一次 → 又报一次）。
   */
  showExample(first){
    if (first){
      this.setData({ stage: "example" });
    } else {
      this.setData({
        stage: "example",
        recording: false,
        review: null,
        editing: "",
        errHint: ""
      });
    }
    track.track("todo_voice_example_view");
  },

  /* ---------------- 开始录音 ---------------- */

  /**
   * 点「点这里开始说」（**示例已看过** —— 硬前置在示例态）。
   * ⚠️ **未配密钥 = 通道不启动**：不申请麦克风、不发请求，只给一句实话 + 「手动输入」出口。
   * ⚠️ **权限已被拒过 → 不再反复弹权限框**（D-168）：直接给三件套。
   */
  onStart(){
    const L = i18n.ns("todo");
    if (!ai.hasKey()){
      this.setData({ hasKey: false });
      wx.showModal({
        title: L.capture.needKey,
        content: L.capture.permissionGuide,
        confirmText: L.capture.manualEntry,
        cancelText: L.add.cancel,
        success: function(res){ if (res.confirm) this.onManual(); }.bind(this)
      });
      return;
    }
    if (this.data.recordDenied){ this.onRecordDenied(); return; }
    this.authorizeRecord();
  },

  /**
   * 「去设置」按钮（**用户点击直接触发** · D-168）。
   * ⚠️ 打开的是**小程序设置页**（`wx.openSetting`）→ 用户可重新开启录音权限
   *   （**永久拒绝后恢复权限的唯一程序化路径**）。
   */
  onOpenSetting(){
    try{ wx.openSetting({}); }catch(e){}
  },

  /** 申请录音权限（**拒绝 → 三件套** · D-168）。 */
  authorizeRecord(){
    const self = this;
    const L = i18n.ns("todo");
    const start = function(){ self.startRecording(); };
    try{
      wx.authorize({
        scope: "scope.record",
        success: start,
        fail: function(){ self.onRecordDenied(); }
      });
    }catch(e){ start(); }
  },

  /**
   * **麦克风权限被拒**（D-168 三件套：原因提示 + 「去设置」+ 手动出口）。
   * ============================================================================
   * ⚠️ **三件套缺一不可**（F-01 异常表「麦克风权限被拒」行 · D-165 三分类模板）：
   *   ① **原因提示**：弹窗标题说清「没有麦克风权限」；
   *   ② **「去设置」按钮** → `wx.openSetting`（小程序设置页 → 用户可重新开启录音权限；
   *      **永久拒绝后恢复权限的唯一程序化路径**）；
   *   ③ **手动出口** → 回原表单手填（**手填路径完全不受影响** · F-01-AC-07）。
   * ⚠️ **入口状态**：被拒后语音入口**置灰**并说明原因（D-168「入口状态」那一件）。
   * ⚠️ `wx.openSetting` 必须**由用户点击触发**（放在弹窗确认回调里）。
   */
  onRecordDenied(){
    const L = i18n.ns("todo");
    const self = this;
    // ⚠️ **入口置灰**（D-168）：记住这次被拒 → 入口显示「权限没开」。
    this.setData({ recordDenied: true });
    wx.showModal({
      title: L.capture.recordDenied,
      content: L.capture.permissionGuide,
      confirmText: L.capture.goSetting,
      cancelText: L.capture.manualEntry,
      success: function(res){
        if (res.confirm){
          // ⚠️ **「去设置」** → 打开小程序设置页（用户可重新开启录音权限）。
          try{ wx.openSetting({}); }catch(e){}
          return;
        }
        if (res.cancel) self.onManual();      // ⚠️ **手动出口** → 回原表单（输入全保留）
      }
    });
  },

  /** 去设置（**AS-1 方案 A：设置页不再是 tab 页 → `navigateTo`**；来源页实例保活）。 */
  onGoSetting(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /* ---------------- 录音态 ---------------- */

  /** 开始录音（**录音参数照抄瘦了么的语音页** · §14.4 官方口径 OF-10）。 */
  startRecording(){
    const rec = wx.getRecorderManager();
    // ⚠️ **监听必须先注册、再 start()**（官方示例的顺序：先 start 后注册有丢事件风险）。
    this.bindRecorderListeners(rec);
    // ⚠️ **采样率与编码码率必须成对取值**，否则**直接录音失败**（不是音质差）。
    rec.start({
      duration: MAX_REC_MS,
      sampleRate: 8000,
      encodeBitRate: 48000,
      numberOfChannels: 2,
      format: "aac",
      audioSource: "voice_recognition"
    });
    this.canceled = false;
    this.setData({ stage: "recording", recording: true, recSeconds: 0 });
    this.startTimer();
    track.track("todo_voice_record");
  },

  /**
   * ⚠️ **录音监听的稳定绑定**：RecorderManager 是 **App 级全局单例**、官方**没有
   *   offXxx 注销 API** → ① 回调是页面实例上的**稳定引用**且每个生命周期**只注册一次**
   *   （反复「开始录音」不重复注册 → 一次停止事件至多一次识别请求）；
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
        self.finishError("unknown");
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

  /** 录音计时（**用 setTimeout 递归，不用 setInterval** —— §14.4 禁 setInterval）。 */
  startTimer(){
    const self = this;
    this.stopTimer();
    this.recStartedAt = Date.now();
    const tick = function(){
      if (!self.data.recording) return;
      const s = Math.floor((Date.now() - self.recStartedAt) / 1000);
      const L = i18n.ns("todo");
      self.setData({ recSeconds: s, timerText: i18n.fmt(L.capture.timerText, { n: s }) });
      self.timerId = setTimeout(tick, 250);
    };
    this.timerId = setTimeout(tick, 250);
    // ⚠️ **30 秒到点自动结束**：录音器自己也会到点停，这里再兜一层。
    this.maxTimerId = setTimeout(function(){
      if (!self.data.recording) return;
      try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时靠录音器自己到点停 */ }
    }, MAX_REC_MS);
  },

  stopTimer(){
    if (this.timerId){ clearTimeout(this.timerId); this.timerId = null; }
    if (this.maxTimerId){ clearTimeout(this.maxTimerId); this.maxTimerId = null; }
  },

  /** 说完了（手动结束录音 → 进入识别）。 */
  onStopRecord(){
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时什么都不做 */ }
  },

  /** 取消录音（**回上一屏；不产生任何待办、不上报**）。 */
  onCancel(){
    // ⚠️ **先置取消标志** → 录音器 stop 触发的 onStop 回调**不会**发起识别请求。
    this.canceled = true;
    this.bumpFormVersion();
    this.stopTimer();
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时忽略 */ }
    this.setData({ stage: "example", recording: false });
    this.backToAdd();
  },

  /* ---------------- 识别与结算 ---------------- */

  /** 录音结束 → 走 ASR（**第一跳**）。 */
  recognize(res){
    const self = this;
    // ⚠️ **取消过 → 不发请求**（取消不是一次语音尝试）。
    if (this.canceled) return;
    // ⚠️ **识别请求 stamp**：asr 与抽取两跳回来先验 `isRecogCurrent`。
    const stamp = this.stampRecog();
    this.setData({ stage: "extracting" });
    const path = (res && res.tempFilePath) || "";
    if (!path){ this.finishError("unknown"); return; }
    ai.asr(path, "aac").then(function(r){
      if (!self.isRecogCurrent(stamp)) return;      // 迟到结果不回填、不弹旧浮层
      const text = (r && r.text) ? String(r.text) : "";
      self.extractAndSettle(text, stamp);
    }).catch(function(err){
      if (!self.isRecogCurrent(stamp)) return;      // 旧请求的失败也不覆盖新状态
      // ⚠️ **ASR 失败 = 真失败**（`error` 只在这里报）。
      self.finishError(err && err.message);
    });
  },

  /**
   * 识别原文 → 抽取 + 结算（**第二跳**）。
   * ⚠️ **大模型抽取失败 → 静默回落规则兜底**（F-06-AC-09）：**不得**报 `error`、
   *   **不得**说「识别失败」→ 否则用户以为服务坏了 → 放弃这个通道。
   */
  extractAndSettle(text, stamp){
    const self = this;
    const today = this.data.today || todo.todayISO();
    // ⚠️ **规则兜底先算好**（纯本地、零成本）：主路径能用就用主路径，
    //   主路径缺的字段**由兜底补空**（F-06 §抽取策略「合并」行）。
    const fb = todoAi.ruleFallback(text, today);
    if (!text || !text.trim()){
      this.settle(null, fb, stamp, text);
      return;
    }
    ai.extract(text, todoAi.buildExtractPrompt(today)).then(function(res){
      if (!self.isRecogCurrent(stamp)) return;
      const model = todoAi.parseExtract(res && res.raw ? res.raw : null, today, text);
      self.settle(model, fb, stamp, text);
    }).catch(function(){
      if (!self.isRecogCurrent(stamp)) return;
      // ⚠️ **抽取失败 ≠ 识别失败** → 静默回落规则兜底。
      self.settle(null, fb, stamp, text);
    });
  },

  /**
   * 结算（**上报点** · 埋点契约：每次尝试**恰好 1 次**）。
   * @param {Object|null} model 大模型抽取结果（null = 没走通）
   * @param {Object} fb 规则兜底结果
   * @param {Object} stamp 识别请求 stamp
   * @param {string} text 识别原文（**只报长度，不报原文**）
   */
  settle(model, fb, stamp, text){
    if (!this.isRecogCurrent(stamp)) return;
    const L = i18n.ns("todo");
    const m = model || {};
    const f = fb || {};
    // —— 主路径优先、兜底补空 ——
    const title = m.title || f.title || "";
    const dueISO = m.dueISO || f.dueISO || "";
    const repeat = m.repeat || f.repeat || "";
    const note = m.note || f.note || "";
    const modelFilled = !!(m.title || m.dueISO || m.repeat || m.note);
    const anyFilled = !!(title || dueISO || repeat || note);

    // ⚠️ **上报点在「结算」这一刻**；保存时不再报（否则一次尝试报两次）。
    const result = !anyFilled ? "empty" : (modelFilled ? "ok" : "fallback");
    track.track("todo_voice_result", { result: result, text_len: String(text || "").length });

    // —— 一个字段都没抽到 → 空结果态（**不是失败** → 不报 error）——
    if (!anyFilled){
      this.setData({
        stage: "empty",
        recording: false,
        review: null,
        editing: ""
      });
      return;
    }

    this.titleDraft = title;
    this.noteDraft = note;
    this.setData({
      stage: "review",
      recording: false,
      editing: "",
      repeatIndex: this.indexOfRepeat(repeat),
      review: {
        heard: text || "",
        title: title,
        dueISO: dueISO,
        dueText: dueISO ? dueText(dueISO, L) : "",
        repeat: repeat,
        repeatText: repeatText(repeat, L),
        note: note,
        // ⚠️ **兜底说明**（只在真走了兜底时出现；**不提示成「服务坏了」**）。
        fallbackHint: result === "fallback" ? L.capture.fallback : ""
      }
    });
  },

  /** 重复规则 → 下拉里的下标。 */
  indexOfRepeat(repeat){
    const opts = this.data.repeatOptions || [];
    for (let i = 0; i < opts.length; i++){
      if (opts[i].key === (repeat || "")) return i;
    }
    return 0;
  },

  /** ASR 失败（**唯一会报 `error` 的地方**）。 */
  finishError(code){
    const L = i18n.ns("todo");
    // ⚠️ **错误码 → 分类走 L1**（`core.classifyAiError`）：页面层不私藏映射表。
    const kind = core.classifyAiError(code || "");
    let hint = L.capture.failed;
    if (kind === "network") hint = L.capture.networkFail;
    else if (kind === "no_key") hint = L.capture.needKey;
    else if (kind === "domain_blocked" || kind === "server" || kind === "upstream") hint = L.capture.unavailable;
    // ⚠️ **上报点**：识别通道失败 → `error`；**只报长度，不报原文**。
    track.track("todo_voice_result", { result: "error", text_len: 0 });
    this.setData({
      stage: "error",
      recording: false,
      review: null,
      editing: "",
      errHint: hint
    });
  },

  /* ---------------- 核对浮层：改字段 ---------------- */

  /** 点标题行 → 打开标题编辑器。 */
  onEditTitle(){
    this.setData({ editing: "title", editValue: this.titleDraft });
  },

  /** 标题输入（**立即回显在清单里**）。 */
  onTitleInput(e){
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.titleDraft = v;
    const review = Object.assign({}, this.data.review, { title: v });
    this.setData({ review: review });
  },

  /** 点到期日行 → 打开日期选择。 */
  onEditDue(){
    const review = this.data.review;
    this.setData({ editing: "due", pickDate: (review && review.dueISO) || this.data.today });
  },

  onDueChange(e){
    const L = i18n.ns("todo");
    const iso = String(e.detail.value || "");
    // ⚠️ **日历合法性判定走 L1**（页面层不自己判闰年）。
    if (!todo.isRealDate(iso)){
      wx.showToast({ title: L.err.date_invalid, icon: "none", duration: 2000 });
      return;
    }
    const review = Object.assign({}, this.data.review, {
      dueISO: iso,
      dueText: dueText(iso, L)
    });
    this.setData({ review: review, editing: "", pickDate: iso });
  },

  /** 清掉到期日（**「不设日期」**）。 */
  onClearDue(){
    const review = Object.assign({}, this.data.review, { dueISO: "", dueText: "" });
    this.setData({ review: review, editing: "" });
  },

  /** 点重复行 → 打开重复下拉。 */
  onEditRepeat(){
    this.setData({ editing: "repeat" });
  },

  onRepeatChange(e){
    const L = i18n.ns("todo");
    const idx = Number(e.detail.value);
    const opts = this.data.repeatOptions || [];
    const opt = opts[idx];
    if (!opt) return;
    const review = Object.assign({}, this.data.review, {
      repeat: opt.key,
      repeatText: repeatText(opt.key, L)
    });
    this.setData({ review: review, editing: "", repeatIndex: idx });
  },

  /** 点备注行 → 打开备注编辑器。 */
  onEditNote(){
    this.setData({ editing: "note", editValue: this.noteDraft });
  },

  /** 备注输入（**立即回显**）。 */
  onNoteInput(e){
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.noteDraft = v;
    const review = Object.assign({}, this.data.review, { note: v });
    this.setData({ review: review });
  },

  /** 收起编辑器。 */
  onCloseEdit(){ this.setData({ editing: "" }); },

  /* ---------------- 核对浮层：确认 / 重来 ---------------- */

  /**
   * 确认 → **回填录入页**（**不直接创建待办** · A-06 / F-06-AC-06）。
   * ⚠️ **跨页交接约定**（与录入页约定好的字段名，逐字不改）：
   *   `getApp().globalData.todoVoiceFill = { title, dueISO, repeat, note }`
   *   → 录入页在 `onShow` 里读它、**读完即清空**（**本页不写、不清**）。
   */
  onApply(){
    const L = i18n.ns("todo");
    const review = this.data.review;
    if (!review) return;
    const title = String(this.titleDraft == null ? "" : this.titleDraft).trim();
    const note = String(this.noteDraft == null ? "" : this.noteDraft);
    const dueISO = String(review.dueISO || "");
    const repeat = String(review.repeat || "");
    // ⚠️ **校验走 L1**（判据只有一份）：标题空 / 重复缺到期日 → 都不放行。
    const v = todo.validateTask({ title: title, dueISO: dueISO, repeat: repeat, note: note });
    if (!v.ok){
      wx.showToast({ title: L.err[v.err] || L.err.title_empty, icon: "none", duration: 2000 });
      return;
    }
    const app = getApp();
    app.globalData = app.globalData || {};
    app.globalData.todoVoiceFill = {
      title: title,
      dueISO: dueISO,
      repeat: repeat,
      note: note
    };
    this.backToAdd();
  },

  /** 再说一次（**回到示例态** —— 示例前置是硬前置）。 */
  onAgain(){
    this.resetToExample();
  },

  /** 回到示例态（**清掉核对浮层，让在飞请求作废**）。 */
  resetToExample(){
    this.bumpFormVersion();
    this.stopTimer();
    this.showExample(false);
  },

  /** 改用手动填（**两条路都不清空任何已填内容**）。 */
  onManual(){
    this.bumpFormVersion();
    this.stopTimer();
    this.backToAdd();
  },

  /* ---------------- 导航 ---------------- */

  /** 回录入页（**回填的落点**）。 */
  backToAdd(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/todo/add" });
  }
});
