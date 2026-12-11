# PA-0C 合并工单：合入分支 `p1-8-multi-session`（第九章 P1-8 多会话对话 + 上下文可见裁剪）

- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第九章（1341–1503 行）、「总则」（10–53 行）、「基线口径表」（54–66 行）、附录口径汇总（1504–1517 行）。
- 分支事实（本次实测核对）：单提交 `1add7d73`「[P1-8] 对话多会话 + 上下文裁剪可见化」，`git diff --stat main...origin/p1-8-multi-session` = 14 文件 +1944/−38；merge-base = `c914e585`（与文档章首「基线旧 main c914e58」一致）；**当前 main = `56c26512`**（文档 4.9 写的 `be345bc` 已过期，`git rev-parse --short main` 实测，复核实测相同）。
- 依赖声明：按 README §4 批次表（`README.md:85–100` 实测），本批 PA-0C（合并 `p1-8-multi-session`）之前先行合入 PA-0A（`p1-7-toolbox-converge`，第八章 P1-7）与 PA-0B（`p1-6-notes-search`，第七章 P1-6）——原指派 dependsOn 的「7、8」即第七、八章两个先行合入；与设计文档附录 1504 行合入顺序 P1-7 → P1-6 → P1-8 一致。先行批次未完成时本工单不得开始；若出现跳批，合入前按实际工作分支以 `tools/census.mjs` 实测平移预期，并在提交正文注明。
- 合并流程依据（工单总审 P4）：README §6.1（`README.md:127–133`）——脚本执行 `git fetch` + `git merge --no-ff --no-commit origin/<分支>` 合入工作分支，冲突解决员只改文件、不做任何 git 写操作，全程**无 rebase**、不改写分支提交；提交标题 `[PA-xx] …：保留双方改动并重算口径`，推送为快进 `git push origin HEAD:main`（README §7.4，`README.md:205–209`）。
- 本章没有独立的「验收标准」小节（第九章结构为 4.1 背景与现状 / 4.2 目标 / 4.3 功能需求 / 4.4 行为与边界纪律 / 4.5 明确不做项 / 4.6 已知缺口 / 4.7 衔接点 / 4.8 口径变化 / 4.9 冲突风险 / 4.10 开放问题）。本工单的「验收对照」（§9）以 4.2 目标与 4.3 功能需求充当验收项来源，如实映射，不另行编造验收条目。
- 文中分支行号均为 `origin/p1-8-multi-session` 提交内行号（本次 `git show` 逐一核对）；合并解冲突后行号必然漂移，施工与评审一律以符号名为准，行号仅作定位起点。

## 1. 目标与范围

**目标：** 按 README §6.1 合并批次固定流程，把分支 `p1-8-multi-session` 合入当前工作分支 `feat/personal-agent-2026-12`（脚本 `git merge --no-ff --no-commit`；冲突解决员只改文件，全程无 rebase、不改写分支提交），保留分支全部功能与测试：

1. 多会话与归档口：`ChatHistoryArchiver`（`archiveCurrent` / `listArchives` / `loadArchive`）、`ChatSessionSummary`、`deriveArchiveTitle`，内存源与持久化源双实现；「归档 ≠ 删除」。
2. 上下文可见裁剪：`context_window.dart` 新文件（`kContextWindowMaxEntries=12`、`estimateTokens`、`ContextWindowReport`、`ChatHistoryStats`）；`_buildRequest` 具名裁剪并在 `OutboundGuard.verify` 之后把报告记入 `ChatState.contextReport`。
3. 新开话题：`start_new_topic.dart` 新文件（强确认常量、`hasInFlightChatTurn` 双重拦截、`NewTopicOutcome`、语音先失效、草稿保留）。
4. 归档列表页与只读查看页；设置页「对话」组四行；对话页输入区上方超限提示行；归档存储键与索引键；725 行测试 `chat_multi_session_test.dart`（U1–U10 / W1–W7）。

**明确不做项（越界即停）：**

