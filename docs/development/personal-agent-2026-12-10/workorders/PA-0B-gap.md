# 工单 PA-0B-gap：补齐 P1-6 已定缺口（Q1 方案 A 提示 / Q2 标签上限设置项 / Q5 改名强确认）

- 批次：**PA-0B-gap**（施工批次，README §6.2 固定流程）
- 前置：**PA-0B**（合并 `p1-6-notes-search`）已落地——本单引用的分支侧行号在 PA-0B 合入后即为工作区现状（`notes_commands.dart` / `notes_tools.dart` / `note_editor_view.dart` / `note_editor_page_test.dart` main 侧零改动，行号精确；其余合并文件行号可能漂移）
- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第七章（2.3.2 标签、2.3.3 附件摘要、2.6 已知缺口、2.10 开放问题 Q1 / Q2 / Q5 拍板行）+「总则」
- 落地后口径：**不变（工具 64 / 备份键 20 / 清空槽 12 / journal v6 / `ModuleKey` 8）**——三项缺口都不加键 / 加槽 / 加工具，见第 6 节
- 行号说明：本单所有「路径:行号」均为写单方 2026-12-11 实际打开核对（未合入的分支侧用 `git show origin/p1-6-notes-search:<路径>`，已入 main 的 main 侧读当前工作区）。**施工一律以符号名 / 用例名定位**，行号仅供起步查找；合并文件（`envelope.dart` / `storage_service.dart` / `dc_writes.dart` / `data_center_controller.dart` / `module_detail_page.dart` / `module_form_page.dart` / `module_list_page.dart`）的行号在 PA-0B 解冲突后会漂移。
- 范围说明：核对员给的涉及文件清单未含 `data_repositories.dart` / `persisted_data.dart` / `chat_controller.dart`；本单把它们列入，因为**对话链（agent 工具）与界面链必须读同一个上限值**（设计 2.3.4、2.4「同一口径」）——不加这条注入链，设置只对界面生效、对话侧仍按 3 校验，两链口径分裂。详见 1.3 与第 8 节第 7 条。

---

## 1. 目标与范围

### 1.1 目标（一句话）

补齐 P1-6 的三个已拍板缺口：**Q1 方案 A**——读侧截断附件摘要时记一条脏数据提示（截断行为本身不变）；**Q2**——每条笔记标签上限做成设置项（默认 3，用户在设置里自选），写侧校验与全部错误文案改读设置值，**读侧归一化同步放开个数截断**（否则「设 5 存 5、一刷新就被读侧截回 3」是静默数据丢失——评审意见 gap-P1）；**Q5**——管理标签页「改名」在执行前加强确认弹框（与删除同级）。

### 1.2 做什么

1. Q1：`envelope.dart` 增超长检测纯函数，`storage_service.dart` 读侧截断时经 `storageTrace` 记「附件摘要超长已截断」。
2. Q2：设置模型 / 键 / 控制器 / 设置页四层新增「每条笔记标签上限」偏好；命令层 `add` / `update`（经 `_validateNote`）与 `_validateTags` 上限参数化；**读侧 `normalizeNoteTags` 放开个数截断**（保留逐条合法性校验与去重，存 5 个重载仍 5 个）；工具层经 `ToolServices` 注入、界面层从设置读取；三处写死「最多 3 个标签」的文案动态化，工具 description 同步为「默认 3 个，可在设置里调高」。
3. Q5：`module_list_page.dart` 改名 action 在 `renameTag` 前插 `showStrongConfirm`（带范围文案与 `confirmButtonKey`）。
4. 测试补齐与回归、口径复点（不变）。

### 1.3 明确不做项（越界即停，防止顺手扩范围）

- **不做 Q3**：`notes.attachSummary` 重复追加**不去重**（2026-12-10 已拍板；追加即接续，与正文 `append` 同口径）。不动 `appendAttachmentSummary` 的接续逻辑。
- **不做 Q4**：标签**暂不参与**今日简报 / 每周摘要（已拍板）。不触碰 `cc_helper_app/lib/agent/briefing.dart`。
- **不改读写口径本身**：写侧仍整次拒绝、读侧逐条合法性仍是丢弃 / 截断——Q1 只补「记录」，不把读侧改成拒绝（方案 B 已被拍板否决）。Q2 放开的仅是读侧**个数**截断（上限已改为用户自选，固定按 3 截会销毁合法数据），逐条合法性与去重原样保留。
- **不放宽出网**：不动 `cc_helper_app/lib/agent/outbound_guard.dart`；`notes.attachSummary` 仍是写类（`isWrite: true`、回填仍由 OutboundGuard 最小化）。
- **不动标签名与摘要上限**：`kNoteTagMaxCodePoints = 10`、`kNoteAttachmentSummaryMaxCodePoints = 2000` 保持不变；本批只把**每条标签个数上限**做成设置项。
- **不做标签注册表 / 层级 / 颜色 / 标签 agent 工具 / 检索分词拼音模糊匹配**（2.5 原文）。
- **上限偏好不进业务信封、不进备份**：存轻偏好键（`SharedPreferences` 层，模式同 `scheduleGrouping` / `themeMode`）；不加备份键（20 不变）、不加清空槽（12 不变）、不动主信封 `schemaVersion`。换机 / 重装后上限回默认 3——设置行文案**不承诺迁移**（如实口径，见 2.5）。
- **不删测试、不放宽断言、不加 skip**（统一纪律）；现网「最多 3 个」相关既有用例（`notes_tag_filter_test.dart:181`、`notes_tags_test.dart:80`）在默认值下语义不变，不许改数字凑新值。
- 除本单清单文件外不改任何文件；确需动清单外文件先停下说明。

