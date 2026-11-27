# 批 9 · 工程设计（batch9-engineering-design）

| 项目 | 内容 |
| --- | --- |
| 文档 | docs/android/architecture/batch9-engineering-design.md |
| 版本 / 状态 | 2026-11-26-1 · fused-android-team 架构师席（立得稳）· 阶段 4 开工前的工程设计；**只写文档，不写业务源码、不装依赖、不构建** |
| 上游确认 | AD-027（2026-11-26 用户整版确认进入实现）；AD-013、AD-018~028 |
| 需求基线 | [01-analyst-requirements](../requirements/batch9-draft/01-analyst-requirements.md) 2026-11-26-8（134 AC = 122 独立 + 12 专业候选）；本文引用 AC 编号，不重抄全文 |
| 平台研究 | [batch9-feasibility](../research/batch9-feasibility.md) 2026-11-26（插件边界、原生触发有效性门、widget 语义、DST 算例）；本文全部平台事实沿用该研究 §9 来源登记，不重做检索 |
| 既有裁定 | [development-plan](development-plan.md)（C-1~C-8 契约、批 0~8 切片）、[2026-11-23-storage-reload-ruling](2026-11-23-storage-reload-ruling.md)（SerialWriteQueue 并发纪律、reloadFromDisk 守卫） |
| 写入范围 | 仅本文件（另在 development-plan.md 末尾**追加**批 9 登记条目，不改历史内容）；其余一切只读 |
| 纪律 | 专业候选（需求稿 §15.2 / §16.2 的 12 条）一律标「候选未逐项批准」；不确定处进 §9 开放问题，不拍板；引用不重抄 |

---

## 0. 结论速览

| 决策点 | 结论 | 性质 |
| --- | --- | --- |
| 新域存储 | 笔记、习惯各用**独立信封键**（照搬 todo 独立键先例），主信封 schemaVersion 5 不动；备份 12 键 → **14 键** | 工程定夺 |
| 待办扩展 | todo 信封 **version 1 → 2**（AD-018 已授权修订冻结契约）；新增可选 `dueTime` / `reminder` 配置与**提醒账**；迁移零追发 | 工程定夺（迁移语义中「存量任务默认不激活提醒」须主理人知悉，见 §9 Q2） |
| 统一写入口 | 把各域命令函数显式化为**唯一落库入口**，对话工具（ToolExecutor）与数据中心表单（批 9 新增）同源调用 | 工程定夺（需求稿 §9.3「同源落库」的落点） |
| todo 触发通道 | **自建原生 alarm 桥**（MethodChannel + AlarmManager + 自有 receiver + headless Dart 回调）承载 todo 排程与发布门；flutter_local_notifications 只保留渠道与 show/cancel（expiry 链不动） | 工程定夺，理由见 §3.2（插件原生触发无业务门，可行性 §4.5） |
| 有效窗实现 | 门函数纯函数化：非截止时 `now < D`；仅截止时 `M0 <= now < M1`（已选 occurrence）；DND 顺延、消费认领、恢复对账全部过同一门（PRO-AC-63~72） | 工程定夺（业务已定 AD-026，此处是实现契约） |
| widget 路线 | **Kotlin RemoteViews + 小型 MethodChannel**，不引 home_widget | 工程定夺，理由见 §5.1（可行性 §5.2 推荐 + 本仓 MainActivity.kt 自写通道先例） |
| 笔记隐私门 | 双层防线：工具回填 sanitizer（结构性）+ 出站组装守卫（最终防线）；说明身份按服务商/端点记录 | 工程定夺；确认交互细节候选（NOTE-AC-14）未逐项批准 |
| 切片 | S1 数据基座 → S2 工具与对话 → S3 数据中心可写化；S4 提醒引擎 → S5 通知面；S6 widget；S7 隐私门与收尾；S8 回归移交（§7） | 工程定夺 |

---

## 1. 范围与不做什么

### 1.1 做什么（对照 AD-018~027）

1. **待办本地提醒全链**（AD-018 / AD-025 / AD-026）：截止时刻、提醒模式、单条覆盖、发布门、消费账、分条分组通知、通知直接完成、正文深链本地详情、DST 挂起态。对应 PRO-AC-16~72、CHAT-AC-41~46。
2. **笔记、习惯两个新模块**（AD-020）：存储、命令层、工具族（notes.* 5 项 / habit.* 7 项）、数据中心域、备份/清空连带。
3. **数据中心扩为六类本地完整管理**（AD-019）：表单接入权威命令层，离线可用。
4. **六类只读桌面小组件**（AD-021）：WDG-AC-01~12。
5. **已确认基线修复**（本期计划 D00a / D00b / D00d）：结果卡动作同排（CHAT-AC-35/36）、设备当地日期来源 + 客户端相对日期解析（TOOL-AC-26 等）、`ledger.stats` 三处偏差恢复基线 + 折线图（TOOL-AC-27~32）。
6. **笔记按需出网隐私门**（AD-024）：NOTE-AC-01~17、CHAT-AC-45。

### 1.2 不做什么（明确排除）

| 项 | 排除依据 |
| --- | --- |
| 图表收入切换控件（D13）、独立统计页（D14）、习惯每日提醒（D15） | 主理人范围约束，本期不新增（待整稿原型确认的历史门已被 AD-027 关闭，范围约束仍有效） |
| todo 归档状态、聊天工具单条删除扩展、离线自然语言规则分支（CHAT-AC-44） | U13 / U14；数据中心手动删除是唯一 Android 增量 |
| 稍后提醒 / 再次提醒动作、组摘要批量完成 | U20 明确排除 |
| 标签/文件夹/置顶/富文本/图片/Markdown/加密/云同步（笔记）、评分/成就/量化目标/每周频率（习惯） | 需求稿 §6.7 / §7.7 |
| 桌面小组件写操作、配置活动、刷新时限承诺 | U7；AD-021 不承诺实时或 30 分钟内必刷新 |
| `USE_EXACT_ALARM`、全屏通知、常驻前台服务、闹钟式持续鸣响 | 可行性 §4.1（用途限定与既有裁定） |
| 修改 expiry 既有渠道 / 通知链 | U12；expiry 语义批 6 已验，本批只读复用 |
| 小程序侧等价能力、iOS | AD-013 Android 先行；需求稿 §8.10 |
| 信封 schema 5→6 迁移（主信封） | 本设计用独立键扩域，不动主信封版本链 |

---

## 2. 数据模型与迁移

### 2.1 新域：笔记与习惯（独立信封键）

照搬 todo 独立键先例（`StorageKeys2.todo`），不进主信封（schemaVersion 5 冻结不动，迁移链零风险）：

| 键 | 信封形状 | 版本 |
| --- | --- | --- |
| `shelf-life-manager-v1_notes` | `{version, notes: [Note], updatedAt}` | 1 |
| `shelf-life-manager-v1_habits` | `{version, habits: [Habit], checkins: [CheckIn], updatedAt}` | 1（两数组同信封：删除习惯连带打卡在同一提交内原子完成） |

