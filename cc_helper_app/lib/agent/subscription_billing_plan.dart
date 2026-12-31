import '../core_logic/core/core.dart';
import '../core_logic/ledger/budget.dart';
import '../storage/envelope.dart';

/// 当天已经到期的账单仍按旧规则处理，修改从下一自然日生效。
String subscriptionEffectiveDate(DateTime today) =>
    coreToIso(coreAddDays(today, 1));

/// 生成与预览使用同一份逐月决策。月、季、年订阅遇到当月已有账单时
/// 跳过该期（含从周订阅切换），周订阅则只跳过已出账的同一天。
class SubscriptionBillingPlan {
  /// 按订阅与实际扣款月建索引，保留对旧确定性账单 ID 的防重。
  SubscriptionBillingPlan(Iterable<PendingBill> bills) {
    for (final bill in bills) {
      _ids.add(bill.id);
      (_dates[(bill.subscriptionId, bill.dueMonth)] ??= {}).add(
        bill.dueDateKey,
      );
    }
  }

  final _ids = <String>{};
  final _dates = <(String, String), Set<String>>{};

  /// 只推演指定月，返回该月缺少的账单和因重复而跳过的日期。
  ({List<PendingBill> missing, List<String> skipped}) month(
    Subscription subscription,
    String monthKey, {
    required int createdAt,
    String? through,
  }) {
    final missing = <PendingBill>[];
    final skipped = <String>[];
    final dates = _dates[(subscription.id, monthKey)] ?? const <String>{};
    final rules = [...subscription.history, subscription];
    for (var i = 0; i < rules.length; i++) {
      final rule = rules[i];
      final until = i + 1 < rules.length ? rules[i + 1].effectiveFrom : null;
      if (rule.effectiveFrom.isNotEmpty &&
          rule.effectiveFrom.substring(0, 7).compareTo(monthKey) > 0) {
        break;
      }
      if (until != null && until.compareTo('$monthKey-01') <= 0) continue;
      final dueDates = budgetSubscriptionDueDatesInMonth(
        startMonthKey: rule.startMonthKey,
        period: rule.period,
        dayOfMonth: rule.dayOfMonth,
        monthKey: monthKey,
        firstDueDate: rule.firstDueDate,
      );
      for (final due in dueDates) {
        if (due.compareTo(rule.effectiveFrom) < 0 ||
            until != null && due.compareTo(until) >= 0 ||
            through != null && due.compareTo(through) > 0) {
          continue;
        }
        final weekly = rule.period == 'weekly';
        final id = weekly
            ? budgetPendingBillIdForDate(subscription.id, due)
            : budgetPendingBillId(subscription.id, monthKey);
        if (_ids.contains(id) ||
            dates.contains(due) ||
            !weekly && (dates.isNotEmpty || missing.isNotEmpty)) {
          skipped.add(due);
          continue;
        }
        missing.add(
          PendingBill(
            id: id,
            categoryId: rule.categoryId,
            subscriptionName: rule.name,
            subscriptionStartMonth: rule.startMonthKey,
            subscriptionId: subscription.id,
            monthKey: monthKey,
            dueDateKey: due,
            amountCents: rule.amountCents,
            status: 'pending',
            createdAt: createdAt,
          ),
        );
      }
    }
    return (missing: missing, skipped: skipped);
  }

  /// 本月已出账单和过渡期安排。跳过本月后按原周期寻找首个真正新增的日期。
  ({List<String> issued, List<String> skipped, List<String> additions}) preview(
    Subscription revised,
    String today,
  ) {
    final current = today.substring(0, 7);
    final issued = _dates[(revised.id, current)]?.toList() ?? [];
    final skipped = <String>[];
    final additions = <String>[];
    var key = current;
    while (budgetIsMonthKey(key)) {
      final plan = month(revised, key, createdAt: 0);
      skipped.addAll(plan.skipped.where((d) => d.compareTo(today) > 0));
      additions.addAll(
        plan.missing
            .map((b) => b.dueDateKey)
            .where((d) => d.compareTo(today) > 0),
      );
      if (additions.isNotEmpty) break;
      final next = budgetAddMonths(key, 1);
      final due = budgetNextSubscriptionDueDate(
        startMonthKey: revised.startMonthKey,
        period: revised.period,
        dayOfMonth: revised.dayOfMonth,
        fromDateKey: '$next-01',
        firstDueDate: revised.firstDueDate,
      );
      if (due.isEmpty || due.substring(0, 7).compareTo(key) <= 0) break;
      key = due.substring(0, 7);
    }
    return (issued: issued..sort(), skipped: skipped, additions: additions);
  }
}
