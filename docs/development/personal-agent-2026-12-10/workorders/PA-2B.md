# PA-2B 施工工单：实现 P1-C 定时任务中心（记忆与定时执行分离）

- 批次：PA-2B（LEDGER.md:41「实现 P1-C 定时任务中心」）
- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第四章（:525-683），总则（:10-52）与基线口径表（:54-66）
- 上游依赖批次：PA-0A～PA-0D（四个分支合并）、PA-1A（第三章 P1-B 中文时刻解析器）、PA-1B、PA-2A 均在本批之前施工（LEDGER.md:30-41）
- 本批性质：实现批（非合并批），全部在当前分支上新增/修改
- 行号口径：本文行号为写单时点的核对值（be345bc 基线；当前 HEAD 2f15d4fe 应用代码与基线等价）。PA-0A～PA-2A 先行合入后，被引文件（settings_page.dart、today_page.dart、storage_service.dart、envelope.dart、tool_registry_impl.dart 及其测试等）会实质变动，**施工一律按符号名定位，不以行号为准**。
- 步骤摘要口径：流程逐步下发的「本步摘要」取自写单时的 `plan.json`，其中第 9 步仍写着「待开工确认拍板，暂不施工」——那是拍板前的措辞。用户已于 2026-12-11 开工确认时拍板（巡检「做：新增独立设置项」、错过计数「回到前台时补算」），施工内容以「三、分步清单」正文为准；摘要与本单正文不一致时按正文施工，不必为此停下再问。

---

## 一、目标与范围

### 目标

1. 新建独立的定时任务中心：数据模型、独立存储键、独立任务表，与待办列表、记忆页互不混淆（设计文档 §2 :540-545）。
2. 对话创建复用：「每周一 9 点提醒我交物业费」解析成草稿，用户确认后才生效；草稿进程内内存、不落库（§3.3 :582）。
3. 执行全部走本地规则、不调 LLM；提醒复用 `reminder_planner.dart` 确定性计算层与 PublishGate 发布门，不另起管线（§2 :544、§4 :612）。
4. 触发规则复用待办 repeat 五档闭集（§3.2 :570），下次执行时间为读侧投影不落盘（§3.1 :559、§3.2 :574）。
5. 落地 5 个 agent 工具与定时任务中心页（设置页 + 今日页双入口，模块数不变，§9-C7 :680）。
6. 物品到期巡检提醒做成设置项：提前 N 天（默认 3 天），每天首次打开 APP 检查一次，有 N 天内到期的物品就提醒一次（§5 :617、§9-C5 :678；用户 2026-12-11 开工确认拍板「做：新增独立设置项」，见步骤 9）。

### 明确不做项（防顺手扩范围）

1. **不做 Cron 表达式用户输入**：`devCronParse` / `devCronNext`（`lib/core_logic/kit/dev_tools.dart:1112/:1147`）本身不动、不接入任务中心写路径（§3.2 :575、§7 :635）。注意 kit golden 脚手架引用这两个函数（`test/l1_golden/kit_runner.dart` 与 `tool/l1_golden/`），不碰它们即无冲突。**storage golden 另算**：新增备份键需在 `test/l1_golden/storage_runner.dart` 的 `_sortedExportKeys` 排除清单扩一项（fixture 本身不动，见修改清单），这是允许且必要的例外。
2. **不做执行记录表**：属 P1-E 范围，本章只按 §3.4 :594 定预留接口字段（`time` / `source='scheduled_task'` / `taskId` / `action` / `result` / `error`），P1-E 未做之前执行结果只存任务自身 `lastRunAt` / `lastResult` / `lastError`，**不另建表**（:618）。
3. **不做云端定时执行**：无后端无账号；关机 / 强停后到点不执行是系统边界，如实写进任务行说明，不当成 bug 修（:619）。
4. **不把定时任务与记忆混表**：两表分离是设计前提（:620）。
5. **删除不做 agent 工具**：只在界面上走确认门（§9-C6 :679 已定）。
6. **不新增数据中心模块**。按第六节的批次基线，`DataCenterModule` 保持 8 值，`ModuleKey` 保持 9 值（PA-0D 已加入 `ledgerBudget`）。
7. **主信封 schemaVersion 5 冻结不动**：新键照 notes/habits/schedule/sleep 独立键先例，不进主信封（`lib/storage/envelope.dart:337/:347/:355` 注释先例；§7 :639）。
8. **记账联动不新增 actionKind**：用 `remind` 动作表达「到点提醒记账」，不自动入账、不强制（§5 :617、§9-C5 :678）。
9. **巡检不进定时任务表**：巡检提醒由步骤 9 以独立设置项实现（用户 2026-12-11 开工确认拍板「做：新增独立设置项」，见「八、风险与待定项」第 1 条）；巡检不由用户自建定时任务创建、不新增 agent 工具、不新增 `actionKind`（§5 :617）。
10. 不动第六章 / 第七章范围（ledgerBudget、notes 搜索等多会话/账本功能各归各批）。

---

## 二、涉及文件清单

### 命名口径（开工前钉死，防 census 对账失灵）

`tools/census.mjs` 两处计数正则的字符类不含下划线（`payload\['([A-Za-z.]+)'\]` 读备份负载键、`ClearSlot\('([A-Za-z.]+)'` 读清空槽名；census.mjs :160/:184 一带），而既有 20 个负载键与 12 个槽名全部是驼峰或单词（`personalMemory`、`weeklySummaries` 等）。**本批四处命名钉死如下，不许改成蛇形字面量**：

| 层 | 名字 | 说明 |
|---|---|---|
| `StorageKeys` Dart 常量名 | `scheduledTasks` | `envelope.dart` 新常量 |
| 键字符串值 | `'shelf-life-manager-v1_scheduled_tasks'` | 设计文档 §7 :639 推荐名，**不变**——它是字符串值，census 正则不读它 |
| 备份负载键名 | `scheduledTasks`（`payload['scheduledTasks'] = …`） | 驼峰，census 源码侧可数；蛇形会使 backupKeys 少数 1 → 对账 ok=false |
| 清空槽名 | `scheduledTasks`（`ClearSlot('scheduledTasks', StorageKeys.scheduledTasks)`） | 驼峰，同上；蛇形会使 clearSlots 少数 1 |

不采用「先改 census.mjs 字符类」路线：该工具是全流程对账工具，改它超出本批文件清单且影响其他批次，留给流程层决定；施工按上表驼峰落名即可对账。

### 新增

