# PA-2A 施工工单：P1-A 每日规划仪式（晨间规划 + 晚间复盘 + 负荷上限）

- 依据：设计文档 `docs/android/requirements/personal-agent-design-2026-12-10.md` 第二章（:249-375）、「总则」（:10-52）与「基线口径表」（:54-66）。
- 核对结论：逐章核对 + 独立复核均已完成；复核「成立 / 部分成立」的结论已吸收进本工单，未采用的仅有 anchors[15]（X/Y/Z 复用简报口径）——按复核证据改写为「仅 Y 可复用，X/Z 另行现算」（见步骤 3 与待定项 4）。
- 批次顺序前提：本批（PA-2A）在 PA-1A（第三章 P1-B，含 `estimatedMinutes` 字段）之后施工。README §4 明确「P1-A 的空闲计算依赖 P1-B 的 estimatedMinutes → P1-B 先做」。本工单按「`estimatedMinutes` 已存在」写；若运行顺序有变，见风险 5。

## 1. 目标与范围

每天两次轻仪式：晨间（默认 07:30）给「今天最重要的 3 件事」规划草稿（含空闲 N 计算与负荷上限提示），晚间（默认 20:00）给复盘卡（A/B 计数 + 体重 / 支出 / 习惯三句话事实 + 顺延入口）。全部规则版、离线、不调 LLM（无 key 照常，与简报 PRO-AC-15 同纪律）；草稿先预览、用户确认后才落提醒（总则「建议 + 用户确认」纪律）。

**明确不做项（防顺手扩范围）：**

- 不做自动排程：不自动把任务填进空闲时段、不自动重排（§5；Motion / Reclaim 做法，第三章衔接）。
- 不做 Smart Schedule（不按历史完成率排期）、不做每周复盘（每周摘要已是 P1-2 既有功能，`memory/weekly_summary.dart`，不在本章扩展）。
- 不做「今日 3 件事」桌面小组件（属 P1-I 小组件打磨范围）。
- 不做跨日规划：只做当日 + 顺延到明天，不做「下周计划」。
- 不给日程域（`ScheduleEvent`，`storage/envelope.dart:676`）新增完成状态字段——日程域无完成概念是核对确认的事实（`ScheduleEvent` 字段 :676-744 无任何完成位）；晚间 A 的日程侧口径见待定项 1。
- 不动今天页现有 5 个 section 结构（`today/today_page.dart:273-322`），只加入口行（设计文档 §7：不改今天页现有 section）。
- 不动简报（`agent/briefing.dart`）既有块与频控键；仪式频控是独立的新键，不复用 `briefingSentDate`。
- 不新增 Agent 工具：确认、顺延、改期全部走现有 `todo.update`（`agent/tools/todo_tools.dart:611`）与 `schedule.update`（`agent/tools/schedule_tools.dart:632`）背后的命令层写入口。
- 不做历史规划记录：草稿仅当日有效、不进备份（A7 已定），如用户日后要留历史另行决策并重算备份键。

## 2. 涉及文件清单

**新增：**

| 文件 | 内容 |
|---|---|
| `cc_helper_app/lib/core_logic/ritual/daily_ritual_logic.dart` | 纯 Dart 计算模块（零 Flutter、时钟注入）：X/Y/Z/N、Top3 推荐排序、超量判定与移走项推荐、晚间 A/B 计数、三句话事实行结构 |
| `cc_helper_app/lib/storage/daily_plan_store.dart` | 草稿存储（独立键读写、当日失效），仿 chat 独立键先例（`storage/envelope.dart:300-303` 冻结注释先例） |
| `cc_helper_app/lib/agent/daily_ritual.dart` | 仪式聚合层：`DailyRitualBuilder`（仿 `BriefingBuilder`，`agent/briefing.dart:114`）、`DailyRitualFrequency`（同形 `BriefingFrequency`，`agent/briefing.dart:126-132`）、晨/晚草稿构建、确认落提醒、顺延 / 改期动作 |
| `cc_helper_app/lib/today/daily_plan_page.dart` | 「今日规划」页：晨间草稿卡（标题行 X/Y/Z/N、Top3 勾选、N 分项展开）+ 晚间复盘卡 |
| 测试 5 份新文件 + 既有测试扩展 | 见 §4 测试计划 |

**修改：**