---

## 2. 涉及文件清单（全部为修改，无新增 lib 文件）

### 2.1 lib 侧 14 个

| 文件 | 缺口 | 改什么（符号名） |
|---|---|---|
| `cc_helper_app/lib/storage/envelope.dart` | Q1+Q2 | 增 `bool noteAttachmentSummaryExceedsLimit(Object? raw)`（Q1，放 `normalizeNoteAttachmentSummary` 旁）；**`normalizeNoteTags`（分支 :365-379）删去个数截断**：去掉 :376 `if (out.length >= kNoteMaxTags) break;`，保留逐条合法性校验（非字符串 / 空白 / 超 10 码点 / 含换行丢弃）与去重，doc 注释同步（Q2 读侧；`noteFromMap` :500 与 `NotesStore._normNote` 读链随之不再把超上限存量截回 3）；`kNoteMaxTags` 注释改「默认值；运行时上限以设置项为准」（Q2） |
| `cc_helper_app/lib/storage/storage_service.dart` | Q1 | `NotesStore._normNote` 在调 normalize 前判超长，true → `storageTrace('notes', '附件摘要超长已截断（id=…，截到 2000 码点）')` |
| `cc_helper_app/lib/settings/settings_models.dart` | Q2 | 增 `kNoteMaxTagsOptions = <int>[3, 5, 10]`（仿 `kExpiryThresholdOptions` :45）、`int resolveNoteMaxTags(Object? raw)`——**字符串闭集口径**（仿 `resolveTodoDefaultTiming` :115-118，不是 `resolveExpiryThreshold` 的 num 口径）：`int.tryParse` 解析字符串，null / 解析失败 / 闭集外 → `kNoteMaxTags` 默认 3；`SettingsState` 增 `final int noteMaxTags`（默认 3）与 `copyWith` 接线（`SettingsState` :140、`copyWith` :246 起） |
| `cc_helper_app/lib/settings/settings_store.dart` | Q2 | `SettingsPrefKeys` 增 `noteMaxTags = 'cc_helper.note_max_tags'`（:33-124 集中登记表）；**增轻量 `noteMaxTagsProvider`**（`Provider<int>`：读 `settingsPrefsProvider`（:211，FutureProvider）的 `.value` 快照 → `resolveNoteMaxTags`，未就绪 → 默认 3——它是 `toolServicesProvider` 的重建信号源，放本文件避免 chat ↔ settings import 环） |
| `cc_helper_app/lib/settings/settings_controller.dart` | Q2 | `_withPrefs`（:111-130）合并 `noteMaxTags: resolveNoteMaxTags(prefs.getString(SettingsPrefKeys.noteMaxTags))`；新增 `Future<void> setNoteMaxTags(int n)`（闭集校验 → `prefs.setString` → 状态更新 → `ref.invalidate(noteMaxTagsProvider)` 连带重建 `toolServicesProvider`，仿 `setBriefingEnabled` :234-237 与 `setThreshold` :200-204） |
| `cc_helper_app/lib/settings/settings_page.dart` | Q2 | **既有「数据」组内**新增「每条笔记标签上限」设置行（仿「临期阈值」行 :960-972 与选项弹层 :973-987 模式：options `kNoteMaxTagsOptions`、默认 3、成功文案「每条笔记标签上限已改为 N 个」、副文案如实注明上限不随备份迁移；落既有组是因为 `test/settings/settings_widget_gallery_entry_test.dart:85-96` 钉死组数 11 与组名全列表，新建组必红） |
| `cc_helper_app/lib/agent/commands/notes_commands.dart` | Q2 | `add`（:48）/ `update`（:131）增可选参数 `int maxTags = kNoteMaxTags`；**`_validateNote`（:352-366，add/update 共用校验入口）同步增 `{int maxTags = kNoteMaxTags}` 参数并透传**给 `_validateTags`（:364 `return _validateTags(tags)` 处）；`_validateTags`（:369-384）改签名 `(List<String>? tags, {int maxTags = kNoteMaxTags})`、:371 的 `kNoteMaxTags` 改 `maxTags`；`errNoteTooManyTags` 注释（:438）改「标签超过上限（P1-6；上限为用户设置，默认 3）」——原因码值不变 |
| `cc_helper_app/lib/agent/data_repositories.dart` | Q2 | `ToolServices`（:321）增 `final int noteMaxTags`（默认 `kNoteMaxTags`，仿 `expiryThresholdDays` 字段 :336-339 区） |
| `cc_helper_app/lib/agent/persisted_data.dart` | Q2 | `buildPersistedToolServices`（:1792-1812）增同名参数并透传给 `ToolServices`（仿 `expiryThresholdDays` :1794/:1804） |
| `cc_helper_app/lib/chat/chat_controller.dart` | Q2 | `toolServicesProvider`（:174-176）改为 **watch `noteMaxTagsProvider`**（settings_store.dart 新增）并在构造 `ToolServices` 时传其值——不能 watch `settingsPrefsProvider`（FutureProvider 只解析一次，改设置不触发重建），也不能 watch settings 一组的 Notifier（`settings_controller.dart:15` 已 import `../chat/chat_controller.dart`，反向 import 成环；且任意 busy 翻转都会重建全部仓储） |
| `cc_helper_app/lib/agent/tools/notes_tools.dart` | Q2 | `NotesAddTool` / `NotesUpdateTool`（:311/:586）执行时透传 `commands.add/update(…, maxTags: ctx.requireServices().noteMaxTags)`；`reasonText`（:73-95）增可选参数 `int maxTags = kNoteMaxTags`、:92 文案改「每条笔记最多 $maxTags 个标签。」；工具内该函数调用点同步传值；**两处 description 字符串改「默认 3 个，可在设置里调高」**（`NotesAddTool` description :315-318 的「标签可选（最多 3 个，每个 1–10 字）」与 tags 参数 description :339——纯字符串改动，不动 schema 结构与工具数，避免模型面在用户设 10 时仍自我限制 3 个） |
| `cc_helper_app/lib/data_center/dc_writes.dart` | Q2 | `notesReasonText`（:56）增可选参数 `int maxTags = kNoteMaxTags`、:75 文案同上动态化 |
| `cc_helper_app/lib/data_center/module_form_page.dart` | Q2 | `_addNoteTag` 上限校验（:1284-1288）与 hintText（:1377）改读设置值；保存调用 `commands.add / update`（约 :1237/:1244）透传 `maxTags`；`notesReasonText` 调用（:1242/:1250）传设置值 |
| `cc_helper_app/lib/data_center/module_list_page.dart` | Q5 | 管理标签「改名」action（:2058-2066）在 `renameTag` 前插 `showStrongConfirm`（见 3.10）；删除路径 :2119-2136 不动 |

