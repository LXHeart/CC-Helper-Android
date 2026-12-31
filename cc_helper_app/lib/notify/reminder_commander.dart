// ============================================================================
// notify/reminder_commander.dart —— 排程生命周期（批 9 S4 · §3.3）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.3（建立/不建立/
//       取消/重排）+ §2.2（账字段语义：deadlineRevision 业务版本 vs generation
//       技术代）+ §2.4（写成功后依次触发：变更信号 → 提醒重排钩子）。
//
// 【职责】
//   · 数据变更后（changeSignal.todo）对每条任务求**期望态**并落账/排桥：
//       `syncAll()` 是幂等全量重排——计划没变就不动（generation 不空转）；
//   · 取消路径：完成 / 删除 / 关闭提醒 / 改期 → 撤桥 + 账态如实流转
//     （PRO-AC-19/25/26/41）。
//
// 【与恢复对账的分工】
//   · 本层**只做计划态维护**：计划（基础点 / 顺延目标 / 窗）变了才重排；
//     「时间流逝导致的迟发/跳过/挂起」归 RecoveryReconciler（§3.4）——
//     同一任务不会因每分钟流逝被本层反复改账。
//   · generation 增量规则：只有「**排程目标真的变了**」才 +1（重排 +1，U11；
//     相同计划的重复 sync 不加——PRO-AC-22 重排不增加额度）。
//
// 【期望态矩阵】（plan 来自 S1 ReminderPlanner，唯一计算口径）
//   reminder=null            → 不建账不排程（迁移零追发，AD-029②）
//   plan none（off）         → 撤桥；未消费的活账 → canceled（PRO-AC-19/26）
//   plan unplanned（过点）   → 窗内活账（scheduled/deferred）保留给对账迟发
//                              （B04-5/C07-2）；终局撤桥保留原账；无账建 unplanned，
//                              超窗活账降为 unplanned（过点不排不补，U9）
//   plan timeNeedsConfirmation → 撤桥（无效排程不得站立）；账 → 挂起（U22）
//   plan deferred            → 账 deferred（顺延目标）+ 桥排顺延 alarm（U10）
//   plan scheduled           → 账 scheduled（plannedAt）+ 桥排基础点 alarm
//   已消费 / skipped / canceled → 账态保留，仅尽力撤残留桥（不复活，§3.4）
// ============================================================================

import 'dart:async' show Completer, unawaited;

import '../core_logic/todo/todo.dart';
import '../storage/raw_store.dart' show sameRaw;
import '../storage/storage_service.dart';

import 'package:flutter/foundation.dart' show debugPrint;

import 'reminder_batch.dart';
import 'reminder_planner.dart';
import 'reminder_zone_tz.dart';
import 'todo_alarm_bridge.dart';

// ---------------------------------------------------------------------------
// 任务 ↔ 规格提取（门 / 对账器共用；与 TodoCommands.planOf 同一形状口径）
// ---------------------------------------------------------------------------

/// 从库内任务 Map 提取规划规格（**已解析形态**；reminder=null → spec.reminder=null）。
ReminderTaskSpec reminderTaskSpecOf(Map<String, dynamic>? task) {
  if (task == null) {
    return const ReminderTaskSpec();
  }
  final reminderRaw = task['reminder'];
  final normalized = todoNormalizeReminder(reminderRaw);
  ReminderConfigSpec? config;
  int? occurrence;
  if (normalized != null) {
    final customAt = normalized['customAt'];
    config = ReminderConfigSpec(
      mode: normalized['mode']! as String,
      ringing: normalized['channel'] == 'alarm',
      offset: normalized['offset'] as String?,
      customDateKey: customAt is Map ? customAt['dateKey'] as String? : null,
      customTime: customAt is Map ? customAt['time'] as String? : null,
      sound: normalized['sound']! as String,
    );
    final occ = normalized['occurrence'];
    occurrence = occ is num && (occ == 1 || occ == 2) ? occ.toInt() : null;
  }
  return ReminderTaskSpec(
    dueDate: task['dueISO'] as String?,
    dueTime: task['dueTime'] as String?,
    reminder: config,
    occurrence: occurrence,
  );
}

