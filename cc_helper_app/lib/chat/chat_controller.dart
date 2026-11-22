// ============================================================================
// chat/chat_controller.dart —— 对话页控制器（Riverpod）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.1~§2.4（消息流 / 输入与发送 / 回复呈现 /
//       会话历史）+ §4（降级）+ docs/design/design-spec.md §2.6~§2.8
//
// 【分层纪律】（development-plan.md §1.1）
//   · 本控制器是**组合层**：把 `ai/`（LLM 客户端）、`agent/`（发送队列 / 历史口）、
//     `core_logic/rule/`（规则兜底）编排起来；
//   · 控件层（`chat/widgets/`）只读本控制器暴露的状态，**不碰网络与存储**。
//
// 【关键口径】
//   · 处理中**允许继续发送** → 排队胶囊 + 按序处理（AD-012 ②）；
//   · 失败**就地标记 + 重试 / 放弃**，输入不丢（CHAT-AC-06）；
//   · 未配 key → **不发任何请求**，直接走本地规则模式（DoD 98）；
//   · LLM 失败 → 规则兜底**接管可覆盖的指令**（CHAT-F05）；
//   · 草稿存在控制器里 → 切到设置页再回来仍在（CHAT-AC-19）。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/connectivity.dart';
import '../ai/dio_llm_client.dart';
import '../ai/key_store.dart';
import '../ai/llm_client.dart';
import '../ai/prompts.dart';
import '../agent/chat_history.dart';
import '../agent/send_queue.dart';
import '../agent/serial_send_queue.dart';
import '../core_logic/rule/chat_rule_engine.dart';
import 'chat_state.dart';
import 'composer_rules.dart';

/// 密钥来源（批 3 覆盖为读信封文件的真实实现）。
final keyStoreProvider = Provider<KeyStore>((ref) => const UnconfiguredKeyStore());

/// LLM 客户端（批 1 默认 = dio 实装；测试用 mock 覆盖）。
final llmClientProvider = Provider<LlmClient>((ref) {
  final keyStore = ref.read(keyStoreProvider);
  return DioLlmClient(keyProvider: () => keyStore.currentKey);
});

/// 本地规则引擎（批 1 子集；批 2 换成全量规则引擎）。
final ruleEngineProvider = Provider<ChatRuleEngine>((ref) => const ChatRuleEngine());

/// 会话历史来源（批 1 = 内存实现；批 2 换成读信封的实现）。
final chatHistoryProvider = Provider<ChatHistorySource>((ref) => InMemoryChatHistorySource());

/// 降级状态机（Riverpod 包装；转移逻辑在 `ai/connectivity.dart`）。
final connectivityProvider =
    NotifierProvider<ConnectivityNotifier, AgentAvailability>(ConnectivityNotifier.new);

/// 降级状态机的 Riverpod 包装。
class ConnectivityNotifier extends Notifier<AgentAvailability> {
  late AppConnectivityStateMachine _machine;

  @override
  AgentAvailability build() {
    final keyStore = ref.read(keyStoreProvider);
    _machine = AppConnectivityStateMachine(hasKey: keyStore.hasKey);
    return _machine.availability;
  }

  /// 报告网络失败（→ `offline`）。
  void reportNetworkFailure() {
    _machine.reportNetworkFailure();
    state = _machine.availability;
  }

  /// 报告 LLM 坏结构 / 鉴权失败（→ `llmDegraded`）。
  void reportLlmDegraded() {
    _machine.reportLlmDegraded();
    state = _machine.availability;
  }

  /// 报告恢复（→ `normal`，横幅自动消失）。
  void reportRecovered() {
    _machine.reportRecovered();
    state = _machine.availability;
  }
}

/// 对话控制器。
final chatControllerProvider = NotifierProvider<ChatController, ChatState>(ChatController.new);

/// 对话控制器（消息流 / 排队 / 失败重试 / 降级编排）。
class ChatController extends Notifier<ChatState> {
  late SerialSendQueue _queue;
  StreamSubscription<QueueEvent>? _eventSub;
  StreamSubscription<QueueReply>? _replySub;

  /// LLM 消息 → 可见条目 id（`ChatMessage` 未重写 `==`，按实例identity 映射）。
  final Map<ChatMessage, String> _entryIdByMessage = <ChatMessage, String>{};

  /// 用户条目 id → 对应的 agent 条目 id。
  final Map<String, String> _agentEntryByUserEntry = <String, String>{};

  int _seq = 0;

