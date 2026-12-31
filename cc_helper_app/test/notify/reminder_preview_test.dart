// ============================================================================
// test/notify/reminder_preview_test.dart —— 提醒预览纯函数**表驱动**（批 10 S10-8）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §4.7（「选择后立即给可读预览：截止 / 提醒
//       选择 / 基础提醒点 / 免打扰后目标 / 当前状态」＋状态表）
//       + FINDINGS-DIGEST.md「后续波次」S10-8（S03-2）
//
// 【断言面】（与发布门 / 指挥器**同源**的不变量）
//   · 三行数字直接取自 [planTodoReminder]（不另算）——基础点 / 顺延目标与
//     planner 输出逐字段相等（同源口径）；
//   · 状态行沿 §4.7 状态表分支：总开关关 / 未配置 / 关闭 / 无截止 / DST 挂起 /
//     已投递 / 发布未确认 / 已跳过 / 已取消 / 窗内迟发 / 过点不补发 / 免打扰顺延 /
//     已接受安排 / 未建立；
//   · **unplanned 准终局**（S10-2）：活账仍在有效窗 → 走「窗内迟发」而不是
//     「过点不补发」（预览不得抢先宣布作废）；
//   · 过点 + 顺延目标未到 → 仍判「不补发」（PRO-AC-21/47）；
//   · 表单草稿（draft）不提前宣称「已安排」。
// ============================================================================

import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_preview.dart';
import 'package:flutter_test/flutter_test.dart';

/// UTC+8 固定偏移（无 DST）。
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

/// 不开免打扰。
const ReminderGlobalSettings defaultLead1d = ReminderGlobalSettings(
  dndEnabled: false,
);

/// 便捷构造：只给任务字段 / 设置 / 账态，其余走默认。
ReminderPlanPreview preview({
  String? dueDate = '2030-06-20',
  String? dueTime,
  ReminderConfigSpec? reminder,
  ReminderGlobalSettings settings = noDnd,
  required int now,
  String? ledgerState,
  String? publishState,
  bool retryAttempted = false,
  bool publishInFlight = false,
  bool draft = false,
  bool reminderSwitchOn = true,
  bool taskDone = false,
  ReminderZone? inZone,
}) {
  return buildReminderPreview(
    task: ReminderTaskSpec(
      dueDate: dueDate,
      dueTime: dueTime,
      reminder: reminder,
    ),
    settings: settings,
    zone: inZone ?? zone,
    nowMs: now,
    ledgerState: ledgerState,
    publishState: publishState,
    retryAttempted: retryAttempted,
    publishInFlight: publishInFlight,
    draft: draft,
    reminderSwitchOn: reminderSwitchOn,
    taskDone: taskDone,
  );
}

