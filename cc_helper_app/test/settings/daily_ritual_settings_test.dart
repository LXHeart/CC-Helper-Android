// ============================================================================
// test/settings/daily_ritual_settings_test.dart —— P1-A · PA-2A 步骤 7
// 「每日规划仪式」的设置页 UI 与接线（开关 / 晨晚推送时刻 / 可用窗口）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 7（:61）、§4 测试行 7（:76）、§5 纪律 #12（:97）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第二章 §3.1（开关：默认开、关 = 晨晚整段跳过、只控推送与入口、不删
//       草稿）、§3.3（可用窗口 08:00–22:00，改后按新窗口重算空闲 N）、§9
//       A1 / A2 / A3；总则「不说谎」（OV-2 写入以落盘成功为成功）。
//
// 【覆盖】（与工单 §4 测试 7 的断言要点逐条对应）
//   ① 开关默认开（值来自步骤 5 的 `kRitualDefaultEnabled`，不是本步另写）；
//   ② 关掉后仪式推送与入口**整段跳过**：`runDailyRitualOnce(enabled:false)`
//      晨 / 晚都回 `skipDisabled` —— 不出草稿、不呈现、不消费频控键；
//      **当日草稿不被删除**（关开关后草稿存储仍读到当日草稿）；
//   ③ 时刻与窗口修改**持久化**（轻偏好键读写）；非法输入拒绝（不落盘）；
//   ④ 窗口改后空闲 N 重算（经步骤 3 的 `computeMorningRitual` 断言新值）；
//   ⑤ 时刻 / 窗口 / 开关改动后**经步骤 6 的排程入口重排两条每日任务**
//      （注入 fake 桥断言排程时刻与「关 → 撤两条」）；
//   ⑥ anchor 可点（仿 `settings_row_hitarea_test.dart` 的命中域断法）。
//
// 【口径说明】
//   · 键与默认值由步骤 5 定义（`agent/daily_ritual.dart`），本步只消费——
//     用例把「设置层读到的值 == 步骤 6 `loadDailyRitualSettings` 读到的值」
//     钉住，防两处解析分叉。
//   · 「入口」在本步指的是**已有的应用内入口**（对话晨间卡走同一个
//     `runDailyRitualOnce`）；今日页入口行是步骤 8，读同一份
//     `loadDailyRitualSettings(prefs).enabled`。
// ============================================================================

import 'package:cc_helper_app/agent/daily_ritual.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/schedule_rules.dart'
    show scheduleOccurrencesInRange;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/habit/habit.dart'
    show HabitCheckin, HabitRecord;
import 'package:cc_helper_app/core_logic/ritual/daily_ritual_logic.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart' show TodoTask;
import 'package:cc_helper_app/notify/daily_ritual_trigger.dart'
    show
        DailyRitualVerdict,
        PrefsDailyRitualFrequency,
        dailyRitualAlarmId,
        loadDailyRitualSettings,
        runDailyRitualOnce;
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show TodoAlarmGateway, todoAlarmRequestCode;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsGroup, SettingsRow;
import 'package:cc_helper_app/storage/daily_plan_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show ScheduleEvent;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart' show StorageSession;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/reminder_engine_fakes.dart' show FakeTodoAlarmGateway;
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 固定的「今天」（与步骤 3 用例同一天：2026-12-13 是星期日）。
final DateTime _now = DateTime(2026, 12, 13, 7, 30);

/// 固定「今天」的日期串。
const String _today = '2026-12-13';

/// 内存后端 + 共享写队列的存储会话（与其他设置用例同款）。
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

/// 一套容器（可注入 fake 排程桥）。
ProviderContainer _container(
  StorageSession session,
  SettingsPrefs prefs, {
  TodoAlarmGateway? bridge,
}) {
  final injectedBridge = bridge;
  return ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
      if (injectedBridge != null)
        dailyRitualAlarmBridgeProvider.overrideWith(
          (Ref ref) async => injectedBridge,
        ),
    ],
  );
}

