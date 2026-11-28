// ============================================================================
// test/core_logic/weight/weight_settings_rules_test.dart —— B07-2 共享闭集校验
// ----------------------------------------------------------------------------
// 身高（50–250 整数厘米）与目标体重（10.0–500.0 公斤）的共享校验函数单测。
// 设置页两个输入框（S10-6 接线）与 weight.settings 工具共用本判据与文案。
// ============================================================================

import 'package:cc_helper_app/core_logic/weight/weight_settings_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('weightValidateHeightCm · 身高 50–250 整数厘米闭集', () {
    test('端点与合法值 → ok 且 heightCm 为整数', () {
      expect(weightValidateHeightCm(50), <String, dynamic>{
        'ok': true,
        'heightCm': 50,
      });
      expect(weightValidateHeightCm(250), <String, dynamic>{
        'ok': true,
        'heightCm': 250,
      });
      expect(weightValidateHeightCm(175.0)['ok'], isTrue);
      expect(weightValidateHeightCm(175.0)['heightCm'], 175);
    });

    test('非整数（0.5 / 123.4）→ 拒绝，文案 = 共享常量', () {
      for (final v in <Object>[0.5, 123.4, 49.5]) {
        final r = weightValidateHeightCm(v);
        expect(r['ok'], isFalse, reason: 'v=$v');
        expect(r['error'], weightSettingsHeightError, reason: 'v=$v');
      }
    });

    test('越界（49 / 251 / 0 / null）→ 拒绝', () {
      for (final v in <Object?>[49, 251, 0, null]) {
        final r = weightValidateHeightCm(v);
        expect(r['ok'], isFalse, reason: 'v=$v');
        expect(r['error'], weightSettingsHeightError, reason: 'v=$v');
      }
    });
  });

  group('weightValidateTargetKg · 目标体重 10.0–500.0 公斤闭集', () {
    test('端点与合法值 → ok 且换算到克', () {
      expect(weightValidateTargetKg(10.0), <String, dynamic>{
        'ok': true,
        'grams': 10000,
      });
      expect(weightValidateTargetKg(500.0), <String, dynamic>{
        'ok': true,
        'grams': 500000,
      });
      expect(weightValidateTargetKg(65.55)['grams'], 65550);
    });

    test('旧实现会滑过的边界：9.999 / 500.04 → 拒绝（先验闭集再换算）', () {
      // 旧口径「先取整到 0.1kg 再判区间」会把 9.999 → 10000g、
      // 500.04 → 500000g 滑进闭集；共享校验先判原始值。
      for (final v in <double>[9.999, 500.04]) {
        final r = weightValidateTargetKg(v);
        expect(r['ok'], isFalse, reason: 'v=$v');
        expect(r['error'], weightSettingsTargetWeightError, reason: 'v=$v');
      }
    });

    test('越界（0 / 600 / null）→ 拒绝', () {
      for (final v in <Object?>[0, 600, null]) {
        final r = weightValidateTargetKg(v);
        expect(r['ok'], isFalse, reason: 'v=$v');
        expect(r['error'], weightSettingsTargetWeightError, reason: 'v=$v');
      }
    });
  });
}
