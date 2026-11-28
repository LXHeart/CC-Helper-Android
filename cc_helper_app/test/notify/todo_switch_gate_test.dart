// ============================================================================
// test/notify/todo_switch_gate_test.dart —— 批 10 S10-6 · AD-030
// 「待办到期提醒」总开关接入**待办发布链**
// ----------------------------------------------------------------------------
// 依据：AD-030（待办提醒总开关补实现；与物品链分开）+ AUX-AC-19 候选口径
//       「关闭 todo 总开关阻止 todo 发布、expiry 不变」+ PRO-AC-29（受阻不认领）
//       + §3.5（发布门八关的处置语义）。
//
// 【覆盖】
//   · 纯决策层：`reminderSwitchOn: false` → `drop(reminderSwitchOff)`，
//     **优先于**对象 / 版本 / 时间窗判定（用户显式意图在前）；
//   · 编排层（**真实 `TodoPublishGate`**，只注入开关读取口，不复制判定逻辑）：
//     关 → 不发布、账仍 scheduled（不消费、不写账、不撤桥）→ 候下次开启；
//     重开 → 同一载荷照常认领并发布一次；
//   · 生产读取口 `readTodoReminderSwitch`：未设置 → 开；显式关 → 关。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/publish_gate.dart';
import 'package:cc_helper_app/notify/recovery_reconciler.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart' show ledgerOf;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/settings/settings_models.dart'
    show resolveTodoDefaultTiming;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

