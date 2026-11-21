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

/**
 * ⚠️ **RecorderManager 注销用的共享空函数（R-001）** —— 官方**没有 offXxx 注销 API**
 *   → onUnload 时只能用「再注册一个空函数」把本页回调顶掉（覆盖语义下生效；
 *   累积语义下只是追加一个 no-op，无副作用）。共享同一引用，反复进出页面不新增闭包。
 */
const REC_NOOP = function(){};

/**
 * **回保质期首页**（AS-1 方案 A · D-213 / T-project-003）。
 * ⚠️ **不再用「切 tab」的那个 API**：全仓已无 tab 页 → 它**必失败**（微信限制）。
 * ⚠️ **栈内有首页 → `navigateBack` 回到它**（`delta` = 当前页到首页的距离）
 *   → 首页 `onShow` 会重算列表 → 用户回到列表就**看得见刚保存的那一件**；
 * ⚠️ **栈内没有首页**（例如从今日总览的「记物品」直接进来的）
 *   → `reLaunch` 直达首页 → 首页成为栈底 → 原生导航栏自动显示「返回首页」→ 回今日总览（§3.1）。
 * ⚠️ **不新建 utils 文件**（任务书约束）→ 本文件内联一份；详情页另有一份（同一套口径）。
 */
function backToExpiryHome(){
  const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
  let idx = -1;
  for (let i = 0; i < pages.length; i++){
    if (pages[i] && pages[i].route === "pages/home/index"){ idx = i; break; }
  }
  if (idx >= 0){
    const delta = pages.length - 1 - idx;
    if (delta > 0){ wx.navigateBack({ delta: delta }); return; }
  }
  wx.reLaunch({ url: "/pages/home/index" });
}

/**
 * **回同一 id 的详情页**（F-03-AC-03 · 需求 §4.2 `P2 -->|"编辑保存/取消"|> P3`）。
 * ============================================================================
 * ⚠️ **此前编辑保存后直接 `backToExpiryHome()`** → 把详情页跳过了 →
 *   用户失去「我正在改这件」的上下文，还多绕一跳。
 *   → 栈内有**同一 id** 的详情页 → `navigateBack` 回它（页面实例保活 → 详情页 `onShow` 重算）；
 *   → 栈内没有 → `reLaunch` 直达该 id 的详情页（详情页成为栈底 → 原生返回键回首页）。
 * ⚠️ **必须核对 id**：栈里若有一个**别的**物品的详情页，回它就是回到错误的那一件。
 */
function backToDetail(id){
  const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
  for (let i = pages.length - 1; i >= 0; i--){
    const p = pages[i];
    if (p && p.route === "pages/detail/index" && p.itemId === id){
      const delta = pages.length - 1 - i;
      if (delta > 0){ wx.navigateBack({ delta: delta }); return; }
    }
  }
  wx.reLaunch({ url: "/pages/detail/index?id=" + id });
}

/**
 * **把「刚保存的物品 id」交给首页实例**（F-02-AC-25）。
 * ============================================================================
 * ⚠️ **不经全局变量**：页面栈里能直接拿到首页实例 → 写它的页面级字段。
 *   （`getApp().globalData` 是 App 级共享状态；这里只是同一次会话内的「添加页 → 首页」交接，
 *   页面实例天然是最短路径，也不动共享文件。）
 * ⚠️ **首页不在栈里**（例如从今日总览的「记物品」快捷入口直接进添加页）→ 不交接：
 *   那条路径用的是物品列表的**默认条件**（全部 / 全部状态），新物品一定看得见 → 不需要提示。
 * @returns {boolean} 是否交接成功
 */
