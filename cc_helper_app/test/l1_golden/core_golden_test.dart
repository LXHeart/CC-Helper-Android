// ============================================================================
// test/l1_golden/core_golden_test.dart —— `core` 模块金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
//
// 【退出条件】批 2 的退出硬条件之一 = **A 类金样本对照 100% 一致**。
//   本文件是 `core` 模块的对照实现：逐条读 fixture → 调 Dart 实现 → 逐值比对。
//   ⚠️ **不一致即移植缺陷**（原 JS 实现是权威）——**不许改 fixture 凑绿**。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_runner.dart';
import 'golden_consumer.dart';

void main() {
  setUpAll(() {
    // ⚠️ **固定时钟**：必须与 Node 侧 `FIXED_CLOCK_ISO` 逐字一致，
    //   否则 `today` / `exportedAt` / `relDays` 的输出不可比。
    coreNow = () => DateTime.parse(goldenFixedClockIso).toLocal();
  });

  test('core 金样本：全部用例逐值一致（100%）', () {
    final fixture = loadGoldenFixture('core');
    final runners = coreRunners();

    expect(fixture.cases, isNotEmpty, reason: 'core 金样本为空 —— 先跑 Node 导出');

    final failures = <String>[];
    for (final c in fixture.cases) {
      final runner = runners[c.fn];
      if (runner == null) {
        failures.add('${c.id}: Dart 侧缺少路由 core/${c.fn}');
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
          'core 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
          '${failures.take(20).join('\n')}',
    );
  });

  test('core 金样本：路由覆盖率 100%（每条用例都有 Dart 实现）', () {
    final fixture = loadGoldenFixture('core');
    final runners = coreRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });
}
