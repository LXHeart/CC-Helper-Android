// ============================================================================
// 体重 / 习惯详情页脚、历史日历编辑与跨日刷新回归。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart'
    show HabitsCommands;
import 'package:cc_helper_app/agent/domain_models.dart' show WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedWeightRepository, StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show habitsListProvider, weightListProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterModule;
import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

Future<StorageSession> _session(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Map<String, dynamic> _mainEnvelope(List<Map<String, dynamic>> weights) =>
    <String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[],
      'items': <dynamic>[],
      'weights': weights,
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    };

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 8, 9);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  testWidgets('体重详情不显示对话修改页脚', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(_mainEnvelope(<Map<String, dynamic>>[])),
    );
    final session = await _session(store);
    await PersistedWeightRepository(session: session)
        .add(const WeightEntry(id: 'w1', grams: 65000, dateKey: '2026-12-07'));
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(weightListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleDetailPage(module: DataCenterModule.weight, id: 'w1'),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('到对话中修改这条'), findsNothing);
    expect(find.byKey(const Key('dc-detail-footer')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('习惯详情不显示对话修改页脚', (tester) async {
    final store = FakeRawStore();
    final session = await _session(store);
    final created = await HabitsCommands(session.service.habitsStore)
        .create(name: '每日步行');
    final result = created.data! as Map<String, dynamic>;
    final habit = result['habit']! as Map<String, dynamic>;
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(habitsListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: ModuleDetailPage(
            module: DataCenterModule.habits,
            id: habit['id']! as String,
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('到对话中修改这条'), findsNothing);
    expect(find.byKey(const Key('dc-detail-footer')), findsNothing);
    expect(find.text('设为系统闹钟'), findsNothing);
    expect(find.text('打卡历史'), findsOneWidget);
    expect(find.byType(HabitHistoryCalendar), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('历史日历可补卡和撤销，今天打卡保持简洁', (tester) async {
    final store = FakeRawStore();
    final session = await _session(store);
    coreNow = () => DateTime(2026, 12, 6, 9);
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final commands = HabitsCommands(session.service.habitsStore);
    final created = await commands.create(name: '每日步行');
    final habit = created.data! as Map<String, dynamic>;
    final habitMap = habit['habit']! as Map<String, dynamic>;
    final id = habitMap['id']! as String;
    expect((await commands.checkIn(id)).ok, isTrue);
    coreNow = () => DateTime(2026, 12, 7, 9);
    expect((await commands.checkIn(id)).ok, isTrue);
    coreNow = () => DateTime(2026, 12, 8, 9);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(habitsListProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.dark),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: ModuleDetailPage(module: DataCenterModule.habits, id: id),
        ),
      ),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('连续 2 天'), findsNothing);
    expect(find.text('历史日期仅供查看，打卡和撤销只作用于今天。'), findsNothing);
    expect(find.byKey(const Key('dc-detail-edit')), findsOneWidget);

    final scrollable = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    final historyCell = find.byKey(
      const ValueKey<String>('habit-calendar-2026-12-07'),
    );
    await tester.scrollUntilVisible(historyCell, 180, scrollable: scrollable);
    await tester.ensureVisible(historyCell);
    await tester.pumpAndSettle();
    expect(
      find.ancestor(of: historyCell, matching: find.byType(InkWell)),
      findsOneWidget,
    );
    store.writeLog.clear();
    await tester.tap(historyCell);
    await _settle(tester);
    expect(
      store.writeLog.where((key) => key == StorageKeys.habits),
      isNotEmpty,
      reason: '历史日期可以切换打卡状态',
    );
    expect(
      (await session.service.habitsStore.loadState()).checkins.map(
        (c) => c.dateKey,
      ),
      isNot(contains('2026-12-07')),
    );

    final dailyToggle = find.byKey(const Key('habit-daily-toggle'));
    await tester.scrollUntilVisible(dailyToggle, -180, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(dailyToggle.hitTestable(), findsOneWidget);
    await tester.tap(dailyToggle);
    await _settle(tester);
    expect(find.text('今天已打卡。'), findsNothing);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map(
        (c) => c.dateKey,
      ),
      containsAll(<String>['2026-12-06', '2026-12-08']),
    );
    expect(
      (await session.service.habitsStore.loadState()).checkins.map(
        (c) => c.dateKey,
      ),
      isNot(contains('2026-12-07')),
      reason: '已撤销的历史打卡不会被今日打卡复活',
    );
    expect(find.text('连续 3 天'), findsNothing);

    await tester.ensureVisible(dailyToggle);
    await tester.tap(dailyToggle);
    await _settle(tester);
    expect(find.text('已撤销今天打卡。'), findsNothing);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map(
        (c) => c.dateKey,
      ),
      isNot(contains('2026-12-08')),
    );
    expect(find.text('连续 2 天'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('习惯详情跨到次日会刷新按钮，并把新打卡写到新的本地日', (tester) async {
    final store = FakeRawStore();
    final session = await _session(store);
    var now = DateTime(2026, 12, 8, 23, 59, 59);
    coreNow = () => now;
    final commands = HabitsCommands(session.service.habitsStore);
    final created = await commands.create(name: '每日步行');
    final createdHabit =
        (created.data! as Map<String, dynamic>)['habit']!
            as Map<String, dynamic>;
    final id = createdHabit['id']! as String;
    expect((await commands.checkIn(id)).ok, isTrue);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(habitsListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ModuleDetailPage(
            module: DataCenterModule.habits,
            id: id,
            clock: () => now,
          ),
        ),
      ),
    );
    await _settle(tester);
    final dailyToggle = find.byKey(const Key('habit-daily-toggle'));
    expect(
      find.descendant(
        of: dailyToggle,
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    final scrollable = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(dailyToggle, 180, scrollable: scrollable);

    now = DateTime(2026, 12, 9);
    coreNow = () => now;
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(
      find.descendant(
        of: dailyToggle,
        matching: find.byIcon(Icons.radio_button_unchecked),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(dailyToggle);
    await tester.tap(dailyToggle);
    await _settle(tester);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map(
        (c) => c.dateKey,
      ),
      containsAll(<String>['2026-12-08', '2026-12-09']),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
