// ============================================================================
// test/l1_golden/kinship_terms_golden_test.dart —— 中文词表金样本对照（硬护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 1 条。
// ⚠️ **不一致即移植缺陷**（小程序 i18n 词表是权威）——**不许改 fixture 凑绿**。
//
// 【为什么要有这一份（R3）】
//   批 8 的 `kinship_data.dart` 原先只有**键集合**守卫 → 「把 `K.ANC_MMM` 的
//   中文改错」这种**值漂移**仍会绿。本份 fixture 由脚本从
//   `cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js` 导出（75 条词条称谓 + 12 条原子名），
//   Dart 侧**逐值**断言 → 值漂移即红灯。
// ============================================================================

import 'package:flutter_test/flutter_test.dart';

import 'golden_consumer.dart';
import 'kinship_terms_runner.dart';

void main() {
  test('kinship-terms 金样本：全部用例逐值一致（100%）', () async {
    final fixture = loadGoldenFixture('kinship-terms');
    final runners = kinshipTermsRunners();

    expect(
      fixture.cases,
      isNotEmpty,
      reason: 'kinship-terms 金样本为空 —— 先跑 Node 导出',
    );

    final failures = <String>[];
    for (final c in fixture.cases) {
      final runner = runners[c.fn];
      if (runner == null) {
        failures.add('${c.id}: Dart 侧缺少路由 kinship-terms/${c.fn}');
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
          'kinship-terms 金样本不一致 ${failures.length}/${fixture.cases.length} 条：\n'
          '${failures.take(20).join('\n')}',
    );
  });

  test('kinship-terms 金样本：路由覆盖率 100%', () {
    final fixture = loadGoldenFixture('kinship-terms');
    final runners = kinshipTermsRunners();
    final missing = fixture.cases
        .map((GoldenCase c) => c.fn)
        .toSet()
        .difference(runners.keys.toSet())
        .toList();
    expect(missing, isEmpty, reason: '缺少路由：$missing');
  });

  test('kinship-terms 金样本：词条 75 条 + 原子 12 条（数量钉住）', () {
    final fixture = loadGoldenFixture('kinship-terms');
    final terms = fixture.cases
        .where((GoldenCase c) => c.fn == 'term')
        .toList();
    final atoms = fixture.cases
        .where((GoldenCase c) => c.fn == 'atom')
        .toList();
    expect(terms.length, 75, reason: '词条称谓应 75 条');
    expect(atoms.length, 12, reason: '原子名应 12 条');
  });
}
