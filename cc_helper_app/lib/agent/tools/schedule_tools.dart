// ============================================================================
// agent/tools/schedule_tools.dart —— 日程工具族（P1-1 新域）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-1（第七域 schedule；手动录入 + 对话创建；第一期不做
//       系统日历同步）+ notes_tools.dart 的命令层模式（写路径只经命令层；
//       确认门 OV-6；多候选歧义阶梯）
//
// 【口径要点】
//   · **写路径只经 [ScheduleCommands]**（本层不另开第二条落库路径）；
//   · 日期参数先经客户端相对词解析（今天/明天/后天/周几 → 设备今天换算；
//     认不出 → 追问一次，**未答不落库**，OV-5 不猜）；
//   · 时刻落库一律 `HH:mm`（24 小时制）；「明天下午三点」由客户端直解
//     （PA-1A：同一解析器先数字形 `15:00`、再中文形「下午三点」）；中文午夜
//     零点按次日 00:00、落库日期 +1 并卡片明示（B5 / D2）；`schedule.add`
//     的开始时刻（中文说法）认不出 → 先记成全天（`startTime` 留空）、结束
//     时刻也不落库并标「时刻未定」（M3）；纯数字形非法（如 `25:00`）仍走
//     既有失败卡（M2）；开始时刻没定住（没给或认不出）时结束时刻不解析、
//     不追问、不落库（M6 / M7：不向用户承诺一个马上被丢的时刻）；
//     `schedule.update` 认不出 → 追问一次、不改既有时刻（不静默改时间）；
//   · 缺开始时刻 = 全天事件；新建未显式指定提醒 → 默认**开始时刻准点提醒**
//     （`mode:'atDeadline'`，命令层落库）；
//   · 删除走确认门（OV-6）；多关键词命中 → 候选卡，不猜；
//   · 重复只存规则不另存多份：查询 / 今天页按发生展开；提醒取「下一场」。
// ============================================================================

import '../../notify/todo_alarm_bridge.dart' show managedAlarmError;
import '../../core_logic/todo/todo.dart'
    show
        todoReminderChannels,
        todoReminderModes,
        todoReminderOffsets,
        todoReminderSounds;
import '../../storage/envelope.dart' show ScheduleEvent;
import '../../storage/storage_service.dart' show ScheduleStore;
import '../card_helpers.dart';
import '../commands/command_outcome.dart';
import '../commands/schedule_commands.dart';
import '../commands/todo_commands.dart'
    show errEstimatedMinutesInvalid, kTodoEstimatedMinutesRangeText;
import '../data_repositories.dart';
import '../date_utils.dart' show addDays, formatIsoDate, parseIsoDate;
import '../domain_models.dart';
import '../json_utils.dart' show asString;
import '../schedule_rules.dart'
    show
        kScheduleRepeats,
        scheduleDisplayTime,
        scheduleNextOccurrence,
        scheduleOccurrencesInRange,
        scheduleRepeatLabel;
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import 'date_arg.dart';
import 'todo_tools.dart' show readEstimatedMinutesArg, todoReminderLabel;

/// 日程工具族（5 项）。
class ScheduleTools {
  /// 构造工具族（无状态）。
  const ScheduleTools();

  /// 全部日程工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    ScheduleAddTool(),
    ScheduleQueryTool(),
    ScheduleUpdateTool(),
    ScheduleDeleteTool(),
    ScheduleToTodoTool(),
  ];
}

