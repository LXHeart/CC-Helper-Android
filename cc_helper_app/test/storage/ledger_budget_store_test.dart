// ============================================================================
// test/storage/ledger_budget_store_test.dart —— P1-3 存储层 + 命令层
// ----------------------------------------------------------------------------
// 覆盖：
//   S1  LedgerBudgetStore 五态（empty / ok / corrupted / badVersion /
//       ioError）+ 条目级损坏（预算重复月 / 订阅分类集外 / 账单状态集外 /
//       (subscriptionId, monthKey) 重复 = 损坏）；
//   C1  命令层校验（订阅名 / 金额 / 分类 / 周期 / 扣款日 / 首次扣款月同因失败）；
//   C1b Q1 预算周期（custom roundtrip 保真、旧格式默认自然月、坏形态判损坏、
//       同周期键覆盖不论金额先于重叠判定、其余区间重叠拒绝）；
//   B1  待确认账单生成（扣款日已到才生成、每月只一条、季度锚点、暂停不生成）；
//   B2  确认 / 忽略幂等（重复确认不重复落库——状态机层面；账目防重见工具测试）；
//   D1  删除订阅连带未确认账单、已确认账单保留；
//   E1  导出信封形状（version 1 + 三数组）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _key = 'shelf-life-manager-v1_ledger_budget';

/// 固定时钟：2026-12-09（周三）——登记月 = 2026-12。
DateTime _fixedNow() => DateTime(2026, 12, 9, 9);

LedgerBudgetCommands _commands(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return LedgerBudgetCommands(LedgerBudgetStore(rawStore: store, queue: queue));
}

Map<String, dynamic> _envelope({
  List<dynamic> budgets = const <dynamic>[],
  List<dynamic> subscriptions = const <dynamic>[],
  List<dynamic> bills = const <dynamic>[],
  int version = 1,
}) => <String, dynamic>{
  'version': version,
  'budgets': budgets,
  'subscriptions': subscriptions,
  'bills': bills,
  'updatedAt': 0,
};

