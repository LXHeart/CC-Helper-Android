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
    voiceOff: true
  },

  onLoad(){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.title");
    /** 待办数组放**页面实例**（不进 data）：几百条进 data 会拖慢渲染。 */
    this.tasks = [];
    /** 撤销状态（{taskId, generatedId, repeat, ts}）。 */
    this.undoState = null;
    this.undoTimer = null;
    this.noticeTimer = null;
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
      self.render();
      // ⚠️ **埋点只报条数**（不报标题 / 备注 / 到期日 —— 业务数据不出设备）。
      track.track("todo_home_view", { task_count: todo.pendingCount(self.tasks) });
    }).catch(function(){
      // ⚠️ **兜底也是错误态**（不是空态）—— 读盘链路自己坏了更不能装作「没有待办」。
      self.setData({ loading: false, loadError: true, empty: false, sections: [] });
    });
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
  render(){
    const L = i18n.ns("todo");
    const today = todo.todayISO();
    const g = todo.groupTasks(this.tasks, today);
    const tab = this.data.tab;
    const sections = [];
    const self = this;

    /** 一段（**数量为 0 的段不显示** —— F-02 §段落行为）。 */
    function push(key, title, list){
      if (!list.length) return;
      const items = list.map(function(t){ return rowOf(t, today, L, self.data.expandedId); });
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

    this.setData({
      loading: false,
      empty: this.tasks.length === 0,
      sections: sections,
      week: this.weekStrip(g, today),
      segEmpty: sections.length ? "" : (tab === "today" ? L.list.emptyToday : (tab === "later" ? L.list.emptyLater : L.list.emptyDone)),
      banner: banner,
      doneCount: doneTotal(this.tasks)
    });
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

  /** 新增待办（底部「+」）。 */
  onAdd(){
    wx.navigateTo({ url: "/pages/todo/add" });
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
    wx.navigateTo({ url: "/pages/todo/detail?id=" + id });
  },

  /**
   * 点勾选框 → **立即完成**（1 步，无确认弹窗 · F-03-AC-07）。
   * ⚠️ **已完成段的勾选框无任何效果**（F-03-AC-08）→ 那里只能走「取消完成」。
   */
  onToggle(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    const today = todo.todayISO();
    const res = todo.completeTask(this.tasks, id, today, Date.now());
    if (!res.ok) return;                       // 找不到 / 已完成 → 什么都不做
    this.tasks = res.tasks;
    // ⚠️ **repeat 无重复时上报 "none"**（数据模型里是空串 → 上报空串会落在枚举闭集外 → 被丢弃）。
    track.track("todo_task_complete", { repeat: res.task.repeat || "none" });
    // ⚠️ **立即从该段消失**（不等落盘：界面先给反馈，落盘失败再回滚并提示）。
    this.render();
    this.showUndo(res);
    if (res.generated){
      // ⚠️ **自动生成了下一条** → 顶部给一句提示（F-03-AC-04 / F-05-AC-01）。
      this.showNotice(i18n.fmt(i18n.ns("todo").list.generated, { name: res.generated.title }));
    }
    this.persist();
  },

  /**
   * 撤销完成（**5 秒窗口内** · F-03-AC-02）。
   * ⚠️ **自动生成的下一条一并撤销**（F-03-AC-06 / F-05-AC-02）。
   */
  onUndo(){
    const st = this.undoState;
    if (!st) return;
    const res = todo.undoComplete(this.tasks, st.taskId, st.generatedId);
    if (!res.ok) return;
    this.tasks = res.tasks;
    this.undoState = null;
    if (this.undoTimer) clearTimeout(this.undoTimer);
    this.setData({ undo: null });
    track.track("todo_task_undo", { repeat: st.repeat || "none" });
    // ⚠️ 撤销后**聚合提示条也要跟着回退**（F-04-AC-05）。
    this.render();
    this.persist();
  },

  /**
   * 「取消完成」（已完成段 → 回到未完成段，**按其 dueISO 归段** · F-03-AC-05）。
   */
  onUncomplete(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    const res = todo.uncompleteTask(this.tasks, id);
    if (!res.ok) return;
    this.tasks = res.tasks;
    // ⚠️ **切到它该在的那个 tab** → 用户看得见这条回到哪一段（原型同口径）。
    const st = todo.dueStatus(res.task.dueISO, todo.todayISO());
    this.setData({ expandedId: "", tab: st.status === "later" ? "later" : "today" });
    track.track("todo_task_undo", { repeat: res.task.repeat || "none" });
    this.render();
    this.persist();
  },

  /**
   * 「清除已完成」→ 二次确认 → 已完成段清空（**未完成条目不受影响** · F-02-AC-07）。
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
        self.persist();
      }
    });
  },

  /* ---------------- 内部 ---------------- */

  /** 按 id 找一条待办。 */
  find(id){
    for (const t of this.tasks){ if (t.id === id) return t; }
    return null;
  },

  /** 落盘（**失败必须提示且不假装成功** · F-07-AC-07）。 */
  persist(){
    const self = this;
    todoStore.save(this.tasks).then(function(ok){
      if (ok) return;
      wx.showToast({ title: i18n.ns("todo").toast.saveFailed, icon: "none", duration: 2000 });
      // ⚠️ 落盘失败 → **重新读一遍**（界面不许显示没存住的东西）。
      //   ⚠️ **重读也用 `loadState`**：读出来是「坏了」→ 走**错误态**，
      //   不能因为重读拿到空数组就显示成「没有待办」（那还是在说谎）。
      todoStore.loadState().then(function(res){
        if (todoStore.isReadError(res.state)){
          self.setData({ loadError: true, empty: false, sections: [] });
          return;
        }
        self.tasks = res.tasks || [];
        self.render();
      });
    });
  },

  /** 撤销条（**5 秒** · F-03-AC-02/03）。 */
  showUndo(res){
    const L = i18n.ns("todo");
    const self = this;
    this.undoState = {
      taskId: res.task.id,
      generatedId: res.generated ? res.generated.id : "",
      repeat: res.task.repeat || "none",
      ts: Date.now()
    };
    this.setData({ undo: { text: i18n.fmt(L.list.undoText, { name: res.task.title }) } });
    if (this.undoTimer) clearTimeout(this.undoTimer);
    // ⚠️ **超过 5 秒 → 撤销条消失，数据不回滚**（F-03-AC-03）。
    this.undoTimer = setTimeout(function(){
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