### 2.2 test 侧（3 扩 1 新增）

| 文件 | 类型 | 改什么 |
|---|---|---|
| `test/settings/note_tag_limit_test.dart` | **新增** | `resolveNoteMaxTags` 字符串闭集解析、`SettingsState` 默认值与 `copyWith`、`setNoteMaxTags` 持久化往返、`toolServicesProvider` 信号源传播（见 4.1） |
| `test/agent/notes_tags_test.dart` | 扩展 | 自定义上限下 add/update 的校验断言、失败卡片 `card.failureReason` 真实链断言、description 断言（见 4.2） |
| `test/data_center/notes_tag_filter_test.dart` | 扩展 | 表单上限跟随设置；改名强确认三态（含取消哨兵）与分类改名复用回归（见 4.3） |
| `test/storage/notes_tags_store_test.dart` | 扩展 | 超长检测纯函数断言、「存 5 重载仍 5」读侧个数放开回归、截断记提示人工核对项（见 4.4） |

---

## 3. 分步清单（每步一句话，按依赖排序）

1. **Q1·检测函数**：`envelope.dart` 在 `normalizeNoteAttachmentSummary` 旁增纯函数 `noteAttachmentSummaryExceedsLimit(Object? raw)`——非字符串返回 false，`trim()` 后 `runes.length > kNoteAttachmentSummaryMaxCodePoints` 返回 true；`normalizeNoteAttachmentSummary` 行为不变（截断 2000、不判损坏），可内部复用该函数。
2. **Q1·读侧记录**：`storage_service.dart` 的 `NotesStore._normNote` 在调 `normalizeNoteAttachmentSummary` 前先判 `noteAttachmentSummaryExceedsLimit(raw['attachmentSummary'])`，true 时调 `storageTrace('notes', '附件摘要超长已截断（id=<该条id>，截到 2000 码点）')`（`storageTrace` 在 `storage_service.dart:85-88`）；不判损坏、不阻塞使用。
3. **Q2·模型层**：`settings_models.dart` 增 `kNoteMaxTagsOptions = <int>[3, 5, 10]` 与 `resolveNoteMaxTags(Object? raw)`——**字符串闭集口径**（`int.tryParse` 解析字符串再对闭集判断，null / 解析失败 / 闭集外 → `kNoteMaxTags` 默认 3；参照 `resolveTodoDefaultTiming` 的字符串闭集写法，**不可照抄 `resolveExpiryThreshold`——它只认 num**），`SettingsState` 增 `noteMaxTags` 字段（默认 3）并接 `copyWith`。
4. **Q2·读侧放开**：`envelope.dart` 的 `normalizeNoteTags`（分支 :365-379）删去 :376 的个数截断（`if (out.length >= kNoteMaxTags) break;`），保留逐条合法性校验（非字符串 / 空白 / 超 10 码点 / 含换行丢弃）与去重，doc 注释同步——读链（`noteFromMap` :500、`NotesStore._normNote`）不再把超上限存量截回 3，消除「设 5 存 5、一刷新掉回 3」的静默丢失；`kNoteMaxTags` 注释改「默认值；运行时上限以设置项为准」（常量值 3 不变）。
5. **Q2·键、控制器与信号源**：`settings_store.dart` 的 `SettingsPrefKeys` 增 `noteMaxTags = 'cc_helper.note_max_tags'`，并增轻量 `noteMaxTagsProvider`（`Provider<int>` 读 `settingsPrefsProvider` 快照解析）；`settings_controller.dart` 的 `_withPrefs` 读入该键，新增 `setNoteMaxTags(int n)`：闭集校验拒绝闭集外值 → `prefs.setString(key, '$n')` 持久化 → `copyWith` 更新状态 → `ref.invalidate(noteMaxTagsProvider)`（连带重建 `toolServicesProvider`，仿 `setBriefingEnabled`）。
6. **Q2·设置页**：`settings_page.dart` 在**既有「数据」组**内增「每条笔记标签上限」行，仿「临期阈值」行 + 选项弹层模式（`options: kNoteMaxTagsOptions`、选中 `state.noteMaxTags`、成功文案「每条笔记标签上限已改为 N 个。」、副文案注明「此上限不随备份迁移，未设置时为 3 个」）；不新建组——`test/settings/settings_widget_gallery_entry_test.dart:85-96` 钉死组数 11 与组名全列表。
7. **Q2·命令层**：`notes_commands.dart` 的 `add` / `update` 增 `int maxTags = kNoteMaxTags` 可选参数；**`_validateNote`（add/update 共用校验入口）同步增 `{int maxTags = kNoteMaxTags}` 并透传**给 `_validateTags(tags, maxTags: maxTags)`（直接改 `_validateTags` 签名而不穿 `_validateNote` 会被默认值静默吞掉）；`errNoteTooManyTags` 注释同步。
8. **Q2·注入链**：`data_repositories.dart` 的 `ToolServices` 增 `final int noteMaxTags`（默认 `kNoteMaxTags`）；`persisted_data.dart` 的 `buildPersistedToolServices` 增同名参数透传；`chat_controller.dart` 的 `toolServicesProvider` 改为 **watch 第 5 步的 `noteMaxTagsProvider`** 并传其值（不可 watch `settingsPrefsProvider`——FutureProvider 只解析一次不重建；不可 watch settings Notifier——`settings_controller.dart:15` 已 import chat_controller，反向成环且任意 busy 翻转都重建全部仓储）。
9. **Q2·工具层**：`notes_tools.dart` 的 `NotesAddTool` / `NotesUpdateTool` 执行时以 `ctx.requireServices().noteMaxTags` 透传命令层；`reasonText` 增 `int maxTags = kNoteMaxTags` 参数、超限文案改「每条笔记最多 $maxTags 个标签。」，工具内调用点传 `services.noteMaxTags`；`NotesAddTool` description（:315-318）与 tags 参数 description（:339）的「最多 3 个」改「默认 3 个，可在设置里调高」（纯字符串，不动 schema 结构）。
10. **Q2·界面链**：`dc_writes.dart` 的 `notesReasonText` 同样参数化；`module_form_page.dart` 的 `_addNoteTag` 上限判断与 hintText、保存路径 `commands.add / update` 的 `maxTags` 透传、`notesReasonText` 调用全部改读设置值（`ref.watch/read` 设置状态）。
11. **Q5·改名强确认（含取消哨兵）**：`module_list_page.dart` 定义取消哨兵常量（如模块内 `const String kTagRenameCancelled = 'dc_tag_rename_cancelled'`）；管理标签「改名」action（输入弹层拿到新名后、`renameTag` 执行前）插 `showStrongConfirm(context, title: '把标签「$tag」改名为「$name」？', scopeLines: ['将把带这个标签的 $count 条笔记改用新标签「$name」，笔记正文不动。', '此操作不可撤销。'], confirmLabel: '改名', confirmButtonKey: const Key('dc-note-tag-rename-confirm'))`——确认则执行 `renameTag`（失败沿用既有 `ToolWriteException` 就地报错路径），取消则 action **返回哨兵**；`_CategoryNameDialog._submit`（分支 :2203-2243 区）同步改契约：action 返回哨兵 → `Navigator.of(context).pop(false)` 关闭弹层、无错误文案，其余两种结局（正常返回 → pop(true)、抛 Tool* → 就地报错保弹层保输入）不变——`_submit` 现只有后两种结局，插不进「取消=关弹层无错误」；物品分类改名两处复用同一弹层（builder 在分支 :1761 与 :2101），分类 action 不返回哨兵、行为不变，评审时核对两处无涟漪。
12. **测试补齐**：按第 4 节新增 / 扩展测试文件（含「上限 5 存 5 个标签 → 重新 loadState 后 5 个仍在」读侧回归与 `settings_widget_gallery_entry_test` 组数防回归），全部断言先写后绿。
13. **收尾自检**：`grep -rn "最多 3 个" cc_helper_app/lib --include="*.dart"` 逐处核对——错误文案（`reasonText` / `notesReasonText` / 表单）应全部变为 `$maxTags` 插值，工具 description 应变为「默认 3 个，可在设置里调高」；复点五项口径（64/20/12/v6/8）不变。

