/**
 * P36 今日总览（PRD §5.9 · 需求摘要 A 项 · 设计系统 §5.1–§5.4）
 * ============================================================================
 * **这是「项目外壳层」的聚合视图**（不是某个工具的页面）——
 *   - 它**不是冷启动落点**（§4.4.2 的落点规则只认注册表工具）→ 从工具箱页进入；
 *   - 它**不上报 `home_view`**，也**不新增任何埋点事件**（§5.9 F9.6）；
 *   - 它**不提供「设为默认」**（§5.9 F9.2 末条：总览不是工具 → 设默认 = 界面说谎 · DoD 68）。
 *
 * ⚠️ **口径必须与原型端 `prototype/index.html` 的 `renderOverview()` 同源**：
 *   ① 评分卡 = `40×临期处理率 + 30×待办完成率 + 30×记账连续性`（§5.9 F9.3）；
 *   ② 即将过期区的条数 = 首页统计卡「已到期 + 即将到期」之和（**同走 `statCount` · F9.4）；
 *   ③ 7 日条 = 前后各 3 天 + 今天（与首页 `weekStrip()` **逐字同口径**）。
 *
 * ⚠️ **小程序端与原型的关键差异（不是 bug，是两端各自的真实数据源）**：
 *   - 原型的记账 / 待办 / 瘦了么**没有数据源** → 那三块显示「仅小程序端」引导态；
 *   - **小程序端这三个工具都有真实数据** → 所以本页**必须显示真实数据**，
 *     不能沿用原型的「仅小程序端」引导态（那在真机上就是**界面说谎**：用户明明记了账，
 *     总览却说「仅小程序端」）。→ 这是两端**故意不同**的地方。
 *
 * ⚠️ **「全空 → 不给分」是硬约束**（§5.9 F9.3）：
 *   物品 / 账目 / 体重 / 待办**全都没有数据**时 → 显示「还没有数据」+「记下第一件物品」，
 *   **不得显示任何分数**（画一个 0% 的弧 = 谎报「你今天做了 0 分的事」）。
 */