  @override
  ChatState build() {
    final llm = ref.read(llmClientProvider);
    _queue = SerialSendQueue(
      llm: llm,
      requestBuilder: _buildRequest,
      onLlmOutcome: _onLlmOutcome,
    );
    _eventSub = _queue.events.listen(_onQueueEvent);
    _replySub = _queue.replies.listen(_onQueueReply);
    ref.onDispose(() {
      unawaited(_eventSub?.cancel());
      unawaited(_replySub?.cancel());
      unawaited(_queue.dispose());
    });
    return ChatState.empty.copyWith(availability: ref.read(connectivityProvider));
  }

  /// 设置草稿（输入区每次变更都写回；切页面回来仍在）。
  void setDraft(String value) {
    if (value == state.draft) return;
    state = state.copyWith(draft: value);
  }

  /// 发送一条消息。
  ///
  /// · 纯空白 → **不发送**（CHAT-AC-03）；
  /// · 超过 2000 字 → **不发送**（CHAT-AC-04；输入内容保留在输入框里）；
  /// · 未配 key → **不发请求**，直接走本地规则模式（DoD 98）。
  void send(String raw) {
    final composer = evaluateComposer(text: raw, voiceAvailable: false);
    if (!composer.canSend) return;
    final text = raw.trim();
    final id = _nextId();
    final now = DateTime.now();
    _append(
      ChatEntry(
        id: id,
        role: ChatRole.user,
        text: text,
        status: ChatStatus.queued,
        createdAt: now,
      ),
    );
    _historyAppend(id, 'user', text, now);
    state = state.copyWith(draft: '');

    if (state.availability == AgentAvailability.noKey) {
      // 本地规则模式：完全本地，**零网络请求**。
      _update(id, (entry) => entry.copyWith(status: ChatStatus.done));
      _appendAgentReply(_ruleReply(text));
      return;
    }
    final message = ChatMessage(role: 'user', content: text);
    _entryIdByMessage[message] = id;
    _queue.enqueue(message);
  }

  /// 重试一条失败的消息（**同一条**重跑，不产生第二条记录）。
  void retry(String entryId) {
    final entry = _find(entryId);
    if (entry == null || entry.role != ChatRole.user) return;
    final message = _messageOf(entryId);
    if (message == null) {
      // 规则模式下的失败 → 重新走一次规则解析。
      _update(entryId, (item) => item.copyWith(status: ChatStatus.queued, errorKind: null, reason: null));
      _appendAgentReply(_ruleReply(entry.text));
      _update(entryId, (item) => item.copyWith(status: ChatStatus.done));
      return;
    }
    _dropAgentEntry(entryId);
    _update(entryId, (item) => item.copyWith(status: ChatStatus.queued, errorKind: null, reason: null));
    _queue.retry(message);
  }

  /// 放弃一条消息（排队中的直接丢弃；处理中的取消当前请求）。
  void abandon(String entryId) {
    final entry = _find(entryId);
    if (entry == null || entry.role != ChatRole.user) return;
    final message = _messageOf(entryId);
    if (message != null) {
      _queue.abandon(message);
      return;
    }
    _update(entryId, (item) => item.copyWith(status: ChatStatus.abandoned));
  }

  /// 初始化历史（进入对话页时读第一页）。
  ///
  /// 批 1 的历史来源是**内存实现**（落库属批 2 的 `storage/`），
  /// 因此新装应用第一页为空；机制本身（分页 / 到底提示 / 读取失败如实报错）
  /// 与真实落库一致。
  Future<void> initHistory() async {
    await _loadPage(beforeId: null, isInitial: true);
  }

  /// 加载更早的历史（上滚分页；**保持滚动位置不跳动**由视图层负责）。
  Future<void> loadOlder() async {
    if (state.loadingOlder || !state.hasMoreHistory) return;
    final oldest = state.entries.isEmpty ? null : state.entries.first.id;
    await _loadPage(beforeId: oldest, isInitial: false);
  }

  /// 读一页历史并合并到最前。
  Future<void> _loadPage({required String? beforeId, required bool isInitial}) async {
    if (state.loadingOlder) return;
    state = state.copyWith(loadingOlder: true, clearHistoryError: true);
    try {
      final page = await ref.read(chatHistoryProvider).loadOlder(beforeId: beforeId);
      final known = state.entries.map((entry) => entry.id).toSet();
      final older = <ChatEntry>[];
      for (final item in page.entries) {
        if (known.contains(item.id)) continue;
        older.add(
          ChatEntry(
            id: item.id,
            role: item.role == 'user' ? ChatRole.user : ChatRole.agent,
            text: item.text,
            status: ChatStatus.done,
            createdAt: item.createdAt,
          ),
        );
      }
      state = state.copyWith(
        entries: <ChatEntry>[...older, ...state.entries],
        hasMoreHistory: page.hasMore,
        loadingOlder: false,
      );
    } on Object {
      // 读取失败**如实报错**，不显示为空会话（设计规范 §2.7）。
      state = state.copyWith(loadingOlder: false, historyError: '对话历史读取失败');
    }
  }

