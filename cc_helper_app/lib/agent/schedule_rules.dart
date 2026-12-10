// ============================================================================
// agent/schedule_rules.dart —— 日程域纯规则（P1-1；零 Flutter 依赖）
// ----------------------------------------------------------------------------
// 重复发生展开 + 展示文案的**唯一**口径：
// · 重复**不另存多份**：库里只存一条带 `repeat` 的事件，发生只在读侧投影
// （今天页 / 查询 / 提醒取「下一场」）；
// · 提醒取「下一场」：`planScheduleReminder` 用本文件的下一场日期当截止日，
// 过期的场次不追发（与待办「过点不排」同纪律）；
// · 月 / 年重复遇小月（1 月 31 日 → 2 月无 31 日）按 `addMonths` 的
// 钳制口径（月底收敛），**不猜**一个不存在的日期。
// ============================================================================

import '../storage/envelope.dart';
import 'date_utils.dart';

/// 重复规则的可选值（五选一；与待办同闭集）。
const List<String> kScheduleRepeats = <String>[
  'none',
  'daily',
  'weekly',
  'monthly',
  'yearly',
];

/// 重复规则的中文标签。
String scheduleRepeatLabel(String? repeat) {
  switch (repeat) {
    case 'daily':
      return '每天';
    case 'weekly':
      return '每周';
    case 'monthly':
      return '每月';
    case 'yearly':
      return '每年';
    default:
      return '不重复';
  }
}

/// 是否全天事件（无开始时刻）。
bool scheduleIsAllDay(ScheduleEvent event) =>
    event.startTime == null || event.startTime!.isEmpty;

/// 事件在某发生日的展示时刻（`15:00–16:00` / `15:00` / `全天`）。
String scheduleDisplayTime(ScheduleEvent event) {
  if (scheduleIsAllDay(event)) return '全天';
  final start = event.startTime!;
  final end = event.endTime;
  if (end == null || end.isEmpty) return start;
  return '$start–$end';
}

/// 事件在某发生日的展示日期段（`2026-12-10` / `12-10–12-12` 跨天）。
String scheduleDisplayDates(ScheduleEvent event, String occurrenceDate) {
  final end = event.endDate;
  if (end == null || end.isEmpty || end == occurrenceDate) {
    return occurrenceDate;
  }
  return '$occurrenceDate–$end';
}

/// 下一场发生日期（`YYYY-MM-DD`；`fromDate` 当天含在内）。
///
/// · 不重复 → 开始日 ≥ fromDate 才返回，否则 null（已过期的单场不追发）；
/// · 重复 → 从开始日按步长推进到 ≥ fromDate 的第一场；
/// · 开始日非法 → null（不猜）。
String? scheduleNextOccurrence(ScheduleEvent event, String fromDate) {
  final start = parseIsoDate(event.startDate);
  final from = parseIsoDate(fromDate);
  if (start == null || from == null) return null;
  final repeat = event.repeat;
  if (repeat == null || repeat == 'none') {
    return start.compareTo(from) >= 0 ? event.startDate : null;
  }
  if (start.compareTo(from) >= 0) return event.startDate;
  switch (repeat) {
    case 'daily':
      return formatIsoDate(from);
    case 'weekly':
      final diff = from.difference(start).inDays;
      final steps = (diff + 6) ~/ 7;
      return formatIsoDate(addDays(start, steps * 7));
    case 'monthly':
    case 'yearly':
      // ⚠️ 月 / 年步进最多 120 步（10 年）；超限 = 数据异常，不猜更远。
      var cursor = start;
      for (var i = 0; i < 120; i++) {
        cursor = repeat == 'monthly'
            ? addMonths(cursor, 1)
            : addYears(cursor, 1);
        if (cursor.compareTo(from) >= 0) return formatIsoDate(cursor);
      }
      return null;
    default:
      return null;
  }
}

/// 区间内的全部发生日期（含两端；上限定 370 场防失控展开）。
List<String> scheduleOccurrencesInRange(
  ScheduleEvent event,
  String fromDate,
  String toDate,
) {
  final from = parseIsoDate(fromDate);
  final to = parseIsoDate(toDate);
  if (from == null || to == null || from.compareTo(to) > 0) {
    return const <String>[];
  }
  final first = scheduleNextOccurrence(event, fromDate);
  if (first == null) return const <String>[];
  final firstDate = parseIsoDate(first)!;
  if (firstDate.compareTo(to) > 0) return const <String>[];
  final out = <String>[first];
  final repeat = event.repeat;
  if (repeat == null || repeat == 'none') return out;
  var cursor = firstDate;
  for (var i = 0; i < 370; i++) {
    switch (repeat) {
      case 'daily':
        cursor = addDays(cursor, 1);
      case 'weekly':
        cursor = addDays(cursor, 7);
      case 'monthly':
        cursor = addMonths(cursor, 1);
      case 'yearly':
        cursor = addYears(cursor, 1);
      default:
        return out;
    }
    if (cursor.compareTo(to) > 0) return out;
    out.add(formatIsoDate(cursor));
  }
  return out;
}

/// 新建未显式指定提醒时的默认配置：**开始时刻准点提醒**（`atDeadline`）。
///
/// ⚠️ 与待办默认（跟随全局提前量）不同：日程的语义是「到点参加」，默认
/// 提醒点就是开始时刻本身；用户可在创建 / 编辑时改成提前档 / 自定义 / 关闭。
const Map<String, dynamic> kScheduleDefaultReminder = <String, dynamic>{
  'mode': 'atDeadline',
};
