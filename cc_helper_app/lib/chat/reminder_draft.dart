import '../agent/date_utils.dart';
import '../agent/tools/date_arg.dart';
import 'action_draft.dart';
import 'reminder_request.dart';

/// 待办与独立闹钟的语义协议。模型只见当轮输入，不需要读取历史草稿。
const String reminderInstruction = '''
你只提取一件待办或独立闹钟，不执行。只返回一个 JSON 对象，不加解释、代码围栏或其他字段。
新增用 {"kind":"propose","action":"todo.add","fields":{"title":"起床","dueTime":"10:00","reminderMode":"offset","reminderOffset":"10m","reminderChannel":"alarm"}}。
待办带闹钟仍是 todo.add。只要求叫醒或独立响铃用 alarm.set，仅填 title、dueDate、dueTime、repeat。
只填明确的信息。title 只含事项，dueDate 用今天、明天、周几或 YYYY-MM-DD，dueTime 为24小时 HH:mm。过几分钟用 delayMinutes 整数。repeat 只支持 daily 或 none。
待办提醒用 reminderChannel alarm 或 notification。reminderMode 到点 atDeadline、关闭 off、相对提前 offset（reminderOffset 如 10m、1h、1d）、固定时刻 custom（reminderTime 为 HH:mm，另指定日期才给 reminderDate）。明确要求提醒且未指定提前量或固定时刻时填 atDeadline，普通待办未要求提醒时省略。不要自行换算日期或响铃时刻。
改口、补充用 {"kind":"patch","changes":{"shiftDueMinutes":30}}，只给改动字段，推迟为正、提早为负，原样保留的字段不填。单独回答上午或下午用 period 为 am 或 pm。只给时间、提醒方式、标题等补充时也用 patch。
歧义用 {"kind":"clarify","action":"todo.add","fields":{},"missing":"period"}，保留已知字段，时段不明时 dueTime 保留12小时的数字。missing 可用 title、dueTime、period、reminderOffset、reminderChannel。
否定、假设、转述、咨询、无操作返回 {"kind":"none"}。多件事、修改已保存记录、无法完整表达的要求返回 {"kind":"unsupported"}。''';

/// 保留相对提前量和固定提醒的区别。只在生成执行参数时换算非标准提前量。
class ReminderDraft implements ActionDraft {
  const ReminderDraft._(this.action, this.fields, this.anchor, this.missing);

  /// 本次允许的唯一动作。
  @override
  final String action;

  /// 已知字段，不含消息、权限和确认凭证。
  @override
  final Map<String, Object> fields;

  /// 提交基准，补充信息时不重置倒计时。
  @override
  final DateTime anchor;

  /// 模型明确指出的歧义，未解决前不得执行。
  @override
  final String? missing;

  static const _questions = {
    'title': '这条待办要记什么？',
    'dueTime': '要设在几点？',
    'period': '这个时间是上午还是下午？',
    'reminderPeriod': '提醒时间是上午还是下午？',
    'reminderOffset': '要提前多长时间提醒？',
    'reminderChannel': '要用闹钟还是通知提醒？',
  };
  static const _common = {
    'title',
    'dueDate',
    'dueTime',
    'repeat',
    'delayMinutes',
    'period',
  };
  static const _options = {
    'reminderMode',
    'reminderOffset',
    'reminderChannel',
    'reminderDate',
    'reminderTime',
  };
  static const _minutes = {'10m': 10, '1h': 60, '1d': 1440, '7d': 10080};