/// 任务当前账（null = 无账）。
Map<String, dynamic>? ledgerOf(Map<String, dynamic>? task) {
  if (task == null) return null;
  return todoNormalizeLedger(task['ledger']);
}

/// 账 generation（缺 / 坏 → 0）。
int ledgerGenerationOf(Map<String, dynamic>? ledger) {
  final v = ledger?['generation'];
  return v is num && v.isFinite && v >= 0 ? v.toInt() : 0;
}

/// 账补丁合并（**唯一合并出口**：current 打上 patch → 归一化保形；
/// 结果不合法 → 返回 current 原样（不把账写坏））。
Map<String, dynamic>? mergeLedgerPatch(
  Map<String, dynamic>? current,
  Map<String, dynamic> patch,
) {
  final base = <String, dynamic>{
    ...?current,
    'generation': ledgerGenerationOf(current),
  };
  base.addAll(patch);
  return todoNormalizeLedger(base) ?? current;
}

/// 串行队列内改一条任务的账（patcher 给出**最终账**；null → 不写）。
///
/// ⚠️ 认领 / 挂起 / 跳过 / 发布态回写全部走这里（单写形状；§3.5 门 7 的
///   「队列内原子认领」靠 mutate 的串行临界段保证）。
/// ⚠️ 返回 mutate 结果（`ok`）——**认领方必须核对写盘成功**才继续发布
///   （认领没落盘就发布 = 下次触发重复发布；「最多一次」的落库前提）。
Future<Map<String, dynamic>> mutateTaskLedger(
  TodoStore store,
  String todoId,
  Map<String, dynamic>? Function(Map<String, dynamic>? current) patcher, {
  Map<String, dynamic>? expectedTask,
  bool acceptTerminalLedger = false,
  bool pendingAlarm = false,
  bool Function(TodoDelivery? delivery)? checkDelivery,
}) async {
  var staleTask = false;
  Map<String, dynamic>? observedTask;
  List<Map<String, dynamic>>? update(List<Map<String, dynamic>> tasks) {
    final idx = tasks.indexWhere((Map<String, dynamic> t) => t['id'] == todoId);
    if (idx < 0) return null;
    observedTask = tasks[idx];
    final current = ledgerOf(tasks[idx]);
    var changed = false;
    if (expectedTask != null && !sameReminderTask(tasks[idx], expectedTask)) {
      changed = true;
      // 只允许过点分支观察刚写回的终局，改期、完成和配置变更仍须拒绝。
      final terminalOnly =
          acceptTerminalLedger &&
          _terminal(current?['state']) &&
          sameReminderTask(tasks[idx], {...expectedTask, 'ledger': current});
      if (!terminalOnly) {
        staleTask = true;
        return null;
      }
    }
    final next = patcher(current);
    if (changed || identical(next, current)) {
      return null; // 无变化 → 不写（不发变更信号、不空转 generation）。
    }
    final updated = Map<String, dynamic>.of(tasks[idx]);
    updated['ledger'] = next;
    final list = List<Map<String, dynamic>>.of(tasks);
    observedTask = updated;
    list[idx] = updated;
    return list;
  }

  final result = checkDelivery == null && !pendingAlarm
      ? await store.mutate(update)
      : await store.mutateWithDeliveries((tasks, deliveries) {
          if (checkDelivery != null && !checkDelivery(deliveries[todoId])) {
            staleTask = true;
            return null;
          }
          return update(tasks);
        }, pendingAlarm: pendingAlarm ? todoId : null);
  return <String, dynamic>{
    ...result,
    if (staleTask) 'reason': 'staleTask',
    'observedTask': ?observedTask,
  };
}

bool _terminal(Object? state) =>
    state == 'consumed' || state == 'skipped' || state == 'canceled';

/// 比较会影响排程的业务输入（不含台账）。恢复对账在途时普通同步只保护与
/// 快照逐项相同的任务；阻塞期间改期、完成或新设提醒的任务不再属于旧快照的
/// 裁决对象，放行给普通同步。
bool sameReminderPlan(
  Map<String, dynamic> current,
  Map<String, dynamic> expected,
) {
  List<Object?> plan(Map<String, dynamic> task) => <Object?>[
    task['done'] == true,
    task['dueISO'],
    task['dueTime'],
    todoNormalizeDeadlineRevision(task['deadlineRevision']),
    todoNormalizeReminder(task['reminder']),
  ];
  return sameRaw(plan(current), plan(expected));
}

