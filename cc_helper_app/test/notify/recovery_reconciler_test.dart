// ============================================================================
// test/notify/recovery_reconciler_test.dart —— 恢复对账**矩阵**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.4（A/B/C 三类、
//       计划点仍未来重排 gen+1 / 窗内受控迟发 / 超窗 skipped / DND deferred /
//       DST 仅该条挂起 / 恢复不重置消费不新建额度）+ 需求稿 §8.8 矩阵 +
//       PRO-AC-30/44/50/66/69/70（确定性层）。
//
// 【分层】
//   · 纯矩阵 [decideRecovery]：受控时钟表驱动；
//   · 编排层 [RecoveryReconciler]：内存会话 + fake 桥 / 发布口——断言账与桥的
//     真实效果。设备系统证据（boot 解锁时序 / Doze / OEM）归模拟器与真机。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/reminder_zone_tz.dart';
import 'package:cc_helper_app/notify/recovery_reconciler.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart';
import 'package:cc_helper_app/notify/publish_gate.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

/// UTC+8 固定偏移（无 DST）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 无免打扰。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

/// 开免打扰（默认 22:00–08:00，顺延目标 08:05；B04-2 补投门用）。
const ReminderGlobalSettings dndOn = ReminderGlobalSettings(dndEnabled: true);

