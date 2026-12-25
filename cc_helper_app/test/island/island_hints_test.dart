import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/island/island_capsule.dart';
import 'package:cc_helper_app/island/island_hints.dart';
import 'package:cc_helper_app/island/island_hints_page.dart';
import 'package:cc_helper_app/island/island_preferences.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_preview.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 22, 10);
  const today = '2026-12-22';
  const task = TodoRecord(
    id: 't',
    title: '寄件',
    dueDate: today,
    dueTime: '11:00',
  );
  final zone = FixedOffsetZone(offsetMinutes: now.timeZoneOffset.inMinutes);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('默认只展示未来一小时，过滤已完成和过去事项，同一时刻的提醒去重', () {
    final result = upcomingHints(
      preferences: IslandPreferences(),
      now: now,
      todos: [
        task.copyWith(reminder: {'mode': 'atDeadline'}),
        const TodoRecord(
          id: 'past',
          title: '过去',
          dueDate: today,
          dueTime: '09:59',
        ),
        const TodoRecord(
          id: 'done',
          title: '完成',
          dueDate: today,
          dueTime: '10:05',
          completedAt: 1,
        ),
        const TodoRecord(
          id: 'late',
          title: '晚些',
          dueDate: today,
          dueTime: '11:01',
        ),
        const TodoRecord(
          id: 'next',
          title: '预约',
          dueDate: today,
          dueTime: '11:20',
          reminder: {'mode': 'offset', 'offset': '1h'},
        ),
      ],
      inputs: ReminderPreviewInputs(
        settings: const ReminderGlobalSettings(),
        zone: zone,
      ),
    );
    expect(result.map((h) => (h.kind, h.minutes, h.title)), [
      (IslandHintKind.reminder, 20, '预约'),
      (IslandHintKind.todo, 60, '寄件'),
    ]);
  });

  test('按免打扰顺延时间展示，开关与提前量独立', () {
    final result = upcomingHints(
      preferences: IslandPreferences(
        hints: const {
          IslandHintKind.reminder: (enabled: true, minutes: 180),
          IslandHintKind.todo: (enabled: false, minutes: 60),
        },
      ),
      now: now,
      todos: [
        task.copyWith(reminder: {'mode': 'atDeadline'}),
      ],
      inputs: ReminderPreviewInputs(
        settings: const ReminderGlobalSettings(
          dndStartMinute: 630,
          dndEndMinute: 750,
        ),
        zone: zone,
      ),
    );
    expect(result.single.minutes, 150);
    expect(result.single.kind, IslandHintKind.reminder);
  });

  test('日程按重复日期，物品按最早到期日的结束时间并排除已处理项', () {
    const item = ExpiryRecord(
      id: 'e',
      name: '牛奶',
      categoryId: 'c',
      categoryName: '食品',
      directExpiryDate: '2026-12-30',
      openDate: '2026-12-21',
      openLifeValue: 1,
      openLifeUnit: 'd',
    );
    final result = upcomingHints(
      preferences: IslandPreferences(
        hints: const {
          IslandHintKind.schedule: (enabled: true, minutes: 180),
          IslandHintKind.items: (enabled: true, minutes: 1440),
        },
      ),
      now: now,
      events: const [
        ScheduleEvent(
          id: 's',
          title: '例会',
          startDate: '2026-12-21',
          startTime: '13:00',
          repeat: 'daily',
          createdAt: 1,
          updatedAt: 1,
        ),
      ],
      items: [
        item,
        const ExpiryRecord(
          id: 'used',
          name: '用完',
          categoryId: 'c',
          categoryName: '食品',
          directExpiryDate: today,
          handledAt: today,
        ),
      ],
    );
    expect(result.map((h) => (h.title, h.minutes)), [('例会', 180), ('牛奶', 840)]);
  });

  testWidgets('多条拼接后每秒移动 50dp，按住暂停，暂停恢复后刷新过期事项', (tester) async {
    final saved = coreNow;
    var clock = now;
    coreNow = () => clock;
    addTearDown(() => coreNow = saved);
    var reads = 0;
    var expanded = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoListProvider.overrideWith((ref) async {
            reads++;
            return const DataCenterRead.data([
              task,
              TodoRecord(
                id: 'second',
                title: '出发',
                dueDate: today,
                dueTime: '10:10',
              ),
            ]);
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, set) => IslandCapsule(
                expanded: expanded,
                onTap: () => set(() => expanded = !expanded),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final label = find.textContaining('出发 · 待办').first;
    double x() => tester.getTopLeft(label).dx;
    final start = x();
    await tester.pump(const Duration(seconds: 1));
    expect(x(), closeTo(start - 50, 0.1));
    final hold = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('island-capsule'))),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(x(), closeTo(start - 50, 0.1));
    await hold.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(x(), closeTo(start - 100, 0.1));
    expect(expanded, isFalse);
    expect(reads, 1);
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.paused);
    clock = now.add(const Duration(hours: 2));
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('暂无近期事项'), findsOneWidget);
  });

  testWidgets('设置分别保存，冷启及恢复默认不干扰菜单', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: IslandHintsPage())),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 小时'), findsNWidgets(2));
    await tester.tap(find.text('提前显示').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('3 小时'));
    await tester.tap(find.text('3 小时'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日程'));
    await tester.pumpAndSettle();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final prefs = await container.read(islandPreferencesProvider.future);
    expect(prefs.rule(IslandHintKind.todo), (enabled: true, minutes: 180));
    expect(prefs.rule(IslandHintKind.reminder), (enabled: true, minutes: 60));
    expect(prefs.rule(IslandHintKind.schedule).enabled, isTrue);
    final notifier = container.read(islandPreferencesProvider.notifier);
    await notifier.setVisible(IslandDestination.tools, false);
    await notifier.resetHints();
    final reset = container.read(islandPreferencesProvider).requireValue;
    expect(reset.hints, isEmpty);
    expect(reset.hidden, contains(IslandDestination.tools));
  });
}