/// 日程工具基类（命令层取用 + 目标定位 + 原因码渲染）。
abstract class _ScheduleTool extends ToolSpec {
  /// 构造工具。
  const _ScheduleTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.schedule);

  /// 取日程命令层（未接 → 如实失败，不静默成功）。
  ScheduleCommands commandsOf(ToolContext ctx) {
    final services = ctx.requireServices();
    final commands = services.scheduleCommands;
    if (commands == null) {
      throw const ToolReadException('日程存储还没接上，这条操作暂时用不了。');
    }
    return commands;
  }

  /// 稳定原因码 → 可读文案（两入口同因：数据中心表单按同一码表渲染）。
  String reasonText(String code) {
    switch (code) {
      case 'plan_conflict':
        return '日程在确认期间发生变化，请重新核对。';
      case CommandOutcome.reasonNotFound:
        return '没找到这场日程，可能已经被删了。';
      case CommandOutcome.reasonReadFailed:
        return '日程数据读不出来，这次没有改动任何数据。';
      case CommandOutcome.reasonSaveFailed:
        return '日程没能写进去，可以再试一次。';
      case CommandOutcome.reasonInvalidInput:
        return '这场日程缺了要改的内容，至少要给一项。';
      case errScheduleTitleEmpty:
        return '标题不能是空的。';
      case errScheduleTitleTooLong:
        return '标题最多 50 个字，这场没记上。';
      case errScheduleStartDateInvalid:
        return '开始日期要写成真实日期（YYYY-MM-DD，或者说今天 / 明天 / 后天 / 周几）。';
      case errScheduleTimeInvalid:
        return _kScheduleTimeShapeHint;
      case errScheduleEndBeforeStart:
        return '结束不能早于开始；只给结束时刻时也要给结束日期。';
      case errScheduleEndTimeWithoutStart:
        // PA-1A · M7：结束时刻没有开始时刻可依附 → 专用提示，不复用
        // 「结束早于开始」的文案。
        return '只给了结束时刻、没给开始时刻：先补一个开始时刻；'
            '只记全天的话，结束时刻也不用给。';
      case errScheduleEndDateRequired:
        // PA-1A · M5：取消重复后事件变成单场，结束时刻必须配结束日期。
        return '取消重复后这场就是单场日程，有结束时刻就要配结束日期：'
            '先补一个结束日期，或把结束时刻清掉再取消重复。';
      case errScheduleLocationTooLong:
        return '地点最多 100 个字，这场没记上。';
      case errScheduleNoteTooLong:
        return '备注最多 200 个字，这场没记上。';
      case errScheduleRepeatInvalid:
        return '重复只能是不重复 / 每天 / 每周 / 每月 / 每年。';
      case errScheduleReminderInvalid:
        return '提醒设置不对：提前档要选一个档位，自定义提醒要有日期和时刻。';
      case errEstimatedMinutesInvalid:
        // PA-1A · C1 / T2：与待办同一份范围文案（命令层稳定码 → 用户可读）。
        return kTodoEstimatedMinutesRangeText;
      default:
        return '这场没能记上（$code）。';
    }
  }

  /// 命令失败 → 失败卡（OV-2：如实失败，无成功文案）。
  ToolResult failOf(String code) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '这场日程没记上',
      reason: reasonText(code),
    ),
  );

  /// 读侧：损坏 / 读失败 → [ToolReadException]（不伪装空库）。
  Future<List<ScheduleEvent>> readAll(ScheduleCommands commands) async {
    final state = await commands.store.loadState();
    if (ScheduleStore.isReadError(state.state)) {
      throw const ToolReadException('日程数据读不出来（存储可能损坏）。');
    }
    final events = List<ScheduleEvent>.of(state.events);
    events.sort((a, b) {
      final byDate = a.startDate.compareTo(b.startDate);
      if (byDate != 0) return byDate;
      final byTime = (a.startTime ?? '24:00').compareTo(b.startTime ?? '24:00');
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return events;
  }

  /// 按关键词定位一场（0 → 失败；1 → 命中；多 → 候选卡，不猜）。
  ///
  /// 命中顺序：id 精确命中优先；否则关键词搜「标题 / 地点 / 备注」。
  /// ⚠️ 候选行 payload 携带**发起工具来源**（`originToolId` + 剥离目标字段后
  ///   的 `originArgs`），候选卡「确定」按原工具重放（B05-1/C03-1）。
  Future<(ScheduleEvent?, ToolResult?)> resolveTarget(
    ScheduleCommands commands,
    Map<String, Object> args,
  ) async {
    final toolId = this.id;
    final all = await readAll(commands);
    final id = asString(args['id']);
    if (id != null && id.isNotEmpty) {
      for (final event in all) {
        if (event.id == id) return (event, null);
      }
      return (null, _notFound(id));
    }
    final keyword = asString(args['keyword']) ?? asString(args['title']);
    if (keyword == null || keyword.isEmpty) {
      return (null, _needTarget());
    }
    final hits = all.where((event) => _matches(event, keyword)).toList();
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = <CardRow>[
      for (final event in hits)
        CardRow(
          title: event.title,
          tag: _whenLabel(event, event.startDate),
          value: event.location ?? scheduleRepeatLabel(event.repeat),
          payload: <String, Object>{
            'id': event.id,
            'originToolId': toolId,
            'originArgs': originArgsOf(args),
          },
        ),
    ];
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.schedule,
          summary: '找到 ${hits.length} 场相关的日程',
          question: '是哪一场？',
          candidates: rows,
          hint: '选一场再确定，也可以说得更具体一点。',
        ),
        followUp: CandidatesFollowUp(question: '是哪一场？', candidates: rows),
      ),
    );
  }

  ToolResult _notFound(String what) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '没有找到相关日程',
      reason: '没有找到「$what」相关的日程。',
    ),
  );

  ToolResult _needTarget() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '要处理哪一场日程？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'target',
      question: '要处理哪一场日程？说个标题里的词就行。',
    ),
  );
}

/// 关键词是否命中（标题 / 地点 / 备注）。
bool _matches(ScheduleEvent event, String keyword) =>
    event.title.contains(keyword) ||
    (event.location?.contains(keyword) ?? false) ||
    event.note.contains(keyword);

/// 某发生日的展示时间（`2026-12-10 15:00–16:00` / `2026-12-10 全天`）。
String _whenLabel(ScheduleEvent event, String occurrenceDate) {
  final end = event.endDate;
  final date = end != null && end.isNotEmpty && end != occurrenceDate
      ? '$occurrenceDate–$end'
      : occurrenceDate;
  return '$date ${scheduleDisplayTime(event)}';
}

/// 日期参数解析出口：要么带值，要么带一张**已产出**的工具卡（短路，不落库）。
sealed class ScheduleArgResolution {
  /// 构造。
  const ScheduleArgResolution();
}

/// 解析成功。
class ScheduleArgValue extends ScheduleArgResolution {
  /// 构造。
  const ScheduleArgValue({this.reminder});

  /// 组装好的提醒配置（null = 未提供）。
  final Map<String, dynamic>? reminder;
}

/// 追问 / 失败卡（调用方直接 return 这张卡）。
class ScheduleArgCard extends ScheduleArgResolution {
  /// 构造。
  const ScheduleArgCard(this.result);

  /// 已产出的卡。
  final ToolResult result;
}

/// 「时刻未定」标记（PA-1A · 步骤 4）：开始时刻认不出时先记成全天、时刻留空，
/// 卡片上如实标这一句（设计 :438-:439；与待办侧 `kTodoTimeUndetermined` 同文）。
const String kScheduleTimeUndetermined = '时刻未定';

/// 时刻形状非法的提示句（非中文输入但解析不出 `HH:mm`，如 `25:00`）。
///
/// `reasonText(errScheduleTimeInvalid)` 与工具内其它失败路径共用这一句，
/// 避免两处文案漂移。
const String _kScheduleTimeShapeHint = '时刻要写成 HH:mm（24 小时制），比如 09:30 或 15:00。';

/// 入参是否含中日韩统一表意文字（即是否是「中文时刻」的说法）。
///
/// 只用于区分降级路径：非中文（数字形 / ASCII）但解析不出 → 保持既有失败
/// 口径（数字形兜底行为不变）；中文说法解析不出 → 走全天降级 / 追问。
bool _containsChinese(String text) => RegExp(r'[\u4e00-\u9fff]').hasMatch(text);

/// 日程「日期 + 时刻」参数的解析出口（PA-1A · 步骤 4）：要么带值，要么带一张
/// **已产出**的追问 / 失败卡（短路，不落库）。
sealed class ScheduleDateTimeArgResolution {
  /// 构造。
  const ScheduleDateTimeArgResolution();
}

/// 解析成功（[time] 为 null：本来没给，或 [timeUndetermined] = 时刻未定）。
class ScheduleDateTimeArgValue extends ScheduleDateTimeArgResolution {
  /// 构造。
  const ScheduleDateTimeArgValue({
    this.date,
    this.time,
    this.dayOffset = 0,
    this.timeUndetermined = false,
  });

  /// 落库用日期（`YYYY-MM-DD`，已并入跨天偏移；null = 日期参数没给）。
  final String? date;

  /// 落库用时刻（严格 `HH:mm`；null = 时刻没给 / 时刻未定）。
  final String? time;

