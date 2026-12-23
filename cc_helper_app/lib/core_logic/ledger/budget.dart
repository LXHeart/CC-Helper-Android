// ============================================================================
// core_logic/ledger/budget.dart —— 预算 + 订阅/固定支出（P1-3 纯逻辑层）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-3（记账闭环：预算 + 订阅/固定支出）+ 本批设计文档
// `docs/android/requirements/ledger/p1-3-budget-subscription.md`。
//
//
// · **中性呈现、不评价消费**：预算只算「已用 X%」这一事实，不出「超支了 /
// 花太多了 / 建议少花」这类评价与建议；订阅账单只生成**待确认**项，
// 用户一点确认才入账，**绝不静默记账**。
// · P1-3 裁决 A 将预算与订阅登记作为例外纳入，仍排除消费评价与消费建议（PRD §3.3）。
//
//
// · 纯 Dart、零 Flutter 依赖，不碰存储与网络；
// · 金额全程**整数分**（与 ledger.dart 同口径）；
// · 百分比用**千分比整数**（1 单位 = 0.1 个百分点）算，不经过浮点；
// · 扣款日按月末钳制（31 日的订阅在 2 月按 28/29 日算，不猜到下月）；
// · 预算周期 = **自然月**（周期键 `YYYY-MM`）或**自定义起止**（周期键
//   `起..止`）；区间判定含两端，同一时刻至多一条预算生效（写侧拒绝重叠）。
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

// ---------------------------------------------------------------------------
// 预算周期（Q1 已定：自然月与自定义周期都做，用户自选）
//
// · 自然月 → 周期键 = 月份键 `YYYY-MM`（与既有预算键一致，读侧兼容）；
// · 自定义周期 → 周期键 = `起..止`（`YYYY-MM-DD..YYYY-MM-DD`，起止由用户指定）；
// · 区间判断**含两端**；「某月是否落在周期内」= 该月任一天落在区间内（按月
//   查询时找当期适用预算的口径）；
// · 同周期键 = 同一条预算（重复设置 = 覆盖）；不同周期键的日期区间**重叠 =
//   拒绝**（同一时刻至多一条生效）——判定顺序在命令层：先覆盖、再判重叠。
// ---------------------------------------------------------------------------

/// 预算周期类型：自然月（周期键 = 月份键）。
const String budgetPeriodTypeMonth = 'month';

/// 预算周期类型：自定义起止（周期键 = `起..止`）。
const String budgetPeriodTypeCustom = 'custom';

/// 周期类型是否合法（`month` / `custom`）。
bool budgetIsPeriodType(String periodType) =>
    periodType == budgetPeriodTypeMonth || periodType == budgetPeriodTypeCustom;

/// 自然月周期键（= 月份键本身；非法月份 → `''`）。
String budgetMonthPeriodKey(String monthKey) =>
    budgetIsMonthKey(monthKey) ? monthKey : '';

/// 自定义周期键（`起..止`；起止不是真实日期或起晚于止 → `''`）。
///
/// 同起止必然同键 → 周期键可作预算唯一键（`MonthlyBudget.monthKey`）。
String budgetCustomPeriodKey({
  required String periodStart,
  required String periodEnd,
}) {
  if (!budgetIsDateKey(periodStart) || !budgetIsDateKey(periodEnd)) return '';
  if (periodStart.compareTo(periodEnd) > 0) return '';
  return '$periodStart..$periodEnd';
}

/// 周期键是否合法（自然月 `YYYY-MM` 或自定义 `起..止`）。
bool budgetIsPeriodKey(String periodKey) => budgetRangeOfKey(periodKey) != null;

/// 周期键 → 起止区间（自然月 → 当月首日 / 末日；自定义键 → 起止；非法 → null）。
({String start, String end})? budgetRangeOfKey(String periodKey) {
  if (budgetIsMonthKey(periodKey)) {
    final year = int.parse(periodKey.substring(0, 4));
    final month = int.parse(periodKey.substring(5, 7));
    final lastDay = ledgerDaysInMonth(year, month);
    return (
      start: '$periodKey-01',
      end: '$periodKey-${lastDay.toString().padLeft(2, '0')}',
    );
  }
  final sep = periodKey.indexOf('..');
  if (sep < 0) return null;
  final start = periodKey.substring(0, sep);
  final end = periodKey.substring(sep + 2);
  if (budgetCustomPeriodKey(periodStart: start, periodEnd: end) != periodKey) {
    return null;
  }
  return (start: start, end: end);
}

