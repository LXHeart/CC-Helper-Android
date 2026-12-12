// ============================================================================
// data_center/ledger_budget_card.dart —— 记账页的预算与订阅卡片（P1-3）
// ----------------------------------------------------------------------------
// 位置：数据中心记账列表顶部（筛选区之上），与对话工具同一份数据、同一条
// 命令层、同一套校验（AUX-AC-31 两入口同因）。
//
//
// · **中性呈现、不评价消费**：只显示「预算 / 已支出 / 已用 X%」，
// 不出任何消费评价与建议；
// · **订阅账单绝不静默记账**：待确认账单只由用户点「确认入账」才落库
// （走 `lib/agent/ledger_budget_billing.dart` 的共享确认流）；
// · 写操作只经命令层 / 共享确认流（本文件不开第二条落库路径）。
//
// ⚠️ 例外登记：控制器文件头写「数据中心只读、不提供编辑」——习惯打卡已是
// 先例（详情页可打卡）；本卡的四项写操作（设预算、登记/暂停/删除订阅、
// 确认入账）沿用同一先例：**只改本域、不碰他域**，失败就地显示、不谎报。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/commands/ledger_budget_commands.dart'
    show
        LedgerBudgetCommands,
        errBudgetAmountInvalid,
        errBudgetPeriodRangeInvalid,
        errSubscriptionAmountInvalid,
        errSubscriptionDayInvalid,
        errSubscriptionNameEmpty,
        errSubscriptionNameTooLong,
        errSubscriptionStartMonthInvalid,
        ledgerBudgetReasonText;
import '../agent/data_repositories.dart' show ledgerCategoryName;
import '../agent/domain_models.dart' show RecordSource;
import '../agent/ledger_budget_billing.dart'
    show billConfirmReasonText, confirmSubscriptionBill;
import '../agent/tools/ledger_tools.dart'
    show formatMoney, parseLedgerAmountFen;
import '../agent/tools/ledger_budget_tools.dart' show subscriptionPeriodLabel;
import '../core_logic/ledger/budget.dart'
    show
        budgetIsDateKey,
        budgetIsMonthKey,
        budgetPeriodTypeCustom,
        budgetPeriodTypeMonth,
        budgetPermilleText,
        budgetUsedPermille;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import 'data_center_widgets.dart';

/// 记账列表顶部的预算与订阅卡片。
class LedgerBudgetCard extends ConsumerStatefulWidget {
  /// 构造预算卡片。
  const LedgerBudgetCard({super.key});

  @override
  ConsumerState<LedgerBudgetCard> createState() => _LedgerBudgetCardState();
}

class _LedgerBudgetCardState extends ConsumerState<LedgerBudgetCard> {
  String? _errorText;

