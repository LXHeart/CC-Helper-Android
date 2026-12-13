// ============================================================================
// notify/daily_ritual_trigger.dart —— 每日规划仪式的**排程与推送**（PA-2A 步骤 6）
// ----------------------------------------------------------------------------
// 依据：工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 6、§4 测试 6、§5 纪律 #4 / #12 / #13、§7 验收 #1 / #5、
//       §8 风险 3 / 8；设计
//       docs/android/requirements/personal-agent-design-2026-12-10.md
//       第二章 §3.1（触发时间 / 触发条件 / 频控 / 开关）与 §3.2（草稿当日有效）。
//
// 【为什么要有本文件】既有触发源没有仪式相位：
//   · `notify/reminder_scheduler.dart` 是签名级 stub（`abstract class
//     ReminderScheduler`，无实现可挂）；
//   · 真实的每日定时点是 `notify/background_scan.dart` 的 `registerScanTasks`
//     （每日 08:05 + 6h 兜底）——晨 07:30 早于它、晚 20:00 不在任何相位。
//   → 仪式**自己注册晨 / 晚两条闹钟**（工单推荐：复用 `todo_alarm_bridge` 的
//     AlarmManager 通道）。这是对「每日定时点」触发源结构的新增扩展，既有三
//     触发源的行为不变。
//
// 【「不另起管线」的豁免边界】**只有排程是仪式自己的**：
//   · 排程（本文件）：仪式的两条闹钟、到点分流、续排；
//   · 发布：仍走 `NotifyGateway` / `NotificationService` 既有通道；
//   · 草稿与频控：步骤 5 的 `LocalDailyRitualBuilder` / `DailyRitualFrequency`
//     （晨 / 晚各一枚键，键 = 本地日）；
//   · **不进待办提醒账与发布门**：`publish_gate.dart` 的八关绑定
//     deadlineRevision / generation / 待办对象，仪式不适用 → 仪式闹钟在
//     `runTodoAlarmDispatch` 里**先于发布门**分流，不落任何账。
//
// 【续排点】（闹钟是一次性的、不跨重启 → 每次都重排下一条）
//   ① 应用启动：`background_scan.dart` 的 `registerScanTasks`；
//   ② 开机 / 时间时区变化 / exact 权限恢复：`runTodoAlarmDispatch` 的对账段；
//   ③ 每次到点：[runDailyRitualAlarm] **先续排再处理**（headless 约 9 秒预算，
//      先续排保证链条不断）；
//   ④ 设置改动：步骤 7 调 [scheduleDailyRitualAlarms] 按新值重排。
//   ⚠️ workmanager 周期扫描的后台引擎**不挂** `cc_helper/alarm` 通道
//   （`attachAlarmChannel` 只在 MainActivity 与 `TodoAlarmNative.startHeadless`
//   里调用）→ 不拿扫描段当续排点（在那里排只会得到 false）。
//
// 【到点裁决】（顺序固定；只有最后一关会推送）
//   开关关             → skipDisabled（晨晚整段跳过，不写频控键）
//   闹钟已不是当日的   → skipExpired（草稿仅当日有效，不补推）
//   该相位当日已呈现过 → skipAlreadySent（每自然日一次）
//   此刻仍落免打扰窗   → deferDnd（不推、不消费频控键，顺延到窗口结束）
//   全空（晨：三域皆空；晚：无当日记录与到期项）→ skipQuiet
//   其余               → push
//
// 【免打扰语义】（工单 §8 风险 3 拍板）
//   · 判定读**同一** `db['dnd']` 开关（`core_logic/core/core.dart` 的
//     `coreInDnd` 同源）与设置页窗口（`notify/dnd_window.dart` 解析）——两者
//     经 `buildTodoReminderSettings` 一处读出；免打扰默认关 → 原时刻排程；
//   · **排程期顺延**：目标时刻落窗 → 该次闹钟直接排到窗口结束后的下一时刻，
//     频控键不当场消费；不依赖待办发布门的 defer 机制；
//   · 到点时再复核一次（排程之后用户才开免打扰 / 改窗口的陈旧闹钟）：此刻
//     仍落窗 → 不推、不消费、顺延到窗口结束后再响；
//   · 应用内的对话晨间卡不受免打扰限制（应用内可见，不是通知）。
//
// 【呈现与消费的先后】**呈现成功才消费频控键**（与待办发布门「认领在前」
//   相反）：仪式没有恢复对账通道——推送没发出去（通知权限被拒 / 平台失败）
//   时不消费，当日首次进对话的晨间卡仍是应用内入口，也不谎称「已通知」。
//
// 【通知落点】载荷走 `NotifyGateway.show` 的既有编码
//   （`expiry-alert|<itemId>|<dateKey>|<bucket>`），`itemId` = 闹钟身份
//   `ritual:<phase>`；解析只有 [DailyRitualPushPayload.tryParse] 一处。
//   ⚠️ 通知沿用到期提醒渠道与「知道了」动作（既有通道的既有形态，本步不扩
//   渠道）；点通知落「今日规划」页的深链归步骤 8。
// ============================================================================

