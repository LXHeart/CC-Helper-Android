// ============================================================================
// test/data_center/todo_list_undo_restore_test.dart —— 行内完成再撤销
// （D2 · todo-list）
// ----------------------------------------------------------------------------
// 依据：136 表 `todo-list`（筛选未完成，行内完成再撤销，核对提醒恢复）。
//
// 【断言面】列表行内勾选完成 → 引擎撤桥；详情「取消完成」→ 同一引擎按
//   当前计划把这条提醒重新排上（D2：撤销完成必须重开提醒资格）。
//   引擎用测试替身桥装载在**同一个会话**上 —— 页面动作走真实命令层与
//   变更信号，桥收到的排程 / 撤销就是生产链路的最终效果。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/notify/reminder_engine.dart'
    show installReminderEngine;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart' show TodoAlarmDeps;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../notify/reminder_engine_fakes.dart'
    show FakeTodoAlarmGateway, FakeTodoReminderPublisher, seedTask;

/// 定拍推进若干帧。
///
/// ⚠️ 本用例装的是真引擎（前台收敛轮询有周期定时器）→ `pumpAndSettle` 永远
///   等不到静止；沿用引擎测试的「显式 duration」纪律。
Future<void> _beat(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => setDB(null));

  testWidgets('行内完成再撤销：桥先撤、随后重排同一条提醒', (tester) async {
    final fixed = DateTime.utc(2030, 6, 20, 9, 0);
    final originalNow = coreNow;
    coreNow = () => fixed;
    addTearDown(() => coreNow = originalNow);

    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final todoStore = TodoStore(rawStore: raw, queue: queue);
    final service = StorageService(rawStore: raw, todoStore: todoStore, queue: queue);
    final session = StorageSession(service);
    await session.load();
    await seedTask(
      todoStore,
      id: 't-undo',
      title: '取快递',
      dueISO: '2030-06-20',
      dueTime: '19:00',
      reminder: <String, dynamic>{'mode': 'offset', 'offset': '1h'},
    );

    final bridge = FakeTodoAlarmGateway();
    final handle = await installReminderEngine(
      session: session,
      deps: TodoAlarmDeps(
        session: session,
        zone: const FixedOffsetZone(offsetMinutes: 0),
        settings: () => const ReminderGlobalSettings(dndEnabled: false),
        bridge: bridge,
        publisher: FakeTodoReminderPublisher(),
        now: () => fixed,
      ),
    );
    addTearDown(handle.dispose);
    await service.todoStore.queue.drain();
    await tester.pump();
    final target = DateTime.utc(2030, 6, 20, 18, 0).millisecondsSinceEpoch;
    expect(bridge.scheduled, hasLength(1), reason: '播种后即排程（18:00）');
    expect(bridge.scheduled.single.atMs, target);

    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _beat(tester);
    expect(find.text('取快递'), findsOneWidget, reason: '「今天」分段筛出未完成');

    // ── 行内完成 ───────────────────────────────────────────────────────
    await tester.tap(find.byKey(const ValueKey<String>('dc-row-check-t-undo')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await _beat(tester);
    await service.todoStore.queue.drain();
    await tester.pump();
    expect(bridge.cancelled, isNotEmpty, reason: '完成即撤提醒');

    // ── 已完成分段 → 打开详情 → 取消完成 ───────────────────────────────
    await tester.tap(find.text('已完成'));
    await _beat(tester);
    expect(find.text('取快递'), findsOneWidget);
    await tester.tap(find.text('取快递'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _beat(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);

    final scroller = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('取消完成'),
      200,
      scrollable: scroller,
    );
    await _beat(tester);
    await tester.tap(find.text('取消完成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await _beat(tester);
    await service.todoStore.queue.drain();
    await tester.pump();

    expect(find.text('已取消完成。'), findsOneWidget);
    expect(bridge.scheduled, hasLength(2), reason: '撤销完成后提醒恢复');
    expect(bridge.scheduled.last.atMs, target, reason: '同一截止同目标重排');
  });
}