| 文件 | 改什么 |
|---|---|
| `cc_helper_app/lib/core_logic/todo/todo.dart` | `todoSchemaVersion`（:90，开工时实测值再 +1）+1；新增 `postponeCount`（连续顺延天数）归一化函数；信封迁移函数补默认 0（仿 `todoMigrateTasksToV2` :428 与信封迁移 1→2 注释 :446-457 先例；迁移零追发，`test/l1_golden/` JS 金样本 fixture 不动） |
| `cc_helper_app/lib/agent/commands/todo_commands.dart` | `edit()`（:157）：sanitized 剔除 `postponeCount`（仿 :186 `deadlineRevision` 不许直改）；`dueISO` 值严格变晚 → `postponeCount` +1（比较口径仿 :218-231）；`complete()` 完成时清零 |
| `cc_helper_app/lib/storage/envelope.dart` | `StorageKeys`（:276）新增 `dailyPlan = 'shelf-life-manager-v1_daily_plan'` 常量（蛇形与既有键一致：`main` :280、`personalMemory` :286、`weeklySummaries` :292-293）。注：`Task` 类（:239）是小程序同形层，本章不动 |
| `cc_helper_app/lib/storage/storage_service.dart` | 清空口径已拍板「新增清空槽」（用户 2026-12-11 开工确认）：`clearSlots`（:154-167）尾部追加 `dailyPlan` 槽、`kClearJournalVersion`（:174）+1、新增旧版本槽位名表常量（仿 `kClearJournalV5SlotNames` 先例）。**另补一处工单漏项**：`TodoStore.loadState`（:534）把 `todoMigrateTasksToV3` 换成 `todoMigrateTasksToV4`，:512-517 / :532-533 的迁移链注释续写成 1→2→3→4（经主会话授权补入，提问 `dwfq-924e39dd-1`，不是用户的授权） |
| `cc_helper_app/lib/agent/persisted_data.dart` | **工单漏项，经主会话授权补入**（提问 `dwfq-924e39dd-2`，不是用户的授权）：`PersistedTodoRepository.complete`（`mutate` 回调内、`return next;` 之前按 id 把 `postponeCount` 写 0） |
| `cc_helper_app/lib/notify/todo_complete_action.dart` | **工单漏项，经主会话授权补入**（提问 `dwfq-924e39dd-2`）：`TodoCompleteTransaction.run`（`decision == 'completed'` 之后按 `todoId` 把 `postponeCount` 写 0；alreadyDone / notFound 分支不写） |
| `cc_helper_app/lib/agent/cards.dart` | `CardModule`（:73 起的枚举；值数以开工实测为准，按批次序 PA-1B 合入加 `preferenceCandidate` 后为 11）新增 `ritual` 值 |
| `cc_helper_app/lib/chat/widgets/result_card.dart` | 三处 `switch (module)`（:802、:835、:864）同步补 `ritual` 分支（cards.dart :91-92 注释明写的硬约束） |
| `cc_helper_app/lib/notify/`（新文件为主；排程入口旁可能小改 `background_scan.dart` / `todo_alarm_bridge.dart`） | 为仪式注册晨/晚两条**自己的每日排程任务**（推荐复用 `todo_alarm_bridge` 的 AlarmManager 每日闹钟通道保准点；备选 workmanager 每日任务、接受系统 batching 分钟级漂移并如实告知）：既有触发源没有仪式相位——`reminder_scheduler.dart` 是签名级 stub（全文 116 行，`abstract class ReminderScheduler` :90，无实现可挂），真实每日点在 `background_scan.dart` 的 `registerScanTasks`（08:05，`kDailyScanHour`/`kDailyScanMinute` :50/:53）；不改既有三触发源行为，发布仍走 `notification_service`/`notify_gateway` 既有通道（「不另起管线」仅豁免排程，见步骤 6 与风险 3） |
| `cc_helper_app/lib/chat/chat_controller.dart` | 当日首次进对话出晨间卡：挂简报装配点旁（`SettingsBriefingFrequency(prefs)` 在 :2485），仪式用独立频控键 |
| `cc_helper_app/lib/settings/settings_models.dart` | 新增仪式开关默认值、晨/晚推送时刻（07:30 / 20:00）、可用窗口起止（08:00–22:00）常量与 `SettingsState` 字段 |
| `cc_helper_app/lib/settings/settings_store.dart` | 轻偏好键存储读写（键常量与默认值在步骤 5 定义：仪式开关 / 晨晚时刻 / 窗口起止 / 两个仪式频控日期键）；仿 `SettingsBriefingFrequency`（:221-236）与 `SettingsPrefKeys.briefingEnabled`（:43）先例 |
| `cc_helper_app/lib/settings/settings_controller.dart` | 读写接线（仿 `briefingEnabled` 读 :120-122 / 写 :237-239） |
| `cc_helper_app/lib/settings/settings_page.dart` | 新增「每日规划仪式」开关行与时刻 / 窗口编辑行（形态仿简报开关行 :461-476） |
| `cc_helper_app/lib/today/today_page.dart` | 顶部加入口行（不动 5 section :273-322 与 `missedItems` 置顶区 :200-201/:232） |

## 3. 分步清单（按依赖排序）

