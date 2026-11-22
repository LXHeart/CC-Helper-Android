# 批 4 交付 · 深色三档 + D-B3-05（client-theme-b4 · 2026-11-23）

> 派发：[DISPATCH-brief.md](DISPATCH-brief.md)（主理人 · client-theme-b4）；
> 走查清单：[../../testing/cycles/2026-11-23-batch4/README.md](../../testing/cycles/2026-11-23-batch4/README.md)（主理人写，本席不改）。
> 输入基线：代码态 `3a0050c`（L2 补验收口，工作区干净）+ 本席未提交 diff（§六）。
> 恢复入口：docs/android/WORKING-CONTEXT.md。

## 一、交付范围与结论

| # | 简报项 | 状态 | 证据 |
| --- | --- | --- | --- |
| 1 | 三档状态机完整落地（默认 system / 持久化 / 冷启动注入 / 即时切换 / 跟随档实时） | **DONE** | §二、§三；`test/theme/theme_mode_test.dart`（10 例全绿） |
| 2 | 设置页「显示」组「主题」行接入（值联动 + 一致性） | **DONE** | `settings_page.dart:604-668`；`test/settings/settings_theme_row_test.dart` 用例 1 |
| 3 | D-B3-05 修复（成功提示挂到**触发操作的那一行**） | **DONE** | `settings_page.dart` 就地反馈锚点机制；回归用例 2（远组操作） |
| 4 | AppBar 吞点 · 滚动安全边距评估（只评估） | **DONE（结论：不落）** | §七 |
| 5 | 脚本核验（令牌 71×2 / 裸色扫描） | **DONE（全绿）** | §五 |
| 6 | 全套 analyze + test | **部分 DONE** | analyze **0**；test **246 = 243 绿 + 3 例预存红（非本席引入，见 §六）** |
| 附 | design-spec §7.3.3 暗色要点 · 本席文件域内逐项核 | **DONE（修 1 项 + 报 2 项）** | §八 |

## 二、改动清单（精确到文件）

| 文件 | 改动 | 依据 |
| --- | --- | --- |
| `cc_helper_app/lib/theme/theme_preferences.dart`（**新增**） | 主题档位**轻偏好独立键**（`cc_helper.theme_mode`）+ 读写口（`ThemePrefs` / `MemoryThemePrefs` / `SharedThemePrefs`）+ `themePrefsProvider` + `bootstrapTheme()`（冷启动装载，超时 2s，失败降级默认档不阻断启动） | C-4；aux-ui §2.1（默认跟随系统）；AUX-AC-18（重启保持） |
| `cc_helper_app/lib/theme/app_theme.dart` | 加 `AppThemeMode.fromName(String?)`（脏值回落跟随系统，不猜不抛）；文件头注释改口径 | C-4 |
| `cc_helper_app/lib/app.dart` | `AppThemeModeNotifier` 升级：默认 **system**、构造注入 `initialMode`、`setMode` 即时改状态 + 落偏好（写失败不回滚界面、不假报失败）；`MaterialApp.themeMode` 接线注释补 effective 口径 | 简报 §一.1；AUX-AC-15/16/17 |
| `cc_helper_app/lib/main.dart` | `_loadPreferences()` 占位 → `bootstrapTheme()`；**根层** override 注入偏好实例 + 初始档位（首帧即按所选档渲染，不闪白） | 简报 §一.1（冷启动防闪烁）；D-B3-03 坑（覆盖放根层） |
| `cc_helper_app/lib/settings/settings_page.dart` | **D-B3-05**：`_actionError/_actionNote/_dataError/_dataNote` 四套字段 → 单一「反馈锚点 + 文本 + 危险色」；组构建器传入**行锚点**（`组 id.行 id`），反馈渲染在**触发操作的那一行下方**（同组同视口）；主题行提示同路径修；通知/权限/清空各行锚点化；**开关关态令牌修正**（§八） | 简报 §一.3；design-spec §3.4 / §7.3.3 |
| `cc_helper_app/test/theme/theme_mode_test.dart`（**新增**） | 三档状态机全转移单测 7 例 + 界面渲染 3 例（跟随档实时 / 手动档即时 / 冷启动首帧） | 简报 §一.6 |
| `cc_helper_app/test/settings/settings_theme_row_test.dart`（**新增**） | 主题行 widget 用例（值联动 + 选中即生效关闭 + 档位落偏好 + 提示同组）+ **D-B3-05 回归**（远组操作 → 提示在操作行下方且视口内可见） | 简报 §一.3/§一.6 |

