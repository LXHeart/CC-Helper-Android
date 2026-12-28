// ============================================================================
// test/data_center/notes_f2_flow_test.dart —— F2 笔记验收表其余行的界面链路
// ----------------------------------------------------------------------------
// 补齐 notes-list（标签过滤 + 编辑后按更新时间重排）、notes-edit（改标题 / 正文 /
// 标签；失败保留输入；成功只留一条修改前快照）、notes-detail（长正文 + 附件摘要 +
// 进入历史再返回保持原笔记）、notes-tags（重复标签被拦、只留一份）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/data_center/note_history_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show NoteHistoryEntry;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Future<void> _pumpList(WidgetTester tester, StorageSession session) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        darkTheme: buildTheme(AppTokens.dark),
        home: const ModuleListPage(module: DataCenterModule.notes),
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const Key('dc-search-toggle')));
  await _settle(tester);
}

String _idOf(CommandOutcome outcome) =>
    ((outcome.data! as Map<String, dynamic>)['note']
            as Map<String, dynamic>)['id']
        as String;

void main() {
  setUp(() {
    setDB(null);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  testWidgets('notes-list / notes-edit / notes-history：标签过滤、编辑后重排、只留一条快照', (
    tester,
  ) async {
    var clock = DateTime(2026, 12, 8, 17, 20);
    coreNow = () => clock;
    final session = await _buildSession(FakeRawStore());
    final commands = NotesCommands(session.service.notesStore);
    final jiaId = _idOf(
      await commands.add(title: '甲', body: '甲正文', tags: <String>['购物']),
    );
    clock = clock.add(const Duration(minutes: 5));
    await commands.add(title: '乙', body: '乙正文', tags: <String>['工作']);
    await _pumpList(tester, session);

    // 默认按更新时间倒序：后建的乙在上。
    final second = tester.getTopLeft(find.text('乙')).dy;
    final first = tester.getTopLeft(find.text('甲')).dy;
    expect(second, lessThan(first));

    // 标签过滤：选「工作」只剩乙；回到全部标签两篇都在。
    await tester.tap(find.widgetWithText(DataCenterChip, '工作'));
    await _settle(tester);
    expect(find.text('乙'), findsOneWidget);
    expect(find.text('甲'), findsNothing);
    await tester.tap(find.widgetWithText(DataCenterChip, '全部标签'));
    await _settle(tester);
    expect(find.text('甲'), findsOneWidget);

    // 编辑甲：改正文（保留标题与标签）→ 成功只留一条修改前快照。
    await tester.tap(find.text('甲'));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-body')),
      '甲改后的正文',
    );
    clock = clock.add(const Duration(minutes: 5));
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    expect(find.text('甲改后的正文'), findsOneWidget);
    final afterEdit = await session.service.notesStore.loadState();
    expect(afterEdit.history, hasLength(1));
    expect(afterEdit.history.single.body, '甲正文');
    expect(afterEdit.history.single.title, '甲');
    expect(afterEdit.history.single.tags, <String>['购物']);
    // 乙没动过 → 没有历史。
    expect(
      afterEdit.history.every((NoteHistoryEntry e) => e.noteId == jiaId),
      isTrue,
    );

    // 进历史再返回：原笔记还在（现值甲改后的正文）。
    await tester.scrollUntilVisible(
      find.byKey(const Key('note-history-open')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('note-history-open')));
    await _settle(tester);
    expect(find.byType(NoteHistoryPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('note-history-entry-0')));
    await _settle(tester);
    expect(find.text('甲正文'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(NoteHistoryPage), findsNothing);
    expect(find.text('甲改后的正文'), findsOneWidget);

    // 回列表：甲刚改过 → 排到最上面。
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('甲')).dy,
      lessThan(tester.getTopLeft(find.text('乙')).dy),
    );
  });

  testWidgets('notes-edit：校验失败保留输入、不新增快照；成功只多一条', (tester) async {
    coreNow = () => DateTime(2026, 12, 8, 17, 20);
    final session = await _buildSession(FakeRawStore());
    final commands = NotesCommands(session.service.notesStore);
    final added = await commands.add(body: '初版正文');
    final id = _idOf(added);
    await _pumpList(tester, session);
    await tester.tap(find.text('初版正文'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);

    // 失败：标题 51 码点 → 就地报错，输入保留，不写库、不多快照。
    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-title')),
      '字' * 51,
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('标题最多 50 个字，这条没有写入。'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('note-editor-title')),
          )
          .controller!
          .text,
      '字' * 51,
    );
    expect((await session.service.notesStore.loadState()).history, isEmpty);

    // 成功：改标题、正文与标签（加一个）→ 只有一条快照（改前）。
    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-title')),
      '新标题',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-body')),
      '新版正文',
    );
    await tester.ensureVisible(find.byKey(const Key('note-tag-selector')));
    await tester.tap(find.byKey(const Key('note-tag-selector')));
    await _settle(tester);
    await tester.enterText(find.byKey(const Key('note-tag-input')), '工作');
    await _settle(tester);
    await tester.tap(find.byKey(const Key('note-tag-add')));
    await _settle(tester);
    await tester.tapAt(const Offset(4, 4));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    final state = await session.service.notesStore.loadState();
    final note = state.notes.single;
    expect(note.id, id);
    expect(note.title, '新标题');
    expect(note.body, '新版正文');
    expect(note.tags, <String>['工作']);
    expect(state.history, hasLength(1));
    expect(state.history.single.body, '初版正文');
    expect(state.history.single.title, isNull, reason: '改前没有显式标题');
    expect(state.history.single.tags, isEmpty);
  });

  testWidgets('notes-detail / notes-tags：长正文、附件摘要、重复标签只留一份', (tester) async {
    coreNow = () => DateTime(2026, 12, 8, 17, 20);
    final session = await _buildSession(FakeRawStore());
    final commands = NotesCommands(session.service.notesStore);
    const longFirstLine = '长笔记标题行';
    const longBodyTail = '很长的一行正文';
    final longBody =
        '$longFirstLine\n${List<String>.filled(80, longBodyTail).join('\n')}';
    final added = await commands.add(body: longBody, tags: <String>['购物']);
    final id = _idOf(added);
    await commands.appendAttachmentSummary(id, summary: '小票 42 元');
    await _pumpList(tester, session);

    await tester.tap(find.text(longFirstLine));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('小票 42 元'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('小票 42 元'), findsOneWidget, reason: '附件摘要字段完整可见');
    expect(find.text(longBody), findsOneWidget, reason: '正文原样完整（不截断）');
    expect(find.text('购物'), findsOneWidget);

    // 编辑页再加一次「购物」→ 重名被拦，只留一份。
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    final selector = find.byKey(const Key('note-tag-selector'));
    await tester.scrollUntilVisible(
      selector,
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(tester);
    await tester.tap(selector);
    await _settle(tester);
    await tester.enterText(find.byKey(const Key('note-tag-input')), '购物');
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-add')), findsNothing);
    final item = find.byKey(const Key('note-tag-item-购物'));
    expect(find.byKey(const Key('note-tag-checked-购物')), findsOneWidget);
    await tester.tap(item);
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-checked-购物')), findsNothing);
    await tester.tap(item);
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-checked-购物')), findsOneWidget);
    final state = await session.service.notesStore.loadState();
    expect(state.notes.single.tags, <String>['购物'], reason: '不重复落库');
  });
}
