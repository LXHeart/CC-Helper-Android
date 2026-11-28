// ============================================================================
// integration_test/tool_flow_test.dart —— 工具层端到端（mock LLM 的 tool_calls）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       （integration_test：mock LlmClient 的端到端）+ §4 批 2
//       （「集成（mock tool_calls 端到端）」）
//       + requirements/agent-tools.md §9（TOOL-AC-01/02/08/11/21）
//
// 【覆盖路径】
//   ① 记一笔 → LLM 发 tool_calls → 执行 → **直接落库** → 结果卡（AD-007 / CHAT-AC-20）；
//   ② 删除 → 确认门（待确认卡）→ 用户确认 → **原地迁移**为结果卡（CHAT-AC-11）；
//   ③ 多候选 → 列候选不猜（TOOL-AC-01）。
//
// 【边界声明】
//   · 本测试用 **mock LlmClient**，**不联网**、**不用真实密钥**；
//   · 存储为**过渡期内存实现**（L1 实例的真实信封实现就绪后由整合实例换绑定）；
//     因此本测试证明的是**客户端侧**的工具执行 / 卡片 / 确认门链路正确，
//     **不**证明真实写盘与真实 LLM 的组合行为。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/mocks.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('记一笔：tool_calls → 落库 → 结果卡（CHAT-AC-20 / TOOL-AC-02）', (
    tester,
  ) async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'ledger.add', <String, Object>{
          'amount': 35.0,
          'category': '餐饮',
          'direction': 'out',
          'date': '2026-11-22',
        }),
        <LlmEvent>[const TextDelta('记好了'), const Done()],
      ],
    );
    final ledger = InMemoryLedgerRepository();
    final services = ToolServices(
      ledger: ledger,
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();

    // ① 已落库（直接落库，AD-007）。
    final records = await ledger.list();
    expect(records.length, 1, reason: '记录类直接落库');
    expect(records.first.amountCents, 3500);
    expect(records.first.categoryName, '餐饮');
    expect(records.first.source, RecordSource.manual, reason: '键盘文本录入记 manual');

    // ② 结果卡：摘要行 + 字段 + 动作（CHAT-AC-10）。
    expect(find.byType(ResultCard), findsOneWidget);
    expect(find.text('已记一笔支出 · ¥35.00'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('成功'), findsOneWidget);
    expect(find.byKey(const Key('card-action-view')), findsOneWidget);
    expect(find.byKey(const Key('card-action-edit')), findsOneWidget);
  });

  testWidgets('删除：确认门 → 确认 → 原地迁移为结果卡（CHAT-AC-11）', (tester) async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'expiry.delete', <String, Object>{'id': 'E1'}),
        <LlmEvent>[const TextDelta('请确认'), const Done()],
        toolCallEvents('c2', 'expiry.delete', <String, Object>{
          'id': 'E1',
          'confirmed': true,
        }),
        <LlmEvent>[const TextDelta('已删除'), const Done()],
      ],
    );
    final expiry = InMemoryExpiryRepository(
      items: <ExpiryRecord>[
        const ExpiryRecord(
          id: 'E1',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
        ),
      ],
    );
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: expiry,
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删掉');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();

    // ① 待确认卡；未同意前物品还在。
    expect(find.text('待确认'), findsOneWidget);
    expect(find.textContaining('不可撤销'), findsOneWidget);
    expect((await expiry.list()).length, 1, reason: '未同意前不删');

    // ② 点「确认执行」→ 原地迁移为结果卡。
    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    await tester.pumpAndSettle();
    expect(find.text('已删除一件物品 · 牛奶'), findsOneWidget);
    expect(find.text('待确认'), findsNothing, reason: '确认卡原地迁移，不另发一条');
    expect((await expiry.list()).length, 0, reason: '确认后才删');
  });

  testWidgets('多候选：列出候选让用户选，不猜（TOOL-AC-01）', (tester) async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'expiry.delete', <String, Object>{
          'keyword': '牛奶',
        }),
        <LlmEvent>[const TextDelta('选一件'), const Done()],
      ],
    );
    final expiry = InMemoryExpiryRepository(
      items: <ExpiryRecord>[
        const ExpiryRecord(
          id: 'E1',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
        ),
        const ExpiryRecord(
          id: 'E2',
          name: '牛奶',
          categoryId: 'c_daily',
          categoryName: '日用',
        ),
        const ExpiryRecord(
          id: 'E3',
          name: '牛奶',
          categoryId: 'c_other',
          categoryName: '其他',
        ),
      ],
    );
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: expiry,
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删了');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('待选择'), findsOneWidget);
    expect(find.byKey(const Key('card-row-0')), findsOneWidget);
    expect(find.byKey(const Key('card-row-1')), findsOneWidget);
    expect(find.byKey(const Key('card-row-2')), findsOneWidget);
    expect((await expiry.list()).length, 3, reason: '未选之前无数据变更');
  });
}
