// ============================================================================
// test/agent/agent_loop_test.dart —— agent loop（tool_calls → 执行 → 卡片 → 回填）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §5（CHAT-F06）+ §2.3（回复呈现）
//       + requirements/agent-tools.md §2.2（执行时序）
//       + docs/android/architecture/development-plan.md §3 C-3 / C-6
//
// 【覆盖】
//   · 一轮**多个**工具 → 逐个执行、逐个出卡；
//   · 工具结果**回填**给模型：assistant 带 tool_calls + 每条 tool 消息带 tool_call_id；
//   · 追问（缺字段）也走同一条回填通路（模型据此向用户追问）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/agent_loop.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/serial_send_queue.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository ledger;
  late ToolServices services;
  late AgentLoop loop;

  setUp(() {
    ledger = InMemoryLedgerRepository();
    services = ToolServices(
      ledger: ledger,
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    loop = AgentLoop(
      executor: ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      ),
      registry: buildDefaultToolRegistry(),
    );
  });

  ToolContext ctx() => ToolContext(
        services: services,
        today: '2026-11-22',
        now: DateTime(2026, 11, 22, 9),
      );

  test('一轮两个工具 → 逐个执行、逐个出卡、并回填给模型', () async {
    final cards = <CardPayload>[];
    const request = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '记一笔午餐 35，再记一笔打车 6')],
    );
    final next = await loop.runToolRound(
      messageId: 'm1',
      request: request,
      calls: <ToolCallRequest>[
        const ToolCallRequest(
          callId: 'c1',
          toolId: 'ledger.add',
          args: <String, Object>{'amount': 35.0, 'category': '餐饮', 'date': '2026-11-22'},
          rawArgs: '{"amount":35}',
        ),
        const ToolCallRequest(
          callId: 'c2',
          toolId: 'ledger.add',
          args: <String, Object>{'amount': 6.0, 'category': '交通', 'date': '2026-11-22'},
          rawArgs: '{"amount":6}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );

    expect(cards.length, 2, reason: '一轮多工具 → 每条都出卡');
    expect(cards[0].summary, contains('¥35.00'));
    expect(cards[1].summary, contains('¥6.00'));
    expect((await ledger.list()).length, 2);

    // 回填：assistant 带 tool_calls + 两条 tool 消息。
    expect(next, isNotNull);
    final messages = next!.messages;
    final assistant = messages[messages.length - 3];
    expect(assistant.role, 'assistant');
    expect(assistant.toolCalls.length, 2);
    expect(assistant.toolCalls.first.id, 'c1');
    final tool1 = messages[messages.length - 2];
    final tool2 = messages[messages.length - 1];
    expect(tool1.role, 'tool');
    expect(tool1.toolCallId, 'c1');
    expect(tool1.name, 'ledger.add');
    expect(tool2.toolCallId, 'c2');
    final decoded = jsonDecode(tool1.content) as Map<String, Object?>;
    expect(decoded['status'], 'ok');
    expect(decoded['summary'], contains('¥35.00'));
  });

  test('缺字段 → 回填里带追问信息（模型据此追问用户）', () async {
    final cards = <CardPayload>[];
    final next = await loop.runToolRound(
      messageId: 'm2',
      request: const LlmRequest(model: 'm', messages: <ChatMessage>[]),
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'c1',
          toolId: 'ledger.add',
          args: <String, Object>{'category': '打车'},
          rawArgs: '{}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards.length, 1);
    expect(cards.first.status, ToolStatus.needsInput);
    final messages = next!.messages;
    final tool = messages[messages.length - 1];
    final decoded = jsonDecode(tool.content) as Map<String, Object?>;
    final followUp = decoded['followUp'] as Map<String, Object?>;
    expect(followUp['kind'], 'missingField');
    expect(followUp['field'], 'amount');
    expect((await ledger.list()).length, 0, reason: '未补答不落库');
  });

  test('工具 schema 投影到 LLM 请求（注册表是单一注册源）', () {
    final schemas = AgentLoop.toolSchemas(buildDefaultToolRegistry());
    expect(schemas.length, 37);
    expect(schemas.any((s) => s.id == 'ledger.add'), isTrue);
    // ⚠️ 批 8 补齐：`kit.lunar` / `kit.kinship` 也要进 LLM 请求面。
    expect(schemas.any((s) => s.id == 'kit.lunar'), isTrue);
    expect(schemas.any((s) => s.id == 'kit.kinship'), isTrue);
    expect(schemas.first.jsonSchema['type'], 'object');
  });
}
