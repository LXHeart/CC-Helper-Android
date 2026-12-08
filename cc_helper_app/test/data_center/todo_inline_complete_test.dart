// ============================================================================
// test/data_center/todo_inline_complete_test.dart —— dc-list-todo **行内完成**
// ----------------------------------------------------------------------------
// 依据：proposal §5.2 line 103（AD-032 / AD-034：撤销 15 秒硬窗口）
//       + 原型 shots-data.js dc-list-todo（行首 24px 勾选圈可直接勾完成）
//
// 【覆盖】
//   · 行首勾选圈 → **同一命令层**（`TodoDcWrites.complete` = `TodoCommands`，
//     与详情页 / 聊天同一条落库口）：落库 done + 重复任务生成下一期；
//   · 完成后状态刷新走既有 provider 链（今天分段不再含已完成行）；
//   · 「已完成」分段里完成行勾选圈呈蓝实底且**不可再点**（列表不提供撤销
//     ——撤销仍走详情页「取消完成」通道，窗口由命令层唯一裁决）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(RawStore store) async {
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

/// 等异步读取 / 写队列落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 包住假存储：待办键被写过之后，把**下一次对待办键的读取**挂在 Completer 上。
///
/// 目的：假存储下重读可能一帧内就完成 → 中间态观察不到。挡住这次读，就能
/// 逐帧断言「勾选后没有换成骨架屏 / 空态，滚动位置与相邻行都还在」。
class _GatedStore implements RawStore {
  _GatedStore(this._inner);

  final FakeRawStore _inner;

  bool _armed = false;
  bool _written = false;

  /// 非空 = 有一次读被挡住（[release] 前不完成）。
  Completer<void>? _blocked;

  /// 是否正有一次读被挡住。
  bool get isBlocked => _blocked != null;

