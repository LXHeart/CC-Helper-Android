// ============================================================================
// storage/chat_backup.dart —— 对话历史备份编解码（**P0-5**）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-5（二选一选 (a)：对话历史进备份）。
//
//
// · 导出在 storage 层（`StorageService.exportBackup`），恢复在 agent 层
// （`PersistedChatHistorySource.restoreFromBackup`）；两边都要同一套
// 「清洗 + 上限」口径 → 口径只写一处，本文件；
// · 本文件**只依赖 dart**（不 import agent/ 也不 import storage 的实现
// 类）→ 两边 import 它都**不产生循环依赖**（`chat_history.dart`
// import storage/；`storage_service.dart` 不能反向 import agent/）。
// · 信封版本号与 `chat_history.dart` 的 `chatHistoryVersion` 同值（= 1）；
// 两值一致由 `test/storage/chat_history_backup_test.dart` 断言，漂移即失败。
//
//
// · 备份 JSON 第 16 键 `chat` = 对话信封原样结构
// `{version, entries, updatedAt}`（`entries` 按时间**升序**，与盘上同形）；
// · 盘上没有对话键 → 导出合法**空信封**（不是缺键，与 notes/habits 同口径）。
//
//
// · 历史条目本来就只存**附件元数据**（类型 / 文件名 / 大小 / 路径 / 尺寸 /
// 页数），**不存图片数据与附件正文**（`chat/attachment.dart` 契约）；
// 导出再按白名单重洗一遍附件字段 → 即使盘上被人塞进 `data` / `base64` /
// `content` 这类键，也**进不了备份**；
// · 密钥不在对话信封里（`StorageKeys.aiKey` 是独立键、导出排除）；条目
// 文本是用户原话，**不做关键词清洗**（洗不干净还会改坏原文）；
// · 卡片快照（`card`）本来就是去可执行载荷的视觉快照
// （`CardPayload.toHistoryJson`），恢复时 `fromHistoryJson` 再验一次；
// · `voiceDeliveryPending` 是本机在途态，换机无意义 → 导出时**强制去掉**
// （恢复后读成 false）。
//
//
// · 最多 **500 条**：单条时间线、分页每次 50 条；每天聊几轮可用数月，
// 500 条覆盖正常使用，超出只留**最新**的；
// · 总计最多 **512 KiB**（UTF-8 字节）：备份走剪贴板 / 系统分享 / SAF，
// 过大在部分机型分享会失败；512 KiB 留足余量；超限丢**最旧**的；
// · 单条文本最多 **50,000 字**（runes 计）：防止一条粘贴来的巨文本把
// 全部历史顶掉；超限截断并加「……（导出时已截断）」标记；
// 50,000 个 CJK 字符约 150 KiB，单条恒小于 512 KiB 上限，
// 不会出现「一条就超总上限、整份历史被清空」的极端态。
// · 截断是**按既定上限的取舍**（不是静默丢数据）：是否截断由
// `truncated` 带回，导出结果（`StorageBackupResult.chatTruncated`）
// 与设置页文案（「最近 500 条、约 512KB 以内」）都如实写明。
//
//
// · 信封不是对象 / `entries` 不是数组 / 版本号高于当前 → 损坏，导出失败；
// · **任一条目必填字段缺失或类型不对 → 整体失败**（不静默丢条目导出
// 「看起来完整」的备份；与对话追加路径「部分损坏 → 阻止覆盖」同口径）；
// · 附件字段不合规只**丢附件**（附件是可选字段，`_decodeAttachment` 同款宽容）。
// ============================================================================

import 'dart:convert';

/// 对话备份信封版本（**必须等于** `chat_history.dart` 的 `chatHistoryVersion`）。
const int kChatBackupEnvelopeVersion = 1;

/// 备份里最多保留的对话条数（最新 N 条；见文件头「上限」）。
const int kChatBackupMaxEntries = 500;

/// 备份里对话信封 JSON 最多占用的 UTF-8 字节数（见文件头「上限」）。
const int kChatBackupMaxBytes = 512 * 1024;

/// 单条消息文本最多保留的字数（runes 计；见文件头「上限」）。
const int kChatBackupMaxTextChars = 50000;

/// 单条文本被截断时追加的标记。
const String kChatBackupTruncationMarker = '……（导出时已截断）';