1. **待办信封加顺延计数字段**：`core_logic/todo/todo.dart` 的 `todoSchemaVersion`（:90，当前 2；开工时按 PA-1A 合入后的实测值再 +1）加一版，新增 `postponeCount` 归一化函数（非负 int，缺省 0），信封迁移仿 1→2 先例（:446-457）补默认 0、幂等、零追发、不动 `test/l1_golden/` JS 金样本。读盘迁移链的调用点在 `storage_service.dart`（同上，工单原漏列）。
2. **顺延计数落命令层写口径**：`agent/commands/todo_commands.dart` 的 `edit()`（:157）在 sanitized 剔除 `postponeCount`（:186 `remove('deadlineRevision')` 同位置加一行）、`dueISO` 落库值严格变晚时 +1 / 不变或变早时保持（比较编辑前后落库值，口径仿 :218-231），`complete()` 成功时清零。顺延计数清零还要落另外两条完成入口：`PersistedTodoRepository.complete`（`persisted_data.dart`）与 `TodoCompleteTransaction.run`（`todo_complete_action.dart`），只清被完成这一条、下一期不动（工单原漏列，经主会话授权补入）。
3. **新建纯计算模块**：新文件 `core_logic/ritual/daily_ritual_logic.dart`（纯 Dart、零 Flutter、时钟与数据全部注入）实现——X = 今日日程数（逐事件用 `scheduleOccurrencesInRange`（`agent/schedule_rules.dart:101`）判今日是否发生，含全天事件）；Y = 今日到期 + 已逾期未完成待办数（与简报待办块同口径，`services.todo.list(scope:'today'/'overdue')`，`agent/briefing.dart:354-357`）；Z = 习惯信封当日应打卡习惯数（`habits` 列表，`storage/envelope.dart:451` / `Habit` :461）；日程占用 = 有起止事件 `endTime − startTime` 之和、跨天只计落入当日段、全天事件只计件不计时长（`startTime` null = 全天，`envelope.dart:706-707`）；待办预估 = Σ`estimatedMinutes` 有值按实值、无值按 0、不写回字段（A6；求和集合 = 今日到期 + 已逾期未完成的全部待办，主会话的读法、用户尚未确认，见 README §14 第 6 项）；空闲 N = 窗口 − 日程占用 − 待办预估，负数归 0 并标超量，分项可展开；Top3 推荐排序 = 已逾期 > 今日到期（有截止时刻者优先）> 日程关联待办（`linkedTodoId`）> 创建早；超量判定 = 时长主阈值（占用 + 预估 > 窗口即「排不下」；移走项口径（评审 P3 落定）：设计文档 §3.5 的「优先级」在待办域无可计算字段（`core_logic/todo/todo.dart` 全文无 priority/优先级，核对确认），故落为 **Top3 推荐排序位次即优先级**——候选集 = 当日计划内 Top3 待办，位次越靠后优先级越低，同位次比 `estimatedMinutes`、更长先移，选 1–2 项列出）+ 件数辅提示（Top 3 外今日到期未排入 N 项）；习惯不进时长阈值（A4）；晚间 A/B 计数（A 按待定项 1 的已拍板口径：当天完成待办数（`completedAt` 落当日）+ 当天已结束日程数（今日发生且结束时刻已过；全天事件在发生日计 1）；B = 当天未完成且到期日为今天的项数）。
4. **新建草稿键与草稿存储**：`storage/envelope.dart` 的 `StorageKeys`（:276）新增 `dailyPlan` 常量；新文件 `storage/daily_plan_store.dart` 实现草稿读写（内容 = 晨间推荐 3 件 + 用户勾选 + 晚间复盘数；次日 00:00 失效不补推不留历史；不进 `exportBackup` 的追加键列表，`storage_service.dart:3040-3065` 区段不动）；清空口径已拍板（用户 2026-12-11 开工确认：新增清空槽，README §14 第 4 项）：`storage_service.dart` 的 `clearSlots`（:154-167）尾部追加槽、`kClearJournalVersion`（:174）+1、补旧版本槽位名表。流程下发的本步摘要里还带着「回退（expire）…」的措辞——那是写单时的备选，已不采用，以本节为准。
5. **新建仪式聚合层（含全部仪式轻偏好键常量定义，供步骤 6 / 7 消费）**：新文件 `agent/daily_ritual.dart`——`DailyRitualBuilder`（晨/晚草稿构建，读失败域如实标「读取失败」（同 `BriefingCopy.readFailed`，`agent/briefing.dart:166-167`）、其余域照常、N 标「按可读数据估算」）；本步定义全部仪式轻偏好键常量与默认值：仪式开关（默认开）、晨/晚推送时刻（默认 07:30 / 20:00）、可用窗口起止（默认 08:00–22:00）、晨/晚频控日期键两枚；`DailyRitualFrequency` 晨晚各一枚频控键（键 = 本地日 `todayIso()`，`agent/date_utils.dart:15`；同形 `BriefingFrequency` :126-132 / `SettingsBriefingFrequency`，`settings/settings_store.dart:221-236`）；确认动作经 `TodoCommands` / `ScheduleCommands` 落库并为 3 件各落一条提醒（提醒配置走现有 `reminder` 形状；默认取待办 reminder 闭集的 `atDeadline` 模式——仪式自定默认、不沿用待办新建默认 `kTodoNewTaskDefaultReminder` = `mode:'default'`（`agent/commands/todo_commands.dart:553-555`，全局提前量），形状与 `agent/schedule_rules.dart:142` 的 `kScheduleDefaultReminder` 同形；顺延后提醒重算复用 `planTodoReminder`，`notify/reminder_planner.dart:304`，不另起提醒计算管线）；顺延只走 `todo.update` 背后的 `edit()`、改期只走 `schedule.update`（`startDate`/`endDate` 各 +1 天、时刻不变；`linkedTodoId` 关联待办不同步改期，`agent/commands/schedule_commands.dart:141` 起）；`cards.dart` 的 `CardModule`（:73）新增 `ritual` 值（枚举值数以开工实测为准，见 §6）并同步 `chat/widgets/result_card.dart` 三处 switch（:802/:835/:864）。晚间标题按 B 的定义写「今天完成 X 件，Y 件今天到期没完成」，不照设计 :291 模板的「顺延了 B」（出卡时这些项还没顺延；主会话读法、用户尚未确认，见 README §14 第 7 项）。
6. **挂触发与推送（排程为仪式自己的两条每日任务）**：既有触发源没有仪式相位——`notify/reminder_scheduler.dart` 是签名级 stub（全文 116 行，`abstract class ReminderScheduler` :90，无实现可挂），真实每日点在 `notify/background_scan.dart` 的 `registerScanTasks`（每日 08:05 + 6h 兜底，`kDailyScanHour`/`kDailyScanMinute` :50/:53）——晨 07:30 早于它、晚 20:00 不在任何相位。本步为仪式**注册自己的晨/晚两条每日排程任务**（推荐复用 `todo_alarm_bridge` 的 AlarmManager 每日闹钟通道保准点；备选 workmanager 每日任务、接受系统 batching 分钟级漂移并如实告知），时刻读步骤 5 定义的轻偏好键（用户可改，改后重排）——这是对「每日定时点」触发源结构的**新增扩展**，不改既有三触发源行为、不把仪式塞进待办提醒账与发布门（`publish_gate.dart` 八关绑定 deadlineRevision/generation/待办对象，仪式不适用）；「不另起管线」的豁免边界在此声明：**只有排程是仪式自己的，发布仍走 `notification_service`/`notify_gateway` 既有通道**。触发条件按 §3.1（晨间三域任一非空才推、全空只在今日页显示一行「今天没有待办、日程与习惯」；晚间有当日记录或到期项才推），每自然日一次；推送文案晨间含 X/Y/Z/N 四数、晚间含 A/B 与三句话事实；DND 语义按拍板落实现与注释——判定读同一 `db['dnd']` 开关（`core_logic/core/core.dart:1080` 同源）与设置页窗口（`notify/dnd_window.dart` 解析），实现取**排程期顺延**：目标时刻落窗时把该次闹钟直接排到窗口结束后的下一时刻（复用窗口解析，不依赖待办发布门的 defer 机制），频控键不当场消费；当日首次进对话出晨间卡挂在 `chat/chat_controller.dart:2485` 简报装配点旁、用独立频控键、互不重复推送。
7. **设置页 UI 与接线（键常量与默认值已在步骤 5 定义，本步只消费）**：`settings_models.dart`（`SettingsState` 字段与常量接线，`dndEnabled` 默认 false 的同层先例）、`settings_store.dart`（键读写）、`settings_controller.dart`（读写接线）、`settings_page.dart`（「每日规划仪式」开关默认开、关 = 晨晚整段跳过、开关只控推送与入口展示不删当日草稿，形态仿简报开关行 :461-476；晨/晚推送时刻与可用窗口起止编辑行，默认 07:30 / 20:00 / 08:00–22:00），anchor 仿 `'notify.briefing'`（:474）命名如 `'ritual.enabled'`；时刻 / 窗口改动后经步骤 6 的排程入口按新值重排两条每日任务。
8. **新建「今日规划」页与入口**：新文件 `today/daily_plan_page.dart`（晨间草稿卡：标题行「今天有 X 个日程、Y 个待办、Z 个习惯，空闲 N 小时，要排哪 3 件最重要的事？」N 保留 1 位小数、Top3 推荐为默认勾选可替换、分项可展开的 N 计算过程（日程占用 / 待办预估两行）、超量文案含「排不下」与具体移走项名、件数辅提示；晚间复盘卡：A/B、三句话中性事实、每任务「已顺延 N 天」（≥3 天标出、不催办）、「明天继续」逐条顺延与「不用了」关闭不再追问）；`today/today_page.dart` 顶部加入口行（不动既有 5 section :273-322）；通知点开经深链落本页（仿既有 `notify/todo_deep_link.dart` 通道）。

