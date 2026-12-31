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
import 'latest_ledger_query.dart';
import 'json_utils.dart';
import 'outbound_guard.dart';
import 'serial_send_queue.dart';
import 'tool_executor.dart';
import 'tool_registry.dart';

/// 含农历动作的合并工具 id 与动作名（AD-023 精简卡的同轮判定锚点）。
const String kLunarToolId = 'kit.life';

/// `kit.life` 中农历能力使用的 action。
const String kLunarToolAction = 'lunar';

/// agent loop（工具轮的执行与回填）。
class AgentLoop {
  /// 构造 agent loop。
  const AgentLoop({
    required this.executor,
    required this.registry,
    this.maxRounds = 4,
    this.outboundGuard,
  });

  /// 工具执行引擎（唯一落库入口）。
  final ToolExecutor executor;

  /// 工具注册表。
  final ToolRegistry registry;

  /// 单条消息内最多几轮工具（防跑飞）。
  final int maxRounds;

  /// 出站守卫（批 9 S7 · **续跑组装出口的最终防线**；null = 不挂，仅供既有
  /// 单测兼容）。工具续跑请求在返回前经守卫验证：违规抛 [OutboundViolation]
  /// → 调用方**默认不放行**（终止续跑，不再出网）。
  final OutboundGuard? outboundGuard;