/// 清洗结果。
class ChatBackupSanitizeResult {
  /// 构造清洗结果。
  const ChatBackupSanitizeResult({
    required this.ok,
    this.envelope,
    this.truncated = false,
    this.textTruncated = false,
    this.reason,
  });

  /// 是否通过（false = 损坏，调用方按「读失败 → 整体导出失败」处理）。
  final bool ok;

  /// 清洗 + 封顶后的信封（ok 时非空；`{version, entries, updatedAt}`）。
  final Map<String, dynamic>? envelope;

  /// 是否因条数 / 体积上限丢掉了旧条目（ok 时才有意义）。
  final bool truncated;

  /// 本次清洗实际缩短了保留消息的正文，原文已带相同标记时为 false。
  final bool textTruncated;

  /// 失败原因码（`corrupted` / `futureVersion` / `partial`）。
  final String? reason;
}

/// 空对话备份信封（盘上无对话键时导出此形态；不是缺键）。
Map<String, dynamic> emptyChatBackupEnvelope([int? now]) => <String, dynamic>{
  'version': kChatBackupEnvelopeVersion,
  'entries': <dynamic>[],
  'updatedAt': now ?? DateTime.now().millisecondsSinceEpoch,
};

/// 附件允许保留的字段（白名单；`data` / `base64` / `content` 等一律丢弃）。
const Set<String> _attachmentKeys = <String>{
  'kind',
  'name',
  'bytes',
  'path',
  'width',
  'height',
  'pages',
  'totalPages',
};

/// 附件单页允许保留的字段。
const Set<String> _attachmentPageKeys = <String>{'path', 'width', 'height'};

/// 清洗一份对话信封（导出与恢复共用同一口径）。
///
/// [decoded] = 盘上 `StorageKeys.chat` 解出的 JSON（或备份文件里的 `chat` 键）。
/// 返回 ok=false 时调用方不得用空信封冒充（导出整体失败 / 恢复拒绝写入）。
ChatBackupSanitizeResult sanitizeChatBackupEnvelope(
  Object? decoded, {
  bool forExport = false,
}) => _sanitizeChatEnvelope(
  decoded,
  limitEnvelopeBytes: true,
  forExport: forExport,
);

/// 单个归档话题与当前会话共用校验、条数上限与清洗规则。体积在整键上
/// 另算，不能先为一个话题裁掉部分消息来腾出空间。
ChatBackupSanitizeResult sanitizeChatArchiveEnvelope(Object? decoded) =>
    _sanitizeChatEnvelope(decoded, limitEnvelopeBytes: false);

ChatBackupSanitizeResult _sanitizeChatEnvelope(
  Object? decoded, {
  required bool limitEnvelopeBytes,
  bool forExport = false,
}) {
  if (decoded is! Map) {
    return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
  }
  final version = decoded['version'];
  if (version != null && version is! num) {
    return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
  }
  if (version is num && version.toInt() > kChatBackupEnvelopeVersion) {
    return const ChatBackupSanitizeResult(ok: false, reason: 'futureVersion');
  }
  final raw = decoded['entries'];
  if (raw is! List) {
    return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
  }
  final stamp = decoded['updatedAt'];
  final envelope = emptyChatBackupEnvelope(stamp is num ? stamp.toInt() : null);
  final kept = <_Json>[];
  final encoder = JsonUtf8Encoder();
  final countBytes = limitEnvelopeBytes && raw.length > 1;
  var bytes = countBytes ? encoder.convert(envelope).length : 0;
  if (countBytes && forExport) {
    // 为最长的裁剪标记留出空间，旧档恢复仍使用原上限。
    bytes += utf8
        .encode(
          ',"backupCoverage":${jsonEncode(const BackupCoverage(false, false, ChatArchiveTruncation.partial).toJson())}',
        )
        .length;
  }
  var full = false;
  var textTruncated = false;
  // 从最新一条向前取连续后缀。装满后仍校验所有旧条目的必填字段。
  for (final item in raw.reversed) {
    if (item is! Map || !_validEntry(item)) {
      return const ChatBackupSanitizeResult(ok: false, reason: 'partial');
    }
    if (item['proactiveDerived'] == true) continue;
    if (full || kept.length == kChatBackupMaxEntries) continue;
    final entry = _sanitizeEntry(item);
    if (countBytes) {
      // 空信封已包含 []，每多一条只加该条的字节和条目间的逗号。
      bytes += encoder.convert(entry).length + (kept.isEmpty ? 0 : 1);
      if (bytes > kChatBackupMaxBytes && kept.isNotEmpty) {
        full = true;
        continue;
      }
    }
    kept.add(entry);
    if (entry['text'] != item['text']) textTruncated = true;
  }
  envelope['entries'] = kept.reversed.toList();
  return ChatBackupSanitizeResult(
    ok: true,
    envelope: envelope,
    truncated: kept.length != raw.length,
    textTruncated: textTruncated,
  );
}

