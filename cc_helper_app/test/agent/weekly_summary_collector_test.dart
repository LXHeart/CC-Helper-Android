// ============================================================================
// test/agent/weekly_summary_collector_test.dart —— P1-2 摘要层采集器
// ----------------------------------------------------------------------------
// 覆盖：本周新增 / 完成待办按创建与完成时刻归属、记账按业务日汇总（整数分）、
// 习惯打卡按打卡日汇总；上周数据不计入本周。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/weekly_summary_collector.dart';
import 'package:cc_helper_app/memory/weekly_summary.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

class _WeeklyLedger extends InMemoryLedgerRepository
    implements LedgerSliceReader {
  final queries = <Set<String>?>[];
  @override
  Future<LedgerSlice> readSlice({String? monthKey, Set<String>? dates}) async {
    queries.add(dates);
    return (hasAny: false, entries: <LedgerRecord>[]);
  }
}

void main() {
  test('CC-0213 跨年周只查询一次且包含完整七天', () async {
    final base = buildDefaultToolServices();
    final ledger = _WeeklyLedger();
    await WeeklySummaryCollector().collect(
      services: ToolServices(
        ledger: ledger,
        expiry: base.expiry,
        todo: base.todo,
        weight: base.weight,
        kit: base.kit,
      ),
      weekStart: '2026-12-28',
    );
    expect(ledger.queries.single, {
      '2026-12-28',
      '2026-12-29',
      '2026-12-30',
      '2026-12-31',
      '2027-01-01',
      '2027-01-02',
      '2027-01-03',
    });
  });

  // TZ=Europe/London 下两周分别只有 167 小时、长达 169 小时。
  for (final (week, sunday, next) in [
    ('2026-03-23', '2026-03-29', '2026-03-30'),
    ('2026-10-19', '2026-10-25', '2026-10-26'),
  ]) {
    test('CC-0212 $week 统计至周日最后一毫秒，不含下周一零点', () async {
      final services = buildDefaultToolServices();
      final end = DateTime.parse(next).millisecondsSinceEpoch;
      for (final at in [end - 1, end, end + 30 * 60000]) {
        await services.todo.add(
          TodoRecord(id: 't$at', title: '已完成', createdAt: at, completedAt: at),
        );
        await services.todo.add(
          TodoRecord(id: 'o$at', title: '待处理', createdAt: at),
        );
      }
      final stats = await WeeklySummaryCollector().collect(
        services: services,
        weekStart: week,
      );
      expect(stats.todosAdded, 2);
      expect(stats.todosCompleted, 1);
      expect(mondayKeyOf(DateTime.parse('${sunday}T23:59')), week);
      expect(addDaysKey(week, 6), sunday);
      expect(addDaysKey(week, 7), next);
    });
  }

  test(
    'collects this week only across todos, ledger and habit check-ins',
    () async {
      final base = buildDefaultToolServices(
        clock: () => DateTime(2026, 12, 10, 12),
      );
      // 习惯：直接落盘信封（创建日 12-01），本周打卡 2 次、上周 1 次不计入。
      final raw = FakeRawStore();
      raw.seed(
        StorageKeys.habits,
        jsonEncode(<String, Object>{
          'version': 1,
          'habits': <Object>[
            <String, Object>{
              'id': 'h1',
              'name': '跑步',
              'createdAtLocalDay': '2026-12-01',
            },
          ],
          'checkins': <Object>[
            <String, Object>{
              'habitId': 'h1',
              'dateKey': '2026-12-08',
              'updatedAt': 1,
            },
            <String, Object>{
              'habitId': 'h1',
              'dateKey': '2026-12-10',
              'updatedAt': 2,
            },
            <String, Object>{
              'habitId': 'h1',
              'dateKey': '2026-12-06',
              'updatedAt': 3,
            },
          ],
          'updatedAt': 0,
        }),
      );
      final services = ToolServices(
        ledger: base.ledger,
        expiry: base.expiry,
        todo: base.todo,
        weight: base.weight,
        kit: base.kit,
        notesCommands: base.notesCommands,
        habitsCommands: HabitsCommands(
          HabitsStore(rawStore: raw, queue: SerialWriteQueue()),
        ),
      );
      // 待办：本周新增 2 项（其中 1 项本周完成）、上周新增 1 项不计入。
      await services.todo.add(
        TodoRecord(
          id: 't1',
          title: '本周新增',
          createdAt: DateTime(2026, 12, 8, 9).millisecondsSinceEpoch,
        ),
      );
      await services.todo.add(
        TodoRecord(
          id: 't2',
          title: '本周新增并完成',
          createdAt: DateTime(2026, 12, 9, 9).millisecondsSinceEpoch,
        ),
      );
      await services.todo.add(
        TodoRecord(
          id: 't3',
          title: '上周新增',
          createdAt: DateTime(2026, 12, 5, 9).millisecondsSinceEpoch,
        ),
      );
      await services.todo.complete('t2');
      // 记账：本周二支出 100.00、周三收入 50.00；上周日一笔不计入。
      await services.ledger.add(
        const LedgerRecord(
          id: 'l1',
          amountCents: 10000,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-08',
        ),
      );
      await services.ledger.add(
        const LedgerRecord(
          id: 'l2',
          amountCents: 5000,
          direction: LedgerDirection.income,
          categoryId: 'salary',
          categoryName: '工资',
          dateKey: '2026-12-09',
        ),
      );
      await services.ledger.add(
        const LedgerRecord(
          id: 'l3',
          amountCents: 99999,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-06',
        ),
      );

      final stats = await WeeklySummaryCollector().collect(
        services: services,
        weekStart: '2026-12-07',
      );
      expect(stats.todosAdded, 2);
      expect(stats.todosCompleted, 1);
      expect(stats.expenseFen, 10000);
      expect(stats.incomeFen, 5000);
      expect(stats.ledgerCount, 2);
      expect(stats.habitCheckIns, 2);
    },
  );

  test(
    'no habits commands means the check-in line is omitted, not failed',
    () async {
      final base = buildDefaultToolServices();
      final services = ToolServices(
        ledger: base.ledger,
        expiry: base.expiry,
        todo: base.todo,
        weight: base.weight,
        kit: base.kit,
      );
      final stats = await WeeklySummaryCollector().collect(
        services: services,
        weekStart: '2026-12-07',
      );
      expect(stats.habitsAvailable, isFalse);
      expect(stats.habitCheckIns, isNull);
    },
  );
}
