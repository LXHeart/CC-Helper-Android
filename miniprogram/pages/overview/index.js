/**
 * P36 今日总览（project prd §5.9 F9 · D-191~D-198 · T-project-003）
 * ============================================================================
 * **这是「项目外壳层」的聚合视图**（不是某个工具的页面）：
 *   - 它是**冷启动固定第一页**（`app.json` 的 `pages[0]`）→ 栈底 → **无左上角页面返回**；
 *   - 它**不上报 `home_view`**，也**不新增任何埋点事件**（F9.6 · D-065）；
 *   - 它**不提供「设为默认」**（D-187：功能已整体删除）。
 *
 * ⚠ **四块概览的口径必须与 F9.3 逐条一致**（一次渲染只捕获**一个**本地日期 D）：
 *   ① 物品：已过期 / 即将到期 走**全局口径**的统计（不受模块筛选影响）；
 *      管理中 = `handledAt` 为空的物品**总数**（含时间充足与**日期无效**）。
 *   ② 今日记账：按账目的**业务日期 `date`** 归今天 → `ledger.daySummary()`（**整数分**累加）。
 *   ③ 待办：未完成且 `dueISO = D`（今日到期）/ `dueISO < D`（已逾期）（独立存储 key · 四态）。
 *   ④ 瘦了么：按**称重业务 `date`**、同日 `createdAt` 排序 → 今日最后一条，否则历史最后一条。
 *
 * ⚠ **失败不伪装为 0**（F9.5）：单卡读盘失败 → 该卡显示**失败态**，
 *   **数字一律不显示**（显示 0 = 谎报「你今天什么都没有」）；其余卡照常可用。
 *
 * ⚠ **撤除项**（D-193 / D-198）：评分卡与评分环、即将过期明细、7 日条、本月收支、
 *   全部物品出口、底栏引入与 `syncTabBar` —— **本页不再有这些**。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledgerUtil = require("../../utils/ledger.js");
const todoUtil = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");
const weightUtil = require("../../utils/weight.js");
const kitUtil = require("../../utils/kit.js");

/**
 * **五个模块入口的顺序**（project prd §4.4.1）。
 * ⚠️ **顺序是规格的一部分**（保质期 / 记账 / 待办 / 瘦了么 / 百宝箱）→ 写死成常量，不靠对象键序。
 */
const MODULE_IDS = ["expiry", "ledger", "todo", "weight", "kit"];

/**
 * **四个直接新增动作的落点**（project prd §5.9 F9.7）。
 * ⚠️ **一次点击直接到新增表单**（不先经过模块首页 / 列表 / 语音页，也不自动建记录）。
 * ⚠️ `route` 是**既有页面路由**，本页不新增任何业务页。
 */
const QUICK_TARGETS = {
  add: "/pages/add/index",
  ledger: "/pages/ledger/add",
  todo: "/pages/todo/add",
  weight: "/pages/weight/add"
};

/**
 * **图标位图的「文件名主干」**（不含目录与扩展名）→ 运行时拼成 `/assets/icons/<主干>.png`。
 * ⚠️ **为什么不写完整路径**：闸门「WXML 引用的每个图标路径都必须存在」只认**字面量**路径；
 *   带插值的路径（`src="{{item.icon}}"`）查不到文件 → 会被误判成「图标不存在」
 *   → 所以**主干**存在这里，路径在运行时拼（与原工具箱页〔D-186 已退役〕同一套做法）。
 * ⚠️ `plus.png` / `check.png` 是**白字**（烤在深底上的）→ 深底用；本页底色浅 → **不可用**。
 */
const ICON_FILES = {
  box: "box",
  expiry: "tool-expiry",
  ledger: "tool-ledger",
  todo: "tool-todo",
  weight: "tool-weight",
  kit: "tool-kit"
};

/** 图标主干 → 绝对路径（相对**小程序根**）。 */
function iconPath(file){
  return "/assets/icons/" + file + ".png";
}

/**
 * **四个直接新增动作的图标**（复用既有静态资源，**不新建位图**）。
 */
