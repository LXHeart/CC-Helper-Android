# 工单 PA-0B：合并分支 p1-6-notes-search（P1-6 笔记搜索与标签）

- 批次：**PA-0B**（合并批次）
- 上游分支：`origin/p1-6-notes-search` = 提交 `c040d822`（单笔提交 `[P1-6] 笔记升级：全文检索 + 标签 + 附件摘要`；`git log --oneline c914e58..origin/p1-6-notes-search` 实测恰 1 笔）
- 分支基线：旧 main `c914e58`（`git merge-base origin/main origin/p1-6-notes-search` 实测）；本批按批次顺序在 PA-0A（p1-7）之后、PA-0C（p1-8）之前执行（README §4）
- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第七章（`## 第七章 P1-6 笔记搜索 / 标签` 整章）+「总则」+「基线口径表」
- 流程依据：README §6.1（合并批次固定流程：脚本执行 `git merge --no-ff --no-commit`，冲突解决员只改文件不做 git 写操作）、§7.1 门禁、§7.2 口径对账（`tools/census.mjs`）
- 行号说明：本单所有「路径:行号」均为写单方 2026-12-11 实际打开核对（main 侧读当前工作区；分支侧用 `git show origin/p1-6-notes-search:<路径>`）。**解冲突会使行号漂移，施工一律以符号名 / 用例名定位**，行号仅供起步查找。
- 写单时点事实：`origin/main` = `58985228`、工作分支 `feat/personal-agent-2026-12` HEAD = `2f15d4fe`（`git rev-parse` 实测）。设计文档 2.9 写的「先 rebase 到当前 main `be345bc`」已过期：`be345bc` 只是当前 main 的祖先；且本工作流按 README §6.1 用 `merge --no-ff --no-commit` 合入工作分支，**全程无 rebase**。

---

## 1. 目标与范围

### 1.1 目标（一句话）

把 P1-6 分支按**「两边都要」**合入当前工作分支：main 侧的键 / 槽 / 工具 / 各域 UI 一个不丢，分支侧的全文检索、标签、附件摘要、`notes.attachSummary` 工具全套完整落位，合入后按总则「口径重算规则」重算全部计数（预期 **64 / 20 / 12 / v6 / 8**）并改正注释与测试钉子，不保留分支旧基线数字（52）。

### 1.2 做什么

1. 解决预期冲突（分支 17 文件中 10 个与 main 重叠；以 git 实际冲突名单为准）。
2. 口径重算两层同步：注释层（`tool_registry_impl.dart` 头注释）与测试钉子层（2 处 63/52 → 64）。
3. 分支 7 个独有改动文件落位核对（无冲突也要逐个确认存在且内容完整）。
4. 门禁（静态检查 + 定向测试 + 完整检查）与口径对账。

### 1.3 明确不做项（防止顺手扩范围）

- **不实现任何缺口**：Q1 方案 A（读侧截断记脏数据提示）、Q2（标签上限做成设置项）、Q5（改名强确认）全部属 **PA-0B-gap**（README §5 划分：先落纯合并、再补缺口）。三处已拍板但分支未实现的现状**本批知情保留**：`notes_tools.dart:92`、`dc_writes.dart:75`、`module_form_page.dart:1286`（另 hintText :1377）写死「每条笔记最多 3 个标签」、改名经输入弹层直接执行、读侧截断静默——评审不得当合并缺陷打回。
- **不照抄分支旧口径数字**：分支带的「合计 52 项」「notes 6 项（旧基线 51）」「schemas 52」全部过期（基于旧 main `c914e58`），一律按第 6 节口径重算表重写。
- **不动主信封 `schemaVersion`**：`tags` / `attachmentSummary` 是 `notes` 键内 `Note` 条目的新字段，分支未动信封版本（分支 `storage_service.dart` 注释明示「版本仍为 1」），合入后也不动。
- **不新增备份键 / 清空槽 / `ModuleKey` / 工具超出 1 个**：本批只加 `notes.attachSummary` 一个工具；键 / 槽 / journal / 模块全不变（第 6 节）。
- **不触碰 `cc_helper_app/lib/agent/briefing.dart`**：分支未改此文件（17 文件清单无此项），Q4 已拍板标签暂不参与简报。
- **不做标签的 agent 工具**（`notes.tag.rename` 等）：`renameTag` / `removeTag` 只在命令层与数据中心管理页，不暴露给模型（设计 2.5）。
- **不统一读写口径本身**：写侧拒绝、读侧截断 / 丢弃的并列现状原样合入，统一与否属 PA-0B-gap（Q1 已拍板方案 A，但实现不在本批）。
- 除本单清单文件外不改任何文件；确需动清单外文件先停下说明。

---

## 2. 已核实事实（写单方 2026-12-11 逐项核对）

