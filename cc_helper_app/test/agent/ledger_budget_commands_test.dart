// ============================================================================
// test/agent/ledger_budget_commands_test.dart —— 记账闭环（F1 · 136 表）
// ----------------------------------------------------------------------------
// 覆盖：
//   · 周订阅按首期日期 + 7 天枚举：2026-12-01 起，12 月有 1 / 8 / 15 / 22 / 29
//     五个到期点；账单 id 按应扣日期唯一，重扫不重复；
//   · 延后 / 恢复：pending → deferred → pending；确认过的账单不能倒退；
//   · 编辑订阅金额只影响之后生成的账单（已生成账单保留生成时快照）；
//     暂停后不再生成。
// ============================================================================

import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  late FakeRawStore raw;
  late StorageService service;
  late LedgerBudgetCommands commands;

  setUp(() {
    raw = FakeRawStore();
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    );
    commands = LedgerBudgetCommands(service.ledgerBudgetStore);
  });

  Future<LedgerBudgetReadResult> read() =>
      service.ledgerBudgetStore.loadState();

  test('同一份空预算预览并发提交只有一次有效，旧金额和不同周期都不能覆盖', () async {
    const key = '2027-01';
    final results = await Future.wait([
      for (final amount in [20000, 30000])
        commands.setBudget(
          monthKey: key,
          amountCents: amount,
          expectedBudget: (key: key, cents: null),
        ),
    ]);
    expect(results.where((r) => r.ok), hasLength(1));
    expect(results.singleWhere((r) => !r.ok).reason, errLedgerPreviewChanged);
    final saved = (await read()).budgets.single.amountCents;
    raw.writeLog.clear();
    for (final old in [
      (key: key, cents: saved - 1),
      (key: '2027-02', cents: saved),
    ]) {
      final result = await commands.setBudget(
        monthKey: key,
        amountCents: 5000,
        expectedBudget: old,
      );
      expect(result.reason, errLedgerPreviewChanged);
    }
    expect(raw.writeLog, isEmpty);
    expect((await read()).budgets.single.amountCents, saved);
  });

  test('同一订阅预览重复暂停，写入队列中只有第一笔可生效', () async {
    await commands.addSubscription(
      name: '报纸',
      amountCents: 2000,
      startMonthKey: '2027-01',
      dayOfMonth: 5,
    );
    final before = (await read()).subscriptions.single;
    final results = await Future.wait([
      for (var i = 0; i < 2; i++)
        commands.setSubscriptionActive(
          before.id,
          active: false,
          expectedSubscription: before,
        ),
    ]);
    expect(results.where((r) => r.ok), hasLength(1));
    expect(results.singleWhere((r) => !r.ok).reason, errLedgerPreviewChanged);
    expect((await read()).subscriptions.single.active, isFalse);
  });

  test('周订阅：12 月五个到期点、id 按应扣日唯一、重扫不重复', () async {
    final added = await commands.addSubscription(
      name: '咖啡周卡',
      amountCents: 1200,
      period: 'weekly',
      startMonthKey: '',
      dayOfMonth: 0,
      firstDueDate: '2026-12-01',
    );
    expect(added.ok, isTrue, reason: added.reason);
    final generated = await commands.ensureBillsForMonth(
      monthKey: '2026-12',
      todayIso: '2026-12-31',
    );
    expect(generated.ok, isTrue);
    expect(dataOf(generated.data)['generated'], 5);

    final state = await read();
    final bills = state.bills.toList()
      ..sort(
        (PendingBill a, PendingBill b) => a.dueDateKey.compareTo(b.dueDateKey),
      );
    expect(bills.map((PendingBill b) => b.dueDateKey), <String>[
      '2026-12-01',
      '2026-12-08',
      '2026-12-15',
      '2026-12-22',
      '2026-12-29',
    ]);
    expect(bills.map((PendingBill b) => b.id).toSet(), hasLength(5));
    expect(bills.every((PendingBill b) => b.monthKey == '2026-12'), isTrue);

    final again = await commands.ensureBillsForMonth(
      monthKey: '2026-12',
      todayIso: '2026-12-31',
    );
    expect(dataOf(again.data)['generated'], 0);
    expect((await read()).bills, hasLength(5));
  });

  test('延后 / 恢复：第一笔确认、第二笔延后再恢复、第三笔忽略；状态不倒退', () async {
    await commands.addSubscription(
      name: '咖啡周卡',
      amountCents: 1200,
      period: 'weekly',
      startMonthKey: '',
      dayOfMonth: 0,
      firstDueDate: '2026-12-01',
    );
    await commands.ensureBillsForMonth(
      monthKey: '2026-12',
      todayIso: '2026-12-31',
    );
    var bills = (await read()).bills.toList()
      ..sort(
        (PendingBill a, PendingBill b) => a.dueDateKey.compareTo(b.dueDateKey),
      );
    final first = bills[0];
    final second = bills[1];
    final third = bills[2];

    expect((await commands.confirmBill(first.id)).ok, isTrue);
    expect((await commands.deferBill(second.id)).ok, isTrue);
    expect((await commands.dismissBill(third.id)).ok, isTrue);

    // 延后不能确认入账，确认过的也不能再延后（禁止倒退）。
    expect((await commands.confirmBill(second.id)).ok, isFalse);
    final backward = await commands.deferBill(first.id);
    expect(backward.ok, isFalse);
    expect(backward.reason, errBillNotPending);

    expect((await commands.restoreBill(second.id)).ok, isTrue);
    expect(
      (await commands.restoreBill(second.id)).ok,
      isTrue,
      reason: '重复恢复幂等',
    );

    // 重扫不把延后 / 已忽略的账单重建出来。
    final again = await commands.ensureBillsForMonth(
      monthKey: '2026-12',
      todayIso: '2026-12-31',
    );
    expect(dataOf(again.data)['generated'], 0);
    bills = (await read()).bills.toList();
    expect(
      bills.where((PendingBill b) => b.isPending).length,
      3,
      reason: '第二笔恢复后与第四、五笔一起待确认',
    );
    expect(bills.where((PendingBill b) => b.isConfirmed).length, 1);
    expect(bills.where((PendingBill b) => b.isDeferred), isEmpty);
  });

  test('CC-0267 保存请求排队时跨日，事务拒绝过期预览且不写盘', () async {
    final now = coreNow;
    addTearDown(() => coreNow = now);
    coreNow = () => DateTime(2026, 12, 31, 23, 59);
    await commands.addSubscription(
      name: '会员',
      amountCents: 2500,
      startMonthKey: '2026-12',
      dayOfMonth: 20,
    );
    final before = await read();
    raw.writeLog.clear();
    final previous = commands.store.queue.submit<void>(() async {
      coreNow = () => DateTime(2027, 1, 1);
    });
    final pending = commands.updateSubscription(
      before.subscriptions.single.id,
      dayOfMonth: 1,
      expectedEffectiveFrom: '2027-01-01',
    );
    await previous;
    final result = await pending;
    expect(result.ok, isFalse);
    expect(result.reason, errSubscriptionPreviewExpired);
    expect(raw.writeLog, isEmpty);
    expect((await read()).envelope, before.envelope);
  });

  test('编辑订阅金额：旧账单保留原快照，下一期取新值；暂停后不再生成', () async {
    final now = coreNow;
    addTearDown(() => coreNow = now);
    coreNow = () => DateTime(2026, 12, 31);
    final added = await commands.addSubscription(
      name: '视频会员',
      amountCents: 1200,
      period: 'monthly',
      startMonthKey: '2026-12',
      dayOfMonth: 15,
    );
    final id =
        (dataOf(added.data)['subscription'] as Map<String, dynamic>)['id']
            as String;
    await commands.ensureBillsForMonth(
      monthKey: '2026-12',
      todayIso: '2026-12-31',
    );
    final bills = (await read()).bills;
    expect(bills.single.id, budgetMonthlyIdOf(id, '2026-12'));
    expect(bills.single.amountCents, 1200);

    final updated = await commands.updateSubscription(id, amountCents: 1900);
    expect(updated.ok, isTrue, reason: updated.reason);
    expect((await read()).subscriptions.single.amountCents, 1900);
    expect((await read()).bills.single.amountCents, 1200, reason: '旧账单不变');

    await commands.ensureBillsForMonth(
      monthKey: '2027-01',
      todayIso: '2027-01-31',
    );
    final january = (await read()).bills.firstWhere(
      (PendingBill b) => b.monthKey == '2027-01',
    );
    expect(january.amountCents, 1900, reason: '下一期取新值');

    await commands.setSubscriptionActive(id, active: false);
    final paused = await commands.ensureBillsForMonth(
      monthKey: '2027-02',
      todayIso: '2027-02-28',
    );
    expect(dataOf(paused.data)['generated'], 0);
  });

  test('关闭态原因码：周订阅缺首期日期 / 编辑时改坏金额', () async {
    final missing = await commands.addSubscription(
      name: '周卡',
      amountCents: 1200,
      period: 'weekly',
      startMonthKey: '',
      dayOfMonth: 0,
    );
    expect(missing.ok, isFalse);
    expect(missing.reason, errSubscriptionFirstDueDateInvalid);

    final added = await commands.addSubscription(
      name: '月卡',
      amountCents: 1200,
      period: 'monthly',
      startMonthKey: '2026-12',
      dayOfMonth: 1,
    );
    final id =
        (dataOf(added.data)['subscription'] as Map<String, dynamic>)['id']
            as String;
    final bad = await commands.updateSubscription(id, amountCents: 0);
    expect(bad.ok, isFalse);
    expect(bad.reason, errSubscriptionAmountInvalid);
  });
}

String budgetMonthlyIdOf(String subscriptionId, String monthKey) =>
    'bill_${subscriptionId}_$monthKey';

Map<String, dynamic> dataOf(Object? data) => data! as Map<String, dynamic>;
