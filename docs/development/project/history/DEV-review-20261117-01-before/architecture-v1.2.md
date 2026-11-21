# 项目外壳（project）架构设计 · ②开发周期

当前版本：v1.2　状态：草案，待主理人确认。含**一项选型变更提案 AS-1（未决，需主理人裁定是否提交用户）**与一项授权内技术细化 ARCH-02（待主理人核验）　关联需求：六模块需求 2026-11-06-3 + 整合原型 2026-11-06-4 修订1（`docs/requirements/`；D-185~D-187、D-191~D-198、D-199~D-204、D-205~D-211、D-167、D-168、D-179、D-180）　周期：DEV-project-20261113-01　恢复入口：`docs/requirements/WORKING-CONTEXT.md`（C-015 节）

代码基线：commit `1a00e72`（工作区干净）。本文行号均为该基线实测，实现时以符号名为准、行号仅作定位。

**api-contract.md：N/A，不建文件。** 依据 D-010（零后端、零云函数、零账号）：无 HTTP / 云函数 / 事件回调接口，不存在跨端对接契约。跨模块内部约定（utils 层信封、导航参数）以 IF-ID 最小登记在 §3.9，版本随本文。

数据模型与迁移：同目录 `data-model.md`。任务书：`tasks/`（11 份）。

---

## 1. 端组合与模块划分

仅**微信小程序原生端**一个端。无管理端、无服务端、无云函数（D-010 / D-019 / D-172）。资金类需求三件套：本次无资金流（记账为本机记录，不涉及支付 / 扣款）。

### 1.1 生产架构快照（基线 1a00e72）

- **页面 36 页**（`miniprogram/app.json`）：expiry 6（home / add / detail / settings / category / alert）+ kit 10 + weight 7 + ledger 6 + todo 5 + 外壳 2（tools、overview）。`pages[0] = pages/tools/index`，`pages/overview/index` 在末位。
- **模块入口现状**：记账 / 待办 / 瘦了么 / 百宝箱的模块首页入口**只在工具箱页**（`pages/tools/index.js` 的 `onEnter`）；今日总览只有四个「快速开始」直达新增页。
- **tabBar**：`custom: true`，`list` 2 项（home / settings）。自定义组件 `miniprogram/custom-tab-bar/`（首页 · 中央「+」· 设置）由框架在两个 tab 页自动渲染；今日总览通过 `usingComponents` 显式引入同一组件（首项标签换「总览」）；add / alert / category / detail 四页调用 `getTabBar().hide()`（非 tab 页，实为空操作，现状无底栏）。
- **导航栏**：全部默认导航栏（D-175）；全仓未使用 `navigationStyle: custom` 与 `wx.hideHomeButton`。保质期首页是 tab 页、无原生返回键，故有自绘 `onBackToTools` 按钮。
- **utils 18 个文件**（Glob 实测；C-015 记 19，见 §8-5）：`core.js`、`weight.js`、`ledger.js`、`todo.js`、`kit.js`、`lunar.js`、`calendar.js`、`format.js`、`alerts.js`、`storage.js`、`todo-store.js`、`ai.js`、`ledger-ai.js`、`todo-ai.js`、`weight-ai.js`、`kit-img.js`、`track.js`、`weight-handoff.js`。已核读并确认职责的：
  - `core.js`（1143 行）：L1 纯逻辑，无宿主 API；含 `TOOLS` 注册表、`DEFAULTS`、`exportPayload()`；与 `prototype/core.js` **逐字节一致**（minicheck A2），原型经 `<script src="core.js">` 加载。
  - `storage.js`（657 行）：主库 `shelf-life-manager-v1` + prefs 影子键 + 损坏副本键；`load()` 白名单合并 + `migrate()`；串行写队列；`clearAll()`。依赖 core / weight / ai / i18n，不依赖 todo-store。
  - `todo-store.js`（275 行）：独立键 `shelf-life-manager-v1_todo`，四态读盘（`isReadError()` 唯一判据）；仅依赖 `todo.js`。
  - `todo.js`：L1，`exportTasksJSON()` 输出 `{version, updatedAt, tasks}`。
  - `kit.js` / `weight.js`：各含工具注册元数据 `kit.TOOL` / `weight.WT_TOOL`（均带 `defaultable:false`）。
  - `weight-handoff.js`：进程内内存交接，不落盘。
  - 其余文件职责按文件名与引用关系归类，本轮未逐一核读。
- **i18n**：`i18n/index.js` + 5 个数据文件；页面层零中文（minicheck A5）。
- **tests**：`miniprogram/tests/` 37 文件（35 个 `*.test.js` + 2 helper）；`npm test` = `node --test "miniprogram/tests/*.test.js"`，基线 572 用例。
- **闸门**：`tools/selfcheck.js`、`dod_coverage_check.js`、`minicheck.js`（184 项）、`mutation-precheck.js`（661 锚离线预检）、`verify-optimize.js`（28 项）、`docnums.js`；全量变异 `mutation-check.js`（约数小时）；L2 冒烟 `l2-smoke.js`（需微信开发者工具）。

### 1.2 本周期目标 IA（35 页；导航机制按 AS-1 推荐方案 A 描述）

