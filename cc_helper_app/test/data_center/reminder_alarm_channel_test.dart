import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/agent/tools/alarm_tools.dart'
    show kAlarmClockChannel;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

String _dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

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

String _todoEnvelope({required String dueISO, String? dueTime}) =>
    jsonEncode(<String, dynamic>{
      'version': 2,
      'tasks': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 't-1',
          'title': '取快递',
          'dueISO': dueISO,
          'dueTime': dueTime,
          'repeat': '',
          'note': '',
          'source': 'manual',
          'done': false,
          'doneAt': null,
          'createdAt': 1,
          'reminder': <String, dynamic>{
            'mode': 'offset',
            'offset': '10m',
            'sound': 'silent',
            'channel': 'notification',
          },
          'deadlineRevision': 1,
          'postponeCount': 0,
        },
      ],
      'updatedAt': 1,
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

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// 挂上表单页（从占位首页 push 进来，保存后能正常 pop 回去）。
Future<ProviderContainer> _pumpForm(
  WidgetTester tester, {
  required String dueISO,
  String? dueTime,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final store = FakeRawStore();
  store.seed(StorageKeys.main, _mainEnvelope());
  store.seed(
    StorageKeys2.todo,
    _todoEnvelope(dueISO: dueISO, dueTime: dueTime),
  );
  final session = await _buildSession(store);
  final container = ProviderContainer(
    overrides: [storageSessionProvider.overrideWithValue(session)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('open-todo-form'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ModuleFormPage(
                      module: DataCenterModule.todo,
                      id: 't-1',
                    ),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open-todo-form')));
  await _settle(tester);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kTodoAlarmChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(kAlarmClockChannel),
          null,
        );
  });

  void installAlarmHandler({
    required bool result,
    bool notifications = true,
    required List<MethodCall> calls,
  }) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          kTodoAlarmChannel,
          (call) async => call.method == "canShowRing" ? notifications : result,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(kAlarmClockChannel), (
          MethodCall call,
        ) async {
          calls.add(call);
          return result;
        });
  }

  Future<void> pickAlarmChannel(WidgetTester tester) async {
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('module-form-choice-channel')),
    );
    await tester.tap(find.text('闹钟'));
    await tester.pumpAndSettle();
  }

  final tomorrow = _dateKey(DateTime.now().add(const Duration(days: 1)));
  final farFuture = _dateKey(DateTime.now().add(const Duration(days: 2)));

  for (final date in [tomorrow, farFuture]) {
    testWidgets('保存 $date 的应用内闹钟不打开系统时钟', (tester) async {
      final calls = <MethodCall>[];
      installAlarmHandler(result: true, calls: calls);
      final container = await _pumpForm(tester, dueISO: date, dueTime: '10:00');
      await pickAlarmChannel(tester);
      expect(find.text('提醒声音'), findsNothing);
      await _tapVisible(tester, find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(calls, isEmpty);
      final record = await container.read(todoRepositoryProvider).find('t-1');
      expect(record!.reminder?['channel'], 'alarm');
    });
  }
  testWidgets('没有精确权限时保留闹钟草稿，明确报错，不修改原记录', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: false, calls: calls);
    final container = await _pumpForm(
      tester,
      dueISO: tomorrow,
      dueTime: '10:00',
    );
    await pickAlarmChannel(tester);
    await _tapVisible(tester, find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(calls, isEmpty);
    expect(find.textContaining('闹钟和提醒权限'), findsOneWidget);
    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record!.reminder?['channel'], 'notification');
  });
  testWidgets('通知权限被拒时保留闹钟草稿，明确报错，不修改原记录', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: true, notifications: false, calls: calls);
    final container = await _pumpForm(
      tester,
      dueISO: tomorrow,
      dueTime: '10:00',
    );
    await pickAlarmChannel(tester);
    await _tapVisible(tester, find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(calls, isEmpty);
    expect(find.textContaining('通知权限'), findsOneWidget);
    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record!.reminder?['channel'], 'notification');
  });
  testWidgets('关闭提醒不再展示时间声音，也不创建闹钟', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: false, calls: calls);
    final container = await _pumpForm(
      tester,
      dueISO: tomorrow,
      dueTime: '10:00',
    );
    await _tapVisible(
      tester,
      find.byKey(const Key('module-form-choice-channel')),
    );
    await tester.tap(find.text('关闭提醒'));
    await tester.pumpAndSettle();
    expect(find.text('提醒时间'), findsNothing);
    await _tapVisible(tester, find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(calls, isEmpty);
    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record!.reminder?['mode'], 'off');
  });
}
