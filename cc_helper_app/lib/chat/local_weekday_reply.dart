/// Answers a standalone weekday question from the device's local calendar.
/// Whole-sentence matching keeps compound requests and quoted text on the
/// ordinary chat path; attachments must be excluded by the caller.
String? localWeekdayReply(String raw, {DateTime? now}) {
  final match = _question.firstMatch(raw.trim());
  if (match == null) return null;
  final day = match.namedGroup('day')!;
  final offset = switch (day) {
    '昨天' => -1,
    '明天' => 1,
    _ => 0,
  };
  final local = (now ?? DateTime.now()).toLocal();
  // Calendar arithmetic avoids a daylight-saving transition shifting the day.
  final date = DateTime(local.year, local.month, local.day + offset);
  return '$day是星期${_weekdays[date.weekday - 1]}。';
}

const _weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];

final _question = RegExp(
  r'^(?:(?:请问|请|麻烦你|麻烦|帮我|告诉我|帮我查一下|帮我看看)\s*)?'
  r'(?<day>今天|今日|昨天|明天)\s*(?:是\s*)?'
  r'(?:星期|礼拜|周)\s*几(?:呢|呀|啊|来着)?[？?。！!\s]*$',
);
