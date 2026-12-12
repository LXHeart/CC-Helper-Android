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
// · **PRD 排除项松动点（已裁决：选 A，2026-12-10）**：PRD 明确排除消费
// 评价/预算；本批只做上述两件中性事实功能，仍排除消费评价与消费建议
// （见主设计文档第六章 §2.0）。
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

// ============================================================================
// Q1 预算周期（自然月 / 自定义起止；2026-12-10 用户拍板都做，设置里自选）
// ----------------------------------------------------------------------------
// · 周期键沿用 `MonthlyBudget.monthKey` 字段：自然月 = `YYYY-MM`（与现状
//   一致），自定义周期 = `'$periodStart..$periodEnd'`（起止拼接）；
// · 同周期键重复设置 = 覆盖（先于重叠判定）；其余日期区间重叠拒绝
//   （同一时刻至多一条生效），判定在命令层（store 的唯一键校验不变）。
// ============================================================================

/// 预算周期类型：自然月。
const String budgetPeriodTypeMonth = 'month';

/// 预算周期类型：自定义起止。
const String budgetPeriodTypeCustom = 'custom';

/// 预算周期类型是否合法（`month` / `custom`；集外不猜）。
bool budgetIsPeriodType(String periodType) =>
    periodType == budgetPeriodTypeMonth ||
    periodType == budgetPeriodTypeCustom;

/// 自定义周期键（`$periodStart..$periodEnd`）。
///
/// 起止都是真实日期且 `start <= end` 才给键；否则空串（不猜、不交换起止）。
String budgetCustomPeriodKey(String periodStart, String periodEnd) {
  if (!budgetIsDateKey(periodStart) || !budgetIsDateKey(periodEnd)) {
    return '';
  }
  if (periodStart.compareTo(periodEnd) > 0) return '';
  return '$periodStart..$periodEnd';
}

/// 预算周期键是否合法：自然月 `YYYY-MM` 或自定义起止 `YYYY-MM-DD..YYYY-MM-DD`。
bool budgetIsPeriodKey(String periodKey) {
  if (budgetIsMonthKey(periodKey)) return true;
  final parts = periodKey.split('..');
  if (parts.length != 2) return false;
  return budgetCustomPeriodKey(parts[0], parts[1]).isNotEmpty;
}

/// 预算周期键 → 日期区间（含端点；自然月展开为当月 1 日 ~ 月末）。
/// 非法键 → null（调用方按不适用处理，不猜区间）。
({String start, String end})? budgetPeriodRangeOf(String periodKey) {
  if (budgetIsMonthKey(periodKey)) {
    final year = int.parse(periodKey.substring(0, 4));
    final month = int.parse(periodKey.substring(5, 7));
    final lastDay = ledgerDaysInMonth(year, month);
    return (
      start: '$periodKey-01',
      end: '$periodKey-${lastDay.toString().padLeft(2, '0')}',
    );
  }
  final parts = periodKey.split('..');
  if (parts.length != 2) return null;
  if (budgetCustomPeriodKey(parts[0], parts[1]).isEmpty) return null;
  return (start: parts[0], end: parts[1]);
}

/// 自定义预算周期的**跨度上限**（月，含首尾月）。
///
/// ⚠️ 底层 `ledgerIsRealDate` 允许 1000–9999 年——不做上限的话，
/// `1000-01-01..9999-12-31` 这类周期键可合法落库，读侧
/// `budgetMonthsCoveredBy` 会展开约 10.8 万个月、逐月拉取账目，
/// 把预算查询 / 数据中心记账页拖到不可用。写侧按本上限拒绝
/// （命令层 `errBudgetPeriodTooLong`），读侧对上限外的历史键
/// 如实降级（按查询月聚合，见两处消费方）。
const int kBudgetCustomPeriodMaxMonths = 24;

