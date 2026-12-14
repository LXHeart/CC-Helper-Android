// ============================================================================
// notify/expiry_check.dart —— 物品到期巡检（设置项：提前 N 天，每天首次打开 APP）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §5 :617（巡检是设置项：提前 N 天、默认 3 天，每天首次打开 APP
//       检查一次，有在提前天数内到期的物品就提醒，没有就不提醒；同一物品同一天
//       不重复提醒；巡检不由用户自建定时任务创建）
//       + §9-C5 :678（同一拍板）；
//       + 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//         §3 步骤 9（:111-116）与 §4 步骤 9 测试行（:138-139）；
//       用户 2026-12-11 开工确认拍板「做：新增独立设置项」（工单 §8 待定项 1）。
//
// 【归属】PA-2B 步骤 9。巡检是**并列的第二套提醒**：既有临期阈值（默认 7 天、
//   `alert_orchestrator.dart` 的 `thresholdDays` 分档）原样不动，本文件只做
//   「设置值作提前天数」的一次性汇总提醒。
//
// 【分层纪律（总则 :33）】
//   · 纯 Dart、零 Flutter 依赖；
//   · **不读存储、不发通知**：物品列表、频控日、通知总开关、免打扰判定、
//     发送动作、频控日写入全部由调用方注入（[runExpiryCheckOnce] 只做裁决）；
//   · 时钟注入（[expiryCheckDue] / [runExpiryCheckOnce] 的 `now`），单测不碰
//     真实时钟；
//   · 候选判定复用 `agent/expiry_rules.dart` 的 [statusOf]（:138）——不另算
//     第二套到期口径。
//
// 【口径】
//   · 频控日 = **本地自然日** `YYYY-MM-DD`（`todayIso`）；频控日 ≠ 今天 =
//     「今天还没检查过」；
//   · 候选 = `statusOf(record, today, aheadDays) == ExpiryStatus.expiring`
//     （剩余 0…N 天），按到期日从早到晚；**已过期 / 无效日期归既有物品提醒**，
//     不在巡检里重复；**已归档（handledAt）与「先别提醒」（ackAt）的物品也
//     排除**（`expiry_rules.dart` 头注释 :13「handled 不进提醒中心」，既有
//     提醒链对 `ackAt` 的静默口径见 `alert_orchestrator.dart` 重建载荷判定）——
//     用户对某件物品说过「先别提醒」时，巡检不越过它；
//   · 提醒形态 = **一条汇总**（件数 + 最多前 3 件的名称与剩余天数）；走既有
//     通知通道的 [AlertPayload]，借 `AlertBucket.zero` 算稳定通知 id（照
//     `daily_ritual_trigger.dart` / `scheduled_task_engine.dart` 的合成 id 先例）。
//     汇总没有单件物品可定位 → 点击落点走既有降级「定位最新」；
//   · 频控日写入时机：**没有到期物品 / 已发送 / 发送失败被拒**都写（照既有物品
//     提醒的降级口径：不补发、不重试刷屏）；**免打扰窗口内 / 通知总开关关闭 /
//     物品读失败**不写（条件解除后的下一次进入前台再检查并送达）。
// ============================================================================

import '../agent/date_utils.dart' show todayIso;
import '../agent/domain_models.dart' show ExpiryRecord;
import '../agent/expiry_rules.dart'
    show
        ExpiryStatus,
        effectiveExpiryDate,
        remainingDaysLabel,
        remainingDaysOf,
        statusOf;
import 'reminder_scheduler.dart' show AlertBucket, AlertPayload;

// ---------------------------------------------------------------------------
// 一、常量（通知载荷的合成身份）
// ---------------------------------------------------------------------------

/// 汇总提醒在既有通知通道里借用的 `AlertPayload.itemId`。
///
/// ⚠️ 汇总不是某一件物品：用固定合成 id 与固定档位算**稳定通知 id**（同一天
///   重复检查也只留一条通知）。点击落点链按 itemId 找物品，找不到时降级
///   「定位最新」——与定时任务提醒同款既定降级（提醒契约：点击 → 打开应用，
///   不可用时定位最新）。
const String kExpiryCheckAlertItemId = 'expiry-check';

/// 汇总提醒借用的档位（只用于算稳定通知 id；巡检没有档位概念）。
///
/// 照 `kDailyRitualPushBucket` / `kScheduledTaskPushBucket` 先例固定取「今天」档。
const AlertBucket kExpiryCheckPushBucket = AlertBucket.zero;

// ---------------------------------------------------------------------------
// 二、一次巡检的裁决闭集（稳定字符串；报告与测试断言共用）
// ---------------------------------------------------------------------------

/// 一次巡检的裁决。
abstract final class ExpiryCheckVerdict {
  /// 今天已经检查过（频控日 = 今天）→ 本次不检查。
  static const String notDue = 'notDue';

  /// 检查过了，没有在提前天数内到期的物品 → 不发提醒，频控日照写。
  static const String noItems = 'noItems';

  /// 有到期物品，提醒已投递。
  static const String sent = 'sent';

