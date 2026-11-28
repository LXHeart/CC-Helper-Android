// ============================================================================
// notify/recovery_reconciler.dart —— 恢复与对账（批 9 S4 · §3.4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.4（boot /
//       解锁 / 权限恢复 / 时间变化的统一对账入口；A/B/C 三类来源判定）+
//       需求稿 §8.8 异常与恢复矩阵 + 可行性 §4.6（生命周期矩阵；「恢复只指
//       持久账可证明曾排程、仍属当前版本且未消费的周期」）。
//
// 【触发源】（§3.4；全部经统一入口 reconcile()）
//   自有 BootReceiver（BOOT_COMPLETED）/ 应用启动、回前台 / TIME_SET /
//   TIMEZONE_CHANGED / DATE_CHANGED / exact 权限恢复广播 / 周期扫描 todo 段 /
//   备份恢复后。
//
// 【A/B/C 三类】
//   A 当前有效周期（未完成、revision 现行、账 ∈ {scheduled, deferred,
//     timeNeedsConfirmation, consumed+publishFailed}）→ 按当前时间重算：
//       计划点仍未来 → 重排（generation+1）；已过计划点但仍在所属模式有效窗 →
//       受控迟发评估（过全门后发布，无固定小时宽限，PRO-AC-30/44/50）；
//       超窗 → skipped；DND → deferred（挂起不消费）；DST 无效/歧义 → 挂起；
//       consumed+publishFailed 且仍在窗 → 同周期投递重试一次（落免打扰窗则
//       保持账态 + 排窗尾顺延 alarm 届时再投，B04-2 不绕 DND）；已消费已发布
//       → 不动。
//   B 旧 revision / canceled / 已完成 / 已删除 → 取消残留 alarm，不发布。
//   C 备份恢复 → 一律按 A 的门重新评估；ledger 仅参考，不当作「曾排程」证据。
//
// 【纪律】
//   · 恢复不重置消费、不新建额度（PRO-AC-22 / PRO-AC-42）；
//   · reminder=null（迁移/未配置）永不进入 A（AD-029②）；
//   · 补投是**同一次消费的投递重试**，不是第二次消费（§3.5）；「重试一次」
//     以进程内已试集合收敛（账 schema 无重试计数字段——见交付报告开放问题）；
//   · 已最终 skipped 的周期不因回拨擅自复活（可行性 §4.6）。
// ============================================================================

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show debugPrint;

import '../core_logic/todo/todo.dart';
import '../storage/storage_service.dart' show TodoStore;
import 'publish_gate.dart';
import 'reminder_commander.dart';
import 'reminder_planner.dart';
import 'todo_alarm_bridge.dart';
import 'todo_reminder_publisher.dart';

/// 恢复对账来源（与桥载荷 `source` / 引擎触发点对齐）。
const List<String> kReconcileSources = <String>[
  'boot',
  'system',
  'permission',
  'scan',
  'appStart',
  'backup',
];

/// 一条对账决策（**纯矩阵输出**；表驱动断言在这层）。
class RecoveryDecision {
  /// 构造决策。
  const RecoveryDecision({required this.action, this.reason});

  /// 动作闭集：
  ///   `noop`（不动 / 撤残留）、`rearm`（计划点仍未来 → 重排 gen+1）、
  ///   `latePublish`（仍有效 → 交发布门全门评估）、`republish`（补投一次）、
  ///   `defer`（DND 挂起 + 排顺延）、`suspend`（DST 挂起仅该条）、
  ///   `skip`（超窗）、`unplan`（资格门不过 → unplanned）。
  final String action;

  /// 说明（原因 / 细分）。
  final String? reason;
}

/// 单条对账的**显式事实**（编排层提取；纯函数不吃 IO）。
class RecoveryFacts {
  /// 构造事实束。
  const RecoveryFacts({
    required this.taskExists,
    required this.done,
    required this.reminderConfigured,
    required this.plan,
    required this.ledgerState,
    required this.ledgerPublishState,
    required this.nowMs,
    required this.retryAttempted,
  });

