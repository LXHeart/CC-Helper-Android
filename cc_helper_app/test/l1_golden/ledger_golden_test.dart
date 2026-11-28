// ============================================================================
// test/l1_golden/ledger_golden_test.dart —— `ledger` 模块金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
// ⚠️ **不一致即移植缺陷**（原 JS 实现是权威）——**不许改 fixture 凑绿**。
// ============================================================================

import 'package:flutter_test/flutter_test.dart';

import 'golden_consumer.dart';
import 'ledger_runner.dart';

void main() {
  test('ledger 金样本：全部用例逐值一致（100%）', () {
    final fixture = loadGoldenFixture('ledger');
    final runners = ledgerRunners();

    expect(fixture.cases, isNotEmpty, reason: 'ledger 金样本为空 —— 先跑 Node 导出');

    final failures = <String>[];
    for (final c in fixture.cases) {
      final runner = runners[c.fn];
      if (runner == null) {
        failures.add('${c.id}: Dart 侧缺少路由 ledger/${c.fn}');
        continue;
      }
      Object? actual;
      try {
        actual = runner(c.input);
      } catch (error) {
        failures.add('${c.id}: Dart 侧抛异常 —— $error');
        continue;
      }
      final diff = goldenDiff(actual, c.output);
      if (diff != null) {
        failures.add('${c.id}: $diff');
      }
    }

    expect(
      failures,
      isEmpty,
      reason:
          'ledger 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
          '${failures.take(20).join('\n')}',
    );
  });

  test('ledger 金样本：路由覆盖率 100%', () {
    final fixture = loadGoldenFixture('ledger');
    final runners = ledgerRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });
}
