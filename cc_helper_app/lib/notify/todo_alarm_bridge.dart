// ============================================================================
// notify/todo_alarm_bridge.dart —— todo 提醒的**自建原生 alarm 桥**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.2（选型论证：
//       插件 zonedSchedule 直发无业务门 → 不可用；周期扫描凑分钟 → 不可用；
//       自建 MethodChannel + AlarmManager + 自有 receiver + headless Dart 回调）
//       + §9 Q4（headless onReceive ~10 秒边界；兜底 = receiver 只做最小标记、
//         重活交 workmanager 短任务——本期以每日/6h 扫描的 todo 对账段兜底）
//       + §9 Q9（插件 boot receiver 只重排它缓存的 expiry 排程，todo 不进
//         插件缓存 → 双恢复器互不干扰；S4 联调验证）。
//
// 【职责】
//   · Dart → 原生：`schedule(id, at, exact, payload)` / `cancel(id)` /
//     `canScheduleExactAlarms` / `configure`（登记 headless 回调句柄）；
//   · 原生 → Dart：alarm 触发 / boot / 时间时区变化 / exact 恢复 →
//     receiver 启 headless 引擎跑 [todoAlarmHeadlessEntry] → 本 isolate 经
//     `cc_helper/alarm_bg` 收一次 `run`（载荷）→ 路由到发布门或恢复对账。
//
// 【纪律】
//   · **失败不假报**：桥调用失败（未挂 handler / 平台异常）→ false；
//     排程调用失败由 Commander 回退账态（§3.3 第 5 步「不冒称已排」）；
//   · **alarm id 与 expiry 通知 id 命名空间隔离**（§4.1）：FNV-1a 31 位、
//     输入串带 `todo-alarm|` 前缀（expiry 是 `$itemId#${bucket}`）；
//   · **载荷最小化**（§3.6）：只带 `{todoId, deadlineRevision, generation,
//     source}`，标题等可变内容**不进载荷**，权威以重读库为准；
//   · `@pragma('vm:entry-point')` 必须标（release 裁剪会删入口）。
//
// 【PA-2A 步骤 6 · 只借通道的例外】每日规划仪式的闹钟（`ritual:<phase>`）
//   复用本文件的原生 alarm 桥保准点，但在 `runTodoAlarmDispatch` 里**先于
//   发布门**分流到 `daily_ritual_trigger.dart`：不进待办提醒账、不过八关
//   （八关绑定 deadlineRevision / generation / 待办对象，仪式不适用）。
//   对账段顺带续排仪式闹钟（一次性、不跨重启）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:shared_preferences/shared_preferences.dart';

import '../agent/persisted_data.dart' show StorageSession;
import '../bootstrap.dart';
import '../core_logic/core/core.dart';
import '../settings/settings_store.dart';
import 'habit_reminder.dart' show runHabitReminderAlarm, syncHabitReminders;
import 'daily_ritual_trigger.dart'
    show
        DailyRitualAlarmDeps,
        isDailyRitualAlarmId,
        runDailyRitualAlarm,
        scheduleDailyRitualAlarms;
import 'dnd_window.dart';
import 'publish_gate.dart';
import 'recovery_reconciler.dart';
import 'reminder_planner.dart';
import 'reminder_zone_tz.dart';
import 'schedule_reminder.dart';
import 'todo_reminder_publisher.dart';

/// 原生桥的**前台通道名**（与 Kotlin `TodoAlarmNative.CHANNEL_ALARM` 一致）。
const MethodChannel kTodoAlarmChannel = MethodChannel('cc_helper/alarm');

/// 保存前只查询权限。由用户决定何时进入系统设置。
Future<String?> managedAlarmError({
  required Object? channel,
  required Object? mode,
}) async {
  if (channel != 'alarm' || mode == 'off') return null;
  try {
    if (await kTodoAlarmChannel.invokeMethod<bool>('canScheduleExactAlarms') ==
        false) {
      return '请先在系统设置中允许 CC Helper 使用闹钟和提醒权限。';
    }
    if (await kTodoAlarmChannel.invokeMethod<bool>('canShowRing') == false) {
      return '请先在系统设置中开启 CC Helper 的通知权限，并允许闹钟响铃通知。';
    }
  } on MissingPluginException {
    return null;
  } on Exception {
    return '无法检查闹钟权限，请稍后重试。';
  }
  return null;
}

