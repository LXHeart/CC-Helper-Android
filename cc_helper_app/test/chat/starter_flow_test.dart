import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/briefing_card.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show Habit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

class _PhotoChannel implements AttachmentChannel {
  @override
  Future<AttachmentPickResult> takePhoto() async =>
      AttachmentPickResult.attached(
        const ChatAttachment(
          kind: AttachmentKind.image,
          name: 'milk.jpg',
          bytes: 10,
          path: '/nonexistent/starter-milk.jpg',
        ),
      );

  @override
  Future<AttachmentPickResult> pickImages(int limit) async =>
      const AttachmentPickResult.cancelled();

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async => const AttachmentPickResult.cancelled();
}

Finder _keyWithPrefix(String prefix) {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  });
}

class _BrokenHistory implements ChatHistorySource {
  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async =>
      throw StateError('unreadable');
}

Future<(ProviderContainer, ScriptedLlmClient)> _pumpApp(
  WidgetTester tester, {
  bool hasKey = false,
  bool briefing = false,
  ChatHistorySource? history,
}) async {
  final llm = ScriptedLlmClient();
  final container = ProviderContainer(
    overrides: [
      briefingClockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 8)),
      llmClientProvider.overrideWithValue(llm),
      scriptedChatModels,
      keyStoreProvider.overrideWithValue(
        FakeKeyStore(hasKey ? 'sk-test' : null),
      ),
      chatHistoryProvider.overrideWithValue(
        history ?? InMemoryChatHistorySource(),
      ),
      attachmentChannelProvider.overrideWithValue(_PhotoChannel()),
      notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
      notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith(
        (ref) async =>
            MemorySettingsPrefs({SettingsPrefKeys.briefingEnabled: briefing}),
      ),
    ],
  );
  addTearDown(container.dispose);
  final session = container.read(storageSessionProvider);
  await session.load();
  if (briefing) {
    await session.service.habitsStore.mutate(
      (habits, checkins) => (
        habits: [
          const Habit(
            id: 'starter-habit',
            name: '读书',
            createdAtLocalDay: '2026-12-23',
          ),
        ],
        checkins: checkins,
      ),
    );
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CcHelperApp()),
  );
  await tester.pumpAndSettle();
  final skip = find.byKey(const Key('connect-ai-skip'));
  if (!hasKey && skip.evaluate().isNotEmpty) {
    await tester.tap(skip);
    await tester.pumpAndSettle();
  }
  return (container, llm);
}

