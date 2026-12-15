// ============================================================================
// test/chat/chat_history_append_bad_file_test.dart —— 批 10 S10-3 · C01-3
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C01-3（对话历史坏档被 append 整份重写，
//         静默丢弃损坏文件）。
//
// 【钉住的行为】
//   R1 坏档（JSON 解析失败 / 非 Map / entries 非 List / IO 读不出来）→
//      append **跳过本次落盘**：坏档文件**逐字节保留**、不发起任何写、
//      lastError 留痕、不打断对话流（不抛）；
//   R2 好档 / 无档 → append 照常追加（不回归）；
//   R3 读取路径（loadOlder）遇坏档仍**如实抛错**（不伪装空会话）；
//   R4 显式清空（clear）仍能处置坏档（键随 remove 消失）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 对话键（与 `StorageKeys.chat` 同名；测试自备字面量免耦合）。
const String chatKey = 'shelf-life-manager-v1_chat';

const String chatBackupKey = '$chatKey.corrupt-backup';

/// 一份**好的**对话信封（两条旧消息）。
String _goodEnvelope() => jsonEncode(<String, dynamic>{
  'version': 1,
  'entries': <dynamic>[
    <String, dynamic>{
      'id': 'm1',
      'role': 'user',
      'text': '记一笔午餐 35',
      'createdAt': 1700000000000,
    },
    <String, dynamic>{
      'id': 'm2',
      'role': 'agent',
      'text': '记好了。',
      'createdAt': 1700000001000,
    },
  ],
  'updatedAt': 1700000001000,
});

/// 一条新消息。
ChatHistoryEntry _newEntry() => ChatHistoryEntry(
  id: 'm3',
  role: 'user',
  text: '再记一笔晚饭 60',
  createdAt: DateTime.fromMillisecondsSinceEpoch(1700000002000),
);

/// 两条可恢复消息中混有一条字段损坏的消息。
String _partialEnvelope() {
  final envelope = jsonDecode(_goodEnvelope()) as Map<String, dynamic>;
  final entries = envelope['entries'] as List<dynamic>;
  entries.insert(1, <String, dynamic>{
    'id': 'broken',
    'role': 'user',
    'text': '损坏条目',
    'createdAt': 'not-a-timestamp',
  });
  return jsonEncode(envelope);
}

/// 只替换留底时的第二次读取，保留盘面以核验不会覆盖主历史。
class _PreserveReadStore extends FakeRawStore {
  _PreserveReadStore(this.preserveRead);

  final RawRead preserveRead;
  int _chatReads = 0;

  @override
  Future<RawRead> read(String key) async {
    if (key == chatKey) {
      _chatReads += 1;
      if (_chatReads == 2) {
        readLog.add(key);
        return preserveRead;
      }
    }
    return super.read(key);
  }
}

