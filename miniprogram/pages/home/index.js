/**
 * P1 首页（PRD §5.1）
 * ============================================================================
 * **三态统计卡**（§5.1 F1.2）—— 卡片是**当前筛选下**的概览：
 *   「日期无效」与「已处理」的物品**不计入任何一张卡**。
 *
 * **角标与提醒中心是全局口径**，**不跟随分类筛选**（§5.6）：
 *   角标是提醒中心的入口，语义是「不管你看哪个分类，还有 N 件要处理」；
 *   统计卡才是当前视图的状态概览。**刻意与统计卡解耦**。
 *
 * ⚠️ **列表分片**（§14.4「innerHTML 整页渲染 → WXML + setData」）：
 *   `setData` 单次数据不能超过 **1024kB**；一次性塞 1000 条会**直接超限失败**。
 *   → 首屏 **20 条**，每次 `onReachBottom` 再追加 **20 条**。
 *   → 全部渲染逻辑在 L1/页面层算好，**页面只做增量 setData**。
 *
 * ⚠️ **加载态 ≠ 空态**（§14.5 / DoD 47）：
 *   读盘是异步的 → 首帧只显示**加载态**；`home_view` **不得**在加载态上报。
 *
 * ⚠️ **筛选后为空 ≠ 没有物品**：两套文案，不可混用（§5.1 F1.6）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const alerts = require("../../utils/alerts.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");

/** 列表分片大小（§14.4）。 */
const CHUNK = 20;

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
    /** 三张统计卡。 */
    stats: [],
    /** 分类 chip。 */
    chips: [],
    /** 当前筛选说明。 */
    filterText: "",
    /** 已渲染的列表（分片）。 */
    list: [],
    /** 总条数 / 是否还有更多。 */
    total: 0,
    hasMore: false,
    /**
     * ⚠️ **r70 · 分片提示的文案**（§14.4 · UX-A-10）：
     *   字典里的 `{n}` **不会被 WXML 替换** → 必须在这里用 `i18n.fmt()` 算好
     *   → 作为**普通 data 字段**传下去（与 `bellAria` 同一套路）。
     */
    moreHint: "",
    /** 空态类型：""（有数据）/ none / deleted / handled / filtered。 */
    emptyKind: "",
    emptyTitle: "",
    emptyDesc: "",
    emptyHint: "",
    /** 铃铛角标（全局口径）。 */
    badge: 0,
    /** 铃铛的可访问名称（含角标件数 · 无障碍 §3.3.1 #2）。 */
    bellAria: "",
    /** 「添加到我的小程序」引导条。 */
    showFav: false,
    /** 已归档（已处理）件数 + 展开开关。 */
    handledCount: 0,
    showHandled: false,
    /** 「显示已处理（N）」开关的文案。 */
    handledToggleText: "",
    /**
     * ⚠️ **F-02-AC-25 · 「刚保存但当前筛选未显示」提示条**：
     *   新记录与当前筛选不匹配时**不许静默消失** → 给一条可见提示 + 查看入口。
     */
    savedNotice: false,
    /** 刚保存的那件物品 id（提示条点进去用）。 */
    savedId: "",
    /**
     * **7 日日历条**（PRD §5.9 F9.2 块④ · 与原型 `weekStripHTML()` 同口径）。
     * ⚠️ **口径与原型逐字对齐**（原型端 `prototype/index.html` 的 `weekStripHTML()`）：
     *   - **前后各 3 天 + 今天（共 7 天）**，offset = -3…+3 → **今天在正中间**；
     *   - 件数 = **`decorate()` 后按 `expiryISO` 分桶的实际件数**
     *     （⚠️ 含已过期未处理的件；**不剔除 handledAt** —— 原型是全量 `DB.items`）；
     *   - 状态类：`today` / `past` / `future`；
     *   - 每列三行：星期几 / 日期数字 / 计数行。
     */
    week: []
  },

  onLoad(){
    this.setData({ L: i18n.ns("home") });
    // ⚠️ 页面级状态放 this（不是 data）—— 放 data 会跟着每次 setData 一起序列化，浪费带宽。
    this.catFilter = "all";
    this.statusFilter = "all";
    this.allItems = [];
    // ⚠️ **「已处理」展开位必须在这里初始化** —— 不初始化就是 `undefined`，
    //   `render()` 里的 `setData({ showHandled: this.showHandled })` 就会把 **undefined** 传给框架 →
    //   框架报「Setting data field "showHandled" to undefined is invalid」并**抛 MiniProgramError** →
    //   **整条 Promise 链断掉**（实测：保存物品后首页渲染报错 → toast 不弹 → 用户以为没保存成功）。
    this.showHandled = false;
    /**
     * ⚠️ **刚保存的物品 id**（F-02-AC-25）：由添加页在保存成功后写进来
     *   （添加页拿得到本页实例 → 直接写页面级字段，**不经全局变量、不跨模块**）。
     *   首页据此判断「刚保存的那件在当前筛选下看不见」→ 给一条可见提示 + 查看入口。
     *   空串 = 没有待提示的保存（默认）。
     */
    this.savedItemId = "";
    /** 分类失效的一次性提示位（见 `render()` 的对账段）。 */
    this.catDeletedNotice = false;
  },

  onShow(){
    const showVersion = this._showVersion = (this._showVersion || 0) + 1;
    this._visible = true;
    fmt.setNavTitle("home.title");
    const app = getApp();
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213 / T-project-003）：
    //   全仓已无 tab 页 → 框架不再挂载 TabBar → 那个 API 恒返回 null。
    //   底栏改为**显式引入组件**（`index.json` 的 `usingComponents`）→ 首项恒为已选中 → 无需设态。
    if (!app.globalData.ready) return;
    app.globalData.ready.then(() => {
      if (!this._visible || showVersion !== this._showVersion) return;
      // ⚠️ **打开时全量扫描**（§5.6）：置位提醒去重位 + 终局提示。
      //   扫描要写盘 → 属存储层（`utils/alerts.js`），这里只负责**展示**提示。
      alerts.scanAll((scan) => {
        if (!this._visible || showVersion !== this._showVersion) return;
        try{
          this.render();
          if (scan.ok) this.showScanTips(scan);
          // Report only after the confirmed state is available.
          track.track("home_view", {
            filter: this.catFilter,
            expired: core.statCount(this.catFilter, "expired", true),
            expiring: core.statCount(this.catFilter, "expiring", true),
            normal: core.statCount(this.catFilter, "normal", true),
            unread_count: core.unreadAlerts().length
          });
        }catch(e){ this.setData({ loading: false, loadError: true }); }
      });
    }).catch(() => this.setData({ loading: false, loadError: true }));
  },

  onHide(){ this._visible = false; },
  onUnload(){ this._visible = false; this._showVersion = (this._showVersion || 0) + 1; },

  /**
   * 扫描后的提示（§5.6）：
   * - **终局提示优先**（用户曾「先别提醒」的物品真的过期了 —— 这是产品存在的理由）；
   * - 其次是新提醒提示；**免打扰时段内两者都不弹**，只静默计入角标（§5.5）。
   *
   * ⚠️ **统一免打扰调度**（CR-008）：普通提示一直查 `inDND()`；终局提示现在同样查 ——
   *   扫描层（`scanFinals`）在免打扰期间本就不会返回 finals（且不提前写 `handledAt`），
   *   这里再查一次是**调度兜底**：任何 toast 出口都走同一个免打扰闸门。
   */
  showScanTips(scan){
    const L = i18n.ns("home");
    if (scan.finals.length && !core.inDND()){
      const f0 = scan.finals[0];
      const msg = scan.finals.length > 1
        ? i18n.fmt(i18n.t("toast.finalExpiredMore"), { name: f0.name, n: scan.finals.length - 1 })
        : i18n.fmt(i18n.t("toast.finalExpired"), { name: f0.name });
      wx.showToast({ title: msg, icon: "none", duration: 2500 });
      return;
    }
    if (scan.alerts.length && core.getDB().notify && !core.inDND()){
      const hasExpired = scan.alerts.some(function(f){ return f.status === "expired"; });
      // ⚠️ **一次最多聚合 5 条**（§10.2，与原型 `enterExpiryTool()` 同一口径）——
      //   载入 45 件示例数据后会一次弹「22 件物品…」→ 只看到一个吓人的大数字；超出的部分进提醒中心。
      const shown = Math.min(scan.alerts.length, 5);
      const more = scan.alerts.length - shown;
      const msg = more > 0
        ? (hasExpired ? i18n.t("toast.alertsExpiredNMore") : i18n.t("toast.alertsNMore"))
        : (hasExpired ? i18n.t("toast.alertsExpiredN") : i18n.t("toast.alertsN"));
      wx.showToast({ title: i18n.fmt(msg, { n: shown, m: more }), icon: "none", duration: 2500 });
    }
  },

  onPullDownRefresh(){
    this.render();
    wx.stopPullDownRefresh();
  },

  /** 重算 + 重渲染（§5.1 F1.7：onShow 时重算剩余天数，跨天场景）。 */
  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    const db = core.getDB();
    const L = i18n.ns("home");
    const U = i18n.ns("unit");

    /**
     * ⚠️ **失效分类对账**（F-01-AC-12 / F-04-AC-05 / 全量清空后失效状态不复活 · D-211）：
     *   分类被删（分类管理页删除，或设置中心「清空全部数据」把分类回默认）→
     *   页面级 `catFilter` 就成了**悬空引用** → chips 里没有它、列表按失效 id 过滤 →
     *   用户看到「该筛选下暂无物品」的**假空态**（其实是筛选指着一个不存在的分类）。
     *   → 修正为「全部」并**说明原因**（原型 `restoreExpiryPoint()` 同一口径）。
     *   ⚠️ **判据只用「该 id 是否还在分类表里」** —— 不用 `core.categoryExists`（它不导出，
     *      DoD 88③ 导出集合互锁）→ 这里用同语义的 `categories.some`（与 `pages/add` 的防御同源）。
     */
    if (this.catFilter !== "all" &&
        !(db.categories || []).some(function(c){ return c.id === this.catFilter; }, this)){
      this.catFilter = "all";
      this.catDeletedNotice = true;
    }

    // —— 统计卡（跟随分类筛选）——
    const mkStat = function(key, label, n){
      return { key: key, label: label, n: n, zero: n === 0 };
    };
    const stats = [
      mkStat("expired", L.statExpired, core.statCount(this.catFilter, "expired")),
      mkStat("expiring", L.statExpiring, core.statCount(this.catFilter, "expiring")),
      mkStat("normal", L.statNormal, core.statCount(this.catFilter, "normal"))
    ];

    // —— 「其中 N 件按开封后期限计算」（PRD DoD 85 / §16.2 #18 / §8.3）——
    // ⚠️ **N 的口径必须与三张统计卡一致**（当前分类筛选 + 剔除已处理），
    //    且**必须等于列表里显示「开封后倒计时」的卡片数**（DoD 85②）→ N=0 时**不得**出现这行。
    //    `openBased` 来自 `decorate()`（与卡片上那行「开封后倒计时」**同源**）→ N 天然等于卡片数。
    const openBasedCount = db.items.map(core.decorate).filter(function(it){
      return !it.handledAt && (this.catFilter === "all" || it.cat === this.catFilter) && it.openBased;
    }, this).length;

    // —— 分类 chip ——
    const cats = db.categories.slice().sort(function(a, b){ return (a.order || 0) - (b.order || 0); });
    const chips = [{ id: "all", name: L.all, on: this.catFilter === "all" }]
      .concat(cats.map(function(c){
        return { id: c.id, name: fmt.catName(c), on: c.id === this.catFilter };
      }, this));

    // —— 列表（装饰 + 筛选 + 排序）——
    const decorated = db.items.map(core.decorate);
    const shown = fmt.visibleItems(decorated, this.catFilter, this.statusFilter);
    const handledCount = decorated.filter(function(it){ return !!it.handledAt; }).length;
    // ⚠️ **「已处理」（终局归档）默认不显示**（§5.6）—— 列表底部有「显示已处理（N）」开关
    const visible = this.showHandled ? shown : shown.filter(function(it){ return !it.handledAt; });
    this.allItems = visible;

    // —— 空态分叉（§5.1 F1.6，三种）——
    const filtered = !(this.catFilter === "all" && this.statusFilter === "all");
    let emptyKind = "", emptyTitle = "", emptyDesc = "", emptyHint = "";
    if (!visible.length){
      if (filtered){
        emptyKind = "filtered";
        emptyTitle = L.emptyFilteredTitle;
        emptyDesc = i18n.fmt(L.emptyFilteredDesc, { x: this.filterTextValue(L) });
      } else if (handledCount > 0){
        emptyKind = "handled";
        emptyTitle = i18n.fmt(L.emptyHandledTitle, { n: handledCount });
        emptyDesc = L.emptyHandledDesc + "\n" + L.emptyDesc;
      } else if (storage.getEverAdded() > 0){
        emptyKind = "deleted";
        emptyTitle = L.emptyDeletedTitle;
        emptyDesc = L.emptyDeletedDesc + "\n" + L.emptyDeletedHint + "\n" + L.emptyDesc;
      } else {
        emptyKind = "none";
        emptyTitle = L.emptyTitle;
        emptyDesc = L.emptyHint + "\n" + L.emptyDesc;
      }
    }

    // —— 铃铛角标（**全局口径**，与提醒中心恒等）——
    const badge = core.unreadAlerts().length;

    /**
     * ⚠️ **刚保存的物品在当前筛选下看不见**（F-02-AC-25）：
     *   新记录不匹配当前筛选时**不许静默消失** —— 给一条可见提示 + 「查看刚保存的物品」入口。
     *   **原筛选保持不动**（用户自己选的筛选不该被系统替他清掉）。
     *   判据与原型 `prototype/index.html:3478` 一致：物品在库里、但不在当前可见列表里。
     */
    const savedId = this.savedItemId || "";
    const savedItem = savedId
      ? db.items.filter(function(x){ return x.id === savedId; }, this)[0]
      : null;
    const savedVisible = savedItem
      ? visible.some(function(it){ return it.id === savedId; })
      : false;

    this.setData({
      loading: false,
      stats: stats,
      chips: chips,
      filterText: this.filterTextValue(L),
      emptyKind: emptyKind,
      emptyTitle: emptyTitle,
      emptyDesc: emptyDesc,
      emptyHint: emptyHint,
      badge: badge > 99 ? "99+" : badge,
      // —— 「刚保存但当前筛选未显示」的提示条（F-02-AC-25）——
      savedNotice: !!(savedItem && !savedVisible),
      savedId: savedId,
      // ⚠️ **无障碍（UX-A-03 · 体验规范 §3.3.1 #2）**：铃铛的 `aria-label` 必须**含角标件数**
      //   （角标对读屏无效 → 用户不知道有几条待处理）。
      //   ⚠️ **字典里的 `{n}` 不会被 WXML 替换** → 必须在这里用 `i18n.fmt()` 算好
      //     → 作为**普通 data 字段**传下去。
      bellAria: i18n.fmt(L.bellLabel, { n: badge }),
      showFav: storage.getEverAdded() >= 1 && !storage.getFavHintOff(),
      handledCount: handledCount,
      showHandled: this.showHandled,
      handledToggleText: this.showHandled
        ? L.hideHandled
        : i18n.fmt(L.showHandled, { n: handledCount }),
      // ⚠️ **DoD 85③：N=0 时不得出现这行** → 空串（不是 "0 件…"）
      openNote: openBasedCount ? i18n.fmt(L.statNoteOpen, { n: openBasedCount }) : "",
      // —— 7 日日历条（PRD §5.9 F9.2 块④）——
      week: this.weekStrip(L),
      total: visible.length,
      hasMore: visible.length > CHUNK
    });

    // ⚠️ **分类失效的一次性说明**（F-01-AC-12 / F-04-AC-05）：
    //   只在「本轮真的修正了一个失效分类」时提示一次 → 不是每次渲染都弹。
    if (this.catDeletedNotice){
      this.catDeletedNotice = false;
      wx.showToast({ title: L.catDeletedNotice, icon: "none", duration: 2500 });
    }

    this.appendChunk(true);
  },

  /**
   * **7 日日历条**（PRD §5.9 F9.2 块④ · 与原型 `weekStripHTML()` 同口径）。
   * ============================================================================
   * **口径必须与原型逐字对齐**（`prototype/index.html` 的 `weekStripHTML()`）：
   *   ① **前后各 3 天 + 今天（共 7 天）**，offset = -3,-2,-1,0,+1,+2,+3
   *      → **今天在正中间**（第 4 列）。
   *      ⚠️ **r66 · 质量审查 P0-2 修复**：此前是「过去 6 天 + 今天」
   *        （`for (i=6; i>=0; i--)`）→ **未来日期一格都不出现** →
   *        为 future 写的「实线描边」线索**永远是死代码**，规格与实现永久分叉。
   *        → 改为前后各 3 天：future 的非颜色线索真正生效。
   *   ② 件数 = **`decorate()` 后按 `expiryISO` 分桶的实际件数**
   *      ⚠️ **是 `expiryISO`（`decorate()` 算出的最终到期日），不是原始到期字段**
   *      ⚠️ **不剔除 `handledAt`** —— 原型是全量 `DB.items`（含已过期未处理的件）；
   *   ③ 状态类：`today` / `past` / `future`（**今天唯一反白**）。
   *
   * **非颜色线索（DoD 38 / UX-A-28）** —— 三重，与原型一致：
   *   ① **过去** = 虚线描边 + 数字**删除线**；
   *   ② **未来** = 实线描边（**虚/实是纯形状差异**，不依赖颜色）；
   *   ③ **计数行的文字**：过去 0 件显示「已过」（不是「—」）、未来 0 件显示「—」。
   * ⚠️ **虚线 / 删除线对读屏完全无效** → 状态词（「今天」/「已过」/「将至」）**必须进 `aria-label`**。
   *
   * ⚠️ **零中文硬编码**：星期几、状态词、计数行写法全部走 i18n（`home` 命名空间）。
   */
  weekStrip(L){
    const t0 = core.today();
    const items = core.getDB().items.map(core.decorate);
    const days = [];
    // ⚠️ **前后各 3 天**（原型同款循环）：offset = -3 … +3，0 = 今天
    for (let off = -3; off <= 3; off++){
      const d = core.addDays(t0, off);
      const iso = core.toISO(d);
      const isPast = d < t0;
      const isToday = off === 0;
      const count = items.filter(function(it){ return it.expiryISO === iso; }).length;
      // —— 状态词（进 aria-label；也是过去日期的第三条非颜色线索）——
      const hint = isToday ? L.weekHintToday : (isPast ? L.weekHintPast : L.weekHintFuture);
      // —— 计数行：**优先显示件数**；没有件数时才用状态词（否则「已过」会占掉件数的位置）——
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
          m: d.getMonth() + 1,
          d: d.getDate(),
          hint: hint,
          cnt: count ? i18n.fmt(L.weekAriaCount, { n: count }) : L.weekAriaNone
        })
      });
    }
    return days;
  },

  /**
   * 点 7 日条的一格 —— **只有今天可以筛选**（与原型 `pick-weekday` 同口径）。
   * ⚠️ **过去的日期**：物品已过期 / 已归档 → 筛选它们没有意义；
   * ⚠️ **未来的日期**：还没到期 → 同理。
   * → 过去与未来都给 toast（**不静默失败**）。
   */
  onTapWeekday(e){
    const iso = e.currentTarget.dataset.iso;
    if (!iso) return;
    const isoToday = core.toISO(core.today());
    if (iso !== isoToday){
      wx.showToast({ title: i18n.t("home.weekOnlyToday"), icon: "none", duration: 2000 });
      return;
    }
    // —— 点今天 = 回到「全部」视图（原型：重置 cat/status 筛选）——
    this.catFilter = "all";
    this.statusFilter = "all";
    this.render();
  },

  /**
   * 筛选说明文案（**分类 · 状态**，F1.4 / F-01-AC-11）。
   * ============================================================================
   * ⚠️ **D-211「筛选摘要」修正项**：摘要**同时**显示分类与状态
   *   —— 此前是二选一（先判状态、再判分类）→ 分类+状态同时生效时**看不到分类**，
   *      用户无从判断当前到底筛了什么。
   *   口径与原型 `prototype/index.html:3397` 的 `statusFilterText` 逐字一致：
   *   `分类名 · 状态名`，展开已处理归档时追加「· 含已处理」。
   *   ⚠️ 状态用词取**统计卡**那套（已到期 / 即将到期 / 时间充足），
   *   **不是**状态胶囊那套（已过期）—— 胶囊说的是物品本身，筛选说的是筛哪一档。
   */
  filterTextValue(L){
    const db = core.getDB();
    let catName = L.all;
    if (this.catFilter !== "all"){
      const c = db.categories.filter(function(x){ return x.id === this.catFilter; }, this)[0];
      catName = c ? fmt.catName(c) : L.all;
    }
    const statusKey = { expired: "statExpired", expiring: "statExpiring", normal: "statNormal" };
    const stName = (this.statusFilter !== "all" && statusKey[this.statusFilter])
      ? L[statusKey[this.statusFilter]]
      : L.filterStatusAll;
    const txt = catName + " · " + (stName || L.filterStatusAll);
    return this.showHandled ? (txt + " · " + L.filterHandledOn) : txt;
  },

  /**
   * 「查看刚保存的物品」（F-02-AC-25）：进详情页看那件刚保存的东西。
   * ⚠️ **原筛选不动** —— 用户自己选的筛选不该被系统替他清掉。
   */
  onTapSaved(){
    const id = this.data.savedId;
    if (!id) return;
    wx.navigateTo({ url: "/pages/detail/index?id=" + id });
  },

  /** 追加一片列表（**分片**：首屏 20 条，之后每次 +20）。 */
  appendChunk(reset){
    if (reset) this.chunkAt = 0;
    const from = this.chunkAt || 0;
    const to = Math.min(from + CHUNK, this.allItems.length);
    const U = i18n.ns("unit");
    const L = i18n.ns("home");
    const slice = this.allItems.slice(from, to).map(function(it){
      const dp = fmt.remainParts(it.days, U);
      return {
        id: it.id,
        name: it.name,
        catName: fmt.catName({ id: it.cat, name: it.catName }),
        demo: it.demo === true,
        handled: !!it.handledAt,
        muted: !!(it.ackAt && !it.handledAt),
        num: dp.num,
        unit: dp.unit,
        status: it.status,
        statusLabel: L[fmt.statusKey(it.status)],
        source: this.sourceLabel(it, L),
        cls: it.status
      };
    }, this);
    this.chunkAt = to;
    // ⚠️ **r70 · 分片提示（§14.4 · UX-A-10）**：`hasMore` 算出来了**必须渲染出来**
    //   —— 否则用户以为列表就这么长（翻不到底 = 以为东西丢了）。
    //   ⚠️ **剩余件数 = 总数 - 已渲染到哪**（`to` 是已渲染的末尾下标）。
    //   ⚠️ **`{n}` 在这里用 `i18n.fmt()` 算好**（字典里的 `{n}` 不会被 WXML 替换）。
    const remaining = Math.max(0, this.allItems.length - to);
    this.setData({
      list: reset ? slice : this.data.list.concat(slice),
      hasMore: to < this.allItems.length,
      moreHint: to < this.allItems.length ? i18n.fmt(L.moreHint, { n: remaining }) : ""
    });
  },

  /** 到期日来源说明（§5.1 F1.4：保质期倒计时 / 开封后倒计时 / 到期日直填）。 */
  sourceLabel(it, L){
    if (it.directBased) return L.sourceDirect;
    if (it.openBased) return L.sourceOpen;
    return L.sourceShelf;
  },

  /** 滚到底 → 追加下一片。 */
  onReachBottom(){
    if (!this.data.hasMore) return;
    this.appendChunk(false);
  },

  /** 点分类 chip → 切分类筛选。 */
  onTapChip(e){
    const id = e.currentTarget.dataset.id;
    if (!id || id === this.catFilter) return;
    this.catFilter = id;
    track.track("filter_tap", { filter_type: "cat", filter_value: id });
    this.render();
  },

  /** 点统计卡 → 按状态筛选列表（再点一次取消）。 */
  onTapStat(e){
    const key = e.currentTarget.dataset.key;
    if (!key) return;
    if (this.statusFilter === key){
      this.statusFilter = "all";
      track.track("filter_clear", { from_filter: "status" });
    } else {
      this.statusFilter = key;
      track.track("filter_tap", { filter_type: "status", filter_value: key });
    }
    this.render();
  },

  /** 清除筛选（空态里的按钮）。 */
  onClearFilter(){
    this.catFilter = "all";
    this.statusFilter = "all";
    track.track("filter_clear", { from_filter: "cat" });
    this.render();
  },

  /** 点列表项 → 详情页。 */
  onTapItem(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/detail/index?id=" + id });
  },

  /** 点铃铛 → 提醒中心。 */
  onTapBell(){
    track.track("bell_click", { unread_count: core.unreadAlerts().length });
    wx.navigateTo({ url: "/pages/alert/index" });
  },

  /** 空态的「添加物品」按钮。 */
  onGoAdd(){
    wx.navigateTo({ url: "/pages/add/index?from=fab" });
  },

  /** 关闭「添加到我的小程序」引导条（落影子键，quiet 写）。 */
  onCloseFav(){
    storage.setFavHintOff(true);
    storage.savePrefsQuiet({ favHintOff: true });
    this.setData({ showFav: false });
  },

  /** 展开/收起「已处理」归档。 */
  onToggleHandled(){
    this.showHandled = !this.showHandled;
    this.render();
  }
});
