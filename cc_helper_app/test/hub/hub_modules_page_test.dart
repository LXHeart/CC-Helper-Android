import 'package:cc_helper_app/hub/hub_modules_page.dart';
import 'package:cc_helper_app/hub/hub_preferences.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Prefs extends MemorySettingsPrefs {
  _Prefs(super.values);
  bool reject = false;
  @override
  Future<void> setString(String key, String value) async {
    if (reject) throw StateError('disk failure');
    await super.setString(key, value);
  }
}

Future<ProviderContainer> _mount(
  WidgetTester tester,
  _Prefs prefs, {
  Size size = const Size(400, 1000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = ProviderContainer(
    overrides: [strictUiPreferencesProvider.overrideWith((_) async => prefs)],
  );
  addTearDown(c.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const HubModulesPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

Future<void> _move(WidgetTester tester, HubTab from, HubTab to) async {
  final source = find.byKey(Key('hub-reorder-${from.name}'));
  final target = find.byKey(Key('hub-reorder-${to.name}'));
  await tester.ensureVisible(source);
  final gesture = await tester.startGesture(tester.getCenter(source));
  await tester.pump();
  final start = tester.getCenter(source);
  final end = tester.getCenter(target) - const Offset(0, 24);
  for (var i = 1; i <= 12; i++) {
    await gesture.moveTo(Offset.lerp(start, end, i / 12)!);
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// Drags [from]'s handle below the last row, i.e. toward larger indexes.
Future<void> _dragToEnd(WidgetTester tester, HubTab from) async {
  final source = find.byKey(Key('hub-reorder-${from.name}'));
  final last = find.byKey(Key('hub-reorder-${HubTab.settings.name}'));
  await tester.ensureVisible(source);
  final gesture = await tester.startGesture(tester.getCenter(source));
  await tester.pump();
  final start = tester.getCenter(source);
  final end = tester.getRect(last).bottomCenter + const Offset(0, 12);
  for (var i = 1; i <= 20; i++) {
    await gesture.moveTo(Offset.lerp(start, end, i / 20)!);
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// Asserts the row widgets appear top to bottom in [expected] order.
void _expectRowOrder(WidgetTester tester, List<HubTab> expected) {
  double? previous;
  for (final tab in expected) {
    final top = tester
        .getTopLeft(find.byKey(ValueKey('hub-module-row-${tab.name}')))
        .dy;
    if (previous != null) {
      expect(
        top,
        greaterThan(previous),
        reason: '${tab.title}应排在上一行之后',
      );
    }
    previous = top;
  }
}

void main() {
  testWidgets(
    'vertical drag orders hidden modules too and persists with visibility',
    (tester) async {
      final prefs = _Prefs({
        hubPreferencesKey: HubPreferences(
          hidden: [HubTab.tools],
          selected: HubTab.ledger,
        ).encode(),
      });
      final c = await _mount(tester, prefs);
      await _move(tester, HubTab.settings, HubTab.schedule);
      expect(
        c.read(hubPreferencesProvider).requireValue.order.first,
        HubTab.settings,
      );
      await _move(tester, HubTab.tools, HubTab.settings);
      final state = c.read(hubPreferencesProvider).requireValue;
      expect(state.order.first, HubTab.tools);
      expect(state.hidden, {HubTab.tools});
      expect(state.visible.first, HubTab.settings);
      expect(state.selected, HubTab.ledger);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('hub-visible-settings')),
            )
            .onChanged,
        isNull,
      );
      await tester.tap(find.byKey(const Key('hub-visible-tools')));
      await tester.pumpAndSettle();
      expect(
        c.read(hubPreferencesProvider).requireValue.visible.first,
        HubTab.tools,
      );
      final fresh = ProviderContainer(
        overrides: [
          strictUiPreferencesProvider.overrideWith((_) async => prefs),
        ],
      );
      addTearDown(fresh.dispose);
      final restored = await fresh.read(hubPreferencesProvider.future);
      expect(restored.order.first, HubTab.tools);
      expect(restored.hidden, isEmpty);
      expect(restored.selected, HubTab.ledger);
    },
  );

  testWidgets('failed drag retains saved order and permits a retry', (
    tester,
  ) async {
    final prefs = _Prefs({})..reject = true;
    final c = await _mount(tester, prefs);
    await _move(tester, HubTab.tools, HubTab.schedule);
    expect(c.read(hubPreferencesProvider).requireValue.order, HubTab.values);
    expect(find.text('没有保存成功，请重试。'), findsOneWidget);
    expect(prefs.getString(hubPreferencesKey), isNull);
    prefs.reject = false;
    await _move(tester, HubTab.tools, HubTab.schedule);
    expect(
      c.read(hubPreferencesProvider).requireValue.order.first,
      HubTab.tools,
    );
    expect(find.text('没有保存成功，请重试。'), findsNothing);
  });

  testWidgets('dragging a leading module downward follows the drop position', (
    tester,
  ) async {
    final prefs = _Prefs({});
    final c = await _mount(tester, prefs);
    await _dragToEnd(tester, HubTab.schedule);
    const expected = <HubTab>[
      HubTab.tools,
      HubTab.expiry,
      HubTab.ledger,
      HubTab.todo,
      HubTab.weight,
      HubTab.notes,
      HubTab.habits,
      HubTab.settings,
      HubTab.schedule,
    ];
    expect(c.read(hubPreferencesProvider).requireValue.order, expected);
    expect(
      HubPreferences.decode(prefs.getString(hubPreferencesKey)).order,
      expected,
    );
    _expectRowOrder(tester, expected);
  });

  testWidgets('reset restores the default order and shows every module again', (
    tester,
  ) async {
    final prefs = _Prefs({});
    final c = await _mount(tester, prefs);
    await tester.tap(find.byKey(const Key('hub-visible-tools')));
    await tester.pumpAndSettle();
    expect(
      c.read(hubPreferencesProvider).requireValue.hidden,
      contains(HubTab.tools),
    );
    await _move(tester, HubTab.settings, HubTab.schedule);
    expect(
      c.read(hubPreferencesProvider).requireValue.order.first,
      HubTab.settings,
    );

    final resetButton = find.text('恢复默认顺序并显示全部');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    final state = c.read(hubPreferencesProvider).requireValue;
    expect(state.order, HubTab.values);
    expect(state.hidden, isEmpty);
    expect(
      HubPreferences.decode(prefs.getString(hubPreferencesKey)).order,
      HubTab.values,
    );
    _expectRowOrder(tester, HubTab.values);
    for (final tab in HubTab.values) {
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(Key('hub-visible-${tab.name}')),
            )
            .value,
        isTrue,
        reason: '${tab.title}应恢复勾选',
      );
    }
  });

  testWidgets(
    '320px at double text keeps every row checkbox and handle reachable',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final c = await _mount(
        tester,
        _Prefs({}),
        size: const Size(320, 720),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final list = find.byKey(const Key('hub-module-order-list'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      for (final tab in HubTab.values) {
        final checkbox = find.byKey(Key('hub-visible-${tab.name}'));
        final handle = find.byKey(Key('hub-reorder-${tab.name}'));
        await tester.scrollUntilVisible(handle, 120, scrollable: scrollable);
        await tester.pumpAndSettle();
        expect(checkbox, findsOneWidget);
        expect(
          handle.hitTestable(),
          findsOneWidget,
          reason: '${tab.title}的拖动手柄应可命中',
        );
        final node = tester.getSemantics(handle).getSemanticsData();
        expect(node.label, contains('上下拖动排序'));
        expect(node.label, contains(tab.title));
        if (tab == HubTab.settings) {
          expect(find.text('始终保留'), findsOneWidget);
          expect(
            tester.widget<CheckboxListTile>(checkbox).onChanged,
            isNull,
            reason: '设置始终保留，不能被隐藏',
          );
          continue;
        }
        final wasHidden = c
            .read(hubPreferencesProvider)
            .requireValue
            .hidden
            .contains(tab);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        expect(
          c.read(hubPreferencesProvider).requireValue.hidden.contains(tab),
          !wasHidden,
        );
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        expect(
          c.read(hubPreferencesProvider).requireValue.hidden.contains(tab),
          wasHidden,
        );
        expect(tester.takeException(), isNull);
      }
      // 检核先于 addTearDown 执行，句柄须在用例体内释放。
      semantics.dispose();
    },
  );
}
