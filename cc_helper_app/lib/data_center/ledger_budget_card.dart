// ============================================================================
// data_center/ledger_budget_card.dart —— 记账页的预算与订阅卡片（P1-3）
// ----------------------------------------------------------------------------
// 入口：数据中心和记账列表的预算按钮，与对话工具同一份数据、同一条
// 命令层、同一套校验（AUX-AC-31 两入口同因）。
//
//
// · **中性呈现、不评价消费**：只显示「预算 / 已支出 / 已用 X%」，
// 不出任何消费评价与建议；自定义周期预算如实显示周期起止；
// · **订阅账单绝不静默记账**：待确认账单只由用户点「确认入账」才落库
// （走 `lib/agent/ledger_budget_billing.dart` 的共享确认流）；
// · 写操作只经命令层 / 共享确认流（本文件不开第二条落库路径）。
//
// ⚠️ 例外登记：控制器文件头写「数据中心只读、不提供编辑」——习惯打卡已是
// 先例（详情页可打卡）；本卡的四项写操作（设预算、登记/暂停/删除订阅、
// 确认入账）沿用同一先例：**只改本域、不碰他域**，失败就地显示、不谎报。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../agent/commands/ledger_budget_commands.dart'
    show
        LedgerBudgetCommands,
        errBudgetAmountInvalid,
        errBudgetPeriodInvalid,
        errSubscriptionAmountInvalid,
        errSubscriptionDayInvalid,
        errSubscriptionFirstDueDateInvalid,
        errSubscriptionNameEmpty,
        errSubscriptionNameTooLong,
        errSubscriptionPreviewExpired,
        errSubscriptionStartMonthInvalid,
        ledgerBudgetReasonText,
        ledgerOtherStartMonthDisclosure;
import '../agent/data_repositories.dart' show ledgerCategoryName;
import '../agent/domain_models.dart' show RecordSource;
import '../agent/ledger_budget_billing.dart'
    show
        BillConfirmResult,
        MissingBillAction,
        billConfirmationInterrupted,
        billConfirmReasonText,
        confirmSubscriptionBill;
import '../agent/subscription_billing_plan.dart';
import '../agent/tools/ledger_tools.dart'
    show formatMoney, parseLedgerAmountFen;
import '../agent/tools/ledger_budget_tools.dart'
    show
        subscriptionDeletionScope,
        billDueDateTag,
        subscriptionIdentityLabel,
        subscriptionPeriodLabel;
import '../core_logic/core/core.dart' show coreToIso, coreToday;
import '../core_logic/ledger/budget.dart'
    show
        budgetCustomPeriodKey,
        budgetIsMonthKey,
        budgetIsWeeklyFirstDueDate,
        budgetPeriodTypeCustom,
        budgetPeriodTypeMonth,
        budgetPermilleText,
        budgetUsedPermille;
import '../core_logic/ledger/ledger.dart'
    show ledgerCategoriesFor, ledgerTypeExpense;
import '../island/island_page.dart' show IslandRoute;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart' show DataCenterModule;
import 'data_center_widgets.dart';
import 'module_detail_page.dart' show ModuleDetailPage;

/// 预算与订阅页。
class LedgerBudgetCard extends ConsumerStatefulWidget {
  /// 构造预算卡片。
  const LedgerBudgetCard({super.key});

  @override
  ConsumerState<LedgerBudgetCard> createState() => _LedgerBudgetCardState();
}

