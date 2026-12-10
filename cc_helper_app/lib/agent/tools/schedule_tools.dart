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
//   · 时刻一律 `HH:mm`（24 小时制）；「明天下午三点」由模型换算为
//     `startDate=明天` + `startTime=15:00` 再调用（工具描述写明该换算）；
//   · 缺开始时刻 = 全天事件；新建未显式指定提醒 → 默认**开始时刻准点提醒**
//     （`mode:'atDeadline'`，命令层落库）；
//   · 删除走确认门（OV-6）；多关键词命中 → 候选卡，不猜；
//   · 重复只存规则不另存多份：查询 / 今天页按发生展开；提醒取「下一场」。
// ============================================================================

import '../../core_logic/todo/todo.dart'
    show todoReminderModes, todoReminderOffsets, todoReminderSounds;
import '../../storage/envelope.dart' show ScheduleEvent;
import '../../storage/storage_service.dart' show ScheduleStore;
import '../card_helpers.dart';
import '../commands/command_outcome.dart';
import '../commands/schedule_commands.dart';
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
import 'todo_tools.dart' show todoReminderLabel;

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
        return '时刻要写成 HH:mm（24 小时制），比如 09:30 或 15:00。';
      case errScheduleEndBeforeStart:
        return '结束不能早于开始；只给结束时刻时也要给结束日期。';
      case errScheduleLocationTooLong:
        return '地点最多 100 个字，这场没记上。';
      case errScheduleNoteTooLong:
        return '备注最多 200 个字，这场没记上。';
      case errScheduleRepeatInvalid:
        return '重复只能是不重复 / 每天 / 每周 / 每月 / 每年。';
      case errScheduleReminderInvalid:
        return '提醒设置不对：提前档要选一个档位，自定义提醒要有日期和时刻。';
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
  /// 构造（null = 参数本来就没有）。
  const ScheduleArgValue({this.text, this.reminder});

  /// 解析出的 `YYYY-MM-DD`（null = 未提供）。
  final String? text;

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

