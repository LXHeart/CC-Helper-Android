// ============================================================================
// test/data_center/todo_detail_complete_once_test.dart —— 待办详情 · 连点完成
// （D2 · todo-detail）
// ----------------------------------------------------------------------------
// 依据：136 表 `todo-detail`（连点完成仅生成一次后继）。
//
// 【断言面】
//   · 详情页连点「完成」两次：命令只发一次 → 重复任务只生成一条后继；
//   · 第二次点击不得拿 `already_done` 覆盖刚写的成功提示（重入保护）；
//   · 完成后动作区换成「取消完成」，再连点两次同样只回退一次。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show todoRepositoryProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart'
    show TodoCompleteJournal;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;
  late TodoCompleteJournal journal;

  setUp(() {
    setDB(null);
    tmpDir = Directory.systemTemp.createTempSync('todo_complete_once');
    journal = TodoCompleteJournal('${tmpDir.path}/journal.json');
  });

  tearDown(() {
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    setDB(null);
  });

  testWidgets('连点完成只生成一条后继，且提示不被 already_done 覆盖', (tester) async {
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();
    final commands = TodoCommands(session.service.todoStore);
    final created = await commands.add(
      title: '连点完成',
      dueISO: '2030-06-20',
      repeat: 'daily',
      reminder: <String, dynamic>{'mode': 'off'},
    );
    expect(created.ok, isTrue);
    final taskId =
        ((created.data! as Map<String, dynamic>)['task']!
            as Map<String, dynamic>)['id']!
        as String;

    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ModuleDetailPage(
            module: DataCenterModule.todo,
            id: taskId,
            journalFactory: () async => journal,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    // 动作区随内容滚动（不在底部常驻）→ 先滚到它再点。
    final scroller = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> scrollToActions() async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('dc-detail-action-bar')),
        200,
        scrollable: scroller,
      );
      await tester.pumpAndSettle();
    }
    await scrollToActions();

    final complete = find.descendant(
      of: find.byKey(const Key('dc-detail-action-bar')),
      matching: find.text('完成'),
    );
    expect(complete, findsOneWidget);
    // 连点两次（中间不 pump：第二次在 setState 重建前到达）。
    await tester.tap(complete);
    await tester.tap(complete);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(
      find.text('完成已保存；重复任务已生成下一条。'),
      findsOneWidget,
      reason: '成功提示不被第二次 already_done 覆盖',
    );
    expect(find.text('这条待办已经是完成状态。'), findsNothing);

    final tasks = await container.read(todoRepositoryProvider).list();
    expect(tasks, hasLength(2), reason: '父代 + 唯一一条后继');
    expect(tasks.where((t) => t.completedAt != null), hasLength(1));
    expect(tasks.firstWhere((t) => t.id == taskId).completedAt, isNotNull);

    // ── 取消完成也连点两次：只回退一次 ──────────────────────────────────
    await scrollToActions();
    final undo = find.descendant(
      of: find.byKey(const Key('dc-detail-action-bar')),
      matching: find.text('取消完成'),
    );
    expect(undo, findsOneWidget);
    await tester.tap(undo);
    await tester.tap(undo);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('已取消完成。'), findsOneWidget);
    expect(find.text('这条待办本来就没完成，不用取消。'), findsNothing);
    final after = await container.read(todoRepositoryProvider).list();
    expect(after, hasLength(2), reason: '撤销不回收已生成的后继');
    expect(after.firstWhere((t) => t.id == taskId).completedAt, isNull);
  });
}
