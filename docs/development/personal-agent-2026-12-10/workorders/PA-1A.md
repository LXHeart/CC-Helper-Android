# PA-1A 施工工单：第三章 P1-B 自然语言解析补齐（中文时刻直解 + 预估时长 + 时间块冲突检测）

| 项 | 值 |
|---|---|
| 批次 | PA-1A |
| 设计依据 | `docs/android/requirements/personal-agent-design-2026-12-10.md` 第三章 :381-524、总则 :10-53、基线口径表 :54-66（行号以本工单核对时点文件为准） |
| 核对基点 | 分支 `feat/personal-agent-2026-12`；`git rev-parse HEAD` = `2f15d4fe75c1bc6ed3c1b518a07a15e33201ee14`；`git log --oneline be345bc..HEAD \| wc -l` = 10。抽查工具 63 / 备份键 20 / 清空槽 12 / journal v6 均与基线表一致，无口径漂移。⚠️ 这是**写单时点**（八个先行批次 PA-0A~PA-0D-gap 尚未合入）的事实快照；本批开工时按 README §4 批次表（`docs/development/personal-agent-2026-12-10/README.md:87-100`）累计口径应为工具 72–73 / 备份键 21 / 清空槽 13 / journal v7 / ModuleKey 9，**一切以开工实测为准**（见 §6）。代码「路径:行号」均为写单时点核对值，若因先行批次合入而漂移，按 §8 的符号名定位 |
| 施工前裁决 | §9 待定项 D1 / D2 / D3 / D4 **已于 2026-12-11 开工确认时由用户拍板：四项均按推荐默认值施工**（「若裁决相反的改动面」一列仅留档、不执行）；B1–B7 已于 2026-12-10 拍板，按拍板值施工 |

---

## 1. 目标与范围

### 1.1 目标（对应设计 §2）

1. 「明天下午三点开会」由客户端直接解析出日期 + `HH:mm`，不再依赖 LLM 先翻译时刻，也不靠「追问上下午」兜底。
2. 待办（`TodoRecord`）与日程（`ScheduleEvent`）各加可选字段 `estimatedMinutes`（int?，分钟），为第二章空闲计算（设计 :300）与本章冲突检测提供时长输入。
3. 今日页按时间轴排布时做冲突检测：只提示、给 2–3 个备选时段、用户一键接受才改期，不静默重排。

### 1.2 明确不做项（越界即停，防止顺手扩范围）

照抄设计 §5（:472-479），并补工程边界：

1. 不做自动排程（不自动把待办填进空闲、不自动重排冲突；备选只给建议，用户点才改）。
2. 不做 Smart Schedule（不按历史完成率排期）。
3. 不做日历月 / 周 / 日视图（属 P1-G）；不做法定工作日 / 农历重复（属 P1-G）；不做系统日历导入（属 P1-G）。
4. 不删除「LLM 先转 `15:00` 再校验」的老路径：老路径保留为兜底，新解析器优先，解析成功即不再追问上下午。
5. 不修改日期词表 `todoAiResolveRelativeDate`（`cc_helper_app/lib/core_logic/rule/rule_todo.dart:326`）与 `kDayOffsets`（:237）——时刻解析器只补时刻一段，与日期词表拼装。
6. 不动 `cc_helper_app/lib/notify/reminder_planner.dart` 的 `gap`(:134) / `overlap`(:146)——那是 DST 墙钟消歧（设计 :393 明确同名不同义），本章冲突检测不复用、不修改。
7. 不新增 Agent 工具（不新增 `ToolSpec`）：`todo.add` / `todo.update` / `schedule.add` / `schedule.update` 只加可选参数；`specs()` 总数保持**开工实测值**（按批次序应为 72–73，README §4 :95 PA-1A 行口径「不变」），本批增量 +0。
8. 不动今日页五个常驻 section 与未送达置顶区的既有结构（只新增时间轴排布与冲突标注 Widget 分支）；不改 `ScheduleDateGroup` 分组结构与 `_compareScheduleItems` 排序（`cc_helper_app/lib/today/today_items.dart:370` / :396）。
9. 不动清空槽、journal、备份键集合（`estimatedMinutes` 加在已有 `todo` / `schedule` 键的信封内，不新增独立键）。
10. 不实现第二章的晨间 / 晚间仪式与空闲 N 计算（P1-A 批次范围）；本章只保证 `estimatedMinutes` 字段可被其消费。
11. 不改提醒管线：`todoNormalizeDueTime`(:301) / `todoNormalizeReminder`(:315) 语义不变；「晚上十二点」+1 天后提醒行为与既有 `todo.update` 改期一致，不另写特判。

---

## 2. 涉及文件清单

### 2.1 修改（lib 侧 15 个：原列 11 个——tools 3 件 + 模型/存储 4 件 + commands 2 件 + today 2 件——落地核对时补列 4 个；均为既有文件，不新增 lib 文件）

