// ============================================================================
// agent/tools/scheduled_task_tools.dart —— P1-C 定时任务工具族（PA-2B 步骤 7）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §2「新增」表（5 个工具 spec 与执行）、§3 步骤 7（:109）、§4 测试行 7（:133）、
//     §5 纪律 #1 / #2 / #3（创建确认 / 试运行只算不执行 / 暂停与恢复）；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §2 :540-545（任务中心 / 执行全走本地规则）、§3.1 :551-564
//     （字段表 / 三动作 / 执行结果字段）、§3.2 :566-575（触发规则五档 +
//     时刻 / 星期 / 日号）、§3.3 :578-586（列表 / 创建草稿 / 暂停恢复 /
//     手动执行 / 试运行）、§3.4 :590-595（失败不重试）、§3.5 :598-604
//     （暂停期间错过与补跑询问）、§8 :646-654（5 个工具清单 / 试运行并入
//     query.dryRun）；总则 :29（歧义阶梯：缺字段追问一次、不猜值）、
//     :33（分层纪律）、:34（读盘分态）。
//
// 【五个工具（§8 :656-664）】
//   · `scheduled_task.add`   —— 写；解析成**草稿**，用户确认后才落库
//                               （确认前只写进程内草稿、不发提醒）；
//   · `scheduled_task.query` —— 读；**活读**任务列表 + 下次执行时间；
//                               `dryRun = true` = 试运行（只算下次时间 + 预览
//                               内容，不发提醒、不改 `lastRunAt` / `lastResult`）；
//   · `scheduled_task.pause` —— 写；暂停（到点不执行、只记错过）；
//   · `scheduled_task.resume`—— 写；恢复（有错过时先出**确认卡**问一次要不要
//                               补跑，确认凭证只认确认卡事件）；
//   · `scheduled_task.run`   —— 写；手动执行一次（真发提醒 / 真建待办 / 真建
//                               日程，并写执行结果；**不改变 `nextRunAt`**——还没
//                               到点的那一次到点照常，已过点未执行的那一次算这次
//                               做过、不再补发）。
//   删除**没有** agent 工具（§1 不做项 5 / §9-C6）：只在界面上走确认门。
//
// 【本文件的边界（分层）】
//   · 解析与追问在这里（`normalizeTimeArg` + PA-1A 中文时刻解析器
//     `normalizeChineseTimeArg`，`agent/tools/date_arg.dart`）；
//   · 校验唯一一份在命令层（`agent/commands/scheduled_task_commands.dart`
//     的 `validate`）；写入只经命令层；
//   · 到点 / 手动执行的语义全在 `notify/scheduled_task_engine.dart`；
//   · 本文件只拼卡片文案、不碰存储、不取系统时钟（时钟由命令层注入）。
//
// 【时刻口径（§3.2 :571）】
//   · 先数字形 `normalizeTimeArg`（`7:00` → `07:00`，老 LLM 翻译路径）；
//   · 再中文形 `normalizeChineseTimeArg`（「下午三点」→ `15:00`）；
//   · 都认不出 → **有值即拒绝**（[errScheduledTaskTimeInvalid]），缺失才追问；
//     「不猜上下午 / 不猜时刻」是总则 :29 的硬要求。
//   中文午夜零点（「晚上十二点」）的跨天语义在一次性任务上等于「明天 00:00」，
//   而一次性任务表达不了未来日期 → 命令层按 [errScheduledTaskOnceTimePassed]
//   如实拒绝，不静默挪日期（步骤 2 文件头移交命令层的缺口）。
//   用户说了别的日期（`onceDate`：明天 / 下周一 / 具体日期）→ 同样如实拒绝
//   （[errScheduledTaskOnceDateUnsupported]，不猜成今天、不偷偷改成每天）；
//   确认卡写明「一次性任务只能在今天执行」（PA-2B 评审 C1）。
//
// 【用户可见的两句披露（评审 C5；唯一出处在引擎）】系统边界
//   `kScheduledTaskBoundaryNote`（关机 / 强停后到点不执行）与执行时机
//   `kScheduledTaskTimingNote`（到点后等下一次打开应用或后台扫描，不保证准点）：
//   确认卡 / 建成功卡 / 列表卡 / 手动执行卡都带，不各写各的，也不写「应用没
//   运行时到点不会执行」（后台扫描仍会执行，那句话与事实相反）。
//
// 【一次性任务的读侧（评审 C2 / C3）】已执行完 / 已过期未执行的一次性任务由
//   命令层 `nextRunOf` 回原因码（不是时间）；列表默认不列（报「已结束 N 条」），
//   点名查看时状态写「已执行完 / 已过期未执行」，不再冒充「生效中 + 下次执行」。
//
// 【卡片模块归属】用既有闭集 `CardModule.schedule`（日历图标 / 「日程」）：
//   不新增枚举值 —— 新增 `CardModule` 值会让 `chat/widgets/result_card.dart`
//   等处的穷尽 switch 编译不过，属步骤 8 之外的界面改动（见交接说明）。
// ============================================================================

import '../../core_logic/rule/rule_todo.dart' show kDayOffsets;
import '../../core_logic/scheduled_task/next_scheduled_run.dart';
import '../../core_logic/scheduled_task/scheduled_task.dart';
import '../../notify/scheduled_task_engine.dart'
    show
        kScheduledTaskBoundaryNote,
        kScheduledTaskDueInDaysMax,
        kScheduledTaskErrorActionUnsupported,
        kScheduledTaskErrorClaimPending,
        kScheduledTaskErrorPublishFailed,
        kScheduledTaskTimingNote,
        kScheduledTaskTimingShort,
        scheduledTaskActionTitleOf,
        scheduledTaskChangeAlreadyActive,
        scheduledTaskChangePaused,
        scheduledTaskChangeCatchUpAlreadyDone,
        scheduledTaskChangeCatchUpPending,
        scheduledTaskChangeCredentialRejected,
        scheduledTaskChangeReadFailed,
        scheduledTaskReasonResultWriteFailed,
        scheduledTaskReminderCopy,
        scheduledTaskRunAlreadyConsumed,
        scheduledTaskSkipNotFound,
        scheduledTaskSkipPaused,
        scheduledTaskSkipRevisionChanged,
        scheduledTaskSkipUnsupportedAction;
import '../card_helpers.dart';
import '../commands/command_outcome.dart';
import '../commands/scheduled_task_commands.dart';
import '../date_utils.dart' show parseIsoDate;
import '../json_utils.dart';
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import 'date_arg.dart';

// ---------------------------------------------------------------------------
// 一、文案常量
// ---------------------------------------------------------------------------

// ⚠️ **工具 id 一律写成字面量**（`id: 'scheduled_task.add'` 这样），不用
//   常量转发：口径工具 `tools/census.mjs` 按源码里 `id: '域.名'` 的字面量
//   数工具数（census.mjs:17-19 / :128），常量形态会被数成 0 条、对账 ok=false。
//   工单 §2「命名口径」同款纪律（驼峰字面量，不改工具的正则）。

