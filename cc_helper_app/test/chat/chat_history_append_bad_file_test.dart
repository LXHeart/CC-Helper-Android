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
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 对话键（与 `StorageKeys.chat` 同名；测试自备字面量免耦合）。
const String chatKey = 'shelf-life-manager-v1_chat';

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

  group('C01-3 · 不回归面', () {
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