import '../agent/daily_ritual.dart'
    show
        DailyRitual,
        DailyRitualBuilder,
        DailyRitualFrequency,
        DailyRitualPhase,
        DailyRitualPrefKeys,
        DailyRitualSettings,
        LocalDailyRitualBuilder;
import '../agent/data_repositories.dart' show ToolServices;
import '../agent/date_utils.dart' show todayIso;
import '../agent/persisted_data.dart' show buildPersistedToolServices;
import '../settings/settings_store.dart'
    show MemorySettingsPrefs, SettingsPrefs, SharedSettingsPrefs;
import 'alert_payload_codec.dart' show AlertPayloadCodec;
import 'dnd_window.dart' show kDefaultDndEndMinute, kDefaultDndStartMinute;
import 'notification_service.dart' show NotificationService;
import 'notify_gateway.dart' show NotifyGateway;
import 'reminder_planner.dart' show ReminderGlobalSettings;
import 'reminder_scheduler.dart'
    show AlertBucket, AlertPayload, isWithinDndWindow;
import 'todo_alarm_bridge.dart'
    show
        TodoAlarmDeps,
        TodoAlarmGateway,
        TodoAlarmPayload,
        buildDefaultTodoAlarmDeps,
        buildTodoReminderSettings,
        loadTodoSettingsPrefs;

// ---------------------------------------------------------------------------
// 一、闹钟身份与通知载荷
// ---------------------------------------------------------------------------

/// 仪式闹钟身份的前缀（`ritual:`）——与待办 id、日程提醒的 `schedule:` 值域
/// 隔离（物品 id 是 `it_…`，通知 `itemId` 也不会撞）。
const String kDailyRitualAlarmPrefix = 'ritual:';

/// 某相位的仪式闹钟身份（`ritual:morning` / `ritual:evening`）。
///
/// 一物三用、值域隔离：原生闹钟的稳定 id 输入（经 `todoAlarmRequestCode`
/// 哈希）、仪式推送通知的 `itemId`（通知 id 由它哈希）、到点分流时的识别串。
String dailyRitualAlarmId(DailyRitualPhase phase) =>
    '$kDailyRitualAlarmPrefix${phase.name}';

/// 是否仪式闹钟的身份（只看前缀；相位是否认识另见 [dailyRitualPhaseOf]）。
bool isDailyRitualAlarmId(String? alarmId) =>
    alarmId != null && alarmId.startsWith(kDailyRitualAlarmPrefix);

/// 从身份取相位（不是仪式闹钟 / 相位名不认识 → null，不猜）。
DailyRitualPhase? dailyRitualPhaseOf(String? alarmId) {
  if (alarmId == null || !alarmId.startsWith(kDailyRitualAlarmPrefix)) {
    return null;
  }
  final name = alarmId.substring(kDailyRitualAlarmPrefix.length);
  for (final phase in DailyRitualPhase.values) {
    if (phase.name == name) return phase;
  }
  return null;
}

/// 仪式推送通知的载荷（点击落点用；**只带定位所需的最小信息**）。
class DailyRitualPushPayload {
  /// 构造。
  const DailyRitualPushPayload({required this.phase, required this.dateKey});

  /// 相位。
  final DailyRitualPhase phase;

  /// 这次仪式所在的本地自然日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 从通知载荷串解析（不是仪式推送 → null，不猜）。
  ///
  /// 与 [dailyRitualPushOf] 写进通知的串同形（`NotifyGateway.show` 的既有
  /// 编码：`expiry-alert|ritual:<phase>|<dateKey>|<bucket>`）。
  static DailyRitualPushPayload? tryParse(String? raw) {
    final decoded = AlertPayloadCodec.decode(raw);
    if (decoded == null) return null;
    final phase = dailyRitualPhaseOf(decoded.itemId);
    if (phase == null) return null;
    return DailyRitualPushPayload(phase: phase, dateKey: decoded.dateKey);
  }
}

// ---------------------------------------------------------------------------
// 二、免打扰窗口（与设置页、待办发布门同源）
// ---------------------------------------------------------------------------

/// 仪式用的免打扰窗口（**值对象**：开关 + 设置页可配置的起止时刻）。
class RitualDndWindow {
  /// 构造窗口。
  const RitualDndWindow({
    required this.enabled,
    required this.startMinute,
    required this.endMinute,
  });

  /// 由全局提醒设置取（开关 = `db['dnd']`，时段 = 设置页轻偏好——与待办
  /// 发布门、后台扫描读同一份）。
  factory RitualDndWindow.of(ReminderGlobalSettings settings) {
    return RitualDndWindow(
      enabled: settings.dndEnabled,
      startMinute: settings.dndStartMinute,
      endMinute: settings.dndEndMinute,
    );
  }

