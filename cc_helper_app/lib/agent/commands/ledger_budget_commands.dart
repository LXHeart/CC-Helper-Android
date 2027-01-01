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
// · P1-3 裁决 A 将预算与订阅登记作为例外纳入，仍排除消费评价与消费建议（PRD §3.3）。
//
//
// · 预算：周期 = 自然月（月份 `YYYY-MM` 真实月）或自定义起止
//   （`YYYY-MM-DD..YYYY-MM-DD`）；金额 0.01–9,999,999.99 元（整数分，
//   与 ledger.add 同界）；**同周期键预算唯一**（重复设置 = 覆盖，不新增，
//   与金额无关）；不同周期键的日期区间**重叠 → 拒绝**（同一时刻至多一条
//   预算生效）——判定顺序：同周期键覆盖先于重叠判定；
// · 订阅：名称 trim 后 1~30 码点、单行；金额同界；分类必须是固定 16 类
// 中的**支出类**；周期只认 monthly / quarterly / yearly / weekly；**首次扣款月
// `YYYY-MM` 由用户指定**（周期锚点）；扣款日 1~31；
// · 账单：周订阅按应扣日唯一，其他周期当月已有账单则跳过；生成条件
// = 该月是扣款月 **且** 扣款日已到（`dueDateKey <= today`）；
// 确认只认 `pending` 态（已确认 / 已忽略重复确认幂等，不重复落库——
// 账目落库的防重见 billing 层的指纹找回）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/ledger/budget.dart';
import '../../core_logic/ledger/ledger.dart'
    show ledgerIsCategory, ledgerTypeExpense;
