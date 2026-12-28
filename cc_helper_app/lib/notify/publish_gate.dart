// ============================================================================
// notify/publish_gate.dart —— todo 提醒的**发布门**（批 9 S4 · §3.5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.5（八关顺序、
//       任一不过按该关处置；认领在前、发布在后的补偿序）+ §3.4（旧 generation
//       → 转对账，不直接发布也不直接消费）+ 需求稿 §8.5(3)（挂起不消费；
//       受阻不认领）+ PRO-AC-63~72（确定性层边界，表驱动断言在本门）。
//
// 【两层】
//   · [evaluatePublishGate] —— **纯决策函数**（输入显式事实，输出裁决）；
//     PRO-AC-63~72 的门侧断言全部在这层，受控时钟 / zone 注入表驱动；
//   · [TodoPublishGate] —— 编排执行：重读权威库 → 取事实 → 裁决 →
//     按裁决落效果（账写入 / 顺延排程 / 认领 / 发布 / publishState）。
//
// 【八关 ↔ 裁决对照】（§3.5 表；顺序执行，任一不过即止）
//   0 应用内「待办到期提醒」总开关（批 10 · AD-030）→ drop(reminderSwitchOff)
//   1 对象存在、未完成、未删除  → drop(notFound / done / reminderMissing / reminderOff)
//   2 deadlineRevision 现行     → drop(oldRevision)
//   3 DST 状态（gap/未消歧）    → suspend（挂起不消费，U22）
//   4 技术新鲜度 generation     → reconcile（转对账，不发布不消费）
//   5 时间有效窗（S1 Planner）  → skip（超窗）
//   6 DND                       → defer（挂起不消费 + 顺延 alarm）
//   7 消费原子认领（受阻不认领）→ blockedPermission / drop(alreadyConsumed)
//   8 发布                      → published / publishFailed（补投补偿序 §3.5）
//
// 【纪律】
//   · **权威以重读库为准**：标题 / 截止 / 状态全部来自重读，不信任载荷内容
//     （可行性 §4.7）；载荷只带身份（todoId + revision + generation）；
//   · **认领在前**：串行队列内「未消费 → consumed + publishState 默认
//     publishFailed」单次提交；发布成功才翻 `ok`；认领与发布之间崩溃 →
//     残留 `consumed + publishFailed` → 恢复对账按窗补投一次（§3.5）；
//   · **挂起永不消费**（U10 / U22）。
// ============================================================================

import '../core_logic/todo/todo.dart';
import '../agent/commands/schedule_commands.dart' show ScheduleCommands;
import '../agent/schedule_rules.dart' show scheduleDisplayTime;
import '../settings/settings_store.dart' show SettingsPrefKeys;
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/file_raw_store.dart' show StoreOperationOwner;
import '../storage/raw_store.dart' show sameRaw;
import '../storage/storage_service.dart'
    show ScheduleStore, TodoDelivery, TodoStore;
import 'recovery_reconciler.dart';
import 'reminder_commander.dart'
    show
        ReminderCommander,
        ledgerOf,
        ledgerGenerationOf,
        mergeLedgerPatch,
        mutateTaskLedger,
        reminderTaskSpecOf,
        sameReminderTask;
import 'reminder_planner.dart';
import 'schedule_reminder.dart';
import 'todo_alarm_bridge.dart';
import 'todo_reminder_publisher.dart';

/// 门裁决闭集（报告 / 测试断言用稳定字符串）。
const List<String> kPublishVerdicts = <String>[
  'drop',
  'suspend',
  'reconcile',
  'skip',
  'defer',
  'blockedPermission',
  'claimAndPublish',
];

/// **「待办到期提醒」总开关的当前值**（批 10 · AD-030 · AUX-AC-19）。
///
/// ⚠️ 这是**应用内总开关**，与信封 `db['notify']`（改标后=「物品到期提醒」，
///   只管物品扫描链）**分键分链**；未设置 / 读不出来 → **默认开**
///   （与关闭主动作相反：读不出来时不静默停掉用户提醒）。
Future<bool> readTodoReminderSwitch() async {
  final prefs = await loadTodoSettingsPrefs();
  return prefs?.getBool(SettingsPrefKeys.todoReminderEnabled) ?? true;
}

