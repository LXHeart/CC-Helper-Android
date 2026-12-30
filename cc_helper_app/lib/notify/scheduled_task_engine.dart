// ============================================================================
// notify/scheduled_task_engine.dart —— P1-C 定时任务的**执行引擎**（PA-2B 步骤 5）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 5（:107）、§4 测试行 5 / 5-挂接（:131 / :137）、
//     §5 行为纪律 #3 / #4 / #5（:153-155）、§1 不做项 2 / 3（不建执行记录表、
//     不做常驻后台与云端到点执行——关机 / 强停后到点不执行是系统边界）；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §2 :540-545（独立任务中心、执行全走本地规则、复用提醒管线不另起）、
//     §3.1 :551-564（字段表 / `actionKind` 三动作 / `lastRunAt` 三字段）、
//     §3.2 :566-575（触发规则五档）、§3.4 :590-595（执行结果 / 失败不重试）、
//     §3.5 :598-604（暂停与错过，步骤 6 承接）、§6 :624-629（验收）、
//     §7 :612 / :635-639（衔接点）；总则 :10-52（不说谎 / 分层 / 歧义阶梯）。
//
// 【职责】只做「到点 → 执行 → 写结果」这一件事，四件事各有唯一出处：
//   · 「什么时候到点」= 纯函数 `nextScheduledRun`（步骤 2 的读侧投影）；
//   · 「到点提醒的计划点 / 有效窗」= `planTodoReminder`（reminder_planner 的
//     确定性计算层）——本文件只做**输入适配**（[scheduledTaskReminderSpec]），
//     不另算第二套数字；
//   · 「这一次该不该发」= 发布门纯函数 `evaluatePublishGate`（八关同一口径，
//     @see publish_gate.dart 头注释）；
//   · 「怎么发」= 既有通知通道 `NotifyGateway`（不另起管线）；
//   · 读写只经 `ScheduledTaskStore`（独立键；写唯一入口 `mutate`）。
//
// 【三触发源形态：扫描驱动、无常驻后台】
//   `notify/reminder_scheduler.dart` 头注释钉死三触发源：① 进入前台扫描、
//   ② 每日定时点、③ workmanager 周扫（周期）兜底。本引擎**没有**自己的调度器
//   ——它只是「一次到期检查」的可调用体，由两个挂接点调：
//     · ① 前台：`ChatController.onAppResumed()` 在 `runReminderScan()` 之后
//       （`chat/chat_controller.dart`，冷启动首帧与回前台都走得到）；
//     · ②③ 后台：`runHeadlessScan()` 末尾的 [runScheduledTaskDueSegment]
//       （`notify/background_scan.dart`，复用已自举的 session 与已读到的
//       `settingsPrefs`，不二次 bootstrap）。
//   因此**「到点」=「到点后的第一次扫描」**：精度 = 扫描间隔（前台 = 打开 /
//   回前台即时；后台 = 每日一次 + 每 6 小时兜底），不承诺准点、不排精确闹钟；
//   应用一直停在前台时没有专门触发，只能等兜底扫描或下一次回前台。
//   用户可见文案必须如实写这两句（PA-2B 评审 C5；唯一出处见
//   [kScheduledTaskBoundaryNote] / [kScheduledTaskTimingNote]）：系统边界
//   「关机 / 强停后到点不执行」+ 执行时机「不保证准点」。
//
// 【一次扫描做什么】
//   读任务表 → 对每条任务：支持性 / 缺口 / 状态 → 「最近一个已到点的执行点」
//   → 补发窗口 → planner 计划 → 通知权限 → 发布门裁决 → （认领 → 动作 → 发布
//   → 写结果）。**同一执行点最多执行一次**：认领在前（写 `lastRunAt` + 失败态
//   的占位结果），发布在后的补偿序与待办提醒同口径；认领没落盘就**不发布**
//   （否则同一执行点会重投）。
//
// 【动作（`actionKind` 三档，设计 §3.1 :557 / §9-C5）】
//   · `remind`：发一条提醒（标题 / 正文取 `action.title` / `action.body`；
//     标题缺省用任务标题——空标题通知会被系统丢弃，不空发）；
//   · `create_todo`：到点自动建一条待办（到期日默认**执行当天**；`action.dueDate`
//     给了真实日期就用它；`action.dueInDays` 是相对天数，按**每次执行当天**解析
//     ——循环任务说「明天」不会随时间推移变成过去的日期，评审 C8），建后发
//     「已自动建待办：标题」告知；
//   · `create_schedule`：到点自动建一条日程（开始日 = 当天；起止时刻 / 地点
//     由 `action` 定义），建后发「已自动建日程：标题」告知。
//   集外 `actionKind` 读侧已标「不支持」（模型 `isActionSupported`）→ **不执行**。
//   「已建好、只差告知提醒没发出去」记 `failed` + 写明的原文（评审 C7：原文
//   告诉用户东西已建、再手动执行会再建一条）。
//
// 【结果与失败】
//   · 成功：`lastRunAt` = 本次执行点、`lastResult = success`、`lastError = null`；
//   · 失败：`lastRunAt` = 本次执行点、`lastResult = failed`、`lastError` = 原因
//     原文（发布失败 / 命令层原因码 / 认领后中断）；
//   · **失败不自动重试**（设计 §3.4 :595）：认领已把 `lastRunAt` 推到该执行点，
//     下一次扫描不会重来；用户可手动执行一次重试（步骤 7 的 `scheduled_task.run`）。
//   · 发布门裁决为受阻（通知权限被拒）/ 免打扰时**不认领**：
//     下一次扫描再试（受阻不认领、保留提醒资格，与待办提醒同口径）；随后
//     超出补发窗口的，不补发，但把「那一次没执行」写进任务行（评审 C6）。
//
// 【时点口径（本步对设计留白的实现决定，均写进交接说明）】
//   · **补发窗口 = 执行点本地日与扫描当日相差 ≤ 1 天**（[kScheduledTaskCatchUpDays]）：
//     当天到点的在下一次扫描发；跨午夜（如 23:00 的任务落免打扰窗）可在次日
//     扫描补发一次；更早的执行点不再补发（设计 :619），也不计数（设计只对
//     **暂停期间**定义 `missedCount`，见步骤 6）——但**在任务行留痕**：
//     `lastResult = failed` + 原因原文（评审 C6：未送达不能无痕消失，见
//     [scheduledTaskCatchUpExpiredError]）。
//   · **多次错过只补最近一个执行点**：一次扫描最多发一条，不刷屏；更早的点不补。
//   · **一次性任务按它自己的那一个执行点收口**（评审 C2 / C3）：`repeat = none`
//     的唯一执行点 = 创建日本身的触发时刻（`scheduledTaskOncePointMs`）；已消费
//     水位不早于这个点 = 执行过，不再到点。**不按**「有没有任意一次 `lastRunAt`」
//     判：手动执行也写 `lastRunAt`，到点前手动执行过的一次性任务到点仍会执行
//     （「手动执行不改变 `nextRunAt`」，设计 §3.3 :584）。
//   · **已消费水位与「最近更新时刻」是两个字段**（评审 C4）：水位 =
//     `ScheduledTaskRecord.consumedThroughMs`（见 [_consumedThrough]），
//     `updatedAt` 只是 revision。编辑标题 / 暂停都不抬水位，所以到点后还没被
//     扫描处理的那一次不会因为用户编辑 / 暂停而消失：编辑后下一次扫描照常
//     执行；暂停则把暂停时刻之前未处理的到期点如实记成错过（[pauseTask]）。
//   · **手动执行抬水位到「现在」**（`max(原水位, now)`，不回退）：循环任务当天
//     那个执行点视为已消费（同一天不重复提醒）；一次性任务到点前手动执行时
//     水位仍早于它的执行点，到点那一次照常执行。`nextRunAt` 仍是「严格晚于
//     now 的下一个执行点」的读侧投影，不因手动执行而变。
//   · **规划期免打扰关闭**（[ScheduledTaskEngine._plannerSettings]）：planner 的
//     `deferred` 是「计划点落窗 → 顺延到顺延目标」，待办链靠顺延 alarm 再触发；
//     定时任务没有 alarm（扫描是唯一触发源）、计划点不会移动 → 免打扰的**唯一**
//     判定放在发布门第 6 关（`isWithinDndAt(now)`，触发时判 `now`）。
//   · **待办提醒总开关不作用于定时任务**：`reminderSwitchOn` 恒 true（那是
//     「待办到期提醒」的应用内开关，AD-030；定时任务是独立功能，不在其开关下）。
//   · **`evaluatePublishGate` 的义务字段**：定时任务没有「完成 / 载荷版本 /
//     提醒账」概念——`exists` 恒 true（刚重读）、`done` 恒 false、`revisionCurrent`
//     由认领回调按 `updatedAt` 复核、`payloadGeneration == ledgerGeneration`
//     （同一常量 0）、`ledgerState = consumed` 仅当 `lastRunAt == 计划点`。
//
// 【暂停 / 恢复与错过（PA-2B 步骤 6；设计 §3.3 :583、§3.5 :598-604）】
//   · 暂停期间**到点不执行、不发提醒、不建待办/日程**；只记错过。
//   · **错过回算**（用户 2026-12-11 拍板「回到前台时补算」）：每次到期检查
//     对暂停任务做一次**全量重算**——按触发规则展开「暂停区间」内的执行点，
//     点数即 `missedCount`，`lastResult = missed`、**不改 `lastRunAt`**。
//     重算是幂等的（同一个 now 跑两次仍得同一个数），不是逐次累加。
//     前台触发源①与后台段②③共用 [runDueTasks] → 两处都会刷新计数（前台是
//     拍板口径，后台只是同一条扫描链上的顺带刷新）。
//   · **暂停区间的起点 = 已消费水位**（评审 C4 之后的口径）：设计 §3.1 的字段表
//     没有「暂停时刻 / 水位」字段，本引擎用记录自己的 `consumedThrough`
//     （`ScheduledTaskRecord.consumedThroughMs`，见 [_consumedThrough]）当起点：
//     ① 暂停**不抬水位**（`updatedAt` = 暂停时刻只是 revision）——暂停时刻之前
//     到点却还没被处理的那几次（到点时没扫描 / 免打扰 / 权限受阻）从此不会再
//     执行，[pauseTask] 立刻把它们记成错过，不让它们无痕消失；② 暂停期间的
//     重算**不抬水位**（区间起点不动，点才能被完整回算、幂等）；③ 恢复时把水位
//     抬到恢复这一刻 → **恢复后从下一周期继续、不会把暂停期间的点自动补跑**。
//     暂停期间别的写路径（编辑）只改 `updatedAt` / 不动水位 → 未回算的点不丢。
//   · **恢复补跑询问按入口分载体**（工单步骤 6）：
//       - 对话内 `scheduled_task.resume`（步骤 7 的工具有两个阶段）：
//         [resumeTask] 先恢复（`status = active`）、有错过时返回
//         [scheduledTaskChangeCatchUpPending] + 确认单 id，工具据此回确认卡
//         （`agent/confirmations.dart`）；用户点确认后工具带
//         `ctx.confirmationId` 调 [confirmResumeCatchUp]——凭证只认确认卡事件
//         携带的 confirmationId，普通消息 / 工具参数不参与匹配。
//       - 中心页直点「恢复」：由界面确认弹窗收集「补跑 / 不补跑」后调
//         [resumeTask]（`catchUp: true` / `false`），无对话轮承载确认单。
//     「确认则按原动作补跑一次、不确认只保留计数，恢复后都从下一周期继续」
//     是两条路径的共同语义；取消确认卡不撤销恢复（任务已恢复、计数保留）。
//   · 今日页只读汇总发布失败与超窗记录。暂停期间的错过仅在任务行展示。
//
// 【分层】notify 层：只经 RawStore 派生出的 Store 碰存储（本文件不碰 RawStore）、
//   不碰 UI、不发通知插件（只经 `NotifyGateway` 抽象）。触发器 / 提醒管线 /
//   通知通道全部复用既有实现。
// ============================================================================

import '../agent/commands/command_outcome.dart' show CommandOutcome;
import '../agent/commands/schedule_commands.dart' show ScheduleCommands;
import '../agent/commands/todo_commands.dart' show TodoCommands;
import '../agent/persisted_data.dart' show StorageSession;
import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/scheduled_task/next_scheduled_run.dart';
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../core_logic/todo/todo.dart' show todoAddDaysIso, todoIsRealDate;
import '../settings/notification_permission.dart'
    show NotificationPermissionState;
