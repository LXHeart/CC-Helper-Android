// ============================================================================
// notify/alert_orchestrator.dart —— **编排层**（扫描 → 外闸 → 台账 → 送达）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2~§1.4
//       + docs/android/architecture/development-plan.md §3 C-5
//       + 2026-11-23 批 6 派发简报 §三（主理人架构裁定 1~8）
//
// 【归属】批 6（client-notify-b6）。
//
// 【口径全记录（实现口径 = 本文件注释）】
//   ① **两档送达**
//      · 当日送达（**默认承诺档**）= 扫描驱动即时投递（`show()` 逐条发）；
//      · 准点（**可选增强**）= 未来可确定到档日的物品用 `zonedSchedule` 预排，
//        **预排即置位**（去重位语义 = 该档提醒已安排 → 到达当天不再即时补发）；
//      · 已越档（扫描时档位已过）照走即时补报路径，**不承诺时点**。
//   ② **免打扰 = 编排层外闸 + 挂起台账**
//      · 外闸用**设置页可配置的窗口**（`isWithinDndWindow`）；
//      · `coreInDnd()`（L1 内层闸 22:00–08:00）**保留不动** → 只会更严；
//      · 外闸命中 → 不弹通知、静默挂起进台账；**终局扫描整趟不跑**
//        （绝不提前写 `handledAt` · CR-008）；
//      · 时段内打开应用：**应用内可见不受限**（扫描照跑、卡片照显）。
//   ③ **三触发源**：前台 / 回前台（WidgetsBindingObserver）、每日定时点、周期兜底。
//      后两者在**后台 isolate** 跑同一套 headless 扫描（自举存储）。
//   ④ **拒权降级**：首次需要时请求；拒权 → 全渠道静默、`alerted` 照常置位不补发、
//      应用内「打开即见」照常 + **一次性**引导（再次被拒不反复索权）。
//   ⑤ **提醒总开关关闭**：通知不发、**补报也不发**；`alerted` 置位照常。
//
// 【时钟链】本层跟 **core 链**（`coreNow`）——判定的都是 core 侧数据
//   （`item.alerted` / `handledAt`）；agent 层（今日简报）跟 `todayIso` 链。
// ============================================================================

import '../agent/persisted_data.dart';
import '../core_logic/alerts/alerts.dart';
import '../core_logic/core/core.dart';
import '../settings/notification_permission.dart';
import 'alert_bits.dart';
import 'alert_payload_codec.dart';
import 'alert_storage_adapter.dart';
import 'notify_copy.dart';
import 'notify_gateway.dart';
import 'notify_prefs.dart';
import 'reminder_scheduler.dart';

/// 编排层的运行时设置（**调用方现读**；不抄副本 —— D-B5-03 唯一真相源）。
class NotifyRuntimeSettings {
  /// 构造运行时设置。
  const NotifyRuntimeSettings({
    required this.notifyEnabled,
    required this.dndEnabled,
    required this.dndStartMinute,
    required this.dndEndMinute,
    required this.thresholdDays,
    required this.canScheduleExact,
  });

  /// 到期提醒总开关（关 → 通知与补报都停；档位照常置位）。
  final bool notifyEnabled;

  /// 免打扰开关。
  final bool dndEnabled;

  /// 免打扰开始（当日零点起的分钟数）。
  final int dndStartMinute;

  /// 免打扰结束（当日零点起的分钟数）。
  final int dndEndMinute;

  /// 临期阈值（天；3/7/15/30）。
  final int thresholdDays;

  /// 是否具备准点能力（`SCHEDULE_EXACT_ALARM`）。
  final bool canScheduleExact;
}

/// 一趟扫描的结果（**编排层出口**；供调用方决定要不要往对话里插条目）。
class AlertScanOutcome {
  /// 构造扫描结果。
  const AlertScanOutcome({
    this.delivered = const <AlertPayload>[],
    this.inApp = const <AlertPayload>[],
    this.catchUp = const <AlertPayload>[],
    this.heldCount = 0,
    this.permission = NotificationPermissionState.allowed,
    this.permissionGuideNeeded = false,
    this.scheduledExact = 0,
    this.finalsScanned = true,
  });

