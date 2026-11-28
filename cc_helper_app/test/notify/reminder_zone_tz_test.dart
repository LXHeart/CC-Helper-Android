// ============================================================================
// test/notify/reminder_zone_tz_test.dart —— 真实 tzdata zone 的 DST 状态机
// ----------------------------------------------------------------------------
// 依据：工程设计 §3.7（gap / overlap 显式检测，不借库默认归一化）+
//       可行性 §7.3 纽约 2027 算例（春季 02:30 不存在；秋季 01:30 两次发生：
//       第一次 05:30Z / 第二次 06:30Z）+ PRO-AC-67/68/71/72（确定性层）+
//       §8.3 待实测登记（Dart tzdata vs 设备 java.time 双库一致性归模拟器/
//       真机实测，本文件只钉 Dart 侧）。
// ============================================================================

import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_zone_tz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

void main() {
  setUp(() {
    tz_data.initializeTimeZones();
  });

  late TzdataReminderZone ny;

  setUp(() {
    ny = TzdataReminderZone.tryOf('America/New_York')!;
  });

  group('纽约 2027 春季（gap：02:30 不存在）', () {
    test('resolve → gap（不静默平移 02:30→03:30，PRO-AC-67）', () {
      final clock = ny.resolve('2027-03-14', '02:30');
      expect(clock, isA<ReminderWallClockGap>());
      final gap = clock as ReminderWallClockGap;
      expect(gap.dateKey, '2027-03-14');
      expect(gap.time, '02:30');
    });

    test('07:00 -04:00（=11:00Z）正常解析（跳变后有效时刻不受影响）', () {
      final clock = ny.resolve('2027-03-14', '07:00');
      expect(clock, isA<ReminderWallClockValid>());
      final valid = clock as ReminderWallClockValid;
      expect(
        valid.epochMs,
        DateTime.utc(2027, 3, 14, 11).millisecondsSinceEpoch,
      );
      expect(valid.offsetMinutes, -240);
    });

    test('经 Planner：gap 截止 → timeNeedsConfirmation（仅该条挂起）', () {
      final plan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2027-03-14',
          dueTime: '02:30',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: ny,
        nowMs: DateTime.utc(2027, 3, 1).millisecondsSinceEpoch,
      );
      expect(plan.state, 'timeNeedsConfirmation');
      expect(plan.unresolvedReason, 'gap');
    });
  });

  group('纽约 2027 秋季（overlap：01:30 两次发生）', () {
    test('未消歧 → ambiguous 两个候选按发生先后（第一次 05:30Z / 第二次 06:30Z）', () {
      final clock = ny.resolve('2027-11-07', '01:30');
      expect(clock, isA<ReminderWallClockAmbiguous>());
      final amb = clock as ReminderWallClockAmbiguous;
      expect(amb.candidates, hasLength(2));
      expect(
        amb.candidates[0].epochMs,
        DateTime.utc(2027, 11, 7, 5, 30).millisecondsSinceEpoch,
        reason: '第一次（-04:00）= 05:30Z',
      );
      expect(amb.candidates[0].offsetMinutes, -240);
      expect(
        amb.candidates[1].epochMs,
        DateTime.utc(2027, 11, 7, 6, 30).millisecondsSinceEpoch,
        reason: '第二次（-05:00）= 06:30Z',
      );
      expect(amb.candidates[1].offsetMinutes, -300);
    });

    test('选定 occurrence → 消歧后只用该次的瞬间（经 Planner，occurrence 1 / 2）', () {
      ReminderPlan planOf(int occurrence) => planTodoReminder(
        task: ReminderTaskSpec(
          dueDate: '2027-11-07',
          dueTime: '01:30',
          reminder: const ReminderConfigSpec(mode: 'atDeadline'),
          occurrence: occurrence,
        ),
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: ny,
        nowMs: DateTime.utc(2027, 11, 1).millisecondsSinceEpoch,
      );
      final first = planOf(1);
      final second = planOf(2);
      expect(first.state, 'scheduled');
      expect(
        first.deadlineEpoch,
        DateTime.utc(2027, 11, 7, 5, 30).millisecondsSinceEpoch,
        reason: '第一次（-04:00）槽起点 = 05:30Z',
      );
      expect(second.state, 'scheduled');
      expect(
        second.deadlineEpoch,
        DateTime.utc(2027, 11, 7, 6, 30).millisecondsSinceEpoch,
        reason: '第二次（-05:00）槽起点 = 06:30Z',
      );
    });

    test('经 Planner：未消歧 → timeNeedsConfirmation（不暗用库默认，PRO-AC-68）', () {
      final plan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2027-11-07',
          dueTime: '01:30',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: ny,
        nowMs: DateTime.utc(2027, 11, 1).millisecondsSinceEpoch,
      );
      expect(plan.state, 'timeNeedsConfirmation');
      expect(plan.unresolvedReason, 'ambiguous');
    });

    test('消歧后派生墙钟（1d 回退）同样检测（PRO-AC-72；不静默归一化）', () {
      // 截止 2027-11-08 01:30（已消歧 occurrence 1）、offset 1d →
      // 派生墙钟 = 2027-11-07 01:30 → 落 overlap → 依 occurrence 2 解析。
      final plan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2027-11-08',
          dueTime: '01:30',
          reminder: ReminderConfigSpec(mode: 'offset', offset: '1d'),
          occurrence: 2,
        ),
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: ny,
        nowMs: DateTime.utc(2027, 11, 1).millisecondsSinceEpoch,
      );
      expect(plan.state, 'scheduled', reason: 'occurrence 2 已选 → 第二次 06:30Z');
      expect(
        plan.basePointEpoch,
        DateTime.utc(2027, 11, 7, 6, 30).millisecondsSinceEpoch,
      );
    });
  });

  group('decompose 往返（墙钟 ↔ 瞬间的唯一出口）', () {
    test('valid → decompose 回到原墙钟（含偏移换算）', () {
      final clock = ny.resolve('2027-11-07', '01:30');
      expect(clock, isA<ReminderWallClockAmbiguous>());
      final valid = (clock as ReminderWallClockAmbiguous)
          .candidates
          .first; // 第一次 = 05:30Z
      final wall = ny.decompose(valid.epochMs);
      expect(wall.dateKey, '2027-11-07');
      expect(wall.minuteOfDay, 1 * 60 + 30);
    });

    test('固定偏移 zone（无 DST）永不歧义（确定性层基线）', () {
      const zone = FixedOffsetZone(offsetMinutes: 8 * 60);
      final clock = zone.resolve('2030-06-20', '15:00');
      expect(clock, isA<ReminderWallClockValid>());
      final wall = zone.decompose((clock as ReminderWallClockValid).epochMs);
      expect(wall.minuteOfDay, 15 * 60);
    });

    test('非法日历日 → Planner 资格门如实降级（invalidInput，不猜）', () {
      final plan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-02-30', // 不存在的日历日
          dueTime: '07:00',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: ny,
        nowMs: DateTime.utc(2030, 1, 1).millisecondsSinceEpoch,
      );
      expect(plan.state, 'none');
      expect(plan.unresolvedReason, 'invalidInput');
    });
  });

  group('DND 判定复用（isWithinDndAt / dndDeferralTargetAt · 触发时刻口径）', () {
    const settings = ReminderGlobalSettings(dndEnabled: true);
    test('07:00 在默认窗内 → 顺延目标 08:05', () {
      const zone = FixedOffsetZone(offsetMinutes: 8 * 60);
      final seven =
          zone.resolve('2030-06-20', '07:00') as ReminderWallClockValid;
      expect(
        isWithinDndAt(atMs: seven.epochMs, settings: settings, zone: zone),
        isTrue,
      );
      expect(
        dndDeferralTargetAt(
          atMs: seven.epochMs,
          settings: settings,
          zone: zone,
        ),
        (zone.resolve('2030-06-20', '08:05') as ReminderWallClockValid).epochMs,
      );
    });
    test('08:00（窗尾）不在窗内（半开区间）；更严窗结束更晚 → 目标=窗结束', () {
      const zone = FixedOffsetZone(offsetMinutes: 8 * 60);
      final eight =
          zone.resolve('2030-06-20', '08:00') as ReminderWallClockValid;
      expect(
        isWithinDndAt(atMs: eight.epochMs, settings: settings, zone: zone),
        isFalse,
      );
      // 用户设更严窗 22:00–09:00：07:00 落窗 → 目标 = 09:00（合取，U18）。
      const stricter = ReminderGlobalSettings(
        dndEnabled: true,
        dndStartMinute: 22 * 60,
        dndEndMinute: 9 * 60,
      );
      final seven =
          zone.resolve('2030-06-20', '07:00') as ReminderWallClockValid;
      expect(
        dndDeferralTargetAt(
          atMs: seven.epochMs,
          settings: stricter,
          zone: zone,
        ),
        (zone.resolve('2030-06-20', '09:00') as ReminderWallClockValid).epochMs,
      );
    });
  });
}
