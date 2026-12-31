// ============================================================================
// agent/ledger_budget_billing.dart —— 订阅待确认账单的**共享确认流**（P1-3）
// ----------------------------------------------------------------------------
// 对话工具（`ledger.subscription.confirm`）与数据中心预算卡共用**同一条**
// 确认流（AUX-AC-31 两入口同因、同防重）：
//
//   ① 读账单：不存在 → `not_found`；已忽略 → `not_found`（不区分文案）；
//   ② 已确认 → 先核对账目，支出缺失时须由用户决定是否重新入账。
//   ③ 扣款日还没到 → `bill_not_due`（未来日期不入账，与 ledger.add 的
//      「不能记未来的账」同口径）；
//   ④ 按账单 ID 找回已经写入的账目。
//   ⑤ 找不到才 `ledger.add`；入账成功后 `commands.confirmBill` 记下账目 id；
//      ⑤b 若确认写盘失败 → 账单保持待确认（下次重试走 ④ 找回，不重记）。
//
// ⚠️ **绝不静默记账**：本流只在用户明确确认（对话确认 / 卡片点「确认入账」）
//   时调用；账单生成（`ensureBillsForMonth`）本身不产生任何账目。
// ============================================================================

import '../core_logic/ledger/budget.dart' show budgetSubscriptionBillNote;
import '../storage/envelope.dart';
import 'commands/command_outcome.dart';
import 'commands/ledger_budget_commands.dart';
import 'data_repositories.dart';
import 'domain_models.dart';
import 'persisted_data.dart' show PersistedLedgerRepository;

/// 一次账单确认的结果。
class BillConfirmResult {
  /// 构造确认结果。
  const BillConfirmResult({
    required this.ok,
    this.reason,
    this.alreadyConfirmed = false,
    this.ledgerEntryId,
    this.bill,
  });

  /// 是否成功（已确认 / 本次确认成功都算成功）。
  final bool ok;

  /// 失败原因码（成功时为 null）。
  final String? reason;

  /// 是否此前已确认（幂等命中）。
  final bool alreadyConfirmed;

  /// 入账的账目 id（成功时非空）。
  final String? ledgerEntryId;

  /// 账单（成功时非空）。
  final PendingBill? bill;
}

/// 只按账单的稳定标识找回已记支出，避免误认同额的手工记账。
String subscriptionEntryId(String billId) => 'led_$billId';

/// 账目写入后，更新账单状态失败时的共同提示。
const billConfirmationInterrupted = '支出已入账，账单确认未完成。请先核对账目，再继续确认，无需重新记账。';

/// 仅在用户查看并确认缺失的账单后使用。
enum MissingBillAction {
  /// 按原账单补记支出。
  repost,
  /// 撤销确认并忽略本期。
  dismiss,
}

/// 确认一条待确认账单（对话工具与数据中心共用；见文件头流程）。
Future<BillConfirmResult> confirmSubscriptionBill({
  required LedgerRepository ledger,
  required LedgerBudgetCommands commands,
  required String billId,
  required String todayIso,
  required RecordSource source,
  ({PendingBill bill, MissingBillAction action})? repair,
}) async {
  final persisted = ledger is PersistedLedgerRepository ? ledger : null;
  await persisted?.ensureReady();
  return commands.store.queue.submit(() => _confirmBill(
    commands: commands,
    billId: billId,
    todayIso: todayIso,
    source: source,
    repair: repair,
    find: persisted == null ? ledger.find : (id) async => persisted.findLoaded(id),
    add: persisted == null ? ledger.add : persisted.addLoaded,
  ));
}

