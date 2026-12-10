// ============================================================================
// test/settings/todo_switch_alarm_convergence_test.dart —— 批 10 S10-6 · AD-030
// 总开关切换 → 既有待办 alarm **收敛**（关=全撤 / 开=按规则重建）
// ----------------------------------------------------------------------------
// 依据：AD-030「关闭时待办提醒不投递」（主理人批 10 补充裁定：门 / 补投 /
//       **alarm 三处一致**）+ PRO-AC-22（重排不加额度）+ §2.4（重排失败不反推）。
//
// 【为什么需要】
//   只在发布门判开关 → 关掉之后 alarm 仍会到点触发（被门丢弃 = 空跑），
//   重新开启后又要等下一次业务写才恢复（滞后）。所以切换开关时同步收敛：
//   · 关 → 逐条 `bridge.cancel`（撤排程；账不动）；
//   · 开 → `syncTask(forceRearmBridge: true)` 逐条重建（同 id 幂等覆盖）。
//
// 【覆盖】
//   · 关 → 偏好落盘 + 每条待办都收到一次 cancel（逐条，不误伤别的 id）；
//   · 开 → 每条按计划重建一次（目标 = 计划点；同 id 幂等覆盖）；
//   · 待办数据与单条提醒配置不被改写（总开关只在门/补投/alarm 三面生效）；
//   · 收敛失败不反推设置保存（actionError 为空）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart'
    show reminderTaskSpecOf;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/reminder_engine_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// UTC+8 固定偏移（无 DST；计划点可预期）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 无免打扰（否则计划点会顺延，断言变脆）。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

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

/// 播种一条带默认提醒的待办（截止在较远的未来 → 计划点必然未来）。
Future<void> _seedTodo(TodoStore store, String id) async {
  final result = await store.mutate((List<Map<String, dynamic>> tasks) {
    final task = todoMakeTaskV2(<String, dynamic>{
      'id': id,
      'title': '买菜',
      'source': todoSourceManual,
      'createdAt': 0,
      'dueISO': '2099-06-20',
      'now': DateTime.now(),
    });
    task['dueTime'] = '15:00';
    task['reminder'] = <String, dynamic>{'mode': 'default', 'sound': 'inherit'};
    task['deadlineRevision'] = 1;
    return <Map<String, dynamic>>[...tasks, task];
  });
  if (result['ok'] != true) {
    throw StateError('seed failed: ${result['reason']}');
  }
}

/// 组一套容器（注入 fake 桥 + fake 发布口；时钟固定在计划点之前）。
ProviderContainer _container(
  StorageSession session,
  SettingsPrefs prefs,
  FakeTodoAlarmGateway bridge,
  FakeTodoReminderPublisher publisher,
) {
  final deps = TodoAlarmDeps(
    session: session,
    zone: zone,
    settings: () => noDnd,
    bridge: bridge,
    publisher: publisher,
    // 2099-06-19 12:00（UTC+8）→ 截止 2099-06-20 15:00 / 计划点仍未来。
    now: () => DateTime.utc(2099, 6, 19, 4),
  );
  return ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
      todoAlarmConvergenceDepsProvider.overrideWith((Ref ref) async => deps),
    ],
  );
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('关 → 偏好落盘 + 每条待办 alarm 被撤（逐条，不误伤）', () async {
    final prefs = MemorySettingsPrefs();
    final session = await _buildSession(FakeRawStore());
    await _seedTodo(session.service.todoStore, 't-a');
    await _seedTodo(session.service.todoStore, 't-b');
    final bridge = FakeTodoAlarmGateway();
    final container = _container(
      session,
      prefs,
      bridge,
      FakeTodoReminderPublisher(),
    );
    addTearDown(container.dispose);
    await container.read(settingsProvider.future);

    await container
        .read(settingsProvider.notifier)
        .setTodoReminderEnabled(false);

    expect(prefs.getBool(SettingsPrefKeys.todoReminderEnabled), isFalse);
    expect(
      container.read(settingsProvider).value!.todoReminderEnabled,
      isFalse,
    );
    expect(bridge.cancelled, hasLength(2), reason: '两条待办各撤一次');
    expect(bridge.cancelled.toSet(), <int>{
      todoAlarmRequestCode('t-a'),
      todoAlarmRequestCode('t-b'),
    }, reason: '撤的正是这两条的 requestCode（幂等 id 口径）');
    expect(bridge.scheduled, isEmpty, reason: '关闭态不排新 alarm');
  });

  test('开 → 每条按计划重建一次（同 id 幂等覆盖，目标=计划点）', () async {
    final prefs = MemorySettingsPrefs(<String, Object>{
      SettingsPrefKeys.todoReminderEnabled: false,
    });
    final session = await _buildSession(FakeRawStore());
    await _seedTodo(session.service.todoStore, 't-c');
    final bridge = FakeTodoAlarmGateway();
    final container = _container(
      session,
      prefs,
      bridge,
      FakeTodoReminderPublisher(),
    );
    addTearDown(container.dispose);
    await container.read(settingsProvider.future);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(settingsProvider).value!.todoReminderEnabled,
      isFalse,
    );

    await container
        .read(settingsProvider.notifier)
        .setTodoReminderEnabled(true);

    expect(prefs.getBool(SettingsPrefKeys.todoReminderEnabled), isTrue);
    expect(bridge.scheduled, hasLength(1), reason: '一条待办重排一次');
    // 目标 = planner 算出的计划点（与生产同源：1d 日历日回退 09:00…此处
    // 由 planner 现算，测试只断言「桥收到的就是计划的计划点」）。
    final task = await taskOf(session.service.todoStore, 't-c');
    final plan = planTodoReminder(
      task: reminderTaskSpecOf(task),
      settings: noDnd,
      zone: zone,
      nowMs: DateTime.utc(2099, 6, 19, 4).millisecondsSinceEpoch,
    );
    expect(plan.state, anyOf('scheduled', 'deferred'), reason: '测试前置：计划点在未来');
    expect(
      bridge.scheduled.single.atMs,
      plan.state == 'deferred' ? plan.deferredToEpoch : plan.basePointEpoch,
    );
    expect(bridge.scheduled.single.payload.todoId, 't-c');
  });

  test('切换不修改待办数据与单条提醒配置（总开关不越权）', () async {
    final prefs = MemorySettingsPrefs();
    final session = await _buildSession(FakeRawStore());
    await _seedTodo(session.service.todoStore, 't-d');
    final bridge = FakeTodoAlarmGateway();
    final container = _container(
      session,
      prefs,
      bridge,
      FakeTodoReminderPublisher(),
    );
    addTearDown(container.dispose);
    await container.read(settingsProvider.future);

    await container
        .read(settingsProvider.notifier)
        .setTodoReminderEnabled(false);
    await container
        .read(settingsProvider.notifier)
        .setTodoReminderEnabled(true);

    final read = await session.service.todoStore.loadState();
    expect(read.tasks, hasLength(1));
    expect(read.tasks.single['id'], 't-d');
    expect(read.tasks.single['reminder'], isNotNull, reason: '单条提醒配置不因总开关被改写');
    expect(
      container.read(settingsProvider).value!.actionError,
      isNull,
      reason: '收敛不反推设置保存',
    );
  });
}
