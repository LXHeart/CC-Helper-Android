/**
 * P26 记账 · 记一笔（手动录入 / 编辑同一套表单 · F-02）
 * ============================================================================
 * **新增与编辑共用这一套表单**（F02-B10）：带 `?id=` 进来就是编辑态。
 *
 * ⚠️ **一切判定走 L1**（`utils/ledger.js`）：
 *   金额解析 / 金额格式 / 金额区间 / 收支 / 分类归一 / 日期校验 / 账目构造 / 编辑 ——
 *   **页面层一律不自己算**（判据只有一份）。
 *
 * ⚠️ **切换收支要清空分类**（F02-B1 / F-02-AC-02）：收入不能选支出类；
 *   **金额保留**（用户重输一遍比重新选更烦）。
 *
 * ⚠️ **不静默丢弃**（B1.4 / F-02-AC-04）：
 *   金额只接受数字与至多一个小数点 → 第二个「.」**当场拒绝并提示**（金额停在上一个合法值）；
 *   越界 → **文本照收**（用户看得见自己输了什么）但**不许保存**；备注超 50 字 → **截断并提示**。
 *
 * ⚠️ **保存必须落盘才算成功**（F02-B9 / F-02-AC-11）：
 *   写盘失败 → 提示失败、**表单内容原样保留**（`storage.commit` 的 fail 分支会自动弹失败提示）。
 *
 * ⚠️ **保存中按钮禁用**（F-02-AC-12）：快速连点**只产生一条**账目。
 *
 * ⚠️ **采集页回填只填空字段**（B4.5 / F-03-AC-08）：
 *   跨页交接约定 = `getApp().globalData.ledgerVoiceFill = { amountFen, categoryId, date, note }`
 *   → 本页在 `onShow` 里读它 → **只填空字段**（不覆盖已手填）→ **读完即清空**。
 *
 * ⚠️ **备注走弹窗，不内联展开**（D-206 · `mp-ledger-note-dialog`）：
 *   弹窗里输入的是**临时值** → **「确定」才写表单**；**取消 / 遮罩 / 返回都不写**
 *   （F-02-AC-22）→ 表单里的原备注一个字都不动。
 *   **保存账目才落库**（F-02-AC-23）→ 「确定空文本」= 清掉备注。
 *
 * ⚠️ **缺项原因在按钮旁边**（F-02-AC-16 / D-200）：
 *   **先金额、再分类**；全齐了显示「确认金额、分类和日期后保存」。
 *   保存按钮**固定叫「保存账目」**（不叫「保存」）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledger = require("../../utils/ledger.js");
const ai = require("../../utils/ai.js");

/** 在账目列里找一条。 */
function findEntry(entries, id){
  const arr = entries || [];
  for (let i = 0; i < arr.length; i++){
    if (arr[i] && arr[i].id === id) return arr[i];
  }
  return null;
}

/**
 * 日期往前挪 n 天（**昨天 / 前天**用）。
 * ⚠️ **L1 没有 `addDaysISO`** → 这里只做「快捷项的显示值」，**不参与任何业务口径**
 *   （校验仍然走 `ledger.validateDate`）。
 */
function shiftDays(iso, n){
  const d = new Date(String(iso || "") + "T00:00:00");
  if (!isFinite(d.getTime())) return "";
  d.setDate(d.getDate() + n);
  const p = function(x){ return x < 10 ? "0" + x : String(x); };
  return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
}

/** 日期快捷项（今天 / 昨天 / 前天 · **相对日期只是显示值**）。 */
function dateOptions(L, today){
  return [
    { key: "today", label: L.dateLabel.today, iso: today },
    { key: "yesterday", label: L.dateLabel.yesterday, iso: shiftDays(today, -1) },
    { key: "dayBefore", label: L.dateLabel.dayBefore, iso: shiftDays(today, -2) }
  ];
}

/** 另一个收支类型。 */
function otherType(type){
  return type === ledger.LEDGER_TYPE_INCOME ? ledger.LEDGER_TYPE_EXPENSE : ledger.LEDGER_TYPE_INCOME;
}

/**
 * 分类选择器的顺序（**F-02 分类选择器**：最近使用最多 4 个 → 其余按固定顺序）。
 * ⚠️ **兜底类固定在最后，不参与「最近使用」**（B2.4）。
 * ⚠️ 固定顺序来自 L1 的 `categoriesFor`（**分类 id 只有 L1 那一套**）。
 * @param {string} type 收支类型
 * @param {Array} entries 已有账目（**用来判「最近用过哪些」**）
 * @returns {string[]} 分类 id
 */