### 2.1 分支与重叠

| 事实 | 核对命令 / 结果 |
|---|---|
| 分支恰 1 笔提交 `c040d822` | `git log --oneline c914e58..origin/p1-6-notes-search` |
| 规模 17 文件 +1973/−95 | `git diff --stat HEAD...origin/p1-6-notes-search` 末行（与设计文档 2.1 头部一致） |
| 与 main 重叠 10 文件 | 逐文件 `git diff --stat c914e58..HEAD -- <文件>` 实测非零：`tool_registry_impl.dart`(+9/−1)、`data_center_controller.dart`(+221/−2)、`dc_writes.dart`(+68)、`module_detail_page.dart`(+199/−2)、`module_form_page.dart`(+352/−4)、`module_list_page.dart`(+138/−3)、`envelope.dart`(+348/−4)、`storage_service.dart`(+766/−14)、`test/agent/agent_loop_test.dart`(+168/−5)、`test/agent/tool_registry_test.dart`(+26/−5) |
| main 侧零改动（合入即干净） | 同命令实测 0 行：`notes_commands.dart`、`notes_tools.dart`、`note_editor_view.dart`、`test/data_center/note_editor_page_test.dart` |
| 分支未触碰 `briefing.dart` / `backup.dart` | 17 文件清单无此二文件（`git diff --stat` 全表核对） |

### 2.2 分支侧关键符号（`git show origin/p1-6-notes-search:<路径>` 逐一核对）

| 文件 | 行号与符号 |
|---|---|
| `cc_helper_app/lib/storage/envelope.dart` | :353 `kNoteMaxTags = 3`、:356 `kNoteTagMaxCodePoints = 10`、:359 `kNoteAttachmentSummaryMaxCodePoints = 2000`、:365 `normalizeNoteTags`（非法丢弃 / 去重 / 超限留前 N）、:385-393 `normalizeNoteAttachmentSummary`（超 2000 截断、不判损坏）、:396 `class Note`（`tags` / `attachmentSummary` 字段、`firstLine` / `matchesKeyword` / `matchesQuery`、`toMap` / `fromMap` 接新字段） |
| `cc_helper_app/lib/agent/commands/notes_commands.dart` | :48 `add`（tags null → 空列表）、:131 `update`（null 保持 / `[]` 清空 / 其余整组替换）、:209 `renameTag`（同名返回 `{'count':0}` 早于 notFound、重名拒绝、无命中 notFound）、:257 `removeTag`（只摘标签笔记保留）、:303 `appendAttachmentSummary`（换行接续、合并超 2000 mutate 返回 null、纯读区分 notFound 与超限）、:369 `_validateTags`（:371 按原始个数 `> kNoteMaxTags` 拒）、:388 `_cleanTags`、:436/:439/:442/:445 四个新原因码 `errNoteTagInvalid` / `errNoteTooManyTags` / `errNoteSummaryEmpty` / `errNoteSummaryTooLong` |
| `cc_helper_app/lib/agent/tools/notes_tools.dart` | :73 `reasonText`（:92 超限文案写死 3）、:215 `NotesNoteView`（tags / attachmentSummary）、:311 `NotesAddTool`（:315 id）、:493 `NotesQueryTool`（:497 id；:509-516 schema 多词说明 + `tag` 参数；:528-535 `tag.isEmpty || note.tags.contains(tag) && note.matchesQuery(keyword)` 过滤）、:586 `NotesUpdateTool`、:669 `NotesDeleteTool`、:747 `class NotesAttachSummaryTool`（:751 id `'notes.attachSummary'`、:756 `isWrite: true`、:759 `outboundPolicy: kOutboundPolicyFull` 且 :757-758 注释声明由 OutboundGuard 就地最小化） |
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | 头注释 notes 5 → 6 项（附 attachSummary）、合计 51 → **52**（旧基线数字，合并时作废）；specs 列表无改动（attachSummary 在 `NotesTools.specs()` 内部） |
| `cc_helper_app/lib/data_center/dc_writes.dart` | :28-40 notes 原因码 import 展开（四新码）、:56 `notesReasonText`、:66-79 四个新 case（:75 超限文案写死「每条笔记最多 3 个标签。」） |
| `cc_helper_app/lib/data_center/data_center_controller.dart` | `noteRow`（分支侧 :571-587 区）加 **2 行**：doc 注释一行（「P1-6：有标签的笔记在行内小标签位展示标签」）+ `tag: note.tags.isEmpty ? null : note.tags.join(' · ')` 一行 |
| `cc_helper_app/lib/data_center/module_form_page.dart` | :1233 `ref.read(notesCommandsProvider)`、约 :1237/:1244 `commands.add / update` 带 `tags: _noteTags`、:1242/:1250 `notesReasonText`、:1278-1290 `_addNoteTag` 上限校验（:1284 `tags.length >= kNoteMaxTags`、:1286 写死 3）、:1377 hintText 写死「每条笔记最多 3 个标签」 |
| `cc_helper_app/lib/data_center/module_list_page.dart` | :2052-2068 管理标签「改名」按钮（onPressed → `_showNameDialog`，action 内直接 `renameTag`，**无强确认**）、:2092 `_showNameDialog`、:2119-2136 `_delete`（`showStrongConfirm`，scopeLines 带范围文案，`confirmButtonKey: Key('dc-note-tag-delete-confirm')`）；另 +544 行为检索框 / 标签 chips / 三者叠加筛选 / 管理标签整页（按 hunk 落位） |
| `cc_helper_app/lib/storage/storage_service.dart` | `NotesStore._normNote`（分支 :593-618 区）：注释 +4 行（「非身份字段非法只收敛不判损坏」）、:613-618 接 `normalizeNoteTags` / `normalizeNoteAttachmentSummary` |
| `test/agent/agent_loop_test.dart` | :144-158 区 schemas 断言 51 → **52** 并加 `notes.attachSummary` 进 LLM 请求面断言 |
| `test/agent/tool_registry_test.dart` | `_idsAddedInP1_6 = ['notes.attachSummary']` 新列表、全量断言 51 → **52**、「只增不改」reason 文案扩写 |