/// 一次门裁决（**不可变**；verdict ∈ [kPublishVerdicts]）。
class GateOutcome {
  /// 构造裁决。
  const GateOutcome({required this.verdict, this.reason, this.deferredToEpoch});

  /// 裁决（八关处置的稳定字符串）。
  final String verdict;

  /// 原因码（drop 的细分 / 失败原因；null = 无）。
  final String? reason;

  /// DND 顺延目标（verdict = defer 时有值；不可用的顺延目标 → 转为 skip）。
  final int? deferredToEpoch;
}

/// 门决策的**显式事实**（编排层从权威库 + 重算计划提取；纯函数不吃 IO）。
class GateFacts {
  /// 构造事实束。
  const GateFacts({
    required this.exists,
    required this.done,
    required this.reminderConfigured,
    required this.revisionCurrent,
    required this.plan,
    required this.nowMs,
    required this.notificationAllowed,
    required this.ledgerState,
    required this.payloadGeneration,
    required this.ledgerGeneration,
    required this.settings,
    required this.zone,
    this.reminderSwitchOn = true,
  });

  /// 门 1：对象存在（重读库命中）。
  final bool exists;

  /// 门 1：对象未完成。
  final bool done;

  /// 门 1：提醒仍配置（reminder != null）。
  final bool reminderConfigured;

  /// 门 2：载荷 revision == 库内现行 revision。
  final bool revisionCurrent;

  /// 重算计划（当前 now / zone / 设置；S1 Planner 唯一口径）。
  final ReminderPlan plan;

  /// 当前时刻（受控注入）。
  final int nowMs;

  /// 通知权限是否允许（受阻不认领，PRO-AC-29）。
  final bool notificationAllowed;

  /// 库内账状态（null = 无账）。
  final String? ledgerState;

  /// 载荷 generation（alarm 载荷必带；null = 身份不完整）。
  final int? payloadGeneration;

  /// 库内账 generation。
  final int ledgerGeneration;

  /// 全局提醒设置（DND 窗）。
  final ReminderGlobalSettings settings;

  /// 时区（DND 墙钟判定）。
  final ReminderZone zone;

  /// **「待办到期提醒」总开关**（批 10 · AD-030；默认开）。
  ///
  /// ⚠️ 关 → 门 1 前置判定直接 drop（不认领、不投递、**不改账**）→ 候下次
  ///   开启（不补发历史；开启后按当前计划重新排程）。
  final bool reminderSwitchOn;
}