/// 星期中文名（1 = 周一）。
const List<String> kScheduledTaskWeekdayNames = <String>[
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

/// 系统边界文案：与中心页页脚 / 设置行**同一句**（唯一出处在引擎的
/// `kScheduledTaskBoundaryNote`）。
///
/// ⚠️ PA-2B 评审 C5：不写「应用没运行时到点不会执行」——后台扫描仍会执行，
///   那句话与事实相反；执行时机另见 [kScheduledTaskTimingNote]（不保证准点）。
const String kScheduledTaskSystemBoundaryNote = kScheduledTaskBoundaryNote;

/// 相对到期天数的中文（下标 = `action.dueInDays`；今天 0 / 明天 1 / 后天 2 /
/// 大后天 3，评审 C8）。
const List<String> _kDueInDaysNames = <String>['当天', '明天', '后天', '大后天'];

/// 试运行披露（设计 §3.3 :585：只算不执行）。
const String kScheduledTaskDryRunNote = '试运行只算不执行：没有发提醒，也没有改「上次执行结果」。';

// ---------------------------------------------------------------------------
// 二、文案（卡片用；工具层拼、命令层只回原因码）
// ---------------------------------------------------------------------------

/// 触发规则的中文描述（如「每周一 09:00」「每月 31 日 09:00（没有 31 日的月份按月末）」）。
String scheduledTaskTriggerLabel(ScheduledTaskTrigger trigger) {
  final time = trigger.time ?? '时刻待定';
  switch (trigger.repeat) {
    case scheduledTaskRepeatDaily:
      return '每天 $time';
    case scheduledTaskRepeatWeekly:
      final weekday = trigger.weekday;
      if (weekday == null) return '每周（周几待定）$time';
      final name = kScheduledTaskWeekdayNames[weekday - 1];
      return '每$name $time';
    case scheduledTaskRepeatMonthly:
      final day = trigger.dayOfMonth;
      if (day == null) return '每月（日期待定）$time';
      return '每月 $day 日 $time${day > 28 ? '（没有这一天的月份按月末）' : ''}';
    case scheduledTaskRepeatYearly:
      final month = trigger.month;
      final day = trigger.dayOfMonth;
      if (month == null || day == null) return '每年（月日待定）$time';
      return '每年 $month 月 $day 日 $time';
    default:
      // 执行日 = 建立当天（触发规则没有日期字段，评审 C1）；哪一天由卡片 /
      // 任务行的「下次执行」字段给出，这里不写「今天」——跨日之后那是假话。
      return '只执行一次 · $time';
  }
}

/// 动作的中文预览（试运行 / 卡片字段用）。
String scheduledTaskActionLabel(ScheduledTaskRecord task) {
  switch (task.actionKind) {
    case scheduledTaskActionRemind:
      final copy = scheduledTaskReminderCopy(task);
      return copy.body.isEmpty
          ? '发提醒：${copy.title}'
          : '发提醒：${copy.title}（${copy.body}）';
    case scheduledTaskActionCreateTodo:
      final title = scheduledTaskActionTitleOf(task) ?? '（缺标题）';
      final dueInDaysRaw = task.action['dueInDays'];
      final dueInDays =
          dueInDaysRaw is int &&
              dueInDaysRaw >= 0 &&
              dueInDaysRaw <= kScheduledTaskDueInDaysMax
          ? dueInDaysRaw
          : null;
      final dueRaw = task.action['dueDate'];
      final due = dueInDays != null
          ? '每次执行当天的${_kDueInDaysNames[dueInDays]}'
          : dueRaw is String && dueRaw.trim().isNotEmpty
          ? dueRaw.trim()
          : '当天';
      return '自动建待办：$title（到期日 $due）';
    case scheduledTaskActionCreateSchedule:
      final title = scheduledTaskActionTitleOf(task) ?? '（缺标题）';
      final start = scheduledTaskNormalizeTime(task.action['startTime']);
      final end = scheduledTaskNormalizeTime(task.action['endTime']);
      final locationRaw = task.action['location'];
      final location = locationRaw is String && locationRaw.trim().isNotEmpty
          ? ' · ${locationRaw.trim()}'
          : '';
      final when = start == null
          ? '当天（全天）'
          : '当天 $start${end == null ? '' : '–$end'}';
      return '自动建日程：$title（$when$location）';
    default:
      return '动作类型不支持（${task.actionKind}），不会执行';
  }
}

/// 上次执行结果的中文描述（失败带原因原文；从未执行不伪装成功）。
String scheduledTaskLastResultLabel(ScheduledTaskRecord task) {
  final result = task.lastResult;
  if (result == null) {
    if (task.missedCount > 0) return '暂停期间错过 ${task.missedCount} 次';
    return '还没执行过';
  }
  switch (result) {
    case scheduledTaskResultSuccess:
      return '上次执行成功';
    case scheduledTaskResultFailed:
      final error = task.lastError;
      return error == null || error.isEmpty ? '上次执行失败' : '上次执行失败：$error';
    case scheduledTaskResultMissed:
      return '暂停期间错过 ${task.missedCount} 次';
    default:
      return '上次执行结果：$result';
  }
}

/// 任务状态的中文描述（状态不靠颜色表意）。
///
/// [oncePhase]：一次性任务在读侧的阶段（`commands.oncePhaseOf`）——已执行完 /
/// 已过期未执行不再显示「生效中」（评审 C2）。暂停优先于终态（暂停中的一次性
/// 任务仍按「已暂停」展示，恢复时再问补跑）。
/// 已执行完但**执行失败**（认领后动作 / 发布失败，`lastResult = failed`）→
/// 写「已执行完（失败）」（评审 C11：不能与「上次执行失败」并排时让用户以为
/// 提醒已发出 / 待办已建好）。
String scheduledTaskStatusLabel(
  ScheduledTaskRecord task, {
  ScheduledTaskOncePhase? oncePhase,
}) {
  if (task.isPaused) return '已暂停';
  if (oncePhase == ScheduledTaskOncePhase.executed) {
    return task.lastResult == scheduledTaskResultFailed ? '已执行完（失败）' : '已执行完';
  }
  if (oncePhase == ScheduledTaskOncePhase.expired) return '已过期未执行';
  return '生效中';
}

/// 下次执行时间的中文描述（读侧投影；算不出来如实说原因，不伪装时间）。
///
/// · 一次性任务已结束 → 「已执行完 / 已过期未执行」的文案（不是时间）；
///   已执行完但失败 → 「执行失败，不会再执行」（评审 C11）；
/// · 执行点已过、仍在补发窗口内 → 「某日 HH:mm（等下一次打开应用或后台扫描时
///   补发）」（评审 C9；暂停中的写「（已暂停）」）。
String scheduledTaskNextRunLabel(
  ScheduledTaskRecord task,
  NextScheduledRun next,
  ScheduledTaskZone zone,
) {
  if (!next.isComputable) {
    final reason = next.reasonCode;
    if (reason == null) return '算不出来';
    if (scheduledTaskIsOnceTerminal(reason)) {
      if (reason == scheduledTaskOnceExecuted &&
          task.lastResult == scheduledTaskResultFailed) {
        return '执行失败，不会再执行';
      }
      return scheduledTaskReasonText(reason);
    }
    if (reason == scheduledTaskOnceAwaitingScan) {
      final point = scheduledTaskOncePointMs(
        trigger: task.trigger,
        createdAtMs: task.createdAt,
        zone: zone,
      );
      final dateKey = point == null ? '' : zone.localDateKey(point);
      final time = task.trigger.time ?? '';
      final when = dateKey.isEmpty
          ? time
          : (time.isEmpty ? dateKey : '$dateKey $time');
      return task.isPaused ? '$when（已暂停）' : '$when（等下一次打开应用或后台扫描时补发）';
    }
    return '算不出来（${scheduledTaskReasonText(reason)}）';
  }
  final at = next.nextRunAt!;
  final dateKey = zone.localDateKey(at);
  final time = task.trigger.time;
  if (dateKey.isEmpty) return '$at';
  if (time == null) return dateKey;
  if (task.isPaused) return '$dateKey $time（已暂停）';
  return '$dateKey $time';
}

/// 瞬间 → 设备本地 `YYYY-MM-DD HH:mm`（「刚执行」的时刻展示用）。
String scheduledTaskLocalStamp(int epochMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(epochMs);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// 原因码 / 原因原文 → 用户可读文案（卡片失败行用；原文优先，不吞细节）。
String scheduledTaskReasonText(String code) {
  switch (code) {
    case scheduledTaskErrorTitleEmpty:
      return '任务标题不能为空。';
    case scheduledTaskErrorTitleTooLong:
      return '任务标题最多 50 个字。';
    case scheduledTaskErrorTimeRequired:
      return '还缺执行时刻（几点执行？）。';
    case scheduledTaskErrorWeekdayRequired:
      return '每周执行要先定周几（1 = 周一）。';
    case scheduledTaskErrorMonthRequired:
      return '每年执行要先定月份。';
    case scheduledTaskErrorDayOfMonthRequired:
      return '每月 / 每年执行要先定日号。';
    case scheduledTaskErrorDayOfMonthInvalid:
      return '那个月没有这一天（比如 2 月 30 日），换个日号。';
    case errScheduledTaskActionKindInvalid:
      return '动作只支持 提醒 / 自动建待办 / 自动建日程。';
    case errScheduledTaskActionTitleRequired:
      return '自动建待办 / 日程要有一个标题。';
    case errScheduledTaskActionBodyTooLong:
      return '提醒正文最多 200 个字。';
    case errScheduledTaskActionLocationTooLong:
      return '日程地点最多 100 个字。';
    case errScheduledTaskEndTimeWithoutStart:
      return '日程的结束时刻要有开始时刻。';
    case errScheduledTaskTimeInvalid:
      return '时刻要写成 24 小时制的 HH:mm（比如 09:30），或说「下午三点」。';
    case errScheduledTaskWeekdayInvalid:
      return '星期只能是 1–7（1 = 周一）。';
    case errScheduledTaskMonthInvalid:
      return '月份只能是 1–12。';
    case errScheduledTaskOnceTimePassed:
      return '一次性任务只能今天执行，今天的这个时刻已经过了。'
          '请改成每天 / 每周，或换一个还没到的时刻。';
    case errScheduledTaskOnceDateUnsupported:
      return '一次性任务只能今天执行（它记不了别的日期），没法放到那一天。'
          '要别的日期请建一条带到期日的待办；要重复执行请说每天 / 每周。';
    case errScheduledTaskOnceDateUnknown:
      return '一次性任务只能今天执行，请确认是不是今天（说「今天」或给出今天的日期）。';
    case errScheduledTaskRepeatToOnceUnsupported:
      return '循环任务不能直接改成「只执行一次」（一次性任务的执行日只能是建立当天，'
          '对这条任务来说早就过了）。要一次性任务请删掉这条重新建。';
    case errScheduledTaskOnceFinished:
      return '这条一次性任务已经结束，不能再改执行时刻；要再来一次请新建一条。';
    case errScheduledTaskDueInDaysInvalid:
    case errScheduledTaskDueRelativeUnsupported:
      return '自动建待办的到期日请给具体日期（YYYY-MM-DD），或说今天 / 明天 / 后天 / 大后天。';
    case scheduledTaskOnceExecuted:
      return '已执行完，不会再执行';
    case scheduledTaskOnceExpired:
      return '已过期，那一次没有执行';
    case scheduledTaskOnceAwaitingScan:
      return '这个时间已经过了；下一次打开应用或后台扫描时会补发那一次。';
    // 读侧投影算不出下次时间的原因码也写中文（评审 C9：不把内部码透给用户）。
    case scheduledTaskNextRunRepeatInvalid:
      return '触发规则不认识，算不出下一次执行时间。';
    case scheduledTaskNextRunTimeInvalid:
    case scheduledTaskNextRunWallClockMissing:
      return '执行时刻在这个时区里不存在（比如夏令时跳过的时刻），算不出下一次执行时间。';
    case scheduledTaskNextRunZoneInvalid:
      return '时区信息不对，算不出下一次执行时间。';
    case scheduledTaskNextRunNoFuture:
      return '这个规则在可预见范围里没有执行点，算不出下一次执行时间。';
    case scheduledTaskNextRunSearchExhausted:
      return '在搜索范围里找不到执行点，算不出下一次执行时间。';
    case errScheduledTaskPaused:
    case scheduledTaskSkipPaused:
      return '这条任务已暂停，到点不会执行；要执行请先恢复。';
    case errScheduledTaskEngineMissing:
      return '执行引擎还没接上，这条现在没法执行。';
    case errScheduledTaskDraftMissing:
      return '这次创建的草稿已经没了（草稿只在当前会话里），请重新说一遍。';
    case errScheduledTaskConfirmationInvalid:
      return '确认已失效，请从当前确认卡重新确认。';
    case CommandOutcome.reasonNotFound:
    case scheduledTaskSkipNotFound:
      // `scheduledTaskChangeNotFound` 与 `scheduledTaskSkipNotFound` 是同一个
      // 值（都为 `notFound`），在同一个 case 组里不能重复列出（analyzer 的
      // `duplicate_case` 会报）；这条已覆盖引擎两条找不到路径。
      return '没找到这条定时任务。';
    case CommandOutcome.reasonReadFailed:
    case scheduledTaskChangeReadFailed:
      return '定时任务的数据读不出来（这次没有改动任何数据，可以稍后再试一次）。';
    case CommandOutcome.reasonSaveFailed:
      return '数据没写进去，可以再试一次。';
    case scheduledTaskSkipUnsupportedAction:
    case kScheduledTaskErrorActionUnsupported:
      return '这条任务的动作类型不在支持范围（提醒 / 自动建待办 / 自动建日程），不会执行。';
    case scheduledTaskSkipRevisionChanged:
      return '这条任务刚被改过（或正在执行），这次没有执行，请再试一次。';
    case scheduledTaskReasonResultWriteFailed:
      return '执行了，但执行结果没写进存储，请打开任务中心确认后再试一次。';
    case kScheduledTaskErrorClaimPending:
      return '上一次执行的结果没有确认（认领后中断），可以再执行一次。';
    case kScheduledTaskErrorPublishFailed:
      return '提醒没发出去（通知通道失败）。';
    case scheduledTaskChangeCredentialRejected:
      return '这张确认卡已经不成立了（任务或计数变了），请重新点「恢复」。';
    case scheduledTaskRunAlreadyConsumed:
      return '这个执行点已经执行过了，不重复发。';
    default:
      // 原因原文（引擎写回 `lastError` 的中文原文）直接透出，不吞细节。
      return code;
  }
}

// ---------------------------------------------------------------------------
// 三、工具族
// ---------------------------------------------------------------------------

/// 定时任务工具族（5 项；§8 :656-664）。
class ScheduledTaskTools {
  /// 构造工具族（无状态）。
  const ScheduledTaskTools();

  /// 全部定时任务工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    ScheduledTaskAddTool(),
    ScheduledTaskQueryTool(),
    ScheduledTaskPauseTool(),
    ScheduledTaskResumeTool(),
    ScheduledTaskRunTool(),
  ];
}

/// 定时任务工具基类（共用数据层获取 / 目标定位 / 卡片文案）。
abstract class _ScheduledTaskTool extends ToolSpec {
  /// 构造工具。
  const _ScheduledTaskTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.schedule);

  /// 数据层没接上（`ToolServices.scheduledTaskCommands == null`）→ 如实失败。
  ToolResult noDataLayer() => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '定时任务的数据层还没接上',
      reason: '这个会话没有接定时任务的数据层，这条操作没法落库。',
    ),
  );

  /// 读不出来（**不伪装成「没有任务」**）。
  ToolResult readFailed(String state) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '定时任务的数据读不出来',
      reason: switch (state) {
        'corrupted' => '定时任务的数据已损坏，读不出来。这次没有改动任何数据。',
        'badVersion' => '当前版本不支持这份定时任务数据，读不出来。这次没有改动任何数据。',
        _ => scheduledTaskReasonText(CommandOutcome.reasonReadFailed),
      },
    ),
  );

  /// 失败卡。
  ToolResult fail(String code) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '这条定时任务没能完成',
      reason: scheduledTaskReasonText(code),
    ),
  );

  /// 追问一次（歧义阶梯第 2 级：缺一项、不猜）。
  ToolResult ask(String field, String question) => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: MissingFieldFollowUp(field: field, question: question),
  );

  /// 定位任务：0 → 失败；1 → 返回；多个 → 多候选卡（不猜）。
  Future<(ScheduledTaskRecord?, ToolResult?)> resolveTarget(
    ScheduledTaskCommands commands,
    Map<String, Object> args,
  ) async {
    final read = await commands.list();
    if (!read.ok) return (null, readFailed(read.state));
    final id = (asString(args['id']) ?? '').trim();
    if (id.isNotEmpty) {
      for (final task in read.tasks) {
        if (task.id == id) return (task, null);
      }
      return (null, fail(CommandOutcome.reasonNotFound));
    }
    final keyword = (asString(args['keyword']) ?? asString(args['title']) ?? '')
        .trim();
    if (keyword.isEmpty) {
      return (null, ask('id', '要操作哪一条定时任务？把标题说出来就行。'));
    }
    final hits = read.tasks
        .where((ScheduledTaskRecord task) => task.title.contains(keyword))
        .toList();
    if (hits.isEmpty) return (null, fail(CommandOutcome.reasonNotFound));
    if (hits.length == 1) return (hits.first, null);
    final rows = hits
        .map(
          (ScheduledTaskRecord task) => CardRow(
            title: task.title,
            tag: scheduledTaskStatusLabel(
              task,
              oncePhase: commands.oncePhaseOf(task),
            ),
            value: scheduledTaskTriggerLabel(task.trigger),
            payload: <String, Object>{
              'id': task.id,
              'originToolId': this.id,
              'originArgs': originArgsOf(args),
            },
          ),
        )
        .toList();
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.schedule,
          summary: '找到 ${hits.length} 条相关的定时任务',
          question: '是哪一条？',
          candidates: rows,
        ),
        followUp: CandidatesFollowUp(question: '是哪一条？', candidates: rows),
      ),
    );
  }
}