### 2.3 main 侧关键口径（当前工作区核对）

| 文件 | 行号与内容 |
|---|---|
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | :15 头注释「notes 5 项」、:22「合计 **63 项**」；⚠️ :12 注释写 todo「6 项」而代码实际 7 项（含 `todo.uncomplete`）——基线口径表已注明注释滞后、代码是对的；重写时一并改真 |
| `cc_helper_app/lib/storage/storage_service.dart` | :155-166 `clearSlots` 恰 12 槽（main/prefs/aiKey/todo/corrupted/notes/habits/sleep/personalMemory/schedule/preferences/weeklySummaries）；:174 `kClearJournalVersion = 6`；:85-88 `storageTrace`（debugPrint，:66 `kStorageTraceEnabled` 门控）；`exportBackup()` 追加键区约 :3041-3066（todo / personalMemory / preferences / weeklySummaries / notes / habits / chat / schedule / sleep 9 键） |
| `cc_helper_app/lib/storage/backup.dart` | :55 `enum ModuleKey` 8 值 |
| `cc_helper_app/lib/core_logic/core/core.dart` | :1264 `coreExportPayload()` 11 键 |
| `cc_helper_app/lib/data_center/data_center_controller.dart` | :724 `noteRow`（合并后分支在其内加 tag 行） |
| `test/agent/agent_loop_test.dart` | :148 `expect(schemas.length, 63)` |
| `test/agent/tool_registry_test.dart` | :83 `expect(registry.tools.length, 63)`；`_idsAddedInP1_1` / `_idsAddedInP1_4` 两列表与「只增不改」测试（main 侧 +26 行） |

### 2.4 口径钉子（census 对账「钉子侧」，合并后必须改到同一实数）

| 钉子 | main 现值 | 分支带的旧值 | 合并后应为 |
|---|---|---|---|
| `test/agent/tool_registry_test.dart` `expect(registry.tools.length, …)`（:83） | 63 | 52（分支同文件） | **64** |
| `test/agent/agent_loop_test.dart` `expect(schemas.length, …)`（:148） | 63 | 52（分支 :144-158 区） | **64** |
| 备份键三处钉子（`tools/census.mjs:165-167` 实读名单：`test/storage/storage_export_clear_queue_test.dart`、`test/storage/chat_history_backup_test.dart`、`test/settings/data_group_export_test.dart`） | 20 | 分支未携带、不冲突 | **20（不变，不许动）**。注：`test/settings/export_channels_test.dart` 另有同值（20 键）断言，但 census 不读它——口径对账员排查钉子时以上列三处为准 |
| 清空槽钉子（`test/storage/clear_journal_test.dart`） | 12 | 同上 | **12（不变，不许动）** |
| `ModuleKey` 钉子（`test/storage/data_clear_module_test.dart`） | 8 | 同上 | **8（不变，不许动）** |

---

## 3. 预期冲突文件及两边各要保留什么（10 个重叠文件）

解冲突原则：**两边都要**。下表「main 侧必须保留」是自 `c914e58` 起 main 加了什么，「分支侧要落位」是该分支在此文件改了什么（均已逐文件看过 diff）。以 git 实际冲突名单为准；无冲突的重叠文件也要按本表自查一遍。