  /// 仅解析结构化提议和修改。拒绝未知字段、隐式清空和无目标的修改。
  static ReminderDraft decode(
    Map<String, dynamic> result,
    DateTime submitted, {
    ReminderDraft? previous,
    bool explicitReminder = false,
    bool explicitAdvance = false,
  }) {
    final change = DraftChange.read(result, previous, _questions);
    final action = change.action;
    if (!const {'todo.add', 'alarm.set'}.contains(action)) {
      throw const FormatException();
    }
    final data = <String, Object>{...change.values};
    var missing = change.missing;
    // 提取漏掉明确的提前量时保留其余字段，等用户补齐。
    if (explicitAdvance &&
        action == 'todo.add' &&
        !change.patch &&
        (data['reminderMode'] == null ||
            data['reminderMode'] == 'atDeadline') &&
        !data.containsKey('reminderOffset')) {
      data['reminderMode'] = 'offset';
      missing ??= 'reminderOffset';
    }
    // 兼容省略到点标记的旧提议。不能覆盖明确关闭、固定、提前或待澄清的设置。
    if (explicitReminder &&
        !explicitAdvance &&
        action == 'todo.add' &&
        !change.patch &&
        !data.keys.any(_options.contains) &&
        change.missing != 'reminderOffset' &&
        change.missing != 'reminderChannel') {
      data['reminderMode'] = 'atDeadline';
    }
    final patch = change.patch;
    return _merge(action, data, submitted, patch ? previous : null, missing);
  }

  /// 本机已消除时段歧义的请求与模型提议共用校验、提前量换算和确认复查。
  static ReminderDraft local(
    ReminderRequest request,
    DateTime due,
    DateTime now, {
    bool keepAtDeadline = false,
  }) {
    final fields = <String, Object>{
      'title': request.title,
      'dueDate': todayIso(due),
      'dueTime': _time(due),
      if (request.daily) 'repeat': 'daily',
      if (request.alarm) 'reminderChannel': 'alarm',
      if (request.minutes > 0) ...{
        'reminderMode': 'offset',
        'reminderOffset': '${request.minutes}m',
      } else if (request.isReminder || request.schedule || keepAtDeadline)
        'reminderMode': 'atDeadline',
    };
    return _merge(
      request.schedule ? 'schedule.add' : 'todo.add',
      fields,
      request.anchor(now),
      null,
      null,
    );
  }

  /// 日程和待办共用时刻平移、固定提醒及提前量计算。
  static ReminderDraft schedule(
    Map<String, Object> values,
    DateTime submitted, {
    ReminderDraft? previous,
  }) => _merge('schedule.add', values, submitted, previous, null);

  /// 日程起点或待办截止时刻。
  DateTime? get due => _due();

