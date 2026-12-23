import '../core_logic/habit/habit.dart';
import '../storage/envelope.dart' show CheckIn, Habit;

/// 同一批打卡记录的索引。今天的记录按原始日期键匹配，连续天数按日历日算。
class HabitProgress {
  /// 每个日期只解析一次，索引随本次读取的记录一起释放。
  HabitProgress(Iterable<CheckIn> checkins, String today)
    : _today = habitDayOrdinal(today) {
    final ordinals = <String, int?>{};
    for (final c in checkins) {
      if (c.dateKey == today) _checked[c.habitId] ??= c;
      final day = ordinals.putIfAbsent(
        c.dateKey,
        () => habitDayOrdinal(c.dateKey),
      );
      if (day != null) (_days[c.habitId] ??= <int>{}).add(day);
    }
  }

  final int? _today;
  final _days = <String, Set<int>>{};
  final _checked = <String, CheckIn>{};

  /// 当天有记录的不同习惯数。
  int get checkedCount => _checked.length;

  /// 今日打卡，包含喝水量和运动量等可选信息。
  CheckIn? todayFor(String id) => _checked[id];

  /// 截至今天的连续天数。
  int streak(Habit habit) {
    final days = _days[habit.id];
    if (days == null || habit.id.isEmpty) return 0;
    return habitStreakFromDays(
      days,
      habitDayOrdinal(habit.createdAtLocalDay),
      _today,
    );
  }
}

/// 习惯列表和日程行使用相同的当日打卡量。
String habitAmountLabel(Habit habit, CheckIn? checkin) {
  if (checkin == null) return '';
  if (habit.kind == 'water' && checkin.amount != null) {
    final cups = (checkin.amount! / 250).toStringAsFixed(1);
    return ' · ${checkin.amount} 毫升（$cups 杯）';
  }
  if (habit.kind == 'exercise' &&
      (checkin.amount != null || checkin.count != null)) {
    return ' · ${checkin.count ?? 0} 次 · ${checkin.amount ?? 0} 分钟';
  }
  return '';
}
