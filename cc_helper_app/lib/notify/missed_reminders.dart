// ============================================================================
// notify/missed_reminders.dart —— 未送达提醒中心（批 P0-3 · 提醒必达）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（提醒必达：失败兜底）+ docs/android/architecture/
// batch9-engineering-design.md §3.4/§3.5（恢复对账的 `skipped` /
// `consumed + publishFailed` 账态是「再也补不上」的终局）。
//
//
// · **派生视图，不另起提醒存储**：未送达 = todo 信封账态的派生——
// `skipped`（已过所属模式有效窗，恢复对账不再补投）或
// `consumed + publishFailed`（认领后没发出去，补投也未成功）；
// 标题 / 截止以**当前库现值**为准，不存文案副本；
// · **只收最近 7 天**：更早的按「已是旧账」不再置顶（避免陈年 skipped
// 永远占着中心）；
// · **已读确认按周期**：确认键 = `todoId|deadlineRevision`，改期 /
// 重排产生新 revision → 重新出现（不把新一轮提醒误认领）；
// · 已完成 / 已删除 / 未配置提醒的任务永不出现；
// · 本文件**纯 Dart、零 Flutter 依赖**（可双跑测试；UI 层只消费
// [missedTodoReminders] 的结果）。
// ============================================================================

import '../core_logic/todo/todo.dart';

/// 未送达提醒**只收最近 N 天**（默认 7 天；更早的按「已是旧账」不再置顶）。
const int kMissedReminderWindowDays = 7;

/// 未送达原因。
enum MissedReason {
  /// 发布认领后没发出去（`consumed + publishFailed`），补投也未成功。
  publishFailed,

  /// 已过所属模式有效窗，恢复对账按窗判 `skipped`（再也补不上）。
  outOfWindow;

  /// 原因文案（中性事实，不承诺补发）。
  String get label => switch (this) {
    MissedReason.publishFailed => '当时没发出去',
    MissedReason.outOfWindow => '已过提醒有效期',
  };
}

/// 一条未送达提醒（**纯派生**；标题 / 截止取任务现值，不落库）。
class MissedReminder {
  /// 构造一条未送达提醒。
  const MissedReminder({
    required this.todoId,
    required this.title,
    required this.reason,
    required this.missedAtEpochMs,
    required this.revision,
    this.dueLabel,
    this.isScheduled = false,
  });

  /// 是否来自定时任务中心。
  final bool isScheduled;

  /// 列表中显示的来源。
  String get source => isScheduled ? '定时任务' : '待办';

  /// 对应来源的记录 id。
  final String todoId;

  /// 标题（取任务现值）。
  final String title;

  /// 未送达原因。
  final MissedReason reason;

  /// 错过时刻（毫秒；账的 `plannedAtEpoch`，缺失时用截止时刻）。
  final int missedAtEpochMs;

  /// 截止 revision（确认键的一部分）。
  final int revision;

  /// 截止展示（`YYYY-MM-DD` / `YYYY-MM-DD HH:mm`，缺失为 null）。
  final String? dueLabel;

  /// 已读确认键（`todoId|revision`；新一轮提醒 revision 变了 → 重新出现）。
  String get ackKey =>
      isScheduled ? 'scheduled:$todoId|$revision' : '$todoId|$revision';
}

/// 派生未送达提醒（**纯函数**；不吃 IO）。
///
/// [tasks] = TodoStore 任务原 map 列表；[nowMs] = 受控时钟（毫秒）；
/// [windowDays] = 只收最近 N 天内错过的。
List<MissedReminder> missedTodoReminders(
  List<Map<String, dynamic>> tasks,
  int nowMs, {
  int windowDays = kMissedReminderWindowDays,
}) {
  final windowMs = windowDays * 24 * 60 * 60 * 1000;
  final out = <MissedReminder>[];
  for (final task in tasks) {
    final id = task['id'];
    if (id is! String || id.isEmpty) continue;
    // 已完成 → 不再是「未送达」（U16 完成即终局）。
    if (task['done'] == true) continue;
    // 未配置提醒 → 永不进入（AD-029②；与恢复对账同口径）。
    if (task['reminder'] == null) continue;
    final ledger = todoNormalizeLedger(task['ledger']);
    if (ledger == null) continue;
    final state = ledger['state'] as String?;
    final MissedReason? reason;
    if (state == 'skipped') {
      reason = MissedReason.outOfWindow;
    } else if (state == 'consumed' &&
        ledger['publishState'] == 'publishFailed') {
      reason = MissedReason.publishFailed;
    } else {
      continue;
    }
    final missedAt = _missedAtEpochMs(task, ledger);
    // 没有可锚定的错过时刻 → 不收（不猜时间；与「读不出来就说读不出来」同口径）。
    if (missedAt == null) continue;
    // 未来的计划点 → 不是「错过」。
    if (missedAt > nowMs) continue;
    // 超出窗口 → 已是旧账，不再置顶。
    if (nowMs - missedAt > windowMs) continue;
    final title = task['title'];
    out.add(
      MissedReminder(
        todoId: id,
        title: title is String && title.isNotEmpty ? title : '未命名待办',
        reason: reason,
        missedAtEpochMs: missedAt,
        revision: todoNormalizeDeadlineRevision(task['deadlineRevision']),
        dueLabel: _dueLabelOf(task),
      ),
    );
  }
  // 最近错过的在前；同分按 id 稳定排序。
  out.sort((a, b) {
    final byTime = b.missedAtEpochMs.compareTo(a.missedAtEpochMs);
    return byTime != 0 ? byTime : a.todoId.compareTo(b.todoId);
  });
  return out;
}

/// 错过时刻：优先账的 `plannedAtEpoch`，缺失时用截止时刻。
int? _missedAtEpochMs(Map<String, dynamic> task, Map<String, dynamic> ledger) {
  final planned = ledger['plannedAtEpoch'];
  if (planned is num && planned.isFinite) return planned.toInt();
  return _dueEpochMs(task);
}

/// 截止时刻（毫秒；`dueISO` + `dueTime`，无 `dueTime` 按当日 23:59 计）。
int? _dueEpochMs(Map<String, dynamic> task) {
  final due = task['dueISO'];
  if (due is! String) return null;
  final parts = due.split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  var hour = 23;
  var minute = 59;
  final time = task['dueTime'];
  if (time is String) {
    final timeParts = time.split(':');
    if (timeParts.length == 2) {
      final h = int.tryParse(timeParts[0]);
      final m = int.tryParse(timeParts[1]);
      if (h != null && m != null) {
        hour = h;
        minute = m;
      }
    }
  }
  try {
    return DateTime(year, month, day, hour, minute).millisecondsSinceEpoch;
  } on Object {
    return null;
  }
}

/// 截止展示（`YYYY-MM-DD` / `YYYY-MM-DD HH:mm`；非法 → null）。
String? _dueLabelOf(Map<String, dynamic> task) {
  final due = task['dueISO'];
  if (due is! String || due.isEmpty) return null;
  final time = task['dueTime'];
  if (time is String && time.isNotEmpty) return '$due $time';
  return due;
}