  /// 免打扰关（默认态：`db['dnd'] != true`；起止按默认 22:00–08:00 占位）。
  static const RitualDndWindow off = RitualDndWindow(
    enabled: false,
    startMinute: kDefaultDndStartMinute,
    endMinute: kDefaultDndEndMinute,
  );

  /// 免打扰是否开着（信封 `db['dnd']`，与 `coreInDnd` 同一来源）。
  final bool enabled;

  /// 窗口开始（相对 00:00 的分钟数）。
  final int startMinute;

  /// 窗口结束（相对 00:00 的分钟数；跨午夜窗口的结束小于开始）。
  final int endMinute;

  /// 是否跨午夜窗口（开始晚于结束）。
  bool get crossesMidnight => startMinute > endMinute;

  /// 某一刻（相对 00:00 的分钟数）是否落窗（半开区间；关 = 恒不落窗）。
  bool contains(int minuteOfDay) {
    return isWithinDndWindow(
      enabled: enabled,
      startMinute: startMinute,
      endMinute: endMinute,
      nowMinute: minuteOfDay,
    );
  }
}

// ---------------------------------------------------------------------------
// 三、排程期顺延（纯函数）
// ---------------------------------------------------------------------------

/// [day] 所在本地日（偏移 [dayOffset] 天）的 `HH:mm` 墙钟时刻。
///
/// 用日历构造而不是「目标时刻 + 时长」：免打扰窗口跨夏令时切换时顺延后的
/// 时刻仍是墙钟上的 `HH:mm`。
DateTime _wallClockOf(DateTime day, int dayOffset, int minuteOfDay) {
  return DateTime(
    day.year,
    day.month,
    day.day + dayOffset,
    minuteOfDay ~/ 60,
    minuteOfDay % 60,
  );
}

/// 免打扰窗口在 [at] 之后的**结束时刻**（设备本地墙钟）。
///
/// [at] 不落窗、或算出的结束时刻不在 [at] 之后 → null（不编造假目标）。
DateTime? dailyRitualDndWindowEndAfter(DateTime at, RitualDndWindow dnd) {
  final local = at.toLocal();
  final minute = local.hour * 60 + local.minute;
  if (!dnd.contains(minute)) return null;
  // 跨午夜窗口的「晚上那一段」到次日才结束；「凌晨那一段」当天结束。
  final endsNextDay = dnd.crossesMidnight && minute >= dnd.startMinute;
  final end = _wallClockOf(local, endsNextDay ? 1 : 0, dnd.endMinute);
  return end.isAfter(local) ? end : null;
}

/// 一次仪式闹钟的**时刻计划**（纯计算结果）。
class DailyRitualAlarmTiming {
  /// 构造。
  const DailyRitualAlarmTiming({
    required this.targetAt,
    required this.alarmAt,
    required this.deferredByDnd,
  });

  /// 目标时刻（设置里的推送时刻，**未顺延**）；它所在的本地日就是这条闹钟
  /// 所服务的自然日。
  final DateTime targetAt;

  /// 闹钟时刻（目标时刻落免打扰窗 = 已顺延到窗口结束后的下一时刻）。
  final DateTime alarmAt;

  /// 是否因免打扰顺延。
  final bool deferredByDnd;
}

/// 算某相位**下一次**仪式闹钟的时刻（纯函数；设备本地墙钟）。
///
/// · 下一个目标时刻 = 严格晚于 [now] 的首个 `targetMinute` 所在时刻；
/// · 免打扰开且目标时刻落窗 → **排程期顺延**：闹钟直接排到窗口结束后的
///   下一时刻（工单 §3 步骤 6 拍板；不依赖待办发布门的 defer 机制）；
/// · 顺延落到次日也照排——到点时按「不是当日」处置（草稿仅当日有效，不补推）。
DailyRitualAlarmTiming planDailyRitualAlarm({
  required DateTime now,
  required int targetMinute,
  required RitualDndWindow dnd,
}) {
  final local = now.toLocal();
  var target = _wallClockOf(local, 0, targetMinute);
  if (!target.isAfter(local)) target = _wallClockOf(local, 1, targetMinute);
  final deferred = dailyRitualDndWindowEndAfter(target, dnd);
  return DailyRitualAlarmTiming(
    targetAt: target,
    alarmAt: deferred ?? target,
    deferredByDnd: deferred != null,
  );
}

/// 某相位的推送时刻（相对 00:00 的分钟数；读轻偏好解析后的设置）。
int dailyRitualTargetMinute(
  DailyRitualPhase phase,
  DailyRitualSettings settings,
) => switch (phase) {
  DailyRitualPhase.morning => settings.morningPushMinute,
  DailyRitualPhase.evening => settings.eveningPushMinute,
};

