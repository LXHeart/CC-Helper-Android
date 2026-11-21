/**
 * P35 待办 · 导出执行页（F-07）
 * ============================================================================
 * **本页只做一件事：把本机待办导出出去**（两种落地方式）。
 *
 * ⚠️ **页内只剩「导出执行」**（D-167 两动作口径 · T-todo-001）：
 *   ① 「复制到剪贴板」；② 「分享文件」。
 *   ⚠️ **「清除已完成 / 清空待办」已移出本页**：
 *     - 「清除已完成」→ 列表页已完成段底部（F-02-AC-07）；
 *     - 「清空待办」→ 应用设置中心待办分组（F-07-AC-01 / AC-04）。
 *   → **清理类操作不进导出页**（导出页是「把数据带走」，不是「删数据」）。
 * ⚠️ **入口唯一**：设置中心待办分组（`?focus=todo`）→ 待办工具内部不再有第二个入口（D-210）。
 *
 * ⚠️ **导出内容与本地存储同构**（F-07-AC-05）：**信封只由 T-002 的统一构造器产出**
 *   （`todo.exportTasksPayload`）→ **不自己拼 JSON**（否则导出格式与存储格式会漂）。
 *   - `updatedAt` = **存储信封原值**（数据最后更新时间）；
 *   - `exportedAt` = **导出时刻**（ARCH-02 方案 a · D-214）。
 *   ⚠️ **不许再按旧形状调用**（`exportTasksJSON(tasks, Date.now())` 那种「传数字」的过渡形状）
 *     → 那会让 `updatedAt` 变成 null（数据更新时间**未知**）。
 *
 * ⚠️ **导出内容不含**识别密钥、默认工具、其他工具的数据、设备标识（F-07-AC-08）：
 *   本页只读**待办那一个 storage key** → 结构上就进不了别的东西。
 *
 * ⚠️ **失败必须提示且不假装成功**（F-07-AC-07 / D-207）：
 *   复制失败 → 提示失败并给「分享文件」这个可行替代出口；
 *   分享失败 → 提示失败，**绝不提示「已分享」**；用户取消 → **什么都不提示**。
 */
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const todo = require("../../utils/todo.js");
const todoStore = require("../../utils/todo-store.js");
const workFiles = require("../../utils/work-files.js");

