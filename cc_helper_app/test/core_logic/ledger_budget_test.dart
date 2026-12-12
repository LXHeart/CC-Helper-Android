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

  group('扣款月判定（周期锚点 = startMonthKey 形参）', () {
    test('每月：锚月起每月都是扣款月；锚月之前不是', () {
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

    test('每季度：锚月 + 3 的整数倍才是扣款月', () {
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

    test('每年：只有锚月同月才是扣款月', () {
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

  group('扣款月判定（Q5 改锚：以首次扣款月为锚，登记时用户指定）', () {
    test('2 月为锚的季度订阅 → 扣款月恰为 2 / 5 / 8 / 11 月', () {
      for (final due in <String>[
        '2027-02',
        '2027-05',
        '2027-08',
        '2027-11',
      ]) {
        expect(
          budgetIsDueMonth(
            startMonthKey: '2027-02',
            period: 'quarterly',
            monthKey: due,
          ),
          isTrue,
          reason: '$due 应是扣款月',
        );
      }
      for (final notDue in <String>['2027-03', '2027-04', '2027-06']) {
        expect(
          budgetIsDueMonth(
            startMonthKey: '2027-02',
            period: 'quarterly',
            monthKey: notDue,
          ),
          isFalse,
          reason: '$notDue 不应是扣款月',
        );
      }
    });

    test('早于锚的月份 → 不是扣款月；锚月本身即第 0 个扣款月', () {
      expect(
        budgetIsDueMonth(
          startMonthKey: '2027-02',
          period: 'quarterly',
          monthKey: '2027-01',
        ),
        isFalse,
      );
      expect(
        budgetIsDueMonth(
          startMonthKey: '2027-02',
          period: 'quarterly',
          monthKey: '2027-02',
        ),
        isTrue,
      );
    });

    test('2 月锚季度订阅的扣款日（31 号 → 2 月钳到 28/29，不挪月）', () {
      expect(
        budgetSubscriptionDueDateKey(
          startMonthKey: '2027-02',
          period: 'quarterly',
          dayOfMonth: 31,
          monthKey: '2027-02',
        ),
        '2027-02-28',
      );
      expect(
        budgetSubscriptionDueDateKey(
          startMonthKey: '2027-02',
          period: 'quarterly',
          dayOfMonth: 31,
          monthKey: '2027-11',
        ),
        '2027-11-30',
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

  group('Q1 预算周期键与区间（自然月 / 自定义起止）', () {
    test('周期类型合法值：month / custom；集外不认', () {
      expect(budgetIsPeriodType('month'), isTrue);
      expect(budgetIsPeriodType('custom'), isTrue);
      expect(budgetIsPeriodType('week'), isFalse);
      expect(budgetIsPeriodType(''), isFalse);
    });

    test('周期键生成：自然月 = YYYY-MM；自定义 = 起止拼接且同起止同键', () {
      // 自然月键本身就是月份键。
      expect(budgetIsPeriodKey('2026-12'), isTrue);
      // 自定义：合法起止拼接；同起止必得同键（幂等）。
      expect(
        budgetCustomPeriodKey('2026-12-25', '2027-01-24'),
        '2026-12-25..2027-01-24',
      );
      expect(
        budgetCustomPeriodKey('2026-12-25', '2027-01-24'),
        budgetCustomPeriodKey('2026-12-25', '2027-01-24'),
      );
      expect(budgetIsPeriodKey('2026-12-25..2027-01-24'), isTrue);
      // 起止倒置 / 非真实日期 → 空串（不猜、不交换）。
      expect(budgetCustomPeriodKey('2027-01-24', '2026-12-25'), '');
      expect(budgetCustomPeriodKey('2026-02-30', '2026-03-01'), '');
      expect(budgetIsPeriodKey('2026-13'), isFalse);
      expect(budgetIsPeriodKey('2026-12-25..2027-01-24..oops'), isFalse);
    });

    test('周期键 → 区间：自然月展开当月 1 日 ~ 月末；自定义即起止；非法 → null', () {
      expect(
        budgetPeriodRangeOf('2026-02'),
        (start: '2026-02-01', end: '2026-02-28'),
      );
      // 闰年 2 月。
      expect(
        budgetPeriodRangeOf('2028-02'),
        (start: '2028-02-01', end: '2028-02-29'),
      );
      expect(
        budgetPeriodRangeOf('2026-12-25..2027-01-24'),
        (start: '2026-12-25', end: '2027-01-24'),
      );
      expect(budgetPeriodRangeOf('2026-13'), isNull);
      expect(budgetPeriodRangeOf('2026-01-31..2026-01-30'), isNull);
    });

    test('区间判断：起止边界含端点；区间外的日不在内', () {
      const start = '2026-12-25';
      const end = '2027-01-24';
      // 含端点。
      expect(
        budgetDateInPeriod(dateKey: start, start: start, end: end),
        isTrue,
      );
      expect(budgetDateInPeriod(dateKey: end, start: start, end: end), isTrue);
      // 区间内 / 区间外。
      expect(
        budgetDateInPeriod(dateKey: '2027-01-01', start: start, end: end),
        isTrue,
      );
      expect(
        budgetDateInPeriod(dateKey: '2026-12-24', start: start, end: end),
        isFalse,
      );
      expect(
        budgetDateInPeriod(dateKey: '2027-01-25', start: start, end: end),
        isFalse,
      );
    });

    test('某月与区间相交：含交集的月算，首尾月也算；无交集不算', () {
      const start = '2026-12-25';
      const end = '2027-01-24';
      // 首月 / 尾月相交；中间月相交。
      expect(
        budgetMonthOverlapsPeriod(monthKey: '2026-12', start: start, end: end),
        isTrue,
      );
      expect(
        budgetMonthOverlapsPeriod(monthKey: '2027-01', start: start, end: end),
        isTrue,
      );
      // 相邻月不交（区间外一天都不沾）。
      expect(
        budgetMonthOverlapsPeriod(monthKey: '2026-11', start: start, end: end),
        isFalse,
      );
      expect(
        budgetMonthOverlapsPeriod(monthKey: '2027-02', start: start, end: end),
        isFalse,
      );
    });

    test('区间已用聚合：只计 dateKey 在区间内的支出方向；收入与区间外不计', () {
      final spent = budgetSpentInPeriod(
        records: <({String dateKey, bool isOut, int amountCents})>[
          (dateKey: '2026-12-25', isOut: true, amountCents: 1000),
          (dateKey: '2026-12-31', isOut: true, amountCents: 2000),
          (dateKey: '2027-01-24', isOut: true, amountCents: 4000),
          // 区间外（前 / 后）不计。
          (dateKey: '2026-12-24', isOut: true, amountCents: 8000),
          (dateKey: '2027-01-25', isOut: true, amountCents: 16000),
          // 收入不计。
          (dateKey: '2027-01-01', isOut: false, amountCents: 32000),
        ],
        start: '2026-12-25',
        end: '2027-01-24',
      );
      expect(spent, 7000);
    });

    test('区间覆盖的月份键：含首尾月、跨年正确、升序', () {
      expect(
        budgetMonthsCoveredBy(start: '2026-12-25', end: '2027-01-24'),
        <String>['2026-12', '2027-01'],
      );
      expect(
        budgetMonthsCoveredBy(start: '2026-03-01', end: '2026-03-31'),
        <String>['2026-03'],
      );
      expect(
        budgetMonthsCoveredBy(start: 'bad', end: '2027-01-24'),
        isEmpty,
      );
    });

    test('适用周期键查找：优先包含今天的；否则起点最晚的；无相交 → 空串', () {
      const keys = <String>['2026-12', '2026-12-25..2027-01-24'];
      // 查 12 月、今天 12-28：两个键都与 12 月相交，但只有自定义键包含
      // 今天 → 取自定义键。
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: keys,
          monthKey: '2026-12',
          todayKey: '2026-12-28',
        ),
        '2026-12-25..2027-01-24',
      );
      // 查 12 月、今天 12-09（不在自定义键区间内）：相交候选里起点最晚的
      // 是自定义键（12-25 晚于 12-01）→ 取自定义键。
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: keys,
          monthKey: '2026-12',
          todayKey: '2026-12-09',
        ),
        '2026-12-25..2027-01-24',
      );
      // 无相交 → 空串。
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: keys,
          monthKey: '2027-06',
          todayKey: '2026-12-09',
        ),
        '',
      );
      // 自然月预算单独存在时按月命中（旧行为）。
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: <String>['2026-12'],
          monthKey: '2026-12',
          todayKey: '2026-12-09',
        ),
        '2026-12',
      );
    });

    test('区间跨度（月）：单日 = 1；跨月 / 跨年 / 上限外如实算；非法 → 0', () {
      // 单日周期（start == end）= 1 个月。
      expect(
        budgetPeriodSpanMonths(start: '2026-12-09', end: '2026-12-09'),
        1,
      );
      // 部分月相接（起止日不同月）= 2；整 3 个月 = 3。
      expect(
        budgetPeriodSpanMonths(start: '2026-12-25', end: '2027-01-24'),
        2,
      );
      expect(
        budgetPeriodSpanMonths(start: '2026-10-01', end: '2026-12-31'),
        3,
      );
      // 恰 24 个月（写侧上限值）。
      expect(
        budgetPeriodSpanMonths(start: '2025-01-01', end: '2026-12-31'),
        24,
      );
      // 上限外极端键（底层日期允许 1000–9999 年）：如实算出约 10.8 万个月
      // ——这正是写侧要拒绝、读侧要降级的量级。
      expect(
        budgetPeriodSpanMonths(start: '1000-01-01', end: '9999-12-31'),
        9999 * 12 + 11 - (1000 * 12 + 0) + 1,
      );
      // 起止不合法 / 倒置 → 0。
      expect(budgetPeriodSpanMonths(start: 'bad', end: '2027-01-24'), 0);
      expect(budgetPeriodSpanMonths(start: '2026-02-30', end: '2026-03-01'), 0);
      expect(budgetPeriodSpanMonths(start: '2027-01-24', end: '2026-12-25'), 0);
    });

    test('单日自定义周期（start == end）：键 / 区间 / 覆盖月 / 边界判断全链合法', () {
      const day = '2026-12-09';
      // 键：同日拼接合法、非空。
      final key = budgetCustomPeriodKey(day, day);
      expect(key, '$day..$day');
      expect(budgetIsPeriodKey(key), isTrue);
      // 区间：起止同日、含端点。
      expect(budgetPeriodRangeOf(key), (start: day, end: day));
      expect(
        budgetDateInPeriod(dateKey: day, start: day, end: day),
        isTrue,
        reason: '单日周期含当日（端点）',
      );
      expect(
        budgetDateInPeriod(dateKey: '2026-12-08', start: day, end: day),
        isFalse,
      );
      expect(
        budgetDateInPeriod(dateKey: '2026-12-10', start: day, end: day),
        isFalse,
      );
      // 覆盖月：单日只覆盖所在一个月。
      expect(
        budgetMonthsCoveredBy(start: day, end: day),
        <String>['2026-12'],
      );
      // 区间聚合：只计当日支出。
      expect(
        budgetSpentInPeriod(
          records: <({String dateKey, bool isOut, int amountCents})>[
            (dateKey: day, isOut: true, amountCents: 1000),
            (dateKey: '2026-12-08', isOut: true, amountCents: 8000),
            (dateKey: '2026-12-10', isOut: true, amountCents: 16000),
            (dateKey: day, isOut: false, amountCents: 32000),
          ],
          start: day,
          end: day,
        ),
        1000,
      );
      // 适用键：单日周期与所在月相交；含当天 → 优先命中。
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: <String>[key, '2026-12'],
          monthKey: '2026-12',
          todayKey: day,
        ),
        key,
        reason: '单日周期包含今天 → 优先取它',
      );
      expect(
        budgetApplicablePeriodKeyOf(
          periodKeys: <String>[key],
          monthKey: '2026-12',
          todayKey: '2026-12-10',
        ),
        key,
        reason: '唯一相交候选 → 无包含今天的也取它（起点最晚规则）',
      );
    });
  });
}
