// ============================================================================
// notify/schedule_reminder.dart —— 日程提醒的**规划 + 排程**（P1-1）
// ----------------------------------------------------------------------------
// 【复用口径】
//   · 规划 = 待办提醒的同一份五模式规划器（[planTodoReminder]）：日程事件
//     按「下一场发生日 + 开始时刻」映射为 [ReminderTaskSpec]（截止 = 开始；
//     全天事件 = 仅日期任务，隐含截止 D 23:59）；DND / gap / overlap /
//     过点不排与待办**同一口径**，不另算第二套数字；
//   · 排程 = 同一条原生 alarm 桥（[TodoAlarmGateway]）：载荷 `todoId` 用
//     `schedule:<eventId>` 命名空间（与待办 `todo-alarm|` / `todo-notify|`
//     值域隔离；requestCode 由桥内同一哈希算）；
//   · 发布 = 发布门的日程分支（`publish_gate.dart`）：重读权威库 →
//     [evaluatePublishGate] 同一裁决 → 认领标记在事件自身的
//     `lastRemindedAtMs` 上（与待办提醒账的 `consumed` 同义）；
//   · 触发源 = 与待办同一批：日程写信号（changeSignal schedule 域）+
//     应用启动 / 回前台（ReminderEngineHandle）+ 周期扫描对账段
//     （headless 分发非 alarm 源）。
//
// 【纪律】
//   · 本文件不跑门、不写账——只算计划 + 调桥排程（效果在门里）；
//   · 排程失败不反推业务失败（写成功已是事实；下次任意日程写入 / 启动
//     对账会补齐排程，幂等）；
//   · 删事件不逐条撤闹钟：残留闹钟触发时门按「事件已不在库」判 drop
//     （与待办删除后残留闹钟同一处置），不产生误提醒。
// ============================================================================

import '../agent/persisted_data.dart' show StorageSession;
import '../agent/schedule_rules.dart' show scheduleNextOccurrence;
import '../core_logic/todo/todo.dart' show todoNormalizeReminder;
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/storage_service.dart' show ScheduleStore;
import 'reminder_planner.dart';
import 'todo_alarm_bridge.dart';

/// 日程闹钟载荷的事件身份（`schedule:<eventId>`；与待办 id 值域隔离）。
String scheduleAlarmIdOf(String eventId) => 'schedule:$eventId';

/// 是否日程闹钟载荷。
bool isScheduleAlarmId(String? todoId) =>
    todoId != null && todoId.startsWith('schedule:');

/// 从载荷身份取事件 id（非日程载荷 → null，不猜）。
String? scheduleEventIdOf(String? todoId) {
  if (!isScheduleAlarmId(todoId)) return null;
  final id = todoId!.substring('schedule:'.length);
  return id.isEmpty ? null : id;
}

/// 规划一场日程事件的提醒（**纯函数**；确定性层的唯一入口）。
///
/// ⚠️ `reminder == null`（未配置）→ `none`（不排程）；过期的单场（下一场
///   不存在）→ `none`；重复事件只规划**下一场**（过期场次不追发）。
ReminderPlan planScheduleReminder({
  required ScheduleEvent event,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
  required int nowMs,
}) {
  final todayKey = zone.decompose(nowMs).dateKey;
  final occurrence = _nextOccurrence(event, todayKey);
  final normalized = todoNormalizeReminder(event.reminder);
  final config = normalized == null ? null : _configSpecOf(normalized);
  return planTodoReminder(
    task: ReminderTaskSpec(
      dueDate: occurrence,
      dueTime: event.startTime,
      reminder: config,
    ),
    settings: settings,
    zone: zone,
    nowMs: nowMs,
  );
}

/// 下一场发生日（读侧投影口径；与 `schedule_rules.dart` 同一份实现，
/// 本文件不另算第二套发生逻辑）。
String? _nextOccurrence(ScheduleEvent event, String fromDate) =>
    scheduleNextOccurrence(event, fromDate);

ReminderConfigSpec _configSpecOf(Map<String, dynamic> normalized) {
  final customAt = normalized['customAt'];
  return ReminderConfigSpec(
    mode: normalized['mode']! as String,
    offset: normalized['offset'] as String?,
    customDateKey: customAt is Map ? customAt['dateKey'] as String? : null,
    customTime: customAt is Map ? customAt['time'] as String? : null,
    sound: normalized['sound']! as String,
  );
}

/// 日程提醒排程同步（全量重排；幂等：计划没变就不动桥）。
class ScheduleReminderSync {
  /// 构造同步器。
  const ScheduleReminderSync();

  /// 全量同步：读当前日程库 → 逐场规划 → 排 / 撤闹钟。
  ///
  /// 返回排上的场次数（失败不抛：排程失败不反推业务失败，见文件头纪律）。
  Future<int> syncAll({
    required StorageSession session,
    required ReminderZone zone,
    required ReminderGlobalSettings Function() settings,
    required TodoAlarmGateway bridge,
    int Function()? nowMs,
  }) async {
    final store = session.service.scheduleStore;
    final read = await store.loadState();
    if (ScheduleStore.isReadError(read.state)) return 0;
    final now = nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final global = settings();
    var scheduled = 0;
    for (final event in read.events) {
      try {
        final plan = planScheduleReminder(
          event: event,
          settings: global,
          zone: zone,
          nowMs: now,
        );
        final alarmId = scheduleAlarmIdOf(event.id);
        if (plan.state == 'scheduled' && plan.basePointEpoch != null) {
          final ok = await bridge.schedule(
            TodoAlarmPayload(
              source: 'alarm',
              todoId: alarmId,
              deadlineRevision: event.updatedAt,
              generation: 0,
            ),
            plan.basePointEpoch!,
          );
          if (ok) scheduled += 1;
        } else if (plan.state == 'deferred' && plan.deferredToEpoch != null) {
          final ok = await bridge.schedule(
            TodoAlarmPayload(
              source: 'alarm',
              todoId: alarmId,
              deadlineRevision: event.updatedAt,
              generation: 0,
            ),
            plan.deferredToEpoch!,
          );
          if (ok) scheduled += 1;
        } else {
          // ⚠️ none / unplanned / timeNeedsConfirmation → 撤掉旧排程
          //   （改期 / 关闭提醒 / 过点后不再响；删除事件的残留闹钟由门判 drop）。
          await bridge.cancel(alarmId);
        }
      } on Object {
        // 单场排程失败不阻断其他场（失败不假报成功：计数只计排上的）。
        continue;
      }
    }
    return scheduled;
  }
}
