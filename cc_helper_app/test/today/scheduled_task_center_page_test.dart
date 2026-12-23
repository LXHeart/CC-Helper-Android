// ============================================================================
// test/today/scheduled_task_center_page_test.dart —— 定时任务中心（E2 · 136 表）
// ----------------------------------------------------------------------------
// 依据：docs/development/plans/2026-12-21-obsidian-island-development-manual.md
//       §8（E2）、136 表 E2 的 `tasks` / `task-edit` 两行。
//
// 【覆盖】
//   tasks      已暂停的任务在中心页恢复 → 先问一次补跑；确认后补跑一次并回到
//              生效中。手动执行失败 → 直接展示原因文案（不露内部码）。
//              删除走到强确认后取消 → 任务仍在、盘上不变。
//   task-edit  编辑「到点建日程」：保存前给出落点预览（执行日 / 开始 / 30 分钟），
//              保存后写成版本 2 + 正文；引擎按触发时刻建日程（23:45 → 次日 00:15）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/scheduled_task_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart'
    show FixedOffsetZone, ReminderGlobalSettings, ReminderZone;
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show StorageSession, storageSessionProvider;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/scheduled_task_center_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 创建时刻：2026-12-14 00:00 +08:00。
const int _kCreatedMs = 1797177600000;

/// 扫描时刻：2026-12-14 10:00 +08:00（09:00 已过）。
const int _kScanMs = 1797213600000;

/// 当天 23:50 +08:00（23:45 的执行点已过）。
const int _kLateMs = 1797263400000;