**未碰（本席禁区）**：`lib/storage/`、`lib/agent/`、`lib/ai/`、`lib/chat/`、`lib/data_center/`、`lib/core_logic/`、`lib/settings/` 内他人文件（`settings_store.dart` / `settings_controller.dart` / `settings_models.dart` / `settings_widgets.dart` / `key_store.dart` / `data_ops.dart` / `notification_permission.dart` 一律未改）。

## 三、三档状态机口径（实现即口径）

| 口径 | 实现落点 | 验收 |
| --- | --- | --- |
| **默认档 = 跟随系统** | `AppThemeModeNotifier.build()` → `initialMode`（未注入时 = `system`）；`AppThemeMode.fromName(null/脏值)` → `system` | AUX-AC-15 |
| **即时切换**（不重启、不丢状态） | `setMode` **先** `state = mode`（同步）→ `MaterialApp` 立刻按新档重绘；落盘在之后，**写失败不回滚已生效界面** | AUX-AC-16 |
| **重启保持** | 档位落**轻偏好独立键**（不进主信封）→ 冷启动 `bootstrapTheme()` 读回 → **根层** `appThemeModeProvider.overrideWith(() => AppThemeModeNotifier(initialMode: …))` 注入 → 首帧即正确（**不闪白**） | AUX-AC-18 |
| **跟随档实时响应系统深浅** | 跟随档映射 Flutter 内建 `ThemeMode.system` → `MaterialApp` 依 `platformBrightness` **实时**解析 effective 并重绘（系统切深浅 → 应用同步跟随，档位不变） | AUX-AC-17 |
| **UI 永远按 effective 渲染** | `themeMode ↔ ThemeMode` 三值一一对应（C-4 已定映射）；`effectiveThemeMode(mode, platformBrightness)` 保留为可测解析函数 | C-4 |
| **不动系统设置 / 不承诺覆盖系统强制态** | 应用内三档是唯一切换途径；`forceDarkAllowed="false"`（清单 `android/app/src/main/AndroidManifest.xml` 已在，批 4 **核验通过，无回退**） | aux-ui §2.1 / AF-9 |

> **为什么用 `ThemeMode.system` 而不是自己算 effective 再写死**：Flutter 内建 `ThemeMode.system` 的 effective 解析**由 `MediaQuery` 驱动**，系统深浅切换时即时重绘（= AUX-AC-17 的「实时」）；自己缓存 `platformBrightness` 需要额外订阅且易与系统状态漂移。三档 ↔ `ThemeMode` 一一对应也是 C-4 的原始约定。

## 四、测试结果（**实际执行**，非估计）

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 静态 | `flutter analyze`（工程根） | **0 issue** |
| 令牌 | `dart run tool/check_tokens.dart` | ✅ 源文档浅色 71 / 深色 71；工程侧浅色 71 / 深色 71；**71×2 = 142 项逐名逐值一致**（暗色 71 值对 design-tokens 附录 B.2） |
| 裸色 | `dart run tool/scan_bare_colors.dart` | ✅ **0 违规**（`lib/` 内无令牌表外十六进制色值；含本批新代码） |
| 测试 | `flutter test`（全量） | **246 例 = 243 绿 + 3 例预存红**（预存红与本席无关，见 §六） |
| 本席新增 | `flutter test test/theme/theme_mode_test.dart` | **10/10 绿** |
| 本席新增 | `flutter test test/settings/settings_theme_row_test.dart` | **2/2 绿** |
| 构建 | `flutter build apk --debug`（工程根） | **✅ 构建成功**（Gradle 17.8s，缓存热）；产物 `cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk`（248,840,476 B · 2026-11-23 01:25）<br>SHA-1 `8a9ee165a2835da0672e2d86f585e735de572d29` / SHA-256 `4f0f6ce4594336a8bc9c71f25996330375916872fce57b87edc1ae9668cf9b28` |

