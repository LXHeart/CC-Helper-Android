// ============================================================================
// agent/commands/scheduled_task_commands.dart
//   —— P1-C 定时任务域的**权威写入口**（PA-2B 步骤 7）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §2「新增」表（命令层一行：建任务 / 暂停 / 恢复 / 手动执行 / 删除；
//     标题 1–50 码点等校验在命令层）、§3 步骤 7、§4 测试行 1（title 超长在
//     命令层被拒）与测试行 7；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §3.1（数据模型 / 校验在命令层 :554）、§3.2（触发规则 :566-575）、
//     §3.3（草稿确认后生效 :582、暂停恢复 :583、手动执行 :584、试运行 :585、
//     删除走确认门 :586）、§3.4（执行结果 :590-595）、§3.5（暂停 / 恢复 /
//     补跑 :598-604）；总则 :29（歧义阶梯：缺字段追问一次、不猜值）、
//     :33（分层纪律）、:34（读盘分态）。
//
// 【定位（§2.4 / 需求稿 §9.3「同源落库」）】
//   · 对话工具（`agent/tools/scheduled_task_tools.dart`）与界面（步骤 8 的
//     中心页）**只调本层**；
//   · 校验只在命令层一份（[ScheduledTaskCommands.validate]）→ 两入口
//     **同因失败**（AUX-AC-31：同一非法输入，两个入口给同一个原因码）；
//   · 落库唯一入口 = `ScheduledTaskStore.mutate`（串行写队列 + 跨引擎事务，
//     见 `storage/scheduled_task_store.dart` 文件头）。
//   · 写动作全集：建（草稿 → 确认）、**编辑**（只改标题 / 触发规则 / 提醒内容
//     三项，设计 §3.3 :586）、暂停、恢复（含补跑确认）、手动执行、删除
//     （删除的确认门在界面层，本层只做「已确认后」的删）。
//
// 【本层不做的事（各自有唯一出处）】
//   · 「什么时候到点」= 纯函数 `nextScheduledRun`（`core_logic/scheduled_task/
//     next_scheduled_run.dart`；本层只转出结果，不另算第二套日历）；
//   · 「到点怎么办」= `notify/scheduled_task_engine.dart`（认领在前 / 发布在后的
//     发布门口径、三动作执行、执行结果写回）；本层的暂停 / 恢复 / 手动执行
//     **只转接**引擎入口，不复制它的逻辑；
//   · 用户文案（卡片摘要 / 字段行）在工具层拼，本层只回稳定原因码。
//
// 【草稿（设计 §3.3 :582「草稿进程内内存，不落库」）】
//   创建走「草稿 → 用户确认 → 生效」：[stageDraft] 把待建记录放进
//   `ScheduledTaskStore` 的进程内草稿表（不产生盘上键），确认后由
//   [commitDraft] 才写任务表；草稿键按**归一化后的创建意图**取指纹
//   （[scheduledTaskDraftKey]），同一句话重复解析不会漂移出第二个 id。
//
// 【校验口径（写侧唯一一份）】
//   · 标题：去首尾空白后 1–50 **码点**（`scheduledTaskValidateTitle`）；
//   · 触发规则：五档闭集 + `time` 严格 `HH:mm` + `weekday` 1–7 /
//     `month` 1–12 / `dayOfMonth` 1–31；缺必填子字段 → 缺口错误码
//     （`ScheduledTaskTrigger.errorCode`，追问层用）；`yearly` 的日号要在该月
//     真实存在（2 月 30 日 → `scheduled_task_day_of_month_invalid`）；
//   · 一次性任务（`repeat = none`）**表达不了未来日期**（步骤 2 文件头移交
//     命令层处置的缺口）：今天的时刻已过 → [errScheduledTaskOnceTimePassed]，
//     **不偷偷挪到明天、也不降级成每天**（总则 :29 不猜值）；对话里带了不是
//     今天的日期 → 工具层如实拒绝（[errScheduledTaskOnceDateUnsupported]，评审 C1）；
//     编辑时循环任务不能改成一次性（[errScheduledTaskRepeatToOnceUnsupported]，
//     评审 C3，见 [ScheduledTaskCommands.update]）；
//   · 动作：`actionKind` 必须在第一期三动作闭集内；`remind` 正文 ≤200 码点；
//     `create_todo` / `create_schedule` 必须有标题（待办 / 日程的标题）；
//     `create_todo` 的相对到期天数 `dueInDays` 在 0–3 且与 `dueDate` 二选一
//     （评审 C8：相对词按每次执行当天解析，由引擎落实际日期）；
//     `create_schedule` 的结束时刻必须有开始时刻可依附（同 `ScheduleCommands`
//     的 `end_time_without_start` 口径）。
//
// 【读侧】
//   [list] 是**活读**（每次现读盘）；读失败如实回 `ok: false` + 读态
//   （`corrupted` / `badVersion` / `ioError`），**不伪装成「没有任务」**。
//   [nextRunOf] 对已结束的一次性任务回「已执行完 / 已过期未执行」而不是时间
//   （[scheduledTaskOncePhaseOf]，评审 C2：按它自己的那一个执行点判）。
// ============================================================================

