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

    test('曜石灵岛真源无阻断且身份色距离符合阈值', () {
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
            finding.against == 'green' &&
            finding.metric == guard.ContrastMetric.deok,
      );
      expect(money.value, closeTo(0.1548, 0.0001));
      expect(weight.value, closeTo(0.1978, 0.0001));
      expect(money.value, greaterThanOrEqualTo(0.085));
      expect(weight.value, greaterThanOrEqualTo(0.085));
    });

    test('不达标文字、品牌实底、柔和面及色差输入必失败', () {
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

      // 恢复文字值，但令品牌实底与前景同色。
      final light2 = _values(doc, dark: false);
      final dark2 = _values(doc, dark: true);
      light2['on-green'] = light2['green']!;
      dark2['on-green'] = dark2['green']!;
      findings = guard.evaluateContrast(light: light2, dark: dark2);
      expect(
        guard
            .contrastFailures(findings)
            .where(
              (f) =>
                  f.rule == guard.ContrastRule.r4ChipSelected &&
                  f.subject == 'on-green',
            ),
        isNotEmpty,
      );

      // 柔和面与卡片同色：两主题的方向与色差判定都必须失败。
      final light3 = _values(doc, dark: false);
      final dark3 = _values(doc, dark: true);
      light3['block'] = light3['card']!;
      dark3['block'] = dark3['card']!;
      findings = guard.evaluateContrast(light: light3, dark: dark3);
      expect(
        guard
            .contrastFailures(findings)
            .where((f) => f.rule == guard.ContrastRule.r7SoftSurface),
        hasLength(4),
      );
    });

    test('不达标的主次文字差异也会被色差守卫拒绝', () {
      final doc = _realDoc();
      final light = _values(doc, dark: false);
      final dark = _values(doc, dark: true);
      light['text'] = light['sub']!;
      dark['text'] = dark['sub']!;
      final findings = guard.evaluateContrast(light: light, dark: dark);
      expect(
        guard
            .contrastFailures(findings)
            .where((f) => f.rule == guard.ContrastRule.r8TextVsSub),
        hasLength(2),
      );
    });
  });
}