**本席新增用例逐条（断言内容）**

- 三档状态机（单测）：默认档=跟随系统；三档↔`ThemeMode` 一一对应；`setMode` 即时切换；`setMode` 落独立键（断言键名与「不进主信封」）；重启保持（写偏好 → 新容器按偏好初值 → 仍是手动档）；`bootstrapTheme` 读偏好 / 脏值回落 / 空值回落；跟随档 effective 映射（跟随档随系统、手动档不随系统）。
- 三档状态机（界面）：**跟随档 + 系统深色 → 界面深色；系统转浅 → 即时转浅**（`platformBrightnessTestValue` 真实驱动 `MediaQuery`）；**手动深色即时生效**，系统转深色不影响手动档，手动浅色即时回浅；**冷启动首帧即深色**（只 pump 一帧 → 证不闪白）。
- 主题行 widget：主题行值 = 当前档（默认「跟随系统」）；点开三档单选 → 选「深色」→ **对话框关闭**（选中即生效）→ 状态机 = 深色 → 偏好键 = `dark` → 值行回显「深色」→ 提示**贴在主题行所在组**。
- D-B3-05 回归：常规视口（900×800）下操作**远组**（瘦了么组「显示单位」→ 斤）→ 提示 ①存在 ②落在**操作行所在组**（比 Element，不比 Widget：反馈插入会让该组重建）③在**操作行下方** ④**在视口内可见**（不滚动）。

## 五、⚠️ 基线预存红 3 例（如实登记，**本席未修**）

`flutter test` 全量当前 **243 绿 / 3 红**。三例**在 pristine 基线（`3a0050c`，把我的 diff 全部 stash 掉）上同样红**，与本席改动无关：

| 失败用例 | 现象 | 根因（已定位） |
| --- | --- | --- |
| `test/core_logic/l1_mirror_test.dart`「静音件照常置位去重位…」 | `alerted` 期望 `T7`，实际 `3\|T7` | **夹具写死日历日期**：物品 `prod=2026-11-20` + 保质期 6 天 → 到期 `2026-11-26`；剩余天数落在 4~7 时才只有 `T7` 一位，**今天（2026-11-23）剩 3 天 → 多一位 `3`** |
| `test/l1_golden/alerts_golden_test.dart`「alerts 金样本逐值一致」 | 同上：`$.alerted[0]` 不一致 + `$.changed` 期望 false 实际 true | 同一夹具日期 → 同因 |
| `test/chat/tool_flow_test.dart`「规则接管已落库 → 重试只落一条（TOOL-AC-21）」 | 期望 1 条账目，实际 2 条 | **夹具写死日历日期**：规则兜底按「今天」记账，LLM 重试那笔写死 `date: 2026-11-22`；**今天已是 2026-11-23** → 两笔日期不同 → 双写消解未命中 |

- **复现与验证方法**（可复核）：`git stash push -u`（把我的 diff 全部收起）→ 跑上述三个文件 → 同样红 → `git stash pop`（已核对我的 7 个文件逐一还原一致）。
- **归属**：三处都在 `lib/core_logic/alerts` / `lib/agent` / `lib/chat` 及其镜像测试域 —— **本席禁区**（简报 §二：存储层另裁），且与并行中的 D-B3-01 存储层裁定同域 → **不自修、不抢写**。
- **建议修法（交主理人派发）**：把三处夹具的「今天」改成**按运行日推算**（如 `prod = today − 2 天` + 保质期 6 天 → 剩余 4 天 → 仍只置 `T7`；`tool_flow_test` 的 LLM 那笔 `date` 改为与规则兜底同源的当天），而不是继续写死 `2026-11-22` 这类日历常量。**在修好前，批 4 的「全套全绿」口径应按「243 绿 + 3 预存红（已归因，待他席修）」记录，不改写为通过。**