## 4. 测试计划

每步都有对应测试与有效断言；「不许出现没有有效断言的测试」——下表每行列出断言要点。

| 步骤 | 测试文件（相对 `cc_helper_app/test/`） | 断言要点 |
|---|---|---|
| 1 | `core_logic/todo_v2_migration_test.dart`（扩展） | 旧版任务迁移后 `postponeCount == 0`；迁移幂等（跑两遍结果一致）；信封 version 为新值；`updatedAt` 原样保留；`l1_golden` 路由映射不变（JS 金样本 fixture 未动） |
| 2 | `agent/commands/commands_test.dart`（扩展） | `edit()` 把 `dueISO` 显式改晚 → `postponeCount` +1 且 `deadlineRevision` +1（:218-231 现口径不回归）；仅改提醒配置 → 两数都不变；patch 直带 `postponeCount` → 被剔除（值不落库）；`complete()` 后 `postponeCount == 0`；完成的任务不可编辑（:181 既有口径不回归） |
| 3 | `core_logic/ritual/daily_ritual_logic_test.dart`（新） | X：`repeat:'daily'` 事件经 `scheduleOccurrencesInRange` 口径在今日计 1 件；跨天日程（昨 20:00–今 02:00）只计当日 2 小时；全天事件（`startTime` null）只计件不计时长；Y：今日到期 + 已逾期未完成数（与简报 `todoDetail` 口径一致，`briefing.dart:187-188`）；Z：`createdAtLocalDay` ≤ 今日的习惯数；N：窗口 − 占用 − Σ`estimatedMinutes`（无值按 0、不写回字段），负数归 0 并标超量；Top3 排序四档（已逾期 > 今日到期带截止 > `linkedTodoId` 关联 > 创建早）；超量时移走项 = Top3 候选内位次最靠后（推荐排序位次即优先级，越靠后越低）、同位次 `estimatedMinutes` 更长者先移，列 1–2 项；候选集断言 = 当日计划内 Top3（Top3 外项不进移走建议，只进件数辅提示）；习惯不计入时长阈值；A = 当天完成待办数 + 当天已结束日程数（全天事件在发生日计 1；待定项 1 已拍板）、B = 未完成且到期日为今天；任一域读失败输入 → 该域标「读取失败」、N 标「按可读数据估算」、其余域照常 |
| 4 | `storage/daily_plan_store_test.dart`（新）；清空槽已拍板新增，另扩 `storage/clear_journal_test.dart`、`storage/clear_cross_engine_test.dart`、`storage/data_clear_module_test.dart` | 草稿写入后当日可读、次日键失效不返回；`exportBackup()` 产物不含 `dailyPlan` 键（备份键 = 开工实测（按批次序 PA-0D 后为 21）+ 0 不回归，对照 `storage_export_clear_queue_test.dart` 现钉子）；`clearSlots` 含新槽且总数 = 开工实测 +1、journal 新版本号、在途旧版本 journal 仍按自身 entries 还原（`clear_journal_decode_test.dart` 同法）；清空全部后草稿键被删 |
| 5 | `agent/daily_ritual_test.dart`（新） | 晨/晚频控各每自然日一次（`alreadySent`/`markSent` 语义，键 = 本地日）；确认前：查库断言待办 / 日程 / 提醒均无任何写入、无通知发出；确认后：3 件各落一条提醒（`reminder` 形状、默认 `atDeadline`）；顺延走 `todoCommands.edit()`（`dueDate` = 次日、`deadlineRevision` +1、`postponeCount` +1、提醒经 `planTodoReminder` 重算）；改期走 `scheduleCommands.update()`（`startDate`/`endDate` 各 +1、时刻不变、`linkedTodoId` 待办不动）；晚间三句话为中性事实行（同 `weekly_summary.dart` :88-89 的行纪律：每行 ≤200 字）、文案断言不含「超支 / 花太多 / 建议 / 坚持得不好 / 效率」等评价词；`CardModule.ritual` 出卡不炸 `result_card.dart` 三处 switch |
| 6 | `notify/daily_ritual_trigger_test.dart`（新） | 晨间触发条件：三域任一非空才推、全空不推；晚间：有当日记录或到期项才推、全无不推；排程注册断言：晨/晚两条每日任务已注册且触发时刻按轻偏好键计算（默认 07:30 / 20:00，用户改后重排按新值）；免打扰开启 + 目标时刻落窗 → 排程期顺延断言：闹钟被排到窗口结束后的下一时刻、频控键未消费；免打扰默认关（`db['dnd'] != true`）时按原时刻排程；仪式开关关 → 晨晚整段跳过且不写频控键；触发判定一律注入时钟断言，不依赖真实到点 |
| 7 | `settings/daily_ritual_settings_test.dart`（新） | 开关默认开；关掉后仪式推送与入口整段跳过、当日草稿不被删除；时刻与窗口修改持久化（轻偏好键读写）；窗口改后 N 重算（经步骤 3 计算函数断言新值）；anchor 可点（仿 `settings_row_hitarea_test.dart` 断法） |
| 8 | `today/daily_plan_page_test.dart`（新）；`today/today_page_test.dart`（扩展） | 页面标题行渲染 X/Y/Z/N 四数且与注入数据一致；Top3 默认勾选、替换后草稿更新；N 分项展开可见「日程占用 / 待办预估」两行；晚间卡「明天继续」逐条触发顺延、「不用了」后不再追问；`today_page_test.dart` 回归断言既有 5 个 section（`'到期与逾期待办'`/`'今天的日程'`/`'物品到期'`/`'今天的习惯'`/`'昨晚睡眠'`，`today_page.dart:273-322`）与入口行共存、section 数不变 |
| 回归 | `agent/briefing_test.dart`、`notify/reminder_planner_test.dart`、`storage/storage_export_clear_queue_test.dart` | 简报 6 块与频控不回归；提醒管线确定性层不回归；备份导出键列表不含新键 |

