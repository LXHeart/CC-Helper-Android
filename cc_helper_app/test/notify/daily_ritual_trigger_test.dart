// ============================================================================
// test/notify/daily_ritual_trigger_test.dart —— 仪式触发与推送（PA-2A 步骤 6）
// ----------------------------------------------------------------------------
// 依据：工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 6、§4 测试 6、§5 纪律 #4 / #12 / #13、§7 验收 #1 / #5、
//       §8 风险 3；设计第二章 §3.1（触发时间 / 触发条件 / 频控 / 开关）。
//
// 【覆盖】
//   A  身份与载荷：`ritual:morning` / `ritual:evening` 命名空间、载荷只带
//      身份 + 自然日（既有待办载荷编码形状不变）、推送载荷可解析。
//   B  排程注册：晨 / 晚两条每日任务都注册；时刻按轻偏好键计算（默认
//      07:30 / 20:00），用户改后重排按新值；非法值回默认；桥失败如实报。
//   C  免打扰排程期顺延：目标时刻落窗 → 闹钟排到窗口结束后的下一时刻、
//      频控键不当场消费；免打扰默认关 → 原时刻；半开区间；跨午夜窗口。
//   D  开关关 → 晨晚整段跳过（不撤不排：撤掉两条、不写频控键）。
//   E  晨间触发条件：三域任一非空才推、全空不推；文案含 X / Y / Z / N；
//      同自然日一次；次日再推；通知没发出去不消费频控键。
//   F  晚间触发条件：有当日记录或到期项才推、全无不推；文案含 A / B 与
//      三句话事实；晨晚频控键互不影响。
//   G  到点仍落窗（陈旧闹钟）：deferDnd + 顺延到窗口结束；窗口结束整点不算
//      落窗；桥排不上如实 retried=false。
//   H  非当日闹钟（草稿仅当日有效）：skipExpired，不补推。
//   I  headless 分流：仪式闹钟在发布门之前分流、不进待办提醒账、发布走
//      NotifyGateway；坏载荷如实 payload_invalid；非仪式 alarm 照旧走发布门；
//      对账段（boot）顺带续排仪式闹钟。
//   J  对话卡与推送共用晨间频控键：先推后卡 / 先卡后推都不重复。
//   K  推送文案只呈现事实（不含评价词）。
//   L  分层与「不另起管线」边界（源码级）：不碰发布门 / 待办提醒账 / 恢复
//      对账 / 插件；既有每日触发源（08:05 + 6h）不动。
//   M  轻偏好适配（设置读取 + 频控键）。
//
// ⚠️ 本步不运行测试（流程串行执行）；每条断言都是照实现逐条推演写的。
// ⚠️ 固定时钟一律**本地构造**（`DateTime(2026, 12, 13, …)`），任何机器时区
//    下本地日都是 `_today`；触发判定不依赖真实到点。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart'
    show buildDefaultToolServices;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ritual/daily_ritual_logic.dart';
import 'package:cc_helper_app/notify/alert_payload_codec.dart';
import 'package:cc_helper_app/notify/daily_ritual_trigger.dart';
import 'package:cc_helper_app/notify/dnd_window.dart'
    show kDefaultDndEndMinute, kDefaultDndStartMinute;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/settings/notification_permission.dart'
    show NotificationPermissionState;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import 'notify_fakes.dart';
import 'reminder_engine_fakes.dart';

const String _today = '2026-12-13';
const String _tomorrow = '2026-12-14';
const String _yesterday = '2026-12-12';

/// 评价词（设计 §6 验收第 5 条 + 工单 §2 纪律 #9；文案只呈现事实）。
const List<String> _judgementWords = <String>[
  '超支',
  '花太多',
  '建议',
  '坚持得不好',
  '效率',
  '太贪心',
  '太懒',
];

/// 写入侧（`createdAt` / `doneAt`）的固定「现在」= 设备本地 12-13 06:00。
final DateTime _kCoreNow = DateTime(2026, 12, 13, 6, 0);

/// 受控时钟（每个用例自己定，不依赖真实到点）。
class _Clock {
  DateTime now = DateTime(2026, 12, 13, 6, 0);

  DateTime call() => now;
}

/// 一套可查库的装配：待办 / 日程 / 习惯走真实命令层 + `FakeRawStore`，
/// 体重 / 记账用内存仓储（与步骤 5 测试同款）。
class _Rig {
  _Rig() {
    todo = TodoCommands(TodoStore(rawStore: raw));
    schedule = ScheduleCommands(ScheduleStore(rawStore: raw));
    habits = HabitsCommands(HabitsStore(rawStore: raw));
    final defaults = buildDefaultToolServices();
    services = ToolServices(
      ledger: defaults.ledger,
      expiry: defaults.expiry,
      todo: defaults.todo,
      weight: defaults.weight,
      kit: defaults.kit,
      sleep: defaults.sleep,
      todoCommands: todo,
      scheduleCommands: schedule,
      habitsCommands: habits,
    );
  }

  /// 可查库、可编排故障的底层存储。
  final FakeRawStore raw = FakeRawStore();

  /// 待办命令层。
  late final TodoCommands todo;

  /// 日程命令层。
  late final ScheduleCommands schedule;

  /// 习惯命令层。
  late final HabitsCommands habits;

  /// 聚合层消费的服务包。
  late final ToolServices services;
}

/// 计数 / 可编排的草稿生成器（只测裁决与副作用，不测取数）。
class _StubBuilder implements DailyRitualBuilder {
  /// 草稿是否「全空」。
  bool quiet = false;

  /// `build()` 调用次数。
  int builds = 0;

  /// `alreadySent()` 调用次数。
  int alreadySentCalls = 0;

  /// `markSent()` 记下的「相位:日期」。
  final List<String> marks = <String>[];

  @override
  Future<DailyRitual> build(DailyRitualPhase phase) async {
    builds += 1;
    return DailyRitual(
      phase: phase,
      dateKey: _today,
      title: 'stub ${phase.name}',
      quiet: quiet,
    );
  }

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async {
    alreadySentCalls += 1;
    return false;
  }

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) async {
    marks.add('${phase.name}:$dateKey');
  }
}

/// 一套仪式触发 / 排程的装配（fake 网关 + fake 桥 + 内存轻偏好）。
class _Harness {
  _Harness({DailyRitualBuilder? builder}) {
    this.builder =
        builder ??
        LocalDailyRitualBuilder(
          services: rig.services,
          frequency: PrefsDailyRitualFrequency(prefs),
          settingsProvider: () => loadDailyRitualSettings(prefs),
          clock: clock.call,
        );
  }

  /// 造数 / 取数用的服务包。
  final _Rig rig = _Rig();

  /// 轻偏好（设置 + 频控键）。
  final MemorySettingsPrefs prefs = MemorySettingsPrefs();

