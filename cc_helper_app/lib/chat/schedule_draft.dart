import '../agent/date_utils.dart';
import '../agent/tools/date_arg.dart';
import '../storage/envelope.dart' show ScheduleEvent;
import 'action_draft.dart';
import 'reminder_draft.dart';

/// 只允许模型提出日程和改口，目标始终在本机解析。
const scheduleInstruction = '''
只提取一场日程，不执行。只返回一个 JSON 对象，不加解释或其他字段。
新增 {"kind":"propose","action":"schedule.add","fields":{"title":"讨论","startDate":"明天","startTime":"14:00","durationMinutes":45}}。
修改已保存日程用 schedule.update，fields 中给 targetTitle 原标题和要更改的字段，禁止给编号。修改当前草稿或单独补答用 {"kind":"patch","changes":{"shiftStartMinutes":30}}，只给变化字段，推迟为正，提早为负。
日期 startDate、endDate 用今天、明天、周几或 YYYY-MM-DD，时刻 startTime、endTime 用24小时 HH:mm。明确全天用 allDay:true。持续分钟 durationMinutes 和结束时刻二选一，不推测时长。预计时长 estimatedMinutes，地点 location，备注 note。repeat 支持 none、daily、weekly、monthly、yearly。
提醒方式 reminderChannel 为 notification 或 alarm。reminderMode 到点 atDeadline、关闭 off、相对提前 offset（reminderOffset 如 10m、1h、1d）、固定时刻 custom（reminderTime 为 HH:mm，另指定日期才给 reminderDate）。不换算日期、结束时间或提醒时间。
歧义用 {"kind":"clarify","action":"schedule.add","fields":{},"missing":"period"}，保留已知字段。missing 可为 title、startDate、startTime、period、reminderOffset、reminderChannel。时段不明时 startTime 保留12小时数字，单独补充时 period 为 am 或 pm。
否定、假设、转述、咨询或无操作用 {"kind":"none"}。多件事、删除、无法完整表示用 {"kind":"unsupported"}。''';

/// 保留未指定时长、固定结束和相对时长的差别。
class ScheduleDraft implements ActionDraft {
  const ScheduleDraft._(
    this.fields,
    this.anchor,
    this.missing,
    this._time,
    this.target,
  );
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;
  final ReminderDraft? _time;

  /// 用户核对的本机记录快照。
  final ScheduleEvent? target;

  /// 尚未绑定的原日程标题。
  String? get targetTitle => fields['targetTitle'] as String?;
  @override
  String get action => targetTitle != null || target != null
      ? 'schedule.update'
      : 'schedule.add';

  static const _questions = {
    'title': '这场日程叫什么？',
    'startDate': '安排在哪一天？',
    'startTime': '几点开始，还是全天？',
    'period': '这个时间是上午还是下午？',
    'reminderOffset': '要提前多久提醒？',
    'reminderChannel': '要用闹钟还是通知提醒？',
  };
  static const _timeKeys = {
    'title': 'title',
    'startDate': 'dueDate',
    'startTime': 'dueTime',
    'shiftStartMinutes': 'shiftDueMinutes',
    'period': 'period',
    'repeat': 'repeat',
    'reminderMode': 'reminderMode',
    'reminderOffset': 'reminderOffset',
    'reminderChannel': 'reminderChannel',
    'reminderDate': 'reminderDate',
    'reminderTime': 'reminderTime',
  };
  static const _repeat = {
    'none': '不重复',
    'daily': '每天',
    'weekly': '每周',
    'monthly': '每月',
    'yearly': '每年',
  };

  /// 所有模型共用的字段白名单。
  static ScheduleDraft decode(
    Map<String, dynamic> result,
    DateTime submitted, {
    ScheduleDraft? previous,
  }) {
    final change = DraftChange.read(result, previous, _questions);
    final update = change.action == 'schedule.update';
    final data = change.values;
    if ((!update && change.action != 'schedule.add') ||
        data.containsKey('targetTitle') != (update && !change.patch) ||
        data.containsKey('shiftStartMinutes') && !update && !change.patch ||
        change.patch && previous?.targetTitle != null) {
      throw const FormatException();
    }
    for (final MapEntry(:key, :value) in data.entries) {
      final valid = switch (key) {
        'durationMinutes' ||
        'estimatedMinutes' ||
        'shiftStartMinutes' => value is int,
        'allDay' => value is bool,
        'location' ||
        'note' ||
        'endDate' ||
        'endTime' ||
        'targetTitle' ||
        'reminderSound' => value is String,
        _ => _timeKeys.containsKey(key) && value is String,
      };
      if (!valid) throw const FormatException();
    }
    if (update && !change.patch) {
      if (data.length < 2) throw const FormatException();
      return ScheduleDraft._(data, submitted, change.missing, null, null);
    }
    return _merge(
      data,
      submitted,
      change.missing,
      change.patch ? previous : null,
    );
  }

