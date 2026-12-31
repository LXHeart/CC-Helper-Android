import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/data_center/weight_trend_chart.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/weight/weight.dart' as weight;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _today = '2026-12-08';

WeightEntry _entry(String id, String date, int grams, {int createdAt = 0}) =>
    WeightEntry(id: id, dateKey: date, grams: grams, createdAt: createdAt);

DateTime _dateOffset(int days) =>
    DateTime.parse(_today).subtract(Duration(days: days));

String _iso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

WeightListData _data(List<WeightEntry> entries, {String unit = 'kg'}) =>
    WeightListData(entries: entries, unit: unit);

/// 指标项（标签在上、数值在下的那一列）里的数值文本。
Finder _metricValue(String label) => find
    .descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(Text),
    )
    .last;

/// 图表截图里 [xFrom, xTo) 列、[yFrom, yTo) 行范围内最上面（或最下面）一行
/// 有墨迹的行号；整片空白返回 -1。截图底透明，只认 alpha 通道。
int _inkRow(
  Uint8List rgba,
  int width, {
  required int xFrom,
  required int xTo,
  required int yFrom,
  required int yTo,
  required bool last,
}) {
  final count = yTo - yFrom;
  for (var step = 0; step < count; step++) {
    final y = last ? yTo - 1 - step : yFrom + step;
    for (var x = xFrom; x < xTo; x++) {
      if (rgba[(y * width + x) * 4 + 3] > 0) return y;
    }
  }
  return -1;
}

