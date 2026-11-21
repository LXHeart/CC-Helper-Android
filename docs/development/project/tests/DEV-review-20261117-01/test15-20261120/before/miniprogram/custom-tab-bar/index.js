/**
 * 自绘底栏（**保质期首页专用组件** · PRD §4.3 / §8.1）
 * ============================================================================
 * ⚠️ **AS-1 方案 A（D-213 / T-project-003）· 本组件不再经 `app.json` 的 `tabBar` 挂载**
 *   `app.json` 的 `tabBar` 块**已整块删除** → 全仓**不再有 tab 页** →
 *   本组件**退化为普通组件**：由**保质期首页**在 wxml 里**显式引入**
 *   （`usingComponents` · 先例：r69 的今日总览旧写法）。
 *   → 框架**不再**自动挂载 → 页面**不需要**「取 TabBar 实例」的页面 API，也没有「选中态同步」这回事。
 *
 * **结构**：首页 · 中央悬浮「+」· 设置（三个视觉槽位）。
 * ⚠️ **首项恒为已选中**：底栏**只**出现在保质期首页 → 首项就是当前页 →
 *   点它 = **无操作**（跳回自己 = 清一次页面栈 = 用户按返回时回不到总览）。
 * ⚠️ **中央「+」不是 tab** —— 它是**悬浮按钮**，点击 `navigateTo` 进添加页。
 * ⚠️ **「设置」不再是 tab 页** → 改 `navigateTo` 进设置中心
 *   （`/pages/settings/index?focus=expiry` · IF-project-02；
 *   设置中心在 T-project-004 重写前会**忽略该参数** → 属预期过渡）。
 *
 * ⚠️ **热区 ≥ 44×44**（§11）：每个槽位与中央按钮的点击区都 ≥ 88rpx（44px）。
 */
const i18n = require("../i18n/index.js");

Component({
  data: {
    /** i18n 文案（`tab` 命名空间）。 */
    L: {}
  },

  lifetimes: {
    attached(){
      this.setData({ L: i18n.ns("tab") });
    }
  },

  methods: {
    /**
     * 点首项（首页）：**恒为无操作**。
     * ⚠️ 底栏只出现在保质期首页 → 首项就是当前页 → 跳回自己会清空页面栈
     *   （用户按返回时回不到总览 = 层级说谎）。
     * ⚠️ **不用「切 tab」的那个 API**：全仓已无 tab 页（AS-1 方案 A）→ 它在本项目**不可用**。
     */
    onTapFirst(){
      /* 无操作：首项恒为当前页（见方法注释）。 */
    },
    /** 去设置中心（**`navigateTo`**：设置页不再是 tab 页 → 「切 tab」的 API 不可用）。 */
    onTapSettings(){
      wx.navigateTo({ url: "/pages/settings/index?focus=expiry" });
    },
    /** 中央「+」→ 添加页（**`navigateTo`**）。 */
    onTapAdd(){
      wx.navigateTo({ url: "/pages/add/index?from=fab" });
    }
  }
});
