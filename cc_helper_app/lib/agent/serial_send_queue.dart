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
//   · 冻结契约在 `agent/send_queue.dart`（`SendQueue` / `QueueEvent` 五类）——**不改**；
//   · 本文件是它的实装；回复正文走**附加流** [replies]（不改冻结事件集）。
// ============================================================================

import 'dart:async';

import '../ai/llm_client.dart';
import 'send_queue.dart';

/// 工具调用轨迹（**只透传结构，不执行**——工具执行属批 2）。
///
/// 帧语义（OpenAI 兼容）：`ToolCallStart(callId, toolId)` →
/// `ToolCallArgsDelta(callId, argsDelta)*` → `ToolCallEnd(callId)`。
/// 本类把三段**合并**成一条轨迹（参数增量按序拼接），供批 2 的执行器消费。
class ToolCallTrace {
  /// 构造工具调用轨迹。
  ToolCallTrace({required this.callId, required this.toolId});

  /// 调用 id。
  final String callId;

  /// 工具 id（需求级稳定 ID）。
  final String toolId;

  /// 累积的参数 JSON 增量串。
  String argsDelta = '';

  /// 是否已收到结束帧。
  bool ended = false;

  /// 拷贝一份。
  ToolCallTrace copy() => ToolCallTrace(callId: callId, toolId: toolId)
    ..argsDelta = argsDelta
    ..ended = ended;
}

/// 队列的回复事件（**附加流**，不改动 C-3 冻结的事件集）。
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

/// 工具调用帧（**只透传结构，不执行**——工具执行属批 2）。
class QueueToolCall extends QueueReply {
  /// 构造工具调用事件。
  const QueueToolCall({required this.message, required this.trace});

  /// 对应的用户消息。
  final ChatMessage message;

  /// 工具调用轨迹。
  final ToolCallTrace trace;
}

/// 串行发送队列（一次只处理一条；处理中允许继续入队）。
class SerialSendQueue implements SendQueue {
  /// 构造串行发送队列。
  ///
  /// [requestBuilder] 由上层提供（负责拼 persona 提示词与**最小化**上下文）。
  /// [onLlmOutcome] 用于把错误分类回报给降级状态机（CHAT-F05）。
  SerialSendQueue({
    required this.llm,
    required this.requestBuilder,
    this.onLlmOutcome,
  });

  /// LLM 客户端。
  final LlmClient llm;

  /// 请求构造器（**只注入与当前问题相关的记录**，AD-013 / OQ-13）。
  final FutureOr<LlmRequest> Function(ChatMessage message) requestBuilder;

  /// 错误分类回调（驱动降级状态机）。
  final void Function(LlmError error)? onLlmOutcome;

