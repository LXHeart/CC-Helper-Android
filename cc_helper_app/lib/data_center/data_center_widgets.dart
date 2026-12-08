// ============================================================================
// data_center/data_center_widgets.dart —— 数据中心的**通用件**（方向 C 重排）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §4.2（列表页统一模式）、§4.3（详情页统一模式）
//       + 批 9 需求稿 §9.3（空态可新增：AD-019 修订旧「只读页不给新增钮」）
//       + 方向 C 原型 docs/design/redesign-2026-12-06/preview-c/index.html
//         （dc-home / dc-list-* / dc-detail 镜头：白卡 r22 无描边、行值 17/600、
//           底色胶囊、chip 34px 无勾、空态 40px 裸线性图标、顶栏无分隔线）
//
// 【三态纪律】
//   · **加载态**：骨架行（**不是空态**）；
//   · **空态**：40px 裸线性图标 + 安抚主文案 + 副文案；**带「新增××」入口**
//     （AUX-AC-32；筛选空保留「清除筛选」，新增仍可达）；
//   · **失败态**：失败卡「××读取失败」+ 重试次级钮（**不伪装空库**；
//     读失败不开放「新增」，不许基于未知库覆盖写入，§4.2）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../widgets/round_icon_button.dart';
import 'data_center_models.dart';

/// 白底 22 圆角卡（`.grp`；无描边、无投影，C4）。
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

  /// 圆角（缺省 `r-xl` = 22）。
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: borderRadius ?? BorderRadius.all(tokens.radius('r-xl')),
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

/// 列表行（**统一形态**；design-spec §4.2 + 方向 C dc-list 镜头）。
///
/// C 排布：标题 17/500 + 状态底色胶囊同行、副行 14、右值 17/600 无 chevron、
/// 行装白卡（卡片背景由列表区统一包，不在此处画）。
class DataCenterRowTile extends StatelessWidget {
  /// 构造列表行。
  const DataCenterRowTile({
    super.key,
    required this.row,
    this.onTap,
    this.onCheck,
    this.trailingAction,
  });

  /// 行数据。
  final DataCenterRow row;

  /// 点击回调（进详情页）。
  final VoidCallback? onTap;

  /// 行首勾选圈回调（null = 禁用；仅待办行传，见 [DataCenterCheckCircle]）。
  final VoidCallback? onCheck;

  /// Optional direct action, independent from tapping the row's detail link.
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final tag = row.tag;
    final value = row.value;
    final pill = row.pill;
    final isDateValue =
        value != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);
    final compactTrailing =
        value != null && MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return InkWell(
      onTap: onTap,
      child: Container(
        key: Key('dc-row-container-${row.id}'),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp3,
        ),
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
                                style: TextStyle(
                                  fontSize: AppFontScale.rowTitle.size,
                                  fontWeight: AppFontScale.rowTitle.weight,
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
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('sub'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailingAction != null) ...<Widget>[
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
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: tokens.color('text-2'),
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
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: tokens.color('text-2'),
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
    return Padding(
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

/// 筛选 chip（**未选中白底无描边 34、选中蓝底白字**；热区 ≥44）。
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
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp2,
            vertical: AppSpacing.sp1,
          ),
          child: Container(
            key: const Key('dc-chip-visual'),
            constraints: const BoxConstraints(minHeight: 34),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: selected ? tokens.color('blue') : tokens.color('card'),
              borderRadius: BorderRadius.all(tokens.radius('r-pill')),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? tokens.color('chart-text')
                    : tokens.color('text-2'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 详情字段行（标签 13 `sub` + 正文 17；数字字段 22/700 tabular）。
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
          style: field.numeric
              ? TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: tokens.color('text'),
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                )
              : TextStyle(
                  fontSize: AppFontScale.body.size,
                  height: AppFontScale.body.lineHeight,
                  color: tokens.color('text'),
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

/// 顶栏（**返回圆钮 + 居中标题 + 可选动作**；无底部分隔线）。
///
/// 返回钮 = 波次 1 的 [RoundIconButton]（40px 圆形卡底 sh1；§5-6 裁决保留
/// 投影）；标题走全局 `appBarTheme`（h1 18/600 居中）。
class DataCenterAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// 构造顶栏。
  const DataCenterAppBar({
    super.key,
    required this.title,
    this.actions,
    this.embedded = false,
    this.backgroundColor,
  });

  /// Embedded hub pages have a compact title and no nested back button.
  final bool embedded;

  /// 顶栏底色；为空时沿用全局 appBarTheme。
  ///
  /// 整页同色的页面（如笔记画布）传入与 Scaffold 相同的颜色，状态栏、顶栏
  /// 与正文才连成一张底，不会在顶栏下方多出一条色带。
  final Color? backgroundColor;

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
      primary: !embedded,
      centerTitle: !embedded,
      backgroundColor: backgroundColor,
      actions: actions,
      key: const Key('dc-app-bar'),
      automaticallyImplyLeading: false,
      // 与 SettingsTopBar 同款：Tooltip('Back') 是给 `tester.pageBack()` 的
      // 兼容层（本应用未配 MaterialLocalizations；settings_widgets.dart:1033
      // 同一约定），无视觉、不影响方向 C 的 40px 圆形返回钮。
      leading: embedded
          ? null
          : Tooltip(
              message: 'Back',
              child: RoundIconButton(
                icon: 'back',
                semanticLabel: '返回',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
      title: Text(title, style: theme.appBarTheme.titleTextStyle),
    );
  }
}
