// ===========================================================================
// test/storage/chat_history_backup_test.dart —— P0-5 对话历史进备份
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-5（选 (a)：对话历史进备份）。
//
//
// · 编解码口径：信封版本号与 `chatHistoryVersion` 同值；
// · 导出含对话：真实内容随备份走（`memoryDerived` 标记保留）；
// · 去图片数据、去密钥：附件白名单重洗（`data` / `base64` 进不了备份），
// 备份全文不含密钥明文；`voiceDeliveryPending` 不进备份；
// · 上限：600 条 → 最新 500 条（`chatTruncated` 为真）；
// 体积超 512 KiB → 丢最旧的；单条超 50,000 字 → 截断 + 标记；
// · 失败口径：对话损坏 / 部分损坏 / 未来版本 → 整体导出失败
// （`chatReadFailed`，不拿残缺历史冒充）；盘上无对话 → 合法空信封；
// · 恢复往返：导出 → 清空对话 → `restoreFromBackup` → 历史逐条一致，
// 个人记忆键原样不动（记忆与历史可对上）；恢复拒绝损坏备份，
// 本机历史原样保留；恢复是整体替换（备份之后的新消息被替换）。
//
// 这里验证 `PersistedChatHistorySource.restoreFromBackup` 的历史层契约。
// 设置页「导入备份恢复」复用同一入口，界面流程见 data_group_import_test.dart。
// ===========================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/chat_backup.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 造一份内存后端的存储服务。
Future<StorageService> _newService(FakeRawStore store) async {
final queue = SerialWriteQueue();
final service = StorageService(
rawStore: store,
todoStore: TodoStore(rawStore: store, queue: queue),
queue: queue,
);
await service.load();
return service;
}

/// 一份有数据的盘面（主信封 + 密钥明文哨兵）。
FakeRawStore _seededStore() {
final store = FakeRawStore();
store.seed(
'shelf-life-manager-v1',
jsonEncode(<String, dynamic>{
'schemaVersion': 5,
'threshold': 7,
'notify': true,
'dnd': false,
'analytics': true,
'continuousMode': true,
'categories': <dynamic>[],
'items': <dynamic>[],
'weights': <dynamic>[],
'ledgerEntries': <dynamic>[],
'weightSettings': <String, dynamic>{'unit': 'kg'},
'deviceId': 'd-test0001',
'lastCategory': null,
'lastShelfByCat': <String, dynamic>{},
}),
);
store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
return store;
}

/// 造一条对话条目（升序时间线用）。
Map<String, dynamic> _entry(
String id,
int createdAt, {
String role = 'user',
String text = '你好',
bool memoryDerived = false,
Map<String, dynamic>? attachment,
List<Map<String, dynamic>>? attachments,
bool voiceDeliveryPending = false,
}) {
return <String, dynamic>{
'id': id,
'role': role,
'text': text,
'createdAt': createdAt,
if (memoryDerived) 'memoryDerived': true,
'attachments': ?attachments,
'attachment': ?attachment,
if (voiceDeliveryPending) 'voiceDeliveryPending': true,
};
}

/// 把 [entries] 以对话信封形态种进盘里。
void _seedChat(FakeRawStore store, List<Map<String, dynamic>> entries) {
store.seed(
StorageKeys.chat,
jsonEncode(<String, dynamic>{
'version': 1,
'entries': entries,
'updatedAt': entries.isEmpty? 0: entries.last['createdAt'],
}),
);
}