import '../settings/settings_store.dart' show SettingsPrefs;
import '../storage/scheduled_task_store.dart';
import '../storage/storage_service.dart' show kScheduledTaskErrorClaimPending;
import 'missed_reminders.dart';
import 'notify_gateway.dart' show NotifyGateway;
import 'publish_gate.dart' show GateFacts, evaluatePublishGate;
import 'reminder_planner.dart';
import 'reminder_zone_tz.dart' show buildDeviceReminderZone;
import 'reminder_scheduler.dart' show AlertBucket, AlertPayload;
import 'todo_alarm_bridge.dart' show buildTodoReminderSettings;

export '../storage/storage_service.dart' show kScheduledTaskErrorClaimPending;

// ---------------------------------------------------------------------------
// 一、常量（裁决闭集 / 原因码 / 文案）
// ---------------------------------------------------------------------------

/// 定时任务提醒在既有通知通道里借用的档位（只用来算稳定的通知 id；定时任务
/// 没有档位概念，固定取「今天」档——照 PA-2A `kDailyRitualPushBucket` 先例）。
const AlertBucket kScheduledTaskPushBucket = AlertBucket.zero;

/// 一次到期检查里单条任务的裁决闭集（报告 / 测试断言的稳定字符串）。
const List<String> kScheduledTaskRunVerdicts = <String>[
  scheduledTaskRunExecuted,
  scheduledTaskRunFailed,
  scheduledTaskRunSkipped,
  scheduledTaskRunSuspended,
  scheduledTaskRunDeferred,
  scheduledTaskRunBlockedPermission,
  scheduledTaskRunAlreadyConsumed,
  scheduledTaskRunClaimFailed,
];

/// 裁决：已执行（动作 + 发布都成功，结果已写盘）。
const String scheduledTaskRunExecuted = 'executed';

/// 裁决：已认领但执行失败（`lastResult = failed`，原因在 `lastError`）。
const String scheduledTaskRunFailed = 'failed';

/// 裁决：本次不执行（未到期 / 已暂停 / 不支持 / 缺口 / 超出补发窗口）。
const String scheduledTaskRunSkipped = 'skipped';

/// 裁决：计划挂起（该执行点墙钟在该时区不存在等，planner `timeNeedsConfirmation`）。
const String scheduledTaskRunSuspended = 'suspended';

/// 裁决：落免打扰窗 → 本次不发、不认领，下一次扫描再试。
const String scheduledTaskRunDeferred = 'deferred';

/// 裁决：通知权限受阻 → 不认领、保留提醒资格（下一次扫描再试）。
const String scheduledTaskRunBlockedPermission = 'blockedPermission';

/// 裁决：同一执行点已认领（竞态双触发被挡下，不重投）。
const String scheduledTaskRunAlreadyConsumed = 'alreadyConsumed';

/// 裁决：认领写盘失败 → 如实中止、**不发布**（否则会重投）。
const String scheduledTaskRunClaimFailed = 'claimFailed';

/// 跳过原因：还没到点。
const String scheduledTaskSkipNotDue = 'notDue';

/// 跳过原因：任务已暂停（暂停期间的错过计数归步骤 6）。
const String scheduledTaskSkipPaused = 'paused';

/// 跳过原因：一次性任务（`repeat = none`）**已经执行过**。
///
/// ⚠️ 步骤 2 的函数对一次档「每次调用只认今天」→ 跨日后会按新的「今天」重新
/// 投影出执行点。本引擎据此收口：已消费水位不早于它自己的那一个执行点
/// （`scheduledTaskOncePointMs`，创建日的触发时刻）即不再到点——不按「有没有
/// 任意一次 `lastRunAt`」判（到点前手动执行过的一次性任务到点仍执行，评审 C3）。
const String scheduledTaskSkipAlreadyRun = 'alreadyRun';

/// 跳过原因：`actionKind` 不在第一期三动作闭集内（读侧标「不支持」）。
const String scheduledTaskSkipUnsupportedAction = 'unsupportedActionKind';

/// 跳过原因：最近一个执行点已超出补发窗口（系统边界，不补发）。
///
/// 评审 C6：这时把「那一次没执行」写进任务行（[scheduledTaskCatchUpExpiredError]），
/// 不让未送达无痕消失。
const String scheduledTaskSkipCatchUpExpired = 'catchUpExpired';

/// 跳过原因：计划读不出来（planner 判 `none`，如扫描当日不是真实日期）。
const String scheduledTaskSkipPlanUnavailable = 'planUnavailable';

/// 跳过原因：认领前发现任务在本次读取之后被改过（重算过的计划作废）。
const String scheduledTaskSkipRevisionChanged = 'revisionChanged';

/// 跳过原因：记录已不在（读后删除）。
const String scheduledTaskSkipNotFound = 'notFound';

/// 跳过原因：目标墙钟在该时区不存在（planner `gap`）。
const String scheduledTaskSkipWallClockGap = 'gap';

/// 跳过原因：执行结果没能写回（`lastResult` 仍是认领时写的占位失败态）。
const String scheduledTaskReasonResultWriteFailed = 'resultWriteFailed';

// ── 暂停 / 恢复（步骤 6）的裁决闭集 ──────────────────────────────────────

/// 暂停 / 恢复请求的裁决闭集（报告 / 测试断言的稳定字符串）。
const List<String> kScheduledTaskStatusVerdicts = <String>[
  scheduledTaskChangePaused,
  scheduledTaskChangeAlreadyPaused,
  scheduledTaskChangeResumed,
  scheduledTaskChangeAlreadyActive,
  scheduledTaskChangeCatchUpPending,
  scheduledTaskChangeCatchUpDone,
  scheduledTaskChangeCatchUpFailed,
  scheduledTaskChangeCatchUpAlreadyDone,
  scheduledTaskChangeCredentialRejected,
  scheduledTaskChangeNotFound,
  scheduledTaskChangeReadFailed,
  scheduledTaskChangeSaveFailed,
];

/// 裁决：已暂停（本次把 `status` 改成 `paused`；暂停时刻之前还没处理的到期点
/// 立刻按「暂停期间错过」结清，`missedCount` = 结清后的次数）。
const String scheduledTaskChangePaused = 'paused';

/// 裁决：本来就是暂停（不重置计数）。
const String scheduledTaskChangeAlreadyPaused = 'alreadyPaused';

/// 裁决：已恢复、没有待问的补跑（没有错过 / 补跑算不出来）。
const String scheduledTaskChangeResumed = 'resumed';

/// 裁决：本来就是生效中（不重复询问补跑）。
const String scheduledTaskChangeAlreadyActive = 'alreadyActive';

/// 裁决：已恢复，**等待确认卡回答是否补跑**（`confirmationId` 非空）。
const String scheduledTaskChangeCatchUpPending = 'catchUpPending';

/// 裁决：已恢复并补跑成功（`run` 为那次补跑的裁决）。
const String scheduledTaskChangeCatchUpDone = 'catchUpDone';

/// 裁决：已恢复并尝试补跑但失败（`reason` = 原因原文 / 原因码）。
const String scheduledTaskChangeCatchUpFailed = 'catchUpFailed';

/// 裁决：这次要补跑的执行点已经执行过（不重投）。
const String scheduledTaskChangeCatchUpAlreadyDone = 'catchUpAlreadyDone';

/// 裁决：确认凭证不成立（伪造 / 过期 / 不是这张确认卡签发的）。
const String scheduledTaskChangeCredentialRejected = 'credentialRejected';

/// 裁决：任务不在。
const String scheduledTaskChangeNotFound = 'notFound';

/// 裁决：任务表读不出来（不伪装成「没有任务」）。
const String scheduledTaskChangeReadFailed = 'readFailed';

/// 裁决：写盘失败 / 读后被改（下一次再试）。
const String scheduledTaskChangeSaveFailed = 'saveFailed';

/// 恢复补跑确认单 id 的前缀（= 步骤 7 的工具 id）。
const String kScheduledTaskResumeConfirmationPrefix = 'scheduled_task.resume';

/// 恢复补跑确认单 id：
/// `scheduled_task.resume:<taskId>:<执行点毫秒>:<错过次数>:<恢复时的 updatedAt>`。
///
/// 凭证由 [ScheduledTaskEngine.resumeTask] 签发、只经确认卡事件回到
/// [ScheduledTaskEngine.confirmResumeCatchUp]；引擎按任务现状复核（任务 id、
/// 错过次数、**恢复那一版的 `updatedAt`**、执行点合法性、是否已执行过），
/// 普通消息与工具参数不参与匹配（`agent/confirmations.dart` 头注释口径）。
/// 带上恢复版本后，同一任务「暂停→恢复→再暂停→再恢复」不会让旧卡串到新窗口。
String scheduledTaskResumeConfirmationId({
  required String taskId,
  required int catchUpPointMs,
  required int missedCount,
  required int resumeRevisionMs,
}) =>
    '$kScheduledTaskResumeConfirmationPrefix:$taskId:'
    '$catchUpPointMs:$missedCount:$resumeRevisionMs';

/// 补跑确认的裁决原因：凭证格式 / 归属不对。
const String scheduledTaskReasonCredentialInvalid = 'confirmationInvalid';

/// 补跑确认的裁决原因：错过次数已变（这张卡不是当前暂停窗口的）。
const String scheduledTaskReasonCredentialStale = 'confirmationStale';

/// 发布失败（通知没发出去）的原因原文。
const String kScheduledTaskErrorPublishFailed = '提醒发布失败（通知未发出）';

/// 自动建待办失败的原因前缀（后面接命令层的稳定原因码）。
const String kScheduledTaskErrorCreateTodoFailed = '自动建待办失败';

/// 自动建日程失败的原因前缀。
const String kScheduledTaskErrorCreateScheduleFailed = '自动建日程失败';

/// 已建好、只差告知提醒没发出去的原因原文（评审 C7）。
///
/// 记 `lastResult = failed`（这一次没完整做完），但原文写明两件事实：东西
/// **已经建好**（不回滚）、再手动执行会**再建一条**——用户点「手动执行」前
/// 看得到后果。
const String kScheduledTaskErrorNoticeFailed = '已自动建好，但告知提醒没发出去。再手动执行会再建一条';

/// 动作缺标题（`action.title` 缺失 / 空白）。
const String kScheduledTaskErrorActionTitleMissing = '动作缺标题';

/// 命令层未接线（服务包没接待办 / 日程命令层 → 如实失败，不假装建了）。
const String kScheduledTaskErrorCommandsMissing = '命令层未接线';

/// 执行过程中抛了异常（不把异常文本写进库，避免把内部细节落盘）。
const String kScheduledTaskErrorUnexpected = '执行异常';

/// 集外动作类型（正常被 `isActionSupported` 拦下，此处只作兜底）。
const String kScheduledTaskErrorActionUnsupported = '动作类型不支持';

/// 告知提醒的标题前缀（设计 §3.1 :557「已自动建待办 / 日程：标题」）。
const String kScheduledTaskTodoCreatedPrefix = '已自动建待办';

/// 告知提醒的标题前缀（日程）。
const String kScheduledTaskScheduleCreatedPrefix = '已自动建日程';

/// 补发窗口（自然日）：执行点所在本地日与扫描当日相差不超过该值（含当天）。
///
/// 见文件头「时点口径」：当天 + 次日（跨午夜免打扰顺延）可补发，更早不补。
const int kScheduledTaskCatchUpDays = 1;

/// `create_todo` 的相对到期天数上限（`action.dueInDays`：今天 0 / 明天 1 /
/// 后天 2 / 大后天 3；评审 C8）。
///
/// 相对天数在**每次执行当天**解析（`_createTodo`），循环任务说「明天」不会
/// 随时间推移变成过去的日期；集外值读侧忽略、按「到期日 = 执行当天」建。
const int kScheduledTaskDueInDaysMax = 3;

// ── 用户可见的两句披露（PA-2B 评审 C5；任务行 / 确认卡 / 手动执行卡 /
//    中心页页脚 / 设置行共用，不各写各的）─────────────────────────────────

