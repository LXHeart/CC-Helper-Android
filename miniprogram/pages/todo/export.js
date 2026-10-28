/**
 * P35 待办 · 导出与清理（F-07）
 * ============================================================================
 * **三件事**：导出 JSON（复制到剪贴板）/ 清除已完成 / 清空待办。
 *
 * ⚠️ **导出内容与本地存储同构**（F-07-AC-05）：**用 L1 的 `exportTasksJSON` 生成**，
 *   **不自己拼 JSON** → 不存在「导出格式」与「存储格式」两套字段名。
 * ⚠️ **导出内容不含**识别密钥、默认工具、其他工具的数据、设备标识（F-07-AC-08）：
 *   本页只读**待办那一个 storage key** → 结构上就进不了别的东西。
 *
 * ⚠️ **待办的存储键是独立的**（`utils/todo-store.js` 的独立 key）→
 *   「清空待办」**不动**其他工具的数据，**也不清除识别密钥**（F-07-AC-04）。
 *
 * ⚠️ **失败必须提示且不假装成功**（F-07-AC-07）：`todoStore.save` 返回 false →
 *   提示「保存失败，请重试」→ **界面不显示已清空 / 已清除**。
 *
 * ⚠️ **清理类操作都走二次确认**（F-07）：清空提示必须写明「无法恢复」。
 */
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const todo = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态（**不是空态**）。 */
    loading: true,
    /** ⚠️ **读盘失败 → 错误态**（F-07 异常表 / F-08 异常表）：**不是「0 条」**。
     *  「读不出来」显示成「本机有 0 条待办」= 界面说谎。 */
    loadError: false,
    /** 本机条数（**已 fmt**，WXML 只做取值）。 */
    countText: "",
    /** 有没有待办（**没有 → 不给导出出口**）。 */
    hasTasks: false,
    /** 已完成条数（**清除已完成的确认框要用**）。 */
    doneCount: 0,
    /** 总条数（**清空的确认框要用**）。 */
    totalCount: 0,
    /** 写盘中（防重复点击）。 */
    saving: false
  },

  onLoad(){
    this.setData({ L: i18n.ns("todo") });
    fmt.setNavTitle("todo.export.title");
    this.load();
  },

  onShow(){
    fmt.setNavTitle("todo.export.title");
    this.load();
  },

  /**
   * 读盘 → 算条数（**已完成条数单独数** —— 列表页只看最近 7 天，这里数全部）。
   * ⚠️ **四态分流**（F-07 异常表）：读盘状态**真的读不出来**（corrupted / badVersion）→ **错误态 + 重试**，
   *   **不显示「本机有 0 条待办」**（那是在说谎：数据可能还在，只是读不出来）。
   * ⚠️ **r63 更正**：判据用 `todoStore.isReadError(res.state)`，**不是** `res.state !== READ_OK` ——
   *   `READ_EMPTY`（本机没有待办）是**正常态** → 导出页该显示「本机有 0 条待办」，
   *   而不是「读取失败」（旧写法让新设备上导出页一进去就是错误态）。
   */
  load(){
    const L = i18n.ns("todo");
    const self = this;
    todoStore.loadState().then(function(res){
      if (todoStore.isReadError(res.state)){
        self.setData({
          loading: false,
          loadError: true,
          countText: "",
          hasTasks: false,
          doneCount: 0,
          totalCount: 0
        });
        return;
      }
      const tasks = res.tasks || [];
      let done = 0;
      for (let i = 0; i < tasks.length; i++){
        if (tasks[i] && tasks[i].done === true) done++;
      }
      const countText = done > 0
        ? i18n.fmt(L.export.countWithDone, { n: tasks.length, m: done })
        : i18n.fmt(L.export.count, { n: tasks.length });
      self.setData({
        loading: false,
        loadError: false,
        countText: countText,
        hasTasks: tasks.length > 0,
        doneCount: done,
        totalCount: tasks.length
      });
    }).catch(function(){
      self.setData({ loading: false, loadError: true, countText: "", hasTasks: false, doneCount: 0, totalCount: 0 });
    });
  },

  /** 错误态的「重试」（**重新读一遍盘**）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    this.load();
  },

  /* ---------------- 导出 ---------------- */

  /**
   * 点「导出待办 JSON」→ **弹出操作选择**（F-07：点导出 → 选怎么带走）。
   * ⚠️ **没有待办 → 不给出口**（直接提示「还没有待办可以导出」）。
   */
  onExport(){
    const L = i18n.ns("todo");
    if (!this.data.hasTasks){
      wx.showToast({ title: L.export.empty, icon: "none", duration: 2000 });
      return;
    }
    wx.showActionSheet({
      itemList: [L.export.copy],
      success: function(res){ if (res.tapIndex === 0) this.onCopy(); }.bind(this),
      fail: function(){ /* 用户取消 → 什么都不做 */ }
    });
  },

  /**
   * 复制到剪贴板（**剪贴板是隐私接口** → 必须先过隐私授权）。
   * ⚠️ 隐私授权拿不到 → **如实提示失败**，不给「分享文件」这种不存在的出口。
   */
  onCopy(){
    const L = i18n.ns("todo");
    const self = this;
    try{
      wx.requirePrivacyAuthorize({
        success: function(){ self.copyExport(); },
        fail: function(){
          wx.showToast({ title: L.export.copyFailedRetry, icon: "none", duration: 2000 });
        }
      });
    }catch(e){
      // 基础库过低（没有这个接口）→ 直接复制，失败仍走 copyExport 里的失败分支。
      this.copyExport();
    }
  },

  /** 真正写剪贴板（**内容由 L1 的 `exportTasksJSON` 生成** · 不自己拼 JSON）。 */
  copyExport(){
    const L = i18n.ns("todo");
    // ⚠️ **用四态那一版**：读不出来时**不导出**（导出空 JSON + 弹「已复制」= 骗用户「导出了 0 条」）。
    // ⚠️ **r63 更正**：`READ_EMPTY`（本机没有待办）**不是**读不出来 → **允许导出 0 条**
    //   （导出空数组是**如实**的；旧写法会让新设备上导出永远失败）。
    todoStore.loadState().then(function(res){
      if (todoStore.isReadError(res.state)){
        wx.showToast({ title: L.toast.loadFailed, icon: "none", duration: 2000 });
        return;
      }
      const tasks = res.tasks || [];
      const json = todo.exportTasksJSON(tasks, Date.now());
      wx.setClipboardData({
        data: json,
        success: function(){
          // ⚠️ 埋点只报「导出了几条」——**不报标题 / 备注 / 到期日**。
          track.track("todo_export", { count: tasks.length });
          wx.showToast({ title: L.export.copied, icon: "none", duration: 2000 });
        },
        fail: function(){
          wx.showToast({ title: L.export.copyFailedRetry, icon: "none", duration: 2000 });
        }
      });
    }).catch(function(){
      wx.showToast({ title: L.export.copyFailedRetry, icon: "none", duration: 2000 });
    });
  },

  /* ---------------- 清理 ---------------- */

  /**
   * 清除已完成（**二次确认** · F-07-AC-03）。
   * ⚠️ **只删 `done = true` 的条目**（走 L1 的 `clearDone`）→ 未完成条目不受影响。
   */
  onClearDone(){
    const L = i18n.ns("todo");
    const self = this;
    const n = this.data.doneCount;
    if (!n){
      wx.showToast({ title: L.export.empty, icon: "none", duration: 2000 });
      return;
    }
    wx.showModal({
      title: L.export.clearDone,
      content: i18n.fmt(L.export.clearDoneConfirm, { n: n }),
      confirmText: L.export.clearDone,
      cancelText: L.add.cancel,
      success: function(res){
        if (!res.confirm) return;                 // ⚠️ 取消 → 什么都不动
        if (self.data.saving) return;
        self.setData({ saving: true });
        // ⚠️ **写路径必须走 `todoStore.mutate()`**（读不出来时**不写** → 不覆盖其余待办）。
        todoStore.mutate(function(tasks){
          // ⚠️ **只删已完成的**（L1 判定，页面层不自己 filter）。
          return todo.clearDone(tasks);
        }).then(function(out){
          if (out.ok){
            wx.showToast({ title: L.export.doneCleared, icon: "none", duration: 2000 });
            self.load();
            return;
          }
          // ⚠️ **失败：提示 + 不假装成功**（`todoStore` 不弹 toast → 页面弹**唯一**那一条）。
          self.setData({ saving: false });
          const msg = (out.reason === "readFailed") ? L.toast.loadFailed : L.toast.saveFailed;
          wx.showToast({ title: msg, icon: "none", duration: 2000 });
        }).catch(function(){
          self.setData({ saving: false });
          wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
        });
      }
    });
  },

  /**
   * 清空待办（**二次确认** · F-07-AC-04）。
   * ⚠️ **只清待办那一个 key** → 其他工具的数据不受影响、**识别密钥不会被清除**。
   */
  onClearAll(){
    const L = i18n.ns("todo");
    const self = this;
    const n = this.data.totalCount;
    if (!n){
      wx.showToast({ title: L.export.empty, icon: "none", duration: 2000 });
      return;
    }
    wx.showModal({
      title: L.export.clearAll,
      content: i18n.fmt(L.export.clearAllConfirm, { n: n }),
      confirmText: L.export.clearAll,
      cancelText: L.add.cancel,
      confirmColor: "#C0392B",
      success: function(res){
        if (!res.confirm) return;                 // ⚠️ 取消 → 什么都不动
        if (self.data.saving) return;
        self.setData({ saving: true });
        todoStore.clear().then(function(ok){
          if (ok){
            self.setData({ saving: false });
            wx.showToast({ title: L.export.cleared, icon: "none", duration: 2000 });
            self.load();
            return;
          }
          // ⚠️ **失败：提示 + 不假装成功**（待办还在库里 → 界面不说谎）。
          self.setData({ saving: false });
          wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
        }).catch(function(){
          self.setData({ saving: false });
          wx.showToast({ title: L.toast.saveFailed, icon: "none", duration: 2000 });
        });
      }
    });
  }
});
