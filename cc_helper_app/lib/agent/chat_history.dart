// ============================================================================
// agent/chat_history.dart —— 会话历史读取口（**UI 不碰存储**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（分层纪律：
//       UI 三包只消费 agent/ 与 tokens/，**不直接碰存储与网络**）
//       + requirements/agent-chat.md §2.4（单一持续会话、历史存本机）
//
// 【为什么是接口】
//   · 批 1 **不落盘**（信封存储属批 2 的 `storage/`），因此历史来源做成接口：
//     批 1 用内存实现（会话内可翻页），批 2 换成读信封的实现即可，
//     **UI 与控制器一行不改**；
//   · 历史读取**失败**必须如实报错（设计规范 §2.7「不显示为空会话」），
//     所以接口返回的是 `Result` 语义的对象而不是「空列表即成功」。
// ============================================================================

/// 会话历史里的一条消息（**只读视图**）。
class ChatHistoryEntry {
  /// 构造历史条目。
  const ChatHistoryEntry({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
  });

  /// 条目 id（同一会话内单调递增）。
  final String id;

  /// 角色（`user` / `agent`）。
  final String role;

  /// 文本。
  final String text;

  /// 创建时刻。
  final DateTime createdAt;
}

/// 一页历史消息。
class ChatHistoryPage {
  /// 构造历史页。
  const ChatHistoryPage({required this.entries, required this.hasMore});

  /// 本页条目（**按时间升序**）。
  final List<ChatHistoryEntry> entries;

  /// 是否还有更早的历史。
  final bool hasMore;

  /// 空页。
  static const ChatHistoryPage empty = ChatHistoryPage(entries: <ChatHistoryEntry>[], hasMore: false);
}

/// 会话历史读取口。
abstract class ChatHistorySource {
  /// 读取比 [beforeId] 更早的一页历史。
  ///
  /// [beforeId] 为 null 表示从最新一页往回取。
  /// 读取失败**抛异常**（调用方如实呈现「对话历史读取失败」，不伪装空会话）。
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50});
}

/// 内存实现（**批 1 默认**；批 2 换成读信封的实现）。
///
/// 语义：保存本次会话的完整消息日志；窗口（UI 可见部分）满时，
/// 旧消息仍留在日志里 → 上滚可**分页**取回（机制与真实落库一致）。
class InMemoryChatHistorySource implements ChatHistorySource {
  /// 构造内存历史源。
  InMemoryChatHistorySource();

  final List<ChatHistoryEntry> _log = <ChatHistoryEntry>[];

  /// 当前日志条数。
  int get length => _log.length;

  /// 追加一条历史（会话内新消息）。
  void append(ChatHistoryEntry entry) => _log.add(entry);

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    var end = _log.length;
    if (beforeId != null) {
      final index = _log.indexWhere((entry) => entry.id == beforeId);
      if (index < 0) return ChatHistoryPage.empty;
      end = index;
    }
    final start = (end - limit) < 0 ? 0 : end - limit;
    final entries = _log.sublist(start, end);
    return ChatHistoryPage(entries: entries, hasMore: start > 0);
  }
}
