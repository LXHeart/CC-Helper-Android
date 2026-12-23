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
      '每日规划',
      '定时任务',
      '工具箱',
      '物品与保质期',
      '记账',
      '待办事项',
      '体重记录',
      '笔记',
      '习惯打卡',
      '日程安排',
      '睡眠记录',
      '设置',
    ]);
    expect(preferences.visible.last, IslandDestination.settings);
    expect(preferences.hidden, isEmpty);
  });

  test('visibility and move operations preserve settings last', () {
    final preferences = IslandPreferences()
        .showing(IslandDestination.tools, false)
        .moveUp(IslandDestination.tasks)
        .moveDown(IslandDestination.today)
        .showing(IslandDestination.settings, false)
        .moveUp(IslandDestination.settings);

    expect(preferences.configurable, <IslandDestination>[
      IslandDestination.tasks,
      IslandDestination.today,
      IslandDestination.plan,
      IslandDestination.tools,
      ...islandConfigurableDestinations.skip(4),
    ]);
    expect(preferences.visible, <IslandDestination>[
      IslandDestination.tasks,
      IslandDestination.today,
      IslandDestination.plan,
      ...islandConfigurableDestinations.skip(4),
      IslandDestination.settings,
    ]);
    expect(preferences.hidden, <IslandDestination>{IslandDestination.tools});
    expect(preferences.order.last, IslandDestination.settings);
  });

  test(
    'reorder moves an entry to its final index and rejects invalid indexes',
    () {
      final reordered = IslandPreferences().reorder(3, 1);

      expect(reordered.configurable, <IslandDestination>[
        IslandDestination.today,
        IslandDestination.tools,
        IslandDestination.plan,
        IslandDestination.tasks,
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
      IslandDestination.today,
      IslandDestination.plan,
      IslandDestination.tasks,
      ...islandConfigurableDestinations.skip(4),
      IslandDestination.settings,
    ]);
    expect(preferences.hidden, <IslandDestination>{IslandDestination.plan});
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
