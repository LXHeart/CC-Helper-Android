// ============================================================================
// test/today/missed_reminders_gate_test.dart —— 未送达提醒中心认总开关
// （批 P0-3 · 提醒必达）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（未送达补推中心「带总开关」）+ AD-030（「待办到期提醒」
// 总开关只管 todo 发布链）+ `lib/today/today_page.dart`
// （`missedRemindersProvider`：总开关关 → 空列表）。
//
// （ProviderContainer 级；播种一条 `skipped` 账态的待办）
// · 总开关开 → 中心出现该条；
// · 总开关关 → 中心为空（不展示）；
// · 设置值不可用（`settingsProvider` 为 loading / error，值为空）→ 回落到
// `readTodoReminderSwitch` 直接读同一键（默认开 → 出现）。
//
// ⚠️ 读 `.future` 前先 `container.listen` 订阅（与 widget 的 `ref.watch`
// 同义）：冷容器上直接读 `.future` 时，若其依赖（`settingsProvider`）仍在
// loading，首次求值会被依赖完成后的重算顶掉而 `.future` 迟迟不回。
// ============================================================================

import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/today/scheduled_task_center_page.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/reminder_engine_fakes.dart';
import '../support/fake_raw_store.dart';

/// 固定返回给定状态的设置控制器替身（Riverpod 3.5 的 `AsyncNotifierProvider`
/// 没有 `overrideWithValue`，用 `overrideWith` 注入替身）。
class _FakeSettingsController extends SettingsController {
  _FakeSettingsController(this._state);

  final SettingsState _state;

  @override
  Future<SettingsState> build() async => _state;
}

/// 读失败的设置控制器替身（`settingsProvider` 为 error 态，值不可用 →
/// 回落直接读键；不用永不完成的 future，避免 dispose 时的未处理异步错误）。
class _FailingSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async =>
      throw StateError('settings unavailable in test');
}

/// 以给定总开关值构造设置控制器替身。
_FakeSettingsController _settingsWith({required bool enabled}) =>
    _FakeSettingsController(
      SettingsState(loading: false, todoReminderEnabled: enabled),
    );

/// 播种一条 `skipped` 账态的待办（1 小时前错过，窗内）。
Future<StorageSession> _buildSessionWithSkipped({bool failed = false}) async {
  final raw = FakeRawStore();
  final queue = SerialWriteQueue();
  final todoStore = TodoStore(rawStore: raw, queue: queue);
  final service = StorageService(
    rawStore: raw,
    queue: queue,
    todoStore: todoStore,
  );
  final session = StorageSession(service);
  await session.load();
  final missedAt = DateTime.now()
      .subtract(const Duration(hours: 1))
      .millisecondsSinceEpoch;
  await seedTask(
    todoStore,
    id: 't1',
    title: '买牛奶',
    dueISO: todayIso(),
    dueTime: '09:30',
    reminder: <String, dynamic>{'mode': 'atDeadline', 'sound': 'silent'},
    ledger: <String, dynamic>{
      'state': failed ? 'consumed' : 'skipped',
      if (failed) 'publishState': 'publishFailed',
      'generation': 1,
      'plannedAtEpoch': missedAt,
      'plannedAtZone': 'Asia/Shanghai',
    },
  );
  return session;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('CC-0046 待办发布失败与任务超窗汇总，分别进入来源', (tester) async {
    final session = await _buildSessionWithSkipped(failed: true);
    final point = DateTime.now().subtract(const Duration(days: 2));
    final day = point.toIso8601String().substring(0, 10);
    final task =
        ScheduledTaskRecord.newTask(
          id: 'st1n1',
          title: '定时喝水',
          trigger: ScheduledTaskTrigger(
            repeat: 'none',
            onceDate: day,
            time: '12:00',
          ),
          nowMs: point.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
        ).copyWith(
          consumedThrough: point.millisecondsSinceEpoch,
          lastResult: scheduledTaskResultFailed,
          lastError: scheduledTaskCatchUpExpiredError(
            executionDateKey: day,
            time: '12:00',
          ),
        );
    await session.service.scheduledTaskStore.mutate((_) => [task]);
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsProvider.overrideWith(() => _settingsWith(enabled: true)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const TodayPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final scheduled in [true, false]) {
      await tester.tap(find.byKey(const ValueKey('missed-entry')));
      await tester.pumpAndSettle();
      expect(find.textContaining('待办 · 当时没发出去'), findsOneWidget);
      expect(find.textContaining('定时任务 · 已过提醒有效期'), findsOneWidget);
      await tester.tap(
        find.byKey(ValueKey(scheduled ? 'missed-st1n1' : 'missed-t1')),
      );
      await tester.pumpAndSettle();
      if (scheduled) {
        expect(
          tester
              .widget<ScheduledTaskCenterPage>(
                find.byType(ScheduledTaskCenterPage),
              )
              .focusId,
          task.id,
        );
      } else {
        expect(
          tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
          't1',
        );
      }
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
    }
    expect(
      (await session.service.scheduledTaskStore.loadState())
          .tasks
          .single
          .lastResult,
      scheduledTaskResultFailed,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('总开关开 → 中心出现该条', () async {
    final session = await _buildSessionWithSkipped();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsProvider.overrideWith(() => _settingsWith(enabled: true)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(missedRemindersProvider, (_, _) {});
    final items = await container.read(missedRemindersProvider.future);
    expect(items.map((item) => item.todoId).toList(), <String>['t1']);
  });

  test('总开关关 → 中心为空', () async {
    final session = await _buildSessionWithSkipped();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsProvider.overrideWith(() => _settingsWith(enabled: false)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(missedRemindersProvider, (_, _) {});
    expect(await container.read(missedRemindersProvider.future), isEmpty);
  });

  test('设置值不可用（读失败）→ 回落直接读键（默认开 → 出现）', () async {
    final session = await _buildSessionWithSkipped();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsProvider.overrideWith(_FailingSettingsController.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(missedRemindersProvider, (_, _) {});
    final items = await container.read(missedRemindersProvider.future);
    expect(items.map((item) => item.todoId).toList(), <String>['t1']);
  });

  test('设置值不可用且键显式关 → 回落读键 → 为空', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      SettingsPrefKeys.todoReminderEnabled: false,
    });
    final session = await _buildSessionWithSkipped();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsProvider.overrideWith(_FailingSettingsController.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(missedRemindersProvider, (_, _) {});
    expect(await container.read(missedRemindersProvider.future), isEmpty);
  });
}
