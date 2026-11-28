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
import 'package:cc_helper_app/notify/reminder_commander.dart' show ledgerOf;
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
        task['reminder'] = <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'inherit',
        };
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
