import 'package:material_ui/material_ui.dart';

import '../core_logic/core/core.dart' show CoreRecord, trendRange;
import '../core_logic/sleep/sleep.dart' as sleep;
import '../core_logic/weight/weight.dart' as weight;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart' show todayIso;
import 'data_center_widgets.dart';

/// 体重和睡眠共用的区间选择、图表及文字明细。
class HealthTrendChart extends StatefulWidget {
  /// 体重按克保存，按用户选择的单位展示。
  const HealthTrendChart.weight({
    super.key,
    required this.records,
    required String unit,
    this.todayKey,
    this.targetGrams,
  }) : weightUnit = unit;

  /// 睡眠按分钟计算，明细附带入睡和起床时间。
  const HealthTrendChart.sleep({
    super.key,
    required this.records,
    this.todayKey,
  }) : weightUnit = null,
       targetGrams = null;

  /// 已按日期、创建时间和 id 升序排列的记录。
  final List<CoreRecord> records;

  /// 设备本地日期，省略时使用当前日期。
  final String? todayKey;

  /// 体重显示单位，睡眠图没有此项。
  final String? weightUnit;

  /// 用户设置的目标体重，单位为克。
  final int? targetGrams;

  @override
  State<HealthTrendChart> createState() => _HealthTrendChartState();
}

class _HealthTrendChartState extends State<HealthTrendChart> {
  int? _days = 30;
  String? _selectedId;
  bool _expanded = false;

  String get _prefix =>
      widget.weightUnit == null ? 'sleep-trend' : 'weight-trend';
  String get _subject => widget.weightUnit == null ? '睡眠' : '体重';
  String _label(int? days) => days == null ? '全部' : '近 $days 天';

