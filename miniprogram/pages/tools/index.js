/**
 * P7 工具箱（PRD §5.8 / §4.4）
 * ============================================================================
 * **这是外层壳**，不是某个工具的页面：
 * - 它**没有底部导航**（§4.3）—— 框架只给 tabBar 页面渲染 TabBar，本页不是 tabBar 页面；
 * - 它**不渲染任何工具的业务内容** —— 点「进入」才 `reLaunch` 到该工具的首页。
 *
 * ⚠️ **跨工具切换用 `reLaunch`，不是 `switchTab`**（§14.4）：
 *   `switchTab` 只能跳到 **tabBar 页面**；工具箱页本身不是 tabBar 页面。
 *
 * ⚠️ **「设为默认」必须落盘**（§4.4.3）：
 *   用户看到「已设为默认工具」而实际没落盘 → 下次冷启动又回到工具箱页 → **界面说谎**。
 *   → 走 `storage.commit()`：**success 分支才弹「已设为默认工具」**，fail 分支弹「保存失败，请重试」。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");

Page({
  data: {
    /** ⚠️ **加载态 ≠ 空态**：读盘未完成时只显示加载态。 */
    loading: true,
    /** i18n 文案。 */
    L: {},
    /** 工具卡片（展示名走 i18n，注册表走 L1）。 */
    cards: [],
    /** 当前默认工具 id（null = 未设默认）。 */
    defaultId: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("tools") });
    getApp().globalData.ready.then(() => this.render());
  },

  onShow(){
    fmt.setNavTitle("tools.title");
    // 工具箱页**不渲染底部导航**（保险：万一平台行为变化）
    const tb = this.getTabBar && this.getTabBar();
    if (tb && tb.hide) tb.hide();
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => this.render());
  },

  render(){
    const db = core.getDB();
    const def = core.resolveDefaultTool(db.defaultTool);
    const L = i18n.ns("tools");
    const cards = core.TOOLS.map(function(t){
      const txt = fmt.toolText(t);
      const planned = t.status !== "live";
      return {
        id: t.id,
        name: txt.name,
        desc: txt.desc,
        planned: planned,
        isDefault: !planned && t.id === def,
        enterLabel: L.enter,
        setLabel: L.setDefault,
        cancelLabel: L.cancelDefault,
        defaultLabel: L.defaultBadge,
        plannedLabel: L.plannedBadge,
        plannedDesc: L.plannedDesc
      };
    });
    this.setData({ loading: false, cards: cards, defaultId: def || "" });
  },

  /** 进入工具（`reLaunch` —— 不是 `switchTab`）。 */
  onEnter(e){
    const id = e.currentTarget.dataset.id;
    const t = core.findTool(id);
    if (!t || t.status !== "live") return;         // 占位工具不可点
    wx.reLaunch({ url: "/pages/home/index" });
  },

  /** 设为默认工具（落盘；成功才提示）。 */
  onSetDefault(e){
    const id = e.currentTarget.dataset.id;
    const t = core.findTool(id);
    if (!t || t.status !== "live") return;
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      db.defaultTool = id;
      return storage.save(db);
    }, function(){ return i18n.t("toast.setDefault"); })
      .then(function(ok){
        if (ok) self.render();
        // ⚠️ 失败时**不跳页、不清空任何东西、不弹「已设为默认」**（commit 内部已弹失败提示）
      });
  },

  /** 取消默认工具（落盘；成功才提示）。 */
  onCancelDefault(e){
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      db.defaultTool = null;
      return storage.save(db);
    }, function(){ return i18n.t("toast.cancelDefault"); })
      .then(function(ok){
        if (ok) self.render();
      });
  }
});
