// ============================================================================
// chat/widgets/result_card.dart —— 结果卡片组件（结果 / 查询 / 多候选 / 待确认 / kit）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.3（结果卡解剖：卡头行 / 摘要行 / 字段区 /
//       披露行 / 失败态 / 动作行 + 三种变体）、§2.5（确认流卡）
//       + requirements/agent-chat.md §5（CHAT-F06）
//       + requirements/agent-tools.md §9（TOOL-AC-01~25）
//
// 【纪律】
//   · 卡片在流中**占满内容宽**，不用气泡包裹（design-spec §2.3）；
//   · 状态**不得只靠颜色**表意 → 每处都带文字（胶囊文字 / 原因行）；
//   · 禁用态换色**不用 opacity**（V10）；主色实底上的文字使用 `chart-text`；
//   · 字段默认显示 ≤3 行 + 「展开全部字段」（CHAT-AC-18）；
//   · 动作热区 ≥44dp、间距 ≥12dp；**卡片本体不是整卡按钮**（design-spec §4.6）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../agent/cards.dart';
import '../../tokens/app_tokens.dart';
import 'trend_line_chart.dart';

/// 单条结果卡片。
class ResultCard extends StatefulWidget {
  /// 构造结果卡片。
  const ResultCard({
    super.key,
    required this.card,
    this.onAction,
    this.onSelectRow,
    this.selectedRowIndex,
    this.disabledActionIds,
    this.disabledHint,
  });

  /// 卡片 payload（唯一卡片模型）。
  final CardPayload card;

  /// 动作回调（查看 / 修改 / 删除 / 撤销 / 复制 / 确认 / 取消）。
  final void Function(CardAction action)? onAction;

  /// 候选行点选回调（多候选卡）。
  final void Function(int index)? onSelectRow;

  /// 当前选中的候选行（多候选卡）。
  final int? selectedRowIndex;

  /// **置灰**的动作 id 集合（B08-3 · AD-032：超窗的「撤销完成」）。
  ///
  /// 置灰 = `--text-disabled` 文字 + 不可点（§7.3「置灰用 --text-disabled，
  /// 不使用 opacity」）；不传 / 空集 = 全部动作可用。
  final Set<String>? disabledActionIds;

  /// 置灰动作的伴随提示行（如「已超时，可在数据中心编辑这条待办。」）。
  final String? disabledHint;

  /// 某动作是否处于置灰态。
  bool isActionDisabled(CardAction action) =>
      disabledActionIds != null && disabledActionIds!.contains(action.id);

  @override
  State<ResultCard> createState() => _ResultCardState();
}

