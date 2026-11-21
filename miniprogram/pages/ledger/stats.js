/**
 * P28 记账 · 统计（**月度汇总 + 分类占比 + 近半年趋势 + 分类下钻** · F-05）
 * ============================================================================
 * **只给数据，不给结论**（F05-B8）：页面**不出现**「超支」「花费过多」这类评价性表述。
 *
 * ⚠️ **统计口径永远从账目列表现算**（F05-B1）：所有数字都来自 `utils/ledger.js`
 *   （`monthSummary` / `categoryShare` / `mergeCategoryShare` / `trendMonths`）→
 *   **页面层不自己算金额、占比、月份**（判据只有一份）。
 *   → 汇总卡与首页汇总卡**同源同口径**（F-05-AC-01）。
 *
 * ⚠️ **两个「其他」是不同层级**（F05-B4 / F-05-AC-15）：
 *   - 「其他支出」= 16 类里的**兜底分类**（真实分类 · 参与占比 · **可下钻**）；
 *   - 「其他（合并 N 类）」= 图表的**汇总桶**（第 6 名之后之和 · **不可下钻**）。
 *   → 二者**文案不同、配色也不同**（合并桶用一个**不在 16 类色板里**的暖灰）。
 *
 * ⚠️ **环形图的每一个扇区都能在附近找到对应说明**（F-05-AC-14）：
 *   前 5 类在**排行榜**里，合并桶在**合并说明行**里（该行**不可点**）。
 *
 * ⚠️ **中性措辞**（F-05-AC-12）：不写「超支」「花费过多」「花太多」。
 *
 * ⚠️ **逐月浏览 + 边界**（D-200 / D-201 · F-05-AC-07 / AC-08 / AC-13 / AC-18）：
 *   - **正常可浏览范围 = [全库最早有账月, 当前月]**；相邻目标月**越界就真正禁用**
 *     （不是点了才提示）→ **绝不静默跳月**；
 *   - 最早有账月被改走后仍停在那个月 → **保留原月与类型空态**，
 *     并给一个**显式**的「查看有账月份」出口（**收支类型不变**）；
 *   - **趋势 = 所选月 + 向前 5 个自然月**（不是设备当前月），并写明实际范围。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledger = require("../../utils/ledger.js");

/**
 * 16 类固定色板（**每类一色**；色值互不相同 → 排行榜的色点能一一对上）。
 * ⚠️ **合并桶的色不在这个表里**（F-05-AC-15：合并扇区与「其他支出」必须肉眼可区分）。
 */
const PALETTE = [
  "#2E7D5B", "#2C6E9B", "#C1662F", "#8A8A2E",
  "#6A4C9C", "#B3383C", "#D9A227", "#58B0A8",
  "#4F9E3E", "#B04C86", "#6B7A88", "#175E43",
  "#E08A2E", "#9A6BC4", "#1F7A8C", "#96A3AA"
];

/** 合并桶的配色（**暖灰**；刻意不同于色板里的任何一个分类色）。 */
const MERGED_COLOR = "#c3b8a8";

/** 分类 id → 配色（**按 `LEDGER_CATEGORIES` 的固定顺序**，颜色稳定不随排序漂移）。 */
const CAT_COLOR = (function(){
  const m = {};
  ledger.LEDGER_CATEGORIES.forEach(function(c, i){
    m[c.id] = PALETTE[i % PALETTE.length];
  });
  return m;
})();

/** 画布像素比。 */
function pixelRatio(){
  try{
    const info = wx.getWindowInfo ? wx.getWindowInfo() : wx.getSystemInfoSync();
    return (info && info.pixelRatio) || 1;
  }catch(e){ return 1; }
}

