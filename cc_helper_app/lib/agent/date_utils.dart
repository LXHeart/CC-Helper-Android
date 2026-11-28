// ============================================================================
// agent/date_utils.dart —— 设备本地日期口径（纯 Dart）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §2.1（相对日期按**设备本地日**客户端解析，OV-5）
//       + docs/requirements/expiry/prd.md §7.1（三组日期 → effectiveExpiryDate 取 min）
//
// 【纪律】
//   · 一切日期以**设备本地日**为准（`YYYY-MM-DD`），不做时区换算；
//   · 月/年加法按「**同日优先、日溢出则截到当月最后一天**」处理
//     （2026-01-31 + 1 月 = 2026-02-28）；
//   · 纯 Dart、零 Flutter 依赖。
// ============================================================================

/// 设备本地今天（`YYYY-MM-DD`）。
String todayIso([DateTime? now]) {
  final time = now ?? DateTime.now();
  final month = time.month.toString().padLeft(2, '0');
  final day = time.day.toString().padLeft(2, '0');
  return '${time.year}-$month-$day';
}

/// 解析 `YYYY-MM-DD`；非法返回 null。
DateTime? parseIsoDate(String? value) {
  if (value == null) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  final parts = text.split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12) return null;
  if (day < 1 || day > daysInMonth(year, month)) return null;
  return DateTime(year, month, day);
}

/// 某年某月的天数。
int daysInMonth(int year, int month) {
  switch (month) {
    case 1:
    case 3:
    case 5:
    case 7:
    case 8:
    case 10:
    case 12:
      return 31;
    case 4:
    case 6:
    case 9:
    case 11:
      return 30;
    default:
      return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28;
  }
}

/// 格式化 `YYYY-MM-DD`。
String formatIsoDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

/// 加天数。
DateTime addDays(DateTime base, int days) =>
    DateTime(base.year, base.month, base.day + days);

/// 加月份（日溢出截到当月最后一天）。
DateTime addMonths(DateTime base, int months) {
  final total = base.month - 1 + months;
  final year = base.year + (total ~/ 12);
  final month = total % 12 + 1;
  final day = base.day <= daysInMonth(year, month)
      ? base.day
      : daysInMonth(year, month);
  return DateTime(year, month, day);
}

/// 加年限（2 月 29 日落到平年截到 2 月 28 日）。
DateTime addYears(DateTime base, int years) => addMonths(base, years * 12);

/// 按期限单位加期限（`y` 年 / `m` 月 / `d` 天）。
DateTime addShelfLife(DateTime base, int value, String unit) {
  switch (unit) {
    case 'y':
      return addYears(base, value);
    case 'm':
      return addMonths(base, value);
    default:
      return addDays(base, value);
  }
}

/// 自然日间隔（`to − from`，按本地日历日计）。
int daysBetween(DateTime from, DateTime to) {
  final a = DateTime(from.year, from.month, from.day);
  final b = DateTime(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// 剩余天数（`target − today`）。
int remainingDays(String targetIso, DateTime today) {
  final target = parseIsoDate(targetIso);
  if (target == null) return 0;
  return daysBetween(today, target);
}

/// 期限单位的中文标签。
String shelfUnitLabel(String unit) {
  switch (unit) {
    case 'y':
      return '年';
    case 'm':
      return '个月';
    default:
      return '天';
  }
}
