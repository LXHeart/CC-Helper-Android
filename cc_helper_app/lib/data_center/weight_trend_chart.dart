import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../core_logic/core/core.dart' as core;
import '../core_logic/weight/weight.dart' as weight;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_widgets.dart';

/// 体重趋势读取目标设置的 Provider，测试可替换而不触碰真实存储。
final FutureProvider<WeightProfile?> weightTrendProfileProvider =
    FutureProvider<WeightProfile?>((Ref ref) async {
      ref.watch(weightRevisionProvider);
      try {
        return await ref.watch(weightRepositoryProvider).profile();
      } on Object {
        return null;
      }
    });

/// 体重趋势区间。
enum _WeightTrendRange { days7, days30, days90, all }

/// 体重记录的趋势卡片；图表、指标与文字明细共享同一份记录列表。
class WeightTrendCard extends ConsumerStatefulWidget {
  /// 创建体重趋势卡片。
  const WeightTrendCard({
    super.key,
    required this.data,
    this.todayKey,
    this.targetGrams,
  });

  /// 体重记录与用户当前显示单位。
  final WeightListData data;

  /// 设备本地今天，格式为 `YYYY-MM-DD`；缺省使用当前本地日期。
  final String? todayKey;

  /// 可选目标体重，单位为克。
  final int? targetGrams;

  @override
  ConsumerState<WeightTrendCard> createState() => _WeightTrendCardState();
}

class _WeightTrendCardState extends ConsumerState<WeightTrendCard> {
  _WeightTrendRange _range = _WeightTrendRange.days30;
  String? _selectedId;
  bool _expanded = false;

  String get _today => widget.todayKey ?? todayIso();

  int? get _rangeDays => switch (_range) {
    _WeightTrendRange.days7 => 7,
    _WeightTrendRange.days30 => 30,
    _WeightTrendRange.days90 => 90,
    _WeightTrendRange.all => null,
  };