  /// **已发出**的通知（逐条）。
  final List<AlertPayload> delivered;

  /// 应在对话里呈现的条目（**打开即见** + 补报；同一物品不重复）。
  final List<AlertPayload> inApp;

  /// 其中属于「**补报**」的部分（引导句不同：「昨天应提醒的 N 件现在补告诉你」）。
  final List<AlertPayload> catchUp;

  /// 免打扰时段内**静默挂起**的条数。
  final int heldCount;

  /// 通知权限**三态**（allowed / denied / unknown）。
  ///
  /// ⚠️ `unknown` = **读不出来**（瞬态）→ **不假装用户拒权**（OV-3）。
  final NotificationPermissionState permission;

  /// 通知权限是否**明确被拒**（`denied`；`unknown` 不算）。
  bool get permissionDenied => permission == NotificationPermissionState.denied;

  /// 通知权限是否**读不出来**（`unknown`；瞬态，下个窗口再试）。
  bool get permissionUnknown =>
      permission == NotificationPermissionState.unknown;

  /// 是否需要展示**一次性**「去系统设置开启通知」引导。
  final bool permissionGuideNeeded;

  /// 本趟**预排**的准点提醒条数。
  final int scheduledExact;

  /// 本趟是否跑了终局扫描（外闸命中 → **整趟不跑**）。
  final bool finalsScanned;
}

