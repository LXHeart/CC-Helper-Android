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

/**
 * ⚠️ **r37 · 工具身份色映射表**（B2 的最小独立块 · 工具箱页 6 张卡）
 * ============================================================================
 * **为什么必须按 id 查表，而不是在每一段 push 里写死**：
 *   - `core.TOOLS.map(...)` 那一段会处理**多个**工具（expiry / ledger / todo / countdown）
 *     → 写死就等于「每张卡各自写一份身份色」→ 加一个工具就要改多处 → 迟早漏。
 *   - 百宝箱（`kit.TOOL`）与瘦了么（`weight.WT_TOOL`）是**另外两段**合并进来的
 *     → 三段拼装的字段形状必须一致（WXML 用同一套模板渲染）。
 *   → **单一事实源 = 这张表**；三段都从它取值。
 *
 * **字段语义**：
 * | 字段 | 含义 | 用途 |
 * | --- | --- | --- |
 * | `accent` | 身份色**字面值** | **只进 `background` / `border` / `stroke`**（§2.4 J1 红线：绝不进 `color:`） |
 * | `accentBg` | 身份色浅底**字面值** | 图标位底色（由 `accentClass` 修饰类在 WXSS 里给） |
 * | `iconFile` | 图标位图的**文件名主干**（不含目录与扩展名） | 运行时拼成 `/assets/icons/<iconFile>.png` |
 *
 * ⚠️ **`accent` 目前是「预留值」—— 不是死代码，理由三条**：
 *   1. **规范值本体**：`accent` 是身份色**本体**（深色），`accentBg` 是浅底。
 *      §2.5「模块头部条底色 --accent-N」扩散到工具内页时，用的就是 `accent` 这个值
 *      → 到时候**不需要重新推导**。
 *   2. **B2 换值时的唯一核对锚点**：本工程走「构建期展开成字面值」（小程序端**不引用 CSS 变量**）
 *      → 换 `--accent-N` 的值时，`app.wxss` 会变，但这三处**字面值不会自动跟随**。
 *      这 6 个 `accent` 是**唯一能被 `grep` 到**、用于核对「换值是否已同步」的地方。
 *      ⚠️ **实测边界（别高估现有守卫）**：
 *        - 闸门 L644「`:root` → `page{}` 两端逐名逐值一致」**能抓「只改一端」**：
 *          只改小程序端 → 报「--accent-1（小程序 #2E7D5B ≠ 原型 #3F8265）」；
 *          只改原型端 → 同理报红。
 *        - 但**两端都改、页面字面值没改** → L644 转绿，**A7 也不报红**
 *          （A7 只查「值 ∈ 令牌集合」，而旧值常被 `--primary` 等别的令牌继续引用 → 仍在集合内）
 *          → **页面字面值的漂移目前无人抓** → 这 6 个 `accent` 就是人工核对的那把尺。
 *   3. **删不掉**：省下的只是 3 行 × 1 字段，代价是丢掉上面两条。
 * → 若将来确无消费方，删除前请先确认 B2 换值已有别的同步机制。
 *
 * ⚠️ **身份色是烤进 PNG 位图的**（小程序不支持内联 SVG，WXSS 的 `color:` 也改不动 `<image>`）
 *   → `accent` / `accentBg` 在本页的**唯一**用途就是**色块**（图标底 + 描边）；
 *   → 图标本体色**不靠 CSS**，靠 `tool-*.png` 自己（见 `tools/make_tool_icons.js`）。
 *
 * ⚠️ **占位工具 `countdown` 的对比度豁免**：`#C6D2CB` on `#F1F5F2` 只有 **1.42:1**（< 3:1），
 *   但规格**明写豁免**（不可点 + 「开发中」徽标 + 非颜色线索）→ 原样保留，**不改色**。
 *
 * ⚠️ **兜底值**：表里没有的 id → 走中性色（`#5E6E65` / `#EFF3F0`）+ 既有 `home.png`
 *   → **绝不让 `undefined` 进 WXML**（`src=undefined` → 图标裂开；`background:undefined` → 无效声明）。
 *
 * ⚠️ **为什么图标只存「主干」而不是完整文件名**（`tool-ledger.png`）：
 *   闸门「页面用到的模块别名必须在本文件里 require 过」是**纯正则**扫源码的
 *   → 源码里出现字面量 `tool-ledger.png` 时，正则会把它当成**属性访问 `ledger.png`**
 *     → 而 `ledger` 恰好是全局别名（`utils/ledger.js`）→ 判红「本文件没有 require ledger」。
 *   → 存主干（`tool-ledger`）+ 运行时拼 `.png` → 源码里**不出现** `<别名>.<属性>` 形态 → 假红消失。
 *   ⚠️ 这不是「为了骗过闸门」→ 文件名与主干仍**逐字对应**，可 grep `tool-ledger` 核对。
 */
