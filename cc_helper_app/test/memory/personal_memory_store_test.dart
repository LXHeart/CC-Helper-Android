import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/personal_memory_context.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/memory/personal_memory_store.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:cc_helper_app/memory/weekly_summary.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  late FakeRawStore raw;
  late StorageService service;
  late PersonalMemoryStore memories;
  setUp(() async {
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    await service.load();
    memories = service.personalMemoryStore;
  });

  Matcher fails(String code) => throwsA(
    isA<PersonalMemoryException>().having((error) => error.code, 'code', code),
  );

  test('CC-0257 主动建议不可读时只允许独立手写记忆绕过来源清理', () async {
    final manual = await memories.save(title: '地址', content: '本机输入');
    final linked = await memories.save(
      title: '学习',
      content: '加班曾影响晚间英语学习',
      source: 'conversation',
      sourceRef: 'self:english-overtime',
      experienceSource: 'm1',
    );
    raw.failReadKeys.add(OutreachState.key);
    raw.readLog.clear();
    await memories.forget(manual);
    expect(raw.readLog, isNot(contains(OutreachState.key)));
    await expectLater(memories.forget(linked), fails('readFailed'));
    expect((await memories.loadState()).items.single.id, linked.id);
    raw.failReadKeys.clear();
    final state = OutreachState(raw);
    expect(OutreachState.experiences(await state.read()), contains(linked.id));
    raw.failWriteKeys.add(OutreachState.key);
    await expectLater(memories.forget(linked), fails('saveFailed'));
    expect((await memories.loadState()).items.single.id, linked.id);
    expect(OutreachState.experiences(await state.read()), contains(linked.id));
    raw.failWriteKeys.clear();
    await memories.forget(linked);
    expect((await memories.loadState()).items, isEmpty);
    expect(OutreachState.experiences(await state.read()), isEmpty);
  });

  test('到期后允许更正和停用，只有显式选择新期限才会恢复授权', () async {
    var now = 1000;
    final store = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
      now: () => DateTime.fromMillisecondsSinceEpoch(now),
    );
    final original = await store.save(
      title: '出行',
      content: '步行',
      enabled: true,
      allowedUses: [MemoryUse.backgroundReview],
      expiresAt: 2000,
    );
    now = 2000;
    final edited = await store.save(
      id: original.id,
      expectedRevision: original.revision,
      title: original.title,
      content: '骑行',
      enabled: true,
      expiresAt: original.expiresAt,
    );
    expect(edited.expiresAt, 2000);
    expect(await store.readEnabled(), isEmpty);
    expect(await store.readEnabled(use: MemoryUse.backgroundReview), isEmpty);
    await store.setEnabled(edited, false);
    final stopped = (await store.loadState()).items.single;
    expect(stopped.enabled, isFalse);
    expect(stopped.content, '骑行');
    expect(stopped.expiresAt, 2000);
    await expectLater(store.setEnabled(stopped, true), fails('invalidExpiry'));
    await expectLater(
      store.save(title: '新条目', content: '已过期', expiresAt: now),
      fails('invalidExpiry'),
    );
    await store.save(
      id: stopped.id,
      expectedRevision: stopped.revision,
      title: stopped.title,
      content: stopped.content,
      enabled: true,
      expiresAt: 3000,
    );
    expect((await store.readEnabled()).single.expiresAt, 3000);
  });

  test(
    'memory use permissions, expiry, and privacy confirmation are enforced',
    () async {
      final policyStore = PersonalMemoryStore(
        rawStore: raw,
        queue: SerialWriteQueue(),
        gate: MaintenanceGate(),
        now: () => DateTime.fromMillisecondsSinceEpoch(1000),
      );
      await expectLater(
        policyStore.save(
          title: '私密兴趣',
          content: '摄影',
          privacy: MemoryPrivacy.private,
          allowedUses: const <MemoryUse>[MemoryUse.backgroundReview],
          expiresAt: 2000,
        ),
        fails('privateConfirmation'),
      );
      await expectLater(
        policyStore.save(
          title: '密钥',
          content: 'secret',
          privacy: MemoryPrivacy.highlyConfidential,
        ),
        fails('highlyConfidential'),
      );
      await policyStore.save(
        title: '私密兴趣',
        content: '摄影',
        enabled: true,
        privacy: MemoryPrivacy.private,
        allowedUses: const <MemoryUse>[MemoryUse.backgroundReview],
        expiresAt: 2000,
        confirmPrivate: true,
      );
      expect(
        (await policyStore.readEnabled(at: 1999)).single.content,
        '摄影',
        reason: 'ordinary conversation permission remains independent',
      );
      expect(
        (await policyStore.readEnabled(
          use: MemoryUse.backgroundReview,
          at: 1999,
        )).single.content,
        '摄影',
      );
      expect(
        await policyStore.readEnabled(
          use: MemoryUse.backgroundReview,
          at: 2000,
        ),
        isEmpty,
      );
      final stored = (await policyStore.loadState()).items.single;
      expect(stored.privacy, MemoryPrivacy.private);
      expect(stored.expiresAt, 2000);
      expect(stored.source, 'manual');
    },
  );

  test('local by default, explicit enable survives reopen; update and forget revoke old values', () async {
    await memories.save(title: '鞋码', content: '42 码');
    var item = (await memories.loadState()).items.single;
    expect(await memories.readEnabled(), isEmpty);
    expect(item.source, 'manual');
    await memories.setEnabled(item, true);
    final reopened = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    );
    item = (await reopened.readEnabled()).single;
    expect(item.content, '42 码');
    await reopened.save(
      id: item.id,
      expectedRevision: item.revision,
      title: '鞋码',
      content: '43 码',
      enabled: true,
    );
    item = (await memories.readEnabled()).single;
    expect(item.content, '43 码');
    expect(item.revision, 3);
    await memories.setEnabled(item, false);
    expect(await reopened.readEnabled(), isEmpty);
    item = (await memories.loadState()).items.single;
    await memories.forget(item);
    expect((await reopened.loadState()).items, isEmpty);
  });

  test('forget removes the record and old context reference while preserving unrelated summary', () async {
    await memories.save(title: '鞋码', content: '42-SECRET');
    final saved = (await memories.loadState()).items.single;
    await memories.setEnabled(saved, true);
    const summary = WeeklySummary(
      weekStart: '2026-12-07',
      lines: <String>['新增待办 1 项 · 完成 0 项'],
      generatedAt: 1000,
    );
    await service.weeklySummaryStore.save(summary);
    const request = LlmRequest(
      model: 'test',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '买鞋时提醒我')],
    );
    final prepared = withCurrentPersonalMemory(
      request,
      await memories.readEnabled(),
      userText: '买鞋时提醒我',
    );
    expect(
      prepared.messages.map((message) => message.content).join(),
      contains('42-SECRET'),
    );

    await memories.forget((await memories.loadState()).items.single);
    final reopened = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    );
    expect((await reopened.loadState()).items, isEmpty);
    final refreshed = await reopened.readEnabled();
    expect(
      () => withCurrentPersonalMemory(prepared, refreshed, userText: '买鞋时提醒我'),
      throwsA(isA<PersonalMemoryChanged>()),
    );
    expect(
      identical(
        withCurrentPersonalMemory(request, refreshed, userText: '买鞋时提醒我'),
        request,
      ),
      isTrue,
    );
    final summaries = await service.weeklySummaryStore.loadState();
    expect(summaries.readable, isTrue);
    expect(summaries.items.single.toText(), isNot(contains('42-SECRET')));
    expect(summaries.items.single.weekStart, summary.weekStart);
  });

  test(
    'stale editors and stale deletion cannot overwrite another saved revision',
    () async {
      await memories.save(title: '饮食偏好', content: '少辣');
      final old = (await memories.loadState()).items.single;
      await memories.save(
        id: old.id,
        expectedRevision: old.revision,
        title: old.title,
        content: '不吃辣',
      );
      await expectLater(memories.setEnabled(old, true), fails('stale'));
      await expectLater(memories.forget(old), fails('stale'));
      expect((await memories.loadState()).items.single.content, '不吃辣');
    },
  );

  test(
    'failed persistence preserves previous data and emits no success signal',
    () async {
      await memories.save(title: '鞋码', content: '42 码');
      final previous = (await memories.loadState()).items.single;
      var changed = 0;
      memories.onChanged = () => changed++;
      raw.failWriteKeys.add(StorageKeys.personalMemory);
      await expectLater(
        memories.setEnabled(previous, true),
        fails('saveFailed'),
      );
      expect(changed, 0);
      expect((await memories.loadState()).items.single.enabled, isFalse);
    },
  );

  test('corrupt, unsupported and IO failures cannot be silently replaced or exported', () async {
    for (final value in <Object>[
      'broken json',
      jsonEncode(<String, Object>{
        'version': 9,
        'items': <Object>[],
        'updatedAt': 0,
      }),
      jsonEncode(<String, Object>{
        'version': 1,
        'items': <Object>[
          <String, Object>{'id': 'bad'},
        ],
        'updatedAt': 0,
      }),
    ]) {
      raw.seed(StorageKeys.personalMemory, value);
      await expectLater(
        memories.save(title: '鞋码', content: '42 码'),
        fails('readFailed'),
      );
      await expectLater(memories.readEnabled(), fails('readFailed'));
      expect((await service.exportBackup()).reason, 'personalMemoryReadFailed');
      expect(raw.disk[StorageKeys.personalMemory], value);
    }
    raw.failReadKeys.add(StorageKeys.personalMemory);
    expect((await memories.loadState()).state, 'ioError');
    await expectLater(
      memories.save(title: '鞋码', content: '42'),
      fails('readFailed'),
    );
  });

  test(
    'same-title duplicate and app-setting names do not create divergent facts',
    () async {
      await memories.save(title: '鞋码', content: '42');
      await expectLater(
        memories.save(title: ' 鞋码 ', content: '43'),
        fails('duplicateTitle'),
      );
      await expectLater(
        memories.save(title: '体重单位', content: '斤'),
        fails('appSetting'),
      );
      expect((await memories.loadState()).items, hasLength(1));
    },
  );

  test(
    'two stores with independent queues serialize through raw transaction',
    () async {
      final second = PersonalMemoryStore(
        rawStore: raw,
        queue: SerialWriteQueue(),
        gate: MaintenanceGate(),
        now: () => DateTime(2026, 12, 5),
      );
      await Future.wait(<Future<void>>[
        memories.save(title: '鞋码', content: '42'),
        second.save(title: '饮食偏好', content: '少辣'),
      ]);
      expect(
        (await memories.loadState()).items.map((item) => item.title).toSet(),
        {'鞋码', '饮食偏好'},
      );
    },
  );

  test('blocked maintenance and outstanding clear journal block mutations and AI snapshots', () async {
    await memories.save(title: '鞋码', content: '42', enabled: true);
    service.gate.setPhase(MaintenancePhase.recoveryRequired);
    await expectLater(memories.readEnabled(), fails('busy'));
    await expectLater(memories.save(title: '偏好', content: '少辣'), fails('busy'));
    service.gate.open();
    raw.seed(StorageKeys.clearUndo, 'pending');
    await expectLater(memories.readEnabled(), fails('busy'));
    await expectLater(memories.save(title: '偏好', content: '少辣'), fails('busy'));
  });

  test('backup includes actual opt-ins; clear-all removes memories, not app preferences', () async {
    await memories.save(title: '鞋码', content: '42', enabled: true);
    await service.preferenceStore.propose(
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: '不放辣椒',
    );
    await service.preferenceStore.confirm(
      (await service.preferenceStore.loadState()).items.single,
    );
    await service.weeklySummaryStore.save(
      const WeeklySummary(
        weekStart: '2026-12-07',
        lines: <String>['新增待办 0 项 · 完成 0 项'],
        generatedAt: 1,
      ),
    );
    final json = jsonDecode((await service.exportBackup()).json!) as Map;
    // ⚠️ **P1-3**：20 键 → **21 键**（+ `ledgerBudget`）；**P1-C（PA-2B）**：21 → **22 键**（+ `scheduledTasks`）。
    expect(
      json.length,
      24,
      reason: 'PA-3A 在原 22 键上追加 crossDomainLinks 和 chat.archives',
    );
    expect((json['personalMemory']['items'] as List).single['content'], '42');
    expect((json['personalMemory']['items'] as List).single['enabled'], true);
    expect((json['preferences']['items'] as List).single['title'], '不吃辣');
    expect(
      (json['weeklySummaries']['items'] as List).single['weekStart'],
      '2026-12-07',
    );
    expect(json.containsKey('aiKey'), isFalse);
    expect((await service.clearAll()).ok, isTrue);
    expect(raw.has(StorageKeys.personalMemory), isFalse);
    expect(raw.has(StorageKeys.preferences), isFalse);
    expect(raw.has(StorageKeys.weeklySummaries), isFalse);
    expect(await memories.readEnabled(), isEmpty);
  });

  test(
    'memory-slot deletion failure rolls back the full clear transaction',
    () async {
      await memories.save(title: '鞋码', content: '42', enabled: true);
      raw.failRemoveKeys.add(StorageKeys.personalMemory);
      final result = await service.clearAll();
      expect(result.ok, isFalse);
      expect((await memories.loadState()).items.single.content, '42');
      expect(
        raw.has(StorageKeys.clearUndo),
        isFalse,
        reason: 'rollback completed',
      );
    },
  );

  test(
    'v6 recovery restores memory, v1/v2/v3/v4/v5 journal shapes stay valid',
    () async {
      await memories.save(title: '鞋码', content: '42', enabled: true);
      final before = raw.disk[StorageKeys.personalMemory]!;
      // 当前槽位表为 15 槽（journal v9）。恢复用 journal 按当前
      //   `clearSlots` 构造，版本与槽位数必须配对，否则
      //   decodeClearJournal 会判 null。
      final entries = <Map<String, Object>>[
        for (final slot in clearSlots)
          <String, Object>{
            'slot': slot.slot,
            'present': raw.has(slot.key),
            if (raw.has(slot.key)) 'value': raw.disk[slot.key]!,
          },
      ];
      final journal = <String, Object>{
        'version': kClearJournalVersion,
        'kind': 'clearAllUndo',
        'operationId': 'test-recovery',
        'createdAt': 1,
        'entries': entries,
      };
      expect(StorageService.decodeClearJournal(journal), isNotNull);
      // 旧版 journal 按各自版本的冻结槽位表解码。
      const legacyShapes = <(int, List<String>)>[
        (1, <String>['main', 'prefs', 'aiKey', 'todo', 'corrupted']),
        (
          2,
          <String>[
            'main',
            'prefs',
            'aiKey',
            'todo',
            'corrupted',
            'notes',
            'habits',
          ],
        ),
        (
          3,
          <String>[
            'main',
            'prefs',
            'aiKey',
            'todo',
            'corrupted',
            'notes',
            'habits',
            'personalMemory',
          ],
        ),
        (
          4,
          <String>[
            'main',
            'prefs',
            'aiKey',
            'todo',
            'corrupted',
            'notes',
            'habits',
            'personalMemory',
            'schedule',
          ],
        ),
        (
          5,
          <String>[
            'main',
            'prefs',
            'aiKey',
            'todo',
            'corrupted',
            'notes',
            'habits',
            'personalMemory',
            'schedule',
            'preferences',
            'weeklySummaries',
          ],
        ),
      ];
      for (final (version, slots) in legacyShapes) {
        expect(
          StorageService.decodeClearJournal(<String, Object>{
            ...journal,
            'version': version,
            'entries': <Map<String, Object>>[
              for (final slot in slots)
                <String, Object>{'slot': slot, 'present': false},
            ],
          }),
          isNotNull,
          reason: 'v$version 形状仍合法',
        );
      }
      raw.seed(StorageKeys.clearUndo, jsonEncode(journal));
      await raw.remove(StorageKeys.personalMemory);
      final queue = SerialWriteQueue();
      final reopened = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      );
      await reopened.load();
      expect(raw.disk[StorageKeys.personalMemory], before);
      expect(
        (await reopened.personalMemoryStore.readEnabled()).single.content,
        '42',
      );
    },
  );

  test('memory writes use the resolved shared service queue even without explicit queue', () async {
    final noExplicitQueue = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    );
    await noExplicitQueue.load();
    final started = Completer<void>();
    final release = Completer<void>();
    final barrier = noExplicitQueue.queue.submit(() async {
      started.complete();
      await release.future;
    });
    await started.future;
    final write = noExplicitQueue.personalMemoryStore.save(
      title: '鞋码',
      content: '42',
    );
    await Future<void>.delayed(Duration.zero);
    expect(raw.has(StorageKeys.personalMemory), isFalse);
    release.complete();
    await barrier;
    await write;
    expect(raw.has(StorageKeys.personalMemory), isTrue);
  });
}
