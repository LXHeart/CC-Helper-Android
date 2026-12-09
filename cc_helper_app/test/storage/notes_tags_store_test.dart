// ============================================================================
// test/storage/notes_tags_store_test.dart —— P1-6 笔记升级：标签 / 附件摘要存储
// ----------------------------------------------------------------------------
//
// · 标签 + 附件摘要落库往返（mutate → loadState → 字段保真；导出信封同构）；
// · 旧信封（无 tags / attachmentSummary 字段）仍读为 ok，默认空标签 / 无摘要；
// · 脏标签收敛（超 3 个截断、超 10 字丢弃、非字符串丢弃、重名去重），
// 不判整库损坏；超长摘要截断到 2000 码点，不判整库损坏；
// · 身份字段仍按旧纪律判损坏（缺 id / 空正文 → corrupted）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _notesKey = 'shelf-life-manager-v1_notes';

/// 一条合法笔记（存储形态；P1-6 新字段可选）。
Map<String, dynamic> _note(
  String id, {
  String body = '正文',
  String? title,
  List<String>? tags,
  String? attachmentSummary,
}) {
  final map = <String, dynamic>{
    'id': id,
    'title': title,
    'body': body,
    'createdAt': 100,
    'updatedAt': 200,
    'source': 'manual',
  };
  if (tags != null) map['tags'] = tags;
  if (attachmentSummary != null) {
    map['attachmentSummary'] = attachmentSummary;
  }
  return map;
}

StorageService _newService(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

void main() {
  setUp(() {
    setDB(null);
  });

  group('P1-6 标签 / 附件摘要落库往返', () {
    test('mutate 写 → loadState 读：标签与摘要保真', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      final result = await service.notesStore.mutate((notes) {
        return <Note>[
          ...notes,
          const Note(
            id: 'n1',
            body: '正文',
            createdAt: 100,
            updatedAt: 200,
            source: 'manual',
            tags: <String>['购物', '冰箱'],
            attachmentSummary: '发票金额 128 元',
          ),
        ];
      });
      expect(result['ok'], isTrue);
      final r = await service.notesStore.loadState();
      expect(r.state, 'ok');
      expect(r.notes.single.tags, <String>['购物', '冰箱']);
      expect(r.notes.single.attachmentSummary, '发票金额 128 元');
      final envelope = r.envelope!;
      expect(envelope['version'], 1);
      expect((envelope['notes'] as List).single['tags'], <String>['购物', '冰箱']);
    });

    test('旧信封（无新字段）仍读为 ok，默认空标签 / 无摘要', () async {
      final store = FakeRawStore();
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[_note('n1')],
          'updatedAt': 7,
        }),
      );
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'ok');
      expect(r.notes.single.tags, isEmpty);
      expect(r.notes.single.attachmentSummary, isNull);
    });

    test('脏标签收敛：超 3 个截断、超 10 字丢弃、非字符串丢弃、重名去重', () async {
      final store = FakeRawStore();
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            <String, dynamic>{
              ..._note('n1'),
              'tags': <dynamic>[
                '购物',
                '一二三四五六七八九十一',
                123,
                '购物',
                '冰箱',
                '工作',
                '生活',
              ],
            },
          ],
          'updatedAt': 7,
        }),
      );
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'ok', reason: '标签非法只收敛，不判整库损坏');
      expect(r.notes.single.tags, <String>['购物', '冰箱', '工作']);
    });

    test('超长附件摘要截断到 2000 码点，不判整库损坏', () async {
      final store = FakeRawStore();
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[_note('n1', attachmentSummary: 'a' * 2500)],
          'updatedAt': 7,
        }),
      );
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'ok');
      expect(r.notes.single.attachmentSummary, 'a' * 2000);
    });

    test('身份字段仍判损坏：缺 id / 空正文 → corrupted', () async {
      final store = FakeRawStore();
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            _note('n1', tags: <String>['购物']),
            <String, dynamic>{'title': null, 'body': 'x'},
          ],
          'updatedAt': 7,
        }),
      );
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'corrupted');
    });
  });

  group('Note.matchesQuery 检索口径（与 notes.query 同一份）', () {
    test('多词分词 AND；标题 / 正文 / 标签 / 摘要都参与', () {
      const note = Note(
        id: 'n1',
        body: '牛奶放在冰箱上层',
        createdAt: 100,
        updatedAt: 200,
        source: 'manual',
        tags: <String>['购物'],
        attachmentSummary: '发票金额 128 元',
      );
      expect(note.matchesQuery('牛奶 冰箱'), isTrue);
      expect(note.matchesQuery('牛奶 购物'), isTrue);
      expect(note.matchesQuery('发票 购物'), isTrue);
      expect(note.matchesQuery('牛奶 酸奶'), isFalse);
      expect(note.matchesQuery(''), isTrue);
      expect(note.matchesQuery(' '), isTrue);
      expect(note.matchesKeyword(''), isTrue);
    });
  });
}
