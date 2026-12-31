// ============================================================================
// test/chat/chat_home_flow_test.dart —— 对话首页（原型 home）
// ----------------------------------------------------------------------------
// ① 输入一行 → 开岛进设置 → 返回后草稿仍在；
// ② 发一条需确认的待办，先取消后待办为空；再确认一次只新增一条。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

ToolServices _services(InMemoryTodoRepository todo) => ToolServices(
  ledger: InMemoryLedgerRepository(),
  expiry: InMemoryExpiryRepository(),
  todo: todo,
  weight: InMemoryWeightRepository(),
  kit: const TransitionalKitService(),
);

Widget _draftHost() => ProviderScope(
  overrides: <Override>[
    llmClientProvider.overrideWithValue(ScriptedLlmClient()),
    scriptedChatModels,
    keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
    chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
  ],
  child: MaterialApp(
    theme: buildTheme(AppTokens.light),
    home: const ChatPage(),
    routes: <String, WidgetBuilder>{
      '/settings': (_) => const Scaffold(body: Text('设置占位')),
    },
  ),
);

String _draftText(WidgetTester tester) {
  final editable = tester.widget<EditableText>(
    find.descendant(
      of: find.byKey(const Key('chat-input')),
      matching: find.byType(EditableText),
    ),
  );
  return editable.controller.text;
}

void main() {
  testWidgets('开岛进设置再返回，草稿保留', (tester) async {
    await tester.pumpWidget(_draftHost());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '先写着，回来再发');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('island-capsule')));
    await tester.pumpAndSettle();
    final settings = find.byKey(const Key('island-menu-settings'));
    await tester.drag(
      find.byKey(const Key('island-menu-grid')),
      const Offset(0, -125),
    );
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('设置占位'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-input')), findsOneWidget);
    expect(_draftText(tester), '先写着，回来再发');
  });

  testWidgets('取消待办不落库，再确认只新增一条', (tester) async {
    final todo = InMemoryTodoRepository();
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('t1', 'todo.add', <String, Object>{
          'title': '给花浇水',
          'dueDate': '明天',
        }),
        <LlmEvent>[const TextDelta('请确认'), const Done()],
        toolCallEvents('t2', 'todo.add', <String, Object>{
          'title': '给花浇水',
          'dueDate': '明天',
        }),
        <LlmEvent>[const TextDelta('请确认'), const Done()],
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
          toolServicesProvider.overrideWithValue(_services(todo)),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send() async {
      await tester.enterText(find.byKey(const Key('chat-input')), '明天下午三点提醒我给花浇水');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }

    await send();
    expect(find.text('待确认'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatPage)),
    );
    expect(container.read(confirmationRegistryProvider).pending, hasLength(1));

    await tester.ensureVisible(
      find.byKey(const Key('card-action-confirm_cancel')),
    );
    await tester.tap(find.byKey(const Key('card-action-confirm_cancel')));
    await tester.pumpAndSettle();
    expect(await todo.list(), isEmpty, reason: '取消不执行写入');
    expect(container.read(confirmationRegistryProvider).pending, isEmpty);

    await send();
    expect(find.text('待确认'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    await tester.pumpAndSettle();

    final rows = await todo.list();
    expect(rows, hasLength(1), reason: '确认一次只新增一条');
    expect(rows.single.title, '给花浇水');
  });
}
