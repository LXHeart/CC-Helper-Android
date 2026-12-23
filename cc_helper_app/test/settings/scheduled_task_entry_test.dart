// ============================================================================
// test/settings/scheduled_task_entry_test.dart —— 定时任务中心页与双入口
//   （PA-2B 步骤 8 · 工单 §4 测试行 8）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 8（:110）、§4 测试行 8（:135）、§5 纪律 #3 / #4、§7 验收 #2 / #5 / #6；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §3.3 :581-586（列表排序 / 暂停置底 / 行上展示 / 编辑三项 / 删除
//     确认门）、§3.5 :598-604（恢复补跑询问）、§6 :629（删除文案）、§9-C7 :680。
//
// 【覆盖】
//   A  设置页出现「定时任务」组与「定时任务中心」入口行（行值 = 任务数、
//      问号含「关机 / 强停后到点不执行」），点行进入中心页；
//   B  中心页按 nextRunAt 升序、暂停置底；行上有失败原因原文与「暂停期间
//      错过 N 次」；页脚有系统边界文案；
//   C  删除走界面确认门：未确认不删；确认后删除且文案含「历史执行结果随
//      任务删除」；
//   D  中心页直点「恢复」弹窗问一次是否补跑：确认 → 补跑恰一次（一条通知，
//      执行结果写回）；取消 → 不补跑（零通知、只保留错过计数）；
//   E  编辑只开放标题 / 触发规则 / 提醒内容三项：改触发规则后下次执行重算；
//      不提供状态 / 动作类型控件；create_todo 任务不开放「提醒内容」输入；
//   F  编辑暂停中的任务保留 updatedAt 与已消费水位（错过回算的区间起点不丢）。
//
// 【PA-2B 评审修订追加】
//   G  T5：读失败（损坏档）→ 中心页如实显示读不出来 + 重试，不说成「还没有
//      定时任务」；设置页入口行不显示计数。
//   H  T5：没有任务 → 空态文案；数据层没接上 → 如实说「数据层还没接上」。
//   I  T5：行内「暂停」→ 状态改暂停、暂停前没执行的到期点当场记成错过（C4）；
//      行内「手动执行」→ 真发一条提醒、写回执行结果、提示语与工具卡同口径（C3）。
//   J  C2 / C5：已执行完 / 已过期的一次性任务写终态、不给「暂停」、排在生效中
//      之后暂停之前；生效中的「下次执行」带一句不保证准点；页脚有准点说明。
//
// ⚠️ 本步不运行测试（流程统一串行执行）。时钟 / 时区 / 引擎全部注入：
//    「现在」= 固定偏移 +08 的 2026-12-14（周一）08:00，读侧投影与引擎
//    同一套 offset，断言值不随本机时区漂移。
// ============================================================================

import 'package:cc_helper_app/agent/commands/scheduled_task_commands.dart'
    show ScheduledTaskCommands;
import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart'
    show FixedOffsetTaskZone;
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart'
    show FixedOffsetZone;
import 'package:cc_helper_app/notify/scheduled_task_engine.dart'
    show
        ScheduledTaskEngine,
        ScheduledTaskEngineDeps,
        kScheduledTaskTimingNote,
        kScheduledTaskTimingShort,
        scheduledTaskAlertItemId;
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show buildTodoReminderSettings;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show StorageSession, storageSessionProvider;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/today/scheduled_task_center_page.dart'
    show
        ScheduledTaskCenterPage,
        kScheduledTaskCenterBoundaryNote,
        kScheduledTaskCenterFooterNote,
        kScheduledTaskDeleteConfirmHistoryLine,
        scheduledTaskCommandsProvider;
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

// ---------------------------------------------------------------------------
// 夹具：固定时钟 / 时区
// ---------------------------------------------------------------------------

/// 注入时区的偏移（分钟；+08）。读侧投影与引擎共用这一套。
const int _zoneOffsetMinutes = 8 * 60;

/// 「现在」= 固定偏移 +08 的 2026-12-14（周一）08:00（epoch 毫秒）。
final int _nowMs = _msOf(2026, 12, 14, 8, 0);

/// 固定偏移 +08 下的墙钟 → epoch 毫秒。
int _msOf(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute).millisecondsSinceEpoch -
    _zoneOffsetMinutes * 60000;

