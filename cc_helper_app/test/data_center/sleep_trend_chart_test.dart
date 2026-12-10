// ============================================================================
// test/data_center/sleep_trend_chart_test.dart —— 睡眠趋势卡（P1-4）
// ----------------------------------------------------------------------------
//
// · 空态：无记录 → 空态文案（不画假线）；
// · 有记录：标题 / 条数 / 最新时长 / 区间平均 / 区间变化；
// · 区间切换（30 天 / 90 天 / 全部）；展开明细见逐条记录；
// · 只呈现事实与趋势，不含任何健康评价文案。
// ============================================================================

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/sleep_trend_chart.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _today = '2026-12-09';

SleepEntry _entry(String id, String date, int minutes, {int createdAt = 1}) =>
    SleepEntry(
      id: id,
      dateKey: date,
      bedtime: '23:30',
      wakeTime: minutes == 450 ? '07:00' : '07:30',
      minutes: minutes,
      note: '',
      edited: false,
      createdAt: createdAt,
    );

Future<void> _mountCard(
  WidgetTester tester,
  SleepListData data, {
  String today = _today,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SleepTrendCard(data: data, todayKey: today),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('SleepTrendCard', () {
    testWidgets('空态：无记录 → 空态文案，不画假线', (tester) async {
      await _mountCard(tester, const SleepListData(entries: <SleepEntry>[]));
      expect(find.byKey(const Key('sleep-trend-card')), findsOneWidget);
      expect(
        find.byKey(const Key('sleep-trend-empty-message')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sleep-trend-chart')), findsNothing);
    });

    testWidgets('两条记录：条数 / 最新时长 / 区间平均 / 区间变化', (tester) async {
      await _mountCard(
        tester,
        SleepListData(
          entries: <SleepEntry>[
            _entry('s1', '2026-12-09', 450, createdAt: 2),
            _entry('s2', '2026-12-08', 510, createdAt: 1),
          ],
        ),
      );
      expect(find.text('睡眠趋势'), findsOneWidget);
      expect(find.byKey(const Key('sleep-trend-count')), findsOneWidget);
      expect(find.textContaining('记录 2 条'), findsOneWidget);
      expect(find.text('最新时长'), findsOneWidget);
      expect(find.text('7小时30分钟'), findsOneWidget);
      expect(find.text('区间平均'), findsOneWidget);
      expect(find.text('8小时'), findsOneWidget);
      expect(find.text('区间变化'), findsOneWidget);
      expect(find.text('−1小时'), findsOneWidget);
      expect(find.byKey(const Key('sleep-trend-chart')), findsOneWidget);
    });

    testWidgets('区间切换与展开明细', (tester) async {
      await _mountCard(
        tester,
        SleepListData(
          entries: <SleepEntry>[
            _entry('s1', '2026-12-09', 450, createdAt: 2),
            _entry('s2', '2026-12-08', 510, createdAt: 1),
          ],
        ),
      );
      await tester.tap(find.byKey(const Key('sleep-trend-range-90')));
      await tester.pumpAndSettle();
      expect(find.textContaining('记录 2 条'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sleep-trend-expand')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sleep-trend-data')), findsOneWidget);
      expect(find.byKey(const Key('sleep-trend-data-s1')), findsOneWidget);
      expect(find.byKey(const Key('sleep-trend-data-s2')), findsOneWidget);
    });

    testWidgets('不含健康评价文案', (tester) async {
      await _mountCard(
        tester,
        SleepListData(
          entries: <SleepEntry>[_entry('s1', '2026-12-09', 450, createdAt: 2)],
        ),
      );
      for (final word in <String>['很好', '不错', '太少', '不足', '建议', '应该', '健康']) {
        expect(find.textContaining(word), findsNothing, reason: '禁词：$word');
      }
    });
  });
}
