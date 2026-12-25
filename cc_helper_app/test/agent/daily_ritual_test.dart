// ============================================================================
// test/agent/daily_ritual_test.dart —— 每日规划仪式聚合层（PA-2A 步骤 5 · §4 测试 5）
// ----------------------------------------------------------------------------
// 依据：工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 5、§4 测试 5、§5 纪律 #1 / #3 / #4 / #6 / #8 / #9 / #10 / #11、
//       §7 验收 #2 / #4 / #6；设计第二章 §3.1–§3.4、§4、§6。
//
// 【覆盖】
//   A  轻偏好键常量与默认值：七枚键互不相同、独立于简报频控键；resolve 未设置 /
//      非法回默认。
//   B  频控：晨 / 晚各一枚键、键 = 本地日、每自然日一次、晨晚互不影响；出草稿
//      不消费频控。
//   C  晨间草稿：只读零写（查库）；标题行 X / Y / Z / N；读失败如实标「读取
//      失败」+ N 标「按可读数据估算」、其余域照常；quiet。
//   D  晚间草稿：A / B；三句话为中性事实行（每行 ≤200 字、不含评价词）；读
//      失败行；逐条列出未完成项与「已顺延 N 天」；只读零写。
//   E  确认落提醒：确认前无任何写入；确认后 3 件各落一条（待办默认提前
//      10 分钟、日程默认开始时提醒）；已有配置原样保留；用户改配置；各拒绝
//      路径零写入。
//   F  顺延：只经 `todoCommands.edit()`（次日、deadlineRevision +1、
//      postponeCount +1、提醒经 `planTodoReminder` 重算）；只改这一条；拒绝路径。
//   G  改期：只经 `scheduleCommands.update()`（startDate / endDate 各 +1、
//      时刻不变、linkedTodoId 待办不动）；拒绝路径。
//   H  卡片：`CardModule.ritual` 出卡不炸 `result_card.dart` 两处 switch。
//   I  分层与「不另起管线」：聚合层不 import settings 层与界面层、零网络、不含
//      通知发布通道、不碰 store 写口。
//
// ⚠️ 本步不运行测试（流程串行执行）；每条断言都是照实现逐条推演写的。
// ⚠️ 固定时钟下同档待办的推荐先后取决于 id 字符串序（序号跨位数时不等于
//    数值序）→ 用例只用**不同档位**的待办断言顺序，同档一律无序断言。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/commands/command_outcome.dart'
    show CommandOutcome;
import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart'
    show buildDefaultToolServices;
import 'package:cc_helper_app/agent/schedule_rules.dart'
    show kScheduleDefaultReminder;
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ritual/daily_ritual_logic.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart'
    show TodoTask, todoNormalizePostponeCount, todoNormalizeReminder;
import 'package:cc_helper_app/data_center/dc_writes.dart' show todoReasonText;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/settings/settings_store.dart'
    show SettingsPrefKeys;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

const String _today = '2026-12-13';
const String _tomorrow = '2026-12-14';
const String _dayAfter = '2026-12-15';
const String _yesterday = '2026-12-12';
const String _twoDaysAgo = '2026-12-11';
const String _threeDaysAgo = '2026-12-10';

/// 评价词（设计 §6 验收第 5 条 + 工单 §4 测试 5，另加同类的两个）。
const List<String> _judgementWords = <String>[
  '超支',
  '花太多',
  '建议',
  '坚持得不好',
  '效率',
  '太贪心',
  '太懒',
];

/// 「现在」= 设备本地 2026-12-13 21:00（本地构造 → 任何机器时区下本地日都是
/// `_today`）。
final DateTime _now = DateTime(2026, 12, 13, 21, 0);

/// 机器本地时区的固定偏移（分钟）：让测试的 zone 与注入时钟同源，提醒计划的
/// 断言不依赖机器时区。
final int _zoneOffsetMinutes = _now.timeZoneOffset.inMinutes;

/// 测试注入的提醒规划（固定设置 + 与注入时钟同偏移的 zone）。
class _FixedPlanning implements ReminderPlanning {
  const _FixedPlanning();

  @override
  ReminderGlobalSettings settings() =>
      const ReminderGlobalSettings(dndEnabled: false);

  @override
  ReminderZone zone() => FixedOffsetZone(offsetMinutes: _zoneOffsetMinutes);
}

/// 频控的内存参照实现：晨 / 晚各一枚键、值 = 已发过的本地日。
class _MemoryFrequency implements DailyRitualFrequency {
  /// 已写入的「键 → 已发过的本地日」。
  final Map<String, Object> prefs = <String, Object>{};

  /// markSent 被调用的 (相位, 日期键) 序列。
  final List<String> marks = <String>[];

  static String _keyOf(DailyRitualPhase phase) => switch (phase) {
    DailyRitualPhase.morning => DailyRitualPrefKeys.morningSentDate,
    DailyRitualPhase.evening => DailyRitualPrefKeys.eveningSentDate,
  };

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async =>
      prefs[_keyOf(phase)] == dateKey;

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) async {
    marks.add('${phase.name}:$dateKey');
    prefs[_keyOf(phase)] = dateKey;
  }
}

/// 任意调用都抛错的体重仓储（注入「读失败」）。
class _FailingWeightRepository implements WeightRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError('体重存储读不出来');
  }
}

/// 任意调用都抛错的记账仓储（注入「读失败」）。
class _FailingLedgerRepository implements LedgerRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError('记账存储读不出来');
  }
}

