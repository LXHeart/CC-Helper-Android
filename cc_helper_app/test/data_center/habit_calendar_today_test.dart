import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [270.0, 390.0]) {
    testWidgets('CC-0234 $width dp 日期格中心及边缘可点且互不重叠', (tester) async {
      final activated = <String>[];
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: HabitHistoryCalendar(
                  habitId: 'h',
                  createdAtLocalDay: '2026-12-01',
                  todayKey: '2026-12-06',
                  checkins: const [],
                  onToggleDate: (date) async {
                    activated.add(date);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      Finder dateCell(int day) =>
          find.byKey(ValueKey('habit-calendar-semantics-2026-12-0$day'));
      for (var dayNumber = 1; dayNumber <= 6; dayNumber++) {
        final day = dateCell(dayNumber);
        final date = '2026-12-0$dayNumber';
        await tester.ensureVisible(day);
        await tester.pumpAndSettle();
        final rect = tester.getRect(day);
        expect(rect.width, greaterThanOrEqualTo(44.0));
        expect(rect.height, greaterThanOrEqualTo(44.0));
        if (dayNumber > 1) {
          expect(
            tester.getRect(dateCell(dayNumber - 1)).right,
            closeTo(rect.left, 0.001),
          );
        }
        expect(
          tester.getSemantics(day).label,
          '${dayNumber == 6 ? '今天，' : ''}$date，未打卡',
        );
        for (final point in [
          rect.center,
          rect.topLeft + const Offset(1, 1),
          rect.bottomRight - const Offset(1, 1),
        ]) {
          await tester.tapAt(point);
          expect(activated.removeLast(), date);
          expect(activated, isEmpty);
        }
      }
      handle.dispose();
    });
  }

  for (final width in [270.0, 320.0]) {
    testWidgets('CC-0233 ${width}dp 双倍字号拖表头和日期，始终同列', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: SizedBox(
                  width: width,
                  child: const HabitHistoryCalendar(
                    habitId: 'h',
                    createdAtLocalDay: '2026-12-01',
                    todayKey: '2026-12-31',
                    checkins: [],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      double x(String label) => tester.getCenter(find.text(label)).dx;
      final start = x('二');
      expect(x('1'), start);
      await tester.drag(find.text('二'), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(x('二'), lessThan(start));
      expect(x('二'), x('1'));
      expect(x('日'), x('6'));
      expect(x('日'), lessThan(width));
      await tester.drag(find.text('6'), const Offset(140, 0));
      await tester.pumpAndSettle();
      expect(x('二'), start);
      expect(x('二'), x('1'));
      expect(tester.takeException(), isNull);
    });
  }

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
        expect(todaySemantics.label, contains(todayChecked ? '已打卡' : '未打卡'));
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
                find
                    .descendant(of: cellFinder, matching: find.byType(Text))
                    .first,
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
