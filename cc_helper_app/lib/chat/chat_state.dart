// ============================================================================
// chat/chat_state.dart —— 对话页的可见状态模型（**纯数据**）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.1~§2.3（消息流 / 输入与发送 / 回复呈现）
//       + docs/design/design-spec.md §2.2（气泡与失败态 / 排队态）
//
// 【纪律】
//   · 本文件只放**状态与模型**，不含控件与副作用；
//   · 状态不得只靠颜色表意（DoD 38 / V9）→ 失败态带**文字原因**，
//     排队态带「排队中」文字，放弃态带「已放弃」文字。
// ============================================================================

import 'dart:collection';

import '../outreach/conversation.dart';
import '../agent/cards.dart';
import '../agent/context_window.dart';
import '../agent/domain_models.dart';
import 'attachment.dart';
import 'voice_submission.dart';

export 'voice_submission.dart' show VoiceMessageStatus;

/// 消息角色。
enum ChatRole {
  /// 用户消息。
  user,

  /// agent 消息。
  agent,
}

/// 消息状态。
enum ChatStatus {
  /// 排队中（处理中继续发送 → 排队胶囊）。
  queued,

  /// agent 回复生成中。
  streaming,

  /// 已完成。
  done,

  /// 有未执行的操作，结果已保留，不按失败重试。
  incomplete,

  /// 失败（就地标记 + 重试 / 放弃）。
  failed,

  /// 已放弃。
  abandoned,
}

/// 一条可见消息。
class ChatEntry {
  /// 构造消息条目。
  const ChatEntry({
    required this.id,
    required this.role,
    required this.text,
    required this.status,
    required this.createdAt,
    this.errorKind,
    this.reason,
    this.card,
    this.localAnswer,
    this.historyReadOnly = false,
    this.source = RecordSource.manual,
    this.notesDerived = false,
    this.memoryDerived = false,
    this.reviewSource,
    this.attachments = const <ChatAttachment>[],
    this.voiceDuration,
    this.voiceStatus,
  });

  /// 临时操作卡，仅用于本机渲染。
  final LocalAnswer? localAnswer;

  /// 条目 id。
  final String id;

  /// 角色。
  final ChatRole role;

  /// 文本。
  final String text;

  /// 状态。
  final ChatStatus status;

  /// 创建时刻。
  final DateTime createdAt;

  /// 失败分类（`LlmError` 的种类名；仅失败态非空）。
  final String? errorKind;

  /// 失败的可读原因（**面向用户的中文**，不回显密钥/上游报文）。
  final String? reason;

  /// 结果卡片（**非空 = 这条消息用卡片呈现**，不用气泡包裹；
  /// design-spec §2.3：卡片在流中占满内容宽）。
  final CardPayload? card;

  /// Loaded from persisted history: its card snapshot has no live controls.
  final bool historyReadOnly;

  /// 录入来源标记（agent-tools §8：写侧首期仅 `manual` / `voice`；
  /// 语音链路由批 5 接 UI，本批留标记通路）。
  final RecordSource source;

  /// 是否为「按笔记生成」的**派生回复**（批 9 S7 · AD-024）。
  ///
  /// ⚠️ 只影响**请求组装**（未授权轮裁剪为占位说明，Q3 推荐口径）；界面呈现
  ///   与历史回看完全不变。持久化面 = `ChatHistoryEntry.notesDerived`。
  final bool notesDerived;

  /// A reply made with personal memory. It remains visible locally but is never
  /// replayed to the model; each new request reads the current consented facts.
  final bool memoryDerived;

  final String? reviewSource;

  /// 附件元数据列表，按选择顺序保存；只有用户消息可能非空。
  ///
  /// 这里只存元数据，不存正文、图片字节或缩略图。持久化面是
  /// `ChatHistoryEntry.attachments`。
  final List<ChatAttachment> attachments;

  /// Recording duration only; audio bytes are never part of chat/history.
  final Duration? voiceDuration;

  /// Transcript preparation, independent of subsequent agent execution.
  final VoiceMessageStatus? voiceStatus;

  /// 复制一份并替换给定字段。
  ChatEntry copyWith({
    String? text,
    ChatStatus? status,
    String? errorKind,
    String? reason,
    CardPayload? card,
    bool? historyReadOnly,
    RecordSource? source,
    bool? notesDerived,
    bool? memoryDerived,
    List<ChatAttachment>? attachments,
    Duration? voiceDuration,
    VoiceMessageStatus? voiceStatus,
  }) {
    return ChatEntry(
      id: id,
      role: role,
      text: text ?? this.text,
      status: status ?? this.status,
      createdAt: createdAt,
      errorKind: errorKind ?? this.errorKind,
      reason: reason ?? this.reason,
      card: card ?? this.card,
      localAnswer: localAnswer,
      historyReadOnly: historyReadOnly ?? this.historyReadOnly,
      source: source ?? this.source,
      notesDerived: notesDerived ?? this.notesDerived,
      memoryDerived: memoryDerived ?? this.memoryDerived,
      reviewSource: reviewSource,
      attachments: attachments ?? this.attachments,
      voiceDuration: voiceDuration ?? this.voiceDuration,
      voiceStatus: voiceStatus ?? this.voiceStatus,
    );
  }
}

