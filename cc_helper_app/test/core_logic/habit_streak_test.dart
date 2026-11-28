// ============================================================================
// test/core_logic/habit_streak_test.dart —— 习惯统计**自建金样本**（批 9 S1）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.5 / §8.1
//       （笔记 / 习惯无 JS 权威 → **自建金样本**）
//       + 需求稿 §15.2「当前连续算法 / 跨日 / 历史键」（候选口径；
//         HABIT-AC-09~12 验收分层：**候选未逐项批准**，本文件钉的是
//         确定性计算层，非「用户已选」语义）
//
// 【金样本纪律】
//   · 期望值**手算逐值**写死（不是从实现反推）；
//   · 日期运算经 **UTC 日序数**（§2.5 强制）：跨月 / 闰日 / DST 无关性
//     用样本钉住（本包根本不碰本地 DateTime，样本证明结果与 DST 无关）。
// ============================================================================

import 'package:cc_helper_app/core_logic/habit/habit.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一条习惯（创建本地日 2026-11-01）。
Map<String, dynamic> _habit([String created = '2026-11-01']) =>
    <String, dynamic>{'id': 'h1', 'name': '跑步', 'createdAtLocalDay': created};

/// 打卡键列表 → 裸 Map 列表。
List<Map<String, dynamic>> _checkins(
  List<String> days, {
  String habitId = 'h1',
}) => <Map<String, dynamic>>[
  for (final d in days)
    <String, dynamic>{'habitId': habitId, 'dateKey': d, 'updatedAt': 0},
];

