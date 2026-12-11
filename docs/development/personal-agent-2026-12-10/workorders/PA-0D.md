# 工单 PA-0D：合并分支 p1-3-ledger-budget（P1-3 账本预算与订阅）

- 批次：**PA-0D**（合并批次）
- 上游分支：`origin/p1-3-ledger-budget` = 提交 `86af4366`（单笔提交；本地同名分支同指针）
- 分支基线：旧 main `c914e58`；本批按批次顺序在 PA-0A（p1-7）、PA-0B（p1-6）、PA-0C（p1-8）之后执行
- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第六章（`## 第六章 P1-3 账本预算 + 订阅` 起，至 2.9 开放问题）+「总则」+「基线口径表」
- 流程依据：README §6.1（合并批次固定流程：脚本执行 `git merge --no-ff --no-commit`，冲突解决员只改文件不做 git 写操作）、§7.1 门禁、§7.2 口径对账（`tools/census.mjs`）
- 行号说明：本单所有「路径:行号」均为写单方 2026-12-11 实际打开核对（main 侧读当前工作区；分支侧用 `git show p1-3-ledger-budget:<路径>`）。**解冲突会使行号漂移，施工一律以符号名 / 用例名定位**，行号仅供起步查找。

---

## 1. 目标与范围

### 1.1 目标（一句话）

把 P1-3 分支按**「两边都要」**合入当前 main：main 侧的新键 / 新槽 / 新工具一个不丢，分支侧的预算与订阅全套完整落位，合入后按总则「口径重算规则」重算全部计数并改正注释与测试钉子，不保留分支旧基线数字。

### 1.2 做什么

1. 解决预期冲突（分支与 main 重叠 25 个文件，多数会冲突；以 git 实际冲突名单为准）。
2. 口径重算三层同步：注释层、代码层、测试钉子层。
3. 分支 10 个新增文件（`git diff --name-status` 的 A 名单）+ 1 个仅分支修改文件的落位核对（无冲突也要逐个确认存在且内容完整）。
4. 门禁（静态检查 + 定向测试 + 完整检查）与口径对账。

### 1.3 明确不做项（防止顺手扩范围）

- **不实现任何缺口**：Q4 暂停 / 启用聊天工具、Q5 以首次扣款月为锚、Q3 简报待确认账单附加块、Q1 自定义预算周期，全部属 **PA-0D-gap**（README §4 已定划分：Q5 改锚规则已由用户拍板，实现放紧随其后的缺口批单独提交、单独评审）。
- **不改写分支设计文档内容**：`docs/android/requirements/ledger/p1-3-budget-subscription.md`（随分支提交，114 行）原样合入——其 §0 仍写「需用户裁决」（该文件 :7/:9）、§2 仍写「以登记月为锚」（:48）、口径数字仍是旧基线（:42-43、:74），改写属 PA-0D-gap。
- **不照抄分支旧口径数字**：分支各文件里写的「15 键 → 16 键」「8 槽 → 9 槽」「journal v3 → v4」「51 → 58 项」「六值 → 七值」「六行 → 七行」全部过期（旧基线 `c914e58` 数字），一律按第 6 节口径重算表重写。
- **不动主信封 `schemaVersion`**：预算与订阅走独立键 `shelf-life-manager-v1_ledger_budget`（分支 `envelope.dart:342`），主信封冻结。
- **不做恢复（import）入口**：备份导出含 `ledgerBudget` 键即可，应用内恢复「当前不支持」的文案与现状保持一致（设计文档 2.5）。
- **不新增评价类功能或文案**：分类预算、超支提醒、订阅价格变动提醒、任何「超支 / 建议 / 省」类措辞都不进本批（冻结纪律；PRD 排除项按已裁决选 A 收窄为「仍排除消费评价与消费建议」）。
- **不触碰 `cc_helper_app/lib/agent/briefing.dart`**：分支未改此文件（`git diff --name-only c914e58 origin/p1-3-ledger-budget | grep -i brief` 无输出），简报附加块属 PA-0D-gap。
- 除本单清单文件外不改任何文件；确需动清单外文件先停下说明。

---

## 2. 已核实事实（写单方 2026-12-11 逐项核对）

### 2.1 分支与重叠

| 事实 | 核对命令 / 结果 |
|---|---|
| 分支恰 1 笔提交 | `git log HEAD..origin/p1-3-ledger-budget --oneline` → 仅 `86af4366 [P1-3] 记账闭环：月度预算 + 订阅/固定支出` |
| 规模 36 文件 +5193/−162 | `git diff --stat c914e58 origin/p1-3-ledger-budget` 末行 |
| 与 main 重叠 25 文件 | 分支 diff 与 `c914e58..be345bc` diff 的交集，`comm -12` 实测 25（对 HEAD 亦 25）；构成 = **12 lib + 13 test**，不含分支新增文件（分支对 main 已有的 `test/data_center/ledger_summary_list_test.dart` 的修改是「仅分支修改」，不在交集内） |
| `storage_service.dart` 两侧都大改 | main 侧 766+/14−（25 hunk）；分支侧 19 hunk（`grep -c '^@@'` 实测）——本单最高风险文件 |
| 分支未触碰 `briefing.dart` | `git diff --name-only c914e58 origin/p1-3-ledger-budget | grep -i brief` 无输出 |

