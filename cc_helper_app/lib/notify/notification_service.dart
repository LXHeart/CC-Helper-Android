// ============================================================================
// notify/notification_service.dart —— 通知服务的**平台实装**（flutter_local_notifications）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-5（通知契约）
//       + docs/android/requirements/proactive.md §1.2（两档送达 / 点击落点 / 动作按钮）
//       + 2026-11-23 批 6 派发简报 §三（主理人架构裁定 1/4/5）
//
// 【归属】批 6（client-notify-b6）；批 0 只落了空壳 stub，本批**实装**。
//
// 【纪律】
//   · **平台能力一律经 `NotifyGateway` 口** → 编排层与单测不直接碰插件；
//   · **失败不抛**：平台读不到 / 发不出去 → 返回 false（**不谎称已通知**）；
//   · 点击落点与动作按钮**共用载荷格式**（`AlertPayloadCodec`）。
// ============================================================================

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../settings/notification_permission.dart';
import 'alert_payload_codec.dart';
import 'background_scan.dart';
import 'notify_copy.dart';
import 'notify_gateway.dart';
import 'reminder_scheduler.dart';

/// 通知响应**收件箱**（**单点**；冷启动 / 运行中两条路径共用）。
///
/// ⚠️ 冷启动时应用还没起来 → 响应先**缓冲**，等订阅者来了再补发
///   （否则冷启动点击落点会丢）。
class NotificationInbox {
  NotificationInbox._() {
    _controller = StreamController<NotificationResponse>.broadcast(onListen: _flush);
  }

  /// 生产单例。
  static final NotificationInbox instance = NotificationInbox._();

  final List<NotificationResponse> _buffer = <NotificationResponse>[];

  late final StreamController<NotificationResponse> _controller;

  /// 通知响应流（**广播**；多订阅者各自收到一份）。
  Stream<NotificationResponse> get responses => _controller.stream;

  /// 收一个响应（**运行中**路径）。
  ///
  /// ⚠️ **批 6 · 顺手修 12**：**过滤 dismissed 响应**（用户划掉通知 ≠ 点开通知
  ///   → 不触发落点链）。
  void push(NotificationResponse response) {
    if (response.notificationResponseType == NotificationResponseType.notificationDismissed) {
      return;
    }
    if (_controller.hasListener) {
      _controller.add(response);
      return;
    }
    _buffer.add(response);
  }

  /// 清空缓冲（**仅测试用**；避免跨用例串味）。
  void reset() {
    _buffer.clear();
  }

  /// 订阅者来了 → 补发缓冲里的响应（**冷启动落点**）。
  void _flush() {
    if (_buffer.isEmpty) return;
    final items = List<NotificationResponse>.of(_buffer);
    _buffer.clear();
    for (final item in items) {
      _controller.add(item);
    }
  }
}