| 文件 | 动的符号 | 不动的符号 |
|---|---|---|
| `cc_helper_app/lib/agent/tools/date_arg.dart` | 新增 `normalizeChineseTimeArg()`、`resolveDateTimeArg()`；新增跨天偏移返回结构；给 `DateArgUnknown`(:44) 加**可选回显字段**（携带已解析时刻 / 日期回显，构造默认参数向后兼容，见步骤 2） | `resolveDateArg`(:56)、`normalizeTimeArg`(:72)、`todoAiResolveRelativeDate` 调用点(:62) |
| `cc_helper_app/lib/agent/tools/todo_tools.dart` | `todo.add`(:235) / `todo.update`(:611) 参数解析接入新解析器；新写时刻追问卡文案（复用 ：447 `DateArgUnknown` 分支的 needsInput + `MissingFieldFollowUp` 机制） | 既有 `normalizeTimeArg` 调用点(:315/:511/:730) 保留为数字形兜底；`specs()`(:114-122) 工具集合本批不动（写单时点 7 实例；总数与分域以开工实测为准） |
| `cc_helper_app/lib/agent/tools/schedule_tools.dart` | `schedule.add`(:363) / `schedule.update`(:632) 的 `startTime` / `endTime` 接入新解析器 | 既有 `normalizeTimeArg` 调用点(:336/:476/:485/:722/:745) 保留；`schedule.to_todo`(:909) 工具 id 不变（加参走命令层） |
| `cc_helper_app/lib/agent/domain_models.dart` | `TodoRecord`(:252) 加 `estimatedMinutes`（int?）；`copyWith`(:299) 加参（仿 `clearDueTime`(:308)/`clearReminder`(:310) 显式清空先例的写法风格） | 其余 9 字段与既有 `LedgerRecord`/`ScheduleRecord` 等模型 |
| `cc_helper_app/lib/core_logic/todo/todo.dart` | 新增 `todoNormalizeEstimatedMinutes`；`todoSchemaVersion`(:90) 2→3；新增 v2→v3 迁移函数串入迁移链（复用 `todoMigrateTaskToV2`(:412) 缺字段补 null 先例）；base 归一化点(:415-416) 与 merged 归一化点(:613-614) 接入 | `todoNormalizeDueTime`(:301)、`todoNormalizeReminder`(:315)、`todoMigrateEnvelopeToV2`(:449)（v1→v2 环节原样保留，链上串联 v3） |
| `cc_helper_app/lib/storage/envelope.dart` | `ScheduleEvent`(:676) 加 `estimatedMinutes`；`toMap`(:747) / `fromMap`(:768) / `copyWith`(:792) 三处同步 | `Task`(:239)（存储层待办另一形态，不动）；其余 16 字段 |
| `cc_helper_app/lib/storage/storage_service.dart` | ① `ScheduleStore._normEvent`(:1191) 对新字段缺键/非法收敛 null（身份字段 id / title / startDate 于 ：1193-:1198，其余缺键收敛 null）；② `TodoStore.loadState` 版本白名单(:483-:486) 由「只认当前版 + v1」改为接受 1..todoVersion 全部历史版本（递版衔接点，见步骤 6；`todoVersion = todoSchemaVersion`(:410)）；`TodoStore`(:398) 侧归一化经 `todo.dart` 迁移链自然生效 | `clearSlots`(:154-167)、`kClearJournalVersion`(:174)、`ScheduleStore.scheduleVersion = 1`(:1175)、`exportBackup`(:2911) 键集合、:490 迁移链调用点（只换入升级后的链函数，语义不动） |
| `cc_helper_app/lib/agent/commands/todo_commands.dart` | `TodoCommands.add`(:99) / `edit`(:157) 加 `estimatedMinutes` 参数与范围校验 | `deadlineRevision` 既有口径（第二章 §3.4 顺延纪律沿用） |
| `cc_helper_app/lib/agent/commands/schedule_commands.dart` | `ScheduleCommands.add`(:84) / `update`(:141) 加 `estimatedMinutes` 校验；`toTodo`(:275) 加转移参数经 `TodoCommands.add` 落到新待办 | `delete`(:248)、既有提醒/发布逻辑 |
| `cc_helper_app/lib/today/today_items.dart` | 新增冲突检测读侧纯函数（当日时间块 → 冲突对 + 重叠分钟 + 备选空档）与「未排入时间轴」分类 | `ScheduleDateGroup`(:370)、`_compareScheduleItems`(:396)、既有分组/排序 |
| `cc_helper_app/lib/today/today_page.dart` | 新增时间轴排布、冲突标注、备选时段卡（一键接受 / 保留原样） | 未送达置顶区(:200/:232)、五个常驻 section（:273 到期与逾期待办 / :286 今天的日程 / :299 物品到期 / :309 今天的习惯 / :322 昨晚睡眠） |
| `cc_helper_app/lib/agent/persisted_data.dart` | `PersistedTodoRepository`：`_toRecord` 读侧按 `todoNormalizeEstimatedMinutes` 收敛 `estimatedMinutes`；`add` 转发 `record.estimatedMinutes`；`update` 只在值变了时进 patch（显式 null = 清空，非法值交命令层整次拒绝，这里不截断、不钳制） | 其余字段映射与仓储行为 |
| `cc_helper_app/lib/agent/in_memory_data.dart` | `InMemoryTodoRepository.add` 补 id 重建时带上 `estimatedMinutes`（评审 C6）；`_nextOf` 下一期继承父代 `estimatedMinutes`（C4），并与命令层同口径继承 `dueTime` / `reminder`（C9 / T12） | 其余仓储行为 |
| `cc_helper_app/lib/data_center/dc_writes.dart` | `scheduleReasonText` 补 `errScheduleEndDateRequired`（M5）与 `errScheduleEndTimeWithoutStart`（M7）两条文案，与 `schedule_tools.dart` 入口逐字一致 | 其余原因码文案 |
| `cc_helper_app/lib/data_center/module_form_page.dart` | `_prevalidate` / `_firstInvalidFieldKey`：「有 endTime、无 endDate」只拦非重复日程，表单标签同步（M4） | 其余表单校验 |

> **表末 4 行是落地核对时补列的**（2026-12-13，主会话）。原清单漏列：落地提交 `bd6c8721` 实际改了 15 个 lib 文件、11 个测试文件。其中 `persisted_data.dart` 是工单漏项——不映射 `estimatedMinutes`，§4.2 的落库断言与验收 #4 在仓储路径上走不通。第 12 步施工员照「动工单外的文件先停下」向主会话提问（运行 `dwfrun-208adf43`，提问 `dwfq-208adf43-2`），主会话核对后授权最小改动三处（读侧映射、`add` 转发、`update` 转发），代码注释里的「经主会话授权补入」属实。另外 3 个文件是评审修复带进来的，来由见上表括号里的意见编号与评审留痕。

### 2.2 新增 / 扩展（测试侧）

| 文件 | 新增 / 扩展 |
|---|---|
| `cc_helper_app/test/agent/date_arg_test.dart` | 新增（当前不存在；`test/agent/` 下现无 date_arg 相关测试，经 `ls` 核实） |
| `cc_helper_app/test/agent/todo_tools_v2_test.dart` | 扩展 |
| `cc_helper_app/test/agent/schedule_tools_test.dart` | 扩展 |
| `cc_helper_app/test/agent/commands/commands_test.dart` | 扩展 |
| `cc_helper_app/test/core_logic/todo_v2_migration_test.dart` | 扩展 |
| `cc_helper_app/test/core_logic/storage_layer_test.dart` | 扩展（`ScheduleStore._normEvent` 缺字段不判损坏；注意此文件在 `test/core_logic/` 下，`test/storage/` 无同名文件，经双向 `ls` 核实） |
| `cc_helper_app/test/today/schedule_events_test.dart` | 扩展（该文件已 import `storage/envelope.dart` 与 `today/today_items.dart`，经读文件头核实） |
| `cc_helper_app/test/today/today_items_test.dart` | 扩展 |
| `cc_helper_app/test/today/today_page_test.dart` | 扩展 |
| `cc_helper_app/test/data_center/module_form_schedule_repeat_test.dart` | 新增（M4 表单保存：重复日程「有 endTime、无 endDate」只改标题可保存；非重复日程仍拦） |
| `cc_helper_app/test/agent/persisted_data_test.dart` | 扩展（落地核对时补列，工单原漏列；4 条用例走真实 `PersistedTodoRepository`：add 转发与读侧映射、update 变更与显式清空、边界 5 / 480、非法值整次拒绝） |

以上既有测试文件均经 `ls` 核实存在；不读入其内容断言，扩展时保持既有用例全通过（回归不红）。

---

## 3. 施工步骤（14 步，按依赖排序）

> 设计文档 §3.1 映射表的「规则」列通式把分钟写死、照抄会错（复核成立：如 :419「晚上 + h（6–11）→ (12+h):30」把 :30 写死、:415 由 h=1 推不出示例 13:00）——**必须按「小时换算 × 分钟后缀」两维实现**，各行的示例结果才是验收 oracle。

**实现两维表（小时换算，由映射表各行示例反推，逐行可验算）：**

| 时段词 | 接受小时 | 换算 | 示例 |
|---|---|---|---|
| 早上 / 上午 | 6–11 | 原值（0h + h） | 七点 → 07:00 |
| 中午 | 11、12 | 原值 | 十二点 → 12:00；十一点 → 11:00 |
| 中午 | 1–2 | 12 + h | 一点 → 13:00 |
| 下午 | 12 | 原值（不加 12） | 十二点 → 12:00 |
| 下午 | 1–5 | 12 + h | 三点 → 15:00 |
| 晚上 | 6–11 | 12 + h | 七点半 → 19:30 |
| 晚上 | 12 | 次日 00:00，**落库日期 +1 天**（B5 拍板）并向用户明示「已记为明天 00:00」 | — |
| 凌晨 / 半夜 | 12 | 00:00（同 +1 天——待定项 D2，已拍板按推荐） | 半夜十二点 → 00:00 |
| 凌晨 / 半夜 | 1–5 | 原值 | 一点 → 01:00 |
| 任意时段词 + 越界小时（如「下午六点」「早上一点」「凌晨六点」） | — | 解析失败 → 追问一次，不猜 | — |
| 无时段词的裸中文时刻（如「三点」「两点半」「七点二十」） | — | **追问一次，不猜**（与 B1/B2 同纪律；裸说法能否默认解析属待定项 D4，已拍板按默认：一律追问） | 「三点」→ 追问；数字形裸值仍走 `normalizeTimeArg` 不受影响 |

**分钟后缀（独立于小时维度）：** 无后缀 → `:00`；「半」→ `:30`；「一刻」→ `:15`、「三刻」→ `:45`（「二刻」词表未列 → 追问）；「点 X 分」/「点过 X 分」→ `:XX`（X 同义，阿拉伯 0–59 或中文数字，中文范围见待定项 D1）。