### 2.2 分支侧关键符号（`git show p1-3-ledger-budget:<路径>` 逐一核对）

| 文件 | 行号与符号 |
|---|---|
| `cc_helper_app/lib/storage/envelope.dart` | :342 `StorageKeys.ledgerBudget = 'shelf-life-manager-v1_ledger_budget'`；:521 `MonthlyBudget`（仅 `monthKey` + `amountCents`）；:547 `Subscription`（含 `startMonthKey`）；:620 `PendingBill`；:701 `LedgerBudgetEnvelope`（version 1 + budgets / subscriptions / bills 三数组） |
| `cc_helper_app/lib/core_logic/ledger/budget.dart` | :66 `budgetIsDueMonth`（**已按 `startMonthKey` 锚实现**）；:80 `budgetDueDateKey`（月末钳制不挪月）；:110 `budgetUsedPermille`（整数千分比，≤0 返回 null、超 1000 不截断）；:117 `budgetPermilleText`；:125 `budgetPendingBillId`（`bill_<订阅id>_<月份>`）；:129 `budgetSubscriptionBillNote`（`订阅：<名称>`） |
| `cc_helper_app/lib/agent/commands/ledger_budget_commands.dart` | :38 `LedgerBudgetCommands`；:61 `setBudget`（同月覆盖）；:94 `addSubscription`（:106 校验支出类）；:116 `startMonthKey` 取登记月（`${now.year}-…`，**Q5 要改的兜底**）；:151 `setSubscriptionActive`；:210 `deleteSubscription`（:227/:239 单次 mutate 连删未确认账单）；:262 `ensureBillsForMonth`（临界区重核）；:479 `_isExpenseCategory` |
| `cc_helper_app/lib/agent/ledger_budget_billing.dart` | 文件头 2–24 行（①–⑤ 五步；:17「⚠️ 绝不静默记账」）；:56 `confirmSubscriptionBill`；:113 `ledger.add`（指纹找回后仍无才入账）；:127 `commands.confirmBill`；写盘失败分支返回 `ok:false` 并带 `ledgerEntryId`（约 :128–135） |
| `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart` | 恰 7 个工具 id：:167 `ledger.budget.set`、:267 `ledger.budget.query`、:380 `ledger.subscription.add`、:545 `ledger.subscription.query`、:857 `ledger.subscription.confirm`、:963 `ledger.subscription.dismiss`、:1136 `ledger.subscription.delete`；:191 预算 askable `['amount']`；:238/:247 预算 `businessKey`/`isSameBusiness`；:414 订阅 required `['name','amount']`；:418 订阅 askable `['name','amount','dayOfMonth']`（**无 `startMonthKey` 参数**，:627 的 `startMonthKey: ''` 只是 Subscription 构造 fallback） |
| `cc_helper_app/lib/data_center/ledger_budget_card.dart` | :10「订阅账单绝不静默记账」；:16「数据中心只读先例：只改本域、不碰他域」；:232「确认入账」按钮；:282 启用开关回调；:327 `_commands.setSubscriptionActive` |
| `cc_helper_app/lib/data_center/data_center_controller.dart` | :467 `ledgerBudgetProvider`（provider 注释明示「读时按需生成当月待确认账单（幂等；生成本身不产生任何账目）」，读侧 `watch` ledgerBudget 与 ledger 两个 revision） |
| `cc_helper_app/lib/storage/change_signal.dart` | :45 枚举值 `ledgerBudget` |
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | :22 头注释「合计 **58 项**」（旧数字）；:42 import；:54 `...const LedgerBudgetTools().specs()` |
| `cc_helper_app/lib/storage/storage_service.dart` | :31 注释「15 键 → 16 键」；:142 注释「8 槽 → 9 槽」；:146 `clearSlots`（:155 尾部追加 `ledgerBudget` 槽）；:163 `kClearJournalVersion = 4`；:2810 读失败原因码 `ledgerBudgetReadFailed`；:2836 `payload['ledgerBudget'] = LedgerBudgetStore.exportEnvelope(...)` |
| `cc_helper_app/lib/storage/backup.dart` | :17 注释「15 键扩到 16 键」；:35 注释「六值 → 七值」；:70 枚举值 `ledgerBudget` |
| `cc_helper_app/lib/settings/settings_page.dart` | :965 注释「模块级清空七行」；:1026 旧注释「扩为六行」；:1048「清空预算与订阅」行；:1434 确认文案「要清空预算与订阅吗？」；:1455 完成文案 |

### 2.3 main 侧关键口径（当前工作区核对；口径文件 `be345bc`→HEAD 无改动）