---

## 4. 测试计划（每步 ↔ 测试文件 ↔ 断言要点）

### 4.1 `test/settings/note_tag_limit_test.dart`（新增；对应步骤 3、5-8）

- `resolveNoteMaxTags('5') == 5`、`resolveNoteMaxTags('3') == 3`、`resolveNoteMaxTags('10') == 10`；闭集外回默认：`resolveNoteMaxTags('4') == 3`、`resolveNoteMaxTags(null) == 3`、`resolveNoteMaxTags('abc') == 3`、非字符串输入 == 3。
- `SettingsState(loading: false).noteMaxTags == 3`（默认；`loading` 是必填参数，`SettingsState()` 编不过）；`copyWith(noteMaxTags: 5)` 生效且不影响其他字段。
- 用内存 `SettingsPrefs` 桩：`setNoteMaxTags(5)` 后 `prefs.getString(SettingsPrefKeys.noteMaxTags) == '5'`；重载（`_withPrefs` 路径）后 `state.noteMaxTags == 5`；`setNoteMaxTags(7)`（闭集外）被拒且状态与持久化值不变。
- **信号源传播**（钉住步骤 5/8 的 watch 源选型）：`setNoteMaxTags(5)`（含 invalidate `noteMaxTagsProvider`）后，经 `toolServicesProvider` 构造的 `services.noteMaxTags == 5`；未设置时经同一 provider 读到默认 3。
- 设置页：渲染「数据」组内「每条笔记标签上限」行、值显示当前设置；选 5 后行值更新为「5 个」。