| # | 文件 | main 侧必须保留 | 分支侧要落位 | 合并要点 |
|---|---|---|---|---|
| 1 | `lib/agent/tools/tool_registry_impl.dart` | 头注释 63 项构成（schedule 5 / sleep 5 / habit +2 三行）、`schedule_tools` / `sleep_tools` import 与 `specs()` 两条接线 | 头注释 notes 6 项说明与「合计 52」行 | **必冲突**（同一段注释双方都改）。头注释整体重写为合并后实数：分域 expiry 11 / ledger 6 / **todo 7（修正 main 注释滞后）** / weight 6 / kit 8 / **notes 6** / **habit 9**（或保留 7+2 两行但加总要对）/ alarm 1 / schedule 5 / sleep 5，**合计 64**；specs 与 import 全按 main 保留 |
| 2 | `test/agent/agent_loop_test.dart` | main 侧 +168 行（P1-1 日程、P1-4 睡眠等 schema 断言） | :144-158 区 52 断言 + `notes.attachSummary` 进请求面断言 | **必冲突**（同一断言行双方都改）。`expect(schemas.length, 64)`；两侧断言全保留；注释演进链补「P1-6 +notes.attachSummary」 |
| 3 | `test/agent/tool_registry_test.dart` | `_idsAddedInP1_1` / `_idsAddedInP1_4` 列表、63 断言、「只增不改」测试扩写 | `_idsAddedInP1_6` 列表、52 断言 | **必冲突**。数量断言改 64；三个 `_idsAddedInP1_*` 列表并存；reason 文案把 P1-1 / P1-4 / P1-6 四方拼接 |
| 4 | `lib/storage/envelope.dart` | `StorageKeys` 新键区（schedule / sleep / preferences / weeklySummaries）、`Habit` / `CheckIn` 新字段区、文件尾 +299 行（Schedule / Sleep 信封等） | :349-501 Note 区：三常量、两归一化函数、`Note` 新字段与 `firstLine` / `matchesKeyword` / `matchesQuery`、`toMap` / `fromMap` 接线 | 区域交错可能蹭边。合并后自查 Note 新成员四类齐全（常量 / 函数 / 字段 / 检索方法）且 main 侧键与信封一个不丢；`schemaVersion` 不动 |
| 5 | `lib/storage/storage_service.dart` | 12 槽 `clearSlots`、`kClearJournalVersion = 6`、`exportBackup()` 9 追加键、chat / schedule / sleep 读路径 | `NotesStore._normNote` 注释与 4 行字段接线 | 大概率干净（改动区相距远）。合并后复核：槽表 12、v6、9 追加键、`_normNote` 接 `normalizeNoteTags` / `normalizeNoteAttachmentSummary` |
| 6 | `lib/data_center/data_center_controller.dart` | +221 行（schedule / sleep providers、P1-5 联动 providers 与计数） | `noteRow` 注释 + tag 共 **2 行**（`git diff --numstat c914e58..origin/p1-6-notes-search -- <该文件>` 实测 +2/−0：`noteRow` doc 注释加一行「P1-6：有标签的笔记在行内小标签位展示标签」+ 一行 `tag: note.tags.isEmpty ? null : note.tags.join(' · ')`） | **注释行与 tag 行都要落位**（merge_audit 按分支新增行逐行核对，只补 tag 行会多出一条丢失嫌疑）；落进合并后 `noteRow`（main :724 起）；其余只增不改 |
| 7 | `lib/data_center/dc_writes.dart` | +68 行（`errSchedule*` 9 个 import 与日程原因文案区） | notes import 展开 + `notesReasonText` 四个新 case | import 块并成并集；switch 双方 case 共存；「每条笔记最多 3 个标签。」本批**原样保留**（动态化属 PA-0B-gap） |
| 8 | `lib/data_center/module_form_page.dart` | +352 行（P1-4 / P1-5 表单区多处 hunk） | +186 行（笔记标签编辑区、`_addNoteTag`、hintText、保存带 tags） | 两边都要；分支标签编辑区完整落位，`_addNoteTag` 校验链不被 main 侧区块打断 |
| 9 | `lib/data_center/module_detail_page.dart` | +199 行（P1-4 / P1-5 详情区） | +8 行（详情页标签 / 附件摘要展示，含「不截断」注释） | 两边都要；分支 8 行语义核对 |
| 10 | `lib/data_center/module_list_page.dart` | +138 行（hunk 与分支多处相邻：检索区、chips 区、列表构建区） | +544 行（检索框、标签 chips、关键词+标签+时间三者叠加、「管理标签」入口与整页、`_showNameDialog` / `_delete`） | **最高风险**（双方 hunk 相邻交叠）。两侧 UI 并存；合并后必跑 `notes_tag_filter_test` 与 `note_editor_page_test` |

---

## 4. main 侧自分支基点以来新增、合并后必须保留的键 / 工具 / 槽

