// ============================================================================
// settings/battery_optimization.dart —— 电池优化白名单（**如实读**）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（提醒必达：国产 ROM 电池白名单拦截是未验项；
// 设置页对「未加电池白名单」给一次性引导）+ 本仓既有口径
// `settings/notification_permission.dart`（三态如实、读不出来就说
// 读不出来、跳不动给手动路径）。
//
//
// · **读**：`PowerManager.isIgnoringBatteryOptimizations()`（Kotlin 侧
// `cc_helper/app_settings` 通道；**无需新增权限**）；读不出来 =
// [BatteryOptimizationState.unknown]（界面显示「状态未知」，**不假装
// 未加入**）；
// · **跳**：系统「电池优化」列表页（`ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`；
// **不直接索权**——不引入 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`，
// 用户在列表里自行点开本应用改）；跳不动 → 如实返回 false，界面给手动路径；
// · 白名单是**可选增强**：未加入不影响当日送达承诺的口径本身（扫描驱动
// 仍在），只影响后台被杀后的准点到达——文案如实说明，不吓唬用户。
// ============================================================================

import 'package:flutter/services.dart';

/// 电池优化白名单状态（三态如实）。
enum BatteryOptimizationState {
  /// 已加入白名单（忽略电池优化）。
  included,

  /// 未加入白名单（可能被系统在后台杀掉）。
  excluded,

  /// **读不出来**（平台通道不可用 / 读失败）。
  unknown;

  /// 状态文案。
  String get label => switch (this) {
    BatteryOptimizationState.included => '已加入',
    BatteryOptimizationState.excluded => '未加入',
    BatteryOptimizationState.unknown => '状态未知',
  };
}

/// 电池优化白名单的读取与跳转。
class BatteryOptimization {
  const BatteryOptimization._();

  /// 平台通道（与 `chat/voice_permission.dart` 同名复用；
  /// Kotlin 侧见 `MainActivity.kt` 的 `cc_helper/app_settings`）。
  static const MethodChannel _channel = MethodChannel('cc_helper/app_settings');

  /// 是否已加入白名单（**读不出来 = unknown**，不假装）。
  static Future<BatteryOptimizationState> readIncluded() async {
    try {
      final included = await _channel.invokeMethod<bool>(
        'isIgnoringBatteryOptimizations',
      );
      if (included == null) return BatteryOptimizationState.unknown;
      return included
          ? BatteryOptimizationState.included
          : BatteryOptimizationState.excluded;
    } on MissingPluginException {
      return BatteryOptimizationState.unknown;
    } on PlatformException {
      return BatteryOptimizationState.unknown;
    } on Object {
      return BatteryOptimizationState.unknown;
    }
  }

  /// 跳系统「电池优化」列表页（**跳不动就如实返回 false**）。
  static Future<bool> openSettings() async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openBatteryOptimizationSettings',
      );
      return opened == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on Object {
      return false;
    }
  }

  /// 白名单状态行文案（三态；null = 还没读到 → 「状态未知」）。
  static String labelOf(bool? included) {
    if (included == null) return '状态未知';
    return included ? '已加入' : '未加入';
  }

  /// 一次性引导文案（未加入时、仅展示一次）。
  static const String guideCopy =
      '还没加入电池优化白名单。部分手机会在后台杀掉应用，提醒可能收不到；'
      '在打开的列表里找到「CC」，改成「不优化」。不改也不影响当日送达，只是后台被杀后可能延迟。';

  /// 手动路径说明（**真跳不动时**的兜底文案）。
  static const String manualPathHint =
      '本机暂时跳不过去，请手动到「设置 → 电池 → 电池优化」里找到「CC」，改成「不优化」。';
}
