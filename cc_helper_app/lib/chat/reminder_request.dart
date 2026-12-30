import '../agent/date_utils.dart';
import '../core_logic/core/core.dart' show coreCnToNum;
import '../agent/tools/date_arg.dart';

/// 提醒、待办和日程的用户指令。语音整理和消息派发共用同一套判断。
class ReminderRequest {
  ReminderRequest._(
    this.title,
    this.day,
    this._time,
    this.minutes,
    this.tonight,
    this.correction,
    this.isReminder, {
    this.schedule = false,
    this.alarm = false,
    this.daily = false,
    this.delay,
    this._since,
  });

  /// 是否写入日程而非待办。
  final bool schedule;

  /// 独立闹钟使用日程的响铃通道，改口或补时间后也要保留。
  final bool alarm;

  /// 用户明确要求每日重复。
  final bool daily;

  /// 相对时长从发话时起算。
  final int? delay;
  final DateTime? _since;

  /// 补标题或修改提前量时，不能从第二次发话起重新倒计时。
  ReminderRequest startingAt(DateTime now) {
    if (delay == null || _since != null) return this;
    return ReminderRequest._(
      title,
      day,
      _time,
      minutes,
      tonight,
      correction,
      isReminder,
      schedule: schedule,
      alarm: alarm,
      delay: delay,
      since: now,
    );
  }

  /// 明确的定时操作不需要等待模型。
  bool get hasTime => _time.isNotEmpty || delay != null;

  /// 普通待办允许不指定时刻。
  bool get untimed =>
      _time.isEmpty && delay == null && !isReminder && !schedule;

  /// 无时间时保留用户指定的日期。
  String? dateAt(DateTime now) {
    final parsed = resolveDateArg(day, todayIso(now));
    return parsed is DateArgResolved ? parsed.iso : null;
  }

  /// 连续复述只刷新同一条尚未确认的提议。
  bool sameAs(ReminderRequest other) =>
      title == other.title &&
      day == other.day &&
      _time == other._time &&
      minutes == other.minutes &&
      delay == other.delay &&
      schedule == other.schedule &&
      alarm == other.alarm &&
      daily == other.daily &&
      isReminder == other.isReminder &&
      tonight == other.tonight;

  /// 去掉时间、指令和提前量后的事项。
  final String title;

  /// 原话中的日期，未指定时为空。
  final String? day;

  final String _time;

  /// 显式指定的提前分钟数。
  final int minutes;

  /// 顺带记下的今晚待办，不设置提醒。
  final String? tonight;

  /// 用户明确表示在纠正前一句。
  final bool correction;

  /// 用户明确要求提醒，普通新增则使用待办默认设置。
  final bool isReminder;

  static const _correction = r'(?:我(?:刚才|刚刚)?不是说了[吗嘛]|我是让你|我的意思是|我是说)';
  static const _prefix =
      '^(?<correction>$_correction[？?]?)?[，, ]*(?:请|麻烦)?你?(?:帮我|给我)?';
  static const _day = r'今天|明天|后天|大后天|(?:下个?|本|这)?(?:周|星期)[一二三四五六日天]';
  static const _period = r'早上|上午|中午|下午|晚上|凌晨|半夜';
  static const _clock =
      r'(?:[零一二两三四五六七八九十0-9]{1,3}点(?:半|钟|一刻|三刻|[零一二三四五六七八九十0-9]{1,3}分|[零一二三四五]十[一二三四五六七八九]?|零[一二三四五六七八九]|[0-5]\d)?|\d{1,2}[:：]\d{2})';
  static const _number = r'(?:\d{1,3}|[一二两三四五六七八九]?十[一二三四五六七八九]?|[一二两三四五六七八九])';
  static const _duration = '(?:半小时|$_number(?:分钟|个?半?小时))';
  static const _relative = '(?:再?过?$_duration(?:以?后|之后)|过$_duration)';
  static const _when =
      '(?:(?<delay>$_relative)|(?:(?<day>$_day)的?)? *(?<time>(?:$_period)? *$_clock))';
  static const _verb =
      '(?<verb>提醒(?:我|一下我?|下我?)|(?:添加|新增|新建|加|建|记)(?:一个|一条|个|条)?(?:[待代]办(?:事项)?|日程))';
  // 只有日期、时段时也接住，例如明早提醒我开会，再追问几点。
  static final _partialFirst = RegExp(
    '($_prefix)(?<partial>(?:$_day)(?:$_period)?|$_period)[，, ]*(?:帮我|给我)?$_verb[，, ]*',
  );
  static final _command = RegExp('$_prefix$_verb[，,：: ]*');
  static final _partial = RegExp(
    '^(?:(?<day>$_day)的? *)?(?<period>$_period)? *',
  );
  static final _trailing = RegExp('[，, ]*$_when[。！!]*\$');
  static final _lead = RegExp(
    '(?:[，, ]*提前($_duration)提醒我?)(?=[。！!]*\$|[，, ]+(?:顺便|再)?把?今晚)',
  );
  static final _changeLead = RegExp(
    '^(?:改成|改为)?提前($_duration)(?:提醒我?)?[。！!]*\$',
  );
  static final _rename = RegExp(r'^(?:标题|事项|内容|名字)(?:改成|改为|换成)(.+)$');
  static final _change = RegExp('^不是($_clock)[，, ]*是(.+)\$');
  static final _relativeOnly = RegExp('^(?:改成|改到|改为)?($_relative)\$');