  /// 任务是否存在（B 类：不存在 → 撤残留、无发布）。
  final bool taskExists;

  /// 是否已完成（B 类）。
  final bool done;

  /// 是否配置提醒（reminder != null；null 永不进 A）。
  final bool reminderConfigured;

  /// 按当前时间重算的计划（S1 Planner）。
  final ReminderPlan plan;

  /// 账状态（null = 无账 → 按计划资格重建，C 类口径）。
  final String? ledgerState;

  /// 账发布态（`ok` / `publishFailed` / null）。
  final String? ledgerPublishState;

  /// 当前时刻（受控注入）。
  final int nowMs;

  /// 本进程是否已对该周期补投过（重试一次的收敛位）。
  final bool retryAttempted;
}

/// **恢复对账纯矩阵**（§3.4 A/B/C 判定；确定性层表驱动）。
RecoveryDecision decideRecovery(RecoveryFacts f) {
  // ── reminder 未配置 → 永不进入 A（迁移零追发，AD-029②）───────────────
  if (!f.reminderConfigured) {
    return const RecoveryDecision(action: 'noop', reason: 'notConfigured');
  }
  // ── B 类：不存在 / 已完成 / 显式关闭 ─────────────────────────────────
  if (!f.taskExists || f.done || f.plan.state == 'none') {
    return const RecoveryDecision(action: 'noop', reason: 'inactive');
  }
  final state = f.ledgerState;

  // ── C 类 / 无账：按计划资格重建（ledger 仅参考）──────────────────────
  if (state == null) {
    switch (f.plan.state) {
      case 'scheduled':
        return const RecoveryDecision(action: 'rearm', reason: 'freshPlan');
      case 'deferred':
        return const RecoveryDecision(action: 'defer', reason: 'freshPlan');
      case 'timeNeedsConfirmation':
        return const RecoveryDecision(action: 'suspend', reason: 'freshPlan');
      case 'unplanned':
        return const RecoveryDecision(action: 'unplan', reason: 'freshPlan');
      default:
        return const RecoveryDecision(action: 'noop');
    }
  }

  // ── 终局账：skipped / canceled / unplanned 不复活（回拨不追发）────────
  if (state == 'skipped') {
    return const RecoveryDecision(action: 'noop', reason: 'terminal:skipped');
  }
  if (state == 'canceled') {
    return const RecoveryDecision(action: 'noop', reason: 'terminal:canceled');
  }
  if (state == 'unplanned') {
    return const RecoveryDecision(action: 'noop', reason: 'terminal:unplanned');
  }

  // ── consumed：已发布 → 不动；publishFailed/未记 → 窗内补投一次（§3.5）─
  if (state == 'consumed') {
    if (f.ledgerPublishState == 'ok') {
      return const RecoveryDecision(action: 'noop', reason: 'consumed:ok');
    }
    if (!f.plan.isPublishableAt(f.nowMs)) {
      // 超窗 → 补投放弃并标 skipped（PRO-AC-29/30）。
      return const RecoveryDecision(
        action: 'skip',
        reason: 'republishOutOfWindow',
      );
    }
    if (f.retryAttempted) {
      return const RecoveryDecision(
        action: 'noop',
        reason: 'republishAlreadyAttempted',
      );
    }
    return const RecoveryDecision(
      action: 'republish',
      reason: 'consumed:publishFailed',
    );
  }

  // ── A 类活周期：DST 挂起优先（重算变无效/歧义 → 仅该条挂起，U22）──────
  if (f.plan.state == 'timeNeedsConfirmation') {
    return const RecoveryDecision(action: 'suspend', reason: 'dstUnresolved');
  }

  // ── 消歧恢复（PRO-AC-70）：确认后回**来源资格门**重评（不添额度、不补超窗
  //    历史）——既有周期按恢复口径：窗内可恢复、超窗跳过 ─────────────────
  if (state == 'timeNeedsConfirmation') {
    switch (f.plan.state) {
      case 'scheduled':
      case 'deferred':
        return const RecoveryDecision(action: 'rearm', reason: 'disambiguated');
      case 'unplanned':
        // 基础点已过：窗内仍可恢复（迟发），超窗跳过（不 unplan——这不是
        // 新建过点；PRO-AC-70「有效者可恢复，超窗跳过」）。
        if (f.plan.isPublishableAt(f.nowMs)) {
          return const RecoveryDecision(
            action: 'latePublish',
            reason: 'disambiguated',
          );
        }
        return const RecoveryDecision(
          action: 'skip',
          reason: 'disambiguatedOutOfWindow',
        );
      default:
        return const RecoveryDecision(action: 'noop');
    }
  }

  // ── A 类活周期（scheduled / deferred）：按当前时间三岔 ────────────────
  if (state == 'scheduled' || state == 'deferred') {
    // 计划点**仍未来**（planner 资格门给出 scheduled / deferred）→ 重排
    // （generation+1；§3.4「计划点仍未来 → 重排」）。
    if (f.plan.state == 'scheduled' || f.plan.state == 'deferred') {
      return const RecoveryDecision(
        action: 'rearm',
        reason: 'plannedStillFuture',
      );
    }
    // 基础点已过（planner → unplanned；截止时在触发时刻本就如此）：
    // 有效窗判定（截止时 [S,E)；其它 now < D；S1 Planner 唯一口径）。
    if (f.plan.isPublishableAt(f.nowMs)) {
      return const RecoveryDecision(
        action: 'latePublish',
        reason: 'withinWindow',
      );
    }
    // 计划点已过且超所属模式有效窗 → skipped（无固定小时宽限，PRO-AC-30/50）。
    return const RecoveryDecision(action: 'skip', reason: 'outOfWindow');
  }

  return const RecoveryDecision(action: 'noop');
}