/// 把当前图表的画笔原样画到录制器上并读回像素（底色透明）。截图是引擎侧
/// 真实异步，FakeAsync 下不返回，必须走 runAsync。
Future<Uint8List> _paintChart(WidgetTester tester) async {
  final chart = find.byKey(const Key('weight-trend-chart'));
  final chartSize = tester.getSize(chart);
  final painter = tester.widget<CustomPaint>(chart).painter!;
  return (await tester.runAsync<Uint8List>(() async {
    final recorder = ui.PictureRecorder();
    painter.paint(ui.Canvas(recorder), chartSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      chartSize.width.round(),
      chartSize.height.round(),
    );
    try {
      return Uint8List.fromList(
        (await image.toByteData())!.buffer.asUint8List(),
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  }))!;
}

/// 最下面一条网格线的行号：一行墨迹铺满几乎整个绘图区（虚线均值线只占
/// 5/9，不算）。找不到返回 -1。
int _lowestGridRow(Uint8List rgba, int width, int height) {
  final plotWidth = width - 64; // 绘制侧左右留白 56 + 8。
  var lowest = -1;
  for (var y = 0; y < height; y++) {
    var count = 0;
    for (var x = 0; x < width; x++) {
      if (rgba[(y * width + x) * 4 + 3] > 0) count++;
    }
    if (count >= plotWidth * 0.8) lowest = y;
  }
  return lowest;
}

/// 图表截图里与 [color] 同色的不透明像素（容许几级色差，不认抗锯齿边缘）
/// 在 [xFrom, xTo) 列、[yFrom, yTo) 行范围内的包围盒；找不到返回 null。
ui.Rect? _inkBox(
  Uint8List rgba,
  int width, {
  required ui.Color color,
  required int xFrom,
  required int xTo,
  required int yFrom,
  required int yTo,
}) {
  final argb = color.toARGB32();
  bool near(int offset) =>
      (rgba[offset] - ((argb >> 16) & 0xFF)).abs() <= 6 &&
      (rgba[offset + 1] - ((argb >> 8) & 0xFF)).abs() <= 6 &&
      (rgba[offset + 2] - (argb & 0xFF)).abs() <= 6 &&
      rgba[offset + 3] == 255;
  var left = -1;
  var top = -1;
  var right = -1;
  var bottom = -1;
  for (var y = yFrom; y < yTo; y++) {
    for (var x = xFrom; x < xTo; x++) {
      if (!near((y * width + x) * 4)) continue;
      if (left < 0 || x < left) left = x;
      if (right <= x) right = x + 1;
      if (top < 0) top = y;
      bottom = y + 1;
    }
  }
  return left < 0
      ? null
      : ui.Rect.fromLTRB(
          left.toDouble(),
          top.toDouble(),
          right.toDouble(),
          bottom.toDouble(),
        );
}

Future<void> _mountCard(
  WidgetTester tester,
  WeightListData data, {
  String today = _today,
  int? targetGrams,
  WeightProfile? profile,
  bool dark = false,
  double scale = 1,
  double width = 400,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer(
    overrides: [
      weightTrendProfileProvider.overrideWith(
        (ref) async => profile ?? const WeightProfile(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeightTrendCard(
              data: data,
              todayKey: today,
              targetGrams: targetGrams,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => setDB(null));
  tearDown(() => setDB(null));


  for (final today in ['2026-03-31', '2026-10-27', '2026-12-08']) {
    testWidgets('CC-0223 $today 自然日坐标、断线与点击一致', (tester) async {
      final start = DateTime.parse('${today}T00:00:00Z').subtract(const Duration(days: 6));
      String date(int i) => _iso(start.add(Duration(days: i)));
      const days = [0, 3, 5, 6];
      await _mountCard(
        tester,
        _data([for (final i in days) _entry('p$i', date(i), 67000)]),
        today: today,
      );
      await tester.tap(find.byKey(const Key('weight-trend-range-7')));
      await tester.pumpAndSettle();
      final chart = tester.getRect(find.byKey(const Key('weight-trend-chart')));
      final pixels = await _paintChart(tester);
      double x(num offset) => 56 + (chart.width - 64) * offset / 6;
      Rect? blueAt(num offset) => _inkBox(
        pixels,
        chart.width.round(),
        color: AppTokens.light.color('blue'),
        xFrom: x(offset).round() - 5,
        xTo: x(offset).round() + 6,
        yFrom: 0,
        yTo: chart.height.round() - 24,
      );
      expect(blueAt(4), isNull, reason: '缺日断线');
      expect(blueAt(5.5), isNotNull, reason: '连续两天有连线');
      for (final day in days) {
        final dot = blueAt(day);
        expect(dot, isNotNull, reason: date(day));
        await tester.tapAt(chart.topLeft + Offset(x(day), dot!.center.dy));
        await tester.pumpAndSettle();
        expect(find.textContaining('${date(day).substring(5)} · 67.0 kg'), findsOneWidget);
      }
    });
  }

  testWidgets('0 条显示中性引导，不绘制趋势坐标系', (tester) async {
    await _mountCard(tester, _data(const <WeightEntry>[]));

    expect(find.text('记满 2 条体重后展示趋势图'), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-chart')), findsNothing);
    expect(find.byKey(const Key('weight-trend-range-30')), findsOneWidget);
  });

  testWidgets('单条体重显示单点与继续记录提示，不显示变化和均值数值', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[_entry('one', _today, 67500)]),
    );

    expect(find.byKey(const Key('weight-trend-chart')), findsOneWidget);
    expect(find.text('再记 1 条即可连成趋势线'), findsOneWidget);
    expect(find.text('67.5 kg'), findsOneWidget);
    expect(find.text('区间变化'), findsNothing);
    expect(find.text('7 日均值'), findsNothing);
    expect(find.text('—'), findsNothing);
  });

  testWidgets('默认 30 天、切换 90 天与全部显示跨窗口记录', (tester) async {
    final older = _iso(_dateOffset(80));
    final recent = _iso(_dateOffset(4));
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('older', older, 64000),
        _entry('recent', recent, 67500),
      ]),
    );

    expect(find.byKey(const Key('weight-trend-range-30')), findsOneWidget);
    await tester.tap(find.byKey(const Key('weight-trend-expand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-data-older')), findsNothing);
    expect(find.byKey(const Key('weight-trend-data-recent')), findsOneWidget);

    await tester.tap(find.byKey(const Key('weight-trend-expand')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weight-trend-range-90')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weight-trend-expand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-data-older')), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-data-recent')), findsOneWidget);

    await tester.tap(find.byKey(const Key('weight-trend-range-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-chart')), findsOneWidget);
  });

  testWidgets('近 7 天只含自然日窗口内的记录，趋势卡其余数据不丢失', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('outside', _iso(_dateOffset(7)), 64000),
        _entry('inside', _iso(_dateOffset(6)), 67500),
      ]),
    );

    expect(find.byKey(const Key('weight-trend-range-7')), findsOneWidget);
    await tester.tap(find.byKey(const Key('weight-trend-range-7')));
    await tester.pumpAndSettle();
    expect(find.text('近 7 天记录 1 条'), findsOneWidget);
    await tester.tap(find.byKey(const Key('weight-trend-expand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-data-inside')), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-data-outside')), findsNothing);
  });

  testWidgets('间隔三天两条记录：各周期样本完整、纵轴覆盖测量值且缺测日不连线', (tester) async {
    final records = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'older',
        'date': '2026-12-05',
        'createdAt': 1,
        'weightG': 60000,
      },
      <String, dynamic>{
        'id': 'newer',
        'date': '2026-12-08',
        'createdAt': 2,
        'weightG': 64000,
      },
    ];
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('older', '2026-12-05', 60000),
        _entry('newer', '2026-12-08', 64000),
      ]),
    );

    for (final (suffix, days, label) in <(String, int?, String)>[
      ('7', 7, '近 7 天记录 2 条'),
      ('30', 30, '近 30 天记录 2 条'),
      ('90', 90, '近 90 天记录 2 条'),
      ('all', null, '全部记录 2 条'),
    ]) {
      await tester.tap(find.byKey(Key('weight-trend-range-$suffix')));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);

      final points = weight.weightTrendPoints(records, days, _today);
      expect(points.map((point) => point['date']).toList(), <String>[
        '2026-12-05',
        '2026-12-08',
      ]);
      final ticks = weight.weightAxisTicks(60000, 64000, 4);
      expect(ticks.first, lessThanOrEqualTo(60000));
      expect(ticks.last, greaterThanOrEqualTo(64000));
    }

    await tester.tap(find.byKey(const Key('weight-trend-expand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-data-older')), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-data-newer')), findsOneWidget);
    expect(find.text('2026-12-05'), findsOneWidget);
    expect(find.text('2026-12-08'), findsOneWidget);
    expect(find.text('2026-12-06'), findsNothing);
    expect(find.text('2026-12-07'), findsNothing);

    final chartSize = tester.getSize(
      find.byKey(const Key('weight-trend-chart')),
    );
    final rgba = await _paintChart(tester);
    expect(
      _inkBox(
        rgba,
        chartSize.width.round(),
        color: AppTokens.light.color('blue'),
        xFrom: 66,
        xTo: chartSize.width.round() - 14,
        yFrom: 0,
        yTo: chartSize.height.round(),
      ),
      isNull,
      reason: '两条记录相隔三天，中间缺测日不应画出连接线',
    );
  });

  testWidgets('趋势图提供范围、样本数、单位和最新值摘要', (tester) async {
    final semantics = tester.ensureSemantics();
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(2)), 65000),
        _entry('last', _today, 67500),
      ]),
    );

    expect(
      find.bySemanticsLabel('近 30 天体重趋势图，2 条记录，单位kg，最新67.5 kg'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  for (final (scale, width) in const <(double, double)>[(1, 400), (2, 320)]) {
    testWidgets('区间切换按钮按内容宽度排布，不撑满整行（$scale 倍字号 / ${width.toInt()}dp）', (
      tester,
    ) async {
      await _mountCard(
        tester,
        _data(<WeightEntry>[
          _entry('first', _iso(_dateOffset(8)), 65000),
          _entry('second', _iso(_dateOffset(4)), 67500),
          _entry('third', _today, 66000),
        ]),
        scale: scale,
        width: width,
      );

      // 回归：带 alignment 的 Container 放进 Wrap 会撑满可用宽度，三个按钮
      // 在真机上变成三条通栏胶囊竖向堆叠（组件测试此前只断言找得到、点得动）。
      final card = tester.getRect(find.byKey(const Key('weight-trend-card')));
      final buttons = <String>['7', '30', '90', 'all']
          .map(
            (suffix) =>
                tester.getRect(find.byKey(Key('weight-trend-range-$suffix'))),
          )
          .toList();
      for (final rect in buttons) {
        expect(
          rect.width,
          lessThan(card.width * 0.6),
          reason: '区间按钮应按内容宽度，不应撑满整行',
        );
        expect(rect.height, greaterThanOrEqualTo(44), reason: '区间按钮热区高度不小于 44');
        expect(rect.left, greaterThanOrEqualTo(card.left));
        expect(rect.right, lessThanOrEqualTo(card.right));
      }
      for (var index = 1; index < buttons.length; index += 1) {
        final previous = buttons[index - 1];
        final current = buttons[index];
        final sameRow = (previous.top - current.top).abs() < 0.5;
        expect(
          sameRow
              ? previous.right <= current.left + 0.5
              : current.top >= previous.bottom - 0.5,
          isTrue,
          reason: '相邻区间按钮不应重叠：$previous / $current',
        );
      }
      if (scale == 1) {
        expect(
          buttons[0].top,
          moreOrLessEquals(buttons[2].top, epsilon: 0.5),
          reason: '常规字号下四个区间按钮并排一行',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('并排指标：第三项标签折行时三个数值仍齐头', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('a', _iso(_dateOffset(9)), 74050),
        _entry('b', _iso(_dateOffset(6)), 73800),
        _entry('c', _iso(_dateOffset(3)), 73600),
        _entry('d', _today, 71500),
      ]),
    );

    // 回归：真机上「7 日均值 · 最近 7 条记录」折成两行，把 72.2 kg 单独顶低一行。
    const longLabel = '7 日均值 · 最近 7 条记录';
    expect(
      tester.getSize(find.text(longLabel)).height,
      greaterThan(tester.getSize(find.text('最新体重')).height * 1.5),
      reason: '本用例要覆盖的正是第三项标签折行的排布',
    );
    const labels = <String>['最新体重', '区间变化', longLabel];
    final tops = labels
        .map((label) => tester.getTopLeft(_metricValue(label)).dy)
        .toList();
    for (var index = 1; index < tops.length; index++) {
      expect(
        tops[index],
        moreOrLessEquals(tops[0], epsilon: 0.5),
        reason: '并排的数值应在同一条线上：${tops.join(' / ')}',
      );
    }
    // 对齐没有副作用：数值仍在自己的标签下方，没有压到标签上。
    for (final label in labels) {
      expect(
        tester.getTopLeft(_metricValue(label)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text(label)).dy),
        reason: '「$label」的数值应排在该标签下方',
      );
    }
  });

  testWidgets('原点角落：最下一档纵轴刻度与首个横轴日期标签之间留有空隙', (tester) async {
    // 跨度 3.5 kg 时刻度整公斤一档（70–76），刻度字都是两位数、不折行；
    // 首点落在 30 天窗口最左侧，首个日期标签正好排到纵轴刻度下方。
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(29)), 71000),
        _entry('second', _iso(_dateOffset(10)), 73000),
        _entry('third', _today, 74500),
      ]),
    );
    final chartSize = tester.getSize(
      find.byKey(const Key('weight-trend-chart')),
    );
    final rgba = await _paintChart(tester);
    final width = chartSize.width.round();
    final height = chartSize.height.round();
    expect(rgba, hasLength(width * height * 4));

    final chartBottom = _lowestGridRow(rgba, width, height);
    expect(chartBottom, greaterThan(0), reason: '应能从截图里认出最下面一条网格线');

    // 首个日期标签横跨在纵轴（x=56）两侧：只看右半边，并从数据点半径之外
    // 开始找，避开恰好落在原点的点。纵轴刻度文字右对齐到 x=46，只看日期
    // 标签开始之前的行，不会把它自己数进去。
    final xLabelTop = _inkRow(
      rgba,
      width,
      xFrom: 60,
      xTo: 104,
      yFrom: chartBottom + 6,
      yTo: height,
      last: false,
    );
    final tickLabelBottom = _inkRow(
      rgba,
      width,
      xFrom: 0,
      xTo: 48,
      yFrom: 0,
      yTo: xLabelTop,
      last: true,
    );
    final detail =
        '图宽 $width、横轴线 y=$chartBottom、刻度字底 y=$tickLabelBottom、'
        '日期字顶 y=$xLabelTop';
    expect(xLabelTop, greaterThan(chartBottom), reason: detail);
    expect(
      tickLabelBottom,
      inInclusiveRange(chartBottom - 20, chartBottom + 8),
      reason: '最下一档刻度的文字应压在横轴线附近：$detail',
    );
    // 测试字体的字框约 1em 高、比真机数字更高，这里的空隙是偏保守的下限：
    // 两个文本框不相交、中间至少空 2 行（真机字体下留白更宽）。
    expect(
      xLabelTop - tickLabelBottom,
      greaterThanOrEqualTo(3),
      reason: '原点角落的两个标签之间至少空出 2 行：$detail',
    );
  });

  testWidgets('纵轴左侧：最靠左的数据点圆环不压刻度字', (tester) async {
    // 回归：真机上首个数据点画在绘图区左缘，圆环盖住了「74」的个位。
    // 首点取 74.0 kg，正好落在最高一档刻度线上——与刻度字同高，是最坏情形。
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(29)), 74000),
        _entry('second', _iso(_dateOffset(10)), 72000),
        _entry('third', _today, 71500),
      ]),
    );
    final chartSize = tester.getSize(
      find.byKey(const Key('weight-trend-chart')),
    );
    final rgba = await _paintChart(tester);
    final width = chartSize.width.round();
    final height = chartSize.height.round();
    const plotLeft = 56; // 绘制侧左留白。
    final chartBottom = _lowestGridRow(rgba, width, height);
    expect(chartBottom, greaterThan(0));

    final ring = _inkBox(
      rgba,
      width,
      color: AppTokens.light.color('blue'),
      xFrom: 0,
      xTo: plotLeft + 12,
      yFrom: 0,
      yTo: chartBottom,
    );
    expect(ring, isNotNull, reason: '应能从截图里认出数据点圆环');
    // 只看与圆环同高的那一段：那里若有刻度字，就是会被圆环压住的那一个。
    final tickLabel = _inkBox(
      rgba,
      width,
      color: AppTokens.light.color('sub'),
      xFrom: 0,
      xTo: plotLeft,
      yFrom: ring!.top.floor(),
      yTo: ring.bottom.ceil(),
    );
    expect(tickLabel, isNotNull, reason: '本用例要覆盖的正是数据点与刻度字同高的排布');
    final detail =
        '圆环左缘 x=${ring.left}、刻度字右缘 x=${tickLabel!.right}、'
        '圆环行 ${ring.top}-${ring.bottom}';
    expect(
      ring.left - tickLabel.right,
      greaterThanOrEqualTo(4),
      reason: '圆环与刻度字之间至少空出 4 列：$detail',
    );
  });

  testWidgets('图例样例与图上标记同形：记录是空心圆环，均值与目标是虚线段', (tester) async {
    // 回归：图例曾画成实心圆点，而图上的记录是空心圆环、均值与目标是虚线，
    // 按图例在图上找不到对应的标记。
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(20)), 78000),
        _entry('second', _iso(_dateOffset(10)), 74000),
        _entry('third', _today, 71500),
      ]),
      targetGrams: 70000,
    );
    const tokens = AppTokens.light;

    final record = find.byKey(const Key('weight-trend-legend-record'));
    expect(record, findsOneWidget);
    expect(tester.getSize(record), const Size(10, 10));
    final decoration =
        tester.widget<Container>(record).decoration as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    // 空心：底是卡片色而不是蓝，蓝只出现在描边上。
    expect(decoration.color, tokens.color('card'));
    expect(decoration.border, isA<Border>());
    final border = decoration.border! as Border;
    expect(border.top.color, tokens.color('blue'));
    expect(border.top.width, 2);

    for (final (colorName, barColor) in <(String, ui.Color)>[
      ('sub', tokens.color('sub')),
      ('ok', tokens.color('ok')),
    ]) {
      final mark = find.byKey(Key('weight-trend-legend-line-$colorName'));
      expect(mark, findsOneWidget);
      final bars = find.descendant(of: mark, matching: find.byType(Container));
      expect(bars, findsNWidgets(2), reason: '虚线段由两段短线组成');
      for (final element in bars.evaluate()) {
        final bar = find.byWidget(element.widget);
        expect((element.widget as Container).color, barColor);
        expect(tester.getSize(bar), const Size(5, 1.5));
      }
    }
    expect(find.text('记录'), findsOneWidget);
    expect(find.text('最近 7 条均值'), findsOneWidget);
    expect(find.text('目标'), findsOneWidget);
  });

  test('纵轴刻度标签：整档取整，取整后重复就加小数到互不重复', () {
    expect(
      weightTickLabels(<int>[71000, 72000, 73000, 74000, 75000], 'kg'),
      <String>['71', '72', '73', '74', '75'],
    );
    // 回归：半公斤、200 g 一档时取整会显示成「72、72、73、73」「72、72、72、73」。
    expect(weightTickLabels(<int>[72000, 72500, 73000, 73500], 'kg'), <String>[
      '72.0',
      '72.5',
      '73.0',
      '73.5',
    ]);
    expect(weightTickLabels(<int>[72000, 72200, 72400, 72600], 'kg'), <String>[
      '72.0',
      '72.2',
      '72.4',
      '72.6',
    ]);
    expect(weightTickLabels(<int>[72000, 72200], 'jin'), <String>[
      '144.0',
      '144.4',
    ]);
    for (final ticks in <List<int>>[
      <int>[71000, 72000, 73000],
      <int>[71000, 71100, 71200],
    ]) {
      final labels = weightTickLabels(ticks, 'lb');
      expect(labels.toSet().length, labels.length, reason: '磅刻度标签互不重复：$labels');
      expect(labels.every((label) => label.contains('.')), isTrue);
    }
  });

  test('横轴日期标签：按首、末、中的顺序保留，放不下的跳过', () {
    ui.Rect at(double left) => ui.Rect.fromLTWH(left, 169, 65, 18);
    expect(
      weightSpacedLabels(<int>[
        0,
        2,
        1,
      ], (index) => <ui.Rect>[at(23), at(271), at(286)][index]),
      <int>[0, 2],
      reason: '中间点挨着末点：只留首、末',
    );
    expect(
      weightSpacedLabels(<int>[
        0,
        1,
      ], (index) => <ui.Rect>[at(23), at(31)][index]),
      <int>[0],
      reason: '只记两条且挨在一起：只留第一条',
    );
    expect(
      weightSpacedLabels(<int>[
        0,
        2,
        1,
      ], (index) => <ui.Rect>[at(23), at(271), at(140)][index]),
      <int>[0, 2, 1],
      reason: '三个都放得下：全留',
    );
    expect(
      weightSpacedLabels(<int>[
        0,
        1,
      ], (index) => <ui.Rect>[at(23), at(92)][index]),
      <int>[0, 1],
      reason: '刚好隔开 4：不算相压',
    );
  });

  testWidgets('横轴日期：中间点挨着末点时只标首、末两个日期', (tester) async {
    // 回归：首、中、末三个日期固定全标，记录集中在近期时中间的日期会压到
    // 末尾那个上，连成一团。
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(20)), 78000),
        _entry('second', _iso(_dateOffset(3)), 72000),
        _entry('third', _today, 71500),
      ]),
    );
    final chartSize = tester.getSize(
      find.byKey(const Key('weight-trend-chart')),
    );
    final rgba = await _paintChart(tester);
    final width = chartSize.width.round();
    final height = chartSize.height.round();
    final chartBottom = _lowestGridRow(rgba, width, height);
    expect(chartBottom, greaterThan(0));

    // 日期标签带：从标签第一行的顶（横轴线 + 10）往下，按列看有没有墨迹，
    // 连成一段段就是各个标签。测试字体的字符比真机宽一倍，日期在测试字体下
    // 折成两行，第二行仍在第一行的列范围内，不影响分段。
    final runs = <(int, int)>[];
    for (var x = 0; x < width; x++) {
      final ink =
          _inkRow(
            rgba,
            width,
            xFrom: x,
            xTo: x + 1,
            yFrom: chartBottom + 10,
            yTo: height,
            last: false,
          ) >=
          0;
      if (!ink) continue;
      if (runs.isNotEmpty && runs.last.$2 == x) {
        runs[runs.length - 1] = (runs.last.$1, x + 1);
      } else {
        runs.add((x, x + 1));
      }
    }
    final detail = runs.map((run) => '${run.$1}-${run.$2}').join('、');
    expect(runs, hasLength(2), reason: '本用例要覆盖的正是中间日期放不下的排布：$detail');
    // 两个标签的首行都是「月-」，同宽；中间那个若没被跳过，会把后一段撑宽。
    expect(
      (runs[1].$2 - runs[1].$1) - (runs[0].$2 - runs[0].$1),
      moreOrLessEquals(0, epsilon: 2),
      reason: '日期标签各占一段、互不压叠：$detail',
    );
  });

  testWidgets('近 30 天无点但有历史时给出准确的切换提示', (tester) async {
    final history = _iso(_dateOffset(45));
    await _mountCard(
      tester,
      _data(<WeightEntry>[_entry('history', history, 64000)]),
    );

    expect(find.text('近 30 天暂无记录，可切换到 90 天或全部'), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-chart')), findsNothing);
    await tester.tap(find.byKey(const Key('weight-trend-range-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-chart')), findsOneWidget);
  });

  for (final (unit, expected) in <(String, String)>[
    ('kg', '67.5 kg'),
    ('jin', '135.0 斤'),
    ('lb', '148.81 lb'),
  ]) {
    testWidgets('关键体重摘要使用当前显示单位：$unit', (tester) async {
      await _mountCard(
        tester,
        _data(<WeightEntry>[_entry('one', _today, 67500)], unit: unit),
      );
      expect(find.text(expected), findsOneWidget);
    });
  }

  testWidgets('多条记录摘要中的区间变化按当前显示单位带正负号', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(2)), 65000),
        _entry('last', _today, 65400),
      ], unit: 'jin'),
    );

    expect(find.text('+0.8 斤'), findsOneWidget);
  });

  testWidgets('同日记录按真实创建时间排序，时间相同以 id 稳定打平', (tester) async {
    setDB(<String, dynamic>{
      'weights': <Map<String, dynamic>>[
        <String, dynamic>{'id': 'm-tie', 'date': _today, 'createdAt': 20},
        <String, dynamic>{'id': 'z-first', 'date': _today, 'createdAt': 99},
        <String, dynamic>{'id': 'a-later', 'date': _today, 'createdAt': 20},
      ],
    });
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('m-tie', _today, 66000, createdAt: 20),
        _entry('z-first', _today, 64000, createdAt: 10),
        _entry('a-later', _today, 67500, createdAt: 20),
      ]),
    );

    expect(find.text('66.0 kg'), findsOneWidget);
    expect(find.text('7 日均值 · 最近 7 条记录'), findsOneWidget);
  });

  testWidgets('配置目标体重时绘制目标参考并标记目标', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('first', _iso(_dateOffset(2)), 66500),
        _entry('last', _today, 67500),
      ]),
      profile: const WeightProfile(targetWeightKg: 67),
    );

    expect(find.byKey(const Key('weight-trend-target-label')), findsOneWidget);
    expect(find.text('目标 67.0 kg'), findsOneWidget);
    expect(find.byKey(const Key('weight-trend-chart')), findsOneWidget);
  });

  testWidgets('同日多条记录按垂直数值位置绘制并能区分点选', (tester) async {
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('same-low', _today, 64000),
        _entry('same-middle', _today, 66500),
        _entry('same-high', _today, 69000),
      ]),
    );

    final chart = tester.getRect(find.byKey(const Key('weight-trend-chart')));
    await tester.tapAt(Offset(chart.center.dx, chart.top + 10));
    await tester.pumpAndSettle();
    expect(find.textContaining('69.0 kg'), findsOneWidget);
    expect(find.textContaining('64.0 kg'), findsNothing);
  });

  testWidgets('点击图表最近点后显示日期和体重胶囊', (tester) async {
    final older = _iso(_dateOffset(6));
    final recent = _iso(_dateOffset(1));
    await _mountCard(
      tester,
      _data(<WeightEntry>[
        _entry('older', older, 64000),
        _entry('recent', recent, 67500),
      ]),
    );

    final chart = tester.getRect(find.byKey(const Key('weight-trend-chart')));
    await tester.tapAt(Offset(chart.right - 4, chart.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-selected')), findsOneWidget);
    expect(
      find.textContaining('${recent.substring(5)} · 67.5 kg'),
      findsOneWidget,
    );
    // CC-0224 首次点选和滑动期间绘图边界不跳动。
    final canvas = find.byKey(const Key('weight-trend-chart'));
    expect(tester.getRect(canvas), chart);
    await tester.dragFrom(chart.center, Offset(-chart.width * .4, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(canvas), chart);
    expect(find.textContaining('${older.substring(5)} · 64.0 kg'), findsOneWidget);
  });

  testWidgets('体重模块从列表打开独立趋势页再返回，空态与记录行仍可见', (tester) async {
    final date = _iso(DateTime.now());
    final container = ProviderContainer(
      overrides: [
        weightListProvider.overrideWith(
          (ref) async => DataCenterRead<WeightListData>.data(
            _data(<WeightEntry>[_entry('w1', date, 67500)]),
          ),
        ),
        weightTrendProfileProvider.overrideWith(
          (ref) async => const WeightProfile(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.weight),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-trend-card')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final list = find.byKey(const Key('data-center-list'));
    expect(list, findsOneWidget);
    await tester.drag(list, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('67.5 公斤'), findsOneWidget);
  });

  for (final dark in <bool>[false, true]) {
    testWidgets('320dp 窄屏、2 倍字号 ${dark ? '深' : '浅'}色主题无溢出', (tester) async {
      await _mountCard(
        tester,
        _data(<WeightEntry>[
          _entry('first', _iso(_dateOffset(8)), 65000),
          _entry('second', _iso(_dateOffset(4)), 67500),
          _entry('third', _today, 66000),
        ]),
        dark: dark,
        scale: 2,
        width: 320,
      );
      final expandButton = find.byKey(const Key('weight-trend-expand'));
      await tester.ensureVisible(expandButton);
      await tester.tap(expandButton);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('weight-trend-card')), findsOneWidget);
      expect(find.byKey(const Key('weight-trend-chart')), findsOneWidget);
    });
  }
}