/// 比较会影响排程的完整输入与台账。校验在 mutate 的读改写事务内完成，
/// 不能让 syncAll 较早读到的快照覆盖后来改期、完成或已消费的事实。
bool sameReminderTask(
  Map<String, dynamic> current,
  Map<String, dynamic> expected,
) =>
    sameReminderPlan(current, expected) &&
    sameRaw(ledgerOf(current), ledgerOf(expected));

// ---------------------------------------------------------------------------
// 排程指挥器
// ---------------------------------------------------------------------------

/// 一次 sync 的**动作报告**（断言 / 日志用；decision ∈ commanderDecision 集）。
class CommanderEntry {
  /// 构造一条报告。
  const CommanderEntry({
    required this.todoId,
    required this.decision,
    this.reason,
    this.plannedAtEpoch,
    this.generation,
    this.bridgeOk,
  });

  /// 待办 id。
  final String todoId;

  /// 动作（`keep` / `schedule` / `deferSchedule` / `suspend` / `unplan` /
  /// `cancel` / `drop`）。
  final String decision;

  /// 说明（drop 原因等）。
  final String? reason;

  /// 本次排程目标（schedule / deferSchedule 有值）。
  final int? plannedAtEpoch;

  /// 原生排程或撤销是否已确认。无需处理的同计划为空。
  final bool? bridgeOk;

  /// 落账后的 generation。
  final int? generation;
}

/// todo 提醒排程指挥器（建立 / 取消 / 重排；门与账的字段唯一写入形状）。
class ReminderCommander {
  /// 构造（deps 与桥 / 门 / 对账器共享）。
  ReminderCommander(this._deps);

  final TodoAlarmDeps _deps;

  /// 消歧恢复的转对钩子（RecoveryReconciler 注入；null = 无恢复通道，
  /// 挂起任务保持挂起直到下一次对账——如实不动账）。
  void Function(String todoId)? recoveryHook;

  TodoStore get _store => _deps.session.service.todoStore;

  late final _batch = ReminderBatch<TodoReadResult>(
    _store.rawStore,
    TodoStore.todoKey,
    _store.loadState,
    const TodoReadResult(state: 'ioError', tasks: []),
  );

  /// 对账和原生桥复核共用同一版本的快照。
  Future<TodoReadResult> readSnapshot() => _batch.read();

  // 本 isolate 全部指挥器、发布门与对账器共享。只排桥动作，绝不占用写队列等桥。
  static final _tails = <String, Future<void>>{};
  static final _needsRefresh = <String>{};
  // 普通同步每个版本最多连续失败三次。开机、权限恢复等强制重挂依旧生效。
  static const _failureLimit = 3;

