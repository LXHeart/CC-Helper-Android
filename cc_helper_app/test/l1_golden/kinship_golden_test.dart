// ============================================================================
// test/l1_golden/kinship_golden_test.dart —— `kinship` 模块金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
// ⚠️ **不一致即移植缺陷**（原 JS 实现是权威）——**不许改 fixture 凑绿**。
// ============================================================================

import 'package:flutter_test/flutter_test.dart';

import 'golden_consumer.dart';
import 'kinship_runner.dart';

void main() {
  test('kinship 金样本：全部用例逐值一致（100%）', () async {
    final fixture = loadGoldenFixture('kinship');
    final runners = kinshipRunners();

    expect(fixture.cases, isNotEmpty, reason: 'kinship 金样本为空 —— 先跑 Node 导出');

    final failures = <String>[];
    for (final c in fixture.cases) {
      final runner = runners[c.fn];
      if (runner == null) {
        failures.add('${c.id}: Dart 侧缺少路由 kinship/${c.fn}');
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
          'kinship 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
          '${failures.take(20).join('\n')}',
    );
  });

  test('kinship 金样本：路由覆盖率 100%', () {
    final fixture = loadGoldenFixture('kinship');
    final runners = kinshipRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });

  test('kinship 金样本：含失败与边界用例（不能只有 happy path）', () {
    final fixture = loadGoldenFixture('kinship');
    final kinds = fixture.cases.map((GoldenCase c) => c.kind).toSet();
    expect(kinds, containsAll(<String>['normal', 'boundary', 'failure']));

    final errs = fixture.cases
        .map((GoldenCase c) {
          final out = c.output;
          if (out is Map && out['err'] != null) return '${out['err']}';
          return null;
        })
        .whereType<String>()
        .toSet();
    expect(
      errs,
      containsAll(<String>[
        'E_KIN_CHAIN',
        'E_KIN_ATOM',
        'E_KIN_DEPTH',
        'E_KIN_UNSUPPORTED',
      ]),
      reason: '四个错误码都要有金样本钉住（词表外 ≠ 不报错）',
    );
  });
}
