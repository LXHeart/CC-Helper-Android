// ============================================================================
// test/notify/notify_fakes.dart —— 通知域的**测试替身**（fake 网关 / fake 存储）
// ----------------------------------------------------------------------------
// 依据：2026-11-23 批 6 派发简报 §六（单测 + 集成：Fake 沿既有测试基建）
//
// 【纪律】
//   · **只在 test/ 内使用**，不进 lib/；
//   · 行为**显式可编排**（权限态 / 发通知成功与否 / 预排成功与否）；
//   · 断言「发了什么 / 没发什么」→ 业务断言，不镜像实现。
// ============================================================================

import 'package:cc_helper_app/core_logic/alerts/alerts.dart';
import 'package:cc_helper_app/notify/alert_payload_codec.dart';
import 'package:cc_helper_app/notify/notify_gateway.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';

/// 假通知网关（**记录发过什么**；可编排失败）。
class FakeNotifyGateway implements NotifyGateway {
  /// 构造假网关。
  FakeNotifyGateway({
    this.permission = NotificationPermissionState.allowed,
    this.showSucceeds = true,
    this.scheduleSucceeds = true,
    this.exactAllowed = false,
    this.pendingReadable = true,
  });

  /// 权限态（可编排）。
  NotificationPermissionState permission;

  /// 发通知是否成功（false = 平台失败 / 没发出去）。
  bool showSucceeds;

  /// 预排是否成功。
  bool scheduleSucceeds;

  /// 是否具备准点能力。
  bool exactAllowed;

  /// 插件 pending 集合**是否可读**（false = 读不出来 → 对账整体跳过）。
  bool pendingReadable;

  /// **忽略权限**发通知（**仅测试用**：把 fake 自己的权限闸拆掉，
  /// 逼出**编排层**的拒权守卫生效 —— 测试审 P1-1 的闭合要求）。
  bool permissionAgnostic = false;

  /// 已发出的通知（按次序）。
  final List<AlertPayload> shown = <AlertPayload>[];

  /// 已预排的通知（载荷 + 送达时刻）。
  final List<({AlertPayload payload, DateTime at})> scheduled =
      <({AlertPayload payload, DateTime at})>[];

  /// 已取消的通知 id。
  final List<int> cancelled = <int>[];

  /// 权限请求次数（断言「再次被拒不反复索权」）。
  int permissionRequests = 0;

  /// 初始化是否成功。
  bool initSucceeds = true;

  /// 插件里的**待发**集合（id → 通知）。
  final Map<int, PendingScheduledNotification> _pending =
      <int, PendingScheduledNotification>{};

  @override
  Future<bool> init() async => initSucceeds;

  @override
  Future<bool> show(AlertPayload payload) async {
    if (!permissionAgnostic && permission != NotificationPermissionState.allowed) {
      return false;
    }
    if (!showSucceeds) return false;
    shown.add(payload);
    return true;
  }

  @override
  Future<bool> scheduleExact(AlertPayload payload, DateTime at) async {
    if (!scheduleSucceeds) return false;
    scheduled.add((payload: payload, at: at));
    _pending[notificationIdFor(payload.itemId, payload.bucket)] =
        PendingScheduledNotification(
      id: notificationIdFor(payload.itemId, payload.bucket),
      itemId: payload.itemId,
      bucket: payload.bucket,
    );
    return true;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    _pending.remove(id);
  }

  @override
  Future<NotificationPermissionState> readPermission() async => permission;

  @override
  Future<NotificationPermissionState> requestPermission() async {
    permissionRequests += 1;
    return permission;
  }

  @override
  Future<bool> canScheduleExact() async => exactAllowed;

  @override
  Future<ScheduledSnapshot> pendingScheduled() async {
    if (!pendingReadable) return const ScheduledSnapshot.unreadable();
    return ScheduledSnapshot(
      readable: true,
      items: _pending.values.toList(),
    );
  }

  /// 直接塞一条待发通知（**构造前置状态**：模拟「台账丢了但插件还排着」）。
  void seedPending(AlertPayload payload) {
    final id = notificationIdFor(payload.itemId, payload.bucket);
    _pending[id] = PendingScheduledNotification(
      id: id,
      itemId: payload.itemId,
      bucket: payload.bucket,
    );
  }
}

/// 假提醒存储（**内存事务**；改的就是全局库对象 → 与真适配器同形）。
class FakeAlertStorage implements AlertStorage {
  /// 构造假存储。
  FakeAlertStorage({this.writable = true});

  /// 是否允许写入。
  bool writable;

  /// 事务次数（断言「预排即置位」确实落过盘）。
  int commits = 0;

  @override
  bool get canWrite => writable;

  @override
  Future<bool> commitInternal(Future<bool> Function() apply) async {
    if (!writable) return false;
    commits += 1;
    return apply();
  }
}
