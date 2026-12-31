// ============================================================================
// agent/serial_send_queue.dart —— C-3 配套的**串行发送队列实装**
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3（SendQueue）
//       + requirements/agent-chat.md §2.1（处理中=排队式，AD-012 ②）
//
// 【排队口径】
//   · 处理中**允许继续输入**：新消息立即入队并显示「排队中」胶囊；
//   · **按序处理**：一条处理完才取下一条；
//   · 失败**就地标记 + 可重试**；重试是**同一条消息**重跑（不产生第二条记录，
//     幂等口径见 agent-tools §2.4 / TOOL-AC-21）；
//   · 放弃：排队中的直接丢弃；处理中的**取消**当前请求并标记为已放弃。
//
// 【与冻结契约的关系】
//   · 队列事件定义见 agent/send_queue.dart；
//   · 本文件是它的实装；回复正文走**附加流** [replies]（不改冻结事件集）。
//
// 【批 2 扩展（工具轮续跑）】
//   LLM 一轮里若发出 `tool_calls`，队列在该轮结束时把**完整工具调用列表**交给
//   [onToolCalls] 回调；回调返回续跑请求（messages 已带上 assistant 的 tool_calls
//   与 tool 结果）→ 队列**继续同一轮**（同一用户消息、同一次处理）；
//   回调返回 null → 本轮结束（工具结果已直接出卡，不再问模型）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import '../ai/llm_client.dart';
import 'outbound_guard.dart' show OutboundViolation;
import 'send_queue.dart';

/// 工具调用轨迹（**参数增量按序拼接**；执行由批 2 的执行器负责）。
///
/// 帧语义（OpenAI 兼容）：`ToolCallStart(callId, toolId)` →
/// `ToolCallName(callId, toolId)*`（**名称后到时**的更新事件，见 D-B8-01）→
/// `ToolCallArgsDelta(callId, argsDelta)*` → `ToolCallEnd(callId)`。
class ToolCallTrace {
  /// 构造工具调用轨迹。
  ToolCallTrace({required this.callId, required this.toolId});

  /// 调用 id。
  final String callId;

  /// 工具 id（需求级稳定 ID）。
  ///
  /// ⚠️ **可变**：网关可能把函数名放在**后续不带 id 的分片**（`ToolCallName` 事件）
  ///    → 按 callId **回填**（D-B8-01）；重复的 `ToolCallStart` 也按「合并」处理，
  ///    **不把已知的名字抹成空**、不丢已累积的参数增量。
  String toolId;

  /// 累积的参数 JSON 增量串。
  String argsDelta = '';

  /// 是否已收到结束帧。
  bool ended = false;

  /// 拷贝一份。
  ToolCallTrace copy() => ToolCallTrace(callId: callId, toolId: toolId)
    ..argsDelta = argsDelta
    ..ended = ended;
}

/// 一条**完整**的工具调用（参数已拼接并解析）。
class ToolCallRequest {
  /// 构造工具调用请求。
  const ToolCallRequest({
    required this.callId,
    required this.toolId,
    required this.args,
    required this.rawArgs,
  });

  /// 调用 id（回填时作为 `tool_call_id`）。
  final String callId;

  /// 工具 id（需求级稳定 ID）。
  final String toolId;

  /// 解析后的参数（解析失败 → 空表，交给执行器做参数校验）。
  final Map<String, Object> args;

  /// 原始参数 JSON 串（回填给模型时保持原样）。
  final String rawArgs;
}

/// 工具轮处理回调（队列 → agent loop）。
///
/// 返回**续跑请求**表示「工具结果已回填，继续问模型一轮」；
/// 返回 null 表示「本轮到此为止（工具结果已直接出卡）」。
typedef ToolRoundHandler = FutureOr<LlmRequest?> Function(
  ChatMessage message,
  LlmRequest request,
  List<ToolCallRequest> calls,
);

/// 队列的回复事件（附加流，处理终态由 QueueEvent 通知）。
sealed class QueueReply {
  /// 构造回复事件。
  const QueueReply();
}