/// 归档话题与索引共用的版本，对应 P1-8 的 `chatArchiveVersion`。
const int kChatArchiveBackupVersion = 1;

/// 按归档索引从新到旧选取的话题数上限。
const int kChatBackupMaxArchives = 10;

/// 只记录因整个归档键的体积上限而遗漏的话题，与当前对话截断分开提示。
enum ChatArchiveTruncation {
  /// 未因体积丢弃话题。
  none,

  /// 保留了部分话题。
  partial,

  /// 连最新话题也放不下，导出空归档信封。
  all,
}

/// 导出时实际发生的裁剪。放在对话信封中，不改变备份顶层键或本机历史。
class BackupCoverage {
  /// 从同一次导出的各阶段取得。
  const BackupCoverage(this.text, this.list, this.archives);

  /// 单条正文有删节。
  final bool text;

  /// 整条历史因容量被省略。
  final bool list;

  /// 归档的保留范围。
  final ChatArchiveTruncation archives;

  /// 仅记录标记，不保存提示文字。
  Map<String, Object> toJson() => {
    'text': text,
    'list': list,
    'archives': archives.name,
  };

  /// 缺失或不认识的范围标记均按未知展示。
  static BackupCoverage? fromChat(Object? chat) {
    if (chat is! Map) return null;
    final data = chat['backupCoverage'];
    if (data is! Map || data['text'] is! bool || data['list'] is! bool) {
      return null;
    }
    final archive = ChatArchiveTruncation.values
        .where((v) => v.name == data['archives'])
        .firstOrNull;
    return archive == null
        ? null
        : BackupCoverage(data['text'] as bool, data['list'] as bool, archive);
  }
}

final _archiveId = RegExp(r'^[A-Za-z0-9_-]+$');

/// 与恢复快照相同的键后缀约束。读取动态键之前先校验来自索引的 id。
bool isChatArchiveId(Object? id) => id is String && _archiveId.hasMatch(id);

// 与 DateTime.fromMillisecondsSinceEpoch 的可表示范围一致。
bool _validArchiveTime(Object? value) =>
    value is int && value >= -8640000000000000 && value <= 8640000000000000;

