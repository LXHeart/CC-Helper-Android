import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart' show DailyRitualPrefKeys;
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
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
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/round_icon_button.dart';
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
      expect(find.text('没有临期或过期的物品'), findsOneWidget);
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
      await tester.pageBack();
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
      expect(find.text('没有临期或过期的物品'), findsOneWidget);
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

      // 分组卡：两行共用同一张 card 色、r-xl 圆角的无描边 Material。
      final card1 = tester
          .element(row1)
          .findAncestorWidgetOfExactType<Material>()!;
      final card2 = tester
          .element(row2)
          .findAncestorWidgetOfExactType<Material>()!;
      expect(identical(card1, card2), isTrue);
      expect(card1.color, tokens.color('card'));
      expect(card1.borderRadius, BorderRadius.all(tokens.radius('r-xl')));

      // 分隔线：段内一条 line 色 1px 线，左缩进 54（16+24+14）、右 16。
      final divider = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.color == tokens.color('line') &&
            (w.constraints?.maxHeight ?? 0) == 1,
      );
      expect(divider, findsOneWidget);
      final dividerPad = tester
          .element(divider)
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(
        dividerPad.padding,
        const EdgeInsets.only(
          left: AppSpacing.sp4 + 24 + 14,
          right: AppSpacing.sp4,
        ),
      );
      expect(tester.getSize(divider).height, 1);

      // 未完成待办用空框，直接完成有明确动作名。
      expect(find.byKey(Key('schedule-unchecked-${first.id}')), findsOneWidget);
      expect(find.byKey(Key('schedule-complete-${first.id}')), findsOneWidget);

      // 行排版：标题 17/500 主文字色，副行只留 reason（13px sub 色）。
      final titleStyle = tester.widget<Text>(find.text('甲待办')).style!;
      expect(titleStyle.fontSize, AppFontScale.rowTitle.size);
      expect(titleStyle.fontWeight, FontWeight.w500);
      expect(titleStyle.color, tokens.color('text'));
      final subStyle = tester
          .widget<Text>(find.text('待办 · 已逾期 · $yesterday'))
          .style!;
      expect(subStyle.fontSize, AppFontScale.micro.size);
      expect(subStyle.color, tokens.color('sub'));
      expect(find.text('查看并处理'), findsNothing);

      // 区块标题 .sec-title：14/600 sub 色，padding 18px 16px 8px。
      final secTitle = tester.widget<Text>(find.text('到期与逾期待办')).style!;
      expect(secTitle.fontSize, AppFontScale.bodySmall.size);
      expect(secTitle.fontWeight, FontWeight.w600);
      expect(secTitle.color, tokens.color('sub'));
      final secPad = tester
          .element(find.text('到期与逾期待办'))
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(
        secPad.padding,
        const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          18,
          AppSpacing.sp4,
          AppSpacing.sp2,
        ),
      );

      // 日期保留，统计和解释文案按用户要求移除。
      expect(
        tester.widget<Text>(find.text(todayIso())).style?.color,
        tokens.color('sub'),
      );
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(find.text('从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。'), findsNothing);
      expect(find.byKey(const Key('schedule-grouping-setting')), findsNothing);

      // 顶栏：刷新是 20px 线性图标的圆钮；本页作根路由时无返回钮。
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is RoundIconButton && w.icon == 'refresh' && w.iconSize == 20,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is RoundIconButton && w.icon == 'back'),
        findsNothing,
      );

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
              expect(find.text('今天的习惯'), findsOneWidget);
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

  testWidgets(
    'recurring event keeps endDate null after accepting an alternative',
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
      // 重复日程（每周、有结束时刻、无 endDate）：忽略 endDate（工单 §9.3）。
      final recurringId = _createdEventId(
        await commands.add(
          title: '周会',
          startDate: '2026-12-07',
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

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
      final first = state.events.singleWhere((event) => event.id == firstId);
      expect((first.startTime, first.endTime), ('10:00', '11:00'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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

      // 目标 = 后开始的待办；点 08:00 空档 → 倒推块 [08:00, 09:00)，
      // 即新截止时刻 09:00（待办块 = [dueTime − 时长, dueTime)）。
      await tester.tap(
        find.byKey(ValueKey<String>('today-alt-todo-${todo.id}-${8 * 60}')),
      );
      await tester.pumpAndSettle();

      expect(find.text('已把「写材料」改到 08:00–09:00。'), findsOneWidget);
      expect(find.textContaining('冲突'), findsNothing);

      final moved = (await todoRepo.list()).singleWhere(
        (record) => record.id == todo.id,
      );
      expect(moved.dueTime, '09:00');
      expect(moved.estimatedMinutes, 60, reason: '改期不动预估时长');
      final event = (await commands.store.loadState()).events.singleWhere(
        (item) => item.id == eventId,
      );
      expect((event.startTime, event.endTime), ('10:00', '11:00'));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  // --------------------------------------------------------------------------
  // PA-2A · 「今日规划」入口行（步骤 8；不改既有 5 个 section）
  // --------------------------------------------------------------------------

  testWidgets('今日规划入口行与既有五个 section 共存，点开落本页', (tester) async {
    final harness = await _pa1aHarness(tester);
    await _pa1aMount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-daily-plan-entry')),
      findsOneWidget,
    );
    const sectionTitles = <String>['到期与逾期待办', '今天的日程', '物品到期', '今天的习惯', '昨晚睡眠'];
    var sectionCount = 0;
    for (final title in sectionTitles) {
      final matches = find.text(title);
      expect(matches, findsOneWidget, reason: '既有 section「$title」与入口行共存、结构不变');
      sectionCount += matches.evaluate().length;
    }
    // T5：不只逐个标题在场，还按**结构键**数 section——多插一个 section /
    // 复制一份再删另一份标题的组合改动都能被证伪（既有 5 个 + 入口行 1 行）。
    final sectionKeys = tester
        .widgetList<Widget>(
          find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'today-section-',
                ),
          ),
        )
        .map((widget) => (widget.key! as ValueKey<String>).value)
        .toSet();
    expect(sectionKeys, <String>{
      'today-section-todos',
      'today-section-schedule',
      'today-section-expiry',
      'today-section-habits',
      'today-section-sleep',
    }, reason: '结构槽位与五个既有 section 一一对应');
    expect(sectionKeys, hasLength(5), reason: '既有 section 数不变（工单 §4 测试行 8）');
    expect(sectionCount, 5, reason: '标题数也是 5（与结构键互相印证）');
    expect(
      sectionCount +
          find
              .byKey(const ValueKey<String>('today-daily-plan-entry'))
              .evaluate()
              .length,
      6,
      reason: '5 个 section + 入口行共存',
    );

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
    expect(find.text('到期与逾期待办'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// PA-1A 夹具：固定本地日为 2026-12-07（时间轴只认「今天」）。
Future<({ProviderContainer container})> _pa1aHarness(
  WidgetTester tester,
) async {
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
      scheduleClockProvider.overrideWithValue(() => DateTime(2026, 12, 7, 12)),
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
