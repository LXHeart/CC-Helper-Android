import 'package:cc_helper_app/island/island_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default order keeps settings last and all entries visible', () {
    final preferences = IslandPreferences();

    expect(preferences.order, islandDefaultOrder);
    expect(preferences.visible, islandDefaultOrder);
    expect(preferences.visible.map((e) => e.label), [
      '日常安排',
      '日程',
      '待办',
      '习惯',
      '记账',
      '物品',
      '笔记',
      '睡眠',
      '体重',
      '工具箱',
      '定时任务',
      '设置',
    ]);
    expect(preferences.visible.last, IslandDestination.settings);
    expect(preferences.hidden, isEmpty);
  });

  test('升级两代默认菜单，保留隐藏项、轮播时间和自定义排序', () {
    const first =
        '"today","plan","tasks","tools","expiry","ledger","todo",'
        '"weight","notes","habits","schedule","sleep","settings"';
    const second =
        '"today","todo","ledger","schedule","plan","tasks","expiry",'
        '"habits","notes","sleep","weight","tools","settings"';
    IslandPreferences read(String order) => IslandPreferences.decode(
      '{"order":[$order],"hidden":["plan","sleep"],'
      '"hints":{"schedule":{"enabled":true,"minutes":30}}}',
    );
    for (final order in [first, second, first.replaceFirst('"plan",', '')]) {
      final result = read(order);
      expect(result.order, islandDefaultOrder);
      expect(result.hidden, {IslandDestination.sleep});
      expect(result.rule(IslandHintKind.schedule), (
        enabled: true,
        minutes: 30,
      ));
    }
    final custom = read(
      first.replaceFirst('"tasks","tools"', '"tools","tasks"'),
    );
    expect(custom.order[1], IslandDestination.tools);
    final manual = custom.reorder(1, 2);
    expect(IslandPreferences.decode(manual.encode()).order, manual.order);
  });

  test('visibility and move operations preserve settings last', () {
    final preferences = IslandPreferences()
        .showing(IslandDestination.tools, false)
        .moveUp(IslandDestination.tasks)
        .moveDown(IslandDestination.today)
        .showing(IslandDestination.settings, false)
        .moveUp(IslandDestination.settings);

    expect(preferences.configurable.take(3), [
      IslandDestination.schedule,
      IslandDestination.today,
      IslandDestination.todo,
    ]);
    expect(preferences.configurable.last, IslandDestination.tools);
    expect(preferences.visible, isNot(contains(IslandDestination.tools)));
    expect(preferences.visible, isNot(contains(IslandDestination.plan)));
    expect(preferences.hidden, <IslandDestination>{IslandDestination.tools});
    expect(preferences.order.last, IslandDestination.settings);
  });

  test(
    'reorder moves an entry to its final index and rejects invalid indexes',
    () {
      final reordered = IslandPreferences().reorder(3, 1);

      expect(reordered.configurable, <IslandDestination>[
        IslandDestination.today,
        IslandDestination.habits,
        IslandDestination.schedule,
        IslandDestination.todo,
        ...islandConfigurableDestinations.skip(4),
      ]);
      expect(reordered.order.last, IslandDestination.settings);
      expect(reordered.reorder(-1, 0).encode(), reordered.encode());
      expect(
        reordered.reorder(0, islandConfigurableDestinations.length).encode(),
        reordered.encode(),
      );
    },
  );

  test('decode normalizes unknown, duplicate and protected settings data', () {
    final preferences = IslandPreferences.decode(
      '{"order":["settings","data","tools","tools","budget","future"],'
      '"hidden":["settings","plan","budget","data"]}',
    );

    expect(preferences.order, <IslandDestination>[
      IslandDestination.tools,
      ...islandDefaultOrder.where(
        (destination) => destination != IslandDestination.tools,
      ),
    ]);
    expect(preferences.hidden, <IslandDestination>{});
    expect(preferences.order.last, IslandDestination.settings);
  });

  test('queued edits persist in the new key across a new container', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = ProviderContainer();
    await first.read(islandPreferencesProvider.future);
    final notifier = first.read(islandPreferencesProvider.notifier);

    expect(
      await Future.wait(<Future<bool>>[
        notifier.setVisible(IslandDestination.tools, false),
        notifier.moveDown(IslandDestination.today),
        notifier.moveUp(IslandDestination.tasks),
        notifier.reorder(4, 1),
      ]),
      everyElement(isTrue),
    );
    final expected = first
        .read(islandPreferencesProvider)
        .requireValue
        .encode();
    first.dispose();

    final stored = await SharedPreferences.getInstance();
    expect(stored.getString(islandPreferencesKey), expected);

    final second = ProviderContainer();
    addTearDown(second.dispose);
    final restored = await second.read(islandPreferencesProvider.future);
    expect(restored.encode(), expected);
    expect(restored.hidden, <IslandDestination>{IslandDestination.tools});
  });

  test('legacy preference keeps each record tab and visibility', () async {
    const legacy =
        '{"order":["ledger","schedule","tools","expiry","todo","weight",'
        '"notes","habits","settings"],"hidden":["expiry","ledger","todo",'
        '"weight","notes","habits","settings"],"selected":"schedule"}';
    SharedPreferences.setMockInitialValues(<String, Object>{
      legacyIslandPreferencesKey: legacy,
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final migrated = await container.read(islandPreferencesProvider.future);

    expect(migrated.order.first, IslandDestination.ledger);
    expect(migrated.hidden, <IslandDestination>{
      IslandDestination.expiry,
      IslandDestination.ledger,
      IslandDestination.todo,
      IslandDestination.weight,
      IslandDestination.notes,
      IslandDestination.habits,
    });
    expect(migrated.order.last, IslandDestination.settings);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getString(islandPreferencesKey), migrated.encode());
    expect(
      IslandPreferences.fromLegacyHub(
        '{"order":["schedule","tools","expiry","ledger","todo","weight",'
        '"notes","habits","settings"],"hidden":["ledger"],'
        '"selected":"schedule"}',
      ).hidden,
      {IslandDestination.ledger},
    );
  });

  test('new preference wins and legacy is ignored after migration', () async {
    const legacy =
        '{"order":["schedule","tools","expiry","ledger","todo","weight",'
        '"notes","habits","settings"],"hidden":["tools"],'
        '"selected":"schedule"}';
    final current = IslandPreferences()
        .moveUp(IslandDestination.ledger)
        .showing(IslandDestination.today, false)
        .encode();
    SharedPreferences.setMockInitialValues(<String, Object>{
      legacyIslandPreferencesKey: legacy,
      islandPreferencesKey: current,
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final loaded = await container.read(islandPreferencesProvider.future);

    expect(loaded.encode(), current);
    expect(loaded.hidden, <IslandDestination>{IslandDestination.today});
    expect(
      (await SharedPreferences.getInstance()).getString(
        legacyIslandPreferencesKey,
      ),
      legacy,
    );
  });
}
