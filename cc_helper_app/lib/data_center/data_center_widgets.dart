import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../records/record_images.dart';
import 'data_center_models.dart';

/// 记录列表、编辑器和详情页共用的操作按钮。
ButtonStyle recordActionStyle(
  AppTokenSet tokens, {
  bool primary = false,
  bool danger = false,
}) {
  final background = danger
      ? 'danger-bg'
      : primary
      ? 'green'
      : 'card';
  final foreground = danger
      ? 'danger'
      : primary
      ? 'on-green'
      : 'text';
  return FilledButton.styleFrom(
    backgroundColor: tokens.color(background),
    foregroundColor: tokens.color(foreground),
    side: primary || danger
        ? BorderSide.none
        : BorderSide(color: tokens.color('line')),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    minimumSize: const Size(0, 36),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    textStyle: TextStyle(
      fontSize: 12,
      fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
    ),
  );
}

/// 记录卡片。
class DataCenterCard extends StatelessWidget {
  /// 构造白卡。
  const DataCenterCard({
    super.key,
    required this.child,
    this.margin,
    this.borderRadius,
  });

  /// 卡内容。
  final Widget child;

  /// 外边距（缺省左右 16）。
  final EdgeInsetsGeometry? margin;

  /// 自定义圆角。
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        border: Border.all(color: tokens.color('line')),
        borderRadius: borderRadius ?? BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

/// 底色胶囊（`.pill`；24 高、13/500；**必带文字**，不只靠颜色，V9）。
class DataCenterPill extends StatelessWidget {
  /// 构造胶囊。
  const DataCenterPill({
    super.key,
    required this.label,
    this.kind = DataCenterPillKind.neutral,
  });

  /// 胶囊文字。
  final String label;

  /// 色系。
  final DataCenterPillKind kind;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final (String bg, String fg) = switch (kind) {
      DataCenterPillKind.ok => ('ok-bg', 'ok'),
      DataCenterPillKind.warn => ('warn-bg', 'warn'),
      DataCenterPillKind.danger => ('danger-bg', 'danger'),
      DataCenterPillKind.blue => ('blue-bg', 'blue-d'),
      DataCenterPillKind.neutral => ('block2', 'text-2'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.color(bg),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: FontWeight.w500,
          color: tokens.color(fg),
        ),
      ),
    );
  }
}

/// 待办行首勾选圈（dc-list-todo：24px 圈、完成 = 蓝实底白勾；热区 ≥44）。
///
/// ⚠️ 完成走命令层（`TodoDcWrites.complete`，与详情页同一通道）；**列表内
///   不提供撤销**（镜头未画；撤销仍走详情页「取消完成」，AD-032/AD-034 的
///   15 秒窗口由命令层唯一裁决）。
class DataCenterCheckCircle extends StatelessWidget {
  /// 构造勾选圈。
  const DataCenterCheckCircle({super.key, required this.done, this.onTap});

  /// 是否已完成（完成 = 蓝实底 + 白勾）。
  final bool done;

