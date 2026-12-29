import '../agent/date_utils.dart';
import '../agent/tools/date_arg.dart';

/// 仅识别完整的定时待办指令。语音整理和消息派发共用同一套判断。
class ReminderRequest {
  ReminderRequest._(
    this.title,
    this.day,
    this._time,
    this.minutes,
    this.tonight,
    this.correction,
    this.isReminder,
  );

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

  static const _prefix =
      r'^(?<correction>我是让你|我的意思是|我是说)?[，, ]*(?:请|麻烦)?你?(?:帮我|给我)?';
  static const _when =
      r'(?<day>今天|明天|后天)?\s*在?(?<time>(?:早上|上午|中午|下午|晚上|凌晨|半夜)?\s*(?:[一二两三四五六七八九十0-9]{1,3}点(?:半|钟|一刻|三刻|[零一二三四五六七八九十0-9]{1,3}分)?|\d{1,2}[:：]\d{2}))';
  static final _task = RegExp(
    r'^[，,：: ]*([^，,。；;！？!?]{1,40}?)(?:[，, ]*提前(半小时|30分钟|十分钟|10分钟|一小时|1小时)提醒)?(?:[，, ]+(?:顺便|再)?把?今晚([^，,。；;！？!?]{1,35}?)(?:的事情|的事)?也?记下来)?[。！!]*$',
  );
  static final _verbFirst = RegExp(
    '$_prefix(?<verb>提醒我|(?:添加|新增|新建|加|建)(?:一个|一条|个|条)?[待代]办(?:事项)?)[，,：: ]*$_when',
  );
  static final _timeFirst = RegExp('$_prefix$_when[，, ]*(?<verb>提醒我)');
  static final _unsafe = RegExp(
    r'取消|不[要用必想]|别提醒|删除|清空|如果|假如|顺便|提前|提醒我|然后|同时|并且|改成|每天|每周|[?？「」\r\n]|<\||[一二两三四五六七八九十0-9]点|\d[:：]\d|算了|不用了|别了|不是|还是|或者',
  );

  /// 先分离时间，再解析事项，避免把没有事项的十点半拆成十点和半。
  static ReminderRequest? parse(String text) {
    text = text.trim();
    if (text.length > 140 || text.contains('\n')) return null;
    final match = _verbFirst.firstMatch(text) ?? _timeFirst.firstMatch(text);
    if (match == null) return null;
    final task = _task.firstMatch(text.substring(match.end));
    if (task == null) return null;
    final title = task[1]!.trim();
    final other = task[3]?.trim();
    if (title.isEmpty ||
        other == '' ||
        _unsafe.hasMatch(title) ||
        (other != null && _unsafe.hasMatch(other)) ||
        RegExp(r'^(?:到|至|左右|过|之前|以后|[零一二三四五六七八九十0-9]+分?|[:：])|[吗呢吧么]$')
            .hasMatch(title)) {
      return null;
    }
    var time = match
        .namedGroup('time')!
        .replaceAll('钟', '')
        .replaceAll('：', ':')
        .replaceAll(RegExp(r'\s+'), '');
    // 带时段的数字听写也按中文时段校验，避免把下午 3:00 当凌晨。
    if (RegExp(r'^\D+\d{1,2}:\d{2}$').hasMatch(time)) {
      time = time.replaceFirst(':', '点');
    }
    final minutes = switch (task[2]) {
      '半小时' || '30分钟' => 30,
      '一小时' || '1小时' => 60,
      '十分钟' || '10分钟' => 10,
      _ => 0,
    };
    return ReminderRequest._(
      title,
      match.namedGroup('day'),
      time,
      minutes,
      other,
      match.namedGroup('correction') != null,
      match.namedGroup('verb') == '提醒我' || minutes > 0,
    );
  }

  /// 未说日期时，只在确认卡中建议最近一次。明确说了今天就不自动顺延。
  DateTime? dueAt(DateTime now) {
    final today = todayIso(now);
    final parsed = resolveDateTimeArg(day ?? '今天', _time, today);
    if (parsed is! DateTimeArgResolved || parsed.hhmm == null) return null;
    final due = DateTime.parse('${parsed.iso}T${parsed.hhmm}');
    if (day == null && !due.isAfter(now)) {
      return DateTime(due.year, due.month, due.day + 1, due.hour, due.minute);
    }
    return due;
  }
}
