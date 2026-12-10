// ============================================================================
// test/support/app_settings_channel_mock.dart —— `cc_helper/app_settings`
// 平台通道替身（widget 测试用）
// ----------------------------------------------------------------------------
// 依据：`lib/settings/battery_optimization.dart`（`BatteryOptimization`
// 走 `cc_helper/app_settings` 通道读白名单 / 跳系统页）+
// `lib/chat/voice_permission.dart`（同通道 `open` 方法）。
//
//
// 未 mock 时，`MethodChannel.invokeMethod` 在 testWidgets 的 FakeAsync 里
// 透传给真实 messenger、**永远不回** → 设置页 `_refreshNotificationStates`
// 卡在 `BatteryOptimization.readIncluded()`，三行永远「状态未知」、
// 一次性引导也永远不出现（`notify_permission_row_test.dart` 因此挂）。
// 真机上 Kotlin 侧恒回包，不存在此问题；mock 只补测试环境。
//
//
// · `setUp(mockAppSettingsChannel)` / `tearDown(clearAppSettingsChannel)`；
// · 默认 `batteryIncluded: null` = 读不出来 → unknown（不触发电池引导）；
// 显式传 `true` / `false` 可编排已加入 / 未加入两分支。
// ============================================================================

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// `cc_helper/app_settings` 通道。
const MethodChannel kAppSettingsTestChannel = MethodChannel(
  'cc_helper/app_settings',
);

/// Mock `cc_helper/app_settings` 通道（widget 测试用；立即回包，不挂起）。
void mockAppSettingsChannel({
  bool? batteryIncluded,
  bool openBatterySettings = false,
}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(kAppSettingsTestChannel, (
        MethodCall call,
      ) async {
        switch (call.method) {
          case 'isIgnoringBatteryOptimizations':
            return batteryIncluded;
          case 'openBatteryOptimizationSettings':
            return openBatterySettings;
          case 'open':
            return true;
          default:
            throw MissingPluginException();
        }
      });
}

/// 清掉 `cc_helper/app_settings` 通道 mock（tearDown 用）。
void clearAppSettingsChannelMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(kAppSettingsTestChannel, null);
}
