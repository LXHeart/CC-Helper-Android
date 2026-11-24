// ============================================================================
// test/agent/briefing_persisted_test.dart —— 简报**生产链**损坏块（PRO-AC-10）
// ----------------------------------------------------------------------------
// 依据：批 6 fix-attempt-1 · **D-B6-01**（正确审 P1-3 的闭合要求）
//       + docs/android/requirements/proactive.md PRO-AC-10（损坏块**如实标读取失败**）
//       + docs/requirements/project/prd.md F9.5（数字**不伪装为 0**）
//
// 【为什么要有这条】
//   原先的失败用例用的是**手写 fake 仓储**（抛 ToolReadException）——生产链上
//   `PersistedRepositoryBase.listOf()` 对损坏结构**静默返回空列表** → 简报把
//   损坏块渲染成「0」（**正是 PRO-AC-10 禁止的伪装为 0**）。
//   → 本文件走**真实持久化仓储链**：`FakeRawStore` 推损坏信封 → `StorageService`
//     装载（记录 `moduleErrors` / 降级 `readState`）→ `PersistedLedgerRepository`
//     → `LocalBriefingBuilder` → 断言「读取失败」。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 频控存储（**内存**；本文件只关心数据块口径）。
class _MemoryFrequency implements BriefingFrequency {
  @override
  Future<bool> alreadySent(String dateKey) async => false;

  @override
  Future<void> markSent(String dateKey) async {}
}

/// 造一份内存后端的存储会话，并**装载**。
Future<StorageSession> _session(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 造一份**账目集合损坏**的主信封（`ledgerEntries` 不是列表）。
String _brokenLedgerEnvelope() {
  return jsonEncode(<String, dynamic>{
    'schemaVersion': 5,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'items': <dynamic>[],
    'categories': <dynamic>[],
    'ledgerEntries': <String, dynamic>{'坏掉的': '不是列表'},
    'weights': <dynamic>[],
  });
}

void main() {
  test('账目集合损坏 → 简报记账块「**读取失败**」（**不是 0**）', () async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, _brokenLedgerEnvelope());
    final session = await _session(store);

    // 装载后：模块级错误被记录（`invalidCollection`）。
    expect(
      session.service.moduleErrors['ledgerEntries'],
      'invalidCollection',
      reason: '装载层已如实记录模块级损坏',
    );

    final services = buildPersistedToolServices(session: session);
    final builder = LocalBriefingBuilder(
      services: services,
      frequency: _MemoryFrequency(),
    );
    final briefing = await builder.build();

    final ledger = briefing.items[1];
    expect(ledger.title, '今日记账');
    expect(ledger.detail, '读取失败', reason: '**不伪装为 0**（PRO-AC-10）');
    expect(ledger.state, BriefingBlockState.failed);
    // 其余块**照常**（块间隔离）。
    expect(briefing.items[0].state, BriefingBlockState.ok);
    expect(briefing.items[2].state, BriefingBlockState.ok);
    expect(briefing.items[3].state, BriefingBlockState.ok);
  });

  test('整信封损坏 → 主信封三块如实标「读取失败」（**待办独立信封**照常）', () async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, '这不是 JSON');
    final session = await _session(store);

    expect(
      session.service.readState,
      'corrupted',
      reason: '装载层如实判损坏（不静默清空）',
    );

    final services = buildPersistedToolServices(session: session);
    final builder = LocalBriefingBuilder(
      services: services,
      frequency: _MemoryFrequency(),
    );
    final briefing = await builder.build();

    // 主信封派生的三块（物品 / 记账 / 体重）→ 如实标失败。
    for (final index in <int>[0, 1, 3]) {
      final item = briefing.items[index];
      expect(item.detail, '读取失败', reason: '${item.title} 块如实标失败');
      expect(item.state, BriefingBlockState.failed);
    }
    // 待办走**独立信封** → 没坏 → 照常（块间隔离，不牵连）。
    expect(briefing.items[2].state, BriefingBlockState.ok);
    expect(briefing.items[2].detail, '今日到期 0 项 · 已逾期 0 项');
  });

  test('仓储读路径**直接**抛 ToolReadException（工具层可如实出失败卡）', () async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, _brokenLedgerEnvelope());
    final session = await _session(store);
    final services = buildPersistedToolServices(session: session);

    Object? caught;
    try {
      await services.ledger.list(dateKey: '2026-11-23');
    } on Object catch (error) {
      caught = error;
    }
    expect(caught, isA<ToolReadException>(), reason: '读不出来 → 如实抛');
  });
}
