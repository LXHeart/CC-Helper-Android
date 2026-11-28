// ============================================================================
// core_logic/weight/weight_settings_rules.dart —— 身高 / 目标体重**闭集共享校验**
// （B07-2：设置页与 `weight.settings` 工具两入口同源同错）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md「瘦了么行……两入口同源」
//       + weight PRD F-07（身高 50–250 cm **整数**闭区间）
//       + requirements/agent-tools.md §6（weight.settings 现行失败文案）
//
// 【为什么单独成文件】
//   `weight.dart` 是 L1 移植层（照搬 JS 权威、金样本钉住，**不为 Android 侧
//   需求改动权威文件**）；「身高整数」与「目标体重 10.0–500.0 公斤」的闭集
//   口径是工具层现行判定 → 共享校验放在同目录独立文件，供 weight_tools 与
//   设置页两个输入框（S10-6 接线）复用，不触碰 L1 移植纪律。
//
// 【纯 Dart 纪律】零 Flutter 依赖、零存储、零网络。
// ============================================================================

import '../core/core.dart';

/// 身高合法区间下界（厘米；整数闭区间 50–250）。
const int weightSettingsHeightMinCm = 50;

/// 身高合法区间上界（厘米；整数闭区间 50–250）。
const int weightSettingsHeightMaxCm = 250;

/// 目标体重合法下界（公斤；10.0–500.0 闭区间，**不套记录区间**）。
const double weightSettingsTargetMinKg = 10.0;

/// 目标体重合法上界（公斤；10.0–500.0 闭区间）。
const double weightSettingsTargetMaxKg = 500.0;

/// 身高失败文案（与 `weight.settings` 工具**同一句**，两入口同错）。
const String weightSettingsHeightError = '身高要是 50 到 250 之间的整数厘米。';

/// 目标体重失败文案（与 `weight.settings` 工具**同一句**，两入口同错）。
const String weightSettingsTargetWeightError = '目标体重要在 10.0 到 500.0 公斤之间。';

/// 校验身高：50–250 **整数**厘米闭集（B07-2 共享口径）。
///
/// 成功 → `{'ok': true, 'heightCm': int}`；失败 → `{'ok': false, 'error':
/// [weightSettingsHeightError]}`。非整数（123.4）、越界（0.5 / 300）一律拒绝。
Map<String, dynamic> weightValidateHeightCm(Object? value) {
  final n = coreJsNumber(value);
  final rounded = n.roundToDouble();
  if (!n.isFinite ||
      n != rounded ||
      rounded < weightSettingsHeightMinCm ||
      rounded > weightSettingsHeightMaxCm) {
    return <String, dynamic>{'ok': false, 'error': weightSettingsHeightError};
  }
  return <String, dynamic>{'ok': true, 'heightCm': rounded.toInt()};
}

/// 校验目标体重：10.0–500.0 公斤闭集（B07-2 共享口径）。
///
/// 成功 → `{'ok': true, 'grams': int}`（换算取到克，与 `weightToGrams` kg 路径
/// 同口径）；失败 → `{'ok': false, 'error': [weightSettingsTargetWeightError]}`。
/// 旧实现的「先取整到 0.1kg 再判区间」会把 9.999 / 500.04 滑进闭集，这里
/// **先验闭集再换算**，边界值不再漏过。
Map<String, dynamic> weightValidateTargetKg(Object? value) {
  final n = coreJsNumber(value);
  if (!n.isFinite ||
      n < weightSettingsTargetMinKg ||
      n > weightSettingsTargetMaxKg) {
    return <String, dynamic>{
      'ok': false,
      'error': weightSettingsTargetWeightError,
    };
  }
  return <String, dynamic>{'ok': true, 'grams': coreJsRound(n * 1000)};
}
