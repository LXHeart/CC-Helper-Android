// ============================================================================
// agent/weekly_summary_collector.dart —— 周摘要采集器（P1-2 摘要层）
// ----------------------------------------------------------------------------
// 本地聚合，不调 LLM、零网络请求：从 [ToolServices] 现算本周四类事实——
// 新增待办 / 完成待办 / 消费 / 打卡。某个域读不出来时，该域记为 null，
// 摘要行如实标「读取失败」，其余域照常（与简报 F9.5 口径一致，不伪装为 0）。
// ============================================================================

import '../memory/weekly_summary.dart';
import 'data_repositories.dart';
import 'domain_models.dart';

/// 从各域现算一周统计（纯本地聚合）。
class WeeklySummaryCollector {
  /// 构造采集器（可注入时钟，便于测试）。
  WeeklySummaryCollector({DateTime Function()? now})
    : now = now ?? DateTime.now;

  /// 采集时刻的时钟。
  final DateTime Function() now;

  /// 采集 [weekStart]（周一，`YYYY-MM-DD`）那一周的统计。
  Future<WeeklyStats> collect({
    required ToolServices services,
    required String weekStart,
  }) async {
    final parts = weekStart.split('-');
    final start = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    // 切换夏令时的一周未必有 168 小时，按本地日历取下周一零点。
    final weekEndMs = DateTime(
      start.year,
      start.month,
      start.day + 7,
    ).millisecondsSinceEpoch;
    final startMs = start.millisecondsSinceEpoch;
    final weekDays = <String>{
      for (var i = 0; i < 7; i++) addDaysKey(weekStart, i),
    };

    int? todosAdded;
    int? todosCompleted;
    try {
      final open = await services.todo.list(scope: 'open');
      final done = await services.todo.list(scope: 'done');
      todosAdded =
          open
              .where((item) => _inWeek(item.createdAt, startMs, weekEndMs))
              .length +
          done
              .where((item) => _inWeek(item.createdAt, startMs, weekEndMs))
              .length;
      todosCompleted = done
          .where(
            (item) =>
                item.completedAt != null &&
                _inWeek(item.completedAt!, startMs, weekEndMs),
          )
          .length;
    } on Object {
      todosAdded = null;
      todosCompleted = null;
    }

    int? expenseFen;
    int? incomeFen;
    int? ledgerCount;
    try {
      var expense = 0;
      var income = 0;
      var count = 0;
      final slice = await services.ledger.selectDates(dates: weekDays);
      for (final entry in slice.entries) {
        count++;
        if (entry.direction == LedgerDirection.out) {
          expense += entry.amountCents;
        } else {
          income += entry.amountCents;
        }
      }
      expenseFen = expense;
      incomeFen = income;
      ledgerCount = count;
    } on Object {
      expenseFen = null;
      incomeFen = null;
      ledgerCount = null;
    }

    final habitsCommands = services.habitsCommands;
    if (habitsCommands == null) {
      return WeeklyStats(
        weekStart: weekStart,
        todosAdded: todosAdded,
        todosCompleted: todosCompleted,
        expenseFen: expenseFen,
        incomeFen: incomeFen,
        ledgerCount: ledgerCount,
        habitsAvailable: false,
      );
    }
    int? habitCheckIns;
    try {
      final read = await habitsCommands.store.loadState();
      if (read.state != 'ok' && read.state != 'empty') {
        habitCheckIns = null;
      } else {
        habitCheckIns = read.checkins
            .where((checkin) => weekDays.contains(checkin.dateKey))
            .length;
      }
    } on Object {
      habitCheckIns = null;
    }
    return WeeklyStats(
      weekStart: weekStart,
      todosAdded: todosAdded,
      todosCompleted: todosCompleted,
      expenseFen: expenseFen,
      incomeFen: incomeFen,
      ledgerCount: ledgerCount,
      habitCheckIns: habitCheckIns,
    );
  }

  bool _inWeek(int timestamp, int startMs, int weekEndMs) =>
      timestamp >= startMs && timestamp < weekEndMs;
}