/// 仪式闹钟的载荷：身份 + 所服务的自然日。
///
/// **不带** `deadlineRevision` / `generation`（仪式不进待办提醒账与发布门）；
/// [dateKey] 供到点时判断「这条闹钟还是不是当日的」。
TodoAlarmPayload dailyRitualAlarmPayload(
  DailyRitualPhase phase, {
  required String dateKey,
}) => TodoAlarmPayload(
  source: 'alarm',
  todoId: dailyRitualAlarmId(phase),
  dateKey: dateKey,
);

// ---------------------------------------------------------------------------
// 四、到点裁决（纯决策）
// ---------------------------------------------------------------------------

/// 到点裁决的闭集（**稳定字符串**；回给原生的报告与测试断言都用它）。
abstract final class DailyRitualVerdict {
  /// 开关关：晨晚整段跳过（不推、不写频控键）。
  static const String skipDisabled = 'skipDisabled';

  /// 这条闹钟已不是当日的：草稿仅当日有效，不补推。
  static const String skipExpired = 'skipExpired';

  /// 该相位当日已呈现过（推送或对话卡）：每自然日一次。
  static const String skipAlreadySent = 'skipAlreadySent';

  /// 此刻仍落免打扰窗：不推、不消费频控键，本次顺延到窗口结束。
  static const String deferDnd = 'deferDnd';

  /// 全空：晨间三域皆空 / 晚间无当日记录与到期项 → 不推。
  static const String skipQuiet = 'skipQuiet';

  /// 推送。
  static const String push = 'push';
}

/// 出草稿**之前**的闸门（读库之前就能定的四关，顺序固定）。
///
/// 返回 null = 四关全过，可以出草稿；否则是 [DailyRitualVerdict] 里前四个
/// 之一。开关关排在最前：整段跳过，连频控都不读。
String? evaluateDailyRitualGate({
  required bool enabled,
  required bool expired,
  required bool alreadySent,
  required bool dndActiveNow,
}) {
  if (!enabled) return DailyRitualVerdict.skipDisabled;
  if (expired) return DailyRitualVerdict.skipExpired;
  if (alreadySent) return DailyRitualVerdict.skipAlreadySent;
  if (dndActiveNow) return DailyRitualVerdict.deferDnd;
  return null;
}

/// 出草稿**之后**的终裁：全空不推（晨间那种情况只在今日页显示一行）。
String evaluateDailyRitualPush({required bool quiet}) {
  return quiet ? DailyRitualVerdict.skipQuiet : DailyRitualVerdict.push;
}

// ---------------------------------------------------------------------------
// 五、推送文案与通知载荷
// ---------------------------------------------------------------------------

/// 仪式推送在既有通知通道里借用的档位（只用于算稳定的通知 id；仪式没有档位
/// 概念，固定取「今天」档——仪式只说今天的事）。
const AlertBucket kDailyRitualPushBucket = AlertBucket.zero;

/// 推送标题（晨间规划 / 晚间复盘）。
String dailyRitualPushTitle(DailyRitualPhase phase) => switch (phase) {
  DailyRitualPhase.morning => '晨间规划',
  DailyRitualPhase.evening => '晚间复盘',
};

/// 推送正文。
///
/// · 晨间 = 标题行整句（设计 §3.2，含日程 X / 待办 Y / 习惯 Z / 空闲 N 四数）；
/// · 晚间 = 复盘句（完成 A / 到期未完成 B）+ 体重 / 支出 / 习惯三句话事实
///   （步骤 3 的 `factLines`，每句一行）。
String dailyRitualPushBody(DailyRitual ritual) {
  final evening = ritual.evening;
  if (evening == null) return ritual.title;
  return <String>[
    ritual.title,
    for (final line in evening.factLines) line.text,
  ].join('\n');
}

/// 仪式推送的通知载荷（经 `NotifyGateway.show` 既有通道发出）。
AlertPayload dailyRitualPushOf(DailyRitual ritual) {
  return AlertPayload(
    itemId: dailyRitualAlarmId(ritual.phase),
    dateKey: ritual.dateKey,
    title: dailyRitualPushTitle(ritual.phase),
    body: dailyRitualPushBody(ritual),
    bucket: kDailyRitualPushBucket,
  );
}

/// 对话里晨间草稿卡所在条目的文本（**不含草稿内容**；卡片条目在消息流里
/// 只画卡片、不画这句）。
const String kDailyRitualChatEntryText = '今天的规划草稿在这儿了。';

// ---------------------------------------------------------------------------
// 六、呈现一次仪式（闸门 → 频控 → 草稿 → 全空判定 → 呈现 → 消费频控）
// ---------------------------------------------------------------------------

/// 一次到点 / 进对话的处理结果。
class DailyRitualTriggerOutcome {
  /// 构造。
  const DailyRitualTriggerOutcome({
    required this.phase,
    required this.dateKey,
    required this.verdict,
    this.presented = false,
    this.ritual,
  });