void main() {
setUp(() {
setDB(null);
});

group('P0-5 · 编解码口径', () {
test('备份信封版本与 chatHistoryVersion 同值', () {
expect(kChatBackupEnvelopeVersion, chatHistoryVersion);
});

test('上限常量 = 500 条 / 512 KiB / 单条 50,000 字', () {
expect(kChatBackupMaxEntries, 500);
expect(kChatBackupMaxBytes, 512 * 1024);
expect(kChatBackupMaxTextChars, 50000);
});
});

group('P0-5 · 导出含对话历史', () {
test('真实内容随备份走（memoryDerived 保留；不含密钥）', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
_entry('c1', 1000, text: '牛奶什么时候过期？'),
_entry(
'c2',
2000,
role: 'agent',
text: '牛奶明天过期。',
memoryDerived: true,
),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
expect(payload.keys.length, 24, reason: '24 键（原 22 键 + crossDomainLinks + chat.archives，PA-3A）');
expect(backup.json!.contains('sk-secret'), isFalse, reason: '不含密钥');
final chat = payload['chat'] as Map<String, dynamic>;
expect(chat['version'], 1);
final entries = chat['entries'] as List<dynamic>;
expect(entries, hasLength(2));
expect((entries[0] as Map<String, dynamic>)['text'], '牛奶什么时候过期？');
expect(
(entries[1] as Map<String, dynamic>)['memoryDerived'],
isTrue,
reason: '记忆派生标记随备份走（恢复后记忆与历史可对上）',
);
expect(backup.chatTruncated, isFalse);
});

test('附件列表白名单重洗：data/base64 进不了备份；在途态不进备份', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
_entry(
'c1',
1000,
attachments: <Map<String, dynamic>>[
<String, dynamic>{
'kind': 'image',
'name': 'a.jpg',
'bytes': 123,
'path': '/cache/a.jpg',
'width': 100,
'height': 100,
'data': 'AAAA...图片数据...',
'base64': 'AAAA...图片数据...',
'content': 'AAAA...图片数据...',
},
<String, dynamic>{
'kind': 'pdf',
'name': 'b.pdf',
'bytes': 456,
'pages': <Map<String, dynamic>>[
<String, dynamic>{
'path': '/cache/p0.jpg',
'width': 904,
'height': 1280,
'data': 'AAAA...图片数据...',
},
],
'totalPages': 2,
'base64': 'AAAA...图片数据...',
},
],
voiceDeliveryPending: true,
),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
expect(backup.json!.contains('图片数据'), isFalse, reason: '去图片数据');
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final entries =
(payload['chat'] as Map<String, dynamic>)['entries'] as List<dynamic>;
final entry = entries.single as Map<String, dynamic>;
expect(entry.containsKey('attachment'), isFalse);
final attachments =
entry['attachments'] as List<dynamic>;
expect(attachments, hasLength(2));
final attachment = attachments.first as Map<String, dynamic>;
expect(attachment['kind'], 'image');
expect(attachment['name'], 'a.jpg');
expect(attachment.containsKey('data'), isFalse);
expect(attachment.containsKey('base64'), isFalse);
expect(attachment.containsKey('content'), isFalse);
final pdf = attachments.last as Map<String, dynamic>;
expect(pdf['kind'], 'pdf');
expect(pdf['totalPages'], 2);
final page = (pdf['pages'] as List<dynamic>).single as Map<String, dynamic>;
expect(page['path'], '/cache/p0.jpg');
expect(page.containsKey('data'), isFalse);
expect(entry.containsKey('voiceDeliveryPending'), isFalse);
});

test('旧版单个 attachment：备份保留清洗后的旧字段，恢复后读成一项列表', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
_entry(
'c1',
1000,
attachment: <String, dynamic>{
'kind': 'pdf',
'name': 'a.pdf',
'bytes': 123,
'pages': <Map<String, dynamic>>[
<String, dynamic>{
'path': '/cache/p0.jpg',
'width': 904,
'height': 1280,
'data': 'AAAA...图片数据...',
},
],
'totalPages': 2,
'content': 'AAAA...图片数据...',
},
),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
expect(backup.json!.contains('图片数据'), isFalse);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final chat = payload['chat'] as Map<String, dynamic>;
final exported = (chat['entries'] as List<dynamic>).single as Map<String, dynamic>;
expect(exported.containsKey('attachments'), isFalse);
final legacy = exported['attachment'] as Map<String, dynamic>;
expect(legacy['name'], 'a.pdf');
expect(legacy.containsKey('data'), isFalse);
expect(legacy.containsKey('content'), isFalse);

final restoredHistory = PersistedChatHistorySource(rawStore: FakeRawStore());
expect(await restoredHistory.restoreFromBackup(chat), isTrue);
final restored = (await restoredHistory.loadOlder()).entries.single;
expect(restored.attachments, hasLength(1));
expect(restored.attachments.single['name'], 'a.pdf');
expect(restored.attachments.single['totalPages'], 2);
expect(restored.attachments.single.containsKey('data'), isFalse);
});

test('盘上无对话键 → 合法空信封（不是缺键）', () async {
final service = await _newService(_seededStore());

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final chat = payload['chat'] as Map<String, dynamic>;
expect(chat['version'], 1);
expect(chat['entries'], isEmpty);
expect(chat['updatedAt'], isA<int>());
expect(backup.chatTruncated, isFalse);
});
});

