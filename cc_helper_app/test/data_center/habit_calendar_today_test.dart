import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final todayChecked in <bool>[false, true]) {
      testWidgets('$brightness 今天已打卡=$todayChecked：今天实底白字，历史打卡浅底蓝字', (
        tester,
      ) async {
        final tokens = AppTokens.of(brightness);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildTheme(tokens),
              home: Scaffold(
                body: HabitHistoryCalendar(
                  habitId: 'h1',
                  createdAtLocalDay: '2026-12-01',
                  todayKey: '2026-12-06',
                  checkins: <Map<String, dynamic>>[
                    <String, dynamic>{'habitId': 'h1', 'dateKey': '2026-12-05'},
                    if (todayChecked)
                      <String, dynamic>{
                        'habitId': 'h1',
                        'dateKey': '2026-12-06',
                      },
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final day in <String>['2026-12-05', '2026-12-06']) {
          final cell = tester.widget<Container>(
            find.byKey(ValueKey<String>('habit-calendar-day-$day')),
          );
          final background = (cell.decoration! as BoxDecoration).color;
          final foreground = (cell.child! as Text).style!.color;
          final isToday = day == '2026-12-06';
          expect(background, tokens.color(isToday ? 'blue' : 'blue-bg'));
          expect(foreground, tokens.color(isToday ? 'chart-text' : 'blue-d'));
          expect(
            background == tokens.color('blue-bg') &&
                foreground == tokens.color('chart-text'),
            isFalse,
            reason: '已打卡的今天不能白字落在浅蓝底上',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
