// ============================================================================
// test/data_center/todo_empty_flow_test.dart —— 待办空态（D2 · todo-empty）
// ----------------------------------------------------------------------------
// 依据：136 表 `todo-empty`（从零条新增无截止待办，回列表能查到）。
//
// 【断言面】空态文案 + 空态动作「新增待办」→ 只填标题保存（不填截止日期）→
//   回列表能查到这一条（无截止日落在未定日期）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  setUp(() => setDB(null));

  testWidgets('CC-0222 返回时重读通知权限，禁用通知仍可保存带提醒的待办', (tester) async {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger = tester.binding.defaultBinaryMessenger;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    var enabled = false;
    var opened = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'areNotificationsEnabled') return enabled;
      if (call.method == 'openAppNotificationSettings') {
        opened++;
        return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = FakeRawStore();
    store.seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '买灯泡',
    );
    await tester.tap(find.byKey(const Key('module-form-date-due')));
    await _settle(tester);
    await tester.tap(find.text('OK'));
    await _settle(tester);
    await tester.dragUntilVisible(
      find.text('打开通知设置'),
      find.byType(ListView),
      const Offset(0, -160),
    );
    await _settle(tester);
    expect(find.textContaining('待办可以保存'), findsOneWidget);
    await tester.tap(find.text('打开通知设置'));
    await _settle(tester);
    expect(opened, 1);
    for (final state in [true, false]) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      enabled = state;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _settle(tester);
      expect(find.text('系统已允许通知。'), state ? findsOneWidget : findsNothing);
    }
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.textContaining('待办已保存。系统通知已关闭'), findsOneWidget);
    final saved = (await container.read(todoRepositoryProvider).list()).single;
    expect(saved.dueDate, isNotNull);
    expect(saved.reminder, isNotNull);
  });

  testWidgets('空态走「新增待办」建一条无截止待办，回列表能查到', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);

    expect(find.text('还没有待办记录'), findsOneWidget);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '买灯泡',
    );
    await tester.ensureVisible(find.byKey(const Key('dc-form-save')));
    await tester.pumpAndSettle();
    store.readLog.clear();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(store.readLog, isNot(contains('record-image-cleanup')));

    expect(find.byType(ModuleFormPage), findsNothing, reason: '保存成功回列表');
    expect(find.text('买灯泡'), findsNothing);
    await tester.tap(find.text('未定日期'));
    await tester.pumpAndSettle();
    expect(find.text('买灯泡'), findsOneWidget, reason: '无截止日落在未定日期');
    expect(find.text('还没有待办记录'), findsNothing);
    final tasks = await container.read(todoRepositoryProvider).list();
    expect(tasks, hasLength(1));
    expect(tasks.single.dueDate, isNull);
    expect(tasks.single.reminder, isNotNull, reason: '新建落默认提醒配置');
  });
}
