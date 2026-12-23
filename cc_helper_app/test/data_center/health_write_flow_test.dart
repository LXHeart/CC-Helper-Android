import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterRowTile;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

String _mainEnvelope({
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
  String unit = 'kg',
}) => jsonEncode(<String, dynamic>{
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
  'weightSettings': <String, dynamic>{'unit': unit},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
});

Future<StorageSession> _buildSession(FakeRawStore store) async {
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

Future<void> _scrollListToBottom(WidgetTester tester) async {
  final list = find.byKey(const Key('data-center-list'));
  expect(list, findsOneWidget);
  await tester.drag(list, const Offset(0, -600));
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pumpModule(
  WidgetTester tester,
  FakeRawStore store,
  DataCenterModule module, {
  DateTime Function()? clock,
}) async {
  store.seed(StorageKeys.main, _mainEnvelope());
  final session = await _buildSession(store);
  final container = ProviderContainer(
    overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: ModuleListPage(module: module, clock: clock),
      ),
    ),
  );
  await _settle(tester);
  return container;
}

DateTime _fixedListClock() => DateTime(2026, 12, 21, 12);

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 21, 9);
  });
  tearDown(() {
    coreNow = DateTime.now;
    setDB(null);
  });

  testWidgets('体重空态新增 60 公斤：列表与趋势只有一个真实点', (tester) async {
    final store = FakeRawStore();
    final container = await _pumpModule(tester, store, DataCenterModule.weight);

    expect(find.text('还没有体重记录'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.text('记满 2 条体重后展示趋势图'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-value')),
      '60',
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    expect(find.byType(ModuleFormPage), findsNothing);
    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.text('再记 1 条即可连成趋势线'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final list = find.byKey(const Key('data-center-list'));
    final row = find.descendant(
      of: find.byType(DataCenterRowTile),
      matching: find.text('60.0 公斤'),
    );
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(row, findsOneWidget);
    final entries = await container.read(weightRepositoryProvider).list();
    expect(entries, hasLength(1));
    expect(entries.single.grams, 60000);

    await container
        .read(weightRepositoryProvider)
        .saveProfile(const WeightProfile(unit: 'jin'));
    await _settle(tester);
    final jinRow = find.descendant(
      of: find.byType(DataCenterRowTile),
      matching: find.text('120.0 斤'),
    );
    await tester.scrollUntilVisible(
      jinRow,
      200,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(jinRow, findsOneWidget);
    final afterSwitch = await container.read(weightRepositoryProvider).list();
    expect(afterSwitch.single.grams, 60000);
    expect(afterSwitch.single.unit, 'kg');
  });

  testWidgets('体重列表按 7 天筛选后切斤：同一条 60000 克显示为 120.0 斤', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      _mainEnvelope(
        weights: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'w-filter',
            'weightG': 60000,
            'date': '2026-12-21',
            'note': '',
            'unit': 'kg',
            'source': 'manual',
            'edited': false,
            'createdAt': 1,
          },
          <String, dynamic>{
            'id': 'w-old',
            'weightG': 58000,
            'date': '2026-11-20',
            'note': '',
            'unit': 'kg',
            'source': 'manual',
            'edited': false,
            'createdAt': 2,
          },
        ],
      ),
    );
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(
            module: DataCenterModule.weight,
            clock: _fixedListClock,
          ),
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.byKey(const Key('weight-filter-7d')));
    await _settle(tester);
    await _scrollListToBottom(tester);
    expect(find.byType(DataCenterRowTile), findsOneWidget);
    expect(find.text('60.0 公斤'), findsWidgets);

    await container
        .read(weightRepositoryProvider)
        .saveProfile(const WeightProfile(unit: 'jin'));
    await _settle(tester);

    expect(find.text('120.0 斤'), findsWidgets);
    expect(find.text('60.0 公斤'), findsNothing);
    await _scrollListToBottom(tester);
    expect(find.byType(DataCenterRowTile), findsOneWidget);
    final saved = await container
        .read(weightRepositoryProvider)
        .find('w-filter');
    expect(saved!.grams, 60000);
    expect(saved.unit, 'kg');
  });

  testWidgets('睡眠空态取消不画曲线，再新增 23:30–07:00 后为 450 分钟', (tester) async {
    final store = FakeRawStore();
    final container = await _pumpModule(tester, store, DataCenterModule.sleep);

    expect(find.text('还没有睡眠记录'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.text('记满 2 条睡眠后展示趋势图'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsNothing);
    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.text('记满 2 条睡眠后展示趋势图'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await container.read(sleepRepositoryProvider).list(), isEmpty);

    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-bedtime')),
      '23:30',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-wakeTime')),
      '07:00',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-note')),
      '睡得安稳',
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    await tester.tap(find.byKey(const Key('dc-trend')));
    await tester.pumpAndSettle();
    expect(find.text('再记 1 条即可连成趋势线'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final entries = await container.read(sleepRepositoryProvider).list();
    expect(entries, hasLength(1));
    expect(entries.single.dateKey, '2026-12-21');
    expect(entries.single.minutes, 450);

    final list = find.byKey(const Key('data-center-list'));
    final row = find.descendant(
      of: find.byType(DataCenterRowTile),
      matching: find.text('7小时30分钟'),
    );
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    await tester.tap(row);
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    expect(find.text('23:30–07:00'), findsOneWidget);
    expect(find.text('2026-12-21'), findsWidgets);
    expect(find.text('睡得安稳'), findsOneWidget);
    expect(find.text('7小时30分钟'), findsWidgets);
  });

  testWidgets('睡眠列表按起床日筛选 7 天：前一晚 23:30 入睡记录只出现一次', (tester) async {
    final store = FakeRawStore();
    final container = await _pumpModule(
      tester,
      store,
      DataCenterModule.sleep,
      clock: _fixedListClock,
    );
    final repo = container.read(sleepRepositoryProvider);
    await repo.add(
      const SleepEntry(
        id: 's-current',
        dateKey: '2026-12-21',
        bedtime: '23:30',
        wakeTime: '07:00',
        minutes: 450,
        note: '',
      ),
    );
    await repo.add(
      const SleepEntry(
        id: 's-old',
        dateKey: '2026-12-10',
        bedtime: '23:30',
        wakeTime: '07:00',
        minutes: 450,
        note: '',
      ),
    );
    await _settle(tester);

    await tester.tap(find.byKey(const Key('sleep-filter-7d')));
    await _settle(tester);
    await _scrollListToBottom(tester);
    expect(find.byType(DataCenterRowTile), findsOneWidget);
    expect(find.textContaining('23:30–07:00 · 2026-12-21'), findsOneWidget);
    expect(find.textContaining('2026-12-10'), findsNothing);
  });

  testWidgets('睡眠编辑拦截 29 分钟并保留输入，30 与 960 可保存，961 被拦截', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container
        .read(sleepRepositoryProvider)
        .add(
          const SleepEntry(
            id: 's1',
            dateKey: '2026-12-21',
            bedtime: '23:30',
            wakeTime: '07:00',
            minutes: 450,
            note: '',
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.sleep),
        ),
      ),
    );
    await _settle(tester);
    final row = find.descendant(
      of: find.byType(DataCenterRowTile),
      matching: find.text('7小时30分钟'),
    );
    final list = find.byKey(const Key('data-center-list'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    await tester.tap(row);
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);

    final bedtime = find.byKey(
      const ValueKey<String>('module-form-input-bedtime'),
    );
    final wakeTime = find.byKey(
      const ValueKey<String>('module-form-input-wakeTime'),
    );
    await tester.enterText(bedtime, '23:31');
    await tester.enterText(wakeTime, '00:00');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('睡眠时长要在 30 分钟到 16 小时之间。'), findsOneWidget);
    expect(tester.widget<TextField>(wakeTime).controller!.text, '00:00');
    var saved = await container.read(sleepRepositoryProvider).find('s1');
    expect(saved!.minutes, 450);

    await tester.enterText(bedtime, '23:30');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    saved = await container.read(sleepRepositoryProvider).find('s1');
    expect(saved!.minutes, 30);

    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    await tester.enterText(bedtime, '08:00');
    await tester.enterText(wakeTime, '00:00');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    saved = await container.read(sleepRepositoryProvider).find('s1');
    expect(saved!.minutes, 960);

    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    await tester.enterText(bedtime, '07:59');
    await tester.enterText(wakeTime, '00:00');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('睡眠时长要在 30 分钟到 16 小时之间。'), findsOneWidget);
    expect(tester.widget<TextField>(bedtime).controller!.text, '07:59');
    saved = await container.read(sleepRepositoryProvider).find('s1');
    expect(saved!.minutes, 960);
  });
}