| 类别 | 必须保留（main `be345bc` 口径，写单方已实点） |
|---|---|
| 备份键 | 20 键 = `coreExportPayload()` 11 键（`core.dart:1264`）+ `exportBackup()` 追加 9 键（`storage_service.dart` 约 :3041-3066：todo / personalMemory / preferences / weeklySummaries / notes / habits / chat / schedule / sleep）。**P1-6 不加键**：tags / attachmentSummary 随 `notes` 键内条目走 |
| Agent 工具 | 63 项（`tool_registry_impl.dart:22`）：expiry 11、ledger 6、todo 7、weight 6、kit 8、notes 5、habit 9（含 `water_log` / `exercise_log`）、alarm 1、schedule 5、sleep 5。合并后 notes 5 → 6，其余分域不动 |
| 清空槽 | 12 槽（`storage_service.dart:155-166`，顺序见 2.3）。**不变** |
| journal | `kClearJournalVersion = 6`（:174）。**不变** |
| `ModuleKey` | 8 值（`backup.dart:55`）。**不变** |
| 简报 | `briefing.dart` 无改动（Q4 已拍板标签暂不参与）；本批不碰 |

**丢失即打回**：`tools/merge_audit.mjs --branch origin/p1-6-notes-search` 与合并复核员会逐文件核对；以上任何一项在合并后消失，按 README §6.1 第 2-3 步交回冲突解决员。

---

## 5. 分支独有文件（无冲突，落位核对清单）

17 文件 − 10 重叠 = 7 个分支独有改动文件（前 4 个为既有文件、main 侧自 `c914e58` 零改动，应干净合入；合并后内容与 `git show origin/p1-6-notes-search:<路径>` 一致）：

1. `cc_helper_app/lib/agent/commands/notes_commands.dart`（+226 行：标签校验 / 三个新命令 / 四原因码）
2. `cc_helper_app/lib/agent/tools/notes_tools.dart`（+221 行：参数扩展、多词检索、`NotesAttachSummaryTool`）
3. `cc_helper_app/lib/data_center/note_editor_view.dart`（+13 行：编辑器标签与摘要展示）
4. `cc_helper_app/test/data_center/note_editor_page_test.dart`（+12 行适配）
5. `cc_helper_app/test/agent/notes_tags_test.dart`（**新增** 306 行）
6. `cc_helper_app/test/data_center/notes_tag_filter_test.dart`（**新增** 211 行）
7. `cc_helper_app/test/storage/notes_tags_store_test.dart`（**新增** 190 行）

注：设计文档 2.1 写「测试 5 文件」实为 **6** 个（本表 4-7 项；17 文件 = 11 lib + 6 test），合并时以 diff 为准，文档计数问题记总账、不改文档。

---

## 6. 口径重算表（计算过程与前后数字）

**规则**（总则「口径重算规则」）：工具数数各 `*_tools.dart` 中 `specs()` 实例并用 `id:` 交叉核对；备份键 = `coreExportPayload()` 键 + `exportBackup()` 追加键逐个点数；清空槽数 `clearSlots` 列表；journal 看 `kClearJournalVersion`；`ModuleKey` 枚举值单独点数。合并前、合并后各点一次，不照抄任何一边的注释。

| 口径 | 合并前实点（本批开始时） | README 批次预期 | 分支带的旧数字 | 合并后预期 | 计算过程 |
|---|---|---|---|---|---|
| Agent 工具 | 63（PA-0A 合 P1-7 不改注册表，第八章口径 63 → 63） | 64 | 52 | **64** | 63 + 分支恰 1 个新工具 id（`notes.attachSummary`，分支 `NotesTools.specs()` 已含）= 64；分域即 notes 5 → 6，其余九域不动（11+6+7+6+8+6+9+1+5+5 = 64） |
| 备份键 | 20（11 + 9） | 20 | —（分支未写键数） | **20（不变）** | 标签 / 摘要是 `notes` 键内条目字段，不加键；备份信封 `notes` 键原样包含新字段 |
| 清空槽 | 12 | 12 | — | **12（不变）** | 不新增槽；标签 / 摘要随 `notes` 槽一起清 |
| journal 版本 | v6 | v6 | — | **v6（不变）** | 槽表未变，版本不递进 |
| `ModuleKey` | 8 值 | 8 | — | **8（不变）** | 模块数不变；数据中心仍 8 域 |
| 模块数 | 8 | 8 | — | **8（不变）** | 分支只往笔记域页面加功能，不加模块 |

平移说明：若 PA-0A 被跳批，合并前实点仍应为 63（P1-7 不改 agent 注册表）；若实点偏离 63，先停下查清再开工，合并后数字按「合并前实点 + 1」推，并以 `census.mjs` 脚本给定预期为准（README §7.2 跳批自动平移）。**不允许为对上数字改钉子凑数**。

