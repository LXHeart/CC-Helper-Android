// ============================================================================
// C-5 · 通知/提醒契约（免打扰、点击落点、ack）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-5（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【三触发源】（proactive §1.2）
//   ① 进入前台扫描；② 每日定时点（**当日送达主路径**）；③ workmanager 周扫兜底。
//
// 【两档送达】
//   · 当日送达（inexact，**承诺档**）；
//   · 准点（exact，需 `SCHEDULE_EXACT_ALARM`，授权引导 + AUX-AC-13）。
//
// 【点击落点 / 动作按钮】
//   · 点击 → 打开应用进对话 → 滚动定位该物品结果卡片 + 短暂高亮（AF-6 已核）；
//     **不可用时降级 = 定位最新**；
//   · 动作按钮「知道了」→ 写 `ackAt`，**不打开应用**（PRO-AC-04）；
//     不可用时点击进对话走同语义。
//
// 【免打扰】22:00–08:00 **应用内判定**（不依赖系统 DND）：
//   时段内静默计数，解除后经**下一扫描窗口**送达（**不承诺解除即达**）。
//
// 【扫描幂等】`item.alerted` 去重位置盘、**跨档不补发**（alerts 纯函数口径，proactive §1.1）。
//
// 【boot】`RECEIVE_BOOT_COMPLETED` 重注册排程；强停边界 = stopped state 全静默
//   （系统行为，PRO-AC-14）。
//
// 【拒权降级】`POST_NOTIFICATIONS` 拒绝 = 全渠道静默、`alerted` **照常置位不补发**、
//   一次性再引导（PRO-AC-05）。
// ============================================================================

/// 提醒档位（T{N} / 3 / 1 / 0 / E）。
enum AlertBucket {
  /// 档位 T{N}（距到期 N 天，N > 3）。
  t,

  /// 档位 3（还剩 3 天）。
  three,

  /// 档位 1（还剩 1 天）。
  one,

  /// 档位 0（今天到期）。
  zero,

  /// 档位 E（已过期）。
  expired,
}

/// 提醒载荷。
class AlertPayload {
  /// 构造提醒载荷。
  const AlertPayload({
    required this.itemId,
    required this.dateKey,
    required this.title,
    required this.body,
    required this.bucket,
  });

  /// 物品 id（点击落点定位用）。
  final String itemId;

  /// 到期日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 通知标题（口径：「{物品名} · 还剩 N 天到期」）。
  final String title;

  /// 通知正文。
  final String body;

  /// 档位。
  final AlertBucket bucket;
}

/// 通知投递结果。
class NotifyResult {
  /// 构造投递结果。
  const NotifyResult({required this.delivered, this.reason});

  /// 是否成功投递（false 时 [reason] 说明原因，如拒权静默 / 免打扰静默）。
  final bool delivered;

  /// 未投递原因。
  final String? reason;
}

/// 提醒排程接口。
abstract class ReminderScheduler {
  /// 排程一次扫描（三触发源共用入口）。
  void scheduleScan();

  /// 投递一条提醒。
  ///
  /// 两档：当日送达（inexact，承诺档）/ 准点（exact，需 SCHEDULE_EXACT_ALARM 授权）。
  Future<NotifyResult> post(AlertPayload p);
}

/// 免打扰窗口判定（应用内判定，不依赖系统 DND）。
///
/// 时段内**静默计数**，解除后经下一扫描窗口送达。
bool isWithinDndWindow({
  required bool enabled,
  required int startMinute,
  required int endMinute,
  required int nowMinute,
}) {
  if (!enabled) return false;
  if (startMinute == endMinute) return false;
  if (startMinute < endMinute) {
    return nowMinute >= startMinute && nowMinute < endMinute;
  }
  // 跨午夜窗口（如 22:00 → 08:00）
  return nowMinute >= startMinute || nowMinute < endMinute;
}
