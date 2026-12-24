// ============================================================================
// test/agent/chat_history_attachment_test.dart —— 会话历史里的**附件元数据**
// ----------------------------------------------------------------------------
// 依据：契约「多附件（9 图 + 3 文件）」Dart 设计第 6 条
//       「lib/agent/chat_history.dart 的持久化向后兼容：旧数据缺字段读成空，
//         新数据多出的字段不影响旧版本读取」
//       + 测试条目「ChatController 与历史持久化的附件用例」。
//
// 【覆盖】
//   H1 旧信封没有附件字段 → 读成空列表，条目照常恢复；
//   H2 带附件的条目写出 `attachments`（只有元数据），读回与写入逐字段一致；
//   H3 不带附件的条目信封**同形**（没有 `attachments` 键）；
//   H4 附件字段坏了（字符串 / 数字 / 布尔 / 列表里的非对象）→ 条目照常恢复、
//      读成空、**不算损坏**（之后的追加不被阻止）；
//   H5 新数据多出的字段不影响旧版本读取（旧读侧只认自己的键，值不变）。
//   H6 旧版单个 `attachment` 读取时迁移为一项列表，新写入只写 `attachments`；
//   H7 9 图 + 3 文件元数据整组往返，不含 base64。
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

const ChatAttachment _image = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'IMG_1.jpg',
  bytes: 1536 * 1024,
  path: '/cache/attachments/IMG_1.jpg',
  width: 1568,
  height: 1176,
);

const ChatAttachment _text = ChatAttachment(
  kind: AttachmentKind.text,
  name: 'notes.md',
  bytes: 512,
  path: '/cache/attachments/notes.txt',
);

/// 一条不带附件的旧消息（信封里没有附件键）。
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

