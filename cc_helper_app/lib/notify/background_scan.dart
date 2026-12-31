// ============================================================================
// notify/background_scan.dart —— 后台 isolate 的**扫描入口**与**动作按钮回调**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（触发时机组合）
//       + docs/android/architecture/development-plan.md §3 C-5（boot / 动作按钮）
//       + 2026-11-23 批 6 派发简报 §三·3/§三·5/§三·6
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **后台 isolate 不得引用主 isolate 单例** → 这里自建
//     FileRawStore + SerialWriteQueue + StorageSession（bootstrap 同款路径），
//     扫完即弃；
//   · `@pragma('vm:entry-point')` **必须标**（release 混淆裁剪会删掉入口）；
//   · **已知并发窗口**：后台 isolate 与主 isolate 的写队列**互不可见**
//     → 理论上存在丢更新窗口（罕见）→ 如实登记在交付文档。
// ============================================================================

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../agent/persisted_data.dart' show StorageSession;
import '../bootstrap.dart';
import '../core_logic/core/core.dart';
import '../settings/settings_models.dart';
import '../settings/settings_store.dart';
import '../storage/storage_service.dart';
import 'alert_bits.dart';
import 'alert_orchestrator.dart';
import 'alert_payload_codec.dart';
import 'alert_storage_adapter.dart';
import 'daily_ritual_trigger.dart' show scheduleDailyRitualAlarms;
import 'dnd_window.dart';
import 'habit_reminder.dart' show syncHabitReminders;
import 'notification_service.dart';
import 'notify_copy.dart';
import 'notify_gateway.dart' show NotifyGateway;
import 'notify_prefs.dart';
import 'recovery_reconciler.dart';
import 'reminder_planner.dart' show ReminderZone;
import 'reminder_zone_tz.dart';
import 'review_runtime.dart';
import 'outreach_runtime.dart';
import 'scheduled_task_engine.dart'
    show ScheduledTaskEngine, buildScheduledTaskEngine;
import 'todo_alarm_bridge.dart';

/// 每日定时扫描任务名（**当日送达主路径**）。
const String kDailyScanTaskName = 'cc_helper_daily_scan';

/// 周期兜底扫描任务名（**容忍漂移，仅作保险**）。
const String kFallbackScanTaskName = 'cc_helper_fallback_scan';

/// 每日定时点的**小时**（默认 08:05 = 出默认免打扰窗后）。
const int kDailyScanHour = 8;

/// 每日定时点的**分钟**（默认 05）。
const int kDailyScanMinute = 5;

/// 周期兜底的间隔（小时；**常量可调**）。
const int kFallbackScanHours = 6;

/// workmanager 回调入口（**后台 isolate 的顶层函数**）。
///
/// ⚠️ 必须标 `@pragma('vm:entry-point')`（否则 release 包会被裁掉 → 任务静默不跑）。
@pragma('vm:entry-point')
void notifyCallbackDispatcher() {
  Workmanager().executeTask(
    (name, data) => dispatchBackgroundTask(name, data?['version']),
  );
}

/// 专属回顾只处理本次授权。旧任务、无效任务或回顾异常均不触发全量扫描和重试。
Future<bool> dispatchBackgroundTask(
  String name,
  Object? version, {
  Future<void> Function(int) review = runHeadlessReview,
  Future<void> Function() scan = runHeadlessScan,
  Future<void> Function() outreach = runHeadlessOutreach,
  Future<void> Function() follow = runHeadlessFollow,
}) async {
  if (name == reviewTaskName) {
    final stamp = int.tryParse(version?.toString() ?? '');
    if (stamp != null && stamp > 0) {
      try {
        await review(stamp);
      } on Object {
        // 已发请求可能计费，禁止 WorkManager 自动重投。
      }
    }
    return true;
  }
  if (name == localOutreachTaskName || name == followTaskName) {
    try {
      await (name == followTaskName ? follow() : outreach());
    } on Object {
      // 等下一次系统检查，不重放业务动作。
    }
    return true;
  }
  if (name != kDailyScanTaskName && name != kFallbackScanTaskName) return true;
  try {
    await scan();
    return true;
  } on Object {
    return false;
  }
}