  /// 有到期物品，但通知没发出去（被拒 / 平台失败）。
  ///
  /// 降级口径同既有物品提醒：**不补发、不重试刷屏**，频控日照写。
  static const String sendFailed = 'sendFailed';

  /// 通知总开关关闭 → 不发、**不写频控日**（开关打开后的下一次进入前台再查）。
  static const String deferredNotifyOff = 'deferredNotifyOff';

  /// 免打扰窗口内 → 不发、**不写频控日**（窗口结束后的下一次进入前台再查）。
  static const String deferredDnd = 'deferredDnd';

  /// 物品读失败 → 不发、**不写频控日**（不伪装成「没有到期物品」；下次重试）。
  static const String deferredReadFailed = 'deferredReadFailed';
}

// ---------------------------------------------------------------------------
// 三、频控（本地自然日）
// ---------------------------------------------------------------------------

/// 今天是否**还没检查过**。
///
/// [sentDateKey] = 上次检查写下的频控日（本地自然日 `YYYY-MM-DD`；未检查过
/// 为 null）→ 不等于 [now] 的本地自然日即「今天还没检查过」（含跨午夜：
/// 23:59 检查过 → 00:01 是新的一天，重新检查）。
bool expiryCheckDue({required DateTime now, required String? sentDateKey}) {
  return sentDateKey != todayIso(now);
}

// ---------------------------------------------------------------------------
// 四、候选筛选（复用 statusOf，不另算第二套口径）
// ---------------------------------------------------------------------------

/// 在提前 [aheadDays] 天内到期的物品（按到期日从早到晚）。
///
/// · `statusOf(record, today, aheadDays) == ExpiryStatus.expiring` 才入选
///   （剩余 0…N 天）；已过期 / 无效日期归既有物品提醒，不重复；
/// · 已归档（`handledAt`）与「先别提醒」（`ackAt`）的不入选（文件头口径）；
/// · 排序按有效到期日（`effectiveExpiryDate`，三组取 min）升序；到期日相同
///   保持输入顺序（稳定排序）。
List<ExpiryRecord> expiryCheckCandidates({
  required List<ExpiryRecord> records,
  required DateTime today,
  required int aheadDays,
}) {
  final picked = <ExpiryRecord>[];
  for (final record in records) {
    if (record.handledAt != null || record.ackAt != null) continue;
    if (statusOf(record, today, aheadDays) != ExpiryStatus.expiring) continue;
    picked.add(record);
  }
  // 按有效到期日升序；到期日相同按输入顺序（Dart 的 sort 不稳定 → 用原
  // 下标兜底，保证同一输入每次得到同一顺序）。
  final indexed = <(int, ExpiryRecord)>[
    for (var i = 0; i < picked.length; i++) (i, picked[i]),
  ];
  indexed.sort(((int, ExpiryRecord) a, (int, ExpiryRecord) b) {
    final aDate = effectiveExpiryDate(a.$2) ?? '';
    final bDate = effectiveExpiryDate(b.$2) ?? '';
    final byDate = aDate.compareTo(bDate);
    if (byDate != 0) return byDate;
    return a.$1.compareTo(b.$1);
  });
  return <ExpiryRecord>[for (final item in indexed) item.$2];
}

// ---------------------------------------------------------------------------
// 五、汇总文案与通知载荷
// ---------------------------------------------------------------------------

/// 汇总提醒的标题与正文。
class ExpiryCheckMessage {
  /// 构造汇总文案。
  const ExpiryCheckMessage({required this.title, required this.body});

  /// 通知标题（含件数）。
  final String title;

  /// 通知正文（最多前 3 件的名称与剩余天数）。
  final String body;
}

/// 汇总提醒文案。
///
/// · 标题：「有 N 件物品将在 X 天内到期」（N = 入选件数，X = 提前天数）；
/// · 正文：按到期日从早到晚，最多前 3 件的「名称：剩余天数」各一行；
///   超过 3 件补一行「……共 N 件」（不逐件点名）。
ExpiryCheckMessage expiryCheckMessage({
  required List<ExpiryRecord> items,
  required DateTime today,
  required int aheadDays,
}) {
  if (items.isEmpty) {
    return ExpiryCheckMessage(title: '没有要在 $aheadDays 天内到期的物品', body: '');
  }
  final lines = <String>[
    for (final item in items.take(3))
      '${item.name}：${remainingDaysLabel(remainingDaysOf(item, today))}',
    if (items.length > 3) '……共 ${items.length} 件',
  ];
  return ExpiryCheckMessage(
    title: '有 ${items.length} 件物品将在 $aheadDays 天内到期',
    body: lines.join('\n'),
  );
}

/// 汇总提醒的通知载荷（既有通道原样沿用）。
///
/// [dateKey] = 检查日（本地自然日）；汇总跨多件物品，没有单件到期日可放。
AlertPayload expiryCheckPayloadOf({
  required ExpiryCheckMessage message,
  required String dateKey,
}) {
  return AlertPayload(
    itemId: kExpiryCheckAlertItemId,
    dateKey: dateKey,
    title: message.title,
    body: message.body,
    bucket: kExpiryCheckPushBucket,
  );
}