import '../../core_logic/core/core.dart' show coreNow;
import '../../core_logic/scheduled_task/next_scheduled_run.dart';
import '../../core_logic/scheduled_task/scheduled_task.dart';
import '../../core_logic/todo/todo.dart' show todoIsRealDate;
import '../../notify/scheduled_task_engine.dart'
    show
        ScheduledTaskDueRun,
        ScheduledTaskEngine,
        ScheduledTaskResumePreview,
        ScheduledTaskStatusChange,
        kScheduledTaskDueInDaysMax,
        scheduledTaskChangeAlreadyActive,
        scheduledTaskChangeAlreadyPaused,
        scheduledTaskChangeCatchUpAlreadyDone,
        scheduledTaskChangeCatchUpDone,
        scheduledTaskChangeCatchUpPending,
        scheduledTaskChangePaused,
        scheduledTaskChangeResumed,
        scheduledTaskWithinCatchUp;
import '../../storage/scheduled_task_store.dart';
import '../date_utils.dart' show parseIsoDate;
import '../json_utils.dart' show fingerprint;
import 'command_outcome.dart';

// ---------------------------------------------------------------------------
// 一、原因码（稳定码表；用户可读文案由各入口按同一码表渲染）
// ---------------------------------------------------------------------------

/// 原因码：动作类型不在第一期三动作闭集内。
const String errScheduledTaskActionKindInvalid =
    'scheduled_task_action_kind_invalid';

/// 原因码：动作版本号不认识（只认缺省与 [scheduledTaskCreateScheduleVersion]）。
const String errScheduledTaskActionVersionInvalid =
    'scheduled_task_action_version_invalid';

/// 原因码：`create_todo` / `create_schedule` 的动作缺标题。
const String errScheduledTaskActionTitleRequired =
    'scheduled_task_action_title_required';

/// 原因码：提醒正文超 200 码点。
const String errScheduledTaskActionBodyTooLong =
    'scheduled_task_action_body_too_long';

/// 原因码：日程地点超 100 码点。
const String errScheduledTaskActionLocationTooLong =
    'scheduled_task_action_location_too_long';

/// 原因码：日程结束时刻没有开始时刻可依附。
const String errScheduledTaskEndTimeWithoutStart =
    'scheduled_task_end_time_without_start';

/// 原因码：时刻有值但不是严格 `HH:mm`（写侧整次拒绝）。
const String errScheduledTaskTimeInvalid = 'scheduled_task_time_invalid';

/// 原因码：星期有值但不在 1–7。
const String errScheduledTaskWeekdayInvalid = 'scheduled_task_weekday_invalid';

/// 原因码：月份有值但不在 1–12。
const String errScheduledTaskMonthInvalid = 'scheduled_task_month_invalid';

/// 原因码：一次性任务今天的时刻已经过了（表达不了未来日期，不猜）。
const String errScheduledTaskOnceTimePassed = 'scheduled_task_once_time_passed';

/// 原因码：这条任务已暂停（手动执行拒绝；`pause` 语义见设计 §3.3 :583）。
const String errScheduledTaskPaused = 'scheduled_task_paused';

/// 原因码：执行引擎没接线（`pause` / `resume` / `run` 如实失败，不假装做过）。
const String errScheduledTaskEngineMissing =
    'scheduled_task_engine_unavailable';

/// 原因码：创建草稿不在了（进程内草稿随进程结束消失）。
const String errScheduledTaskDraftMissing = 'scheduled_task_draft_missing';

/// 原因码：确认单不是这张建任务卡签发的。
const String errScheduledTaskConfirmationInvalid =
    'scheduled_task_confirmation_invalid';

/// 原因码：一次性任务带了不是「今天」的执行日期（PA-2B 评审 C1）。
///
/// 触发规则没有日期字段，一次性任务只能表达「今天 HH:mm」；用户说的是
/// 「明天 9 点」时**不猜**成今天，也不偷偷改成每天——如实拒绝并说明替代做法。
const String errScheduledTaskOnceDateUnsupported =
    'scheduled_task_once_date_unsupported';

/// 原因码：一次性任务的执行日期写的是认不出的说法（不猜是哪天）。
const String errScheduledTaskOnceDateUnknown =
    'scheduled_task_once_date_unknown';

/// 原因码：把循环任务改成「只执行一次」不支持（评审 C3）。
const String errScheduledTaskRepeatToOnceUnsupported =
    'scheduled_task_repeat_to_once_unsupported';

/// 原因码：这条一次性任务已经结束，不能再改执行时刻（评审 C3）。
const String errScheduledTaskOnceFinished = 'scheduled_task_once_finished';

/// 原因码：`create_todo` 的相对到期天数不在 0–[kScheduledTaskDueInDaysMax]
/// （或同时给了绝对到期日）。
const String errScheduledTaskDueInDaysInvalid =
    'scheduled_task_due_in_days_invalid';

/// 原因码：循环任务的待办到期日给了没法按相对天数表达的词（评审 C8）。
const String errScheduledTaskDueRelativeUnsupported =
    'scheduled_task_due_relative_unsupported';

/// 读侧原因码：一次性任务**已执行完**（它自己的那一个执行点执行过）。
const String scheduledTaskOnceExecuted = 'scheduled_task_once_executed';

/// 读侧原因码：一次性任务**已过期未执行**（过了补发窗口仍没执行，不会再执行）。
const String scheduledTaskOnceExpired = 'scheduled_task_once_expired';