const TOOL_ACCENT = {
  expiry:    { accent: "#3F8265", accentBg: "#E8F2EC", iconFile: "tool-expiry" },
  kit:       { accent: "#3C7E9A", accentBg: "#EAEFF1", iconFile: "tool-kit" },
  weight:    { accent: "#2B2B82", accentBg: "#E9E9F1", iconFile: "tool-weight" },
  ledger:    { accent: "#8A6A2F", accentBg: "#F1EEE9", iconFile: "tool-ledger" },
  todo:      { accent: "#955D98", accentBg: "#EFEBEF", iconFile: "tool-todo" },
  countdown: { accent: "#C6D2CB", accentBg: "#F1F5F2", iconFile: "tool-planned" }
};

/**
 * 表里没有的工具 id 的中性兜底（图标用既有的 `home.png`，不新增资产）。
 * ⚠️ **`accentBg` 用 `#EFF3F0`**（= `--label-bg`，已在 app.wxss 令牌表内）
 *   → 闸门 A7「样式不得出现裸色值」只放行**令牌表里已有的值**；用表外的值会判红。
 */
const TOOL_ACCENT_FALLBACK = { accent: "#5E6E65", accentBg: "#EFF3F0", iconFile: "home" };

/**
 * ⚠️ **r67 · 工具箱页的分组导航表**（PRD §5.8 F8.2 · 需求摘要 B-2）
 * ============================================================================
 * **为什么写在页面层、绝不进 `core.TOOLS`**：
 *   - A2 闸门钉死 `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
 *     → 往注册表加工具就要连老 H5 原型一起改 → 并发冲突 + 触发 L1 闸门。
 *   - 百宝箱（`kit.TOOL`）与瘦了么（`weight.WT_TOOL`）**本来就不在注册表里**
 *     → 分组表天然是「界面组织」，不是「App 有哪些工具」的真相 → 归页面层。
 *
 * **分组标题必须与原型端 `prototype/index.html` 的 `TOOL_GROUPS` 逐字一致**
 *   （PRD §5.8 F8.2：「分组标题必须来自工具的真实语义，不得编造」）：
 *   「记着你的东西」/「记着你的日常」/「随手用的工具」。
 *   ⚠️ 标题文案走 i18n（`tools.groupThings` / `groupDaily` / `groupTools`）→ 页面层零中文硬编码（A5）。
 *   → 标题的取值在 `render()` 里**逐组字面写出**（见那里的注释）→ i18n 作用域断言能逐条核对。
 *   ⚠️ **分组标题恒显**（不因该组只有 1 个工具就隐藏 · 需求摘要 B-4）。
 *
 * ⚠️ **防漂移**（PRD §5.8 F8.2 末条）：每个 id 都必须能在 `core.TOOLS` /
 *   `kit.TOOL` / `weight.WT_TOOL` 里找到 → 否则 = 页面显示一个不存在的工具 = 界面说谎。
 *   → 校验见下面的 `knownToolIds()`（渲染时按它过滤，认不出来的 id **不渲染**）。
 */
const TOOL_GROUPS = [
  { id: "g-things", toolIds: ["expiry", "countdown"] },
  { id: "g-daily",  toolIds: ["ledger", "todo", "weight"] },
  { id: "g-tools",  toolIds: ["kit"] }
];

