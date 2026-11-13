# T-project-003 IA 原子切换：今日总览提首 + 工具箱页退役 + 导航机制改造 + 总览重写（mini-frontend）

周期：DEV-project-20261113-01　输入基线：六模块需求 2026-11-06-3 / 原型 2026-11-06-4 修订1　代码基线：T-project-001 产出
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.1~§3.4（**按选型提案 AS-1 的方案 A 编写**）。

依赖：T-project-001；**AS-1 裁定**　关联：D-185、D-186、D-191~D-198、D-205；project prd §4.4 / §5.9（F9.1~F9.8）、project F-01（A24~A33 现行项）；expiry F-01 F1.1　契约：IF-project-02（设置中心路由参数，仅作为调用方）　估计文件：`app.json`、`app.js`、`pages/tools/*`（删 4）、`custom-tab-bar/*`、`pages/overview/*`（重写 4）、`pages/home/index.{js,wxml,json}`、`pages/add/index.js`、`pages/alert/index.js`、`pages/category/index.js`、`pages/detail/index.js`、`pages/ledger/{capture,settings}.js`、`pages/todo/capture.js`、`pages/weight/{settings,voice}.js`、`i18n/index.js`（overview 命名空间）、`tools/{minicheck,mutation-check}.js`、`docs/requirements/project/prd.md`（页面表一行）

## 任务目标

冷启动第一页是今日总览；总览提供左侧五模块抽屉、独立四快捷与四模块概览；工具箱页不复存在；全仓不再使用原生 tabBar 机制，所有跳转经 `navigateTo` / `navigateBack` / `reLaunch`；保质期首页保留自绘底栏。完成后从总览可进入并返回全部五个模块，任一模块进入设置页后返回仍是原页面实例。

**为什么是一个任务**：三件事互为前提——①四个模块的入口现在只在工具箱页，删它必须同时有新总览的抽屉；②新总览用 `navigateTo` 进保质期首页，要求首页先退出 tab 页身份；③删 `tabBar` 配置必须同时改完全部 `switchTab` 调用。任何拆分都会留下不可运行的中间态。

## 实现要求

- **范围（要改）**
  1. `app.json`：删 `pages/tools/index` 行；`pages/overview/index` 移到首位；删 `tabBar` 块（`:48-64`）。
  2. 删除 `miniprogram/pages/tools/` 四件套。该页的身份色表、待办角标逻辑如抽屉需要则迁入总览页。工具图标等静态资源先核对引用再决定去留。
  3. `app.js`：`ready` 结果（成功与失败兜底两处）去掉 `landing` 字段及相关注释。
  4. `custom-tab-bar/`：`onTapFirst` 改为无操作（底栏只在保质期首页出现，首项恒为已选中）；`onTapSettings` 改 `navigateTo /pages/settings/index?focus=expiry`；删除 `overview` 分支、`firstLabel`、`hide()` 及其 wxml 绑定；改写头部注释（去「工具箱页」表述）。
  5. `pages/home/`：`index.json` 增 `usingComponents` 引入底栏组件，wxml 末尾放组件标签；删 `getTabBar` 调用（`:102-103`）；删 `onBackToTools`（js `:456-459`、wxml `:20`）——返回由原生导航栏承担。
  6. `pages/add/index.js:183-184`、`pages/alert/index.js:58-59`、`pages/category/index.js:45-46`、`pages/detail/index.js:62-63`：删除 `getTabBar…hide()` 两行（这些页现状即无底栏，保持）。
  7. `switchTab` 13 处清零：
     - 回保质期首页（`pages/add/index.js:1268`、`:1291`，`pages/detail/index.js:200`）→ 页面栈内有首页则 `navigateBack` 回到它，否则 `reLaunch /pages/home/index`。
     - 去设置（`pages/add/index.js:920`、`pages/ledger/capture.js:362`、`pages/todo/capture.js:283`、`pages/weight/voice.js:302`、`pages/ledger/settings.js:88`、`pages/weight/settings.js:228`、`:234`）→ `navigateTo /pages/settings/index?focus=common`。设置页在 T-project-004 重写前会忽略该参数，属预期过渡。
     - `custom-tab-bar/index.js:56`、`:60` 见第 4 条；`pages/overview/index.js:542` 随总览重写消失。
  8. `pages/overview/` 四件套按 architecture.md §3.4 重写：页头（模块按钮 + 标题 + 本地日期）、左侧五模块抽屉、独立四快捷、四模块概览（物品 / 今日记账 / 待办 / 瘦了么）、单卡失败态；撤评分环、明细列表、7 日条、本月收支、全部物品出口、底栏引入与 `syncTabBar`。进入模块统一 `navigateTo`。
  9. 闸门随批重锚：`tools/minicheck.js` 的页面清单（`:302`、`:306`、`:345`）、PRD 页面表对账（`:357`、`:374`、`:388-392`）、tabBar 断言（`:409`）、四件套目录清单（`:429`）、`:837`、`:2618`、`:2652`、`:2699`、`:4528`（DoD 69）、`:5623`（UX-A-29 页面清单）；`tools/mutation-check.js` 中锚在本任务改动 / 删除文件上的项。以实跑结果为准，逐项记录处置。
  10. `docs/requirements/project/prd.md` 页面表：工具箱页一行随退役更新（minicheck 现读现比）。只改这一处事实行。