/// 读侧原因码：一次性任务的执行点**已经过了、但还在补发窗口内**（评审 C9）。
///
/// 下一次扫描会补发这一次（引擎按「水位 < 执行点」判到期），所以读侧不能写
/// 「算不出来 / no_future」（那与事实相反、还会把内部原因码暴露给用户）：
/// 中心页 / query / 今日页按这个码给出「某日 HH:mm（等下一次打开应用或后台
/// 扫描时补发）」。
const String scheduledTaskOnceAwaitingScan =
    'scheduled_task_once_awaiting_scan';

/// 日程地点码点上限（与 `ScheduleCommands` 的 `kScheduleLocationMaxCodePoints`
/// 同值；命令层之间不互相 import，此处字面复述）。
const int kScheduledTaskLocationMaxCodePoints = 100;

// ---------------------------------------------------------------------------
// 二、结果形状
// ---------------------------------------------------------------------------

/// 一次性任务（`repeat = none`）在读侧的阶段（PA-2B 评审 C2）。
enum ScheduledTaskOncePhase {
  /// 还没结束：执行点没到，或到了还在补发窗口内（含暂停中）。
  pending,

  /// 它自己的那一个执行点执行过（到点执行 / 补跑 / 到点后手动执行）。
  executed,

  /// 执行点已经处理掉但没执行，或过了补发窗口仍没执行——不会再执行。
  expired,
}

/// 一次性任务现在处于哪个阶段（评审 C2 / C3：按**它自己的那一个执行点**判，
/// 不按「有没有任意一次 `lastRunAt`」判）。
///
/// · 不是一次性任务 → [ScheduledTaskOncePhase.pending]（对循环任务没有意义）；
/// · 执行点算不出（墙钟在该时区不存在）→ `pending`（读侧另行显示算不出的原因）；
/// · `executed` = 上次执行时刻不早于执行点（到点执行 / 补跑 / 到点后手动执行；
///   **到点前**的手动执行不算——那次 `lastRunAt` 早于执行点，到点仍会执行）；
/// · `expired` = 没执行过，但执行点已被处理掉（已消费水位不早于它：超窗留痕 /
///   恢复时不补跑），或执行点所在本地日已超出补发窗口（[scheduledTaskWithinCatchUp]）；
/// · 暂停中的任务不算过期（仍按「已暂停 / 暂停期间错过」展示，恢复时再问补跑）。
ScheduledTaskOncePhase scheduledTaskOncePhaseOf(
  ScheduledTaskRecord record, {
  required int nowMs,
  required ScheduledTaskZone zone,
}) {
  if (record.trigger.repeat != scheduledTaskRepeatNone) {
    return ScheduledTaskOncePhase.pending;
  }
  final point = scheduledTaskOncePointMs(
    trigger: record.trigger,
    createdAtMs: record.createdAt,
    zone: zone,
  );
  if (point == null) return ScheduledTaskOncePhase.pending;
  final lastRunAt = record.lastRunAt;
  if (lastRunAt != null && lastRunAt >= point) {
    return ScheduledTaskOncePhase.executed;
  }
  if (record.consumedThroughMs >= point) {
    return ScheduledTaskOncePhase.expired;
  }
  if (!record.isActive || point > nowMs) return ScheduledTaskOncePhase.pending;
  final executionDateKey = zone.localDateKey(point);
  final scanDateKey = zone.localDateKey(nowMs);
  if (!todoIsRealDate(executionDateKey) || !todoIsRealDate(scanDateKey)) {
    return ScheduledTaskOncePhase.pending;
  }
  return scheduledTaskWithinCatchUp(
        executionDateKey: executionDateKey,
        scanDateKey: scanDateKey,
      )
      ? ScheduledTaskOncePhase.pending
      : ScheduledTaskOncePhase.expired;
}

/// 读侧原因码是不是「一次性任务已结束」（已执行完 / 已过期）。
bool scheduledTaskIsOnceTerminal(String? reasonCode) =>
    reasonCode == scheduledTaskOnceExecuted ||
    reasonCode == scheduledTaskOnceExpired;

/// 一次「读全部任务」的结果（读失败不与「没有任务」混同）。
class ScheduledTaskListResult {
  /// 构造。
  const ScheduledTaskListResult({
    required this.ok,
    this.tasks = const <ScheduledTaskRecord>[],
    this.state = '',
  });

  /// 是否读出来了。
  final bool ok;

  /// 任务（`ok == false` 时为空）。
  final List<ScheduledTaskRecord> tasks;

  /// 读态（`ok == false` 时 = `corrupted` / `badVersion` / `ioError`）。
  final String state;
}

/// 一次「暂停 / 恢复 / 补跑确认 / 手动执行」的结果。
///
/// [state] = 引擎裁决字符串（`scheduledTaskChange*` / `scheduledTaskRun*`）；
/// [ok] = 这一次**是否真的完成了**（补跑失败、手动执行失败都是 `false`，
/// 但 [state] 仍如实保留引擎裁决，卡片据此写清「恢复成功、补跑失败」这类复合态）。
class ScheduledTaskChangeResult {
  /// 构造。
  const ScheduledTaskChangeResult({
    required this.ok,
    required this.state,
    required this.taskId,
    this.reason,
    this.missedCount = 0,
    this.catchUpPointMs,
    this.confirmationId,
    this.run,
  });

  /// 引擎没接线时的失败结果。
  const ScheduledTaskChangeResult.engineMissing(this.taskId)
    : ok = false,
      state = errScheduledTaskEngineMissing,
      reason = errScheduledTaskEngineMissing,
      missedCount = 0,
      catchUpPointMs = null,
      confirmationId = null,
      run = null;

