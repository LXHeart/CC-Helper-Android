import 'package:cc_helper_app/island/island_modules_page.dart';
import 'package:cc_helper_app/island/island_menu.dart';
import 'package:cc_helper_app/island/island_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pumpPage(WidgetTester tester) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: IslandModulesPage()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tapControl(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('toggles visibility and moves destinations persistently', (
    tester,
  ) async {
    final container = await _pumpPage(tester);

    expect(find.text('模块显示与顺序'), findsOneWidget);
    expect(find.text('灵动岛入口'), findsOneWidget);
    expect(find.text('始终保留'), findsOneWidget);
    expect(
      tester
          .widget<Switch>(
            find.byKey(const Key('island-module-visible-settings')),
          )
          .value,
      isTrue,
    );

    await _tapControl(tester, 'island-module-visible-tools');
    await _tapControl(tester, 'island-module-up-tasks');

    final saved = container.read(islandPreferencesProvider).requireValue;
    expect(saved.hidden, contains(IslandDestination.tools));
    expect(saved.order.take(3), [
      IslandDestination.today,
      IslandDestination.schedule,
      IslandDestination.todo,
    ]);
    expect(
      saved.configurable.indexOf(IslandDestination.tasks),
      lessThan(saved.configurable.indexOf(IslandDestination.tools)),
    );
  });

  testWidgets('reset restores the default order and visibility', (
    tester,
  ) async {
    final container = await _pumpPage(tester);
    await _tapControl(tester, 'island-module-visible-tools');

    await tester.scrollUntilVisible(
      find.byKey(const Key('island-module-reset')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('island-module-reset')));
    await tester.pumpAndSettle();

    final restored = container.read(islandPreferencesProvider).requireValue;
    expect(restored.order, islandDefaultOrder);
    expect(restored.hidden, isEmpty);
  });

  testWidgets(
    'hiding all optional entries keeps settings, restored drag order survives cold start in menu',
    (tester) async {
      final first = await _pumpPage(tester);

      for (final destination in islandConfigurableDestinations) {
        await _tapControl(tester, 'island-module-visible-${destination.name}');
      }
      expect(
        first.read(islandPreferencesProvider).requireValue.visible,
        <IslandDestination>[IslandDestination.settings],
      );
      expect(
        find.byKey(const Key('island-module-visible-settings')),
        findsOneWidget,
      );

      await _tapControl(tester, 'island-module-visible-tools');
      await _tapControl(tester, 'island-module-visible-tasks');

      await tester.ensureVisible(
        find.byKey(const Key('island-module-visible-tasks')),
      );
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('island-module-drag-tasks'))),
      );
      await tester.pump();
      for (var step = 0; step < 5; step++) {
        await drag.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
      final saved = first.read(islandPreferencesProvider).requireValue;
      expect(
        saved.configurable.indexOf(IslandDestination.tasks),
        lessThan(saved.configurable.indexOf(IslandDestination.tools)),
      );
      expect(saved.visible, <IslandDestination>[
        IslandDestination.tasks,
        IslandDestination.tools,
        IslandDestination.settings,
      ]);
      final encoded = saved.encode();

      final second = ProviderContainer();
      addTearDown(second.dispose);
      final restored = await second.read(islandPreferencesProvider.future);
      expect(restored.encode(), encoded);
      expect(restored.visible, saved.visible);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: second,
          child: MaterialApp(
            home: Scaffold(
              body: IslandMenu(preferences: restored, onSelected: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('island-menu-tasks')), findsOneWidget);
      expect(find.byKey(const Key('island-menu-tools')), findsOneWidget);
      expect(find.byKey(const Key('island-menu-settings')), findsOneWidget);
      expect(find.byKey(const Key('island-menu-today')), findsNothing);
      expect(find.byKey(const Key('island-menu-plan')), findsNothing);
      expect(find.byKey(const Key('island-menu-data')), findsNothing);
      final tasksLeft = tester.getTopLeft(
        find.byKey(const Key('island-menu-tasks')),
      );
      final planLeft = tester.getTopLeft(
        find.byKey(const Key('island-menu-tools')),
      );
      final settingsLeft = tester.getTopLeft(
        find.byKey(const Key('island-menu-settings')),
      );
      expect(tasksLeft.dx, lessThan(planLeft.dx));
      expect(planLeft.dx, lessThan(settingsLeft.dx));
    },
  );

  testWidgets('malformed stored preferences can be reset', (tester) async {
    SharedPreferences.setMockInitialValues({islandPreferencesKey: '{broken'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: IslandModulesPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('灵动岛入口读取失败'), findsOneWidget);
    await tester.tap(find.text('恢复默认').last);
    await tester.pumpAndSettle();

    final restored = container.read(islandPreferencesProvider).requireValue;
    expect(restored.order, islandDefaultOrder);
    expect(find.byKey(const Key('island-module-order-list')), findsOneWidget);
  });
}