/// 一套可查库的装配：待办 / 日程 / 习惯走真实命令层 + `FakeRawStore`（能编排
/// 读失败 / 写失败、能看写日志），体重 / 记账用内存仓储。
class _Rig {
  /// 装配一套服务（[planning] = 注入给待办命令层的提醒规划）。
  _Rig({
    ReminderPlanning? planning,
    bool withTodoCommands = true,
    bool withScheduleCommands = true,
    WeightRepository? weight,
    LedgerRepository? ledger,
  }) {
    todo = TodoCommands(TodoStore(rawStore: raw), reminderPlanning: planning);
    schedule = ScheduleCommands(ScheduleStore(rawStore: raw));
    habits = HabitsCommands(HabitsStore(rawStore: raw));
    final defaults = buildDefaultToolServices();
    services = ToolServices(
      ledger: ledger ?? defaults.ledger,
      expiry: defaults.expiry,
      todo: defaults.todo,
      weight: weight ?? defaults.weight,
      kit: defaults.kit,
      sleep: defaults.sleep,
      todoCommands: withTodoCommands ? todo : null,
      scheduleCommands: withScheduleCommands ? schedule : null,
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

LocalDailyRitualBuilder _builder(
  _Rig rig, {
  DailyRitualFrequency? frequency,
  DailyRitualSettings Function()? settings,
}) => LocalDailyRitualBuilder(
  services: rig.services,
  frequency: frequency ?? _MemoryFrequency(),
  settingsProvider: settings,
  clock: () => _now,
);

/// 清空造数阶段的读写日志（之后才能断言「被测动作零写入」）。
void _resetLogs(_Rig rig) {
  rig.raw.writeLog.clear();
  rig.raw.writeOrderLog.clear();
  rig.raw.removeLog.clear();
  rig.raw.readLog.clear();
}

/// 断言自上次 [_resetLogs] 起没有任何写入 / 删除。
void _expectNoWrite(_Rig rig, {String? reason}) {
  expect(rig.raw.writeLog, isEmpty, reason: reason);
  expect(rig.raw.writeOrderLog, isEmpty, reason: reason);
  expect(rig.raw.removeLog, isEmpty, reason: reason);
}

Future<String> _addTodo(
  _Rig rig,
  String title, {
  String dueISO = _today,
  String? dueTime,
  int? estimatedMinutes,
  Map<String, dynamic>? reminder,
}) async {
  final outcome = await rig.todo.add(
    title: title,
    dueISO: dueISO,
    dueTime: dueTime,
    estimatedMinutes: estimatedMinutes,
    reminder: reminder,
  );
  expect(outcome.ok, isTrue, reason: '造数：新建待办「$title」');
  return ((outcome.data! as Map<String, dynamic>)['task']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<String> _addEvent(
  _Rig rig,
  String title, {
  String startDate = _today,
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
}) async {
  // 单场日程给了结束时刻就必须给结束日（只有重复日程豁免）→ 默认同日结束。
  final singleWithEndTime =
      endTime != null && (repeat == null || repeat == 'none');
  final outcome = await rig.schedule.add(
    title: title,
    startDate: startDate,
    startTime: startTime,
    endDate: endDate ?? (singleWithEndTime ? startDate : null),
    endTime: endTime,
    repeat: repeat,
  );
  expect(outcome.ok, isTrue, reason: '造数：新建日程「$title」');
  return ((outcome.data! as Map<String, dynamic>)['event']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<String> _addHabit(_Rig rig, String name) async {
  final outcome = await rig.habits.create(name: name);
  expect(outcome.ok, isTrue, reason: '造数：新建习惯「$name」');
  return ((outcome.data! as Map<String, dynamic>)['habit']!
          as Map<String, dynamic>)['id']!
      as String;
}

Future<List<TodoTask>> _tasksOf(_Rig rig) async =>
    (await rig.todo.store.loadState()).tasks;

Future<TodoTask> _taskInStore(_Rig rig, String id) async =>
    (await _tasksOf(rig)).firstWhere((TodoTask task) => task['id'] == id);

Future<ScheduleEvent> _eventInStore(_Rig rig, String id) async =>
    (await rig.schedule.store.loadState()).events.firstWhere(
      (ScheduleEvent event) => event.id == id,
    );

/// 把一条今日到期待办的提醒清成「未配置」（命令层新建会落待办默认提醒）。
Future<void> _clearReminder(_Rig rig, String id) async {
  final cleared = await rig.todo.edit(id, <String, dynamic>{'reminder': null});
  expect(cleared.ok, isTrue, reason: '造数：提醒清成未配置');
}

/// 造 3 条提醒未配置的今日到期待办，回 id。
Future<List<String>> _seedThreeDueTodos(_Rig rig) async {
  final ids = <String>[];
  for (final title in <String>['交周报', '买菜', '复盘']) {
    final id = await _addTodo(rig, title);
    await _clearReminder(rig, id);
    ids.add(id);
  }
  return ids;
}

/// 造三档待办（推荐先后因此确定：已逾期 > 今日到期带截止时刻 > 其余）。
Future<({String overdue, String timed, String plain})> _seedThreeTiers(
  _Rig rig,
) async {
  final overdue = await _addTodo(rig, '还书', dueISO: _yesterday);
  final timed = await _addTodo(
    rig,
    '交周报',
    dueTime: '18:00',
    estimatedMinutes: 60,
  );
  final plain = await _addTodo(rig, '买菜');
  return (overdue: overdue, timed: timed, plain: plain);
}

/// 造一条账目并落库。
Future<LedgerRecord> _addLedger(
  _Rig rig, {
  required int amountCents,
  required LedgerDirection direction,
  required String dateKey,
}) => rig.services.ledger.add(
  LedgerRecord(
    id: '',
    amountCents: amountCents,
    direction: direction,
    categoryId: 'c1',
    categoryName: '测试',
    dateKey: dateKey,
  ),
);

/// 命令结果里的任务（`edit` / `add` 的回包形状）。
Map<String, dynamic> _taskOfOutcome(CommandOutcome outcome) =>
    (outcome.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;

/// 命令结果里的提醒计划（`edit` / `setReminder` 的回包形状）。
ReminderPlan _planOfOutcome(CommandOutcome outcome) =>
    (outcome.data! as Map<String, dynamic>)['plan']! as ReminderPlan;

/// 提醒计划的逐字段投影（`ReminderPlan` 没有重载 `==`）。
List<Object?> _planFields(ReminderPlan plan) => <Object?>[
  plan.state,
  plan.mode,
  plan.basePointEpoch,
  plan.deadlineEpoch,
  plan.windowStartEpoch,
  plan.windowEndEpoch,
  plan.deferredToEpoch,
  plan.deferralReason,
  plan.unresolvedReason,
  plan.reminderWallClock,
];

/// 墙钟 → 瞬间（epoch 毫秒）。
int _epochOf(ReminderZone zone, String dateKey, String time) =>
    (zone.resolve(dateKey, time) as ReminderWallClockValid).epochMs;

/// 定位包根（先例：`core_logic/ritual/daily_ritual_logic_test.dart`）。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i += 1) {
    final probe = File('${dir.path}/lib/agent/daily_ritual.dart');
    if (probe.existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 lib/agent/daily_ritual.dart）');
}

String _readLib(String relative) =>
    File('${_findPackageRoot().path}/lib/$relative').readAsStringSync();

/// 去掉整行注释后的代码（源码扫描只看代码，不被注释里的名词干扰）。
String _codeOf(String source) => source
    .split('\n')
    .where((String line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// 仪式卡的模块徽章（松绿手帐，浅绿底）。
///
/// 断法同 `test/chat/result_card_test.dart`：在卡内按装饰找到徽章，再到徽章
/// 里取图标——**不**枚举卡上全部图标（字段超过 3 行时「展开全部字段」按钮
/// 自带一枚下拉图标）。
Finder _brandBadge(AppTokenSet tokens) => find.descendant(
  of: find.byType(ResultCard),
  matching: find.byWidgetPredicate(
    (Widget widget) =>
        widget is Container &&
        widget.decoration is BoxDecoration &&
        (widget.decoration! as BoxDecoration).border == null &&
        widget.child is LineIcon &&
        (widget.decoration! as BoxDecoration).color == tokens.color('block'),
  ),
);

/// 徽章里的图标名（`_moduleIcon` 的分支）。
String _badgeIconName(WidgetTester tester, Finder badge) => tester
    .widget<LineIcon>(
      find.descendant(of: badge, matching: find.byType(LineIcon)),
    )
    .name;

/// 晚间三句话的文本。
List<String> _factTexts(DailyRitual ritual) =>
    ritual.evening!.factLines.map((RitualFactLine line) => line.text).toList();

RitualPlanItem _todoItem(String id, String title) =>
    RitualPlanItem(kind: RitualItemKind.todo, id: id, title: title);

/// 按既有渲染先例挂一张结果卡。
Future<void> _pumpCard(WidgetTester tester, CardPayload card) async {
  const tokens = AppTokens.light;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(tokens),
      home: Scaffold(
        body: ResultCard(card: card, onAction: (_) {}),
      ),
    ),
  );
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => _now;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  // ── A 轻偏好键常量与默认值 ───────────────────────────────────────────────
  group('A 轻偏好键常量与默认值', () {
    test('七枚键互不相同、都在仪式命名空间下；频控键不复用简报的键', () {
      final keys = <String>[
        DailyRitualPrefKeys.enabled,
        DailyRitualPrefKeys.morningPushTime,
        DailyRitualPrefKeys.eveningPushTime,
        DailyRitualPrefKeys.windowStart,
        DailyRitualPrefKeys.windowEnd,
        DailyRitualPrefKeys.morningSentDate,
        DailyRitualPrefKeys.eveningSentDate,
      ];
      expect(keys.toSet(), hasLength(7));
      for (final key in keys) {
        expect(key, startsWith('cc_helper.ritual_'));
        expect(key, isNot(SettingsPrefKeys.briefingSentDate));
      }
    });

    test('默认值：开关开、07:30 / 20:00、08:00–22:00（设计 §3.1 / §3.3）', () {
      expect(kRitualDefaultEnabled, isTrue);
      expect(kRitualDefaultMorningPushTime, '07:30');
      expect(kRitualDefaultEveningPushTime, '20:00');
      expect(kRitualDefaultWindowStart, '08:00');
      expect(kRitualDefaultWindowEnd, '22:00');

      const defaults = DailyRitualSettings.defaults;
      expect(defaults.enabled, isTrue);
      expect(defaults.morningPushTime, kRitualDefaultMorningPushTime);
      expect(defaults.eveningPushTime, kRitualDefaultEveningPushTime);
      expect(defaults.windowStart, kRitualDefaultWindowStart);
      expect(defaults.windowEnd, kRitualDefaultWindowEnd);
      expect(defaults.morningPushMinute, 7 * 60 + 30);
      expect(defaults.eveningPushMinute, 20 * 60);
      expect(defaults.windowStartMinute, 8 * 60);
      expect(defaults.windowEndMinute, 22 * 60);
      expect(defaults.windowEndMinute - defaults.windowStartMinute, 14 * 60);
    });

    test('resolve：未设置 → 全默认；显式关 → 关', () {
      final unset = DailyRitualSettings.resolve();
      expect(unset.enabled, isTrue);
      expect(unset.morningPushTime, '07:30');
      expect(unset.eveningPushTime, '20:00');
      expect(unset.windowStart, '08:00');
      expect(unset.windowEnd, '22:00');

      final off = DailyRitualSettings.resolve(enabled: false);
      expect(off.enabled, isFalse);
    });

    test('resolve：非法时刻回默认；H:mm 规范成 HH:mm', () {
      final bad = DailyRitualSettings.resolve(
        morningPushTime: '25:00',
        eveningPushTime: 'abc',
      );
      expect(bad.morningPushTime, '07:30');
      expect(bad.eveningPushTime, '20:00');
      expect(bad.morningPushMinute, 7 * 60 + 30);
      expect(bad.eveningPushMinute, 20 * 60);

      final blank = DailyRitualSettings.resolve(morningPushTime: '  ');
      expect(blank.morningPushTime, '07:30');

      final loose = DailyRitualSettings.resolve(
        morningPushTime: '7:30',
        eveningPushTime: '9:5',
      );
      expect(loose.morningPushTime, '07:30');
      expect(loose.eveningPushTime, '09:05');
    });

    test('resolve：窗口一端非法 → 该端回默认；起点不早于终点 → 整段回默认', () {
      final badEnd = DailyRitualSettings.resolve(
        windowStart: '09:00',
        windowEnd: '25:00',
      );
      expect(badEnd.windowStart, '09:00');
      expect(badEnd.windowEnd, '22:00');

      final badStart = DailyRitualSettings.resolve(windowStart: 'x');
      expect(badStart.windowStart, '08:00');
      expect(badStart.windowEnd, '22:00');

      final reversed = DailyRitualSettings.resolve(
        windowStart: '22:00',
        windowEnd: '08:00',
      );
      expect(reversed.windowStart, '08:00');
      expect(reversed.windowEnd, '22:00');

      final equal = DailyRitualSettings.resolve(
        windowStart: '10:00',
        windowEnd: '10:00',
      );
      expect(equal.windowStart, '08:00');
      expect(equal.windowEnd, '22:00');

      final narrow = DailyRitualSettings.resolve(
        windowStart: '23:00',
        windowEnd: '23:30',
      );
      expect(narrow.windowStart, '23:00');
      expect(narrow.windowEnd, '23:30');
    });
  });

  // ── B 频控 ──────────────────────────────────────────────────────────────
  group('B 频控（晨 / 晚各一枚键，键 = 本地日）', () {
    test('builder 把相位与日期键原样转给频控口；晨 / 晚各每自然日一次、互不影响', () async {
      final rig = _Rig();
      final frequency = _MemoryFrequency();
      final builder = _builder(rig, frequency: frequency);

      expect(
        await builder.alreadySent(DailyRitualPhase.morning, _today),
        isFalse,
      );
      expect(
        await builder.alreadySent(DailyRitualPhase.evening, _today),
        isFalse,
      );

      await builder.markSent(DailyRitualPhase.morning, _today);
      expect(frequency.marks, <String>['morning:$_today']);
      expect(frequency.prefs, <String, Object>{
        DailyRitualPrefKeys.morningSentDate: _today,
      });
      expect(
        await builder.alreadySent(DailyRitualPhase.morning, _today),
        isTrue,
        reason: '当天已发 → 当天不再发',
      );
      expect(
        await builder.alreadySent(DailyRitualPhase.morning, _tomorrow),
        isFalse,
        reason: '换一个自然日 → 重新可发',
      );
      expect(
        await builder.alreadySent(DailyRitualPhase.evening, _today),
        isFalse,
        reason: '晨间已发不影响晚间',
      );

      await builder.markSent(DailyRitualPhase.evening, _today);
      expect(frequency.marks, <String>['morning:$_today', 'evening:$_today']);
      expect(
        await builder.alreadySent(DailyRitualPhase.evening, _today),
        isTrue,
      );
      expect(frequency.prefs, <String, Object>{
        DailyRitualPrefKeys.morningSentDate: _today,
        DailyRitualPrefKeys.eveningSentDate: _today,
      });
    });

    test('草稿的 dateKey = 本地日 todayIso()（即频控键）', () async {
      final rig = _Rig();
      final morning = await _builder(rig).build(DailyRitualPhase.morning);
      final evening = await _builder(rig).build(DailyRitualPhase.evening);
      expect(morning.dateKey, _today);
      expect(morning.dateKey, todayIso(_now));
      expect(evening.dateKey, _today);
    });

    test('出草稿不消费频控（build 不调 markSent、不查 alreadySent）', () async {
      final rig = _Rig();
      await _seedThreeTiers(rig);
      final frequency = _MemoryFrequency();
      await _builder(rig, frequency: frequency).build(DailyRitualPhase.morning);
      await _builder(rig, frequency: frequency).build(DailyRitualPhase.evening);
      expect(frequency.marks, isEmpty);
      expect(frequency.prefs, isEmpty);
    });
  });

  // ── C 晨间草稿 ──────────────────────────────────────────────────────────
  group('C 晨间草稿', () {
    test('造数齐 → 标题行 X / Y / Z / N 四数；推荐 3 件全是待办且按档位排', () async {
      final rig = _Rig();
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:30');
      await _addEvent(rig, '全天外出');
      await _addEvent(
        rig,
        '每日站会',
        startDate: '2026-12-01',
        startTime: '11:00',
        endTime: '11:15',
        repeat: 'daily',
      );
      final tiers = await _seedThreeTiers(rig);
      await _addTodo(rig, '下个月才到期', dueISO: '2027-01-05');
      await _addHabit(rig, '背单词');

      final ritual = await _builder(rig).build(DailyRitualPhase.morning);

      // X = 3（含全天与重复日程）；Y = 3（今日到期 2 + 已逾期 1；未来到期不计）；
      // Z = 1；N = 14h −（1h30 + 15min）− 1h = 11h18 → 11.3 小时。
      expect(
        ritual.title,
        '今天有 3 个日程、3 个待办、1 个习惯，空闲 11.3 小时，'
        '要排哪 3 件最重要的事？',
      );
      expect(ritual.phase, DailyRitualPhase.morning);
      expect(ritual.quiet, isFalse);
      expect(ritual.evening, isNull);

      final picks = ritual.recommendations;
      expect(picks.map((RitualPlanItem item) => item.id).toList(), <String>[
        tiers.overdue,
        tiers.timed,
        tiers.plain,
      ]);
      expect(
        picks.map((RitualPlanItem item) => item.kind).toSet(),
        <RitualItemKind>{RitualItemKind.todo},
      );
      expect(picks[0].title, '还书');

      // 空闲 N 的分项（可展开复算）；未超量、Top3 外没有待办 → 没有别的行。
      expect(ritual.detailLines, <String>['日程占用 1.8 小时', '待办预估 1.0 小时']);
    });

    test('超量时如实说「排不下」并点出可移走的项；件数辅提示', () async {
      final rig = _Rig();
      // 3 件各 5 小时 = 15 小时 > 14 小时窗口。
      for (final title in <String>['写方案', '做设计', '改代码']) {
        await _addTodo(rig, title, estimatedMinutes: 300);
      }
      await _addTodo(rig, '第四件');
      final ritual = await _builder(rig).build(DailyRitualPhase.morning);

      expect(ritual.title, contains('空闲 0.0 小时'));
      expect(ritual.morning!.overloaded, isTrue);
      final overload = ritualOverloadText(ritual.morning!);
      expect(overload, startsWith('排不下：'));
      expect(overload, contains('超出可用窗口 1.0 小时'));
      expect(overload, contains('移到明天'));
      expect(ritual.detailLines.last, '另有 1 项今日到期未排入今日计划');
    });

    test('build 只读：查库断言待办 / 日程 / 习惯 / 草稿键均无写入、无删除', () async {
      final rig = _Rig();
      await _addTodo(rig, '交周报');
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:00');
      await _addHabit(rig, '背单词');
      final keysBefore = rig.raw.disk.keys.toSet();
      _resetLogs(rig);

      await _builder(rig).build(DailyRitualPhase.morning);
      await _builder(rig).build(DailyRitualPhase.evening);

      _expectNoWrite(rig, reason: '出草稿不写库');
      expect(rig.raw.disk.keys.toSet(), keysBefore);
      expect(rig.raw.has(StorageKeys.dailyPlan), isFalse);
    });

    test('空库：三域皆空 → quiet；标题行四数全 0', () async {
      final rig = _Rig();
      final ritual = await _builder(rig).build(DailyRitualPhase.morning);
      _expectNoWrite(rig, reason: '空库读盘不写默认值');
      expect(
        ritual.title,
        '今天有 0 个日程、0 个待办、0 个习惯，空闲 14.0 小时，'
        '要排哪 3 件最重要的事？',
      );
      expect(ritual.quiet, isTrue);
      expect(ritual.recommendations, isEmpty);
    });

    test('待办域读失败 → 标「待办读取失败」、其余域照常、N 标「按可读数据估算」', () async {
      final rig = _Rig();
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:30');
      await _addEvent(rig, '全天外出');
      await _addHabit(rig, '背单词');
      await _addTodo(rig, '交周报', estimatedMinutes: 60);

      rig.raw.failReadKeys.add(StorageKeys.todo);
      _resetLogs(rig);
      final ritual = await _builder(rig).build(DailyRitualPhase.morning);

      // 读失败的待办域按 0 参与估算：840 − 90 = 750 分钟 → 12.5 小时。
      expect(
        ritual.title,
        '今天有 2 个日程、待办读取失败、1 个习惯，'
        '空闲 12.5 小时（按可读数据估算），要排哪 3 件最重要的事？',
      );
      expect(ritual.morning!.todo.failed, isTrue);
      expect(ritual.morning!.estimateOnly, isTrue);
      expect(ritual.morning!.schedule.count, 2);
      expect(ritual.morning!.habitCount, 1);
      expect(ritual.recommendations, isEmpty);
      expect(ritual.quiet, isFalse, reason: '读失败的域不按空算');
      _expectNoWrite(rig, reason: '读失败不写盘、不猜值');
    });

    test('日程域读失败 → 标「日程读取失败」', () async {
      final rig = _Rig();
      await _addTodo(rig, '交周报');
      await _addHabit(rig, '背单词');
      rig.raw.failReadKeys.add(StorageKeys.schedule);

      final ritual = await _builder(rig).build(DailyRitualPhase.morning);

      expect(
        ritual.title,
        '今天有 日程读取失败、1 个待办、1 个习惯，'
        '空闲 14.0 小时（按可读数据估算），要排哪 3 件最重要的事？',
      );
      expect(ritual.quiet, isFalse);
    });

    test('习惯域读失败 → 标「习惯读取失败」', () async {
      final rig = _Rig();
      await _addTodo(rig, '交周报');
      await _addHabit(rig, '背单词');
      rig.raw.failReadKeys.add(StorageKeys.habits);

      final ritual = await _builder(rig).build(DailyRitualPhase.morning);

      expect(
        ritual.title,
        '今天有 0 个日程、1 个待办、习惯读取失败，'
        '空闲 14.0 小时（按可读数据估算），要排哪 3 件最重要的事？',
      );
      expect(ritual.quiet, isFalse);
    });

    test('命令层未接（内存服务包没有 todoCommands）→ 待办域读失败，不伪装成 0', () async {
      final rig = _Rig(withTodoCommands: false);
      final ritual = await _builder(rig).build(DailyRitualPhase.morning);
      expect(ritual.title, contains('待办读取失败'));
      expect(ritual.title, contains('（按可读数据估算）'));
      expect(ritual.title, isNot(contains('0 个待办')));
    });

    test('可用窗口按设置生效（用户改了窗口 → N 按新窗口算）', () async {
      final rig = _Rig();
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:00');
      final builder = _builder(
        rig,
        settings: () => DailyRitualSettings.resolve(
          windowStart: '09:00',
          windowEnd: '17:00',
        ),
      );
      final ritual = await builder.build(DailyRitualPhase.morning);

      // 8h − 1h = 7h。
      expect(
        ritual.title,
        '今天有 1 个日程、0 个待办、0 个习惯，空闲 7.0 小时，'
        '要排哪 3 件最重要的事？',
      );
      expect(ritual.morning!.windowStartMinute, 9 * 60);
      expect(ritual.morning!.windowEndMinute, 17 * 60);
    });
  });

  // ── D 晚间草稿 ──────────────────────────────────────────────────────────
  group('D 晚间草稿', () {
    /// 造一组当日事实：1 条今天完成、1 场已结束日程、2 条今天到期没完成、
    /// 1 条逾期没完成、当日体重、当日支出 2 笔（另有收入与昨天的支出）、
    /// 1 个已打卡习惯。
    Future<_Rig> seed() async {
      final rig = _Rig();
      final done = await _addTodo(rig, '浇花');
      expect((await rig.todo.complete(done)).ok, isTrue, reason: '造数：完成');
      await _addEvent(rig, '晚间例会', startTime: '18:00', endTime: '19:00');
      await _addTodo(rig, '交周报');
      await _addTodo(rig, '复盘');
      await _addTodo(rig, '还书', dueISO: _yesterday);
      await rig.services.weight.add(
        const WeightEntry(id: '', grams: 65000, dateKey: _today),
      );
      await _addLedger(
        rig,
        amountCents: 1250,
        direction: LedgerDirection.out,
        dateKey: _today,
      );
      await _addLedger(
        rig,
        amountCents: 750,
        direction: LedgerDirection.out,
        dateKey: _today,
      );
      await _addLedger(
        rig,
        amountCents: 50000,
        direction: LedgerDirection.income,
        dateKey: _today,
      );
      await _addLedger(
        rig,
        amountCents: 9900,
        direction: LedgerDirection.out,
        dateKey: _yesterday,
      );
      final habit = await _addHabit(rig, '背单词');
      expect((await rig.habits.checkIn(habit)).ok, isTrue, reason: '造数：当日打卡');
      return rig;
    }

    test('A / B 与当日完成 / 未完成数一致；三句话与当日体重 / 支出 / 习惯事实一致', () async {
      final rig = await seed();
      _resetLogs(rig);
      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      // A = 今天完成待办 1 + 今天已结束日程 1；B = 今天到期没完成 2（逾期不计）。
      expect(ritual.evening!.todosCompletedToday, 1);
      expect(ritual.evening!.schedulesEnded, 1);
      expect(ritual.evening!.completedCount, 2);
      expect(ritual.evening!.dueTodayCount, 2);
      expect(ritual.title, '今天完成 2 件，2 件今天到期没完成，明天继续哪件？');
      expect(ritual.phase, DailyRitualPhase.evening);
      expect(ritual.morning, isNull);
      expect(ritual.quiet, isFalse);
      expect(_factTexts(ritual), <String>[
        '今日体重 65.0公斤',
        '今日支出 20.00 元 · 2 笔',
        '今日习惯打卡 1 / 1',
      ]);
      _expectNoWrite(rig, reason: '晚间草稿只读');
    });

    test('三句话是中性事实行：每行 ≤200 字；卡上全部文案不含评价词', () async {
      final rig = await seed();
      final ritual = await _builder(rig).build(DailyRitualPhase.evening);
      final card = dailyRitualCard(ritual);

      final factTexts = _factTexts(ritual);
      expect(factTexts, hasLength(3));
      for (final text in factTexts) {
        expect(text.length, lessThanOrEqualTo(200));
      }
      final allCopy = <String>[
        ritual.title,
        ...ritual.detailLines,
        for (final line in card.disclosures) line.text,
        for (final action in card.actions) action.label,
      ];
      for (final word in _judgementWords) {
        for (final text in allCopy) {
          expect(text, isNot(contains(word)), reason: '评价词「$word」出现在：$text');
        }
      }
    });

    test('逐条列出今天到期没完成的项；逾期与已完成的项不列', () async {
      final rig = await seed();
      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      final itemLines = ritual.detailLines.sublist(3);
      expect(itemLines, unorderedEquals(<String>['「交周报」', '「复盘」']));
    });

    test('「已顺延 N 天」如实带出每任务的计数，不催办', () async {
      final rig = _Rig();
      // 连续顺延 3 天：12-10 到期 → 12-11 → 12-12 → 12-13。
      final postponed = await _addTodo(rig, '交周报', dueISO: _threeDaysAgo);
      for (final target in <String>[_twoDaysAgo, _yesterday, _today]) {
        final moved = await rig.todo.edit(postponed, <String, dynamic>{
          'dueISO': target,
        });
        expect(moved.ok, isTrue, reason: '造数：逐日往后挪');
      }
      await _addTodo(rig, '复盘');

      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      expect(
        todoNormalizePostponeCount(
          (await _taskInStore(rig, postponed))['postponeCount'],
        ),
        3,
      );
      expect(
        ritual.detailLines.sublist(3),
        unorderedEquals(<String>['「交周报」已顺延 3 天', '「复盘」']),
      );
      for (final word in _judgementWords) {
        expect(
          ritual.detailLines.join('\n'),
          isNot(contains(word)),
          reason: '评价词「$word」',
        );
      }
    });

    test('空态：无当日记录与到期项 → quiet；三句话如实说「还没有」', () async {
      final rig = _Rig();
      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      expect(ritual.quiet, isTrue);
      expect(ritual.title, '今天完成 0 件，0 件今天到期没完成，明天继续哪件？');
      expect(_factTexts(ritual), <String>[
        '今天还没有体重记录',
        '今天还没有支出记录',
        '今天没有要打卡的习惯',
      ]);
      expect(ritual.detailLines, hasLength(3));
    });

    test('只认当日记录：昨天的体重 / 支出不算当日事实', () async {
      final rig = _Rig();
      await rig.services.weight.add(
        const WeightEntry(id: '', grams: 65000, dateKey: _yesterday),
      );
      await _addLedger(
        rig,
        amountCents: 9900,
        direction: LedgerDirection.out,
        dateKey: _yesterday,
      );

      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      expect(_factTexts(ritual), <String>[
        '今天还没有体重记录',
        '今天还没有支出记录',
        '今天没有要打卡的习惯',
      ]);
      expect(ritual.quiet, isTrue);
    });

    test('体重取当日最新一条', () async {
      final rig = _Rig();
      await rig.services.weight.add(
        const WeightEntry(id: '', grams: 65000, dateKey: _today),
      );
      await rig.services.weight.add(
        const WeightEntry(id: '', grams: 65400, dateKey: _today),
      );

      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      expect(_factTexts(ritual)[0], '今日体重 65.4公斤');
      expect(ritual.quiet, isFalse);
    });

    test('读失败如实标：体重 / 支出 / 习惯域各自「读取失败」，其余照常', () async {
      final weightRig = _Rig(weight: _FailingWeightRepository());
      await _addTodo(weightRig, '交周报');
      final weightFailed = await _builder(weightRig)
          .build(DailyRitualPhase.evening);
      expect(_factTexts(weightFailed), <String>[
        '体重：读取失败',
        '今天还没有支出记录',
        '今天没有要打卡的习惯',
      ]);
      expect(weightFailed.evening!.dueTodayCount, 1);
      expect(weightFailed.quiet, isFalse, reason: '读失败的域不按空算');

      final ledgerRig = _Rig(ledger: _FailingLedgerRepository());
      final ledgerFailed = await _builder(ledgerRig)
          .build(DailyRitualPhase.evening);
      expect(_factTexts(ledgerFailed)[1], '支出：读取失败');
      expect(ledgerFailed.quiet, isFalse);

      final habitRig = _Rig();
      await _addHabit(habitRig, '背单词');
      habitRig.raw.failReadKeys.add(StorageKeys.habits);
      final habitFailed = await _builder(habitRig)
          .build(DailyRitualPhase.evening);
      expect(_factTexts(habitFailed)[2], '习惯：读取失败');
      expect(habitFailed.evening!.completedCount, 0);
      expect(habitFailed.quiet, isFalse);
    });

    test('待办域读失败 → A / B 的件数如实标「读取失败」，不写成 0', () async {
      final rig = _Rig();
      await _addTodo(rig, '交周报');
      rig.raw.failReadKeys.add(StorageKeys.todo);

      final ritual = await _builder(rig).build(DailyRitualPhase.evening);

      expect(
        ritual.title,
        '今天完成的件数读取失败，今天到期没完成的件数读取失败，'
        '明天继续哪件？',
      );
      expect(ritual.evening!.completedCount, isNull);
      expect(ritual.evening!.dueTodayCount, isNull);
      expect(ritual.detailLines, hasLength(3), reason: '数不出未完成项就不列');
      expect(ritual.quiet, isFalse);
    });
  });

  // ── E 确认落提醒 ────────────────────────────────────────────────────────
  group('E 确认落提醒', () {
    test('默认提醒按类型统一：待办提前 10 分钟，日程开始时提醒', () {
      expect(kTodoNewTaskDefaultReminder['mode'], 'offset');
      expect(kTodoNewTaskDefaultReminder['offset'], '10m');
      expect(kScheduleDefaultReminder['mode'], 'atDeadline');
    });

    test('确认前：查库断言待办 / 日程 / 提醒均无任何写入；推荐件上没有任何提醒', () async {
      final rig = _Rig();
      final ids = await _seedThreeDueTodos(rig);
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:00');
      _resetLogs(rig);
      final frequency = _MemoryFrequency();
      final builder = _builder(rig, frequency: frequency);

      final ritual = await builder.build(DailyRitualPhase.morning);

      _expectNoWrite(rig, reason: '出草稿不写待办 / 日程 / 提醒');
      expect(rig.raw.has(StorageKeys.dailyPlan), isFalse);
      expect(frequency.marks, isEmpty, reason: '不发通知 = 不消费频控');
      expect(
        ritual.recommendations.map((RitualPlanItem item) => item.id),
        unorderedEquals(ids),
      );
      for (final id in ids) {
        expect((await _taskInStore(rig, id))['reminder'], isNull);
      }
    });

    test('确认后：3 件各落一条提醒（待办默认提前 10 分钟）；截止与计数不动', () async {
      final rig = _Rig();
      final ids = await _seedThreeDueTodos(rig);
      final before = <String, TodoTask>{
        for (final task in await _tasksOf(rig)) task['id']! as String: task,
      };
      final builder = _builder(rig);
      final ritual = await builder.build(DailyRitualPhase.morning);
      _resetLogs(rig);

      final results = await builder.confirmPlan(ritual.recommendations);

      expect(results, hasLength(3));
      expect(
        results.map((RitualConfirmResult result) => result.item.id),
        unorderedEquals(ids),
      );
      for (final result in results) {
        expect(result.outcome.ok, isTrue, reason: result.outcome.reason);
      }
      for (final id in ids) {
        final task = await _taskInStore(rig, id);
        expect(
          task['reminder'],
          equals(<String, dynamic>{
            'mode': 'offset',
            'offset': '10m',
            'sound': 'silent',
            'channel': 'notification',
          }),
        );
        expect(
          task['reminder'],
          equals(todoNormalizeReminder(kTodoNewTaskDefaultReminder)),
        );
        expect(task['dueISO'], before[id]!['dueISO']);
        expect(task['deadlineRevision'], before[id]!['deadlineRevision']);
        expect(
          todoNormalizePostponeCount(task['postponeCount']),
          todoNormalizePostponeCount(before[id]!['postponeCount']),
        );
        expect(task['title'], before[id]!['title']);
      }
      expect(
        rig.raw.writeLog.where((String key) => key == StorageKeys.todo),
        hasLength(3),
        reason: '3 件各写一次',
      );
      expect(rig.raw.writeLog, isNot(contains(StorageKeys.schedule)));
    });

    test('新建待办缺省（提前 10 分钟）→ 确认沿用原配置（不覆盖）', () async {
      final rig = _Rig();
      // 走生产同款 add：未显式给 reminder → 命令层落明确的提前 10 分钟。
      final id = await _addTodo(rig, '交周报');
      final before = await _taskInStore(rig, id);
      expect(
        before['reminder'],
        equals(todoNormalizeReminder(kTodoNewTaskDefaultReminder)),
        reason: '前置：新建待办的缺省提醒是提前 10 分钟',
      );
      expect(before['reminder']!['mode'], 'offset');

      final results = await _builder(rig)
          .confirmPlan(<RitualPlanItem>[_todoItem(id, '交周报')]);

      expect(
        results.single.outcome.ok,
        isTrue,
        reason: results.single.outcome.reason,
      );
      // 已有明确配置 → 原样保留，不覆盖成仪式默认。
      expect(results.single.reminder, before['reminder']);
      final after = await _taskInStore(rig, id);
      expect(after['reminder'], before['reminder']);
      expect(after['dueISO'], before['dueISO']);
      expect(after['deadlineRevision'], before['deadlineRevision']);
      expect(
        todoNormalizePostponeCount(after['postponeCount']),
        todoNormalizePostponeCount(before['postponeCount']),
      );
    });

    test('已有配置原样保留；未配置才落仪式默认', () async {
      final rig = _Rig();
      // 三种来源：
      //   ① 显式配置 + 自选声音 / occurrence → 原样保留；
      //   ② 新建待办缺省（提前 10 分钟 + 静默）→ 原样保留；
      //   ③ 原本未配置（null）→ 待办默认提前 10 分钟。
      final explicit = await _addTodo(
        rig,
        '交周报',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
          'sound': 'sound',
          'channel': 'notification',
          'occurrence': 2,
        },
      );
      final newDefault = await _addTodo(rig, '买菜');
      final unset = await _addTodo(rig, '复盘');
      await _clearReminder(rig, unset);
      expect((await _taskInStore(rig, explicit))['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'sound',
        'channel': 'notification',
        'occurrence': 2,
      }, reason: '前置：显式配置原样落库');

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        _todoItem(explicit, '交周报'),
        _todoItem(newDefault, '买菜'),
        _todoItem(unset, '复盘'),
      ]);

      final byId = <String, RitualConfirmResult>{
        for (final result in results) result.item.id: result,
      };
      for (final id in <String>[explicit, newDefault, unset]) {
        expect(byId[id]!.outcome.ok, isTrue, reason: byId[id]!.outcome.reason);
      }
      expect(byId[explicit]!.reminder, <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'sound',
        'channel': 'notification',
        'occurrence': 2,
      }, reason: '显式配置原样保留');
      expect((await _taskInStore(rig, explicit))['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'sound',
        'channel': 'notification',
        'occurrence': 2,
      }, reason: '落库也原样保留');
      expect(
        (await _taskInStore(rig, newDefault))['reminder'],
        <String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
          'sound': 'silent',
          'channel': 'notification',
        },
        reason: '新建缺省的提前 10 分钟原样保留',
      );
      expect((await _taskInStore(rig, unset))['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '原先未配置（null）→ 待办默认提前 10 分钟');
    });

    test('确认前标签：按归一化后的模式如实显示', () {
      expect(
        ritualPickReminderLabel(<String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
        }),
        '提前 10 分钟',
      );
      expect(
        ritualPickReminderLabel(<String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
        }),
        '提前 10 分钟',
      );
      expect(ritualPickReminderLabel(null), '未配置（确认后设为提前 10 分钟）');
      expect(
        ritualReminderLabel(null, kind: RitualItemKind.schedule),
        '未配置（确认后设为开始时提醒）',
      );
      expect(
        ritualReminderLabel(<String, dynamic>{
          'mode': 'atDeadline',
        }, kind: RitualItemKind.schedule),
        '开始时提醒',
      );
      expect(
        ritualReminderLabel(<String, dynamic>{'mode': 'atDeadline'}),
        '截止时提醒',
      );
    });

    test('仪式原因码 → 人类文案；对话与页面共用同一码表（M2）', () {
      for (final code in <String>[
        errRitualUnavailable,
        errRitualItemInvalid,
        errRitualTooManyItems,
      ]) {
        final text = todoReasonText(code);
        expect(text, isNot(contains('ritual_')), reason: '$code 不暴露内部码');
        expect(text, isNot(contains('这条没能记上')), reason: '$code 走专用文案');
      }
      expect(
        todoReasonText(errRitualTooManyItems),
        contains('$kRitualTopPickCount'),
      );
    });

    test('日程件：经 ScheduleCommands.update 只落提醒，其余字段保持', () async {
      final rig = _Rig();
      final eventId = await _addEvent(
        rig,
        '牙医',
        startTime: '14:00',
        endTime: '15:00',
      );
      // 新建日程默认就是准点提醒 → 先显式关掉；确认时用户没在卡片上改过
      // → 原配置原样保留（C3：不静默覆盖用户显式配置）。
      final turnedOff = await rig.schedule.update(
        eventId,
        reminder: <String, dynamic>{'mode': 'off'},
      );
      expect(turnedOff.ok, isTrue, reason: '造数：先关掉提醒');
      final before = await _eventInStore(rig, eventId);
      expect(before.reminder!['mode'], 'off');
      _resetLogs(rig);

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        RitualPlanItem(kind: RitualItemKind.schedule, id: eventId, title: '牙医'),
      ]);

      expect(results.single.outcome.ok, isTrue);
      expect(results.single.reminder, <String, dynamic>{
        'mode': 'off',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '确认结果如实带回最终使用的提醒配置');
      final event = await _eventInStore(rig, eventId);
      expect(event.reminder, <String, dynamic>{
        'mode': 'off',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '用户没改过 → 保留原 reminder，不用默认覆盖');
      expect(event.title, before.title);
      expect(event.startDate, before.startDate);
      expect(event.startTime, before.startTime);
      expect(event.endDate, before.endDate);
      expect(event.endTime, before.endTime);
      expect(event.linkedTodoId, before.linkedTodoId);
      expect(rig.raw.writeLog, <String>[StorageKeys.schedule]);
    });

    test('日程件：未配置默认开始时提醒，显式配置原样保留', () async {
      final rig = _Rig();
      final unsetId = await _addEvent(
        rig,
        '复诊',
        startTime: '14:00',
        endTime: '15:00',
      );
      final explicitId = await _addEvent(
        rig,
        '评审会',
        startTime: '16:00',
        endTime: '17:00',
      );
      final cleared = await rig.schedule.update(unsetId, clearReminder: true);
      expect(cleared.ok, isTrue, reason: '造数：清掉日程提醒');
      const explicit = <String, dynamic>{
        'mode': 'offset',
        'offset': '1h',
        'sound': 'sound',
        'channel': 'alarm',
      };
      final configured = await rig.schedule.update(
        explicitId,
        reminder: explicit,
      );
      expect(configured.ok, isTrue, reason: '造数：写入显式提醒');
      _resetLogs(rig);

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        RitualPlanItem(kind: RitualItemKind.schedule, id: unsetId, title: '复诊'),
        RitualPlanItem(
          kind: RitualItemKind.schedule,
          id: explicitId,
          title: '评审会',
        ),
      ]);

      final byId = <String, RitualConfirmResult>{
        for (final result in results) result.item.id: result,
      };
      for (final id in <String>[unsetId, explicitId]) {
        expect(byId[id]!.outcome.ok, isTrue, reason: byId[id]!.outcome.reason);
      }
      expect(byId[unsetId]!.reminder, kScheduleDefaultReminder);
      expect(
        (await _eventInStore(rig, unsetId)).reminder,
        kScheduleDefaultReminder,
      );
      expect(byId[explicitId]!.reminder, explicit);
      expect((await _eventInStore(rig, explicitId)).reminder, explicit);
    });

    test('待办已有显式提醒、用户没改 → 确认沿用原配置（不覆盖，C3）', () async {
      final rig = _Rig();
      final id = await _addTodo(
        rig,
        '买菜',
        reminder: <String, dynamic>{'mode': 'offset', 'offset': '10m'},
      );
      final before = await _taskInStore(rig, id);

      final results = await _builder(rig)
          .confirmPlan(<RitualPlanItem>[_todoItem(id, '买菜')]);

      expect(results.single.outcome.ok, isTrue);
      expect(results.single.reminder, <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      });
      expect((await _taskInStore(rig, id))['reminder'], before['reminder']);
    });

    test('用户在卡片上改了配置 → 按改后的落：整体覆盖 > 逐件配置 > 默认', () async {
      final rig = _Rig();
      final first = await _addTodo(rig, '交周报');
      final second = await _addTodo(rig, '买菜');
      final builder = _builder(rig);

      // 整体覆盖压住逐件配置：两件都按卡片上的整体配置落。
      final overridden = await builder.confirmPlan(
        <RitualPlanItem>[
          RitualPlanItem(
            kind: RitualItemKind.todo,
            id: first,
            title: '交周报',
            reminder: <String, dynamic>{
              'mode': 'atDeadline',
              'sound': 'silent',
            },
          ),
          _todoItem(second, '买菜'),
        ],
        reminder: <String, dynamic>{'mode': 'off'},
      );
      for (final result in overridden) {
        expect(result.outcome.ok, isTrue, reason: result.outcome.reason);
      }
      for (final id in <String>[first, second]) {
        expect(
          (await _taskInStore(rig, id))['reminder'],
          equals(<String, dynamic>{
            'mode': 'off',
            'sound': 'silent',
            'channel': 'notification',
          }),
        );
      }
    });

    test('逐件配置：RitualPlanItem.reminder 优先于默认，只动这一件', () async {
      final rig = _Rig();
      final tuned = await _addTodo(rig, '买菜');
      final untouched = await _addTodo(rig, '交周报');
      await _clearReminder(rig, untouched);
      final untouchedBefore = await _taskInStore(rig, untouched);

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        RitualPlanItem(
          kind: RitualItemKind.todo,
          id: tuned,
          title: '买菜',
          reminder: <String, dynamic>{'mode': 'atDeadline', 'sound': 'silent'},
        ),
      ]);

      expect(results.single.outcome.ok, isTrue);
      expect(
        (await _taskInStore(rig, tuned))['reminder'],
        equals(<String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'silent',
          'channel': 'notification',
        }),
      );
      expect(await _taskInStore(rig, untouched), equals(untouchedBefore));
    });

    test('超过 3 件 → 整次拒绝、一件都不写', () async {
      final rig = _Rig();
      final ids = await _seedThreeDueTodos(rig);
      final fourth = await _addTodo(rig, '第四件');
      _resetLogs(rig);

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        for (final id in <String>[...ids, fourth]) _todoItem(id, 'x'),
      ]);

      expect(results, hasLength(4));
      for (final result in results) {
        expect(result.outcome.ok, isFalse);
        expect(result.outcome.reason, errRitualTooManyItems);
      }
      _expectNoWrite(rig, reason: '超 3 件整次拒绝');
    });

    test('不存在 / 已完成 / 没有到期日 → 稳定原因码、零写入', () async {
      final rig = _Rig();
      final done = await _addTodo(rig, '浇花');
      expect((await rig.todo.complete(done)).ok, isTrue, reason: '造数：完成');
      final noDue = await _addTodo(rig, '整理桌面', dueISO: '');
      final builder = _builder(rig);
      _resetLogs(rig);

      final missing = await builder.confirmPlan(<RitualPlanItem>[
        _todoItem('nope', 'x'),
      ]);
      final alreadyDone = await builder.confirmPlan(<RitualPlanItem>[
        _todoItem(done, '浇花'),
      ]);
      final noDueResult = await builder.confirmPlan(<RitualPlanItem>[
        _todoItem(noDue, '整理桌面'),
      ]);

      expect(missing.single.outcome.reason, CommandOutcome.reasonNotFound);
      expect(alreadyDone.single.outcome.reason, errAlreadyDone);
      expect(noDueResult.single.outcome.reason, errRitualItemInvalid);
      _expectNoWrite(rig, reason: '拒绝路径都不写库');
    });

    test('非法提醒配置 → 命令层既有回码、零写入', () async {
      final rig = _Rig();
      final id = await _addTodo(rig, '交周报');
      _resetLogs(rig);

      final results = await _builder(rig).confirmPlan(
        <RitualPlanItem>[_todoItem(id, '交周报')],
        reminder: <String, dynamic>{'mode': 'no-such-mode'},
      );

      expect(results.single.outcome.ok, isFalse);
      expect(results.single.outcome.reason, 'reminder_invalid');
      _expectNoWrite(rig);
    });

    test('命令层回码不掩盖：读失败 → read_failed；写失败 → save_failed 且库里不变', () async {
      final rig = _Rig();
      final id = await _addTodo(rig, '交周报');
      await _clearReminder(rig, id);
      final builder = _builder(rig);
      _resetLogs(rig);

      rig.raw.failReadKeys.add(StorageKeys.todo);
      final readFailed = await builder.confirmPlan(<RitualPlanItem>[
        _todoItem(id, '交周报'),
      ]);
      expect(readFailed.single.outcome.reason, CommandOutcome.reasonReadFailed);
      _expectNoWrite(rig, reason: '读失败不写');

      rig.raw.failReadKeys.remove(StorageKeys.todo);
      rig.raw.failWriteKeys.add(StorageKeys.todo);
      final saveFailed = await builder.confirmPlan(<RitualPlanItem>[
        _todoItem(id, '交周报'),
      ]);
      expect(saveFailed.single.outcome.reason, CommandOutcome.reasonSaveFailed);
      expect((await _taskInStore(rig, id))['reminder'], isNull);
    });

    test('命令层未接 → ritual_unavailable、零写入', () async {
      final rig = _Rig(withTodoCommands: false);
      final results = await _builder(rig)
          .confirmPlan(<RitualPlanItem>[_todoItem('any', 'x')]);
      expect(results.single.outcome.reason, errRitualUnavailable);
      _expectNoWrite(rig);
    });

    test('一件失败不回滚其余件（不做跨件事务）', () async {
      final rig = _Rig();
      final id = await _addTodo(rig, '交周报');
      await _clearReminder(rig, id);

      final results = await _builder(rig).confirmPlan(<RitualPlanItem>[
        _todoItem(id, '交周报'),
        _todoItem('nope', '不存在'),
      ]);

      expect(results[0].outcome.ok, isTrue);
      expect(results[1].outcome.reason, CommandOutcome.reasonNotFound);
      expect((await _taskInStore(rig, id))['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      });
    });
  });

  // ── F 顺延 ──────────────────────────────────────────────────────────────
  group('F 顺延（只经 todoCommands.edit）', () {
    test('顺延：dueDate = 次日、deadlineRevision / postponeCount +1、提醒重算', () async {
      final rig = _Rig(planning: const _FixedPlanning());
      final id = await _addTodo(
        rig,
        '交周报',
        dueTime: '18:00',
        reminder: <String, dynamic>{'mode': 'atDeadline'},
      );
      final other = await _addTodo(rig, '买菜');
      final before = await _taskInStore(rig, id);
      final otherBefore = await _taskInStore(rig, other);
      final builder = _builder(rig);
      final zone = const _FixedPlanning().zone();
      final settings = const _FixedPlanning().settings();
      _resetLogs(rig);

      final outcome = await builder.postponeTodo(id);

      expect(outcome.ok, isTrue, reason: outcome.reason);
      final planBefore = rig.todo.planOf(before);
      final planAfter = _planOfOutcome(outcome);
      // 顺延前：截止今天 18:00 已过 → 过点不排。
      expect(planBefore.state, 'unplanned');
      expect(planBefore.basePointEpoch, _epochOf(zone, _today, '18:00'));
      // 顺延后：提醒点跟着落到明天 18:00。
      expect(planAfter.state, 'scheduled');
      expect(planAfter.mode, 'atDeadline');
      expect(planAfter.basePointEpoch, _epochOf(zone, _tomorrow, '18:00'));
      expect(planAfter.deadlineEpoch, _epochOf(zone, _tomorrow, '18:00'));
      // 与直接调用确定性计算层的结果逐字段一致（不另起提醒计算管线）。
      final expected = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: _tomorrow,
          dueTime: '18:00',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
        ),
        settings: settings,
        zone: zone,
        nowMs: _now.millisecondsSinceEpoch,
      );
      expect(_planFields(planAfter), _planFields(expected));

      final task = await _taskInStore(rig, id);
      expect(_taskOfOutcome(outcome), equals(task));
      expect(task['dueISO'], _tomorrow);
      expect(
        task['deadlineRevision'],
        (before['deadlineRevision']! as int) + 1,
      );
      expect(
        todoNormalizePostponeCount(task['postponeCount']),
        todoNormalizePostponeCount(before['postponeCount']) + 1,
      );
      expect(task['dueTime'], before['dueTime']);
      expect(task['reminder'], before['reminder']);
      // 「只改这一条」：其余待办逐字段不变。
      expect(await _taskInStore(rig, other), equals(otherBefore));
      expect(rig.raw.writeLog, <String>[StorageKeys.todo]);
    });

    test('已逾期多日的任务顺延后落到明天（不是到期日 + 1）', () async {
      final rig = _Rig();
      final id = await _addTodo(rig, '还书', dueISO: _threeDaysAgo);

      final outcome = await _builder(rig).postponeTodo(id);

      expect(outcome.ok, isTrue);
      expect((await _taskInStore(rig, id))['dueISO'], _tomorrow);
    });

    test('没注入提醒规划 → 回包里的计划为 none（真实重排由提醒引擎完成）', () async {
      final rig = _Rig();
      final id = await _addTodo(rig, '交周报');

      final outcome = await _builder(rig).postponeTodo(id);

      expect(outcome.ok, isTrue);
      final plan = _planOfOutcome(outcome);
      expect(plan.state, 'none');
      expect(plan.mode, 'none');
    });

    test('拒绝路径：到期日不早于明天 / 没有到期日 / 已完成 / 不存在 → 不写', () async {
      final rig = _Rig();
      final future = await _addTodo(rig, '下周才到期', dueISO: _dayAfter);
      final tomorrow = await _addTodo(rig, '明天到期', dueISO: _tomorrow);
      final noDue = await _addTodo(rig, '整理桌面', dueISO: '');
      final done = await _addTodo(rig, '浇花');
      expect((await rig.todo.complete(done)).ok, isTrue, reason: '造数：完成');
      final builder = _builder(rig);
      _resetLogs(rig);

      final results = <String, CommandOutcome>{
        'nope': await builder.postponeTodo('nope'),
        '': await builder.postponeTodo(''),
        future: await builder.postponeTodo(future),
        tomorrow: await builder.postponeTodo(tomorrow),
        noDue: await builder.postponeTodo(noDue),
        done: await builder.postponeTodo(done),
      };

      expect(results['nope']!.reason, CommandOutcome.reasonNotFound);
      expect(results['']!.reason, CommandOutcome.reasonNotFound);
      expect(results[future]!.reason, errRitualItemInvalid);
      expect(results[tomorrow]!.reason, errRitualItemInvalid);
      expect(results[noDue]!.reason, errRitualItemInvalid);
      expect(results[done]!.reason, errAlreadyDone);
      _expectNoWrite(rig, reason: '拒绝路径都不写库');
    });

    test('命令层回码不掩盖：未接 / 读失败 / 写失败', () async {
      final noCommands = _Rig(withTodoCommands: false);
      final unavailable = await _builder(noCommands).postponeTodo('any');
      expect(unavailable.reason, errRitualUnavailable);

      final rig = _Rig();
      final id = await _addTodo(rig, '交周报');
      final before = await _taskInStore(rig, id);
      final builder = _builder(rig);
      _resetLogs(rig);
      rig.raw.failReadKeys.add(StorageKeys.todo);
      final readFailed = await builder.postponeTodo(id);
      expect(readFailed.reason, CommandOutcome.reasonReadFailed);
      _expectNoWrite(rig, reason: '读失败不写');

      rig.raw.failReadKeys.remove(StorageKeys.todo);
      rig.raw.failWriteKeys.add(StorageKeys.todo);
      final saveFailed = await builder.postponeTodo(id);
      expect(saveFailed.reason, CommandOutcome.reasonSaveFailed);
      expect(await _taskInStore(rig, id), equals(before));
    });
  });

  // ── G 改期 ──────────────────────────────────────────────────────────────
  group('G 改期（只经 scheduleCommands.update）', () {
    test('startDate / endDate 各 +1、时刻不变、linkedTodoId 待办不动；其余事件不变', () async {
      final rig = _Rig();
      final todoId = await _addTodo(rig, '带医保卡');
      final todoBefore = await _taskInStore(rig, todoId);
      final other = await _addEvent(
        rig,
        '晨跑',
        startTime: '07:00',
        endTime: '07:30',
      );
      final otherBefore = await _eventInStore(rig, other);
      final eventId = await _addEvent(
        rig,
        '牙医',
        startTime: '14:00',
        endDate: _tomorrow,
        endTime: '15:00',
      );
      final linked = await rig.schedule.update(eventId, linkedTodoId: todoId);
      expect(linked.ok, isTrue, reason: '造数：关联待办');
      _resetLogs(rig);

      final outcome = await _builder(rig).rescheduleSchedule(eventId);

      expect(outcome.ok, isTrue, reason: outcome.reason);
      final event = await _eventInStore(rig, eventId);
      expect(event.startDate, _tomorrow);
      expect(event.endDate, _dayAfter);
      expect(event.startTime, '14:00');
      expect(event.endTime, '15:00');
      expect(event.linkedTodoId, todoId);
      expect(event.title, '牙医');
      // 回包即 update 的结果形状。
      final returned =
          (outcome.data! as Map<String, dynamic>)['event']!
              as Map<String, dynamic>;
      expect(returned['startDate'], _tomorrow);
      // 「关联待办不同步改期」：待办逐字段不变。
      expect(await _taskInStore(rig, todoId), equals(todoBefore));
      // 其余事件不变。
      expect((await _eventInStore(rig, other)).toMap(), otherBefore.toMap());
      expect(rig.raw.writeLog, <String>[StorageKeys.schedule]);
    });

    test('全天单日事件（没有结束日）→ 只把 startDate 挪到明天', () async {
      final rig = _Rig();
      final eventId = await _addEvent(rig, '休假');

      final outcome = await _builder(rig).rescheduleSchedule(eventId);

      expect(outcome.ok, isTrue);
      final event = await _eventInStore(rig, eventId);
      expect(event.startDate, _tomorrow);
      expect(event.endDate, isNull);
      expect(event.startTime, isNull);
      expect(event.endTime, isNull);
    });

    test('重复日程 → 系列起点 +1 天，重复规则与时刻不变', () async {
      final rig = _Rig();
      final eventId = await _addEvent(
        rig,
        '每日站会',
        startTime: '11:00',
        endTime: '11:15',
        repeat: 'daily',
      );

      final outcome = await _builder(rig).rescheduleSchedule(eventId);

      expect(outcome.ok, isTrue);
      final event = await _eventInStore(rig, eventId);
      expect(event.startDate, _tomorrow);
      expect(event.repeat, 'daily');
      expect(event.startTime, '11:00');
      expect(event.endTime, '11:15');
    });

    test('拒绝路径：不存在 / 空 id / 命令层未接 → 不写', () async {
      final rig = _Rig();
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:00');
      final builder = _builder(rig);
      _resetLogs(rig);

      expect(
        (await builder.rescheduleSchedule('nope')).reason,
        CommandOutcome.reasonNotFound,
      );
      expect(
        (await builder.rescheduleSchedule('')).reason,
        CommandOutcome.reasonNotFound,
      );
      _expectNoWrite(rig);

      final noCommands = _Rig(withScheduleCommands: false);
      expect(
        (await _builder(noCommands).rescheduleSchedule('any')).reason,
        errRitualUnavailable,
      );
    });

    test('命令层回码不掩盖：读失败 → read_failed；写失败 → save_failed 且库里不变', () async {
      final rig = _Rig();
      final eventId = await _addEvent(rig, '晨会', startTime: '09:00');
      final before = await _eventInStore(rig, eventId);
      final builder = _builder(rig);
      _resetLogs(rig);

      rig.raw.failReadKeys.add(StorageKeys.schedule);
      final readFailed = await builder.rescheduleSchedule(eventId);
      expect(readFailed.reason, CommandOutcome.reasonReadFailed);
      _expectNoWrite(rig, reason: '读失败不写');

      rig.raw.failReadKeys.remove(StorageKeys.schedule);
      rig.raw.failWriteKeys.add(StorageKeys.schedule);
      final saveFailed = await builder.rescheduleSchedule(eventId);
      expect(saveFailed.reason, CommandOutcome.reasonSaveFailed);
      expect((await _eventInStore(rig, eventId)).toMap(), before.toMap());
    });
  });

  // ── H 卡片 ──────────────────────────────────────────────────────────────
  group('H 卡片（CardModule.ritual）', () {
    test('CardModule 新增 ritual：共 12 个值', () {
      expect(CardModule.values, hasLength(12));
      expect(CardModule.values, contains(CardModule.ritual));
    });

    test('result_card.dart 两处 switch 都补了分支（每个模块值各出现 2 次）', () {
      final source = _codeOf(_readLib('chat/widgets/result_card.dart'));
      final switches = 'switch (module) {'.allMatches(source).length;
      expect(switches, 2, reason: '_moduleName / _moduleIcon');
      for (final value in CardModule.values) {
        expect(
          'case CardModule.${value.name}:'.allMatches(source).length,
          2,
          reason: 'CardModule.${value.name} 在两处 switch 各一支',
        );
      }
    });

    test('晨间卡：待确认 + 推荐 3 件 + 「确认今日计划」（payload 只带待办 id）', () async {
      final rig = _Rig();
      final tiers = await _seedThreeTiers(rig);
      await _addEvent(rig, '晨会', startTime: '09:00', endTime: '10:00');
      await _addHabit(rig, '背单词');

      final ritual = await _builder(rig).build(DailyRitualPhase.morning);
      final card = dailyRitualCard(ritual);

      expect(card.kind, CardKind.query);
      expect(card.module, CardModule.ritual);
      expect(card.summary, ritual.title);
      expect(card.status, ToolStatus.confirmPending);
      expect(card.statusLabel, '待确认');
      expect(card.supportsRecordActions, isFalse);
      expect(
        card.fields.map((CardField field) => field.label).toList(),
        <String>[
          '第 1 件',
          '第 2 件',
          '第 3 件',
          '第 1 件提醒',
          '第 2 件提醒',
          '第 3 件提醒',
          '空闲怎么算',
        ],
      );
      expect(
        card.fields.map((CardField field) => field.value).toList(),
        <String>[
          '还书',
          '交周报',
          '买菜',
          '提前 10 分钟',
          '提前 10 分钟',
          '提前 10 分钟',
          '日程占用 1.0 小时 · 待办预估 1.0 小时',
        ],
      );
      expect(
        card.actions.map((CardAction action) => action.id).toList(),
        <String>[ritualConfirmActionId, ritualOpenPlanActionId],
      );
      expect(card.actions[0].label, '确认今日计划');
      expect(card.actions[0].payload, <String, Object>{
        ritualTodoIdsPayloadKey: <String>[
          tiers.overdue,
          tiers.timed,
          tiers.plain,
        ],
      });
      expect(card.actions[1].label, '查看今日规划');
      expect(
        card.disclosures.map((CardDisclosure line) => line.text).toList(),
        <String>[DailyRitualCopy.morningNote],
      );

      // 历史快照：模块名可往返；未确认的草稿进历史后按「已关闭」呈现，动作不还原。
      final snapshot = card.historySnapshot();
      expect(snapshot.module, CardModule.ritual);
      expect(snapshot.status, ToolStatus.cancelled);
      expect(snapshot.statusLabel, '应用重启后已关闭');
      expect(snapshot.actions, isEmpty);
    });

    test('晚间卡：已汇总 + 三句话 + 逐条未完成项；只有「查看今日规划」一个动作', () async {
      final rig = _Rig();
      await _addTodo(rig, '交周报');
      await rig.services.weight.add(
        const WeightEntry(id: '', grams: 65000, dateKey: _today),
      );

      final ritual = await _builder(rig).build(DailyRitualPhase.evening);
      final card = dailyRitualCard(ritual);

      expect(card.kind, CardKind.query);
      expect(card.module, CardModule.ritual);
      expect(card.summary, ritual.title);
      expect(card.status, ToolStatus.ok);
      expect(card.statusLabel, '已汇总');
      expect(card.fields, isEmpty);
      expect(
        card.actions.map((CardAction action) => action.id).toList(),
        <String>[ritualOpenPlanActionId],
      );
      expect(
        card.disclosures.map((CardDisclosure line) => line.text).toList(),
        <String>[
          '今日体重 65.0公斤',
          '今天还没有支出记录',
          '今天没有要打卡的习惯',
          '「交周报」',
          DailyRitualCopy.eveningNote,
        ],
      );

      // 历史快照：模块与事实行可往返，动作不还原（多出的末行是卡片层的历史说明）。
      final snapshot = card.historySnapshot();
      expect(snapshot.module, CardModule.ritual);
      expect(snapshot.actions, isEmpty);
      final snapshotTexts = snapshot.disclosures
          .map((CardDisclosure line) => line.text)
          .toList();
      expect(
        snapshotTexts.take(card.disclosures.length).toList(),
        card.disclosures.map((CardDisclosure line) => line.text).toList(),
      );
      expect(snapshotTexts, hasLength(card.disclosures.length + 1));
    });

    group('渲染', () {
      late DailyRitual morningRitual;
      late CardPayload morningCard;
      late DailyRitual eveningRitual;
      late CardPayload eveningCard;

      setUp(() async {
        final rig = _Rig();
        await _seedThreeTiers(rig);
        morningRitual = await _builder(rig).build(DailyRitualPhase.morning);
        morningCard = dailyRitualCard(morningRitual);
        await _addTodo(rig, '复盘');
        eveningRitual = await _builder(rig).build(DailyRitualPhase.evening);
        eveningCard = dailyRitualCard(eveningRitual);
      });

      testWidgets('晨间卡：模块名「规划」/ 图标 sun / 松绿徽章 / 待确认 / 两个动作', (tester) async {
        await _pumpCard(tester, morningCard);

        expect(tester.takeException(), isNull);
        expect(find.text('规划'), findsOneWidget, reason: '_moduleName 分支');
        final badge = _brandBadge(PineTokens.light);
        expect(badge, findsOneWidget, reason: '使用松绿手帐徽章');
        expect(
          _badgeIconName(tester, badge),
          'sun',
          reason: '_moduleIcon(ritual)',
        );
        expect(find.text(morningRitual.title), findsOneWidget);
        expect(find.text('待确认'), findsOneWidget);
        expect(find.text('第 1 件'), findsOneWidget);
        expect(find.text('还书'), findsOneWidget);
        expect(find.text(DailyRitualCopy.morningNote), findsOneWidget);
        expect(find.text('确认今日计划'), findsOneWidget);
        expect(find.text('查看今日规划'), findsOneWidget);
        // 通用字段区首屏 ≤3 行：满 3 件时「空闲怎么算」在展开按钮之后。
        expect(find.text('空闲怎么算'), findsNothing);
      });

      testWidgets('晚间卡：同一套模块名 / 图标 / 徽章；没有「确认今日计划」', (tester) async {
        await _pumpCard(tester, eveningCard);

        expect(tester.takeException(), isNull);
        expect(find.text('规划'), findsOneWidget);
        final badge = _brandBadge(PineTokens.light);
        expect(badge, findsOneWidget, reason: '使用松绿手帐徽章');
        expect(
          _badgeIconName(tester, badge),
          'sun',
          reason: '_moduleIcon(ritual)',
        );
        expect(find.text(eveningRitual.title), findsOneWidget);
        expect(find.text('已汇总'), findsOneWidget);
        expect(find.text('今天还没有支出记录'), findsOneWidget);
        expect(find.text(DailyRitualCopy.eveningNote), findsOneWidget);
        expect(find.text('查看今日规划'), findsOneWidget);
        expect(find.text('确认今日计划'), findsNothing);
      });
    });
  });

  // ── I 分层与「不另起管线」 ──────────────────────────────────────────────
  group('I 分层与「不另起管线」（源码扫描）', () {
    test('不 import settings 层与界面层（settings_store 已 import 简报层，反向成环）', () {
      final directives = _readLib('agent/daily_ritual.dart')
          .split('\n')
          .map((String line) => line.trimLeft())
          .where((String line) => line.startsWith('import '));
      expect(directives, isNotEmpty);
      for (final line in directives) {
        expect(line, isNot(contains('/settings/')));
        expect(line, isNot(contains('/chat/')));
        expect(line, isNot(contains('/today/')));
        expect(line, isNot(contains('package:flutter')));
      }
    });

    test('零网络、不调 LLM（PRO-AC-15）', () {
      final source = _codeOf(_readLib('agent/daily_ritual.dart'));
      for (final forbidden in <String>[
        'HttpClient',
        'Socket',
        'LLMClient',
        'llm_client',
        'dart:io',
        'dart:html',
      ]) {
        expect(source, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('不发通知、不碰 store 写口：不含任何通知发布通道与 mutate / rawStore', () {
      final source = _codeOf(_readLib('agent/daily_ritual.dart'));
      for (final forbidden in <String>[
        'notification_service',
        'notify_gateway',
        'NotificationService',
        'NotifyGateway',
        'local_notifications',
        'showNotification',
        '.mutate(',
        'rawStore',
      ]) {
        expect(source, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('不另起提醒计算管线：聚合层不直接调 planTodoReminder（经命令层 planOf）', () {
      final source = _codeOf(_readLib('agent/daily_ritual.dart'));
      expect(source, isNot(contains('planTodoReminder(')));
      expect(source, isNot(contains('reminder_planner.dart')));
    });

    test('写入口只有三个命令层调用：edit ×1、update ×2、setReminder ×1', () {
      final source = _codeOf(_readLib('agent/daily_ritual.dart'));
      expect('commands.edit('.allMatches(source).length, 1);
      expect('commands.update('.allMatches(source).length, 2);
      expect('commands.setReminder('.allMatches(source).length, 1);
    });
  });
}