**步骤：**

1. `date_arg.dart` 新增 `normalizeChineseTimeArg()`：按上述两维表实现中文时刻 → `HH:mm`，中文数字先归一化（含 D3 的「两 = 二」），返回值携带跨天偏移（仅午夜零点语义为 +1 天），越界组合返回解析失败；不动既有 `normalizeTimeArg()`(:72) 与日期词表。
2. `date_arg.dart` 新增统一入口 `resolveDateTimeArg()`：日期走 `resolveDateArg()`(:56)、时刻先数字形 `normalizeTimeArg()`（`7:00` / `19:30` 不重复处理，映射表 :423 行）、失败再走 `normalizeChineseTimeArg()`，跨天偏移并入日期；**解析失败拆两个场景、各有回显与载体**——①日期已解析 + 时刻不可解析 → 时刻追问、回显携带**已解析日期**（设计 ：438-:439）；②日期词表外 + 时刻已解析 → 日期追问卡回显携带**已解析时刻**、不丢（设计 ：432）；载体 = 给 `DateArgUnknown`(:44) 加可选回显字段（构造默认参数向后兼容，既有调用点零改动）；失败纪律一律不猜。
3. `todo_tools.dart` 接入 `todo.add`(:235) / `todo.update`(:611)：`dueTime` 参数先走新解析器（数字形兜底即老 LLM 翻译路径保留）；新写时刻追问卡文案（复用 ：447 分支的 `ToolStatus.needsInput` + `MissingFieldFollowUp` 机制，现有卡文案是追问日期、时刻卡需新写）；追问未答 → **不自动落库**；用户只给日期 / 标题时由模型重调 `todo.add` 落日期 / 标题、`dueTime` 留空；本次追问卡标「时刻未定」，重调后的结果卡不自动标记（本批不实现自动降级链路，见 §9.3；映射表降级行 ：438-:439 的自动落库结果不承诺）；「晚上十二点」→ 次日 00:00 且日期 +1、卡片明示（B5）。
4. `schedule_tools.dart` 接入 `schedule.add`(:363) / `schedule.update`(:632)：`startTime` / `endTime` 走同一解析器（数字形兜底保留）；**add 的开始时刻是中文说法且认不出 → `startTime` 落空 = 全天事件并标「时刻未定」**（`degradeTimeToAllDay: true`）；**update 的开始时刻是中文说法且认不出 → `needsInput` 追问一次、不写库、不改既有时刻**（默认 `degradeTimeToAllDay: false`）。**例外（M2，实现/测试既有口径，本单补明）**：纯数字形但非法（如 `25:00`、`abc`）在 add 与 update 都保持既有失败卡（`errScheduleTimeInvalid`）——数字形回归不变（add 侧既有用例断言失败状态、PA-1A 补断言失败卡文案；update 侧由 PA-1A 新增 `25:00` 用例断言失败卡文案，见 §4.3）；「全天降级 / 追问一次」只适用于**含中文的说法**认不出。**开始时刻没定住时结束时刻一并留空（M6 / M7）**：开始时刻认不出（降级）或没给时，结束时刻不解析、不追问、不落库（`endDate` 单独解析保留），数字形非法的 `endTime` 不再拖垮整条 add。
5. `domain_models.dart` 给 `TodoRecord`(:252) 加可选字段 `estimatedMinutes`（`int?`，null = 未填，不伪装默认值）并同步 `copyWith`(:299)。
6. `todo.dart` 新增 `todoNormalizeEstimatedMinutes`：合法（5–480 且 5 的倍数的 int）返回原值，缺字段收敛 null（复用 v1→v2 迁移补 null 先例 ：415-416），非法历史值读侧收敛 null（仿坏 reminder 收敛先例，不判损坏、不静默丢条目）；`todoSchemaVersion`(:90) 按开工实测递一版（写单时点 2→3），新增迁移函数（幂等、只归一化形状不改值）串入迁移链（v1→v2→v3，`todoMigrateTaskToV2`(:412) 与 `todoMigrateEnvelopeToV2`(:449) 原样保留）；base 归一化点(:415-416) 与 merged 归一化点(:613-614) 接入；**同步修改 `TodoStore.loadState` 版本白名单（`storage_service.dart` :483-:486）**：由「只认当前版 + v1」（`todoVersion = todoSchemaVersion`(:410)）改为接受 1..todoVersion 全部历史版本——否则递版后盘上所有 version=2 存量信封 → badVersion，且按 ：524「读不出来时一律不写」纪律待办域读写全断；盘上 v2 信封照旧经 loadState(:490) 调用的迁移链函数内存归一化（estimatedMinutes 缺字段补 null）并随下一次正常保存惰性落盘。
7. `todo_commands.dart` 给 `TodoCommands.add`(:99) / `edit`(:157) 加 `estimatedMinutes` 参数：写侧校验超出 5–480 或非 5 步进 → 整次拒绝并提示范围（B6：不截断、不钳制）。
8. `envelope.dart` 给 `ScheduleEvent`(:676) 加可选字段 `estimatedMinutes`：`toMap`(:747) 写键、`fromMap`(:768) 缺键收敛 null（仿既有可空字段缺键收敛先例）、`copyWith`(:792) 加参，三处同步。
9. `storage_service.dart` 把 `ScheduleStore._normEvent`(:1191) 对 `estimatedMinutes` 的缺键 / 非法值收敛 null（身份字段 id / title / startDate 口径不变，:1193-:1198，缺字段不判损坏）；`ScheduleStore.scheduleVersion`(:1175) 保持 1（加可空字段无形状破坏，不递版本）。
10. `schedule_commands.dart` 给 `ScheduleCommands.add`(:84) / `update`(:141) 加 `estimatedMinutes` 校验（校验在命令层，同第 7 步口径）；`toTodo`(:275) 加 `estimatedMinutes` 转移参数并经 `TodoCommands.add` 落到新待办（设计 ：498「跟随转移」，已核对转移方法行号）。
11. `today_items.dart` 新增冲突检测读侧纯函数：输入当日时间块列表（日程有起止时间、或只有开始时间 + `estimatedMinutes` 的 `[start, start+estimated]`；待办有 `dueTime` + `estimatedMinutes` 者按 `[dueTime − estimatedMinutes, dueTime]` 倒推），输出冲突对 + 重叠分钟数（左闭右开 `[start, end)`，相接不算冲突，缓冲默认 0 分钟、可配置 15 分钟——配置后判定区间两侧各扩缓冲分钟数，B3）；**跨午夜口径**：待办块按**落库日期**归当日，倒推起点早于当日 00:00 时裁剪为 `[00:00, dueTime)`；日程单场按 `[startDate, endDate]` 日期跨度归当日（开始日裁到 24:00、结束日裁到 `[00:00, endTime)`，昨天 22:00 → 今天 02:00 今天计 `[00:00, 02:00)`），重复日程只展开当日发生场、**忽略 `endDate`**（既不作系列终点过滤，也不参与当日块长度）；裁剪后的空区间（`dueTime = 00:00` 的 B5 场景）在左闭右开语义下与任何块不相交、自然判不冲突；同时输出「未排入时间轴」分类（全天事件、无 `dueTime` 待办、无 `estimatedMinutes` 待办）与备选空档计算（当日 08:00–22:00 窗口内找长度 ≥ 该项时长的最近空档、按开始时间排序取前 3，不跨天）。
12. `today_page.dart` 新增时间轴排布与冲突标注（「与 XX 冲突（重叠 N 分钟）」）+ 备选时段卡：用户点备选 → 走 `schedule.update` / `todo.update` 只改这一项，其他项不动；点「保留原样」→ 只关闭提示、冲突标注保留；不改 `ScheduleDateGroup` 分组结构(:370)、五个常驻 section(:273/:286/:299/:309/:322) 与未送达置顶区(:232)。
13. 新增 `test/agent/date_arg_test.dart` 与 `test/data_center/module_form_schedule_repeat_test.dart`（后者是 M4 修复补的表单保存回归：重复日程「有 endTime、无 endDate」只改标题也能保存，非重复日程仍拦），并扩展 §2.2 其余九个既有测试文件，钉住 §4 测试计划的全部断言（映射表每行、越界组合、「12点 / 7点」追问、`estimatedMinutes` 落库 / 迁移 / 解码、冲突判定、备选时段、数字形回归）。
14. 合入前按总则「口径重算规则」(:37-42) 用 `docs/development/personal-agent-2026-12-10/tools/census.mjs`（或手工同法）实测并回填 §6 口径表「落地后」列：census 六项 `tools` / `backupKeys` / `clearSlots` / `journalVersion` / `moduleKeys` / `dataCenterModules` 均应为开工实测 + 0（对不上停等人），`todoSchemaVersion` = 开工实测 + 1，`scheduleVersion` 不变。

