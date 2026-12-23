import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core_logic/sleep/sleep.dart' as sleep;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_widgets.dart';

/// 睡眠趋势区间。
enum _SleepTrendRange { days7, days30, days90, all }

/// 睡眠记录的趋势卡片；图表、指标与文字明细共享同一份记录列表。
///
/// ⚠️ 复用 `weight_trend_chart.dart` 的图表模式（区间切换 / 点选 / 展开明细 /
///   横轴三点标签 / 缺测不断线不断点），纵轴改为时长（分钟 → `X小时Y分钟`）；
///   **只呈现事实与趋势，不给健康结论**（无目标线、无均值线之外的评价）。
class SleepTrendCard extends ConsumerStatefulWidget {
  /// 创建睡眠趋势卡片。
  const SleepTrendCard({super.key, required this.data, this.todayKey});

  /// 睡眠记录列表。
  final SleepListData data;

  /// 设备本地今天，格式为 `YYYY-MM-DD`；缺省使用当前本地日期。
  final String? todayKey;

  @override
  ConsumerState<SleepTrendCard> createState() => _SleepTrendCardState();
}

class _SleepTrendCardState extends ConsumerState<SleepTrendCard> {
  _SleepTrendRange _range = _SleepTrendRange.days30;
  String? _selectedId;
  bool _expanded = false;

  String get _today => widget.todayKey ?? todayIso();

  int? get _rangeDays => switch (_range) {
    _SleepTrendRange.days7 => 7,
    _SleepTrendRange.days30 => 30,
    _SleepTrendRange.days90 => 90,
    _SleepTrendRange.all => null,
  };

