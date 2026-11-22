// ============================================================================
// settings/notification_permission.dart —— 系统通知权限 / 准点授权（**如实读**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「通知」组（系统通知权限状态行 +
//       去系统设置引导；「准时提醒」可选增强授权引导，跳系统「闹钟和提醒」
//       特殊权限页；未授权不影响当日送达，撤销自动回落——AF-1 两档口径）
//
// 【口径】
//   · **读不出来就说读不出来**（OV-3）→ 状态为 [NotificationPermissionState.unknown]
//     时界面显示「状态未知」，**不假装已允许**；
//   · 「准时提醒」是**可选增强**：未授权时到期提醒仍按「当日送达」承诺执行
//     （proactive §1.2），授权与否**不改变当日送达**；
//   · 平台通道在测试环境不可用 → 全部降级为 unknown / false（**不崩、不假装**）。
// ============================================================================

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 通知权限状态。
enum NotificationPermissionState {
  /// 已允许。
  allowed,

  /// 未允许。
  denied,

  /// **读不出来**（平台通道不可用 / 读失败）。
  unknown;

  /// 状态文案。
  String get label => switch (this) {
        NotificationPermissionState.allowed => '已允许',
        NotificationPermissionState.denied => '未允许',
        NotificationPermissionState.unknown => '状态未知',
      };
}

/// 系统通知权限 / 准点授权的读取与跳转。
class NotificationPermission {
  const NotificationPermission._();

  /// Android 平台实现（**不可用时为 null**）。
  static AndroidFlutterLocalNotificationsPlugin? _android() {
    return FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
  }

  /// 读通知权限状态（**读不出来 = unknown**，不假装）。
  static Future<NotificationPermissionState> readEnabled() async {
    try {
      final android = _android();
      if (android == null) return NotificationPermissionState.unknown;
      final enabled = await android.areNotificationsEnabled();
      if (enabled == null) return NotificationPermissionState.unknown;
      return enabled
          ? NotificationPermissionState.allowed
          : NotificationPermissionState.denied;
    } on Object {
      return NotificationPermissionState.unknown;
    }
  }

  /// 跳系统通知设置页（**跳不动就如实返回 false**）。
  static Future<bool> openNotificationSettings() async {
    try {
      final android = _android();
      if (android == null) return false;
      final opened = await android.openAppNotificationSettings();
      return opened == true;
    } on Object {
      return false;
    }
  }

  /// 是否已具备准点提醒能力（**读不出来 = false**，按「当日送达」兜底）。
  static Future<bool> canScheduleExact() async {
    try {
      final android = _android();
      if (android == null) return false;
      final can = await android.canScheduleExactNotifications();
      return can == true;
    } on Object {
      return false;
    }
  }

  /// 跳系统「闹钟和提醒」特殊权限页（AUX-AC-13）。
  ///
  /// ⚠️ **跳不动就说跳不动**（返回 false）→ 界面改为给出手动路径说明。
  static Future<bool> openExactAlarmSettings() async {
    try {
      final android = _android();
      if (android == null) return false;
      final requested = await android.requestExactAlarmsPermission();
      return requested == true;
    } on Object {
      return false;
    }
  }

  /// 手动授权路径说明（**跳不动时的兜底文案**）。
  static const String manualPathHint =
      '本机暂时跳不过去，请手动到「设置 → 应用 → 特殊权限 → 闹钟和提醒」里允许。';
}
