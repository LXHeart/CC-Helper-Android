/**
 * P31 待办 · 列表（F-02 / F-03 / F-04 / F-05）
 * ============================================================================
 * **这一页只回答一个问题**：「现在该做什么」→ 三段分组 + 三个 tab。
 *
 * ⚠️ **一切判定走 L1**（`utils/todo.js`）：归段 / 排序 / 到期状态 / 重复的下一条
 *   / 完成与撤销 / 清除已完成 —— **页面层一律不自己算**。
 *   页面层只做三件事：① 把 L1 的结果**翻译成文案**；② 落盘；③ 记埋点。
 *
 * ⚠️ **列表不显示任何来源标记**（F-02-AC-10 / AC-11 · PRD §9.3 反馈 1）：
 *   「来自语音」「自动生成」**都不出现在条目行** → 条目行只有三样东西：
 *   标题 / 到期日文案 / 重复徽标。来源是**录入历史**，属于详情页（`L.source.*`）。
 *
 * ⚠️ **完成是 1 步**（F-03-AC-07）：点勾选框**立刻**从该段消失 + 底部撤销条（5 秒），
 *   **不弹确认框**（完成一气呵成；反复确认 = 摩擦）。
 *   - 有重复规则 → **自动生成下一条**（`source = repeat`），顶部提示「已生成下一条」；
 *   - 5 秒内撤销 → 条目**与自动生成的下一条一并**回到原状态（F-03-AC-06）；
 *   - 超过 5 秒 → 撤销条消失，**数据不回滚**（F-03-AC-03）。
 *
 * ⚠️ **加载态 ≠ 空态**：读盘未就绪只显示加载态；**一条待办都没有**才显示空态
 *   （空态**不塞示例数据** —— 陌生物品会让用户以为那是自己的 · F-02-AC-04）。
 *
 * ⚠️ **聚合提示条只有一条路径**（F-04）：N = 逾期 + 今天到期；**N = 0 就不显示**
 *   （不留空位）。⚠️ **不承诺「到点提醒 / 推送」**（F-04-AC-09）——
 *   提醒只有「打开时聚合提示」这一条路径。
 *
 * ⚠️ **逾期用中性琥珀色**（F-02-AC-05 / F-04-AC-08）：**不是危险红**
 *   （负面表达会让「随手记小事」变成压力）。
 *
 * ⚠️ **列表的到期日文案只显示月日**（不显示年份）：跨年的事靠排序与「逾期」文案
 *   区分就够了，行内塞年份会挤掉标题。
 */
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");
const track = require("../../utils/track.js");
const ai = require("../../utils/ai.js");
const todo = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");

/**
 * 一条待办 → 一行（**只翻译，不判断**）。
 * @param {object} t 待办条目
 * @param {string} today 今天（设备本地）
 * @param {object} L i18n 命名空间
 * @param {string} expandedId 当前展开的那条（已完成段的「取消完成」）
 */
function rowOf(t, today, L, expandedId){
  const st = todo.dueStatus(t.dueISO, today);
  let dueText = "";
  let dueCls = "";
  if (st.status === "overdue"){
    // ⚠️ **逾期文案只在这里出现**（中性琥珀色，样式由 .due.overdue 给）。
    dueText = i18n.fmt(L.due.overdue, { n: st.days });
    dueCls = "overdue";
  }else if (st.status === "today"){
    dueText = L.due.today;
    dueCls = "today";
  }else if (st.status === "later"){
    if (st.days === 1){
      dueText = L.due.tomorrow;
    }else{
      // ⚠️ **只显示月日**（不显示年份）。
      const p = String(t.dueISO || "").split("-");
      dueText = i18n.fmt(L.due.monthDay, { m: Number(p[1]), d: Number(p[2]) });
    }
  }
  const rk = todo.repeatLabelKey(t.repeat);
  return {
    id: t.id,
    title: t.title,
    dueText: dueText,
    dueCls: dueCls,
    // ⚠️ **重复徽标保留**（来源标记才去掉）—— F-02-AC-11：自动生成的下一条仍显示重复徽标。
    repeatText: rk ? (L.repeat[rk] || "") : "",
    done: t.done === true,
    expanded: t.id === expandedId
  };
}

