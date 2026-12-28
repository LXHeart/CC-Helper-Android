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
  if (repeat == null || repeat == 'none' || !kScheduleRepeats.contains(repeat)) {
    return out;
  }
  var cursor = firstDate;
  for (var i = 0; i < 370; i++) {
    cursor = _stepRepeat(cursor, repeat);
    if (cursor.compareTo(to) > 0) return out;
    out.add(formatIsoDate(cursor));
  }
  return out;
}

/// 一日的分钟数。
const int kScheduleDayMinutes = 24 * 60;

/// 日程在某一天的占用块（左闭右开；分钟数相对当日 00:00）。
class ScheduleDayBlock {
  /// 构造占用块。
  const ScheduleDayBlock(this.start, this.end);

  /// 起点（含）。
  final int start;

  /// 终点（不含）。
  final int end;

  /// 本块分钟数。
  int get minutes => end - start;
}

/// `HH:mm` → 当日分钟数（相对 00:00）；非法 → null（不猜）。
int? scheduleMinuteOfDay(String? hhmm) {
  final text = hhmm?.trim() ?? '';
  final parts = text.split(':');
  if (parts.length != 2) return null;
  if (parts[0].length != 2 || parts[1].length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

/// 日程整段时长（分钟；null = 字段非法，0 = 算不出时长）。
///
/// 口径与原型 `scheduleDurationMinutes` 对齐，另有两条跨午夜修正：
/// · **全天**（无开始时刻）→ 日期跨度每天整天（两日 = 2880）；
/// · **有结束时刻** → 日期跨度 + `endTime − startTime`（同日倒置 → ≤ 0，
///   由读侧判非法）；
/// · **重复场次跨午夜**（`endTime < startTime`）→ 当日到 24:00 加次日到
///   结束时刻（原型未含此条，D3 表要求次日早晨不被漏掉）；
/// · **只有开始时刻** → `estimatedMinutes`（未填 → 0）。
/// · **重复事件忽略 `endDate`**（不作系列终点，也不参与当日块长度）。
int? scheduleDurationMinutesOf({
  required String startDate,
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
  int? estimatedMinutes,
}) {
  final startDay = parseIsoDate(startDate);
  if (startDay == null) return null;
  final repeating = repeat != null && repeat.isNotEmpty && repeat != 'none';
  var spanDays = 0;
  if (!repeating) {
    final endText = endDate?.trim() ?? '';
    if (endText.isNotEmpty) {
      final endDay = parseIsoDate(endText);
      if (endDay == null || endDay.isBefore(startDay)) return null;
      spanDays = endDay.difference(startDay).inDays;
    }
  }
  final startText = startTime?.trim() ?? '';
  if (startText.isEmpty) return (spanDays + 1) * kScheduleDayMinutes;
  final start = scheduleMinuteOfDay(startText);
  if (start == null) return null;
  final endText = endTime?.trim() ?? '';
  if (endText.isEmpty) {
    if (estimatedMinutes == null || estimatedMinutes <= 0) return 0;
    return estimatedMinutes;
  }
  final end = scheduleMinuteOfDay(endText);
  if (end == null) return null;
  if (repeating && end < start) {
    return kScheduleDayMinutes - start + end;
  }
  return spanDays * kScheduleDayMinutes + end - start;
}

/// 日程在 [dateKey] 当天的占用块（按自然日裁切；空表 = 当天没有占用）。
///
/// ⚠️ 这是「当日占用」的**唯一**纯口径（今天页时间轴与晨间 / 晚间复盘共用）：
///   先按整段时长回看可能跨入当日的场次（`ceil(时长 / 1440)` 天），逐场裁到
///   `[0, 1440)`，重叠 / 相接的块合并；`[start, end)` 左闭右开 → 到次日
///   00:00 结束的场次在次日占用为零，00:00 的新项目可与它相接。
List<ScheduleDayBlock> scheduleDayBlocksOf({
  required String startDate,
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
  int? estimatedMinutes,
  required String dateKey,
}) {
  final day = parseIsoDate(dateKey);
  final startDay = parseIsoDate(startDate);
  if (day == null || startDay == null) return const <ScheduleDayBlock>[];
  final duration = scheduleDurationMinutesOf(
    startDate: startDate,
    startTime: startTime,
    endDate: endDate,
    endTime: endTime,
    repeat: repeat,
    estimatedMinutes: estimatedMinutes,
  );
  if (duration == null || duration <= 0) return const <ScheduleDayBlock>[];
  final startText = startTime?.trim() ?? '';
  final start = startText.isEmpty ? 0 : scheduleMinuteOfDay(startText);
  if (start == null) return const <ScheduleDayBlock>[];
  final earliest = addDays(
    day,
    -((duration + kScheduleDayMinutes - 1) ~/ kScheduleDayMinutes),
  );
  final occurrences = _occurrencesBetween(
    startDay,
    earliest,
    day,
    repeat: repeat,
  );
  final out = <ScheduleDayBlock>[];
  for (final occurrence in occurrences) {
    final offset = occurrence.difference(day).inDays * kScheduleDayMinutes;
    final from = start + offset < 0 ? 0 : start + offset;
    final end = start + offset + duration;
    final to = end > kScheduleDayMinutes ? kScheduleDayMinutes : end;
    if (from >= to) continue;
    if (out.isNotEmpty && from <= out.last.end) {
      final last = out.removeLast();
      out.add(ScheduleDayBlock(last.start, to > last.end ? to : last.end));
    } else {
      out.add(ScheduleDayBlock(from, to));
    }
  }
  return out;
}

/// 闭区间内的开始日包含无时长日程，另补上从区间前跨入的场次。
bool scheduleInDateRange(ScheduleEvent event, String from, String to) {
  final next = scheduleNextOccurrence(event, from);
  if (next != null && next.compareTo(to) <= 0) return true;
  return event.startDate.compareTo(from) < 0 &&
      scheduleOccursOnDate(
        startDate: event.startDate,
        startTime: event.startTime,
        endDate: event.endDate,
        endTime: event.endTime,
        repeat: event.repeat,
        estimatedMinutes: event.estimatedMinutes,
        dateKey: from,
      );
}

/// 当天有实际占用（含前一场跨入的一段）。
bool scheduleOccursOnDate({
  required String startDate,
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
  int? estimatedMinutes,
  required String dateKey,
}) => scheduleDayBlocksOf(
  startDate: startDate,
  startTime: startTime,
  endDate: endDate,
  endTime: endTime,
  repeat: repeat,
  estimatedMinutes: estimatedMinutes,
  dateKey: dateKey,
).isNotEmpty;

/// `[from, to]` 内的发生日（重复按步长推进；非重复只认开始日）。
List<DateTime> _occurrencesBetween(
  DateTime start,
  DateTime from,
  DateTime to, {
  String? repeat,
}) {
  final text = repeat?.trim() ?? '';
  if (text == 'none' || !kScheduleRepeats.contains(text)) {
    final outside = start.isBefore(from) || start.isAfter(to);
    return outside ? const <DateTime>[] : <DateTime>[start];
  }
  var cursor = start;
  var skipped = 0;
  if ((text == 'daily' || text == 'weekly') &&
      start.isBefore(from) &&
      start.year >= 2012) {
    // 以日历日计算间隔，夏令时切换日并非固定 24 小时。
    final gap = DateTime.utc(
      from.year,
      from.month,
      from.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final step = text == 'daily' ? 1 : 7;
    skipped = ((gap + step - 1) ~/ step).clamp(0, 4000);
    cursor = addDays(start, skipped * step);
  }
  for (var guard = skipped; guard < 4000 && cursor.isBefore(from); guard++) {
    cursor = _stepRepeat(cursor, text);
  }
  final out = <DateTime>[];
  for (var guard = 0; guard < 400 && !cursor.isAfter(to); guard++) {
    out.add(cursor);
    cursor = _stepRepeat(cursor, text);
  }
  return out;
}

/// 按重复规则推进一步（只接受四档已知规则；调用方先判集内）。
DateTime _stepRepeat(DateTime cursor, String repeat) {
  switch (repeat) {
    case 'daily':
      return addDays(cursor, 1);
    case 'weekly':
      return addDays(cursor, 7);
    case 'monthly':
      return addMonths(cursor, 1);
    case 'yearly':
      return addYears(cursor, 1);
    default:
      return cursor;
  }
}

/// 新建未显式指定提醒时的默认配置：**开始时刻准点提醒**（`atDeadline`）。
///
/// 日程的语义是「到点参加」，默认提醒点就是开始时刻本身；用户可在创建 /
/// 编辑时改成提前档 / 自定义 / 关闭。声音与提醒方式都写明，不留全局默认。
const Map<String, dynamic> kScheduleDefaultReminder = <String, dynamic>{
  'mode': 'atDeadline',
  'sound': 'silent',
  'channel': 'notification',
};
