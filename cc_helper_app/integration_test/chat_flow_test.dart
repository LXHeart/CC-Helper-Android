// ============================================================================
// integration_test/chat_flow_test.dart —— 对话闭环端到端（mock LLM）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       （integration_test：mock LlmClient 的端到端）+ §4 批 1（LLM 通道联调）
//
// 【覆盖路径】（批 1 的核心闭环）
//   ① 流式回复（增量文本）→ 完成；
//   ② 失败 → 就地标失败 + 重试 / 放弃；
//   ③ 重试 → 同一条重跑 → 成功。
//
// 【边界声明】
//   · 本测试用 **mock LlmClient**，**不联网**、**不用真实密钥**；
//     真实 MiniMax 国内域名联调（AF-2 保留子项）待拿到测试 key 后由主理人执行，
//     命令见交接回执；
//   · 因此本测试**不能**证明「国内域名 SSE + tool_calls 组合可用」，只证明
//     **客户端侧**的流式 / 失败 / 重试链路正确。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:flutter/widgets.dart' show Key, ListView;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/mocks.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('对话一轮：流式回复 → 完成 → 失败 → 重试', (tester) async {
    final history = InMemoryChatHistorySource();
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[
          const TextDelta('记好了'),
          const TextDelta('：午餐支出 ¥35.00，分类餐饮，记在今天。'),
          const Done(),
        ],
        <LlmEvent>[const Fail(LlmError.network)],
        <LlmEvent>[const TextDelta('这次补上了'), const Done()],
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          chatHistoryProvider.overrideWithValue(history),
          toolServicesProvider.overrideWithValue(buildDefaultToolServices()),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    // ① 第一轮：流式回复 → 完成。
    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('记好了'), findsOneWidget);
    expect(find.textContaining('¥35.00'), findsOneWidget);
    expect(llm.callCount, 1);

    // ② 第二轮：失败 → 就地标失败 + 重试 / 放弃。
    // ⚠️ **批 2 调整**（与 test/chat/chat_widget_test.dart 同款）：LLM 失败后
    //    规则兜底接管并**出结果卡片**（AD-007 直接落库+卡片）→ 消息流变高 →
    //    自动滚到最新 → **失败气泡连同重试钮滚出视口**（ListView 只构建可见项）
    //    → 断言前先滚回顶部。
    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔地铁 6');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();
    final retry = find.byKey(const Key('chat-retry-button'));
    for (var i = 0; i < 8 && retry.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 180));
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-retry-button')), findsOneWidget);
    expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);
    expect(find.textContaining('网络不通'), findsOneWidget);
    expect(llm.callCount, 2);
    expect(find.byType(DegradationBanner), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CcHelperApp)),
      listen: false,
    );
    final usersBeforeRetry = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.role == ChatRole.user)
        .toList();
    expect(usersBeforeRetry, hasLength(2));
    final failedMessage = usersBeforeRetry.last;
    expect(failedMessage.text, '记一笔地铁 6');
    expect(failedMessage.status, ChatStatus.failed);

    // ③ 重试：同一条重跑 → 成功（重试钮在视口内直接点）。
    await tester.tap(find.byKey(const Key('chat-retry-button')));
    await tester.pumpAndSettle();
    // 为找重试钮已滚到顶部 → 新回复在底部，先滚回底部再断言。
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.textContaining('这次补上了'), findsOneWidget);
    expect(llm.callCount, 3, reason: '首次成功、失败和重试各发起一次请求');
    final settledState = container.read(chatControllerProvider);
    final usersAfterRetry = settledState.entries
        .where((entry) => entry.role == ChatRole.user)
        .toList();
    expect(
      usersAfterRetry.map((entry) => entry.id),
      orderedEquals(usersBeforeRetry.map((entry) => entry.id)),
      reason: '重试保留同一组用户消息 ID，不能追加或替换用户消息',
    );
    expect(usersAfterRetry.last.text, failedMessage.text);
    expect(usersAfterRetry.last.createdAt, failedMessage.createdAt);
    expect(usersAfterRetry.last.source, failedMessage.source);
    expect(usersAfterRetry.last.status, ChatStatus.done);
    expect(settledState.processing, isFalse, reason: '重试成功必须释放处理中状态');
    expect(
      llm.requests[2],
      same(llm.requests[1]),
      reason: '失败和重试复用队列按消息身份缓存的同一请求',
    );
    expect(
      llm.received,
      orderedEquals(<String>['记一笔午餐 35', '记一笔地铁 6', '记一笔地铁 6']),
    );
    final savedHistory = await history.loadOlder();
    expect(
      savedHistory.entries
          .where((entry) => entry.role == 'user')
          .map((entry) => entry.id),
      orderedEquals(usersBeforeRetry.map((entry) => entry.id)),
      reason: '历史中的用户消息也只能有原来的两条',
    );
    expect(
      savedHistory.entries.where((entry) => entry.text == '这次补上了'),
      hasLength(1),
    );
    expect(find.byType(DegradationBanner), findsNothing, reason: '重试成功后移除降级横幅');
  });

  testWidgets('规则模式：未配 key 时零请求并给出规则应答', (tester) async {
    final history = InMemoryChatHistorySource();
    final llm = ScriptedLlmClient();
    final services = buildDefaultToolServices();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          chatHistoryProvider.overrideWithValue(history),
          toolServicesProvider.overrideWithValue(services),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('connect-ai-skip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-ai-card')), findsNothing);

    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();
    expect((await services.ledger.list()).single.amountCents, 3500);
    expect(find.textContaining('本地规则模式（能力受限）已识别'), findsOneWidget);
    expect(llm.callCount, 0, reason: 'DoD 98：未配 key 不发任何请求');
    // ⚠️ **批 2 口径**：规则模式=「按规则句式解析并**执行对应工具**」（agent-chat
    //    §2）→ 除应答文案外还有**结果卡片**（AD-007）→ 金额会出现多处。
    //    断言收窄：卡片金额（精确匹配）+ 落库确认文案（覆盖外应答不含）。
    expect(
      find.text('¥35.00'),
      findsOneWidget,
      reason: '结果卡片金额（批2：规则模式执行工具出卡）',
    );
    expect(find.textContaining('已经记上了'), findsOneWidget, reason: '落库确认文案');
  });
}
