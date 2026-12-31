import 'dart:math' show max, min;

/// 重叠达到较长时段的九成时只计一次。手工记录始终保留，
/// 其次采用已保存的设备记录。同等优先级按时长、稳定编号选取。
typedef SleepSpan = ({
  String id,
  String date,
  String wake,
  int minutes,
  bool device,
});

/// 返回被合并的设备记录编号及其对应的主记录，不改动原始数据。
Map<String, T> sleepOverlaps<T extends Object>(
  Iterable<T> records,
  SleepSpan Function(T) describe, {
  Set<String> newIds = const {},
}) {
  final rows = [for (final row in records) (row, describe(row))];
  int priority(SleepSpan s) => !s.device
      ? 0
      : newIds.contains(s.id)
      ? 2
      : 1;
  rows.sort((a, b) {
    final order = priority(a.$2).compareTo(priority(b.$2));
    if (order != 0) return order;
    final duration = b.$2.minutes.compareTo(a.$2.minutes);
    return duration != 0 ? duration : a.$2.id.compareTo(b.$2.id);
  });

  final overlaps = <String, T>{};
  final byDay = <int, List<(T, int, int)>>{};
  for (final (record, span) in rows) {
    // 按起床日的本地分钟数计算。最长睡眠为 16 小时，只需查看相邻日期。
    final wake = DateTime.tryParse('${span.date}T${span.wake}:00Z');
    if (wake == null) continue;
    final end = wake.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    final day = end ~/ Duration.minutesPerDay;
    if (span.device) {
      for (var d = day - 1; d <= day + 1; d++) {
        final saved = byDay[d];
        if (saved == null) continue;
        for (final (main, otherEnd, length) in saved) {
          final shared =
              min(end, otherEnd) - max(end - span.minutes, otherEnd - length);
          if (shared * 10 >= 9 * max(span.minutes, length)) {
            overlaps[span.id] = main;
            break;
          }
        }
        if (overlaps.containsKey(span.id)) break;
      }
    }
    if (!overlaps.containsKey(span.id)) {
      (byDay[day] ??= []).add((record, end, span.minutes));
    }
  }
  return overlaps;
}
