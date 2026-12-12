// ============================================================================
// agent/commands/ledger_budget_commands.dart —— 记账闭环域权威写入口（P1-3）
// ----------------------------------------------------------------------------
// setBudget / addSubscription / setSubscriptionActive /
// deleteSubscription / ensureBillsForMonth / confirmBill / dismissBill
//
//
// · **中性呈现、不评价消费**：预算只存金额，不存评价/建议；
// · **订阅账单绝不静默记账**：账单只生成**待确认**项，入账必须经
// `confirmBill`（由用户一点确认触发；账目落库见
// `lib/agent/ledger_budget_billing.dart` 的共享确认流）；
// · **PRD 排除项松动点（已裁决：选 A，2026-12-10）**：PRD 明确排除消费
// 评价/预算；本批只做两件中性事实功能，仍排除消费评价与消费建议
// （见主设计文档第六章 §2.0）。
//
//
// · 预算：月份 `YYYY-MM` 真实月；金额 0.01–9,999,999.99 元（整数分，
// 与 ledger.add 同界）；同周期预算**唯一**（同周期键重复设置 = 覆盖，
// 不论金额、先于重叠判定；其余日期区间重叠拒绝——Q1 周期自选：
// 自然月缺省不变，自定义周期键 = `$periodStart..$periodEnd`，跨度上限
// 24 个月、超限拒绝不落库）；
// · 订阅：名称 trim 后 1~30 码点、单行；金额同界；分类必须是固定 16 类
// 中的**支出类**；周期只认 monthly / quarterly / yearly；扣款日 1~31；
// 首次扣款月 `YYYY-MM` 真实月（Q5 改锚：用户登记时指定，扣款月以它为锚）；
// · 账单：`(subscriptionId, monthKey)` 唯一（每月只生成一条）；生成条件
// = 该月是扣款月 **且** 扣款日已到（`dueDateKey <= today`）；
// 确认只认 `pending` 态（已确认 / 已忽略重复确认幂等，不重复落库——
// 账目落库的防重见 billing 层的指纹找回）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/ledger/budget.dart';
import '../../core_logic/ledger/ledger.dart'
    show ledgerIsCategory, ledgerTypeExpense;
import '../../storage/envelope.dart';
import '../../storage/storage_service.dart';
import 'command_outcome.dart';

/// 订阅名的码点上限（trim 后；与习惯名 30 码点同口径）。
const int kSubscriptionNameMaxCodePoints = 30;

/// 记账闭环域命令层（唯一落库入口；经 [LedgerBudgetStore] 的串行写队列）。
class LedgerBudgetCommands {
  /// 构造记账闭环命令层。
  LedgerBudgetCommands(this.store);

  /// 记账闭环存储层。
  final LedgerBudgetStore store;

  /// 读一份快照（预算 + 订阅 + 账单；读失败 → `read_failed`，不伪装空库）。
  Future<CommandOutcome> read() async {
    final result = await store.loadState();
    if (LedgerBudgetStore.isReadError(result.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'budgets': result.budgets.map((MonthlyBudget b) => b.toMap()).toList(),
      'subscriptions': result.subscriptions
          .map((Subscription s) => s.toMap())
          .toList(),
      'bills': result.bills.map((PendingBill b) => b.toMap()).toList(),
    });
  }

