// ============================================================================
// test/notify/todo_alarm_bridge_test.dart —— 自建 alarm 桥（批 9 S4 · §3.2）
// ----------------------------------------------------------------------------
// 依据：工程设计 §7 S4 验证门「桥的受控触发集成测试（fake channel）」+
//       §3.2（MethodChannel 契约：schedule/cancel/configure/canScheduleExactAlarms；
//       headless 回调入口与分发路由）+ §3.6（载荷最小化）。
//
// 【受控触发】（fake channel）
//   用 TestDefaultBinaryMessenger 注册 `cc_helper/alarm` 的 mock handler，
//   断言 Dart → 原生的方法名与参数形状（id / at / exact / payload）。
//   真通道冒烟在模拟器走查（单独留证），不在本文件冒称。
// ============================================================================

import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetCoreDb);

  group('载荷编解码（§3.6 最小化）', () {
    test('encode/decode 往返：source/todoId/revision/generation/event', () {
      const payload = TodoAlarmPayload(
        source: 'alarm',
        todoId: 't-1',
        deadlineRevision: 2,
        generation: 3,
      );
      final decoded = TodoAlarmPayload.tryDecode(payload.encode());
      expect(decoded?.source, 'alarm');
      expect(decoded?.todoId, 't-1');
      expect(decoded?.deadlineRevision, 2);
      expect(decoded?.generation, 3);
    });
    test('system 源带 event（timeSet / timezoneChanged / dateChanged）', () {
      const payload = TodoAlarmPayload(
        source: 'system',
        event: 'timezoneChanged',
      );
      final decoded = TodoAlarmPayload.tryDecode(payload.encode());
      expect(decoded?.source, 'system');
      expect(decoded?.event, 'timezoneChanged');
    });
    test('不认识的 source / 坏 JSON → null（不猜）', () {
      expect(TodoAlarmPayload.tryDecode('{"source":"bogus"}'), isNull);
      expect(TodoAlarmPayload.tryDecode('not-json'), isNull);
      expect(
        TodoAlarmPayload.tryDecode('{"todoId":"x"}'),
        isNull,
        reason: '缺 source',
      );
    });
  });

  group('alarm id 命名空间（§4.1 与 expiry 隔离）', () {
    test('稳定：同 id 恒同码；跨前缀不同（alarm vs notify 隔离）', () {
      expect(todoAlarmRequestCode('a'), todoAlarmRequestCode('a'));
      expect(todoAlarmRequestCode('a'), isNot(todoAlarmRequestCode('b')));
      expect(
        todoAlarmRequestCode('a'),
        isNot(todoNotificationIdFor('a')),
        reason: '同算法不同输入域（前缀不同）→ 值域隔离',
      );
      // 31 位正整数（PendingIntent requestCode 合法域）。
      expect(todoAlarmRequestCode('a'), greaterThan(0));
      expect(todoAlarmRequestCode('a'), lessThan(0x80000000));
    });
  });

  group('fake channel · MethodChannelTodoAlarmBridge（受控触发）', () {
    const channel = MethodChannel('cc_helper/alarm');
    final invoked = <({String method, Object? args})>[];
    Object? Function(String method, Object? args)? responder;

    setUp(() {
      invoked.clear();
      responder = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            invoked.add((method: call.method, args: call.arguments));
            return responder?.call(call.method, call.arguments);
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('CC-0131 已授权后以实际登记回执为准，显示精确、降级和失败', () async {
      final bridge = MethodChannelTodoAlarmBridge();
      const payload = TodoAlarmPayload(source: 'alarm', todoId: 'test');
      for (final (value, expected, label) in [
        ('exact', AlarmReceipt.exact, '精确排程'),
        ('approximate', AlarmReceipt.approximate, '近似排程'),
        ('failed', AlarmReceipt.failed, '排程失败'),
      ]) {
        responder = (method, args) =>
            method == 'canScheduleExactAlarms' ? true : value;
        expect(await bridge.scheduleWithReceipt(payload, 42), expected);
        expect(
          await bridge.schedule(payload, 42),
          expected != AlarmReceipt.failed,
        );
        expect((await bridge.lastScheduleResult())?.label, contains(label));
      }
    });

    test('schedule：exact 授权 → {id, at, exact:true, payload}', () async {
      responder = (method, args) =>
          method == 'canScheduleExactAlarms' ? true : true;
      final bridge = MethodChannelTodoAlarmBridge();
      const payload = TodoAlarmPayload(
        source: 'alarm',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      final ok = await bridge.schedule(payload, 1234567890, timedTodo: true);
      expect(ok, isTrue);
      final call = invoked.lastWhere((i) => i.method == 'schedule');
      final args = call.args! as Map<Object?, Object?>;
      expect(args['id'], todoAlarmRequestCode('t-1'));
      expect(args['at'], 1234567890);
      expect(args['exact'], isTrue);
      expect(args['timedTodo'], isTrue);
      expect(args['payload'], payload.encode());
      final decoded = TodoAlarmPayload.tryDecode(args['payload']! as String);
      expect(decoded?.todoId, 't-1');
      expect(decoded?.source, 'alarm');
    });

    test('默认排程不使用系统下一次闹钟入口', () async {
      responder = (method, args) => true;
      await MethodChannelTodoAlarmBridge().schedule(
        const TodoAlarmPayload(source: 'alarm', todoId: 'ritual:morning'),
        42,
      );
      final args = invoked.last.args! as Map<Object?, Object?>;
      expect(args['exact'], isTrue);
      expect(args.containsKey('timedTodo'), isFalse);
    });

    test('exact 未授权 → 降级 inexact（exact:false，PRO-AC-35 降级路径）', () async {
      responder = (method, args) =>
          method == 'canScheduleExactAlarms' ? false : true;
      final bridge = MethodChannelTodoAlarmBridge();
      await bridge.schedule(
        const TodoAlarmPayload(source: 'alarm', todoId: 't-2'),
        42,
        timedTodo: true,
      );
      final call = invoked.lastWhere((i) => i.method == 'schedule');
      expect((call.args! as Map<Object?, Object?>)['exact'], isFalse);
      expect(
        (call.args! as Map<Object?, Object?>).containsKey('timedTodo'),
        isFalse,
      );
    });

    test('cancel：按稳定 id 撤', () async {
      final bridge = MethodChannelTodoAlarmBridge();
      await bridge.cancel('t-3');
      final call = invoked.single;
      expect(call.method, 'cancel');
      expect(
        (call.args! as Map<Object?, Object?>)['id'],
        todoAlarmRequestCode('t-3'),
      );
    });

    test('configure：登记回调句柄', () async {
      final bridge = MethodChannelTodoAlarmBridge();
      await bridge.configure(987654);
      final call = invoked.single;
      expect(call.method, 'configure');
      expect((call.args! as Map<Object?, Object?>)['handle'], 987654);
    });

    test('平台异常 / 未挂 handler → false（不假报已排）', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null); // 未挂 handler
      final bridge = MethodChannelTodoAlarmBridge();
      expect(
        await bridge.schedule(
          const TodoAlarmPayload(source: 'alarm', todoId: 't-4'),
          42,
        ),
        isFalse,
        reason: 'MissingPluginException → 如实 false',
      );
      expect(await bridge.cancel('t-4'), isFalse);
    });
  });

  group('分发路由 · runTodoAlarmDispatch（注入 deps）', () {
    late FakeRawStore raw;
    late TodoStore todoStore;
    late FakeTodoAlarmGateway bridge;
    late FakeTodoReminderPublisher publisher;

    setUp(() {
      raw = FakeRawStore();
      todoStore = TodoStore(rawStore: raw);
      bridge = FakeTodoAlarmGateway();
      publisher = FakeTodoReminderPublisher();
    });

    TodoAlarmDeps depsAt(int y, int m, int d, int hh, int mm, [int ss = 0]) {
      final nowUtc = DateTime.utc(y, m, d, hh, mm, ss);
      return TodoAlarmDeps(
        session: StorageSession(
          StorageService(rawStore: raw, todoStore: todoStore),
        ),
        zone: const FixedOffsetZone(),
        settings: () => const ReminderGlobalSettings(dndEnabled: false),
        bridge: bridge,
        publisher: publisher,
        now: () => DateTime.fromMillisecondsSinceEpoch(
          nowUtc.millisecondsSinceEpoch - 8 * 60 * 60000,
          isUtc: true,
        ),
      );
    }

    test('alarm 源 → 发布门路径（报告带 verdict）', () async {
      await seedSlotTask(todoStore, 'd-1');
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(
          source: 'alarm',
          todoId: 'd-1',
          deadlineRevision: 1,
          generation: 1,
        ),
        deps: depsAt(2030, 6, 20, 7, 0, 20), // 槽内
      );
      expect(report['ok'], isTrue);
      expect(report['verdict'], 'claimAndPublish');
      expect(publisher.published, hasLength(1), reason: '门走通 → 发布');
    });

    test('boot 源 → 对账路径（报告带 actions；计划点仍未来 → 重排）', () async {
      await seedSlotTask(todoStore, 'd-2');
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(source: 'boot'),
        deps: depsAt(2030, 6, 19, 12, 0), // 计划点（07:00）仍未来
      );
      expect(report['ok'], isTrue);
      expect(report['source'], 'boot');
      final actions = report['actions']! as List<Object?>;
      expect(actions, contains('rearm'), reason: '计划点仍未来 → 重排');
      expect(bridge.scheduled, isNotEmpty, reason: 'boot 后桥重排');
    });

    test('CC-0206 后台分发保留重排决策、原生失败与目标版本', () async {
      await seedSlotTask(todoStore, 'd-3');
      bridge.scheduleSucceeds = false;
      final deps = depsAt(2030, 6, 19, 12, 0);
      Future<Map<String, Object?>> boot() => runTodoAlarmDispatch(
        const TodoAlarmPayload(source: 'boot'),
        deps: deps,
      );
      final report = await boot();
      expect(report['actions'], ['rearm']);
      expect(report['ok'], isFalse);
      expect(report['reason'], 'bridgeScheduleFailed');
      expect(report['failures'], [
        {
          'index': 0,
          'bridgeOk': false,
          'reason': 'bridgeScheduleFailed',
          'deadlineRevision': 1,
          'generation': 2,
          'plannedAtEpoch': bridge.scheduled.first.atMs,
        },
      ]);
      bridge.scheduleSucceeds = true;
      final recovered = await boot();
      expect(recovered['ok'], isTrue);
      expect(recovered.containsKey('failures'), isFalse);
    });

    test('CC-0207 同批重排成功、撤销失败，后台准确标明哪一条未确认', () async {
      await seedSlotTask(todoStore, 'd-4');
      await seedSlotTask(todoStore, 'd-5');
      await todoStore.mutate(
        (tasks) => [
          tasks.first,
          {...tasks.last, 'done': true},
        ],
      );
      bridge.cancelSucceeds = false;
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(source: 'boot'),
        deps: depsAt(2030, 6, 19, 12, 0),
      );
      expect(report['actions'], ['rearm', 'noop']);
      expect(report['ok'], isFalse);
      expect(report['reason'], 'bridgeCancelFailed');
      expect(report['failures'], [
        {
          'index': 1,
          'bridgeOk': false,
          'reason': 'bridgeCancelFailed',
          'deadlineRevision': 1,
          'generation': 1,
        },
      ]);
    });

    test('无法取得文档目录时不在临时空库执行后台对账', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(source: 'boot'),
        deps: null,
      );
      expect(report['ok'], isFalse);
      expect(report['reason'], 'deps_unavailable');
    });
  });
}

// ---------------------------------------------------------------------------
// 本文件辅助
// ---------------------------------------------------------------------------

/// 播种一条截止时任务（已建立排程；触发时刻由 deps 决定）。
Future<void> seedSlotTask(TodoStore store, String id) async {
  final result = await store.mutate((List<Map<String, dynamic>> tasks) {
    final task = todoMakeTaskV2(<String, dynamic>{
      'id': id,
      'title': '分发路由',
      'source': todoSourceManual,
      'createdAt': 0,
      'dueISO': '2030-06-20',
      'now': DateTime.now(),
    });
    task['dueTime'] = '07:00';
    task['reminder'] = <String, dynamic>{
      'mode': 'atDeadline',
      'sound': 'inherit',
    };
    task['deadlineRevision'] = 1;
    task['ledger'] = <String, dynamic>{'generation': 1, 'state': 'scheduled'};
    return <Map<String, dynamic>>[...tasks, task];
  });
  if (result['ok'] != true) throw StateError('seedSlotTask failed');
}
