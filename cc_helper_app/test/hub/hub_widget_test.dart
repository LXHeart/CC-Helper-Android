import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/hub/hub_modules_page.dart';
import 'package:cc_helper_app/hub/hub_page.dart';
import 'package:cc_helper_app/hub/hub_preferences.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  List<String>? shared,
  DateTime Function()? clock,
  List<TodoRecord> todos = const <TodoRecord>[],
  String? storedHubPreferences,
}) async {
  SharedPreferences.setMockInitialValues({
    if (storedHubPreferences case final stored?) ...{hubPreferencesKey: stored},
  });
  final store = FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  if (todos.isNotEmpty) {
    final seed = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    for (final todo in todos) {
      await seed.read(todoRepositoryProvider).add(todo);
    }
    seed.dispose();
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        hubShareProvider.overrideWithValue((text) async => shared?.add(text)),
        if (clock != null) scheduleClockProvider.overrideWithValue(clock),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const HubPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(HubPage)));
}

/// 按「控件在界面上暴露的名字」查找：可见文字、显式无障碍名或长按提示。
Finder _controlNamed(String name) {
  return find.byWidgetPredicate(
    (widget) =>
        (widget is Text && widget.data == name) ||
        (widget is Semantics && widget.properties.label == name) ||
        (widget is Tooltip && widget.message == name),
  );
}

