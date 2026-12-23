// ============================================================================
// test/memory/weekly_summary_test.dart —— P1-2 摘要层（规则聚合 + 存储）
// ----------------------------------------------------------------------------
// 覆盖：周一起始计算、纯规则聚合行（中性事实、无评价）、读失败如实标记、
// 同一周覆盖不重复、只保留最近 8 周。
// ============================================================================

import 'package:cc_helper_app/memory/weekly_summary.dart';
import 'package:cc_helper_app/memory/weekly_summary_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  group('mondayKeyOf', () {
    test('Monday stays; Wednesday and Sunday map back to the same Monday', () {
      expect(mondayKeyOf(DateTime(2026, 12, 7)), '2026-12-07');
      expect(mondayKeyOf(DateTime(2026, 12, 9)), '2026-12-07');
      expect(mondayKeyOf(DateTime(2026, 12, 13)), '2026-12-07');
      expect(mondayKeyOf(DateTime(2026, 12, 14)), '2026-12-14');
    });
  });

  group('WeeklySummaryBuilder', () {
    test('only a fully readable zero week is empty', () {
      const empty = WeeklyStats(
        weekStart: '2026-12-07',
        todosAdded: 0,
        todosCompleted: 0,
        expenseFen: 0,
        incomeFen: 0,
        ledgerCount: 0,
        habitCheckIns: 0,
      );
      const withHabitsUnavailable = WeeklyStats(
        weekStart: '2026-12-07',
        todosAdded: 0,
        todosCompleted: 0,
        expenseFen: 0,
        incomeFen: 0,
        ledgerCount: 0,
        habitsAvailable: false,
      );
      const withFailure = WeeklyStats(
        weekStart: '2026-12-07',
        todosAdded: null,
        todosCompleted: 0,
        expenseFen: 0,
        incomeFen: 0,
        ledgerCount: 0,
        habitCheckIns: 0,
      );
      const withActivity = WeeklyStats(
        weekStart: '2026-12-07',
        todosAdded: 1,
        todosCompleted: 0,
        expenseFen: 0,
        incomeFen: 0,
        ledgerCount: 0,
        habitCheckIns: 0,
      );

      expect(empty.isEmptyWeek, isTrue);
      expect(withHabitsUnavailable.isEmptyWeek, isTrue);
      expect(withFailure.isEmptyWeek, isFalse);
      expect(withFailure.hasReadFailure, isTrue);
      expect(withActivity.isEmptyWeek, isFalse);
    });

    test('aggregates added/completed/spending/check-ins as neutral facts', () {
      final summary =
          WeeklySummaryBuilder(now: () => DateTime(2026, 12, 13, 21, 0)).build(
            const WeeklyStats(
              weekStart: '2026-12-07',
              todosAdded: 5,
              todosCompleted: 3,
              expenseFen: 12345,
              incomeFen: 0,
              ledgerCount: 7,
              habitCheckIns: 4,
            ),
          );
      expect(summary.weekStart, '2026-12-07');
      expect(summary.lines, <String>[
        '新增待办 5 项 · 完成 3 项',
        '记账 7 笔 · 支出 123.45 · 收入 0.00',
        '习惯打卡 4 次',
      ]);
      expect(summary.toText(), contains('新增待办 5 项'));
      // 中性呈现：没有评价、没有催办。
      expect(summary.toText(), isNot(contains('很好')));
      expect(summary.toText(), isNot(contains('应该')));
    });

    test('a failed domain is marked as failed, never faked as zero', () {
      final summary = WeeklySummaryBuilder().build(
        const WeeklyStats(
          weekStart: '2026-12-07',
          todosAdded: null,
          todosCompleted: null,
          expenseFen: 100,
          incomeFen: 0,
          ledgerCount: 1,
          habitCheckIns: null,
        ),
      );
      expect(summary.lines, <String>[
        '待办：读取失败',
        '记账 1 笔 · 支出 1.00 · 收入 0.00',
        '打卡：读取失败',
      ]);
    });

    test('no habits port means no check-in line, not a fake failure', () {
      final summary = WeeklySummaryBuilder().build(
        const WeeklyStats(
          weekStart: '2026-12-07',
          todosAdded: 0,
          todosCompleted: 0,
          expenseFen: 0,
          incomeFen: 0,
          ledgerCount: 0,
          habitsAvailable: false,
        ),
      );
      expect(summary.lines.length, 2);
      expect(summary.lines.join(), isNot(contains('打卡')));
    });
  });

  group('WeeklySummaryStore', () {
    late FakeRawStore raw;
    late WeeklySummaryStore store;
    setUp(() async {
      raw = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      );
      await service.load();
      store = service.weeklySummaryStore;
    });

    test(
      'same week overwrites; latest wins; only the last 8 weeks kept',
      () async {
        await store.save(
          const WeeklySummary(
            weekStart: '2026-12-07',
            lines: <String>['新增待办 1 项 · 完成 0 项'],
            generatedAt: 1,
          ),
        );
        await store.save(
          const WeeklySummary(
            weekStart: '2026-12-07',
            lines: <String>['新增待办 2 项 · 完成 1 项'],
            generatedAt: 2,
          ),
        );
        var items = (await store.loadState()).items;
        expect(items, hasLength(1));
        expect(items.single.lines.single, '新增待办 2 项 · 完成 1 项');
        expect(await store.latest(), isNotNull);

        for (var i = 0; i < 9; i++) {
          final monday = DateTime(2026, 10, 5).add(Duration(days: 7 * i));
          await store.save(
            WeeklySummary(
              weekStart: mondayKeyOf(monday),
              lines: const <String>['新增待办 0 项 · 完成 0 项'],
              generatedAt: i,
            ),
          );
        }
        items = (await store.loadState()).items;
        expect(items, hasLength(8));
        // 2026-12-07 那条最新，仍在；最旧的 2026-10-05 / 2026-10-12 已滚出。
        expect(items.first.weekStart, '2026-12-07');
        expect(
          items.map((item) => item.weekStart),
          isNot(contains('2026-10-05')),
        );
      },
    );
  });
}