class _LedgerBudgetCardState extends ConsumerState<LedgerBudgetCard>
    with WidgetsBindingObserver {
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _refresh,
    );
  }

  void _refresh() {
    ref.invalidate(ledgerBudgetProvider);
    _scheduleRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  String? _errorText;

  /// 登记订阅后的**如实提示**（不是错误）：另建了一条同名同额同周期同扣款日、
  /// 只是首次扣款月不同的订阅时，弹层关掉也要把这句留在卡片上（C11：
  /// 对话工具成功卡披露同一句，两入口同口径）。
  String? _noticeText;

  LedgerBudgetCommands get _commands => ref.read(ledgerBudgetCommandsProvider);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(ledgerBudgetProvider);
    return async.when(
      loading: () => const SizedBox(
        height: 128,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => _retryButton('预算与订阅读取失败'),
      data: (read) {
        if (read.failed || read.value == null) {
          return _retryButton(read.error ?? '预算与订阅读取失败');
        }
        final view = read.value!;
        final budget = view.budgetCents;
        final byId = {
          for (final subscription in view.subscriptions)
            subscription.id: subscription,
        };
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: DataCenterCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _budgetLineOf(view),
                        key: const Key('ledger-budget-line'),
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          color: tokens.color('text'),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (budget != null && budget > 0) ...[
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: (view.spentCents / budget).clamp(0.0, 1.0),
                          color: tokens.color('green'),
                          backgroundColor: tokens.color('block'),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Expanded(child: Text('预算剩余')),
                            Expanded(
                              child: Text(
                                formatMoney(budget - view.spentCents),
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (view.monthPeriods.length >
                              (budget == null ? 0 : 1))
                            TextButton(
                              style: recordActionStyle(tokens),
                              onPressed: () => _showPeriods(context, view),
                              child: const Text('查看本月预算'),
                            ),
                          TextButton(
                            style: recordActionStyle(tokens),
                            key: const Key('ledger-budget-set'),
                            onPressed: () => _showBudgetDialog(context, view),
                            child: const Text('设置预算'),
                          ),
                          TextButton(
                            style: recordActionStyle(tokens),
                            key: const Key('ledger-subscription-add'),
                            onPressed: () => _showSubscriptionDialog(context),
                            child: const Text('登记订阅'),
                          ),
                        ],
                      ),
                      if (_errorText != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _errorText!,
                          key: const Key('ledger-budget-error-text'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            color: tokens.color('danger'),
                          ),
                        ),
                      ],
                      if (_noticeText != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _noticeText!,
                          key: const Key('ledger-subscription-notice'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            color: tokens.color('sub'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (view.missingEntryBills.isNotEmpty)
              _section(
                '待核对账单（${view.missingEntryBills.length} 笔）',
                view.missingEntryBills,
                (bill) => _billRow(context, tokens, byId[bill.subscriptionId], bill, entryId: null),
              ),
            if (view.pendingBills.isNotEmpty)
              _section(
                '待确认账单（${view.pendingBills.length} 笔）',
                view.pendingBills,
                (bill) => _billRow(
                  context,
                  tokens,
                  byId[bill.subscriptionId],
                  bill,
                  entryId: view.postedEntries[bill.id],
                ),
              ),
            if (view.deferredBills.isNotEmpty)
              _section(
                '已延后（${view.deferredBills.length} 笔）',
                view.deferredBills,
                (bill) => _billRow(
                  context,
                  tokens,
                  byId[bill.subscriptionId],
                  bill,
                  entryId: view.postedEntries[bill.id],
                  deferred: true,
                ),
                titleKey: const Key('ledger-deferred-title'),
              ),
            if (view.subscriptions.isNotEmpty)
              _section(
                '订阅（${view.subscriptions.length} 项）',
                view.subscriptions,
                (subscription) =>
                    _subscriptionRow(context, tokens, subscription),
              ),
          ],
        );
      },
    );
  }

  Widget _retryButton(String message) => Center(
    child: TextButton(
      key: const Key('ledger-budget-error'),
      onPressed: _refresh,
      child: Text('$message，点击重试'),
    ),
  );

  Widget _section<T>(
    String title,
    List<T> records,
    Widget Function(T) row, {
    Key? titleKey,
  }) {
    return SliverList.builder(
      itemCount: records.length + 1,
      itemBuilder: (_, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(title, key: titleKey),
          );
        }
        return DataCenterCard(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: row(records[index - 1]),
          ),
        );
      },
    );
  }

  Future<void> _showPeriods(
    BuildContext context,
    LedgerBudgetView view,
  ) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('本月预算'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final period in view.monthPeriods)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '周期 ${period.budget.periodStart} 至 ${period.budget.periodEnd}\n'
                '${_usage(period.budget.amountCents, period.spentCents)}',
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  String _usage(int budget, int spent) {
    final used = budgetUsedPermille(spentCents: spent, budgetCents: budget);
    return '预算 ${formatMoney(budget)} · 已支出 ${formatMoney(spent)} · 已用 ${budgetPermilleText(used)}';
  }

  String _budgetLineOf(LedgerBudgetView view) {
    final budget = view.budgetCents;
    if (budget == null) {
      if (view.monthPeriods.isNotEmpty) {
        return '今天没有适用预算 · 本月已支出 ${formatMoney(view.spentCents)}';
      }
      return '本月未设置预算 · 已支出 ${formatMoney(view.spentCents)}';
    }
    final usage = _usage(budget, view.spentCents);
    if (view.budgetPeriodType == budgetPeriodTypeCustom) {
      return '周期 ${view.budgetPeriodStart} 至 ${view.budgetPeriodEnd} · $usage';
    }
    return '本月$usage';
  }

  /// 一条待确认账单行（名称 + 扣款日 + 金额 + 「确认入账」）。
  Widget _billRow(
    BuildContext context,
    AppTokenSet tokens,
    Subscription? subscription,
    PendingBill bill, {
    required String? entryId,
    bool deferred = false,
  }) {
    final rule = subscription?.ruleOn(bill.dueDateKey) ?? subscription;
    final name = bill.subscriptionName.isEmpty
        ? rule?.name ?? bill.subscriptionId
        : bill.subscriptionName;
    final startMonthKey = bill.subscriptionStartMonth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      color: tokens.color('text'),
                    ),
                  ),
                  Text(
                    // 两条「同名同额同周期同扣款日、只有锚不同」的订阅在同月各有一张
                    // 账单，卡上只差锚点 → 账单行也带出首次扣款月（与工具卡同口径）。
                    '扣款日 ${billDueDateTag(bill.dueDateKey, startMonthKey)}',
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Text(
                formatMoney(bill.amountCents),
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (bill.isConfirmed) const Text('账单已确认，但找不到关联支出。'),
        if (entryId != null) const Text('支出已入账，账单确认未完成。'),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (entryId != null)
              TextButton(
                key: Key('ledger-bill-view-${bill.id}'),
                onPressed: () => Navigator.of(context).push(
                  IslandRoute<void>(
                    builder: (_) => ModuleDetailPage(
                      module: DataCenterModule.ledger,
                      id: entryId,
                    ),
                  ),
                ),
                child: const Text('查看账目'),
              ),
            if (bill.isConfirmed) ...[
              TextButton(
                onPressed: () => _confirmBill(context, bill, repair: MissingBillAction.dismiss),
                child: const Text('撤销确认'),
              ),
              TextButton(
                onPressed: () => _confirmBill(context, bill, repair: MissingBillAction.repost),
                child: const Text('重新入账'),
              ),
            ] else if (deferred)
              TextButton(
                key: Key('ledger-bill-restore-${bill.id}'),
                onPressed: () => _restoreBill(bill),
                child: const Text('恢复'),
              )
            else ...<Widget>[
              if (entryId == null)
                TextButton(
                  key: Key('ledger-bill-defer-${bill.id}'),
                  onPressed: () => _deferBill(bill),
                  child: const Text('稍后处理'),
                ),
              TextButton(
                key: Key('ledger-bill-confirm-${bill.id}'),
                onPressed: () => _confirmBill(context, bill),
                child: Text(entryId == null ? '确认入账' : '继续确认'),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// 一项订阅行（名称 + 周期/扣款日 + 金额 + 启用开关 + 删除）。
  Widget _subscriptionRow(
    BuildContext context,
    AppTokenSet tokens,
    Subscription subscription,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    subscription.name,
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      color: tokens.color('text'),
                    ),
                  ),
                  Text(
                    // 与工具卡的订阅行 / 删除候选行同口径（单点拼法，避免两处漂移）。
                    '${subscriptionIdentityLabel(subscription)} · '
                    '${ledgerCategoryName(subscription.categoryId) ?? ''}',
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Text(
                formatMoney(subscription.amountCents),
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Switch(
              key: Key('ledger-subscription-active-${subscription.id}'),
              value: subscription.active,
              onChanged: (bool value) =>
                  _setSubscriptionActive(subscription, value),
            ),
            IconButton(
              key: Key('ledger-subscription-edit-${subscription.id}'),
              icon: LineIcon('edit', size: 18, color: tokens.color('sub')),
              tooltip: '编辑订阅',
              onPressed: () => _editSubscription(context, subscription),
            ),
            IconButton(
              key: Key('ledger-subscription-delete-${subscription.id}'),
              icon: LineIcon('trash', size: 18, color: tokens.color('sub')),
              tooltip: '删除订阅',
              onPressed: () => _deleteSubscription(context, subscription),
            ),
          ],
        ),
      ],
    );
  }

  /// 确认一条待确认账单入账（共享确认流；失败就地显示）。
  Future<void> _confirmBill(BuildContext context, PendingBill bill, {MissingBillAction? repair}) async {
    if (repair != null) {
      final repost = repair == MissingBillAction.repost;
      final allowed = await showStrongConfirm(
        context,
        title: repost ? '重新记录这笔支出？' : '撤销本期账单确认？',
        scopeLines: [
          '${bill.dueDateKey} · ${bill.subscriptionName} · ${formatMoney(bill.amountCents)}',
          repost
            ? '将按账单原金额补记支出，不恢复删除前的手动修改。请先核对是否已另行记账。'
            : '本期账单将标为已忽略，不新增支出，也不修改其他账目。',
        ],
        confirmLabel: repost ? '确认补记' : '确认忽略本期',
      );
      if (!mounted || !allowed) return;
    }
    final view = ref.read(ledgerBudgetProvider).value?.value;
    if (view == null) {
      setState(() {
        _errorText = '预算与订阅读取失败';
      });
      return;
    }
    BillConfirmResult result;
    try {
      result = await confirmSubscriptionBill(
        ledger: ref.read(ledgerRepositoryProvider),
        commands: _commands,
        billId: bill.id,
        todayIso: view.todayKey,
        source: RecordSource.manual,
        repair: repair == null ? null : (bill: bill, action: repair),
      );
    } on Object {
      if (mounted) setState(() => _errorText = '入账未完成，请重试。');
      return;
    }
    if (!mounted) return;
    if (repair != null) ref.invalidate(ledgerBudgetProvider);
    if (!result.ok) {
      setState(() {
        _errorText = result.ledgerEntryId == null
            ? billConfirmReasonText(result.reason ?? 'save_failed')
            : billConfirmationInterrupted;
      });
      return;
    }
    setState(() {
      _errorText = null;
    });
  }

  /// 延后一条待确认账单（仍在卡上，可手动恢复）。
  Future<void> _deferBill(PendingBill bill) async {
    final outcome = await _commands.deferBill(bill.id);
    if (!mounted) return;
    setState(() {
      _errorText = outcome.ok ? null : ledgerBudgetReasonText(outcome.reason);
    });
  }

  /// 恢复一条已延后账单。
  Future<void> _restoreBill(PendingBill bill) async {
    final outcome = await _commands.restoreBill(bill.id);
    if (!mounted) return;
    setState(() {
      _errorText = outcome.ok ? null : ledgerBudgetReasonText(outcome.reason);
    });
  }

  /// 编辑时读取全部状态的账单，已确认、已忽略的账单也参与去重。
  Future<void> _editSubscription(
    BuildContext context,
    Subscription subscription,
  ) async {
    final snapshot = await _commands.store.loadState();
    if (!context.mounted) return;
    final current = snapshot.subscriptions
        .where((s) => s.id == subscription.id)
        .firstOrNull;
    if (current == null) {
      setState(() => _errorText = '未能读取订阅，请刷新后重试。');
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext _) => _SubscriptionEditDialog(
        commands: _commands,
        subscription: current,
        plan: SubscriptionBillingPlan(snapshot.bills),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() {
      _errorText = null;
      _noticeText = null;
    });
  }

  /// 启用 / 暂停一项订阅（失败就地显示）。
  Future<void> _setSubscriptionActive(
    Subscription subscription,
    bool active,
  ) async {
    final outcome = await _commands.setSubscriptionActive(
      subscription.id,
      active: active,
    );
    if (!mounted) return;
    setState(() {
      _errorText = outcome.ok ? null : ledgerBudgetReasonText(outcome.reason);
    });
  }

  /// 删除一项订阅（强确认；已确认入账的历史账目不受影响）。
  Future<void> _deleteSubscription(
    BuildContext context,
    Subscription subscription,
  ) async {
    final snapshot = await _commands.store.loadState();
    if (!context.mounted) return;
    if (snapshot.state != 'ok') {
      setState(() => _errorText = '预算与订阅读取失败');
      return;
    }
    final allowed = await showStrongConfirm(
      context,
      title: '要删掉「${subscription.name}」这项订阅吗？',
      scopeLines: <String>[
        // 删除不可撤销：弹层把「周期 · 扣款日 · 首次扣款」也列出来，用户才能
        // 核对即将删的是哪一条锚（与聊天工具确认单同口径的事实在此以范围行呈现）。
        subscriptionIdentityLabel(subscription),
        subscriptionDeletionScope(snapshot.bills, subscription.id),
        '此操作不可撤销。',
      ],
      confirmLabel: '删除这项订阅',
      confirmButtonKey: Key(
        'ledger-subscription-delete-confirm-${subscription.id}',
      ),
    );
    if (allowed != true || !mounted) return;
    final outcome = await _commands.deleteSubscription(subscription.id);
    if (!mounted) return;
    setState(() {
      _errorText = outcome.ok ? null : ledgerBudgetReasonText(outcome.reason);
      if (outcome.ok) {
        // 删掉的可能是「已被披露的那条旧锚」→ 上一条「已有…」不再必然成立，
        // 一并清掉，不让卡片留一句可能已过期的话。
        _noticeText = null;
      }
    });
  }

  /// 设置预算弹层（金额按 ledger.add 同口径解析；失败不关弹层、输入保留）。
  Future<void> _showBudgetDialog(
    BuildContext context,
    LedgerBudgetView? view,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _BudgetAmountDialog(
        commands: _commands,
        monthKey: view?.monthKey ?? '',
        currentCents: view?.budgetCents,
        currentPeriodType: view?.budgetPeriodType ?? budgetPeriodTypeMonth,
        currentPeriodStart: view?.budgetPeriodStart ?? '',
        currentPeriodEnd: view?.budgetPeriodEnd ?? '',
      ),
    );
    if (!mounted) return;
    setState(() {
      _errorText = ok == true ? null : _errorText;
    });
  }

  /// 登记订阅弹层（名称 / 金额 / 首次扣款月 / 周期 / 扣款日；失败不关
  /// 弹层、输入保留）。
  ///
  /// 弹层回传：`null` = 取消（原提示保留）；空串 = 登记成功且无需披露；
  /// 非空串 = 登记成功、且有旧锚那条仍在（提示行照原样显示，C11）。
  Future<void> _showSubscriptionDialog(BuildContext context) async {
    final notice = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _SubscriptionFormDialog(commands: _commands),
    );
    if (!mounted) return;
    if (notice == null) return;
    setState(() {
      _errorText = null;
      _noticeText = notice.isEmpty ? null : notice;
    });
  }
}