```
pages/overview/index        ← pages[0]，冷启动第一页（今日总览，栈底）
├─ expiry：home add detail category alert
├─ kit：index calc img collage photo beads devtool qrcode kinship lunar
├─ weight：index add stats list detail settings voice
├─ ledger：index add capture stats detail settings
├─ todo：index add capture detail export
└─ pages/settings/index     ← 统一应用设置中心（各模块入口 ?focus= 直达分组）
```

`pages/tools/index` 退役删除（D-186）；`pages/overview/index` 提首位；页面数 36 → 35。这三点与 AS-1 无关，两案皆然。

---

## 2. 技术选型

| 维度 | 选型 | 被否方案与理由 | 依据 |
|---|---|---|---|
| 小程序端 | 原生 WXML / WXSS / JS | 既有栈，不重提案 | 项目既有；C-015 约束 |
| 后端 | 无（纯本地） | 既有决定，不重提案 | D-010 / D-019 / D-172 |
| 管理后台 | 无 | 不适用 | — |
| 数据存储 | `wx.setStorage` 本地：主库 + prefs 影子键 + todo 独立键 | 既有决定 | expiry F-07 / todo F-07 |
| 鉴权 | 无账号；隐私授权走 `open-type="agreePrivacyAuthorization"`（DoD 52 方案 A） | 既有决定 | expiry prd §14.3 |
| 底部导航 | 自绘 custom-tab-bar 组件（保留）；**其挂载机制是否继续走 `app.json tabBar` 为 AS-1，未决** | 见 §3.2 | 既有选型 + AS-1 |
| 部署 | 微信开发者工具上传，用户提审；无服务部署 | — | C-015 |
| 测试 | `node --test` + 六闸 + L2 冒烟 | 既有 | package.json |

不引入任何新依赖、新框架、新进程。schema v4→v5 是数据模型变更（D-187 已决），不是选型变更。

---

## 3. 系统设计 · 本周期增量

### 3.1 IA 与导航栈规则（D-186 / D-205 / project prd §4.4.2）

与 AS-1 无关的部分：

- **冷启动**：`pages[0]` 即今日总览，无需启动跳转。`app.js` 删除 defaultTool 脏值写回（`:84-94`）、落点分流（`:102-104`）与启动 `wx.reLaunch`（`:135` 一段）；`ready` 结果不再携带 `landing`。
- **工具箱页删除必须与新总览同批**：四个模块的入口现只在工具箱页，删它之前总览必须已提供五模块抽屉。
- 录入 / 统计 / 设置子页只留一个返回出口（D-205）。

方案 A 下的规则（方案 B 见 §3.2）：

- **进入模块**：总览 → 模块页统一 `navigateTo`，总览保活在栈底，返回后 `onShow` 刷新概览。
- **返回**：由**原生导航栏返回键**承担。模块根页若成为栈底（被 `reLaunch` 直达），平台自动显示「返回首页」按钮回 `pages[0]` = 总览。页面内不自绘返回 / 回总览按钮：保质期首页 `onBackToTools`（js `:457`、wxml `:20`、i18n `backToTools` `:757`）删除。
- **栈深**：模块间互跳必须经总览（抽屉只在总览），最深链路 总览 → 模块根 → 模块内页 → 识别页 → 设置中心 → 业务子页 ≤ 6，低于平台上限 10。
- 模块内既有 12 处 `reLaunch`（多为 `navigateBack` 失败时回模块首页的兜底）保持不动。

### 3.2 AS-1 选型变更提案：自绘底栏是否继续经 `app.json tabBar` 挂载（**未决**）

**为什么是提案而不是直接决定**：派发约束把 custom-tab-bar 列为须沿用的既有选型。下述推荐方案保留自绘底栏组件，但撤销其 `app.json tabBar` 挂载机制，属于对既有选型的实质调整；按选型铁律，架构师只出提案，不代答。

**问题**：D-210 的统一设置中心要求——各模块设置入口可从任意页（含非 tab 页、含未保存表单页）进入，返回后恢复来源页的筛选 / tab / 滚动 / 草稿（project A34 / A35；expiry F-05-AC-10~13；ledger F-02-AC-21 / AC-24、F-06-AC-11 与 AC-13~16；todo F-07-AC-09 / AC-12、F-08-AC-11~12；weight F-07-AC-17~19）。现状设置页是 tab 页，只能 `switchTab` 进入，而 `switchTab` 会关闭全部非 tabBar 页面，来源页实例不存活——这是 D-208 所记「待办设置返首页误跳保质期」的机制根源。

**方案 A（推荐）：撤销 tabBar 挂载，设置中心与保质期首页成为普通页**
- 做法：删 `app.json` `tabBar` 块；全仓 `switchTab` 改 `navigateTo` / `navigateBack` / `reLaunch`；自绘底栏组件保留，仅保质期首页在 wxml 显式引入（先例：今日总览现有写法）；总览撤底栏（D-198）；设置中心无底栏（expiry F-05）。
- 适用：来源恢复靠页面栈保活，零额外状态机制；返回即原页面实例，草稿 / 滚动 / 识别中间态天然保留。
- 成本：13 处 `switchTab`、8 处 `getTabBar` 调用点改造（后者 4 处本为空操作，直接删）；minicheck 约 6 条 tabBar 相关断言与对应变异锚重写。
- 风险：一次性导航回归面覆盖全模块（由冒烟清单与 l2-smoke 兜）；保质期首页左上角改为原生返回键，自绘返回按钮删除（需求 F1.1 的「返回外壳按钮」由原生键承担，见 §8-4）。
- 演进：将来若需要全局多 tab 底栏，须重新引入 tabBar 机制或逐页引入组件。