  /// 是否真的完成。
  final bool ok;

  /// 引擎裁决。
  final String state;

  /// 任务 id（引擎没接线时 = 请求的 id）。
  final String taskId;

  /// 失败 / 拒绝原因（原因码或原因原文；null = 无）。
  final String? reason;

  /// 暂停期间错过次数（引擎回算后的值）。
  final int missedCount;

  /// 要补跑的那一个执行点（毫秒）。
  final int? catchUpPointMs;

  /// 补跑确认单 id（对话内恢复且有错过时非空）。
  final String? confirmationId;

  /// 手动执行 / 补跑的逐条裁决（引擎原样返回）。
  final ScheduledTaskDueRun? run;
}

// ---------------------------------------------------------------------------
// 三、命令层
// ---------------------------------------------------------------------------

/// 定时任务域命令层（唯一落库入口；校验只有一份）。
class ScheduledTaskCommands {
  /// 构造命令层。
  ///
  /// [engine]：执行引擎（暂停 / 恢复 / 补跑确认 / 手动执行的真实语义都在那里）。
  /// null = 本服务包没接引擎 → 那几个动作如实失败（[errScheduledTaskEngineMissing]），
  /// **不降级成「假装做过」**。
  /// [engineFactory]：延迟构建引擎（生产装配用：真实时区初始化是异步的）。
  /// [zone]：下次执行时间的读侧投影用它（默认设备本地时区；单测注入固定偏移）。
  /// [nowMs]：受控时钟（默认 `coreNow`；单测注入）。
  ScheduledTaskCommands(
    this.store, {
    this.engine,
    this.engineFactory,
    ScheduledTaskZone? zone,
    int Function()? nowMs,
  }) : zone = zone ?? const DeviceLocalTaskZone(),
       nowMs = nowMs ?? _coreNowMs;

  /// 定时任务独立键存储层。
  final ScheduledTaskStore store;

  /// 执行引擎（可空：见构造参数说明）。
  final ScheduledTaskEngine? engine;

  /// 延迟构建引擎的工厂（可空；与 [engine] 二选一）。
  final Future<ScheduledTaskEngine?> Function()? engineFactory;

  /// 墙钟 ↔ 瞬间的唯一出口（读侧投影用）。
  final ScheduledTaskZone zone;

  /// 受控时钟（毫秒）。
  final int Function() nowMs;

  /// 已解析出的引擎（[engineFactory] 只跑一次）。
  ScheduledTaskEngine? _resolvedEngine;

  /// 取引擎（没接线 → null；工厂抛错 → null，调用方如实失败）。
  Future<ScheduledTaskEngine?> engineOrNull() async {
    final direct = engine;
    if (direct != null) return direct;
    final resolved = _resolvedEngine;
    if (resolved != null) return resolved;
    final factory = engineFactory;
    if (factory == null) return null;
    try {
      final built = await factory();
      _resolvedEngine = built;
      return built;
    } on Object {
      return null;
    }
  }

  // ── 读侧 ────────────────────────────────────────────────────────────────

  /// 活读全部任务（读失败如实回 `ok: false` + 读态，不伪装空表）。
  Future<ScheduledTaskListResult> list() async {
    final state = await store.loadState();
    if (ScheduledTaskStore.isReadError(state.state)) {
      return ScheduledTaskListResult(ok: false, state: state.state);
    }
    return ScheduledTaskListResult(ok: true, tasks: state.tasks);
  }

  /// 下一次执行时间（**读侧投影**：按触发规则现算，不落盘、不缓存）。
  ///
  /// 算不出来 → `NextScheduledRun.isUncomputable` + 原因码（不伪装成 0 /
  /// 今天 00:00）。一次性任务（`repeat = none`）：
  /// · 已经结束（已执行完 / 已过期）→ 算不出来 +
  ///   [scheduledTaskOnceExecuted] / [scheduledTaskOnceExpired]（评审 C2）；
  /// · 执行点已过、但仍在补发窗口内 → 算不出来 +
  ///   [scheduledTaskOnceAwaitingScan]（评审 C9：下一次扫描会补发，不能写
  ///   「没有下一次」）。
  NextScheduledRun nextRunOf(ScheduledTaskRecord record) {
    final now = nowMs();
    if (record.trigger.repeat == scheduledTaskRepeatNone) {
      switch (scheduledTaskOncePhaseOf(record, nowMs: now, zone: zone)) {
        case ScheduledTaskOncePhase.executed:
          return const NextScheduledRun.uncomputable(scheduledTaskOnceExecuted);
        case ScheduledTaskOncePhase.expired:
          return const NextScheduledRun.uncomputable(scheduledTaskOnceExpired);
        case ScheduledTaskOncePhase.pending:
          final point = scheduledTaskOncePointMs(
            trigger: record.trigger,
            createdAtMs: record.createdAt,
            zone: zone,
          );
          if (record.isPaused && point != null) {
            return NextScheduledRun.at(point);
          }
          if (point != null && point <= now) {
            final executionDateKey = zone.localDateKey(point);
            final scanDateKey = zone.localDateKey(now);
            if (todoIsRealDate(executionDateKey) &&
                todoIsRealDate(scanDateKey) &&
                scheduledTaskWithinCatchUp(
                  executionDateKey: executionDateKey,
                  scanDateKey: scanDateKey,
                )) {
              return const NextScheduledRun.uncomputable(
                scheduledTaskOnceAwaitingScan,
              );
            }
          }
          break;
      }
    }
    return nextScheduledRun(trigger: record.trigger, nowMs: now, zone: zone);
  }