/// 文本增量（流式呈现；验收只认「回复完整到达」，流式为可选增强）。
class QueueTextDelta extends QueueReply {
  /// 构造文本增量。
  const QueueTextDelta({required this.message, required this.text});

  /// 对应的用户消息。
  final ChatMessage message;

  /// 增量文本。
  final String text;
}

/// 回复完整到达。
class QueueTextDone extends QueueReply {
  /// 构造完成事件。
  const QueueTextDone({required this.message, required this.text});

  /// 对应的用户消息。
  final ChatMessage message;

  /// 完整文本。
  final String text;
}

/// 工具调用帧（**结构透传**；执行由批 2 的执行器负责）。
class QueueToolCall extends QueueReply {
  /// 构造工具调用事件。
  const QueueToolCall({required this.message, required this.trace});

  /// 对应的用户消息。
  final ChatMessage message;

  /// 工具调用轨迹。
  final ToolCallTrace trace;
}

/// 一轮的**完整**工具调用列表已就绪（交给 agent loop 执行）。
class QueueToolCallsReady extends QueueReply {
  /// 构造就绪事件。
  const QueueToolCallsReady({required this.message, required this.calls});

  /// 对应的用户消息。
  final ChatMessage message;

  /// 完整工具调用列表。
  final List<ToolCallRequest> calls;
}

/// 串行发送队列（一次只处理一条；处理中允许继续入队）。
class SerialSendQueue implements SendQueue {
  /// 构造串行发送队列。
  ///
  /// [requestBuilder] 由上层提供（负责拼 persona 提示词与**最小化**上下文）。
  /// [onLlmOutcome] 用于把错误分类回报给降级状态机（CHAT-F05）。
  /// [onToolCalls] 用于把一轮的完整工具调用交给执行器（批 2）。
  SerialSendQueue({
    required this.llm,
    required this.requestBuilder,
    this.onLlmOutcome,
    this.onToolCalls,
    this.maxToolRounds = 4,
    this.prepareForSend,
  });

  /// LLM 客户端。
  final LlmClient llm;

  /// 请求构造器（**只注入与当前问题相关的记录**，AD-013 / OQ-13）。
  final FutureOr<LlmRequest> Function(ChatMessage message) requestBuilder;

  /// 错误分类回调（驱动降级状态机）。
  final void Function(LlmError error)? onLlmOutcome;

  /// 工具轮处理回调（批 2：执行工具 → 回填 → 续跑）。
  final ToolRoundHandler? onToolCalls;

  /// 单条消息内最多续跑几轮工具（防跑飞）。
  final int maxToolRounds;

  /// Revalidates revocable context immediately before every network attempt,
  /// including cached retries and tool continuations. Other context stays frozen.
  final Future<LlmRequest> Function(ChatMessage message, LlmRequest request)?
  prepareForSend;

  final StreamController<QueueEvent> _events =
      StreamController<QueueEvent>.broadcast();
  final StreamController<QueueReply> _replies =
      StreamController<QueueReply>.broadcast();
  final List<ChatMessage> _pending = <ChatMessage>[];
  final Set<ChatMessage> _abandoned = <ChatMessage>{};
  final Set<String> _submittedIds = {};
  // 仅未入队的对象为 null。失败后才允许显式重试，不额外持有消息正文和图片。
  final Expando<bool> _retryable = Expando<bool>();

  /// 已组装的请求缓存（**消息同一性 → 请求对象**；批 9 S7 · 重试隔离点）。
  ///
  /// ⚠️ **重试复用同一 `LlmRequest` 对象（不重组装、不二次取数）**（§6.2 重试
  ///   隔离点 / NOTE-AC-13/15）：首请求组装时注入的命中集合与授权范围在缓存里
  ///   **冻结**——用户点重试时不会重新本机检索、不会扩大命中 / 授权范围。
  ///   结算（成功 / 放弃 / 关闭）即清缓存；失败保留（重试要复用）。
  final Map<ChatMessage, LlmRequest> _requestCache =
      <ChatMessage, LlmRequest>{};