**方案 B：保留 tabBar 挂载，来源状态快照后重建**
- 做法：`tabBar.list` 维持 [home, settings]，设置中心仍是 tab 页。各模块入口 `switchTab`，目标分组经全局变量传递（`switchTab` 不能带参）；跳转前把来源页状态（筛选 / tab / 滚动 / 未保存表单 / 识别结果）快照进全局变量；设置页自绘返回按钮按快照重建来源页并回填；设置页须隐藏底栏；保质期首页继续保留自绘返回按钮（改指总览）。
- 适用：不动平台 tabBar 机制，相关闸门断言基本不变；与原型的「记录来源点再恢复」做法（`prototype/index.html:4120-4190`，单页应用）同构。
- 成本：每个可进设置的来源页（保质期首页与添加页、记账首页 / 新增 / 识别、待办列表 / 新增 / 识别、瘦了么首页 / 语音 / 设置子页等十余页）各写一套快照与恢复；今后每新增一个设置入口都要补。
- 风险：返回是重建而非原页——滚动位置、输入焦点、录音 / 识别进行态难以完全恢复，上述「草稿未丢 / 回原位置」类 AC 的达成依赖逐页实现质量，回归面分散在十余页的状态细节里。
- 演进：与平台机制一致，扩 tab 数量直接改 list。

**推荐**：方案 A。理由是它把十余页的状态恢复问题化为零（平台保活），验收确定性高；代价是一次性的导航与闸门改造。**在裁定前**：批 0（T-project-001 / 002）不受影响可先行；T-project-003 及其后续按方案 A 编写并处于阻塞。选方案 B 时 T-project-003 的导航段与 T-project-004 的来源返回段需重出，其余任务书不变。

**ADR**：本项满足三条件（联动面大、脱离上下文费解、有真实权衡）。裁定并获 D-ID 后，由架构师补 `docs/development/project/decisions/` 下 ADR；本轮不落 ADR 文件。

### 3.3 方案 A 的导航调用点改造面（基线实测，T-project-003 输入）

- **`switchTab` 13 处**：
  - 去设置页 8 处：`custom-tab-bar/index.js:60`；`pages/add/index.js:920`；`pages/ledger/capture.js:362`；`pages/ledger/settings.js:88`；`pages/todo/capture.js:283`；`pages/weight/settings.js:228`、`:234`；`pages/weight/voice.js:302`。改 `navigateTo /pages/settings/index?focus=…`。后三处（业务设置页跳应用设置）是旧方向，T-project-004 把业务设置页改为中心子页时删除。
  - 回保质期首页 5 处：`custom-tab-bar/index.js:56`；`pages/add/index.js:1268`、`:1291`；`pages/detail/index.js:200`；`pages/overview/index.js:542`。add / detail 改为「栈内有首页则 `navigateBack` 回到它，否则 `reLaunch`」；底栏首项在首页恒为已选中（无操作）；overview 一处随总览重写消失。
- **`getTabBar` 8 处**：home `:102`（设选中态）改为显式引入组件，组件默认选中即首页，无需设态；add `:183`、alert `:58`、category `:45`、detail `:62` 四处为空操作，删除（这些页维持无底栏）；overview `:162`、settings `:71`、tools `:206` 随页面重写或删除消失。
- **其他**：`pages/home/index.js:458`（reLaunch 工具箱）随 `onBackToTools` 删除；`pages/overview/index.js:513`（`redirectTo /pages/tools/index`）随总览重写删除；`pages/ledger/index.js:285`、`pages/weight/index.js:305` 的 `onSettings`（现直达业务设置页）在 T-project-004 改向设置中心对应分组。
- **底栏组件改造后动作**：首项无操作；「＋」`navigateTo /pages/add/index?from=fab`（不变）；「设置」`navigateTo /pages/settings/index?focus=expiry`。组件内 `overview` 分支（`firstLabel`）与 `hide()` 成为死代码，清理。

### 3.4 今日总览重写（D-191~D-198 / project F-01 F9.1~F9.8，T-project-003）

`pages/overview/index.{js,wxml,wxss,json}` 按原型 `renderOverview()`（`prototype/index.html:3331-3369`）重写：