| 路径 | 内容 |
|---|---|
| `cc_helper_app/lib/core_logic/scheduled_task/scheduled_task.dart` | 定时任务纯模型：`ScheduledTaskRecord`（字段表见 §3.1 :551-564）、触发规则结构化 Map、repeat/weekday/dayOfMonth 归一函数（照 `todoNormalizeRepeat` 先例，`lib/core_logic/todo/todo.dart:266`）、id 生成（同构现有口径，见下）。纯 Dart 零 Flutter 依赖（总则 :33 分层纪律） |
| `cc_helper_app/lib/core_logic/scheduled_task/next_scheduled_run.dart` | 纯函数 `nextScheduledRun`：按触发规则算下次执行毫秒时间戳；借鉴 `devCronNext`（`lib/core_logic/kit/dev_tools.dart:1147`）遍历思路但独立实现；读侧投影 |
| `cc_helper_app/lib/agent/commands/scheduled_task_commands.dart` | 命令层：建任务 / 暂停 / 恢复 / 手动执行 / 删除（删除走确认门，`lib/agent/confirmations.dart` 复用）；标题 1–50 码点等校验在命令层（§3.1 :554） |
| `cc_helper_app/lib/agent/tools/scheduled_task_tools.dart` | 5 个工具 spec 与执行：`scheduled_task.add / query / pause / resume / run`（§8 :656-664） |
| `cc_helper_app/lib/storage/scheduled_task_store.dart` | `ScheduledTaskStore`：独立键读写（照 `ScheduleStore` 形态）、`exportEnvelope` 静态方法（备份用，照 `ScheduleStore.exportEnvelope` 先例，`lib/storage/storage_service.dart:3061` 调用形态）、会话草稿（照 `drafts` 表先例，`lib/storage/storage_service.dart:429`，`getDraft` :609 / `setDraft` :612） |
| `cc_helper_app/lib/notify/scheduled_task_engine.dart` | 执行引擎：到点触发、复用 reminder_planner 计算 + PublishGate 同口径防重投、三动作执行、执行结果写回 |
| `cc_helper_app/test/core_logic/scheduled_task/scheduled_task_model_test.dart` | 模型与归一测试 |
| `cc_helper_app/test/core_logic/scheduled_task/next_scheduled_run_test.dart` | 下次时间纯函数测试 |
| `cc_helper_app/test/storage/scheduled_task_store_test.dart` | 独立键存储测试 |
| `cc_helper_app/test/notify/scheduled_task_engine_test.dart` | 执行引擎与暂停恢复测试 |
| `cc_helper_app/test/agent/scheduled_task_tools_test.dart` | 5 工具测试 |
| `cc_helper_app/lib/notify/expiry_check.dart` | **步骤 9 巡检用**：纯函数——今天是否已检查（本地自然日频控）、按提前天数筛出即将到期的物品（复用 `lib/agent/expiry_rules.dart` 的 `statusOf`，:138）、汇总提醒的标题与正文；时钟、设置值、物品列表、频控日全部注入，零 Flutter 依赖，不读存储、不发通知 |
| `cc_helper_app/test/notify/expiry_check_test.dart` | 巡检判定、频控、免打扰顺延与读失败测试 |

### 修改