/// 系统边界句：关机 / 强停后到点不执行。
///
/// ⚠️ 后台扫描仍会执行，所以**不写**「应用没运行时到点不会执行」（与事实相反）。
const String kScheduledTaskBoundaryNote = '定时任务只在本机执行：关机 / 强停后到点不执行（没有云端调度）。';

/// 执行时机披露（不承诺准点）。
///
/// 数字与 `notify/background_scan.dart` 的 `kDailyScanHour` / `kDailyScanMinute`
/// （每日定时点）/ `kFallbackScanHours`（周期兜底）及本文件的
/// [kScheduledTaskCatchUpDays] 对应，由 `test/notify/scheduled_task_engine_test.dart`
/// 按常量拼出的片段钉住（改了扫描时刻 / 窗口而没改这句话 → 测试红）。
const String kScheduledTaskTimingNote =
    '到点后不保证准点：要等下一次打开应用或后台扫描（每天 08:05 一次，另有约每 6 '
    '小时一次的兜底，系统可能延后）才执行；错过的那一次只在 1 天内补发。';

/// 执行时机披露的短句（挂在任务行「下次执行」行尾 / 确认卡）。
const String kScheduledTaskTimingShort = '（到点后等下一次打开应用或后台扫描才执行，不保证准点）';

const _scheduledTaskExpiredPrefix = '到点的那一次没执行（';

/// 超出补发窗口、那一次没执行 → 写进任务行的原因原文（评审 C6）。
String scheduledTaskCatchUpExpiredError({
  required String executionDateKey,
  required String time,
}) =>
    '$_scheduledTaskExpiredPrefix$executionDateKey $time）：已超过 '
    '$kScheduledTaskCatchUpDays 天补发窗口，不补发；需要的话请手动执行一次';

/// 按任务最后一次结果汇总。仅展示近七天，保留定时任务自己的补发窗口。
List<MissedReminder> missedScheduledReminders(
  List<ScheduledTaskRecord> tasks,
  int nowMs,
) {
  final result = <MissedReminder>[];
  for (final task in tasks) {
    if (task.lastResult != scheduledTaskResultFailed) continue;
    final expired =
        task.lastError?.startsWith(_scheduledTaskExpiredPrefix) == true;
    if (!expired &&
        task.lastError != kScheduledTaskErrorPublishFailed &&
        task.lastError != kScheduledTaskErrorNoticeFailed) {
      continue;
    }
    final point = expired ? task.consumedThrough : task.lastRunAt;
    if (point == null ||
        point > nowMs ||
        nowMs - point >
            const Duration(days: kMissedReminderWindowDays).inMilliseconds) {
      continue;
    }
    result.add(
      MissedReminder(
        todoId: task.id,
        isScheduled: true,
        title: task.title,
        revision: point,
        missedAtEpochMs: point,
        reason: expired ? MissedReason.outOfWindow : MissedReason.publishFailed,
        dueLabel: DateTime.fromMillisecondsSinceEpoch(point)
            .toString()
            .substring(0, 16),
      ),
    );
  }
  return result;
}

/// 一次到期检查对单条任务最多向后推进多少个执行点（防御上限）。
///
/// 正常规则用不到（水位最多落后几天）；只在「长期未运行 + 日推进」这类
/// 异常样本上触底 —— 触底时**返回已找到的最后一个执行点**（单调前进），
/// 不谎称「没有到点」。
const int kScheduledTaskMaxCatchUpPoints = 400;

// ---------------------------------------------------------------------------
// 二、公共小件（载荷映射 / 文案 / 计划输入适配 / 门事实）
// ---------------------------------------------------------------------------

/// 通知载荷里 `AlertPayload.itemId` 位置放什么（加前缀防与物品 id 撞车）。
///
/// ⚠️ 点击落点链按 `itemId` 找物品，找不到会降级「定位最新」
///   （`chat_controller.dart` 的 `handleNotificationPayload`）——定时任务没有
///   物品详情页，降级即预期行为（提醒契约：点击 → 打开应用，不可用时定位最新）。
String scheduledTaskAlertItemId(String taskId) => 'scheduled-task:$taskId';

/// 动作里的标题（`action.title`，去首尾空白；缺失 / 空白 → null）。
String? scheduledTaskActionTitleOf(ScheduledTaskRecord task) {
  final raw = task.action['title'];
  if (raw is! String) return null;
  final text = raw.trim();
  return text.isEmpty ? null : text;
}

/// `remind` 动作的通知标题与正文。
///
/// 标题 = `action.title`，缺省用**任务标题**（任务标题就是「提醒我交物业费」
/// 这句话；空标题通知会被系统丢弃 → 不空发）。正文 = `action.body`（≤200 字
/// 由命令层校验，读侧原样用）。
({String title, String body}) scheduledTaskReminderCopy(
  ScheduledTaskRecord task,
) {
  if (task.id.startsWith('follow-')) return (title: 'CC', body: '有一件你让我跟进的事');
  final title = scheduledTaskActionTitleOf(task) ?? task.title;
  final rawBody = task.action['body'];
  final body = rawBody is String ? rawBody.trim() : '';
  return (title: title, body: body);
}

/// 定时任务 → 待办提醒计算层（`planTodoReminder`）的**输入适配**。
///
/// 形状：
///   · `dueDate` = **扫描当日**（仅日期 → planner 的隐含截止 = 当日 23:59）；
///   · `reminder.mode = 'custom'`、`customDateKey` = 执行点本地日、
///     `customTime` = 触发时刻 → 计划点 [ReminderPlan.basePointEpoch] **就是**
///     执行点（与 `nextScheduledRun` 同源）；
///   · `occurrence: 1` = DST overlap 取先发生的那一次（与步骤 2 的
///     `ReminderZoneTaskZone.resolveEpoch` 取 `candidates.first` 同口径）。
///
/// 由此 `ReminderPlan.isPublishableAt(now)` = `now < 扫描当日 23:59`（补发窗到
/// 当日日末），与文件头「补发窗口」互补：窗口决定**要不要补**，planner 决定
/// **计划点在哪、窗开到何时**（过点仍可在当日发，与待办链的补发口径一致）。
ReminderTaskSpec scheduledTaskReminderSpec({
  required ScheduledTaskRecord task,
  required String executionDateKey,
  required String scanDateKey,
}) {
  return ReminderTaskSpec(
    dueDate: scanDateKey,
    reminder: ReminderConfigSpec(
      mode: 'custom',
      customDateKey: executionDateKey,
      customTime: task.trigger.time,
    ),
    occurrence: 1,
  );
}

/// 把一条定时任务折成发布门的**显式事实**（八关同一份 `evaluatePublishGate`）。
///
/// 义务字段的取值理由见文件头「`evaluatePublishGate` 的义务字段」。
/// `ledgerState = consumed` 是**防重投的判据**：`lastRunAt` 已等于本计划点
/// → 该执行点认领过 → 门 7 直接 drop(`alreadyConsumed`)。
GateFacts scheduledTaskGateFacts({
  required ScheduledTaskRecord task,
  required ReminderPlan plan,
  required int nowMs,
  required bool notificationAllowed,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
}) {
  final point = plan.basePointEpoch;
  return GateFacts(
    exists: true,
    done: false,
    reminderConfigured: true,
    revisionCurrent: true,
    plan: plan,
    nowMs: nowMs,
    notificationAllowed: notificationAllowed,
    ledgerState: point != null && task.lastRunAt == point ? 'consumed' : null,
    payloadGeneration: 0,
    ledgerGeneration: 0,
    settings: settings,
    zone: zone,
    // 待办提醒总开关不作用于定时任务（见文件头）。
    reminderSwitchOn: true,
  );
}

/// `ReminderZone` → 步骤 2 [ScheduledTaskZone] 的转接（墙钟 ↔ 瞬间仍只有
/// `reminder_planner` 的 zone 一个出口）。
///
/// · 合法墙钟 → 瞬间；
/// · DST overlap（两次出现）→ 取**先发生**的那一次（`candidates.first`）；
/// · DST gap（该墙钟不存在）/ 输入非法 → null（调用方按「该日无执行点」跳过）。
class ReminderZoneTaskZone extends ScheduledTaskZone {
  /// 构造转接。
  const ReminderZoneTaskZone(this.zone);

  /// 被转接的提醒时区（唯一换算出口）。
  final ReminderZone zone;

  @override
  String localDateKey(int epochMs) {
    try {
      return zone.decompose(epochMs).dateKey;
    } on Object {
      return '';
    }
  }

  @override
  int? resolveEpoch(String dateKey, String time) {
    final resolved = zone.resolve(dateKey, time);
    if (resolved is ReminderWallClockValid) return resolved.epochMs;
    if (resolved is ReminderWallClockAmbiguous) {
      return resolved.candidates.isEmpty
          ? null
          : resolved.candidates.first.epochMs;
    }
    return null; // gap
  }
}

// ---------------------------------------------------------------------------
// 三、到点判断（纯函数）
// ---------------------------------------------------------------------------

/// 「最近一个已到点的执行点」的判定结果。
///
/// 两种形态互斥：到点（[pointMs] 非空、[reasonCode] 为 null）与不到点
/// （[pointMs] 为 null、[reasonCode] 说明原因）。**没有 0 值兜底**。
class ScheduledTaskDuePoint {
  /// 到点：最近一个 `<= nowMs` 的执行点。
  const ScheduledTaskDuePoint.due({
    required this.pointMs,
    required this.dateKey,
  }) : reasonCode = null;

  /// 不到点（[reasonCode] = `notDue` 或步骤 2 的原因码）。
  const ScheduledTaskDuePoint.none(this.reasonCode)
    : pointMs = null,
      dateKey = null;

  /// 执行点（epoch 毫秒）；不到点 = null。
  final int? pointMs;

  /// 执行点所在本地日（`YYYY-MM-DD`）；不到点 = null。
  final String? dateKey;

  /// 不到点的原因码；到点 = null。
  final String? reasonCode;

  /// 是否到点。
  bool get isDue => pointMs != null;
}

/// 从 [watermarkMs] 往后迭代，返回**最近一个 `<= nowMs` 的执行点**。
///
/// [watermarkMs] = 调用方给的**已消费水位**（引擎传 [_consumedThrough] =
/// `ScheduledTaskRecord.consumedThroughMs`；严格晚于水位才算未消费 —— 与
/// `nextScheduledRun` 的严格 `>` 同口径，恰好落在执行点上也视为已过）。
///
/// 多个执行点同时过期时**取最近的那一个**（一次扫描最多补一条，不刷屏）；
/// 迭代上限 [kScheduledTaskMaxCatchUpPoints]（触底返回已找到的最后一个点，
/// 单调前进、不谎称没有到点）。
ScheduledTaskDuePoint latestScheduledRunAt({
  required ScheduledTaskTrigger trigger,
  required int watermarkMs,
  required int nowMs,
  required ScheduledTaskZone zone,
}) {
  var cursor = watermarkMs;
  int? lastPoint;
  String? lastDate;
  String? notDueReason;
  for (var i = 0; i <= kScheduledTaskMaxCatchUpPoints; i++) {
    final next = nextScheduledRun(trigger: trigger, nowMs: cursor, zone: zone);
    if (!next.isComputable) {
      // 没有更晚的执行点（一次档今天已过 / 缺口 / 无未来）。
      notDueReason = next.reasonCode;
      break;
    }
    final point = next.nextRunAt!;
    if (point > nowMs) break;
    lastPoint = point;
    lastDate = zone.localDateKey(point);
    cursor = point;
  }
  if (lastPoint == null) {
    return ScheduledTaskDuePoint.none(notDueReason ?? scheduledTaskSkipNotDue);
  }
  return ScheduledTaskDuePoint.due(pointMs: lastPoint, dateKey: lastDate!);
}

/// 执行点是否在补发窗口内（执行点本地日与扫描当日相差 ≤
/// [kScheduledTaskCatchUpDays]）。
///
/// ISO `YYYY-MM-DD` 等长 → 字典序即时间序，不另做日期运算。
bool scheduledTaskWithinCatchUp({
  required String executionDateKey,
  required String scanDateKey,
}) {
  if (executionDateKey.compareTo(scanDateKey) > 0) return false;
  final limit = todoAddDaysIso(executionDateKey, kScheduledTaskCatchUpDays);
  return scanDateKey.compareTo(limit) <= 0;
}

// ---------------------------------------------------------------------------
// 四、报告
// ---------------------------------------------------------------------------