void main() {
  group('C01-3 · append 遇坏档不覆盖（坏档留底）', () {
    test('JSON 解析失败 → 跳过落盘：盘面逐字节保留 + 不发起写 + lastError 留痕', () async {
      final store = FakeRawStore();
      const broken = '{"version":1,"entries":[[[][]}}'; // 非法 JSON
      store.seed(chatKey, broken);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry()); // 不抛（消息已上屏，不打断对话流）

      expect(store.disk[chatKey], broken, reason: '**坏档逐字节保留**（不整份重写、不覆盖）');
      expect(
        store.writeLog,
        isNot(contains(chatKey)),
        reason: '**没写盘**（跳过本次落盘，不是「写回只剩新条目」）',
      );
      expect(history.lastError, isNotNull, reason: '失败**留痕**（排查用）');
      expect(history.lastError, contains('落盘'));
    });

    test('合法 JSON 但非 Map（裸数组）→ 同样跳过落盘', () async {
      final store = FakeRawStore();
      store.seed(chatKey, '[]');
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk[chatKey], '[]', reason: '坏档保留（不是被覆盖成新信封）');
      expect(store.writeLog, isNot(contains(chatKey)));
      expect(history.lastError, isNotNull);
    });

    test('entries 缺失 / 非 List → 同样跳过落盘', () async {
      final store = FakeRawStore();
      final broken = jsonEncode(<String, dynamic>{
        'version': 1,
        'updatedAt': 1,
      });
      store.seed(chatKey, broken);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk[chatKey], broken, reason: '坏档保留');
      expect(store.writeLog, isNot(contains(chatKey)));
      expect(history.lastError, isNotNull);
    });

    test('IO 读失败 → 跳过落盘：盘面保留 + lastError 留痕', () async {
      final store = FakeRawStore();
      final good = _goodEnvelope();
      store.seed(chatKey, good);
      store.failReadKeys.add(chatKey);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk[chatKey], good, reason: '读不出来 → **不覆盖**（不是清成空表重写）');
      expect(store.writeLog, isNot(contains(chatKey)));
      expect(history.lastError, isNotNull);
    });
  });

  group('AUDIT-REGRESSION-HISTORY-NULL-R1 · 部分损坏留底', () {
    test('部分条目损坏 → 原始字符串完整留副本，主历史仍禁止覆盖', () async {
      final store = FakeRawStore();
      final broken = _partialEnvelope();
      store.seed(chatKey, broken);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk, <String, Object>{
        chatKey: broken,
        chatBackupKey: broken,
      });
      expect(store.writeLog, <String>[chatBackupKey]);
      expect(history.lastError, contains('已保留原始文件'));
      expect(history.lastError, contains('暂不可追加'));
      await expectLater(
        history.loadOlder(),
        throwsA(isA<ToolReadException>()),
        reason: '留底不把部分损坏伪装成成功读取或静默丢弃坏条目',
      );
    });

    test('原始值为 Map → 按原始类型留副本，不只保存可恢复条目', () async {
      final store = FakeRawStore();
      final broken = jsonDecode(_partialEnvelope()) as Map<String, dynamic>;
      store.seed(chatKey, broken);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk, <String, Object>{
        chatKey: broken,
        chatBackupKey: broken,
      });
      expect(store.disk[chatBackupKey], isA<Map<String, dynamic>>());
      expect(store.writeLog, <String>[chatBackupKey]);
      expect(history.lastError, contains('已保留原始文件'));
    });

    const unavailableReads = <String, RawRead>{
      'present 但值为 null': RawRead(RawReadState.present),
      'absent': RawRead(RawReadState.absent),
      'IO 错误': RawRead(RawReadState.ioError),
    };
    for (final scenario in unavailableReads.entries) {
      test('留底重读为 ${scenario.key} → 不发起写，不伪报副本留存成功', () async {
        final store = _PreserveReadStore(scenario.value);
        final broken = _partialEnvelope();
        store.seed(chatKey, broken);
        final history = PersistedChatHistorySource(rawStore: store);

        await history.append(_newEntry());

        // 首读和留底重读均先在目录事务内核对持久恢复快照。
        expect(store.readLog, <String>[
          RestoreSnapshot.key,
          chatKey,
          RestoreSnapshot.key,
          chatKey,
        ]);
        expect(store.disk, <String, Object>{chatKey: broken});
        expect(store.writeLog, isEmpty);
        expect(history.lastError, contains('原始副本留存失败'));
        expect(history.lastError, contains('已阻止追加'));
        expect(history.lastError, isNot(contains('已保留原始文件')));
      });
    }

    test('副本写入返回 false → 如实留错；重试成功后仍只写副本', () async {
      final store = FakeRawStore();
      final broken = _partialEnvelope();
      const previousBackup = 'previous-corrupt-backup';
      store.seed(chatKey, broken);
      store.seed(chatBackupKey, previousBackup);
      store.failWriteKeys.add(chatBackupKey);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk, <String, Object>{
        chatKey: broken,
        chatBackupKey: previousBackup,
      });
      expect(store.writeLog, <String>[chatBackupKey]);
      expect(history.lastError, contains('原始副本留存失败'));
      expect(history.lastError, contains('已阻止追加'));
      expect(history.lastError, isNot(contains('已保留原始文件')));

      store.failWriteKeys.remove(chatBackupKey);
      await history.append(_newEntry());

      expect(store.disk, <String, Object>{
        chatKey: broken,
        chatBackupKey: broken,
      });
      expect(store.writeLog, <String>[chatBackupKey, chatBackupKey]);
      expect(history.lastError, contains('已保留原始文件'));
      expect(history.lastError, contains('暂不可追加'));
    });

    test('未来版本即使混有坏条目 → 保持只读，不写主历史或副本', () async {
      final store = FakeRawStore();
      final envelope = jsonDecode(_partialEnvelope()) as Map<String, dynamic>;
      envelope['version'] = chatHistoryVersion + 1;
      final original = jsonEncode(envelope);
      store.seed(chatKey, original);
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.disk, <String, Object>{chatKey: original});
      expect(store.writeLog, isEmpty);
      expect(history.lastError, contains('版本较新'));
      expect(history.lastError, contains('只读保护'));
    });
  });

  group('C01-3 · 不回归面', () {
    test('有效条目仍完整解码，最新页与向前分页保持不变', () async {
      final store = FakeRawStore();
      final envelope = jsonDecode(_goodEnvelope()) as Map<String, dynamic>;
      final entries = envelope['entries'] as List<dynamic>;
      (entries[1] as Map<String, dynamic>)['notesDerived'] = true;
      store.seed(chatKey, jsonEncode(envelope));
      final history = PersistedChatHistorySource(rawStore: store);

      final latest = await history.loadOlder(limit: 1);

      expect(latest.entries, hasLength(1));
      final agent = latest.entries.single;
      expect(agent.id, 'm2');
      expect(agent.role, 'agent');
      expect(agent.text, '记好了。');
      expect(agent.createdAt.millisecondsSinceEpoch, 1700000001000);
      expect(agent.notesDerived, isTrue);
      expect(latest.hasMore, isTrue);

      final older = await history.loadOlder(beforeId: agent.id, limit: 1);

      expect(older.entries, hasLength(1));
      final user = older.entries.single;
      expect(user.id, 'm1');
      expect(user.role, 'user');
      expect(user.text, '记一笔午餐 35');
      expect(user.createdAt.millisecondsSinceEpoch, 1700000000000);
      expect(user.notesDerived, isFalse);
      expect(older.hasMore, isFalse);
      expect(store.writeLog, isEmpty);
    });

    test('好档 → append 照常追加（原条目 + 新条目）+ lastError 清空', () async {
      final store = FakeRawStore();
      store.seed(chatKey, _goodEnvelope());
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.writeLog, contains(chatKey), reason: '好档照常落盘');
      expect(history.lastError, isNull);
      final decoded =
          jsonDecode(store.disk[chatKey]! as String) as Map<String, dynamic>;
      final ids = (decoded['entries']! as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['id'])
          .toList();
      expect(ids, <String>['m1', 'm2', 'm3'], reason: '**追加语义**不变（旧两条都在）');
    });

    test('无档（absent）→ append 正常首写（不因修复受影响）', () async {
      final store = FakeRawStore();
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());

      expect(store.has(chatKey), isTrue);
      expect(history.lastError, isNull);
    });

    test('坏档 → loadOlder 仍如实抛错（读取路径不伪装空会话）', () async {
      final store = FakeRawStore();
      store.seed(chatKey, 'not-json');
      final history = PersistedChatHistorySource(rawStore: store);

      await expectLater(
        history.loadOlder(),
        throwsA(isA<ToolReadException>()),
        reason: '读取路径**如实报错**（设计规范 §2.7：不显示为空会话）',
      );
    });

    test('坏档 + append 跳过落盘后 → 显式清空仍能处置坏档（键随 remove 消失）', () async {
      final store = FakeRawStore();
      store.seed(chatKey, 'not-json');
      final history = PersistedChatHistorySource(rawStore: store);

      await history.append(_newEntry());
      expect(store.has(chatKey), isTrue, reason: '坏档在（留底）');

      expect(await history.clear(), isTrue, reason: '清空**不受坏档影响**');
      expect(store.has(chatKey), isFalse, reason: '**显式动作处置坏档**（键消失）');
    });
  });
}