  /// 同 id 在执行前后核对业务版本和技术账。null 表示动作过期或不能确认版本。
  Future<bool?> guardedBridge(
    String id,
    Map<String, dynamic>? expected,
    Future<bool> Function() action, {
    bool? cancel,
    bool force = false,
    void Function(String reason)? onSkipped,
  }) async {
    final previous = _tails[id];
    final done = Completer<void>();
    _tails[id] = done.future;
    bool matches(Map<String, dynamic>? task) => expected == null
        ? task == null
        : task != null && sameReminderTask(task, expected);
    try {
      if (previous != null) await previous;
      final before = await readSnapshot();
      if (TodoStore.isReadError(before.state) || !matches(before.byId[id])) {
        return null;
      }
      // 同一任务排队后再检查最新回执，避免两个普通同步重复重试。
      final prior = before.alarms[id];
      final revision = todoNormalizeDeadlineRevision(
        expected?['deadlineRevision'],
      );
      final generation = ledgerGenerationOf(ledgerOf(expected));
      final same =
          prior != null &&
          prior.revision == revision &&
          prior.generation == generation &&
          prior.cancel == cancel;
      if (cancel != null && expected != null && !force) {
        if ((cancel && same && prior.confirmed) ||
            (!cancel && (!same || prior.confirmed))) {
          onSkipped?.call('samePlan');
          return true;
        }
        if (same && prior.failures >= _failureLimit) {
          onSkipped?.call('bridgeRetryLimit');
          return false;
        }
      }
      bool ok;
      try {
        ok = await action();
      } on Object {
        ok = false;
      }
      final after = await readSnapshot();
      if (TodoStore.isReadError(after.state)) return null;
      final live = after.byId[id];
      if (matches(live)) {
        // 新目标已带待确认标记。旧账或恢复包没有本机回执，重挂成功无需改写原库。
        if (cancel != null && expected != null && (!ok || prior != null)) {
          final receipt = (
            revision: revision,
            generation: generation,
            cancel: cancel,
            failures:
                (same && !prior.confirmed ? prior.failures : 0) + (ok ? 0 : 1),
            confirmed: ok,
          );
          if (receipt != prior &&
              !await _store.recordAlarmSync(
                id,
                receipt,
                previous: prior,
                matches: matches,
              )) {
            onSkipped?.call('bridgeReceiptSaveFailed');
          }
        }
        _needsRefresh.remove(id);
        return ok;
      }
      if (live != null &&
          live['done'] != true &&
          const {'scheduled', 'deferred'}.contains(ledgerOf(live)?['state'])) {
        _needsRefresh.add(id);
      }
      return null;
    } finally {
      final last = identical(_tails[id], done.future);
      if (last) unawaited(_tails.remove(id));
      done.complete();
      // 过期动作不能清掉补排义务。队尾释放本槽再同步，避免同 id 自等待。
      if (last && _needsRefresh.remove(id)) {
        final read = await readSnapshot();
        final live = read.byId[id];
        if (!TodoStore.isReadError(read.state) &&
            live != null &&
            live['done'] != true &&
            const {
              'scheduled',
              'deferred',
            }.contains(ledgerOf(live)?['state'])) {
          await syncTask(live, forceRearmBridge: true);
        }
      }
    }
  }

  /// 已经取得预期任务版本的调用方用此入口撤销旧计划。
  Future<bool?> cancelExpected(
    String id,
    Map<String, dynamic>? expected, {
    void Function(String reason)? onSkipped,
  }) => guardedBridge(
    id,
    expected,
    () => _deps.bridge.cancel(id),
    cancel: true,
    onSkipped: onSkipped,
  );

  /// **全量重排**（changeSignal.todo 消费口；幂等——计划没变就不动）。
  /// [skipTask] 由监听器在逐条同步前核对，收到本轮读到的任务；返回 true 的
  /// 任务本轮不动，留给在途的恢复对账裁决。
  Future<List<CommanderEntry>> syncAll({
    Set<String>? onlyIds,
    Future<bool> Function(Map<String, dynamic> task)? skipTask,
  }) async {
    final read = await readSnapshot();
    if (TodoStore.isReadError(read.state)) {
      // 读不出来 → 如实放弃本轮（不把误判写进账）。
      return const <CommanderEntry>[
        CommanderEntry(todoId: '*', decision: 'drop', reason: 'readFailed'),
      ];
    }
    if (_deps.bridge case final MethodChannelTodoAlarmBridge bridge) {
      await bridge.syncRevisions('syncTodos', {
        for (final t in read.tasks)
          if (t['id'] is String)
            todoAlarmRequestCode(t['id'] as String).toString():
                t['done'] != true &&
                    todoNormalizeReminder(t['reminder'])?['channel'] == 'alarm'
                ? todoNormalizeDeadlineRevision(t['deadlineRevision'])
                : -1,
      });
    }
    final entries = <CommanderEntry>[];
    final targets = onlyIds == null
        ? read.tasks
        : onlyIds.map((id) => read.byId[id]).nonNulls;
    for (final task in targets) {
      final id = task['id'];
      if (id is String && skipTask != null && await skipTask(task)) continue;
      final entry = await syncTask(task);
      assert(() {
        debugPrint(
          '[reminder-commander] sync ${entry.todoId} '
          '${entry.decision} ${entry.reason ?? ''} gen=${entry.generation}',
        );
        return true;
      }());
      entries.add(entry);
    }
    return entries;
  }