Future<void> _dragModule(WidgetTester tester, HubTab from, HubTab to) async {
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

void main() {
  testWidgets(
    'sorting and hiding other tabs preserve the active module State',
    (tester) async {
      final c = await _pump(tester);
      await tester.tap(find.byKey(const Key('hub-tab-ledger')));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(ModuleListPage));
      await c.read(hubPreferencesProvider.notifier).reorder(3, 0);
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(ModuleListPage)), state),
        isTrue,
      );
      await c
          .read(hubPreferencesProvider.notifier)
          .setVisible(HubTab.schedule, false);
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(ModuleListPage)), state),
        isTrue,
      );
      await c
          .read(hubPreferencesProvider.notifier)
          .setVisible(HubTab.ledger, false);
      await tester.pumpAndSettle();
      await c
          .read(hubPreferencesProvider.notifier)
          .setVisible(HubTab.ledger, true);
      await c.read(hubPreferencesProvider.notifier).select(HubTab.ledger);
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(ModuleListPage)), state),
        isTrue,
      );
    },
  );
  testWidgets(
    'actual long press moves settings from last to first and persists',
    (tester) async {
      final c = await _pump(tester);
      final from = tester.getCenter(find.byKey(const Key('hub-tab-settings')));
      final to = tester.getCenter(find.byKey(const Key('hub-tab-schedule')));
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(to);
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        c.read(hubPreferencesProvider).requireValue.visible.first,
        HubTab.settings,
      );
      final stored = (await SharedPreferences.getInstance()).getString(
        hubPreferencesKey,
      );
      expect(HubPreferences.decode(stored).visible.first, HubTab.settings);
    },
  );

  testWidgets(
    'module management is only in settings and restores hidden tabs',
    (tester) async {
      final c = await _pump(tester);
      // 入口在真实界面上的命名载体：设置行的标题文字、图标钮的无障碍名
      // （Semantics.label，入口页顶栏按钮即此写法），以及图标钮的长按提示
      // （Tooltip.message）。三者任一出现在入口页上，都说明模块管理多了一个
      // 设置之外的入口。
      final moduleManageEntry = _controlNamed('模块管理');
      // 正向对照（Semantics 分支）：入口页顶栏图标钮只以无障碍名暴露自己；
      // 同一找法必须能在真实界面上命中它，否则抓「图标入口」的那一支会失效。
      expect(_controlNamed('分享'), findsOneWidget);
      // 入口页的每个标签页都要逐一落位后断言：入口若被塞进日程 / 工具 /
      // 物品等任一非默认标签页，也会红，而不是只查切走前的那一页。
      for (final tab in HubTab.values) {
        if (tab == HubTab.settings) continue;
        await tester.ensureVisible(find.byKey(Key('hub-tab-${tab.name}')));
        await tester.tap(find.byKey(Key('hub-tab-${tab.name}')));
        await tester.pumpAndSettle();
        expect(
          c.read(hubPreferencesProvider).requireValue.selected,
          tab,
          reason: '必须先真的切到「${tab.title}」，否则下面查的还是上一页',
        );
        expect(
          moduleManageEntry,
          findsNothing,
          reason: '「${tab.title}」页出现了模块管理入口',
        );
      }
      await tester.ensureVisible(find.byKey(const Key('hub-tab-settings')));
      await tester.tap(find.byKey(const Key('hub-tab-settings')));
      await tester.pumpAndSettle();
      // 正向对照：同一个找法必须在设置页上命中入口。入口日后一旦换形态，
      // 会先在这里变红，入口页上的 findsNothing 就不会悄悄退化成恒真断言。
      expect(moduleManageEntry, findsOneWidget);
      await tester.tap(find.text('模块管理'));
      await tester.pumpAndSettle();
      expect(find.byType(HubModulesPage), findsOneWidget);
      // 正向对照（Tooltip 分支）：应用的真实图标钮以 Tooltip 暴露长按提示
      // （模块管理页返回钮即 SettingsTopBar 的 Tooltip('Back')）；同一找法
      // 必须命中它，否则「只靠长按提示命名」的入口会漏掉。
      expect(_controlNamed('Back'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hub-visible-ledger')));
      await tester.pumpAndSettle();
      expect(
        c.read(hubPreferencesProvider).requireValue.hidden,
        contains(HubTab.ledger),
      );
      expect(
        c.read(hubPreferencesProvider).requireValue.selected,
        HubTab.settings,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hub-tab-ledger')), findsNothing);
      await tester.tap(find.byKey(const Key('hub-tab-settings')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      await tester.tap(find.text('模块管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hub-visible-ledger')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hub-tab-ledger')), findsOneWidget);
      expect(
        c.read(hubPreferencesProvider).requireValue.visible.last,
        HubTab.settings,
      );
    },
  );

  testWidgets('share sends exactly the requested text to its real boundary', (
    tester,
  ) async {
    final shared = <String>[];
    await _pump(tester, shared: shared);
    await tester.tap(find.byKey(const Key('hub-share')));
    await tester.pumpAndSettle();
    expect(shared, ['CC--personal agent']);
  });

  testWidgets('320px keeps the hub and settings usable', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await _pump(tester);
    expect(tester.takeException(), isNull);
    await c.read(hubPreferencesProvider.notifier).select(HubTab.settings);
    await tester.pumpAndSettle();
    expect(find.text('头像与图标'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('module order changed in settings reaches the hub tab strip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await _pump(tester);
    await tester.tap(find.byKey(const Key('hub-tab-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模块管理'));
    await tester.pumpAndSettle();
    expect(find.byType(HubModulesPage), findsOneWidget);

    await _dragModule(tester, HubTab.settings, HubTab.schedule);
    expect(
      c.read(hubPreferencesProvider).requireValue.order.first,
      HubTab.settings,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    final rail = find.byKey(const Key('hub-tab-strip'));
    final lefts = <HubTab, double>{
      for (final tab in HubTab.values)
        tab: tester
            .getTopLeft(
              find.descendant(
                of: rail,
                matching: find.byKey(Key('hub-tab-${tab.name}')),
              ),
            )
            .dx,
    };
    final shown = lefts.keys.toList()
      ..sort((a, b) => lefts[a]!.compareTo(lefts[b]!));
    expect(shown, [
      HubTab.settings,
      HubTab.schedule,
      HubTab.tools,
      HubTab.expiry,
      HubTab.ledger,
      HubTab.todo,
      HubTab.weight,
      HubTab.notes,
      HubTab.habits,
    ]);
  });

  testWidgets('selecting todo keeps the tab rail offset and switches content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await _pump(tester);
    final todoTab = find.byKey(const Key('hub-tab-todo'));
    await tester.ensureVisible(todoTab);
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byKey(const Key('hub-tab-strip')),
      matching: find.byType(Scrollable),
    );
    final offsetBeforeSelection = tester
        .state<ScrollableState>(scrollable)
        .position
        .pixels;
    await tester.tap(todoTab);
    await tester.pumpAndSettle();
    expect(c.read(hubPreferencesProvider).requireValue.selected, HubTab.todo);
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(
      tester.widget<ModuleListPage>(find.byType(ModuleListPage)).module,
      DataCenterModule.todo,
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      closeTo(offsetBeforeSelection, 0.001),
    );
  });

  testWidgets('restored remote selection is minimally scrolled into view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stored = HubPreferences(selected: HubTab.habits).encode();
    await _pump(tester, storedHubPreferences: stored);
    await tester.pumpAndSettle();
    final rail = tester.getRect(find.byKey(const Key('hub-tab-strip')));
    final restored = tester.getRect(find.byKey(const Key('hub-tab-habits')));
    expect(restored.left, greaterThanOrEqualTo(rail.left));
    expect(restored.right, lessThanOrEqualTo(rail.right));
  });

  testWidgets('grouping chosen in settings makes the schedule tab date-based', (
    tester,
  ) async {
    await _pump(
      tester,
      clock: () => DateTime(2026, 12, 7, 12),
      todos: const [TodoRecord(id: '', title: '交房租', dueDate: '2026-12-07')],
    );
    expect(find.text('交房租'), findsOneWidget);
    expect(find.text('到期与逾期待办'), findsOneWidget);
    expect(find.textContaining('今天 · 2026-12-07'), findsNothing);

    await tester.tap(find.byKey(const Key('hub-tab-settings')));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('schedule-grouping-setting'));
    await tester.scrollUntilVisible(
      row,
      400,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('schedule-grouping-option-date')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('hub-tab-schedule')));
    await tester.pumpAndSettle();
    expect(find.text('今天 · 2026-12-07 · 1 项'), findsOneWidget);
    expect(find.text('交房租'), findsOneWidget);
    expect(find.text('到期与逾期待办'), findsNothing);
  });
}