/// `scheduled_task.add` —— 建一条定时任务（**草稿确认后生效**）。
class ScheduledTaskAddTool extends _ScheduledTaskTool {
  /// 构造工具。
  const ScheduledTaskAddTool()
    : super(
        id: 'scheduled_task.add',
        description:
            '建一条定时任务：到点自动执行（发提醒 / 自动建待办 / 自动建日程）。'
            '触发规则用「重复档 + 时刻（+ 周几 / 日号）」，不要写 Cron 表达式；'
            '时刻可以给 HH:mm，也可以给「下午三点」这类中文时刻（客户端解析）。'
            '缺字段会追问一次、不猜；建之前先出草稿卡，用户确认后才生效。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'title': <String, Object>{
        'type': 'string',
        'description': '任务标题（1–50 字），如「提醒我交物业费」。',
      },
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '重复档：none 只执行一次（只能今天）/ 每天 / 每周 / 每月 / 每年。默认 none。',
      },
      'time': <String, Object>{
        'type': 'string',
        'description':
            '执行时刻 HH:mm（24 小时制，如 09:00 / 19:30），也可以直接给中文时刻'
            '（如「下午三点」「晚上七点半」），客户端解析、别自己猜上下午。',
      },
      'weekday': <String, Object>{
        'type': 'integer',
        'description': '星期 1–7（1 = 周一），repeat = weekly 时必填。',
      },
      'month': <String, Object>{
        'type': 'integer',
        'description': '月份 1–12，repeat = yearly 时必填。',
      },
      'dayOfMonth': <String, Object>{
        'type': 'integer',
        'description':
            '日号 1–31，repeat = monthly / yearly 时必填；'
            '没有这一天的月份按月末算（31 日在 2 月按 28 / 29 日）。',
      },
      'onceDate': <String, Object>{
        'type': 'string',
        'description':
            '只对 repeat = none（只执行一次）有意义：用户说的执行日期（今天 / 明天 / '
            'YYYY-MM-DD）。一次性任务只能今天执行——写了别的日期会被拒绝，不会偷偷'
            '改到今天；要别的日期请改建带到期日的待办，或用每天 / 每周。',
      },
      'actionKind': <String, Object>{
        'type': 'string',
        'enum': <String>['remind', 'create_todo', 'create_schedule'],
        'description':
            '到点做什么：remind 发提醒 / create_todo 自动建待办 / '
            'create_schedule 自动建日程。默认 remind。',
      },
      'actionTitle': <String, Object>{
        'type': 'string',
        'description': '动作标题：提醒标题（缺省用任务标题）/ 待办标题 / 日程标题（后两者必填）。',
      },
      'actionBody': <String, Object>{
        'type': 'string',
        'description': '提醒正文（≤200 字，只对 remind 有意义）。',
      },
      'actionDueDate': <String, Object>{
        'type': 'string',
        'description':
            'create_todo 的到期日：YYYY-MM-DD，或相对词今天 / 明天 / 后天 / 大后天。'
            '循环任务给相对词时按「每次执行当天」算（说明天就是每次执行的第 2 天）；'
            '一次性任务按建立当天算。缺省 = 执行当天。',
      },
      'actionStartTime': <String, Object>{
        'type': 'string',
        'description': 'create_schedule 的开始时刻 HH:mm（缺省 = 全天）。',
      },
      'actionEndTime': <String, Object>{
        'type': 'string',
        'description': 'create_schedule 的结束时刻 HH:mm（要有开始时刻）。',
      },
      'actionLocation': <String, Object>{
        'type': 'string',
        'description': 'create_schedule 的地点（≤100 字）。',
      },
    },
    'required': <String>['title'],
  };

  @override
  List<String> get askableFields => <String>[
    'title',
    'time',
    'weekday',
    'month',
    'dayOfMonth',
    'actionTitle',
    'actionDueDate',
  ];

  /// 同一条业务（同一组创建意图）→ 同一个键（同一消息重试不产生第二条）。
  ///
  /// ⚠️ 确认卡重放时执行器会把 `id`（= 草稿记录 id）注入参数；`id` 不参与
  ///   创建意图，必须剥掉，否则「同一条任务」会被算成两条。
  @override
  String businessKey(Map<String, Object> args) =>
      fingerprint(Map<String, Object>.of(args)..remove('id'));

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = services.scheduledTaskCommands;
    if (commands == null) return noDataLayer();

    // ── ① 标题（1–50 码点；空 → 追问一次）────────────────────────────────
    final title = (asString(args['title']) ?? '').trim();
    if (title.isEmpty) {
      return ask('title', '这条定时任务叫什么？比如「提醒我交物业费」。');
    }
    final titleError = scheduledTaskValidateTitle(title);
    if (titleError != null) return fail(titleError);

    // ── ② 重复档（集外 → none；照 todoNormalizeRepeat 口径，不模糊匹配）─────
    final repeat = scheduledTaskNormalizeRepeat(args['repeat']);

    // ── ②b 一次性任务的执行日期（评审 C1）：只认今天，别的日期如实拒绝 ───────
    //   触发规则没有日期字段：用户说「明天 9 点」时不能猜成今天、也不能偷偷改成
    //   每天——拒绝并说明替代做法（errScheduledTaskOnceDateUnsupported）。
    if (repeat == scheduledTaskRepeatNone && _hasArgValue(args['onceDate'])) {
      final onceDateRaw = args['onceDate'].toString().trim();
      final resolution = resolveDateArg(onceDateRaw, ctx.todayIso());
      if (resolution is DateArgResolved) {
        if (resolution.iso != ctx.todayIso()) {
          return fail(errScheduledTaskOnceDateUnsupported);
        }
      } else if (resolution is DateArgUnknown) {
        return fail(errScheduledTaskOnceDateUnknown);
      }
    }

    // ── ③ 时刻：先数字形、再中文形；缺失追问、有值认不出就拒 ────────────────
    final timeRaw = (asString(args['time']) ?? '').trim();
    if (timeRaw.isEmpty) {
      return ask('time', '几点执行？比如「上午九点」，或直接写 09:00。');
    }
    final time = _parseScheduledTime(timeRaw);
    if (time == null) return fail(errScheduledTaskTimeInvalid);

    // ── ④ 星期 / 月份 / 日号（按重复档取；缺失追问、越界拒绝）───────────────
    // 先归一，再按当前重复档决定「要不要」与「缺失 / 越界」；与重复档无关的
    // 子字段在构造触发规则时丢掉（不落盘、不留误导值）。
    final weekdayRaw = scheduledTaskNormalizeWeekday(args['weekday']);
    if (repeat == scheduledTaskRepeatWeekly) {
      if (!_hasArgValue(args['weekday'])) {
        return ask('weekday', '每周几执行？（周一 = 1 … 周日 = 7，说「每周一」也行）');
      }
      if (weekdayRaw == null) return fail(errScheduledTaskWeekdayInvalid);
    }
    final monthRaw = scheduledTaskNormalizeMonth(args['month']);
    if (repeat == scheduledTaskRepeatYearly) {
      if (!_hasArgValue(args['month'])) {
        return ask('month', '每年几月执行？（1–12）');
      }
      if (monthRaw == null) return fail(errScheduledTaskMonthInvalid);
    }
    final dayOfMonthRaw = scheduledTaskNormalizeDayOfMonth(args['dayOfMonth']);
    if (repeat == scheduledTaskRepeatMonthly ||
        repeat == scheduledTaskRepeatYearly) {
      if (!_hasArgValue(args['dayOfMonth'])) {
        return ask('dayOfMonth', '每月几号执行？（1–31；没有这一天的月份按月末算）');
      }
      if (dayOfMonthRaw == null) {
        return fail(scheduledTaskErrorDayOfMonthInvalid);
      }
    }
    final weekday = repeat == scheduledTaskRepeatWeekly ? weekdayRaw : null;
    final month = repeat == scheduledTaskRepeatYearly ? monthRaw : null;
    final dayOfMonth =
        (repeat == scheduledTaskRepeatMonthly ||
            repeat == scheduledTaskRepeatYearly)
        ? dayOfMonthRaw
        : null;
    final trigger = ScheduledTaskTrigger(
      repeat: repeat,
      time: time,
      weekday: weekday,
      month: month,
      dayOfMonth: dayOfMonth,
    );
    // 跨字段的「日号在该月不存在」（如 yearly 的 2 月 30 日）在这里就要拦住，
    // 别等落库后读侧标不执行。
    final triggerError = trigger.errorCode;
    if (triggerError != null) return fail(triggerError);

    // ── ⑤ 动作（三档闭集；按档取内容）────────────────────────────────────
    final actionKind =
        (asString(args['actionKind']) ?? scheduledTaskActionRemind).trim();
    if (!scheduledTaskActionKinds.contains(actionKind)) {
      return fail(errScheduledTaskActionKindInvalid);
    }
    final actionTitle = (asString(args['actionTitle']) ?? '').trim();
    final actionBody = (asString(args['actionBody']) ?? '').trim();
    var actionDueDate = '';
    int? actionDueInDays;
    var actionStartTime = '';
    var actionEndTime = '';
    final actionLocation = (asString(args['actionLocation']) ?? '').trim();
    if (actionKind == scheduledTaskActionCreateTodo) {
      if (actionTitle.isEmpty) {
        return ask('actionTitle', '到点要建的待办叫什么？');
      }
      final dueRaw = (asString(args['actionDueDate']) ?? '').trim();
      if (dueRaw.isNotEmpty) {
        final resolution = resolveDateArg(dueRaw, ctx.todayIso());
        if (resolution is DateArgResolved) {
          if (repeat == scheduledTaskRepeatNone ||
              parseIsoDate(dueRaw) != null) {
            // 一次性任务 / 具体日期：落库绝对日期（一次性任务只在建立当天执行）。
            actionDueDate = resolution.iso;
          } else {
            // 循环任务 + 相对词：落库**相对天数**，由引擎按每次执行当天解析
            // （评审 C8：不再在创建那一刻固化成一个会过期的日期）。
            final offset = _relativeDayOffsetOf(dueRaw);
            if (offset == null || offset < 0) {
              return fail(errScheduledTaskDueRelativeUnsupported);
            }
            actionDueInDays = offset;
          }
        } else if (resolution is DateArgUnknown) {
          return ask(
            'actionDueDate',
            '「$dueRaw」是哪一天？到点建待办的到期日要具体日期'
                '（可以说今天 / 明天 / 周一）。',
          );
        }
      }
    } else if (actionKind == scheduledTaskActionCreateSchedule) {
      if (actionTitle.isEmpty) {
        return ask('actionTitle', '到点要建的日程叫什么？');
      }
      final startRaw = (asString(args['actionStartTime']) ?? '').trim();
      if (startRaw.isNotEmpty) {
        final start = _parseScheduledTime(startRaw);
        if (start == null) return fail(errScheduledTaskTimeInvalid);
        actionStartTime = start;
      }
      final endRaw = (asString(args['actionEndTime']) ?? '').trim();
      if (endRaw.isNotEmpty) {
        final end = _parseScheduledTime(endRaw);
        if (end == null) return fail(errScheduledTaskTimeInvalid);
        if (actionStartTime.isEmpty) {
          return fail(errScheduledTaskEndTimeWithoutStart);
        }
        actionEndTime = end;
      }
    }
    final action = <String, dynamic>{
      if (actionTitle.isNotEmpty) 'title': actionTitle,
      if (actionBody.isNotEmpty) 'body': actionBody,
      if (actionDueDate.isNotEmpty) 'dueDate': actionDueDate,
      'dueInDays': ?actionDueInDays,
      if (actionStartTime.isNotEmpty) 'startTime': actionStartTime,
      if (actionEndTime.isNotEmpty) 'endTime': actionEndTime,
      if (actionLocation.isNotEmpty) 'location': actionLocation,
    };

    // ── ⑥ 草稿（**只进进程内内存**；同一句话重复解析 → 同一个 id）──────────
    final intent = <String, Object?>{
      'title': title,
      'repeat': repeat,
      'time': time,
      'weekday': weekday,
      'month': month,
      'dayOfMonth': dayOfMonth,
      'actionKind': actionKind,
      'actionTitle': actionTitle,
      'actionBody': actionBody,
      'actionDueDate': actionDueDate,
      'actionDueInDays': actionDueInDays,
      'actionStartTime': actionStartTime,
      'actionEndTime': actionEndTime,
      'actionLocation': actionLocation,
    };
    final draftKey = scheduledTaskDraftKey(intent);
    final record =
        commands.draftOf(draftKey) ??
        ScheduledTaskRecord.newTask(
          id: scheduledTaskMakeId(commands.nowMs()),
          title: title,
          trigger: trigger,
          actionKind: actionKind,
          action: action,
          nowMs: commands.nowMs(),
        );
    final problem = commands.validate(record);
    if (problem != null) return fail(problem);

    final confirmationId = ctx.confirmationId;
    final confirmed = confirmationId != null && confirmationId.isNotEmpty;

    // ── ⑦ 未确认 → 出确认卡（草稿不落库、不发提醒；§3.3 :582）──────────────
    if (!confirmed) {
      commands.stageDraft(draftKey, record);
      // 披露两句（评审 C1 / C5）：一次性任务只能在今天执行；不保证准点。
      final onceNote = record.trigger.repeat == scheduledTaskRepeatNone
          ? '一次性任务只能在今天执行（执行日 = 建立当天）。'
          : '';
      final info = ConfirmInfo(
        confirmationId: draftKey,
        question: '要建这条定时任务吗？',
        scope:
            '${scheduledTaskTriggerLabel(record.trigger)}：'
            '${scheduledTaskActionLabel(record)}。$onceNote'
            '确认后才生效；$kScheduledTaskTimingNote',
        irreversible: '建好后可以在定时任务中心暂停或删除；这条任务不会自动入账。',
        destructive: false,
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.schedule, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: info.confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
          destructive: false,
        ),
        data: <String, Object>{'module': 'scheduled_task', 'id': record.id},
      );
    }

    // ── ⑧ 已确认：只认这张草稿卡签发的确认单（凭证纪律，§5 纪律 #1）────────
    if (confirmationId != draftKey) {
      return fail(errScheduledTaskConfirmationInvalid);
    }
    final draft = commands.draftOf(draftKey);
    if (draft == null) return fail(errScheduledTaskDraftMissing);
    final outcome = await commands.commitDraft(draftKey);
    if (!outcome.ok) return fail(outcome.reason);
    return _addedCard(draft, commands);
  }

  /// 建成功的结果卡（下次执行时间按读侧投影现算）。
  ToolResult _addedCard(
    ScheduledTaskRecord record,
    ScheduledTaskCommands commands,
  ) {
    final next = commands.nextRunOf(record);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已建一条定时任务 · ${record.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('触发规则', scheduledTaskTriggerLabel(record.trigger)),
          field('下次执行', scheduledTaskNextRunLabel(record, next, commands.zone)),
          field('动作', scheduledTaskActionLabel(record)),
          field('状态', scheduledTaskStatusLabel(record)),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: kScheduledTaskSystemBoundaryNote, tone: 'hint'),
          CardDisclosure(text: kScheduledTaskTimingNote, tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'scheduled_task', 'id': record.id},
    );
  }

  /// 时刻解析：先数字形 [normalizeTimeArg]，再中文形 [normalizeChineseTimeArg]。
  static String? _parseScheduledTime(String raw) {
    final numeric = normalizeTimeArg(raw);
    if (numeric != null) return numeric;
    return normalizeChineseTimeArg(raw)?.hhmm;
  }

  /// 参数是否「有值」（null / 纯空白字符串 = 没给）。
  static bool _hasArgValue(Object? raw) =>
      raw != null && !(raw is String && raw.trim().isEmpty);
}