## 六、⚠️ 交主理人裁定的旁证（**未改代码**）

1. **基线红不是本席引入**（见 §五）——建议单独派一条「日历依赖夹具」修复。
2. **对话框面底仍是 seed 派生色（非令牌）**：`buildTheme` 用 `ColorScheme.fromSeed(...).copyWith(surface: …)`，但 `surfaceContainerHigh` 等**未覆盖** → `AlertDialog` 实际底色 = seed 派生值（实测浅色 `#F2E5EA`、深色 `#2F282C`，均带紫调），而 design-spec §7.3.3「强确认对话框」要求面底 `--surface` + 1dp `--line` 描边。修法是在 `buildTheme` 补 `dialogTheme`（面底 `--surface` + 取消表面染色 + 描边/圆角按 §2.5）。**属全局视觉口径变更（影响全部对话框、两套主题）→ 交主理人裁定是否本批落**；本席**未改**（避免在无设备目视的情况下动全局视觉）。
3. **§2.5 对话框规格整体未对齐**（标题 17dp/700、内边距 16dp、危险按钮 50dp 等）：现状走 `AlertDialog` 默认主题。属文案/视觉轮（批 7 或设计轮）范围，**本席未碰**。

## 七、裁定项 #9 评估结论：**AppBar 吞点 · 是否加 `Scrollable.ensureVisible` 滚动安全边距 → 建议「不落」**

| 依据 | 事实 |
| --- | --- |
| ① **工程内没有任何 `ensureVisible` 调用** | `grep -rn "ensureVisible" lib/ test/` → **0 命中**。边距无处可加；除非新增「操作后自动滚动」，而自动滚动与 D-B3-05 的目标（「提示就地可见、**不滚动**」）相反，还会扰动用户滚动位置（批 3 走查记录「不自动清除、不滚动至可见」也是这个口径） |
| ② **设置页 AppBar 不是悬浮条带** | material_ui 1.11.1 `AppBar.floating` **默认 false**，且 `settings_page.dart:86` 未设 `floating` → `Scaffold` 把 body 排在 AppBar **之下**，列表内容**不进入** AppBar 条带 → 「行顶部在条带下点不到」的窄区在**当前实现下不成立** |
| ③ 批 3 观察更可能是**自动化产物** | 记录的现象是「自动化坐标点击需点行下半部」，即按 a11y 节点边界换算坐标、与状态栏 + AppBar 实际占位不一致 → **真机手指点击的前提不成立**（无半透明条带遮挡） |

- **结论**：本批**不改**（不改代码）。批 4 的 D-B3-05 修复已让「操作后提示」贴着操作行，进一步降低对滚动补偿的依赖。
- **若主理人在真机复现**（用户手指确实点在 AppBar 底缘点不到行）：对症修法是**列表顶部内边距**（`ListView` padding top）或把行热区做高（现 min-height 48dp 已达标），**不是** `ensureVisible` 边距；建议并入批 7/批 8 或真机复现后专项定。
- **建议走查顺手确认一次**：设置页滚到底再回顶，用手指点**最上几行**的标题（不是坐标点击）→ 若手指可正常点中，即可关闭该 P3 观察项。

## 八、design-spec §7.3.3 暗色要点 · 本席文件域内逐项核

