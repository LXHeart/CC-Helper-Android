/**
 * P34 待办 · 详情（F-02 / F-03）
 * ============================================================================
 * **看 + 改 + 完 + 删**：标题 / 到期日 / 重复 / 备注 / **来源行**。
 *
 * ⚠️ **来源没消失，只是换了位置**（F-02-AC-12）：列表里不显示任何来源标记，
 *   但详情页**必须有**「来源」行（「来自语音」/「自动生成」/「手动输入」）。
 *
 * ⚠️ **判定一律走 L1**（`utils/todo.js`）：归段 / 下一条到期日 / 重复 / 导出
 *   **都不在页面层自己算** —— 页面层自己算一遍 = 两套真相，改一边另一边就漂。
 *   页面层只做「读出来 → 摆上去」「点一下 → 调 L1 → 落盘」。
 *
 * ⚠️ **落盘失败必须提示且不假装成功**（F-07-AC-07）：`todoStore.save` 返回 false
 *   → 提示「保存失败，请重试」→ **界面不显示已完成**。
 *
 * ⚠️ **删除走二次确认**（确认框必须写明「删除后无法恢复」· 一期无回收站），
 *   删除成功后**回列表**（列表 / 首页都在 `onShow` 里重新读库现算 → 不会残留）。
 */
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const todo = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");

/**
 * 重复规则 → 显示名（**四档判定走 L1 的 `repeatLabelKey`** · 页面层不自己判）。
 * @param {string} repeat
 * @param {Object} L
 * @returns {string}
 */
function repeatText(repeat, L){
  const key = todo.repeatLabelKey(repeat);
  if (!key) return L.add.repeatNone;
  return L.repeat[key] || L.add.repeatNone;
}

/**
 * 到期日 → 完整日期（**带年份** → 跨年的那天不会看错 · 详情页与列表的口径不同）。
 * ⚠️ 命名空间的**占位符闭集只有 {n}{m}{d}{name}**（L1 单测钉死）→ 这里 {n}=年 · {m}=月 · {d}=日。
 * @param {string} iso "YYYY-MM-DD"
 * @param {Object} L
 * @returns {string}
 */
function dueText(iso, L){
  if (!todo.isRealDate(iso)) return "";
  const p = String(iso).split("-");
  return i18n.fmt(L.due.fullDate, { n: Number(p[0]), m: Number(p[1]), d: Number(p[2]) });
}

/**
 * 时间戳 → 本地日期（**设备本地时区**；入参是 ISO 串）。
 * ⚠️ **只到日**（不显示时刻）：已完成窗口（L1 的 `localDateOf`）本来就是按自然日算的。
 * @param {string} ts ISO 时间戳
 * @param {Object} L
 * @returns {string}
 */