/// 造一条任务（默认「每天某时刻」的生效中提醒）。
ScheduledTaskRecord _record({
  required String id,
  required String title,
  required String time,
  String repeat = scheduledTaskRepeatDaily,
  int? weekday,
  String actionKind = scheduledTaskActionRemind,
  Map<String, dynamic>? action,
  String status = scheduledTaskStatusActive,
  int? createdAt,
  int? updatedAt,
  int? lastRunAt,
  int? consumedThrough,
  String? lastResult,
  String? lastError,
  int missedCount = 0,
}) {
  final created = createdAt ?? _msOf(2026, 12, 10, 8, 0);
  return ScheduledTaskRecord(
    id: id,
    title: title,
    trigger: ScheduledTaskTrigger(repeat: repeat, time: time, weekday: weekday),
    actionKind: actionKind,
    action: action ?? const <String, dynamic>{},
    status: status,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    lastRunAt: lastRunAt,
    consumedThrough: consumedThrough,
    lastResult: lastResult,
    lastError: lastError,
    missedCount: missedCount,
  );
}

/// 造数：4 条任务（两条生效中、一条自动建待办、一条暂停且有错过）。
///
/// · st_a 交物业费：每天 09:00，上次执行失败（原因原文「提醒写盘失败」）；
/// · st_b 倒垃圾：每天 08:30，没执行过；
/// · st_c 每日记账：每天 08:00，暂停（暂停时刻 12-13 07:00），错过 2 次；
/// · st_d 交水费：每天 07:00，到点自动建待办（动作内容不在可编辑三项里）。
Future<StorageSession> _seedSession({
  FakeRawStore? rawStore,
  List<ScheduledTaskRecord>? records,
  bool write = true,
}) async {
  final raw = rawStore ?? FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    ),
  );
  await session.load();
  // `write: false` = 只为「读失败」这类前置盘面造 session（不覆盖已铺的内容）。
  if (!write) return session;
  final seeded =
      records ??
      <ScheduledTaskRecord>[
        _record(
          id: 'st_a',
          title: '交物业费',
          time: '09:00',
          createdAt: _msOf(2026, 12, 10, 9, 0),
          lastRunAt: _msOf(2026, 12, 13, 9, 0),
          lastResult: scheduledTaskResultFailed,
          lastError: '提醒写盘失败',
        ),
        _record(
          id: 'st_b',
          title: '倒垃圾',
          time: '08:30',
          createdAt: _msOf(2026, 12, 10, 8, 30),
        ),
        _record(
          id: 'st_c',
          title: '每日记账',
          time: '08:00',
          status: scheduledTaskStatusPaused,
          createdAt: _msOf(2026, 12, 10, 8, 0),
          updatedAt: _msOf(2026, 12, 13, 7, 0),
          lastRunAt: _msOf(2026, 12, 12, 8, 0),
          lastResult: scheduledTaskResultMissed,
          missedCount: 2,
        ),
        _record(
          id: 'st_d',
          title: '交水费',
          time: '07:00',
          actionKind: scheduledTaskActionCreateTodo,
          action: <String, dynamic>{'title': '交水费'},
          createdAt: _msOf(2026, 12, 10, 7, 0),
        ),
      ];
  final written = await session.service.scheduledTaskStore.mutate(
    (List<ScheduledTaskRecord> tasks) => <ScheduledTaskRecord>[
      ...tasks,
      ...seeded,
    ],
  );
  if (written['ok'] != true) {
    throw StateError('造数失败：${written['reason']}');
  }
  return session;
}

class _Harness {
  _Harness({
    required this.container,
    required this.session,
    required this.gateway,
    required this.raw,
  });

  final ProviderContainer container;
  final StorageSession session;
  final FakeNotifyGateway gateway;
  final FakeRawStore raw;
}