  /// 标记已读（回到最新 → 未读角标清零）。
  void markRead() {
    if (state.unread == 0) return;
    state = state.copyWith(unread: 0);
  }

  /// 新消息到达时调用（视图层判定「用户不在底部」时累加未读）。
  void addUnread() {
    state = state.copyWith(unread: state.unread + 1);
  }

  /// 组装 LLM 请求（**上下文最小化**：只带 persona + 最近若干条相关记录）。
  Future<LlmRequest> _buildRequest(ChatMessage message) async {
    final recent = state.entries
        .where((entry) => entry.role == ChatRole.user || entry.role == ChatRole.agent)
        .take(12)
        .toList();
    final messages = <ChatMessage>[
      const ChatMessage(role: 'system', content: AppPrompts.persona),
      for (final entry in recent)
        ChatMessage(
          role: entry.role == ChatRole.user ? 'user' : 'assistant',
          content: entry.text,
        ),
    ];
    return LlmRequest(model: kLlmModel, messages: messages, stream: true);
  }

  /// LLM 错误分类 → 降级状态机。
  void _onLlmOutcome(LlmError error) {
    final notifier = ref.read(connectivityProvider.notifier);
    switch (error) {
      case Network():
      case Timeout():
        notifier.reportNetworkFailure();
      case BadResponse():
      case Auth():
      case HttpOther():
      case Unknown():
        notifier.reportLlmDegraded();
      case NoKey():
        break;
    }
    state = state.copyWith(availability: ref.read(connectivityProvider));
  }

  /// 队列事件 → 可见状态。
  void _onQueueEvent(QueueEvent event) {
    switch (event) {
      case Queued(:final message):
        final id = _entryIdByMessage[message];
        if (id != null) {
          _update(id, (entry) => entry.copyWith(status: ChatStatus.queued));
        }
      case Started(:final message):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        _update(id, (entry) => entry.copyWith(status: ChatStatus.streaming));
        final agentId = _nextId();
        _agentEntryByUserEntry[id] = agentId;
        _append(
          ChatEntry(
            id: agentId,
            role: ChatRole.agent,
            text: '',
            status: ChatStatus.streaming,
            createdAt: DateTime.now(),
          ),
        );
        state = state.copyWith(processing: true);
      case Succeeded(:final message):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        _update(id, (entry) => entry.copyWith(status: ChatStatus.done));
        state = state.copyWith(processing: false);
        // 恢复自动消失（横幅）。
        ref.read(connectivityProvider.notifier).reportRecovered();
        state = state.copyWith(availability: ref.read(connectivityProvider));
      case Failed(:final message, :final error):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        final kind = _errorKind(error);
        final reason = AppPrompts.failureReason(kind);
        _update(
          id,
          (entry) => entry.copyWith(
            status: ChatStatus.failed,
            errorKind: kind,
            reason: reason,
          ),
        );
        final agentId = _agentEntryByUserEntry[id];
        if (agentId != null) {
          final agentEntry = _find(agentId);
          if (agentEntry != null && agentEntry.text.trim().isEmpty) {
            _remove(agentId);
          } else if (agentEntry != null) {
            _update(agentId, (entry) => entry.copyWith(status: ChatStatus.failed, reason: reason));
          }
        }
        state = state.copyWith(processing: false);
        // TODO(批 2 · client-l1-b2 / client-tools-b2)：**规则接管 + 用户随后重试 LLM 成功
        //   → 同一条输入走两条落库路径 → 双写风险**（同一笔账被落两次）。
        //   批 1 只解析不落库，故本处无副作用；批 2 落库时必须消除：
        //   方案建议（由批 2 定）：① 规则接管产出的工具调用**只解析不执行**，落库统一由
        //   LLM 成功路径的 tool_calls 执行；或 ② 给每条用户消息加「已执行工具调用」去重标记，
        //   落库前按标记 + 幂等键（TOOL-AC-21）判定是否已落库。**不要两条路径各自落库。**
        _appendAgentReply(_ruleFallbackReply(_find(id)?.text ?? '', kind));
      case Abandoned(:final message):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        _update(id, (entry) => entry.copyWith(status: ChatStatus.abandoned));
        _dropAgentEntry(id);
        state = state.copyWith(processing: false);
    }
  }

