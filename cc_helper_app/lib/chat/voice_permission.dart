// ============================================================================
// chat/voice_permission.dart —— 「去系统设置开启麦克风」的跳转口
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（权限：拒绝路径 = 语音不可用 +
//       **就地引导前往系统设置开启**，文本输入不受影响）+ CHAT-AC-27
//
// 【口径】
//   · **跳不动就说跳不动**（返回 false → 界面给手动路径说明）——与
//     `settings/notification_permission.dart` 的既有口径一致；
//   · 平台通道 `cc_helper/app_settings` 的 **Kotlin 侧 handler 已落地**
//     （`android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt`，
//     批 5 主理人追授权）→ 打开**本应用**的系统详情页；
//   · ⚠️ 通道**未实现**的环境（如非 Android / handler 缺失）→ 一律**跳不动**
//     → 界面走**手动路径**文案兜底（不谎报已跳转）。
// ============================================================================

import 'package:flutter/services.dart';

/// 打开本应用系统设置页的平台通道名。
const String kAppSettingsChannel = 'cc_helper/app_settings';

/// 打开本应用的系统设置页（**跳不动就如实返回 false**）。
Future<bool> openAppSettings() async {
  try {
    final opened = await const MethodChannel(kAppSettingsChannel)
        .invokeMethod<bool>('open');
    return opened == true;
  } on MissingPluginException {
    // 平台通道未实现（Kotlin 侧未落 / 非 Android）→ 如实返回 false。
    return false;
  } on PlatformException {
    return false;
  } on Object {
    return false;
  }
}