  String _detail(CoreRecord row) {
    final unit = widget.weightUnit;
    if (unit != null) return _formatGrams(row['weightG'], unit);
    return '${sleep.sleepFormatDuration(row['minutes'] as int?)}'
        '（${row['bedtime']}–${row['wakeTime']}）';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final dateKey = widget.todayKey ?? todayIso();
    final records = widget.records;
    final points = trendRange(records, _days, dateKey);
    final latest = records.lastOrNull;
    final selected = points.where((p) => p['id'] == _selectedId).firstOrNull;
    final parsed = DateTime.tryParse(dateKey) ?? DateTime.now();
    final today = DateTime(parsed.year, parsed.month, parsed.day);
    final startDate = _rangeStart(points, today, _days);
    final unit = widget.weightUnit;
    final metrics = <(String, String)>[];
    final List<int> ticks;
    final String axisTitle;
    final String description;
    int? target;
    int? average;
    if (unit == null) {
      ticks = _sleepTicks(points);
      final stats = sleep.sleepStatsInRange(points);
      final change = stats?['changeMinutes'] as int?;
      final mean = sleep.sleepFormatDuration(stats?['avgMinutes'] as int?);
      axisTitle = '睡眠时长';
      description = '平均$mean';
      if (latest != null) {
        metrics.add((
          '最新时长',
          sleep.sleepFormatDuration(latest['minutes'] as int?),
        ));
        if (points.length != 1) {
          metrics.add((
            '区间变化',
            change == null ? '—' : sleep.sleepFormatChange(change),
          ));
        }
        if (records.length >= 2) {
          metrics.add(('区间平均', stats == null ? '—' : mean));
        }
      }
    } else {
      final ma7 = weight.weightMa7Ordered(records);
      final axis = _weightAxis(points, widget.targetGrams, ma7);
      ticks = axis.ticks;
      target = axis.target;
      average = axis.average;
      axisTitle = '体重（${_unitName(unit)}）';
      final lastValue = _formatGrams(latest?['weightG'], unit);
      description = '单位${_unitName(unit)}，最新$lastValue';
      if (latest != null) {
        metrics.add(('最新体重', lastValue));
        if (points.length != 1) {
          final change = weight.weightChangeInRange(points);
          metrics.add(('区间变化', _formatChange(change?['grams'], unit)));
        }
        if (ma7 != null) {
          metrics.add(('7 日均值 · 最近 7 条记录', _formatGrams(ma7, unit)));
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp3,
      ),
      child: KeyedSubtree(
        key: Key('$_prefix-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.sp1,
              runSpacing: AppSpacing.sp1,
              children: <Widget>[
                for (final days in const [7, 30, 90, null])
                  DataCenterChip(
                    key: Key('$_prefix-range-${days ?? 'all'}'),
                    label: _label(days),
                    selected: _days == days,
                    onTap: () => setState(() {
                      _days = days;
                      _selectedId = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            DataCenterCard(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '记录趋势',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: tokens.color('text'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (latest != null) ...<Widget>[
                      if (target != null)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.sp1),
                          child: Text(
                            '目标 ${_formatGrams(target, unit!)}',
                            key: Key('$_prefix-target-label'),
                            style: TextStyle(
                              fontSize: AppFontScale.micro.size,
                              color: tokens.color('ok'),
                            ),
                          ),
                        ),
                      Text(
                        '${_label(_days)}记录 ${points.length} 条',
                        key: Key('$_prefix-count'),
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          color: tokens.color('sub'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sp3),
                      _metrics(tokens, metrics),
                    ],
                    const SizedBox(height: AppSpacing.sp2),
                    if (selected != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          key: Key('$_prefix-selected'),
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sp3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.color('blue-bg'),
                            borderRadius: BorderRadius.all(
                              tokens.radius('r-pill'),
                            ),
                          ),
                          child: Text(
                            '${_shortDate(selected['date'] as String)} · '
                            '${_detail(selected)}',
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('blue-d'),
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (points.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sp2,
                        ),
                        child: Text(
                          records.isEmpty
                              ? '记满 2 条$_subject后展示趋势图'
                              : _days == 7
                              ? '近 7 天暂无记录，可切换到 30 天、90 天或全部'
                              : _days == 30
                              ? '近 30 天暂无记录，可切换到 90 天或全部'
                              : _days == 90
                              ? '近 90 天暂无记录，可切换到全部'
                              : '当前区间暂无记录',
                          key: Key('$_prefix-empty-message'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            height: AppFontScale.bodySmall.lineHeight,
                            color: tokens.color('sub'),
                          ),
                        ),
                      )
                    else ...<Widget>[
                      Text(
                        axisTitle,
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          color: tokens.color('sub'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sp1),
                      _chart(
                        _TrendPainter(
                          points: points,
                          ticks: ticks,
                          unit: unit,
                          startDate: startDate,
                          endDate: today,
                          selectedId: _selectedId,
                          targetGrams: target,
                          ma7Grams: average,
                          tokens: tokens,
                        ),
                        '${_label(_days)}$_subject趋势图，${points.length} 条记录，$description',
                      ),
                      if (points.length == 1)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.sp1),
                          child: Text(
                            '再记 1 条即可连成趋势线',
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('sub'),
                            ),
                          ),
                        ),
                      if (unit != null) ...[
                        const SizedBox(height: AppSpacing.sp1),
                        _legend(tokens, average, target),
                      ],
                    ],
                    const SizedBox(height: AppSpacing.sp1),
                    Semantics(
                      button: true,
                      expanded: _expanded,
                      label: _expanded ? '收起区间数据' : '查看区间数据',
                      child: InkWell(
                        key: Key('$_prefix-expand'),
                        onTap: () => setState(() => _expanded = !_expanded),
                        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _expanded ? '收起区间数据' : '查看区间数据',
                              style: TextStyle(
                                fontSize: AppFontScale.action.size,
                                fontWeight: AppFontScale.action.weight,
                                color: tokens.color('blue-d'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_expanded)
                      Column(
                        key: Key('$_prefix-data'),
                        children: <Widget>[
                          for (final point in points)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.sp1,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      point['date'] as String,
                                      style: TextStyle(
                                        fontSize: AppFontScale.bodySmall.size,
                                        color: tokens.color('sub'),
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sp2),
                                  Text(
                                    _detail(point),
                                    key: Key('$_prefix-data-${point['id']}'),
                                    style: TextStyle(
                                      fontSize: AppFontScale.bodySmall.size,
                                      color: tokens.color('text'),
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
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart(_TrendPainter painter, String label) => SizedBox(
    height: 190,
    width: double.infinity,
    child: LayoutBuilder(
      builder: (context, constraints) {
        void select(Offset position) {
          final id = painter.nearest(position, constraints.biggest, _days);
          if (id == null || id == _selectedId) return;
          setState(() => _selectedId = id);
        }

        return Semantics(
          container: true,
          image: true,
          label: label,
          child: GestureDetector(
            key: Key('$_prefix-chart-gesture'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => select(details.localPosition),
            onHorizontalDragUpdate: (details) => select(details.localPosition),
            child: CustomPaint(
              key: Key('$_prefix-chart'),
              isComplex: true,
              painter: painter,
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    ),
  );

  Widget _metrics(AppTokenSet tokens, List<(String, String)> values) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 260;
          final width = narrow
              ? constraints.maxWidth
              : (constraints.maxWidth - AppSpacing.sp2 * 2) / 3;
          final cells = [
            for (final (label, value) in values)
              SizedBox(
                width: width,
                child: _metric(tokens, label, value, alignBottom: !narrow),
              ),
          ];
          if (narrow) {
            return Wrap(
              spacing: AppSpacing.sp2,
              runSpacing: AppSpacing.sp2,
              children: cells,
            );
          }
          // 标签换行时，三列的数值仍然贴底对齐。
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sp2,
              children: cells,
            ),
          );
        },
      );

  Widget _metric(
    AppTokenSet tokens,
    String label,
    String value, {
    bool alignBottom = false,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: alignBottom
        ? MainAxisAlignment.spaceBetween
        : MainAxisAlignment.start,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: AppSpacing.sp1),
      Text(
        value,
        maxLines: 2,
        style: TextStyle(
          fontSize: AppFontScale.body.size,
          fontWeight: FontWeight.w600,
          color: tokens.color('text'),
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    ],
  );

  Widget _legend(AppTokenSet tokens, int? ma7, int? target) {
    final items = <(String, String, String)>[
      ('record', 'blue', '记录'),
      if (ma7 != null) ('line', 'sub', '最近 7 条均值'),
      if (target != null) ('line', 'ok', '目标'),
    ];
    return Wrap(
      spacing: AppSpacing.sp3,
      runSpacing: AppSpacing.sp1,
      children: <Widget>[
        for (final (kind, colorName, label) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _legendMark(tokens, kind, colorName),
              const SizedBox(width: AppSpacing.sp1),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// 图例样例与图上的标记同形，读者才能在图上对上号：记录是与数据点同外径、
  /// 同描边的空心圆环，均值与目标是虚线段。
  Widget _legendMark(AppTokenSet tokens, String kind, String colorName) {
    if (kind == 'record') {
      return Container(
        key: const Key('weight-trend-legend-record'),
        width: _TrendPainter._markOuter * 2,
        height: _TrendPainter._markOuter * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tokens.color('card'),
          border: Border.all(
            color: tokens.color(colorName),
            width: _TrendPainter._dotStroke,
          ),
        ),
      );
    }
    return SizedBox(
      key: Key('weight-trend-legend-line-$colorName'),
      height: _TrendPainter._markOuter * 2,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var dash = 0; dash < 2; dash++) ...<Widget>[
              if (dash > 0) const SizedBox(width: _TrendPainter._dashGap),
              Container(
                width: _TrendPainter._dashWidth,
                height: _TrendPainter._dashStroke,
                color: tokens.color(colorName),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.points,
    required this.ticks,
    required this.unit,
    required this.startDate,
    required this.endDate,
    required this.selectedId,
    required this.targetGrams,
    required this.ma7Grams,
    required this.tokens,
  });

  final List<CoreRecord> points;
  final List<int> ticks;
  final String? unit;
  final DateTime startDate;
  final DateTime endDate;
  final String? selectedId;
  final int? targetGrams;
  final int? ma7Grams;
  final AppTokenSet tokens;

  static const double _left = 56;
  static const double _right = 8;
  static const double _top = 10;

  /// 最下一档纵轴刻度的文字会垂到横轴线下方约半个字高；横轴日期标签要
  /// 排在它下面并留出空隙，否则原点角落里两个标签（如「71」与「10-25」）贴在一起。
  static const double _bottom = 31;

  /// 纵轴刻度字右缘到绘图区左缘的留白。首末数据点画在绘图区左右边缘上，
  /// 圆环外缘会探出 [_markOuter]；留白不够时最左侧的点会盖住刻度字
  /// （真机上「74」的个位被圆环压住）。
  static const double _tickGap = 10;
  static const double _dotRadius = 4;
  static const double _dotStroke = 2;

  /// 普通数据点圆环的外缘半径（描边骑在半径上，内外各占一半）。
  static const double _markOuter = _dotRadius + _dotStroke / 2;
  static const double _dashWidth = 5.0;
  static const double _dashGap = 4.0;
  static const double _dashStroke = 1.5;

  // 每个日期只解析一次。同日记录在有序列表中连续，按原间距左右展开。
  List<({Offset center, DateTime day})> _positions(Size size, int? days) {
    final width = size.width - _left - _right;
    final height = size.height - _top - _bottom;
    if (width <= 0 ||
        height <= 0 ||
        ticks.length < 2 ||
        ticks.last <= ticks.first) {
      return const [];
    }
    final span =
        days ?? (endDate.difference(startDate).inDays + 1).clamp(1, 100000);
    final maxOffset = (span - 1).clamp(1, 100000).toDouble();
    final key = unit == null ? 'minutes' : 'weightG';
    final result = <({Offset center, DateTime day})>[];
    var start = 0;
    while (start < points.length) {
      final date = points[start]['date'] as String;
      final day = DateTime.parse(date);
      var end = start + 1;
      while (end < points.length && points[end]['date'] == date) {
        end++;
      }
      final intervals = end - start - 1;
      final spread = (intervals * 3.0).clamp(0.0, 6.0);
      var x = _left + day.difference(startDate).inDays / maxOffset * width;
      if (x - spread < _left) x = _left + spread;
      if (x + spread > _left + width) x = _left + width - spread;
      for (var i = start; i < end; i++) {
        final fraction = intervals == 0 ? 0.5 : (i - start) / intervals;
        final dx = x + (fraction - 0.5) * spread * 2;
        final dy = _yFor(points[i][key] as num, size);
        result.add((center: Offset(dx, dy), day: day));
      }
      start = end;
    }
    return result;
  }

  double _yFor(num value, Size size) =>
      size.height -
      _bottom -
      (value - ticks.first) /
          (ticks.last - ticks.first) *
          (size.height - _top - _bottom);

  String? nearest(Offset position, Size size, int? days) {
    final locations = _positions(size, days);
    var distance = double.infinity;
    String? selected;
    for (var i = 0; i < locations.length; i++) {
      final d = (locations[i].center - position).distanceSquared;
      if (d < distance) {
        selected = points[i]['id'] as String?;
        distance = d;
      }
    }
    return selected;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final positions = _positions(size, null);
    if (positions.isEmpty) return;
    const chartLeft = _left;
    final chartRight = size.width - _right;
    final chartBottom = size.height - _bottom;
    final lineColor = tokens.color('blue');
    final selectedColor = tokens.color('blue-d');
    final labelColor = tokens.color('sub');
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final tickLabels = unit == null
        ? sleep.sleepTickLabels(ticks)
        : weightTickLabels(ticks, unit!);
    final gridPaint = Paint()
      ..color = tokens.color('line')
      ..strokeWidth = 1;
    for (var index = 0; index < ticks.length; index++) {
      final y = _yFor(ticks[index], size);
      canvas.drawLine(Offset(chartLeft, y), Offset(chartRight, y), gridPaint);
      _drawText(
        canvas,
        textPainter,
        tickLabels[index],
        Offset(_left - _tickGap, y),
        labelColor,
        maxWidth: _left - _tickGap - 2,
        canvasWidth: size.width,
      );
    }

    void reference(int? value, Color color) {
      if (value == null || value < ticks.first || value > ticks.last) return;
      final y = _yFor(value, size);
      _drawDashedLine(
        canvas,
        Offset(chartLeft, y),
        Offset(chartRight, y),
        color,
      );
    }

    reference(ma7Grams, labelColor);
    reference(targetGrams, tokens.color('ok'));

    final line = Paint()
      ..color = lineColor
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < positions.length; i++) {
      final previous = positions[i - 1];
      final current = positions[i];
      if (current.day.difference(previous.day).inDays <= 1) {
        canvas.drawLine(previous.center, current.center, line);
      }
    }
    final fill = Paint();
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _dotStroke;
    final background = tokens.color('card');
    for (var i = 0; i < positions.length; i++) {
      final center = positions[i].center;
      final selected = points[i]['id'] == selectedId;
      final radius = selected ? _dotRadius + 1 : _dotRadius;
      fill.color = selected ? selectedColor : background;
      border.color = selected ? selectedColor : lineColor;
      canvas.drawCircle(center, radius, fill);
      canvas.drawCircle(center, radius, border);
    }

    // 横轴依次标首、末、中三个点；记录挤在一起时相邻两个日期会互相压住
    // （只记过两三条，或「全部」区间里记录集中在近期），放不下的不标。
    Rect dateLabel(int index, {bool dryRun = false}) => _drawText(
      canvas,
      textPainter,
      _shortDate(points[index]['date'] as String),
      Offset(positions[index].center.dx, chartBottom + 10),
      labelColor,
      maxWidth: 48,
      centered: true,
      canvasWidth: size.width,
      dryRun: dryRun,
    );

    for (final index in weightSpacedLabels(
      <int>{0, points.length - 1, points.length ~/ 2}.toList(),
      (index) => dateLabel(index, dryRun: true),
    )) {
      dateLabel(index);
    }
    textPainter.dispose();
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _dashStroke;
    var x = start.dx;
    while (x < end.dx) {
      final next = (x + _dashWidth).clamp(start.dx, end.dx).toDouble();
      canvas.drawLine(Offset(x, start.dy), Offset(next, end.dy), paint);
      x = next + _dashGap;
    }
  }

  /// 排好版后返回文字实际占的矩形；[dryRun] 为 true 时只排版不落笔，
  /// 供调用方先判断放不放得下。
  Rect _drawText(
    Canvas canvas,
    TextPainter painter,
    String text,
    Offset anchor,
    Color color, {
    required double maxWidth,
    required double canvasWidth,
    bool centered = false,
    bool dryRun = false,
  }) {
    painter.text = TextSpan(
      text: text,
      style: TextStyle(fontSize: AppFontScale.micro.size, color: color),
    );
    painter.layout(maxWidth: maxWidth);
    final x =
        (centered ? anchor.dx - painter.width / 2 : anchor.dx - painter.width)
            .clamp(0.0, canvasWidth - painter.width)
            .toDouble();
    final y = centered ? anchor.dy : anchor.dy - painter.height / 2;
    if (!dryRun) painter.paint(canvas, Offset(x, y));
    return Rect.fromLTWH(x, y, painter.width, painter.height);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.ticks != ticks ||
      oldDelegate.unit != unit ||
      oldDelegate.startDate != startDate ||
      oldDelegate.endDate != endDate ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.targetGrams != targetGrams ||
      oldDelegate.ma7Grams != ma7Grams ||
      oldDelegate.tokens != tokens;
}

/// 纵轴各档刻度的标签文字：整档取整显示，取整后出现重复（不足 1 公斤一档时
/// 72.0 与 72.5 都是「72」）就逐位加小数，直到互不重复。磅始终带 1 位小数。
List<String> weightTickLabels(List<int> ticks, String unit) {
  List<String> at(int decimals) => <String>[
    for (final tick in ticks)
      weight.weightFromGrams(tick, unit)?.toStringAsFixed(decimals) ?? '',
  ];
  var decimals = unit == weight.weightUnitLb ? 1 : 0;
  var labels = at(decimals);
  // 刻度最小 100 g，换算成公斤 / 斤 / 磅后 1 位小数就能区分；上限只是兜底。
  while (labels.toSet().length < labels.length && decimals < 3) {
    decimals += 1;
    labels = at(decimals);
  }
  return labels;
}

/// 按 [candidates] 的顺序逐个保留标签：标签实际占的矩形（[extent]）与已保留的
/// 标签间隙不足 4 逻辑像素的跳过。横轴候选是首、末、中三个点，记录挤在
/// 一起时后两个日期会互相压住，不如只留放得下的。
List<int> weightSpacedLabels(
  List<int> candidates,
  Rect Function(int index) extent,
) {
  final kept = <Rect>[];
  final indices = <int>[];
  for (final index in candidates) {
    final rect = extent(index);
    if (kept.any((other) => rect.inflate(4).overlaps(other))) continue;
    kept.add(rect);
    indices.add(index);
  }
  return indices;
}

({List<int> ticks, int? target, int? average}) _weightAxis(
  List<CoreRecord> points,
  int? target,
  int? average,
) {
  if (points.isEmpty) {
    return (ticks: const <int>[], target: null, average: null);
  }
  var low = points.first['weightG'] as int;
  var high = low;
  for (final point in points) {
    final value = point['weightG'] as int;
    if (value < low) low = value;
    if (value > high) high = value;
  }
  final margin = low == high ? 1500 : ((high - low) * 0.25).round();
  bool visible(int? value) =>
      value != null && value >= low - margin && value <= high + margin;
  // 参考线用原始区间判断，坐标轴按目标、均值的次序逐次扩展。
  final targetLine = visible(target) ? target : null;
  final averageLine = points.length >= 3 && visible(average) ? average : null;
  for (final value in [target, average]) {
    if (value == null || !visible(value)) continue;
    if (value < low) low = value;
    if (value > high) high = value;
  }
  return (
    ticks: weight.weightAxisTicks(low, high, 4),
    target: targetLine,
    average: averageLine,
  );
}

List<int> _sleepTicks(List<CoreRecord> points) {
  if (points.isEmpty) return const <int>[];
  final minutes = points.map((point) => point['minutes'] as int).toList();
  var minM = minutes.reduce((a, b) => a < b ? a : b);
  var maxM = minutes.reduce((a, b) => a > b ? a : b);
  final spread = maxM - minM;
  final margin = spread == 0 ? 60 : (spread * 0.25).round();
  minM -= margin;
  maxM += margin;
  return sleep.sleepAxisTicks(minM, maxM, 4);
}

DateTime _rangeStart(List<CoreRecord> points, DateTime today, int? days) {
  if (days != null) {
    return DateTime(today.year, today.month, today.day - days + 1);
  }
  if (points.isEmpty) return today;
  final first = DateTime.parse(points.first['date'] as String);
  return first.isBefore(today) ? first : today;
}

String _formatGrams(Object? grams, String unit) {
  final value = weight.weightFromGrams(grams, unit);
  if (value == null) return '—';
  final decimals = unit == weight.weightUnitLb ? 2 : 1;
  return '${value.toStringAsFixed(decimals)} ${_unitName(unit)}';
}

String _formatChange(Object? grams, String unit) {
  if (grams is! num) return '—';
  final value = weight.weightFromGrams(grams.abs(), unit);
  if (value == null) return '—';
  final sign = grams < 0 ? '−' : '+';
  final decimals = unit == weight.weightUnitLb ? 2 : 1;
  return '$sign${value.toStringAsFixed(decimals)} ${_unitName(unit)}';
}

String _unitName(String unit) => switch (unit) {
  weight.weightUnitKg => 'kg',
  weight.weightUnitJin => '斤',
  weight.weightUnitLb => 'lb',
  _ => unit,
};

String _shortDate(String date) =>
    date.length >= 10 ? date.substring(5, 10) : date;