/// 通知服务（**平台实装**）。
class NotificationService implements NotifyGateway, ReminderScheduler {
  /// 构造通知服务。
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// 生产单例（**主 isolate**；后台 isolate 另建一份）。
  static final NotificationService instance = NotificationService();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  @override
  Future<bool> init() async {
    if (_ready) return true;
    try {
      const android = AndroidInitializationSettings('ic_notification');
      const darwin = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      );
      final ok = await _plugin.initialize(
        settings: settings,
        // 运行中点击 / 动作（带界面）→ 收件箱。
        onDidReceiveNotificationResponse: NotificationInbox.instance.push,
        // 动作按钮「知道了」（**不打开应用**）→ 后台 isolate 回调。
        onDidReceiveBackgroundNotificationResponse: notificationActionBackgroundHandler,
      );
      if (ok != true) return false;
      await _createChannel();
      await _initTimezone();
      await _handleLaunchDetails();
      _ready = true;
      return true;
    } on Object {
      // 通知不可用 → **不阻断启动**（应用照常起来，提醒降级为应用内呈现）。
      return false;
    }
  }

  @override
  Future<bool> show(AlertPayload payload) async {
    // ⚠️ **权限被拒时系统会静默丢弃** → 这里先如实判权限，不谎称「已发出」。
    final permission = await readPermission();
    if (permission != NotificationPermissionState.allowed) return false;
    try {
      await _plugin.show(
        id: notificationIdFor(payload.itemId, payload.bucket),
        title: payload.title,
        body: payload.body,
        notificationDetails: _details(),
        payload: AlertPayloadCodec.encode(payload),
      );
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> scheduleExact(AlertPayload payload, DateTime at) async {
    if (!await canScheduleExact()) return false;
    try {
      await _plugin.zonedSchedule(
        id: notificationIdFor(payload.itemId, payload.bucket),
        title: payload.title,
        body: payload.body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: AlertPayloadCodec.encode(payload),
      );
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id: id);
    } on Object {
      // 撤不掉 → 如实吞掉（下次扫描仍会按「已置位」处理，不重复弹）。
    }
  }

  @override
  Future<NotificationPermissionState> readPermission() =>
      NotificationPermission.readEnabled();

  @override
  Future<NotificationPermissionState> requestPermission() =>
      NotificationPermission.requestNotificationsPermission();

  @override
  Future<bool> canScheduleExact() => NotificationPermission.canScheduleExact();

  @override
  Future<ScheduledSnapshot> pendingScheduled() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return ScheduledSnapshot(
        readable: true,
        items: <PendingScheduledNotification>[
          for (final item in pending)
            PendingScheduledNotification(
              id: item.id,
              itemId: AlertPayloadCodec.itemIdOf(item.payload) ?? '',
              bucket: AlertPayloadCodec.decode(item.payload)?.bucket,
            ),
        ],
      );
    } on Object {
      // 读不出来 → **不可读**（对账整体跳过；不因读不到就误撤）。
      return const ScheduledSnapshot.unreadable();
    }
  }

  /// C-5 契约：**排程一次扫描**（三触发源的后台两路）。
  @override
  void scheduleScan() {
    unawaited(registerScanTasks());
  }

  /// C-5 契约：**投递一条提醒**（当日送达档）。
  @override
  Future<NotifyResult> post(AlertPayload payload) async {
    final ok = await show(payload);
    return NotifyResult(
      delivered: ok,
      reason: ok ? null : '未发出（权限未授予或平台失败）',
    );
  }

  /// 通知详情（**渠道 + 动作按钮「知道了」**）。
  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        NotifyCopy.channelId,
        NotifyCopy.channelName,
        channelDescription: NotifyCopy.channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_notification',
        category: AndroidNotificationCategory.reminder,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            NotifyCopy.ackActionId,
            NotifyCopy.ackActionLabel,
            // ⚠️ **不打开应用**：动作在后台 isolate 里执行（写 ackAt）。
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
    );
  }

  /// 建通知渠道（Android 8+ 强制；渠道创建后不可改名）。
  Future<void> _createChannel() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          NotifyCopy.channelId,
          NotifyCopy.channelName,
          description: NotifyCopy.channelDescription,
          importance: Importance.high,
        ),
      );
    } on Object {
      // 建不了 → 通知发不出（如实降级为应用内呈现）。
    }
  }

  /// 初始化时区（**准点排程**要按本地时区算）。
  Future<bool> _initTimezone() async {
    try {
      tz_data.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      return true;
    } on Object {
      // 取不到本地时区 → 准点档不可靠（回落扫描驱动，不报错）。
      return false;
    }
  }

  /// 冷启动落点（**由通知启动应用**时取首次响应）。
  Future<void> _handleLaunchDetails() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || details.didNotificationLaunchApp != true) return;
      final response = details.notificationResponse;
      if (response == null) return;
      NotificationInbox.instance.push(response);
    } on Object {
      // 读不到 → 如实不处理（不假装）。
    }
  }
}