// ---------------------------------------------------------------------------
// 一条对账报告
// ---------------------------------------------------------------------------

/// 一次对账的单条结果（报告 / 测试断言用）。
class ReconcileEntry {
  /// 构造一条结果。
  const ReconcileEntry({
    required this.todoId,
    required this.source,
    required this.action,
    this.reason,
  });

  /// 待办 id（全量段为 `*`）。
  final String todoId;

  /// 触发源。
  final String source;

  /// 决策动作。
  final String action;

  /// 说明。
  final String? reason;
}

/// 一次对账的完整报告。
class ReconcileReport {
  /// 构造报告。
  const ReconcileReport({required this.source, required this.entries});

  /// 触发源。
  final String source;

  /// 逐条结果。
  final List<ReconcileEntry> entries;
}

/// 恢复对账器（统一入口 [reconcile]；boot / 解锁 / 权限 / 时间 / 扫描 / 备份）。
class RecoveryReconciler {
  /// 构造（deps 与桥 / 门共享）。
  ///
  /// ⚠️ 构造时把自己接成 Commander 的**消歧恢复钩子**（PRO-AC-70：用户消歧
  ///   后基础点已过的既有周期，由本对账器按窗口口径重评——窗内迟发/超窗跳过）。
  ///
  /// [switchReader] = 「待办到期提醒」总开关读取口（批 10 · AD-030）。
  ///   null → 生产口径 [readTodoReminderSwitch]；单测注入固定值
  ///   （补投分支是本对账器唯一直接投递的面，故需单独的读取口）。
  RecoveryReconciler({
    required TodoAlarmDeps deps,
    TodoPublishGate? gate,
    Future<bool> Function()? switchReader,
  }) : _deps = deps,
       _gate = gate ?? TodoPublishGate(deps),
       _switchReader = switchReader ?? readTodoReminderSwitch,
       _commander = ReminderCommander(deps) {
    _commander.recoveryHook = (String todoId) {
      unawaited(_hookReconcile(todoId));
    };
  }