  /// 既有通知通道的替身。
  final FakeNotifyGateway gateway = FakeNotifyGateway();

  /// 原生 alarm 桥的替身。
  final FakeTodoAlarmGateway bridge = FakeTodoAlarmGateway();

  /// 受控时钟。
  final _Clock clock = _Clock();

  /// 当前免打扰窗口（默认关；免打扰用例里换成开）。
  RitualDndWindow dnd = RitualDndWindow.off;

  /// 草稿生成器。
  late final DailyRitualBuilder builder;

  /// 当前设置（每次现读轻偏好）。
  DailyRitualSettings get settings => loadDailyRitualSettings(prefs);

  /// 到点执行体（推送路径）。
  DailyRitualTrigger get trigger => DailyRitualTrigger(
    builder: builder,
    gateway: gateway,
    settingsProvider: () => settings,
    dndWindowProvider: () => dnd,
    clock: clock.call,
  );

  /// 到点依赖束（可注入：`runDailyRitualAlarm` / `runTodoAlarmDispatch` 用）。
  DailyRitualAlarmDeps get deps => DailyRitualAlarmDeps(
    trigger: trigger,
    bridge: bridge,
    settings: () => settings,
    dndWindow: () => dnd,
    now: clock.call,
  );

  /// 统一的 headless 分发依赖束（待办侧；发布口用 fake）。
  TodoAlarmDeps todoDeps(FakeTodoReminderPublisher publisher) {
    return TodoAlarmDeps(
      session: StorageSession(
        StorageService(
          rawStore: rig.raw,
          todoStore: TodoStore(rawStore: rig.raw),
        ),
      ),
      zone: const FixedOffsetZone(),
      settings: () => const ReminderGlobalSettings(dndEnabled: false),
      bridge: bridge,
      publisher: publisher,
      now: clock.call,
    );
  }
}

/// 清空造数阶段的读写日志（之后才能断言「被测动作零写入」）。
void _resetLogs(_Rig rig) {
  rig.raw.writeLog.clear();
  rig.raw.writeOrderLog.clear();
  rig.raw.removeLog.clear();
  rig.raw.readLog.clear();
}