void main() {
  // =========================================================================
  group('三行结构 · 标签与同源数字（planner 是唯一计算口径）', () {
    test('行顺序固定：基础提醒点 / 免打扰后目标 / 当前状态', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
      );
      expect(p.rows.map((ReminderPreviewRow r) => r.label).toList(), <String>[
        kReminderPreviewBaseLabel,
        kReminderPreviewDeferredLabel,
        kReminderPreviewStatusLabel,
      ]);
      expect(p.rows.first.value, p.basePointText);
      expect(p.rows[1].value, p.deferredText);
      expect(p.rows.last.value, p.statusText);
    });

    test('基础点 / 顺延目标与 planTodoReminder **逐字段相等**（同源）', () {
      const settings = dndOn;
      final now = local(2030, 6, 20, 9, 0);
      const spec = ReminderTaskSpec(
        dueDate: '2030-06-21',
        dueTime: '02:00',
        reminder: ReminderConfigSpec(mode: 'offset', offset: '10m'),
      );
      final plan = planTodoReminder(
        task: spec,
        settings: settings,
        zone: zone,
        nowMs: now,
      );
      final p = buildReminderPreview(
        task: spec,
        settings: settings,
        zone: zone,
        nowMs: now,
      );
      expect(p.state, plan.state);
      expect(p.basePointEpoch, plan.basePointEpoch);
      expect(p.deferredToEpoch, plan.deferredToEpoch);
      expect(
        p.basePointText,
        '2030-06-21 01:50',
        reason: '基础点 = 截止 − 10 分钟（本地墙钟）',
      );
      expect(
        p.deferredText,
        '顺延到 2030-06-21 08:05',
        reason: '落免打扰窗 → 随后 08:05（U18）',
      );
    });
  });

  // =========================================================================
  group('状态表 · 计划层分支', () {
    test('总开关关 → switchOff（不投递、不消费）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        reminderSwitchOn: false,
      );
      expect(p.statusKind, 'switchOff');
      expect(p.statusText, contains('总开关已关'));
      // 计划数字照算（同一份 plan，两种投影）。
      expect(p.basePointText, '2030-06-20 16:20');
    });

    test('reminder == null（迁移存量）→ notConfigured；草稿形态文案不同', () {
      final now = local(2030, 6, 20, 9, 0);
      final saved = preview(dueTime: '16:30', now: now);
      expect(saved.statusKind, 'notConfigured');
      expect(saved.statusText, startsWith('不提醒'));
      expect(saved.basePointText, '—', reason: '未配置 → 不编基础点');

      final draft = preview(dueTime: '16:30', now: now, draft: true);
      expect(draft.statusKind, 'notConfigured');
      expect(draft.statusText, contains('保存后本条不会配置提醒'));
    });

    test('mode = off → off（不排这条，任务照常保存）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'off'),
        now: local(2030, 6, 20, 9, 0),
      );
      expect(p.statusKind, 'off');
      expect(p.statusText, contains('不排这次提醒'));
    });

    test('无截止日期 → noDue（提醒挂在截止上）', () {
      final p = preview(
        dueDate: null,
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
      );
      expect(p.statusKind, 'noDue');
      expect(p.basePointText, '—');
      expect(p.deferredText, '本次不排，无顺延目标');
    });

    test('已接受安排（账 scheduled + 计划未来）→ scheduled 不称「已提醒」', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        ledgerState: 'scheduled',
      );
      expect(p.statusKind, 'scheduled');
      expect(p.statusText, contains('实际可能延迟或漏发'));
      expect(p.statusText, isNot(contains('已提醒')));
    });

    test('草稿态未落账 → pendingSchedule（不提前宣称已安排）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        draft: true,
      );
      expect(p.statusKind, 'pendingSchedule');
      expect(p.statusText, contains('保存后'));
      expect(p.statusText, isNot(contains('系统已接受')));
    });

    test('免打扰落窗 → deferred 顺延到 08:05，挂起不消费', () {
      final p = preview(
        dueTime: '02:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 0, 30),
        settings: dndOn,
      );
      expect(p.state, 'deferred');
      expect(p.statusKind, 'deferred');
      expect(p.statusText, contains('顺延至 2030-06-20 08:05'));
      expect(p.statusText, contains('挂起不消费'));
      expect(p.deferredText, '顺延到 2030-06-20 08:05');
    });

    test('免打扰关闭 → 目标行如实写「免打扰已关闭」', () {
      final p = preview(
        dueTime: '02:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 0, 30),
        settings: noDnd,
      );
      expect(p.statusKind, 'pendingSchedule');
      expect(p.deferredText, '免打扰已关闭，不做顺延');
    });
  });

  // =========================================================================
  group('状态表 · 过点与账终局（S10-2 不变量）', () {
    test('基础点已过（无活账）→ basePointPassed：不安排、不补发', () {
      final p = preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 12, 0),
      );
      expect(p.state, 'unplanned');
      expect(p.statusKind, 'basePointPassed');
      expect(p.statusText, contains('不补发'));
      expect(p.note, contains('改到未来时间'));
    });

    test('过点但顺延目标还没到 → 仍判不补发（PRO-AC-21/47）', () {
      // 基础点 07:55 已过，08:05 顺延目标尚未来 → 不得借顺延追发。
      final p = preview(
        dueTime: '08:05',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 7, 58),
        settings: dndOn,
      );
      expect(p.state, 'unplanned', reason: '基础点 07:55 ≤ now（DND 也不救已过去的点）');
      expect(p.statusKind, 'basePointPassed');
      expect(
        p.deferredText,
        '本次不排，无顺延目标',
        reason: 'unplanned 无顺延目标（不排不补；不冒充「不受免打扰影响」）',
      );
    });

    test('过点但活账仍在有效窗 → lateWithinWindow（迟发归对账器，不抢先作废）', () {
      // 截止 15:00 截止时模式：[S,E) = [15:00, 15:03)（AD-033）；now = 15:00:20 在窗内。
      final now = local(2030, 6, 20, 15, 0) + 20 * 1000;
      final p = preview(
        dueTime: '15:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: now,
        ledgerState: 'scheduled',
      );
      expect(p.state, 'unplanned', reason: '基础点 15:00 ≤ now');
      expect(p.statusKind, 'lateWithinWindow');
      expect(p.statusText, contains('仍在这次的有效窗内'));
      expect(p.statusText, isNot(contains('不补发')));
    });

    test('已投递（consumed + ok）→ delivered，不重称「已提醒」', () {
      final p = preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 12, 0),
        ledgerState: 'consumed',
        publishState: 'ok',
      );
      expect(p.statusKind, 'delivered');
      expect(p.statusText, contains('已经投递过'));
    });

    test('已认领但发布未确认（consumed + publishFailed）→ 补投一次不重复消费', () {
      final p = preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 8, 51),
        ledgerState: 'consumed',
        publishState: 'publishFailed',
      );
      expect(p.statusKind, 'publishUnconfirmed');
      expect(p.statusText, contains('补投一次'));
    });

    test('到期模式补投界限为三分钟，正在发布和已尝试都不再承诺补投', () {
      check(int minute, {bool tried = false, bool pending = false}) => preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: local(2030, 6, 20, 9, minute),
        ledgerState: 'consumed',
        publishState: 'publishFailed',
        retryAttempted: tried,
        publishInFlight: pending,
      );
      expect(check(2).statusText, contains('补投一次'));
      expect(check(3).statusKind, 'retryExpired');
      expect(check(30).statusKind, 'retryExpired');
      expect(check(2, tried: true).statusKind, 'retryAttempted');
      expect(check(2, pending: true).statusText, contains('正在确认'));
    });

    test('已跳过 / 已取消 → 各自真实原因（不假成功）', () {
      final skipped = preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: local(2030, 6, 20, 12, 0),
        ledgerState: 'skipped',
      );
      expect(skipped.statusKind, 'skipped');
      expect(skipped.statusText, contains('有效期在 2030-06-20 09:03 结束'));
      expect(skipped.note, contains('有效期在 2030-06-20 09:03 结束'));

      final canceled = preview(
        dueTime: '09:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 12, 0),
        ledgerState: 'canceled',
      );
      expect(canceled.statusKind, 'canceled');
      expect(canceled.statusText, contains('不会再排'));
    });

    test('CC-0322 提前和自定义提醒过期时使用实际截止时间', () {
      for (final (reminder, note) in [
        (const ReminderConfigSpec(mode: 'offset', offset: '10m'), '提前 10 分钟'),
        (
          const ReminderConfigSpec(
            mode: 'custom',
            customDateKey: '2030-06-20',
            customTime: '08:30',
          ),
          '按选定的实际日期与时刻',
        ),
      ]) {
        final skipped = preview(
          dueTime: '09:00',
          reminder: reminder,
          now: local(2030, 6, 20, 12, 0),
          ledgerState: 'skipped',
        );
        expect(skipped.statusText, contains('有效期在 2030-06-20 09:00 结束'));
        expect(skipped.note, contains(note));
        expect(skipped.note, isNot(contains('截止后三分钟')));
        final unplanned = preview(
          dueTime: '09:00',
          reminder: reminder,
          now: local(2030, 6, 20, 12, 0),
        );
        expect(unplanned.statusKind, 'basePointPassed');
        expect(unplanned.statusText, contains('不补发'));
      }
    });

    test('CC-0323 响铃目标随总开关、计划状态和任务状态更新', () {
      const ringing = ReminderConfigSpec(mode: 'atDeadline', ringing: true);
      check({bool on = true, bool done = false, String? ledger}) => preview(
        dueTime: '09:00',
        reminder: ringing,
        now: local(2030, 6, 20, 8, 0),
        reminderSwitchOn: on,
        taskDone: done,
        ledgerState: ledger,
      );
      expect(
        check(on: false, ledger: 'scheduled').deferredText,
        '总开关已关闭，本次不响铃',
      );
      expect(check(ledger: 'scheduled').deferredText, contains('已提交响铃安排'));
      expect(check().deferredText, '尚未提交响铃安排');
      expect(check(done: true, ledger: 'scheduled').deferredText, '本次不安排响铃');
      final ambiguous = preview(
        dueTime: '01:30',
        reminder: ringing,
        now: local(2030, 11, 3, 0, 0),
        inZone: _ambiguousZone,
      );
      expect(ambiguous.statusKind, 'timeNeedsConfirmation');
      expect(ambiguous.deferredText, '确认时间后才评估响铃');
    });

    test('任务已完成 → canceled 一类（完成即撤提醒）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        ledgerState: 'scheduled',
        taskDone: true,
      );
      expect(p.statusKind, 'canceled');
      expect(p.statusText, contains('任务已完成'));
    });

    test('账 unplanned 但计划已未来（刚改期）→ 不冒充「系统已接受安排」', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        ledgerState: 'unplanned',
      );
      expect(p.state, 'scheduled');
      expect(p.statusKind, 'pendingSchedule');
      expect(p.statusText, contains('会重新建立'));
      expect(p.statusText, contains('不会因时间流逝或换时区自行复活'));
      expect(p.statusText, isNot(contains('系统已接受')));
      expect(p.note, contains('曾被记为过点'));
    });

    test('账 deferred 但按当前设置已不落窗 → 会重排，不冒充「已接受安排」', () {
      // 免打扰已关（noDnd）→ 计划 scheduled，而账还停在 deferred。
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        ledgerState: 'deferred',
      );
      expect(p.state, 'scheduled');
      expect(p.statusKind, 'pendingSchedule');
      expect(p.statusText, contains('此前因免打扰挂起'));
      expect(p.statusText, isNot(contains('系统已接受')));
    });

    test('账挂起但计划已可解（已消歧）→ 交恢复对账重评，不冒充已排', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 20, 9, 0),
        ledgerState: 'timeNeedsConfirmation',
      );
      expect(p.state, 'scheduled');
      expect(p.statusKind, 'pendingSchedule');
      expect(p.statusText, contains('恢复对账'));
      expect(p.statusText, isNot(contains('系统已接受')));
    });
  });

  // =========================================================================
  group('状态表 · DST 挂起（仅该条挂起，不消费）', () {
    test('gap → timeNeedsConfirmation（要改选有效时刻，不自动前移）', () {
      final p = preview(
        dueTime: '02:30',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: local(2030, 3, 10, 12, 0),
        inZone: _gapZone,
      );
      expect(p.state, 'timeNeedsConfirmation');
      expect(p.statusKind, 'timeNeedsConfirmation');
      expect(p.statusText, contains('不存在'));
      expect(p.basePointText, '—');
    });

    test('overlap 未消歧 → ambiguous（必须选第一次或第二次）', () {
      final p = preview(
        dueTime: '01:30',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: local(2030, 11, 3, 0, 0),
        inZone: _ambiguousZone,
      );
      expect(p.state, 'timeNeedsConfirmation');
      expect(p.statusText, contains('出现两次'));
    });
  });

  // =========================================================================
  group('提醒选择说明（§4.7「提醒选择」信息落到说明行）', () {
    test('截止时模式 → 披露「只在截止后三分钟内尝试」（AD-033 口径）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'atDeadline'),
        now: local(2030, 6, 20, 9, 0),
      );
      expect(p.note, contains('只在截止后三分钟内尝试'));
      expect(p.note, contains('有效期在 2030-06-20 16:33 结束'));
      expect(p.basePointText, '2030-06-20 16:30', reason: '截止时模式基础点 = 截止时刻');
    });

    test('仅日期 + 默认提前 10 分钟 → 按 D 23:59 回退到 23:49', () {
      final p = preview(
        dueDate: '2030-06-20',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        now: local(2030, 6, 10, 12, 0),
      );
      expect(p.basePointText, '2030-06-20 23:49');
      expect(p.note, contains('提前 10 分钟'));
    });

    test('有时刻 + 默认提前 10 分钟 → 基础点减 10 分钟', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        settings: defaultLead1d,
        now: local(2030, 6, 10, 12, 0),
      );
      expect(p.basePointText, '2030-06-20 16:20');
      expect(p.note, contains('提前 10 分钟'));
    });

    test('显式提前量 → 说明行写明该档位', () {
      for (final entry in <String, String>{
        '10m': '提前 10 分钟',
        '1h': '提前 1 小时',
        '7d': '提前 7 天',
      }.entries) {
        final p = preview(
          dueTime: '16:30',
          reminder: ReminderConfigSpec(mode: 'offset', offset: entry.key),
          now: local(2030, 6, 10, 12, 0),
        );
        expect(p.note, contains(entry.value), reason: '提前量 ${entry.key}');
      }
    });

    test('自定义 → 基础点取自定义墙钟（不叠减默认）', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(
          mode: 'custom',
          customDateKey: '2030-06-18',
          customTime: '08:00',
        ),
        now: local(2030, 6, 10, 12, 0),
      );
      expect(p.basePointText, '2030-06-18 08:00');
      expect(p.note, contains('不再叠减默认提前量'));
    });

    test('自定义半组（日期 / 时刻未选完）→ 挂起，且不写「按选定的」断言', () {
      final p = preview(
        dueTime: '16:30',
        reminder: const ReminderConfigSpec(mode: 'custom'),
        now: local(2030, 6, 10, 12, 0),
      );
      expect(p.state, 'timeNeedsConfirmation');
      expect(p.statusKind, 'timeNeedsConfirmation');
      expect(p.statusText, contains('时间需确认'));
      expect(p.note, isNot(contains('按选定的实际日期与时刻')));
    });
  });

  // =========================================================================
  group('状态种类闭集（防漂移）', () {
    test('所有用例产出的 statusKind 都在闭集内', () {
      final samples = <ReminderPlanPreview>[
        preview(
          dueTime: '16:30',
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: local(2030, 6, 20, 9, 0),
        ),
        preview(
          dueTime: '16:30',
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: local(2030, 6, 20, 9, 0),
          reminderSwitchOn: false,
        ),
        preview(dueTime: '16:30', now: local(2030, 6, 20, 9, 0)),
        preview(
          dueTime: '16:30',
          reminder: const ReminderConfigSpec(mode: 'off'),
          now: local(2030, 6, 20, 9, 0),
        ),
        preview(
          dueDate: null,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: local(2030, 6, 20, 9, 0),
        ),
        preview(
          dueTime: '09:00',
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: local(2030, 6, 20, 12, 0),
        ),
        preview(
          dueTime: '02:00',
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: local(2030, 6, 20, 0, 30),
          settings: dndOn,
        ),
      ];
      for (final p in samples) {
        expect(
          kReminderPreviewStatusKinds,
          contains(p.statusKind),
          reason: 'statusKind=${p.statusKind} 必须在闭集内',
        );
        expect(p.statusText, isNotEmpty, reason: '状态行不得留空');
      }
    });
  });
}

/// gap zone（任何墙钟都不存在）。
class _GapZone implements ReminderZone {
  const _GapZone();

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    return ReminderWallClockGap(dateKey: dateKey, time: time);
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true);
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      dateKey: '${t.year}-${two(t.month)}-${two(t.day)}',
      minuteOfDay: t.hour * 60 + t.minute,
    );
  }
}

/// overlap zone（任何墙钟都出现两次且始终未消歧）。
class _AmbiguousZone implements ReminderZone {
  const _AmbiguousZone();

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    return const ReminderWallClockAmbiguous(
      candidates: <ReminderWallClockValid>[
        ReminderWallClockValid(epochMs: 1000, offsetMinutes: 300),
        ReminderWallClockValid(epochMs: 2000, offsetMinutes: 240),
      ],
    );
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true);
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      dateKey: '${t.year}-${two(t.month)}-${two(t.day)}',
      minuteOfDay: t.hour * 60 + t.minute,
    );
  }
}

const ReminderZone _gapZone = _GapZone();
const ReminderZone _ambiguousZone = _AmbiguousZone();
