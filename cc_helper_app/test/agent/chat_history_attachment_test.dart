// ============================================================================
// test/agent/chat_history_attachment_test.dart —— 会话历史里的**附件元数据**
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 6 条
//       「lib/agent/chat_history.dart 的持久化向后兼容：旧数据缺字段读成空，
//         新数据多出的字段不影响旧版本读取」
//       + 测试条目「ChatController 与历史持久化的附件用例」。
//
// 【覆盖】
//   H1 旧信封没有 `attachment` 字段 → 读成空（没带附件），条目照常恢复；
//   H2 带附件的条目写出 `attachment`（只有元数据），读回与写入逐字段一致；
//   H3 不带附件的条目信封**同形**（没有 `attachment` 键）；
//   H4 `attachment` 字段坏了（字符串 / 列表 / 数字 / 布尔）→ 条目照常恢复、
//      读成空、**不算损坏**（之后的追加不被阻止）；
//   H5 新数据多出的字段不影响旧版本读取（旧读侧只认自己的键，值不变）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 对话键（与 `StorageKeys.chat` 同名；测试自备字面量免耦合）。
const String chatKey = 'shelf-life-manager-v1_chat';

const ChatAttachment _pdf = ChatAttachment(
  kind: AttachmentKind.pdf,
  name: '合同.pdf',
  bytes: 245 * 1024,
  pages: <AttachmentPage>[
    AttachmentPage(path: '/cache/attachments/p0.jpg', width: 904, height: 1280),
  ],
  totalPages: 3,
);

/// 一条不带附件的旧消息（信封里没有 `attachment` 键）。
Map<String, Object?> _plain(String id) => <String, Object?>{
  'id': id,
  'role': 'user',
  'text': '记一笔午餐 35',
  'createdAt': 1700000000000,
};

/// 一份信封 JSON。
String _envelope(List<Object?> entries) {
  return jsonEncode(<String, Object?>{
    'version': 1,
    'entries': entries,
    'updatedAt': 1700000001000,
  });
}

ChatHistoryEntry _entry(String id, {Map<String, Object?>? attachment}) {
  return ChatHistoryEntry(
    id: id,
    role: 'user',
    text: '看看这份',
    createdAt: DateTime.fromMillisecondsSinceEpoch(1700000002000),
    attachment: attachment,
  );
}

/// 盘面信封的 `entries`。
List<Object?> _diskEntries(FakeRawStore store) {
  final envelope = jsonDecode(store.disk[chatKey]! as String) as Map;
  return (envelope['entries'] as List).cast<Object?>();
}