/// 只检查本机事务建议。
Future<void> runHeadlessOutreach() async {
  final session = (await bootstrapStorage()).backgroundSession;
  if (session == null) return;
  final prefs = await _loadSettingsPrefs();
  if (prefs != null) await syncSuggestions(session.service, prefs: prefs);
}

/// 已约定跟进独立执行，最后一条处理后撤掉周期入口。
Future<void> runHeadlessFollow() async {
  final session = (await bootstrapStorage()).backgroundSession;
  if (session == null) return;
  final prefs = await _loadSettingsPrefs();
  if (prefs != null) {
    final gateway = NotificationService();
    if (await gateway.init()) {
      await runScheduledTaskDueSegment(
        session: session,
        gateway: gateway,
        settingsPrefs: prefs,
        run: (engine) async {
          await engine.runDueTasks(followOnly: true);
        },
      );
    }
    await registerLocalOutreach(session.service.rawStore);
  }
}

/// 通知动作按钮「知道了」的**后台回调**（**不打开应用** · PRO-AC-04）。
///
/// ⚠️ 该函数在**独立引擎的后台 isolate** 里跑 → 不得引用主 isolate 单例。
@pragma('vm:entry-point')
void notificationActionBackgroundHandler(NotificationResponse response) {
  // ⚠️ **批 6 · 顺手修 12**：**只认「知道了」这个 actionId**
  //   （未来加「稍后提醒」类动作时不会误 ack）。
  if (!isAckActionResponse(response)) return;
  final itemId = AlertPayloadCodec.itemIdOf(response.payload);
  if (itemId == null || itemId.isEmpty) return;
  unawaited(writeAckInBackground(itemId));
}

/// 是否是「知道了」动作的响应（**纯函数**；便于单测 · 顺手修 12）。
///
/// ⚠️ 只认 `actionId == 'ack'`；**通知体点击**（actionId 为空）**不算动作**
///   （那是落点路径，不写 ack）。
bool isAckActionResponse(NotificationResponse response) {
  return response.actionId == NotifyCopy.ackActionId;
}

/// 后台 isolate 里写 `ackAt`（**自举存储**；扫完即弃）。
///
/// ⚠️ **已知并发窗口**：后台 isolate 与主 isolate 的写队列互不可见 → 罕见情况下
///   可能丢更新（如实登记，见交付文档 §遗留与风险）。
///
/// ⚠️ **批 6 · D-B6-04（安全审 S-B6-01）**：写失败时**必须有补偿**——
///   插件已把通知取消、用户以为「已处理」，若 `ackAt` 没写进去且档位去重位
///   仍置着 → 这次提醒**静默消失**。→ 失败时**撤掉该物品的档位去重位**
///   （复用取消钩子的撤位语义）→ 下一前台扫描走 fresh 路径**如实补报**。
Future<void> writeAckInBackground(String itemId) async {
  final session = (await bootstrapStorage()).backgroundSession;
  if (session == null) return;
  final ok = await writeAckToService(session.service, itemId);
  if (ok) return;
  await compensateAckFailure(session.service, itemId);
}

/// ack 写失败的**补偿**（撤位 → 回落扫描驱动如实补报）。
///
/// 回执写失败时存储层已原地撤销本次 ackAt。保留装载时的旧值以便在锁内
/// 识别其间发生的其他确认或恢复；仅对未变化的同一物品撤去档位去重位。
Future<void> compensateAckFailure(StorageService service, String itemId) async {
  await revokeAllBucketBits(
    StorageAlertStorage(service, background: true),
    itemId,
  );
}

/// 写 `ackAt`（**物品级**；台账保留 —— 物品仍在，只是不再提醒）。
///
/// ⚠️ 与 L1 `ackAt` 口径一致：写**本地日零点**的毫秒数。
/// 返回 true = 已写入并落盘。
Future<bool> writeAckToService(StorageService service, String itemId) =>
    service.commitBackgroundAlerts(() async {
      final db = getDB();
      if (db == null) return false;
      final items = db['items'];
      if (items is! List) return false;
      final now = coreNow();
      final stamp = DateTime(
        now.year,
        now.month,
        now.day,
      ).millisecondsSinceEpoch;
      var changed = false;
      for (final raw in items) {
        if (raw is! Map) continue;
        if ('${raw['id'] ?? ''}' != itemId) continue;
        raw['ackAt'] = stamp;
        changed = true;
        break;
      }
      return changed;
    }, itemId: itemId);