---

## 4. 测试计划（每步 ↔ 测试文件 ↔ 断言要点）

> 纪律：不许出现没有有效断言的测试；每个用例断言到具体值（HH:mm、日期 ISO、字段值、冲突对、分钟数），不写「不抛错即过」的空断言。

### 4.1 `test/agent/date_arg_test.dart`（新增；对应步骤 1–2）

- 映射表逐行钉住（§3.1 :412-:423 每行各一例）：早上七点 → `07:00`；上午十点半 → `10:30`；中午十二点 → `12:00`；中午一点 → `13:00`；下午三点 → `15:00`；下午三点一刻 → `15:15`、下午三点三刻 → `15:45`（注意设计原文 ：417 带「下午」时段词）；下午三点二十分 → `15:20`（D1 默认值下）；晚上七点半 → `19:30`；半夜十二点 → `00:00`（+ D2 裁决的偏移断言）；凌晨一点 → `01:00`；早上九点过十分 → `09:10`。
- 越界组合（:431）：`下午六点`、`早上一点`、`凌晨六点` → 解析失败（不产出时刻、不猜）。
- 特殊小时：`下午十二点` → `12:00`（下午 + 12 不加 12）；`晚上十二点` → `00:00` 且跨天偏移 = +1 天。
- 无时段词（B1/B2 拍板 + D4）：`12点`、`7点` 等数字形裸值，以及裸中文时刻（`三点`、`两点半`、`七点二十`）→ 一律需追问（不默认上午 / 下午 / 中午，不猜默认方向）。
- 数字形回归：`7:00` → `07:00`、`19:30` → `19:30` 走 `normalizeTimeArg` 既有逻辑（含既有宽容补零与越界返回 null：`7:0` → `07:00`、`25:00` → null），新解析器不改变其行为。
- 混用归一化（:440）：原写「`三点 30 分` → `15:30`」与两维表 :92 / D4（裸中文时刻一律追问）冲突，**按 D4 修订为：无时段词的混用写法一律追问**（`三点 30 分` → 解析失败、不猜），**带时段词才解析**（`下午三点 30 分` → `15:30`、`凌晨两点 30 分` → `02:30`）。依据：2026-12-11 D4 拍板 + 主会话确认（测试头注释留有记录；第 1 步施工员向主会话提问 `dwfq-208adf43-1`，主会话答复按 D4 执行）；测试 `test/agent/date_arg_test.dart` 同口径钉住。
- D3：`凌晨两点` → `02:00`、`凌晨两点半` → `02:30`（钉「两 = 二」，用例带时段词；裸说法走 D4 追问纪律）。
- 组合入口两场景分开断言：①`明天` + 无法解析时刻 → 时刻追问，回显含已解析日期「明天」（对应设计 :438-:439）；②`下下周` + `下午三点` → 日期追问，回显含已解析时刻 `15:00` 不丢（对应设计 :432）。

### 4.2 `test/agent/todo_tools_v2_test.dart`（扩展；对应步骤 3、5）

- 「明天下午三点开会」一次解析成功：`dueDate` = 次日 ISO、`dueTime` = `15:00`、无追问卡（验收 §6 第 1 条）。
- `晚上十二点`：落库日期 = +1 天、`dueTime` = `00:00`、卡片明示「已记为明天 00:00」（B5）。
- `12点` / `7点`：`needsInput` 追问卡（新时刻文案）；未答**不自动落库**，用户只给日期 / 标题时由模型重调 `todo.add` 落日期 / 标题、`dueTime` 留空（验收 §6 第 3 条；不是工具自动降级，重调结果卡不自动标「时刻未定」，见 §9.3）。
- `estimatedMinutes = 60` 随 `todo.add` / `todo.update` **工具参数**透传到命令层落库成功（工具层用例：`test/agent/todo_tools_v2_test.dart`；`schedule.add` / `schedule.update` 同口径，见 4.3）；越界 / 非步进 → 整次拒绝且复用范围文案；update 支持 `clearEstimatedMinutes: true` 清空（T11，`copyWith(clearEstimatedMinutes:)` / 命令层同名参数），清空后卡片不再显示预估；`copyWith` 保留既有 `clearDueTime` / `clearReminder` 行为。
- 归属说明：对话填法「大概 1 小时 → 60 / 半小时 → 30 / 大概 20 分钟 → 20 / 2 个小时 → 120 / 只说大概一会儿 → 追问」（设计 :448）**定为 LLM 侧换算**——§3.2 与 §3.1 不同，无新增客户端函数的需求项，客户端参数层只收 int 并做范围校验；五条换算与「大概一会儿 → 追问」是对话层提示词口径，**不在本章客户端测试范围**（评审 P6 认同，验收 #4 映射已按此收敛）。

### 4.3 `test/agent/schedule_tools_test.dart`（扩展；对应步骤 4）

- `schedule.add` 时刻走新解析器：`startTime` 中文形可直解（如「下午三点」→ `15:00`），数字形回归不变。
- `schedule.add` / `schedule.update` 的 `estimatedMinutes` 工具参数落库（60 / 90）；非法值（33 / 485）整次拒绝并复用范围文案；`schedule.update` 支持 `clearEstimatedMinutes: true` 清空（T11）。
- 时刻不可解析按入口与输入形状分开：**含中文的说法**认不出时，`schedule.add` 开始时刻 → `startTime` 落空 = 全天事件 + 卡片标「时刻未定」；`schedule.update` 开始时刻 → `needsInput` 追问、不写库、既有时刻不变（`schedule_tools_test.dart` 的「时刻认不出 → 追问一次」用例）。**纯数字形非法（如 `25:00`）在 add/update 都保持既有失败卡**（`errScheduleTimeInvalid`；add 侧既有「非法时刻 → 失败卡」用例断言失败状态并补断言失败卡文案，update 侧由 PA-1A 新增 `schedule.update` + `startTime: '25:00'` 用例断言失败卡文案与不写库；M2 / M8）。
- `schedule.add` 开始时刻没定住时结束时刻一并留空（M6 / M7）：开始时刻认不出（如「下午六点」）+ 只给 `endTime`（无 `endDate`）→ **不追问结束日期**、不落 `endTime`，卡片披露「结束时刻这次没记」；数字形非法的 `endTime`（`25:00`）不拖垮整条 add；完全不传 `startTime`、只给 `endTime`（±`endDate`）→ 落库 `startTime` 与 `endTime` 均为 null、`endDate` 按解析结果保留。
- `schedule.update` 取消重复（`repeat: 'none'`）且结果留下「有 `endTime`、无 `endDate`」→ 失败卡给**专用**提示（不复用「结束早于开始」）、不改库（M5）。
- `schedule.add` 开始时刻降级为全天时**不落结束时刻**（M3）：中文时刻认不出（如「下午六点」）且同时给了 `endDate` / `endTime` → 落库 `startTime` 与 `endTime` 均为 null、`endDate` 按解析结果保留；卡片含「时刻未定」与「结束时刻这次没记」的说明。
- `schedule.update` 既有字段更新行为回归（不因新解析器改动数字形结果）；重复日程的 `update` 只给 `startTime` / `endTime`（不给 `endDate`）→ 成功且 `endDate` 保持 null（重复日程忽略 `endDate`，M1）。