const QUICK_ICONS = {
  add: ICON_FILES.box,
  ledger: ICON_FILES.ledger,
  todo: ICON_FILES.todo,
  weight: ICON_FILES.weight
};

/**
 * **五个模块的图标位图**（**复用既有静态资源**，不新建位图）。
 * ⚠️ 这五个 `tool-*.png` 原先是**原工具箱页**（P7 · D-186 已退役）的图标 → **由本页接管**
 *   （任务书第 2 条：「该页的身份色表……如抽屉需要则迁入总览页」）。
 */
const MODULE_ICONS = {
  expiry: ICON_FILES.expiry,
  ledger: ICON_FILES.ledger,
  todo: ICON_FILES.todo,
  weight: ICON_FILES.weight,
  kit: ICON_FILES.kit
};

/**
 * **四个「查看模块」按钮的落点**（project prd §5.9 F9.4）。
 * ⚠️ **都是 `navigateTo`**（AS-1 方案 A：全仓已无 tab 页 → 总览保活在栈底，返回后 `onShow` 刷新）。
 */
const VIEW_TARGETS = {
  items: "/pages/home/index",
  ledger: "/pages/ledger/index",
  todo: "/pages/todo/index",
  weight: "/pages/weight/index"
};

Page({
  data: {
    /** ⚠️ **加载态 ≠ 空态**（§14.5 / DoD 47）：读盘未就绪时只显示加载态。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5）：读盘失败**必须**显示独立错误态，
     *   **不许**落进任何空态分支（说「还没有」= 谎报 = 用户以为是自己没记过）。
     */
    loadError: false,
    maintenance: false,
    maintenanceBusy: false,
    maintenanceText: "",
    R: {},
    /** i18n 文案（`overview` 命名空间）。 */
    L: {},

    /* —— ① 页头 —— */
    /** 页头日期行（本次渲染捕获的**唯一**本地日期 D）。 */
    dateText: "",

    /* —— ② 独立四快捷 —— */
    quick: [],

    /* —— ③ 四模块概览 —— */
    /* 物品概况（整宽） */
    itemError: false,
    itemExpired: 0,
    itemExpiring: 0,
    itemActive: 0,
    /** 补充说明（空 = 不显示）。 */
    itemHint: "",
    /* 今日记账（整宽） */
    ledgerError: false,
    ledgerExpense: "",
    ledgerIncome: "",
    ledgerCountText: "",
    ledgerHint: "",
    /* 待办（紧凑） */
    todoError: false,
    todoDue: 0,
    todoOverdue: 0,
    /** 已逾期的**已格式化**文案（`已逾期 N 项` · 字典里的 `{n}` 不会被 WXML 替换）。 */
    todoOverdueText: "",
    /** 补充说明（空 = 不显示）。 */
    todoHint: "",
    /* 瘦了么（紧凑） */
    weightError: false,
    weightLabel: "",
    weightValue: "",
    weightUnit: "",
    weightDate: "",
    weightDeltaText: "",
    weightHint: "",

    /* —— ④ 左侧五模块抽屉（F9.8）—— */
    /** 抽屉是否打开。 */
    drawerOpen: false,
    /** 五行模块入口。 */
    modules: []
  },

  onLoad(){
    this.setData({ L: i18n.ns("overview") });
    // ⚠️ **待办走独立 storage key**（`todo-store.js`）→ 异步读盘 → 结果落在这里。
    // ⚠️ **默认必须是空数组**（不是 undefined）→ 聚合函数拿到 undefined 会抛。
    this.todoTasks = [];
    // ⚠️ **待办的读盘状态**（四态）——「读不出来」与「没有待办」是**两件事**。
    this.todoState = todoStore.READ_EMPTY;
  },

  onShow(){
    fmt.setNavTitle("overview.title");
    // ⚠️ **每次进入都重新渲染**（F9.3）：从模块返回 / 记录变更后，下一次渲染重新读取。
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(res){
      // ⚠️ **源头兜底（app.js 的 catch）会兑现一个「空库 + loadError」** →
      //   那不是「没有数据」，是**读不出来** → 显示错误态（**不许**显示空态 = 谎报）。
      if (self.renderMaintenance()) return;
      if (res && res.loadError){
        self.setData({ loading: false, loadError: true });
        return;
      }
      return self.loadTodo().then(function(){ self.render(); });
    }).catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  /**
   * **读待办**（独立 storage key · `todo-store.js`）。
   * ⚠️ **必须用 `loadState()`**：`load()` 把「读不出来」也返回成 `[]`（四态塌成两态）
   *   → 总览页会显示「今日无到期」= **界面说谎**。
   * ⚠️ **判「读不出来」只能用 `isReadError()`**（`READ_EMPTY` 不算错 —— 新设备首访是正常态）。
   */
  loadTodo(){
    const self = this;
    return todoStore.loadState().then(function(res){
      self.todoTasks = (res && res.state === todoStore.READ_OK && Array.isArray(res.tasks)) ? res.tasks : [];
      self.todoState = (res && res.state) ? res.state : todoStore.READ_EMPTY;
      return res;
    }).catch(function(){
      // ⚠️ **兜底也是「读不出来」而不是「没有」**（与存储层同哲学）。
      self.todoTasks = [];
      self.todoState = todoStore.READ_CORRUPTED;
    });
  },

  /** ⚠️ **重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();
    return app.reloadData({ readOnly: true }).then(function(res){
      if (self.renderMaintenance()) return;
      if (res && res.loadError){
        self.setData({ loading: false, loadError: true });
        return;
      }
      return self.loadTodo().then(function(){ self.render(); });
    }).catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  renderMaintenance(){
    const state = storage.getMaintenanceState(), R = i18n.ns("settings");
    const busy = state.blocked && state.status !== "recoveryRequired" && state.status !== "outcomeUnknown";
    this.setData({ maintenance: state.blocked, maintenanceBusy: busy, R: R,
      maintenanceText: state.status === "outcomeUnknown" ? R.clearOutcomeUnknown : (busy ? R.clearWorking : R.clearRecoveryHint) });
    if (state.blocked) this.setData({ loading: false });
    return state.blocked;
  },

  onRecoverClear(){
    if (this.data.maintenanceBusy) return;
    const work = storage.recoverPendingClear();
    this.renderMaintenance();
    return work.then(() => this.onRetry());
  },

  /* ---------------- 渲染 ---------------- */

  render(){
    if (this.renderMaintenance()) return;
    const L = i18n.ns("overview");
    // ⚠️ **本次渲染捕获的唯一本地日期 D**（F9.3）→ 页头与四张概览**用同一个 D**。
    const today = core.today();
    const todayISO = core.toISO(today);

    const set = {
      loading: false,
      loadError: false,
      dateText: i18n.fmt(L.dateLine, {
        m: today.getMonth() + 1,
        d: today.getDate(),
        w: this.weekdayText(today)
      }),
      quick: this.quickRows(L),
      modules: this.moduleRows(L)
    };

    // —— ③ 四张概览卡（**逐卡独立失败**：一张坏了不影响其余三张）——
    const items = this.itemCard(L);
    const ledgerRow = this.ledgerCard(L, todayISO);
    const todoRow = this.todoCard(L, todayISO);
    const weight = this.weightCard(L, todayISO);

    this.setData(Object.assign(set, items, ledgerRow, todoRow, weight));
  },

  /**
   * **星期几**（设备本地日历日 · F9.3「不用 UTC 字符串前 10 位代替本地日期」）。
   */
  weekdayText(d){
    const names = i18n.ns("overview").weekNames;
    return (names && names[d.getDay()]) ? names[d.getDay()] : "";
  },

  /**
   * **独立四快捷**（D-195 · F9.7）。
   * ⚠️ **四格都是真入口**（各自进既有新增页）→ 不存在「仅小程序端」提示。
   */
  quickRows(L){
    return [
      { id: "add", title: L.quickAdd, icon: iconPath(QUICK_ICONS.add) },
      { id: "ledger", title: L.quickLedger, icon: iconPath(QUICK_ICONS.ledger) },
      { id: "todo", title: L.quickTodo, icon: iconPath(QUICK_ICONS.todo) },
      { id: "weight", title: L.quickWeight, icon: iconPath(QUICK_ICONS.weight) }
    ];
  },

  /**
   * **左侧五模块抽屉的行**（F9.8 · §4.4.1）。
   * ⚠️ **注册来源**：expiry / ledger / todo = `core.TOOLS`；weight = `weight.WT_TOOL`；kit = `kit.TOOL`
   *   → **id / 路由 / 顺序来自注册表**（注册表是「有哪些模块」的真相源）；
   * ⚠️ **展示文案走 i18n**（页面层零中文 · A5）：名称取注册表（瘦了么 / 百宝箱不在 `core.TOOLS`，
   *   名称取各自命名空间的 `title`），副标题一律取本命名空间。
   */
  moduleRows(L){
    const WL = i18n.ns("weight");
    const KL = i18n.ns("kit");
    const reg = {
      expiry: core.findTool("expiry"),
      ledger: core.findTool("ledger"),
      todo: core.findTool("todo"),
      weight: weightUtil.WT_TOOL,
      kit: kitUtil.TOOL
    };
    const names = {
      expiry: (reg.expiry && reg.expiry.name) || L.quickTitle,
      ledger: (reg.ledger && reg.ledger.name) || L.quickTitle,
      todo: (reg.todo && reg.todo.name) || L.quickTitle,
      weight: WL.title,
      kit: KL.title
    };
    const descs = {
      expiry: L.modDescExpiry,
      ledger: L.modDescLedger,
      todo: L.modDescTodo,
      weight: L.modDescWeight,
      kit: L.modDescKit
    };
    const rows = [];
    for (let i = 0; i < MODULE_IDS.length; i++){
      const id = MODULE_IDS[i];
      const t = reg[id];
      // ⚠️ **注册表里没有 → 跳过**（不列一个点不动的死入口 = 界面说谎）。
      if (!t || !t.page) continue;
      rows.push({
        id: id,
        name: names[id],
        desc: descs[id],
        page: t.page,
        icon: MODULE_ICONS[id] ? iconPath(MODULE_ICONS[id]) : "",
        cls: "accent-" + id
      });
    }
    return rows;
  },

  /**
   * **物品概况卡**（整宽 · F9.3）。
   * ⚠️ **已过期 / 即将到期** 走**全局口径**的统计 → **与全局统计卡同源同口径**。
   * ⚠️ **管理中** = `handledAt` 为空的物品**总数**（含日期无效）→ **不等于**全部物品数。
   * ⚠️ **记录损坏 → 该卡失败**（不静默排除后伪称为零）。
   */
  itemCard(L){
    const db = core.getDB();
    const items = db && db.items;
    if (!Array.isArray(items) || !items.every(function(it){ return it && typeof it === "object"; })){
      return { itemError: true, itemExpired: 0, itemExpiring: 0, itemActive: 0, itemHint: "" };
    }
    const expired = core.statCount("all", "expired");
    const expiring = core.statCount("all", "expiring");
    // ⚠️ **管理中 = 未处理的全部**（时间充足 + 日期无效都算）。
    const active = items.filter(function(it){ return !it.handledAt; }).length;
    let hint = "";
    if (!items.length) hint = L.itemEmpty;
    else if (!expired && !expiring) hint = L.itemNone;
    return {
      itemError: false,
      itemExpired: expired,
      itemExpiring: expiring,
      itemActive: active,
      itemHint: hint
    };
  },

  /**
   * **今日记账卡**（整宽 · F9.3）。
   * ⚠️ **按业务日期 `date` 归今天**（不是 `createdAt`）→ 零点前后记的账算在它记的那天。
   * ⚠️ **支出与收入分别累加**（不抵成净额）→ 两列各自成值。
   * ⚠️ **本机一笔账都没有** 与 **今天没有账目** 是两句话（后者要说「今天」）。
   */
  ledgerCard(L, todayISO){
    const failed = { ledgerError: true, ledgerExpense: "", ledgerIncome: "", ledgerCountText: "", ledgerHint: "" };
    try{
    const db = core.getDB();
    const entries = db && db.ledgerEntries;
    const errors = storage.getReadState().moduleErrors || {};
    if (errors.ledgerEntries || !Array.isArray(entries) || !entries.every(ledgerUtil.isValidSummaryEntry)){
      return failed;
    }
    const sum = ledgerUtil.daySummary(entries, todayISO);
    let hint = "";
    if (!entries.length) hint = L.ledgerEmptyAll;
    else if (!sum.count) hint = L.ledgerEmptyToday;
    return {
      ledgerError: false,
      ledgerExpense: i18n.fmt(L.ledgerExpenseValue, { amount: ledgerUtil.formatFen(sum.expenseFen) }),
      ledgerIncome: i18n.fmt(L.ledgerIncomeLine, { amount: ledgerUtil.formatFen(sum.incomeFen) }),
      // ⚠️ **笔数恒显**（F9.3 / F9.4：今日 0 笔也要说 0 笔）→ 不按 count 是否为 0 隐藏。
      ledgerCountText: i18n.fmt(L.ledgerCount, { n: sum.count }),
      ledgerHint: hint
    };
    }catch(e){ return failed; }
  },

  /**
   * **待办卡**（紧凑 · F9.3）。
   * ⚠️ **「读不出来」≠「没有待办」**（`todo-store.js` 的四态）→ 读盘失败 → 该卡失败态。
   * ⚠️ **两数都是未完成**：`dueISO = D`（今日到期）/ `dueISO < D`（已逾期）。
   * ⚠️ **本机一条待办都没有** 与 **今天没有到期** 是两句话（后者不说「没有待办」）。
   */
  todoCard(L, todayISO){
    if (todoStore.isReadError(this.todoState)){
      return { todoError: true, todoDue: 0, todoOverdue: 0, todoOverdueText: "", todoHint: "" };
    }
    const tasks = Array.isArray(this.todoTasks) ? this.todoTasks : [];
    const g = todoUtil.groupTasks(tasks, todayISO);
    let hint = "";
    if (!tasks.length) hint = L.todoEmptyAll;
    else if (!g.today.length && !g.overdue.length) hint = L.todoEmptyToday;
    return {
      todoError: false,
      todoDue: g.today.length,
      todoOverdue: g.overdue.length,
      todoOverdueText: g.overdue.length ? i18n.fmt(L.todoOverdue, { n: g.overdue.length }) : "",
      todoHint: hint
    };
  },

  /**
   * **瘦了么卡**（紧凑 · F9.3）。
   * ⚠️ **当前记录**：按**称重业务 `date`**、同日 `createdAt` 排序 → 有 `date = D` 取当天最后一条，
   *   否则取历史最后一条（**不把历史数字标成今日**）。
   * ⚠️ **较上次**：同一有序记录中最近一条 `weightG` 减前一条（**整数克相减**，
   *   再按当前显示单位换算）；**少于 2 条不显示该行**，0 差值显示 0。
   * ⚠️ **本机一条体重记录都没有** → 空态（**不显示 0 体重、不显示差值**）。
   */
  weightCard(L, todayISO){
    const failed = { weightError: true, weightLabel: "", weightValue: "", weightUnit: "", weightDate: "", weightDeltaText: "", weightHint: "" };
    try{
    const db = core.getDB();
    const records = db && db.weights;
    const errors = storage.getReadState().moduleErrors || {};
    if (errors.weights || !Array.isArray(records) || !records.every(weightUtil.isValidSummaryRecord)){
      return failed;
    }
    let settings = null;
    try{ settings = weightUtil.normSettings(db.weightSettings); }catch(e){ settings = null; }
    // ⚠️ **显示单位取不到 → 该卡失败**（不许猜一个单位）。
    if (!settings){
      return failed;
    }
    const unit = settings.unit;
    const unitName = (i18n.ns("weight").unit || {})[unit] || "";
    if (!records.length){
      return { weightError: false, weightLabel: "", weightValue: "", weightUnit: "", weightDate: "", weightDeltaText: "", weightHint: L.weightEmpty };
    }
    // —— 当前记录（今日优先，否则历史最后一条）——
    const tc = weightUtil.todayCard(records, todayISO);
    const ordered = weightUtil.canonicalOrder(records);
    const current = tc.latest || (ordered.length ? ordered[ordered.length - 1] : null);
    if (!current){
      return { weightError: false, weightLabel: "", weightValue: "", weightUnit: "", weightDate: "", weightDeltaText: "", weightHint: L.weightEmpty };
    }
    const isToday = current.date === todayISO;
    // —— 较上次（**少于 2 条隐藏**；整数克相减后按显示单位换算 + 符号）——
    let deltaText = "";
    const d = weightUtil.delta(records);
    if (d){
      const abs = weightUtil.fromGrams(Math.abs(d.grams), unit);
      const sign = d.grams > 0 ? "+" : (d.grams < 0 ? "-" : "");
      deltaText = i18n.fmt(L.weightDelta, { delta: sign + String(abs) + " " + unitName });
    }
    return {
      weightError: false,
      weightLabel: isToday ? L.weightToday : L.weightLast,
      weightValue: String(weightUtil.fromGrams(current.weightG, unit)),
      weightUnit: unitName,
      weightDate: this.dateText(current.date),
      weightDeltaText: deltaText,
      weightHint: isToday ? "" : L.weightNoToday
    };
    }catch(e){ return failed; }
  },

  /**
   * **记录日期 → 展示**（同年 `{m}月{d}日` / 跨年 `{y}年{m}月{d}日`）。
   */
  dateText(iso){
    const L = i18n.ns("overview");
    const p = String(iso || "").split("-");
    if (p.length !== 3) return "";
    const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
    if (!y || !m || !d) return "";
    if (y !== new Date().getFullYear()) return i18n.fmt(L.dateYearMonthDay, { y: y, m: m, d: d });
    return i18n.fmt(L.dateMonthDay, { m: m, d: d });
  },

  /* ---------------- 交互 ---------------- */

  /** **点页头左上「模块」→ 打开左侧五模块抽屉**（F9.8）。 */
  onOpenDrawer(){
    this.setData({ drawerOpen: true });
  },

  /** **关闭抽屉**（关闭按钮 / 遮罩空白处 → 都只关抽屉，**不写业务数据**）。 */
  onCloseDrawer(){
    if (this.data.drawerOpen) this.setData({ drawerOpen: false });
  },

  /**
   * **点抽屉里的一个模块 → 进该模块首页/列表/目录**（F9.8）。
   * ⚠️ **绝不与四个直接新增落点混用**（F9.8）→ 这里只走模块根页路由。
   * ⚠️ **切换成功关闭抽屉**（F9.8）→ 先关抽屉再 `navigateTo`（总览保活在栈底）。
   */
  onOpenModule(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    const hit = this.data.modules.filter(function(m){ return m.id === id; })[0];
    if (!hit || !hit.page) return;
    this.setData({ drawerOpen: false });
    wx.navigateTo({ url: hit.page });
  },

  /** **点四快捷的一格 → 直接进对应新增页**（F9.7：一次点击直接到新增表单）。 */
  onQuick(e){
    const id = e.currentTarget.dataset.id;
    const url = QUICK_TARGETS[id];
    if (!url) return;
    wx.navigateTo({ url: url });
  },

  /** **点「查看物品」→ 进 P1 完整未处理列表**（F9.4）。 */
  onViewItems(){ wx.navigateTo({ url: VIEW_TARGETS.items }); },

  /** **点「查看记账」→ 进记账首页**（F9.4）。 */
  onViewLedger(){ wx.navigateTo({ url: VIEW_TARGETS.ledger }); },

  /** **点「查看待办」→ 进待办列表的「今天」tab**（F9.4）。 */
  onViewTodo(){ wx.navigateTo({ url: VIEW_TARGETS.todo }); },

  /** **点「查看体重」→ 进瘦了么首页**（F9.4）。 */
  onViewWeight(){ wx.navigateTo({ url: VIEW_TARGETS.weight }); }
});