  static int? _minutes(String value) {
    final match = RegExp(_duration).firstMatch(value);
    if (match == null) return null;
    final raw = match[0]!;
    if (raw == '半小时') return 30;
    final amount = coreCnToNum(RegExp(_number).firstMatch(raw)?[0]);
    if (amount == null || amount < 1) return null;
    final n = raw.endsWith('分钟')
        ? amount
        : amount * 60 + (raw.contains('半') ? 30 : 0);
    return n <= 1440 ? n : null;
  }

  static String _spoken(String text) => text
      .trim()
      .replaceAllMapped(
        RegExp(
          r'(今|明|后)(早|晚)(?:上)?(?=[零一二两三四五六七八九十0-9]|[，, ]*(?:帮我|给我)?提醒|[。！!]*$)',
        ),
        (m) => '${m[1]}天${m[2]}上',
      )
      .replaceAllMapped(
        RegExp(r'(早上|上午|中午|下午|晚上|凌晨|半夜) +(?=[零一二两三四五六七八九十0-9])'),
        (m) => m[1]!,
      )
      .replaceAllMapped(RegExp(r'([一二两三四五六七八九十0-9]) +点'), (m) => '${m[1]}点');

  static final _periodPrefix = RegExp('^(?:$_period)');
  static final _detail = RegExp(
    '[，,。 ]*(?:(?:那就是|就是|就|改成|改到|改为|换成|是|$_correction)[，,？? ]*)?'
    '(?:(?<day>$_day)的? *)?(?<period>$_period)? *(?<clock>$_clock)?',
  );
  static final _suffix = RegExp('那就是|就是|$_day|$_period');
  static final _task = RegExp(
    r'^[，,：: ]*([^，,。；;！？!?]{1,40}?)(?:[，, ]+(?:顺便|再)?把?今晚([^，,。；;！？!?]{1,35}?)(?:的事情|的事)?也?记下来)?[。！!]*$',
  );
  static final _verbFirst = RegExp('$_prefix$_verb[，,：: ]*在?$_when');
  static final _timeFirst = RegExp('$_prefix在?$_when[，, ]*(?:帮我|给我)?$_verb');
  static final _unsafe = RegExp(
    r'明天|今天|后天|昨[天晚]|今晚|明早|每[日天周月年个晚早]|取消|不[要用必想]|不再|别了|撤销|撤回|改到|改为|[几哪]点|什么时候|多久|什么时间|多少|怎么|如何|让我|他说|她说|请问|可以吗|能否|是否|帮我记|记一笔|待办|代办|日程|工作日|下个月|下周|星期|[分时]钟?后|[分时]钟?以后|[分钟]前|小时|分钟|[\u201c\u201d]|提醒一下|别提醒|删除|清空|如果|假如|顺便|提前|提醒我|然后|同时|并且|改成|[?？「」\r\n]|<\||[一二两三四五六七八九十0-9]点|\d[:：]\d|算了|不是|还是|或者',
  );