  /// 钩子的转对入口（吞错；失败留在挂起态等下一次对账，不假报恢复）。
  Future<void> _hookReconcile(String todoId) async {
    try {
      await reconcile(source: 'scan', todoId: todoId);
    } on Object {
      // 如实吞掉（挂起态保留；扫描 / appStart 再评）。
    }
  }

  final TodoAlarmDeps _deps;
  final TodoPublishGate _gate;
  final ReminderCommander _commander;
  final Future<bool> Function() _switchReader;

  /// 本进程已补投过的周期（`todoId|revision`；「同周期投递重试一次」收敛位）。
  final Set<String> _republishAttempted = <String>{};

  /// 依赖束（测试观测用；效果仍以库内账为准）。
  TodoAlarmDeps get deps => _deps;

  TodoStore get _store => _deps.session.service.todoStore;

  /// **统一对账入口**（§3.4）。
  ///
  /// [todoId] 非空 → 只对账该条（门 4 旧 generation 的转对路径）；
  /// 空 → 全量（boot / 时间变化 / 扫描 / 备份）。
  Future<ReconcileReport> reconcile({
    required String source,
    String? todoId,
    String? event,
  }) async {
    final resolvedSource = kReconcileSources.contains(source) ? source : 'scan';
    final read = await _store.loadState();
    if (TodoStore.isReadError(read.state)) {
      return ReconcileReport(
        source: resolvedSource,
        entries: <ReconcileEntry>[
          ReconcileEntry(
            todoId: todoId ?? '*',
            source: resolvedSource,
            action: 'noop',
            reason: 'readFailed',
          ),
        ],
      );
    }
    final entries = <ReconcileEntry>[];
    for (final task in read.tasks) {
      final id = task['id'];
      if (id is! String || id.isEmpty) continue;
      if (todoId != null && id != todoId) continue;
      final entry = await _reconcileTask(task, resolvedSource, event: event);
      entries.add(entry);
    }
    if (todoId != null && entries.isEmpty) {
      // 目标已不存在（已删除）→ B 类：撤残留桥，不产生任何发布。
      await _deps.bridge.cancel(todoId);
      entries.add(
        ReconcileEntry(
          todoId: todoId,
          source: resolvedSource,
          action: 'noop',
          reason: 'inactive',
        ),
      );
    }
    return ReconcileReport(source: resolvedSource, entries: entries);
  }