void main() {
  group('habitDayOrdinal · 日历日序（UTC 序数）', () {
    test('相邻日 / 跨月 / 跨年 / 闰日的序数差都是 1 天（与本地时区无关）', () {
      final jan31 = habitDayOrdinal('2026-01-31')!;
      final feb1 = habitDayOrdinal('2026-02-01')!;
      expect(feb1 - jan31, 1, reason: '跨月相邻日（不做 +24h 本地迭代）');
      final feb28 = habitDayOrdinal('2028-02-28')!;
      final feb29 = habitDayOrdinal('2028-02-29')!;
      expect(feb29 - feb28, 1, reason: '闰日存在');
      final mar1 = habitDayOrdinal('2026-03-01')!;
      expect(mar1 - habitDayOrdinal('2026-02-28')!, 1);
      final dec31 = habitDayOrdinal('2026-12-31')!;
      expect(habitDayOrdinal('2027-01-01')! - dec31, 1, reason: '跨年');
    });

    test('非法日期 → null（不猜）', () {
      expect(habitDayOrdinal('2026-02-30'), isNull);
      expect(habitDayOrdinal('2026-13-01'), isNull);
      expect(habitDayOrdinal('2026-00-10'), isNull);
      expect(habitDayOrdinal('not-a-date'), isNull);
      expect(habitDayOrdinal(null), isNull);
    });
  });

  group('habitStreak · 当前连续（§15.2 候选算法金样本）', () {
    test('今天已打：从今天向前逐日计（HABIT-AC-07：连 5 天答 5）', () {
      final days = _checkins(<String>[
        '2026-11-20',
        '2026-11-21',
        '2026-11-22',
        '2026-11-23',
        '2026-11-24', // 今天
      ]);
      expect(habitStreak(_habit(), days, '2026-11-24'), 5);
    });

    test('今天未打且昨天已打：从昨天向前计（**今天未结束不断连**，HABIT-AC-09）', () {
      final days = _checkins(<String>[
        '2026-11-20',
        '2026-11-21',
        '2026-11-22',
        '2026-11-23', // 昨天已打
      ]);
      // 今天 10:00 查询（今天未打、未结束）→ 仍显示 4，不提前归零。
      expect(habitStreak(_habit(), days, '2026-11-24'), 4);
    });

    test('今天未打且昨天也缺 → 0（如实，不伪造）', () {
      final days = _checkins(<String>[
        '2026-11-20',
        '2026-11-21',
        '2026-11-22', // 昨天缺
      ]);
      expect(habitStreak(_habit(), days, '2026-11-24'), 0);
    });

    test('中间断一天 → 断点前不计数（连续的真实含义）', () {
      final days = _checkins(<String>[
        '2026-11-18',
        '2026-11-20',
        '2026-11-21',
        '2026-11-22',
        '2026-11-23',
        '2026-11-24', // 今天（18→20 断一天）
      ]);
      expect(
        habitStreak(_habit(), days, '2026-11-24'),
        5,
        reason: '只数 20/21/22/23/24 五天；18 号断点前不计入',
      );
    });

    test('下界 = 创建本地日：连续到创建日为止（创建前噪声不算）', () {
      final days = _checkins(<String>[
        '2026-10-30', // 创建日前（噪声）
        '2026-10-31', // 创建日前（噪声）
        '2026-11-01', // 创建日
        '2026-11-02',
        '2026-11-03',
        '2026-11-04', // 今天
      ]);
      expect(
        habitStreak(_habit(), days, '2026-11-04'),
        4,
        reason: '下界 11-01：只数 01~04 四天；创建前的键不进连续',
      );
    });

    test('未来键不进连续（今天之后的键是噪声）', () {
      final days = _checkins(<String>[
        '2026-11-23',
        '2026-11-24', // 今天
        '2026-11-25', // 未来（噪声）
        '2026-11-26', // 未来（噪声）
      ]);
      expect(
        habitStreak(_habit(), days, '2026-11-24'),
        2,
        reason: '只数 23/24；未来键即使存在也不虚增',
      );
    });

    test('撤销今天后按同算法重算（派生不落盘 → 自然重算）', () {
      final withToday = _checkins(<String>[
        '2026-11-22',
        '2026-11-23',
        '2026-11-24',
      ]);
      expect(habitStreak(_habit(), withToday, '2026-11-24'), 3);
      // 撤销今天 → 今天未打且昨天已打 → 从昨天数。
      final withoutToday = _checkins(<String>['2026-11-22', '2026-11-23']);
      expect(habitStreak(_habit(), withoutToday, '2026-11-24'), 2);
    });

    test('今天创建 + 打今天 = 1；未打 = 0（不因创建边界虚增，HABIT-AC-10）', () {
      expect(
        habitStreak(
          _habit('2026-11-24'),
          _checkins(<String>['2026-11-24']),
          '2026-11-24',
        ),
        1,
      );
      expect(
        habitStreak(_habit('2026-11-24'), _checkins(<String>[]), '2026-11-24'),
        0,
      );
    });

    test('DST 无关性：同样序数差在（假想的）夏令时日也得同样连续', () {
      // ⚠️ 本包用 UTC 序数运算 → 3 月第二个周日本地 23/25 小时**不影响**。
      final days = _checkins(<String>[
        '2027-03-13',
        '2027-03-14',
        '2027-03-15',
      ]); // 纽约 DST 日
      expect(
        habitStreak(_habit('2027-03-01'), days, '2027-03-15'),
        3,
        reason: '「相邻日」按日历日判，不做本地 24h 迭代',
      );
    });

    test('跨月连续（10-31 → 11-01 相邻）', () {
      final days = _checkins(<String>['2026-10-31', '2026-11-01']);
      expect(habitStreak(_habit('2026-10-01'), days, '2026-11-01'), 2);
    });

    test('「今天」不合法 → 0；创建日损坏 → 0（不猜）', () {
      expect(habitStreak(_habit(), _checkins(<String>['2026-11-24']), ''), 0);
      expect(
        habitStreak(
          _habit('bad-date'),
          _checkins(<String>['2026-11-24']),
          '2026-11-24',
        ),
        0,
      );
    });
  });

  group('habitCheckedDaysInMonth · 月内已打卡日（历史只读）', () {
    test('只回真实打卡的日子（升序；跨月不串）', () {
      final days = _checkins(<String>[
        '2026-10-31',
        '2026-11-01',
        '2026-11-03',
        '2026-11-30',
        '2026-12-01',
      ]);
      expect(habitCheckedDaysInMonth(_habit(), days, '2026-11'), <String>[
        '2026-11-01',
        '2026-11-03',
        '2026-11-30',
      ]);
    });

    test('未打卡日如实缺席（负面标签归呈现层，HABIT-AC-04）', () {
      final days = _checkins(<String>['2026-11-01']);
      expect(habitCheckedDaysInMonth(_habit(), days, '2026-11'), <String>[
        '2026-11-01',
      ]);
    });

    test('别人的打卡不串到本习惯（按 habitId 过滤）', () {
      final days = _checkins(<String>['2026-11-02'], habitId: 'h2');
      expect(habitCheckedDaysInMonth(_habit(), days, '2026-11'), isEmpty);
    });

    test('月参数不合法 → 空列表（不猜）', () {
      expect(
        habitCheckedDaysInMonth(_habit(), _checkins(<String>[]), '2026-13'),
        isEmpty,
      );
      expect(
        habitCheckedDaysInMonth(_habit(), _checkins(<String>[]), '2112'),
        isEmpty,
      );
    });
  });
}