```dart
class Note {  // 需求稿 §6.4 建议草案
  String id; String? title;        // 可空；空 = 派生标题（正文首行），派生不落库
  String body;                     // 必填纯文本；数值上限 5000 码点为候选（NOTE-AC-16）
  int createdAt; int updatedAt;
  String source;                   // manual / voice；不新增 chat 值（沿 EntrySource 口径）
}
class Habit { String id; String name; int createdAtLocalDay; }  // 创建本地日冻结（HABIT-AC-10/12）
class CheckIn { String habitId; String dateKey; int updatedAt; } // (habitId, dateKey) 唯一；dateKey=提交时设备本地日
```

- 读侧纪律照搬 `TodoStore.loadState`：`empty/ok/corrupted/badVersion/ioError` 五态；静默丢条目=损坏（NOTE-AC-05 / HABIT-AC-06 读取失败态不伪装空库）。
- 连续天数是**派生值不落盘**，查询时现算（候选算法见 §2.5；HABIT-AC-09~12 为候选未逐项批准）。
- 写侧一律经 §2.4 权威命令层；打卡唯一性在命令层以「重读 + 队列内存在性检查」保证（见 §3.6 同款跨 isolate 纪律）。

### 2.2 待办信封 version 2：时刻 + 提醒字段 + 提醒账

AD-018 已授权修订「todo version 1 冻结」（需求稿 §11 实现契约变更行）。迁移链 **1 → 2**，挂在既有 `todoSchemaVersion` 机制上（`core_logic/todo/todo.dart:71`、`storage_service.dart` badVersion 分支）：

```dart
class Task {                       // 既有字段全部保留；以下全部新增且可空
  // 既有：id / title / source / createdAt / dueDate? / repeat? / completedAt?
  String? dueTime;                 // 'HH:mm'；null = 仅日期任务（≠ 当日 00:00 截止）
  ReminderConfig? reminder;        // null = 未配置（迁移记录，不激活）；显式 off 见下
  int deadlineRevision;            // 业务截止版本号，见下
  ReminderLedger? ledger;          // 提醒账（本期排程的持久状态）
}
class ReminderConfig {
  String mode;       // default | offset | atDeadline | custom | off
                     //   offset 附 offset: '10m'|'1h'|'1d'|'7d'；custom 附 customAt
                     //   继承全局默认 = mode:default（编辑时按全局设置现算）
  String sound;      // inherit | silent | sound（单条覆盖；inherit=沿全局默认静默 U12）
  int? occurrence;   // overlap 消歧：1|2；null = 未选（D23/U22 → timeNeedsConfirmation）
}
class ReminderLedger {
  int generation;                  // 技术排程序号：每次重排 +1；只使旧回调失效，不重置消费（U11）
  String state;                    // unplanned | scheduled | deferred | timeNeedsConfirmation
                                   //   | consumed | skipped | canceled
  int? plannedAtEpoch; String? plannedAtZone;   // 基础点（epoch + IANA zone，双存防单库漂移）
  int? deferredToEpoch; String? deferralReason; // DND 顺延目标 / 原因
  int? consumedAtEpoch; String? publishState;   // ok | publishFailed（见 §3.5 补偿序）
}
```

- **deadlineRevision**（业务截止版本）：仅当用户显式修改 `dueDate` 或 `dueTime` 时 +1；初始 1。消费账按 `(todoId, deadlineRevision)` 归属——每截止版本最多一次（U11）。仅改提醒配置、重启、重授权、重算、撤销完成**不得** +1（PRO-AC-42）；重复任务生成的下一期是**新 task、新 revision**，独立账（PRO-AC-28 / PRO-AC-57）。
- **generation**（技术代）：任何排程/重排/取消动作 +1。旧 PendingIntent 回调带旧 generation → **不是直接发布授权，也不是直接丢弃**：作为对账入口进入恢复门重算（§3.4），由门决定迟发/跳过/挂起（PRO-AC-39 / PRO-AC-54）。重排不增加额度（PRO-AC-22）。
- **迁移规则（1→2）**：v1 任务补 `dueTime=null`、`reminder=null`、`deadlineRevision=1`、`ledger=null`。**零追发**：`reminder=null` 不产生任何排程、不产生任何消费账。
- `reminder=null`（未配置）与 `mode:'off'`（用户显式关闭）区分保存；两者 UI 均显示「提醒关闭」，编辑行为不同（未配置 → 按 U6 默认/全局现算；off → 保持关闭）。该区分是 U16「默认与显式选择必须区分保存」的必然推论（可行性 §1.2）。
- **存量任务不因迁移获得提醒**（设计决策，主理人须知悉，见 §9 Q2）：迁移记录保持无排程；用户此后逐条编辑该任务时按「编辑产生新计划」资格语义处理（基础点已过不排，U9）。

### 2.3 提醒时间的权威表示

- 截止墙钟 = `(dueDate, dueTime)` + 设备当前 zone + `occurrence`。**不把创建时的 epoch 固化为唯一真相**；zone/时区变化后按当前墙钟重算 D / M0 / M1（U17；可行性 §7.3），重算不重置消费。
- 隐含截止：仅日期任务显式偏移以 `D 23:59` 为隐含截止（U16）；默认模式基础点 = `D-1 07:00`，不由 23:59 推导。
- 基础点派生顺序（PRO-AC-45 / PRO-AC-72）：先解析截止墙钟（含 gap/overlap 检测，§3.7）→ 再做日历回退（1d/7d）或实际时长回退（10m/1h）→ 派生出的提醒墙钟**再次**过 gap/overlap 检测。
- 全部计算收敛为纯函数 `ReminderPlanner`（`lib/notify/reminder_planner.dart` 新建）：`(task, settings, zone, now) -> ReminderPlan`；受控时钟注入单测（PRO-AC-16~22、45~50、63~72 的确定性层全走这里）。

### 2.4 六域统一权威写入口

现状：对话工具经 `ToolExecutor`（唯一落库入口）；数据中心只读。批 9 把「命令层」显式化：

```
lib/agent/commands/
  todo_commands.dart    add / edit(含时刻、提醒配置) / complete / undoComplete / delete(数据中心增量)
                        / setReminder / resolveReminderAmbiguity(DST 消歧)
  notes_commands.dart   add / append / update / delete
  habit_commands.dart   create / rename / checkIn / uncheckToday / delete(连带打卡)
  （expiry / ledger / weight 沿用既有 repositories，不重写）
```

- 两个入口同源：ToolExecutor 与数据中心表单**只调命令层**，校验（各模块 F-AC + 新域规则）只在命令层一份（需求稿 §9.3；AUX-AC-31 两入口同因失败）。
- 命令层全部经既有 `SerialWriteQueue` 串行提交（`lib/storage/queue.dart`；主信封与 todo 共链现状维持，notes/habits 加入同一条队列）；写失败不假报、不清输入（OV-2）。
- 写成功后依次触发（同队列任务内）：变更信号（`change_signal.dart` 既有）→ 提醒重排钩子 → widget 投影刷新请求（§5.3）。投影刷新失败不反推业务失败。

### 2.5 习惯统计纯函数

`lib/core_logic/habit/`（新建，纯 Dart 零 Flutter 依赖）：`streak(habit, checkins, today)`、`calendar(habit, checkins, month)`。按日历日序运算（映射日期序数），**禁止** `difference.inDays` 判相邻日、禁止本地时刻 +24h 迭代（DST 日 23/25 小时；可行性 §7.2）。候选算法口径（今天未打不断连续、创建日下界、跨日重核）以需求稿 §15.2 为准，**候选未逐项批准**；金样本自建（无 JS 权威，测试资产变化见 §8.1）。

