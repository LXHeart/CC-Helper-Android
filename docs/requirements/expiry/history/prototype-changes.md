# CHANGELOG — 原型变更记录

> 记录**展示型原型**（`prototype/index.html`）的实质变更。
> 纯视觉调整只记在这里；**业务变更**必须同时回写需求文档（见 [需求变更记录 ../../history/requirements-changes.md](../../history/requirements-changes.md)）。
>
> **来历**（2026-11-02 文档迁移时补记）：本文件原为仓库根 `prototype/CHANGELOG.md`，按三团规范迁入 `docs/requirements/expiry/history/prototype-changes.md`；原型本体 `prototype/index.html` + `core.js` + `dist/` **仍在仓库根**（闸门深度绑定，不迁）。文内相对链接已按迁移后目录重算（PRD → `../prd.md`、GLOSSARY → `../../GLOSSARY.md`、ADR → `../../history/decisions/`），条目正文一字未动。**本记录止于 v1.5 / r24（2026-10-23）**，其后的原型修改未逐轮记录——缺口范围与可核实的事实见文末「r27–r66 断档说明」。

## 2026-11-06 · C-014 自动修订1 · 版本 2026-11-06-4

- 落实 R-NSE-01～06：读取失败/缺模块/坏数组阻止全量及待办导出复制；共享密钥保存与清除刷新各模块；身高草稿同设置会话保留；删除分类修复来源表单并禁用两处保存；总览新增回默认筛选；保存提示只在实际进入提醒队列时称已加入提醒。
- 原作者17/17、原独立14/14、必要分支19/19隔离检查通过；M320同步到共享保存判定，原selfcheck正例通过、负例捕获。补充脚本环境/作用域错误日志保留；未改变业务预期，未跑全量闸门。
- 纯文件导出完成；源 SHA `857dab7ca86b3f038c0e4ecc4fb8854b1413585257e576d72887e3aba6e8018d`，离线 SHA `1ab91e5383d4c4765390acee1f29715f1c422713cab2adbba440afbc566ce8ac`。239项生产/core受保护指纹无变化，escapeHTML仍25处。
- 当前稿真实行为/视觉继续 **NOT-VERIFIED**，无截图/设计师目视通过；需求与设计仍为2026-11-06-3。完整修改、F/AC/view映射、日志、冻结指纹和补证条件见 `docs/requirements/expiry/history/walkthroughs/2026-11-06-navigation-settings-revision1.md`。本席冻结交独立复审与主理人工程收口。

## 2026-11-06 · 导航、设置与保质期连续操作 · 版本 2026-11-06-3

- 依据 C-014、D-205–D-211。单返回、记账50字备注弹窗、待办底部按钮居中约束、统一应用设置中心及业务子页来源返回；保质期新建/辅助/编辑/删除/筛选/分类/提醒连续流程修正；全量导出与清空覆盖当前记账模拟态。
- 当前入口 `prototype/index.html`，离线单文件 `prototype/dist/保质期管家-原型.html`。17项作者隔离序列通过、3项临时副本负例捕获；纯文件导出完成，生产/core指纹无变化。
- 真实交互与视觉均 NOT-VERIFIED，无同版截图；保持既有安全拒绝边界，不运行浏览器或全量mutation。当前源/导出指纹、完整F/AC/view映射、工具变更及限制见 expiry/history/walkthroughs/2026-11-06-navigation-settings-author.md。

## 2026-11-03 · btn-primary 四视图目视补拍（PJ-RV 遗留 NOT-VERIFIED 收口）· 原型师 · 版本 2026-11-03-6