/** 已完成条目数（**含 7 天窗口之外的** —— 「清除已完成」清的是全部）。 */
function doneTotal(tasks){
  let n = 0;
  for (const t of tasks){ if (t.done === true) n++; }
  return n;
}

/**
 * 星期几（**0 = 周日**）—— **纯算术**，不建 `Date` 对象。
 * ⚠️ **为什么不用 `new Date().getDay()`**（原型 / 农历页同款口径）：
 *   `Date` 的本地解析在时区边界上会差一天 → 与 L1 的 `addDaysISO`（按 UTC 日历算）不同源
 *   → 同一页里「日期数字」与「周几」可能对不上。
 *   → 这里走 L1 的 `dayDiffISO`（纯算术）+「1970-01-01 = 星期四」这条基准。
 * @param {string} iso "YYYY-MM-DD"
 * @returns {number} 0 = 周日 … 6 = 周六
 */
function weekdayOfISO(iso){
  const days = todo.dayDiffISO("1970-01-01", iso);
  return ((days + 4) % 7 + 7) % 7;
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** ⚠️ **读盘失败（数据损坏 / 版本不认识）→ 错误态**（F-07 异常表 / F-08 异常表）。
     *  **不是空态** —— 读不出来 ≠ 没有待办。 */
    loadError: false,
    /** 一条待办都没有 → 空态（**不塞示例数据**）。 */
    empty: false,
    /** 当前 tab：today / later / done。 */
    tab: "today",
    /** 聚合提示条（**N = 0 时为 null → 整条不显示**）。 */
    banner: null,
    /** 「已生成下一条」的一次性提示。 */
    notice: "",
    /** 当前 tab 的分段（[{key, title, items}]）。 */
    sections: [],
    /** 7 日日历条（C-4 · 前后各 3 天 + 今天，今天在正中间）。 */
    week: [],
    /** 当前 tab 一条都没有时的说明（**空态之外的另一种空**）。 */
    segEmpty: "",
    /** 撤销条（5 秒窗口内可见）。 */
    undo: null,
    /** 已完成段里当前展开的那一条。 */
    expandedId: "",
    /** 已完成条目总数（决定「清除已完成」是否显示）。 */
    doneCount: 0,
    /** 「已逾期」段是否高亮（从聚合提示条跳过来时闪一下 · F-04-AC-02）。 */
    flash: false,
    /** 语音入口是否置灰（**未配置识别密钥**）。 */
    voiceOff: true,
    /**
     * ⚠️ **筛选空态的出路**（F-02-AC-13 / D-203）：`""`（没有出路）/ `"later"` / `"done"`。
     *   → 「今天没有待办」但以后有安排 → 给「查看以后 ›」；
     *     仅已完成存在 → 给「查看已完成 ›」。
     */
    segGo: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.title");
    /** 待办数组放**页面实例**（不进 data）：几百条进 data 会拖慢渲染。 */
    this.tasks = [];
    this.savingTasks = new Set();
    /** 撤销状态（{taskId, generatedId, repeat, ts}）。 */
    this.undoState = null;
    this.undoTimer = null;
    this.noticeTimer = null;
    /** 回页面时要恢复的滚动位置（**去设置 / 进详情 / 进录入前记下**）。 */
    this.savedScrollTop = 0;
    this.refreshVoiceEntry();
  },

  onShow(){
    fmt.setNavTitle("todo.title");
    // ⚠️ **密钥可能在设置页被配好 / 取消** → 每次回页面都要重算置灰状态。
    this.refreshVoiceEntry();
    this.reload();
  },

  onUnload(){
    if (this.undoTimer) clearTimeout(this.undoTimer);
    if (this.noticeTimer) clearTimeout(this.noticeTimer);
    this.undoState = null;
    this._actionVersion = (this._actionVersion || 0) + 1;
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空待办」/「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：设置中心清空后会遍历页面栈调用本方法
   *   → **清空后旧撤销不得复活**（F-07-AC-10 / AC-14：「旧撤销不复活」）。
   * ⚠️ 本页的会话临时态 = **撤销上下文**（撤销条 + 撤销计时器）
   *   + **待办的会话草稿表**（BUG-QA2-2：草稿表在 `todoStore` 里 → **栈外**残留也一并作废）。
   *   （语音临时结果在 `globalData` → 由各自页面负责。）
   */
  invalidateSessionState(){
    if (this.undoTimer) clearTimeout(this.undoTimer);
    if (this.noticeTimer) clearTimeout(this.noticeTimer);
    this.undoTimer = null;
    this.noticeTimer = null;
    this.undoState = null;
    this._actionVersion = (this._actionVersion || 0) + 1;
    this.savingTasks.clear();
    // ⚠️ **会话草稿表**（模块级 · BUG-QA2-2）：清空待办后草稿必须一起作废 →
    //   否则「再进新建待办」还显示上一笔草稿（F-07-AC-10「草稿全清、新增空表」）。
    todoStore.clearDrafts();
    this.setData({ undo: null, notice: "", expandedId: "" });
  },

  /* ---------------- 渲染 ---------------- */

  /**
   * 读盘 + 渲染（**四态分流** · F-07 异常表 / F-08 异常表）。
   * ⚠️ **「读不出来」与「没有待办」必须分开**：
   *   读不出来却显示空态 → 用户以为待办没了 → **界面说谎**（PRD：「不静默清空」）。
   *   → 读盘状态**真的读不出来**时给**错误态 + 重试 / 清空出口**，**不显示空态**。
   * ⚠️ **r63 更正**：判据改成 `todoStore.isReadError(st)`，**不是** `st !== READ_OK` ——
   *   `READ_EMPTY`（本机没有待办 = 新设备首访的**正常态**）**不是错误** →
   *   旧写法让新用户第一次进待办看到「读取失败」（还把空列表写成错误态）。
   */
  reload(){
    const self = this;
    const L = i18n.ns("todo");
    todoStore.loadState().then(function(res){
      const st = res.state;
      if (todoStore.isReadError(st)){
        self.tasks = [];
        self.setData({
          loading: false,
          loadError: true,
          empty: false,
          sections: [],
          banner: null,
          segEmpty: "",
          doneCount: 0,
          undo: null
        });
        return;
      }
      self.setData({ loadError: false });
      self.tasks = res.tasks || [];
      // ⚠️ **保存后定位**（F-01-AC-17 / F-02 连续操作「不能因旧筛选把刚保存条目藏住」）：
      //   录入页保存成功后写了 `{id, tab}` → 本页**切到那条真正归属的 tab**。
      const hint = self.consumeLocate();
      if (hint && hint.tab && hint.tab !== self.data.tab){
        self.setData({ tab: hint.tab, expandedId: "", flash: false });
        // ⚠️ **跨 tab 要说明去了哪儿**（F-01 §进入与连续操作「改期跨tab时说明已移至何处」）。
        self.showNotice(hint.tab === "later" ? L.list.movedLater : L.list.movedToday);
      }
      self.render();
      // ⚠️ **返回保滚动**（F-02-AC-14 / AC-16 · F-07-AC-09 / AC-12）：
      //   去设置 / 进详情 / 进录入前记下的滚动位置，回来后放回原处。
      if (hint && hint.id) self.locateRow(hint.id);
      else self.restoreScroll();
      // ⚠️ **埋点只报条数**（不报标题 / 备注 / 到期日 —— 业务数据不出设备）。
      track.track("todo_home_view", { task_count: todo.pendingCount(self.tasks) });
    }).catch(function(){
      // ⚠️ **兜底也是错误态**（不是空态）—— 读盘链路自己坏了更不能装作「没有待办」。
      self.setData({ loading: false, loadError: true, empty: false, sections: [] });
    });
  },

  /**
   * 消费「保存后定位」的交接值（**录入页写 → 本页读**）。
   * ⚠️ **读完即清空**（不清 → 下次进页面会重复跳 tab）。
   * @returns {Object|null} `{id, tab}` 或 null
   */
  consumeLocate(){
    try{
      const app = (typeof getApp === "function") ? getApp() : null;
      const g = (app && app.globalData) ? app.globalData : null;
      if (!g || !g.todoLocate) return null;
      const hint = g.todoLocate;
      g.todoLocate = null;
      return hint;
    }catch(e){ return null; }
  },

  /**
   * **记下当前滚动位置**（离开本页前调用：去设置 / 进详情 / 进录入）。
   * ⚠️ **取不到就算了**（不阻断跳转）—— 滚动位置是体验优化，不是必需数据。
   */
  saveScroll(){
    const self = this;
    try{
      if (typeof wx.createSelectorQuery !== "function") return;
      const q = wx.createSelectorQuery();
      if (!q || typeof q.selectViewport !== "function") return;
      q.selectViewport().scrollOffset(function(res){
        self.savedScrollTop = (res && res.scrollTop) ? res.scrollTop : 0;
      }).exec();
    }catch(e){ /* 取不到就算了 */ }
  },

  /** **回到本页时恢复滚动位置**（普通返回保 tab 与锚点 · F-02-AC-14）。 */
  restoreScroll(){
    const top = this.savedScrollTop;
    if (!top) return;
    this.savedScrollTop = 0;
    try{
      if (typeof wx.pageScrollTo !== "function") return;
      wx.pageScrollTo({ scrollTop: top, duration: 0 });
    }catch(e){}
  },

  /**
   * **定位到某一条**（保存 / 改期后把新条滚进视野 · F-01 §进入与连续操作「定位新条」）。
   * ⚠️ 定位失败**不影响任何功能**（取不到元素就静默跳过）。
   * @param {string} id 条目 id
   */
  locateRow(id){
    if (!id) return;
    try{
      if (typeof wx.createSelectorQuery !== "function") return;
      const q = wx.createSelectorQuery();
      q.select("#td-row-" + id).boundingClientRect();
      q.selectViewport().scrollOffset();
      q.exec(function(res){
        const rect = res && res[0];
        const off = res && res[1];
        if (!rect || !off) return;
        if (typeof wx.pageScrollTo !== "function") return;
        wx.pageScrollTo({ scrollTop: off.scrollTop + rect.top - 96, duration: 200 });
      });
    }catch(e){}
  },

  /** 错误态的「重试」（**重新读一遍盘**）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    this.reload();
  },

  /**
   * 错误态的「清空待办」（F-07 异常表要求的**第二个出口** · 二次确认）。
   * ⚠️ **只清待办那一个 key** → 其他工具的数据、识别密钥都不受影响（F-07-AC-04）。
   */
  onClearBroken(){
    const L = i18n.ns("todo");
    const self = this;
    wx.showModal({
      title: L.list.clearBroken,
      content: L.list.clearBrokenConfirm,
      confirmText: L.list.clearBroken,
      cancelText: L.add.cancel,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;               // 取消 → 什么都不动
        todoStore.clear().then(function(ok){
          if (ok){
            // ⚠️ **清成功后必须让本次会话的临时态失效**（BUG-QA2-2 同类点）：
            //   撤销上下文（旧撤销会复活一条已被清掉的待办）+ 会话草稿表（模块级）
            //   → 与设置中心「清空待办」走**同一条失效链路**（同一个 `invalidateSessionState()`）。
            self.invalidateSessionState();
            self.setData({ loading: true, loadError: false });
            self.reload();
            return;
          }
          // ⚠️ **失败：提示 + 不假装成功**（待办还在库里 → 界面不说谎）。
          //   ⚠️ **这一条 toast 由页面弹**：`todo-store` 的 `clear()` **自己不弹**（它只 console.warn）
          //   → 与 `storage.commit()` 那条相反（存储层弹、页面不弹）→ **两套口径别混**。
          wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
        });
      }
    });
  },

  /**
   * 语音入口的置灰状态（**唯一判据 = 有没有识别密钥**）。
   * ⚠️ **待办不新增密钥设置项** —— 与保质期管家**共用同一份**（`ai.hasKey()`）。
   */
  refreshVoiceEntry(){
    this.setData({ voiceOff: !ai.hasKey() });
  },

  /**
   * **前后各 3 天 + 今天**的 7 日日历条（C-4）。
   * ⚠️ **口径必须与首页 / 总览页的 `weekStrip()` 逐字一致**（PRD §5.9 F9.2 块④）：
   *   ① 窗口 = `for (let off = -3; off <= 3; off++)`（今天在正中间）；
   *   ② 件数 = 按**到期日 `dueISO`** 精确分桶（**不按区间粗略包含** → 窗口外的不计入任何格）；
   *   ③ 计数行**优先显示件数**，没有件数时才用状态词（过去「已过」/ 今天「今天」/ 未来「—」）；
   *   ④ 状态词（「已过」/「将至」/「今天」）**必须进 `aria-label`**（虚线 / 删除线对读屏无效）。
   *
   * ⚠️ **数据来源 = `groupTasks()` 的三段**（`overdue` + `today` + `later`）：
   *   - `done` 段**不进这三段** → 已完成条目自动排除（不额外处理）；
   *   - `someday` 段**没有 `dueISO`** → 不落进任何一格；
   *   - `overdue` 段里只有**最近 3 天**的逾期会落进窗口 → 窗口外的**不计入**任何格。
   *
   * ⚠️ **日期算法全走 L1**（`utils/todo.js` 的 `addDaysISO` / `dayDiffISO`）
   *   —— 页面层**不自己建 `Date` 算日历**（`utils/core.js` 是零改动副本，不许动）。
   *
   * @param {object} g `todo.groupTasks()` 的分组结果
   * @param {string} today 今天（设备本地，ISO）
   * @returns {Array} 7 格（[{iso, day, wd, cnt, cls, aria}]）
   */
  weekStrip(g, today){
    const L = i18n.ns("todo");
    /** 三段合起来按 `dueISO` 精确分桶（**窗口外的自然落不进任何格**）。 */
    const due = g.overdue.concat(g.today, g.later);
    const days = [];
    for (let off = -3; off <= 3; off++){
      const iso = todo.addDaysISO(today, off);
      const isToday = off === 0;
      const isPast = off < 0;
      let count = 0;
      for (const t of due){ if (t.dueISO === iso) count++; }
      const state = isToday ? L.tdWeekStateToday : (isPast ? L.tdWeekStatePast : L.tdWeekStateFuture);
      const cnt = count
        ? i18n.fmt(L.tdWeekCount, { n: count })
        : (isPast ? L.tdWeekPastEmpty : (isToday ? L.tdWeekTodayEmpty : L.tdWeekFutureEmpty));
      const p = iso.split("-");
      days.push({
        iso: iso,
        day: Number(p[2]),
        wd: L.tdWeekDays[weekdayOfISO(iso)],
        cnt: cnt,
        cls: isToday ? "today" : (isPast ? "past" : "future"),
        aria: i18n.fmt(L.tdWeekAriaDate, { m: Number(p[1]), d: Number(p[2]) }) + " " + state + " " +
          (count ? i18n.fmt(L.tdWeekAriaCount, { n: count }) : L.tdWeekAriaNone)
      });
    }
    return days;
  },

  /** 把当前待办渲染成当前 tab 的分段（**归段与排序全走 L1**）。 */
  render(afterRender){
    const L = i18n.ns("todo");
    const today = todo.todayISO();
    const g = todo.groupTasks(this.tasks, today);
    const tab = this.data.tab;
    const sections = [];
    const self = this;

    /** 一段（**数量为 0 的段不显示** —— F-02 §段落行为）。 */
    function push(key, title, list){
      if (!list.length) return;
      const items = list.map(function(t){
        const row = rowOf(t, today, L, self.data.expandedId);
        row.saving = self.savingTasks.has(t.id);
        return row;
      });
      sections.push({ key: key, title: title, items: items, flash: key === "overdue" && self.data.flash });
    }

    if (tab === "today"){
      // ⚠️ **「今天」tab = 已逾期 + 今天到期 + 没定日期**（A-02：没定日期与今天同屏可见）。
      push("overdue", i18n.fmt(L.list.sectionOverdue, { n: g.overdue.length }), g.overdue);
      push("today", i18n.fmt(L.list.sectionToday, { n: g.today.length }), g.today);
      push("someday", i18n.fmt(L.list.sectionSomeday, { n: g.someday.length }), g.someday);
    }else if (tab === "later"){
      // ⚠️ 「以后」tab：按到期日升序（L1 已排好）。
      push("later", i18n.fmt(L.list.sectionLater, { n: g.later.length }), g.later);
    }else{
      // ⚠️ 「已完成」tab：**只显示最近 7 天完成的**（A-05 · L1 已过滤）。
      push("done", i18n.fmt(L.list.sectionDone, { n: g.done.length }), g.done);
    }

    // ⚠️ **N = 0 → 提示条整条不显示**（不留空位 · F-04-AC-03）。
    const n = todo.dueSoonCount(this.tasks, today);
    const banner = n > 0 ? { text: i18n.fmt(L.list.banner, { n: n }) } : null;

    // ⚠️ **筛选空态的出路**（F-02-AC-13 / D-203）：本 tab 一条都没有时，
    //   若别的 tab 有东西 → **必须给一条出路**（不许停在「今天没有待办」让人以为全库空了）。
    let segGo = "";
    if (!sections.length){
      const allDone = doneTotal(this.tasks);
      if (tab === "today"){
        if (g.later.length) segGo = "later";
        else if (allDone) segGo = "done";
      }else if (tab === "later"){
        if (allDone) segGo = "done";
      }else if (g.later.length){
        segGo = "later";
      }
    }

    this.setData({
      loading: false,
      empty: this.tasks.length === 0,
      sections: sections,
      week: this.weekStrip(g, today),
      segEmpty: sections.length ? "" : (tab === "today" ? L.list.emptyToday : (tab === "later" ? L.list.emptyLater : L.list.emptyDone)),
      segGo: segGo,
      banner: banner,
      doneCount: doneTotal(this.tasks)
    }, afterRender);
  },

  /* ---------------- 交互 ---------------- */

  /** 切 tab。 */
  onTab(e){
    const key = e.currentTarget.dataset.key;
    if (!key || key === this.data.tab) return;
    this.setData({ tab: key, expandedId: "", flash: false });
    this.render();
  },

  /**
   * 聚合提示条 → 切到「今天」tab 并高亮「已逾期」段（F-04-AC-02）。
   */
  onBanner(){
    this.setData({ tab: "today", flash: true, expandedId: "" });
    this.render();
  },

  /** 新增待办（**固定底部的「新建待办」**）。 */
  onAdd(){
    // ⚠️ **离开前记下滚动位置**（返回时放回原处 · F-02-AC-14）。
    this.saveScroll();
    wx.navigateTo({ url: "/pages/todo/add" });
  },

  /**
   * **「设置」入口**（D-204「显名设置」· F-02-AC-16 / F-07-AC-09 / AC-12）。
   * ⚠️ **落点唯一**：统一应用设置中心的**待办分组**（`?focus=todo`）——
   *   待办工具内部**不再有第二个设置入口**（D-210：设置只此一份）。
   * ⚠️ **返回保来源**：设置页是**压在列表之上**的一页（页面栈保活 · D-213 方案 A）
   *   → 返回时本列表的 tab / 滚动 / 草稿原样。
   */
  onGoSettings(){
    this.saveScroll();
    wx.navigateTo({ url: "/pages/settings/index?focus=todo" });
  },

  /** 筛选空态 → 「查看以后 ›」。 */
  onGoLater(){
    this.setData({ tab: "later", expandedId: "", flash: false });
    this.render();
  },

  /** 筛选空态 → 「查看已完成 ›」。 */
  onGoDone(){
    this.setData({ tab: "done", expandedId: "", flash: false });
    this.render();
  },

  /**
   * 语音入口（**未配密钥 → 不跳转、不申请麦克风、不发请求**）：
   *   配了 → 进语音页（**示例前置是硬前置** → 进页面先看示例，不直接开录）。
   */
  onVoice(){
    if (!ai.hasKey()){
      this.setData({ voiceOff: true });
      wx.showToast({ title: i18n.ns("todo").add.voiceNeedKeyHint, icon: "none", duration: 2000 });
      return;
    }
    wx.navigateTo({ url: "/pages/todo/capture?mode=voice" });
  },

  /**
   * 点条目：
   *   - 未完成 → 进详情页（标题超长单行省略，全文靠详情看 · F-02 §条目行）；
   *   - 已完成 → **就地展开**「取消完成」（F-03-AC-05）。
   */
  onRow(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    const t = this.find(id);
    if (!t) return;
    if (t.done === true){
      this.setData({ expandedId: this.data.expandedId === id ? "" : id });
      this.render();
      return;
    }
    // ⚠️ **离开前记下滚动位置**（返回时放回原处 · F-02-AC-14）。
    this.saveScroll();
    wx.navigateTo({ url: "/pages/todo/detail?id=" + id });
  },

  /**
   * 点勾选框 → **立即完成**（1 步，无确认弹窗 · F-03-AC-07）。
   * ⚠️ **已完成段的勾选框无任何效果**（F-03-AC-08）→ 那里只能走「取消完成」。
   */
  onToggle(e){
    const id = e.currentTarget.dataset.id;
    const task = this.find(id);
    if (!task || task.done || this.savingTasks.has(id)) return;
    if (this.undoTimer) clearTimeout(this.undoTimer);
    this.undoTimer = null;
    const undo = this.undoState = { taskId: id, committing: true };
    this.setData({ undo: { committing: true, text: i18n.ns("todo").add.saving } });
    const self = this;
    let committed;
    return this.persist(function(tasks){
      committed = todo.completeTask(tasks, id, todo.todayISO(), Date.now());
      if (!committed.ok) return null;
      return committed.tasks;
    }, function(){
      track.track("todo_task_complete", { repeat: committed.task.repeat || "none" });
      if (self.undoState !== undo) return;
      self.showUndo(committed, undo);
      if (committed.generated){
        self.showNotice(i18n.fmt(i18n.ns("todo").list.generated, { name: committed.generated.title }));
      }
    }, function(){
      if (self.undoState === undo){
        self.undoState = null;
        if (self.undoTimer) clearTimeout(self.undoTimer);
        self.setData({ undo: null });
      }
    }, id);
  },

  /**
   * 撤销完成（**5 秒窗口内** · F-03-AC-02）。
   * ⚠️ **自动生成的下一条一并撤销**（F-03-AC-06 / F-05-AC-02）。
   */
  onUndo(){
    const st = this.undoState;
    if (!st || st.committing || st.pending || Date.now() >= st.expiresAt) return;
    const task = this.find(st.taskId);
    if (!task || !task.done || this.savingTasks.has(st.taskId)) return;
    const self = this;
    st.pending = true;
    if (this.undoTimer) clearTimeout(this.undoTimer);
    this.undoTimer = null;
    const oldBar = this.data.undo;
    this.setData({ undo: { committing: true, text: i18n.ns("todo").add.saving } });
    return this.persist(function(tasks){
      if (!tasks.some(t => t.id === st.taskId && t.done)) return null;
      const current = todo.undoComplete(tasks, st.taskId, st.generatedId);
      return current.ok ? current.tasks : null;
    }, function(){
      track.track("todo_task_undo", { repeat: st.repeat || "none" });
      if (self.undoState !== st) return;
      self.undoState = null;
      self.setData({ undo: null });
      return self.revealRestoredTask(st.taskId);
    }, function(){
      if (self.undoState !== st) return;
      st.pending = false;
      self.setData({ undo: oldBar });
      self.armUndoTimer(st);
    }, st.taskId);
  },

  /**
   * 「取消完成」（已完成段 → 回到未完成段，**按其 dueISO 归段** · F-03-AC-05）。
   */
  onUncomplete(e){
    const id = e.currentTarget.dataset.id;
    const task = this.find(id);
    if (!task || !task.done || this.savingTasks.has(id)) return;
    return this.persist(function(tasks){
      if (!tasks.some(t => t.id === id && t.done)) return null;
      const current = todo.uncompleteTask(tasks, id);
      return current.ok ? current.tasks : null;
    }, () => {
      track.track("todo_task_undo", { repeat: this.find(id).repeat || "none" });
      if (this.undoState && this.undoState.taskId === id){
        clearTimeout(this.undoTimer);
        this.undoTimer = null;
        this.undoState = null;
        this.setData({ undo: null });
      }
      return this.revealRestoredTask(id);
    }, null, id);
  },

  revealRestoredTask(id){
    const target = this.find(id);
    const status = todo.dueStatus(target.dueISO, todo.todayISO()).status;
    this.setData({ tab: status === "later" ? "later" : "today", expandedId: "" });
    return () => this.locateRow(id);
  },

  /**
   * 「清除已完成」→ 二次确认 → 已完成段清空（**未完成条目不受影响** · F-02-AC-07）。
   * ⚠️ **清对应已删对象的撤销上下文**（F-07 §连续操作）：被删掉的那条若正是撤销条
   *   指向的那条 → **撤销条作废**（不许把已删的条目复活）。
   */
  onClearDone(){
    const n = doneTotal(this.tasks);
    if (!n) return;
    const L = i18n.ns("todo");
    const self = this;
    wx.showModal({
      title: L.list.clearDone,
      content: i18n.fmt(L.list.clearDoneConfirm, { n: n }),
      confirmText: L.add.confirm,
      cancelText: L.add.cancel,
      success: function(res){
        if (!res.confirm) return;               // 取消 → 什么都不动
        self.tasks = todo.clearDone(self.tasks);
        self.setData({ expandedId: "" });
        self.render();
        self.persist(function(tasks){ return todo.clearDone(tasks); });
      }
    });
  },

  /**
   * **撤销条指向的条目已不存在 → 撤销条作废**（不许复活已删的条目）。
   * ⚠️ 触发点：清除已完成 / 清空待办 / 会话态失效。
   */
  dropUndoIfGone(){
    const st = this.undoState;
    if (!st) return;
    if (this.find(st.taskId)) return;          // 还在 → 撤销条照旧
    if (this.undoTimer) clearTimeout(this.undoTimer);
    this.undoTimer = null;
    this.undoState = null;
    this.setData({ undo: null });
  },

  /* ---------------- 内部 ---------------- */

  /** 按 id 找一条待办。 */
  find(id){
    for (const t of this.tasks){ if (t.id === id) return t; }
    return null;
  },

  /** 落盘（**失败必须提示且不假装成功** · F-07-AC-07）。 */
  persist(action, onSuccess, onFailure, id){
    const self = this;
    const version = this._actionVersion;
    if (id){ this.savingTasks.add(id); this.render(); }
    return todoStore.mutate(action).then(function(result){
      if (version !== self._actionVersion) return result.ok;
      if (id) self.savingTasks.delete(id);
      if (result.ok){
        self.tasks = result.tasks;
        const afterRender = onSuccess && onSuccess();
        self.dropUndoIfGone();
        self.render(afterRender);
        return true;
      }
      if (onFailure) onFailure();
      const messages = i18n.ns("todo").toast;
      wx.showToast({ title: result.reason === "readFailed" ? messages.loadFailed : messages.saveFailed, icon: "none", duration: 2000 });
      if (id && result.reason === "saveFailed"){ self.render(); return false; }
      return todoStore.loadState().then(function(res){
        if (version !== self._actionVersion) return false;
        if (todoStore.isReadError(res.state)){
          self.setData({ loadError: true, empty: false, sections: [] });
          return false;
        }
        self.tasks = res.tasks;
        self.dropUndoIfGone();
        self.render();
        return false;
      });
    });
  },

  /** 撤销条（**5 秒** · F-03-AC-02/03）。 */
  showUndo(res, state){
    const L = i18n.ns("todo");
    Object.assign(state, {
      committing: false,
      generatedId: res.generated ? res.generated.id : "",
      repeat: res.task.repeat || "none",
    });
    this.setData({ undo: { text: i18n.fmt(L.list.undoText, { name: res.task.title }) } });
    this.armUndoTimer(this.undoState);
  },

  armUndoTimer(st){
    const self = this;
    st.expiresAt = Date.now() + todo.TODO_UNDO_MS;
    if (this.undoTimer) clearTimeout(this.undoTimer);
    // ⚠️ **超过 5 秒 → 撤销条消失，数据不回滚**（F-03-AC-03）。
    this.undoTimer = setTimeout(function(){
      if (self.undoState !== st || st.pending) return;
      self.undoTimer = null;
      self.undoState = null;
      self.setData({ undo: null });
    }, todo.TODO_UNDO_MS);
  },

  /** 一次性提示（「已生成下一条」）。 */
  showNotice(text){
    const self = this;
    this.setData({ notice: text });
    if (this.noticeTimer) clearTimeout(this.noticeTimer);
    this.noticeTimer = setTimeout(function(){ self.setData({ notice: "" }); }, 4000);
  }
});