/// UTC+8 固定偏移（无 DST）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 本地墙钟 → epoch（UTC+8）。
int local(int y, int m, int d, int hh, int mm, [int ss = 0, int ms = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss, ms);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

/// 无免打扰。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

void main() {
  setUp(resetCoreDb);

  // ── 纯决策层 ───────────────────────────────────────────────────────────
  group('纯决策层 · 总开关关 → drop(reminderSwitchOff)', () {
    final inSlot = local(2030, 6, 20, 15, 0, 20);
    final plan = planTodoReminder(
      task: const ReminderTaskSpec(
        dueDate: '2030-06-20',
        dueTime: '15:00',
        reminder: ReminderConfigSpec(mode: 'atDeadline'),
      ),
      settings: noDnd,
      zone: zone,
      nowMs: inSlot,
    );

    GateFacts facts({bool switchOn = true}) => GateFacts(
      exists: true,
      done: false,
      reminderConfigured: true,
      revisionCurrent: true,
      plan: plan,
      nowMs: inSlot,
      notificationAllowed: true,
      ledgerState: 'scheduled',
      payloadGeneration: 1,
      ledgerGeneration: 1,
      settings: noDnd,
      zone: zone,
      reminderSwitchOn: switchOn,
    );

    test('开 → 照常走到认领发布', () {
      expect(evaluatePublishGate(facts()).verdict, 'claimAndPublish');
    });

    test('关 → drop(reminderSwitchOff)', () {
      final outcome = evaluatePublishGate(facts(switchOn: false));
      expect(outcome.verdict, 'drop');
      expect(outcome.reason, 'reminderSwitchOff');
    });

    test('关**优先于**其它关：对象已删 / 旧版本 / 权限受阻也先报总开关', () {
      final off = GateFacts(
        exists: false,
        done: true,
        reminderConfigured: false,
        revisionCurrent: false,
        plan: plan,
        nowMs: inSlot,
        notificationAllowed: false,
        ledgerState: 'consumed',
        payloadGeneration: null,
        ledgerGeneration: 1,
        settings: noDnd,
        zone: zone,
        reminderSwitchOn: false,
      );
      final outcome = evaluatePublishGate(off);
      expect(outcome.verdict, 'drop');
      expect(
        outcome.reason,
        'reminderSwitchOff',
        reason: '用户显式关上 → 任何对象态都不该先报别的理由',
      );
    });
  });

  // ── 编排层（真实门，只注入开关）─────────────────────────────────────────
  group('编排层 · 关开关 → 不投递且不改账；重开 → 照常发布', () {
    StackFixture stack({required int nowMs}) {
      final raw = FakeRawStore();
      final todoStore = TodoStore(rawStore: raw);
      final service = StorageService(rawStore: raw, todoStore: todoStore);
      return StackFixture(
        raw: raw,
        store: todoStore,
        bridge: FakeTodoAlarmGateway(),
        publisher: FakeTodoReminderPublisher(),
        session: StorageSession(service),
        nowMs: nowMs,
      );
    }

    test('总开关关 → 不发布、账仍 scheduled（不消费 / 不写账 / 不撤桥）', () async {
      const id = 't-switch-off';
      final st = stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id);

      st.switchOn = false;
      final outcome = await st.gate.handleCallback(alarmPayload(id));
      expect(outcome.verdict, 'drop');
      expect(outcome.reason, 'reminderSwitchOff');
      expect(st.publisher.published, isEmpty, reason: '关闭 → 不投递');
      expect(
        ledgerOf(await st.task(id))?['state'],
        'scheduled',
        reason: '不改账：不认领不消费（候下次开启）',
      );
      expect(st.bridge.cancelled, isEmpty, reason: '关总开关不撤桥（不是单条关闭）');
    });

    test('重开 → 同一载荷照常认领并发布一次', () async {
      const id = 't-switch-on';
      final st = stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id);

      st.switchOn = false;
      await st.gate.handleCallback(alarmPayload(id));
      expect(st.publisher.published, isEmpty);

      st.switchOn = true;
      final second = await st.gate.handleCallback(alarmPayload(id));
      expect(second.verdict, 'claimAndPublish');
      expect(st.publisher.published, hasLength(1));
      final ledger = ledgerOf(await st.task(id));
      expect(ledger?['state'], 'consumed');
      expect(ledger?['publishState'], 'ok');
    });
  });

  // ── 补投路径（reconciler.republish）也受总开关约束 ────────────────────
  group('补投 · 关开关不补投、不改账；重开 → 补投恢复', () {
    /// 残留 consumed + publishFailed 的一条任务（认领成功但发布失败）。
    Future<_RepublishFixture> fixture() async {
      final raw = FakeRawStore();
      final todoStore = TodoStore(rawStore: raw);
      final service = StorageService(rawStore: raw, todoStore: todoStore);
      final bridge = FakeTodoAlarmGateway();
      final publisher = FakeTodoReminderPublisher();
      final deps = TodoAlarmDeps(
        session: StorageSession(service),
        zone: zone,
        settings: () => noDnd,
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(
          local(2030, 6, 20, 15, 0, 20),
          isUtc: true,
        ),
      );
      // 直接播种残留态（避免依赖首次触发路径）。
      final result = await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final task = todoMakeTaskV2(<String, dynamic>{
          'id': 't-repub',
          'title': '买菜',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2030-06-20',
          'now': DateTime.now(),
        });
        task['dueTime'] = '15:00';
        task['reminder'] = <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'inherit',
        };
        task['deadlineRevision'] = 1;
        task['ledger'] = <String, dynamic>{
          'generation': 1,
          'state': 'consumed',
          'publishState': 'publishFailed',
        };
        return <Map<String, dynamic>>[...tasks, task];
      });
      if (result['ok'] != true) throw StateError('seed failed');
      return _RepublishFixture(todoStore, bridge, publisher, deps);
    }

    test('开关关 → 不补投、账保持 consumed+publishFailed', () async {
      final f = await fixture();
      const switchOn = false;
      final reconciler = RecoveryReconciler(
        deps: f.deps,
        switchReader: () async => switchOn,
      );

      await reconciler.reconcile(source: 'scan');
      expect(f.publisher.published, isEmpty, reason: '总开关关 → 补投也不发');
      final ledger = ledgerOf(await f.task());
      expect(ledger?['state'], 'consumed', reason: '不改账');
      expect(ledger?['publishState'], 'publishFailed', reason: '保持残留候下次开启');
      expect(f.bridge.scheduled, isEmpty, reason: '不排顺延 alarm（没走到那条分支）');
    });

    test('重新开启 → 同一周期补投恢复（发布 → publishState=ok）', () async {
      final f = await fixture();
      var switchOn = false;
      final reconciler = RecoveryReconciler(
        deps: f.deps,
        switchReader: () async => switchOn,
      );
      await reconciler.reconcile(source: 'scan');
      expect(f.publisher.published, isEmpty);

      switchOn = true;
      await reconciler.reconcile(source: 'scan');
      expect(f.publisher.published, hasLength(1), reason: '开启后补投一次');
      final ledger = ledgerOf(await f.task());
      expect(ledger?['publishState'], 'ok');
    });
  });

  // ── 生产读取口 ─────────────────────────────────────────────────────────
  group('readTodoReminderSwitch（生产口径：轻偏好）', () {
    test('未设置 → 开（与「关闭」主动作相反：读不到不静默停提醒）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(await readTodoReminderSwitch(), isTrue);
    });

    test('显式关 → 关；显式开 → 开', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.todoReminderEnabled: false,
      });
      expect(await readTodoReminderSwitch(), isFalse);
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.todoReminderEnabled: true,
      });
      expect(await readTodoReminderSwitch(), isTrue);
    });
  });

  // ── 与物品链分键 ───────────────────────────────────────────────────────
  group('与物品链分键（AD-030 语义收窄）', () {
    test('待办开关是轻偏好键，不是信封 db[notify]；两套闭集不互认', () {
      expect(
        SettingsPrefKeys.todoReminderEnabled.startsWith('cc_helper.'),
        isTrue,
      );
      expect(
        resolveTodoDefaultTiming('15'),
        '1d',
        reason: '物品链阈值（天数）不是待办提前量，不互认',
      );
    });
  });
}