  /// 先分离时间，再解析事项，避免把没有事项的十点半拆成十点和半。
  static ReminderRequest? parse(String text) {
    final request = draft(text);
    return request == null || request.title.isEmpty ? null : request;
  }

  /// 识别不完整但明确的命令，缺什么只问什么。
  static ReminderRequest? draft(String text) {
    if (text.length > 140 || text.contains('\n')) return null;
    text = _spoken(text);
    // 事项在前、指令在句尾时，仍走同一套安全检查和缺失时间追问。
    final trailingRequest = RegExp(
      r'^([^，,。；;！？!?]{1,40}?)这件事[，, ]*(今天|明天|后天)[，, ]*(?:(?:帮我|给我)?提醒(?:我|一下我?|下我?)|帮我设个提醒)[。！!]*$',
    ).firstMatch(text);
    if (trailingRequest != null && !_unsafe.hasMatch(trailingRequest[1]!)) {
      text = '提醒我${trailingRequest[2]} ${trailingRequest[1]}';
    }
    // 只匹配完整的设闹钟命令，避免把查询、取消或修改识别成新建。
    final alarmRequest = _alarmCommand(text);
    if (alarmRequest != null) return alarmRequest;
    final first = _partialFirst.firstMatch(text);
    if (first != null) {
      final verb = first.namedGroup('verb');
      final partial = first.namedGroup('partial');
      text = '${first[1]}$verb$partial ${text.substring(first.end)}';
    }
    final dailyPrefix = RegExp(
      '^($_prefix(?:提醒我|提醒一下|提醒下)?)(每天|每日)(?=(?:$_period|$_clock))',
    ).firstMatch(text);
    final daily = dailyPrefix != null;
    if (daily) text = text.replaceRange(0, dailyPrefix.end, dailyPrefix[1]!);
    final lead = _lead.firstMatch(text);
    final minutes = lead == null ? 0 : _minutes(lead[1]!);
    if (minutes == null) return null;
    if (lead != null) text = text.replaceRange(lead.start, lead.end, '');
    final match = _verbFirst.firstMatch(text) ?? _timeFirst.firstMatch(text);
    final command = match ?? _command.firstMatch(text);
    if (command == null) return null;
    final verb = command.namedGroup('verb')!;
    final schedule = verb.endsWith('日程');
    if (daily && (!verb.startsWith('提醒') || lead != null || match == null)) {
      return null;
    }
    final reminder = verb.startsWith('提醒') || minutes > 0;
    var rest = text.substring(command.end).trim();
    final trailing = match == null ? _trailing.firstMatch(rest) : null;
    final when = match ?? trailing;
    final partial = when == null ? _partial.firstMatch(rest) : null;
    if (trailing != null) rest = rest.substring(0, trailing.start);
    if (partial != null) rest = rest.substring(partial.end).trim();
    final day = when?.namedGroup('day') ?? partial?.namedGroup('day');
    if (daily && day != null) return null;
    final time = _normalize(
      when?.namedGroup('time') ?? partial?.namedGroup('period') ?? '',
    );
    final rawDelay = when?.namedGroup('delay');
    final delay = rawDelay == null ? null : _minutes(rawDelay);
    if (rawDelay != null && delay == null) return null;
    final correction = command.namedGroup('correction') != null;
    if (RegExp(r'^[。！! ]*$').hasMatch(rest)) {
      return ReminderRequest._(
        '',
        day,
        time,
        minutes,
        null,
        correction,
        reminder,
        schedule: schedule,
        daily: daily,
        delay: delay,
      );
    }
    if (match == null &&
        RegExp(
          r'^(?:在|到|过|再过|[零一二两三四五六七八九十0-9]+[点月日号分]|半小时|周[一二三四五六日天]|明早|明晚|今晚|今早|明天|今天|后天|每天|一会|稍后|等会|等下|到时|一下|一下我)',
        ).hasMatch(rest)) {
      return null;
    }
    if (when == null &&
        !reminder &&
        !schedule &&
        RegExp(
          r'^(?:早晚|稍晚|这周|周末|下个月|下星期|下周|本周|月底|下个月底|周[一二三四五六日天]|(?:今|明|后)[早晚])',
        ).hasMatch(rest)) {
      return null;
    }
    final split = _suffix.firstMatch(rest);
    final extra = split == null ? null : _details(rest.substring(split.start));
    final task = _task.firstMatch(
      extra == null
          ? rest
          : rest
                .substring(0, split!.start)
                .replaceFirst(RegExp(r'[，,。 ]+$'), ''),
    );
    if (task == null) return null;
    final title = task[1]!.trim();
    final other = task[2]?.trim();
    if (title.isEmpty ||
        other == '' ||
        _unsafe.hasMatch(title) ||
        (other != null && _unsafe.hasMatch(other)) ||
        RegExp(r'^(?:到|至|左右|过|之前|以后|[零一二三四五六七八九十0-9]+分?|[:：])|[吗呢吧么]$')
            .hasMatch(title)) {
      return null;
    }
    if (RegExp(r'^(?:什么|啥|吗|一下|我|有哪些|列表|有哪些事|几点|一个|一个提醒)$').hasMatch(title) ||
        RegExp(r'^(?:提醒|[，, ]*提前)|[吗呢嘛么？?]$').hasMatch(title) ||
        ((schedule || daily) && other != null) ||
        (delay != null && extra != null)) {
      return null;
    }
    if (daily && extra?.day != null) return null;
    final request = ReminderRequest._(
      title,
      day,
      time,
      minutes,
      other,
      correction,
      reminder,
      schedule: schedule,
      daily: daily,
      delay: delay,
    );
    return extra == null ? request : request._withDetail(extra, repeated: true);
  }

