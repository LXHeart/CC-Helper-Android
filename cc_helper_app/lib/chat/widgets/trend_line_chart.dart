// ============================================================================
// chat/widgets/trend_line_chart.dart —— 六个月支出 / 收入趋势折线图
// （批 9 · U1 / AD-022 / D00d · TOOL-AC-27~29）
// ----------------------------------------------------------------------------
// 依据：需求稿 §4.4（折线图硬约束）+ ledger F-05 B6/B12（趋势口径与 k 缩写）
//
// 【硬约束（与画法无关，本组件逐条落实）】
//   · 6 个点 = 所选月及向前 5 个自然月，升序，末位 = 所选月；月份画在下方；
//   · 点间连线；纵轴自 0 起；金额悬殊时月份与金额仍可读；
//   · **零支出月**画在基线 0 并标「无支出」，不留缺口、不画成非零值；
//   · 点上金额用 k 缩写（k = 千元；达到 1000 元才用，最多 1 位小数），
//     **完整金额**经「逐月金额」展开区可读（文字等价物；读屏可由
//     Semantics 标签取到全部逐月值）；
//   · 无评价（不画预算线、不标超支 / 节省）。
// 【零月画法 / 尺寸档位归设计席（§9 Q7）；本实现为工程默认画法，原型确认后
//   只调视觉参数，不动数据口径。】
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../agent/cards.dart';
import '../../agent/tools/ledger_tools.dart' as ledger show formatMoney;
import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';

/// 点上金额的 k 缩写（F05-B12：k = 千元；达到 1000 元才用 k；最多 1 位小数；
/// 缩写不参与汇总）。零月返回空串（由「无支出」标签替代）。
String trendKAmount(int fen) {
  if (fen <= 0) return '';
  if (fen < 100000) {
    // 未到 1000 元不用 k → 直接给两位小数完整形态（与完整金额口径一致）。
    return '¥${(fen / 100).toStringAsFixed(2)}';
  }
  final k = fen / 100000;
  final text = k >= 100
      ? k.toStringAsFixed(0)
      : k
            .toStringAsFixed(1)
            .replaceAll(RegExp(r'\.0$'), '')
            .replaceAll(RegExp(r'\.$'), '');
  return '$text k';
}

/// 完整人民币金额（逐月金额展开区 / 读屏用；零月 → 「无支出」可读说明）。
/// ⚠️ 与工具层同一金额口径（含千位逗号，TOOL-AC-28：¥1,200.00 可读）。
String trendFullAmount(int fen) => fen <= 0 ? '无支出' : ledger.formatMoney(fen);

/// `YYYY-MM` → 短月份标签（跨年点带两位年，如 2025-12 → 25-12）。
String trendMonthLabel(String month) {
  final parts = month.split('-');
  if (parts.length != 2) return month;
  final year = parts[0];
  return year.length == 4 ? '${year.substring(2)}-${parts[1]}' : month;
}

/// 六个月趋势折线图（纯展示；数值权威在工具数据的字段区）。
class TrendLineChart extends StatefulWidget {
  /// 构造趋势折线图。
  const TrendLineChart({super.key, required this.points, required this.tokens});

  /// 趋势点（升序；约定 6 位 = 所选月及向前 5 个自然月）。
  final List<TrendPoint> points;

  /// 应用令牌（深浅两套由外层主题决定；深色三档覆盖见验收层）。
  final AppTokenSet tokens;

  @override
  State<TrendLineChart> createState() => _TrendLineChartState();
}