- **不做 PA-0C-gap 的三个已定缺口**：窗口档位设置（Q1）、删除归档入口（Q3）、归档超 50 个提示（Q2）——分支没有这些代码（本次 `git grep` 复核：`deleteArchive|removeArchive` 与「50/上限」相关逻辑在分支 lib/test 无命中），本工单只合分支已有代码，缺口由 PA-0C-gap 单独施工。
- **不做归档备份**（`chat.archives` 键）：归属第一章 P0-C / PA-3A 段二，本章不顺手做（设计 4.6；文档 1445 行不做项第一行仍有效）。`exportBackup()` 与 `coreExportPayload()` 一行不改。
- **不做归档恢复 / 继续对话**（Q4 已定不提供）、**不做多会话并行 / 会话间切换**（文档 1449 行）、**不做 token 精确计量**（文档 1450 行）。
- **不新增 Agent 工具、清空槽、备份键，不动 journal 版本与 `ModuleKey`**（本章口径 63/20/12/v6/8 全不变，见 §7）。
- **不改任何功能文案**：分支文案已按文档 4.3.5 逐字落地，合入不改一字（档位相关文案改动属 PA-0C-gap）。
- 不重构分支重写区（`chat_history.dart` 153–737 行区域以「分支结构 + main 侧补丁」为合并结果，不借机换写法）。

## 2. 涉及文件清单

分支 14 文件（`git diff --stat main...origin/p1-8-multi-session` 与核对清单一致），合入后均落在 main 上：

| 类型 | 路径 | 内容（符号名） |
|---|---|---|
| 新增 | `cc_helper_app/lib/agent/context_window.dart` | `kContextWindowMaxEntries`（分支 :20，=12）、`estimateTokens`（:23–39）、`ContextWindowReport`（:42–68，含派生 `dropped`/`truncated`）、`ChatHistoryStats`（:71–89） |
| 新增 | `cc_helper_app/lib/chat/start_new_topic.dart` | `kNewTopicTitle`（:33）、`kNewTopicScopeLines`（:36–40）、`kNewTopicConfirmLabel`（:43）、`NewTopicOutcome`（:46–58）、`NewTopicResult`（:61–70）、`hasInFlightChatTurn`（:77–83）、`startNewTopic`（:94–127） |
| 新增 | `cc_helper_app/lib/chat/chat_archives_page.dart` | `formatArchiveTime`（:24）、`ChatArchivesPage`（:32） |
| 新增 | `cc_helper_app/lib/chat/chat_archive_view_page.dart` | `ChatArchiveViewPage`（:28；文件头明写「只读：没有输入区、没有重试 / 放弃、没有卡片动作」:7–11） |
| 新增 | `cc_helper_app/test/chat/chat_multi_session_test.dart` | 725 行，12 个 group：U1 token 粗估（:194）、U2 归档标题（:206）、U3 摘要 JSON 往返（:244）、U4-U7 持久化归档（:268）、U8 内存实现（:358）、U9 坏档报错（:392）、U10 裁剪报告（:425）、W1 设置页对话组（:446）、W2/W3/W4 新开话题（:472）、W5 已归档查看（:550）、W6 裁剪可见化（:615）、W7 在途挡下（:670） |
| 修改 | `cc_helper_app/lib/agent/chat_history.dart` | 分支 153–737 行区域重写：`ChatSessionSummary`（:168，`fromJson` :203–226 坏行返 null）、`deriveArchiveTitle`（:229–246，:245 `runes.take(20)`）、`ChatHistoryArchiver`（:254–271）、`ChatHistoryStatsSource`（:273–280）、两源实现归档口（内存 :331–380、持久化 :752 起；串行写链 :429、`_archiveSeq` :301/:432）、索引编码 `_encodeIndex`（:919–927，实际含 `updatedAt` 字段） |
| 修改 | `cc_helper_app/lib/chat/chat_controller.dart` | 新增 `chatHistoryStatsProvider`（分支 :168）、`chatArchivesProvider`（:180）；`_buildRequest` 裁剪改用 `kContextWindowMaxEntries`（:1136–1140）并在 `OutboundGuard.verify` 后记 `contextReport`（:1264–1281） |
| 修改 | `cc_helper_app/lib/chat/chat_state.dart` | 加 `contextReport` 字段（分支 :170 构造参数、:212–217 字段、:241 copyWith） |
| 修改 | `cc_helper_app/lib/chat/chat_page.dart` | 输入区上方超限提示行（分支 :455–467，`Key('chat-context-truncated-hint')`，不超限不占位） |
| 修改 | `cc_helper_app/lib/chat/clear_chat_history.dart` | `kClearChatScopeLines` 加第四行「不会被清掉：已归档的话题…」（分支 :35）；私有 `_resetChatStream` 公开为 `resetChatStreamAfterHistoryChange`（分支 :129，供 `start_new_topic.dart` 共用） |
| 修改 | `cc_helper_app/lib/settings/settings_page.dart` | build 插 `_chatGroup`（分支 :194，位于 `_dataGroup` 之后、`_aboutGroup` 之前）；`_chatGroup` 四行（分支 :1083–1148：新开话题 / 已归档的话题 / 对话历史 / 最近一次发送，文案与文档 4.3.5 逐字一致）+ `_startNewTopic` / `_openArchives` |
| 修改 | `cc_helper_app/lib/storage/envelope.dart` | `chatArchiveIndex = 'shelf-life-manager-v1_chat_archives'`（分支 :297）、`chatArchiveKey(id) = '$chat.archive.$id'`（:308）及 P0-5 备份口径注释（:299–307） |
| 修改 | `cc_helper_app/test/settings/settings_test.dart` | 分支改分组清单（加「对话」）与「八→九分组」文字；视口行分支未动（main 已改 4600） |
| 修改 | `cc_helper_app/test/settings/settings_widget_gallery_entry_test.dart` | 分支基于旧 main 十组口径改动（见 §8 风险 1，合入时须修正计数） |