- **依据**：round-3 评审（[`../../project/history/reviews/2026-11-03-overall-review-round-3.md`](../../project/history/reviews/2026-11-03-overall-review-round-3.md) §二）判 **「btn-primary 页目视」inconclusive / NOT-VERIFIED** —— `.btn-primary` 在主原型里**只有 4 处使用**（`:2420` 添加/编辑表单「保存物品」、`:2473` 物品详情「编辑物品」、`:2566` 分类管理「+ 新建分类」、`:2625` 提醒中心「全部停止提醒」），而该批 4 张走查图（tools / overview / home / home-empty）**一张都没覆盖到**；round-3 明确「缺口收口需补 4 视图截图（add / detail / categories / alerts），主理人裁定归视觉走查轮〔C 档〕」→ 本轮（cycle `2026-11-03-overall-review` 视觉走查轮补拍批）执行。
- **判据（按 round-3 更正后的规格，不按旧口径）**：主按钮底 = `--primary-grad`（**梅子紫渐变** `#4d3045→#3d2537`）、白字 17px/700、高 56px、圆角 999（`--r-pill`）、**无描边**、阴影 `--shadow-fab`；`design-tokens.md:1409` 明确主按钮**禁止**用身份色（`--accent-1 #3F8265` / `--ok` 绿色系均不允许）→ **不是**「生产绿色主色」。
- **改动（全部在既有走查钩子内，**仅 `?shot=` 生效**，正常访问路径零影响）**：
  - `prototype/index.html:3404-3502` 走查钩子新增 **4 个 shot 分支** + 取景滚动逻辑（前置态**只写内存**：`UI.form` / `UI.detailId` / `DB.items` / `DB.categories` / `DB.threshold` / `DB.notify` → **不调 `save()`**、不落盘）：
    - `add` —— 「保存物品」按钮是 `${f.cat?"":"disabled"}` → **没选分类时按钮是 disabled 态**（半透明），拍不出按钮本体 → 预置「已选分类 + 已填名称 + 生产日期/保质期」的表单态（`UI.form = blankForm()` 后置 `UI.form.cat="c_food"`）。
    - `detail` —— 「编辑物品」在详情页，必须**选中物品**（否则 `renderDetail(undefined)` 弹回首页）→ 造一条「按生产日期录入」的**字段完整**记录（生产日期 / 保质期 / 到期日 / 剩余 都有值）并置 `UI.detailId`。
    - `categories` —— 默认 3 类之外补一条自定义分类「乳制品」（并把一件物品放进去）→ 页面是**有内容的真实态**；「+ 新建分类」按钮在该页**无需滚动**即完整入画。
    - `alerts` —— 「全部停止提醒」按钮**只在有待提醒项时才渲染**（`list.length > 0`）→ 空列表拍不到；把阈值钉成 7、开关钉成 true（只写内存，让出现与否在任何机器上都可复现），并只留 **3 件**到期物品（2 即将到期 + 1 已过期）→ 两个分组与按钮**同屏**，且整页**不滚动**即完整入画（提醒条目卡片高 ~147px，留满 5 件会把按钮顶出视口、标题栏下沿压住半行文字）。
  - 取景：渲染后按 `SHOT_SCROLL` 目标把该块顶到标题栏**实色下沿**（标题栏是 `linear-gradient(180deg,var(--bg) 72%,transparent)` 的半透明渐变，滚上去的内容会从渐变尾部「透出来」→ 画面从**卡片边界**起，不留半行被压住的标题）；无目标时退化为「把 `.btn-primary` **最小幅度**滚进可视区（已可见则不滚）」。
  - **业务逻辑、样式、文案、状态机零改动**；`prototype/core.js` **零改动**；`tools/` **零改动**；`data-view` 锚点 **0 处 → 0 处**（主原型用 `data-act`，不减）。
- **自测**：`wc -l prototype/index.html` 改前 **3455** → 改后 **3550**（+95 行）。
  ⚠️ **行数同步归主理人**：根 `docs/requirements/handoff.md` §3.1 目录树（`├── index.html  3455 行`）与 §3.3 实测基线（`| 原型 index.html 行数 | 3455 |`）仍写 3455 → `node tools/selfcheck.js` 的 **DoD 91**（交接文档实测基线）与 **DoD 103**（文档里的实测规模数字）两项会因**行数漂移**判红 —— 这是本轮**预期**的红，主理人同步两处数字后即消（**本席不改根 handoff**）。
  `node tools/selfcheck.js` 其余断言**全绿**（失败项仅 3 条 = DoD 91 + DoD 103 + DoD 103 的对账连带项，同一根因）；`#3F8265` **2**（`:48` 身份色 `--accent-1` **冻结值** + `:252` 一条历史说明注释，**均不可改**）/ `wt-` **0** / `Outfit` **4**（`project/prototypes/design-tokens.md` **明文规定** `.num` 用 Outfit，主原型按项目规格保留）/ `rgba(77,48,69` **0**；本轮 diff 新增 **163 行**（三个原型合计）中禁词命中 **0**；U+FFFD **0**。