| 文件 | 行号与内容 |
|---|---|
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | :22 头注释「合计 **63 项**」 |
| `cc_helper_app/lib/storage/storage_service.dart` | :154 `clearSlots` 12 槽（`main`/`prefs`/`aiKey`/`todo`/`corrupted`/`notes`/`habits`/`sleep`/`personalMemory`/`schedule`/`preferences`/`weeklySummaries`）；:174 `kClearJournalVersion = 6`（注释「v6 十二槽」）；:2911 `exportBackup()`；:3041–3065 追加键区（`todo`/`personalMemory`/`preferences`/`weeklySummaries`/`notes`/`habits`/`chat`/`schedule`/`sleep` 9 键） |
| `cc_helper_app/lib/storage/backup.dart` | :55 `enum ModuleKey` 8 值（`ledger`/`completedTodos`/`items`/`weights`/`notes`/`habits`/`schedule`/`sleep`） |
| `cc_helper_app/lib/settings/settings_page.dart` | :1188–1249 恰 8 个 `_clearModule` 清空行（记账 / 已完成待办 / 物品 / 体重 / 笔记 / 习惯 / 日程 / 睡眠）；:1441 `_clearModule` 实现 |
| `cc_helper_app/lib/settings/data_ops.dart` | :9/:52/:60/:91 注释「20 键信封」 |
| `cc_helper_app/lib/core_logic/core/core.dart` | :1264 `coreExportPayload()` 11 键 |
| `cc_helper_app/lib/storage/envelope.dart` | :276 `class StorageKeys`（无 `ledgerBudget`） |
| `cc_helper_app/lib/storage/change_signal.dart` | :25 `enum StorageChangeScope`（:30 `ledger` 值；**无 `ledgerBudget`**） |

### 2.4 口径钉子（census 对账「钉子侧」，合并后必须全部改到同一实数）

| 钉子（按符号定位，行号为当前值） | main 现值 | 分支带进来的旧值 | 合并后应为 |
|---|---|---|---|
| `test/agent/tool_registry_test.dart` `expect(registry.tools.length, …)`（:83） | 63 | 58（分支同文件 :77–79） | 合并前实点 + 7 |
| `test/storage/clear_journal_test.dart` `expect(clearSlots.length, …)`（:596） | 12 | 9 | +1 |
| `test/storage/data_clear_module_test.dart` `expect(ModuleKey.values.length, …)`（:315） | 8 | 7（分支 :316） | +1 |
| `test/storage/storage_export_clear_queue_test.dart` `expect(payload.keys.length, …)`（:413） | 20 | 16（分支 :414） | +1 |
| `test/settings/export_channels_test.dart` `expect(payload.keys.length, …)`（:124） | 20 | 16 | +1 |
| `test/settings/data_group_export_test.dart` `expect(payload.keys.length, …)`（:154） | 20 | 16（分支 :158） | +1 |
| `test/storage/sleep_store_test.dart` `expect(payload.keys.length, 20)`（:204） | 20 | **分支无此文件，不冲突** | +1（**须手工改，最易漏**） |
| `test/storage/chat_history_backup_test.dart` `expect(payload.keys.length, 20, …)`（:142） | 20 | **分支无此文件，不冲突** | +1（**须手工改，最易漏**） |

注：`test/memory/personal_memory_store_test.dart:247` 引用 `kClearJournalVersion` 常量本身（非硬编码数字），常量改对即自动跟随，无需改该测试。另注：census 对账的「钉子侧」只抓上表中三处——`census.mjs:164–168` 的 `backupNailFiles` 恰为 `storage_export_clear_queue_test` / `chat_history_backup_test` / `data_group_export_test`；`sleep_store_test` 与 `export_channels_test` 的键数钉子**不在** census 钉子侧，漏改靠定向测试兜底（见 11.2）。

---

## 3. 预期冲突文件及两边各要保留什么（25 个重叠文件）

解冲突原则：**两边都要**。下表「分支侧」列是该分支在此文件改了什么（已逐文件看过 diff），「main 侧」列是自 `c914e58` 起 main 加了什么（即必须保留的部分）。以 git 实际冲突名单为准；无冲突的重叠文件也要按本表自查一遍。

### 3.1 lib 文件（12 个）

