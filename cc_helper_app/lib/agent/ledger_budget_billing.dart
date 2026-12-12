// ============================================================================
// agent/ledger_budget_billing.dart —— 订阅待确认账单的**共享确认流**（P1-3）
// ----------------------------------------------------------------------------
// 对话工具（`ledger.subscription.confirm`）与数据中心预算卡共用**同一条**
// 确认流（AUX-AC-31 两入口同因、同防重）：
//
//   ① 读账单：不存在 → `not_found`；已忽略 → `not_found`（不区分文案）；
//   ② 已确认 → **幂等成功**（返回已记的账目 id，不再记第二笔）；
//   ③ 扣款日还没到 → `bill_not_due`（未来日期不入账，与 ledger.add 的
//      「不能记未来的账」同口径）；
//   ④ **指纹找回**：先按（金额 + 扣款日 + 分类 + 备注 `订阅：<名称>`）
//      在当月账目里找已入账条目——上次「账目已落、账单确认没落」时重试
//      走这里复用，不重复记账；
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

/// 确认一条待确认账单（对话工具与数据中心共用；见文件头流程）。
Future<BillConfirmResult> confirmSubscriptionBill({
  required LedgerRepository ledger,
  required LedgerBudgetCommands commands,
  required String billId,
  required String todayIso,
  required RecordSource source,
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
  if (bill.isConfirmed) {
    // ⚠️ 已确认 → 幂等成功（不再记第二笔）。
    return BillConfirmResult(
      ok: true,
      alreadyConfirmed: true,
      ledgerEntryId: bill.ledgerEntryId,
      bill: bill,
    );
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
  if (subscription == null) {
    return const BillConfirmResult(ok: false, reason: 'not_found');
  }
  final note = budgetSubscriptionBillNote(subscription.name);
  // ④ 指纹找回：上次账目已落、账单确认没落时，重试复用已入账条目。
  final monthEntries = await ledger.list(monthKey: bill.monthKey);
  String? entryId;
  for (final entry in monthEntries) {
    if (entry.amountCents == bill.amountCents &&
        entry.dateKey == bill.dueDateKey &&
        entry.categoryId == subscription.categoryId &&
        entry.note == note) {
      entryId = entry.id;
      break;
    }
  }
  entryId ??= (await ledger.add(
    LedgerRecord(
      id: '',
      amountCents: bill.amountCents,
      direction: LedgerDirection.out,
      categoryId: subscription.categoryId,
      categoryName:
          ledgerCategoryName(subscription.categoryId) ??
          subscription.categoryId,
      dateKey: bill.dueDateKey,
      note: note,
      source: source,
    ),
  )).id;
  final confirmed = await commands.confirmBill(bill.id, ledgerEntryId: entryId);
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
    case 'bill_not_due':
      return '这笔账单还没到扣款日，到日子再确认入账。';
    default:
      return ledgerBudgetReasonText(code);
  }
}