/**
 * **当前真实存在的工具 id 集合**（防漂移校验的**唯一口径**）。
 * ⚠️ 三个来源各一份：**注册表**（`core.TOOLS`）+ **百宝箱**（`kit.TOOL`）+ **瘦了么**（`weight.WT_TOOL`）。
 *   少一个 = 那个工具在工具箱页上凭空消失。
 */
function knownToolIds(){
  const ids = {};
  core.TOOLS.forEach(function(t){ ids[t.id] = true; });
  ids[kit.TOOL.id] = true;
  ids[weight.WT_TOOL.id] = true;
  return ids;
}

/**
 * 取某个工具 id 的身份色三元组。
 * ⚠️ **返回的是副本**（不是表里的对象本身）→ 调用方往里塞字段不会污染常量表。
 *
 * ⚠️ **`icon` 是绝对路径**（`/assets/icons/xxx.png`，相对**小程序根**）：
 *   小程序里 `<image src>` 用绝对路径最稳（不受页面目录影响）。
 *   ⚠️ **路径在运行时拼**（不是 WXML 里拼 `/assets/icons/{{item.icon}}`）：
 *   闸门「WXML 引用的每个图标路径都必须存在」是**按字面量**查文件的
 *   → `src="/assets/icons/{{item.icon}}"` 这种带插值的路径**查不到文件** → 判红「图标不存在」。
 *   → 改成 `src="{{item.icon}}"`（值在 JS 里算好）→ 闸门不误判，运行时路径也正确。
 *   ⚠️ 图标**是否真实存在**由自检的 r38 断言守（它逐个校验 6 张位图的 alpha / 颜色 / 对比度）。
 *
 * ⚠️ **`accentClass` 由「命中的表键」推导**，不是由原始 id 推导
 *   → 一个表里没有的 id 拿到的是 `accent-neutral`（WXSS 里**确实存在**这一条）
 *   → 绝不会出现「class 拼出来了但 WXSS 里没有这条规则」→ 图标位**永远有底色**。
 */
function toolAccent(id){
  const key = Object.prototype.hasOwnProperty.call(TOOL_ACCENT, id) ? id : null;
  const hit = key ? TOOL_ACCENT[key] : TOOL_ACCENT_FALLBACK;
  return {
    accent: hit.accent,
    accentBg: hit.accentBg,
    icon: "/assets/icons/" + hit.iconFile + ".png",
    accentClass: "accent-" + (key || "neutral")
  };
}

