// ============================================================================
// agent/agent_loop.dart —— agent loop（LLM tool_calls → 执行 → 卡片 → 回填续轮）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §5（CHAT-F06 工具调用透明度）+ §2.3（回复呈现）
//       + requirements/agent-tools.md §2.2（执行时序：直接落库 + 结果卡片）
//       + docs/android/architecture/development-plan.md §3 C-3 / C-6
//
// 【一轮的形状（MiniMax / OpenAI 兼容 tool_calls 协议）】
//   ① 用户消息 → LLM 一轮；
//   ② LLM 发出 `tool_calls`（可一轮多个）→ 队列把完整调用列表交给本循环；
//   ③ 本循环逐个**执行**（经 `tool_executor.dart` = 唯一落库入口）→ 产出**结果卡片**
//      （进对话流；记录类直接落库 + 卡片，AD-007）；
//   ④ 把工具结果**回填**给 LLM：assistant 消息带原始 `tool_calls`，
//      每条工具结果一条 `role: 'tool'` 消息（带 `tool_call_id`）；
//   ⑤ LLM 续轮 → 要么继续调工具（再走 ②），要么给出文本答复 → 本轮结束。
//
// 【边界】
//   · 工具结果**同时**给两处：进对话流的**卡片**（用户看）+ 回填给模型的
//     **结构化 JSON**（模型看）—— 数值以卡片为权威，模型只复述（CHAT-AC-14）；
//   · 追问（缺字段 / 多候选）也走同一条回填通路：模型据此向用户追问；
//   · 轮数上限 [maxRounds]：防跑飞（超限 → 本轮结束，卡片已在流里）。
// ============================================================================

import 'dart:convert';

import '../ai/llm_client.dart';
import 'execution_ledger.dart';
import 'serial_send_queue.dart';
import 'tool_executor.dart';
import 'tool_registry.dart';

/// agent loop（工具轮的执行与回填）。
class AgentLoop {
  /// 构造 agent loop。
  const AgentLoop({
    required this.executor,
    required this.registry,
    this.maxRounds = 4,
  });

  /// 工具执行引擎（唯一落库入口）。
  final ToolExecutor executor;

  /// 工具注册表。
  final ToolRegistry registry;

  /// 单条消息内最多几轮工具（防跑飞）。
  final int maxRounds;

  /// 执行一轮工具调用并构造续跑请求。
  ///
  /// 返回 null = 本轮到此为止（工具结果已直接出卡，不再问模型）。
  Future<LlmRequest?> runToolRound({
    required String messageId,
    required LlmRequest request,
    required List<ToolCallRequest> calls,
    required ToolContext ctx,
    required void Function(ToolResult result) onResult,
  }) async {
    final results = <({ToolCallRequest call, ToolResult result})>[];
    for (final call in calls) {
      final result = await executor.execute(
        ToolInvocation(
          toolId: call.toolId,
          args: call.args,
          ctx: ctx.copyWith(messageId: messageId),
          scope: ExecutionScope.message(messageId),
        ),
      );
      onResult(result);
      results.add((call: call, result: result));
    }

    final messages = <ChatMessage>[
      ...request.messages,
      ChatMessage(
        role: 'assistant',
        content: '',
        toolCalls: <ChatToolCall>[
          for (final call in calls)
            ChatToolCall(id: call.callId, name: call.toolId, arguments: call.rawArgs),
        ],
      ),
      for (final item in results)
        ChatMessage(
          role: 'tool',
          content: encodeToolResult(item.result),
          toolCallId: item.call.callId,
          name: item.call.toolId,
        ),
    ];
    return LlmRequest(
      model: request.model,
      messages: messages,
      tools: request.tools,
      stream: request.stream,
    );
  }

  /// 工具结果 → 回填给模型的结构化 JSON。
  ///
  /// 口径：**数值以卡片为权威**（CHAT-AC-14）→ JSON 里带卡片摘要与字段；
  /// 追问 / 候选 / 待确认也如实带上 → 模型据此向用户追问或确认。
  static String encodeToolResult(ToolResult result) {
    final card = result.card;
    final payload = <String, Object?>{
      'status': result.status.name,
      'summary': card.summary,
      'fields': <String, String>{
        for (final item in card.fields) item.label: item.value,
      },
      if (card.failureReason != null) 'reason': card.failureReason,
      if (card.disclosures.isNotEmpty)
        'notes': <String>[for (final item in card.disclosures) item.text],
      if (result.data != null) 'data': result.data,
    };
    final followUp = result.followUp;
    if (followUp is MissingFieldFollowUp) {
      payload['followUp'] = <String, Object?>{
        'kind': 'missingField',
        'field': followUp.field,
        'question': followUp.question,
        if (followUp.fallbackHint != null) 'fallback': followUp.fallbackHint,
      };
    } else if (followUp is CandidatesFollowUp) {
      payload['followUp'] = <String, Object?>{
        'kind': 'candidates',
        'question': followUp.question,
        'candidates': <Map<String, Object?>>[
          for (final row in followUp.candidates)
            <String, Object?>{
              'title': row.title,
              if (row.tag != null) 'tag': row.tag,
              if (row.value != null) 'value': row.value,
              'payload': row.payload,
            },
        ],
      };
    } else if (followUp is ConfirmFollowUp) {
      payload['followUp'] = <String, Object?>{
        'kind': 'confirm',
        'confirmationId': followUp.confirmationId,
        'question': followUp.question,
        'scope': followUp.scope,
        'irreversible': followUp.irreversible,
      };
    }
    return jsonEncode(payload);
  }

  /// 注册表 → LLM 工具 schema 列表（C-6 的注册表是**单一注册源**）。
  static List<ToolSchema> toolSchemas(ToolRegistry registry) {
    return <ToolSchema>[
      for (final spec in registry.tools)
        ToolSchema(id: spec.id, description: spec.description, jsonSchema: spec.jsonSchema),
    ];
  }
}

/// 工具结果 → 卡片（供规则兜底路径复用同一套出卡逻辑）。
CardPayload cardOf(ToolResult result) => result.card;
