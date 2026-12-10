// ============================================================================
// test/settings/battery_optimization_test.dart —— 电池优化白名单（批 P0-3）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（提醒必达：电池白名单引导）+ 本仓既有口径
// `settings/notification_permission.dart`（三态如实、读不出来就说
// 读不出来、跳不动给手动路径）。
//
//
// · 纯映射：三态文案 / 行文案（null → 「状态未知」，不假装未加入）；
// · 通道：读数回 null → unknown；通道未实现 → unknown；跳转失败 → false
// （MockMethodCallHandler，不碰真机）。
// ============================================================================

import 'package:cc_helper_app/settings/battery_optimization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('cc_helper/app_settings');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('三态文案如实', () {
    expect(BatteryOptimizationState.included.label, '已加入');
    expect(BatteryOptimizationState.excluded.label, '未加入');
    expect(BatteryOptimizationState.unknown.label, '状态未知');
  });

  test('行文案：null → 「状态未知」（不假装未加入）', () {
    expect(BatteryOptimization.labelOf(null), '状态未知');
    expect(BatteryOptimization.labelOf(true), '已加入');
    expect(BatteryOptimization.labelOf(false), '未加入');
  });

  test('引导文案与手动路径非空', () {
    expect(BatteryOptimization.guideCopy, isNotEmpty);
    expect(BatteryOptimization.manualPathHint, isNotEmpty);
  });

  test('读数回 true → included', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          expect(call.method, 'isIgnoringBatteryOptimizations');
          return true;
        });
    expect(
      await BatteryOptimization.readIncluded(),
      BatteryOptimizationState.included,
    );
  });

  test('读数回 false → excluded', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => false);
    expect(
      await BatteryOptimization.readIncluded(),
      BatteryOptimizationState.excluded,
    );
  });

  test('读数回 null → unknown（不假装）', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => null);
    expect(
      await BatteryOptimization.readIncluded(),
      BatteryOptimizationState.unknown,
    );
  });

  test('通道未实现 → unknown', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          throw MissingPluginException();
        });
    expect(
      await BatteryOptimization.readIncluded(),
      BatteryOptimizationState.unknown,
    );
  });

  test('跳转回 true → true；回 false → false', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          expect(call.method, 'openBatteryOptimizationSettings');
          return true;
        });
    expect(await BatteryOptimization.openSettings(), isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => false);
    expect(await BatteryOptimization.openSettings(), isFalse);
  });

  test('跳转通道未实现 → false（走手动路径）', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          throw MissingPluginException();
        });
    expect(await BatteryOptimization.openSettings(), isFalse);
  });
}