## 5. 行为与边界纪律对照清单（供评审员逐条核对）

设计文档 §4（:322-327）逐条 + 总则直接相关条目：

| # | 纪律条目 | 出处 | 工单落点 |
|---|---|---|---|
| 1 | 草稿先预览、用户确认后才落提醒；确认前不写待办 / 日程 / 提醒的任何字段，不发任何通知 | §4 第 1 条 | 步骤 5（确认动作才走命令层）；测试 5「确认前查库无写入」 |
| 2 | 超量提示只呈现事实（时长、件数、建议移走的项），不出「你太贪心了 / 效率太低」类评价 | §4 第 2 条 | 步骤 3 / 8 文案；测试 5 评价词断言 |
| 3 | 体重 / 支出 / 习惯三句话总结只呈现事实，不出评价与建议 | §4 第 2 条 | 步骤 5（复用周摘要「中性事实行、不评价、读失败如实标」文案纪律，`memory/weekly_summary.dart:51-69`；不复用其周粒度聚合函数）；测试 5 |
| 4 | 晨间与晚间各每日一次 | §4 第 3 条 | 步骤 5 / 6 频控（独立键）；测试 5 / 6 |
| 5 | 用户未确认的草稿当日失效，不补推、不留历史 | §4 第 3 条 | 步骤 4（草稿存储次日失效）；测试 4 |
| 6 | 顺延是用户逐条点的动作，不批量自动顺延 | §4 第 4 条 | 步骤 5 / 8（「明天继续」逐条）；无任何批量顺延入口 |
| 7 | 同一任务连续顺延只如实标天数，不催办；不设强制上限、不自动删除 | §4 第 4 条 / §3.4 | 步骤 8 晚间卡「已顺延 N 天」≥3 标出；测试 8 |
| 8 | 不调 LLM、不依赖 key、无 key 照常出仪式（PRO-AC-15） | §2 目标 4 / 简报同纪律（`briefing.dart:20`） | 全部步骤零网络；测试 3 / 5 纯注入无网络桩 |
| 9 | 读失败不伪装 0：任一域读失败 → 该域如实标「读取失败」、其余域照常、N 标「按可读数据估算」（F9.3 / PRO-AC-10，`briefing.dart:166-167`） | §3.3 / §4 | 步骤 3 / 5；测试 3 |
| 10 | 所有规划草稿一律「建议 + 用户确认」，不静默写库、不静默排程 | 总则评价纪律 | 步骤 5；测试 5 |
| 11 | 歧义不猜值；写入以落盘成功为成功 | 总则「不说谎」 | 步骤 5（命令层 `CommandOutcome` 失败如实回码，`todo_commands.dart` / `schedule_commands.dart:180-182` 既有回码不掩盖） |
| 12 | 开关关 = 晨晚整段跳过；开关只控推送与入口展示，不删已生成草稿 | §3.1 | 步骤 6 / 7；测试 6 / 7 |
| 13 | 三域全空时晨间不推，只在打开今日页时显示一行「今天没有待办、日程与习惯」 | §3.1 | 步骤 6 / 8；测试 6 / 8 |
| 14 | 无 `estimatedMinutes` 的待办按 0 分钟计、不做默认估算、不写回字段 | §3.3 / A6 | 步骤 3；测试 3 |

