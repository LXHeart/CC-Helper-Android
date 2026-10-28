/**
 * P32 待办 · 录入（F-01 / F-05）
 * ============================================================================
 * **新增与编辑共用这一套表单**（带 `?id=` 进来就是编辑态）。
 *
 * ⚠️ **一切判定走 L1**（`utils/todo.js`）：
 *   标题是否为空 / 是否超长 / 到期日是否合法 / 重复是否缺到期日 —— **页面层不自己判**
 *   （`todo.validateTask()` 是唯一判据，页面只拿错误码去 i18n 取文案）。
 *
 * ⚠️ **手填 = 2 步**（F-01-AC-01）：打开录入页 → 输入标题 → 点保存。
 *   → 到期日**默认不设**（**不预填今天**）—— 预填会让「随手记」多一步，也暗示了「今天到期」。
 *   → **没有「今天 / 明天 / 下周」快捷项**（v1.1 评审反馈 2）：到期日 = **日期选择器 + 「不设日期」**。
 *
 * ⚠️ **重复任务要先定到期日**（F-01-AC-05 / F-05-AC-06）：选了重复却没到期日 →
 *   **拒绝保存并提示**，**不创建条目**（不偷偷补一个到期日）。
 *
 * ⚠️ **语音只填表单，不创建待办**（A-06 / F-06-AC-06）：
 *   语音页确认后把结果放进 `getApp().globalData.todoVoiceFill` 并 `wx.navigateBack()` →
 *   本页在 `onShow` 里读它、**只填空字段**、**读完即清空**。
 *   被语音填过的字段，**标签旁标「来自语音」**（**仅限本页**，列表页不显示来源标记）。
 *
 * ⚠️ **草稿恢复**（F-01-AC-09）：录入页已填内容 → 返回上一页再进入 → **已填内容仍在**。
 *   草稿放**进程内内存**（不落盘）：落盘 = 备份里会带出一条用户没确认过的待办。
 *
 * ⚠️ **输入过程中不回写 input 的 value**（沿用瘦了么的纪律）：
 *   回写会让中文输入法组合态光标跳到末尾 → 草稿放页面实例上，保存时才读。
 *
 * ⚠️ **落盘失败必须提示且不假装成功**（F-07-AC-07 / 契约 §2.2）：
 *   失败 → 提示「保存失败，请重试」，**表单内容全部保留**（用户可直接重试）。
 */
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");
const track = require("../../utils/track.js");
const ai = require("../../utils/ai.js");
const todo = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");

/**
 * 草稿（**进程内内存**；不落盘 → 备份里不会带出用户没确认过的待办）。
 * ⚠️ **按「编辑 id / 新建」分开存**（key = 编辑 id 或 "new"）→
 *   编辑 A 退出后再新建，不该把 A 的半成品带过来。
 */
let DRAFT = null;

