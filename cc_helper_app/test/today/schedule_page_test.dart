import 'dart:async';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 包住假存储：待办键被写过之后，把**下一次对待办键的读取**挂在 Completer 上。
///
/// 目的：假存储下写后重读可能一帧内就完成 → 观察不到「带着旧值的加载中」。
class _PushRecorder extends NavigatorObserver {
  int pushedCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedCount++;
    super.didPush(route, previousRoute);
  }
}

class _GatedStore implements RawStore {
  _GatedStore(this._inner);

  final FakeRawStore _inner;

  bool _armed = false;
  bool _written = false;
  Completer<void>? _blocked;

  /// 是否正有一次读被挡住。
  bool get isBlocked => _blocked != null;

  /// 在**下一次待办或习惯键写入成功之后**挡住紧随其后的域键读取。
  ///
  /// ⚠️ 清掉旧的 `_written`：造数阶段的写入不能被误当成「要挡的那次」，
  ///   否则写路径自己的读会被挡住（读改写死锁 / 观察窗口错位）。
  void arm() {
    _armed = true;
    _written = false;
  }

  /// 放行被挡住的读取。
  void release() {
    final blocked = _blocked;
    _blocked = null;
    blocked?.complete();
  }

  @override
  Future<RawRead> read(String key) async {
    if ((key == StorageKeys.todo || key == StorageKeys.habits) &&
        _armed &&
        _written) {
      _armed = false;
      _written = false;
      final blocked = Completer<void>();
      _blocked = blocked;
      await blocked.future;
    }
    return _inner.read(key);
  }

  @override
  Future<bool> write(String key, Object value) async {
    final ok = await _inner.write(key, value);
    if ((key == StorageKeys.todo || key == StorageKeys.habits) && ok) {
      _written = true;
    }
    return ok;
  }

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<RawReadState> removeState(String key) => _inner.removeState(key);

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _inner.transaction(action);
}