function orderCategories(type, entries){
  const ids = ledger.categoriesFor(type);
  const fallback = ledger.defaultCategoryId(type);
  const last = {};
  (entries || []).forEach(function(e){
    const id = String((e && e.categoryId) || "");
    if (!id) return;
    const t = Number(e.createdAt) || 0;
    if (!last[id] || t > last[id]) last[id] = t;
  });
  const recent = ids.filter(function(id){ return id !== fallback && last[id]; })
    .sort(function(a, b){ return last[b] - last[a]; })
    .slice(0, 4);
  const rest = ids.filter(function(id){ return id !== fallback && recent.indexOf(id) < 0; });
  return recent.concat(rest).concat([fallback]);
}

/**
 * 判定一次金额输入能不能收（**判据走 L1 的 `parseAmount`** · B1.3 / B1.4）。
 * @param {string} raw 用户输入
 * @returns {{ok:boolean, value:string, code:string}}
 *   - 格式错（非法字符 / 第二个小数点 / 超过 2 位小数）→ `ok:false` → **拒绝这次输入**
 *   - 越界（0 / 超上限）→ `ok:true`（文本照收）→ **保存按钮禁用**（refresh 里再判）
 *   - 空 → `ok:true`（**空不是错误**，只是不能保存）
 */
function acceptAmount(raw){
  if (raw === "") return { ok: true, value: "", code: "" };
  const dots = raw.split(".").length - 1;
  if (!/^[0-9.]*$/.test(raw) || dots > 1){
    return { ok: false, value: "", code: ledger.LEDGER_ERR.amountFormat };
  }
  const p = ledger.parseAmount(raw);
  if (p.ok) return { ok: true, value: raw, code: "" };
  if (p.err === ledger.LEDGER_ERR.amountFormat) return { ok: false, value: "", code: p.err };
  return { ok: true, value: raw, code: "" };
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** 初始化是否已完成。 */
    loaded: false,
    /** 编辑态（带 `?id=` 进来）。 */
    editing: false,
    /** 记录已不存在（编辑时那条被删了）。 */
    notFound: false,
    /** 表单值。 */
    form: { type: "expense", amount: "", categoryId: "", categoryName: "", date: "", note: "", err: "", reject: "" },
    /** 分类选择器的选项（**只含当前收支类型**）。 */
    categories: [],
    /** 分类选择浮层是否展开。 */
    categoryOpen: false,
    /**
     * ⚠️ **备注弹窗是否打开**（D-206 · `mp-ledger-note-dialog`）：
     *   **备注不再内联展开** → 弹窗里输入 → **确定才写表单**。
     */
    noteDialogOpen: false,
    /** 备注弹窗里的**临时值**（**只有「确定」才写进 `form.note`** · F-02-AC-22/23）。 */
    noteDraft: "",
    /** 备注弹窗里的字数计数（**已写字数**）。 */
    noteCount: 0,
    /** 备注弹窗里的计数文案（**带占位符 → 先格式化再渲染**）。 */
    noteCounterText: "",
    /** 备注行的摘要（**空则显示「加备注」** · D-200）。 */
    noteSummary: "",
    /** 备注长度提示（**上限取 L1 的常量**，不在文案里手抄数字）。 */
    noteMaxText: "",
    /** 金额预览（**2 位小数** · F-02-AC-03）。 */
    amountPreview: "",
    /**
     * ⚠️ **缺项原因**（**按钮附近单独显示** · F-02-AC-16 / D-200）：
     *   先提示金额、再提示分类；全齐了显示「确认金额、分类和日期后保存」。
     */
    saveReason: "",
    /** 行内错误（**格式 / 日期 / 备注超长**这类硬错；缺项走 `saveReason`）。 */
    inlineErr: "",
    /** 保存按钮是否可用（**金额非法 / 没选分类 → 禁用**，不是点了才报错）。 */
    canSave: false,
    /** 保存中（防重复点击 · F-02-AC-12）。 */
    saving: false,
    /** 今天的 ISO（日期选择器的上界 → **未来日期不可选**）。 */
    today: "",
    /** 日期选择器的下界。 */
    minDate: "2000-01-01",
    /** 日期快捷项（今天 / 昨天 / 前天）。 */
    dateOptions: [],
    /** 语音 / 识图入口是否置灰（**未配置识别密钥**）。 */
    voiceOff: true,
    imageOff: true
  },

  onLoad(query){
    this.setData({ L: i18n.ns("ledger") });
    fmt.setNavTitle("ledger.add.title");
    this.editingId = (query && query.id) || "";
    /** ⚠️ **金额草稿放在实例上**：回写 value 会让输入法光标跳到末尾。 */
    this.amountText = "";
    /** ⚠️ **用户动过收支**（默认的「支出」不算已手填 → 采集页可按分类切过来）。 */
    this.typeTouched = false;
    /** ⚠️ **用户动过日期**（默认的「今天」不算已手填）。 */
    this.dateTouched = false;
    /** ⚠️ **本页发起采集时用的通道**（语音 / 识图）→ 落库时的 `source`。 */
    this.pendingSource = "";
    /** ⚠️ **这条账目的来源**（接过识别结果 → voice / image；否则 manual）。 */
    this.fillSource = "";
    /** 待回填的采集结果（**可能在表单就绪之前就到**）。 */
    this.pendingFill = null;
    /** 回退输入框显示用的令牌（**只认最后一次**）。 */
    this.rejectToken = 0;
    this.refreshEntryState();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.init(); })
      .catch(function(){ self.setData({ loading: false }); });
  },

  onShow(){
    // ⚠️ **采集页回填**（语音 / 识图）：**只填空字段**，**读完即清空**。
    const fill = this.takeFill();
    if (fill) this.pendingFill = fill;
    if (this.data.loaded) this.applyPendingFill();
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshEntryState();
    // ⚠️ **导航栏标题跟着编辑态走**（清空成功后本页已不是编辑态 → 标题不许还写着「编辑」）。
    //   ⚠️ **只能在本页可见时设**（`wx.setNavigationBarTitle` 改的是**当前页**的标题 →
    //   在隐藏页里调会把**别的页**的标题改掉）。
    fmt.setNavTitle(this.data.editing ? "ledger.add.titleEdit" : "ledger.add.title");
  },

  /* ---------------- 识别通道入口 ---------------- */

  /**
   * 语音 / 识图入口的置灰状态（**唯一判据 = 有没有识别密钥**）。
   */
  refreshEntryState(){
    const off = !ai.hasKey();
    this.setData({ voiceOff: off, imageOff: off });
  },

  /**
   * 说一句（**未配密钥 → 不跳转、不申请麦克风、不发请求** · B4.1）。
   */
  onVoice(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true, imageOff: true });
      wx.showToast({ title: i18n.ns("ledger").add.needKey, icon: "none", duration: 2000 });
      return;
    }
    this.pendingSource = ledger.LEDGER_SOURCE_VOICE;
    wx.navigateTo({ url: "/pages/ledger/capture?mode=voice&from=add" });
  },

  /**
   * 拍一张（**未配密钥 → 不跳转、不弹选图、不发请求** · B4.1）。
   */
  onImage(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true, imageOff: true });
      wx.showToast({ title: i18n.ns("ledger").add.needKey, icon: "none", duration: 2000 });
      return;
    }
    this.pendingSource = ledger.LEDGER_SOURCE_IMAGE;
    wx.navigateTo({ url: "/pages/ledger/capture?mode=image&from=add" });
  },

  /**
   * 缺密钥时的「去设置」→ **统一应用设置中心的「通用」组**（D-210 / T-project-004）。
   * ⚠️ **去设置不启动识别**（不申请麦克风、不弹选图）→ 只跳设置页（F-01-AC-06 / F-02-AC-21）。
   * ⚠️ **表单内容保留**（F-02-AC-21）：设置页是 `navigateTo` → 本页实例保活 →
   *   返回时 `onShow` **不动表单**（本会话的输入还在；**不承诺跨刷新草稿**）。
   */
  onGoSetting(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /* ---------------- 跨页回填（采集页 → 记一页） ---------------- */

  /**
   * 取采集页回填的结果。
   * ⚠️ **跨页交接约定**（与采集页 worker 约定好，**不要自创字段名**）：
   *   采集页确认后 → `getApp().globalData.ledgerVoiceFill = { amountFen, categoryId, date, note }`
   *   → `wx.navigateBack()` → **本页在 onShow 里读它** → **读完即清空**。
   * @returns {Object|null}
   */
  takeFill(){
    const app = getApp();
    const g = app && app.globalData;
    if (!g || !g.ledgerVoiceFill) return null;
    const fill = g.ledgerVoiceFill;
    g.ledgerVoiceFill = null;              // ⚠️ **读完即清空**（不留给下一次进页面）
    return fill;
  },

  /** 表单就绪后再回填（**结果可能比读盘先到**）。 */
  applyPendingFill(){
    const fill = this.pendingFill;
    if (!fill) return;
    this.pendingFill = null;
    this.applyFill(fill);
  },

  /**
   * 回填：**只填空字段，不覆盖已手填**（B4.5 / F-03-AC-08）。
   * ⚠️ **抽不准的值不写**：金额不在区间 / 分类不在集内 / 日期非法 → **这一项留空**。
   */
  applyFill(fill){
    if (!fill) return;
    const L = i18n.ns("ledger");
    const form = Object.assign({}, this.data.form);
    let changed = false;

    // —— 金额（**空着才填**；展示用 2 位小数 · F-02-AC-03）——
    if (!String(form.amount || "").trim() && fill.amountFen != null){
      const fen = Math.round(Number(fill.amountFen));
      if (isFinite(fen) && fen >= ledger.LEDGER_MIN_FEN && fen <= ledger.LEDGER_MAX_FEN){
        this.amountText = ledger.formatFen(fen);
        form.amount = this.amountText;
        changed = true;
      }
    }

    // —— 分类（**空着才填**；集外分类不写 · B2.7）——
    const fillCat = String(fill.categoryId || "");
    if (fillCat && !form.categoryId){
      if (ledger.isCategory(fillCat, form.type)){
        form.categoryId = fillCat;
        form.categoryName = this.catName(fillCat);
        changed = true;
      } else if (!this.typeTouched && ledger.isCategory(fillCat, otherType(form.type))){
        // ⚠️ **分类与收支必须一致**（B1.1）：给的是另一侧的分类 → **切到那一侧**
        //   （只有用户**没自己动过**收支时才切 → 不覆盖已手填）。
        form.type = otherType(form.type);
        form.categoryId = fillCat;
        form.categoryName = this.catName(fillCat);
        changed = true;
      }
    }

    // —— 日期（**用户没自己动过**才填；默认的「今天」不算已手填）——
    if (fill.date && !this.dateTouched){
      const dv = ledger.validateDate(String(fill.date), this.data.today);
      if (dv.ok){ form.date = dv.date; changed = true; }
    }

    // —— 备注（**空着才填**；超长不写）——
    if (!String(form.note || "").trim() && fill.note){
      const n = String(fill.note);
      if (n.length <= ledger.LEDGER_NOTE_MAX){ form.note = n; changed = true; }
    }

    // ⚠️ **来源**：接过一次识别结果 → 这条就算语音 / 识图记的。
    this.fillSource = this.pickSource(fill);
    if (!changed) return;
    // ⚠️ **备注行的摘要要跟着表单走**（识别回填的备注也要看得见）。
    this.setData({ form: form, categories: this.buildCategories(form.type), noteSummary: form.note || "" });
    this.refresh();
  },

  /**
   * 这条账目的来源（`manual` / `voice` / `image`）。
   * ⚠️ 优先用采集页给的 `source`；没有就用**本页发起采集时用的通道**
   *   —— 交接只约定了 `{amountFen, categoryId, date, note}`，**没有 source**，
   *   所以「从哪个通道回来」由本页自己记（`pendingSource`）。
   */
  pickSource(fill){
    const s = String((fill && fill.source) || "");
    if (s === ledger.LEDGER_SOURCE_VOICE || s === ledger.LEDGER_SOURCE_IMAGE) return s;
    return this.pendingSource || "";
  },

  /* ---------------- 初始化 ---------------- */

  init(){
    const L = i18n.ns("ledger");
    const today = ledger.todayISO();
    const form = {
      type: ledger.LEDGER_TYPE_EXPENSE,
      amount: "",
      categoryId: "",
      categoryName: "",
      date: today,
      note: "",
      err: "",
      reject: ""
    };
    let editing = false;
    let notFound = false;

    if (this.editingId){
      const old = findEntry(this.readEntries(), this.editingId);
      if (!old){
        // ⚠️ **编辑时那条账目已被删除** → 提示 + 回到列表，**不报错崩溃**。
        notFound = true;
      } else {
        editing = true;
        form.type = (old.type === ledger.LEDGER_TYPE_INCOME) ? ledger.LEDGER_TYPE_INCOME : ledger.LEDGER_TYPE_EXPENSE;
        // ⚠️ **回显用 2 位小数**（与列表口径一致 · F-02-AC-03）。
        this.amountText = ledger.isReadableEntry(old) ? ledger.formatFen(Number(old.amountFen)) : "";
        form.amount = this.amountText;
        form.categoryId = String(old.categoryId || "");
        form.categoryName = this.catName(form.categoryId);
        form.date = ledger.isRealDate(old.date) ? old.date : "";
        form.note = String(old.note || "");
      }
    }

    this.setData({
      loading: false,
      loaded: true,
      editing: editing,
      notFound: notFound,
      form: form,
      today: today,
      minDate: "2000-01-01",
      dateOptions: dateOptions(L, today),
      categories: this.buildCategories(form.type),
      noteSummary: form.note || "",
      // ⚠️ **带占位符的文案必须先格式化再渲染**（直接渲染会显示成「备注最多 {n} 字」）。
      noteMaxText: i18n.fmt(L.add.noteMax, { n: ledger.LEDGER_NOTE_MAX })
    });
    fmt.setNavTitle(editing ? "ledger.add.titleEdit" : "ledger.add.title");

    if (notFound){
      wx.showToast({ title: L.add.notFound, icon: "none", duration: 2000 });
      this.goBack();
      return;
    }
    this.refresh();
    // ⚠️ **采集页结果可能比表单先到**（onShow 先于读盘就绪）→ 表单就绪后再回填。
    if (this.pendingFill) this.applyPendingFill();
  },

  /* ---------------- 小工具 ---------------- */

  /** 读账目（**读盘失败不抛** → 当成空列表，保存时仍会写盘报错）。 */
  readEntries(){
    try{
      const db = core.getDB();
      return (db && Array.isArray(db.ledgerEntries)) ? db.ledgerEntries : [];
    }catch(e){ return []; }
  },

  /** 分类中文名（**名字只在 i18n 里**）。 */
  catName(id){
    const L = i18n.ns("ledger");
    return L.cat[id] || "";
  },

  /** 分类选择器的选项（**只含当前收支类型**）。 */
  buildCategories(type){
    const L = i18n.ns("ledger");
    return orderCategories(type, this.readEntries()).map(function(id){
      return { id: id, name: L.cat[id] || id };
    });
  },

  /* ---------------- 校验 ---------------- */

  /**
   * 校验整张表单 → 决定「保存按钮能不能点」+「按钮旁边那句缺项原因」。
   *
   * ⚠️ **缺项与硬错分开**（F-02-AC-16 · D-200）：
   *   - **缺项**（金额空 / 没选分类）→ 显示在**保存按钮旁边**（`saveReason`），
   *     **顺序固定：先金额、再分类**；
   *   - **硬错**（金额格式 / 日期非法 / 备注超长）→ 显示在**行内**（`inlineErr`），
   *     因为它指的是**某一个字段**，得贴着那个字段看。
   *
   * ⚠️ **空输入不报错**（只是不能保存）；其余一律**就地报错**（不静默过滤）。
   */
  refresh(){
    const L = i18n.ns("ledger");
    const form = this.data.form;
    const amt = String(form.amount || "");
    /** 缺项原因（**金额 → 分类**，F-02-AC-16）。 */
    let missing = "";
    /** 硬错误（格式 / 日期 / 备注）。 */
    let hard = "";
    let ok = false;
    let fen = 0;

    if (!amt.trim()){
      // ⚠️ **先金额**（F-02-AC-16：金额分类都空 → 先提示金额）。
      missing = L.err.amount_empty;
    }else{
      const p = ledger.parseAmount(amt);
      if (p.ok){ ok = true; fen = p.fen; }
      else hard = L.err[p.err] || L.err.amount_format;
    }
    // ⚠️ **再分类**（F-02-AC-16）。
    if (!missing && !hard && !form.categoryId) missing = L.err.category_invalid;
    if (!missing && !hard){
      const dv = ledger.validateDate(form.date, this.data.today);
      if (!dv.ok) hard = L.err[dv.err] || L.err.date_invalid;
    }
    if (!missing && !hard && String(form.note || "").length > ledger.LEDGER_NOTE_MAX) hard = L.err.note_too_long;

    // ⚠️ **被拒绝的输入**（第二个小数点 / 非法字符 / 备注超长）→ 当场提示（不静默丢弃）。
    const reject = String(form.reject || "");
    const shown = reject ? (L.err[reject] || missing || hard) : (missing || hard);

    this.setData({
      "form.err": shown,
      inlineErr: hard,
      saveReason: missing || hard || L.add.saveHint,
      canSave: ok && !missing && !hard && !!form.categoryId,
      amountPreview: ok ? i18n.fmt(L.add.amountPreview, { v: L.yuan + ledger.formatFen(fen) }) : ""
    });
  },

  /* ---------------- 会话态失效（F-06 / F-07） ---------------- */

  /**
   * **让账目模块的会话临时态失效**（模块级「清空账目」/ 全量清空成功后调用）。
   * ⚠️ **只清账目范围**（ledger B5.6「清空账目只清 ledger 及其临时态」/ F-06-AC-07）：
   *   别的模块（待办草稿 / 保质期表单 / 瘦了么交接值）**一律不受影响**。
   * ⚠️ **表单草稿就是页面实例上的表单值**（记账模块没有跨栈草稿表）→
   *   清空后本页若还留着旧表单，用户会把已被清掉的账目内容再存一遍。
   */
  invalidateLedgerSessionState(){
    // ⚠️ **识别结果的跨页交接值作废**（采集页 → 记一页；不清 → 旧结果会回填到空表单上）。
    const app = (typeof getApp === "function") ? getApp() : null;
    if (app && app.globalData) app.globalData.ledgerVoiceFill = null;
    // ⚠️ **编辑中的那条账目已被清掉** → 不再是编辑态（否则保存时按旧 id 改一条不存在的记录
    //   → 界面说「已保存」而库里什么都没有 = 界面说谎）。
    this.editingId = "";
    this.amountText = "";
    this.typeTouched = false;
    this.dateTouched = false;
    this.pendingSource = "";
    this.fillSource = "";
    this.pendingFill = null;
    this.rejectToken = 0;
    const L = i18n.ns("ledger");
    const today = ledger.todayISO();
    const form = {
      type: ledger.LEDGER_TYPE_EXPENSE,
      amount: "",
      categoryId: "",
      categoryName: "",
      date: today,
      note: "",
      err: "",
      reject: ""
    };
    this.setData({
      editing: false,
      notFound: false,
      form: form,
      categories: this.buildCategories(form.type),
      categoryOpen: false,
      // ⚠️ **备注弹窗里的临时值也要作废**（它是表单草稿的一部分 · F-02-AC-22）。
      noteDialogOpen: false,
      noteDraft: "",
      noteCount: 0,
      noteSummary: "",
      inlineErr: "",
      today: today,
      minDate: "2000-01-01",
      dateOptions: dateOptions(L, today)
    });
    // ⚠️ **标题不在这里设**（本页此刻可能是**隐藏页** → `wx.setNavigationBarTitle` 改的是
    //   **当前页**的标题 → 只能等本页可见时由 `onShow` 同步）。
    this.refresh();
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」成功后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：设置中心遍历页面栈逐页调同名方法。
   */
  invalidateSessionState(){
    this.invalidateLedgerSessionState();
  },

  /* ---------------- 输入 ---------------- */

  /**
   * 金额输入（**只接受数字与至多一个小数点** · B1.4 / F-02-AC-04）。
   * ⚠️ **格式错 → 拒绝这次输入**（金额停在上一个合法值）+ 当场提示；
   *   **越界 → 文本照收**（用户看得见自己输了什么）但保存按钮禁用。
   */
  onAmountInput(e){
    const raw = String(e.detail.value == null ? "" : e.detail.value);
    const next = acceptAmount(raw);
    if (!next.ok){
      this.rejectAmount(next.code);
      return;
    }
    this.amountText = next.value;
    this.setData({ "form.amount": next.value, "form.reject": "" });
    this.refresh();
  },

  /**
   * 拒绝一次金额输入：**回退输入框的显示** + 当场提示。
   * ⚠️ **为什么回退要两步**：小程序只在 `value` **真的变了**时才把新值推给输入框；
   *   拒绝第二个小数点时输入框里已经多了那个「.」，而绑定值没变 → **推不下去** →
   *   输入框会一直显示「1.2.」→ 看起来像没拦住（F-02-AC-04：金额停在 1.2）。
   *   → 先置空（值变了 → 推一次），再在回调里写回上一个合法值（再推一次）。
   */
  rejectAmount(code){
    const self = this;
    const token = ++this.rejectToken;
    this.setData({ "form.reject": code });
    this.setData({ "form.amount": "" }, function(){
      if (self.rejectToken !== token){ self.refresh(); return; }   // 已有更新的回退 → 这次作废
      self.setData({ "form.amount": self.amountText }, function(){ self.refresh(); });
    });
  },

  /* ---------------- 备注弹窗（D-206 · `mp-ledger-note-dialog`） ---------------- */

  /**
   * 打开备注弹窗（**弹窗里的值是临时值**）。
   * ⚠️ **每次打开都从表单当前值起稿**（F-02-AC-22）：
   *   上一次没确认就关掉的草稿**不许残留** → 重新打开读到的永远是表单里的值。
   */
  onOpenNote(){
    const cur = String(this.data.form.note || "");
    this.setNoteDraft(cur);
    this.setData({ noteDialogOpen: true });
  },

  /**
   * 写一次临时备注（**连带刷新字数计数**）。
   * ⚠️ **计数文案带占位符** → 必须先 `i18n.fmt` 再渲染（否则页面上会出现「{n}/{max}」）。
   * @param {string} text 临时值
   */
  setNoteDraft(text){
    const L = i18n.ns("ledger");
    const s = String(text == null ? "" : text);
    this.setData({
      noteDraft: s,
      noteCount: s.length,
      noteCounterText: i18n.fmt(L.add.noteCounter, { n: s.length, max: ledger.LEDGER_NOTE_MAX })
    });
  },

  /**
   * 弹窗里的输入（**≤ `LEDGER_NOTE_MAX` 字** · F-02-AC-14）：
   *   超长**当场截断并提示**，不静默吞掉。
   * ⚠️ **上限取 L1 的常量**，不在页面里手抄数字。
   */
  onNoteDraftInput(e){
    const raw = String(e.detail.value == null ? "" : e.detail.value);
    if (raw.length > ledger.LEDGER_NOTE_MAX){
      this.setNoteDraft(raw.slice(0, ledger.LEDGER_NOTE_MAX));
      wx.showToast({ title: this.data.noteMaxText, icon: "none", duration: 1500 });
      return;
    }
    this.setNoteDraft(raw);
  },

  /**
   * 「确定」→ **只更新表单**（F-02-AC-23）：
   *   - 确定**空文本 = 清掉备注**（用户想删备注就是这么干的）；
   *   - **保存账目才落库** —— 这里只改表单，不写盘。
   */
  onConfirmNote(){
    const draft = String(this.data.noteDraft || "");
    this.setData({
      noteDialogOpen: false,
      "form.note": draft,
      "form.reject": "",
      noteSummary: draft
    });
    this.setNoteDraft("");
    this.refresh();
  },

  /**
   * 「取消」/ 点遮罩 → **不写表单**（F-02-AC-22）：
   *   原表单的备注（连同其它字段）**一个字都不动**，临时值直接丢掉。
   */
  onCancelNote(){
    this.setData({ noteDialogOpen: false });
    this.setNoteDraft("");
  },

  /* ---------------- 收支 ---------------- */

  /**
   * 切换收支（**清空已选分类** · F02-B1 / F-02-AC-02；**金额保留**）。
   */
  onType(e){
    const t = e.currentTarget.dataset.type;
    if (t !== ledger.LEDGER_TYPE_EXPENSE && t !== ledger.LEDGER_TYPE_INCOME) return;
    if (t === this.data.form.type) return;
    this.typeTouched = true;
    this.setData({
      "form.type": t,
      "form.categoryId": "",
      "form.categoryName": "",
      categories: this.buildCategories(t)
    });
    this.refresh();
  },

  /* ---------------- 分类 ---------------- */

  onOpenCategory(){ this.setData({ categoryOpen: true }); },

  onCloseCategory(){ this.setData({ categoryOpen: false }); },

  /**
   * 选分类（**单击即选中即关闭** · F-02-AC-09）。
   * ⚠️ **集外分类不写入**（B2.7）→ 界面上不存在的分类绝不许落库。
   */
  onPickCategory(e){
    const id = e.currentTarget.dataset.id;
    this.setData({ categoryOpen: false });
    if (!id) return;
    const type = this.data.form.type;
    if (!ledger.isCategory(id, type)) return;
    this.setData({ "form.categoryId": id, "form.categoryName": this.catName(id) });
    this.refresh();
  },

  /* ---------------- 日期 ---------------- */

  /** 日历选日期（**禁未来**：选择器的上界就是今天 · F-02-AC-08）。 */
  onPickDate(e){
    const iso = String(e.detail.value || "");
    const dv = ledger.validateDate(iso, this.data.today);
    if (!dv.ok){
      this.setData({ "form.reject": dv.err });
      this.refresh();
      return;
    }
    this.dateTouched = true;
    this.setData({ "form.date": dv.date, "form.reject": "" });
    this.refresh();
  },

  /** 快捷日期（今天 / 昨天 / 前天 · F-02-AC-07）。 */
  onQuickDate(e){
    const iso = e.currentTarget.dataset.iso;
    if (!iso) return;
    const dv = ledger.validateDate(String(iso), this.data.today);
    if (!dv.ok){
      this.setData({ "form.reject": dv.err });
      this.refresh();
      return;
    }
    this.dateTouched = true;
    this.setData({ "form.date": dv.date, "form.reject": "" });
    this.refresh();
  },

  /* ---------------- 保存 ---------------- */

  onSave(){
    if (this.data.saving) return;            // ⚠️ 防重复点击（只产生一条账目 · F-02-AC-12）
    const L = i18n.ns("ledger");
    const form = this.data.form;
    const today = this.data.today;

    // —— 保存前再校验一遍（**判据只有 L1 一份**）——
    const parsed = ledger.parseAmount(String(form.amount || ""));
    if (!parsed.ok){
      this.setData({ "form.err": L.err[parsed.err] || L.err.amount_empty, canSave: false });
      return;
    }
    const dv = ledger.validateDate(form.date, today);
    if (!dv.ok){ this.setData({ "form.err": L.err[dv.err] || L.err.date_invalid }); return; }
    if (!form.categoryId){ this.setData({ "form.err": L.err.category_invalid }); return; }
    const note = String(form.note || "");
    if (note.length > ledger.LEDGER_NOTE_MAX){ this.setData({ "form.err": L.err.note_too_long }); return; }

    const editId = this.editingId;
    let entry = null;
    if (editId){
      const old = findEntry(this.readEntries(), editId);
      if (!old){
        // ⚠️ **编辑时那条账目已被删除** → 提示 + 回到列表，不报错崩溃。
        wx.showToast({ title: L.add.notFound, icon: "none", duration: 2000 });
        this.goBack();
        return;
      }
      // ⚠️ **编辑：`source` 保留、`edited` 置真**（B5.3 / F-02-AC-13）—— 一切走 L1。
      entry = ledger.editEntry(old, {
        type: form.type,
        amountFen: parsed.fen,
        categoryId: form.categoryId,
        date: form.date,
        note: note
      });
    } else {
      const source = this.fillSource || ledger.LEDGER_SOURCE_MANUAL;
      entry = ledger.makeEntry({
        type: form.type,
        amountFen: parsed.fen,
        categoryId: form.categoryId,
        date: form.date,
        note: note,
        source: source,
        now: Date.now()
      });
    }
    if (!entry){ this.setData({ "form.err": L.err.amount_range }); return; }

    const self = this;
    this.setData({ saving: true });
    storage.commit(function(){
      const db = core.getDB();
      if (!Array.isArray(db.ledgerEntries)) db.ledgerEntries = [];
      if (editId){
        const arr = db.ledgerEntries;
        for (let i = 0; i < arr.length; i++){
          if (arr[i] && arr[i].id === editId){
            entry = ledger.editEntry(arr[i], { type: form.type, amountFen: parsed.fen, categoryId: form.categoryId, date: form.date, note: note });
            arr[i] = entry;
            return storage.save(db);
          }
        }
        return false;
      } else {
        db.ledgerEntries.push(entry);
      }
      return storage.save(db);
    }, function(){ return i18n.t("toast.saved"); })
      .then(function(ok){
        if (!ok){
          // ⚠️ **失败：表单内容原样保留**，用户可直接重试（commit 内部已弹失败提示）。
          self.setData({ saving: false });
          return;
        }
        // ⚠️ **埋点只报分类 ID 与来源枚举**（§6.7）：**绝不报金额**。
        if (editId) track.track("ledger_entry_edit", { category_id: entry.categoryId, source: entry.source });
        else track.track("ledger_entry_create", { type: entry.type, category_id: entry.categoryId, source: entry.source });
        self.backHome();
      });
  },

  /* ---------------- 导航 ---------------- */

  /** 回首页（**新条目置顶显示** · F02-B8：列表按日期倒序、同日按创建时间倒序）。 */
  backHome(){
    const pages = getCurrentPages();
    if (this.editingId && pages.length > 1){ wx.navigateBack(); return; }
    const previous = pages[pages.length - 2];
    if (previous && previous.route === "pages/ledger/index"){ wx.navigateBack(); return; }
    wx.redirectTo({ url: "/pages/ledger/index" });
  },

  /** 回列表（账目已不存在时的出口）。 */
  goBack(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/ledger/index" });
  }
});