  /// 单条重排（按期望态矩阵落账 / 排桥；幂等）。
  ///
  /// [forceRearmBridge] = **恢复来源强制重排桥**（C07-1）：boot / 强停后系统
  ///   清掉全部 PendingIntent，「账与计划同态」不代表桥还在位——恢复对账
  ///   （rearm / defer）传 true，命中 sameTarget 幂等短路时**重发一次
  ///   bridge.schedule**（同 id `FLAG_UPDATE_CURRENT` 幂等覆盖，generation
  ///   不 +1；PRO-AC-22 重排不加额度）。普通同步也会限次重试尚未确认的同目标。
  Future<CommanderEntry> syncTask(
    Map<String, dynamic> task, {
    bool forceRearmBridge = false,
  }) async {
    final todoId = task['id'];
    if (todoId is! String || todoId.isEmpty) {
      return const CommanderEntry(
        todoId: '*',
        decision: 'drop',
        reason: 'invalidId',
      );
    }
    // 整批读取之后，用户/后台可能已完成、改期或消费了这条任务。
    // 任何原生动作前先拒绝旧快照；写账时还会在事务内再校验一次。
    final latest = await readSnapshot();
    if (TodoStore.isReadError(latest.state)) {
      return CommanderEntry(
        todoId: todoId,
        decision: 'drop',
        reason: 'readFailed',
      );
    }
    final currentTask = latest.byId[todoId];
    if (currentTask == null || !sameReminderTask(currentTask, task)) {
      return CommanderEntry(
        todoId: todoId,
        decision: 'drop',
        reason: 'staleTask',
      );
    }
    // 已完成 / 已删除（不在库里的不会进 syncTask）→ 撤桥（PRO-AC-25/41）。
    final stale = CommanderEntry(
      todoId: todoId,
      decision: 'drop',
      reason: 'staleTask',
    );
    Future<CommanderEntry> cancel(
      String decision, [
      String? reason,
      Map<String, dynamic>? result,
    ]) async {
      final expected = result == null
          ? task
          : result['observedTask'] as Map<String, dynamic>?;
      String? skipped;
      final ok = await cancelExpected(
        todoId,
        expected,
        onSkipped: (cause) => skipped = cause,
      );
      if (ok == null) return stale;
      if (decision == 'cancel') {
        final failure = await _cancelAccount(
          todoId,
          ledgerOf(task),
          expectedTask: task,
        );
        if (failure != null) return failure;
      }
      return CommanderEntry(
        todoId: todoId,
        decision: decision,
        bridgeOk: ok,
        reason:
            skipped == 'bridgeRetryLimit' ||
                skipped == 'bridgeReceiptSaveFailed'
            ? skipped
            : ok
            ? reason
            : 'bridgeCancelFailed',
        generation: ledgerGenerationOf(ledgerOf(expected)),
      );
    }

    if (task['done'] == true) return cancel('cancel', 'done');
    final settings = _deps.settings();
    final plan = planTodoReminder(
      task: reminderTaskSpecOf(task),
      settings: settings,
      zone: _deps.zone,
      nowMs: _deps.nowMs(),
    );
    final ledger = ledgerOf(task);
    final generation = ledgerGenerationOf(ledger);
    final revision = todoNormalizeDeadlineRevision(task['deadlineRevision']);

    // ── PRO-AC-70 消歧恢复的衔接：账挂起但计划已可解（用户已消歧）→
    //   基础点已过的（planner → unplanned）**不按新建过点降级**，交给恢复
    //   对账按来源口径重评（窗内可恢复/超窗跳过）；计划仍未来的走下方
    //   「建立排程」既有分支（恢复语义与新建一致）。
    if (ledger?['state'] == 'timeNeedsConfirmation' &&
        plan.state != 'timeNeedsConfirmation' &&
        plan.state == 'unplanned') {
      recoveryHook?.call(todoId);
      return CommanderEntry(
        todoId: todoId,
        decision: 'keep',
        reason: 'disambiguated-awaits-recovery',
      );
    }

    switch (plan.state) {
      case 'none':
        // reminder=null（未配置）：不建账不排程（AD-029②）；mode=off：
        // 撤桥 + 未消费的活账 → canceled（显式关闭，PRO-AC-19/26）。
        return task['reminder'] != null
            ? cancel('cancel', 'off')
            : cancel('keep', 'notConfigured');

      case 'unplanned':
        // ⚠️ **B04-5 / C07-2 窗内活账保护**：账还是 scheduled / deferred 活账
        //   且计划点虽已过、但仍在所属模式有效窗（截止时 [S,E)；其它 now < D）
        //   → **不降级不撤桥**（受控迟发归 RecoveryReconciler 按窗评估，
        //   PRO-AC-30/44/50；本层自述「时间流逝导致的迟发/跳过归对账器」，
        //   任意 todo 写触发的 syncAll 不得抢先销毁迟发资格）。
        final liveState = ledger?['state'] as String?;
        final liveWithinWindow =
            (liveState == 'scheduled' || liveState == 'deferred') &&
            plan.isPublishableAt(_deps.nowMs());
        if (liveWithinWindow) {
          return CommanderEntry(
            todoId: todoId,
            decision: 'keep',
            reason: 'liveWithinWindow-awaits-recovery',
          );
        }
        // 对账写回会再触发全量同步，不能把终局降为未计划或重置消费额度。
        if (_terminal(liveState)) {
          return cancel('keep', 'terminal:$liveState');
        }
        // 过点不排、不补（U9 / PRO-AC-21/47）；顺延目标未到也救不了。
        // ⚠️ unplanned 记录**墙钟基础点指纹**（随后的 scheduled 分支用它区分
        //   「真编辑」与「时区漂移」——时区变化会移动 epoch，但不移动墙钟）。
        if (ledger?['state'] == 'unplanned') {
          return cancel('keep', 'unplanned');
        }
        String? terminal;
        final unplanned = await mutateTaskLedger(
          _store,
          todoId,
          (current) {
            if (_terminal(current?['state'])) {
              terminal = current!['state'] as String;
              return current;
            }
            return mergeLedgerPatch(current, <String, dynamic>{
              'state': 'unplanned',
              'plannedAtEpoch': wallFingerprint(plan, _deps.zone),
              'plannedAtZone': _zoneLabel(),
            });
          },
          expectedTask: task,
          acceptTerminalLedger: true,
        );
        if (terminal != null) {
          return cancel('keep', 'terminal:$terminal', unplanned);
        }
        if (unplanned['ok'] != true) {
          return _ledgerWriteFailure(todoId, unplanned);
        }
        return cancel('unplan', null, unplanned);

      case 'timeNeedsConfirmation':
        // gap / 未消歧 overlap：撤掉无效排程（不得站立），仅该条挂起（U22）。
        if (_terminal(ledger?['state'])) {
          return cancel('keep', 'terminal:${ledger!['state']}');
        }
        if (ledger?['state'] == 'timeNeedsConfirmation') {
          return cancel('keep', 'suspended');
        }
        String? terminalAtWrite;
        final suspended = await mutateTaskLedger(
          _store,
          todoId,
          (current) {
            if (_terminal(current?['state'])) {
              terminalAtWrite = current!['state'] as String;
              return current;
            }
            return mergeLedgerPatch(current, <String, dynamic>{
              'state': 'timeNeedsConfirmation',
            });
          },
          expectedTask: task,
          acceptTerminalLedger: true,
        );
        if (terminalAtWrite != null) {
          return cancel('keep', 'terminal:$terminalAtWrite', suspended);
        }
        if (suspended['ok'] != true) {
          return _ledgerWriteFailure(todoId, suspended);
        }
        return cancel('suspend', null, suspended);

      case 'deferred':
      case 'scheduled':
        // 已消费 / 已跳过的账 → 保留（不复活；§3.4），仅撤残留桥。
        // ⚠️ **canceled 不在此列**（D2）：完成与关闭提醒都会把活账写成
        //   canceled，而「取消完成」或「重新打开提醒」之后计划又成立 ——
        //   身份没变（id / 截止版本不动）却仍有可排的将来基础点，就按新计划
        //   重排（走下方重排路径，generation +1）。否则撤销完成等于永久丢掉
        //   这条提醒（D2 验收：行内完成再撤销，核对提醒恢复）。
        //   过点 / 改期两条路径不受影响：过点走 unplanned（终局保留），改期由
        //   命令层把终局账重置为 unplanned 起新截止版本。
        final state = ledger?['state'] as String?;
        if (state == 'consumed' || state == 'skipped') {
          return cancel('keep', 'terminal:$state');
        }
        // ⚠️ unplanned 是**准终局**：时区漂移 / 时间流逝（墙钟基础点不变）→
        //   不复活（「过点不因换区复活」——PRO-AC-21 的对偶）；只有**真编辑**
        //   （截止 / 时刻 / 提醒配置变了 → 墙钟基础点指纹变了）才重开排程
        //   （§3.3「编辑产生新计划」的资格语义）。
        if (state == 'unplanned') {
          final recordedFingerprint = ledger?['plannedAtEpoch'];
          final edited =
              recordedFingerprint != wallFingerprint(plan, _deps.zone);
          if (!edited) {
            return cancel('keep', 'unplanned-keeps');
          }
          // 真编辑 → 走下面的正常建立路径（generation 从 0+1）。
        }
        final target = plan.state == 'deferred'
            ? (plan.deferredToEpoch ?? 0)
            : (plan.basePointEpoch ?? 0);
        if (target <= 0) {
          return CommanderEntry(
            todoId: todoId,
            decision: 'drop',
            reason: 'noTarget',
          );
        }
        // 仅明确指定时刻的待办通知适合显示为系统的下一次闹钟。
        final reminder = todoNormalizeReminder(task['reminder']);
        final timedTodo =
            plan.state == 'scheduled' &&
            reminder?['channel'] == 'notification' &&
            (plan.mode == 'custom' ||
                todoNormalizeDueTime(task['dueTime']) != null);
        // 同态、同目标沿用技术代。截止版本变更仍须覆盖闹钟的旧载荷。
        final sameTarget =
            state == plan.state &&
            ledgerGenerationOf(ledger) > 0 &&
            ledger?['plannedAtEpoch'] == plan.basePointEpoch &&
            (plan.state == 'scheduled' ||
                ledger?['deferredToEpoch'] == plan.deferredToEpoch);
        if (sameTarget && !forceRearmBridge) {
          final alarm = latest.alarms[todoId];
          if (alarm == null ||
              alarm.confirmed ||
              alarm.cancel ||
              alarm.revision != revision ||
              alarm.generation != generation) {
            return CommanderEntry(
              todoId: todoId,
              decision: 'keep',
              reason: 'samePlan',
              generation: generation,
            );
          }
        }
        final nextGeneration = sameTarget ? generation : generation + 1;
        var expected = task;
        if (!sameTarget) {
          // 新目标及未确认标记一起提交，进程在调桥前退出也可以继续。
          final saved = await mutateTaskLedger(
            _store,
            todoId,
            (current) {
              return mergeLedgerPatch(current, {
                'generation': nextGeneration,
                'state': plan.state,
                if (plan.basePointEpoch != null)
                  'plannedAtEpoch': plan.basePointEpoch,
                'plannedAtZone': _zoneLabel(),
                if (plan.state == 'deferred') ...{
                  'deferredToEpoch': plan.deferredToEpoch,
                  'deferralReason': plan.deferralReason ?? 'dnd',
                },
              });
            },
            expectedTask: task,
            pendingAlarm: true,
          );
          if (saved['ok'] != true) return _ledgerWriteFailure(todoId, saved);
          expected = saved['observedTask'] as Map<String, dynamic>;
        }
        String? skipped;
        final scheduled = await guardedBridge(
          todoId,
          expected,
          () => _deps.bridge.schedule(
            TodoAlarmPayload(
              source: 'alarm',
              ringing: reminder?['channel'] == 'alarm',
              todoId: todoId,
              deadlineRevision: revision,
              generation: nextGeneration,
            ),
            target,
            timedTodo: timedTodo,
          ),
          cancel: false,
          force: sameTarget && forceRearmBridge,
          onSkipped: (reason) => skipped = reason,
        );
        if (scheduled == null) return stale;
        final unchanged =
            skipped == 'samePlan' || skipped == 'bridgeRetryLimit';
        return CommanderEntry(
          todoId: todoId,
          decision: unchanged
              ? 'keep'
              : plan.state == 'deferred'
              ? 'deferSchedule'
              : 'schedule',
          reason:
              skipped ??
              (!scheduled
                  ? 'bridgeScheduleFailed'
                  : sameTarget
                  ? 'rearmBridge'
                  : null),
          bridgeOk: skipped == 'samePlan' ? null : scheduled,
          plannedAtEpoch: target,
          generation: nextGeneration,
        );
      default:
        return CommanderEntry(
          todoId: todoId,
          decision: 'drop',
          reason: 'unknownPlanState',
        );
    }
  }