| 组件 | 结论 | 处置 |
| --- | --- | --- |
| **开关（设置页 4 个）** | **不符**：旧值关态 = 轨道 `track-bg` + 滑块 `surface`，**暗色下两色几乎同色**（实测 `#2A2624` vs `#262220`，对比 ≈ 1.03:1 → 滑块几乎看不见）；规范要求关态 = 轨道 `--surface-sunken` + 1dp `--line` 描边 + 滑块 `--text-2` | **已修**（`settings_page.dart:978-999`）：关态改 `surface-sunken` / `line` / `text-2`；选中态维持 `primary` + `chart-text`(#FFFFFF，V22 豁免)。⚠️ **浅色关态外观随之变化**（浅色规范 §3.2 只钉了「选中态轨道 = `--primary`」，关态自绘细节本就「待选型」）→ 请走查复验 |
| **强确认对话框危险按钮** | **相符**：描边式（字 `--danger` + 1dp `--line-danger` + 底 `--surface`），未改成红实底 | — |
| **深底白字** | **相符**：`chart-text` = `#FFFFFF`（两套令牌同值），开关选中滑块 / `onPrimary` 走它 | — |
| **对话框面底 / 描边** | **不符**（面底 = seed 派生 `surfaceContainerHigh`，非 `--surface`；无 `--line` 描边） | **未改** → §六.2 交裁定 |
| 横幅 / 确认卡 / chips / 胶囊 / 禁用态 / 角标 / Toast / 结果卡片 / 骨架条 | **不在本席文件域**（`lib/chat/`、`lib/data_center/`） | 交走查清单第 5 项逐项目验 |
| `forceDarkAllowed` | **已核验**：`AndroidManifest.xml` 的 `android:forceDarkAllowed="false"` 在位（批 0 基线），本批未动 | 防回归看清单第 8 项 |

## 九、移交主理人走查的清单建议（对主理人已写的 `testing/cycles/2026-11-23-batch4/README.md`）

- **第 5 项（§7.3.3 逐项）**：增补「**通知组 4 个开关的关态**」——本批改了关态令牌，**亮/暗两套都要看**（浅色关态外观随之变化）。
- **第 7 项（D-B3-05 验证）**：建议**同看两条路径** —— ①「瘦了么组 显示单位 切斤」（本批回归用例同路径）②「显示组 主题 切换」；另建议顺带看**数据组「清空账目」**的提示（锚点机制一并改了，各清空行的提示现在贴在该行下方，不再落组末尾）。
- **第 4 项（重启保持）**：建议用**冷启动瞬间**的目视/录屏确认「不闪白」——自动化只能证「首帧渲染正确」，目视才能证「没有白闪一帧」。
- **第 3 项（跟随档实时）**：`adb shell cmd uimode night yes/no` 已写在清单；建议**应用不重启**、分别看对话/设置/数据中心三视图。
- **新增建议项 A**：**「隐私与关于」组整组**与**「显示单位 = 公斤」初始值**两张补拍（批 3 L2 缺口，主理人清单 0b 已列，本席无新增）。
- **新增建议项 B**：**深色下强确认对话框**的面底/描边观感（§六.2 待裁定的视觉点），便于主理人一并裁定是否本批落 `dialogTheme`。

## 十、未尽事项 / 风险（如实登记）

1. **全套 test 未全绿**：243 绿 / **3 预存红**（日历依赖夹具，非本席引入；§五 已给复现与修法建议）→ 需他席修，**本席不自修**（禁区）。
2. **未做设备走查**：本席不动 AVD（简报 §二）→ AUX-AC-15~18 的**设备侧**判定与 §7.3.3 目验由主理人执行；本席只提供单测/widget 层证据。
3. **对话框面底未对齐令牌**（§六.2）→ 待主理人裁定是否本批落。
4. **浅色开关关态外观变化**（§八）→ 走查第 8 项「浅色全界面无回归抽查」需覆盖通知组开关。
5. **`lib/settings/` 内他人文件未动**（`settings_store.dart` / `settings_controller.dart` / `settings_widgets.dart` 等）→ 主题偏好另起 `lib/theme/theme_preferences.dart`（独立键、进程内替身），**未复用** `SettingsPrefs`，避免与批 3 的共享文件抢写；两处偏好最终都落 `shared_preferences`（同一实例）。
6. **未提交**：本席改动均在工作区（未 commit、未 push）→ 提交由主理人/唯一提交负责人按项目约定执行。
