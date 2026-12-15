import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cross_domain.dart';
import 'package:cc_helper_app/agent/data_repositories.dart'
    show ToolReadException;
import 'package:cc_helper_app/agent/domain_models.dart' show ExpiryRecord;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show buildPersistedToolServices;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

CrossDomainLink _link(int id, CrossDomainLinkStatus status) => CrossDomainLink(
  id: 'cd-expiry_todo-item$id-2030-01-02',
  rule: CrossDomainRule.expiryTodo,
  status: status,
  sourceId: 'item$id',
  sourceName: '测试物品$id',
  detail: '测试到期信息',
  dateKey: '2030-01-01',
  createdAtMs: id + 1,
  sourceDate: '2030-01-02',
  targetTodoId: status == CrossDomainLinkStatus.confirmed ? 'todo$id' : null,
  decidedAtMs: status == CrossDomainLinkStatus.suggested ? null : id + 2,
);

List<Map<String, dynamic>> _rows(Iterable<CrossDomainLink> links) =>
    links.map((link) => link.toJson()).toList();

String _backup(Object? rows) => jsonEncode(<String, dynamic>{
  'schemaVersion': 5,
  'threshold': 15,
  'notes': <String, dynamic>{
    'version': 1,
    'notes': <dynamic>[],
    'updatedAt': 9,
  },
  'crossDomainLinks': rows,
});

Map<String, dynamic> _todoEnvelope(String id) => <String, dynamic>{
  ...TodoStore.emptyEnvelope(),
  'tasks': <dynamic>[
    <String, dynamic>{
      'id': id,
      'title': '原有待办',
      'createdAt': 1,
      'dueISO': '2029-12-31',
    },
  ],
  'updatedAt': 2,
};

// 模拟底层返回成功但主信封里存的状态与提交值不一致。只篡改一次，允许快照回滚。
class _WrongStatusStore extends FakeRawStore {
  bool replaceStatus = false;

  @override
  Future<bool> write(String key, Object value) {
    if (replaceStatus && key == StorageKeys.main) {
      final db = jsonDecode(value as String) as Map<String, dynamic>;
      final rows = db['crossDomainLinks'] as List<dynamic>;
      if (rows.isNotEmpty) {
        replaceStatus = false;
        (rows.first as Map<String, dynamic>)['status'] = 'dismissed';
        return super.write(key, jsonEncode(db));
      }
    }
    return super.write(key, value);
  }
}