  static const _setAlarm = '(?:定|订|设|设置|加|上)(?:一个|个)?';
  static final _alarmPatterns = [
    RegExp(
      '$_prefix(?<daily>每天|每日)?$_when[，, ]*(?:帮我|给我)?(?:$_setAlarm(?:起床)?闹钟|叫我起床|叫醒我)[。！!]*'
      r'$',
    ),
    RegExp(
      '$_prefix$_setAlarm(?<daily>每天|每日)?$_when的?(?:起床)?闹钟[。！!]*'
      r'$',
    ),
    RegExp(
      '$_prefix$_setAlarm(?:起床)?闹钟[，, ]*(?<daily>每天|每日)?(?:$_when)?[。！!]*'
      r'$',
    ),
  ];

  static ReminderRequest? _alarmCommand(String text) {
    if (!text.contains('闹钟') &&
        !text.contains('叫我起床') &&
        !text.contains('叫醒我')) {
      return null;
    }
    for (final pattern in _alarmPatterns) {
      final m = pattern.firstMatch(text);
      if (m == null) continue;
      final daily = m.namedGroup('daily') != null;
      final delay = m.namedGroup('delay');
      final minutes = delay == null ? null : _minutes(delay);
      final day = m.namedGroup('day');
      if (daily && (delay != null || day != null) ||
          delay != null && minutes == null) {
        return null;
      }
      return ReminderRequest._(
        text.contains('起床') || text.contains('叫醒') ? '起床' : '闹钟',
        day,
        _normalize(m.namedGroup('time') ?? ''),
        0,
        null,
        m.namedGroup('correction') != null,
        true,
        schedule: true,
        alarm: true,
        daily: daily,
        delay: minutes,
      );
    }
    return null;
  }

  static String _normalize(String text) {
    var time = text
        .replaceAll('钟', '')
        .replaceAll('：', ':')
        .replaceAll(' ', '');
    final split = RegExp(r'^([零一二两三四五六七八九十0-9]{1,3})点(.*)$').firstMatch(time);
    if (split != null) {
      if (!RegExp(r'^(?:[0-9]{1,2}|零|十[三四五六七八九]|二十[一二三]?)$')
          .hasMatch(split[1]!)) {
        return time;
      }
      final hour = coreCnToNum(split[1]);
      if (hour != null && (hour == 0 || hour >= 13 && hour <= 23)) {
        final minute = normalizeChineseTimeArg('上午八点${split[2]}')?.hhmm
            .substring(3);
        if (minute != null) return '${hour.toString().padLeft(2, "0")}:$minute';
      }
    }
    if (time.startsWith('下午六点') ||
        time.startsWith('下午6点') ||
        time.startsWith('下午6:')) {
      time = time.replaceFirst('下午', '晚上');
    }
    // 带时段的数字听写按中文时段校验，避免把下午 3:00 当凌晨。
    return RegExp(r'^\D+\d{1,2}:\d{2}$').hasMatch(time)
        ? time.replaceFirst(':', '点')
        : time;
  }

