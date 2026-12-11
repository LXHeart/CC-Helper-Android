# PA-0A-gap 施工工单：补齐 P1-7 已定缺口——工具收藏（设计 3.3.4）

| 项 | 值 |
|---|---|
| 批次 | PA-0A-gap |
| 设计依据 | `docs/android/requirements/personal-agent-design-2026-12-10.md` 第八章 3.3.4 :1268-1272、行为纪律 3.4 :1274-1279、验收 3.6 :1291-1298、Q4 :1335；总则 :10-53、基线口径表 :54-66（行号以本工单撰写时点的设计文档为准） |
| 前置依赖 | **PA-0A 合入完成后开工**：本批在合并后的 `local_tools_page.dart` 上施工，依赖分支带入的符号（`_devExpanded` :37、`_matches` :50-58、`_toolTile` :180 等；HEAD 合并前无 `_toolTile`，撰写时 grep 实测 = 0） |
| 核对基点 | 撰写时 `git rev-parse --short HEAD` = `2f15d4fe`；收藏实现当前全仓缺失——分支与 HEAD 的 `local_tools_page.dart` grep `收藏\|favorite\|Favorite\|star` 均 = 0，`settings_store.dart` 无收藏偏好键（核对员与独立复核一致判定，撰写时在分支版上复核为 0）；Q4 已于 2026-12-10 用户拍板「本批加收藏」（设计 :1335） |

---

## 1. 目标与范围

### 1.1 目标（对应设计 3.3.4 :1268-1272，四条逐一落地）

1. **每个工具行加收藏标记（星标）**，点一下收藏、再点取消（:1270）。
2. 收藏的工具在浏览态**置顶展示在「收藏」区（日常组之上）**；收藏区为空时**不展示该区**（:1270）。
3. 收藏状态**持久化**（偏好键，新增一个键，命名实现时核对）；重启应用后收藏仍在；取消收藏即移出收藏区（:1271）。
4. 收藏**不分日常 / 开发类，两类都可收藏**；最近使用仍只收日常类，与收藏区并列、不互相干扰；搜索与分类 chip 不受收藏影响（:1272）。

### 1.2 明确不做项（越界即停，防止顺手扩范围）

1. 不做自定义排序：收藏区条目按注册表全量顺序过滤展示，不做收藏时间序、不做拖拽排序（Q4 备选列明确「自定义排序另立项」，设计 ：1335；3.5 不做项表 ：1288 同口径）。
2. 不做折叠态持久化（Q3 已拍板不持久化，:1334）：`_devExpanded`（分支 ：37）保持页面内临时态，本批不给它加任何读写。
3. 不删除 / 合并 / 修改任何工具：`local_tool_registry.dart`（34 项集合、`isDev`/`isDaily`/`dailyTools`/`devTools`/`browseTools`）**本批零改动**；不动任何工具实现文件。
4. 不动 agent 侧工具注册表（63 个，`tool_registry_impl.dart` 与各 `*_tools.dart` 一律不改）。
5. 不动备份键 / 清空槽 / journal / `ModuleKey`：收藏键是 SharedPreferences 轻偏好，不进 20 键备份信封、不在 `clearSlots`、不进 `ModuleKey`（同 `devToolsHidden` 口径，设计 ：1315）。
6. 不新增 `SettingsState` 字段、不动 `SettingsController`：本批 touches 限定三文件（核对员 workItems 指派）+ 评审预授权扩围的 `widgets/line_icons.dart`（仅新增图标键，见 §2.1 与 D2），收藏读写走页面直读直写 `settingsPrefsProvider`（与分支 `_devHidden` :40 同构）；若评审要求走 `_write` 统一通道见待定项 D3。
7. 不改 `devToolsHidden` 既有链路（键值、注释、开关行、测试断言原样保留）。
8. 不做「最近使用」改造：上限 4、仅日常类（分支 ：81）行为零变化。

---

## 2. 涉及文件清单

### 2.1 修改（lib 侧 3 个；行号为 PA-0A 合入后的预期位置）