class _ResultCardState extends State<ResultCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final card = widget.card;
    final accent = _accentOf(card.module);
    final failed = card.status == ToolStatus.failed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: tokens.color('surface'),
          // 卡片圆角使用方向 B 卡片令牌 r-xl。
          borderRadius: BorderRadius.all(tokens.radius('r-xl')),
          border: failed
              ? Border.all(color: tokens.color('line-danger'), width: 1)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _head(context, tokens, accent),
            // 确认卡的问句由确认区呈现（避免与摘要行重复同一句话）。
            if (card.summary.isNotEmpty && card.confirm == null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                card.summary,
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  height: AppFontScale.body.lineHeight,
                  fontWeight: FontWeight.w700,
                  color: tokens.color('text'),
                ),
              ),
            ],
            if (card.confirm != null) ..._confirmBody(context, tokens),
            if (card.rows.isNotEmpty) ..._rows(context, tokens),
            if (card.fields.isNotEmpty) ..._fields(context, tokens),
            // ⚠️ D00d（TOOL-AC-29）：六个月趋势折线图（数据位见 cards.TrendPoint；
            //   逐月完整金额的文字等价物在图内的「逐月金额」展开区）。
            if (card.trend.isNotEmpty) ..._trend(context, tokens),
            if (card.disclosures.isNotEmpty) ..._disclosures(context, tokens),
            if (card.failureReason != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                card.failureReason!,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('danger-deep'),
                ),
              ),
            ],
            if (card.pageHint != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                card.pageHint!,
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  height: AppFontScale.micro.lineHeight,
                  color: tokens.color('text-sub'),
                ),
              ),
            ],
            if (card.actions.isNotEmpty) ..._actions(context, tokens),
          ],
        ),
      ),
    );
  }

  /// 卡头行：模块归属标记、名称与可换行状态胶囊。
  Widget _head(BuildContext context, AppTokenSet tokens, String accent) {
    final card = widget.card;
    final pills = <Widget>[
      if (card.edited)
        _pill(
          tokens,
          '已修改',
          tokens.color('hint'),
          tokens.color('surface-note'),
        ),
      _statusPill(tokens),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        _moduleBadge(tokens, accent),
        const SizedBox(width: AppSpacing.sp2),
        Expanded(
          child: Text(
            _moduleName(card.module),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppFontScale.action.size,
              fontWeight: AppFontScale.action.weight,
              color: tokens.color('text-2'),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sp2),
        Flexible(
          child: Wrap(
            alignment: WrapAlignment.end,
            runAlignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: pills,
          ),
        ),
      ],
    );
  }

  /// 模块身份徽章（24dp；身份色描边与图形）。简报使用无描边品牌徽章。
  Widget _moduleBadge(AppTokenSet tokens, String accent) {
    final isBriefing = accent == 'brand';
    final bgToken = isBriefing ? 'tag-bg' : 'accent-bg-$accent';
    final glyphToken = isBriefing ? 'primary-deep' : 'accent-$accent';
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: tokens.color(bgToken),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
        border: isBriefing
            ? null
            : Border.all(color: tokens.color(glyphToken), width: 1),
      ),
      child: Icon(
        _moduleIcon(widget.card.module),
        size: 14,
        color: tokens.color(glyphToken),
      ),
    );
  }

  /// 状态胶囊（成功 / 失败 / 已取消 / 待确认 / 待补充 / 待选择）。
  Widget _statusPill(AppTokenSet tokens) {
    final card = widget.card;
    final (Color fg, Color bg) = switch (card.status) {
      ToolStatus.ok => (tokens.color('ok'), tokens.color('ok-bg')),
      ToolStatus.failed => (tokens.color('danger'), tokens.color('danger-bg')),
      ToolStatus.cancelled => (
        tokens.color('label-fg'),
        tokens.color('label-bg'),
      ),
      ToolStatus.confirmPending => (
        tokens.color('warn'),
        tokens.color('warn-bg'),
      ),
      ToolStatus.needsInput => (tokens.color('warn'), tokens.color('warn-bg')),
      ToolStatus.candidates => (tokens.color('warn'), tokens.color('warn-bg')),
    };
    return _pill(tokens, card.statusLabel, fg, bg);
  }

  /// 胶囊。
  Widget _pill(AppTokenSet tokens, String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        // ⚠️ **S01-5**：圆角走令牌（r-pill=999）。
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: AppFontScale.micro.weight,
          height: AppFontScale.micro.lineHeight,
          color: fg,
        ),
      ),
    );
  }

  /// 字段区（默认 ≤3 行 + 展开全部字段）。
  ///
  /// ⚠️ **S02-3**：今日简报卡走**专用路径**——四块默认全显、2×2 块阵
  ///   （`--surface-2` 底、12dp 圆角与内边距，§2.4），**不走**通用
  ///   「≤3 行 + 展开」折叠（否则每日首屏的体重块默认不可见）。
  List<Widget> _fields(BuildContext context, AppTokenSet tokens) {
    final card = widget.card;
    if (card.module == CardModule.briefing) return _briefingBlocks(tokens);
    final shown = _expanded ? card.fields : card.fields.take(3).toList();
    final rest = card.fields.length - shown.length;
    return <Widget>[
      const SizedBox(height: 10),
      for (final item in shown) _fieldRow(tokens, item),
      if (rest > 0) _expandButton(context, tokens, '展开全部字段'),
      if (_expanded && card.fields.length > 3)
        _expandButton(context, tokens, '收起字段'),
    ];
  }

  /// 今日简报的 2×2 块阵（§2.4；窄屏 / 大字号放不下时纵排）。
  List<Widget> _briefingBlocks(AppTokenSet tokens) {
    final fields = widget.card.fields;
    return <Widget>[
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          const gap = 8.0;
          // 两列的最小可用宽：低于 280dp（窄屏 / 系统最大字号）→ 纵排单列。
          final twoColumns = constraints.maxWidth >= 280;
          final blockWidth = twoColumns
              ? (constraints.maxWidth - gap) / 2
              : null;
          Widget block(CardField item) => Container(
            width: blockWidth,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tokens.color('surface-2'),
              // ⚠️ **S01-5**：12dp 圆角 = r-sm 令牌（§2.4）。
              borderRadius: BorderRadius.all(tokens.radius('r-sm')),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.label,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    fontWeight: FontWeight.w500,
                    height: AppFontScale.micro.lineHeight,
                    color: tokens.color('text-sub'),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.value,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    fontWeight: AppFontScale.micro.weight,
                    height: AppFontScale.micro.lineHeight,
                    color: tokens.color('text'),
                  ),
                ),
              ],
            ),
          );
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: <Widget>[for (final item in fields) block(item)],
          );
        },
      ),
    ];
  }

  /// 字段行（label 左 / value 右；数值 tabular）。
  Widget _fieldRow(AppTokenSet tokens, CardField item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              item.label,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('text-sub'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              item.value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('text'),
                fontFeatures: item.numeric
                    ? const <FontFeature>[FontFeature.tabularFigures()]
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 展开 / 收起按钮。
  Widget _expandButton(BuildContext context, AppTokenSet tokens, String label) {
    return InkWell(
      key: const Key('card-expand-fields'),
      onTap: () => setState(() => _expanded = !_expanded),
      // ⚠️ **S01-5**：圆角走令牌（r-xs=8）。
      borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: AppFontScale.action.size,
                fontWeight: AppFontScale.action.weight,
                height: AppFontScale.action.lineHeight,
                color: tokens.color('primary-deep'),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: tokens.color('primary-deep'),
            ),
          ],
        ),
      ),
    );
  }

  /// 折线图区（D00d · TOOL-AC-27~29；chart 自带展开的逐月完整金额）。
  List<Widget> _trend(BuildContext context, AppTokenSet tokens) {
    return <Widget>[
      const SizedBox(height: 10),
      TrendLineChart(points: widget.card.trend, tokens: tokens),
    ];
  }

  /// 披露行（13dp hint）。
  List<Widget> _disclosures(BuildContext context, AppTokenSet tokens) {
    return <Widget>[
      for (final item in widget.card.disclosures)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 2),
          child: Text(
            item.text,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: AppFontScale.micro.lineHeight,
              color: tokens.color('hint'),
            ),
          ),
        ),
    ];
  }

  /// 条目行 / 候选行。
  List<Widget> _rows(BuildContext context, AppTokenSet tokens) {
    final card = widget.card;
    final isCandidates = card.kind == CardKind.candidates;
    return <Widget>[
      const SizedBox(height: 8),
      for (var i = 0; i < card.rows.length; i++)
        _row(context, tokens, card.rows[i], i, isCandidates),
    ];
  }

  /// 单行。
  Widget _row(
    BuildContext context,
    AppTokenSet tokens,
    CardRow row,
    int index,
    bool isCandidates,
  ) {
    final selected = widget.selectedRowIndex == index;
    return InkWell(
      key: Key('card-row-$index'),
      onTap: () => widget.onSelectRow?.call(index),
      // ⚠️ **S01-5**：候选行圆角走令牌（r-sm=12）。
      borderRadius: BorderRadius.all(tokens.radius('r-sm')),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? tokens.color('tag-bg') : null,
          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
        ),
        child: Row(
          children: <Widget>[
            if (isCandidates) ...<Widget>[
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 18,
                color: selected
                    ? tokens.color('primary-deep')
                    : tokens.color('text-disabled'),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          row.title,
                          style: TextStyle(
                            fontSize: AppFontScale.body.size,
                            height: AppFontScale.body.lineHeight,
                            color: tokens.color('text'),
                          ),
                        ),
                      ),
                      if (row.tag != null) ...<Widget>[
                        const SizedBox(width: 6),
                        _tag(tokens, row.tag!),
                      ],
                    ],
                  ),
                  if (row.desc != null)
                    Text(
                      row.desc!,
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        height: AppFontScale.bodySmall.lineHeight,
                        color: tokens.color('text-sub'),
                      ),
                    ),
                ],
              ),
            ),
            if (row.value != null) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                row.value!,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('text'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 小标签。
  Widget _tag(AppTokenSet tokens, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.color('label-bg'),
        // ⚠️ **S01-5**：圆角走令牌（r-pill=999）。
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: AppFontScale.micro.weight,
          height: AppFontScale.micro.lineHeight,
          color: tokens.color('label-fg'),
        ),
      ),
    );
  }

  /// 确认卡正文（问句 / 范围 / 不可逆提示）。
  List<Widget> _confirmBody(BuildContext context, AppTokenSet tokens) {
    final confirm = widget.card.confirm;
    if (confirm == null) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 8),
      Text(
        confirm.question,
        style: TextStyle(
          fontSize: AppFontScale.body.size,
          height: AppFontScale.body.lineHeight,
          fontWeight: FontWeight.w700,
          color: tokens.color('text'),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        confirm.scope,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: AppFontScale.bodySmall.lineHeight,
          color: tokens.color('text-sub'),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        confirm.irreversible,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: AppFontScale.bodySmall.lineHeight,
          color: tokens.color('danger'),
        ),
      ),
    ];
  }

  /// 动作行（1dp 分隔线之下；热区 ≥44dp；钮间距 ≥12dp）。
  ///
  /// 【D00a · 批 9（CHAT-AC-35/36）】**动作同排**：默认左起横排、钮宽随文字
  /// （紧凑，不撑满行）；放不下（窄屏 / 大字号）按**原顺序**整体换行，不重叠、
  /// 文字不截断、热区不缩水。根因修复：旧实现钮内 `Center` 在有界宽度下撑满
  /// 可用宽度 → `Wrap` 只能逐行换行（F-01）；改为 `Row(mainAxisSize: min)`
  /// 让钮收缩到文字宽。
  List<Widget> _actions(BuildContext context, AppTokenSet tokens) {
    final card = widget.card;
    final isConfirm = card.kind == CardKind.confirm;
    final buttons = <Widget>[];
    for (final action in card.actions) {
      final destructive = action.destructive;
      buttons.add(
        _actionButton(context, tokens, action, destructive, isConfirm),
      );
    }
    // ⚠️ **B08-3（AD-032）**：置灰动作的伴随提示行（如「已超时，可在数据中心
    //   编辑。」）——超窗不只靠置灰表意，配文字说明去处（§7.5 状态不只颜色）。
    final hasDisabled = card.actions.any(
      (action) => widget.isActionDisabled(action),
    );
    final hint = widget.disabledHint;
    return <Widget>[
      const SizedBox(height: 8),
      Container(height: 1, color: tokens.color('line')),
      const SizedBox(height: 4),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: buttons,
      ),
      if (hasDisabled && hint != null) ...<Widget>[
        const SizedBox(height: 4),
        Text(
          hint,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: AppFontScale.micro.lineHeight,
            color: tokens.color('hint'),
          ),
        ),
      ],
    ];
  }

  /// 单个动作钮（钮宽随文字；高度即热区，≥44dp / 危险主钮 ≥50dp）。
  ///
  /// ⚠️ **B08-3**：置灰态 = `--text-disabled` 文字 + `--surface-sunken` 底 +
  ///   不可点（§7.3 置灰不用 opacity；热区不缩水）。
  Widget _actionButton(
    BuildContext context,
    AppTokenSet tokens,
    CardAction action,
    bool destructive,
    bool isConfirm,
  ) {
    final disabled = widget.isActionDisabled(action);
    final color = disabled
        ? tokens.color('text-disabled')
        : destructive
        ? tokens.color('danger')
        : tokens.color('primary-deep');
    final isDangerPrimary = isConfirm && destructive;
    // ⚠️ D00a：不用 `Center`（有界宽度下会撑满）→ 用 `Row(mainAxisSize:min)`
    //   收缩到文字宽，垂直居中交给 `crossAxisAlignment`（minHeight 保证热区）。
    final child = ConstrainedBox(
      constraints: BoxConstraints(minHeight: isDangerPrimary ? 50 : 44),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            action.label,
            maxLines: 1,
            style: TextStyle(
              fontSize: AppFontScale.action.size,
              fontWeight: AppFontScale.action.weight,
              height: AppFontScale.action.lineHeight,
              color: color,
            ),
          ),
        ],
      ),
    );
    if (isDangerPrimary) {
      // 危险动作规格：danger-bg 色调底、120×50dp 最小点击尺寸与 pill 圆角；
      // 最小尺寸只提供可点热区下限，不把按钮撑满整行（D00a）。
      return InkWell(
        key: Key('card-action-${action.id}'),
        onTap: disabled ? null : () => widget.onAction?.call(action),
        // ⚠️ **S01-5**：圆角走令牌（r-pill=999）。
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50, minWidth: 120),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp5),
          decoration: BoxDecoration(
            color: disabled
                ? tokens.color('surface-sunken')
                : tokens.color('danger-bg'),
            borderRadius: BorderRadius.all(tokens.radius('r-pill')),
          ),
          child: child,
        ),
      );
    }
    return InkWell(
      key: Key('card-action-${action.id}'),
      onTap: disabled ? null : () => widget.onAction?.call(action),
      // ⚠️ **S01-5**：圆角走令牌（r-xs=8）。
      borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: disabled ? tokens.color('surface-sunken') : null,
          borderRadius: BorderRadius.all(tokens.radius('r-xs')),
        ),
        child: child,
      ),
    );
  }

  /// 模块 → 身份色序号；今日简报使用品牌徽章。
  String _accentOf(CardModule module) {
    switch (module) {
      case CardModule.expiry:
        return '1';
      case CardModule.kit:
        return '2';
      case CardModule.weight:
        return '3';
      case CardModule.ledger:
        return '4';
      case CardModule.todo:
        return '5';
      // 批 9 S8a：Q7 专属令牌已合入（design-spec §1.5 · 2026-11-26-b9-3），
      //   S2 的「临时复用 accent-2/4」占位就此回收 → 笔记=accent-6、
      //   习惯=accent-7（浅/深两档同表取值；不进任何文字通道）。
      case CardModule.notes:
        return '6';
      case CardModule.habits:
        return '7';
      // 今日简报卡使用品牌徽章，不使用预留的 accent-planned 身份色。
      case CardModule.briefing:
        return 'brand';
    }
  }

  /// 模块中文名。
  String _moduleName(CardModule module) {
    switch (module) {
      case CardModule.expiry:
        return '物品';
      case CardModule.kit:
        return '小工具';
      case CardModule.weight:
        return '体重';
      case CardModule.ledger:
        return '记账';
      case CardModule.todo:
        return '待办';
      // ⚠️ 批 9 S2：新增模块分支（编译必需；CHAT-F06 归属标注）。
      case CardModule.notes:
        return '笔记';
      case CardModule.habits:
        return '习惯';
      // ⚠️ 批 6 / client-notify-b6：新增模块分支（编译必需）。
      case CardModule.briefing:
        return '简报';
    }
  }

  /// 模块图标。
  IconData _moduleIcon(CardModule module) {
    switch (module) {
      case CardModule.expiry:
        return Icons.inventory_2_outlined;
      case CardModule.kit:
        return Icons.build_outlined;
      case CardModule.weight:
        return Icons.monitor_weight_outlined;
      case CardModule.ledger:
        return Icons.receipt_long_outlined;
      case CardModule.todo:
        return Icons.checklist_outlined;
      // ⚠️ 批 9 S2：新增模块分支（编译必需）。
      case CardModule.notes:
        return Icons.sticky_note_2_outlined;
      case CardModule.habits:
        return Icons.event_available_outlined;
      // ⚠️ 批 6 / client-notify-b6：新增模块分支（编译必需）。
      case CardModule.briefing:
        return Icons.summarize_outlined;
    }
  }
}