  /// 这条一次性任务在读侧的阶段（见 [scheduledTaskOncePhaseOf]；循环任务恒为
  /// [ScheduledTaskOncePhase.pending]）。
  ScheduledTaskOncePhase oncePhaseOf(ScheduledTaskRecord record) =>
      scheduledTaskOncePhaseOf(record, nowMs: nowMs(), zone: zone);

  /// 这条任务是否已经结束（一次性任务已执行完 / 已过期，不会再执行）。
  bool isOnceTerminal(ScheduledTaskRecord record) =>
      oncePhaseOf(record) != ScheduledTaskOncePhase.pending;

  // ── 写侧：建（草稿 → 确认 → 生效）────────────────────────────────────────

  /// 写侧校验（**唯一一份**）：返回稳定原因码；通过返回 null。
  ///
  /// 对话工具与界面两个入口都走这里 → 同一非法输入给同一个原因码。
  ///
  /// [enforceOnceTime]：一次性任务（`repeat = none`）的「今天的时刻已经过了」
  /// 只在**创建**时拦（新任务永远等不到那个点，建了也执行不了）。**编辑既有
  /// 任务时为 false**：改标题 / 提醒内容不该被一个已过去的时刻绑死；改时刻时
  /// 仍按真实规则校验（改成还没到的时刻可通过）。已过时刻的既有任务在任务行
  /// 上如实显示「算不出来（原因）」，不伪装成有下次执行。
  String? validate(ScheduledTaskRecord record, {bool enforceOnceTime = true}) {
    final titleError = scheduledTaskValidateTitle(record.title);
    if (titleError != null) return titleError;
    final triggerError = record.trigger.errorCode;
    if (triggerError != null) return triggerError;
    // 单字段「有值但越界」在工具层已按字段拒过；这里再守一次落库形状
    // （界面入口直接构记录时同样拦住，不靠调用方自觉）。
    final trigger = record.trigger;
    if (trigger.time != null &&
        scheduledTaskNormalizeTime(trigger.time) == null) {
      return errScheduledTaskTimeInvalid;
    }
    if (trigger.weekday != null &&
        scheduledTaskNormalizeWeekday(trigger.weekday) == null) {
      return errScheduledTaskWeekdayInvalid;
    }
    if (trigger.month != null &&
        scheduledTaskNormalizeMonth(trigger.month) == null) {
      return errScheduledTaskMonthInvalid;
    }
    if (trigger.dayOfMonth != null &&
        scheduledTaskNormalizeDayOfMonth(trigger.dayOfMonth) == null) {
      return scheduledTaskErrorDayOfMonthInvalid;
    }
    if (!record.isActionSupported) return errScheduledTaskActionKindInvalid;
    final actionError = _validateAction(record);
    if (actionError != null) return actionError;
    if (trigger.onceDate != null && !todoIsRealDate(trigger.onceDate)) {
      return errScheduledTaskOnceDateUnknown;
    }
    if (enforceOnceTime && record.trigger.repeat == scheduledTaskRepeatNone) {
      final point = scheduledTaskOncePointMs(
        trigger: trigger,
        createdAtMs: record.createdAt,
        zone: zone,
      );
      if (point != null && point <= nowMs()) {
        return errScheduledTaskOnceTimePassed;
      }
      final next = nextRunOf(record);
      if (next.isUncomputable) {
        return next.reasonCode == scheduledTaskNextRunNoFuture ||
                next.reasonCode == scheduledTaskOnceExpired ||
                // 执行点已过但还在补发窗口内（评审 C9）同样不能新建：新任务
                // 建完就会立刻「等待补发」，等于按一个已过去的时刻建任务。
                next.reasonCode == scheduledTaskOnceAwaitingScan
            ? errScheduledTaskOnceTimePassed
            : next.reasonCode;
      }
    }
    return null;
  }

  /// 建任务草稿（**只写进程内草稿、不落库、不发提醒**；设计 §3.3 :582）。
  ///
  /// 同一 [draftKey] 已有草稿 → 保留首份、返回 false（同一句话重复解析时
  /// 记录 id 不漂移）。
  bool stageDraft(String draftKey, ScheduledTaskRecord record) {
    if (store.getDraft(draftKey) is ScheduledTaskRecord) return false;
    store.setDraft(draftKey, record);
    return true;
  }

  /// 取草稿（没有 → null）。
  ScheduledTaskRecord? draftOf(String draftKey) {
    final value = store.getDraft(draftKey);
    return value is ScheduledTaskRecord ? value : null;
  }

  /// 丢掉一份草稿（取消确认 / 建成功后）。
  void dropDraft(String draftKey) => store.deleteDraft(draftKey);

  /// 提交草稿：校验 → 落库 → 删草稿（确认后才走到这里）。
  Future<CommandOutcome> commitDraft(String draftKey) async {
    final draft = draftOf(draftKey);
    if (draft == null) {
      return CommandOutcome.failOf(errScheduledTaskDraftMissing);
    }
    final outcome = await add(draft);
    if (outcome.ok) dropDraft(draftKey);
    return outcome;
  }

