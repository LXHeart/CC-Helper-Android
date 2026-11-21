/**
 * P25 记账 · 首页（账目列表 · F-01）
 * ============================================================================
 * **这一页只回答两个问题**：「这个月花了多少 / 还剩多少」+「最近记了什么」。
 *
 * ⚠️ **口径全部走 L1**（`utils/ledger.js`）：金额换算 / 月份归集 / 分组 / 汇总
 *   **一律不自己算** —— 页面层自己算一遍 = 两套真相，改一边另一边就漂
 *   （F01-B2：汇总永远从账目列表现算，不缓存 → 不存在「汇总与明细对不上」）。
 *
 * ⚠️ **加载态 ≠ 空态 ≠ 错误态**（F-01-AC-02 / AC-09 · §14.5 DoD 47）：
 *   - 读盘未就绪 → 只显示**加载态**；
 *   - 读盘失败 → **错误态 + 重试**，**不许显示空态**
 *     （空态 = 「你没记过」，与「读不出来」不是一回事）；
 *   - 账目集合为空 → **空态**（**不展示汇总卡**：0 元不是信息 · F-01-AC-02）。
 *
 * ⚠️ **「空态」与「月内无数据」是两件事**（F-01-AC-03b）：
 *   - 集合为空（**从没记过**）→ 空态引导，**无汇总卡**；
 *   - 集合非空但**当月没有记录** → **汇总卡照常显示**（¥0.00）+「这个月还没有账目」。
 *   → 判据是**集合**（不是当月）→ 两条验收标准同时成立。
 *
 * ⚠️ **只显示当月**（F01-B1）：跨月浏览属统计页职责 → 往月入口**前置**到列表标题行
 *   （D-200：「本月明细 · N 笔」+「查看往月」在**列表之前** → 不必滚到尾部 · F-01-AC-11）。
 *
 * ⚠️ **摘要卡不绑跳转**（F01-B8 / F-01-AC-07 · D-200）：
 *   卡背景与卡里的金额**都不可点**；只有卡内那个明确的「查看统计」按钮能跳统计页
 *   （整卡隐式跳转 = 用户不知道自己跳到了哪）。
 *
 * ⚠️ **主次分明**（D-200）：「记一笔」是**整宽唯一主按钮**；
 *   「说一句」「拍一张」是**两个等宽次级按钮**（未配密钥 → 禁用 + 共享原因 + 去设置）。
 *
 * ⚠️ **来源标记**（B5.3 / F-01-AC-05）：**编辑过**的条目显示「已修改」，
 *   **不再显示**「来自语音 / 来自图片」（那会误导：这条已被改过）。
 *
 * ⚠️ **语音 / 识图入口按密钥解灰**（F-01-AC-06 · B4.1）：
 *   未配置识别密钥 → 入口**置灰**，点击**不申请麦克风、不弹选图、不跳转**。
 */