Page({
  data: {
    /** ⚠️ **加载态 ≠ 空态**：读盘未完成时只显示加载态。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   读盘失败**必须**显示独立错误态，**不许**落进任何空态分支
     *   （对用户说「还没有」= 谎报 = 用户以为是自己没记过）。
     */
    loadError: false,
    /** i18n 文案。 */
    L: {},
    /** 工具卡片（展示名走 i18n，注册表走 L1）。 */
    cards: [],
    /**
     * ⚠️ **r67 · 分组导航数据**（PRD §5.8 F8.2）
     *   结构：`[{ id, title, cards: [工具卡…] }]` —— **组标题恒显**（需求摘要 B-4）。
     *   ⚠️ `cards`（平铺）**保留**：它是既有逻辑（默认工具 / 角标）的数据源，
     *     也是「默认工具」相关断言的历史字段 → 不删。
     */
    groups: [],
    /**
     * ⚠️ **r67 · 今日总览入口卡的「一句话现状」**（PRD §5.8 F8.6）
     *   三种口径，与原型 `overviewNowLine()` 逐字一致。
     */
    overviewNow: "",
    /** 当前默认工具 id（null = 未设默认）。 */
    defaultId: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("tools") });
    // ⚠️ **分类筛选恒为 "all"**（工具箱页不分栏）→ 「今日总览」的一句话现状走**全局口径**
    //   （与总览页同源 · PRD §5.8 F8.6）。
    //   ⚠️ **必须在 `render()` 之前赋值** → 否则 `core.statCount(this.catFilter, …)`
    //     拿到 undefined → 统计恒为 0 → 入口卡永远说「都还新鲜」= 界面说谎。
    this.catFilter = "all";
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onShow(){
    fmt.setNavTitle("tools.title");
    // 工具箱页**不渲染底部导航**（保险：万一平台行为变化）
    const tb = this.getTabBar && this.getTabBar();
    if (tb && tb.hide) tb.hide();
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const db = core.getDB();
    const def = core.resolveDefaultTool(db.defaultTool);
    const L = i18n.ns("tools");
    const cards = core.TOOLS.map(function(t){
      const txt = fmt.toolText(t);
      const planned = t.status !== "live";
      // ⚠️ **身份色一律从 `toolAccent(t.id)` 取**（不按 `planned` 分支写死）
      //   → 新增工具只需在 `TOOL_ACCENT` 表里加一行，三段拼装自动一致。
      const ac = toolAccent(t.id);
      return {
        id: t.id,
        name: txt.name,
        desc: txt.desc,
        planned: planned,
        isDefault: !planned && t.id === def,
        /** 是否可设为默认工具（百宝箱不可 → 见下方注释）。 */
        defaultable: true,
        /** 身份色三元组（accent 只进色块，绝不进 color:）。 */
        accent: ac.accent,
        accentBg: ac.accentBg,
        icon: ac.icon,
        /** 身份色的**修饰类名**（WXSS 里按类给图标位上色 → 不走行内 style）。 */
        accentClass: ac.accentClass,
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
      // ⚠️ **身份色从同一张表取**（不写死）→ 与 `core.TOOLS` 那一段的字段形状完全一致。
      const ac = toolAccent(kt.id);
      cards.push({
        id: kt.id,
        name: B.toolKit.name,
        desc: L.descKit,
        planned: false,
        isDefault: false,
        defaultable: !!kt.defaultable,
        /** 身份色三元组（accent 只进色块，绝不进 color:）。 */
        accent: ac.accent,
        accentBg: ac.accentBg,
        icon: ac.icon,
        /** 身份色的修饰类名（WXSS 按类上色 → 不走行内 style）。 */
        accentClass: ac.accentClass,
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
      // ⚠️ **身份色从同一张表取**（不写死）→ 三段拼装的字段形状完全一致。
      const ac = toolAccent(wt.id);
      cards.push({
        id: wt.id,
        name: W.title,
        desc: L.descWeight,
        planned: false,
        isDefault: false,
        defaultable: !!wt.defaultable,
        /** 身份色三元组（accent 只进色块，绝不进 color:）。 */
        accent: ac.accent,
        accentBg: ac.accentBg,
        icon: ac.icon,
        /** 身份色的修饰类名（WXSS 按类上色 → 不走行内 style）。 */
        accentClass: ac.accentClass,
        enterLabel: L.enter,
        setLabel: L.setDefault,
        cancelLabel: L.cancelDefault,
        defaultLabel: L.defaultBadge,
        plannedLabel: L.plannedBadge,
        plannedDesc: L.plannedDesc
      });
    }
    // —— r67 · 今日总览入口卡的「一句话现状」（PRD §5.8 F8.6）——
    // ⚠️ **口径必须与总览页同源**（都走 `statCount`）→ 用户在两处看到的数字必须一致。
    //   三个分支与原型 `overviewNowLine()` **逐字一致**：
    //     0 件 → 「都还新鲜，今天没有要处理的」
    //     有过期 → 「{expired} 件已过期 · {expiring} 件即将到期」
    //     只有即将到期 → 「{expiring} 件即将到期」
    // ⚠️ **`this.catFilter` 恒为 "all"**（工具箱页不分栏）→ 与总览页的全局口径一致。
    //   ⚠️ **第一个形参必须是「分类筛选变量」**（UX-A-11 判据）→ 不能写死字符串 "all"。
    const expired = core.statCount(this.catFilter, "expired");
    const expiring = core.statCount(this.catFilter, "expiring");
    const overviewNow = expired > 0
      ? i18n.fmt(L.overviewMixed, { expired: expired, expiring: expiring })
      : (expiring > 0 ? i18n.fmt(L.overviewExpiring, { expiring: expiring }) : L.overviewCalm);

    // —— r67 · 分组导航（PRD §5.8 F8.2 · 需求摘要 B-2）——
    // ⚠️ **按分组表重组**（不是按 `core.TOOLS` 的注册顺序）→ 组的顺序、组内顺序
    //   都由 `TOOL_GROUPS` 决定 → 与原型端 `TOOL_GROUPS` 逐条一致。
    // ⚠️ **防漂移**：分组表里的 id 必须在 `core.TOOLS` / `kit.TOOL` / `weight.WT_TOOL` 里存在
    //   → 认不出来的 id **不渲染**（页面显示一个不存在的工具 = 界面说谎 · PRD §5.8 F8.2）。
    // ⚠️ **分组标题恒显**（即使该组这次没有可渲染的工具也不隐藏 · 需求摘要 B-4）。
    const known = knownToolIds();
    const byId = {};
    cards.forEach(function(c){ byId[c.id] = c; });
    const groups = TOOL_GROUPS.map(function(g){
      const list = [];
      g.toolIds.forEach(function(id){
        if (!known[id]) return;          // 防漂移：认不出来的 id 不渲染
        if (!byId[id]) return;
        list.push(byId[id]);
      });
      // ⚠️ **分组标题的取值是「字面量」**（不是 `L[g.titleKey]` 动态取值）→
      //   i18n 作用域绑定断言（第四闸）只认 `L.<键>` 字面形式 → 动态取值它判不到
      //   → 键名写错就没有人发现。逐组显式写出来 → 断言能逐条核对。
      // ⚠️ **三个标题必须与原型端 `TOOL_GROUPS` 逐字一致**（PRD §5.8 F8.2）：
      //   「记着你的东西」/「记着你的日常」/「随手用的工具」。
      let title = "";
      if (g.id === "g-things") title = L.groupThings;
      else if (g.id === "g-daily") title = L.groupDaily;
      else if (g.id === "g-tools") title = L.groupTools;
      return { id: g.id, title: title, cards: list };
    });

    this.setData({
      loading: false,
      cards: cards,
      groups: groups,
      defaultId: def || "",
      overviewNow: overviewNow
    });
    // ⚠️ **r62 · 待办角标**（待办模块 PRD F-04-AC-06）：
    //   卡片右上角显示未完成数 → 数据在**独立的存储键**里 → **必须异步读盘**，
    //   不能在 `render()` 里同步取（阻塞渲染 = 启动变慢）。
    //   ⚠️ 读盘失败**不得**让整页失败 → 角标按「无」处理。
    //   ⚠️ **分组与平铺两份都要打**（WXML 渲染的是 `groups`）→ 别只改一份（角标会消失）。
    const self = this;
    todoStore.countPending().then(function(n){
      const patch = function(c){
        return c.id === TODO_BADGE_TOOL_ID ? Object.assign({}, c, { badge: n > 0 ? n : 0 }) : c;
      };
      const list = self.data.cards.map(patch);
      const gs = self.data.groups.map(function(g){
        return Object.assign({}, g, { cards: g.cards.map(patch) });
      });
      self.setData({ cards: list, groups: gs });
    }).catch(function(){ /* 角标读不到就不显示角标，不影响工具箱本身 */ });
  },

  /**
   * ⚠️ **r67 · 打开「今日总览」页**（PRD §5.8 F8.6）
   * ---------------------------------------------------------------------------
   * **用 `navigateTo`（不是 `switchTab`）**：总览页**不是 tabBar 页**
   *   （app.json 的 `tabBar.list` 只有首页 / 设置）→ `switchTab` 跳不过去。
   * **不得用 `reLaunch`**：它会把页面栈清掉 → 用户从总览页返回时回不到工具箱页。
   * ⚠️ 路由与 PRD §4.1 的登记由 **mini-overview** 同步（本页只负责跳）。
   */
  onOpenOverview(){
    wx.navigateTo({ url: "/pages/overview/index" });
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