文档同步：`docs/android/requirements/personal-agent-design-2026-12-10.md`（§6 步骤 11）。

## 3. 预期冲突文件及两边各要保留什么（合并工单附加段）

复核实测的冲突假设（anchor-13 部分成立，以复核证据为准）：`git diff c914e58...HEAD -- cc_helper_app/lib/agent/chat_history.dart` 共四个 hunk，其中 `@@ -209` 区（`InMemoryChatHistorySource` 区注释，备份口径改 20 键）与 `@@ -513,6 +518,51` 区（`PersistedChatHistorySource` 新增 `restoreFromBackup`，HEAD :535）落在分支 153–737 重写范围内——冲突假设成立。`settings_page.dart` main 侧实际为 **+268/−28**（`git diff --numstat c914e58...main -- settings_page.dart` 实测；文档 4.9 写「+296 行」是 `--stat` 含删除的总数，工单按实测数写）。

| 文件（预期冲突度） | main 侧改动（必须保留） | 分支侧改动（必须保留） | 合并要点 |
|---|---|---|---|
| `lib/agent/chat_history.dart`（高） | `PersistedChatHistorySource.restoreFromBackup`（HEAD :535，P0-5 恢复链）及 `import '../storage/chat_backup.dart'`（HEAD :26）；InMemory 区注释的 20 键备份口径 | 153–737 重写：归档口 / 统计口 / 摘要 / 标题推导 / 两源实现 / `_encodeIndex` | 逐 hunk「两边都要」：分支结构保留，main 的 `restoreFromBackup` 与 import 移植进分支重写后的 `PersistedChatHistorySource`；注意分支注释里有过期「12 键」计数（分支 :383），按 §7 重算结果改写 |
| `lib/chat/chat_controller.dart`（高） | P1-5 联动整块（+164 行）：`crossDomainLinkStoreProvider`（HEAD :182）、briefing `extrasProvider`（HEAD :2493）、两处 `links:` 注入（:2478/:2566） | `chatHistoryStatsProvider` / `chatArchivesProvider`（分支 :164–188，插在 `chatHistoryProvider` :160 之后）；`_buildRequest` 具名裁剪（:1136–1140）与 `contextReport` 记入（:1264–1281） | 两块改动分属不同区域，逐块保留；`_buildRequest` 区域若文本冲突，以「main 的 P1-5 逻辑一行不丢 + 分支的具名上限与报告记入」为准手工合 |
| `lib/settings/settings_page.dart`（高） | `_crossDomainGroup`（HEAD :722，build :234）等跨域联动改动（+268/−28） | `_chatGroup`（分支 :1083–1148）与 build 插行（分支 :194） | 合并后 build 顺序：…→ `_dataGroup` → `_chatGroup` → `_aboutGroup`（`_crossDomainGroup` 仍在 `_dataGroup` 之前，分支未动它）；HEAD :1252–1258 的「清空对话历史」行（数据组内，M8/AD-044）保持原位 |
| `lib/storage/envelope.dart`（中） | main +352 行，恰好重写了 `StorageKeys.chat` 邻近注释（HEAD :303 `chat = 'shelf-life-manager-v1_chat'`） | 紧邻 `chat` 键插入 `chatArchiveIndex`（分支 :297）与 `chatArchiveKey`（:308）及注释（:292–307） | main 的新注释保留，分支两键插在其后；分支 :285 的过期「12 键（11 键源 + todo）」计数按 §7 重算结果改写 |
| `lib/chat/chat_page.dart`（中） | main +14 行 | 输入区上方超限提示行（分支 :455–467，+20 行） | 同区域小改，逐行手工合 |
| `lib/chat/clear_chat_history.dart`（中） | main +6 行 | `kClearChatScopeLines` 四行（分支 :30–37）与 `resetChatStreamAfterHistoryChange` 公开（分支 :127–129） | main 改动保留，分支两处落下 |
| `test/settings/settings_widget_gallery_entry_test.dart`（高，双方改同一批行） | 十一组口径：`hasLength(11)`（HEAD :81，含跨域联动）、清单跨域联动在「通知」后、`entryRow = groups[6]` 取「桌面小组件」null 独立卡（HEAD :84–97 实测清单与索引） | 基于旧 main 十组口径：`hasLength(11)`（分支 :82，清单缺「跨域联动」）、清单加「对话」（:93）、`entryRow = groups[5]`（:98） | **两边直接取哪个都不对**：合并后正确值为 `hasLength(12)`、清单 = HEAD 清单 + 「对话」（`_chatGroup` 落在 `_dataGroup` 与 `_aboutGroup` 之间，见分支 build :193–195）；「对话」插在 null 卡**之后**，故 `entryRow` 索引**仍为 `groups[6]` 不变**（桌面小组件卡位置不受影响——合并工单核对清单写的「groups[7]」经本次实测不成立，以此为准） |
| `test/settings/settings_test.dart`（低，同文件异 hunk） | 视口 3400→4600（HEAD :253，P1-5 注释 :252） | 分组清单加「对话」、注释与 reason「八→九分组」文字 | 视口行分支未动，自动取 main 的 4600；清单合并为 main 清单 + 「对话」；「八分组 / 九分组」字样按合并后实际组数改写；加组后页面更高，4600 是否仍盖得住末组跑测试实测，盖不住再调 |