void main() {
  late _WrongStatusStore raw;
  late StorageSession session;
  late DataOps ops;

  Future<void> seed(List<CrossDomainLink> local) async {
    raw = _WrongStatusStore();
    raw.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        ...coreDefaults(),
        'deviceId': 'local-test',
        'threshold': 7,
        'crossDomainLinks': _rows(local),
      }),
    );
    raw.seed(
      StorageKeys.prefsShadow,
      jsonEncode(<String, dynamic>{'threshold': 7}),
    );
    raw.seed(
      StorageKeys.notes,
      jsonEncode(<String, dynamic>{
        'version': 1,
        'notes': <dynamic>[
          <String, dynamic>{'id': 'old', 'body': '本机笔记'},
        ],
        'updatedAt': 1,
      }),
    );
    final queue = SerialWriteQueue();
    session = StorageSession(
      StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      ),
    );
    await session.ensureLoaded();
    ops = DataOps(
      session: session,
      keyStore: FileKeyStore(
        rawStore: raw,
        secureStore: FakeSecureSecretStore(),
      ),
      chatHistory: PersistedChatHistorySource(rawStore: raw),
    );
    raw.writeLog.clear();
    raw.removeLog.clear();
  }

  List<dynamic> saved() {
    final db = jsonDecode(
      raw.disk[StorageKeys.main]! as String,
    ) as Map<String, dynamic>;
    return db['crossDomainLinks'] as List<dynamic>;
  }

  void expectUnchanged(Map<String, Object> before) {
    expect(raw.disk.keys.toSet(), before.keys.toSet());
    for (final pair in before.entries) {
      expect(raw.disk[pair.key], pair.value, reason: pair.key);
    }
    expect(raw.writeLog, isNot(contains(StorageKeys.clearUndo)));
    expect(raw.removeLog, isNot(contains(StorageKeys.clearUndo)));
  }

  tearDown(() => setDB(null));

  group('联动记录严格解析和导出', () {
    void seedMain(Map<String, dynamic> fields) {
      raw.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          ...coreDefaults(),
          'deviceId': 'local-test',
          ...fields,
        }),
      );
    }

    Future<Map<String, dynamic>> exportPayload() async {
      final result = await session.service.exportBackup();
      expect(result.ok, isTrue, reason: result.reason);
      final payload = jsonDecode(result.json!) as Map<String, dynamic>;
      expect(payload.length, 24);
      expect(payload['crossDomainLinks'], isA<List<dynamic>>());
      return payload;
    }

    Future<void> expectRejected() async {
      final before = raw.disk;
      final result = await session.service.exportBackup();
      expect(result.ok, isFalse);
      expect(result.reason, 'crossDomainLinksReadFailed');
      expect(result.json, isNull);
      expectUnchanged(before);
      expect(raw.writeLog, isEmpty);
      expect(raw.removeLog, isEmpty);
    }

    test('字段闭集与完整行一致，严格解析拒绝额外字段，允许三个可空字段显式为 null', () {
      final full = _link(1, CrossDomainLinkStatus.confirmed).toJson();
      expect(kCrossDomainLinkFields, hasLength(11));
      expect(full.keys.toSet(), kCrossDomainLinkFields);
      final extra = <String, dynamic>{...full, 'unexpected': '额外数据'};
      expect(CrossDomainLink.fromJson(extra)?.toJson(), full);
      expect(parseCrossDomainLinksStrict(<dynamic>[extra]), isNull);
      final nullable = <String, dynamic>{
        ..._link(2, CrossDomainLinkStatus.suggested).toJson(),
        'sourceDate': null,
        'targetTodoId': null,
        'decidedAtMs': null,
      };
      final parsed = parseCrossDomainLinksStrict(<dynamic>[full, nullable])!;
      expect(parsed.keys, <String>[
        full['id'] as String,
        nullable['id'] as String,
      ]);
      expect(parsed.values.last.sourceDate, isNull);
      expect(parsed.values.last.targetTodoId, isNull);
      expect(parsed.values.last.decidedAtMs, isNull);
    });

    test('重读主信封，缺键与空数组均导出空数组，不回填本机', () async {
      await seed(<CrossDomainLink>[_link(1, CrossDomainLinkStatus.confirmed)]);
      for (final fields in <Map<String, dynamic>>[
        <String, dynamic>{},
        <String, dynamic>{'crossDomainLinks': <dynamic>[]},
      ]) {
        seedMain(fields);
        final before = raw.disk;
        expect((await exportPayload())['crossDomainLinks'], <dynamic>[]);
        expect(getDB()!.containsKey('crossDomainLinks'), fields.isNotEmpty);
        expectUnchanged(before);
      }
      expect(raw.writeLog, isEmpty);
      expect(raw.removeLog, isEmpty);
    });

    test('200 条按原数组顺序逐字段导出，保留五种状态和显式 null，不套用对话上限', () async {
      expect(PersistedCrossDomainLinkRepository.maxRecords, 200);
      const statuses = CrossDomainLinkStatus.values;
      final links = List<CrossDomainLink>.generate(
        200,
        (i) => _link(i, statuses[i % statuses.length]),
      );
      await seed(links);
      final rows = _rows(links);
      rows.first.addAll(<String, dynamic>{
        'sourceDate': null,
        'targetTodoId': null,
        'decidedAtMs': null,
        'detail': '测' * 180000,
      });
      expect(utf8.encode(jsonEncode(rows)).length, greaterThan(512 * 1024));
      seedMain(<String, dynamic>{'crossDomainLinks': rows});
      final before = raw.disk;
      final payload = await exportPayload();
      expect(payload['crossDomainLinks'], rows);
      expectUnchanged(before);
      expect(raw.writeLog, isEmpty);
      expect(raw.removeLog, isEmpty);
    });

    test('一条非法状态被 list 跳过，直接导出仍整包失败，DataOps 返回中文原因', () async {
      await seed(<CrossDomainLink>[]);
      final good = _link(1, CrossDomainLinkStatus.suggested);
      final bad = _link(2, CrossDomainLinkStatus.dismissed).toJson()
        ..['status'] = 'unknown';
      seedMain(<String, dynamic>{
        'crossDomainLinks': <dynamic>[good.toJson(), bad],
      });
      await expectRejected();
      final repository = PersistedCrossDomainLinkRepository(session: session);
      expect((await repository.list()).single.toJson(), good.toJson());
      final outcome = await ops.exportBackup();
      expect(outcome.ok, isFalse);
      expect(outcome.json, isNull);
      expect(outcome.reason, '联动记录读取失败或超过 200 条，导出没完成。');
    });

    test('显式 null、非数组、坏行、重复 id、额外字段和会丢失信息的时间均拒绝导出', () async {
      await seed(<CrossDomainLink>[]);
      final good = _link(1, CrossDomainLinkStatus.suggested).toJson();
      final other = _link(2, CrossDomainLinkStatus.confirmed).toJson();
      for (final rawLinks in <Object?>[
        null,
        good,
        <dynamic>[good, null],
        <dynamic>[good, good],
        for (final field in <String, Object>{
          'rule': 'unknown',
          'status': 5,
          'sourceId': '',
          'createdAtMs': 1.5,
          'decidedAtMs': 'bad',
          'targetTodoId': false,
          'sourceDate': 7,
          'unexpected': '额外数据',
        }.entries)
          <dynamic>[
            good,
            <String, dynamic>{...other, field.key: field.value},
          ],
      ]) {
        seedMain(<String, dynamic>{'crossDomainLinks': rawLinks});
        await expectRejected();
      }
    });

    test('达到 200 条后仓储仍可裁掉已决项，导出与仓储实际留存一致', () async {
      final pending = List<CrossDomainLink>.generate(
        199,
        (i) => _link(i + 1, CrossDomainLinkStatus.suggested),
      );
      await seed(<CrossDomainLink>[
        _link(0, CrossDomainLinkStatus.dismissed),
        ...pending,
      ]);
      final repository = PersistedCrossDomainLinkRepository(session: session);
      final added = _link(200, CrossDomainLinkStatus.suggested);
      await repository.save(added);
      final expected = _rows(<CrossDomainLink>[...pending, added]);
      expect(saved(), expected);
      expect((await exportPayload())['crossDomainLinks'], expected);
    });

    for (final tied in [false, true]) {
      test('真实 save 超限只移除最旧的已决 id，时间并列 $tied 时按首次写入顺序', () async {
        await seed([]);
        final repository = PersistedCrossDomainLinkRepository(session: session);
        final oldest = _link(0, CrossDomainLinkStatus.dismissed);
        final later = CrossDomainLink.fromJson({
          ..._link(1, CrossDomainLinkStatus.confirmed).toJson(),
          if (tied) 'createdAtMs': oldest.createdAtMs,
        })!;
        final pending = [
          for (var i = 2; i <= 200; i++)
            _link(i, CrossDomainLinkStatus.suggested),
        ];
        for (final row in [oldest, later, ...pending.take(198)]) {
          await repository.save(row);
        }
        expect(saved(), _rows([oldest, later, ...pending.take(198)]));
        await repository.save(pending.last);
        final expected = [later, ...pending];
        expect(saved(), _rows(expected));
        expect(
          (await repository.list()).map((e) => e.id),
          unorderedEquals(expected.map((e) => e.id)),
        );
        expect(await repository.find(oldest.id), isNull);
        expect((await exportPayload())['crossDomainLinks'], _rows(expected));
      });
    }

    test('仓储允许 201 条全待确认，导出整包拒绝且不裁掉任何一条', () async {
      final pending = List<CrossDomainLink>.generate(
        200,
        (i) => _link(i, CrossDomainLinkStatus.suggested),
      );
      await seed(pending);
      final repository = PersistedCrossDomainLinkRepository(session: session);
      final added = _link(200, CrossDomainLinkStatus.suggested);
      await repository.save(added);
      expect(saved(), _rows(<CrossDomainLink>[...pending, added]));
      raw.writeLog.clear();
      raw.removeLog.clear();
      await expectRejected();
      expect(await repository.list(), hasLength(201));
    });
  });

  test('Q9 清空全部随主信封清除联动记录，随后导出空数组', () async {
    await seed(<CrossDomainLink>[]);
    final repository = PersistedCrossDomainLinkRepository(session: session);
    final links = [
      _link(1, CrossDomainLinkStatus.suggested),
      _link(2, CrossDomainLinkStatus.confirmed),
    ];
    for (final link in links) {
      await repository.save(link);
    }
    expect(saved(), _rows(links));
    expect(_rows(await repository.list()), unorderedEquals(_rows(links)));

    final cleared = await ops.clearAll();
    expect(cleared.ok, isTrue, reason: cleared.reason);
    expect(raw.has(StorageKeys.main), isFalse);
    expect(await repository.list(), isEmpty);

    final exported = await ops.exportBackup();
    expect(exported.ok, isTrue, reason: exported.reason);
    final payload = jsonDecode(exported.json!) as Map<String, dynamic>;
    expect(payload['crossDomainLinks'], <dynamic>[]);
  });

  group('DataOps 联动恢复', () {
    test('五种状态整包往返，同 id 覆盖，已确认记录只引用待办键恢复的原任务', () async {
      final links = <CrossDomainLink>[
        _link(1, CrossDomainLinkStatus.suggested),
        _link(2, CrossDomainLinkStatus.confirmed),
        _link(3, CrossDomainLinkStatus.dismissed),
        _link(4, CrossDomainLinkStatus.undone),
        const CrossDomainLink(
          id: 'cd-overdue_briefing-overdue-2030-01-01',
          rule: CrossDomainRule.overdueBriefing,
          status: CrossDomainLinkStatus.noted,
          sourceId: 'overdue',
          sourceName: '逾期待办',
          detail: '已逾期 1 项',
          dateKey: '2030-01-01',
          sourceDate: '2030-01-01',
          createdAtMs: 10,
        ),
      ];
      await seed(links);
      raw.seed(StorageKeys.todo, jsonEncode(_todoEnvelope('todo2')));
      final source = await ops.exportBackup();
      expect(source.ok, isTrue, reason: source.reason);
      final json = source.json!;
      final payload = jsonDecode(json) as Map<String, dynamic>;
      final rows = (payload['crossDomainLinks'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(rows, _rows(links));
      expect(rows.map((row) => row['status']), [
        'suggested',
        'confirmed',
        'dismissed',
        'undone',
        'noted',
      ]);

      // 目标库同 id 是旧状态，另有一条独有记录。整包保持原样，包含活动对话键。
      final keep = _link(9, CrossDomainLinkStatus.dismissed);
      await seed(<CrossDomainLink>[
        _link(2, CrossDomainLinkStatus.suggested),
        keep,
      ]);
      raw.seed(StorageKeys.todo, jsonEncode(_todoEnvelope('local')));
      final repository = PersistedCrossDomainLinkRepository(session: session);
      final expected = <String, dynamic>{
        for (final link in [...links, keep]) link.id: link.toJson(),
      };
      final preview = await ops.inspectBackupJson(json);
      expect(preview.ok, isTrue, reason: preview.reason);
      expect(preview.entries['crossDomainLinks']!.count, 5);
      expect(raw.writeLog, isEmpty);
      for (var i = 0; i < 2; i++) {
        raw.writeLog.clear();
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.entries['crossDomainLinks']!.count, 5);
        expect(result.entries['todo']!.count, 1);
        expect(
          raw.writeLog.where((key) => key == StorageKeys.todo),
          hasLength(1),
        );
        final tasks = (await session.service.todoStore.loadState()).tasks;
        expect(tasks.single['id'], 'todo2');
        final restored = await repository.list();
        expect(restored, hasLength(6));
        expect({for (final link in restored) link.id: link.toJson()}, expected);
        expect(
          (await repository.find(links[1].id))!.targetTodoId,
          tasks.single['id'],
        );
        expect(saved(), unorderedEquals(expected.values));
      }

      // 同一条已确认记录随空待办表导入时，只保留引用，不补建已删除的目标。
      payload['todo'] = TodoStore.emptyEnvelope();
      final emptied = await ops.restoreBackup(jsonEncode(payload));
      expect(emptied.ok, isTrue, reason: emptied.reason);
      expect(emptied.entries['todo']!.count, 0);
      final todos = await session.service.todoStore.loadState();
      expect(todos.state, 'ok');
      expect(todos.tasks, isEmpty);
      expect(saved(), unorderedEquals(expected.values));
    });

    test('真实引擎三条规则均命中，导出、预检和重复恢复不重跑规则、不补待办或对话', () async {
      final previousClock = coreNow;
      addTearDown(() {
        coreNow = previousClock;
      });
      coreNow = () => DateTime(2030, 1, 1, 12);
      final calls = <String, int>{};
      void observe(String key) {
        calls.update(key, (n) => n + 1, ifAbsent: () => 1);
      }

      Future<void> exerciseBackup() async {
        final keep = _link(8, CrossDomainLinkStatus.undone);
        await seed(<CrossDomainLink>[
          _link(2, CrossDomainLinkStatus.suggested),
          keep,
        ]);
        final services = buildPersistedToolServices(session: session);
        await services.expiry.add(
          const ExpiryRecord(
            id: 'candidate',
            name: '临期物品',
            categoryId: 'c_food',
            categoryName: '食品',
            directExpiryDate: '2030-01-02',
          ),
        );
        raw.seed(StorageKeys.todo, jsonEncode(_todoEnvelope('local')));
        final habits = HabitsStore.exportEnvelope(
          const [Habit(id: 'h', name: '阅读', createdAtLocalDay: '2029-12-01')],
          const [CheckIn(habitId: 'h', dateKey: '2029-12-28', updatedAt: 1)],
          updatedAt: 2,
        );
        raw.seed(StorageKeys.habits, jsonEncode(habits));
        final history = ops.chatHistory!;
        await history.append(
          ChatHistoryEntry(
            id: 'local-message',
            role: 'user',
            text: '本机消息',
            createdAt: coreNow(),
          ),
        );
        expect((await history.loadOlder()).entries.single.id, 'local-message');

        // 正向对照：实际执行扫描和简报，确保每个候选函数都能被独立计数。
        final engine = CrossDomainEngine(
          services: services,
          links: PersistedCrossDomainLinkRepository(session: session),
          settings: const CrossDomainSettings(),
          clock: coreNow,
        );
        final suggestion = (await engine.scanExpirySuggestions()).single;
        expect(suggestion.sourceId, 'candidate');
        final extras = await engine.briefingExtras(engine.todayKey);
        expect(extras.map((item) => item.route), ['todo', 'habits']);
        expect(calls, {
          'expiry_todo': 1,
          'overdue_briefing': 1,
          'habit_break': 1,
        });
        calls.clear();

        final before = raw.disk;
        final originalTodos = await session.service.todoStore.loadState();
        expect(originalTodos.tasks.single['id'], 'local');
        raw.writeLog.clear();
        raw.removeLog.clear();
        final exported = await ops.exportBackup();
        expect(exported.ok, isTrue, reason: exported.reason);
        final changed = _link(2, CrossDomainLinkStatus.confirmed);
        final added = _link(3, CrossDomainLinkStatus.dismissed);
        final json = jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'crossDomainLinks': _rows([changed, added]),
        });
        final preview = await ops.inspectBackupJson(json);
        expect(preview.ok, isTrue, reason: preview.reason);
        expect(calls, isEmpty);
        expect(raw.writeLog, isEmpty);
        expectUnchanged(before);
        for (var i = 0; i < 2; i++) {
          final result = await ops.restoreBackup(json);
          expect(result.ok, isTrue, reason: result.reason);
          expect(result.entries['crossDomainLinks']!.count, 2);
          expect(result.entries['todo']!.status, RestoreStatus.missing);
          expect(result.entries['chat']!.status, RestoreStatus.missing);
          expect(saved(), _rows([changed, keep, suggestion, added]));
          final todos = await session.service.todoStore.loadState();
          expect(todos.state, 'ok');
          expect(todos.tasks, hasLength(originalTodos.tasks.length));
          expect(todos.tasks.single['id'], 'local');
          expect(
            (await history.loadOlder()).entries.single.id,
            'local-message',
          );
          for (final key in [
            StorageKeys.todo,
            StorageKeys.chat,
            StorageKeys.habits,
          ]) {
            expect(raw.disk[key], before[key], reason: key);
            expect(raw.writeLog, isNot(contains(key)));
            expect(raw.removeLog, isNot(contains(key)));
          }
          expect(calls, isEmpty);
        }
      }

      await runZoned(
        exerciseBackup,
        zoneValues: {debugCrossDomainRuleObserverKey: observe},
      );
    });

    for (final incoming in <CrossDomainLinkStatus>[
      CrossDomainLinkStatus.confirmed,
      CrossDomainLinkStatus.suggested,
    ]) {
      test('本机 200 条已决，新增${incoming.label}会丢记录，整库回滚并报告上限', () async {
        final local = List<CrossDomainLink>.generate(
          200,
          (i) => _link(i, CrossDomainLinkStatus.confirmed),
        );
        await seed(local);
        final before = raw.disk;
        final json = _backup(_rows(<CrossDomainLink>[_link(200, incoming)]));
        final preview = await ops.inspectBackupJson(json);
        expect(preview.ok, isTrue);
        expect(preview.entries['crossDomainLinks']!.count, 1);
        expect(raw.writeLog, isEmpty);
        final result = await ops.restoreBackup(json);
        expect(result.ok, isFalse);
        expect(result.reasonCode, 'crossDomainLinksLimitExceeded');
        expect(result.failedKey, 'crossDomainLinks');
        expect(result.rolledBack, isTrue);
        expect(result.reason, contains('超过 200 条上限'));
        expect(result.reason, contains('本机数据未改动'));
        expect(result.entries['crossDomainLinks']!.count, 0);
        expect(result.entries['threshold']!.status, RestoreStatus.failed);
        expect(result.entries['notes']!.status, RestoreStatus.failed);
        expect(result.lines.any((line) => line.contains('已恢复')), isFalse);
        expect(raw.writeLog, contains(StorageKeys.notes));
        expect(raw.writeLog, contains(RestoreSnapshot.key));
        expectUnchanged(before);
        expect(getDB()!['crossDomainLinks'], _rows(local));
        expect(getDB()!['threshold'], 7);
      });
    }

    test('不超限时覆盖同 id、保留本机独有记录，重复恢复不增加条数或创建待办', () async {
      final keep = _link(2, CrossDomainLinkStatus.dismissed);
      await seed(<CrossDomainLink>[
        _link(1, CrossDomainLinkStatus.suggested),
        keep,
      ]);
      final changed = _link(1, CrossDomainLinkStatus.confirmed);
      final added = _link(3, CrossDomainLinkStatus.suggested);
      final json = _backup(_rows(<CrossDomainLink>[changed, added]));
      for (var i = 0; i < 2; i++) {
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.reasonCode, isNull);
        expect(result.entries['crossDomainLinks'], (
          status: RestoreStatus.restored,
          count: 2,
          truncated: false,
        ));
        expect(result.lines, contains('联动记录：已恢复 2 条'));
        expect(saved(), _rows(<CrossDomainLink>[changed, keep, added]));
        expect(raw.has(StorageKeys.todo), isFalse);
      }
    });

    test('空联动库遇包内 201 个不同 id，预检和确认均拒绝，连同包阈值、笔记和快照都不写', () async {
      await seed([]);
      final before = raw.disk;
      final memory = jsonEncode(getDB());
      final rows = _rows([
        for (var i = 0; i <= 200; i++)
          _link(i, CrossDomainLinkStatus.suggested),
      ]);
      expect(rows.map((row) => row['id']).toSet(), hasLength(201));
      final json = _backup(rows);
      raw.readLog.clear();
      for (final run in [ops.inspectBackupJson, ops.restoreBackup]) {
        final result = await run(json);
        expect(result.ok, isFalse);
        expect(result.failedKey, 'crossDomainLinks');
        expect(result.reasonCode, 'crossDomainLinksLimitExceeded');
        expect(result.rolledBack, isFalse);
        expect(result.entries['crossDomainLinks']!.count, 0);
        expect(raw.readLog, isEmpty);
        expect(raw.writeLog, isEmpty);
        expect(raw.removeLog, isEmpty);
        expect(jsonEncode(getDB()), memory);
        expectUnchanged(before);
      }
    });

    test('全部待确认时拒绝合并为 201 条，同 id 可恢复并立即重导 200 条', () async {
      final local = List<CrossDomainLink>.generate(
        200,
        (i) => _link(i, CrossDomainLinkStatus.suggested),
      );
      await seed(local);
      final added = _link(200, CrossDomainLinkStatus.suggested);
      final result = await ops.restoreBackup(
        _backup(_rows(<CrossDomainLink>[added])),
      );
      expect(result.ok, isFalse);
      expect(result.reasonCode, 'crossDomainLinksLimitExceeded');
      expect(result.reason, contains('超过 200 条上限'));
      expect(result.rolledBack, isTrue);
      expect(result.entries['crossDomainLinks']!.count, 0);
      expect(saved(), _rows(local));
      expect(saved(), hasLength(200));
      final afterFailure = await ops.exportBackup();
      expect(afterFailure.ok, isTrue);
      expect(jsonDecode(afterFailure.json!)['crossDomainLinks'], _rows(local));
      final changed = _link(0, CrossDomainLinkStatus.confirmed);
      final allowed = await ops.restoreBackup(_backup(_rows([changed])));
      expect(allowed.ok, isTrue, reason: allowed.reason);
      expect(allowed.entries['crossDomainLinks']!.count, 1);
      final afterSuccess = await ops.exportBackup();
      expect(afterSuccess.ok, isTrue);
      expect(
        jsonDecode(afterSuccess.json!)['crossDomainLinks'],
        _rows([changed, ...local.skip(1)]),
      );
    });

    test('同一会话先排临期扫描再排错误重载，扫描如实报读错，重载及后续保存均能完成', () async {
      await seed(<CrossDomainLink>[]);
      final repository = PersistedCrossDomainLinkRepository(session: session);
      final engine = CrossDomainEngine(
        services: buildPersistedToolServices(session: session),
        links: repository,
        settings: const CrossDomainSettings(),
        clock: () => DateTime(2030, 1, 1),
      );
      raw.failReadKeys.add(StorageKeys.main);
      expect((await session.service.load()).state, 'ioError');
      raw.failReadKeys.clear();
      raw.writeLog.clear();
      final before = raw.disk;
      final entered = Completer<void>();
      final release = Completer<void>();
      final blocker = session.service.queue.submit<void>(() async {
        entered.complete();
        await release.future;
      });
      await entered.future;
      final scan = expectLater(
        engine.scanExpirySuggestions(),
        throwsA(
          isA<ToolReadException>().having(
            (e) => e.reason,
            '读取失败原因',
            contains('ioError'),
          ),
        ),
      );
      // 让入队前的 ensureReady 完成，扫描排在队首阻塞任务之后、重载之前。
      await Future<void>.delayed(Duration.zero);
      final reload = session.reloadFromDisk();
      release.complete();
      await blocker;
      await scan;
      expect((await reload).state, 'ok');
      expectUnchanged(before);
      expect(raw.writeLog, isEmpty);
      final next = _link(1, CrossDomainLinkStatus.confirmed);
      await repository.save(next);
      expect(saved(), [next.toJson()]);
      expect(session.service.queue.hasPendingWrites, isFalse);
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('恢复占用写队列时不会等待排在后面的共享会话重载', () async {
      await seed(<CrossDomainLink>[]);
      raw.failReadKeys.add(StorageKeys.main);
      expect((await session.service.load()).state, 'ioError');
      raw.failReadKeys.clear();
      final started = Completer<void>();
      final release = Completer<void>();
      final blocker = session.service.queue.submit<void>(() async {
        started.complete();
        await release.future;
      });
      await started.future;
      final rows = _rows(<CrossDomainLink>[
        _link(0, CrossDomainLinkStatus.confirmed),
      ]);
      final restoring = ops.restoreBackup(_backup(rows));
      final reloading = session.reloadFromDisk();
      release.complete();
      await blocker;
      final result = await restoring;
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.entries['crossDomainLinks']!.count, 1);
      expect(saved(), rows);
      expect((await reloading).state, 'ok');
      expect(getDB()!['crossDomainLinks'], rows);
      expect(session.service.queue.hasPendingWrites, isFalse);
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('联动写后同 id 状态不符，按核对失败回滚，不误报超限', () async {
      await seed(<CrossDomainLink>[]);
      final before = raw.disk;
      raw.replaceStatus = true;
      final json = _backup(
        _rows(<CrossDomainLink>[_link(0, CrossDomainLinkStatus.confirmed)]),
      );
      final result = await ops.restoreBackup(json);
      expect(result.ok, isFalse);
      expect(result.reasonCode, 'crossDomainLinksVerifyFailed');
      expect(result.rolledBack, isTrue);
      expectUnchanged(before);
    });

    test('本机联动键损坏时保留原始值，回滚同批数据并指明本机读取失败', () async {
      await seed(<CrossDomainLink>[]);
      raw.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          ...coreDefaults(),
          'deviceId': 'local-test',
          'crossDomainLinks': <dynamic>[false],
        }),
      );
      final before = raw.disk;
      final rows = _rows(<CrossDomainLink>[
        _link(1, CrossDomainLinkStatus.suggested),
      ]);
      final result = await ops.restoreBackup(_backup(rows));
      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect(result.reasonCode, 'crossDomainLinksReadFailed');
      expect(result.reason, contains('本机联动记录读不出来'));
      expectUnchanged(before);
    });

    for (final absent in [false, true]) {
      test('只恢复联动不重复写影子，旧影子缺席 $absent 时也保持原状', () async {
        await seed(<CrossDomainLink>[]);
        if (absent) expect(await raw.remove(StorageKeys.prefsShadow), isTrue);
        final before = raw.disk[StorageKeys.prefsShadow];
        raw.failWriteKeys.add(StorageKeys.prefsShadow);
        final rows = _rows(<CrossDomainLink>[
          _link(1, CrossDomainLinkStatus.confirmed),
          _link(2, CrossDomainLinkStatus.suggested),
        ]);
        final result = await ops.restoreBackup(
          jsonEncode(<String, dynamic>{
            'schemaVersion': 5,
            'crossDomainLinks': rows,
          }),
        );
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.rolledBack, isFalse);
        expect(result.entries['crossDomainLinks']!.count, 2);
        expect(result.entries['threshold']!.status, RestoreStatus.missing);
        expect(saved(), rows);
        expect(getDB()!['crossDomainLinks'], rows);
        expect(raw.writeLog, isNot(contains(StorageKeys.prefsShadow)));
        expect(raw.has(StorageKeys.prefsShadow), !absent);
        expect(raw.disk[StorageKeys.prefsShadow], before);
        expect(raw.has(RestoreSnapshot.key), isFalse);
        final disk = raw.disk;
        final required = await ops.restoreBackup(_backup(rows));
        expect(required.ok, isFalse);
        expect(required.reasonCode, 'prefsWriteFailed');
        expect(required.rolledBack, isTrue);
        expect(raw.writeLog, contains(StorageKeys.prefsShadow));
        expectUnchanged(disk);
      });
    }

    test('联动坏行、非法规则或状态、重复 id 和额外字段均在快照前整库拒绝', () async {
      final local = _link(2, CrossDomainLinkStatus.suggested);
      await seed([local]);
      raw.seed(StorageKeys.todo, jsonEncode(_todoEnvelope('local')));
      final before = raw.disk;
      // 第一行合法且会覆盖本机同 id 的状态，第二行损坏时连第一行也不能写。
      final good = _link(2, CrossDomainLinkStatus.confirmed).toJson();
      final other = _link(3, CrossDomainLinkStatus.dismissed).toJson();
      for (final rows in <Object?>[
        null,
        good,
        <dynamic>[good, false],
        <dynamic>[good, good],
        for (final field in ['rule', 'status', 'decidedAtMs', 'unexpected'])
          <dynamic>[
            good,
            <String, dynamic>{...other, field: 'bad'},
          ],
        for (final field in ['rule', 'status'])
          for (final value in [null, 42, ''])
            <dynamic>[
              good,
              <String, dynamic>{...other, field: value},
            ],
      ]) {
        final json = _backup(rows);
        for (final process in [ops.inspectBackupJson, ops.restoreBackup]) {
          final result = await process(json);
          expect(result.ok, isFalse);
          expect(result.reasonCode, 'invalidKey');
          expect(result.failedKey, 'crossDomainLinks');
          expect(result.reason, contains('联动记录'));
          expect(result.rolledBack, isFalse);
          for (final key in ['threshold', 'notes', 'crossDomainLinks']) {
            expect(result.entries[key]!.status, RestoreStatus.failed);
            expect(result.entries[key]!.count, 0);
          }
          expectUnchanged(before);
          expect(getDB()!['crossDomainLinks'], [local.toJson()]);
          expect(getDB()!['threshold'], 7);
          expect(raw.writeLog, isEmpty);
          expect(raw.removeLog, isEmpty);
        }
      }
    });
  });
}