  /// 相位。
  final DailyRitualPhase phase;

  /// 「今天」（设备本地日；也是频控键）。
  final String dateKey;

  /// 裁决（[DailyRitualVerdict] 闭集之一）。
  final String verdict;

  /// 是否已呈现（只有 [DailyRitualVerdict.push] 且 [present] 回 true 时为
  /// true——此时频控键已消费）。
  final bool presented;

  /// 出过的草稿（出了才有；`skipQuiet` 时也带，供「只在今日页显示一行」用）。
  final DailyRitual? ritual;
}

/// 呈现一次仪式（**推送与对话卡共用的执行体**）。
///
/// 推送（headless 到点）与对话内的晨间卡都调它、读同一枚频控键 →
/// 「互不重复」：推送已发过就不出卡，出过卡就不再推。
///
/// · [enabled] / [expired] / [dndActiveNow] 由调用方按各自场景给（对话卡
///   不是通知：`expired` 与 `dndActiveNow` 都给 false）；
/// · [present] = 呈现动作，回 true 才算呈现成功；
/// · **呈现成功才** [DailyRitualBuilder.markSent]。
Future<DailyRitualTriggerOutcome> runDailyRitualOnce({
  required DailyRitualPhase phase,
  required DailyRitualBuilder builder,
  required bool enabled,
  required bool expired,
  required bool dndActiveNow,
  required Future<bool> Function(DailyRitual ritual) present,
  required DateTime Function() clock,
}) async {
  final dateKey = todayIso(clock().toLocal());
  DailyRitualTriggerOutcome of(
    String verdict, {
    DailyRitual? ritual,
    bool presented = false,
  }) {
    return DailyRitualTriggerOutcome(
      phase: phase,
      dateKey: dateKey,
      verdict: verdict,
      presented: presented,
      ritual: ritual,
    );
  }

  // 不必查频控的三关先过（开关 / 当日有效 / 免打扰）。
  final preGate = evaluateDailyRitualGate(
    enabled: enabled,
    expired: expired,
    alreadySent: false,
    dndActiveNow: dndActiveNow,
  );
  if (preGate != null) return of(preGate);
  final alreadySent = await builder.alreadySent(phase, dateKey);
  final gate = evaluateDailyRitualGate(
    enabled: enabled,
    expired: expired,
    alreadySent: alreadySent,
    dndActiveNow: dndActiveNow,
  );
  if (gate != null) return of(gate);
  final ritual = await builder.build(phase);
  final verdict = evaluateDailyRitualPush(quiet: ritual.quiet);
  if (verdict != DailyRitualVerdict.push) {
    return of(verdict, ritual: ritual);
  }
  final presented = await present(ritual);
  // 呈现成功才消费频控键（没发出去 → 不谎称「已通知」）。
  if (presented) await builder.markSent(phase, dateKey);
  return of(verdict, ritual: ritual, presented: presented);
}

// ---------------------------------------------------------------------------
// 七、排程（效果层）与生产排程入口
// ---------------------------------------------------------------------------

/// 一次重排里**一条**闹钟的结果。
class DailyRitualAlarmPlan {
  /// 构造。
  const DailyRitualAlarmPlan({
    required this.phase,
    required this.enabled,
    required this.ok,
    this.dateKey,
    this.timing,
  });

  /// 相位。
  final DailyRitualPhase phase;

  /// 开关开（= 排了一条）/ 关（= 撤了这条闹钟）。
  final bool enabled;

  /// 桥调用是否如实办妥（false = 没排上 / 没撤掉，**不假报**）。
  final bool ok;

  /// 这条闹钟所服务的本地自然日（开关开时有）。
  final String? dateKey;

  /// 时刻计划（开关开时有）。
  final DailyRitualAlarmTiming? timing;
}

/// 一次重排的报告（晨 / 晚两条各自的结果）。
class DailyRitualScheduleReport {
  /// 构造。
  const DailyRitualScheduleReport({
    required this.morning,
    required this.evening,
  });

  /// 晨间闹钟的结果。
  final DailyRitualAlarmPlan morning;

  /// 晚间闹钟的结果。
  final DailyRitualAlarmPlan evening;

  /// 两条都如实办妥（开 = 都排上；关 = 都撤掉）。
  bool get ok => morning.ok && evening.ok;
}

