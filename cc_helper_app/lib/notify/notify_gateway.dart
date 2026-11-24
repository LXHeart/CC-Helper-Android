// ============================================================================
// notify/notify_gateway.dart —— 通知通道**能力口**（平台能力抽象）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-5（通知契约）
//       + docs/android/requirements/proactive.md §1.2（两档送达 / 拒权降级）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **平台能力一律经本口** → 编排层与单测**都不直接碰插件**；
//   · 单测用 fake 替身（`test/notify/`）→ 断言「发了什么 / 没发什么」；
//   · **失败不抛**：平台读不到 / 发不出去 → 返回 `false` 或三态值
//     （**不谎称已通知**，proactive §1.4）。
// ============================================================================

import '../settings/notification_permission.dart';
import 'reminder_scheduler.dart';

/// 插件里**待发**的一条预排通知（自愈对账用）。
class PendingScheduledNotification {
  /// 构造一条待发通知。
  const PendingScheduledNotification({
    required this.id,
    required this.itemId,
    this.bucket,
  });

  /// 通知 id（= `notificationIdFor(itemId, bucket)`）。
  final int id;

  /// 物品 id（**从载荷解析**；解析不出 = 空串 = 失效项）。
  final String itemId;

  /// 档位（**从载荷解析**；null = 载荷不认识 = 失效项）。
  final AlertBucket? bucket;
}

/// 通知通道口（**平台能力抽象**）。
abstract class NotifyGateway {
  /// 初始化（建渠道 / 注册回调 / 读冷启动落点）。
  ///
  /// 失败返回 false（**不阻断启动**；调用方按「通知不可用」降级）。
  Future<bool> init();

  /// 立即投递一条提醒（**当日送达**承诺档）。
  ///
  /// 返回 false = **没发出去**（调用方据此转补报路径，**不谎称已通知**）。
  Future<bool> show(AlertPayload payload);

  /// 预排一条提醒（**准点**档；需 `SCHEDULE_EXACT_ALARM` 授权）。
  ///
  /// [at] = 本地时区的送达时刻。返回 false = 没排上（调用方回落扫描驱动）。
  Future<bool> scheduleExact(AlertPayload payload, DateTime at);

  /// 取消一条预排提醒（按通知 id）。
  Future<void> cancel(int id);

  /// 读通知权限状态（**读不出来 = unknown**，不假装）。
  Future<NotificationPermissionState> readPermission();

  /// 请求通知权限（**首次需要时**调用；再次被拒不反复索权）。
  ///
  /// 返回请求后的真实状态。
  Future<NotificationPermissionState> requestPermission();

  /// 是否具备准点能力（`SCHEDULE_EXACT_ALARM`；读不出来 = false）。
  Future<bool> canScheduleExact();

  /// 读插件里**待发**的预排通知（**自愈式对账**用）。
  ///
  /// ⚠️ **读不出来**（平台异常）与「确实没有」**不可区分** → 返回
  ///   [ScheduledSnapshot.readable] = false；此时**不做任何取消 / 重排**
  ///   （不因读不到就误撤已排好的提醒）。
  Future<ScheduledSnapshot> pendingScheduled();
}

/// 插件待发通知的**快照**（可读性 + 列表）。
class ScheduledSnapshot {
  /// 构造快照。
  const ScheduledSnapshot({
    required this.readable,
    this.items = const <PendingScheduledNotification>[],
  });

  /// **不可读**（平台异常）→ 对账整体跳过。
  const ScheduledSnapshot.unreadable()
      : readable = false,
        items = const <PendingScheduledNotification>[];

  /// 是否读到了。
  final bool readable;

  /// 待发通知列表。
  final List<PendingScheduledNotification> items;
}
