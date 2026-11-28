// ============================================================================
// test/l1_golden/storage_golden_test.dart —— `storage` 编排层金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
// ⚠️ **不一致即移植缺陷**（原 JS 实现是权威）——**不许改 fixture 凑绿**。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_consumer.dart';
import 'storage_runner.dart';

void main() {
  setUpAll(() {
    // ⚠️ **固定时钟**：必须与 Node 侧 `FIXED_CLOCK_ISO` 逐字一致，
    //   否则「迁移时补 ackAt 时间戳」这类时间相关输出不可比。
    coreNow = () => DateTime.parse(goldenFixedClockIso).toLocal();
  });

  test('storage 金样本：全部用例逐值一致（100%）', () async {
    final fixture = loadGoldenFixture('storage');
    final runners = storageRunners();

    expect(fixture.cases, isNotEmpty, reason: 'storage 金样本为空 —— 先跑 Node 导出');

    final failures = <String>[];
    for (final c in fixture.cases) {
      final runner = runners[c.fn];
      if (runner == null) {
        failures.add('${c.id}: Dart 侧缺少路由 storage/${c.fn}');
        continue;
      }
      Object? actual;
      try {
        actual = await runner(c.input);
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
          'storage 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
          '${failures.take(20).join('\n')}',
    );
  });

  test('storage 金样本：路由覆盖率 100%', () {
    final fixture = loadGoldenFixture('storage');
    final runners = storageRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });
}