/// 仪式两条每日闹钟的排程器（幂等：同相位身份固定，重排即覆盖旧闹钟）。
class DailyRitualScheduler {
  /// 构造（[clock] = 受控时钟；不传 = 真实时钟）。
  DailyRitualScheduler({required this.bridge, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// 原生 alarm 桥。
  final TodoAlarmGateway bridge;

  final DateTime Function() _clock;

  /// 按当前设置重排两条闹钟（开关关 = 撤掉两条）。
  Future<DailyRitualScheduleReport> sync({
    required DailyRitualSettings settings,
    required RitualDndWindow dnd,
  }) async {
    if (!settings.enabled) {
      return DailyRitualScheduleReport(
        morning: await _disarm(DailyRitualPhase.morning),
        evening: await _disarm(DailyRitualPhase.evening),
      );
    }
    final now = _clock();
    return DailyRitualScheduleReport(
      morning: await _arm(
        DailyRitualPhase.morning,
        settings: settings,
        dnd: dnd,
        now: now,
      ),
      evening: await _arm(
        DailyRitualPhase.evening,
        settings: settings,
        dnd: dnd,
        now: now,
      ),
    );
  }

  Future<DailyRitualAlarmPlan> _arm(
    DailyRitualPhase phase, {
    required DailyRitualSettings settings,
    required RitualDndWindow dnd,
    required DateTime now,
  }) async {
    final timing = planDailyRitualAlarm(
      now: now,
      targetMinute: dailyRitualTargetMinute(phase, settings),
      dnd: dnd,
    );
    final dateKey = todayIso(timing.targetAt);
    final ok = await bridge.schedule(
      dailyRitualAlarmPayload(phase, dateKey: dateKey),
      timing.alarmAt.millisecondsSinceEpoch,
    );
    return DailyRitualAlarmPlan(
      phase: phase,
      enabled: true,
      ok: ok,
      dateKey: dateKey,
      timing: timing,
    );
  }

  Future<DailyRitualAlarmPlan> _disarm(DailyRitualPhase phase) async {
    final ok = await bridge.cancel(dailyRitualAlarmId(phase));
    return DailyRitualAlarmPlan(phase: phase, enabled: false, ok: ok);
  }
}

/// **仪式排程入口**（生产口径）。
///
/// 时刻读轻偏好（步骤 5 的键；未设置 / 非法回默认 `07:30` / `20:00`），免打扰
/// 读信封 `db['dnd']` 开关与设置页窗口（`buildTodoReminderSettings`，与待办
/// 提醒同一份）；开关关 = 撤掉两条闹钟。
///
/// 调用点：应用启动（`registerScanTasks`）、开机 / 时间变化的对账段、仪式
/// 到点续排、步骤 7 改时刻 / 开关后的重排。桥调用失败如实回 `ok == false`
/// （不假报已排）；轻偏好读不出来 → 按默认时刻排。
Future<DailyRitualScheduleReport> scheduleDailyRitualAlarms({
  required TodoAlarmGateway bridge,
  SettingsPrefs? prefs,
  DateTime Function()? clock,
}) async {
  final resolved = prefs ?? await loadTodoSettingsPrefs();
  return DailyRitualScheduler(bridge: bridge, clock: clock).sync(
    settings: loadDailyRitualSettings(resolved),
    dnd: RitualDndWindow.of(buildTodoReminderSettings(resolved)),
  );
}

// ---------------------------------------------------------------------------
// 八、到点处理（headless：先续排、再裁决推送）与生产依赖束
// ---------------------------------------------------------------------------

/// 到点触发的执行体（**推送路径**）：闸门 → 频控 → 出草稿 → 全空判定 →
/// 经既有通知通道发布 → 发布成功才消费频控键。
class DailyRitualTrigger {
  /// 构造（[settingsProvider] / [dndWindowProvider] 是**读时现取**的提供方：
  /// 免打扰与开关可在运行期变化；[clock] 不传 = 真实时钟）。
  DailyRitualTrigger({
    required this.builder,
    required this.gateway,
    required DailyRitualSettings Function() settingsProvider,
    required RitualDndWindow Function() dndWindowProvider,
    DateTime Function()? clock,
  }) : _settings = settingsProvider,
       _dndWindow = dndWindowProvider,
       _clock = clock ?? DateTime.now;

  /// 草稿生成器（步骤 5）。
  final DailyRitualBuilder builder;

  /// 既有通知通道。
  final NotifyGateway gateway;

  final DailyRitualSettings Function() _settings;

  final RitualDndWindow Function() _dndWindow;

  final DateTime Function() _clock;

  /// 处理一次到点（[armedDateKey] = 这条闹钟所服务的自然日）。
  Future<DailyRitualTriggerOutcome> fire(
    DailyRitualPhase phase, {
    required String armedDateKey,
  }) async {
    final now = _clock().toLocal();
    return runDailyRitualOnce(
      phase: phase,
      builder: builder,
      enabled: _settings().enabled,
      expired: armedDateKey != todayIso(now),
      // 到点复核：排程之后才开免打扰 / 改窗口的陈旧闹钟也顺延。
      dndActiveNow: _dndWindow().contains(now.hour * 60 + now.minute),
      present: (DailyRitual ritual) => gateway.show(dailyRitualPushOf(ritual)),
      clock: () => now,
    );
  }
}

/// 到点处理的依赖束（**可注入**：单测用 fake 桥 / fake 网关 / 内存偏好）。
class DailyRitualAlarmDeps {
  /// 构造。
  const DailyRitualAlarmDeps({
    required this.trigger,
    required this.bridge,
    required this.settings,
    required this.dndWindow,
    this.now,
  });

  /// 到点执行体。
  final DailyRitualTrigger trigger;

  /// 原生 alarm 桥（续排用）。
  final TodoAlarmGateway bridge;

  /// 当前仪式设置（开关 / 时刻）。
  final DailyRitualSettings Function() settings;

  /// 当前免打扰窗口。
  final RitualDndWindow Function() dndWindow;

  /// 受控时钟（null = 真实时钟；单测注入）。
  final DateTime Function()? now;

  /// 当前本地时刻（真实时钟或注入时钟）。
  DateTime nowTime() => (now ?? DateTime.now)().toLocal();
}

/// 以**已装载**的 alarm 依赖束构建仪式依赖束（生产口径；不二次自举存储）。
///
/// [prefs] / [gateway] / [services] 不传 = 生产实现（轻偏好、
/// `NotificationService`、持久化服务包）。
Future<DailyRitualAlarmDeps> buildSessionDailyRitualAlarmDeps({
  required TodoAlarmDeps alarmDeps,
  SettingsPrefs? prefs,
  NotifyGateway? gateway,
  ToolServices? services,
  DateTime Function()? clock,
}) async {
  final resolvedPrefs =
      prefs ?? await loadTodoSettingsPrefs() ?? MemorySettingsPrefs();
  final notify = gateway ?? NotificationService();
  await notify.init();
  DailyRitualSettings settings() => loadDailyRitualSettings(resolvedPrefs);
  RitualDndWindow dndWindow() => RitualDndWindow.of(alarmDeps.settings());
  return DailyRitualAlarmDeps(
    trigger: DailyRitualTrigger(
      builder: LocalDailyRitualBuilder(
        services:
            services ?? buildPersistedToolServices(session: alarmDeps.session),
        frequency: PrefsDailyRitualFrequency(resolvedPrefs),
        settingsProvider: settings,
        clock: clock,
      ),
      gateway: notify,
      settingsProvider: settings,
      dndWindowProvider: dndWindow,
      clock: clock,
    ),
    bridge: alarmDeps.bridge,
    settings: settings,
    dndWindow: dndWindow,
    now: clock,
  );
}

/// 生产依赖束（headless 到点的自举路径；**任一步失败 → 返回 null**，调用方
/// 如实跳过本次分发，不假报已处理）。
///
/// [alarmDeps] 不传 = 自举（`buildDefaultTodoAlarmDeps`）；调用方已经自举过
/// （`runTodoAlarmDispatch`）就把它传进来，**不二次自举存储**。
Future<DailyRitualAlarmDeps?> buildDefaultDailyRitualAlarmDeps({
  TodoAlarmDeps? alarmDeps,
  DateTime Function()? clock,
}) async {
  try {
    final resolved = alarmDeps ?? await buildDefaultTodoAlarmDeps();
    if (resolved == null) return null;
    return await buildSessionDailyRitualAlarmDeps(
      alarmDeps: resolved,
      clock: clock,
    );
  } on Object {
    return null;
  }
}

/// 仪式闹钟的**到点入口**（由 `runTodoAlarmDispatch` 在发布门之前分流到这里）。
///
/// 顺序：① **先续排**下一条（一次性闹钟：即使下面的处理超时被原生收尾，链条
/// 也不断）；② 本次到点的裁决与推送；③ 裁决为 `deferDnd`（此刻仍落免打扰窗）
/// 时，把这条闹钟顺延到窗口结束（同身份覆盖①排的下一条；频控键不消费）。
///
/// 返回报告 Map（`ok` / `verdict` / `published` / `rearmed`）——原生侧只用于
/// 日志，业务结果以频控键与通知为准。
Future<Map<String, Object?>> runDailyRitualAlarm(
  TodoAlarmPayload payload, {
  TodoAlarmDeps? alarmDeps,
  DailyRitualAlarmDeps? ritualDeps,
}) async {
  final phase = dailyRitualPhaseOf(payload.todoId);
  final armedDateKey = payload.dateKey;
  if (phase == null || armedDateKey == null || armedDateKey.isEmpty) {
    return <String, Object?>{'ok': false, 'reason': 'payload_invalid'};
  }
  final resolved =
      ritualDeps ??
      await buildDefaultDailyRitualAlarmDeps(alarmDeps: alarmDeps);
  if (resolved == null) {
    return <String, Object?>{'ok': false, 'reason': 'deps_unavailable'};
  }
  // ① 先续排。
  final rearmed = await _rearmDailyRitualAlarms(resolved);
  // ② 本次到点的裁决与推送。
  final DailyRitualTriggerOutcome outcome;
  try {
    outcome = await resolved.trigger.fire(phase, armedDateKey: armedDateKey);
  } on Object catch (error) {
    return <String, Object?>{
      'ok': false,
      'source': payload.source,
      'ritual': phase.name,
      'reason': 'ritual_dispatch_failed: $error',
      'rearmed': rearmed,
    };
  }
  final report = <String, Object?>{
    'ok': true,
    'source': payload.source,
    'ritual': phase.name,
    'verdict': outcome.verdict,
    'published': outcome.presented,
    'rearmed': rearmed,
  };
  if (outcome.verdict == DailyRitualVerdict.deferDnd) {
    // ③ 顺延到窗口结束（排不上 → 保留①排的下一条，今日这次不补推）。
    report['retried'] = await _retryAfterDndWindow(
      resolved,
      phase,
      armedDateKey,
    );
  }
  return report;
}

/// 续排两条仪式闹钟（失败如实 false：下次到点 / 启动 / 开机对账补齐）。
Future<bool> _rearmDailyRitualAlarms(DailyRitualAlarmDeps deps) async {
  try {
    final report = await DailyRitualScheduler(
      bridge: deps.bridge,
      clock: deps.nowTime,
    ).sync(settings: deps.settings(), dnd: deps.dndWindow());
    return report.ok;
  } on Object {
    return false;
  }
}

/// 把当前相位的闹钟顺延到免打扰窗口结束（[armedDateKey] 原样带上：到点若
/// 已不是当日，按过期处置、不补推）。
Future<bool> _retryAfterDndWindow(
  DailyRitualAlarmDeps deps,
  DailyRitualPhase phase,
  String armedDateKey,
) async {
  final target = dailyRitualDndWindowEndAfter(deps.nowTime(), deps.dndWindow());
  if (target == null) return false;
  try {
    return await deps.bridge.schedule(
      dailyRitualAlarmPayload(phase, dateKey: armedDateKey),
      target.millisecondsSinceEpoch,
    );
  } on Object {
    return false;
  }
}

// ---------------------------------------------------------------------------
// 九、轻偏好适配（设置读取 + 频控实现；步骤 7 复用，不要另写第二份键逻辑）
// ---------------------------------------------------------------------------

/// 由轻偏好读仪式设置（未设置 / 非法回默认；解析只在
/// `DailyRitualSettings.resolve` 一处）。
DailyRitualSettings loadDailyRitualSettings(SettingsPrefs? prefs) {
  return DailyRitualSettings.resolve(
    enabled: prefs?.getBool(DailyRitualPrefKeys.enabled),
    morningPushTime: prefs?.getString(DailyRitualPrefKeys.morningPushTime),
    eveningPushTime: prefs?.getString(DailyRitualPrefKeys.eveningPushTime),
    windowStart: prefs?.getString(DailyRitualPrefKeys.windowStart),
    windowEnd: prefs?.getString(DailyRitualPrefKeys.windowEnd),
  );
}

/// 仪式频控的**轻偏好实现**（晨 / 晚各一枚键，值 = 已发过的本地日）。
///
/// 同形 `SettingsBriefingFrequency`（`settings_store.dart`），多一步**读前
/// 刷新**：晨间推送跑在 headless isolate 里写频控日，常驻主 isolate 的
/// `shared_preferences` 缓存是 isolate 级的、不会自动更新 → 不刷新的话
/// 「推送已发过」之后进对话还会再出一次晨间卡（批 9 S5b · D-B9-01 同款）。
class PrefsDailyRitualFrequency implements DailyRitualFrequency {
  /// 构造（[prefs] = 轻偏好读写口；生产 = `SharedSettingsPrefs`）。
  const PrefsDailyRitualFrequency(this.prefs);

  /// 轻偏好。
  final SettingsPrefs prefs;

  static String _sentDateKeyOf(DailyRitualPhase phase) => switch (phase) {
    DailyRitualPhase.morning => DailyRitualPrefKeys.morningSentDate,
    DailyRitualPhase.evening => DailyRitualPrefKeys.eveningSentDate,
  };

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async {
    await _reloadFromPlatform(prefs);
    return prefs.getString(_sentDateKeyOf(phase)) == dateKey;
  }

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) {
    return prefs.setString(_sentDateKeyOf(phase), dateKey);
  }
}

/// 读前刷新 `shared_preferences` 的 isolate 级缓存（非共享偏好实现跳过；
/// 刷新失败不阻断：按当前缓存尽力而为，与可见通知台账同一降级纪律）。
Future<void> _reloadFromPlatform(SettingsPrefs prefs) async {
  if (prefs is! SharedSettingsPrefs) return;
  try {
    await prefs.prefs.reload();
  } on Object {
    // 刷新失败 → 沿用缓存值（至多多出一张对话卡，罕见且无害，同 C-B6-05）。
  }
}