/// 相对日词 → 天数（今天 0 / 明天 1 / 后天 2 / 大后天 3；昨天 / 前天为负；
/// 词表外 → null）。词表复用 `kDayOffsets`（与待办的相对日期解析同一个出处）。
int? _relativeDayOffsetOf(String word) {
  for (final entry in kDayOffsets) {
    if (entry['phrase'] == word) return entry['days'] as int?;
  }
  return null;
}

/// `scheduled_task.query` —— 查定时任务（**活读**；`dryRun` = 试运行）。
class ScheduledTaskQueryTool extends _ScheduledTaskTool {
  /// 构造工具。
  const ScheduledTaskQueryTool()
    : super(
        id: 'scheduled_task.query',
        description:
            '查定时任务：列出任务、状态、触发规则与下次执行时间；给 id 或关键词时'
            '只看那一条。dryRun = true 是试运行：只算下次执行时间 + 预览到点会做'
            '什么，不发提醒、不改上次执行结果。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标任务 id。'},
      'keyword': <String, Object>{
        'type': 'string',
        'description': '标题关键词（给 id 时忽略）。',
      },
      'dryRun': <String, Object>{
        'type': 'boolean',
        'description': 'true = 试运行：只算下次执行时间与预览内容，不发提醒、不写执行结果。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = services.scheduledTaskCommands;
    if (commands == null) return noDataLayer();

    final read = await commands.list();
    if (!read.ok) return readFailed(read.state);

    final dryRun = asBool(args['dryRun']) ?? false;
    final id = (asString(args['id']) ?? '').trim();
    final keyword = (asString(args['keyword']) ?? '').trim();
    var tasks = read.tasks;
    var single = false;
    if (id.isNotEmpty) {
      tasks = tasks.where((ScheduledTaskRecord t) => t.id == id).toList();
      single = true;
      if (tasks.isEmpty) return fail(CommandOutcome.reasonNotFound);
    } else if (keyword.isNotEmpty) {
      tasks = tasks
          .where((ScheduledTaskRecord t) => t.title.contains(keyword))
          .toList();
      single = tasks.length == 1;
      if (tasks.isEmpty) return fail(CommandOutcome.reasonNotFound);
    }

    // 已结束的一次性任务（已执行完 / 已过期未执行）不再当「即将执行」列出（评审
    // C2 / C10）：默认列表与关键词检索都跳过（按 id 点名时照常给出，详情里写明
    // 已结束）；已结束条数按**本次查询命中的范围**报（关键词检索不把库里无关的
    // 终态算进来）。
    final finishedCount = tasks.where(commands.isOnceTerminal).length;
    if (id.isEmpty) {
      tasks = tasks
          .where((ScheduledTaskRecord t) => !commands.isOnceTerminal(t))
          .toList();
      single = keyword.isNotEmpty && tasks.length == 1;
    }

    // 排序：生效中在前、已结束的一次性任务居中、暂停置底；同组按下次执行时间
    // 升序（算不出的排后）。
    final ordered = List<ScheduledTaskRecord>.of(tasks);
    int rankOf(ScheduledTaskRecord task) {
      if (task.isPaused) return 2;
      return commands.isOnceTerminal(task) ? 1 : 0;
    }

    ordered.sort((ScheduledTaskRecord a, ScheduledTaskRecord b) {
      final rankDiff = rankOf(a) - rankOf(b);
      if (rankDiff != 0) return rankDiff;
      final an = commands.nextRunOf(a).nextRunAt ?? _kFarFuture;
      final bn = commands.nextRunOf(b).nextRunAt ?? _kFarFuture;
      return an.compareTo(bn);
    });

    if (ordered.isEmpty) {
      // 只剩已结束的一次性任务时不说成「还没有定时任务」：如实报已结束几条。
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.schedule,
          summary: finishedCount > 0
              ? '没有还没结束的定时任务（已结束 $finishedCount 条）'
              : '还没有定时任务',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[
            if (finishedCount > 0) numberField('已结束', '$finishedCount 条'),
          ],
          disclosures: const <CardDisclosure>[
            CardDisclosure(
              text: kScheduledTaskSystemBoundaryNote,
              tone: 'hint',
            ),
          ],
        ),
        data: <String, Object>{
          'module': 'scheduled_task',
          'count': 0,
          'finishedCount': finishedCount,
        },
      );
    }

    // 试运行：单条 → 字段逐项展开；多条 → 每条一行「下次执行 + 预览」。
    if (dryRun) {
      final fields = <CardField>[];
      if (single) {
        fields.addAll(_dryRunFields(ordered.single, commands));
      } else {
        for (final task in ordered) {
          final next = commands.nextRunOf(task);
          fields.add(
            field(
              task.title,
              '${scheduledTaskNextRunLabel(task, next, commands.zone)} · '
              '${scheduledTaskActionLabel(task)}',
            ),
          );
        }
      }
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.schedule,
          summary: single
              ? '试运行 · ${ordered.single.title}'
              : '试运行 · ${ordered.length} 条定时任务',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: fields,
          disclosures: const <CardDisclosure>[
            CardDisclosure(text: kScheduledTaskDryRunNote, tone: 'hint'),
          ],
        ),
        data: <String, Object>{
          'module': 'scheduled_task',
          'count': ordered.length,
          'dryRun': true,
          'ids': <String>[for (final task in ordered) task.id],
        },
      );
    }

    // 计数按**最终展示的集合**算（评审 C10）：终态不算「生效中」、也不并进
    // 「已暂停」；已结束条数用上面按查询范围算出的 finishedCount（这些终态
    // **不在**列表里）。
    final finishedShown = ordered.where(commands.isOnceTerminal).length;
    final activeCount = ordered
        .where(
          (ScheduledTaskRecord t) => t.isActive && !commands.isOnceTerminal(t),
        )
        .length;
    final pausedCount = ordered.length - activeCount - finishedShown;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.schedule,
        summary: single
            ? '定时任务 · ${ordered.single.title}'
            : '共 ${ordered.length} 条定时任务',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (single) ..._detailFields(ordered.single, commands),
          if (!single) numberField('生效中', '$activeCount 条'),
          if (!single) numberField('已暂停', '$pausedCount 条'),
          if (id.isEmpty && finishedCount > 0)
            numberField('已结束', '$finishedCount 条'),
        ],
        rows: single
            ? const <CardRow>[]
            : ordered
                  .map(
                    (ScheduledTaskRecord task) => CardRow(
                      title: task.title,
                      tag: scheduledTaskStatusLabel(
                        task,
                        oncePhase: commands.oncePhaseOf(task),
                      ),
                      value: scheduledTaskNextRunLabel(
                        task,
                        commands.nextRunOf(task),
                        commands.zone,
                      ),
                      desc:
                          '${scheduledTaskTriggerLabel(task.trigger)}；'
                          '${scheduledTaskLastResultLabel(task)}',
                      payload: <String, Object>{'id': task.id},
                    ),
                  )
                  .toList(),
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: kScheduledTaskSystemBoundaryNote, tone: 'hint'),
          CardDisclosure(text: kScheduledTaskTimingNote, tone: 'hint'),
        ],
      ),
      data: <String, Object>{
        'module': 'scheduled_task',
        'count': ordered.length,
        'activeCount': activeCount,
        'pausedCount': pausedCount,
        'finishedCount': finishedCount,
        'dryRun': false,
        'ids': <String>[for (final task in ordered) task.id],
      },
    );
  }

  /// 单条任务的详情字段。
  List<CardField> _detailFields(
    ScheduledTaskRecord task,
    ScheduledTaskCommands commands,
  ) {
    final next = commands.nextRunOf(task);
    return <CardField>[
      field('触发规则', scheduledTaskTriggerLabel(task.trigger)),
      field('下次执行', scheduledTaskNextRunLabel(task, next, commands.zone)),
      field(
        '状态',
        scheduledTaskStatusLabel(task, oncePhase: commands.oncePhaseOf(task)),
      ),
      field('动作', scheduledTaskActionLabel(task)),
      field('上次执行', scheduledTaskLastResultLabel(task)),
      if (task.missedCount > 0) numberField('暂停期间错过', '${task.missedCount} 次'),
    ];
  }

  /// 试运行的字段：下次执行 + 到点会做什么（**只读**，不写任何东西）。
  List<CardField> _dryRunFields(
    ScheduledTaskRecord task,
    ScheduledTaskCommands commands,
  ) {
    final next = commands.nextRunOf(task);
    return <CardField>[
      field('下次执行', scheduledTaskNextRunLabel(task, next, commands.zone)),
      field('触发规则', scheduledTaskTriggerLabel(task.trigger)),
      field('到点会做', scheduledTaskActionLabel(task)),
      field(
        '状态',
        scheduledTaskStatusLabel(task, oncePhase: commands.oncePhaseOf(task)),
      ),
      field('上次执行', scheduledTaskLastResultLabel(task)),
    ];
  }
}

