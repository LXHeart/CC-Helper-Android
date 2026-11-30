/**
 * 瘦了么 · 语音结果交接（`utils/weight-handoff.js`）
 * ============================================================================
 * **干什么用的**：语音页录完并核对完，要把结果**交回录入页**（只填空字段）。
 *
 * ⚠️ **为什么不用 `eventChannel`**（微信官方的跨页通信）：
 *   全工程**零** `getOpenerEventChannel` 先例 → 引入它 = **新造一条没人走过的路**；
 *   而本仓库跨页带值的**既有范式只有一个**：URL query 串（`?id=` / `?from=fab` / `?mode=`）——
 *   但 query 串只能**进**，不能**回**（`wx.navigateBack()` 不带参数）。
 *   → 故用**进程内内存**做一次性交接（**不落盘、不上报、进程结束即消失**）。
 *
 * ⚠️ **为什么不用 `getApp().globalData`**：`app.js` 正与另一会话并发改动中 →
 *   往里加字段 = 撞车面。而本文件是**瘦了么独占**的新文件 → 零冲突。
 *
 * ⚠️ **为什么不用 `wx.setStorageSync`**：那会把「还没保存的体重」写进**持久化存储**
 *   → 用户取消录入后，那条体重还躺在库里 → 备份里带出一条**用户没确认过的记录**。
 *   → 内存交接没有这个问题（取消即消失）。
 *
 * ⚠️ **一次性**：`takePending()` 取出后**立刻清空** → 同一个结果不会被回填两次。
 */
"use strict";

/** 待交接的结果（**进程内内存**，不落盘）。 */
let pending = null;

/**
 * 存一份待交接的结果（**覆盖前一份** —— 同一时刻只有一次语音流程在跑）。
 * @param {Object|null} payload
 */
function setPending(payload){
  pending = (payload && typeof payload === "object") ? payload : null;
}

/**
 * 取出待交接的结果并**清空**（**取出即消费** → 不会重复回填）。
 * @returns {Object|null}
 */
function takePending(){
  const p = pending;
  pending = null;
  return p;
}

/**
 * 当前有没有待交接的结果（**不消费**）—— 页面在 `onShow` 里判断用。
 * @returns {boolean}
 */
function hasPending(){
  return pending != null;
}

module.exports = {
  setPending: setPending,
  takePending: takePending,
  hasPending: hasPending
};