/// **发布门纯决策**（八关顺序执行；PRO-AC-63~72 的门侧确定性层）。
GateOutcome evaluatePublishGate(GateFacts f) {
  // ── 门 0：「待办到期提醒」**总开关**（批 10 · AD-030 · AUX-AC-19）────────
  //   关 → 不投递、**不改账**（不认领不消费）→ 候下次开启。
  //   ⚠️ 放在门 1 之前：总开关是用户显式意图，优先于对象状态判定；
  //     不消费 → 重新开启后按当前计划重新排程（PRO-AC-19 语义）。
  if (!f.reminderSwitchOn) {
    return const GateOutcome(verdict: 'drop', reason: 'reminderSwitchOff');
  }

  // ── 门 1：对象存在、未完成、未删除、提醒仍配置 ────────────────────────
  if (!f.exists) return const GateOutcome(verdict: 'drop', reason: 'notFound');
  if (f.done) return const GateOutcome(verdict: 'drop', reason: 'done');
  if (!f.reminderConfigured) {
    return const GateOutcome(verdict: 'drop', reason: 'reminderMissing');
  }
  if (f.plan.state == 'none') {
    return const GateOutcome(verdict: 'drop', reason: 'reminderOff');
  }

  // ── 门 2：截止版本现行（不宽匹配 id，PRO-AC-54）───────────────────────
  if (!f.revisionCurrent) {
    return const GateOutcome(verdict: 'drop', reason: 'oldRevision');
  }

  // ── 门 3：DST 状态（gap / 未消歧 overlap → 挂起不消费，U22）────────────
  if (f.plan.state == 'timeNeedsConfirmation') {
    return const GateOutcome(verdict: 'suspend');
  }

  // ── 门 4：技术新鲜度（旧 generation → 转对账，不发布不消费，§3.4）──────
  if (f.payloadGeneration == null ||
      f.payloadGeneration != f.ledgerGeneration) {
    return const GateOutcome(verdict: 'reconcile', reason: 'staleGeneration');
  }

  // ── 门 5：时间有效窗（非截止时 now < D；截止时 [S,E)，S1 Planner）──────
  if (!f.plan.isPublishableAt(f.nowMs)) {
    return const GateOutcome(verdict: 'skip', reason: 'outOfWindow');
  }

  // ── 门 6：DND（落窗 → deferred + 顺延目标；挂起不消费，U10）────────────
  if (isWithinDndAt(atMs: f.nowMs, settings: f.settings, zone: f.zone)) {
    final target = dndDeferralTargetAt(
      atMs: f.nowMs,
      settings: f.settings,
      zone: f.zone,
    );
    // 顺延目标不可用 / 不在未来 → 挂起无处可去 → 如实 skip（不猜假目标，
    // 也不排一个立刻触发的死循环闹钟）。
    if (target == null || target <= f.nowMs) {
      return const GateOutcome(
        verdict: 'skip',
        reason: 'deferralTargetInvalid',
      );
    }
    return GateOutcome(verdict: 'defer', deferredToEpoch: target);
  }

  // ── 门 7：消费原子认领（前置两查都在认领**之前**）──────────────────────
  //   · 受阻不认领（PRO-AC-29）：如实记录受阻，保留提醒资格；
  //   · 竞态已消费（同周期认领过）→ 丢弃；编排层还有队列内原子认领兜底。
  if (!f.notificationAllowed) {
    return const GateOutcome(
      verdict: 'blockedPermission',
      reason: 'permissionBlocked',
    );
  }
  if (f.ledgerState == 'consumed') {
    return const GateOutcome(verdict: 'drop', reason: 'alreadyConsumed');
  }

  // ── 门 8：发布（由编排层执行认领 + 发布 + publishState 回写）───────────
  return const GateOutcome(verdict: 'claimAndPublish');
}

// ---------------------------------------------------------------------------
// 编排执行（效果层）
// ---------------------------------------------------------------------------

/// 发布门编排器（重读权威库 → 裁决 → 效果）。
class TodoPublishGate {
  /// 构造（依赖束与桥/对账器共享）。
  ///
  /// [switchReader] = 「待办到期提醒」总开关的读取口（批 10 · AD-030）。
  ///   null → 生产口径 [readTodoReminderSwitch]（读轻偏好）；单测注入固定值
  ///   **不复制判定逻辑**（判据仍只有 `evaluatePublishGate` 一处）。
  TodoPublishGate(this._deps, {Future<bool> Function()? switchReader})
    : _switchReader = switchReader ?? readTodoReminderSwitch;

  final TodoAlarmDeps _deps;
  final Future<bool> Function() _switchReader;
  RecoveryReconciler? _reconciler;