/// 装配一套可查库的容器（命令层 + 引擎全部注入固定时钟 / 时区）。
///
/// [records] 为 null = 用默认的 4 条造数；传空列表 = 空表（不写盘）。
/// [write] = false 时不写任务表（只用于「读失败」这类已铺好盘面的场景）。
/// [dataLayerMissing] = true 时命令层 Provider 注入 null（模拟服务包没接该域）。
Future<_Harness> _harness(
  WidgetTester tester, {
  FakeRawStore? rawStore,
  List<ScheduledTaskRecord>? records,
  bool write = true,
  bool dataLayerMissing = false,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final raw = rawStore ?? FakeRawStore();
  final session = await _seedSession(
    rawStore: raw,
    records: records,
    write: write,
  );
  final gateway = FakeNotifyGateway();
  final engine = ScheduledTaskEngine(
    ScheduledTaskEngineDeps(
      store: session.service.scheduledTaskStore,
      gateway: gateway,
      settings: () => buildTodoReminderSettings(null),
      zone: const FixedOffsetZone(offsetMinutes: _zoneOffsetMinutes),
      nowMs: () => _nowMs,
    ),
  );
  final commands = ScheduledTaskCommands(
    session.service.scheduledTaskStore,
    engine: engine,
    zone: const FixedOffsetTaskZone(offsetMinutes: _zoneOffsetMinutes),
    nowMs: () => _nowMs,
  );
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
      // 中心页 / 设置页入口 / 今日页入口共用这一个命令层（单测注入）。
      // `dataLayerMissing` = 这个服务包没接定时任务域（页面要如实说没接上）。
      dataLayerMissing
          ? scheduledTaskCommandsProvider.overrideWithValue(null)
          : scheduledTaskCommandsProvider.overrideWithValue(commands),
    ],
  );
  addTearDown(container.dispose);
  return _Harness(
    container: container,
    session: session,
    gateway: gateway,
    raw: raw,
  );
}