/// headless 通道名（与 Kotlin `TodoAlarmNative.CHANNEL_BG` 一致）。
const MethodChannel kTodoAlarmBackgroundChannel = MethodChannel(
  'cc_helper/alarm_bg',
);

/// 触发源闭集（与原生 receiver 写入的 `source` 逐字一致）。
const List<String> kTodoAlarmSources = <String>[
  'alarm', // 闹钟触发（发布门路径）
  'boot', // 开机完成（对账）
  'system', // 时间 / 时区 / 日期变化（对账）
  'permission', // exact 权限恢复（对账）
  'scan', // 周期扫描的 todo 对账段（对账）
  'appStart', // 应用启动 / 回前台（对账）
  'backup', // 备份恢复后的对账（C 类；ledger 仅参考）
];

/// FNV-1a 31 位稳定哈希（**与 expiry 的 `notificationIdFor` 同算法、不同输入
///   域**——前缀 `todo-alarm|` 保证命名空间隔离）。
int _fnv1a31(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// todo 闹钟的**原生 requestCode / PendingIntent id**（按 todoId 稳定；
/// `FLAG_UPDATE_CURRENT` 重排同 id 覆盖旧闹钟，`cancel` 按 id 撤）。
int todoAlarmRequestCode(String todoId) => _fnv1a31('todo-alarm|$todoId');

/// todo 通知 id（S4 最小发布口用；`todo-notify|` 前缀与 expiry 隔离）。
int todoNotificationIdFor(String todoId) => _fnv1a31('todo-notify|$todoId');

/// todo **组摘要**通知 id（批 9 S5；`todo-notify-summary|` 前缀——与子项
///   `todo-notify|` 及 expiry 三方值域隔离，§4.1）。
int todoGroupSummaryNotificationId() => _fnv1a31('todo-notify-summary|group');

// ---------------------------------------------------------------------------
// 载荷（§3.6 最小化；编码/解码唯一出口）
// ---------------------------------------------------------------------------

/// 一次触发回调的**最小载荷**。
class TodoAlarmPayload {
  /// 构造载荷。
  const TodoAlarmPayload({
    required this.source,
    this.todoId,
    this.deadlineRevision,
    this.generation,
    this.event,
    this.dateKey,
    this.habitId,
    this.reminderMinute,
    this.ringing = false,
  });

  /// 触发源（[kTodoAlarmSources] 闭集）。
  final String source;

  /// 待办 id（alarm 源必带；对账源可空 = 全量）。
  final String? todoId;

  /// 业务截止版本（alarm 源必带）。
  final int? deadlineRevision;

  /// 技术代（alarm 源必带）。
  final int? generation;

  /// system 源的细分事件（`timeSet` / `timezoneChanged` / `dateChanged`）。
  final String? event;

  /// PA-2A 步骤 6：仪式闹钟（`ritual:<phase>`）所服务的本地自然日——到点时
  /// 判断「这条闹钟还是不是当日的」（草稿仅当日有效，不补推）。
  /// 待办 / 日程闹钟**不带**（它们的当日性由账与版本号把关）。
  final String? dateKey;

  /// 习惯提醒所指向的习惯 id（仅习惯提醒填充）。
  final String? habitId;

  /// 习惯提醒时刻，表示本地零点起的分钟数（仅习惯提醒填充）。
  final int? reminderMinute;

  /// 到点通过系统精确闹钟唤醒应用。
  final bool ringing;

  /// 编码为 JSON 串（原生 Intent extra 与 headless 通道共用同一格式）。
  String encode() => jsonEncode(<String, Object?>{
    'source': source,
    if (todoId != null) 'todoId': todoId,
    if (deadlineRevision != null) 'deadlineRevision': deadlineRevision,
    if (generation != null) 'generation': generation,
    if (event != null) 'event': event,
    if (dateKey != null) 'dateKey': dateKey,
    if (habitId != null) 'habitId': habitId,
    if (reminderMinute != null) 'reminderMinute': reminderMinute,
    if (ringing) 'ringing': true,
  });

  /// 从 JSON 串解码（不认识 / 缺 source → null，不猜）。
  static TodoAlarmPayload? tryDecode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final source = decoded['source'];
      if (source is! String || !kTodoAlarmSources.contains(source)) return null;
      int? intOf(Object? v) => v is num && v.isFinite ? v.toInt() : null;
      return TodoAlarmPayload(
        source: source,
        todoId: decoded['todoId'] is String
            ? decoded['todoId'] as String
            : null,
        deadlineRevision: intOf(decoded['deadlineRevision']),
        generation: intOf(decoded['generation']),
        event: decoded['event'] is String ? decoded['event'] as String : null,
        dateKey: decoded['dateKey'] is String
            ? decoded['dateKey'] as String
            : null,
        habitId: decoded['habitId'] is String
            ? decoded['habitId'] as String
            : null,
        reminderMinute: intOf(decoded['reminderMinute']),
        ringing: decoded['ringing'] == true,
      );
    } on Object {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// 网关接口（Commander / Gate / Reconciler 只认这一层，单测用 fake 替身）
// ---------------------------------------------------------------------------

/// 原生 alarm 桥的**能力口**（同 `NotifyGateway` 纪律：平台能力不裸露）。
abstract class TodoAlarmGateway {
  /// 是否具备 exact 闹钟能力（`canScheduleExactAlarms`；读不出来 = false）。
  Future<bool> canScheduleExact();

  /// [timedTodo] 标记指定时刻的待办通知，供系统选择调度方式。
  Future<bool> schedule(
    TodoAlarmPayload payload,
    int atMs, {
    bool? exact,
    bool timedTodo = false,
  });

  /// 撤掉一条待办的闹钟（按 todoId 稳定 id；幂等）。
  Future<bool> cancel(String todoId);

  /// 登记 headless 回调句柄（一次性；原生侧落 SharedPreferences）。
  ///
  /// ⚠️ receiver 只有拿到句柄才能启动 headless 引擎；没登记 → 触发只会
  ///   走周期扫描的 todo 对账段兜底（§9 Q4）。
  Future<bool> configure(int callbackHandle);
}

/// 区分本次实际登记结果与权限检查。旧版通道的 true 只表示已受理。
enum AlarmReceipt {
  /// 系统已接受精确排程。
  exact('最近一次已精确排程。'),

  /// 普通通知已按近似时刻登记。
  approximate('最近一次为近似排程，提醒可能延迟。'),

  /// 系统未接受本次排程。
  failed('最近一次排程失败，请检查系统权限并重试。'),

  /// 兼容仅返回成功标志的旧通道。
  accepted('最近一次已登记，精度未知。');

  const AlarmReceipt(this.label);

  /// 设置页的最近一次排程提示。
  final String label;

  /// 解析原生回执，未知值不代表成功。
  static AlarmReceipt? parse(Object? value) => switch (value) {
    'exact' => exact,
    'approximate' => approximate,
    'failed' || false => failed,
    true => accepted,
    _ => null,
  };
}

/// 生产实现（MethodChannel `cc_helper/alarm`）。
class MethodChannelTodoAlarmBridge implements TodoAlarmGateway {
  /// 对照当前记录，撤掉已删除记录和旧版本的响铃或稍后提醒。
  Future<void> syncRevisions(String method, Map<String, int> records) async {
    try {
      await kTodoAlarmChannel.invokeMethod(method, {'records': records});
    } on Object {
      // 不阻断同批其他排程。下次全量同步会重新核对。
    }
  }

  @override
  Future<bool> canScheduleExact() async {
    try {
      final ok = await kTodoAlarmChannel.invokeMethod('canScheduleExactAlarms');
      return ok == true;
    } on Object {
      return false;
    }
  }

  /// 跨前后台读取最近一笔登记结果。
  Future<AlarmReceipt?> lastScheduleResult() async {
    try {
      return AlarmReceipt.parse(
        await kTodoAlarmChannel.invokeMethod('lastScheduleResult'),
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> schedule(
    TodoAlarmPayload payload,
    int atMs, {
    bool? exact,
    bool timedTodo = false,
  }) async =>
      await scheduleWithReceipt(
        payload,
        atMs,
        exact: exact,
        timedTodo: timedTodo,
      ) !=
      AlarmReceipt.failed;

  /// 返回本次实际提交方式，权限检查结果仅决定优先尝试的方式。
  Future<AlarmReceipt> scheduleWithReceipt(
    TodoAlarmPayload payload,
    int atMs, {
    bool? exact,
    bool timedTodo = false,
  }) async {
    try {
      final granted = exact ?? await canScheduleExact();
      final ok = await kTodoAlarmChannel.invokeMethod(
        'schedule',
        <String, Object?>{
          'id': todoAlarmRequestCode(payload.todoId ?? ''),
          'at': atMs,
          'exact': granted,
          if (granted && timedTodo) 'timedTodo': true,
          'payload': payload.encode(),
        },
      );
      return AlarmReceipt.parse(ok) ?? AlarmReceipt.failed;
    } on Object {
      return AlarmReceipt.failed;
    }
  }

  @override
  Future<bool> cancel(String todoId) async {
    try {
      final ok = await kTodoAlarmChannel.invokeMethod(
        'cancel',
        <String, Object?>{'id': todoAlarmRequestCode(todoId)},
      );
      return ok == true;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> configure(int callbackHandle) async {
    try {
      final ok = await kTodoAlarmChannel.invokeMethod(
        'configure',
        <String, Object?>{'handle': callbackHandle},
      );
      return ok == true;
    } on Object {
      return false;
    }
  }
}

// ---------------------------------------------------------------------------
// headless 分发入口（原生 receiver 启动的后台 isolate 从这里进来）
// ---------------------------------------------------------------------------

/// 引擎依赖束（**可注入**：单测用 FakeRawStore 会话 + fake 桥 + fake 发布口）。
class TodoAlarmDeps {
  /// 构造依赖束。
  const TodoAlarmDeps({
    required this.session,
    required this.zone,
    required this.settings,
    required this.bridge,
    required this.publisher,
    this.now,
  });

  /// 存储会话（headless 自举；与 `runHeadlessScan` 同款纪律——扫完即弃）。
  final StorageSession session;

  /// 当前时区（已解析；设备 zone 或注入的确定 zone）。
  final ReminderZone zone;

  /// 全局提醒设置提供者（**函数**：DND 开关/时段可在运行期变化，读时现取）。
  final ReminderGlobalSettings Function() settings;

  /// 原生 alarm 桥。
  final TodoAlarmGateway bridge;

  /// todo 提醒发布口。
  final TodoReminderPublishPort publisher;

  /// 受控时钟（null = 真实时钟；单测注入）。
  final DateTime Function()? now;

  /// 当前毫秒（真实时钟或注入时钟）。
  int nowMs() => (now ?? coreNow)().millisecondsSinceEpoch;
}

/// 设置侧轻偏好（读不出来 → null → 默认 22:00–08:00；后台同款降级纪律）。
Future<SettingsPrefs?> loadTodoSettingsPrefs() async {
  try {
    return SharedSettingsPrefs(await SharedPreferences.getInstance());
  } on Object {
    return null;
  }
}

/// 以**已装载**的会话构建依赖束（引擎安装路径；不二次自举存储——
/// 主 isolate 的会话只有一份，重复 bootstrap 会另起一条写队列）。
///
/// ⚠️ **批 9 S5**：发布口换成 [GroupedTodoReminderPublisher]（三渠道分组
///   实现，§4.1）——端口不变，门与账不动（S4 交付面的「单点替换位」）。
Future<TodoAlarmDeps> buildSessionTodoAlarmDeps({
  required StorageSession session,
  required ReminderZone zone,
}) async {
  final settingsPrefs = await loadTodoSettingsPrefs();
  return TodoAlarmDeps(
    session: session,
    zone: zone,
    settings: () => buildTodoReminderSettings(settingsPrefs),
    bridge: MethodChannelTodoAlarmBridge(),
    publisher: GroupedTodoReminderPublisher(prefs: settingsPrefs),
  );
}

/// 生产依赖束（headless 分发的自举路径；**任一步失败 → 返回 null**，
/// 调用方如实跳过本次分发，不假报已处理）。
Future<TodoAlarmDeps?> buildDefaultTodoAlarmDeps() async {
  try {
    final boot = await bootstrapStorage();
    if (boot.waitingForStorage) return null;
    final zone = await buildDeviceReminderZone();
    return await buildSessionTodoAlarmDeps(session: boot.session, zone: zone);
  } on Object {
    return null;
  }
}

/// 全局提醒设置（**读时现取**：db 的 DND 开关 + 设置侧轻偏好的时段）。
ReminderGlobalSettings buildTodoReminderSettings(SettingsPrefs? prefs) {
  var dndEnabled = false;
  try {
    dndEnabled = getDB()?['dnd'] == true;
  } on Object {
    dndEnabled = false;
  }
  return ReminderGlobalSettings(
    dndEnabled: dndEnabled,
    dndStartMinute: dndStartMinuteOf(
      prefs?.getString(SettingsPrefKeys.dndStart),
    ),
    dndEndMinute: dndEndMinuteOf(prefs?.getString(SettingsPrefKeys.dndEnd)),
  );
}

/// **headless 回调入口**（原生 receiver 经 callbackHandle 启动的 isolate）。
///
/// ⚠️ headless isolate **没有引擎默认绑定** → 必须先 `ensureInitialized`
///   （否则 setMethodCallHandler 断言炸掉，载荷永远收不到）。
/// ⚠️ 只登记 `run` 处理器并回一声 ready；重活等原生把载荷送进来再跑
///   （先送后登记的消息会静默丢——workmanager issue 738 同款教训）。
@pragma('vm:entry-point')
void todoAlarmHeadlessEntry() {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = kTodoAlarmBackgroundChannel;
  channel.setMethodCallHandler((call) async {
    if (call.method != 'run') {
      throw MissingPluginException(
        'todo-alarm bg: unknown method ${call.method}',
      );
    }
    final raw = call.arguments is Map ? call.arguments['payload'] : null;
    final payload = raw is String ? TodoAlarmPayload.tryDecode(raw) : null;
    if (payload == null) {
      return <String, Object?>{'ok': false, 'reason': 'payload_invalid'};
    }
    return runTodoAlarmDispatch(payload);
  });
  // 告知原生：处理器已就位，可以送载荷了（不 await——native 侧等这条调用回）。
  unawaited(channel.invokeMethod('ready').catchError((Object _) {}));
}

/// **触发分发**（alarm → 发布门；其余 → 恢复对账；§3.2 / §3.4）。
///
/// 返回报告 Map（`ok` / `actions` / `reason` / `failures`），
/// 业务结果以库内账为准。
///
/// [ritualDeps] = 每日规划仪式到点处理的依赖束（PA-2A 步骤 6；不传 = 生产
/// 口径，复用本次分发已自举的 [deps] 的会话与桥，不二次自举存储）。
Future<Map<String, Object?>> runTodoAlarmDispatch(
  TodoAlarmPayload payload, {
  TodoAlarmDeps? deps,
  DailyRitualAlarmDeps? ritualDeps,
}) async {
  final resolved = deps ?? await buildDefaultTodoAlarmDeps();
  if (resolved == null) {
    return <String, Object?>{'ok': false, 'reason': 'deps_unavailable'};
  }
  try {
    await resolved.publisher.ensureReady();
    if (payload.source == 'alarm') {
      if (payload.habitId != null) {
        return await runHabitReminderAlarm(payload, resolved);
      }
      // PA-2A 步骤 6：仪式闹钟（`ritual:<phase>`）在发布门**之前**分流——仪式
      //   不进待办提醒账、不过八关（八关绑定 deadlineRevision / generation /
      //   待办对象，仪式不适用）；发布仍走 NotifyGateway 既有通道。
      if (isDailyRitualAlarmId(payload.todoId)) {
        return await runDailyRitualAlarm(
          payload,
          alarmDeps: resolved,
          ritualDeps: ritualDeps,
        );
      }
      final gate = TodoPublishGate(resolved);
      final outcome = await gate.handleCallback(payload);
      if (isScheduleAlarmId(payload.todoId) &&
          outcome.verdict != 'defer' &&
          outcome.verdict != 'reconcile') {
        await const ScheduleReminderSync().syncNext(resolved, payload.todoId!);
      }
      return <String, Object?>{
        'ok': true,
        'source': payload.source,
        'verdict': outcome.verdict,
        'reason': outcome.reason,
      };
    }
    final reconciler = RecoveryReconciler(deps: resolved);
    final source = kTodoAlarmSources.contains(payload.source)
        ? payload.source
        : 'scan';
    final report = await reconciler.reconcile(
      source: source,
      todoId: payload.todoId,
      event: payload.event,
    );
    // P1-1：开机 / 时间时区变化 / 周期扫描的对账段同样重排日程闹钟
    //   （原生 alarm 不跨重启；失败不反推本次分发结果）。
    try {
      await const ScheduleReminderSync().syncAll(
        session: resolved.session,
        zone: resolved.zone,
        settings: resolved.settings,
        bridge: resolved.bridge,
        nowMs: resolved.nowMs,
      );
    } on Object {
      // 兜底失败不反推（下次任意日程写入 / 启动对账会补齐排程）。
    }
    // PA-2A 步骤 6：同一对账段顺带续排每日规划仪式的晨 / 晚闹钟（一次性、
    //   不跨重启；时刻读轻偏好。失败不反推本次分发结果）。
    try {
      await scheduleDailyRitualAlarms(
        bridge: resolved.bridge,
        clock: resolved.now,
      );
    } on Object {
      // 兜底失败不反推（下次到点 / 启动 / 开机对账会补齐）。
    }
    try {
      await syncHabitReminders(
        resolved.session.service.habitsStore,
        bridge: resolved.bridge,
        clock: resolved.now,
      );
    } on Object {
      // 习惯重排失败不影响其他对账结果，下次启动或扫描会重试。
    }
    // 按 actions 下标关联失败项，不把待办编号或内容带入后台报告。
    final failures = [
      for (final (index, entry) in report.entries.indexed)
        if (entry.bridgeOk == false ||
            entry.bridgeReason == 'bridgeReceiptSaveFailed' ||
            const {
              'readFailed',
              'saveFailed',
              'ledgerReadFailed',
              'ledgerSaveFailed',
              'busy',
            }.contains(entry.reason))
          <String, Object?>{
            'index': index,
            'reason': entry.bridgeReason ?? entry.reason,
            'bridgeOk': ?entry.bridgeOk,
            'deadlineRevision': ?entry.deadlineRevision,
            'generation': ?entry.generation,
            'plannedAtEpoch': ?entry.plannedAtEpoch,
          },
    ];
    return <String, Object?>{
      'ok': failures.isEmpty,
      'source': source,
      'actions': report.entries.map((e) => e.action).toList(),
      if (failures.isNotEmpty) ...{
        'reason': failures.first['reason'],
        'failures': failures,
      },
    };
  } on Object catch (error) {
    // 后台任何异常 → 如实回 false（不假报已处理；扫描兜底会再对账）。
    return <String, Object?>{'ok': false, 'reason': 'dispatch_failed: $error'};
  }
}
