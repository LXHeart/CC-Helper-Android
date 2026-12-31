// ============================================================================
// test/chat/tool_flow_widget_test.dart —— 工具层端到端（**host 端可跑**镜像）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       + §4 批 2（「集成（mock tool_calls 端到端）」）
//
// 【为什么有这份镜像】
//   `integration_test/tool_flow_test.dart` 是**设备端**集成测试（批 2 新增），
//   需要 AVD / 真机才能跑（**本批按指令不启 AVD** → 设备实跑由整合/主理人执行）。
//   本文件是**同一批场景**的 host 端镜像（同一 App、同一 mock、同一断言口径），
//   → 逻辑正确性在本地**真实执行**并留证，不把「未跑」说成「通过」。
//
// 【场景（与集成测试一一对应）】
//   ① 记一笔 → tool_calls → 落库 → 结果卡（CHAT-AC-20 / TOOL-AC-02）；
//   ② 删除 → 确认门 → 确认 → 原地迁移（CHAT-AC-11）；
//   ③ 多候选 → 列候选不猜（TOOL-AC-01）。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show expiryRepositoryProvider;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

void main() {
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
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    // ① 已落库（直接落库，AD-007）。
    final records = await ledger.list();
    expect(records.length, 1, reason: '记录类直接落库');
    expect(records.first.amountCents, 3500);
    expect(records.first.categoryName, '餐饮');
    // ⚠️ AD-039①：键盘对话轮录入记 `chat`（不再记 manual）。
    expect(records.first.source, RecordSource.chat, reason: '键盘文本录入记 chat');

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
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(services),
          expiryRepositoryProvider.overrideWithValue(expiry),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删掉');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.send);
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
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect((await expiry.list()).single.id, 'E1');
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
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(services),
          expiryRepositoryProvider.overrideWithValue(expiry),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删了');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(find.text('待选择'), findsOneWidget);
    expect(find.byKey(const Key('card-row-0')), findsOneWidget);
    expect(find.byKey(const Key('card-row-1')), findsOneWidget);
    expect(find.byKey(const Key('card-row-2')), findsOneWidget);
    expect((await expiry.list()).length, 3, reason: '未选之前无数据变更');
    expect(find.byType(ResultCard), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ResultCard), matching: find.text('待选择')),
      findsOneWidget,
    );
    expect(CardKind.candidates, CardKind.candidates);

    // ── 批 10 · B05-1 / C03-1 钉住：候选「确定」按**发起工具**重放 ——
    //    旧实现不分来源一律派发 `$module.delete`（改哪一条的候选也会被带进
    //    删除门）；现行口径是 `originToolId + {…originArgs, id: 选中项}`。
    //    ⚠️ 本用例的发起工具**正是 `expiry.delete`**（脚本 tool_calls 传的就是
    //      它），所以重放后落进的仍是同一个删除确认门——语义正确：
    //        · 未点确定前：3 件都在、无确认卡（TOOL-AC-01「不猜」）；
    //        · 点确定后：只出**一扇**确认门、仍未删除（确认门不是删除）。
    //    （旧形态「无来源工具」的兜底纪律另由 test/chat/card_action_routing_test
    //      的桩工具用例钉住 —— 生产工具侧已全部补 originToolId，旧形态不可达。）
    // ⚠️ 候选卡 3 行 + 动作行在默认 800×600 视口下会落到折叠线外 →
    //   直接 tap 命中不了（hit-test 失败）→ 先 ensureVisible 再点。
    final row0 = find.byKey(const Key('card-row-0'));
    await tester.ensureVisible(row0);
    await tester.pumpAndSettle();
    await tester.tap(row0);
    await tester.pumpAndSettle();
    final confirmButton = find.byKey(
      const Key('card-action-candidates_confirm'),
    );
    await tester.ensureVisible(confirmButton);
    await tester.pumpAndSettle();
    await tester.tap(confirmButton);
    await tester.pumpAndSettle();

    // ① 按原工具（expiry.delete）重放 → 落进既有确认门（不直接删）。
    expect(
      (await expiry.list()).length,
      3,
      reason: '重放删除类 → 走确认门，确认前绝不删（OV-6）',
    );
    expect(
      find.textContaining('待确认'),
      findsOneWidget,
      reason: '确定 → 重放 expiry.delete → 出删除确认门',
    );
    expect(
      find.textContaining('不可撤销'),
      findsOneWidget,
      reason: '确认门附不可逆提示（§2.5）',
    );
    // ② 不再是「一律 delete 一条静默执行」：确认门只出现一张、且只针对
    //    选中的那一件（E1）；另外两件不被牵连。
    expect(
      find.textContaining('要删除「牛奶」这件物品吗？'),
      findsOneWidget,
      reason: '确认门问句只一条（不重复派发、也不串到其它候选）',
    );
    final confirmCards = tester
        .widgetList<ResultCard>(find.byType(ResultCard))
        .where((card) => card.card.kind == CardKind.confirm)
        .toList();
    expect(confirmCards, hasLength(1), reason: '确认卡只有一张');
    // ③ 旧形态兜底引导不该出现（本路径来源工具已知）。
    expect(
      find.textContaining('没有带上来源操作'),
      findsNothing,
      reason: '来源工具已知 → 走重放，不走旧形态兜底引导',
    );
  });
}
