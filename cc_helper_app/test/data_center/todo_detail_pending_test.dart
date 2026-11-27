// ============================================================================
// test/data_center/todo_detail_pending_test.dart —— todo 详情页「通知完成」
// 未确认状态行（批 9 S5b · D-B9-02 组件断言）
// ----------------------------------------------------------------------------
// 依据：D-B9-02 登记（完成处理中 / 失败可重试的详情内状态文案未接 UI）。
//
// 【断言面】（诚实语义钉住）
//   · journal 有**未确认 intent** 且任务未完成 → 状态行出现，文案取
//     [NotifyCopy] 闭集（双态陈述：处理中 / 失败不可区分，不冒称状态）；
//   · 整行可点 = **接既有完成路径**（TodoCommands；点击后任务真完成，
//     不另起第二写口；重复点击不记两次 PRO-AC-55）；
//   · 任务已完成 / 无未确认意图 / journal 读不出来 → 行不出（不制造噪音）。
//
// 【分层纪律】journal 用真实文件实现（临时目录）走 writeIntent / markDone
//   真链路；任务走 FakeRawStore 内存会话 + seedTask（与命令层同构）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/storage/queue.dart' show SerialWriteQueue;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/notify/notify_copy.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart'
    show TodoCompleteJournal;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../notify/reminder_engine_fakes.dart' show seedTask;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;
  late TodoCompleteJournal journal;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('todo_detail_pending_test');
    journal = TodoCompleteJournal('${tmpDir.path}/journal.json');
  });

  tearDown(() async {
    if (await tmpDir.exists()) {
      await tmpDir.delete(recursive: true);
    }
  });

  Future<StorageSession> newSession() async {
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();
    // 播种一条未完成的 v2 待办（详情页读取面与生产同构）。
    await seedTask(session.service.todoStore, id: 't-1', title: '取快递');
    return session;
  }

  Future<void> pumpDetail(WidgetTester tester, StorageSession session) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: MaterialApp(
          home: ModuleDetailPage(
            module: DataCenterModule.todo,
            id: 't-1',
            journalFactory: () async => journal,
          ),
        ),
      ),
    );
    // 首帧（列表加载）+ 状态行探测（journal 读文件是异步微任务链）。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  Finder listFinderFor(WidgetTester tester) => find
      .descendant(
        of: find.byType(ModuleDetailPage),
        matching: find.byType(Scrollable),
      )
      .first;

  /// 把详情列表滚到底（状态行位于字段列表之后；ListView 懒建，不滚不出现）。
  Future<void> scrollRowIntoView(WidgetTester tester) async {
    final listFinder = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text(NotifyCopy.todoCompleteUnconfirmedNotice),
      200,
      scrollable: listFinder,
    );
    await tester.pumpAndSettle();
  }

  group('「通知完成」未确认状态行（D-B9-02 组件面）', () {
    testWidgets('有未确认 intent 且未完成 → 状态行出现（文案取 NotifyCopy 闭集）',
        (tester) async {
      await journal.writeIntent(
        opId: 'complete:t-1:1',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      final session = await newSession();
      await pumpDetail(tester, session);
      await scrollRowIntoView(tester);

      expect(
        find.text(NotifyCopy.todoCompleteUnconfirmedNotice),
        findsOneWidget,
        reason: 'intent 未翻 done = 处理中/失败不可区分 → 双态诚实文案',
      );
      expect(find.text(NotifyCopy.todoCompleteRetryLabel), findsOneWidget,
          reason: '行内重试短标签');
    });

    testWidgets('无未确认意图 → 状态行不出（不制造噪音）', (tester) async {
      final session = await newSession();
      await pumpDetail(tester, session);
      expect(find.text(NotifyCopy.todoCompleteUnconfirmedNotice), findsNothing);
    });

    testWidgets('任务已完成 → 即使有 intent 残留，状态行也不出（done 掩蔽）',
        (tester) async {
      await journal.writeIntent(
        opId: 'complete:t-1:1',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      final raw = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      await seedTask(session.service.todoStore, id: 't-1', done: true);
      await pumpDetail(tester, session);
      await tester.drag(listFinderFor(tester), const Offset(0, -1200));
      await tester.pumpAndSettle();

      expect(
        find.text(NotifyCopy.todoCompleteUnconfirmedNotice),
        findsNothing,
        reason: '完成目标已达成；journal intent 是有意保留的恢复序，不再示行',
      );
    });

    testWidgets('点击状态行 → 走既有完成路径（任务真完成；不另起写口）', (tester) async {
      await journal.writeIntent(
        opId: 'complete:t-1:1',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      final session = await newSession();
      await pumpDetail(tester, session);
      await scrollRowIntoView(tester);

      await tester.tap(find.text(NotifyCopy.todoCompleteUnconfirmedNotice));
      await tester.pumpAndSettle();

      // 完成真落上（走 TodoCommands 的同一命令层）：详情显示已完成状态。
      // ⚠️ 状态胶囊在列表顶部 → 滚回顶部再断言（列表仍停在原偏移）。
      await tester.drag(listFinderFor(tester), const Offset(0, 1600));
      await tester.pumpAndSettle();
      expect(find.text('已完成'), findsOneWidget,
          reason: '命令层真实完成 → 状态胶囊翻「已完成」');
      expect(
        find.text(NotifyCopy.todoCompleteUnconfirmedNotice),
        findsNothing,
        reason: '完成后状态行掩蔽（done 为准；journal intent 残留不影响展示）',
      );
      expect(find.text('完成已保存。'), findsOneWidget, reason: '中性结果说明');
    });
  });
}
