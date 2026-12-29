// ============================================================================
// agent/chat_history.dart —— 会话历史读取口（**UI 不碰存储**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（分层纪律：
//       UI 三包只消费 agent/ 与 tokens/，**不直接碰存储与网络**）
//       + requirements/agent-chat.md §2.4（单一持续会话、历史存本机）
//
// 【为什么是接口】
//   · 历史来源做成接口：批 1 用内存实现（会话内可翻页），批 2 换成**读本机**
//     的实现即可，**UI 与控制器一行不改**；
//   · 历史读取**失败**必须如实报错（设计规范 §2.7「不显示为空会话」），
//     所以接口返回的是 `Result` 语义的对象而不是「空列表即成功」。
//
// 【批 2 收尾 · 本机持久化】
//   · 实装见本文件末尾的 `PersistedChatHistorySource`：**独立存储键**
//     （`StorageKeys.chat`），经 `RawStore` 通道读写（原子写）；
//   · **进导出备份**（P0-5：`exportBackup` 第 16 键 `chat`；图片单独打包、
//     去密钥，最多 500 条 / 512 KiB，口径见 `storage/chat_backup.dart`）；
//   · **不归 `StorageService.clearAll` 管**（清空对话是批 7 的独立动作）；
//   · **首期单一持续会话** → 不分会话 id，一个键存一条时间线。
//
// 【P1-8 · 多会话】
//   · 当前会话仍是上面那一个键（`StorageKeys.chat`，一条活动时间线）；
//   · 「新开话题」= 把当前时间线**归档为只读**（`ChatHistoryArchiver`）：
//     条目原样搬进归档键（`StorageKeys.chatArchiveKey(id)`），索引记一笔
//     （`StorageKeys.chatArchiveIndex`），再清空活动键 —— **不删除**，
//     旧话题在设置页「已归档的话题」里可查看；
//   · 「清空对话历史」**只清活动键**（CHAT-AC-08 原口径），归档不受影响；
//   · 删除指定归档（PA-0C-gap · Q3）走独立删除口 `ChatHistoryArchiveDeleter`：
//     顺序固定为「校验索引有行 → 摘行重写索引 → 删归档键」，与归档共用串行写链；
//   · 归档话题与索引由 `chat.archives` 单独备份，与当前对话的 `chat` 键
//     分别限量，见 `StorageKeys.chatArchiveKey`。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import '../storage/image_bundle.dart';

import '../storage/chat_backup.dart';
import '../storage/outreach_state.dart';
import '../storage/envelope.dart';
import '../storage/raw_store.dart';
import '../storage/restore_snapshot.dart';
import 'cards.dart';
import 'context_window.dart';
import 'data_repositories.dart';

/// 归档、备份与恢复均保留原始消息 ID。切换模式后仍然禁止外发。
bool isPrivateChatId(String id) => id.startsWith('private-');

/// 会话历史里的一条消息（**只读视图**）。
class ChatHistoryEntry {
  /// 构造历史条目。
  const ChatHistoryEntry({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.notesDerived = false,
    this.memoryDerived = false,
    this.proactiveDerived = false,
    this.memorySource,
    this.attachments = const <Map<String, Object?>>[],
    this.voiceDurationMs,
    this.voiceStatus,
    this.voiceFailureReason,
    this.voiceDeliveryPending = false,
    this.card,
  });

  /// 条目 id（同一会话内单调递增）。
  final String id;

  /// 角色（`user` / `agent`）。
  final String role;

  /// 文本。
  final String text;

  /// 创建时刻。
  final DateTime createdAt;

  /// 是否为「按笔记生成」的**派生回复**（批 9 S7 · AD-024）。
  ///
  /// ⚠️ 信封里的**可选字段**（true 才写；旧信封缺省 = false）。读侧只认
  ///   布尔真值；后续请求组装时按**当前轮授权**裁剪为占位说明（§9 Q3 推荐
  ///   口径：占位替换、保留轮次结构）。
  final bool notesDerived;

  /// Personal-memory-derived replies are only for local history, never replay.
  final bool memoryDerived;

  /// A local proactive opening. It may be shown on this device, but never
  /// belongs in a user backup or a restored conversation.
  final bool proactiveDerived;

  /// Stable authorization revision for a proactive opening.
  final String? memorySource;

  /// 附件元数据列表（JSON 形态；按选择顺序）。
  ///
  /// 新记录只写 `attachments`。读取时兼容旧版的单个 `attachment`，并集中由
  /// [_decodeAttachments] 转换为列表，页面不接触旧字段。
  final List<Map<String, Object?>> attachments;

  /// Optional local voice metadata. No audio or upload URL is stored.
  final int? voiceDurationMs;

  /// Local transcript state: processing, ready, or failed.
  final String? voiceStatus;

  /// User-readable transcript failure, without upstream diagnostic content.
  final String? voiceFailureReason;

  /// True until an accepted voice turn has reached a terminal outcome.
  final bool voiceDeliveryPending;

  /// Read-only visual snapshot of a result card. Executable controls and
  /// payloads are stripped before this value is written.
  final CardPayload? card;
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
  static const ChatHistoryPage empty = ChatHistoryPage(
    entries: <ChatHistoryEntry>[],
    hasMore: false,
  );
}

/// 会话历史读取口。
abstract class ChatHistorySource {
  /// 读取比 [beforeId] 更早的一页历史。
  ///
  /// [beforeId] 为 null 表示从最新一页往回取。
  /// 读取失败**抛异常**（调用方如实呈现「对话历史读取失败」，不伪装空会话）。
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50});
}

/// 会话历史**写入口**（与读口分开：读口形态保持不变）。
///
/// ⚠️ 为什么要另立一个口：读口是**分页读取**契约（升序页 + 有无更早），
///   写口是**追加**契约 —— 两者生命周期不同，混在一个接口里会让只想读的
///   实现方被迫实现写方法。
abstract class ChatHistoryWriter {
  /// 追加一条历史（会话内新消息）。
  ///
  /// 写失败**不抛到对话流**（消息已经在界面上了）→ 由实现方留痕。
  Future<void> append(ChatHistoryEntry entry);
}