| 文件 | main 侧必须保留 | 分支侧要落位 | 合并要点 |
|---|---|---|---|
| `cc_helper_app/lib/storage/storage_service.dart` | 12 槽 `clearSlots`、`kClearJournalVersion = 6`、`exportBackup()` 的 9 个追加键与「任一域读失败整体失败」口径、chat / schedule / sleep 等全部既有读路径 | `LedgerBudgetStore`（:1126 起）、`clearSlots` 尾部 `ledgerBudget` 槽（分支 :155）、`payload['ledgerBudget']` 导出（分支 :2836）、`ledgerBudgetReadFailed`（分支 :2810） | 最高风险（main 25 hunk × 分支 19 hunk）。合并后槽表 = main 12 槽 + 尾部 `ledgerBudget` = 13 槽；`kClearJournalVersion` = **7**（不是 main 的 6，也不是分支的 4）；备份键注释改 21 |
| `cc_helper_app/lib/storage/envelope.dart` | 既有 `StorageKeys` 全部键、主信封模型与 `schemaVersion`（冻结） | `StorageKeys.ledgerBudget`（:342）、`MonthlyBudget`/`Subscription`/`PendingBill`（:521/:547/:620）、`LedgerBudgetEnvelope`（:701） | 键名 `shelf-life-manager-v1_ledger_budget` 不变；只增不改 |
| `cc_helper_app/lib/storage/backup.dart` | `ModuleKey` 8 值、备份契约头注释 | 枚举值 `ledgerBudget`（:70） | 合并后 9 值；头注释「15 键扩到 16 键」（分支 :17）改写为 20 → 21 键口径，「六值 → 七值」（分支 :35）改写为 8 → 9 值口径 |
| `cc_helper_app/lib/storage/change_signal.dart` | 既有 `StorageChangeScope` 全部值（main 在分支基点后加了 schedule / sleep 等 12 行） | 枚举值 `ledgerBudget`（分支 :45） | 两集合取并集 |
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | 63 项注册与头注释构成（schedule 5 + sleep 5 + habit 2 等） | import（:42）+ `...const LedgerBudgetTools().specs()`（:54） | 合并后 71 项（= 合并前实点 + 7）；头注释「合计 58 项」（分支）与「合计 63 项」（main）都作废，按第 6 节重写 |
| `cc_helper_app/lib/settings/settings_page.dart` | 8 个 `_clearModule` 清空行（:1188–1249）、导出行文案 | 「清空预算与订阅」行（分支 :1048）+ 确认 / 完成文案（:1434/:1455） | 合并后 9 行清空；注释「七行」（分支 :965）与「扩为六行」（分支 :1026）改写为九行口径 |
| `cc_helper_app/lib/settings/data_ops.dart` | main 侧「20 键」注释与既有文案 | 分支同注释区「16 键」字样（+4/−4，纯注释） | 合并后注释统一改「21 键」；不带分支的「16」 |
| `cc_helper_app/lib/data_center/data_center_controller.dart` | main 侧各域 provider、storageSession 等既有接线 | `ledgerBudgetProvider`（:467）及 `ledgerBudgetCommandsProvider` 接线 | 只增不改；main 侧既有 provider 一个不动 |
| `cc_helper_app/lib/data_center/module_list_page.dart` | main 侧 138 行新增（日程 / 睡眠等模块页改动） | `LedgerBudgetCard()` 卡片（+3 行：预算与订阅卡片） | 卡片并进记账域页面；main 侧模块一个不动（模块数仍 8） |
| `cc_helper_app/lib/agent/data_repositories.dart` | main 侧 34 行新增（各域仓储） | `ToolServices.ledgerBudgetCommands` 字段（+5 行） | 只增不改 |
| `cc_helper_app/lib/agent/in_memory_data.dart` | main 侧 89 行新增（内存实现各域） | 内存侧 `LedgerBudgetCommands` 接线（+4 行） | 只增不改 |
| `cc_helper_app/lib/agent/persisted_data.dart` | main 侧 201 行新增（持久实现各域） | 持久侧 `ledgerBudgetCommands` 接线（+8/−1，另有一处既有 map 字面量的换行改写） | 接线保留；换行改写属格式差异，按 `dart format` 后结果统一 |

### 3.2 test 文件（13 个）

| 文件 | 两边保留 |
|---|---|
| `cc_helper_app/test/agent/tool_registry_test.dart` | main 侧既有断言 + 分支侧预算工具断言；工具数钉子（main 63 / 分支 58 双方数字都作废）改合并后实数 |
| `cc_helper_app/test/storage/clear_journal_test.dart` | main 侧既有用例 + 分支侧 `ledgerBudget` 槽用例；槽数钉子 12 / 9 都作废，改 13 |
| `cc_helper_app/test/storage/data_clear_module_test.dart` | main 侧既有用例 + 分支侧 `ModuleKey.ledgerBudget` 用例；枚举数钉子 8 / 7 都作废，改 9 |
| `cc_helper_app/test/storage/storage_export_clear_queue_test.dart` | main 侧既有用例 + 分支侧导出含 `ledgerBudget` 用例；键数钉子 20 / 16 都作废，改 21 |
| `cc_helper_app/test/settings/export_channels_test.dart` | 同上；键数钉子改 21 |
| `cc_helper_app/test/settings/data_group_export_test.dart` | 同上；键数钉子改 21 |
| `cc_helper_app/test/chat/chat_clear_history_test.dart` | main 侧 + 分支侧（分支 +38/−28，清空与备份键相关断言）都保留 |
| `cc_helper_app/test/agent/agent_loop_test.dart` | main 侧 + 分支侧（+5/−4）都保留 |
| `cc_helper_app/test/memory/personal_memory_store_test.dart` | main 侧 + 分支侧（+12/−2，journal 常量引用）都保留 |
| `cc_helper_app/test/settings/settings_b_layout_test.dart` | main 侧 + 分支侧（+3/−1）都保留 |
| `cc_helper_app/test/data_center/data_center_test.dart`、`data_center_refresh_test.dart` | main 侧 + 分支侧（+5 / +12，预算卡刷新信号）都保留 |
| `cc_helper_app/test/data_center/ledger_summary_list_test.dart` | **仅分支修改**（main 侧自基点未动、不在重叠 25 内）：合并无冲突，分支 +5/−0 的 `ledgerBudget` 断言干净落位即可 |
| `cc_helper_app/test/l1_golden/storage_runner.dart` | main 侧 + 分支侧（+5/−1）都保留 |

分支新增的设计文档 `docs/android/requirements/ledger/p1-3-budget-subscription.md`（main 不存在、合并不冲突）**不在冲突名单**，归第 5 节落位清单。

---

## 4. main 侧自分支基点以来新增、合并后必须保留的键 / 工具 / 槽

