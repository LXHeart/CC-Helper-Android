// ============================================================================
// 体重 / 习惯详情页脚与习惯历史补打卡交互回归。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart'
    show
        HabitsCommands,
        errHabitBeforeCreation,
        errHabitFutureDate,
        errHabitInvalidDate,
        habitTodayKey;
import 'package:cc_helper_app/agent/domain_models.dart' show WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedWeightRepository, StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/habit/habit.dart' as habit_fn;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show habitsListProvider, weightListProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterModule;
import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

Future<StorageSession> _session(FakeRawStore store) async {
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Map<String, dynamic> _mainEnvelope(List<Map<String, dynamic>> weights) =>
    <String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[],
      'items': <dynamic>[],
      'weights': weights,
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    };

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 8, 9);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  testWidgets('体重详情不显示对话修改页脚', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope(<Map<String, dynamic>>[])));
    final session = await _session(store);
    await PersistedWeightRepository(session: session).add(
      const WeightEntry(id: 'w1', grams: 65000, dateKey: '2026-12-07'),
    );
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(weightListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleDetailPage(
            module: DataCenterModule.weight,
            id: 'w1',
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('到对话中修改这条'), findsNothing);
    expect(find.byKey(const Key('dc-detail-footer')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('习惯详情不显示对话修改页脚', (tester) async {
    final store = FakeRawStore();
    final session = await _session(store);
    final created = await HabitsCommands(
      session.service.habitsStore,
    ).create(name: '每日步行');
    final result = created.data! as Map<String, dynamic>;
    final habit = result['habit']! as Map<String, dynamic>;
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(habitsListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: ModuleDetailPage(
            module: DataCenterModule.habits,
            id: habit['id']! as String,
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('到对话中修改这条'), findsNothing);
    expect(find.byKey(const Key('dc-detail-footer')), findsNothing);
    expect(find.text('设为系统闹钟'), findsNothing);
    expect(find.text('打卡历史'), findsOneWidget);
    expect(find.byType(HabitHistoryCalendar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('历史日历补卡、撤销重算连续天数；创建前与未来格不可点，深色无溢出', (tester) async {
    final store = FakeRawStore();
    final session = await _session(store);
    coreNow = () => DateTime(2026, 12, 6, 9);
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final commands = HabitsCommands(session.service.habitsStore);
    final created = await commands.create(name: '每日步行');
    final habit = created.data! as Map<String, dynamic>;
    final habitMap = habit['habit']! as Map<String, dynamic>;
    coreNow = () => DateTime(2026, 12, 8, 9);
    final id = habitMap['id']! as String;
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await container.read(habitsListProvider.future);
    final today = habitTodayKey();
    final todayOrdinal = habit_fn.habitDayOrdinal(today)!;
    final yesterday = habit_fn.habitOrdinalToDateKey(todayOrdinal - 1);
    final beforeCreation = habit_fn.habitOrdinalToDateKey(todayOrdinal - 3);
    final creationDayCheckin = await commands.checkInOnDate(
      id,
      habitMap['createdAtLocalDay']! as String,
    );
    expect(
      creationDayCheckin.ok,
      isTrue,
      reason: '创建日打卡作为历史连续链起点',
    );
    final beforeCreationCheckin = await commands.checkInOnDate(
      id,
      beforeCreation,
    );
    expect(
      beforeCreationCheckin.ok,
      isFalse,
      reason: '创建日之前直接调用应被命令层拒绝',
    );
    // 创建和补卡后等待 provider 的新读完成，再挂载详情页。
    await container.read(habitsListProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.dark),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: ModuleDetailPage(module: DataCenterModule.habits, id: id),
        ),
      ),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);

    final scrollable = find.descendant(
      of: find.byType(ModuleDetailPage),
      matching: find.byType(Scrollable),
    ).first;
    final yesterdayCell = find.byKey(
      ValueKey<String>('habit-calendar-$yesterday'),
    );
    await tester.scrollUntilVisible(yesterdayCell, 180, scrollable: scrollable);
    // 月历在窄屏下为保证日期热区至少 44dp 会横向滚动；先让目标格完整进入
    // 可视区域，避免测试把手势发到被滚动视口裁剪的格子上。
    await tester.ensureVisible(yesterdayCell);
    await tester.pumpAndSettle();
    await tester.tap(yesterdayCell);
    await _settle(tester);
    expect(find.text('已补打 $yesterday 的卡。'), findsOneWidget);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map((c) => c.dateKey),
      containsAll(<String>['2026-12-06', yesterday]),
    );
    expect(
      find.text('连续 2 天'),
      findsOneWidget,
      reason: '创建日与昨日构成连续两天',
    );
    // 成功提示会改变详情页可视高度，滚动列表可能回收视口外的日历格；
    // 再次读取样式前重新将目标格带入列表和横向视口。
    await tester.scrollUntilVisible(yesterdayCell, 180, scrollable: scrollable);
    await tester.ensureVisible(yesterdayCell);
    await tester.pumpAndSettle();
    expect(yesterdayCell, findsOneWidget);
    final afterCheckin = tester.widget<Container>(yesterdayCell);
    expect((afterCheckin.decoration! as BoxDecoration).color, AppTokens.dark.color('blue-bg'));

    await tester.ensureVisible(yesterdayCell);
    await tester.tap(yesterdayCell);
    await _settle(tester);
    expect(find.text('已撤销 $yesterday 的打卡。'), findsOneWidget);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map((c) => c.dateKey),
      containsAll(<String>['2026-12-06']),
    );
    expect(
      find.text('连续 0 天'),
      findsOneWidget,
      reason: '撤销昨日后昨日断开，较早的创建日不属于当前连续段',
    );
    expect(find.text('0 天'), findsOneWidget);

    final beforeCell = find.byKey(
      ValueKey<String>('habit-calendar-$beforeCreation'),
    );
    await tester.scrollUntilVisible(beforeCell, 180, scrollable: scrollable);
    await tester.ensureVisible(beforeCell);
    await tester.pumpAndSettle();
    await tester.tap(beforeCell);
    await _settle(tester);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map((c) => c.dateKey),
      containsAll(<String>['2026-12-06']),
    );
    final futureCell = find.byKey(
      ValueKey<String>(
        'habit-calendar-${habit_fn.habitOrdinalToDateKey(todayOrdinal + 1)}',
      ),
    );
    await tester.scrollUntilVisible(futureCell, 180, scrollable: scrollable);
    await tester.ensureVisible(futureCell);
    await tester.pumpAndSettle();
    await tester.tap(futureCell);
    await _settle(tester);
    expect(
      (await session.service.habitsStore.loadState()).checkins.map((c) => c.dateKey),
      containsAll(<String>['2026-12-06']),
    );
    expect(tester.takeException(), isNull);
  });

  test('指定日期校验拒绝未来、创建日前及非法日期，且不写盘', () async {
    final store = FakeRawStore();
    final session = await _session(store);
    final commands = HabitsCommands(session.service.habitsStore);
    coreNow = () => DateTime(2026, 12, 7, 9);
    final created = await commands.create(name: '每日步行');
    coreNow = () => DateTime(2026, 12, 8, 9);
    final createdHabit =
        (created.data! as Map<String, dynamic>)['habit']! as Map<String, dynamic>;
    final id = createdHabit['id']! as String;
    store.writeLog.clear();

    expect(
      (await commands.checkInOnDate(id, '2026-12-09')).reason,
      errHabitFutureDate,
    );
    expect(
      (await commands.checkInOnDate(id, '2026-12-06')).reason,
      errHabitBeforeCreation,
    );
    expect(
      (await commands.checkInOnDate(id, '2026-02-30')).reason,
      errHabitInvalidDate,
    );
    expect(
      (await commands.uncheckOnDate(id, '2026-12-09')).reason,
      errHabitFutureDate,
    );
    expect(
      (await commands.uncheckOnDate(id, '2026-12-06')).reason,
      errHabitBeforeCreation,
    );
    expect(
      (await commands.uncheckOnDate(id, '2026-02-30')).reason,
      errHabitInvalidDate,
    );
    expect(
      store.writeLog.where((key) => key == StorageKeys.habits),
      isEmpty,
      reason: '补卡与撤销日期边界拒绝均不应写入习惯信封',
    );

    final checked = await commands.checkInOnDate(id, '2026-12-07');
    expect(checked.ok, isTrue);
    expect(
      (checked.data! as Map<String, dynamic>)['alreadyChecked'],
      isFalse,
    );
    store.writeLog.clear();
    final duplicate = await commands.checkInOnDate(id, '2026-12-07');
    expect(duplicate.ok, isTrue);
    expect(
      (duplicate.data! as Map<String, dynamic>)['alreadyChecked'],
      isTrue,
    );
    expect((await session.service.habitsStore.loadState()).checkins, hasLength(1));
    expect(
      store.writeLog.where((key) => key == StorageKeys.habits),
      isEmpty,
      reason: '重复补卡返回幂等成功但不写习惯信封',
    );
    final undone = await commands.uncheckOnDate(id, '2026-12-07');
    expect(undone.ok, isTrue);
    expect(
      (undone.data! as Map<String, dynamic>)['wasChecked'],
      isTrue,
    );
    store.writeLog.clear();
    final repeatedUndo = await commands.uncheckOnDate(id, '2026-12-07');
    expect(repeatedUndo.ok, isTrue);
    expect(
      (repeatedUndo.data! as Map<String, dynamic>)['wasChecked'],
      isFalse,
    );
    expect((await session.service.habitsStore.loadState()).checkins, isEmpty);
    expect(
      store.writeLog.where((key) => key == StorageKeys.habits),
      isEmpty,
      reason: '重复撤销返回未操作但不写习惯信封',
    );
    store.writeLog.clear();
    final repeatedUndoAfterWrite = await commands.uncheckOnDate(id, '2026-12-07');
    expect(repeatedUndoAfterWrite.ok, isTrue);
    expect(
      (repeatedUndoAfterWrite.data! as Map<String, dynamic>)['wasChecked'],
      isFalse,
    );
    expect(
      store.writeLog.where((key) => key == StorageKeys.habits),
      isEmpty,
      reason: '连续重复撤销依旧保持无写入',
    );
  });
}