/// Replaces an existing entry in place; never inserts a missing/cleared entry.
abstract class ChatHistoryUpdater {
  /// Replaces this ID only; missing IDs are never added again.
  Future<void> replace(ChatHistoryEntry entry);

  /// Removes only this entry, for a voice transcript resolved as local navigation.
  Future<void> remove(String id);
}

/// 会话历史**清空口**（批 7 · CHAT-AC-08/09；与读口 / 写口分开）。
///
/// ⚠️ **只删对话那一个键**（`StorageKeys.chat`）→ 物品 / 账目 / 待办 / 体重
///   与密钥**完全不受影响**（CHAT-AC-08）。
/// ⚠️ **不走 `StorageService.clearAll`**（清空全部的槽位表里没有对话键；
///   清空对话是**独立动作**）。
/// ⚠️ 返回 false = **没清成**（如实上报；调用方不假报成功）。
abstract class ChatHistoryClearer {
  /// 清空全部对话历史。
  Future<bool> clear();
}

/// 已归档话题的**摘要**（索引里的一行；只含摘要，条目正文在归档键里）。
class ChatSessionSummary {
  /// 构造归档摘要。
  const ChatSessionSummary({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
  });

  /// 归档 id（归档时生成；归档键的后缀）。
  final String id;

  /// 标题（归档时按首条用户消息推导；见 [deriveArchiveTitle]）。
  final String title;

  /// 话题首条消息的时刻。
  final DateTime createdAt;

  /// 话题末条消息的时刻。
  final DateTime updatedAt;

  /// 归档的条目数。
  final int messageCount;

  /// 摘要 → 索引 JSON。
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'messageCount': messageCount,
  };

  /// 索引 JSON → 摘要（字段不全 / 类型不对 → null，调用方按损坏处理）。
  static ChatSessionSummary? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final createdAt = raw['createdAt'];
    final updatedAt = raw['updatedAt'];
    final messageCount = raw['messageCount'];
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        title.isEmpty ||
        createdAt is! num ||
        updatedAt is! num ||
        messageCount is! num) {
      return null;
    }
    return ChatSessionSummary(
      id: id,
      title: title,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt.toInt()),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAt.toInt()),
      messageCount: messageCount.toInt(),
    );
  }
}

/// 按时间线推导归档标题：首条用户消息（没有则取首条），空白折叠、截到 20 字。
///
/// ⚠️ 只取文本（附件占位与卡片不参与）；空时间线 → 调用方不得归档（见
///   [ChatHistoryArchiver.archiveCurrent]），本函数不兜底造标题。
String deriveArchiveTitle(List<ChatHistoryEntry> entries) {
  ChatHistoryEntry? first;
  for (final entry in entries) {
    if (entry.role == 'user') {
      first = entry;
      break;
    }
  }
  first ??= entries.first;
  final collapsed = first.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = collapsed.runes.toList();
  if (runes.length <= 20) return collapsed;
  return String.fromCharCodes(runes.take(20));
}

/// 会话历史**归档口**（P1-8 · 多会话；与读口 / 写口 / 清空口分开）。
///
/// ⚠️ **归档 ≠ 删除**：条目原样搬进归档键，索引记一笔，活动键清空 ——
///   旧话题仍在盘上、可查看；「清空对话历史」不碰归档键。
/// ⚠️ 归档与追加**同一条写链**（实现方保证）→ 归档在途的追加不会丢进
///   「已归档又不在新会话」的夹缝。
abstract class ChatHistoryArchiver {
  /// 把当前时间线归档为只读，并清空活动键，返回归档摘要。
  ///
  /// 当前会话是空的 → 返回 null（**无可归档**，不是失败）。
  /// 读档失败 / 内容损坏 / 写失败 → **抛 [ToolReadException]**（调用方
  /// 如实上报；坏档留底，不整份重写、不删活动键）。
  Future<ChatSessionSummary?> archiveCurrent();

  /// 列出已归档话题（**最新在前**）。
  ///
  /// 索引读不出来 / 损坏 → **抛 [ToolReadException]**（不伪装成「没有归档」）。
  Future<List<ChatSessionSummary>> listArchives();

  /// 读出某次归档的全部条目（**升序；只读视图**）。
  ///
  /// 归档不存在 / 读不出来 / 损坏 → **抛 [ToolReadException]**。
  Future<List<ChatHistoryEntry>> loadArchive(String id);
}

/// 会话历史**归档删除口**（PA-0C-gap · Q3；与读口 / 写口 / 清空口 / 归档口分开）。
///
/// ⚠️ **只删指定归档**（索引行 + 归档键），不动当前活动会话、其他归档或业务数据；
///   「清空对话历史」仍走 [ChatHistoryClearer]，不碰归档键。
/// ⚠️ 顺序固定：**先校验索引有行 → 摘行原子重写索引 → 再删归档键**
///   （先撤可见性、再删内容，不留「列表可点、内容已失」的悬空入口）；
///   与归档 / 追加共用同一条写链。
/// ⚠️ 索引中不存在 / 读不出来 / 索引写入失败 / 归档键删除失败 →
///   **抛 [ToolReadException]**（不吞、不假报成功）。
abstract class ChatHistoryArchiveDeleter {
  /// 删除指定 [id] 的已归档话题（索引行 + 归档键）。
  ///
  /// 索引中不存在该 [id] 或任一步失败 → **抛 [ToolReadException]**。
  Future<void> deleteArchive(String id);
}

/// 会话历史**统计口**（P1-8 · 上下文可见化；设置页「对话」组的数据来源）。
abstract class ChatHistoryStatsSource {
  /// 当前会话的历史统计（条数 + token 粗估）。
  ///
  /// 读不出来 / 损坏 → **抛 [ToolReadException]**（调用方如实呈现
  /// 「读不出来」，不伪装成 0 条）。
  Future<ChatHistoryStats> stats();
}

