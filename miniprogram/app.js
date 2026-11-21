/**
 * app.js —— 小程序入口
 * ============================================================================
 * **冷启动落点（PRD §4.4.2 · D-186 / D-187）**：
 *
 * | 条件 | 落点 |
 * | --- | --- |
 * | 全部 | **恒定**落**今日总览**（`app.json` 的 `pages[0]`） |
 *
 * ⚠️ **D-187 ·「设为默认工具」功能整体删除**（2026-11-03 产品决定）：
 *   冷启动落点**不再由任何用户偏好决定** → 这里**没有分流**、**没有 `wx.reLaunch`**。
 * ⚠️ **D-186 · 今日总览提首**（T-project-003）：落点 = 平台的第一页 → **本文件不做任何跳转**。
 *   ⚠️ **不得**改用启动路径（`entryPagePath` 一族）—— 那是「小程序页面路径」，不是工具路由；
 *     用了它 = 落点随启动参数漂 = 冷启动直接弹进一个详情页（用户既看不到总览、也看不到自己的列表）。
 *
 * ⚠️ **数据未就绪前不许渲染业务内容**：
 *   `wx.getStorage` 是**异步**的 → 首帧必然「数据还没到」。
 *   → 页面一律先渲染**加载态**，等 `app.globalData.ready` 兑现后再渲染内容。
 *   ⚠️ **加载态 ≠ 空态**（§14.5 / DoD 47）：数据未就绪时**不得**显示「还没有物品」。
 *
 * ⚠️ **零后端 / 零账号 / 零登录 / 零云函数**（§14 / DoD 97）：这里**不**申请任何权限、
 *   **不**发任何网络请求、**不**初始化 `wx.cloud`。
 *   出网只有两条，且**互相独立**：
 *   ① **埋点计数**（`utils/track.js` → `wx.reportEvent`），用户可在设置页随时关闭；
 *   ② **识别通道**（语音 / 图片）—— **由用户设备直连 MiniMax**（`utils/ai.js`），
 *      **只在用户主动使用、且已自行配置密钥时**才发请求（§5.5 / §14.6）。
 */
const core = require("./utils/core.js");
const storage = require("./utils/storage.js");
const workFiles = require("./utils/work-files.js");
const i18n = require("./i18n/index.js");

App({
  globalData: {
    /**
     * 冷启动读盘完成后的兑现物：`{db, corrupted}`（失败兜底时多一个 `loadError:true`）。
     * ⚠️ **不再有 `landing` 字段**（D-186 / T-project-003）：
     *   冷启动**恒定**落今日总览 → `app.json` 的 `pages[0]` 就是它 → **不需要任何落点分流**。
     */
    ready: null,
    /** 本次启动是否发生过「数据损坏 → 重置」。 */
    corrupted: false,
    /** ⚠️ **r39 · 本次启动是否发生过「读盘失败」**（体验规范 §2.5 源头兜底）——
     *   true = `storage.load()` 整体 reject（连主键都读不出来）；
     *   页面据此显示**错误态 + 重试**，**不许**显示空态（判据 D-6）。 */
    loadError: false,
    /** i18n 字典（页面取文案用，避免每页重复 require）。 */
    i18n: i18n
  },

  onLaunch(){
    workFiles.cleanPreviousRun();
    return this.reloadData({ readOnly: false });
  },

  // Every completed retry gets a new read. Only concurrent requests share a promise.
  reloadData(options){
    if (this._reloadPending) return this._reloadPending;
    const self = this;
    const startup = !!(options && options.readOnly === false);
    const beforeLoad = startup ? storage.recoverPendingClear() : Promise.resolve();
    let version;
    const pending = beforeLoad.then(function(){
      version = self._dataVersion || 0;
      return storage.load({ recoverCorrupted: startup });
    }).then(function(res){
      if (version !== (self._dataVersion || 0)) return self.globalData.ready;
      self.globalData.maintenance = res.maintenance || null;
      self.globalData.loadError = !!res.loadError;
      self.globalData.corrupted = !!res.corrupted;
      if (startup && res.recovered){
        wx.showToast({ title: i18n.t("toast.dataCorrupted"), icon: "none", duration: 2000 });
      }
      if (startup && res.writable && res.deviceIdFresh){
        return storage.save(res.db, true, { keepCorrupted: true }).then(function(){ return res; });
      }
      return res;
    }).catch(function(){
      self.globalData.loadError = true;
      return { db: core.getDB(), state: "ioError", writable: false, loadError: true, corrupted: false };
    });
    this._reloadPending = pending;
    this.globalData.ready = pending;
    pending.then(function(){ if (self._reloadPending === pending) self._reloadPending = null; });
    return pending;
  },

  onShow(){ /* 切回前台：各页 onShow 自己重算剩余天数（§5.1 F1.7） */ },

  onHide(){ /* 后台定时器不可靠 → 不做任何定时任务 */ },

  /** 全局错误捕获（§14.4「window.addEventListener("error")」的替代）。 */
  onError(msg){
    console.error("未捕获异常:", msg);
  },

  /** 未处理的 Promise 拒绝（§14.4 的对应行）。 */
  onUnhandledRejection(res){
    console.error("未处理的 Promise 拒绝:", res && res.reason);
  }
});