| 类别 | 必须保留（main `be345bc` 口径，写单方已实点） |
|---|---|
| 备份键 | 20 键 = `coreExportPayload()` 11 键（`schemaVersion`/`exportedAt`/`threshold`/`notify`/`dnd`/`analytics`/`categories`/`items`/`weights`/`weightSettings`/`ledgerEntries`，`core.dart:1264`）+ `exportBackup()` 追加 9 键（`todo`/`personalMemory`/`preferences`/`weeklySummaries`/`notes`/`habits`/`chat`/`schedule`/`sleep`，`storage_service.dart:3041–3065`） |
| Agent 工具 | 63 项（`tool_registry_impl.dart:22`）：expiry 11、ledger 6、todo 7、weight 6、kit 8、notes 5、habit 9（含 P1-4 `water_log`/`exercise_log`）、alarm 1、schedule 5、sleep 5 |
| 清空槽 | 12 槽（`storage_service.dart:154`，顺序见 2.3） |
| journal | `kClearJournalVersion = 6`（:174） |
| `ModuleKey` | 8 值（`backup.dart:55`） |
| 设置页 | 8 个模块级清空行（`settings_page.dart:1188–1249`） |
| 简报 | 基础 6 块 + `extrasProvider` 机制（`briefing.dart:254/:271/:531–541`，无值保持原六块、抛错如实标「读取失败」）——本批不动，PA-0D-gap 才接线 |

**丢失即打回**：`tools/merge_audit.mjs` 与合并复核员会逐文件核对；以上任何一项在合并后消失，按 README §6.1 第 2–3 步交回冲突解决员。

---

## 5. 分支新增文件与仅分支修改文件（无冲突，落位核对清单）

36 文件的构成 = 25 重叠 + **10 个新增（A）** + **1 个仅分支修改（M、main 侧未动，干净合入）**（`git diff --name-status c914e58 origin/p1-3-ledger-budget` 实测）。合并后 11 个文件全部必须存在且内容与 `git show origin/p1-3-ledger-budget:<路径>` 一致：

**新增 10（A 名单）：**

1. `cc_helper_app/lib/core_logic/ledger/budget.dart`（纯函数）
2. `cc_helper_app/lib/agent/commands/ledger_budget_commands.dart`（唯一写入口）
3. `cc_helper_app/lib/agent/ledger_budget_billing.dart`（共享确认流）
4. `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart`（7 项工具）
5. `cc_helper_app/lib/data_center/ledger_budget_card.dart`（预算与订阅卡片）
6. `cc_helper_app/test/core_logic/ledger_budget_test.dart`
7. `cc_helper_app/test/storage/ledger_budget_store_test.dart`
8. `cc_helper_app/test/agent/ledger_budget_tools_test.dart`
9. `cc_helper_app/test/data_center/ledger_budget_card_test.dart`
10. `docs/android/requirements/ledger/p1-3-budget-subscription.md`（114 行，原样合入）

**仅分支修改 1（M、非新增）：**

11. `cc_helper_app/test/data_center/ledger_summary_list_test.dart`（main 上已存在，分支 +5/−0；合并自动干净落位，核对分支断言在即可）

---

## 6. 口径重算表（计算过程与前后数字）

**规则**（总则「口径重算规则」）：工具数数各 `*_tools.dart` 的 `specs()` 实例并用 `id:` 交叉核对；备份键 = `coreExportPayload()` 键 + `exportBackup()` 追加键逐个点数；清空槽数 `clearSlots` 列表；journal 看 `kClearJournalVersion`；`ModuleKey` 枚举值单独点数。每项在合并前、合并后各点一次，不照抄任何一边的注释。

| 口径 | 合并前实点（本批开始时） | README 批次顺序预期 | 分支带的旧数字 | 合并后预期 | 计算过程 |
|---|---|---|---|---|---|
| Agent 工具 | 实点为 X（按批次顺序应 = 64 = `be345bc` 的 63 + PA-0B 的 `notes.attachSummary` 1） | 64 | 58 | **X + 7 = 71** | 64 + 分支恰 7 个新工具 id（`ledger.budget.set`/`query` + `ledger.subscription.add`/`query`/`confirm`/`dismiss`/`delete`，写单方已逐个实数）= 71；Q4 的暂停 / 启用工具**不在本批**（PA-0D-gap 再 +1–2 → 72–73） |
| 备份键 | 20（11 + 9） | 20 | 16 | **21** | 20 + 1（`ledgerBudget` 独立键进 `exportBackup()`） |
| 清空槽 | 12 | 12 | 9 | **13** | 12 + 1（尾部追加 `ledgerBudget` 槽） |
| journal 版本 | v6 | v6 | v4 | **v7** | `kClearJournalVersion` 6 → 7（槽表变了必须递进一版；不是分支的 4） |
| `ModuleKey` | 8 值 | 8 | 7 | **9** | 8 + 1（`ledgerBudget`） |
| 设置页模块清空行 | 8 行 | 8 | 7 | **9 行** | 8 + 1（「清空预算与订阅」） |
| 模块数 | 8 | 8 | — | **8（不变）** | 分支只往记账域页面加卡片，不加模块 |

平移说明：若 PA-0A/0B/0C 有跳批，合并前实点会偏离 README 预期；此时以**合并前实点为基准**按上表「计算过程」列推合并后数字，并以脚本在口径对账时给出的预期为准（README §7.2 跳批自动平移）。`census.mjs` 要求「源码侧 = 钉子侧 = 预期」三边一致，钉子改写见第 2.4 节表。

