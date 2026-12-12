// ============================================================================
// core_logic/ledger/budget.dart —— 月度预算 + 订阅/固定支出（P1-3 纯逻辑层）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-3（记账闭环：预算 + 订阅/固定支出）+ 本批设计文档
// `docs/android/requirements/ledger/p1-3-budget-subscription.md`。
//
//
// · **中性呈现、不评价消费**：预算只算「已用 X%」这一事实，不出「超支了 /
// 花太多了 / 建议少花」这类评价与建议；订阅账单只生成**待确认**项，
// 用户一点确认才入账，**绝不静默记账**。
// · **PRD 排除项松动点**：PRD 明确排除消费评价/预算；本批只做上述两件
// 中性事实功能，**需用户裁决是否松动 PRD 排除项**（见设计文档 §0）。
//
//
// · 纯 Dart、零 Flutter 依赖，不碰存储与网络；
// · 金额全程**整数分**（与 ledger.dart 同口径）；
// · 百分比用**千分比整数**（1 单位 = 0.1 个百分点）算，不经过浮点；
// · 扣款日按月末钳制（31 日的订阅在 2 月按 28/29 日算，不猜到下月）。
// ============================================================================

import 'ledger.dart' show ledgerDaysInMonth, ledgerIsRealDate;

/// 月份键是否合法（`YYYY-MM`，真实月份）。
bool budgetIsMonthKey(String monthKey) {
  if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(monthKey)) return false;
  final month = int.parse(monthKey.substring(5, 7));
  return month >= 1 && month <= 12;
}

/// 月份键 → 月序号（`年 * 12 + 月 - 1`，便于算跨度）。
int budgetMonthIndex(String monthKey) {
  final year = int.parse(monthKey.substring(0, 4));
  final month = int.parse(monthKey.substring(5, 7));
  return year * 12 + (month - 1);
}

/// 月序号 → 月份键。
String budgetMonthKeyOfIndex(int index) {
  final year = (index / 12).floor();
  final month = ((index % 12) + 12) % 12 + 1;
  return '$year-${month.toString().padLeft(2, '0')}';
}

/// 月份键加减月份（`n` 可负；只挪月份，不钳日）。
String budgetAddMonths(String monthKey, int n) {
  if (!budgetIsMonthKey(monthKey)) return '';
  return budgetMonthKeyOfIndex(budgetMonthIndex(monthKey) + n);
}

/// 订阅周期 → 间隔月数。
int budgetPeriodMonths(String period) => switch (period) {
  'quarterly' => 3,
  'yearly' => 12,
  _ => 1,
};

/// 订阅周期是否合法（`monthly` / `quarterly` / `yearly`）。
bool budgetIsPeriod(String period) =>
    period == 'monthly' || period == 'quarterly' || period == 'yearly';

/// 某月是否是该订阅的扣款月（以 [startMonthKey] 为锚：间隔月数的整数倍才扣）。
///
/// · `monthKey` 早于起始月 → 不是扣款月；
/// · 起始月本身是第 0 个扣款月（新建当月即可能生成首笔待确认账单，
/// 只要扣款日已到——是否已到由调用方按 `dueDateKey <= today` 再判）。
bool budgetIsDueMonth({
  required String startMonthKey,
  required String period,
  required String monthKey,
}) {
  if (!budgetIsMonthKey(startMonthKey) || !budgetIsMonthKey(monthKey)) {
    return false;
  }
  final span = budgetMonthIndex(monthKey) - budgetMonthIndex(startMonthKey);
  if (span < 0) return false;
  return span % budgetPeriodMonths(period) == 0;
}

/// 某月的扣款日（`YYYY-MM-DD`；扣款日超当月天数 → 钳到月末，不挪到下月）。
String budgetDueDateKey({required String monthKey, required int dayOfMonth}) {
  if (!budgetIsMonthKey(monthKey)) return '';
  final year = int.parse(monthKey.substring(0, 4));
  final month = int.parse(monthKey.substring(5, 7));
  final clamped = dayOfMonth.clamp(1, ledgerDaysInMonth(year, month));
  return '$monthKey-${clamped.toString().padLeft(2, '0')}';
}

/// 订阅在某月的扣款日（不是扣款月 → `''`）。
String budgetSubscriptionDueDateKey({
  required String startMonthKey,
  required String period,
  required int dayOfMonth,
  required String monthKey,
}) {
  if (!budgetIsDueMonth(
    startMonthKey: startMonthKey,
    period: period,
    monthKey: monthKey,
  )) {
    return '';
  }
  return budgetDueDateKey(monthKey: monthKey, dayOfMonth: dayOfMonth);
}

/// 预算已用千分比（1 单位 = 0.1 个百分点；整数运算，不经过浮点）。
///
/// · 未设预算（`budgetCents <= 0`）→ null（没有预算就没有「已用百分之几」，
/// 调用方按「未设置预算」呈现，不伪装 0%）；
/// · 已用可超 1000（即 100%），如实返回，不截断。
int? budgetUsedPermille({required int spentCents, required int budgetCents}) {
  if (budgetCents <= 0) return null;
  if (spentCents <= 0) return 0;
  return (spentCents * 1000) ~/ budgetCents;
}

/// 千分比 → 展示文本（`625` → `62.5%`；null → `''`）。
String budgetPermilleText(int? permille) {
  if (permille == null) return '';
  final whole = permille ~/ 10;
  final tenth = permille % 10;
  return '$whole.$tenth%';
}

/// 待确认账单的确定性 id（`订阅 id + 月份键` → 每月只生成一条，幂等）。
String budgetPendingBillId(String subscriptionId, String monthKey) =>
    'bill_${subscriptionId}_$monthKey';

/// 订阅入账的账目备注（固定前缀，便于确认重试时按指纹找回已入账条目）。
String budgetSubscriptionBillNote(String subscriptionName) =>
    '订阅：$subscriptionName';

/// 日期键是否合法（`YYYY-MM-DD` 真实日期；复用 ledger 口径）。
bool budgetIsDateKey(String dateKey) => ledgerIsRealDate(dateKey);