/** 金额 → 展示文本（**¥ + 两位小数**；格式化走 L1）。 */
function money(fen, L){
  return L.currency + ledger.formatFen(Number(fen) || 0);
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.4 A-04 / §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   **本条是全工程最严重的状态问题**：`.catch` 若置 `neverUsed:true`
     *   → 读盘失败时界面会断言「你从未记过账」→ 用户会**重新记一遍** → **污染真数据**。
     *   → 读盘失败只能进 `loadError`（**禁止**置 `neverUsed`）。
     */
    loadError: false,
    /** 从未记过账（**全空** → 不显示 0 值图表）。
     *  ⚠️ **只允许由 `entries.length === 0` 决定**（判据 D-6 / UX-A-09）
     *   —— **绝不**挂在读盘失败路径上。 */
    neverUsed: false,
    /** 当前月没有账目（**月内无数据**）。 */
    monthEmpty: false,
    /** 当前查看的月份（`YYYY-MM`）。 */
    monthKey: "",
    /** 月份标题（`{y} 年 {m} 月`）。 */
    monthTitle: "",
    /** 能否翻到上一个月（**越界就真正禁用** · D-201）。 */
    canPrev: false,
    /** 能否翻到下一个月（**不可翻到未来月** · F-05-AC-08）。 */
    canNext: false,
    /** 下一个月不可用的原因（`latest` = 已是最新月 / `out` = 更早的月份没有账目）。 */
    nextOff: "",
    /** 全库最早有账的月份（**D-201 边界判据**）。 */
    earliestKey: "",
    /**
     * ⚠️ **D-201 · 保留月的恢复出口**：
     *   最早有账月被改走后仍停在那个月 → 相邻月都在范围外 → **必须给显式恢复动作**
     *   （不许静默跳月 · C-012 修订1 R03 / F-05-AC-13 / F-05-AC-18）。
     */
    needsRecovery: false,
    /** 月度汇总卡。 */
    summary: null,
    /** 图表类型：expense / income。 */
    type: "expense",
    /** 类型切换项。 */
    typeOptions: [],
    /** 当前类型在这个月**没有账目**（该月有账、但不是这一类 · F-05-AC-16）。 */
    typeEmpty: false,
    /** 类型空态的标题（**带占位符 → 先格式化**）。 */
    typeEmptyTitleText: "",
    /** 类型空态的换向出口（**带占位符 → 先格式化**）。 */
    typeEmptyLinkText: "",
    /** 所选月无账时的空态标题（**带占位符 → 先格式化**）。 */
    monthEmptyTitleText: "",
    /** 环形图有没有数据。 */
    hasRing: false,
    /** 环形图扇区（**画环 + 命中判定**）。 */
    sectors: [],
    /** 环心的标签与金额。 */
    ringLabel: "",
    ringAmountText: "",
    /**
     * ⚠️ **VIS-WALK-⑤R**（建议级 · 「环心金额行宽紧贴环孔内缘」）：
     *   金额太长时**降一档字号**，免得顶到环的内缘（**不截断、不省略**）。
     */
    ringAmountLong: false,
    /** 排行榜（**本月有数据的全部类目**，按金额降序）。 */
    shares: [],
    /** 合并桶说明（**不可点**）。 */
    merged: null,
    /** 「其他支出」中性提示行。 */
    otherHint: "",
    /** 近 6 个月趋势（**所选月 + 向前 5 个自然月** · D-200）。 */
    trend: [],
    /** 趋势区标题（**带占位符 → 先格式化**）。 */
    trendTitleText: "",
    /** 趋势区说明。 */
    trendTotal: "",
    /** 趋势区实际范围（**写明 k = 千元** · F-05-AC-17）。 */
    trendRangeText: "",
    /** 趋势里所选月的**完整金额**（缩写之外的原文 · F-05-AC-17）。 */
    trendSelText: "",
    /** 分类下钻明细（**在本页内展开**，不新开路由）。 */
    drill: null
  },

  onLoad(){
    this.setData({ L: i18n.ns("ledger") });
    fmt.setNavTitle("ledger.stats.title");
    this.setData({ monthKey: ledger.monthKey(ledger.todayISO()) });
    // ⚠️ **当前下钻的分类**（返回时用来恢复分类条件 · F-01-AC-12 / F-05-AC-13）。
    this.drillCat = "";
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){ self.render(); return; }
    app.globalData.ready.then(function(){ self.render(); })
      // ⚠️ **r39 · 禁止置 `neverUsed:true`**（体验规范 §2.4 A-04 / 判据 D-6 / UX-A-09）：
      //   读盘失败**不是**「从未记过账」→ 置 `neverUsed` = 对用户说谎 = 用户会重记一遍 → 污染真数据。
      .catch(function(){ self.setData({ loading: false, loadError: true, neverUsed: false }); });
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true, neverUsed: false }); });
  },

  onShow(){
    fmt.setNavTitle("ledger.stats.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){ self.render(); return; }
    app.globalData.ready.then(function(){
      self.render();
      // ⚠️ 埋点：**只报「进入统计页」这件事**，不带任何金额。
      track.track("ledger_stats_view");
    }).catch(function(){ self.setData({ loading: false, loadError: true, neverUsed: false }); });
  },

  /* ---------------- 渲染 ---------------- */

  render(){
    if (getApp().globalData.loadError || storage.getReadState().moduleErrors.ledgerEntries){ this.setData({ loading: false, loadError: true, neverUsed: false }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    const L = i18n.ns("ledger");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    const entries = (db && Array.isArray(db.ledgerEntries)) ? db.ledgerEntries : [];
    if (!db || !ledger.isReadableEntries(db.ledgerEntries == null ? [] : db.ledgerEntries)){
      this.entries = [];
      this.setData({ loading: false, loadError: true, neverUsed: false, summary: null, shares: [], trend: [], drill: null, unknownEntries: [] });
      return;
    }
    this.setData({ unknownEntries: entries.filter(function(e){ return !ledger.isRealDate(e.date); }).map(function(e){
      const category = ledger.normalizeCategory(e.categoryId, e.type).id;
      return { id: e.id, category: L.cat[category], note: e.note || "", amountText: (e.type === "income" ? "+" : "-") + money(e.amountFen, L) };
    }) });
    this.entries = entries;
    const today = ledger.todayISO();
    const curKey = ledger.monthKey(today);
    let mKey = this.data.monthKey || curKey;
    if (!mKey) mKey = curKey;

    const type = this.data.type === ledger.LEDGER_TYPE_INCOME
      ? ledger.LEDGER_TYPE_INCOME : ledger.LEDGER_TYPE_EXPENSE;

    // —— 月份浏览边界（D-201 · F-05-AC-08）——
    //   **正常可浏览范围 = [全库最早有账月, 当前月]**；
    //   相邻目标月**不在范围内 → 箭头真正禁用**（不是点了才提示）。
    const earliest = earliestMonthKey(entries);
    const hasAny = entries.length > 0;
    const rangeMin = earliest || curKey;
    const prevKey = ledger.monthKey(ledger.addMonthsISO(mKey + "-01", -1));
    const nextKey = ledger.monthKey(ledger.addMonthsISO(mKey + "-01", 1));
    const canPrev = hasAny && prevKey >= rangeMin;
    const canNext = hasAny && nextKey <= curKey && nextKey >= rangeMin;
    // ⚠️ **停住了才给恢复出口**（下一月在范围外 → 走不到有账的月份 · D-201 / R03）。
    const needsRecovery = hasAny && nextKey < rangeMin;
    const monthTitle = i18n.fmt(L.monthLabel, { y: Number(mKey.slice(0, 4)), m: Number(mKey.slice(5, 7)) });

    // —— 汇总（**一律走 L1**）——
    const sum = ledger.monthSummary(entries, mKey);
    const monthEmpty = sum.count === 0;
    const mainFen = type === ledger.LEDGER_TYPE_INCOME ? sum.incomeFen : sum.expenseFen;
    const otherFen = type === ledger.LEDGER_TYPE_INCOME ? sum.expenseFen : sum.incomeFen;
    const otherLabel = type === ledger.LEDGER_TYPE_INCOME ? L.type.expense : L.type.income;
    // ⚠️ **历史月不写「本月」**（F-05-AC-12）：摘要头写明是哪个月，主值跟随当前类型。
    const summary = monthEmpty ? null : {
      mainLabel: type === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense,
      mainText: money(mainFen, L),
      otherLabel: otherLabel,
      otherText: money(otherFen, L),
      balanceText: money(sum.balanceFen, L),
      countText: i18n.fmt(L.stats.monthCount, { n: sum.count })
    };
    // ⚠️ **带占位符的文案必须先格式化再渲染**（直接渲染会显示成「{month}还没有账目」）。
    const monthEmptyTitleText = i18n.fmt(L.stats.monthEmptyTitle, { month: monthTitle });
    const otherType = type === ledger.LEDGER_TYPE_INCOME
      ? ledger.LEDGER_TYPE_EXPENSE : ledger.LEDGER_TYPE_INCOME;
    const otherTypeLabel = otherType === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense;
    const typeEmptyTitleText = i18n.fmt(L.stats.typeEmptyTitle, {
      month: monthTitle,
      type: type === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense
    });
    const typeEmptyLinkText = i18n.fmt(L.stats.typeEmptyLink, { other: otherTypeLabel });
    // ⚠️ **趋势区标题带占位符** → 必须先格式化（否则页面上会出现「近 6 个月{type}趋势」）。
    const trendTitleText = i18n.fmt(L.stats.trendTitle, {
      type: type === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense
    });

    // —— 分类占比（**默认只看支出**；切到收入才看收入占比）——
    const shares = ledger.categoryShare(entries, mKey, type);
    const split = ledger.mergeCategoryShare(shares);
    // ⚠️ **该月有账、但当前类型没有** → 类型空态（**分段仍然可见** · F-05-AC-16）。
    const typeEmpty = !monthEmpty && shares.length === 0;

    // —— 排行榜（**本月有数据的全部类目**；按金额降序 · F05-B5）——
    const rankRows = shares.map(function(r){
      return {
        id: r.categoryId,
        name: L.cat[r.categoryId] || r.categoryId,
        amountFen: r.amountFen,
        amountText: money(r.amountFen, L),
        percentText: (Number(r.percent) || 0).toFixed(1) + "%",
        pctWidth: String(Number(r.percent) || 0),
        color: CAT_COLOR[r.categoryId] || MERGED_COLOR
      };
    });

    // —— 环形图扇区（前 5 类 + 合并桶）——
    const sectors = split.top.map(function(r){
      return {
        id: r.categoryId,
        merged: false,
        percent: Number(r.percent) || 0,
        color: CAT_COLOR[r.categoryId] || MERGED_COLOR
      };
    });
    if (split.merged.count > 0){
      sectors.push({
        id: "",
        merged: true,
        percent: Number(split.merged.percent) || 0,
        color: MERGED_COLOR
      });
    }

    // —— 合并说明行（**占比 + 金额 + 被合并的类目名**；**不可点** · F-05-AC-14）——
    let merged = null;
    if (split.merged.count > 0){
      merged = {
        label: i18n.fmt(L.stats.mergedLabel, { n: split.merged.names.length }),
        percentText: (Number(split.merged.percent) || 0).toFixed(1) + "%",
        amountText: money(split.merged.amountFen, L),
        color: MERGED_COLOR,
        names: split.merged.names.map(function(id){ return L.cat[id] || id; })
      };
    }

    // —— 「其他支出」参与占比；**有 N 笔归在兜底类** → 中性提示行（F-05-AC-09）——
    const fallbackId = ledger.defaultCategoryId(type);
    let otherHint = "";
    shares.forEach(function(r){
      if (r.categoryId === fallbackId && r.count > 0){
        otherHint = i18n.fmt(L.stats.otherExpenseHint, { n: r.count, name: L.cat[fallbackId] || fallbackId });
      }
    });

    // —— 趋势（**所选月 + 向前 5 个自然月** · D-200 / F-05-AC-06）——
    //   ⚠️ **基准是所选月**（不是设备当前月）—— 看 1 月时趋势是 2025-08 ~ 2026-01。
    const trendRaw = ledger.trendMonths(entries, mKey + "-01");
    let maxFen = 0;
    trendRaw.forEach(function(t){
      const v = type === ledger.LEDGER_TYPE_INCOME ? t.incomeFen : t.expenseFen;
      if (v > maxFen) maxFen = v;
    });
    let trendSum = 0;
    const trend = trendRaw.map(function(t){
      const v = type === ledger.LEDGER_TYPE_INCOME ? t.incomeFen : t.expenseFen;
      trendSum += v;
      return {
        key: t.monthKey,
        label: i18n.fmt(L.stats.monthShort, { m: Number(t.monthKey.slice(5, 7)) }),
        height: maxFen > 0 ? String(Math.round(v * 100 / maxFen)) : "0",
        on: t.monthKey === mKey,
        valueText: trendValueText(v),
        amountText: money(v, L)
      };
    });
    // ⚠️ **趋势区要写明实际范围 + k = 千元**（F-05-AC-17），并给出所选月的完整金额。
    //   ⚠️ **两个月份标签先算好再进对象**（嵌套 `i18n.fmt` 会让占位符扫描器认不到键）。
    const trendFrom = trendRaw.length ? trendRaw[0].monthKey : mKey;
    const trendTo = trendRaw.length ? trendRaw[trendRaw.length - 1].monthKey : mKey;
    const trendFromLabel = i18n.fmt(L.monthLabel, { y: Number(trendFrom.slice(0, 4)), m: Number(trendFrom.slice(5, 7)) });
    const trendToLabel = i18n.fmt(L.monthLabel, { y: Number(trendTo.slice(0, 4)), m: Number(trendTo.slice(5, 7)) });
    const trendRangeText = i18n.fmt(L.stats.trendRange, { from: trendFromLabel, to: trendToLabel });
    const trendSelText = i18n.fmt(L.stats.trendMonthAmount, {
      month: monthTitle,
      type: type === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense,
      v: money(mainFen, L)
    });

    this.setData({
      loading: false,
      neverUsed: entries.length === 0,
      monthEmpty: monthEmpty,
      monthEmptyTitleText: monthEmptyTitleText,
      typeEmpty: typeEmpty,
      typeEmptyTitleText: typeEmptyTitleText,
      typeEmptyLinkText: typeEmptyLinkText,
      monthKey: mKey,
      monthTitle: monthTitle,
      canPrev: canPrev,
      canNext: canNext,
      nextOff: canNext ? "" : (nextKey > curKey ? "latest" : "out"),
      earliestKey: earliest,
      needsRecovery: needsRecovery,
      summary: summary,
      type: type,
      typeOptions: [
        { key: "expense", label: L.stats.switchExpense, on: type === ledger.LEDGER_TYPE_EXPENSE },
        { key: "income", label: L.stats.switchIncome, on: type === ledger.LEDGER_TYPE_INCOME }
      ],
      hasRing: sectors.length > 0,
      sectors: sectors,
      ringLabel: type === ledger.LEDGER_TYPE_INCOME ? L.type.income : L.type.expense,
      ringAmountText: money(mainFen, L),
      // ⚠️ **金额过长 → 降一档字号**（VIS-WALK-⑤R · 环心行宽贴内缘）。
      ringAmountLong: money(mainFen, L).length > 9,
      shares: rankRows,
      merged: merged,
      otherHint: otherHint,
      trend: trend,
      trendTitleText: trendTitleText,
      trendTotal: i18n.fmt(L.stats.trendTotal, { n: trendRaw.length, v: money(trendSum, L) }),
      trendRangeText: trendRangeText,
      trendSelText: trendSelText
    });

    // ⚠️ **分类下钻要恢复**（F-01-AC-12 / F-05-AC-13）：
    //   从下钻进详情 → 编辑/删除 → 返回时**月份 / 收支 / 分类三个条件都还在**，
    //   分类里的条目**按原筛选重算**（移出筛选的不残留）。
    if (this.drillCat) this.openDrill(this.drillCat);

    // ⚠️ **画布要等视图层更新完再取节点**（`wx:if` 刚翻成真时节点还没建好）→ nextTick。
    const self = this;
    if (sectors.length){
      if (typeof wx.nextTick === "function") wx.nextTick(function(){ self.drawRing(); });
      else this.drawRing();
    }
    else this.ringGeom = null;
  },

  /** 画环形图（**扇区角度由 L1 给的百分比换算** → 与显示的占比一致）。 */
  drawRing(){
    const sectors = this.data.sectors;
    if (!sectors || !sectors.length){ this.ringGeom = null; return; }
    const self = this;
    wx.createSelectorQuery().in(this).select("#ringCv").fields({ node: true, size: true }).exec(function(res){
      const item = res && res[0];
      if (!item || !item.node) return;
      const w = item.width || 240, h = item.height || 240;
      const dpr = pixelRatio();
      const cv = item.node;
      cv.width = Math.round(w * dpr);
      cv.height = Math.round(h * dpr);
      const ctx = cv.getContext("2d");
      ctx.scale(dpr, dpr);
      ctx.clearRect(0, 0, w, h);
      const cx = w / 2, cy = h / 2;
      const r = Math.max(20, Math.min(w, h) / 2 - 16);
      const lw = Math.max(10, Math.round(r * 0.3));
      const geom = [];
      let cum = 0;
      sectors.forEach(function(s){
        const sweep = (Number(s.percent) || 0) / 100 * Math.PI * 2;
        const a0 = cum - Math.PI / 2;
        const a1 = cum + sweep - Math.PI / 2;
        ctx.beginPath();
        ctx.arc(cx, cy, r, a0, a1);
        ctx.strokeStyle = s.color;
        ctx.lineWidth = lw;
        ctx.stroke();
        geom.push({ id: s.id, merged: s.merged, start: cum, end: cum + sweep });
        cum += sweep;
      });
      self.ringGeom = { cx: cx, cy: cy, r: r, lw: lw, sectors: geom };
    });
  },

  /* ---------------- 交互 ---------------- */

  /** 切换图表类型（**支出 / 收入**）。 */
  onType(e){
    const key = String(e.currentTarget.dataset.key || "");
    if (key !== ledger.LEDGER_TYPE_EXPENSE && key !== ledger.LEDGER_TYPE_INCOME) return;
    if (key === this.data.type) return;
    // ⚠️ **换类型 = 换条件** → 分类下钻不再成立（收起来，别留着上一类型的分类）。
    this.drillCat = "";
    this.setData({ type: key, drill: null });
    this.render();
  },

  /**
   * 往月（**`‹`**）。
   * ⚠️ **越界就真正禁用**（D-201 / F-05-AC-08）：不在 [最早有账月, 当前月] 范围内 →
   *   **不跳月**，只给一句实话。
   */
  onPrevMonth(){
    const L = i18n.ns("ledger");
    if (!this.data.canPrev){
      wx.showToast({ title: L.stats.noPrevMonth, icon: "none", duration: 1500 });
      return;
    }
    const base = String(this.data.monthKey || "") + "-01";
    const prev = ledger.addMonthsISO(base, -1);
    const key = ledger.monthKey(prev);
    if (!key) return;
    this.drillCat = "";
    this.setData({ monthKey: key });
    this.render();
  },

  /**
   * 往月（**`›`**；**不可翻到未来月** · F-05-AC-08；
   *   **也不可翻到最早有账月之前** · D-201 —— 相邻目标月越界就真正禁用）。
   */
  onNextMonth(){
    const L = i18n.ns("ledger");
    if (!this.data.canNext){
      const why = this.data.nextOff === "latest" ? L.stats.noNextMonth : L.stats.noNextOut;
      wx.showToast({ title: why, icon: "none", duration: 1500 });
      return;
    }
    const base = String(this.data.monthKey || "") + "-01";
    const next = ledger.addMonthsISO(base, 1);
    const key = ledger.monthKey(next);
    if (!key) return;
    this.drillCat = "";
    this.setData({ monthKey: key });
    this.render();
  },

  /**
   * ⚠️ **D-201 · 「查看有账月份」**（保留月的**显式**恢复出口）：
   *   → 跳到**全库最早有账月**的统计，**收支类型保持不变**
   *   （**不自动切到有账的类型** · F-05-AC-18：若那边只有支出，这里仍显示收入空态）。
   *   **绝不静默跳月**（用户必须自己点这个动作）。
   */
  onViewHasMonth(){
    const target = String(this.data.earliestKey || "");
    if (!target) return;
    this.drillCat = "";
    this.setData({ monthKey: target });
    this.render();
  },

  /** 点排行榜某项 → **在本页内展开**该分类本月全部账目（F-05-AC-05）。 */
  onDrill(e){
    const id = String(e.currentTarget.dataset.id || "");
    if (!id) return;
    this.openDrill(id);
  },

  /** 点环形图扇区 → 下钻（**合并桶不可下钻**）。 */
  onRingTouch(e){
    const g = this.ringGeom;
    if (!g || !g.sectors || !g.sectors.length) return;
    const t = (e.touches && e.touches[0]) || (e.changedTouches && e.changedTouches[0]);
    if (!t) return;
    const dx = t.x - g.cx, dy = t.y - g.cy;
    const dist = Math.sqrt(dx * dx + dy * dy);
    // ⚠️ **只在环带上才算命中**（点中心 / 点环外都不算）。
    if (Math.abs(dist - g.r) > g.lw) return;
    let rel = Math.atan2(dy, dx) + Math.PI / 2;
    if (rel < 0) rel += Math.PI * 2;
    for (let i = 0; i < g.sectors.length; i++){
      const s = g.sectors[i];
      if (rel < s.start || rel >= s.end) continue;
      // ⚠️ **合并桶不是分类 → 不可下钻**（F05-B5）。
      if (s.merged || !s.id) return;
      this.openDrill(s.id);
      return;
    }
  },

  /**
   * 展开某个分类本月全部账目（**在本页内**，不新开路由 · F-05-AC-04）。
   * ⚠️ **记住当前分类**（`this.drillCat`）→ 从详情返回时**分类条件还在**
   *   （F-01-AC-12 / F-05-AC-13：月份 / 收支 / 分类三个条件都保留）。
   */
  openDrill(categoryId){
    const L = i18n.ns("ledger");
    const entries = this.entries || [];
    const items = ledger.entryListOrder(
      ledger.monthEntries(entries, this.data.monthKey).filter(function(e){
        return e && e.categoryId === categoryId;
      })
    );
    // ⚠️ **金额一律取 L1 的口径**：合计用占比表里那一行的 `amountFen`（不自己求和）。
    let amountFen = 0;
    (this.data.shares || []).forEach(function(r){
      if (r.id === categoryId) amountFen = r.amountFen || 0;
    });
    const rows = items.map(function(e){
      return {
        id: e.id,
        dateText: dateText(e.date, L),
        noteText: e.note || "",
        amountText: money(e.amountFen, L)
      };
    });
    this.drillCat = categoryId;
    this.setData({
      drill: {
        title: i18n.fmt(L.stats.drillTitle, { name: L.cat[categoryId] || categoryId, v: money(amountFen, L) }),
        // ⚠️ **该分类在这个月没有账目**（比如刚把唯一一条改到别的月）→ **空态 + 返回统计**（F-01-AC-13）。
        empty: rows.length === 0,
        emptyText: i18n.fmt(L.stats.drillEmpty, { month: this.data.monthTitle }),
        items: rows
      }
    });
  },

  /** 收起下钻明细（**分类条件也一起清掉**）。 */
  onCloseDrill(){ this.drillCat = ""; this.setData({ drill: null }); },

  /** 下钻里的某一条 → **账目详情**（**来源标记为统计** → 删除后回统计，不回首页）。 */
  onDrillEntry(e){
    const id = String(e.currentTarget.dataset.id || "");
    if (!id) return;
    wx.navigateTo({ url: "/pages/ledger/detail?id=" + id + "&from=stats" });
  },

  /** 空态的「记一笔」。 */
  onAdd(){ wx.navigateTo({ url: "/pages/ledger/add" }); }
});

/** 日期 → 「{m} 月 {d} 日」/ 跨年时带年份（**走 i18n**）。 */
function dateText(iso, L){
  const s = String(iso || "");
  if (!ledger.isRealDate(s)) return "";
  const y = Number(s.slice(0, 4)), m = Number(s.slice(5, 7)), d = Number(s.slice(8, 10));
  const thisYear = String(ledger.todayISO()).slice(0, 4);
  if (String(y) !== thisYear) return i18n.fmt(L.dateLabel.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.dateLabel.date, { m: m, d: d });
}

/**
 * 全库**最早有账的月份**（`YYYY-MM`；**全库空 → 空串**）。
 * ⚠️ **判据 = 全库所有账目的业务日期**（不是当前所选月）→ D-201 的「最早月份边界」靠它。
 * ⚠️ **日期不可解析的记录不算**（那是脏数据，不该撑起一个「最早月份」）。
 * @param {Array} entries 全库账目
 * @returns {string}
 */
function earliestMonthKey(entries){
  let min = "";
  (entries || []).forEach(function(e){
    if (!e) return;
    const d = String(e.date || "");
    if (!ledger.isRealDate(d)) return;
    const k = d.slice(0, 7);
    if (!min || k < min) min = k;
  });
  return min;
}

/**
 * 分 → 趋势柱上的缩写（**k = 千元** · F-05-AC-17）。
 * ⚠️ **1 元 = 0.01 k** —— 1200 元 → `1.2k`（**不是 `12k`**）。
 * @param {number} fen 整数分
 * @returns {string} 空串 = 这一格没有金额（不画假柱）
 */
function trendValueText(fen){
  const yuan = (Number(fen) || 0) / 100;
  if (yuan >= 1000) return (yuan / 1000).toFixed(1) + "k";
  if (!yuan) return "";
  return yuan.toFixed(yuan % 1 ? 2 : 0);
}