void main() {
  late FakeRawStore store;
  late PersistedChatHistorySource source;

  setUp(() {
    store = FakeRawStore();
    source = PersistedChatHistorySource(rawStore: store, key: chatKey);
  });

  test('旧信封没有 attachment 字段 → 读成空，条目照常恢复', () async {
    store.seed(chatKey, _envelope(<Object?>[_plain('m1'), _plain('m2')]));

    final page = await source.loadOlder();

    expect(page.entries, hasLength(2));
    expect(
      page.entries.every((ChatHistoryEntry e) => e.attachment == null),
      isTrue,
    );
    expect(page.entries.first.text, '记一笔午餐 35');
  });

  test('带附件的条目写出 attachment（只有元数据），读回逐字段一致', () async {
    await source.append(_entry('m1', attachment: _pdf.toJson()));

    final written = _diskEntries(store).single as Map;
    expect(written['attachment'], _pdf.toJson());
    expect(
      jsonEncode(written),
      isNot(contains('base64')),
      reason: '信封里只有元数据，没有图片数据',
    );

    final page = await source.loadOlder();
    expect(page.entries.single.attachment, _pdf.toJson());
  });

  test('卡片历史保存展示数据，但剥离动作、候选参数和待确认权限', () async {
    const card = CardPayload(
      kind: CardKind.confirm,
      module: CardModule.todo,
      summary: '',
      statusLabel: '待确认',
      status: ToolStatus.confirmPending,
      confirm: ConfirmInfo(
        confirmationId: 'secret-confirmation-id',
        question: '要删除这条待办吗？',
        scope: '只影响这一条',
        irreversible: '删除后无法恢复',
      ),
      fields: <CardField>[CardField(label: '日期', value: '今天')],
      rows: <CardRow>[
        CardRow(
          title: '待办标题',
          payload: <String, Object>{'id': 'todo-secret-id'},
        ),
      ],
      actions: <CardAction>[
        CardAction(
          id: 'confirm_accept',
          label: '确认删除',
          payload: <String, Object>{'confirmationId': 'secret-confirmation-id'},
        ),
      ],
    );
    await source.append(
      ChatHistoryEntry(
        id: 'card-1',
        role: 'agent',
        text: '',
        createdAt: DateTime(2026, 12, 6),
        card: card.historySnapshot(),
      ),
    );

    final written = _diskEntries(store).single as Map;
    final encodedCard = written['card'] as Map;
    expect(jsonEncode(encodedCard), isNot(contains('secret-confirmation-id')));
    expect(jsonEncode(encodedCard), isNot(contains('todo-secret-id')));
    final restored = (await source.loadOlder()).entries.single.card!;
    expect(restored.summary, '要删除这条待办吗？');
    expect(restored.status, ToolStatus.cancelled);
    expect(restored.statusLabel, '应用重启后已关闭');
    expect(restored.confirm, isNull);
    expect(restored.actions, isEmpty);
    expect(restored.rows.single.payload, isEmpty);
    expect(restored.fields.single.value, '今天');
    expect(restored.disclosures.map((item) => item.text), contains('只影响这一条'));
  });

  test('畸形卡片是可忽略的可选字段，消息文本仍然恢复', () async {
    final entry = <String, Object?>{..._plain('m1'), 'card': 'invalid'};
    store.seed(chatKey, _envelope(<Object?>[entry]));

    final restored = (await source.loadOlder()).entries.single;
    expect(restored.text, '记一笔午餐 35');
    expect(restored.card, isNull);
  });

  test('不带附件的条目信封同形（没有 attachment 键）', () async {
    await source.append(_entry('m1'));

    final written = _diskEntries(store).single as Map;
    expect(
      written.keys,
      orderedEquals(<String>['id', 'role', 'text', 'createdAt']),
    );
    expect((await source.loadOlder()).entries.single.attachment, isNull);
  });

  test('attachment 字段坏了 → 条目照常恢复、读成空、不算损坏', () async {
    for (final bad in <Object?>[
      'oops',
      <String>['x'],
      42,
      true,
    ]) {
      store.seed(
        chatKey,
        _envelope(<Object?>[
          {..._plain('m1'), 'attachment': bad},
        ]),
      );

      final page = await source.loadOlder();
      expect(page.entries, hasLength(1), reason: '坏字段：$bad');
      expect(page.entries.single.attachment, isNull, reason: '坏字段：$bad');

      // 不算损坏 → 之后的追加照常落盘，不被阻止。
      await source.append(_entry('m2'));
      expect(source.lastError, isNull, reason: '坏字段：$bad');
      expect(_diskEntries(store), hasLength(2), reason: '坏字段：$bad');
    }
  });

  test('新数据多出的字段不影响旧版本读取（旧读侧只认自己的键）', () async {
    await source.append(_entry('m1', attachment: _pdf.toJson()));

    // 模拟旧版本读侧：只取它认识的键，忽略不认识的 `attachment`。
    final item = _diskEntries(store).single as Map;
    expect(item['id'], 'm1');
    expect(item['role'], 'user');
    expect(item['text'], '看看这份');
    expect(item['createdAt'], 1700000002000);
    expect(item.containsKey('attachment'), isTrue, reason: '新数据确实多出了字段');
  });
}