### 2.6 FileRawStore 信封扩展与清空 / 备份连带面

| 面 | 现状 | 批 9 变化 | 依据 |
| --- | --- | --- | --- |
| 备份 JSON | 12 键（11 键源 + todo） | **14 键**（+ `notes` + `habits`）；notes/habits 读失败 → 整体导出失败（不以空数组冒充） | AUX-AC-23 |
| `ModuleKey` | 四值（ledger/completedTodos/items/weights） | **六值**（+ notes + habits）；各域一行强确认（习惯清空含全部打卡） | AD-019；AUX-AC-21 为候选未逐项批准 |
| `clearAll` 槽位表 | 5 槽冻结 | 扩两槽（notes / habits）；**AD-014 保留偏好原则不变**（偏好不属于业务数据） | AUX-AC-22 |
| 恢复备份 | 信封整体替换 + 影子键重建 | notes/habits 同语义；恢复后**取消全部提醒排程并按迁移规则对账**（备份里的 ledger 状态只作参考，恢复动作不重置额度也不追发，§3.4 恢复门判定） | 可行性 §4.4「不把备份任意历史项当迟发」 |
| widget 投影缓存 | 无 | 新增；清空/恢复/模块清空后同步失效（§5.3） | 可行性 §5.3 |
| 工具注册表 | 37 项（用例钉死） | +12 = **49 项**；`tool_registry_test.dart` 计数断言同步更新 | 需求稿 §11 |
| 设置页 | 通知组（expiry）/数据组四行 | 通知组 + todo 提醒开关与全局默认行；数据组六行；总开关默认开为候选（AUX-AC-19） | U6 / U12 |
| persona | 五模块 | 扩含笔记、习惯 | 需求稿 §11 |

- 密钥排除规则（backup_rules / data_extraction_rules 三名齐全）不动；notes/habits 键**进**系统自动备份的排除讨论：**不排除**（它们是业务数据，随 14 键语义走应用内备份；系统自动备份沿用 allowBackup 现状，与可行性 §3.1「不确认禁止系统云备份的新业务要求」一致，不改规则）。

---

## 3. 提醒调度引擎设计

### 3.1 分层总览

```
┌─ ReminderPlanner（纯函数：基础点 / 顺延目标 / D / M0 / M1 / 有效窗 / DST 检测）
├─ ReminderCommander（排程生命周期：schedule / reschedule / cancel / 对账恢复；调门与账）
├─ PublishGate（发布门，§3.5：身份→版本→DST→有效窗→DND→消费认领）
├─ TodoAlarmBridge（原生 alarm 桥，§3.2：schedule/cancel MethodChannel + receiver）
├─ NotificationService（既有：渠道 + show/cancel；扩展 todo 渠道组，§4）
└─ RecoveryReconciler（boot / 解锁 / 权限恢复 / 时间时区变化的对账入口，§3.4）
```

### 3.2 原生映射与触发通道（含取舍论证）

**结论：todo 排程不经 flutter_local_notifications 的 `zonedSchedule` 直发，改走自建最小原生 alarm 桥。**

论证（对照可行性 §4.5 插件源码核读）：

| 通道候选 | 判定 |
| --- | --- |
| 插件 `zonedSchedule` 直发 | **不可用**：插件原生 receiver（`ScheduledNotificationReceiver`）解析载荷后直接 `showNotification`，不读 todo 的完成/版本/消费/有效窗/DST 状态；`ScheduledNotificationBootReceiver` 重排同样无业务门。门只写在 Dart 排程前挡不住原生直发（可行性 §4.5 明确「不能仅用 Dart 排程前检查」） |
| 周期扫描凑分钟提醒 | **不可用**：WorkManager 周期 ≥15 分钟且不可准点；08:05+6h 扫描是 expiry 档位语义，套用会误杀 D25 分钟槽、也无法保证任一分钟计划（可行性 §4.3） |
| **自建 alarm 桥（选定）** | MethodChannel `cchelper/alarm`：`schedule(id, epochMillis, payload, exact|inexact)` / `cancel(id)`；Kotlin `AlarmBroadcastReceiver`（`setExactAndAllowWhileIdle` / `setAndAllowWhileIdle` 对应 exact 授权态）+ 自有 `BootReceiver`，onReceive 经 callbackHandle 启动 headless Dart isolate 跑**发布门**，门通过后才调既有 `NotificationService.show`。插件保留渠道/show/cancel 职责；**插件 boot 重排只作用于它自己缓存的 expiry 排程，todo 不进插件缓存** → 双恢复器互不干扰（§9 Q9 复核项） |

- **匹配精度与 exact/inexact**：exact 可用（`canScheduleExactAlarms`）→ `exactAllowWhileIdle`；不可用 → `inexact` + `ReminderLedger.state` 与 UI 如实标「非精确、可能晚到、超有效窗可能不显示」（PRO-AC-35）。**不做**「exact 不可用自动降级重排」的瞬时反应——撤权后恢复动作归 §3.4 对账（下一次允许执行时统一处理），不承诺撤权瞬间自动切换（可行性 §4.6）。
- **Doze 频控边界**：allow-while-idle 每应用 ~9 分钟频控（可行性 [A05]）；相近多条提醒在原生层各排各的 alarm，触发后逐一过门，频控导致的迟发按「有效周期迟发」语义处理，不承诺准点。
- **截止时 [S,E) 分钟槽的实现取舍**（任务指定论证项）：
  - 选项 A（选定）：排一个 alarm 在 **S**（槽起点），触发后由发布门判 `M0 <= now < M1`。alarm 略早/系统略拖都不破坏正确性——门是唯一裁决者，槽内发布一次，`M1` 起跳过（PRO-AC-63 的六个边界样本全部由门断言）。
  - 选项 B（否决）：分钟级周期扫描。WorkManager/闹钟均无法提供每分钟扫描（15 分钟下限 / Doze 频控），且扫描本身就绕不开门，徒增功耗与误报面。
  - 选项 C（否决）：排两个 alarm（S 与 E）双保险。E 点触发只能做「超窗撤销可见通知」——但发布若已在槽内完成，撤销会吞掉合法提醒；若槽内未发布，E 点也无事可做。不引入。
  - 推论：**系统拖过整分钟 → 漏发如实发生**（PRO-AC-66「无 OS 触发不记必达通过」）；这是 AD-026 已接受的业务边界，非工程缺陷。
- **DND 22:00–08:00 顺延的业务实现层**（U10 / U18）：应用内判定（`dnd_window.dart` 既有 + L1 内层闸），发布门第 5 关：`now ∈ 窗` → 置 `deferred`、`deferredTo = 随后 08:05`（若用户设置更严窗、其结束晚于 08:05，则顺延目标 = 窗结束时刻——「不可绕免打扰」与「顺延到随后 08:05」两约束的合取），**挂起不消费**，并排一个顺延 alarm（精确到 08:05）。08:05 执行时重过全门：仍在所属模式有效窗 → 发布；超窗（如日期-only 截止时 23:59 槽已被跨夜顺延越过）→ `skipped`（PRO-AC-65 / PRO-AC-32）。顺延目标不是系统实际送达保证。
- **08:05 扫描与本桥的关系**：既有 `kDailyScan`（24h 周期 initialDelay 至 08:05）+ 6h 兜底**保留**，但角色降级为**恢复/对账通道**（顺延挂起态的再评估、漏发补偿检查）；todo 提醒的**首发通道**是本桥的一次性 alarm。扫描入口扩展为「expiry 编排 + todo 对账」两段（`runHeadlessScan` 扩展，后台 isolate 自举存储纪律照搬）。

