import '../../notify/todo_alarm_bridge.dart' show managedAlarmError;
import '../card_helpers.dart';
import '../commands/schedule_commands.dart' show kScheduleTitleMaxCodePoints;
import '../date_utils.dart';
import '../json_utils.dart';
import '../tool_registry.dart';
import 'date_arg.dart';

/// 时刻小时的上界（24 小时制）。
const int kAlarmMaxHour = 23;

/// 重复日的合法下界（Calendar 常量：1=周日 … 7=周六）。
const int kAlarmDayMin = 1;

/// 重复日的合法上界（Calendar 常量：1=周日 … 7=周六）。
const int kAlarmDayMax = 7;

/// 闹钟标题与日程共用长度限制。
const int kAlarmLabelMaxLength = kScheduleTitleMaxCodePoints;

/// 重复日 → 中文名（`1=周日 … 7=周六`；表外值原样带回）。
String alarmDayLabel(int day) => switch (day) {
  1 => '周日',
  2 => '周一',
  3 => '周二',
  4 => '周三',
  5 => '周四',
  6 => '周五',
  7 => '周六',
  _ => '$day',
};

/// 闹钟参数解析结果。
class AlarmLaunchParse {
  /// 构造成功结果。
  const AlarmLaunchParse.ok({this.hour, this.minute, this.label, this.days})
    : error = null;

  /// 构造失败结果（[error] = 用户/模型可读的拒绝原因）。
  const AlarmLaunchParse.fail(this.error)
    : hour = null,
      minute = null,
      label = null,
      days = null;

  /// 小时（0-23；null = 不预填时刻）。
  final int? hour;

  /// 分钟（0-59；null = 不预填分钟）。
  final int? minute;

  /// 标签（非空已去首尾空白；null = 不预填标签）。
  final String? label;

  /// 重复日（1-7，去重升序；null = 一次性闹钟）。
  final List<int>? days;

  /// 拒绝原因（null = 解析成功）。
  final String? error;

  /// 是否解析成功。
  bool get isOk => error == null;
}

/// 解析并校验闹钟参数（**拒绝并说明原因，不猜、不静默改写**）。
///
/// 【规则】
///   · hour / minute：给了就必须是 0-23 / 0-59 的整数（宽松取整：
///     数字或数字字符串都收，`7.0` 视为 7 —— 模型常把整数发成小数）；
///   · 只给 minute 不给 hour 时拒绝。只给 hour 时，分钟默认为零。
///   · label：字符串（去首尾空白），空串视同没给；超 [kAlarmLabelMaxLength] 拒绝；
///   · days：数字列表，每项 1-7；空列表视同没给（一次性闹钟）；重复项去重
///     （预填语义下「说了两遍周日」不是错误），乱序升序排。
AlarmLaunchParse parseAlarmLaunchArgs(
  Object? hourRaw,
  Object? minuteRaw,
  Object? labelRaw,
  Object? daysRaw,
) {
  // ── hour / minute ────────────────────────────────────────────────────
  int? hour;
  if (hourRaw != null) {
    hour = _integralOf(hourRaw);
    if (hour == null || hour < 0 || hour > kAlarmMaxHour) {
      return const AlarmLaunchParse.fail('闹钟的小时要在 0 到 23 之间。');
    }
  }
  int? minute;
  if (minuteRaw != null) {
    minute = _integralOf(minuteRaw);
    if (minute == null || minute < 0 || minute > 59) {
      return const AlarmLaunchParse.fail('闹钟的分钟要在 0 到 59 之间。');
    }
    if (hour == null) {
      return const AlarmLaunchParse.fail('说了分钟就要连小时一起说，比如「7:30」。');
    }
  }

  // ── label ────────────────────────────────────────────────────────────
  String? label;
  if (labelRaw != null) {
    final text = asString(labelRaw);
    if (text == null) {
      return const AlarmLaunchParse.fail('闹钟标签要是一段文字。');
    }
    label = text.trim();
    if (label.isEmpty) {
      label = null;
    } else if (label.runes.length > kAlarmLabelMaxLength) {
      return const AlarmLaunchParse.fail('闹钟标签最长 $kAlarmLabelMaxLength 字。');
    }
  }

  // ── days ─────────────────────────────────────────────────────────────
  List<int>? days;
  if (daysRaw != null) {
    if (daysRaw is! List) {
      return const AlarmLaunchParse.fail('重复日要是 1 到 7 的数字列表（1=周日，7=周六）。');
    }
    final parsed = <int>{};
    for (final item in daysRaw) {
      final day = _integralOf(item);
      if (day == null || day < kAlarmDayMin || day > kAlarmDayMax) {
        return const AlarmLaunchParse.fail('重复日只能是 1 到 7 的数字（1=周日，7=周六）。');
      }
      parsed.add(day);
    }
    if (parsed.isNotEmpty) {
      days = parsed.toList()..sort();
    }
  }

  return AlarmLaunchParse.ok(
    hour: hour,
    minute: minute,
    label: label,
    days: days,
  );
}

/// 宽松取**整数**（数字必须真是整数；`1.5` 这类非整数值 → null 拒绝，
/// 不静默取整改写；数字字符串走 [asInt] 的整解析）。
int? _integralOf(Object? raw) {
  if (raw is num) {
    if (raw.truncate() != raw) return null;
    return raw.toInt();
  }
  return asInt(raw);
}