function notifyHomeSaved(id){
  const pages = (typeof getCurrentPages === "function") ? getCurrentPages() : [];
  for (let i = pages.length - 1; i >= 0; i--){
    const p = pages[i];
    if (p && p.route === "pages/home/index"){ p.savedItemId = id; return true; }
  }
  return false;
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
    // ⚠️ **识别结果的双重失效标识（CR-006）**：
    //   `formVersion` = 表单生命周期版本（init / 连续录入重置 / 卸载时 +1）；
    //   `recogSeq` = 识别请求序号（每次发起语音 / OCR / 重试 +1）。
    //   每个识别请求发起时把两者盖进 stamp，**任何异步回调回来先验 stamp** ——
    //   旧请求的迟到结果既不回填、不弹浮层，也不覆盖新请求的状态。
    this.formVersion = 0;
    this.recogSeq = 0;
    // ⚠️ **R-001：录音监听随页面生命周期管理**（`bindRecorderListeners` / `onUnload`）：
    //   `_recBound` = 本页是否已把稳定回调注册到全局单例（每页只注册一次）；
    //   `_recAlive` = 本页回调是否仍有效（onUnload 置 false → 旧回调整体 no-op）。
    this._recAlive = true;
    this._recBound = false;
    // ⚠️ **r39 · 补 `.catch`**（UX-A-29 / 判据 D-5）：读盘失败 → 错误态 + 重试，**不许**显示空态。
    getApp().globalData.ready.then(() => this.init())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();

    // ⚠️ 本页的初始化入口是 `init()`（不是 `render()`）—— 表单重建走这里。
    return app.reloadData({ readOnly: true }).then(() => this.init())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** 使所有在飞的识别结果失效（CR-006）：表单换了一件 / 页面卸载时调用。 */
  bumpFormVersion(){
    this.formVersion = (this.formVersion || 0) + 1;
  },

  /** 发起一次识别请求时取 stamp（CR-006）；回填 / 弹浮层前必须先 `isRecogCurrent`。 */
  stampRecog(){
    this.recogSeq = (this.recogSeq || 0) + 1;
    return { seq: this.recogSeq, v: this.formVersion || 0 };
  },

  /** stamp 是否仍代表「当前表单的当前请求」（CR-006）：双重检查 ——
   *  ① seq 对上（更新的一次识别已发起，旧请求作废）；
   *  ② formVersion 对上（表单已保存清空 / 重置 / 卸载，旧结果作废）。 */
  isRecogCurrent(stamp){
    return !!stamp && stamp.seq === (this.recogSeq || 0) && stamp.v === (this.formVersion || 0);
  },

  onUnload(){
    // ⚠️ 卸载后页面实例的 setData 无效且危险（CR-006）→ 版本 +1 使所有在飞回调失效
    this.bumpFormVersion();
    // ⚠️ **R-001：录音监听随页面销毁注销** —— RecorderManager 是 App 级全局单例且
    //   **没有 offXxx API**，离开本页必须断开，否则（若目标基础库 onXxx 是累积语义）
    //   旧页面的监听会留在单例上：迟到的停止事件既写旧页面、又重复发起识别请求。三重处理：
    //   ① `_recAlive = false`：本页注册过的回调整体 no-op —— **这是无 off API 时
    //      累积语义下唯一可靠的防线**（离页不 setData 旧页面、不发起识别）；
    //   ② 共享空函数覆盖注册：覆盖语义下断开全局单例对本页闭包的引用（利于实例回收；
    //      累积语义下只是追加 no-op，无副作用）；
    //   ③ 录音进行中离页 → 主动 stop，不留后台录音（stop 触发的回调已被 ① 挡住）。
    this._recAlive = false;
    try{
      const rec = wx.getRecorderManager();
      rec.onStart(REC_NOOP); rec.onError(REC_NOOP); rec.onStop(REC_NOOP);
      if (this.data.recording) rec.stop();
    }catch(e){ /* 拿不到单例时只能依赖存活标志 */ }
  },

  onShow(){
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213 / T-project-003）：
    //   全仓已无 tab 页 → 框架不再挂载 TabBar → 那个 API 恒返回 null
    //   → 原来的「隐藏底栏」是**空操作**，直接删（页面本就无底栏）。
    // ⚠️ **失效分类对账**（F-04 入口与连续操作「表单若引用该分类则改为未选并提示重新选择」）：
    //   从别处（分类管理页 / 设置中心「清空全部数据」）删掉了本页表单引用的分类 →
    //   草稿里的 `form.cat` 成悬空引用 → 改为未选 + 提示重选，**保留合法列表出口**。
    this.reconcileCategory();
    // ⚠️ **导航栏标题跟着编辑态走**（清空成功后本页已不是编辑态 → 标题不许还写着「编辑」）。
    //   ⚠️ **只能在本页可见时设**（`wx.setNavigationBarTitle` 改的是**当前页**的标题 →
    //   在隐藏页里调会把**别的页**（比如设置中心）的标题改掉）。
    wx.setNavigationBarTitle({ title: this.data.editing ? i18n.ns("add").titleEdit : i18n.ns("add").title });
  },

  /**
   * **表单引用的分类是否仍存在**（F-04 入口与连续操作）。
   * ⚠️ 判据与 `pages/home` 的失效分类对账**同源**（`categories.some`）→ 两端不会漂。
   * ⚠️ **只在真的失效时才动表单** → 正常路径零影响（草稿、已选分类都不动）。
   * @param {Object} [f] 待判的表单（不传 = 用当前 `this.data.form`）
   * @returns {boolean} 是否发生了修正
   */
  reconcileCategory(f){
    const form = f || this.data.form || {};
    if (!form.cat) return false;
    const cats = (core.getDB() && core.getDB().categories) || [];
    if (cats.some(function(c){ return c.id === form.cat; })) return false;
    this.setData({ "form.cat": "", "err.cat": i18n.ns("add").errCatDeleted });
    return true;
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」成功后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 → **表单回到空值**、
   *   **在飞的识别回调作废**（expiry F-07「全量清空……使四模块旧详情、表单草稿、
   *   识别临时结果和迟到回调失效」/ F-07-AC-14「旧详情/草稿/回调不复活」）。
   * ⚠️ **保质期模块的「草稿」就是页面实例上的表单值**（本模块没有跨栈草稿表）→
   *   清空后本页若还留着旧表单，用户会以为「清空没生效」并把旧数据再存一遍。
   * ⚠️ **只清会话临时态，不改表单行为本身**（校验 / 保存 / 连续录入的规则一律不动）。
   */
  invalidateSessionState(){
    this.bumpFormVersion();                 // ⚠️ 在飞识别结果作废（迟到回调不回填、不弹浮层 · CR-006）
    // ⚠️ **编辑态的那条已被清掉** → 不再是编辑态（否则保存时按旧 id 改一条不存在的记录
    //   → 界面说「已保存」而库里什么都没有 = 界面说谎）。
    this.editingId = "";
    this.saving = false;
    this.multiGroup = false;
    const nf = Object.assign({}, core.blankForm());
    this.setData({
      form: nf,
      err: {},
      fromVoice: {},
      fromSource: "",
      editing: false,
      // ⚠️ **根级 mode 随新表单同步**（CR-013 口径）：分段控件必须一起回默认。
      mode: nf.mode,
      // ⚠️ 分类也重读（清空后自定义分类已被清掉 → chips 必须跟着新库走）。
      cats: this.buildCats(nf),
      suggestText: "",
      suggestVal: "",
      suggestUnit: "m",
      voiceSheet: false,
      recording: false,
      voiceResult: null,
      ocrBusy: false,
      ocrResult: null,
      calOpen: false,
      newCatOpen: false,
      newCatName: "",
      multiGroupHint: false
    });
    // ⚠️ **标题不在这里设**（本页此刻是**隐藏页** → `wx.setNavigationBarTitle` 改的是
    //   **当前页**（设置中心）的标题 → 只能等本页可见时由 `onShow` 同步）。
    this.renderSuggest();
  },

  init(){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    // ⚠️ **表单生命周期 +1（CR-006）**：编辑载入 / 重新初始化 → 之前在飞的识别结果全部作废
    this.bumpFormVersion();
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
      // ⚠️ **预填前防御校验分类仍存在（CR-010）**：分类已删 → `lastCategory` 是悬空引用，
      //   直接采用会让新物品挂上已删分类（显示「未分类」、筛选对不上）→ 按未预填处理。
      const cats = db.categories || [];
      if (db.continuousMode !== false && db.lastCategory &&
          cats.some(function(c){ return c.id === db.lastCategory; })) form.cat = db.lastCategory;
    }
    // ⚠️ **录入方式单一事实源（CR-013）**：根级 `mode` 是 `form.mode` 的镜像 ——
    //   初始化 / 手动切换 / 识别回填 / 连续录入重置**四处**都必须同步维护，
    //   否则「仅识别到名称」的回填会把 `form.mode`（默认 shelf）复制回根级 → 页面跳组。
    form.mode = mode;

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
    // ⚠️ **失效分类对账**（F-04）：编辑态载入的分类可能已被删 → 改为未选 + 提示重选。
    this.reconcileCategory(form);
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

  /** 切换录入方式（**不清空其他组的值**）。
   *  ⚠️ **根级 `mode` 与 `form.mode` 必须同写（CR-013）**：只写根级 → 识别回填结算时
   *    `mode: form.mode` 会把旧默认值复制回去（用户刚选的组被跳掉）。 */
  onTapMode(e){
    const m = e.currentTarget.dataset.mode;
    if (!m || m === this.data.mode) return;
    this.setData({ mode: m, "form.mode": m });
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
    // ⚠️ **选择处理的防御判读（CR-016）**：格子的 `disabled` 是 setData 镜像里的数据，
    //   这里再按同一口径（真实日历日 + 年 ∈ [1900,9999] + 生产 / 开封不得晚于今天）判一次 ——
    //   越界补位格（`1899-12-31` / `10000-01-01`）即使混进格子数据也**不回填、不关层**。
    if (!cal.isSelectable(iso, { allowFuture: target === "direct" })) return;
    if (target === "prod") this.setData({ "form.prod": iso, "err.prod": "", "err.shelf": "" });
    else if (target === "open") this.setData({ "form.openDate": iso, "err.open": "" });
    else this.setData({ "form.directExpiry": iso, "err.direct": "" });
    this.setData({ calOpen: false });
  },

  /**
   * 清除某一组的**日期**（CR-011：此前本函数没绑到任何 UI，日期一旦误选就无法清空）。
   * ⚠️ 同时清掉该字段的「来自语音 / 图片」标记 —— 空字段下面挂着「来自语音」是假标注。
   * ⚠️ **不动期限值**：组完整性由 `validate()` 的半组规则兜住（清了日期、留着期限 →
   *    保存时提示「已填写保质期，请同时选择生产日期」）；要整组清用 `onClearGroup`。
   */
  onClearDate(e){
    const target = e.currentTarget.dataset.target;
    if (target === "prod") this.setData({ "form.prod": "", "err.prod": "", "fromVoice.prod": false });
    else if (target === "open") this.setData({ "form.openDate": "", "err.open": "", "fromVoice.openDate": false });
    else this.setData({ "form.directExpiry": "", "err.direct": "", "fromVoice.directExpiry": false });
  },

  /**
   * 清空**整组**（CR-011：编辑多组同填的物品时，要能移除「不再适用的一组」）。
   * ⚠️ **只清本组、不碰其他组**（F2.4 零破坏）：生产组 = 生产日期 + 保质期值（单位保留默认）；
   *    开封组 = 开封日期 + 开封后期限值；直填组 = 到期日（单字段成组）。
   */
  onClearGroup(e){
    const g = e.currentTarget.dataset.group;
    if (g === "shelf"){
      this.setData({ "form.prod": "", "form.shelfVal": "", "err.prod": "", "err.shelf": "",
                     "fromVoice.prod": false, "fromVoice.shelf": false });
    } else if (g === "open"){
      this.setData({ "form.openDate": "", "form.openVal": "", "err.open": "",
                     "fromVoice.openDate": false, "fromVoice.openVal": false });
    } else if (g === "direct"){
      this.setData({ "form.directExpiry": "", "err.direct": "", "fromVoice.directExpiry": false });
    }
  },

  onCloseCal(){
    this.setData({ calOpen: false });
  },

  /**
   * 弹层**容器**的 catchtap：**只阻断冒泡、不做任何事**（CR-004）。
   * ⚠️ 此前容器写的是 `catchtap="onCloseCal"` → 内部按钮（翻月 `bindtap`）处理完后事件
   *    冒泡到容器 → 容器把日历关了（开发者工具实测：月份 9→8 的同时 `calOpen=false`）。
   *    关闭动作**只能**由三处触发：遮罩（mask 的 bindtap）、关闭按钮、选中一个有效日期。
   *    结果浮层同理 —— 核对清单里每一行都可点，点一行不能把浮层关掉。
   */
  onSheetTap(){ /* 只阻断冒泡（catchtap 本身已阻断），刻意不做任何事 */ },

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
    const rec = wx.getRecorderManager();
    // ⚠️ **监听必须先注册、再 start()**（官方示例的顺序，r37 修）——
    //   先 start 后注册在回调极快触发时序上有丢事件风险（onStart 不置位 → 录音态不显示）。
    this.bindRecorderListeners(rec);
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

  /**
   * ⚠️ **录音监听的稳定绑定（R-001 修）**：此前每次 `startRecording()` 都重新注册
   *   三个**匿名**回调且从不注销 —— `wx.getRecorderManager()` 是 **App 级全局单例**、
   *   官方**没有 offXxx 注销 API**，而 onXxx 在目标基础库 / 真机上是「覆盖」还是
   *   「累积（多播）」无法在本环境确认（审查 R-001 时官方文档获取未成功）→
   *   隔离模拟按**最保守假设（累积）**证实了旧行为会重复注册、一次停止事件触发
   *   多次识别（详见 `tests/r001-recorder-listeners.test.js`）。现按**两种语义都安全**设计：
   *   ① 回调是页面实例上的**稳定引用**（`_recHandlers`），且每个页面生命周期**只注册一次**
   *      （`_recBound` 守卫）—— 反复「开始录音」不再重复注册 → **一次停止事件至多
   *      一次识别请求**（一次录音最多一次识别，不重复付费）；
   *   ② 回调先验 `_recAlive`（onUnload 置 false）→ 旧页面的回调整体 no-op
   *      （**离页不 setData 旧页面、不发起识别**）—— 无 off API 时，这是累积语义下
   *      唯一可靠的「注销」防线；
   *   ③ 卸载时的覆盖式注销见 `onUnload`（REC_NOOP）。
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
        // ⚠️ **r33（DoD 104①）：本地没录到 → `empty`（「没听清」），不是 `error`** ——
        //   `error` 的语义是「请求或服务失败」（§5.2 F2.7.3）；
        //   压根没录到声音却说「识别失败」= **误诊**（用户会以为服务坏了，从而放弃这个通道）。
        self.reportVoice("empty", "", "", 0);
        self.showVoiceResult("empty");
      },
      onStop: function(res){
        if (!self._recAlive) return;
        self.setData({ recording: false });
        self.recognize(res);
      }
    };
    rec.onStart(this._recHandlers.onStart);
    rec.onError(this._recHandlers.onError);
    rec.onStop(this._recHandlers.onStop);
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
    // ⚠️ **识别请求 stamp（CR-006）**：asr / 抽取两级异步回来先验 `isRecogCurrent` ——
    //   期间用户已保存换了一件 / 已发起新一次识别 / 已离页 → 本请求的迟到结果整体作废。
    const stamp = this.stampRecog();
    // ⚠️ **录音时长**（§12 的 `duration_ms` = 音频时长毫秒）——
    //   `RecorderManager.onStop` 回调自带 `duration`；此前恒上报 0 = **假字段**（后台会读成「时长 0 毫秒」）。
    const duration = Number(res && res.duration) || 0;
    ai.asr(res.tempFilePath, "aac").then(function(r){
      if (!self.isRecogCurrent(stamp)) return;         // CR-006：迟到结果不回填、不弹旧浮层
      const text = r && r.text;
      // ⚠️ **r33（DoD 104①）：上游返回空文本 = `empty`（「没听清」），不是 `error`** ——
      //   上游**成功返回了**，只是没给字 → 判成「识别失败」是**误诊**（用户会以为服务坏了）。
      //   ⚠️ **r33 前**：这里判成 `error` → 与**同一页面**的 OCR 端判成 `empty` 自相矛盾。
      if (!text){
        self.reportVoice("empty", "", "", duration);
        self.showVoiceResult("empty");
        return;
      }
      self.applyVoice(text, duration, stamp);
    }).catch(function(err){
      if (!self.isRecogCurrent(stamp)) return;         // CR-006：旧请求的失败也不覆盖新状态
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
  applyVoice(text, duration, stamp){
    const self = this;
    // ⚠️ **stamp 缺省时自取（CR-006）**：直接调用（工具 / 测试驱动）视作一次新请求；
    //    语音链路传入的是「录音停止时刻」的 stamp —— asr 与抽取两跳之间发起新请求同样失效。
    const st = stamp || this.stampRecog();
    const fallback = core.parseVoiceText(text);
    // ⚠️ **r36 修正（真 bug）**：此前是「**兜底先行 → 先回填 → 再用大模型结果覆盖**」——
    //   那条路走不通：**兜底先把字段占住了**，大模型抽到的更准值**再也填不进去**
    //   （`applyVoiceToForm` 只填空字段）→ 与规格「主路径优先、兜底补空」**正好相反**。
    //   → 改为「**等抽取结算 → 合并 → 一次性回填**」。
    // ⚠️ **一次尝试只回填一次、只上报 1 次** —— 此前回填与上报各发生两次
    //   （兜底一次、合并一次）→ 后台会看到**两条 result 不同的 voice_result**，
    //   且第二条的 `filled` 只数「第二次新填的」→ 计数偏小（r36 修正）。
    // ⚠️ **stamp 贯穿到结算（CR-006）**：抽取这一跳同样可能迟到 —— 结算前再验一次；
    //   已作废的结果**不回填、不弹浮层、不上报**（它的字段从未到达用户，报 filled = 谎报）。
    const settle = function(parsed){
      if (!self.isRecogCurrent(st)) return;
      const before = self.data.form;
      const form = Object.assign({}, before);
      const filled = core.applyVoiceToForm(form, parsed);
      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**
      const result = core.classifyVoiceResult(parsed, filled, !!text);
      // ⚠️ **r33：上报走同一个出口**（`reportVoice`）→
      //   「每次尝试恰好上报 1 次」这条不变量**只有一处实现**（新增路径时不可能漏报或多报）。
      self.reportVoice(result, "", text, duration, filled.length);
      // ⚠️ **根级 `mode` 必须随回填同步**（F2.7.8③ / DoD 74③）——
      //   `applyVoiceToForm` 更新的是 `form.mode`，而 WXML 分段控件渲染的是**根级** `mode`
      //   → 不同步 = 识别到开封/直填组但分段不动、字段不渲染（规格违反，r37 修）。
      // ⚠️ **结构化核对清单（CR-012 · F2.7.8 ⑥）**：浮层不得只给「听到：…」——
      //   每个字段「理解成什么 / 实际填了什么 / 没填的原因 / 填到了哪一组」都要能核对、能点去改。
      const review = self.buildRecogReview(parsed, filled, before, form);
      self.setData({
        form: form,
        mode: form.mode,
        fromVoice: form.fromVoice || {},
        fromSource: "voice",
        voiceResult: { kind: result, n: filled.length, compound: !!(parsed.compoundShelf || parsed.compoundOpen),
                       text: text || "",
                       rows: review.rows, groupKey: review.groupKey, groupLabel: review.groupLabel,
                       groupChanged: review.groupChanged }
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
    // ⚠️ **识别请求 stamp（CR-006）**：压缩 → 读文件 → ocr → 抽取四级异步全部验 stamp ——
    //   期间保存换件 / 新识别 / 离页 → 迟到的 `ocrBusy` / 浮层 / 回填全部作废。
    const stamp = this.stampRecog();
    this.setData({ ocrBusy: true });
    wx.compressImage({
      src: path,
      quality: 80,
      success: function(c){
        self.readAndRecognize((c && c.compressedFilePath) ? c.compressedFilePath : path, stamp);
      },
      fail: function(){
        // ⚠️ **压缩失败 ≠ 识别失败** → 用原图再试一次（别让用户白拍一张）
        self.readAndRecognize(path, stamp);
      }
    });
  },

  /** 读文件 → base64 → 调识别 → 解析回填。 */
  readAndRecognize(path, stamp){
    const self = this;
    wx.getFileSystemManager().readFile({
      filePath: path,
      success: function(data){
        const b64 = wx.arrayBufferToBase64(data.data);
        ai.ocr(b64, "image/jpeg").then(function(r){
          if (!self.isRecogCurrent(stamp)) return;     // CR-006：迟到结果不动新状态
          self.setData({ ocrBusy: false });
          // ⚠️ **r33（DoD 104①⑤）：返回空文本 = 「没识别出文字」= `empty`，
          //   且**必须上报**（此前**既不报埋点也不分类** → `empty` 是死枚举）。
          if (!r || !r.text){
            self.reportOcr("empty", "", "", 0);
            self.showOcrResult("empty");
            return;
          }
          self.applyOcr(r.text, stamp);
        }).catch(function(err){
          if (!self.isRecogCurrent(stamp)) return;     // CR-006：旧请求的失败不覆盖新状态
          self.setData({ ocrBusy: false });
          // ⚠️ **r33（DoD 104③④）：失败必须按原因给因**（同语音通道）。
          const kind = core.classifyAiError(err && err.message);
          self.reportOcr("error", kind, "", 0);
          self.showOcrResult("error", kind);
        });
      },
      fail: function(){
        if (!self.isRecogCurrent(stamp)) return;       // CR-006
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
  applyOcr(text, stamp){
    const self = this;
    // ⚠️ **stamp 缺省时自取（CR-006）**：与 `applyVoice` 同一规则（直接调用 = 一次新请求）。
    const st = stamp || this.stampRecog();
    const fallback = core.parseVoiceText(text);
    // ⚠️ **r36**：与语音**同一套抽取器、同一套时机**（§5.2 F2.8.3）——
    //   **结算后一次性回填**（主路径优先、兜底补空）、**一次尝试只上报 1 次**。
    // ⚠️ **stamp 贯穿到结算（CR-006）**：与语音同一规则 —— 已作废的结果不回填、不弹、不报。
    const settle = function(parsed){
      if (!self.isRecogCurrent(st)) return;
      const before = self.data.form;
      const form = Object.assign({}, before);
      const filled = core.applyVoiceToForm(form, parsed);
      // ⚠️ **五类判定**（r36）：与语音同一口径
      const result = core.classifyVoiceResult(parsed, filled, !!text);
      // ⚠️ **只报长度与枚举，绝不报识别文本、绝不报图片**（§12 白名单）
      //   ⚠️ **r33：走同一个出口**（`reportOcr`）→ 「每次尝试恰好上报 1 次」只有一处实现。
      self.reportOcr(result, "", text, filled.length);
      // ⚠️ **同语音：根级 `mode` 必须随回填同步**（F2.7.8③ / DoD 74③，两通道同一口径）。
      // ⚠️ **结构化核对清单（CR-012）**：与语音**同一个构造器**（两通道一致）。
      const review = self.buildRecogReview(parsed, filled, before, form);
      self.setData({
        form: form,
        mode: form.mode,
        fromVoice: form.fromVoice || {},
        fromSource: "ocr",
        ocrResult: { kind: result, n: filled.length, compound: !!(parsed.compoundShelf || parsed.compoundOpen),
                     text: text || "",
                     rows: review.rows, groupKey: review.groupKey, groupLabel: review.groupLabel,
                     groupChanged: review.groupChanged }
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
   * ⚠️ **AS-1 方案 A（D-213）· 设置页不再是 tab 页** → 改用 `navigateTo`。
   *   ⚠️ **来源页实例保活**（这是方案 A 的核心收益）：跳过去再返回，**本表单的内容仍在**。
   * ⚠️ **只对「配置类失败」给这个入口**（`no_key` / `auth`）——
   *   网络不通、限流、上游异常去设置页**解决不了**，给个没用的按钮只会让用户白点一次。
   */
  onGoAiSetting(){
    wx.navigateTo({ url: "/pages/settings/index?focus=common" });
  },

  /* ---------------- 识别结果的结构化核对（CR-012 · PRD §5.2 F2.7.8 ⑥） ---------------- */

  /**
   * 把「抽取结果 + 实际回填」整理成**可核对、可定位**的清单（语音 / OCR **共用**）。
   * ⚠️ **原文只证明「听到了什么」，证明不了「理解成了什么」**（F2.7.8 ⑥）→ 每个字段一行：
   *    ① 理解成什么（`got`）；② 表单现值（`val`，= 实际回填值或原有值）；
   *    ③ 状态与原因（`status` / `reason`）：`filled` 已填入 / `kept` 抽到了但表单已有值未覆盖 /
   *       `compound` 组合期限整组留空 / `none` 未识别到；④ 属于哪一组（`group`，点行可定位）。
   * ⚠️ **分类不在清单里**（F2.7.8 ④：语音不碰分类，连建议都不给 —— 不恢复已取消的能力）。
   * ⚠️ 判据**只用**回填函数产出的 `filled` 与抽取结果本身，不另写第二套「填了没」的推断。
   * @returns {{rows:Array, groupKey:string, groupLabel:string, groupChanged:boolean}}
   */
  buildRecogReview(parsed, filled, before, after){
    const L = this.data.L || i18n.ns("add");
    const U = i18n.ns("unit");
    const p = parsed || {};
    const b = before || {};
    const a = after || {};
    const dur = function(v, u){ return v ? fmt.shelfText(v, u, U) : ""; };
    const defs = [
      { key: "name",         label: L.nameLabel,      group: "",       got: p.name,     val: a.name },
      { key: "prod",         label: L.prodLabel,      group: "shelf",  got: p.prod,     val: a.prod },
      { key: "shelf",        label: L.shelfLabel,     group: "shelf",  got: dur(p.shelfVal, p.shelfUnit),
        val: dur(a.shelfVal, a.shelfUnit), compound: !!p.compoundShelf },
      { key: "openDate",     label: L.openLabel,      group: "open",   got: p.openDate, val: a.openDate },
      { key: "openVal",      label: L.openShelfLabel, group: "open",   got: dur(p.openVal, p.openUnit),
        val: dur(a.openVal, a.openUnit), compound: !!p.compoundOpen },
      { key: "directExpiry", label: L.directLabel,    group: "direct", got: p.direct,   val: a.directExpiry }
    ];
    const done = filled || [];
    const rows = defs.map(function(d){
      const got = d.got ? String(d.got) : "";
      const val = d.val ? String(d.val) : "";
      let status, reason;
      if (done.indexOf(d.key) >= 0){ status = "filled"; reason = L.reviewFilled; }
      else if (got){ status = "kept"; reason = i18n.fmt(L.reviewKept, { v: got }); }
      else if (d.compound){ status = "compound"; reason = L.reviewCompound; }
      else { status = "none"; reason = L.reviewNotFound; }
      return { key: d.key, label: d.label, group: d.group, got: got, val: val, status: status, reason: reason };
    });
    const mode = a.mode || b.mode || "shelf";
    return {
      rows: rows,
      groupKey: mode,
      groupLabel: this.modeLabel(mode),
      groupChanged: !!(b.mode && a.mode && b.mode !== a.mode)
    };
  },

  /** 录入方式 → 分段控件上的那个词（核对清单「填到哪一组」用，与分段控件逐字同源）。 */
  modeLabel(mode){
    const L = this.data.L || i18n.ns("add");
    return mode === "open" ? L.modeOpen : (mode === "direct" ? L.modeDirect : L.modeShelf);
  },

  /**
   * 点核对清单的一行 → 关浮层（照常给「请核对后再保存」反馈）→ **定位到表单里的那个字段**（CR-012）：
   *   切到该字段所在的组；日期字段直接把日历打开到它上面（「看到了错值却只能退出重录」= 没得改）。
   */
  onReviewRowTap(e){
    const ds = (e && e.currentTarget && e.currentTarget.dataset) || {};
    if (ds.src === "ocr") this.onCloseOcrResult(); else this.onCloseVoiceResult();
    this.locateField(ds.key, ds.group);
  },

  /** 把界面带到某个字段：切组 + （日期字段）开日历。名称 / 期限输入框切组后就在眼前，不再多做。 */
  locateField(key, group){
    if (group && group !== this.data.mode) this.setData({ mode: group, "form.mode": group });
    const target = key === "prod" ? "prod" : (key === "openDate" ? "open" : (key === "directExpiry" ? "direct" : ""));
    if (target) this.onOpenCal({ currentTarget: { dataset: { target: target } } });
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
    if (this._creatingCategory) return;
    const L = i18n.ns("category");
    const name = (this.data.newCatName || "").trim();
    if (!name) { wx.showToast({ title: L.nameEmpty, icon: "none" }); return; }
    if (name.length > 10) { wx.showToast({ title: L.nameTooLong, icon: "none" }); return; }
    const self = this;
    const id = "c_" + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    this._creatingCategory = true;
    return storage.commit(function(){
      const d = core.getDB();
      if (d.categories.some(function(c){ return c.name === name; })){
        wx.showToast({ title: L.nameDup, icon: "none" }); return false;
      }
      d.categories = d.categories.concat([{ id: id, name: name, def: false, order: d.categories.length + 1 }]);
      return storage.save(d);
    }, function(){ return i18n.fmt(L.created, { name: name }); })
      .then(function(ok){
        self._creatingCategory = false;
        if (!ok) return false;
        self.setData({ "form.cat": id, newCatOpen: false, newCatName: "" });
        self.setData({ cats: self.buildCats() });
        track.track("category_create", { name_len: name.length });
        return true;
      });
  },

  /* ---------------- 校验与保存 ---------------- */

  /** 校验（§6.4）：分类 → 名称 → 三组合法性 → 组内数值范围。 */
  validate(){
    const f = this.data.form;
    const L = i18n.ns("add");
    const err = {};
    const todayISO = core.toISO(core.today());
    const db = core.getDB();

    // ⚠️ **分类必须真实存在（CR-010）**：只判非空会放行悬空引用（分类已删、旧缓存残留）——
    //   保存后物品显示「未分类」且分类筛选对不上。已删分类**不得静默重建** → 拦下让用户重选
    //   （chips 本来就只渲染现存分类，提示「请选择」与用户所见一致）。
    //   （防御：DB 未就绪 / 缺 categories 键时按「无分类可选」处理，不抛异常。）
    const cats = (db && db.categories) || [];
    if (!f.cat || !cats.some(function(c){ return c.id === f.cat; })) err.cat = L.errCat;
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
    // ⚠️ **「该日期不存在」优先于一切（CR-003）**：不存在的日历日做字符串比较会得出
    //   任意结论（「2026-02-30」滚成 3 月 2 日才参与计算）→ 先判存在，再判未来 / 半组。
    //   判据复用共享层唯一一份严格判读 `core.validDirectExpiry`（真实日历日 + 年 ∈ [1900,9999]）；
    //   生产 / 开封的「≤ 今天」是各自的另一条规则，紧随其后判定（§6.4「日期输入合法性」）。
    if (f.prod && !core.validDirectExpiry(f.prod)) err.prod = L.errProdInvalid;
    else if (f.prod && f.prod > todayISO) err.prod = L.errProdFuture;
    else if (f.prod && !shelfHasVal) err.shelf = L.errShelfHalf;
    else if (!f.prod && shelfHasVal) err.prod = L.errShelfHalf2;
    if (shelfRaw){
      const n = Number(f.shelfVal);
      if (!Number.isInteger(n)) err.shelf = L.errShelfInt;
      else if (n <= 0) err.shelf = L.errShelfRangeLow;
      else if (n > 9999) err.shelf = L.errShelfRange;
    }

    // —— 开封组：开封日期 + 开封后期限（**同生共死**；错误挂自己的行，不复用保质期的错误键）——
    // ⚠️ 同生产组：先「该日期不存在」（CR-003），再「未来」、半组。
    if (f.openDate && !core.validDirectExpiry(f.openDate)) err.open = L.errOpenInvalid;
    else if (f.openDate && f.openDate > todayISO) err.open = L.errOpenFuture;
    else if (f.openDate && !openHasVal) err.open = L.errOpenHalf;
    else if (!f.openDate && openHasVal) err.open = L.errOpenHalf2;
    if (openRaw){
      const n = Number(f.openVal);
      if (!Number.isInteger(n)) err.open = L.errOpenInt;
      else if (n <= 0) err.open = L.errOpenRangeLow;
      else if (n > 9999) err.open = L.errOpenRange;
    }

    // —— 直填到期日：**唯一允许未来的日期字段**（§6.1.6），但仍须是**真实存在的日历日**（CR-003）——
    //    §6.4 原注「v1.0 不可达」的前提（值只来自有界自绘日历）已被**识别回填路径**打破：
    //    大模型给 `directDate: "2026-02-30"` 会被 `normalizeExtracted` 拒成空串，但
    //    导入 / 旧数据 / 损坏副本的脏值仍可到保存入口 → 就地提示「该日期不存在」，不静默清组。
    //    （非法直填**不得**再落成「未填」——那会让用户以为填过到期日，实际两组皆空。）

    // ⚠️ **直填「该日期不存在」就地上报（CR-003）**：填了直填但日历日不存在 →
    //    行内提示（err.direct），优先于组级「至少填一组」。
    if (f.directExpiry && !core.validDirectExpiry(f.directExpiry)) err.direct = L.errDirectInvalid;

    // —— 三组至少一组完整（§6.4③）——
    // ⚠️ 原型口径：**只有「一个组都没成、且没有别的错误」时**才提示「至少填一组」
    //    （`!hasShelfGroup && !hasOpenGroup && !hasDirect && !errs.prod && !errs.shelf && !errs.open`）——
    //    否则会出现「明明填了一组，却提示至少填一组」的**假报错**。
    //    CR-003 起 `err.direct` 同样计入「有别的错误」（直填填了但非法 → 只报那一条，不叠组级提示）。
    const shelfGroup = !!f.prod && shelfHasVal;
    const openGroup = !!f.openDate && openHasVal;
    const directOk = !!core.validDirectExpiry(f.directExpiry);
    if (!shelfGroup && !openGroup && !directOk &&
        !err.prod && !err.shelf && !err.open && !err.direct){
      err.form = L.errAllEmpty;
    }
    this.setData({ err: err });
    // ⚠️ **把错误对象留在实例上**—— `onSave()` 要靠它判断「是哪个字段没过」→ `fail_field`。
    //   （不读 `this.data.err`：那是 `setData` 的镜像，依赖平台时序；这里要确定性。）
    this.lastErr = err;
    return Object.keys(err).length === 0;
  },

  /**
   * 错误 → 该切到哪一组（CR-011）。返回 "shelf" / "open" / "direct" / ""（空 = 不切）。
   * ⚠️ 规则：当前显示的组自己有错 → 留在原地；否则按 生产 → 开封 → 直填 的顺序取**第一个有错的组**。
   *    分类 / 名称 / 组级「至少填一组」在三组之外常显 → 不触发切换。
   */
  locateErrorGroup(err){
    const groupOf = { prod: "shelf", shelf: "shelf", open: "open", direct: "direct" };
    const bad = {};
    for (const k in err){ if (err[k] && groupOf[k]) bad[groupOf[k]] = true; }
    const cur = this.data.mode;
    if (bad[cur]) return cur;
    for (const g of ["shelf", "open", "direct"]){ if (bad[g]) return g; }
    return "";
  },

  /** 保存（**success 才提示、才跳页**；失败保留表单）。
   *  ⚠️ **重入保护（CR-005）**：底部主按钮与顶部保存共用本入口 —— 写盘回调完成前
   *    的重复点击会**各建一个 id、新增两件**。进入时同步置位，成功 / 失败 / 校验失败 /
   *    异常**全路径**可靠释放（`.then(release, release)` + 同步段 try/catch）；
   *    队列（CR-002）管的是写序，**代替不了**重复提交防护。 */
  onSave(){
    if (this.saving) return;               // 进行中：丢弃重复提交（底部 / 顶部共用）
    this.saving = true;
    const self = this;
    const release = function(){ self.saving = false; };
    const L = i18n.ns("add");
    // ⚠️ **校验失败也要上报 `add_fail`**（§12：`add_fail` = 「保存失败」，
    //   `fail_field` = 出错字段，枚举 `cat`/`name`/`prod`/`shelf`/`open`/`form`）——
    //   此前小程序端**只在写盘失败时报**（恒为 "form"）→ 枚举里 5 个取值全是**死值**，
    //   后台按字段分桶分析不出「用户反复填错哪个字段」。原型侧一直有这条 → 两端对齐。
    if (!this.validate()){
      release();
      const errKeys = Object.keys(this.lastErr || {});
      const first = errKeys[0] || "form";
      const ff = ["cat", "name", "prod", "shelf", "open"].indexOf(first) >= 0 ? first : "form";
      track.track("add_fail", { fail_field: ff });
      // ⚠️ **提交失败才给总提示**（D-211「缺项帮助文案」· PRD §5.2 F2.5）：
      //   行内错误已经指出是哪一项，这里再给一条**中性**的总提示，
      //   **不得**写「保存键禁用原因」这类实现术语（用户看不懂、也不是他的问题）。
      //   ⚠️ **一次动作一条 toast**（DoD 76）→ 写盘失败那条是另一条路径，不在此处叠加。
      wx.showToast({ title: L.saveIncomplete, icon: "none" });
      // ⚠️ **把用户带到第一个出错的组（CR-011）**：三组只渲染当前一组，别的组的错误
      //   藏在没显示的分组里 → 用户只看到保存按钮没反应、找不到哪里错了。
      //   当前组自己有错 → 留在原地（错误就在眼前）；否则切到**第一个有错的隐藏组**。
      //   ⚠️ **不以忽略隐藏组校验来掩盖**：半组照样拦，只是让它可见、可清、可改。
      const g = this.locateErrorGroup(this.lastErr || {});
      if (g && g !== this.data.mode) this.setData({ mode: g, "form.mode": g });
      return;
    }
    try{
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
      //   （CR-003 起校验层已拦非法日期 → 这层是**纵深防御**：导入 / 旧数据路径不经表单校验。）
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
          // ⚠️ **BUG-QA2-1（2026-11-15）**：本分支此前**先于** `notifyHomeSaved()` 提前 `return`
          //   → 连续录入（默认开）保存后，首页永远收不到「刚保存的物品 id」
          //   → 新物品不匹配当前筛选时，用户点「完成」回首页**看不到任何提示**（静默消失 · F-02-AC-25）。
          //   → 现在**保存成功即交接**：首页实例拿到 id 后，等用户点「完成」回首页时
          //   首页 `onShow → render()` 会算出 `savedNotice`（不匹配才提示；匹配就不提示）。
          notifyHomeSaved(item.id);
          wx.showToast({ title: i18n.t("toast.savedContinue"), icon: "none" });
          // ⚠️ **换了一件（CR-006）**：表单生命周期 +1 → 在飞的识别结果对下一件失效
          self2.bumpFormVersion();
          const nf = Object.assign({}, core.blankForm());
          nf.cat = item.cat;
          // ⚠️ **根级 mode 随新表单同步（CR-013）**：blankForm 的 mode 是 shelf →
          //    分段控件必须一起回默认，否则「上一件停在直填、下一件还显示直填」。
          self2.setData({
            form: nf, err: {}, fromVoice: {}, mode: nf.mode,
            cats: self2.buildCats(nf)
          });
          self2.renderSuggest();
          return;
        }
        // ⚠️ **编辑保存 → 回同一 id 的详情页**（F-03-AC-03 · 需求 §4.2）：
        //   此前一律回首页 → **把详情页跳过了** → 用户失去「我正在改这件」的上下文。
        //   详情页再返回时，才回到原来源（首页筛选 / 提醒中心）。
        if (editing){
          wx.showToast({ title: i18n.t("add.saveDoneEdit"), icon: "none" });
          backToDetail(item.id);
          return;
        }
        // ⚠️ **新建保存 → 回物品列表并保留原筛选**（F-02-AC-25）：
        //   先把 id 交给首页 → 若新物品**不匹配当前筛选**，首页会给「查看刚保存的物品」出口
        //   （不许静默消失）；原筛选保持不动。
        notifyHomeSaved(item.id);
        wx.showToast({ title: i18n.t("toast.saved"), icon: "none" });
        // ⚠️ **AS-1 方案 A**：不再用「切 tab」的 API → 「栈内有首页则 `navigateBack`，否则 `reLaunch`」。
        backToExpiryHome();
      })
      // ⚠️ **CR-005：所有出口都释放重入锁**——成功 / 写盘失败 / then 内异常，
      //    `.then(release, release)` 保证链条末端必达；同步段异常走下面的 catch。
      .then(release, release);
    }catch(e){
      release();
      throw e;
    }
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
    // ⚠️ **AS-1 方案 A**：不再用「切 tab」的 API → 「栈内有首页则 `navigateBack`，否则 `reLaunch`」。
    backToExpiryHome();
  }
});