## 4. main 侧自分支基点（`c914e585`）以来新增、合入时必须保留的键 / 工具 / 槽

分支基于旧 main `c914e585`，其内的旧计数注释全部过期；合入时逐项对照，一项都不许被分支内容覆盖：

| 口径 | main 实测值 | 核对位置（本次已打开核对） |
|---|---|---|
| Agent 工具 | 63 个（分布 expiry 11 / ledger 6 / todo 7 / weight 6 / kit 8 / notes 5 / habit 9 / alarm 1 / schedule 5 / sleep 5） | 各 `*_tools.dart` 的 `id:`（核对与复核实测一致；`tool_registry_impl.dart` 头注释「todo 6 项」滞后，代码 7 项为准） |
| 备份键 | 20 = `coreExportPayload()` 11 键 + `exportBackup()` 追加 9 键 | `lib/core_logic/core/core.dart:1264`（11 键 :1266–1280）；`lib/storage/storage_service.dart` 追加区 :3045 起（`todo`/`personalMemory`/`preferences`/`weeklySummaries`/`notes`/`habits`/`chat`/`schedule`/`sleep`，`payload['chat']` 在 :3060） |
| 清空槽 | 12 槽（main/prefs/aiKey/todo/corrupted/notes/habits/sleep/personalMemory/schedule/preferences/weeklySummaries） | `lib/storage/storage_service.dart:154–166` |
| journal | v6 | `lib/storage/storage_service.dart:174` `kClearJournalVersion = 6` |
| `ModuleKey` | 8 值（ledger/completedTodos/items/weights/notes/habits/schedule/sleep） | `lib/storage/backup.dart:55–79` |
| `StorageKeys.chat` | `'shelf-life-manager-v1_chat'`（P1-8 归档键的前缀来源，键名一字不改） | `lib/storage/envelope.dart:303` |
| P0-5 对话备份 | 只读 `[chat]` 一键：500 条 / 512 KiB 上限、`sanitizeChatBackupEnvelope` | `lib/storage/chat_backup.dart:59/:62/:136`；`storage_service.dart:2992` 读 `StorageKeys.chat` |
| P1-5 联动 | `crossDomainLinkStoreProvider`（chat_controller :182）、briefing `extrasProvider`（:2493）、`_crossDomainGroup`（settings_page :722） | 与分支 Provider / 对话组相邻或同文件，逐块保留 |
| P0-5 恢复 | `PersistedChatHistorySource.restoreFromBackup`（chat_history :535）+ `chat_backup.dart` import（:26） | 落在分支重写区内，移植进合并结果 |
| 静默魔法数（本批要消掉的旧口径） | D-AF2-01 注释（chat_controller :1088）与硬编码 12（:1118–1120） | 被分支 :1136–1140 具名裁剪替换——这是本批的目的，删除属预期，不算丢失 |