/// `scheduled_task.pause` —— 暂停一条任务（到点不执行、只记错过）。
class ScheduledTaskPauseTool extends _ScheduledTaskTool {
  /// 构造工具。
  const ScheduledTaskPauseTool()
    : super(
        id: 'scheduled_task.pause',
        description: '暂停一条定时任务：到点不再执行，暂停期间错过的次数会记下来；恢复时问一次要不要补跑。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标任务 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标标题关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = services.scheduledTaskCommands;
    if (commands == null) return noDataLayer();
    final (task, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    final target = task!;

    final change = await commands.pause(target.id);
    if (!change.ok) {
      return fail(change.reason ?? CommandOutcome.reasonSaveFailed);
    }
    final paused = change.state == scheduledTaskChangePaused;
    final next = commands.nextRunOf(
      target.copyWith(status: scheduledTaskStatusPaused),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: paused ? '已暂停 · ${target.title}' : '「${target.title}」本来就是暂停状态',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('触发规则', scheduledTaskTriggerLabel(target.trigger)),
          field(
            '下次执行',
            scheduledTaskNextRunLabel(
              target.copyWith(status: scheduledTaskStatusPaused),
              next,
              commands.zone,
            ),
          ),
          field('状态', '已暂停'),
          if (change.missedCount > 0)
            numberField('暂停期间错过', '${change.missedCount} 次'),
          field('上次执行', scheduledTaskLastResultLabel(target)),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '暂停期间到点不执行、只记错过次数；恢复时会问一次要不要补跑。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'scheduled_task', 'id': target.id},
    );
  }
}

/// `scheduled_task.resume` —— 恢复一条任务（有错过时出**确认卡**问一次补跑）。
class ScheduledTaskResumeTool extends _ScheduledTaskTool {
  /// 构造工具。
  const ScheduledTaskResumeTool()
    : super(
        id: 'scheduled_task.resume',
        description:
            '恢复一条已暂停的定时任务，从下一个周期继续。如果暂停期间错过了执行，'
            '会先出一张确认卡问一次要不要补跑（不确认就只保留错过次数）。',
        jsonSchema: _schema,
        isWrite: true,
        // 恢复本身可逆；但「补跑」要经确认卡 → 本工具会自己出确认卡。
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标任务 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标标题关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = services.scheduledTaskCommands;
    if (commands == null) return noDataLayer();
    final (task, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    final target = task!;

    final confirmationId = ctx.confirmationId;
    final confirmed = confirmationId != null && confirmationId.isNotEmpty;

    // ── 确认卡回来 → 按确认卡执行**补跑那一次**（凭证复核在引擎里）──────────
    if (confirmed) {
      final change = await commands.confirmResume(target.id, confirmationId);
      if (change.state == scheduledTaskChangeCatchUpAlreadyDone) {
        return _okCard(
          target,
          commands,
          summary: '这次错过已经补跑过了 · ${target.title}',
          missedCount: change.missedCount,
          note: '同一个执行点只补一次，不会重复发。',
        );
      }
      if (!change.ok) {
        return fail(change.reason ?? CommandOutcome.reasonSaveFailed);
      }
      return _okCard(
        target,
        commands,
        summary: '已补跑一次 · ${target.title}',
        missedCount: change.missedCount,
        note: '补跑结果已记在这次执行记录里；从现在起按周期继续。',
      );
    }

    // ── 首轮：恢复（有错过 → 引擎签发补跑确认单 → 出确认卡，恰一次）────────
    final change = await commands.resume(target.id);
    if (!change.ok) {
      return fail(change.reason ?? CommandOutcome.reasonSaveFailed);
    }
    if (change.state == scheduledTaskChangeAlreadyActive) {
      return _okCard(
        target,
        commands,
        summary: '「${target.title}」本来就是生效中',
        missedCount: change.missedCount,
        note: '不需要恢复，也没有补跑询问。',
      );
    }
    final confirmation = change.confirmationId;
    if (change.state == scheduledTaskChangeCatchUpPending &&
        confirmation != null &&
        confirmation.isNotEmpty) {
      final point = change.catchUpPointMs;
      final pointLabel = point == null ? '上一次' : scheduledTaskLocalStamp(point);
      final info = ConfirmInfo(
        confirmationId: confirmation,
        question: '「${target.title}」已恢复，要补跑暂停期间错过的那一次吗？',
        scope:
            '暂停期间错过 ${change.missedCount} 次，最近一次是 $pointLabel。'
            '补跑会按原动作再执行一次（${scheduledTaskActionLabel(target)}）；'
            '不补跑就只保留错过次数，从现在起按周期继续。',
        irreversible: '不补跑时，暂停期间错过的内容不会自动补发。',
        destructive: false,
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.schedule, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: info.confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
          destructive: false,
        ),
        data: <String, Object>{'module': 'scheduled_task', 'id': target.id},
      );
    }
    return _okCard(
      target,
      commands,
      summary: '已恢复 · ${target.title}',
      missedCount: change.missedCount,
      note: '从下一个周期继续；恢复后不会自动补跑暂停期间的执行。',
    );
  }