int local(int y, int m, int d, int hh, int mm, [int ss = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

void main() {
  setUp(resetCoreDb);

  group('纯矩阵 · decideRecovery（表驱动）', () {
    ReminderPlan planOfState(String state, {int now = 0}) {
      // 借真实 Planner 造计划：截止时模式 [07:00, 08:00) 2030-06-20。
      return planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '07:00',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: noDnd,
        zone: zone,
        nowMs: now,
      );
    }

    final futurePlanPoint = local(2030, 6, 19, 12, 0); // 基础点（07:00）之前
    final plan = planOfState('scheduled', now: futurePlanPoint);

    test('reminder 未配置 → 永不进入 A（AD-029②）', () {
      final d = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: false,
          plan: plan,
          ledgerState: null,
          ledgerPublishState: null,
          nowMs: futurePlanPoint,
          retryAttempted: false,
        ),
      );
      expect(d.action, 'noop');
      expect(d.reason, 'notConfigured');
    });

    test('B 类：已完成 / 不存在 → noop 撤残留（PRO-AC-25/41）', () {
      for (final (exists, done) in <(bool, bool)>[
        (true, true),
        (false, false),
      ]) {
        final d = decideRecovery(
          RecoveryFacts(
            taskExists: exists,
            done: done,
            reminderConfigured: true,
            plan: plan,
            ledgerState: 'scheduled',
            ledgerPublishState: null,
            nowMs: futurePlanPoint,
            retryAttempted: false,
          ),
        );
        expect(d.action, 'noop', reason: 'exists=$exists done=$done');
        expect(d.reason, 'inactive');
      }
    });

    test('无账（备份恢复 C 类）+ 计划未来 → rearm（ledger 仅参考不绕门）', () {
      final d = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: plan,
          ledgerState: null,
          ledgerPublishState: null,
          nowMs: futurePlanPoint,
          retryAttempted: false,
        ),
      );
      expect(d.action, 'rearm');
      expect(d.reason, 'freshPlan');
    });

    test('终局账不复活：skipped / canceled / unplanned → noop（回拨不追发）', () {
      for (final state in <String>['skipped', 'canceled', 'unplanned']) {
        final d = decideRecovery(
          RecoveryFacts(
            taskExists: true,
            done: false,
            reminderConfigured: true,
            plan: plan,
            ledgerState: state,
            ledgerPublishState: null,
            nowMs: futurePlanPoint,
            retryAttempted: false,
          ),
        );
        expect(d.action, 'noop', reason: state);
        expect(d.reason, 'terminal:$state');
      }
    });

    test('consumed+ok → 不动（不重发，PRO-AC-22）', () {
      final d = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: plan,
          ledgerState: 'consumed',
          ledgerPublishState: 'ok',
          nowMs: futurePlanPoint,
          retryAttempted: false,
        ),
      );
      expect(d.action, 'noop');
      expect(d.reason, 'consumed:ok');
    });

    test('consumed+publishFailed：窗内 → republish；超窗 → skip；已试 → 不再补', () {
      // 窗内：slot = 2030-06-20 07:00:00–08:00。
      final inWindow = planOfState('consumed', now: futurePlanPoint);
      final d1 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: inWindow,
          ledgerState: 'consumed',
          ledgerPublishState: 'publishFailed',
          nowMs: local(2030, 6, 20, 7, 0, 20),
          retryAttempted: false,
        ),
      );
      expect(d1.action, 'republish');

      final d2 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: inWindow,
          ledgerState: 'consumed',
          ledgerPublishState: 'publishFailed',
          nowMs: local(2030, 6, 20, 7, 0, 20),
          retryAttempted: true,
        ),
      );
      expect(d2.action, 'noop');
      expect(d2.reason, 'republishAlreadyAttempted');

      // 超窗（08:05）→ 补投放弃标 skipped（PRO-AC-30）。
      final d3 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: inWindow,
          ledgerState: 'consumed',
          ledgerPublishState: 'publishFailed',
          nowMs: local(2030, 6, 20, 8, 5),
          retryAttempted: false,
        ),
      );
      expect(d3.action, 'skip');
      expect(d3.reason, 'republishOutOfWindow');
    });

    test('A 类：重算变 DST 歧义 → suspend 仅该条（U22）', () {
      tz_data.initializeTimeZones();
      final ny = TzdataReminderZone.tryOf('America/New_York')!;
      final gapPlan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2027-03-14',
          dueTime: '02:30',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: noDnd,
        zone: ny,
        nowMs: DateTime.utc(2027, 3, 1).millisecondsSinceEpoch,
      );
      expect(gapPlan.state, 'timeNeedsConfirmation');
      final d = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: gapPlan,
          ledgerState: 'scheduled',
          ledgerPublishState: null,
          nowMs: DateTime.utc(2027, 3, 1).millisecondsSinceEpoch,
          retryAttempted: false,
        ),
      );
      expect(d.action, 'suspend');
      expect(d.reason, 'dstUnresolved');
    });

    test('PRO-AC-70 消歧恢复：确认后回资格门重评（窗内可恢复 / 超窗跳过）', () {
      final d1 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: plan,
          ledgerState: 'timeNeedsConfirmation',
          ledgerPublishState: null,
          nowMs: futurePlanPoint,
          retryAttempted: false,
        ),
      );
      expect(d1.action, 'rearm');
      expect(d1.reason, 'disambiguated');

      // 基础点已过但仍在窗内（07:00:30）→ 迟发可恢复。
      final lateUnplanned = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '07:00',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: noDnd,
        zone: zone,
        nowMs: local(2030, 6, 20, 7, 0, 30),
      );
      final d2 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: lateUnplanned,
          ledgerState: 'timeNeedsConfirmation',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 20, 7, 0, 30),
          retryAttempted: false,
        ),
      );
      expect(d2.action, 'latePublish', reason: 'PRO-AC-70「有效者可恢复」');

      // 已超窗（次日）→ 跳过（不补发超窗历史）。
      final d3 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: lateUnplanned,
          ledgerState: 'timeNeedsConfirmation',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 21, 12, 0),
          retryAttempted: false,
        ),
      );
      expect(d3.action, 'skip');
      expect(d3.reason, 'disambiguatedOutOfWindow');
    });

    test('A 类三岔：计划点仍未来 rearm / 窗内 latePublish / 超窗 skip', () {
      // ⚠️ 计划必须在**每个评估时刻**现算（planner 的资格状态依赖 now）。
      final planAt06 = planOfState('scheduled', now: local(2030, 6, 20, 6, 0));
      final d1 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: planAt06,
          ledgerState: 'scheduled',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 20, 6, 0), // 计划点（07:00）仍未来
          retryAttempted: false,
        ),
      );
      expect(d1.action, 'rearm');
      expect(d1.reason, 'plannedStillFuture');

      final planAtSlot = planOfState(
        'scheduled',
        now: local(2030, 6, 20, 7, 0, 20),
      );
      final d2 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: planAtSlot,
          ledgerState: 'scheduled',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 20, 7, 0, 20), // 已过计划点、仍在 [S,E)
          retryAttempted: false,
        ),
      );
      expect(d2.action, 'latePublish');
      expect(d2.reason, 'withinWindow');

      final planAt09 = planOfState('scheduled', now: local(2030, 6, 20, 9, 0));
      final d3 = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: planAt09,
          ledgerState: 'scheduled',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 20, 9, 0), // 超窗（迟到了，但不设小时宽限）
          retryAttempted: false,
        ),
      );
      expect(d3.action, 'skip');
      expect(d3.reason, 'outOfWindow');
    });

    test('A 类非截止模式：now < D 且已过基础点 → 迟发（无固定宽限，PRO-AC-44/50）', () {
      // offset 1h：截止 2030-06-20 19:00，基础点 18:00；迟至 18:40 恢复。
      final offsetPlan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '19:00',
          reminder: ReminderConfigSpec(mode: 'offset', offset: '1h'),
        ),
        settings: noDnd,
        zone: zone,
        nowMs: local(2030, 6, 20, 18, 40), // 在恢复时刻现算
      );
      final d = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: false,
          reminderConfigured: true,
          plan: offsetPlan,
          ledgerState: 'scheduled',
          ledgerPublishState: null,
          nowMs: local(2030, 6, 20, 18, 40),
          retryAttempted: false,
        ),
      );
      expect(d.action, 'latePublish');
    });
  });

  // =========================================================================
  group('编排层 · 恢复效果（boot / 权限恢复 / 备份）', () {
    late FakeRawStore raw;
    late TodoStore todoStore;
    late StorageSession session;
    late FakeTodoAlarmGateway bridge;
    late FakeTodoReminderPublisher publisher;
    late TodoAlarmDeps deps;
    var nowMs = 0;

    setUp(() {
      raw = FakeRawStore();
      todoStore = TodoStore(rawStore: raw);
      session = StorageSession(
        StorageService(rawStore: raw, todoStore: todoStore),
      );
      bridge = FakeTodoAlarmGateway();
      publisher = FakeTodoReminderPublisher();
      deps = TodoAlarmDeps(
        session: session,
        zone: zone,
        settings: () => noDnd,
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
    });

    Future<void> seedScheduled({
      required String id,
      int generation = 1,
      String ledgerState = 'scheduled',
      String? publishState,
      String dueTime = '15:00',
      String dueDate = '2030-06-20',
      Map<String, dynamic>? reminder,
    }) async {
      final result = await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final task = todoMakeTaskV2(<String, dynamic>{
          'id': id,
          'title': '买菜',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': dueDate,
          'done': false,
          'now': DateTime.now(),
        });
        task['dueTime'] = dueTime;
        task['reminder'] =
            reminder ??
            <String, dynamic>{'mode': 'atDeadline', 'sound': 'inherit'};
        task['deadlineRevision'] = 1;
        task['ledger'] = <String, dynamic>{
          'generation': generation,
          'state': ledgerState,
          'publishState': ?publishState,
        };
        return <Map<String, dynamic>>[...tasks, task];
      });
      if (result['ok'] != true) throw StateError('seed failed');
    }

    test('重启建账与同目标恢复失败均保留原生结果、截止版本、技术代和目标时刻', () async {
      nowMs = local(2030, 6, 19, 12, 0);
      await seedTask(
        todoStore,
        id: 'fresh',
        deadlineRevision: 5,
        dueTime: '16:00',
        reminder: {'mode': 'atDeadline'},
      );
      final reconciler = RecoveryReconciler(deps: deps);
      bridge.scheduleSucceeds = false;
      for (final reason in ['freshPlan', 'plannedStillFuture']) {
        final result = (await reconciler.reconcile(source: 'boot'))
            .entries
            .single;
        expect(result.action, 'rearm');
        expect(result.reason, reason);
        expect(result.bridgeOk, isFalse);
        expect(result.bridgeReason, 'bridgeScheduleFailed');
        expect(result.deadlineRevision, 5);
        expect(result.generation, 1);
        expect(result.plannedAtEpoch, local(2030, 6, 20, 16, 0));
      }
      bridge.scheduleSucceeds = true;
      final success = (await reconciler.reconcile(source: 'permission'))
          .entries
          .single;
      expect(success.bridgeOk, isTrue);
      expect(success.generation, 1);
    });

    test('完成后撤销失败仍落取消账，残留回调无效，普通同步重试清理并保留记录', () async {
      nowMs = local(2030, 6, 19, 12, 0);
      await seedScheduled(id: 'done');
      final commander = ReminderCommander(deps);
      await commander.syncAll();
      final old = bridge.lastPayload!;
      await todoStore.mutate(
        (tasks) => [
          {...tasks.single, 'done': true},
        ],
      );
      bridge.cancelSucceeds = false;
      final result = (await RecoveryReconciler(
        deps: deps,
      ).reconcile(source: 'boot')).entries.single;
      expect(result.bridgeOk, isFalse);
      expect(result.bridgeReason, 'bridgeCancelFailed');
      final canceled = (await todoStore.loadState()).tasks.single;
      expect(canceled['done'], isTrue);
      expect(ledgerOf(canceled)?['state'], 'canceled');
      nowMs = local(2030, 6, 20, 15, 0, 20);
      await TodoPublishGate(
        deps,
        switchReader: () async => true,
      ).handleCallback(old);
      expect(publisher.published, isEmpty);
      final retry = (await commander.syncAll()).single;
      expect(retry.bridgeOk, isFalse);
      expect(retry.reason, 'bridgeCancelFailed');
      bridge.cancelSucceeds = true;
      expect((await commander.syncAll()).single.bridgeOk, isTrue);
      await commander.syncAll();
      expect(bridge.cancelled, hasLength(3));
      final receipts = (await TodoStore(rawStore: raw).loadState()).alarms;
      expect(receipts['done']!.cancel, isTrue);
      expect(receipts['done']!.confirmed, isTrue);
      expect(receipts['done']!.failures, 2);
    });

    test('boot：计划点仍未来 → 重排（generation+1）并重排桥（§3.4）', () async {
      await seedScheduled(id: 't-boot', generation: 1);
      nowMs = local(2030, 6, 19, 12, 0); // 计划点 15:00 仍未来
      final reconciler = RecoveryReconciler(deps: deps);
      final report = await reconciler.reconcile(source: 'boot');
      expect(report.entries.single.action, 'rearm');
      final ledger = ledgerOf(await taskById(todoStore, 't-boot'));
      expect(ledger?['generation'], 2, reason: '重排 generation+1（不重置消费、不新建额度）');
      expect(ledger?['state'], 'scheduled');
      expect(bridge.scheduled.single.atMs, local(2030, 6, 20, 15, 0));
      expect(bridge.scheduled.single.payload.generation, 2);
    });

    test('boot：窗内迟发 → 过全门发布（PRO-AC-66；门 4 放行当前代）', () async {
      await seedScheduled(id: 't-late');
      nowMs = local(2030, 6, 20, 15, 0, 20); // 已过计划点、仍在槽内
      final reconciler = RecoveryReconciler(deps: deps);
      final report = await reconciler.reconcile(source: 'boot');
      expect(report.entries.single.action, 'latePublish');
      expect(publisher.published, hasLength(1));
      final ledger = ledgerOf(await taskById(todoStore, 't-late'));
      expect(ledger?['state'], 'consumed');
      expect(ledger?['publishState'], 'ok');
    });

    test('PRO-AC-69 作用域：挂起仅该条，其它正常任务不受影响', () async {
      // 一条 gap 任务（纽约 02:30）+ 一条正常任务。
      tz_data.initializeTimeZones();
      final nyDeps = TodoAlarmDeps(
        session: session,
        zone: TzdataReminderZone.tryOf('America/New_York')!,
        settings: () => noDnd,
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      final result = await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final gap = todoMakeTaskV2(<String, dynamic>{
          'id': 't-gap',
          'title': 'gap',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2027-03-14',
          'done': false,
          'now': DateTime.now(),
        });
        gap['dueTime'] = '02:30';
        gap['reminder'] = <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'inherit',
        };
        gap['deadlineRevision'] = 1;
        gap['ledger'] = <String, dynamic>{
          'generation': 1,
          'state': 'scheduled',
        };
        final ok = todoMakeTaskV2(<String, dynamic>{
          'id': 't-ok',
          'title': 'ok',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2030-06-20',
          'done': false,
          'now': DateTime.now(),
        });
        ok['dueTime'] = '15:00';
        ok['reminder'] = <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'inherit',
        };
        ok['deadlineRevision'] = 1;
        ok['ledger'] = <String, dynamic>{'generation': 1, 'state': 'scheduled'};
        return <Map<String, dynamic>>[...tasks, gap, ok];
      });
      if (result['ok'] != true) throw StateError('seed failed');
      nowMs = DateTime.utc(2027, 3, 1, 12).millisecondsSinceEpoch;
      final reconciler = RecoveryReconciler(deps: nyDeps);
      final report = await reconciler.reconcile(
        source: 'system',
        event: 'timezoneChanged',
      );
      final actions = <String, String>{
        for (final e in report.entries) e.todoId: e.action,
      };
      expect(actions['t-gap'], 'suspend', reason: '仅受影响条挂起（时间需确认）');
      expect(actions['t-ok'], 'rearm', reason: '其它正常任务照常');
      final gapLedger = ledgerOf(await taskById(todoStore, 't-gap'));
      expect(gapLedger?['state'], 'timeNeedsConfirmation');
      final okLedger = ledgerOf(await taskById(todoStore, 't-ok'));
      expect(okLedger?['state'], 'scheduled');
    });

    test('exact 权限恢复广播路径：按来源对账并重排桥（§4.6 撤权恢复）', () async {
      await seedScheduled(id: 't-perm');
      nowMs = local(2030, 6, 19, 12, 0);
      final reconciler = RecoveryReconciler(deps: deps);
      final report = await reconciler.reconcile(source: 'permission');
      expect(report.source, 'permission');
      expect(report.entries.single.action, 'rearm');
      expect(bridge.scheduled, isNotEmpty, reason: '恢复后按当前授权态重排');
    });

    test('已删除目标的定点对账：撤残留、不发布（B 类）', () async {
      nowMs = local(2030, 6, 20, 15, 0, 20);
      final reconciler = RecoveryReconciler(deps: deps);
      final report = await reconciler.reconcile(
        source: 'scan',
        todoId: 't-gone',
      );
      expect(report.entries.single.action, 'noop');
      expect(report.entries.single.reason, 'inactive');
      expect(bridge.cancelled, hasLength(1));
      expect(publisher.published, isEmpty);
    });

    test('备份恢复（C 类）：ledger=null + 计划未来 → 按门重建排程（不当作曾排程）', () async {
      final result = await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final task = todoMakeTaskV2(<String, dynamic>{
          'id': 't-backup',
          'title': '备份恢复',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2030-06-20',
          'done': false,
          'now': DateTime.now(),
        });
        task['dueTime'] = '15:00';
        task['reminder'] = <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'inherit',
        };
        task['deadlineRevision'] = 1;
        task['ledger'] = null;
        return <Map<String, dynamic>>[...tasks, task];
      });
      if (result['ok'] != true) throw StateError('seed failed');
      nowMs = local(2030, 6, 19, 12, 0);
      final reconciler = RecoveryReconciler(deps: deps);
      final report = await reconciler.reconcile(source: 'backup');
      expect(report.entries.single.action, 'rearm');
      expect(report.entries.single.reason, 'freshPlan');
      final ledger = ledgerOf(await taskById(todoStore, 't-backup'));
      expect(ledger?['generation'], 1, reason: '从无账重建：代从 1 起（不重置既有消费）');
    });

    // ── B04-2：补投也过免打扰门（U10/U18「不能绕过免打扰」）──────────────
    //   实现位：recovery_reconciler.dart case 'republish' 内 isWithinDndAt 分支。
    //   这三条删掉该分支即红（QA 复核确认原为零断言）。
    //   ⚠️ 模式选择：补投窗判定走 `plan.isPublishableAt`（截止时只有 180 秒 [S,E)，
    //     AD-033；其它模式是 `now < D`）。要「DND 窗内但又仍在有效窗」只能靠**非截止时
    //     模式 + 长截止**（atDeadline 在 08:05 早已超窗 → 会落到 skip 而非 republish）。

    test(
      'B04-2①：DND 窗内补投 → 不发布、账保持 consumed+publishFailed、排 08:05 顺延',
      () async {
        await seedScheduled(
          id: 't-dnd-republish',
          ledgerState: 'consumed',
          publishState: 'publishFailed',
          dueDate: '2030-06-20',
          dueTime: '19:00',
          // offset 1h：基础点 18:00 已过，但 now < D(19:00) → 仍在有效窗。
          reminder: <String, dynamic>{
            'mode': 'offset',
            'offset': '1h',
            'sound': 'inherit',
          },
        );
        // 07:00:20 既在 DND（22:00–08:00），又满足 now < D(19:00)。
        nowMs = local(2030, 6, 20, 7, 0, 20);
        final dndDeps = TodoAlarmDeps(
          session: session,
          zone: zone,
          settings: () => dndOn,
          bridge: bridge,
          publisher: publisher,
          now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        );
        final reconciler = RecoveryReconciler(deps: dndDeps);
        final report = await reconciler.reconcile(source: 'appStart');
        expect(
          report.entries.single.action,
          'republish',
          reason: '仍在有效窗 → 补投资格成立（只是不许当场投）',
        );
        expect(
          publisher.published,
          isEmpty,
          reason: '**落窗不投递**（U10/U18 不得绕过免打扰）',
        );
        final ledger = ledgerOf(await taskById(todoStore, 't-dnd-republish'));
        expect(ledger?['state'], 'consumed', reason: '账不改：仍是 consumed');
        expect(
          ledger?['publishState'],
          'publishFailed',
          reason: '账不改：补投资格保留，等窗尾再投',
        );
        expect(bridge.scheduled, hasLength(1), reason: '排一条顺延 alarm');
        expect(
          bridge.scheduled.single.atMs,
          local(2030, 6, 20, 8, 5),
          reason: '顺延目标 = 随后 08:05（窗尾）',
        );
        expect(
          bridge.scheduled.single.payload.source,
          'scan',
          reason: 'scan 源 → 届时走对账器重评（窗内再投 / 超窗 skip）',
        );
        expect(bridge.scheduled.single.payload.todoId, 't-dnd-republish');
        expect(
          bridge.scheduled.single.payload.generation,
          1,
          reason: '顺延不改代（重排不加额度，PRO-AC-22）',
        );
      },
    );

    test('B04-2②：窗外（10:00）补投 → 直接发布成功、账翻 publishState=ok', () async {
      await seedScheduled(
        id: 't-republish-outside-dnd',
        ledgerState: 'consumed',
        publishState: 'publishFailed',
        dueDate: '2030-06-20',
        dueTime: '19:00',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '1h',
          'sound': 'inherit',
        },
      );
      nowMs = local(
        2030,
        6,
        20,
        10,
        0,
      ); // 10:00 不在 22:00–08:00；且 now < D(19:00)
      final dndDeps = TodoAlarmDeps(
        session: session,
        zone: zone,
        settings: () => dndOn, // 总开关开，但此刻不在窗内
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      final reconciler = RecoveryReconciler(deps: dndDeps);
      final report = await reconciler.reconcile(source: 'appStart');
      expect(report.entries.single.action, 'republish');
      expect(publisher.published, hasLength(1), reason: '窗外 → 照常补投（免打扰只拦落窗时刻）');
      expect(bridge.scheduled, isEmpty, reason: '不排顺延（无需顺延）');
      final ledger = ledgerOf(
        await taskById(todoStore, 't-republish-outside-dnd'),
      );
      expect(ledger?['state'], 'consumed');
      expect(ledger?['publishState'], 'ok', reason: '补投成功 → publishState 翻 ok');
    });

    test('B04-2③：顺延 alarm 触发时仍在 DND → 不投递且不烧重试额度（可再顺延）', () async {
      await seedScheduled(
        id: 't-dnd-still',
        ledgerState: 'consumed',
        publishState: 'publishFailed',
        // 截止 19:00（次日不跨）：08:05 与 12:00 都仍满足 now < D → 能再顺延而非 skip。
        dueDate: '2030-06-20',
        dueTime: '19:00',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '1h',
          'sound': 'inherit',
        },
      );
      // 第一次对账（窗内判定）→ 排 08:05 顺延。
      nowMs = local(2030, 6, 20, 7, 0, 20);
      var settings = dndOn;
      final dndDeps = TodoAlarmDeps(
        session: session,
        zone: zone,
        settings: () => settings,
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      await RecoveryReconciler(deps: dndDeps).reconcile(source: 'appStart');
      expect(publisher.published, isEmpty);
      expect(bridge.scheduled, hasLength(1));

      // 顺延 alarm 到点触发 —— 但用户把免打扰窗改成 22:00–12:00（08:05 仍在窗内）。
      // ⚠️ 生产形态每次触发都**新建 reconciler**（background_scan.dart:200 /
      //   todo_alarm_bridge.dart:392 / reminder_engine.dart:191）→ 重试额度
      //   集合也随实例复位；这里同样新建实例以匹配真实触发链。
      nowMs = local(2030, 6, 20, 8, 5);
      settings = const ReminderGlobalSettings(
        dndEnabled: true,
        dndEndMinute: 12 * 60, // 窗尾 12:00 → 顺延目标 12:00
      );
      final report = await RecoveryReconciler(deps: dndDeps)
          .reconcile(source: 'scan');
      expect(report.entries.single.action, 'republish');
      expect(publisher.published, isEmpty, reason: '**仍在 DND → 依旧不投递**');
      final ledger = ledgerOf(await taskById(todoStore, 't-dnd-still'));
      expect(ledger?['state'], 'consumed');
      expect(
        ledger?['publishState'],
        'publishFailed',
        reason: '不烧重试额度：账保持，未翻 ok 也未标 skipped',
      );
      expect(bridge.scheduled, hasLength(2), reason: '再排一条新的顺延 alarm');
      expect(
        bridge.scheduled.last.atMs,
        local(2030, 6, 20, 12, 0),
        reason: '顺延到**新**窗尾 12:00（不是死守 08:05）',
      );
    });
  });
}

/// 读回任务（本文件用）。
Future<Map<String, dynamic>?> taskById(TodoStore store, String id) async {
  final read = await store.loadState();
  for (final t in read.tasks) {
    if (t['id'] == id) return t;
  }
  return null;
}
