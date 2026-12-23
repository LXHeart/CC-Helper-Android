import 'package:material_ui/material_ui.dart';

import '../agent/ledger_summary.dart';
import '../agent/tools/ledger_tools.dart' show formatMoney;
import '../tokens/app_tokens.dart';
import 'data_center_widgets.dart';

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
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: tokens.color('text'),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final values = <(String, String)>[
      ('支出', formatMoney(summary.outCents)),
      ('收入', formatMoney(summary.incomeCents)),
      ('结余', formatMoney(summary.balanceCents)),
    ];
    return DataCenterCard(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      borderRadius: BorderRadius.circular(13),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                Text(
                  scope,
                  key: const Key('ledger-summary-scope'),
                  style: labelStyle,
                ),
                Text(
                  '${summary.count} 笔记录',
                  key: const Key('ledger-summary-count'),
                  style: labelStyle,
                ),
              ],
            ),
            const SizedBox(height: 3),
            LayoutBuilder(
              builder: (context, constraints) {
                var longest = 0.0;
                for (final (_, value) in values) {
                  final painter = TextPainter(
                    text: TextSpan(
                      text: value,
                      style: DefaultTextStyle.of(context).style
                          .merge(valueStyle),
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
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 3,
                            children: [
                              Text(label, style: labelStyle),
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
      ),
    );
  }
}
