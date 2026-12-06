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

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(FakeRawStore store) async {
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
}