  List<Map<String, dynamic>> get _records {
    final records = <Map<String, dynamic>>[
      for (final entry in widget.data.entries)
        <String, dynamic>{
          'id': entry.id,
          'date': entry.dateKey,
          'createdAt': entry.createdAt,
          'minutes': entry.minutes,
          'bedtime': entry.bedtime,
          'wakeTime': entry.wakeTime,
        },
    ];
    return sleep.sleepCanonicalOrder(records);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final records = _records;
    final points = sleep.sleepTrendPoints(records, _rangeDays, _today);
    final allPoints = sleep.sleepTrendPoints(records, null, _today);
    final latest = allPoints.isEmpty ? null : allPoints.last;
    final stats = sleep.sleepRangeStats(records, _rangeDays, _today);
    final rangeCount = sleep.sleepInRange(records, _rangeDays, _today).length;
    final selectedMatches = points.where((point) => point['id'] == _selectedId);
    final selected = selectedMatches.isEmpty ? null : selectedMatches.first;
    final parsedToday = DateTime.tryParse(_today) ?? DateTime.now();
    final today = DateTime(
      parsedToday.year,
      parsedToday.month,
      parsedToday.day,
    );
    final startDate = _rangeStart(points, today, _rangeDays);
    final showRangeChange = rangeCount != 1;
    final ticks = _axisTicks(points);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp3,
      ),
      child: KeyedSubtree(
        key: const Key('sleep-trend-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.sp1,
              runSpacing: AppSpacing.sp1,
              children: <Widget>[
                _rangeButton(_SleepTrendRange.days7, '近 7 天', '7'),
                _rangeButton(_SleepTrendRange.days30, '近 30 天', '30'),
                _rangeButton(_SleepTrendRange.days90, '近 90 天', '90'),
                _rangeButton(_SleepTrendRange.all, '全部', 'all'),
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
                      Text(
                        '${_rangeLabel(_range)}记录 ${points.length} 条',
                        key: const Key('sleep-trend-count'),
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          color: tokens.color('sub'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sp3),
                      LayoutBuilder(
                        builder:
                            (BuildContext context, BoxConstraints constraints) {
                              final columns = constraints.maxWidth < 260
                                  ? 1
                                  : 3;
                              final itemWidth = columns == 1
                                  ? constraints.maxWidth
                                  : (constraints.maxWidth -
                                            AppSpacing.sp2 * 2) /
                                        3;
                              final values = <(String, String)>[
                                (
                                  '最新时长',
                                  sleep.sleepFormatDuration(
                                    latest['minutes'] as int?,
                                  ),
                                ),
                                if (showRangeChange)
                                  (
                                    '区间变化',
                                    stats == null ||
                                            stats['changeMinutes'] == null
                                        ? '—'
                                        : sleep.sleepFormatChange(
                                            stats['changeMinutes'] as int?,
                                          ),
                                  ),
                                if (records.length >= 2)
                                  (
                                    '区间平均',
                                    stats == null
                                        ? '—'
                                        : sleep.sleepFormatDuration(
                                            stats['avgMinutes'] as int?,
                                          ),
                                  ),
                              ];
                              if (columns == 1) {
                                return Wrap(
                                  spacing: AppSpacing.sp2,
                                  runSpacing: AppSpacing.sp2,
                                  children: <Widget>[
                                    for (final (label, value) in values)
                                      SizedBox(
                                        width: itemWidth,
                                        child: _metric(tokens, label, value),
                                      ),
                                  ],
                                );
                              }
                              return IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    for (
                                      var index = 0;
                                      index < values.length;
                                      index++
                                    ) ...<Widget>[
                                      if (index > 0)
                                        const SizedBox(width: AppSpacing.sp2),
                                      SizedBox(
                                        width: itemWidth,
                                        child: _metric(
                                          tokens,
                                          values[index].$1,
                                          values[index].$2,
                                          alignBottom: true,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sp2),
                    if (selected != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          key: const Key('sleep-trend-selected'),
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
                            '${sleep.sleepFormatDuration(selected['minutes'] as int?)}'
                            '（${selected['bedtime']}–${selected['wakeTime']}）',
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
                              ? '记满 2 条睡眠后展示趋势图'
                              : _range == _SleepTrendRange.days7
                              ? '近 7 天暂无记录，可切换到 30 天、90 天或全部'
                              : _range == _SleepTrendRange.days30
                              ? '近 30 天暂无记录，可切换到 90 天或全部'
                              : _range == _SleepTrendRange.days90
                              ? '近 90 天暂无记录，可切换到全部'
                              : '当前区间暂无记录',
                          key: const Key('sleep-trend-empty-message'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            height: AppFontScale.bodySmall.lineHeight,
                            color: tokens.color('sub'),
                          ),
                        ),
                      )
                    else ...<Widget>[
                      Text(
                        '睡眠时长',
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          color: tokens.color('sub'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sp1),
                      SizedBox(
                        height: 190,
                        width: double.infinity,
                        child: LayoutBuilder(
                          builder:
                              (
                                BuildContext context,
                                BoxConstraints constraints,
                              ) => Semantics(
                                container: true,
                                image: true,
                                label:
                                    '${_rangeLabel(_range)}睡眠趋势图，${points.length} 条记录，'
                                    '平均${sleep.sleepFormatDuration(stats?['avgMinutes'] as int?)}',
                                child: GestureDetector(
                                  key: const Key('sleep-trend-chart-gesture'),
                                  behavior: HitTestBehavior.opaque,
                                  onTapDown: (TapDownDetails details) =>
                                      _selectNearest(
                                        points,
                                        details.localPosition,
                                        Size(
                                          constraints.maxWidth,
                                          constraints.maxHeight,
                                        ),
                                        today,
                                        startDate,
                                        _axisTicks(points),
                                      ),
                                  onHorizontalDragUpdate:
                                      (DragUpdateDetails details) =>
                                          _selectNearest(
                                            points,
                                            details.localPosition,
                                            Size(
                                              constraints.maxWidth,
                                              constraints.maxHeight,
                                            ),
                                            today,
                                            startDate,
                                            ticks,
                                          ),

                                  child: CustomPaint(
                                    key: const Key('sleep-trend-chart'),
                                    isComplex: true,
                                    painter: _SleepTrendPainter(
                                      points: points,
                                      ticks: _axisTicks(points),
                                      startDate: startDate,
                                      endDate: today,
                                      selectedId: _selectedId,
                                      lineColor: tokens.color('blue'),
                                      selectedColor: tokens.color('blue-d'),
                                      gridColor: tokens.color('line'),
                                      dotFill: tokens.color('card'),
                                      labelColor: tokens.color('sub'),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                        ),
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
                    ],
                    const SizedBox(height: AppSpacing.sp1),
                    Semantics(
                      button: true,
                      expanded: _expanded,
                      label: _expanded ? '收起区间数据' : '查看区间数据',
                      child: InkWell(
                        key: const Key('sleep-trend-expand'),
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
                        key: const Key('sleep-trend-data'),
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
                                    '${sleep.sleepFormatDuration(point['minutes'] as int?)}'
                                    '（${point['bedtime']}–${point['wakeTime']}）',
                                    key: Key('sleep-trend-data-${point['id']}'),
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

  Widget _rangeButton(_SleepTrendRange range, String label, String keySuffix) {
    return DataCenterChip(
      key: Key('sleep-trend-range-$keySuffix'),
      label: label,
      selected: _range == range,
      onTap: () => setState(() {
        _range = range;
        _selectedId = null;
      }),
    );
  }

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

  void _selectNearest(
    List<Map<String, dynamic>> points,
    Offset localPosition,
    Size size,
    DateTime today,
    DateTime start,
    List<int> ticks,
  ) {
    if (points.isEmpty ||
        size.width <= 0 ||
        size.height <= 0 ||
        ticks.length < 2) {
      return;
    }
    const leftInset = _SleepTrendPainter._left;
    const rightInset = _SleepTrendPainter._right;
    const topInset = _SleepTrendPainter._top;
    const bottomInset = _SleepTrendPainter._bottom;
    final plotWidth = size.width - leftInset - rightInset;
    final plotHeight = size.height - topInset - bottomInset;
    if (plotWidth <= 0 || plotHeight <= 0) return;
    final days =
        _rangeDays ??
        (today.difference(start).inDays + 1).clamp(1, 100000).toInt();
    final maxOffset = (days - 1).clamp(1, 100000).toDouble();
    final minMinutes = ticks.first.toDouble();
    final maxMinutes = ticks.last.toDouble();
    if (maxMinutes <= minMinutes) return;
    double pointXOf(Map<String, dynamic> point) =>
        _pointX(points, point, start, maxOffset, leftInset, plotWidth);

    double pointYOf(Map<String, dynamic> point) {
      final minutes = (point['minutes'] as num).toDouble();
      return topInset +
          plotHeight -
          (minutes - minMinutes) / (maxMinutes - minMinutes) * plotHeight;
    }

    final selected = points.reduce((best, point) {
      final bestX = pointXOf(best);
      final pointX = pointXOf(point);
      final bestY = pointYOf(best);
      final pointY = pointYOf(point);
      final bestDistance =
          (bestX - localPosition.dx) * (bestX - localPosition.dx) +
          (bestY - localPosition.dy) * (bestY - localPosition.dy);
      final pointDistance =
          (pointX - localPosition.dx) * (pointX - localPosition.dx) +
          (pointY - localPosition.dy) * (pointY - localPosition.dy);
      return pointDistance < bestDistance ? point : best;
    });
    if (_selectedId == selected['id']) return;
    setState(() => _selectedId = selected['id'] as String?);
  }
}

double _pointX(
  List<Map<String, dynamic>> points,
  Map<String, dynamic> point,
  DateTime start,
  double maxOffset,
  double leftInset,
  double plotWidth,
) {
  final date = DateTime.parse(point['date'] as String);
  final sameDay = points
      .where((candidate) => candidate['date'] == point['date'])
      .toList();
  final dayIndex = sameDay.indexOf(point);
  final dayFraction = sameDay.length <= 1
      ? 0.5
      : dayIndex / (sameDay.length - 1);
  final halfSpread = sameDay.length <= 1
      ? 0.0
      : ((sameDay.length - 1) * 3.0).clamp(0.0, 6.0).toDouble();
  var baseX = leftInset + date.difference(start).inDays / maxOffset * plotWidth;
  if (baseX - halfSpread < leftInset) baseX = leftInset + halfSpread;
  if (baseX + halfSpread > leftInset + plotWidth) {
    baseX = leftInset + plotWidth - halfSpread;
  }
  return baseX + (dayFraction - 0.5) * halfSpread * 2;
}

class _SleepTrendPainter extends CustomPainter {
  _SleepTrendPainter({
    required this.points,
    required this.ticks,
    required this.startDate,
    required this.endDate,
    required this.selectedId,
    required this.lineColor,
    required this.selectedColor,
    required this.gridColor,
    required this.dotFill,
    required this.labelColor,
  });

  final List<Map<String, dynamic>> points;
  final List<int> ticks;
  final DateTime startDate;
  final DateTime endDate;
  final String? selectedId;
  final Color lineColor;
  final Color selectedColor;
  final Color gridColor;
  final Color dotFill;
  final Color labelColor;

  static const double _left = 56;
  static const double _right = 8;
  static const double _top = 10;
  static const double _bottom = 31;
  static const double _tickGap = 10;
  static const double _dotRadius = 4;
  static const double _dotStroke = 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || ticks.length < 2) return;
    const chartLeft = _left;
    final chartRight = size.width - _right;
    const chartTop = _top;
    final chartBottom = size.height - _bottom;
    final chartWidth = chartRight - chartLeft;
    final chartHeight = chartBottom - chartTop;
    if (chartWidth <= 0 || chartHeight <= 0) return;
    final minM = ticks.first.toDouble();
    final maxM = ticks.last.toDouble();
    if (maxM <= minM) return;
    final rangeDays = (endDate.difference(startDate).inDays + 1)
        .clamp(1, 100000)
        .toInt();
    final maxDayOffset = (rangeDays - 1).clamp(1, 100000).toDouble();

    double xFor(Map<String, dynamic> point) =>
        _pointX(points, point, startDate, maxDayOffset, chartLeft, chartWidth);

    double yFor(num minutes) =>
        chartBottom - (minutes - minM) / (maxM - minM) * chartHeight;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final tickLabels = sleep.sleepTickLabels(ticks);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var index = 0; index < ticks.length; index++) {
      final y = yFor(ticks[index]);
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

    for (var index = 1; index < points.length; index++) {
      final previous = points[index - 1];
      final current = points[index];
      final previousDate = DateTime.parse(previous['date'] as String);
      final currentDate = DateTime.parse(current['date'] as String);
      if (currentDate.difference(previousDate).inDays > 1) continue;
      canvas.drawLine(
        Offset(xFor(previous), yFor(previous['minutes'] as num)),
        Offset(xFor(current), yFor(current['minutes'] as num)),
        Paint()
          ..color = lineColor
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }

    for (final point in points) {
      final center = Offset(xFor(point), yFor(point['minutes'] as num));
      final selected = point['id'] == selectedId;
      final radius = selected ? _dotRadius + 1 : _dotRadius;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = selected ? selectedColor : dotFill
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = selected ? selectedColor : lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = _dotStroke,
      );
    }

    Rect dateLabel(int index, {bool dryRun = false}) => _drawText(
      canvas,
      textPainter,
      _shortDate(points[index]['date'] as String),
      Offset(xFor(points[index]), chartBottom + 10),
      labelColor,
      maxWidth: 48,
      centered: true,
      canvasWidth: size.width,
      dryRun: dryRun,
    );

    for (final index in _spacedLabels(
      <int>{0, points.length - 1, points.length ~/ 2}.toList(),
      (index) => dateLabel(index, dryRun: true),
    )) {
      dateLabel(index);
    }
    textPainter.dispose();
  }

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
  bool shouldRepaint(covariant _SleepTrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.ticks != ticks ||
      oldDelegate.startDate != startDate ||
      oldDelegate.endDate != endDate ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.selectedColor != selectedColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.dotFill != dotFill ||
      oldDelegate.labelColor != labelColor;
}

/// 按 [candidates] 的顺序逐个保留标签：与已保留的标签间隙不足 4 逻辑像素的跳过。
List<int> _spacedLabels(List<int> candidates, Rect Function(int index) extent) {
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

List<int> _axisTicks(List<Map<String, dynamic>> points) {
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

DateTime _rangeStart(
  List<Map<String, dynamic>> points,
  DateTime today,
  int? days,
) {
  if (days != null) {
    return DateTime(today.year, today.month, today.day - days + 1);
  }
  if (points.isEmpty) return today;
  final first = DateTime.parse(points.first['date'] as String);
  return first.isBefore(today) ? first : today;
}

String _rangeLabel(_SleepTrendRange range) => switch (range) {
  _SleepTrendRange.days7 => '近 7 天',
  _SleepTrendRange.days30 => '近 30 天',
  _SleepTrendRange.days90 => '近 90 天',
  _SleepTrendRange.all => '全部',
};

String _shortDate(String date) =>
    date.length >= 10 ? date.substring(5, 10) : date;
