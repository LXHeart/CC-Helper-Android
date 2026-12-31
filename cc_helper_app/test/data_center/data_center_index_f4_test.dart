import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

Map<String, dynamic> _mainEnvelope({List<dynamic> items = const <dynamic>[]}) =>
    <String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[
        {'id': 'dairy', 'name': '乳品', 'def': false},
      ],
      'items': items,
      'weights': <dynamic>[],
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    };

Map<String, dynamic> _milk() => <String, dynamic>{
  'id': 'it_1',
  'name': '牛奶',
  'cat': 'dairy',
  'prod': '2026-11-01',
  'shelfVal': 30,
  'shelfUnit': 'd',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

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

Future<void> _seedEightKinds(StorageSession session) async {
  await PersistedLedgerRepository(session: session).add(
    const LedgerRecord(
      id: 'led-1',
      amountCents: 1200,
      direction: LedgerDirection.out,
      categoryId: 'food',
      categoryName: '餐饮',
      dateKey: '2026-12-21',
      note: '午饭',
    ),
  );
  await PersistedExpiryRepository(session: session).add(
    const ExpiryRecord(
      id: 'it-1',
      name: '牛奶',
      categoryId: 'dairy',
      categoryName: '乳品',
      directExpiryDate: '2026-12-25',
    ),
  );
  await PersistedTodoRepository(session: session)
      .add(const TodoRecord(id: 'td-1', title: '交周报'));
  await PersistedWeightRepository(session: session).add(
    const WeightEntry(
      id: 'wt-1',
      grams: 60000,
      dateKey: '2026-12-21',
      unit: 'kg',
    ),
  );
  final noteOutcome = await NotesCommands(session.service.notesStore)
      .add(title: '随手记', body: '今天想到的一件事');
  expect(noteOutcome.ok, isTrue);
  final habitOutcome = await HabitsCommands(session.service.habitsStore)
      .create(name: '跑步');
  expect(habitOutcome.ok, isTrue);
  final scheduleOutcome = await ScheduleCommands(session.service.scheduleStore)
      .add(title: '周会', startDate: '2026-12-21');
  expect(scheduleOutcome.ok, isTrue);
  await PersistedSleepRepository(session: session).add(
    const SleepEntry(
      id: 'sl-1',
      dateKey: '2026-12-21',
      bedtime: '23:30',
      wakeTime: '07:00',
      minutes: 450,
    ),
  );
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 21, 9);
  });
  tearDown(() {
    coreNow = DateTime.now;
    setDB(null);
  });

  testWidgets('data：八类各一条显示 8 个 1；删除记账返回后刷新为 0', (tester) async {
    final store = FakeRawStore()
      ..seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    await _seedEightKinds(session);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(home: DataCenterPage()),
      ),
    );
    await _settle(tester);

    for (final title in <String>[
      '物品与保质期',
      '收支明细',
      '待办事项',
      '体重记录',
      '笔记',
      '习惯打卡',
      '日程安排',
      '睡眠记录',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('1'), findsNWidgets(8));
    expect(find.text('读取失败'), findsNothing);

    await tester.tap(find.text('收支明细'));
    await _settle(tester);
    await tester.tap(find.text('午饭'));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('删除'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await _settle(tester);
    await tester.tap(find.text('删除这笔记账'));
    await _settle(tester);
    expect(await PersistedLedgerRepository(session: session).list(), isEmpty);
    expect(find.text('还没有记账记录'), findsOneWidget);

    await tester.ensureVisible(find.text('返回'));
    await tester.tap(find.text('返回'));
    await _settle(tester);
    expect(find.text('1'), findsNWidgets(7));
    expect(find.text('0'), findsOneWidget, reason: '只有账目入口归零');
  });

  for (final scenario in <(String, String, String)>[
    (StorageKeys.notes, '笔记', '笔记读取失败'),
    (StorageKeys.sleep, '睡眠', '睡眠读取失败'),
  ]) {
    testWidgets('data：损坏${scenario.$2}模块只标该入口读取失败，其余入口可访问', (tester) async {
      final store = FakeRawStore()
        ..seed(
          StorageKeys.main,
          jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_milk()])),
        )
        ..seed(scenario.$1, '{ 这不是合法 JSON');
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(home: DataCenterPage()),
        ),
      );
      await _settle(tester);

      expect(find.text('读取失败'), findsOneWidget);
      final failedRow = find.byKey(
        Key('dc-entry-row-${scenario.$2 == '笔记' ? 'notes' : 'sleep'}'),
      );
      expect(
        find.descendant(of: failedRow, matching: find.text('读取失败')),
        findsOneWidget,
      );

      await tester.tap(find.text('物品与保质期'));
      await _settle(tester);
      expect(find.text('牛奶'), findsOneWidget);
      expect(find.text('读取失败'), findsNothing);
      await tester.ensureVisible(find.text('返回'));
      await tester.tap(find.text('返回'));
      await _settle(tester);

      await tester.ensureVisible(failedRow);
      await tester.pumpAndSettle();
      await tester.ensureVisible(failedRow);
      await tester.tap(find.text(scenario.$2 == '睡眠' ? '睡眠记录' : scenario.$2));
      await _settle(tester);
      expect(find.text(scenario.$3), findsOneWidget);
    });
  }
}