  /// 处理一次 alarm 触发回调（§3.2 自建桥的 headless 路径主入口）。
  Future<GateOutcome> handleCallback(TodoAlarmPayload payload) async {
    final todoId = payload.todoId ?? '';
    if (todoId.isEmpty) {
      return const GateOutcome(verdict: 'drop', reason: 'payloadInvalid');
    }
    // P1-1：日程闹钟（`schedule:<eventId>`）走日程分支（同一裁决函数，
    //   认领标记在事件自身的 `lastRemindedAtMs` 上，不进待办提醒账）。
    if (isScheduleAlarmId(todoId)) {
      return _handleScheduleCallback(payload, todoId);
    }
    final store = _deps.session.service.todoStore;
    final read = await store.loadState();
    if (TodoStore.isReadError(read.state)) {
      // 读不出来 → 如实失败（不发布、不消费；扫描兜底再对账）。
      return const GateOutcome(verdict: 'drop', reason: 'readFailed');
    }
    final task = _taskOf(read.tasks, todoId);
    final nowMs = _deps.nowMs();
    final settings =
        todoNormalizeReminder(task?['reminder'])?['channel'] == 'alarm'
        ? const ReminderGlobalSettings(dndEnabled: false)
        : _deps.settings();
    final plan = planTodoReminder(
      task: reminderTaskSpecOf(task),
      settings: settings,
      zone: _deps.zone,
      nowMs: nowMs,
    );
    final ledger = ledgerOf(task);
    final notificationAllowed = await _deps.publisher.canNotify();
    final outcome = evaluatePublishGate(
      GateFacts(
        exists: task != null,
        done: task?['done'] == true,
        reminderConfigured: task != null && task['reminder'] != null,
        revisionCurrent:
            task != null &&
            todoNormalizeDeadlineRevision(task['deadlineRevision']) ==
                (payload.deadlineRevision ?? -1),
        plan: plan,
        nowMs: nowMs,
        notificationAllowed: notificationAllowed,
        ledgerState: ledger?['state'] as String?,
        payloadGeneration: payload.generation,
        ledgerGeneration: ledger == null ? 0 : _generationOf(ledger),
        settings: settings,
        zone: _deps.zone,
        reminderSwitchOn: await _switchReader(),
      ),
    );
    // 过期原生回调也可能落在歧义时区、免打扰或超窗分支，不允许它改写终局。
    if (outcome.verdict != 'drop' &&
        const {'consumed', 'skipped', 'canceled'}.contains(ledger?['state'])) {
      return GateOutcome(
        verdict: 'drop',
        reason: ledger?['state'] == 'consumed' ? 'alreadyConsumed' : 'terminal',
      );
    }
    await _apply(todoId: todoId, task: task, ledger: ledger, outcome: outcome);
    return outcome;
  }

  /// 日程 alarm 触发回调（P1-1 分支）。
  ///
  /// ⚠️ 与待办分支的差异只有三处：① 对象是日程事件（重读日程库）；
  ///   ② 计划由 [planScheduleReminder] 算（下一场发生日 + 开始时刻）；
  ///   ③ 认领不写待办提醒账——标记在事件自身的 `lastRemindedAtMs` 上
  ///   （`consumed` 同义；发布失败回滚该标记，残留态可查）。
  ///   裁决本身是同一份 [evaluatePublishGate]（八关同一口径）。
  Future<GateOutcome> _handleScheduleCallback(
    TodoAlarmPayload payload,
    String alarmId,
  ) async {
    final eventId = scheduleEventIdOf(alarmId) ?? '';
    final store = _deps.session.service.scheduleStore;
    final read = await store.loadState();
    if (ScheduleStore.isReadError(read.state)) {
      return const GateOutcome(verdict: 'drop', reason: 'readFailed');
    }
    ScheduleEvent? event;
    for (final candidate in read.events) {
      if (candidate.id == eventId) event = candidate;
    }
    final nowMs = _deps.nowMs();
    final settings = event?.reminder?['channel'] == 'alarm'
        ? const ReminderGlobalSettings(dndEnabled: false)
        : _deps.settings();
    final plan = event == null
        ? const ReminderPlan(state: 'none', mode: 'off')
        : planScheduleReminder(
            event: event,
            occurrenceDate: payload.dateKey,
            settings: settings,
            zone: _deps.zone,
            nowMs: nowMs,
          );
    final notificationAllowed = await _deps.publisher.canNotify();
    final outcome = evaluatePublishGate(
      GateFacts(
        exists: event != null,
        done: false,
        reminderConfigured: event != null && event.reminder != null,
        revisionCurrent:
            event != null &&
            event.updatedAt == (payload.deadlineRevision ?? -1),
        plan: plan,
        nowMs: nowMs,
        notificationAllowed: notificationAllowed,
        ledgerState:
            event != null &&
                event.lastRemindedAtMs != null &&
                event.lastRemindedAtMs == plan.basePointEpoch
            ? 'consumed'
            : null,
        payloadGeneration: payload.generation,
        ledgerGeneration: 0,
        settings: settings,
        zone: _deps.zone,
        reminderSwitchOn: await _switchReader(),
      ),
    );
    return _applySchedule(
      event: event,
      plan: plan,
      outcome: outcome,
      occurrenceDate: payload.dateKey,
    );
  }

