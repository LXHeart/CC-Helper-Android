// ============================================================================
// test/data_center/notes_tag_filter_test.dart —— P1-6 笔记升级：列表筛选 +
// 标签管理 + 编辑页标签
// ----------------------------------------------------------------------------
//
// · 列表关键词检索与对话 `notes.query` 同一口径（多词 AND、命中标签）；
// · 标签 chip 筛选、时间 chip 筛选（今天 / 近 7 天 / 近 30 天）；
// · 「管理标签」改名（chip 跟随）与删除（筛选回落「全部标签」，笔记保留）；
// · 编辑页加标签（最多 3 个，第 4 个就地报错）、保存后列表行显示标签。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart' show Note;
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
}

/// 固定「现在」：2026-12-08 17:20（与 note_editor_page_test 同一缝）。
DateTime _now() => DateTime(2026, 12, 8, 17, 20);

Note _seedNote(
  String id, {
  required String body,
  List<String> tags = const <String>[],
  int? updatedAt,
}) => Note(
  id: id,
  body: body,
  createdAt: updatedAt ?? _now().millisecondsSinceEpoch,
  updatedAt: updatedAt ?? _now().millisecondsSinceEpoch,
  source: 'manual',
  tags: tags,
);

void main() {
  setUp(() {
    setDB(null);
    addTearDown(() => coreNow = DateTime.now);
    coreNow = _now;
  });

  testWidgets('关键词检索与对话查询同一口径（多词 AND、命中标签）', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '牛奶放在冰箱上层', tags: <String>['购物']),
        _seedNote('n2', body: '牛奶已经喝完了'),
        _seedNote('n3', body: '周报草稿', tags: <String>['工作']),
      ],
    );
    await _pumpList(tester, session);

    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('牛奶已经喝完了'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('notes-search')), '牛奶 冰箱');
    await _settle(tester);
    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('牛奶已经喝完了'), findsNothing);

    await tester.enterText(find.byKey(const Key('notes-search')), '购物');
    await _settle(tester);
    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('周报草稿'), findsNothing);
  });

  testWidgets('标签 chip 与时间 chip 筛选叠加', (tester) async {
    final session = await _buildSession(FakeRawStore());
    final old = DateTime(2026, 10, 20, 9).millisecondsSinceEpoch;
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '今天的购物单', tags: <String>['购物']),
        _seedNote('n2', body: '上个月的购物单', tags: <String>['购物'], updatedAt: old),
        _seedNote('n3', body: '今天的工作记录', tags: <String>['工作']),
      ],
    );
    await _pumpList(tester, session);

    await tester.tap(find.widgetWithText(DataCenterChip, '购物'));
    await _settle(tester);
    expect(find.text('今天的购物单'), findsOneWidget);
    expect(find.text('上个月的购物单'), findsOneWidget);
    expect(find.text('今天的工作记录'), findsNothing);

    await tester.tap(find.text('今天'));
    await _settle(tester);
    expect(find.text('今天的购物单'), findsOneWidget);
    expect(find.text('上个月的购物单'), findsNothing);

    await tester.tap(find.text('全部时间'));
    await _settle(tester);
    expect(find.text('上个月的购物单'), findsOneWidget);
  });

  testWidgets('管理标签：改名后 chip 跟随；删除后筛选回落，笔记保留', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '购物清单', tags: <String>['购物']),
      ],
    );
    await _pumpList(tester, session);

    await tester.tap(find.widgetWithText(DataCenterChip, '购物'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    expect(find.text('管理标签'), findsOneWidget);

    await tester.tap(find.text('改名'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '采购',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    expect(find.text('采购'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-note-tag-done')));
    await _settle(tester);
    // 管理页关闭后，列表筛选的「购物」已不存在 → 回落「全部标签」。
    expect(find.text('购物清单'), findsOneWidget);
    expect(find.text('采购'), findsWidgets, reason: '标签 chip 与行内标签位都显示新名');

    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-delete-confirm')));
    await _settle(tester);
    expect(find.text('还没有标签，去笔记里加一个吧。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-note-tag-done')));
    await _settle(tester);
    expect(find.text('购物清单'), findsOneWidget, reason: '删标签不删笔记');
    expect(find.byKey(const Key('dc-note-tag-manage')), findsNothing);
  });

  testWidgets('编辑页加标签：最多 3 个，第 4 个就地报错；保存后行内显示', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await _pumpList(tester, session);
    await tester.tap(find.text('新增笔记'));
    await _settle(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-body')),
      '带标签的笔记正文',
    );
    for (final tag in <String>['购物', '冰箱', '待办']) {
      await tester.enterText(find.byKey(const Key('note-tag-input')), tag);
      await tester.tap(find.byKey(const Key('note-tag-add')));
      await _settle(tester);
      expect(
        find.byKey(ValueKey<String>('note-tag-chip-$tag')),
        findsOneWidget,
      );
    }
    await tester.enterText(find.byKey(const Key('note-tag-input')), '第四个');
    await tester.tap(find.byKey(const Key('note-tag-add')));
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-error')), findsOneWidget);
    expect(find.text('每条笔记最多 3 个标签。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('带标签的笔记正文'), findsOneWidget);
    expect(find.text('购物 · 冰箱 · 待办'), findsOneWidget);
  });
}