### 4.2 `test/agent/notes_tags_test.dart`（扩展；对应步骤 7、9）

- 命令层：`add(tags: 5 个, maxTags: 5)` 成功落库；`add(tags: 6 个, maxTags: 5)` 返回 `errNoteTooManyTags` 不落库；**不传 `maxTags` 时默认仍拒第 4 个标签**（默认语义回归）。
- 工具层：services 注入 `noteMaxTags: 5` 后，`notes.add` 带 5 个标签成功、6 个失败；**失败断言走真实失败链**——断 `result.card.failureReason` 含「最多 5 个标签」（同既有 :84 用例 `expect(result.card.failureReason, contains('最多 3 个标签'))` 的做法，能钉住 `failOf → reasonText` 漏传 `maxTags` 的问题；直接调 `reasonText(code, maxTags: 5)` 的断言可留作补充）；默认注入（3）时失败卡片文案仍是「每条笔记最多 3 个标签。」。
- 工具 description：`notes.add` / `notes.update` 的 schema description 不再写死「最多 3 个」，改为「默认 3 个，可在设置里调高」（断言 description 字符串含「可在设置里调高」且不含「最多 3 个」）。
- 回归：Q1/Q3/Q4 相关既有用例原样全绿（追加不去重、摘要超限拒绝、标签不进简报无需新用例——简报无标签块即现状）。

### 4.3 `test/data_center/notes_tag_filter_test.dart`（扩展；对应步骤 6、10、11）

- 表单跟随设置：预置上限 5 后，编辑页可连续加 4 个标签（第 4 个不再报错）、第 6 个就地报错且文案为「每条笔记最多 5 个标签。」；既有 :181 用例（默认 3、第 4 个报错）**不改仍绿**。
- 改名强确认三态：点「改名」→ 输入新名保存 → 出现强确认框（按 `Key('dc-note-tag-rename-confirm')` 定位按钮，scopeLines 含「条笔记会改用新标签」与「此操作不可撤销」）；**点取消 → 弹层关闭、标签未变、无错误文案**（经步骤 11 的取消哨兵契约）；**点确认 → `renameTag` 执行、chips 与笔记行跟随新名**（既有 :138 用例补强确认步骤后仍绿）。
- 物品分类改名复用回归：分类改名（同一 `_CategoryNameDialog`）保存成功 / 失败就地报错 / 点弹层取消三种行为与改前一致（哨兵只由标签 action 返回）。
- 删除强确认回归：既有删除用例（`dc-note-tag-delete-confirm`）原样全绿。

### 4.4 `test/storage/notes_tags_store_test.dart`（扩展；对应步骤 1-2、4）

- 纯函数：`noteAttachmentSummaryExceedsLimit('a' * 2001) == true`、恰好 2000 码点 == false、`'  ' + 2000 码点 + '  '`（trim 后恰 2000）== false、非字符串 == false。
- **读侧个数放开回归（Q2 核心）**：上限设 5 时存入带 5 个标签的笔记 → 重新 `loadState` 后 5 个标签**全部仍在**（不再被 `normalizeNoteTags` 截回前 3）；带 6 个标签的存量脏数据读入仍逐条保真（合法标签不丢、重复去重、超 10 码点 / 含换行的单条仍丢弃）——既有 :106 用例中「超 3 个截断」的断言随本步语义更新为「个数不再截断」（用例 :61-151 组内改写，注明原因：Q2 上限自选后读侧不按固定个数销毁数据）。
- 行为回归：读入超长摘要条目仍截断到 2000 码点且不判损坏（既有 :135 用例不动仍绿）；身份字段不受影响（:151 用例仍绿）。
- 记录断言（Q1 核心）：**结论已预先判定**——`package.json:9` 的 `test:android` 为 `cd cc_helper_app && flutter test --concurrency=1`，**不透传 `--dart-define`**，`kStorageTraceEnabled`（`storage_service.dart:66` 编译期常量）在门禁测试里恒为 false，故此条不进自动化、直接走降级路径：人工核对项（评审员打开 `NotesStore._normNote` 核对超长分支调 `storageTrace('notes', …)` 且文案含「附件摘要超长已截断」），并在该批评审留痕如实记录「此条为人工核对，未自动化」。若施工者想临时自动化验证：测试内**覆写 `debugPrint` 变量**（`DebugPrintCallback`，tearDown 还原）并以 `flutter test --dart-define=kStorageTrace=true <文件>` 单跑该文件（统一纪律允许门禁修理工单跑自查，但门禁主链路不透传，不作为通过依据）。不许为让它过而把 `kStorageTraceEnabled` 改成可变量（那是改门控语义，越界）。