  /// 按裁决落日程效果。顺延未排上时回报 drop，不能把过期的目标报成已排。
  Future<GateOutcome> _applySchedule({
    String? occurrenceDate,
    required ScheduleEvent? event,
    required ReminderPlan plan,
    required GateOutcome outcome,
  }) async {
    switch (outcome.verdict) {
      case 'drop':
      case 'blockedPermission':
      case 'suspend':
      case 'skip':
        return outcome;
      case 'reconcile':
        // 旧 generation / 载荷不完整 → 全量重排（按当前时间重算）。
        await const ScheduleReminderSync().syncAll(
          session: _deps.session,
          zone: _deps.zone,
          settings: _deps.settings,
          bridge: _deps.bridge,
          nowMs: _deps.nowMs,
        );
        return outcome;
      case 'defer':
        final target = outcome.deferredToEpoch;
        if (target == null ||
            event == null ||
            !await const ScheduleReminderSync().scheduleDeferral(
              deps: _deps,
              expected: event,
              target: target,
            )) {
          return const GateOutcome(
            verdict: 'drop',
            reason: 'deferNotScheduled',
          );
        }
        return outcome;
      case 'claimAndPublish':
        if (event == null || plan.basePointEpoch == null) return outcome;
        await _claimAndPublishSchedule(
          event: event,
          plan: plan,
          occurrenceDate: occurrenceDate,
        );
        return outcome;
      default:
        return outcome;
    }
  }

  /// 门 7 + 门 8（日程版）：认领在前 → 发布 → 失败回滚认领。
  ///
  /// ⚠️ 标题 / 时间文案全部**重读权威库**取（不信任触发时的快照，§3.6）。
  Future<void> _claimAndPublishSchedule({
    String? occurrenceDate,
    required ScheduleEvent event,
    required ReminderPlan plan,
  }) async {
    final basePoint = plan.basePointEpoch!;
    final commands = ScheduleCommands(_deps.session.service.scheduleStore);
    final claim = await commands.markReminded(
      event.id,
      basePoint,
      expectedEvent: event,
      currentBasePoint: (live) => planScheduleReminder(
        event: live,
        occurrenceDate: occurrenceDate,
        settings: _deps.settings(),
        zone: _deps.zone,
        nowMs: _deps.nowMs(),
      ).basePointEpoch,
    );
    if (!claim.ok) return; // 竞态已认领 / 写盘失败 → 丢弃，不发布。
    final read = await _deps.session.service.scheduleStore.loadState();
    final current = ScheduleStore.isReadError(read.state)
        ? null
        : _scheduleOf(read.events, event.id);
    final claimed = (claim.data as Map)['claimed'] as ScheduleEvent;
    if (current == null || !sameRaw(current.toMap(), claimed.toMap())) return;
    final title = current.title;
    final ok = await _deps.publisher.publish(
      TodoReminderPublishRequest(
        todoId: scheduleAlarmIdOf(event.id),
        deadlineRevision: current.updatedAt,
        generation: 0,
        title: title,
        body: _scheduleCopyOf(current),
        sound: _scheduleSoundOf(current),
        ringing: current.reminder?['channel'] == 'alarm',
      ),
    );
    if (!ok) {
      // 发布失败 → 回滚认领（补投走下次对账重排；不留「已消费未发布」残留）。
      await commands.unmarkReminded(
        event.id,
        basePoint,
        expectedClaim: claimed,
      );
    }
  }

  ScheduleEvent? _scheduleOf(List<ScheduleEvent> events, String eventId) {
    for (final event in events) {
      if (event.id == eventId) return event;
    }
    return null;
  }