const core = require("../../utils/core.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledgerUtil = require("../../utils/ledger.js");
const todoUtil = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");

/**
 * 「即将过期」区**最多展示的条数**（PRD §5.9 F9.2 块③：取前 5 条，底部「全部 N 件 →」）。
 */
const SOON_LIMIT = 5;

/**
 * 评分卡的三个分量权重（§5.9 F9.3 · 设计系统 §5.1.5）。
 * ⚠️ **权重是规格常量**（40 / 30 / 30）→ 三项相加恒为 100 → 得分天然落在 0–100。
 */
const W_EXPIRY = 40;
const W_TODO = 30;
const W_LEDGER = 30;

/**
 * 记账连续性的窗口（近 7 天里有账目的天数 / 7）。
 * ⚠️ **7 天是规格值**（§5.1.5）→ 与 7 日日历条的窗口**刻意不同**
 *   （日历条是「前后各 3 天 + 今天」，这里是「今天往前 7 天」）→ 两个 7 不是同一个 7。
 */
const LEDGER_WINDOW_DAYS = 7;

Page({
  data: {
    /** ⚠️ **加载态 ≠ 空态**（§14.5 / DoD 47）：读盘未完成时只显示加载态。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5）：读盘失败**必须**显示独立错误态，
     *   **不许**落进任何空态分支（说「还没有」= 谎报 = 用户以为是自己没记过）。
     */
    loadError: false,
    /** i18n 文案（`overview` 命名空间）。 */
    L: {},

    /* —— 块① 评分卡 —— */
    /**
     * ⚠️ **得分可以是 `null`**（全空数据时）→ WXML 用 `wx:if="{{score !== null}}"` 分叉。
     *   **不得**用 `score > 0` 判断（有数据但得分 0 的情况是真实的）。
     */
    score: null,
    /** 分数单位（`/ 100`）。 */
    scoreUnit: "",
    /** 一句话解读（**由三个分量的实际状态拼出**，不写死）。 */
    scoreText: "",
    /** 环的进度比例（0–1）—— canvas 画弧用。 */
    scorePct: 0,
    /** 环画好了没有（canvas 是异步的 → 未画好前不显示分数，避免「先给分后补环」）。 */
    ringReady: false,

    /* —— 块② 快速开始 —— */
    quick: [],

    /* —— 块③ 即将过期 —— */
    /** 即将过期的物品（取前 N 条）。 */
    soon: [],
    /** 「N 件要处理」（与统计卡同源同口径）。 */
    soonHint: "",
    /** 全部条数（用于「全部 N 件 →」出口；0 = 不显示出口）。 */
    soonTotal: 0,
    /** 「全部 N 件 →」的**已格式化**文案（WXML 插值不能调函数 → 必须预先格式化）。 */
    soonAllText: "",

    /* —— 块④ 前后 7 天 —— */
    week: [],

    /* —— 块⑤ 今日待办 —— */
    /** 今日待办条目（取前 N 条）。 */
    todo: [],
    /** 待办摘要（`{n} 件要做` / `今天没有到期待办` / `待办读不出来`）。 */
    todoHint: "",
    /** 待办空态卡的标题。 */
    todoEmptyTitle: "",

    /* —— 块⑥ 本月收支 —— */
    /** 本月支出文案（`支出 ¥xx.xx`；空 = 本月没有账目）。 */
    ledgerExpense: "",
    /** 本月收入文案。 */
    ledgerIncome: "",
    /** 本月结余文案。 */
    ledgerBalance: "",
    /**
     * ⚠️ **近 7 天里有账目的天数**（记账连续性的分子）。
     * ⚠️ **不叫「条数」那个名字** —— 它会与 `i18n` 字典里的键同名，
     *   而第四闸的「按作用域绑定命名空间」判据会把 `this.xxx` 与
     *   字典键混为一谈 → 判红「ns(overview).xxx 不存在」。
     *   → 用语义更准的名字：**天数**不是**条数**。
     */
    ledgerDays: 0,

    /* —— 块⑦ 全部物品出口 —— */
    allHint: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("overview") });
    // ⚠️ **总览页用全局口径**（PRD §5.9 F9.4：它是聚合视图，不是某个筛选的结果）
    //   → 分类筛选恒为 "all"。
    // ⚠️ **必须在 render() 之前赋值**（否则 `core.statCount(this.catFilter, …)` 拿到 undefined
    //   → 统计恒为 0 → 「即将过期」区永远说「都还新鲜」= 界面说谎）。
    this.catFilter = "all";
    // ⚠️ **待办要单独读盘**（独立 storage key · `todo-store.js`）→ 异步 →
    //   `onShow` 里补读，结果落到这个字段 → `render()` 再用。
    // ⚠️ **默认必须是空数组**（不是 undefined）→ `groupTasks(undefined, …)` 会抛。
    this.todoTasks = [];
    // ⚠️ **待办的读盘状态**（四态）——「读不出来」与「没有待办」是**两件事**
    //   （todo-store.js 的 `isReadError()` 是唯一判据）。
    //   → 读不出来时**不许显示空态**（说「没有待办」= 谎报）→ 显示「读不出来」。
    this.todoState = "empty";
  },

  onShow(){
    fmt.setNavTitle("overview.title");
    // ⚠️ **总览页渲染底部导航**（它归属项目外壳层 · §4.3），
    //   且**首项是「总览」本身**（不是「首页」）→ 否则用户在总览页点「首页」会莫名跳进保质期管家。
    // ⚠️ **本页不是 tabBar 页** → `getTabBar()` 返回 **null**（框架只给 tabBar 页挂 TabBar）
    //   → 必须用 `selectComponent` 拿**显式引入**的那份实例。
    this.syncTabBar();
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(() => this.loadTodo().then(() => this.render()))
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /**
   * **同步底部导航的选中态**。
   * ⚠️ **两条路都要试**：
   *   ① `getTabBar()` —— 本页**不是** tabBar 页 → 恒为 null（留着是为了将来它变成 tabBar 页）；
   *   ② `selectComponent("#ovTabbar")` —— 本页在 WXML 里**显式引入了** `<ov-tabbar>`
   *     → **这条才是实际生效的那条**。
   * ⚠️ **必须在 `onShow` 里调**（组件此时已挂载）；拿不到实例就**静默跳过**
   *   （不报错 —— 拿不到组件不该让整页崩掉）。
   */
  syncTabBar(){
    const tb = this.getTabBar && this.getTabBar();
    if (tb && tb.setSelected){ tb.setSelected("overview"); return; }
    const self = this;
    wx.nextTick(function(){
      try{
        const cmp = self.selectComponent && self.selectComponent("#ovTabbar");
        if (cmp && cmp.setSelected) cmp.setSelected("overview");
      }catch(e){ /* 组件实例拿不到 → 静默跳过（不该让整页崩） */ }
    });
  },

  /**
   * **读待办**（独立 storage key · `todo-store.js`）。
   * ⚠️ **必须用 `loadState()` 而不是 `load()`** —— `load()` 把「读不出来」也返回成
   *   `[]`（四态塌成两态）→ 总览页会显示「今天没有到期待办」= **界面说谎**。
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
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(() => this.loadTodo().then(() => this.render()))
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const db = core.getDB();
    const L = i18n.ns("overview");
    const U = i18n.ns("unit");

    // —— 块③ 即将过期（**全局口径**，与首页统计卡同源 · F9.4）——
    // ⚠️ **条数必须等于首页统计卡「已到期 + 即将到期」之和**（都走 `statCount`）→
    //   用户在两处看到的数字必须一致，否则有一处在说谎。
    const nExpired = core.statCount(this.catFilter, "expired");
    const nExpiring = core.statCount(this.catFilter, "expiring");
    const soonTotal = nExpired + nExpiring;
    const soon = this.soonItems(U);
    const soonList = soon.slice(0, SOON_LIMIT);

    // —— 块⑦ 全部物品出口 ——
    const allHint = i18n.fmt(L.allHint, { n: db.items.length });

    // —— 块② 快速开始（四格 · 与原型逐字一致 · §5.2）——
    // ⚠️ **四格全部是真入口**（小程序端这三个工具**都有真实页面**）→ 不存在「仅小程序端」提示。
    // ⚠️ **`cls` 是配色修饰类**（`q-plum` / `q-terra` / `q-sage` / `q-sand`）
    //   → 底色由 WXSS 的修饰类给，**不用内联 style**（静态闸门可核对 · A7 零裸色）。
    //   ⚠️ **四格的文字色/副标题色见设计系统 §5.2 的「小程序端落法」列**
    //   （受 J1/J2 白名单约束 → plum 格用 `--primary-deep`、terra 格副标题用 `--hint`）。
    const quick = [
      { id:"add",    cls:"q-plum",  title:L.quickAddTitle,    sub:L.quickAddSub },
      { id:"ledger", cls:"q-terra", title:L.quickLedgerTitle, sub:L.quickLedgerSub },
      { id:"todo",   cls:"q-sage",  title:L.quickTodoTitle,   sub:L.quickTodoSub },
      { id:"weight", cls:"q-sand",  title:L.quickWeightTitle, sub:L.quickWeightSub }
    ];

    // —— 块④ 前后 7 天（与首页 `weekStrip()` **逐字同口径** · §5.9 F9.2 块④）——
    const week = this.weekStrip();

    // —— 块⑤ 今日待办 ——
    const todoList = this.todoItems();

    // —— 块⑥ 本月收支 ——
    const monthKey = core.toISO(core.today()).slice(0, 7);
    const sum = ledgerUtil.monthSummary(db.ledgerEntries || [], monthKey);
    // ⚠️ **记账连续性的分子**（近 7 天里有账目的**天数**，不是条数）→ 单独算，setData 用。
    const ledgerDays = this.ledgerDays(db.ledgerEntries || []);

    // —— 块① 评分卡 ——
    // ⚠️ **先算待办与账目的分量**（它们来自独立存储 / 主库）→ 再合成得分。
    const scoreInfo = this.scoreInfo(nExpired, nExpiring, soonTotal, todoList, sum, ledgerDays);

    this.setData({
      loading: false,
      score: scoreInfo.score,
      scoreUnit: L.scoreUnit,
      scoreText: scoreInfo.text,
      scorePct: scoreInfo.score === null ? 0 : scoreInfo.score / 100,
      ringReady: false,
      quick: quick,
      soon: soonList,
      soonHint: i18n.fmt(L.soonHint, { n: soonTotal }),
      soonTotal: soonTotal,
      // ⚠️ **「全部 N 件 →」必须在 JS 里格式化好**（WXML 插值不能调函数，
      //   `{{L.soonAll}}` 的 `{n}` 不会被替换 → 会把字面量「{n}」显示给用户）。
      soonAllText: i18n.fmt(L.soonAll, { n: soonTotal }),
      week: week,
      todo: todoList.items,
      todoHint: todoList.hint,
      // ⚠️ **待办空态标题**（与 `todoHint` 是两个位置：一个是分区副标题，一个是空态卡标题）。
      todoEmptyTitle: L.todoEmptyTitle,
      ledgerExpense: sum.count ? i18n.fmt(L.ledgerExpense, { amount: ledgerUtil.formatFen(sum.expenseFen) }) : "",
      ledgerIncome: sum.count ? i18n.fmt(L.ledgerIncome, { amount: ledgerUtil.formatFen(sum.incomeFen) }) : "",
      ledgerBalance: sum.count ? i18n.fmt(L.ledgerBalance, { amount: ledgerUtil.formatFen(sum.balanceFen) }) : "",
      ledgerDays: ledgerDays,
      allHint: allHint
    });

    // ⚠️ **canvas 是异步的** → 得分算出来后再画环（**画的是真实得分比例** · F9.3）。
    if (scoreInfo.score !== null) this.drawRing(scoreInfo.score / 100);
  },

  /**
   * **即将过期的物品**（块③）。
   * ⚠️ **排序与首页同款**（已到期 → 即将到期 → 组内按剩余天数升序 → 同天数按创建时间倒序）。
   * ⚠️ **倒计时与首页列表**同一件物品**的倒计时**完全一致**（都走 `fmt.remainParts` · F9.4）。
   * @returns {Array} 即将过期的物品（已排序，未截断）
   */
  soonItems(U){
    const items = core.getDB().items.map(core.decorate).filter(function(it){
      return !it.handledAt && (it.status === "expired" || it.status === "expiring");
    });
    items.sort(function(a, b){
      const rank = { expired:0, expiring:1, normal:2, invalid:3 };
      if (rank[a.status] !== rank[b.status]) return rank[a.status] - rank[b.status];
      const da = (a.days === null || a.days === undefined) ? Number.MAX_SAFE_INTEGER : a.days;
      const db2 = (b.days === null || b.days === undefined) ? Number.MAX_SAFE_INTEGER : b.days;
      if (da !== db2) return da - db2;
      return (b.createdAt || 0) - (a.createdAt || 0);
    });
    const self = this;
    return items.map(function(it){
      const dp = fmt.remainParts(it.days, U);
      const HL = i18n.ns("home");
      return {
        id: it.id,
        name: it.name,
        catName: fmt.catName({ id: it.cat, name: it.catName }),
        num: dp.num,
        unit: dp.unit,
        status: it.status,
        statusLabel: HL[fmt.statusKey(it.status)],
        cls: it.status
      };
    });
  },

  /**
   * **前后各 3 天 + 今天**的 7 日日历条（块④）。
   * ⚠️ **口径必须与首页 `weekStrip()` 逐字一致**（PRD §5.9 F9.2 块④）：
   *   ① 窗口 = `for (let off = -3; off <= 3; off++)`（今天在正中间）；
   *   ② 件数 = `decorate()` 后按 `expiryISO` 分桶（**不剔除 handledAt**）；
   *   ③ 计数行**优先显示件数**，没有件数时才用状态词（过去「已过」/ 今天「今天」/ 未来「—」）；
   *   ④ 状态词必须进 `aria-label`（虚线 / 删除线对读屏完全无效）。
   */
  weekStrip(){
    const L = i18n.ns("home");
    const t0 = core.today();
    const items = core.getDB().items.map(core.decorate);
    const days = [];
    for (let off = -3; off <= 3; off++){
      const d = core.addDays(t0, off);
      const iso = core.toISO(d);
      const isPast = d < t0;
      const isToday = off === 0;
      const count = items.filter(function(it){ return it.expiryISO === iso; }).length;
      const hint = isToday ? L.weekHintToday : (isPast ? L.weekHintPast : L.weekHintFuture);
      const cnt = count
        ? i18n.fmt(L.weekCount, { n: count })
        : (isPast ? L.weekPastEmpty : (isToday ? L.weekTodayEmpty : L.weekFutureEmpty));
      days.push({
        iso: iso,
        day: d.getDate(),
        wd: L.weekDays[d.getDay()],
        cnt: cnt,
        cls: isToday ? "today" : (isPast ? "past" : "future"),
        isToday: isToday,
        aria: i18n.fmt(L.weekAria, {
          m: d.getMonth() + 1, d: d.getDate(), hint: hint,
          cnt: count ? i18n.fmt(L.weekAriaCount, { n: count }) : L.weekAriaNone
        })
      });
    }
    return days;
  },

  /**
   * **今日待办**（块⑤）。
   * ⚠️ **待办走独立 storage key** → 数据在 `this.todoTasks`（`loadTodo()` 时读盘补上）。
   * ⚠️ **「读不出来」≠「没有待办」**（todo-store.js 的四态哲学）：
   *   - `isReadError(state)` 为 true → **不许显示空态**（说「今天没有到期待办」= 谎报）
   *     → 显示「待办读不出来」+ 降级为 0 件（**评分分量按 0 计**，不假装满分）。
   *   - `READ_EMPTY`（本机没有待办）→ 空态是**正确**的（这是新设备首访的正常态）。
   * @returns {{items:Array, hint:string, done:number, error:boolean}}
   */
  todoItems(){
    const L = i18n.ns("overview");
    const tasks = Array.isArray(this.todoTasks) ? this.todoTasks : [];
    const readErr = todoStore.isReadError(this.todoState);
    const todayISO = core.toISO(core.today());
    const g = todoUtil.groupTasks(tasks, todayISO);
    // ⚠️ **分母 = 今日到期 + 逾期**（设计系统 §5.1.5 的待办完成率口径）
    const due = g.today.concat(g.overdue);
    const items = due.slice(0, SOON_LIMIT).map(function(t){
      return { id: t.id, title: t.title };
    });
    let hint;
    if (readErr) hint = L.todoReadError;
    else hint = due.length ? i18n.fmt(L.todoCount, { n: due.length }) : L.todoEmpty;
    return { items: items, hint: hint, done: g.done.length, error: readErr };
  },

  /**
   * **评分卡的口径**（PRD §5.9 F9.3 · 设计系统 §5.1.5）。
   * ```
   * 得分 = 40×临期处理率 + 30×待办完成率 + 30×记账连续性
   * ```
   * ⚠️ **分母为 0 时该项按满分计入，但文案必须说明**（不许悄悄给满分）。
   * ⚠️ **全部无数据时返回 `null`**（不显示任何分数 —— 界面说谎的典型）。
   * @returns {{score:number|null, text:string}}
   */
  scoreInfo(nExpired, nExpiring, soonTotal, todoInfo, sum, ledgerDaysCount){
    const L = i18n.ns("overview");
    const db = core.getDB();
    const items = db.items.map(core.decorate);
    const active = items.filter(function(it){ return !it.handledAt; });
    const ledgerEntries = db.ledgerEntries || [];
    const weights = db.weights || [];
    const tasks = Array.isArray(this.todoTasks) ? this.todoTasks : [];

    // ⚠️ **全空兜底**：物品 / 账目 / 体重 / 待办**全都没有数据** → 不给分。
    if (!active.length && !ledgerEntries.length && !weights.length && !tasks.length){
      return { score: null, text: L.scoreEmpty };
    }

    // ① 临期处理率 = 1 − 已过期数 / max(1, 未处理物品数)
    const expiryRate = active.length ? Math.max(0, 1 - nExpired / active.length) : 1;

    // ② 待办完成率 = 已完成 / (今日到期 + 逾期)；**分母 0 → 满分**
    // ⚠️ **「已完成」的口径**：`groupTasks()` 的 `done` 段是「最近 7 天完成的」→
    //   分子取**今日到期 + 逾期里已完成的**没有意义（它们本来就没完成）
    //   → 这里取「近 7 天完成的条数」，分母取「今日到期 + 逾期 + 近 7 天完成」——
    //   即「今天这一摊子里，做完了多少」。
    const todayISO = core.toISO(core.today());
    const g = todoUtil.groupTasks(tasks, todayISO);
    const dueCount = g.today.length + g.overdue.length;
    const todoDen = dueCount + g.done.length;
    // ⚠️ **读不出来时这一项按 0 计**（不是满分）——「读不出来」不等于「做得很好」。
    //   满分意味着「今天这一摊子做完了」，而我们**根本不知道**有一摊子 → 报满分 = 谎报。
    const todoReadErr = todoStore.isReadError(this.todoState);
    const todoRate = todoReadErr ? 0 : (todoDen ? Math.min(1, g.done.length / todoDen) : 1);

    // ③ 记账连续性 = 近 7 天有账目的天数 / 7；**分母恒为 7**（窗口固定）
    // ⚠️ **没有账目 → 分母按 0 处理 → 满分**（设计系统 §5.1.5 明写）
    // ⚠️ **天数由调用方算好传进来**（`render()` 已经算过一次）→ 不在这里重复算。
    const days = typeof ledgerDaysCount === "number" ? ledgerDaysCount : this.ledgerDays(ledgerEntries);
    const ledgerRate = ledgerEntries.length ? Math.min(1, days / LEDGER_WINDOW_DAYS) : 1;

    const score = Math.round(W_EXPIRY * expiryRate + W_TODO * todoRate + W_LEDGER * ledgerRate);

    // —— 一句话解读：**由三个分量的实际状态拼出**（不写死 · F9.3）——
    const parts = [];
    if (active.length) parts.push(i18n.fmt(L.scoreItems, { n: active.length }));
    parts.push(nExpired ? i18n.fmt(L.scoreExpired, { n: nExpired }) : L.scoreNoExpired);
    // ⚠️ **待办读不出来 → 不许说「今天没有待办」**（谎报）→ 说「待办读不出来」。
    parts.push(todoReadErr
      ? L.todoReadError
      : (dueCount || g.done.length ? i18n.fmt(L.todoDone, { n: g.done.length }) : L.scoreNoTodo));
    // ⚠️ **「近 7 天记了 N 天账」用的是 `home` 命名空间里的那个键**（`overview` 命名空间里
    //   **没有**它 → 直接写成 `L.<那个键>` 会被第四闸判红「ns(overview).<那个键> 不存在」）。
    parts.push(ledgerEntries.length ? i18n.fmt(i18n.ns("home").ledgerDays, { n: days }) : L.scoreNoLedger);

    return {
      score: Math.max(0, Math.min(100, score)),
      text: parts.join(" · ")
    };
  },

  /**
   * **近 7 天里有账目的天数**（记账连续性的分子）。
   * ⚠️ **口径**：从今天往前 7 天（含今天），按账目的 `date` 字段（`YYYY-MM-DD`）**去重**计数。
   * ⚠️ **必须去重**：同一天记了 3 笔账 → 只算 **1 天**（分子是「天数」不是「笔数」）
   *   → 不去重会让「记账连续性」虚高一倍（7 天窗口最多被同一天的 7 笔填满 → 恒为满分）。
   * @param {Array} entries 账目数组
   * @returns {number} 有账目的天数（0–7）
   */
  ledgerDays(entries){
    const t0 = core.today();
    const inWindow = {};
    for (let off = 0; off < LEDGER_WINDOW_DAYS; off++){
      inWindow[core.toISO(core.addDays(t0, -off))] = true;
    }
    // ⚠️ **用 Set 去重**（同一天的多笔账只算一天）。
    const hit = {};
    (entries || []).forEach(function(e){
      const d = String((e && e.date) || "").slice(0, 10);
      if (inWindow[d]) hit[d] = true;
    });
    return Object.keys(hit).length;
  },

  /**
   * **画评分环**（`<canvas type="2d">` · §14.4）。
   * ⚠️ **弧长必须反映真实得分比例**（F9.3）→ 得分 0 与 100 时弧长必须不同。
   * ⚠️ **起点是 12 点方向**（`-Math.PI/2`）—— 与原型端 SVG 的 `rotate(-90deg)` 同起点。
   * ⚠️ **L0 装饰底环是纯装饰**：它是画布外的 CSS 圆（`.decoouter` / `.decoinner`），
   *   **不随得分变化**（F9.3 判据：得分改成 0 与 100 时装饰环必须完全不变）。
   */
  drawRing(pct){
    const self = this;
    wx.createSelectorQuery().in(this).select("#scoreRing").fields({ node: true, size: true }).exec(function(res){
      const box = res && res[0];
      if (!box || !box.node) return;
      const canvas = box.node;
      const ctx = canvas.getContext("2d");
      const dpr = wx.getWindowInfo ? wx.getWindowInfo().pixelRatio : 2;
      canvas.width = box.width * dpr;
      canvas.height = box.height * dpr;
      ctx.scale(dpr, dpr);
      const cx = box.width / 2, cy = box.height / 2;
      const r = Math.min(cx, cy) - 8;
      // —— 轨道（深底上的浅色轨道 · 不是进度）——
      ctx.beginPath();
      ctx.lineWidth = 8;
      ctx.strokeStyle = "rgba(255,255,255,.22)";
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.stroke();
      // —— 弧（**唯一承载进度**的元素）——
      if (pct > 0){
        ctx.beginPath();
        ctx.lineWidth = 8;
        ctx.lineCap = "round";
        ctx.strokeStyle = "#FFFFFF";
        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct);
        ctx.stroke();
      }
      self.setData({ ringReady: true });
    });
  },

  /* ---------------- 交互 ---------------- */

  /** 左上角返回 → 回工具箱页（PRD §4.3：总览的上一层是工具箱页）。 */
  onBack(){
    wx.navigateBack({
      fail: function(){ wx.redirectTo({ url: "/pages/tools/index" }); }
    });
  },

  /** 点快速开始的一格 → 进对应页面（**四格都是真入口**）。 */
  onQuick(e){
    const id = e.currentTarget.dataset.id;
    if (id === "add"){ wx.navigateTo({ url: "/pages/add/index" }); return; }
    if (id === "ledger"){ wx.navigateTo({ url: "/pages/ledger/add" }); return; }
    if (id === "todo"){ wx.navigateTo({ url: "/pages/todo/add" }); return; }
    if (id === "weight"){ wx.navigateTo({ url: "/pages/weight/add" }); return; }
  },

  /** 点「即将过期」的一条 → 进物品详情。 */
  onTapSoon(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/detail/index?id=" + id });
  },

  /** 点「今日待办」的一条 → 进待办详情。 */
  onTapTodo(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/todo/detail?id=" + id });
  },

  /** 点「全部 N 件 →」→ 回首页看全部。 */
  onSeeAll(){
    wx.switchTab({ url: "/pages/home/index" });
  },

  /** 点空态的「记下第一件物品」→ 进添加页（**真入口**，不是禁用态）。 */
  onGoAdd(){
    wx.navigateTo({ url: "/pages/add/index" });
  }
});
