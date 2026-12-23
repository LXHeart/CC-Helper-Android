// ============================================================================
// test/settings/note_history_limit_test.dart —— F2 每篇笔记修改记录保留条数
// ----------------------------------------------------------------------------
// 依据：开发手册 §10.4（1–1000 整数；保存前列出会淘汰的数量；下调按每篇
//       新到旧截取，偏好与历史一起提交）+ §10.5（设置行与子页）。
//
// 【覆盖】
//   · resolveNoteHistoryLimit：1 / 10 / 1000 原样解析；0 / 1001 / 负数 / 小数串
//     / 脏值 / null → 默认 10（不猜）；
//   · SettingsState 默认 10、copyWith 生效；
//   · setNoteHistoryLimit：落盘往返、越界拒绝（不写盘、不误报失败）、
//     下调裁剪历史、调高不恢复已淘汰条目、信号源 noteHistoryLimitProvider
//     与 toolServicesProvider 同帧换值；
//   · 设置页：数据组内「笔记操作记录」行（默认 10 条）→ 子页输入校验 →
//     保存成功反馈；下调且会淘汰时先列条数（取消 = 零变更，确认才写）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider, toolServicesProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/settings/note_history_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart'
    show secureSecretStoreProvider;
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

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

ProviderContainer _container(
  StorageSession session,
  MemorySettingsPrefs prefs,
) {
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// 建一条带两段历史（B、A）的笔记；返回笔记 id。
Future<String> _seedHistory(StorageSession session, {int limit = 10}) async {
  final commands = NotesCommands(
    session.service.notesStore,
    historyLimit: limit,
  );
  final added = await commands.add(body: 'A');
  final id =
      ((added.data! as Map<String, dynamic>)['note']
          as Map<String, dynamic>)['id'] as String;
  await commands.update(id, body: 'B');
  await commands.update(id, body: 'C');
  return id;
}

Future<void> _pumpSettingsPage(
  WidgetTester tester,
  StorageSession session,
  MemorySettingsPrefs prefs,
) async {
  tester.view.physicalSize = const Size(500, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        themePrefsProvider.overrideWith((Ref ref) async => MemoryThemePrefs()),
        settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<SettingsGroup> _settingsGroups(WidgetTester tester) {
  final delegate =
      tester.widget<ListView>(find.byType(ListView).first).childrenDelegate
          as SliverChildListDelegate;
  return delegate.children.whereType<SettingsGroup>().toList();
}

SettingsRow _rowByTitle(SettingsGroup group, String title) {
  for (final child in group.children) {
    if (child is SettingsRow && child.title == title) return child;
    if (child is Column) {
      for (final inner in child.children) {
        if (inner is SettingsRow && inner.title == title) return inner;
      }
    }
  }
  fail('「${group.title}」组内找不到行「$title」');
}

/// 从设置页点开「笔记操作记录」子页（行在数据组内，需先滚到可见）。
Future<void> _openHistorySettings(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('笔记操作记录'),
    120,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('笔记操作记录'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 21, 10);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  group('F2 · resolveNoteHistoryLimit', () {
    test('1–1000 原样解析（int 或数字串）', () {
      expect(resolveNoteHistoryLimit(1), 1);
      expect(resolveNoteHistoryLimit(10), 10);
      expect(resolveNoteHistoryLimit(1000), 1000);
      expect(resolveNoteHistoryLimit('25'), 25);
      expect(resolveNoteHistoryLimit(' 1000 '), 1000);
    });

    test('越界 / 脏值 / 未设置 → 默认 10（不猜）', () {
      expect(resolveNoteHistoryLimit(null), 10);
      expect(resolveNoteHistoryLimit(0), 10);
      expect(resolveNoteHistoryLimit(1001), 10);
      expect(resolveNoteHistoryLimit(-3), 10);
      expect(resolveNoteHistoryLimit('abc'), 10);
      expect(resolveNoteHistoryLimit(''), 10);
      expect(resolveNoteHistoryLimit('1.5'), 10);
      expect(resolveNoteHistoryLimit(2.5), 10);
    });
  });

  group('F2 · SettingsState 与信号源', () {
    test('默认 10；copyWith(noteHistoryLimit:) 只改这一项', () {
      const state = SettingsState(loading: false);
      expect(state.noteHistoryLimit, 10);
      final next = state.copyWith(noteHistoryLimit: 30);
      expect(next.noteHistoryLimit, 30);
      expect(next.noteMaxTags, state.noteMaxTags);
    });

    test('noteHistoryLimitProvider：未设置 / 脏值 → 10；持久值 → 原样', () async {
      final session = await _buildSession(FakeRawStore());
      final empty = _container(session, MemorySettingsPrefs());
      await empty.read(settingsPrefsProvider.future);
      expect(empty.read(noteHistoryLimitProvider), 10);

      final dirty = _container(
        session,
        MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.noteHistoryLimit: 0,
        }),
      );
      await dirty.read(settingsPrefsProvider.future);
      expect(dirty.read(noteHistoryLimitProvider), 10);

      final set = _container(
        session,
        MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.noteHistoryLimit: 42,
        }),
      );
      await set.read(settingsPrefsProvider.future);
      expect(set.read(noteHistoryLimitProvider), 42);
    });
  });

  group('F2 · setNoteHistoryLimit', () {
    test('保存往返：落盘轻偏好 + 状态 + 信号源同帧换值', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      await container.read(settingsProvider.future);
      expect(container.read(noteHistoryLimitProvider), 10);
      expect(
        container.read(toolServicesProvider).notesCommands!.historyLimit,
        10,
      );

      final ok = await container
          .read(settingsProvider.notifier)
          .setNoteHistoryLimit(25);
      expect(ok, isTrue);
      expect(container.read(settingsProvider).value!.noteHistoryLimit, 25);
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), 25);
      expect(container.read(noteHistoryLimitProvider), 25);
      expect(
        container.read(toolServicesProvider).notesCommands!.historyLimit,
        25,
      );
    });

    test('越界拒绝：不写盘、不改状态、不误报保存失败', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      await container.read(settingsProvider.future);
      final notifier = container.read(settingsProvider.notifier);

      expect(await notifier.setNoteHistoryLimit(0), isFalse);
      expect(await notifier.setNoteHistoryLimit(1001), isFalse);
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), isNull);
      final state = container.read(settingsProvider).value!;
      expect(state.noteHistoryLimit, 10);
      expect(state.actionError, isNull, reason: '拒绝 ≠ 保存失败');
      expect(state.busy, isFalse);
    });

    test('下调裁剪每篇历史到新上限；调高不恢复已淘汰条目', () async {
      final session = await _buildSession(FakeRawStore());
      final id = await _seedHistory(session);
      final prefs = MemorySettingsPrefs();
      final container = _container(session, prefs);
      await container.read(settingsProvider.future);
      final notifier = container.read(settingsProvider.notifier);

      expect(await notifier.setNoteHistoryLimit(1), isTrue);
      var state = await session.service.notesStore.loadState();
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>['B']);
      expect(state.notes.single.id, id);
      expect(state.notes.single.body, 'C');

      expect(await notifier.setNoteHistoryLimit(50), isTrue);
      state = await session.service.notesStore.loadState();
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>['B']);
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), 50);
    });

    test('裁剪失败（笔记库读不出）→ 回滚偏好、如实失败，不留下半截设置', () async {
      final store = FakeRawStore();
      final session = await _buildSession(store);
      await _seedHistory(session);
      final prefs = MemorySettingsPrefs();
      final container = _container(session, prefs);
      await container.read(settingsProvider.future);

      store.failReadKeys.add(StorageKeys.notes);
      final ok = await container
          .read(settingsProvider.notifier)
          .setNoteHistoryLimit(1);
      expect(ok, isFalse);
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), 10, reason: '回滚旧值');
      final state = container.read(settingsProvider).value!;
      expect(state.noteHistoryLimit, 10);
      expect(state.actionError, '保存失败，请重试');
    });
  });

  group('F2 · 设置页与子页', () {
    testWidgets('数据组内有「笔记操作记录」行，值如实显示当前条数', (tester) async {
      final session = await _buildSession(FakeRawStore());
      final prefs = MemorySettingsPrefs();
      await _pumpSettingsPage(tester, session, prefs);

      final groups = _settingsGroups(tester);
      expect(groups, hasLength(14), reason: '新行落在既有「数据」组内，不加组');
      final dataGroup = groups.singleWhere((SettingsGroup g) => g.title == '数据');
      final row = _rowByTitle(dataGroup, '笔记操作记录');
      expect(row.valueText, '10 条');
      expect(row.description, '修改前完整内容 · 默认保留 10 条');
      expect(row.onTap, isNotNull);
    });

    testWidgets('子页输入校验：空 / 0 / 1001 / 小数都不落盘、就地报错', (tester) async {
      final session = await _buildSession(FakeRawStore());
      final prefs = MemorySettingsPrefs();
      await _pumpSettingsPage(tester, session, prefs);
      await _openHistorySettings(tester);
      expect(find.byType(NoteHistorySettingsPage), findsOneWidget);
      expect(find.text('默认 10 条，超出时保留最近的修改前内容。'), findsOneWidget);
      expect(find.text('保存修改前的标题、正文和标签，点开记录即可查看全文。'), findsOneWidget);

      for (final bad in <String>['', '0', '1001', '1.5', 'abc']) {
        await tester.enterText(
          find.byKey(const Key('note-history-limit-input')),
          bad,
        );
        await tester.tap(find.byKey(const Key('note-history-settings-save')));
        await tester.pumpAndSettle();
        expect(find.text('请输入 1–1000 的整数。'), findsOneWidget, reason: bad);
        expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), isNull);
      }
    });

    testWidgets('保存 25 条：成功反馈 + 落盘 + 返回后设置行更新', (tester) async {
      final session = await _buildSession(FakeRawStore());
      final prefs = MemorySettingsPrefs();
      await _pumpSettingsPage(tester, session, prefs);
      await _openHistorySettings(tester);

      await tester.enterText(
        find.byKey(const Key('note-history-limit-input')),
        '25',
      );
      await tester.tap(find.byKey(const Key('note-history-settings-save')));
      await tester.pumpAndSettle();
      expect(find.text('已保存，每篇笔记最多保留 25 条。'), findsOneWidget);
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), 25);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final dataGroup = _settingsGroups(
        tester,
      ).singleWhere((SettingsGroup g) => g.title == '数据');
      expect(_rowByTitle(dataGroup, '笔记操作记录').valueText, '25 条');
    });

    testWidgets('下调会淘汰：先列条数，取消零变更；确认后偏好与历史一起更新', (tester) async {
      final session = await _buildSession(FakeRawStore());
      await _seedHistory(session);
      final prefs = MemorySettingsPrefs();
      await _pumpSettingsPage(tester, session, prefs);
      await _openHistorySettings(tester);

      await tester.enterText(
        find.byKey(const Key('note-history-limit-input')),
        '1',
      );
      await tester.tap(find.byKey(const Key('note-history-settings-save')));
      await tester.pumpAndSettle();
      expect(find.text('把保留条数改为 1 条？'), findsOneWidget);
      expect(find.text('会淘汰 1 条较早的修改记录'), findsOneWidget);

      // 取消 → 零变更。
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), isNull);
      expect(
        (await session.service.notesStore.loadState()).history,
        hasLength(2),
      );

      // 再保存 → 确认 → 偏好与历史一起落定。
      await tester.tap(find.byKey(const Key('note-history-settings-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-history-evict-confirm')));
      await tester.pumpAndSettle();
      expect(prefs.getInt(SettingsPrefKeys.noteHistoryLimit), 1);
      expect(find.text('已保存，每篇笔记最多保留 1 条。'), findsOneWidget);
      final history = (await session.service.notesStore.loadState()).history;
      expect(history.map((NoteHistoryEntry e) => e.body), <String>['B']);
    });
  });
}