  /// 按裁决落效果（账写入 / 顺延排程 / 转对账；认领与发布在认领裁决里）。
  Future<void> _apply({
    required String todoId,
    required Map<String, dynamic>? task,
    required Map<String, dynamic>? ledger,
    required GateOutcome outcome,
  }) async {
    switch (outcome.verdict) {
      case 'drop':
      case 'blockedPermission':
        // 不写账、不发布（受阻不认领保留资格；PRO-AC-29）。
        return;
      case 'reconcile':
        // 旧 generation → 转对账（§3.4）：按当前时间重算，由门决定迟发/跳过/挂起。
        _reconciler ??= RecoveryReconciler(deps: _deps);
        await _reconciler!.reconcile(source: 'scan', todoId: todoId);
        return;
      case 'suspend':
        // 挂起不消费（U22）：仅该条置 timeNeedsConfirmation，保留原数据。
        await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'timeNeedsConfirmation',
          });
        }, expectedTask: task);
        return;
      case 'skip':
        // 超窗 → skipped（如实可查；PRO-AC-29/30：已认领的补投放弃也标 skipped）。
        await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'skipped',
          });
        }, expectedTask: task);
        return;
      case 'defer':
        final target = outcome.deferredToEpoch;
        if (target == null) return;
        final saved = await mutateTaskLedger(_store, todoId, (current) {
          return mergeLedgerPatch(current, <String, dynamic>{
            'state': 'deferred',
            'deferredToEpoch': target,
            'deferralReason': 'dnd',
          });
        }, expectedTask: task);
        if (saved['ok'] != true) return;
        // 排一条顺延 alarm（精确到顺延目标；§3.2）。排程失败不回滚挂起态——
        // deferred 账仍在，周期扫描的 todo 对账段会再评估（不假报已排即可）。
        await ReminderCommander(_deps).guardedBridge(
          todoId,
          saved['observedTask'] as Map<String, dynamic>,
          () => _deps.bridge.schedule(
            TodoAlarmPayload(
              source: 'alarm',
              todoId: todoId,
              ringing:
                  todoNormalizeReminder(task?['reminder'])?['channel'] ==
                  'alarm',
              deadlineRevision: task == null
                  ? null
                  : todoNormalizeDeadlineRevision(task['deadlineRevision']),
              generation: _generationOf(ledger ?? const <String, dynamic>{}),
            ),
            target,
          ),
        );
        return;
      case 'claimAndPublish':
        if (task != null) await _claimAndPublish(todoId, task);
        return;
      default:
        return;
    }
  }

  /// 端口与投递同寿命。持有者退出后首发可补投，已领过补投资格的仍不能再领。
  static bool inFlight(TodoDelivery? delivery) =>
      delivery != null &&
      delivery.pending &&
      StoreOperationOwner.active(delivery.process, delivery.port);

  /// 首发和补投前的资格复核。已完成任务不再发出通知。
  static bool sameClaim(
    Map<String, dynamic>? task,
    Map<String, dynamic> claimed,
  ) {
    if (task == null ||
        task['id'] != claimed['id'] ||
        task['done'] == true ||
        todoNormalizeDeadlineRevision(task['deadlineRevision']) !=
            todoNormalizeDeadlineRevision(claimed['deadlineRevision'])) {
      return false;
    }
    final current = ledgerOf(task);
    final expected = ledgerOf(claimed);
    return current?['state'] == 'consumed' &&
        current?['publishState'] != 'ok' &&
        ledgerGenerationOf(current) == ledgerGenerationOf(expected) &&
        current?['consumedAtEpoch'] == expected?['consumedAtEpoch'];
  }

  /// 首发和补投共用认领、重读和结果回写。补投只领取一次投递权，保留原消费时刻。
  Future<bool> retryClaim(Map<String, dynamic> task, TodoDelivery? observed) =>
      _claimAndPublish(
        task['id'] as String,
        task,
        retry: true,
        observed: observed,
      );

  Future<bool> _claimAndPublish(
    String todoId,
    Map<String, dynamic> expected, {
    bool retry = false,
    TodoDelivery? observed,
  }) async {
    final revision = todoNormalizeDeadlineRevision(
      expected['deadlineRevision'],
    );
    final generation = ledgerGenerationOf(ledgerOf(expected));
    final owner = StoreOperationOwner();
    try {
      late TodoDelivery delivery;
      late Map<String, dynamic> claimed;
      final result = await _store.mutateWithDeliveries((tasks, deliveries) {
        final index = tasks.indexWhere((task) => task['id'] == todoId);
        if (index < 0 || !sameReminderTask(tasks[index], expected)) return null;
        final current = ledgerOf(tasks[index]);
        if (retry) {
          final live = deliveries[todoId];
          if (!sameClaim(tasks[index], expected) ||
              live != observed ||
              live?.retry == true ||
              inFlight(live)) {
            return null;
          }
        } else {
          if (current?['state'] == 'consumed') return null;
          tasks[index] = {
            ...tasks[index],
            'ledger': mergeLedgerPatch(current, {
              'state': 'consumed',
              'consumedAtEpoch': _deps.nowMs(),
              'publishState': 'publishFailed',
            }),
          };
        }
        claimed = tasks[index];
        delivery = (
          revision: revision,
          generation: generation,
          consumedAt: ledgerOf(claimed)?['consumedAtEpoch'] as int?,
          process: owner.process,
          port: owner.port,
          retry: retry,
          pending: true,
        );
        deliveries[todoId] = delivery;
        return tasks;
      });
      if (result['ok'] != true) return false;
      final read = await _store.loadState();
      final task = _taskOf(read.tasks, todoId);
      if (TodoStore.isReadError(read.state) ||
          read.deliveries[todoId] != delivery ||
          task == null ||
          !sameClaim(task, claimed)) {
        return false;
      }
      final ok = await _deps.publisher.publish(
        TodoReminderPublishRequest(
          todoId: todoId,
          deadlineRevision: revision,
          generation: generation,
          title: task['title'] is String ? task['title'] as String : '',
          body: _deadlineCopyOf(task),
          sound: _soundOf(task),
          ringing:
              todoNormalizeReminder(task['reminder'])?['channel'] == 'alarm',
        ),
      );
      await _store.mutateWithDeliveries((tasks, deliveries) {
        final index = tasks.indexWhere((row) => row['id'] == todoId);
        // 发布已发生，只看结果是否仍属于这笔投递。完成任务不撤销已经发出的通知事实。
        if (index < 0 || deliveries[todoId] != delivery) return null;
        final ledger = ledgerOf(tasks[index]);
        if (ledger == null ||
            ledgerGenerationOf(ledger) != delivery.generation ||
            ledger['consumedAtEpoch'] != delivery.consumedAt) {
          return null;
        }
        if (ok) {
          tasks[index] = {
            ...tasks[index],
            'ledger': mergeLedgerPatch(ledger, {'publishState': 'ok'}),
          };
          deliveries.remove(todoId);
        } else {
          deliveries[todoId] = (
            revision: revision,
            generation: generation,
            consumedAt: delivery.consumedAt,
            process: delivery.process,
            port: delivery.port,
            retry: retry,
            pending: false,
          );
        }
        return tasks;
      });
      return true;
    } finally {
      owner.close();
    }
  }

  TodoStore get _store => _deps.session.service.todoStore;

  Map<String, dynamic>? _taskOf(
    List<Map<String, dynamic>> tasks,
    String todoId,
  ) {
    for (final t in tasks) {
      if (t['id'] == todoId) return t;
    }
    return null;
  }
}