### 3.3 排程生命周期（新建/编辑 → 建立/不建立）

1. 用户产生新计划（创建、编辑截止/时刻/提醒配置）→ 命令层先算 `ReminderPlan`。
2. **基础点资格门**：基础点已过（含「顺延目标尚未到」也不能救——PRO-AC-21 / PRO-AC-47）→ `state=unplanned`，不排程、不补发；结果卡/详情说明原因并给「改到未来提醒点」入口（U9）。
3. 基础点未来 → 写 `ledger{state:scheduled, generation:+1, plannedAt}` → **业务提交成功后**才调桥排程（持久化失败不得说「已安排」；可行性 §4.4）。
4. DST gap/未选 overlap → 建立被拦截，进入 §3.7 挂起态，不提交无效排程（PRO-AC-67/68）。
5. 排程调用失败（桥返回失败）→ `state` 回退并如实提示「未能安排」，不冒称已排。
6. 关闭提醒 / 提前完成 / 删除 / 改期 → `cancel(id)` + `state=canceled` / 新 revision 重建（PRO-AC-19 / PRO-AC-25 / PRO-AC-26 / PRO-AC-41）。

### 3.4 恢复与对账（boot / 解锁 / 权限恢复 / 时间变化）

统一入口 `RecoveryReconciler.reconcile()`，触发源：自有 `BootReceiver`（BOOT_COMPLETED，解锁后凭据存储可访问）、应用启动/回前台、TIME_SET / TIMEZONE_CHANGED / DATE_CHANGED、exact 权限恢复广播（需应用自监听——插件 boot receiver 不监听此 action，可行性 §4.6）。对每条非 canceled 周期：

```
读库 → 判来源类别：
  A. 当前有效未消费周期（未完成/未删除、revision 现行、state ∈ {scheduled, deferred, timeNeedsConfirmation,
     consumed+publishFailed}）→ 按当前时间重算 D/M0/M1 与基础点：
       - 计划点仍未来 → 重排（generation+1）；
       - 已过计划点但仍在所属模式有效窗（一般 now<deadline；截止时 S<=now<E）→ 受控迟发评估（过全门后发布，
         无固定小时宽限，PRO-AC-30/44/50）；
       - 超窗 → skipped；DND → deferred（挂起不消费）；DST 无效/歧义 → timeNeedsConfirmation（仅该条）；
       - consumed+publishFailed 且仍在窗 → 同周期投递重试一次（§3.5）；
       - 已消费且已发布 → 不动。
  B. 旧 revision / canceled / 已完成 / 已删除 → 取消残留 alarm，不产生任何发布。
  C. 备份恢复后的记录 → 一律按 A 的门重新评估；ledger 仅参考，不当作「曾经排程」的证据绕过门。
```

- `reminder=null`（迁移/未配置）记录永不进入 A。
- 未首次解锁前不访问私有 JSON、不承诺恢复（可行性 §4.6）；force-stop 期间全静默，用户手动打开后走本对账，不限定「只恢复未来点」。
- 恢复不重置消费、不新建额度（PRO-AC-22 / PRO-AC-42）。

### 3.5 发布门与消费账（补偿序）

**发布门（顺序执行，任一不过即按该关处置）**：

| # | 关 | 不过时的处置 |
| --- | --- | --- |
| 1 | 对象存在、未完成、未删除 | 丢弃回调（PRO-AC-25 / PRO-AC-56） |
| 2 | `deadlineRevision` 为现行版本 | 丢弃旧版本回调（PRO-AC-54）；不宽匹配 id |
| 3 | DST 状态 | `timeNeedsConfirmation` → 挂起不消费（§3.7） |
| 4 | 技术新鲜度 | 旧 generation → 转对账（§3.4），不直接发布也不直接消费 |
| 5 | 时间有效窗 | 非截止时 `now < D`；截止时 `M0 <= now < M1`（已选 occurrence 的瞬间边界，不按 HH:mm 字符串比较）→ 超窗 `skipped` |
| 6 | DND | 落窗 → `deferred` + 顺延 alarm，不消费 |
| 7 | 消费原子认领 | 队列内「未消费 → 置 consumed」单次提交；认领失败（竞态已消费）→ 丢弃 |
| 8 | 发布 | `NotificationService.show`（分条分组，§4）；成功 → `publishState=ok`；失败 → `publishState=publishFailed`（可投递重试一次，见下） |

**文件提交与 OS 发布无跨层原子事务的补偿序**（任务指定项；「最多一次 ≠ 必达」是需求稿 §8.5(3) 已定边界）：

- **认领在前、发布在后**：先在串行队列内原子认领（防并发双发），再调 OS。认领与发布之间的崩溃 → 残留 `consumed + publishFailed`（默认值）→ 恢复对账按窗补投一次。补投是**同一次消费的投递重试**，不是第二次消费、不增加业务提醒次数；超窗后补投放弃并标 `skipped`，如实可查（PRO-AC-29 / PRO-AC-30）。
- 权限拒绝（通知权限/渠道关）时**不认领**：如实记录受阻、不冒称已通知；重新允许后由对账按窗评估（PRO-AC-29）。是否「受阻即认领消费」采用保守口径：受阻不认领（保留提醒资格），失败窗口登记实测验证项（需求稿 §17.2 单列要求）。
- 挂起（deferred / timeNeedsConfirmation）永不消费（U10 / U22）。

### 3.6 完成事务（通知 action 直完）

载荷（action 与通知共用）：`{todoId, deadlineRevision, generation, opId}`——不含标题等可变业务内容，权威以重读库为准（可行性 §4.7）。

```
后台回调（onDidReceiveBackgroundNotificationResponse 先例，独立 isolate）
 → opId = 'complete:' + todoId + ':' + deadlineRevision（重复点击同通知 → 同键）
 → 自举存储（bootstrapStorage 纪律）→ 写提交 journal（intent：opId + 载荷摘要）
 → 串行队列内：
     重读权威库 → 校验：对象存在？revision 现行？未完成？
       · 已完成 → 幂等返回「已完成」，不重写、不再生下一期（PRO-AC-53/55）
       · 已删除/revision 旧 → 明确失效结果，不错改他条（PRO-AC-54/56）
       · 校验通过 → 同一提交内完成本条 +（重复任务）生成唯一一条下一期（沿 todo F-05；
         PRO-AC-57：重试/重放不多生、不把旧动作重定向到下一期）
     提交成功 → journal 标 done
 → 提交成功后才：撤销该条通知 / 刷新组摘要 / 刷新详情与 widget 投影
 → 失败/超时/结果不明 → 不假报完成；journal 残留 intent 支持幂等重试（同键至多一次有效转换）；
   通知消失不等于成功（PRO-AC-51/52）
```

