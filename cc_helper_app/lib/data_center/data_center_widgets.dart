// ============================================================================
// data_center/data_center_widgets.dart —— 数据中心的**通用件**
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §4.2（列表页统一模式）、§4.3（详情页统一模式）
//       + 批 9 需求稿 §9.3（空态可新增：AD-019 修订旧「只读页不给新增钮」）
//
// 【三态纪律】
//   · **加载态**：骨架行（**不是空态**）；
//   · **空态**：图形位 64dp 圆 + 安抚主文案 + 副文案；**带「新增××」入口**
//     （AUX-AC-32；筛选空保留「清除筛选」，新增仍可达）；
//   · **失败态**：失败卡「××读取失败」+ 重试次级钮（**不伪装空库**；
//     读失败不开放「新增」，不许基于未知库覆盖写入，§4.2）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'data_center_models.dart';

/// 列表行（**统一形态**；design-spec §4.2）。
class DataCenterRowTile extends StatelessWidget {
  /// 构造列表行。
  const DataCenterRowTile({super.key, required this.row, this.onTap});

  /// 行数据。
  final DataCenterRow row;

  /// 点击回调（进详情页）。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final tag = row.tag;
    final value = row.value;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp3,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          row.title,
                          style: TextStyle(
                            fontSize: AppFontScale.body.size,
                            color: tokens.color('text'),
                          ),
                        ),
                      ),
                      if (tag != null) ...<Widget>[
                        const SizedBox(width: AppSpacing.sp2),
                        _Tag(text: tag),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    row.subtitle,
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('text-sub'),
                    ),
                  ),
                ],
              ),
            ),
            if (value != null) ...<Widget>[
              const SizedBox(width: AppSpacing.sp3),
              Text(
                value,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: row.danger
                      ? tokens.color('danger')
                      : tokens.color('text-2'),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right,
                size: 16,
                color: tokens.color('text-sub'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 小标签（`.tag`；`--label-bg` / `--label-fg`）。
class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.color('label-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: tokens.color('label-fg'),
        ),
      ),
    );
  }
}

/// 分组标题（体重按日期倒序分组；13dp `--text-sub`）。
class DataCenterGroupLabel extends StatelessWidget {
  /// 构造分组标题。
  const DataCenterGroupLabel({super.key, required this.text});

  /// 分组文本。
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp1,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: tokens.color('text-sub'),
        ),
      ),
    );
  }
}

/// 空态（**不给「新增」按钮**；只读页给「回对话」文本钮）。
class DataCenterEmptyState extends StatelessWidget {
  /// 构造空态。
  const DataCenterEmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  /// 主文案（15dp/600）。
  final String title;

  /// 副文案（13dp）。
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
        horizontal: AppSpacing.sp6,
        vertical: AppSpacing.sp8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: tokens.color('tag-bg'),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.inbox_outlined,
              size: 28,
              color: tokens.color('primary-deep'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('text-2'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp3),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('primary-deep'),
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
        horizontal: AppSpacing.sp6,
        vertical: AppSpacing.sp8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: tokens.color('danger-bg'),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.error_outline,
              size: 28,
              color: tokens.color('danger'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp3),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('danger-deep'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Text(
            '数据没有被改动，原始记录还在。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp3),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('primary-deep'),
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
                  color: tokens.color('track-bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                ),
              ),
              const SizedBox(height: AppSpacing.sp2),
              Container(
                height: 12,
                width: 90,
                decoration: BoxDecoration(
                  color: tokens.color('track-bg'),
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

/// 筛选 chip（**视觉高 35dp、热区 ≥44dp、圆角 12dp、选中 plum 底白字 600**）。
class DataCenterChip extends StatelessWidget {
  /// 构造 chip。
  const DataCenterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// chip 文案。
  final String label;

  /// 是否选中。
  final bool selected;

  /// 点击回调。
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.all(tokens.radius('r-sm')),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp3,
          vertical: AppSpacing.sp2,
        ),
        child: Container(
          height: 35,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp3),
          decoration: BoxDecoration(
            color: selected ? tokens.color('primary') : tokens.color('surface'),
            borderRadius: BorderRadius.all(tokens.radius('r-sm')),
            border: Border.all(
              color: selected
                  ? tokens.color('primary')
                  : tokens.color('line-2'),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? tokens.color('chart-text')
                  : tokens.color('text-2'),
            ),
          ),
        ),
      ),
    );
  }
}

/// 详情字段行（label 13dp `--text-sub` / value 15dp `--text`）。
class DataCenterFieldTile extends StatelessWidget {
  /// 构造字段行。
  const DataCenterFieldTile({super.key, required this.field});

  /// 字段数据。
  final DataCenterField field;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Text(
              field.label,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('text-sub'),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sp3),
          Expanded(
            child: Text(
              field.value,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                height: AppFontScale.body.lineHeight,
                color: tokens.color('text'),
                fontFeatures: field.numeric
                    ? const <FontFeature>[FontFeature.tabularFigures()]
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶栏（**返回 + 标题 + 可选动作**；标题用衬线 20dp/700）。
class DataCenterAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// 构造顶栏。
  const DataCenterAppBar({super.key, required this.title, this.actions});

  /// 标题文本。
  final String title;

  /// 动作区（如「新增」文字钮；≥44dp 热区由调用方保证）。
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AppBar(
      backgroundColor: tokens.color('bg'),
      foregroundColor: tokens.color('text'),
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      actions: actions,
      title: Text(
        title,
        style: TextStyle(
          fontSize: AppFontScale.h2.size,
          fontWeight: AppFontScale.h2.weight,
          fontFamily: 'serif',
          fontFamilyFallback: AppFontScale.serifStack,
          color: tokens.color('text'),
        ),
      ),
    );
  }
}