const core = require("../../utils/core.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const ledger = require("../../utils/ledger.js");
const ai = require("../../utils/ai.js");
const storage = require("../../utils/storage.js");

/**
 * 整数分 → 「符号 + 数字」两段（**符号单独一段**，页面里渲染成 `-¥12.30` 而不是 `¥-12.30`）。
 * @param {number} fen 整数分
 * @param {boolean} plus 是否给正数加「+」（**收入条目**用）
 * @returns {{sign:string, text:string}} `text` 是**不带符号**的 2 位小数
 */
function moneyParts(fen, plus){
  const t = ledger.formatFen(fen);
  if (t.charAt(0) === "-") return { sign: "-", text: t.slice(1) };
  return { sign: plus ? "+" : "", text: t };
}

/**
 * 主库这次启动是不是「读坏了」（**判据只有这一处** · F-01-AC-09）。
 * ⚠️ **为什么不能只看 `core.getDB()` 的形状**：主库损坏时 `app.js` 会**留副本 + 重置成空白**
 *   （DoD 20）→ 拿到的那份空库**结构完全合法** → 只看形状的话错误态**永远不可达**
 *   → 「读坏了」被显示成「还没有账目」= **界面说谎**（用户以为账没了）。
 * ⚠️ **判据必须落在这一处**：散在页面各处 → 改一处漏一处 → 守卫也咬不住。
 * @returns {boolean}
 */
function dbBroken(){
  const app = getApp();
  return !!(app && app.globalData && (app.globalData.corrupted || app.globalData.loadError));
}

/**
 * 日期 → 组标题（**标签口径由 L1 给**：组对象的 `key` 已是 `today`/`yesterday`/`date`/`dateWithYear`）。
 * @param {string} key L1 `groupByDate` 给的组标签键
 * @param {string} iso 该组的日期
 * @param {Object} L i18n 命名空间
 * @returns {string}
 */
function groupLabel(key, iso, L){
  if (key === "today") return L.dateLabel.today;
  if (key === "yesterday") return L.dateLabel.yesterday;
  const p = String(iso || "").split("-");
  if (p.length !== 3) return String(iso || "");
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (key === "dateWithYear") return i18n.fmt(L.dateLabel.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.dateLabel.date, { m: m, d: d });
}

/**
 * 账目 → 列表行（**展示口径全部来自 L1 与 i18n**）。
 * @param {Object} e 账目
 * @param {Object} L i18n 命名空间
 * @returns {Object}
 */
function entryView(e, L){
  const type = (e && e.type === ledger.LEDGER_TYPE_INCOME) ? ledger.LEDGER_TYPE_INCOME : ledger.LEDGER_TYPE_EXPENSE;
  const income = type === ledger.LEDGER_TYPE_INCOME;
  const money = moneyParts(Number(e.amountFen), income);
  // ⚠️ **分类 id 不在 16 类里**（数据异常）→ 归到兜底类照常显示，**不得整页报错**（F-01 异常表）。
  const rawCat = String((e && e.categoryId) || "");
  const known = ledger.isCategory(rawCat, type);
  const catId = known ? rawCat : ledger.defaultCategoryId(type);
  return {
    id: String((e && e.id) || ""),
    income: income,
    sign: money.sign,
    amountText: money.text,
    catName: L.cat[catId] || L.cat[ledger.defaultCategoryId(type)],
    note: String((e && e.note) || ""),
    // ⚠️ **编辑过 → 只显示「已修改」，不再显示来源**（B5.3 / F-01-AC-05）。
    badge: (e && e.edited)
      ? L.edited
      : (e && e.source === ledger.LEDGER_SOURCE_VOICE ? L.source.voice
        : (e && e.source === ledger.LEDGER_SOURCE_IMAGE ? L.source.image : "")),
    catInvalid: known ? "" : L.home.catInvalid
  };
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** 读盘失败（**错误态**，与空态严格区分 · F-01-AC-09）。 */
    loadError: false,
    /** 账目集合为空（**从没记过**）→ 空态（**不显示汇总卡** · F-01-AC-02）。 */
    empty: false,
    /** 集合非空但**当月没有记录** → 「这个月还没有账目」（**不是空态** · F-01-AC-03b）。 */
    monthEmpty: false,
    /** 汇总卡（**为 null → 整块不显示**）。 */
    summary: null,
    /** 摘要头显示的年月（**摘要要写明是哪个月** · D-200）。 */
    monthText: "",
    /** 按日期分组的账目（**只含当月**）。 */
    groups: [],
    /** 本月笔数（**列表标题行用** · D-200「本月明细 · N 笔」）。 */
    monthCountText: "",
    /** 语音 / 识图入口是否置灰（**唯一判据 = 有没有识别密钥**）。 */
    voiceOff: true,
    imageOff: true
  },

  onLoad(){
    this.setData({ L: i18n.ns("ledger") });
    fmt.setNavTitle("ledger.home.title");
    /** 本月账目条数（**埋点用**；只报数字，不报金额）。 */
    this.monthCount = 0;
    this.refreshEntryState();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  onShow(){
    fmt.setNavTitle("ledger.home.title");
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshEntryState();
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){
      self.render();
      // ⚠️ **埋点只报笔数**（§6.7）：金额是财务明细，**一个字都不许进上报字段**。
      track.track("ledger_home_view", { entry_count: self.monthCount });
    }).catch(function(){ self.setData({ loading: false, loadError: true }); });
  },

  /* ---------------- 渲染 ---------------- */

  /**
   * 语音 / 识图入口的置灰状态（**唯一判据 = 有没有识别密钥** · F-01-AC-06 · B4.1）。
   */
  refreshEntryState(){
    const off = !ai.hasKey();
    this.setData({ voiceOff: off, imageOff: off });
  },

  render(){
    const L = i18n.ns("ledger");
    let db = null;
    this.monthCount = 0;
    try{ db = core.getDB(); }catch(e){ db = null; }
    // ⚠️ **读盘失败 → 错误态**，不许落到空态（F-01-AC-09）。
    //   ⚠️ **r62 补真判据**：主库损坏时 `app.js` 会**留副本 + 重置成空白**（DoD 20）→
    //   此时 `core.getDB()` 拿到的是**重置后的空库**（结构完全合法）→
    //   → 只看结构的话，这一条**错误态永远不可达** → 损坏被显示成「还没有账目」= **界面说谎**
    //     （用户以为账没了，实际上是「读坏了」）→ 必须**看 `dbBroken()` 这条真判据**。
    const broken = dbBroken() || storage.getReadState().moduleErrors.ledgerEntries;
    if (broken || !db || (db.ledgerEntries !== undefined && db.ledgerEntries !== null && !Array.isArray(db.ledgerEntries)) || !ledger.isReadableEntries(db.ledgerEntries || [])){
      this.setData({ loading: false, loadError: true, empty: false, monthEmpty: false, summary: null, groups: [], monthCountText: "", monthText: "" });
      return;
    }
    const entries = Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];
    const today = ledger.todayISO();
    const mKey = ledger.monthKey(today);
    const monthList = ledger.monthEntries(entries, mKey);
    const hasAny = entries.length > 0;

    // —— 摘要头：**写明是哪个月**（D-200「浅纸摘要：明确当前年月」）——
    const monthText = i18n.fmt(L.monthLabel, { y: Number(mKey.slice(0, 4)), m: Number(mKey.slice(5, 7)) });

    // —— 汇总卡（**四者与逐条相加一致** → 一律走 `monthSummary` · F-01-AC-01）——
    let summary = null;
    if (hasAny){
      const s = ledger.monthSummary(entries, mKey);
      const exp = moneyParts(s.expenseFen, false);
      const inc = moneyParts(s.incomeFen, false);
      const bal = moneyParts(s.balanceFen, false);
      // ⚠️ **上月对比是中性表述**（F01-B1 / R-06）：**上月没支出** → 整行不显示
      //   （F-01-AC-16：判据是「上月支出 > 0」，不是「上月有笔数」——
      //   上月只有一笔收入时，写「上月支出 ¥0.00」既没用又占地方）。
      const prevKey = ledger.monthKey(ledger.addMonthsISO(today, -1));
      const prev = ledger.monthSummary(entries, prevKey);
      summary = {
        expenseText: exp.text,
        incomeText: inc.text,
        balanceSign: bal.sign,
        balanceText: bal.text,
        countText: i18n.fmt(L.home.countLabel, { n: s.count }),
        prevText: prev.expenseFen > 0
          ? i18n.fmt(L.home.prevMonth, { v: L.yuan + ledger.formatFen(prev.expenseFen) })
          : ""
      };
    }

    // —— 列表（**只显示当月**；按日期分组；组头 = 当日支出合计 + 笔数 · F-01-AC-03）——
    const groups = ledger.groupByDate(monthList, today).map(function(g){
      return {
        date: g.date,
        label: groupLabel(g.key, g.date, L),
        // ⚠️ **组头的金额是「当日支出合计」** → 标签与符号都取 i18n / L1。
        expenseText: L.type.expense + " " + L.yuan + ledger.formatFen(g.expenseFen),
        countText: i18n.fmt(L.home.countLabel, { n: g.count }),
        items: g.items.map(function(e){ return entryView(e, L); })
      };
    });

    const unknown = entries.filter(function(e){ return !ledger.isRealDate(e.date); });
    if (unknown.length) groups.push({
      date: "unknown", label: L.dateLabel.unknown, expenseText: L.home.correctDate,
      countText: i18n.fmt(L.home.countLabel, { n: unknown.length }),
      items: ledger.entryListOrder(unknown).map(function(e){ return entryView(e, L); })
    });

    // —— 往月入口（**前置到列表标题行** · D-200 / F-01-AC-11）——
    //   标题行「本月明细 · N 笔」+「查看往月」在**列表之前** →
    //   当月没账也能找历史（**不伪造历史月份**）。

    this.setData({
      loading: false,
      loadError: false,
      empty: !hasAny,
      monthEmpty: hasAny && monthList.length === 0,
      summary: summary,
      monthText: monthText,
      groups: groups,
      monthCountText: i18n.fmt(L.home.countLabel, { n: monthList.length })
    });
    this.monthCount = monthList.length;
  },

  /* ---------------- 交互 ---------------- */

  /** 手动记一笔（**全页唯一的强主行动**）。 */
  onAddManual(){ wx.navigateTo({ url: "/pages/ledger/add" }); },

  /**
   * 说一句（**未配密钥 → 不跳转、不申请麦克风、不发请求** · F-01-AC-06 / B4.1）。
   */
  onVoice(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true, imageOff: true });
      wx.showToast({ title: i18n.ns("ledger").home.needKey, icon: "none", duration: 2000 });
      return;
    }
    wx.navigateTo({ url: "/pages/ledger/capture?mode=voice" });
  },

  /**
   * 拍一张（**未配密钥 → 不跳转、不弹选图、不发请求** · F-01-AC-06 / B4.1）。
   */
  onImage(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true, imageOff: true });
      wx.showToast({ title: i18n.ns("ledger").home.needKey, icon: "none", duration: 2000 });
      return;
    }
    wx.navigateTo({ url: "/pages/ledger/capture?mode=image" });
  },

  /**
   * 缺密钥时的「去设置」→ **统一应用设置中心的「通用」组**（D-210 / T-project-004）。
   * ⚠️ **去设置不启动识别**（不申请麦克风、不弹选图）—— 只跳设置页（F-01-AC-06）。
   */
  onGoKeySetting(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /**
   * 统计入口（**只由摘要卡里那个明确的按钮触发** · F-01-AC-07 / F01-B8）。
   * ⚠️ **摘要卡本身与卡里的金额都不可点** → 整卡不绑跳转（隐式跳转 = 用户不知道自己跳了）。
   */
  onSummary(){ wx.navigateTo({ url: "/pages/ledger/stats" }); },

  /** 往月入口 → 统计页（**跨月浏览属统计页职责** · F01-B1）。 */
  onToStats(){ wx.navigateTo({ url: "/pages/ledger/stats" }); },

  /** 账目详情（**可编辑 / 删除** · F-01-AC-08）。 */
  onEntry(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/ledger/detail?id=" + id });
  },

  /** 记账设置（**T-project-004 · D-210**：进**统一应用设置中心**的「记账」分组，
   *  再由中心进入记账业务子页 —— 共用项只维护一份）。 */
  onSettings(){ wx.navigateTo({ url: "/pages/settings/index?focus=ledger" }); },

  /** 重试（读盘失败 → 重新读一遍，**不许显示空态**）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    return getApp().reloadData({ readOnly: true }).then(function(res){
      if (res.loadError){ self.setData({ loading: false, loadError: true }); return; }
      self.render();
    }).catch(function(){
      self.setData({ loading: false, loadError: true });
    });
  }
});