  static ReminderDraft _merge(
    String action,
    Map<String, Object> data,
    DateTime submitted,
    ReminderDraft? previous,
    String? missing,
  ) {
    final patch = previous != null;
    final fields = <String, Object>{if (patch) ...previous.fields};
    if (patch) {
      // 固定提醒一旦有了日期就不能随截止时间跨日平移。
      if (fields['reminderMode'] == 'custom' &&
          !fields.containsKey('reminderDate') &&
          !data.containsKey('reminderTime')) {
        final due = previous._due();
        if (due != null) fields['reminderDate'] = todayIso(due);
      }
      if (data.containsKey('dueTime') || data.containsKey('dueDate')) {
        if (fields.containsKey('delayMinutes')) {
          final due = previous._due()!;
          fields['dueDate'] = todayIso(due);
          fields['dueTime'] = _time(due);
          fields.remove('delayMinutes');
        }
      }
      if (data.containsKey('delayMinutes')) {
        fields.removeWhere((k, _) => k == 'dueDate' || k == 'dueTime');
      }
      if (data.containsKey('reminderMode')) {
        final mode = data['reminderMode'];
        if (mode != 'custom') {
          fields.remove('reminderTime');
          fields.remove('reminderDate');
        }
        if (mode != 'offset') fields.remove('reminderOffset');
        if (mode == 'off') fields.remove('reminderChannel');
      }
    }
    for (final MapEntry(:key, :value) in data.entries) {
      if (key == 'shiftDueMinutes' && patch || key == 'delayMinutes') {
        if (value is! int ||
            value.abs() > 525600 ||
            value == 0 ||
            key == 'delayMinutes' && value < 0) {
          throw const FormatException();
        }
        fields[key] = value;
      } else if ((_common.contains(key) ||
              action != 'alarm.set' && _options.contains(key)) &&
          value is String &&
          value.length <= 100) {
        fields[key] = value;
      } else {
        throw const FormatException();
      }
    }
    final reminderPeriod = missing == 'reminderPeriod';
    final resolved =
        patch &&
        (data.containsKey(missing) ||
            missing == 'period' && data.containsKey('dueTime') ||
            missing == 'reminderOffset' &&
                data.containsKey('reminderMode') &&
                data['reminderMode'] != 'offset' ||
            missing == 'reminderChannel' && data['reminderMode'] == 'off' ||
            reminderPeriod &&
                (data.containsKey('period') ||
                    data.containsKey('reminderTime') ||
                    data.containsKey('reminderMode') &&
                        data['reminderMode'] != 'custom') ||
            missing == 'dueTime' && data.containsKey('delayMinutes'));
    final anchor = patch && !data.containsKey('delayMinutes')
        ? previous.anchor
        : submitted;
    if (patch && data.containsKey('shiftDueMinutes')) {
      if (data.containsKey('dueTime') ||
          data.containsKey('dueDate') ||
          data.containsKey('delayMinutes') ||
          data.containsKey('period')) {
        throw const FormatException();
      }
      final old = previous._due();
      if (old == null || previous.missing == 'period') {
        throw const FormatException();
      }
      final shifted = old.add(
        Duration(minutes: fields.remove('shiftDueMinutes')! as int),
      );
      fields.remove('delayMinutes');
      fields['dueDate'] = todayIso(shifted);
      fields['dueTime'] = _time(shifted);
    }
    if (fields.containsKey('period')) {
      final key = patch && reminderPeriod ? 'reminderTime' : 'dueTime';
      final time = _clock(fields[key]);
      final period = fields.remove('period');
      if (time == null ||
          time.hour > 12 ||
          time.hour == 0 ||
          !const {'am', 'pm'}.contains(period)) {
        throw const FormatException();
      }
      final hour = time.hour % 12 + (period == 'pm' ? 12 : 0);
      fields[key] =
          '${hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    return ReminderDraft._(
      action,
      Map.unmodifiable(fields),
      anchor,
      resolved ? null : missing,
    );
  }

  static String _time(DateTime date) =>
      date.toIso8601String().substring(11, 16);
  static ({int hour, int minute})? _clock(Object? raw) {
    if (raw is! String || normalizeTimeArg(raw) != raw) {
      return null;
    }
    return (
      hour: int.parse(raw.substring(0, 2)),
      minute: int.parse(raw.substring(3)),
    );
  }

  String? _date(Object? value) => draftDate(value, anchor);

  static DateTime? _at(String? date, Object? time) {
    if (date == null || _clock(time) == null) return null;
    final value = DateTime.tryParse('${date}T$time');
    return value != null && _time(value) == time ? value : null;
  }

  DateTime? _due() {
    if (fields['delayMinutes'] case final int minutes) {
      final at = anchor.add(Duration(minutes: minutes));
      return DateTime(at.year, at.month, at.day, at.hour, at.minute);
    }
    final day = fields['dueDate'];
    final time = fields['dueTime'];
    final date = day == null ? todayIso(anchor) : _date(day);
    final first = _at(date, time);
    if (first == null || day != null || first.isAfter(anchor)) return first;
    return _at(
      todayIso(DateTime(anchor.year, anchor.month, anchor.day + 1)),
      time,
    );
  }

