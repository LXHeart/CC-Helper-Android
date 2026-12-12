// ============================================================================
// test/data_center/ledger_budget_card_test.dart —— P1-3 数据中心预算卡片
// ----------------------------------------------------------------------------
// · 预算行：已设预算显示「预算 / 已支出 / 已用 X%」（中性事实，无评价词）；
//   未设预算如实显示「未设置预算」；
// · 待确认账单行 + 「确认入账」：点确认后账单消失、账目多一笔；
// · 「设置预算」弹层：输金额保存后预算行更新；
//   Q1：弹层有自然月 / 自定义周期选项、选自定义起止必填（拦截不落库）、
//   预算行对自定义周期如实显示周期起止（provider 区间读侧生效）。
//
// 泵卡片用内存后端会话（与 data_center_test 同型）；固定时钟 2026-12-09。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/ledger_budget_card.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 主信封（字段照搬 C-1）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> ledger = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 记账闭环信封。
Map<String, dynamic> _budgetEnvelope({
  List<dynamic> budgets = const <dynamic>[],
  List<dynamic> subscriptions = const <dynamic>[],
  List<dynamic> bills = const <dynamic>[],
}) => <String, dynamic>{
  'version': 1,
  'budgets': budgets,
  'subscriptions': subscriptions,
  'bills': bills,
  'updatedAt': 0,
};