Future<BillConfirmResult> _confirmBill({
  required LedgerBudgetCommands commands,
  required String billId,
  required String todayIso,
  required RecordSource source,
  required ({PendingBill bill, MissingBillAction action})? repair,
  required Future<LedgerRecord?> Function(String) find,
  required Future<LedgerRecord> Function(LedgerRecord) add,
}) async {
  final snapshot = await commands.read();
  if (!snapshot.ok || snapshot.data == null) {
    return const BillConfirmResult(ok: false, reason: 'read_failed');
  }
  final data = snapshot.data! as Map<String, dynamic>;
  final bills = (data['bills'] as List<dynamic>)
      .map((dynamic raw) => PendingBill.fromMap(raw as Map<String, dynamic>))
      .toList();
  PendingBill? bill;
  for (final candidate in bills) {
    if (candidate.id == billId) bill = candidate;
  }
  if (bill == null || !bill.isPending && !bill.isConfirmed) {
    return const BillConfirmResult(ok: false, reason: 'not_found');
  }
  const stale = BillConfirmResult(ok: false, reason: 'bill_changed');
  if (repair != null) {
    final seen = repair.bill;
    if (!bill.isConfirmed || bill.id != seen.id ||
        bill.ledgerEntryId != seen.ledgerEntryId || bill.confirmedAt != seen.confirmedAt ||
        bill.amountCents != seen.amountCents || bill.dueDateKey != seen.dueDateKey ||
        bill.subscriptionName != seen.subscriptionName || bill.categoryId != seen.categoryId) {
      return stale;
    }
  }
  final linked = bill.ledgerEntryId;
  final hasLink = bill.isConfirmed && linked != null && linked.isNotEmpty;
  final stableId = hasLink ? linked : subscriptionEntryId(bill.id);
  final existing = await find(stableId);
  if (bill.isConfirmed) {
    // 手动调整过的支出仍按原编号关联，不用账单快照覆盖。
    if (hasLink && existing != null) {
      if (repair != null) return stale;
      return BillConfirmResult(ok: true, alreadyConfirmed: true, ledgerEntryId: stableId, bill: bill);
    }
    if (repair == null) {
      return const BillConfirmResult(ok: false, reason: 'bill_entry_missing');
    }
    if (repair.action == MissingBillAction.dismiss) {
      if (existing != null) return stale;
      final dismissed = await commands.dismissMissingBill(bill.id);
      return BillConfirmResult(ok: dismissed.ok, reason: dismissed.reason);
    }
  }
  if (bill.dueDateKey.compareTo(todayIso) > 0) {
    return const BillConfirmResult(ok: false, reason: 'bill_not_due');
  }
  final subscriptions = (data['subscriptions'] as List<dynamic>)
      .map((dynamic raw) => Subscription.fromMap(raw as Map<String, dynamic>))
      .toList();
  Subscription? subscription;
  for (final candidate in subscriptions) {
    if (candidate.id == bill.subscriptionId) subscription = candidate;
  }
  if (subscription == null && (bill.categoryId.isEmpty || bill.subscriptionName.isEmpty)) {
    return const BillConfirmResult(ok: false, reason: 'not_found');
  }
  final rule = subscription?.ruleOn(bill.dueDateKey) ?? subscription;
  final category = bill.categoryId.isEmpty
      ? rule!.categoryId
      : bill.categoryId;
  final note = budgetSubscriptionBillNote(
    bill.subscriptionName.isEmpty ? rule!.name : bill.subscriptionName,
  );
  final entryId =
      (existing ??
              await add(
                LedgerRecord(
                  id: stableId,
                  amountCents: bill.amountCents,
                  direction: LedgerDirection.out,
                  categoryId: category,
                  categoryName: ledgerCategoryName(category) ?? category,
                  dateKey: bill.dueDateKey,
                  note: note,
                  source: source,
                ),
              ))
          .id;
  if (hasLink) return BillConfirmResult(ok: true, ledgerEntryId: entryId, bill: bill);
  CommandOutcome confirmed;
  try {
    confirmed = await commands.confirmBill(bill.id, ledgerEntryId: entryId);
  } on Object {
    // 第二次写入异常也必须把第一笔的标识带回去，允许核对后继续。
    confirmed = CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
  }
  if (!confirmed.ok) {
    // ⚠️ 账目已落、账单确认没落 → 账单保持待确认；下次重试走 ④ 找回。
    return BillConfirmResult(
      ok: false,
      reason: confirmed.reason,
      ledgerEntryId: entryId,
      bill: bill,
    );
  }
  final confirmedBill = PendingBill.fromMap(
    (confirmed.data! as Map<String, dynamic>)['bill'] as Map<String, dynamic>,
  );
  return BillConfirmResult(
    ok: true,
    alreadyConfirmed:
        (confirmed.data! as Map<String, dynamic>)['alreadyConfirmed'] == true,
    ledgerEntryId: entryId,
    bill: confirmedBill,
  );
}

/// 账单确认失败的原因码 → 可读文案（对话工具与数据中心共用）。
String billConfirmReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '这笔账单已经不在待确认里了，可能已经被处理或删掉了。';
    case CommandOutcome.reasonReadFailed:
      return '预算与订阅数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '确认没能写进去，可以再试一次。';
    case 'bill_entry_missing':
      return '这笔账单已确认，但找不到关联支出。请到记账的预算卡核对。';
    case 'bill_changed':
      return '账单或关联支出已经变化，请刷新后重新核对。';
    case 'bill_not_due':
      return '这笔账单还没到扣款日，到日子再确认入账。';
    default:
      return ledgerBudgetReasonText(code);
  }
}
