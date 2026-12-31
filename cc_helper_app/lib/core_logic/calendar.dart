/// 各模块共用公历规则。调用方决定是否去空格、限制年份或接受非标准格式。
typedef CalendarDate = ({int year, int month, int day});

/// 非法月份返回 0。
int calendarMonthLength(int year, int month) {
  const lengths = [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  if (month < 1 || month > 12) return 0;
  if (month == 2 && year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) {
    return 29;
  }
  return lengths[month];
}

int _pair(String value, int offset) {
  final a = value.codeUnitAt(offset) - 48;
  final b = value.codeUnitAt(offset + 1) - 48;
  return a < 0 || a > 9 || b < 0 || b > 9 ? -1 : a * 10 + b;
}

/// 只拆分 YYYY-MM-DD，保留可由 DateTime 进位的越界月、日。
CalendarDate? isoParts(Object? value) =>
    value is String && value.length == 10 ? _datePrefix(value) : null;

CalendarDate? _datePrefix(String value) {
  if (value[4] != '-' || value[7] != '-') return null;
  final century = _pair(value, 0), year = _pair(value, 2);
  final month = _pair(value, 5), day = _pair(value, 8);
  if ((century | year | month | day) < 0) return null;
  return (year: century * 100 + year, month: month, day: day);
}

/// 批量读盘常见的 UTC 时间戳。其他精度、时区和写法仍交给 DateTime.tryParse。
DateTime? parseTimestamp(String value) {
  final ms = value.length == 24;
  if ((value.length == 20 || ms) &&
      value.endsWith('Z') &&
      value[10] == 'T' &&
      value[13] == ':' &&
      value[16] == ':' &&
      (!ms || value[19] == '.')) {
    final date = _datePrefix(value);
    final h = _pair(value, 11), m = _pair(value, 14), s = _pair(value, 17);
    final first = ms ? _pair(value, 20) : 0;
    final last = ms ? value.codeUnitAt(22) - 48 : 0;
    if (date != null && (h | m | s | first | last) >= 0 && last <= 9) {
      return DateTime.utc(
        date.year,
        date.month,
        date.day,
        h,
        m,
        s,
        first * 10 + last,
      );
    }
  }
  return DateTime.tryParse(value);
}

/// 默认严格校验。旧日程允许单数月日及 int.tryParse 可解析的其他写法。
CalendarDate? calendarDate(Object? value, {bool flexible = false}) {
  var date = isoParts(value);
  if (date == null && flexible && value is String) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    date = (year: y, month: m, day: d);
  }
  if (date == null ||
      date.day < 1 ||
      date.day > calendarMonthLength(date.year, date.month)) {
    return null;
  }
  return date;
}

/// 日历日序按 UTC 计算，不受夏令时影响。
int? calendarOrdinal(Object? value, {bool flexible = false}) {
  if (value is! String) return null;
  final date = calendarDate(value.trim(), flexible: flexible);
  if (date == null || date.year < 0 || date.year > 9999) return null;
  return DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
