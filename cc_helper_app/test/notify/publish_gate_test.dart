// ============================================================================
// test/notify/publish_gate_test.dart —— 发布门**表驱动全边界**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.5（八关）+
//       需求稿 §16.1 PRO-AC-63~72（确定性层）+ PRO-AC-29/30（受阻不认领 /
//       补投补偿）+ §8.5(3)（挂起不消费）。
//
// 【分层纪律】（§8.1 / §16.0）
//   · 纯决策层 [evaluatePublishGate]：受控时钟 / zone 注入表驱动；
//   · 编排层 [TodoPublishGate]：内存会话 + fake 桥 + fake 发布口
//     ——断言「认领 / 发布 / 账态」的真实效果，消费账幂等在这一层钉。
//   设备系统证据（通知可见性 / exact 授权链）归模拟器与真机矩阵，不在此冒称。
// ============================================================================

import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/notify/publish_gate.dart';
import 'package:cc_helper_app/notify/recovery_reconciler.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart' show ledgerOf;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_zone_tz.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';

import '../support/fake_raw_store.dart';

import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import 'reminder_engine_fakes.dart';

/// UTC+8 固定偏移（无 DST；非 DST 断言全部在此跑）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 本地墙钟 → epoch（UTC+8）。
int local(int y, int m, int d, int hh, int mm, [int ss = 0, int ms = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss, ms);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

/// 无免打扰。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

/// 默认免打扰 22:00–08:00。
const ReminderGlobalSettings dndOn = ReminderGlobalSettings(dndEnabled: true);

/// 用 S1 Planner 计算计划（唯一计算口径；不手搓 plan）。
ReminderPlan planOf({
  required String dueDate,
  String? dueTime,
  required ReminderConfigSpec reminder,
  ReminderGlobalSettings settings = noDnd,
  required int now,
  int? occurrence,
  ReminderZone? inZone,
}) {
  return planTodoReminder(
    task: ReminderTaskSpec(
      dueDate: dueDate,
      dueTime: dueTime,
      reminder: reminder,
      occurrence: occurrence,
    ),
    settings: settings,
    zone: inZone ?? zone,
    nowMs: now,
  );
}

/// 静默通过除被测关之外所有关的事实束（表驱动只改动被测关的输入）。
GateFacts facts({
  required ReminderPlan plan,
  required int nowMs,
  ReminderGlobalSettings settings = noDnd,
  ReminderZone? inZone,
  bool exists = true,
  bool done = false,
  bool reminderConfigured = true,
  bool revisionCurrent = true,
  bool notificationAllowed = true,
  String? ledgerState = 'scheduled',
  int? payloadGeneration = 1,
  int ledgerGeneration = 1,
}) {
  return GateFacts(
    exists: exists,
    done: done,
    reminderConfigured: reminderConfigured,
    revisionCurrent: revisionCurrent,
    plan: plan,
    nowMs: nowMs,
    notificationAllowed: notificationAllowed,
    ledgerState: ledgerState,
    payloadGeneration: payloadGeneration,
    ledgerGeneration: ledgerGeneration,
    settings: settings,
    zone: inZone ?? zone,
  );
}

void main() {
  setUp(resetCoreDb);

  // =========================================================================
  group('门 5 · 时间有效窗（PRO-AC-63 截止时 [S,E) 边界，AD-033 三分钟槽 · 确定性层）', () {
    // 截止 15:00 → S = 15:00:00，E = 15:03:00（UTC+8；AD-033 修订 AD-026①）。
    const due = '2030-06-20';
    final s = local(2030, 6, 20, 15, 0);
    final samples = <String, (int, bool)>{
      'S-1ms 不提前': (s - 1, false),
      'S 包含起点': (s, true),
      'S+20s 槽内': (s + 20 * 1000, true),
      'S+179s 槽内（AD-033 边界内）': (s + 179 * 1000, true),
      'S+179.999s 槽内': (s + 179 * 1000 + 999, true),
      'S+180s (=E) 排除上界': (s + 180 * 1000, false),
      'E+1ms 跳过': (s + 180 * 1000 + 1, false),
    };
    for (final entry in samples.entries) {
      test('表：${entry.key}', () {
        // 计划按「触发前」算——计划里的窗与触发时刻无关（只取 [S,E) 字段）。
        final plan = planOf(
          dueDate: due,
          dueTime: '15:00',
          reminder: const ReminderConfigSpec(mode: 'atDeadline'),
          now: s - 60 * 60 * 1000,
        );
        expect(plan.windowStartEpoch, s, reason: '槽起点 = 截止瞬间');
        expect(
          plan.windowEndEpoch,
          s + 180 * 1000,
          reason: '槽宽 180 秒（AD-033 修订 AD-026①）',
        );
        final verdict = evaluatePublishGate(
          facts(plan: plan, nowMs: entry.value.$1),
        );
        if (entry.value.$2) {
          expect(verdict.verdict, 'claimAndPublish', reason: entry.key);
        } else {
          expect(verdict.verdict, 'skip', reason: entry.key);
          expect(verdict.reason, 'outOfWindow');
        }
      });
    }
  });

  group('门 5 · 其它模式严格 now < D（PRO-AC-64：无分钟例外、自定义不吃槽）', () {
    const due = '2030-06-20';
    final d = local(2030, 6, 20, 15, 0);
    test('offset 1h：14:59:59.999 可 / 15:00:00 起跳过', () {
      final plan = planOf(
        dueDate: due,
        dueTime: '15:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '1h'),
        now: local(2030, 6, 20, 10, 0),
      );
      expect(plan.windowStartEpoch, isNull, reason: '非截止时没有分钟槽');
      expect(
        evaluatePublishGate(facts(plan: plan, nowMs: d - 1)).verdict,
        'claimAndPublish',
      );
      expect(evaluatePublishGate(facts(plan: plan, nowMs: d)).verdict, 'skip');
      expect(
        evaluatePublishGate(facts(plan: plan, nowMs: d + 20 * 1000)).verdict,
        'skip',
      );
    });
    test('custom 恰等于截止：不自动变成截止时模式（不获得槽）', () {
      final plan = planOf(
        dueDate: due,
        dueTime: '15:00',
        reminder: const ReminderConfigSpec(
          mode: 'custom',
          customDateKey: '2030-06-20',
          customTime: '15:00',
        ),
        now: local(2030, 6, 20, 10, 0),
      );
      expect(plan.windowStartEpoch, isNull, reason: '自定义无槽（PRO-AC-64 尾句）');
      expect(
        evaluatePublishGate(facts(plan: plan, nowMs: d + 20 * 1000)).verdict,
        'skip',
        reason: '自定义等于截止也按严格 now < D',
      );
    });
  });

  group('门 6 · DND（PRO-AC-65：窗内挂起不消费、08:05 超槽跳过）', () {
    test('截止 07:00 触发：门 5 过但落 DND → defer 到随后 08:05', () {
      final s = local(2030, 6, 20, 7, 0);
      final plan = planOf(
        dueDate: '2030-06-20',
        dueTime: '07:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        settings: dndOn,
        now: local(2030, 6, 19, 12, 0),
      );
      final verdict = evaluatePublishGate(
        facts(plan: plan, nowMs: s, settings: dndOn),
      );
      expect(verdict.verdict, 'defer');
      expect(
        verdict.deferredToEpoch,
        local(2030, 6, 20, 8, 5),
        reason: '更严窗合取：默认窗结束 08:00 更晚目标取 08:05（U18）',
      );
    });
    test('顺延目标 08:05 已超 [07:00,08:00) → skip（不为一次提醒延长窗）', () {
      final plan = planOf(
        dueDate: '2030-06-20',
        dueTime: '07:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        settings: dndOn,
        now: local(2030, 6, 19, 12, 0),
      );
      final verdict = evaluatePublishGate(
        facts(plan: plan, nowMs: local(2030, 6, 20, 8, 5), settings: dndOn),
      );
      expect(verdict.verdict, 'skip');
      expect(verdict.reason, 'outOfWindow');
    });
    test('放宽后的槽内（S+179s）仍先受免打扰 → defer（AD-033 不放松 DND 约束）', () {
      final s = local(2030, 6, 20, 7, 0);
      final plan = planOf(
        dueDate: '2030-06-20',
        dueTime: '07:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        settings: dndOn,
        now: local(2030, 6, 19, 12, 0),
      );
      final verdict = evaluatePublishGate(
        facts(plan: plan, nowMs: s + 179 * 1000, settings: dndOn),
      );
      expect(verdict.verdict, 'defer', reason: '槽放宽不改变免打扰优先');
      expect(
        verdict.deferredToEpoch,
        local(2030, 6, 20, 8, 5),
        reason: '顺延目标不变',
      );
    });
  });

  group('门 5+4 · overlap 截止槽按已选 occurrence（PRO-AC-71 · 真 tzdata）', () {
    setUp(() {
      tz_data.initializeTimeZones();
    });
    late TzdataReminderZone ny;
    setUp(() {
      ny = TzdataReminderZone.tryOf('America/New_York')!;
    });
    test('第一次：只认 [05:30Z, 05:33Z)（AD-033 三分钟槽）；另一发生不是第二机会', () {
      // 纽约 2027-11-07 01:30：第一次 = -04:00 = 05:30Z，第二次 = -05:00 = 06:30Z。
      final now = DateTime.utc(2027, 11, 6, 12).millisecondsSinceEpoch;
      final plan = planOf(
        dueDate: '2027-11-07',
        dueTime: '01:30',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: now,
        occurrence: 1,
        inZone: ny,
      );
      expect(
        plan.windowStartEpoch,
        DateTime.utc(2027, 11, 7, 5, 30).millisecondsSinceEpoch,
      );
      // 第二次发生的同名分钟（06:30Z）不在已选槽内 → skip。
      final secondMinute = DateTime.utc(
        2027,
        11,
        7,
        6,
        30,
      ).millisecondsSinceEpoch;
      expect(
        evaluatePublishGate(
          facts(plan: plan, nowMs: secondMinute + 20 * 1000, inZone: ny),
        ).verdict,
        'skip',
        reason: '错过已选窗不转到另一次同名 HH:mm（PRO-AC-71）',
      );
    });
    test('第二次：只认 [06:30Z, 06:33Z)（AD-033 三分钟槽）', () {
      final now = DateTime.utc(2027, 11, 6, 12).millisecondsSinceEpoch;
      final plan = planOf(
        dueDate: '2027-11-07',
        dueTime: '01:30',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: now,
        occurrence: 2,
        inZone: ny,
      );
      expect(
        plan.windowStartEpoch,
        DateTime.utc(2027, 11, 7, 6, 30).millisecondsSinceEpoch,
      );
      expect(
        plan.windowEndEpoch,
        DateTime.utc(2027, 11, 7, 6, 33).millisecondsSinceEpoch,
        reason: '槽宽 180 秒（AD-033 修订 AD-026①）',
      );
    });
  });

  group('门 1/2/3/4/7 · 其余各关（表）', () {
    setUp(() {
      tz_data.initializeTimeZones();
    });
    final basePlan = planOf(
      dueDate: '2030-06-20',
      dueTime: '15:00',
      reminder: const ReminderConfigSpec(mode: 'atDeadline'),
      now: local(2030, 6, 20, 14, 0),
    );
    final inSlot = local(2030, 6, 20, 15, 0, 20);

    test('门 1：对象不存在 → drop(notFound)', () {
      expect(
        evaluatePublishGate(facts(plan: basePlan, nowMs: inSlot, exists: false))
            .reason,
        'notFound',
      );
    });
    test('门 1：已完成 → drop(done)（PRO-AC-25/56）', () {
      expect(
        evaluatePublishGate(facts(plan: basePlan, nowMs: inSlot, done: true))
            .reason,
        'done',
      );
    });
    test('门 1：提醒已移除 / 显式 off → drop', () {
      expect(
        evaluatePublishGate(
          facts(plan: basePlan, nowMs: inSlot, reminderConfigured: false),
        ).reason,
        'reminderMissing',
      );
      expect(
        evaluatePublishGate(
          facts(
            plan: const ReminderPlan(state: 'none', mode: 'off'),
            nowMs: inSlot,
          ),
        ).reason,
        'reminderOff',
      );
    });
    test('门 2：旧 revision → drop(oldRevision)（PRO-AC-54；不宽匹配）', () {
      expect(
        evaluatePublishGate(
          facts(plan: basePlan, nowMs: inSlot, revisionCurrent: false),
        ).reason,
        'oldRevision',
      );
    });
    test('门 3：DST gap → suspend（挂起不消费，U22）', () {
      final ny = TzdataReminderZone.tryOf('America/New_York')!;
      // 纽约 2027-03-14 02:30 不存在（可行性 §7.3 春季样本）。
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
      final verdict = evaluatePublishGate(
        facts(plan: gapPlan, nowMs: inSlot, inZone: ny),
      );
      expect(verdict.verdict, 'suspend');
    });
    test('门 4：旧 generation → reconcile（不发布不消费，§3.4）', () {
      final verdict = evaluatePublishGate(
        facts(
          plan: basePlan,
          nowMs: inSlot,
          payloadGeneration: 1,
          ledgerGeneration: 2,
        ),
      );
      expect(verdict.verdict, 'reconcile');
    });
    test('门 7：通知权限受阻 → blockedPermission（不认领，PRO-AC-29）', () {
      final verdict = evaluatePublishGate(
        facts(plan: basePlan, nowMs: inSlot, notificationAllowed: false),
      );
      expect(verdict.verdict, 'blockedPermission');
    });
    test('门 7：账已 consumed → drop(alreadyConsumed)（双发第二发丢弃）', () {
      final verdict = evaluatePublishGate(
        facts(plan: basePlan, nowMs: inSlot, ledgerState: 'consumed'),
      );
      expect(verdict.verdict, 'drop');
      expect(verdict.reason, 'alreadyConsumed');
    });
    test('门 7：放宽后的槽内边缘（S+179s）二次触发 → drop(alreadyConsumed)（AD-033 仍只消费一次）', () {
      final verdict = evaluatePublishGate(
        facts(
          plan: basePlan,
          nowMs: local(2030, 6, 20, 15, 2, 59),
          ledgerState: 'consumed',
        ),
      );
      expect(verdict.verdict, 'drop');
      expect(verdict.reason, 'alreadyConsumed');
    });
  });

  // =========================================================================
  group('编排层 · 消费账幂等与补偿序（PRO-AC-29/30 · §3.5）', () {
    /// 组装一整套引擎栈（内存会话 + fake 桥 + fake 发布口 + 门）。
    Future<StackFixture> stack({
      bool publisherAllowed = true,
      bool publishSucceeds = true,
      required int nowMs,
      ReminderGlobalSettings settings = noDnd,
    }) async {
      final raw = FakeRawStore();
      final todoStore = TodoStore(rawStore: raw);
      final service = StorageService(rawStore: raw, todoStore: todoStore);
      final bridge = FakeTodoAlarmGateway();
      final publisher = FakeTodoReminderPublisher(
        allowed: publisherAllowed,
        publishSucceeds: publishSucceeds,
      );
      final deps = TodoAlarmDeps(
        session: StorageSession(service),
        zone: zone,
        settings: () => settings,
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      return StackFixture(raw, todoStore, bridge, publisher, deps);
    }

    test('同周期重复触发：认领一次、发布一次（消费账幂等）', () async {
      const id = 't-idem';
      final st = await stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id);
      final payload = alarmPayload(id);

      final first = await st.gate.handleCallback(payload);
      expect(first.verdict, 'claimAndPublish');
      expect(st.publisher.published, hasLength(1));

      final second = await st.gate.handleCallback(payload);
      expect(second.verdict, 'drop');
      expect(second.reason, 'alreadyConsumed');
      expect(st.publisher.published, hasLength(1), reason: '同周期不二次发布');

      final ledger = ledgerOf(await st.task(id));
      expect(ledger?['state'], 'consumed');
      expect(ledger?['publishState'], 'ok');
    });

    test('清空全部后旧闹钟触发 → drop(notFound)，不发布也不写回', () async {
      const id = 't-cleared';
      final st = await stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id);
      await st.deps.session.service.load();
      final cleared = await st.deps.session.service.clearAll();
      expect(cleared.ok, isTrue, reason: '前提：清空全部成功');

      final outcome = await st.gate.handleCallback(alarmPayload(id));
      expect(outcome.verdict, 'drop');
      expect(outcome.reason, 'notFound');
      expect(st.publisher.published, isEmpty, reason: '已清空任务的旧闹钟不产生提醒');
      expect(await st.task(id), isNull, reason: '旧闹钟回调不得把任务写回');
    });

    test('发布失败 → consumed+publishFailed；补投一次成功；再对账不再补', () async {
      const id = 't-fail';
      final st = await stack(
        nowMs: local(2030, 6, 20, 15, 0, 20),
        publishSucceeds: false,
      );
      await seedAtDeadline(st.store, id);
      await st.gate.handleCallback(alarmPayload(id));
      var ledger = ledgerOf(await st.task(id));
      expect(ledger?['state'], 'consumed');
      expect(
        ledger?['publishState'],
        'publishFailed',
        reason: '认领即默认失败态（认领与发布之间崩溃同款残留）',
      );

      // 恢复对账：窗内补投一次（换可用的发布口）。
      st.publisher.publishSucceeds = true;
      final reconciler = RecoveryReconciler(deps: st.deps);
      var report = await reconciler.reconcile(source: 'scan');
      expect(report.entries.single.action, 'republish');
      expect(st.publisher.published, hasLength(2), reason: '补投是同一次消费的投递重试');
      ledger = ledgerOf(await st.task(id));
      expect(ledger?['publishState'], 'ok');

      // 再对账：已发布（consumed+ok）→ 不再补（同周期投递重试一次的终局）。
      report = await reconciler.reconcile(source: 'scan');
      expect(report.entries.single.action, 'noop');
      expect(report.entries.single.reason, 'consumed:ok');
      expect(st.publisher.published, hasLength(2));
    });

    test('受阻不认领：权限拒绝 → 账不动、资格保留（PRO-AC-29）', () async {
      const id = 't-blocked';
      final st = await stack(
        nowMs: local(2030, 6, 20, 15, 0, 20),
        publisherAllowed: false,
      );
      await seedAtDeadline(st.store, id);
      final verdict = await st.gate.handleCallback(alarmPayload(id));
      expect(verdict.verdict, 'blockedPermission');
      expect(
        ledgerOf(await st.task(id))?['state'],
        'scheduled',
        reason: '不认领（不消费）',
      );
      expect(st.publisher.published, isEmpty);
    });

    test('DND defer：账 deferred + 排顺延 alarm（挂起不消费）', () async {
      const id = 't-defer';
      final st = await stack(nowMs: local(2030, 6, 20, 7, 0), settings: dndOn);
      await seedAtDeadline(st.store, id, dueTime: '07:00');
      final verdict = await st.gate.handleCallback(alarmPayload(id));
      expect(verdict.verdict, 'defer');
      expect(verdict.deferredToEpoch, local(2030, 6, 20, 8, 5));
      final ledger = ledgerOf(await st.task(id));
      expect(ledger?['state'], 'deferred');
      expect(ledger?['deferredToEpoch'], local(2030, 6, 20, 8, 5));
      expect(st.bridge.scheduled.single.atMs, local(2030, 6, 20, 8, 5));
    });

    test('超窗 skip：账 skipped（如实可查；PRO-AC-65/32）', () async {
      const id = 't-skip';
      // ⚠️ AD-033 槽宽 180s：超窗样本 = S+180s+1ms = 15:03:00.001
      //   （旧 60s 槽的 15:01:00.001 现已落在放宽后的槽内，不再超窗）。
      final st = await stack(nowMs: local(2030, 6, 20, 15, 3, 0, 1));
      await seedAtDeadline(st.store, id);
      final verdict = await st.gate.handleCallback(alarmPayload(id));
      expect(verdict.verdict, 'skip');
      expect(ledgerOf(await st.task(id))?['state'], 'skipped');
    });

    test('旧 revision 载荷 → drop，账不动（PRO-AC-54）', () async {
      const id = 't-oldrev';
      final st = await stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id, deadlineRevision: 2);
      final verdict = await st.gate.handleCallback(
        alarmPayload(id, deadlineRevision: 1), // 载荷是旧版本
      );
      expect(verdict.verdict, 'drop');
      expect(verdict.reason, 'oldRevision');
      expect(
        ledgerOf(await st.task(id))?['state'],
        'scheduled',
        reason: '旧版本回调不动现行账',
      );
    });

    test('写盘失败 → 认领不成立、不发布（不假报；最多一次的落库前提）', () async {
      const id = 't-wfail';
      final st = await stack(nowMs: local(2030, 6, 20, 15, 0, 20));
      await seedAtDeadline(st.store, id);
      st.failWrites = true;
      final verdict = await st.gate.handleCallback(alarmPayload(id));
      expect(verdict.verdict, 'claimAndPublish', reason: '门决策不变，效果层写盘失败中止');
      expect(st.publisher.published, isEmpty, reason: '认领没落盘不发布');
    });
  });
}

// ---------------------------------------------------------------------------
// 测试本地辅助
// ---------------------------------------------------------------------------

/// 编排层栈夹具。
class StackFixture {
  /// 构造。
  StackFixture(this.raw, this.store, this.bridge, this.publisher, this.deps)
    : gate = TodoPublishGate(deps);

  /// 内存后端（写盘失败注入用）。
  final FakeRawStore raw;

  /// 待办存储。
  final TodoStore store;

  /// fake 桥。
  final FakeTodoAlarmGateway bridge;

  /// fake 发布口。
  final FakeTodoReminderPublisher publisher;

  /// 依赖束。
  final TodoAlarmDeps deps;

  /// 发布门。
  final TodoPublishGate gate;

  /// 写盘失败注入（内存后端写失败）。
  set failWrites(bool v) {
    raw.failWriteKeys.add(TodoStore.todoKey);
  }

  /// 读回任务。
  Future<Map<String, dynamic>?> task(String id) async {
    final read = await store.loadState();
    for (final t in read.tasks) {
      if (t['id'] == id) return t;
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
///
/// ⚠️ `todoMakeTaskV2` 输入不含 v2 字段（金样本钉 v1 形状）→ 构建后补挂。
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