/// 「HH:mm」形态的时刻显示（两边都有才给；缺一侧 = 没预填时刻）。
String? alarmTimeLabel(int? hour, int? minute) {
  if (hour == null) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(hour)}:${two(minute ?? 0)}';
}

/// 应用内闹钟工具族。
class AlarmTools {
  /// 构造工具族（无状态）。
  const AlarmTools();

  /// 全部闹钟工具。
  List<ToolSpec> specs() => const <ToolSpec>[AlarmSetTool()];
}

/// 独立闹钟复用日程存储和响铃服务。
class AlarmSetTool extends ToolSpec {
  /// 构造工具。
  const AlarmSetTool()
    : super(
        id: 'alarm.set',
        description:
            '在 CC Helper 日程中设置独立闹钟或起床闹钟。缺少时刻或上下午不明时先问。'
            '一次性可传 date，不传则取下一次该时刻。重复闹钟用 days。'
            '已有待办或日程只改其提醒方式，不要重复设置。',
        isWrite: true,
        jsonSchema: _schema,
        module: CardModule.schedule,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'date': <String, Object>{
        'type': 'string',
        'description': '一次性闹钟日期，如明天或 YYYY-MM-DD。',
      },
      'hour': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'maximum': 23,
        'description': '小时（24 小时制 0-23）。',
      },
      'minute': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'maximum': 59,
        'description': '分钟（0-59）；给了 minute 必须同时给 hour。',
      },
      'label': <String, Object>{
        'type': 'string',
        'maxLength': kAlarmLabelMaxLength,
        'description': '闹钟标签（可省；建议用任务标题或「起床」这类短词）。',
      },
      'days': <String, Object>{
        'type': 'array',
        'items': <String, Object>{
          'type': 'integer',
          'minimum': 1,
          'maximum': 7,
        },
        'description': '重复日（1=周日 … 7=周六；可省，省略 = 一次性闹钟）。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final parsed = parseAlarmLaunchArgs(
      args['hour'],
      args['minute'],
      args['label'],
      args['days'],
    );
    ToolResult fail(String reason) => ToolResult(
      status: ToolStatus.failed,
      card: failureCard(
        module: CardModule.schedule,
        summary: '闹钟未保存',
        reason: reason,
      ),
    );
    ToolResult ask(String key, String question) => ToolResult(
      status: ToolStatus.needsInput,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: question,
        status: ToolStatus.needsInput,
        statusLabel: statusLabelFor(ToolStatus.needsInput),
      ),
      followUp: MissingFieldFollowUp(field: key, question: question),
    );
    if (!parsed.isOk) return fail(parsed.error!);
    final time = alarmTimeLabel(parsed.hour, parsed.minute);
    if (time == null) return ask('hour', '闹钟要设在几点？');
    final days = parsed.days;
    final daily = days?.length == 7;
    final today = ctx.todayIso();
    final now = ctx.clock();
    final passed =
        parsed.hour! * 60 + (parsed.minute ?? 0) <= now.hour * 60 + now.minute;
    final first = addDays(parseIsoDate(today)!, passed ? 1 : 0);
    final dates = <String>[];
    if (args.containsKey('date')) {
      if (days != null) return ask('date', '要设一次性闹钟，还是按星期重复？');
      final date = resolveDateArg(args['date'], today);
      if (date is! DateArgResolved) return ask('date', '闹钟要设在哪一天？');
      if (date.iso.compareTo(formatIsoDate(first)) < 0) {
        return ask('date', '这个时间已经过了，要改到哪一天？');
      }
      dates.add(date.iso);
    } else if (days == null || daily) {
      dates.add(formatIsoDate(first));
    } else {
      for (final day in days) {
        dates.add(formatIsoDate(addDays(first, (day - 1 - first.weekday) % 7)));
      }
      dates.sort();
    }
    final error = await managedAlarmError(channel: 'alarm', mode: 'atDeadline');
    if (error != null) return fail(error);
    final commands = ctx.services?.scheduleCommands;
    if (commands == null) return fail('暂时无法访问日程，请稍后再试。');
    final title = parsed.label ?? '闹钟';
    final result = await commands.addAlarms(
      title: title,
      dates: dates,
      time: time,
      source: ctx.source.name,
      repeat: days == null
          ? null
          : daily
          ? 'daily'
          : 'weekly',
    );
    if (!result.ok) return fail('无法保存到日程，请稍后再试。');
    final ids = (result.data! as Map)['ids'] as List<String>;
    final when = days == null
        ? dates.single
        : daily
        ? '每天'
        : days.map(alarmDayLabel).join('、');
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.schedule,
        summary: '已保存 CC Helper 闹钟 · $title',
        status: ToolStatus.ok,
        statusLabel: statusLabelFor(ToolStatus.ok),
        fields: [
          field('响铃时间', '$when $time'),
          field('管理位置', ids.length == 1 ? '日程' : '日程中按星期分别管理'),
        ],
        actions: [
          if (ids.length == 1) ...[
            viewAction('schedule', ids.single),
            editAction('schedule', ids.single),
          ],
        ],
      ),
      data: {
        'module': 'schedule',
        if (ids.length == 1) 'id': ids.single,
        'ids': ids,
      },
    );
  }
}