/// 预算的适用区间（自定义周期用起止；自然月用 [monthKey] 的整月；非法 → null）。
///
/// ⚠️ 自定义周期时 [monthKey] 不参与判定（周期键由起止生成），与命令层
///   `setBudget` 的口径一致。
({String start, String end})? budgetRangeOf({
  required String periodType,
  required String monthKey,
  String periodStart = '',
  String periodEnd = '',
}) {
  if (periodType == budgetPeriodTypeCustom) {
    if (budgetCustomPeriodKey(
      periodStart: periodStart,
      periodEnd: periodEnd,
    ).isEmpty) {
      return null;
    }
    return (start: periodStart, end: periodEnd);
  }
  if (periodType == budgetPeriodTypeMonth) return budgetRangeOfKey(monthKey);
  return null;
}

/// 某日是否落在周期区间内（**含两端**；任一侧非法 → false）。
bool budgetRangeContainsDate({
  required String periodStart,
  required String periodEnd,
  required String dateKey,
}) {
  if (!budgetIsDateKey(periodStart) || !budgetIsDateKey(periodEnd)) {
    return false;
  }
  if (periodStart.compareTo(periodEnd) > 0) return false;
  if (!budgetIsDateKey(dateKey)) return false;
  return dateKey.compareTo(periodStart) >= 0 &&
      dateKey.compareTo(periodEnd) <= 0;
}

/// 某月是否落在周期区间内（**该月任一天在区间内即为真**）。
///
/// 用于按月查询「当期适用哪条预算」：自定义周期与所查月份有交集即适用。
bool budgetRangeContainsMonth({
  required String periodStart,
  required String periodEnd,
  required String monthKey,
}) {
  final monthRange = budgetRangeOfKey(monthKey);
  if (monthRange == null) return false;
  if (!budgetIsDateKey(periodStart) || !budgetIsDateKey(periodEnd)) {
    return false;
  }
  if (periodStart.compareTo(periodEnd) > 0) return false;
  return periodStart.compareTo(monthRange.end) <= 0 &&
      periodEnd.compareTo(monthRange.start) >= 0;
}

/// 两个日期区间是否重叠（**端点相接也算重叠**：同一天不能归两条预算）。
bool budgetRangesOverlap({
  required String startA,
  required String endA,
  required String startB,
  required String endB,
}) {
  if (!budgetIsDateKey(startA) || !budgetIsDateKey(endA)) return false;
  if (!budgetIsDateKey(startB) || !budgetIsDateKey(endB)) return false;
  if (startA.compareTo(endA) > 0) return false;
  if (startB.compareTo(endB) > 0) return false;
  return startA.compareTo(endB) <= 0 && startB.compareTo(endA) <= 0;
}

/// 区间已用聚合用的最小事实（日期 / 是否支出 / 金额分）。
///
/// 纯逻辑层不认仓储类型：调用方把账目记录映射成这三样再传进来。
typedef BudgetSpendFact = ({String dateKey, bool isExpense, int amountCents});

/// 区间内支出合计（只计 `isExpense` 的记录；`dateKey` 落在区间内，
/// **含两端**）。
int budgetSumSpentInRange({
  required Iterable<BudgetSpendFact> entries,
  required String periodStart,
  required String periodEnd,
}) {
  var total = 0;
  for (final entry in entries) {
    if (!entry.isExpense) continue;
    if (!budgetRangeContainsDate(
      periodStart: periodStart,
      periodEnd: periodEnd,
      dateKey: entry.dateKey,
    )) {
      continue;
    }
    total += entry.amountCents;
  }
  return total;
}

/// 订阅周期 → 间隔月数（`weekly` 不按整月走，见日期枚举函数）。
int budgetPeriodMonths(String period) => switch (period) {
  'quarterly' => 3,
  'yearly' => 12,
  _ => 1,
};

/// 订阅周期是否合法（`monthly` / `quarterly` / `yearly` / `weekly`）。
bool budgetIsPeriod(String period) =>
    period == 'monthly' ||
    period == 'quarterly' ||
    period == 'yearly' ||
    period == 'weekly';

/// 每周订阅的首期到期日是否合法（真实日期；周期按它 + 7 天枚举）。
bool budgetIsWeeklyFirstDueDate(String dateKey) => budgetIsDateKey(dateKey);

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
  if (period == 'weekly') return '';
  if (!budgetIsDueMonth(
    startMonthKey: startMonthKey,
    period: period,
    monthKey: monthKey,
  )) {
    return '';
  }
  return budgetDueDateKey(monthKey: monthKey, dayOfMonth: dayOfMonth);
}