  /// 在**下一次待办键写入成功之后**挡住紧随其后的待办键读取。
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
    if (key == StorageKeys.todo && _armed && _written) {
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
    if (key == StorageKeys.todo && ok) _written = true;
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
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
    coreNow = DateTime.now;
  });

  testWidgets('行内完成写失败保留待办并显示原因，恢复写盘后可重试成功', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    final commands = TodoCommands(session.service.todoStore);
    final created = await commands.add(title: '失败后可重试', dueISO: '2026-12-06');
    expect(created.ok, isTrue);
    final before = await commands.store.loadState();
    final id = before.tasks.single['id']! as String;
    final diskBefore = store.disk[StorageKeys.todo];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);
    store.failWriteKeys.add(StorageKeys.todo);
    await tester.tap(find.byKey(Key('dc-row-check-$id')));
    await _settle(tester);
    expect(find.byKey(const Key('dc-inline-error')), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('dc-inline-error')),
              matching: find.byType(Text),
            ),
          )
          .data,
      isNotEmpty,
    );
    expect(find.text('失败后可重试'), findsOneWidget);
    expect(store.disk[StorageKeys.todo], diskBefore, reason: '失败不改原存储');
    final failed = await commands.store.loadState();
    expect(failed.tasks.single['done'], isFalse);
    store.failWriteKeys.remove(StorageKeys.todo);
    await tester.tap(find.byKey(Key('dc-row-check-$id')));
    await _settle(tester);
    final after = await commands.store.loadState();
    expect(after.tasks.single['done'], isTrue);
    expect(find.byKey(const Key('dc-inline-error')), findsNothing);
    expect(find.text('失败后可重试'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('行首勾选圈完成待办：命令层落库 + 下一期生成 + 列表随 provider 链刷新', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    // 造数走真实命令层（与聊天同一条落库通道；daily → 完成时生成下一期）。
    final commands = TodoCommands(session.service.todoStore);
    final dueToday = DateTime.now();
    final created = await commands.add(
      title: '取快递',
      dueISO:
          '${dueToday.year}-${dueToday.month.toString().padLeft(2, '0')}-${dueToday.day.toString().padLeft(2, '0')}',
      repeat: 'daily',
    );
    expect(created.ok, true, reason: '造数成功（命令层直接落库）');
    final seeded = await commands.store.loadState();
    final id = seeded.tasks.first['id']! as String;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);

    // 今天分段：行首勾选圈可点（副行带时刻 / 提醒信息形态由 dc_restyle 钉）。
    expect(find.text('取快递'), findsOneWidget);
    final circle = tester.widget<InkWell>(
      find
          .descendant(
            of: find.byKey(Key('dc-row-check-$id')),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(circle.onTap, isNotNull, reason: '未完成行勾选圈可点');

    // 行内完成（不进详情页）。
    await tester.tap(find.byKey(Key('dc-row-check-$id')));
    await _settle(tester);

    // 命令层落库：done = true + daily 生成下一期（与详情页「完成」同果）。
    final after = await commands.store.loadState();
    expect(after.tasks, hasLength(2), reason: '完成生成下一期（命令层行为）');
    final origin = after.tasks.firstWhere((task) => task['id'] == id);
    expect(origin['done'], true, reason: '行内勾选真实落库，不伪装完成');

    // provider 链刷新：今天分段不再含已完成行（无「取消完成」列表入口）。
    expect(find.text('取快递'), findsNothing, reason: '已完成行退出今天分段');

    // 「已完成」分段：行在场、勾选圈蓝实底且不可再点（列表不提供撤销）。
    await tester.tap(find.text('已完成'));
    await _settle(tester);
    expect(find.text('取快递'), findsOneWidget);
    final doneCircle = tester.widget<InkWell>(
      find
          .descendant(
            of: find.byKey(Key('dc-row-check-$id')),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(doneCircle.onTap, isNull, reason: '列表内不提供撤销 UI（撤销走详情页）');
  });

  testWidgets('勾选完成后列表不闪、不跳回顶部', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    coreNow = () => DateTime(2026, 12, 7, 12);
    addTearDown(() => coreNow = DateTime.now);

    final gated = _GatedStore(FakeRawStore());
    final session = await _buildSession(gated);
    final commands = TodoCommands(session.service.todoStore);
    for (var i = 1; i <= 12; i++) {
      final created = await commands.add(
        title: '今日待办 $i',
        dueISO: '2026-12-07',
      );
      expect(created.ok, isTrue, reason: '造数成功（命令层直接落库）');
    }
    final seeded = await commands.store.loadState();
    final titleById = <String, String>{
      for (final task in seeded.tasks)
        task['id']! as String: task['title']! as String,
    };
    expect(titleById, hasLength(12));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo, embedded: true),
        ),
      ),
    );
    await _settle(tester);

    // 把列表滚到中部（12 条今天到期 → 首屏装不下）。
    final listFinder = find.byKey(const Key('data-center-list'));
    expect(listFinder, findsOneWidget);
    await tester.drag(listFinder, const Offset(0, -180));
    await tester.pumpAndSettle();

    final listRect = tester.getRect(listFinder);
    final visible = <(String, Rect)>[];
    for (final id in titleById.keys) {
      final finder = find.byKey(Key('dc-row-check-$id'));
      if (finder.evaluate().isEmpty) continue;
      final rect = tester.getRect(finder);
      if (rect.top >= listRect.top && rect.bottom <= listRect.bottom) {
        visible.add((id, rect));
      }
    }
    visible.sort((a, b) => a.$2.top.compareTo(b.$2.top));
    expect(visible.length, greaterThanOrEqualTo(3), reason: '滚到中部后至少三行可见');

    final targetIndex = visible.length ~/ 2;
    final targetId = visible[targetIndex].$1;
    final previousId = visible[targetIndex - 1].$1;
    final nextId = visible[targetIndex + 1].$1;
    final targetTitle = titleById[targetId]!;

    final scrollable = find.descendant(
      of: listFinder,
      matching: find.byType(Scrollable),
    );
    final offsetBefore = tester
        .state<ScrollableState>(scrollable)
        .position
        .pixels;
    expect(offsetBefore, greaterThan(0), reason: '已离开顶部');

    /// 每一帧都应保持的样子：列表还在原处，不闪骨架 / 空态 / SnackBar。
    void expectStableFrame(int frame) {
      expect(
        find.byType(DataCenterSkeleton),
        findsNothing,
        reason: '第 $frame 帧：重读期间不换成骨架屏',
      );
      expect(
        find.byKey(const Key('dc-empty')),
        findsNothing,
        reason: '第 $frame 帧：不闪空态',
      );
      expect(
        listFinder,
        findsOneWidget,
        reason: '第 $frame 帧：列表仍挂载',
      );
      expect(
        find.byType(SnackBar),
        findsNothing,
        reason: '第 $frame 帧：行内完成不弹 SnackBar',
      );
      expect(
        find.byKey(Key('dc-row-check-$previousId')),
        findsOneWidget,
        reason: '第 $frame 帧：上一行还在',
      );
      expect(
        find.byKey(Key('dc-row-check-$nextId')),
        findsOneWidget,
        reason: '第 $frame 帧：下一行还在',
      );
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        moreOrLessEquals(offsetBefore, epsilon: 0.01),
        reason: '第 $frame 帧：滚动位置不变（不跳回顶部）',
      );
    }

    // 勾选目标行；重读被挡住前也逐帧断言（写与首次重读都在这个窗口里）。
    gated.arm();
    await tester.tap(find.byKey(Key('dc-row-check-$targetId')));
    var frame = 0;
    while (!gated.isBlocked && frame < 60) {
      await tester.pump(const Duration(milliseconds: 16));
      frame++;
      expectStableFrame(frame);
    }
    expect(gated.isBlocked, isTrue, reason: '待办重读被挡住，中间帧可观察');

    // 重读在途：逐帧断言（这是修掉「闪烁」后必须保持的 10 帧）。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      frame++;
      expectStableFrame(frame);
    }

    // 放行重读 → 数据刷新：目标行退出「今天」分段，其余行还在。
    gated.release();
    await _settle(tester);
    expect(
      find.byKey(Key('dc-row-check-$targetId')),
      findsNothing,
      reason: '已完成行退出「今天」分段',
    );
    expect(find.text(targetTitle), findsNothing);
    expect(find.byKey(Key('dc-row-check-$previousId')), findsOneWidget);
    expect(find.byKey(Key('dc-row-check-$nextId')), findsOneWidget);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      moreOrLessEquals(offsetBefore, epsilon: 0.01),
      reason: '刷新完成后仍停在原滚动位置',
    );
    expect(tester.takeException(), isNull);
  });
}