  /// 执行一轮工具调用并构造续跑请求。
  ///
  /// [notesAuthorized] = 当前轮是否为「明确按笔记回答」的授权轮（意图门结论；
  /// 守卫据此断言派生历史 / notesContext 只在授权轮保留，NOTE-AC-15）。
  ///
  /// 返回 null = 本轮到此为止（工具结果已直接出卡，不再问模型）。
  Future<LlmRequest?> runToolRound({
    required String messageId,
    required LlmRequest request,
    required List<ToolCallRequest> calls,
    required ToolContext ctx,
    required void Function(ToolResult result) onResult,
    bool notesAuthorized = false,
    LatestLedgerQuery? latestLedgerQuery,
    Future<void> Function()? beforeEachTool,
  }) async {
    // 单一、无额外条件的「最近一笔」有确定性答案。模型有时会按不同月份
    // 反复试查；在执行前收敛为一次查询，出最终卡后结束本轮。只处理纯查账
    // 调用集合，混合工具任务仍逐项执行，不能吞掉写入、确认或其他查询。
    if (latestLedgerQuery != null &&
        calls.isNotEmpty &&
        calls.every((call) => call.toolId == 'ledger.query')) {
      await beforeEachTool?.call();
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.query',
          args: latestLedgerQuery.args,
          ctx: ctx.copyWith(messageId: messageId),
          scope: ExecutionScope.message(messageId),
        ),
      );
      onResult(result);
      return null;
    }

    // ⚠️ AD-023 / U2（kit 精简卡 · 同轮判定）：**同一轮** calls 集合里既有
    //   `kit.life(action=lunar)`（为解析日期）又有**写类工具**（正在办的正事）→ lunar 卡
    //   精简为「原句 + 解析出的日期」（不再展示农历 / 干支 / 生肖 / 节气 /
    //   星座字段）；用户显式问农历的轮次没有写工具伴随 → 仍出全字段卡
    //   （TOOL-AC-20 不变）。
    // 【实现风险登记（AD-023 跨轮降级）】若模型把写工具和 lunar 拆在**不同
    //   轮**调用（同一条消息的第 1 轮写、第 2 轮 lunar），本判定按「消息级
    //   终态化降级」处理：跨轮不做伴随判定，lunar 出全字段卡。这是对「模型
    //   不按一轮打包」场景的保守降级——U2 只规定「调用后怎么呈现」，拆轮时
    //   的残余全卡不算违规，但与「精简」预期有差距；若设备走查发现高频拆轮，
    //   需要把判定升到消息级（在 SerialSendQueue / chat_controller 层记录
    //   本消息已见的写工具集合）再收口。
    final simplifyLunar = _shouldSimplifyLunar(calls);
    // Keep the protocol reply for every callId, but show the same successful
    // lunar result only once in this user turn (including model continuations).
    // Derive this from the current request rather than a global date cache so
    // another user message, a different date, and write results stay independent.
    final userIndex = request.messages.lastIndexWhere(
      (message) => message.role == 'user',
    );
    // Rebuild per-user-turn todo query display dedupe state from protocol history.
    // Each tool result carries its normalized invocation and complete visible card
    // fingerprint; successful writes form a hard boundary and clear prior queries.
    final shownTodoQueries = <String>{};
    final priorCalls = <String, ChatToolCall>{
      for (final message in request.messages.skip(userIndex + 1))
        if (message.role == 'assistant')
          for (final call in message.toolCalls) call.id: call,
    };
    final shownLunarResults = <String>{
      for (final message in request.messages.skip(userIndex + 1))
        if (message.role == 'tool' &&
            _isPersistedLunarCall(priorCalls[message.toolCallId]))
          if (_lunarResultKey(message.content) case final String key) key,
    };
    for (final message in request.messages.skip(userIndex + 1)) {
      if (message.role != 'tool') continue;
      final call = priorCalls[message.toolCallId];
      if (call != null &&
          _isSuccessfulWriteResult(call.name, message.content)) {
        shownTodoQueries.clear();
      } else if (message.name == 'todo.query') {
        final key = message.localDisplayDedupeKey;
        if (key != null) shownTodoQueries.add(key);
      }
    }
    final results = <({ToolCallRequest call, ToolResult result})>[];
    for (final call in calls) {
      await beforeEachTool?.call();
      var result = await executor.execute(
        ToolInvocation(
          toolId: call.toolId,
          args: call.args,
          ctx: ctx.copyWith(messageId: messageId),
          scope: ExecutionScope.message(messageId),
        ),
      );
      if (simplifyLunar && _isLunarRequest(call)) {
        result = _simplifiedLunarResult(result, _lastUserSentence(request));
      }
      final lunarKey = _isLunarRequest(call)
          ? _lunarResultKey(encodeToolResult(result))
          : null;
      if (_isSuccessfulWriteResult(call.toolId, encodeToolResult(result))) {
        shownTodoQueries.clear();
      }
      if (lunarKey == null || shownLunarResults.add(lunarKey)) {
        final todoQueryKey =
            call.toolId == 'todo.query' && result.status == ToolStatus.ok
            ? _todoQueryDisplayKey(call, result)
            : null;
        if (todoQueryKey == null || shownTodoQueries.add(todoQueryKey)) {
          onResult(result);
        }
      }
      results.add((call: call, result: result));
    }

    final messages = <ChatMessage>[
      ...request.messages,
      ChatMessage(
        role: 'assistant',
        content: '',
        toolCalls: <ChatToolCall>[
          for (final call in calls)
            ChatToolCall(
              id: call.callId,
              name: call.toolId,
              arguments: call.rawArgs,
            ),
        ],
      ),
      for (final item in results)
        ChatMessage(
          role: 'tool',
          content: encodeToolResult(item.result),
          toolCallId: item.call.callId,
          name: item.call.toolId,
          localDisplayDedupeKey:
              item.call.toolId == 'todo.query' &&
                  item.result.status == ToolStatus.ok
              ? _todoQueryDisplayKey(item.call, item.result)
              : null,
        ),
    ];
    final next = LlmRequest(
      model: request.model,
      capability: request.capability,
      pinnedPool: request.pinnedPool,
      operationId: request.operationId,
      beforeDispatch: request.beforeDispatch,
      messages: messages,
      tools: request.tools,
      stream: request.stream,
      personalMemorySnapshot: request.personalMemorySnapshot,
      purpose: request.purpose,
    );
    // ⚠️ **批 9 S7 · 续跑组装出口的最终防线**（工程设计 §6.2）：工具回填 /
    //   派生历史保留经守卫复验；违规抛 OutboundViolation → 调用方默认不放行
    //   （终止续跑、不再出网）。守卫按请求同一性缓存判定（重试复用）。
    final guard = outboundGuard;
    if (guard != null) {
      guard.verify(next, notesAuthorized: notesAuthorized);
    }
    return next;
  }

  String _todoQueryDisplayKey(ToolCallRequest call, ToolResult result) =>
      canonicalJson(<String, Object?>{
        'toolId': call.toolId,
        'args': canonicalJson(call.args),
        'card': _todoCardFingerprint(result.card),
      });

  String _todoCardFingerprint(CardPayload card) => canonicalJson(
    <String, Object?>{
      'kind': card.kind.name,
      'module': card.module.name,
      'summary': card.summary,
      'statusLabel': card.statusLabel,
      'status': card.status.name,
      'fields': <Object?>[
        for (final field in card.fields)
          <String, Object?>{
            'label': field.label,
            'value': field.value,
            'numeric': field.numeric,
          },
      ],
      'rows': <Object?>[
        for (final row in card.rows)
          <String, Object?>{
            'title': row.title,
            'tag': row.tag,
            'value': row.value,
            'desc': row.desc,
            'payload': row.payload,
          },
      ],
      'actions': <Object?>[
        for (final action in card.actions)
          <String, Object?>{
            'id': action.id,
            'label': action.label,
            'destructive': action.destructive,
            'requiresConfirm': action.requiresConfirm,
            'payload': action.payload,
          },
      ],
      'disclosures': <Object?>[
        for (final disclosure in card.disclosures)
          <String, Object?>{'text': disclosure.text, 'tone': disclosure.tone},
      ],
      'failureReason': card.failureReason,
      'edited': card.edited,
      'pageHint': card.pageHint,
      'confirm': card.confirm == null
          ? null
          : <String, Object?>{
              'confirmationId': card.confirm!.confirmationId,
              'question': card.confirm!.question,
              'scope': card.confirm!.scope,
              'irreversible': card.confirm!.irreversible,
              'destructive': card.confirm!.destructive,
            },
      'recordId': card.recordId,
      'trend': <Object?>[
        for (final point in card.trend)
          <String, Object?>{'month': point.month, 'amountFen': point.amountFen},
      ],
    },
  );

  bool _isSuccessfulWriteResult(String toolId, String encoded) {
    final spec = registry.byId(toolId);
    if (!toolId.startsWith('todo.') || spec == null || !spec.isWrite) {
      return false;
    }
    try {
      final payload = jsonDecode(encoded);
      return payload is Map<String, dynamic> && payload['status'] == 'ok';
    } on FormatException {
      return false;
    }
  }

  String? _lunarResultKey(String encoded) {
    try {
      final payload = jsonDecode(encoded);
      if (payload is! Map<String, dynamic> || payload['status'] != 'ok') {
        return null;
      }
      // Replay disclosures do not change the underlying result. Include all
      // facts and visible fields so different dates/results are never merged.
      return canonicalJson(<String, Object?>{
        'summary': payload['summary'],
        'fields': payload['fields'],
        'data': payload['data'],
      });
    } on FormatException {
      return null;
    }
  }

  /// 同轮 calls 里既有 lunar 又有写类工具 → 本轮 lunar 卡精简（AD-023）。
  bool _shouldSimplifyLunar(List<ToolCallRequest> calls) {
    var hasLunar = false;
    var hasWrite = false;
    for (final call in calls) {
      if (_isLunarRequest(call)) {
        hasLunar = true;
        continue;
      }
      final spec = registry.byId(call.toolId);
      if (spec != null && spec.isWrite) hasWrite = true;
    }
    return hasLunar && hasWrite;
  }

  bool _isLunarRequest(ToolCallRequest call) {
    return call.toolId == kLunarToolId &&
        (asString(call.args['action']) ?? '').trim().toLowerCase() ==
            kLunarToolAction;
  }

  bool _isPersistedLunarCall(ChatToolCall? call) {
    if (call == null || call.name != kLunarToolId) return false;
    try {
      final value = jsonDecode(call.arguments);
      return value is Map &&
          (asString(value['action']) ?? '').trim().toLowerCase() ==
              kLunarToolAction;
    } on FormatException {
      return false;
    }
  }

  /// lunar 结果 → 精简卡（原句 + 解析出的日期；保留模块归属与状态胶囊）。
  ///
  /// ⚠️ 只在 lunar **成功**时精简（失败 / 追问卡保持原样——那两张卡本身没有
  ///   农历字段可精简）；解析日期从结果字段的「公历」取（工具返回事实）。
  ToolResult _simplifiedLunarResult(ToolResult result, String sentence) {
    if (result.status != ToolStatus.ok) return result;
    var iso = '';
    for (final item in result.card.fields) {
      if (item.label == '公历') iso = item.value;
    }
    if (iso.isEmpty) return result;
    final display = sentence.isEmpty ? '（本轮日期解析）' : sentence;
    return ToolResult(
      status: result.status,
      card: CardPayload(
        kind: CardKind.kit,
        module: CardModule.kit,
        summary: '已按这句解析日期 · $iso',
        statusLabel: result.card.statusLabel,
        status: result.card.status,
        fields: <CardField>[
          CardField(label: '原句', value: display),
          CardField(label: '解析出的日期', value: iso),
        ],
        // 精简卡保留模块归属 + 状态胶囊（CHAT-F06 五要素最小集，建议口径）；
        // 不再带复制动作与全字段（U2：只剩两行有效信息）。
      ),
      data: result.data,
      followUp: result.followUp,
      toolId: result.toolId,
      outboundPolicy: result.outboundPolicy,
    );
  }

  /// 本轮请求里**最近一条用户消息**（「原句」= 用户整句原话，U2 字面口径）。
  String _lastUserSentence(LlmRequest request) {
    for (final message in request.messages.reversed) {
      if (message.role == 'user') {
        final text = message.content.trim();
        return text.length > 80 ? '${text.substring(0, 80)}…' : text;
      }
    }
    return '';
  }

  /// 工具结果 → 回填给模型的结构化 JSON。
  ///
  /// 口径：**数值以卡片为权威**（CHAT-AC-14）→ JSON 里带卡片摘要与字段；
  /// 追问 / 候选 / 待确认也如实带上 → 模型据此向用户追问或确认。
  ///
  /// ⚠️ **出站最小集（批 9 S2 · U8 / AD-024）**：`outboundPolicy ==
  ///   countOnly` 的工具（notes.query 本机检索）回填**只带**
  ///   `{status, matchedCount}` —— 不带卡片摘要 / 字段 / rows（其中可能含
  ///   已存笔记标题与正文首行）。这是 `ToolSpec.outboundPolicy` 的**结构性**
  ///   消费点，不是文本扫描；S7 已在请求组装出口（`_buildRequest` /
  ///   `runToolRound`）挂 OutboundGuard 对本白名单做复验。
  static String encodeToolResult(ToolResult result) {
    if (result.outboundPolicy == kOutboundPolicyCountOnly) {
      final data = result.data;
      var count = 0;
      if (data != null && data['count'] is num) {
        count = (data['count']! as num).toInt();
      }
      return jsonEncode(<String, Object?>{
        'status': result.status.name,
        'matchedCount': count,
        'note': '本机检索只在本地展示结果；这里只回命中数量，不含笔记内容。',
      });
    }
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
        ToolSchema(
          id: spec.id,
          description: spec.description,
          jsonSchema: spec.jsonSchema,
        ),
    ];
  }
}

/// 工具结果 → 卡片（供规则兜底路径复用同一套出卡逻辑）。
CardPayload cardOf(ToolResult result) => result.card;
