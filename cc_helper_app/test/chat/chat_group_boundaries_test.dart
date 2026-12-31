import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' as core;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

class _PagedHistory implements ChatHistorySource {
  int calls = 0;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    calls++;
    if (beforeId != null) {
      return ChatHistoryPage(
        entries: [
          ChatHistoryEntry(
            id: 'u-old',
            role: 'user',
            text: '历史组问题',
            createdAt: DateTime(2026, 12, 5, 23, 58),
          ),
        ],
        hasMore: false,
      );
    }
    return ChatHistoryPage(
      entries: [
        ChatHistoryEntry(
          id: 'a-old',
          role: 'agent',
          text: '跨页组回复',
          createdAt: DateTime(2026, 12, 5, 23, 59),
        ),
        ChatHistoryEntry(
          id: 'a-new',
          role: 'agent',
          text: '跨日组回复',
          createdAt: DateTime(2026, 12, 6, 0, 1),
        ),
        ChatHistoryEntry(
          id: 'u-new',
          role: 'user',
          text: '新组问题',
          createdAt: DateTime(2026, 12, 6, 9, 12),
        ),
        ChatHistoryEntry(
          id: 'a-last',
          role: 'agent',
          text: '新组回答',
          createdAt: DateTime(2026, 12, 6, 9, 13),
        ),
      ],
      hasMore: true,
    );
  }
}

void main() {
  testWidgets('分页首项有时间、跨日助手另起分隔、载入前页后合并回所属组', (tester) async {
    final previousClock = core.coreNow;
    core.coreNow = () => DateTime(2026, 12, 6, 10);
    addTearDown(() => core.coreNow = previousClock);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final history = _PagedHistory();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('test')),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ChatPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('昨天 23:59'), findsOneWidget, reason: '分页首项不能没有时间');
    expect(find.text('今天 00:01'), findsOneWidget, reason: '助手跨日必须分隔');
    expect(find.text('09:12'), findsOneWidget);
    expect(find.text('09:13'), findsNothing, reason: '助手跟随用户组');
    final controller = ProviderScope.containerOf(
      tester.element(find.byType(ChatPage)),
    ).read(chatControllerProvider.notifier);
    await controller.loadOlder();
    await tester.pumpAndSettle();
    expect(find.text('昨天 23:58'), findsOneWidget);
    expect(find.text('昨天 23:59'), findsNothing, reason: '跨页助手重新跟随此前用户组');
    expect(find.text('今天 00:01'), findsOneWidget);
    expect(find.text('09:12'), findsOneWidget);
    expect(history.calls, 2);
    expect(tester.takeException(), isNull);
  });
}