### 4.5 定向测试清单（门禁 `npm run test:android --` 参数）

`test/settings/note_tag_limit_test.dart test/settings/settings_widget_gallery_entry_test.dart test/agent/notes_tags_test.dart test/agent/notes_tools_test.dart test/agent/tool_registry_test.dart test/agent/agent_loop_test.dart test/data_center/notes_tag_filter_test.dart test/storage/notes_tags_store_test.dart test/data_center/note_editor_page_test.dart`

（`tool_registry_test` / `agent_loop_test` 本批不改，入清单只为证明注册表与请求面无涟漪；`notes_tools_test` / `note_editor_page_test` 为既有笔记域回归；`settings_widget_gallery_entry_test.dart` 本批**不改**，入清单防「设置页组数 / 组名」回归——新增行落在既有「数据」组内，该测试断言应保持 11 组不变。）

---

## 5. 行为与边界纪律对照清单（评审员逐条核对）

抄自设计文档 2.4 + 2.3.2 / 2.6 / 2.10 拍板行 + 总则相关纪律，每条给核对手段。

| # | 纪律（原文要点） | 本批核对手段 |
|---|---|---|
| 1 | **写侧非法整次拒绝**：标签非法、超上限（现在是超**设置值** N）、摘要超 2000，任一非法整次拒绝，不留半条 | 4.2 用例（N=5 成功 / 超之拒绝 / 默认仍 3）；打开 `notes_commands.dart` `_validateTags` 确认仍按原始个数整次拒、`envelope.dart` 无写侧截断 |
| 2 | **读侧脏数据收敛 + Q1 方案 A 记录**：标签逐条非法丢弃、摘要超长截断、身份字段不受影响、不判损坏；截断时记「附件摘要超长已截断」。Q2 拍板「上限用户自选」后，标签**个数**不再属读侧收敛范围（个数截断会销毁用户按新上限存的合法数据）——`normalizeNoteTags` 保留逐条合法性与去重、放开个数截断 | 4.4 纯函数 + 行为回归（含「存 5 重载仍 5」）+ 记录断言（降级人工核对）；打开 `_normNote` 确认 trace 调用只记日志、不改判定，打开 `normalizeNoteTags` 确认逐条校验与去重仍在、仅个数截断移除 |
| 3 | **同一口径**：对话链与界面链读同一上限值、同一校验实现（`_validateNote` 唯一校验）；**读侧与写侧同一上限语义**（读侧不按固定个数销毁写侧按新上限存的数据） | 4.2 工具层注入用例 + 4.3 表单跟随用例 + 4.4「存 5 重载仍 5」使用同一设置来源；打开 `chat_controller.dart` `toolServicesProvider` 与 `module_form_page.dart` 读取点核对同走 `SettingsPrefKeys.noteMaxTags` + `resolveNoteMaxTags`；grep 确认无第二处写死 3 |
| 4 | **摘要不出网**：`notes.attachSummary` 仍写类，回填仍由 OutboundGuard 最小化 | 打开 `NotesAttachSummaryTool`（合并后 `notes_tools.dart`）确认 `isWrite: true` 与 outbound 注释未动；`outbound_guard_test.dart` 在完整检查中仍绿；本批 diff 不含 `outbound_guard.dart` |
| 5 | **派生标题不落库、与摘要无关** | 本批不动 `Note.firstLine` 与摘要追接逻辑；4.4 行为回归覆盖摘要截断不影响标题 |
| 6 | **Q3 不去重**（拍板）：追加即接续，重复追加重复接续 | 本批不触碰 `appendAttachmentSummary`；4.2 回归项确认既有接续用例仍绿 |
| 7 | **Q4 标签不参与简报**（拍板） | 本批 diff 不含 `briefing.dart`；评审 grep 确认 |
| 8 | **不可逆操作先确认（OV-6）+ Q5 拍板「每次改名前弹确认框」**：改名与删除都走强确认，范围文案如实、确认按钮带 Key；模型自填 `confirmed` 一律忽略（强确认只在 UI 链） | 4.3 三态用例（出现 / 取消不执行 / 确认执行）；打开 `module_list_page.dart` 核对 `showStrongConfirm` 在 `renameTag` 之前、`confirmButtonKey` 在位、取消哨兵只由标签 action 返回（物品分类改名两处复用调用方行为不变）；确认 `renameTag` 不新增 agent 工具入口 |
| 9 | **歧义阶梯 / 幂等**（总则）：`setNoteMaxTags` 重复设置无害、闭集外值拒绝不猜 | 4.1 控制器用例（闭集外拒绝、重设幂等） |
| 10 | **口径如实**（总则）：五项口径不变、四边一致（源码 / 钉子 / 注释 / census）；设置行文案不承诺迁移；工具 description 如实（「默认 3 个，可在设置里调高」，模型面不落后于用户设置） | 第 13 步复点 + `tools/census.mjs --expect`（64/20/12/v6/8）；4.1 设置页用例断言副文案 + 4.2 description 断言；grep 无「每条笔记最多 3 个标签」写死残留 |
| 11 | **明确不做项不越界**：无 attachSummary 去重、无标签 agent 工具、无注册表、`kNoteTagMaxCodePoints` / 摘要 2000 不变 | 对照 1.3 逐条检查 diff：`notes_commands.dart` 无去重比对、无 `notes.tag.*` 工具 id、两常量值不变 |

