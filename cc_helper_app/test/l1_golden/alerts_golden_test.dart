// ============================================================================
// test/l1_golden/alerts_golden_test.dart —— `alerts` 模块金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
// ⚠️ **不一致即移植缺陷**（原 JS 实现是权威）——**不许改 fixture 凑绿**。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:flutter_test/flutter_test.dart';

import 'alerts_runner.dart';
import 'golden_consumer.dart';

void main() {
  test('alerts 金样本：全部用例逐值一致（100%）', () {
    // ⚠️ **裁定 B（批 4 主理人）· 钉时钟**：金样本由 Node 权威导出于
    //   2026-11-22（夹具含 `prod=2026-11-20` 等日历常量，到期/剩余天数
    //   随真实「今天」滚动）→ 真实日历滚过导出日后逐值对照会假红。
    //   钉 `coreNow` 到导出日 2026-11-22，对照恒定（不改 fixture 凑绿，
    //   硬护栏纪律不变——两侧同钟即同值）。
    final prevNow = coreNow;
    coreNow = () => DateTime(2026, 11, 22, 12, 0);
    try {
      final fixture = loadGoldenFixture('alerts');
      final runners = alertsRunners();

      expect(fixture.cases, isNotEmpty, reason: 'alerts 金样本为空 —— 先跑 Node 导出');

      final failures = <String>[];
      for (final c in fixture.cases) {
        final runner = runners[c.fn];
        if (runner == null) {
          failures.add('${c.id}: Dart 侧缺少路由 alerts/${c.fn}');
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
            'alerts 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
            '${failures.take(20).join('\n')}',
      );
    } finally {
      coreNow = prevNow;
    }
  });

  test('alerts 金样本：路由覆盖率 100%', () {
    final fixture = loadGoldenFixture('alerts');
    final runners = alertsRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });
}
