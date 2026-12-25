// ============================================================================
// test/data_center/reminder_alarm_channel_test.dart —— 提醒方式「系统闹钟」保存链路
// ----------------------------------------------------------------------------
// 口径（第 2 批提醒体系）：
//   · 提醒方式默认通知栏通知；可选「自动设置系统闹钟」，不弹时钟页面直接设；
//   · 选闹钟时通知栏照常排（兜底）；设不上要当场明示并回落通知栏；
//   · 只有今天 / 明天可设闹钟，远期选项置灰并说明原因；
//   · 待办只有日期没有时刻时，系统闹钟固定 09:00，表单里明示。
// ============================================================================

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
        .setMockMethodCallHandler(
          const MethodChannel(kAlarmClockChannel),
          null,
        );
  });

  void installAlarmHandler({
    required bool result,
    required List<MethodCall> calls,
  }) {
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
    await tester.tap(find.text('自动设置系统闹钟'));
    await tester.pumpAndSettle();
  }

  final tomorrow = _dateKey(DateTime.now().add(const Duration(days: 1)));
  final farFuture = _dateKey(DateTime.now().add(const Duration(days: 2)));

  testWidgets('选系统闹钟保存：直接拉起时钟（不弹确认页），保留 alarm 并有提示', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: true, calls: calls);

    final container = await _pumpForm(
      tester,
      dueISO: tomorrow,
      dueTime: '10:00',
    );
    await pickAlarmChannel(tester);

    expect(
      find.textContaining('系统闹钟设为 09:50'),
      findsOneWidget,
      reason: '选好方式后表单明示闹钟时刻与通知兜底',
    );
    await _tapVisible(tester, find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    expect(calls, hasLength(1), reason: '只拉起一次系统时钟');
    expect(calls.single.method, 'set');
    final args = Map<String, Object?>.from(calls.single.arguments as Map);
    expect(args['hour'], 9);
    expect(args['minute'], 50);
    expect(find.textContaining('已设置系统闹钟 09:50'), findsOneWidget);
    expect(find.textContaining('通知栏提醒按所选的提醒规则另行安排'), findsOneWidget);

    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record, isNotNull);
    expect(record!.reminder?['channel'], 'alarm', reason: '闹钟设成功 → 保留 alarm');
  });

  testWidgets('系统闹钟没设上：当场明示并回落通知栏（落库改回 notification）', (tester) async {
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

    expect(calls, hasLength(1));
    expect(find.textContaining('系统闹钟没设上，已改用通知栏提醒'), findsOneWidget);

    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record!.reminder?['channel'], 'notification', reason: '设不上回落通知栏');
    expect(record.reminder?['mode'], 'offset', reason: '只改方式，提醒时机不动');
    expect(record.reminder?['offset'], '10m');
  });

  testWidgets('后天及以后：系统闹钟选项置灰并提示远期用通知栏', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: true, calls: calls);

    await _pumpForm(tester, dueISO: farFuture, dueTime: '10:00');
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('module-form-choice-channel')),
    );

    expect(find.text('自动设置系统闹钟'), findsOneWidget);
    expect(
      find.text('系统闹钟只能设今天或明天，远期请用通知栏提醒。'),
      findsOneWidget,
      reason: '禁用项旁给原因',
    );
    // 点灰掉的选项不生效：仍停在「通知栏通知」，弹窗还在。
    await tester.tap(find.text('自动设置系统闹钟'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(find.text('通知栏通知'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('只有日期没有时刻：系统闹钟固定 09:00，表单里明示', (tester) async {
    final calls = <MethodCall>[];
    installAlarmHandler(result: true, calls: calls);

    await _pumpForm(tester, dueISO: tomorrow);
    await pickAlarmChannel(tester);
    expect(
      find.textContaining('系统闹钟设为 09:00'),
      findsOneWidget,
      reason: '无时刻待办的闹钟默认 09:00 要显示在表单里',
    );
    expect(find.textContaining('通知栏提醒按下方预览时间另行安排'), findsOneWidget);
  });
}