---

## 6. 口径变化（计算过程与前后数字）

| 口径 | 本批前 | 本批后 | 计算过程 |
|---|---|---|---|
| Agent 工具 | 64 | **64（不变）** | 不加不改任何工具 id；`notes.attachSummary` 参数与文案变化不改变 `specs()` 数量 |
| 备份键 | 20 | **20（不变）** | 上限存轻偏好键 `cc_helper.note_max_tags`（`SharedPreferences` 层），不进业务信封 → `coreExportPayload()` 11 键与 `exportBackup()` 追加 9 键都不变；代价（已拍板接受并如实标注）：上限不随备份迁移，恢复 / 重装后回默认 3 |
| 清空槽 | 12 | **12（不变）** | 不新增槽；轻偏好随 `prefs` 槽既有口径走，槽表不动 |
| journal | v6 | **v6（不变）** | 槽表未变，`kClearJournalVersion` 不递进 |
| `ModuleKey` | 8 | **8（不变）** | 模块数不变 |
| 设置页 | 现有行数 | +1 行（「每条笔记标签上限」） | UI 行数不属六项口径，如实记录即可 |

**备选方案（本批不做，如用户日后要求上限随备份迁移再立项）**：把上限改存主信封 `db['noteMaxTags']` 并在 `coreExportPayload()` 显式追加 → 备份键 20 → 21、口径重算，属新拍板事项。

---

## 7. 验收对照（拍板行与受影响条文逐条映射）

第七章无独立「验收标准」小节；本表以 **2.10 的 Q1 / Q2 / Q5 拍板行**与受其影响的 **2.3.2 / 2.3.3 / 2.3.4 条文**为验收口径，逐条映射。

| 验收口径（原文要点） | 验证手段 |
|---|---|
| Q2：标签上限由用户在设置里自选，默认 3 个 | 4.1 设置页与控制器用例（默认 3、可改 5 / 10、闭集外拒绝）+ 4.1 信号源传播用例（`setNoteMaxTags(5)` 后 `toolServicesProvider` 读到 5） |
| Q2：超上限整次拒绝，文案 N 为用户设置的上限 | 4.2（N=5 时成功 / 拒绝 / 失败卡片 `card.failureReason` 含「最多 5 个标签」，走真实 `failOf → reasonText` 链）+ 4.3（表单就地报错文案）+ 第 13 步 grep 无写死残留 |
| Q2：读侧不销毁按新上限存的数据（设 5 存 5、刷新不掉回 3） | 4.4「上限 5 存 5 个标签 → 重新 loadState 后 5 个仍在」+ 逐条合法性 / 去重回归 |
| Q2：`notes.add` / `notes.update` 的 tags 参数描述「个数不超过用户设置的上限，默认 3 个」语义成立 | 两处 description 字符串改「默认 3 个，可在设置里调高」（4.2 description 断言）+ 4.2 工具层用例证明执行时校验用设置值 |
| Q1 方案 A：读侧截断时记一笔「附件摘要超长已截断」，脏数据可见但不阻塞使用 | 4.4 人工核对 + 留痕（门禁不透传 dart-define，已预先判定）；截断行为与「不判损坏」由既有 :135 用例回归 |
| Q5：管理标签改名 / 删除走强确认，每次改名前弹确认框，范围文案如实 | 4.3 改名三态用例（取消 = 关弹层无错误，经哨兵契约）+ 删除强确认回归；打开 `module_list_page.dart` 核对调用顺序、`confirmButtonKey` 与 `_submit` 契约改动 |
| 回归：第七章其余行为全部不变（检索口径、标签逐条归一化、摘要接续、countOnly 回填、简报不含标签、设置页组结构） | 4.5 定向清单（含 `settings_widget_gallery_entry_test` 组数防回归）+ `npm run check` 完整检查；第 6 节口径复点 |

---

## 8. 风险与待定项