Future<void> _mountCenter(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const ScheduledTaskCenterPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _mountSettings(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<List<ScheduledTaskRecord>> _tasksOf(StorageSession session) async =>
    (await session.service.scheduledTaskStore.loadState()).tasks;

ScheduledTaskRecord _taskById(List<ScheduledTaskRecord> tasks, String id) =>
    tasks.singleWhere((ScheduledTaskRecord task) => task.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('设置页有「定时任务」组与中心入口行，点行进入中心页', (tester) async {
    final harness = await _harness(tester);
    await _mountSettings(tester, harness.container);

    // 组标题（「定时任务」组紧随「智能助手」；组数 / 组序的既有钉子已随
    // 本批更新为 13 组，见 settings_widget_gallery_entry_test.dart）。
    expect(find.text('定时任务'), findsOneWidget);

    // 入口行只显示标题与计数，点问号后才有执行说明。
    final rowFinder = find.ancestor(
      of: find.text('定时任务中心'),
      matching: find.byType(SettingsRow),
    );
    expect(rowFinder, findsOneWidget);
    final row = tester.widget<SettingsRow>(rowFinder);
    expect(row.valueText, '4 条', reason: '右值 = 任务总数（读失败时不显示计数）');
    expect(row.description, isNull);
    expect(find.textContaining(kScheduledTaskTimingNote), findsNothing);
    expect(find.textContaining(kScheduledTaskCenterBoundaryNote), findsNothing);
    final help = find.byTooltip('定时任务说明');
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.textContaining(kScheduledTaskTimingNote), findsOneWidget);
    expect(
      find.textContaining(kScheduledTaskCenterBoundaryNote),
      findsOneWidget,
    );
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.scrollUntilVisible(
      find.text('定时任务中心'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('定时任务中心'));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduledTaskCenterPage), findsOneWidget);
    expect(find.text('倒垃圾'), findsOneWidget, reason: '中心页进入后能看到任务行');
  });

  testWidgets('中心页按 nextRunAt 升序、暂停置底；行上有失败原文与错过计数', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    double topOf(String id) => tester
        .getTopLeft(find.byKey(ValueKey<String>('scheduled-task-row-$id')))
        .dy;
    // 生效中按下次执行升序：st_b（今天 08:30）→ st_a（今天 09:00）→
    // st_d（明天 07:00，今天 07:00 已过）；暂停的 st_c 置底（虽然它的
    // 下次时间 08:00 最早）。
    expect(topOf('st_b') < topOf('st_a'), isTrue, reason: '按 nextRunAt 升序');
    expect(topOf('st_a') < topOf('st_d'), isTrue, reason: '按 nextRunAt 升序');
    expect(topOf('st_d') < topOf('st_c'), isTrue, reason: '暂停的任务置底');

    // 生效中的行在「下次执行」后面带一句不保证准点（评审 C5：与工具卡同一份
    // 常量，不在这里另写一套说法）。
    expect(
      find.text('下次执行 2026-12-14 08:30$kScheduledTaskTimingShort'),
      findsOneWidget,
      reason: 'st_b 今天 08:30',
    );
    expect(
      find.text('下次执行 2026-12-14 09:00$kScheduledTaskTimingShort'),
      findsOneWidget,
      reason: 'st_a 今天 09:00',
    );
    expect(
      find.text('下次执行 2026-12-15 07:00$kScheduledTaskTimingShort'),
      findsOneWidget,
      reason: 'st_d 今天 07:00 已过 → 明天 07:00（不挪日期、不伪造今天）',
    );
    expect(
      find.text('下次执行 2026-12-15 08:00（已暂停）'),
      findsOneWidget,
      reason:
          '暂停时仍展示暂停前算出的下次时间（今天 08:00 恰在 now，'
          '严格晚于 now 的下一个点是明天 08:00），并标「已暂停」',
    );

    // 失败原因原文（不吞细节）。
    expect(find.text('上次执行失败：提醒写盘失败'), findsOneWidget);
    // 暂停期间错过次数（不靠颜色表意）。
    expect(find.text('暂停期间错过 2 次'), findsOneWidget);
    // 没执行过不伪装成功。
    expect(find.text('还没执行过'), findsWidgets);
    // 系统边界文案 + 执行记录表未建的事实。
    expect(
      find.text(kScheduledTaskCenterBoundaryNote),
      findsOneWidget,
      reason: '「关机 / 强停后到点不执行」的系统边界如实写进页面',
    );
    expect(
      find.textContaining('关机 / 强停后到点不执行'),
      findsWidgets,
      reason: '工单点名的那句系统边界文案在场（不当成 bug）',
    );
    expect(find.text(kScheduledTaskCenterFooterNote), findsOneWidget);
    // 不保证准点的那句写在页脚（评审 C5：到点后要等打开应用 / 后台扫描）。
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-timing-note')),
      findsOneWidget,
      reason: '页脚有「不保证准点」的完整说明（与工具卡同一份常量）',
    );
    expect(find.text(kScheduledTaskTimingNote), findsOneWidget);
  });

  testWidgets('删除：未确认不删；确认后删除且文案含「删除后将无法查看这条任务的最近一次执行结果」', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-delete-st_a')),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('删除后将无法查看这条任务的最近一次执行结果'),
      findsOneWidget,
      reason: '删除确认文案明示历史执行结果无处可查（设计 §6 :629）',
    );
    expect(find.text(kScheduledTaskDeleteConfirmHistoryLine), findsOneWidget);

    // ① 未确认（取消）→ 不删。
    await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
    await tester.pumpAndSettle();
    var tasks = await _tasksOf(harness.session);
    expect(
      tasks.any((ScheduledTaskRecord task) => task.id == 'st_a'),
      isTrue,
      reason: '取消确认不删任务',
    );

    // ② 再点删除 → 确认 → 删除。
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-delete-st_a')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scheduled-task-delete-confirm')));
    await tester.pumpAndSettle();
    tasks = await _tasksOf(harness.session);
    expect(
      tasks.any((ScheduledTaskRecord task) => task.id == 'st_a'),
      isFalse,
      reason: '确认后删除',
    );
    expect(find.text('已删除「交物业费」。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-row-st_a')),
      findsNothing,
    );
  });

  testWidgets('中心页直点「恢复」先问一次补跑：确认 → 恰补跑一次并写回结果', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-resume-st_c')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('恢复后要补跑错过的那一次吗？'),
      findsOneWidget,
      reason: '恢复前弹窗恰问一次是否需要补跑',
    );
    expect(find.textContaining('暂停期间错过 2 次'), findsWidgets);

    await tester.tap(find.byKey(const Key('scheduled-task-catchup-confirm')));
    await tester.pumpAndSettle();

    expect(
      harness.gateway.shown,
      hasLength(1),
      reason: '确认补跑 → 按原动作补跑恰一次（一条通知）',
    );
    final task = _taskById(await _tasksOf(harness.session), 'st_c');
    expect(task.status, scheduledTaskStatusActive, reason: '恢复为生效中');
    expect(task.lastResult, scheduledTaskResultSuccess, reason: '补跑结果写回');
    expect(task.lastRunAt, _nowMs, reason: '补跑的执行点 = 最近一次错过');
    expect(task.missedCount, 2, reason: '错过计数保留');
    expect(find.text('恢复后要补跑错过的那一次吗？'), findsNothing);
  });

  for (final back in [false, true]) {
    testWidgets('恢复时退出弹窗保持暂停，系统返回=$back', (tester) async {
      final harness = await _harness(tester);
      await _mountCenter(tester, harness.container);
      final before = _taskById(await _tasksOf(harness.session), 'st_c');
      await tester.tap(find.byKey(const Key('scheduled-task-resume-st_c')));
      await tester.pumpAndSettle();
      if (back) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.text('取消'));
      }
      await tester.pumpAndSettle();
      final after = _taskById(await _tasksOf(harness.session), 'st_c');
      expect(after.status, scheduledTaskStatusPaused);
      expect(after.updatedAt, before.updatedAt);
      expect(harness.gateway.shown, isEmpty);
    });
  }

  testWidgets('中心页跳过后恢复：零通知、只保留错过计数', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-resume-st_c')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scheduled-task-catchup-skip')));
    await tester.pumpAndSettle();

    expect(harness.gateway.shown, isEmpty, reason: '不补跑 → 不发提醒（与对话内确认卡路径分开断言）');
    final task = _taskById(await _tasksOf(harness.session), 'st_c');
    expect(task.status, scheduledTaskStatusActive, reason: '仍然恢复');
    expect(task.lastResult, scheduledTaskResultMissed, reason: '不补跑只保留错过记录');
    expect(task.missedCount, 2);
    expect(
      task.lastRunAt,
      _msOf(2026, 12, 12, 8, 0),
      reason: '不补跑不改 lastRunAt',
    );
  });

  testWidgets('编辑已启用任务：改标题 / 时间 / 星期后下次执行重算，执行结果不被清空', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-st_a')),
    );
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.byKey(
          const ValueKey<String>('scheduled-task-edit-title'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.byKey(
          const ValueKey<String>('scheduled-task-edit-repeat-daily'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.byKey(
          const ValueKey<String>('scheduled-task-edit-remind-title'),
        ),
      ),
      findsOneWidget,
      reason: 'remind 任务开放「提醒内容」',
    );
    expect(
      find.descendant(of: dialog, matching: find.byType(Switch)),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('scheduled-task-kind-create_todo')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey<String>('scheduled-task-edit-title')),
      '交物业费（改）',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('scheduled-task-edit-time')),
      '10:00',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-repeat-weekly')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-weekday-3')),
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('scheduled-task-edit-remind-body')),
      '别忘了带缴费单',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-save')),
    );
    await tester.pumpAndSettle();

    final task = _taskById(await _tasksOf(harness.session), 'st_a');
    expect(task.title, '交物业费（改）');
    expect(task.trigger.repeat, scheduledTaskRepeatWeekly);
    expect(task.trigger.weekday, 3);
    expect(task.trigger.time, '10:00');
    expect(task.action['body'], '别忘了带缴费单');
    expect(task.lastResult, scheduledTaskResultFailed, reason: '编辑不动执行结果字段');
    expect(task.lastError, '提醒写盘失败');
    // 下次执行按新触发规则现算（12-14 是周一 → 周三 12-16 10:00）。
    expect(
      find.text('下次执行 2026-12-16 10:00$kScheduledTaskTimingShort'),
      findsOneWidget,
      reason: '改触发规则后 nextRunAt 读侧重算',
    );
    expect(find.text('交物业费（改）'), findsOneWidget);
  });

  testWidgets('建待办使用独立的标题和备注输入框', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-st_d')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('scheduled-task-edit-todo-title')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('scheduled-task-edit-todo-body')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-edit-remind-title')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-edit-remind-body')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-cancel')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('编辑暂停中的任务保留 updatedAt 与已消费水位（错过区间起点不丢）', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-st_c')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('scheduled-task-edit-title')),
      '每日记账（改）',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-edit-save')),
    );
    await tester.pumpAndSettle();

    final task = _taskById(await _tasksOf(harness.session), 'st_c');
    expect(task.title, '每日记账（改）');
    expect(task.status, scheduledTaskStatusPaused, reason: '编辑不改状态');
    expect(
      task.updatedAt,
      _msOf(2026, 12, 13, 7, 0),
      reason: 'revision 保留（编辑暂停任务不得抬 updatedAt）',
    );
    // 评审 C4：错过区间起点是「已消费水位」，与 revision 拆开后编辑也不得抬它。
    expect(
      task.consumedThroughMs,
      _msOf(2026, 12, 13, 7, 0),
      reason: '老形状记录按 max(lastRunAt ?? createdAt, updatedAt) 回退；编辑不动水位',
    );
    expect(task.missedCount, 2);
  });

  // ── G（评审 T5 / C5）：读失败 ─────────────────────────────────────────────

  testWidgets('读失败：如实说读不出来并可重试，不说成「还没有定时任务」', (tester) async {
    const broken = '{这不是合法的定时任务 JSON';
    final raw = FakeRawStore();
    raw.seed(StorageKeys.scheduledTasks, broken);
    final harness = await _harness(tester, rawStore: raw, write: false);
    await _mountCenter(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('scheduled-task-read-failure')),
      findsOneWidget,
      reason: '读失败要有独立读态（不是空态）',
    );
    expect(find.textContaining('读不出来'), findsOneWidget);
    expect(
      find.textContaining('corrupted'),
      findsOneWidget,
      reason: '读态原样贴出来，不吞细节',
    );
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('还没有定时任务'), findsNothing, reason: '读失败不伪装成「没有任务」');

    // 重试仍读失败（盘上还是坏档）→ 仍如实显示，且不清空 / 不覆盖坏档。
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-read-failure')),
      findsOneWidget,
    );
    expect(
      raw.disk[StorageKeys.scheduledTasks],
      broken,
      reason: '读失败不改盘（不把坏档覆盖成空表）',
    );

    // 设置页入口行不显示计数（读不出来 ≠ 0 条）。
    await _mountSettings(tester, harness.container);
    final row = tester.widget<SettingsRow>(
      find.ancestor(
        of: find.text('定时任务中心'),
        matching: find.byType(SettingsRow),
      ),
    );
    expect(row.valueText, isNull, reason: '读失败时入口行不显示任务数');
  });

  // ── H（评审 T5）：空态 / 数据层没接上 ────────────────────────────────────

  testWidgets('没有任务：中心页空态，设置页入口行显示 0 条', (tester) async {
    final harness = await _harness(
      tester,
      records: const <ScheduledTaskRecord>[],
    );
    await _mountCenter(tester, harness.container);

    expect(find.text('还没有定时任务'), findsOneWidget);
    expect(find.textContaining('在对话里说'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-read-failure')),
      findsNothing,
      reason: '空表不是读失败',
    );

    await _mountSettings(tester, harness.container);
    final row = tester.widget<SettingsRow>(
      find.ancestor(
        of: find.text('定时任务中心'),
        matching: find.byType(SettingsRow),
      ),
    );
    expect(row.valueText, '0 条');
  });

  testWidgets('数据层没接上：如实说没接上，不说成没有任务', (tester) async {
    final harness = await _harness(tester, dataLayerMissing: true);
    await _mountCenter(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('scheduled-task-data-layer-missing')),
      findsOneWidget,
    );
    expect(find.textContaining('数据层还没接上'), findsOneWidget);
    expect(find.text('还没有定时任务'), findsNothing);

    await _mountSettings(tester, harness.container);
    final row = tester.widget<SettingsRow>(
      find.ancestor(
        of: find.text('定时任务中心'),
        matching: find.byType(SettingsRow),
      ),
    );
    expect(row.valueText, isNull, reason: '数据层没接上时入口行不显示任务数');
  });

  // ── I（评审 T5 / C3 / C4）：行内「暂停」「手动执行」──────────────────────

  testWidgets('行内「暂停」：状态改暂停，暂停前没执行的点当场记成错过', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-pause-st_b')),
    );
    await tester.pumpAndSettle();

    final task = _taskById(await _tasksOf(harness.session), 'st_b');
    expect(task.status, scheduledTaskStatusPaused);
    expect(
      task.consumedThroughMs,
      _msOf(2026, 12, 10, 8, 30),
      reason: '暂停不抬水位：结清区间起点仍是创建时（评审 C4）',
    );
    expect(
      task.missedCount,
      3,
      reason: '12-11 / 12-12 / 12-13 三个 08:30 的到期点没执行，暂停时结清',
    );
    expect(
      find.textContaining('已记成错过'),
      findsOneWidget,
      reason: '暂停提示如实说结清了哪几次',
    );
    expect(find.text('暂停期间错过 3 次'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-pause-st_b')),
      findsNothing,
      reason: '暂停后不再给「暂停」',
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-resume-st_b')),
      findsOneWidget,
    );
  });

  testWidgets('行内「手动执行」：真发一条提醒并写回结果，提示语与工具卡同口径', (tester) async {
    final harness = await _harness(tester);
    await _mountCenter(tester, harness.container);
    expect(harness.gateway.shown, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey<String>('scheduled-task-run-st_b')),
    );
    await tester.pumpAndSettle();

    expect(harness.gateway.shown, hasLength(1), reason: '手动执行真发一条提醒');
    expect(
      harness.gateway.shown.single.itemId,
      scheduledTaskAlertItemId('st_b'),
      reason: '按任务 id 去重（itemId = scheduled-task:id）',
    );
    final task = _taskById(await _tasksOf(harness.session), 'st_b');
    expect(task.lastResult, scheduledTaskResultSuccess);
    expect(task.lastRunAt, _nowMs);
    expect(task.lastError, isNull);
    expect(
      find.textContaining('算这次做过、不再补发'),
      findsOneWidget,
      reason: '提示语说明「过了点没执行的那一次算这次做过」（评审 C3）',
    );
    // 到点的那一次（今天 08:30，晚于 now 08:00）仍然排着（不改变下次执行）。
    expect(
      find.text('下次执行 2026-12-14 08:30$kScheduledTaskTimingShort'),
      findsOneWidget,
    );
  });

  // ── J（评审 C2 / C5）：一次性任务的终态行 ────────────────────────────────

  testWidgets('已执行完 / 已过期的一次性任务：行写终态、不给「暂停」、排在暂停之前', (tester) async {
    final executedAt = _msOf(2026, 12, 13, 9, 0);
    final expiredAt = _msOf(2026, 12, 11, 9, 0);
    final harness = await _harness(
      tester,
      records: <ScheduledTaskRecord>[
        _record(
          id: 'st_done',
          title: '昨天的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: executedAt,
          lastRunAt: executedAt,
          lastResult: scheduledTaskResultSuccess,
        ),
        _record(
          id: 'st_exp',
          title: '过期的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: expiredAt,
          consumedThrough: expiredAt,
          lastResult: scheduledTaskResultFailed,
          lastError: '那次没执行',
        ),
        _record(
          id: 'st_paused',
          title: '暂停的任务',
          time: '08:00',
          status: scheduledTaskStatusPaused,
          createdAt: _msOf(2026, 12, 10, 8, 0),
        ),
      ],
    );
    await _mountCenter(tester, harness.container);

    double topOf(String id) => tester
        .getTopLeft(find.byKey(ValueKey<String>('scheduled-task-row-$id')))
        .dy;
    // 两条终态（同一档）都排在暂停之前（暂停仍置底）；同档之间的先后由
    // 「都算不出下次时间」决定，不再断言彼此顺序。
    expect(topOf('st_done') < topOf('st_paused'), isTrue);
    expect(
      topOf('st_exp') < topOf('st_paused'),
      isTrue,
      reason: '终态的一次性任务排在暂停之前（暂停仍置底）',
    );

    Text textOf(String key) =>
        tester.widget<Text>(find.byKey(ValueKey<String>(key)));
    expect(
      textOf('scheduled-task-status-st_done').data,
      '已执行完 · 只执行一次 · 09:00',
      reason: '已执行完不再显示「生效中」（评审 C2）',
    );
    expect(textOf('scheduled-task-next-st_done').data, '已执行完，不会再执行');
    expect(
      textOf('scheduled-task-status-st_exp').data,
      '已过期未执行 · 只执行一次 · 09:00',
    );
    expect(textOf('scheduled-task-next-st_exp').data, '已过期，那一次没有执行');
    expect(
      find.textContaining('生效中'),
      findsNothing,
      reason: '两条一次性任务都结束了，没有「生效中」的行',
    );
    // 终态行不给「暂停」（只能手动执行 / 编辑 / 删除）。
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-pause-st_done')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-pause-st_exp')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-run-st_done')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-edit-st_exp')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('scheduled-task-delete-st_exp')),
      findsOneWidget,
    );
  });

  // ── K（评审 C9 / C11）：补发窗口内的一行文案；失败认领的终态 ───────────────

  testWidgets('一次性任务：窗口内写「等下一次…补发」；认领失败写「已执行完（失败）」', (tester) async {
    final awaitingAt = _msOf(2026, 12, 13, 8, 0);
    final failedAt = _msOf(2026, 12, 13, 10, 0);
    final harness = await _harness(
      tester,
      records: <ScheduledTaskRecord>[
        // 执行点 = 昨天 09:00（已在 now 之前，但在 1 天补发窗口内）→ 下一次
        // 扫描会补发，读侧如实写「等下一次打开应用或后台扫描时补发」。
        _record(
          id: 'st_await',
          title: '昨天的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: awaitingAt,
        ),
        // 到点认领后动作失败：已执行完，但要写清「失败」。
        _record(
          id: 'st_fail',
          title: '失败的一次性提醒',
          time: '10:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: failedAt,
          lastRunAt: failedAt,
          lastResult: scheduledTaskResultFailed,
          lastError: '自动建待办失败',
        ),
      ],
    );
    await _mountCenter(tester, harness.container);

    Text textOf(String key) =>
        tester.widget<Text>(find.byKey(ValueKey<String>(key)));
    expect(
      textOf('scheduled-task-status-st_await').data,
      '生效中 · 只执行一次 · 09:00',
    );
    expect(
      textOf('scheduled-task-next-st_await').data,
      '2026-12-13 09:00（等下一次打开应用或后台扫描时补发）',
      reason: '评审 C9：不写「算不出来」、不暴露内部原因码',
    );
    expect(
      textOf('scheduled-task-status-st_fail').data,
      '已执行完（失败） · 只执行一次 · 10:00',
      reason: '评审 C11：失败不冒充成功执行',
    );
    expect(textOf('scheduled-task-next-st_fail').data, '执行失败，不会再执行');
    expect(
      find.textContaining('scheduled_task_next_run'),
      findsNothing,
      reason: '用户可见文案里不出现内部原因码',
    );
  });

  testWidgets('暂停的一次性任务跨两日仍显示创建日执行点，恢复预览保留原补跑点（C16）', (tester) async {
    final createdAt = _msOf(2026, 12, 12, 8, 0);
    final executionPoint = _msOf(2026, 12, 12, 9, 0);
    final harness = await _harness(
      tester,
      records: <ScheduledTaskRecord>[
        _record(
          id: 'st_cross_day',
          title: '暂停的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          status: scheduledTaskStatusPaused,
          createdAt: createdAt,
          updatedAt: _msOf(2026, 12, 13, 8, 0),
          consumedThrough: createdAt,
        ),
      ],
    );
    final commands = harness.container.read(scheduledTaskCommandsProvider)!;

    final preview = await commands.previewResume('st_cross_day');
    expect(preview.asksCatchUp, isTrue);
    expect(preview.missedCount, 1);
    expect(preview.catchUpPointMs, executionPoint);

    await _mountCenter(tester, harness.container);

    expect(
      find.text('下次执行 2026-12-12 09:00（已暂停）'),
      findsOneWidget,
      reason: '暂停的一次性任务持续显示创建日的唯一点，不重投影到今天',
    );
    expect(find.textContaining('2026-12-14 09:00'), findsNothing);
  });
}