---

## 7. 分步清单（每步一句话，按依赖排序）

1. **合并前实点基线**：按第 6 节规则点数五项口径（工具 / 备份键 / 清空槽 / journal / `ModuleKey`）与设置页清空行数并记录；与 README 批次顺序预期（64/20/12/v6/8/8）对不上先停下查清，不开工。
2. **执行合并**：按 README §6.1 由脚本 `git merge --no-ff --no-commit origin/p1-3-ledger-budget`，记下分支顶端提交（`86af4366`）与实际冲突文件数；预期冲突集中在第 3 节 25 个重叠文件，名单以 git 输出为准。
3. **解冲突（lib 12 文件）**：按第 3.1 节表逐文件「两边都要」，重点保 main 侧 `chat`/`schedule`/`sleep` 三键、12 槽、v6、63 项工具注册与分支侧 `ledgerBudget` 全套并存；`storage_service.dart` 最后解、解完单独复查槽表 / 版本号 / 导出键三处。
4. **解冲突（13 个重叠 test 文件）**：按第 3.2 节表两侧断言都保留；**口径钉子的双方旧数字都不保留**，统一留到第 7 步按合并后实数改写。
5. **落位核对**：第 5 节 10 个新增文件 + 1 个仅分支修改文件逐一确认存在、内容与分支一致（`docs/` 下那份保持 114 行原样；`ledger_summary_list_test.dart` 走干净合并、只需确认分支断言在）。
6. **口径重算——注释层**：`tool_registry_impl.dart` 头注释、`storage_service.dart` 头注释（键数 / 槽数 / journal 演进）、`backup.dart` 头注释（:17 键数、:35 枚举数）、`settings_page.dart` 注释（:965/:1026）、`data_ops.dart` 注释（:9/:52/:60/:91）全部按合并后实数重写，抹掉两侧一切旧数字（58/16/9 槽/v4/七值/七行 与 63/20/12/v6/八值/八行中已过期的部分）。
7. **口径重算——代码与钉子层**：`clearSlots` 13 槽、`kClearJournalVersion = 7`、`ModuleKey` 9 值、`exportBackup()` 含 `ledgerBudget` 且读失败整体失败；按第 2.4 节表把 8 处测试钉子改到与源码一致的同一实数（含分支未携带的 `sleep_store_test.dart`、`chat_history_backup_test.dart` 两处）。
8. **合并审计与独立复核**：跑 `node tools/merge_audit.mjs --branch origin/p1-3-ledger-budget`，按 README §6.1 第 2–3 步关闭全部残留标记与丢失嫌疑。
9. **门禁、对账与提交**：`npm run analyze:android` → `npm run test:android -- <第 8 节清单>` → `npm run check` → `node tools/census.mjs --expect <脚本给定预期>`（README 预期 71/21/13/v7/9）全绿后，按流程提交 `[PA-0D] 合并 p1-3-ledger-budget：保留双方改动并重算口径`。

---

## 8. 测试计划

### 8.1 分支带入的测试（原样落位，全跑）

| 测试文件（相对 `cc_helper_app`） | 断言要点 |
|---|---|
| `test/core_logic/ledger_budget_test.dart` | 千分比整数运算钉住：625/1000 → 625、**120000/100000 → 1200（超 100% 不截断）**、未设预算（≤0）→ null 不伪装 0%；`budgetPermilleText(625) = '62.5%'`、`(null) = ''`；`budgetDueDateKey` 月末钳制；账单 id `bill_<订阅id>_<月份>` 与备注 `订阅：<名称>` |
| `test/storage/ledger_budget_store_test.dart` | 读侧五态（空库 empty / ok 三数组保真 / 损坏判定：预算同月重复、订阅分类集外、账单状态集外、账单月重复 / 坏 JSON corrupted）；命令层校验（非法月份 / 越界金额稳定原因码不落库；同月覆盖；订阅空名 / 收入类 / 集外周期 / 越界扣款日失败）；账单生成（扣款日已到生成一条、重复仍一条、未到不提前、季度非扣款月不生成、暂停订阅不生成）；确认 / 忽略幂等 |
| `test/agent/ledger_budget_tools_test.dart` | 7 工具全链路：设预算查百分比（3000/5000 → 60.0%）；未设预算如实说；**超 100% 只呈现数字、文案不含消费评价词**；缺字段追问一次；同月同额幂等；登记生成当月账单、重复查询仍一条、扣款日未到不提前；确认入账备注与幂等、**指纹找回重试不重记**；忽略后不再入账；删除走确认门且连删待确认账单 |
| `test/data_center/ledger_budget_card_test.dart` | 卡片渲染：确认入账按钮、启用开关、分域刷新（`ledgerBudget` + ledger 两信号） |
| `test/data_center/ledger_summary_list_test.dart` | 记账列表与预算卡并存 |

### 8.2 钉子修正的测试（改到合并后实数，断言数字必须与源码实点一致）