### 4.4 `test/core_logic/todo_v2_migration_test.dart`（扩展；对应步骤 6）

- `todoSchemaVersion == 3`。
- v1 / v2 旧信封经迁移链后：条目不丢、`estimatedMinutes` 解码为 `null`（验收 §6 第 4 条后半）。
- `todoNormalizeEstimatedMinutes` 断言：`60` → `60`；`5` → `5`；`480` → `480`；`3` → null（< 5）；`485` → null（> 480）；`33` → null（非 5 步进）；缺字段 → null；`0` → null。
- 迁移幂等：同一 v3 信封二次迁移结果不变；迁移不重置既有排程 / 消费状态（沿既有用例口径）。
- `TodoStore.loadState` 版本白名单回归（步骤 6 的衔接点）：盘上 `version: 2` 信封（含任务条目）→ state `'ok'`、条目不丢、`estimatedMinutes` 为 null；`version` 以 `todoSchemaVersion + 1` 动态构造 → `'badVersion'`（不认未知版本）。⚠️ 既有写死版本的用例须同步修订：本文件 ：162 期待 ok 的 `'version': 2` 用例保持 ok 并补 estimatedMinutes null 断言；:194-:207「version 3 → badVersion」用例改为以 `todoSchemaVersion + 1` 动态构造（递版后 3 是合法版本，硬编码会假失败）——只改测试期望不改白名单是错误修法，两处必须一起动。

### 4.5 `test/core_logic/storage_layer_test.dart`（扩展；对应步骤 9）

- `ScheduleStore` 读入缺 `estimatedMinutes` 键的旧 Map：不判损坏、条目保留、字段收敛 null（`_normEvent` 身份字段 id / title / startDate 口径不变）。
- 读入含 `estimatedMinutes` 的 Map：值如实读出。

### 4.6 `test/today/schedule_events_test.dart`（扩展；对应步骤 8）

- `ScheduleEvent.toMap` → `fromMap` 往返：`estimatedMinutes` 保真。
- `fromMap` 缺键 → `null`；`copyWith(estimatedMinutes:)` 生效且不丢其他字段。

### 4.7 `test/agent/commands/commands_test.dart`（扩展；对应步骤 7、10）

- `TodoCommands.add` / `edit`：`estimatedMinutes = 60` 落库成功；`10`（< 5 范围外）、`500`（> 480）、`33`（非 5 步进）→ 整次拒绝、无写入、错误提示含「5–480 / 步进 5」（B6）。
- `ScheduleCommands.add` / `update`：同上三例拒绝口径。
- 结束时刻的专用拒绝（M5 / M7）：`add` 的 `startTime` 空 + `endTime` 非空 → `errScheduleEndTimeWithoutStart`、整次拒绝不写库；重复日程取消重复（`repeat: 'none'` / `clearRepeat: true`）后留下「有 `endTime`、无 `endDate`」→ `errScheduleEndDateRequired`、原事件不变；补 `endDate` 后可只取消重复。
- `toTodo`：日程 `estimatedMinutes` 转移后出现在新 `TodoRecord` 上（「跟随转移」）。

### 4.8 `test/today/today_items_test.dart`（扩展；对应步骤 11）

- 冲突判定（验收 §6 第 5 条）：10:00–11:00 与 10:30–11:30 → 冲突、重叠 30 分钟；10:00–11:00 与 11:00–12:00 → 不冲突（左闭右开相接）。
- 缓冲（B3，验收 §6 第 6 条）：默认 0 分钟时相接两项不冲突；配置 15 分钟后相接两项判冲突（两侧各扩 15 后重叠）；**备选空档按 2 × 缓冲让位**（判定口径 `gap < 2 × 缓冲` ⇒ 候选块要与占用块保持 ≥ 2 × 缓冲 的间隔），并断言「接受备选后 conflicts 为空」。
- 待办倒推块：`dueTime = 15:00`、`estimatedMinutes = 60` → 块 `[14:00, 15:00)`。
- B5 跨午夜组合：`dueTime = 00:00`（次日落库）、`estimatedMinutes = 30` → 倒推起点早于当日 00:00，块裁剪为 `[00:00, 00:00)` 空区间，断言与任何块（如 10:00–11:00）都不判冲突（左闭右开空集语义）。
- 只开始无结束日程：`startTime = 09:00`、`estimatedMinutes = 30` → 块 `[09:00, 09:30)`。
- 未排入时间轴区：全天事件（无 `startTime`）、无 `dueTime` 待办、无 `estimatedMinutes` 待办 → 进「未排入时间轴」，不标冲突、不参与备选计算（B7）。
- 备选时段：当日 08:00–22:00 窗口内取空档、长度 ≥ 该项时长、按开始时间排序取前 3、不跨天推荐；重复事件只展开当日发生（**忽略 `endDate`**：既不作系列终点过滤，也不当成跨天块），单场跨天事件两个方向都测：当日=起始日裁到 24:00、当日=结束日裁到 `[00:00, endTime)`（如昨天 22:00 → 今天 02:00 计 `[00:00, 02:00)`）。
- `ScheduleDateGroup` 分组结构与 `_compareScheduleItems` 排序回归（既有用例全过）。

### 4.9 `test/today/today_page_test.dart`（扩展；对应步骤 12）

- 冲突项在时间轴标注「与 XX 冲突（重叠 N 分钟）」；不自动移动任何项。
- 备选卡呈现 2–3 个备选；点备选 → 仅该项被 `update` 改期（断言其他项时间不变）；点「保留原样」→ 提示关闭、冲突标注仍在（验收 §6 第 5 条）。
- 重复日程（repeat 非空且非 none）作为一键改期目标时，接受备选后落库只改 `startTime` / `endTime`，`endDate` 仍为 null（M1：不把系列起始日伪造成系列终点）。
- 五个常驻 section 与未送达置顶区不回归（既有用例全过）。

### 4.10 `test/data_center/module_form_schedule_repeat_test.dart`（新增；M4）

- 重复日程（repeat 非空且非 none）+ `endTime`、无 `endDate`：数据中心表单只改标题 → 保存成功，`endDate` 仍为 null（M1 口径在表单入口同样成立）。
- 非重复日程清空 `endDate` 但保留 `endTime` → 表单就地报「有结束时刻必须先有结束日期。」、不落库（M4 不放宽）。

---

## 5. 行为与边界纪律对照清单（评审员逐条核对）

照抄设计 §4（:464-471）+ 总则相关纪律，每条给出核对方法：