/// 毫秒 → 设备本地 `HH:mm`（断言闹钟落点，不依赖「今天还是明天」）。
String _hhmmOfMs(int ms) {
  final local = DateTime.fromMillisecondsSinceEpoch(ms);
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// 真实规则：重复日程某日是否有发生场（与步骤 5 绑定同一口径）。
bool _occursOn(RitualScheduleEvent event, String day) {
  return scheduleOccurrencesInRange(
    ScheduleEvent.fromMap(event),
    day,
    day,
  ).isNotEmpty;
}

/// 晨间计算的空习惯域（读到空库 ≠ 读失败）。
const RitualDomain<RitualHabitData> _noHabits =
    RitualDomain<RitualHabitData>.ok(
      RitualHabitData(habits: <HabitRecord>[], checkins: <HabitCheckin>[]),
    );

/// 用「日程 09:00–11:00（占 120 分钟）+ 一条预估 60 分钟的今日到期待办」
/// 算一次晨间 N（窗口取自传入的仪式设置）。
RitualMorning _morningWithWindow(DailyRitualSettings settings) {
  // 今日 09:00–11:00 的日程（有起止时刻 → 占 120 分钟）。
  const event = ScheduleEvent(
    id: 'e1',
    title: '评审会',
    startDate: _today,
    startTime: '09:00',
    endDate: _today,
    endTime: '11:00',
    createdAt: 0,
    updatedAt: 0,
  );
  return computeMorningRitual(
    now: _now,
    repeatOccursOn: _occursOn,
    schedule: RitualDomain<List<RitualScheduleEvent>>.ok(<RitualScheduleEvent>[
      event.toMap(),
    ]),
    dueTasks: RitualDomain<List<TodoTask>>.ok(<TodoTask>[
      <String, dynamic>{
        'id': 't1',
        'title': '交周报',
        'dueISO': _today,
        'repeat': '',
        'done': false,
        'doneAt': null,
        'createdAt': DateTime(2026, 12, 10).toUtc().toIso8601String(),
        'postponeCount': 0,
        'estimatedMinutes': 60,
      },
    ]),
    habits: _noHabits,
    windowStartMinute: settings.windowStartMinute,
    windowEndMinute: settings.windowEndMinute,
  );
}

/// 只记录调用的仪式生成器（开关关时应一次都不被调用）。
class _RecordingRitualBuilder implements DailyRitualBuilder {
  /// `build` 被调用次数（开关关时必须是 0）。
  int buildCalls = 0;

  /// 已消费的频控键（`相位:日期`）。
  final List<String> sent = <String>[];

  @override
  Future<DailyRitual> build(DailyRitualPhase phase) async {
    buildCalls += 1;
    throw StateError('开关关时不该出草稿（${phase.name}）');
  }

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async {
    return sent.contains('${phase.name}:$dateKey');
  }

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) async {
    sent.add('${phase.name}:$dateKey');
  }
}

/// 某点是否命中了目标行的 RenderBox（= 热区覆盖到这一行；
/// 断法同 `settings_row_hitarea_test.dart`）。
bool _hits(RenderBox target, WidgetTester tester, Offset p) {
  final result = tester.hitTestOnBinding(p);
  for (final entry in result.path) {
    if (entry.target == target) return true;
  }
  return false;
}

/// 底层 `SharedPreferences` 写返回 false 的替身。
///
/// 语义分工（评审 C10 / C16）：共享 `setString` / `setBool` 保持既有
/// “不抛错”语义（简报 / 仪式 `markSent` 不能被写失败打断）；只有
/// `trySetString` / `trySetBool` 如实回 `false`，供仪式三个写口使用。
class _RejectingWritePrefs implements SharedPreferences {
  /// reload 调用次数。
  int reloads = 0;

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  Future<bool> setBool(String key, bool value) async => false;

