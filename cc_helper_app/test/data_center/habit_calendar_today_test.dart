import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final todayChecked in <bool>[false, true]) {
      testWidgets('$brightness 今天已打卡=$todayChecked：今天状态清晰区分，历史打卡浅底蓝字', (
        tester,
      ) async {
        final semanticsHandle = tester.ensureSemantics();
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
        final todaySemantics = tester.getSemantics(
          find.byKey(
            const ValueKey<String>('habit-calendar-semantics-2026-12-06'),
          ),
        );
        expect(todaySemantics.label, contains('2026-12-06'));
        expect(
          todaySemantics.label,
          contains(todayChecked ? '已打卡' : '未打卡'),
        );
        final historySemantics = tester.getSemantics(
          find.byKey(
            const ValueKey<String>('habit-calendar-semantics-2026-12-05'),
          ),
        );
        expect(historySemantics.label, contains('2026-12-05'));
        expect(historySemantics.label, contains('已打卡'));
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey<String>('habit-calendar-semantics-2026-12-05'),
            ),
            matching: find.byType(InkWell),
          ),
          findsNothing,
        );
        for (final day in <String>['2026-12-05', '2026-12-06']) {
          final cellKey = ValueKey<String>('habit-calendar-$day');
          final cellFinder = find.byKey(cellKey);
          final cell = tester.widget<Container>(cellFinder);
          final decoration = cell.decoration! as BoxDecoration;
          final foreground = tester
              .widget<Text>(
                find.descendant(
                  of: cellFinder,
                  matching: find.byType(Text),
                ).first,
              )
              .style!
              .color;
          final isToday = day == '2026-12-06';
          if (!isToday) {
            expect(day, '2026-12-05');
            expect(decoration.color, tokens.color('blue-bg'));
            expect(decoration.border, isNull);
            expect(foreground, tokens.color('blue-d'));
          } else if (todayChecked) {
            expect(decoration.color, tokens.color('blue'));
            expect(decoration.border, isNull);
            expect(foreground, tokens.color('chart-text'));
          } else {
            expect(decoration.color, isNull);
            expect(decoration.border!.top.width, 1.8);
            expect(decoration.border!.top.color, tokens.color('blue'));
            expect(foreground, tokens.color('blue-d'));
          }
          expect(
            decoration.color == tokens.color('blue-bg') &&
                foreground == tokens.color('chart-text'),
            isFalse,
            reason: '已打卡的今天不能白字落在浅蓝底上',
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        semanticsHandle.dispose();
      });
    }
  }
}