| # | 纪律条目（设计原文语义） | 核对方法 |
|---|---|---|
| 1 | 中文时刻解析失败 → 追问一次，不猜；追问未答 → 不落库时刻，不静默改时间 | 4.2 追问卡用例 + 4.1 无时段词用例；评审看 `todo_tools.dart` 追问分支未答不自动落库、模型重调时只落日期 / 标题 |
| 2 | 「12点」「7点」无上下午时不默认上午或下午，追问一次（B1/B2 拍板） | 4.1 断言解析结果为「需追问」而非任何具体 HH:mm |
| 3 | 冲突只提示、给备选、用户一键接受才改期；不静默重排，不自动移动任何已有日程 / 待办 | 4.9 断言「点备选只改这一项」+ 代码评审确认无任何自动写库路径；4.8 备选计算是纯函数无副作用 |
| 4 | `estimatedMinutes` 缺失时不伪装默认值落库；空闲计算里无值者按 0 分钟计（第二章 §3.3 :300），不写回字段 | 4.4 缺字段 → null（非 0）；代码评审确认无「默认 30 分钟」之类写回 |
| 5 | 预估时长只呈现、不评价（不说「这个任务太长了」） | 评审 4.9 冲突 / 时间轴文案：只有事实（重叠分钟数），无评价语 |
| 6 | 老路径保留：LLM 先转 `15:00` 再校验的 `normalizeTimeArg` 路径不删除，新解析器优先（设计 §5 第 4 条） | 4.1 数字形回归用例全过；评审 `todo_tools.dart` / `schedule_tools.dart` 调用顺序为先新解析器后 `normalizeTimeArg` |
| 7 | 歧义阶梯（总则 ：29）：缺字段追问一次、多候选让用户选、不猜值；写操作幂等（`ToolSpec.businessKey`） | 追问卡复用 `MissingFieldFollowUp` 机制（`todo_tools.dart:447` 先例）；既有幂等键不因加参改变 |
| 8 | 写侧范围拒绝不截断、不钳制（B6） | 4.7 三例拒绝断言 + 无截断值落库 |
| 9 | 读失败 / 损坏纪律（总则 ：19-21）：缺字段旧数据解码 null 不判损坏、不静默丢条目 | 4.4 / 4.5 迁移与解码用例 |
| 10 | DST `gap` / `overlap` 与本章冲突检测同名不同义，不复用、分开钉住（设计 ：393 / :500） | 评审确认本章未 import / 未改 `reminder_planner.dart`；4.8 冲突判定为独立纯函数 |

---

## 6. 口径变化（计算过程与前后数字）

按总则「口径重算规则」（设计 :37-42）：本批落地后以 `docs/development/personal-agent-2026-12-10/tools/census.mjs` 实测为准，对不上停等人（写单时点实测运行输出：tools 63 / backupKeys 20 / clearSlots 12 / journalVersion 6 / moduleKeys 8 / dataCenterModules 8，`ok: true`；本批落地后实测运行输出：tools 72 / backupKeys 21 / clearSlots 13 / journalVersion 7 / moduleKeys 9 / dataCenterModules 8，`ok: true`、`nailsConsistent: true`，加 `--expect` 按上述六值精确对账退出码 0、`mismatches: []`）。基线表数字是 main `be345bc` 的（设计 :54-66）；本批开工时前面批次 PA-0A~PA-0D-gap 已按各自工单改过口径（README §4 :87-:100），本表只记**本批增量**——README §4 :95 PA-1A 行口径为「不变」。本批六项口径增量全为 +0，唯一 +1 是 `todoSchemaVersion`。

| 口径 | 开工预期（按批次序，以实测为准） | 本批变化 | 落地后 | 计算与重算方法 |
|---|---|---|---|---|
| Agent 工具 | 按 census 实测（写单时点 HEAD `2f15d4fe` 实测 63，不作为施工依据；PA-0B +1、PA-0D +7、PA-0D-gap +1–2 后，README §4 :94 预期 **72–73**） | **+0** | 72 | 解析在客户端参数层（`date_arg.dart`），四个写工具只加可选参数、不新增 `ToolSpec`。重算 = 数各 `*_tools.dart` `specs()` 实例数（写单时点分布 expiry 11 + ledger 6 + todo 7 + weight 6 + kit 8 + notes 5 + habit 9 + alarm 1 + schedule 5 + sleep 5，todo 7 / habit 9 已实数复核：`todo_tools.dart:114-122`、`habit_tools.dart:36-46`；分域数字经 PA-0B / PA-0D 各自工单递进后已变，以实测为准）。⚠️ `tool_registry_impl.dart:12` 头注释写 todo「6 项」、:16 写 habit「7 项」均滞后（:20 另列 +2、:22 合计正确）——以 `specs()` 实例数为准，勿数注释 |
| 备份键 | 按 census 实测（PA-0D 后 21，README §4 :93） | **+0** | 21 | 字段加在已有 `todo` / `schedule` 键信封内，不新增键。重算 = `coreExportPayload()` 键 + `exportBackup()` 追加键逐键点数（写单时点快照：core 11 键 `core_logic/core/core.dart:1264`，schemaVersion / exportedAt / threshold / notify / dnd / analytics / categories / items / weights / weightSettings / ledgerEntries + 追加 9 键 `storage_service.dart` :3045 todo / :3048 personalMemory / :3049 preferences / :3050 weeklySummaries / :3051 notes / :3055 habits / :3060 chat / :3061 schedule / :3065 sleep；PA-0D 合入后应已含 `ledgerBudget`，键位行号以实测为准） |
| 清空槽 | 按 census 实测（PA-0D 后 13，README §4 :93） | **+0** | 13 | `clearSlots`（`storage_service.dart:154-167`）逐项点数：main / prefs / aiKey / todo / corrupted / notes / habits / sleep / personalMemory / schedule / preferences / weeklySummaries（写单时点 12；PA-0D 后应多 1 槽） |
| Journal 版本 | 按实测（PA-0D 后 v7，README §4 :93） | **+0** | v7 | `kClearJournalVersion`（`storage_service.dart:174`，写单时点 = 6） |
| ModuleKey | 按实测（PA-0D 后 9，README §4 :93） | **+0** | 9 | `enum ModuleKey`（`cc_helper_app/lib/storage/backup.dart:55`）逐值点数：ledger / completedTodos / items / weights / notes / habits / schedule / sleep（写单时点 8） |
| DataCenterModule | 按实测（写单时点 8，census `dataCenterModules` 实测运行输出） | **+0** | 8 | `enum DataCenterModule`（`cc_helper_app/lib/data_center/data_center_models.dart:19`）8 值：expiry / ledger / todo / weight / notes / habits / schedule / sleep——基线表 ：62「模块 8 个」同时覆盖此枚举与 `ModuleKey`，对账两项都要点 |
| 待办信封版本 | 按实测（写单时点 2；按批次序 PA-0A~PA-0D-gap 均不动待办信封，开工应仍为 2） | **+1** | 3 | `todoSchemaVersion`（`todo.dart:90`，写单时点已核出 2——设计 §8 :506 此处留白「需核对」，以核对值为准）→ 新增 `estimatedMinutes` 递进一版，复用 v1→v2 迁移链先例；版本号只能串行递增，开工若非 2 则以实测值 +1 施工 |
| 日程信封版本 | 1 | **1（不变）** | 1 | `ScheduleStore.scheduleVersion = 1`（`storage_service.dart:1175`）：加可空字段 + `_normEvent` 缺键收敛 null 无形状破坏，不递版本 |
| 今日页 section | 常驻 5（写单时点；先行批次按各自工单无今日页 section 增量，开工实测为准） | **+0**（新增时间轴排布与冲突标注挂在现有分组之下） | 5 | 五 section :273/:286/:299/:309/:322 + 置顶区 :232，结构不动（行号为写单时点核对值） |

---

## 7. 验收对照（设计 §6 :480-488 逐条映射）