/// 截止文案（S4 最小口径；S5 承接 `notify_copy` 的完整文案扩展）。
String _deadlineCopyOf(Map<String, dynamic>? task) {
  final due = task?['dueISO'];
  if (due is! String || due.isEmpty) return '';
  final time = task?['dueTime'];
  return '截止 $due${time is String && time.isNotEmpty ? ' $time' : ''}';
}

/// 日程提醒文案（P1-1：开始时间 + 地点；标题不进正文）。
String _scheduleCopyOf(ScheduleEvent event) {
  final when = '${event.startDate} ${scheduleDisplayTime(event)}';
  final location = event.location;
  if (location == null || location.isEmpty) return '日程 $when';
  return '日程 $when · $location';
}

/// 日程单条声音覆盖（透传给 S5 的渠道路由；与待办同口径）。
String _scheduleSoundOf(ScheduleEvent event) {
  final reminder = event.reminder;
  if (reminder != null && reminder['sound'] is String) {
    return reminder['sound']! as String;
  }
  return 'silent';
}

/// 单条声音覆盖（透传给 S5 的渠道路由）。
String _soundOf(Map<String, dynamic>? task) {
  final reminder = task?['reminder'];
  if (reminder is Map && reminder['sound'] is String) {
    return reminder['sound']! as String;
  }
  return 'silent';
}

int _generationOf(Map<String, dynamic> ledger) {
  final v = ledger['generation'];
  return v is num && v.isFinite && v >= 0 ? v.toInt() : 0;
}