/// 把控件滚进视口后点击。
///
/// ⚠️ `ensureVisible` 即使控件**已经看得见**，也会把它顶到消息流视口的最上沿。
///   聊天页既有口径是「消息流视口从屏幕顶部起、首条内容靠列表内边距避开降级
///   横幅」（`chat_page_shell_test` 钉住）——无密钥 / 降级态那条最上沿盖着满宽
///   横幅，点上去会被横幅吃掉。已可见的例句直接点击。
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      -240,
      scrollable: find
          .descendant(
            of: find.byType(ChatPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  if (!_alreadyInFlow(tester, finder)) {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// 控件是否**整个**落在消息流视口里（不在消息流里的控件一律返回 false）。
bool _alreadyInFlow(WidgetTester tester, Finder finder) {
  final flow = find.byKey(const Key('chat-message-list'));
  if (flow.evaluate().isEmpty || finder.evaluate().isEmpty) return false;
  final viewport = tester.getRect(flow);
  final target = tester.getRect(finder);
  return target.top >= viewport.top && target.bottom <= viewport.bottom;
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'offline example only fills draft; sending saves once with no model',
    (tester) async {
      final (container, llm) = await _pumpApp(tester);
      await _tapVisible(tester, find.byKey(const Key('starter-ledger')));
      expect(container.read(chatControllerProvider).draft, '记一笔午餐 35');
      expect((await container.read(ledgerRepositoryProvider).list()), isEmpty);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((e) => e.role == ChatRole.user),
        isEmpty,
      );
      expect(llm.callCount, 0);

      await tester.tap(find.byKey(const Key('chat-input')));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final records = await container.read(ledgerRepositoryProvider).list();
      expect(records, hasLength(1));
      expect(records.single.amountCents, 3500);
      expect(records.single.categoryName, '餐饮');
      expect(llm.callCount, 0);
      expect(find.byKey(const Key('starter-ledger')), findsNothing);
    },
  );

  testWidgets('a default briefing does not hide the first-use examples', (
    tester,
  ) async {
    final (container, _) = await _pumpApp(tester, briefing: true);
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .any((e) => e.card?.module == CardModule.briefing),
      isTrue,
    );
    await _tapVisible(tester, find.byKey(const Key('starter-weight')));
    expect(container.read(chatControllerProvider).draft, '今天 67.5 公斤');
  });

  testWidgets('typed draft disables examples and remains unchanged', (
    tester,
  ) async {
    final (container, _) = await _pumpApp(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '我的原稿');
    await tester.pumpAndSettle();
    final button = tester.widget<TextButton>(
      find.byKey(const Key('starter-ledger')),
    );
    expect(button.onPressed, isNull);
    expect(container.read(chatControllerProvider).draft, '我的原稿');
  });

  testWidgets('pending photo disables examples; removing it re-enables them', (
    tester,
  ) async {
    final (container, llm) = await _pumpApp(tester);
    await _tapVisible(tester, find.byKey(const Key('chat-camera-button')));
    await tester.tap(find.byKey(const Key('camera-preview-use')));
    await tester.pumpAndSettle();
    expect(_keyWithPrefix('chat-attachment-bar-'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('starter-ledger')))
          .onPressed,
      isNull,
    );
    expect(container.read(chatControllerProvider).draft, isEmpty);
    expect(llm.callCount, 0);
    await _tapVisible(tester, _keyWithPrefix('chat-attachment-remove-'));
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('starter-ledger')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'model availability chooses todo; network failure switches to weight',
    (tester) async {
      final (container, llm) = await _pumpApp(tester, hasKey: true);
      expect(find.byKey(const Key('starter-todo')), findsOneWidget);
      expect(find.byKey(const Key('starter-weight')), findsNothing);
      container.read(connectivityProvider.notifier).reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('starter-todo')), findsNothing);
      expect(find.byKey(const Key('starter-weight')), findsOneWidget);
      expect(llm.callCount, 0);
    },
  );

  testWidgets('prior user history does not show a first-use guide', (
    tester,
  ) async {
    final history = InMemoryChatHistorySource();
    await history.append(
      ChatHistoryEntry(
        id: 'old-user',
        role: 'user',
        text: '之前的对话',
        createdAt: DateTime(2026, 12, 4),
      ),
    );
    await _pumpApp(tester, history: history);
    expect(find.byKey(const Key('starter-ledger')), findsNothing);
  });

  testWidgets('unreadable history is not treated as a first conversation', (
    tester,
  ) async {
    await _pumpApp(tester, history: _BrokenHistory());
    expect(find.textContaining('对话历史读取失败'), findsOneWidget);
    expect(find.byKey(const Key('starter-ledger')), findsNothing);
  });

  testWidgets(
    'result edit opens original fields offline and shows saved detail',
    (tester) async {
      final (container, llm) = await _pumpApp(tester);
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final repo = container.read(ledgerRepositoryProvider);
      final before = (await repo.list()).single;
      container.read(chatControllerProvider.notifier).setDraft('保留这段下一条消息');
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('card-action-edit')));
      expect(find.byType(ModuleFormPage), findsOneWidget);
      expect(
        tester.widget<ModuleFormPage>(find.byType(ModuleFormPage)).id,
        before.id,
      );
      final amount = find.byWidgetPredicate(
        (widget) => widget is TextField && widget.controller?.text == '35.00',
      );
      expect(amount, findsOneWidget);
      await tester.enterText(amount, '36.50');
      await _tapVisible(tester, find.widgetWithText(FilledButton, '保存修改'));
      expect(find.byType(ModuleDetailPage), findsOneWidget);
      expect(
        tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
        before.id,
      );
      expect(find.textContaining('36.50'), findsWidgets);
      final after = (await repo.list()).single;
      expect(after.id, before.id);
      expect(after.amountCents, 3650);
      expect(after.categoryId, before.categoryId);
      expect(after.source, before.source);
      expect(container.read(chatControllerProvider).draft, '保留这段下一条消息');
      expect(llm.callCount, 0);
    },
  );

  testWidgets('deleted card target cannot become a new editable record', (
    tester,
  ) async {
    final (container, _) = await _pumpApp(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    final repo = container.read(ledgerRepositoryProvider);
    await repo.remove((await repo.list()).single.id);
    await _tapVisible(tester, find.byKey(const Key('card-action-edit')));
    expect(find.text('这条记录读不出来，没法编辑。'), findsOneWidget);
    expect(find.byKey(const Key('dc-form-save-bar')), findsNothing);
    expect(await repo.list(), isEmpty);
  });

  testWidgets('briefing action opens today locally', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44);
    addTearDown(tester.view.reset);
    final (container, llm) = await _pumpApp(tester, briefing: true);
    final briefingEntry = container
        .read(chatControllerProvider)
        .entries
        .singleWhere((entry) => entry.card?.module == CardModule.briefing);
    expect(briefingEntry.historyReadOnly, isFalse);
    final card = find.byWidgetPredicate(
      (widget) =>
          widget is BriefingCard && widget.card.module == CardModule.briefing,
    );
    final action = find.descendant(of: card, matching: find.text('查看日常安排'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await _tapVisible(tester, action);
    expect(find.byType(ChatPage), findsNothing);
    expect(llm.callCount, 0);
  });
}
