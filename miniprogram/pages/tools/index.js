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
const kit = require("../../utils/kit.js");
const weight = require("../../utils/weight.js");
const todoStore = require("../../utils/todo-store.js");

/**
 * ⚠️ **r62 · 带未完成数角标的工具 id**（待办模块 PRD F-04-AC-06）：
 *   工具箱卡片右上角显示未完成条数。角标是**设备本地数据** → 必须异步读盘。
 */
const TODO_BADGE_TOOL_ID = "todo";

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
        /** 是否可设为默认工具（百宝箱不可 → 见下方注释）。 */
        defaultable: true,
        enterLabel: L.enter,
        setLabel: L.setDefault,
        cancelLabel: L.cancelDefault,
        defaultLabel: L.defaultBadge,
        plannedLabel: L.plannedBadge,
        plannedDesc: L.plannedDesc
      };
    });
    // —— 百宝箱（第三个工具）——
    // ⚠️ **不进 `core.TOOLS`**：A2 断言钉死 `utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
    //   （老 H5 原型与另一会话并发改动中 → 动 L1 就要连老原型一起动 → 冲突）。
    //   → 百宝箱的工具描述由 `utils/kit.js` 导出，工具箱页**合并渲染**这一张卡。
    // ⚠️ **不可设为默认**（`kit.TOOL.defaultable === false`）：
    //   默认工具 = 冷启动直达某个工具；百宝箱是**目录**，而落点规则在 `app.js` 里
    //   （硬编码「已设默认 → /pages/home/index」）→ 让它当默认会**落到别的工具** = 界面说谎。
    {
      const kt = kit.TOOL;
      // ⚠️ **取值写法要跟 `utils/format.js` 的 `B.toolExpiry.name` 同一形状**：
      //   先 `B = i18n.ns("builtin")` 绑命名空间，再 `B.toolKit.name` 取**对象键 → 叶子键**。
      //   若写成 `const kTxt = i18n.ns("builtin").toolKit;` 再 `kTxt.name`，
      //   i18n 作用域断言会把 `kTxt` 当成「绑在 builtin 上的变量」→ 查 `builtin.name` → 假红。
      const B = i18n.ns("builtin");
      cards.push({
        id: kt.id,
        name: B.toolKit.name,
        desc: B.toolKit.desc,
        planned: false,
        isDefault: false,
        defaultable: !!kt.defaultable,
        enterLabel: L.enter,
        setLabel: L.setDefault,
        cancelLabel: L.cancelDefault,
        defaultLabel: L.defaultBadge,
        plannedLabel: L.plannedBadge,
        plannedDesc: L.plannedDesc
      });
    }
    // —— 瘦了么（体重记录 · r55）——
    // ⚠️ **同样不进 `core.TOOLS`**（同百宝箱）→ 工具箱页**合并渲染**这一张卡。
    // ⚠️ **不可设为默认**（`weight.WT_TOOL.defaultable === false`）：落点规则在 `app.js`
    //   里是硬编码的（已设默认 → `/pages/home/index`）→ 让瘦了么当默认会落到别的工具 = 界面说谎。
    {
      const wt = weight.WT_TOOL;
      // ⚠️ **取值写法跟上面的百宝箱同一形状**：先绑命名空间再取叶子键
      //   （写成 `i18n.ns("weight").title` 再 `.title` 会被 i18n 作用域断言误判）。
      const W = i18n.ns("weight");
      cards.push({
        id: wt.id,
        name: W.title,
        desc: W.subTitle,
        planned: false,
        isDefault: false,
        defaultable: !!wt.defaultable,
        enterLabel: L.enter,
        setLabel: L.setDefault,
        cancelLabel: L.cancelDefault,
        defaultLabel: L.defaultBadge,
        plannedLabel: L.plannedBadge,
        plannedDesc: L.plannedDesc
      });
    }
    this.setData({ loading: false, cards: cards, defaultId: def || "" });
    // ⚠️ **r62 · 待办角标**（待办模块 PRD F-04-AC-06）：
    //   卡片右上角显示未完成数 → 数据在**独立的存储键**里 → **必须异步读盘**，
    //   不能在 `render()` 里同步取（阻塞渲染 = 启动变慢）。
    //   ⚠️ 读盘失败**不得**让整页失败 → 角标按「无」处理。
    const self = this;
    todoStore.countPending().then(function(n){
      const list = self.data.cards.map(function(c){
        return c.id === TODO_BADGE_TOOL_ID ? Object.assign({}, c, { badge: n > 0 ? n : 0 }) : c;
      });
      self.setData({ cards: list });
    }).catch(function(){ /* 角标读不到就不显示角标，不影响工具箱本身 */ });
  },

  /** 进入工具（`reLaunch` —— 不是 `switchTab`）。 */
  onEnter(e){
    const id = e.currentTarget.dataset.id;
    // ⚠️ **百宝箱单独走 `navigateTo`**：它有自己的页面栈（目录 → 工具页），
    //   `reLaunch` 会把栈清掉 → 从工具页返回时回不到目录页。
    if (id === kit.TOOL.id){
      wx.navigateTo({ url: kit.TOOL.page });
      return;
    }
    // ⚠️ **瘦了么也走 `navigateTo`**：它有 6 个页面（首页 / 记一笔 / 趋势 / 列表 / 详情 / 设置），
    //   `reLaunch` 会把栈清掉 → 从「记一笔」返回时回不到「瘦了么首页」。
    if (id === weight.WT_TOOL.id){
      wx.navigateTo({ url: weight.WT_TOOL.page });
      return;
    }
    const t = core.findTool(id);
    if (!t || t.status !== "live") return;         // 占位工具不可点
    // ⚠️ **r62 · 多页工具（记账 / 待办）走 `navigateTo`**（同瘦了么）：
    //   它们各有 5~6 个页面 → `reLaunch` 会把栈清掉 → 用户在「记一笔」里返回时回不到工具箱页。
    //   ⚠️ 落点取**注册表条目的 `page`**（`core.TOOLS` 是唯一一份，别处不许再抄一份路由）。
    if (t.multi){
      wx.navigateTo({ url: t.page });
      return;
    }
    wx.reLaunch({ url: t.page || "/pages/home/index" });
  },

  /** 设为默认工具（落盘；成功才提示）。 */
  onSetDefault(e){
    const id = e.currentTarget.dataset.id;
    if (id === kit.TOOL.id) return;                 // 百宝箱不可设为默认
    if (id === weight.WT_TOOL.id) return;             // 瘦了么不可设为默认（落点规则不支持）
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