- **范围（不做）**：设置页重写与模块设置入口改向（T-project-004）；`pages/ledger/index.js:285`、`pages/weight/index.js:305` 的 `onSettings` 本任务**不动**（仍直达业务设置页，避免设置中心重写前业务设置不可达）；i18n 的 `tools.*`、`backToTools` 等死键（T-project-005）；`tools/l2-smoke.js`（T-project-006）；提醒中心等页面是否新增底栏（不在本周期范围，见 architecture.md §8）。
- **依据**：project prd §4.4.1~§4.4.2、§5.9；project F-01（内容块顺序以 F9.2 为唯一权威）；原型 `prototype/index.html:3331-3369`（总览）、抽屉与五模块来源（`core.TOOLS` + `weight.WT_TOOL` + `kit.TOOL`）。
- **约束**：概览聚合优先复用各模块 L1 既有函数；确需新增放 `ledger.js` / `todo.js` / `weight.js`，**不得改 `core.js`**（逐字节副本）；待办卡用 `todoStore.loadState()` + `isReadError()`；失败不显示 0；不上报 `home_view`；生产不渲染「演示数据」标记；页面层零中文（文案进 i18n）；令牌零裸色；热区 ≥ 44px；不新建 utils 文件（「回到栈内某页否则 reLaunch」3 处调用，内联或放既有页面辅助模块）。
- **阅读范围**：architecture.md §3.1~§3.4；`pages/overview/index.{js,wxml}` 现状；`custom-tab-bar/index.js`；project F-01 的 F9 与 A24~A33；design-direction / design-tokens 相关节。
- **执行段**（单席；**第 1~3 段完成前全仓不可运行，不交接、不跑冒烟**）
  1. `app.json` + 工具箱页删除 + `app.js`。
  2. 底栏组件改造 + 首页引入 + 四页 `getTabBar` 删除 + 13 处 `switchTab`。
  3. 总览重写（先页头 / 抽屉 / 四快捷，保证模块可达；再四概览与失败态）。
  4. 导航冒烟（下表）。
  5. 闸门重锚 + PRD 页面表一行；轻量六闸跑绿。
  6. 实现截图对照原型，交 QA。

## 完成标准

- [ ] grep：`switchTab`、`getTabBar`、`pages/tools`、`onBackToTools` 在 `miniprogram/`（除 `i18n/`）零命中
- [ ] 导航冒烟清单全部通过并留记录（微信开发者工具）
- [ ] F9.1~F9.8 与 A24~A33 现行适用项逐条自查（A32 标注为原型验收项，生产不适用）
- [ ] `npm test` 与轻量六闸全绿；闸门处置清单入回执
- [ ] 总览截图（375×812、390×844）对照原型，前端视觉自查记录
- [ ] 回传：文件清单、基线、冒烟记录、仍未验证项（如实列出）

## 给主理人的回执栏

{实际完成状态 / 偏差 / 冒烟结果 / 闸门处置清单 / 移交 T-project-004 的注意事项}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用操作 | 必需结果 | 失败时暂停的依赖 |
|---|---|---|---|---|
| 冷启动 | 第 1~3 段 | 开发者工具清缓存重启 | 落今日总览，无跳转闪烁，无报错 | 全部后续 |
| 五模块往返 | 同上 | 抽屉依次进保质期 / 记账 / 待办 / 瘦了么 / 百宝箱，原生返回 | 均回总览，概览数据随 `onShow` 刷新 | 批 3 模块任务 |
| 四快捷 | 同上 | 依次点四个快捷 | 进对应新增页，返回回总览 | 同上 |
| 保质期底栏 | 第 2 段 | 首页点「＋」「设置」 | 进新增页 / 设置页，返回回首页且筛选状态仍在 | T-project-004 |
| 去设置保活 | 第 2 段 | 记账新增页填表 → 识别页缺密钥点「去设置」→ 返回两次 | 表单内容仍在 | T-project-004、模块任务 |
| 模块根页为栈底 | 第 2 段 | 新增物品保存后落首页（reLaunch 分支）→ 点导航栏「返回首页」 | 回总览 | — |
| 单卡失败 | 第 3 段 | 构造待办读盘错误态 | 仅待办卡显示失败态，其余卡正常 | — |

- 风险 / 审查维度：导航回归面（全模块可达性）；平台机制变更（AS-1）；视觉还原。
- 视觉依据：`docs/requirements/project/prototypes/design-direction.md`、`design-tokens.md`；原型视图 `project-overview*`（2026-11-06-4 修订1）。
- 可写路径：上列生产文件；`miniprogram/i18n/index.js`（仅 overview 相关命名空间，写入经主理人排队）；`tools/{minicheck,mutation-check}.js` 与 `docs/requirements/project/prd.md` 页面表一行（需主理人授权）。
- 集成 / Git 负责人：主理人指定唯一提交人；**本任务一个提交**。

## 就绪与切片验收

- 切片结果：用户冷启动即见今日总览，可进出全部模块；工具箱页与原生 tabBar 机制退场。
- 状态：blocked
- blockers：① AS-1（是否移除原生 tabBar 挂载机制）未裁定——若选方案 B，本任务书第 1 条的 tabBar 部分、第 4~7 条需重出；② 跨区写入授权（闸门与 PRD 页面表）；③ T-project-001 未完成。
- 就绪条件：三项 blockers 解除。
- 首条验证：冷启动落今日总览。
- 本批收口：冒烟清单 + 轻量六闸 → 移交 T-project-004；QA 做视觉复核与入口回归。
- 业务回链：project F-01（F9、A24~A33）→ 本任务；A34 / A35（统一设置）待 T-project-004；模块根页返回（各模块 F 文档）由本任务提供机制、模块任务验收。
- 新增支撑设施：无。
- 重构例外：不适用（无兼容窗口；原子切换）。