import '../../storage/envelope.dart';
import '../../storage/raw_store.dart' show sameRaw;
import '../../storage/storage_service.dart';
import '../subscription_billing_plan.dart';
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

  /// 设预算（同周期键重复设置 = **覆盖**，不新增，与金额无关）。
  ///
  /// · 周期缺省 = **自然月**：此时 [monthKey] 必填（`YYYY-MM`），现行为不变；
  /// · `periodType: custom`：周期键由 [periodStart]..[periodEnd] 生成
  ///   （[monthKey] 不参与判定）；起止缺失 / 非真实日期 / 起晚于止 →
  ///   [errBudgetPeriodInvalid]；
  /// · 判定顺序固定：**同周期键 = 覆盖（先于重叠判定）**；与其余既有预算的
  ///   日期区间重叠 → [errBudgetPeriodOverlap]，不落库（同一时刻至多一条生效）。
  Future<CommandOutcome> setBudget({
    required int amountCents,
    String monthKey = '',
    String periodType = budgetPeriodTypeMonth,
    String periodStart = '',
    String periodEnd = '',
    ({String key, int? cents})? expectedBudget,
  }) async {
    if (!budgetIsPeriodType(periodType)) {
      return CommandOutcome.failOf(errBudgetPeriodTypeInvalid);
    }
    final custom = periodType == budgetPeriodTypeCustom;
    var periodKey = '';
    var rangeStart = '';
    var rangeEnd = '';
    if (custom) {
      periodKey = budgetCustomPeriodKey(
        periodStart: periodStart,
        periodEnd: periodEnd,
      );
      if (periodKey.isEmpty) {
        return CommandOutcome.failOf(errBudgetPeriodInvalid);
      }
      rangeStart = periodStart;
      rangeEnd = periodEnd;
    } else {
      // 自然月：周期键 = 月份键（非法月份 → 稳定原因码，不猜一个真实月）。
      periodKey = budgetMonthPeriodKey(monthKey);
      if (periodKey.isEmpty) {
        return CommandOutcome.failOf(errBudgetMonthInvalid);
      }
      final range = budgetRangeOfKey(periodKey)!;
      rangeStart = range.start;
      rangeEnd = range.end;
    }
    if (amountCents < 1 || amountCents > 999999999) {
      return CommandOutcome.failOf(errBudgetAmountInvalid);
    }
    // 先读快照判重叠：命中即返回（不写盘、不发变更信号）。
    final snapshot = await store.loadState();
    if (LedgerBudgetStore.isReadError(snapshot.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    if (hasOverlappingBudget(
      snapshot.budgets,
      periodKey: periodKey,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    )) {
      return CommandOutcome.failOf(errBudgetPeriodOverlap);
    }
    String? conflict;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      if (expectedBudget != null &&
          (expectedBudget.key != periodKey ||
              budgets
                      .where((b) => b.monthKey == periodKey)
                      .firstOrNull
                      ?.amountCents !=
                  expectedBudget.cents)) {
        conflict = errLedgerPreviewChanged;
        return null;
      }
      // ⚠️ 队列临界区内重核（口径同 ensureBillsForMonth）：预检之后到达的
      //   并发写入也不能造成两条重叠预算。
      if (hasOverlappingBudget(
        budgets,
        periodKey: periodKey,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      )) {
        conflict = errBudgetPeriodOverlap;
        return null;
      }
      final next = budgets
          .where((MonthlyBudget b) => b.monthKey != periodKey)
          .toList();
      next.add(
        MonthlyBudget(
          monthKey: periodKey,
          amountCents: amountCents,
          periodType: periodType,
          periodStart: custom ? periodStart : '',
          periodEnd: custom ? periodEnd : '',
        ),
      );
      return (budgets: next, subscriptions: subscriptions, bills: bills);
    });
    if (conflict != null) return CommandOutcome.failOf(conflict!);
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'budget': <String, dynamic>{
        'monthKey': periodKey,
        'amountCents': amountCents,
        'periodType': periodType,
        if (custom) 'periodStart': periodStart,
        if (custom) 'periodEnd': periodEnd,
      },
    });
  }

  /// 登记一项订阅 / 固定支出（**首次扣款月由用户指定**，是周期锚点；
  /// 不再取登记月兜底）。
  ///
  /// ⚠️ 返回数据里的 `otherStartMonthKeys` = 登记后仍然存在的「同名同额同周期
  ///   同扣款日、但首次扣款月不同」的其它订阅锚点（按快照实测，可能为空）。
  ///   它只用于让调用方**如实披露**「这次是另建了一条」，不代表拒绝登记：
  ///   改锚本身是合法操作，只是会把旧锚那条留在库里（本域没有订阅修改工具）。
  ///
  /// **契约：两个生产消费方都必须消费本字段，且用同一句文案**（
  /// [ledgerOtherStartMonthDisclosure]）——对话工具 `ledger.subscription.add`
  /// 的成功卡与数据中心「登记订阅」弹层。只给一个入口披露、另一个静默，
  /// 会让用户以为两条路径行为不同（两入口同因同口径）。
  Future<CommandOutcome> addSubscription({
    required String name,
    required int amountCents,
    String categoryId = 'otherExpense',
    String period = 'monthly',
    required String startMonthKey,
    required int dayOfMonth,
    String firstDueDate = '',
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
    final weekly = period == 'weekly';
    if (weekly && !budgetIsWeeklyFirstDueDate(firstDueDate)) {
      return CommandOutcome.failOf(errSubscriptionFirstDueDateInvalid);
    }
    if (!weekly && !budgetIsMonthKey(startMonthKey)) {
      return CommandOutcome.failOf(errSubscriptionStartMonthInvalid);
    }
    if (!weekly && (dayOfMonth < 1 || dayOfMonth > 31)) {
      return CommandOutcome.failOf(errSubscriptionDayInvalid);
    }
    // 周订阅的锚就是首期日期；月份 / 日号由它派生（读侧旧字段仍可读）。
    final effectiveStartMonth = weekly
        ? firstDueDate.substring(0, 7)
        : startMonthKey;
    final effectiveDayOfMonth = weekly
        ? int.parse(firstDueDate.substring(8, 10))
        : dayOfMonth;
    final createdAt = coreNow().millisecondsSinceEpoch;
    final otherStartMonthKeys = <String>[];
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      // 临界区内按权威读数核对：同名同额同周期同扣款日、只有锚不同的既有条目。
      otherStartMonthKeys.clear();
      for (final existing in subscriptions) {
        if (existing.name != name.trim()) continue;
        if (existing.amountCents != amountCents) continue;
        if (existing.period != period) continue;
        if (existing.dayOfMonth != effectiveDayOfMonth) continue;
        if (existing.firstDueDate != (weekly ? firstDueDate : '')) continue;
        if (existing.startMonthKey == effectiveStartMonth) continue;
        otherStartMonthKeys.add(existing.startMonthKey);
      }
      final subscription = Subscription(
        id: 'sub_${createdAt}_n${_subscriptionSeq++}',
        name: name.trim(),
        amountCents: amountCents,
        categoryId: categoryId,
        period: period,
        dayOfMonth: effectiveDayOfMonth,
        startMonthKey: effectiveStartMonth,
        active: true,
        createdAt: createdAt,
        firstDueDate: weekly ? firstDueDate : '',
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
      'otherStartMonthKeys': List<String>.of(otherStartMonthKeys),
    });
  }

  /// 修改订阅从次日生效。漏扫按扣款日补账，已生成的账单保留快照。
  ///
  /// 未传的字段保持原值；周订阅按首期到期日派生月份 / 日号。
  Future<CommandOutcome> updateSubscription(
    String subscriptionId, {
    String? name,
    int? amountCents,
    String? categoryId,
    String? period,
    int? dayOfMonth,
    String? startMonthKey,
    String? firstDueDate,
    String? expectedEffectiveFrom,
  }) async {
    if (subscriptionId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    String? failure;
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
      final nextName = name ?? before.name;
      final nameFailure = validateSubscriptionName(nextName);
      if (nameFailure != null) {
        failure = nameFailure;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final nextAmount = amountCents ?? before.amountCents;
      if (nextAmount < 1 || nextAmount > 999999999) {
        failure = errSubscriptionAmountInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final nextCategory = categoryId ?? before.categoryId;
      if (!_isExpenseCategory(nextCategory)) {
        failure = errSubscriptionCategoryInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final nextPeriod = period ?? before.period;
      if (!budgetIsPeriod(nextPeriod)) {
        failure = errSubscriptionPeriodInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final weekly = nextPeriod == 'weekly';
      final nextFirstDue = weekly ? (firstDueDate ?? before.firstDueDate) : '';
      if (weekly && !budgetIsWeeklyFirstDueDate(nextFirstDue)) {
        failure = errSubscriptionFirstDueDateInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final nextStartMonth = weekly
          ? nextFirstDue.substring(0, 7)
          : (startMonthKey ?? before.startMonthKey);
      if (!budgetIsMonthKey(nextStartMonth)) {
        failure = errSubscriptionStartMonthInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final nextDay = weekly
          ? int.parse(nextFirstDue.substring(8, 10))
          : (dayOfMonth ?? before.dayOfMonth);
      if (nextDay < 1 || nextDay > 31) {
        failure = errSubscriptionDayInvalid;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      // 排队期间可能已跨日。只保存用户刚核对的生效日，过期预览不写盘。
      final effectiveFrom = subscriptionEffectiveDate(coreToday());
      if (expectedEffectiveFrom != null &&
          expectedEffectiveFrom != effectiveFrom) {
        failure = errSubscriptionPreviewExpired;
        return null;
      }
      final updated = before.revised(
        SubscriptionRule(
          name: nextName.trim(),
          amountCents: nextAmount,
          categoryId: nextCategory,
          period: nextPeriod,
          dayOfMonth: nextDay,
          startMonthKey: nextStartMonth,
          firstDueDate: nextFirstDue,
          effectiveFrom: effectiveFrom,
        ),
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
        return CommandOutcome.failOf(failure ?? CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    if (failure != null) return CommandOutcome.failOf(failure!);
    final updated = (result['subscriptions']! as List<Subscription>).firstWhere(
      (Subscription s) => s.id == subscriptionId,
      orElse: () => _emptySubscription,
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'subscription': updated.toMap(),
    });
  }

  /// 启用 / 暂停一项订阅（暂停期间不生成待确认账单；已生成的待确认账单保留，
  /// 仍可确认入账——暂停只停**新生成**，不停用户已看到的账单）。
  Future<CommandOutcome> setSubscriptionActive(
    String subscriptionId, {
    required bool active,
    Subscription? expectedSubscription,
  }) async {
    if (subscriptionId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var changed = false;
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
      if (expectedSubscription != null &&
          !sameRaw(before.toMap(), expectedSubscription.toMap())) {
        changed = true;
        return null;
      }
      if (before.active == active) {
        // 无变化 → 原样返回（仍写回同一份内容，与习惯 checkIn 的 no-op 同口径）。
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final updated = Subscription.withRule(
        id: before.id,
        active: active,
        createdAt: before.createdAt,
        rule: before,
        history: before.history,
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
    if (changed) return CommandOutcome.failOf(errLedgerPreviewChanged);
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

  /// 补齐指定月份的待确认账单。周订阅按扣款日去重，其他周期按月去重。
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
    List<PendingBill> missing(
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final plan = SubscriptionBillingPlan(bills);
      final now = coreNow().millisecondsSinceEpoch;
      return [
        for (final subscription in subscriptions)
          if (subscription.active)
            ...plan
                .month(
                  subscription,
                  monthKey,
                  createdAt: now,
                  through: todayIso,
                )
                .missing,
      ];
    }

    if (missing(snapshot.subscriptions, snapshot.bills).isEmpty) {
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
      final fresh = missing(subscriptions, bills);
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
        if ((before.ledgerEntryId ?? '').isNotEmpty || ledgerEntryId == null) {
          return (budgets: budgets, subscriptions: subscriptions, bills: bills);
        }
        // 老账单可能没有支出编号。用户核对后只补齐关联。
      } else if (!before.isPending) {
        // 已忽略的账单不可再确认（用户已明确说「这笔不记」）。
        return null;
      }
      final confirmed = PendingBill(
        id: before.id,
        subscriptionId: before.subscriptionId,
        categoryId: before.categoryId,
        subscriptionName: before.subscriptionName,
        subscriptionStartMonth: before.subscriptionStartMonth,
        monthKey: before.monthKey,
        dueDateKey: before.dueDateKey,
        amountCents: before.amountCents,
        status: 'confirmed',
        createdAt: before.createdAt,
        ledgerEntryId: ledgerEntryId ?? before.ledgerEntryId,
        confirmedAt: before.confirmedAt ?? coreNow().millisecondsSinceEpoch,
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

  /// 延后一条待确认账单（pending → deferred；重复延后幂等）。
  ///
  /// 已确认 / 已忽略的账单不能倒退 → [errBillNotPending]，调用方刷新真实状态。
  Future<CommandOutcome> deferBill(String billId) =>
      _shiftBill(billId, from: 'pending', to: 'deferred');

  /// 恢复一条已延后账单（deferred → pending；重复恢复幂等）。
  Future<CommandOutcome> restoreBill(String billId) =>
      _shiftBill(billId, from: 'deferred', to: 'pending');

  /// 核对时已在共享写队列内确认关联支出不存在。按用户选择撤销本期确认。
  Future<CommandOutcome> dismissMissingBill(String billId) =>
      _shiftBill(billId, from: 'confirmed', to: 'dismissed');

  Future<CommandOutcome> _shiftBill(
    String billId, {
    required String from,
    required String to,
  }) async {
    if (billId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var unchanged = false;
    var notAllowed = false;
    final result = await store.mutate((
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    ) {
      final idx = bills.indexWhere((PendingBill b) => b.id == billId);
      if (idx < 0) return null;
      final before = bills[idx];
      if (before.status == to) {
        unchanged = true;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      if (before.status != from) {
        notAllowed = true;
        return (budgets: budgets, subscriptions: subscriptions, bills: bills);
      }
      final shifted = PendingBill(
        id: before.id,
        subscriptionId: before.subscriptionId,
        categoryId: before.categoryId,
        subscriptionName: before.subscriptionName,
        subscriptionStartMonth: before.subscriptionStartMonth,
        monthKey: before.monthKey,
        dueDateKey: before.dueDateKey,
        amountCents: before.amountCents,
        status: to,
        createdAt: before.createdAt,
        ledgerEntryId: to == 'dismissed' ? null : before.ledgerEntryId,
        confirmedAt: to == 'dismissed' ? null : before.confirmedAt,
      );
      return (
        budgets: budgets,
        subscriptions: subscriptions,
        bills: <PendingBill>[
          ...bills.sublist(0, idx),
          shifted,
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
    if (notAllowed) return CommandOutcome.failOf(errBillNotPending);
    final bill = (result['bills']! as List<PendingBill>).firstWhere(
      (PendingBill b) => b.id == billId,
      orElse: () => _emptyBill,
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'bill': bill.toMap(),
      'unchanged': unchanged,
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
        categoryId: before.categoryId,
        subscriptionName: before.subscriptionName,
        subscriptionStartMonth: before.subscriptionStartMonth,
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

/// 新周期是否与既有预算的日期区间重叠（**同周期键不算**——同键 = 覆盖，
/// 覆盖判定先于重叠判定）。
///
/// 既有条目的周期解析不出来（读侧本应已判损坏）→ 跳过，不替用户猜一条区间。
bool hasOverlappingBudget(
  List<MonthlyBudget> budgets, {
  required String periodKey,
  required String rangeStart,
  required String rangeEnd,
}) {
  for (final budget in budgets) {
    if (budget.monthKey == periodKey) continue;
    final range = budgetRangeOf(
      periodType: budget.periodType,
      monthKey: budget.monthKey,
      periodStart: budget.periodStart,
      periodEnd: budget.periodEnd,
    );
    if (range == null) continue;
    if (budgetRangesOverlap(
      startA: rangeStart,
      endA: rangeEnd,
      startB: range.start,
      endB: range.end,
    )) {
      return true;
    }
  }
  return false;
}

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

/// 空订阅（`firstWhere` 的兜底形状）。
const Subscription _emptySubscription = Subscription(
  id: '',
  name: '',
  amountCents: 0,
  categoryId: '',
  period: '',
  dayOfMonth: 0,
  startMonthKey: '',
  active: false,
  createdAt: 0,
);

/// 原因码：月份不是合法的 YYYY-MM 真实月份。
const String errBudgetMonthInvalid = 'budget_month_invalid';

/// 原因码：预算金额越界（0.01–9,999,999.99 元之外）。
const String errBudgetAmountInvalid = 'budget_amount_invalid';

/// 原因码：预算周期类型集外（只认 `month` 自然月 / `custom` 自定义周期）。
const String errBudgetPeriodTypeInvalid = 'budget_period_type_invalid';

/// 原因码：自定义周期起止缺失 / 不是真实日期 / 起晚于止。
const String errBudgetPeriodInvalid = 'budget_period_invalid';

/// 原因码：该周期与既有预算的日期区间重叠（同一时刻至多一条生效）。
const String errBudgetPeriodOverlap = 'budget_period_overlap';

/// 预览后同周期总额或选中的订阅被改动。
const String errLedgerPreviewChanged = 'ledger_preview_changed';

/// 原因码：订阅名空白。
const String errSubscriptionNameEmpty = 'subscription_name_empty';

/// 原因码：订阅名含换行（单行约束）。
const String errSubscriptionNameMultiline = 'subscription_name_multiline';

/// 原因码：订阅名超 30 码点。
const String errSubscriptionNameTooLong = 'subscription_name_too_long';

/// 原因码：订阅金额越界（0.01–9,999,999.99 元之外）。
const String errSubscriptionAmountInvalid = 'subscription_amount_invalid';

/// 编辑弹窗跨日后，须重新核对出账预览。
const String errSubscriptionPreviewExpired = 'subscription_preview_expired';

/// 原因码：订阅分类不是固定 16 类中的支出类。
const String errSubscriptionCategoryInvalid = 'subscription_category_invalid';

/// 原因码：订阅周期集外（只认 monthly / quarterly / yearly / weekly）。
const String errSubscriptionPeriodInvalid = 'subscription_period_invalid';

/// 原因码：订阅首次扣款月不是合法的 `YYYY-MM` 真实月份。
const String errSubscriptionStartMonthInvalid =
    'subscription_start_month_invalid';

/// 原因码：订阅扣款日越界（1–31 之外）。
const String errSubscriptionDayInvalid = 'subscription_day_invalid';

/// 原因码：周订阅的首期到期日不是真实日期（`YYYY-MM-DD`）。
const String errSubscriptionFirstDueDateInvalid =
    'subscription_first_due_date_invalid';

/// 原因码：账单已不在待确认 / 已延后里（已确认、已忽略或被删），不能倒退。
const String errBillNotPending = 'bill_not_pending';

/// `addSubscription` 返回的 `otherStartMonthKeys` 非空时的**唯一披露文案**。
///
/// ⚠️ **两个生产调用点必须共用本函数**：对话工具 `ledger.subscription.add` 的
/// 成功卡（disclosures）与数据中心卡片的「登记订阅」弹层（卡片提示行）——
/// 同一命令的两个入口对同一风险同一口径（否则一个披露、一个静默，见 C11）。
/// 语义：改锚是合法操作，但旧锚那条会留在库里（对话没有订阅修改工具），
/// 所以如实说「另记了一条」并给出唯一出路「先删了重登，或在卡片里编辑」。
///
/// 返回空串 = 没有需要披露的旧锚（调用方不展示任何东西）。
String ledgerOtherStartMonthDisclosure(Iterable<String> otherStartMonthKeys) {
  final keys = otherStartMonthKeys.toSet().toList();
  if (keys.isEmpty) return '';
  return '已有同名同额同周期同扣款日的订阅（首次扣款 ${keys.join('、')}），'
      '这次按新的首次扣款月另记了一条；要改原来那条，请先删了重登，'
      '或在「预算与订阅」卡片里编辑。';
}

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
    case errLedgerPreviewChanged:
      return '记录已变化，请重新核对后再操作。';
    case errBudgetMonthInvalid:
      return '月份要写成 YYYY-MM 这样的真实月份。';
    case errBudgetAmountInvalid:
      return '预算金额要在 0.01 到 9,999,999.99 之间。';
    case errBudgetPeriodTypeInvalid:
      return '预算周期只能是自然月或自定义周期。';
    case errBudgetPeriodInvalid:
      return '自定义周期要填真实的起止日期（YYYY-MM-DD），且开始日期不能晚于结束日期。';
    case errBudgetPeriodOverlap:
      // 如实给出可用出路：同周期键重设 = 覆盖（可改金额/改回该周期）；
      // 换到不重叠的其它周期目前只能先整键清空（没有单条删除入口，见分支
      // 设计文档 §7），清空会连带订阅登记与账单——文案里必须说清楚。
      return '这个周期和已有预算的日期重叠了，同一段时间只能有一条预算。'
          '改这一段的金额就按原周期重设（直接覆盖）；要换别的周期，'
          '目前得先在设置里「清空预算与订阅」再设，'
          '那会连同订阅登记和待确认账单一起清掉。';
    case errSubscriptionNameEmpty:
      return '订阅名称不能是空的。';
    case errSubscriptionNameMultiline:
      return '订阅名称只能写一行。';
    case errSubscriptionNameTooLong:
      return '订阅名称最多 30 个字，这条没记上。';
    case errSubscriptionAmountInvalid:
      return '订阅金额要在 0.01 到 9,999,999.99 之间。';
    case errSubscriptionPreviewExpired:
      return '日期已变，出账预览已更新，请核对后再次保存。';
    case errSubscriptionCategoryInvalid:
      return '订阅入账只记支出，分类要选 16 类里的支出类。';
    case errSubscriptionPeriodInvalid:
      return '周期只能是每月 / 每季度 / 每年 / 每周。';
    case errSubscriptionStartMonthInvalid:
      return '首次扣款月要写成 YYYY-MM 这样的真实月份。';
    case errSubscriptionDayInvalid:
      return '扣款日要写 1 到 31 号。';
    case errSubscriptionFirstDueDateInvalid:
      return '每周订阅要填首次扣款日期（YYYY-MM-DD 真实日期）。';
    case errBillNotPending:
      return '这笔账单已经不在待确认里了（可能已确认、已忽略或被删），刷新后再看。';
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
