/**
 * app.js —— 小程序入口
 * ============================================================================
 * **冷启动落点（PRD §4.4.2 / §4.4.4 / DoD 68）**：
 *
 * | 条件 | 落点 |
 * | --- | --- |
 * | 已设默认工具（指向一个**已上线**工具） | **直接进该工具的首页**，**不经过工具箱页** |
 * | 未设默认工具 | 进工具箱页（P7） |
 * | `defaultTool` 是脏值（不存在 / 已下线） | 降级进工具箱页，**并把脏值清空** |
 *
 * ⚠️ **判断放在 `onLaunch` 里做，然后 `wx.reLaunch`** ——
 *   **不得**用 `entryPagePath`（那是「小程序页面路径」，不是「工具路由」；
 *   用它做冷启动落点 = 永远进工具箱页，**「设为默认」这个机制形同虚设**，
 *   而且**不报错、不崩溃** —— 表现是「设了默认也没用」，极难被发现）。
 *   ⚠️ **跨工具切换也用 `reLaunch`**（不是 `switchTab`）——
 *   `switchTab` 只能跳到 tabBar 页面，而工具箱页**不是 tabBar 页面**（它没有底部导航）。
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
const i18n = require("./i18n/index.js");

App({
  globalData: {
    /** 冷启动读盘完成后的兑现物：`{db, landing, corrupted}`。页面等它再渲染。 */
    ready: null,
    /** 冷启动落点路由（"/pages/home/index" 或 "/pages/tools/index"）。 */
    landing: "",
    /** 本次启动是否发生过「数据损坏 → 重置」。 */
    corrupted: false,
    /** i18n 字典（页面取文案用，避免每页重复 require）。 */
    i18n: i18n
  },

  onLaunch(){
    const self = this;
    // ⚠️ **读盘是异步的** → 落点判断必须等它兑现，不能在 onLaunch 里同步猜。
    this.globalData.ready = storage.load().then(function(res){
      const db = res.db;
      core.setDB(db);

      // —— 损坏兜底（§6.5 / DoD 20）：留副本 + 重置为空白 + **必须让用户知道** ——
      if (res.corrupted){
        self.globalData.corrupted = true;
        storage.writeCorruptedCopy(res.raw).then(function(){
          // 重置后的空库也要落盘（quiet：这是恢复动作，不是用户主动保存）
          return storage.save(db, true);
        });
        setTimeout(function(){
          wx.showToast({ title: i18n.t("toast.dataCorrupted"), icon: "none", duration: 2000 });
        }, 0);
      }

      // —— 脏 `defaultTool` 归零（§4.4.2 末行 / DoD 68②）——
      //   `resolveDefaultTool` 已把脏值归一化为 null；这里把它**写回**，等于顺手清掉脏值。
      //   → 用户下次冷启动就不会被一个失效的默认工具卡在工具箱页。
      const raw = res.rawDefaultTool;
      const dirty = !!(raw !== undefined && raw !== null && raw !== "") && !db.defaultTool;
      if (dirty){
        // ⚠️ **quiet 写**：脏值清不掉只影响「下次冷启动落点」，不是用户正在做的操作
        //   → 不弹错误提示（弹了会让用户以为「保存失败」而重试），但**必须 console.warn**
        //   （`save(db, true)` 的 fail 分支里有 console.warn）。
        storage.save(db, true);
      }

      // —— 冷启动落点 ——
      // ⚠️ **r62 · 落点不再硬编码成 `/pages/home/index`**（§4.4.2 / DoD 67②）：
      //   默认工具 = 冷启动**直达那个工具的首页** → 落点由**注册表条目的 `page`** 决定。
      //   记账（`/pages/ledger/index`）与待办（`/pages/todo/index`）都是 live 工具 → 各自有落点。
      //   ⚠️ **兜底仍是工具箱页**：`defaultTool` 为空 / 指向占位工具 / 指向不存在的工具
      //   → `core.resolveDefaultTool` 已把脏值归一化为 null → 走工具箱页。
      const defTool = db.defaultTool ? core.findTool(db.defaultTool) : null;
      const landing = (defTool && defTool.page) ? defTool.page : "/pages/tools/index";
      self.globalData.landing = landing;
      return { db: db, landing: landing, corrupted: res.corrupted };
    });

    // ⚠️ **已设默认工具 → 直接进它的首页，不经过工具箱页**（reLaunch，不是 switchTab）。
    this.globalData.ready.then(function(r){
      if (r.landing === "/pages/tools/index") return;      // 未设默认 → 工具箱页是 tabBar 流程，不在这里跳
      wx.reLaunch({ url: r.landing });
    });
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
