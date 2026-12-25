// ============================================================================
// test/notify/reminder_alarm_policy_test.dart —— 系统闹钟可用性判定（纯函数）
// ----------------------------------------------------------------------------
// 口径：系统时钟 `ACTION_SET_ALARM` 只有「几点几分 + 星期几」，没有年月日。
//   · 只允许「今天或明天，且还没过去」的提醒点选系统闹钟；
//   · 远期的选项置灰，旁边提示改用通知栏；
//   · 待办只有日期没有时刻 → 系统闹钟固定 09:00（不按提前量回退）。
// ============================================================================

import 'package:cc_helper_app/notify/reminder_alarm_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('reminderTargetDateTime', () {
    test('截止时提醒 → 截止时刻准点', () {
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-25',
          dueTime: '15:30',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        DateTime(2026, 12, 25, 15, 30),
      );
    });

    test('提前档：10m / 1h 按实际时长回退，1d / 7d 按日历日回退', () {
      DateTime? at(String offset) => reminderTargetDateTime(
        dueDate: '2026-12-25',
        dueTime: '15:30',
        reminder: <String, dynamic>{'mode': 'offset', 'offset': offset},
      );
      expect(at('10m'), DateTime(2026, 12, 25, 15, 20));
      expect(at('1h'), DateTime(2026, 12, 25, 14, 30));
      expect(at('1d'), DateTime(2026, 12, 24, 15, 30));
      expect(at('7d'), DateTime(2026, 12, 18, 15, 30));
      expect(at('30m'), isNull, reason: '闭集外的提前量不猜');
    });

    test('只有日期没有时刻 → 固定 09:00，不按提前量回退', () {
      for (final reminder in <Map<String, dynamic>?>[
        <String, dynamic>{'mode': 'atDeadline'},
        <String, dynamic>{'mode': 'offset', 'offset': '10m'},
        <String, dynamic>{'mode': 'offset', 'offset': '1d'},
      ]) {
        expect(
          reminderTargetDateTime(
            dueDate: '2026-12-25',
            dueTime: null,
            reminder: reminder,
          ),
          DateTime(2026, 12, 25, 9, 0),
          reason: '模式=$reminder 仍按 09:00',
        );
      }
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-25',
          dueTime: '',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        DateTime(2026, 12, 25, 9, 0),
      );
    });

    test('自定义提醒 → 自定义日期时刻（不再递归成 null）', () {
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-20',
          dueTime: null,
          reminder: <String, dynamic>{
            'mode': 'custom',
            'customAt': <String, dynamic>{
              'dateKey': '2026-12-24',
              'time': '08:05',
            },
          },
        ),
        DateTime(2026, 12, 24, 8, 5),
      );
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-20',
          dueTime: null,
          reminder: <String, dynamic>{
            'mode': 'custom',
            'customAt': <String, dynamic>{'dateKey': '2026-12-24'},
          },
        ),
        isNull,
        reason: '自定义缺时刻 → 算不出',
      );
    });

    test('off / null / 缺日期 / 脏值 → null', () {
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-25',
          dueTime: '10:00',
          reminder: <String, dynamic>{'mode': 'off'},
        ),
        isNull,
      );
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-25',
          dueTime: '10:00',
          reminder: null,
        ),
        isNull,
      );
      expect(
        reminderTargetDateTime(
          dueDate: null,
          dueTime: '10:00',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        isNull,
      );
      expect(
        reminderTargetDateTime(
          dueDate: '2026-12-25',
          dueTime: '25:00',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        isNull,
      );
      expect(
        reminderTargetDateTime(
          dueDate: '不是日期',
          dueTime: '10:00',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        isNull,
      );
    });
  });

  group('systemAlarmEligible', () {
    final now = DateTime(2026, 12, 24, 10, 0);

    test('今天稍后、明天 → 可设系统闹钟', () {
      expect(systemAlarmEligible(DateTime(2026, 12, 24, 10, 1), now), isTrue);
      expect(systemAlarmEligible(DateTime(2026, 12, 24, 23, 59), now), isTrue);
      expect(systemAlarmEligible(DateTime(2026, 12, 25, 0, 0), now), isTrue);
      expect(systemAlarmEligible(DateTime(2026, 12, 25, 23, 59), now), isTrue);
    });

    test('已经过去、后天及以后、null → 不可设', () {
      expect(systemAlarmEligible(DateTime(2026, 12, 24, 9, 59), now), isFalse);
      expect(systemAlarmEligible(now, now), isFalse, reason: '正好等于现在也算过了');
      expect(systemAlarmEligible(DateTime(2026, 12, 26, 0, 0), now), isFalse);
      expect(systemAlarmEligible(DateTime(2027, 1, 1, 9, 0), now), isFalse);
      expect(systemAlarmEligible(null, now), isFalse);
    });
  });

  group('systemAlarmDisabledReason', () {
    final now = DateTime(2026, 12, 24, 10, 0);

    test('缺时间、已过去、远期三类原因各自说人话', () {
      expect(systemAlarmDisabledReason(null, now), contains('先填截止日期和时刻'));
      expect(
        systemAlarmDisabledReason(DateTime(2026, 12, 24, 9, 0), now),
        contains('已经过去'),
      );
      final far = systemAlarmDisabledReason(DateTime(2026, 12, 26, 9, 0), now);
      expect(far, contains('今天或明天'));
      expect(far, contains('通知栏'));
    });
  });
}