  /// 队列回复（增量文本 / 工具调用帧）。
  void _onQueueReply(QueueReply reply) {
    switch (reply) {
      case QueueTextDelta(:final message, :final text):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        final agentId = _agentEntryByUserEntry[id];
        if (agentId == null) return;
        _update(agentId, (entry) => entry.copyWith(text: entry.text + text));
      case QueueTextDone(:final message, :final text):
        final id = _entryIdByMessage[message];
        if (id == null) return;
        final agentId = _agentEntryByUserEntry[id];
        if (agentId == null) return;
        _update(agentId, (entry) => entry.copyWith(text: text, status: ChatStatus.done));
      case QueueToolCall(:final message):
        // ⚠️ **只透传结构，不执行**——工具执行与结果卡片属批 2。
        final id = _entryIdByMessage[message];
        if (id == null) return;
    }
  }

  /// 规则模式的应答文案。
  String _ruleReply(String text) {
    final outcome = ref.read(ruleEngineProvider).respond(text);
    return switch (outcome) {
      RuleToolCall(:final replyText) => replyText,
      RuleOutOfScope(:final replyText) => replyText,
      RuleSecretRequest(:final replyText) => replyText,
      RuleNotUnderstood(:final replyText) => replyText,
    };
  }

  /// LLM 失败后的规则兜底应答（**标识降级态**）。
  String _ruleFallbackReply(String text, String kind) {
    final prefix = switch (kind) {
      'network' || 'timeout' => '连接不上服务，已切本地规则模式。',
      _ => '大模型这条没能正常回应，已切本地规则模式。',
    };
    final outcome = ref.read(ruleEngineProvider).respond(text);
    return switch (outcome) {
      RuleToolCall(:final replyText) => '$prefix$replyText',
      RuleOutOfScope(:final replyText) => '$prefix$replyText',
      RuleSecretRequest(:final replyText) => replyText,
      RuleNotUnderstood(:final replyText) => '$prefix$replyText',
    };
  }

  /// 追加一条 agent 消息。
  void _appendAgentReply(String text) {
    final id = _nextId();
    final now = DateTime.now();
    _append(
      ChatEntry(
        id: id,
        role: ChatRole.agent,
        text: text,
        status: ChatStatus.done,
        createdAt: now,
      ),
    );
    _historyAppend(id, 'agent', text, now);
  }

  /// 追加一条消息。
  void _append(ChatEntry entry) {
    state = state.copyWith(entries: <ChatEntry>[...state.entries, entry]);
  }

  /// 更新一条消息。
  void _update(String id, ChatEntry Function(ChatEntry entry) transform) {
    final index = state.entries.indexWhere((entry) => entry.id == id);
    if (index < 0) return;
    final updated = List<ChatEntry>.of(state.entries);
    updated[index] = transform(updated[index]);
    state = state.copyWith(entries: updated);
  }

  /// 删除一条消息。
  void _remove(String id) {
    state = state.copyWith(
      entries: state.entries.where((entry) => entry.id != id).toList(),
    );
  }

  /// 丢掉该用户消息对应的 agent 条目（重试前清理）。
  void _dropAgentEntry(String userEntryId) {
    final agentId = _agentEntryByUserEntry.remove(userEntryId);
    if (agentId != null) _remove(agentId);
  }

  /// 找一条消息。
  ChatEntry? _find(String id) {
    for (final entry in state.entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// 找一条用户消息对应的 LLM 消息。
  ChatMessage? _messageOf(String entryId) {
    for (final entry in _entryIdByMessage.entries) {
      if (entry.value == entryId) return entry.key;
    }
    return null;
  }

  /// 记一条历史。
  void _historyAppend(String id, String role, String text, DateTime createdAt) {
    final source = ref.read(chatHistoryProvider);
    if (source is InMemoryChatHistorySource) {
      source.append(
        ChatHistoryEntry(id: id, role: role, text: text, createdAt: createdAt),
      );
    }
  }

  /// 生成下一个条目 id。
  String _nextId() {
    _seq += 1;
    return 'm$_seq';
  }
}

/// LLM 错误分类 → 稳定的名字（供文案与测试断言）。
String _errorKind(LlmError error) {
  return switch (error) {
    NoKey() => 'noKey',
    Auth() => 'auth',
    Network() => 'network',
    Timeout() => 'timeout',
    BadResponse() => 'badResponse',
    HttpOther() => 'httpOther',
    Unknown() => 'unknown',
  };
}