## 5. 分步清单（按依赖排序）

1. **前置盘点**：确认 PA-0A、PA-0B 已按 README §4 批次表顺序完成合入；记录合入前工作分支 HEAD 与六项口径实测数（§7 重算表「合入前」行，按批次表预期 64 / 20 / 12 / v6 / 8 / 8；写单时点 main HEAD 实测 `56c26512`，施工时以实测为准）；确认工作区干净、无未合入的本项目改动。
2. **执行合并（脚本，README §6.1 第 1 步）**：`git fetch origin p1-8-multi-session` + `git merge --no-ff --no-commit origin/p1-8-multi-session` 合入当前工作分支（退出码 0 / 1 都算开始成功，记下分支顶端提交 `1add7d73` 与冲突文件数）；本工作流全程无 rebase、不改写分支提交；冲突文件应落在 §3 表内，出现表外冲突文件时停下核对来源，不盲目取一边。
3. **解 `chat_history.dart` 冲突**（冲突解决员只改工作区文件、不做任何 git 写操作，README §6.1 第 2 步；以下步骤 3–8 同此纪律）：以分支重写结构为骨架，移植 main 的 `restoreFromBackup` 与 `chat_backup.dart` import 进 `PersistedChatHistorySource`；归档口 / 统计口 / 摘要 / 标题推导逐符号与 §2 清单对点确认存在。
4. **解 `chat_controller.dart` 冲突**：保留 main P1-5 全部符号（§4 行），落下分支两个 Provider 与 `_buildRequest` 两处改动；确认 `cancelPendingVoiceSubmissions`（HEAD :683）原样在位。
5. **解 `settings_page.dart` 冲突**：合并后 build 顺序为 …`_crossDomainGroup`…`_dataGroup` → `_chatGroup` → `_aboutGroup`；`_chatGroup` 四行文案与文档 4.3.5 逐字对照（含「读不出来」不伪装 0 条）。
6. **解 `envelope.dart` / `chat_page.dart` / `clear_chat_history.dart` 冲突**：按 §3 表逐文件合；`chatArchiveIndex` 与 `chatArchiveKey` 落在 main 版 `chat` 键注释之后。
7. **解两个设置测试冲突并修正分支过期计数**：`settings_widget_gallery_entry_test.dart` 直接改到合并后正确值（`hasLength(12)`、清单含「跨域联动」+「对话」、「对话」位于「数据」与「隐私与关于」之间、`entryRow` 仍为 `groups[6]`）；`settings_test.dart` 清单加「对话」、注释/reason 按实际组数改写、视口沿用 main 4600 并实测是否够高。
8. **改写过期计数注释**：`envelope.dart` 分支 :285「12 键（11 键源 + todo）」与 `chat_history.dart` 分支 :383「不进 12 键备份」按 §7 重算结果改写为当前口径（注释滞后不改行为，但总则口径纪律要求同步）。
9. **跑测试**：`chat_multi_session_test.dart`（12 组全绿）+ 两个设置测试 + 对话 / 存储 / 设置相关既有回归（§6 测试计划）。
10. **口径重算**：按 §7 重算表实测六项口径（`census.mjs` 六键：tools / backupKeys / clearSlots / journalVersion / moduleKeys / dataCenterModules），与「合入前」行对照，结果写进提交正文（README §7.4：正文带评审留痕路径）；有变化即停下查明原因，不带疑点合入。
11. **文档同步**（`docs/android/requirements/personal-agent-design-2026-12-10.md`；属**随批改的内容性修正**——工单总审 P8 统一口径：已拍板做项移出不做项表、拍板表述随正文对齐属随批改；**数字回填与全文口径对齐**含其他章过期数字与附录三，统一归收尾批 PA-4A，README.md:4 设计文档运行期冻结）：① 4.5 不做项表移出「归档话题的删除入口」（1446 行）与「上下文窗口上限的设置开关」（1448 行）两行——行名与理由相反（核对 contradiction-1、复核成立），两条已由 Q3 / Q1 拍板为做项，移出并注明归属 PA-0C-gap；② 4.3.3 入口位置（1405 行）按 Q5 已定改写为「设置页对话组是唯一入口」（工单评审员 P3：**同批一并改写** `start_new_topic.dart` 文件头分支 :20–21 的「主控默认，待用户裁决」注释为 Q5 已定口径——该注释是代码注释非 UI 功能文案，不在 §1「不改任何功能文案」约束内，与步骤 8 改写过期计数注释同类）；③ 4.3.1 索引内容（1380 行）补记实际结构含 `updatedAt` 字段（`_encodeIndex` 分支 :919–927 实测）；④ 4.9 合入步骤句（1489 行「先 rebase 到当前 main `be345bc` 再解冲突；……确认无误后推分支、开 Draft PR、审完再合 main」）**整句随批改写**为本批实际流程——`git fetch` + `git merge --no-ff --no-commit` 合入工作分支、全程无 rebase、合并提交后按落地策略快进推送（README §6.1 / §7.4），并把其中的过期指针 `be345bc` 一并更新（工单评审员 P1：只换指针会让过期流程显得可信，故整句改写）；⑤ 章首与 4.7 的行数 / 行号表述按合入后实际复核。
12. **复核、提交与推送（README §6.1 第 3–5 步）**：合并复核员用只读 git 命令抽查冲突文件与重叠文件、从代码独立数一遍口径；门禁与口径对账由脚本执行（README §7.1 / §7.2，`census.mjs --expect` 按 §7 重算表回填**全部六键**，含 `dataCenterModules: 8`——`--expect` 只比对传入的键，漏传则不进比对，工单评审员 P2）；通过后由脚本完成合并提交（标题 `[PA-0C] …：保留双方改动并重算口径`，正文附口径重算表与冲突解决说明——每个 §3 文件一行「保留了什么」）并按落地策略推送（快进 `git push origin HEAD:main`，README §7.4）；合入后的口径增量记进提交正文与总账，设计文档的数字回填与全文口径对齐归 PA-4A（见步骤 11）。