  // 整段必须只包含日期、时段、时刻和衔接词。重复说明不能互相矛盾。
  static ({String? day, String? period, String? clock})? _details(String text) {
    text = text.trim().replaceFirst(RegExp(r'[。！!]+$'), '');
    if (text.isEmpty || text.length > 100) return null;
    String? day, period, clock;
    var offset = 0;
    while (offset < text.length) {
      final part = _detail.matchAsPrefix(text, offset);
      if (part is! RegExpMatch) return null;
      final d = part.namedGroup('day');
      final p = part.namedGroup('period');
      final t = part.namedGroup('clock');
      if (d == null && p == null && t == null) return null;
      if (d != null && day != null && d != day ||
          p != null && period != null && p != period ||
          t != null && clock != null && !_sameClock(t, clock)) {
        return null;
      }
      day ??= d;
      period ??= p;
      clock ??= t;
      offset = part.end;
    }
    return (day: day, period: period, clock: clock);
  }

  static final _misheardTen = RegExp(
    '($_prefix提醒我[，, ]*(?:(?:$_day)的?)? *(?:$_period)? *)时(?=[一二]点)',
  );

  /// 只在完整的提醒时间位置修正本机听写的同音字，保留标题和其他话语。
  static String? voiceCommand(String text) {
    if (text.length > 140) return null;
    final corrected = text.replaceFirstMapped(
      _misheardTen,
      (match) => '${match[1]}十',
    );
    if (draft(corrected) != null) return corrected;
    text = _spoken(text);
    if (_relativeOnly.hasMatch(text) ||
        _changeLead.hasMatch(text) ||
        _rename.hasMatch(text) ||
        RegExp(r'^不是[^？?]{1,40}[，, ]*是[^？?]{1,40}$').hasMatch(text) ||
        _change.hasMatch(text)) {
      return text;
    }
    return _details(text) == null ? null : text;
  }

  /// 上一轮仍在等待确认或补充时间时，沿用事项和提醒方式。
  ReminderRequest? followUp(String text) {
    if (text.isEmpty || text.length > 100 || text.contains('\n')) return null;
    text = _spoken(text).replaceFirst(RegExp(r'[。！!]+$'), '');
    // 只替换用户明确指出的原事项，不改动日期、提醒时间和提前量。
    final replace = RegExp(r'^不是(.+?)[，, ]*是 *(.+)$').firstMatch(text);
    if (replace != null && replace[1]!.trim() == title) {
      text = '标题改成${replace[2]}';
    }
    final rename = _rename.firstMatch(text);
    final lead = _changeLead.firstMatch(text);
    final relative = _relativeOnly.firstMatch(text);
    final change = _change.firstMatch(text);
    if (change != null) {
      if (!_sameClock(change[1]!, _time.replaceFirst(_periodPrefix, ''))) {
        return null;
      }
      text = change[2]!;
    }
    if (lead != null || relative != null) {
      if (daily || alarm && lead != null) return null;
      final n = _minutes((lead ?? relative!)[1]!);
      if (n == null) return null;
      return ReminderRequest._(
        title,
        relative == null ? day : null,
        relative == null ? _time : '',
        lead == null ? minutes : n,
        tonight,
        true,
        true,
        schedule: schedule,
        alarm: alarm,
        daily: daily,
        delay: relative == null ? delay : n,
        since: relative == null ? _since : null,
      );
    }
    if (rename != null || title.isEmpty && _details(text) == null) {
      final name = (rename?[1] ?? text).trim();
      if (name.isEmpty ||
          name.length > 40 ||
          _unsafe.hasMatch(name) ||
          RegExp(
            r'[，,。！？?]|^(?:好的?|确认|可以|算了|取消|知道了|是的?|不用|停止|查|打开|帮我|提醒|今天|明天|后天|你|什么|怎么|有哪|我想|改成|天气|谢谢|再见|说个|讲个|聊|记账|打卡|体重|收入|支出|记个笔记|算[一算]|早上好|晚上好)|[吗呢吧么]$',
          ).hasMatch(name)) {
        return null;
      }
      return ReminderRequest._(
        name,
        day,
        _time,
        minutes,
        tonight,
        true,
        isReminder,
        schedule: schedule,
        alarm: alarm,
        daily: daily,
        delay: delay,
        since: _since,
      );
    }
    final detail = _details(text);
    return detail == null ? null : _withDetail(detail, repeated: false);
  }