/// 内存实现（**批 1 默认**；单测与内存态用）。
///
/// 语义：保存本次会话的完整消息日志；窗口（UI 可见部分）满时，
/// 旧消息仍留在日志里 → 上滚可**分页**取回（机制与真实落库一致）。
class InMemoryChatHistorySource
    implements
        ChatHistorySource,
        ChatHistoryWriter,
        ChatHistoryUpdater,
        ChatHistoryClearer,
        ChatHistoryArchiver,
        ChatHistoryArchiveDeleter,
        ChatHistoryStatsSource {
  /// 构造内存历史源。
  InMemoryChatHistorySource();

  final List<ChatHistoryEntry> _log = <ChatHistoryEntry>[];
  final List<ChatSessionSummary> _archives = <ChatSessionSummary>[];
  final Map<String, List<ChatHistoryEntry>> _archiveEntries =
      <String, List<ChatHistoryEntry>>{};
  int _archiveSeq = 0;

  /// 当前日志条数。
  int get length => _log.length;

  /// 追加一条历史（会话内新消息）。
  @override
  Future<void> append(ChatHistoryEntry entry) async {
    _log.add(entry);
  }

  @override
  Future<void> replace(ChatHistoryEntry entry) async {
    final index = _log.indexWhere((item) => item.id == entry.id);
    if (index >= 0) _log[index] = entry;
  }

  @override
  Future<void> remove(String id) async {
    _log.removeWhere((entry) => entry.id == id);
  }

  /// 清空全部历史（**只清对话**；内存表整体作废）。
  @override
  Future<bool> clear() async {
    _log.clear();
    _archives.clear();
    _archiveEntries.clear();
    return true;
  }

  @override
  Future<ChatSessionSummary?> archiveCurrent() async {
    if (_log.isEmpty) return null;
    final id = 'a${DateTime.now().microsecondsSinceEpoch}_${_archiveSeq++}';
    final summary = ChatSessionSummary(
      id: id,
      title: deriveArchiveTitle(_log),
      createdAt: _log.first.createdAt,
      updatedAt: _log.last.createdAt,
      messageCount: _log.length,
    );
    _archiveEntries[id] = List<ChatHistoryEntry>.of(_log);
    _archives.insert(0, summary);
    _log.clear();
    return summary;
  }

  @override
  Future<List<ChatSessionSummary>> listArchives() async =>
      List<ChatSessionSummary>.unmodifiable(_archives);

  @override
  Future<List<ChatHistoryEntry>> loadArchive(String id) async {
    final entries = _archiveEntries[id];
    if (entries == null) {
      throw const ToolReadException('这个已归档的话题找不到了。');
    }
    return List<ChatHistoryEntry>.unmodifiable(entries);
  }

  @override
  Future<void> deleteArchive(String id) async {
    final index = _archives.indexWhere((item) => item.id == id);
    if (index < 0) {
      throw const ToolReadException('这个已归档的话题找不到了。');
    }
    _archives.removeWhere((item) => item.id == id);
    _archiveEntries.remove(id);
  }

  @override
  Future<ChatHistoryStats> stats() async => ChatHistoryStats(
    entryCount: _log.length,
    estimatedTokens: _log.fold<int>(
      0,
      (sum, entry) => sum + estimateTokens(entry.text),
    ),
  );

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

/// 会话历史信封版本（独立键，P0-5 起进备份，当前导出共 24 键）。
///
/// ⚠️ 与 `storage/chat_backup.dart` 的 `kChatBackupEnvelopeVersion` 同值；
///   两值一致由 `test/storage/chat_history_backup_test.dart` 断言。
const int chatHistoryVersion = 1;

/// 已归档话题的信封版本（**独立键的独立信封**；与 [chatHistoryVersion] 同代，
/// 各自独立演进；索引信封与归档信封共用本版本）。
const int chatArchiveVersion = 1;

enum _HistoryWrite { append, replace, remove, appendBriefing, upgradeBriefing }

/// **本机持久化**的会话历史来源（批 2 收尾 · 生产实装）。
///
/// 【键与信封】
///   · `StorageKeys.chat` 进导出备份，独立于 `ModuleKey` 的九项模块级清空操作。
///   · 信封 = `{version, entries, updatedAt}`（`entries` 按时间**升序**）。
///
/// 【分页语义（与内存实现同形）】
///   · `beforeId == null` → 取**最新一页**（末尾 `limit` 条，升序）；
///   · `beforeId != null` → 取该条**之前**的一页（升序）；
///   · `hasMore` = 该页之前**还有**更早的历史。
///
/// 【写通道】
///   · 追加 = **读 → 改 → 写**（整份重写，`RawStore.write` 原子替换）；
///   · **串行化**（同一条写链）→ 并发追加不丢消息；
///   · 写失败**如实留痕**（`lastError`），**不打断对话流**（消息已在界面上）；
///   · **坏档不清空、留底**（批 10 S10-3 · C01-3）：读档失败 / 内容损坏 →
///     **跳过本次落盘**（不整份重写覆盖坏档），只记 `lastError`；
///     坏档留给「清空对话历史」等显式动作处置。
class PersistedChatHistorySource
    implements
        ChatHistorySource,
        ChatHistoryWriter,
        ChatHistoryUpdater,
        ChatHistoryClearer,
        ChatHistoryArchiver,
        ChatHistoryArchiveDeleter,
        ChatHistoryStatsSource {
  /// 构造持久历史源。
  PersistedChatHistorySource({
    required this.rawStore,
    this.key = StorageKeys.chat,
  });

  /// 底层原始存储（**文件 IO 只在 storage 层发生**）。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 存储键（**独立键**）。
  final String key;

  /// 写链（**串行**；并发追加不丢消息）。
  Future<void> _writeChain = Future<void>.value();
  final Object _restoreKey = Object();

  /// 整库恢复从快照前到提交或回滚结束，独占同一历史源的活动键和归档。
  /// 在存储队列任务内调用，只有当前调用链中的恢复写入可直接执行。
  Future<T> withRestoreLock<T>(Future<T> Function() action) {
    final result = _writeChain.then<T>(
      (_) => runZoned(action, zoneValues: {_restoreKey: true}),
    );
    // 异常交还编排层。链尾无论成败都要放行在恢复期间入队的写入。
    _writeChain = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// 等待调用时已排入的追加、替换和归档操作完成。
  Future<void> get writesDone => _writeChain;

  /// 归档 id 计数器（进程内单调递增；与微秒时间戳拼成归档 id，不撞键）。
  static int _archiveSeq = 0;

  /// 最近一次写失败的原因（**排查用**；写失败不抛到对话流）。
  String? lastError;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    final entries = await _readEntries();
    var end = entries.length;
    if (beforeId != null) {
      var index = -1;
      for (var i = 0; i < entries.length; i++) {
        if (entries[i].id == beforeId) {
          index = i;
          break;
        }
      }
      if (index < 0) return ChatHistoryPage.empty;
      end = index;
    }
    final start = (end - limit) < 0 ? 0 : end - limit;
    return ChatHistoryPage(
      entries: entries.sublist(start, end),
      hasMore: start > 0,
    );
  }

  @override
  Future<void> append(ChatHistoryEntry entry) => _writeEntry(entry);

  @override
  Future<void> replace(ChatHistoryEntry entry) =>
      _writeEntry(entry, operation: _HistoryWrite.replace);

  @override
  Future<void> remove(String id) => _writeEntry(
    ChatHistoryEntry(
      id: id,
      role: 'user',
      text: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    operation: _HistoryWrite.remove,
  );

  /// 按历史写入顺序接收来信。先排队，再持有目录锁，避免与清空、恢复互相等待。
  /// 只有历史落盘成功或同一编号已存在，收件箱才能移除原件。
  Future<T> receiveOnce<T>(
    Future<T> Function(Future<bool> Function(ChatHistoryEntry) persist) receive,
  ) {
    final result = _writeChain.then(
      (_) => _business.transaction(() {
        return receive((entry) async {
          final read = await _readEntriesForAppend();
          if (read.fault != null) return false;
          if (read.entries.any((item) => item.id == entry.id)) return true;
          return _business.write(key, _encode([...read.entries, entry]));
        });
      }),
    );
    _writeChain = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// 以简报条目自身的日期与时段标识去重，和快照共用一次串行写入。
  Future<bool> appendBriefingOnce(ChatHistoryEntry entry) =>
      _writeEntry(entry, operation: _HistoryWrite.appendBriefing);

  /// 只给仍在当前会话的旧简报补色块。清空、归档或另一次升级先完成时跳过。
  Future<bool> upgradeBriefingOnce(ChatHistoryEntry entry) =>
      _writeEntry(entry, operation: _HistoryWrite.upgradeBriefing);

  Future<void> _removeImages(Iterable<ChatHistoryEntry> rows) async {
    await removeUnusedChatImages(
      rawStore,
      rows
          .expand((row) => row.attachments)
          .where((a) => a['kind'] == 'image')
          .map((a) => a['path'])
          .whereType<String>(),
    );
  }

  Future<bool> _writeEntry(
    ChatHistoryEntry entry, {
    _HistoryWrite operation = _HistoryWrite.append,
  }) async {
    var committed = false;
    final completer = Completer<void>();
    _writeChain = _writeChain.then((_) async {
      try {
        final read = await _readEntriesForAppend();
        // ⚠️ **坏档不清空、留底**（批 10 S10-3 · C01-3）：读档失败 / 内容损坏
        //   → **跳过本次落盘**（不整份重写、不覆盖坏档），只记 [lastError]。
        //   旧口径是「坏文件 → 从空表重建并整份重写」——已损坏的历史文件被
        //   覆盖成只剩最新一条，可抢救的内容被无声清掉，违背 storage 层
        //   「坏档留副本」纪律（主信封 `persisted_data.dart` 同款）。
        //   消息已在界面上 → 不打断对话流；坏档留给「清空对话历史」等
        //   **显式动作**处置（clear 走 remove，坏档随键一起消失）。
        final fault = read.fault;
        if (fault != null) {
          if (fault == _ChatReadFault.partial) {
            final preserved = await _preserveOriginal();
            lastError = preserved
                ? '历史档部分损坏——已保留原始文件，暂不可追加；请恢复后重试'
                : '历史档部分损坏，原始副本留存失败；已阻止追加';
          } else if (fault == _ChatReadFault.futureVersion) {
            lastError = '历史档版本较新——只读保护，暂不可追加或降格重写';
          } else {
            lastError = fault == _ChatReadFault.ioError
                ? '历史档读不出来（IO 错误）——跳过本次落盘，坏档留底'
                : '历史档损坏——跳过本次落盘，坏档留底';
          }
          return;
        }
        ChatHistoryEntry? removed;
        final entries = read.entries;
        if (operation == _HistoryWrite.append ||
            operation == _HistoryWrite.appendBriefing) {
          if (operation == _HistoryWrite.appendBriefing &&
              entries.any((item) => item.id == entry.id)) {
            return;
          }
          entries.add(entry);
        } else {
          final index = entries.indexWhere((item) => item.id == entry.id);
          // clear() shares this write chain. A delayed completion cannot put a
          // removed message back into the history after clear has succeeded.
          if (index < 0) return;
          if (operation == _HistoryWrite.upgradeBriefing) {
            final current = entries[index];
            final card = current.card;
            if (current.createdAt != entry.createdAt ||
                card == null ||
                card.module != CardModule.briefing ||
                card.kind != CardKind.query ||
                card.rows.isNotEmpty) {
              return;
            }
          }
          if (operation == _HistoryWrite.remove) {
            removed = entries.removeAt(index);
          } else {
            entries[index] = entry;
          }
        }
        final ok = await _business.write(key, _encode(entries));
        if (ok && removed != null) await _removeImages([removed]);
        committed = ok;
        lastError = ok ? null : '写入失败';
      } on Object catch (error) {
        lastError = '$error';
      } finally {
        if (!completer.isCompleted) completer.complete();
      }
    });
    await completer.future;
    return committed;
  }

  /// 读全部条目（**升序**）。
  ///
  /// ⚠️ **读不出来 → 抛异常**（调用方如实呈现「对话历史读取失败」）。
  ///   读取路径（分页）不做软失败：坏档如实报错，**不伪装成空会话**。
  Future<List<ChatHistoryEntry>> _readEntries() async {
    final read = await _readEntriesForAppend();
    final fault = read.fault;
    if (fault != null) {
      throw fault == _ChatReadFault.ioError
          ? const ToolReadException('对话历史读不出来（IO 错误）。')
          : const ToolReadException('对话历史读不出来（内容损坏）。');
    }
    return read.entries;
  }

  /// 追加路径的软读。结构损坏仍阻止追加；条目级损坏则返回可恢复条目，
  /// 由调用方先留底原件再阻止覆盖（不能把宽容解码变成静默丢失）。
  Future<({List<ChatHistoryEntry> entries, _ChatReadFault? fault})>
  _readEntriesForAppend() async {
    final raw = await _business.read(key);
    if (raw.state == RawReadState.absent) {
      return (entries: <ChatHistoryEntry>[], fault: null);
    }
    if (raw.state == RawReadState.ioError) {
      return (entries: <ChatHistoryEntry>[], fault: _ChatReadFault.ioError);
    }
    Object? decoded;
    try {
      final value = raw.value;
      decoded = value is String ? jsonDecode(value) : value;
    } on Object {
      return (entries: <ChatHistoryEntry>[], fault: _ChatReadFault.corrupted);
    }
    if (decoded is! Map) {
      return (entries: <ChatHistoryEntry>[], fault: _ChatReadFault.corrupted);
    }
    final version = decoded['version'];
    if (version is num && version.toInt() > chatHistoryVersion) {
      return (
        entries: <ChatHistoryEntry>[],
        fault: _ChatReadFault.futureVersion,
      );
    }
    final list = decoded['entries'];
    if (list is! List) {
      return (entries: <ChatHistoryEntry>[], fault: _ChatReadFault.corrupted);
    }
    final decodedEntries = _decodeEntriesWithFault(list);
    return (
      entries: decodedEntries.entries,
      fault: decodedEntries.partial ? _ChatReadFault.partial : null,
    );
  }

  /// 信封 `entries` 数组 → 条目（读取侧宽容，保留可恢复条目）。
  ///
  /// ⚠️ 静态：活动信封与归档信封**同一套解码**（条目形态一致，不各自漂移）。
  static ({List<ChatHistoryEntry> entries, bool partial})
  _decodeEntriesWithFault(List<dynamic> list) {
    final out = <ChatHistoryEntry>[];
    var partial = false;
    for (final item in list) {
      if (item is! Map) {
        partial = true;
        continue;
      }
      final id = item['id'];
      final role = item['role'];
      final text = item['text'];
      final createdAt = item['createdAt'];
      if (id == null ||
          role == null ||
          text == null ||
          createdAt == null ||
          createdAt is! num ||
          role is! String ||
          id is! String ||
          text is! String) {
        partial = true;
        continue;
      }
      out.add(
        ChatHistoryEntry(
          id: id,
          role: role,
          text: text,
          createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt.toInt()),
          notesDerived: item['notesDerived'] == true,
          memoryDerived: item['memoryDerived'] == true,
          proactiveDerived: item['proactiveDerived'] == true,
          memorySource: item['memorySource'] is String
              ? item['memorySource'] as String
              : null,
          attachments: _decodeAttachments(item),
          voiceDurationMs: item['voiceDurationMs'] is int
              ? (item['voiceDurationMs'] as int).clamp(0, 60000).toInt()
              : null,
          voiceStatus: switch (item['voiceStatus']) {
            'processing' => 'processing',
            'ready' => 'ready',
            'failed' => 'failed',
            _ => null,
          },
          voiceFailureReason: item['voiceFailureReason'] is String
              ? item['voiceFailureReason'] as String
              : null,
          voiceDeliveryPending: item['voiceDeliveryPending'] == true,
          card: CardPayload.fromHistoryJson(item['card']),
        ),
      );
    }
    return (entries: out, partial: partial);
  }

  /// 信封里的附件 → 列表；旧版的单个 `attachment` 只在这里转换一次。
  static List<Map<String, Object?>> _decodeAttachments(
    Map<dynamic, dynamic> item,
  ) {
    final rawList = item['attachments'];
    if (rawList is List) {
      return <Map<String, Object?>>[
        for (final raw in rawList)
          if (raw is Map) _stringKeyedMap(raw),
      ];
    }
    final legacy = _decodeAttachment(item['attachment']);
    return legacy == null
        ? const <Map<String, Object?>>[]
        : <Map<String, Object?>>[legacy];
  }

  /// 单个旧附件对象 → JSON 形态；类型不对按没有附件处理。
  static Map<String, Object?>? _decodeAttachment(Object? raw) {
    if (raw is! Map) return null;
    return _stringKeyedMap(raw);
  }

  static Map<String, Object?> _stringKeyedMap(Map<dynamic, dynamic> raw) {
    return <String, Object?>{
      for (final entry in raw.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }

  /// 留存损坏原件的副本；使用独立键，绝不覆盖主历史文件。
  /// 原件不可读、值为 null 或副本写入失败时返回 false，不伪报留存成功。
  Future<bool> _preserveOriginal() async {
    final raw = await _business.read(key);
    final value = raw.value;
    if (raw.state != RawReadState.present || value == null) return false;
    final backupKey = '$key.corrupt-backup';
    return _business.write(backupKey, value);
  }

  /// 条目 → 信封 JSON。
  ///
  /// ⚠️ `notesDerived` **只在 true 时写**（非派生条目的信封与历史版本逐字节
  ///   同形；旧版本读侧忽略未知键，前向兼容）。
  /// ⚠️ `attachments` 同理**只在带了附件时写**（不带附件的条目逐字节同形）。
  String _encode(List<ChatHistoryEntry> entries) {
    return jsonEncode(<String, dynamic>{
      'version': chatHistoryVersion,
      'entries': _encodeEntries(entries),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 条目 → 信封 `entries` 数组（活动信封与归档信封**同一套编码**）。
  static List<Map<String, dynamic>> _encodeEntries(
    List<ChatHistoryEntry> entries,
  ) {
    return <Map<String, dynamic>>[
      for (final entry in entries)
        <String, dynamic>{
          'id': entry.id,
          'role': entry.role,
          'text': entry.text,
          'createdAt': entry.createdAt.millisecondsSinceEpoch,
          if (entry.notesDerived) 'notesDerived': true,
          if (entry.memoryDerived) 'memoryDerived': true,
          if (entry.proactiveDerived) 'proactiveDerived': true,
          if (entry.memorySource != null) 'memorySource': entry.memorySource,
          if (entry.attachments.isNotEmpty) 'attachments': entry.attachments,
          if (entry.voiceDurationMs != null)
            'voiceDurationMs': entry.voiceDurationMs,
          if (entry.voiceStatus != null) 'voiceStatus': entry.voiceStatus,
          if (entry.voiceFailureReason != null)
            'voiceFailureReason': entry.voiceFailureReason,
          if (entry.voiceDeliveryPending) 'voiceDeliveryPending': true,
          if (entry.card != null) 'card': entry.card!.toHistoryJson(),
        },
    ];
  }

  /// 归档摘要 + 条目 → 归档信封 JSON。
  static String _encodeArchive(
    ChatSessionSummary summary,
    List<ChatHistoryEntry> entries,
  ) {
    return jsonEncode(<String, dynamic>{
      'version': chatArchiveVersion,
      'id': summary.id,
      'title': summary.title,
      'createdAt': summary.createdAt.millisecondsSinceEpoch,
      'updatedAt': summary.updatedAt.millisecondsSinceEpoch,
      'entries': _encodeEntries(entries),
    });
  }

  /// 从 `chat` 备份信封恢复活动对话（PA-3A 的应用内恢复入口调用）。
  ///
  /// 【语义】
  ///   · **整体替换**（不是合并）：恢复后本机时间线 = 备份里的那条；
  ///     备份之后在本机新产生的消息会被替换掉，设置页在恢复前提示这一点。
  ///   · 与个人记忆的对齐：个人记忆是备份里独立的 `personalMemory` 键，
  ///     由导入方同批恢复；两键同出一份备份 → `memoryDerived` 标记与
  ///     记忆条目可对上；**本方法只动对话键，不碰记忆键**；
  ///   · 清洗 + 封顶与导出**同一口径**（`sanitizeChatBackupEnvelope`）→
  ///     导出 → 恢复是**往返无损**的（上限内条目逐条一致）；
  ///   · 校验失败（损坏 / 未来版本 / 部分损坏）→ 返回 false、**不写盘**
  ///     （不拿残缺历史覆盖本机现有历史），原因留 [lastError]；
  ///   · 写盘走**同一条写链**（与追加 / 清空串行）→ 不会被在途追加写回旧时间线。
  Future<bool> restoreFromBackup(Object? envelope) async {
    final sanitized = sanitizeChatBackupEnvelope(envelope);
    if (!sanitized.ok || sanitized.envelope == null) {
      lastError = switch (sanitized.reason) {
        'futureVersion' => '备份里的对话历史版本较新——拒绝恢复',
        'partial' => '备份里的对话历史部分损坏——拒绝恢复，本机历史原样保留',
        _ => '备份里的对话历史损坏——拒绝恢复，本机历史原样保留',
      };
      return false;
    }
    final decoded = _decodeEntriesWithFault(
      (sanitized.envelope!['entries'] as List).toList(),
    );
    if (decoded.partial) {
      lastError = '备份里的对话历史部分损坏——拒绝恢复，本机历史原样保留';
      return false;
    }
    Future<bool> replaceTimeline() async {
      try {
        final ok = await _business.write(key, _encode(decoded.entries));
        lastError = ok ? null : '恢复写入失败';
        return ok;
      } on Object catch (error) {
        lastError = '$error';
        return false;
      }
    }

    if (Zone.current[_restoreKey] == true) return replaceTimeline();
    return withRestoreLock(replaceTimeline);
  }

  /// 清空全部对话历史（**只删对话那一个键**；CHAT-AC-08）。
  ///
  /// ⚠️ **走 RawStore 原子写通道**（删文件 = 原子替换；不留半份历史）。
  /// ⚠️ **与追加串行**（同一条写链）→ 不会「删完又被一条在途消息写回来」。
  /// ⚠️ **失败如实回报 false**（不假报成功）；失败原因留在 [lastError]。
  /// ⚠️ **归档不受影响**（P1-8：清空只清活动键；归档键与索引键都不动）。
  @override
  Future<bool> clear() async {
    final completer = Completer<bool>();
    _writeChain = _writeChain.then((_) async {
      try {
        final deleted = await referencedChatImages(rawStore);
        final ok = await _business.guarded(false, () async {
          if ((await rawStore.read(OutreachState.key)).state ==
              RawReadState.absent) {
            return rawStore.remove(key);
          }
          final targets = {
            key,
            OutreachState.key,
            OutreachState.cluesKey,
            StorageKeys.personalMemory,
            'cc.proactive.inbox.v1',
          };
          final snapshot = await RestoreSnapshot.snapshot(
            rawStore,
            targets: targets,
          );
          try {
            await OutreachState.eraseSources(rawStore, activeOnly: true);
            if (!await rawStore.remove(key) ||
                await snapshot.discard() != RawReadState.absent) {
              throw StateError('清空失败');
            }
            return true;
          } on Object {
            if (await snapshot.rollback(targets)) await snapshot.discard();
            rethrow;
          }
        });
        if (ok) await removeUnusedChatImages(rawStore, deleted);
        lastError = ok ? null : '清空失败';
        if (!completer.isCompleted) completer.complete(ok);
      } on Object catch (error) {
        lastError = '$error';
        if (!completer.isCompleted) completer.complete(false);
      }
    });
    return completer.future;
  }

  /// 把当前时间线归档为只读，并清空活动键（P1-8 · 多会话）。
  ///
  /// 顺序（**同一条写链**；与追加串行）：
  ///   ① 归档键写条目 → ② 索引前置摘要 → ③ 删活动键。
  /// ⚠️ 顺序取「**宁可重复、不可丢失**」：③ 失败时索引已记、活动键还在 →
  ///   同一段对话在归档列表与当前会话里各出现一次（调用方如实上报），
  ///   但**没有一条消息会丢**；反过来先删后写一旦写失败就是丢数据。
  /// ⚠️ 当前会话是空的 → 返回 null（无可归档，不是失败）。
  /// ⚠️ 活动档损坏 / 索引损坏 / 任何一步写失败 → **抛 [ToolReadException]**
  ///   （调用方如实上报；坏档留底，不删活动键）。
  @override
  Future<ChatSessionSummary?> archiveCurrent() async {
    final completer = Completer<ChatSessionSummary?>();
    _writeChain = _writeChain.then((_) async {
      try {
        final read = await _readEntriesForAppend();
        final fault = read.fault;
        if (fault != null) {
          lastError = fault == _ChatReadFault.ioError
              ? '历史档读不出来（IO 错误）——归档未完成，旧对话原样保留'
              : '历史档损坏——归档未完成，旧对话原样保留';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        final entries = read.entries;
        if (entries.isEmpty) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final id = 'a${DateTime.now().microsecondsSinceEpoch}_${_archiveSeq++}';
        final summary = ChatSessionSummary(
          id: id,
          title: deriveArchiveTitle(entries),
          createdAt: entries.first.createdAt,
          updatedAt: entries.last.createdAt,
          messageCount: entries.length,
        );
        final wrote = await _business.write(
          StorageKeys.chatArchiveKey(id),
          _encodeArchive(summary, entries),
        );
        if (!wrote) {
          lastError = '归档写入失败；旧对话原样保留';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        final index = await _readIndexForArchive();
        index.insert(0, summary);
        final indexWrote = await _business.write(
          StorageKeys.chatArchiveIndex,
          _encodeIndex(index),
        );
        if (!indexWrote) {
          lastError = '归档索引写入失败；旧对话原样保留';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        await OutreachState(rawStore)
            .sourceChange(archive: id, ids: entries.map((e) => e.id).toSet());
        final removed = await _business.remove(key);
        if (!removed) {
          lastError = '归档已保存，但当前对话没清掉；旧对话原样保留';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        lastError = null;
        if (!completer.isCompleted) completer.complete(summary);
      } on Object catch (error) {
        lastError = '$error';
        if (!completer.isCompleted) completer.completeError(error);
      }
    });
    return completer.future;
  }

  /// 列出已归档话题（**最新在前**；索引读不出来 / 损坏 → 抛错，不伪装空表）。
  @override
  Future<List<ChatSessionSummary>> listArchives() => _readIndexForArchive();

  /// 读出某次归档的全部条目（**升序；只读视图**）。
  ///
  /// ⚠️ 归档不存在 / 读不出来 / 损坏 → **抛 [ToolReadException]**；
  ///   条目部分损坏也按整份读不出来处理（不拿残缺话题冒充完整归档）。
  @override
  Future<List<ChatHistoryEntry>> loadArchive(String id) async {
    final raw = await _business.read(StorageKeys.chatArchiveKey(id));
    if (raw.state == RawReadState.absent) {
      throw const ToolReadException('这个已归档的话题找不到了。');
    }
    if (raw.state == RawReadState.ioError) {
      throw const ToolReadException('已归档的话题读不出来（IO 错误）。');
    }
    Object? decoded;
    try {
      final value = raw.value;
      decoded = value is String ? jsonDecode(value) : value;
    } on Object {
      throw const ToolReadException('已归档的话题读不出来（内容损坏）。');
    }
    if (decoded is! Map) {
      throw const ToolReadException('已归档的话题读不出来（内容损坏）。');
    }
    final version = decoded['version'];
    if (version is num && version.toInt() > chatArchiveVersion) {
      throw const ToolReadException('已归档的话题版本较新——只读保护。');
    }
    final list = decoded['entries'];
    if (list is! List) {
      throw const ToolReadException('已归档的话题读不出来（内容损坏）。');
    }
    final entries = _decodeEntriesWithFault(list);
    if (entries.partial) {
      throw const ToolReadException('已归档的话题部分损坏，读不出来（原始文件已保留）。');
    }
    return entries.entries;
  }

  /// 删除指定 [id] 的已归档话题（PA-0C-gap · Q3）。
  ///
  /// 顺序（**同一条写链** `_writeChain`；与追加 / 清空 / 归档串行）：
  ///   ① 校验该 [id] 在索引中有行（无行 → 抛 [ToolReadException]，不写索引、不删键）；
  ///   ② 从索引摘行并原子重写索引信封（`_encodeIndex` 同构；写失败 → 抛错、不删键）；
  ///   ③ 删归档键 `StorageKeys.chatArchiveKey(id)`。
  /// ⚠️ ② 成功 ③ 失败 → 如实抛 [ToolReadException]（`已从列表移除，但内容文件删除失败`），
  ///   残留键不再出现在列表中，无法从列表重删。归档备份只读索引中的话题，
  ///   不包含这类残留键，清空全部也不处理归档键。
  /// ⚠️ 绝不先删键后摘索引，避免留下「列表可点、内容已失」的悬空入口。
  @override
  Future<void> deleteArchive(
    String id, {
    String? retainExperience,
    ExperienceDeletion? experienceDecision,
  }) async {
    final completer = Completer<void>();
    _writeChain = _writeChain.then((_) async {
      try {
        final index = await _readIndexForArchive();
        final remaining = <ChatSessionSummary>[
          for (final summary in index)
            if (summary.id != id) summary,
        ];
        if (remaining.length == index.length) {
          lastError = '这个已归档的话题找不到了。';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        List<ChatHistoryEntry> deleted = [];
        if (chatImageDirectory(rawStore) != null) {
          try {
            deleted = await loadArchive(id);
          } on ToolReadException {
            /* 损坏归档仍允许删除。 */
          }
        }
        final local = await _business.read(OutreachState.key);
        if (local.state == RawReadState.ioError) {
          throw const ToolReadException('无法核对关联记忆');
        }
        if (local.state == RawReadState.present ||
            retainExperience != null ||
            experienceDecision != null) {
          await rawStore.transaction(() async {
            final latest = await rawStore.read(StorageKeys.chatArchiveIndex);
            if (!sameRaw(
              (jsonDecode(latest.value as String) as Map)['sessions'],
              [for (final s in index) s.toJson()],
            )) {
              throw const ToolReadException('归档已变化，请重新查看');
            }
            final archiveKey = StorageKeys.chatArchiveKey(id);
            final targets = {
              archiveKey,
              StorageKeys.chatArchiveIndex,
              StorageKeys.personalMemory,
              OutreachState.key,
              OutreachState.cluesKey,
              'cc.proactive.inbox.v1',
            };
            final snapshot = await RestoreSnapshot.snapshot(
              rawStore,
              targets: targets,
              archiveIds: [id],
            );
            try {
              await OutreachState.eraseSources(
                rawStore,
                archive: id,
                retain: retainExperience,
                decision: experienceDecision,
              );
              if (!await rawStore.write(
                    StorageKeys.chatArchiveIndex,
                    _encodeIndex(remaining),
                  ) ||
                  !await rawStore.remove(archiveKey)) {
                throw const ToolReadException('删除归档失败');
              }
              if (await snapshot.discard() != RawReadState.absent) {
                throw const ToolReadException('删除结果待核对');
              }
            } on Object {
              if (await snapshot.rollback(targets)) await snapshot.discard();
              rethrow;
            }
          });
          await _removeImages(deleted);
          lastError = null;
          completer.complete();
          return;
        }
        bool indexWrote;
        try {
          indexWrote = await _business.write(
            StorageKeys.chatArchiveIndex,
            _encodeIndex(remaining),
          );
        } on Object {
          indexWrote = false;
        }
        if (!indexWrote) {
          lastError = '归档索引写入失败；归档内容原样保留';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        bool removed;
        try {
          removed = await _business.remove(StorageKeys.chatArchiveKey(id));
        } on Object {
          removed = false;
        }
        if (!removed) {
          lastError = '已从列表移除，但内容文件删除失败';
          if (!completer.isCompleted) {
            completer.completeError(ToolReadException(lastError!));
          }
          return;
        }
        await _removeImages(deleted);
        lastError = null;
        if (!completer.isCompleted) completer.complete();
      } on ToolReadException catch (error) {
        lastError = error.reason;
        if (!completer.isCompleted) completer.completeError(error);
      } on Object catch (error) {
        lastError = '$error';
        if (!completer.isCompleted) {
          completer.completeError(const ToolReadException('归档列表读不出来（IO 错误）。'));
        }
      }
    });
    return completer.future;
  }

  /// 当前会话的历史统计（条数 + token 粗估；读不出来 → 抛错，不伪装 0 条）。
  @override
  Future<ChatHistoryStats> stats() async {
    final entries = await _readEntries();
    return ChatHistoryStats(
      entryCount: entries.length,
      estimatedTokens: entries.fold<int>(
        0,
        (sum, entry) => sum + estimateTokens(entry.text),
      ),
    );
  }

  /// 读归档索引（最新在前）。
  ///
  /// ⚠️ 索引不存在 = 还没有归档 → 空表（合法）；读不出来 / 损坏 / 行损坏 /
  ///   未来版本 → **抛 [ToolReadException]**（归档中止，不拿残缺索引覆盖原件）。
  Future<List<ChatSessionSummary>> _readIndexForArchive() async {
    final raw = await _business.read(StorageKeys.chatArchiveIndex);
    if (raw.state == RawReadState.absent) {
      return <ChatSessionSummary>[];
    }
    if (raw.state == RawReadState.ioError) {
      throw const ToolReadException('归档列表读不出来（IO 错误）。');
    }
    Object? decoded;
    try {
      final value = raw.value;
      decoded = value is String ? jsonDecode(value) : value;
    } on Object {
      throw const ToolReadException('归档列表读不出来（内容损坏）。');
    }
    if (decoded is! Map) {
      throw const ToolReadException('归档列表读不出来（内容损坏）。');
    }
    final version = decoded['version'];
    if (version is num && version.toInt() > chatArchiveVersion) {
      throw const ToolReadException('归档列表版本较新——只读保护。');
    }
    final list = decoded['sessions'];
    if (list is! List) {
      throw const ToolReadException('归档列表读不出来（内容损坏）。');
    }
    final out = <ChatSessionSummary>[];
    for (final item in list) {
      final summary = ChatSessionSummary.fromJson(item);
      if (summary == null) {
        throw const ToolReadException('归档列表部分损坏——已停止读取，原始文件已保留。');
      }
      out.add(summary);
    }
    return out;
  }

  /// 归档索引 → 索引信封 JSON。
  static String _encodeIndex(List<ChatSessionSummary> sessions) {
    return jsonEncode(<String, dynamic>{
      'version': chatArchiveVersion,
      'sessions': <Map<String, Object?>>[
        for (final summary in sessions) summary.toJson(),
      ],
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }
}

/// 读档失败的类别（**私有**；仅本文件使用）。
///
/// 追加路径据此**跳过落盘**（坏档留底 · C01-3）；读取路径据此如实抛错。
enum _ChatReadFault {
  /// 读不出来（IO 错误）。
  ioError,

  /// 内容损坏（JSON 解析失败 / 结构不对）。
  corrupted,

  /// 条目部分损坏：读取可恢复条目，但禁止覆盖原件。
  partial,

  /// 未来版本：只读保护，禁止降格重写。
  futureVersion,
}