- **完成是本地状态操作，不复用投递门的「尚未消费」前置**：提醒已消费、甚至已过期未发布的对象，只要存在且版本现行都可完成（可行性 §4.7 第 2 条）。
- **跨 isolate 互斥现状与增强**：主/后台 isolate 写队列互不可见是已登记窗口（`background_scan.dart:13-16`）。本设计以「重读权威 + journal 定序 + 幂等键」把该窗口收敛为「最后写者胜 + 意图可恢复」；是否再加文件锁（`O_EXCL` 锁文件）做强互斥，**列开放问题 §9 Q1**，不在此拍板。
- 完成后 UI/通知/投影刷新失败不反推业务失败，也不重新执行完成（可行性 §4.7 第 6 条）。

### 3.7 DST gap / overlap 状态机（U22）

纯函数 `resolveWallClock(zone, wallClock, occurrence?) -> {valid(epoch, offset)} | {gap} | {ambiguous(offsets)}`（timezone 0.11.2 侧实现；Android java.time `getValidOffsets/ofStrict` 同模型，可行性 §7.3）：

```
新建/编辑保存时：
  gap   → 拒绝保存该时刻为有效排程，提示改选有效时间；保留输入，不自动平移 02:30→03:30（PRO-AC-67）
  ambiguous 且未选 → 显示两次偏移供明确选择第一次/第二次；不暗用库默认（PRO-AC-68）
  选定  → 记录 occurrence，墙钟 + zone + occurrence 三元组入库
既有周期重算（恢复/时区变化）遇 gap / 未选 overlap：
  仅该条 → state=timeNeedsConfirmation，显著标「时间需确认」；保留原任务/时间/revision/消费数据，
  不消费、不假报已安排；其它提醒不受影响（PRO-AC-69）
用户消歧（选有效时刻 / 选 occurrence）：
  → 回来源资格门（新建/编辑 vs 恢复）+ 当前模式有效窗 + DND + 版本/消费门重评（PRO-AC-70）
  → 确认不增加额度、不补发超窗历史；陈旧回调仍无效
overlap 截止时分钟槽：[S,E) 只按已选 occurrence 的瞬间区间；错过已选窗不转到另一次同名 HH:mm（PRO-AC-71）
派生墙钟（1d/7d 回退产物）同样检测，不静默归一化（PRO-AC-72）
```

- Dart 与 Android 双库 tzdata 一致性是**待实测项**（§8.3）；挂起态持久化原始三元组，重算可随时基于任一库重放，不为单库固化 epoch 为唯一真相。

---

## 4. 通知面

### 4.1 渠道与分条分组（U19 / U12）

| 渠道 | 配置 | 用途 |
| --- | --- | --- |
| `todo_reminder_silent` | Importance.low、无声、无震动 | 默认静默子通知（状态栏仍在，不用 Importance.min） |
| `todo_reminder_sound` | Importance.default、默认声音 | 明确有声偏好的子通知；是否横幅由系统/渠道控制 |
| `todo_group_summary` | Importance.low、无声 | 组摘要专用（永远静默） |
| `expiry_reminder`（既有） | 不动 | U12 |

- 单条覆盖计算：`单条显式(sound/silent) → 全局默认 → 产品默认静默`；`inherit` 与显式值字段区分（可行性 §4.2 第 1 条）。**首期仅静默/有声两档**，不做铃声库（U6 明确有声偏好按系统能力处理；PRO-AC-24 / PRO-AC-61）。
- 分条：每条待办独立通知（id = 稳定函数 `(todoId)`，与 expiry `notificationIdFor(itemId,bucket)` 命名空间隔离）；`groupKey` 统一；子通知 `groupAlertBehavior=children`（发声资格全部来自子通知自身渠道）；摘要 `setAsGroupSummary` + 静默摘要渠道，**摘要创建/刷新/增减成员/展开折叠均不得额外响铃、不占消费、不重置子通知额度**（PRO-AC-62）。不做「仅摘要响铃」混控。
- 划掉：仅移除可见条目（`NotificationInbox` 已过滤 dismissed），不完成、不重置消费、不触发再提醒（PRO-AC-60）。
- 末条移除后撤销空摘要；完成/删除后按剩余有效子项重建摘要，不为刷新计数重发历史子项。

### 4.2 动作、payload 与诚实态

- 每条子通知：正文点击 → 深链该待办**本地详情**（冷启动/运行中同可达；对象已删除 → 诚实失效态「提醒已失效/待办已删除」，不伪造空任务、不跳对话，PRO-AC-27 / PRO-AC-59）；动作「完成」→ §3.6 完成事务。无「稍后/再次提醒」。
- 旧 generation 诚实态：action 带 `generation`，回调重读不匹配 → 反馈「通知已失效（任务已更新/改期）」，指向当前本地详情；不把 id 解析失败改成宽匹配（PRO-AC-54）。
- 失败反馈载体：详情页内状态（完成处理中/失败可重试），不新增有声提醒（U20 边界）。
- 离线：完成与详情均不发 LLM/网络请求（PRO-AC-31 / PRO-AC-58）。

### 4.3 权限路径与降级

| 权限 | 路径 | 拒绝/未授行为 |
| --- | --- | --- |
| POST_NOTIFICATIONS（Android 13+） | 首条带提醒的 todo 创建时按需一次引导；设置页常驻状态行 | 本地数据照常；详情如实显示「未获通知权限，可能收不到提醒」；不循环索权（PRO-AC-29 / 可行性 §4.1） |
| SCHEDULE_EXACT_ALARM（Android 12+，14+ 新装默认拒） | 排程时查 `canScheduleExactAlarms`；未授 → inexact 排程 + 状态「非精确、可能晚到」+ 按需授权引导（`requestExactAlarmsPermission`，AUX-AC-13 既有链路复用） | inexact 一小时范围有省电/Doze 前提，不承诺；超有效窗不显示如实告知（PRO-AC-35） |
| 渠道被用户关闭/静音 | 发布门不拦截（门管业务资格，可见性归系统） | 记录「请求已提交」；不冒称用户已见（§16.0 分层） |

---

## 5. 桌面小组件

### 5.1 路线选型结论

**选定：Kotlin RemoteViews + 小型 MethodChannel；不引入 home_widget 0.10.0。**

理由：

1. 需求形态（六类只读固定摘要、点击深链）与 RemoteViews 能力直接匹配，无需 Glance/Compose 或列表 adapter（可行性 §5.2）。
2. 本仓已有自写 MethodChannel 先例（`MainActivity.kt` 的 SAF 文件通道，批 7）——桥接样板有现成模式；新增自建桥的增量主要是六个 provider 声明与投影读取器。
3. home_widget 0.10.0 **未做集成构建验证**（AGP 9.3.1 / builtInKotlin=false / R8 release 组合未知，可行性 §2.2 明确「不能标已兼容通过」）；其收益（省 saveWidgetData 样板）小于「新增依赖 + 首次整合验证」的成本。标注：home_widget 仍为研究候选，若实现期 S6 发现自建桥工作量超预期，可作为备选重提（属实现期裁量，不改变本期结论）。
4. 避免为 widget 引入第二个后台任务框架（home_widget 的定时增强用 AlarmManager——本批已接受 ≥30 分钟周期，不需要）。