/// 后台 isolate 的**headless 扫描**（与前台同一套编排层逻辑）。
///
/// ⚠️ **批 9 S4**：扫描入口扩展为「expiry 编排 + todo 对账」两段（§3.2——
///   扫描角色降级为恢复/对账通道：顺延挂起态再评估、漏发补偿检查）。
///   expiry 段失败不阻断 todo 段（两段互相独立、各自如实报）。
/// ⚠️ **P1-C（PA-2B 步骤 5）**：末尾再加第三段「定时任务到期检查」
///   （[runScheduledTaskDueSegment]）——定时任务没有自己的调度器，触发源 ②
///   每日定时点 / ③ 周期兜底就是本入口；三段互相独立、各自吞错。
Future<void> runHeadlessScan() async {
  final session = (await bootstrapStorage()).backgroundSession;
  if (session == null) throw StateError('存储尚未就绪');
  final service = session.service;
  final gateway = NotificationService();
  await gateway.init();
  final prefs = await loadNotifyPrefs();
  final settingsPrefs = await _loadSettingsPrefs();
  final orchestrator = AlertOrchestrator(
    storage: StorageAlertStorage(service, background: true),
    gateway: gateway,
    prefs: prefs,
  );
  final db = getDB();
  try {
    await orchestrator.scan(
      settings: buildBackgroundRuntimeSettings(
        db: db,
        dndStart: settingsPrefs?.getString(SettingsPrefKeys.dndStart),
        dndEnd: settingsPrefs?.getString(SettingsPrefKeys.dndEnd),
        canScheduleExact: await gateway.canScheduleExact(),
      ),
      foreground: false,
    );
  } on Object {
    // expiry 段失败 → 如实继续 todo 段（不互相吞）。
  }
  await runTodoReconcileSegment(session: session, settingsPrefs: settingsPrefs);
  await syncHabitReminders(session.service.habitsStore);
  // P1-C（PA-2B 步骤 5）：**定时任务到期检查**段——扫描是定时任务的触发源
  //   ②（每日定时点）③（周期兜底），与 todo 段同一自举会话、互不阻断
  //   （段内自成 try/catch，失败留给下一次扫描）。
  await runScheduledTaskDueSegment(
    session: session,
    gateway: gateway,
    settingsPrefs: settingsPrefs,
  );
}

/// **todo 对账段**（扫描入口的 S4 增量；复用已自举的会话，不二次 bootstrap）。
///
/// ⚠️ Q4 兜底路线的承接点：headless alarm 回调超时 / 未登记回调句柄时，
///   deferred / publishFailed 等挂起态由本段再评估（扫描 = 恢复对账通道）。
Future<void> runTodoReconcileSegment({
  required StorageSession session,
  SettingsPrefs? settingsPrefs,
}) async {
  try {
    final zone = await buildDeviceReminderZone();
    final deps = await buildSessionTodoAlarmDeps(session: session, zone: zone);
    final reconciler = RecoveryReconciler(deps: deps);
    await reconciler.reconcile(source: 'scan');
  } on Object {
    // todo 段失败 → 如实吞掉（下一次扫描 / alarm 触发再对账；不假报）。
  }
}

