// ============================================================================
// test/data_center/ledger_budget_card_test.dart —— P1-3 数据中心预算卡片
// ----------------------------------------------------------------------------
// · 预算行：已设预算显示「预算 / 已支出 / 已用 X%」（中性事实，无评价词）；
//   未设预算如实显示「未设置预算」，已支出只算当月（不把别的月份凑进来）；
// · 待确认账单行 + 「确认入账」：点确认后账单消失、账目多一笔；账单行也带
//   首次扣款月（用例故意让订阅锚 2026-11 与账单月 / 当月 2026-12 不同，锚必须
//   取自订阅；「两条只差锚的订阅同月各一张账单」的场景在
//   test/agent/ledger_budget_tools_test.dart 的候选行用例里造并断言）；
// · 订阅行带首次扣款月；删除弹层范围行带「周期 · 扣款日 · 首次扣款」
//   （不可逆的一步要能核对删的是哪一条锚）；启用开关点一下走命令层暂停，
//   卡片按新状态刷新；
//   季度订阅行写「每季度 · 扣款日 N 号 · 首次扣款 YYYY-MM」（不写「每月 N 号」）；
// · 「设置预算」弹层：输金额保存后预算行更新；有自然月 / 自定义周期选择，
//   自定义起止必填（缺失 / 起晚于止就地拦截、不落库）；与已有预算区间重叠
//   就地显示原因（含「待确认账单」后果）且不落库；
// · 自定义周期预算：起止随预算落库，预算行如实显示周期起止，已用 = 区间内
//   支出合计（含端点、不含区间外）；数据里出现两条区间重叠的预算 → 读侧判损坏，
//   卡片如实报读取失败（不挑一条显示）；
// · 「登记订阅」弹层：首次扣款月由用户输入并随订阅落库；缺它 / 格式非法
//   → 必填校验拦截、不落库；另建了一条同名同额同周期同扣款日（仅首次扣款月
//   不同）的订阅 → 弹层照常关闭，但卡片留下与对话工具同一句披露（C11）。
//
// 泵卡片用内存后端会话（与 data_center_test 同型）；固定时钟 2026-12-09。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/ledger_budget_billing.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/ledger_budget_card.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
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
        child: const MaterialApp(home: Scaffold(body: LedgerBudgetCard())),
      ),
    );
    await _settle(tester);
  }

  testWidgets('100 元预算，60 元支出和 30 元收入只占用 60%', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          ledger: [
            _ledgerEntry(id: 'led_1', amountFen: 6000, date: '2026-12-05')
              ..['type'] = 'expense',
            _ledgerEntry(id: 'led_2', amountFen: 3000, date: '2026-12-06')
              ..['type'] = 'income'
              ..['categoryId'] = 'salary',
          ],
        ),
      ),
    );
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: [
            {'monthKey': '2026-12', 'amountCents': 10000},
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data;
    expect(line, contains('¥100.00'));
    expect(line, contains('¥60.00'));
    expect(line, contains('已用 60.0%'));
  });

  Future<StorageSession> membership(
    WidgetTester tester, {
    bool second = false,
  }) async {
    final store = FakeRawStore()
      ..seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await buildSession(store);
    final commands = LedgerBudgetCommands(session.service.ledgerBudgetStore);
    for (final anchor in ['2026-11', if (second) '2026-12']) {
      final result = await commands.addSubscription(
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 5,
        startMonthKey: anchor,
        period: 'monthly',
      );
      expect(result.ok, isTrue);
    }
    await pumpCard(tester, session);
    return session;
  }

  testWidgets('CC-0010 账目已落而账单写入失败，重启可核对、继续确认且不重记', (tester) async {
    final session = await membership(tester);
    final raw = session.service.rawStore as FakeRawStore;
    final bill =
        (await session.service.ledgerBudgetStore.loadState()).bills.single;
    raw.failWriteKeys.add(StorageKeys.ledgerBudget);
    await tester.tap(find.byKey(Key('ledger-bill-confirm-${bill.id}')));
    await _settle(tester);
    expect(find.text(billConfirmationInterrupted), findsOneWidget);
    expect(
      (await session.service.ledgerBudgetStore.loadState())
          .bills
          .single
          .isPending,
      isTrue,
    );
    final entry = (await PersistedLedgerRepository(
      session: session,
    ).list()).single;
    expect(entry.id, subscriptionEntryId(bill.id));

    await tester.pumpWidget(const SizedBox.shrink());
    setDB(null);
    final restarted = await buildSession(FakeRawStore(raw.disk));
    await pumpCard(tester, restarted);
    expect(find.text('支出已入账，账单确认未完成。'), findsOneWidget);
    expect(find.text('稍后处理'), findsNothing);
    await tester.tap(find.text('查看账目'));
    await _settle(tester);
    final detail = find.byType(ModuleDetailPage);
    expect(tester.widget<ModuleDetailPage>(detail).id, entry.id);
    Navigator.pop(tester.element(detail));
    await _settle(tester);
    await tester.tap(find.text('继续确认'));
    await _settle(tester);
    expect(find.text('继续确认'), findsNothing);
    final confirmed =
        (await restarted.service.ledgerBudgetStore.loadState()).bills.single;
    expect(confirmed.isConfirmed, isTrue);
    expect(confirmed.ledgerEntryId, entry.id);
    expect(
      (await PersistedLedgerRepository(session: restarted).list()).single.id,
      entry.id,
    );
  });

  for (final repost in [true, false]) {
    testWidgets('CC-0271 删除关联支出后重开核对、取消再选择补记=$repost', (tester) async {
      final session = await membership(tester);
      await tester.tap(find.text('确认入账'));
      await _settle(tester);
      final original = PersistedLedgerRepository(session: session);
      final entryId = (await original.list()).single.id;
      expect(await original.remove(entryId), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      setDB(null);
      final raw = session.service.rawStore as FakeRawStore;
      final reopened = await buildSession(FakeRawStore(raw.disk));
      final ledger = PersistedLedgerRepository(session: reopened);
      final store = reopened.service.ledgerBudgetStore;
      await pumpCard(tester, reopened);
      expect(find.text('待核对账单（1 笔）'), findsOneWidget);
      final action = find.text(repost ? '重新入账' : '撤销确认');
      await tester.tap(action);
      await _settle(tester);
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(await ledger.list(), isEmpty);
      expect((await store.loadState()).bills.single.isConfirmed, isTrue);
      await tester.tap(action);
      await _settle(tester);
      await tester.tap(find.text(repost ? '确认补记' : '确认忽略本期'));
      await _settle(tester);
      expect(find.text('待核对账单（1 笔）'), findsNothing);
      final bill = (await store.loadState()).bills.single;
      expect(bill.status, repost ? 'confirmed' : 'dismissed');
      expect(bill.ledgerEntryId, repost ? entryId : null);
      expect((await ledger.list()).map((e) => e.id), [if (repost) entryId]);
      expect(find.textContaining(repost ? '已支出 ¥25.00' : '已支出 ¥0.00'), findsOneWidget);
    });
  }

  testWidgets('同名同日同金额的两单分别确认，每张重复点击仍只记一次', (tester) async {
    final session = await membership(tester, second: true);
    final store = session.service.ledgerBudgetStore;
    final bills = (await store.loadState()).bills;
    expect(bills, hasLength(2));
    for (final bill in bills) {
      final button = find.byKey(Key('ledger-bill-confirm-${bill.id}'));
      await tester.tap(button);
      await tester.tap(button);
      await _settle(tester);
    }
    final entries = await PersistedLedgerRepository(session: session).list();
    expect(entries, hasLength(2));
    expect(entries.map((e) => e.amountCents), [2500, 2500]);
    final after = (await store.loadState()).bills;
    expect(after.every((b) => b.isConfirmed), isTrue);
    expect(
      after.map((b) => b.ledgerEntryId),
      unorderedEquals(entries.map((e) => e.id)),
    );
  });

  testWidgets('人工同内容记账后，卡片与对话并发确认同一张账单只新增一条', (tester) async {
    final session = await membership(tester);
    final ledger = PersistedLedgerRepository(session: session);
    final store = session.service.ledgerBudgetStore;
    final bill = (await store.loadState()).bills.single;
    final manual = await ledger.add(
      LedgerRecord(
        id: '',
        amountCents: bill.amountCents,
        direction: LedgerDirection.out,
        categoryId: bill.categoryId,
        categoryName: '其他支出',
        dateKey: bill.dueDateKey,
        note: '订阅：视频会员',
      ),
    );
    await _settle(tester);
    final button = tester.widget<TextButton>(
      find.byKey(Key('ledger-bill-confirm-${bill.id}')),
    );
    button.onPressed!();
    final chat = await confirmSubscriptionBill(
      ledger: ledger,
      commands: LedgerBudgetCommands(store),
      billId: bill.id,
      todayIso: '2026-12-09',
      source: RecordSource.chat,
    );
    await _settle(tester);
    expect(chat.ok, isTrue);
    expect(chat.ledgerEntryId, isNot(manual.id));
    expect(
      (await store.loadState()).bills.single.ledgerEntryId,
      chat.ledgerEntryId,
    );
    expect(
      (await ledger.list()).map((e) => e.id),
      unorderedEquals([manual.id, chat.ledgerEntryId]),
    );
    expect(find.textContaining('¥50.00'), findsOneWidget);
  });

  testWidgets('同月多个自定义预算优先显示包含今天的区间', (tester) async {
    final store = FakeRawStore()
      ..seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: [
            for (final range in [('06', '15'), ('01', '05'), ('16', '31')])
              {
                'monthKey': '2026-12-${range.$1}..2026-12-${range.$2}',
                'amountCents': 10000,
                'periodType': 'custom',
                'periodStart': '2026-12-${range.$1}',
                'periodEnd': '2026-12-${range.$2}',
              },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    expect(find.textContaining('周期 2026-12-06 至 2026-12-15'), findsOneWidget);
  });

  testWidgets('CC-0270 今天不在任何区间时展示本月支出，周期按日期列出，与编辑顺序无关', (tester) async {
    coreNow = () => DateTime(2026, 12, 25);
    for (final reverse in [false, true]) {
      final raw = FakeRawStore()
        ..seed(
          StorageKeys.main,
          jsonEncode(
            _mainEnvelope(
              ledger: [
                _ledgerEntry(id: 'led_a', amountFen: 1000, date: '2026-12-05'),
                _ledgerEntry(id: 'led_b', amountFen: 2000, date: '2026-12-11'),
                _ledgerEntry(id: 'led_c', amountFen: 4000, date: '2026-12-23'),
              ],
            ),
          ),
        );
      final session = await buildSession(raw);
      final commands = LedgerBudgetCommands(session.service.ledgerBudgetStore);
      final ranges = [('01', '10'), ('11', '20')];
      for (final range in [
        ...ranges,
        ...(reverse ? ranges.reversed : ranges),
      ]) {
        final result = await commands.setBudget(
          monthKey: '2026-12',
          periodType: 'custom',
          amountCents: 10000,
          periodStart: '2026-12-${range.$1}',
          periodEnd: '2026-12-${range.$2}',
        );
        expect(result.ok, isTrue);
      }
      await pumpCard(tester, session);
      expect(find.text('今天没有适用预算 · 本月已支出 ¥70.00'), findsOneWidget);
      expect(find.text('预算剩余'), findsNothing);
      await tester.tap(find.text('查看本月预算'));
      await _settle(tester);
      final first = find.textContaining('2026-12-01 至 2026-12-10');
      final second = find.textContaining('2026-12-11 至 2026-12-20');
      expect(
        tester.getTopLeft(first).dy,
        lessThan(tester.getTopLeft(second).dy),
      );
      expect(tester.widget<Text>(first).data, contains('已支出 ¥10.00'));
      expect(tester.widget<Text>(second).data, contains('已支出 ¥20.00'));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('CC-0267 跨午夜保存时先更新预览，再次确认才按新日期保存', (tester) async {
    coreNow = () => DateTime(2026, 12, 31, 23, 59);
    final raw = FakeRawStore()
      ..seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await buildSession(raw);
    final store = session.service.ledgerBudgetStore;
    final commands = LedgerBudgetCommands(store);
    await commands.addSubscription(
      name: '会员',
      amountCents: 2500,
      period: 'monthly',
      startMonthKey: '2026-12',
      dayOfMonth: 20,
    );
    await pumpCard(tester, session);
    final before = await store.loadState();
    final id = before.subscriptions.single.id;
    await tester.tap(find.byKey(Key('ledger-subscription-edit-$id')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-edit-day')),
      '1',
    );
    await _settle(tester);
    expect(find.textContaining('下次扣款 2027-01-01'), findsOneWidget);
    final save = find.byKey(const Key('ledger-subscription-edit-save'));
    tester.view.physicalSize = const Size(360, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _settle(tester);
    coreNow = () => DateTime(2027, 1, 1, 0, 1);
    raw.writeLog.clear();
    await tester.tap(save);
    await _settle(tester);
    expect(raw.writeLog, isNot(contains(StorageKeys.ledgerBudget)));
    expect((await store.loadState()).envelope, before.envelope);
    expect(find.textContaining('请核对后再次保存').hitTestable(), findsOneWidget);
    expect(find.textContaining('2027-01-02 生效'), findsOneWidget);
    expect(find.textContaining('下次扣款 2027-02-01'), findsOneWidget);
    await tester.tap(save);
    await _settle(tester);
    expect(save, findsNothing);
    for (final month in ['2027-01', '2027-02', '2027-02', '2027-01']) {
      final result = await commands.ensureBillsForMonth(
        monthKey: month,
        todayIso: '2027-02-28',
      );
      expect(result.ok, isTrue);
    }
    final after = await store.loadState();
    expect(after.subscriptions.single.effectiveFrom, '2027-01-02');
    expect(after.bills.map((bill) => bill.dueDateKey), [
      '2026-12-20',
      '2027-02-01',
    ]);
  });

  testWidgets('跨年重开后恢复延后账单，按原日期入账', (tester) async {
    final session = await membership(tester);
    await tester.tap(find.text('稍后处理'));
    await _settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    coreNow = () => DateTime(2027, 1, 1, 9);
    await pumpCard(tester, session);
    await tester.tap(find.text('恢复'));
    await _settle(tester);
    await tester.tap(find.text('确认入账'));
    await _settle(tester);
    final entries = await PersistedLedgerRepository(session: session).list();
    expect(entries.single.dateKey, '2026-12-05');
  });

  for (final weekly in [false, true]) {
    testWidgets('CC-0267 ${weekly ? '周转月' : '月订阅改日'}，预览和重扫一致，当月不重复出账', (
      tester,
    ) async {
      final raw = FakeRawStore()
        ..seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
      final session = await buildSession(raw);
      final store = session.service.ledgerBudgetStore;
      final commands = LedgerBudgetCommands(store);
      await commands.addSubscription(
        name: '会员',
        amountCents: 2500,
        period: weekly ? 'weekly' : 'monthly',
        startMonthKey: '2026-12',
        dayOfMonth: 1,
        firstDueDate: weekly ? '2026-12-01' : '',
      );
      await pumpCard(tester, session);
      final before = await store.loadState();
      final id = before.subscriptions.single.id;
      await tester.tap(find.byKey(Key('ledger-subscription-edit-$id')));
      await _settle(tester);
      if (weekly) {
        await tester.tap(
          find.byKey(const Key('ledger-subscription-edit-period')),
        );
        await _settle(tester);
        await tester.tap(find.text('每月').last);
        await _settle(tester);
      }
      await tester.enterText(
        find.byKey(const Key('ledger-subscription-edit-day')),
        '20',
      );
      await _settle(tester);
      expect(find.textContaining('本月已出 2026-12-01'), findsOneWidget);
      if (weekly) {
        expect(
          find.textContaining('本月已出 2026-12-01、2026-12-08'),
          findsOneWidget,
        );
      }
      expect(find.textContaining('跳过 2026-12-20'), findsOneWidget);
      expect(find.textContaining('下次扣款 2027-01-20，将新增'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ledger-subscription-edit-save')));
      await _settle(tester);
      for (final month in ['2026-12', '2027-01', '2027-01', '2026-12']) {
        final scan = await commands.ensureBillsForMonth(
          monthKey: month,
          todayIso: '2027-01-31',
        );
        expect(scan.ok, isTrue);
      }
      final after = await store.loadState();
      expect(after.bills.map((b) => b.dueDateKey), [
        '2026-12-01',
        if (weekly) '2026-12-08',
        '2027-01-20',
      ]);
    });
  }

  testWidgets('已入账月订阅改日，旧账目关联保留且下一期才按新日期出账', (tester) async {
    final session = await membership(tester);
    final store = session.service.ledgerBudgetStore;
    await tester.tap(find.text('确认入账'));
    await _settle(tester);
    final first = (await store.loadState()).bills.single;
    expect(first.ledgerEntryId, isNotEmpty);
    await tester.tap(
      find.byKey(Key('ledger-subscription-edit-${first.subscriptionId}')),
    );
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-edit-day')),
      '8',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-edit-save')));
    await _settle(tester);
    expect(
      (await store.loadState()).bills.single.ledgerEntryId,
      first.ledgerEntryId,
    );
    final commands = LedgerBudgetCommands(store);
    await commands.ensureBillsForMonth(
      monthKey: '2027-01',
      todayIso: '2027-01-08',
    );
    final after = await store.loadState();
    expect(after.bills.map((b) => b.dueDateKey), ['2026-12-05', '2027-01-08']);
  });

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

  testWidgets('未设预算 + 有跨月账目：已支出只算当月，不把别的月份凑进来', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          ledger: <Map<String, dynamic>>[
            _ledgerEntry(id: 'led_11', amountFen: 40000, date: '2026-11-30'),
            _ledgerEntry(id: 'led_12', amountFen: 30000, date: '2026-12-01'),
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('未设置预算'));
    expect(line, contains('¥300.00'), reason: '未设预算时按本月（2026-12）整月聚合');
    expect(line, isNot(contains('¥400.00')), reason: '上月账目不参与');
    expect(line, isNot(contains('¥700.00')), reason: '不是全量账目求和');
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
              'startMonthKey': '2026-10',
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
              'subscriptionStartMonth': '2026-11',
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
    expect(find.textContaining('扣款日 5 号'), findsOneWidget);
    expect(find.textContaining('首次扣款 2026-10'), findsOneWidget);
    expect(find.textContaining('首次扣款 2026-11'), findsOneWidget);
    expect(
      find.textContaining('扣款日 2026-12-05 · 首次扣款 2026-11'),
      findsOneWidget,
      reason: '账单保留出账时的首次扣款月',
    );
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

  testWidgets('订阅启用开关：点开关 → 命令层真的暂停，卡片按新状态刷新', (tester) async {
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
              // 扣款日 20 号、今天 2026-12-09 → 不生成账单，只验证开关本身。
              'dayOfMonth': 20,
              'startMonthKey': '2026-12',
              'active': true,
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    final session = await buildSession(store);
    await pumpCard(tester, session);
    const switchKey = Key('ledger-subscription-active-sub_1');
    expect(tester.widget<Switch>(find.byKey(switchKey)).value, isTrue);
    await tester.tap(find.byKey(switchKey));
    await _settle(tester);
    // 命令层真的翻转了（不是只改界面的假开关）。
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.state, 'ok');
    expect(read.subscriptions.single.active, isFalse);
    // 卡片随命令层写成功的变更信号重算 → 同一个开关显示新状态。
    expect(tester.widget<Switch>(find.byKey(switchKey)).value, isFalse);
  });

  testWidgets('删除订阅弹层：范围行带周期 / 扣款日 / 首次扣款月 → 删哪条锚可核对', (tester) async {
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
              // 扣款日 20 号、今天 2026-12-09 → 不生成账单，只看删除弹层。
              'dayOfMonth': 20,
              'startMonthKey': '2026-12',
              'active': true,
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-subscription-delete-sub_1')));
    await _settle(tester);
    // 删除不可撤销：弹层范围行必须是「周期 · 扣款日 · 首次扣款」这行字——
    // 同名同额同周期同扣款日的两条订阅只差锚点，只写名称用户核对不了（C12）。
    expect(find.text('要删掉「视频会员」这项订阅吗？'), findsOneWidget);
    expect(find.text('每月 · 扣款日 20 号 · 首次扣款 2026-12'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('ledger-subscription-delete-confirm-sub_1')),
    );
    await _settle(tester);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.state, 'ok');
    expect(read.subscriptions, isEmpty, reason: '确认后订阅真的被删掉');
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

  // 136 表 budget-edit：负数拦截、123.45 按分回读 12345、取消不改原值。
  testWidgets('「设置预算」弹层：负数拦截、123.45 存 12345 分、取消保留原值', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(find.byKey(const Key('ledger-budget-amount')), '-5');
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(find.text('预算金额要在 0.01 到 9,999,999.99 之间。'), findsOneWidget);
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    expect(
      (await LedgerBudgetStore(rawStore: store).loadState()).budgets,
      isEmpty,
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '123.45',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    final saved = (await LedgerBudgetStore(
      rawStore: store,
    ).loadState()).budgets;
    expect(saved.single.amountCents, 12345);
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('¥123.45'));
    // 再开一次改成 200 后取消 → 原值不变。
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '200',
    );
    await tester.tap(find.text('取消'));
    await _settle(tester);
    expect(
      (await LedgerBudgetStore(
        rawStore: store,
      ).loadState()).budgets.single.amountCents,
      12345,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('ledger-budget-line'))).data!,
      contains('¥123.45'),
    );
  });

  testWidgets('「设置预算」弹层：有自然月 / 自定义周期选项；选自定义后起止必填', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    // 默认自然月：只有金额输入，没有起止输入。
    expect(find.byKey(const Key('ledger-budget-period-type')), findsOneWidget);
    expect(find.byKey(const Key('ledger-budget-period-start')), findsNothing);
    // 切到自定义周期 → 起止输入出现。
    await tester.tap(find.byKey(const Key('ledger-budget-period-type')));
    await _settle(tester);
    await tester.tap(find.text('自定义周期').last);
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-period-start')), findsOneWidget);
    expect(find.byKey(const Key('ledger-budget-period-end')), findsOneWidget);
    // 金额填了、起止没填 → 就地拦截，弹层不关、不落库。
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '5000',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(
      find.text('自定义周期要填真实的起止日期（YYYY-MM-DD），且开始日期不能晚于结束日期。'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    // 起晚于止 → 同因拦截。
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-start')),
      '2026-12-05',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-end')),
      '2026-11-20',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.budgets, isEmpty);
  });

  testWidgets('「设置预算」弹层：自定义周期起止随预算落库、预算行显示周期起止', (tester) async {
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
      '2026-11-20',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-end')),
      '2026-12-05',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    expect(find.byKey(const Key('ledger-budget-save')), findsNothing);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.state, 'ok');
    final budget = read.budgets.single;
    expect(budget.monthKey, '2026-11-20..2026-12-05');
    expect(budget.periodType, 'custom');
    expect(budget.periodStart, '2026-11-20');
    expect(budget.periodEnd, '2026-12-05');
    expect(budget.amountCents, 500000);
    // 12 月 9 日已不在该周期，仍可在本月明细中查看刚设的预算。
    expect(find.textContaining('今天没有适用预算'), findsOneWidget);
    await tester.tap(find.text('查看本月预算'));
    await _settle(tester);
    expect(find.textContaining('2026-11-20 至 2026-12-05'), findsOneWidget);
  });

  testWidgets('自定义周期预算行：区间内支出参与已用（区间外与端点口径）', (tester) async {
    coreNow = () => DateTime(2026, 12, 5);
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          ledger: <Map<String, dynamic>>[
            // 区间外（起点前一天）。
            _ledgerEntry(id: 'led_1', amountFen: 300000, date: '2026-11-19'),
            // 起点当天（含端点）。
            _ledgerEntry(id: 'led_2', amountFen: 100000, date: '2026-11-20'),
            // 终点当天（含端点）。
            _ledgerEntry(id: 'led_3', amountFen: 150000, date: '2026-12-05'),
            // 区间外（终点后一天）。
            _ledgerEntry(id: 'led_4', amountFen: 200000, date: '2026-12-06'),
          ],
        ),
      ),
    );
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: <dynamic>[
            <String, dynamic>{
              'monthKey': '2026-11-20..2026-12-05',
              'amountCents': 500000,
              'periodType': 'custom',
              'periodStart': '2026-11-20',
              'periodEnd': '2026-12-05',
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    final line = tester
        .widget<Text>(find.byKey(const Key('ledger-budget-line')))
        .data!;
    expect(line, contains('周期 2026-11-20 至 2026-12-05'));
    expect(line, contains('¥5,000.00'));
    expect(line, contains('¥2,500.00'), reason: '只计区间内（含端点）支出');
    expect(line, contains('已用 50.0%'));
    for (final word in <String>['超支', '花太多', '建议', '省']) {
      expect(line, isNot(contains(word)));
    }
  });

  testWidgets('「设置预算」弹层：与已有预算区间重叠 → 就地显示原因、不落库', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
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
    await tester.tap(find.byKey(const Key('ledger-budget-set')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-amount')),
      '1000',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-period-type')));
    await _settle(tester);
    await tester.tap(find.text('自定义周期').last);
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-start')),
      '2026-11-20',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-budget-period-end')),
      '2026-12-20',
    );
    await tester.tap(find.byKey(const Key('ledger-budget-save')));
    await _settle(tester);
    // 命令层拒绝 → 弹层不关、就地显示原因（含出路与「待确认账单」这一真实后果）。
    expect(find.byKey(const Key('ledger-budget-save')), findsOneWidget);
    final errorFinder = find.textContaining('这个周期和已有预算的日期重叠了');
    expect(errorFinder, findsOneWidget);
    expect(tester.widget<Text>(errorFinder).data!, contains('待确认账单'));
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.budgets, hasLength(1));
    expect(read.budgets.single.amountCents, 500000);
  });

  testWidgets('季度订阅行：周期 / 扣款日 / 首次扣款月一致，不写「每月 N 号」', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          subscriptions: <dynamic>[
            <String, dynamic>{
              'id': 'sub_q',
              'name': '季度会员',
              'amountCents': 9900,
              'categoryId': 'entertainment',
              'period': 'quarterly',
              'dayOfMonth': 5,
              'startMonthKey': '2026-02',
              'active': true,
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    // 2026-12 不是 2 月锚季度订阅的扣款月 → 不生成账单，只看订阅行文案。
    expect(find.textContaining('每季度 · 扣款日 5 号 · 首次扣款 2026-02'), findsOneWidget);
    expect(
      find.textContaining('每月 5 号'),
      findsNothing,
      reason: '季度订阅不能同时说「每月 5 号」',
    );
  });

  testWidgets('数据里出现两条区间重叠的预算 → 卡片如实报读取失败，不挑一条显示', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          budgets: <dynamic>[
            <String, dynamic>{
              'monthKey': '2026-11-20..2026-12-20',
              'amountCents': 500000,
              'periodType': 'custom',
              'periodStart': '2026-11-20',
              'periodEnd': '2026-12-20',
            },
            <String, dynamic>{'monthKey': '2026-12', 'amountCents': 100000},
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    // 写侧不会落出重叠预算；读侧判损坏 → 卡片不任选一条显示。
    expect(find.byKey(const Key('ledger-budget-error')), findsOneWidget);
    expect(find.byKey(const Key('ledger-budget-line')), findsNothing);
    expect(find.textContaining('¥5,000.00'), findsNothing);
    expect(find.textContaining('¥1,000.00'), findsNothing);
  });

  testWidgets('「登记订阅」弹层：首次扣款月随订阅落库', (tester) async {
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
      find.byKey(const Key('ledger-subscription-start-month')),
      '2026-02',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-day')),
      '5',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    // 保存成功 → 弹层关闭。
    expect(find.byKey(const Key('ledger-subscription-save')), findsNothing);
    // 库里没有同名同额同周期同扣款日的订阅 → 不做多余提示。
    expect(find.byKey(const Key('ledger-subscription-notice')), findsNothing);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.state, 'ok');
    expect(read.subscriptions, hasLength(1));
    expect(read.subscriptions.single.startMonthKey, '2026-02');
  });

  testWidgets('「登记订阅」弹层：另建了同名同额同周期同扣款日的订阅 → 卡片如实披露（C11）', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    store.seed(
      StorageKeys.ledgerBudget,
      jsonEncode(
        _budgetEnvelope(
          subscriptions: <dynamic>[
            <String, dynamic>{
              'id': 'sub_old',
              'name': '视频会员',
              'amountCents': 2500,
              'categoryId': 'entertainment',
              'period': 'monthly',
              'dayOfMonth': 5,
              'startMonthKey': '2026-11',
              'active': true,
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    await pumpCard(tester, await buildSession(store));
    await tester.tap(find.byKey(const Key('ledger-subscription-add')));
    await _settle(tester);
    // 除首次扣款月外全部相同 → 命令层按快照实测报出旧锚 2026-11。
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-name')),
      '视频会员',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-amount')),
      '25',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-start-month')),
      '2026-12',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-day')),
      '5',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    // 弹层照常关闭（登记是合法操作），但卡片必须留下如实披露。
    expect(find.byKey(const Key('ledger-subscription-save')), findsNothing);
    final noticeFinder = find.byKey(const Key('ledger-subscription-notice'));
    expect(noticeFinder, findsOneWidget);
    // 与对话工具成功卡**同一句**（同一个文案函数，两入口同口径）。
    expect(
      tester.widget<Text>(noticeFinder).data,
      ledgerOtherStartMonthDisclosure(<String>['2026-11']),
    );
    expect(tester.widget<Text>(noticeFinder).data, contains('首次扣款 2026-11'));
    expect(tester.widget<Text>(noticeFinder).data, contains('删了重登'));
    // 披露不改变落库结果：确实是两笔（旧锚那条仍在）。
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.subscriptions, hasLength(2));
    expect(
      read.subscriptions.map((Subscription s) => s.startMonthKey),
      containsAll(<String>['2026-11', '2026-12']),
    );
  });

  testWidgets('「登记订阅」弹层：缺首次扣款月 / 格式非法 → 拦截、不落库', (tester) async {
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
    // ① 不填首次扣款月 → 必填校验拦截，弹层不关。
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    expect(find.text('首次扣款月要写成 YYYY-MM 这样的真实月份。'), findsOneWidget);
    expect(find.byKey(const Key('ledger-subscription-save')), findsOneWidget);
    // ② 格式非法 → 同因拦截。
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-start-month')),
      '2026-13',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);
    expect(find.text('首次扣款月要写成 YYYY-MM 这样的真实月份。'), findsOneWidget);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.subscriptions, isEmpty);
  });

  testWidgets('待确认账单：稍后处理 → 已延后区可恢复；恢复后回待确认', (tester) async {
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
              'startMonthKey': '2026-11',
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

    await tester.tap(
      find.byKey(const Key('ledger-bill-defer-bill_sub_1_2026-12')),
    );
    await _settle(tester);
    expect(find.text('已延后（1 笔）'), findsOneWidget);
    expect(
      find.byKey(const Key('ledger-bill-restore-bill_sub_1_2026-12')),
      findsOneWidget,
    );
    var read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.bills.single.status, 'deferred');

    await tester.tap(
      find.byKey(const Key('ledger-bill-restore-bill_sub_1_2026-12')),
    );
    await _settle(tester);
    expect(find.textContaining('待确认账单'), findsOneWidget);
    read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.bills.single.status, 'pending');
  });

  testWidgets('登记订阅：选每周 → 填首期日期；卡片写首期、不写每月扣款日', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await buildSession(store);
    await pumpCard(tester, session);

    await tester.tap(find.byKey(const Key('ledger-subscription-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-name')),
      '咖啡周卡',
    );
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-amount')),
      '12',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-period')));
    await _settle(tester);
    await tester.tap(find.text('每周').last);
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-first-due')),
      '2026-12-01',
    );
    await tester.tap(find.byKey(const Key('ledger-subscription-save')));
    await _settle(tester);

    final read = await LedgerBudgetStore(rawStore: store).loadState();
    final subscription = read.subscriptions.single;
    expect(subscription.period, 'weekly');
    expect(subscription.firstDueDate, '2026-12-01');
    expect(subscription.startMonthKey, '2026-12');
    expect(find.textContaining('每周 · 首期扣款 2026-12-01'), findsOneWidget);
  });

  testWidgets('编辑订阅：先给旧金额 → 新金额与下次扣款；保存只改未来，旧账单金额不变', (tester) async {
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
              'amountCents': 1200,
              'categoryId': 'entertainment',
              'period': 'monthly',
              'dayOfMonth': 5,
              'startMonthKey': '2026-11',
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
              'amountCents': 1200,
              'status': 'pending',
              'createdAt': 100,
            },
          ],
        ),
      ),
    );
    final session = await buildSession(store);
    await pumpCard(tester, session);

    await tester.tap(find.byKey(const Key('ledger-subscription-edit-sub_1')));
    await _settle(tester);
    expect(find.text('编辑订阅'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('ledger-subscription-edit-amount')),
      '19',
    );
    await _settle(tester);
    expect(
      find.textContaining('旧金额 ¥12.00 → 新金额 ¥19.00'),
      findsOneWidget,
      reason: '保存前给新旧金额与下次扣款落点',
    );
    expect(
      find.textContaining('下次扣款 2027-01-05'),
      findsOneWidget,
      reason: '今天 12-09，12 月那笔已过，下次是 1 月 5 日',
    );

    await tester.tap(find.byKey(const Key('ledger-subscription-edit-save')));
    await _settle(tester);
    final read = await LedgerBudgetStore(rawStore: store).loadState();
    expect(read.subscriptions.single.amountCents, 1900);
    expect(read.bills.single.amountCents, 1200, reason: '已生成账单保留生成时快照');
  });
}