/** 分享出去的**文件名**（不含路径）。 */
const SHARE_NAME = "todo.json";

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
    /** 有没有待办（**没有 → 不给导出出口**，并如实说「还没有待办可以导出」）。 */
    hasTasks: false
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
    const version = this._loadVersion = (this._loadVersion || 0) + 1;
    todoStore.loadState().then(function(res){
      if (version !== self._loadVersion) return;
      if (todoStore.isReadError(res.state)){
        self.setData({
          loading: false,
          loadError: true,
          countText: "",
          hasTasks: false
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
        hasTasks: tasks.length > 0
      });
    }).catch(function(){
      if (version !== self._loadVersion) return;
      self.setData({ loading: false, loadError: true, countText: "", hasTasks: false });
    });
  },

  /** 错误态的「重试」（**重新读一遍盘**）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    this.load();
  },

  /* ---------------- 导出 ---------------- */

  /**
   * **构造导出信封**（**唯一构造器** · T-002 / IF-project-01 / IF-project-04）。
   * ⚠️ **读不出来 → 不导出**（导出空 JSON + 弹「已复制」= 骗用户「导出了 0 条」）。
   * ⚠️ **`READ_EMPTY`（本机没有待办）不是读不出来** → 允许导出 0 条（导出空数组是**如实**的）。
   * @returns {Promise<{ok:boolean, json?:string, count?:number, msg?:string}>}
   */
  buildExport(){
    const L = i18n.ns("todo");
    const self = this, version = this._exportVersion || 0;
    if (!todoStore.canExport()) return Promise.resolve({ ok: false, msg: L.toast.loadFailed });
    return todoStore.loadState().then(function(res){
      if (!todoStore.canExport() || version !== (self._exportVersion || 0) || todoStore.isReadError(res.state)){
        return { ok: false, msg: L.toast.loadFailed };
      }
      const tasks = res.tasks || [];
      const env = res.envelope || null;
      // ⚠️ **信封只由 L1 的 `exportTasksPayload` 产出**（不自己拼 JSON · F-07-AC-05）。
      //   `updatedAt` = **存储信封原值**（数据更新时间）；`exportedAt` = **导出时刻**。
      const payload = todo.exportTasksPayload(tasks, {
        updatedAt: env ? env.updatedAt : null,
        exportedAt: Date.now()
      });
      return { ok: true, json: JSON.stringify(payload, null, 2), count: tasks.length };
    }).catch(function(){
      return { ok: false, msg: L.export.exportFailed };
    });
  },

  /**
   * 「复制到剪贴板」（**剪贴板是隐私接口** → 必须先过隐私授权）。
   * ⚠️ 隐私授权拿不到 → **如实提示失败**，并给「分享文件」这个可行替代出口。
   */
  onCopy(){
    const L = i18n.ns("todo");
    const self = this;
    if (!this.data.hasTasks){
      wx.showToast({ title: L.export.empty, icon: "none", duration: 2000 });
      return;
    }
    this._privacyDenied = false;
    const version = this._exportVersion || 0;
    try{
      wx.requirePrivacyAuthorize({
        success: function(){ if (!self._privacyDenied && version === (self._exportVersion || 0)) self.copyExport(); },
        fail: function(){ self.showPrivacyDenied(); }
      });
    }catch(e){
      this.showPrivacyDenied();
    }
  },

  onAgreePrivacy(event){
    if (event && (event.detail || event).event === "disagree") this.showPrivacyDenied();
  },

  showPrivacyDenied(){
    if (this._privacyDenied) return;
    this._privacyDenied = true;
    wx.showToast({ title: i18n.ns("todo").export.privacyDenied, icon: "none", duration: 2000 });
  },

  /** 真正写剪贴板（**内容由 L1 的统一构造器产出** · 不自己拼 JSON）。 */
  copyExport(){
    const L = i18n.ns("todo");
    this.buildExport().then(function(out){
      if (!out.ok){
        wx.showToast({ title: out.msg, icon: "none", duration: 2000 });
        return;
      }
      wx.setClipboardData({
        data: out.json,
        success: function(){
          // ⚠️ 埋点只报「导出了几条」——**不报标题 / 备注 / 到期日**。
          track.track("todo_export", { count: out.count });
          wx.showToast({ title: L.export.copied, icon: "none", duration: 2000 });
        },
        fail: function(){
          // ⚠️ **失败：留原态 + 给可行替代出口**（页面上「分享文件」仍在，可直接改用它）。
          wx.showToast({ title: L.export.copyFailed, icon: "none", duration: 2000 });
        }
      });
    });
  },

  /**
   * 「分享文件」（**JSON 落盘 → 走 `wx.shareFileMessage`** · F-07 §导出）。
   * ⚠️ **失败绝不提示「已分享」**（D-207）：分享面板本身就是反馈，成功时**不额外报成功**。
   */
  onShare(){
    const L = i18n.ns("todo");
    if (!this.data.hasTasks){
      wx.showToast({ title: L.export.empty, icon: "none", duration: 2000 });
      return;
    }
    const self = this;
    const version = this._exportVersion || 0;
    if (typeof wx.shareFileMessage !== "function"){
      wx.showToast({ title: L.export.shareFailed, icon: "none", duration: 2000 });
      return;
    }
    this.buildExport().then(function(out){
      if (!out.ok){
        wx.showToast({ title: out.msg, icon: "none", duration: 2000 });
        return;
      }
      let fsm = null;
      try{ fsm = wx.getFileSystemManager(); }catch(e){ fsm = null; }
      if (!fsm || typeof fsm.writeFile !== "function"){
        wx.showToast({ title: L.export.fileFailed, icon: "none", duration: 2000 });
        return;
      }
      // ⚠️ **路径只算一次**（写盘与分享必须是同一个文件）。
      let filePath;
      function fileFailed(){
        workFiles.release(filePath);
        wx.showToast({ title: L.export.fileFailed, icon: "none", duration: 2000 });
      }
      try{
        filePath = workFiles.reserve("json");
        fsm.writeFile({
        filePath: filePath,
        data: out.json,
        encoding: "utf8",
        success: function(){
          if (!todoStore.canExport() || version !== (self._exportVersion || 0)){
            workFiles.release(filePath);
            return;
          }
          function shareFailed(error){
            workFiles.release(filePath);
            if (!/cancel/i.test(error && error.errMsg || "")) wx.showToast({ title: L.export.shareFailed, icon: "none", duration: 2000 });
          }
          try{ wx.shareFileMessage({
            filePath: filePath,
            fileName: SHARE_NAME,
            success: function(){ workFiles.release(filePath); },
            fail: shareFailed
          }); }catch(error){ shareFailed(error); }
        },
        fail: fileFailed
        });
      }catch(error){ fileFailed(); }
    });
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空待办」/「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后本页的**条数与出口必须重算**
   *   （否则页面上还写着「本机有 12 条待办」而库里已经空了 → 界面说谎）。
   */
  onUnload(){ this._exportVersion = (this._exportVersion || 0) + 1; },

  invalidateSessionState(){
    this._loadVersion = (this._loadVersion || 0) + 1;
    this._exportVersion = (this._exportVersion || 0) + 1;
    this.setData({ loading: false, loadError: false, countText: i18n.fmt(i18n.ns("todo").export.count, { n: 0 }), hasTasks: false });
  }
});
