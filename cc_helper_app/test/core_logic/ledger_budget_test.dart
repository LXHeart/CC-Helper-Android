// ============================================================================
// test/core_logic/ledger_budget_test.dart —— P1-3 纯逻辑层
// ----------------------------------------------------------------------------
// 覆盖：千分比预算（整数运算、不过 100% 不截断、未设预算 → null）、
// 扣款日月末钳制（31 日 → 2 月 28/29 日）、周期锚点（季度/年）、
// 待确认账单确定性 id、月份键校验。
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

  group('扣款月判定（周期锚点 = 登记月）', () {
    test('每月：登记月起每月都是扣款月；登记月之前不是', () {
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

    test('每季度：登记月 + 3 的整数倍才是扣款月', () {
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

    test('每年：只有登记月同月才是扣款月', () {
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
}