/// 导出与恢复都按最终保留的非空时间线生成索引行。截掉首条消息后仍沿用原标题。
Map<String, dynamic> projectChatArchiveSummary({
  required String id,
  required String title,
  required List<Map<String, dynamic>> entries,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'createdAt': entries.first['createdAt'],
  'updatedAt': entries.last['createdAt'],
  'messageCount': entries.length,
};

typedef _Json = Map<String, dynamic>;

/// 校验索引及全部摘要，保留顺序和本机行内的扩展字段。缺席由读盘方单独处理。
Map<String, Map<String, dynamic>>? parseChatArchiveIndex(Object? index) {
  if (index is! Map ||
      index['version'] is! int ||
      index['version'] != kChatArchiveBackupVersion ||
      (index.containsKey('updatedAt') &&
          !_validArchiveTime(index['updatedAt']))) {
    return null;
  }
  final rows = index['sessions'];
  if (rows is! List) return null;
  final result = <String, _Json>{};
  for (final row in rows) {
    if (row is! Map) return null;
    final id = row['id'];
    final title = row['title'];
    final count = row['messageCount'];
    if (id is! String ||
        !isChatArchiveId(id) ||
        result.containsKey(id) ||
        title is! String ||
        title.isEmpty ||
        count is! int ||
        count < 0 ||
        !_validArchiveTime(row['createdAt']) ||
        !_validArchiveTime(row['updatedAt'])) {
      return null;
    }
    result[id] = Map<String, dynamic>.from(row);
  }
  return result;
}

final _archiveStamp = RegExp(r'^a(\d+)_(\d+)$');

/// P1-8 归档 id 编码了归档时刻和序号。消息末条时间不能代表归档时刻。
({int micros, int sequence})? parseChatArchiveStamp(String id) {
  final match = _archiveStamp.firstMatch(id);
  if (match == null) return null;
  final micros = int.tryParse(match[1]!);
  final sequence = int.tryParse(match[2]!);
  if (micros == null || sequence == null) return null;
  return (micros: micros, sequence: sequence);
}

/// 同 id 由包内条目覆盖。按归档时刻倒序，时刻未知的排在最后，平局保持原序。
List<Map<String, dynamic>> mergeChatArchiveIndex(
  List<Map<String, dynamic>> incoming,
  Map<String, Map<String, dynamic>> local,
) {
  final ids = incoming.map((row) => row['id']).toSet();
  final rows = <_Json>[
    ...incoming,
    for (final row in local.entries)
      if (!ids.contains(row.key)) row.value,
  ];
  final ordered = [
    for (final (i, row) in rows.indexed)
      (position: i, stamp: parseChatArchiveStamp(row['id'] as String)),
  ];
  ordered.sort((a, b) {
    final left = a.stamp;
    final right = b.stamp;
    if (left == null && right != null) return 1;
    if (right == null && left != null) return -1;
    if (left != null && right != null) {
      final time = right.micros.compareTo(left.micros);
      if (time != 0) return time;
      final sequence = right.sequence.compareTo(left.sequence);
      if (sequence != 0) return sequence;
    }
    return a.position.compareTo(b.position);
  });
  return [for (final item in ordered) rows[item.position]];
}

/// 先校验全部原件，再按归档时间和序号排序，最后才对正文和索引一起裁剪。
class _ArchiveCandidates {
  final summaries = <_Json>[];
  final messages = <String, List<_Json>>{};
  final shortened = <String>{};

  void add(_Json summary, ({List<_Json> entries, bool truncated}) clean) {
    final id = summary['id'] as String;
    summaries.add(summary);
    messages[id] = clean.entries;
    if (clean.truncated) shortened.add(id);
  }

  _ArchiveSelection select(int? updatedAt) {
    var kept = _ArchiveSelection(updatedAt);
    for (final row in mergeChatArchiveIndex(summaries, const {})) {
      kept = kept.including(row, messages[row['id']]!);
      if (kept.archives.length == kChatBackupMaxArchives ||
          kept.truncation != ChatArchiveTruncation.none) {
        break;
      }
    }
    return kept;
  }
}

/// 导出、恢复共用。只保留放得下的最长前缀。
class _ArchiveSelection {
  const _ArchiveSelection(
    this.updatedAt, {
    this.archives = const [],
    this.sessions = const [],
    this.truncation = ChatArchiveTruncation.none,
  });

  final int? updatedAt;
  final List<_Json> archives;
  final List<_Json> sessions;
  final ChatArchiveTruncation truncation;

  _Json get envelope => <String, dynamic>{
    'version': kChatArchiveBackupVersion,
    'archives': archives,
    'index': <String, dynamic>{
      'version': kChatArchiveBackupVersion,
      'sessions': sessions,
      if (updatedAt != null) 'updatedAt': updatedAt,
    },
  };

  _ArchiveSelection including(
    _Json summary,
    List<_Json> entries, {
    void Function(List<int> bytes)? onEncoded,
  }) {
    if (archives.length == kChatBackupMaxArchives ||
        truncation != ChatArchiveTruncation.none) {
      return this;
    }
    final next = _ArchiveSelection(
      updatedAt,
      archives: [
        ...archives,
        <String, dynamic>{
          'id': summary['id'],
          'title': summary['title'],
          'entries': entries,
          'updatedAt': summary['updatedAt'],
        },
      ],
      sessions: [...sessions, summary],
    );
    final encoded = utf8.encode(jsonEncode(next.envelope));
    onEncoded?.call(encoded);
    if (encoded.length <= kChatBackupMaxBytes) {
      return next;
    }
    return _ArchiveSelection(
      updatedAt,
      archives: archives,
      sessions: sessions,
      truncation: archives.isEmpty
          ? ChatArchiveTruncation.all
          : ChatArchiveTruncation.partial,
    );
  }
}

({List<_Json> entries, bool truncated})? _cleanArchiveEntries(
  Map<dynamic, dynamic> topic,
) {
  final raw = topic['entries'];
  if (raw is! List ||
      raw.isEmpty ||
      !_validArchiveTime(topic['updatedAt']) ||
      raw.any((e) => e is! Map || !_validArchiveTime(e['createdAt']))) {
    return null;
  }
  final cleaned = sanitizeChatArchiveEnvelope(topic);
  if (!cleaned.ok) return null;
  final entries = cleaned.envelope!['entries'] as List<_Json>;
  // 已经带标记的原文再次清洗后不变，不重复报告本次发生了文本截断。
  final truncated = cleaned.truncated || cleaned.textTruncated;
  return (entries: entries, truncated: truncated);
}

/// 读取索引引用的全部话题。索引外的文件不属于归档列表。
/// 返回 null 表示索引或话题损坏，读取异常由调用方与损坏一起转为整包失败。
Future<({Map<String, dynamic> envelope, ChatArchiveTruncation truncation})?>
buildChatArchivesBackup(
  Object? index,
  Future<Object?> Function(String id) readArchive, {
  void Function(int bytes)? onRetainedBytes,
  // 宿主测试以弱引用跟踪真实清洗数组和候选编码缓冲，不额外复制正文。
  void Function(List<Map<String, dynamic>> entries)? onCleaned,
  void Function(List<int> bytes)? onEncoded,
}) async {
  final rows = parseChatArchiveIndex(index);
  if (rows == null) return null;
  var kept = _ArchiveSelection((index as Map)['updatedAt'] as int?);
  // 先只排序索引。超出保留前缀的原件仍要逐一读取校验，不能把正文留到最后。
  for (final row in mergeChatArchiveIndex(rows.values.toList(), const {})) {
    final id = row['id'] as String;
    final topic = await readArchive(id);
    if (topic is! Map ||
        topic['version'] is! int ||
        topic['version'] != kChatArchiveBackupVersion ||
        topic['id'] != id ||
        topic['title'] is! String ||
        (topic['title'] as String).isEmpty ||
        !_validArchiveTime(topic['createdAt'])) {
      return null;
    }
    // 导出时原件少于摘要可能已缺损，先比未裁剪的原件。恢复时按 Q4 以内容为准。
    final raw = topic['entries'];
    if (raw is! List || raw.length < (row['messageCount'] as int)) return null;
    final clean = _cleanArchiveEntries(topic);
    if (clean == null) return null;
    final summary = projectChatArchiveSummary(
      id: id,
      title: row['title'] as String,
      entries: clean.entries,
    );
    onCleaned?.call(clean.entries);
    kept = kept.including(summary, clean.entries, onEncoded: onEncoded);
    onRetainedBytes?.call(utf8.encode(jsonEncode(kept.envelope)).length);
  }
  return (envelope: kept.envelope, truncation: kept.truncation);
}

/// 从索引副本开始，按话题内容补漏、纠正摘要并排除没有正文的行。
/// 只保留清洗后的数据，预检和写盘使用同一份计数与话题 id。
typedef ChatArchivesRestore = ({
  List<Map<String, dynamic>> archives,
  List<Map<String, dynamic>> sessions,
  int originalCount,
  bool indexMismatch,
  bool messagesTruncated,
});

/// 归档备份 v1 的话题不单带版本和首条时间，写入时从信封和实际条目还原。
ChatArchivesRestore? prepareChatArchivesRestore(Object? raw) {
  if (raw is! Map ||
      raw['version'] is! int ||
      raw['version'] != kChatArchiveBackupVersion) {
    return null;
  }
  final topics = raw['archives'];
  final index = raw['index'];
  final rows = parseChatArchiveIndex(index);
  if (topics is! List || rows == null) return null;
  final candidates = _ArchiveCandidates();
  final seen = <String>{};
  final copiedIds = rows.keys.iterator;
  var mismatch = rows.length != topics.length;
  for (final topic in topics) {
    if (topic is! Map) return null;
    final id = topic['id'];
    final title = topic['title'];
    if (id is! String ||
        !isChatArchiveId(id) ||
        !seen.add(id) ||
        title is! String ||
        title.isEmpty ||
        (topic.containsKey('version') &&
            (topic['version'] is! int ||
                topic['version'] != kChatArchiveBackupVersion))) {
      return null;
    }
    final clean = _cleanArchiveEntries(topic);
    if (clean == null) return null;
    // 先核对原包的摘要。导入时按 500 条上限正常裁剪，不算原包索引不一致。
    final copied = rows[id];
    final original = topic['entries'] as List<dynamic>;
    if (!copiedIds.moveNext() ||
        copiedIds.current != id ||
        copied == null ||
        copied['title'] != title ||
        copied['messageCount'] != original.length ||
        copied['createdAt'] != (original.first as Map)['createdAt'] ||
        copied['updatedAt'] != (original.last as Map)['createdAt']) {
      mismatch = true;
    }
    final summary = projectChatArchiveSummary(
      id: id,
      title: title,
      entries: clean.entries,
    );
    candidates.add(summary, clean);
  }
  final kept = candidates.select((index as Map)['updatedAt'] as int?);
  return (
    archives: kept.archives,
    sessions: kept.sessions,
    originalCount: topics.length,
    indexMismatch: mismatch,
    messagesTruncated: kept.sessions.any(
      (row) => candidates.shortened.contains(row['id']),
    ),
  );
}

bool _validEntry(Map<dynamic, dynamic> item) {
  final id = item['id'];
  final role = item['role'];
  final time = item['createdAt'];
  return id is String &&
      id.isNotEmpty &&
      role is String &&
      role.isNotEmpty &&
      item['text'] is String &&
      time is num &&
      time.isFinite &&
      time >= -8640000000000000 &&
      time <= 8640000000000000;
}

/// 仅复制备份允许的字段，排除本机在途状态及附件正文。
_Json _sanitizeEntry(Map<dynamic, dynamic> item) {
  final raw = item['attachments'];
  final attachments = raw is List
      ? raw.map(_sanitizeAttachment).whereType<_Json>().toList()
      : const <_Json>[];
  final attachment = _sanitizeAttachment(item['attachment']);
  final duration = item['voiceDurationMs'];
  final status = item['voiceStatus'];
  return <String, dynamic>{
    'id': item['id'],
    'role': item['role'],
    'text': _truncateText(item['text'] as String),
    'createdAt': (item['createdAt'] as num).toInt(),
    if (item['notesDerived'] == true) 'notesDerived': true,
    if (item['memoryDerived'] == true) 'memoryDerived': true,
    if (attachments.isNotEmpty) 'attachments': attachments,
    'attachment': ?attachment,
    if (duration is int) 'voiceDurationMs': duration.clamp(0, 60000),
    if (status == 'processing' || status == 'ready' || status == 'failed')
      'voiceStatus': status,
    if (item['voiceFailureReason'] is String)
      'voiceFailureReason': item['voiceFailureReason'],
    if (item['card'] is Map) 'card': item['card'],
  };
}

/// 码点数至多等于 UTF-16 长度。长文本只扫描到第一个超限码点。
String _truncateText(String text) {
  if (text.length <= kChatBackupMaxTextChars) return text;
  final runes = text.runes.iterator;
  for (var i = 0; i < kChatBackupMaxTextChars; i++) {
    if (!runes.moveNext()) return text;
  }
  if (!runes.moveNext()) return text;
  return text.substring(0, runes.rawIndex) + kChatBackupTruncationMarker;
}

/// 清洗附件元数据；不是对象 → 当作没带附件（与 `_decodeAttachment` 同款宽容）。
Map<String, dynamic>? _sanitizeAttachment(Object? raw) {
  if (raw is! Map) return null;
  final out = <String, dynamic>{};
  for (final key in _attachmentKeys) {
    if (!raw.containsKey(key)) continue;
    final value = raw[key];
    if (key == 'pages') {
      if (value is! List) continue;
      final pages = <Map<String, dynamic>>[];
      for (final page in value) {
        if (page is! Map) continue;
        final cleanPage = <String, dynamic>{};
        for (final pageKey in _attachmentPageKeys) {
          final pageValue = page[pageKey];
          if (pageValue is String || pageValue is num) {
            cleanPage[pageKey] = pageValue;
          }
        }
        pages.add(cleanPage);
      }
      out[key] = pages;
    } else if (value is String || value is num || value is bool) {
      out[key] = value;
    }
  }
  return out;
}