---

## 7. 分步清单（每步一句话，按依赖排序）

1. **合并前实点基线**：按第 6 节规则点数五项口径（工具 / 备份键 / 清空槽 / journal / `ModuleKey`）并记录；与 README 批次顺序预期（63/20/12/v6/8）对不上先停下查清，不开工。
2. **执行合并**：按 README §6.1 由脚本 `git merge --no-ff --no-commit origin/p1-6-notes-search`，记下分支顶端提交（`c040d822`）与实际冲突文件数；预期冲突集中在第 3 节 10 个重叠文件，名单以 git 输出为准。
3. **解冲突（注释与钉子三件）**：`tool_registry_impl.dart` 头注释、`agent_loop_test.dart`、`tool_registry_test.dart` 三处按第 3 节 #1-#3 合并要点处理——双方旧数字（63 与 52）都不保留，统一留到第 5 步按合并后实数改写；main 侧 schedule / sleep 接线与断言、分支侧 attachSummary 断言全部保留。
4. **解冲突（其余 7 个重叠文件）**：按第 3 节 #4-#10 逐文件「两边都要」，`envelope.dart` 解完单独复查 Note 新成员四类齐全，`storage_service.dart` 解完单独复查槽表 / v6 / 9 追加键，`module_list_page.dart` 最后解、解完对照两侧 hunk 清单。
5. **口径重算——注释与钉子层**：`tool_registry_impl.dart` 头注释按合并后真实分域重写（notes 6、todo 7、合计 64，分域加总必须等于 64）；`agent_loop_test.dart:148` 与 `tool_registry_test.dart:83` 改 64（后者含 `_idsAddedInP1_6` 列表与「只增不改」reason 文案）；备份键 / 槽 / journal / `ModuleKey` 相关注释与钉子**一个都不改**（仍 20/12/v6/8）。
6. **落位核对**：第 5 节 7 个分支独有文件逐一确认存在、内容与分支一致（三个新测试文件行数 306/211/190 量级核对）。
7. **合并审计与独立复核**：跑 `node tools/merge_audit.mjs --branch origin/p1-6-notes-search`，按 README §6.1 第 2-3 步关闭全部残留标记与丢失嫌疑（重点核对第 4 节 main 侧清单无丢失）。
8. **门禁**：`npm run analyze:android` → `npm run test:android -- <第 8 节清单>` → `npm run check`（§7.1；修理工轮次与上限按 README）。
9. **口径对账**：`node tools/census.mjs --expect <脚本给定预期>`（PA-0B 预期六键：tools 64、backupKeys 20、clearSlots 12、journalVersion 6、moduleKeys 8、dataCenterModules 8——`census.mjs:213-214` 同时输出 `moduleKeys` 与 `dataCenterModules` 两个键，`--expect` 只比对传入的键，括号仅为速查，**实际以脚本给定预期为准**）；对不上交口径对账员，两轮不符停下等人，不为凑数改钉子。
10. **提交**：`[PA-0B] 合并 p1-6-notes-search：保留双方改动并重算口径`（过提交前守卫），按落地策略推送。

---

## 8. 测试计划

### 8.1 分支带入的测试（原样落位，全跑）

| 测试文件（相对 `cc_helper_app`） | 断言要点 |
|---|---|
| `test/agent/notes_tags_test.dart`（新增 306 行） | add 带标签落库且 query 按标签筛到；add 超 3 个标签如实失败不落库；标签超 10 字 / 重名如实失败；update 整组替换、空数组清空；多词分词 AND（两词都命中才算）；关键词命中标签与附件摘要；关键词 + 标签叠加且回填仍是 countOnly 最小集；attachSummary 追加接续正文不动、超 2000 拒绝原文不动、摘要为空追问一次；renameTag 批量改名与重名拒绝、removeTag 只摘标签笔记保留；100 条笔记多词检索 < 1 秒（:287-288） |
| `test/data_center/notes_tag_filter_test.dart`（新增 211 行） | 关键词检索与对话查询同一口径（多词 AND、命中标签，:86）；标签 chip 与时间 chip 筛选叠加（:110）；管理标签改名后 chip 跟随、删除后筛选回落笔记保留（:138）；编辑页加标签最多 3 个、第 4 个就地报错（:181，本批默认 3 语义不变） |
| `test/storage/notes_tags_store_test.dart`（新增 190 行） | mutate 写 → loadState 读标签与摘要保真（:62）；旧信封无新字段仍读 ok 默认空标签（:89）；脏标签收敛：超 3 截断、超 10 字丢弃、非字符串丢弃、重名去重（:106）；超长摘要截断 2000 码点不判整库损坏（:135）；身份字段仍判损坏（:151）；`Note.matchesQuery` 多词 AND 四字段参与（:171） |
| `test/data_center/note_editor_page_test.dart`（+12 适配） | 既有用例（简洁字段与码点字数、保存失败显示命令层文案并保留输入、脏稿确认、主题滚动溢出）全绿 |

