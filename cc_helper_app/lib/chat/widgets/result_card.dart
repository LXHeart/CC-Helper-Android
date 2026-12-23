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
import '../../widgets/line_icons.dart';
import '../daily_briefings.dart';
import 'briefing_card.dart';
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
    this.recordActionBuilder,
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

  /// Builds controls from current local records, never from historical status.
  final Widget Function(String id)? recordActionBuilder;

  /// 某动作是否处于置灰态。
  bool isActionDisabled(CardAction action) =>
      disabledActionIds != null && disabledActionIds!.contains(action.id);

  @override
  State<ResultCard> createState() => _ResultCardState();
}

class _ResultCardState extends State<ResultCard> {
  bool _expanded = false;

  /// 本卡挂了快操作控件的记录 id（卡尾一条 + 查询卡每个非候选行一条）。
  Set<String> get _quickActionIds {
    final card = widget.card;
    if (widget.recordActionBuilder == null || !card.supportsRecordActions) {
      return const <String>{};
    }
    final ids = <String>{};
    final quickId = card.quickRecordId;
    if (quickId != null) ids.add(quickId);
    if (card.kind != CardKind.candidates) {
      for (final row in card.rows) {
        final id = row.payload['id'];
        if (id is String && id.isNotEmpty) ids.add(id);
      }
    }
    return ids;
  }

  /// 卡尾「保留当时结果」说明是否需要渲染（披露行已带同一句 → 不重复）。
  bool get _showsSnapshotNote =>
      _quickActionIds.isNotEmpty &&
      !widget.card.disclosures.any(
        (item) => item.text == recordActionSnapshotNote,
      );