  CommanderEntry _ledgerWriteFailure(
    String todoId,
    Map<String, dynamic> result,
  ) => CommanderEntry(
    todoId: todoId,
    decision: 'drop',
    reason: switch (result['reason']) {
      'readFailed' => 'ledgerReadFailed',
      'staleTask' => 'staleTask',
      'notFound' => 'taskMissing',
      _ => 'ledgerSaveFailed',
    },
  );

  /// 取消一条（完成 / 删除 / 关闭的外部入口；撤桥 + 未消费活账 → canceled）。
  Future<void> cancelFor(String todoId) async {
    final read = await readSnapshot();
    if (TodoStore.isReadError(read.state)) return;
    final task = read.byId[todoId];
    if (await cancelExpected(todoId, task) == null) return;
    if (task == null) return; // 已删除：无账可改（撤桥已尽力）。
    await _cancelAccount(todoId, ledgerOf(task), expectedTask: task);
  }

  /// 撤桥 + 未消费活账 → canceled（已消费 / skipped 保留——不抹已发生事实；
  /// 从未建过账的任务不补 canceled——不伪造历史）。
  Future<CommanderEntry?> _cancelAccount(
    String todoId,
    Map<String, dynamic>? ledger, {
    required Map<String, dynamic> expectedTask,
  }) async {
    if (ledger == null) return null;
    final state = ledger['state'] as String?;
    if (state == 'consumed' || state == 'skipped' || state == 'canceled') {
      return null;
    }
    final result = await mutateTaskLedger(_store, todoId, (current) {
      // snapshot 之后发布门可能已消费该账；终态必须按事务内最新值保留。
      if (current == null ||
          current['state'] == 'consumed' ||
          current['state'] == 'skipped' ||
          current['state'] == 'canceled') {
        return current;
      }
      return mergeLedgerPatch(current, <String, dynamic>{'state': 'canceled'});
    }, expectedTask: expectedTask);
    return result['ok'] == true ? null : _ledgerWriteFailure(todoId, result);
  }