  /// 原记录和编号只来自用户选中的本机快照。
  ScheduleDraft bind(ScheduleEvent event) {
    if (targetTitle != event.title ||
        !const {null, 'none'}.contains(event.repeat)) {
      throw const FormatException();
    }
    final r = event.reminder;
    final at = r?['customAt'] as Map?;
    final base = _merge(
      {
        'title': event.title,
        'startDate': event.startDate,
        'startTime': ?event.startTime,
        if (event.startTime == null) 'allDay': true,
        'endDate': ?event.endDate,
        'endTime': ?event.endTime,
        'location': ?event.location,
        if (event.note.isNotEmpty) 'note': event.note,
        'estimatedMinutes': ?event.estimatedMinutes,
        'reminderMode': r?['mode'] as String? ?? 'off',
        if (r != null && r['mode'] != 'off') ...{
          'reminderChannel': ?r['channel'] as String?,
          'reminderSound': ?r['sound'] as String?,
          'reminderOffset': ?r['offset'] as String?,
          'reminderDate': ?at?['dateKey'] as String?,
          'reminderTime': ?at?['time'] as String?,
        },
      },
      anchor,
      null,
      null,
    );
    return _merge(
      {...fields}..remove('targetTitle'),
      anchor,
      missing,
      base,
      event,
    );
  }

  static ScheduleDraft _merge(
    Map<String, Object> data,
    DateTime submitted,
    String? missing,
    ScheduleDraft? old, [
    ScheduleEvent? event,
  ]) {
    final anchor = old?.anchor ?? submitted;
    final extra = <String, Object>{if (old != null) ...old.fields}
      ..removeWhere((k, _) => _timeKeys.containsKey(k));
    if (data.containsKey('startTime')) extra.remove('allDay');
    if (data['reminderMode'] == 'off') extra.remove('reminderSound');
    if (data.containsKey('durationMinutes')) {
      extra.remove('endDate');
      extra.remove('endTime');
    } else if (data.containsKey('endTime') || data.containsKey('endDate')) {
      extra.remove('durationMinutes');
    } else if (old != null &&
        data.keys.any(
          const {
            'startDate',
            'startTime',
            'shiftStartMinutes',
            'period',
          }.contains,
        )) {
      final start = old._time?.due;
      final end = old._end();
      if (old.fields['allDay'] == true &&
          extra.containsKey('endDate') &&
          data.containsKey('startDate')) {
        final before = draftDate(old.fields['startDate'], anchor);
        final after = draftDate(data['startDate'], anchor);
        final last = draftDate(extra['endDate'], anchor);
        if (before != null && after != null && last != null) {
          final days = daysBetween(parseIsoDate(before)!, parseIsoDate(last)!);
          extra['endDate'] = todayIso(addDays(parseIsoDate(after)!, days));
        }
      } else if (start != null && end != null && end.isAfter(start)) {
        extra.remove('endDate');
        extra.remove('endTime');
        extra['durationMinutes'] = end.difference(start).inMinutes;
      }
    }
    if (old?.missing == 'period' && data.containsKey('shiftStartMinutes')) {
      throw const FormatException();
    }
    final timing = ReminderDraft.schedule(
      {
        for (final e in data.entries)
          if (_timeKeys.containsKey(e.key)) _timeKeys[e.key]!: e.value,
      },
      anchor,
      previous: old?._time,
    );
    final fields = <String, Object>{
      ...extra,
      for (final e in data.entries)
        if (!_timeKeys.containsKey(e.key)) e.key: e.value,
      for (final e in _timeKeys.entries) e.key: ?timing.fields[e.value],
    };
    final resolved =
        old != null &&
        event == null &&
        (missing == 'period' && data.containsKey('startTime') ||
            missing == 'startTime' && data['allDay'] == true);
    return ScheduleDraft._(
      Map.unmodifiable(fields),
      anchor,
      resolved ? null : missing,
      timing,
      event ?? old?.target,
    );
  }