1. **页头**：左上「模块」按钮 + 标题 + 本地日期。按钮开**左侧五模块抽屉**（D-194；宽 `min(320px, calc(100% - 40px))`，F9.8）：保质期管家 / 记账 / 待办 / 瘦了么 / 百宝箱。来源：expiry / ledger / todo = `core.TOOLS`，weight = `weight.WT_TOOL`，kit = `kit.TOOL`（project prd §4.4.1）。抽屉只在总览使用，页内实现，不抽公共组件。
2. **独立四快捷**（D-195）：记物品 / 记一笔 / 加待办 / 记体重 → 既有四个新增页。
3. **四模块概览**（D-196 / D-198）：物品概况（已过期 / 即将到期 / 管理中，整宽，「查看物品」）；**今日**记账（今日支出 / 今日收入 / 今日笔数，按记录日期等于本地今日累加，整宽，「查看记账」）；待办紧凑卡（今日到期 / 已逾期）；瘦了么紧凑卡（今日体重或上次记录 + 较上次）。百宝箱不设概览。聚合优先复用各模块 L1 既有函数，确需新增放各模块 L1，不动 `core.js`。
4. **失败不伪 0**（F9.5）：单卡读盘失败显示该卡失败态；待办卡用 `todoStore.loadState()` + `isReadError()`（现有写法保留）。
5. **撤除**：评分卡与 canvas 环（D-193）、即将过期明细列表、总览侧 7 日条、本月收支、全部物品出口块、底栏引入与 `syncTabBar`。**保质期首页已有 7 日条实现**（`pages/home/index.js` `weekStrip()`，wxml `:62`），D-198「7 日条移入物品模块」在生产上只需删总览侧，并核对首页侧位置在统计卡下方（project F-01 C-2）。
6. 不上报 `home_view`（F9.7）。生产不渲染「演示数据」标记（project F-01 A32 是原型验收项；生产读本机真实数据）。

### 3.5 统一应用设置中心（D-208 / D-210 / D-167，T-project-004）

`pages/settings/index` 由 expiry 单模块设置（现 wxml 分组：提醒 / 数据 / 录入 / AI 能力 / 隐私 / 关于）重写为分组中心（原型 `mp-app-settings`，`prototype/index.html:3926-3995`）：

- **分组**：保质期（提醒 / 录入 / 物品分类入口）· 记账 · 待办 · 瘦了么 · 通用（共用识别密钥 / 数据 / 隐私 / 关于）。识别密钥、使用数据开关、隐私说明、版本、全量数据管理只维护一份，在通用组。
- **入口定位**：`/pages/settings/index?focus={group}`（IF-project-02；方案 B 下改由全局变量传递）。总览不设设置入口（project prd §4.4.5）。
- **业务子页**：记账组、瘦了么组各有一行进入既有 `pages/ledger/settings`、`pages/weight/settings`（只留业务项）；子页内原「去应用设置」入口删除；子页返回回中心。
- **来源返回**：方案 A 下 = 原生返回回真实来源页（页面实例保活），不建来源序列化机制。
- **待办区块（D-167，view-id `mp-todo-export`）**：「本机有 N 条待办（M 条已完成）」+「导出待办 JSON」（进 `pages/todo/export` 导出执行页，该页保留）+「清空待办」（二次确认，仅 todo 范围，同时清会话草稿 / 语音临时态 / 撤销上下文）。「清除已完成」入口在列表页（todo F-02），不在本区块；导出执行页内现有的清空类按钮按 todo F-07 两动作口径移出（T-todo-001）。
- **全量数据（通用组）**：导出调 `storage.exportBackup()`（12 键，IF-project-01）；清空全部调扩展后的 `storage.clearAll()`（IF-project-03），确认文案明示覆盖 expiry / ledger / todo / weight / 共享密钥 / 临时态；成功后留在中心显示完成状态；有失败项时显示失败明细，不显示完成状态（expiry F-07-AC-12~14、F-05-AC-12~13）。
- **必须保真的既有红线**：导出按钮即隐私同意按钮（`<button open-type="agreePrivacyAuthorization" bindagreeprivacyauthorization=…>`，现 wxml `:56-57`，DoD 52 方案 A）；「目前只能导出、暂不支持导回」提示（DoD 61①）；示例数据入口仅 develop / trial 渲染；读盘失败态排在 loading 之后、内容之前且不复用空态文案。

### 3.6 L1 `core.js` 改动与原子同步链（T-project-001）

`miniprogram/utils/core.js`：删 `TOOLS` 的 countdown 注册行（`:58-63` 内，D-185）；删 `resolveDefaultTool`（定义 `:71`、导出 `:1129`）；`DEFAULTS` 删 `defaultTool`（`:205`）并 `schemaVersion: 4 → 5`；清理文件头与 `:29-38` 的旧注释及 `exportPayload()` 处「恰好 10 键」过时注释。`exportPayload()` 键集不变（11 键，本就不含 defaultTool），仅 `schemaVersion` 值随之为 5。

**必须同一任务内完成，缺一即运行时报错或闸门红**：

1. `prototype/core.js`：逐字节副本（minicheck A2）。
2. `prototype/index.html`：`:5225` `window.__APP__` 对象简写引用了 `resolveDefaultTool`（原型内唯一引用），不删则 ReferenceError；`:2749-2788` 原型 migrate 只到 v4，补 `v < 5` 段。
3. `docs/requirements/expiry/prd.md` §14.5.1 成员表（`:3244` 附近仍列 `resolveDefaultTool`）与 `:3141`「51 个函数 + 8 个随附常量…共 61 个成员」计数——minicheck `:455` 现读现比（DoD 88③）。
4. **工具箱页最小手术**：`pages/tools/index.js:227` 直接调用 `core.resolveDefaultTool`，且该页在 T-project-003 之前仍是冷启动首页——必须同批删除其设默认逻辑（`:227`、`:240-251`、`:278-288`、`:310-320`、`:433-460`、wxml `:68`、`:80-81`）与分组表 / 身份色表中的 countdown 项，否则过渡期首页崩溃。只删不重构。
5. `utils/storage.js`（白名单 / fresh 对象 / `clearAll` 重置对象 / `migrate`）、`app.js`（defaultTool 段）、`utils/kit.js`（`:21`、`:38`）、`utils/weight.js`（`:77`、`:87`）。
6. 闸门：`tools/selfcheck.js` 8 处 `schemaVersion === 4`（`:982`、`:1761`、`:1815`、`:1839`、`:2386`、`:9232`、`:9274`、`:9428`）；`tools/minicheck.js` `:455`、`:516`、`:684`、`:860`、`:5853`；相关变异锚。
7. 受牵连单测（§7.4），含 `core.TOOLS.length` 4 → 3 的断言。

