/**
 * P24 瘦了么 · 语音记一次（阶段三 S3 · F-03）
 * ============================================================================
 * **一页四态 + 一个核对浮层**：示例 → 录音 → 抽取 → 核对；外加失败 / 空结果两个终态。
 *
 * ⚠️ **换算 / 相对日期 / 区间 / 未来日期一律走 L1**（`utils/weight.js` 的
 *   `settleWeightVoice`）—— 页面层自己算一遍 = 两套真相，改一边另一边就漂。
 *   模型**只负责「听到了什么」**，不负责「记成什么」（§9.2.5）。
 *
 * ⚠️ **示例前置是硬前置**（F03-B2）：进页面**先展示示例**，绝不直接开录；
 *   「开始录音」只在示例态出现 → 没看过示例就录不了。
 *
 * ⚠️ **未配密钥 = 通道不启动**（F03-B1）：`ai.hasKey()` 为假 → **不申请麦克风、
 *   不发请求**，只给一句实话 + 「去设置」。
 *
 * ⚠️ **上报恰好 1 次**（F03-B10 / F-03-AC-12）：**上报点在「结算」那一刻**
 *   （`finishSettle` / ASR 失败那一刻）；**保存时不再报**（否则一次尝试报两次）。
 *   识别原文与体重数值**一律不上报**（F03-B15）—— 只报 `result` 与 `text_len`。
 *
 * ⚠️ **两级异步防串**：asr 与抽取是**两跳**，回来时必须确认「还是当前这一次」
 *   → `formVersion` / `recogSeq` 两重 stamp（模式照抄保质期管家的添加页）。
 *
 * ⚠️ **录音监听随页面生命周期注销**：RecorderManager 是 App 级全局单例且
 *   **官方没有 offXxx 注销 API** → 离页时把回调顶成空函数 + 置存活标志
 *   （模式照抄保质期管家的添加页）。
 *
 * ⚠️ **取消 = 不产生任何副作用**（F-03-AC-13）：不发识别请求、不上报、不落库，
 *   **已手填内容一条都不动**。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");
const weightAi = require("../../utils/weight-ai.js");
const ai = require("../../utils/ai.js");
const handoff = require("../../utils/weight-handoff.js");

/**
 * ⚠️ **RecorderManager 注销用的共享空函数** —— 官方**没有 offXxx 注销 API**
 *   → onUnload 时只能用「再注册一个空函数」把本页回调顶掉。
 *   共享同一引用，反复进出页面不新增闭包。
 */
const REC_NOOP = function(){};

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天（本地时区；**不用 locale 格式化接口** —— 小程序端禁 H5 写法）。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 记录 id（**系统生成**：`w_` + 毫秒时间戳 + 随机串）。 */
function newId(){
  return "w_" + Date.now() + "_" + Math.random().toString(36).slice(2, 8);
}

/** 日期 → 「{m} 月 {d} 日」/ 跨年时「{y} 年 {m} 月 {d} 日」（F06-B2）。 */
function dateText(iso, L){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return "";
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (y !== new Date().getFullYear()) return i18n.fmt(L.date.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.date.monthDay, { m: m, d: d });
}

/** 单位键 → 显示名（公斤 / 斤 / 磅；「克」能被听到但不是录入单位 · B1.2）。 */
function unitName(L, key){
  if (key === "g") return L.voice.gramUnit;
  return L.unit[key] || L.unit.kg;
}

/**
 * **原值是否越界**（F-02-AC-24 · 「不被取整救活」）。
 * ⚠️ 与录入页**同一判据**：用户手改核对浮层里的体重时，也不许靠取整把越界值救活。
 * ⚠️ **换算一律走 L1 的 `toGrams`** → 页面层不自己写第二套换算。
 * @param {string} text 原始输入
 * @param {string} unit 录入单位（本页恒为公斤）
 * @returns {boolean} true = 原值越界（该拒）
 */
function rawOutOfRange(text, unit){
  const p = weight.parseNumber(text);
  if (!p.ok) return false;
  const g = weight.toGrams(p.value, unit);
  if (g == null) return false;
  return g < weight.WT_MIN_G || g > weight.WT_MAX_G;
}