### 8.2 钉子修正的测试（改到合并后实数，断言数字必须与源码实点一致）

| 测试文件 | 断言要点 |
|---|---|
| `test/agent/tool_registry_test.dart` | `registry.tools.length` = **64**；「只增不改」：既有 63 个 id 一个不少、新增恰为 `_idsAddedInP1_6`（`notes.attachSummary`）|
| `test/agent/agent_loop_test.dart` | `expect(schemas.length, 64)`；`notes.attachSummary` 在 LLM 请求面（分支断言）；main 侧 schedule / sleep 等既有断言全部保留并通过 |

### 8.3 回归（两侧断言合并后全绿）

`test/agent/notes_tools_test.dart`、`test/storage/notes_habits_store_test.dart`、`test/agent/outbound_guard_test.dart`（notes.query countOnly 与写类回填最小化的既有断言）——P1-6 改了笔记域工具与存储，这三个既有文件必须仍绿；完整检查 `npm run check` 兜底全量。

### 8.4 定向测试清单（第 8 步 `npm run test:android --` 参数）

`test/agent/tool_registry_test.dart test/agent/agent_loop_test.dart test/agent/notes_tags_test.dart test/agent/notes_tools_test.dart test/agent/outbound_guard_test.dart test/data_center/notes_tag_filter_test.dart test/data_center/note_editor_page_test.dart test/storage/notes_tags_store_test.dart test/storage/notes_habits_store_test.dart`

---

## 9. 行为与边界纪律对照清单（评审员逐条核对）

抄自设计文档 2.4「行为与边界纪律」+ 相关总则纪律，每条给核对手段。合并批的核对目标是**合入的代码仍然满足**；实现级缺口在 PA-0B-gap 补齐的不在本批打回，但要如实标注。

| # | 纪律（原文要点） | 本批核对手段 |
|---|---|---|
| 1 | **写侧非法整次拒绝**：标签非法、超上限、摘要超 2000 码点，任一非法整次拒绝，不静默丢、不截断后写入、不留半条 | `test/agent/notes_tags_test.dart`「超 3 个失败不落库」「超 10 字 / 重名失败」「超 2000 拒绝原文不动」用例；读分支 `notes_commands.dart` `_validateTags`（:369-384）与 `appendAttachmentSummary`（:303-349）在合并后文件中完好 |
| 2 | **读侧脏数据收敛**：标签非法丢弃、摘要超长截断，身份字段不受影响，不判整库损坏 | `test/storage/notes_tags_store_test.dart` :106/:135/:151 三用例；⚠️ 截断**记提示**尚未实现（分支静默截断）——已拍板缺口，PA-0B-gap 补，本批知情保留不打回 |
| 3 | **同一口径**：对话检索与列表页同一份 `Note.matchesQuery`；两入口同因失败 | `test/data_center/notes_tag_filter_test.dart` :86 同口径用例 + `test/storage/notes_tags_store_test.dart` :170 组；打开合并后 `envelope.dart` 确认 `matchesQuery` 只此一份、列表页与 `NotesQueryTool` 都转调它 |
| 4 | **摘要不出网**：附件摘要只存本机；写类回填由 OutboundGuard 最小化 | `test/agent/notes_tags_test.dart`「回填仍是 countOnly 最小集」用例 + `test/agent/outbound_guard_test.dart` 回归；打开 `NotesAttachSummaryTool`（分支 :747-759）确认 `isWrite: true` 与 `kOutboundPolicyFull` 注释未丢 |
| 5 | **派生标题不落库**：首行标题读侧派生、与摘要无关 | `Note.firstLine`（分支 envelope.dart）合并后在位；store 测试保真用例覆盖标题不受摘要影响 |
| 6 | **不可逆操作先确认**（总则 OV-6）：批量改笔记前用户亲手确认 | 删除标签走 `showStrongConfirm`（分支 module_list_page.dart :2119-2136，`confirmButtonKey: Key('dc-note-tag-delete-confirm')`）——合并后在位；⚠️ 改名**无强确认**是已拍板 Q5 缺口，PA-0B-gap 补，本批知情保留不打回 |
| 7 | **口径如实**（总则）：注释、钉子、源码、census 四边一致 | 第 5 步产物对照第 6 节口径重算表；`tools/census.mjs` 通过（64/20/12/v6/8） |
| 8 | **明确不做项不越界**：无标签 agent 工具、无独立注册表、简报不动、键 / 槽 / journal / 模块不变 | 对照 1.3 节逐条检查合并 diff：新工具 id 仅 `notes.attachSummary` 1 个、无 `notes.tag.*`、`briefing.dart` 无改动、`backup.dart` / `clearSlots` / `kClearJournalVersion` / `ModuleKey` 无变化 |