Future<String> _addTodo(
  _Harness h,
  String title, {
  String dueISO = _today,
  String? dueTime,
  int? estimatedMinutes,
}) async {
  final outcome = await h.rig.todo.add(
    title: title,
    dueISO: dueISO,
    dueTime: dueTime,
    estimatedMinutes: estimatedMinutes,
  );
  expect(outcome.ok, isTrue, reason: '造数：新建待办「$title」');
  return ((outcome.data! as Map<String, dynamic>)['task']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<String> _addEvent(
  _Harness h,
  String title, {
  String startDate = _today,
  String? startTime,
  String? endDate,
  String? endTime,
}) async {
  final singleWithEndTime = endTime != null;
  final outcome = await h.rig.schedule.add(
    title: title,
    startDate: startDate,
    startTime: startTime,
    endDate: endDate ?? (singleWithEndTime ? startDate : null),
    endTime: endTime,
  );
  expect(outcome.ok, isTrue, reason: '造数：新建日程「$title」');
  return ((outcome.data! as Map<String, dynamic>)['event']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<String> _addHabit(_Harness h, String name) async {
  final outcome = await h.rig.habits.create(name: name);
  expect(outcome.ok, isTrue, reason: '造数：新建习惯「$name」');
  return ((outcome.data! as Map<String, dynamic>)['habit']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<LedgerRecord> _addLedger(
  _Harness h, {
  required int amountCents,
  required String dateKey,
}) => h.rig.services.ledger.add(
  LedgerRecord(
    id: '',
    amountCents: amountCents,
    direction: LedgerDirection.out,
    categoryId: 'c1',
    categoryName: '测试',
    dateKey: dateKey,
  ),
);

/// 定位包根（先例：`test/agent/daily_ritual_test.dart`）。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i += 1) {
    final probe = File('${dir.path}/lib/notify/daily_ritual_trigger.dart');
    if (probe.existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 lib/notify/daily_ritual_trigger.dart）');
}

String _readLib(String relative) =>
    File('${_findPackageRoot().path}/lib/$relative').readAsStringSync();

/// 去掉整行注释后的代码（源码扫描只看代码，不被注释里的名词干扰）。
String _codeOf(String source) => source
    .split('\n')
    .where((String line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setDB(null);
    coreNow = () => _kCoreNow;
    // 轻偏好的平台实现（`loadTodoSettingsPrefs` / 发布门开关）在测试环境
    // 需要 mock；每个用例从空值开始。
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  // ── A 身份与载荷 ────────────────────────────────────────────────────────
  group('A 身份与载荷', () {
    test('身份：ritual:morning / ritual:evening；只认前缀，相位名不认识 → null', () {
      expect(kDailyRitualAlarmPrefix, 'ritual:');
      expect(dailyRitualAlarmId(DailyRitualPhase.morning), 'ritual:morning');
      expect(dailyRitualAlarmId(DailyRitualPhase.evening), 'ritual:evening');
      expect(isDailyRitualAlarmId('ritual:morning'), isTrue);
      expect(isDailyRitualAlarmId('ritual:bogus'), isTrue);
      expect(isDailyRitualAlarmId('t-1'), isFalse);
      expect(isDailyRitualAlarmId('schedule:e-1'), isFalse);
      expect(isDailyRitualAlarmId(null), isFalse);
      expect(dailyRitualPhaseOf('ritual:morning'), DailyRitualPhase.morning);
      expect(dailyRitualPhaseOf('ritual:evening'), DailyRitualPhase.evening);
      expect(dailyRitualPhaseOf('ritual:bogus'), isNull);
      expect(dailyRitualPhaseOf('ritual:'), isNull);
      expect(dailyRitualPhaseOf('t-1'), isNull);
      expect(dailyRitualPhaseOf(null), isNull);
      // 与物品 id（`it_…`）值域隔离。
      expect(isDailyRitualAlarmId('it_1700000000000_1'), isFalse);
    });

    test('闹钟载荷只带身份 + 自然日；既有待办载荷的编码形状不变', () {
      final payload = dailyRitualAlarmPayload(
        DailyRitualPhase.morning,
        dateKey: _today,
      );
      expect(payload.source, 'alarm');
      expect(payload.todoId, 'ritual:morning');
      expect(payload.dateKey, _today);
      expect(payload.deadlineRevision, isNull, reason: '仪式不进待办提醒账');
      expect(payload.generation, isNull);
      final decoded = TodoAlarmPayload.tryDecode(payload.encode());
      expect(decoded?.todoId, 'ritual:morning');
      expect(decoded?.dateKey, _today);

      const legacy = TodoAlarmPayload(
        source: 'alarm',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(legacy.encode(), isNot(contains('dateKey')));
      const boot = TodoAlarmPayload(source: 'boot');
      expect(boot.encode(), '{"source":"boot"}');
    });

    test('推送载荷：itemId = 闹钟身份；能被解析；非仪式 / 坏载荷 → null', () {
      const ritual = DailyRitual(
        phase: DailyRitualPhase.evening,
        dateKey: _today,
        title: '今天完成 0 件，0 件今天到期没完成，明天继续哪件？',
        quiet: true,
      );
      final payload = dailyRitualPushOf(ritual);
      expect(payload.itemId, 'ritual:evening');
      expect(payload.dateKey, _today);
      expect(payload.title, '晚间复盘');
      expect(payload.body, ritual.title);
      expect(payload.bucket, AlertBucket.zero);

      final raw = AlertPayloadCodec.encode(payload);
      expect(raw, 'expiry-alert|ritual:evening|$_today|zero');
      final parsed = DailyRitualPushPayload.tryParse(raw);
      expect(parsed?.phase, DailyRitualPhase.evening);
      expect(parsed?.dateKey, _today);

      expect(
        DailyRitualPushPayload.tryParse('expiry-alert|it_1|$_today|zero'),
        isNull,
        reason: '物品载荷不是仪式推送',
      );
      expect(
        DailyRitualPushPayload.tryParse(
          'expiry-alert|ritual:bogus|$_today|zero',
        ),
        isNull,
      );
      expect(DailyRitualPushPayload.tryParse(null), isNull);
      expect(DailyRitualPushPayload.tryParse(''), isNull);
    });
  });

  // ── B 排程注册 ──────────────────────────────────────────────────────────
  group('B 排程注册（仪式自己的两条每日任务）', () {
    test('默认 07:30 / 20:00：晨晚各一条，载荷日期与服务日一致', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );

      expect(report.ok, isTrue);
      expect(report.morning.enabled, isTrue);
      expect(report.evening.enabled, isTrue);
      expect(report.morning.dateKey, _today);
      expect(report.evening.dateKey, _today);
      expect(h.bridge.scheduled, hasLength(2));

      final morning = h.bridge.scheduled[0];
      final evening = h.bridge.scheduled[1];
      expect(morning.payload.source, 'alarm');
      expect(morning.payload.todoId, 'ritual:morning');
      expect(evening.payload.todoId, 'ritual:evening');
      expect(morning.payload.dateKey, _today);
      expect(evening.payload.dateKey, _today);
      expect(
        morning.atMs,
        DateTime(2026, 12, 13, 7, 30).millisecondsSinceEpoch,
      );
      expect(
        evening.atMs,
        DateTime(2026, 12, 13, 20, 0).millisecondsSinceEpoch,
      );
      expect(report.morning.timing!.targetAt, DateTime(2026, 12, 13, 7, 30));
      expect(report.morning.timing!.deferredByDnd, isFalse);
      // 排程不消费频控键（还没到点）。
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
    });

    test('已过晨间时刻 → 晨间排到次日（同一相位身份），晚间仍在当日', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 9, 0);
      await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(h.bridge.scheduled, hasLength(2));
      final morning = h.bridge.scheduled[0];
      expect(morning.payload.todoId, 'ritual:morning');
      expect(morning.payload.dateKey, _tomorrow);
      expect(
        morning.atMs,
        DateTime(2026, 12, 14, 7, 30).millisecondsSinceEpoch,
      );
      expect(
        h.bridge.scheduled[1].atMs,
        DateTime(2026, 12, 13, 20, 0).millisecondsSinceEpoch,
      );
    });

    test('用户改时刻后重排：按新值、身份不变、不撤旧闹钟', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      final before = h.bridge.scheduled.length;

      await h.prefs.setString(DailyRitualPrefKeys.morningPushTime, '06:45');
      await h.prefs.setString(DailyRitualPrefKeys.eveningPushTime, '21:15');
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );

      expect(h.bridge.scheduled, hasLength(before + 2));
      final reMorning = h.bridge.scheduled[before];
      final reEvening = h.bridge.scheduled[before + 1];
      expect(reMorning.payload.todoId, 'ritual:morning');
      expect(reEvening.payload.todoId, 'ritual:evening');
      expect(
        reMorning.atMs,
        DateTime(2026, 12, 13, 6, 45).millisecondsSinceEpoch,
      );
      expect(
        reEvening.atMs,
        DateTime(2026, 12, 13, 21, 15).millisecondsSinceEpoch,
      );
      expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 6, 45));
      expect(report.evening.timing!.alarmAt, DateTime(2026, 12, 13, 21, 15));
      expect(h.bridge.cancelled, isEmpty, reason: '开 = 排（同身份覆盖），不撤');
    });

    test('非法时刻回默认（25:99 → 07:30）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      await h.prefs.setString(DailyRitualPrefKeys.morningPushTime, '25:99');
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 7, 30));
      expect(report.morning.timing!.deferredByDnd, isFalse);
    });

    test('桥排不上 → 如实 ok=false（不假报已排）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      h.bridge.scheduleSucceeds = false;
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(report.ok, isFalse);
      expect(report.morning.ok, isFalse);
      expect(report.evening.ok, isFalse);
      expect(h.bridge.scheduled, hasLength(2), reason: '调用已发生但回 false');
    });

    test('目标时刻 = 推送时刻（严格晚于 now 的首个）', () {
      final defaults = loadDailyRitualSettings(null);
      expect(
        dailyRitualTargetMinute(DailyRitualPhase.morning, defaults),
        7 * 60 + 30,
      );
      expect(
        dailyRitualTargetMinute(DailyRitualPhase.evening, defaults),
        20 * 60,
      );
      final timing = planDailyRitualAlarm(
        now: DateTime(2026, 12, 13, 7, 30),
        targetMinute: 7 * 60 + 30,
        dnd: RitualDndWindow.off,
      );
      expect(timing.targetAt, DateTime(2026, 12, 14, 7, 30));
      expect(timing.alarmAt, timing.targetAt);
      expect(timing.deferredByDnd, isFalse);
    });
  });

  // ── C 免打扰（排程期顺延） ──────────────────────────────────────────────
  group('C 免打扰：排程期顺延', () {
    test('默认窗 22:00–08:00 + 晨间 07:30 → 排到 08:00；频控键不消费', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      setDB(<String, dynamic>{'dnd': true});
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );

      expect(report.morning.timing!.targetAt, DateTime(2026, 12, 13, 7, 30));
      expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 8, 0));
      expect(report.morning.timing!.deferredByDnd, isTrue);
      expect(
        h.bridge.scheduled[0].atMs,
        DateTime(2026, 12, 13, 8, 0).millisecondsSinceEpoch,
      );
      expect(h.bridge.scheduled[0].payload.dateKey, _today);
      // 晚间 20:00 不在窗（22:00–08:00）→ 原时刻。
      expect(report.evening.timing!.deferredByDnd, isFalse);
      expect(
        h.bridge.scheduled[1].atMs,
        DateTime(2026, 12, 13, 20, 0).millisecondsSinceEpoch,
      );
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
    });

    test('免打扰默认关（db 无 dnd / false / 字符串 "true"）→ 按原时刻排程', () async {
      for (final db in <Map<String, dynamic>?>[
        null,
        <String, dynamic>{'dnd': false},
        <String, dynamic>{'dnd': 'true'},
      ]) {
        final h = _Harness();
        h.clock.now = DateTime(2026, 12, 13, 6, 0);
        setDB(db);
        final report = await scheduleDailyRitualAlarms(
          bridge: h.bridge,
          prefs: h.prefs,
          clock: h.clock.call,
        );
        expect(report.morning.timing!.deferredByDnd, isFalse);
        expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 7, 30));
        expect(report.evening.timing!.alarmAt, DateTime(2026, 12, 13, 20, 0));
      }
    });

    test('自定义同日窗 12:00–14:30 + 晨间改到 13:00 → 顺延到 14:30', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      setDB(<String, dynamic>{'dnd': true});
      await h.prefs.setString(SettingsPrefKeys.dndStart, '12:00');
      await h.prefs.setString(SettingsPrefKeys.dndEnd, '14:30');
      await h.prefs.setString(DailyRitualPrefKeys.morningPushTime, '13:00');
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 14, 30));
      expect(report.morning.timing!.deferredByDnd, isTrue);
    });

    test('跨午夜窗 20:00–07:00 + 晚间 20:00 → 次日 07:00；目标日仍是当日', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      setDB(<String, dynamic>{'dnd': true});
      await h.prefs.setString(SettingsPrefKeys.dndStart, '20:00');
      await h.prefs.setString(SettingsPrefKeys.dndEnd, '07:00');
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(report.evening.timing!.targetAt, DateTime(2026, 12, 13, 20, 0));
      expect(report.evening.timing!.alarmAt, DateTime(2026, 12, 14, 7, 0));
      expect(report.evening.timing!.deferredByDnd, isTrue);
      expect(report.evening.dateKey, _today);
      expect(h.bridge.scheduled[1].payload.dateKey, _today);
      expect(
        h.bridge.scheduled[1].atMs,
        DateTime(2026, 12, 14, 7, 0).millisecondsSinceEpoch,
      );
    });

    test('窗口半开：[07:00, 07:30) + 目标 07:30 → 不落窗、不顺延', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      setDB(<String, dynamic>{'dnd': true});
      await h.prefs.setString(SettingsPrefKeys.dndStart, '07:00');
      await h.prefs.setString(SettingsPrefKeys.dndEnd, '07:30');
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(report.morning.timing!.deferredByDnd, isFalse);
      expect(report.morning.timing!.alarmAt, DateTime(2026, 12, 13, 7, 30));
    });

    test('RitualDndWindow.of：开关来自 db、时段来自轻偏好（同源）', () {
      expect(RitualDndWindow.off.enabled, isFalse);
      expect(RitualDndWindow.off.contains(23 * 60), isFalse);
      expect(RitualDndWindow.off.startMinute, kDefaultDndStartMinute);
      expect(RitualDndWindow.off.endMinute, kDefaultDndEndMinute);

      final enabled = RitualDndWindow.of(
        const ReminderGlobalSettings(
          dndEnabled: true,
          dndStartMinute: kDefaultDndStartMinute,
          dndEndMinute: kDefaultDndEndMinute,
        ),
      );
      expect(enabled.enabled, isTrue);
      expect(enabled.crossesMidnight, isTrue);
      expect(enabled.contains(23 * 60), isTrue);
      expect(enabled.contains(7 * 60 + 59), isTrue);
      expect(enabled.contains(8 * 60), isFalse);

      final sameDay = RitualDndWindow.of(
        const ReminderGlobalSettings(
          dndEnabled: true,
          dndStartMinute: 12 * 60,
          dndEndMinute: 14 * 60 + 30,
        ),
      );
      expect(sameDay.crossesMidnight, isFalse);
      expect(sameDay.contains(12 * 60), isTrue);
      expect(sameDay.contains(14 * 60 + 30), isFalse);

      // `dailyRitualDndWindowEndAfter`：不落窗 → null（不编造假目标）。
      expect(
        dailyRitualDndWindowEndAfter(DateTime(2026, 12, 13, 9, 0), enabled),
        isNull,
      );
      expect(
        dailyRitualDndWindowEndAfter(DateTime(2026, 12, 13, 7, 35), enabled),
        DateTime(2026, 12, 13, 8, 0),
      );
    });
  });

  // ── D 开关关 ────────────────────────────────────────────────────────────
  group('D 仪式开关关：晨晚整段跳过', () {
    test('排程：撤掉两条闹钟、一条都不排', () async {
      final h = _Harness();
      await h.prefs.setBool(DailyRitualPrefKeys.enabled, false);
      final report = await scheduleDailyRitualAlarms(
        bridge: h.bridge,
        prefs: h.prefs,
        clock: h.clock.call,
      );
      expect(h.bridge.scheduled, isEmpty);
      expect(h.bridge.cancelled, <int>[
        todoAlarmRequestCode('ritual:morning'),
        todoAlarmRequestCode('ritual:evening'),
      ]);
      expect(report.ok, isTrue);
      expect(report.morning.enabled, isFalse);
      expect(report.evening.enabled, isFalse);
      expect(report.morning.timing, isNull);
    });

    test('到点：两个相位都 skipDisabled；不出草稿、不推、不写频控键', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      await h.prefs.setBool(DailyRitualPrefKeys.enabled, false);
      for (final phase in DailyRitualPhase.values) {
        final outcome = await h.trigger.fire(phase, armedDateKey: _today);
        expect(outcome.verdict, DailyRitualVerdict.skipDisabled);
        expect(outcome.presented, isFalse);
        expect(outcome.ritual, isNull);
      }
      expect(stub.builds, 0);
      expect(stub.alreadySentCalls, 0, reason: '开关关排在最前，连频控都不读');
      expect(h.gateway.shown, isEmpty);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
    });

    test('到点入口：续排段撤两条（rearmed true）、报告 skipDisabled', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      await h.prefs.setBool(DailyRitualPrefKeys.enabled, false);
      final report = await runDailyRitualAlarm(
        dailyRitualAlarmPayload(DailyRitualPhase.morning, dateKey: _today),
        ritualDeps: h.deps,
      );
      expect(report['ok'], isTrue);
      expect(report['verdict'], DailyRitualVerdict.skipDisabled);
      expect(report['published'], isFalse);
      expect(report['rearmed'], isTrue);
      expect(h.bridge.scheduled, isEmpty);
      expect(h.bridge.cancelled, hasLength(2));
      expect(stub.marks, isEmpty);
    });
  });

  // ── E 晨间触发条件 ──────────────────────────────────────────────────────
  group('E 晨间触发条件', () {
    test('三域全空 → skipQuiet：不推、不消费频控键', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.skipQuiet);
      expect(outcome.presented, isFalse);
      expect(outcome.ritual?.quiet, isTrue);
      expect(h.gateway.shown, isEmpty);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
    });

    test('只有待办 → push；正文是标题行整句（X / Y / Z / N 四数）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(h, '交周报');
      _resetLogs(h.rig);

      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(outcome.presented, isTrue);
      expect(h.gateway.shown, hasLength(1));
      final sent = h.gateway.shown.single;
      expect(sent.itemId, 'ritual:morning');
      expect(sent.title, '晨间规划');
      expect(sent.bucket, AlertBucket.zero);
      expect(sent.dateKey, _today);
      expect(
        sent.body,
        '今天有 0 个日程、1 个待办、0 个习惯，空闲 14.0 小时，'
        '要排哪 3 件最重要的事？',
      );
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), _today);
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
      // 出草稿只读：不写任何业务存储键。
      expect(h.rig.raw.writeLog, isEmpty);
    });

    test('只有日程 → push', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addEvent(h, '晨会', startTime: '09:00', endTime: '10:00');
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(
        h.gateway.shown.single.body,
        '今天有 1 个日程、0 个待办、0 个习惯，空闲 13.0 小时，'
        '要排哪 3 件最重要的事？',
      );
    });

    test('只有习惯 → push', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addHabit(h, '背单词');
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(
        h.gateway.shown.single.body,
        '今天有 0 个日程、0 个待办、1 个习惯，空闲 14.0 小时，'
        '要排哪 3 件最重要的事？',
      );
    });

    test('日程 09:00–10:00 + 待办预估 30 + 习惯 → 1 / 1 / 1、空闲 12.5 小时', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addEvent(h, '晨会', startTime: '09:00', endTime: '10:00');
      await _addTodo(h, '交周报', estimatedMinutes: 30);
      await _addHabit(h, '背单词');
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(
        h.gateway.shown.single.body,
        '今天有 1 个日程、1 个待办、1 个习惯，空闲 12.5 小时，'
        '要排哪 3 件最重要的事？',
      );
    });

    test('同自然日第二次 → skipAlreadySent（每日一次）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(h, '交周报');
      expect(
        (await h.trigger.fire(
          DailyRitualPhase.morning,
          armedDateKey: _today,
        )).verdict,
        DailyRitualVerdict.push,
      );
      final second = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(second.verdict, DailyRitualVerdict.skipAlreadySent);
      expect(second.presented, isFalse);
      expect(h.gateway.shown, hasLength(1));
    });

    test('次日重新可推（频控键换日）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(h, '交周报');
      expect(
        (await h.trigger.fire(
          DailyRitualPhase.morning,
          armedDateKey: _today,
        )).presented,
        isTrue,
      );
      h.clock.now = DateTime(2026, 12, 14, 7, 30);
      final next = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _tomorrow,
      );
      expect(next.verdict, DailyRitualVerdict.push);
      expect(next.dateKey, _tomorrow);
      expect(h.gateway.shown, hasLength(2));
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), _tomorrow);
    });

    test('通知没发出去（平台失败 / 拒权）→ 不消费频控键，恢复后可再推', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(h, '交周报');

      h.gateway.showSucceeds = false;
      final failed = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(failed.verdict, DailyRitualVerdict.push);
      expect(failed.presented, isFalse, reason: '发不出去就不算已呈现');
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);

      h.gateway.permission = NotificationPermissionState.denied;
      h.gateway.showSucceeds = true;
      final denied = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(denied.presented, isFalse);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);

      h.gateway.permission = NotificationPermissionState.allowed;
      final retried = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(retried.presented, isTrue);
      expect(h.gateway.shown, hasLength(1));
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), _today);
    });
  });

  // ── F 晚间触发条件 ──────────────────────────────────────────────────────
  group('F 晚间触发条件', () {
    Future<DailyRitualTriggerOutcome> fireEvening(_Harness h) =>
        h.trigger.fire(DailyRitualPhase.evening, armedDateKey: _today);

    test('无当日记录与到期项 → skipQuiet', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.skipQuiet);
      expect(outcome.presented, isFalse);
      expect(h.gateway.shown, isEmpty);
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
    });

    test('今日到期未完成 → push；正文 = 复盘句 + 三句话事实（各一行）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      await _addTodo(h, '交周报');
      _resetLogs(h.rig);

      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(outcome.presented, isTrue);
      final sent = h.gateway.shown.single;
      expect(sent.itemId, 'ritual:evening');
      expect(sent.title, '晚间复盘');
      expect(sent.dateKey, _today);
      expect(
        sent.body,
        '今天完成 0 件，1 件今天到期没完成，明天继续哪件？\n'
        '今天还没有体重记录\n'
        '今天还没有支出记录\n'
        '今天没有要打卡的习惯',
      );
      expect(h.prefs.getString(DailyRitualPrefKeys.eveningSentDate), _today);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
      expect(h.rig.raw.writeLog, isEmpty, reason: '晚间草稿只读');
    });

    test('当日有完成 → push（A 计入）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      final id = await _addTodo(h, '浇花');
      final done = await h.rig.todo.complete(id);
      expect(done.ok, isTrue, reason: '造数：完成');
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(h.gateway.shown.single.body, contains('今天完成 1 件'));
    });

    test('当日有已结束日程 → push', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      await _addEvent(h, '晚间例会', startTime: '18:00', endTime: '19:00');
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(h.gateway.shown.single.body, contains('今天完成 1 件'));
    });

    test('当日有习惯打卡 → push', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      final habit = await _addHabit(h, '背单词');
      final checked = await h.rig.habits.checkInOnDate(habit, _today);
      expect(checked.ok, isTrue, reason: '造数：当日打卡');
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(h.gateway.shown.single.body, contains('今日习惯打卡 1 / 1'));
    });

    test('当日有支出 → push（如实列合计与笔数）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      await _addLedger(h, amountCents: 1250, dateKey: _today);
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(h.gateway.shown.single.body, contains('今日支出 12.50 元 · 1 笔'));
    });

    test('当日有体重 → push（如实列当日值）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      await h.rig.services.weight.add(
        const WeightEntry(id: '', grams: 65000, dateKey: _today),
      );
      final outcome = await fireEvening(h);
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(h.gateway.shown.single.body, contains('今日体重 65.0公斤'));
    });

    test('同自然日第二次 → skipAlreadySent；晨间频控键不挡晚间', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 20, 0);
      await _addTodo(h, '交周报');
      expect((await fireEvening(h)).verdict, DailyRitualVerdict.push);
      final second = await fireEvening(h);
      expect(second.verdict, DailyRitualVerdict.skipAlreadySent);
      expect(h.gateway.shown, hasLength(1));
      // 晚间已发过不影响晨间（各一枚键）。
      h.clock.now = DateTime(2026, 12, 14, 7, 30);
      final morning = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _tomorrow,
      );
      expect(morning.verdict, DailyRitualVerdict.push);
    });

    test('正文 = 标题 + 三句事实（每句一行；不夹带逐条未完成项）', () {
      const ritual = DailyRitual(
        phase: DailyRitualPhase.evening,
        dateKey: _today,
        title: '今天完成 2 件，1 件今天到期没完成，明天继续哪件？',
        quiet: false,
        evening: RitualEvening(
          dateKey: _today,
          todosCompletedToday: 2,
          schedulesEnded: 0,
          dueTodayCount: 1,
          dueItems: <RitualTodoPick>[],
          habitCount: 1,
          habitsCheckedToday: 1,
          factLines: <RitualFactLine>[
            RitualFactLine(
              kind: RitualFactKind.weight,
              state: RitualDomainState.ok,
              text: '今日体重 65.0公斤',
            ),
            RitualFactLine(
              kind: RitualFactKind.expense,
              state: RitualDomainState.ok,
              text: '今日支出 12.50 元 · 1 笔',
            ),
            RitualFactLine(
              kind: RitualFactKind.habit,
              state: RitualDomainState.ok,
              text: '今日习惯打卡 1 / 1',
            ),
          ],
        ),
      );
      expect(
        dailyRitualPushBody(ritual),
        '今天完成 2 件，1 件今天到期没完成，明天继续哪件？\n'
        '今日体重 65.0公斤\n'
        '今日支出 12.50 元 · 1 笔\n'
        '今日习惯打卡 1 / 1',
      );
      // 晨间正文就是标题行整句（没有其余行）。
      const morning = DailyRitual(
        phase: DailyRitualPhase.morning,
        dateKey: _today,
        title:
            '今天有 0 个日程、0 个待办、0 个习惯，空闲 14.0 小时，'
            '要排哪 3 件最重要的事？',
        quiet: true,
      );
      expect(dailyRitualPushBody(morning), morning.title);
    });
  });

  // ── G 到点仍落窗 ────────────────────────────────────────────────────────
  group('G 到点复核免打扰', () {
    test('now 07:35 落窗 → deferDnd：不推、不消费、不出草稿', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 35);
      setDB(<String, dynamic>{'dnd': true});
      h.dnd = RitualDndWindow.of(buildTodoReminderSettings(h.prefs));
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.deferDnd);
      expect(outcome.presented, isFalse);
      expect(stub.builds, 0);
      expect(h.gateway.shown, isEmpty);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
    });

    test('到点入口：先续排两条、再把这次顺延到窗口结束（dateKey 原样）', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 35);
      setDB(<String, dynamic>{'dnd': true});
      h.dnd = RitualDndWindow.of(buildTodoReminderSettings(h.prefs));

      final report = await runDailyRitualAlarm(
        dailyRitualAlarmPayload(DailyRitualPhase.morning, dateKey: _today),
        ritualDeps: h.deps,
      );
      expect(report['ok'], isTrue);
      expect(report['source'], 'alarm');
      expect(report['ritual'], 'morning');
      expect(report['verdict'], DailyRitualVerdict.deferDnd);
      expect(report['published'], isFalse);
      expect(report['rearmed'], isTrue);
      expect(report['retried'], isTrue);

      expect(h.bridge.scheduled, hasLength(3));
      // ① 续排的两条：晨（次日 07:30 仍落窗 → 次日 08:00）、晚（20:00）。
      expect(h.bridge.scheduled[0].payload.todoId, 'ritual:morning');
      expect(
        h.bridge.scheduled[0].atMs,
        DateTime(2026, 12, 14, 8, 0).millisecondsSinceEpoch,
      );
      expect(h.bridge.scheduled[1].payload.todoId, 'ritual:evening');
      expect(
        h.bridge.scheduled[1].atMs,
        DateTime(2026, 12, 13, 20, 0).millisecondsSinceEpoch,
      );
      // ② 本次顺延到当天 08:00（同身份覆盖；armedDateKey 原样）。
      final retried = h.bridge.scheduled[2];
      expect(retried.payload.todoId, 'ritual:morning');
      expect(retried.payload.dateKey, _today);
      expect(retried.atMs, DateTime(2026, 12, 13, 8, 0).millisecondsSinceEpoch);
      expect(stub.builds, 0);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
    });

    test('窗口结束整点（08:00）不算落窗 → 正常推', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 8, 0);
      setDB(<String, dynamic>{'dnd': true});
      h.dnd = RitualDndWindow.of(buildTodoReminderSettings(h.prefs));
      await _addTodo(h, '交周报');
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(outcome.verdict, DailyRitualVerdict.push);
      expect(outcome.presented, isTrue);
    });

    test('桥排不上 → retried / rearmed 如实 false（今日这次不补推）', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 35);
      setDB(<String, dynamic>{'dnd': true});
      h.dnd = RitualDndWindow.of(buildTodoReminderSettings(h.prefs));
      h.bridge.scheduleSucceeds = false;
      final report = await runDailyRitualAlarm(
        dailyRitualAlarmPayload(DailyRitualPhase.morning, dateKey: _today),
        ritualDeps: h.deps,
      );
      expect(report['verdict'], DailyRitualVerdict.deferDnd);
      expect(report['rearmed'], isFalse);
      expect(report['retried'], isFalse);
      expect(h.gateway.shown, isEmpty);
    });
  });

  // ── H 非当日闹钟 ────────────────────────────────────────────────────────
  group('H 非当日闹钟：草稿仅当日有效', () {
    test('armedDateKey = 昨天 → skipExpired：不出草稿、不补推、不写频控键', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      final outcome = await h.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _yesterday,
      );
      expect(outcome.verdict, DailyRitualVerdict.skipExpired);
      expect(stub.builds, 0);
      expect(h.gateway.shown, isEmpty);
      expect(h.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);

      final report = await runDailyRitualAlarm(
        dailyRitualAlarmPayload(DailyRitualPhase.morning, dateKey: _yesterday),
        ritualDeps: h.deps,
      );
      expect(report['verdict'], DailyRitualVerdict.skipExpired);
      expect(report['published'], isFalse);
      expect(report.containsKey('retried'), isFalse);
    });
  });

  // ── I headless 分流 ─────────────────────────────────────────────────────
  group('I headless 分流（发布门前）', () {
    test('仪式闹钟：不进待办提醒账、发布走 NotifyGateway、到点先续排', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      final publisher = FakeTodoReminderPublisher();
      final report = await runTodoAlarmDispatch(
        dailyRitualAlarmPayload(DailyRitualPhase.morning, dateKey: _today),
        deps: h.todoDeps(publisher),
        ritualDeps: h.deps,
      );

      expect(report['ok'], isTrue);
      expect(report['source'], 'alarm');
      expect(report['ritual'], 'morning');
      expect(report['verdict'], DailyRitualVerdict.push);
      expect(report['published'], isTrue);
      expect(publisher.published, isEmpty, reason: '不是待办提醒，不进提醒账');
      expect(publisher.readyCalls, 1);
      expect(h.gateway.shown, hasLength(1));
      expect(h.gateway.shown.single.itemId, 'ritual:morning');
      expect(h.bridge.scheduled, hasLength(2), reason: '到点先续排两条');
      expect(
        h.bridge.scheduled.every((e) => isDailyRitualAlarmId(e.payload.todoId)),
        isTrue,
      );
      expect(h.rig.raw.writeLog, isEmpty, reason: '仪式分发不写业务存储');
    });

    test('坏载荷（相位不认识 / 无 dateKey / 空 dateKey）→ payload_invalid', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      final publisher = FakeTodoReminderPublisher();
      final cases = <TodoAlarmPayload>[
        const TodoAlarmPayload(
          source: 'alarm',
          todoId: 'ritual:bogus',
          dateKey: _today,
        ),
        const TodoAlarmPayload(source: 'alarm', todoId: 'ritual:morning'),
        const TodoAlarmPayload(
          source: 'alarm',
          todoId: 'ritual:morning',
          dateKey: '',
        ),
      ];
      for (final payload in cases) {
        final report = await runTodoAlarmDispatch(
          payload,
          deps: h.todoDeps(publisher),
          ritualDeps: h.deps,
        );
        expect(report['ok'], isFalse);
        expect(report['reason'], 'payload_invalid');
        expect(report.containsKey('ritual'), isFalse);
      }
      expect(h.gateway.shown, isEmpty);
      expect(h.bridge.scheduled, isEmpty);
      expect(publisher.published, isEmpty);
    });

    test('非仪式 alarm 照旧走发布门（对象不存在 → drop / notFound）', () async {
      final stub = _StubBuilder();
      final h = _Harness(builder: stub);
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      final publisher = FakeTodoReminderPublisher();
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(
          source: 'alarm',
          todoId: 'missing-1',
          deadlineRevision: 1,
          generation: 1,
        ),
        deps: h.todoDeps(publisher),
        ritualDeps: h.deps,
      );
      expect(report['ok'], isTrue);
      expect(report['verdict'], 'drop');
      expect(report['reason'], 'notFound');
      expect(report.containsKey('ritual'), isFalse);
      expect(publisher.published, isEmpty);
      expect(h.gateway.shown, isEmpty);
      expect(h.bridge.scheduled, isEmpty, reason: '非仪式 alarm 不走仪式续排');
    });

    test('对账段（boot）顺带续排仪式闹钟：时刻读轻偏好', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        DailyRitualPrefKeys.morningPushTime: '06:45',
      });
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 6, 0);
      final publisher = FakeTodoReminderPublisher();
      final report = await runTodoAlarmDispatch(
        const TodoAlarmPayload(source: 'boot'),
        deps: h.todoDeps(publisher),
      );
      expect(report['ok'], isTrue);
      expect(report['source'], 'boot');
      expect(h.bridge.scheduled, hasLength(2));
      expect(h.bridge.scheduled[0].payload.todoId, 'ritual:morning');
      expect(
        h.bridge.scheduled[0].atMs,
        DateTime(2026, 12, 13, 6, 45).millisecondsSinceEpoch,
      );
      expect(h.bridge.scheduled[1].payload.todoId, 'ritual:evening');
      expect(
        h.bridge.scheduled[1].atMs,
        DateTime(2026, 12, 13, 20, 0).millisecondsSinceEpoch,
      );
    });
  });

  // ── J 对话卡与推送互不重复 ──────────────────────────────────────────────
  group('J 对话卡与推送共用晨间频控键', () {
    test('先推后卡 → 卡不出；先卡后推 → 推不发；晨键不挡晚推', () async {
      // ① 先推。
      final pushFirst = _Harness();
      pushFirst.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(pushFirst, '交周报');
      expect(
        (await pushFirst.trigger.fire(
          DailyRitualPhase.morning,
          armedDateKey: _today,
        )).presented,
        isTrue,
      );
      var cardPresents = 0;
      final afterPush = await runDailyRitualOnce(
        phase: DailyRitualPhase.morning,
        builder: pushFirst.builder,
        enabled: true,
        expired: false,
        dndActiveNow: false,
        present: (DailyRitual ritual) async {
          cardPresents += 1;
          return true;
        },
        clock: pushFirst.clock.call,
      );
      expect(afterPush.verdict, DailyRitualVerdict.skipAlreadySent);
      expect(cardPresents, 0, reason: '推送已发过 → 不再出对话卡');

      // ② 先出卡。
      final cardFirst = _Harness();
      cardFirst.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(cardFirst, '交周报');
      final card = await runDailyRitualOnce(
        phase: DailyRitualPhase.morning,
        builder: cardFirst.builder,
        enabled: true,
        expired: false,
        dndActiveNow: false,
        present: (DailyRitual ritual) async => true,
        clock: cardFirst.clock.call,
      );
      expect(card.verdict, DailyRitualVerdict.push);
      expect(card.presented, isTrue);
      final laterPush = await cardFirst.trigger.fire(
        DailyRitualPhase.morning,
        armedDateKey: _today,
      );
      expect(laterPush.verdict, DailyRitualVerdict.skipAlreadySent);
      expect(cardFirst.gateway.shown, isEmpty);

      // ③ 晨间键不挡晚间推送。
      final evening = await cardFirst.trigger.fire(
        DailyRitualPhase.evening,
        armedDateKey: _today,
      );
      expect(evening.verdict, DailyRitualVerdict.push);
    });
  });

  // ── K 文案只呈现事实 ────────────────────────────────────────────────────
  group('K 文案只呈现事实', () {
    test('晨 / 晚推送正文不含评价词（含「读取失败」行也一样）', () async {
      final h = _Harness();
      h.clock.now = DateTime(2026, 12, 13, 7, 30);
      await _addTodo(h, '交周报');
      h.rig.raw.failReadKeys.addAll(<String>[
        StorageKeys.todo,
        StorageKeys.schedule,
        StorageKeys.habits,
      ]);
      final morning = await h.builder.build(DailyRitualPhase.morning);
      final morningBody = dailyRitualPushBody(morning);
      expect(morningBody, contains(kRitualReadFailedText));
      for (final word in _judgementWords) {
        expect(morningBody, isNot(contains(word)), reason: '晨间评价词 $word');
      }
      final evening = await h.builder.build(DailyRitualPhase.evening);
      final eveningBody = dailyRitualPushBody(evening);
      for (final word in _judgementWords) {
        expect(eveningBody, isNot(contains(word)), reason: '晚间评价词 $word');
      }
    });
  });

  // ── L 分层与「不另起管线」边界（源码级） ────────────────────────────────
  group('L 分层与边界（源码级）', () {
    test('触发表不碰发布门 / 待办提醒账 / 恢复对账 / 插件；发布只经 NotifyGateway', () {
      final source = _codeOf(_readLib('notify/daily_ritual_trigger.dart'));
      for (final forbidden in <String>[
        'TodoPublishGate',
        'evaluatePublishGate',
        'todo_reminder_publisher',
        'recovery_reconciler',
        'local_notifications',
        'package:http',
        "import 'package:flutter",
      ]) {
        expect(source, isNot(contains(forbidden)), reason: forbidden);
      }
      expect(source, contains('NotifyGateway'));
      expect(source, contains('scheduleDailyRitualAlarms'));
    });

    test('分发入口：仪式闹钟在发布门之前分流', () {
      final source = _codeOf(_readLib('notify/todo_alarm_bridge.dart'));
      final ritualAt = source.indexOf('isDailyRitualAlarmId(payload.todoId)');
      final gateAt = source.indexOf('TodoPublishGate(resolved)');
      expect(ritualAt, greaterThan(0));
      expect(gateAt, greaterThan(ritualAt));
    });

    test('既有每日触发源不动（08:05 + 6h）；启动入口续排仪式、扫描段不续排', () {
      final source = _codeOf(_readLib('notify/background_scan.dart'));
      expect(
        'registerPeriodicTask('.allMatches(source).length,
        2,
        reason: '仍是两条周期任务（08:05 每日 + 6h 兜底）',
      );
      expect(source, contains('kDailyScanHour = 8'));
      expect(source, contains('kDailyScanMinute = 5'));
      expect(source, contains('kFallbackScanHours = 6'));

      final registerAt = source.indexOf('Future<void> registerScanTasks()');
      expect(registerAt, greaterThan(0));
      final registerTail = source.substring(registerAt);
      expect(registerTail, contains('scheduleDailyRitualAlarms('));

      // workmanager 后台引擎**不挂** alarm 通道 → 扫描段不拿仪式续排
      // （那里排只会得到 false；`attachAlarmChannel` 只在主引擎与
      // `TodoAlarmNative.startHeadless` 里调用）。
      final reconcileAt = source.indexOf(
        'Future<void> runTodoReconcileSegment(',
      );
      expect(reconcileAt, greaterThan(0));
      final reconcileEnd = source.indexOf(
        'NotifyRuntimeSettings buildBackgroundRuntimeSettings(',
        reconcileAt,
      );
      expect(reconcileEnd, greaterThan(reconcileAt));
      final segment = source.substring(reconcileAt, reconcileEnd);
      expect(segment, isNot(contains('scheduleDailyRitualAlarms(')));
    });

    test('对话挂点：紧随简报闸之后；仪式卡不引用简报频控字段', () {
      final source = _codeOf(_readLib('chat/chat_controller.dart'));
      final resumeAt = source.indexOf('Future<void> onAppResumed() async {');
      expect(resumeAt, greaterThan(0));
      final resumeEnd = source.indexOf(
        'Future<AlertOrchestrator> _orchestrator() async {',
        resumeAt,
      );
      expect(resumeEnd, greaterThan(resumeAt));
      final body = source.substring(resumeAt, resumeEnd);
      final scanAt = body.indexOf('runReminderScan()');
      final briefAt = body.indexOf('deliverBriefingIfNeeded()');
      final ritualAt = body.indexOf('deliverMorningRitualIfNeeded()');
      expect(scanAt, greaterThan(0));
      expect(briefAt, greaterThan(scanAt));
      expect(ritualAt, greaterThan(briefAt), reason: '仪式卡挂在简报闸之后');

      final methodAt = source.indexOf(
        'Future<void> deliverMorningRitualIfNeeded(',
      );
      expect(methodAt, greaterThan(0));
      final methodEnd = source.indexOf(
        'Future<void> handleNotificationPayload(',
        methodAt,
      );
      expect(methodEnd, greaterThan(methodAt));
      final method = source.substring(methodAt, methodEnd);
      expect(method, contains('runDailyRitualOnce'));
      expect(method, contains('PrefsDailyRitualFrequency'));
      expect(method, isNot(contains('_briefingSentDate')));
      expect(source, contains('_ritualMorningShownDate'));
    });
  });

  // ── M 轻偏好适配 ────────────────────────────────────────────────────────
  group('M 轻偏好适配', () {
    test('loadDailyRitualSettings：null → 默认；五枚键各自生效', () {
      final fallback = loadDailyRitualSettings(null);
      expect(fallback.enabled, isTrue);
      expect(fallback.morningPushTime, '07:30');
      expect(fallback.eveningPushTime, '20:00');
      expect(fallback.windowStart, '08:00');
      expect(fallback.windowEnd, '22:00');

      final prefs = MemorySettingsPrefs(<String, Object>{
        DailyRitualPrefKeys.enabled: false,
        DailyRitualPrefKeys.morningPushTime: '06:15',
        DailyRitualPrefKeys.eveningPushTime: '21:45',
        DailyRitualPrefKeys.windowStart: '09:00',
        DailyRitualPrefKeys.windowEnd: '18:00',
      });
      final settings = loadDailyRitualSettings(prefs);
      expect(settings.enabled, isFalse);
      expect(settings.morningPushTime, '06:15');
      expect(settings.eveningPushTime, '21:45');
      expect(settings.windowStart, '09:00');
      expect(settings.windowEnd, '18:00');
      expect(settings.morningPushMinute, 6 * 60 + 15);
      expect(settings.eveningPushMinute, 21 * 60 + 45);
    });

    test('PrefsDailyRitualFrequency：晨 / 晚各一枚键、值 = 本地日', () async {
      final prefs = MemorySettingsPrefs();
      final frequency = PrefsDailyRitualFrequency(prefs);
      expect(
        await frequency.alreadySent(DailyRitualPhase.morning, _today),
        isFalse,
      );
      await frequency.markSent(DailyRitualPhase.morning, _today);
      expect(prefs.getString(DailyRitualPrefKeys.morningSentDate), _today);
      expect(prefs.getString(DailyRitualPrefKeys.eveningSentDate), isNull);
      expect(
        await frequency.alreadySent(DailyRitualPhase.morning, _today),
        isTrue,
      );
      expect(
        await frequency.alreadySent(DailyRitualPhase.morning, _tomorrow),
        isFalse,
      );
      expect(
        await frequency.alreadySent(DailyRitualPhase.evening, _today),
        isFalse,
      );
      // 频控键与 `todayIso()` 同一格式。
      expect(_today, todayIso(DateTime(2026, 12, 13, 23, 59)));
    });
  });
}
