import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/brand/brand_card.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/island/island_preferences.dart';
import 'package:cc_helper_app/island/island_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

Widget _app(ScriptedLlmClient? llm) => ProviderScope(
  overrides: [
    llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
    scriptedChatModels,
    keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
    secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
  ],
  child: const CcHelperApp(),
);

Widget _routedApp(_RouteRecorder recorder) => ProviderScope(
  overrides: [
    llmClientProvider.overrideWithValue(ScriptedLlmClient()),
    scriptedChatModels,
    keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
  ],
  child: MaterialApp(
    navigatorObservers: [recorder],
    home: const ChatPage(),
    routes: {
      for (final destination in islandDefaultOrder)
        _routeOf(destination): (_) => Text('route-${destination.name}'),
    },
  ),
);

String _routeOf(IslandDestination destination) => switch (destination) {
  IslandDestination.today => '/today',
  IslandDestination.plan => '/daily-plan',
  IslandDestination.tasks => '/scheduled-tasks',
  IslandDestination.tools => '/tools',
  IslandDestination.settings => '/settings',
  _ => '/records/${destination.name}',
};

class _RouteRecorder extends NavigatorObserver {
  final List<String?> names = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    names.add(route.settings.name);
    super.didPush(route, previousRoute);
  }
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.drag(
      find.byKey(const Key('island-menu-grid')),
      const Offset(0, -125),
    );
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('empty chat shows the island and all 12 default destinations', (
    tester,
  ) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat-empty-title')), findsOneWidget);
    expect(find.text('你好，今天想先处理什么？'), findsOneWidget);
    expect(find.text('把一件小事交给我，剩下的慢慢来。'), findsOneWidget);
    expect(find.byKey(const Key('island-capsule')), findsOneWidget);
    expect(find.byKey(const Key('island-menu-panel')), findsNothing);

    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('island-menu-panel')), findsOneWidget);
    expect(islandDefaultOrder, hasLength(12));
    expect(find.text('每日规划'), findsNothing);
    expect(
      find.byKey(const Key('island-menu-settings')).hitTestable(),
      findsOneWidget,
    );
    for (final destination in islandDefaultOrder) {
      await _reveal(tester, find.byKey(Key('island-menu-${destination.name}')));
      expect(
        find.byKey(Key('island-menu-${destination.name}')),
        findsOneWidget,
      );
      expect(find.text(destination.label), findsWidgets);
    }
  });

  testWidgets('island is anchored below the safe area and closes externally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    final capsule = tester.getRect(find.byKey(const Key('island-capsule')));
    expect(capsule.top, 52);
    expect(
      tester
          .widget<BrandCard>(
            find.descendant(
              of: find.byKey(const Key('island-capsule')),
              matching: find.byType(BrandCard),
            ),
          )
          .role,
      BrandImageRole.chatIcon,
    );
    expect(capsule.center.dx, closeTo(400, 1));

    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byKey(const Key('island-menu-panel')));
    expect(menu.top, capsule.top + 54);
    expect(menu.center.dx, closeTo(400, 1));

    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('island-menu-panel')), findsNothing);
    expect(find.byType(ChatPage), findsOneWidget);
  });

  testWidgets('system back closes the menu without leaving chat', (
    tester,
  ) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('island-menu-panel')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('island-menu-panel')), findsNothing);
    expect(find.byType(ChatPage), findsOneWidget);
  });

  testWidgets('menu uses persisted order and hidden destinations', (
    tester,
  ) async {
    final preferences = IslandPreferences(
      order: const [
        IslandDestination.tasks,
        IslandDestination.today,
        IslandDestination.plan,
        IslandDestination.ledger,
        IslandDestination.tools,
        IslandDestination.settings,
      ],
      hidden: const [IslandDestination.tools],
    );
    SharedPreferences.setMockInitialValues({
      islandPreferencesKey: preferences.encode(),
    });

    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('island-menu-tools')), findsNothing);
    final tasks = tester.getRect(find.byKey(const Key('island-menu-tasks')));
    final today = tester.getRect(find.byKey(const Key('island-menu-today')));
    expect(tasks.top, today.top);
    expect(tasks.left, lessThan(today.left));
    await _reveal(tester, find.byKey(const Key('island-menu-settings')));
  });

  testWidgets('every destination closes the menu and pushes its route', (
    tester,
  ) async {
    final recorder = _RouteRecorder();
    await tester.pumpWidget(_routedApp(recorder));
    await tester.pumpAndSettle();

    for (final destination in islandDefaultOrder) {
      await tester.tap(find.byKey(const Key('island-capsule')));
      await tester.pumpAndSettle();
      final target = find.byKey(Key('island-menu-${destination.name}'));
      await _reveal(tester, target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();

      expect(recorder.names.last, _routeOf(destination));
      expect(find.byKey(const Key('island-menu-panel')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('灵岛直接切换全部入口，返回时保留对话草稿', (tester) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('chat-input'));
    await tester.enterText(input, '周五取快递');
    for (final destination in islandDefaultOrder) {
      await tester.tap(find.byKey(const Key('island-capsule')));
      await tester.pumpAndSettle();
      final target = find.byKey(Key('island-menu-${destination.name}'));
      await _reveal(tester, target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('island-menu-panel')), findsNothing);
      final island = find.byKey(const Key('island-capsule'));
      expect(island, findsOneWidget);
      expect(
        tester.widget<IslandDock>(find.byType(IslandDock)).route.settings.name,
        _routeOf(destination),
      );
    }
    expect(find.text('智能助手'), findsOneWidget);
    final row = find.text('数据与备份');
    await tester.scrollUntilVisible(
      row,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('导出数据'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('周五取快递'), findsOneWidget);
  });

  testWidgets('业务页进出 150ms 期间保留同一个胶囊，弹窗取得输入', (tester) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    final capsule = find.byKey(
      const Key('island-capsule'),
      skipOffstage: false,
    );
    final original = tester.element(capsule);
    final bounds = tester.getRect(capsule);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pushNamed('/settings');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(tester.element(capsule), same(original));
    expect(tester.getRect(capsule), bounds);
    final route =
        tester.widget<IslandDock>(find.byType(IslandDock)).route as IslandRoute;
    expect(route.transitionDuration, const Duration(milliseconds: 150));
    expect(route.animation!.value, closeTo(0.5, 0.01));
    await tester.pumpAndSettle();
    showDialog<void>(
      context: tester.element(find.text('智能助手')),
      builder: (_) => const AlertDialog(title: Text('确认')),
    );
    await tester.pumpAndSettle();
    expect(capsule, findsNothing);
    navigator.pop();
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(tester.getRect(capsule), bounds);
    expect(route.animation!.value, closeTo(0.5, 0.01));
    await tester.pumpAndSettle();
  });

  testWidgets('island stays above the degradation banner', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        ScriptedLlmClient(
          responses: <List<LlmEvent>>[
            <LlmEvent>[const Fail(LlmError.network)],
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-input')), '你好');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(find.byType(DegradationBanner), findsOneWidget);
    final capsule = tester.getRect(find.byKey(const Key('island-capsule')));
    expect(capsule.top, 52);
    expect(
      tester.getRect(find.byType(DegradationBanner)).top,
      greaterThanOrEqualTo(capsule.bottom),
    );

    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('island-menu-panel')), findsOneWidget);
  });
}
