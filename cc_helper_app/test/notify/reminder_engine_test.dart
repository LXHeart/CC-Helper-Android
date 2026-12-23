// ============================================================================
// test/notify/reminder_engine_test.dart —— 引擎接线（批 9 S4 · §2.4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.4（写成功后
//       依次触发：变更信号 → 提醒重排钩子——S4 的消费面）+ §3.4（应用启动
//       对账触发源）。
//
// 【断言面】变更信号(todo) → ReminderCommander.syncAll 的真实链路：
//   写一条带提醒的任务 → 桥收到排程调用；撤掉（改 off）→ 桥收到撤。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/notify/reminder_engine.dart';
import 'package:cc_helper_app/notify/todo_reminder_publisher.dart'
    show TodoNotifyChildRegistry, resetSharedTodoNotifyMaintenanceForTest;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/settings/settings_store.dart'
    show SettingsPrefKeys, SharedSettingsPrefs;
import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetCoreDb);

  test('同一句柄重复 install 不重复订阅；dispose 后不可重新安装', () async {
    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final deps = TodoAlarmDeps(
      session: session,
      zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: FakeTodoAlarmGateway(),
      publisher: FakeTodoReminderPublisher(),
    );
    final handle = await installReminderEngine(session: session, deps: deps);
    addTearDown(handle.dispose);
    final signal = session.service.changeSignal;
    // ⚠️ P1-1：引擎订阅两个域（todo + schedule 各一个监听）→ 2 个；
    //   重复 install 不得再加，dispose 后归零（不变量不变，只改计数）。
    expect(signal.listenerCount, 2);

    handle.install();
    expect(signal.listenerCount, 2);

    handle.dispose();
    expect(signal.listenerCount, 0);
    handle.install();
    expect(signal.listenerCount, 0);
  });

  test('变更信号(todo) → syncAll：新任务带提醒 → 桥排程；改 off → 桥撤', () async {
    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final bridge = FakeTodoAlarmGateway();
    final deps = TodoAlarmDeps(
      session: session,
      zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: bridge,
      publisher: FakeTodoReminderPublisher(),
      now: () => DateTime.fromMillisecondsSinceEpoch(
        DateTime.utc(2030, 6, 19, 4, 0).millisecondsSinceEpoch - 8 * 60 * 60000,
        isUtc: true,
      ),
    );
    final handle = await installReminderEngine(session: session, deps: deps);
    addTearDown(handle.dispose);

    // ── 写一条带提醒的任务（写成功 → changeSignal(todo) → syncAll）──────
    await todoStore.mutate((List<Map<String, dynamic>> tasks) {
      final task = todoMakeTaskV2(<String, dynamic>{
        'id': 'e-1',
        'title': '接线',
        'source': todoSourceManual,
        'createdAt': 0,
        'dueISO': '2030-06-25',
        'now': DateTime.now(),
      });
      task['dueTime'] = '19:00';
      task['reminder'] = <String, dynamic>{'mode': 'offset', 'offset': '1h'};
      task['deadlineRevision'] = 1;
      return <Map<String, dynamic>>[...tasks, task];
    });
    // 信号是同步发、排程是异步 → 让微任务排空。
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);

    expect(bridge.scheduled, hasLength(1), reason: '§2.4 提醒重排钩子：写成功后重排');
    expect(
      bridge.scheduled.single.atMs,
      DateTime.utc(2030, 6, 25, 10, 0).millisecondsSinceEpoch,
      reason: '基础点 = UTC+8 墙钟 18:00 = 截止前 1 小时',
    );

    // ── 改 off → 撤桥 ────────────────────────────────────────────────────
    await todoStore.mutate((List<Map<String, dynamic>> tasks) {
      final idx = tasks.indexWhere((t) => t['id'] == 'e-1');
      final next = Map<String, dynamic>.of(tasks[idx]);
      next['reminder'] = <String, dynamic>{'mode': 'off', 'sound': 'inherit'};
      final list = List<Map<String, dynamic>>.of(tasks);
      list[idx] = next;
      return list;
    });
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);

    // ⚠️ 撤桥可能因「账写 canceled → 再发信号 → 再 syncAll」幂等重复
    //   （收敛：第二次 syncAll 见 canceled 终局账不再写）→ 断言「至少撤过一次
    //   且不新增排程」。
    expect(bridge.cancelled, isNotEmpty, reason: '显式关闭 → 撤桥（PRO-AC-19/26）');
    expect(bridge.scheduled, hasLength(1), reason: '不新增排程');
  });

  test('完成 → 撤销完成：桥先撤，随后按同一计划重排（D2 提醒恢复）', () async {
    final fixed = DateTime.utc(2030, 6, 19, 4, 0);
    final originalNow = coreNow;
    coreNow = () => DateTime.utc(2030, 6, 19, 4, 0);
    addTearDown(() => coreNow = originalNow);

    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final bridge = FakeTodoAlarmGateway();
    final deps = TodoAlarmDeps(
      session: session,
      zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: bridge,
      publisher: FakeTodoReminderPublisher(),
      now: () => fixed,
    );
    final handle = await installReminderEngine(session: session, deps: deps);
    addTearDown(handle.dispose);

    final commands = TodoCommands(todoStore);
    final created = await commands.add(
      title: '撤销恢复',
      dueISO: '2030-06-25',
      dueTime: '19:00',
      reminder: <String, dynamic>{'mode': 'offset', 'offset': '1h'},
    );
    expect(created.ok, isTrue);
    final taskId =
        ((created.data! as Map<String, dynamic>)['task']!
            as Map<String, dynamic>)['id']!
        as String;
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);
    expect(bridge.scheduled, hasLength(1), reason: '新建即排程');
    final target = DateTime.utc(2030, 6, 25, 10, 0).millisecondsSinceEpoch;
    expect(bridge.scheduled.single.atMs, target);

    // ── 完成 → 撤桥 + 账 canceled ────────────────────────────────────────
    expect((await commands.complete(taskId)).ok, isTrue);
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);
    expect(bridge.cancelled, isNotEmpty, reason: '完成即撤提醒（PRO-AC-25/41）');
    expect(bridge.scheduled, hasLength(1), reason: '完成不新增排程');

    // ── 15 秒窗口内撤销完成 → 提醒资格重开 ──────────────────────────────
    expect((await commands.uncomplete(taskId)).ok, isTrue);
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);
    expect(
      bridge.scheduled,
      hasLength(2),
      reason: '撤销完成后按当前计划重排（D2：核对提醒恢复）',
    );
    expect(bridge.scheduled.last.atMs, target, reason: '同一截止版本同目标');
    expect(
      bridge.scheduled.last.payload.generation,
      2,
      reason: '取消账按新计划重排 → 技术代递增（不复活旧账）',
    );

    final read = await todoStore.loadState();
    final task = read.tasks.firstWhere((t) => t['id'] == taskId);
    expect(task['done'], isFalse);
    expect(task['ledger']['state'], 'scheduled', reason: '账随重排回活账');
  });

  test('改提醒到自定义时刻：旧目标被替换、按新目标重排（D2 旧闹钟撤销）', () async {
    final fixed = DateTime.utc(2030, 6, 19, 4, 0);
    final originalNow = coreNow;
    coreNow = () => DateTime.utc(2030, 6, 19, 4, 0);
    addTearDown(() => coreNow = originalNow);

    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final bridge = FakeTodoAlarmGateway();
    final deps = TodoAlarmDeps(
      session: session,
      zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: bridge,
      publisher: FakeTodoReminderPublisher(),
      now: () => fixed,
    );
    final handle = await installReminderEngine(session: session, deps: deps);
    addTearDown(handle.dispose);

    final commands = TodoCommands(todoStore);
    final created = await commands.add(
      title: '改提醒',
      dueISO: '2030-06-25',
      dueTime: '19:00',
      reminder: <String, dynamic>{'mode': 'offset', 'offset': '1h'},
    );
    expect(created.ok, isTrue);
    final taskId =
        ((created.data! as Map<String, dynamic>)['task']!
            as Map<String, dynamic>)['id']!
        as String;
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);
    expect(
      bridge.scheduled.single.atMs,
      DateTime.utc(2030, 6, 25, 10, 0).millisecondsSinceEpoch,
    );

    // ── 提醒改成自定义 06-24 09:00（早于原来的 06-25 18:00 基础点）──────
    final edited = await commands.setReminder(taskId, <String, dynamic>{
      'mode': 'custom',
      'sound': 'inherit',
      'customAt': <String, dynamic>{'dateKey': '2030-06-24', 'time': '09:00'},
    });
    expect(edited.ok, isTrue);
    await session.service.todoStore.queue.drain();
    await Future<void>.delayed(Duration.zero);

    final newTarget = DateTime.utc(2030, 6, 24, 1, 0).millisecondsSinceEpoch;
    expect(bridge.scheduled, hasLength(2), reason: '同一条重排一次（同 id 覆盖旧闹钟）');
    expect(bridge.scheduled.last.atMs, newTarget, reason: '新目标 = 06-24 09:00');
    expect(bridge.scheduled.last.payload.generation, 2);
    final read = await todoStore.loadState();
    final task = read.tasks.firstWhere((t) => t['id'] == taskId);
    expect(task['ledger']['plannedAtEpoch'], newTarget, reason: '账里旧目标被替换');
  });

  test('非 todo 域信号 → 不触发重排（分域刷新，D-B7-02 消费面）', () async {
    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final bridge = FakeTodoAlarmGateway();
    final deps = TodoAlarmDeps(
      session: session,
      zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: bridge,
      publisher: FakeTodoReminderPublisher(),
    );
    final handle = await installReminderEngine(session: session, deps: deps);
    addTearDown(handle.dispose);

    session.service.changeSignal.emit(StorageChangeScope.notes);
    await Future<void>.delayed(Duration.zero);
    expect(bridge.scheduled, isEmpty);
    expect(bridge.cancelled, isEmpty);
  });

  // ── 批 9 S5b（D-B9-01）：前台收敛轮询的生命周期 ─────────────────────────────
  //  划掉回调链（插件 deleteIntent）摘除后，台账摘账由「resume 即刻对账 +
  //  resumed 期间周期轮询」收敛；轮询必须随 paused/dispose 停（不留常驻 watcher）。
  group('S5b · 前台收敛轮询生命周期（D-B9-01）', () {
    setUp(resetSharedTodoNotifyMaintenanceForTest);

    TodoAlarmDeps buildDeps(
      StorageSession session,
      FakeTodoAlarmGateway bridge,
    ) {
      return TodoAlarmDeps(
        session: session,
        zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
        settings: () => const ReminderGlobalSettings(dndEnabled: false),
        bridge: bridge,
        publisher: FakeTodoReminderPublisher(),
      );
    }

    testWidgets('resumed → 轮询在跑；paused → 轮询停；dispose → 停且不再起', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final raw = FakeRawStore();
      final todoStore = TodoStore(rawStore: raw);
      final session = StorageSession(
        StorageService(rawStore: raw, todoStore: todoStore),
      );
      final handle = await installReminderEngine(
        session: session,
        deps: buildDeps(session, FakeTodoAlarmGateway()),
      );
      expect(handle.shadePollActive, isFalse, reason: '未回前台不轮询');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(handle.shadePollActive, isTrue, reason: '回前台即刻开始收敛轮询');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(handle.shadePollActive, isFalse, reason: '退后台停轮询（无常驻 watcher）');

      handle.dispose();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(handle.shadePollActive, isFalse, reason: 'disposed 后不复活');
    });

    testWidgets('轮询按间隔驱动可见面对账（15s 一拍；从 mock 台账摘除不在栏子项）', (tester) async {
      // 台账预置一条子项（mock 轻偏好）；shade 快照回空 → 第一拍即摘账。
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.todoNotifyChildren: jsonEncode(<Object?>[
          <String, Object?>{
            'todoId': 'a',
            'notificationId': todoNotificationIdFor('a'),
            'title': 'A',
            'atMs': DateTime.now().millisecondsSinceEpoch - 60000,
          },
        ]),
      });
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getActiveNotifications') return <Object?>[];
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final raw = FakeRawStore();
      final todoStore = TodoStore(rawStore: raw);
      final session = StorageSession(
        StorageService(rawStore: raw, todoStore: todoStore),
      );
      final handle = await installReminderEngine(
        session: session,
        deps: buildDeps(session, FakeTodoAlarmGateway()),
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      // resume 即刻对账 + 第一拍（15s）。
      await tester.pump();
      await tester.pump(kShadeConvergePollInterval);
      await tester.pumpAndSettle();

      final registry = TodoNotifyChildRegistry(
        SharedSettingsPrefs(await SharedPreferences.getInstance()),
      );
      expect(
        await registry.read(),
        isEmpty,
        reason: '轮询一拍：台账里不在栏的子项被摘除（D-B9-01 收敛通道）',
      );

      handle.dispose();
    });
  });
}