- **截图**（headless Chrome `--headless --disable-gpu --no-sandbox --hide-scrollbars --force-device-scale-factor=2 --window-size=1440,1000 --virtual-time-budget=2500`，与 `tools/shot_prototype.js` **同参数**；目录 `/tmp/shots-2026-11-03-vw/main/`，版本 2026-11-03-6）：
  - `mp-main-btn-add.png`（441871 bytes）—— 「保存物品」**enabled 态**（梅紫渐变 + 白字 + 全圆角 + 暖棕阴影）完整入画；表单态为已选分类「食品」+ 已填名称 / 生产日期 / 保质期。
  - `mp-main-btn-detail.png`（413288 bytes）—— 「编辑物品」按钮完整入画；详情字段（生产日期 2026-11-01 / 保质期 7 天 / 到期日 2026-11-08 / 剩余 5 天）全有值。
  - `mp-main-btn-categories.png`（415984 bytes）—— 「+ 新建分类」按钮完整入画；默认 3 类 + 自定义分类「乳制品（1 件物品）」。
  - `mp-main-btn-alerts.png`（436786 bytes）—— 「全部停止提醒」按钮完整入画；即将到期（2）+ 已过期（1）两个分组同屏。
  - `mp-main-control-no-shot.png`（422002 bytes）—— **无 `?shot=` 的正常访问对照**：冷启动进工具箱页、**无种子数据**（钩子未污染正常路径的证据）。
- **视觉：待评审官目视**（本席只交改动与证据，**不作视觉通过判定**）。

## 2026-11-03 · 主原型 02-overview 消焦点蓝框（PJ-RV-06）· 原型师 · 版本 2026-11-03-3

- **依据**：round-2 评审 **PJ-RV-06**（主原型 `02-overview` 截图上「今日总览」标题带浏览器默认焦点环蓝框，干扰目视核对）；round-3 证据补拍指令（cycle `2026-11-03-overall-review` · ROUND3-01）。
- **判因**：**不是样式问题，是取景时序问题** —— `renderOverview()` 会返回落焦 id `ovTitle`，`render()` 末尾对 `<h1 id="ovTitle" tabindex="-1">` 调用 `el.focus()`（`prototype/index.html:2675`，r66「焦点管理」修复，**为读屏可达性而设，不能删**）；headless 截图把该落焦渲染成了浏览器默认焦点环（蓝框）。→ **处置在截图链路上做，不动可达性代码**。
- **改动**（**1 行原位改写，文件总行数保持 3455 不变**——本文件受 docnums 行数守卫）：
  - `prototype/index.html:3406` —— 走查钩子内 `render();` 之后追加一次 `document.activeElement.blur()`（带 `try/catch` 兜底），并**就地注释**说明来由。
  - **只在 `?shot=` 生效段内**（钩子本身仍是无参数即 `return`）→ **正常访问路径零影响**；可访问性落焦逻辑（`:2675`）与 `<h1 tabindex="-1">` 原样保留，**读屏可达性不受影响**。
  - `prototype/core.js` **零改动**；主原型其余结构、文案、色值、视图状态机零改动。
- **自测**：`wc -l prototype/index.html` 改前 **3455** → 改后 **3455**（不变）；`#3F8265` **2**（`:48` 身份色 `--accent-1` **冻结值** + `:252` 一条历史说明注释，**均非主题残留、不可改**）/ `wt-` **0** / `Outfit` **4**（`project/prototypes/design-tokens.md:624` **明文规定** `.num` 用 Outfit，主原型按项目规格保留；D-176 的「去 Outfit」只针对四模块原型）/ `rgba(77,48,69` **0**；U+FFFD **0**。
- **截图**（`node tools/shot_prototype.js /tmp/shots-2026-11-03-r3/main`，1440×1000 @2x，版本 2026-11-03-3）：`01-tools.png`（418286 bytes）/ `02-overview.png`（428378 bytes，**「今日总览」蓝框已消失**）/ `03-home.png`（412672 bytes）/ `04-home-empty.png`（414311 bytes）。
- **视觉：待评审官目视**（本席只交改动与证据，不作视觉通过判定）。

