# PA-0A 合并工单：第八章 P1-7 工具箱收敛（合并分支 p1-7-toolbox-converge）

| 项 | 值 |
|---|---|
| 批次 | PA-0A |
| 设计依据 | `docs/android/requirements/personal-agent-design-2026-12-10.md` 第八章 :1205-1335、总则 :10-53、基线口径表 :54-66（行号以本工单撰写时点的设计文档为准） |
| 合并对象 | `origin/p1-7-toolbox-converge`（提交 `e8134fea`，9 文件 +732/−143，基点 `c914e58`）→ 合入当前工作分支 `feat/personal-agent-2026-12` |
| 核对基点 | 撰写时 `git rev-parse --short` 实测：HEAD = `2f15d4fe`、`origin/main` = `58985228`、`origin/p1-7-toolbox-converge` = `e8134fea`；`git merge-base HEAD origin/p1-7-toolbox-converge` = `c914e585`（与设计头部元信息一致）；`git log --oneline HEAD..origin/p1-7-toolbox-converge` 仅 1 条提交；`git diff --shortstat HEAD...origin/p1-7-toolbox-converge` = `9 files changed, 732 insertions(+), 143 deletions(-)` |
| 前置说明 | 设计 3.9 写「合入基点 main be345bc」已过期（`origin/main` 已到 `58985228`）；本工单已在**仓库根**实测 `git diff --name-only be345bc..origin/main -- cc_helper_app/lib/settings cc_helper_app/lib/tools cc_helper_app/test/tools` 为 **0 个文件**，冲突面分析与设计 3.9 完全一致，施工以实际分支为基即可（所有 git diff pathspec 均带 `cc_helper_app/` 前缀、在仓库根执行） |
| 流程依据 | `docs/development/personal-agent-2026-12-10/README.md` §6.1（:127-133）：合并批次由脚本 `git fetch origin <分支>` + `git merge --no-ff --no-commit origin/<分支>` 合入工作分支 `feat/personal-agent-2026-12`；冲突解决员**只改文件、不做任何 git 写操作**，暂存 / 审计（`tools/merge_audit.mjs`）/ 提交 / 推送由脚本执行；**全程无 rebase**——设计 3.9「先 rebase 到当前 main」的表述不执行 |

---

## 1. 目标与范围

### 1.1 目标（对应设计 3.2 :1226-1228）

把 P1-7 分支整体合入当前工作分支：34 个本地离线工具**零删除、零逻辑改动**，只做目录层分组 / 展示——日常类前置默认展开（19 项）、开发文本类默认折叠（15 项）、可在设置中隐藏（`devToolsHidden` 轻偏好）；搜索永远能找到所有工具。分支已带齐注册表过滤层、页面分组、设置链路与测试（核对员与独立复核均判「成立」），本批是**合并 + 解冲突 + 回归 + 口径重算**，不是新写功能。

设计 3.3.4 的「工具收藏」（Q4 已拍板本批加，:1268-1272）**不在本批**——分支代码里没有收藏实现（分支版 `local_tools_page.dart` grep `收藏|favorite|Favorite|star` = 0，撰写时实测），归 **PA-0A-gap** 紧随本批施工。

### 1.2 明确不做项（越界即停，防止顺手扩范围）

照抄设计 3.5（:1281-1289）并补工程边界：

1. 不删除 / 合并任何一个工具（34 项一个不少，测试钉住）。
2. 不改任何工具的实现文件；不改工具行为（`kit_*_tools_page.dart` 等一律不动）。
3. 不动 agent 侧工具注册表：`cc_helper_app/lib/agent/tools/tool_registry_impl.dart` 及各 `*_tools.dart` 一律不改，`specs()` 实例数保持 63。
4. 不做自定义排序（设计 ：1288「另立项」）。
5. 不做折叠态持久化（Q3 已拍板不持久化，:1334）：`_devExpanded` 保持页面内临时态，不落偏好键。
6. **本批不加收藏**：合并后 `local_tools_page.dart` 中不得出现星标 / 收藏 / 收藏区代码（grep `收藏|favorite|Favorite|star` 应为 0）；出现即说明范围混入，停下报告。
7. 不动备份键、清空槽、journal 版本、`ModuleKey`：`devToolsHidden` 是 SharedPreferences 轻偏好，不进 20 键备份信封、不在 `clearSlots`（设计 ：1315）。
8. 不顺手修既有滞后注释：`tool_registry_impl.dart:12` 头注释写 todo「6 项」（代码实为 7 项）已在基线口径表（:58）登记「注释滞后，代码是对的」，本批不改。
9. 合并提交里不得混入分支 9 文件之外的改动（除冲突解决所必需的上下文行）；发现 merge 工具带出的意外文件，逐个核对来源再决定去留。
   - **口径澄清（2026-12-11，合并复核死锁后由主会话补写，未经用户逐项确认）**：本条与步骤 7、§4 末尾、§5 第 1 行、§10 第 1 条里的「净改动 ⊆ 分支 9 文件」约束的是**合并内容**——`cc_helper_app/` 下以及记录目录之外的净改动必须恰为分支 9 文件。记录目录 `docs/development/personal-agent-2026-12-10/`（`LEDGER.md`、`plan.json`、`README.md`、`reviews/`、`workorders/`、`workflow.dwf.ts`、`tools/`）是流程自己的台账与留痕：工作流脚本每批提交都按设计把它们一并提交（暂存范围含整个 `docs/`，`stageAll()` 做 `git add -A`，`commitBatch()` 的 `git commit` 不带 pathspec），所以合并提交里出现记录目录文件是流程既定行为，**不计入「9 文件之外」，不算偏差，不必记 deviations**。合并复核对记录目录只核对一件事：其中的改动确属流程记录（台账、评审留痕、工单、工作流脚本的填洞回填），没有夹带应用改动。本次合并提交里的记录目录文件（撰写本条时）：`LEDGER.md`、`reviews/PA-0A.md`、`workflow.dwf.ts`（开工确认洞的回填）、`workorders/PA-0A.md`（本条澄清）。此前修订回应里「已如实记录偏差（见 deviations）」的说法不成立——当时仓库里没有这条记录；按本条澄清，带记录目录文件不构成偏差，留痕「偏离原则之处：无」成立，这件事本身另记在总账 `LEDGER.md` 的「设计文档问题与待定事项」与「停下来等人的记录」。