  ReminderRequest? _withDetail(
    ({String? day, String? period, String? clock}) detail, {
    required bool repeated,
  }) {
    if (delay != null && detail.clock == null) return null;
    final oldPeriod = _periodPrefix.firstMatch(_time)?[0];
    final oldClock = _time.replaceFirst(_periodPrefix, '');
    if (repeated &&
        (day != null && detail.day != null && day != detail.day ||
            oldPeriod != null &&
                detail.period != null &&
                oldPeriod != detail.period ||
            detail.clock != null && !_sameClock(oldClock, detail.clock!))) {
      return null;
    }
    final period =
        detail.period ??
        (detail.clock == null ||
                repeated ||
                !detail.clock!.contains(':') &&
                    !_normalize(detail.clock!).contains(':')
            ? oldPeriod
            : null);
    final time = _normalize((period ?? '') + (detail.clock ?? oldClock));
    return ReminderRequest._(
      title,
      detail.day ?? day,
      time,
      minutes,
      tonight,
      true,
      isReminder,
      schedule: schedule,
      alarm: alarm,
      daily: daily,
    );
  }

  // 复用中文时刻的分钟、刻钟和合法小时规则，不放宽通用工具的入参校验。
  static String? _face(String time) {
    for (final prefix in ['上午', '凌晨', '中午']) {
      final parsed = normalizeChineseTimeArg(_normalize('$prefix$time'));
      if (parsed != null) return parsed.hhmm;
    }
    return null;
  }

  static bool _sameClock(String a, String b) =>
      a == b || _face(a) != null && _face(a) == _face(b);

  /// 听清了几点就只追问缺的时段，避免让用户把事项和时间再说一遍。
  String get timeQuestion {
    if (title.isEmpty) {
      return schedule
          ? '要安排什么日程？'
          : isReminder
          ? '要提醒你做什么？'
          : '要添加什么待办？';
    }
    if (_time.isEmpty || _periodPrefix.firstMatch(_time)?[0] == _time) {
      return '「$title」的时间是${day ?? ""}$_time几点？';
    }
    if (!_periodPrefix.hasMatch(_time) && _face(_time) != null) {
      return '「$title」是${day ?? ''}$_time，指的是哪个时段？可以直接说上午、下午或晚上。';
    }
    return '请补充「$title」的准确时间，比如上午十点或 18:30。';
  }

  /// 未说日期时，只在确认卡中建议最近一次。明确说了今天就不自动顺延。
  DateTime? dueAt(DateTime now) {
    if (delay != null) {
      final due = (_since ?? now).add(Duration(minutes: delay!));
      return DateTime(due.year, due.month, due.day, due.hour, due.minute);
    }
    final today = todayIso(now);
    final parsed = resolveDateTimeArg(day ?? '今天', _time, today);
    if (parsed is! DateTimeArgResolved || parsed.hhmm == null) {
      if (alarm) return null;
      // 裸时刻只预览今天接下来六小时内的那一次，不擅自跨天。
      if (day != null && day != '今天' || _periodPrefix.hasMatch(_time)) {
        return null;
      }
      final face = _face(_time);
      if (face == null) return null;
      final hour = int.parse(face.substring(0, 2)) % 12;
      final minute = int.parse(face.substring(3));
      for (final h in [hour, hour + 12]) {
        final due = DateTime(now.year, now.month, now.day, h, minute);
        if (due.isAfter(now) &&
            due.difference(now) <= const Duration(hours: 6)) {
          return due;
        }
      }
      return null;
    }
    final due = DateTime.parse('${parsed.iso}T${parsed.hhmm}');
    if (day == null && !due.isAfter(now)) {
      return DateTime(due.year, due.month, due.day + 1, due.hour, due.minute);
    }
    return due;
  }
}