/// 造一条账目（L1 信封字段）。
Map<String, dynamic> _ledgerEntry({
  required String id,
  required int amountFen,
  required String date,
}) => <String, dynamic>{
  'id': id,
  'type': 'out',
  'amountFen': amountFen,
  'categoryId': 'food',
  'date': date,
  'note': '',
  'source': 'manual',
  'edited': false,
  'createdAt': 1,
};

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 9, 9);
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  Future<StorageSession> buildSession(FakeRawStore store) async {
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();
    return session;
  }

  Future<void> pumpCard(WidgetTester tester, StorageSession session) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: LedgerBudgetCard()),
          ),
        ),
      ),
    );
    await _settle(tester);
  }

  testWidgets('预算行：已设预算显示预算 / 已支出 / 已用 60.0%（无评价词）', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          ledger: <Map<String, dynamic>>[
            _ledgerEntry(id: 'led_1', amountFen: 300000, date: '2026-12-01'),
          ],
        ),
      ),
    );
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: <dynamic>[
            <String, dynamic>{'monthKey': '2026-12', 'amountCents': 500000},
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    expect(find.byKey(const Key('ledger-budget-line')), findsOneWidget);
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('¥5,000.00'));
    expect(line, contains('¥3,000.00'));
    expect(line, contains('已用 60.0%'));
    for (final word in <String>['超支', '花太多', '建议', '省']) {
      expect(line, isNot(contains(word)));
    }
  });

  testWidgets('未设预算：如实显示「未设置预算」', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('未设置预算'));
  });

  testWidgets('待确认账单：点「确认入账」后账单消失、账目多一笔', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          subscriptions: <dynamic>[
            <String, dynamic>{
              'id': 'sub_1',
              'name': '视频会员',
              'amountCents': 2500,
              'categoryId': 'entertainment',
              'period': 'monthly',
              'dayOfMonth': 5,
              'startMonthKey': '2026-12',
              'active': true,
              'createdAt': 100,
            },
          ],
          bills: <dynamic>[
            <String, dynamic>{
              'id': 'bill_sub_1_2026-12',
              'subscriptionId': 'sub_1',
              'monthKey': '2026-12',
              'dueDateKey': '2026-12-05',
              'amountCents': 2500,
              'status': 'pending',
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    final session = await buildSession(store);
    await pumpCard(tester, session);
    expect(find.text('视频会员'), findsWidgets);
    expect(
      find.byKey(const Key('ledger-bill-confirm-bill_sub_1_2026-12')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const Key('ledger-bill-confirm-bill_sub_1_2026-12')),
    );
    await _settle(tester);
    expect(
      find.byKey(const Key('ledger-bill-confirm-bill_sub_1_2026-12')),
      findsNothing,
    );
    final entries = await PersistedLedgerRepository(session: session)
        .list(monthKey: '2026-12');
    expect(entries, hasLength(1));
    expect(entries.single.note, '订阅：视频会员');
    expect(entries.single.amountCents, 2500);
  });

  testWidgets('「设置预算」弹层：输金额保存后预算行更新', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '5000',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('¥5,000.00'));
  });

  testWidgets('「登记订阅」弹层：有首次扣款月输入，提交后传给 addSubscription（Q5 改锚）', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await buildSession(store);
    await pumpCard(tester, session);
    await tester.tap(find.byKey(const Key('ledger-subscription-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-name')),
      '季度会员',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-amount')),
      '90',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-day')),
      '10',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-start-month')),
      '2027-02',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    // 保存成功 → 弹层关闭。
    expect(find.byKey(const Key('ledger-subscription-save')), findsNothing);
    final queue = SerialWriteQueue();
    final r = await LedgerBudgetStore(
      rawStore: store,
      queue: queue,
    ).loadState();
    expect(r.state, 'ok');
    expect(r.subscriptions, hasLength(1));
    expect(
      r.subscriptions.single.startMonthKey,
      '2027-02',
      reason: '弹层输入的首次扣款月应原样传给命令层，而不是登记当月 2026-12',
    );
  });

  testWidgets('「登记订阅」弹层：缺首次扣款月提交 → 必填校验拦截、不落库、弹层不关', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-subscription-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-name')),
      '视频会员',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-amount')),
      '25',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-day')),
      '5',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    // 与工具层同口径的必填校验拦截：弹层不关、错误就地显示、不落库。
    expect(find.byKey(const Key('ledger-subscription-save')), findsOneWidget);
    expect(
      find.text('首次扣款月要写成 YYYY-MM 这样的真实月份。'),
      findsOneWidget,
    );
    final queue = SerialWriteQueue();
    final r = await LedgerBudgetStore(
      rawStore: store,
      queue: queue,
    ).loadState();
    expect(r.subscriptions, isEmpty);
  });

  testWidgets('Q1：自定义周期预算 → 预算行如实显示周期起止（provider 区间读侧）', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(_mainEnvelope()),
    );
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: <dynamic>[
            <String, dynamic>{
              'monthKey': '2026-11-25..2026-12-24',
              'amountCents': 500000,
              'periodType': 'custom',
              'periodStart': '2026-11-25',
              'periodEnd': '2026-12-24',
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(
      line,
      contains('周期预算 2026-11-25..2026-12-24'),
      reason: '自定义周期的预算行要如实显示周期起止，不伪装成自然月',
    );
    expect(line, contains('已用 0.0%'));
    for (final word in <String>['超支', '花太多', '建议', '省']) {
      expect(line, isNot(contains(word)));
    }
  });

  testWidgets('Q1 读侧兜底：上限外历史超长周期键 → 已用按当月降级聚合，不展开万级逐月', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          ledger: <Map<String, dynamic>>[
            _ledgerEntry(id: 'led_1', amountFen: 300000, date: '2026-12-01'),
          ],
        ),
      ),
    );
    // 历史脏数据形态：底层日期允许 1000–9999 年，键格式合法会被 store
    // 收回；provider 不得逐月展开 10.8 万个月，降级为按查询月聚合。
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: <dynamic>[
            <String, dynamic>{
              'monthKey': '1000-01-01..9999-12-31',
              'amountCents': 500000,
              'periodType': 'custom',
              'periodStart': '1000-01-01',
              'periodEnd': '9999-12-31',
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(
      line,
      contains('周期预算 1000-01-01..9999-12-31'),
      reason: '周期起止仍如实显示（数据不丢）',
    );
    expect(
      line,
      contains('已用 60.0%'),
      reason: '降级 = 按查询月聚合：当月一笔 3000 / 预算 5000 = 60.0%，'
          '不是万级逐月展开拖垮刷新',
    );
  });

  testWidgets('Q1：「设置预算」弹层有自然月 / 自定义周期选项；选自定义后起止输入出现', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    expect(
      find.byKey(const Key('ledger-budget-period-type')),
      findsOneWidget,
      reason: '弹层要有「自然月 / 自定义周期」选择',
    );
    // 缺省自然月：起止输入不出现。
    expect(
      find.byKey(const Key('ledger-budget-period-start')),
      findsNothing,
    );
    // 选「自定义周期」→ 起止输入出现。
    await tester.tap(find.byKey(const Key('ledger-budget-period-type')));
    await _settle(tester);
    await tester.tap(find.text('自定义周期').last);
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-period-start')), findsOneWidget);
    expect(find.byKey(const Key('ledger-budget-period-end')), findsOneWidget);
  });

  testWidgets('Q1：选自定义但起止缺 / 倒置提交 → 拦截不落库、弹层不关', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '5000',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-period-type')));
    await _settle(tester);
    await tester.tap(find.text('自定义周期').last);
    await _settle(tester);
    // 起止全空 → 拦截。
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    expect(
      find.text('自定义周期要写成 YYYY-MM-DD 的起止日，且开始不晚于结束。'),
      findsOneWidget,
    );
    // 起止倒置 → 同样拦截。
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-start')),
      '2026-12-25',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-end')),
      '2026-11-25',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    // 不落库。
    final queue = SerialWriteQueue();
    final r = await LedgerBudgetStore(
      rawStore: store,
      queue: queue,
    ).loadState();
    expect(r.budgets, isEmpty);
  });

  testWidgets('Q1：弹层选自定义填起止保存 → 落库为自定义周期并显示周期起止', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '5000',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-period-type')));
    await _settle(tester);
    await tester.tap(find.text('自定义周期').last);
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-start')),
      '2026-11-25',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-end')),
      '2026-12-24',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    // 保存成功 → 弹层关闭。
    expect(find.byKey(const Key('ledger-budget-save')), findsNothing);
    final queue = SerialWriteQueue();
    final r = await LedgerBudgetStore(
      rawStore: store,
      queue: queue,
    ).loadState();
    expect(r.state, 'ok');
    expect(r.budgets, hasLength(1));
    expect(r.budgets.single.monthKey, '2026-11-25..2026-12-24');
    expect(r.budgets.single.periodType, 'custom');
    // 预算行（provider 重算后）显示周期起止。
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('周期预算 2026-11-25..2026-12-24'));
  });
}
