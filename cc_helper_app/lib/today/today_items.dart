import '../agent/date_utils.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../data_center/data_center_models.dart';
import '../storage/envelope.dart';

/// A projection of an existing record. Today never owns a second copy.
class TodayItem {
  /// Creates a source-linked action row.
  const TodayItem({
    required this.module,
    required this.id,
    required this.title,
    required this.reason,
  });

  /// Authoritative source module.
  final DataCenterModule module;

  /// Authoritative record identity.
  final String id;

  /// Record title.
  final String title;

  /// Why the record appears today, including its source date.
  final String reason;
}

/// Unfinished tasks due today or earlier, using the existing local date rule.
List<TodayItem> todayTodos(List<TodoRecord> records, String dateKey) {
  final pending =
      records.where((record) {
        final due = record.dueDate;
        return record.completedAt == null &&
            due != null &&
            parseIsoDate(due) != null &&
            due.compareTo(dateKey) <= 0;
      }).toList()..sort((a, b) {
        final byDate = a.dueDate!.compareTo(b.dueDate!);
        if (byDate != 0) return byDate;
        final byTime = (a.dueTime ?? '24:00').compareTo(b.dueTime ?? '24:00');
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
  return <TodayItem>[
    for (final record in pending)
      TodayItem(
        module: DataCenterModule.todo,
        id: record.id,
        title: record.title,
        reason:
            '待办 · ${record.dueDate == dateKey ? '今天到期' : '已逾期'}'
            ' · ${record.dueDate}${record.dueTime == null ? '' : ' ${record.dueTime}'}',
      ),
  ];
}

/// Expired/expiring items, using the same threshold and earliest date as tools.
List<TodayItem> todayExpiry(
  List<ExpiryRecord> records,
  String dateKey,
  int threshold,
) {
  final today = parseIsoDate(dateKey)!;
  final attention =
      records.where((record) {
        if (record.handledAt != null) return false;
        final status = statusOf(record, today, threshold);
        return status == ExpiryStatus.expired ||
            status == ExpiryStatus.expiring;
      }).toList()..sort((a, b) {
        final byDate = effectiveExpiryDate(a)!
            .compareTo(effectiveExpiryDate(b)!);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
  return <TodayItem>[
    for (final record in attention)
      TodayItem(
        module: DataCenterModule.expiry,
        id: record.id,
        title: record.name,
        reason:
            '物品 · ${remainingDaysLabel(remainingDaysOf(record, today))}'
            ' · 到期 ${effectiveExpiryDate(record)}'
            '（${switch (expirySource(record)) {
              'shelf' => '生产日期推算',
              'open' => '开封日期推算',
              _ => '填写的到期日',
            }}）',
      ),
  ];
}

/// Existing daily habits that have not been checked in on this local date.
List<TodayItem> todayHabits(
  List<Habit> habits,
  List<CheckIn> checkins,
  String dateKey,
) {
  final checked = checkins
      .where((item) => item.dateKey == dateKey)
      .map((item) => item.habitId)
      .toSet();
  return <TodayItem>[
    for (final habit in habits)
      if (!checked.contains(habit.id) &&
          habit.createdAtLocalDay.compareTo(dateKey) <= 0)
        TodayItem(
          module: DataCenterModule.habits,
          id: habit.id,
          title: habit.name,
          reason: '习惯 · 今天尚未打卡 · $dateKey',
        ),
  ];
}