/// 解析开始日参数（D00b：相对词客户端换算；认不出 → 追问一次，不落库）。
ScheduleArgResolution resolveStartDateArg(
  Map<String, Object> args,
  ToolContext ctx, {
  String field = 'startDate',
}) {
  final raw = args[field];
  final resolution = resolveDateArg(raw, ctx.todayIso());
  switch (resolution) {
    case DateArgAbsent():
      return const ScheduleArgValue();
    case DateArgResolved(:final iso):
      return ScheduleArgValue(text: iso);
    case DateArgUnknown(:final raw):
      return ScheduleArgCard(
        ToolResult(
          status: ToolStatus.needsInput,
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.schedule,
            summary: '还差一点信息',
            statusLabel: statusLabelFor(ToolStatus.needsInput),
            status: ToolStatus.needsInput,
          ),
          followUp: MissingFieldFollowUp(
            field: field,
            question:
                '「$raw」我没法确定是哪天。说个具体日期好吗（YYYY-MM-DD，'
                '或者说今天 / 明天 / 后天 / 周几）？没答之前这场先不记。',
          ),
        ),
      );
  }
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

  final mode = asString(args['reminderMode']);
  if (mode == null || mode.isEmpty) return const ScheduleArgValue();
  if (!todoReminderModes.contains(mode)) {
    return ScheduleArgCard(fail('提醒模式只能是 默认 / 提前档 / 截止时 / 自定义 / 关闭。'));
  }
  final reminder = <String, dynamic>{'mode': mode};
  final sound = asString(args['reminderSound']);
  if (sound != null && sound.isNotEmpty) {
    if (!todoReminderSounds.contains(sound)) {
      return ScheduleArgCard(fail('提醒声音只能是 跟随全局 / 静默 / 有声。'));
    }
    reminder['sound'] = sound;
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
List<CardField> scheduleFields(ScheduleEvent event, String occurrenceDate) {
  return <CardField>[
    field('标题', event.title),
    field('时间', _whenLabel(event, occurrenceDate)),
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
            '周几可以直接给，客户端按设备今天换算；「下午三点」这类说法要先'
            '换算成 24 小时制时刻再传，如 15:00）；开始时刻可选（HH:mm，'
            '不给 = 全天）；结束日期/时刻、地点、备注、重复（每天/每周/每月/'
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
        'description': '开始时刻 HH:mm（24 小时制，如 15:00）。不给 = 全天。',
      },
      'endDate': <String, Object>{
        'type': 'string',
        'description': '结束日期 YYYY-MM-DD（跨天事件用；不跨天可不给）。',
      },
      'endTime': <String, Object>{
        'type': 'string',
        'description': '结束时刻 HH:mm（给了结束时刻就必须同时给结束日期）。',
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
        'enum': <String>['default', 'offset', 'atDeadline', 'custom', 'off'],
        'description':
            '提醒模式：default 跟随全局默认 / offset 提前档 / atDeadline 开始时 / '
            'custom 自定义日期时刻 / off 关闭。不给 = 开始时刻准点提醒。',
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
        'enum': <String>['inherit', 'silent', 'sound'],
        'description': '单条声音覆盖：inherit 沿全局 / silent 静默 / sound 有声。默认 inherit。',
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
    final startArg = resolveStartDateArg(args, ctx);
    if (startArg is ScheduleArgCard) return startArg.result;
    final startDate = (startArg as ScheduleArgValue).text;
    if (startDate == null || startDate.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.schedule,
          summary: '还差一点信息',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: MissingFieldFollowUp(
          field: 'startDate',
          question: '「$title」是哪天？说个具体日期（YYYY-MM-DD，或者说今天 / 明天 / 后天 / 周几）。',
        ),
      );
    }
    final startTime = normalizeTimeArg(args['startTime']);
    if (args['startTime'] != null &&
        (asString(args['startTime']) ?? '').trim().isNotEmpty &&
        startTime == null) {
      return failOf(errScheduleTimeInvalid);
    }
    final endArg = resolveStartDateArg(args, ctx, field: 'endDate');
    if (endArg is ScheduleArgCard) return endArg.result;
    final endDate = (endArg as ScheduleArgValue).text;
    final endTime = normalizeTimeArg(args['endTime']);
    if (args['endTime'] != null &&
        (asString(args['endTime']) ?? '').trim().isNotEmpty &&
        endTime == null) {
      return failOf(errScheduleTimeInvalid);
    }
    final repeatArg = asString(args['repeat']) ?? 'none';
    if (!kScheduleRepeats.contains(repeatArg)) {
      return failOf(errScheduleRepeatInvalid);
    }
    final reminderArg = buildScheduleReminderArg(args);
    if (reminderArg is ScheduleArgCard) return reminderArg.result;
    final reminder = (reminderArg as ScheduleArgValue).reminder;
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
      // ⚠️ AD-039①：对话轮来源如实落库（voice=语音轮 / chat=打字轮 /
      //   manual=卡片动作等兜底），不再一律压成 manual。
      source: switch (ctx.source) {
        RecordSource.voice => 'voice',
        RecordSource.chat => 'chat',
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
        fields: scheduleFields(event, event.startDate),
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
            '查日程。可按今天 / 未来 7 天 / 全部筛选，或按关键词搜索。'
            '重复的日程按发生场次展开（每天一场）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'scope': <String, Object>{
        'type': 'string',
        'enum': <String>['today', 'upcoming', 'all'],
        'description': '筛选范围：today 今天 / upcoming 未来 7 天 / all 全部。',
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
      final lastDay = scope == 'today'
          ? today
          : formatIsoDate(addDays(parseIsoDate(today)!, 7));
      for (final event in filtered) {
        final occurrences = scheduleOccurrencesInRange(event, today, lastDay);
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
            '地点 / 备注 / 重复 / 提醒设置）。开始日期支持相对词（今天/明天/'
            '后天/周几）。改了开始时间会按新开始重算提醒资格。只传空串的'
            '时刻/地点/重复 = 清掉该项。',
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
        'description': '新开始时刻 HH:mm（空串 = 改成全天）。',
      },
      'endDate': <String, Object>{
        'type': 'string',
        'description': '新结束日期 YYYY-MM-DD（空串 = 清掉）。',
      },
      'endTime': <String, Object>{
        'type': 'string',
        'description': '新结束时刻 HH:mm（空串 = 清掉）。',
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
        'enum': <String>['default', 'offset', 'atDeadline', 'custom', 'off'],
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
        'enum': <String>['inherit', 'silent', 'sound'],
        'description': '单条声音覆盖。',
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
    if (args.containsKey('startDate')) {
      final resolved = resolveStartDateArg(args, ctx);
      if (resolved is ScheduleArgCard) return resolved.result;
      startDate = (resolved as ScheduleArgValue).text;
    }
    if (args.containsKey('startTime')) {
      final raw = (asString(args['startTime']) ?? '').trim();
      if (raw.isEmpty) {
        clearStartTime = true;
      } else {
        startTime = normalizeTimeArg(args['startTime']);
        if (startTime == null) return failOf(errScheduleTimeInvalid);
      }
    }
    String? endDate;
    var clearEndDate = false;
    if (args.containsKey('endDate')) {
      final raw = (asString(args['endDate']) ?? '').trim();
      if (raw.isEmpty) {
        clearEndDate = true;
      } else {
        final resolved = resolveStartDateArg(args, ctx, field: 'endDate');
        if (resolved is ScheduleArgCard) return resolved.result;
        endDate = (resolved as ScheduleArgValue).text;
      }
    }
    String? endTime;
    var clearEndTime = false;
    if (args.containsKey('endTime')) {
      final raw = (asString(args['endTime']) ?? '').trim();
      if (raw.isEmpty) {
        clearEndTime = true;
      } else {
        endTime = normalizeTimeArg(args['endTime']);
        if (endTime == null) return failOf(errScheduleTimeInvalid);
      }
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
    if (args.containsKey('reminderMode')) {
      final mode = (asString(args['reminderMode']) ?? '').trim();
      if (mode.isEmpty) {
        clearReminder = true;
      } else {
        final built = buildScheduleReminderArg(args);
        if (built is ScheduleArgCard) return built.result;
        reminder = (built as ScheduleArgValue).reminder;
      }
    }
    final hasChange =
        args.containsKey('title') ||
        args.containsKey('note') ||
        startDate != null ||
        args.containsKey('startTime') ||
        args.containsKey('endDate') ||
        args.containsKey('endTime') ||
        args.containsKey('location') ||
        args.containsKey('repeat') ||
        args.containsKey('reminderMode');
    if (!hasChange) return failOf(CommandOutcome.reasonInvalidInput);
    final outcome = await commands.update(
      event.id,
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
        description: '删除一场日程。不可撤销，必须先经用户确认。关联的待办不会一起删。',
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
        irreversible: '此操作不可撤销。',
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
