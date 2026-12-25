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
      messages: <ChatMessage>[
        ChatMessage(role: 'user', content: '记一笔午餐 35，再记一笔打车 6'),
      ],
    );
    final next = await loop.runToolRound(
      messageId: 'm1',
      request: request,
      calls: <ToolCallRequest>[
        const ToolCallRequest(
          callId: 'c1',
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': '2026-11-22',
          },
          rawArgs: '{"amount":35}',
        ),
        const ToolCallRequest(
          callId: 'c2',
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 6.0,
            'category': '交通',
            'date': '2026-11-22',
          },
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
    // ⚠️ 批 9 扩域：37 + notes 5 + habit 7 = 49；批 10 +todo.uncomplete = 50；
    //   批 11 +alarm.set = 51；P1-1 +schedule 5 = 56；P1-4 +sleep 5 + habit.water_log / exercise_log 2 = 63；P1-6 +notes.attachSummary = 64；P1-3 + ledger.budget 2 / ledger.subscription 5 = 71；PA-0D-gap Q4 + ledger.subscription.setActive 1 = **72**；PA-2B + scheduled_task 5 = **77**；
    //   TOOL-AC：工具箱 8 入口合并为 4 个（kit.calc / kit.finance / kit.text / kit.life）→ **73**
    //   （工程设计 §2.6 + 批 11 AD-036；月度预算 + 订阅/固定支出是中性事实功能，
    //   仍排除消费评价与消费建议；设计见 docs/android/requirements/ledger/p1-3-budget-subscription.md——
    //   其 §0「需用户裁决」已按主设计文档第六章 §2.0 裁决选 A 改写纳入，2026-12-10）。
    expect(schemas.length, 73);
    expect(schemas.any((s) => s.id == 'ledger.add'), isTrue);
    // 工具箱 AI 化：4 个合并工具进 LLM 请求面，覆盖农历 / 亲戚称呼等 29 个动作。
    expect(schemas.any((s) => s.id == 'kit.calc'), isTrue);
    expect(schemas.any((s) => s.id == 'kit.finance'), isTrue);
    expect(schemas.any((s) => s.id == 'kit.text'), isTrue);
    expect(schemas.any((s) => s.id == 'kit.life'), isTrue);
    // ⚠️ 批 9 新域：notes.* / habit.* 进 LLM 请求面。
    expect(schemas.any((s) => s.id == 'notes.add'), isTrue);
    // ⚠️ P1-6：notes.attachSummary 也要进 LLM 请求面。
    expect(schemas.any((s) => s.id == 'notes.attachSummary'), isTrue);
    expect(schemas.any((s) => s.id == 'habit.check_in'), isTrue);
    expect(schemas.first.jsonSchema['type'], 'object');
  });

  test('AD-023 精简卡：同轮 lunar + 写工具 → lunar 卡精简为「原句 + 解析日期」', () async {
    final cards = <CardPayload>[];
    const request = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '提醒我明天领外卖')],
    );
    await loop.runToolRound(
      messageId: 'm-lunar-1',
      request: request,
      calls: <ToolCallRequest>[
        const ToolCallRequest(
          callId: 'c1',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-23'},
          rawArgs: '{"action":"lunar","date":"2026-11-23"}',
        ),
        const ToolCallRequest(
          callId: 'c2',
          toolId: 'todo.add',
          args: <String, Object>{'title': '领外卖', 'dueDate': '明天'},
          rawArgs: '{"title":"领外卖","dueDate":"明天"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards.length, 2);
    final lunarCard = cards.first;
    expect(lunarCard.module, CardModule.kit, reason: '保留模块归属');
    expect(lunarCard.statusLabel, isNotEmpty, reason: '保留状态胶囊');
    final labels = lunarCard.fields.map((f) => f.label).toList();
    expect(labels, contains('原句'), reason: 'U2：精简卡含原句');
    expect(labels, contains('解析出的日期'));
    expect(
      lunarCard.fields.firstWhere((f) => f.label == '解析出的日期').value,
      '2026-11-23',
    );
    expect(labels, isNot(contains('农历')), reason: '不再展示全字段（农历）');
    expect(labels, isNot(contains('干支')));
    expect(labels, isNot(contains('生肖')));
  });

  test('AD-023：显式问农历（无写工具伴随）→ 仍出全字段卡（TOOL-AC-20 不变）', () async {
    final cards = <CardPayload>[];
    const request = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '明天农历几号')],
    );
    await loop.runToolRound(
      messageId: 'm-lunar-2',
      request: request,
      calls: <ToolCallRequest>[
        const ToolCallRequest(
          callId: 'c1',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-23'},
          rawArgs: '{"action":"lunar","date":"2026-11-23"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards.length, 1);
    final labels = cards.first.fields.map((f) => f.label).toList();
    expect(labels, contains('农历'), reason: '全字段卡保留');
    expect(labels, contains('公历'));
  });

  test('同一轮重复查询相同日期的农历：用户只收到一张卡，工具回填保留两个 callId', () async {
    final cards = <CardPayload>[];
    const request = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '今天农历几号')],
    );
    final next = await loop.runToolRound(
      messageId: 'm-lunar-repeat-same-round',
      request: request,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'c1',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-22'},
          rawArgs: '{"action":"lunar","date":"2026-11-22"}',
        ),
        ToolCallRequest(
          callId: 'c2',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-22'},
          rawArgs: '{"action":"lunar","date":"2026-11-22"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );

    expect(cards, hasLength(1));
    expect(cards.single.summary, contains('2026-11-22'));
    expect(next, isNotNull);
    expect(
      next!.messages.where((message) => message.role == 'tool'),
      hasLength(2),
      reason: '重复卡片合并不能破坏 OpenAI tool_call_id 配对',
    );
  });

  test('同轮相同 todo.query 只合并展示，仍为每个 callId 回填结果', () async {
    final cards = <CardPayload>[];
    final next = await loop.runToolRound(
      messageId: 'm-todo-query-repeat',
      request: const LlmRequest(
        model: 'm',
        messages: <ChatMessage>[ChatMessage(role: 'user', content: '查待办')],
      ),
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'todo-q1',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
        ToolCallRequest(
          callId: 'todo-q2',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(1));
    final toolReplies = next!.messages
        .where((message) => message.role == 'tool')
        .toList();
    expect(toolReplies, hasLength(2));
    expect(toolReplies.map((message) => message.toolCallId), [
      'todo-q1',
      'todo-q2',
    ]);
    expect(
      toolReplies.map((message) => message.localDisplayDedupeKey).toSet(),
      hasLength(1),
    );
    for (final reply in toolReplies) {
      expect(jsonDecode(reply.content), containsPair('status', 'ok'));
      expect(reply.content, isNot(contains('localDisplayDedupeKey')));
    }
  });

  test('todo.query → 成功写入 → 同参数查询：写入后重新查询并显示新卡', () async {
    final cards = <CardPayload>[];
    final next = await loop.runToolRound(
      messageId: 'm-todo-query-write-boundary',
      request: const LlmRequest(
        model: 'm',
        messages: <ChatMessage>[ChatMessage(role: 'user', content: '查待办并新增')],
      ),
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'before',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
        ToolCallRequest(
          callId: 'add',
          toolId: 'todo.add',
          args: <String, Object>{'title': '提交报表'},
          rawArgs: '{"title":"提交报表"}',
        ),
        ToolCallRequest(
          callId: 'after',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(3));
    expect(cards[0].summary, '没有符合条件的待办');
    expect(cards[1].summary, contains('提交报表'));
    expect(cards[2].summary, contains('找到 1 条待办'));
    expect(cards[2].rows.map((row) => row.title), ['提交报表']);
    final replies = next!.messages
        .where((message) => message.role == 'tool')
        .toList();
    expect(replies.map((message) => message.toolCallId), [
      'before',
      'add',
      'after',
    ]);
    expect(
      jsonDecode(replies.last.content),
      containsPair('summary', '找到 1 条待办'),
    );
  });

  test('待办查询本地展示去重跨模型轮次保留，并在成功待办写入后重置', () async {
    final cards = <CardPayload>[];
    const initial = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '查一下待办')],
    );
    final first = await loop.runToolRound(
      messageId: 'm-todo-query-multiround',
      request: initial,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'q1',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    final second = await loop.runToolRound(
      messageId: 'm-todo-query-multiround',
      request: first!,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'q2',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(1));
    expect(second!.messages.last.localDisplayDedupeKey, isNotNull);
    expect(
      jsonDecode(second.messages.last.content),
      isNot(contains('localDisplayDedupeKey')),
    );

    final afterWrite = await loop.runToolRound(
      messageId: 'm-todo-query-multiround',
      request: second,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'write',
          toolId: 'todo.add',
          args: <String, Object>{'title': '交总结'},
          rawArgs: '{"title":"交总结"}',
        ),
        ToolCallRequest(
          callId: 'q3',
          toolId: 'todo.query',
          args: <String, Object>{'scope': 'open'},
          rawArgs: '{"scope":"open"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(3), reason: '成功待办写操作后相同查询须展示新结果');
    expect(cards.last.rows.map((row) => row.title), ['交总结']);
    expect(
      afterWrite!.messages
          .where((m) => m.role == 'tool')
          .map((m) => m.toolCallId),
      ['q1', 'q2', 'write', 'q3'],
    );
  });

  test('模型续轮再次调用相同农历只出一张卡，新消息或不同日期仍各出自己的卡', () async {
    final cards = <CardPayload>[];
    const request = LlmRequest(
      model: 'm',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '今天农历几号')],
    );
    final first = await loop.runToolRound(
      messageId: 'm-lunar-repeat-continuation',
      request: request,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'c1',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-22'},
          rawArgs: '{"action":"lunar","date":"2026-11-22"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    await loop.runToolRound(
      messageId: 'm-lunar-repeat-continuation',
      request: first!,
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'c2',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-22'},
          rawArgs: '{"action":"lunar","date":"2026-11-22"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(1));

    await loop.runToolRound(
      messageId: 'm-lunar-different-date',
      request: const LlmRequest(
        model: 'm',
        messages: <ChatMessage>[ChatMessage(role: 'user', content: '明天农历几号')],
      ),
      calls: const <ToolCallRequest>[
        ToolCallRequest(
          callId: 'c3',
          toolId: 'kit.life',
          args: <String, Object>{'action': 'lunar', 'date': '2026-11-23'},
          rawArgs: '{"action":"lunar","date":"2026-11-23"}',
        ),
      ],
      ctx: ctx(),
      onResult: (result) => cards.add(result.card),
    );
    expect(cards, hasLength(2));
    expect(cards.last.summary, contains('2026-11-23'));
  });

  test('AD-024 countOnly 回填：notes.query 结果回填只带 status + matchedCount', () {
    final encoded = AgentLoop.encodeToolResult(
      const ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.notes,
          summary: '找到 2 条笔记',
          statusLabel: '成功',
        ),
        data: <String, Object>{'module': 'notes', 'count': 2},
        toolId: 'notes.query',
        outboundPolicy: kOutboundPolicyCountOnly,
      ),
    );
    final decoded = jsonDecode(encoded) as Map<String, Object?>;
    expect(decoded.containsKey('summary'), isFalse, reason: '不带卡片摘要（可能含标题）');
    expect(decoded.containsKey('fields'), isFalse, reason: '不带字段（可能含正文首行）');
    expect(decoded['matchedCount'], 2);
    expect(decoded['status'], 'ok');
  });

  test('AD-024 默认 full 回填不受影响（既有口径）', () {
    final encoded = AgentLoop.encodeToolResult(
      const ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.ledger,
          summary: '已记一笔支出 · ¥35.00',
          statusLabel: '成功',
        ),
        toolId: 'ledger.add',
      ),
    );
    final decoded = jsonDecode(encoded) as Map<String, Object?>;
    expect(decoded['summary'], contains('¥35.00'));
  });
}
