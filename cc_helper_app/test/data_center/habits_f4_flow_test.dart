import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

String _mainEnvelope() => jsonEncode(<String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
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

Future<void> _pumpList(WidgetTester tester, StorageSession session) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: const MaterialApp(
        home: ModuleListPage(module: DataCenterModule.habits),
      ),
    ),
  );
  await _settle(tester);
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

  testWidgets('habits-empty：空库新增习惯后列表仅一条，当天尚未打卡', (tester) async {
    final store = FakeRawStore()..seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    await _pumpList(tester, session);

    expect(find.text('还没有习惯记录'), findsOneWidget);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '跑步');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    expect(find.byType(ModuleFormPage), findsNothing);
    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    final state = await session.service.habitsStore.loadState();
    expect(state.habits, hasLength(1));
    expect(state.habits.single.name, '跑步');
    expect(state.checkins, isEmpty, reason: '新建习惯不会自动打卡');
  });

  testWidgets('habits-add：已有习惯时新增有效名称，列表正好多一条', (tester) async {
    final store = FakeRawStore()..seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final first = await HabitsCommands(session.service.habitsStore)
        .create(name: '跑步');
    expect(first.ok, isTrue);
    await _pumpList(tester, session);
    expect(
      (await session.service.habitsStore.loadState()).habits,
      hasLength(1),
    );

    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, '冥想');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    final state = await session.service.habitsStore.loadState();
    expect(state.habits, hasLength(2));
    expect(state.habits.map((habit) => habit.name).toSet(), <String>{
      '跑步',
      '冥想',
    });
  });

  testWidgets('habits-edit：改名保留已有打卡日期，取消编辑保留旧名', (tester) async {
    final store = FakeRawStore()..seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final commands = HabitsCommands(session.service.habitsStore);
    final created = await commands.create(name: '跑步');
    expect(created.ok, isTrue);
    final habit = (await session.service.habitsStore.loadState()).habits.single;
    final checked = await commands.checkIn(habit.id);
    expect(checked.ok, isTrue);
    final today = habitTodayKey();
    final before = await session.service.habitsStore.loadState();
    expect(before.checkins.map((checkIn) => checkIn.dateKey), <String>[today]);

    await _pumpList(tester, session);
    await tester.tap(find.text('跑步'));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '晨跑');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    var state = await session.service.habitsStore.loadState();
    expect(state.habits.single.id, habit.id);
    expect(state.habits.single.name, '晨跑');
    expect(state.checkins.map((checkIn) => checkIn.dateKey), <String>[today]);

    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, '夜跑');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('放弃本次修改？'), findsOneWidget);
    await tester.tap(find.text('放弃本次修改'));
    await _settle(tester);

    state = await session.service.habitsStore.loadState();
    expect(state.habits.single.name, '晨跑', reason: '取消编辑不写盘');
    expect(state.checkins.map((checkIn) => checkIn.dateKey), <String>[today]);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
  });
}