  Future<ReconcileEntry> _reconcileTask(
    Map<String, dynamic> task,
    String source, {
    String? event,
  }) async {
    final todoId = task['id']! as String;
    final settings = _deps.settings();
    final nowMs = _deps.nowMs();
    final plan = planTodoReminder(
      task: reminderTaskSpecOf(task),
      settings: settings,
      zone: _deps.zone,
      nowMs: nowMs,
    );
    final ledger = ledgerOf(task);
    final revision = todoNormalizeDeadlineRevision(task['deadlineRevision']);
    final decision = decideRecovery(
      RecoveryFacts(
        taskExists: true,
        done: task['done'] == true,
        reminderConfigured: task['reminder'] != null,
        plan: plan,
        ledgerState: ledger?['state'] as String?,
        ledgerPublishState: ledger?['publishState'] as String?,
        nowMs: nowMs,
        retryAttempted: _republishAttempted.contains('$todoId|$revision'),
      ),
    );
    switch (decision.action) {
      case 'noop':
        // B 类 / 终局：尽力撤残留 alarm，不产生任何发布。
        await _deps.bridge.cancel(todoId);
        break;
      case 'rearm':
      case 'defer':
        // 计划点仍未来 / DND 挂起 → 重排（generation+1）并重排桥。
        // ⚠️ **C07-1**：boot / 强停后系统清掉全部 PendingIntent，「账同态」
        //   不代表桥在位 → forceRearmBridge = true（sameTarget 短路时也强制
        //   重发一次 bridge.schedule，同 id 幂等覆盖；exact 恢复 → 重新按
        //   授权态选 exact）。
        await _commander.syncTask(task, forceRearmBridge: true);
        break;
      case 'suspend':
        // 仅该条挂起（U22）：撤无效桥 + 账态挂起，保留原数据不消费。
        await _deps.bridge.cancel(todoId);
        await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'timeNeedsConfirmation',
          });
        });
        break;
      case 'unplan':
        await _deps.bridge.cancel(todoId);
        await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'unplanned',
          });
        });
        break;
      case 'skip':
        await _deps.bridge.cancel(todoId);
        await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'skipped',
          });
        });
        break;
      case 'latePublish':
        // 受控迟发评估：交发布门**全门**评估（§3.4；PRO-AC-44/50——
        // 无固定小时宽限；门内仍会再过 DND / 消费 / 版本关）。
        await _gate.handleCallback(
          TodoAlarmPayload(
            source: 'alarm',
            todoId: todoId,
            deadlineRevision: revision,
            generation: ledgerGenerationOf(ledger),
          ),
        );
        break;
      case 'republish':
        // ⚠️ **批 10 · AD-030 · S10-6**：「待办到期提醒」总开关**关** → 补投
        //   也不投（本分支直接调发布口、不过发布门，是唯一绕过门的投递面）。
        //   不投、不改账（保持 consumed + publishFailed）→ 候下次开启。
        //   ⚠️ **不登记本次尝试**（`_republishAttempted` 在守卫之后才记）——
        //   否则「关开关期间的一次扫描」会把同周期唯一的投递重试额度烧掉，
        //   重新开启后再也补不上（违背「候下次开启」的语义）。
        if (!await _switchReader()) break;
        // 同周期投递重试一次（补投 ≠ 第二次消费；§3.5 / PRO-AC-29/30）。
        _republishAttempted.add('$todoId|$revision');
        final allowed = await _deps.publisher.canNotify();
        if (!allowed) break; // 仍受阻 → 保留资格，不认领不重试计数回滚（如实可查）。
        // ⚠️ **B04-2 补投也过免打扰门**（发布门第 6 关同款；U10/U18「所有落
        //   窗提醒挂起至随后 08:05，不能绕过免打扰」）：落窗 → **保持
        //   consumed+publishFailed 不改账**，并排一条窗尾顺延 alarm（scan 源
        //   载荷 → 届时走本对账器重评：窗内再补投 / 超窗如实 skipped——
        //   AD-018「顺延后仍受截止约束」）。顺延目标不可用 → 不排不投
        //   （不猜假目标；周期扫描兜底会再评）。
        if (isWithinDndAt(atMs: nowMs, settings: settings, zone: _deps.zone)) {
          final target = dndDeferralTargetAt(
            atMs: nowMs,
            settings: settings,
            zone: _deps.zone,
          );
          if (target != null && target > nowMs) {
            await _deps.bridge.schedule(
              TodoAlarmPayload(
                source: 'scan',
                todoId: todoId,
                deadlineRevision: revision,
                generation: ledgerGenerationOf(ledger),
              ),
              target,
            );
          }
          break;
        }
        final ok = await _deps.publisher.publish(
          TodoReminderPublishRequest(
            todoId: todoId,
            deadlineRevision: revision,
            generation: ledgerGenerationOf(ledger),
            title: task['title'] is String ? task['title']! as String : '',
          ),
        );
        if (ok) {
          await mutateTaskLedger(_store, todoId, (current) {
            if (current == null) return current;
            return mergeLedgerPatch(current, <String, dynamic>{
              'publishState': 'ok',
            });
          });
        }
        break;
      default:
        break;
    }
    assert(() {
      debugPrint(
        '[reminder-reconcile] $todoId src=$source '
        '${decision.action} ${decision.reason ?? ''} '
        'plan=${plan.state} ledger=${ledger?['state']} ',
      );
      return true;
    }());
    return ReconcileEntry(
      todoId: todoId,
      source: source,
      action: decision.action,
      reason: decision.reason ?? (event == null ? null : 'event:$event'),
    );
  }
}