  /// ledger 的 zone 标注（IANA id 优先；无名字的抽象 zone 用偏移描述）。
  String _zoneLabel() {
    final zone = _deps.zone;
    if (zone is TzdataReminderZone) return zone.ianaId;
    if (zone is FixedOffsetZone) {
      final minutes = zone.offsetMinutes;
      final sign = minutes < 0 ? '-' : '+';
      final abs = minutes.abs();
      String two(int v) => v.toString().padLeft(2, '0');
      return 'UTC$sign${two(abs ~/ 60)}:${two(abs % 60)}';
    }
    return zone.runtimeType.toString();
  }
}

/// 计划基础点的**墙钟指纹**（naive 墙钟毫秒 = 当作 UTC 的墙钟值；zone-free）。
///
/// ⚠️ epoch 随时区移动，墙钟（用户语义的「哪天哪刻」）不随——所以「是否真
///   编辑过截止」用墙钟指纹比较（unplanned 账的 `plannedAtEpoch` 记的就是
///   这个指纹，不是真实瞬间；unplanned 行永不据其排程，语义不冲突）。
int wallFingerprint(ReminderPlan plan, ReminderZone zone) {
  final epoch = plan.basePointEpoch;
  if (epoch == null) return 0;
  final wall = zone.decompose(epoch);
  final parts = todoParseIsoParts(wall.dateKey);
  if (parts == null) return 0;
  return DateTime.utc(
    parts['y']!,
    parts['m']!,
    parts['d']!,
    wall.minuteOfDay ~/ 60,
    wall.minuteOfDay % 60,
  ).millisecondsSinceEpoch;
}