## 2026-11-03 · 工具名换无衬线 18px + FAB/主按钮阴影改暖棕（D-179 执行 · 原型师 · 版本 2026-11-03-2）

- **依据**：**D-179**（2026-11-03 用户明确选择，`../../history/decisions.md`）——①工具名按实现改规格（`project/prototypes/design-tokens.md` §5.5：无衬线 700 / 18px / `--text`）；②`.fab`/`.btn-primary` plum 阴影改暖棕（§2.5 V5，随 D-176 轮）。执行归原型师；**`prototype/core.js` 零改动**。
- **改动**（3 处，全部原位替换，**总行数不变**——本文件受 docnums 行数守卫，`wc -l` 改前改后均 **3455**）：
  - `:267-269` `.toolname`：`font-family` 衬线栈 → 页面无衬线栈 `"PingFang SC","Hiragino Sans GB","Microsoft YaHei",-apple-system,"Segoe UI",sans-serif`；`17px` → **18px**；补 `color:var(--text)`（同原行内合写，不增行）。
  - `:543` `.fab`：`box-shadow:0 10px 22px rgba(77,48,69,.42)` → **`var(--shadow-e3)`**（= `0 10px 22px rgba(63,48,36,.24)`，§2.5 e3「FAB/选中态」整串）。
  - `:654` `.btn-primary`：`box-shadow:0 8px 20px rgba(77,48,69,.28)` → **`var(--shadow-fab)`**（= `0 8px 20px rgba(63,48,36,.28)`，§2.5 fab 整串）。两处均为 `:root` 已登记令牌的引用替换，无裸 rgba 新增（A7 守卫口径不变）。
- **自测 grep**：`rgba(77,48,69` **0**；U+FFFD **0**；行数 3455 → **3455**（不变，docnums `wc:prototype/index.html` 守卫口径保持）。
- **截图**（`node tools/shot_prototype.js /tmp/shots-20261103/main`，1440×1000 @2x，版本 2026-11-03-2）：`01-tools.png`（工具名无衬线 18px 可目视）/ `02-overview.png` / `03-home.png` / `04-home-empty.png`（FAB/主按钮暖棕阴影）。
- **视觉：待设计师/评审官目视**（本席只交改动与截图，不作视觉通过判定）。

## v1.5（2026-10-23）· r24：直填到期日第三组 + 回访引导条 + 日历年界补实现 + 术语换词

> 对应需求：[PRD §6.1.6](../prd.md)、[§13 DoD 92–95](../prd.md)、[../docs/CHANGELOG v2.0](../../history/requirements-changes.md)

### 变更

| 项 | 说明 |
|---|---|
| **直填到期日第三组** | 添加页分段控件三段化（按生产日期 / 按开封日期 / **直填到期日**）；直填组单字段成组（无半组形态），下方常驻月精度提示（「有效期至 2027.03」→ 选 2027-03-31）；三组皆空被拦截，文案与 §6.4 逐字一致 |
| **`core.js`：三组取 min** | 新增 `validDirectExpiry`（脏值一律判空：滚动日期 / 年份越界 / 非日期串 → 按「未填」处理，防导入路径）；`effectiveExpiry` 对生产 / 开封 / 直填三组取较早者；`decorate` 新增 `directBased` 来源标注；`blankForm` 补 `directExpiry` 字段。成员清单 46 → **47 函数**（§14.5.1 同步） |
| **种子改造** | 复方甘草酸苷片（§1.1 参考图药品）改为直填形态：`directExpiry = today + 221 天`，生产组清空 —— 到期日与剩余天数不变，用户第一次见直填态就在参考图那件药上 |
| **详情 / 首页标注** | 直填胜出 → 详情页标注「到期日为直接填写」、首页卡片说明「到期日直填」、详情信息列表多一行「直填到期日」（未胜出不标注，与开封组同构） |
| **回访引导条（F1.8）** | 首件成功录入后首页显示「添加到「我的小程序」，下次回来查看更方便」+ ×；关闭位 `favHintOff` 落偏好影子键（第 8 个标量），重启后永不再现；× 热区 44×44（负边距保持条形高度）；零新增埋点 |
| **日历** | 直填目标**允许未来日期**（生产 / 开封仍拒绝）；`‹ ›` 翻页补上规格早已写死的**年份下界 1900**（所有目标）+ 直填目标上界 9999 —— 此前原型从未实现下界（r24 复核发现的规格↔实现缝隙） |
| **保存 / 编辑 / 埋点** | `doSave` 三组校验；`add_success` 新增 `has_direct_expiry`（字符型布尔）；编辑态录入方式推断（只填直填 → direct）；编辑改直填日期 → 提醒去重位清空 |
| **术语换词** | 隐私文案 5 处「台账件数」→「物品件数」（等字数，DoD 51⑧ 字数守卫不受影响）—— DoD 95 要求用户可见面零「台账」 |