## 6. 测试计划

测试文件相对 `cc_helper_app/`。分支自带测试是本批的验收主体，全部为**有效断言**（expect/finds 断言，本次抽查 `chat_multi_session_test.dart` 各组均有具体断言）。

| 步骤 | 测试文件 | 断言要点 |
|---|---|---|
| 3–4 | `test/chat/chat_multi_session_test.dart` U1–U10 | U1 `estimateTokens`：空串 0、中文约 1.5 字 1 token、英文约 4 字符 1 token；U2 标题推导：首条用户消息、空白折叠、超 20 字按 runes 截断；U3 摘要 JSON 往返、非法行返 null；U4-U7 归档后活动键清空、归档键与索引落盘、读回原样、空会话返 null 非失败、两次归档最新在前、清空不碰归档键、stats 与盘上一致；U8 内存实现归档往返；U9 活动档损坏归档抛错且旧对话原样保留、索引损坏 `listArchives` 抛错不伪装「没有归档」；U10 `dropped`/`truncated` 派生 |
| 3–5 | `test/chat/chat_multi_session_test.dart` W1–W7 | W1 设置页「对话」组四行与文案；W2/W3/W4 新开话题流程（强确认 → 归档 → 内存流重置、草稿保留、失败保留旧对话）；W5 已归档话题只读查看；W6 裁剪可见化（对话页提示行超限才出现）；W7 在途轮次挡下新开话题 |
| 7 | `test/settings/settings_widget_gallery_entry_test.dart` | `hasLength(12)`（合并后十二组）；组清单含「跨域联动」与「对话」且顺序正确（「对话」在「数据」后、「隐私与关于」前）；`entryRow = groups[6]` 仍取到「桌面小组件」null 独立卡（索引不变的实测依据见 §3 表） |
| 7 | `test/settings/settings_test.dart` | 高视口（4600，不够再调）下全部分组一次渲染，逐组 `findsOneWidget`，清单含「对话」；密钥行「未配置」等首屏断言不变 |
| 9（回归） | 既有对话 / 存储 / 设置测试 | `clear_chat_history` 相关、`chat_backup` 相关（P0-5 的 500 条 / 512 KiB 口径断言不变）、`storage_export_clear_queue_test.dart`、其余 main 既有测试不改断言全绿；发现断言过期的测试只允许「按合并后事实修正期望值 + 注明原因」，不许删断言 |
| 11–12（人工） | 设计文档（内容性修正）与提交正文 | §7 重算表逐格填实测数（进提交正文与总账，README §7.4）；文档同步五项（步骤 11，属随批改的内容性修正）逐项落实 |