group('P0-5 · 上限', () {
test('多字节和转义字段恰好装满 512 KiB，多一字节只移除最旧消息', () {
  final entries = [
    _entry('old', 1, text: '汉字🍎"\n'),
    _entry('latest', 2)..['card'] = {'body': ''},
  ];
  final envelope = emptyChatBackupEnvelope(2)..['entries'] = entries;
  final padding = kChatBackupMaxBytes - utf8.encode(jsonEncode(envelope)).length;
  entries.last['card'] = {'body': 'x' * padding};
  final exact = sanitizeChatBackupEnvelope(envelope);
  expect(exact.truncated, isFalse);
  expect(exact.envelope, envelope);
  entries.first['text'] = '汉字🍎"\nx';
  final over = sanitizeChatBackupEnvelope(envelope);
  expect(over.truncated, isTrue);
  expect(over.envelope!['entries'], [entries.last]);
});

test('保留的正文按码点截断，超出条数上限的旧消息仍须校验', () {
  final prefix = '🍎' * kChatBackupMaxTextChars;
  final entries = [
    for (var i = 0; i < kChatBackupMaxEntries; i++) _entry('m$i', i),
    _entry('end', kChatBackupMaxEntries, text: '$prefix尾'),
  ];
  final envelope = emptyChatBackupEnvelope(1)..['entries'] = entries;
  final result = sanitizeChatBackupEnvelope(envelope);
  expect(result.textTruncated, isTrue);
  final kept = result.envelope!['entries'] as List<dynamic>;
  expect(kept.last['text'], '$prefix$kChatBackupTruncationMarker');
  entries.last['text'] = prefix;
  entries.first['text'] = '$prefix尾';
  expect(sanitizeChatBackupEnvelope(envelope).textTruncated, isFalse);
  entries.first.remove('role');
  expect(sanitizeChatBackupEnvelope(envelope).reason, 'partial');
});

test('600 条 → 只留最新 500 条，chatTruncated 为真', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
for (var i = 0; i < 600; i++)
_entry('c$i', 1000 + i, text: '第 $i 条'),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
expect(backup.chatTruncated, isTrue);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final entries =
(payload['chat'] as Map<String, dynamic>)['entries'] as List<dynamic>;
expect(entries, hasLength(500));
expect((entries.first as Map<String, dynamic>)['id'], 'c100');
expect((entries.last as Map<String, dynamic>)['id'], 'c599');
});

test('体积超 512 KiB → 丢最旧的，留下的不超过上限', () async {
final store = _seededStore();
// 30 条 × 20,000 字 ≈ 600 KiB（CJK 三字节计）→ 必超 512 KiB。
_seedChat(store, <Map<String, dynamic>>[
for (var i = 0; i < 30; i++)
_entry('c$i', 1000 + i, text: '啊' * 20000),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
expect(backup.chatTruncated, isTrue);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final chat = payload['chat'] as Map<String, dynamic>;
expect(utf8.encode(jsonEncode(chat)).length, lessThanOrEqualTo(512 * 1024));
final entries = chat['entries'] as List<dynamic>;
expect(entries.length, lessThan(30));
expect(
(entries.last as Map<String, dynamic>)['id'],
'c29',
reason: '丢的是最旧的，最新的一定在',
);
});

test('单条超 50,000 字 → 截断 + 标记，不顶掉整份历史', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
_entry('c1', 1000, text: '短消息'),
_entry('c2', 2000, text: '啊' * 60000),
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final entries =
(payload['chat'] as Map<String, dynamic>)['entries'] as List<dynamic>;
expect(entries, hasLength(2), reason: '截断不丢条目');
final longText = (entries[1] as Map<String, dynamic>)['text'] as String;
expect(longText.endsWith(kChatBackupTruncationMarker), isTrue);
expect(
longText.runes.length,
50000 + kChatBackupTruncationMarker.runes.length,
);
});
});

group('P0-5 · 导出失败口径（全有或全无）', () {
test('对话 JSON 损坏 → 整体导出失败', () async {
final store = _seededStore();
store.seed(StorageKeys.chat, '{ 这不是合法 JSON');
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isFalse);
expect(backup.reason, 'chatReadFailed');
expect(backup.json, isNull);
});

test('对话条目部分损坏 → 整体导出失败（不静默丢条目）', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[
_entry('c1', 1000, text: '好的'),
<String, dynamic>{'id': 'c2', 'role': 'agent', 'createdAt': 2000},
]);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isFalse);
expect(backup.reason, 'chatReadFailed');
expect(backup.json, isNull);
});

