// ============================================================================
// notify/reminder_alarm_policy.dart —— 系统闹钟的**可用性判定**（纯函数）
// ----------------------------------------------------------------------------
// 背景：Android 的 `ACTION_SET_ALARM` 只有「几点几分 + 可选星期几」，没有年月日。
//       对「三天后 15:00」这类远期提醒，系统时钟会设成最近一次 15:00，不是用户
//       要的那一天；也没有公开接口取消或修改已经建好的闹钟。
// 规则：只允许「今天或明天，且还没过去」的提醒点选系统闹钟；更远的一律用通知栏。
//       这个文件只做判定，不碰平台通道、不写库。
// ============================================================================

/// 待办只有日期、没有时刻时，系统闹钟默认用的时刻。
const int kAlarmDefaultHour = 9;

/// 提醒目标时刻（表单草稿口径；只用于判断能否设系统闹钟）。
///
/// - [dueDate] / [dueTime]：待办截止日期与时刻，或日程开始日期与时刻；
/// - 没给时刻 → 按 [kAlarmDefaultHour] 点算，表单里会明示；
/// - `offset` 按提前档回退，`1d` / `7d` 按日历日回退；
/// - `custom` 用自定义日期时刻；
/// - `off` 或信息不全 → null。
DateTime? reminderTargetDateTime({
  required String? dueDate,
  required String? dueTime,
  required Map<String, dynamic>? reminder,
}) {
  if (reminder == null) return null;
  final mode = reminder['mode'];
  if (mode == 'off') return null;
  if (mode == 'custom') {
    final customAt = reminder['customAt'];
    if (customAt is! Map) return null;
    final dateKey = customAt['dateKey']?.toString();
    final time = customAt['time']?.toString();
    if (dateKey == null || dateKey.isEmpty) return null;
    if (time == null || time.isEmpty) return null;
    return _parseDateTime(dateKey, time);
  }
  if (dueDate == null || dueDate.isEmpty) return null;
  final date = DateTime.tryParse(dueDate);
  if (date == null) return null;
  final hasTime = dueTime != null && dueTime.isNotEmpty;
  // 只有日期、没有时刻：系统闹钟固定设 09:00，不再按提前量回退。
  // 通知栏提醒仍按各自的截止 / 开始口径计算，两者互不影响。
  if (!hasTime) {
    return DateTime(date.year, date.month, date.day, kAlarmDefaultHour, 0);
  }
  final target = _parseDateTime(dueDate, dueTime);
  if (target == null) return null;
  switch (mode) {
    case 'atDeadline':
      return target;
    case 'offset':
      switch (reminder['offset']) {
        case '10m':
          return target.subtract(const Duration(minutes: 10));
        case '1h':
          return target.subtract(const Duration(hours: 1));
        case '1d':
        case '7d':
          final days = reminder['offset'] == '1d' ? 1 : 7;
          // 日历日回退（与 planner 同口径；不受夏令时影响）。
          return DateTime(
            target.year,
            target.month,
            target.day - days,
            target.hour,
            target.minute,
          );
        default:
          return null;
      }
    default:
      return null;
  }
}

/// 解析 `YYYY-MM-DD` + `HH:MM` 为本地时刻；任何一段不合法 → null。
DateTime? _parseDateTime(String dateKey, String time) {
  final date = DateTime.tryParse(dateKey);
  if (date == null) return null;
  final parts = time.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

/// 这个提醒点能不能选「系统闹钟」：今天或明天，且还没过去。
bool systemAlarmEligible(DateTime? target, DateTime now) {
  if (target == null) return false;
  if (!target.isAfter(now)) return false;
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(target.year, target.month, target.day);
  final diff = targetDay.difference(today).inDays;
  return diff == 0 || diff == 1;
}

/// 系统闹钟不可用时的说明（放在选项旁边）。
String systemAlarmDisabledReason(DateTime? target, DateTime now) {
  if (target == null) return '先填截止日期和时刻，才能设系统闹钟。';
  if (!target.isAfter(now)) return '这个时间已经过去了，请改用通知栏提醒。';
  return '系统闹钟只能设今天或明天，远期请用通知栏提醒。';
}