/// 设置预算的弹层（自有控制器，退场动画结束后再随 widget 释放）。
///
/// 周期二选一：自然月（默认，沿用当月）或自定义周期（起止日期由用户填，
/// 起止缺失 / 非法 / 起晚于止 → 就地拦截、不落库）。
class _BudgetAmountDialog extends StatefulWidget {
  /// 构造预算弹层。
  const _BudgetAmountDialog({
    required this.commands,
    required this.monthKey,
    required this.currentCents,
    required this.currentPeriodType,
    required this.currentPeriodStart,
    required this.currentPeriodEnd,
  });

  /// 记账闭环命令层。
  final LedgerBudgetCommands commands;

  /// 要设置的自然月（`YYYY-MM`；选自定义周期时不参与判定）。
  final String monthKey;

  /// 当前预算（分；未设置 → null）。
  final int? currentCents;

  /// 当前预算的周期类型（`month` / `custom`）。
  final String currentPeriodType;

  /// 当前自定义周期的开始日期（自然月时为空串）。
  final String currentPeriodStart;

  /// 当前自定义周期的结束日期（自然月时为空串）。
  final String currentPeriodEnd;

  @override
  State<_BudgetAmountDialog> createState() => _BudgetAmountDialogState();
}

class _BudgetAmountDialogState extends State<_BudgetAmountDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.currentCents == null
        ? ''
        : (widget.currentCents! / 100).toStringAsFixed(2),
  );
  late final TextEditingController _startController = TextEditingController(
    text: widget.currentPeriodStart,
  );
  late final TextEditingController _endController = TextEditingController(
    text: widget.currentPeriodEnd,
  );
  late String _periodType;
  String _errorText = '';

  @override
  void initState() {
    super.initState();
    _periodType = widget.currentPeriodType == budgetPeriodTypeCustom
        ? budgetPeriodTypeCustom
        : budgetPeriodTypeMonth;
  }

  @override
  void dispose() {
    _controller.dispose();
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final custom = _periodType == budgetPeriodTypeCustom;
    return AlertDialog(
      title: const Text('设置预算'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('ledger-budget-amount'),
              controller: _controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(hintText: '预算金额（元），如 5000'),
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              key: const Key('ledger-budget-period-type'),
              value: _periodType,
              isExpanded: true,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(
                  value: budgetPeriodTypeMonth,
                  child: Text('自然月'),
                ),
                DropdownMenuItem(
                  value: budgetPeriodTypeCustom,
                  child: Text('自定义周期'),
                ),
              ],
              onChanged: (String? value) {
                if (value == null) return;
                setState(() {
                  _periodType = value;
                });
              },
            ),
            if (custom) ...<Widget>[
              TextField(
                key: const Key('ledger-budget-period-start'),
                controller: _startController,
                decoration: const InputDecoration(
                  hintText: '开始日期（YYYY-MM-DD），如 2026-11-20',
                ),
              ),
              TextField(
                key: const Key('ledger-budget-period-end'),
                controller: _endController,
                decoration: const InputDecoration(
                  hintText: '结束日期（YYYY-MM-DD），如 2026-12-20',
                ),
              ),
            ],
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(_errorText, style: TextStyle(color: tokens.color('danger'))),
            ],
            const SizedBox(height: 8),
            const Text('预算只作提示用，不作消费评价。'),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('ledger-budget-save'),
          onPressed: () async {
            final parsed = parseLedgerAmountFen(_controller.text.trim());
            if (!parsed.isOk) {
              setState(() {
                _errorText = ledgerBudgetReasonText(errBudgetAmountInvalid);
              });
              return;
            }
            var periodStart = '';
            var periodEnd = '';
            if (custom) {
              periodStart = _startController.text.trim();
              periodEnd = _endController.text.trim();
              // 起止必填 + 真实日期 + 起不晚于止（与命令层同因）。
              if (budgetCustomPeriodKey(
                periodStart: periodStart,
                periodEnd: periodEnd,
              ).isEmpty) {
                setState(() {
                  _errorText = ledgerBudgetReasonText(errBudgetPeriodInvalid);
                });
                return;
              }
            }
            final outcome = await widget.commands.setBudget(
              amountCents: parsed.fen,
              monthKey: custom ? '' : widget.monthKey,
              periodType: _periodType,
              periodStart: periodStart,
              periodEnd: periodEnd,
            );
            if (!outcome.ok) {
              setState(() {
                _errorText = ledgerBudgetReasonText(outcome.reason);
              });
              return;
            }
            if (context.mounted) {
              Navigator.of(context).pop(true);
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 登记订阅的弹层（自有控制器，退场动画结束后再随 widget 释放）。
class _SubscriptionFormDialog extends StatefulWidget {
  /// 构造登记订阅弹层。
  const _SubscriptionFormDialog({required this.commands});

  /// 记账闭环命令层。
  final LedgerBudgetCommands commands;

  @override
  State<_SubscriptionFormDialog> createState() =>
      _SubscriptionFormDialogState();
}

class _SubscriptionFormDialogState extends State<_SubscriptionFormDialog> {
  late String _category = 'otherExpense';
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _startMonthController = TextEditingController();
  final TextEditingController _dayController = TextEditingController();
  final TextEditingController _firstDueController = TextEditingController();
  String _period = 'monthly';
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _startMonthController.dispose();
    _dayController.dispose();
    _firstDueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AlertDialog(
      title: const Text('登记订阅'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('ledger-subscription-name'),
              controller: _nameController,
              decoration: const InputDecoration(hintText: '订阅名称，如 视频会员'),
            ),
            TextField(
              key: const Key('ledger-subscription-amount'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(hintText: '每期金额（元），如 25'),
            ),
            if (_period == 'weekly')
              TextField(
                key: const Key('ledger-subscription-first-due'),
                controller: _firstDueController,
                decoration: const InputDecoration(
                  hintText: '首期扣款日期（YYYY-MM-DD），如 2026-12-01',
                ),
              )
            else ...<Widget>[
              TextField(
                key: const Key('ledger-subscription-start-month'),
                controller: _startMonthController,
                decoration: const InputDecoration(
                  hintText: '首次扣款月（YYYY-MM），如 2026-02',
                ),
              ),
              TextField(
                key: const Key('ledger-subscription-day'),
                controller: _dayController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: '扣款日 1–31，如 15'),
              ),
            ],
            const SizedBox(height: 8),
            _categoryPicker(_category, (id) => setState(() => _category = id)),
            DropdownButton<String>(
              key: const Key('ledger-subscription-period'),
              value: _period,
              isExpanded: true,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: 'monthly', child: Text('每月')),
                DropdownMenuItem(value: 'quarterly', child: Text('每季度')),
                DropdownMenuItem(value: 'yearly', child: Text('每年')),
                DropdownMenuItem(value: 'weekly', child: Text('每周')),
              ],
              onChanged: (String? value) {
                if (value == null) return;
                setState(() {
                  _period = value;
                });
              },
            ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(_errorText, style: TextStyle(color: tokens.color('danger'))),
            ],
            const SizedBox(height: 8),
            const Text('到扣款日会生成一条待确认账单，由你确认才入账，不会自动记账。'),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('ledger-subscription-save'),
          onPressed: () async {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() {
                _errorText = ledgerBudgetReasonText(errSubscriptionNameEmpty);
              });
              return;
            }
            if (name.runes.length > 30) {
              setState(() {
                _errorText = ledgerBudgetReasonText(errSubscriptionNameTooLong);
              });
              return;
            }
            final parsed = parseLedgerAmountFen(_amountController.text.trim());
            if (!parsed.isOk) {
              setState(() {
                _errorText = ledgerBudgetReasonText(
                  errSubscriptionAmountInvalid,
                );
              });
              return;
            }
            final weekly = _period == 'weekly';
            var startMonthKey = '';
            var day = 0;
            var firstDueDate = '';
            if (weekly) {
              firstDueDate = _firstDueController.text.trim();
              if (!budgetIsWeeklyFirstDueDate(firstDueDate)) {
                setState(() {
                  _errorText = ledgerBudgetReasonText(
                    errSubscriptionFirstDueDateInvalid,
                  );
                });
                return;
              }
              startMonthKey = firstDueDate.substring(0, 7);
              day = int.parse(firstDueDate.substring(8, 10));
            } else {
              startMonthKey = _startMonthController.text.trim();
              if (!budgetIsMonthKey(startMonthKey)) {
                setState(() {
                  _errorText = ledgerBudgetReasonText(
                    errSubscriptionStartMonthInvalid,
                  );
                });
                return;
              }
              final parsedDay = int.tryParse(_dayController.text.trim());
              if (parsedDay == null || parsedDay < 1 || parsedDay > 31) {
                setState(() {
                  _errorText = ledgerBudgetReasonText(
                    errSubscriptionDayInvalid,
                  );
                });
                return;
              }
              day = parsedDay;
            }
            final outcome = await widget.commands.addSubscription(
              name: name,
              categoryId: _category,
              amountCents: parsed.fen,
              period: _period,
              startMonthKey: startMonthKey,
              dayOfMonth: day,
              firstDueDate: firstDueDate,
            );
            if (!outcome.ok) {
              setState(() {
                _errorText = ledgerBudgetReasonText(outcome.reason);
              });
              return;
            }
            // ⚠️ 命令层实测到的「同名同额同周期同扣款日、首次扣款月不同」的
            //   旧锚（C8 的返回字段）：卡片是同一命令的第二个生产调用点，
            //   不能静默关弹层 → 用与对话工具成功卡**同一句**文案回传（C11）。
            final otherRaw =
                (outcome.data! as Map<String, dynamic>)['otherStartMonthKeys'];
            final otherStartMonthKeys = otherRaw is List
                ? otherRaw.whereType<String>().toList()
                : <String>[];
            if (context.mounted) {
              Navigator.of(context)
                  .pop(ledgerOtherStartMonthDisclosure(otherStartMonthKeys));
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 编辑订阅的弹层（改名称 / 金额 / 周期 / 扣款锚；保存前给新旧金额与下次扣款）。
class _SubscriptionEditDialog extends StatefulWidget {
  /// 构造编辑弹层。
  const _SubscriptionEditDialog({
    required this.commands,
    required this.subscription,
    required this.plan,
  });

  /// 记账闭环命令层。
  final LedgerBudgetCommands commands;

  /// 要编辑的订阅。
  final Subscription subscription;

  /// 保存前推演账单。
  final SubscriptionBillingPlan plan;

  @override
  State<_SubscriptionEditDialog> createState() =>
      _SubscriptionEditDialogState();
}

class _SubscriptionEditDialogState extends State<_SubscriptionEditDialog> {
  final _scroll = ScrollController();
  DateTime _previewDay = coreToday();
  late SubscriptionBillingPlan _plan = widget.plan;
  late String _category = widget.subscription.categoryId;
  late final TextEditingController _name = TextEditingController(
    text: widget.subscription.name,
  );
  late final TextEditingController _amount = TextEditingController(
    text: (widget.subscription.amountCents / 100).toStringAsFixed(2),
  );
  late final TextEditingController _day = TextEditingController(
    text: '${widget.subscription.dayOfMonth}',
  );
  late final TextEditingController _startMonth = TextEditingController(
    text: widget.subscription.startMonthKey,
  );
  late final TextEditingController _firstDue = TextEditingController(
    text: widget.subscription.firstDueDate,
  );
  late String _period = widget.subscription.period;
  String _errorText = '';
  bool _saving = false;

  @override
  void dispose() {
    _scroll.dispose();
    _name.dispose();
    _amount.dispose();
    _day.dispose();
    _startMonth.dispose();
    _firstDue.dispose();
    super.dispose();
  }

  /// 保存前的落点说明：旧金额 → 新金额 · 周期 · 下次扣款日。
  String get _preview {
    final parsed = parseLedgerAmountFen(_amount.text.trim());
    final nextAmount = parsed.isOk ? formatMoney(parsed.fen) : '按输入';
    final weekly = _period == 'weekly';
    final firstDue = _firstDue.text.trim();
    final day = int.tryParse(_day.text.trim()) ?? 0;
    final amount =
        '旧金额 ${formatMoney(widget.subscription.amountCents)} → '
        '新金额 $nextAmount · ${subscriptionPeriodLabel(_period)}';
    if (weekly
        ? !budgetIsWeeklyFirstDueDate(firstDue)
        : !budgetIsMonthKey(_startMonth.text.trim()) || day < 1 || day > 31) {
      return '$amount。请检查首次扣款日期和扣款日。';
    }
    final rule = SubscriptionRule(
      name: _name.text.trim(),
      amountCents: parsed.isOk ? parsed.fen : widget.subscription.amountCents,
      categoryId: _category,
      period: _period,
      startMonthKey: weekly
          ? firstDue.substring(0, 7)
          : _startMonth.text.trim(),
      dayOfMonth: weekly ? int.parse(firstDue.substring(8)) : day,
      firstDueDate: weekly ? firstDue : '',
      effectiveFrom: subscriptionEffectiveDate(_previewDay),
    );
    final plan = _plan.preview(
      widget.subscription.revised(rule),
      coreToIso(_previewDay),
    );
    final next = plan.additions.firstOrNull;
    return [
      '$amount，${rule.effectiveFrom} 生效。',
      if (plan.issued.isNotEmpty) '本月已出 ${plan.issued.join('、')}，原账单不变。',
      if (plan.skipped.isNotEmpty) '同账期已出，跳过 ${plan.skipped.join('、')}。',
      if (!widget.subscription.active)
        '订阅已暂停，恢复前不生成账单。'
      else if (next != null)
        '下次扣款 $next，将新增待确认账单。',
      '已到期但未生成的账单按原规则补出。',
    ].join('\n');
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(
        () => _errorText = ledgerBudgetReasonText(errSubscriptionNameEmpty),
      );
      return;
    }
    final parsed = parseLedgerAmountFen(_amount.text.trim());
    if (!parsed.isOk) {
      setState(
        () => _errorText = ledgerBudgetReasonText(errSubscriptionAmountInvalid),
      );
      return;
    }
    final weekly = _period == 'weekly';
    final firstDueDate = weekly ? _firstDue.text.trim() : '';
    if (weekly && !budgetIsWeeklyFirstDueDate(firstDueDate)) {
      setState(
        () => _errorText = ledgerBudgetReasonText(
          errSubscriptionFirstDueDateInvalid,
        ),
      );
      return;
    }
    final startMonthKey = weekly
        ? firstDueDate.substring(0, 7)
        : _startMonth.text.trim();
    if (!weekly && !budgetIsMonthKey(startMonthKey)) {
      setState(
        () => _errorText = ledgerBudgetReasonText(
          errSubscriptionStartMonthInvalid,
        ),
      );
      return;
    }
    final day = weekly
        ? int.parse(firstDueDate.substring(8, 10))
        : int.tryParse(_day.text.trim()) ?? 0;
    if (!weekly && (day < 1 || day > 31)) {
      setState(
        () => _errorText = ledgerBudgetReasonText(errSubscriptionDayInvalid),
      );
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final outcome = await widget.commands.updateSubscription(
      widget.subscription.id,
      expectedEffectiveFrom: subscriptionEffectiveDate(_previewDay),
      name: name,
      categoryId: _category,
      amountCents: parsed.fen,
      period: _period,
      startMonthKey: weekly ? '' : startMonthKey,
      dayOfMonth: weekly ? 0 : day,
      firstDueDate: weekly ? firstDueDate : '',
    );
    if (!mounted) return;
    if (!outcome.ok) {
      var message = ledgerBudgetReasonText(outcome.reason);
      if (outcome.reason == errSubscriptionPreviewExpired) {
        // 午夜刷新也可能已生成新账单，保留表单输入，用最新账单重算。
        final snapshot = await widget.commands.store.loadState();
        if (!mounted) return;
        if (snapshot.state == 'ok') {
          _previewDay = coreToday();
          _plan = SubscriptionBillingPlan(snapshot.bills);
        } else {
          message = '日期已变，未能更新出账预览，请重试。';
        }
      }
      setState(() {
        _saving = false;
        _errorText = message;
      });
      // 小屏或键盘弹出时也能直接看到变动后的账期与再次确认提示。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final weekly = _period == 'weekly';
    return AlertDialog(
      title: const Text('编辑订阅'),
      content: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('ledger-subscription-edit-name'),
              controller: _name,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: '订阅名称'),
            ),
            TextField(
              key: const Key('ledger-subscription-edit-amount'),
              controller: _amount,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(hintText: '每期金额（元）'),
            ),
            _categoryPicker(_category, (id) => setState(() => _category = id)),
            DropdownButton<String>(
              key: const Key('ledger-subscription-edit-period'),
              value: _period,
              isExpanded: true,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: 'monthly', child: Text('每月')),
                DropdownMenuItem(value: 'quarterly', child: Text('每季度')),
                DropdownMenuItem(value: 'yearly', child: Text('每年')),
                DropdownMenuItem(value: 'weekly', child: Text('每周')),
              ],
              onChanged: (String? value) {
                if (value == null) return;
                setState(() => _period = value);
              },
            ),
            if (weekly)
              TextField(
                key: const Key('ledger-subscription-edit-first-due'),
                controller: _firstDue,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: '首期扣款日期（YYYY-MM-DD）',
                ),
              )
            else ...<Widget>[
              TextField(
                key: const Key('ledger-subscription-edit-day'),
                controller: _day,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: '扣款日 1–31'),
              ),
              TextField(
                key: const Key('ledger-subscription-edit-start-month'),
                controller: _startMonth,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: '首次扣款月（YYYY-MM）'),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              _preview,
              key: const Key('ledger-subscription-edit-preview'),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorText,
                key: const Key('ledger-subscription-edit-error'),
                style: TextStyle(color: tokens.color('danger')),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('ledger-subscription-edit-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

Widget _categoryPicker(String value, ValueChanged<String> onChanged) =>
    DropdownButton<String>(
      key: const Key('ledger-subscription-category'),
      isExpanded: true,
      value: value,
      items: [
        for (final id in ledgerCategoriesFor(ledgerTypeExpense))
          DropdownMenuItem(
            value: id,
            child: Text('分类 · ${ledgerCategoryName(id) ?? id}'),
          ),
      ],
      onChanged: (id) {
        if (id != null) onChanged(id);
      },
    );

/// 从数据中心直接进入预算与订阅。
void openBudgetPage(BuildContext context) {
  Navigator.of(context).push(IslandRoute<void>(builder: (_) => budgetPage));
}

/// 灵动岛和记账列表共用的预算页。
const budgetPage = Scaffold(
  appBar: DataCenterAppBar(title: '预算与订阅'),
  body: SafeArea(child: LedgerBudgetCard()),
);