  /// 时刻带来的跨天偏移（`0` / `1`；[date] 已加过）：卡片明示用（B5 / D2）。
  final int dayOffset;

  /// 时刻认不出、按「先记成全天」降级（设计 :438-:439）。
  final bool timeUndetermined;
}

/// 追问 / 失败卡（调用方直接 `return` 这张卡）。
class ScheduleDateTimeArgCard extends ScheduleDateTimeArgResolution {
  /// 构造。
  const ScheduleDateTimeArgCard(this.result);

  /// 已产出的卡。
  final ToolResult result;
}

/// 解析日程的「日期 + 时刻」（PA-1A · 步骤 4：与待办同一解析器）。
///
/// 【解析顺序】[resolveDateTimeArg]：时刻**先数字形** [normalizeTimeArg]
/// （老 LLM 翻译路径 `15:00` 原样归一化、行为不变），**再中文形**
/// [normalizeChineseTimeArg]（「下午三点」→ `15:00`、「晚上七点半」→ `19:30`）。
/// 中文午夜零点（「晚上 / 凌晨 / 半夜十二点」）按次日 00:00、日期 +1（B5 / D2）。
///
/// 【认不出 → 不猜、不静默丢】
///   · 非中文（数字形 / ASCII）且 `HH:mm` 解析不出（如 `25:00`）→ 既有失败
///     口径（数字形兜底行为不变）；
///   · 日期认不出 → 追问日期，已解析时刻回显、不丢（设计 :432）；
///   · 日期已解析、时刻认不出 → [degradeTimeToAllDay] ? 记成全天（`startTime`
///     留空、[ScheduleDateTimeArgValue.timeUndetermined] = true，卡片标「时刻
///     未定」）: 追问时刻（不猜、不静默改既有时刻）；
///   · 只给时刻没给日期 → [baseDate] 承接跨天偏移（`schedule.update` 改既有
///     日程）；无 [baseDate] → 追问日期（已解析时刻回显）。
///   · [ignoreTime] = true（PA-1A · M6 / M7）：**完全不看时刻参数**——不解析、
///     不追问、不因数字形非法而失败；日期照常解析保留。用于开始时刻没定住
///     （没给或认不出）的 add：结束时刻随后不会落库，不该再向用户承诺它。
ScheduleDateTimeArgResolution resolveScheduleDateTimeArg(
  Map<String, Object> args,
  ToolContext ctx, {
  String dateField = 'startDate',
  String timeField = 'startTime',
  String? baseDate,
  bool degradeTimeToAllDay = false,
  bool ignoreTime = false,
}) {
  final rawTimeArg = ignoreTime ? null : args[timeField];
  final timeText = rawTimeArg == null ? '' : rawTimeArg.toString().trim();
  // ⚠️ 非中文（数字形 / ASCII）但 `HH:mm` 解析不出 → 保持既有失败口径
  //   （数字形兜底行为不变，如 `25:00`）；中文说法解析不出 → 走下面的
  //   全天降级 / 追问（PA-1A）。
  if (timeText.isNotEmpty &&
      !_containsChinese(timeText) &&
      normalizeTimeArg(timeText) == null) {
    return ScheduleDateTimeArgCard(_timeShapeFail());
  }
  final resolution = resolveDateTimeArg(
    args[dateField],
    rawTimeArg,
    ctx.todayIso(),
  );
  switch (resolution) {
    case DateTimeArgAbsent():
      return const ScheduleDateTimeArgValue();
    case DateTimeArgResolved(:final iso, :final hhmm, :final dayOffset):
      return ScheduleDateTimeArgValue(
        date: iso,
        time: hhmm,
        dayOffset: dayOffset,
      );
    case DateTimeArgTimeOnly(:final hhmm, :final dayOffset):
      if (baseDate == null || baseDate.isEmpty) {
        return ScheduleDateTimeArgCard(
          _askScheduleDateForTime(
            fieldName: dateField,
            time: hhmm,
            dayOffset: dayOffset,
          ),
        );
      }
      return ScheduleDateTimeArgValue(
        date: _shiftDateByDays(baseDate, dayOffset),
        time: hhmm,
        dayOffset: dayOffset,
      );
    case DateTimeArgTimeUnknown(:final iso, :final rawTime):
      if (degradeTimeToAllDay) {
        return ScheduleDateTimeArgValue(date: iso, timeUndetermined: true);
      }
      final hasBase = baseDate != null && baseDate.isNotEmpty;
      return ScheduleDateTimeArgCard(
        _askScheduleTime(
          fieldName: timeField,
          date: iso ?? (hasBase ? baseDate : null),
          rawTime: rawTime,
        ),
      );
    case DateTimeArgDateUnknown(:final date):
      return ScheduleDateTimeArgCard(
        _askScheduleDate(
          fieldName: dateField,
          date: date,
          timeUndetermined: timeText.isNotEmpty && date.resolvedTime == null,
        ),
      );
  }
}

/// 时刻形状失败卡（与 `reasonText(errScheduleTimeInvalid)` 同一句）。
ToolResult _timeShapeFail() => ToolResult(
  status: ToolStatus.failed,
  card: failureCard(
    module: CardModule.schedule,
    summary: '这场日程没记上',
    reason: _kScheduleTimeShapeHint,
  ),
);

/// 日期加天数（跨天偏移并入日期）；[days] 为 `0` → 原样返回。
String _shiftDateByDays(String iso, int days) {
  if (days == 0) return iso;
  final parsed = parseIsoDate(iso);
  if (parsed == null) return iso;
  return formatIsoDate(addDays(parsed, days));
}

/// 追问具体日期（日期词表外 / 非真实日期 → 不猜，不落库）。
///
/// [date] 的 `resolvedTime` 非空 → 时刻已解析、回显在追问卡上、不丢（设计 :432）；
/// [timeUndetermined] → 时刻给了但认不出，卡片标「时刻未定」。
ToolResult _askScheduleDate({
  // 参数名避开顶层 field() helper（card_helpers.dart）：同名会遮蔽它，
  // 卡片 fields 里的 field(...) 调用就变成调用 String。
  required String fieldName,
  required DateArgUnknown date,
  bool timeUndetermined = false,
}) {
  final time = date.resolvedTime;
  final tail = time == null ? '没答之前这场先不记。' : '时刻先按 $time 记着，没答之前这场先不记。';
  // ⚠️ T6：午夜零点的 +1 天不能丢（B5 / D2），日期追问时一并说明。
  final crossDayTail = date.dayOffset == 1 ? '「十二点」按次日零点记，日期定了会加一天。' : '';
  return ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
      fields: <CardField>[
        if (time != null) field('时刻', time),
        if (time == null && timeUndetermined)
          field('时刻', kScheduleTimeUndetermined),
      ],
    ),
    followUp: MissingFieldFollowUp(
      field: fieldName,
      question:
          '「${date.raw}」我没法确定是哪天。说个具体日期好吗（YYYY-MM-DD，'
          '或者说今天 / 明天 / 后天 / 周几）？$tail$crossDayTail',
    ),
  );
}

