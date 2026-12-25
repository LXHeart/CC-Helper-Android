// ============================================================================
// test/today/daily_plan_page_test.dart —— 「今日规划」页（PA-2A 步骤 8 · §4 测试 8）
// ----------------------------------------------------------------------------
// 依据：工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 8（:62）、§4 测试 8（:77）、§5 纪律 #1 / #2 / #6 / #7 / #13、
//       §7 验收 #3 / #4 / #5 / #6；设计第二章 §3.1–§3.5 / §4。
//
// 【覆盖】
//   A  晨间草稿卡：标题行 X / Y / Z / N 四数与注入数据一致、N 保留 1 位小数；
//      Top3 默认勾选、可选第 4 件、替换后草稿键（selected）更新；
//      N 分项展开可见「日程占用 / 待办预估」两行；超量文案含「排不下」与具体
//      移走项名、点「移到明天」只改这一条；三域全空只显示一行；
//      日程读失败照常出其余域、N 标「按可读数据估算」。
//   B  晚间复盘卡：A / B 与三句话事实；每任务「已顺延 N 天」、≥3 天标出且
//      不含评价 / 催办词；「明天继续」逐条顺延、「不用了」后不再追问；
//      全部标「不用了」后如实说都已关闭，不说「今天没有」。
//   B+ 日程动作：只给「非重复 + 单日 + 开始日今天」的日程「改期到明天」；
//      重复 / 跨天事件只说明不改期；日程提醒只展示，不承诺本页确认写入；
//      改期失败的文案按码分流（日程码 / ritual_* 各走各的码表，不露内部码，M5）。
//   C  通知深链：仪式晨 / 晚推送的正文点击落本页；普通到期提醒不落本页。
//
// ⚠️ 本步不运行测试（流程串行执行）；每条断言都是照实现与纯计算模块逐条
//    推演写的。固定时钟 = 设备本地 2026-12-13 21:00（`coreNow` 与页面时钟
//    同源，草稿键的「今天」也是同一天）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/command_outcome.dart'
    show CommandOutcome;
import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart'
    show TodoCommands;
import 'package:cc_helper_app/agent/daily_ritual.dart'
    show
        DailyRitualFrequency,
        DailyRitualPrefKeys,
        DailyRitualPhase,
        LocalDailyRitualBuilder,
        errRitualUnavailable;
import 'package:cc_helper_app/agent/domain_models.dart'
    show LedgerDirection, LedgerRecord, WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedLedgerRepository, PersistedWeightRepository, StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show toolServicesProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/core_logic/todo/todo.dart'
    show TodoTask, todoMakeTaskV2, todoNormalizeDueTime;
import 'package:cc_helper_app/data_center/module_detail_page.dart'
    show ModuleDetailPage;
import 'package:cc_helper_app/notify/notification_service.dart'
    show NotificationInbox;
import 'package:cc_helper_app/notify/todo_deep_link.dart'
    show TodoDeepLinkScope, todoDeepLinkNavigatorKey;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/daily_plan_store.dart' show DailyPlanRead;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/daily_plan_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

const String _today = '2026-12-13';
const String _tomorrow = '2026-12-14';
const String _yesterday = '2026-12-12';