  /// 恢复 / 补跑的成功卡（执行后**重读**任务：恢复会抬水位、补跑会写执行结果，
  /// 一次性任务可能就此结束——不拿操作前的旧记录算「下次执行」）。
  Future<ToolResult> _okCard(
    ScheduledTaskRecord task,
    ScheduledTaskCommands commands, {
    required String summary,
    required int missedCount,
    required String note,
  }) async {
    final reread = await commands.list();
    final live = reread.ok
        ? reread.tasks.firstWhere(
            (ScheduledTaskRecord t) => t.id == task.id,
            orElse: () => task,
          )
        : task;
    final restored = live.copyWith(status: scheduledTaskStatusActive);
    final next = commands.nextRunOf(restored);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: summary,
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('触发规则', scheduledTaskTriggerLabel(restored.trigger)),
          field(
            '下次执行',
            scheduledTaskNextRunLabel(restored, next, commands.zone),
          ),
          field(
            '状态',
            scheduledTaskStatusLabel(
              restored,
              oncePhase: commands.oncePhaseOf(restored),
            ),
          ),
          if (missedCount > 0) numberField('暂停期间错过', '$missedCount 次'),
        ],
        disclosures: <CardDisclosure>[
          CardDisclosure(text: note, tone: 'hint'),
          const CardDisclosure(
            text: kScheduledTaskSystemBoundaryNote,
            tone: 'hint',
          ),
          const CardDisclosure(text: kScheduledTaskTimingNote, tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'scheduled_task', 'id': task.id},
    );
  }
}