  LedgerBudgetCommands get _commands => ref.read(ledgerBudgetCommandsProvider);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(ledgerBudgetProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (read) {
        if (read.failed || read.value == null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              read.error ?? '预算与订阅读取失败',
              key: const Key('ledger-budget-error'),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
          );
        }
        final view = read.value!;
        final permille = view.budgetCents == null
            ? null
            : budgetUsedPermille(
                spentCents: view.spentCents,
                budgetCents: view.budgetCents!,
              );
        // Q1：自定义周期如实显示周期起止（已用数字为整个周期区间的口径）。
        final budgetLabel = view.isCustomPeriod
            ? '周期预算 ${view.periodStart}..${view.periodEnd}'
            : '本月预算';
        final budgetLine = view.budgetCents == null
            ? '本月未设置预算 · 已支出 ${formatMoney(view.spentCents)}'
            : '$budgetLabel ${formatMoney(view.budgetCents!)} · '
                  '已支出 ${formatMoney(view.spentCents)} · '
                  '已用 ${budgetPermilleText(permille)}';
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: DataCenterCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '预算与订阅',
                          style: TextStyle(
                            fontSize: AppFontScale.rowTitle.size,
                            fontWeight: FontWeight.w600,
                            color: tokens.color('text'),
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('ledger-budget-set'),
                        onPressed: () =>
                            _showBudgetDialog(context, view.budgetCents),
                        child: const Text('设置预算'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    budgetLine,
                    key: const Key('ledger-budget-line'),
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      color: tokens.color('text'),
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  if (view.pendingBills.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      '待确认账单（${view.pendingBills.length} 笔）',
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        color: tokens.color('sub'),
                      ),
                    ),
                    for (final bill in view.pendingBills)
                      _billRow(context, tokens, view, bill),
                  ],
                  if (view.subscriptions.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      '订阅（${view.subscriptions.length} 项）',
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        color: tokens.color('sub'),
                      ),
                    ),
                    for (final subscription in view.subscriptions)
                      _subscriptionRow(context, tokens, subscription),
                  ],
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('ledger-subscription-add'),
                    onPressed: () => _showSubscriptionDialog(context),
                    child: const Text('登记订阅'),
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 一条待确认账单行（名称 + 扣款日 + 金额 + 「确认入账」）。
  Widget _billRow(
    BuildContext context,
    AppTokenSet tokens,
    LedgerBudgetView view,
    PendingBill bill,
  ) {
    var name = bill.subscriptionId;
    for (final s in view.subscriptions) {
      if (s.id == bill.subscriptionId) name = s.name;
    }
    return Row(
      children: <Widget>[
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
                '扣款日 ${bill.dueDateKey}',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        Text(
          formatMoney(bill.amountCents),
          style: TextStyle(
            fontSize: AppFontScale.body.size,
            fontWeight: FontWeight.w600,
            color: tokens.color('text'),
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: Key('ledger-bill-confirm-${bill.id}'),
          onPressed: () => _confirmBill(context, bill),
          child: const Text('确认入账'),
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
    return Row(
      children: <Widget>[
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
                '${subscriptionPeriodLabel(subscription.period)} · '
                '每月 ${subscription.dayOfMonth} 号 · '
                '${ledgerCategoryName(subscription.categoryId) ?? ''}',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        Text(
          formatMoney(subscription.amountCents),
          style: TextStyle(
            fontSize: AppFontScale.body.size,
            fontWeight: FontWeight.w600,
            color: tokens.color('text'),
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        Switch(
          key: Key('ledger-subscription-active-${subscription.id}'),
          value: subscription.active,
          onChanged: (bool value) =>
              _setSubscriptionActive(subscription, value),
        ),
        IconButton(
          key: Key('ledger-subscription-delete-${subscription.id}'),
          icon: LineIcon('trash', size: 18, color: tokens.color('sub')),
          tooltip: '删除订阅',
          onPressed: () => _deleteSubscription(context, subscription),
        ),
      ],
    );
  }

  /// 确认一条待确认账单入账（共享确认流；失败就地显示）。
  Future<void> _confirmBill(BuildContext context, PendingBill bill) async {
    final view = ref.read(ledgerBudgetProvider).value?.value;
    if (view == null) {
      setState(() {
        _errorText = '预算与订阅读取失败';
      });
      return;
    }
    final result = await confirmSubscriptionBill(
      ledger: ref.read(ledgerRepositoryProvider),
      commands: _commands,
      billId: bill.id,
      todayIso: view.todayKey,
      source: RecordSource.manual,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() {
        _errorText = billConfirmReasonText(result.reason ?? 'save_failed');
      });
      return;
    }
    setState(() {
      _errorText = null;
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
    final allowed = await showStrongConfirm(
      context,
      title: '要删掉「${subscription.name}」这项订阅吗？',
      scopeLines: const <String>[
        '待确认与已忽略账单一并删。',
        '已经确认入账的历史账目不受影响。',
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
    });
  }

  /// 设置预算弹层（金额按 ledger.add 同口径解析；失败不关弹层、输入保留）。
  Future<void> _showBudgetDialog(
    BuildContext context,
    int? currentCents,
  ) async {
    final view = ref.read(ledgerBudgetProvider).value?.value;
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _BudgetAmountDialog(
        commands: _commands,
        monthKey: view?.monthKey ?? '',
        currentCents: currentCents,
      ),
    );
    if (!mounted) return;
    setState(() {
      _errorText = ok == true ? null : _errorText;
    });
  }

  /// 登记订阅弹层（名称 / 金额 / 周期 / 扣款日 / 首次扣款月；失败不关弹层、
  /// 输入保留）。
  Future<void> _showSubscriptionDialog(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _SubscriptionFormDialog(commands: _commands),
    );
    if (!mounted) return;
    setState(() {
      _errorText = ok == true ? null : _errorText;
    });
  }
}

/// 设置预算的弹层（Q1：自然月 / 自定义周期自选；自有控制器，
/// 退场动画结束后再随 widget 释放）。
class _BudgetAmountDialog extends StatefulWidget {
  /// 构造预算弹层。
  const _BudgetAmountDialog({
    required this.commands,
    required this.monthKey,
    required this.currentCents,
  });

  /// 记账闭环命令层。
  final LedgerBudgetCommands commands;

  /// 要设置的月份（`YYYY-MM`；自然月周期使用）。
  final String monthKey;

  /// 当前预算（分；未设置 → null）。
  final int? currentCents;

  @override
  State<_BudgetAmountDialog> createState() => _BudgetAmountDialogState();
}

class _BudgetAmountDialogState extends State<_BudgetAmountDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.currentCents == null
        ? ''
        : (widget.currentCents! / 100).toStringAsFixed(2),
  );
  final TextEditingController _startController = TextEditingController();
  final TextEditingController _endController = TextEditingController();
  String _periodType = budgetPeriodTypeMonth;
  String _errorText = '';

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
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(hintText: '预算金额（元），如 5000'),
            ),
            const SizedBox(height: 8),
            // Q1：周期自选（自然月缺省，行为与旧版一致；custom 起止必填）。
            DropdownButton<String>(
              key: const Key('ledger-budget-period-type'),
              value: _periodType,
              isExpanded: true,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: budgetPeriodTypeMonth, child: Text('自然月')),
                DropdownMenuItem(value: budgetPeriodTypeCustom, child: Text('自定义周期')),
              ],
              onChanged: (String? value) {
                if (value == null) return;
                setState(() {
                  _periodType = value;
                });
              },
            ),
            if (_periodType == budgetPeriodTypeCustom) ...<Widget>[
              TextField(
                key: const Key('ledger-budget-period-start'),
                controller: _startController,
                decoration: const InputDecoration(
                  hintText: '周期开始 YYYY-MM-DD，如 2026-12-25',
                ),
              ),
              TextField(
                key: const Key('ledger-budget-period-end'),
                controller: _endController,
                decoration: const InputDecoration(
                  hintText: '周期结束 YYYY-MM-DD，如 2027-01-24',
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
            final isCustom = _periodType == budgetPeriodTypeCustom;
            final start = _startController.text.trim();
            final end = _endController.text.trim();
            if (isCustom &&
                (!budgetIsDateKey(start) ||
                    !budgetIsDateKey(end) ||
                    start.compareTo(end) > 0)) {
              // 与命令层同因（缺失 / 格式非法 / start > end 同码），就地
              // 报错不落库、弹层不关、输入保留。
              setState(() {
                _errorText = ledgerBudgetReasonText(errBudgetPeriodRangeInvalid);
              });
              return;
            }
            final outcome = await widget.commands.setBudget(
              monthKey: widget.monthKey,
              amountCents: parsed.fen,
              periodType: _periodType,
              periodStart: start,
              periodEnd: end,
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
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _dayController = TextEditingController();
  final TextEditingController _startMonthController = TextEditingController();
  String _period = 'monthly';
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    _startMonthController.dispose();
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
            TextField(
              key: const Key('ledger-subscription-day'),
              controller: _dayController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '扣款日 1–31，如 15'),
            ),
            TextField(
              key: const Key('ledger-subscription-start-month'),
              controller: _startMonthController,
              decoration: const InputDecoration(
                hintText: '首次扣款月 YYYY-MM，如 2026-02',
              ),
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              key: const Key('ledger-subscription-period'),
              value: _period,
              isExpanded: true,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: 'monthly', child: Text('每月')),
                DropdownMenuItem(value: 'quarterly', child: Text('每季度')),
                DropdownMenuItem(value: 'yearly', child: Text('每年')),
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
          onPressed: () => Navigator.of(context).pop(false),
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
            final day = int.tryParse(_dayController.text.trim());
            if (day == null || day < 1 || day > 31) {
              setState(() {
                _errorText = ledgerBudgetReasonText(errSubscriptionDayInvalid);
              });
              return;
            }
            // Q5 改锚：首次扣款月必填（与工具层同口径校验；缺失 / 非法 →
            // 就地报错不落库、弹层不关、输入保留）。
            final startMonth = _startMonthController.text.trim();
            if (!budgetIsMonthKey(startMonth)) {
              setState(() {
                _errorText = ledgerBudgetReasonText(
                  errSubscriptionStartMonthInvalid,
                );
              });
              return;
            }
            final outcome = await widget.commands.addSubscription(
              name: name,
              amountCents: parsed.fen,
              period: _period,
              dayOfMonth: day,
              startMonthKey: startMonth,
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
