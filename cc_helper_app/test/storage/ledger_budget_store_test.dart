// ============================================================================
// test/storage/ledger_budget_store_test.dart —— P1-3 存储层 + 命令层
// ----------------------------------------------------------------------------
// 覆盖：
//   S1  LedgerBudgetStore 五态（empty / ok / corrupted / badVersion /
//       ioError）+ 条目级损坏（预算重复月 / 订阅分类集外 / 账单状态集外 /
//       (subscriptionId, monthKey) 重复 = 损坏）；
//   C1  命令层校验（订阅名 / 金额 / 分类 / 周期 / 扣款日同因失败）；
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

    test('登记订阅：空名 / 超长名 / 收入类分类 / 集外周期 / 越界扣款日 → 失败', () async {
      final commands = _commands(FakeRawStore());
      final cases = <Future<CommandOutcome> Function()>[
        () => commands.addSubscription(
          name: ' ',
          amountCents: 100,
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '名' * 31,
          amountCents: 100,
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '工资',
          amountCents: 100,
          categoryId: 'salary',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          period: 'weekly',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 0,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          dayOfMonth: 32,
        ),
      ];
      final reasons = <String>[
        errSubscriptionNameEmpty,
        errSubscriptionNameTooLong,
        errSubscriptionCategoryInvalid,
        errSubscriptionPeriodInvalid,
        errSubscriptionDayInvalid,
        errSubscriptionDayInvalid,
      ];
      for (var i = 0; i < cases.length; i++) {
        final outcome = await cases[i]();
        expect(outcome.ok, isFalse, reason: '第 $i 个用例应失败');
        expect(outcome.reason, reasons[i]);
      }
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['subscriptions'], isEmpty);
    });
  });

  group('B1 待确认账单生成', () {
    test('扣款日已到 → 生成一条；重复生成 → 仍是一条', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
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
