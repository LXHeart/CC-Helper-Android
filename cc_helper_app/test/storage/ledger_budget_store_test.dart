// ============================================================================
// test/storage/ledger_budget_store_test.dart —— P1-3 存储层 + 命令层
// ----------------------------------------------------------------------------
// 覆盖：
//   S1  LedgerBudgetStore 五态（empty / ok / corrupted / badVersion /
//       ioError）+ 条目级损坏（预算重复周期键 / 预算区间重叠 / 订阅分类集外 /
//       账单状态集外 / (subscriptionId, monthKey) 重复 = 损坏）；
//   C1  命令层校验（订阅名 / 金额 / 分类 / 周期 / 首次扣款月 / 扣款日同因失败）；
//   Q1  预算周期（自然月 / 自定义起止：周期键、序列化保真、旧格式兼容、
//       同周期键覆盖、区间重叠拒绝、覆盖先于重叠）；
//   B1  待确认账单生成（扣款日已到才生成、每月只一条、首次扣款月锚点
//       <季度 2/5/8/11 月>、暂停不生成）；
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

/// 读出预算列表（命令层读快照的 `budgets` 数组）。
Future<List<Map<String, dynamic>>> _budgetsOf(
  LedgerBudgetCommands commands,
) async {
  final read = await commands.read();
  return ((read.data! as Map<String, dynamic>)['budgets'] as List)
      .map((dynamic raw) => raw as Map<String, dynamic>)
      .toList();
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = _fixedNow;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  test('旧版同月撞号可读，修复后冷启与导出保留历史账目引用', () async {
    final raw = FakeRawStore();
    const id = 'bill_sub_1_2026-12';
    final original = jsonEncode(
      _envelope(
        subscriptions: [_subscription('sub_1')],
        bills: [
          _bill(id, status: 'confirmed')..['ledgerEntryId'] = 'led_original',
          _bill(id, dueDateKey: '2026-12-08', status: 'deferred'),
        ],
      ),
    );
    raw.seed(_key, original);
    final store = LedgerBudgetStore(rawStore: raw);
    final before = await store.loadState();
    expect(before.bills.map((b) => b.id).toSet(), hasLength(2));
    expect(raw.disk[_key], original);
    final write = await store.mutate(
      (budgets, subscriptions, bills) =>
          (budgets: budgets, subscriptions: subscriptions, bills: bills),
    );
    expect(write['ok'], isTrue);
    final cold = await LedgerBudgetStore(rawStore: raw).loadState();
    expect(cold.recoveryOriginal, original);
    final backup = LedgerBudgetStore.exportEnvelope(
      cold.budgets,
      cold.subscriptions,
      cold.bills,
      updatedAt: 1,
    );
    expect(backup.containsKey('recoveryOriginal'), isFalse);
    final restored = await LedgerBudgetStore(
      rawStore: FakeRawStore()..seed(_key, jsonEncode(backup)),
    ).loadState();
    expect(restored.bills.first.ledgerEntryId, 'led_original');
    expect(restored.bills.first.isConfirmed, isTrue);
    expect(restored.bills.last.isDeferred, isTrue);
    expect(restored.bills.last.dueDateKey, '2026-12-08');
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

    test('损坏：两条预算日期区间重叠（手改 / 旧数据）→ 不任选一条生效', () async {
      Map<String, dynamic> custom(String start, String end, int cents) =>
          <String, dynamic>{
            'monthKey': '$start..$end',
            'amountCents': cents,
            'periodType': 'custom',
            'periodStart': start,
            'periodEnd': end,
          };
      // 自定义周期 2026-11-20..2026-12-20 与自然月 2026-12 区间重叠：
      // 写侧不会落出这种数据，读到就按损坏处理（不挑一条当生效预算）。
      final overlap = FakeRawStore();
      overlap.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              custom('2026-11-20', '2026-12-20', 500000),
              <String, dynamic>{'monthKey': '2026-12', 'amountCents': 100000},
            ],
          ),
        ),
      );
      final overlapped = await LedgerBudgetStore(rawStore: overlap).loadState();
      expect(overlapped.state, 'corrupted');
      expect(overlapped.budgets, isEmpty, reason: '不替用户挑一条预算');
      // 不重叠的多条预算仍然正常读（只有区间重叠才算损坏）。
      final disjoint = FakeRawStore();
      disjoint.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              custom('2026-11-20', '2026-12-20', 500000),
              <String, dynamic>{'monthKey': '2027-01', 'amountCents': 100000},
            ],
          ),
        ),
      );
      final disjointRead = await LedgerBudgetStore(rawStore: disjoint)
          .loadState();
      expect(disjointRead.state, 'ok');
      expect(disjointRead.budgets, hasLength(2));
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
          startMonthKey: '2026-12',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '名' * 31,
          amountCents: 100,
          startMonthKey: '2026-12',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '工资',
          amountCents: 100,
          categoryId: 'salary',
          startMonthKey: '2026-12',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          period: 'daily',
          startMonthKey: '2026-12',
          dayOfMonth: 5,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          startMonthKey: '2026-12',
          dayOfMonth: 0,
        ),
        () => commands.addSubscription(
          name: '会员',
          amountCents: 100,
          startMonthKey: '2026-12',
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

    test('登记订阅：首次扣款月按用户指定落库（不是登记月）', () async {
      final commands = _commands(FakeRawStore());
      final added = await commands.addSubscription(
        name: '季度会员',
        amountCents: 9000,
        period: 'quarterly',
        startMonthKey: '2026-02',
        dayOfMonth: 5,
      );
      expect(added.ok, isTrue);
      final created =
          (added.data! as Map<String, dynamic>)['subscription']
              as Map<String, dynamic>;
      expect(created['startMonthKey'], '2026-02');
      final read = await commands.read();
      final stored =
          ((read.data! as Map<String, dynamic>)['subscriptions'] as List).single
              as Map<String, dynamic>;
      expect(stored['startMonthKey'], '2026-02');
    });

    test('登记订阅：首次扣款月非法 / 空串 → 稳定原因码，不落库', () async {
      final commands = _commands(FakeRawStore());
      for (final bad in <String>['2026-13', '2026-1', '']) {
        final outcome = await commands.addSubscription(
          name: '会员',
          amountCents: 100,
          startMonthKey: bad,
          dayOfMonth: 5,
        );
        expect(outcome.ok, isFalse, reason: '「$bad」应被拒绝');
        expect(outcome.reason, errSubscriptionStartMonthInvalid);
      }
      final read = await commands.read();
      expect((read.data! as Map<String, dynamic>)['subscriptions'], isEmpty);
    });

    test('登记订阅：返回「同名同额同周期同扣款日、锚不同」的既有条目供如实披露', () async {
      final commands = _commands(FakeRawStore());
      final first = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        startMonthKey: '2026-12',
        dayOfMonth: 5,
      );
      expect(first.ok, isTrue);
      expect(
        (first.data! as Map<String, dynamic>)['otherStartMonthKeys'],
        isEmpty,
      );
      final second = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        startMonthKey: '2027-02',
        dayOfMonth: 5,
      );
      expect(second.ok, isTrue);
      expect(
        (second.data! as Map<String, dynamic>)['otherStartMonthKeys'],
        <String>['2026-12'],
        reason: '只改锚 = 旧锚那条仍在，要如实回传给调用方披露',
      );
      // 金额 / 扣款日不同就不算同款条目（不误报）。
      final different = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2600,
        startMonthKey: '2027-03',
        dayOfMonth: 6,
      );
      expect(different.ok, isTrue);
      expect(
        (different.data! as Map<String, dynamic>)['otherStartMonthKeys'],
        isEmpty,
      );
    });
  });

  group('Q1 预算周期（自然月 / 自定义起止）', () {
    test('自定义周期预算：周期键 = 起..止，落库保真、读侧收回不判损坏', () async {
      final raw = FakeRawStore();
      final commands = _commands(raw);
      final outcome = await commands.setBudget(
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      expect(outcome.ok, isTrue);
      final saved =
          (outcome.data! as Map<String, dynamic>)['budget']
              as Map<String, dynamic>;
      expect(saved['monthKey'], '2026-11-20..2026-12-20');
      expect(saved['periodType'], 'custom');
      expect(saved['periodStart'], '2026-11-20');
      expect(saved['periodEnd'], '2026-12-20');
      final state = await LedgerBudgetStore(rawStore: raw).loadState();
      expect(state.state, 'ok', reason: '自定义周期键不得被判损坏');
      final budget = state.budgets.single;
      expect(budget.monthKey, '2026-11-20..2026-12-20');
      expect(budget.amountCents, 500000);
      expect(budget.periodType, 'custom');
      expect(budget.periodStart, '2026-11-20');
      expect(budget.periodEnd, '2026-12-20');
    });

    test('MonthlyBudget 序列化 roundtrip 保真（自定义周期含起止）', () {
      const model = MonthlyBudget(
        monthKey: '2026-11-20..2026-12-20',
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      final back = MonthlyBudget.fromMap(model.toMap());
      expect(back.monthKey, model.monthKey);
      expect(back.amountCents, model.amountCents);
      expect(back.periodType, 'custom');
      expect(back.periodStart, '2026-11-20');
      expect(back.periodEnd, '2026-12-20');
      expect(back.toMap(), model.toMap());
    });

    test('旧格式（无周期字段）读回默认自然月（向后兼容，信封版本仍是 1）', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              <String, dynamic>{'monthKey': '2026-12', 'amountCents': 100},
            ],
          ),
        ),
      );
      final state = await LedgerBudgetStore(rawStore: raw).loadState();
      expect(state.state, 'ok');
      expect(state.envelope?['version'], 1);
      final budget = state.budgets.single;
      expect(budget.monthKey, '2026-12');
      expect(budget.periodType, 'month');
      expect(budget.periodStart, '');
      expect(budget.periodEnd, '');
    });

    test('预算条目级损坏：周期类型集外 / 键与起止不一致 / 起止非法 → 损坏', () async {
      final cases = <Map<String, dynamic>>[
        // 周期类型集外（不猜成自然月）。
        <String, dynamic>{
          'monthKey': '2026-12',
          'amountCents': 100,
          'periodType': 'weekly',
        },
        // 自定义周期但键与起止对不上（不猜以哪个为准）。
        <String, dynamic>{
          'monthKey': '2026-12',
          'amountCents': 100,
          'periodType': 'custom',
          'periodStart': '2026-11-20',
          'periodEnd': '2026-12-20',
        },
        // 起晚于止。
        <String, dynamic>{
          'monthKey': '2026-12-20..2026-11-20',
          'amountCents': 100,
          'periodType': 'custom',
          'periodStart': '2026-12-20',
          'periodEnd': '2026-11-20',
        },
        // 缺起止。
        <String, dynamic>{
          'monthKey': '2026-11-20..2026-12-20',
          'amountCents': 100,
          'periodType': 'custom',
        },
      ];
      for (final budget in cases) {
        final raw = FakeRawStore();
        raw.seed(_key, jsonEncode(_envelope(budgets: <dynamic>[budget])));
        final state = await LedgerBudgetStore(rawStore: raw).loadState();
        expect(state.state, 'corrupted', reason: '坏预算必须报损坏：$budget');
      }
      // 同周期键（自定义）重复 = 损坏（唯一性校验按周期键）。
      final duplicate = FakeRawStore();
      duplicate.seed(
        _key,
        jsonEncode(
          _envelope(
            budgets: <dynamic>[
              <String, dynamic>{
                'monthKey': '2026-11-20..2026-12-20',
                'amountCents': 100,
                'periodType': 'custom',
                'periodStart': '2026-11-20',
                'periodEnd': '2026-12-20',
              },
              <String, dynamic>{
                'monthKey': '2026-11-20..2026-12-20',
                'amountCents': 200,
                'periodType': 'custom',
                'periodStart': '2026-11-20',
                'periodEnd': '2026-12-20',
              },
            ],
          ),
        ),
      );
      final duplicated = await LedgerBudgetStore(rawStore: duplicate)
          .loadState();
      expect(duplicated.state, 'corrupted');
    });

    test('同周期键重复设置 = 覆盖不新增（自定义周期同键异额也只留一条）', () async {
      final commands = _commands(FakeRawStore());
      await commands.setBudget(
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      await commands.setBudget(
        amountCents: 600000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      final budgets = await _budgetsOf(commands);
      expect(budgets, hasLength(1));
      expect(budgets.single['monthKey'], '2026-11-20..2026-12-20');
      expect(budgets.single['amountCents'], 600000);
    });

    test('覆盖先于重叠判定：同周期换金额成功，其余区间重叠才拒绝且不落库', () async {
      final commands = _commands(FakeRawStore());
      final first = await commands.setBudget(
        amountCents: 500000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      expect(first.ok, isTrue);
      // ① 同周期键改金额 = 覆盖（不得因「与自己做区间重叠」被拒）。
      final overwrite = await commands.setBudget(
        amountCents: 600000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      expect(overwrite.ok, isTrue);
      expect((await _budgetsOf(commands)).single['amountCents'], 600000);
      // ② 与它重叠的自然月 → 拒绝（同一时刻至多一条预算生效）。
      final overlap = await commands.setBudget(
        monthKey: '2026-12',
        amountCents: 100000,
      );
      expect(overlap.ok, isFalse);
      expect(overlap.reason, errBudgetPeriodOverlap);
      final budgets = await _budgetsOf(commands);
      expect(budgets, hasLength(1), reason: '被拒的预算不得落库');
      expect(budgets.single['monthKey'], '2026-11-20..2026-12-20');
      // ③ 不重叠的周期可以并存。
      final disjoint = await commands.setBudget(
        amountCents: 200000,
        periodType: 'custom',
        periodStart: '2027-01-01',
        periodEnd: '2027-01-31',
      );
      expect(disjoint.ok, isTrue);
      expect(await _budgetsOf(commands), hasLength(2));
    });

    test('先有自然月预算时，与之重叠的自定义周期 → 拒绝且不落库', () async {
      final commands = _commands(FakeRawStore());
      await commands.setBudget(monthKey: '2026-12', amountCents: 500000);
      final overlap = await commands.setBudget(
        amountCents: 100000,
        periodType: 'custom',
        periodStart: '2026-11-20',
        periodEnd: '2026-12-20',
      );
      expect(overlap.ok, isFalse);
      expect(overlap.reason, errBudgetPeriodOverlap);
      // 重叠报错文案要告诉用户出路（按原周期重设 = 覆盖 / 整键清空后重设），
      // 不能只说「重叠了」把人逼到整键清空却不知道能这么走。
      final overlapText = ledgerBudgetReasonText(overlap.reason);
      expect(overlapText, contains('覆盖'));
      expect(overlapText, contains('清空预算与订阅'));
      // 清空的真实后果说全：订阅登记 + 待确认账单（对齐设置页「清空预算与订阅」文案）。
      expect(overlapText, contains('待确认账单'));
      final budgets = await _budgetsOf(commands);
      expect(budgets, hasLength(1));
      expect(budgets.single['monthKey'], '2026-12');
      expect(budgets.single['amountCents'], 500000);
    });

    test('自定义周期校验：缺起止 / 假日期 / 起晚于止 / 集外周期类型 → 稳定原因码', () async {
      final commands = _commands(FakeRawStore());
      final cases = <Future<CommandOutcome> Function()>[
        () => commands.setBudget(
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2026-11-20',
        ),
        () => commands.setBudget(
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2026-02-30',
          periodEnd: '2026-03-01',
        ),
        () => commands.setBudget(
          amountCents: 100,
          periodType: 'custom',
          periodStart: '2026-12-20',
          periodEnd: '2026-11-20',
        ),
        () => commands.setBudget(
          monthKey: '2026-12',
          amountCents: 100,
          periodType: 'weekly',
        ),
      ];
      final reasons = <String>[
        errBudgetPeriodInvalid,
        errBudgetPeriodInvalid,
        errBudgetPeriodInvalid,
        errBudgetPeriodTypeInvalid,
      ];
      for (var i = 0; i < cases.length; i++) {
        final outcome = await cases[i]();
        expect(outcome.ok, isFalse, reason: '第 $i 个用例应失败');
        expect(outcome.reason, reasons[i]);
      }
      expect(await _budgetsOf(commands), isEmpty);
    });
  });

  group('B1 待确认账单生成', () {
    test('扣款日已到 → 生成一条；重复生成 → 仍是一条', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        startMonthKey: '2026-12',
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
        startMonthKey: '2026-12',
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
        startMonthKey: '2026-12',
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

    test('首次扣款月为 2 月的季度订阅：2/5/8/11 月各生成一条，其余月不生成', () async {
      final commands = _commands(FakeRawStore());
      await commands.addSubscription(
        name: '季度会员',
        amountCents: 9000,
        period: 'quarterly',
        startMonthKey: '2026-02',
        dayOfMonth: 5,
      );
      const expected = <String, int>{
        '2026-01': 0,
        '2026-02': 1,
        '2026-03': 0,
        '2026-05': 1,
        '2026-08': 1,
        '2026-11': 1,
      };
      for (final entry in expected.entries) {
        final month = entry.key;
        final outcome = await commands.ensureBillsForMonth(
          monthKey: month,
          todayIso: '$month-09',
        );
        expect(
          (outcome.data! as Map<String, dynamic>)['generated'],
          entry.value,
          reason: '$month 的生成条数不对',
        );
      }
      final read = await commands.read();
      final bills = (read.data! as Map<String, dynamic>)['bills'] as List;
      expect(bills, hasLength(4));
      expect(
        bills
            .map((dynamic raw) => (raw as Map<String, dynamic>)['monthKey'])
            .toSet(),
        <String>{'2026-02', '2026-05', '2026-08', '2026-11'},
      );
    });

    test('暂停的订阅不生成新账单', () async {
      final commands = _commands(FakeRawStore());
      final added = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        startMonthKey: '2026-12',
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
        startMonthKey: '2026-12',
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
        startMonthKey: '2026-12',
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
        startMonthKey: '2026-12',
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