  DateTime? _end() {
    final start = _time?.due;
    if (start == null) return null;
    if (fields['durationMinutes'] case final int minutes) {
      return minutes > 0 && minutes <= 525600
          ? start.add(Duration(minutes: minutes))
          : null;
    }
    final day = fields.containsKey('endDate')
        ? draftDate(fields['endDate'], anchor)
        : todayIso(start);
    final time = fields['endTime'];
    if (day == null || time is! String || normalizeTimeArg(time) != time) {
      return null;
    }
    final end = DateTime.tryParse('${day}T$time');
    return end != null && end.toIso8601String().substring(11, 16) == time
        ? end
        : null;
  }

  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_questions[missing]!);
    if (_time == null) return ask('请先选定要修改的日程。');
    if (fields['title'] == null) return ask(_questions['title']!);
    if (fields['startDate'] == null) return ask(_questions['startDate']!);
    final allDay = fields['allDay'] == true;
    if (allDay &&
        (fields['startTime'] != null ||
            fields['endTime'] != null ||
            fields['durationMinutes'] != null)) {
      return ask('全天和具体时刻冲突，请核对。');
    }
    if (!allDay && fields['startTime'] == null) {
      return ask(_questions['startTime']!);
    }
    final repeat = fields['repeat'] ?? 'none';
    if (!_repeat.containsKey(repeat)) return ask('暂不支持这个重复周期。');
    if ((fields['note'] as String? ?? '').runes.length > 200 ||
        (fields['location'] as String? ?? '').runes.length > 100) {
      return ask('地点不能超过 100 字，备注不能超过 200 字。');
    }
    if (fields['estimatedMinutes'] case final int minutes) {
      if (minutes < 5 || minutes > 480 || minutes % 5 != 0) {
        return ask('预估时长应为 5 到 480 分钟，且是 5 的倍数。');
      }
    }
    final time = _time.check(now);
    if (time.question != null) return time;
    final args = {...time.args};
    final day = args.remove('dueDate')! as String;
    if (day.compareTo(todayIso(now)) < 0) return ask('开始日期已过，请核对。');
    args['startDate'] = day;
    if (args.remove('dueTime') case final String value) {
      args['startTime'] = value;
    }
    if (fields.containsKey('reminderSound') &&
        (time.remindAt == null ||
            !const {'silent', 'sound'}.contains(fields['reminderSound']))) {
      return ask('请核对提醒声音。');
    }
    if (fields.containsKey('durationMinutes') &&
        (fields.containsKey('endTime') || fields.containsKey('endDate'))) {
      return ask('请只指定结束时间或持续时长中的一种。');
    }
    if (fields.containsKey('endTime') ||
        fields.containsKey('durationMinutes')) {
      final end = _end();
      if (end == null || !end.isAfter(_time.due!)) {
        return ask('结束时间应晚于开始，跨天请明确结束日期。');
      }
      if (repeat != 'none' && todayIso(end) != day) return ask('重复日程暂不支持跨天结束。');
      if (repeat == 'none') args['endDate'] = todayIso(end);
      args['endTime'] = end.toIso8601String().substring(11, 16);
    } else if (fields.containsKey('endDate')) {
      final end = draftDate(fields['endDate'], anchor);
      if (!allDay ||
          repeat != 'none' ||
          end == null ||
          end.compareTo(day) < 0) {
        return ask('请核对结束日期和时刻。');
      }
      args['endDate'] = end;
    }
    for (final key in [
      'location',
      'note',
      'estimatedMinutes',
      'reminderSound',
    ]) {
      if (fields[key] case final value?) args[key] = value;
    }
    if (target != null) args['id'] = target!.id;
    return (question: null, args: args, remindAt: time.remindAt);
  }

  /// 展示实际会保存的起止、提醒和附加信息。
  String preview(DraftPlan plan) {
    final a = plan.args, at = plan.remindAt;
    final channel = a['reminderChannel'] == 'alarm'
        ? '闹钟'
        : a['reminderSound'] == 'sound'
        ? '有声通知'
        : '静默通知';
    final mode = switch (fields['reminderMode']) {
      null => '默认开始时',
      'offset' => '提前 ${_offsetLabel(fields['reminderOffset']! as String)}',
      'custom' => '固定时间',
      _ => '开始时',
    };
    return [
      if (target != null)
        '修改 ${target!.title}（${target!.startDate} ${target!.startTime ?? "全天"}）→'
      else
        '新增日程',
      a['title'],
      '${a["startDate"]} ${a["startTime"] ?? "全天"}',
      if (a['endDate'] != null || a['endTime'] != null)
        '至 ${a["endDate"] ?? a["startDate"]} ${a["endTime"] ?? "全天"}'
      else if (a['estimatedMinutes'] == null && a['startTime'] != null)
        '时长未定',
      if (a['estimatedMinutes'] != null) '预计 ${a["estimatedMinutes"]} 分钟',
      _repeat[a['repeat'] ?? 'none'],
      ?a['location'],
      ?a['note'],
      if (at == null)
        '不提醒'
      else
        '$mode ${todayIso(at)} ${at.toIso8601String().substring(11, 16)} $channel',
    ].join(' · ');
  }

  static String _offsetLabel(String code) {
    final unit = const {
      'm': '分钟',
      'h': '小时',
      'd': '天',
    }[code.substring(code.length - 1)];
    return '${code.substring(0, code.length - 1)} $unit';
  }
}