### 实测

三闸全绿：自检 213/213、变异 165/165 全抓（新增 M156–M165）、对账 0 阻塞。
`save(DB)` 调用点 22 → **23**（引导条关闭位 +1，§14.4① 拆解已同步）。

## v1.4（2026-10-22）· 原型拆双文件：抽出 L1 纯逻辑层 `core.js`

> 对应需求：[PRD §14.5.1](../prd.md)、[§13 DoD 88](../prd.md)、[GLOSSARY「L1 纯逻辑层」](../../GLOSSARY.md)

### 变更

| 项 | 说明 |
|---|---|
| **新增 `prototype/core.js`** | **L1 纯逻辑层**：**46 个函数**（日期引擎 / 到期日与状态 / 提醒档位 / 派生数据 / 组约束 / 分类与工具 / 表单 / 语音解析 / 导出与转义 / 示例数据）+ **5 个常量** + `DB` 存取器（`getDB()` / `setDB(v)`）。**无 DOM / 无 `wx` / 无定时器** → 可在 Node 里**裸 `require`** |
| **`prototype/index.html` 瘦身** | 删去已搬走的成员，改为 `<script src="core.js"></script>` + 页面层内联脚本（**2176 行**，原 2678 行） |
| **调用点零改动** | 页面层对 L1 成员的调用**一个字都没改** —— 浏览器里两个 classic script 共享全局词法环境，同名函数仍是全局函数 |
| **导出方式** | CommonJS `module.exports`（浏览器里没有 `module` → 自动跳过；小程序端 `require('../../utils/core.js')`） |

### 边界（明确写出「不在 L1 里」的，避免实施者误以为 L1 是完整的）

| 不在 L1 | 去处 |
|---|---|
| `render*` / `appbar` / `tabbar` / `statusBadge` / `cdHTML` / `calendarHTML` / `toolIcon` | 页面层（HTML 生成器 → 小程序端由 WXML 取代） |
| `load` / `save` / `commit` | 页面层（存储 → `wx.setStorage`） |
| `track` / `EVENT_LOG` / `TRACK_OBS` | 页面层（埋点 → `wx.reportEvent`） |
| `scanAlerts` / `scanFinals` | 页面层（内含写盘；**判定部分** `reachedBuckets` / `alertBucket` / `hasBit` / `addBit` **已在 L1**） |
| `migrate` | 页面层（依赖 Web Crypto） |
| 语音录音与 ASR | 页面层 / 云函数 |

### 实测

- 拆分**零丢失**：原脚本 1690 条非空行 → 拆分后 `core.js` 414 + `index.html` 1287 = **1690**（逐行集合完全相等，无丢无增）。
- 浏览器 `file://` 实跑：首页渲染出「牛奶 · 47 天 · 时间充足」（天数由 `core.js` 算出）→ **双文件加载成立**；控制台 **0 错误 0 警告**。
- 验收：自检 **202 / 202** 全绿（新增 4 条 DoD 88 断言）；变异 **136 / 136** 全抓（新增 M132–M136）；对账 **0 阻塞**。

## v1.3（2026-10-22）· 组合期限整组留空 + 首页「其中 N 件按开封后期限计算」