/// 每周订阅在 [monthKey] 的到期日（首期日期 + 7 天枚举；首期之前的日期不生成）。
///
/// 同月可能有 4 或 5 个到期点；跨年重扫由调用方的「同订阅 + 同应扣日」唯一性
/// 保证幂等。
List<String> budgetWeeklyDueDatesInMonth({
  required String firstDueDate,
  required String monthKey,
}) {
  if (!budgetIsDateKey(firstDueDate) || !budgetIsMonthKey(monthKey)) {
    return const <String>[];
  }
  final first = DateTime.utc(
    int.parse(firstDueDate.substring(0, 4)),
    int.parse(firstDueDate.substring(5, 7)),
    int.parse(firstDueDate.substring(8, 10)),
  );
  final year = int.parse(monthKey.substring(0, 4));
  final month = int.parse(monthKey.substring(5, 7));
  final monthStart = DateTime.utc(year, month, 1);
  final monthEnd = DateTime.utc(year, month, ledgerDaysInMonth(year, month));
  var day = first;
  if (day.isBefore(monthStart)) {
    final gap = monthStart.difference(day).inDays;
    day = day.add(Duration(days: gap - gap % 7));
  }
  final dates = <String>[];
  while (!day.isAfter(monthEnd)) {
    dates.add(_budgetIsoDate(day));
    day = day.add(const Duration(days: 7));
  }
  return dates;
}

/// 订阅在某月的全部到期日（周订阅可能 4~5 个；其余周期 0~1 个）。
List<String> budgetSubscriptionDueDatesInMonth({
  required String startMonthKey,
  required String period,
  required int dayOfMonth,
  required String monthKey,
  String firstDueDate = '',
}) {
  if (period == 'weekly') {
    return budgetWeeklyDueDatesInMonth(
      firstDueDate: firstDueDate,
      monthKey: monthKey,
    );
  }
  final due = budgetSubscriptionDueDateKey(
    startMonthKey: startMonthKey,
    period: period,
    dayOfMonth: dayOfMonth,
    monthKey: monthKey,
  );
  return due.isEmpty ? const <String>[] : <String>[due];
}

/// 从 [fromDateKey] 起（含当天）的下一个到期日；算不出 → `''`。
String budgetNextSubscriptionDueDate({
  required String startMonthKey,
  required String period,
  required int dayOfMonth,
  required String fromDateKey,
  String firstDueDate = '',
}) {
  if (!budgetIsDateKey(fromDateKey)) return '';
  if (period == 'weekly') {
    if (!budgetIsDateKey(firstDueDate)) return '';
    var day = DateTime.utc(
      int.parse(firstDueDate.substring(0, 4)),
      int.parse(firstDueDate.substring(5, 7)),
      int.parse(firstDueDate.substring(8, 10)),
    );
    final from = _budgetDayNumber(fromDateKey);
    while (_budgetDayNumber(_budgetIsoDate(day)) < from) {
      day = day.add(const Duration(days: 7));
    }
    return _budgetIsoDate(day);
  }
  if (!budgetIsMonthKey(startMonthKey) || !budgetIsPeriod(period)) return '';
  var monthKey = startMonthKey;
  for (var i = 0; i < 1200; i++) {
    final due = budgetDueDateKey(monthKey: monthKey, dayOfMonth: dayOfMonth);
    if (due.isNotEmpty && due.compareTo(fromDateKey) >= 0) return due;
    monthKey = budgetAddMonths(monthKey, budgetPeriodMonths(period));
    if (monthKey.isEmpty) return '';
  }
  return '';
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

/// 月 / 季 / 年订阅的确定性账单 id（`订阅 id + 月份键`；旧 ID 原样保留）。
String budgetPendingBillId(String subscriptionId, String monthKey) =>
    'bill_${subscriptionId}_$monthKey';

/// 周订阅的确定性账单 id（`订阅 id + 应扣日期`；同一订阅同月可有多条）。
String budgetPendingBillIdForDate(String subscriptionId, String dueDateKey) =>
    'bill_${subscriptionId}_$dueDateKey';

/// 日期键 → 连续天数（只用于周枚举的比较；真实日期已校验）。
int _budgetDayNumber(String dateKey) {
  final year = int.parse(dateKey.substring(0, 4));
  final month = int.parse(dateKey.substring(5, 7));
  final day = int.parse(dateKey.substring(8, 10));
  final a = (14 - month) ~/ 12;
  final y = year + 4800 - a;
  final m = month + 12 * a - 3;
  return day +
      (153 * m + 2) ~/ 5 +
      365 * y +
      y ~/ 4 -
      y ~/ 100 +
      y ~/ 400 -
      32045;
}

/// `DateTime`（UTC 日历日）→ `YYYY-MM-DD`。
String _budgetIsoDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// 订阅入账的账目备注（固定前缀，便于确认重试时按指纹找回已入账条目）。
String budgetSubscriptionBillNote(String subscriptionName) =>
    '订阅：$subscriptionName';

/// 日期键是否合法（`YYYY-MM-DD` 真实日期；复用 ledger 口径）。
bool budgetIsDateKey(String dateKey) => ledgerIsRealDate(dateKey);