  /// 直接建一条任务（**已确认**；校验通过才写）。
  ///
  /// 同 id 已在表里 → 幂等返回（不产生第二条）。
  Future<CommandOutcome> add(ScheduledTaskRecord record) async {
    final failure = validate(record);
    if (failure != null) return CommandOutcome.failOf(failure);
    final result = await store.mutate((List<ScheduledTaskRecord> tasks) {
      if (tasks.any((ScheduledTaskRecord t) => t.id == record.id)) {
        return tasks;
      }
      return <ScheduledTaskRecord>[...tasks, record];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{'task': record.toMap()});
  }

  // ── 写侧：编辑（界面入口；只改三项，设计 §3.3 :586）─────────────────────

  /// 编辑一条任务：**只改标题 / 触发规则 / 提醒内容三项**（设计 §3.3 :586）。
  ///
  /// · 参数传 null = 这一项不变；`actionKind` / `status` / `id` / `createdAt` /
  ///   `lastRunAt` / `lastResult` / `lastError` / `missedCount` **一律不动**
  ///   （编辑三项之外的字段不开放，也不因编辑被清空）；
  /// · 触发规则改了**不用写下次执行时间**：`nextRunAt` 是读侧投影
  ///   （[nextRunOf] 按新规则现算，设计 §3.1 :559）；
  /// · 校验仍只有一份（[validate]）→ 与对话入口**同因失败**；
  /// · `updatedAt`（revision）：**生效中的任务**改写为编辑时刻（引擎按它做读后
  ///   复核）；**暂停中的任务保留原值**（不改暂停窗口的口径）；
  /// · **已消费水位**（`consumedThrough`，评审 C4）与 revision 是两个字段：
  ///   只改标题 / 提醒内容、或改的是暂停中的任务 → 水位**不动**（到点后还没被
  ///   扫描处理的那一次不会因为编辑而消失，下一次扫描照常执行）；只有**生效中
  ///   的任务改了触发规则**才把水位抬到编辑时刻（新规则从改动时刻起算，不回头
  ///   执行改动前旧规则的点）；
  /// · 改触发规则的三条拒绝（评审 C3；都不写盘）：
  ///   - 循环任务改成 `none` → [errScheduledTaskRepeatToOnceUnsupported]（一次性
  ///     任务的执行日 = 创建当天，对早已创建的任务那个点已经过去，保存后它会
  ///     立刻永久停摆；要一次性任务请删掉重建）；
  ///   - 已结束的一次性任务改时刻 → [errScheduledTaskOnceFinished]；
  ///   - 一次性任务的新执行点不晚于现在 → [errScheduledTaskOnceTimePassed]。
  Future<CommandOutcome> update(
    String taskId, {
    String? title,
    ScheduledTaskTrigger? trigger,
    Map<String, dynamic>? action,
    String? actionKind,
    bool? enabled,
  }) async {
    if (taskId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final read = await store.loadState();
    if (ScheduledTaskStore.isReadError(read.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    ScheduledTaskRecord? current;
    for (final task in read.tasks) {
      if (task.id == taskId) {
        current = task;
        break;
      }
    }
    if (current == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (taskId.startsWith('follow-')) {
      if (current.action['response'] != null || current.lastRunAt != null) {
        return CommandOutcome.failOf(errScheduledTaskOnceFinished);
      }
      if (trigger != null &&
              (trigger.repeat != scheduledTaskRepeatNone ||
                  trigger.onceDate == null) ||
          actionKind != null && actionKind != scheduledTaskActionRemind) {
        return CommandOutcome.failOf(errScheduledTaskRepeatToOnceUnsupported);
      }
    }
    final editAtMs = nowMs();
    if (trigger != null && trigger != current.trigger) {
      if (current.trigger.repeat != scheduledTaskRepeatNone &&
          trigger.repeat == scheduledTaskRepeatNone &&
          trigger.onceDate == null) {
        return CommandOutcome.failOf(errScheduledTaskRepeatToOnceUnsupported);
      }
      if (trigger.repeat == scheduledTaskRepeatNone) {
        if (current.trigger.repeat == scheduledTaskRepeatNone &&
            oncePhaseOf(current) != ScheduledTaskOncePhase.pending) {
          return CommandOutcome.failOf(errScheduledTaskOnceFinished);
        }
        if (trigger.errorCode == null) {
          // 一次性任务的执行点 = 创建日的那一个时刻：必须还在未来，改完才等得到。
          final point = scheduledTaskOncePointMs(
            trigger: trigger,
            createdAtMs: current.createdAt,
            zone: zone,
          );
          if (point == null || point <= editAtMs) {
            return CommandOutcome.failOf(errScheduledTaskOnceTimePassed);
          }
        }
      }
    }
    // 校验在写前一次（与对话入口同一份 `validate`）；写进事务里再按最新一条
    // 套字段，避免用旧读覆盖引擎刚写回的 `lastRunAt` / `lastResult`。
    final candidate = current.copyWith(
      title: title,
      trigger: trigger,
      action: action,
      actionKind: actionKind,
    );
    final problem = validate(candidate, enforceOnceTime: false);
    if (problem != null) return CommandOutcome.failOf(problem);

    final result = await store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == taskId);
      if (idx < 0) return null;
      final live = tasks[idx];
      if (taskId.startsWith('follow-') &&
          (live.updatedAt != current!.updatedAt ||
              live.action['response'] != null ||
              live.lastRunAt != null)) {
        return null;
      }
      final next = List<ScheduledTaskRecord>.of(tasks);
      // 水位：只有「生效中的任务改了触发规则」才抬到编辑时刻；其余编辑不动
      // （`copyWith` 把改动前的水位显式落下，评审 C4）。
      final raiseWatermark =
          !live.isPaused && trigger != null && trigger != live.trigger;
      next[idx] = live.copyWith(
        title: title,
        trigger: trigger,
        action: action,
        actionKind: actionKind,
        status: enabled == false ? scheduledTaskStatusPaused : null,
        // 暂停中保留 updatedAt（见方法说明）；生效中抬到编辑时刻。
        updatedAt: live.isPaused ? null : editAtMs,
        consumedThrough: raiseWatermark ? editAtMs : null,
      );
      return next;
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'taskId': taskId,
      'trigger': (trigger ?? current.trigger).toMap(),
    });
  }

  // ── 写侧：暂停 / 恢复 / 补跑确认 / 手动执行（只转接引擎）────────────────

  /// **恢复前的只读预览**（中心页弹窗用：先问「补跑吗」，再带答案调 [resume]）。
  ///
  /// 只读：不写盘、不发通知、不改状态。引擎在本方法里回算暂停区间内错过的
  /// 执行点，并回答「要不要问补跑」（[ScheduledTaskResumePreview.asksCatchUp]）。
  /// ⚠️ 中心页**不要**先调 [resume] 拿 `catchUpPending` 再弹窗——那时任务
  ///   已经恢复，第二次调用只会得到 `alreadyActive`、不会补跑（引擎
  ///   `resumeTask` 的 `catchUp` 说明）。
  Future<ScheduledTaskResumePreview> previewResume(String taskId) async {
    final target = await engineOrNull();
    if (target == null) {
      return ScheduledTaskResumePreview(
        state: errScheduledTaskEngineMissing,
        taskId: taskId,
      );
    }
    return target.previewResume(taskId: taskId);
  }

  /// 暂停一条任务（到点不执行、只记错过；设计 §3.3 :583、§3.5）。
  Future<ScheduledTaskChangeResult> pause(
    String taskId, {
    ScheduledTaskRecord? expected,
  }) async {
    final target = await engineOrNull();
    if (target == null) return ScheduledTaskChangeResult.engineMissing(taskId);
    return _changeResult(
      await target.pauseTask(taskId: taskId, expected: expected),
    );
  }

  /// 恢复一条任务。
  ///
  /// [catchUp] 语义照引擎：`null` = 对话内首轮（有错过时签一张补跑确认单）、
  /// `true` / `false` = 中心页弹窗已给出答案（补跑 / 不补跑）。
  Future<ScheduledTaskChangeResult> resume(
    String taskId, {
    bool? catchUp,
    ScheduledTaskRecord? expected,
  }) async {
    final target = await engineOrNull();
    if (target == null) return ScheduledTaskChangeResult.engineMissing(taskId);
    return _changeResult(
      await target.resumeTask(
        taskId: taskId,
        catchUp: catchUp,
        expected: expected,
      ),
    );
  }

  /// 确认补跑一次（确认卡事件带来的 confirmationId；凭证复核在引擎里）。
  Future<ScheduledTaskChangeResult> confirmResume(
    String taskId,
    String confirmationId, {
    ScheduledTaskRecord? expected,
  }) async {
    final target = await engineOrNull();
    if (target == null) return ScheduledTaskChangeResult.engineMissing(taskId);
    return _changeResult(
      await target.confirmResumeCatchUp(
        expected: expected,
        taskId: taskId,
        confirmationId: confirmationId,
      ),
    );
  }

  /// 手动执行一次（真发提醒 / 真建待办 / 真建日程，并写执行结果）。
  ///
  /// 不改变 `nextRunAt`（读侧投影仍按触发规则算，设计 §3.3 :584）。
  Future<ScheduledTaskChangeResult> runNow(
    String taskId, {
    ScheduledTaskRecord? expected,
  }) async {
    final target = await engineOrNull();
    if (target == null) return ScheduledTaskChangeResult.engineMissing(taskId);
    final run = await target.runTaskNow(taskId: taskId, expected: expected);
    return ScheduledTaskChangeResult(
      ok: run.isExecuted,
      state: run.verdict,
      taskId: run.taskId,
      reason: run.reason,
      catchUpPointMs: run.executionPointMs,
      run: run,
    );
  }

  // ── 写侧：删除（界面确认门在上层；§3.3 :586）───────────────────────────

  /// 删除一条任务（**确认门在入口层**：无 agent 工具，界面确认后才调本方法）。
  Future<CommandOutcome> delete(String taskId) async {
    if (taskId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == taskId);
      if (idx < 0) return null;
      return <ScheduledTaskRecord>[
        ...tasks.sublist(0, idx),
        ...tasks.sublist(idx + 1),
      ];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'deletedId': taskId});
  }

