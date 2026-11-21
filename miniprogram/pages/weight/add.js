/**
 * P19 瘦了么 · 记一笔（手动录入 / 编辑同一套表单 · F-02）
 * ============================================================================
 * **新增与编辑共用这一套表单**（F02-B11）：带 `?id=` 进来就是编辑态。
 *
 * ⚠️ **一切判定走 L1**（`utils/weight.js`）：
 *   数值 / 单位 / 区间 / 精度 / 日期 / 备注 / 记录构造 —— **页面层一律不自己算**。
 *
 * ⚠️ **一天多条**（B3.1 / F02-B12）：同一天再记一次**直接新增**，
 *   **不询问、不覆盖**（体重一天内会波动，覆盖 = 丢数据）。
 *
 * ⚠️ **不静默丢弃**（B1.5 / B1.6）：
 *   非法字符 → **当场提示并保留已输入内容**；精度超一位 → **提示取整结果**，
 *   绝不悄悄改数。备注超长 → **报错拒绝**，不静默截断（§6.6）。
 *
 * ⚠️ **切换单位要二次确认**（F02-B5 / F-02-AC-11）：
 *   已输入数值时切单位 → 弹确认并**写明换算结果**；取消 → 单位与数值都不变。
 *
 * ⚠️ **保存必须落盘才算成功**（F02-B10）：写盘失败 → 提示失败、**表单内容原样保留**。
 *   成功才提示 + 返回（`storage.commit` 的 fail 分支会自动弹「保存失败，请重试」）。
 *
 * ⚠️ **语音回填只填空字段**（阶段三 S3 · F03-B9 / F-03-AC-10）：
 *   用户**已经手填**的内容（体重 / 备注）**一条都不覆盖**；
 *   日期的「已手填」判定与数值不同 —— 日期默认是「今天」（**不是用户填的**）→
 *   只有用户**自己动过**日期才算已手填 → 否则语音说的「昨天」会被默认值挡住。
 *   语音回填过的记录 → 落库时 `source` = `weight.WT_SOURCE_VOICE`。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");
const ai = require("../../utils/ai.js");
const handoff = require("../../utils/weight-handoff.js");

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 记录 id（**系统生成**：`w_` + 毫秒时间戳 + 随机串）。 */
function newId(){
  return "w_" + Date.now() + "_" + Math.random().toString(36).slice(2, 8);
}

/** 在记录列里找一条。 */
function findRecord(records, id){
  const arr = records || [];
  for (let i = 0; i < arr.length; i++){
    if (arr[i] && arr[i].id === id) return arr[i];
  }
  return null;
}

/** 单位选项（**显示名与换算说明走 i18n**）。 */
function unitOptions(L){
  return [
    { key: weight.WT_UNIT_KG, name: L.add.unitKg, hint: L.add.unitHintKg },
    { key: weight.WT_UNIT_JIN, name: L.add.unitJin, hint: L.add.unitHintJin },
    { key: weight.WT_UNIT_LB, name: L.add.unitLb, hint: L.add.unitHintLb }
  ];
}

/**
 * **原值是否越界**（F-02-AC-24 · 「原值越界拒绝，**不被取整救活**」）。
 * ============================================================================
 * ⚠️ **为什么页面层要再判一次**：L1 的 `normalizeWeightInput` 的顺序是
 *   「**先取整 → 后校验区间**」→ `9.999 公斤` 会被取整成 `10 公斤`「救活」
 *   → 与验收口径不符（`utils/weight.js` 不在本任务写范围 → **页面层前置兜底**，
 *   L1 的顺序问题已登记为 Q1 / B1，交主理人转架构师）。
 * ⚠️ **换算一律走 L1 的 `toGrams`**（整数克）→ 页面层**不自己写第二套换算**。
 * @param {string} text 原始输入
 * @param {string} unit 录入单位
 * @returns {boolean} true = 原值越界（该拒）
 */
