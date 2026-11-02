/**
 * 自定义 TabBar（PRD §4.3 / §14.4「原生 tabBar → custom:true + 自绘」）
 * ============================================================================
 * **结构**：首页 · 中央悬浮「+」· 设置（三个视觉槽位）。
 * ⚠️ **中央「+」不是 tab** —— 它是**悬浮按钮**，点击 `navigateTo` 进添加页（**不是 `switchTab`**）。
 *   `app.json` 的 `tabBar.list` 只有 2 项（首页 / 设置），因为 `list` 里放的是**真实 tab 页**，
 *   平台硬要求长度 2–5（§14.4）。
 *
 * ⚠️ **工具箱页（P7）不渲染底部导航** —— 它是工具之外的外层壳，
 *   渲染出保质期管家的 TabBar 会误导用户以为「首页」是全局的（§4.3）。
 *   → 框架只会给 **tabBar 页面**渲染本组件，工具箱页不是 tabBar 页面 → **天然没有**。
 *   → 但仍留一道保险：`hide()` 供工具箱页显式调用（万一平台行为变化）。
 *
 * ⚠️ **r69 · 首项标签可切换（PRD §4.3 / §5.9 F9.1）**：
 *   「今日总览」页（P36）**也渲染底部导航**，但它的**首项是「总览」本身**
 *   （不是「首页」）—— 否则用户在总览页点「首页」会莫名跳进保质期管家（层级说谎）。
 *   ⚠️ **总览页不是 tabBar 页** → 框架**不会**自动渲染本组件 →
 *     → 总览页用 `usingComponents` **显式引入**本组件（见 `pages/overview/index.json`）。
 *   ⚠️ **首项的标签与图标都不换**（仍用首页的图标）—— 只换**文字**，
 *     与原型端 `tabbar("overview", { firstPage:"overview", firstLabel:"总览" })` 同款。
 *
 * ⚠️ **热区 ≥ 44×44**（§11）：每个槽位与中央按钮的点击区都 ≥ 88rpx（44px）。
 */
const i18n = require("../i18n/index.js");

Component({
  data: {
    /** 当前选中的 tab（由页面在 onShow 里设置）。 */
    selected: "home",
    /** 是否整体隐藏（工具箱页用）。 */
    hidden: false,
    /** i18n 文案。 */
    L: {},
    /**
     * ⚠️ **r69 · 首项的标签覆盖**（空 = 用默认的「首页」）。
     *   总览页把它设成「总览」→ 首项的可见文字变成「总览」。
     *   ⚠️ **WXML 里不能写 `{{firstLabel || L.home}}` 之外的逻辑**（保持静态可核对）。
     */
    firstLabel: ""
  },

  lifetimes: {
    attached(){
      this.setData({ L: i18n.ns("tab") });
    }
  },

  methods: {
    /**
     * 点首项（首页 / 总览）。
     * ⚠️ **总览页点首项 = 留在总览页**（原型端 `go("overview")` 已在总览页 → 无操作）
     *   → 跳回自己 = 页面栈被清空一次 → 用户按返回时回不到工具箱页。
     */
    onTapFirst(){
      if (this.data.selected === "overview") return;   // 已在总览页 → 不动
      wx.switchTab({ url: "/pages/home/index" });
    },
    /** 切到设置（真实 tab 页 → `switchTab`）。 */
    onTapSettings(){
      wx.switchTab({ url: "/pages/settings/index" });
    },
    /** 中央「+」→ 添加页（**`navigateTo`，不是 `switchTab`** —— 它不是 tab 页）。 */
    onTapAdd(){
      wx.navigateTo({ url: "/pages/add/index?from=fab" });
    },
    /**
     * 页面在 onShow 里调用：标记当前选中项。
     * ⚠️ **r69**：`selected === "overview"` 时**首项标签换成「总览」**（PRD §4.3）。
     *   → 「总览」文案取自 `tab` 命名空间（**单一事实源** → 不在页面层硬编码）。
     */
    setSelected(key){
      const firstLabel = (key === "overview") ? i18n.ns("tab").overview : "";
      if (this.data.selected !== key || this.data.firstLabel !== firstLabel){
        this.setData({ selected: key, firstLabel: firstLabel });
      }
    },
    /** 工具箱页调用：整体隐藏底部导航。 */
    hide(){
      if (!this.data.hidden) this.setData({ hidden: true });
    }
  }
});
