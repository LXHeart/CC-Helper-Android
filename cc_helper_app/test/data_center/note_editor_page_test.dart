// ============================================================================
// test/data_center/note_editor_page_test.dart —— 极简笔记编辑页验收
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/commands/notes_commands.dart';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/data_center/note_editor_view.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

class _PausedNotesStore extends FakeRawStore {
  Completer<void>? gate;

  @override
  Future<bool> write(String key, Object value) async {
    if (key == NotesStore.notesKey) await gate?.future;
    return super.write(key, value);
  }
}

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

Future<void> _openNew(WidgetTester tester, StorageSession session) async {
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
  await tester.tap(find.text('新增记录'));
  await _settle(tester);
}

void main() {
  setUp(() {
    setDB(null);
    addTearDown(() => coreNow = DateTime.now);
    coreNow = () => DateTime(2026, 12, 8, 17, 20);
  });

  testWidgets('新界面只显示简洁字段与实时 Unicode 码点字数', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await _openNew(tester, session);

    expect(find.text('标题（可空）'), findsOneWidget);
    expect(find.text('新增笔记'), findsOneWidget);
    expect(find.text('正文'), findsOneWidget);
    expect(find.text('开始书写'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    // P1-6：编辑画布底部多了标签输入框（标题 / 正文 / 标签输入）。
    expect(find.byKey(const Key('note-tag-selector')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('note-editor-title')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('note-editor-body')),
      findsOneWidget,
    );
    expect(find.byType(NoteEditorView), findsOneWidget);
    expect(find.text('笔记'), findsNothing);
    expect(find.textContaining('保存即校验并落盘'), findsNothing);
    expect(find.textContaining('Unicode码点'), findsNothing);
    expect(find.textContaining('≤50 Unicode'), findsNothing);
    expect(find.textContaining('≤5000 Unicode'), findsNothing);
    expect(find.textContaining('标题为空时动态取正文首行'), findsNothing);
    expect(find.textContaining('纯文本'), findsNothing);
    expect(find.textContaining('不渲染Markdown'), findsNothing);
    expect(find.byKey(const Key('dc-form-save-bar')), findsOneWidget);
    final saveFinder = find.byKey(const Key('dc-form-save'));
    expect(saveFinder, findsOneWidget);
    final saveSize = tester.getSize(saveFinder);
    expect(saveSize.width, greaterThanOrEqualTo(44));
    expect(saveSize.height, greaterThanOrEqualTo(44));

    final titleField = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(titleField.textInputAction, TextInputAction.next);
    expect(titleField.decoration!.filled, isTrue);
    expect(titleField.decoration!.enabledBorder, isA<OutlineInputBorder>());

    final metadataFinder = find.byKey(const Key('note-editor-metadata'));
    expect(metadataFinder, findsOneWidget);
    expect(find.textContaining('12月8日 17:20  |  0字'), findsOneWidget);
    final bodyField = tester.widget<TextField>(find.byType(TextField).at(1));
    expect(bodyField.minLines, 4);
    expect(bodyField.maxLines, isNull);
    expect(bodyField.keyboardType, TextInputType.multiline);
    expect(bodyField.decoration!.filled, isTrue);
    expect(bodyField.decoration!.enabledBorder, isA<OutlineInputBorder>());

    await tester.enterText(find.byType(TextField).at(1), '😀𠀀');
    await tester.pump();
    expect(find.textContaining('12月8日 17:20  |  2字'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CC-0240 码点边界、可选空白标题与保存结果一致', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await _openNew(tester, session);
    final title = find.byKey(const Key('note-editor-title'));
    final body = find.byKey(const Key('note-editor-body'));
    await tester.enterText(title, '😀' * (kNoteTitleMaxCodePoints + 1));
    await tester.enterText(body, '字' * (kNoteBodyMaxCodePoints + 1));
    await tester.pump();
    expect(find.textContaining('标题超出1字 · 正文超出1字'), findsOneWidget);
    await tester.enterText(title, ' ' * (kNoteTitleMaxCodePoints + 1));
    await tester.enterText(body, '字' * kNoteBodyMaxCodePoints);
    await tester.pump();
    expect(find.textContaining('超出'), findsNothing);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    final note = (await session.service.notesStore.loadState()).notes.single;
    expect(note.title, isNull);
    expect(note.body.runes.length, kNoteBodyMaxCodePoints);
  });

  testWidgets('底部保存新建与编辑，失败显示命令层文案并保留输入', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await _openNew(tester, session);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('正文不能是空的。'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      isEmpty,
    );

    final title = '字' * 51;
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byType(TextField).at(1), '正文内容');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('标题最多 50 个字，这条没有写入。'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      title,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '正文内容',
    );

    await tester.enterText(find.byType(TextField).at(0), '');
    await tester.enterText(find.byType(TextField).at(1), 'a' * 5001);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('正文最多 5000 字（追加后整篇也算），这条没有写入。'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      'a' * 5001,
    );

    await tester.enterText(find.byType(TextField).at(0), '旧标题');
    await tester.enterText(find.byType(TextField).at(1), '可编辑笔记正文');
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(find.text('旧标题'), findsOneWidget);
    await tester.tap(find.text('旧标题'));
    await _settle(tester);
    await tester.tap(find.text('编辑'));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    // P1-6：编辑画布底部多了标签输入框（标题 / 正文 / 标签输入）。
    expect(find.byKey(const Key('note-tag-selector')), findsOneWidget);
    expect(find.byKey(const Key('dc-form-save-bar')), findsOneWidget);
    final editSaveFinder = find.byKey(const Key('dc-form-save'));
    expect(editSaveFinder, findsOneWidget);
    expect(
      find.ancestor(of: editSaveFinder, matching: find.byType(AppBar)),
      findsNothing,
    );
    expect(tester.getSize(editSaveFinder).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(editSaveFinder).height, greaterThanOrEqualTo(44));
    await tester.enterText(find.byType(TextField).at(0), '更新标题');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    final updated = await session.service.notesStore.loadState();
    expect(updated.notes.single.title, '更新标题');
    expect(find.byKey(const Key('dc-form-save-bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('脏稿返回确认且无改动返回直接离开', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = await _buildSession(FakeRawStore());
    await _openNew(tester, session);
    await tester.enterText(find.byType(TextField).at(1), '未完成草稿');
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('放弃本次修改？'), findsOneWidget);
    expect(find.text('继续编辑'), findsOneWidget);
    expect(find.text('放弃本次修改'), findsOneWidget);
    await tester.tap(find.text('放弃本次修改'));
    await _settle(tester);
    expect(find.text('还没有笔记记录'), findsOneWidget);

    await tester.tap(find.text('新增记录'));
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('放弃本次修改？'), findsNothing);
    expect(find.text('还没有笔记记录'), findsOneWidget);
  });

  testWidgets('浅深主题与大字号、键盘及错误下画布可滚动且不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = await _buildSession(FakeRawStore());
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: ModuleFormPage(
              key: ValueKey<Brightness>(brightness),
              module: DataCenterModule.notes,
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byType(NoteEditorView), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      // P1-6：编辑画布底部多了标签输入框（标题 / 正文 / 标签输入）。
      expect(find.byKey(const Key('note-tag-selector')), findsOneWidget);
      expect(find.text('标题（可空）'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byType(TextField).at(1))
            .decoration!
            .hintText,
        '开始书写',
      );
      expect(find.byKey(const Key('dc-form-save-bar')), findsOneWidget);
      expect(tester.takeException(), isNull);

      final scrollable = find
          .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
          .first;
      expect(scrollable, findsOneWidget);

      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('正文不能是空的。'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 保存校验会聚焦正文；在本视口明确施加键盘高度，错误提示仍可见且不溢出。
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.text('正文不能是空的。'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('note-editor-body')),
        80,
        scrollable: scrollable,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('note-editor-body')),
        '有内容的草稿',
      );
      await tester.pump();
      expect(find.text('正文不能是空的。'), findsNothing);
      expect(tester.takeException(), isNull);

      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('浅深主题下顶栏与画布同色，整页连成一张底', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = await _buildSession(FakeRawStore());
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      // 换 key 重建页面状态，避免沿用上一轮主题已填的输入。
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey<Brightness>(brightness),
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            home: const ModuleFormPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byType(NoteEditorView), findsOneWidget);
      final tokens = brightness == Brightness.dark
          ? AppTokens.dark
          : AppTokens.light;
      final scaffold = tester.widget<Scaffold>(
        find
            .ancestor(
              of: find.byType(NoteEditorView),
              matching: find.byType(Scaffold),
            )
            .first,
      );
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(scaffold.backgroundColor, tokens.color('bg'));
      expect(
        appBar.backgroundColor,
        scaffold.backgroundColor,
        reason: '笔记页顶栏不应比画布多出一条色带',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('保存处理中输入冻结且返回不误弹脏稿确认', (tester) async {
    final store = _PausedNotesStore();
    final session = await _buildSession(store);
    await _openNew(tester, session);
    await tester.enterText(find.byType(TextField).at(1), '保存中草稿');
    final gate = Completer<void>();
    store.gate = gate;
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });

    await tester.tap(find.byKey(const Key('dc-form-save')));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).readOnly,
      isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃本次修改？'), findsNothing);
    expect(find.byType(ModuleFormPage), findsOneWidget);
    gate.complete();
    await _settle(tester);
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
