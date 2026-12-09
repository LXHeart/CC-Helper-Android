// ============================================================================
// test/data_center/ledger_budget_card_test.dart —— P1-3 数据中心预算卡片
// ----------------------------------------------------------------------------
// · 预算行：已设预算显示「预算 / 已支出 / 已用 X%」（中性事实，无评价词）；
//   未设预算如实显示「未设置预算」；
// · 待确认账单行 + 「确认入账」：点确认后账单消失、账目多一笔；
// · 「设置预算」弹层：输金额保存后预算行更新。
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
}