1. **settings 一组与 PA-0A-gap 先后施工同文件**：批次顺序 PA-0A-gap（P1-7 工具收藏、`devToolsHidden` 开关）在本批之前，双方都动 `settings_models.dart` / `settings_controller.dart` / `settings_page.dart`。本批施工前先打开三文件核对 PA-0A-gap 落点，改动区域错开（本批只增标签上限相关符号与一行设置项）；若 PA-0A-gap 被跳批不影响本批。
2. **`toolServicesProvider` 的重建信号源选型（已定，见步骤 5/8）**：watch 轻量 `noteMaxTagsProvider`（`settings_store.dart`）+ `setNoteMaxTags` 成功后 invalidate——不可 watch `settingsPrefsProvider`（FutureProvider 只解析一次，改设置不触发重建，对话链永远是旧值），也不可 watch settings Notifier（`settings_controller.dart:15` 已 import `../chat/chat_controller.dart`，反向 import 成环；且任意 busy / actionError 翻转都重建全部仓储）。provider 重建仍会新建 `ToolServices` 及各域仓储对象；若发现仓储有内部状态滞留导致问题，改用「读取时解析」的 getter 注入（`int Function() noteMaxTagsOf`）并在偏离说明里记录原因，不许为省事回到两链分裂。4.1 信号源传播用例钉住此选型。
3. **记录断言不进自动化（已预先判定）**：`package.json:9` 的 `test:android` 不透传 `--dart-define`，`kStorageTraceEnabled`（`storage_service.dart:66` 编译期常量）在门禁测试里恒为 false——按 4.4 走人工核对 + 留痕；施工者临时自动化须覆写 `debugPrint` 并单跑，不作通过依据，不许改门控语义。
4. **文案函数默认参数的漏传风险**：`reasonText` / `notesReasonText` 都带默认 `kNoteMaxTags`，若调用方漏传会在 N≠3 时显示 3 而校验用 N——缓解：4.2 工具层失败断言走真实 `failOf → card.failureReason` 链（能钉住漏传）、4.3 表单文案断言钉住界面链；评审 grep `reasonText(` / `notesReasonText(` 全部调用点核对带 tags 写路径已传值（`delete` / `renameTag` 等不出该码的路径走默认无害）。
5. **读侧放开个数截断后的边界行为（如实口径）**：用户把上限从 5 调回 3 后，已有 5 个标签的笔记读侧仍显示 5 个（不销毁），再次编辑该笔记整组替换时写侧按新上限 3 拒绝——这是「如实」而非 bug，评审员核对时按此口径判断；设计 2.3.2 归一化行「超 3 个只留前 3 个」是拍板 Q2 之前的默认值实例，Q2「每条标签数用户在设置里自选」覆盖其个数语义，此解释记总账待定事项（设计文档运行期冻结，收尾批 PA-4A 统一对齐）。旧格式笔记无 `tags` 字段，放开个数截断不会放进脏数据（逐条合法性校验与去重保留）。
6. **`_CategoryNameDialog._submit` 契约改动连带复用点**：该弹层被物品分类改名两处复用（分支 builder :1761 与 :2101）；取消哨兵只由标签改名 action 返回，分类 action 不返回哨兵、行为不变（步骤 11）；施工后必跑覆盖分类改名的既有测试，评审核对两处调用方无涟漪。
7. **〔待定〕上限选项闭集 `[3, 5, 10]` 是写单推荐**：设计只拍板「用户自选、默认 3」未定档位；推荐仿「临期阈值」3/7/15/30 选项卡模式取 3/5/10。如需其他档位改 `kNoteMaxTagsOptions` 一个常量即可，工单评审时确认；不确认则按推荐施工。
8. **〔已裁决·总审意见 P9〕Q5 保留在本批**：README §4 批次表对本批的描述只列「读写不对称按方案 A 记脏数据提示、标签上限做成设置项」两项，而 Q5（改名强确认）同为 2026-12-10 已拍板（2.10）且经核对员 / 复核员双方确认分支未实现；若划走则无任何其他工单承接，已拍板项会悬空。工单总审意见 P9 亦推荐保留：**改名强确认步骤与 4.3 对应用例维持不变**。遗留同步项（不在本单文件范围，由流程侧落实）：README §4 批次表 PA-0B-gap 行的描述需补「改名强确认」。
9. **三个注入链文件超出核对员 touches 清单**（`data_repositories.dart` / `persisted_data.dart` / `chat_controller.dart`）：为对话链与界面链同一口径所必需（1.1 / 1.3 说明）；不接受该方案的唯一替代是对话侧固定 3，口径分裂，不建议。
10. **`module_form_page.dart` 行号在 PA-0B 后漂移**：本单该文件行号按分支侧标注，施工以 `_addNoteTag` / `commands.add` / `notesReasonText` 符号定位。
5. **〔待定〕上限选项闭集 `[3, 5, 10]` 是写单推荐**：设计只拍板「用户自选、默认 3」未定档位；推荐仿「临期阈值」3/7/15/30 选项卡模式取 3/5/10。如需其他档位改 `kNoteMaxTagsOptions` 一个常量即可，工单评审时确认；不确认则按推荐施工。
6. **〔已裁决·总审意见 P9〕Q5 保留在本批**：README §4 批次表对本批的描述只列「读写不对称按方案 A 记脏数据提示、标签上限做成设置项」两项，而 Q5（改名强确认）同为 2026-12-10 已拍板（2.10）且经核对员 / 复核员双方确认分支未实现；若划走则无任何其他工单承接，已拍板项会悬空。工单总审意见 P9 亦推荐保留：**第 10 步与 4.3 对应用例维持不变**。遗留同步项（不在本单文件范围，由流程侧落实）：README §4 批次表 PA-0B-gap 行的描述需补「改名强确认」。
7. **三个注入链文件超出核对员 touches 清单**（`data_repositories.dart` / `persisted_data.dart` / `chat_controller.dart`）：为对话链与界面链同一口径所必需（1.1 / 1.3 说明）；不接受该方案的唯一替代是对话侧固定 3，口径分裂，不建议。
8. **`module_form_page.dart` 行号在 PA-0B 后漂移**：本单该文件行号按分支侧标注，施工以 `_addNoteTag` / `commands.add` / `notesReasonText` 符号定位。