第 1~3、6 项落在 `prototype/`、`docs/requirements/`、`tools/`，不在②小程序席默认可写范围，写入者由主理人指定（§8-3）。

### 3.7 defaultTool / defaultable 全链移除（D-187；终验 = 收口时全仓 grep 零命中）

基线命中：`app.js`（`:10` 注释、`:84-104`）；`i18n/index.js`（`:574-575` `tools.setDefault / cancelDefault`、`:1278-1279` `toast.setDefault / cancelDefault`）；`pages/tools/index.{js,wxml}`；`utils/core.js`；`utils/storage.js`（`:167-172` 白名单合并行与 `rawDefaultTool` 返回、`:188-189` 损坏分支 fresh 对象、`:574` `clearAll` 重置对象）；`utils/kit.js`（`:21`、`:38`）；`utils/weight.js`（`:77`、`:87`）。grep 口径：`defaultTool|defaultable|resolveDefaultTool|rawDefaultTool|setDefault|cancelDefault`，范围 `miniprogram/`（含 tests）与 `prototype/`。唯一允许的例外：`storage.migrate()` 内删旧键的迁移代码字面量。分任务清界：i18n 以外全部归 T-project-001；i18n 死键归 T-project-005；全仓终验归 T-project-006。

### 3.8 各模块增量摘要（详见任务书）

| 模块 | 决定与本轮新增 AC | 任务书 |
|---|---|---|
| expiry | D-205、D-211；F-01-AC-11~13、F-02-AC-22~25、F-03-AC-03~06、F-04-AC-03~05、F-06-AC-05~07 | T-expiry-001 |
| ledger | D-200、D-201、D-206；F-02-AC-20~24、F-06-AC-13~16 及 C-012 其余新增 | T-ledger-001 |
| todo | D-203、D-204、D-207、D-168；F-01-AC-15~21、F-02-AC-15~17、F-07-AC-09~14（页侧）、F-08-AC-11~12 | T-todo-001 |
| weight | D-203、D-204、D-168；F-07-AC-17~19 及 C-013 其余新增 | T-weight-001 |
| kit | 新 IA 适配核对；注释旧称谓（`kit/prototypes/core.js:15/:243` 属需求侧文件） | T-kit-001 |

模块任务书按「决定 + AC 验收口径」编写，不是逐行差距清单：本轮未逐页比对生产与新需求的差距，各任务以「执行首步逐 AC 标注现状」起步（§8-10）。

### 3.9 内部契约（utils 层最小登记，版本随本文 v1.2）

**IF-project-01 App 组合备份信封** — 提供方 `utils/storage.js` 新增 `exportBackup(now)`；调用方设置中心导出按钮。
- 输出 = `core.exportPayload()` 的 11 键（schemaVersion, exportedAt, threshold, notify, dnd, analytics, categories, items, weights, weightSettings, ledgerEntries）+ 顶层 `todo` = **12 键**。
- `todo` 值与待办存储信封同构：`{ version, tasks, updatedAt }`；`updatedAt` 取存储信封原值（数据最后更新时间）。导出时间只由顶层 `exportedAt` 承载。
- 待办读盘为错误态（`isReadError`）时不得以空数组冒充完整备份：导出失败并提示，不给成功反馈。合法空（`READ_EMPTY`）可导出空 `tasks`。
- 组合放在 `storage.js` 而非 `core.exportPayload()`：L1 无宿主 API，拿不到独立键；且 `core.js` 须与原型副本逐字节一致。

**IF-project-02 设置中心路由参数** — `/pages/settings/index?focus={expiry|ledger|todo|weight|common}`。未带或未知值落默认分组，不报错。方案 A 下来源恢复不依赖任何参数。

**IF-project-03 全量清空编排** — `storage.clearAll()` 扩展：既有顺序（先可靠删除主键，成功后重置内存库，再逐个删 prefs / 损坏副本 / 识别密钥）不变，逐删清单增加待办独立键（经 `todoStore.clear()`，同时清其内存态）；返回 `{ok, mainDeleted, failures}` 的 `failures` 如实包含待办项。重置内存库的对象为 v5 的 14 键（data-model.md §2.1）。各模块会话临时态（草稿、识别结果、撤销引用、`weight-handoff` 待交接值）的失效挂接点在 T-project-004 与各模块任务内定。

**IF-project-04 待办信封（TODO-IF-01 的②侧答复，ARCH-02）** — 存储信封 `{version, tasks, updatedAt}` 键名与语义冻结，不重命名、不 bump、零存量迁移。独立导出文件在同一信封上增加 `exportedAt`（导出时刻），`updatedAt` 改取存储原值。组合备份与独立导出共用 `utils/todo.js` 内同一个信封构造函数。详见 data-model.md §4。