ChatHistoryEntry _entry(
  String id, {
  List<Map<String, Object?>> attachments = const <Map<String, Object?>>[],
}) {
  return ChatHistoryEntry(
    id: id,
    role: 'user',
    text: '看看这份',
    createdAt: DateTime.fromMillisecondsSinceEpoch(1700000002000),
    attachments: attachments,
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

  test('旧信封没有附件字段 → 读成空列表，条目照常恢复', () async {
    store.seed(chatKey, _envelope(<Object?>[_plain('m1'), _plain('m2')]));

    final page = await source.loadOlder();

    expect(page.entries, hasLength(2));
    expect(
      page.entries.every((ChatHistoryEntry e) => e.attachments.isEmpty),
      isTrue,
    );
    expect(page.entries.first.text, '记一笔午餐 35');
  });

  test('带附件的条目写出 attachments（只有元数据），读回逐字段一致', () async {
    final attachments = <Map<String, Object?>>[_pdf.toJson(), _text.toJson()];
    await source.append(_entry('m1', attachments: attachments));

    final written = _diskEntries(store).single as Map;
    expect(written['attachments'], attachments);
    expect(written.containsKey('attachment'), isFalse);
    expect(
      jsonEncode(written),
      isNot(contains('base64')),
      reason: '信封里只有元数据，没有图片数据',
    );

    final page = await source.loadOlder();
    expect(page.entries.single.attachments, attachments);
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

  test('不带附件的条目信封同形（没有 attachments 键）', () async {
    await source.append(_entry('m1'));

    final written = _diskEntries(store).single as Map;
    expect(
      written.keys,
      orderedEquals(<String>['id', 'role', 'text', 'createdAt']),
    );
    expect(
      (await source.loadOlder()).entries.single.attachments,
      isEmpty,
    );
  });

  test('旧 attachment 字段坏了 → 条目照常恢复、读成空、不算损坏', () async {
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
      expect(
        page.entries.single.attachments,
        isEmpty,
        reason: '坏字段：$bad',
      );

      // 不算损坏 → 之后的追加照常落盘，不被阻止。
      await source.append(_entry('m2'));
      expect(source.lastError, isNull, reason: '坏字段：$bad');
      expect(_diskEntries(store), hasLength(2), reason: '坏字段：$bad');
    }
  });

  test('attachments 字段坏了 → 非列表回落旧字段，列表里的非对象被忽略', () async {
    // 非列表的坏 attachments 与旧字段并存：仍迁移旧字段。
    store.seed(
      chatKey,
      _envelope(<Object?>[
        <String, Object?>{
          ..._plain('m1'),
          'attachments': 'oops',
          'attachment': _pdf.toJson(),
        },
      ]),
    );
    final fallback = (await source.loadOlder()).entries.single;
    expect(fallback.attachments, <Map<String, Object?>>[_pdf.toJson()]);

    // attachments 是列表时以其为准；非对象项被忽略，不再回看旧字段。
    store.seed(
      chatKey,
      _envelope(<Object?>[
        <String, Object?>{
          ..._plain('m2'),
          'attachments': <Object?>['bad', 42, true, _text.toJson()],
          'attachment': _pdf.toJson(),
        },
      ]),
    );
    final listWins = (await source.loadOlder()).entries.single;
    expect(listWins.attachments, <Map<String, Object?>>[_text.toJson()]);
  });

  test('旧版单个 attachment 读取时迁移为一项列表，新写入只写 attachments', () async {
    store.seed(
      chatKey,
      _envelope(<Object?>[
        <String, Object?>{..._plain('legacy'), 'attachment': _pdf.toJson()},
      ]),
    );

    final restored = (await source.loadOlder()).entries.single;
    expect(restored.attachments, <Map<String, Object?>>[_pdf.toJson()]);

    await source.append(_entry('m2', attachments: restored.attachments));
    final written = _diskEntries(store).last as Map;
    expect(written['attachments'], <Object?>[_pdf.toJson()]);
    expect(written.containsKey('attachment'), isFalse);
  });

  test('9 图 + 3 文件元数据整组往返，不含 base64', () async {
    final attachments = <Map<String, Object?>>[
      for (var index = 0; index < 9; index += 1)
        _image.copyWith(name: 'IMG_$index.jpg').toJson(),
      for (var index = 0; index < 3; index += 1)
        _text.copyWith(name: 'doc_$index.md').toJson(),
    ];
    await source.append(_entry('m1', attachments: attachments));

    final page = await source.loadOlder();
    expect(page.entries.single.attachments, attachments);
    expect(page.entries.single.attachments, hasLength(12));
    expect(jsonEncode(page.entries.single.attachments), isNot(contains('base64')));
  });

  test('新数据多出的字段不影响旧版本读取（旧读侧只认自己的键）', () async {
    await source.append(
      _entry('m1', attachments: <Map<String, Object?>>[_pdf.toJson()]),
    );

    // 模拟旧版本读侧：只取它认识的键，忽略不认识的 `attachments`。
    final item = _diskEntries(store).single as Map;
    expect(item['id'], 'm1');
    expect(item['role'], 'user');
    expect(item['text'], '看看这份');
    expect(item['createdAt'], 1700000002000);
    expect(item.containsKey('attachments'), isTrue, reason: '新数据确实多出了字段');
  });

  // ── 快操作身份随历史快照保留（recordId 读当前记录，不重放动作）──────────
  test('历史快照保留 recordId 与行 id，动作不恢复', () async {
    const card = CardPayload(
      kind: CardKind.query,
      module: CardModule.todo,
      summary: '待办 · 2 条未完成',
      statusLabel: '成功',
      status: ToolStatus.ok,
      recordId: 't1',
      rows: <CardRow>[
        CardRow(title: '交周报', payload: <String, Object>{'id': 't1'}),
        CardRow(title: '买菜', payload: <String, Object>{'id': 't2'}),
      ],
      actions: <CardAction>[
        CardAction(
          id: 'undo',
          label: '撤销',
          payload: <String, Object>{'module': 'todo', 'id': 't1'},
        ),
      ],
    );
    await source.append(
      ChatHistoryEntry(
        id: 'card-quick',
        role: 'agent',
        text: '',
        createdAt: DateTime(2026, 12, 7),
        card: card.historySnapshot(),
      ),
    );

    final restored = (await source.loadOlder()).entries.single.card!;
    expect(restored.recordId, 't1');
    expect(
      restored.rows.map((item) => item.payload['id']),
      <Object?>['t1', 't2'],
      reason: '查询卡每行的记录 id 都保留',
    );
    expect(
      restored.quickRecordId,
      't1',
      reason: '历史卡仍能挂快操作（控件读当前记录，不重放历史动作）',
    );
    expect(restored.actions, isEmpty, reason: '动作不随历史恢复');
    expect(
      restored.disclosures.map((item) => item.text),
      isNot(contains(recordActionSnapshotNote)),
      reason: '新卡片的历史快照不再写入已取消的说明',
    );
  });

  test('非记录模块 / 失败 / 取消状态的卡不带快操作 recordId', () async {
    const kit = CardPayload(
      kind: CardKind.result,
      module: CardModule.kit,
      summary: '换算结果',
      statusLabel: '成功',
      status: ToolStatus.ok,
      recordId: 'K1',
      rows: <CardRow>[
        CardRow(title: '1 米', payload: <String, Object>{'id': 'K1'}),
      ],
    );
    const failed = CardPayload(
      kind: CardKind.result,
      module: CardModule.todo,
      summary: '这条没能完成',
      statusLabel: '失败',
      status: ToolStatus.failed,
      recordId: 't1',
      rows: <CardRow>[
        CardRow(title: '交周报', payload: <String, Object>{'id': 't1'}),
      ],
    );
    const cancelled = CardPayload(
      kind: CardKind.result,
      module: CardModule.todo,
      summary: '「交周报」本来就没完成',
      statusLabel: '已取消',
      status: ToolStatus.cancelled,
      recordId: 't1',
    );

    for (final card in <CardPayload>[kit, failed, cancelled]) {
      final restored = CardPayload.fromHistoryJson(card.toHistoryJson())!;
      expect(restored.recordId, isNull, reason: card.module.name);
      expect(
        restored.rows.every((row) => row.payload.isEmpty),
        isTrue,
        reason: card.module.name,
      );
      expect(restored.quickRecordId, isNull, reason: card.module.name);
    }
  });

  // ── 快操作扩到记账 / 物品 / 体重 / 笔记（用户已拍板）──────────────────────
  test('记账 / 物品 / 体重 / 笔记的历史卡保留 recordId（卡尾可挂快操作）', () async {
    const cards = <CardPayload>[
      CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已记一笔支出 · ¥35.00',
        statusLabel: '成功',
        status: ToolStatus.ok,
        recordId: 'L1',
      ),
      CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已记一件物品 · 酸奶',
        statusLabel: '成功',
        status: ToolStatus.ok,
        recordId: 'E1',
      ),
      CardPayload(
        kind: CardKind.result,
        module: CardModule.weight,
        summary: '已记一次体重 · 65.0 公斤',
        statusLabel: '成功',
        status: ToolStatus.ok,
        recordId: 'W1',
      ),
      CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已记一条笔记 · 会议纪要',
        statusLabel: '成功',
        status: ToolStatus.ok,
        recordId: 'N1',
      ),
    ];

    for (final card in cards) {
      final restored = CardPayload.fromHistoryJson(card.toHistoryJson())!;
      expect(restored.recordId, card.recordId, reason: card.module.name);
      expect(restored.quickRecordId, card.recordId, reason: card.module.name);
    }
  });

  test('生产形状（id 只在卡内动作里）的历史卡也保留 recordId', () async {
    for (final module in <CardModule>[
      CardModule.ledger,
      CardModule.expiry,
      CardModule.weight,
      CardModule.notes,
    ]) {
      final card = CardPayload(
        kind: CardKind.result,
        module: module,
        summary: '已保存',
        statusLabel: '成功',
        status: ToolStatus.ok,
        // 生产结果卡不写 recordId，记录 id 只在 view 动作的 payload 里。
        actions: <CardAction>[
          CardAction(
            id: 'view',
            label: '查看',
            payload: <String, Object>{'module': module.name, 'id': 'X1'},
          ),
        ],
      );

      final restored = CardPayload.fromHistoryJson(card.toHistoryJson())!;
      expect(restored.recordId, 'X1', reason: module.name);
      expect(restored.quickRecordId, 'X1', reason: module.name);
      expect(restored.actions, isEmpty, reason: '动作不随历史恢复');
    }
  });

  test('记账查询卡的历史快照保留每行记录 id（查询卡逐行挂快操作）', () async {
    const card = CardPayload(
      kind: CardKind.query,
      module: CardModule.ledger,
      summary: '找到 2 笔记账',
      statusLabel: '成功',
      status: ToolStatus.ok,
      rows: <CardRow>[
        CardRow(title: '午餐', payload: <String, Object>{'id': 'L1'}),
        CardRow(title: '打车', payload: <String, Object>{'id': 'L2'}),
      ],
    );

    final restored = CardPayload.fromHistoryJson(card.toHistoryJson())!;
    expect(
      restored.rows.map((row) => row.payload['id']),
      <Object?>['L1', 'L2'],
      reason: '查询卡每行的记录 id 都保留',
    );
    expect(restored.quickRecordId, isNull, reason: '本卡没有卡尾记录 id');
  });
}