// ---------------------------------------------------------------------------
// 六、一次巡检的执行体（裁决 + 注入的副作用）
// ---------------------------------------------------------------------------

/// 一次巡检的结果。
class ExpiryCheckOutcome {
  /// 构造结果。
  const ExpiryCheckOutcome({
    required this.verdict,
    this.candidateCount = 0,
    this.message,
    this.delivered = false,
  });

  /// 裁决（[ExpiryCheckVerdict] 闭集之一）。
  final String verdict;

  /// 入选件数（0 = 没有到期物品 / 没读到候选）。
  final int candidateCount;

  /// 汇总文案（有候选时才构造）。
  final ExpiryCheckMessage? message;

  /// 通知是否真的投递（[ExpiryCheckVerdict.sent] 时恒 true）。
  final bool delivered;

  /// 本次裁决是否应把「今天」记为已检查（调用方写频控日 / 进程内兜底）。
  ///
  /// 只有 [ExpiryCheckVerdict.noItems] / [ExpiryCheckVerdict.sent] /
  /// [ExpiryCheckVerdict.sendFailed] 三种会消费今天；三个 `deferred*` 不写。
  bool get consumesToday =>
      verdict == ExpiryCheckVerdict.noItems ||
      verdict == ExpiryCheckVerdict.sent ||
      verdict == ExpiryCheckVerdict.sendFailed;
}

/// 跑一次巡检（**只裁决，不碰存储与通知**：副作用全部注入）。
///
/// 顺序与例外（工单步骤 9 · d）：
///   ① 频控日 = 今天 → `notDue`（不读物品）；
///   ② 通知总开关关 → `deferredNotifyOff`（不发、不写频控日）；
///   ③ 免打扰窗口内 → `deferredDnd`（不发、不写频控日）；
///   ④ 物品读失败（[readItems] 抛）→ `deferredReadFailed`（不发、不写频控日）；
///   ⑤ 没有到期物品 → `noItems`（不发提醒、频控日照写）；
///   ⑥ 有到期物品 → 经 [send] 发**一条**汇总；成功后 `sent`、失败/被拒
///      `sendFailed`；两种情况频控日都照写（不补发、不重试刷屏）。
///
/// [markSent] = 写频控日；写失败不改变本次裁决（调用方用进程内兜底防同日重复，
///   见 `chat_controller.dart` 的同款先例）。
Future<ExpiryCheckOutcome> runExpiryCheckOnce({
  required DateTime now,
  required int aheadDays,
  required String? sentDateKey,
  required bool notifyEnabled,
  required bool dndActiveNow,
  required Future<List<ExpiryRecord>> Function() readItems,
  required Future<bool> Function(AlertPayload payload) send,
  required Future<void> Function(String dateKey) markSent,
}) async {
  final todayKey = todayIso(now);
  if (!expiryCheckDue(now: now, sentDateKey: sentDateKey)) {
    return const ExpiryCheckOutcome(verdict: ExpiryCheckVerdict.notDue);
  }
  if (!notifyEnabled) {
    return const ExpiryCheckOutcome(
      verdict: ExpiryCheckVerdict.deferredNotifyOff,
    );
  }
  if (dndActiveNow) {
    return const ExpiryCheckOutcome(verdict: ExpiryCheckVerdict.deferredDnd);
  }

  final List<ExpiryRecord> records;
  try {
    records = await readItems();
  } on Object {
    // 读失败不伪装成「没有到期物品」；不写频控日 → 下一次进入前台重试。
    return const ExpiryCheckOutcome(
      verdict: ExpiryCheckVerdict.deferredReadFailed,
    );
  }

  final candidates = expiryCheckCandidates(
    records: records,
    today: now,
    aheadDays: aheadDays,
  );
  if (candidates.isEmpty) {
    await _markSent(markSent, todayKey);
    return const ExpiryCheckOutcome(verdict: ExpiryCheckVerdict.noItems);
  }

  final message = expiryCheckMessage(
    items: candidates,
    today: now,
    aheadDays: aheadDays,
  );
  var delivered = false;
  try {
    delivered = await send(
      expiryCheckPayloadOf(message: message, dateKey: todayKey),
    );
  } on Object {
    delivered = false;
  }
  // 发送失败 / 被拒也写频控日：当天不再重试刷屏（既有物品提醒的降级口径）。
  await _markSent(markSent, todayKey);
  return ExpiryCheckOutcome(
    verdict: delivered
        ? ExpiryCheckVerdict.sent
        : ExpiryCheckVerdict.sendFailed,
    candidateCount: candidates.length,
    message: message,
    delivered: delivered,
  );
}

/// 写频控日（失败不抛：裁决不受写盘失败影响）。
Future<void> _markSent(
  Future<void> Function(String dateKey) markSent,
  String dateKey,
) async {
  try {
    await markSent(dateKey);
  } on Object {
    // 写不进去 → 由调用方的进程内兜底防同日重复；不改变本次裁决。
  }
}