## 6. 口径变化（计算过程与前后数字）

按总则「口径重算规则」（设计文档 :37-42）：本批落地后以 `tools/census.mjs` 实测为准，对不上停等人。基线表数字是 main `be345bc` 的（:54-66）；本批开工时前面批次（PA-0A~PA-1A）已按各自工单改过口径，本表只记**本批增量**。

| 口径 | 开工预期 | 本批变化 | 落地后 | 计算过程 |
|---|---|---|---|---|
| Agent 工具 | 按 census 实测（PA-1A 后不变，仍为其前累计值） | **+0** | 实测 + 0 | 仪式复用现有 `todo.update` / `schedule.update`（`todo_tools.dart:611` / `schedule_tools.dart:632`），不新增 specs() 实例 |
| 备份键 | 按 census 实测（PA-0D 后 21；本批不受前面批次影响的增量口径：+0） | **+0** | 实测 + 0 | 草稿键不进 `exportBackup` 追加键（`storage_service.dart:3040-3065` 区段 9 键不动）；A7 已定不进备份 |
| 清空槽 | 12（基线，:60）→ PA-0D 后 13；开工以实测为准 | **+1**（2026-12-11 已拍板「新增清空槽」） | 实测 + 1（README 批次表预期 14） | `clearSlots`（:154-167）尾部追加，既有槽下标不动 |
| journal 版本 | v6（基线，:61）→ PA-0D 后 v7；开工以实测为准 | **+1**（随清空槽升版） | 实测 + 1（README 批次表预期 v8） | 新槽表升版，补旧版本槽位名表（仿 `kClearJournalV5SlotNames`，`storage_service.dart:176` 起）；在途旧版本 journal 仍按自身 entries 还原 |
| ModuleKey | 开工以 census 实测为准（按批次序 PA-0D 合入 P1-3 后为 9） | **+0** | 实测 + 0 | 「今日规划」页不是数据中心模块，不加 `ModuleKey` 值 |
| `CardModule` | 开工实测（`cards.dart:73` 起逐值点数；按批次序 PA-1B 合入加 `preferenceCandidate` 后为 11；写单时点 HEAD 为 10，不作为施工依据） | **+1** | 实测 + 1（按批次序应为 12） | 新增 `ritual`；同步 `result_card.dart` 三处 switch（:802/:835/:864），漏改编译不过（cards.dart :91-92 注释） |
| `todoSchemaVersion` | 2（`todo.dart:90`）→ PA-1A 合入后 +1；开工以实测为准 | **+1** | 实测 + 1 | 加 `postponeCount` 字段走迁移链；版本号只能串行递增（与第三章同文件重叠，见风险 6） |
| 存储键 | — | **新增 1 个独立键** | `shelf-life-manager-v1_daily_plan` | 蛇形与既有键一致；独立键不入八模块信封（`chat` 键 :300-303 先例：主信封不新增值） |
| 今日页 section | 常驻 5（基线，:64） | **不变** | 5 | 只加入口行；`_missedSection` 置顶区行为不变（:232） |