### 5.2 六类只读投影 schema

一个投影文件（schema 示意；`schemaVersion` 独立于业务信封）：

```json
{ "schemaVersion": 1, "revision": 123, "computedAt": "<ISO>", "dateKey": "YYYY-MM-DD", "zone": "Asia/Shanghai",
  "todo":   { "overdue": 1, "today": 2, "titles": ["...", "..."] },
  "items":  { "rows": [ { "name": "...", "dateKey": "...", "days": -2 } ] },
  "notes":  { "titles": ["...", "..."] },
  "habits": { "rows": [ { "name": "...", "doneToday": true, "streak": 5 } ] },
  "ledger": { "monthKey": "2026-11", "expenseFen": 123456 },
  "weight": { "latestDisplay": "67.5", "unit": "kg", "deltaDisplay": "+0.5", "hasDelta": true },
  "errors": { "todo": "ok|empty|readError", "...": "..." } }
```

- 条数上限 3~5 条为专业候选（WDG-AC-03 候选未逐项批准）；口径同源：todo 分组沿用 todo F-02、ledger 本月支出沿 F-05（所选月=本月）、weight 变化沿体重模块既有口径（可行性 §6.2）——widget 不另算第二套数字（WDG-AC-02/05/06 同源断言）。
- 笔记只投影**派生标题**（正文首行），绝不投影正文；习惯只投影今日布尔与连续数。
- **密钥、对话上下文、完整笔记正文一律不进投影**；投影是 launcher 进程可读的最小摘要（可行性 §5.3）。

### 5.3 原子提交与刷新预算

- **写序**：业务提交成功（同一队列任务内）→ 计算六域投影（读权威库，纯函数）→ 单文件**整体原子写**（temp+rename）→ 经 MethodChannel 通知原生侧 `updateAppWidget(所有已添加 id)`。单文件单次提交，避免逐键混合版本（可行性 §5.3）。
- **失效事件**：成功写入、删除/完成、清空全部/模块清空、恢复备份、单位/显示配置变化、DATE_CHANGED / TIMEZONE_CHANGED、跨日（由周期任务与日期事件覆盖）。
- **刷新预算（现实约束）**：六个 provider `updatePeriodMillis=0`（关闭系统周期）；**单一 WorkManager 30 分钟周期任务**仅在「存在至少一个已添加 widget」时运行，最后一个移除后取消（可行性 §6.1）。30 分钟是本批配置选择（系统下限 30 分钟/provider、WorkManager 下限 15 分钟），**不是刷新 SLA**；不承诺时限（U7）。
- 额外刷新点：首次添加（onUpdate）、应用回前台、业务写入（尽力即时，不承诺秒级）。
- **computedAt 真实性**：computedAt = Dart 计算投影的时刻；原生渲染显示「更新于 computedAt」，绝不用当前时间覆盖陈旧快照伪造新鲜度（可行性 §6.1 第三种时间）。读取失败显示「读取失败」不伪装空库；刷新失败保留上次内容且 computedAt 不变（WDG-AC-09/10）。
- 跨月/跨日的「本月支出」「今日状态」由周期任务与日期事件重算投影；周期重画同一份旧摘要不算更新（可行性 §5.3）。
- 点击：仅深链到数据中心对应域列表，无任何写控件（WDG-AC-08）。

---

## 6. 笔记出网隐私门（AD-024 / U8）

### 6.1 出网资格模型

| 场景 | 出站内容 | 依据 |
| --- | --- | --- |
| 记 / 存 / 改 / 删笔记 | 对话输入本身固有出网（CHAT-F07）；工具回填**不含已存标题/正文** | U8 默认私有 |
| 普通检索（「找一下充电器」） | 检索在本机；卡片展示命中条目；**回填模型只有命中数量**，无标题/正文 | U8；NOTE-AC-07/08 |
| 明确请求（「根据我的笔记总结/回答」） | 命中集合才发送：本地检索 → 命中按更新时间倒序+id 稳定 → 注入该轮请求 | U8；NOTE-AC-09/15 |
| 模型自发索取 | 不构成授权；intent 门以用户当前请求为准 | NOTE-AC-15 |

- 意图门：对话轮入口判定「明确按笔记回答/总结/改写/基于笔记生成」类意图（仅存取类不算）；判定为**保守白名单**——不确定 → 不发内容，agent 可追问。命中集合注入走专用路径（该轮请求组装时插入 `notesContext` 消息段），不把笔记内容写进持久聊天历史键。
- 上限控制（20 条 / 20000 码点、末条部分取用）为**候选未逐项批准**（NOTE-AC-17），实现按候选口径落码、验收单列。

### 6.2 五个隔离点（任务指定项）

| 隔离点 | 设计 |
| --- | --- |
| 即时工具回填 | `encodeToolResult`（agent_loop.dart:104）对 notes 工具启用**出站白名单**：lookup 类 ToolResult 的回填 JSON 仅 `{status, matchedCount}`；卡片 summary/fields/rows 是本机 UI，不进回填。实现为 `ToolSpec.outboundPolicy`（默认全量，notes.lookup 覆盖为最小集）——结构性保证而非文本扫描 |
| 后续轮上下文 / 卡片快照 | 命中内容只在**当前轮**请求内；「按笔记回答」轮的 assistant 派生回复在持久化时打 `notesDerived` 标记；后续请求组装时按**当前轮授权**裁剪历史中带标记的消息（裁剪为占位说明，不静默丢整轮语义）。标记裁剪的具体形态列 §9 Q3 |
| 出站最终防线 | `LlmRequest` 组装出口（`chat_controller._buildRequest` 与 `agent_loop.runToolRound` 续跑处）挂统一 `OutboundGuard`：断言 notes.lookup 的白名单已生效、带 `notesDerived` 标记的历史仅在当前轮授权时保留；失败默认**不放行**（需求稿 §6.7「失败默认不放行」） |
| 日志 / 异常 | ai 层日志只记状态码/长度/耗时，不记 messages 与工具回填内容；异常文本白名单化。不可为测试保留真实私密日志（NOTE-AC-13 哨兵断言） |
| 重试 | 重试复用**同一** `LlmRequest` 对象（不重组装）→ 重试不扩大命中/授权范围；重试前的出站守卫结果缓存复用（NOTE-AC-13/15） |

### 6.3 首次说明与按服务商/端点重置

- 首次向某服务商/自定义端点发送命中内容前，明确说明「已存笔记内容将发往当前配置的模型服务商」，取消则不发。说明身份 = 服务商标识 + 端点指纹（**不以 API key 明文作身份**）；同目标不重复、设置页可重置、换服务商/端点重新说明。
- 该交互的记忆/确认细则为**候选未逐项批准**（NOTE-AC-14）；首次说明本身已答（U8），实现按候选口径落码、验收分层（CHAT-AC-45 独立断言不依赖候选交互）。

---

## 7. 工程切片与任务分解

依赖排序；每片=范围/涉及文件/验证门/测试面；「单写者」按 development-plan §4 末共享文件表纪律延伸。

### S1 · 数据层基座（先行，其余全部依赖）