/// 设备固定 +08:00（引擎要 [ReminderZone]，命令层要 [ReminderZoneTaskZone]）。
const ReminderZone _kZone = FixedOffsetZone(offsetMinutes: 8 * 60);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final tokens in [AppTokens.light, AppTokens.dark]) {
    testWidgets('定时任务周期和动作的选中及未选中文字可读 · ${tokens.id}', (tester) async {
      final h = await _harness(tester);
      await _mount(tester, h.container, tokens: tokens);
      await tester.tap(find.byKey(const Key('scheduled-task-add')));
      await tester.pumpAndSettle();
      final choices = find.byType(ChoiceChip);
      expect(choices, findsNWidgets(8));
      for (final element in choices.evaluate()) {
        final chip = element.widget as ChoiceChip;
        final text = tester.widget<RichText>(
          find.descendant(
            of: find.byWidget(chip.label),
            matching: find.byType(RichText),
          ),
        );
        expect(
          text.text.style!.color,
          tokens.color(chip.selected ? 'on-green' : 'text-2'),
        );
      }
    });
  }

  for (final repeat in scheduledTaskRepeats) {
    for (final kind in scheduledTaskActionKinds) {
      testWidgets('新增并执行 $repeat / $kind', (tester) async {
        final h = await _harness(tester);
        await _mount(tester, h.container);
        Future<void> tap(String key) async {
          final target = find.byKey(Key('scheduled-task-$key'));
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> fill(String key, String text) =>
            tester.enterText(find.byKey(Key('scheduled-task-edit-$key')), text);
        await tap('add');
        await fill('title', '收拾厨房');
        await tap('edit-repeat-$repeat');
        await fill('time', '11:00');
        if (repeat == 'none') await fill('date', '2026-12-14');
        if (repeat == 'weekly') await tap('edit-weekday-1');
        if (repeat == 'yearly') await fill('month', '12');
        if (repeat == 'monthly' || repeat == 'yearly') await fill('day', '14');
        await tap('kind-$kind');
        final field = kind.replaceFirst('create_', '');
        await fill('$field-title', '清理台面');
        await fill('$field-body', '擦干水渍');
        await tap('edit-save');
        final task = (await h.tasks()).single;
        expect(task.trigger.repeat, repeat);
        expect(task.actionKind, kind);
        final commands = h.container.read(scheduledTaskCommandsProvider)!;
        final point = h.nowMs + const Duration(hours: 1).inMilliseconds;
        expect(commands.nextRunOf(task).nextRunAt, point);
        h.nowMs = point;
        final report = await h.engine.runDueTasks();
        expect(report.runs.single.verdict, scheduledTaskRunExecuted);
        expect((await h.tasks()).single.lastResult, scheduledTaskResultSuccess);
        final todos = (await h.service.todoStore.loadState()).tasks;
        final events = (await h.service.scheduleStore.loadState()).events;
        expect(todos, hasLength(kind == 'create_todo' ? 1 : 0));
        expect(events, hasLength(kind == 'create_schedule' ? 1 : 0));
        if (todos.isNotEmpty) expect(todos.single['note'], '擦干水渍');
        if (events.isNotEmpty) {
          expect(events.single.startTime, '11:00');
          expect(events.single.endTime, '11:30');
          expect(events.single.note, '擦干水渍');
        }
      });
    }
  }

  testWidgets('tasks：恢复先问补跑、确认后补跑一次；手动执行失败展示原因；删除取消不改', (tester) async {
    final h = await _harness(tester);
    await h.seed(<ScheduledTaskRecord>[
      _pausedTask(),
      _record(
        id: 'st2n0',
        title: '到点建待办',
        actionKind: scheduledTaskActionCreateTodo,
        action: const <String, dynamic>{'title': '买牛奶'},
        createdAt: _kCreatedMs - 86400000,
      ),
    ]);
    await _mount(tester, h.container);

    expect(find.text('提醒我交物业费'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-pause-st1n0')),
      findsNothing,
      reason: '已暂停的任务不给「暂停」',
    );

    // ① 恢复：先问一次要不要补跑。
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-resume-st1n0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('恢复后要补跑错过的那一次吗？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('scheduled-task-catchup-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已恢复「提醒我交物业费」，并补跑了'), findsOneWidget);
    final resumed = await h.taskOf('st1n0');
    expect(resumed.status, scheduledTaskStatusActive);
    expect(resumed.lastResult, scheduledTaskResultSuccess);

    // ② 手动执行失败：写盘坏了 → 直接说原因（不露内部码）。
    h.raw.failWriteKeys.add(StorageKeys.todo);
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-run-st2n0')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('自动建待办失败'), findsWidgets);
    expect(find.textContaining('save_failed'), findsNothing);
    h.raw.failWriteKeys.remove(StorageKeys.todo);

    // ③ 删除：强确认里取消 → 任务与盘上都不变。
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-delete-st2n0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除这条定时任务？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-row-st2n0')),
      findsOneWidget,
    );
    expect((await h.tasks()), hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('task-edit：建日程保存前给落点预览，保存后按触发时刻建（23:45 → 次日 00:15）', (
    tester,
  ) async {
    final h = await _harness(tester);
    await h.seed(<ScheduledTaskRecord>[
      _record(
        id: 'st1n0',
        title: '晚上收拾厨房',
        time: '23:45',
        actionKind: scheduledTaskActionCreateSchedule,
        action: const <String, dynamic>{
          'title': '收拾厨房',
          'startTime': '23:00',
          'endTime': '23:30',
          'location': '厨房',
        },
      ),
    ]);
    await _mount(tester, h.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-st1n0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('编辑定时任务'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey<String>('scheduled-task-edit-schedule-preview'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('23:45 开始 · 30 分钟（次日 00:15 结束）'),
      findsOneWidget,
      reason: '保存前就说清落点与跨午夜',
    );

    await tester.enterText(
      find.byKey(const ValueKey<String>('scheduled-task-edit-schedule-body')),
      '带垃圾下楼',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-save')),
    );
    await tester.pumpAndSettle();

    final saved = await h.taskOf('st1n0');
    expect(saved.action[scheduledTaskActionVersionKey], 2, reason: '写成新语义');
    expect(saved.action['body'], '带垃圾下楼');
    expect(saved.action['title'], '收拾厨房');
    expect(saved.action['location'], '厨房');

    // 到点执行：开始 = 触发时刻、固定 30 分钟、正文进备注、跨午夜次日结束。
    h.nowMs = _kLateMs;
    final report = await h.engine.runDueTasks();
    expect(report.runs.single.verdict, scheduledTaskRunExecuted);
    final event = (await h.service.scheduleStore.loadState()).events.single;
    expect(event.startDate, '2026-12-14');
    expect(event.startTime, '23:45');
    expect(event.endDate, '2026-12-15');
    expect(event.endTime, '00:15');
    expect(event.note, '带垃圾下楼');
    expect(event.location, '厨房');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

// ---------------------------------------------------------------------------
// 夹具
// ---------------------------------------------------------------------------

class _Harness {
  _Harness({
    required this.container,
    required this.service,
    required this.raw,
    required this.engine,
    required this.clock,
  });

  final ProviderContainer container;
  final StorageService service;
  final FakeRawStore raw;
  final ScheduledTaskEngine engine;
  final _Clock clock;

  int get nowMs => clock.ms;
  set nowMs(int value) => clock.ms = value;

  Future<void> seed(List<ScheduledTaskRecord> tasks) async {
    final result = await service.scheduledTaskStore.mutate(
      (List<ScheduledTaskRecord> current) => tasks,
    );
    expect(result['ok'], isTrue, reason: '造数写盘失败：${result['reason']}');
  }

  Future<List<ScheduledTaskRecord>> tasks() async =>
      (await service.scheduledTaskStore.loadState()).tasks;

  Future<ScheduledTaskRecord> taskOf(String id) async =>
      (await tasks()).firstWhere((ScheduledTaskRecord task) => task.id == id);
}

/// 引擎 / 命令层共用的受控时钟（测试里改一个数就能推时间）。
class _Clock {
  _Clock(this.ms);

  int ms;
}

Future<_Harness> _harness(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final clock = _Clock(_kScanMs);
  final raw = FakeRawStore();
  final service = StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw),
  );
  final session = StorageSession(service);
  await session.load();
  final todoCommands = TodoCommands(service.todoStore);
  final engine = ScheduledTaskEngine(
    ScheduledTaskEngineDeps(
      store: service.scheduledTaskStore,
      gateway: FakeNotifyGateway(),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      zone: _kZone,
      nowMs: () => clock.ms,
      todoCommands: todoCommands,
      scheduleCommands: ScheduleCommands(
        service.scheduleStore,
        todoCommands: todoCommands,
      ),
    ),
  );
  final commands = ScheduledTaskCommands(
    service.scheduledTaskStore,
    engine: engine,
    zone: const ReminderZoneTaskZone(_kZone),
    nowMs: () => clock.ms,
  );
  final harness = _Harness(
    container: ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        scheduledTaskCommandsProvider.overrideWithValue(commands),
      ],
    ),
    service: service,
    raw: raw,
    engine: engine,
    clock: clock,
  );
  addTearDown(harness.container.dispose);
  return harness;
}

Future<void> _mount(
  WidgetTester tester,
  ProviderContainer container, {
  AppTokenSet? tokens,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(tokens ?? AppTokens.light),
        home: const ScheduledTaskCenterPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 一条任务（默认每天 09:00 的提醒）。
ScheduledTaskRecord _record({
  required String id,
  required String title,
  String time = '09:00',
  String actionKind = scheduledTaskActionRemind,
  Map<String, dynamic> action = const <String, dynamic>{
    'title': '交物业费',
    'body': '今天是最后一天',
  },
  String status = scheduledTaskStatusActive,
  int createdAt = _kCreatedMs,
}) {
  return ScheduledTaskRecord.newTask(
    id: id,
    title: title,
    trigger: ScheduledTaskTrigger(repeat: scheduledTaskRepeatDaily, time: time),
    actionKind: actionKind,
    action: action,
    status: status,
    nowMs: createdAt,
  );
}

/// 一条已暂停、且暂停后跨过一个执行点的任务（恢复时该问补跑）。
ScheduledTaskRecord _pausedTask() {
  return const ScheduledTaskRecord(
    id: 'st1n0',
    title: '提醒我交物业费',
    trigger: ScheduledTaskTrigger(
      repeat: scheduledTaskRepeatDaily,
      time: '09:00',
    ),
    actionKind: scheduledTaskActionRemind,
    action: <String, dynamic>{'title': '交物业费', 'body': '今天是最后一天'},
    status: scheduledTaskStatusPaused,
    createdAt: _kCreatedMs,
    updatedAt: _kCreatedMs,
    consumedThrough: _kCreatedMs,
    missedCount: 1,
  );
}