| # | 验收标准（设计原文） | 映射 |
|---|---|---|
| 1 | 「明天下午三点开会」一次解析成功：日期为次日、`startTime` 为 `15:00`，不再追问上下午；数字形 `normalizeTimeArg` 用例全部仍通过 | 4.2 首条用例 + 4.1 数字形回归（步骤 2–4） |
| 2 | 映射表每一行各有测试钉住；「晚上十二点」落库日期为次日且卡片明示「已记为明天 00:00」 | 4.1 映射表逐行用例 + 4.2 B5 用例（步骤 1、3） |
| 3 | 「12点」「7点」无上下午时追问一次且不落库时刻；未答不自动落库，用户只给日期 / 标题时由模型重调 `todo.add` 落日期 / 标题、时刻留空（重调结果卡不自动标「时刻未定」） | 4.1 无时段词用例 + 4.2 追问卡与重调用例（步骤 1、3；本批不实现自动降级链路，见 §9.3） |
| 4 | 待办「大概 1 小时」落库 `estimatedMinutes = 60`；旧数据缺字段解码为 `null`、列表正常显示 | 可测部分：4.2 工具层 `todo.add` / `todo.update` 带 `estimatedMinutes` 落库 + 4.3 日程工具同口径 + 4.4 迁移解码 null（步骤 3、5–7）。**对话换算归属已写死为 LLM 侧**：对话填法五条换算与「大概一会儿 → 追问」属提示词层口径（§3.2 无客户端中文时长解析函数的需求项，与 §3.1 不同），客户端参数层只收 int 并做范围校验，不在本章客户端测试范围——本行无映射不到测试的悬空断言 |
| 5 | 10:00–11:00 与 10:30–11:30 判冲突、重叠 30 分钟、给 2–3 个备选；10:00–11:00 与 11:00–12:00 不冲突；点备选只改一项；点「保留原样」冲突标注仍在 | 4.8 冲突判定用例 + 4.9 备选 / 保留原样用例（步骤 11–12） |
| 6 | 缓冲配置 15 分钟时相接两项判冲突，备选时段相应后移 | 4.8 缓冲用例（备选「相应后移」断言：缓冲开启后空档起点 = 原起点 + 2 × 缓冲；并断言接受备选后 conflicts 为空）（步骤 11） |

---

## 8. 与既有代码的衔接（施工位置已逐个打开核对）

| 衔接点 | 实际位置（施工找这里，勿按设计文档 §7 的路径+工具 id 字面找） |
|---|---|
| 解析器新增 | `cc_helper_app/lib/agent/tools/date_arg.dart`：`DateArgUnknown`(:44，本章加可选回显字段——场景②时刻回显的载体)、`resolveDateArg`(:56)、`normalizeTimeArg`(:72，正则 `^(\d{1,2}):(\d{1,2})$`、越界返回 null) |
| 日期词表 | `cc_helper_app/lib/core_logic/rule/rule_todo.dart`：`kDayOffsets`(:237)、`todoAiResolveRelativeDate`(:326)、`_todoAiStripTime`(:705，只剥短语不产出 HH:mm)——均不动 |
| 写工具 id 字面 | **工具 id 在 tools 层不在 commands 层**（设计 §7 :496/:498 标注有误，复核成立）：`todo.add` = `todo_tools.dart:235`、`todo.update` = `todo_tools.dart:611`、`schedule.add` = `schedule_tools.dart:363`、`schedule.update` = `schedule_tools.dart:632`、`schedule.to_todo` = `schedule_tools.dart:909` |
| 写命令层 | `TodoCommands.add` = `todo_commands.dart:99`、`edit` = `todo_commands.dart:157`；`ScheduleCommands.add` = `schedule_commands.dart:84`、`update` = `:141`、`toTodo` = `:275` |
| 追问机制先例 | `todo_tools.dart:447` `DateArgUnknown` 分支 → `ToolStatus.needsInput` + `MissingFieldFollowUp`（现有文案追问日期，时刻卡文案新写） |
| 待办归一化 / 迁移 | `cc_helper_app/lib/core_logic/todo/todo.dart`：`todoSchemaVersion`(:90)、`todoNormalizeDueTime`(:301)、`todoNormalizeReminder`(:315)、`todoMigrateTaskToV2`(:412，base 补 null :415-416)、`todoMigrateEnvelopeToV2`(:449)、merged 归一化(:613-614) |
| 存储形状 | `storage_service.dart`：`TodoStore`(:398) 及其 `loadState` 版本白名单(:483-:486，递版必须同步——改为接受 1..todoVersion，否则盘上 v2 信封 → badVersion、按 ：524 纪律待办域读写全断)与 ：490 迁移链调用点、`todoVersion = todoSchemaVersion`(:410)、`ScheduleStore`(:1163，`scheduleVersion = 1` :1175)、`_normEvent`(:1191，身份字段 id / title / startDate :1193-:1198，其余缺键收敛 null) |
| 日程信封 | `envelope.dart`：`ScheduleEvent`(:676)、`toMap`(:747)、`fromMap`(:768)、`copyWith`(:792)；`Task`(:239) 为存储层待办另一形态，本章不动 |
| 今日页 | `today_items.dart`：`ScheduleDateGroup`(:370)、`_compareScheduleItems`(:396)；`today_page.dart`：置顶区(:200/:232)、五 section(:273/:286/:299/:309/:322) |

---

## 9. 风险与待定项

### 9.1 待定项（2026-12-11 用户已拍板：四项均按「推荐默认值」一列施工）

| # | 问题 | 来源 | 推荐默认值（已拍板采用） | 若裁决相反的改动面（仅留档） |
|---|---|---|---|---|
| D1 | 分钟的中文数字范围：映射表 ：418「点 X 分」X 为 0–59（「三点二十分 → 15:20」）与降级表 ：440「中文数字只认一至十二与半 / 一刻 / 三刻，超出 → 追问」自相矛盾（复核成立） | 检查员 contradiction[0] | 按「小时 / 分钟两维」读法消解：小时中文数字限一至十二（+ D3 的「两」）；分钟支持中文组合 1–59（十五 / 二十 / 三十 / 四十五等）+「半 / 一刻 / 三刻」+ 阿拉伯 0–59；「二刻」仍追问。映射表行「三点二十分 → 15:20」按验收 §6 第 2 条钉住 | 只删分钟中文组合解析分支与对应测试行（二十分等改期望为追问），步骤顺序不变 |
| D2 | 「半夜十二点」「凌晨十二点」是否与「晚上十二点」（B5 拍板：次日 00:00 且落库日期 +1 天）同样 +1 天——映射表 ：420 未写 +1，同为午夜零点语义但落库不对称（复核成立） | 检查员 contradiction[2] | 与 B5 同口径：半夜 / 凌晨 + 十二点 → 次日 00:00、落库日期 +1 天、卡片明示；凌晨 / 半夜 + 1–5 点不偏移 | 只改 `normalizeChineseTimeArg` 午夜分支的偏移值与 4.1 对应用例断言 |
| D3 | 「两」的归一化（两点半是高频口语，设计未提） | 施工时发现 | 两 = 二（凌晨两点半 → 02:30，用例带时段词），测试钉住 | 删 4.1 的 D3 用例与归一化映射一行 |
| D4 | 无时段词的裸中文时刻（「三点」「两点半」「七点二十」）如何处理——两维表原无此行，而「三点三刻 → 15:45」类断言与之矛盾（评审 P2） | 评审 P2 | **一律追问一次，不猜**（与 B1/B2 同纪律）；映射表时刻示例全部带时段词，测试按「下午三点三刻 → 15:45 / 凌晨两点 → 02:00」钉带时段词形式。**混用写法同口径**：`三点 30 分` 属无时段词 → 追问；`下午三点 30 分 → 15:30` 才解析（§4.1 已回填修订） | 若裁决裸说法可默认解析，必须定默认方向（并写清与 B1/B2「数字形裸值追问」的边界），改两维表该行、4.1 对应用例与 D3 交叉引用 |

### 9.2 已定决策（B1–B7，2026-12-10 用户拍板，设计 ：513-:519，按拍板值施工不再讨论）

B1/B2：`12点` / `7点` 追问一次不猜；B3：冲突缓冲默认 0 分钟、可配 15 分钟；B4：`estimatedMinutes` 参与晨间空闲计算（无值按 0，本章只供字段）；B5：晚上十二点 → 次日 00:00 并明示、落库日期 +1 天；B6：5–480 分钟、步进 5，超出写侧整次拒绝不截断；B7：无 `dueTime` 的待办不参与冲突检测、只参与空闲合计。

### 9.3 实现口径风险（不需裁决，施工时按此执行）