/// 追问日期（时刻已解析：回显时刻、不丢；设计 :432 的同一纪律）。
ToolResult _askScheduleDateForTime({
  required String fieldName,
  required String time,
  int dayOffset = 0,
}) {
  final label = fieldName == 'endDate' ? '结束日期' : '开始日期';
  final tail = dayOffset == 1 ? '「十二点」按次日零点记，日期定了会加一天。' : '';
  return ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
      fields: <CardField>[field('时刻', time)],
    ),
    followUp: MissingFieldFollowUp(
      field: fieldName,
      question: '这场定在「$time」，$label是哪天？日程要有$label才记得上。$tail',
    ),
  );
}

/// 追问具体时刻（日期已解析、时刻认不出 → 不猜；B1 / B2 / D4）。
///
/// 卡片标「时刻未定」并回显已解析日期（设计 :438-:439）；不写库、不静默改
/// 已有时刻。
ToolResult _askScheduleTime({
  required String fieldName,
  required String rawTime,
  String? date,
}) {
  return ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '还差一个时刻',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
      fields: <CardField>[
        if (date != null) field('日期', date),
        field('时刻', kScheduleTimeUndetermined),
      ],
    ),
    followUp: MissingFieldFollowUp(
      field: fieldName,
      question:
          '「$rawTime」是几点我没法确定。说个具体时刻好吗（比如「下午三点」'
          '「晚上七点半」，或 15:00）？没答之前先不记这个时刻。',
      fallbackHint: '不说就先不记这个时刻；日期和标题不会丢。',
    ),
  );
}

/// 追问开始日期（`schedule.add` 必填字段：日期定了才能落库）。
ToolResult _askScheduleStartDate({
  required String title,
  bool timeUndetermined = false,
}) {
  final question = timeUndetermined
      ? '「$title」是哪天？日期定了先按全天记（时刻未定）。'
      : '「$title」是哪天？说个具体日期（YYYY-MM-DD，或者说今天 / 明天 / 后天 / 周几）。';
  return ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.schedule,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
      fields: <CardField>[
        if (timeUndetermined) field('时刻', kScheduleTimeUndetermined),
      ],
    ),
    followUp: MissingFieldFollowUp(field: 'startDate', question: question),
  );
}

/// 「十二点」按次日零点的明示文案（B5 / D2）：日期 +1 时必须说清楚。
String _scheduleMidnightNote(String iso, String todayIso) {
  final today = parseIsoDate(todayIso);
  final tomorrow = today == null ? null : formatIsoDate(addDays(today, 1));
  if (iso == tomorrow) {
    return '「十二点」按次日零点记：已记为明天 00:00（$iso）。';
  }
  return '「十二点」按次日零点记：已记为 $iso 00:00（日期加了一天）。';
}

/// 跨天零点（B5 / D2）的卡片披露：日期被 +1 天时必须明示，不静默改日期。
List<CardDisclosure> _scheduleCrossDayDisclosures({
  required String? iso,
  required String? time,
  required int dayOffset,
  required String todayIso,
}) {
  if (dayOffset != 1 || time != '00:00' || iso == null) {
    return const <CardDisclosure>[];
  }
  return <CardDisclosure>[
    CardDisclosure(text: _scheduleMidnightNote(iso, todayIso), tone: 'hint'),
  ];
}

/// 组装提醒配置参数（与待办 v2 同形；命令层闭集校验的前置形状检查）。
ScheduleArgResolution buildScheduleReminderArg(Map<String, Object> args) {
  ToolResult fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.schedule,
      summary: '这场没能记上',
      reason: reason,
    ),
  );

  final mode =
      asString(args['reminderMode']) ??
      (args.containsKey('reminderChannel') ? 'atDeadline' : null);
  if (mode == null || mode.isEmpty) return const ScheduleArgValue();
  if (!todoReminderModes.contains(mode)) {
    return ScheduleArgCard(fail('提醒模式只能是 提前档 / 截止时 / 自定义 / 关闭。'));
  }
  final reminder = <String, dynamic>{'mode': mode};
  final sound = asString(args['reminderSound']);
  if (sound != null && sound.isNotEmpty) {
    if (!todoReminderSounds.contains(sound)) {
      return ScheduleArgCard(fail('提醒声音只能是 静默 / 有声。'));
    }
    reminder['sound'] = sound;
  }
  final channel = asString(args['reminderChannel']);
  if (channel != null && channel.isNotEmpty) {
    if (!todoReminderChannels.contains(channel)) {
      return ScheduleArgCard(fail('提醒方式只能是 通知栏 / 闹钟。'));
    }
    reminder['channel'] = channel;
  }
  if (mode == 'offset') {
    final offset = asString(args['reminderOffset']) ?? '';
    if (!todoReminderOffsets.contains(offset)) {
      return ScheduleArgCard(fail('提前档要选一个：10 分钟 / 1 小时 / 1 天 / 7 天。'));
    }
    reminder['offset'] = offset;
  }
  if (mode == 'custom') {
    final dateArg = asString(args['reminderDate']);
    var date = dateArg ?? '';
    if (date.isNotEmpty) {
      final parsed = parseIsoDate(date);
      if (parsed == null) {
        return ScheduleArgCard(fail('自定义提醒日期要写成真实日期（YYYY-MM-DD）。'));
      }
      date = formatIsoDate(parsed);
    }
    final time = normalizeTimeArg(args['reminderTime']);
    if (date.isEmpty || time == null) {
      return ScheduleArgCard(fail('自定义提醒要有日期和时刻（YYYY-MM-DD + HH:mm）。'));
    }
    reminder['customAt'] = <String, dynamic>{'dateKey': date, 'time': time};
  }
  return ScheduleArgValue(reminder: reminder);
}