function rawOutOfRange(text, unit){
  const p = weight.parseNumber(text);
  if (!p.ok) return false;
  const g = weight.toGrams(p.value, unit);
  if (g == null) return false;
  return g < weight.WT_MIN_G || g > weight.WT_MAX_G;
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** 初始化是否已完成（`onShow` 用它判断能不能刷新单位偏好）。 */
    loaded: false,
    /** 编辑态（带 `?id=` 进来）。 */
    editing: false,
    /** 表单值。 */
    form: { text: "", unit: "kg", unitName: "", unitShort: "", date: "", note: "", err: "", notice: "" },
    /** 备注是否展开。 */
    noteOpen: false,
    /** 备注开关的文案。 */
    noteToggleText: "",
    /** 备注长度提示（**上限取 L1 的常量**，不在文案里手抄数字）。 */
    noteMaxText: "",
    /** 保存按钮是否可用（**空 / 0 / 越界 → 禁用**，不是点了才报错 · F02-B4）。 */
    canSave: false,
    /** 保存中（防重复点击）。 */
    saving: false,
    /** 今天的 ISO（日期选择器的上界 → **未来日期不可选**）。 */
    today: "",
    /** 日期选择器的下界。 */
    minDate: "2000-01-01",
    /** 单位选项。 */
    unitOptions: [],
    numberKeys: ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "delete"],
    dockHeight: 0,
    noteKeyboardHeight: 0,
    /** 日期快捷项（今天 / 昨天 / 前天 · **相对日期由 L1 解析**）。 */
    dateOptions: [],
    /** 单位选择浮层是否展开。 */
    unitOpen: false,
    /** 记录已不存在（编辑时那条被删了）。 */
    notFound: false,
    /** 语音入口是否置灰（**未配置识别密钥** · F03-B1）。 */
    voiceOff: true
  },

  onLoad(query){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.add.title");
    this.editingId = (query && query.id) || "";
    /**
     * ⚠️ **来源标记**（F-02-AC-22 · D-203）：`home` / `list` / `stats` / **缺省 = 总览快捷入口**。
     *   保存按模块规则返回；取消回原页面实例（总览保存与取消的去向不同）。
     */
    this.from = (query && query.from) ? String(query.from) : "";
    /** ⚠️ **字段定位**（D-204 · 详情页每个字段的「修改」入口）：进表单后滚到那一行。 */
    this.focusField = (query && query.focus) ? String(query.focus) : "";
    /** 数值草稿与表单展示同步；保留末尾的小数点直至下一次按键。 */
    this.valueDraft = "";
    this.unitTouched = false;
    this.noteTouched = false;
    /** ⚠️ **用户动过日期**（默认的「今天」不算已手填 · F03-B9）。 */
    this.dateTouched = false;
    /** ⚠️ **这条记录来自语音**（落库时 `source` 记 voice）。 */
    this.voiceSource = "";
    /** 待回填的语音结果（`from=add` 路径）。 */
    this.pendingVoice = null;
    this.refreshVoiceEntry();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.init(); })
      .catch(function(){ self.setData({ loading: false }); });
  },

  onShow(){
    // ⚠️ **语音结果的回填**（`from=add` 路径）：**只填空字段**（F03-B9 / F-03-AC-10）。
    const p = handoff.takePending();
    if (p) this.pendingVoice = p;
    if (this.data.loaded) this.applyPendingVoice();
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshVoiceEntry();
    // 仅未形成数值/单位草稿的新表刷新偏好；回填与用户选择不能被 ready 微任务改写。
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ if (self.data.loaded) self.reloadUnit(); })
      .catch(function(){ /* 读盘失败：保持当前表单，不清空 */ });
  },

  onReady(){ this.measureDock(); },

  onResize(){ this.measureDock(); },

  measureDock(){
    wx.createSelectorQuery().in(this).select(".save-bar").boundingClientRect(rect => {
      if (rect && rect.height !== this.data.dockHeight) this.setData({ dockHeight: rect.height });
    }).exec();
  },

  /* ---------------- 语音入口（阶段三 S3 · F-03） ---------------- */

  /**
   * 语音入口的置灰状态（**唯一判据 = 有没有识别密钥** · §9.2.1）。
   * ⚠️ **瘦了么不新增密钥设置项** —— 与保质期管家**共用同一份**（`ai.hasKey()`）。
   */
  refreshVoiceEntry(){
    this.setData({ voiceOff: !ai.hasKey() });
  },

  /**
   * 语音入口：**未配密钥 → 不跳转、不申请麦克风、不发请求**（F03-B1）；
   * 已配 → 进语音示例页（**示例前置是硬前置** → 进页面先看示例，不直接开录）。
   */
  onVoice(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true });
      wx.showToast({ title: i18n.ns("weight").add.voiceNeedKeyHint, icon: "none", duration: 2000 });
      return;
    }
    wx.navigateTo({ url: "/pages/weight/voice?from=add" });
  },

  /**
   * 回填语音抽到的字段（**只填空字段，不覆盖已手填** · F03-B9 / F-03-AC-10）。
   * ⚠️ **没抽到的字段留空**（不填「看起来很合理的错值」）。
   */
  applyPendingVoice(){
    const p = this.pendingVoice;
    if (!p) return;
    this.pendingVoice = null;
    const L = i18n.ns("weight");
    const form = Object.assign({}, this.data.form);
    let changed = false;

    // 显式选单位即占用整个数值/单位组；同单位候选也不能单填数值。
    const voiceUnit = p.unit || "kg";
    if (!this.unitTouched && !String(this.valueDraft || "").trim() && p.text
        && weight.normalizeWeightInput(p.text, voiceUnit).ok && !rawOutOfRange(p.text, voiceUnit)){
      this.valueDraft = String(p.text);
      form.text = String(p.text);
      form.unit = voiceUnit;
      this.unitTouched = true;
      form.unitShort = L.unit[form.unit];
      form.unitName = unitNameOf(L, form.unit);
      changed = true;
    }
    // —— 日期（**用户没自己动过**才用语音的；默认的「今天」不算已手填）——
    if (p.date && !this.dateTouched && weight.validateDate(p.date, todayISO()).ok){
      form.date = String(p.date);
      changed = true;
    }
    // 只有未编辑的空备注可回填；主动清空或输入空白仍是用户意图。
    if (!this.noteTouched && !String(form.note || "").trim() && p.note){
      form.note = String(p.note);
      changed = true;
    }
    // ⚠️ **来源标记成语音**（落库时 `source` 必须是 `weight.WT_SOURCE_VOICE`）：
    //   只要**接过一次语音结果**，这条记录就算语音记的 —— 即使用户把体重手填过了
    //   （语音至少贡献了日期 / 备注里的某一项）。
    this.voiceSource = weight.WT_SOURCE_VOICE;
    if (!changed) return;
    this.setData({ form: form });
    this.refresh();
  },

  /* ---------------- 初始化 ---------------- */

  init(){
    const L = i18n.ns("weight");
    const db = core.getDB();
    const settings = weight.normSettings(db.weightSettings);
    const today = todayISO();
    let form = {
      text: "",
      unit: settings.unit,
      unitName: "",
      unitShort: L.unit[settings.unit],
      date: today,
      note: "",
      err: "",
      notice: ""
    };
    let editing = false;
    let notFound = false;

    if (this.editingId){
      const rec = findRecord(db.weights || [], this.editingId);
      if (!rec){
        // ⚠️ **编辑时记录已被删除**（F-06 异常表）：提示 + 回到列表，**不报错崩溃**。
        notFound = true;
      } else {
        editing = true;
        // ⚠️ **原样回显**（F02-B6）：用**录入时用的那个单位**回显数值。
        form.text = String(weight.fromGrams(rec.weightG, rec.unit || settings.unit));
        form.unit = rec.unit || settings.unit;
        form.date = rec.date || today;
        form.note = rec.note || "";
      }
    }
    this.valueDraft = form.text;
    form.unitShort = L.unit[form.unit];
    form.unitName = unitNameOf(L, form.unit);

    this.setData({
      loading: false,
      loaded: true,
      editing: editing,
      notFound: notFound,
      form: form,
      today: today,
      unitOptions: unitOptions(L),
      dateOptions: dateOptions(L, today),
      noteOpen: editing || !!form.note,
      noteToggleText: (editing || !!form.note) ? L.add.noteHide : L.add.noteAdd,
      // ⚠️ **带占位符的文案必须先格式化再渲染**（直接渲染会显示成「备注最多 {n} 字」）。
      noteMaxText: i18n.fmt(L.add.noteMax, { n: weight.WT_NOTE_MAX })
    });
    fmt.setNavTitle(editing ? "weight.add.titleEdit" : "weight.add.title");

    if (notFound){
      wx.showToast({ title: L.detail.notFound, icon: "none", duration: 2000 });
      this.goList();
      return;
    }
    this.refresh();
    // ⚠️ **语音结果可能比表单先到**（`onShow` 先于读盘就绪）→ 表单就绪后再回填。
    if (this.pendingVoice) this.applyPendingVoice();
    // ⚠️ **字段定位**（D-204 · 详情页每个字段的「修改」入口）：滚到用户点的那一行。
    if (this.focusField) this.scrollToFocus();
  },

  /**
   * 滚到指定字段（D-204 · 「修改」入口）。
   * ⚠️ **视图层要先更新完**（`wx:if` 刚翻真时节点还没建好）→ 走 `nextTick`。
   */
  scrollToFocus(field){
    const map = { weight: "#f-weight", date: "#f-date", note: "#f-note" };
    const sel = field === "noteInput" ? ".field-input" : map[this.focusField];
    if (!sel) return;
    const self = this;
    const go = function(){
      try{
        wx.createSelectorQuery().in(self).selectViewport().scrollOffset(function(off){
          const top = (off && off.scrollTop) ? off.scrollTop : 0;
          wx.createSelectorQuery().in(self).select(sel).boundingClientRect(function(rect){
            if (!rect || rect.top == null) return;
            const inset = field === "noteInput" ? 8 : 96;
            wx.pageScrollTo({ scrollTop: Math.max(0, top + rect.top - inset), duration: 200 });
          }).exec();
        }).exec();
      }catch(e){}
    };
    if (typeof wx.nextTick === "function") wx.nextTick(go); else go();
  },

  /** 只刷新默认单位（设置里换了显示单位时用）。 */
  reloadUnit(){
    const L = i18n.ns("weight");
    const db = core.getDB();
    const settings = weight.normSettings(db.weightSettings);
    if (this.editingId || this.data.editing || this.unitTouched || this.pendingVoice
        || String(this.valueDraft || "").trim()) return;
    this.setData({ "form.unit": settings.unit, "form.unitName": unitNameOf(L, settings.unit), "form.unitShort": L.unit[settings.unit] });
    this.refresh();
  },

  /* ---------------- 校验 ---------------- */

  /**
   * 校验整张表单 → 决定「保存按钮能不能点」+ 「错误位说什么」。
   * ⚠️ **空输入不报错**（只是不能保存）；其余一律**就地报错**（不静默过滤）。
   */
  refresh(){
    const L = i18n.ns("weight");
    const form = this.data.form;
    const text = String(this.valueDraft || "").trim();
    let err = "";
    let notice = "";
    let ok = false;

    if (text){
      const norm = weight.normalizeWeightInput(text, form.unit);
      if (!norm.ok){
        err = L.err[norm.code] || L.err.E_WT_EMPTY;
      } else if (rawOutOfRange(text, form.unit)){
        // ⚠️ **原值越界 → 拒绝**（F-02-AC-24「不被取整救活」）：
        //   L1 的顺序是「先取整 → 后校验」→ `9.999 公斤` 会变成 `10 公斤` 通过 →
        //   这里用**原值**再判一次（页面层前置兜底 · L1 顺序问题已登记为 Q1）。
        err = L.err[weight.WT_ERR.RANGE] || L.err.E_WT_RANGE;
      } else {
        ok = true;
        // ⚠️ **精度取整要提示**（B1.5「不静默丢弃」）：告诉用户被取整成了多少。
        if (norm.rounded) notice = i18n.fmt(L.err.E_WT_ROUNDED, { v: String(norm.value), u: L.unit[form.unit] });
      }
    }
    if (!err){
      const dv = weight.validateDate(form.date, todayISO());
      if (!dv.ok) err = L.err[dv.code] || L.err.E_WT_DATE;
      else {
        const nv = weight.validateNote(form.note);
        if (!nv.ok) err = L.err[nv.code] || L.err.E_WT_NOTE;
      }
    }
    this.setData({ "form.err": err, "form.notice": notice, canSave: ok && !err });
  },

  /* ---------------- 输入 ---------------- */

  onNumberKey(e){
    if (!this.data.loaded || this.data.saving || this.data.unitOpen || this.data.notFound) return;
    if (this.data.noteKeyboardHeight) wx.hideKeyboard();
    const key = e.currentTarget.dataset.key;
    const current = this.valueDraft || "";
    if (key === "delete"){ this.onValueInput(current.slice(0, -1)); return; }
    if (key === "." && current.includes(".")){
      wx.showToast({ title: this.data.L.err.E_WT_CHARS, icon: "none" });
      return;
    }
    if (key !== "." && !/^\d$/.test(key)) return;
    const next = key === "." ? (current || "0") + "." : (current === "0" ? "" : current) + key;
    if (next.length > 7){
      wx.showToast({ title: this.data.L.add.valueTooLong, icon: "none" });
      return;
    }
    this.onValueInput(next);
  },

  onValueInput(input){
    const value = typeof input === "string" ? input : input.detail.value;
    this.valueDraft = String(value == null ? "" : value);
    this.setData({ "form.text": this.valueDraft });
    this.refresh();
  },

  onNoteKeyboardHeight(e){
    const height = Math.max(0, Number(e.detail.height) || 0);
    if (height === this.data.noteKeyboardHeight) return;
    this.setData({ noteKeyboardHeight: height }, () => {
      this.measureDock();
      if (height) this.scrollToFocus("noteInput");
    });
  },

  onNoteBlur(){
    if (this.data.noteKeyboardHeight) this.setData({ noteKeyboardHeight: 0 }, () => this.measureDock());
  },

  onNoteInput(e){
    this.noteTouched = true;
    const raw = String(e.detail.value == null ? "" : e.detail.value);
    const note = raw.slice(0, weight.WT_NOTE_MAX);
    this.setData({ "form.note": note });
    this.refresh();
    if (raw.length > weight.WT_NOTE_MAX) wx.showToast({ title: this.data.L.add.noteTruncated, icon: "none" });
    return note;
  },

  onToggleNote(){
    const open = !this.data.noteOpen;
    this.setData({ noteOpen: open, noteToggleText: open ? this.data.L.add.noteHide : this.data.L.add.noteAdd });
  },

  /** 日期选择（**禁未来**：选择器的上界就是今天）。 */
  onPickDate(e){
    const iso = String(e.detail.value || "");
    const L = i18n.ns("weight");
    const dv = weight.validateDate(iso, todayISO());
    if (!dv.ok){
      this.setData({ "form.err": L.err[dv.code] || L.err.E_WT_DATE });
      return;
    }
    // ⚠️ **用户自己动过日期** → 语音回填**不得**覆盖它（F03-B9）。
    this.dateTouched = true;
    this.setData({ "form.date": iso, "form.err": "" });
    this.refresh();
  },

  /** 快捷日期（今天 / 昨天 / 前天 —— **相对日期由 L1 解析**，不自己算）。 */
  onQuickDate(e){
    const iso = e.currentTarget.dataset.iso;
    if (!iso) return;
    // ⚠️ **用户自己动过日期** → 语音回填**不得**覆盖它（F03-B9）。
    this.dateTouched = true;
    this.setData({ "form.date": iso, "form.err": "" });
    this.refresh();
  },

  /* ---------------- 单位 ---------------- */

  onOpenUnit(){ this.setData({ unitOpen: true }); },

  onCloseUnit(){ this.setData({ unitOpen: false }); },

  /**
   * 选单位（**单击即选中即关闭** · F-02-AC-02）。
   * ⚠️ **已输入数值 → 二次确认**（F02-B5）：不得静默改数。
   */
  onPickUnit(e){
    const key = e.currentTarget.dataset.key;
    const L = i18n.ns("weight");
    this.setData({ unitOpen: false });
    if (!key) return;
    if (key === this.data.form.unit){ this.unitTouched = true; return; }
    const text = String(this.valueDraft || "").trim();
    if (!text){
      this.unitTouched = true;
      this.setData({ "form.unit": key, "form.unitName": unitNameOf(L, key), "form.unitShort": L.unit[key] });
      this.refresh();
      return;
    }
    const self = this;
    wx.showModal({
      title: L.add.unitSwitchTitle,
      content: i18n.fmt(L.add.unitSwitchBody, { u: L.unit[key], v: text }),
      confirmText: L.add.confirm,
      cancelText: L.add.cancel,
      success: function(res){
        if (!res.confirm) return;             // 取消 → 单位与数值都不变
        self.unitTouched = true;
        self.setData({ "form.unit": key, "form.unitName": unitNameOf(L, key), "form.unitShort": L.unit[key] });
        self.refresh();
      }
    });
  },

  /* ---------------- 保存 ---------------- */

  onSave(){
    if (this.data.saving) return;            // ⚠️ 防重复点击（只产生一条记录）
    const L = i18n.ns("weight");
    const form = this.data.form;
    const text = String(this.valueDraft || "").trim();
    const today = todayISO();

    // —— 保存前再校验一遍（**判据只有 L1 一份**）——
    const norm = weight.normalizeWeightInput(text, form.unit);
    if (!norm.ok){ this.setData({ "form.err": L.err[norm.code] || L.err.E_WT_EMPTY, canSave: false }); return; }
    // ⚠️ **原值越界 → 拒绝**（F-02-AC-24）：落库前再兜一次（保存是最后一道闸）。
    if (rawOutOfRange(text, form.unit)){
      this.setData({ "form.err": L.err[weight.WT_ERR.RANGE] || L.err.E_WT_RANGE, canSave: false });
      return;
    }
    const dv = weight.validateDate(form.date, today);
    if (!dv.ok){ this.setData({ "form.err": L.err[dv.code] || L.err.E_WT_DATE }); return; }
    const nv = weight.validateNote(form.note);
    if (!nv.ok){ this.setData({ "form.err": L.err[nv.code] || L.err.E_WT_NOTE }); return; }

    const editId = this.editingId;
    let record = null;
    // ⚠️ **来源**：语音回填过的记录 → `voice`；否则 `manual`（编辑时另按原记录保留）。
    let source = (this.voiceSource === weight.WT_SOURCE_VOICE)
      ? weight.WT_SOURCE_VOICE
      : weight.WT_SOURCE_MANUAL;

    if (editId){
      const old = findRecord(core.getDB().weights || [], editId);
      if (!old){
        // ⚠️ **编辑时记录已被删除** → 提示 + 回到列表，不报错崩溃。
        wx.showToast({ title: L.detail.notFound, icon: "none", duration: 2000 });
        this.goList();
        return;
      }
      const er = weight.editRecord(old, { text: text, unit: form.unit, date: form.date, note: form.note });
      if (!er.ok){ this.setData({ "form.err": L.err[er.code] || L.err.E_WT_EMPTY }); return; }
      record = er.record;
      source = old.source;                    // ⚠️ **source 保留**（B3.4：编辑不改来源）
    } else {
      const mr = weight.makeRecord({
        text: text, unit: form.unit, date: form.date, today: today,
        source: source, note: form.note,
        createdAt: Date.now(), id: newId()
      });
      if (!mr.ok){ this.setData({ "form.err": L.err[mr.code] || L.err.E_WT_EMPTY }); return; }
      record = mr.record;
    }

    const self = this;
    this.setData({ saving: true });
    storage.commit(function(){
      const db = core.getDB();
      if (!Array.isArray(db.weights)) db.weights = [];
      if (editId){
        const arr = db.weights;
        for (let i = 0; i < arr.length; i++){
          if (arr[i] && arr[i].id === editId){
            const latest = weight.editRecord(arr[i], { text: text, unit: form.unit, date: form.date, note: form.note });
            if (!latest.ok) return false;
            record = latest.record;
            source = arr[i].source;
            arr[i] = record;
            return storage.save(db);
          }
        }
        return false;
      } else {
        // ⚠️ **一天多条 → 直接新增**（不询问、不覆盖 · B3.1）
        db.weights.push(record);
      }
      return storage.save(db);
    }, function(){ return i18n.t("toast.saved"); })
      .then(function(ok){
        if (!ok){
          // ⚠️ **失败：表单内容原样保留**，用户可直接重试（commit 内部已弹失败提示）。
          self.setData({ saving: false });
          return;
        }
        if (editId) track.track("weight_record_edit", { source: source });
        else track.track("weight_record_create", { source: source, unit: record.unit });
        // ⚠️ **让来源页知道「有一条变了」**（F-02-AC-23 / F-06-AC-14）：
        //   列表页据此**定位新条目 / 定位改期后的那条**（不是让用户自己找）。
        self.notifyPrev(record);
        self.goBackBySource();
      });
  },

  /* ---------------- 导航 ---------------- */

  /**
   * 保存成功后的去向（F-02-AC-22 · D-203）。取消使用原页面栈。
   * ============================================================================
   * - **编辑** → 回**详情页**（F-02-AC-23「编辑…保存 → 详情返回」）；
   * - **有来源标记**（`home` / `list` / `stats`）→ 回**来源页**
   *   （列表回列表并定位、趋势回趋势并保留窗口、首页回首页）；
   * - **缺省来源**（总览快捷入口）→ 回**瘦了么首页**
   *   （F-02-AC-22「总览保存回首页」；栈底仍留总览 → 用户还能退回总览）。
   */
  goBackBySource(){
    const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
    if (this.editingId){
      if (pages.length > 1){ wx.navigateBack(); return; }
      wx.redirectTo({ url: "/pages/weight/list" });
      return;
    }
    if (this.from === "home" || this.from === "list" || this.from === "stats"){
      if (pages.length > 1){ wx.navigateBack(); return; }
      wx.redirectTo({ url: "/pages/weight/index" });
      return;
    }
    wx.redirectTo({ url: "/pages/weight/index" });
  },

  /**
   * **取消**（F-02-AC-22 · D-203 · **显式取消**）：**不落库**、**回来源页**。
   * ⚠️ 取消**不写盘**（一条记录都不产生），也不清空来源页的状态。
   */
  onCancel(){
    if (this.data.unitOpen){ this.onCloseUnit(); return; }
    const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
    if (pages.length > 1){ wx.navigateBack(); return; }
    if (this.editingId || this.from === "home" || this.from === "list" || this.from === "stats"){
      this.goBackBySource();
      return;
    }
    wx.redirectTo({ url: "/pages/overview/index" });
  },

  /**
   * 通知来源页（「有一条记录变了」）—— **进程内**（同一次页面栈里，不落盘）。
   * @param {Object} record 刚保存的记录
   */
  notifyPrev(record){
    const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
    const prev = pages[pages.length - 2];
    if (!prev || typeof prev.onRecordSaved !== "function") return;
    try{ prev.onRecordSaved(record); }catch(e){}
  },

  /** 回列表（记录已不存在时的出口）。 */
  goList(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/weight/list" });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 → **表单回到空值**
   *   （F-07-AC-16 / AC-19：「新增为空表」；旧草稿与旧语音结果都不许复活）。
   */
  invalidateSessionState(){
    this.valueDraft = "";
    this.noteDraft = "";
    this.pendingVoice = null;
    this.voiceSource = "";
    this.dateTouched = false;
    this.unitTouched = false;
    this.noteTouched = false;
    const today = todayISO();
    const unit = weight.normSettings(core.getDB().weightSettings).unit;
    const labels = i18n.ns("weight");
    this.setData({
      form: { text: "", note: "", date: today, unit: unit, unitName: unitNameOf(labels, unit), unitShort: labels.unit[unit], err: "", notice: "" },
      today: today, dateOptions: dateOptions(labels, today), notFound: !!this.editingId, editing: false,
      unitOpen: false, noteOpen: false, noteFocused: false, noteToggleText: labels.add.noteAdd, canSave: false
    });
    this.refresh();
  }
});

/** 单位的完整显示名（「公斤 kg」…）。 */
function unitNameOf(L, key){
  if (key === weight.WT_UNIT_JIN) return L.add.unitJin;
  if (key === weight.WT_UNIT_LB) return L.add.unitLb;
  return L.add.unitKg;
}

/** 日期快捷项（**相对日期解析走 L1 的 `relativeDate`**）。 */
function dateOptions(L, today){
  return [
    { key: "today", label: L.date.today, iso: weight.relativeDate(L.date.today, today) },
    { key: "yesterday", label: L.date.yesterday, iso: weight.relativeDate(L.date.yesterday, today) },
    { key: "dayBefore", label: L.date.dayBefore, iso: weight.relativeDate(L.date.dayBefore, today) }
  ];
}
