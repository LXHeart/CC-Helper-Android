// ============================================================================
// test/tool/check_contrast_test.dart —— 对比度 / 色差守卫纯 Dart 判定
// ============================================================================

import 'dart:io';

import '../../tool/check_contrast.dart' as guard;
import '../../tool/design_tokens_source.dart';

import 'package:flutter_test/flutter_test.dart';

DesignTokensDoc _realDoc() => parseDesignTokensDoc(
  File('../docs/android/design/android-design-tokens.md').readAsStringSync(),
);

Map<String, String> _values(DesignTokensDoc doc, {required bool dark}) =>
    <String, String>{
      for (final DesignTokenRow row in doc.all.values)
        row.name: dark ? row.dark : row.light,
    };

void main() {
  group('色彩数学校准点', () {
    test('WCAG、CIEDE2000、OKLab 校准点', () {
      expect(guard.contrastRatio('#FFFFFF', '#000000'), closeTo(21, 1e-9));
      expect(guard.ciede2000('#FFFFFF', '#FFFFFF'), closeTo(0, 1e-9));
      final white = guard.okLab('#FFFFFF');
      expect(white.l, closeTo(1, 1e-6));
      expect(white.a, closeTo(0, 3e-6));
      expect(white.b, closeTo(0, 3e-6));
      expect(guard.okLabDistance('#000000', '#FFFFFF'), greaterThan(0.9));
    });

    test('方向 C 真源无阻断且身份色距离符合阈值（AD-043 两项值冻结、参照色随 C 改值）', () {
      final doc = _realDoc();
      final findings = guard.evaluateContrast(light: doc.light, dark: doc.dark);
      expect(guard.contrastPendingRulings(findings), isEmpty);
      expect(guard.contrastFailures(findings), isEmpty);
      expect(guard.contrastResolvedRulings(findings), isEmpty);
      expect(guard.contrastGuardExitCode(findings), 0);

      final money = findings.singleWhere(
        (finding) =>
            finding.theme == 'light' &&
            finding.subject == 'accent-4' &&
            finding.against == 'warn' &&
            finding.metric == guard.ContrastMetric.deok,
      );
      final weight = findings.singleWhere(
        (finding) =>
            finding.theme == 'dark' &&
            finding.subject == 'accent-3' &&
            finding.against == 'blue' &&
            finding.metric == guard.ContrastMetric.deok,
      );
      // 校准值按 2026-12-06-c-1 的 C 值实跑重录（参照色 warn/blue 随 C 改值）。
      expect(money.value, closeTo(0.1733, 0.0001));
      expect(weight.value, closeTo(0.1794, 0.0001));
      expect(money.value, greaterThanOrEqualTo(0.085));
      expect(weight.value, greaterThanOrEqualTo(0.085));
    });

    test('不达标文字、白字主色、凹陷面及色差输入必失败', () {
      final doc = _realDoc();
      final light = _values(doc, dark: false);
      final dark = _values(doc, dark: true);

      // 文字与所有背景设成同色，11×11 文字底组合至少 121 组 FAIL。
      light['text'] = light['bg']!;
      dark['text'] = dark['bg']!;
      var findings = guard.evaluateContrast(light: light, dark: dark);
      expect(
        guard
            .contrastFailures(findings)
            .where(
              (f) =>
                  f.rule == guard.ContrastRule.r1TextOnBase &&
                  f.subject == 'text',
            ),
        isNotEmpty,
      );

      // 恢复文字值，但令白字 blue 对比不足。
      final light2 = _values(doc, dark: false);
      final dark2 = _values(doc, dark: true);
      light2['blue'] = '#FFFFFF';
      findings = guard.evaluateContrast(light: light2, dark: dark2);
      expect(
        guard
            .contrastFailures(findings)
            .where(
              (f) =>
                  f.rule == guard.ContrastRule.r3SolidWithWhite &&
                  f.against == 'blue',
            ),
        isNotEmpty,
      );

      // 置灰面与容器同色：两主题的方向与色差判定都必须失败。
      final light3 = _values(doc, dark: false);
      final dark3 = _values(doc, dark: true);
      light3['sw-off'] = light3['card']!;
      dark3['sw-off'] = dark3['card']!;
      findings = guard.evaluateContrast(light: light3, dark: dark3);
      expect(
        guard
            .contrastFailures(findings)
            .where((f) => f.rule == guard.ContrastRule.r7SunkenDarker),
        hasLength(4),
      );
    });

    test('不达标置灰 / 次文字差异也会被色差守卫拒绝', () {
      final doc = _realDoc();
      final light = _values(doc, dark: false);
      final dark = _values(doc, dark: true);
      light['faint'] = light['sub']!;
      dark['faint'] = dark['sub']!;
      final findings = guard.evaluateContrast(light: light, dark: dark);
      expect(
        guard
            .contrastFailures(findings)
            .where((f) => f.rule == guard.ContrastRule.r8SubVsDisabled),
        hasLength(2),
      );
    });
  });
}