## 7. 口径变化（计算过程与前后数字）

**本批六项口径全部不变**（与设计 4.8、附录 1512 行一致；第六项 `DataCenterModule` 见下方重算表）；分支不新增任何工具 / 备份键 / 清空槽，不改 journal 与 `ModuleKey`。合入前基线按 README §4 批次表（`README.md:85–100`）为 PA-0B 合入后的 **64 / 20 / 12 / v6 / 8 / 8**（64 含 PA-0B 的 `notes.attachSummary`）；跳批或重排时以 `tools/census.mjs` 实测平移，不照抄本表。

| 时点 | 工具 | 备份键 | 清空槽 | journal | `ModuleKey` | `DataCenterModule` |
|---|---|---|---|---|---|---|
| 文档基线（be345bc） | 63 | 20 | 12 | v6 | 8 | 8 |
| 合入前工作分支（README §4 批次表 PA-0B 后；跳批以 census 实测平移） | 64 | 20 | 12 | v6 | 8 | 8 |
| 本批合入后 | 前值不变（**64**） | **20** | **12** | **v6** | **8** | **8** |

**重算方法（总则 37–42 行，每步合入必做）：**

- 工具：数各 `*_tools.dart` `specs()` 实例数并用 `id: '…'` 交叉核对（本次实测 63，分布见 §4 表）。
- 备份键：`coreExportPayload()`（`core.dart:1264`）逐键点数 11 + `exportBackup()`（定义 `storage_service.dart:2911`，追加键区 :3045 起）逐键点数 9 = 20；`ledgerBudget`、`crossDomainLinks`、`chat.archives` 都不在。
- 清空槽：`clearSlots`（`storage_service.dart:154`）逐个点数 = 12；journal 看 `kClearJournalVersion`（:174）= 6；`ModuleKey` 数 `backup.dart:55` 枚举值 = 8。
- 新增的归档存储键 `chatArchiveIndex` / `chatArchiveKey(id)` 是**独立存储键**：不属主信封、不进导出备份、不新增清空槽，因此不进上表任何口径（与 `StorageKeys.chat` 同性质）。

**口径重算表（合入时按此表实测回填；六项对应 `census.mjs` 输出六键——本次运行 `node tools/census.mjs` 实测输出 `{"tools":63,"backupKeys":20,"clearSlots":12,"journalVersion":6,"moduleKeys":8,"dataCenterModules":8}`，`dataCenterModules` 为第六键，工单评审员 P2）：**

| 口径 | 合入前实测 | 合入后实测 | 变化 |
|---|---|---|---|
| 工具（`tools`） | （实测填写，按批次表应为 64） | 同前值 | 0 |
| 备份键（`backupKeys`） | （实测，应为 20） | 20 | 0 |
| 清空槽（`clearSlots`） | （实测，应为 12） | 12 | 0 |
| journal（`journalVersion`） | （实测，应为 v6） | v6 | 0 |
| `ModuleKey`（`moduleKeys`） | （实测，应为 8） | 8 | 0 |
| `DataCenterModule`（`dataCenterModules`） | （实测，应为 8；基线口径表 :62「数据中心 DataCenterModule 与清空口径 ModuleKey 均为 8 值」） | 8 | 0 |

## 8. 风险与待定项