  // 每次处理尝试都有独立代次；放弃会使旧代次立即失效，避免异步准备
  // 完成后重新进入网络请求或工具轮。取消信号同时负责唤醒等待中的 Future。
  int _nextGeneration = 0;
  int? _activeGeneration;
  final Map<ChatMessage, Completer<void>> _cancelSignals =
      <ChatMessage, Completer<void>>{};

  StreamSubscription<LlmEvent>? _subscription;
  ChatMessage? _active;
  bool _running = false;
  bool _closed = false;

  @override
  Stream<QueueEvent> get events => _events.stream;

  /// 回复事件流（附加流；承载增量文本与工具调用帧）。
  Stream<QueueReply> get replies => _replies.stream;

  @override
  void enqueue(ChatMessage m) {
    if (_closed || _retryable[m] != null) return;
    final id = m.localMessageId;
    if (id != null && id.isNotEmpty && !_submittedIds.add(id)) return;
    _retryable[m] = false;
    _pending.add(m);
    _events.add(Queued(m));
    _pump();
  }

  /// 重试某条失败的消息（**同一条**重跑，不产生第二条记录，TOOL-AC-21）。
  ///
  /// 【批 2 · 双写消解说明】
  ///   批 1 在此处留有 TODO：担心「规则兜底已解析/执行」与「LLM 重试成功」两条路径
  ///   各自落库 → 同一笔账落两次。
  ///   **批 2 已消解**（见 `agent/execution_ledger.dart` 与 `chat_controller.dart`）：
  ///     ① 两条路径**共用同一个执行器**（`tool_executor.dart`）→ 结构上只有一条落库通道；
  ///     ② 执行器按**消息作用域 + 业务身份键**记账（消息级已执行标记）→
  ///        同一消息重试命中标记 → **不重复执行**，直接复述既有结果卡片（TOOL-AC-21）。
  ///   因此本方法不另做业务记录去重；只阻止同一消息重复排队。
  @override
  void retry(ChatMessage m) {
    if (_closed || _retryable[m] != true) return;
    _retryable[m] = false;
    // 重试插到队首：失败消息**下一条就处理**，不排在其它排队消息之后。
    _pending.insert(0, m);
    _events.add(Queued(m));
    _pump();
  }

  @override
  void abandon(ChatMessage m) {
    if (_closed) return;
    _retryable[m] = false;
    final pendingIndex = _pending.indexOf(m);
    if (pendingIndex >= 0) {
      _pending.removeAt(pendingIndex);
      _requestCache.remove(m);
      _abandoned.add(m);
      _events.add(Abandoned(m));
      return;
    }
    if (_active == m) {
      // 处理中放弃 = **取消**当前请求（取消不是失败 → 不发 Failed）。
      // 先使代次失效并完成取消信号，再取消流订阅；这样 requestBuilder / 工具
      // 回调在任意 await 返回后都能观察到取消，不会再发起下一步副作用。
      _activeGeneration = null;
      _cancelSignals[m]?.complete();
      _cancelSignals.remove(m);
      _active = null;
      _running = false;
      _requestCache.remove(m);
      unawaited(_subscription?.cancel());
      _subscription = null;
      _abandoned.add(m);
      _events.add(Abandoned(m));
      _pump();
      return;
    }
    // 失败后放弃：不在队列也不在处理中 → 标记为已放弃（UI 就地显示「已放弃」）。
    // 失败保留的是重试上下文；放弃后不再持有其中的附件图片与授权快照。
    _requestCache.remove(m);
    if (!_abandoned.contains(m)) {
      _abandoned.add(m);
      _events.add(Abandoned(m));
    }
  }

  /// 关闭队列（释放订阅；页面销毁时调用）。
  Future<void> dispose() async {
    _closed = true;
    _active = null;
    _activeGeneration = null;
    _running = false;
    _pending.clear();
    _requestCache.clear();
    _abandoned.clear();
    _submittedIds.clear();
    for (final signal in _cancelSignals.values) {
      if (!signal.isCompleted) signal.complete();
    }
    _cancelSignals.clear();
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    await _events.close();
    await _replies.close();
  }