/// 事件 → 结果卡字段（标题 / 时间 / 地点 / 重复 / 提醒 / 备注）。
///
/// [timeUndetermined] → 开始时刻认不出、已按全天记：在「时间」后加一行
/// 「时刻：时刻未定」（设计 :438-:439）。
List<CardField> scheduleFields(
  ScheduleEvent event,
  String occurrenceDate, {
  bool timeUndetermined = false,
}) {
  return <CardField>[
    field('标题', event.title),
    field('时间', _whenLabel(event, occurrenceDate)),
    if (timeUndetermined) field('时刻', kScheduleTimeUndetermined),
    if (event.estimatedMinutes != null)
      field('预估', '${event.estimatedMinutes} 分钟'),
    if (event.location != null && event.location!.isNotEmpty)
      field('地点', event.location!),
    field('重复', scheduleRepeatLabel(event.repeat)),
    field('提醒', todoReminderLabel(event.reminder)),
    if (event.note.isNotEmpty) field('备注', event.note),
  ];
}

/// `schedule.add` —— 新建一场日程。
class ScheduleAddTool extends _ScheduleTool {
  /// 构造工具。
  const ScheduleAddTool()
    : super(
        id: 'schedule.add',
        description:
            '新建一场日程。标题必填；开始日期必填（相对词如今天/明天/后天/'
            '周几可以直接给，客户端按设备今天换算）；开始时刻可选，可以是 '
            'HH:mm（如 15:00），也可以直接说「下午三点」「晚上七点半」，客户端'
            '解析、别自己猜上下午；开始时刻不给 = 全天，认不出时也先记成全天'
            '并标「时刻未定」；预估时长可选（分钟，5–480、步进 5）；结束日期/时刻、'
            '地点、备注、重复（每天/每周/每月/'
            '每年/不重复）可选；提醒可选（默认 = 开始时刻准点提醒，也可选'
            '提前档 / 截止时 / 自定义日期时刻 / 关闭）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'title': <String, Object>{'type': 'string', 'description': '标题（1–50 字）。'},
      'startDate': <String, Object>{
        'type': 'string',
        'description': '开始日期 YYYY-MM-DD；相对词（今天/明天/后天/周几）也可以，客户端换算。',
      },
      'startTime': <String, Object>{
        'type': 'string',
        'description':
            '开始时刻 HH:mm（24 小时制，如 15:00），也可以直接给中文时刻'
            '（如「下午三点」「晚上七点半」），客户端解析。不给 = 全天。',
      },
      'endDate': <String, Object>{
        'type': 'string',
        'description': '结束日期 YYYY-MM-DD（跨天事件用；不跨天可不给）。',
      },
      'endTime': <String, Object>{
        'type': 'string',
        'description':
            '结束时刻 HH:mm，也可以给中文时刻；'
            '给了结束时刻就必须同时给结束日期（重复日程除外：重复日程忽略结束日期），'
            '并且要先给开始时刻（没给开始时刻时结束时刻不记）。',
      },
      'estimatedMinutes': <String, Object>{
        'type': 'integer',
        'description':
            '预估时长（分钟；5–480、步进 5）。不给 = 未填；'
            '只有开始时刻、没有结束时刻时，时间块按它计算。',
      },
      'location': <String, Object>{
        'type': 'string',
        'description': '地点（≤100 字）。',
      },
      'note': <String, Object>{'type': 'string', 'description': '备注（≤200 字）。'},
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '重复规则，默认 none（不重复）。',
      },
      'reminderMode': <String, Object>{
        'type': 'string',
        'enum': <String>['offset', 'atDeadline', 'custom', 'off'],
        'description':
            '提醒模式：offset 提前档 / atDeadline 开始时 / custom 自定义日期时刻 / '
            'off 关闭。不给 = 开始时刻准点提醒。',
      },
      'reminderOffset': <String, Object>{
        'type': 'string',
        'enum': <String>['10m', '1h', '1d', '7d'],
        'description': '提前档（reminderMode=offset 时必填）：10 分钟 / 1 小时 / 1 天 / 7 天。',
      },
      'reminderDate': <String, Object>{
        'type': 'string',
        'description': '自定义提醒日期 YYYY-MM-DD（reminderMode=custom 时必填）。',
      },
      'reminderTime': <String, Object>{
        'type': 'string',
        'description': '自定义提醒时刻 HH:mm（reminderMode=custom 时必填）。',
      },
      'reminderSound': <String, Object>{
        'type': 'string',
        'enum': <String>['silent', 'sound'],
        'description': '单条声音：silent 静默 / sound 有声。默认静默。',
      },
      'reminderChannel': <String, Object>{
        'type': 'string',
        'enum': <String>['notification', 'alarm'],
        'description':
            '提醒方式：notification 通知栏（默认）/ alarm 闹钟。'
            '由 CC Helper 管理响铃。',
      },
    },
    'required': <String>['title', 'startDate'],
  };

  @override
  List<String> get askableFields => <String>['title', 'startDate'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final title = (asString(args['title']) ?? '').trim();
    if (title.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.schedule,
          summary: '还差一点信息',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'title',
          question: '这场日程叫什么？',
        ),
      );
    }
    // ⚠️ PA-1A（步骤 4）：开始日期 + 开始时刻走**统一解析器**——中文时刻
    //   （「下午三点」）客户端直解，数字形 `15:00`（老 LLM 翻译路径）兜底；
    //   中文午夜零点按次日 00:00、日期 +1 并卡片明示（B5 / D2）；时刻认不出 →
    //   先记成全天并标「时刻未定」（设计 :438-:439），不猜、不静默丢日期。
    final startArg = resolveScheduleDateTimeArg(
      args,
      ctx,
      degradeTimeToAllDay: true,
    );
    if (startArg is ScheduleDateTimeArgCard) return startArg.result;
    final start = startArg as ScheduleDateTimeArgValue;
    final startDate = start.date;
    if (startDate == null || startDate.isEmpty) {
      return _askScheduleStartDate(
        title: title,
        timeUndetermined: start.timeUndetermined,
      );
    }
    final startTime = start.time;
    // ⚠️ M6 / M7：开始时刻没定住（没给 = 全天，或认不出已降级）时**不解析、
    //   不追问结束时刻**——它随后不会落库（见下），追问卡会承诺一个马上被丢
    //   的时刻；数字形非法的结束时刻也不该让整条 add 失败。`endDate` 仍单独
    //   解析保留（日期跨度与开始时刻是否定住无关）。
    final rawEndTime = (asString(args['endTime']) ?? '').trim();
    final ignoreEndTime = start.timeUndetermined || startTime == null;
    final endArg = resolveScheduleDateTimeArg(
      args,
      ctx,
      dateField: 'endDate',
      timeField: 'endTime',
      ignoreTime: ignoreEndTime,
    );
    if (endArg is ScheduleDateTimeArgCard) return endArg.result;
    final end = endArg as ScheduleDateTimeArgValue;
    final endDate = end.date;
    // ⚠️ M3 / M7：开始时刻没定住时不落结束时刻——否则会得到 startTime=null
    //   且 endTime 非空的事件：时间轴按全天把它列入「未排入」，卡片只显示
    //   「全天」，「到下午三点」没有任何可见效果，结束时刻成了不可见数据。
    //   `endDate` 保留（它代表日期跨度）；被放下的结束时刻在结果卡披露里
    //   如实说明。
    final droppedEndTime = ignoreEndTime && rawEndTime.isNotEmpty;
    final endTime = ignoreEndTime ? null : end.time;
    final repeatArg = asString(args['repeat']) ?? 'none';
    if (!kScheduleRepeats.contains(repeatArg)) {
      return failOf(errScheduleRepeatInvalid);
    }
    final reminderArg = buildScheduleReminderArg(args);
    if (reminderArg is ScheduleArgCard) return reminderArg.result;
    final reminder = (reminderArg as ScheduleArgValue).reminder;
    final alarmError = await managedAlarmError(
      channel: reminder?['channel'],
      mode: reminder?['mode'],
    );
    if (alarmError != null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.schedule,
          summary: '闹钟未保存',
          reason: alarmError,
        ),
      );
    }
    // ⚠️ PA-1A · C1 / T2：预估时长经工具参数直达命令层（同一份 5–480 /
    //   步进 5 校验；非法整次拒绝，不截断、不钳制）。
    final estimated = readEstimatedMinutesArg(args);
    if (!estimated.valid) return failOf(errEstimatedMinutesInvalid);
    final outcome = await commands.add(
      title: title,
      startDate: startDate,
      startTime: startTime,
      endDate: endDate,
      endTime: endTime,
      location: asString(args['location'])?.trim(),
      note: (asString(args['note']) ?? '').trim(),
      repeat: repeatArg == 'none' ? null : repeatArg,
      reminder: reminder,
      estimatedMinutes: estimated.value,
      // ⚠️ AD-039①：对话轮来源如实落库（voice=语音轮 / chat=打字轮 /
      //   manual=卡片动作等兜底），不再一律压成 manual。
      source: switch (ctx.source) {
        RecordSource.voice => 'voice',
        RecordSource.chat => 'chat',
        RecordSource.device => 'manual',
        RecordSource.manual => 'manual',
      },
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final event = ScheduleEvent.fromMap(
      (outcome.data! as Map<String, dynamic>)['event']! as Map<String, dynamic>,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已记一场日程 · ${event.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: scheduleFields(
          event,
          event.startDate,
          timeUndetermined: start.timeUndetermined,
        ),
        disclosures: <CardDisclosure>[
          if (start.timeUndetermined)
            const CardDisclosure(
              text:
                  '时刻未定：这次先记成全天（开始时刻留空）；'
                  '补一句具体时刻就能改上。',
              tone: 'hint',
            ),
          if (droppedEndTime)
            CardDisclosure(
              text:
                  '结束时刻这次没记：开始时刻还没定，结束时刻'
                  '（$rawEndTime）先不写入；补一句开始时刻就能一起补上。',
              tone: 'hint',
            ),
          ..._scheduleCrossDayDisclosures(
            iso: event.startDate,
            time: start.time,
            dayOffset: start.dayOffset,
            todayIso: ctx.todayIso(),
          ),
        ],
        actions: <CardAction>[
          viewAction('schedule', event.id),
          editAction('schedule', event.id),
        ],
      ),
      data: <String, Object>{'module': 'schedule', 'id': event.id},
    );
  }
}