  /// 点击回调（null = 禁用；已完成待办行不给勾选回调）。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: done ? '已完成' : '标记完成',
      child: InkWell(
        excludeFromSemantics: true,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              key: const Key('dc-check-circle'),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? tokens.color('blue') : null,
                border: done
                    ? null
                    : Border.all(color: tokens.color('faint'), width: 1.8),
              ),
              child: done
                  ? Center(
                      child: LineIcon(
                        'check',
                        size: 14,
                        color: tokens.color('chart-text'),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// 数据中心共享列表行。
class DataCenterRowTile extends StatelessWidget {
  /// 构造列表行。
  const DataCenterRowTile({
    super.key,
    required this.row,
    this.icon,
    this.onTap,
    this.onCheck,
    this.trailingAction,
    this.hideTrailing = false,
  });

  /// 行数据。
  final DataCenterRow row;

  /// 没有缩略图时显示模块图标。
  final String? icon;

  /// 点击回调（进详情页）。
  final VoidCallback? onTap;

  /// 行首勾选圈回调（null = 禁用；仅待办行传，见 [DataCenterCheckCircle]）。
  final VoidCallback? onCheck;

  /// Optional direct action, independent from tapping the row's detail link.
  final Widget? trailingAction;

  /// 左滑时为编辑和删除按钮留出空间。
  final bool hideTrailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final tag = row.tag;
    final value = hideTrailing ? null : row.value;
    final pill = row.pill;
    final isDateValue =
        value != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);
    final compactTrailing =
        value != null && MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return InkWell(
      onTap: onTap,
      child: Container(
        key: Key('dc-row-container-${row.id}'),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final maxValueWidth = constraints.maxWidth * 0.42;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    if (row.thumbnail case final String name) ...[
                      RecordImageThumb(
                        name: name,
                        index: 0,
                        size: 32,
                        onPreview: () => showRecordImage(context, name),
                      ),
                      const SizedBox(width: 8),
                    ] else if (icon != null && row.checkDone == null) ...[
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tokens.color('block'),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: LineIcon(
                          icon!,
                          size: 15,
                          color: tokens.color('green'),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (row.checkDone != null &&
                        trailingAction == null) ...<Widget>[
                      // 行级 key：行内完成测试按行定位勾选圈。
                      KeyedSubtree(
                        key: ValueKey<String>('dc-row-check-${row.id}'),
                        child: DataCenterCheckCircle(
                          done: row.checkDone!,
                          onTap: onCheck,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sp3),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.sp2,
                            runSpacing: AppSpacing.sp1,
                            children: <Widget>[
                              Text(
                                row.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: AppFontScale.rowTitle.lineHeight,
                                  color: tokens.color('text'),
                                ),
                              ),
                              if (pill != null)
                                DataCenterPill(
                                  label: pill.label,
                                  kind: pill.kind,
                                ),
                              if (tag != null) _Tag(text: tag),
                            ],
                          ),
                          SizedBox(
                            height: compactTrailing ? AppSpacing.sp1 : 3,
                          ),
                          Text(
                            row.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('sub'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!hideTrailing && trailingAction != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.sp2),
                      trailingAction!,
                    ] else if (value != null && !compactTrailing) ...<Widget>[
                      const SizedBox(width: AppSpacing.sp3),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxValueWidth),
                        child: Text(
                          value,
                          key: const Key('dc-row-value'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.color(row.danger ? 'danger' : 'sub'),
                            fontFeatures: isDateValue
                                ? const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            if (value != null && compactTrailing) ...<Widget>[
              const SizedBox(height: AppSpacing.sp1),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      value,
                      key: const Key('dc-row-value'),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.color(row.danger ? 'danger' : 'sub'),
                        fontFeatures: isDateValue
                            ? const <FontFeature>[FontFeature.tabularFigures()]
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 左滑收起行尾信息，露出编辑和删除操作，保留记录名称。
class DataCenterSwipeDeleteRow extends StatefulWidget {
  /// Creates one swipeable list row.
  const DataCenterSwipeDeleteRow({
    super.key,
    required this.id,
    required this.label,
    required this.open,
    required this.enabled,
    required this.onOpenChanged,
    required this.onDelete,
    required this.onEdit,
    required this.rowBuilder,
    this.borderRadius,
  });

  /// Stable record id used by the action key.
  final String id;

  /// Record label used by the delete action's semantics.
  final String label;

  /// Whether this row is the one currently revealed.
  final bool open;

  /// Whether interaction is currently allowed.
  final bool enabled;

  /// Reports when this row opens or closes.
  final ValueChanged<bool> onOpenChanged;

  /// Runs the destructive action after the action button is tapped.
  final Future<void> Function() onDelete;

  /// 打开本条记录的编辑表单。
  final VoidCallback onEdit;

  /// 构建记录内容。拖动或已展开时隐藏行尾。
  final Widget Function(bool hideTrailing) rowBuilder;

  /// Optional clipping radius matching the surrounding card.
  final BorderRadius? borderRadius;

  @override
  State<DataCenterSwipeDeleteRow> createState() =>
      _DataCenterSwipeDeleteRowState();
}

class _DataCenterSwipeDeleteRowState extends State<DataCenterSwipeDeleteRow> {
  static const double _actionWidth = 110;
  static const double _openAt = 38;

  late double _offset;
  bool _dragging = false;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _offset = widget.open ? -_actionWidth : 0;
  }

  @override
  void didUpdateWidget(covariant DataCenterSwipeDeleteRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.open != widget.open) {
      _offset = widget.open ? -_actionWidth : 0;
    }
  }

  void _dragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    setState(() => _dragging = true);
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final next = (_offset + details.delta.dx).clamp(-_actionWidth, 0.0);
    if (next != _offset) setState(() => _offset = next);
  }

  void _dragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    final shouldOpen = widget.open
        ? _offset < -_actionWidth + _openAt
        : _offset <= -_openAt;
    setState(() {
      _dragging = false;
      _offset = shouldOpen ? -_actionWidth : 0;
    });
    widget.onOpenChanged(shouldOpen);
  }

  Future<void> _delete() async {
    if (!widget.enabled || _acting) return;
    setState(() {
      _acting = true;
      _offset = 0;
      _dragging = false;
    });
    widget.onOpenChanged(false);
    try {
      await widget.onDelete();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final revealed = _dragging || widget.open;
    Widget action(String label, String color, VoidCallback onTap, String key) =>
        Expanded(
          child: Semantics(
            label: '$label「${widget.label}」',
            button: true,
            child: Material(
              color: tokens.color(color == 'danger' ? 'danger-bg' : 'block'),
              borderRadius: BorderRadius.circular(9),
              clipBehavior: Clip.hardEdge,
              child: InkWell(
                key: Key('dc-swipe-$key-${widget.id}'),
                onTap: widget.enabled && !_acting ? onTap : null,
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tokens.color(color),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    final row = AnimatedPadding(
      duration: _dragging ? Duration.zero : const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(right: -_offset),
      child: ColoredBox(
        color: tokens.color('bg'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.open ? () => widget.onOpenChanged(false) : null,
          onHorizontalDragStart: _dragStart,
          onHorizontalDragUpdate: _dragUpdate,
          onHorizontalDragEnd: _dragEnd,
          onHorizontalDragCancel: () {
            if (!_dragging) return;
            setState(() {
              _dragging = false;
              _offset = widget.open ? -_actionWidth : 0;
            });
          },
          child: IgnorePointer(
            ignoring: revealed,
            child: widget.rowBuilder(revealed),
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: widget.borderRadius ?? BorderRadius.zero,
      child: ColoredBox(
        color: tokens.color('bg'),
        child: Stack(
          children: <Widget>[
            if (revealed)
              Positioned(
                top: 5,
                right: 0,
                bottom: 5,
                width: _actionWidth - 5,
                child: Row(
                  children: [
                    action('编辑', 'green', () {
                      widget.onOpenChanged(false);
                      widget.onEdit();
                    }, 'edit'),
                    const SizedBox(width: 5),
                    action('删除', 'danger', _delete, 'delete'),
                  ],
                ),
              ),
            row,
          ],
        ),
      ),
    );
  }
}

/// 小标签（`.tag`；`block2` 底 / `text-2` 字）。
class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.color('block2'),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: tokens.color('text-2'),
        ),
      ),
    );
  }
}

/// 分组标题（体重按日期倒序分组；`.sec-title` 14/600 `sub`，卡外）。
class DataCenterGroupLabel extends StatelessWidget {
  /// 构造分组标题。
  const DataCenterGroupLabel({super.key, required this.text});

  /// 分组文本。
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 18, AppSpacing.sp4, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          fontWeight: FontWeight.w600,
          color: tokens.color('sub'),
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// 空态（动作入口由调用方按列表 / 只读页契约提供；C 件：40px 裸线性图标）。
class DataCenterEmptyState extends StatelessWidget {
  /// 构造空态。
  const DataCenterEmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  /// 主文案（17/600 `text`）。
  final String title;

  /// 副文案（14 `sub`）。
  final String subtitle;

  /// 动作文案（可空）。
  final String? actionLabel;

  /// 动作回调（可空）。
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            key: const Key('dc-empty-icon'),
            width: 40,
            height: 40,
            child: LineIcon('db', size: 40, color: tokens.color('sub')),
          ),
          const SizedBox(height: AppSpacing.sp3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp3),
            FilledButton.tonal(
              key: const Key('dc-empty-action'),
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: tokens.color('blue-bg'),
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// 失败态（**读取失败不伪装空库**；AUX-AC-10）。
class DataCenterErrorState extends StatelessWidget {
  /// 构造失败态。
  const DataCenterErrorState({super.key, required this.message, this.onRetry});

  /// 失败原因（可读中文）。
  final String message;

  /// 重试回调（可空）。
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tokens.color('danger-bg'),
              borderRadius: BorderRadius.all(tokens.radius('r-lg')),
            ),
            key: const Key('dc-error-icon'),
            child: Center(
              child: LineIcon('alert', size: 28, color: tokens.color('danger')),
            ),
          ),
          const SizedBox(height: AppSpacing.sp3),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('danger'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Text(
            '数据没有被改动，原始记录还在。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp3),
            FilledButton.tonal(
              key: const Key('dc-retry'),
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: tokens.color('blue-bg'),
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('重试'),
            ),
          ],
        ],
      ),
    );
  }
}

/// 加载态（**骨架行**；加载态 ≠ 空态）。
class DataCenterSkeleton extends StatelessWidget {
  /// 构造骨架。
  const DataCenterSkeleton({super.key, this.rows = 6});

  /// 骨架行数。
  final int rows;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp2),
      itemCount: rows,
      itemBuilder: (BuildContext context, int index) {
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp4,
            vertical: AppSpacing.sp2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                height: 14,
                width: 140 + (index.isEven ? 60 : 0),
                decoration: BoxDecoration(
                  color: tokens.color('block2'),
                  borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                ),
              ),
              const SizedBox(height: AppSpacing.sp2),
              Container(
                height: 12,
                width: 90,
                decoration: BoxDecoration(
                  color: tokens.color('block2'),
                  borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 可换行的筛选项。
class DataCenterChip extends StatelessWidget {
  /// 构造 chip。
  const DataCenterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.focusNode,
  });

  /// chip 文案。
  final String label;

  /// 是否选中。
  final bool selected;

  /// 点击回调。
  final VoidCallback onTap;

  /// 键盘焦点节点（可选）。
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: InkWell(
        excludeFromSemantics: true,
        focusNode: focusNode,
        onTap: onTap,
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            key: const Key('dc-chip-visual'),
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.color(selected ? 'blue-bg' : 'card'),
              border: Border.all(
                color: tokens.color(selected ? 'green' : 'line'),
              ),
              borderRadius: BorderRadius.all(tokens.radius('r-pill')),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.6,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: tokens.color(selected ? 'green' : 'sub'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 详情中的一行，窄屏改为上下排列。
class DataCenterFieldTile extends StatelessWidget {
  /// 构造字段行。
  const DataCenterFieldTile({super.key, required this.field});

  /// 字段数据。
  final DataCenterField field;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final stacked = scale >= 1.5 || constraints.maxWidth < 260;
        final label = Text(
          field.label,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: AppFontScale.micro.lineHeight,
            color: tokens.color('sub'),
          ),
        );
        final value = Text(
          field.value,
          textAlign: stacked ? TextAlign.start : TextAlign.end,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: tokens.color('text'),
            fontFeatures: field.numeric
                ? const [FontFeature.tabularFigures()]
                : null,
          ),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp2),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    label,
                    const SizedBox(height: AppSpacing.sp1),
                    value,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.42 < 96 * scale
                            ? constraints.maxWidth * 0.42
                            : 96 * scale,
                      ),
                      child: label,
                    ),
                    const SizedBox(width: AppSpacing.sp3),
                    Expanded(child: value),
                  ],
                ),
        );
      },
    );
  }
}

/// 统一的左对齐标题，列表返回键放在操作区。
class DataCenterAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// 构造顶栏。
  const DataCenterAppBar({
    super.key,
    required this.title,
    this.actions,
    this.backgroundColor,
    this.showBack = true,
  });

  /// 顶栏底色；为空时沿用全局 appBarTheme。
  ///
  /// 整页同色的页面（如笔记画布）传入与 Scaffold 相同的颜色，状态栏、顶栏
  /// 与正文才连成一张底，不会在顶栏下方多出一条色带。
  final Color? backgroundColor;

  /// 页面底部已有返回操作时关闭。
  final bool showBack;

  /// 标题文本。
  final String title;

  /// 动作区（如「新增」文字钮；≥44dp 热区由调用方保证）。
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppBar(
      centerTitle: false,
      backgroundColor: backgroundColor,
      actions: [
        ...?actions,
        if (showBack && Navigator.canPop(context))
          IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => Navigator.maybePop(context),
            icon: LineIcon(
              'back',
              size: 18,
              color: theme.colorScheme.onSurface,
            ),
          ),
      ],
      key: const Key('dc-app-bar'),
      automaticallyImplyLeading: false,
      title: Text(title, style: theme.appBarTheme.titleTextStyle),
    );
  }
}