/** 被丢弃的字段 → 可读原因（**如实说明，不吞掉原因** · F03-B13 / B14）。 */
function droppedReason(L, code){
  if (code === weight.WT_ERR.RANGE) return L.voice.droppedRange;
  if (code === weight.WT_ERR.FUTURE) return L.voice.droppedFuture;
  if (code === weight.WT_ERR.UNIT) return L.voice.droppedUnit;
  return L.voice.droppedOther;
}

/**
 * 阶段 → 读屏状态名（**无障碍 · UX-A-16 · 体验规范 §2.4 C-01**）。
 * ⚠️ **不用 `aria-live`**（小程序不支持）→ 状态名挂在**随状态更新的元素**的
 *   `aria-label` 上 → 读屏聚焦到该元素时能听到当前状态。
 * ⚠️ **值全部来自 i18n 字典**（`voice.state*`）→ 页面层不写中文字面量。
 * ⚠️ **键与 `stage` 的取值一一对应** → WXML 里 `stageNames[stage]` 直接取，
 *   不用在每个 `setData` 点同步一份字符串 → **不会漏、不会漂**。
 * @param {Object} L `i18n.ns("weight")`
 * @returns {Object} 阶段 → 读屏状态名
 */
function stageNames(L){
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
    /**
     * ⚠️ **布尔 loading**：L2 会等它变成 false。
     * 本页**不依赖读盘**（读盘只为拿显示单位）→ 一开始就是 false，**不许卡在 true**。
     */
    loading: false,
    /** 入口来源（`home` / `add`；缺省按 `home`）。 */
    from: "home",
    /** 阶段：example / recording / extracting / review / error / empty。 */
    stage: "example",
    /**
     * ⚠️ **无障碍 · UX-A-16（§2.4 C-01）**：阶段 → 读屏状态名。
     * ⚠️ **键与 `stage` 的取值一一对应** → WXML 用 `stageNames[stage]` 取，
     *   **不在每个 `setData` 点同步字符串** → 少一处更新 = 少一处漏。
     */
    stageNames: {},
    /** 是否已配置识别密钥（**未配置 → 通道不启动** · F03-B1）。 */
    hasKey: false,
    /** 设备本地今天。 */
    today: "",
    /** 日期选择器下界。 */
    minDate: "2000-01-01",
    /** 语法要点③（**带占位符 → 必须先 fmt 再渲染**）。 */
    point3Text: "",
    /** 录音中。 */
    recording: false,
    /** 已录秒数。 */
    recSeconds: 0,
    /** 计时文案（**带占位符 → 先 fmt 再渲染**）。 */
    timerText: "0",
    /** 失败态的原因（已 fmt）。 */
    errHint: "",
    /** 空结果态的说明。 */
    emptyHint: "",
    /** 核对浮层数据（**null = 还没进核对态**）。 */
    review: null,
    /** 正在改哪个字段（"" / weight / date / note）。 */
    editing: "",
    /** 编辑器的初始值（**只设一次** → 输入中不回写，避免光标跳到末尾）。 */
    editValue: "",
    /** 日期选择器的当前值。 */
    pickDate: "",
    /** 保存中（防重复点击）。 */
    saving: false,
    /**
     * ⚠️ **麦克风权限已被拒过**（D-168 · 三件套的「入口状态」那一件）：
     *   `true` = 被拒过 → **不再申请权限**（不反复弹权限框）+ 入口置灰；
     *   `false` = 没被拒过（或用户已在设置页重新打开）→ 可点。
     */
    recordDenied: false
  },

  onLoad(query){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.voice.title");
    // ⚠️ **缺省按 `home`**（F-03 的两个入口：`from=home` / `from=add`）。
    this.from = (query && query.from === "add") ? "add" : "home";
    const today = todayISO();
    this.setData({
      from: this.from,
      today: today,
      pickDate: today,
      hasKey: ai.hasKey(),
      stage: "example",
      stageNames: stageNames(i18n.ns("weight"))
    });
    // ⚠️ **示例前置是硬前置**（F03-B2）：进页面先展示示例，**绝不直接开录**。
    this.showExample(true);
    // —— 双重失效标识（防串）：表单生命周期版本 / 识别请求序号 ——
    this.formVersion = 0;
    this.recogSeq = 0;
    this._recAlive = true;
    this._recBound = false;
    this.timerId = null;
    this.maxTimerId = null;
    /** 体重草稿（**落库用的原始文本**，不走 data → 输入时不回写）。 */
    this.weightDraft = "";
    /** 备注草稿。 */
    this.noteDraft = "";
    /** 取消过（**取消 → 不发识别请求、不上报** · F-03-AC-13）。 */
    this.canceled = false;
    this.loadUnit();
    // ⚠️ **读盘就绪后再刷一次显示单位**（设置里换过单位 → 示例页的提示要跟得上）。
    //   ⚠️ **用 `Promise.resolve` 包一层**：就绪信号只保证「能 then」，
    //   不保证「有 catch」→ 直接 `.then(...).catch(...)` 会在 onLoad 里抛错 → 白屏。
    const self = this;
    const app = getApp();
    if (app && app.globalData.ready){
      Promise.resolve(app.globalData.ready).then(function(){ self.loadUnit(); })
        .catch(function(){ /* 读盘失败：用默认单位，不影响录音 */ });
    }
  },

  /** 设置里的显示单位（**只说数字时用** · L1 的 `defaultUnit`）。 */
  loadUnit(){
    const L = i18n.ns("weight");
    let unit = "kg";
    try{
      const s = weight.normSettings(core.getDB().weightSettings);
      if (s && s.unit) unit = s.unit;
    }catch(e){ /* 读不到就用默认单位 */ }
    this.defaultUnit = unit;
    this.setData({ point3Text: i18n.fmt(L.voice.point3, { u: L.unit[unit] }) });
  },

  /**
   * ⚠️ **缺密钥「去设置」返回后刷新密钥状态**（T-003 接线 · **流程态保留**）：
   *   从设置中心回来 → 密钥可能配好了 → 刷新 `hasKey`；
   *   ⚠️ **但绝不动 `stage`**（用户已经看到的示例 / 录音 / 核对态**原样保留**
   *   → 回设置页配个密钥，回来还在同一步，不需要从头再来）。
   */
  onShow(){
    const hasKey = ai.hasKey();
    if (hasKey !== this.data.hasKey) this.setData({ hasKey: hasKey });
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

  /* ---------------- 示例态 ---------------- */

  /**
   * 展示示例态（**示例前置是硬前置** · F03-B2）。
   * ⚠️ **示例曝光每次展示报一次**（「重新说」回到示例 → 又展示了一次 → 又报一次）。
   *   ⚠️ 这与 `weight_voice_result` 的「一次尝试恰好 1 次」是**两件事**（那条管结算）。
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
        errHint: "",
        emptyHint: ""
      });
    }
    track.track("weight_voice_example_view");
  },

  /** 开始录音（**示例已看过** —— 硬前置在示例态，F03-B2）。 */
  onStart(){
    const L = i18n.ns("weight");
    // ⚠️ **未配密钥 = 通道不启动**（F03-B1）：不申请麦克风、不发请求。
    if (!ai.hasKey()){
      this.setData({ hasKey: false });
      wx.showToast({ title: L.voice.needKeyHint, icon: "none", duration: 2000 });
      return;
    }
    // ⚠️ **已被拒过 → 不再申请**（D-168「不反复弹权限框」）→ 直接给三件套。
    if (this.data.recordDenied){ this.onRecordDenied(); return; }
    this.authorizeRecord();
  },

  /** 申请录音权限（**拒绝 → 三件套** · D-168）。 */
  authorizeRecord(){
    const self = this;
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
   * **麦克风权限被拒**（D-168 三件套：原因 + 「去设置」+ 手动出口）。
   * ============================================================================
   * ⚠️ **三件套缺一不可**：
   *   ① **原因提示**：弹窗标题说清「没有麦克风权限」；
   *   ② **「去设置」** → `wx.openSetting`（小程序设置页 → 用户可重新开启录音权限；
   *      **永久拒绝后恢复权限的唯一程序化路径**）；
   *   ③ **手动出口** → 回手填（**手填路径完全不受影响**）。
   * ⚠️ **入口状态**：被拒后入口**置灰**并说明原因 → 再点「开始录音」**不再申请权限**
   *   （不反复弹权限框 = 用户能自己决定什么时候去设置里打开）。
   * ⚠️ `wx.openSetting` 必须**由用户点击触发**（放在弹窗确认回调里）。
   */
  onRecordDenied(){
    const L = i18n.ns("weight");
    const self = this;
    // ⚠️ **入口置灰**（D-168「入口状态」）：记住这次被拒 → 不再申请权限。
    this.setData({ recordDenied: true });
    wx.showModal({
      title: L.voice.permissionDenied,
      content: L.voice.permissionGuide,
      confirmText: L.voice.goSetting,
      cancelText: L.voice.manual,
      success: function(res){
        if (res.confirm){
          // ⚠️ **「去设置」** → 打开小程序设置页（用户可重新开启录音权限）。
          self.onOpenSetting();
          return;
        }
        if (res.cancel) self.onManual();      // ⚠️ **手动出口** → 回手填（已填内容全保留）
      }
    });
  },

  /**
   * 「去设置」按钮（**用户点击直接触发** · D-168）→ `wx.openSetting`。
   * ⚠️ 打开的是**小程序设置页** → 用户可重新开启麦克风权限。
   */
  onOpenSetting(){
    const self = this;
    try{
      wx.openSetting({
        success: function(res){
          // ⚠️ 用户在设置页重新打开了麦克风 → 入口解除置灰（可以再录一次）。
          const auth = (res && res.authSetting) ? res.authSetting["scope.record"] : false;
          if (auth) self.setData({ recordDenied: false });
        }
      });
    }catch(e){}
  },

  /** 去设置（**AS-1 方案 A：设置页不再是 tab 页 → `navigateTo`**；来源页实例保活）。 */
  onGoSetting(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /* ---------------- 录音态 ---------------- */

  /** 开始录音（**录音参数照抄保质期管家** · §14.4 官方口径 OF-10）。 */
  startRecording(){
    const rec = wx.getRecorderManager();
    // ⚠️ **监听必须先注册、再 start()**（官方示例的顺序：先 start 后注册有丢事件风险）。
    this.bindRecorderListeners(rec);
    // ⚠️ **采样率与编码码率必须成对取值**，否则**直接录音失败**（不是音质差）。
    rec.start({
      duration: weight.WT_VOICE_MAX_MS,   // 30 秒（F03-B3 · 与保质期管家同一个上限）
      sampleRate: 8000,
      encodeBitRate: 48000,
      numberOfChannels: 2,
      format: "aac",
      audioSource: "voice_recognition"
    });
    this.canceled = false;
    this.setData({ stage: "recording", recording: true, recSeconds: 0 });
    this.startTimer();
    track.track("weight_voice_record");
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
      const L = i18n.ns("weight");
      self.setData({ recSeconds: s, timerText: i18n.fmt(L.voice.timerText, { s: s }) });
      self.timerId = setTimeout(tick, 250);
    };
    this.timerId = setTimeout(tick, 250);
    // ⚠️ **30 秒到点自动结束**（F03-B3）：录音器自己也会到点停，这里再兜一层。
    this.maxTimerId = setTimeout(function(){
      if (!self.data.recording) return;
      try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时靠录音器自己到点停 */ }
    }, weight.WT_VOICE_MAX_MS);
  },

  stopTimer(){
    if (this.timerId){ clearTimeout(this.timerId); this.timerId = null; }
    if (this.maxTimerId){ clearTimeout(this.maxTimerId); this.maxTimerId = null; }
  },

  /** 说完了（手动结束录音 → 进入抽取）。 */
  onStopRecord(){
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时什么都不做 */ }
  },

  /** 取消录音（**回上一屏；已手填内容一条都不动；不产生记录、不上报**）。 */
  onCancel(){
    // ⚠️ **先置取消标志** → 录音器 stop 触发的 onStop 回调**不会**发起识别请求。
    this.canceled = true;
    this.bumpFormVersion();
    this.stopTimer();
    try{ wx.getRecorderManager().stop(); }catch(e){ /* 拿不到单例时忽略 */ }
    this.setData({ stage: "example", recording: false });
    wx.navigateBack();
  },

  /* ---------------- 识别与结算 ---------------- */

  /** 录音结束 → 走 ASR（**第一跳**）。 */
  recognize(res){
    const self = this;
    // ⚠️ **取消过 → 不发请求**（取消不是一次语音尝试 · F-03-AC-13）。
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
   * ⚠️ **模型抽取失败 → 静默回落规则兜底**（F03-B12）：**不得**报 `error`、
   *   **不得**说「识别失败」→ 否则用户以为服务坏了 → 放弃这个通道。
   */
  extractAndSettle(text, stamp){
    const self = this;
    const today = todayISO();
    const settle = function(model){
      if (!self.isRecogCurrent(stamp)) return;
      const r = weight.settleWeightVoice(text, {
        todayISO: today,
        cnToNum: core.cnToNum,
        defaultUnit: self.defaultUnit || "kg",
        model: model || null
      });
      self.finishSettle(r, text);
    };
    // ⚠️ **识别成功但没有内容** → 直接走兜底（结果就是 empty）。
    if (!text || !text.trim()){ settle(null); return; }
    weightAi.extractWeight(text, today).then(function(res){
      settle(res && res.raw ? res.raw : null);
    }).catch(function(){
      // ⚠️ **抽取失败 ≠ 识别失败** → 静默回落规则兜底。
      settle(null);
    });
  },

  /** ASR 失败（**唯一会报 `error` 的地方**）。 */
  finishError(code){
    const L = i18n.ns("weight");
    // ⚠️ **错误码 → 分类走 L1**（`core.classifyAiError`）：页面层不私藏映射表。
    const kind = core.classifyAiError(code || "");
    const reason = (L.voice.errKind && L.voice.errKind[kind]) || L.voice.errKind.unknown;
    // ⚠️ **上报点**：识别通道失败 → `error`；**只报长度，不报原文**（F03-B15）。
    track.track("weight_voice_result", { result: weight.WT_VOICE_RESULT.ERROR, text_len: 0 });
    this.setData({
      stage: "error",
      recording: false,
      review: null,
      errHint: i18n.fmt(L.voice.errorHint, { r: reason })
    });
  },

  /** 结算（**上报点** · F03-B10：每次尝试**恰好 1 次**）。 */
  finishSettle(r, text){
    const L = i18n.ns("weight");
    // ⚠️ **上报点在「结算」这一刻**；保存时不再报（否则一次尝试报两次 · F-03-AC-12）。
    track.track("weight_voice_result", {
      result: r.result,
      text_len: String(text || "").length
    });

    // —— 被丢弃的字段（**如实说明原因** · F03-B13 / B14）——
    let dropWeight = "", dropDate = "";
    (r.dropped || []).forEach(function(d){
      const reason = droppedReason(L, d.code);
      if (d.field === "weight") dropWeight = reason;
      else if (d.field === "date") dropDate = reason;
    });

    // —— 一个字段都没抽到 → 空结果态（**不是失败** → 不报 error）——
    const nothing = r.weightG == null && !r.dateISO && !r.note && !dropWeight && !dropDate;
    if (nothing){
      this.setData({
        stage: "empty",
        recording: false,
        review: null,
        emptyHint: L.voice.emptyHint
      });
      return;
    }

    // —— 体重（**一律以 kg 展示与编辑** · F-03-AC-11）——
    const weightText = (r.weightG == null) ? "" : String(r.storeValue);

    // —— 换算说明（**只读**；仅当听到的单位不是 kg · F03-B7）——
    let convText = "";
    if (r.heardUnit && r.heardUnit !== "kg" && r.heardValue != null && r.weightG != null){
      convText = i18n.fmt(L.voice.convertText, {
        v: String(r.heardValue),
        u: unitName(L, r.heardUnit),
        k: String(r.storeValue)
      });
    }

    // —— 日期（**相对日期优先** · §9.2.5 的日期优先序由 L1 决定）——
    let dateLabel = "";
    if (r.dateISO){
      const d = dateText(r.dateISO, L);
      dateLabel = r.dateToken ? (r.dateToken + "（" + d + "）") : d;
    }

    this.weightDraft = weightText;
    this.noteDraft = r.note || "";
    const review = {
      heard: text || "",
      weightText: weightText,
      weightUnit: unitName(L, "kg"),
      convText: convText,
      dateISO: r.dateISO || "",
      dateText: dateLabel,
      noteText: r.note || "",
      dropWeight: dropWeight,
      dropDate: dropDate,
      // ⚠️ **没抽到日期 → 明说「未识别，请填写」**（F-03-AC-18 · D-204）
      //   → 用户知道要补什么，而不是看到一个空白格子。
      dateMissing: !r.dateISO,
      canSave: false
    };
    review.canSave = this.canSaveNow(review, weightText);
    this.setData({
      stage: "review",
      recording: false,
      editing: "",
      emptyHint: "",
      review: review
    });
  },

  /**
   * 现在能不能保存（F-03-AC-18 · **不许暗补今天**）。
   * ============================================================================
   * ⚠️ **首页来源（`from=home`）直存必须有日期** —— 没日期就是「不知道是哪天记的」，
   *   **暗补今天 = 记了一条用户没确认过的日期**（用户以为记的是昨天）。
   * ⚠️ **表单来源（`from=add`）不要求日期**：表单页自己带日期（默认今天），
   *   语音没抽到日期就**留空给表单**（回填只填空字段 · F03-B9）。
   * @param {Object} review 核对浮层数据
   * @param {string} [weightText] 体重文本（缺省用草稿）
   * @returns {boolean}
   */
  canSaveNow(review, weightText){
    if (!review) return false;
    const text = String(weightText == null ? (this.weightDraft || "") : weightText).trim();
    if (!text) return false;
    // ⚠️ **数值判据只有 L1 一份**（含「原值越界不被取整救活」· F-02-AC-24）。
    if (!weight.normalizeWeightInput(text, "kg").ok) return false;
    if (rawOutOfRange(text, "kg")) return false;
    if (this.from === "home" && !review.dateISO) return false;
    return true;
  },

  /* ---------------- 核对浮层：改字段 ---------------- */

  /** 点体重行 → 打开体重编辑器（**单位恒为公斤** · F-03-AC-11）。 */
  onEditWeight(){
    this.setData({ editing: "weight", editValue: this.weightDraft });
  },

  /** 体重输入（**立即回显在清单里** · F-03-AC-11）。 */
  onWeightInput(e){
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.weightDraft = v;
    // ⚠️ **能不能保存跟着输入走**（判据只有 L1 一份）—— 否则「越界被丢弃 → 用户手改回来」
    //   之后按钮还是灰的 → 用户改了却存不了。
    const review = Object.assign({}, this.data.review, { weightText: v });
    review.canSave = this.canSaveNow(review, v);
    this.setData({ review: review });
  },

  /** 点日期行 → 打开日期选择（**禁未来**：选择器上界就是今天）。 */
  onEditDate(){
    const review = this.data.review;
    this.setData({ editing: "date", pickDate: (review && review.dateISO) || this.data.today });
  },

  onDateChange(e){
    const L = i18n.ns("weight");
    const iso = String(e.detail.value || "");
    const dv = weight.validateDate(iso, todayISO());
    if (!dv.ok){
      wx.showToast({ title: L.err[dv.code] || L.err.E_WT_DATE, icon: "none", duration: 2000 });
      return;
    }
    const review = Object.assign({}, this.data.review, {
      dateISO: iso,
      dateText: dateText(iso, L),
      // ⚠️ **补上日期了** → 「未识别，请填写」这行提示撤掉（F-03-AC-18）。
      dateMissing: false
    });
    review.canSave = this.canSaveNow(review, this.weightDraft);
    this.setData({ review: review, editing: "" });
  },

  /** 点备注行 → 打开备注编辑器。 */
  onEditNote(){
    this.setData({ editing: "note", editValue: this.noteDraft });
  },

  /** 备注输入（**立即回显**）。 */
  onNoteInput(e){
    const v = String(e.detail.value == null ? "" : e.detail.value);
    this.noteDraft = v;
    const review = Object.assign({}, this.data.review, { noteText: v });
    this.setData({ review: review });
  },

  /** 收起编辑器。 */
  onCloseEdit(){ this.setData({ editing: "" }); },

  /* ---------------- 核对浮层：确认 / 重来 ---------------- */

  /**
   * 确认并保存（**按 `from` 分两种行为** · §9.2.2 · D-204「两条业务路径」）。
   * ============================================================================
   * - `from=add` → **只回填**（不落库）：把结果交回录入页（**只填空字段** · F03-B9）；
   * - `from=home` → **直接落库**（一句话 = 一次记录，零表单）。
   * ⚠️ **首页直存必须有日期**（F-03-AC-18）：**不许暗补今天**
   *   （暗补 = 记了一条用户没确认过的日期 = 界面说谎）。
   */
  onConfirm(){
    const L = i18n.ns("weight");
    if (this.data.saving) return;              // 防重复点击（只产生一条记录）
    const review = this.data.review;
    const text = String(this.weightDraft || "").trim();
    if (!review || !text){
      wx.showToast({ title: L.voice.noWeight, icon: "none", duration: 2000 });
      return;
    }
    // —— 保存前再校验一遍（**判据只有 L1 一份**；含「原值越界不被取整救活」）——
    const norm = weight.normalizeWeightInput(text, "kg");
    if (!norm.ok || rawOutOfRange(text, "kg")){
      const code = norm.ok ? weight.WT_ERR.RANGE : norm.code;
      wx.showToast({ title: L.err[code] || L.err.E_WT_RANGE, icon: "none", duration: 2000 });
      return;
    }
    const today = todayISO();
    const date = String(review.dateISO || "");
    const note = String(this.noteDraft || "");

    // —— **from=add：只回填，不落库**（F03-B9 · D-204：两条路径的提交方式不同）——
    if (this.from === "add"){
      handoff.setPending({ text: text, unit: "kg", date: date, note: note });
      wx.navigateBack();
      return;
    }

    // —— **from=home：直接落库**（一句话 = 一次记录，零表单）——
    // ⚠️ **必须有日期**（F-03-AC-18 · **不许暗补今天**）。
    if (!date){
      wx.showToast({ title: L.voice.needDate, icon: "none", duration: 2000 });
      // ⚠️ **顺手标出缺哪一项**（核对浮层里写「未识别，请填写」→ 用户知道要补什么）。
      this.setData({ review: Object.assign({}, review, { dateMissing: true }) });
      return;
    }
    const mr = weight.makeRecord({
      text: text, unit: "kg", date: date, today: today,
      source: weight.WT_SOURCE_VOICE, note: note,
      createdAt: Date.now(), id: newId()
    });
    if (!mr.ok){
      wx.showToast({ title: L.err[mr.code] || L.err.E_WT_EMPTY, icon: "none", duration: 2000 });
      return;
    }
    const record = mr.record;

    const self = this;
    this.setData({ saving: true });
    storage.commit(function(){
      const db = core.getDB();
      if (!Array.isArray(db.weights)) db.weights = [];
      // ⚠️ **一天多条 → 直接新增**（不询问、不覆盖 · B3.1）
      db.weights.push(record);
      return storage.save(db);
    }, function(){ return i18n.t("toast.saved"); })
      .then(function(ok){
        if (!ok){
          // ⚠️ **失败：停在核对浮层**，用户可直接重试（commit 内部已弹失败提示）。
          self.setData({ saving: false });
          return;
        }
        // ⚠️ **保存时只报 `weight_record_create`**；**不报 `weight_voice_result`**（结算时已报过）。
        track.track("weight_record_create", { source: weight.WT_SOURCE_VOICE, unit: "kg" });
        self.backHome();
      });
  },

  /** 重新说（**回到示例态** —— 示例前置是硬前置 · F03-B2）。 */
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
    if (this.from === "add"){ wx.navigateBack(); return; }
    wx.navigateTo({ url: "/pages/weight/add" });
  },

  /* ---------------- 导航 ---------------- */

  /** 回首页（**新记录置顶显示** · F-02-AC-15）。 */
  backHome(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/weight/index" });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 →
   *   **在飞的识别结果作废** + **核对候选清空**（F-07-AC-16 / AC-19：
   *   「旧识别回调失效」「不复活核对」→ 旧结果回来也不许再弹旧浮层）。
   */
  invalidateSessionState(){
    this.bumpFormVersion();        // 在飞的 asr / 抽取回调全部作废（两跳都验 stamp）
    this.stopTimer();
    this.canceled = true;
    this.weightDraft = "";
    this.noteDraft = "";
    this.setData({
      stage: "example", recording: false, review: null, editing: "",
      errHint: "", emptyHint: "", recSeconds: 0, timerText: "0"
    });
  }
});