  /// 设预算（Q1：自然月 / 自定义周期自选，[periodType] 缺省 = 自然月，
  /// 现行为不变；金额与 ledger.add 同界）。
  ///
  /// · 覆盖与重叠的判定顺序固定：**同周期键重复设置 = 覆盖（不论金额），
  ///   该判定先于重叠检查**；其余与现有预算周期**日期区间重叠** → 拒绝
  ///   （同一时刻至多一条生效），不落库；
  /// · `custom` 时 [periodStart] / [periodEnd]（`YYYY-MM-DD`）必填、格式
  ///   合法且 `start <= end`；周期键 = 起止拼接（`$periodStart..$periodEnd`），
  ///   存进 `monthKey` 字段；`monthKey` 形参仅在自然月下使用；
  /// · 周期区间：自然月 = 当月 1 日 ~ 月末；自定义 = 起止当日（均含端点）。
  Future<CommandOutcome> setBudget({
    required String monthKey,
    required int amountCents,
    String periodType = budgetPeriodTypeMonth,
    String periodStart = '',
    String periodEnd = '',
  }) async {
    if (!budgetIsPeriodType(periodType)) {
      return CommandOutcome.failOf(errBudgetPeriodTypeInvalid);
    }
    String periodKey;
    if (periodType == budgetPeriodTypeCustom) {
      periodKey = budgetCustomPeriodKey(periodStart, periodEnd);
      if (periodKey.isEmpty) {
        // 起止缺失 / 格式非法 / start > end 同因（工具层缺起止先追问一次）。
        return CommandOutcome.failOf(errBudgetPeriodRangeInvalid);
      }
      // 跨度上限（Q1 兜底）：底层日期允许 1000–9999 年，不设上限的话
      // 万年周期键会让读侧逐月展开拖垮预算查询——超限拒绝不落库。
      if (budgetPeriodSpanMonths(start: periodStart, end: periodEnd) >
          kBudgetCustomPeriodMaxMonths) {
        return CommandOutcome.failOf(errBudgetPeriodTooLong);
      }
    } else {
      if (!budgetIsMonthKey(monthKey)) {
        return CommandOutcome.failOf(errBudgetMonthInvalid);
      }
      periodKey = monthKey;
    }
    if (amountCents < 1 || amountCents > 999999999) {
      return CommandOutcome.failOf(errBudgetAmountInvalid);
    }
    final newRange = budgetPeriodRangeOf(periodKey)!;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      // ① 同周期键 = 覆盖（不论金额），先于重叠判定；
      final next = budgets
          .where((MonthlyBudget b) => b.monthKey != periodKey)
          .toList();
      // ② 其余现存预算与新区间重叠 → 拒绝（同一时刻至多一条生效）。
      for (final existing in next) {
        final range = budgetPeriodRangeOf(existing.monthKey);
        if (range == null) continue; // 读侧已保证合法，防御不猜。
        final overlaps =
            range.start.compareTo(newRange.end) <= 0 &&
            newRange.start.compareTo(range.end) <= 0;
        if (overlaps) return null;
      }
      next.add(
        MonthlyBudget(
          monthKey: periodKey,
          amountCents: amountCents,
          periodType: periodType,
          periodStart:
              periodType == budgetPeriodTypeCustom ? periodStart : '',
          periodEnd: periodType == budgetPeriodTypeCustom ? periodEnd : '',
        ),
      );
      return (budgets: next, subscriptions: subscriptions, bills: bills);
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(errBudgetPeriodOverlap);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'budget': <String, dynamic>{
        'monthKey': periodKey,
        'amountCents': amountCents,
        'periodType': periodType,
        if (periodType == budgetPeriodTypeCustom) ...<String, dynamic>{
          'periodStart': periodStart,
          'periodEnd': periodEnd,
        },
      },
    });
  }

  /// 登记一项订阅 / 固定支出（Q5 改锚：[startMonthKey] = **首次扣款月**，
  /// 登记时由用户指定，不再取登记月兜底；季度 / 年度订阅的扣款月以它为锚）。
  Future<CommandOutcome> addSubscription({
    required String name,
    required int amountCents,
    String categoryId = 'otherExpense',
    String period = 'monthly',
    required int dayOfMonth,
    required String startMonthKey,
  }) async {
    final failure = validateSubscriptionName(name);
    if (failure != null) return CommandOutcome.failOf(failure);
    if (amountCents < 1 || amountCents > 999999999) {
      return CommandOutcome.failOf(errSubscriptionAmountInvalid);
    }
    if (!_isExpenseCategory(categoryId)) {
      return CommandOutcome.failOf(errSubscriptionCategoryInvalid);
    }
    if (!budgetIsPeriod(period)) {
      return CommandOutcome.failOf(errSubscriptionPeriodInvalid);
    }
    if (dayOfMonth < 1 || dayOfMonth > 31) {
      return CommandOutcome.failOf(errSubscriptionDayInvalid);
    }
    if (!budgetIsMonthKey(startMonthKey)) {
      return CommandOutcome.failOf(errSubscriptionStartMonthInvalid);
    }
    final createdAt = coreNow().millisecondsSinceEpoch;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final subscription = Subscription(
        id: 'sub_${createdAt}_n${_subscriptionSeq++}',
        name: name.trim(),
        amountCents: amountCents,
        categoryId: categoryId,
        period: period,
        dayOfMonth: dayOfMonth,
        startMonthKey: startMonthKey,
        active: true,
        createdAt: createdAt,
      );
      return (
        budgets: budgets,
        subscriptions: <Subscription>[...subscriptions, subscription],
        bills: bills,
      );
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['subscriptions']! as List<Subscription>).last;
    return CommandOutcome.okOf(<String, dynamic>{
      'subscription': created.toMap(),
    });
  }

  /// 启用 / 暂停一项订阅（暂停期间不生成待确认账单；已生成的待确认账单保留，
  /// 仍可确认入账——暂停只停**新生成**，不停用户已看到的账单）。
  Future<CommandOutcome> setSubscriptionActive(
    String subscriptionId, {
    required bool active,
  }) async {
    if (subscriptionId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final idx = subscriptions.indexWhere(
        (Subscription s) => s.id == subscriptionId,
      );
      if (idx < 0) return null;
      final before = subscriptions[idx];
      if (before.active == active) {
        // 无变化 → 原样返回（仍写回同一份内容，与习惯 checkIn 的 no-op 同口径）。
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final updated = Subscription(
        id: before.id,
        name: before.name,
        amountCents: before.amountCents,
        categoryId: before.categoryId,
        period: before.period,
        dayOfMonth: before.dayOfMonth,
        startMonthKey: before.startMonthKey,
        active: active,
        createdAt: before.createdAt,
      );
      return (
        budgets: budgets,
        subscriptions: <Subscription>[
          ...subscriptions.sublist(0, idx),
          updated,
          ...subscriptions.sublist(idx + 1),
        ],
        bills: bills,
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'subscriptionId': subscriptionId,
      'active': active,
    });
  }

  /// 删除一项订阅（**连带其待确认 / 已忽略账单一并删**；已确认账单保留为
  /// 历史——它对应的账目记录还在，删订阅不抹历史）。
  ///
  /// ⚠️ 强确认在入口层（对话工具确认门 / 设置页确认框）。
  Future<CommandOutcome> deleteSubscription(String subscriptionId) async {
    if (subscriptionId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var removedBills = 0;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final idx = subscriptions.indexWhere(
        (Subscription s) => s.id == subscriptionId,
      );
      if (idx < 0) return null;
      removedBills = bills
          .where(
            (PendingBill b) =>
                b.subscriptionId == subscriptionId && !b.isConfirmed,
          )
          .length;
      return (
        budgets: budgets,
        subscriptions: <Subscription>[
          ...subscriptions.sublist(0, idx),
          ...subscriptions.sublist(idx + 1),
        ],
        bills: bills
            .where(
              (PendingBill b) =>
                  !(b.subscriptionId == subscriptionId && !b.isConfirmed),
            )
            .toList(),
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'deletedId': subscriptionId,
      'removedBills': removedBills,
    });
  }

  /// 为某月生成待确认账单（**幂等**：已生成的月份不再生成第二条）。
  ///
  /// 生成条件（缺一不可）：订阅启用中；该月是扣款月；扣款日已到
  /// （`dueDateKey <= todayIso`，未来的扣款日不提前生成）。
  /// 无新增时**不写盘**（先读快照判定，零新增直接返回）。
  Future<CommandOutcome> ensureBillsForMonth({
    required String monthKey,
    required String todayIso,
  }) async {
    if (!budgetIsMonthKey(monthKey)) {
      return CommandOutcome.failOf(errBudgetMonthInvalid);
    }
    final snapshot = await store.loadState();
    if (LedgerBudgetStore.isReadError(snapshot.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    final existing = <String>{
      for (final bill in snapshot.bills)
        '${bill.subscriptionId}|${bill.monthKey}',
    };
    final toCreate = <PendingBill>[];
    final now = coreNow().millisecondsSinceEpoch;
    for (final subscription in snapshot.subscriptions) {
      if (!subscription.active) continue;
      final dueDateKey = budgetSubscriptionDueDateKey(
        startMonthKey: subscription.startMonthKey,
        period: subscription.period,
        dayOfMonth: subscription.dayOfMonth,
        monthKey: monthKey,
      );
      if (dueDateKey.isEmpty) continue;
      if (dueDateKey.compareTo(todayIso) > 0) continue;
      final pair = '${subscription.id}|$monthKey';
      if (existing.contains(pair)) continue;
      toCreate.add(
        PendingBill(
          id: budgetPendingBillId(subscription.id, monthKey),
          subscriptionId: subscription.id,
          monthKey: monthKey,
          dueDateKey: dueDateKey,
          amountCents: subscription.amountCents,
          status: 'pending',
          createdAt: now,
        ),
      );
    }
    if (toCreate.isEmpty) {
      return CommandOutcome.okOf(<String, dynamic>{
        'monthKey': monthKey,
        'generated': 0,
      });
    }
    var createdCount = 0;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      // ⚠️ 队列临界区内重核存在性（并发调用各读旧快照时仍只生成一条）。
      final seen = <String>{
        for (final bill in bills) '${bill.subscriptionId}|${bill.monthKey}',
      };
      final fresh = <PendingBill>[];
      for (final bill in toCreate) {
        final pair = '${bill.subscriptionId}|${bill.monthKey}';
        if (seen.contains(pair)) continue;
        seen.add(pair);
        fresh.add(bill);
      }
      createdCount = fresh.length;
      if (fresh.isEmpty) {
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      return (
        budgets: budgets,
        subscriptions: subscriptions,
        bills: <PendingBill>[...bills, ...fresh],
      );
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'monthKey': monthKey,
      'generated': createdCount,
    });
  }

  /// 确认一条待确认账单（把状态置为已确认，并记下对应的账目 id）。
  ///
  /// ⚠️ 本方法**只改账单状态**；账目落库由调用方（billing 共享流）先做，
  /// 入账成功后再调本方法（落库失败 → 账单保持待确认，可重试）。
  /// ⚠️ 已确认的账单重复确认 → 幂等成功（返回原账单，不重复落库——
  /// 账目侧的防重见 billing 层的指纹找回）。
  Future<CommandOutcome> confirmBill(
    String billId, {
    String? ledgerEntryId,
  }) async {
    if (billId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var alreadyConfirmed = false;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final idx = bills.indexWhere((PendingBill b) => b.id == billId);
      if (idx < 0) return null;
      final before = bills[idx];
      if (before.isConfirmed) {
        alreadyConfirmed = true;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      if (!before.isPending) {
        // 已忽略的账单不可再确认（用户已明确说「这笔不记」）。
        return null;
      }
      final confirmed = PendingBill(
        id: before.id,
        subscriptionId: before.subscriptionId,
        monthKey: before.monthKey,
        dueDateKey: before.dueDateKey,
        amountCents: before.amountCents,
        status: 'confirmed',
        createdAt: before.createdAt,
        ledgerEntryId: ledgerEntryId ?? before.ledgerEntryId,
        confirmedAt: coreNow().millisecondsSinceEpoch,
      );
      return (
        budgets: budgets,
        subscriptions: subscriptions,
        bills: <PendingBill>[
          ...bills.sublist(0, idx),
          confirmed,
          ...bills.sublist(idx + 1),
        ],
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        // 区分「账单不存在」与「账单已忽略」：已忽略的确认在 fn 内同样返回
        // null → 这里统一按 not_found 报，调用方文案不区分这两者（都是一句
        // 「这笔账单已经不在待确认里了」），不泄露内部状态细节。
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final bill = (result['bills']! as List<PendingBill>).firstWhere(
      (PendingBill b) => b.id == billId,
      orElse: () => _emptyBill,
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'bill': bill.toMap(),
      'alreadyConfirmed': alreadyConfirmed,
    });
  }

  /// 忽略一条待确认账单（用户明确说「这笔不记」；重复忽略幂等）。
  Future<CommandOutcome> dismissBill(String billId) async {
    if (billId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final idx = bills.indexWhere((PendingBill b) => b.id == billId);
      if (idx < 0) return null;
      final before = bills[idx];
      if (!before.isPending) {
        // 已确认 / 已忽略 → 无变化（原样返回，幂等成功）。
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final dismissed = PendingBill(
        id: before.id,
        subscriptionId: before.subscriptionId,
        monthKey: before.monthKey,
        dueDateKey: before.dueDateKey,
        amountCents: before.amountCents,
        status: 'dismissed',
        createdAt: before.createdAt,
      );
      return (
        budgets: budgets,
        subscriptions: subscriptions,
        bills: <PendingBill>[
          ...bills.sublist(0, idx),
          dismissed,
          ...bills.sublist(idx + 1),
        ],
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'billId': billId});
  }
}

/// 订阅名校验（**新建共用一份** → 两入口同因失败 AUX-AC-31）。
///
/// ⚠️ trim 后 1~30 码点、单行；超限 / 空白 / 多行 → 稳定原因码（不截断偷存）。
String? validateSubscriptionName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return errSubscriptionNameEmpty;
  if (trimmed.contains('\n') || trimmed.contains('\r')) {
    return errSubscriptionNameMultiline;
  }
  if (trimmed.runes.length > kSubscriptionNameMaxCodePoints) {
    return errSubscriptionNameTooLong;
  }
  return null;
}

/// 分类必须是固定 16 类中的**支出类**（订阅入账一律记支出）。
bool _isExpenseCategory(String categoryId) =>
    ledgerIsCategory(categoryId, ledgerTypeExpense);

/// 同毫秒内建多条也不撞号的自增序号（只影响 id）。
int _subscriptionSeq = 0;

/// 空账单（`firstWhere` 的兜底形状）。
const PendingBill _emptyBill = PendingBill(
  id: '',
  subscriptionId: '',
  monthKey: '',
  dueDateKey: '',
  amountCents: 0,
  status: '',
  createdAt: 0,
);

/// 原因码：月份不是合法的 YYYY-MM 真实月份。
const String errBudgetMonthInvalid = 'budget_month_invalid';

/// 原因码：预算金额越界（0.01–9,999,999.99 元之外）。
const String errBudgetAmountInvalid = 'budget_amount_invalid';

/// 原因码：预算周期类型集外（只认 `month` / `custom`；Q1）。
const String errBudgetPeriodTypeInvalid = 'budget_period_type_invalid';

/// 原因码：自定义预算周期起止缺失 / 格式非法 / `start > end`（Q1；
/// 工具层缺起止先追问一次，命令层同因失败不落库）。
const String errBudgetPeriodRangeInvalid = 'budget_period_range_invalid';

/// 原因码：与现有预算周期日期区间重叠（同一时刻至多一条生效；Q1）。
const String errBudgetPeriodOverlap = 'budget_period_overlap';

/// 原因码：自定义周期跨度超上限（> [kBudgetCustomPeriodMaxMonths] 个月；Q1）。
const String errBudgetPeriodTooLong = 'budget_period_too_long';

/// 原因码：订阅名空白。
const String errSubscriptionNameEmpty = 'subscription_name_empty';

/// 原因码：订阅名含换行（单行约束）。
const String errSubscriptionNameMultiline = 'subscription_name_multiline';

/// 原因码：订阅名超 30 码点。
const String errSubscriptionNameTooLong = 'subscription_name_too_long';

/// 原因码：订阅金额越界（0.01–9,999,999.99 元之外）。
const String errSubscriptionAmountInvalid = 'subscription_amount_invalid';

/// 原因码：订阅分类不是固定 16 类中的支出类。
const String errSubscriptionCategoryInvalid = 'subscription_category_invalid';

/// 原因码：订阅周期集外（只认 monthly / quarterly / yearly）。
const String errSubscriptionPeriodInvalid = 'subscription_period_invalid';

/// 原因码：订阅扣款日越界（1–31 之外）。
const String errSubscriptionDayInvalid = 'subscription_day_invalid';

/// 原因码：订阅首次扣款月不是合法的 `YYYY-MM` 真实月份（Q5 改锚：必填，
/// 不再取登记月兜底）。
const String errSubscriptionStartMonthInvalid = 'subscription_start_month_invalid';

/// 原因码 → 可读文案（两入口同因；字面与对话工具 / 数据中心共用同一码表）。
///
/// ⚠️ **改动需同步两个消费方**：`lib/agent/tools/ledger_budget_tools.dart`
/// 的 `reasonText` 与 `lib/data_center/dc_writes.dart` 的
/// `ledgerBudgetReasonText` 都调本函数（AUX-AC-31）。
String ledgerBudgetReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '没找到这条记录，可能已经被删了。';
    case CommandOutcome.reasonReadFailed:
      return '预算与订阅数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '没能写进去，可以再试一次。';
    case CommandOutcome.reasonInvalidInput:
      return '这条缺了要填的内容。';
    case errBudgetMonthInvalid:
      return '月份要写成 YYYY-MM 这样的真实月份。';
    case errBudgetAmountInvalid:
      return '预算金额要在 0.01 到 9,999,999.99 之间。';
    case errBudgetPeriodTypeInvalid:
      return '预算周期只能选自然月或自定义周期。';
    case errBudgetPeriodRangeInvalid:
      return '自定义周期要写成 YYYY-MM-DD 的起止日，且开始不晚于结束。';
    case errBudgetPeriodOverlap:
      return '这个周期和已有的预算周期有时间重叠，同一时间只能有一条预算生效。';
    case errBudgetPeriodTooLong:
      return '自定义周期最长 24 个月，这条没设上。';
    case errSubscriptionNameEmpty:
      return '订阅名称不能是空的。';
    case errSubscriptionNameMultiline:
      return '订阅名称只能写一行。';
    case errSubscriptionNameTooLong:
      return '订阅名称最多 30 个字，这条没记上。';
    case errSubscriptionAmountInvalid:
      return '订阅金额要在 0.01 到 9,999,999.99 之间。';
    case errSubscriptionCategoryInvalid:
      return '订阅入账只记支出，分类要选 16 类里的支出类。';
    case errSubscriptionPeriodInvalid:
      return '周期只能是每月 / 每季度 / 每年。';
    case errSubscriptionDayInvalid:
      return '扣款日要写 1 到 31 号。';
    case errSubscriptionStartMonthInvalid:
      return '首次扣款月要写成 YYYY-MM 这样的真实月份。';
    default:
      return '这条没能记上（$code）。';
  }
}

/// 存储层 reason → 命令层原因码（稳定码表）。
String _saveReasonOf(String? reason) {
  switch (reason) {
    case 'readFailed':
      return CommandOutcome.reasonReadFailed;
    case 'saveFailed':
      return CommandOutcome.reasonSaveFailed;
    default:
      return CommandOutcome.reasonSaveFailed;
  }
}