10. 不改 `be345bc..origin/main` 期间 main 侧在设置四文件新增的任何键 / 字段 / 行（清单见 §8.2），两边都要保留。

---

## 2. 涉及文件清单

### 2.1 分支带入的修改（8 个，行号为分支 `e8134fea` 上的实测行号）

| 文件 | 分支改动（撰写时逐行实测） |
|---|---|
| `cc_helper_app/lib/tools/local_tool_registry.dart` | 纯新增 +27/−0（分支文件 311 行）：`isDev`(:30)、`isDaily`(:33) 分类 getter；`dailyTools`(:295-296)、`devTools`(:301-302)、`browseTools({required bool showDevTools})`(:308-311) 三个纯过滤函数；既有 `LocalToolCategory` 四分类(:10-28 HEAD 同位)与 `registerLocalTools`(HEAD :283-284) 不动 |
| `cc_helper_app/lib/tools/local_tools_page.dart` | 浏览态分组（分支 555 行）：`_devExpanded = false`(:37)、`_devHidden` getter 直读偏好未设置按显示(:40)、`_browsing`(:48)、`_matches` 平铺全量(:50-58)、最近使用上限 4(:63) 且浏览态仅收日常类(:81)、浏览态分组渲染（`if (browsing)` :136 起：日常组标题 ：137、日常项循环 ：139 无条件展开、开发组 `!devHidden` 才渲染 ：140、组头调用 ：142、展开内容 ：143）、组头标题「开发文本 · $count 项」(:167) 与两态副标题(:168)、点按切换(:174)；工具行统一走 `_toolTile`(:180，日常 ：139 / 开发 ：145 / 搜索平铺 ：152 三处复用)；`browseTools` 在页面 0 引用，搜索 / 分类 chip 走 `_matches` 平铺 |
| `cc_helper_app/lib/settings/settings_models.dart` | `SettingsState.devToolsHidden` 四处插入：构造默认 `false`(:161)、字段声明(:228)、`copyWith` 参数(:259)、`copyWith` 赋值(:287) |
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys.devToolsHidden = 'cc_helper.dev_tools_hidden'`(:105)，前置 ⚠️ 注释「只影响工具目录浏览态的分组展示」(:103-104) |
| `cc_helper_app/lib/settings/settings_controller.dart` | `_withPrefs` 恢复插在 `language` 之后(:137-139)；新增 `setDevToolsHidden` 走 `_write` 统一写入通道(:385-390) |
| `cc_helper_app/lib/settings/settings_page.dart` | `_personalizationGroup` 签名改 `(AppTokenSet tokens, SettingsState state)`(:196) 与调用点带参(:182)；个性化组「模块管理」行后插「显示开发文本工具」开关行（`SettingsRow` :217 起：title :218、icon `filter` :219、说明文案 :220、`trailing` 经 `_switch` → `_runAction` → `setDevToolsHidden`、anchor `personalization.devTools` :227） |
| `cc_helper_app/test/tools/local_tools_kit_test.dart` | `pumpWidget` 包 `ProviderScope`(:24) 并 override `settingsPrefsProvider` 为 `MemorySettingsPrefs`(:26-27) |
| `cc_helper_app/test/tools/local_tools_page_test.dart` | `pumpTool` 注入 `settingsPrefsProvider` override(:25；helper 定义 :13) |

### 2.2 分支带入的新增（1 个）

| 文件 | 内容 |
|---|---|
| `cc_helper_app/test/tools/toolbox_converge_test.dart` | 新增 237 行：`kBaseDevToolTitles` 十二项开发类标题(:40-54，注释 :40、const :41、列表项 :42-53)、`_pumpTools` 辅助（320×900 视口 + `settingsPrefsProvider` override，:56-74）、分组纯函数 / 浏览态 / 设置隐藏 / 控制器与开关行四组用例（断言行号见 §4.1） |

### 2.3 重点核对文件（实测零冲突；若实际合并报冲突按 §8.1 手解，main 侧改动清单见 §8）

工单评审员在本会话以只读合并预演 `git merge-tree --write-tree --name-only HEAD origin/p1-7-toolbox-converge` 实测：退出码 0、**零冲突文件**、9 文件全部可自动合并；撰写员以 `git show 119ca44:<四文件路径>` 抽查预演产物 tree 核实——设置四文件两侧内容并存且无冲突标记（`devToolsHidden` 恢复自动落在 `language` 之后，与 §8.1 要求的位置一致）。以下四文件是合并后**必须逐行核对两边保留**的重点，不是预期必手解项：

| 文件 | 核对点（两侧 hunk 相邻但不重叠） |
|---|---|
| `cc_helper_app/lib/settings/settings_controller.dart` | main 侧跨域联动三项恢复（HEAD :134-142）与分支 `devToolsHidden` 恢复（分支 :137-139，插在 `language` 之后）落在同一 `_withPrefs` `copyWith` 参数表相邻行 |
| `cc_helper_app/lib/settings/settings_models.dart` | 双方 hunk 都在 `language` / `busy` / `actionError` 锚点附近（HEAD 构造默认 :156-165、字段 :236-243、`copyWith` 参数 :261-270、赋值 :291-302） |
| `cc_helper_app/lib/settings/settings_store.dart` | main 侧在同类追加过 6 个键（HEAD link 三键 ：92/:95/:99 等），分支在 `scheduleGrouping`(:123) 后追加 `devToolsHidden`(:105 分支行号)，hunk 相邻 |
| `cc_helper_app/lib/settings/settings_page.dart` | main 侧 c914e58..HEAD +268/−28（总改动 296 行；含新增 `_crossDomainGroup` 调用 ：234 等），分支只改 `_personalizationGroup` 签名 / 调用点并插一行开关行，插入点须逐行核对 |

预期干净并入（main 侧自 `c914e58` 未动过，撰写时在仓库根实测 `git diff --name-only c914e58..HEAD -- cc_helper_app/lib/tools cc_helper_app/test/tools` 为 0 文件）：`local_tool_registry.dart`、`local_tools_page.dart`、3 个测试文件（其中新增 1 个）。

---

## 3. 分步清单（9 步，按依赖排序）

1. 合并前盘点：`git status` 确认工作区干净、当前在 `feat/personal-agent-2026-12`；`git rev-parse --short origin/p1-7-toolbox-converge` 应为 `e8134fea`、`git merge-base HEAD origin/p1-7-toolbox-converge` 应为 `c914e585`，与 §核对基点 一致才继续；记录合并前口径（§6 表左列）。
2. 执行合并（脚本固定流程，README §6.1 第 1 步 :129）：`git fetch origin p1-7-toolbox-converge` 后 `git merge --no-ff --no-commit origin/p1-7-toolbox-converge`；退出码 0（无冲突）或 1（有冲突）都算开始成功，记录分支顶端提交（`e8134fea`）与冲突文件数。**双路径**：① 若真有冲突（工单评审 merge-tree 预演为**零冲突**，此路径按当前批次顺序不应出现）→ 按步骤 3-6 手解；② 零冲突（预演实测情形，9 文件全部自动并入）→ 跳过手解，直接进入步骤 3-6 的**逐行核对模式**：对自动合并结果核对 §8.1 两边保留清单逐项都在（可用 `git show <预演/合并后路径>:<文件>` 或直接打开合并后文件；`devToolsHidden` 恢复落点应在 `language` 之后）。无论哪条路径，若 `local_tool_registry.dart`、`local_tools_page.dart`、3 个测试文件报冲突，停下逐个核因（main 侧本不该动过它们）。此后步骤 3-6 **只改文件，不做任何 git 写操作**（暂存 / 审计 / 提交 / 推送由脚本按 README §6.1 第 2/5 步执行）。
3. `settings_controller.dart`（有冲突则手解；零冲突则逐行核对）：`_withPrefs` 的 `copyWith` 参数表按顺序保留 main 侧 `todoDefaultTiming` 恢复（HEAD :131-133）、三项跨域联动恢复 `linkExpiryTodo` / `linkOverdueBriefing` / `linkHabitBreak`（HEAD :134-142）、`language`（HEAD :143-145），并在其后有分支的 `devToolsHidden` 恢复（分支 :137-139，`?? current.devToolsHidden` 未设置按显示）；`setDevToolsHidden` 整段方法（分支 :385-390，走 `_write`）在；**两边偏好一个都不许丢**（merge-tree 预演产物核实：devToolsHidden 落 :146-148，紧随 language）。
4. `settings_models.dart`（同上双模式）：四处锚点（构造默认、字段声明、`copyWith` 参数、`copyWith` 赋值）同时保留 main 侧 link 三字段（HEAD :156-158/:261-263/:291-293 等）与分支 `devToolsHidden` 四处（分支 ：161/:228/:259/:287，默认 `false`）；锚点行 `language`(:163/:237/:268/:300)、`busy`(:164/:240/:269/:301)、`actionError`(:165/:243/:270/:302) 不得位移丢失。
5. `settings_store.dart`（同上双模式）：main 侧全部既有键（含 `c914e58` 后新增 6 键，见 §8.2）在，`scheduleGrouping`(HEAD :123) 之后有分支的 `devToolsHidden` 键与 ⚠️ 注释（分支 ：103-105）；键值字符串 `'cc_helper.dev_tools_hidden'` 逐字符一致。
6. `settings_page.dart`（同上双模式）：main 侧新增段全部保留（含 `_crossDomainGroup(tokens, state)` 调用 ：234、组结构 ：230-243、`_crossDomainGroup` 定义等）；分支改动在——`_personalizationGroup` 调用点带参（分支 :182）、签名 `(AppTokenSet tokens, SettingsState state)`（分支 :196）、组内「模块管理」行后开关行（分支 :217 起，文案与 anchor 逐字一致 ：218/:220/:227）。
7. 合并结果自检（--no-commit 状态，合并提交尚不存在）：`git diff --cached --name-only`（脚本已暂存，输出即合并净改动文件清单）确认净改动 ⊆ 分支 9 文件 + 记录目录文件（记录目录 `docs/development/personal-agent-2026-12-10/` 是流程台账与留痕，随每批提交入库，不计入「9 文件之外」，口径见 §1「不做」第 9 条；`cc_helper_app/` 下的净改动必须恰为分支 9 文件）且不含任何 `cc_helper_app/lib/agent/**`；grep 全仓 `devToolsHidden` 应命中设置四文件 + 分支测试；`grep -rn "dev_tools_hidden" cc_helper_app/lib/storage cc_helper_app/lib/core_logic` 应为 0（轻偏好不进存储口径，撰写时实测 HEAD 为 0）；`grep "收藏\|favorite\|Favorite\|star" cc_helper_app/lib/tools/local_tools_page.dart` 应为 0（防混入收藏实现）。提交后由脚本或施工者补验 `git diff --name-only HEAD^1 HEAD`（合并提交相对第一父）同为「9 文件 + 记录目录文件」。
8. 回归验证（由流程统一串行执行，不在本工单内擅自并行）：`flutter analyze` 干净；`flutter test test/tools/` 四文件全过；`flutter test test/settings/`（29 个既有测试）全过——重点 `cross_domain_settings_test.dart`（main 侧联动键回归）与 `settings_widget_gallery_entry_test.dart`（个性化组回归）；全量测试通过（东八区，除 4 个已知时区失败）。
9. 按 §6 口径重算表逐项实算并记录（总则 ：37-42「每次合入必做」），对账对象为工作流口径对账的**六项**：Agent 工具 63 / 备份键 20 / 清空槽 12 / journal v6 / ModuleKey 8 / 数据中心模块 8（README §4 批次表 PA-0A 行 :87 的五项 + census.mjs `counted.dataCenterModules` 第六项；总账 `LEDGER.md` :13/:20 同为六项口径）；另记本地离线工具 34（19/15，census 不数、由 `toolbox_converge_test.dart` :96-109 钉住）。任何一项不符即停，报差异、不编数字。

---

## 4. 测试计划（每步 ↔ 测试文件 ↔ 断言要点）

> 纪律：不许出现没有有效断言的测试。本批**不新写测试**，全部断言由分支带入（撰写时已逐行实测行号）；解冲突后要求既有用例全通过（回归不红）。

### 4.1 `test/tools/toolbox_converge_test.dart`（分支新增 237 行，对应步骤 2、3、7、8）

- 分组纯函数（:96-109）：`registerLocalTools()` 全量 `hasLength(34)`(:98)、id 去重仍 34(:99)、`dailyTools` 19(:102)、`devTools` 15(:103)、两组各自满足 `isDaily` / `isDev`(:104-105)、两组 id 并集等于全量 id(:107-109)——钉死「零删除、id 唯一」。
- `browseTools` 三态（:123-126）：`showDevTools: false` 等价 `dailyTools`(:123-124)、`showDevTools: true` 仍 34(:126)。
- 浏览态分组（:133-159）：无搜索无筛选时「日常工具」`findsOneWidget`(:133)、「单位换算」可见(:134)、「JSON 格式化」不可见(:135)；点组头「开发文本 · 15 项」(:137/:145) 展开后「JSON 格式化」可点开进 `KitDevToolPage`(:155-159)。
- 设置隐藏（:163-175）：预置 `devToolsHidden: true` 的 `MemorySettingsPrefs`(:166) 后浏览态无开发组（`find.textContaining('开发文本 · ')` `findsNothing` :169）；搜索框输入 `JSON`(:170) 仍 `findsOneWidget`(:172) 且可点开进 `KitDevToolPage`(:175)——钉死「搜索不受隐藏影响」。
- 控制器读写（:194-200）：`devToolsHidden` 初始 `false`(:194)、`setDevToolsHidden(true/false)` 后 state 与 `prefs.getBool` 均随动(:195-200)——钉死「写走统一通道、落盘可读回」。
- 设置页开关行（:226-232）：`SettingsRow`「显示开发文本工具」存在(:226)、切换后偏好落盘(:232)。

### 4.2 `test/tools/local_tools_page_test.dart`（分支已改造，对应步骤 2、8）

- 回归全绿；断言要点 = 既有用例不红。分支把 `pumpTool`(:13) 改为注入 `settingsPrefsProvider` override(:25)——页面新增的 `_devHidden` getter 直读该 provider，不注入则页面读不到偏好。该文件 HEAD 版本本就调用 `registerLocalTools()`(:53)，是 34 项的第 3 处调用点（生产代码仅 `local_tools_page.dart:31/:50` 两处）。

### 4.3 `test/tools/local_tools_kit_test.dart`（分支已适配，对应步骤 2、8）

- 回归全绿；断言要点 = 既有用例不红。分支包 `ProviderScope`(:24) 并 override `settingsPrefsProvider`(:26-27)，与 4.2 同因。

### 4.4 `test/tools/local_tools_extra_test.dart`（本批未动，对应步骤 8）

- 回归全绿；扩展工具 14 项在 34 内，不受分组影响（分支对 extra 只做分类映射，`extra_tool_descriptors.dart` 的 dev 三项 ：88/:92/:96 归入开发文本组）。

### 4.5 `test/settings/`（29 个既有测试，对应步骤 6、8）

- 回归全绿；断言要点 = main 侧既有行为不红：`cross_domain_settings_test.dart`（link 三键读写——步骤 3/4/5 解冲突「两边都保留」的回归证明）、`settings_widget_gallery_entry_test.dart`（「我的 CC」个性化组结构——步骤 6 插入开关行后组内行数变化的回归点）；其余按目录全量跑。

### 4.6 合并结果自检（对应步骤 7，grep 级检查，非 flutter 测试）

- `grep -c "browseTools" cc_helper_app/lib/tools/local_tools_page.dart` = 0（搜索 / chip 不走 `browseTools` 的结构性证据，撰写时实测分支版为 0）。
- `grep -rn "dev_tools_hidden" cc_helper_app/lib/storage cc_helper_app/lib/core_logic` 输出 0 行（撰写时实测 HEAD 为 0）。
- `git diff --cached --name-only`（--no-commit 状态下脚本已暂存，输出即合并净改动文件清单）⊆ 分支 9 文件 + 记录目录文件（口径见 §1「不做」第 9 条：记录目录 `docs/development/personal-agent-2026-12-10/` 是流程台账与留痕，不计入；`cc_helper_app/` 下必须恰为 9 文件）；提交后补验 `git diff --name-only HEAD^1 HEAD` 同为「9 文件 + 记录目录文件」。

---

## 5. 行为与边界纪律对照清单（评审员逐条核对）

照抄设计 3.4（:1274-1279）四条，每条给出核对方法：

| # | 纪律（设计原文口径） | 核对方法 |
|---|---|---|
| 1 | **零删除、零逻辑改动**：`local_tool_registry.dart` 的 diff 全是新增（+27/−0）；未动 agent 侧工具注册表（`tool_registry_impl.dart`），也未动任何工具实现文件 | 步骤 7 的 `git diff --cached --name-only` 清单里 `cc_helper_app/` 下 ⊆ 9 文件（记录目录文件不计，口径见 §1「不做」第 9 条）且不含 `cc_helper_app/lib/agent/**`（9 文件里本就没有 agent 文件）；分支侧 `git diff c914e58..origin/p1-7-toolbox-converge -- cc_helper_app/lib/agent` 为 0 文件（撰写时在**仓库根**实测；注意 pathspec 须带 `cc_helper_app/` 前缀且在仓库根执行）；`local_tool_registry.dart` 合并后仍含 `localToolItems` 20 项 + extra 14 项（`id: '` 计 20、`categoryKey` 分布 calc 3 / finance 1 / life 7 / dev 3，撰写时实测） |
| 2 | **搜索不受折叠与隐藏影响**：折叠只是不展示，隐藏只是浏览态不分组；搜索与分类 chip 永远在全量里找，搜到了就能打开 | 测试 4.1 第 4 组（:163-175）通过；页面 `_matches` 平铺全量（分支 :50-58）、grep `browseTools` = 0 |
| 3 | **最近使用只收日常类**：开发类工具不进「最近使用」区，避免浏览态首屏又被开发类占满 | 页面过滤条件 `(!browsing \|\| item.category.isDaily)`（分支 :81）在合并后原样保留；上限 4 为既有行为（HEAD `local_tools_page.dart:41` 同款，非本分支新增——文档 3.3.2 把两者并列表述，按「上限已有、分支只加分类过滤」理解） |
| 4 | **开关失败不假报**：`setDevToolsHidden` 写失败时可见开关态不变、不假报成功（与设置统一写入通道 OV-2 同口径） | `setDevToolsHidden` 走 `_write`（分支 :385-390；`_write` 定义 HEAD `settings_controller.dart:418`，全文件 19 处使用，撰写时实测）；`SettingsState.busy` / `actionError` 机制复用既有通道，不新造写路径 |

---

## 6. 口径变化（口径重算表；设计 3.8 :1312-1318 预期全部不变）

重算方法按总则 :37-42。左列为撰写时在 HEAD `2f15d4fe` 的实测值——PA-0A 是批次序第一个合入批次（README §4 批次表 :87），开工时无前批口径变化；若批次顺序调整致有前批先行合入，左列以开工时 `tools/census.mjs` 实测为准。中列为合并后预期值（与 README §4 PA-0A 行 :87 同值），右列为重算方法（每项均给出实算依据；**合入后必须重新实算**，不照抄任何一边旧数字，README §6.1 第 2 步 :130 同口径）。

| 口径 | 合并前（HEAD 实测） | 合并后预期 | 重算方法（撰写时已按此法实算过一轮） |
|---|---|---|---|
| Agent 工具 | 63 | 63 | 各 `*_tools.dart` `specs()` 列表逐文件点实例：alarm 1（`alarm_tools.dart:225` 单行列表）/ expiry 11 / habit 9 / kit 8 / ledger 6 / notes 5 / schedule 5 / sleep 5 / todo 7（`todo_tools.dart:114-122`）/ weight 6；`id: '域.名'` 形态去重 60 + `expiry.category.add/rename/delete` 3 = 63（`undo` 是动作键不是工具 id）。分支 9 文件不含 agent 侧文件，合入不动 |
| 本地离线工具 | 34（日常 19 / 开发 15） | 34（日常 19 / 开发 15） | `registerLocalTools` = 基础 20（`local_tool_registry.dart` `id: '` 计数）+ 扩展 14（`extra_tool_descriptors.dart` `categoryKey` 分布 calc 3 / finance 1 / life 7 / dev 3）；日常 19 = 基础 8 + 扩展 11，开发 15 = 基础 12 + 扩展 3。注意 34 与 63 是两套注册表，不混算（设计 ：1314） |
| 备份键 | 20 | 20 | `coreExportPayload()` 11 键（`core_logic/core/core.dart:1264-1279`：schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries）+ `exportBackup()` 追加 9 键（`storage_service.dart:3045-3068`：todo(:3045)/personalMemory(:3048)/preferences(:3049)/weeklySummaries(:3050)/notes(:3051)/habits(:3055)/chat(:3060)/schedule(:3061)/sleep(:3065)） |
| 清空槽 | 12 | 12 | `clearSlots` 逐个点数（`storage_service.dart:154-167`：main/prefs/aiKey/todo/corrupted/notes/habits/sleep/personalMemory/schedule/preferences/weeklySummaries） |
| Journal 版本 | v6 | v6 | `kClearJournalVersion = 6`（`storage_service.dart:174`） |
| ModuleKey | 8 | 8 | `backup.dart:55-77` 枚举 8 值（ledger/completedTodos/items/weights/notes/habits/schedule/sleep） |
| 数据中心模块 | 8 | 8 | `cc_helper_app/lib/data_center/data_center_models.dart:19` 起 `enum DataCenterModule` 枚举值逐个点数（实测 8 值 expiry/ledger/todo/weight/notes/habits/schedule/sleep）；`tools/census.mjs`（:190 读该文件、:214 `counted.dataCenterModules`）将其作为与 `ModuleKey` 并列的独立口径项计数，两者是两个枚举、不要混同；分支 9 文件不含 `data_center`，合入不动。census 六项对账（tools/backupKeys/clearSlots/journalVersion/moduleKeys/dataCenterModules）中前五项即上表与 ModuleKey 行，此项为第六项 |

- `devToolsHidden`（及后续 PA-0A-gap 的收藏键）**不进上表任何口径**：是 SharedPreferences 轻偏好，不进 20 键备份信封、不在 `clearSlots`、不进 `ModuleKey`（设计 ：1315；`grep -rn "dev_tools_hidden" lib/storage lib/core_logic` = 0 行，撰写时实测）。
- 若重算与预期不符：停下、报差异、按实际值更正总账，不编数字（总则 ：42）。

---

## 7. 验收对照（设计 3.6 :1291-1298 逐条映射）

| 设计验收条目 | 映射 |
|---|---|
| 工具箱首屏只显示日常工具（19 个，默认展开）；开发组标题「开发文本 · 15 项」、副标题「已折叠，点一下展开」；点一下展开后 15 个开发类工具全出现，再点收起 | 测试 4.1 第 3 组（:133-159，标题/副标题/展开与打开）；人工：真机进工具箱目测组头两态文案（:168 副标题「开发类与文本处理工具」展开态） |
| 设置开关默认开（显示但折叠）；关闭后工具目录不再展示开发文本分组；关闭后搜索「JSON 格式化」仍能打开对应工具 | 测试 4.1 第 4 组（:163-175）+ 第 5 组（:194-200 默认 `false`）；人工：设置页开关行（分支 ：217 起）切换一次观察首屏 |
| 最近使用上限 4 条、仅日常类；开发类工具用过后不出现在「最近使用」区 | 上限 4 为既有行为（HEAD `local_tools_page.dart:41`）；「仅日常类」核对页面过滤（分支 ：81）+ 人工：打开一个开发类工具后回首屏看「最近使用」区不出现；分支测试无此专项断言（撰写时 grep 分支测试文件「最近使用」零命中），列为人工检查项，不假装有测试覆盖 |
| 收藏星标点一下进收藏区置顶展示，再点移出；收藏区为空时不展示；重启应用后收藏仍在 | **本批无此验收**——归 PA-0A-gap；本批验收该条记「由 PA-0A-gap 承接」 |
| 总数仍为 34 项、id 唯一（测试钉住）；`flutter analyze` 干净；全量测试通过（东八区；除 4 个已知时区失败外全过） | 测试 4.1 第 1 组（:96-109）；`flutter analyze` 与全量测试由流程统一执行（步骤 8） |
| 深色与最大字号下无溢出（分组头、开关行、最近使用区） | 人工检查：深色主题 + 最大字号过一遍工具箱（分组头 ：167-168、设置开关行分支 ：217 起、最近使用区分支 ：118 起）；分支测试的 `_pumpTools` 用 320×900 窄视口（:56-74 内，`physicalSize` :57）已压一遍布局，但不替代深色 / 大字号人工目测 |

---

## 8. 预期冲突与 main 侧保留清单（合并工单专项）

### 8.1 四个重点文件两边各要保留什么（零冲突预演下即为核对清单；真冲突时为手解指引）

| 文件 | main 侧保留（HEAD `2f15d4fe` 实测） | 分支侧并入（`e8134fea` 实测） |
|---|---|---|
| `settings_controller.dart` | `_withPrefs` 内 `todoDefaultTiming` 恢复(:131-133)、跨域联动三项恢复 `linkExpiryTodo`/`linkOverdueBriefing`/`linkHabitBreak`(:134-142)、`language` 恢复(:143-145)；`_write` 通道及其 18 处调用不动 | `devToolsHidden` 恢复插在 `language` 之后（分支 :137-139，`prefs.getBool(...) ?? current.devToolsHidden`）；`setDevToolsHidden` 方法整段（分支 :385-390） |
| `settings_models.dart` | link 三字段四处（构造默认 ：156-158、`copyWith` 参数 ：261-263、赋值 ：291-293）与全部既有字段锚点 `language`/`busy`/`actionError`（:163-165/:237-243/:268-270/:300-302） | `devToolsHidden` 四处：构造默认 `false`(:161)、字段(:228)、`copyWith` 参数(:259)、赋值(:287) |
| `settings_store.dart` | 全部既有键，含 `c914e58` 后新增 6 键（§8.2）；类止于 `scheduleGrouping`(:123) | `devToolsHidden = 'cc_helper.dev_tools_hidden'`(:105) 及 ⚠️ 注释(:103-104)，插在 `scheduleGrouping` 后 |
| `settings_page.dart` | main 侧 c914e58..HEAD 的 +268/−28（总改动 296 行）全部保留：组结构 children(:230-243，含 `_crossDomainGroup(tokens, state)` 调用 :234)、`_crossDomainGroup` 定义、其余 main 新增段；`_switch`(:1885)、`_runAction`(:1908) 既有机制不动 | `_personalizationGroup` 调用点带参(:182)、签名 `(AppTokenSet tokens, SettingsState state)`(:196)、「模块管理」行后插开关行(:217 起，title/icon/说明/anchor 逐字 ：218/:219/:220/:227) |

### 8.2 main 侧自分支基点 c914e58 以来新增、必须保留的键 / 字段 / 行

撰写时在**仓库根**用 `git diff c914e58..HEAD`（pathspec 全带 `cc_helper_app/` 前缀）实测：设置四文件 +37/+19/+24/+268(−28)；口径相关目录 `cc_helper_app/lib/storage`、`cc_helper_app/lib/core_logic`、`cc_helper_app/lib/agent` 共 **26 文件 +6650/−48** 的 main 侧既有演进（`storage_service.dart` +780、`agent/tools/schedule_tools.dart` 等；`clearSlots` 由基点 8 槽演进为 HEAD 12 槽、`kClearJournalVersion` 由 v3 到 v6——基线口径表 :54-66 描述的 20 键 / 12 槽 / v6 / 63 工具正是演进后 HEAD 的状态）。这些目录**不在分支 9 文件内**，合并自动取 HEAD 侧、不触碰不冲突，无需逐行核对；冲突解决只涉及设置四文件。必须保留：

1. `settings_store.dart` 新增 6 个偏好键：`batteryGuideShown`、`exactAlarmGuideShown`、`missedReminderAcks`、`linkExpiryTodo`('cc_helper.link_expiry_todo')、`linkOverdueBriefing`('cc_helper.link_overdue_briefing')、`linkHabitBreak`('cc_helper.link_habit_break')（link 三键现为 HEAD :92/:95/:99）。
2. `settings_models.dart` 新增 3 个字段：`linkExpiryTodo` / `linkOverdueBriefing` / `linkHabitBreak`（默认 `true`，HEAD :156-158），及配套 `copyWith` 参数与赋值（:261-263/:291-293）。
3. `settings_controller.dart` 新增的三项跨域联动恢复（HEAD :134-142）与 `todoDefaultTiming` 恢复（:131-133）。
4. `settings_page.dart` 新增的 `_crossDomainGroup` 调用（HEAD :234）及其整段定义等 main 侧改动。
5. 工具 / 槽 / 备份键 / journal / ModuleKey / DataCenterModule：**本批零增量**——分支侧 `git diff c914e58..origin/p1-7-toolbox-converge -- cc_helper_app/lib/agent cc_helper_app/lib/storage` 为 0 文件（撰写时在仓库根实测），合并净改动不含这些目录；合入后口径仍是 HEAD 现值 63 / 20 / 12 / v6 / 8 / 8（基点 c914e58 的旧值 8 槽 / v3 不是预期，勿照抄分支内旧数字）。

### 8.3 口径重算表

见 §6（合并工单专项 = 该表 + 总则 ：37-42 的重算纪律；合入后立即实算再报总账）。

---

## 9. 风险与待定项

### 9.1 风险

1. **`settings_page.dart` 是最大核对面**（main 侧 +268/−28，总改动 296 行 vs 分支 ~18 行）：merge 工具可能给出错误两侧组合，预演虽零冲突，仍须逐行核对插入点（步骤 6）；核对/解完后以 `test/settings/settings_widget_gallery_entry_test.dart` 与 `settings_b_layout_test.dart` 回归兜底。
2. **两边偏好混丢**：`_withPrefs` 的 `copyWith` 参数表三处相邻插入（main link 三项、`language`、分支 `devToolsHidden`），漏一边不会编译报错、只会在运行时静默丢偏好——步骤 3 完成后逐行数参数（应有 `todoDefaultTiming` + link 三项 + `language` + `devToolsHidden` 全部在）。
3. **语义冲突不报编译错**：分支 `_devHidden` getter 直读 `settingsPrefsProvider`（分支 :40），若页面文件被自动合并进旧版本（HEAD 无 provider 依赖），页面读偏好会编译错——这反而是好事，编译错能暴露；真正危险的是「合并成功但行为回退」，靠测试 4.1 第 3/4 组兜底。
4. **`registerLocalTools` 调用点与文档不符**：设计 3.3.1 说「全仓仅两处调用」，实际生产 2 处 + 测试 1 处（`local_tools_page_test.dart:53`）= 全仓 3 处（撰写时实测）；不影响施工，按复核结论以生产代码 2 处理解。
5. **「_write 30+ 处」计数不实**：设计 3.3.3 写路径注释口径，实测 `_write` 全文件 19 次出现（:418 定义 + 18 处调用，撰写时 `grep -c` 实测）；不影响施工（复核判「部分成立」，以复核证据为准）。

### 9.2 待定项

1. **合入执行者与目标分支（已按 README §6.1 定案，不再是待定项）**：README §6.1（:127-133）把合并批次定为脚本固定流程——脚本 `git merge --no-ff --no-commit origin/p1-7-toolbox-converge` 合入工作分支 `feat/personal-agent-2026-12`，冲突解决员只改文件、不做 git 写操作，提交（标题 `[PA-0A] …：保留双方改动并重算口径`）与推送由脚本统一执行；本工单按该流程编写，设计 3.9 的「先 rebase」不执行。总则既定决策（设计 :52）「P1-6、P1-7、P1-8 三个分支由用户自己合入」在本工作流中由批次指派承接；若用户仍选择亲手合入，本工单步骤 1-9 原样适用（届时 git 写操作由用户执行，提交标题沿用 §6.1 第 5 步格式）。
2. **「最近使用仅日常类」无专项测试断言**：分支测试未覆盖该条（撰写时核实）；推荐默认：接受人工检查（§7 第三条），若评审要求补断言，归 PA-0A-gap 在同一测试文件续写，本批不扩。

---

## 10. 交付物清单（完成定义）

1. 合并落在 `feat/personal-agent-2026-12`：提交（标题 `[PA-0A] …：保留双方改动并重算口径`，README §6.1 第 5 步 :133）净改动 ⊆ 分支 9 文件 + 记录目录文件（口径见 §1「不做」第 9 条；步骤 7 `git diff --cached --name-only` 清单在案 + 提交后 `git diff --name-only HEAD^1 HEAD` 补验），设置四文件按 §8.1 走完手解或逐行核对路径（两边全保留）。
2. 步骤 7 自检结果记录在案（devToolsHidden 四文件命中 / storage 与 core_logic 零命中 / 页面收藏代码零命中）。
3. `flutter analyze` 干净；`test/tools/` 四文件 + `test/settings/` 29 文件回归全绿；全量测试通过（东八区，除 4 个已知时区失败）。
4. §6 口径重算表七行逐项实算并回填总账（预期 Agent 工具 63 / 本地 34 / 备份键 20 / 清空槽 12 / journal v6 / ModuleKey 8 / 数据中心模块 8 全不变；census 六项对账通过）。
5. 本批不含收藏实现（grep 证据在案）；PA-0A-gap 待本批合入后开工。