Map<String, dynamic> _subscription(
  String id, {
  String name = '视频会员',
  int amountCents = 2500,
  String categoryId = 'entertainment',
  String period = 'monthly',
  int dayOfMonth = 5,
  String startMonthKey = '2026-12',
  bool active = true,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'amountCents': amountCents,
  'categoryId': categoryId,
  'period': period,
  'dayOfMonth': dayOfMonth,
  'startMonthKey': startMonthKey,
  'active': active,
  'createdAt': 100,
};

Map<String, dynamic> _bill(
  String id, {
  String subscriptionId = 'sub_1',
  String monthKey = '2026-12',
  String dueDateKey = '2026-12-05',
  int amountCents = 2500,
  String status = 'pending',
}) => <String, dynamic>{
  'id': id,
  'subscriptionId': subscriptionId,
  'monthKey': monthKey,
  'dueDateKey': dueDateKey,
  'amountCents': amountCents,
  'status': status,
  'createdAt': 100,
};

void main() {
  setUp(() {
    setDB(null);
    coreNow = _fixedNow;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  group('S1 读侧五态', () {
    test('空库 → empty（合法空态，不是错误态）', () async {
      final store = LedgerBudgetStore(rawStore: FakeRawStore());
      final r = await store.loadState();
      expect(r.state, 'empty');
      expect(r.budgets, isEmpty);
      expect(r.envelope?['version'], 1);
      expect(LedgerBudgetStore.isReadError(r.state), isFalse);
    });

    test('ok：三数组字段保真', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              <String, dynamic>{'monthKey': '2026-12', 'amountCents': 500000},
            ],
            subscriptions: <dynamic>[_subscription('sub_1')],
            bills: <dynamic>[_bill('bill_sub_1_2026-12')],
          ),
        ),
      );
      final r = await LedgerBudgetStore(rawStore: raw).loadState();
      expect(r.state, 'ok');
      expect(r.budgets.single.amountCents, 500000);
      expect(r.subscriptions.single.name, '视频会员');
      expect(r.bills.single.isPending, isTrue);
    });

    test('损坏：预算同月重复 / 订阅分类集外 / 账单状态集外 / 账单月重复', () async {
      final cases = <Map<String, dynamic>>[
        _envelope(
          budgets: <dynamic>[
            <String, dynamic>{'monthKey': '2026-12', 'amountCents': 100},
            <String, dynamic>{'monthKey': '2026-12', 'amountCents': 200},
          ],
        ),
        _envelope(
          subscriptions: <dynamic>[
            _subscription('sub_1', categoryId: 'not_a_category'),
          ],
        ),
        _envelope(bills: <dynamic>[_bill('b1', status: 'weird')]),
        _envelope(
          bills: <dynamic>[
            _bill('b1', subscriptionId: 'sub_1', monthKey: '2026-12'),
            _bill('b2', subscriptionId: 'sub_1', monthKey: '2026-12'),
          ],
        ),
        _envelope(version: 2),
      ];
      for (final disk in cases) {
        final raw = FakeRawStore();
        raw.seed(_key, jsonEncode(disk));
        final r = await LedgerBudgetStore(rawStore: raw).loadState();
        expect(
          r.state,
          isIn(<String>['corrupted', 'badVersion']),
          reason: '坏信封必须报损坏 / 版本不认识，不伪装空库：$disk',
        );
      }
    });

    test('坏 JSON → corrupted', () async {
      final raw = FakeRawStore();
      raw.seed(_key, '{not json');
      final r = await LedgerBudgetStore(rawStore: raw).loadState();
      expect(r.state, 'corrupted');
    });
  });

  group('C1 命令层校验', () {
    test('设预算：非法月份 / 越界金额 → 稳定原因码，不落库', () async {
      final commands = _commands(FakeRawStore());
      final badMonth = await commands.setBudget(
        monthKey: '2026-13',
        amountCents: 100,
      );
      expect(badMonth.ok, isFalse);
      expect(badMonth.reason, errBudgetMonthInvalid);
      final badAmount = await commands.setBudget(
        monthKey: '2026-12',
        amountCents: 0,
      );
      expect(badAmount.ok, isFalse);
      expect(badAmount.reason, errBudgetAmountInvalid);
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['budgets'], isEmpty);
    });

    test('设预算：同月重复设置 = 覆盖，不新增', () async {
      final commands = _commands(FakeRawStore());
      await commands.setBudget(monthKey: '2026-12', amountCents: 500000);
      await commands.setBudget(monthKey: '2026-12', amountCents: 600000);
      final read = await commands.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(1));
      expect((budgets.single as Map<String, dynamic>)['amountCents'], 600000);
    });

    test('登记订阅：空名 / 超长名 / 收入类分类 / 集外周期 / 越界扣款日 / 非法首次扣款月 → 失败', () async {
      final commands = _commands(FakeRawStore());
      final cases = <Future<CommandOutcome> Function()>[
        () => commands.addSubscription(
          name: ' ',
          amountCents: 100,
          dayOfMonth: 5,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '名' * 31,
          amountCents: 100,
          dayOfMonth: 5,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '工资',
          amountCents: 100,
          categoryId: 'salary',
          dayOfMonth: 5,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          period: 'weekly',
          dayOfMonth: 5,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 0,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 32,
          startMonthKey: '2026-12',
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 5,
          startMonthKey: '2026-13',
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 5,
          startMonthKey: '',
        ),
      ];
      final reasons = <String>[
        errSubscriptionNameEmpty,
        errSubscriptionNameTooLong,
        errSubscriptionCategoryInvalid,
        errSubscriptionPeriodInvalid,
        errSubscriptionDayInvalid,
        errSubscriptionDayInvalid,
        errSubscriptionStartMonthInvalid,
        errSubscriptionStartMonthInvalid,
      ];
      for (var i = 0; i < cases.length; i++) {
        final outcome = await cases[i]();
        expect(outcome.ok, isFalse, reason: '第 $i 个用例应失败');
        expect(outcome.reason, reasons[i]);
      }
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['subscriptions'], isEmpty);
    });

    test('登记订阅：显式首次扣款月落库保真（Q5 改锚：不再取登记月兜底）', () async {
      final commands = _commands(FakeRawStore());
      final added = await commands.addSubscription(
        name: '季度会员',
        amountCents: 9000,
        period: 'quarterly',
        dayOfMonth: 10,
        startMonthKey: '2026-02',
      );
      expect(added.ok, isTrue);
      final read = await commands.read();
      final subscriptions =
          (read.data! as Map<String, dynamic>)['subscriptions'] as List;
      expect(subscriptions, hasLength(1));
      expect(
        (subscriptions.single as Map<String, dynamic>)['startMonthKey'],
        '2026-02',
        reason: '登记传的首次扣款月应原样落库，而不是登记当月 2026-12',
      );
    });
  });

  group('C1b Q1 预算周期（自然月 / 自定义起止）', () {
    test('MonthlyBudget 带 custom 周期序列化 roundtrip 保真；旧格式读回默认自然月', () async {
      const custom = MonthlyBudget(
        monthKey: '2026-12-25..2027-01-24',
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-12-25',
        periodEnd: '2027-01-24',
      );
      final roundtrip = MonthlyBudget.fromMap(custom.toMap());
      expect(roundtrip.monthKey, custom.monthKey);
      expect(roundtrip.amountCents, custom.amountCents);
      expect(roundtrip.periodType, 'custom');
      expect(roundtrip.periodStart, '2026-12-25');
      expect(roundtrip.periodEnd, '2027-01-24');

      // 旧格式（无周期字段）→ 默认自然月（向后兼容，信封版本保持 1）。
      final raw = FakeRawStore();
      raw.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              <String, dynamic>{'monthKey': '2026-12', 'amountCents': 500000},
            ],
          ),
        ),
      );
      final r = await LedgerBudgetStore(rawStore: raw).loadState();
      expect(r.state, 'ok', reason: '无周期字段的旧格式不得判损坏');
      expect(r.budgets.single.periodType, 'month');
      expect(r.budgets.single.periodStart, '');
      expect(r.budgets.single.periodEnd, '');
    });

    test('store 读侧收回自定义周期键不判损坏；键与起止不自洽 / 周期类型集外 → 损坏', () async {
      // 自定义周期键能被读侧收回（不判损坏）。
      final okRaw = FakeRawStore();
      okRaw.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              <String, dynamic>{
                'monthKey': '2026-12-25..2027-01-24',
                'amountCents': 500000,
                'periodType': 'custom',
                'periodStart': '2026-12-25',
                'periodEnd': '2027-01-24',
              },
            ],
          ),
        ),
      );
      final ok = await LedgerBudgetStore(rawStore: okRaw).loadState();
      expect(ok.state, 'ok');
      expect(ok.budgets.single.isCustomPeriod, isTrue);
      expect(ok.budgets.single.amountCents, 500000);

      // 坏形态逐个判损坏：周期类型集外 / custom 缺起止 / 键与起止不自洽 /
      // custom 的键不是起止拼接格式。
      final badCases = <(String, String, String, String?, String?)>[
        (
          'periodType 集外',
          '2026-12-25..2027-01-24',
          'week',
          '2026-12-25',
          '2027-01-24',
        ),
        ('缺 periodStart', '2026-12-25..2027-01-24', 'custom', null, '2027-01-24'),
        ('键与起止不符', '2026-12-25..2027-01-25', 'custom', '2026-12-25', '2027-01-24'),
        ('起止倒置', '2027-01-24..2026-12-25', 'custom', '2027-01-24', '2026-12-25'),
        ('month 型键非月份', '2026-12-25..2027-01-24', 'month', '', ''),
      ];
      for (final (label, key, type, start, end) in badCases) {
        final raw = FakeRawStore();
        raw.seed(
          _key,
          jsonEncode(
            _envelope(
              budgets: <dynamic>[
                <String, dynamic>{
                  'monthKey': key,
                  'amountCents': 100,
                  'periodType': type,
                  'periodStart': start,
                  'periodEnd': end,
                },
              ],
            ),
          ),
        );
        final r = await LedgerBudgetStore(rawStore: raw).loadState();
        expect(r.state, 'corrupted', reason: '$label 必须按损坏算，不猜');
      }
    });

    test('setBudget：custom 起止缺失 / 格式非法 / 倒置 / 周期类型集外 → 稳定原因码不落库', () async {
      final commands = _commands(FakeRawStore());
      final cases = <Future<CommandOutcome> Function()>[
        () => commands.setBudget(
          monthKey: '',
          amountCents: 100,
          periodType: 'custom',
        ),
        () => commands.setBudget(
          monthKey: '',
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2026-12-25',
        ),
        () => commands.setBudget(
          monthKey: '',
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2026-02-30',
          periodEnd: '2026-03-01',
        ),
        () => commands.setBudget(
          monthKey: '',
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2027-01-24',
          periodEnd: '2026-12-25',
        ),
        () => commands.setBudget(
          monthKey: '2026-12',
          amountCents: 100,
          periodType: 'week',
        ),
      ];
      final reasons = <String>[
        errBudgetPeriodRangeInvalid,
        errBudgetPeriodRangeInvalid,
        errBudgetPeriodRangeInvalid,
        errBudgetPeriodRangeInvalid,
        errBudgetPeriodTypeInvalid,
      ];
      for (var i = 0; i < cases.length; i++) {
        final outcome = await cases[i]();
        expect(outcome.ok, isFalse, reason: '第 $i 个用例应失败');
        expect(outcome.reason, reasons[i], reason: '第 $i 个用例原因码不符');
      }
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['budgets'], isEmpty);
    });

    test('同周期键重复设置 = 覆盖不新增（含同周期异额）；自然月与 A 不重叠可设、重叠同因拒绝', () async {
      final commands = _commands(FakeRawStore());
      final customKey = '2026-12-25..2027-01-24';
      final first = await commands.setBudget(
        monthKey: '',
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-12-25',
        periodEnd: '2027-01-24',
      );
      expect(first.ok, isTrue);
      // 同周期异额 → 仍覆盖（命令层现规则：同周期键覆盖不论金额）。
      final second = await commands.setBudget(
        monthKey: '',
        amountCents: 600000,
        periodType: 'custom',
        periodStart: '2026-12-25',
        periodEnd: '2027-01-24',
      );
      expect(second.ok, isTrue);
      final read = await commands.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(1));
      final saved = budgets.single as Map<String, dynamic>;
      expect(saved['amountCents'], 600000);
      expect(saved['monthKey'], customKey);
      expect(saved['periodType'], 'custom');
      expect(saved['periodStart'], '2026-12-25');
      expect(saved['periodEnd'], '2027-01-24');

      // 自然月缺省参数行为不变：与自定义周期 A **不重叠**的月份照常落库
      // （同月覆盖；periodType 默认 month）。⚠️ 重叠拒绝对自然月同样生效
      // （自然月展开为当月 1 日 ~ 月末再判重叠）——这里用 2026-11，不用
      // 与 A 重叠的 2026-12（重叠的 2026-12 在本用例末尾单独断言拒绝）。
      await commands.setBudget(monthKey: '2026-11', amountCents: 100000);
      await commands.setBudget(monthKey: '2026-11', amountCents: 200000);
      final naturalRead = await commands.read();
      final all = (naturalRead.data! as Map<String, dynamic>)['budgets'] as List;
      expect(all, hasLength(2), reason: '自然月预算与自定义周期互不覆盖');
      final natural = all.firstWhere(
        (dynamic b) => (b as Map<String, dynamic>)['monthKey'] == '2026-11',
      ) as Map<String, dynamic>;
      expect(natural['amountCents'], 200000);
      expect(natural['periodType'], 'month');

      // 自然月 2026-12（12-01..12-31）与 A（12-25..01-24）日期区间重叠
      // → 同因拒绝不落库（重叠规则不分周期类型，同一时刻至多一条生效）。
      final overlapNatural = await commands.setBudget(
        monthKey: '2026-12',
        amountCents: 300000,
      );
      expect(overlapNatural.ok, isFalse);
      expect(overlapNatural.reason, errBudgetPeriodOverlap);
      final afterOverlap = await commands.read();
      expect(
        ((afterOverlap.data! as Map<String, dynamic>)['budgets'] as List)
            .where(
              (dynamic b) =>
                  (b as Map<String, dynamic>)['monthKey'] == '2026-12',
            ),
        isEmpty,
        reason: '被拒的自然月不落库',
      );
    });

    test('重叠拒绝不落库；同周期键覆盖先于重叠判定（顺序用例）', () async {
      final commands = _commands(FakeRawStore());
      // ① 先设自定义周期 A（12-25..01-24）。
      final a = await commands.setBudget(
        monthKey: '',
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-12-25',
        periodEnd: '2027-01-24',
      );
      expect(a.ok, isTrue);
      // ② 与 A 自身「重叠」的同周期键异额设置 → 走覆盖分支，成功
      //    （证明覆盖判定先于重叠判定）。
      final sameKey = await commands.setBudget(
        monthKey: '',
        amountCents: 600000,
        periodType: 'custom',
        periodStart: '2026-12-25',
        periodEnd: '2027-01-24',
      );
      expect(sameKey.ok, isTrue);
      // ③ 其余与 A 日期区间重叠的新周期（01-20 起，与 A 尾部重叠）→ 拒绝。
      final overlap = await commands.setBudget(
        monthKey: '',
        amountCents: 100000,
        periodType: 'custom',
        periodStart: '2027-01-20',
        periodEnd: '2027-02-19',
      );
      expect(overlap.ok, isFalse);
      expect(overlap.reason, errBudgetPeriodOverlap);
      // ④ 自然月 2026-11（11-01..11-30，与 A 不重叠）→ 成功。
      final apart = await commands.setBudget(
        monthKey: '2026-11',
        amountCents: 100000,
      );
      expect(apart.ok, isTrue);
      // 最终库里恰两条：A（覆盖后 600000）+ 2026-11。
      final read = await commands.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(2));
      final aSaved = budgets
          .map((dynamic b) => b as Map<String, dynamic>)
          .firstWhere((Map<String, dynamic> b) => b['periodType'] == 'custom');
      expect(aSaved['amountCents'], 600000);
    });

    test('自定义周期跨度上限 24 个月：超限拒绝不落库；恰 24 个月可设', () async {
      final commands = _commands(FakeRawStore());
      // 极端键（底层日期允许 1000–9999 年）：不设上限会展开约 10.8 万个月
      // 拖垮读侧——命令层必须拒绝且不落库。
      final extreme = await commands.setBudget(
        monthKey: '',
        amountCents: 100000,
        periodType: 'custom',
        periodStart: '1000-01-01',
        periodEnd: '9999-12-31',
      );
      expect(extreme.ok, isFalse);
      expect(extreme.reason, errBudgetPeriodTooLong);
      // 25 个月（比上限多 1 个月）也拒。
      final justOver = await commands.setBudget(
        monthKey: '',
        amountCents: 100000,
        periodType: 'custom',
        periodStart: '2024-12-01',
        periodEnd: '2026-12-31',
      );
      expect(justOver.ok, isFalse);
      expect(justOver.reason, errBudgetPeriodTooLong);
      final readAfterReject = await commands.read();
      expect(
        (readAfterReject.data! as Map<String, dynamic>)['budgets'],
        isEmpty,
        reason: '超限周期不落库',
      );
      // 恰 24 个月（含端点）→ 可设。
      final within = await commands.setBudget(
        monthKey: '',
        amountCents: 100000,
        periodType: 'custom',
        periodStart: '2025-01-01',
        periodEnd: '2026-12-31',
      );
      expect(within.ok, isTrue, reason: '恰 24 个月在上限内，可设');
      final read = await commands.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(1));
      expect(
        (budgets.single as Map<String, dynamic>)['monthKey'],
        '2025-01-01..2026-12-31',
      );
    });
  });

  group('B1 待确认账单生成', () {
    test('扣款日已到 → 生成一条；重复生成 → 仍是一条', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      final first = await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      expect(first.ok, isTrue);
      expect((first.data! as Map<String, dynamic>)['generated'], 1);
      final second = await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      expect(
        (second.data! as Map<String, dynamic>)['generated'],
        0,
        reason: '重复生成 → 新建 0 条（每月只一条）',
      );
      final read = await commands.read();
      final bills = (read.data! as Map<String, dynamic>)['bills'] as List;
      expect(bills, hasLength(1));
      final bill = bills.single as Map<String, dynamic>;
      expect(bill['dueDateKey'], '2026-12-05');
      expect(bill['status'], 'pending');
      expect(bill['id'], 'bill_${bill['subscriptionId'] as String}_2026-12');
    });

    test('扣款日未到 → 不提前生成', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 20,
        startMonthKey: '2026-12',
      );
      final outcome = await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      expect((outcome.data! as Map<String, dynamic>)['generated'], 0);
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['bills'], isEmpty);
    });

    test('季度订阅：非扣款月不生成；扣款月生成', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '季度会员',
        amountCents: 9000,
        period: 'quarterly',
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      final jan = await commands.ensureBillsForMonth(
        monthKey: '2027-01',
        todayIso: '2027-01-09',
      );
      expect((jan.data! as Map<String, dynamic>)['generated'], 0);
      final mar = await commands.ensureBillsForMonth(
        monthKey: '2027-03',
        todayIso: '2027-03-09',
      );
      expect((mar.data! as Map<String, dynamic>)['generated'], 1);
    });

    test('暂停的订阅不生成新账单', () async {
      final commands = _commands(FakeRawStore());
      final added = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      final id =
          ((added.data! as Map<String, dynamic>)['subscription']
                  as Map<String, dynamic>)['id']
              as String;
      await commands.setSubscriptionActive(id, active: false);
      final outcome = await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      expect((outcome.data! as Map<String, dynamic>)['generated'], 0);
    });
  });

  group('B2 确认 / 忽略幂等', () {
    test('确认 → 已确认 + 记账目 id；重复确认 → 幂等成功', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      final read = await commands.read();
      final billId =
          (((read.data! as Map<String, dynamic>)['bills'] as List).single
                  as Map<String, dynamic>)['id']
              as String;
      final first = await commands.confirmBill(billId, ledgerEntryId: 'led_1');
      expect(first.ok, isTrue);
      expect(
        (first.data! as Map<String, dynamic>)['alreadyConfirmed'],
        isFalse,
      );
      final second = await commands.confirmBill(billId, ledgerEntryId: 'led_1');
      expect(second.ok, isTrue);
      expect(
        (second.data! as Map<String, dynamic>)['alreadyConfirmed'],
        isTrue,
      );
    });

    test('忽略后确认 → 失败（用户已明确说这笔不记）', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      final read = await commands.read();
      final billId =
          (((read.data! as Map<String, dynamic>)['bills'] as List).single
                  as Map<String, dynamic>)['id']
              as String;
      await commands.dismissBill(billId);
      final confirm = await commands.confirmBill(billId);
      expect(confirm.ok, isFalse);
    });
  });

  group('D1 删除订阅', () {
    test('删除连带未确认账单；已确认账单保留为历史', () async {
      final commands = _commands(FakeRawStore());
      final added = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: '2026-12',
      );
      final id =
          ((added.data! as Map<String, dynamic>)['subscription']
                  as Map<String, dynamic>)['id']
              as String;
      await commands.ensureBillsForMonth(
        monthKey: '2026-12',
        todayIso: '2026-12-09',
      );
      final read = await commands.read();
      final billId =
          (((read.data! as Map<String, dynamic>)['bills'] as List).single
                  as Map<String, dynamic>)['id']
              as String;
      await commands.confirmBill(billId, ledgerEntryId: 'led_1');
      final deleted = await commands.deleteSubscription(id);
      expect(deleted.ok, isTrue);
      final after = await commands.read();
      final data = after.data! as Map<String, dynamic>;
      expect(data['subscriptions'], isEmpty);
      // 已确认账单保留。
      expect((data['bills'] as List), hasLength(1));
      expect(
        ((data['bills'] as List).single as Map<String, dynamic>)['status'],
        'confirmed',
      );
    });
  });

  group('E1 导出信封形状', () {
    test('exportEnvelope：version 1 + 三数组', () {
      final envelope = LedgerBudgetStore.exportEnvelope(
        const <MonthlyBudget>[
          MonthlyBudget(monthKey: '2026-12', amountCents: 500000),
        ],
        const <Subscription>[],
        const <PendingBill>[],
        updatedAt: 123,
      );
      expect(envelope['version'], 1);
      expect(envelope['updatedAt'], 123);
      expect((envelope['budgets'] as List), hasLength(1));
    });

    test('clear：整键清空', () async {
      final raw = FakeRawStore();
      final store = LedgerBudgetStore(rawStore: raw);
      final commands = LedgerBudgetCommands(store);
      await commands.setBudget(monthKey: '2026-12', amountCents: 500000);
      expect(await store.clear(), isTrue);
      final r = await store.loadState();
      expect(r.state, 'empty');
    });
  });
}
