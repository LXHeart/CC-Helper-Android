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
    L: {}
  },

  lifetimes: {
    attached(){
      this.setData({ L: i18n.ns("tab") });
    }
  },

  methods: {
    /** 切到首页（真实 tab 页 → `switchTab`）。 */
    onTapHome(){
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
    /** 页面在 onShow 里调用：标记当前选中项。 */
    setSelected(key){
      if (this.data.selected !== key) this.setData({ selected: key });
    },
    /** 工具箱页调用：整体隐藏底部导航。 */
    hide(){
      if (!this.data.hidden) this.setData({ hidden: true });
    }
  }
});