/// `schedule.query` —— 查询日程（按发生展开；重复场次按场次出）。
class ScheduleQueryTool extends _ScheduleTool {
  /// 构造工具。
  const ScheduleQueryTool()
    : super(
        id: 'schedule.query',
        description:
            '查日程。可按今天、明天、后天 / 未来 7 天 / 全部筛选，或按关键词搜索。'
            '重复的日程按发生场次展开（每天一场）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'scope': <String, Object>{
        'type': 'string',
        'enum': <String>[
          'today',
          'tomorrow',
          'dayAfterTomorrow',
          'upcoming',
          'all',
        ],
        'description': '筛选范围：today 今天 / tomorrow 明天 / dayAfterTomorrow 后天 / upcoming 未来 7 天 / all 全部。',
      },
      'keyword': <String, Object>{
        'type': 'string',
        'description': '标题/地点/备注关键词。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final scope = asString(args['scope']) ?? 'upcoming';
    final keyword = (asString(args['keyword']) ?? '').trim();
    final all = await readAll(commands);
    final filtered = keyword.isEmpty
        ? all
        : all.where((event) => _matches(event, keyword)).toList();
    final today = ctx.todayIso();
    final rows = <CardRow>[];
    if (scope == 'all') {
      for (final event in filtered) {
        rows.add(_rowOf(event, event.startDate));
      }
    } else {
      final offset = switch (scope) {
        'tomorrow' => 1,
        'dayAfterTomorrow' => 2,
        _ => 0,
      };
      final firstDay = formatIsoDate(addDays(parseIsoDate(today)!, offset));
      final lastDay = scope == 'upcoming'
          ? formatIsoDate(addDays(parseIsoDate(today)!, 7))
          : firstDay;
      for (final event in filtered) {
        final occurrences = scheduleOccurrencesInRange(
          event,
          firstDay,
          lastDay,
        );
        for (final date in occurrences) {
          rows.add(_rowOf(event, date));
        }
      }
    }
    if (rows.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.schedule,
          summary: '没有符合条件的日程',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
        data: <String, Object>{'module': 'schedule', 'count': 0},
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.schedule,
        summary: '找到 ${rows.length} 场日程',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        rows: rows,
      ),
      data: <String, Object>{'module': 'schedule', 'count': rows.length},
    );
  }

  CardRow _rowOf(ScheduleEvent event, String occurrenceDate) => CardRow(
    title: event.title,
    tag: _whenLabel(event, occurrenceDate),
    value: event.location ?? scheduleRepeatLabel(event.repeat),
    payload: <String, Object>{'id': event.id},
  );
}