/// 对话页状态。
class ChatState {
  /// 构造对话状态。
  const ChatState({
    required this.entries,
    required this.draft,
    required this.unread,
    required this.hasMoreHistory,
    required this.loadingOlder,
    required this.historyError,
    required this.processing,
    this.contextReport,
  });

  /// 空状态。
  static const ChatState empty = ChatState(
    entries: <ChatEntry>[],
    draft: '',
    unread: 0,
    hasMoreHistory: false,
    loadingOlder: false,
    historyError: null,
    processing: false,
    contextReport: null,
  );

  /// 可见消息（按时间升序）。
  final List<ChatEntry> entries;

  // ⚠️ **D-B5-03（P1）**：本状态**不再持有**降级状态机的副本。
  //   可用性的**唯一真相源** = `connectivityProvider`（`ai/connectivity.dart`）：
  //   会话内配 key / 清 key 只更新 provider，若在此再存一份 → 两份会漂移
  //   （批 5 走查 TC-B5-103 实锤：副本滞留 noKey → 首条发送静默走规则路径）。
  //   读取一律 `ref.read(connectivityProvider)` / `ref.watch(connectivityProvider)`。

  /// 未发送草稿（应用内切换界面保留，CHAT-AC-19；**不跨冷启动**）。
  final String draft;

  /// 未读新消息数（回到最新钮角标）。
  final int unread;

  /// 是否还有更早的历史。
  final bool hasMoreHistory;

  /// 是否正在加载更早的历史。
  final bool loadingOlder;

  /// 历史读取失败原因（**不显示为空会话**，设计规范 §2.7）。
  final String? historyError;

  /// 是否有正在处理的请求（进行中指示）。
  final bool processing;

  /// 最近一次成功组装的请求的上下文裁剪报告（P1-8 · 裁剪可见化）。
  ///
  /// null = 本会话尚未成功组装过请求（还没发过消息 / 规则模式未出网）；
  /// 非空 = 「本轮带了 N 条历史」的真相源（设置页「对话」组与对话页提示行
  /// 都读它，不各自重算 → 不漂移）。
  final ContextWindowReport? contextReport;

  /// 复制一份并替换给定字段。
  ChatState copyWith({
    List<ChatEntry>? entries,
    String? draft,
    int? unread,
    bool? hasMoreHistory,
    bool? loadingOlder,
    String? historyError,
    bool? processing,
    ContextWindowReport? contextReport,
    bool clearHistoryError = false,
  }) {
    return ChatState(
      entries: entries ?? this.entries,
      draft: draft ?? this.draft,
      unread: unread ?? this.unread,
      hasMoreHistory: hasMoreHistory ?? this.hasMoreHistory,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      historyError: clearHistoryError
          ? null
          : (historyError ?? this.historyError),
      processing: processing ?? this.processing,
      contextReport: contextReport ?? this.contextReport,
    );
  }
}


/// 连续更新同一气泡时，共享历史列表，每个快照只保存当次消息。
/// 切换目标时才展开上一处变动，避免形成多层列表或修改旧状态。
class MessageUpdate extends ListBase<ChatEntry> {
  MessageUpdate._(this._history, this._index, this._entry);
  final List<ChatEntry> _history;
  final int _index;
  final ChatEntry _entry;

  /// 热路径直接复用上次位置。插入、删除或加载历史后重新定位。
  static int indexOfId(List<ChatEntry> entries, String id) =>
      entries is MessageUpdate && entries._entry.id == id
          ? entries._index
          : entries.indexWhere((entry) => entry.id == id);

  /// 找不到目标时保留原快照。
  static List<ChatEntry> apply(
    List<ChatEntry> entries,
    String id,
    ChatEntry Function(ChatEntry) transform,
  ) {
    final index = indexOfId(entries, id);
    if (index < 0) return entries;
    final history = entries is MessageUpdate
        ? (entries._index == index ? entries._history : entries.toList())
        : entries;
    return MessageUpdate._(history, index, transform(entries[index]));
  }

  @override
  int get length => _history.length;
  @override
  ChatEntry operator [](int index) => index == _index ? _entry : _history[index];
  @override
  void operator []=(int index, ChatEntry value) => throw UnsupportedError('只读消息');
  @override
  set length(int value) => throw UnsupportedError('只读消息');
}