  final StreamController<QueueEvent> _events = StreamController<QueueEvent>.broadcast();
  final StreamController<QueueReply> _replies = StreamController<QueueReply>.broadcast();
  final List<ChatMessage> _pending = <ChatMessage>[];
  final Map<String, ToolCallTrace> _traces = <String, ToolCallTrace>{};
  final Set<ChatMessage> _abandoned = <ChatMessage>{};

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
    if (_closed) return;
    _pending.add(m);
    _events.add(Queued(m));
    _pump();
  }

  /// 重试某条失败的消息（**同一条**重跑，不产生第二条记录，TOOL-AC-21）。
  ///
  /// ⚠️ TODO(批 2)：重试前该消息**可能已被规则兜底路径解析过**——批 2 落库时若
  ///    「规则接管」与「LLM 重试成功」两条路径各自落库，会造成**同一条输入双写**
  ///    （同一笔账落两次）。批 2 必须统一落库入口 + 幂等去重（见
  ///    `chat_controller.dart` 的 TODO）。批 1 只解析不落库，故暂无副作用。
  @override
  void retry(ChatMessage m) {
    if (_closed) return;
    // 重试插到队首：失败消息**下一条就处理**，不排在其它排队消息之后。
    _pending.insert(0, m);
    _events.add(Queued(m));
    _pump();
  }

  @override
  void abandon(ChatMessage m) {
    if (_closed) return;
    final pendingIndex = _pending.indexOf(m);
    if (pendingIndex >= 0) {
      _pending.removeAt(pendingIndex);
      _abandoned.add(m);
      _events.add(Abandoned(m));
      return;
    }
    if (_active == m) {
      // 处理中放弃 = **取消**当前请求（取消不是失败 → 不发 Failed）。
      _active = null;
      _running = false;
      unawaited(_subscription?.cancel());
      _subscription = null;
      _abandoned.add(m);
      _events.add(Abandoned(m));
      _pump();
      return;
    }
    // 失败后放弃：不在队列也不在处理中 → 标记为已放弃（UI 就地显示「已放弃」）。
    if (!_abandoned.contains(m)) {
      _abandoned.add(m);
      _events.add(Abandoned(m));
    }
  }

  /// 关闭队列（释放订阅；页面销毁时调用）。
  Future<void> dispose() async {
    _closed = true;
    await _subscription?.cancel();
    _subscription = null;
    await _events.close();
    await _replies.close();
  }

  /// 取下一条处理。
  void _pump() {
    if (_running || _pending.isEmpty || _closed) return;
    _running = true;
    final message = _pending.removeAt(0);
    _active = message;
    _events.add(Started(message));
    unawaited(_process(message));
  }

  /// 处理一条消息。
  Future<void> _process(ChatMessage message) async {
    final buffer = StringBuffer();
    var settled = false;
    LlmRequest request;
    try {
      request = await requestBuilder(message);
    } on Object {
      _settleFailure(message, const Unknown());
      return;
    }

    try {
      _subscription = llm.chat(request).listen(
            (event) {
              switch (event) {
                case TextDelta(:final text):
                  buffer.write(text);
                  _replies.add(QueueTextDelta(message: message, text: text));
                case ToolCallStart(:final callId, :final toolId):
                  _traces[callId] = ToolCallTrace(callId: callId, toolId: toolId);
                  _replies.add(
                    QueueToolCall(message: message, trace: _traces[callId]!.copy()),
                  );
                case ToolCallArgsDelta(:final callId, :final argsDelta):
                  final trace = _traces.putIfAbsent(
                    callId,
                    () => ToolCallTrace(callId: callId, toolId: ''),
                  );
                  trace.argsDelta += argsDelta;
                  _replies.add(QueueToolCall(message: message, trace: trace.copy()));
                case ToolCallEnd(:final callId):
                  final trace = _traces.putIfAbsent(
                    callId,
                    () => ToolCallTrace(callId: callId, toolId: ''),
                  );
                  trace.ended = true;
                  _replies.add(QueueToolCall(message: message, trace: trace.copy()));
                case Done():
                  if (settled) return;
                  settled = true;
                  _settleSuccess(message, buffer.toString());
                case Fail(:final error):
                  if (settled) return;
                  settled = true;
                  _settleFailure(message, error);
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (settled) return;
              settled = true;
              _settleFailure(message, const Unknown());
            },
            onDone: () {
              // 流结束但既没有 [Done] 也没有失败 → **中断**（映射到失败态）。
              if (settled) return;
              settled = true;
              _settleFailure(message, const Network());
            },
            cancelOnError: false,
          );
    } on Object {
      _settleFailure(message, const Unknown());
    }
  }

  /// 处理成功。
  void _settleSuccess(ChatMessage message, String text) {
    if (_active != message) return;
    _active = null;
    _running = false;
    _subscription = null;
    _replies.add(QueueTextDone(message: message, text: text));
    _events.add(Succeeded(message));
    _pump();
  }

  /// 处理失败（就地标记 + 可重试）。
  void _settleFailure(ChatMessage message, LlmError error) {
    if (_active != message) return;
    _active = null;
    _running = false;
    _subscription = null;
    onLlmOutcome?.call(error);
    _events.add(Failed(message, error));
    _pump();
  }
}