/// **定时任务到期检查段**（P1-C · PA-2B 步骤 5；扫描入口的第三段）。
///
/// ⚠️ 形态照 [runTodoReconcileSegment]：复用已自举的 [session] 与已读到的
///   `settingsPrefs`，**不二次 bootstrap**（后台 isolate 自建存储会话、扫完即弃、
///   不引用主 isolate 单例——文件头纪律）；本函数**不标**
///   `@pragma('vm:entry-point')`（那是给 Workmanager 回调直达的顶层入口的）。
/// ⚠️ 业务全在 [ScheduledTaskEngine]（`notify/scheduled_task_engine.dart`）里，
///   本函数只装配依赖 + 吞错：失败如实留给下一次扫描，**不阻断**前面的
///   expiry 段与 todo 段（本段排在它们之后，且异常不出本函数）。
///
/// [run] = 单测观测 / 故障注入缝（不传 = 真跑到期检查）。
Future<void> runScheduledTaskDueSegment({
  required StorageSession session,
  required NotifyGateway gateway,
  SettingsPrefs? settingsPrefs,
  ReminderZone? zone,
  int Function()? nowMs,
  Future<void> Function(ScheduledTaskEngine engine)? run,
}) async {
  try {
    final engine = await buildScheduledTaskEngine(
      session: session,
      gateway: gateway,
      settingsPrefs: settingsPrefs,
      zone: zone,
      nowMs: nowMs,
    );
    if (run != null) {
      await run(engine);
      return;
    }
    await engine.runDueTasks();
  } on Object {
    // 定时任务段失败 → 如实吞掉（下一次扫描 / 下一次进入前台再试；不假报已执行）。
  }
}

/// 后台 isolate 的**运行时设置**（**纯函数**；便于单测 · C-B6-03）。
///
/// ⚠️ 阈值走**与前台 `SettingsStore` 同一闭集校验**（脏值 → 默认 7；不与前台分叉）。
NotifyRuntimeSettings buildBackgroundRuntimeSettings({
  required Map<String, dynamic>? db,
  required String? dndStart,
  required String? dndEnd,
  required bool canScheduleExact,
}) {
  return NotifyRuntimeSettings(
    notifyEnabled: db?['notify'] != false,
    dndEnabled: db?['dnd'] == true,
    dndStartMinute: dndStartMinuteOf(dndStart),
    dndEndMinute: dndEndMinuteOf(dndEnd),
    thresholdDays: resolveExpiryThreshold(db?['threshold']),
    canScheduleExact: canScheduleExact,
  );
}

/// 后台 isolate 的**设置侧轻偏好**（免打扰时段；读不出来 → null → 用默认值）。
Future<SettingsPrefs?> _loadSettingsPrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return SharedSettingsPrefs(prefs);
  } on Object {
    return null;
  }
}

/// 注册两个周期任务（**每日定时点** + **周期兜底**），并续排仪式晨 / 晚闹钟。
///
/// ⚠️ 排不上**不阻断启动**（回落前台扫描；不报错）。
Future<void> registerScanTasks() async {
  try {
    await Workmanager().initialize(notifyCallbackDispatcher);
    unawaited(syncReviewWork());
    unawaited(registerLocalOutreach().catchError((Object _) {}));
    await Workmanager().registerPeriodicTask(
      kDailyScanTaskName,
      kDailyScanTaskName,
      frequency: const Duration(hours: 24),
      initialDelay: _untilNextDailyPoint(),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
    await Workmanager().registerPeriodicTask(
      kFallbackScanTaskName,
      kFallbackScanTaskName,
      frequency: const Duration(hours: kFallbackScanHours),
      initialDelay: const Duration(minutes: 30),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  } on Object {
    // 排程失败 → 如实降级（前台扫描仍在）。
  }
  // PA-2A 步骤 6：每日规划仪式的晨 / 晚闹钟（一次性、不跨重启）随应用启动的
  //   排程入口续排——时刻读轻偏好（用户改后按新值重排）。它**不是**扫描任务：
  //   既有触发源没有仪式相位，仪式自己有两条闹钟（`daily_ritual_trigger.dart`）。
  try {
    await scheduleDailyRitualAlarms(bridge: MethodChannelTodoAlarmBridge());
  } on Object {
    // 排不上 → 如实降级（应用内晨间卡仍在；到点 / 开机对账 / 下次启动续排）。
  }
}

/// 到下一个每日定时点的时长（**本地时区**）。
Duration _untilNextDailyPoint() {
  final now = DateTime.now();
  var next = DateTime(
    now.year,
    now.month,
    now.day,
    kDailyScanHour,
    kDailyScanMinute,
  );
  if (!next.isAfter(now)) {
    next = DateTime(
      now.year,
      now.month,
      now.day + 1,
      kDailyScanHour,
      kDailyScanMinute,
    );
  }
  return next.difference(now);
}
