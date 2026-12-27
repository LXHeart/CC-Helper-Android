// ============================================================================
// test/notify/todo_reminder_publisher_test.dart —— todo 通知面**分组三渠道**
// （批 9 S5 · §4.1 / §4.2）
// ----------------------------------------------------------------------------
// 依据：工程设计 §7 S5 验证门（PRO-AC-24/61/62 组件层）+ AD-018（全局默认+
//       单条覆盖、未指定默认静默）+ AD-025（分条通知系统分组、通知直接完成）
//       + §4.2（payload 直完身份；动作不随点即撤）。
//
// 【分层纪律】（§8.1）
//   · 渠道路由 / 台账 / 摘要重建的**逻辑面**在组件层（mock 平台通道）；
//   · 声音的实际可听性、摘要折叠行为等**设备观察面**归模拟器走查与真机矩阵
//     （§8.2），本文件不冒称。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/notify_copy.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart'
    show scheduleAlarmIdOf;
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show todoGroupSummaryNotificationId, todoNotificationIdFor;
import 'package:cc_helper_app/notify/todo_complete_action.dart'
    show TodoReminderPayload;
import 'package:cc_helper_app/notify/todo_reminder_publisher.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart' show seedTask, taskOf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final invoked = <({String method, Object? args})>[];
  Object? Function(String method, Object? args)? responder;

  /// 系统栏活跃通知 id（shade 核账用例注入；缺省空 = 栏上没有本应用通知）。
  var activeShadeIds = <int>[];

  setUp(() {
    invoked.clear();
    responder = null;
    activeShadeIds = <int>[];
    // ⚠️ 插件的平台实现是**可替换静态**（测试环境没跑插件注册器 → 未初始化），
    //   手动注册后挂本文件的 mock handler。
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          invoked.add((method: call.method, args: call.arguments));
          // responder 优先（失败注入位）；缺省一律成功。
          if (responder != null) {
            return responder!.call(call.method, call.arguments);
          }
          if (call.method == 'getActiveNotifications') {
            // ⚠️ S5b（D-B9-01）：shade 核账的活跃 id 注入位。
            return <Object?>[
              for (final id in activeShadeIds) <String, Object?>{'id': id},
            ];
          }
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// 取第 n 次 show 的 android 详情（platformSpecifics map）。
  Map<Object?, Object?> showDetails(int showIndex) {
    final shows = invoked
        .where((({String method, Object? args}) i) => i.method == 'show')
        .toList();
    final args = shows[showIndex].args! as Map<Object?, Object?>;
    return args['platformSpecifics']! as Map<Object?, Object?>;
  }

  List<Map<Object?, Object?>> shows() {
    return invoked
        .where((({String method, Object? args}) i) => i.method == 'show')
        .map(
          (({String method, Object? args}) i) =>
              i.args! as Map<Object?, Object?>,
        )
        .toList();
  }

  group('渠道路由（单条显式；不再有全局默认）', () {
    test('silent / sound 各走各的渠道', () {
      expect(todoChannelIdFor(sound: 'silent'), kTodoSilentChannelId);
      expect(todoChannelIdFor(sound: 'sound'), kTodoSoundChannelId);
    });
    test('闭集外脏值回落静默（不猜）', () {
      expect(todoChannelIdFor(sound: 'loud'), kTodoSilentChannelId);
    });
  });

  group('publish · 子通知（mock 平台通道）', () {
    test('silent 显式 → 静默渠道、无声、入组、带「完成」动作、payload 往返', () async {
      final publisher = GroupedTodoReminderPublisher(
        prefs: MemorySettingsPrefs(),
      );
      final ok = await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 't-1',
          deadlineRevision: 2,
          generation: 3,
          title: '买菜',
          body: '截止 2030-06-20',
          sound: 'silent',
        ),
      );
      expect(ok, isTrue);
      expect(shows(), hasLength(2), reason: '子通知 + 组摘要');
      final details = showDetails(0);
      expect(details['channelId'], kTodoSilentChannelId);
      expect(details['playSound'], isFalse);
      expect(details['enableVibration'], isFalse);
      expect(details['importance'], Importance.low.value);
      expect(details['groupKey'], kTodoNotifyGroupKey);
      // 发声资格全部来自子通知自身渠道（PRO-AC-61 组件面）。
      expect(details['groupAlertBehavior'], GroupAlertBehavior.children.index);
      expect(details['setAsGroupSummary'], isFalse);
      // ⚠️ **批 9 S5b（D-B9-01 根因处置）**：子通知**不挂 deleteIntent**
      //   （dismissIsolate 保持 null）。插件 23.0.3 划掉回调链两模式都不可靠：
      //   background = 静态引擎守卫滞留事件（S5 设备走查实证：首划不落台账、
      //   后续 `Engine is already initialised`）；main = 静态 liveChannel 被
      //   完成动作启动的后台引擎覆盖后全部落空。摘账改走 shade 对账收敛
      //   （reconcileVisible + 前台生命周期轮询，见本文件对账组）。
      expect(details['dismissIsolate'], isNull);
      // 「完成」动作：不打开应用、**不随点即撤**（PRO-AC-51/52 组件面）。
      final actions = details['actions']! as List<Object?>;
      expect(actions, hasLength(1));
      final action = actions.first! as Map<Object?, Object?>;
      expect(action['id'], NotifyCopy.todoCompleteActionId);
      expect(action['title'], NotifyCopy.todoCompleteActionLabel);
      expect(shows().first['id'], todoNotificationIdFor('t-1'));
      // payload 身份往返（§3.6：action 与通知共用载荷）。
      final payload = shows().first['payload'] as String;
      final decoded = TodoReminderPayload.tryParse(payload);
      expect(decoded?.todoId, 't-1');
      expect(decoded?.deadlineRevision, 2);
      expect(decoded?.generation, 3);
    });

    test('sound 显式 → 有声渠道（playSound；Importance.default）', () async {
      final publisher = GroupedTodoReminderPublisher(
        prefs: MemorySettingsPrefs(),
      );
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 't-2',
          deadlineRevision: 1,
          generation: 1,
          title: '交作业',
          sound: 'sound',
        ),
      );
      final details = showDetails(0);
      expect(details['channelId'], kTodoSoundChannelId);
      expect(details['playSound'], isTrue);
      expect(details['importance'], Importance.defaultImportance.value);
    });

    test('发布失败 → 台账回滚、摘要不计未发出的子项（诚实计数）', () async {
      responder = (method, args) {
        if (method == 'show') {
          throw PlatformException(code: 'show_failed');
        }
        return true;
      };
      final prefs = MemorySettingsPrefs();
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      final ok = await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 't-4',
          deadlineRevision: 1,
          generation: 1,
          title: '会失败',
        ),
      );
      expect(ok, isFalse);
      final registry = TodoNotifyChildRegistry(prefs);
      expect(await registry.read(), isEmpty, reason: '台账回滚生效');
    });
  });

  group('组摘要（PRO-AC-62 组件面：摘要永远静默、按有效子项计数）', () {
    test('摘要走专用静默渠道 + setAsGroupSummary；计数 = 台账子项数', () async {
      final publisher = GroupedTodoReminderPublisher(
        prefs: MemorySettingsPrefs(),
      );
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'a',
          deadlineRevision: 1,
          generation: 1,
          title: 'A',
        ),
      );
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'b',
          deadlineRevision: 1,
          generation: 1,
          title: 'B',
        ),
      );
      final summaryShows = shows()
          .where(
            (Map<Object?, Object?> e) =>
                e['id'] == todoGroupSummaryNotificationId(),
          )
          .toList();
      expect(summaryShows, hasLength(2), reason: '每次发布后重绘摘要');
      final details =
          summaryShows.last['platformSpecifics']! as Map<Object?, Object?>;
      expect(details['channelId'], kTodoSummaryChannelId);
      expect(details['setAsGroupSummary'], isTrue);
      expect(details['playSound'], isFalse);
      expect(details['enableVibration'], isFalse);
      expect(details['groupKey'], kTodoNotifyGroupKey);
      // 摘要**不挂** deleteIntent：摘要被划无回调（子通知各凭自身 deleteIntent
      // 摘账；handleDismissed 对摘要 id 的短路分支是纵深防御）。
      expect(details['dismissIsolate'], isNull);
      expect(summaryShows.last['body'], NotifyCopy.todoGroupSummaryBody(2));
    });

    test('摘要渠道与子项渠道不同名（摘要不额外响铃的渠道前提）', () {
      expect(kTodoSummaryChannelId, isNot(kTodoSilentChannelId));
      expect(kTodoSummaryChannelId, isNot(kTodoSoundChannelId));
    });
  });

  group('retireChild / handleDismissed / reconcileVisible', () {
    late MemorySettingsPrefs prefs;
    setUp(() {
      prefs = MemorySettingsPrefs();
    });

    test('retireChild：撤子通知 + 台账移除 + 摘要重绘（计数-1）', () async {
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'a',
          deadlineRevision: 1,
          generation: 1,
          title: 'A',
        ),
      );
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'b',
          deadlineRevision: 1,
          generation: 1,
          title: 'B',
        ),
      );
      final before = invoked.length;
      await publisher.retireChild('a');
      final cancels = invoked
          .where((({String method, Object? args}) i) => i.method == 'cancel')
          .map(
            (({String method, Object? args}) i) =>
                i.args! as Map<Object?, Object?>,
          )
          .toList();
      expect(
        cancels.any(
          (Map<Object?, Object?> e) => e['id'] == todoNotificationIdFor('a'),
        ),
        isTrue,
      );
      final summaryShows = shows()
          .where(
            (Map<Object?, Object?> e) =>
                e['id'] == todoGroupSummaryNotificationId(),
          )
          .toList();
      expect(summaryShows.last['body'], NotifyCopy.todoGroupSummaryBody(1));
      // 台账同步收敛（独立实例读同一 prefs）。
      final registry = TodoNotifyChildRegistry(prefs);
      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>['b']);
      expect(before, lessThan(invoked.length));
    });

    test('末条移除 → 撤销空摘要（§4.1）', () async {
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'a',
          deadlineRevision: 1,
          generation: 1,
          title: 'A',
        ),
      );
      await publisher.retireChild('a');
      final cancels = invoked
          .where((({String method, Object? args}) i) => i.method == 'cancel')
          .map(
            (({String method, Object? args}) i) =>
                i.args! as Map<Object?, Object?>,
          )
          .toList();
      expect(
        cancels.any(
          (Map<Object?, Object?> e) =>
              e['id'] == todoGroupSummaryNotificationId(),
        ),
        isTrue,
        reason: '空台账 → 撤摘要',
      );
    });

    test('handleDismissed：划掉子通知 → 台账移除 + 摘要重绘；**不动任务**（PRO-AC-60）', () async {
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'a',
          deadlineRevision: 1,
          generation: 1,
          title: 'A',
        ),
      );
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'b',
          deadlineRevision: 1,
          generation: 1,
          title: 'B',
        ),
      );
      final store = FakeRawStore();
      final todoStore = TodoStore(rawStore: store);
      await seedTask(
        todoStore,
        id: 'a',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      await seedTask(
        todoStore,
        id: 'b',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      await publisher.handleDismissed(todoNotificationIdFor('a'));
      // 任务保持未完成（划掉 = 仅移除显示）。
      expect((await taskOf(todoStore, 'a'))?['done'], isNot(true));
      final registry = TodoNotifyChildRegistry(prefs);
      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>['b']);
    });

    test('handleDismissed：摘要自身被划 → 子项台账不动', () async {
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.publish(
        const TodoReminderPublishRequest(
          todoId: 'a',
          deadlineRevision: 1,
          generation: 1,
          title: 'A',
        ),
      );
      await publisher.handleDismissed(todoGroupSummaryNotificationId());
      final registry = TodoNotifyChildRegistry(prefs);
      expect(await registry.read(), hasLength(1));
    });

    test('reconcileVisible：已完成/已删除的子项撤通知；其余保留（应用内完成路径）', () async {
      final store = FakeRawStore();
      final todoStore = TodoStore(rawStore: store);
      await seedTask(
        todoStore,
        id: 'a',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      await seedTask(
        todoStore,
        id: 'b',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      // a 完成；b 活着；c 删除后残留台账。
      final result = await todoStore.mutate((List<TodoTask> tasks) {
        final idx = tasks.indexWhere((TodoTask t) => t['id'] == 'a');
        tasks[idx]['done'] = true;
        return tasks;
      });
      expect(result['ok'], true);
      final registry = TodoNotifyChildRegistry(prefs);
      await registry.upsert(
        const TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
        ),
      );
      await registry.upsert(
        const TodoNotifyChildEntry(
          todoId: 'b',
          notificationId: 222,
          title: 'B',
        ),
      );
      await registry.upsert(
        const TodoNotifyChildEntry(
          todoId: 'gone',
          notificationId: 333,
          title: 'G',
        ),
      );

      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.reconcileVisible(todoStore);

      final cancels = invoked
          .where((({String method, Object? args}) i) => i.method == 'cancel')
          .map(
            (({String method, Object? args}) i) =>
                i.args! as Map<Object?, Object?>,
          )
          .map((Map<Object?, Object?> e) => e['id'])
          .toSet();
      expect(cancels, contains(111));
      expect(cancels, contains(333));
      expect(cancels, isNot(contains(222)));
      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>['b']);
      final summaryShows = shows()
          .where(
            (Map<Object?, Object?> e) =>
                e['id'] == todoGroupSummaryNotificationId(),
          )
          .toList();
      expect(summaryShows.last['body'], NotifyCopy.todoGroupSummaryBody(1));
    });

    test('改期撤掉原截止时间的通知和空摘要，新版本通知仍保留', () async {
      final store = TodoStore(rawStore: FakeRawStore());
      await seedTask(store, id: 'a', dueTime: '13:55');
      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      final registry = TodoNotifyChildRegistry(prefs);
      final childId = todoNotificationIdFor('a');
      activeShadeIds = [childId];
      Future<void> publish(int revision) async {
        final ok = await publisher.publish(
          TodoReminderPublishRequest(
            todoId: 'a',
            deadlineRevision: revision,
            generation: 1,
            title: '取件',
          ),
        );
        expect(ok, isTrue);
      }

      await publish(1);
      final result = await store.mutate((tasks) {
        tasks.single['dueTime'] = '14:01';
        tasks.single['deadlineRevision'] = 2;
        return tasks;
      });
      expect(result['ok'], isTrue);
      invoked.clear();
      await publisher.reconcileVisible(store);
      expect(await registry.read(), isEmpty);
      expect(
        invoked
            .where((i) => i.method == 'cancel')
            .map((i) => (i.args as Map)['id']),
        unorderedEquals([childId, todoGroupSummaryNotificationId()]),
      );

      await publish(2);
      invoked.clear();
      await publisher.reconcileVisible(store);
      expect(await registry.read(), hasLength(1));
      expect(invoked.where((i) => i.method == 'cancel'), isEmpty);
    });

    test('核对旧提醒时同一通知 ID 已重发，保留新版和日程通知', () async {
      final store = TodoStore(rawStore: FakeRawStore());
      await seedTask(store, id: 'a', deadlineRevision: 2);
      final registry = TodoNotifyChildRegistry(prefs);
      TodoNotifyChildEntry entry(int revision) => TodoNotifyChildEntry(
        todoId: 'a',
        notificationId: 111,
        deadlineRevision: revision,
        title: '取件',
        atMs: 1000,
      );
      await registry.upsert(entry(1));
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: scheduleAlarmIdOf('s'),
          notificationId: 222,
          title: '日程',
        ),
      );
      responder = (method, args) async {
        if (method == 'getActiveNotifications') {
          await registry.upsert(entry(2));
          return [
            {'id': 111},
            {'id': 222},
          ];
        }
        return true;
      };
      await GroupedTodoReminderPublisher(prefs: prefs).reconcileVisible(store);
      final entries = await registry.read();
      expect(entries, hasLength(2));
      expect(entries.singleWhere((e) => e.todoId == 'a').deadlineRevision, 2);
      expect(invoked.where((i) => i.method == 'cancel'), isEmpty);
    });

    test('待办读取失败时保留已展示的提醒', () async {
      final raw = FakeRawStore();
      final store = TodoStore(rawStore: raw);
      await seedTask(store, id: 'a');
      final registry = TodoNotifyChildRegistry(prefs);
      await registry.upsert(
        const TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
        ),
      );
      activeShadeIds = [111];
      raw.failReadKeys.add(TodoStore.todoKey);
      await GroupedTodoReminderPublisher(prefs: prefs).reconcileVisible(store);
      expect(await registry.read(), hasLength(1));
      expect(invoked.where((i) => i.method == 'cancel'), isEmpty);
    });

    test('台账坏 JSON → 空台账降级（不抛；摘要尽力而为）', () async {
      final badPrefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoNotifyChildren: 'not-json',
      });
      final registry = TodoNotifyChildRegistry(badPrefs);
      expect(await registry.read(), isEmpty);
    });

    test('台账编解码往返（形状钉住；atMs = shade 核账宽限期依据）', () {
      const entry = TodoNotifyChildEntry(
        todoId: 't',
        notificationId: 42,
        title: 'T',
        atMs: 1795731600000,
      );
      final decoded = TodoNotifyChildEntry.tryDecode(
        jsonDecode(jsonEncode(entry.encode())),
      );
      expect(decoded?.todoId, 't');
      expect(decoded?.notificationId, 42);
      expect(decoded?.atMs, 1795731600000);
      // 旧版本条目（无 atMs）→ 0 = 无宽限（不挡 shade 核账）。
      final legacy = TodoNotifyChildEntry.tryDecode(<String, Object?>{
        'todoId': 't2',
        'notificationId': 7,
        'title': '',
      });
      expect(legacy?.atMs, 0);
      expect(
        TodoNotifyChildEntry.tryDecode(<String, Object?>{'todoId': 'x'}),
        isNull,
      );
    });
  });

  group('reconcileVisible · shade 核账（S5b · D-B9-01 收敛通道）', () {
    late MemorySettingsPrefs prefs;

    setUp(() {
      prefs = MemorySettingsPrefs();
    });

    Future<TodoStore> seedTwoLiveTasks() async {
      final store = FakeRawStore();
      final todoStore = TodoStore(rawStore: store);
      await seedTask(
        todoStore,
        id: 'a',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      await seedTask(
        todoStore,
        id: 'b',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      return todoStore;
    }

    test('宽限期外不在栏 → 摘账 + 摘要重绘（划掉的收敛路径）', () async {
      final todoStore = await seedTwoLiveTasks();
      final staleAt = coreNow().millisecondsSinceEpoch - 60000;
      final registry = TodoNotifyChildRegistry(prefs);
      // 两条都带**过期**登记时刻（宽限期外），栏上只有 b。
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
          atMs: staleAt,
        ),
      );
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'b',
          notificationId: 222,
          title: 'B',
          atMs: staleAt,
        ),
      );
      activeShadeIds = <int>[222];

      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.reconcileVisible(todoStore);

      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>[
        'b',
      ], reason: 'a 已不在栏（被划掉）→ 台账摘除；b 在栏 → 保留');
      final cancels = invoked
          .where((({String method, Object? args}) i) => i.method == 'cancel')
          .map(
            (({String method, Object? args}) i) =>
                i.args! as Map<Object?, Object?>,
          )
          .map((Map<Object?, Object?> e) => e['id'])
          .toSet();
      expect(cancels, isNot(contains(111)), reason: '通知本就不在，不再发撤');
      final summaryShows = shows()
          .where(
            (Map<Object?, Object?> e) =>
                e['id'] == todoGroupSummaryNotificationId(),
          )
          .toList();
      expect(summaryShows.last['body'], NotifyCopy.todoGroupSummaryBody(1));
    });

    test('宽限期内不在栏 → 不摘（publish 与系统栏快照的并发窗口保护）', () async {
      final todoStore = await seedTwoLiveTasks();
      final freshAt = coreNow().millisecondsSinceEpoch - 500;
      final registry = TodoNotifyChildRegistry(prefs);
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
          atMs: freshAt,
        ),
      );
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'b',
          notificationId: 222,
          title: 'B',
          atMs: freshAt,
        ),
      );
      activeShadeIds = <int>[]; // 栏上此刻还没有（刚登记，宽限内）。

      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.reconcileVisible(todoStore);

      final entries = await registry.read();
      expect(entries, hasLength(2), reason: '宽限期内的子项不被误摘');
    });

    test('活跃通知读不出来 → 跳过 shade 核账（库态核账照常；不误撤）', () async {
      final todoStore = await seedTwoLiveTasks();
      final staleAt = coreNow().millisecondsSinceEpoch - 60000;
      final registry = TodoNotifyChildRegistry(prefs);
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
          atMs: staleAt,
        ),
      );
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'b',
          notificationId: 222,
          title: 'B',
          atMs: staleAt,
        ),
      );
      responder = (method, args) {
        if (method == 'getActiveNotifications') {
          throw PlatformException(code: 'shapshot_failed');
        }
        return true;
      };

      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      await publisher.reconcileVisible(todoStore);

      final entries = await registry.read();
      expect(entries, hasLength(2), reason: '读不到活跃集 → 不做 shade 摘账');
    });

    test('无变化 → 不重发摘要（前台轮询不反复置顶刷新系统栏）', () async {
      final todoStore = await seedTwoLiveTasks();
      final staleAt = coreNow().millisecondsSinceEpoch - 60000;
      final registry = TodoNotifyChildRegistry(prefs);
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'a',
          notificationId: 111,
          title: 'A',
          atMs: staleAt,
        ),
      );
      await registry.upsert(
        TodoNotifyChildEntry(
          todoId: 'b',
          notificationId: 222,
          title: 'B',
          atMs: staleAt,
        ),
      );
      activeShadeIds = <int>[111, 222];

      final publisher = GroupedTodoReminderPublisher(prefs: prefs);
      // 第一次对账：确保就绪（initialize / 建渠道）+ 无变化。
      await publisher.reconcileVisible(todoStore);
      int writeCalls() => invoked
          .where(
            (({String method, Object? args}) i) =>
                i.method == 'show' || i.method == 'cancel',
          )
          .length;
      final before = writeCalls();
      // 第二次对账（轮询语义）：无变化 → 零写调用（shade 快照读不算 churn）。
      await publisher.reconcileVisible(todoStore);

      expect(writeCalls(), before, reason: '台账与栏一致 → 不重发摘要、不撤通知');
    });

    test('S5b 设备复验修正：headless isolate 写入的台账对主 isolate 可见'
        '(shared_preferences 缓存 isolate 级 → 读前 reload)', () async {
      // ⚠️ 背景（D-B9-01 设备实证）：闹钟发布跑在 headless isolate（独立
      //   shared_preferences 缓存，落盘后进程退出）；常驻主 isolate 的缓存
      //   不会因此更新 → 划掉对账读到陈旧空账 → 不摘除。修正 = 读前 reload。
      const key = 'cc_helper.todo_notify_children';
      final entryA = <String, Object?>{
        'todoId': 'a',
        'notificationId': 111,
        'title': 'A',
        'atMs': 0,
      };
      SharedPreferences.setMockInitialValues(<String, Object>{
        key: jsonEncode(<Object?>[entryA]),
      });
      final shared = SharedSettingsPrefs(await SharedPreferences.getInstance());
      final registry = TodoNotifyChildRegistry(shared);
      expect(await registry.read(), hasLength(1), reason: '前置：读到 A');

      // 模拟 headless isolate 的写入直接落「平台侧」（主 isolate 缓存外）。
      final entryB = <String, Object?>{
        'todoId': 'b',
        'notificationId': 222,
        'title': 'B',
        'atMs': coreNow().millisecondsSinceEpoch,
      };
      SharedPreferences.setMockInitialValues(<String, Object>{
        key: jsonEncode(<Object?>[entryA, entryB]),
      });
      // 未 reload 的缓存 getString 仍返回旧值 → 这里读到 1 条即陈旧缓存证据。
      expect(
        shared.getString(key),
        jsonEncode(<Object?>[entryA]),
        reason: '平台侧更新不会自动进入本 isolate 缓存（缺陷复现前提）',
      );

      // 修正后：read() 内部先 reload → 看到 headless 写入的 B。
      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>[
        'a',
        'b',
      ], reason: '读前 reload → 跨 isolate 写入可见（对账不再摘空跑）');
    });

    test('S5b 修正补充：MemorySettingsPrefs（测试替身）无 reload 语义 → 读路径直读', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        'cc_helper.todo_notify_children': jsonEncode(<Object?>[
          <String, Object?>{
            'todoId': 'a',
            'notificationId': 111,
            'title': 'A',
            'atMs': 0,
          },
        ]),
      });
      final registry = TodoNotifyChildRegistry(prefs);
      expect(
        await registry.read(),
        hasLength(1),
        reason: '非 SharedSettingsPrefs 跳过 reload，行为不变',
      );
    });
  });
}