| 测试文件 | 断言要点 |
|---|---|
| `test/agent/tool_registry_test.dart` | `registry.tools.length` = 合并后实数（预期 71）；且测试内对工具 id 的枚举含 7 个 `ledger.budget.*` / `ledger.subscription.*` |
| `test/storage/clear_journal_test.dart` | `clearSlots.length` = 13；journal 按 v7 写 / 读（含旧版本 journal 在途可解码的既有回归） |
| `test/storage/data_clear_module_test.dart` | `ModuleKey.values.length` = 9；`ledgerBudget` 模块清空只清预算 / 订阅 / 账单、账目记录不动 |
| `test/storage/storage_export_clear_queue_test.dart` | `payload.keys.length` = 21 且逐键含 `ledgerBudget`；导出 → 清空定序回归 |
| `test/settings/export_channels_test.dart`、`test/settings/data_group_export_test.dart` | `payload.keys.length` = 21 |
| `test/storage/sleep_store_test.dart`、`test/storage/chat_history_backup_test.dart` | `payload.keys.length` = 21（分支未携带，**手工改**） |

上述测试里写死的「20 键 / 15 键」文案（reason / 注释 / test 名）随断言一并改为合并后实数，不留「断言 21、文案 20 键」的自相矛盾：`test/settings/export_channels_test.dart:124` reason「20 键：原 15 键 + …」、`test/storage/chat_history_backup_test.dart:142` reason 同款、`test/storage/storage_export_clear_queue_test.dart:413–415` reason「导出 = 20 键…」、`test/settings/data_group_export_test.dart:154–156` reason「**20 键（含…）**」、`test/storage/sleep_store_test.dart:9` 注释与 :191 test 名「导出含 sleep 键（20 键）」。

### 8.3 重叠回归测试（两侧断言合并后全绿）

`test/chat/chat_clear_history_test.dart`、`test/agent/agent_loop_test.dart`、`test/memory/personal_memory_store_test.dart`、`test/settings/settings_b_layout_test.dart`、`test/data_center/data_center_test.dart`、`test/data_center/data_center_refresh_test.dart`、`test/l1_golden/storage_runner.dart`——断言要点即两侧各自原有断言全部保留并通过（main 侧 schedule / sleep / chat 断言 + 分支侧预算断言）。

---

## 9. 行为与边界纪律对照清单（评审员逐条核对）

抄自设计文档 2.4「行为与边界纪律」+ 相关总则纪律，每条给核对手段。合并批的核对目标是**合入的代码仍然满足**；实现级缺口在 PA-0D-gap 补齐的不在本批打回，但要如实标注。

| # | 纪律（原文要点） | 本批核对手段 |
|---|---|---|
| 1 | **不做消费评价**：预算只存金额、不存评价 / 建议文案；超 100% 只呈现数字，不出「超支了 / 花太多了 / 建议少花」类文案 | 跑 `test/agent/ledger_budget_tools_test.dart`「超 100% 只呈现数字、不给消费评价」用例 + `test/core_logic/ledger_budget_test.dart` 120000/100000 → 1200；grep 合并后新增文案无「超支 / 建议 / 省」评价措辞 |
| 2 | **绝不静默记账**：生成账单本身不产生任何账目；只有用户明确确认才入账；确认写盘失败账单保持待确认可重试 | 跑 `test/storage/ledger_budget_store_test.dart` 账单生成组（生成不落账目）+ `test/agent/ledger_budget_tools_test.dart` 指纹找回 / 重复确认用例；读分支 `ledger_budget_billing.dart` 文件头与 :113/:127/:128–135 确认流未被合并破坏 |
| 3 | **指纹防重复**：确认先按指纹找回，找不到才 `ledger.add`；重复确认返回已记账目 id | 同上第 2 条的 confirm 用例；评审员打开 `ledger_budget_billing.dart` 逐一核对 ①–⑤ 与 2.3.4 表 |
| 4 | **未设预算不伪装 0%**：`budgetUsedPermille` 未设预算返回 `null`，呈现「未设置预算」 | 跑 `test/core_logic/ledger_budget_test.dart` 未设预算用例 + 工具层「如实说还没有设置预算」用例 |
| 5 | **扣款日钳制不挪月**：31 日订阅 2 月按 28/29 日算，不挪下月（Q2 已定账单归属扣款当月） | 跑 `test/core_logic/ledger_budget_test.dart` `budgetDueDateKey` 钳制用例与 store 层生成用例 |
| 6 | **删除与清空隔离**：删订阅不碰已入账历史账目；模块级清空 `ledgerBudget` 只清预算 / 订阅 / 账单不碰账目；「清空记账」不碰预算与订阅 | 跑 `test/storage/data_clear_module_test.dart`（合并后 9 值）与 `test/agent/ledger_budget_tools_test.dart` 删除用例 |
| 7 | **备份全有或全无**（总则）：`ledgerBudget` 读失败 → 整体导出失败，不以空信封冒充 | 读合并后 `storage_service.dart` `exportBackup()`：`ledgerBudgetReadFailed` 原因码路径在；跑 `test/storage/storage_export_clear_queue_test.dart` |
| 8 | **写操作幂等 / businessKey**（总则）：同消息重试不产生第二条 | 跑 `test/agent/ledger_budget_tools_test.dart`「同月同额重复设置 → 幂等」用例；确认 `businessKey`/`isSameBusiness`（tools :238/:247/:511/:523）在合并后文件中完好 |
| 9 | **口径如实**（总则）：注释、钉子、源码、census 四边一致 | 第 6–7 步产物对照第 6 节口径重算表；`tools/census.mjs` 通过 |
| 10 | **明确不做项不越界**：本批不含 Q1/Q3/Q4/Q5、不含恢复入口、不含评价类功能 | 对照 1.3 节逐条检查 diff：无新聊天工具 id 超出 7 个、`briefing.dart` 无改动、分支设计文档内容原样 |

