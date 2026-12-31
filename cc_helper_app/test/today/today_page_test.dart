import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart'
    show PlanScheduleEntry;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart' show DailyRitualPrefKeys;
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/scheduled_task_engine.dart'
    show kScheduledTaskTimingShort;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    hide todayIso;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/daily_plan_page.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/today/scheduled_task_center_page.dart'
    show ScheduledTaskCenterPage;
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets(
    'retry reloads a recovered main store before rebuilding projections',
    (tester) async {
      final raw = FakeRawStore()..failReadKeys.add(StorageKeys.main);
      final queue = SerialWriteQueue();
      final session = StorageSession(
        StorageService(
          rawStore: raw,
          queue: queue,
          todoStore: TodoStore(rawStore: raw, queue: queue),
        ),
      );
      await session.load();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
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
      expect(find.text('物品读取失败'), findsOneWidget);
      raw.failReadKeys.remove(StorageKeys.main);
      await tester.tap(find.text('重试').first);
      await tester.pumpAndSettle();
      expect(find.text('物品读取失败'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('today-empty')),
        findsOneWidget,
        reason: '库恢复后五源读空 → 空态卡（不再报读取失败）',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'source detail opens exact ID and completed source disappears on refresh',
    (tester) async {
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
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(todoRepositoryProvider);
      final first = await repo.add(
        TodoRecord(id: '', title: '取件', note: '甲快递', dueDate: todayIso()),
      );
      final second = await repo.add(
        TodoRecord(id: '', title: '取件', note: '乙快递', dueDate: todayIso()),
      );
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
      expect(
        find.byKey(ValueKey<String>('today-todo-${first.id}')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(ValueKey<String>('today-todo-${second.id}')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
        second.id,
      );
      expect(find.text('乙快递'), findsOneWidget);
      await repo.complete(second.id);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('today-todo-${first.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('today-todo-${second.id}')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'one corrupt source reports failure while other sources stay visible',
    (tester) async {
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
      raw.seed(StorageKeys.todo, '{broken');
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.dark),
            home: const TodayPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待办读取失败'), findsOneWidget);
      expect(find.text('今天没有到期或逾期的待办'), findsNothing);
      expect(find.text('没有临期或过期的物品'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'rows form prototype group cards with linear icons and a ghost button',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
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
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(todoRepositoryProvider);
      final yesterday = formatIsoDate(
        parseIsoDate(todayIso())!.subtract(const Duration(days: 1)),
      );
      final first = await repo.add(
        TodoRecord(id: '', title: '甲待办', note: '甲快递', dueDate: todayIso()),
      );
      final second = await repo.add(
        TodoRecord(id: '', title: '乙待办', note: '乙快递', dueDate: yesterday),
      );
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
      const tokens = AppTokens.light;
      final row1 = find.byKey(ValueKey<String>('today-todo-${first.id}'));
      final row2 = find.byKey(ValueKey<String>('today-todo-${second.id}'));
      expect(row1, findsOneWidget);
      expect(row2, findsOneWidget);

      final card = find.byKey(const Key('today-section-todos'));
      for (final row in [row1, row2]) {
        expect(find.descendant(of: card, matching: row), findsOneWidget);
        expect(
          find.ancestor(
            of: row,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).border ==
                      Border.all(color: tokens.color('line')),
            ),
          ),
          findsWidgets,
        );
      }
      // 未完成待办用空框，直接完成有明确动作名。
      expect(find.byKey(Key('schedule-unchecked-${first.id}')), findsOneWidget);
      expect(find.byKey(Key('schedule-complete-${first.id}')), findsOneWidget);

      // 行排版：标题 17/500 主文字色，副行只留 reason（13px sub 色）。
      final titleStyle = tester.widget<Text>(find.text('甲待办')).style!;
      expect(titleStyle.fontSize, 13);
      expect(titleStyle.fontWeight, FontWeight.w600);
      expect(titleStyle.color, tokens.color('text'));
      final subStyle = tester
          .widget<Text>(find.text('待办 · 已逾期 · $yesterday'))
          .style!;
      expect(subStyle.fontSize, 12);
      expect(subStyle.color, tokens.color('sub'));
      expect(find.text('查看并处理'), findsNothing);

      // 区块标题 .sec-title：14/600 sub 色，padding 18px 16px 8px。
      final secTitle = tester.widget<Text>(find.text('到期与逾期待办')).style!;
      expect(secTitle.fontSize, 13);
      expect(secTitle.fontWeight, FontWeight.w700);
      expect(secTitle.color, tokens.color('text'));
      final secPad = tester
          .element(find.text('到期与逾期待办'))
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(secPad.padding, const EdgeInsets.fromLTRB(12, 0, 12, 8));
      // 日期保留，统计和解释文案按用户要求移除。
      expect(
        tester.widget<Text>(find.text(todayIso())).style?.color,
        tokens.color('sub'),
      );
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(find.text('从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。'), findsNothing);
      expect(find.byKey(const Key('schedule-grouping-setting')), findsNothing);

      expect(find.bySemanticsLabel('刷新日常安排'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.text('查看全部记录与未安排待办'), findsNothing);
      expect(
        tester.widget<ListView>(find.byKey(const Key('schedule-list'))).padding,
        const EdgeInsets.only(top: 4, bottom: 24),
        reason: '移除底部入口后仍为列表保留尾部留白',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'removed schedule summary copy stays absent across every range and grouping',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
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
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(todoRepositoryProvider)
          .add(TodoRecord(id: '', title: '取件', dueDate: todayIso()));
      const removed = <String>['项待处理', '从原记录整理', '待办包含逾期', '习惯只看今天'];
      var page = 0;
      for (final grouping in ScheduleGrouping.values) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              home: TodayPage(
                key: ValueKey<String>('today-page-$page'),
                groupingOverride: grouping,
              ),
            ),
          ),
        );
        page++;
        await tester.pumpAndSettle();
        for (final range in ScheduleRange.values) {
          await tester.tap(
            find.byKey(ValueKey<String>('schedule-range-${range.name}')),
          );
          await tester.pumpAndSettle();
          for (final phrase in removed) {
            expect(
              find.textContaining(phrase),
              findsNothing,
              reason: '${grouping.name}/${range.name} 页头不出现「$phrase」',
            );
          }
          expect(
            find.text('查看全部记录与未安排待办'),
            findsNothing,
            reason: '${grouping.name}/${range.name} 不再显示底部入口',
          );
          // 保留的区块标题 / 日期小标题照常显示（只对「今天」范围成立）。
          if (range == ScheduleRange.today) {
            if (grouping == ScheduleGrouping.module) {
              expect(find.text('到期与逾期待办'), findsOneWidget);
              expect(find.text('今天的习惯'), findsNothing);
            } else {
              expect(
                find.textContaining(' · 1 项'),
                findsOneWidget,
                reason: '按日期分组的「<日期> · N 项」小标题保留',
              );
            }
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  // --------------------------------------------------------------------------
  // PA-1A · 今日时间轴、冲突标注与备选时段卡（设计第三章 §3.3；验收 §6 第 5 条）
  // --------------------------------------------------------------------------

  testWidgets(
    'timeline annotates overlaps and an accepted slot moves only one item',
    (tester) async {
      final harness = await _pa1aHarness(tester);
      final commands = harness.container.read(scheduleCommandsProvider);
      final firstId = _createdEventId(
        await commands.add(
          title: '晨会',
          startDate: '2026-12-07',
          startTime: '10:00',
          endDate: '2026-12-07',
          endTime: '11:00',
        ),
      );
      final secondId = _createdEventId(
        await commands.add(
          title: '评审',
          startDate: '2026-12-07',
          startTime: '10:30',
          endDate: '2026-12-07',
          endTime: '11:30',
        ),
      );
      await _pa1aMount(tester, harness.container);

      // 时间轴按开始时刻排布；冲突标注写明与谁冲突、重叠几分钟。
      expect(
        find.byKey(ValueKey<String>('today-timeline-schedule-$firstId')),
        findsOneWidget,
      );
      expect(find.text('10:00–11:00 · 晨会'), findsOneWidget);
      expect(find.text('10:30–11:30 · 评审'), findsOneWidget);
      expect(find.text('与「评审」冲突（重叠 30 分钟）'), findsOneWidget);
      expect(find.text('与「晨会」冲突（重叠 30 分钟）'), findsOneWidget);

      // 只提示不重排：挂载与标注不改库里的任何一项。
      final before = await commands.store.loadState();
      expect(
        before.events.singleWhere((event) => event.id == firstId).startTime,
        '10:00',
      );
      expect(
        before.events.singleWhere((event) => event.id == secondId).startTime,
        '10:30',
      );

      // 备选卡：目标 = 后开始的一项「评审」；当日两段空档各一个按钮。
      expect(find.text('把「评审」挪到：'), findsOneWidget);
      expect(find.text('08:00–09:00'), findsOneWidget);
      expect(find.text('11:00–12:00'), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey<String>('today-alt-schedule-$secondId-${11 * 60}')),
      );
      await tester.pumpAndSettle();

      expect(find.text('已把「评审」改到 11:00–12:00。'), findsOneWidget);
      expect(find.textContaining('冲突'), findsNothing);
      expect(find.text('11:00–12:00 · 评审'), findsOneWidget);

      // 只改这一项：晨会原样，评审按备选改期。
      final after = await commands.store.loadState();
      final first = after.events.singleWhere((event) => event.id == firstId);
      expect((first.startTime, first.endTime), ('10:00', '11:00'));
      final second = after.events.singleWhere((event) => event.id == secondId);
      expect((second.startTime, second.endTime), ('11:00', '12:00'));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (day, duration, block) in [
    (9, 120, '23:30–24:00'),
    (10, 120, '00:00–01:30'),
    (9, 30, '23:30–24:00'),
  ]) {
    testWidgets('CC-0009 周三夜班预估 $duration 分钟，12 月 $day 日只对完整场次提供备选', (
      tester,
    ) async {
      final harness = await _pa1aHarness(tester, day: day);
      final commands = harness.container.read(scheduleCommandsProvider);
      final date = day == 9 ? '2026-12-09' : '2026-12-10';
      _createdEventId(
        await commands.add(
          title: '交接',
          startDate: date,
          startTime: day == 9 ? '23:15' : '00:00',
          endDate: date,
          endTime: day == 9 ? '23:45' : '00:15',
        ),
      );
      _createdEventId(
        await commands.add(
          title: '晨会',
          startDate: '2026-12-02',
          startTime: '08:00',
          endTime: '09:00',
          repeat: 'weekly',
        ),
      );
      final id = _createdEventId(
        await commands.add(
          title: '夜班',
          startDate: '2026-12-02',
          startTime: '23:30',
          estimatedMinutes: duration,
          repeat: 'weekly',
        ),
      );
      await _pa1aMount(tester, harness.container);
      expect(find.text('$block · 夜班'), findsOneWidget);
      expect(find.text('与「夜班」冲突（重叠 15 分钟）'), findsOneWidget);
      if (duration == 120) {
        expect(find.text('把「夜班」挪到：'), findsNothing);
        expect(
          find.byKey(ValueKey('today-alt-schedule-$id-480')),
          findsNothing,
        );
        expect(find.text('把「交接」挪到：'), findsOneWidget);
      } else {
        // 恰好在午夜结束，次日没有占用，仍可调整完整的半小时。
        expect(find.text('把「夜班」挪到：'), findsOneWidget);
        expect(
          find.byKey(ValueKey('today-alt-schedule-$id-540')),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('CC-0009 每周三改期须确认整组，取消时所有场次和提醒不动', (tester) async {
    final harness = await _pa1aHarness(tester, day: 9);
    final commands = harness.container.read(scheduleCommandsProvider);
    final firstId = _createdEventId(
      await commands.add(
        title: '晨会',
        startDate: '2026-12-09',
        startTime: '10:00',
        endDate: '2026-12-09',
        endTime: '11:00',
      ),
    );
    // 重复日程（每周、有结束时刻、无 endDate）：忽略 endDate（工单 §9.3）。
    final recurringId = _createdEventId(
      await commands.add(
        title: '周会',
        startDate: '2026-12-02',
        startTime: '10:30',
        endTime: '11:30',
        repeat: 'weekly',
      ),
    );
    await _pa1aMount(tester, harness.container);

    // 目标 = 后开始的重复日程「周会」；接受 11:00 空档。
    expect(find.text('把「周会」挪到：'), findsOneWidget);
    await tester.tap(
      find.byKey(
        ValueKey<String>('today-alt-schedule-$recurringId-${11 * 60}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('暂不支持只改本场'), findsOneWidget);
    expect(find.textContaining('包括过去的场次'), findsOneWidget);
    expect(find.textContaining('提醒也会随之调整'), findsOneWidget);

    void checkSeries(ScheduleEvent event, int hour, int minute) {
      for (final day in [2, 9, 16]) {
        final date = '2026-12-${day.toString().padLeft(2, '0')}';
        final timeline = buildTodayTimeline(
          dateKey: date,
          events: [event],
          todos: [],
        );
        expect(timeline.blocks.single.startMinute, hour * 60 + minute);
        final plan = planScheduleReminder(
          event: event,
          settings: const ReminderGlobalSettings(dndEnabled: false),
          zone: const FixedOffsetZone(offsetMinutes: 0),
          nowMs: DateTime.utc(2026, 12, day, 8).millisecondsSinceEpoch,
        );
        expect(
          plan.basePointEpoch,
          DateTime.utc(2026, 12, day, hour, minute).millisecondsSinceEpoch,
        );
      }
    }

    await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
    await tester.pumpAndSettle();
    final before = (await commands.store.loadState()).events.singleWhere(
      (e) => e.id == recurringId,
    );
    checkSeries(before, 10, 30);
    await tester.tap(
      find.byKey(
        ValueKey<String>('today-alt-schedule-$recurringId-${11 * 60}'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认调整整组'));
    await tester.pumpAndSettle();

    final state = await commands.store.loadState();
    final recurring = state.events.singleWhere(
      (event) => event.id == recurringId,
    );
    expect((recurring.startTime, recurring.endTime), ('11:00', '12:00'));
    expect(
      recurring.endDate,
      isNull,
      reason: 'M1：重复日程接受备选不补写 endDate（不把系列起始日伪造成终点）',
    );
    expect(recurring.repeat, 'weekly');
    checkSeries(recurring, 11, 0);
    final stale = await commands.update(
      recurringId,
      expectedEvent: before,
      startTime: '09:00',
    );
    expect(stale.reason, 'plan_conflict');
    checkSeries(
      (await commands.store.loadState()).events.singleWhere(
        (e) => e.id == recurringId,
      ),
      11,
      0,
    );
    final first = state.events.singleWhere((event) => event.id == firstId);
    expect((first.startTime, first.endTime), ('10:00', '11:00'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'keep-as-is closes the suggestion but keeps the conflict annotation',
    (tester) async {
      final harness = await _pa1aHarness(tester);
      final commands = harness.container.read(scheduleCommandsProvider);
      final firstId = _createdEventId(
        await commands.add(
          title: '晨会',
          startDate: '2026-12-07',
          startTime: '10:00',
          endDate: '2026-12-07',
          endTime: '11:00',
        ),
      );
      final secondId = _createdEventId(
        await commands.add(
          title: '评审',
          startDate: '2026-12-07',
          startTime: '10:30',
          endDate: '2026-12-07',
          endTime: '11:30',
        ),
      );
      await _pa1aMount(tester, harness.container);

      await tester.tap(
        find.byKey(
          ValueKey<String>(
            'today-alt-keep-schedule-$firstId|schedule-$secondId',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 提示卡关闭，但时间轴上的冲突标注保留（验收 §6 第 5 条）。
      expect(find.text('把「评审」挪到：'), findsNothing);
      expect(
        find.byKey(ValueKey<String>('today-alt-schedule-$secondId-${11 * 60}')),
        findsNothing,
      );
      expect(find.text('与「评审」冲突（重叠 30 分钟）'), findsOneWidget);
      expect(find.text('与「晨会」冲突（重叠 30 分钟）'), findsOneWidget);

      // 「保留原样」不写库。
      final state = await commands.store.loadState();
      expect(
        state.events.singleWhere((event) => event.id == secondId).startTime,
        '10:30',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'timeline lists unplaced items and a todo alternative moves only that todo',
    (tester) async {
      final harness = await _pa1aHarness(tester);
      final commands = harness.container.read(scheduleCommandsProvider);
      final eventId = _createdEventId(
        await commands.add(
          title: '晨会',
          startDate: '2026-12-07',
          startTime: '10:00',
          endDate: '2026-12-07',
          endTime: '11:00',
        ),
      );
      _createdEventId(await commands.add(title: '团建', startDate: '2026-12-07'));
      final todoRepo = harness.container.read(todoRepositoryProvider);
      final todo = await todoRepo.add(
        const TodoRecord(
          id: '',
          title: '写材料',
          dueDate: '2026-12-07',
          dueTime: '11:30',
          estimatedMinutes: 60,
        ),
      );
      await todoRepo.add(
        const TodoRecord(id: '', title: '无时刻', dueDate: '2026-12-07'),
      );
      await _pa1aMount(tester, harness.container);

      // 待办倒推块：[11:30 − 60, 11:30) = [10:30, 11:30) → 与 10:00–11:00 重叠 30。
      expect(find.text('10:00–11:00 · 晨会'), findsOneWidget);
      expect(find.text('10:30–11:30 · 写材料'), findsOneWidget);
      expect(find.text('与「写材料」冲突（重叠 30 分钟）'), findsOneWidget);
      // 未排入时间轴区：全天日程与无截止时刻的待办如实列出，不标冲突。
      expect(find.text('团建 · 全天日程，没有具体时刻'), findsOneWidget);
      expect(find.text('无时刻 · 待办没有截止时刻'), findsOneWidget);

      // 11:00 后不足一小时，不能把处理计划排到截止时刻之后。
      expect(
        find.byKey(ValueKey<String>('today-alt-todo-${todo.id}-660')),
        findsNothing,
      );
      final store = harness.container.read(todoCommandsProvider).store;
      final before = await store.loadState();
      await tester.tap(
        find.byKey(ValueKey<String>('today-alt-todo-${todo.id}-${8 * 60}')),
      );
      await tester.pumpAndSettle();

      expect(find.text('已把「写材料」改到 08:00–09:00。'), findsOneWidget);
      expect(find.textContaining('冲突'), findsNothing);

      final moved = (await todoRepo.list()).singleWhere(
        (record) => record.id == todo.id,
      );
      expect(moved.dueTime, '11:30');
      expect((await store.loadState()).tasks, before.tasks);
      final plan = (await commands.store.loadState()).events.singleWhere(
        (e) => e.linkedTodoId == todo.id,
      );
      expect(
        (plan.source, plan.startTime, plan.endTime),
        ('plan', '08:00', '09:00'),
      );
      expect(plan.reminder?['mode'], 'off');
      expect(
        find.text('处理计划 08:00–09:00 · 截止 2026-12-07 11:30'),
        findsOneWidget,
      );
      expect(find.text('10:30–11:30 · 写材料'), findsNothing);
      expect(moved.estimatedMinutes, 60, reason: '改期不动预估时长');
      final event = (await commands.store.loadState()).events.singleWhere(
        (item) => item.id == eventId,
      );
      expect((event.startTime, event.endTime), ('10:00', '11:00'));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  // --------------------------------------------------------------------------
  testWidgets('CC-0008 14 点的处理计划挪到 15 点，18 点交付和提醒原样保留', (tester) async {
    final harness = await _pa1aHarness(tester);
    final commands = harness.container.read(scheduleCommandsProvider);
    final store = harness.container.read(todoCommandsProvider).store;
    final todo = await harness.container
        .read(todoRepositoryProvider)
        .add(
          const TodoRecord(
            id: '',
            title: '交报告',
            dueDate: '2026-12-07',
            dueTime: '18:00',
            estimatedMinutes: 60,
          ),
        );
    final before = await store.loadState();
    final created = await commands.addPlanBatch(
      dateKey: '2026-12-07',
      entries: [
        PlanScheduleEntry(
          todoId: todo.id,
          title: todo.title,
          start: 840,
          end: 900,
        ),
      ],
      windowStart: 480,
      windowEnd: 1320,
      today: () => '2026-12-07',
      todos: store,
    );
    expect(created.ok, isTrue);
    final plan = (await commands.store.loadState()).events.single;
    _createdEventId(
      await commands.add(
        title: '会议',
        startDate: '2026-12-07',
        startTime: '13:30',
        endDate: '2026-12-07',
        endTime: '15:00',
      ),
    );
    await _pa1aMount(tester, harness.container);
    expect(find.text('处理计划 14:00–15:00 · 截止 2026-12-07 18:00'), findsOneWidget);
    await tester.tap(
      find.byKey(ValueKey<String>('today-alt-schedule-${plan.id}-900')),
    );
    await tester.pumpAndSettle();
    expect(find.text('处理计划 15:00–16:00 · 截止 2026-12-07 18:00'), findsOneWidget);
    expect(find.textContaining('冲突'), findsNothing);
    expect((await store.loadState()).tasks, before.tasks);
    final moved = (await commands.store.loadState()).events.singleWhere(
      (event) => event.linkedTodoId == todo.id,
    );
    expect(
      (moved.id, moved.startTime, moved.endTime),
      (plan.id, '15:00', '16:00'),
    );
    expect(moved.reminder, plan.reminder);
    final row = find.byKey(ValueKey<String>('today-todo-${todo.id}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('处理计划'), findsOneWidget);
    expect(find.text('2026-12-07 15:00–16:00'), findsOneWidget);
    expect(find.text('截止时刻'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // PA-2A · 「今日规划」入口行（步骤 8；不改既有 5 个 section）
  // --------------------------------------------------------------------------

  testWidgets('今日规划入口仅与有数据的区块共存，点开落本页', (tester) async {
    final harness = await _pa1aHarness(tester);
    // E1 空态只出「今天暂无安排」一张卡（另有用例）→ 这里放一条今天到期的
    // 待办，保持五段既有结构可数。
    await harness.container
        .read(todoRepositoryProvider)
        .add(const TodoRecord(id: '', title: '取件', dueDate: '2026-12-07'));
    await _pa1aMount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-daily-plan-entry')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('today-section-todos')), findsOneWidget);
    for (final key in ['schedule', 'expiry', 'habits', 'sleep']) {
      expect(find.byKey(Key('today-section-$key')), findsNothing);
    }
    await tester.tap(
      find.byKey(const ValueKey<String>('today-daily-plan-entry')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DailyPlanPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仪式开关关 → 今日规划入口行不展示（§5 纪律 #12）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      DailyRitualPrefKeys.enabled: false,
    });
    final harness = await _pa1aHarness(tester);
    await _pa1aMount(tester, harness.container);
    expect(
      find.byKey(const ValueKey<String>('today-daily-plan-entry')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('today-empty')),
      findsOneWidget,
      reason: '空数据时只出空态卡（不因开关关闭而丢空态）',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // --------------------------------------------------------------------------
  // PA-2B · 定时任务中心入口行（工单 §4 测试行 8 第二行）
  // --------------------------------------------------------------------------

  testWidgets('今日页入口行展示下一个即将执行的定时任务（暂停的不算）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        _stRecord(id: 'st_a', title: '交物业费', time: '09:00'),
        _stRecord(id: 'st_b', title: '倒垃圾', time: '08:30'),
        _stRecord(id: 'st_c', title: '每日记账', time: '08:00', paused: true),
      ],
    );
    await _pa1aMount(tester, harness.container);

    final entry = find.byKey(
      const ValueKey<String>('today-scheduled-task-entry'),
    );
    expect(entry, findsOneWidget, reason: '有生效中的任务 → 入口行出现');
    // 固定本地时 2026-12-14 08:00：st_b（今天 08:30）是下一个。
    expect(
      find.descendant(of: entry, matching: find.textContaining('下一步：倒垃圾')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: entry, matching: find.textContaining('每日记账')),
      findsNothing,
      reason: '暂停的任务不参与「下一个即将执行」',
    );
    // 不保证准点（评审 C5）：入口行第二行带同一份短句。
    expect(
      find.descendant(
        of: entry,
        matching: find.byKey(
          const ValueKey<String>('today-scheduled-task-timing'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: entry,
        matching: find.text(kScheduledTaskTimingShort),
      ),
      findsOneWidget,
      reason: '「到点后等下一次打开应用或后台扫描才执行」如实写在入口行上',
    );

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(ScheduledTaskCenterPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('没有生效中的定时任务 → 今日页不渲染入口行（不白占位）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        _stRecord(id: 'st_c', title: '每日记账', time: '08:00', paused: true),
      ],
    );
    await _pa1aMount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-scheduled-task-entry')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('today-empty')),
      findsOneWidget,
      reason: '五源都空 → 空态卡照常',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('已执行完 / 已过期的一次性任务不进入口行（评审 C2）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final doneAt = DateTime(2026, 12, 13, 9).millisecondsSinceEpoch;
    final expiredAt = DateTime(2026, 12, 11, 9).millisecondsSinceEpoch;
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        _stRecord(
          id: 'st_done',
          title: '昨天的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: doneAt,
          lastRunAt: doneAt,
          lastResult: scheduledTaskResultSuccess,
        ),
        _stRecord(
          id: 'st_exp',
          title: '过期的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: expiredAt,
          consumedThrough: expiredAt,
          lastResult: scheduledTaskResultFailed,
        ),
      ],
    );
    await _pa1aMount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-scheduled-task-entry')),
      findsNothing,
      reason: '只剩已结束的一次性任务 → 没有「下一个即将执行」，不白占位',
    );
    expect(find.textContaining('昨天的一次性提醒'), findsNothing);
    expect(find.textContaining('过期的一次性提醒'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('生效中任务里混着已结束的一次性任务 → 入口行只取真正生效中的那条', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final doneAt = DateTime(2026, 12, 13, 9).millisecondsSinceEpoch;
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        _stRecord(
          id: 'st_done',
          title: '昨天的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: doneAt,
          lastRunAt: doneAt,
          lastResult: scheduledTaskResultSuccess,
        ),
        _stRecord(id: 'st_b', title: '倒垃圾', time: '08:30'),
      ],
    );
    await _pa1aMount(tester, harness.container);

    final entry = find.byKey(
      const ValueKey<String>('today-scheduled-task-entry'),
    );
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.textContaining('下一步：倒垃圾')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: entry, matching: find.textContaining('昨天的一次性提醒')),
      findsNothing,
      reason: '已执行完的一次性任务不会成为「下一个即将执行」',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('生效中任务的触发规则缺字段 → 入口行如实写「下次执行时间算不出来」', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // 每周任务缺「周几」：落盘形状合法（记缺口），但读侧投影算不出时间。
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        _stRecord(
          id: 'st_gap',
          title: '每周提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatWeekly,
        ),
      ],
    );
    await _pa1aMount(tester, harness.container);

    final entry = find.byKey(
      const ValueKey<String>('today-scheduled-task-entry'),
    );
    expect(entry, findsOneWidget, reason: '有生效中任务 → 入口行仍出现');
    expect(
      find.descendant(of: entry, matching: find.textContaining('每周提醒')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: entry, matching: find.textContaining('下次执行时间算不出来')),
      findsOneWidget,
      reason: '算不出下次时间不伪装成一个时间（T5 点名的分支）',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('定时任务读失败 → 今日页不渲染入口行，其余 section 照常（不伪装成没有任务）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final harness = await _scheduledTaskEntryHarness(
      tester,
      const <ScheduledTaskRecord>[],
      brokenValue: '{这是坏的定时任务 JSON',
    );
    await _pa1aMount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-scheduled-task-entry')),
      findsNothing,
      reason: '读失败不渲染入口行（读态由中心页如实显示）',
    );
    expect(
      find.byKey(const ValueKey<String>('today-empty')),
      findsOneWidget,
      reason: '其余来源不受影响（五源都空 → 空态卡）',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('一次性任务执行点已过、仍在补发窗口内 → 入口行写「等下一次…补发」（评审 C9）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final harness = await _scheduledTaskEntryHarness(
      tester,
      <ScheduledTaskRecord>[
        // 执行点 = 昨天 09:00（建立于昨天 08:00）：已过、但在 1 天补发窗口内
        // → 下一次扫描会补发。
        _stRecord(
          id: 'st_wait',
          title: '昨天的一次性提醒',
          time: '09:00',
          repeat: scheduledTaskRepeatNone,
          createdAt: DateTime(2026, 12, 13, 8).millisecondsSinceEpoch,
        ),
      ],
    );
    await _pa1aMount(tester, harness.container);

    final entry = find.byKey(
      const ValueKey<String>('today-scheduled-task-entry'),
    );
    expect(entry, findsOneWidget);
    expect(
      find.descendant(
        of: entry,
        matching: find.textContaining('2026-12-13 09:00（等下一次打开应用或后台扫描时补发）'),
      ),
      findsOneWidget,
      reason: '不写「下次执行时间算不出来」（那与下一次扫描会补发的事实相反）',
    );
    expect(
      find.descendant(
        of: entry,
        matching: find.textContaining('scheduled_task_next_run'),
      ),
      findsNothing,
      reason: '不暴露内部原因码',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// PA-1A 夹具：固定本地日为 2026-12-07（时间轴只认「今天」）。
Future<({ProviderContainer container})> _pa1aHarness(
  WidgetTester tester, {
  int day = 7,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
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
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      scheduleClockProvider.overrideWithValue(
        () => DateTime(2026, 12, day, 12),
      ),
    ],
  );
  addTearDown(container.dispose);
  return (container: container);
}

Future<void> _pa1aMount(
  WidgetTester tester,
  ProviderContainer container,
) async {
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
}

String _createdEventId(CommandOutcome outcome) {
  expect(outcome.ok, isTrue, reason: '造数：日程创建失败（${outcome.reason}）');
  final data = outcome.data! as Map<String, dynamic>;
  return (data['event']! as Map<String, dynamic>)['id']! as String;
}

/// PA-2B · 造一条定时任务（默认每天某时刻；暂停 / 一次性 / 执行结果可选）。
ScheduledTaskRecord _stRecord({
  required String id,
  required String title,
  required String time,
  bool paused = false,
  String repeat = scheduledTaskRepeatDaily,
  int? createdAt,
  int? lastRunAt,
  int? consumedThrough,
  String? lastResult,
}) {
  final created =
      createdAt ?? DateTime(2026, 12, 10, 8, 0).millisecondsSinceEpoch;
  return ScheduledTaskRecord(
    id: id,
    title: title,
    trigger: ScheduledTaskTrigger(repeat: repeat, time: time),
    actionKind: scheduledTaskActionRemind,
    action: const <String, dynamic>{},
    status: paused ? scheduledTaskStatusPaused : scheduledTaskStatusActive,
    createdAt: created,
    updatedAt: created,
    lastRunAt: lastRunAt,
    consumedThrough: consumedThrough,
    lastResult: lastResult,
  );
}

/// PA-2B · 入口行夹具：固定本地时钟 2026-12-14 08:00（周一）。
///
/// 读侧投影用设备本地时区（生产装配），但时钟固定在本地 12-14 08:00 →
/// 「下一个即将执行」的选择在任何真实时区下都确定（st_b 今天 08:30）。
///
/// [brokenValue] 非空 = 把定时任务键写成这段坏内容（造读失败；不写 [tasks]）。
Future<({ProviderContainer container})> _scheduledTaskEntryHarness(
  WidgetTester tester,
  List<ScheduledTaskRecord> tasks, {
  String? brokenValue,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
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
  if (brokenValue != null) {
    raw.seed(StorageKeys.scheduledTasks, brokenValue);
  } else {
    await session.service.scheduledTaskStore.mutate(
      (current) => <ScheduledTaskRecord>[...current, ...tasks],
    );
  }
  coreNow = () => DateTime(2026, 12, 14, 8, 0);
  addTearDown(() => coreNow = DateTime.now);
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      scheduleClockProvider.overrideWithValue(() => DateTime(2026, 12, 14, 8)),
    ],
  );
  addTearDown(container.dispose);
  return (container: container);
}