| 文件 | 动的符号 | 不动的符号 |
|---|---|---|
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys` 加 `toolFavorites`（推荐 `'cc_helper.tool_favorites'`，见待定项 D1），插在 `devToolsHidden`（PA-0A 带入，分支 ：105，合入后落类尾）之后；注释写明「内容 = JSON 数组（工具 id 字符串）；⚠️ 仅工具目录收藏区展示态，不承载业务事实」（仿 `todoNotifyChildren` 的 ⚠️ 注释风格，HEAD store :105-108） | 全部既有键、`SettingsPrefs` 抽象、`MemorySettingsPrefs`（两符号 HEAD :127/:145；合入后随 `devToolsHidden` 块插入顺移 +3 行，符号名唯一、以合并结果为准） |
| `cc_helper_app/lib/tools/local_tools_page.dart` | ① 新增 `Set<String> get _favoriteIds`：直读 `settingsPrefsProvider` 的 `getString(SettingsPrefKeys.toolFavorites)` 并 `jsonDecode`，缺键 / 非法 JSON / 非字符串数组 → 按空集合处理、不阻塞页面（与 `_devHidden` :40 同构）；② 新增 `_toggleFavorite(String id)` 写路径（见步骤 3）；③ `_toolTile`(:180) 加行级星标（点亮 / 空心两态），三处渲染（日常 ：139 / 开发 ：145 / 搜索平铺 ：152）自动全带；④ 浏览态 `if (browsing)` 块（:136）内、「日常工具」标题(:137) 之上加「收藏」区 | `_devExpanded`(:37)、`_devHidden`(:40)、`_browsing`(:48)、`_matches`(:50-58)、最近使用上限 4(:63) 与仅日常类过滤(:81)、组头(:142/:167-168/:174)、`_devGroupHeader`(:160) |
| `cc_helper_app/lib/widgets/line_icons.dart`（预授权扩围，见 D2） | `lineIconPaths`(:33) 新增两态星形键（如 `'star'` / `'starOutline'`），只加键不动既有 55 键；⚠️ 该文件对未知名静默回退 `'info'`（`pathsFor` :260）——新键名必须与页面星标引用逐字一致，否则三处渲染全部静默画成 info 图标（测试绿但图标错，违背「不说谎」） | 既有全部图标键、`class LineIcon`(:198)、回退逻辑(:260) 与缓存机制 |

### 2.2 扩展（测试侧 1 个）

| 文件 | 扩展内容 |
|---|---|
| `cc_helper_app/test/tools/toolbox_converge_test.dart` | 续写「收藏」用例组（复用 `_pumpTools`(:56-74) 的 prefs 注入通道与 `kBaseDevToolTitles`(:40-54)）；如需写失败用例，在测试文件内新增一个 `setString` 抛错的 fake `SettingsPrefs`（继承 `MemorySettingsPrefs` 覆写） |

---

## 3. 分步清单（8 步，按依赖排序）

1. `settings_store.dart` 新增 `SettingsPrefKeys.toolFavorites`：键值 `'cc_helper.tool_favorites'`（实现时先 `grep -rn "cc_helper.tool_favorites"` 确认全仓无冲突再落名，见待定项 D1），插在 `devToolsHidden` 之后，注释按 §2.1 口径写明「仅收藏区展示态、不承载业务事实、不进备份信封 / 清空槽 / ModuleKey」。
2. `local_tools_page.dart` 新增 `_favoriteIds` 读取（getter 直读模式，见步骤 2 细则 §2.1 ①）：`jsonDecode` 失败或类型不符时按空集合处理并如实呈现「无收藏」，不判损坏、不阻塞页面（收藏为非业务数据，可由用户重新点星重建）。
3. `local_tools_page.dart` 新增 `_toggleFavorite(String id)`：读当前 `_favoriteIds` 计算切换后数组 → `await ref.read(settingsPrefsProvider.future)` → `prefs.setString(SettingsPrefKeys.toolFavorites, jsonEncode(新数组))` → 成功后 `setState` 刷新；prefs 未就绪（future 出错或 value 为 null）或 `setString` 抛错 → **不切换、星标保持原态、不假报成功**（总则「不说谎」:19 与 OV-2 口径）。
4. `local_tools_page.dart` 给 `_toolTile`(:180) 加星标：trailing 位置放两态图标按钮，图标用**本仓** `widgets/line_icons.dart` 的 `LineIcon`（该页已 import '../widgets/line_icons.dart'；不是 material_ui 包的组件）——`lineIconPaths` 全表 55 键**无任何 star / 星形 / 收藏类图标**（撰写时逐键核对），且未知名静默回退 `'info'`：故按 D2 预授权路径 (a) 先在 `lineIconPaths` 新增两态星形键（如 `'star'` / `'starOutline'`），页面引用与键名逐字一致；`onPressed` 调 `_toggleFavorite(item.id)`；星标态由 `_favoriteIds.contains(item.id)` 决定；三处渲染自动全带（满足「每个工具行加收藏标记」:1270）。
5. `local_tools_page.dart` 浏览态加「收藏」区：在 `if (browsing)` 块(:136)内、「日常工具」标题(:137)之前渲染；区标题「收藏」（设计 3.3.4 口径文案）；内容 = `registerLocalTools()` 全量 34 项中 `id ∈ _favoriteIds` 者、按注册表全量顺序过滤展示（不做时间序 / 自定义序）；`_favoriteIds` 为空时整个区不渲染；最近使用区(:118)、日常组(:137-139)、开发组(:140-145) 一律不动。
6. `toolbox_converge_test.dart` 续写「收藏」用例组，钉住 §4 全部断言（复用 `_pumpTools` 的 prefs 注入；T8 需在测试文件内新增写失败 fake；凡涉星标图标的断言，钉具体图标 key 或绘制内容，不得只查 `LineIcon` 类型——未知名会静默回退 `info`）。
7. 回归（流程统一串行执行）：`flutter analyze` 干净；`flutter test test/tools/` 四文件全过——既有分组 / 设置 / 开关用例不红（本批不动它们的断言）。
8. 口径重算（§6）+ grep 自检：`grep -rn "tool_favorites" cc_helper_app/lib/storage cc_helper_app/lib/core_logic` 应为 0 行（轻偏好不进存储口径）；`grep -c "browseTools" cc_helper_app/lib/tools/local_tools_page.dart` 仍为 0。

---

## 4. 测试计划（每步 ↔ 测试文件 ↔ 断言要点）

> 纪律：不许出现没有有效断言的测试。全部用例落在 `test/tools/toolbox_converge_test.dart`，每个断言到具体值（可见性、位置、键内容），不写「不抛错即过」的空断言。

| 用例 | 对应步骤 | 断言要点 |
|---|---|---|
| T1 空收藏不展示区 | 2、5 | 默认 `MemorySettingsPrefs()`（无收藏键）→ `find.text('收藏')` `findsNothing`——钉 :1270「收藏区为空时不展示」 |
| T2 预置键重启仍在 + 置顶 | 2、5 | `MemorySettingsPrefs({SettingsPrefKeys.toolFavorites: '["jsonfmt"]'})` 预置（`jsonfmt` 为「JSON 格式化」工具 id，实现时以 `local_tool_registry.dart` 实际 id 核对）→ 重 pump（模拟重启）→ `find.text('收藏')` `findsOneWidget`、`find.text('JSON 格式化')` `findsOneWidget`；位置断言：收藏区标题顶部 `tester.getTopLeft(...).dy` < 「日常工具」(:137) 顶部 `.dy`——钉 :1270「置顶展示在日常组之上」与 ：1271「重启后仍在」 |
| T3 点星收藏并落盘 | 3、4 | 初始无收藏 → tap 任一工具行星标 → `find.text('收藏')` 由无到有 `findsOneWidget` 且区内含该工具标题 → `prefs.getString(SettingsPrefKeys.toolFavorites)` 解码后含该工具 id（落盘断言） |
| T4 再点取消即移出 | 3 | T3 后再 tap 同一行星标 → `find.text('收藏')` `findsNothing`（区随空消失）且键内容解码后不含该 id |
| T5 开发类可收藏 | 4、5 | tap 组头「开发文本 · 15 项」展开开发组（复用既有测试 ：145 的通道）→ tap 开发类工具星标 → 回浏览态：`find.text('收藏')` `findsOneWidget` 且区内含该开发类工具——钉 :1272「两类都可收藏」 |
| T6 搜索与分类 chip 不受收藏影响 | 5 | 预置收藏后 `enterText(find.byType(TextField), 'JSON')` → `find.text('收藏')` `findsNothing`（搜索态无收藏区）且 `find.text('JSON 格式化')` `findsOneWidget`（结果集不变）；tap 任一分类 chip 后同断言——钉 :1272 与纪律 2 |
| T7 最近使用与收藏区并列互不干扰 | 5 | 搜索态打开「JSON 格式化」（开发类）后返回浏览态 → 最近使用区不含该开发类工具（分支 ：81 过滤未回归）而收藏区仍含它——钉 :1272「最近使用仍只收日常类、与收藏区并列」 |
| T8 写失败不假报 | 3 | 注入 `setString` 抛错的 fake `SettingsPrefs`（测试文件内新增，继承 `MemorySettingsPrefs` 覆写 `setString`）→ tap 星标 → 星标未切换（仍空心态）、`find.text('收藏')` 仍 `findsNothing`——钉 OV-2「失败不假报成功」。⚠️ 星标两态断言钉具体图标 key（如 `LineIcon('star')` / `LineIcon('starOutline')` 的 key 差异或绘制内容），**不能只查 `LineIcon` 类型**：`pathsFor`（line_icons.dart:260）对未知名静默回退 `'info'`，只查类型会把画错图标当通过 |

回归兜底：既有四组用例（分组纯函数 ：96-109、`browseTools` :123-126、浏览态分组 ：133-159、设置隐藏 ：163-175、控制器读写 ：194-200、开关行 ：226-232）保持全绿，即「收藏改造不影响既有分组与隐藏行为」的结构性证明。

---

## 5. 行为与边界纪律对照清单（评审员逐条核对）

设计 3.4（:1274-1279）四条 + 3.3.4 专属三条，逐条给核对方法：

| # | 纪律 | 核对方法 |
|---|---|---|
| 1 | **零删除、零逻辑改动**：只动目录层，不动工具实现与 agent 注册表 | 净改动 ⊆ §2 文件清单（三文件 + 预授权的 `line_icons.dart`，后者只新增图标键）；`local_tool_registry.dart` 零 diff；`test/tools/toolbox_converge_test.dart` 既有 ：96-109 计数组仍绿（34 / id 唯一 / 19 / 15） |
| 2 | **搜索不受折叠与隐藏影响**（本批扩展：也不受收藏影响） | 页面 `_matches`(:50-58) 平铺全量未动；grep `browseTools` 仍 0；T6 通过 |
| 3 | **最近使用只收日常类** | 过滤 `(!browsing \|\| item.category.isDaily)`（分支 ：81）原样保留；T7 通过（收藏区可含开发类、最近使用仍只日常类，两区并列） |
| 4 | **开关失败不假报**（OV-2；本批扩展到收藏写路径） | `_toggleFavorite` 写失败（prefs 未就绪 / `setString` 抛错）不切星标、不假报；T8 通过；本批不改 `setDevToolsHidden` 既有 `_write` 通道 |
| 5 | **收藏区为空不展示**（3.3.4 :1270） | T1 通过；区渲染挂在 `_favoriteIds.isNotEmpty` 条件上 |
| 6 | **收藏持久化、重启仍在、取消即移出**（3.3.4 :1271） | T2（预置键重 pump）+ T3/T4（键内容随动）通过；人工：真机收藏 → 杀进程重启 → 收藏仍在 |
| 7 | **折叠态不持久化（Q3）** | `_devExpanded`(:37) 无任何持久化读写；grep `_devExpanded` 不得出现 prefs 读写调用 |

---

## 6. 口径变化（含计算过程；预期全部不变）

| 口径 | 施工前 | 施工后预期 | 计算过程（重算方法同总则 ：37-42 与 PA-0A §6，撰写时已实算过一轮） |
|---|---|---|---|
| Agent 工具 | 63 | 63 | specs() 逐文件：alarm 1（`alarm_tools.dart:225`）/ expiry 11 / habit 9 / kit 8 / ledger 6 / notes 5 / schedule 5 / sleep 5 / todo 7（`todo_tools.dart:114-122`）/ weight 6；本批零 agent 侧改动 |
| 本地离线工具 | 34（日常 19 / 开发 15） | 34（日常 19 / 开发 15） | 基础 20（`local_tool_registry.dart` `id: '` 计数）+ 扩展 14（`extra_tool_descriptors.dart` `categoryKey` calc 3 / finance 1 / life 7 / dev 3）；收藏只过滤展示、不改集合 |
| 备份键 | 20 | 20 | `coreExportPayload()` 11 键（`core_logic/core/core.dart:1264-1279`）+ `exportBackup()` 追加 9 键（`storage_service.dart:3045-3068`）；`tool_favorites` 键**不进**（轻偏好，同 `devToolsHidden` 口径 ：1315） |
| 清空槽 | 12 | 12 | `clearSlots`（`storage_service.dart:154-167`）不加槽 |
| Journal | v6 | v6 | `kClearJournalVersion = 6`（`storage_service.dart:174`）不递版本 |
| ModuleKey | 8 | 8 | `backup.dart:55-77` 8 值不加 |

