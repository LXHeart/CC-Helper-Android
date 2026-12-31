import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/ledger_budget_briefing.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_budget_tools.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  const query = LedgerSubscriptionQueryTool();
  const confirm = LedgerSubscriptionConfirmTool();
  late FakeRawStore raw;
  late LedgerBudgetCommands commands;
  late ToolServices services;
  late ToolContext ctx;

  setUp(() {
    raw = FakeRawStore();
    commands = LedgerBudgetCommands(LedgerBudgetStore(rawStore: raw));
    final defaults = buildDefaultToolServices();
    services = ToolServices(
      ledger: defaults.ledger,
      expiry: defaults.expiry,
      todo: defaults.todo,
      weight: defaults.weight,
      kit: defaults.kit,
      ledgerBudgetCommands: commands,
    );
    ctx = ToolContext(services: services, now: DateTime(2027, 1, 31));
  });

  Future<void> add({String name = '旧名', int day = 5, int amount = 1200}) async {
    final result = await commands.addSubscription(
      name: name,
      dayOfMonth: day,
      startMonthKey: '2026-12',
      amountCents: amount,
    );
    expect(result.ok, isTrue, reason: result.reason);
  }

  test('CC-0266 多次漏扫后改价、分类和日期，重启倒序补账仍按各期规则出账', () async {
    final now = coreNow;
    addTearDown(() => coreNow = now);
    coreNow = () => DateTime(2026, 12, 1);
    await add();
    final id = (await commands.store.loadState()).subscriptions.single.id;
    coreNow = () => DateTime(2026, 12, 5);
    expect(
      (await commands.updateSubscription(id, amountCents: 2000)).ok,
      isTrue,
    );
    expect(
      (await commands.updateSubscription(id, amountCents: 2500)).ok,
      isTrue,
    );
    coreNow = () => DateTime(2027, 1, 9);
    expect(
      (await commands.updateSubscription(id, categoryId: 'food')).ok,
      isTrue,
    );
    coreNow = () => DateTime(2027, 2, 8);
    expect((await commands.updateSubscription(id, dayOfMonth: 20)).ok, isTrue);
    await commands.setSubscriptionActive(id, active: false);
    await commands.setSubscriptionActive(id, active: true);
    final snapshot = await commands.store.loadState();
    expect(snapshot.bills, isEmpty);
    expect(snapshot.subscriptions.single.history, hasLength(3));
    final restored = LedgerBudgetCommands(
      LedgerBudgetStore(
        rawStore: FakeRawStore()
          ..seed(StorageKeys.ledgerBudget, snapshot.envelope!),
      ),
    );
    for (final month in [
      '2027-03',
      '2027-02',
      '2027-01',
      '2026-12',
      '2027-02',
    ]) {
      final scan = await restored.ensureBillsForMonth(
        monthKey: month,
        todayIso: '2027-03-31',
      );
      expect(scan.ok, isTrue, reason: scan.reason);
    }
    final after = await restored.store.loadState();
    expect(
      after.bills.map((b) => (b.dueDateKey, b.amountCents, b.categoryId)),
      [
        ('2027-03-20', 2500, 'food'),
        ('2027-02-05', 2500, 'food'),
        ('2027-01-05', 2500, 'otherExpense'),
        ('2026-12-05', 1200, 'otherExpense'),
      ],
    );
    expect(after.bills.every((b) => b.isPending), isTrue);
  });

  test('CC-0266 周订阅在编辑当天仍用旧规则，次日开始按新规则，确认入账沿用原分类', () async {
    final now = coreNow;
    addTearDown(() => coreNow = now);
    coreNow = () => DateTime(2026, 12, 8);
    await commands.addSubscription(
      name: '周卡',
      amountCents: 1200,
      period: 'weekly',
      startMonthKey: '',
      dayOfMonth: 0,
      firstDueDate: '2026-12-01',
    );
    final id = (await commands.store.loadState()).subscriptions.single.id;
    final updated = await commands.updateSubscription(
      id,
      categoryId: 'food',
      amountCents: 1500,
      firstDueDate: '2026-12-09',
    );
    expect(updated.ok, isTrue);
    await query.execute({'month': '2026-12'}, ctx);
    final bills = (await commands.store.loadState()).bills;
    expect(bills.map((b) => (b.dueDateKey, b.amountCents)), [
      ('2026-12-01', 1200),
      ('2026-12-08', 1200),
      ('2026-12-09', 1500),
      ('2026-12-16', 1500),
      ('2026-12-23', 1500),
      ('2026-12-30', 1500),
    ]);
    await confirm.execute({'id': bills[1].id}, ctx);
    expect((await services.ledger.list()).single.categoryId, 'otherExpense');
  });

  for (final months in [
    ['2027-01', '2026-12'],
    ['2026-12', '2027-01'],
  ]) {
    test('CC-0265 周订阅从 ${months.first} 开始生成，两次重扫后仍按扣款日归月', () async {
      final added = await commands.addSubscription(
        name: '周卡',
        amountCents: 1200,
        period: 'weekly',
        startMonthKey: '',
        dayOfMonth: 0,
        firstDueDate: '2026-12-29',
      );
      expect(added.ok, isTrue);
      for (final month in [...months, ...months]) {
        final result = await query.execute({'month': month}, ctx);
        expect(result.data!['pendingBills'], month == '2026-12' ? 1 : 4);
      }
      final bills = (await commands.store.loadState()).bills;
      expect(bills.map((b) => b.id).toSet(), hasLength(5));
      expect(
        bills.map((b) => b.dueDateKey),
        unorderedEquals([
          '2026-12-29',
          '2027-01-05',
          '2027-01-12',
          '2027-01-19',
          '2027-01-26',
        ]),
      );
      for (final bill in bills) {
        expect(bill.monthKey, bill.dueDateKey.substring(0, 7));
      }
    });
  }

  test('CC-0265 旧账单按扣款日预览，不擅改存档或确认状态', () async {
    await add();
    await query.execute({'month': '2026-12'}, ctx);
    final bill = (await commands.store.loadState()).bills.single;
    await commands.confirmBill(bill.id, ledgerEntryId: 'entry');
    await commands.store.mutate(
      (budgets, subscriptions, bills) => (
        budgets: budgets,
        subscriptions: subscriptions,
        bills: [
          PendingBill.fromMap({...bills.single.toMap(), 'monthKey': '2027-01'}),
        ],
      ),
    );
    final result = await query.execute({'month': '2026-12'}, ctx);
    expect(result.card.disclosures.single.text, contains('按扣款日展示'));
    final after = (await commands.store.loadState()).bills.single;
    expect(
      (after.monthKey, after.isConfirmed, after.ledgerEntryId),
      ('2027-01', true, 'entry'),
    );
  });

  test('CC-0268 跨月后查询漏扫月份，只补一次且不记账，写失败不报空结果', () async {
    await add();
    raw.failWriteKeys.add(StorageKeys.ledgerBudget);
    final failed = await query.execute({'month': '2026-12'}, ctx);
    expect(failed.status, ToolStatus.failed);
    raw.failWriteKeys.clear();
    for (var i = 0; i < 2; i++) {
      final result = await query.execute({'month': '2026-12'}, ctx);
      expect(result.data!['pendingBills'], 1);
      expect(
        (await commands.store.loadState()).bills.single.dueDateKey,
        '2026-12-05',
      );
    }
    expect(await services.ledger.list(), isEmpty);
  });

  test('CC-0272 非法月份零读写，省略月份才默认本月', () async {
    await add();
    raw.readLog.clear();
    raw.writeLog.clear();
    for (final month in ['', '2026-13', '2026-00', '一月', '2027-1']) {
      final invalid = await query.execute({'month': month}, ctx);
      expect(invalid.status, ToolStatus.failed);
      expect(invalid.card.failureReason, contains('YYYY-MM'));
    }
    expect(raw.readLog, isEmpty);
    expect(raw.writeLog, isEmpty);
    expect((await query.execute({}, ctx)).data!['pendingBills'], 1);
    expect((await commands.store.loadState()).bills.single.monthKey, '2027-01');
  });

  test('CC-0271 重复确认保留手动调整，删除支出后不再返回旧 ID 或自动补记', () async {
    await add();
    final before = await query.execute({'month': '2026-12'}, ctx);
    final id = before.card.rows.first.payload['id']!;
    final first = await confirm.execute({'id': id}, ctx);
    final ledger = services.ledger;
    final original = (await ledger.list()).single;
    expect(first.data!['ledgerEntryId'], original.id);
    await ledger.update(original.copyWith(amountCents: 2610));
    final repeated = await confirm.execute({'id': id}, ctx);
    expect(repeated.data!['alreadyConfirmed'], isTrue);
    expect((await ledger.list()).single.amountCents, 2610);
    expect(await ledger.remove(original.id), isTrue);
    final missing = await confirm.execute({'id': id}, ctx);
    expect(missing.status, ToolStatus.failed);
    expect(missing.data?['ledgerEntryId'], isNull);
    expect(missing.card.actions, isEmpty);
    expect(await ledger.list(), isEmpty);
  });

  test('CC-0274 改名后按旧显示名查找、确认，用原账单 ID 重试不重复入账', () async {
    await add();
    final before = await query.execute({'month': '2026-12'}, ctx);
    final id = before.card.rows.first.payload['id']!;
    final subscription =
        (await commands.store.loadState()).subscriptions.single;
    expect(
      (await commands.updateSubscription(subscription.id, name: '新名')).ok,
      isTrue,
    );
    final after = await query.execute({
      'month': '2026-12',
      'keyword': '旧名',
    }, ctx);
    expect(after.card.rows.first.payload['id'], id);
    expect(after.card.rows.first.title, contains('旧名'));
    final first = await confirm.execute({'keyword': '旧名'}, ctx);
    expect(first.data!['billId'], id);
    final repeat = await confirm.execute({'id': id, 'keyword': '无关'}, ctx);
    expect(repeat.data!['alreadyConfirmed'], isTrue);
    expect((await services.ledger.list()).single.note, contains('旧名'));
  });

  test('CC-0274 改名后旧名称有多张待确认账单，先列候选，不写账目', () async {
    await add();
    await query.execute({'month': '2026-12'}, ctx);
    await query.execute({'month': '2027-01'}, ctx);
    final subscription =
        (await commands.store.loadState()).subscriptions.single;
    await commands.updateSubscription(subscription.id, name: '新名');
    final result = await confirm.execute({'name': '旧名'}, ctx);
    expect(result.status, ToolStatus.candidates);
    final rows = (result.followUp! as CandidatesFollowUp).candidates;
    expect(rows.map((r) => r.payload['id']).toSet(), hasLength(2));
    expect(rows.every((r) => r.title.contains('旧名')), isTrue);
    expect(await services.ledger.list(), isEmpty);
  });

  test('CC-0275 重建旧简报只统计截至当天已经到期的账单', () async {
    await add();
    await add(name: '另一个月卡', day: 20, amount: 800);
    await query.execute({'month': '2026-12'}, ctx);
    final extras = await ledgerBudgetBriefingExtras(
      services: services,
      dateKey: '2026-12-05',
    );
    expect(extras.single.detail, contains('待确认 1 笔 · 合计 12.00 元'));
    expect(
      await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-04',
      ),
      isEmpty,
    );
    expect((await commands.store.loadState()).bills, hasLength(2));
    expect(await services.ledger.list(), isEmpty);
  });
}
