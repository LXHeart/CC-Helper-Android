// ============================================================================
// test/data_center/note_history_page_test.dart —— F2 笔记详情「修改前的笔记内容」
// ----------------------------------------------------------------------------
// 依据：开发手册 §10.5（历史详情：时间、标题、可滚动全文、标签；关闭回原笔记）
//       + 原型 notes-detail 的 extra 卡与 notes-history 页。
// ============================================================================

import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart'
    show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show notesHistoryProvider, notesListProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/note_history_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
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

/// 建一条带两段历史的笔记（第一版 → 第二版 → 第三版）。
Future<String> _seedNote(StorageSession session) async {
  final commands = NotesCommands(session.service.notesStore);
  final added = await commands.add(
    title: '购物清单',
    body: '第一版',
    tags: <String>['日常'],
  );
  final id =
      ((added.data! as Map<String, dynamic>)['note']
          as Map<String, dynamic>)['id'] as String;
  await commands.update(id, body: '第二版', tags: <String>['日常', '生鲜']);
  await commands.update(id, body: '第三版');
  return id;
}

Future<ProviderContainer> _pumpDetail(
  WidgetTester tester,
  StorageSession session,
  String id,
) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [storageSessionProvider.overrideWithValue(session)],
  );
  addTearDown(container.dispose);
  await container.read(notesListProvider.future);
  await container.read(notesHistoryProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: ModuleDetailPage(module: DataCenterModule.notes, id: id),
      ),
    ),
  );
  await _settle(tester);
  return container;
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 21, 10);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  testWidgets('详情页有「修改前的笔记内容」卡：条数如实、入口可点', (tester) async {
    final session = await _session(FakeRawStore());
    final id = await _seedNote(session);
    await _pumpDetail(tester, session, id);

    await tester.scrollUntilVisible(
      find.byKey(const Key('dc-detail-note-history')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('修改前的笔记内容'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('dc-detail-note-history')),
        matching: find.text('2 条记录'),
      ),
      findsOneWidget,
    );
    expect(find.text('查看操作记录'), findsOneWidget);
  });

  testWidgets('还没有修改记录时如实写空态，不写 0 条记录', (tester) async {
    final session = await _session(FakeRawStore());
    final commands = NotesCommands(session.service.notesStore);
    final added = await commands.add(body: '只有一版');
    final id =
        ((added.data! as Map<String, dynamic>)['note']
            as Map<String, dynamic>)['id'] as String;
    await _pumpDetail(tester, session, id);

    await tester.scrollUntilVisible(
      find.byKey(const Key('dc-detail-note-history')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('还没有修改记录'), findsOneWidget);
  });

  testWidgets('点开操作记录：条数、时间、点开看全文、标签；返回回到原笔记', (tester) async {
    final session = await _session(FakeRawStore());
    final id = await _seedNote(session);
    await _pumpDetail(tester, session, id);

    await tester.scrollUntilVisible(
      find.byKey(const Key('note-history-open')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('note-history-open')));
    await _settle(tester);

    expect(find.text('操作记录'), findsOneWidget);
    expect(find.byType(NoteHistoryPage), findsOneWidget);
    expect(find.byKey(const Key('note-history-count')), findsOneWidget);
    expect(find.text('2 条记录'), findsOneWidget);
    // 收起时只有时间与提示，不显示全文。
    expect(find.text('修改前内容 · 点开查看全文'), findsNWidgets(2));
    expect(find.text('第二版'), findsNothing);

    // 第一条 = 最近一次修改前的内容（第二版）。
    await tester.tap(find.byKey(const Key('note-history-entry-0')));
    await _settle(tester);
    expect(find.text('第二版'), findsOneWidget);
    expect(find.text('日常 · 生鲜'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);

    // 全文放在可滚动容器里（长正文不撑爆卡片）。
    final body = tester.widget<SingleChildScrollView>(
      find.byKey(const Key('note-history-body-0')),
    );
    expect(body, isNotNull);
    expect(find.byKey(const Key('note-history-body-0')), findsOneWidget);

    // 第二条 = 更早的第一版，带当时的显式标题。
    await tester.tap(find.byKey(const Key('note-history-entry-1')));
    await _settle(tester);
    expect(find.text('第一版'), findsOneWidget);
    // 两条的显式标题都是「购物清单」（改正文没改标题）→ 用 key 定位看当条。
    expect(
      tester.widget<Text>(find.byKey(const Key('note-history-title-1'))).data,
      '购物清单',
    );
    expect(find.text('日常'), findsOneWidget);

    // 返回：回到原笔记详情（现值仍是第三版）。
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(NoteHistoryPage), findsNothing);
    expect(find.text('第三版'), findsOneWidget);
  });

  testWidgets('长正文在记录里可滚动看全文（不截断）', (tester) async {
    final session = await _session(FakeRawStore());
    final commands = NotesCommands(session.service.notesStore);
    final longBody = List<String>.filled(120, '很长的一行正文').join('\n');
    final added = await commands.add(body: longBody);
    final id =
        ((added.data! as Map<String, dynamic>)['note']
            as Map<String, dynamic>)['id'] as String;
    await commands.update(id, body: '改短了');
    await _pumpDetail(tester, session, id);

    await tester.scrollUntilVisible(
      find.byKey(const Key('note-history-open')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('note-history-open')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('note-history-entry-0')));
    await _settle(tester);

    final scroll = tester.widget<SingleChildScrollView>(
      find.byKey(const Key('note-history-body-0')),
    );
    final text = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('note-history-body-0')),
        matching: find.byType(Text),
      ),
    );
    expect(text.data, longBody, reason: '历史全文原样保留，不截断');
    expect(scroll.child, isNotNull);
  });

  test('noteHistoryTimeLabel 带秒：同一天多次改动也能分开认', () {
    expect(
      noteHistoryTimeLabel(DateTime(2026, 12, 21, 9, 5, 7).millisecondsSinceEpoch),
      '2026-12-21 09:05:07',
    );
  });
}
