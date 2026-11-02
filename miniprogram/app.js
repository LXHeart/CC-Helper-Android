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
    /** ⚠️ **r39 · 本次启动是否发生过「读盘失败」**（体验规范 §2.5 源头兜底）——
     *   true = `storage.load()` 整体 reject（连主键都读不出来）；
     *   页面据此显示**错误态 + 重试**，**不许**显示空态（判据 D-6）。 */
    loadError: false,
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
          // 重置后的空库也要落盘（quiet：这是恢复动作，不是用户主动保存）；
          // 这一次落盘同时把「沿用旧 deviceId / 恢复后的隐私偏好」一并固化（CR-014）。
          // ⚠️ keepCorrupted（CR-015 复审修正）：刚写下的 `_corrupted` 副本是本次损坏的
          //   **唯一原始线索**（v1.0 无云备份）—— PRD §6.5 验收场景①明确「冷启动…损坏副本保留」，
          //   重置落盘不是「下一次成功写入主键」；之后的**用户正常保存**才按约定清理副本。
          return storage.save(db, true, { keepCorrupted: true });
        });
        setTimeout(function(){
          wx.showToast({ title: i18n.t("toast.dataCorrupted"), icon: "none", duration: 2000 });
        }, 0);
      }

      // —— 首次生成的设备标识必须立刻落盘（CR-014）——
      //   旧实现只浏览不保存 → 标识只在内存里，冷启动后又生成一个新的 → 设备关联不稳定。
      //   ⚠️ quiet 写：这是初始化动作，不是用户操作，失败不弹「保存失败」打扰用户；
      //   失败降级路径：console.warn 留痕，之后的任何一次成功保存都会带上该标识（DB 整体落盘），
      //   再不济下次冷启动 load 会再次标记 fresh 并重试 —— 不存在「静默丢失后永不重试」。
      //   ⚠️ 损坏分支已在上面 save 过（含 deviceId），不重复发起。
      if (!res.corrupted && res.deviceIdFresh){
        storage.save(db, true);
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
    }).catch(function(err){
      // ⚠️ **r39 · 读盘失败的源头兜底**（体验规范 §2.5「改法 1（根治，一处）」）：
      //   这一处 `.catch` 是**所有 34 条 `ready.then` 链不再 reject 的前提**。
      //   ⚠️ **为什么必须在这里兜底，而不是只靠页面侧各补 `.catch`**：
      //     页面侧补的 `.catch` 只能让**那一页**知道「出错了」；
      //     而 `globalData.ready` 一旦 reject，**所有挂在它后面的链全部进 catch 分支**
      //     → 那些页面的 `loadError` 会被**同一时刻**置位（其实是正确的），
      //     但 `app.js` 自己的落点判断会拿不到 `landing` → **冷启动落点决策直接失效**。
      //   ⚠️ **兜底后必须返回一个可用的兑现物**，否则 `this.globalData.ready.then(...)`
      //     里的 `r.landing` 会读到 `undefined` → `wx.reLaunch({url: undefined})` 崩溃。
      //   → 这里返回「空库 + 工具箱页落点」：读不出来时至少让用户能进工具箱页看到错误态。
      console.error("读盘失败:", err);
      self.globalData.loadError = true;
      // ⚠️ **必须深拷贝**（`core.js` 对 `DEFAULTS` 的注释明确警告过这个坑）：
      //   `DEFAULTS` 是**共享对象引用** → 直接 `setDB(DEFAULTS)` 会让全局 DB 与默认值
      //   指向同一个 `categories` / `weightSettings` 对象 → 后续任何 `push` / 改字段
      //   都会**污染全局默认值**（下一个冷启动的用户会拿到被上一个用户改过的默认值）。
      const emptyDb = JSON.parse(JSON.stringify(core.DEFAULTS));
      core.setDB(emptyDb);
      return { db: emptyDb, landing: "/pages/tools/index", corrupted: false, loadError: true };
    });

    // ⚠️ **已设默认工具 → 直接进它的首页，不经过工具箱页**（reLaunch，不是 switchTab）。
    //   ⚠️ **这里的 `.catch` 是 UX-A-29 的白名单项**（规范 §6.1）：
    //     源头已兜底 → 这条链**正常情况下不会 reject**；
    //     但仍补 `.catch` 兜底（万一 `wx.reLaunch` 自身抛错），
    //     **不许让一个导航失败变成未处理的 Promise 拒绝**（会弹系统级错误提示）。
    this.globalData.ready.then(function(r){
      if (r.landing === "/pages/tools/index") return;      // 未设默认 → 工具箱页是 tabBar 流程，不在这里跳
      wx.reLaunch({ url: r.landing });
    }).catch(function(err){ console.error("冷启动跳转失败:", err); });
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