void main() {
  testWidgets(
    'habit rows toggle inline and keep the action from opening details',
    (tester) async {
      final savedClock = coreNow;
      coreNow = () => DateTime(2026, 12, 7, 12);
      addTearDown(() => coreNow = savedClock);
      final pushes = _PushRecorder();
      final f = await fixture(tester);
      final commands = f.container.read(habitsCommandsProvider);
      final outcome = await commands.create(name: '晨间阅读');
      expect(outcome.ok, isTrue);
      final habit =
          (outcome.data! as Map<String, dynamic>)['habit']
              as Map<String, dynamic>;
      final id = habit['id'] as String;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            navigatorObservers: <NavigatorObserver>[pushes],
            home: const TodayPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final action = find.byKey(Key('schedule-habit-action-$id'));
      expect(action, findsOneWidget);
      expect(find.byKey(Key('schedule-habit-check-$id')), findsOneWidget);
      expect(find.text('晨间阅读'), findsOneWidget);
      final pushesBeforeTap = pushes.pushedCount;
      await tester.tap(action);
      expect(
        pushes.pushedCount,
        pushesBeforeTap,
        reason: '点击习惯动作不增加路由，不能打开详情页',
      );
      expect(find.byType(ModuleDetailPage), findsNothing);
      await tester.pumpAndSettle();
      expect(find.textContaining('今天已打卡'), findsOneWidget);
      expect(
        (await commands.store.loadState()).checkins.any(
          (item) => item.habitId == id && item.dateKey == '2026-12-07',
        ),
        isTrue,
        reason: '日程行操作写入今日打卡',
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.textContaining('今天未打卡'), findsOneWidget);
      expect(
        (await commands.store.loadState()).checkins.where(
          (item) => item.habitId == id && item.dateKey == '2026-12-07',
        ),
        isEmpty,
        reason: '再次点击撤销今日打卡',
      );
      f.raw.failWriteKeys.add(StorageKeys.habits);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('习惯数据没能写进去，可以再试一次。'), findsOneWidget);
      expect(find.textContaining('今天未打卡'), findsOneWidget);
      expect(pushes.pushedCount, pushesBeforeTap, reason: '失败后仍不触发详情路由');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'habit action blocks repeat taps while saving and does not open details',
    (tester) async {
      final savedClock = coreNow;
      coreNow = () => DateTime(2026, 12, 7, 12);
      addTearDown(() => coreNow = savedClock);
      final gated = _GatedStore(FakeRawStore());
      final f = await fixture(tester, rawStore: gated);
      final commands = f.container.read(habitsCommandsProvider);
      final created = await commands.create(name: '晨练');
      expect(created.ok, isTrue);
      final id =
          ((created.data! as Map<String, dynamic>)['habit']
                  as Map<String, dynamic>)['id']
              as String;
      final pushes = _PushRecorder();
      gated.arm();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            navigatorObservers: <NavigatorObserver>[pushes],
            home: const TodayPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final action = find.byKey(Key('schedule-habit-action-$id'));
      final pushesBeforeTap = pushes.pushedCount;
      await tester.tap(action);
      var frames = 0;
      while (!gated.isBlocked && frames < 60) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
      }
      expect(gated.isBlocked, isTrue, reason: '写后重读在途窗口可观测');
      expect(find.byTooltip('保存中…'), findsOneWidget);
      await tester.tap(action);
      await tester.pump();
      expect(pushes.pushedCount, pushesBeforeTap, reason: '在途点击不穿透并开详情');
      gated.release();
      await tester.pumpAndSettle();
      expect(find.textContaining('今天已打卡'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'widget scope and local grouping do not overwrite the saved app preference',
    (tester) async {
      final f = await fixture(tester);
      final todo = f.container.read(todoRepositoryProvider);
      final task = await todo.add(
        const TodoRecord(id: '', title: '明天处理', dueDate: '2026-12-08'),
      );
      await todo.add(
        const TodoRecord(id: '', title: '今天处理', dueDate: '2026-12-07'),
      );
      await mount(
        tester,
        f.container,
        initialRange: ScheduleRange.next7Days,
        groupingOverride: ScheduleGrouping.date,
      );
      expect(row('todo', task.id), findsOneWidget);
      expect(find.text('今天处理'), findsNothing);
      expect(find.text('2026-12-08 · 周二 · 1 项'), findsOneWidget);
      expect(
        f.container.read(scheduleGroupingProvider).asData!.value,
        ScheduleGrouping.module,
      );
      expect(find.byKey(const Key('schedule-grouping-setting')), findsNothing);
      expect(
        find.byKey(const Key('schedule-local-grouping-module')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('schedule-local-grouping-date')),
        findsNothing,
      );
      expect(
        f.container.read(scheduleGroupingProvider).asData!.value,
        ScheduleGrouping.module,
      );
      expect(
        (await f.container.read(schedulePrefsProvider.future))
            .getString(SettingsPrefKeys.scheduleGrouping),
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'settings grouping preserves schedule scope, source IDs and business bytes',
    (tester) async {
      final f = await fixture(tester);
      final todo = f.container.read(todoRepositoryProvider);
      final itemRepo = f.container.read(expiryRepositoryProvider);
      final first = await todo.add(
        const TodoRecord(
          id: '',
          title: '取快递',
          dueDate: '2026-12-08',
          dueTime: '18:00',
        ),
      );
      final second = await todo.add(
        const TodoRecord(id: '', title: '缴网费', dueDate: '2026-12-09'),
      );
      final undated = await todo.add(const TodoRecord(id: '', title: '未安排'));
      final item = await itemRepo.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: '',
          categoryName: '',
          directExpiryDate: '2026-12-08',
        ),
      );
      await mount(tester, f.container);
      await tester.tap(find.byKey(const Key('schedule-range-next7Days')));
      await tester.pumpAndSettle();
      final before = f.raw.disk;
      final firstRow = row('todo', first.id);
      final secondRow = row('todo', second.id);
      final itemRow = row('expiry', item.id);
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(row('todo', undated.id), findsNothing);
      final moduleCard = tester
          .element(firstRow)
          .findAncestorWidgetOfExactType<Material>();
      expect(
        identical(
          moduleCard,
          tester.element(secondRow).findAncestorWidgetOfExactType<Material>(),
        ),
        isTrue,
      );
      await chooseGrouping(tester, 'date');
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(firstRow, findsOneWidget);
      expect(secondRow, findsOneWidget);
      expect(itemRow, findsOneWidget);
      expect(
        identical(
          tester.element(firstRow).findAncestorWidgetOfExactType<Material>(),
          tester.element(itemRow).findAncestorWidgetOfExactType<Material>(),
        ),
        isTrue,
      );
      expect(find.text('2026-12-08 · 周二 · 2 项'), findsOneWidget);
      expect(find.text('今天的习惯'), findsNothing);
      expect(f.raw.disk, before);
      await chooseGrouping(tester, 'module');
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(f.raw.disk, before);
      await tester.tap(find.byKey(const Key('schedule-range-undated')));
      await tester.pumpAndSettle();
      expect(row('todo', undated.id), findsOneWidget);
      expect(itemRow, findsNothing);
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'complete and undo use exact source ID; failed save keeps source visible',
    (tester) async {
      final f = await fixture(tester);
      final repo = f.container.read(todoRepositoryProvider);
      final first = await repo.add(
        const TodoRecord(id: '', title: '取件', dueDate: '2026-12-07'),
      );
      final second = await repo.add(
        const TodoRecord(id: '', title: '取件', dueDate: '2026-12-07'),
      );
      await mount(tester, f.container);
      await tester.tap(find.byKey(Key('schedule-complete-${second.id}')));
      await tester.pumpAndSettle();
      expect(row('todo', first.id), findsOneWidget);
      expect(row('todo', second.id), findsNothing);
      expect(
        (await repo.list()).singleWhere((r) => r.id == second.id).completedAt,
        isNotNull,
      );
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(row('todo', second.id), findsOneWidget);
      expect(
        (await repo.list()).singleWhere((r) => r.id == second.id).completedAt,
        isNull,
      );
      f.raw.failWriteKeys.add(StorageKeys.todo);
      await tester.tap(find.byKey(Key('schedule-complete-${first.id}')));
      await tester.pumpAndSettle();
      expect(row('todo', first.id), findsOneWidget);
      expect(find.text('待办没能写进去，可以再试一次。'), findsOneWidget);
      expect(
        (await repo.list()).singleWhere((r) => r.id == first.id).completedAt,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'completing a todo never flashes the reading placeholder and keeps other rows',
    (tester) async {
      final gated = _GatedStore(FakeRawStore());
      final f = await fixture(tester, rawStore: gated);
      final repo = f.container.read(todoRepositoryProvider);
      final first = await repo.add(
        const TodoRecord(id: '', title: '取件', dueDate: '2026-12-07'),
      );
      final second = await repo.add(
        const TodoRecord(id: '', title: '缴网费', dueDate: '2026-12-07'),
      );
      await mount(tester, f.container);
      expect(row('todo', first.id), findsOneWidget);
      expect(row('todo', second.id), findsOneWidget);

      // 挡住写后重读：重读在途的这一段就是曾经闪「正在读取…」的窗口。
      gated.arm();
      await tester.tap(find.byKey(Key('schedule-complete-${first.id}')));
      var frames = 0;
      void expectStableFrame() {
        expect(
          find.text('正在读取…'),
          findsNothing,
          reason: '第 $frames 帧：刷新期间不换成「正在读取…」',
        );
        expect(
          row('todo', second.id),
          findsOneWidget,
          reason: '第 $frames 帧：其余待办仍在',
        );
        expect(find.text('待办读取失败'), findsNothing);
      }

      while (!gated.isBlocked && frames < 60) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
        expectStableFrame();
      }
      expect(gated.isBlocked, isTrue, reason: '待办重读被挡住，中间帧可观察');
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
        expectStableFrame();
      }

      // 放行重读：该条消失，其余待办还在。
      gated.release();
      await tester.pumpAndSettle();
      expect(row('todo', first.id), findsNothing, reason: '完成后该条消失');
      expect(row('todo', second.id), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'removed schedule summary copy stays absent across every range and grouping',
    (tester) async {
      final f = await fixture(tester);
      final repo = f.container.read(todoRepositoryProvider);
      await repo.add(
        const TodoRecord(id: '', title: '今天的事', dueDate: '2026-12-07'),
      );
      await repo.add(
        const TodoRecord(id: '', title: '后天的事', dueDate: '2026-12-09'),
      );
      await repo.add(const TodoRecord(id: '', title: '未安排的事'));
      const removed = <String>['项待处理', '从原记录整理', '待办包含逾期', '习惯只看今天'];
      var page = 0;
      for (final grouping in ScheduleGrouping.values) {
        for (final range in ScheduleRange.values) {
          await mount(
            tester,
            f.container,
            initialRange: range,
            groupingOverride: grouping,
            pageKey: ValueKey<String>('schedule-page-$page'),
          );
          page++;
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
          // 保留的区块标题 / 日期小标题照常显示（防误伤）。
          final retained = grouping == ScheduleGrouping.module
              ? switch (range) {
                  ScheduleRange.today => <String>['到期与逾期待办', '物品到期', '今天的习惯'],
                  ScheduleRange.next7Days => <String>['待办', '物品到期', '查看今天的习惯'],
                  ScheduleRange.undated => <String>['未定日期的待办', '查看今天的习惯'],
                }
              : switch (range) {
                  ScheduleRange.today => <String>['今天 · 2026-12-07 · 1 项'],
                  ScheduleRange.next7Days => <String>['2026-12-09 · 周三 · 1 项'],
                  ScheduleRange.undated => <String>['未定日期 · 1 项'],
                };
          for (final text in retained) {
            expect(
              find.text(text),
              findsOneWidget,
              reason: '${grouping.name}/${range.name} 保留「$text」',
            );
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('honest empty copy stays in the date layout', (tester) async {
    final f = await fixture(tester);
    await mount(tester, f.container, groupingOverride: ScheduleGrouping.date);
    expect(find.text('待办、物品与日程'), findsOneWidget);
    expect(find.text('此范围没有待处理的待办、物品或日程'), findsOneWidget);
    await mount(
      tester,
      f.container,
      initialRange: ScheduleRange.undated,
      groupingOverride: ScheduleGrouping.date,
      pageKey: const ValueKey<String>('schedule-empty-undated'),
    );
    expect(find.text('没有未定日期的待办'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'reschedule and resume advance calendar scope without changing grouping',
    (tester) async {
      var now = DateTime(2026, 12, 7, 23, 59);
      final f = await fixture(tester, clock: () => now);
      final repo = f.container.read(todoRepositoryProvider);
      final task = await repo.add(
        const TodoRecord(id: '', title: '明天的事', dueDate: '2026-12-08'),
      );
      await mount(tester, f.container);
      await chooseGrouping(tester, 'date');
      expect(row('todo', task.id), findsNothing);
      await tester.tap(find.byKey(const Key('schedule-range-next7Days')));
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsOneWidget);
      await repo.update(task.copyWith(dueDate: '2026-12-16'));
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsNothing);
      await repo.update(task);
      await tester.pumpAndSettle();
      now = DateTime(2026, 12, 8, 0, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsNothing);
      await tester.tap(find.byKey(const Key('schedule-range-today')));
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsOneWidget);
      expect(
        f.container.read(scheduleGroupingProvider).value,
        ScheduleGrouping.date,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'mixed-date view reports a failed domain without inventing zero or hiding another domain',
    (tester) async {
      final f = await fixture(tester);
      await f.container
          .read(expiryRepositoryProvider)
          .add(
            const ExpiryRecord(
              id: '',
              name: '仍能读取的牛奶',
              categoryId: '',
              categoryName: '',
              directExpiryDate: '2026-12-08',
            ),
          );
      f.raw.seed(StorageKeys.todo, '{broken');
      await mount(tester, f.container);
      await chooseGrouping(tester, 'date');
      expect(find.text('待办读取失败'), findsOneWidget);
      expect(find.text('仍能读取的牛奶'), findsOneWidget);
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(find.text('此范围没有待处理的待办或物品'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'repeat completion creates one next occurrence and undo keeps that occurrence',
    (tester) async {
      final savedClock = coreNow;
      coreNow = () => DateTime(2026, 12, 7, 12);
      addTearDown(() => coreNow = savedClock);
      final f = await fixture(tester);
      final repo = f.container.read(todoRepositoryProvider);
      final task = await repo.add(
        const TodoRecord(
          id: '',
          title: '每日复盘',
          dueDate: '2026-12-07',
          repeat: 'daily',
        ),
      );
      await mount(tester, f.container);
      await tester.tap(find.byKey(Key('schedule-complete-${task.id}')));
      await tester.pumpAndSettle();
      final records = await repo.list();
      expect(records.length, 2);
      final next = records.singleWhere((r) => r.id != task.id);
      expect(next.dueDate, '2026-12-08');
      expect(row('todo', task.id), findsNothing);
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsOneWidget);
      expect((await repo.list()).length, 2);
      await tester.tap(find.byKey(const Key('schedule-range-next7Days')));
      await tester.pumpAndSettle();
      expect(row('todo', next.id), findsOneWidget);
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'undo after the stored 15-second window reports failure without restoring row',
    (tester) async {
      var now = DateTime(2026, 12, 7, 12);
      final savedClock = coreNow;
      coreNow = () => now;
      addTearDown(() => coreNow = savedClock);
      final f = await fixture(tester);
      final repo = f.container.read(todoRepositoryProvider);
      final task = await repo.add(
        const TodoRecord(id: '', title: '超窗测试', dueDate: '2026-12-07'),
      );
      await mount(tester, f.container);
      await tester.tap(find.byKey(Key('schedule-complete-${task.id}')));
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 15));
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(row('todo', task.id), findsNothing);
      expect((await repo.list()).single.completedAt, isNotNull);
      expect(find.text('已超时，无法撤销这条已完成待办。'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'today page opened as a normal route keeps records and omits grouping controls',
    (tester) async {
      final savedClock = coreNow;
      coreNow = () => DateTime(2026, 12, 7, 12);
      addTearDown(() => coreNow = savedClock);
      final f = await fixture(tester);
      final task = await f.container
          .read(todoRepositoryProvider)
          .add(const TodoRecord(id: '', title: '取快递', dueDate: '2026-12-07'));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    key: const Key('open-today-route'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const TodayPage(),
                        ),
                      );
                    },
                    child: const Text('打开日常安排'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-today-route')));
      await tester.pumpAndSettle();
      expect(find.byType(TodayPage), findsOneWidget);
      expect(find.text('取快递'), findsOneWidget);
      expect(find.byKey(const Key('schedule-grouping-setting')), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      await tester.tap(find.byKey(Key('schedule-complete-${task.id}')));
      await tester.pumpAndSettle();
      expect(find.text('撤销'), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TodayPage), findsNothing);
      expect(find.text('撤销'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'narrow large text is usable in ${dark ? 'dark' : 'light'} theme',
      (tester) async {
        final f = await fixture(tester, size: const Size(320, 800));
        await f.container
            .read(todoRepositoryProvider)
            .add(
              const TodoRecord(
                id: '',
                title: '很长的待办名称用于检查窄屏大字号布局',
                dueDate: '2026-12-07',
              ),
            );
        await mount(tester, f.container, dark: dark, scale: 2);
        // Verify rendered text style, not only semantics: unresolved state styles
        // made unselected chips invisible on the physical Android device.
        final tokens = dark ? AppTokens.dark : AppTokens.light;
        for (final label in ['未来7天', '未定日期']) {
          final text = find.text(label).first;
          final rendered = tester.widget<Text>(text).style!;
          expect(rendered.color, tokens.color('sub'));
          expect(rendered.fontSize, AppFontScale.bodySmall.size);
        }

        await chooseGrouping(tester, 'date');
        await tester.drag(
          find.byKey(const Key('schedule-list')),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

Finder row(String module, String id) => find.byKey(Key('today-$module-$id'));

Future<void> chooseGrouping(WidgetTester tester, String name) async {
  final context = tester.element(find.byType(TodayPage));
  Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => const SettingsPage()));
  await tester.pumpAndSettle();
  final setting = find.byKey(const Key('schedule-grouping-setting'));
  await tester.scrollUntilVisible(
    setting,
    400,
    scrollable: find
        .descendant(
          of: find.byType(SettingsPage),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(setting);
  await tester.pumpAndSettle();
  await tester.tap(setting);
  await tester.pumpAndSettle();
  final choice = find.byKey(Key('schedule-grouping-option-$name'));
  await tester.ensureVisible(choice);
  await tester.tap(choice);
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<({FakeRawStore raw, ProviderContainer container})> fixture(
  WidgetTester tester, {
  DateTime Function()? clock,
  Size size = const Size(800, 1400),
  RawStore? rawStore,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final raw = FakeRawStore();
  final store = rawStore ?? raw;
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: store,
      queue: queue,
      todoStore: TodoStore(rawStore: store, queue: queue),
    ),
  );
  await session.load();
  final prefs = MemorySettingsPrefs();
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      schedulePrefsProvider.overrideWith((ref) async => prefs),
      scheduleClockProvider.overrideWithValue(
        clock ?? () => DateTime(2026, 12, 7, 12),
      ),
    ],
  );
  addTearDown(container.dispose);
  return (raw: raw, container: container);
}

Future<void> mount(
  WidgetTester tester,
  ProviderContainer container, {
  bool dark = false,
  double scale = 1,
  ScheduleRange initialRange = ScheduleRange.today,
  ScheduleGrouping? groupingOverride,
  Key? pageKey,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: TodayPage(
          key: pageKey,
          initialRange: initialRange,
          groupingOverride: groupingOverride,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