  // ── 内部 ────────────────────────────────────────────────────────────────

  /// 动作内容校验（按动作类型各管各的字段；形状不对整次拒绝）。
  String? _validateAction(ScheduledTaskRecord record) {
    final action = record.action;
    switch (record.actionKind) {
      case scheduledTaskActionRemind:
        final title = action['title'];
        if (title != null) {
          if (title is! String) return scheduledTaskErrorTitleEmpty;
          if (title.trim().isEmpty) return scheduledTaskErrorTitleEmpty;
          if (title.trim().runes.length > scheduledTaskTitleMaxCodePoints) {
            return scheduledTaskErrorTitleTooLong;
          }
        }
        final body = action['body'];
        if (body != null) {
          if (body is! String) return errScheduledTaskActionBodyTooLong;
          if (body.runes.length > scheduledTaskBodyMaxCodePoints) {
            return errScheduledTaskActionBodyTooLong;
          }
        }
        return null;
      case scheduledTaskActionCreateTodo:
        final title = action['title'];
        if (title is! String || title.trim().isEmpty) {
          return errScheduledTaskActionTitleRequired;
        }
        if (title.trim().runes.length > scheduledTaskTitleMaxCodePoints) {
          return scheduledTaskErrorTitleTooLong;
        }
        final body = action['body'];
        if (body != null &&
            (body is! String ||
                body.runes.length > scheduledTaskBodyMaxCodePoints)) {
          return errScheduledTaskActionBodyTooLong;
        }
        final dueDate = action['dueDate'];
        if (dueDate != null) {
          if (dueDate is! String || parseIsoDate(dueDate) == null) {
            return errScheduledTaskTimeInvalid;
          }
        }
        // 相对到期天数（评审 C8）：循环任务说「明天」按每次执行当天解析；
        // 与绝对到期日二选一，范围 0–kScheduledTaskDueInDaysMax。
        final dueInDays = action['dueInDays'];
        if (dueInDays != null) {
          if (dueInDays is! int ||
              dueInDays < 0 ||
              dueInDays > kScheduledTaskDueInDaysMax ||
              dueDate != null) {
            return errScheduledTaskDueInDaysInvalid;
          }
        }
        return null;
      case scheduledTaskActionCreateSchedule:
        final title = action['title'];
        if (title is! String || title.trim().isEmpty) {
          return errScheduledTaskActionTitleRequired;
        }
        if (title.trim().runes.length > scheduledTaskTitleMaxCodePoints) {
          return scheduledTaskErrorTitleTooLong;
        }
        // 版本标记：缺省 = 旧记录（按原起止解释）；只认新语义那一档。
        final version = action[scheduledTaskActionVersionKey];
        if (version != null && version != scheduledTaskCreateScheduleVersion) {
          return errScheduledTaskActionVersionInvalid;
        }
        if (version == scheduledTaskCreateScheduleVersion) {
          // 新语义：开始 = 触发时刻、固定时长，`body` 进日程备注
          //（200 码点上限与提醒正文同口径）；起止字段不再使用。
          final body = action['body'];
          if (body != null) {
            if (body is! String) return errScheduledTaskActionBodyTooLong;
            if (body.runes.length > scheduledTaskBodyMaxCodePoints) {
              return errScheduledTaskActionBodyTooLong;
            }
          }
          return null;
        }
        final startTime = action['startTime'];
        final endTime = action['endTime'];
        if (startTime != null &&
            scheduledTaskNormalizeTime(startTime) == null) {
          return errScheduledTaskTimeInvalid;
        }
        if (endTime != null) {
          if (scheduledTaskNormalizeTime(endTime) == null) {
            return errScheduledTaskTimeInvalid;
          }
          // 结束时刻要有开始时刻可依附（与 `ScheduleCommands` 同口径）。
          if (startTime == null) return errScheduledTaskEndTimeWithoutStart;
        }
        final location = action['location'];
        if (location != null) {
          if (location is! String) {
            return errScheduledTaskActionLocationTooLong;
          }
          if (location.trim().runes.length >
              kScheduledTaskLocationMaxCodePoints) {
            return errScheduledTaskActionLocationTooLong;
          }
        }
        return null;
      default:
        return errScheduledTaskActionKindInvalid;
    }
  }