  /// 取下一条处理。
  void _pump() {
    if (_running || _pending.isEmpty || _closed) return;
    _running = true;
    final message = _pending.removeAt(0);
    _active = message;
    _activeGeneration = ++_nextGeneration;
    _cancelSignals[message] = Completer<void>();
    _events.add(Started(message));
    unawaited(_process(message, _activeGeneration!));
  }

  /// 处理一条消息（可能包含多轮工具续跑）。
  /// 世代判定只由 [_isCurrent] 与取消信号提供，无独立的「等待准备」旁路。
  bool _isCurrent(ChatMessage message, int generation) =>
      !_closed &&
      identical(_active, message) &&
      _activeGeneration == generation;

  Future<void> _process(ChatMessage message, int generation) async {
    // ⚠️ **批 9 S7 · 重试隔离点**：同一条消息**复用缓存的同一请求对象**
    //   （不重新调用 requestBuilder → 不二次取数 / 不重新检索 / 不重新弹
    //   首次说明）。首请求组装失败（含出站守卫拦截）不进缓存 → 重试会重新
    //   组装（守卫按当下事实重新判定）。
    try {
      var request = _requestCache[message];
      if (request == null) {
        final prepared = Future<LlmRequest>.value(requestBuilder(message));
        final signal = _cancelSignals[message];
        if (signal == null) return;
        final result = await Future.any<LlmRequest?>([
          prepared,
          signal.future.then<LlmRequest?>((_) => null),
        ]);
        if (!_isCurrent(message, generation) || result == null) return;
        request = result;
        _requestCache[message] = request;
      }
      if (!_isCurrent(message, generation)) return;
      await _runMessage(message, request, generation);
    } on OutboundViolation {
      // 出站守卫拦截（失败默认不放行）→ 诚实结算，请求没有发出。
      if (_isCurrent(message, generation)) {
        _settleFailure(message, const OutboundBlocked());
      }
    } on Object {
      // 请求准备、客户端建流或工具续轮均可能抛错；只结算仍有效的尝试。
      // 放弃/关闭后的迟到异常不得影响后一条或同一消息的新重试。
      if (_isCurrent(message, generation)) {
        _settleFailure(message, const Unknown());
      }
    }
  }

  /// 用已组装的请求跑完一条消息（多轮工具续跑）。
  Future<void> _runMessage(
    ChatMessage message,
    LlmRequest request,
    int generation,
  ) async {
    final buffer = StringBuffer();
    // 重试从上次失败的续轮继续，保留已完成的工具结果和轮数。
    var round = request.messages
        .skip(request.messages.lastIndexWhere((m) => m.role == 'user') + 1)
        .where((m) => m.toolCalls.isNotEmpty)
        .length;
    while (true) {
      if (!_isCurrent(message, generation)) return;
      final prepare = prepareForSend;
      if (prepare != null) {
        try {
          final signal = _cancelSignals[message];
          if (signal == null) return;
          final prepared = await Future.any<LlmRequest?>([
            prepare(message, request),
            signal.future.then<LlmRequest?>((_) => null),
          ]);
          if (!_isCurrent(message, generation) || prepared == null) return;
          request = prepared;
        } on OutboundViolation {
          rethrow;
        } on Object {
          if (_isCurrent(message, generation)) {
            _settleFailure(message, const Unknown());
          }
          return;
        }
      }
      final outcome = await _runTurn(message, request, buffer, generation);
      if (!_isCurrent(message, generation)) return;
      final error = outcome.error;
      if (error != null) {
        _settleFailure(message, error);
        return;
      }
      final calls = outcome.calls;
      if (calls.isNotEmpty && round >= maxToolRounds) {
        _finish(
          message,
          ToolLimitReached(
            message,
            round,
            List.unmodifiable(calls.map((call) => call.toolId)),
          ),
        );
        return;
      }
      if (calls.isEmpty || onToolCalls == null) {
        _finish(message, Succeeded(message), text: buffer.toString());
        return;
      }
      round += 1;
      if (!_isCurrent(message, generation)) return;
      final next = await onToolCalls!(message, request, calls);
      if (!_isCurrent(message, generation)) return;
      if (next == null) {
        // 工具结果已由 `onResult` 直接出卡（设计意图：不再问模型）→ 本轮结束。
        // 仍需 `_finish` 释放队列锁（`_active`/`_running`/`_pump`）；
        // 空 `buffer` 的「不覆盖已有气泡」由消费者侧处理（见 chat_controller
        // `QueueTextDone` 的空串分支）。
        _finish(message, Succeeded(message), text: buffer.toString());
        return;
      }
      _requestCache[message] = request = next;
    }
  }