/// 「现在」= 设备本地 2026-12-13 21:00（本地构造 → 任何时区下本地日都是 _today）。
DateTime _now = DateTime(2026, 12, 13, 21, 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _now = DateTime(2026, 12, 13, 21);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotificationInbox.instance.reset();
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  // --------------------------------------------------------------------------
  // A · 晨间草稿卡
  // --------------------------------------------------------------------------

  for (final scenario in ['跨日', '临时会议', '开始非法', '清空结束', '1', '481']) {
    testWidgets('预览后$scenario，整批零新增', (tester) async {
      final harness = await _harness(tester);
      for (final id in ['t1', 't2']) {
        await _seedTask(
          harness.session,
          id: id,
          title: '任务$id',
          dueISO: _today,
        );
      }
      await _mount(tester, harness.container);
      switch (scenario) {
        case '跨日':
          _now = DateTime(2026, 12, 14, 0, 5);
        case '临时会议':
          await _addEvent(
            harness.session,
            title: '临时会议',
            startTime: '08:10',
            endTime: '08:20',
          );
        case '开始非法':
          await tester.enterText(
            find.byKey(const Key('daily-plan-start-t1')),
            '25:99',
          );
        case '清空结束':
          await tester.enterText(
            find.byKey(const Key('daily-plan-end-t1')),
            '',
          );
        default:
          await tester.enterText(
            find.byKey(const Key('daily-plan-minutes-t1')),
            scenario,
          );
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('daily-plan-save')));
      await tester.pumpAndSettle();
      final events =
          (await harness.session.service.scheduleStore.loadState()).events;
      expect(events, hasLength(scenario == '临时会议' ? 1 : 0));
      expect(events.where((e) => e.linkedTodoId != null), isEmpty);
      expect(find.byKey(const Key('daily-plan-start-t1')), findsOneWidget);
    });
  }

  testWidgets('未来和未定日期都可选，预估 75 分钟，改结束后重开仍可保存 7 分钟', (tester) async {
    final h = await _harness(tester);
    await _seedTask(h.session, id: 't1', title: '核对账目', estimatedMinutes: 75);
    await _seedTask(h.session, id: 't2', title: '出门买菜', dueISO: '2026-12-16');
    await _mount(tester, h.container);
    expect(find.textContaining('2 个待安排事项'), findsOneWidget);
    expect(find.textContaining('出门买菜'), findsWidgets);
    expect(find.textContaining('核对账目'), findsWidgets);
    final end = find.byKey(const Key('daily-plan-end-t1'));
    final start = find.byKey(const Key('daily-plan-start-t1'));
    String time(Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .controller
        .text;
    final at = time(start).split(':').map(int.parse).toList();
    final from = DateTime(2026, 12, 13, at.first, at.last);
    String after(int minutes) => from
        .add(Duration(minutes: minutes))
        .toIso8601String()
        .substring(11, 16);
    expect(time(end), after(75));
    await tester.enterText(end, after(7));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('daily-plan-minutes-t2')),
      '40',
    );
    await tester.pumpAndSettle();
    expect(time(end), after(7));
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, h.container);
    expect(time(end), after(7));
    await tester.tap(find.byKey(const Key('daily-plan-save')));
    await tester.pumpAndSettle();
    final events = (await h.session.service.scheduleStore.loadState()).events;
    expect(events.firstWhere((e) => e.linkedTodoId == 't1').endTime, after(7));
  });

  testWidgets('标题行四数与注入数据一致，空闲 N 保留 1 位小数', (tester) async {
    final harness = await _harness(tester);
    await _addEvent(
      harness.session,
      title: '晨会',
      startTime: '10:00',
      endTime: '11:00',
    );
    await _seedTask(
      harness.session,
      id: 't1',
      title: '交周报',
      dueISO: _today,
      estimatedMinutes: 30,
      createdAt: DateTime(2026, 12, 13, 9, 0),
    );
    await _seedTask(
      harness.session,
      id: 't2',
      title: '买菜',
      dueISO: _today,
      createdAt: DateTime(2026, 12, 13, 9, 10),
    );
    await _addHabit(harness.session, name: '喝水');
    await _mount(tester, harness.container);

    // X=1（日程）、Y=2（今日到期）、Z=1（习惯）；窗口 14h − 1h − 0.5h = 12.5h。
    expect(find.text('今天有 1 个日程、2 个待安排事项、1 个习惯，空闲 12.5 小时。'), findsOneWidget);
    // 晚间卡的 A / B 也照常出现：已结束的日程 1 件、今天到期没完成 2 件。
    expect(find.text('今天完成 1 件，2 件今天到期没完成，明天继续哪件？'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('按设置窗口避让会议，四件待办都能确认提醒', (tester) async {
    SharedPreferences.setMockInitialValues({
      DailyRitualPrefKeys.windowStart: '09:00',
      DailyRitualPrefKeys.windowEnd: '11:00',
    });
    final h = await _harness(tester);
    await _addEvent(
      h.session,
      title: '例会',
      startTime: '09:30',
      endTime: '10:00',
    );
    for (var i = 1; i <= 4; i++) {
      await _seedTask(
        h.session,
        id: 't$i',
        title: '事项$i',
        dueISO: _today,
        estimatedMinutes: i == 1 ? 45 : 5,
        createdAt: DateTime(2026, 12, 13, 8, i),
      );
    }
    await _mount(tester, h.container);
    expect(find.textContaining('10:00–10:45'), findsOneWidget);
    expect(
      (await h.session.service.scheduleStore.loadState()).events,
      hasLength(1),
    );
    await tester.tap(find.byKey(_checkKey('t4')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('daily-plan-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    final tasks = await _tasksOf(h.session);
    for (final task in tasks) {
      final reminder = task['reminder'] as Map;
      expect(reminder['mode'], 'offset');
      expect(reminder['offset'], '10m');
    }
  });

  testWidgets('Top3 默认勾选、可选第 4 件、替换后草稿键更新', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(
      harness.session,
      id: 'overdue',
      title: '还书',
      dueISO: _yesterday,
      createdAt: DateTime(2026, 12, 13, 9, 0),
    );
    await _seedTask(
      harness.session,
      id: 'timed',
      title: '交周报',
      dueISO: _today,
      dueTime: '18:00',
      createdAt: DateTime(2026, 12, 13, 9, 10),
    );
    await _seedTask(
      harness.session,
      id: 'plain1',
      title: '买菜',
      dueISO: _today,
      createdAt: DateTime(2026, 12, 13, 9, 20),
    );
    await _seedTask(
      harness.session,
      id: 'plain2',
      title: '复盘',
      dueISO: _today,
      createdAt: DateTime(2026, 12, 13, 9, 30),
    );
    await _mount(tester, harness.container);

    // 默认勾选 = Top3（已逾期 > 今日到期带截止时刻 > 其余）；第 4 件未勾选。
    expect(_checked(tester, 'overdue'), isTrue);
    expect(_checked(tester, 'timed'), isTrue);
    expect(_checked(tester, 'plain1'), isTrue);
    expect(_checked(tester, 'plain2'), isFalse);
    expect(find.text('已选 3 件'), findsOneWidget);

    await tester.tap(find.byKey(_checkKey('plain2')));
    await tester.pumpAndSettle();
    expect(find.text('已选 4 件'), findsOneWidget);
    expect(_checked(tester, 'plain2'), isTrue);
    expect((await _draftOf(harness)).draft?.selected, hasLength(4));
    await tester.tap(find.byKey(_checkKey('overdue')));
    await tester.pumpAndSettle();
    final selected = (await _draftOf(harness)).draft?.selected;
    expect(
      <String>{for (final item in selected!) item.id},
      <String>{'timed', 'plain1', 'plain2'},
      reason: '替换后草稿键的 selected 跟着更新（步骤 8 勾选落盘）',
    );
    expect(_checked(tester, 'overdue'), isFalse);
    expect(find.text('已选 3 件'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('空闲 N 分项展开可见「日程占用 / 待办预估」两行', (tester) async {
    final harness = await _harness(tester);
    await _addEvent(
      harness.session,
      title: '晨会',
      startTime: '10:00',
      endTime: '11:00',
    );
    await _seedTask(
      harness.session,
      id: 't1',
      title: '交周报',
      dueISO: _today,
      estimatedMinutes: 30,
    );
    await _mount(tester, harness.container);

    // 未展开：两行分项不可见。
    expect(find.text('日程占用 1.0 小时'), findsNothing);
    expect(find.text('待办预估 0.5 小时'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-breakdown-toggle')),
    );
    await tester.pumpAndSettle();
    expect(find.text('日程占用 1.0 小时'), findsOneWidget);
    expect(find.text('待办预估 0.5 小时'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('超量含「排不下」与移走项名；移到明天只改这一条', (tester) async {
    final harness = await _harness(tester);
    await _addEvent(
      harness.session,
      title: '长会',
      startTime: '09:00',
      endTime: '19:00',
    );
    await _seedTask(
      harness.session,
      id: 'big',
      title: '写材料',
      dueISO: _today,
      estimatedMinutes: 240,
      createdAt: DateTime(2026, 12, 13, 9, 0),
    );
    await _seedTask(
      harness.session,
      id: 'mid',
      title: '做报表',
      dueISO: _today,
      estimatedMinutes: 180,
      createdAt: DateTime(2026, 12, 13, 9, 10),
    );
    await _seedTask(
      harness.session,
      id: 'small',
      title: '回邮件',
      dueISO: _today,
      estimatedMinutes: 120,
      createdAt: DateTime(2026, 12, 13, 9, 20),
    );
    await _mount(tester, harness.container);

    // 10h + 9h = 19h > 14h → 排不下；移走项按「位次低者先移、同档时长更长
    // 者先移」：先 big（240 分钟），移走它后仍超 60 分钟 → 再列 mid。
    expect(
      find.text(
        '排不下：日程占用 10.0 小时 + 待办预估 9.0 小时，'
        '超出可用窗口 5.0 小时；建议把 写材料、做报表 移到明天',
      ),
      findsOneWidget,
    );
    // T3：超量场景必须出现「建议把 … 移到明天」，且不出现评价词。
    expect(find.textContaining('建议把'), findsOneWidget);
    for (final word in const <String>['太贪心', '效率']) {
      expect(
        find.textContaining(word),
        findsNothing,
        reason: '超量提示只呈现事实，不出评价（设计 §4 第 2 条）',
      );
    }

    await tester.tap(find.byKey(const ValueKey<String>('daily-plan-move-big')));
    await tester.pumpAndSettle();
    expect(find.text('已把「写材料」顺延到明天。'), findsOneWidget);

    // 只改这一条：big 到明天（顺延 +1），mid / small 原样。
    final tasks = await _tasksOf(harness.session);
    final big = _task(tasks, 'big');
    expect(big['dueISO'], _tomorrow);
    expect(big['postponeCount'], 1);
    expect(_task(tasks, 'mid')['dueISO'], _today);
    expect(_task(tasks, 'mid')['postponeCount'], 0);
    expect(_task(tasks, 'small')['dueISO'], _today);
    expect(_task(tasks, 'small')['postponeCount'], 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('三域全空只显示一行「今天没有待办、日程与习惯」', (tester) async {
    final harness = await _harness(tester);
    await _mount(tester, harness.container);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-quiet')),
      findsOneWidget,
    );
    expect(find.text('今天没有待办、日程与习惯'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-confirm')),
      findsNothing,
      reason: '全空不展示 Top3 与确认动作',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('日程读失败：其余域照常、N 标「按可读数据估算」', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 't1', title: '交周报', dueISO: _today);
    harness.raw.seed(StorageKeys.schedule, '{broken');
    await _mount(tester, harness.container);

    expect(find.textContaining('日程读取失败'), findsOneWidget);
    expect(find.textContaining('按可读数据估算'), findsOneWidget);
    // 其余域照常：待办仍列出（不因日程读失败把整张卡吞掉）。
    expect(
      find.byKey(const ValueKey<String>('daily-plan-pick-t1')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-breakdown-toggle')),
    );
    await tester.pumpAndSettle();
    expect(find.text('日程占用 读取失败'), findsOneWidget);
    expect(find.text('待办预估 0.0 小时'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // --------------------------------------------------------------------------
  // B · 晚间复盘卡
  // --------------------------------------------------------------------------

  testWidgets('A/B 与三句话；已顺延 ≥3 天标出、不催办', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(
      harness.session,
      id: 'done1',
      title: '已完成的事',
      dueISO: _today,
      done: true,
      doneAt: DateTime(2026, 12, 13, 10, 0),
    );
    await _addEvent(harness.session, title: '团建', allDay: true);
    await _seedTask(
      harness.session,
      id: 'dueA',
      title: '交方案',
      dueISO: _today,
      postponeCount: 3,
    );
    await _seedTask(
      harness.session,
      id: 'dueB',
      title: '买菜',
      dueISO: _today,
      postponeCount: 1,
    );
    await _addHabit(harness.session, name: '喝水', checkToday: true);
    await PersistedWeightRepository(session: harness.session)
        .add(const WeightEntry(id: '', grams: 65200, dateKey: _today));
    await PersistedLedgerRepository(session: harness.session).add(
      const LedgerRecord(
        id: 'L1',
        amountCents: 1234,
        direction: LedgerDirection.out,
        categoryId: 'food',
        categoryName: '餐饮',
        dateKey: _today,
      ),
    );
    await _mount(tester, harness.container);
    // 草稿的 A/B 快照是装载后的异步写 → 给真实时间再读。
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();

    // A = 当天完成待办 1 + 当天已结束日程 1（全天事件）= 2；B = 2。
    expect(find.text('今天完成 2 件，2 件今天到期没完成，明天继续哪件？'), findsOneWidget);
    expect(find.text('今日体重 65.2公斤'), findsOneWidget);
    expect(find.text('今日支出 12.34 元 · 1 笔'), findsOneWidget);
    expect(find.text('今日习惯打卡 1 / 1'), findsOneWidget);

    // 每任务「已顺延 N 天」；≥3 天用标记标出（不催办）。
    expect(find.text('已顺延 3 天'), findsOneWidget);
    expect(find.text('已顺延 1 天'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-postponed-mark-dueA')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-postponed-mark-dueB')),
      findsNothing,
    );
    // C8：晚间复盘数 A / B 由页面写进当日草稿（不是只有测试手工构造）。
    final draft = (await _draftOf(harness)).draft;
    expect(draft?.eveningCompleted, 2);
    expect(draft?.eveningDueToday, 2);
    // T3：禁止词与逻辑层 `_overloadJudgementWords` 对齐——「建议」是设计
    // :318 要求的正常动作词（超量时正好要输出「建议把 XX 移到明天」），
    // 不能列入禁止词。
    for (final word in const <String>['超支', '花太多', '坚持得不好', '效率', '太贪心']) {
      expect(
        find.textContaining(word),
        findsNothing,
        reason: '只呈现事实，不出评价（设计 §4 第 2 条；「建议」不在此列）',
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('「明天继续」逐条顺延；「不用了」后不再追问', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(
      harness.session,
      id: 'dueA',
      title: '交方案',
      dueISO: _today,
      postponeCount: 3,
    );
    await _seedTask(
      harness.session,
      id: 'dueB',
      title: '买菜',
      dueISO: _today,
      postponeCount: 1,
    );
    await _mount(tester, harness.container);
    final before = _task(await _tasksOf(harness.session), 'dueA');

    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-continue-dueA')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已把「交方案」顺延到明天。'), findsOneWidget);

    final after = _task(await _tasksOf(harness.session), 'dueA');
    expect(after['dueISO'], _tomorrow);
    expect(after['postponeCount'], 4);
    expect(
      after['deadlineRevision'],
      (before['deadlineRevision'] as int) + 1,
      reason: '顺延仍走 todo.update 的既有改期口径',
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueA')),
      findsNothing,
      reason: '顺延后条目不再出现在今天到期没完成里',
    );

    // 「不用了」：只关这一条、不写库。
    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-dismiss-dueB')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已关闭这条，今天不再追问。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueB')),
      findsNothing,
    );
    final untouched = _task(await _tasksOf(harness.session), 'dueB');
    expect(untouched['dueISO'], _today);
    expect(untouched['postponeCount'], 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('「不用了」写进当日草稿：重开页面仍不出现（C5）', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 'dueA', title: '交方案', dueISO: _today);
    await _seedTask(harness.session, id: 'dueB', title: '买菜', dueISO: _today);
    await _mount(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-dismiss-dueB')),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueB')),
      findsNothing,
    );
    expect((await _draftOf(harness)).draft?.dismissed, <String>[
      'dueB',
    ], reason: '关闭结果落草稿键（不是只放内存）');

    // 模拟重开页面：同一存储会话重新挂页 → 仍不出现；dueA 照常。
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, harness.container);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueB')),
      findsNothing,
      reason: '重开页面后不再追问（设计 :292）',
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueA')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('晚间复盘：只点 B 明天继续、C 查看，重开只有 B 的日期变了', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(
      harness.session,
      id: 'dueA',
      title: '交周报',
      dueISO: _today,
      done: true,
      doneAt: DateTime(2026, 12, 13, 15, 0),
    );
    await _seedTask(harness.session, id: 'dueB', title: '买菜', dueISO: _today);
    await _seedTask(harness.session, id: 'dueC', title: '还书', dueISO: _today);
    await _mount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueA')),
      findsNothing,
      reason: '已完成的 A 不进未完成清单',
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueB')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueC')),
      findsOneWidget,
    );

    // 只对 B 点「明天继续」。
    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-continue-dueB')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已把「买菜」顺延到明天。'), findsOneWidget);

    // 对 C 点「查看」：进详情再返回，不产生任何日期变动。
    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-view-dueC')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DailyPlanPage), findsOneWidget);

    // 重开页面：B 不再出现，C 仍今天。
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, harness.container);
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueB')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-dueC')),
      findsOneWidget,
    );

    final tasks = await _tasksOf(harness.session);
    expect(_task(tasks, 'dueA')['done'], isTrue);
    expect(_task(tasks, 'dueA')['doneAt'], isNotNull);
    expect(_task(tasks, 'dueB')['dueISO'], _tomorrow, reason: '只有 B 改期');
    expect(_task(tasks, 'dueC')['dueISO'], _today, reason: '查看不等于改期');
    expect(_task(tasks, 'dueC')['postponeCount'], 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全部标「不用了」后不说“今天没有”（C15）', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 'dueA', title: '交方案', dueISO: _today);
    await _mount(tester, harness.container);

    await tester.tap(
      find.byKey(const ValueKey<String>('daily-plan-dismiss-dueA')),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    expect(
      find.byKey(const ValueKey<String>('daily-plan-due-empty')),
      findsOneWidget,
    );
    expect(find.text('今天到期项都已标「不用了」'), findsOneWidget);
    expect(find.text('今天没有到期没完成的待办'), findsNothing, reason: '有关闭记录 ≠ 今天没有到期项');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    '确认今日计划：3 件各落一条提醒；旧 default 迁成提前 10 分钟并保留、未配置落提前 10 分钟（T2 / C3 / M1）',
    (tester) async {
      final harness = await _harness(tester);
      await _seedTask(
        harness.session,
        id: 't1',
        title: '交周报',
        dueISO: _today,
        // 旧版 `default` 读出来即迁成明确的提前 10 分钟（不再有全局依赖），
        // 确认时按已有配置原样保留。
        reminder: <String, dynamic>{'mode': 'default'},
      );
      await _seedTask(
        harness.session,
        id: 't2',
        title: '买菜',
        dueISO: _today,
        reminder: <String, dynamic>{'mode': 'offset', 'offset': '10m'},
      );
      await _seedTask(harness.session, id: 't3', title: '复盘', dueISO: _today);
      final before = <String, TodoTask>{
        for (final task in await _tasksOf(harness.session))
          task['id']! as String: task,
      };
      await _mount(tester, harness.container);

      // C3：确认前逐件显示当前提醒与「未配置 → 确认后设为提前 10 分钟」。
      expect(
        find.textContaining('提醒：提前 10 分钟'),
        findsNWidgets(2),
        reason: '旧 default 已迁成提前 10 分钟，与 t2 的显式配置同文案',
      );
      expect(find.textContaining('按全局默认提前量'), findsNothing);
      expect(find.textContaining('提醒：未配置（确认后设为提前 10 分钟）'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('daily-plan-confirm')),
      );
      await tester.pumpAndSettle();

      // 成功提示如实说明最终提醒（3 件里 t2 保留原配置 → 文案不写单一配置）。
      expect(find.textContaining('已为 3 件落好提醒'), findsOneWidget);

      final tasks = await _tasksOf(harness.session);
      expect(_task(tasks, 't1')['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '旧 default 迁成明确配置后不再被确认覆盖（不留隐藏全局依赖）');
      expect(_task(tasks, 't2')['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '用户没在卡片上改过 → 保留原有显式提醒（C3）');
      expect(_task(tasks, 't3')['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
        'channel': 'notification',
      }, reason: '未配置的 t3 落待办默认提前 10 分钟提醒（T9）');
      for (final id in <String>['t1', 't2', 't3']) {
        final after = _task(tasks, id);
        expect(after['dueISO'], before[id]!['dueISO']);
        expect(after['deadlineRevision'], before[id]!['deadlineRevision']);
        expect(
          after['postponeCount'],
          before[id]!['postponeCount'],
          reason: '确认只落提醒，不动截止 / 版本 / 顺延计数',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('待办读失败：晚间列表标「读取失败」，不说「今天没有」（C2）', (tester) async {
    final harness = await _harness(tester);
    harness.raw.seed(StorageKeys.todo, '{broken');
    await _mount(tester, harness.container);

    expect(
      find.text('待办读取失败，无法列出今天到期项'),
      findsOneWidget,
      reason: '读失败不伪装成 0（设计 :303）',
    );
    expect(find.text('今天没有到期没完成的待办'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('日程「改期到明天」：只改日期、时刻不变（C6 / T6）', (tester) async {
    final harness = await _harness(tester);
    final eventId = await _addEvent(
      harness.session,
      title: '评审会',
      startTime: '10:00',
      endTime: '11:00',
    );
    await _mount(tester, harness.container);

    await tester.tap(
      find.byKey(ValueKey<String>('daily-plan-reschedule-$eventId')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已把「评审会」改期到明天。'), findsOneWidget);

    final event = (await harness.session.service.scheduleStore.loadState())
        .events
        .singleWhere((item) => item.id == eventId);
    expect(event.startDate, _tomorrow);
    expect(event.endDate, _tomorrow);
    expect(event.startTime, '10:00');
    expect(event.endTime, '11:00');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('重复日程不给改期按钮：只说明，系列起点不被挪（C13）', (tester) async {
    final harness = await _harness(tester);
    final eventId = await _addEvent(
      harness.session,
      title: '每日站会',
      startDate: _yesterday,
      startTime: '09:00',
      endTime: '09:15',
      repeat: 'daily',
    );
    await _mount(tester, harness.container);

    expect(
      find.byKey(ValueKey<String>('daily-plan-reschedule-$eventId')),
      findsNothing,
      reason: '重复事件的「今天这一场」不能靠改系列起点消失',
    );
    expect(
      find.byKey(ValueKey<String>('daily-plan-reschedule-locked-$eventId')),
      findsOneWidget,
    );
    expect(find.text('重复或跨天的日程不在这里改期'), findsOneWidget);

    final event = (await harness.session.service.scheduleStore.loadState())
        .events
        .singleWhere((item) => item.id == eventId);
    expect(event.startDate, _yesterday, reason: '没有入口就不会改写系列起点');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('跨天日程不给改期按钮：只说明，结束日不被挪（C13）', (tester) async {
    final harness = await _harness(tester);
    final eventId = await _addEvent(
      harness.session,
      title: '出差',
      startDate: _today,
      startTime: '14:00',
      endDate: _tomorrow,
      endTime: '18:00',
    );
    await _mount(tester, harness.container);

    expect(
      find.byKey(ValueKey<String>('daily-plan-reschedule-$eventId')),
      findsNothing,
      reason: '跨天事件改开始日并不等于把今天这一段挪走',
    );
    expect(
      find.byKey(ValueKey<String>('daily-plan-reschedule-locked-$eventId')),
      findsOneWidget,
    );
    expect(find.text('重复或跨天的日程不在这里改期'), findsOneWidget);

    final event = (await harness.session.service.scheduleStore.loadState())
        .events
        .singleWhere((item) => item.id == eventId);
    expect(event.endDate, _tomorrow, reason: '没有入口就不会整段改写');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('日程改期失败：按码分流的人类文案，不露内部码、不说成「待办」（M5）', (tester) async {
    // 三条来源：命令层日程码（notFound / 开始日期非法）+ 聚合层仪式码。
    // 旧实现一律走 `todoReasonText`：前两条说成「待办」/ 漏出内部码，第三条
    // 才靠 M2 补的码表碰巧正确。这里断言页面提示确实是人类文案且不含码。
    const cases = <(String, String)>[
      (CommandOutcome.reasonNotFound, '没找到这场日程'),
      (errScheduleStartDateInvalid, '开始日期要写成真实日期'),
      (errRitualUnavailable, '这条现在改不了'),
    ];
    for (final (code, expected) in cases) {
      final harness = await _harness(tester, rescheduleFailure: code);
      final eventId = await _addEvent(
        harness.session,
        title: '评审会',
        startTime: '10:00',
        endTime: '11:00',
      );
      await _mount(tester, harness.container);

      await tester.tap(
        find.byKey(ValueKey<String>('daily-plan-reschedule-$eventId')),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining(expected),
        findsOneWidget,
        reason: '$code 应给对应码表的人类文案',
      );
      expect(
        find.textContaining(code),
        findsNothing,
        reason: '$code 不把内部码展示给用户',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('日程提醒不在本页确认：如实标未配置，确认不写日程提醒（C14）', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 't1', title: '交周报', dueISO: _today);
    final eventId = await _addEvent(
      harness.session,
      title: '评审会',
      startTime: '10:00',
      endTime: '11:00',
    );
    final cleared = await ScheduleCommands(
      harness.session.service.scheduleStore,
    ).update(eventId, clearReminder: true);
    expect(cleared.ok, isTrue, reason: '造数：清掉日程提醒（${cleared.reason}）');
    await _mount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('daily-plan-schedule-note')),
      findsOneWidget,
    );
    expect(
      find.text('「确认今日计划」只落待办提醒；日程提醒不在本页确认。'),
      findsOneWidget,
      reason: '文案如实说明确认路径的边界，不再承诺不存在的日程确认',
    );
    expect(find.textContaining('· 提醒：未配置（本页不落日程提醒）'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('daily-plan-confirm')));
    await tester.pumpAndSettle();
    final event = (await harness.session.service.scheduleStore.loadState())
        .events
        .singleWhere((item) => item.id == eventId);
    expect(event.reminder, isNull, reason: '确认只落待办提醒，不写日程提醒');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // --------------------------------------------------------------------------
  // B++ · 规划安放与保存（开发手册 §7.2 / §7.3）
  // --------------------------------------------------------------------------

  testWidgets('规划区先预览时段，保存前日程数量不变，保存后新增一段', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 't1', title: '写评审意见', dueISO: _today);
    await _addEvent(
      harness.session,
      title: '晨会',
      startTime: '08:30',
      endTime: '09:00',
    );
    await _mount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('daily-plan-window-start')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('daily-plan-window-start')),
        matching: find.text('08:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('daily-plan-window-end')),
        matching: find.text('22:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-slot-t1')),
      findsOneWidget,
      reason: '默认勾选推荐项后应给出预览时段',
    );
    expect(
      find.textContaining('08:00–08:30「写评审意见」'),
      findsOneWidget,
      reason: '默认 30 分钟，结束恰等于 08:30 占用起点（左闭右开）',
    );
    expect(
      (await harness.session.service.scheduleStore.loadState()).events.length,
      1,
      reason: '预览阶段不写日程',
    );

    await tester.enterText(
      find.byKey(const ValueKey<String>('daily-plan-minutes-t1')),
      '45',
    );
    await tester.pumpAndSettle();
    expect(find.text('09:00–09:45「写评审意见」'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('daily-plan-save')));
    await tester.pumpAndSettle();
    final events =
        (await harness.session.service.scheduleStore.loadState()).events;
    expect(events.length, 2);
    final planned = events.firstWhere((event) => event.linkedTodoId == 't1');
    expect(planned.startTime, '09:00');
    expect(planned.endTime, '09:45');
    expect(find.text('已生成 1 段日程。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('保存前选中项被另一入口完成：提示状态变化、草稿保留、不写日程', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(harness.session, id: 't1', title: '写评审意见', dueISO: _today);
    await _mount(tester, harness.container);

    final done = await TodoCommands(harness.session.service.todoStore)
        .complete('t1');
    expect(done.ok, isTrue, reason: '造数：另一入口完成（${done.reason}）');

    await tester.tap(find.byKey(const ValueKey<String>('daily-plan-save')));
    await tester.pumpAndSettle();

    expect(find.text('选中的待办已经被完成或删除，草稿还在；重读后可以再保存。'), findsOneWidget);
    expect(
      (await harness.session.service.scheduleStore.loadState()).events,
      isEmpty,
      reason: '一件都不写',
    );
    expect(
      find.byKey(const ValueKey<String>('daily-plan-minutes-t1')),
      findsOneWidget,
      reason: '草稿与勾选保留',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // --------------------------------------------------------------------------
  // C · 通知深链（工单 §3 步骤 8 第三件事）
  // --------------------------------------------------------------------------

  testWidgets('手工改开始时刻重叠：出冲突说明并禁用保存，改回合法值可保存', (tester) async {
    final harness = await _harness(tester);
    await _seedTask(
      harness.session,
      id: 't1',
      title: '写评审意见',
      dueISO: _today,
      createdAt: DateTime(2026, 12, 13, 9, 0),
    );
    await _seedTask(
      harness.session,
      id: 't2',
      title: '回邮件',
      dueISO: _today,
      createdAt: DateTime(2026, 12, 13, 9, 10),
    );
    await _mount(tester, harness.container);

    expect(find.text('08:00–08:30「写评审意见」'), findsOneWidget);
    expect(find.text('08:30–09:00「回邮件」'), findsOneWidget);

    // 改成 08:15 → 与上一行 08:00–08:30 重叠。
    await tester.enterText(
      find.byKey(const ValueKey<String>('daily-plan-start-t2')),
      '08:15',
    );
    await tester.pumpAndSettle();
    expect(find.text('「回邮件」和上一行「写评审意见」重叠。'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const ValueKey<String>('daily-plan-save')),
          )
          .onPressed,
      isNull,
      reason: '有冲突时不允许保存',
    );

    // 改成 09:00 → 冲突消失，保存可用。
    await tester.enterText(
      find.byKey(const ValueKey<String>('daily-plan-start-t2')),
      '09:00',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('daily-plan-conflict')),
      findsNothing,
    );
    expect(find.text('09:00–09:30「回邮件」'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('daily-plan-save')));
    await tester.pumpAndSettle();
    final events =
        (await harness.session.service.scheduleStore.loadState()).events;
    expect(events.length, 2);
    final second = events.firstWhere((event) => event.linkedTodoId == 't2');
    expect(second.startTime, '09:00');
    expect(second.endTime, '09:30');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仪式推送正文点击落「今日规划」页', (tester) async {
    final harness = await _harness(tester);
    await _mountDeepLink(tester, harness.container);

    NotificationInbox.instance.push(
      const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        id: 7,
        payload: 'expiry-alert|ritual:morning|$_today|zero',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DailyPlanPage), findsOneWidget);
    expect(find.text('每日规划'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('普通到期提醒正文点击不落「今日规划」页', (tester) async {
    final harness = await _harness(tester);
    await _mountDeepLink(tester, harness.container);

    NotificationInbox.instance.push(
      const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        id: 8,
        payload: 'expiry-alert|it_1|$_today|zero',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DailyPlanPage), findsNothing);
    expect(find.text('首页'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

// ---------------------------------------------------------------------------
// 夹具
// ---------------------------------------------------------------------------

/// 一套可查库的装配（真实 StorageService + FakeRawStore；时钟固定）。
class _Harness {
  _Harness({required this.container, required this.session, required this.raw});

  final ProviderContainer container;
  final StorageSession session;
  final FakeRawStore raw;
}

/// 装配一套可查库的容器。
///
/// [rescheduleFailure] 非 null → 生成器换成 [_FailingRescheduleBuilder]（只有
/// `rescheduleSchedule` 返该码，`build` 仍走真实聚合层，页面照常出改期
/// 按钮）——评审 M5 的故障注入缝，用于断言失败文案。
Future<_Harness> _harness(
  WidgetTester tester, {
  String? rescheduleFailure,
}) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final raw = FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    ),
  );
  await session.load();
  // 草稿键的「今天」（`coreNow`）与页面时钟同源。
  coreNow = () => _now;
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      dailyPlanClockProvider.overrideWithValue(() => _now),
      if (rescheduleFailure != null)
        dailyPlanBuilderProvider.overrideWith((ref) async {
          return _FailingRescheduleBuilder(
            services: ref.read(toolServicesProvider),
            frequency: _NeverSentFrequency(),
            clock: () => _now,
            reason: rescheduleFailure,
          );
        }),
    ],
  );
  addTearDown(container.dispose);
  return _Harness(container: container, session: session, raw: raw);
}

Future<void> _mount(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const DailyPlanPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _mountDeepLink(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TodoDeepLinkScope(
        child: MaterialApp(
          navigatorKey: todoDeepLinkNavigatorKey,
          theme: buildTheme(AppTokens.light),
          home: const Text('首页'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 播种一条待办（L1 形状；`createdAt` 由 `now` 决定 → 推荐顺序可控）。
Future<void> _seedTask(
  StorageSession session, {
  required String id,
  required String title,
  String? dueISO,
  String? dueTime,
  int? estimatedMinutes,
  int postponeCount = 0,
  Map<String, dynamic>? reminder,
  bool done = false,
  DateTime? doneAt,
  DateTime? createdAt,
}) async {
  final result = await session.service.todoStore.mutate((List<TodoTask> tasks) {
    final task = todoMakeTaskV2(<String, dynamic>{
      'id': id,
      'title': title,
      'source': 'manual',
      'dueISO': dueISO,
      'now': createdAt ?? _now,
    });
    task['dueTime'] = todoNormalizeDueTime(dueTime);
    task['estimatedMinutes'] = estimatedMinutes;
    task['postponeCount'] = postponeCount;
    task['reminder'] = reminder;
    if (done) {
      task['done'] = true;
      if (doneAt != null) task['doneAt'] = doneAt.millisecondsSinceEpoch;
    }
    return <TodoTask>[...tasks, task];
  });
  expect(result['ok'], isTrue, reason: '造数：待办「$title」');
}

Future<String> _addEvent(
  StorageSession session, {
  required String title,
  String? startDate,
  String? startTime,
  String? endDate,
  String? endTime,
  bool allDay = false,
  String? repeat,
}) async {
  final resolvedStart = startDate ?? _today;
  final outcome = await ScheduleCommands(session.service.scheduleStore).add(
    title: title,
    startDate: resolvedStart,
    startTime: allDay ? null : startTime,
    endDate: allDay
        ? null
        : endDate ?? (endTime == null || repeat != null ? null : resolvedStart),
    endTime: allDay ? null : endTime,
    repeat: repeat,
  );
  expect(outcome.ok, isTrue, reason: '造数：日程「$title」（${outcome.reason}）');
  final data = outcome.data! as Map<String, dynamic>;
  return (data['event']! as Map<String, dynamic>)['id']! as String;
}

Future<String> _addHabit(
  StorageSession session, {
  required String name,
  bool checkToday = false,
}) async {
  final commands = HabitsCommands(session.service.habitsStore);
  final created = await commands.create(name: name);
  expect(created.ok, isTrue, reason: '造数：习惯「$name」');
  final id =
      ((created.data! as Map<String, dynamic>)['habit']!
              as Map<String, dynamic>)['id']!
          as String;
  if (checkToday) {
    final checked = await commands.checkIn(id);
    expect(checked.ok, isTrue, reason: '造数：习惯「$name」打卡');
  }
  return id;
}

Future<List<TodoTask>> _tasksOf(StorageSession session) async =>
    (await session.service.todoStore.loadState()).tasks;

Map<String, dynamic> _task(List<TodoTask> tasks, String id) =>
    tasks.firstWhere((TodoTask task) => task['id'] == id);

Future<DailyPlanRead> _draftOf(_Harness harness) =>
    harness.session.service.dailyPlanStore.load();

Key _checkKey(String id) => ValueKey<String>('daily-plan-pick-check-$id');

bool _checked(WidgetTester tester, String id) =>
    tester.widget<Checkbox>(find.byKey(_checkKey(id))).value!;

/// 「改期到明天」固定返回指定原因码的生成器（评审 M5 的故障注入缝）。
///
/// 只有 [rescheduleSchedule] 被换掉；`build` / `confirmPlan` / `postponeTodo`
/// 仍是真实聚合层（走真实存储与命令层），页面照常出按钮与列表。
class _FailingRescheduleBuilder extends LocalDailyRitualBuilder {
  _FailingRescheduleBuilder({
    required super.services,
    required super.frequency,
    required this.reason,
    super.clock,
  });

  /// 改期失败时回的原因码。
  final String reason;

  @override
  Future<CommandOutcome> rescheduleSchedule(String eventId) async =>
      CommandOutcome.failOf(reason);
}

/// 频控口最简实现（本文件不消费频控：打开页面 ≠ 已推送）。
class _NeverSentFrequency implements DailyRitualFrequency {
  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async =>
      false;

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) async {}
}
