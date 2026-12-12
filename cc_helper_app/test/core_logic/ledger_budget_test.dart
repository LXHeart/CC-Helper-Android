// ============================================================================
// test/core_logic/ledger_budget_test.dart —— P1-3 纯逻辑层
// ----------------------------------------------------------------------------
// 覆盖：千分比预算（整数运算、不过 100% 不截断、未设预算 → null）、
// 扣款日月末钳制（31 日 → 2 月 28/29 日）、周期锚点（以首次扣款月为锚；
// 季度 2/5/8/11 月、年）、待确认账单确定性 id、月份键校验、
// **预算周期（Q1：自然月 / 自定义起止的周期键、区间判断、区间已用聚合）**。
// ============================================================================

import 'package:cc_helper_app/core_logic/ledger/budget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('预算已用千分比（整数运算）', () {
    test('500000 / 1000000 分 → 500（= 50.0%）', () {
      expect(budgetUsedPermille(spentCents: 500000, budgetCents: 1000000), 500);
    });

    test('625 / 1000 分 → 625（= 62.5%）', () {
      expect(budgetUsedPermille(spentCents: 625, budgetCents: 1000), 625);
    });

    test('超 100% 如实返回，不截断：120000 / 100000 分 → 1200', () {
      expect(budgetUsedPermille(spentCents: 120000, budgetCents: 100000), 1200);
    });

    test('未花 → 0；未设预算 → null（不伪装 0%）', () {
      expect(budgetUsedPermille(spentCents: 0, budgetCents: 100000), 0);
      expect(budgetUsedPermille(spentCents: 100, budgetCents: 0), isNull);
      expect(budgetUsedPermille(spentCents: 100, budgetCents: -5), isNull);
    });

    test('千分比 → 展示文本', () {
      expect(budgetPermilleText(625), '62.5%');
      expect(budgetPermilleText(1000), '100.0%');
      expect(budgetPermilleText(1200), '120.0%');
      expect(budgetPermilleText(null), '');
    });
  });

  group('扣款日月末钳制', () {
    test('31 日的订阅在 2 月按月末算（平年 28 日、闰年 29 日）', () {
      expect(
        budgetDueDateKey(monthKey: '2026-02', dayOfMonth: 31),
        '2026-02-28',
      );
      expect(
        budgetDueDateKey(monthKey: '2024-02', dayOfMonth: 31),
        '2024-02-29',
      );
    });

    test('30 日的订阅在 2 月按 28 日算；在 4 月按 30 日算', () {
      expect(
        budgetDueDateKey(monthKey: '2026-02', dayOfMonth: 30),
        '2026-02-28',
      );
      expect(
        budgetDueDateKey(monthKey: '2026-04', dayOfMonth: 30),
        '2026-04-30',
      );
    });

    test('非法月份 → 空串', () {
      expect(budgetDueDateKey(monthKey: '2026-13', dayOfMonth: 15), '');
      expect(budgetDueDateKey(monthKey: '2026-1', dayOfMonth: 15), '');
    });
  });

  group('扣款月判定（周期锚点 = 首次扣款月）', () {
    test('每月：起始月起每月都是扣款月；起始月之前不是', () {
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-10',
          period: 'monthly',
          monthKey: '2026-12',
        ),
        isTrue,
      );
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-10',
          period: 'monthly',
          monthKey: '2026-09',
        ),
        isFalse,
      );
    });

    test('以 2 月为首次扣款月的季度订阅：扣款月恰为 2/5/8/11 月', () {
      // 锚月本身即第 0 个扣款月。
      for (final month in <String>[
        '2026-02',
        '2026-05',
        '2026-08',
        '2026-11',
        '2027-02',
      ]) {
        expect(
          budgetIsDueMonth(
            startMonthKey: '2026-02',
            period: 'quarterly',
            monthKey: month,
          ),
          isTrue,
          reason: '$month 应是扣款月',
        );
      }
      // 中间的月份不是扣款月（含锚之后的间隔月）。
      for (final month in <String>[
        '2026-03',
        '2026-04',
        '2026-06',
        '2026-07',
        '2026-09',
        '2026-10',
        '2026-12',
        '2027-01',
      ]) {
        expect(
          budgetIsDueMonth(
            startMonthKey: '2026-02',
            period: 'quarterly',
            monthKey: month,
          ),
          isFalse,
          reason: '$month 不应是扣款月',
        );
      }
      // 早于首次扣款月的月份一律不是扣款月（锚在 2 月，1 月不扣）。
      for (final month in <String>['2025-11', '2026-01']) {
        expect(
          budgetIsDueMonth(
            startMonthKey: '2026-02',
            period: 'quarterly',
            monthKey: month,
          ),
          isFalse,
          reason: '$month 早于锚，不应是扣款月',
        );
      }
      // 扣款日随扣款月走：5 月扣款日为 2026-05-15。
      expect(
        budgetSubscriptionDueDateKey(
          startMonthKey: '2026-02',
          period: 'quarterly',
          dayOfMonth: 15,
          monthKey: '2026-05',
        ),
        '2026-05-15',
      );
    });

    test('每季度：起始月 + 3 的整数倍才是扣款月', () {
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-10',
          period: 'quarterly',
          monthKey: '2026-10',
        ),
        isTrue,
      );
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-10',
          period: 'quarterly',
          monthKey: '2026-11',
        ),
        isFalse,
      );
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-10',
          period: 'quarterly',
          monthKey: '2027-01',
        ),
        isTrue,
      );
    });

    test('每年：只有起始月同月才是扣款月', () {
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-12',
          period: 'yearly',
          monthKey: '2027-12',
        ),
        isTrue,
      );
      expect(
        budgetIsDueMonth(
          startMonthKey: '2026-12',
          period: 'yearly',
          monthKey: '2027-06',
        ),
        isFalse,
      );
    });

    test('非扣款月 → 扣款日为空串', () {
      expect(
        budgetSubscriptionDueDateKey(
          startMonthKey: '2026-10',
          period: 'quarterly',
          dayOfMonth: 15,
          monthKey: '2026-11',
        ),
        '',
      );
      expect(
        budgetSubscriptionDueDateKey(
          startMonthKey: '2026-10',
          period: 'quarterly',
          dayOfMonth: 15,
          monthKey: '2027-01',
        ),
        '2027-01-15',
      );
    });
  });

  group('月份键与账单 id', () {
    test('月份键校验', () {
      expect(budgetIsMonthKey('2026-12'), isTrue);
      expect(budgetIsMonthKey('2026-13'), isFalse);
      expect(budgetIsMonthKey('2026-1'), isFalse);
      expect(budgetIsMonthKey('2026-12-01'), isFalse);
    });

    test('月份加减', () {
      expect(budgetAddMonths('2026-12', 1), '2027-01');
      expect(budgetAddMonths('2026-01', -1), '2025-12');
    });

    test('待确认账单 id 确定（订阅 + 月份 → 每月只一条）', () {
      expect(
        budgetPendingBillId('sub_1', '2026-12'),
        budgetPendingBillId('sub_1', '2026-12'),
      );
      expect(
        budgetPendingBillId('sub_1', '2026-12') ==
            budgetPendingBillId('sub_1', '2027-01'),
        isFalse,
      );
    });

    test('订阅入账备注固定前缀', () {
      expect(budgetSubscriptionBillNote('视频会员'), '订阅：视频会员');
    });
  });

  group('预算周期键（自然月 / 自定义起止）', () {
    test('自然月周期键 = 月份键；非法月份 → 空串', () {
      expect(budgetMonthPeriodKey('2026-12'), '2026-12');
      expect(budgetMonthPeriodKey('2026-13'), '');
      expect(budgetMonthPeriodKey('2026-1'), '');
      expect(budgetMonthPeriodKey(''), '');
    });

    test('自定义周期键 = 起..止；同起止必然同键；起晚于止 / 假日期 → 空串', () {
      const key = '2026-11-20..2026-12-20';
      expect(
        budgetCustomPeriodKey(
          periodStart: '2026-11-20',
          periodEnd: '2026-12-20',
        ),
        key,
      );
      // 同起止两次生成同一个键（周期键 = 预算唯一键的前提）。
      expect(
        budgetCustomPeriodKey(
          periodStart: '2026-11-20',
          periodEnd: '2026-12-20',
        ),
        budgetCustomPeriodKey(
          periodStart: '2026-11-20',
          periodEnd: '2026-12-20',
        ),
      );
      // 起止同一天 = 只含当天的合法周期。
      expect(
        budgetCustomPeriodKey(
          periodStart: '2026-12-01',
          periodEnd: '2026-12-01',
        ),
        '2026-12-01..2026-12-01',
      );
      expect(
        budgetCustomPeriodKey(
          periodStart: '2026-12-20',
          periodEnd: '2026-11-20',
        ),
        '',
      );
      expect(
        budgetCustomPeriodKey(
          periodStart: '2026-02-30',
          periodEnd: '2026-03-01',
        ),
        '',
      );
      expect(
        budgetCustomPeriodKey(periodStart: '', periodEnd: '2026-03-01'),
        '',
      );
    });

    test('周期类型 / 周期键合法性', () {
      expect(budgetIsPeriodType('month'), isTrue);
      expect(budgetIsPeriodType('custom'), isTrue);
      expect(budgetIsPeriodType('weekly'), isFalse);
      expect(budgetIsPeriodKey('2026-12'), isTrue);
      expect(budgetIsPeriodKey('2026-11-20..2026-12-20'), isTrue);
      expect(budgetIsPeriodKey('2026-13'), isFalse);
      expect(budgetIsPeriodKey('2026-12-20..2026-11-20'), isFalse);
    });

    test('周期键 → 区间：自然月取整月（含闰年 2 月）；自定义取起止；非法 → null', () {
      expect(budgetRangeOfKey('2026-12'), (
        start: '2026-12-01',
        end: '2026-12-31',
      ));
      expect(budgetRangeOfKey('2026-02'), (
        start: '2026-02-01',
        end: '2026-02-28',
      ));
      expect(budgetRangeOfKey('2024-02'), (
        start: '2024-02-01',
        end: '2024-02-29',
      ));
      expect(budgetRangeOfKey('2026-11-20..2026-12-20'), (
        start: '2026-11-20',
        end: '2026-12-20',
      ));
      expect(budgetRangeOfKey('2026-13'), isNull);
      expect(budgetRangeOfKey('2026-11-20..'), isNull);
      expect(budgetRangeOfKey('2026-12-20..2026-11-20'), isNull);
    });

    test('budgetRangeOf：自然月用月份键；自定义用起止；集外类型 → null', () {
      expect(budgetRangeOf(periodType: 'month', monthKey: '2026-12'), (
        start: '2026-12-01',
        end: '2026-12-31',
      ));
      expect(
        budgetRangeOf(
          periodType: 'custom',
          monthKey: '',
          periodStart: '2026-11-20',
          periodEnd: '2026-12-20',
        ),
        (start: '2026-11-20', end: '2026-12-20'),
      );
      // 自定义周期必须给起止（缺 → null，不拿 monthKey 猜）。
      expect(budgetRangeOf(periodType: 'custom', monthKey: '2026-12'), isNull);
      expect(budgetRangeOf(periodType: 'weird', monthKey: '2026-12'), isNull);
    });
  });

  group('预算周期区间判断（含端点）', () {
    const start = '2026-11-20';
    const end = '2026-12-20';

    test('某日：起止端点都算在区间内，前后一天不算', () {
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-11-20',
        ),
        isTrue,
        reason: '起点含端点',
      );
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-12-20',
        ),
        isTrue,
        reason: '终点含端点',
      );
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-12-10',
        ),
        isTrue,
      );
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-11-19',
        ),
        isFalse,
      );
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-12-21',
        ),
        isFalse,
      );
      expect(
        budgetRangeContainsDate(
          periodStart: start,
          periodEnd: end,
          dateKey: '2026-11-31',
        ),
        isFalse,
        reason: '假日期不算落在区间内',
      );
    });

    test('某月：与该月任一天重叠即算落在周期内', () {
      // 11-20..12-20 压住 11 月与 12 月的部分天数。
      expect(
        budgetRangeContainsMonth(
          periodStart: start,
          periodEnd: end,
          monthKey: '2026-11',
        ),
        isTrue,
      );
      expect(
        budgetRangeContainsMonth(
          periodStart: start,
          periodEnd: end,
          monthKey: '2026-12',
        ),
        isTrue,
      );
      expect(
        budgetRangeContainsMonth(
          periodStart: start,
          periodEnd: end,
          monthKey: '2026-10',
        ),
        isFalse,
      );
      expect(
        budgetRangeContainsMonth(
          periodStart: start,
          periodEnd: end,
          monthKey: '2027-01',
        ),
        isFalse,
      );
      // 自然月区间不跨月。
      expect(
        budgetRangeContainsMonth(
          periodStart: '2026-12-01',
          periodEnd: '2026-12-31',
          monthKey: '2027-01',
        ),
        isFalse,
      );
    });

    test('两区间重叠：端点相接算重叠，隔一天不算', () {
      expect(
        budgetRangesOverlap(
          startA: '2026-12-01',
          endA: '2026-12-31',
          startB: '2026-12-31',
          endB: '2027-01-05',
        ),
        isTrue,
        reason: '同一天不能同时归两条预算',
      );
      expect(
        budgetRangesOverlap(
          startA: '2026-12-01',
          endA: '2026-12-31',
          startB: '2027-01-01',
          endB: '2027-01-31',
        ),
        isFalse,
        reason: '相邻但不共日 → 不算重叠',
      );
      expect(
        budgetRangesOverlap(
          startA: '2026-11-20',
          endA: '2026-12-20',
          startB: '2026-12-10',
          endB: '2026-12-15',
        ),
        isTrue,
      );
      expect(
        budgetRangesOverlap(
          startA: '2026-11-20',
          endA: '2026-12-20',
          startB: '2026-02-30',
          endB: '2026-03-01',
        ),
        isFalse,
        reason: '非法区间不参与重叠判定',
      );
    });

    test('区间已用：只计区间内支出（含端点、不含收入）', () {
      final entries = <BudgetSpendFact>[
        (dateKey: '2026-11-19', isExpense: true, amountCents: 100),
        (dateKey: '2026-11-20', isExpense: true, amountCents: 200),
        (dateKey: '2026-12-20', isExpense: true, amountCents: 300),
        (dateKey: '2026-12-21', isExpense: true, amountCents: 400),
        (dateKey: '2026-11-25', isExpense: false, amountCents: 900),
      ];
      expect(
        budgetSumSpentInRange(
          entries: entries,
          periodStart: '2026-11-20',
          periodEnd: '2026-12-20',
        ),
        500,
        reason: '起止端点各计一笔，区间外与收入都不计',
      );
      expect(
        budgetSumSpentInRange(
          entries: entries,
          periodStart: '2026-12-01',
          periodEnd: '2026-12-31',
        ),
        700,
        reason: '整月区间含 12-20（300）与 12-21（400）两笔支出',
      );
      expect(
        budgetSumSpentInRange(
          entries: entries,
          periodStart: '2027-01-01',
          periodEnd: '2027-01-31',
        ),
        0,
      );
    });
  });
}