/// `schedule.update` —— 修改一场日程。
class ScheduleUpdateTool extends _ScheduleTool {
  /// 构造工具。
  const ScheduleUpdateTool()
    : super(
        id: 'schedule.update',
        description:
            '修改一场已有的日程（标题 / 开始日期时刻 / 结束日期时刻 / '
            '预估时长 / 地点 / 备注 / 重复 / 提醒设置）。开始日期支持相对词（今天/明天/'
            '后天/周几），开始 / 结束时刻支持中文说法（如「下午三点」，客户端'
            '解析、别自己猜上下午）；预估时长收分钟（5–480、步进 5）。改了开始时间会按新开始重算提醒资格。'
            '只传空串的时刻/地点/重复 = 清掉该项。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标日程 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'title': <String, Object>{'type': 'string', 'description': '新标题。'},
      'startDate': <String, Object>{
        'type': 'string',
        'description': '新开始日期 YYYY-MM-DD（相对词也可以，客户端换算）。',
      },
      'startTime': <String, Object>{
        'type': 'string',
        'description':
            '新开始时刻 HH:mm（空串 = 改成全天），也可以给中文时刻'
            '（如「下午三点」），客户端解析。',
      },
      'endDate': <String, Object>{
        'type': 'string',
        'description': '新结束日期 YYYY-MM-DD（空串 = 清掉）。',
      },
      'endTime': <String, Object>{
        'type': 'string',
        'description': '新结束时刻 HH:mm（空串 = 清掉），也可以给中文时刻。',
      },
      'estimatedMinutes': <String, Object>{
        'type': 'integer',
        'description':
            '新预估时长（分钟；5–480、步进 5）。不给 = 保持原值；'
            '只有开始时刻、没有结束时刻时，时间块按它计算。',
      },
      'clearEstimatedMinutes': <String, Object>{
        'type': 'boolean',
        'description': 'true = 清空预估时长（与 estimatedMinutes 二选一）。',
      },
      'location': <String, Object>{
        'type': 'string',
        'description': '新地点（空串 = 清掉）。',
      },
      'note': <String, Object>{'type': 'string', 'description': '新备注。'},
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '新重复规则。',
      },
      'reminderMode': <String, Object>{
        'type': 'string',
        'enum': <String>['offset', 'atDeadline', 'custom', 'off'],
        'description': '提醒模式（空串 = 清掉提醒配置，不再提醒）。',
      },
      'reminderOffset': <String, Object>{
        'type': 'string',
        'enum': <String>['10m', '1h', '1d', '7d'],
        'description': '提前档（reminderMode=offset 时必填）。',
      },
      'reminderDate': <String, Object>{
        'type': 'string',
        'description': '自定义提醒日期 YYYY-MM-DD（reminderMode=custom 时必填）。',
      },
      'reminderTime': <String, Object>{
        'type': 'string',
        'description': '自定义提醒时刻 HH:mm（reminderMode=custom 时必填）。',
      },
      'reminderSound': <String, Object>{
        'type': 'string',
        'enum': <String>['silent', 'sound'],
        'description': '单条声音：silent 静默 / sound 有声。',
      },
      'reminderChannel': <String, Object>{
        'type': 'string',
        'enum': <String>['notification', 'alarm'],
        'description': '提醒方式：notification 通知栏 / alarm 闹钟。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id', 'title'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (event, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (event == null) return failOf(CommandOutcome.reasonNotFound);
    String? startDate;
    var clearStartTime = false;
    String? startTime;
    var startDayOffset = 0;
    final rawStartDate = (asString(args['startDate']) ?? '').trim();
    final rawStartTime = (asString(args['startTime']) ?? '').trim();
    if (args.containsKey('startTime') && rawStartTime.isEmpty) {
      clearStartTime = true;
    }
    if (rawStartDate.isNotEmpty || rawStartTime.isNotEmpty) {
      // ⚠️ PA-1A（步骤 4）：开始日期 + 开始时刻走统一解析器——中文时刻直解、
      //   数字形兜底；只给时刻时跨天偏移加在**既有开始日**上（B5 / D2）；
      //   时刻认不出 → 追问一次（不猜、不静默改既有开始时刻）。
      final resolved = resolveScheduleDateTimeArg(
        args,
        ctx,
        baseDate: event.startDate,
      );
      if (resolved is ScheduleDateTimeArgCard) return resolved.result;
      final start = resolved as ScheduleDateTimeArgValue;
      startDate = start.date;
      startTime = start.time;
      startDayOffset = start.dayOffset;
    }
    String? endDate;
    var clearEndDate = false;
    String? endTime;
    var clearEndTime = false;
    final rawEndDate = (asString(args['endDate']) ?? '').trim();
    final rawEndTime = (asString(args['endTime']) ?? '').trim();
    if (args.containsKey('endDate') && rawEndDate.isEmpty) {
      clearEndDate = true;
    }
    if (args.containsKey('endTime') && rawEndTime.isEmpty) {
      clearEndTime = true;
    }
    if (rawEndDate.isNotEmpty || rawEndTime.isNotEmpty) {
      // 结束侧同一解析器（跨天：结束日 +1）；显式清掉结束日时不拿旧结束日回填。
      final resolved = resolveScheduleDateTimeArg(
        args,
        ctx,
        dateField: 'endDate',
        timeField: 'endTime',
        baseDate: clearEndDate ? null : event.endDate,
      );
      if (resolved is ScheduleDateTimeArgCard) return resolved.result;
      final end = resolved as ScheduleDateTimeArgValue;
      endDate = end.date;
      endTime = end.time;
    }
    String? location;
    var clearLocation = false;
    if (args.containsKey('location')) {
      final raw = (asString(args['location']) ?? '').trim();
      if (raw.isEmpty) {
        clearLocation = true;
      } else {
        location = raw;
      }
    }
    String? repeat;
    var clearRepeat = false;
    if (args.containsKey('repeat')) {
      final raw = (asString(args['repeat']) ?? '').trim();
      if (raw.isEmpty || raw == 'none') {
        clearRepeat = true;
      } else if (!kScheduleRepeats.contains(raw)) {
        return failOf(errScheduleRepeatInvalid);
      } else {
        repeat = raw;
      }
    }
    Map<String, dynamic>? reminder;
    var clearReminder = false;
    if (args.containsKey('reminderChannel') &&
        !args.containsKey('reminderMode')) {
      final built = buildScheduleReminderArg(args);
      if (built is ScheduleArgCard) return built.result;
      reminder = event.reminder != null && event.reminder?['mode'] != 'off'
          ? {...?event.reminder, 'channel': args['reminderChannel']}
          : (built as ScheduleArgValue).reminder;
    } else if (args.containsKey('reminderMode')) {
      final mode = (asString(args['reminderMode']) ?? '').trim();
      if (mode.isEmpty) {
        clearReminder = true;
      } else {
        final built = buildScheduleReminderArg(args);
        if (built is ScheduleArgCard) return built.result;
        reminder = (built as ScheduleArgValue).reminder;
      }
    }
    // ⚠️ PA-1A · C1 / T2：预估时长在场才改（缺席 = 保持原值）；非法整次拒绝。
    // ⚠️ T11：`estimatedMinutes: null` / 空串 / `clearEstimatedMinutes: true`
    //   → 清空为未填（命令层 clearEstimatedMinutes），不是保持原值。
    final estimated = readEstimatedMinutesArg(args);
    if (!estimated.valid) return failOf(errEstimatedMinutesInvalid);
    final clearEstimated =
        estimated.clear || args['clearEstimatedMinutes'] == true;
    final hasChange =
        args.containsKey('title') ||
        args.containsKey('note') ||
        startDate != null ||
        args.containsKey('startTime') ||
        args.containsKey('endDate') ||
        args.containsKey('endTime') ||
        args.containsKey('location') ||
        args.containsKey('repeat') ||
        args.containsKey('reminderMode') ||
        args.containsKey('reminderChannel') ||
        args.containsKey('clearEstimatedMinutes') ||
        estimated.present;
    if (!hasChange) return failOf(CommandOutcome.reasonInvalidInput);
    final alarmError = await managedAlarmError(
      channel: reminder?['channel'],
      mode: reminder?['mode'],
    );
    if (alarmError != null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.schedule,
          summary: '闹钟未保存',
          reason: alarmError,
        ),
      );
    }
    final outcome = await commands.update(
      event.id,
      expectedEvent: ctx.expectedSchedule ?? event,
      title: asString(args['title'])?.trim(),
      startDate: startDate,
      startTime: startTime,
      clearStartTime: clearStartTime,
      endDate: endDate,
      clearEndDate: clearEndDate,
      endTime: endTime,
      clearEndTime: clearEndTime,
      location: location,
      clearLocation: clearLocation,
      note: asString(args['note'])?.trim(),
      repeat: repeat,
      clearRepeat: clearRepeat,
      reminder: reminder,
      clearReminder: clearReminder,
      estimatedMinutes: estimated.value,
      clearEstimatedMinutes: clearEstimated,
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final updated = ScheduleEvent.fromMap(
      (outcome.data! as Map<String, dynamic>)['event']! as Map<String, dynamic>,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已修改日程 · ${updated.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: scheduleFields(updated, updated.startDate),
        disclosures: _scheduleCrossDayDisclosures(
          iso: updated.startDate,
          time: startTime,
          dayOffset: startDayOffset,
          todayIso: ctx.todayIso(),
        ),
        actions: <CardAction>[
          viewAction('schedule', updated.id),
          editAction('schedule', updated.id),
        ],
      ),
      data: <String, Object>{'module': 'schedule', 'id': updated.id},
    );
  }
}