test('对话信封未来版本 → 整体导出失败', () async {
final store = _seededStore();
store.seed(
StorageKeys.chat,
jsonEncode(<String, dynamic>{
'version': 99,
'entries': <dynamic>[],
'updatedAt': 0,
}),
);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isFalse);
expect(backup.reason, 'chatReadFailed');
expect(backup.json, isNull);
});

test('对话键读 IO 错误 → 整体导出失败', () async {
final store = _seededStore();
_seedChat(store, <Map<String, dynamic>>[_entry('c1', 1000)]);
store.failReadKeys.add(StorageKeys.chat);
final service = await _newService(store);

final backup = await service.exportBackup();
expect(backup.ok, isFalse);
expect(backup.reason, 'chatReadFailed');
expect(backup.json, isNull);
});
});

group('P0-5 · 恢复往返', () {
test('导出 → 清空对话 → 恢复 → 历史逐条一致，个人记忆原样不动', () async {
final store = _seededStore();
final service = await _newService(store);
final history = PersistedChatHistorySource(rawStore: store);
await history.append(
ChatHistoryEntry(
id: 'c1',
role: 'user',
text: '牛奶什么时候过期？',
createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
),
);
await history.append(
ChatHistoryEntry(
id: 'c2',
role: 'agent',
text: '牛奶明天过期。',
createdAt: DateTime.fromMillisecondsSinceEpoch(2000),
memoryDerived: true,
),
);

final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
final memoryBefore = payload['personalMemory'];
final chatEnvelope = payload['chat'];

expect(await history.clear(), isTrue);
expect(
(await history.loadOlder()).entries,
isEmpty,
reason: '清空后历史为空（恢复前状态）',
);

expect(await history.restoreFromBackup(chatEnvelope), isTrue);
final restored = await history.loadOlder();
expect(restored.entries, hasLength(2));
expect(restored.entries[0].id, 'c1');
expect(restored.entries[0].text, '牛奶什么时候过期？');
expect(restored.entries[1].id, 'c2');
expect(restored.entries[1].memoryDerived, isTrue);

// 个人记忆键原样不动（记忆与历史可对上：两键同出一份备份）。
final backupAfter = await service.exportBackup();
expect(backupAfter.ok, isTrue, reason: backupAfter.reason);
final payloadAfter =
jsonDecode(backupAfter.json!) as Map<String, dynamic>;
expect(payloadAfter['personalMemory'], memoryBefore);
});

test('恢复拒绝损坏备份，本机历史原样保留', () async {
final store = _seededStore();
final history = PersistedChatHistorySource(rawStore: store);
await history.append(
ChatHistoryEntry(
id: 'c1',
role: 'user',
text: '本机原有消息',
createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
),
);

expect(
await history.restoreFromBackup(<String, dynamic>{
'version': 99,
'entries': <dynamic>[],
'updatedAt': 0,
}),
isFalse,
reason: '未来版本拒绝恢复',
);
expect(
await history.restoreFromBackup(<String, dynamic>{
'version': 1,
'entries': <dynamic>[
<String, dynamic>{'id': 'x', 'role': 'user'},
],
'updatedAt': 0,
}),
isFalse,
reason: '部分损坏拒绝恢复',
);

final kept = await history.loadOlder();
expect(kept.entries, hasLength(1));
expect(kept.entries.single.text, '本机原有消息');
});

test('恢复是整体替换：备份之后的新消息被替换掉', () async {
final store = _seededStore();
final service = await _newService(store);
final history = PersistedChatHistorySource(rawStore: store);
await history.append(
ChatHistoryEntry(
id: 'c1',
role: 'user',
text: '备份时的消息',
createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
),
);
final backup = await service.exportBackup();
expect(backup.ok, isTrue, reason: backup.reason);
final chatEnvelope =
(jsonDecode(backup.json!) as Map<String, dynamic>)['chat'];

await history.append(
ChatHistoryEntry(
id: 'c2',
role: 'user',
text: '备份之后的新消息',
createdAt: DateTime.fromMillisecondsSinceEpoch(2000),
),
);
expect((await history.loadOlder()).entries, hasLength(2));

expect(await history.restoreFromBackup(chatEnvelope), isTrue);
final restored = await history.loadOlder();
expect(restored.entries, hasLength(1));
expect(restored.entries.single.id, 'c1');
});
});
}
