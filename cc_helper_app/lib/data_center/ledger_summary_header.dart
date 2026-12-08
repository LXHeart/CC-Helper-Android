import 'package:material_ui/material_ui.dart';

import '../agent/ledger_summary.dart';
import '../agent/tools/ledger_tools.dart' show formatMoney;
import '../tokens/app_tokens.dart';

/// 与明细使用同一份已筛选记录的紧凑汇总，随列表滚动。
class LedgerSummaryHeader extends StatelessWidget {
  /// 构造当前筛选的汇总区。
  const LedgerSummaryHeader({
    super.key,
    required this.summary,
    required this.scope,
  });

  /// 完整筛选集合的金额和笔数。
  final LedgerSummary summary;

  /// 真实生效的月份、方向和分类。
  final String scope;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final labelStyle = TextStyle(
      fontSize: AppFontScale.bodySmall.size,
      height: AppFontScale.bodySmall.lineHeight,
      color: tokens.color('sub'),
    );
    final valueStyle = TextStyle(
      fontSize: AppFontScale.rowTitle.size,
      fontWeight: FontWeight.w600,
      color: tokens.color('text'),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final values = <(String, String)>[
      ('支出', formatMoney(summary.outCents)),
      ('收入', formatMoney(summary.incomeCents)),
      ('结余', formatMoney(summary.balanceCents)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            scope,
            key: const Key('ledger-summary-scope'),
            style: labelStyle,
          ),
          const SizedBox(height: 8),
          Text(
            '${summary.count} 笔记录',
            key: const Key('ledger-summary-count'),
            style: labelStyle,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              var longest = 0.0;
              for (final (_, value) in values) {
                final painter = TextPainter(
                  text: TextSpan(
                    text: value,
                    style: DefaultTextStyle.of(context).style.merge(valueStyle),
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout();
                if (painter.width > longest) longest = painter.width;
                painter.dispose();
              }
              // 按真实金额和字号决定列数，不用缩字或省略号藏掉金额。
              final available = constraints.maxWidth;
              final columns = longest <= (available - 24) / 3
                  ? 3
                  : longest <= (available - 12) / 2
                  ? 2
                  : 1;
              final width = (available - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, value) in values)
                    SizedBox(
                      width: width,
                      child: MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: labelStyle),
                            const SizedBox(height: 6),
                            Text(
                              value,
                              key: Key('ledger-summary-$label'),
                              style: valueStyle,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