/// 单条任务在一次到期检查里的裁决。
class ScheduledTaskDueRun {
  /// 构造裁决。
  const ScheduledTaskDueRun({
    required this.taskId,
    required this.verdict,
    this.reason,
    this.executionPointMs,
    this.executionDateKey,
    this.deferredToMs,
    this.missedCount,
    this.missedCountSaved,
    this.traceSaved,
  });

  /// 任务 id。
  final String taskId;

  /// 裁决（[kScheduledTaskRunVerdicts] 之一）。
  final String verdict;

  /// 原因（原因码 / 原因原文；null = 无）。
  final String? reason;

  /// 本次判到的执行点（epoch 毫秒；未判到 = null）。
  final int? executionPointMs;

  /// 本次判到的执行点本地日（`YYYY-MM-DD`）。
  final String? executionDateKey;

  /// 免打扰顺延目标（裁决 = deferred 时有值）。
  final int? deferredToMs;

  /// 暂停任务的错过次数（步骤 6 回算后盘上的值；非暂停任务 = null）。
  final int? missedCount;

  /// 回算结果是否已写盘（false = 写失败 / 读后被改，`missedCount` 是旧值）。
  final bool? missedCountSaved;

  /// 超出补发窗口的那一次是否已在任务行留痕（原因 = `catchUpExpired` 时有值；
  /// false = 写失败 / 读后被改，下一次扫描再留）。
  final bool? traceSaved;

  /// 是否已执行成功。
  bool get isExecuted => verdict == scheduledTaskRunExecuted;

  /// 是否已认领但执行失败。
  bool get isFailed => verdict == scheduledTaskRunFailed;

  @override
  String toString() =>
      'ScheduledTaskDueRun($taskId, $verdict, reason=$reason, '
      'point=$executionPointMs)';
}

/// 一次到期检查的完整报告（逐条任务的裁决 + 读盘分态）。
class ScheduledTaskDueReport {
  const ScheduledTaskDueReport._({
    required this.state,
    this.reason,
    this.runs = const <ScheduledTaskDueRun>[],
  });

  /// 读盘成功（`runs` 逐条任务）。
  factory ScheduledTaskDueReport.ok(List<ScheduledTaskDueRun> runs) =>
      ScheduledTaskDueReport._(state: 'ok', runs: runs);

  /// 读盘失败（`reason` = `empty` 之外的读态：`corrupted` / `badVersion` /
  /// `ioError`）。**不伪装成「没有任务」**，也不执行任何任务。
  factory ScheduledTaskDueReport.readFailed(String state) =>
      ScheduledTaskDueReport._(state: 'readFailed', reason: state);

  /// 报告态：`ok` / `readFailed`。
  final String state;

  /// 读失败的具体读态；`ok` = null。
  final String? reason;

  /// 逐条任务的裁决（读失败时为空）。
  final List<ScheduledTaskDueRun> runs;

  /// 本次是否读不出来（**不谎称已检查**）。
  bool get isReadError => state != 'ok';

  /// 本次实际执行的条数。
  int get executedCount =>
      runs.where((ScheduledTaskDueRun run) => run.isExecuted).length;

  /// 本次认领后失败的条数。
  int get failedCount =>
      runs.where((ScheduledTaskDueRun run) => run.isFailed).length;
}

/// 一次「暂停 / 恢复 / 补跑确认」请求的裁决（步骤 6）。
///
/// [state] ∈ [kScheduledTaskStatusVerdicts]；失败 / 拒绝时 [reason] 说明原因，
/// **不伪装成功**。补跑询问走确认卡时 [confirmationId] 非空（工具层据此
/// 回确认卡，凭证只经确认卡事件回到 [ScheduledTaskEngine.confirmResumeCatchUp]）。
class ScheduledTaskStatusChange {
  /// 构造裁决。
  const ScheduledTaskStatusChange({
    required this.state,
    required this.taskId,
    this.reason,
    this.missedCount = 0,
    this.catchUpPointMs,
    this.confirmationId,
    this.run,
  });

  /// 裁决（[kScheduledTaskStatusVerdicts] 之一）。
  final String state;

  /// 任务 id。
  final String taskId;

  /// 原因（原因码 / 原因原文；null = 无）。
  final String? reason;

  /// 恢复 / 暂停后盘上的错过次数（没读到 / 没写成功时是读到的旧值）。
  final int missedCount;

  /// 补跑的执行点（epoch 毫秒；没有可补跑的点 = null）。
  final int? catchUpPointMs;

  /// 补跑询问的确认单 id（仅 [scheduledTaskChangeCatchUpPending] 非空）。
  final String? confirmationId;

  /// 补跑那一次的裁决（仅补跑路径非空）。
  final ScheduledTaskDueRun? run;

  /// 是否已暂停（本次完成）。
  bool get isPaused => state == scheduledTaskChangePaused;

  /// 是否已恢复（含等待补跑确认 / 补跑已执行 / 补跑失败——三者任务都已生效）。
  bool get isResumed =>
      state == scheduledTaskChangeResumed ||
      state == scheduledTaskChangeCatchUpPending ||
      state == scheduledTaskChangeCatchUpDone ||
      state == scheduledTaskChangeCatchUpFailed ||
      state == scheduledTaskChangeCatchUpAlreadyDone;

  /// 是否需要用户确认是否补跑（对话内确认卡的签发条件）。
  bool get needsCatchUpConfirmation =>
      state == scheduledTaskChangeCatchUpPending;

  /// 补跑是否已成功执行。
  bool get isCatchUpExecuted => state == scheduledTaskChangeCatchUpDone;

  /// 是否被拒绝 / 失败（不执行任何动作）。
  bool get isFailure =>
      state == scheduledTaskChangeCredentialRejected ||
      state == scheduledTaskChangeNotFound ||
      state == scheduledTaskChangeReadFailed ||
      state == scheduledTaskChangeSaveFailed ||
      state == scheduledTaskChangeCatchUpFailed;

  @override
  String toString() =>
      'ScheduledTaskStatusChange($taskId, $state, reason=$reason, '
      'missed=$missedCount, point=$catchUpPointMs)';
}

/// 「恢复前预览」的只读结果（步骤 6；中心页弹窗用）。
///
/// [state]：`paused`（暂停着，可以恢复）/ `alreadyActive` / `notFound` /
/// `readFailed`。**只读**：不写盘、不发通知。
class ScheduledTaskResumePreview {
  /// 构造预览。
  const ScheduledTaskResumePreview({
    required this.state,
    required this.taskId,
    this.reason,
    this.missedCount = 0,
    this.catchUpPointMs,
    this.asksCatchUp = false,
  });

  /// 预览态：`paused` / `alreadyActive` / `notFound` / `readFailed`。
  final String state;

  /// 任务 id。
  final String taskId;

  /// 读失败等情况的说明；正常 = null。
  final String? reason;

  /// 若现在恢复，盘上会记多少次错过（包含尚未回算的点）。
  final int missedCount;

  /// 补跑会执行的最近一个错过执行点（[asksCatchUp] 为 false 时 = null）。
  final int? catchUpPointMs;

  /// 恢复时是否要问「补跑吗」（有错过点、动作与触发规则都可执行）。
  final bool asksCatchUp;

  /// 是否暂停着（可以恢复）。
  bool get canResume => state == scheduledTaskChangePaused;

  @override
  String toString() =>
      'ScheduledTaskResumePreview($taskId, $state, missed=$missedCount, '
      'asksCatchUp=$asksCatchUp, point=$catchUpPointMs)';
}

// ---------------------------------------------------------------------------
// 五、依赖束与引擎
// ---------------------------------------------------------------------------

/// 执行引擎依赖束（全部注入：单测不碰插件 / 不取系统时钟 / 不自举存储）。
class ScheduledTaskEngineDeps {
  /// 构造依赖束。
  const ScheduledTaskEngineDeps({
    required this.store,
    required this.gateway,
    required this.settings,
    required this.zone,
    required this.nowMs,
    this.todoCommands,
    this.scheduleCommands,
    this.inChat = false,
  });

  /// 定时任务存储层（独立键；写唯一入口 `mutate`）。
  final ScheduledTaskStore store;

  /// 前台一次性跟进直接入对话，不重复推送。
  final bool inChat;

  /// 既有通知通道口（`notify/notify_gateway.dart` 的平台能力抽象；不直接碰插件）。
  final NotifyGateway gateway;

  /// 全局提醒设置（**读时现取**：免打扰开关 / 时段可在运行期变化）。
  final ReminderGlobalSettings Function() settings;

  /// 时区（墙钟 ↔ 瞬间的唯一出口）。
  final ReminderZone zone;

  /// 受控时钟（毫秒；单测注入，生产 = `coreNow`）。
  final int Function() nowMs;

  /// 待办命令层（`create_todo` 用；null = 未接线 → 该动作如实失败）。
  final TodoCommands? todoCommands;

  /// 日程命令层（`create_schedule` 用；null = 未接线 → 该动作如实失败）。
  final ScheduleCommands? scheduleCommands;
}

/// 定时任务**执行引擎**（无状态：每次调用都现读任务表与设置）。
class ScheduledTaskEngine {
  /// 构造引擎。
  const ScheduledTaskEngine(this.deps);

  /// 依赖束。
  final ScheduledTaskEngineDeps deps;

