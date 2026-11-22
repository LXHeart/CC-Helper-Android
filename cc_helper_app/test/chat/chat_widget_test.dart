// ============================================================================
// test/chat/chat_widget_test.dart —— 对话页 widget 测试
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §7
//       · CHAT-AC-01（无 key → 规则模式标识 + 去设置入口 + 不白屏）
//       · CHAT-AC-03（纯空白不可发送）
//       · CHAT-AC-04（>2000 禁发 + 就地提示）
//       · CHAT-AC-06（失败就地标记 + 重试 / 放弃）
//       + design-spec §2.8（降级横幅三态）
// ============================================================================

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/chat/widgets/scroll_to_latest_fab.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cc_helper_app/agent/chat_history.dart';

import '../support/mocks.dart';

/// 假历史源（分页可编排）。
class _FakeHistorySource implements ChatHistorySource {
  _FakeHistorySource(this.entries);

  final List<ChatHistoryEntry> entries;
  int calls = 0;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    calls += 1;
    return ChatHistoryPage(entries: entries, hasMore: false);
  }
}

/// 空回调。
void _noop() {}

/// 包一层主题。
Widget _themed(Widget child) {
  return MaterialApp(
    theme: buildTheme(AppTokens.light),
    home: Scaffold(body: child),
  );
}