  @override
  Future<void> reload() async {
    reloads += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('键与默认值（步骤 5 定义，本步只消费）', () {
    test('五枚设置键 + 两枚频控键的键名稳定，且与简报频控分键', () {
      expect(DailyRitualPrefKeys.enabled, 'cc_helper.ritual_enabled');
      expect(
        DailyRitualPrefKeys.morningPushTime,
        'cc_helper.ritual_morning_push_time',
      );
      expect(
        DailyRitualPrefKeys.eveningPushTime,
        'cc_helper.ritual_evening_push_time',
      );
      expect(DailyRitualPrefKeys.windowStart, 'cc_helper.ritual_window_start');
      expect(DailyRitualPrefKeys.windowEnd, 'cc_helper.ritual_window_end');
      expect(
        DailyRitualPrefKeys.morningSentDate,
        isNot(SettingsPrefKeys.briefingSentDate),
        reason: '仪式频控是独立的新键，不复用 briefingSentDate',
      );
      expect(
        DailyRitualPrefKeys.morningSentDate,
        isNot(DailyRitualPrefKeys.eveningSentDate),
        reason: '晨 / 晚各一枚频控键',
      );
    });

    test('默认值：开 / 07:30 / 20:00 / 08:00–22:00（SettingsState 同源）', () {
      expect(kRitualDefaultEnabled, isTrue, reason: '开关默认开（设计 §3.1）');
      expect(kRitualDefaultMorningPushTime, '07:30');
      expect(kRitualDefaultEveningPushTime, '20:00');
      expect(kRitualDefaultWindowStart, '08:00');
      expect(kRitualDefaultWindowEnd, '22:00');
      expect(kRitualTopPickCount, 3, reason: '「3 件最重要的事」');

      const state = SettingsState(loading: false);
      expect(state.ritualEnabled, isTrue);
      expect(state.ritualMorningPushTime, '07:30');
      expect(state.ritualEveningPushTime, '20:00');
      expect(state.ritualWindowStart, '08:00');
      expect(state.ritualWindowEnd, '22:00');
      // 值对象视图与默认设置逐项一致（步骤 8 / N 计算直接消费）。
      final settings = state.ritualSettings;
      expect(settings.enabled, DailyRitualSettings.defaults.enabled);
      expect(
        settings.morningPushMinute,
        DailyRitualSettings.defaults.morningPushMinute,
      );
      expect(
        settings.eveningPushMinute,
        DailyRitualSettings.defaults.eveningPushMinute,
      );
      expect(settings.windowStartMinute, 8 * 60);
      expect(settings.windowEndMinute, 22 * 60);
    });

    test('设置层读盘 == 步骤 6 loadDailyRitualSettings（同一条解析路径）', () {
      final cases = <String, MemorySettingsPrefs>{
        '全空': MemorySettingsPrefs(),
        '全设置': MemorySettingsPrefs(<String, Object>{
          DailyRitualPrefKeys.enabled: false,
          DailyRitualPrefKeys.morningPushTime: '06:45',
          DailyRitualPrefKeys.eveningPushTime: '21:15',
          DailyRitualPrefKeys.windowStart: '09:00',
          DailyRitualPrefKeys.windowEnd: '18:30',
        }),
        '全脏值': MemorySettingsPrefs(<String, Object>{
          DailyRitualPrefKeys.morningPushTime: '25:00',
          DailyRitualPrefKeys.eveningPushTime: 'abc',
          DailyRitualPrefKeys.windowStart: '22:00',
          DailyRitualPrefKeys.windowEnd: '08:00',
        }),
      };
      for (final entry in cases.entries) {
        final fromSettings = readDailyRitualSettings(entry.value);
        final fromTrigger = loadDailyRitualSettings(entry.value);
        expect(
          fromSettings.enabled,
          fromTrigger.enabled,
          reason: '${entry.key}：开关',
        );
        expect(
          fromSettings.morningPushTime,
          fromTrigger.morningPushTime,
          reason: '${entry.key}：晨间时刻',
        );
        expect(
          fromSettings.eveningPushTime,
          fromTrigger.eveningPushTime,
          reason: '${entry.key}：晚间时刻',
        );
        expect(
          fromSettings.windowStart,
          fromTrigger.windowStart,
          reason: '${entry.key}：窗口起点',
        );
        expect(
          fromSettings.windowEnd,
          fromTrigger.windowEnd,
          reason: '${entry.key}：窗口终点',
        );
      }
      // 脏值一律回默认（不猜），不带着非法窗口去算空闲 N。
      final dirty = readDailyRitualSettings(
        MemorySettingsPrefs(<String, Object>{
          DailyRitualPrefKeys.morningPushTime: '25:00',
          DailyRitualPrefKeys.windowStart: '22:00',
          DailyRitualPrefKeys.windowEnd: '08:00',
        }),
      );
      expect(dirty.morningPushTime, '07:30');
      expect(dirty.windowStart, '08:00');
      expect(dirty.windowEnd, '22:00');
      expect(readDailyRitualSettings(null).enabled, isTrue, reason: '偏好未就绪');
    });
  });

  group('控制器 · 开关', () {
    test('默认开；关 → 落轻偏好 + 状态联动 + 撤两条每日任务', () async {
      final prefs = MemorySettingsPrefs();
      final bridge = FakeTodoAlarmGateway();
      final container = _container(
        await _buildSession(FakeRawStore()),
        prefs,
        bridge: bridge,
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value!.ritualEnabled,
        isTrue,
        reason: '开关默认开',
      );

      final ok = await container
          .read(settingsProvider.notifier)
          .setRitualEnabled(false);

      expect(ok, isTrue);
      expect(prefs.getBool(DailyRitualPrefKeys.enabled), isFalse);
      expect(container.read(settingsProvider).value!.ritualEnabled, isFalse);
      expect(bridge.cancelled.toSet(), <int>{
        todoAlarmRequestCode(dailyRitualAlarmId(DailyRitualPhase.morning)),
        todoAlarmRequestCode(dailyRitualAlarmId(DailyRitualPhase.evening)),
      }, reason: '关 = 晨晚两条每日任务都撤掉');
      expect(bridge.scheduled, isEmpty, reason: '关闭态不排新闹钟');
      expect(
        container.read(settingsProvider).value!.actionError,
        isNull,
        reason: '排程结果不反推设置保存',
      );

      await container.read(settingsProvider.notifier).setRitualEnabled(true);
      expect(prefs.getBool(DailyRitualPrefKeys.enabled), isTrue);
      expect(
        bridge.scheduled.map((entry) => entry.payload.todoId).toSet(),
        <String>{
          dailyRitualAlarmId(DailyRitualPhase.morning),
          dailyRitualAlarmId(DailyRitualPhase.evening),
        },
        reason: '开 = 两条每日任务按设置重建',
      );
    });

    test('预置关闭 → 装载读到关闭（默认开不是硬编码）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        DailyRitualPrefKeys.enabled: false,
      });
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      // 轻偏好由 `_withPrefs` 异步合并 → 等一拍（同既有设置用例口径）。
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(settingsProvider).value!.ritualEnabled, isFalse);
    });
  });

  group('控制器 · 时刻与窗口持久化', () {
    test('推送时刻：写落轻偏好（H:mm 归一成 HH:mm）+ 状态联动', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value!.ritualMorningPushTime,
        '07:30',
      );

      final ok = await container
          .read(settingsProvider.notifier)
          .setRitualPushTimes(morning: '6:45', evening: '21:15');

      expect(ok, isTrue);
      final state = container.read(settingsProvider).value!;
      expect(state.ritualMorningPushTime, '06:45');
      expect(state.ritualEveningPushTime, '21:15');
      expect(prefs.getString(DailyRitualPrefKeys.morningPushTime), '06:45');
      expect(prefs.getString(DailyRitualPrefKeys.eveningPushTime), '21:15');
      // 读回来与步骤 6 的口径一致（新值真的生效，不是只改了界面）。
      expect(loadDailyRitualSettings(prefs).morningPushTime, '06:45');
      expect(loadDailyRitualSettings(prefs).eveningPushTime, '21:15');
    });

    test('可用窗口：写落轻偏好 + 状态联动', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final ok = await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '09:00', end: '18:30');

      expect(ok, isTrue);
      final state = container.read(settingsProvider).value!;
      expect(state.ritualWindowStart, '09:00');
      expect(state.ritualWindowEnd, '18:30');
      expect(prefs.getString(DailyRitualPrefKeys.windowStart), '09:00');
      expect(prefs.getString(DailyRitualPrefKeys.windowEnd), '18:30');
      expect(state.ritualSettings.windowStartMinute, 9 * 60);
      expect(state.ritualSettings.windowEndMinute, 18 * 60 + 30);
    });

    test('非法输入拒绝：不落盘、不改状态、不误报保存失败', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final timesOk = await container
          .read(settingsProvider.notifier)
          .setRitualPushTimes(morning: '25:00', evening: '20:00');
      final reversed = await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '22:00', end: '08:00');
      final empty = await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '08:00', end: '08:00');

      expect(timesOk, isFalse, reason: '25:00 不是合法时刻');
      expect(reversed, isFalse, reason: '窗口倒置');
      expect(empty, isFalse, reason: '空窗口');
      expect(prefs.getString(DailyRitualPrefKeys.morningPushTime), isNull);
      expect(prefs.getString(DailyRitualPrefKeys.windowStart), isNull);
      final state = container.read(settingsProvider).value!;
      expect(state.ritualMorningPushTime, '07:30');
      expect(state.ritualWindowStart, '08:00');
      expect(
        state.actionError,
        isNull,
        reason: '拒绝 ≠ 失败（不写 actionError 假报保存失败）',
      );
    });

    test('时刻 / 窗口改动后经步骤 6 排程入口重排两条每日任务', () async {
      final prefs = MemorySettingsPrefs();
      final bridge = FakeTodoAlarmGateway();
      final container = _container(
        await _buildSession(FakeRawStore()),
        prefs,
        bridge: bridge,
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      await container
          .read(settingsProvider.notifier)
          .setRitualPushTimes(morning: '06:45', evening: '21:15');

      expect(bridge.scheduled, hasLength(2), reason: '晨 / 晚各排一条');
      final byId = <String, int>{
        for (final entry in bridge.scheduled)
          entry.payload.todoId ?? '': entry.atMs,
      };
      expect(
        _hhmmOfMs(byId[dailyRitualAlarmId(DailyRitualPhase.morning)]!),
        '06:45',
        reason: '按新时刻排（不是旧默认 07:30）',
      );
      expect(
        _hhmmOfMs(byId[dailyRitualAlarmId(DailyRitualPhase.evening)]!),
        '21:15',
      );
      expect(
        bridge.scheduled.every(
          (entry) => (entry.payload.dateKey ?? '').isNotEmpty,
        ),
        isTrue,
        reason: '载荷带所服务的自然日（到点判「是不是当日」）',
      );

      bridge.scheduled.clear();
      await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '09:00', end: '18:30');

      expect(bridge.scheduled, hasLength(2), reason: '窗口改动同样走排程入口（排程统一读最新轻偏好）');
      expect(
        bridge.scheduled.map((entry) => _hhmmOfMs(entry.atMs)).toSet(),
        <String>{'06:45', '21:15'},
        reason: '窗口不改变推送时刻',
      );
    });
  });

  group('窗口改后空闲 N 重算（步骤 3 计算函数）', () {
    test('默认 08:00–22:00 → 14h − 日程 2h − 待办 1h = 11h', () {
      final morning = _morningWithWindow(DailyRitualSettings.defaults);
      expect(morning.scheduleOccupiedMinutes, 120);
      expect(morning.todoEstimateMinutes, 60);
      expect(morning.windowMinutes, 14 * 60);
      expect(morning.freeMinutes, 11 * 60);
      expect(morning.overloaded, isFalse);
    });

    test('窗口改窄 → 同一天的数据按新窗口算出新 N（并触发超量）', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '09:00', end: '12:00');
      var settings = container.read(settingsProvider).value!.ritualSettings;
      var morning = _morningWithWindow(settings);
      expect(morning.windowMinutes, 3 * 60);
      expect(morning.freeMinutes, 0, reason: '180 − 120 − 60 = 0');
      expect(morning.overloaded, isFalse);

      await container
          .read(settingsProvider.notifier)
          .setRitualWindow(start: '09:00', end: '10:00');
      settings = container.read(settingsProvider).value!.ritualSettings;
      morning = _morningWithWindow(settings);
      expect(morning.windowMinutes, 60);
      expect(morning.freeMinutes, 0, reason: '负数归 0');
      expect(morning.overloaded, isTrue);
      expect(morning.overloadMinutes, 120, reason: '60 − 120 − 60 = −120');
    });
  });

  group('开关关 = 晨晚整段跳过（推送与入口），草稿不删', () {
    test('关 → 晨 / 晚 runDailyRitualOnce 都 skipDisabled，不出草稿、不消费频控键', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      await container.read(settingsProvider.notifier).setRitualEnabled(false);

      final settings = loadDailyRitualSettings(prefs);
      expect(settings.enabled, isFalse, reason: '设置层与步骤 6 读到同一开关');

      final builder = _RecordingRitualBuilder();
      var presentCalls = 0;
      for (final phase in DailyRitualPhase.values) {
        final outcome = await runDailyRitualOnce(
          phase: phase,
          builder: builder,
          enabled: settings.enabled,
          expired: false,
          dndActiveNow: false,
          present: (DailyRitual ritual) async {
            presentCalls += 1;
            return true;
          },
          clock: () => DateTime(2026, 12, 13, 7, 30),
        );
        expect(
          outcome.verdict,
          DailyRitualVerdict.skipDisabled,
          reason: '${phase.name}：开关关整段跳过',
        );
        expect(outcome.presented, isFalse);
        expect(outcome.ritual, isNull, reason: '连草稿都不出');
      }
      expect(presentCalls, 0, reason: '推送与对话卡入口都不呈现');
      expect(builder.buildCalls, 0);
      expect(builder.sent, isEmpty, reason: '不写频控键（关掉不算「今天已发过」）');
    });

    test('关开关不删当日草稿（草稿自己按当日失效收尾）', () async {
      final prefs = MemorySettingsPrefs();
      final session = await _buildSession(FakeRawStore());
      final container = _container(session, prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final draft = DailyPlanDraft(
        dateKey: todayIso(DateTime.now()),
        recommended: const <DailyPlanItem>[
          DailyPlanItem(id: 't1', title: '交周报'),
        ],
      );
      final write = await session.service.dailyPlanStore.mutate((_) => draft);
      expect(write.ok, isTrue);
      expect(write.written, isTrue, reason: '测试前置：草稿已落盘');

      await container.read(settingsProvider.notifier).setRitualEnabled(false);

      final read = await session.service.dailyPlanStore.load();
      expect(read.state, 'ok', reason: '关开关后当日草稿仍可读');
      expect(read.draft, isNotNull);
      expect(read.draft!.dateKey, draft.dateKey);
      expect(read.draft!.recommended, draft.recommended);
    });
  });

  group('行 UI（设置页 · 通知组）', () {
    /// 打开设置页（高视口 → 通知组全渲染），返回本用例用的轻偏好。
    Future<MemorySettingsPrefs> pumpSettings(
      WidgetTester tester, {
      TodoAlarmGateway? bridge,
    }) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final prefs = MemorySettingsPrefs();
      final injectedBridge = bridge;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
            if (injectedBridge != null)
              dailyRitualAlarmBridgeProvider.overrideWith(
                (Ref ref) async => injectedBridge,
              ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      return prefs;
    }

    testWidgets('三行都在通知组内：开关默认开、时刻与窗口显示默认值', (tester) async {
      await pumpSettings(tester);

      final notifyGroup = find.ancestor(
        of: find.text('每日规划仪式'),
        matching: find.byType(SettingsGroup),
      );
      expect(notifyGroup, findsOneWidget);
      for (final title in <String>['每日规划仪式', '仪式推送时刻', '仪式可用窗口']) {
        expect(
          find.descendant(of: notifyGroup, matching: find.text(title)),
          findsOneWidget,
          reason: '行在通知组内：$title',
        );
      }
      expect(
        find.descendant(of: notifyGroup, matching: find.text('07:30 / 20:00')),
        findsOneWidget,
        reason: '晨 / 晚推送时刻默认值',
      );
      expect(
        find.descendant(of: notifyGroup, matching: find.text('08:00–22:00')),
        findsOneWidget,
        reason: '可用窗口默认值',
      );
      // 关 = 整段跳过且不删草稿的如实说明（设计 §3.1）。
      expect(find.textContaining('整段跳过'), findsOneWidget);
      expect(find.textContaining('当日草稿不会被删除'), findsOneWidget);

      final switchRow = find.ancestor(
        of: find.text('每日规划仪式'),
        matching: find.byType(SettingsRow),
      );
      final toggle = tester.widget<Switch>(
        find.descendant(of: switchRow, matching: find.byType(Switch)),
      );
      expect(toggle.value, isTrue, reason: '开关默认开');
    });

    testWidgets('点开关 → 关 + 就地反馈 + 撤两条每日任务', (tester) async {
      final bridge = FakeTodoAlarmGateway();
      final prefs = await pumpSettings(tester, bridge: bridge);
      final switchRow = find.ancestor(
        of: find.text('每日规划仪式'),
        matching: find.byType(SettingsRow),
      );

      await tester.tap(
        find.descendant(of: switchRow, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      expect(prefs.getBool(DailyRitualPrefKeys.enabled), isFalse);
      expect(find.text('已关闭每日规划仪式。'), findsOneWidget, reason: '就地反馈');
      expect(bridge.cancelled.toSet(), <int>{
        todoAlarmRequestCode(dailyRitualAlarmId(DailyRitualPhase.morning)),
        todoAlarmRequestCode(dailyRitualAlarmId(DailyRitualPhase.evening)),
      }, reason: '关开关后两条每日任务按排程入口撤掉');
    });

    testWidgets('anchor 可点：行上沿命中「仪式可用窗口」整行，点开是时间选择', (tester) async {
      await pumpSettings(tester);
      final rowFinder = find.ancestor(
        of: find.text('仪式可用窗口'),
        matching: find.byType(SettingsRow),
      );
      expect(rowFinder, findsOneWidget);
      final rect = tester.getRect(rowFinder);
      final renderBox = tester.renderObject<RenderBox>(rowFinder);

      // 仿 `settings_row_hitarea_test.dart`：行上沿（含分隔线区）也属于本行热区。
      final topEdge = Offset(rect.center.dx, rect.top + 2);
      expect(_hits(renderBox, tester, topEdge), isTrue, reason: '行上沿可点');
      expect(
        _hits(renderBox, tester, Offset(rect.left + 4, rect.center.dy)),
        isTrue,
        reason: '左侧留白也在行热区内',
      );

      await tester.tapAt(topEdge);
      await tester.pumpAndSettle();
      expect(find.text('可用窗口开始'), findsOneWidget, reason: '点行弹出开始时刻选择');

      // 取消（位置取按钮，不依赖 MaterialLocalizations 的文案）。
      final dialogButtons = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextButton),
      );
      expect(dialogButtons, findsNWidgets(2));
      await tester.tap(dialogButtons.first);
      await tester.pumpAndSettle();
      expect(find.text('可用窗口开始'), findsNothing, reason: '取消后对话框关闭');
    });
  });

  group('C10：底层写入失败必须如实回 false', () {
    test('trySet* 检查底层 bool 并 reload；三个写函数回 false', () async {
      final platform = _RejectingWritePrefs();
      final prefs = SharedSettingsPrefs(platform);
      expect(
        await prefs.trySetString('k', 'v'),
        isFalse,
        reason: '底层 false 不能当成功',
      );
      expect(await prefs.trySetBool('k', true), isFalse);
      expect(platform.reloads, 2, reason: '写失败后 reload 清掉乐观缓存');

      expect(await writeDailyRitualEnabled(prefs, enabled: false), isFalse);
      expect(
        await writeDailyRitualPushTimes(
          prefs,
          morning: '07:30',
          evening: '20:00',
        ),
        isFalse,
      );
      expect(
        await writeDailyRitualWindow(prefs, start: '08:00', end: '22:00'),
        isFalse,
      );
      expect(platform.reloads, 5, reason: '三个写函数各触发一次 reload，不把拒写当已保存');
    });
  });

  group('C16：共享写口保持非抛语义，频控 markSent 不被拒写打断', () {
    test('setString/setBool 在拒写时不抛；仪式 / 简报 markSent 正常完成', () async {
      final platform = _RejectingWritePrefs();
      final prefs = SharedSettingsPrefs(platform);

      await prefs.setString('k', 'v');
      await prefs.setBool('k', true);
      expect(platform.reloads, 0, reason: '共享写口沿用既有非抛语义');

      await expectLater(
        PrefsDailyRitualFrequency(prefs)
            .markSent(DailyRitualPhase.morning, '2026-12-14'),
        completes,
        reason: '仪式频控写失败也不能打断出卡链路',
      );
      await expectLater(
        SettingsBriefingFrequency(prefs).markSent('2026-12-14'),
        completes,
        reason: '简报频控写失败也不能打断简报链路',
      );
    });
  });
}