  /// 状态变更裁决 → 命令结果（成功态带上引擎的裁决，工具层据此出卡）。
  ScheduledTaskChangeResult _changeResult(ScheduledTaskStatusChange change) {
    final state = change.state;
    final ok =
        state == scheduledTaskChangePaused ||
        state == scheduledTaskChangeResumed ||
        state == scheduledTaskChangeAlreadyPaused ||
        state == scheduledTaskChangeAlreadyActive ||
        state == scheduledTaskChangeCatchUpPending ||
        state == scheduledTaskChangeCatchUpDone ||
        state == scheduledTaskChangeCatchUpAlreadyDone;
    return ScheduledTaskChangeResult(
      ok: ok,
      state: state,
      taskId: change.taskId,
      reason: change.reason,
      missedCount: change.missedCount,
      catchUpPointMs: change.catchUpPointMs,
      confirmationId: change.confirmationId,
      run: change.run,
    );
  }
}

/// 建任务草稿键：按**归一化后的创建意图**取指纹（同一句话重复解析 → 同一格）。
String scheduledTaskDraftKey(Map<String, Object?> intent) =>
    'scheduled_task.add:${fingerprint(intent)}';

/// 存储层 reason → 命令层原因码（稳定码表）。
String _saveReasonOf(String? reason) {
  switch (reason) {
    case 'readFailed':
      return CommandOutcome.reasonReadFailed;
    case 'saveFailed':
      return CommandOutcome.reasonSaveFailed;
    default:
      return CommandOutcome.reasonSaveFailed;
  }
}

/// 默认时钟（毫秒）。
int _coreNowMs() => coreNow().millisecondsSinceEpoch;