> 对应需求：[PRD §16.2 #4 / #18 / DoD 79–86](../prd.md)、§5.2 F2.7.4

### 新增

| 项 | 说明 |
|---|---|
| `compoundTail(text, m)` | **组合期限检测**：匹配片段紧后面还跟着「数字 + 单位」→ 「两年三个月」「六个月三天」= 组合；**只看紧邻的下一段**（后面的日期不算） |
| `parseVoiceText` 的 `compoundShelf` / `compoundOpen` | 组合期限的**留空原因**标记（不是「没听懂」）；命中时对应字段**整组留空** |
| 结果浮层的组合期限话术 | 「已填入 N 项。检测到组合期限（如「两年三个月」）：v1.0 不自动换算 → 已留空，请手填。」—— **不谎报**「没听清」/「表单里已经有了」 |
| 首页 `.statnote` 行 | 三张统计卡下方一行「其中 **N** 件按**开封后期限**计算」；**N>0 才出现**；数字与统计卡同口径（当前分类筛选 + 剔除已处理），与列表里「开封后倒计时」的卡片数一致 |
| `THRESHOLD_SET = [3,7,15,30]` | 阈值**闭集**常量；主键与偏好影子键**两条读路径都归一**（闭集外一律回退 7） |

### 修复（真缺陷）

| 缺陷 | 症状 | 修法 |
|---|---|---|
| **组合期限被截断** | 说「保质期**两年三个月**」→ 只取「两年」→ 到期日**静默少算 3 个月**，不报错不提示 | **整组留空** + 如实说明原因（违反 §16.1「到期日算错比不录入更糟」这条底线） |
| **阈值脏值放行** | 主键里的 `threshold: 14` 被原样使用 → 「即将到期」范围悄悄变大、提醒档位写出 `T14`（不在闭集内） | 两条读路径都过 `THRESHOLD_SET` 闭集校验 |

### 走查记录（2026-10-22 · file:// 浏览器）

1. 首页载入 45 件示例数据 → 出现「**其中 1 件按开封后期限计算**」，与列表里唯一的「开封后倒计时」卡片（珂润面霜）数量一致；
   切到食品分类该行消失、N=0 时不出现。
2. 语音入口 → **示例浮层**（示例句 + 三条要点 + 播放示例 + 开始录音 + 跳过示例）→ 录音 → 说完了 →
   识别结果：「已填入 2 项。检测到组合期限（如「两年三个月」）：v1.0 不自动换算 → 已留空，请手填。」
   → 名称=纯牛奶 ✓、生产日期=2026-10-01 ✓、**保质期输入框留空**（不是 2 年）✓。
3. 控制台 **0 错误 0 警告**；走查数据（45 件示例）已移除，ledger 回到走查前的 1 件。

---

## v1.2（2026-10-22）· 语音录入（示例 → 录音 → 识别 → 回填）

> 对应需求：[PRD §5.2 F2.7 / DoD 71–78](../prd.md)、[ADR-002](../../history/decisions/ADR-002-语音录入的服务端边界.md)

### 新增

| 项 | 说明 |
|---|---|
| **语音入口**（添加页） | 「🎤 语音录入（可选）」次级入口（`.voiceentry`，热区 44px） |
| **示例浮层** | **硬前置**：进入录音态前必须先展示「示例句 + 三条语法要点 + ▶ 播放示例 + 开始录音 + 跳过示例」 |
| **录音态 / 识别态 / 结果态** | 计时 + 波形动效（30 秒上限）→ 「识别中…」→ 「听到：……」+ 填入结果 |
| `parseVoiceText(text)` | **纯函数**规则解析器：名称 / 生产日期 / 保质期 / 开封日期 / 开封后期限；**抽不准就留空，不猜** |
| `cnToNum(s)` / `isoFromCn(y,m,d)` | **中文数字**解析（ASR 实测会把「2026-10-01」转成「二零二六年十月一日」→ 不支持就永远解析不出日期） |
| `applyVoiceToForm(f, parsed)` | **只填空字段**回填；已手填的不覆盖；填入的标「来自语音」 |
| `voiceApplyRecognition(text)` | 识别完成后的「解析 → 回填 → 上报」独立函数（自检可**同步**调用） |
| 状态机与闸门 | `UI.voice.stage`（example / recording / recognizing / done）；`voiceStartRecording()` 里有**结构闸门**：没展示过示例就不许录音 |
| 3 个埋点事件 | `voice_example_view` / `voice_record`（带 `skipped_example`）/ `voice_result`（只报 `text_len` 长度 + `result` 枚举） |
| 样式 | `.voiceentry` / `.voicecard` / `.voicepts` / `.voiceheard` / `.fromvoice` / `.voicetimer` / `.voicehint` / `.wave` / `.m-play` |
| `ICON.mic` | 麦克风图标 |

### 修改

| 项 | 说明 |
|---|---|
| `blankForm()` | 新增 `fromVoice:{}`（记录哪些字段是语音填的 → 界面标「来自语音」） |
| `renderAdd()` | 加语音入口 + 5 处「来自语音」标记 |
| `go()` | 离开添加页时清掉语音状态（`voiceReset()`） |
| `window.__APP__` | 导出 `parseVoiceText` / `cnToNum` / `isoFromCn` / `applyVoiceToForm` / 语音状态机函数 |

### 说明

- 原型里是**模拟识别**：用的是 §14.6 实测拿到的**真实 ASR 转写**样本（含中文数字）。
  小程序端换成「录音 → 云函数 → MiniMax ASR」，**示例句与解析规则不变**（PRD §14.4）。
- 原型**不含任何密钥**（DoD 77 的扫描断言守着）；真密钥只在本机 `config/minimax.local.json`（已 gitignore）。

---

## v1.1（2026-10-22）· 工具箱页 + 默认工具 + 冷启动落点

> 对应需求：[PRD §4.4 / §5.8 / DoD 66–70](../prd.md)、[ADR-001](../../history/decisions/ADR-001-工具箱导航层级.md)

### 新增

| 项 | 说明 |
|---|---|
| **工具箱页**（`UI.page === "tools"`） | 项目的外层壳：列出全部内置工具 + 每个卡片上的「设为默认 / 当前默认 + 取消默认」 |
| **工具注册表** `TOOLS` | 内置常量（不进存储 / 不进导出 / 不上报）：保质期管家（已上线）、记账（占位）、倒计时（占位） |
| `resolveDefaultTool(id)` | **容错解析**：值不存在 / 指向占位工具 → 一律按「未设默认」处理 |
| `applyLanding()` | **冷启动落点**：有默认工具 → 直接进该工具；否则 → 工具箱页 |
| `enterExpiryTool()` | 冷启动直达与「从工具箱点进来」走**同一条**路径（提醒扫描 + 聚合提示 + `home_view` 上报） |
| 工具箱页样式 | `.toolshead` / `.toollist` / `.toolcard` / `.toolicon` / `.toolbadge` / `.toolactions` / `.tooldf` / `.toolclear` |
| 两个图标 | `ICON.wallet`（记账）、`ICON.hourglass`（倒计时） |

### 修改

| 位置 | 改了什么 | 为什么 |
|---|---|---|
| `load()` 正常路径 | 根对象新增第 12 键 `defaultTool`（过容错解析） | §7.5「根对象恒为 12 键」 |
| `load()` 重置路径 | `fresh` 显式带 `defaultTool: null` | 缺键 = 静默复位（DoD 58） |
| `DEFAULTS` | 新增 `defaultTool: null` | 默认值 |
| 启动序列 | 改为 `applyLanding()` 分流：工具箱页**不上报 `home_view`、不弹保质期管家的提醒** | §5.8 F8.5：工具箱页不该替另一个工具说话 |
| `render()` | 新增 `tools` 分支 | 路由 |
| `renderHome()` 品牌区 | **新增返回按钮**（`data-act="back"`） | 工具首页的上一层是工具箱页 —— 没有它，用户在工具里出不去（DoD 69②） |
| `handleAction("back")` | 工具首页的返回从「回首页」改为「**回工具箱**」 | 同上 |
| `handleAction` | 新增 `open-tool` / `set-default` / `clear-default` 三个动作 | §5.8 F8.2 / F8.3 |
| `syncState()` | 新增 `b.dataset.uiDefaultTool` | 自动化测试可观测 |
| `reload()` 测试缝 | 改为「load + **应用冷启动落点** + render」 | 让它成为**忠实的**冷启动模拟 |

### 关键实现口径

1. **占位工具不可点**：占位工具的卡片上**不渲染** `data-act="open-tool"`，也没有「设为默认」按钮；
   `open-tool` / `set-default` 两个动作里**另有防御性判断**（防「绕过界面直接调接口」）。
2. **默认工具必须落盘**：`set-default` 走 `save(DB)`，写盘失败由 `save()` 提示「保存失败，请重试」并**不改界面状态**。
3. **系统不自动设默认**：进入某工具**不会**把它设成默认 —— 「进入过」≠「默认工具」。
4. **提醒扫描只在进入工具时做**：工具箱页不属于任何工具，在那儿弹「N 件物品即将到期」是替另一个工具说话。

### 验收

| 闸 | 结果 |
|---|---|
| 自检 | ✅ **179 / 179**（新增 5 条：DoD 66–70） |
| 变异 | ✅ **103 条全抓 / 漏网 0**（新增 6 条：M98–M103，另修 M90 锚点） |
| 对账 | ✅ **0 阻塞**（DoD 70 条 / 断言块 174 条 / 运行时断言 179 条 / 原型导出 API 68 个） |

---

## r27–r66 断档说明（2026-11-02 文档迁移时补记 · 不是逐轮补记）

> 本记录最后一条是 **v1.5 / r24（2026-10-23）**。此后 `prototype/index.html` 与 `prototype/core.js` 在 r27–r64 期间持续被修改，并在 r65 之后进入「原型优化」专项，但**本文件从未补记**。迁移时按「不杜撰历史」纪律**不逐轮重建**，只登记下列**可在其他文档中核实**的事实及其出处；每条出处为写入当时的文件路径（括号内为迁移后路径）。

| 事实 | 可核实的数字 / 记载 | 出处 |
|---|---|---|
| **L1 纯逻辑层 `core.js` 规模增长** | 本文 v1.5 记「46 → **47 函数**」；现为 **51 函数 + 8 常量**（+ 2 个 DB 存取器 → 导出集合共 61 个成员），文件 **1143 行** | `docs/现状梳理.md:73`（→ `docs/requirements/handoff.md`）、`README.md:50` |
| **页面层 `index.html` 规模增长** | 本文 v1.4 记「2176 行」；现为 **3455 行** | `docs/现状梳理.md:72` |
| **页面数 7 → 8（口径尚未对齐）** | `README.md:49` 与 `docs/requirements/optimize/需求摘要-原型优化.md:7`（2026-10-29 时点）记 **7 个页面**（工具箱 + 6 个工具内页：tools / home / add / detail / settings / categories / alerts）；`docs/现状梳理.md:72` 记 **8 个页面**（多出「今日总览」）。两处数字均各自过闸、但口径不一致（盘点 `expiry-records.md` §2 问题 8），**以批 E README/handoff 对齐结果为准，本文不裁决** | 同左 |
| **r27：识别通道改为设备直连 + 零云函数** | 本文 v1.2「说明」节写的「小程序端换成『录音 → 云函数 → MiniMax ASR』」已作废：r27 起为用户自配密钥 + 设备直连 MiniMax + 零云函数（DoD 97），并新增图片识别（OCR）通道 | 需求变更记录 r27 条目（`docs/CHANGELOG.md:2789` → `../../history/requirements-changes.md`）；ADR-002 状态行 |
| **r36：语音抽取口径改为「大模型抽取 + 规则保底」** | 本文 v1.2 的 `parseVoiceText` 纯规则解析器不再是唯一路径（§16.2 #23 已决 A） | 需求变更记录 r36 条目（`docs/CHANGELOG.md:2015`） |
| **r62：记账 / 待办在原型里标「仅小程序端」** | 原型工具箱页把记账、待办两张卡标为「**仅小程序端**」（不可点、不可设默认）——原型没有这两个工具的页面，标「开发中」是说谎；工具注册表 3 → 4（`expiry` / `ledger` / `todo` live，`countdown` planned） | 需求变更记录 r62 条目（`docs/CHANGELOG.md:176-183`） |
| **r65–r71：原型优化专项（暖纸调性 + 今日总览）** | 主色改梅子紫 `#4d3045`（r65 修订，取代原「压暗保留绿 `#3F8265`」）等视觉系统改造与「今日总览」页，记录不在本文件 | `docs/现状梳理.md:362`；专项记录见 `docs/requirements/optimize/`（→ `docs/requirements/project/history/` 与 `docs/requirements/project/prototypes/`，迁移方案 §2.1 #7–#13、§2.3 #48–#50） |

**未核实 / 未登记**：r27–r64 之间除上表外对原型的其他逐轮改动（如 r29 一致性复核、r34 §8.2 组件规格对账等是否触及原型）本次迁移**未逐条核对**，不在此声称。如需完整轨迹，以 `git log -- prototype/index.html prototype/core.js` 与需求变更记录对应 r 条目为准。