  /// 实际渲染的动作：卡内快操作已接管的同一条记录的「撤销」不再重复出现。
  ///
  /// 只过滤**渲染**，`CardPayload.actions` 原样保留（历史快照序列化、以及
  /// 不传 `recordActionBuilder` 的既有卡片都不受影响）。
  List<CardAction> get _visibleActions {
    final card = widget.card;
    if (widget.recordActionBuilder == null) return card.actions;
    final quickIds = _quickActionIds;
    if (quickIds.isEmpty) return card.actions;
    return <CardAction>[
      for (final action in card.actions)
        if (!(action.id == 'undo' &&
            action.payload['module']?.toString() == card.module.name &&
            quickIds.contains(action.payload['id']?.toString())))
          action,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    if (isDailyBriefing(card)) {
      return BriefingCard(card: briefingForDisplay(card));
    }
    final tokens = PineTokens.of(Theme.of(context).brightness);
    final failed = card.status == ToolStatus.failed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: tokens.color('card'),
          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
          border: failed
              ? Border.all(color: tokens.color('danger'), width: 1)
              : null,
          boxShadow: tokens.shadow('sh1'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _head(tokens),
            // 确认卡的问句由确认区呈现（避免与摘要行重复同一句话）。
            if (card.summary.isNotEmpty && card.confirm == null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                card.summary,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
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
                  color: tokens.color('danger'),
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
                  color: tokens.color('sub'),
                ),
              ),
            ],
            ..._actions(context, tokens),
            // 卡片本体是历史快照、控件读当前记录 → 说明以哪个为准（每卡一次）。
            if (_showsSnapshotNote) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                recordActionSnapshotNote,
                key: const Key('card-record-snapshot-note'),
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  height: AppFontScale.micro.lineHeight,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 卡头行：模块归属标记、名称与可换行状态胶囊。
  Widget _head(AppTokenSet tokens) {
    final card = widget.card;
    final pills = <Widget>[
      if (card.edited)
        _pill(tokens, '已修改', tokens.color('text-2'), tokens.color('block')),
      _statusPill(tokens),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        _moduleBadge(tokens),
        const SizedBox(width: AppSpacing.sp2),
        Expanded(
          child: Text(
            _moduleName(card.module),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // 方向 C 原型 .rc .rh：头行 13/600 `--sub`。
            style: TextStyle(
              fontSize: AppFontScale.action.size,
              fontWeight: AppFontScale.action.weight,
              color: tokens.color('sub'),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sp2),
        Expanded(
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

  Widget _moduleBadge(AppTokenSet tokens) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tokens.color('block'),
      borderRadius: BorderRadius.circular(8),
    ),
    child: LineIcon(
      _moduleIcon(widget.card.module),
      size: 14,
      color: tokens.color('green'),
    ),
  );

  /// 状态胶囊（成功 / 失败 / 已取消 / 待确认 / 待补充 / 待选择）。
  Widget _statusPill(AppTokenSet tokens) {
    final card = widget.card;
    final (Color fg, Color bg) = switch (card.status) {
      ToolStatus.ok => (tokens.color('ok'), tokens.color('ok-bg')),
      ToolStatus.failed => (tokens.color('danger'), tokens.color('danger-bg')),
      ToolStatus.cancelled => (tokens.color('text-2'), tokens.color('block2')),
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

  /// 默认展示三个字段，更多内容按需展开。
  List<Widget> _fields(BuildContext context, AppTokenSet tokens) {
    final card = widget.card;
    // 只省去摘要末尾已完整展示的名称，原始字段仍留在历史记录里。
    final fields = [
      for (final item in card.fields)
        if (!(card.kind == CardKind.result &&
            card.confirm == null &&
            item.label == '名称' &&
            card.summary.endsWith(' · ${item.value}')))
          item,
    ];
    if (fields.isEmpty) return const [];
    return <Widget>[
      const SizedBox(height: 4),
      Wrap(
        spacing: 16,
        runSpacing: 3,
        children: [
          for (final item in _expanded ? fields : fields.take(3))
            _fieldRow(tokens, item),
        ],
      ),
      if (fields.length > 3)
        _expandButton(context, tokens, _expanded ? '收起字段' : '展开全部字段'),
    ];
  }

  /// 短字段并排，长字段单独换行，保留完整文本。
  Widget _fieldRow(AppTokenSet tokens, CardField item) {
    final style = TextStyle(
      fontSize: AppFontScale.micro.size,
      height: AppFontScale.micro.lineHeight,
    );
    return Wrap(
      spacing: 5,
      children: [
        Text(item.label, style: style.copyWith(color: tokens.color('sub'))),
        Text(
          item.value,
          style: style.copyWith(
            color: tokens.color('text'),
            fontFeatures: item.numeric
                ? const <FontFeature>[FontFeature.tabularFigures()]
                : null,
          ),
        ),
      ],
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
                color: tokens.color('blue-d'),
              ),
            ),
            const SizedBox(width: 4),
            RotatedBox(
              quarterTurns: _expanded ? 2 : 0,
              child: LineIcon(
                'chevDown',
                size: 16,
                color: tokens.color('blue-d'),
              ),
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
              color: tokens.color('sub'),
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
    final rowId = row.payload['id'];
    final recordAction =
        !isCandidates &&
            widget.card.supportsRecordActions &&
            rowId is String &&
            rowId.isNotEmpty
        ? widget.recordActionBuilder?.call(rowId)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: Key('card-row-$index'),
          onTap: !isCandidates || widget.onSelectRow == null
              ? null
              : () => widget.onSelectRow?.call(index),
          // ⚠️ **S01-5**：候选行圆角走令牌（r-sm=12）。
          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? tokens.color('blue-bg') : null,
              borderRadius: BorderRadius.all(tokens.radius('r-sm')),
            ),
            child: Row(
              children: <Widget>[
                if (isCandidates) ...<Widget>[
                  Container(
                    key: Key('card-row-selection-$index'),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tokens.color(selected ? 'blue-d' : 'faint'),
                        width: 1.8,
                      ),
                    ),
                    child: selected
                        ? Center(
                            child: LineIcon(
                              'check',
                              size: 12,
                              color: tokens.color('blue-d'),
                            ),
                          )
                        : null,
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
                            color: tokens.color('sub'),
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
        ),
        ?recordAction,
      ],
    );
  }

  /// 小标签。
  Widget _tag(AppTokenSet tokens, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.color('block2'),
        // ⚠️ **S01-5**：圆角走令牌（r-pill=999）。
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: AppFontScale.micro.weight,
          height: AppFontScale.micro.lineHeight,
          color: tokens.color('text-2'),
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
          color: tokens.color('sub'),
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
    final visibleActions = _visibleActions;
    final quickId = card.quickRecordId;
    final quickAction = quickId == null
        ? null
        : widget.recordActionBuilder?.call(quickId);
    if (visibleActions.isEmpty && quickAction == null) return const [];
    final buttons = <Widget>[];
    final orderedActions = card.confirm == null
        ? visibleActions
        : <CardAction>[
            ...visibleActions.where((a) => a.id == 'confirm_cancel'),
            ...visibleActions.where(
              (a) => a.id != 'confirm_cancel' && a.id != 'confirm_accept',
            ),
            ...visibleActions.where((a) => a.id == 'confirm_accept'),
          ];
    for (final action in orderedActions) {
      final destructive = action.destructive;
      buttons.add(_actionButton(context, tokens, action, destructive));
    }
    // ⚠️ **B08-3（AD-032）**：置灰动作的伴随提示行（如「已超时，可在数据中心
    //   编辑。」）——超窗不只靠置灰表意，配文字说明去处（§7.5 状态不只颜色）。
    final hasDisabled = visibleActions.any(
      (action) => widget.isActionDisabled(action),
    );
    final hint = widget.disabledHint;
    return <Widget>[
      const SizedBox(height: 6),
      Container(height: 1, color: tokens.color('line')),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: quickAction == null
            ? WrapAlignment.start
            : WrapAlignment.spaceBetween,
        children: [...buttons, ?quickAction],
      ),
      if (hasDisabled && hint != null) ...<Widget>[
        const SizedBox(height: 4),
        Text(
          hint,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: AppFontScale.micro.lineHeight,
            color: tokens.color('sub'),
          ),
        ),
      ],
    ];
  }

  /// 普通动作用主/次文本链接；破坏性确认保留危险描边按钮。
  /// 每个按钮作为完整单元自然换行，不裁执行对象与动作标签。
  Widget _actionButton(
    BuildContext context,
    AppTokenSet tokens,
    CardAction action,
    bool destructive,
  ) {
    final disabled = widget.isActionDisabled(action);
    final dangerConfirm =
        widget.card.confirm != null &&
        action.id == 'confirm_accept' &&
        destructive;
    final secondary = const <String>{
      'edit',
      'confirm_cancel',
      'abandon',
      'notes_egress_deny',
    }.contains(action.id);
    final color = tokens.color(
      disabled
          ? 'faint'
          : destructive
          ? 'danger'
          : secondary
          ? 'sub'
          : 'blue-d',
    );
    final radius = BorderRadius.all(
      tokens.radius(dangerConfirm ? 'r-pill' : 'r-xs'),
    );
    return InkWell(
      key: Key('card-action-${action.id}'),
      onTap: disabled || widget.onAction == null
          ? null
          : () => widget.onAction?.call(action),
      borderRadius: radius,
      child: Container(
        constraints: BoxConstraints(
          minWidth: 44,
          minHeight: dangerConfirm ? 50 : 44,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: dangerConfirm ? 16 : 8,
          vertical: 8,
        ),
        decoration: dangerConfirm
            ? BoxDecoration(
                color: tokens.color(disabled ? 'block2' : 'card'),
                borderRadius: radius,
                border: Border.all(color: color),
              )
            : null,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            action.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: secondary ? FontWeight.w500 : FontWeight.w600,
              height: AppFontScale.action.lineHeight,
              color: color,
            ),
          ),
        ),
      ),
    );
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
      case CardModule.schedule:
        return '日程';
      // ⚠️ P1-4：新增模块分支（编译必需）。
      case CardModule.sleep:
        return '睡眠';
      // ⚠️ 批 6 / client-notify-b6：新增模块分支（编译必需）。
      case CardModule.briefing:
        return '简报';
      // ⚠️ P1-D：新增模块分支（编译必需）。
      case CardModule.preferenceCandidate:
        return '偏好';
      // ⚠️ P1-A：新增模块分支（编译必需）。
      case CardModule.ritual:
        return '规划';
    }
  }

  /// 模块图标。
  String _moduleIcon(CardModule module) {
    switch (module) {
      case CardModule.expiry:
        return 'box';
      case CardModule.kit:
        return 'widgets';
      case CardModule.weight:
        return 'scale';
      case CardModule.ledger:
        return 'yen';
      case CardModule.todo:
        return 'todo';
      // ⚠️ 批 9 S2：新增模块分支（编译必需）。
      case CardModule.notes:
        return 'note';
      case CardModule.habits:
        return 'flame';
      case CardModule.schedule:
        return 'calendar';
      // ⚠️ P1-4：新增模块分支（编译必需）。
      case CardModule.sleep:
        return 'moon';
      // ⚠️ 批 6 / client-notify-b6：新增模块分支（编译必需）。
      case CardModule.briefing:
        return 'spark';
      // ⚠️ P1-D：新增模块分支（编译必需）。
      case CardModule.preferenceCandidate:
        return 'brain';
      // ⚠️ P1-A：新增模块分支（编译必需）。
      case CardModule.ritual:
        return 'sun';
    }
  }
}