## 7. 验收对照（设计文档 §6，:336-343 逐条）

| # | 验收标准 | 映射 |
|---|---|---|
| 1 | 晨间 07:30 推送文案含 X/Y/Z/N 四个数且与当日数据一致；用户未点确认前，待办 / 日程 / 提醒均无任何写入（查库验证） | 测试 6（文案四数与排程注册）+ 测试 5（确认前查库无写入）；人工走查：真机收推送比对四数。前置条件：免打扰开关默认关（见待定项 3——开启免打扰时 07:30 排程期顺延至窗口结束送达，验收以默认配置为准） |
| 2 | 点「确认今日计划」后，3 件各落一条提醒；提醒到点正常响，未送达时进 P0-3 未送达中心 | 测试 5（3 条提醒落库）；到点响铃与未送达进中心走既有管线（`reminder_planner.dart:304` + `missed_reminders.dart`），本批只做回归（`notify/reminder_planner_test.dart`），不新造管线测试；人工走查真机响铃 |
| 3 | 空闲 N 的计算可复算：日程占用与待办预估分项展示，与 §3.3 口径一致；无 `estimatedMinutes` 的待办按 0 分钟计 | 测试 3（各口径分量断言）+ 测试 8（分项展开 UI） |
| 4 | 超量时文案含「排不下」与具体可移走的项名；点「移到明天」后该待办 `dueDate` 为次日且只改这一条 | 测试 3（移走项推荐）+ 测试 5 / 8（文案与顺延落库、「只改这一条」断言其余任务不变） |
| 5 | 晚间 20:00 复盘卡的 A/B 与当日完成 / 未完成数一致，三句话总结与当日体重 / 支出 / 习惯事实一致，无评价词 | 测试 5 / 6（A/B 计数、事实行、评价词断言）；A 的日程侧口径按待定项 1 的已拍板结果落地（当天完成待办数 + 当天已结束日程数） |
| 6 | 任一域读失败时该域标「读取失败」，其余域照常，空闲 N 标「按可读数据估算」 | 测试 3 / 5（读失败注入断言） |

## 8. 风险与待定项

