import "dart:ui" show Tristate;

import 'package:cc_helper_app/brand/brand_card.dart';
import 'package:cc_helper_app/island/island_capsule.dart';
import 'package:cc_helper_app/island/island_hints.dart';
import 'package:cc_helper_app/island/island_menu.dart';
import 'package:cc_helper_app/island/island_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _longTitle = '一条需要完整朗读的合成待办标题，屏幕较窄时会超过胶囊可用宽度';

class _LongHint extends IslandHintController {
  @override
  List<IslandHint> build() => const [
    (kind: IslandHintKind.todo, title: _longTitle, at: 0, minutes: 30),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('capsule stays dark and toggles through its host callback', (
    tester,
  ) async {
    var expanded = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: IslandCapsule(
                  expanded: expanded,
                  onTap: () => setState(() => expanded = !expanded),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final capsule = find.byKey(const Key('island-capsule'));
    final decoration =
        tester.widget<Container>(capsule).decoration! as BoxDecoration;
    expect(decoration.color, AppTokens.dark.color('island'));
    expect(tester.getSize(capsule).height, 46);
    expect(find.text('暂无近期事项'), findsOneWidget);
    final brand = tester.widget<BrandCard>(find.byType(BrandCard));
    expect(brand.size, 32);
    expect(brand.circle, isTrue);
    expect(brand.role, BrandImageRole.avatar);
    expect(find.bySemanticsLabel('打开功能菜单'), findsOneWidget);

    await tester.tap(capsule);
    await tester.pump();
    expect(expanded, isTrue);
    expect(find.bySemanticsLabel('收起功能菜单'), findsOneWidget);
  });

  testWidgets('CC-0031/0080 语义点击开关，减少动画时完整朗读静止标题', (tester) async {
    final semantics = tester.ensureSemantics();
    final reduceMotion = ValueNotifier(false);
    addTearDown(reduceMotion.dispose);
    var expanded = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [islandHintProvider.overrideWith(_LongHint.new)],
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: reduceMotion,
              builder: (context, reduced, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduced),
                child: StatefulBuilder(
                  builder: (context, update) => IslandCapsule(
                    expanded: expanded,
                    onTap: () => update(() => expanded = !expanded),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final scrolling = find.byKey(const Key('island-marquee'));
    expect(scrolling, findsOneWidget);
    reduceMotion.value = true;
    await tester.pumpAndSettle();
    expect(scrolling, findsNothing);
    expect(
      tester.widget<Text>(find.text(_longTitle)).overflow,
      TextOverflow.ellipsis,
    );
    for (final label in ['打开功能菜单', '收起功能菜单']) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      final data = node.getSemanticsData();
      expect(data.value, contains(_longTitle));
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(
        data.flagsCollection.isExpanded,
        expanded ? Tristate.isTrue : Tristate.isFalse,
      );
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        node.id,
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
    }
    expect(expanded, isFalse);
    semantics.dispose();
  });

  testWidgets('menu uses three columns and reports every destination', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <IslandDestination>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: IslandMenu(
              preferences: IslandPreferences(),
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const Key('island-menu-panel'))).width,
      320,
    );
    final grid = tester.widget<GridView>(
      find.byKey(const Key('island-menu-grid')),
    );
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    final panelDecoration =
        tester
                .widget<Container>(find.byKey(const Key('island-menu-panel')))
                .decoration!
            as BoxDecoration;
    expect(
      panelDecoration.color,
      AppTokens.dark.color('island').withValues(alpha: 0.96),
    );

    for (final destination in islandDefaultOrder) {
      expect(find.text(destination.label), findsOneWidget);
      await tester.ensureVisible(find.text(destination.label));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('island-menu-${destination.name}')));
      await tester.pump();
    }
    expect(selected, islandDefaultOrder);
  });

  testWidgets('menu respects narrow width, hidden items and custom order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <IslandDestination>[];
    final preferences = IslandPreferences(
      order: <IslandDestination>[
        IslandDestination.tools,
        IslandDestination.today,
        IslandDestination.plan,
        IslandDestination.tasks,
        IslandDestination.ledger,
        IslandDestination.settings,
      ],
    ).showing(IslandDestination.plan, false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: IslandMenu(
              preferences: preferences,
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const Key('island-menu-panel'))).width,
      292,
    );
    expect(find.text('每日规划'), findsNothing);
    final toolsTop = tester.getTopLeft(
      find.byKey(const Key('island-menu-tools')),
    );
    final todayTop = tester.getTopLeft(
      find.byKey(const Key('island-menu-today')),
    );
    final tasksTop = tester.getTopLeft(
      find.byKey(const Key('island-menu-tasks')),
    );
    expect(toolsTop.dy, todayTop.dy);
    expect(todayTop.dy, tasksTop.dy);
    expect(toolsTop.dx, lessThan(todayTop.dx));
    expect(todayTop.dx, lessThan(tasksTop.dx));

    await tester.tap(find.byKey(const Key('island-menu-tools')));
    expect(selected, <IslandDestination>[IslandDestination.tools]);
    await tester.drag(
      find.byKey(const Key('island-menu-grid')),
      const Offset(0, -125),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('island-menu-settings')).hitTestable(),
      findsOneWidget,
    );
  });
}
