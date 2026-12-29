// ============================================================================
// settings/notification_permission.dart —— 系统通知权限 / 准点授权（**如实读**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「通知」组（系统通知权限状态行 +
//       去系统设置引导；「准时提醒」可选增强授权引导，跳系统「闹钟和提醒」
//       特殊权限页，撤销授权后回落到普通提醒）
//
// 【口径】
//   · **读不出来就说读不出来**（OV-3）→ 状态为 [NotificationPermissionState.unknown]
//     时界面显示「状态未知」，**不假装已允许**；
//   · 未授权时采用普通提醒，实际送达时间受系统后台调度影响；
//   · 平台通道在测试环境不可用 → 全部降级为 unknown / false（**不崩、不假装**）。
// ============================================================================

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 跳系统「闹钟和提醒」页的**结果**（如实三态 · D-B6-07）。
///
/// ⚠️ **插件语义真相**（`FlutterLocalNotificationsPlugin.java` · `requestExactAlarmsPermission`）：
///   · Android ≥ S 且**已授权** → 直接 `complete(true)`（**不跳转**）；
///   · Android ≥ S 且**未授权** → `startActivityForResult` 跳系统「Alarms & reminders」页，
///     `onActivityResult` 回传 **`alarmManager.canScheduleExactAlarms()`**
///     —— 也就是**返回时的授权现状**，**不是导航成败**；
///   · Android < S → 直接 `complete(true)`。
///   → **「跳到系统页但没授权就返回」**（引导跳转最常见的路径）返回值是 **false**，
///     而**导航事实上成功** → 不能拿它当「跳不过去」的判据（D-B6-07 根因）。
enum ExactAlarmJumpResult {
  /// 返回时**已授权**（含「本来就已授权、根本没跳转」）。
  granted,

  /// **跳了、回来了、没授权**（导航成功 · 引导路径最常见的一种）。
  returnedWithoutGrant,

  /// **没跳成**（平台通道不可用 / 跳转抛错）→ 这时才给手动路径。
  failed,
}

/// 一条**就地反馈**（文案 + 是否走危险色）。
class PermissionFeedback {
  /// 构造一条反馈。
  const PermissionFeedback(this.text, {this.danger = false});

  /// 反馈文案。
  final String text;

  /// 是否走危险色（失败原因行；OV-2 不用成功提示假装）。
  final bool danger;
}

/// 通知 / 准点授权的**动作口**（平台调用；可注入 → 分支可控、可测）。
abstract class NotificationActions {
  /// 跳系统「闹钟和提醒」页并**请求**准点授权（**三态如实**）。
  Future<ExactAlarmJumpResult> requestExactAlarmsPermission();

  /// 跳系统通知设置页（**true = 跳成了**；插件语义 = **导航成败**）。
  Future<bool> openNotificationSettings();
}

/// 动作口的**默认实现**（真机：走插件）。
class PluginNotificationActions implements NotificationActions {
  /// 构造默认实现。
  const PluginNotificationActions();

  @override
  Future<ExactAlarmJumpResult> requestExactAlarmsPermission() =>
      NotificationPermission.requestExactAlarmsPermission();

  @override
  Future<bool> openNotificationSettings() =>
      NotificationPermission.openNotificationSettings();
}