  /// 跑一轮 LLM 请求（收集文本与工具调用）。
  Future<({LlmError? error, List<ToolCallRequest> calls})> _runTurn(
    ChatMessage message,
    LlmRequest request,
    StringBuffer buffer,
    int generation,
  ) async {
    if (!_isCurrent(message, generation)) {
      return (error: null, calls: const <ToolCallRequest>[]);
    }
    final traces = <String, ToolCallTrace>{};
    final completer =
        Completer<({LlmError? error, List<ToolCallRequest> calls})>();
    var settled = false;

    void complete({LlmError? error, List<ToolCallRequest>? calls}) {
      if (settled) return;
      settled = true;
      completer.complete((
        error: error,
        calls: calls ?? const <ToolCallRequest>[],
      ));
    }

    StreamSubscription<LlmEvent>? subscription;
    try {
      subscription = llm
          .chat(request)
          .listen(
            (event) {
              // 本轮已结束 → 忽略后续事件（避免文本重复进缓冲）。
              if (settled || !_isCurrent(message, generation)) return;
              switch (event) {
                case TextDelta(:final text):
                  buffer.write(text);
                  _replies.add(QueueTextDelta(message: message, text: text));
                case ToolCallStart(:final callId, :final toolId):
                  final existing = traces[callId];
                  if (existing == null) {
                    traces[callId] = ToolCallTrace(
                      callId: callId,
                      toolId: toolId,
                    );
                  } else {
                    // **重复的 start**（网关在后续分片里重复下发 id）→ **合并**：
                    // 既不丢已累积的参数增量，也不把已知的工具名抹成空（D-B8-01）。
                    if (toolId.isNotEmpty && existing.toolId != toolId) {
                      existing.toolId = toolId;
                    }
                  }
                  _replies.add(
                    QueueToolCall(
                      message: message,
                      trace: traces[callId]!.copy(),
                    ),
                  );
                case ToolCallName(:final callId, :final toolId):
                  // **名称后到**（网关把 name 放在后续不带 id 的分片）→ 按 callId 回填。
                  // ⚠️ 批 8 复核 P3③：解析器保证 Start 先于 Name（knownCallId
                  //   非空才发），这里的 putIfAbsent 只是防御性兜底（名字先于
                  //   start 到达时不建空轨迹会丢 callId），措辞按实际行为对齐。
                  final trace = traces.putIfAbsent(
                    callId,
                    () => ToolCallTrace(callId: callId, toolId: ''),
                  );
                  if (toolId.isNotEmpty) {
                    trace.toolId = toolId;
                  }
                  _replies.add(
                    QueueToolCall(message: message, trace: trace.copy()),
                  );
                case ToolCallArgsDelta(:final callId, :final argsDelta):
                  final trace = traces.putIfAbsent(
                    callId,
                    () => ToolCallTrace(callId: callId, toolId: ''),
                  );
                  trace.argsDelta += argsDelta;
                  _replies.add(
                    QueueToolCall(message: message, trace: trace.copy()),
                  );
                case ToolCallEnd(:final callId):
                  final trace = traces.putIfAbsent(
                    callId,
                    () => ToolCallTrace(callId: callId, toolId: ''),
                  );
                  trace.ended = true;
                  _replies.add(
                    QueueToolCall(message: message, trace: trace.copy()),
                  );
                case Done():
                  final calls = _buildCalls(traces);
                  if (calls.isNotEmpty) {
                    _replies.add(
                      QueueToolCallsReady(message: message, calls: calls),
                    );
                  }
                  complete(calls: calls);
                case Fail(:final error):
                  complete(error: error);
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              complete(error: const Unknown());
            },
            onDone: () {
              // 流结束但既没有 [Done] 也没有失败 → **中断**（映射到失败态）。
              complete(error: const Network());
            },
            cancelOnError: false,
          );
    } on Object {
      complete(error: const Unknown());
    }

    _subscription = subscription;
    final cancelSignal = _cancelSignals[message];
    final outcome = cancelSignal == null
        ? await completer.future
        : await Future.any<({LlmError? error, List<ToolCallRequest> calls})>([
            completer.future,
            cancelSignal.future.then(
              (_) => (error: null, calls: const <ToolCallRequest>[]),
            ),
          ]);
    // ⚠️ **不 await 取消**：取消 future 的完成时机依赖宿主事件循环
    // （fake async 下要等下一次时钟推进），await 它会把本轮的结算拖后。
    // 本轮已结束 → 监听器用 [settled] 挡住后续事件，取消 fire-and-forget。
    settled = true;
    unawaited(subscription?.cancel());
    if (identical(_subscription, subscription)) {
      _subscription = null;
    }
    return outcome;
  }

  /// 工具调用轨迹 → 完整调用列表（参数 JSON 解析失败 → 空表）。
  ///
  /// ⚠️ **批 8 复核 P3① 加固**：跳过 `toolId` 为空的轨迹。残留路径（网关在
  ///   id 之前先下发 arguments → `dio_llm_client` 以 `knownCallId ?? ''` 建
  ///   出 key `''`、名 `''` 的轨迹）不再产出「空名调用」——旧行为会让执行器
  ///   出一张「「」不在当前可用的工具清单里」的空名失败卡（D-B8-01 同款症状）。
  ///   名字始终未到的调用**本来就无法执行**，丢弃比失败卡更诚实（不产生
  ///   误导性的第二张卡）。
  List<ToolCallRequest> _buildCalls(Map<String, ToolCallTrace> traces) {
    final calls = <ToolCallRequest>[];
    for (final trace in traces.values) {
      if (trace.toolId.isEmpty) continue;
      final raw = trace.argsDelta.trim();
      final args = <String, Object>{};
      if (raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            decoded.forEach((key, value) {
              if (value != null) args[key.toString()] = value as Object;
            });
          }
        } on Object {
          // 参数不是合法 JSON → 交执行器的参数校验处理（不静默忽略）。
        }
      }
      calls.add(
        ToolCallRequest(
          callId: trace.callId,
          toolId: trace.toolId,
          args: args,
          rawArgs: raw.isEmpty ? '{}' : raw,
        ),
      );
    }
    return calls;
  }

  /// 完成或到达上限均清理请求，不自动重试已处理的调用。
  void _finish(ChatMessage message, QueueEvent event, {String? text}) {
    if (_closed || _active != message) return;
    _active = null;
    _activeGeneration = null;
    _running = false;
    _subscription = null;
    _cancelSignals.remove(message);
    _requestCache.remove(message);
    if (text != null) _replies.add(QueueTextDone(message: message, text: text));
    _events.add(event);
    _pump();
  }

  /// 处理失败（就地标记 + 可重试）。
  ///
  /// ⚠️ 失败**保留**请求缓存（批 9 S7 重试隔离点：重试复用同一请求对象，
  ///   不重组装、不二次取数、不扩大命中 / 授权范围）。
  void _settleFailure(ChatMessage message, LlmError error) {
    if (_closed || _active != message) return;
    _active = null;
    _activeGeneration = null;
    _running = false;
    _subscription = null;
    _cancelSignals.remove(message);
    _retryable[message] = true;
    onLlmOutcome?.call(error);
    _events.add(Failed(message, error));
    _pump();
  }
}