1. **分支测试计数过期（staleCounts）及其修正**：分支对 `settings_widget_gallery_entry_test.dart` 的改动基于旧 main 十组口径——写「共十一组」且清单缺「跨域联动」、条目索引 `groups[5]`；main 当前已是十一组（含跨域联动）。合并后正确值为十二组、`entryRow` 仍取 `groups[6]`——**核对清单给的「合并后 groups[7]」经本次实测修正**：HEAD 清单（:84–96）中 null 桌面小组件卡在 index 6，「对话」组插在「数据」与「隐私与关于」之间（分支 build :193–195 实证），位于 null 卡之后，故 null 卡索引不变。不能取分支原样也不能取 main 原样，按步骤 7 直接改到合并后值。其余计数核对无过期（核对与复核实测一致）。
2. **文档矛盾四处（复核全部成立 / 部分成立）的处理**：contradiction-1（4.5 表混入两行已拍板做项）→ 步骤 11-① 移出，做项归 PA-0C-gap；contradiction-2（Q1「改上限只改 `kContextWindowMaxEntries` 一处」与三档互斥、档位键未定）→ 本批不涉及代码，PA-0C-gap 施工时自补口径；contradiction-3（4.3.3 未随 Q5 更新）→ 步骤 11-② 按 Q5 改写；contradiction-4（索引漏列 `updatedAt`）→ 步骤 11-③ 补记，不影响施工。
3. **行号漂移**：本工单引用的 HEAD / 分支行号在合入后全部失效（`chat_history.dart` 重写区尤甚）；PA-0C-gap 与 PA-3A 段二引用的 `restoreFromBackup`（HEAD :535）、归档文案（分支 :1092/:1109）等必须在合入后按符号复核再接。
4. **`settings_test.dart` 视口**：合并后组数再增，4600 视口是否盖住末组未实测；跑步骤 9 时确认，不够则调大并留注释（沿用 HEAD :252「加组后旧视口盖不住末组」的先例写法）。
5. **先行批次顺序**：README §4 批次表定死 PA-0A（P1-7）→ PA-0B（P1-6）→ PA-0C 的顺序与「合并批次之间必须串行」；跳批或重排时以实际工作分支 census 实测重算「合入前」行与门禁预期，不照抄本表（README §7.2：预期偏移由脚本自动平移，不允许改钉子凑数）。
6. **下游依赖**：PA-3A 段二（`chat.archives` 备份键）硬依赖本批合入；本批合入是 PA-3A 段二开工的前置条件。

## 9. 验收对照（第九章无独立「验收标准」小节，以 4.2 目标 + 4.3 功能需求充当验收项）

| # | 验收来源（设计原文要点） | 映射 |
|---|---|---|
| 1 | 目标 1：新开话题把当前对话归档为只读（归档 ≠ 删除），旧话题可查看，新话题空白开始（4.2-1） | `chat_multi_session_test.dart` U4-U7 / U8 / W2-W5；人工核对 `chat_archive_view_page.dart` 文件头只读声明 |
| 2 | 目标 2：窗口上限具名化、组装后如实呈现带 / 掉 / token 数，超限不静默（4.2-2；三档开关不在本批，见 PA-0C-gap） | U1 / U10 / W6；人工核对 `chat_controller.dart` 具名裁剪与 `OutboundGuard.verify` 后记报告、`chat_page.dart` 提示行不超限不占位 |
| 3 | 目标 3：归档话题暂不进备份且文案如实（4.2-3、4.6） | W1 文案断言（「只读留存本机，暂不包含在备份中」）；人工核对 `envelope.dart` 备份口径注释；备份键 20 不变的重算结果 |
| 4 | 4.3.1 新开话题与归档规则表（动作 / 空 null / 索引只含摘要 / id 生成 / 只读 / 同一写链） | U3 / U4-U7（空会话、最新在前、清空不碰归档）；人工核对 `archiveCurrent` 实现顺序（「宁可重复、不可丢失」注释，分支 :745–750） |
| 5 | 4.3.2 标题推导（首条用户消息 / 空白折叠 / runes 20 字 / 空时间线不兜底） | U2 |
| 6 | 4.3.3 强确认与顺序（标题 / 按钮写明对象 / 三行范围说明 / busy 双拦 / 语音先失效 / 失败保留旧对话 / 草稿保留 / 入口在设置页对话组〔Q5〕） | W2 / W3 / W4 / W7；人工对照 `start_new_topic.dart` 常量与文档 4.3.3 逐字 |
| 7 | 4.3.4 可见裁剪（具名上限 / token 粗估口径 / 报告四字段 + 派生 / 只在成功组装记 / stats 读不出如实报） | U1 / U10 / W6；人工核对 `_buildRequest` 记入点在 `OutboundGuard.verify` 之后 |
| 8 | 4.3.5 设置页对话组与提示行文案逐字 | W1；人工对照分支 `_chatGroup`（:1092–1145）与文档 4.3.5 |
| 9 | 4.4 行为与边界纪律六条 | §6 行为纪律对照清单逐条 |
| 10 | 4.8 口径不变（六项：工具 / 备份键 / 清空槽 / journal / `ModuleKey` / `DataCenterModule`） | §7 重算表实测回填 |
| 11 | 4.6 归档备份不做、文案保持 | 「明确不做项」+ W1 文案断言；`chat.archives` 归 PA-3A 段二 |
