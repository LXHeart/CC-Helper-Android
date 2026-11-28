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

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:flutter/widgets.dart' show Key, ListView;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/mocks.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('对话一轮：流式回复 → 完成 → 失败 → 重试', (tester) async {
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
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-retry-button')), findsOneWidget);
    expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);
    expect(find.textContaining('网络不通'), findsOneWidget);
    expect(llm.callCount, 2);

    // ③ 重试：同一条重跑 → 成功（重试钮在视口内直接点）。
    await tester.tap(find.byKey(const Key('chat-retry-button')));
    await tester.pumpAndSettle();
    // 为找重试钮已滚到顶部 → 新回复在底部，先滚回底部再断言。
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.textContaining('这次补上了'), findsOneWidget);
    expect(llm.callCount, 3, reason: '重试是同一条消息重跑，不产生第二条记录');
    // 恢复后降级横幅自动消失。
    // ⚠️ **不能**用全局 `find.textContaining('连接不上服务')`：按 CHAT-AC-06/26 的口径，
    //    失败消息会**同时**走「规则兜底接管」，接管回复里也含「连接不上服务」这句
    //    → 全局搜会误伤（主理人 2026-11-22 实跑发现的测试侧缺陷）。
    //    断言意图=**横幅**不再显示降级文案 → 收窄到横幅子树，并校验横幅已收起。
    expect(
      find.descendant(
        of: find.byType(DegradationBanner),
        matching: find.textContaining('连接不上服务'),
      ),
      findsNothing,
      reason: '恢复后降级横幅不再显示断网文案',
    );
    expect(
      tester.getSize(find.byType(DegradationBanner)).height,
      0,
      reason: '横幅消失=不占位（恢复自动消失）',
    );
  });

  testWidgets('规则模式：未配 key 时零请求并给出规则应答', (tester) async {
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
    expect(find.textContaining('本地规则模式（能力受限）'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();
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
