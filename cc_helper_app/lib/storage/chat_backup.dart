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
this.reason,
});

/// 是否通过（false = 损坏，调用方按「读失败 → 整体导出失败」处理）。
final bool ok;

/// 清洗 + 封顶后的信封（ok 时非空；`{version, entries, updatedAt}`）。
final Map<String, dynamic>? envelope;

/// 是否因条数 / 体积上限丢掉了旧条目（ok 时才有意义）。
final bool truncated;

/// 失败原因码（`corrupted` / `futureVersion` / `partial`）。
final String? reason;
}

/// 空对话备份信封（盘上无对话键时导出此形态；不是缺键）。
Map<String, dynamic> emptyChatBackupEnvelope([int? now]) =>
<String, dynamic>{
'version': kChatBackupEnvelopeVersion,
'entries': <dynamic>[],
'updatedAt':
now?? DateTime.now().millisecondsSinceEpoch,
};

/// 条目允许保留的字段（白名单；未知键一律丢弃）。
const Set<String> _entryKeys = <String>{
'id',
'role',
'text',
'createdAt',
'notesDerived',
'memoryDerived',
'attachment',
'voiceDurationMs',
'voiceStatus',
'voiceFailureReason',
'card',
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
ChatBackupSanitizeResult sanitizeChatBackupEnvelope(Object? decoded) {
if (decoded is! Map) {
return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
}
final version = decoded['version'];
if (version is num && version.toInt() > kChatBackupEnvelopeVersion) {
return const ChatBackupSanitizeResult(ok: false, reason: 'futureVersion');
}
if (version!= null && version is! num) {
return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
}
final rawEntries = decoded['entries'];
if (rawEntries is! List) {
return const ChatBackupSanitizeResult(ok: false, reason: 'corrupted');
}
final cleaned = <Map<String, dynamic>>[];
for (final item in rawEntries) {
final entry = _sanitizeEntry(item);
if (entry == null) {
// ⚠️ 任一条目损坏 → 整体失败（不静默丢条目；见文件头「失败口径」）。
return const ChatBackupSanitizeResult(ok: false, reason: 'partial');
}
cleaned.add(entry);
}
var truncated = false;
// 条数上限：只留最新的 N 条（entries 升序 → 丢头）。
var kept = cleaned;
if (kept.length > kChatBackupMaxEntries) {
kept = kept.sublist(kept.length - kChatBackupMaxEntries);
truncated = true;
}
// 体积上限：超限丢最旧的，直到装得下（单条恒小于上限，见文件头）。
while (kept.length > 1 &&
_envelopeBytes(kept, decoded['updatedAt']) > kChatBackupMaxBytes) {
kept = kept.sublist(1);
truncated = true;
}
final updatedAt = decoded['updatedAt'];
return ChatBackupSanitizeResult(
ok: true,
envelope: <String, dynamic>{
'version': kChatBackupEnvelopeVersion,
'entries': kept,
'updatedAt': updatedAt is num
? updatedAt.toInt()
: DateTime.now().millisecondsSinceEpoch,
},
truncated: truncated,
);
}

/// 清洗一条条目；必填字段缺失 / 类型不对 → 返回 null（调用方整体失败）。
Map<String, dynamic>? _sanitizeEntry(Object? item) {
if (item is! Map) return null;
final id = item['id'];
final role = item['role'];
final text = item['text'];
final createdAt = item['createdAt'];
if (id is! String ||
id.isEmpty ||
role is! String ||
role.isEmpty ||
text is! String ||
createdAt is! num) {
return null;
}
final out = <String, dynamic>{};
for (final key in _entryKeys) {
if (!item.containsKey(key)) continue;
final value = item[key];
switch (key) {
case 'id':
case 'role':
out[key] = value as String;
case 'text':
out[key] = _truncateText(value as String);
case 'createdAt':
out[key] = (value as num).toInt();
case 'notesDerived':
case 'memoryDerived':
if (value == true) out[key] = true;
case 'attachment':
final attachment = _sanitizeAttachment(value);
if (attachment!= null) out[key] = attachment;
case 'voiceDurationMs':
if (value is int) out[key] = value.clamp(0, 60000);
case 'voiceStatus':
if (value == 'processing' || value == 'ready' || value == 'failed') {
out[key] = value as String;
}
case 'voiceFailureReason':
if (value is String) out[key] = value;
case 'card':
// 卡片快照已是去载荷形态；恢复时 `fromHistoryJson` 再验一次。
if (value is Map) out[key] = value;
}
}
// ⚠️ `voiceDeliveryPending` 不进备份（本机在途态，换机无意义；见文件头）。
return out;
}

/// 单条文本截断（按 runes 计，不拆开代理对；超限加标记）。
String _truncateText(String text) {
final runes = text.runes;
if (runes.length <= kChatBackupMaxTextChars) return text;
return String.fromCharCodes(runes.take(kChatBackupMaxTextChars)) +
kChatBackupTruncationMarker;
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

/// 信封 JSON 的 UTF-8 字节数（体积上限用；只算 entries + updatedAt，不含外层键）。
int _envelopeBytes(List<Map<String, dynamic>> entries, Object? updatedAt) {
return utf8.encode(jsonEncode(<String, dynamic>{
'version': kChatBackupEnvelopeVersion,
'entries': entries,
'updatedAt': updatedAt is num
? updatedAt.toInt()
: DateTime.now().millisecondsSinceEpoch,
})).length;
}