| 路径 | 符号 / 位置 | 改什么 |
|---|---|---|
| `cc_helper_app/lib/storage/envelope.dart` | `StorageKeys`（:276 类） | 新增 `scheduledTasks = 'shelf-life-manager-v1_scheduled_tasks'` 键（照 :339 notes / :343 habits / :351 schedule / :357 sleep 独立键先例，带「不进主信封（schemaVersion 5 冻结不动）」注释）；**同步解冻 :300-301 chat 键「槽位表已冻结 / 不归 clearAll 管」的注释表述**（本批清空槽 +1，该注释必须改写，否则与代码矛盾——已核实矛盾点，见待定项第 4 条） |
| `cc_helper_app/lib/storage/storage_service.dart` | `clearSlots`（:154-167）、`kClearJournalVersion`（:174）、旧版本槽位名表（:177 `kClearJournalV5SlotNames` 先例） | 尾部追加 `scheduledTasks` 槽；journal 版本在施工时实测值上 +1；为新旧版本各保留槽位名表（照 :177 先例与 :169-173 版本史注释） |
| `cc_helper_app/lib/storage/storage_service.dart` | `exportBackup`（:2911，追加键在 :3045-3068 区段） | 追加 `scheduledTasks` 负载键（驼峰，见命名口径）；读失败 / 损坏 → 整体导出失败（照 chat 读失败 `chatReadFailed` 先例，:2998-3011）；本批只做导出侧，恢复编排归 PA-3A（`exportEnvelope` 形状注释声明「供 PA-3A 逐键写链消费」） |
| `cc_helper_app/lib/storage/backup.dart` | 文件头「备份 JSON 当前为 20 键」（:11） | 键数按施工时实测改写 |
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | 注册表组装（头注释「合计 63 项」在 :22；注意头注释 todo「6 项」本身滞后、代码 7 项） | 注册 5 个新工具，键数注释同步 |
| `cc_helper_app/lib/agent/tool_executor.dart` | 幂等重放排除判断（:167-179，现 :170 `if (spec.id != 'todo.query')`） | `scheduled_task.query` 照同一读活先例排除幂等重放（建议改成排除集合写法，别再叠 if） |
| `cc_helper_app/lib/settings/settings_page.dart` | 设置组组装（:236 起）+ 新组函数（照 `_expiryGroup` :955 形态）；既有「保质期」组的行表（`_rows('expiry', …)`，:955 起） | 定时任务中心入口 + 任务行说明（含「关机 / 强停后到点不执行」系统边界文案）；**步骤 9**：既有「保质期」组内、临期阈值行下方新增「到期巡检提醒」行（形态仿临期阈值行与选项弹层 `_editThreshold` :973-987；**不新建组**——设置组数被 `settings_widget_gallery_entry_test.dart` 钉死） |
| `cc_helper_app/lib/today/today_page.dart` | section 列表（未送达提醒区在 :618 起） | 今日页入口（下一个即将执行的任务一行，点击进中心页） |
| `cc_helper_app/lib/chat/chat_controller.dart` | `onAppResumed()`（:2646-2651；触发源①「进入前台扫描」的入口，冷启动与回前台两个调用点都在 `chat_page.dart`） | 步骤 5：`runReminderScan()` 之后追加一次「定时任务到期检查」调用；步骤 9：追加一次巡检判定调用——都调引擎 / 巡检模块暴露的入口，本文件只接线、不放业务逻辑；**与 PA-2A 的叠加保留**：PA-2A 在简报装配点（`deliverBriefingIfNeeded` :2469 一带）挂晨间卡，本批只动 `onAppResumed`，两处互不覆盖 |
| `cc_helper_app/lib/notify/background_scan.dart` | `runHeadlessScan()`（:157；末尾调用 `runTodoReconcileSegment` :183-186） | 步骤 5：在末尾追加「定时任务到期检查」段——照 `runTodoReconcileSegment`（:193-205）的形态另写一个段函数，复用已自举的 `session` 与已读到的 `settingsPrefs`、不二次 bootstrap、失败如实吞掉并留给下一次扫描、不阻断 expiry 段与 todo 段；遵守文件头纪律（:10-21：后台 isolate 自建存储会话、扫完即弃、不引用主 isolate 单例；段函数不标 `@pragma('vm:entry-point')`）；**与 PA-2A 的叠加保留**：PA-2A 若已在 `registerScanTasks`（:239）旁增仪式排程注册，那一片原样保留 |
| `cc_helper_app/lib/settings/settings_models.dart` | 常量区（`kExpiryThresholdOptions` :45、`resolveExpiryThreshold` :55 近旁）与 `SettingsState`（:140） | **步骤 9**：增 `kExpiryCheckAheadOptions = <int>[1, 3, 7, 14, 30]`、`kDefaultExpiryCheckAheadDays = 3`、`int resolveExpiryCheckAheadDays(Object? raw)`（字符串闭集口径）；`SettingsState` 增 `final int expiryCheckAheadDays`（默认 3）并接 `copyWith` |
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys`（:33 起集中登记表） | **步骤 9**：增两枚轻偏好键 `expiryCheckAheadDays = 'cc_helper.expiry_check_ahead_days'`（设置值）与 `expiryCheckSentDate = 'cc_helper.expiry_check_sent_date'`（当日已检查的频控日）；读写形态照 `SettingsBriefingFrequency`（:221-236） |
| `cc_helper_app/lib/settings/settings_controller.dart` | `_withPrefs`（:111-130）、写动作区（`setThreshold` :200-204 先例） | **步骤 9**：`_withPrefs` 读入 `expiryCheckAheadDays`；新增 `Future<void> setExpiryCheckAheadDays(int n)`（闭集校验 → `prefs.setString` → `copyWith`） |
| `cc_helper_app/test/agent/tool_registry_test.dart` | 逐批新增 id 钉子列表（现有 `_idsAddedInBatch10` / `_idsAddedInBatch11` 先例）+ 总数断言（:83 `expect(registry.tools.length, 63)`） | 追加本批 5 个 id 钉子；总数断言按开工实测 +5 |
| `cc_helper_app/test/agent/agent_loop_test.dart` | 工具总数钉子第二处（:148 `expect(schemas.length, 63)`，附近注释 :147 同步） | 计数按开工实测 +5、注释同步（照 PA-0B 工单「两处改同一数」先例） |
| `cc_helper_app/test/storage/clear_journal_test.dart` | J1–J13 用例（头注释） | 追加：新槽点数、journal 新版本解码、旧版本在途 journal 兼容还原 |
| `cc_helper_app/test/storage/clear_journal_decode_test.dart` | G1 未知版本夹具（:258-261 现钉 `version = 7 → null`「当前只认识 v1–v6」）与写死槽名表夹具（:40-44 起，注释「故意写死 → 槽位表变了这里会红」） | 未知版本夹具改用**新当前版本之上的值**（如 99）并更新 reason 文案；补一份新当前版本的解码夹具（槽名表照既有先例写死）——否则升版后夹具靠「槽位数不配对」才返回 null，断言仍绿但不再验证「不认识的版本」 |
| `cc_helper_app/test/storage/storage_export_clear_queue_test.dart` | 备份键点数断言（:413 `payload.keys.length` 一带） | 键数钉子按实测 +1 更新；追加 scheduledTasks 读失败整体失败的用例 |
| `cc_helper_app/test/storage/chat_history_backup_test.dart` | 备份键点数断言（:142 `expect(payload.keys.length, 20, reason: …)`） | 键数按实测 +1、reason 文案同步改写 |
| `cc_helper_app/test/settings/data_group_export_test.dart` | 备份键点数断言（:154 `payload.keys.length`） | 键数按实测 +1 |
| `cc_helper_app/test/settings/export_channels_test.dart` | 备份键点数断言（:124 `expect(payload.keys.length, 20, reason: …)`） | 键数按实测 +1、reason 文案同步改写 |
| `cc_helper_app/test/storage/sleep_store_test.dart` | 备份键点数断言（:204 `expect(payload.keys.length, 20)`） | 键数按实测 +1 |
| `cc_helper_app/test/l1_golden/storage_runner.dart` | `_sortedExportKeys`（:137 起）排除清单（现逐键 `..remove('notes')…remove('sleep')`，注释「JS 参照实现没有该键……fixture 本身不动」:130-136） | 排除清单追加 `..remove('scheduledTasks')`（带同款注释：JS 参照实现没有该键，fixture 不动）；**不改任何 fixture**，照 PA-0D 工单同款先例 |

---

## 三、分步清单（按依赖排序）

1. **建纯模型与独立存储键**：新建 `lib/core_logic/scheduled_task/scheduled_task.dart`（`ScheduledTaskRecord`、repeat 五档归一、结构化 trigger），并在 `lib/storage/envelope.dart` 的 `StorageKeys` 追加 `scheduledTasks` 独立键、在 `lib/storage/` 新建 `ScheduledTaskStore`（落盘字段不含 `nextRunAt`——读侧投影不落盘，§3.1 :559；草稿走 `drafts` 进程内表先例，`lib/storage/storage_service.dart:429`）。同一步内改写 `envelope.dart:300-301` chat 键「槽位表已冻结」注释为解冻后表述。
2. **写下次时间纯函数**：新建 `lib/core_logic/scheduled_task/next_scheduled_run.dart`，按触发规则展开算下次执行时间；`weekly` 缺 `weekday`、`monthly`/`yearly` 缺 `dayOfMonth` 时返回明确的「无法计算」结果（不猜值，总则 :29 歧义阶梯）；31 日在不足 31 天的月份按月末钳制、不挪下月（§3.2 :573）；只读参考 `devCronNext`（`lib/core_logic/kit/dev_tools.dart:1147`）不引依赖。
3. **备份接入（仅导出侧）**：`exportBackup`（`lib/storage/storage_service.dart:2911`）追加 `scheduledTasks` 负载键，读失败 / 损坏整体导出失败（照 notes/habits/schedule/sleep/chat 同口径）；**恢复编排归 PA-3A**，本批只在 `ScheduledTaskStore.exportEnvelope` 注释声明形状供其逐键写链消费；`backup.dart:11` 键数注释与全部 5 处 `payload.keys.length` 钉子同步 +1（`storage_export_clear_queue_test.dart:413`、`chat_history_backup_test.dart:142`、`data_group_export_test.dart:154`、`export_channels_test.dart:124`、`sleep_store_test.dart:204`，census 钉子侧只读前三处，后两处也要改）；storage golden 的 `_sortedExportKeys`（`test/l1_golden/storage_runner.dart:137` 起）排除清单扩 `scheduledTasks` 一项，fixture 不动。
4. **清空槽 +1 与 journal 递进**：`clearSlots`（`lib/storage/storage_service.dart:154-167`）尾部追加 `scheduledTasks` 槽（顺序即语义、新槽追加尾部，照 :141-143 P1-2 尾部追加先例；:144-145 的 P1-4 是中部插入、不足为凭），`kClearJournalVersion`（:174）在实测值上 +1，为旧版本保留槽位名表（照 :177 `kClearJournalV5SlotNames` 先例），更新 :169-173 版本史注释。
5. **写执行引擎**：新建 `lib/notify/scheduled_task_engine.dart`：到点触发的挂接点写明如下（跨章评审意见 P1：原稿只说「走三触发源形态」却没列挂接文件，施工员按「清单外文件先停下」的纪律到本步只能停工）——**① 进入前台扫描**（`lib/notify/reminder_scheduler.dart:8` 触发源①）：在 `ChatController.onAppResumed()`（`lib/chat/chat_controller.dart:2646-2651`）的 `runReminderScan()` 之后追加一次「定时任务到期检查」，沿用其 `_lifecycleGeneration` 守卫，失败照 `runReminderScan`（:2441-2461）的口径如实吞掉、不谎称已执行（`chat_controller.dart` 只接线，业务在引擎里）；已核对冷启动与回前台都走得到这个入口（`chat_page.dart:191-198` 首帧回调在历史装载后调用、:213-217 回前台调用，应用没有可配置启动页）；**② 每日定时点 / 周期兜底**（同文件 :8 触发源②③）：`lib/notify/background_scan.dart` 的 `runHeadlessScan()`（:157）末尾、`runTodoReconcileSegment` 调用（:183-186）之后追加「定时任务到期检查」段——照 `runTodoReconcileSegment`（:193-205）的形态另写一个段函数（复用已自举的 `session` 与已读到的 `settingsPrefs`、不二次 bootstrap、失败如实吞掉并留给下一次扫描、不阻断 expiry 段与 todo 段），遵守文件头纪律（:10-21：后台 isolate 自建存储会话、扫完即弃、不引用主 isolate 单例；段函数不标 `@pragma('vm:entry-point')`，那是给 Workmanager 回调直达的顶层入口的）；不新增常驻后台；**与 PA-2A 的叠加保留**：PA-2A 若已在 `registerScanTasks`（:239）旁增仪式排程注册，那一片原样保留；执行时点与准点口径由施工员对照既有待办提醒链（`todo_alarm_bridge` 准点闹钟 + 扫描对账）实测后在交接说明里写明，做不到准点的如实写进任务行说明、不承诺；计划点复用 `planTodoReminder` 所在的确定性计算层（`lib/notify/reminder_planner.dart:304`，输入形状为待办专用的 `ReminderTaskSpec` :37，需适配定时任务输入——适配在本层做，不在 planner 里另算第二套数字，:8-13 文件头纪律）；发布复用 PublishGate 认领在前 / 发布在后的防重投口径（`lib/notify/publish_gate.dart` 头注释八关）；`actionKind` 三动作：`remind` 发提醒、`create_todo` / `create_schedule` 到点自动建一条并发提醒告知「已自动建待办 / 日程：标题」（§3.1 :557）；执行写 `lastRunAt` / `lastResult` / `lastError`，失败不自动重试（§3.4 :595）。
6. **暂停 / 恢复与错过处理**：`status = paused` 到点不执行；错过计数按已拍板口径实现——进入前台扫描与恢复时回算 `missedCount`（用户 2026-12-11 开工确认拍板「回到前台时补算」，见待定项第 2 条）；恢复补跑询问按入口分载体：**对话内 `scheduled_task.resume` 走确认卡**（复用 `lib/agent/confirmations.dart`，凭证只认确认卡事件携带的 confirmationId，:12-13）；**中心页直点「恢复」走界面确认弹窗**（无对话轮可承载确认单，语义同 §3.5 :603）——确认则按原动作补跑一次、不确认只保留计数，恢复后从下一周期继续；暂停期间的错过不进 P0-3 未送达中心（`lib/notify/missed_reminders.dart`，`kMissedReminderWindowDays = 7` :25 只收生效中任务的未送达，§3.5 :604）。
7. **写 5 个 agent 工具并注册**：新建 `lib/agent/tools/scheduled_task_tools.dart`（`add` 缺字段追问一次不猜；`query` 为活读，含 `dryRun = true` 试运行——只算不执行；`pause` / `resume` / `run`），在 `lib/agent/tools/tool_registry_impl.dart` 注册；`lib/agent/tool_executor.dart:167-179` 把 `scheduled_task.query` 排除出幂等重放（照 `todo.query` 先例）；id 生成落 `st${毫秒}n${序号}`（与现有 `'t${...}n${seq}'` / `'s$now-s${seq}'` 同构，见待定项第 5 条）；时刻校验走 `normalizeTimeArg`（`lib/agent/tools/date_arg.dart:72`）+ 第三章中文时刻解析器（依赖 PA-1A 已合入的 `normalizeChineseTimeArg` / `resolveDateTimeArg`，§3.2 :571）；`add` 走「草稿确认后生效」：确认前只写进程内草稿、不落库不发提醒。
8. **定时任务中心页与双入口**：新建中心页（按 `nextRunAt` 排序、暂停置底、每行展示标题 / 下次执行时间 / 状态 / 上次执行结果与失败原因原文，§3.3 :581），设置页与今日页各加入口；编辑仅限标题 / 触发规则 / 提醒内容三项、改触发规则后 `nextRunAt` 重算；删除走界面确认门（无 agent 工具），确认文案明示「历史执行结果随任务删除，执行记录表未建之前无处可查」（§6 :629）。
9. **物品到期巡检提醒设置项（拍板项，已拍板「做」）**：流程下发的本步摘要仍是写单时的句子「（待开工确认拍板，暂不施工）…」——那是拍板前的措辞。用户已于 2026-12-11 开工确认时拍板**「做：新增独立设置项」**，以本节为准、照下面施工。设计原文（§5 :617、§9-C5 :678）：设置里设「物品到期提前 N 天提醒」，默认 3 天；每天首次打开 APP 时检查一次，有在提前天数内到期的物品就提醒，没有就不提醒；同一物品同一天不重复提醒；巡检不由用户自建定时任务创建。
   - **a. 纯逻辑**：新文件 `lib/notify/expiry_check.dart`（时钟、设置值、物品列表、频控日全部注入；零 Flutter 依赖，不读存储、不发通知）：`expiryCheckDue`——频控日 ≠ 本地自然日即「今天还没检查过」；`expiryCheckCandidates`——复用 `lib/agent/expiry_rules.dart` 的 `statusOf(record, today, thresholdDays)`（:138），以设置值作 `thresholdDays`，取 `ExpiryStatus.expiring` 的物品（已过期 / 无效日期的不在内——它们归既有物品提醒），按到期日从早到晚排；`expiryCheckMessage`——汇总提醒的标题与正文（「有 N 件物品将在 X 天内到期」+ 最多前 3 件的名称与剩余天数）。
   - **b. 设置值与频控日（轻偏好键，模式同 PA-0B-gap 的标签上限）**：`settings_models.dart` 增 `kExpiryCheckAheadOptions = <int>[1, 3, 7, 14, 30]`、`kDefaultExpiryCheckAheadDays = 3` 与 `int resolveExpiryCheckAheadDays(Object? raw)`——**字符串闭集口径**（`int.tryParse` 后判闭集，null / 解析失败 / 闭集外 → 3；参照 `resolveTodoDefaultTiming` :115-118；**不可照抄 `resolveExpiryThreshold` :55——它只认 num**），`SettingsState`（:140）增 `final int expiryCheckAheadDays`（默认 3）并接 `copyWith`；`settings_store.dart` 的 `SettingsPrefKeys` 增 `expiryCheckAheadDays = 'cc_helper.expiry_check_ahead_days'`（设置值）与 `expiryCheckSentDate = 'cc_helper.expiry_check_sent_date'`（当日已检查的频控日，本地自然日 `YYYY-MM-DD`，照 `briefingSentDate` :46 与 `SettingsBriefingFrequency` :221-236 先例）；`settings_controller.dart` 的 `_withPrefs`（:111-130）读入该设置，新增 `Future<void> setExpiryCheckAheadDays(int n)`（闭集校验 → `prefs.setString` → `copyWith`，仿 `setThreshold` :200-204）。前序合入批次已动这几个设置文件（工具箱批改了 `settings_models` / `settings_store` / `settings_controller` / `settings_page`），行号会漂移，按符号定位。**不进业务信封、不进备份**（换机 / 重装后回默认 3 天，设置行副文案如实写明）；因此不改备份键、清空槽、journal、`ModuleKey` 与工具数。
   - **c. 设置行**：`settings_page.dart` 在**既有「保质期」组**内、临期阈值行下方新增「到期巡检提醒」行（`_expiryGroup` :955 起的 `_rows('expiry', …)` 行表里追加一项；选项弹层用 `kExpiryCheckAheadOptions`、选中 `state.expiryCheckAheadDays`、成功文案「到期巡检提醒已改为提前 N 天。」、anchor 仿 `'expiry.threshold'` 命名 `'expiry.checkAhead'`）；副文案如实说明与上面的临期阈值是两套相互独立的提前天数（如「每天首次打开 APP 时检查一次，有 N 天内到期的物品就提醒一次；与临期阈值提醒各自独立，不随备份迁移」）；**不新建组**（设置组数被 `test/settings/settings_widget_gallery_entry_test.dart` 钉死）。既有临期提醒链原样不动——临期阈值行与 `alert_orchestrator` 的 `thresholdDays` 分档（:52/:69、`_nextFutureBucket` :513）都不改，巡检是并列的第二套提醒。
   - **d. 挂检查**：挂在既有触发源①「进入前台扫描」——在步骤 5 已接好的 `ChatController.onAppResumed()`（`chat_controller.dart:2646-2651`）里追加一次巡检判定调用，沿用其 `_lifecycleGeneration` 守卫（`chat_controller.dart` 只接线；业务在 `expiry_check.dart`）。已核对：冷启动与回前台都走得到这个入口（`chat_page.dart:191-198` 首帧回调在历史装载后调用、:213-217 回前台调用，应用没有可配置启动页）。规则：今天还没检查过 → 跑一次检查；有到期物品 → 经既有通知通道（`NotificationService`，`notification_service.dart`，前台经 `notifyGatewayProvider` 取；不另起管线）发提醒，没有 → 不发。检查跑过就把今天写成频控日，当天不再检查——这就是「同一物品同一天不重复提醒」的实现方式。四个例外如实处理：**免打扰窗口内不发送、不写频控日**，窗口结束后的下一次进入前台再检查并送达（判定读既有免打扰开关与窗口，即 `_runtimeSettings()` :2667 起那套输入）；**通知总开关关闭**同免打扰处理（不发、不写频控日）；**物品读失败 → 不发、不写频控日**，下一次进入前台重试（读失败不伪装成「没有到期物品」）；**通知被拒或发送失败 → 照既有物品提醒的降级口径**（不补发、不重试刷屏，频控日照写）。提醒形态优先一条汇总；若既有通道的载荷（`AlertPayload`，`lib/notify/reminder_scheduler.dart:50`，单物品 `itemId` / `dateKey` / 标题正文 / 档位）放不下汇总文案，则退为每件物品一条、`AlertPayload` 原样沿用，点击落点即该物品——两种做法都不新造通道，选了哪种在交接说明里写明。只在进入前台时检查，**不**挂进后台扫描（设计写的是「每天首次打开 APP 时检查一次」）。
   - **e. 测试**：见「四、测试计划」步骤 5 / 9 各行。

---

## 四、测试计划（每步对应，全部含有效断言）

> 运行方式由流程统一串行执行（flutter test），工单只定文件与断言要点。口径钉子的实测命令：`node docs/development/personal-agent-2026-12-10/tools/census.mjs`（只读纯文本解析，LEDGER.md:20 的口径实测工具）。

| 步骤 | 测试文件（相对 cc_helper_app） | 断言要点 |
|---|---|---|
| 1 | `test/core_logic/scheduled_task/scheduled_task_model_test.dart` | 五档闭集归一：集外值 → `none`（照 `todoNormalizeRepeat` 口径断言）；`weekly` 缺 `weekday` / `monthly` 缺 `dayOfMonth` 归一后仍保留缺口标记（供追问层使用，不猜值）；`title` 超 50 码点在命令层被拒；id 形如 `st<毫秒>n<序号>` 且创建后不变 |
| 1 | `test/storage/scheduled_task_store_test.dart` | 落盘往返逐字段相等；**`nextRunAt` 不出现在落盘 envelope**（读侧投影断言）；读态分空 / 损坏 / 版本不认识 / IO 错误四态（照信封读盘纪律，总则 :34）；草稿 `setDraft` 后不产生盘上键（照 `drafts` 表「不落盘」先例，`storage_service.dart:429`）；损坏留副本不静默清空 |
| 2 | `test/core_logic/scheduled_task/next_scheduled_run_test.dart` | 表驱动：`none`（一次）/ daily / weekly（含 weekday=1..7 边界）/ monthly / yearly 各档的下次时间；31 日任务在 2 月按 28 / 29 日、4 月按 30 日（不挪下月）；`weekly` 缺 `weekday` / `monthly` 缺 `dayOfMonth` 返回「无法计算」而非猜值；DST / 时区注入（受控 `now` 与 zone，照 `reminder_planner_test` 的注入形态）；纯函数不碰存储与时钟 |
| 3 | `test/storage/storage_export_clear_queue_test.dart`（追加）+ 全部 5 处键数钉子文件（`chat_history_backup_test.dart:142`、`data_group_export_test.dart:154`、`export_channels_test.dart:124`、`sleep_store_test.dart:204` 随改） | **全部 `payload.keys.length` 钉子（5 处）按开工实测 +1、带 reason 的两处文案同步改写**（census 钉子侧只读其中 3 处，漏改任何一处全量测试必挂）；`payload['scheduledTasks']` 内容与 store 现值一致；构造 scheduledTasks 读 IO 错误 → `ok: false` 且带 `scheduledTasksReadFailed` 类原因码（照 `chatReadFailed` 先例 :2998-3011），不以空数组冒充；golden 侧断言 `_sortedExportKeys` 排除清单含 `scheduledTasks` 后金样本逐值一致（fixture 不动） |
| 4 | `test/storage/clear_journal_test.dart`（追加）+ `test/storage/clear_journal_decode_test.dart`（夹具修订） | `clearSlots` 槽数钉子 = 实测基线 + 1 且新槽在尾部（旧槽下标与顺序不变）；清空后 scheduledTasks 键被删而待办 / 日程 / 提醒历史键原样（只清任务本身）；journal 新版本号写入与解码；**在途旧版本 journal（施工前版本，如 v7/v8）仍按自身槽位名表还原**（照 v5 表 :177 的兼容断言）；journal 键不属清空槽（J10 既有断言不回归）；decode 侧：未知版本夹具改钉新当前版本之上的值（如 99 → null，reason 同步）、补新当前版本的写死槽名表解码夹具 |
| 5 | `test/notify/scheduled_task_engine_test.dart` | 到点 `remind` 发一条提醒且经发布门（同一执行点重投不重发——认领在前 / 防重投断言）；`create_todo` / `create_schedule` 到点各建一条（待办 `dueDate` 默认当天）且随后发「已自动建待办 / 日程：标题」告知提醒；成功写 `lastRunAt` / `lastResult = success`、`lastError = null`；写盘失败 → `lastResult = failed` + `lastError` 为原因原文，且**无第二次自动执行**（不自动重试断言）；执行只经 `reminder_planner` 一层计算（断言计划点与 planner 输出同源，不另算第二套数字） |
| 6 | `test/notify/scheduled_task_engine_test.dart`（同文件追加） | `paused` 任务到点不发提醒不建待办；前台扫描回算：暂停期间跨过 2 个执行点 → `missedCount = 2`、`lastResult = missed`、`lastRunAt` 不变；恢复发确认卡恰一次；确认补跑 → 按原动作执行恰一次且正常记执行结果；不确认 → 不补发不写正文、仅保留计数；恢复后下次时间 = 下一周期（跳过暂停区间）；暂停期间错过不出现在 `missed_reminders` 结果里 |
| 7 | `test/agent/scheduled_task_tools_test.dart` | 5 个 id 在册且 description / jsonSchema 可用；`add` 缺 `time` / 缺 `weekday`（weekly）各追问恰一次不猜值；确认前任务表为空（草稿确认后恰建一条）；`query` 活读：同消息先写后查返回新值（幂等重放排除生效，照 `tool_executor.dart:167-179` 先例的既有断言形态）；`dryRun = true` 只返回下次时间 + 预览内容，`lastRunAt` / `lastResult` 不变、无提醒发出；`pause` 后 `run` 拒绝或按界内定义执行（以 §3.3 :584「手动执行一次」语义为准，断言写明所选行为）；时刻入参走 `normalizeTimeArg` 校验非法值被拒 |
| 7 | `test/agent/tool_registry_test.dart`（追加钉子）+ `test/agent/agent_loop_test.dart`（:148 计数钉子） | 既有全部 id 逐个仍在册（只增不改先例）+ 本批 5 个新 id 恰好多这 5 个；**工具总数两处计数钉子都改**：`tool_registry_test.dart:83` `registry.tools.length` 与 `agent_loop_test.dart:148` `schemas.length` 均按开工实测 +5、`agent_loop_test.dart:147` 附近注释同步 |
| 8 | `test/settings/settings_test.dart` 或新增 `test/settings/scheduled_task_entry_test.dart` | 设置页出现定时任务入口行；中心页列表按 `nextRunAt` 升序且暂停任务置底；行上有失败原因原文与「暂停期间错过 N 次」文案；删除确认卡未确认不删除、确认后删除且文案含「历史执行结果随任务删除」；「关机 / 强停后到点不执行」系统边界文案在场；**中心页直点「恢复」弹出确认弹窗问一次是否补跑**（确认补跑恰一次 / 取消不补跑只保留计数，与对话内确认卡路径分开断言） |
| 8 | `test/today/today_page_test.dart`（追加） | 今日页入口行展示下一个即将执行任务；无生效中任务时不渲染该行（不白占位） |
| 5 | `test/notify/scheduled_task_engine_test.dart`（同文件追加） | 触发挂接：到期检查入口被调用后，已到期的任务执行恰一次、未到期的零次（注入时钟）；错误隔离照 `runTodoReconcileSegment` 的依赖注入写法断言——定时任务段抛错时其余段仍执行完；确实无法在单测覆盖的挂接语句（如 `chat_controller.dart` 里的一行接线）在交接说明里逐条列明并列入人工走查，不冒充已测 |
| 9 | `test/notify/expiry_check_test.dart` | `resolveExpiryCheckAheadDays`：`'3'` → 3，null / `'abc'` / 闭集外 → 默认 3；`expiryCheckDue`：频控日为昨天 → 该检查，为今天 → 不检查（注入时钟，含跨午夜）；`expiryCheckCandidates`：设置 3 天时剩余 1 天、3 天的入选，剩余 4 天、已过期、无效日期的不入选，按到期日升序；没有到期物品 → 不发提醒但当天写频控日（同日第二次进入前台不再检查）；有到期物品 → 恰发一次提醒且文案含件数；免打扰窗口内 / 通知总开关关闭 → 不发且不写频控日，条件解除后的下一次检查送达；物品读失败 → 不发、不写频控日、下一次重试；通知被拒 → 不补发、频控日照写 |
| 9 | `test/settings/scheduled_task_entry_test.dart` 或既有设置测试（追加） | 「保质期」组内出现「到期巡检提醒」行、值为「3 天」；改成「7 天」后轻偏好键写入且状态更新；设置组数不变（`settings_widget_gallery_entry_test.dart` 既有断言不回归）；备份导出键数不因本步变化（只随步骤 3 的 +1 变化） |

不许出现没有有效断言的测试：以上每条都落到具体 expect；人工走查项见「七、验收对照」中标「人工」的条目，不冒充测试。

---

## 五、行为与边界纪律对照清单（评审员逐条核对）

来源：设计文档第四章 §4 :608-612，逐条抄录；每条附核对方法。

| # | 纪律原文（§4） | 核对方法 | 落点 |
|---|---|---|---|
| 1 | 创建草稿用户确认后才生效；确认前不写任务表、不发提醒 | 测试：`scheduled_task_tools_test`（确认前 store 为空、无通知调用）；确认凭证只认确认卡事件的 confirmationId（`lib/agent/confirmations.dart:12-13`） | 命令层 + `drafts` 草稿表 |
| 2 | 试运行只算不执行；手动执行才真发提醒 | 测试：`dryRun` 断言（无提醒、`lastRunAt` 不变）与 `run` 断言（真发 + 写结果）成对出现 | `scheduled_task.query(dryRun)` / `scheduled_task.run` |
| 3 | 暂停期间到点不自动补跑，只记错过次数；恢复后询问一次是否补跑，用户确认才补跑 | 测试：`paused` 到点无副作用；恢复确认卡恰一次；确认补跑恰一次；不确认无补发 | 引擎 + 确认门（§3.5 :601-603，C2 已定 :675） |
| 4 | 执行失败如实展示原因原文，不自动重试、不静默丢 | 测试：`lastError` = 写盘失败原因原文、无第二次自动执行；UI 行展示原文 | 引擎 + 中心页 |
| 5 | 提醒走现有提醒管线（`reminder_planner.dart` 确定性计算层），不另起管线；到点提醒的发布门与待办提醒同口径（防重投、去重） | 代码评审：引擎只消费 planner 层结果（:8-13「不另算第二套数字」纪律），发布走 PublishGate 认领 / 发布口径；测试：计划点同源断言 + 重投不重发 | `lib/notify/scheduled_task_engine.dart` |

总则补充纪律（评审一并核对）：备份「全有或全无」（步骤 3 读失败整体失败）；清空走 journal 且旧版本在途兼容（步骤 4）；文案不写做不到的承诺（步骤 8 系统边界文案如实）；写操作幂等（`ToolSpec.businessKey` 默认指纹，`lib/agent/tool_registry.dart:288`；`query` 活读排除重放照 `tool_executor.dart:167-179` 先例）。

---

## 六、口径变化（含计算过程）

### be345bc 基线（设计文档基线口径表 :54-66，核对员与独立复核均确认在当前 HEAD 仍准确）

| 口径 | 基线值 | 代码依据 |
|---|---|---|
| Agent 工具 | 63 | 各 `*_tools.dart` 数 `id: '…'`；`tool_registry_impl.dart` 头注释 todo「6 项」滞后、代码 7 项（含 `todo.uncomplete`），以代码为准 |
| 备份键 | 20 | `coreExportPayload()`（`lib/core_logic/core/core.dart:1264`）11 键 + `exportBackup` 追加 9 键（`lib/storage/storage_service.dart:3045-3068`） |
| 清空槽 | 12 | `clearSlots`（`lib/storage/storage_service.dart:154-167`） |
| journal | v6 | `kClearJournalVersion`（:174） |
| ModuleKey | 8 值 | `lib/storage/backup.dart:55`，值名 `ledger / completedTodos / items / weights / notes / habits / schedule / sleep`。**注意：基线口径表 :62 把「expiry / ledger / todo / weight」误安给 ModuleKey——那是 `DataCenterModule`（`lib/data_center/data_center_models.dart:19`）的值名，两枚举都是 8 值但名字不同，施工与文档回写都以此为准** |

### 本批增量（§8 方案 A，:646-654）

| 口径项 | be345bc 口径 | 施工时口径（PA-0A～PA-2A 合入后实测） | 计算 |
|---|---|---|---|
| Agent 工具 | 63 → **68**（63 + 5） | 实测基线 + 5。按 LEDGER 批次序与 README §4：PA-0B +1、PA-0D +7、PA-0D-gap +1~2 → 预期基线 **72–73**，本批后 **77–78**（与 README §4 PA-2B 行一致） | 5 个：`scheduled_task.add / query / pause / resume / run`；试运行并入 `query.dryRun` 不另设工具（:650） |
| 备份键 | 20 → **21**（20 + 1） | 实测基线 + 1。P1-3（PA-0D）已带 `ledgerBudget` +1 → 预期基线 **21**，本批后 **22**；第一章两键（`chat.archives` / `crossDomainLinks`）属 PA-3A 在本批之后，不计入本批 | 新负载键 `scheduledTasks`（**驼峰**，见「命名口径」——蛇形会使 census 源码侧少数 1；`StorageKeys` 字符串值仍为 `shelf-life-manager-v1_scheduled_tasks` 不变）；同一笔账不各算各的（:666） |
| 清空槽 | 12 → **13**（12 + 1） | 实测基线 + 1。P1-3（PA-0D）已 +1 → 13；PA-2A（草稿键落槽——用户 2026-12-11 已拍板「新增清空槽」）再 +1 → 预期基线 **14**，本批后 **15**——**以 `clearSlots` 实际点数为准** | 新槽 `scheduledTasks`（**驼峰**）追加尾部，只清任务表不碰待办 / 日程 / 提醒历史（:652） |
| journal | v6 → **v7** | 实测值 + 1。上游：PA-0D 落 **v7**、PA-2A（落槽，已拍板）落 **v8** → 本批预期 **v9**（与 README §4 PA-2B 行同口径）。第四章 §8 :653 只写 v6→v7 是未交叉上游的内部口径，勿照抄 | 槽位表变化一次递进一次，照 P1-2/P1-4（v5→v6）同口径 |
| ModuleKey | 8 值 | **保持开工实测值不变，本批零增量（+0）**：预期 `ModuleKey` **9** 值（PA-0D 已加 `ledgerBudget`，backup.dart 枚举）、`DataCenterModule` **8** 值；不新增数据中心模块（:654，C7 :680 已定） | 写增量不写死绝对值，与其余四行同口径；两枚举名字区分见基线表注 |

步骤 9 的巡检提醒设置项**不改变任何口径**：设置值与频控日是轻偏好键（`SharedPreferences` 层，不进业务信封与备份），巡检不新增 agent 工具、不新增清空槽、不动 journal 与 `ModuleKey`——上表五项增量不含步骤 9。

施工时实测命令（合入前与合入后各跑一次，两路取证）：`node docs/development/personal-agent-2026-12-10/tools/census.mjs --expect '{"tools":[…],"backupKeys":[…],"clearSlots":[…],"journal":[…]}'`（区间按上表预期填；本撰写员未运行该命令，上表「预期」是推算不是实测——施工第一步先跑实测再定钉子数字）。测试钉子（`tool_registry_test.dart` 的 id 列表、`storage_export_clear_queue_test.dart` 的键数、`clear_journal_test.dart` 的槽数）与实测同步，源码侧与钉子侧不一致时 census 会 `ok=false`。

---

## 七、验收对照（§6 :624-629 逐条）

| # | 验收标准（§6 原文摘要） | 映射 |
|---|---|---|
| 1 | 「每周一 9 点提醒我交物业费」解析成草稿：`repeat=weekly`、`weekday=1`、`time=09:00`、`actionKind=remind`；未确认前任务表为空、无提醒 | 测试：`test/agent/scheduled_task_tools_test.dart`（解析字段 + 确认前空表）；人工：真机对话走查一次创建话术 |
| 2 | 确认后列表出现该任务、下次执行为下周一 09:00；暂停后到点不发提醒、`missedCount` +1；恢复询问一次是否补跑、确认则补跑一次；恢复后下次为再下一周一 09:00 | 测试：`next_scheduled_run_test.dart`（周一序列）+ `scheduled_task_engine_test.dart`（暂停 / 回算 / 确认补跑 / 周期继续）；人工：中心页走查暂停→恢复全流程。注：冷启动场景的计数按待定项第 2 条的已拍板口径（前台扫描回算） |
| 3 | 手动执行立即发一条提醒、`lastRunAt` / `lastResult=success` 更新、`nextRunAt` 不变；试运行只展示下次时间与预览内容，不发提醒、不改 `lastRunAt` | 测试：`scheduled_task_tools_test.dart` + `scheduled_task_engine_test.dart` 成对断言 |
| 4 | `monthly` 缺 `dayOfMonth` 追问一次不猜；31 日任务 2 月按 28 / 29 日算 | 测试：`scheduled_task_tools_test.dart`（追问）+ `next_scheduled_run_test.dart`（钳制表驱动） |
| 5 | 执行失败任务行展示原因原文、`lastResult=failed`、无自动重试 | 测试：`scheduled_task_engine_test.dart`（写盘失败注入）；人工：中心页失败行文案走查 |
| 6 | 删除走确认门：未确认不删；删除后不再执行；确认文案明示历史执行结果随任务删除无处可查 | 测试：`test/settings/scheduled_task_entry_test.dart`（确认门 + 文案断言）；核对凭证纪律与 `lib/agent/confirmations.dart:12-13` 一致 |
| 7 | §5 :617 巡检：设置里设「物品到期巡检提醒」提前 N 天，默认 3 天；每天首次打开 APP 时检查一次，有在提前天数内到期的物品就提醒，没有就不提醒；同一物品同一天不重复提醒；巡检不由用户自建定时任务创建 | 测试：`test/notify/expiry_check_test.dart`（判定、频控、免打扰顺延、读失败）+ 设置行测试（默认 3 天、改值持久化、组数不变）；人工：真机改设置后次日首次打开 APP 收到一次提醒、当天不再重复 |

---

## 八、风险与待定项

1. **巡检提醒做成独立设置项、与现有临期阈值并存（已核实矛盾，用户 2026-12-11 开工确认已拍板「做」）**：设计文档 §5 :617 写巡检「物品到期提前 N 天提醒（默认 3 天）」，但现有物品提醒阈值默认 7 天（`lib/core_logic/core/core.dart:125` `'threshold': 7`；`lib/settings/settings_page.dart` :960-966 临期阈值行可改，档位 3/7/15/30；`lib/notify/alert_orchestrator.dart:52/:69` `thresholdDays` 已按其分档预排提醒，:513 `_nextFutureBucket` 含未来档位），且 `kCrossDomainExpiryWindowDays = 3`（`lib/agent/cross_domain.dart:402`）是 P1-5 规则①的建议窗口常量而非设置项。文档未说明巡检是复用现有 threshold 还是新增独立设置项：复用则「默认 3 天」与现状冲突，新增则两套提前天数并存。**拍板结果（2026-12-11 开工确认）**：主会话已把此项作为明确问项转给用户，用户选定**「做：新增独立设置项」**（跨章评审意见 P2）——独立的「物品到期巡检提醒」提前 N 天、默认 3 天，每天首次打开 APP 检查一次，由本批步骤 9 承接。与现有「临期阈值」（默认 7 天）并存两套提前天数，是用户知悉并接受的代价，设置行副文案如实说明两者相互独立。「巡检不由用户自建定时任务创建」照旧成立（不做项 9）。设计文档 §5 :617 / §9-C5 与实现的对应关系记总账，收尾批 PA-4A 回填设计文档时注明。
2. **missedCount 计数时机未定义（已核实矛盾，用户 2026-12-11 开工确认已拍板「回到前台时补算」）**：§3.5 :602「暂停期间每到一个执行点 missedCount +1」在暂停期间无活动调度器（`reminder_scheduler.dart:8` 三触发源均为扫描式，无常驻后台）时无法逐点计数；§6 :625 的冷启动场景也没有扫描点说明。本工单推荐口径：**进入前台扫描回算 + 恢复时回算**（打开 APP / 恢复时按触发规则展开暂停区间内的执行点逐个计数），满足冷启动验收；用户已选定此口径。「到点即时计数」需新增常驻调度，与「不做云端定时执行 / 无后台常驻」的边界冲突，不采用。
3. **journal 与清空槽的交叉合入值**：第四章 §8 :653 只写 v6→v7、:666 只交叉了工具数与备份键，未交叉 journal 与清空槽；第六章（PA-0D 先合）同样写 v7；附录三 :1616 的「v6 → v8」全局推导也只计了 P1-3 与 P1-C 两次槽表变化、未计 PA-2A 主线的草稿键落槽。按批次序本批预期 **v9**（PA-0D v7 + PA-2A v8 + 本批 +1；草稿键清空口径已拍板「新增清空槽」，回退分支不再适用），与 README §4 PA-2B 行同口径；工单口径已按「实测值 +1」写，施工时以 census 实测为准，不照抄 §8 的 v7。
4. **`envelope.dart:300-301` 注释解冻**：现注释宣称 chat 键「不归 clearAll 管（清空全部的槽位表已冻结）」，本批清空槽 +1 需解冻该表——步骤 1 必须同步改写该注释（改为「槽位表随本批解冻，新增槽见 clearSlots」之类如实表述），并核对该注释的既有断言（`clear_journal_test.dart` J10「chat 键不入 clearAll」）：chat 键本身仍不入清空槽（本批新增的是 `scheduledTasks` 槽），J10 语义不变、注释表述要改。
5. **id 命名与文档推荐名不同构**：§3.1 :553 推荐 `st_<随机 / 时间戳>`，但现有实体 id 全为「前缀 + 时间戳 + 自增序号、无随机无下划线」（待办 `'t${毫秒}n${序号}'` `lib/core_logic/todo/todo.dart:535`；日程 `'s$now-s${序号}'` `lib/agent/commands/schedule_commands.dart:114`）。本工单落名 `st${毫秒}n${序号}`（同构现有口径，确定性、创建后不变）；若用户坚持字面 `st_` 前缀形态需回写设计文档。
6. **执行引擎对 reminder_planner 的适配**：planner 当前是待办专用（`ReminderTaskSpec` :37 / `planTodoReminder` :304），定时任务计划点复用需适配输入形状——适配放引擎侧（本批新建代码），不改 `planTodoReminder` 既有签名与待办口径（避免碰 golden 与 P0-3 链路回归面）；若评审认为必须下沉进 planner，需先扩测试面再动。
7. **第三章解析器依赖**：时刻解析走 PA-1A 新增的中文时刻解析器（设计文档 :493），若 PA-1A 尚未合入则 `scheduled_task.add` 先只接 `normalizeTimeArg`（`lib/agent/tools/date_arg.dart:72`），中文时刻追问兜底，待 PA-1A 合入后补接——按 LEDGER 序 PA-1A 在本批前，正常应已就位。
8. **本机资源约束**：测试与构建由流程统一串行执行，工单不自行启动模拟器 / 并行构建（全局开发与验证约定）。

---

## 九、2026-12-14 落地核对与交接

从开工版本 `5c4a2563` 到代码提交 `9869b7d5`，应用目录共改动 50 个文件。第二节列了 35 个不同路径，下表补列其余 15 个。其中 4 个已在步骤正文或测试计划中点名。表格放在文末，保留施工与评审期间引用的工单行号。

| 补列路径（相对 `cc_helper_app/`） | 对应步骤与实际改动 |
|---|---|
| `lib/agent/data_repositories.dart` | 步骤 7，`ToolServices` 增加定时任务命令层 |
| `lib/agent/persisted_data.dart` | 步骤 7，接收调用方注入的命令层，供工具与页面共用 |
| `lib/settings/data_ops.dart` | 步骤 3，同步导出说明中的 22 键和读失败处理 |
| `lib/today/scheduled_task_center_page.dart` | 步骤 8，新建任务中心页及共用命令层入口 |
| `test/chat/scheduled_task_hooks_test.dart` | 步骤 5、7、9，覆盖回前台扫描、巡检频控和生产引擎工厂 |
| `test/data_center/data_center_refresh_test.dart` | 步骤 8，设置页变长后先滚动再点清空记账，取消后仍须保留原值 |
| `test/memory/personal_memory_store_test.dart` | 步骤 3，更新个人记忆导出的总键数断言 |
| `test/notify/daily_ritual_trigger_test.dart` | 步骤 9，适配 `onAppResumed` 的可选时钟参数，保留简报和晨间卡的顺序检查 |
| `test/settings/note_tag_limit_test.dart` | 步骤 8，设置页新增定时任务组，标签上限行仍在原组 |
| `test/settings/scheduled_task_entry_test.dart` | 步骤 8，覆盖设置入口、排序、编辑、暂停恢复、手动执行、删除和异常状态 |
| `test/settings/settings_test.dart` | 步骤 9，覆盖默认 3 天、修改、冷加载、非法值和频控日 |
| `test/settings/settings_widget_gallery_entry_test.dart` | 步骤 8，检查设置页 13 组及顺序，步骤 9 仅在保质期组加一行 |
| `test/storage/daily_plan_store_test.dart` | 步骤 3，更新 22 键集合，继续排除每日规划草稿 |
| `test/storage/data_clear_module_test.dart` | 步骤 3，检查设置层导出 22 键并排除每日规划草稿 |
| `test/today/today_page_test.dart` | 步骤 8，覆盖下一条任务、跳转、隐藏入口、已结束与等待补发状态 |

**执行与验证**

- 回到前台时依次执行既有提醒扫描、简报、晨间卡、定时任务扫描、物品巡检。这样简报无需等待定时引擎读取设备时区。后台在待办对账后检查定时任务。巡检只在前台执行，每个符合条件的自然日最多发一条汇总，列出最多三件物品。
- 全量首次运行有 7 条失败。1 条源于设置行位于视口外，2 条涉及首次简报，4 条在清空后仍读到对话键。修订前台顺序及测试滚动操作后，定向测试通过 630 条，完整检查通过 3,872 条。工作流提交和总账提交 `de5e2ca4` 均通过提交前守卫。
- 工作流结束后，主会话在 `05c4e0cf` 另行修正 `test/chat/chat_clear_history_test.dart` 的取消路径。原计数函数误读带双重 `_chat` 后缀的键，新增的基线断言实测读到 0 条。改用 `StorageKeys.chat` 后，格式检查和单文件分析通过，文件内 15 条用例全部通过。此补充只改测试，未重跑全量。
- 自动化用例直接传入结构化工具参数，使用测试通知网关。真实对话解析、设备后台调度、通知可见性、中心页暂停恢复与失败文案、次日首次打开的巡检仍待真机验证。

**待确认与后续交接**

- 年任务新增 `month` 和闰日处理，生效中任务未送达暂缓接入 P0-3。这两项由主会话决定，用户尚未确认，详见 [README 第 14 节](../README.md) 第 10、11 项。C6 仅确认延期已记录。一次性任务计划日期限创建当天，指定其他日期会拒绝创建。
- PA-3A 恢复时从 `payload['scheduledTasks']` 读取版本 1 的 `{version, tasks, updatedAt}`。清空槽名也是 `scheduledTasks`，本机存储键为 `shelf-life-manager-v1_scheduled_tasks`。PA-3A 原工单中单独写的 `scheduled_tasks` 容易混淆这两层。恢复需按实际导出字段读取，未确认草稿、`nextRunAt` 和巡检轻偏好均不在该负载内。