/** 空草稿。 */
function emptyDraft(){
  return {
    title: "", note: "", dueISO: "", repeat: "",
    /** 哪些字段是语音填的（**只做来源可见，不改值** · F-01 §来源提示）。 */
    fromVoice: { title: false, note: false, due: false, repeat: false }
  };
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** 编辑态（带 `?id=` 进来）。 */
    editing: false,
    /** 表单值（**标题输入框的 value 只在初始化与语音回填时回写**）。 */
    form: { title: "", note: "", dueISO: "", repeat: "" },
    /** 各字段是不是来自语音（标签旁标「来自语音」）。 */
    fromVoice: { title: false, note: false, due: false, repeat: false },
    /** 重复选项（**四档 + 不重复** · A-04）。 */
    repeatOptions: [],
    /** 日期选择器上显示的文案（**没设日期时不是空字符串**）。 */
    dueDisplay: "",
    /** 错误位（**就地报错**，不静默过滤）。 */
    formErr: "",
    /** 保存中（防重复点击）。 */
    saving: false,
    /** 标题上限（**取 L1 的常量**，不在文案里手抄数字）。 */
    titleMax: todo.TODO_TITLE_MAX,
    /** 备注上限。 */
    noteMax: todo.TODO_NOTE_MAX,
    /** 语音入口是否置灰（**未配置识别密钥**）。 */
    voiceOff: true
  },

  onLoad(query){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.add.title");
    this.editingId = (query && query.id) || "";
    this.draftKey = this.editingId || "new";
    /** 表单草稿放页面实例（**不在 data**：回写 value 会让输入法光标跳到末尾）。 */
    const saved = (DRAFT && DRAFT.key === this.draftKey) ? DRAFT.form : null;
    this.hasDraft = !!saved;
    this.draft = saved ? saved : emptyDraft();
    /** 这条是不是语音记的（**落库时 source = voice**）。 */
    this.voiceSource = "";
    this.refreshVoiceEntry();
    this.syncForm();
    this.loadTask();
  },

  onShow(){
    fmt.setNavTitle(this.editingId ? "todo.add.editTitle" : "todo.add.title");
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshVoiceEntry();
    // ⚠️ **语音结果的回填**：读 `getApp().globalData.todoVoiceFill`，**读完即清空**
    //   （不清空 → 下次进页面会重复回填）。
    const app = getApp();
    const payload = (app && app.globalData) ? app.globalData.todoVoiceFill : null;
    if (payload){
      app.globalData.todoVoiceFill = null;
      this.applyVoiceFill(payload);
    }
  },

  onUnload(){
    // ⚠️ **草稿留档**：返回上一页再进入时恢复已填内容（F-01-AC-09）。
    //   保存成功后草稿会被清空（见 onSave）→ 不会把旧内容带到下一条。
    if (this.saved) { DRAFT = null; return; }
    const d = this.draft;
    const empty = !String(d.title || "").trim() && !String(d.note || "").trim() && !d.dueISO && !d.repeat;
    DRAFT = empty ? null : { key: this.draftKey, form: d };
  },

  /* ---------------- 语音入口 ---------------- */

  /**
   * 语音入口的置灰状态（**唯一判据 = 有没有识别密钥**）。
   * ⚠️ **待办不新增密钥设置项** —— 与保质期管家**共用同一份**（`ai.hasKey()`）。
   */
  refreshVoiceEntry(){
    this.setData({ voiceOff: !ai.hasKey() });
  },

  /**
   * 语音入口：
   *   - **没配密钥** → 不跳转、不申请麦克风、不发请求，只给一句实话（F-01-AC-07）；
   *   - **离线** → 给「语音需要联网」提示，**手填完全不受影响**（F-01-AC-06）；
   *   - 其余 → 进语音页（**示例前置是硬前置** → 进页面先看示例，不直接开录）。
   */
  onVoice(){
    const L = i18n.ns("todo");
    if (!ai.hasKey()){
      this.setData({ voiceOff: true });
      wx.showToast({ title: L.add.voiceNeedKeyHint, icon: "none", duration: 2000 });
      return;
    }
    const self = this;
    wx.getNetworkType({
      success: function(res){
        if (res && res.networkType === "none"){
          // ⚠️ **离线**：只提示，**手填路径不受影响**（F-01-AC-06 / §6.2 ④）。
          wx.showToast({ title: L.add.voiceOffline, icon: "none", duration: 2000 });
          return;
        }
        self.goVoice();
      },
      fail: function(){ self.goVoice(); }
    });
  },

  /** 进语音页（**示例前置在语音页里** → 这里不直接开录）。 */
  goVoice(){
    wx.navigateTo({ url: "/pages/todo/capture?mode=voice" });
  },

  /* ---------------- 语音回填（**只填空字段**） ---------------- */

  /**
   * 接收语音回填（**只填空字段，不覆盖已手填** · F-01-AC-03 / F-06-AC-11）。
   *
   * ⚠️ **跨页约定**（与语音页对齐，字段名逐字不改）：
   *   语音页确认后 → `getApp().globalData.todoVoiceFill = { title, dueISO, repeat, note }`
   *   → 本页在 `onShow` 里读它并调用本方法、**读完即清空**。
   *   语音页也可以用 `getCurrentPages()` 直接调用本方法（**同名**：applyVoiceFill）。
   *
   * @param {Object} payload 语音抽取结果
   */
  applyVoiceFill(payload){
    if (!payload || typeof payload !== "object") return;
    let changed = false;
    const title = String(payload.title || "").trim();
    if (!String(this.draft.title || "").trim() && title){
      this.draft.title = title;
      this.draft.fromVoice.title = true;
      changed = true;
    }
    const note = String(payload.note || "").trim();
    if (!String(this.draft.note || "").trim() && note){
      this.draft.note = note;
      this.draft.fromVoice.note = true;
      changed = true;
    }
    const due = String(payload.dueISO || "");
    if (!this.draft.dueISO && todo.isRealDate(due)){
      this.draft.dueISO = due;
      this.draft.fromVoice.due = true;
      changed = true;
    }
    const repeat = todo.repeatLabelKey(payload.repeat);
    if (repeat && !this.draft.repeat){
      this.draft.repeat = repeat;
      this.draft.fromVoice.repeat = true;
      changed = true;
    }
    // ⚠️ **来源记成语音**：只要接过一次语音结果，这条就算语音记的
    //   （语音至少贡献了标题 / 到期日 / 重复里的某一项）。
    this.voiceSource = todo.TODO_SOURCE_VOICE;
    if (!changed) return;
    this.syncForm();
  },

  /* ---------------- 初始化 ---------------- */

  /** 读盘（**编辑态**要拿原条目回显）。 */
  loadTask(){
    const self = this;
    // ⚠️ **用四态那一版**（r62 自审修的真缺陷）：宽容版 `load()` 在读不出来时返回 `[]`
    //   → 编辑态会以为「那条被删了」→ **说谎**（数据可能还在设备上，只是读不出来）。
    // ⚠️ **r63 更正（本页曾是 P0 缺陷）**：判据必须用 `isReadError()`，**不是** `state !== READ_OK` ——
    //   `READ_EMPTY`（本机没有待办 = **新设备首访的正常态**）被旧写法当成「读取失败」→
    //   **弹 toast + 把用户弹回上一页** → **新建待办的入口根本走不通**（L2 冒烟实测：
    //   打开 `/pages/todo/add` 会让 automator 通道卡死 —— 页面在 onLoad 里自己导航走了）。
    todoStore.loadState().then(function(res){
      if (todoStore.isReadError(res.state)){
        // ⚠️ **真的读不出来** → 如实说「读取失败」，回列表页（那边有**错误态 + 重试 / 清空出口**）。
        wx.showToast({ title: i18n.ns("todo").toast.loadFailed, icon: "none", duration: 2000 });
        self.setData({ loading: false });
        self.goBack();
        return;
      }
      // ⚠️ **`READ_EMPTY` 不是错误**：本机没有待办 → **空表单就是正确的样子**。
      //   新建态 → 直接显示空表单（不弹 toast、不导航）；编辑态 → 那条确实不存在 → 如实说「已不存在」。
      if (res.state === todoStore.READ_EMPTY && self.editingId){
        wx.showToast({ title: i18n.ns("todo").detail.notFound, icon: "none", duration: 2000 });
        self.setData({ loading: false });
        self.goBack();
        return;
      }
      const list = res.tasks || [];
      if (self.editingId){
        const t = list.find(function(x){ return x.id === self.editingId; });
        if (!t){
          // ⚠️ **编辑时那条已被删了** → 提示 + 回列表，**不报错崩溃**。
          wx.showToast({ title: i18n.ns("todo").detail.notFound, icon: "none", duration: 2000 });
          self.goBack();
          return;
        }
        self.setData({ editing: true });
        // ⚠️ **有草稿就用草稿**（用户改过的东西不能被原条目覆盖掉）。
        if (!self.hasDraft){
          self.draft.title = t.title || "";
          self.draft.note = t.note || "";
          self.draft.dueISO = t.dueISO || "";
          self.draft.repeat = todo.repeatLabelKey(t.repeat);
          self.syncForm();
        }
      }
      self.setData({ loading: false });
    }).catch(function(){
      self.setData({ loading: false });
    });
  },

  /** 把草稿同步到 data（**只在初始化 / 语音回填时整体回写**）。 */
  syncForm(){
    const L = i18n.ns("todo");
    const options = [{ key: "", name: L.add.repeatNone }];
    for (const r of todo.TODO_REPEATS){
      options.push({ key: r, name: L.repeat[r] || "" });
    }
    this.setData({
      "form.title": this.draft.title,
      "form.note": this.draft.note,
      "form.dueISO": this.draft.dueISO,
      "form.repeat": this.draft.repeat,
      "fromVoice.title": this.draft.fromVoice.title,
      "fromVoice.note": this.draft.fromVoice.note,
      "fromVoice.due": this.draft.fromVoice.due,
      "fromVoice.repeat": this.draft.fromVoice.repeat,
      repeatOptions: options,
      dueDisplay: this.draft.dueISO || L.add.dueEmpty
    });
  },

  /* ---------------- 输入 ---------------- */

  /** 标题输入（**不回写 value** → 输入法光标不跳）。 */
  onTitleInput(e){
    this.draft.title = String(e.detail.value == null ? "" : e.detail.value);
  },

  /** 备注输入。 */
  onNoteInput(e){
    this.draft.note = String(e.detail.value == null ? "" : e.detail.value);
  },

  /**
   * 选到期日（**只有日期选择器 + 「不设日期」两个元素** · F-01-AC-11）。
   * ⚠️ **过去的日期允许选**（用户可能补记一件过期的事 · F-01 §异常与边界）。
   */
  onPickDate(e){
    const iso = String(e.detail.value || "");
    if (!todo.isRealDate(iso)) return;
    this.draft.dueISO = iso;
    this.setData({ "form.dueISO": iso, dueDisplay: iso, formErr: "" });
  },

  /** 「不设日期」（**清空**到期日）。 */
  onClearDue(){
    const L = i18n.ns("todo");
    this.draft.dueISO = "";
    this.setData({ "form.dueISO": "", dueDisplay: L.add.dueEmpty, formErr: "" });
  },

  /** 选重复（**四档 + 不重复**）。 */
  onPickRepeat(e){
    const key = String(e.currentTarget.dataset.key || "");
    const repeat = todo.repeatLabelKey(key);
    this.draft.repeat = repeat;
    this.setData({ "form.repeat": repeat, formErr: "" });
  },

  /* ---------------- 保存 ---------------- */

  onSave(){
    if (this.data.saving) return;              // ⚠️ 防重复点击（只产生一条待办）
    const L = i18n.ns("todo");
    const title = String(this.draft.title || "").trim();
    const note = String(this.draft.note || "").trim();
    const dueISO = this.draft.dueISO || "";
    const repeat = this.draft.repeat || "";

    // —— 保存前再校验一遍（**判据只有 L1 一份**）——
    const v = todo.validateTask({ title: title, dueISO: dueISO, repeat: repeat, note: note });
    if (!v.ok){
      // ⚠️ **不新增任何条目**（F-01-AC-04 / AC-05）。
      const msg = L.err[v.err] || L.err.title_empty;
      this.setData({ formErr: msg });
      wx.showToast({ title: msg, icon: "none", duration: 2000 });
      return;
    }

    const self = this;
    const editId = this.editingId;
    this.setData({ saving: true, formErr: "" });

    // ⚠️ **写路径必须走 `todoStore.mutate()`**（r62 自审修的真缺陷）：
    //   若用宽容版 `load()` → 读不出来时拿到 `[]` → 再 `save()` 回去
    //   = **把用户原有的待办整份覆盖掉**（新增一条 → 其余全没了）→ 违反 PRD「不静默清空」。
    let task = null;
    todoStore.mutate(function(list){
      if (editId){
        const idx = list.findIndex(function(x){ return x.id === editId; });
        if (idx < 0) return null;              // 编辑时那条被删了 → 不写
        // ⚠️ **编辑不改来源**（`editTask` 保留原 source）。
        task = todo.editTask(list[idx], { title: title, note: note, dueISO: dueISO, repeat: repeat });
        list[idx] = task;
        return list;
      }
      const source = (self.voiceSource === todo.TODO_SOURCE_VOICE)
        ? todo.TODO_SOURCE_VOICE : todo.TODO_SOURCE_MANUAL;
      task = todo.makeTask({ title: title, note: note, dueISO: dueISO, repeat: repeat, source: source, now: Date.now() });
      list.push(task);
      return list;
    }).then(function(res){
      if (!res.ok){
        // ⚠️ **失败：表单内容原样保留**，用户可直接重试（界面不许说谎 · F-07-AC-07）。
        //   ⚠️ **读不出来（`readFailed`）→ 一条都没写**（不覆盖用户原有数据）。
        const msg = (res.reason === "readFailed") ? L.toast.loadFailed : L.toast.saveFailed;
        wx.showToast({ title: msg, icon: "none", duration: 2000 });
        self.setData({ saving: false });
        return;
      }
      // ⚠️ **repeat 无重复时上报 "none"**（数据模型里是空串 → 上报空串会落在枚举闭集外 → 被丢弃）。
      if (editId) track.track("todo_task_edit", { repeat: task.repeat || "none" });
      else track.track("todo_task_create", { source: task.source || "manual", repeat: task.repeat || "none" });
      self.saved = true;                      // ⚠️ 保存成功 → 草稿作废
      self.goBack();
    }).catch(function(){
      wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
      self.setData({ saving: false });
    });
  },

  /* ---------------- 导航 ---------------- */

  /** 回列表（**保存成功后回到列表**，列表页会重新读盘）。 */
  goBack(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/todo/index" });
  }
});