/// `schedule.delete` —— 删除一场日程（**确认门**）。
class ScheduleDeleteTool extends _ScheduleTool {
  /// 构造工具。
  const ScheduleDeleteTool()
    : super(
        id: 'schedule.delete',
        description: '删除一场日程。必须先经用户确认。关联的待办不会一起删。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标日程 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (event, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (event == null) return failOf(CommandOutcome.reasonNotFound);
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'schedule.delete:${event.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉「${event.title}」这场日程吗？',
        scope: '只删这一场日程；关联的待办不会一起删，其他日程不受影响。',
        irreversible: '底部提示消失后不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.schedule, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'schedule', 'id': event.id},
      );
    }
    final outcome = await commands.delete(event.id);
    if (!outcome.ok) return failOf(outcome.reason);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已删除日程 · ${event.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('标题', event.title)],
      ),
      data: <String, Object>{'module': 'schedule', 'id': event.id},
    );
  }
}

/// `schedule.to_todo` —— 事件转待办（互链入口）。
class ScheduleToTodoTool extends _ScheduleTool {
  /// 构造工具。
  const ScheduleToTodoTool()
    : super(
        id: 'schedule.to_todo',
        description:
            '把一场日程转成待办：标题不变，截止日是下一场发生日，截止时刻'
            '是开始时刻，备注记「来自日程」。同一场日程只转一次（已经转过'
            '的直接返回原待办，不重复建）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标日程 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (event, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (event == null) return failOf(CommandOutcome.reasonNotFound);
    final outcome = await commands.toTodo(
      event.id,
      source: switch (ctx.source) {
        RecordSource.voice => 'voice',
        RecordSource.chat => 'chat',
        RecordSource.device => 'manual',
        RecordSource.manual => 'manual',
      },
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final data = outcome.data! as Map<String, dynamic>;
    final todoId = data['todoId']! as String;
    final alreadyLinked = data['alreadyLinked'] == true;
    final nextDate = scheduleNextOccurrence(event, ctx.todayIso());
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已转成待办 · ${event.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('日程', _whenLabel(event, nextDate ?? event.startDate)),
          field('待办截止', nextDate ?? event.startDate),
        ],
        actions: <CardAction>[
          viewAction('todo', todoId),
          viewAction('schedule', event.id),
        ],
        disclosures: alreadyLinked
            ? const <CardDisclosure>[
                CardDisclosure(text: '这场日程已经转过待办了，这次没有重复建。', tone: 'hint'),
              ]
            : const <CardDisclosure>[],
      ),
      data: <String, Object>{
        'module': 'schedule',
        'id': event.id,
        'todoId': todoId,
      },
    );
  }
}