- 范围：notes/habits 独立信封与 Store；todo v2 schema+迁移；ReminderPlanner 纯函数；commands 命令层；备份 14 键；ModuleKey 六值；clearAll 槽位扩展；**批 8 遗留 D-B8-02 保险副本/重试在本片收口**（同属存储层，主信封机制）。
- 涉及文件：`lib/storage/envelope.dart`（新域模型）、`lib/storage/storage_service.dart`（NotesStore/HabitsStore、ClearSlot）、`lib/core_logic/todo/todo.dart`（todoSchemaVersion 2 + 归一化）、`lib/core_logic/habit/`（新建）、`lib/notify/reminder_planner.dart`（新建）、`lib/agent/commands/`（新建）、`lib/storage/backup.dart`、`test/storage/`、`test/core_logic/`。
- 验证门：迁移 1→2 零追发断言；14 键备份 fixture 对照；六域命令层校验单测；ReminderPlanner 表驱动（PRO-AC-16/18/45/63/64 的确定性层）；习惯 streak 金样本。
- 测试面：纯 Dart 单测为主。单写者：`lib/storage/` 沿用 client-l1-b2→data-b7 交接模式，本片单实例。并行度：可与 S2 的 D00b 提示词部分并行（文件不相交），但 S2 工具 schema 依赖本片命令层签名。

### S2 · 工具层与对话（依赖 S1）

- 范围：notes.*/habit.* 12 工具注册；todo.add/update 扩时刻与提醒参数；D00b（system 消息注入设备今天 + 客户端相对日期/时刻解析接入 execute 路径，歧义追问不落库，TOOL-AC-26、CHAT-AC-38/43）；**批 8 遗留 TOOL-AC-01/22 补测与 parser 加固在本片收口**（同属 agent/ai 解析层）；CHAT-AC-46 路由追问；D00d（ledger.stats 三处偏差修复 + direction 接入 + 折线图 CustomPaint + 零月画法，TOOL-AC-27~32）；D00a（结果卡动作同排，CHAT-AC-35/36）；kit 精简卡的同轮写工具伴随判定（AD-023：同轮 calls 集合含写工具 → lunar 卡精简；跨轮场景按消息级终态化降级，实现风险登记）。
- 涉及文件：`lib/agent/tools/`（todo/notes/habit/kit/ledger）、`lib/agent/tool_registry.dart`、`lib/agent/tool_executor.dart`、`lib/ai/prompts.dart`、`lib/agent/agent_loop.dart`、`lib/chat/chat_controller.dart`（system 注入、卡片同排）、`lib/chat/widgets/result_card.dart`、`lib/agent/tools/ledger_tools.dart`。
- 验证门：`tool_registry_test` 49 项；CHAT/TOOL 新 AC 的组件层断言；请求断言（D00b 后 system 带日期）。
- 单写者：`lib/agent/`、`lib/chat/`、`lib/ai/prompts.dart` 本片单实例。并行度：单实例（与 S3 仅在命令层消费面耦合，接口冻结后可并行）。

### S3 · 数据中心可写化（依赖 S1；与 S2 并行度低耦合）

- 范围：六域列表/详情/表单接入 commands；强确认对话框（删除/清空范围文案）；空态新增入口；todo 数据中心手动删除（Android 增量，强确认，不扩聊天单删）；习惯历史日历页；「到对话中修改这条」可选保留。
- 涉及文件：`lib/data_center/`（models/controller/widgets/list/detail）、`lib/data_center/` 新增 notes/habits 页、`lib/settings/` 数据组六行。
- 验证门：AUX-AC-20/22~34 组件层 + MCP 走查；AUX-AC-31 两入口同因失败。
- 单写者：`lib/data_center/` 单实例；`lib/settings/` 与本片共改（设置行 UI 与行为），按共享文件表协调。

### S4 · 提醒引擎（依赖 S1；S2 的 todo 参数先行合入后联调）

- 范围：TodoAlarmBridge（MethodChannel + AlarmBroadcastReceiver + BootReceiver + headless 回调）；ReminderCommander 排程生命周期；PublishGate；RecoveryReconciler；DST 状态机与消歧命令；DND 顺延；扫描入口扩展为 expiry+todo 对账。
- 涉及文件：`lib/notify/`（新增 reminder_commander.dart / publish_gate.dart / recovery_reconciler.dart / todo_alarm_bridge.dart；扩展 background_scan.dart、dnd_window.dart）、`android/app/src/main/kotlin/`（新增 receiver 与通道）、`android/app/src/main/AndroidManifest.xml`（receiver 声明）。
- 验证门：发布门表驱动全边界（PRO-AC-63~72 确定性层）；消费账幂等；恢复对账矩阵；桥的受控触发集成测试（fake channel + 真通道冒烟）。
- 测试面：单测 + 集成 + 模拟器（`am broadcast` 模拟 boot、改系统时间/时区）。单写者：`lib/notify/` + android/ 原生目录本片单实例（原生代码无人并行）。**重型任务纪律**：模拟器走查串行。

### S5 · 通知面（依赖 S4）

- 范围：todo 三渠道；分条分组与摘要静默；完成 action 后台链（§3.6）+ journal；正文深链本地详情 + 失效态页；通知 id 命名空间；设置页通知组 todo 行（全局默认提醒方式）。
- 涉及文件：`lib/notify/`（notification_service 扩展、notify_copy 扩展）、`lib/chat/` 或 `lib/data_center/`（本地详情深链落点，与 S3 协调）、`lib/settings/`。
- 验证门：PRO-AC-24/27/51~62 组件层 + 集成（完成事务 mock 失败注入）；模拟器通知组/深链/离线完成走查。
- 单写者：`lib/notify/` 从 S4 接力（同实例或严格交接）；详情页与 S3 共文件，走共享文件表。

### S6 · widget（依赖 S1；与 S2~S5 并行）

- 范围：投影计算纯函数 + 写后钩子；MethodChannel 投影提交；六 provider + 布局 + 读取器；单一 30 分钟周期任务；日期/时区刷新事件；点击深链。
- 涉及文件：`lib/widgets/`（新建投影层）、`android/.../widget/`（新建六 provider）、`AndroidManifest.xml`、`lib/storage/`（写后钩子挂点，与 S1 协调）。
- 验证门：投影 schema 单测（六域同源口径）；清空/恢复失效；WDG-AC-01~12 模拟器走查（深色三档覆盖）。
- 单写者：`lib/widgets/` + android widget 目录本片单实例；与 S4 共改 Manifest——**Manifest 为共享文件，本片与 S4 串行合入或经整合实例**。

### S7 · 隐私门与收尾（依赖 S2）

- 范围：notes 出站白名单与 OutboundGuard；notesDerived 历史标记与裁剪；首次说明与端点身份记录；日志/异常/重试隔离；NOTE 哨兵测试资产。
- 涉及文件：`lib/agent/`（outbound_guard.dart 新建、tool_registry 扩 outboundPolicy）、`lib/chat/chat_controller.dart`、`lib/ai/`（日志纪律）、`lib/settings/`（说明重置行）。
- 验证门：NOTE-AC-07~13/15 请求断言（出站抓取层）；CHAT-AC-45。
- 单写者：`lib/agent/`、`lib/chat/` 与 S2 同域——S7 排在 S2 收口后接力，不并行。

### S8 · 回归与移交（依赖全部）