function dateText(ts, L){
  if (!ts) return "";
  const d = new Date(ts);
  if (isNaN(d.getTime())) return "";
  return i18n.fmt(L.due.fullDate, { n: d.getFullYear(), m: d.getMonth() + 1, d: d.getDate() });
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** 条目已不存在（被删了 / id 不对）。 */
    notFound: false,
    /** 条目内容（**视图模型**：已换算好的文案，WXML 只做取值）。 */
    task: null,
    /** 写盘中（防重复点击）。 */
    saving: false
  },

  onLoad(query){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.detail.title");
    this.taskId = (query && query.id) || "";
    this.load();
  },

  onShow(){
    fmt.setNavTitle("todo.detail.title");
    // ⚠️ 每次回页都**重新读库**（编辑完 / 别的页改过 → 详情页必须跟得上）。
    this.load();
  },

  /** 读盘 → 找条目 → 摆上去。 */
  load(){
    const self = this;
    // ⚠️ **用四态那一版**（r62 自审修的真缺陷）：宽容版 `load()` 在读不出来时返回 `[]`
    //   → 详情页会显示「该待办已被删除」→ **说谎**（数据可能还在设备上，只是读不出来）。
    // ⚠️ **r63 更正**：判据用 `todoStore.isReadError(res.state)`，**不是** `state !== READ_OK` ——
    //   `READ_EMPTY`（本机没有待办）→ 那条**确实不存在** → 如实显示「已不在」，
    //   而不是谎称「读取失败」（旧写法把「没有」当成「读不出来」）。
    todoStore.loadState().then(function(res){
      if (todoStore.isReadError(res.state)){
        // ⚠️ **真的读不出来 ≠ 那条被删了** → 如实说「读取失败」并回列表
        //   （列表页有**错误态 + 重试 / 清空出口** → 用户在那儿有路走）。
        wx.showToast({ title: i18n.ns("todo").toast.loadFailed, icon: "none", duration: 2000 });
        self.setData({ loading: false });
        self.goList();
        return;
      }
      self.render(res.tasks || []);
    }).catch(function(){
      self.setData({ loading: false, notFound: true, task: null });
    });
  },

  /** 渲染（**找不到 → 显示「已不在」+ 回列表出口，不崩**）。 */
  render(tasks){
    const L = i18n.ns("todo");
    let found = null;
    for (let i = 0; i < tasks.length; i++){
      if (tasks[i] && tasks[i].id === this.taskId){ found = tasks[i]; break; }
    }
    if (!found){
      this.setData({ loading: false, notFound: true, task: null });
      return;
    }
    this.setData({
      loading: false,
      notFound: false,
      task: {
        id: found.id,
        title: found.title,
        dueText: found.dueISO ? dueText(found.dueISO, L) : L.due.none,
        repeatText: repeatText(found.repeat, L),
        sourceText: L.source[found.source] || L.source.manual,
        note: found.note || "",
        done: found.done === true,
        doneAtText: dateText(found.doneAt, L),
        createdAtText: dateText(found.createdAt, L)
      }
    });
  },

  /* ---------------- 动作 ---------------- */

  /**
   * 标记完成（**1 步、无确认弹窗** · F-03-AC-07）。
   * ⚠️ **有重复规则 → 自动生成下一条**（`source = repeat` · F-03-AC-04）：
   *   下一条的到期日**由 L1 的 `completeTask` 算**（页面层不自己算）。
   */
  onComplete(){
    const L = i18n.ns("todo");
    const self = this;
    if (this.data.saving) return;
    const today = todo.todayISO();
    // ⚠️ **写路径必须走 `todoStore.mutate()`**（r62 自审修的真缺陷）：
    //   宽容版 `load()` 在读不出来时返回 `[]` → 写回去 = **把其余待办整份覆盖掉**。
    let r = null;
    todoStore.mutate(function(tasks){
      const res = todo.completeTask(tasks, self.taskId, today, Date.now());
      if (!res.ok) return null;               // 找不到 / 已完成 → 不写
      r = res;
      return res.tasks;
    }).then(function(out){
      if (!out.ok){
        // ⚠️ **找不到那条 → 什么都不做**（与原行为一致，不打扰用户）
        if (out.reason === "notFound") return;
        // ⚠️ **读不出来 → 一条都没写**；写失败 → 界面不显示已完成（F-07-AC-07）。
        const msg = (out.reason === "readFailed") ? L.toast.loadFailed : L.toast.saveFailed;
        wx.showToast({ title: msg, icon: "none", duration: 2000 });
        return;
      }
      // ⚠️ 埋点只报「重复规则」（**不报标题 / 备注 / 到期日**）。
      track.track("todo_task_complete", { repeat: r.task.repeat || "none" });
      const msg = r.generated ? i18n.fmt(L.list.generated, { name: r.task.title }) : L.toast.done;
      wx.showToast({ title: msg, icon: "none", duration: 2000 });
      self.render(out.tasks);
    }).catch(function(){
      wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
    });
  },

  /**
   * 取消完成（**已完成 → 未完成**；按其 `dueISO` 归段 · F-03-AC-05）。
   * ⚠️ 与「撤销完成」是同一件事（没有 5 秒窗口）→ 走 `todo_task_undo` 埋点。
   */
  onUncomplete(){
    const L = i18n.ns("todo");
    const self = this;
    if (this.data.saving) return;
    // ⚠️ **写路径必须走 `todoStore.mutate()`**（读不出来时**不写** → 不覆盖其余待办）。
    let r = null;
    todoStore.mutate(function(tasks){
      const res = todo.uncompleteTask(tasks, self.taskId);
      if (!res.ok) return null;               // 找不到 → 不写
      r = res;
      return res.tasks;
    }).then(function(out){
      if (!out.ok){
        if (out.reason === "notFound") return;
        const msg = (out.reason === "readFailed") ? L.toast.loadFailed : L.toast.saveFailed;
        wx.showToast({ title: msg, icon: "none", duration: 2000 });
        return;
      }
      track.track("todo_task_undo", { repeat: r.task.repeat || "none" });
      wx.showToast({ title: L.toast.undone, icon: "none", duration: 2000 });
      self.render(out.tasks);
    }).catch(function(){
      wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
    });
  },

  /** 编辑（**复用录入页** · `/pages/todo/add?id=`）。 */
  onEdit(){
    if (!this.taskId) return;
    wx.navigateTo({ url: "/pages/todo/add?id=" + this.taskId });
  },

  /**
   * 删除（**二次确认** · 一期无回收站 → 确认框必须写明「无法恢复」）。
   * ⚠️ 删除成功后**回列表**（列表在 `onShow` 里重新读库 → 不会残留这一条）。
   */
  onDelete(){
    const L = i18n.ns("todo");
    const self = this;
    const id = this.taskId;
    wx.showModal({
      title: L.detail.delete,
      content: i18n.fmt(L.detail.deleteConfirm, { name: (this.data.task && this.data.task.title) || "" }),
      confirmText: L.detail.delete,
      cancelText: L.add.cancel,
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;                 // ⚠️ 取消 → 条目仍在
        // ⚠️ **写路径必须走 `todoStore.mutate()`**（r62 自审修的真缺陷）：
        //   宽容版 `load()` 在读不出来时返回 `[]` → `save([])` = **把其余待办整份覆盖掉**
        //   （用户只是删了**一条** → 结果全没了）→ 违反 PRD「不静默清空」。
        todoStore.mutate(function(tasks){
          return tasks.filter(function(t){ return !t || t.id !== id; });
        }).then(function(out){
          if (out.ok){
            track.track("todo_task_delete");
            wx.showToast({ title: L.detail.deleted, icon: "none", duration: 2000 });
            self.goList();
            return;
          }
          // ⚠️ **失败：提示 + 不假装成功**（条目仍在库里 → 界面不说谎）。
          //   ⚠️ **读不出来 → 一条都没写**（其余待办原封不动）。
          const msg = (out.reason === "readFailed") ? L.toast.loadFailed : L.toast.saveFailed;
          wx.showToast({ title: msg, icon: "none", duration: 2000 });
        }).catch(function(){
          wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
        });
      }
    });
  },

  /** 回列表。 */
  goList(){
    if (getCurrentPages().length > 1) wx.navigateBack();
    else wx.reLaunch({ url: "/pages/todo/index" });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空待办」/「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空后本页显示的条目**已经不存在** →
   *   必须**当场作废**（不许继续显示一条已被清掉的待办 · F-07-AC-10 / AC-14）。
   */
  invalidateSessionState(){
    this.setData({ loading: false, notFound: true, task: null, saving: false });
  }
});