### 3.10 调用与身份分层

不适用（无后端 / 云函数 / 事件）。端内无身份概念；隐私授权沿 DoD 52 方案 A，改造后保持。

---

## 4. 平台风险应对

| platform-risks 项 | 架构层应对 | 落实端 |
|---|---|---|
| 本周期不新增平台能力，无新增 🔴 项 | 仅重排既有 API（navigateTo / reLaunch / navigateBack、setClipboardData、shareFileMessage、agreePrivacyAuthorization、openSetting）。设置中心重写保留「导出按钮即隐私同意按钮」机制 | 小程序端 |
| tabBar 平台限制（list 2–5 项；tab 页只能 switchTab 且关闭非 tab 页） | AS-1：方案 A 撤销挂载以规避；方案 B 接受限制并以快照重建补偿 | 小程序端 |
| 页面栈上限 10 | 方案 A 栈深分析 ≤ 6（§3.1） | 小程序端 |
| 权限永久拒绝后的恢复路径（D-168） | todo / weight 权限被拒提示补「去设置」（`wx.openSetting`）+ 手动出口，与 ledger 三件套一致；文案细节 L3 真机再调 | todo / weight |

适用性：风险文件为各模块 `docs/requirements/{module}/platform-risks.md`（随 2026-11-06-3）。架构师按范围评估为「无新增平台能力」，该判断需安全审查员在 WF3 复核。L3 真机 119 条由用户执行（H-04），②侧只负责本地可验证范围。

---

## 5. 关键风险与兜底

1. **schema v4→v5（用户本机数据）**：最高风险。读时内存迁移 + 惰性落盘、幂等、写失败原键不变、回退边界明确；测试先红后绿。详见 data-model.md §5。
2. **L1 原子同步链断裂**（§3.6）：原型 ReferenceError、过渡期首页崩溃或六闸连锁红。兜底：T-project-001 由单一执行席串行完成；完成标准含过渡 IA 冷启动冒烟。
3. **IA 切换的不可运行中间态**：工具箱页删除、新总览、（方案 A 下）tabBar 撤销三者互为前提。兜底：合为 T-project-003 一个任务一次提交，完成前不交接、不跑冒烟。
4. **导航改造回归面**（方案 A：13 + 8 处）：兜底为 T-project-003 的导航冒烟清单与收口时的 l2-smoke。
5. **闸门与需求文档滞后造成的预期红**：minicheck 至少 16 项断言、变异锚、l2-smoke 路由表、docnums 规模数字、PRD 页面表都绑定旧 IA。原则：每个任务完成时同步重锚其触碰的断言，T-project-006 只收口全局项；每批回传列「已重锚 / 仍预期红」清单，不把预期红说成全绿，不为过闸改生产行为，重锚不弱化守卫意图。
6. **`clearAll` 现存不一致**：基线重置对象含 `defaultTool` 而缺 `ledgerEntries`。T-project-001 改为正确的 14 键并补断言。
7. **待办读盘错误被备份吞掉**：IF-project-01 明确错误态不导出。

---

## 6. 部署形态与验证入口

无服务部署。环境 = 本机微信开发者工具导入 `miniprogram/`。配置项无密钥（识别密钥由用户在设置中心输入，仅存本机）。本周期所有验证不启动任何 Docker 或后台服务。

- 轻量（每任务必跑，逐个串行）：`npm test`；`node tools/selfcheck.js`；`node tools/dod_coverage_check.js`；`node tools/minicheck.js`；`node tools/mutation-precheck.js`；`node tools/verify-optimize.js`；`node tools/docnums.js`。
- 重型（本机同一时间只跑一个；仅在指定任务执行）：全量 `node tools/mutation-check.js`（约数小时，可用 `MUTATION_ONLY` / `MUTATION_MAX` 跑子集）；`npm run check:l2`（需开发者工具 GUI）；`npm run check:export`（原型离线导出）。注意 `npm run check` 内含全量变异，不作为日常验证入口。

提审与发布由用户执行。

---

## 7. 增量任务与集成责任

### 7.1 批次与 T-ID 总表（11 任务；编号即建议执行序）

| 批 | T-ID | 主题 | 依赖 | 退出条件（摘要） |
|---|---|---|---|---|
| 0 地基 | T-project-001 | defaultTool 全链移除 + schema v4→v5（L1 / 存储 / app.js / 工具箱页最小手术）及原型、PRD 成员表、版本断言同步 | 无 | data-model §5.3 M1~M8 先红后绿；`npm test` 与轻量六闸绿；过渡 IA 冷启动正常 |
| 0 地基 | T-project-002 | `exportBackup`、`clearAll` 扩展、待办信封构造（IF-01 / 03 / 04） | 001 | M9~M11 与导出语义用例先红后绿 |
| 1 外壳 | T-project-003 | IA 原子切换：总览提首、工具箱页删除、导航机制改造、总览重写 | 001；AS-1 | 冷启动落总览；五模块可进可回；`switchTab` / `pages/tools` grep 零命中；导航冒烟清单通过 |
| 2 设置 | T-project-004 | 统一应用设置中心 | 002、003 | A34 / A35、F-05-AC-10~13、F-07-AC-12~14 自查与返程冒烟 |
| 3 模块 | T-expiry-001 | expiry 增量 | 003、004 | 本轮 expiry 新增 AC 自查 |
| 3 模块 | T-ledger-001 | ledger 增量 | 002、003、004 | 本轮 ledger 新增 AC 自查 |
| 3 模块 | T-todo-001 | todo 增量 | 002、003、004 | 本轮 todo 新增 AC 自查 |
| 3 模块 | T-weight-001 | weight 增量 | 003、004 | 本轮 weight 新增 AC 自查 |
| 3 模块 | T-kit-001 | kit 适配核对与注释清理 | 003 | kit 回归；grep 证据 |
| 3~4 清理 | T-project-005 | 杂项清理（app.wxss 衬线组、i18n 死键、注释旧称谓） | 003、004 | 逐项引用核对与 grep 证据 |
| 4 收口 | T-project-006 | 闸门终态、l2 冒烟、规模数字、需求侧回写清单 | 全部 | 六闸 + `npm test` + l2-smoke 全绿留证；三清单 grep |