- 范围：134 AC 全量分层回归（§8）；跨片影响面复核；真机矩阵清单移交（§8.2）；遗留如实登记。
- 依赖 S1~S7；QA 席主导，架构席复核切片边界。

### 切片一览

| 片 | 依赖 | 可并行 | 建议实例 |
| --- | --- | --- | --- |
| S1 | — | — | client-data-s1 |
| S2 | S1 | 与 S3 弱并行 | client-agent-s2 |
| S3 | S1 | 与 S2 并行（命令层接口冻结后） | client-aux-s3 |
| S4 | S1(+S2 todo 参数) | — | client-notify-s4 |
| S5 | S4 | — | client-notify-s4 接力 |
| S6 | S1 | 与 S2~S5 并行（Manifest 串行合入） | client-widget-s6 |
| S7 | S2 | — | client-agent-s2 接力 |
| S8 | 全部 | — | 整合实例 |

---

## 8. 测试与验收映射要点

### 8.1 分层（对齐需求稿 §16.0）

| 层 | 载体 | 覆盖 |
| --- | --- | --- |
| 确定性单测 | 受控时钟/zone 注入；门函数、Planner、streak、投影、OutboundGuard、完成事务状态机 | PRO-AC-16~22/45~50/63~72 的计算与门；NOTE-AC-16/17 候选边界；HABIT-AC-09~12 候选算法 |
| 组件/集成层 | mock gateway/桥/存储；完成事务失败注入；出站请求抓取 | PRO-AC-51~62；NOTE-AC-07~13；AUX-AC-24~34 逻辑面 |
| 模拟器走查（MCP） | AVD API 36；改时间/时区、`am broadcast` boot、通知组交互、widget 添加 | 深链、分组、离线完成、投影刷新、DST 样本（纽约 2027 双库实测） |
| 真机矩阵 | 用户真机（由用户决定，本团不要求） | §8.2 |

- 金样本变化：笔记/习惯无 JS 权威 → 自建金样本（streak、投影、命令层校验）；既有 Node 58 测试与 L1 金样本不动。

### 8.2 必须真机的 AC（模拟器不可证或 OEM 差异）

| AC 组 | 真机原因 |
| --- | --- |
| PRO-AC-24/61（声音观察）、PRO-AC-62（摘要不额外响铃） | 真实系统渠道/静音/DND 叠加、OEM 通知实现差异 |
| PRO-AC-35（exact 授权链）+ AUX-AC-13 | Android 14+ 默认拒 exact 的真机授权路径；OEM 电池/自启动限制（可行性 §4.6） |
| PRO-AC-30/50（强停/重启/Doze 恢复） | stopped state、boot 后解锁时序、OEM 杀进程策略 |
| WDG-AC-01/10/12（launcher 行为、刷新表现、深色） | 不同 launcher 的 RemoteViews 渲染与周期差异 |
| CHAT-AC-39/TOOL-AC-32（真实模型分支） | 真实 LLM 调用序列（构造测试只能登记组件层证据，需求稿 §5.9） |
| OEM 强制浅色（AD-013 遗留矩阵项） | 既有真机矩阵延续 |

- 模拟器可做但登记条件的：PRO-AC-27/58/60（深链/离线完成/分组——模拟器先验，OEM 通知差异归真机）。

### 8.3 待实测专项（§16.0 系统层前置登记）

- DST 双库一致性：Dart timezone 0.11.2 vs 设备 java.time，纽约 2027 春秋样本往返比对（可行性 §7.3 未核项）。
- 消费账失败窗口：受阻不认领口径在权限恢复后的行为实测（§3.5）。
- 自建桥在 Doze/强停下的实际触发表现；headless 回调 receiver 时效（§9 Q4）。

---

## 9. 风险与开放问题清单

| # | 类型 | 内容 | 建议归属 |
| --- | --- | --- | --- |
| Q1 | 开放·主理人确认 | 跨 isolate 互斥增强：本设计推荐「重读权威 + journal + 幂等键」收敛已知窗口；是否再加文件锁强互斥（改动 FileRawStore/队列层，收益=消除最后写者胜窗口，成本=新增锁协议与死锁面） | 主理人裁定后 S1 实装 |
| Q2 | 开放·主理人知悉 | 存量 todo 迁移后默认**无提醒**（本设计保守口径：迁移不赋予新资格，用户逐条编辑时按编辑资格处理）。若主理人希望「迁移后按全局默认对仍有未来截止的任务建立提醒」，需改 §2.2 迁移规则并补对应验收 | 主理人知悉/推翻 |
| Q3 | 开放·实现期定 | `notesDerived` 历史裁剪形态：占位说明替换（保留轮次结构）vs 整条移除（历史变短）。推荐占位替换（对话结构可读），实现期按 UI 走查定 | 架构席复核 |
| Q4 | 风险·实现期验证 | 自建桥 headless 回调的 receiver 时效：onReceive 约 10 秒边界（可行性 [W04] 同款约束）内完成「自举存储+过门+show」；超时场景（冷存储+大库）需实测，兜底=receiver 只做最小认领标记、重活交给 workmanager 短任务 | S4 验证门 |
| Q5 | 风险·已知 | 组摘要在部分 OEM 的折叠/声音行为差异（PRO-AC-62 真机矩阵覆盖）；不预先编码 OEM 特判 | S8 真机矩阵 |
| Q6 | 候选·未逐项批准 | AUX-AC-19（总开关默认开）、AUX-AC-21（模块清空行）、NOTE-AC-14/16/17、HABIT-AC-09~14、WDG-AC-03 共 12 条专业候选——实现按候选口径落码，验收分层登记；整版确认（AD-027）不等于逐项复核 | QA 分层验收 |
| Q7 | 范围·设计席 | widget 尺寸档位、确认卡两钮排布细节、零月画法、精简卡样式、笔记/习惯强调色令牌——设计席交付，工程消费设计令牌 | 设计席 |
| Q8 | 开放·实现期定 | 投影存储载体：SharedPreferences vs 应用私有文件（推荐私有文件：与投影单文件原子写一致，避免跨进程 SharedPreferences 一致性问题） | S6 实现期复核 |
| Q9 | 风险·实现期复核 | 插件 boot receiver 与自建 BootReceiver 并存：插件只重排它缓存里的 expiry 排程（todo 不进插件缓存）→ 理论无冲突；S4 联调时验证插件 reschedule 不触碰 todo 的 alarm id | S4 验证门 |
| Q10 | 风险·已接受 | 「最多一次 ≠ 必达」：Doze/OEM/分钟槽拖过均可能漏发，属 AD-018/026 已接受边界；工程只保证诚实状态与可观测，不加续催 | 不追踪（业务已定） |

---

## 变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-26-1 | 2026-11-26 | 首版：范围与排除；数据模型（独立键新域 / todo v2 / 14 键备份 / 权威命令层）；提醒调度引擎（自建 alarm 桥选型论证、发布门八关与消费补偿序、完成事务、DST 状态机）；通知面（三渠道分条分组、直完 payload、权限降级）；widget（RemoteViews 路线、投影 schema、刷新预算）；笔记出网隐私门（双层防线五隔离点）；S1~S8 工程切片；134 AC 分层验收映射与真机清单；风险与开放问题 10 项 |
