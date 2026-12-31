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
//   · 按事件版本同步撤销已删除或变更的闹钟。触发时再次检查事件和版本。
// ============================================================================

import 'dart:async' show Completer, unawaited;

import '../agent/date_utils.dart' show parseIsoDate, formatIsoDate, addDays;
import '../agent/persisted_data.dart' show StorageSession;
import '../agent/schedule_rules.dart' show scheduleNextOccurrence;
import '../core_logic/todo/todo.dart' show todoNormalizeReminder;
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/raw_store.dart' show sameRaw;
import '../storage/storage_service.dart' show ScheduleReadResult, ScheduleStore;
import 'reminder_batch.dart';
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
  String? occurrenceDate,
}) {
  final todayKey = occurrenceDate ?? zone.decompose(nowMs).dateKey;
  final occurrence = _nextOccurrence(event, todayKey);
  final normalized = todoNormalizeReminder(
    event.reminder,
    legacyDefaultMode: 'atDeadline',
  );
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
    ringing: normalized['channel'] == 'alarm',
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

  /// 后台发布后只重排本次触发的重复事件，避免影响同时到点的其他事件。
  Future<void> syncNext(TodoAlarmDeps deps, String alarmId) async {
    final store = deps.session.service.scheduleStore;
    final read = await store.loadState();
    if (ScheduleStore.isReadError(read.state)) return;
    for (final event in read.events) {
      if (scheduleAlarmIdOf(event.id) != alarmId ||
          event.repeat == null ||
          event.repeat == 'none')
        continue;
      final round = _nextRound();
      _inFlight.add(round);
      try {
        await _syncEvent(
          store,
          event,
          deps.zone,
          deps.settings,
          deps.bridge,
          deps.nowMs,
          round: round,
        );
      } finally {
        _leave(round);
      }
    }
  }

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
    // 批次号在读库前取：后开始的批次号更大。同版事件已由更大批次成功处理过时，
    // 旧批次走到这条事件就跳过（见 [_syncEvent]）。
    final round = _nextRound();
    _inFlight.add(round);
    try {
      final store = session.service.scheduleStore;
      final batch = ReminderBatch<ScheduleReadResult>(
        store.rawStore,
        ScheduleStore.scheduleKey,
        store.loadState,
        const ScheduleReadResult(state: 'ioError', events: []),
      );
      final read = await batch.read();
      if (ScheduleStore.isReadError(read.state)) return 0;
      if (bridge is MethodChannelTodoAlarmBridge) {
        await bridge.syncRevisions('syncSchedules', {
          for (final event in read.events)
            todoAlarmRequestCode(scheduleAlarmIdOf(event.id)).toString():
                event.reminder?['channel'] == 'alarm' &&
                    event.reminder?['mode'] != 'off'
                ? event.updatedAt
                : -1,
        });
      }
      var scheduled = 0;
      for (final event in read.events) {
        try {
          if (await _syncEvent(
            store,
            event,
            zone,
            settings,
            bridge,
            nowMs,
            batch: batch,
            round: round,
          )) {
            scheduled++;
          }
        } on Object {
          // 单场排程失败不阻断其他场（失败不假报成功：计数只计排上的）。
          continue;
        }
      }
      return scheduled;
    } finally {
      _leave(round);
    }
  }

  /// 发布门已裁定的顺延目标只适用于该版事件。与全量同步共用同一串行段，
  /// 版本已变或设备未排上时返回 false，纠正后的新目标不算旧回调排程成功。
  /// 顺延取自己的批次号：它晚于在它之前开始的同步批次，那些批次随后走到
  /// 同一版事件时不再重算。
  Future<bool> scheduleDeferral({
    required TodoAlarmDeps deps,
    required ScheduleEvent expected,
    required int target,
  }) async {
    final round = _nextRound();
    _inFlight.add(round);
    try {
      return await _syncEvent(
        deps.session.service.scheduleStore,
        expected,
        deps.zone,
        deps.settings,
        deps.bridge,
        deps.nowMs,
        deferredTarget: target,
        round: round,
      );
    } finally {
      _leave(round);
    }
  }

  // 不同批次可以并行推进不同事件。同一 id 的设备动作串行，不占用存储队列。
  static final _tails = <String, Future<void>>{};

  // 同步批次的先后：每轮全量同步、每次发布门顺延各取一个只增的批次号。
  static int _rounds = 0;
  static int _nextRound() => ++_rounds;

  // 仍在途的批次号。登记只对更早的批次有意义：没有更早的批次会再走到某条事件
  // 时，它的登记随即释放，长期运行不随处理过的事件数累积。
  static final _inFlight = <int>{};

  // 各事件最近一次**成功**的设备动作所属的批次与事件版本。重复恢复同一版日程时
  // 事件内容相等，认不出较旧的批次；逐事件重取的当前时间又可能已过基础点，旧批次
  // 会按过点撤掉新批次排好的顺延闹钟。排桥或撤桥失败不登记，也不覆盖此前成功的
  // 记录：设备上可能没有闹钟，要让更早的批次接手重排。
  static final _settled = <String, ({int round, int updatedAt})>{};

  /// 观测用：此刻登记着的事件数。没有批次在途时恒为 0。
  static int get settledCount => _settled.length;

  // 设备动作成功后立即登记：随后的复读失败时，更早的批次也认得出这一笔。
  // 只往更新的批次覆盖、不回退；事件已删除则移除。
  static void _settle(String id, ScheduleEvent? event, int round, bool acted) {
    if (!acted) return;
    final settled = _settled[id];
    if (event == null) {
      _settled.remove(id);
    } else if (settled == null || settled.round <= round) {
      _settled[id] = (round: round, updatedAt: event.updatedAt);
    }
  }

  // 批次结束：不会再到任何事件的批次留下的登记没有读者了。
  static void _leave(int round) {
    _inFlight.remove(round);
    if (_inFlight.isEmpty) {
      _settled.clear();
      return;
    }
    var oldest = _inFlight.first;
    for (final one in _inFlight) {
      if (one < oldest) oldest = one;
    }
    _settled.removeWhere((_, record) => record.round <= oldest);
  }

  Future<bool> _syncEvent(
    ScheduleStore store,
    ScheduleEvent expected,
    ReminderZone zone,
    ReminderGlobalSettings Function() settings,
    TodoAlarmGateway bridge,
    int Function()? nowMs, {
    int? deferredTarget,
    ReminderBatch<ScheduleReadResult>? batch,
    required int round,
  }) async {
    final id = expected.id;
    final alarmId = scheduleAlarmIdOf(id);
    final previous = _tails[id];
    final done = Completer<void>();
    _tails[id] = done.future;
    Future<ScheduleEvent?> current() async {
      final read = await (batch?.read() ?? store.loadState());
      if (ScheduleStore.isReadError(read.state)) {
        throw StateError('scheduleReadFailed');
      }
      final index = read.positions[id];
      return index == null ? null : read.events[index];
    }

    try {
      if (previous != null) await previous;
      var event = await current();
      // 排队或读取权限期间可能已恢复了新版。连同 updatedAt 一并核验。
      if (!sameRaw(event?.toMap(), expected.toMap())) return false;
      // 同一版事件已由更新的批次处理过：旧批次跳过，不按自己较晚的到达时刻
      // 重算。发布门裁定的顺延是对桥的纠正，不受此限。
      if (deferredTarget == null) {
        final settled = _settled[id];
        if (settled != null &&
            settled.round > round &&
            settled.updatedAt == expected.updatedAt) {
          return false;
        }
      }
      var initial = true;
      while (true) {
        // 回调已过基础点，首轮只能用发布门算出的顺延时间。改期后按新事件重算。
        String? day;
        var target = initial ? deferredTarget : null;
        if (target == null && event != null) {
          final now = nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
          final prefs = settings();
          day = _nextOccurrence(event, zone.decompose(now).dateKey);
          var plan = planScheduleReminder(
            event: event,
            settings: prefs,
            zone: zone,
            nowMs: now,
          );
          // 到点校验必须仍然看到本场。只有重新排程时才前进到下一场。
          // 最大提前量七天，最多检查今天到第八天。
          for (
            var i = 0;
            i < 8 &&
                day != null &&
                plan.state == 'unplanned' &&
                plan.mode != 'custom';
            i++
          ) {
            day = _nextOccurrence(
              event,
              formatIsoDate(addDays(parseIsoDate(day)!, 1)),
            );
            if (day == null) break;
            plan = planScheduleReminder(
              event: event,
              settings: prefs,
              zone: zone,
              nowMs: now,
              occurrenceDate: day,
            );
          }
          target = switch (plan.state) {
            'scheduled' => plan.basePointEpoch,
            'deferred' => plan.deferredToEpoch,
            _ => null,
          };
        }
        var scheduled = false;
        var acted = false;
        if (target == null || event == null) {
          acted = await bridge.cancel(alarmId);
        } else {
          scheduled = await bridge.schedule(
            TodoAlarmPayload(
              source: 'alarm',
              todoId: alarmId,
              dateKey: day,
              ringing: event.reminder?['channel'] == 'alarm',
              deadlineRevision: event.updatedAt,
              generation: 0,
            ),
            target,
          );
          acted = scheduled;
        }
        _settle(id, event, round, acted);
        // 跨过另一引擎提交的设备动作也要纠正。删除则撤桥，改期则按最新事件重算。
        final live = await current();
        if (sameRaw(live?.toMap(), event?.toMap())) {
          return scheduled && (initial || deferredTarget == null);
        }
        initial = false;
        event = live;
      }
    } on StateError {
      // 重读失败时无法确认事件版本，既不按删除撤桥，也不报告旧排程成功。
      return false;
    } finally {
      if (identical(_tails[id], done.future)) unawaited(_tails.remove(id));
      done.complete();
    }
  }
}