- 批 0 两任务串行。批 3 五个模块任务文件面互不重叠，可并行；`i18n/index.js` 写入需排队（§7.2）。
- 每个任务完成点全仓可运行。T-project-001 完成后是「旧 IA、无默认工具」过渡态；T-project-003 完成后是新 IA。

**WF2 首批最小可验证切片：批 0（T-project-001 + T-project-002）。** 纯逻辑与存储层为主，`node --test` 全自动验证，红绿证据清晰；最高风险项（schema）最先落地并最早进入评审，且不依赖 AS-1 的裁定。

### 7.2 共享文件与写入责任（建议，主理人在派发简报定稿）

| 对象 | 建议唯一写入者 |
|---|---|
| `miniprogram/utils/core.js`、`prototype/core.js`、`prototype/index.html`、`docs/requirements/expiry/prd.md` §14.5.1 与计数 | T-001 同一执行席串行，不拆席 |
| `miniprogram/utils/storage.js`、`todo-store.js`、`todo.js` | T-001 / T-002 执行席；之后模块任务只读消费 |
| `miniprogram/app.json`、`app.js`、`custom-tab-bar/*`、`pages/overview/*`、`pages/tools/*` | T-003 执行席（`app.js` 与工具箱页先经 T-001） |
| `miniprogram/pages/settings/*`、两业务设置子页的导航行 | T-004 执行席 |
| `miniprogram/app.wxss` | T-005 执行席 |
| `miniprogram/i18n/index.js` | 各任务只改自己命名空间；并行期间由主理人排队串行写入 |
| `tools/*`、`docs/requirements/*` 页面表与规模数字 | 触碰它的任务随批重锚 + T-006 收口专席，均需主理人授权；生产席位不顺手改闸门 |
| Git 暂存与提交 | 主理人指定唯一提交人，每任务一提交 |

### 7.3 闸门联动清单（行号为基线）

**随 T-001**：`selfcheck.js` 8 处版本断言；`minicheck.js` `:455`（core 导出集合）、`:516`（L1 覆盖口径含「默认工具容错」组）、`:684`（migrate 真跑 v2→v4、根对象 15 键）、`:860`（冷启动落点由 defaultTool 决定；配套变异 M178 / M185 / M186）、`:5853`（DoD 107 defaultable）；变异锚在 `utils/core.js`、`utils/storage.js`、`app.js`、`utils/kit.js`、工具箱页被删语句上的项。

**随 T-003**：`minicheck.js` 页面清单（`:302`、`:306`、`:345`）；路由与 PRD §4.1 对账（`:357`、`:374`、`:388-392`，需 project prd 页面表同步）；`tabBar.custom`（`:409`）；四件套目录清单含 `pages/tools`（`:429`）；`:837`；`:2618`；`:2652`（跳 tabBar 页必须 switchTab）；`:2699`（工具箱页 DoD 66 / 94）；`:4528`（DoD 69 `home.onBackToTools`）；`:5623`（UX-A-29 页面清单含 tools）；变异锚在 `app.json`、`pages/tools/*`、`pages/home/*`、`custom-tab-bar/*` 的项。

**随 T-004**：锚在 `pages/settings/*` 与两业务设置子页的断言与变异锚。

**T-006 收口**：`minicheck.js` r57（`:7079`，未核读，先核对再定）、r31 规模数字（`:11601`）、r66 7 日条（`:11572`，读首页，预期不变，实跑确认）；`l2-smoke.js`（夹具 `:391`、路由表 `:588`、defaultTool 落点三态 `:863-887`、`reLaunch("/pages/tools/index")` `:929` / `:983`）；`dom_probe.js` 失真处置；`dod_coverage_check.js` DoD 66~70 核对；docnums 与需求侧规模数字；原型离线导出与行数声称。

以上清单来自静态阅读，实际红项以各任务实跑为准，逐项记录处置。

### 7.4 受影响测试清单