- 映射表「规则」列通式把分钟写死、小时换算与分钟后缀被揉成一个通式，照抄会错（复核成立）——按 §3 开头的两维表实现，各行示例结果为验收 oracle。
- 「写侧整次拒绝」与「读侧收敛 null」是两条路径：本会话新写入（对话 / 命令层）超范围 → 拒绝；盘上历史数据非法值 → 归一化收敛 null（仿坏 reminder 收敛先例），不判损坏、不静默丢条目。
- B3 的 15 分钟缓冲档在本批**只提供参数能力**：`buildTodayTimeline(bufferMinutes:)` / `todayAlternativeSlots(bufferMinutes:)` 已支持并透传到备选卡；今日页固定用默认 0 分钟，本批不新增设置项 / 存储键（避免越出 §1.2 范围），设置项随第二章设置页落地（C7）。
- 「晚上十二点」日期 +1 在工具参数解析层完成后进入命令层，`deadlineRevision` 沿命令层既有口径（设计第二章 §3.4 :309：显式改 dueDate / dueTime 时 +1）自然适用，本章不写特判；若第二章批次尚未合入，以合入时的命令层实际口径为准并在评审时核对。
- 「时刻未定」降级（:438-:439）与「追问未答」的组合（待办）：追问一次 → 答了带时刻落库；未答 → **不自动落库**；用户只给日期 / 标题时由模型重调 `todo.add` 落日期 / 标题、`dueTime` 留空、**本次追问卡**标「时刻未定」，不静默丢日期；重调后的结果卡不自动标「时刻未定」。本批不实现自动降级链路（T10）；设计 :438 的自动落库/标记结果不承诺，由模型重调实现只落日期/标题、时刻留空。日程侧按入口分开：`schedule.add` 的开始时刻**是中文说法且**认不出 → 全天降级落库（`degradeTimeToAllDay: true`），且此时**不落 `endTime`**（M3：结束时刻随开始时刻一起留空，卡片披露「结束时刻这次没记」；`endDate` 已解析则保留作日期跨度）；开始时刻**没给**（本来全天）时同样不解析、不追问、不落 `endTime`（M7：结束时刻无所依附，`endDate` 单独解析保留），命令层对「`startTime` 空 + `endTime` 非空」给专用原因码 `errScheduleEndTimeWithoutStart`（不复用「结束早于开始」）；`schedule.update` 的开始时刻**是中文说法且**认不出 → `needsInput` 追问一次、不写库、既有时刻不变（默认 `degradeTimeToAllDay: false`），不套用待办的「先追问、未答再重调」路径；取消重复（`repeat → none`）后若留下「有 `endTime`、无 `endDate`」→ 专用原因码 `errScheduleEndDateRequired`（M5：提示补结束日期或清结束时刻，不复用「结束早于开始」）。**纯数字形非法（如 `25:00`）是例外**（M2）：add / update 都保持既有失败卡（`errScheduleTimeInvalid`），不进入全天降级 / 追问；只有含中文的说法认不出才走上两段。
- 重复日程的 `endDate` 在**本批今日时间轴 / 冲突检测口径**里不作系列终点过滤（`scheduleOccurrencesInRange` 仍只按 repeat 展开），也不参与当日块长度；非法 `endDate` 仍按读侧脏数据列入「未排入」。`scheduleDisplayDates` 的展示口径不在本批改动范围。若后续要支持「系列到 endDate 结束」，需在 occurrence 展开处过滤并补 `endDate` 之后的用例（T9 / T13）。**由同一口径（M1）**：重复日程（repeat 非空且非 none）允许「有 `endTime`、无 `endDate`」（命令层 `_validateEvent` 对该形状放行，其余情形仍拒绝）；今日页对重复日程接受备选只改 `startTime` / `endTime`，**不补写 `endDate`**（不把系列起始日伪造成系列终点）。
- 同日 `endTime == startTime` 按 `invalidTime` 处理（重复与单场同口径，C8）；不能因命令层允许 `end == start` 就扩成 `start – 24:00` 的假块。

### 9.4 预期冲突文件（与其他批次同文件多区域，合入顺序提示）

| 文件 | 本章动的区域 | 其他批次动的区域 | 两边各要保留什么 |
|---|---|---|---|
| `date_arg.dart` | 新增两个函数 | 第四章 P1-C 定时任务预期复用 / 扩展本文件 | 本章不改 `resolveDateArg` / `normalizeTimeArg` / `DateArgUnknown` 既有签名；后续批次只增不改 |
| `todo_tools.dart` / `schedule_tools.dart` | 四个写工具加可选参数、时刻解析接入 | 第六章 P1-3 的暂停 / 启用聊天工具（= PA-0D-gap，按批次序**已先行合入**）；第四章 create_todo / create_schedule（= PA-2B，本批之后）同族文件 | 本章不新增 `ToolSpec`、不改既有工具 id 与 `businessKey`；先行批次已落的工具不动，后续批次的参数增量各自独立 |
| `todo_commands.dart` / `schedule_commands.dart` | 加 `estimatedMinutes` 校验 | 第二章 P1-A 顺延 / 改期走同一写入口（`deadlineRevision` 口径在 `todo_commands`）；第四章 action 经命令层建待办 / 日程 | 本章只加可选参数与校验分支，不改既有方法签名语义；`deadlineRevision` 既有口径原样保留 |
| `core_logic/todo/todo.dart` | `todoSchemaVersion` 递进一版与 v2→v3 迁移 | 第六章 P1-3（= PA-0D，按批次序**已先行合入**）对 todo.dart 归一化 / 迁移链的改动以开工实测为准（README §4 :93 预期 journal v6→v7） | 本章迁移独立成函数、迁移链可串联（v1→v2→…→本章新版）；本章不动 `clearSlots` / journal，与 PA-0D 已落地的 journal 递进无交集，版本号按开工实测串行 +1 |
| `storage_service.dart` | `ScheduleStore._normEvent` 一个字段 | 第一章 P0-C（= PA-3A，按批次序在本批**之后**）动 `exportBackup` 键集合（README §4 :99 预期 24 键）与清空口径 | 本章不动 `exportBackup` 键集合 / `clearSlots` / `kClearJournalVersion`，区域不重叠；每批合入后按 §6 方法各自重算备份键与清空口径 |
| `domain_models.dart` / `envelope.dart` | `TodoRecord` / `ScheduleEvent` 加可空字段 | 第四章 P1-C 引用同两模型建待办 / 日程 | 只加可空字段、`copyWith` 同步加参，旧调用点零改动 |
| `today_page.dart` / `today_items.dart` | 时间轴排布 + 冲突标注 Widget 分支；新增纯函数 | 第二章 P1-A 把「今日规划」入口挂今天页顶部 | 本章不动页面顶部与五个 section 结构、不动 `ScheduleDateGroup` / `_compareScheduleItems`；冲突集中在 build 方法新增分支，先合先重排、后合批次叠加施工时以「不动既有 section」为准绳 |

### 9.5 main 侧基点说明

PA-1A 为施工工单，不出合并工单（合并口径另行出具）。此处只记录**写单时点**的抽查结论：分支自文档基线 `be345bc` 以来已有 10 个提交（HEAD `2f15d4fe`），抽查的工具 63 / 备份键 20 / 清空槽 12 / journal v6 无漂移，无「main 侧新增且必须保留的键 / 工具 / 槽」事项。施工时点的开工预期口径见 §6（按批次序应为工具 72–73 / 备份键 21 / 清空槽 13 / v7 / ModuleKey 9），以开工实测为准。

---

## 10. 交付物清单（完成定义）

1. §2.1 的 15 个 lib 文件（原列 11 个 + 落地核对时补列 4 个）按 §3 十四步与评审修复改完，§1.2 不做项零越界。
2. §2.2 的 11 个测试文件（新增 2 个、扩展 9 个）按 §4 断言要点写全，全部通过；既有用例零回归。
3. §5 十条纪律逐条可核对（评审员按表逐项打勾）。
4. §6 口径重算表回填施工后实测值（步骤 14）。
5. §9 待定项 D1 / D2 / D3 / D4 已按推荐默认值拍板（2026-12-11），对应用例断言即 §4 所写的默认值，无需再回填。