void main() {
  group('降级横幅三态', () {
    testWidgets('无 key：显示规则模式标识 + 「去设置」', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(availability: AgentAvailability.noKey),
        ),
      );
      expect(find.textContaining('本地规则模式（能力受限）'), findsOneWidget);
      expect(find.text('去设置'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing, reason: '降级横幅不提供关闭叉');
    });

    testWidgets('断网：显示「连接不上服务」+ 「重试」', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(availability: AgentAvailability.offline),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.textContaining('连接不上服务'),
        ),
        findsOneWidget,
      );
      expect(find.text('重试'), findsOneWidget);
    });

    testWidgets('恢复：横幅自动消失（不占位）', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(availability: AgentAvailability.normal),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.textContaining('本地规则模式'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.textContaining('连接不上服务'),
        ),
        findsNothing,
      );
      expect(find.byType(DegradationBanner), findsOneWidget);
      expect(tester.getSize(find.byType(DegradationBanner)).height, 0);
    });
  });

  group('对话页', () {
    testWidgets('无 key：进入对话页即见规则模式标识与去设置入口（CHAT-AC-01）',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('本地规则模式（能力受限）'), findsOneWidget);
      // 横幅动作 + 空流引导各有一个「去设置」入口（互达）。
      expect(find.text('去设置'), findsNWidgets(2));
      expect(find.text('你好，我是 CC Helper。'), findsOneWidget);
    });

    testWidgets('纯空白不可发送（CHAT-AC-03）', (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '    ');
      await tester.pumpAndSettle();
      final send = tester.widget<InkWell>(find.byKey(const Key('chat-send-button')));
      expect(send.onTap, isNull, reason: '纯空白时发送钮不可点');
      expect(llm.callCount, 0);
    });

    testWidgets('超过 2000 字：禁发 + 就地提示，输入内容保留（CHAT-AC-04）',
        (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      final longText = 'a' * 2001;
      await tester.enterText(find.byKey(const Key('chat-input')), longText);
      await tester.pumpAndSettle();
      expect(find.text('超出上限，请精简'), findsOneWidget);
      expect(find.text('2001/2000'), findsOneWidget);
      final send = tester.widget<InkWell>(find.byKey(const Key('chat-send-button')));
      expect(send.onTap, isNull, reason: '超限时发送钮不可点');
      expect(
        tester.widget<TextField>(find.byKey(const Key('chat-input'))).controller!.text,
        longText,
        reason: '已输入内容保留可编辑',
      );
    });

    testWidgets('发送失败：就地标记 + 重试 / 放弃；重试成功（CHAT-AC-06）',
        (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // 失败就地标记：气泡仍在 + 失败原因 + 重试 / 放弃。
      // ⚠️ **批 2 调整**：LLM 失败后规则兜底接管并**出结果卡片**（直接落库 + 卡片，
      //    AD-007）→ 消息流内容变高 → 自动滚到最新（design-spec §2.7）。
      //    因此断言用户气泡前**先滚回顶部**（ListView 只构建可见项）。
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget);
      expect(find.textContaining('网络不通'), findsOneWidget);
      expect(find.byKey(const Key('chat-retry-button')), findsOneWidget);
      expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);

      // 重试：同一条重跑 → 成功回复。
      // ⚠️ 批 2：重试走**同一个消息 id 的幂等作用域** → 若规则兜底已落库，
      //    命中「消息级已执行标记」→ 不重复落库（TOOL-AC-21）。
      await tester.tap(find.byKey(const Key('chat-retry-button')));
      await tester.pumpAndSettle();
      // 上面为了找重试钮已滚到顶部 → 新的回复在最下方，先滚回底部再断言。
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(find.text('记好了'), findsOneWidget);
      expect(llm.callCount, 2, reason: '重试是同一条消息重跑');
    });

    testWidgets('放弃：消息标记为已放弃', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      // 批 2：兜底会出结果卡片 → 内容变高 → 自动滚到最新；先滚回顶部找放弃钮。
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-abandon-button')));
      await tester.pumpAndSettle();
      expect(find.text('已放弃'), findsOneWidget);
    });

    testWidgets('规则模式：未配 key 时不发任何请求，走本地规则应答', (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(llm.callCount, 0, reason: 'DoD 98：未配 key 不发任何请求');
      expect(find.textContaining('本地规则模式（能力受限）已识别'), findsOneWidget);
      // 批 2：规则模式**直接落库 + 出结果卡片**（AD-007）→ 金额同时出现在
      // 卡片摘要、卡片字段与兜底文案里（不再断言「恰好一处」）。
      expect(find.textContaining('¥35.00'), findsAtLeastNWidgets(1));
    });

    testWidgets('上滚分页：更早历史可加载，到底有提示', (tester) async {
      final history = _FakeHistorySource(<ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'old1',
          role: 'user',
          text: '更早的一条',
          createdAt: DateTime(2026, 11, 20, 9),
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            chatHistoryProvider.overrideWithValue(history),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      // 第一页历史进入消息流。
      expect(find.text('更早的一条'), findsOneWidget);
      expect(find.text('没有更早的消息了'), findsOneWidget);
      expect(history.calls, 1);
    });

    testWidgets('排队式：处理中继续发送 → 排队胶囊；上滚出「回到最新」钮',
        (tester) async {
      final llm = ScriptedLlmClient(autoClose: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 第一条：请求挂起（不结束）→ 处理中。
      await tester.enterText(find.byKey(const Key('chat-input')), '第一条');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('正在处理…'), findsOneWidget);

      // 处理中继续发送 → 第二条带「排队中」胶囊。
      await tester.enterText(find.byKey(const Key('chat-input')), '第二条');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('排队中'), findsOneWidget);
      expect(llm.callCount, 1, reason: '排队中的消息还没开始处理');

      // 第一条完成 → 第二条按序开始。
      llm.controllers[0].add(const TextDelta('第一条的回复'));
      llm.controllers[0].add(const Done());
      await tester.pumpAndSettle();
      expect(find.text('第一条的回复'), findsOneWidget);
      expect(llm.callCount, 2, reason: '第二条按序开始处理');
    });

    testWidgets('回到最新浮动钮：可见性与未读角标（>9 显示 9+）', (tester) async {
      await tester.pumpWidget(
        _themed(
          const ScrollToLatestFab(visible: true, unread: 12, onPressed: _noop),
        ),
      );
      expect(find.text('9+'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);

      await tester.pumpWidget(
        _themed(
          const ScrollToLatestFab(visible: false, unread: 3, onPressed: _noop),
        ),
      );
      expect(find.text('3'), findsNothing, reason: '不可见时不显示角标');
      expect(find.byIcon(Icons.arrow_downward), findsNothing);
    });

    test('未读计数：不在底部时新消息累加未读', () {
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(chatControllerProvider.notifier);
      expect(container.read(chatControllerProvider).unread, 0);
      notifier.addUnread();
      notifier.addUnread();
      expect(container.read(chatControllerProvider).unread, 2);
      notifier.markRead();
      expect(container.read(chatControllerProvider).unread, 0);
    });

    testWidgets('键盘弹出：输入区与发送钮不被键盘遮挡（CHAT-AC-21）', (tester) async {
      const keyboardHeight = 300.0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            viewInsets: EdgeInsets.only(bottom: keyboardHeight),
          ),
          child: ProviderScope(
            overrides: [
              llmClientProvider.overrideWithValue(ScriptedLlmClient()),
              keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            ],
            child: const CcHelperApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final screenHeight = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final inputRect = tester.getRect(find.byKey(const Key('chat-input')));
      final sendRect = tester.getRect(find.byKey(const Key('chat-send-button')));
      expect(inputRect.bottom, lessThanOrEqualTo(screenHeight - keyboardHeight));
      expect(sendRect.bottom, lessThanOrEqualTo(screenHeight - keyboardHeight));
      expect(inputRect.height, greaterThan(0));
    });

    testWidgets('草稿保留：切到设置页再回来，输入框内容仍在（CHAT-AC-19）',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '没发出去的草稿');
      await tester.pumpAndSettle();
      // 点「去设置」。
      await tester.tap(find.text('去设置').first);
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      // 返回。
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const Key('chat-input'))).controller!.text,
        '没发出去的草稿',
      );
    });
  });
}