  List<Map<String, dynamic>> get _records {
    // WeightEntry 不含 createdAt。读取同一已装载内存库中的原字段以恢复
    // 真实同日时序；不可匹配的记录用 0 占位，再由纯函数按 id 稳定打平。
    final createdAtById = <String, int>{};
    final rawWeights = core.getDB()?['weights'];
    if (rawWeights is List) {
      for (final raw in rawWeights) {
        if (raw is! Map) continue;
        final id = raw['id'];
        final createdAt = raw['createdAt'];
        if (id is String && createdAt is num) {
          createdAtById[id] = createdAt.toInt();
        }
      }
    }
    final records = <Map<String, dynamic>>[
      for (final entry in widget.data.entries)
        <String, dynamic>{
          'id': entry.id,
          'date': entry.dateKey,
          'createdAt': createdAtById[entry.id] ?? 0,
          'weightG': entry.grams,
        },
    ];
    return weight.weightCanonicalOrder(records);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final records = _records;
    final points = weight.weightTrendPoints(records, _rangeDays, _today);
    final allPoints = weight.weightTrendPoints(records, null, _today);
    final latest = allPoints.isEmpty ? null : allPoints.last;
    final ma7 = weight.weightMa7(records);
    final rangeChange = weight.weightRangeChange(records, _rangeDays, _today);
    final ma7Display = records.length >= 2 ? ma7 : null;
    final rangeCount = weight.weightInRange(records, _rangeDays, _today).length;
    final selectedMatches = points.where((point) => point['id'] == _selectedId);
    final selected = selectedMatches.isEmpty ? null : selectedMatches.first;
    final unit = _unitName(widget.data.unit);
    final parsedToday = DateTime.tryParse(_today) ?? DateTime.now();
    final today = DateTime(
      parsedToday.year,
      parsedToday.month,
      parsedToday.day,
    );
    final startDate = _rangeStart(points, today, _rangeDays);
    final profile = ref.watch(weightTrendProfileProvider).value;
    final profileTargetKg = profile?.targetWeightKg;
    final targetGrams =
        widget.targetGrams ??
        (profileTargetKg == null
            ? null
            : (profileTargetKg * weight.weightGPerKg).round());
    final targetMatched =
        targetGrams != null && _referenceInRange(points, targetGrams) != null;
    final showRangeChange = rangeCount != 1;
    final targetLineGrams = _targetInRange(points, targetGrams);
    final ma7LineGrams = points.length >= 3
        ? _referenceInRange(points, ma7)
        : null;
    final ticks = _axisTicks(points, targetGrams, ma7);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp3,
      ),
      child: KeyedSubtree(
        key: const Key('weight-trend-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.sp1,
              runSpacing: AppSpacing.sp1,
              children: <Widget>[
                _rangeButton(_WeightTrendRange.days7, '近 7 天', '7'),
                _rangeButton(_WeightTrendRange.days30, '近 30 天', '30'),
                _rangeButton(_WeightTrendRange.days90, '近 90 天', '90'),
                _rangeButton(_WeightTrendRange.all, '全部', 'all'),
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
                      if (targetMatched)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.sp1),
                          child: Text(
                            '目标 ${_formatGrams(targetGrams, widget.data.unit)}',
                            key: const Key('weight-trend-target-label'),
                            style: TextStyle(
                              fontSize: AppFontScale.micro.size,
                              color: tokens.color('ok'),
                            ),
                          ),
                        ),
                      Text(
                        '${_rangeLabel(_range)}记录 ${points.length} 条',
                        key: const Key('weight-trend-count'),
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
                                  '最新体重',
                                  _formatGrams(
                                    latest['grams'],
                                    widget.data.unit,
                                  ),
                                ),
                                if (showRangeChange)
                                  (
                                    '区间变化',
                                    rangeChange == null
                                        ? '—'
                                        : _formatChange(
                                            rangeChange['grams'],
                                            widget.data.unit,
                                          ),
                                  ),
                                if (records.length >= 2)
                                  (
                                    '7 日均值 · 最近 7 条记录',
                                    ma7Display == null
                                        ? '—'
                                        : _formatGrams(
                                            ma7Display,
                                            widget.data.unit,
                                          ),
                                  ),
                              ];
                              // 窄卡纵排：标签在上、数值紧随其下。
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
                              // 并排时数值一律贴行底：第三项标签偏长会折行（大字号下更甚），
                              // 折行只撑高整行，不会把这一个数值单独顶下去。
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
                          key: const Key('weight-trend-selected'),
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
                            '${_formatGrams(selected['grams'], widget.data.unit)}',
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
                              ? '记满 2 条体重后展示趋势图'
                              : _range == _WeightTrendRange.days7
                              ? '近 7 天暂无记录，可切换到 30 天、90 天或全部'
                              : _range == _WeightTrendRange.days30
                              ? '近 30 天暂无记录，可切换到 90 天或全部'
                              : _range == _WeightTrendRange.days90
                              ? '近 90 天暂无记录，可切换到全部'
                              : '当前区间暂无记录',
                          key: const Key('weight-trend-empty-message'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            height: AppFontScale.bodySmall.lineHeight,
                            color: tokens.color('sub'),
                          ),
                        ),
                      )
                    else ...<Widget>[
                      Text(
                        '体重（$unit）',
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
                                    '${_rangeLabel(_range)}体重趋势图，${points.length} 条记录，'
                                    '单位${_unitName(widget.data.unit)}，'
                                    '最新${_formatGrams(latest!['grams'], widget.data.unit)}',
                                child: GestureDetector(
                                  key: const Key('weight-trend-chart-gesture'),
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
                                        _axisTicks(points, targetGrams, ma7),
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
                                    key: const Key('weight-trend-chart'),
                                    isComplex: true,
                                    painter: _WeightTrendPainter(
                                      points: points,
                                      ticks: ticks,
                                      unit: widget.data.unit,
                                      startDate: startDate,
                                      endDate: today,
                                      selectedId: _selectedId,
                                      targetGrams: targetLineGrams,
                                      ma7Grams: ma7LineGrams,
                                      lineColor: tokens.color('blue'),
                                      selectedColor: tokens.color('blue-d'),
                                      referenceColor: tokens.color('sub'),
                                      targetColor: tokens.color('ok'),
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
                      const SizedBox(height: AppSpacing.sp1),
                      _legend(tokens, points, ma7, targetGrams),
                    ],
                    const SizedBox(height: AppSpacing.sp1),
                    Semantics(
                      button: true,
                      expanded: _expanded,
                      label: _expanded ? '收起区间数据' : '查看区间数据',
                      child: InkWell(
                        key: const Key('weight-trend-expand'),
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
                        key: const Key('weight-trend-data'),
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
                                    _formatGrams(
                                      point['grams'],
                                      widget.data.unit,
                                    ),
                                    key: Key(
                                      'weight-trend-data-${point['id']}',
                                    ),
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

  Widget _rangeButton(_WeightTrendRange range, String label, String keySuffix) {
    return DataCenterChip(
      key: Key('weight-trend-range-$keySuffix'),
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

  Widget _legend(
    AppTokenSet tokens,
    List<Map<String, dynamic>> points,
    int? ma7,
    int? target,
  ) {
    final items = <(String, String, String)>[
      ('record', 'blue', '记录'),
      if (points.length >= 3 &&
          ma7 != null &&
          _referenceInRange(points, ma7) != null)
        ('line', 'sub', '最近 7 条均值'),
      if (_targetInRange(points, target) != null) ('line', 'ok', '目标'),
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
        width: _WeightTrendPainter._markOuter * 2,
        height: _WeightTrendPainter._markOuter * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tokens.color('card'),
          border: Border.all(
            color: tokens.color(colorName),
            width: _WeightTrendPainter._dotStroke,
          ),
        ),
      );
    }
    return SizedBox(
      key: Key('weight-trend-legend-line-$colorName'),
      height: _WeightTrendPainter._markOuter * 2,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var dash = 0; dash < 2; dash++) ...<Widget>[
              if (dash > 0) const SizedBox(width: _WeightTrendPainter._dashGap),
              Container(
                width: _WeightTrendPainter._dashWidth,
                height: _WeightTrendPainter._dashStroke,
                color: tokens.color(colorName),
              ),
            ],
          ],
        ),
      ),
    );
  }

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
    // 与绘制侧共用同一组留白，点选命中的坐标系才和画出来的一致。
    const leftInset = _WeightTrendPainter._left;
    const rightInset = _WeightTrendPainter._right;
    const topInset = _WeightTrendPainter._top;
    const bottomInset = _WeightTrendPainter._bottom;
    final plotWidth = size.width - leftInset - rightInset;
    final plotHeight = size.height - topInset - bottomInset;
    if (plotWidth <= 0 || plotHeight <= 0) return;
    final days =
        _rangeDays ??
        (today.difference(start).inDays + 1).clamp(1, 100000).toInt();
    final maxOffset = (days - 1).clamp(1, 100000).toDouble();
    final minGrams = ticks.first.toDouble();
    final maxGrams = ticks.last.toDouble();
    if (maxGrams <= minGrams) return;
    double pointXOf(Map<String, dynamic> point) =>
        _pointX(points, point, start, maxOffset, leftInset, plotWidth);

    double pointYOf(Map<String, dynamic> point) {
      final grams = (point['grams'] as num).toDouble();
      return topInset +
          plotHeight -
          (grams - minGrams) / (maxGrams - minGrams) * plotHeight;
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

class _WeightTrendPainter extends CustomPainter {
  _WeightTrendPainter({
    required this.points,
    required this.ticks,
    required this.unit,
    required this.startDate,
    required this.endDate,
    required this.selectedId,
    required this.targetGrams,
    required this.ma7Grams,
    required this.lineColor,
    required this.selectedColor,
    required this.referenceColor,
    required this.targetColor,
    required this.gridColor,
    required this.dotFill,
    required this.labelColor,
  });

  final List<Map<String, dynamic>> points;
  final List<int> ticks;
  final String unit;
  final DateTime startDate;
  final DateTime endDate;
  final String? selectedId;
  final int? targetGrams;
  final int? ma7Grams;
  final Color lineColor;
  final Color selectedColor;
  final Color referenceColor;
  final Color targetColor;
  final Color gridColor;
  final Color dotFill;
  final Color labelColor;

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
    final minG = ticks.first.toDouble();
    final maxG = ticks.last.toDouble();
    if (maxG <= minG) return;
    final rangeDays = (endDate.difference(startDate).inDays + 1)
        .clamp(1, 100000)
        .toInt();
    final maxDayOffset = (rangeDays - 1).clamp(1, 100000).toDouble();

    double xFor(Map<String, dynamic> point) =>
        _pointX(points, point, startDate, maxDayOffset, chartLeft, chartWidth);

    double yFor(num grams) =>
        chartBottom - (grams - minG) / (maxG - minG) * chartHeight;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final tickLabels = weightTickLabels(ticks, unit);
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

    if (ma7Grams != null && ma7Grams! >= minG && ma7Grams! <= maxG) {
      _drawDashedLine(
        canvas,
        Offset(chartLeft, yFor(ma7Grams!)),
        Offset(chartRight, yFor(ma7Grams!)),
        referenceColor,
      );
    }
    if (targetGrams != null && targetGrams! >= minG && targetGrams! <= maxG) {
      _drawDashedLine(
        canvas,
        Offset(chartLeft, yFor(targetGrams!)),
        Offset(chartRight, yFor(targetGrams!)),
        targetColor,
      );
    }

    for (var index = 1; index < points.length; index++) {
      final previous = points[index - 1];
      final current = points[index];
      final previousDate = DateTime.parse(previous['date'] as String);
      final currentDate = DateTime.parse(current['date'] as String);
      if (currentDate.difference(previousDate).inDays > 1) continue;
      canvas.drawLine(
        Offset(xFor(previous), yFor(previous['grams'] as num)),
        Offset(xFor(current), yFor(current['grams'] as num)),
        Paint()
          ..color = lineColor
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }

    for (final point in points) {
      final center = Offset(xFor(point), yFor(point['grams'] as num));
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

    // 横轴依次标首、末、中三个点；记录挤在一起时相邻两个日期会互相压住
    // （只记过两三条，或「全部」区间里记录集中在近期），放不下的不标。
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
  bool shouldRepaint(covariant _WeightTrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.ticks != ticks ||
      oldDelegate.unit != unit ||
      oldDelegate.startDate != startDate ||
      oldDelegate.endDate != endDate ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.targetGrams != targetGrams ||
      oldDelegate.ma7Grams != ma7Grams ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.selectedColor != selectedColor ||
      oldDelegate.referenceColor != referenceColor ||
      oldDelegate.targetColor != targetColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.dotFill != dotFill ||
      oldDelegate.labelColor != labelColor;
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

List<int> _axisTicks(
  List<Map<String, dynamic>> points,
  int? targetGrams,
  int? ma7,
) {
  if (points.isEmpty) return const <int>[];
  final grams = points.map((point) => point['grams'] as int).toList();
  var minG = grams.reduce((a, b) => a < b ? a : b);
  var maxG = grams.reduce((a, b) => a > b ? a : b);
  final spread = maxG - minG;
  final margin = spread == 0 ? 1500 : (spread * 0.25).round();
  for (final reference in <int?>[targetGrams, ma7]) {
    if (reference != null &&
        reference >= minG - margin &&
        reference <= maxG + margin) {
      if (reference < minG) minG = reference;
      if (reference > maxG) maxG = reference;
    }
  }
  return weight.weightAxisTicks(minG, maxG, 4);
}

int? _targetInRange(List<Map<String, dynamic>> points, int? target) =>
    _referenceInRange(points, target);

int? _referenceInRange(List<Map<String, dynamic>> points, int? reference) {
  if (points.isEmpty || reference == null) return null;
  final values = points.map((point) => point['grams'] as int).toList();
  final minG = values.reduce((a, b) => a < b ? a : b);
  final maxG = values.reduce((a, b) => a > b ? a : b);
  final margin = maxG == minG ? 1500 : ((maxG - minG) * 0.25).round();
  return reference >= minG - margin && reference <= maxG + margin
      ? reference
      : null;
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

String _rangeLabel(_WeightTrendRange range) => switch (range) {
  _WeightTrendRange.days7 => '近 7 天',
  _WeightTrendRange.days30 => '近 30 天',
  _WeightTrendRange.days90 => '近 90 天',
  _WeightTrendRange.all => '全部',
};

String _shortDate(String date) =>
    date.length >= 10 ? date.substring(5, 10) : date;