基线 grep 命中 `defaultTool` / `defaultable` / `resolveDefaultTool` 的 10 个文件：`tests/_page-helpers.js:146`、`alerts-muted-dnd.test.js:69`、`alerts.test.js:49`、`clear-results.test.js:92`、`expiry.test.js:17`、`export-default-tool.test.js`（`:17`、`:127`、`:157-187`、`:204`）、`kit.test.js:49`、`storage-queue.test.js:109`、`storage.test.js`（`:67`、`:226`、`:270-286`）、`todo.test.js:607`。删 countdown 行另牵连 `core.TOOLS.length === 4` 断言：`export-default-tool.test.js:194`（及 `:197` countdown 断言）、`kit.test.js:53`、`:677`、`:883`。待核对：`format-calendar.test.js:79`（遍历 `core.TOOLS`）、`weight.test.js`（是否断言 `WT_TOOL.defaultable`）。新增用例见 data-model.md §5.3（M1~M11）；落位由执行席定，文件数变化计入 docnums 联动。

### 7.5 迁移与恢复方案

前置版本 v4（及 v1~v3 存量）→ 目标 v5。纯客户端读时迁移，无脚本、无服务端步骤、无停机。兼容窗口、失败处理、回退边界与验证要求见 data-model.md §5。实施：T-project-001（迁移本体）/ T-project-002（备份与清空编排）；验证：QA 按 data-model.md §5.3 用例矩阵独立复跑，并在开发者工具做一次真实 v4 存储快照的端到端读取。方案完成不等于已执行。

### 7.6 视觉输入映射

设计方向 `docs/requirements/project/prototypes/design-direction.md`；令牌 `docs/requirements/project/prototypes/design-tokens.md`；原型 `prototype/index.html`（2026-11-06-4 修订1，15154 行）与离线版 `prototype/dist/`。受影响视图：总览（`project-overview*`）、设置中心（`mp-app-settings`、`mp-todo-export`）、记账备注弹窗（`mp-ledger-note-dialog`）及各模块本轮改动视图。本文不另定风格；实现截图对照交 QA 复核。

---

## 8. 待主理人裁定与缺口清单（未改任何需求文档）

1. **AS-1（§3.2）未决**：自绘底栏是否继续经 `app.json tabBar` 挂载。推荐方案 A。请主理人裁定属授权内实现路径可直接放行，还是需提交用户；未裁定前 T-project-003 及后续阻塞，批 0 可先行。
2. **ARCH-02 / TODO-IF-01 待办信封**：需求示意 `{schemaVersion, tasks, exportedAt}`（todo F-07 `:53`、`:74`、`:106`，原型 `:4194`）与生产 `{version, tasks, updatedAt}` 不一致。②侧方案 = 键名冻结为生产形、独立导出增 `exportedAt` 并让 `updatedAt` 回归数据更新时间。请主理人：a) 认可并安排需求侧回写；或 b) 缩小为只加备份 `todo` 键、独立导出不动，偏差登记遗留。不建议为对齐文字改存储键名。
3. **跨区写入权**：T-001（原型、expiry prd 成员表、闸门）、T-003（闸门、project prd 页面表）、T-004 / T-005（锚失配项）、T-006（闸门与规模数字）涉及 `prototype/`、`docs/requirements/`、`tools/`，需主理人显式指定写入者。T-001 未获授权即整体阻塞（原子性）。
4. **保质期首页自绘返回按钮**（仅方案 A）：需求 expiry F-01 F1.1 写「返回外壳按钮回今日总览」，原型为自绘 appbar；生产按 D-175 用默认导航栏。本文取「删自绘、由原生返回承担」（D-205 单返回）。若需求侧要求保留页面内显式按钮，请指明。
5. **计数差异**：`miniprogram/utils/` 实测 18 个文件，C-015 记「utils 19 模块」；tests 实测 37 文件，与 C-015 一致。
6. **`pages/todo/export` 现状无入口且含三动作**：todo F-07 现行口径为设置中心区块两动作 + 导出执行页，本文据此设计（执行页内清空类按钮移出）。
7. **提醒中心底栏差异（既有，未纳入本周期）**：原型提醒中心渲染保质期底栏（`prototype/index.html:4079`），生产提醒中心现状无底栏。本轮决定未涉及，本文维持生产现状；是否对齐请需求侧给口径。
8. **既有未决随周期处置**：SPEC-SYNC-IA、DOM-PROBE、GATE-HARDEN、VIS-WALK-⑤R（记账统计环心金额行宽，T-ledger-001 实现期留意）、PJ-RV-09。
9. **未核读范围**（列为对应任务执行首步核对项）：`minicheck.js:7079`（r57）；`weight.test.js` 是否断言 `WT_TOOL.defaultable`；`format-calendar.test.js:79` 对 countdown 的依赖；`todoStore.loadState()` 是否带出信封 `updatedAt`；`utils/todo.js` 的 task 字段名与 todo F-07 字段表差异；各模块页是否存在自绘的重复总览入口；需求侧 TERM-01 称谓表位置。
10. **模块任务的改动面估计不确定**：本轮未逐页比对生产与 C-010~C-014 需求的差距（生产最后改动早于这些变更），五个模块任务书给的是决定与 AC 口径，不是逐行改动清单；各任务首步先出「逐 AC 现状表」，主理人据此再评估工作量与是否拆段。

---

历史入口：v1.0 首版；v1.1 修正批次表；v1.2 把原生 tabBar 去留改为选型提案 AS-1、按实测修正底栏现状（仅保质期首页与设置页为 tab 页渲染，提醒中心等四页现无底栏）与 7 日条现状（首页已有实现）、重排任务为 11 份并补工具箱页最小手术。后续变更原因按 documents.md 纪律写入 `history/`，本文只保留当前稿。