/// `scheduled_task.run` —— 手动执行一次（真发提醒、写执行结果）。
class ScheduledTaskRunTool extends _ScheduledTaskTool {
  /// 构造工具。
  const ScheduledTaskRunTool()
    : super(
        id: 'scheduled_task.run',
        description:
            '手动执行一次定时任务：立刻发提醒 / 建待办 / 建日程，并记下这次执行结果。'
            '还没到点的那一次到点照常执行；已经过了点但还没执行的那一次，算这次'
            '手动执行做过、不再补发。已暂停的任务不能手动执行，要先恢复。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标任务 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标标题关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = services.scheduledTaskCommands;
    if (commands == null) return noDataLayer();
    final (task, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    final target = task!;

    final change = await commands.runNow(target.id);
    if (!change.ok) {
      // 执行失败 / 拒绝：**无成功文案**，原因如实透出（不自动重试，§3.4 :595）。
      return fail(change.reason ?? CommandOutcome.reasonSaveFailed);
    }
    // 执行成功后重读任务（lastRunAt / lastResult 已写回；下次时间按读侧投影现算）。
    final reread = await commands.list();
    if (!reread.ok) {
      // 写回了但读不出来：如实说「执行了、结果读不出来」，不伪造字段。
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.schedule,
          summary: '已执行一次 · ${target.title}',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          disclosures: <CardDisclosure>[
            CardDisclosure(
              text:
                  '执行结果已经写回，但任务表读不出来（${reread.state}），'
                  '这次没法展示最新状态。',
              tone: 'hint',
            ),
          ],
        ),
        data: <String, Object>{'module': 'scheduled_task', 'id': target.id},
      );
    }
    final latest = reread.tasks.firstWhere(
      (ScheduledTaskRecord t) => t.id == target.id,
      orElse: () => target,
    );
    final next = commands.nextRunOf(latest);
    final ranAt = change.catchUpPointMs;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已执行一次 · ${latest.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (ranAt != null) field('执行时间', scheduledTaskLocalStamp(ranAt)),
          field('执行结果', scheduledTaskLastResultLabel(latest)),
          field('触发规则', scheduledTaskTriggerLabel(latest.trigger)),
          field('下次执行', scheduledTaskNextRunLabel(latest, next, commands.zone)),
        ],
        disclosures: <CardDisclosure>[
          const CardDisclosure(
            text:
                '手动执行不影响还没到点的那一次（到点照常执行）；已经过了点但'
                '还没执行的那一次，算这次手动执行做过、不再补发。'
                '$kScheduledTaskTimingShort',
            tone: 'hint',
          ),
          const CardDisclosure(
            text: kScheduledTaskSystemBoundaryNote,
            tone: 'hint',
          ),
        ],
      ),
      data: <String, Object>{
        'module': 'scheduled_task',
        'id': latest.id,
        'verdict': change.state,
        'runAt': ranAt ?? 0,
        'result': latest.lastResult ?? '',
      },
    );
  }
}

/// 排序用的「算不出来」占位（远未来；不参与展示）。
const int _kFarFuture = 8640000000000000;
