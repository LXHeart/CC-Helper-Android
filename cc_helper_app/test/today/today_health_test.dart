// ============================================================================
// test/today/today_health_test.dart —— 今天页健康投影（P1-4）
// ----------------------------------------------------------------------------
//
// · todaySleep：有记录 → 一行事实（时长 + 起止时刻）；无记录 → 空列表
// （今天页用空态文案，不造假记录行）；一天多条取最新一条；
// · scheduleTodayHabits：喝水已打卡 → reason 带毫升与杯数；
// 运动已打卡 → reason 带次数与分钟。
// ============================================================================

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = '2026-12-09';

  SleepEntry entry({
    required String id,
    required String dateKey,
    required int minutes,
    int createdAt = 1,
  }) => SleepEntry(
    id: id,
    dateKey: dateKey,
    bedtime: '23:30',
    wakeTime: '07:00',
    minutes: minutes,
    note: '',
    edited: false,
    createdAt: createdAt,
  );

  group('todaySleep', () {
    test('有记录 → 一行事实（时长 + 起止时刻），点进睡眠详情', () {
      final items = todaySleep(<SleepEntry>[
        entry(id: 's1', dateKey: today, minutes: 450),
      ], today);
      expect(items.length, 1);
      expect(items.single.title, '昨晚睡眠');
      expect(items.single.reason, '睡眠 · 7小时30分钟（23:30–07:00） · 2026-12-09');
      expect(items.single.id, 's1');
    });

    test('无记录 → 空列表（今天页用空态文案，不造假记录行）', () {
      expect(todaySleep(<SleepEntry>[], today), isEmpty);
      expect(
        todaySleep(<SleepEntry>[
          entry(id: 's1', dateKey: '2026-12-08', minutes: 450),
        ], today),
        isEmpty,
      );
    });

    test('一天多条取最新一条（createdAt 最大）', () {
      final items = todaySleep(<SleepEntry>[
        entry(id: 's1', dateKey: today, minutes: 450, createdAt: 1),
        entry(id: 's2', dateKey: today, minutes: 480, createdAt: 2),
      ], today);
      expect(items.length, 1);
      expect(items.single.id, 's2');
      expect(items.single.reason, contains('8小时'));
    });
  });

  group('scheduleTodayHabits 带量 reason', () {
    test('喝水已打卡 → 750 毫升（3.0 杯）', () {
      const habit = Habit(
        id: 'h1',
        name: '喝水',
        kind: 'water',
        createdAtLocalDay: '2026-12-01',
      );
      final items = scheduleTodayHabits(
        <Habit>[habit],
        <CheckIn>[
          const CheckIn(habitId: 'h1', dateKey: today, updatedAt: 1, amount: 750),
        ],
        today,
      );
      expect(items.length, 1);
      expect(items.single.checked, isTrue);
      expect(items.single.reason, contains('750 毫升（3.0 杯）'));
    });

    test('运动已打卡 → 1 次 · 30 分钟', () {
      const habit = Habit(
        id: 'h2',
        name: '运动',
        kind: 'exercise',
        createdAtLocalDay: '2026-12-01',
      );
      final items = scheduleTodayHabits(
        <Habit>[habit],
        <CheckIn>[
          const CheckIn(
            habitId: 'h2',
            dateKey: today,
            updatedAt: 1,
            amount: 30,
            count: 1,
          ),
        ],
        today,
      );
      expect(items.length, 1);
      expect(items.single.reason, contains('1 次 · 30 分钟'));
    });

    test('普通习惯已打卡 → reason 不带量', () {
      const habit = Habit(
        id: 'h3',
        name: '跑步',
        createdAtLocalDay: '2026-12-01',
      );
      final items = scheduleTodayHabits(
        <Habit>[habit],
        <CheckIn>[const CheckIn(habitId: 'h3', dateKey: today, updatedAt: 1)],
        today,
      );
      expect(items.single.reason, '习惯 · 今天已打卡 · 连续 1 天');
    });
  });
}