1. **（用户 2026-12-11 开工确认已拍板：按下面的推荐口径）晚间复盘 A 的日程侧口径。** 设计文档 :291 写「A = 当天完成待办数 + 完成的日程数」，但日程域无完成状态概念：`ScheduleEvent`（`envelope.dart:676-744`）无任何完成字段，`schedule_commands.dart` 全文无 completed/done，`core_logic/` 下无 schedule 目录——核对与独立复核均判成立。**推荐口径（本工单主线）**：A = 当天完成待办数（`completedAt` 落当日）+ 当天已结束日程数（今日发生且结束时刻已过；全天事件在发生日计 1）——不改日程域存储结构、语义贴近「完成的事」。备选：只数完成待办（文案去掉日程）——不采用。拍板结果只影响计数函数与文案，不影响存储与迁移；步骤 3 / 5 与测试 3 / 5 按此落地。
2. **（用户 2026-12-11 开工确认已拍板：新增清空槽）草稿键清空口径。** 设计文档 :361 同段「清空槽 12 个不变」与「推荐清空全部时一并删除」自相矛盾（核对 + 复核均成立）；`chat` 键先例明写槽位表冻结（`envelope.dart:300-301`）。README §10 / §14 第 4 项即此等人点，用户已选推荐项「新增清空槽」。本工单按此落地（槽 +1、journal +1）；回退口径（expire，槽表零改动）仅留档、不执行；按 README §10，沿用已确认计划时此口径不再改。
3. **（工单已拍板；2026-12-11 开工确认时已向用户报备，未提异议）仪式链路的免打扰语义。** 核对判「部分成立」并以复核证据为准：两道闸都受同一 `db['dnd']` 开关门控（内层 `coreInDnd` 的 `if (db['dnd'] != true) return false`，`core.dart:1080`；默认 false，`core.dart:127`），差别只在窗口来源（内层硬编码 22:00–08:00，`dnd_window.dart:12/:16/:19`「只会更严」；外层可配置偏好，`settings_models.dart:125/:128`）。**默认配置（免打扰关）下 07:30 推送不被挂起，验收 §6 第 1 条成立。** 本工单拍板：判定读同一 `db['dnd']` 开关与设置页窗口、不特例豁免；实现取**排程期顺延**（工单评审 P1 后修正：待办发布门的 defer/挂起不消费机制绑定 deadlineRevision/generation/待办对象（`publish_gate.dart` 八关），仪式推送不适用，原「沿用 `reminder_scheduler.dart:19-21` 既有语义」表述不成立）——目标时刻落窗时该次闹钟直接排到窗口结束后的下一时刻、频控键不当场消费；用户开启免打扰时晨间推送在窗口结束后送达，晨间草稿仍在对话内入口可得。此为设计文档未写的缺口（第二章全文无 DND 字样），已按工作流规则属「文档矛盾记总账」类，请评审与开工确认时知悉。
4. **顺延计数 +1 的触发面比文档字面略宽（工单已拍板；2026-12-11 开工确认时已向用户报备，未提异议）。** 设计文档 :312 只写「顺延到明天时 +1、完成清零、其余清零口径实现时核对」。`todo.update` 是通用写入口，无法区分「仪式顺延」与用户手动改期。本工单拍板：`edit()` 中 `dueISO` 落库值**严格变晚**即 +1（含对话里「把 X 挪到明天」），变早或不变保持，完成清零——语义统一、无需给命令层加来源标记。若要求收紧为仅仪式动作，在 `edit()` patch 加来源标记即可，属小改动，用户如另有限定再改。
5. **对 PA-1A（第三章）的单向依赖。** `estimatedMinutes` 字段由 PA-1A 先行落地（README §4 顺序锁定）。若运行顺序有变，本批空闲计算退化为「全部按 0 分钟计」（A6 既有口径），日程占用与超量提示不受影响，但验收 §6 第 3 条的「有值按实值」分支无从测试——2026-12-11 开工确认：批次顺序未变（PA-1A 先于本批），按「有值按实值」验收。
6. **与第三、四、五章的重叠文件（先后施工时先合入者改后合入者必须跟着改）。** 核对 overlapFiles 摘录：`envelope.dart`（本章草稿键；第三章 `estimatedMinutes`、第四章 `scheduled_tasks` 键都动此文件）；`todo_commands.dart`（本章顺延计数与第三章预估时长都在待办写路径 `deadlineRevision` 相邻逻辑）；`core_logic/todo/todo.dart`（两章各加一个待办字段都走迁移链，版本号只能串行递增——PA-1A 在前）；`today_page.dart`（本章入口行；第三章 §3.3 冲突检测声明做「今日页时间轴」）；`storage_service.dart`（本章槽位（若主线）与第四章清空槽 +1 合并时槽位顺序与 journal 版本必须合并重算）；`settings_page.dart`（多章都加设置行，设置组结构会反复变动）。本批施工前先确认 PA-1A 已合入并以其为准。
7. **测试新增目录**：`test/core_logic/ritual/` 为新目录（`test/core_logic/` 下按域建子目录先例存在：alerts / expiry / rule / sleep / weight）。
8. **不验域**：真机响铃、系统通知点击深链到页，属于人工走查项（验收对照第 2 条与步骤 8），单测只覆盖到排程注册与落点路由的确定性层；推送准点性受所选排程通道特性影响（AlarmManager exact 需授权引导，`exact_alarm_guide` 既有链路；workmanager 周期任务有系统 batching 分钟级漂移），人工走查覆盖，自动化断言不承诺准点。
9. **（产品待决）卡片上改提醒的入口（评审 C3）。** 设计 :289 写「用户可在卡片上改」，工单步骤 8 只要求勾选与确认；本批没做编辑入口（数据通路 `confirmPlan(reminder:)` / `RitualPlanItem.reminder` 已留好，补 UI 不用改存储与命令层）。是否补入口、补成什么样待产品拍板；代码注释里如实标着。
10. **（产品待决）取消完成是否恢复顺延计数（评审 C11 / T7）。** 本批按设计字面：完成清零、取消完成不恢复；测试按现口径钉住并在注释里写明来由。要恢复得在完成时暂存旧计数（新字段或旁路存储），会牵动待办 schema 与迁移，须另开一批。