class _TrendLineChartState extends State<TrendLineChart> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final points = widget.points;
    final lineColor = tokens.color('accent-4');
    final textMain = tokens.color('text');
    final textSub = tokens.color('sub');
    final gridColor = tokens.color('block2');

    return Semantics(
      label: '趋势折线图，${_semanticsSummary(points)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 120,
            width: double.infinity,
            child: CustomPaint(
              painter: _TrendPainter(
                points: points,
                lineColor: lineColor,
                labelColor: textMain,
                zeroColor: textSub,
                gridColor: gridColor,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            key: const Key('trend-chart-months'),
            children: <Widget>[
              for (final point in points)
                Expanded(
                  child: Text(
                    trendMonthLabel(point.month),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      height: AppFontScale.micro.lineHeight,
                      color: textSub,
                    ),
                  ),
                ),
            ],
          ),
          // 「逐月金额」展开区 = 逐月完整金额的**文字等价物**（TOOL-AC-29：
          // 读屏或展开可得；缺省收起，不与图抢高度）。
          InkWell(
            key: const Key('trend-chart-expand'),
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.all(tokens.radius('r-xs')),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    _expanded ? '收起逐月金额' : '逐月金额',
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
          ),
          if (_expanded)
            Container(
              key: const Key('trend-chart-amounts'),
              padding: const EdgeInsets.only(top: 2),
              child: Column(
                children: <Widget>[
                  for (final point in points)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              trendMonthLabel(point.month),
                              style: TextStyle(
                                fontSize: AppFontScale.bodySmall.size,
                                height: AppFontScale.bodySmall.lineHeight,
                                color: textSub,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            trendFullAmount(point.amountFen),
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              height: AppFontScale.bodySmall.lineHeight,
                              color: textMain,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 读屏摘要（逐月「月份 金额」全量文字等价物）。
  static String _semanticsSummary(List<TrendPoint> points) {
    return points
        .map(
          (p) => '${trendMonthLabel(p.month)} ${trendFullAmount(p.amountFen)}',
        )
        .join('，');
  }
}

/// 折线绘制（纵轴自 0；零月画在基线并标「无支出」；点上标 k 缩写金额）。
class _TrendPainter extends CustomPainter {
  /// 构造绘制器。
  _TrendPainter({
    required this.points,
    required this.lineColor,
    required this.labelColor,
    required this.zeroColor,
    required this.gridColor,
  });

  final List<TrendPoint> points;
  final Color lineColor;
  final Color labelColor;
  final Color zeroColor;
  final Color gridColor;

  static const double _topPad = 22; // 点上金额标签的净空
  static const double _bottomPad = 4; // 基线净空
  static const double _zeroLabelPad = 16; // 零月「无支出」标签区

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final n = points.length;
    final baseline = size.height - _bottomPad - _zeroLabelPad;
    final usableHeight = baseline - _topPad;
    if (usableHeight <= 0) return;
    var maxFen = 0;
    for (final p in points) {
      if (p.amountFen > maxFen) maxFen = p.amountFen;
    }
    // 纵轴自 0 起；全零时不做除法（全部画在基线，TOOL-AC-28 零月口径）。
    double yOf(int fen) =>
        maxFen == 0 ? baseline : baseline - usableHeight * fen / maxFen;

    final slots = List<double>.generate(n, (i) {
      final width = size.width / n;
      return width * i + width / 2;
    });

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    // 基线（0 轴）。
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      gridPaint,
    );

    // 连线（零月点在基线上，线照画 → 「不留缺口」）。
    if (n >= 2) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final y = yOf(points[i].amountFen);
        if (i == 0) {
          path.moveTo(slots[i], y);
        } else {
          path.lineTo(slots[i], y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final labelPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < n; i++) {
      final p = points[i];
      final y = yOf(p.amountFen);
      canvas.drawCircle(Offset(slots[i], y), 3, Paint()..color = lineColor);
      final short = trendKAmount(p.amountFen);
      if (short.isNotEmpty) {
        _drawLabel(
          canvas,
          labelPainter,
          short,
          Offset(slots[i], y - 8),
          labelColor,
          size,
          above: true,
        );
      } else {
        // 零月 → 基线下方标「无支出」（可读说明，不画成非零值）。
        _drawLabel(
          canvas,
          labelPainter,
          '无支出',
          Offset(slots[i], baseline + 3),
          zeroColor,
          size,
          above: false,
        );
      }
    }
  }

  /// 锚点居中绘制一个标签（above = 标签在锚点上方；其余在下方）。
  void _drawLabel(
    Canvas canvas,
    TextPainter painter,
    String text,
    Offset anchor,
    Color color,
    Size size, {
    required bool above,
  }) {
    painter.text = TextSpan(
      text: text,
      style: TextStyle(
        fontSize: AppFontScale.micro.size,
        fontWeight: AppFontScale.micro.weight,
        height: AppFontScale.micro.lineHeight,
        color: color,
      ),
    );
    painter.layout();
    final x = (anchor.dx - painter.width / 2).clamp(
      0.0,
      size.width - painter.width,
    );
    final y = above ? anchor.dy - painter.height : anchor.dy;
    painter.paint(canvas, Offset(x, y));
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.zeroColor != zeroColor ||
      oldDelegate.gridColor != gridColor;
}