/// 编排层（**提醒扫描 → 送达**的唯一入口）。
class AlertOrchestrator {
  /// 构造编排层。
  AlertOrchestrator({
    required this.storage,
    required this.gateway,
    required this.prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// 扫描存储能力（L1 `AlertStorage` 口）。
  final AlertStorage storage;

  /// 通知通道能力口。
  final NotifyGateway gateway;

  /// 通知域轻偏好（挂起台账 / 预排台账 / 标志位）。
  final NotifyPrefs prefs;

  final DateTime Function() _clock;

  /// 准点档的**定时点**（本地时间；默认 08:00 = 默认免打扰窗的解除时刻）。
  static const int kExactDeliveryMinute = 8 * 60;

  /// 跑一趟扫描（**幂等**：重复扫描不重发 —— `alerted` 去重位置盘）。
  ///
  /// [foreground] = 是否来自**前台**（前台才有「打开即见」的呈现与索权）。
  Future<AlertScanOutcome> scan({
    required NotifyRuntimeSettings settings,
    required bool foreground,
  }) async {
    final now = _clock();
    final todayKey = coreToIso(DateTime(now.year, now.month, now.day));
    final inDnd = isWithinDndWindow(
      enabled: settings.dndEnabled,
      startMinute: settings.dndStartMinute,
      endMinute: settings.dndEndMinute,
      nowMinute: now.hour * 60 + now.minute,
    );

    // ① 提醒总开关关闭 → 通知不发、**补报也不发**；台账清空；
    //    但**档位照常置位**（L1 内部按 `db['notify']` 语义处理）→ 重新开启不补发历史。
    if (!settings.notifyEnabled) {
      await alertsScanAlerts(storage);
      await prefs.savePending(const <PendingAlert>[]);
      return const AlertScanOutcome(finalsScanned: false);
    }

    // ② 扫描：外闸命中 → **终局扫描整趟不跑**（绝不提前写 `handledAt` · CR-008）。
    final result = inDnd
        ? await alertsScanAlerts(storage)
        : await alertsScanAll(storage);

    final delivered = <AlertPayload>[];
    final inApp = <AlertPayload>[];
    final catchUp = <AlertPayload>[];
    var heldCount = 0;

    // ③ 落盘失败 → **不投递**（不谎称已通知）；下一扫描窗口自然重来。
    if (!result.ok) {
      return AlertScanOutcome(finalsScanned: !inDnd);
    }

    // ④ 免打扰外闸命中 → 终局档（finals）**不弹、不挂起**（等下一个窗口再出终局提示）。
    final fresh = <AlertPayload>[];
    for (final record in result.alerts) {
      final payload = _payloadOf(record, settings.thresholdDays);
      if (payload != null) fresh.add(payload);
    }
    if (!inDnd) {
      for (final record in result.finals) {
        final payload = _finalPayloadOf(record, settings.thresholdDays);
        if (payload != null) fresh.add(payload);
      }
    }

    // ⑤ 通知权限：**首次需要时**请求（仅前台 + 有东西可发）。
    //    ⚠️ **批 6 · D-B6-02**：只认**明确 denied**才索权；`unknown`（读不出来）
    //    是瞬态 → 不弹系统框（也不假装用户拒权）。
    //    ⚠️ **批 6 · C-B6-05**：索权标志**会话内兜底**（偏好写失败也不反复索权）。
    var permission = await gateway.readPermission();
    if (foreground &&
        fresh.isNotEmpty &&
        permission == NotificationPermissionState.denied) {
      final asked =
          await prefs.hasRequestedPermission() ||
          NotifySessionMemory.permissionRequested;
      if (!asked) {
        NotifySessionMemory.permissionRequested = true;
        await prefs.markPermissionRequested();
        permission = await gateway.requestPermission();
      }
    }

    // ⑥ 冲刷挂起台账（**出时段**的扫描窗口才冲刷；不承诺「解除即达」· PRO-AC-06）。
    var pending = await prefs.loadPending();
    if (!inDnd) {
      final kept = <PendingAlert>[];
      for (final entry in pending) {
        if (entry.reason == PendingReason.dnd) {
          final payload = _rebuildPayload(entry.itemId, settings.thresholdDays);
          if (payload == null) continue; // 物品已删 / 已 ack / 已归档 → 撤掉
          final outcome = await _deliver(payload, permission);
          if (outcome == _Delivery.delivered) {
            delivered.add(payload);
            continue;
          }
          if (outcome == _Delivery.permissionDenied) {
            // **明确拒权** → 转为「未送达」：前台当场补报，后台留着等用户打开应用。
            if (foreground) {
              catchUp.add(payload);
              inApp.add(payload);
              continue;
            }
            kept.add(entry.copyWith(reason: PendingReason.undelivered));
            continue;
          }
          // ⚠️ **D-B6-02**：平台失败 / 权限**读不出来**（unknown，瞬态）→ **继续挂起**
          //   （**不降级为 undelivered**；下一窗口再试，保住「当日送达」承诺）。
          kept.add(entry);
          continue;
        }
        // 未送达 → **仅前台**呈现（后台留着，等用户打开应用）。
        if (foreground) {
          final payload = _rebuildPayload(entry.itemId, settings.thresholdDays);
          if (payload == null) continue;
          catchUp.add(payload);
          inApp.add(payload);
          continue;
        }
        kept.add(entry);
      }
      pending = kept;
    }

    // ⑦ 新到档 → 送达 / 挂起 / 补报。
    for (final payload in fresh) {
      if (inDnd) {
        heldCount += 1;
        pending.add(
          PendingAlert(
            itemId: payload.itemId,
            dateKey: payload.dateKey,
            bucket: payload.bucket,
            reason: PendingReason.dnd,
          ),
        );
        // 免打扰时段内**应用内可见不受限**（扫描照跑、卡片照显）。
        inApp.add(payload);
        continue;
      }
      final outcome = await _deliver(payload, permission);
      if (outcome == _Delivery.delivered) {
        delivered.add(payload);
        // 「打开即见」：通知已发出，**应用内照常呈现**（不依赖通知是否发出）。
        inApp.add(payload);
        continue;
      }
      if (outcome == _Delivery.permissionUnknown) {
        // ⚠️ **D-B6-02**：权限**读不出来**（瞬态）→ 不谎称拒权 → **保持挂起**
        //   （下个扫描窗口再试）；应用内照常可见。
        heldCount += 1;
        pending.add(
          PendingAlert(
            itemId: payload.itemId,
            dateKey: payload.dateKey,
            bucket: payload.bucket,
            reason: PendingReason.dnd,
          ),
        );
        inApp.add(payload);
        continue;
      }
      // 没发出去 → 如实不谎称已通知 → 应用内补报 + 记台账。
      catchUp.add(payload);
      inApp.add(payload);
      // ⚠️ **前台已当场呈现 → 不再进台账**（否则下次扫描重复补报）；
      //   后台扫描无处呈现 → 记台账，等用户下次打开应用补报。
      if (!foreground) {
        pending.add(
          PendingAlert(
            itemId: payload.itemId,
            dateKey: payload.dateKey,
            bucket: payload.bucket,
            reason: PendingReason.undelivered,
          ),
        );
      }
    }

    await prefs.savePending(pending);

    // ⑧ 准点预排（**仅当已授权准点**；未授权回落扫描驱动，不报错 · PRO-AC-13）。
    var scheduled = 0;
    if (settings.canScheduleExact) {
      scheduled = await _scheduleExact(settings, todayKey);
      // ⚠️ **批 6 主理人补充裁定**：**自愈式对账**（窗 / 定时点变更后重排缺失项、
      //   取消失效项）→ 对账**只改投递时刻，不改档位账**（`alerted` 不动）。
      await _reconcileScheduled(settings, todayKey);
    }

    // ⑨ 一次性引导（**只展示一次**；再次被拒不反复索权 · PRO-AC-05）。
    //    ⚠️ **批 6 · S-B6-02**：**只认明确 denied**（`unknown` 不烧掉引导标志）。
    //    ⚠️ **批 6 · C-B6-05**：标志**会话内兜底**（偏好写失败也不重复引导）。
    var guideNeeded = false;
    if (permission == NotificationPermissionState.denied &&
        (inApp.isNotEmpty || catchUp.isNotEmpty)) {
      final shown =
          await prefs.hasShownPermissionGuide() ||
          NotifySessionMemory.guideShown;
      if (!shown) {
        NotifySessionMemory.guideShown = true;
        await prefs.markPermissionGuideShown();
        guideNeeded = true;
      }
    }

    return AlertScanOutcome(
      delivered: delivered,
      inApp: inApp,
      catchUp: catchUp,
      heldCount: heldCount,
      permission: permission,
      permissionGuideNeeded: guideNeeded,
      scheduledExact: scheduled,
      finalsScanned: !inDnd,
    );
  }

  /// 取消某物品的**准点预排**（物品变更 / 删除 / ack / handle 时调用）。
  ///
  /// ⚠️ 撤销时若该档位**尚未到达** → 一并撤掉我们预置的去重位
  ///   （否则改期后的新档位会被旧位吞掉 → 提醒丢失）。
  Future<void> cancelScheduledFor(String itemId) async {
    final scheduled = await prefs.loadScheduled();
    final mine = scheduled.where((item) => item.itemId == itemId).toList();
    if (mine.isEmpty) return;
    final now = _clock();
    final todayKey = coreToIso(DateTime(now.year, now.month, now.day));
    for (final entry in mine) {
      await gateway.cancel(notificationIdFor(itemId, entry.bucket));
      if (entry.arrivalDateKey.compareTo(todayKey) >= 0) {
        await _clearBucketBit(itemId, entry.bucket);
      }
    }
    await prefs.saveScheduled(
      scheduled.where((item) => item.itemId != itemId).toList(),
    );
  }

  // ── 内部实现 ────────────────────────────────────────────────────────────

  /// 投递结果（四态：已发出 / 明确拒权 / **权限读不出来** / 平台失败）。
  ///
  /// ⚠️ **批 6 · D-B6-02**：`unknown`（读不出来，瞬态）**不等于** `denied`
  ///   → 调用方据此**保持挂起**（下窗再试），不降级为「未送达」。
  Future<_Delivery> _deliver(
    AlertPayload payload,
    NotificationPermissionState permission,
  ) async {
    if (permission == NotificationPermissionState.denied) {
      return _Delivery.permissionDenied;
    }
    if (permission == NotificationPermissionState.unknown) {
      return _Delivery.permissionUnknown;
    }
    try {
      final ok = await gateway.show(payload);
      return ok ? _Delivery.delivered : _Delivery.failed;
    } on Object {
      // 平台异常 → 如实「没发出去」（不抛、不谎称）。
      return _Delivery.failed;
    }
  }

  /// 由库里的物品现算一条提醒载荷（**不存文案副本**）。
  ///
  /// ⚠️ **预排 / 对账**要用**预排那一档**的内容与 id：
  ///   · [bucketOverride] = 预排的**未来档位**（决定通知 id → 与预排台账一致）；
  ///   · [daysOverride] = 该档位**到达当天**的剩余天数（文案与送达时刻相符）。
  AlertPayload? _payloadOf(
    CoreRecord record,
    int threshold, {
    AlertBucket? bucketOverride,
    int? daysOverride,
  }) {
    final itemId = '${record['id'] ?? ''}';
    if (itemId.isEmpty) return null;
    final currentDays = record['days'] is num
        ? (record['days'] as num).toInt()
        : 0;
    final days = daysOverride ?? currentDays;
    final expiryIso = '${record['expiryISO'] ?? ''}';
    final name = '${record['name'] ?? ''}';
    final category = '${record['catName'] ?? ''}';
    final bucket = bucketOverride ?? _bucketOf(currentDays, threshold);
    return AlertPayload(
      itemId: itemId,
      dateKey: expiryIso,
      title: NotifyCopy.titleForDays(name, days),
      body: NotifyCopy.bodyFor(categoryName: category, expiryIso: expiryIso),
      bucket: bucket,
    );
  }

  /// 终局提示的载荷（曾「先别提醒」后到期 · PRO-AC-12）。
  AlertPayload? _finalPayloadOf(CoreRecord record, int threshold) {
    final itemId = '${record['id'] ?? ''}';
    if (itemId.isEmpty) return null;
    final days = record['days'] is num ? (record['days'] as num).toInt() : 0;
    final expiryIso = '${record['expiryISO'] ?? ''}';
    final name = '${record['name'] ?? ''}';
    final category = '${record['catName'] ?? ''}';
    return AlertPayload(
      itemId: itemId,
      dateKey: expiryIso,
      title: NotifyCopy.titleForDays(name, days),
      body: NotifyCopy.finalBodyFor(
        categoryName: category,
        expiryIso: expiryIso,
        expiredDays: days.abs(),
      ),
      bucket: AlertBucket.expired,
    );
  }

  /// 按物品 id 现算载荷（**冲刷 / 补报 / 对账重排**时用；物品没了 / 已静音 / 已归档 → null）。
  AlertPayload? _rebuildPayload(
    String itemId,
    int threshold, {
    AlertBucket? bucketOverride,
    int? daysOverride,
  }) {
    final db = getDB();
    if (db == null) return null;
    final items = db['items'];
    if (items is! List) return null;
    for (final raw in items) {
      if (raw is! Map) continue;
      if ('${raw['id'] ?? ''}' != itemId) continue;
      final record = coreDecorate(coreAsRecord(raw));
      if (coreTruthy(record['ackAt']) || coreTruthy(record['handledAt'])) {
        return null;
      }
      if (record['status'] == 'invalid') return null;
      return _payloadOf(
        record,
        threshold,
        bucketOverride: bucketOverride,
        daysOverride: daysOverride,
      );
    }
    return null;
  }

  /// 档位（由剩余天数推；`coreAlertBucket` 的位串 → 提醒档位）。
  AlertBucket _bucketOf(int days, int threshold) {
    final bit = coreAlertBucket(days, threshold);
    return alertBucketFromBit(bit, threshold) ?? AlertBucket.t;
  }

  /// 准点预排：为**未来可确定到档日**的物品排一条定时提醒。
  ///
  /// ⚠️ **预排即置位**（去重位语义 = 该档提醒已安排）→ 到达当天扫描不再即时补发。
  /// ⚠️ **预排目标时刻 = max(定时点, 扫描时免打扰窗结束时刻)** 的快照
  ///   （定时点落在免打扰窗内时后移到窗后 → PRO-AC-06 不被绕过）。
  Future<int> _scheduleExact(
    NotifyRuntimeSettings settings,
    String todayKey,
  ) async {
    final db = getDB();
    if (db == null) return 0;
    final items = db['items'];
    if (items is! List) return 0;
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final atMinute = _scheduledMinute(settings);
    var count = 0;
    for (final raw in items) {
      if (raw is! Map) continue;
      final record = coreAsRecord(raw);
      if (coreTruthy(record['ackAt']) || coreTruthy(record['handledAt'])) {
        continue;
      }
      final decorated = coreDecorate(record);
      if (decorated['status'] == 'invalid') continue;
      final days = decorated['days'];
      if (days is! num) continue;
      final remaining = days.toInt();
      if (remaining < 1) continue; // 已到期 / 今天到期 → 扫描驱动即时补报
      final bucket = _nextFutureBucket(remaining, settings.thresholdDays);
      if (bucket == null) continue;
      final bit = alertBucketBit(bucket, settings.thresholdDays);
      if (coreHasBit(raw['alerted'], bit)) continue; // 已置位 → 已有安排
      final arrival = today.add(
        Duration(
          days: remaining - alertBucketDays(bucket, settings.thresholdDays),
        ),
      );
      final at = DateTime(
        arrival.year,
        arrival.month,
        arrival.day,
        atMinute ~/ 60,
        atMinute % 60,
      );
      // ⚠️ **预排载荷用「预排那一档」**：通知 id = `notificationIdFor(itemId, 档位)`
      //   → 与预排台账登记的 id **一致**（否则对账会误判「缺失」→ 每趟重排）；
      //   文案用**到达当天**的剩余天数（与送达时刻相符）。
      final payload = _payloadOf(
        decorated,
        settings.thresholdDays,
        bucketOverride: bucket,
        daysOverride: alertBucketDays(bucket, settings.thresholdDays),
      );
      if (payload == null) continue;
      final ok = await gateway.scheduleExact(payload, at);
      if (!ok) continue; // 没排上 → 不置位 → 回落扫描驱动（不丢提醒）
      await _setBucketBit('${raw['id'] ?? ''}', bucket, settings.thresholdDays);
      final scheduled = await prefs.loadScheduled();
      scheduled.removeWhere(
        (item) => item.itemId == payload.itemId && item.bucket == bucket,
      );
      scheduled.add(
        ScheduledAlert(
          itemId: payload.itemId,
          bucket: bucket,
          arrivalDateKey: coreToIso(arrival),
          atMinute: atMinute,
        ),
      );
      await prefs.saveScheduled(scheduled);
      count += 1;
    }
    return count;
  }

  /// 预排目标时刻（**当日零点起的分钟数**）。
  ///
  /// ⚠️ 口径（批 6 主理人补充裁定）：`max(定时点, 扫描时免打扰窗结束时刻)`
  ///   → 定时点落在免打扰窗内时**后移到窗后**（插件闹钟直发、不经编排层外闸）。
  int _scheduledMinute(NotifyRuntimeSettings settings) {
    if (!settings.dndEnabled) return kExactDeliveryMinute;
    if (settings.dndEndMinute > kExactDeliveryMinute) {
      return settings.dndEndMinute;
    }
    return kExactDeliveryMinute;
  }

  /// **自愈式对账**（批 6 主理人补充裁定）。
  ///
  /// · 按 `itemId + bucket` 约定通知 id，对账插件的 pending 集合；
  /// · **取消失效项**（载荷不认识 / 物品已不存在）；
  /// · **按新快照重排缺失项**（台账有、插件没有 → 重排；时刻变了 → 重排）；
  /// · **对账只改投递时刻，不改档位账**（`alerted` 不动）→ **不产生双发**；
  /// · 插件 pending **读不出来** → 整体跳过（不因读不到就误撤已排好的提醒）。
  Future<int> _reconcileScheduled(
    NotifyRuntimeSettings settings,
    String todayKey,
  ) async {
    final snapshot = await gateway.pendingScheduled();
    if (!snapshot.readable) return 0;
    final ledger = await prefs.loadScheduled();
    if (ledger.isEmpty && snapshot.items.isEmpty) return 0;
    final pendingIds = <int>{for (final item in snapshot.items) item.id};
    final atMinute = _scheduledMinute(settings);
    final kept = <ScheduledAlert>[];
    var changed = 0;

    // ① 台账里的条目 → 缺失 / 时刻变了 → 按新快照重排。
    final now = _clock();
    for (final entry in ledger) {
      if (entry.arrivalDateKey.compareTo(todayKey) < 0) {
        // 到达日已过 → 系统那条已发出（或错过）→ **不重排**（避免双发）。
        continue;
      }
      final id = notificationIdFor(entry.itemId, entry.bucket);
      // ⚠️ **载荷用台账登记的那一档**（id 与台账一致）。
      final payload = _rebuildPayload(
        entry.itemId,
        settings.thresholdDays,
        bucketOverride: entry.bucket,
        daysOverride: alertBucketDays(entry.bucket, settings.thresholdDays),
      );
      if (payload == null) {
        // 物品没了 / 已静音 / 已归档 → 失效项 → 撤掉。
        await gateway.cancel(id);
        changed += 1;
        continue;
      }
      if (pendingIds.contains(id) && entry.atMinute == atMinute) {
        kept.add(entry);
        continue;
      }
      final arrival = _parseDateKey(entry.arrivalDateKey);
      final at = DateTime(
        arrival.year,
        arrival.month,
        arrival.day,
        atMinute ~/ 60,
        atMinute % 60,
      );
      // ⚠️ **批 6 · D-B6-03**：**新时刻必须在未来** → 已过则**不动旧排程**
      //   （保留旧的那条；等扫描路径兜底）——**不先撤后重排**（避免撤了排不上）。
      if (!at.isAfter(now)) {
        kept.add(entry);
        continue;
      }
      // ⚠️ **D-B6-03**：撤旧 → 排新；**排不上则先恢复旧时刻**，
      //   仍失败 → **撤掉该条 alerted 位**（回落扫描驱动如实补报）
      //   → **绝不停在「已撤 + 已置位 + 无排程」态**（那 = 提醒永久丢失）。
      await gateway.cancel(id);
      final ok = await gateway.scheduleExact(payload, at);
      if (ok) {
        kept.add(entry.copyWith(atMinute: atMinute));
        changed += 1;
        continue;
      }
      final oldAt = DateTime(
        arrival.year,
        arrival.month,
        arrival.day,
        entry.atMinute ~/ 60,
        entry.atMinute % 60,
      );
      final restored =
          oldAt.isAfter(now) && await gateway.scheduleExact(payload, oldAt);
      if (restored) {
        kept.add(entry); // 旧时刻恢复成功 → 保留旧账（下一扫描再试）
        continue;
      }
      // 旧时刻也排不上 → **撤掉去重位** → 下一扫描走 fresh 路径如实补报。
      await _clearBucketBit(entry.itemId, entry.bucket);
      changed += 1;
    }

    // ② 插件里有、台账里没有的 → 失效项 → 取消；**有效但没登记** → 收养进台账。
    final keptIds = <int>{
      for (final entry in kept) notificationIdFor(entry.itemId, entry.bucket),
    };
    for (final item in snapshot.items) {
      if (keptIds.contains(item.id)) continue;
      final bucket = item.bucket;
      if (bucket == null || item.itemId.isEmpty) {
        await gateway.cancel(item.id);
        changed += 1;
        continue;
      }
      final payload = _rebuildPayload(
        item.itemId,
        settings.thresholdDays,
        bucketOverride: bucket,
        daysOverride: alertBucketDays(bucket, settings.thresholdDays),
      );
      if (payload == null) {
        await gateway.cancel(item.id); // 物品没了 → 失效项
        changed += 1;
        continue;
      }
      final days = _remainingDaysOf(item.itemId);
      if (days == null) {
        await gateway.cancel(item.id);
        changed += 1;
        continue;
      }
      // ⚠️ **批 6 · C-B6-04**：收养前**校验档位与当前物品数据一致**
      //   （改期后旧档位不再合法 → 按失效取消，**不得让旧通知合法化弹过期内容**）。
      final expected = days < 1
          ? null
          : _nextFutureBucket(days, settings.thresholdDays);
      if (expected == null || expected != bucket) {
        await gateway.cancel(item.id);
        changed += 1;
        continue;
      }
      final arrival = _parseDateKey(todayKey).add(
        Duration(days: days - alertBucketDays(bucket, settings.thresholdDays)),
      );
      kept.add(
        ScheduledAlert(
          itemId: item.itemId,
          bucket: bucket,
          arrivalDateKey: coreToIso(arrival),
          atMinute: atMinute,
        ),
      );
    }

    await prefs.saveScheduled(kept);
    return changed;
  }

  /// 某物品的剩余天数（读不出来 → null）。
  int? _remainingDaysOf(String itemId) {
    final db = getDB();
    if (db == null) return null;
    final items = db['items'];
    if (items is! List) return null;
    for (final raw in items) {
      if (raw is! Map) continue;
      if ('${raw['id'] ?? ''}' != itemId) continue;
      final decorated = coreDecorate(coreAsRecord(raw));
      final days = decorated['days'];
      if (days is! num) return null;
      return days.toInt();
    }
    return null;
  }

  /// 「YYYY-MM-DD」→ 本地日期（**解析不出 → 1970-01-01**；只作兜底）。
  DateTime _parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return DateTime(1970, 1, 1);
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return DateTime(1970, 1, 1);
    return DateTime(y, m, d);
  }

  /// 下一个**未来**可确定的档位（`null` = 没有未来档位）。
  AlertBucket? _nextFutureBucket(int days, int threshold) {
    if (days < 1) return null;
    if (days > threshold) return AlertBucket.t;
    if (days > 3) return AlertBucket.three;
    if (days > 1) return AlertBucket.one;
    return AlertBucket.zero;
  }

  /// 置位某物品的档位去重位（**就地改原对象**，与 L1 同款纪律）。
  Future<void> _setBucketBit(
    String itemId,
    AlertBucket bucket,
    int threshold,
  ) async {
    if (itemId.isEmpty) return;
    final bit = alertBucketBit(bucket, threshold);
    await storage.commitInternal(() async {
      final db = getDB();
      if (db == null) return false;
      final items = db['items'];
      if (items is! List) return false;
      for (final raw in items) {
        if (raw is! Map) continue;
        if ('${raw['id'] ?? ''}' != itemId) continue;
        raw['alerted'] = coreAddBit(raw['alerted'], bit);
        return true;
      }
      return false;
    });
  }

  /// 撤掉某物品的档位去重位（**共享撤销口**；只撤我们自己预置的、未到达的档位）。
  ///
  /// ⚠️ **批 6 · D-B6-03**：与后台 ack 写失败补偿**共用同一语义**
  ///   （`notify/alert_bits.dart`）。
  Future<void> _clearBucketBit(String itemId, AlertBucket bucket) async {
    await revokeBucketBit(storage, itemId, bucket);
  }
}

/// 投递结果（内部四态）。
enum _Delivery {
  /// 已发出。
  delivered,

  /// 通知权限**明确被拒**（**全渠道静默**）。
  permissionDenied,

  /// 通知权限**读不出来**（瞬态；**保持挂起**，不降级 · D-B6-02）。
  permissionUnknown,

  /// 平台失败（**没发出去**；不谎称已通知）。
  failed,
}

/// 构造编排层（**按会话现建**；轻偏好是异步的）。
///
/// ⚠️ 主 isolate 与后台 isolate 各建各的（**互不共享单例** → 避免跨 isolate
///   引用主 isolate 状态）。
Future<AlertOrchestrator> buildAlertOrchestrator({
  required StorageSession session,
  required NotifyGateway gateway,
}) async {
  return AlertOrchestrator(
    storage: StorageAlertStorage(session.service),
    gateway: gateway,
    prefs: await loadNotifyPrefs(),
  );
}