> 批次顺序免责：本批按 README §4 批次表（`docs/development/personal-agent-2026-12-10/README.md`:88）排在 PA-0A 之后、PA-0B 之前施工，上表「施工前」值在该时点成立（且本批各口径增量均为 +0）；若批次顺序调整致有其他批次先行合入，「施工前」一律以开工时 `tools/census.mjs` 实测为准、预期改记「本批增量 +0」，不照抄本表数字。本批不动 agent 侧注册表与本地 34 项集合（§1.2 不做项 3/4），两套计数均只受其他批次影响、本批零增量。

自检：`grep -rn "tool_favorites" cc_helper_app/lib/storage cc_helper_app/lib/core_logic` = 0 行（步骤 8；撰写时对 `devToolsHidden` 同口径实测为 0）。

---

## 7. 验收对照（设计 3.6 :1291-1298 中收藏相关条目 + 回归条目）

| 设计验收条目 | 映射 |
|---|---|
| 收藏星标点一下进收藏区置顶展示，再点移出 | 测试 T3 / T4；置顶位置由 T2 的 `.dy` 比较断言钉住 |
| 收藏区为空时不展示 | 测试 T1 |
| 重启应用后收藏仍在 | 测试 T2（预置键重 pump 模拟重启）+ 人工：真机收藏一工具 → 强杀进程重启 → 收藏区仍在 |
| （回归）总数仍为 34 项、id 唯一 | 既有 ：96-109 用例不红（本批不动） |
| （回归）`flutter analyze` 干净；全量测试通过（东八区；除 4 个已知时区失败外全过） | 步骤 7，流程统一执行 |
| （回归）深色与最大字号下无溢出 | 人工检查新增面：「收藏」区标题与条目、带星标的工具行（`_toolTile` :180）、最近使用区原样 |
| （回归）开发类工具用过后不出现在「最近使用」区 | 测试 T7 |

