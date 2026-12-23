import '../agent/domain_models.dart';
import '../agent/habit_progress.dart';
import '../core_logic/todo/todo.dart' show todoUndoMs;
import '../data_center/data_center_models.dart';
import '../today/today_items.dart';
import 'widget_projection.dart';
import 'widget_projection_compute.dart' show WidgetSourceSnapshot;

/// The native collection has a bounded payload; counts always use full sources.
const int kWidgetDashboardMaxRows = 50;

/// 按创建顺序计算一次，供完整看板与限行的小组件共享。
List<HabitRowProjection> widgetHabitRows(
  WidgetSourceSnapshot source,
  String dateKey,
) {
  if (!_readable(source.habitsState) || source.habits.isEmpty) return const [];
  final progress = HabitProgress(source.checkins, dateKey);
  return [
    for (final habit in source.habits)
      HabitRowProjection(
        id: habit.id,
        name: habit.name,
        doneToday: progress.todayFor(habit.id) != null,
        streak: progress.streak(habit),
      ),
  ];
}

/// Builds the additive dashboard schema from original records, never the old
/// five-row projections. Field selection is explicit; notes and secrets stay out.
Map<String, Object?> computeWidgetDashboard({
  required WidgetSourceSnapshot source,
  required String dateKey,
  required int nowMs,
  List<HabitRowProjection>? habits,
  String grouping = 'module',
  bool groupingReadFailed = false,
  String? expiredUndoFeedbackId,
}) {
  final habitFailed = !_readable(source.habitsState);
  final habitRows = <Map<String, Object?>>[
    if (!habitFailed)
      for (final row in habits ?? widgetHabitRows(source, dateKey))
        row.toMap()..['name'] = deriveProjectionTitle(row.name, ''),
  ];
  var todayExpense = 0;
  var monthExpense = 0;
  if (!source.ledgerReadFailed) {
    for (final record in source.ledgerMonth) {
      if (record.direction != LedgerDirection.out ||
          !record.dateKey.startsWith(source.monthKey)) {
        continue;
      }
      monthExpense += record.amountCents;
      if (record.dateKey == dateKey) todayExpense += record.amountCents;
    }
  }
  return <String, Object?>{
    'grouping': grouping == 'date' ? 'date' : 'module',
    'groupingStatus': groupingReadFailed ? 'readError' : 'ok',
    'schedule': <String, Object?>{
      for (final range in ScheduleRange.values)
        range.name: _schedule(
          source,
          dateKey,
          nowMs,
          range,
          expiredUndoFeedbackId,
        ),
    },
    'habits': <String, Object?>{
      'status': habitFailed
          ? 'readError'
          : (habitRows.isEmpty ? 'empty' : 'ok'),
      'total': habitRows.length,
      'dateKey': dateKey,
      'rows': habitRows,
    },
    'ledger': <String, Object?>{
      'status': source.ledgerReadFailed
          ? 'readError'
          : (source.hasAnyLedgerEntry ? 'ok' : 'empty'),
      'todayExpenseFen': todayExpense,
      'monthExpenseFen': monthExpense,
      'dateKey': dateKey,
      'monthKey': source.monthKey,
    },
  };
}

Map<String, Object?> _schedule(
  WidgetSourceSnapshot source,
  String dateKey,
  int nowMs,
  ScheduleRange range,
  String? expiredUndoFeedbackId,
) {
  final relevant = <String, bool>{
    'todo': !_readable(source.todoState),
    if (range != ScheduleRange.undated) 'items': source.itemsReadFailed,
    if (range == ScheduleRange.today) 'habits': !_readable(source.habitsState),
  };
  final errors = [
    for (final entry in relevant.entries)
      if (entry.value) entry.key,
  ];
  final pending = <TodayItem>[
    if (relevant['todo'] == false)
      ...scheduleTodos(source.todoOpen, dateKey, range),
    if (relevant['items'] == false)
      ...scheduleExpiry(source.items, dateKey, source.expiryThreshold, range),
    if (relevant['habits'] == false)
      ...todayHabits(source.habits, source.checkins, dateKey),
  ];
  final completed = <String, int>{};
  final undo = <TodayItem>[];
  if (relevant['todo'] == false) {
    for (final record in source.todoDone) {
      final at = record.completedAt;
      if (at == null || at <= 0 || at > nowMs + todoUndoMs) continue;
      if (nowMs - at >= todoUndoMs && record.id != expiredUndoFeedbackId) {
        continue;
      }
      final rows = scheduleTodos(
        [record.copyWith(clearCompletedAt: true)],
        dateKey,
        range,
      );
      if (rows.isEmpty) continue;
      completed[record.id] = at;
      undo.addAll(rows);
    }
    undo.sort((a, b) {
      if (a.id == expiredUndoFeedbackId) return -1;
      if (b.id == expiredUndoFeedbackId) return 1;
      final byTime = completed[b.id]!.compareTo(completed[a.id]!);
      return byTime == 0 ? a.id.compareTo(b.id) : byTime;
    });
  }
  final dated = <TodayItem>[
    for (final group in groupScheduleByDate(pending)) ...group.items,
    ...pending.where((row) => row.module == DataCenterModule.habits),
  ];
  // Pick one identity set before presentation ordering so switching grouping
  // cannot hide a different set of records at the payload limit.
  final selected = [...undo, ...dated].take(kWidgetDashboardMaxRows).toList();
  final selectedUndo = selected
      .where(
        (row) =>
            completed.containsKey(row.id) &&
            row.module == DataCenterModule.todo,
      )
      .toList();
  final selectedPending = selected
      .where((row) => !selectedUndo.contains(row))
      .toList();
  final moduleRows = <TodayItem>[
    ...selectedUndo,
    for (final module in [
      DataCenterModule.todo,
      DataCenterModule.expiry,
      DataCenterModule.habits,
    ])
      ...selectedPending.where((row) => row.module == module),
  ];
  Map<String, Object?> rowMap(TodayItem row, bool byDate) {
    final module = switch (row.module) {
      DataCenterModule.expiry => 'items',
      _ => row.module.name,
    };
    final at = module == 'todo' ? completed[row.id] : null;
    return <String, Object?>{
      'module': module,
      'id': row.id,
      'title': deriveProjectionTitle(row.title, ''),
      'subtitle': at == null
          ? row.reason
          : nowMs >= at + todoUndoMs
          ? '已完成 · 撤销时间已过'
          : '已完成 · 可撤销',
      'date': row.date,
      'group': byDate
          ? (module == 'habits' ? '今日习惯' : row.date ?? '未定日期')
          : switch (module) {
              'todo' => '待办',
              'items' => '物品',
              _ => '习惯',
            },
      'action': switch (module) {
        'todo' => at == null ? 'todo.complete' : 'todo.uncomplete',
        'habits' => 'habit.checkin',
        _ => '',
      },
      'completedAt': at,
      'undoExpiresAt': at == null ? null : at + todoUndoMs,
      'writeError': null,
    };
  }

  return <String, Object?>{
    'status': errors.length == relevant.length
        ? 'readError'
        : errors.isNotEmpty
        ? 'partial'
        : selected.isEmpty
        ? 'empty'
        : 'ok',
    'total': pending.length,
    'errors': errors,
    'dateRows': [for (final row in selected) rowMap(row, true)],
    'moduleRows': [for (final row in moduleRows) rowMap(row, false)],
  };
}

bool _readable(String state) => state == 'ok' || state == 'empty';
