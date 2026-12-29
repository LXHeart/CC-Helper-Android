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

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_registry.dart'
    show ToolContext, ToolStatus;
import 'package:cc_helper_app/agent/tools/ledger_tools.dart' show LedgerAddTool;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show expiryRepositoryProvider;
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
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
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
    // ⚠️ **AD-039①**：打字对话轮产生的业务数据落库 `source=chat`
    //   （旧断言「键盘文本录入记 manual」是 AD-039① 之前的口径，已过时）。
    expect(records.first.source, RecordSource.chat, reason: '打字对话轮落库记 chat');

    // ② 结果卡：摘要行 + 字段 + 动作（CHAT-AC-10）。
    expect(find.byType(ResultCard), findsOneWidget);
    expect(find.text('已记一笔支出 · ¥35.00'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('成功'), findsOneWidget);
    expect(find.byKey(const Key('card-action-view')), findsOneWidget);
    expect(find.byKey(const Key('card-action-edit')), findsOneWidget);
    expect(llm.callCount, 2, reason: '工具请求和结果回填续轮各一次');
    final continuation = llm.requests[1].messages;
    final toolCall = continuation
        .singleWhere((message) => message.toolCalls.isNotEmpty)
        .toolCalls
        .single;
    expect(toolCall.id, 'c1');
    expect(toolCall.name, 'ledger.add');
    expect(jsonDecode(toolCall.arguments), <String, Object>{
      'amount': 35.0,
      'category': '餐饮',
      'direction': 'out',
      'date': '2026-11-22',
    });
    final toolReply = continuation.singleWhere(
      (message) => message.role == 'tool',
    );
    expect(toolReply.toolCallId, 'c1');
    expect(toolReply.name, 'ledger.add');
    expect(
      jsonDecode(toolReply.content),
      containsPair('status', 'ok'),
      reason: '结果卡之外还须把真实执行结果回填给续轮',
    );
  });

  testWidgets('删除：确认门 → 确认 → 原地迁移为结果卡（CHAT-AC-11）', (tester) async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'expiry.delete', <String, Object>{'id': 'E1'}),
        <LlmEvent>[const TextDelta('请确认'), const Done()],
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
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
          expiryRepositoryProvider.overrideWithValue(expiry),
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
    expect(llm.callCount, 2);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CcHelperApp)),
      listen: false,
    );
    final confirmationEntry = container
        .read(chatControllerProvider)
        .entries
        .singleWhere(
          (entry) => entry.card?.status == ToolStatus.confirmPending,
        );

    // ② 点「确认执行」→ 原地迁移为结果卡。
    await tester.ensureVisible(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    await tester.pumpAndSettle();
    expect(find.text('已删除一件物品 · 牛奶'), findsOneWidget);
    expect(find.text('待确认'), findsNothing, reason: '确认卡原地迁移，不另发一条');
    expect((await expiry.list()).length, 0, reason: '确认后才删');
    final resultEntry = container
        .read(chatControllerProvider)
        .entries
        .singleWhere((entry) => entry.card?.summary == '已删除一件物品 · 牛奶');
    expect(resultEntry.id, confirmationEntry.id, reason: '确认卡保留同一条目 ID');
    expect(resultEntry.card?.status, ToolStatus.ok);
    expect(llm.callCount, 2, reason: '确认按钮直接执行已登记操作，不再请求 LLM');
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
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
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
    expect(llm.callCount, 2);
  });

  for (final streamedText in <String>['', '这一笔已经处理。']) {
    final description = streamedText.isEmpty ? '只出占位且不入历史' : '保留工具轮正文';
    testWidgets('工具执行后续轮空文本：$description', (tester) async {
      final history = InMemoryChatHistorySource();
      final services = buildDefaultToolServices();
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            if (streamedText.isNotEmpty) TextDelta(streamedText),
            ...toolCallEvents('empty-final', 'ledger.add', <String, Object>{
              'amount': 35.0,
              'category': '餐饮',
              'direction': 'out',
              'date': '2026-11-22',
            }),
          ],
          <LlmEvent>[const Done()],
          <LlmEvent>[const Done()],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(
              FakeKeyStore('sk-integration-test'),
            ),
            toolServicesProvider.overrideWithValue(services),
            chatHistoryProvider.overrideWithValue(history),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CcHelperApp)),
        listen: false,
      );

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final state = container.read(chatControllerProvider);
      final user = state.entries.singleWhere(
        (entry) => entry.role == ChatRole.user,
      );
      final bubble = state.entries.singleWhere(
        (entry) => entry.role == ChatRole.agent && entry.card == null,
      );
      final card = state.entries.singleWhere(
        (entry) => entry.card?.summary == '已记一笔支出 · ¥35.00',
      );
      final expectedText = streamedText.isEmpty
          ? kToolOnlyTurnPlaceholder
          : streamedText;
      expect(user.status, ChatStatus.done);
      expect(bubble.status, ChatStatus.done);
      expect(bubble.text, expectedText);
      expect(state.processing, isFalse);
      expect(
        state.entries.indexOf(bubble),
        lessThan(state.entries.indexOf(card)),
      );
      expect(card.card?.status, ToolStatus.ok);
      expect(find.text(expectedText), findsOneWidget);
      expect(find.byType(ResultCard), findsOneWidget);
      expect(find.text('已记一笔支出 · ¥35.00'), findsOneWidget);
      final records = await services.ledger.list();
      expect(records, hasLength(1));
      expect(records.single.amountCents, 3500);
      expect(llm.callCount, 2, reason: '确实经过工具调用及空文本续轮');
      final toolReply = llm.requests[1].messages.singleWhere(
        (message) => message.role == 'tool',
      );
      expect(toolReply.toolCallId, 'empty-final');
      expect(toolReply.name, 'ledger.add');
      expect(jsonDecode(toolReply.content), containsPair('status', 'ok'));

      final saved = await history.loadOlder();
      expect(
        saved.entries.where((entry) => entry.id == user.id),
        hasLength(1),
        reason: '先证明历史写入口已接通，避免负向断言空过',
      );
      expect(
        saved.entries
            .where((entry) => entry.id == bubble.id)
            .map((entry) => entry.text),
        orderedEquals(<String>[if (streamedText.isNotEmpty) streamedText]),
        reason: '真实正文恰存一次；工具占位对应的气泡不写历史条目',
      );
      final savedCard = saved.entries.singleWhere((e) => e.card != null);
      expect(savedCard.id, card.id);
      expect(savedCard.card!.summary, '已记一笔支出 · ¥35.00');
      expect(
        saved.entries.where(
          (entry) =>
              (entry.card == null && entry.text.isEmpty) ||
              entry.text == kToolOnlyTurnPlaceholder,
        ),
        isEmpty,
      );

      // 下一条没有工具的空回复不能继承上一轮的执行标记。
      await tester.enterText(find.byKey(const Key('chat-input')), '谢谢');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      final nextState = container.read(chatControllerProvider);
      final nextUser = nextState.entries.lastWhere(
        (entry) => entry.role == ChatRole.user,
      );
      final nextBubble = nextState.entries.lastWhere(
        (entry) => entry.role == ChatRole.agent && entry.card == null,
      );
      expect(nextUser.text, '谢谢');
      expect(nextUser.status, ChatStatus.done);
      expect(nextBubble.id, isNot(bubble.id));
      expect(nextBubble.text, isEmpty, reason: '无工具执行时不能谎报已执行操作');
      expect(nextBubble.status, ChatStatus.done);
      expect(nextState.processing, isFalse);
      expect(llm.callCount, 3);
      expect(await services.ledger.list(), hasLength(1));
      final nextHistory = await history.loadOlder();
      expect(
        nextHistory.entries.where((entry) => entry.id == nextUser.id),
        hasLength(1),
      );
      expect(
        nextHistory.entries.where((entry) => entry.id == nextBubble.id),
        isEmpty,
      );
      final nextHistoryCard = nextHistory.entries.singleWhere(
        (e) => e.card != null,
      );
      expect(nextHistoryCard.id, card.id);
      expect(nextHistoryCard.card!.summary, '已记一笔支出 · ¥35.00');
      expect(
        nextHistory.entries.where(
          (entry) =>
              (entry.card == null && entry.text.isEmpty) ||
              entry.text == kToolOnlyTurnPlaceholder,
        ),
        isEmpty,
      );
    });
  }

  // ==========================================================================
  // AD-039① 三入口来源对照回归（AC-04）
  // --------------------------------------------------------------------------
  // 【钉住的口径】打字对话轮 → `chat`；语音发起轮 → `voice`；
  //   非对话入口（表单 / 数据中心等，工具层 `ctx.source = manual`）→ `manual`。
  //   `source` 不在任何工具 schema 里（模型无法自填），只能由接线注入
  //   `ToolContext.source` → 本用例从三条**真实接线口**各走一遍：
  //     ① 对话输入框打字 + 发送钮（chat_page 的 `onSend` 分支）；
  //     ② 语音稿发送（`ChatController.send(source: voice)`，即语音回填后发送）；
  //     ③ 数据中心 / 表单类非对话入口的等效调用（`ToolContext.source = manual`）。
  // 【为什么 ① 与本文件首条用例重复断言】首条用例只钉住 chat 一态；本用例
  //   把三态放在**同一个测试**里对照，避免任何一态被单独改回 manual 而漏检。
  // ==========================================================================
  testWidgets('来源三入口对照：chat / voice / manual（AD-039①）', (tester) async {
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        // 第 1 轮：打字对话轮（chat）。
        toolCallEvents('src-chat', 'ledger.add', <String, Object>{
          'amount': 35.0,
          'category': '餐饮',
          'direction': 'out',
          'date': today,
        }),
        <LlmEvent>[const TextDelta('记好了'), const Done()],
        // 第 2 轮：语音发起轮（voice）。
        toolCallEvents('src-voice', 'ledger.add', <String, Object>{
          'amount': 12.5,
          'category': '餐饮',
          'direction': 'out',
          'date': today,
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
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
          keyStoreProvider.overrideWithValue(
            FakeKeyStore('sk-integration-test'),
          ),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    // ① 打字对话轮：走输入框 + 发送钮（chat_page 的 onSend 分支）。
    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send-button')));
    await tester.pumpAndSettle();

    final chatRecord = (await ledger.list()).singleWhere(
      (record) => record.amountCents == 3500,
    );
    expect(chatRecord.source, RecordSource.chat, reason: '打字对话轮 → chat');

    // ② 语音发起轮：语音稿回填后发送 = `send(source: voice)`（AD-011）。
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CcHelperApp)),
      listen: false,
    );
    container
        .read(chatControllerProvider.notifier)
        .send('记一笔午饭 12.5', source: RecordSource.voice);
    await tester.pumpAndSettle();

    final voiceRecord = (await ledger.list()).singleWhere(
      (record) => record.amountCents == 1250,
    );
    expect(voiceRecord.source, RecordSource.voice, reason: '语音发起轮 → voice');

    // ③ 非对话入口（表单 / 数据中心）：工具层 `ctx.source = manual`。
    //    ⚠️ `source` 不在 ledger.add 的 schema 里 → 这里只经 ToolContext 注入，
    //    与生产非对话入口同一注入点（模型无法自填）。
    final manualResult = await const LedgerAddTool().execute(
      <String, Object>{'amount': 8.99, 'category': '餐饮', 'direction': 'out'},
      ToolContext(
        services: services,
        source: RecordSource.manual,
        today: today,
      ),
    );
    expect(manualResult.status, ToolStatus.ok, reason: '非对话入口同样直接落库');
    final manualRecord = (await ledger.list()).singleWhere(
      (record) => record.amountCents == 899,
    );
    expect(
      manualRecord.source,
      RecordSource.manual,
      reason: '表单 / 数据中心录入 → manual',
    );

    // ④ 三入口口径互不相等（任一态被改回 manual 都会在此或上面失败）。
    expect(
      <RecordSource>{
        chatRecord.source,
        voiceRecord.source,
        manualRecord.source,
      },
      <RecordSource>{
        RecordSource.chat,
        RecordSource.voice,
        RecordSource.manual,
      },
    );
  });
}
