// ============================================================================
// test/chat/voice_permission_test.dart —— 「去系统设置开启麦克风」跳转口单测
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（权限：拒绝路径 = 就地引导前往系统设置
//       开启）+ CHAT-AC-27
//       + 批 5 主理人裁定（授权补做 android 侧最小 MethodChannel handler）
//
// 【覆盖】
//   · 通道名 / 方法名与 **Kotlin 侧 handler** 同名同方法（防两侧漂移）；
//   · 平台返回 true → 如实报「已跳转」；
//   · 平台返回 false / 抛异常 / 通道未实现 → **如实报跳不动**（不崩、不谎报）。
// ============================================================================

import 'package:cc_helper_app/chat/voice_permission.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 装一个假平台 handler（记录收到的通道与方法）。
  Future<MethodCall?> installHandler(
    Future<Object?> Function(MethodCall call) handler,
  ) async {
    MethodCall? received;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(kAppSettingsChannel), (
          MethodCall call,
        ) async {
          received = call;
          return handler(call);
        });
    return received;
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(kAppSettingsChannel),
          null,
        );
  });

  test('通道名 / 方法名与 Kotlin 侧一致（cc_helper/app_settings · open）', () async {
    MethodCall? received;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(kAppSettingsChannel), (
          MethodCall call,
        ) async {
          received = call;
          return true;
        });

    final opened = await openAppSettings();

    expect(opened, isTrue);
    expect(received, isNotNull);
    expect(received!.method, 'open');
    expect(received!.arguments, isNull, reason: 'open 无参');
  });

  test('平台返回 true → 如实报「已跳转」', () async {
    await installHandler((MethodCall call) async => true);
    expect(await openAppSettings(), isTrue);
  });

  test('平台返回 false → 如实报「跳不动」', () async {
    await installHandler((MethodCall call) async => false);
    expect(await openAppSettings(), isFalse);
  });

  test('平台抛异常 → 如实报「跳不动」（不崩、不谎报）', () async {
    await installHandler((MethodCall call) async {
      throw PlatformException(code: 'boom');
    });
    expect(await openAppSettings(), isFalse);
  });

  test('通道未实现（Kotlin 侧缺失）→ 如实报「跳不动」', () async {
    // 不装 handler → 通道调用抛 MissingPluginException → 上层如实降级。
    expect(await openAppSettings(), isFalse);
  });
}