/// 区间跨度（**月数，含首尾月**）；起止不合法 → 0（调用方按非法处理）。
///
/// 只按月份序号差计算（`YYYY-MM` 前 7 位），不看日——单日周期 = 1。
int budgetPeriodSpanMonths({
  required String start,
  required String end,
}) {
  if (!budgetIsDateKey(start) || !budgetIsDateKey(end)) return 0;
  if (start.compareTo(end) > 0) return 0;
  return budgetMonthIndex(end.substring(0, 7)) -
      budgetMonthIndex(start.substring(0, 7)) +
      1;
}

/// 区间覆盖的月份键（含首尾月；按时间升序）。
/// 起止不合法 → 空表。
List<String> budgetMonthsCoveredBy({
  required String start,
  required String end,
}) {
  if (!budgetIsDateKey(start) || !budgetIsDateKey(end)) return const <String>[];
  final startMonth = start.substring(0, 7);
  final endMonth = end.substring(0, 7);
  final months = <String>[];
  for (
    var i = budgetMonthIndex(startMonth);
    i <= budgetMonthIndex(endMonth);
    i++
  ) {
    months.add(budgetMonthKeyOfIndex(i));
  }
  return months;
}

/// 某日是否落在区间内（含端点；`YYYY-MM-DD` 字典序 = 时间序）。
bool budgetDateInPeriod({
  required String dateKey,
  required String start,
  required String end,
}) => dateKey.compareTo(start) >= 0 && dateKey.compareTo(end) <= 0;

/// 某月是否与区间相交（月区间 [月初, 月末] 与 [start, end] 有交集）。
bool budgetMonthOverlapsPeriod({
  required String monthKey,
  required String start,
  required String end,
}) {
  final range = budgetPeriodRangeOf(monthKey);
  if (range == null) return false;
  return range.start.compareTo(end) <= 0 && start.compareTo(range.end) <= 0;
}

/// 区间已用聚合：只计 `dateKey ∈ [start, end]` 且**支出方向**的金额（分）。
///
/// 记录形状用通用 record（`dateKey` / `isOut` / `amountCents`），不绑定
/// agent 层的 `LedgerRecord` 类型——本文件保持零 Flutter / 零 agent 依赖。
int budgetSpentInPeriod({
  required List<({String dateKey, bool isOut, int amountCents})> records,
  required String start,
  required String end,
}) {
  var spent = 0;
  for (final record in records) {
    if (!record.isOut) continue;
    if (!budgetDateInPeriod(dateKey: record.dateKey, start: start, end: end)) {
      continue;
    }
    spent += record.amountCents;
  }
  return spent;
}

/// 从候选周期键里找「适用某月」的一条（读侧三处共用口径，Q1）：
///
/// · 与该月**不相交**的键不算（月区间 [月初, 月末] 与周期区间无交集）；
/// · 优先取区间包含 [todayKey] 的（当期适用——provider 与当月查询同口径）；
/// · 否则取周期**起点最晚**的（最近生效的周期）；
/// · 无相交候选 → `''`（调用方按「未设置预算」呈现）。
String budgetApplicablePeriodKeyOf({
  required List<String> periodKeys,
  required String monthKey,
  required String todayKey,
}) {
  final candidates = <({String key, String start, String end})>[];
  for (final key in periodKeys) {
    final range = budgetPeriodRangeOf(key);
    if (range == null) continue;
    if (!budgetMonthOverlapsPeriod(
      monthKey: monthKey,
      start: range.start,
      end: range.end,
    )) {
      continue;
    }
    candidates.add((key: key, start: range.start, end: range.end));
  }
  if (candidates.isEmpty) return '';
  // 起点降序（起点最晚在前）；起点相同按键名倒序稳定排序。
  candidates.sort(
    (a, b) => b.start.compareTo(a.start) != 0
        ? b.start.compareTo(a.start)
        : b.key.compareTo(a.key),
  );
  for (final candidate in candidates) {
    if (budgetDateInPeriod(
      dateKey: todayKey,
      start: candidate.start,
      end: candidate.end,
    )) {
      return candidate.key;
    }
  }
  return candidates.first.key;
}