/// 通知授权**动作口** provider（测试可 override → 两分支可控）。
final Provider<NotificationActions> notificationActionsProvider =
    Provider<NotificationActions>((ref) => const PluginNotificationActions());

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

  static const _settings = MethodChannel('cc_helper/app_settings');

  /// 仅返回当前 Android 版本支持配置的响铃界面权限。
  static Future<Map<String, bool?>> alarmDisplay() async {
    try {
      return await _settings.invokeMapMethod<String, bool?>('alarmDisplay') ??
          {};
    } on Exception {
      return {};
    }
  }

  /// 只在点击设置行时进入系统授权页。
  static Future<bool> openAlarmDisplay({required bool overApps}) async {
    try {
      return await _settings.invokeMethod<bool>('openAlarmDisplay', {
            'overApps': overApps,
          }) ==
          true;
    } on Exception {
      return false;
    }
  }

  /// Android 平台实现（**不可用时为 null**）。
  static AndroidFlutterLocalNotificationsPlugin? _android() {
    return FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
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

  /// 请求通知权限（**首次需要时**调用；再次被拒不反复索权 · PRO-AC-05）。
  ///
  /// 返回请求后的**真实状态**：已允许 = `allowed`；用户拒绝或弹不出来 = `denied`；
  /// 平台通道不可用 = `unknown`（**不假装已允许**）。
  static Future<NotificationPermissionState>
  requestNotificationsPermission() async {
    try {
      final android = _android();
      if (android == null) return NotificationPermissionState.unknown;
      final granted = await android.requestNotificationsPermission();
      if (granted == null) return NotificationPermissionState.unknown;
      return granted
          ? NotificationPermissionState.allowed
          : NotificationPermissionState.denied;
    } on Object {
      return NotificationPermissionState.unknown;
    }
  }

  /// 是否已具备准点提醒能力（读不出来时使用普通提醒）。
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

  /// 插件回传的 bool（**返回时的授权现状**）→ **三态**（D-B6-07）。
  ///
  /// ⚠️ **false ≠ 跳不动**：false = 「跳过去了、回来了、**没授权**」（导航成功）；
  ///   只有平台通道不可用 / 跳转抛错才是 `failed`（真跳不动）。
  static ExactAlarmJumpResult exactAlarmJumpResultOf(bool granted) {
    return granted
        ? ExactAlarmJumpResult.granted
        : ExactAlarmJumpResult.returnedWithoutGrant;
  }

  /// 跳系统「闹钟和提醒」特殊权限页并**请求**准点授权（AUX-AC-13）。
  ///
  /// ⚠️ **返回三态如实**（D-B6-07）：插件回的 bool 是**返回时的授权现状**
  ///   （`onActivityResult` → `canScheduleExactAlarms()`），**不是导航成败**
  ///   → 「跳过去了但没授权」= `returnedWithoutGrant`；只有**平台通道不可用 /
  ///   跳转抛错**才是 `failed`（这时才该给手动路径）。
  static Future<ExactAlarmJumpResult> requestExactAlarmsPermission() async {
    try {
      final android = _android();
      if (android == null) return ExactAlarmJumpResult.failed;
      final granted = await android.requestExactAlarmsPermission();
      return exactAlarmJumpResultOf(granted == true);
    } on Object {
      return ExactAlarmJumpResult.failed;
    }
  }

  /// 「准时提醒」行的**授权态文案**（三态）。
  ///
  /// ⚠️ **批 6 · S-B6-03**：null = **还没读到** → 「状态未知」（与权限行同口径；
  ///   **不假装未授权**，OV-3）。
  static String exactAlarmLabel(bool? allowed) {
    if (allowed == null) return '状态未知';
    return allowed ? '已授权' : '去授权';
  }

  /// 手动授权路径说明（**真跳不动时**的兜底文案 · D-B6-07）。
  static const String manualPathHint =
      '本机暂时跳不过去，请手动到「设置 → 应用 → 特殊权限 → 闹钟和提醒」里允许。';

  /// 准点授权：**已授权**（返回时已授权 / 本来就授权）。
  static const String exactAlarmGrantedCopy = '已授权准点提醒。';

  /// 准点授权：**回来了但没授权**（导航成功 · 如实中性 · D-B6-07）。
  static const String exactAlarmNotGrantedCopy =
      '还没授权准点提醒，后台提醒可能延迟。可在系统设置中开启「允许设置闹钟和提醒」。';

  /// 准点授权：**打开设置页时的一次性引导**（批 P0-3 · 提醒必达）。
  static const String exactAlarmGuideCopy = '当前使用普通提醒，后台提醒可能延迟。点「准时提醒」可申请授权。';

  /// 准点授权跳转结果 → **就地反馈**（文案 + 危险色 · D-B6-07）。
  ///
  /// ⚠️ **只有真跳不动**（`failed`）才走危险色；「回来了但没授权」是**正常路径**
  ///   → 中性说明，**不报红色失败**（OV-2：失败才用失败样式）。
  static PermissionFeedback exactAlarmFeedback(ExactAlarmJumpResult result) {
    return switch (result) {
      ExactAlarmJumpResult.granted => const PermissionFeedback(
        exactAlarmGrantedCopy,
      ),
      ExactAlarmJumpResult.returnedWithoutGrant => const PermissionFeedback(
        exactAlarmNotGrantedCopy,
      ),
      ExactAlarmJumpResult.failed => const PermissionFeedback(
        manualPathHint,
        danger: true,
      ),
    };
  }
}
