// 从 cc_helper_app 运行 dart compile exe tool/local_compute_benchmark.dart -o /tmp/cc-bench
// 用同一 SDK、设备和时区分别编译两个版本，比较每次调用的中位耗时。
import 'dart:io';

import 'package:cc_helper_app/agent/schedule_rules.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/habit/habit.dart';
import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:cc_helper_app/core_logic/kit/lunar.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart';
import 'package:cc_helper_app/core_logic/ledger/budget.dart';
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';

Object? _sink;

void _measure(String label, Object? Function() run) {
  int batch(int count) {
    final timer = Stopwatch()..start();
    for (var i = 0; i < count; i++) {
      _sink = run();
    }
    return timer.elapsedMicroseconds;
  }

  var count = 1;
  while (batch(count) < 20000 && count < 1 << 20) {
    count *= 2;
  }
  final samples = List.generate(7, (_) => batch(count) / count)..sort();
  stdout.writeln(
    '$label\t${samples[3].toStringAsFixed(3)} us/op\t$count calls/batch',
  );
}

void main(List<String> args) {
  // 单独运行重号导入压力测试，旧版在该输入下可能需要数十秒。
  if (args.contains('--duplicates')) {
    for (final size in [100, 1000, 4000]) {
      final rows = List.generate(size, (i) => {'id': 'old', 'title': '任务$i'});
      final samples = List.generate(3, (_) {
        final timer = Stopwatch()..start();
        final result = todoMigrateTasksToV4(rows, 12345);
        timer.stop();
        for (var i = 0; i < size; i++) {
          if (result[i]['id'] != 'old${'_' * i}' ||
              result[i]['title'] != '任务$i') {
            throw StateError('导入结果有误');
          }
        }
        return timer.elapsedMicroseconds;
      })..sort();
      stdout.writeln('duplicate IDs $size\t${samples[1]} us/op');
    }
    return;
  }
  const today = '2026-12-28';
  for (final start in ['2026-12-27', '2025-12-28', '2016-12-28']) {
    _measure('todo daily $start', () => todoNextDue(start, 'daily', today));
    _measure(
      'day blocks $start',
      () => scheduleDayBlocksOf(
        startDate: start,
        startTime: '23:30',
        endTime: '00:30',
        repeat: 'daily',
        dateKey: today,
      ),
    );
    _measure(
      'weekly bill $start',
      () => budgetNextSubscriptionDueDate(
        startMonthKey: '',
        period: 'weekly',
        dayOfMonth: 1,
        fromDateKey: today,
        firstDueDate: start,
      ),
    );
  }
  _measure('workdays 2016-2026', () => kitDateDiff('2016-12-28', today));
  for (final size in [8, 512]) {
    final input = 'F' * size;
    _measure('hex to binary $size', () => devRadixConvertTo(input, 16, 2));
    _measure('hex to all $size', () => devRadixConvert(input, 16));
  }
  _measure(
    'cron 23:59',
    () => devCronNext('* * * * *', 86340000, 5, {'tzOffsetMinutes': 0}),
  );
  final text = ' 中文１２3 😀\r\n' * 5000;
  final encoded = devBase64Encode(text)['out'];
  final escaped = devUrlEncode(text)['out'];
  _measure('base64 decode', () => devBase64Decode(encoded));
  _measure('URL encode', () => devUrlEncode(text));
  _measure('URL decode', () => devUrlDecode(escaped));
  _measure('lunar', () => lunarFromDate(2026, 12, 28));
  _measure('habit day', () => habitDayOrdinal(today));
  _measure('direct expiry', () => coreValidDirectExpiry(today));
  _measure('base64', () => devBase64Encode(text));
  _measure('char count', () => devCharCount(text));
  _measure('dedupe', () => devDedupeSort(text));
  _measure('to half', () => devFullToHalf(text));
  final entries = List.generate(
    10000,
    (i) => {
      'date': '2026-${(i % 12 + 1).toString().padLeft(2, '0')}-15',
      'amountFen': i,
      'type': i.isOdd ? 'expense' : 'income',
    },
  );
  _measure('ledger 10000', () => ledgerTrendMonths(entries, today));
  _measure(
    'budget 10000',
    () => budgetSumSpentInRange(
      entries: entries.map(
        (e) => (
          dateKey: e['date']! as String,
          amountCents: e['amountFen']! as int,
          isExpense: true,
        ),
      ),
      periodStart: '2026-12-01',
      periodEnd: '2026-12-31',
    ),
  );
  final tasks = List.generate(
    2000,
    (i) => {
      'title': 't$i',
      'id': 't$i',
      'createdAt': '2026-12-28T06:20:${(i % 60).toString().padLeft(2, '0')}Z',
      'dueISO': today,
    },
  );
  _measure('JSON 2000', () => coreJsonEncode(tasks));
  _measure('todo export 2000', () => todoExportTasksJson(tasks, 12345));
  _measure('group 2000', () => todoGroupTasks(tasks, today));
  _measure('migrate 2000', () => todoMigrateTasksToV4(tasks, 12345));
  if (_sink == null) throw StateError('empty result');
}
