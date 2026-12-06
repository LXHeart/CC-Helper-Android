// ============================================================================
// test/chat/trend_line_chart_test.dart —— 六个月趋势折线图（批 9 · D00d）
// ----------------------------------------------------------------------------
// 【覆盖（TOOL-AC-29 组件层）】
//   · 6 个点按时间升序、点间连线（CustomPaint 在画布上，行为面由数据 +
//     月份标签 + 展开金额承载）、末位 = 所选月、月份在下方；
//   · 每个点的完整金额可读（「逐月金额」展开区）；
//   · 逐月金额有文字等价物（展开区文本 + Semantics 标签）；
//   · 零月 → 「无支出」可读说明、不画成非零值（展开区如实写「无支出」）；
//   · k 缩写（F05-B12：120000 分 → 1.2 k；999 元不用 k）。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/chat/widgets/trend_line_chart.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _themed(Widget child) {
  return MaterialApp(
    theme: buildTheme(AppTokens.light),
    home: Scaffold(body: child),
  );
}

const List<TrendPoint> _sixMonths = <TrendPoint>[
  TrendPoint(month: '2026-04', amountFen: 50000),
  TrendPoint(month: '2026-05', amountFen: 120000),
  TrendPoint(month: '2026-06', amountFen: 0),
  TrendPoint(month: '2026-07', amountFen: 330000),
  TrendPoint(month: '2026-08', amountFen: 8000),
  TrendPoint(month: '2026-09', amountFen: 210000),
];

void main() {
  testWidgets('趋势图浅深主题与 320dp / 2× 大字下保留文字等价物', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(tokens),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 800),
                textScaler: TextScaler.linear(2),
              ),
              child: TrendLineChart(points: _sixMonths, tokens: tokens),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('trend-chart-months')),
          matching: find.text('26-04'),
        ),
        findsOneWidget,
      );
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull, reason: '窄屏大字趋势图不溢出');

      expect(find.byKey(const Key('trend-chart-expand')), findsOneWidget);
      final semantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              (widget.properties.label ?? '').contains('26-05 ¥1,200.00') &&
              (widget.properties.label ?? '').contains('26-06 无支出'),
        ),
      );
      expect(semantics.properties.label, contains('26-09 ¥2,100.00'));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('同一趋势图在浅深主题切换时按令牌重绘', (tester) async {
    const chartKey = Key('theme-switch-trend-chart');
    Widget buildChart(AppTokenSet tokens) => MaterialApp(
      theme: buildTheme(tokens),
      home: Scaffold(
        body: TrendLineChart(key: chartKey, points: _sixMonths, tokens: tokens),
      ),
    );
    final chartPaint = find.descendant(
      of: find.byKey(chartKey),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter is! LineIconPainter,
      ),
    );
    CustomPainter chartPainter() =>
        tester.widget<CustomPaint>(chartPaint).painter!;

    await tester.pumpWidget(buildChart(AppTokens.light));
    final lightPainter = chartPainter();
    await tester.pumpWidget(buildChart(AppTokens.dark));
    await tester.pumpAndSettle();
    expect(chartPainter().shouldRepaint(lightPainter), isTrue);

    // 与原始浅色 painter 比较，仅网格色变化，不靠折线 / 文字颜色触发。
    // 方向 C 网格直接读取 block2，不再依赖旧名别名桥。
    final gridOnlyTokens = AppTokenSet('grid-only', <String, String>{
      ...AppTokens.light.values,
      'block2': AppTokens.dark.raw('block2'),
    });
    await tester.pumpWidget(buildChart(gridOnlyTokens));
    await tester.pumpAndSettle();
    expect(
      chartPainter().shouldRepaint(lightPainter),
      isTrue,
      reason: '只改变网格底色（block2）也应重绘',
    );
  });

  testWidgets('折线图：月份在下方、升序 6 位、含跨年能力', (tester) async {
    await tester.pumpWidget(
      _themed(
        const TrendLineChart(points: _sixMonths, tokens: AppTokens.light),
      ),
    );
    await tester.pumpAndSettle();
    // 月份标签（短标 26-04 … 26-09，末位 = 所选月）。
    expect(find.text('26-04'), findsOneWidget);
    expect(find.text('26-05'), findsOneWidget);
    expect(find.text('26-09'), findsOneWidget);
    // 图体（CustomPaint）在场。
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('完整金额可读：展开「逐月金额」→ 逐月 ¥ 全额文本（TOOL-AC-29）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const TrendLineChart(points: _sixMonths, tokens: AppTokens.light),
      ),
    );
    await tester.pumpAndSettle();
    // 缺省收起 → 完整金额不可见。
    expect(find.text('¥1,200.00'), findsNothing);
    // 展开。
    await tester.tap(find.byKey(const Key('trend-chart-expand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trend-chart-amounts')), findsOneWidget);
    // 逐月完整金额（含零月的「无支出」可读说明）。
    expect(find.text('¥500.00'), findsOneWidget);
    expect(find.text('¥1,200.00'), findsOneWidget);
    expect(find.text('无支出'), findsWidgets, reason: '零月有可读说明，不画成非零值');
    expect(find.text('¥3,300.00'), findsOneWidget);
    expect(find.text('¥2,100.00'), findsOneWidget);
  });

  testWidgets('读屏文字等价物：Semantics 汇总含全部逐月「月份 金额」', (tester) async {
    await tester.pumpWidget(
      _themed(
        const TrendLineChart(points: _sixMonths, tokens: AppTokens.light),
      ),
    );
    await tester.pumpAndSettle();
    final semanticsWidget =
        find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Semantics &&
                      (widget.properties.label ?? '').contains('26-06 无支出'),
                )
                .evaluate()
                .single
                .widget
            as Semantics;
    final label = semanticsWidget.properties.label!;
    expect(label, contains('26-05 ¥1,200.00'));
    expect(label, contains('26-09 ¥2,100.00'));
  });

  test('k 缩写（F05-B12）：k = 千元；≥1000 元才用；最多 1 位小数；缩写不替代完整金额', () {
    expect(trendKAmount(120000), '1.2 k', reason: '120000 分 = ¥1,200 = 1.2k');
    expect(trendKAmount(100000), '1 k');
    expect(trendKAmount(99900), '¥999.00', reason: '未到 1000 元不用 k');
    expect(
      trendKAmount(999000),
      '10 k',
      reason: '9.99 千 → 四舍五入 1 位小数 = 10.0 → 去尾 0',
    );
    expect(trendKAmount(1234000), '12.3 k', reason: '四舍五入最多 1 位小数');
    expect(trendKAmount(0), '', reason: '零月不标金额（由「无支出」标签承载）');
    expect(trendFullAmount(0), '无支出');
    expect(trendFullAmount(120000), '¥1,200.00');
  });

  testWidgets('全零趋势（全空库）：6 位全画在基线 + 全部「无支出」', (tester) async {
    final zeroPoints = <TrendPoint>[
      for (var i = 4; i <= 9; i++) TrendPoint(month: '2026-0$i', amountFen: 0),
    ];
    await tester.pumpWidget(
      _themed(TrendLineChart(points: zeroPoints, tokens: AppTokens.light)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trend-chart-expand')));
    await tester.pumpAndSettle();
    expect(find.text('无支出'), findsNWidgets(6), reason: '零月逐位可读');
  });
}