---

## 10. 验收对照（设计文档第七章逐条映射）

第七章没有独立的「验收标准」小节（2.1-2.10 中无此节）；本表以 **2.2「目标」三条 + 测试自带的验收性用例 + 合并批附加口径**为验收口径逐条映射，此口径已如实注明。

| 验收口径（原文要点） | 本批验证手段 | 缺口批关联 |
|---|---|---|
| 目标 1：笔记可全文检索，对话与列表页同一口径，多词 AND，命中标题 / 正文 / 标签 / 附件摘要 | `notes_tags_test.dart` 检索组（:143-195）+ `notes_tag_filter_test.dart` :86 + `notes_tags_store_test.dart` :170 组 | 无（分支已实现） |
| 目标 2：笔记可打标签，每条上限（默认 3）、每个 1-10 字，可改名 / 删除（批量），无独立注册表 | `notes_tags_test.dart` 标签组（:66-142）与 `renameTag` / `removeTag` 组（:245-285）；上限做成设置项**不在本批**（分支写死 3，Q2 属 PA-0B-gap） | Q2（PA-0B-gap） |
| 目标 3：附件文字追加为摘要，只追加不改正文，上限 2000 码点超限整次拒绝 | `notes_tags_test.dart` attachSummary 组（:197-243） | 无 |
| 100 条笔记检索秒回（测试组注释「P1-6 验收：100 条内秒回」） | `notes_tags_test.dart` :287-288 性能用例 | 无 |
| 读写不对称如实保留并列（2.6），统一方案属后续 | 打开合并后 `envelope.dart` `normalizeNoteAttachmentSummary`（截断）与 `notes_commands.dart` `appendAttachmentSummary`（拒绝）两侧并存 | Q1 方案 A（PA-0B-gap） |
| （合并批附加）口径与契约：工具 64 / 备份键 20 / 清空槽 12 / journal v6 / `ModuleKey` 8；`notes.attachSummary` 进注册表与 LLM 请求面 | 第 5、7、9 步 + `tools/census.mjs` + 8.2 节两处钉子测试 | 无 |
| （合并批附加）数据中心可用：列表页检索 / 筛选 / 管理标签、编辑器标签编辑、详情展示 | `notes_tag_filter_test.dart` 全部 widget 用例 + `note_editor_page_test.dart` 回归 | Q5 改名强确认（PA-0B-gap） |

---

## 11. 风险与待定项

1. **`module_list_page.dart` 双侧改动大（最高风险）**：分支 +544 行 × main +138 行，且 hunk 在检索区 / chips 区 / 列表构建区多处相邻交叠；文本合并干净也可能语义错位。对策：该文件最后解，解完对照两侧 hunk 清单逐块自查，再跑 `notes_tag_filter_test` + `note_editor_page_test` 两件 widget 测试。
2. **`module_form_page.dart` 本批与 PA-0B-gap 先后都动**：合并保持分支标签编辑区完整即可；gap 批改 `_addNoteTag` 上限文案与 hintText 时以符号定位，不依赖本批行号。
3. **`envelope.dart` 双侧区域交错**：main 侧 `Habit` / `CheckIn` 字段区（约 :437-523）与分支 Note 区（:349-501）相邻，可能蹭边冲突；解完按 2.2 分支侧符号表逐项核对 Note 新成员无缺漏。
4. **头注释滞后注释要一并修真**：main 侧头注释 todo 写「6 项」实际 7 项（基线口径表注明）；重写后分域加总必须等于 64，否则 census「分域注释 vs 实数」会再次漂移。
5. **三处已拍板缺口知情保留**（Q1 截断静默 / Q2 上限写死 / Q5 改名无强确认）：评审不得当合并缺陷打回，但要确认 PA-0B-gap 工单覆盖（该单已另写）。
6. **设计文档过期点（只记录，不改文档）**：2.1「测试 5 文件」实为 6；2.9 rebase 目标 `be345bc` 过期且本工作流无 rebase 步骤；2.8 的 63 → 64 在 PA-0A 后仍成立（P1-7 不改 agent 注册表，第八章口径 63 → 63），但若出现跳批以合并前实点平移为准。收尾批 PA-4A 文档同步时统一处理。
7. **性能用例环境波动**：`notes_tags_test.dart` :287-288「100 条 < 1 秒」在慢机器上可能波动；不预改断言，若门禁失败按 README §7.1 修理工流程处理并留痕。
8. **census 预期以脚本为准**：脚本给定预期与本单第 6 节不一致（跳批平移）时以脚本为准；不允许为凑数改钉子（README §7.2 明令）。