/// 编排层夹具（真实 `TodoPublishGate`，只注入开关读取口）。
class StackFixture {
  /// 构造。
  StackFixture({
    required this.raw,
    required this.store,
    required this.bridge,
    required this.publisher,
    required StorageSession session,
    required int nowMs,
  }) {
    deps = TodoAlarmDeps(
      session: session,
      zone: zone,
      settings: () => noDnd,
      bridge: bridge,
      publisher: publisher,
      now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    gate = TodoPublishGate(deps, switchReader: () async => switchOn);
  }

  /// 内存后端。
  final FakeRawStore raw;

  /// 待办存储。
  final TodoStore store;

  /// fake 桥。
  final FakeTodoAlarmGateway bridge;

  /// fake 发布口。
  final FakeTodoReminderPublisher publisher;

  /// 总开关状态（测试可切）。
  bool switchOn = true;

  /// 依赖束。
  late final TodoAlarmDeps deps;

  /// **真实发布门**（开关读取口注入）。
  late final TodoPublishGate gate;

  /// 读回任务。
  Future<Map<String, dynamic>?> task(String id) async {
    final read = await store.loadState();
    for (final t in read.tasks) {
      if (t['id'] == id) return t;
    }
    return null;
  }
}

/// 补投夹具（残留 consumed+publishFailed 一条）。
class _RepublishFixture {
  _RepublishFixture(this.store, this.bridge, this.publisher, this.deps);

  final TodoStore store;
  final FakeTodoAlarmGateway bridge;
  final FakeTodoReminderPublisher publisher;
  final TodoAlarmDeps deps;

  Future<Map<String, dynamic>?> task() async {
    final read = await store.loadState();
    for (final t in read.tasks) {
      if (t['id'] == 't-repub') return t;
    }
    return null;
  }
}

/// alarm 载荷（默认 generation 1 / revision 1）。
TodoAlarmPayload alarmPayload(
  String id, {
  int deadlineRevision = 1,
  int generation = 1,
}) {
  return TodoAlarmPayload(
    source: 'alarm',
    todoId: id,
    deadlineRevision: deadlineRevision,
    generation: generation,
  );
}

/// 播种一条「已建立排程」的截止时任务（账 scheduled / gen 1）。
Future<void> seedAtDeadline(
  TodoStore store,
  String id, {
  String dueTime = '15:00',
  int deadlineRevision = 1,
}) async {
  final result = await store.mutate((List<Map<String, dynamic>> tasks) {
    final task = todoMakeTaskV2(<String, dynamic>{
      'id': id,
      'title': '买菜',
      'source': todoSourceManual,
      'createdAt': 0,
      'dueISO': '2030-06-20',
      'done': false,
      'now': DateTime.now(),
    });
    task['dueTime'] = dueTime;
    task['reminder'] = <String, dynamic>{
      'mode': 'atDeadline',
      'sound': 'inherit',
    };
    task['deadlineRevision'] = deadlineRevision;
    task['ledger'] = <String, dynamic>{'generation': 1, 'state': 'scheduled'};
    return <Map<String, dynamic>>[...tasks, task];
  });
  if (result['ok'] != true) {
    throw StateError('seedAtDeadline failed: ${result['reason']}');
  }
}