---

## 10. 验收对照（设计文档 2.6「验收标准」逐条映射）

| 验收标准（原文要点） | 本批验证手段 | 缺口批关联 |
|---|---|---|
| 预算超支只提示事实：已用 120% 时只有「预算 / 已支出 / 已用 120.0%」三个事实字段，无评价文案；千分比钉住 120000/100000 → 1200 | `test/agent/ledger_budget_tools_test.dart` 超支用例 + `test/core_logic/ledger_budget_test.dart` 千分比用例（8.1 节）直接覆盖 | 无（分支已实现） |
| 订阅账单每月只生成一条：多次 / 跨天查询只一条（确定性 id + 唯一约束 + 临界区重核） | `test/storage/ledger_budget_store_test.dart` 生成组 + `test/agent/ledger_budget_tools_test.dart` 重复查询用例 | Q5 改锚后需回归（PA-0D-gap） |
| 确认幂等：两次确认只入账一次；模拟「账目已落、账单确认没落」重试走指纹找回；写盘失败保持待确认 | `test/agent/ledger_budget_tools_test.dart` confirm 组三个用例 | 无 |
| 扣款日钳制：31 日订阅 2 月按 28/29 日生成，不挪下月 | `test/core_logic/ledger_budget_test.dart` + store 生成用例 | Q5 改锚后需回归 |
| 清空隔离：清空预算 / 订阅后记账原样；清空记账后预算 / 订阅原样 | `test/storage/data_clear_module_test.dart`（合并后含 `ledgerBudget` 值） | 无 |
| （合并批附加）口径与契约：工具 71 / 备份 21 / 槽 13 / journal v7 / `ModuleKey` 9 / 设置页 9 行，备份含 `ledgerBudget` 且读失败整体失败 | 第 6–8 步 + `tools/census.mjs` + 8.2 节钉子测试 | 暂停 / 启用工具到位后工具数再重算（PA-0D-gap） |
| （合并批附加）数据中心可用：预算卡四项写操作（确认 / 忽略 / 启停 / 删除）就地成功或失败如实显示 | `test/data_center/ledger_budget_card_test.dart` + 卡片文件头「只改本域、不碰他域」注释（分支 :10–16） | 聊天侧暂停 / 启用入口在 PA-0D-gap |

---

## 11. 风险与待定项

1. **`storage_service.dart` 双侧大改（最高风险）**：main 25 hunk × 分支 19 hunk 区域高度重叠；槽表、journal 版本、导出键三处是语义冲突（不是文本冲突），文本合并干净也可能错数字。对策：该文件单独最后解，解完按第 6 节表逐项点数，再跑 clear / export 两件测试。
2. **测试钉子两处分支不携带**（`sleep_store_test.dart`、`chat_history_backup_test.dart`）：不会冲突、不会出现在冲突名单里，但键数已过期。两者兜底机制不同：`chat_history_backup_test.dart` 在 census 钉子侧（`census.mjs:164–168` 只抓 `storage_export_clear_queue_test` / `chat_history_backup_test` / `data_group_export_test` 三处），漏改 census 必停；`sleep_store_test.dart`（以及 `export_channels_test.dart`）**不在** census 钉子侧，漏改 census 不会报，靠第 9 步定向测试跑挂兜底。两处都已列入第 7 步与 2.4 节表，不能因 census 绿就当改齐了。
3. **README 预期 71 依赖前序批次**：若 PA-0A/0B/0C 被跳批，合并前基线不是 64；按第 6 节平移说明以脚本给定预期为准，不为凑数改钉子（README §7.2 明令禁止）。
4. **分支代码与已裁决口径的已知偏差（本批知情保留，PA-0D-gap 修）**：`startMonthKey` 仍取登记月（commands :116）；无暂停 / 启用聊天工具；无简报附加块；`MonthlyBudget` 无周期字段；分支设计文档 §0/§2 未改写。合并批不修这些（见 1.3 不做项），评审时不得当合并缺陷打回，但要确认 PA-0D-gap 工单覆盖。
5. **`persisted_data.dart` 一处换行改写**：分支对既有 map 字面量做了纯格式改写（−1/+8 中的一处），与 main 侧新增混在同一区域；按 `dart format` 结果统一，不当作逻辑冲突。
6. **设计文档第六章正文与分支代码的出入（只记录，不在本批改）**：2.3.3 称 `PendingBill` 在分支 `envelope.dart`「约 700 行起」实为 :620（:701 起是 `LedgerBudgetEnvelope`，行号偏约 80 行）；2.3.1/2.3.2 字段表把 Q1/Q5 裁决目标混写在现状描述里。两处都属设计文档行文问题，设计文档运行期冻结，收尾批 PA-4A 文档同步时再统一处理。按工单总审 P8 统一口径，主设计文档第六章 2.7 的按旧基线推算的口径数字（63→70、20→21 等）与附录三最终口径表同样归 PA-4A 数字回填；各批预期口径以 README §4 批次表 + 开工实测为准，本单第 6 节口径表已是「合并前实点为基准」的写法，与此一致。