  /// 本机检查只依赖草稿和时间。任何问题都不产生可执行参数。
  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_questions[missing]!);
    final alarm = action == 'alarm.set';
    final name = fields['title'] as String?;
    if (!alarm && name == null) return ask(_questions['title']!);
    if (name != null && name.runes.length > 50) return ask('标题过长，请缩短到 50 字以内。');
    final schedule = action == 'schedule.add';
    final recurring = !const {null, 'none'}.contains(fields['repeat']);
    if (recurring && fields['repeat'] != 'daily' && !schedule) {
      return ask('暂不支持这个重复周期，请核对。');
    }
    if (fields.containsKey('delayMinutes') &&
        (fields.containsKey('dueDate') || fields.containsKey('dueTime'))) {
      return ask('倒计时和指定时刻冲突，请选择一种。');
    }
    final date = _date(fields['dueDate']);
    if (fields.containsKey('dueDate') && date == null) return ask('请核对日期。');
    final due = _due();
    if (fields.containsKey('dueTime') && due == null) {
      return ask('请核对时间，使用 00:00 到 23:59 之间的时刻。');
    }
    if (due != null && !due.isAfter(now)) return ask('这个时间已经过去了，要改到什么时候？');
    if (alarm) {
      if (due == null) return ask(_questions['dueTime']!);
      if (recurring && (date != null || fields.containsKey('delayMinutes'))) {
        return ask('重复闹钟暂不能指定起始日期，请核对。');
      }
      return (
        question: null,
        args: <String, Object>{
          'label': name ?? '闹钟',
          'hour': due.hour,
          'minute': due.minute,
          if (recurring)
            'days': [1, 2, 3, 4, 5, 6, 7]
          else
            'date': todayIso(due),
        },
        remindAt: due,
      );
    }
    final mode =
        fields['reminderMode'] ??
        (schedule && due != null ? 'atDeadline' : null);
    final channel = fields['reminderChannel'];
    final offset = fields['reminderOffset'];
    final fixed =
        fields.containsKey('reminderDate') ||
        fields.containsKey('reminderTime');
    if (!const {null, 'atDeadline', 'custom', 'offset', 'off'}.contains(mode) ||
        !const {null, 'notification', 'alarm'}.contains(channel) ||
        mode == 'off' && channel != null ||
        mode != 'custom' && fixed ||
        mode != 'offset' && offset != null) {
      return ask('提醒设置有冲突，请核对提醒时间和方式。');
    }
    final args = <String, Object>{
      'title': name!,
      if (due != null) ...{
        'dueDate': todayIso(due),
        'dueTime': _time(due),
      } else
        'dueDate': ?date,
      if (recurring) 'repeat': fields['repeat']!,
      'reminderChannel': ?channel,
    };
    if (recurring && !args.containsKey('dueDate')) return ask('从哪一天开始重复？');
    if (mode == 'off' || due == null && mode == null && channel == null) {
      args['reminderMode'] = 'off';
      return (question: null, args: args, remindAt: null);
    }
    if (due == null) return ask(_questions['dueTime']!);
    var at = due;
    if (mode == 'custom') {
      final fixedDate = fields['reminderDate'];
      final when = _at(
        fixedDate == null ? todayIso(due) : _date(fixedDate),
        fields['reminderTime'],
      );
      if (when == null || when.isAfter(due) || recurring) {
        return ask('请核对固定提醒的日期和时间，重复事项请使用相对提前量。');
      }
      at = when;
    } else if (mode == 'offset' || mode == null && channel == null) {
      final value = offset as String? ?? (mode == null ? '10m' : '');
      final match = RegExp(r'^([1-9]\d{0,4})([mhd])$').firstMatch(value);
      if (match == null) return ask(_questions['reminderOffset']!);
      final minutes =
          int.parse(match[1]!) * const {'m': 1, 'h': 60, 'd': 1440}[match[2]]!;
      final code = _minutes.entries
          .where((e) => e.value == minutes)
          .firstOrNull
          ?.key;
      if (code == null && recurring) return ask('重复事项不支持这个提前量，请调整提醒时间。');
      at = due.subtract(Duration(minutes: minutes));
      // 普通待办默认提前十分钟。默认时刻已过时沿用直接提醒的规则。
      if (mode == null && !at.isAfter(anchor)) {
        at = due;
        args['reminderMode'] = 'atDeadline';
      }
      if (code != null && mode != null) {
        args['reminderMode'] = 'offset';
        args['reminderOffset'] = code;
      }
    } else {
      args['reminderMode'] = 'atDeadline';
    }
    if (!at.isAfter(now)) return ask('提醒时间已经过去了，想改到什么时候？');
    if (mode != null && !args.containsKey('reminderMode')) {
      args.addAll({
        'reminderMode': 'custom',
        'reminderDate': todayIso(at),
        'reminderTime': _time(at),
      });
    }
    return (question: null, args: args, remindAt: at);
  }
}