  /// **一次到期检查**（触发源①的前台接线与②③的后台段共用同一个入口）。
  ///
  /// 读盘失败 → 报告 `readFailed`，**不执行、不写盘**（不把损坏档覆盖掉）。
  /// 单条任务抛异常 → 该条记 `failed`（不连累其它任务；异常文本不落盘）。
  Future<ScheduledTaskDueReport> runDueTasks({bool followOnly = false}) async {
    final nowMs = deps.nowMs();
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return ScheduledTaskDueReport.readFailed(read.state);
    }
    final scanDateKey = deps.zone.decompose(nowMs).dateKey;
    final runs = <ScheduledTaskDueRun>[];
    for (final task in read.tasks) {
      if (followOnly && !task.id.startsWith('follow-')) continue;
      try {
        runs.add(await _runOne(task, nowMs: nowMs, scanDateKey: scanDateKey));
      } on Object {
        runs.add(
          ScheduledTaskDueRun(
            taskId: task.id,
            verdict: scheduledTaskRunFailed,
            reason: kScheduledTaskErrorUnexpected,
          ),
        );
      }
    }
    return ScheduledTaskDueReport.ok(runs);
  }

  // ── 暂停 / 恢复 / 补跑确认（PA-2B 步骤 6）────────────────────────────────

  /// **恢复前的只读预览**（中心页弹窗用：先问「补跑吗」，再带答案调
  /// [resumeTask]）。
  ///
  /// 只读：不写盘、不发通知、不改状态。返回「暂停着、错过几次、要补跑哪一次、
  /// 会不会问」。⚠️ 中心页**不要**先调 [resumeTask] 拿 `catchUpPending` 再弹
  /// 窗——那时任务已经恢复，第二次调用只会得到 `alreadyActive`、不会补跑
  /// （见 [resumeTask] 的 `catchUp` 说明）。
  Future<ScheduledTaskResumePreview> previewResume({
    required String taskId,
  }) async {
    final nowMs = deps.nowMs();
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return ScheduledTaskResumePreview(
        state: scheduledTaskChangeReadFailed,
        taskId: taskId,
        reason: read.state,
      );
    }
    final task = _findTask(read.tasks, taskId);
    if (task == null) {
      return ScheduledTaskResumePreview(
        state: scheduledTaskChangeNotFound,
        taskId: taskId,
      );
    }
    final window = _missedWindow(task, nowMs);
    final missed = window.isComputable && window.count > task.missedCount
        ? window.count
        : task.missedCount;
    final point = window.isComputable ? window.lastRunAt : null;
    final asksCatchUp =
        task.isPaused &&
        point != null &&
        missed > 0 &&
        task.isActionSupported &&
        task.trigger.errorCode == null;
    return ScheduledTaskResumePreview(
      state: task.isPaused
          ? scheduledTaskChangePaused
          : scheduledTaskChangeAlreadyActive,
      taskId: taskId,
      missedCount: missed,
      catchUpPointMs: asksCatchUp ? point : null,
      asksCatchUp: asksCatchUp,
    );
  }

  /// **暂停一条任务**（设计 §3.3 :583；暂停期间到点不执行、只记错过）。
  ///
  /// 暂停写入做两件事（见文件头「暂停 / 恢复与错过」）：
  ///   · `status = paused`、`updatedAt` = 暂停时刻（只是 revision；**水位不动**）；
  ///   · `missedCount` 归零 → 计数按**这一次暂停窗口**记，不跨窗口累加。
  ///
  /// 暂停时刻**之前**到点却还没被处理的执行点（到点时没扫描 / 免打扰 / 权限
  /// 受阻）从此不会再执行：写盘成功后立刻按「暂停期间错过」结清，返回的
  /// `missedCount` 就是结清后的次数（评审 C4：不让那次提醒无痕消失）。
  /// 已经是暂停 → [scheduledTaskChangeAlreadyPaused]（不重置计数、不重写盘）。
  Future<ScheduledTaskStatusChange> pauseTask({required String taskId}) async {
    final nowMs = deps.nowMs();
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeReadFailed,
        taskId: taskId,
        reason: read.state,
      );
    }
    final task = _findTask(read.tasks, taskId);
    if (task == null) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeNotFound,
        taskId: taskId,
      );
    }
    if (task.isPaused) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeAlreadyPaused,
        taskId: taskId,
        missedCount: task.missedCount,
      );
    }
    var pausedInStore = false;
    var revisionChanged = false;
    var missing = false;
    final save = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = _indexOf(tasks, taskId);
      if (idx < 0) {
        missing = true;
        return null;
      }
      final current = tasks[idx];
      if (current.updatedAt != task.updatedAt) {
        revisionChanged = true;
        return null;
      }
      if (current.isPaused) {
        pausedInStore = true;
        return null;
      }
      final next = List<ScheduledTaskRecord>.of(tasks);
      // 水位不动（`copyWith` 把改动前的水位显式落下）：暂停前未处理的到期点
      // 由紧随其后的回算结清（评审 C4），而不是被水位越过。
      next[idx] = current.copyWith(
        status: scheduledTaskStatusPaused,
        missedCount: 0,
        updatedAt: nowMs,
      );
      return next;
    });
    if (save['ok'] == true) {
      // 暂停时刻之前还没处理的到期点：立刻按「暂停期间错过」结清并如实计数。
      var settled = 0;
      try {
        final paused = await _readTask(taskId);
        if (paused != null && paused.isPaused) {
          settled = (await _recountPausedMisses(
            paused,
            nowMs: nowMs,
          )).missedCount;
        }
      } on Object {
        // 结清没做成（读 / 写失败）：不谎报次数，留给下一次扫描回算。
        settled = 0;
      }
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangePaused,
        taskId: taskId,
        missedCount: settled,
      );
    }
    if (pausedInStore) {
      final latest = await _readTask(taskId);
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeAlreadyPaused,
        taskId: taskId,
        missedCount: latest?.missedCount ?? task.missedCount,
      );
    }
    if (missing) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeNotFound,
        taskId: taskId,
      );
    }
    return ScheduledTaskStatusChange(
      state: scheduledTaskChangeSaveFailed,
      taskId: taskId,
      reason: revisionChanged
          ? scheduledTaskSkipRevisionChanged
          : (save['reason']?.toString() ?? 'saveFailed'),
    );
  }

  /// **恢复一条任务**（设计 §3.3 :583、§3.5 :601-603）。
  ///
  /// 恢复前做最后一次错过回算（`missedCount = max(已记的, 区间内执行点数)`），
  /// 然后写 `status = active` + 水位抬到恢复时刻（`updatedAt` 与
  /// `consumedThrough` 都是 `nowMs` → 下次执行点 = 下一周期，**不把暂停期间
  /// 的点自动补跑**）。
  ///
  /// [catchUp] 决定补跑询问走哪个载体：
  ///   · `null`（对话内工具首轮）→ 有可补跑的点时返回
  ///     [scheduledTaskChangeCatchUpPending] + 确认单 id（工具回确认卡）；
  ///   · `true`（确认卡确认 / 中心页弹窗选「补跑」）→ 恢复后按原动作补跑
  ///     **一次**（对话路径由 [confirmResumeCatchUp] 在确认后承接）；
  ///   · `false`（中心页弹窗选「不补跑」）→ 只恢复、保留计数。
  ///
  /// ⚠️ **中心页的弹窗必须在一次调用里给出答案**（`true` / `false`）：拿到
  ///   `catchUpPending` 后再调一次 `resumeTask` 只会得到 `alreadyActive`，不会
  ///   再问、也不会补跑（任务在第一次调用时已经恢复）。`null` 只属于对话内
  ///   确认卡那条路径。
  Future<ScheduledTaskStatusChange> resumeTask({
    required String taskId,
    bool? catchUp,
  }) async {
    final nowMs = deps.nowMs();
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeReadFailed,
        taskId: taskId,
        reason: read.state,
      );
    }
    final task = _findTask(read.tasks, taskId);
    if (task == null) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeNotFound,
        taskId: taskId,
      );
    }
    if (task.id.startsWith('follow-') &&
        (task.action['response'] != null || task.lastRunAt != null)) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeSaveFailed,
        taskId: taskId,
        reason: scheduledTaskSkipAlreadyRun,
      );
    }
    if (task.isActive) {
      // 已经生效中：不重复询问补跑（「恢复时询问一次」的「一次」）。
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeAlreadyActive,
        taskId: taskId,
        missedCount: task.missedCount,
      );
    }

    // 回算在事务内按**事务里读到的记录**做（与写盘同一把锁）：后台扫描恰好在
    // 这中间回算过也不会丢点数 / 记两遍。
    var effectiveMissed = task.missedCount;
    int? effectivePoint;
    var resumedInStore = false;
    var revisionChanged = false;
    var missing = false;
    final save = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = _indexOf(tasks, taskId);
      if (idx < 0) {
        missing = true;
        return null;
      }
      final current = tasks[idx];
      if (current.updatedAt != task.updatedAt) {
        revisionChanged = true;
        return null;
      }
      if (current.isActive) {
        resumedInStore = true;
        return null;
      }
      final w = _missedWindow(current, nowMs);
      effectiveMissed = w.isComputable && w.count > current.missedCount
          ? w.count
          : current.missedCount;
      effectivePoint = w.isComputable ? w.lastRunAt : null;
      final next = List<ScheduledTaskRecord>.of(tasks);
      // `lastResult` 只在真有错过时改写成 missed；没有错过时**保持原值**
      // （`copyWith` 显式传 null 会清空，不能拿 null 当「不改」）。
      // 水位抬到恢复这一刻（显式传参；`updatedAt` 只是 revision）。
      next[idx] = effectiveMissed > 0
          ? current.copyWith(
              status: scheduledTaskStatusActive,
              missedCount: effectiveMissed,
              lastResult: scheduledTaskResultMissed,
              updatedAt: nowMs,
              consumedThrough: nowMs,
            )
          : current.copyWith(
              status: scheduledTaskStatusActive,
              missedCount: effectiveMissed,
              updatedAt: nowMs,
              consumedThrough: nowMs,
            );
      return next;
    });
    final missed = effectiveMissed;
    final point = effectivePoint;
    if (save['ok'] != true) {
      if (resumedInStore) {
        return ScheduledTaskStatusChange(
          state: scheduledTaskChangeAlreadyActive,
          taskId: taskId,
          missedCount: missed,
        );
      }
      if (missing) {
        return ScheduledTaskStatusChange(
          state: scheduledTaskChangeNotFound,
          taskId: taskId,
        );
      }
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeSaveFailed,
        taskId: taskId,
        reason: revisionChanged
            ? scheduledTaskSkipRevisionChanged
            : (save['reason']?.toString() ?? 'saveFailed'),
      );
    }

    final canCatchUp =
        point != null &&
        missed > 0 &&
        task.isActionSupported &&
        task.trigger.errorCode == null;
    final resumedTask = missed > 0
        ? task.copyWith(
            status: scheduledTaskStatusActive,
            missedCount: missed,
            lastResult: scheduledTaskResultMissed,
            updatedAt: nowMs,
            consumedThrough: nowMs,
          )
        : task.copyWith(
            status: scheduledTaskStatusActive,
            missedCount: missed,
            updatedAt: nowMs,
            consumedThrough: nowMs,
          );

    if (catchUp == true && canCatchUp) {
      final run = await _claimAndRun(
        task: resumedTask,
        point: point,
        executionDateKey: ReminderZoneTaskZone(deps.zone).localDateKey(point),
        scanDateKey: deps.zone.decompose(nowMs).dateKey,
        nowMs: nowMs,
      );
      final state = run.isExecuted
          ? scheduledTaskChangeCatchUpDone
          : run.verdict == scheduledTaskRunAlreadyConsumed
          ? scheduledTaskChangeCatchUpAlreadyDone
          : scheduledTaskChangeCatchUpFailed;
      return ScheduledTaskStatusChange(
        state: state,
        taskId: taskId,
        reason: run.reason,
        missedCount: missed,
        catchUpPointMs: point,
        run: run,
      );
    }

    if (catchUp == null && canCatchUp) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCatchUpPending,
        taskId: taskId,
        missedCount: missed,
        catchUpPointMs: point,
        confirmationId: scheduledTaskResumeConfirmationId(
          taskId: taskId,
          catchUpPointMs: point,
          missedCount: missed,
          resumeRevisionMs: nowMs,
        ),
      );
    }

    return ScheduledTaskStatusChange(
      state: scheduledTaskChangeResumed,
      taskId: taskId,
      missedCount: missed,
    );
  }

  /// **确认补跑一次**（对话内确认卡确认后的第二阶段；设计 §3.5 :603）。
  ///
  /// [confirmationId] 只来自应用确认卡事件（`agent/tool_executor.dart` 把
  /// `ctx.confirmationId` 注入工具参数；普通消息与工具参数不参与匹配）。
  /// 本方法按任务现状复核：任务 id / 错过次数 / 执行点合法性 / 是否已执行过；
  /// 任何一项不成立 → [scheduledTaskChangeCredentialRejected]（不执行、不发）。
  /// 通过后按**原动作**补跑一次（与到点执行同一条认领 / 发布 / 写结果链）。
  Future<ScheduledTaskStatusChange> confirmResumeCatchUp({
    required String taskId,
    required String confirmationId,
  }) async {
    final nowMs = deps.nowMs();
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeReadFailed,
        taskId: taskId,
        reason: read.state,
      );
    }
    final task = _findTask(read.tasks, taskId);
    if (task == null) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeNotFound,
        taskId: taskId,
      );
    }
    final parsed = _parseResumeConfirmation(confirmationId);
    if (parsed == null || parsed.taskId != taskId) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskReasonCredentialInvalid,
      );
    }
    final point = parsed.pointMs;
    final lastRunAt = task.lastRunAt;
    if (lastRunAt != null && lastRunAt == point) {
      // 这个执行点已经执行过（同一张卡重放 / 已被手动执行）→ 不重投。
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCatchUpAlreadyDone,
        taskId: taskId,
        missedCount: task.missedCount,
        catchUpPointMs: point,
      );
    }
    if (lastRunAt != null && lastRunAt > point) {
      // 之后的执行点已经跑过 → 这张卡要补的那次已被更新的一次覆盖，作废。
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskReasonCredentialStale,
        missedCount: task.missedCount,
        catchUpPointMs: point,
      );
    }
    if (task.missedCount != parsed.missedCount ||
        task.updatedAt != parsed.resumeRevisionMs) {
      // 计数 / 恢复版本已变（新一轮暂停→恢复 / 已被编辑）→ 这张卡不是当前的。
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskReasonCredentialStale,
        missedCount: task.missedCount,
      );
    }
    if (!task.isActive) {
      // 恢复被撤销 / 又暂停了 → 这张卡不成立（不趁暂停执行）。
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskSkipPaused,
        missedCount: task.missedCount,
      );
    }
    if (point > nowMs) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskReasonCredentialInvalid,
        missedCount: task.missedCount,
      );
    }
    if (!task.isActionSupported ||
        task.trigger.errorCode != null ||
        !_isExecutionPoint(task, point)) {
      return ScheduledTaskStatusChange(
        state: scheduledTaskChangeCredentialRejected,
        taskId: taskId,
        reason: scheduledTaskReasonCredentialStale,
        missedCount: task.missedCount,
      );
    }
    final run = await _claimAndRun(
      task: task,
      point: point,
      executionDateKey: ReminderZoneTaskZone(deps.zone).localDateKey(point),
      scanDateKey: deps.zone.decompose(nowMs).dateKey,
      nowMs: nowMs,
    );
    final state = run.isExecuted
        ? scheduledTaskChangeCatchUpDone
        : run.verdict == scheduledTaskRunAlreadyConsumed
        ? scheduledTaskChangeCatchUpAlreadyDone
        : scheduledTaskChangeCatchUpFailed;
    return ScheduledTaskStatusChange(
      state: state,
      taskId: taskId,
      reason: run.reason,
      missedCount: task.missedCount,
      catchUpPointMs: point,
      run: run,
    );
  }

  // ── 手动执行一次（PA-2B 步骤 7 的 `scheduled_task.run`）──────────────────

  /// **手动执行一次**（设计 §3.3 :584「手动执行一次」；工单步骤 7）。
  ///
  /// 与到点执行走**同一条**链：认领 → 动作 → 发布 → 写结果——三个私有环节
  /// （[_runAction] / [_publish] / [_finalize]）直接复用，**不另起一条发布
  /// 管线、不另算第二套计划点**（设计 §4 纪律 #5）。
  ///
  /// 【写什么】认领把 `lastRunAt` 写成**本次执行时刻 `now`** + 占位失败态，并把
  /// 已消费水位抬到 `max(原水位, now)`（只抬不降，见 [_consumedThrough]）；写盘
  /// 成功才动作 / 发布；成功 → `lastResult = success`、`lastError = null`，
  /// 失败 → `failed` + 原因原文（**不自动重试**，设计 §3.4 :595）。
  /// 因此「手动执行不改变 `nextRunAt`」（设计 §3.3 :584）：`nextRunAt` 是
  /// 「严格晚于 now 的下一个执行点」的读侧投影，不因手动执行而变。对各执行点：
  /// · 循环任务：现在之前、水位之后的那个执行点视为已消费（同一天不重复提醒）；
  /// · 一次性任务：到点**前**手动执行不消费它自己的执行点（水位 = now 仍早于
  ///   执行点）→ 到点那一次照常执行；到点后手动执行 = 已消费（评审 C3 的读法；
  ///   工具卡 / 中心页「手动执行」的说明与此同一口径）。
  ///
  /// 【拒绝的情形（不猜、不静默成功）】读盘失败 → `failed` + `readFailed`；
  /// 任务不在 / 动作类型不在第一期闭集 / 触发规则有缺口 / **已暂停** →
  /// `skipped` + 对应原因码，**不执行、不发提醒**。「暂停 = 到点不执行」这条
  /// 边界同样适用于手动路径（要执行请先恢复，设计 §3.3 :583）。
  ///
  /// 【为什么不再过一遍发布门】`evaluatePublishGate` 的防重投判据是「**同一个
  /// 计划执行点**已消费」（`lastRunAt == 计划点`）。手动执行是用户明确点的一次
  /// 动作，本来就可以重复（失败后用户手点重试要能再发，设计 §3.4 :595）；用
  /// 门的 `alreadyConsumed` 拦它会把「重试」永久挡死。并发 / 重入由认领的
  /// 读后复核（`updatedAt` / `lastRunAt`）挡住，不会双发同一次点击。
  Future<ScheduledTaskDueRun> runTaskNow({required String taskId}) async {
    final nowMs = deps.nowMs();
    final scanDateKey = deps.zone.decompose(nowMs).dateKey;
    ScheduledTaskDueRun refused(String verdict, String reason) =>
        ScheduledTaskDueRun(
          taskId: taskId,
          verdict: verdict,
          reason: reason,
          executionPointMs: nowMs,
          executionDateKey: scanDateKey,
        );
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return refused(scheduledTaskRunFailed, scheduledTaskChangeReadFailed);
    }
    final task = _findTask(read.tasks, taskId);
    if (task == null) {
      return refused(scheduledTaskRunSkipped, scheduledTaskSkipNotFound);
    }
    if (task.id.startsWith('follow-')) {
      return refused(
        scheduledTaskRunSkipped,
        scheduledTaskSkipUnsupportedAction,
      );
    }
    if (!task.isActionSupported) {
      return refused(
        scheduledTaskRunSkipped,
        scheduledTaskSkipUnsupportedAction,
      );
    }
    final triggerProblem = task.trigger.errorCode;
    if (triggerProblem != null) {
      return refused(scheduledTaskRunSkipped, triggerProblem);
    }
    if (!task.isActive) {
      return refused(scheduledTaskRunSkipped, scheduledTaskSkipPaused);
    }

    // ── 认领（与到点执行同一纪律：写盘成功才动作 / 发布）─────────────────
    var missing = false;
    var revisionChanged = false;
    var pausedInStore = false;
    final claim = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == taskId);
      if (idx < 0) {
        missing = true;
        return null;
      }
      final current = tasks[idx];
      if (current.updatedAt != task.updatedAt) {
        revisionChanged = true;
        return null;
      }
      if (!current.isActive) {
        pausedInStore = true;
        return null;
      }
      final next = List<ScheduledTaskRecord>.of(tasks);
      next[idx] = current.copyWith(
        lastRunAt: nowMs,
        lastResult: scheduledTaskResultFailed,
        lastError: kScheduledTaskErrorClaimPending,
        updatedAt: nowMs,
        consumedThrough: _raiseWatermark(current, nowMs),
      );
      return next;
    });
    if (claim['ok'] != true) {
      if (missing) {
        return refused(scheduledTaskRunSkipped, scheduledTaskSkipNotFound);
      }
      if (revisionChanged) {
        return refused(
          scheduledTaskRunSkipped,
          scheduledTaskSkipRevisionChanged,
        );
      }
      if (pausedInStore) {
        return refused(scheduledTaskRunSkipped, scheduledTaskSkipPaused);
      }
      final reasonRaw = claim['reason'];
      return refused(
        scheduledTaskRunClaimFailed,
        reasonRaw is String && reasonRaw.isNotEmpty ? reasonRaw : 'saveFailed',
      );
    }

    // ── 动作 + 发布 + 写结果（与到点执行共用同一份实现）────────────────────
    final action = await _runAction(task, scanDateKey: scanDateKey);
    if (action.error != null) {
      final written = await _finalize(
        taskId: taskId,
        point: nowMs,
        result: scheduledTaskResultFailed,
        error: action.error,
        nowMs: nowMs,
      );
      return ScheduledTaskDueRun(
        taskId: taskId,
        verdict: scheduledTaskRunFailed,
        reason: written ? action.error : scheduledTaskReasonResultWriteFailed,
        executionPointMs: nowMs,
        executionDateKey: scanDateKey,
      );
    }
    final published = await _publish(
      taskId: taskId,
      scanDateKey: scanDateKey,
      title: action.title,
      body: action.body,
    );
    if (!published) {
      final written = await _finalize(
        taskId: taskId,
        point: nowMs,
        result: scheduledTaskResultFailed,
        error: action.publishError,
        nowMs: nowMs,
      );
      return ScheduledTaskDueRun(
        taskId: taskId,
        verdict: scheduledTaskRunFailed,
        reason: written
            ? action.publishError
            : scheduledTaskReasonResultWriteFailed,
        executionPointMs: nowMs,
        executionDateKey: scanDateKey,
      );
    }
    final written = await _finalize(
      taskId: taskId,
      point: nowMs,
      result: scheduledTaskResultSuccess,
      error: null,
      nowMs: nowMs,
    );
    return ScheduledTaskDueRun(
      taskId: taskId,
      verdict: written ? scheduledTaskRunExecuted : scheduledTaskRunFailed,
      reason: written ? null : scheduledTaskReasonResultWriteFailed,
      executionPointMs: nowMs,
      executionDateKey: scanDateKey,
    );
  }

  /// 暂停任务的全量错过回算（**幂等**：同一个 now 跑两次得同一个数）。
  ///
  /// 区间 = `(_consumedThrough, now]`，点数与 [scheduledRunsBetween] 同源；
  /// 写盘只改 `missedCount` / `lastResult = missed`，**不抬水位、不改
  /// `updatedAt`**（区间起点不能动，否则会漏数 / 多数，见文件头）。
  Future<({int missedCount, bool saved})> _recountPausedMisses(
    ScheduledTaskRecord task, {
    required int nowMs,
  }) async {
    final window = _missedWindow(task, nowMs);
    if (!window.isComputable) {
      return (missedCount: task.missedCount, saved: true);
    }
    final missed = window.count > task.missedCount
        ? window.count
        : task.missedCount;
    if (missed == task.missedCount &&
        (missed == 0 || task.lastResult == scheduledTaskResultMissed)) {
      // 盘上已经是最新计数（不白写盘）。
      return (missedCount: task.missedCount, saved: true);
    }
    final save = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = _indexOf(tasks, task.id);
      if (idx < 0) return null;
      final current = tasks[idx];
      // 已恢复 / 读后被改 / 已有更完整的计数 → 本次不写（下一次扫描再算）。
      if (!current.isPaused) return null;
      if (current.updatedAt != task.updatedAt) return null;
      if (current.missedCount > missed) return null;
      final next = List<ScheduledTaskRecord>.of(tasks);
      // 只改计数与结果；**不抬水位、不动 `updatedAt`**（见文件头）。
      next[idx] = missed > 0
          ? current.copyWith(
              missedCount: missed,
              lastResult: scheduledTaskResultMissed,
            )
          : current.copyWith(missedCount: missed);
      return next;
    });
    final saved = save['ok'] == true;
    return (missedCount: saved ? missed : task.missedCount, saved: saved);
  }

  /// 错过回算的区间：`(_consumedThrough, nowMs]`（见文件头）。
  ScheduledRunWindow _missedWindow(ScheduledTaskRecord task, int nowMs) =>
      scheduledRunsBetween(
        trigger: task.trigger,
        anchorMs: task.createdAt,
        afterMs: _consumedThrough(task),
        untilMs: nowMs,
        zone: ReminderZoneTaskZone(deps.zone),
      );

  /// **已消费到的最晚时刻**（= 到期判断水位 = 暂停回算区间起点）。
  ///
  /// 读记录自己的水位字段（`ScheduledTaskRecord.consumedThroughMs`；本字段
  /// 加入之前写入的存量记录按 `max(lastRunAt ?? createdAt, updatedAt)` 回退）。
  /// `updatedAt` 只是 revision，不再兼任水位（评审 C4）。
  int _consumedThrough(ScheduledTaskRecord task) => task.consumedThroughMs;

  /// 把 [task] 的水位抬到 [throughMs]（只抬不降）。
  int _raiseWatermark(ScheduledTaskRecord task, int throughMs) {
    final current = task.consumedThroughMs;
    return throughMs > current ? throughMs : current;
  }

  /// 一次性任务自己的那一个执行点（不是一次性任务 / 算不出 → null）。
  int? _oncePointOf(ScheduledTaskRecord task) => scheduledTaskOncePointMs(
    trigger: task.trigger,
    createdAtMs: task.createdAt,
    zone: ReminderZoneTaskZone(deps.zone),
  );

  /// 把「超出补发窗口、那一次没执行」写进任务行（评审 C6）。
  ///
  /// 写 `lastResult = failed` + 原因原文，并把水位抬到该执行点（同一个点不
  /// 重复留痕）；**不写 `lastRunAt`**（那一次并没有执行）。已留过痕 → true；
  /// 读后被改 / 已不生效 / 写失败 → false（水位没动，下一次扫描还会判到它）。
  Future<bool> _traceExpiredPoint(
    ScheduledTaskRecord task, {
    required int point,
    required String executionDateKey,
  }) async {
    if (task.consumedThroughMs >= point) return true;
    final save = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = _indexOf(tasks, task.id);
      if (idx < 0) return null;
      final current = tasks[idx];
      if (!current.isActive) return null;
      if (current.updatedAt != task.updatedAt) return null;
      if (current.consumedThroughMs >= point) return null;
      final time = scheduledTaskNormalizeTime(current.trigger.time);
      if (time == null) return null;
      final next = List<ScheduledTaskRecord>.of(tasks);
      next[idx] = current.copyWith(
        lastResult: scheduledTaskResultFailed,
        lastError: scheduledTaskCatchUpExpiredError(
          executionDateKey: executionDateKey,
          time: time,
        ),
        consumedThrough: _raiseWatermark(current, point),
      );
      return next;
    });
    return save['ok'] == true;
  }

  /// [pointMs] 是不是这条任务触发规则产生的一个真实执行点。
  ///
  /// 一次性任务按它自己的那一个执行点复核（`scheduledTaskOncePointMs`）；
  /// 重复档用「执行点前 1 分钟的下一个执行点」复核（执行点都在 `HH:mm` 上，
  /// 前一个点至少早一天）。
  bool _isExecutionPoint(ScheduledTaskRecord task, int pointMs) {
    final time = scheduledTaskNormalizeTime(task.trigger.time);
    if (time == null) return false;
    final zone = ReminderZoneTaskZone(deps.zone);
    if (task.trigger.repeat == scheduledTaskRepeatNone) {
      return _oncePointOf(task) == pointMs;
    }
    final probe = nextScheduledRun(
      trigger: task.trigger,
      nowMs: pointMs - 60000,
      zone: zone,
    );
    return probe.isComputable && probe.nextRunAt == pointMs;
  }

  /// 解析恢复补跑确认单 id（格式 / 前缀 / 任务 id 由调用方另行核对）。
  ({String taskId, int pointMs, int missedCount, int resumeRevisionMs})?
  _parseResumeConfirmation(String confirmationId) {
    final parts = confirmationId.split(':');
    if (parts.length != 5) return null;
    if (parts[0] != kScheduledTaskResumeConfirmationPrefix) return null;
    final point = int.tryParse(parts[2]);
    final count = int.tryParse(parts[3]);
    final revision = int.tryParse(parts[4]);
    if (point == null || count == null || revision == null) return null;
    return (
      taskId: parts[1],
      pointMs: point,
      missedCount: count,
      resumeRevisionMs: revision,
    );
  }

  /// 从盘上读一条任务（只读；读不出来 = null）。
  Future<ScheduledTaskRecord?> _readTask(String taskId) async {
    final read = await deps.store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) return null;
    return _findTask(read.tasks, taskId);
  }

  /// 按 id 找位置（-1 = 不在）。
  int _indexOf(List<ScheduledTaskRecord> tasks, String taskId) {
    for (var i = 0; i < tasks.length; i++) {
      if (tasks[i].id == taskId) return i;
    }
    return -1;
  }

  /// 按 id 找任务（null = 不在）。
  ScheduledTaskRecord? _findTask(
    List<ScheduledTaskRecord> tasks,
    String taskId,
  ) {
    final idx = _indexOf(tasks, taskId);
    return idx < 0 ? null : tasks[idx];
  }

  /// 规划期设置：**关掉规划期免打扰**（理由见文件头「时点口径」）。
  ReminderGlobalSettings get _plannerSettings {
    final settings = deps.settings();
    return ReminderGlobalSettings(
      dndEnabled: false,
      dndStartMinute: settings.dndStartMinute,
      dndEndMinute: settings.dndEndMinute,
    );
  }

  /// 单条任务：支持性 → 到点 → 补发窗 → 计划 → 权限 → 门 → 执行。
  Future<ScheduledTaskDueRun> _runOne(
    ScheduledTaskRecord task, {
    required int nowMs,
    required String scanDateKey,
  }) async {
    ScheduledTaskDueRun skip(String reason, {int? point, String? dateKey}) =>
        ScheduledTaskDueRun(
          taskId: task.id,
          verdict: scheduledTaskRunSkipped,
          reason: reason,
          executionPointMs: point,
          executionDateKey: dateKey,
        );

    // ── ① 支持性 / 完整性 / 状态（不猜、不执行）──────────────────────────
    if (task.id.startsWith('follow-') &&
        (task.action['response'] != null || task.lastRunAt != null)) {
      return skip(scheduledTaskSkipAlreadyRun);
    }
    if (!task.isActionSupported) {
      return skip(scheduledTaskSkipUnsupportedAction);
    }
    final triggerProblem = task.trigger.errorCode;
    if (triggerProblem != null) return skip(triggerProblem);
    if (!task.isActive) {
      // 暂停：到点不执行、不发布（设计 §3.5 :601）；只回算错过次数（步骤 6）。
      // 回算自身失败 ≠ 执行失败：如实标 `missedCountSaved=false`，留给下一次扫描。
      var missed = task.missedCount;
      var missedSaved = true;
      try {
        final recount = await _recountPausedMisses(task, nowMs: nowMs);
        missed = recount.missedCount;
        missedSaved = recount.saved;
      } on Object {
        missedSaved = false;
      }
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunSkipped,
        reason: scheduledTaskSkipPaused,
        missedCount: missed,
        missedCountSaved: missedSaved,
      );
    }
    if (task.trigger.repeat == scheduledTaskRepeatNone) {
      // 一次性任务按它自己的那一个执行点收口（评审 C2 / C3）：水位不早于执行点 =
      // 执行过；到点前手动执行过（lastRunAt 非空但水位仍早于执行点）的照常到点。
      final oncePoint = _oncePointOf(task);
      if (oncePoint != null && _consumedThrough(task) >= oncePoint) {
        return skip(scheduledTaskSkipAlreadyRun);
      }
    }

    // ── ② 最近一个已到点的执行点（步骤 2 的纯函数；水位 = 已消费到的最晚时刻）
    final due = latestScheduledRunAt(
      trigger: task.trigger,
      watermarkMs: _consumedThrough(task),
      nowMs: nowMs,
      zone: ReminderZoneTaskZone(deps.zone),
    );
    if (!due.isDue) return skip(due.reasonCode ?? scheduledTaskSkipNotDue);
    final executionDateKey = due.dateKey!;
    if (!todoIsRealDate(executionDateKey) || !todoIsRealDate(scanDateKey)) {
      return skip(scheduledTaskSkipPlanUnavailable);
    }

    // ── ③ 补发窗口（系统边界：更早的执行点不补）───────────────────────────
    if (task.id.startsWith('follow-') && executionDateKey != scanDateKey ||
        !scheduledTaskWithinCatchUp(
          executionDateKey: executionDateKey,
          scanDateKey: scanDateKey,
        )) {
      // 不补发，但在任务行留痕（评审 C6：这次未送达不能无痕消失）。
      final traced = await _traceExpiredPoint(
        task,
        point: due.pointMs!,
        executionDateKey: executionDateKey,
      );
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunSkipped,
        reason: scheduledTaskSkipCatchUpExpired,
        executionPointMs: due.pointMs,
        executionDateKey: executionDateKey,
        traceSaved: traced,
      );
    }

    // ── ④ 计划（reminder_planner 唯一计算层；本层只适配输入）───────────────
    final plan = planTodoReminder(
      task: scheduledTaskReminderSpec(
        task: task,
        executionDateKey: executionDateKey,
        scanDateKey: scanDateKey,
      ),
      settings: _plannerSettings,
      zone: deps.zone,
      nowMs: nowMs,
    );
    final point = plan.basePointEpoch;
    if (plan.state == 'none' || point == null) {
      return skip(scheduledTaskSkipPlanUnavailable);
    }

    // ── ⑤ 通知权限 + 发布门（八关同一口径；纯决策函数）────────────────────
    final settings = deps.settings();
    final allowed = await _canNotify();
    final decision = evaluatePublishGate(
      scheduledTaskGateFacts(
        task: task,
        plan: plan,
        nowMs: nowMs,
        notificationAllowed: allowed,
        settings: settings,
        zone: deps.zone,
      ),
    );
    switch (decision.verdict) {
      case 'drop':
        if (decision.reason == 'alreadyConsumed') {
          return ScheduledTaskDueRun(
            taskId: task.id,
            verdict: scheduledTaskRunAlreadyConsumed,
            reason: decision.reason,
            executionPointMs: point,
            executionDateKey: executionDateKey,
          );
        }
        return skip(decision.reason ?? 'drop');
      case 'suspend':
        return ScheduledTaskDueRun(
          taskId: task.id,
          verdict: scheduledTaskRunSuspended,
          reason: plan.unresolvedReason ?? scheduledTaskSkipWallClockGap,
          executionPointMs: point,
          executionDateKey: executionDateKey,
        );
      case 'defer':
        return ScheduledTaskDueRun(
          taskId: task.id,
          verdict: scheduledTaskRunDeferred,
          reason: decision.reason ?? 'dnd',
          executionPointMs: point,
          executionDateKey: executionDateKey,
          deferredToMs: decision.deferredToEpoch,
        );
      case 'blockedPermission':
        return ScheduledTaskDueRun(
          taskId: task.id,
          verdict: scheduledTaskRunBlockedPermission,
          reason: decision.reason,
          executionPointMs: point,
          executionDateKey: executionDateKey,
        );
      case 'claimAndPublish':
        return _claimAndRun(
          task: task,
          point: point,
          executionDateKey: executionDateKey,
          scanDateKey: scanDateKey,
          nowMs: nowMs,
          unconsumedOnly: true,
        );
      default:
        // `skip` / `reconcile` / 未知裁决：本次不动账、不发布。
        return skip(decision.reason ?? decision.verdict);
    }
  }

  /// 门 7 + 门 8：**认领在前**（写盘成功才发布）→ 动作 → 发布 → 写结果。
  ///
  /// [unconsumedOnly]：到点扫描传入，事务内再核一次「计划点仍晚于当前水位」。
  /// 扫描读完任务后可能在等通知权限，期间用户手动执行过又重导了扫描前的包：
  /// 恢复保留本机较新的水位与执行时刻，`updatedAt` 却回到包内旧值，只比版本
  /// 与 `lastRunAt` 会把已消费的计划点再执行一次。暂停补跑的 [point] 是错过的
  /// 点、水位已抬到现在，不传（两条补跑路径保持原样）。
  Future<ScheduledTaskDueRun> _claimAndRun({
    required ScheduledTaskRecord task,
    required int point,
    required String executionDateKey,
    required String scanDateKey,
    required int nowMs,
    bool unconsumedOnly = false,
  }) async {
    ScheduledTaskDueRun skip(String reason) => ScheduledTaskDueRun(
      taskId: task.id,
      verdict: scheduledTaskRunSkipped,
      reason: reason,
      executionPointMs: point,
      executionDateKey: executionDateKey,
    );

    // ── 门 7：认领（串行队列 + 跨引擎事务内读 → 改 → 写）──────────────
    //   认领写的就是「这一次执行发生了」：lastRunAt = 执行点 + 占位失败态
    //   （发布 / 结果写失败时留痕，见文件头「结果与失败」）。
    //   认领没落盘（readFailed / saveFailed）→ **不发布**（否则会重投）。
    var alreadyClaimed = false;
    var revisionChanged = false;
    var stillActive = true;
    final claim = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == task.id);
      if (idx < 0) return null;
      final current = tasks[idx];
      if (current.id.startsWith('follow-') &&
          (current.action['response'] != null ||
              current.lastRunAt != null ||
              current.actionKind != scheduledTaskActionRemind ||
              current.trigger.onceDate != scanDateKey ||
              current.trigger.repeat != scheduledTaskRepeatNone)) {
        return null;
      }
      if (current.lastRunAt == point) {
        alreadyClaimed = true;
        return null;
      }
      if (current.updatedAt != task.updatedAt) {
        // 读后被人改过（触发规则 / 标题 / 状态）→ 本计划的执行点作废。
        revisionChanged = true;
        return null;
      }
      if (!current.isActive) {
        stillActive = false;
        return null;
      }
      if (unconsumedOnly && _consumedThrough(current) >= point) {
        alreadyClaimed = true;
        return null;
      }
      final next = List<ScheduledTaskRecord>.of(tasks);
      next[idx] = current.copyWith(
        lastRunAt: point,
        lastResult: scheduledTaskResultFailed,
        lastError: kScheduledTaskErrorClaimPending,
        updatedAt: nowMs,
        consumedThrough: _raiseWatermark(current, point),
      );
      return next;
    });
    if (alreadyClaimed) {
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunAlreadyConsumed,
        reason: 'alreadyConsumed',
        executionPointMs: point,
        executionDateKey: executionDateKey,
      );
    }
    if (revisionChanged) return skip(scheduledTaskSkipRevisionChanged);
    if (!stillActive) return skip(scheduledTaskSkipPaused);
    if (claim['ok'] != true) {
      final reasonRaw = claim['reason'];
      final reason = reasonRaw is String && reasonRaw.isNotEmpty
          ? reasonRaw
          : scheduledTaskSkipNotFound;
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunClaimFailed,
        reason: reason,
        executionPointMs: point,
        executionDateKey: executionDateKey,
      );
    }

    final action = await _runAction(
      task,
      scanDateKey:
          task.actionKind == scheduledTaskActionCreateSchedule &&
              task.action[scheduledTaskActionVersionKey] ==
                  scheduledTaskCreateScheduleVersion
          ? executionDateKey
          : scanDateKey,
    );
    if (action.error != null) {
      final written = await _finalize(
        taskId: task.id,
        point: point,
        result: scheduledTaskResultFailed,
        error: action.error,
        nowMs: nowMs,
      );
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunFailed,
        reason: written ? action.error : scheduledTaskReasonResultWriteFailed,
        executionPointMs: point,
        executionDateKey: executionDateKey,
      );
    }
    final published =
        (deps.inChat && task.id.startsWith('follow-')) ||
        await _publish(
          taskId: task.id.startsWith('follow-') ? '${task.id}:$point' : task.id,
          scanDateKey: scanDateKey,
          title: action.title,
          body: action.body,
        );
    if (!published) {
      final written = await _finalize(
        taskId: task.id,
        point: point,
        result: scheduledTaskResultFailed,
        error: action.publishError,
        nowMs: nowMs,
      );
      return ScheduledTaskDueRun(
        taskId: task.id,
        verdict: scheduledTaskRunFailed,
        reason: written
            ? action.publishError
            : scheduledTaskReasonResultWriteFailed,
        executionPointMs: point,
        executionDateKey: executionDateKey,
      );
    }
    final written = await _finalize(
      taskId: task.id,
      point: point,
      result: scheduledTaskResultSuccess,
      error: null,
      nowMs: nowMs,
    );
    return ScheduledTaskDueRun(
      taskId: task.id,
      verdict: written ? scheduledTaskRunExecuted : scheduledTaskRunFailed,
      reason: written ? null : scheduledTaskReasonResultWriteFailed,
      executionPointMs: point,
      executionDateKey: executionDateKey,
    );
  }

  /// 执行一次动作（不发布；发布会由调用方接在后面）。
  Future<({String title, String body, String? error, String publishError})>
  _runAction(ScheduledTaskRecord task, {required String scanDateKey}) async {
    switch (task.actionKind) {
      case scheduledTaskActionRemind:
        final copy = scheduledTaskReminderCopy(task);
        return (
          title: copy.title,
          body: copy.body,
          error: null,
          publishError: kScheduledTaskErrorPublishFailed,
        );
      case scheduledTaskActionCreateTodo:
        return _createTodo(task, scanDateKey: scanDateKey);
      case scheduledTaskActionCreateSchedule:
        return _createSchedule(task, scanDateKey: scanDateKey);
      default:
        return (
          title: '',
          body: '',
          error: kScheduledTaskErrorActionUnsupported,
          publishError: kScheduledTaskErrorPublishFailed,
        );
    }
  }

  /// `create_todo`：建一条待办（到期日默认当天）+ 组装告知文案。
  Future<({String title, String body, String? error, String publishError})>
  _createTodo(ScheduledTaskRecord task, {required String scanDateKey}) async {
    final title = scheduledTaskActionTitleOf(task);
    if (title == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateTodoFailed：'
            '$kScheduledTaskErrorActionTitleMissing',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final commands = deps.todoCommands;
    if (commands == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateTodoFailed：'
            '$kScheduledTaskErrorCommandsMissing',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    // 到期日：`action.dueInDays`（相对天数）按**每次执行当天**解析——循环任务
    // 说「明天」不会随时间推移变成过去的日期（评审 C8）；否则 `action.dueDate`
    // 是真实日期就用它；再否则**默认执行当天**（设计 §3.1）。
    final dueRaw = task.action['dueDate'];
    final dueInDaysRaw = task.action['dueInDays'];
    final dueInDays =
        dueInDaysRaw is int &&
            dueInDaysRaw >= 0 &&
            dueInDaysRaw <= kScheduledTaskDueInDaysMax
        ? dueInDaysRaw
        : null;
    final relativeDue = dueInDays == null
        ? ''
        : todoAddDaysIso(scanDateKey, dueInDays);
    var dueDate = scanDateKey;
    if (relativeDue.isNotEmpty) {
      dueDate = relativeDue;
    } else if (todoIsRealDate(dueRaw)) {
      dueDate = '$dueRaw';
    }
    final CommandOutcome outcome;
    try {
      outcome = await commands.add(
        title: title,
        dueISO: dueDate,
        note: scheduledTaskActionBodyOf(task) ?? '',
      );
    } on Object {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateTodoFailed：'
            '$kScheduledTaskErrorUnexpected',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    if (!outcome.ok) {
      return (
        title: '',
        body: '',
        error: '$kScheduledTaskErrorCreateTodoFailed：${outcome.reason}',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    return (
      title: '$kScheduledTaskTodoCreatedPrefix：$title',
      body: '到期日 $dueDate',
      error: null,
      publishError: kScheduledTaskErrorNoticeFailed,
    );
  }

  /// `create_schedule`：建一条日程（开始日 = 当天）+ 组装告知文案。
  Future<({String title, String body, String? error, String publishError})>
  _createSchedule(
    ScheduledTaskRecord task, {
    required String scanDateKey,
  }) async {
    final title = scheduledTaskActionTitleOf(task);
    if (title == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$kScheduledTaskErrorActionTitleMissing',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final commands = deps.scheduleCommands;
    if (commands == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$kScheduledTaskErrorCommandsMissing',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final startTime = scheduledTaskNormalizeTime(task.action['startTime']);
    final endTime = scheduledTaskNormalizeTime(task.action['endTime']);
    final locationRaw = task.action['location'];
    final location = locationRaw is String && locationRaw.trim().isNotEmpty
        ? locationRaw.trim()
        : null;
    // 新语义（`action.version == 2`）：开始 = 该次计划触发时刻、固定 30 分钟，
    // 正文进备注；跨午夜落次日（23:45 → 次日 00:15）。旧记录仍按原起止解释。
    if (scheduledTaskCreateScheduleIsCurrent(task)) {
      return _createScheduleCurrent(
        task,
        scanDateKey: scanDateKey,
        title: title,
        location: location,
      );
    }
    final CommandOutcome outcome;
    try {
      outcome = await commands.add(
        title: title,
        startDate: scanDateKey,
        startTime: startTime,
        // 结束时刻必须有结束日可依附（`ScheduleCommands._validateEvent`）：
        // 只给了结束时刻时，结束日 = 开始日（同一天）。
        endDate: endTime == null ? null : scanDateKey,
        endTime: endTime,
        location: location,
      );
    } on Object {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$kScheduledTaskErrorUnexpected',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    if (!outcome.ok) {
      return (
        title: '',
        body: '',
        error: '$kScheduledTaskErrorCreateScheduleFailed：${outcome.reason}',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final when = startTime == null
        ? scanDateKey
        : '$scanDateKey $startTime${endTime == null ? '' : '–$endTime'}';
    return (
      title: '$kScheduledTaskScheduleCreatedPrefix：$title',
      body: location == null ? when : '$when · $location',
      error: null,
      publishError: kScheduledTaskErrorNoticeFailed,
    );
  }

  /// 新语义 `create_schedule`：开始 = 该次计划触发时刻、固定 [scheduledTaskCreateScheduleMinutes]
  /// 分钟、正文进备注、地点保留（跨午夜时结束日落到次日）。
  Future<({String title, String body, String? error, String publishError})>
  _createScheduleCurrent(
    ScheduledTaskRecord task, {
    required String scanDateKey,
    required String title,
    required String? location,
  }) async {
    final commands = deps.scheduleCommands;
    if (commands == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$kScheduledTaskErrorCommandsMissing',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final triggerTime = scheduledTaskNormalizeTime(task.trigger.time);
    final span = scheduledTaskScheduleSpanOf(triggerTime);
    if (triggerTime == null || span == null) {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$scheduledTaskErrorTimeRequired',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final endTime = span.endTime;
    final note = scheduledTaskActionBodyOf(task);
    final CommandOutcome outcome;
    try {
      outcome = await commands.add(
        title: title,
        startDate: scanDateKey,
        startTime: triggerTime,
        endDate: span.nextDay ? todoAddDaysIso(scanDateKey, 1) : scanDateKey,
        endTime: endTime,
        location: location,
        note: note ?? '',
      );
    } on Object {
      return (
        title: '',
        body: '',
        error:
            '$kScheduledTaskErrorCreateScheduleFailed：'
            '$kScheduledTaskErrorUnexpected',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    if (!outcome.ok) {
      return (
        title: '',
        body: '',
        error: '$kScheduledTaskErrorCreateScheduleFailed：${outcome.reason}',
        publishError: kScheduledTaskErrorPublishFailed,
      );
    }
    final body = <String>[
      '$scanDateKey $triggerTime–$endTime',
      ?location,
      ?note,
    ].join(' · ');
    return (
      title: '$kScheduledTaskScheduleCreatedPrefix：$title',
      body: body,
      error: null,
      publishError: kScheduledTaskErrorNoticeFailed,
    );
  }

  /// 发布一条提醒（既有通知通道；失败不抛、如实回 false）。
  Future<bool> _publish({
    required String taskId,
    required String scanDateKey,
    required String title,
    required String body,
  }) async {
    try {
      return await deps.gateway.show(
        AlertPayload(
          itemId: scheduledTaskAlertItemId(taskId),
          dateKey: scanDateKey,
          title: title,
          body: body,
          bucket: kScheduledTaskPushBucket,
        ),
      );
    } on Object {
      return false;
    }
  }

  /// 写回执行结果（**只改本次认领的那一条**：`lastRunAt` 必须仍是本执行点）。
  ///
  /// 返回 false = 结果没写进去（此时盘上仍是认领时的占位失败态，如实不谎报）。
  Future<bool> _finalize({
    required String taskId,
    required int point,
    required String result,
    required String? error,
    required int nowMs,
  }) async {
    final written = await deps.store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == taskId);
      if (idx < 0) return null;
      final current = tasks[idx];
      if (current.lastRunAt != point) return null;
      final next = List<ScheduledTaskRecord>.of(tasks);
      next[idx] = current.copyWith(
        lastResult: result,
        lastError: error,
        updatedAt: nowMs,
      );
      return next;
    });
    return written['ok'] == true;
  }

  /// 通知权限是否允许（读不出来 → false = 受阻；**受阻不认领**）。
  Future<bool> _canNotify() async {
    try {
      return await deps.gateway.readPermission() ==
          NotificationPermissionState.allowed;
    } on Object {
      return false;
    }
  }
}

// ---------------------------------------------------------------------------
// 六、生产装配（前台 / 后台两个挂接点共用）
// ---------------------------------------------------------------------------

/// 以**已装载**的会话构建引擎（不自举存储：主 isolate 的会话只有一份）。
///
/// · 时区：不传 → [buildDeviceReminderZone]（真实 IANA tzdata，失败如实回落
///   固定偏移，不抛）；
/// · 提醒设置：不传 `settingsPrefs` → 按默认（免打扰关、默认提前 1 天）——
///   与待办提醒链同一份 [`buildTodoReminderSettings`] 口径；
/// · 命令层：不传 → 就地按会话构造（与 `buildPersistedToolServices` 同形）。
Future<ScheduledTaskEngine> buildScheduledTaskEngine({
  required StorageSession session,
  required NotifyGateway gateway,
  bool inChat = false,
  SettingsPrefs? settingsPrefs,
  ReminderZone? zone,
  int Function()? nowMs,
  TodoCommands? todoCommands,
  ScheduleCommands? scheduleCommands,
}) async {
  final resolvedZone = zone ?? await buildDeviceReminderZone();
  final todo = todoCommands ?? TodoCommands(session.service.todoStore);
  return ScheduledTaskEngine(
    ScheduledTaskEngineDeps(
      store: session.service.scheduledTaskStore,
      inChat: inChat,
      gateway: gateway,
      settings: () => buildTodoReminderSettings(settingsPrefs),
      zone: resolvedZone,
      nowMs: nowMs ?? () => coreNow().millisecondsSinceEpoch,
      todoCommands: todo,
      scheduleCommands:
          scheduleCommands ??
          ScheduleCommands(session.service.scheduleStore, todoCommands: todo),
    ),
  );
}