---

## 8. 风险与待定项

### 8.1 待定项（附推荐默认值，可按默认先行）

1. **D1 收藏偏好键命名**：设计 :1271 写「命名实现时核对」。推荐 `SettingsPrefKeys.toolFavorites = 'cc_helper.tool_favorites'`（沿用全仓 `cc_helper.*` 小写下划线风格）；实现时 grep 确认无冲突，冲突则另择名并同步测试断言。
2. **D2 星标图标（已按评审预授权路径 (a)，不再是悬空待定）**：本仓 `widgets/line_icons.dart` 的 `LineIcon`（class :198）图标表 `lineIconPaths`（:33）全表 55 键**无 star / 星形 / 收藏类图标**（撰写时逐键核对），且 `pathsFor`（:260）对未知名静默回退 `'info'`——直接写 `LineIcon('star')` 不报错、测试可能绿，但三处渲染全部画成 info 图标，违背设计 3.3.4「星标」且违反总则「不说谎」。两个显式备选：**(a) 预授权执行**——在 `lineIconPaths` 新增两态星形键（如 `'star'` / `'starOutline'`），touches 相应扩为四文件（`line_icons.dart` 已登记 §2.1，只加键不动既有键与回退逻辑），页面与测试的 key 引用逐字一致；**(b) 备选**——不动图标文件，用现有图标组合表达两态，须在交付说明里写明与设计 3.3.4「星标」视觉的偏差供评审确认。推荐并预授权 (a)。
3. **D3 收藏写通道**：核对员指派 touches 仅三文件（另含评审预授权扩围的 `line_icons.dart`，见 D2），本批收藏读写走页面直读直写 `settingsPrefsProvider`（与分支 `_devHidden` :40 同构），**不新增 `SettingsState` 字段、不动 `SettingsController`**——与 `devToolsHidden` 的 `setDevToolsHidden`（走 `_write` 统一通道，分支 ：385-390）不同通道。若评审要求收藏也走 `_write` 统一通道（与 3.3.3 同口径），需扩 touches 至 `settings_controller.dart`（新增 `setToolFavorites`）——需用户 / 流程裁决；推荐默认：按现范围页面直写（收藏是页面态轻偏好，无需 busy / actionError 联动）。

### 8.2 实现口径风险（不需裁决，施工时按此执行）

1. **非法 JSON 收藏值**：按空收藏如实呈现、不判损坏、不阻塞页面（非业务数据，可由用户重新点星重建）；与总则「损坏留副本」:21 不冲突——该条针对信封 / 业务数据，收藏键属轻偏好降级口径（同 `_devHidden` 未设置按显示的处理思路）。
2. **收藏区内排序**：按 `registerLocalTools()` 全量顺序过滤展示；不做收藏时间序 / 拖拽排序（§1.2 不做项 1）。
3. **`jsonfmt` id 依赖**：测试用例 T2/T5/T7 以「JSON 格式化」为开发类代表工具；其 id 以 `local_tool_registry.dart` 实际值为准（核对员与复核均列「开发 12：jsonfmt 至 charcount」，施工时打开注册表核对后落测试常量）。
4. **前置顺序**：PA-0A 未合入前本批不得开工（`_toolTile` :180 等符号在 HEAD 不存在，撰写时 grep 实测 = 0）；两批连续改动同一文件 `local_tools_page.dart`，gap 批次以 PA-0A 合入后的版本为基。
