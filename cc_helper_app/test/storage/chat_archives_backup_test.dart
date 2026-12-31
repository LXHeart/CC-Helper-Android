import 'dart:convert';
import 'dart:developer' show reachabilityBarrier;

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/chat/chat_archives_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/auto_backup_controller.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/chat_backup.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

typedef _Json = Map<String, dynamic>;

_Json _entry(int time, [String? text]) => <String, dynamic>{
  'id': 'm$time',
  'role': 'user',
  'text': text ?? '消息 $time',
  'createdAt': time,
};

_Json _topic(String id, List<_Json> entries) => <String, dynamic>{
  'version': 1,
  'id': id,
  'title': '话题 $id',
  'createdAt': entries.first['createdAt'],
  'updatedAt': entries.last['createdAt'],
  'entries': entries,
};

_Json _summary(_Json topic) => <String, dynamic>{
  'id': topic['id'],
  'title': topic['title'],
  'createdAt': topic['createdAt'],
  'updatedAt': topic['updatedAt'],
  'messageCount': (topic['entries'] as List<dynamic>).length,
};

_Json _index(List<_Json> rows) => <String, dynamic>{
  'version': 1,
  'sessions': rows,
  'updatedAt': 9000,
};

int _bytes(Object value) => utf8.encode(jsonEncode(value)).length;

_Json _payload(StorageBackupResult result) {
  expect(result.ok, isTrue, reason: result.reason);
  final payload = jsonDecode(result.json!) as _Json;
  expect(payload.length, 24);
  return payload;
}

_Json _archives(StorageBackupResult result) {
  final value = _payload(result)['chat.archives'] as _Json;
  expect(value.keys.toSet(), {'version', 'archives', 'index'});
  expect(value['version'], chatArchiveVersion);
  expect(_bytes(value), lessThanOrEqualTo(512 * 1024));
  return value;
}

_Json _archiveBackup(List<_Json> topics, {List<_Json>? rows}) =>
    <String, dynamic>{
      'version': 1,
      'archives': [
        for (final topic in topics)
          <String, dynamic>{
            'id': topic['id'],
            'title': topic['title'],
            'entries': topic['entries'],
            'updatedAt': topic['updatedAt'],
          },
      ],
      'index': _index(rows ?? topics.map(_summary).toList()),
    };

String _backup(Object? archives) => jsonEncode(<String, dynamic>{
  'schemaVersion': 5,
  'chat.archives': archives,
});

class _NoBackupPrompt extends AutoBackupController {
  @override
  Future<void> checkDue({
    required bool Function() isForeground,
    bool force = false,
  }) async {}
}

void main() {
  late FakeRawStore raw;
  late StorageService service;
  late PersistedChatHistorySource history;
  late DataOps ops;

  setUp(() async {
    raw = FakeRawStore();
    raw.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        ...coreDefaults(),
        'deviceId': 'local-test',
        'threshold': 15,
      }),
    );
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    );
    final session = StorageSession(service);
    await session.ensureLoaded();
    history = PersistedChatHistorySource(rawStore: raw);
    ops = DataOps(
      session: session,
      keyStore: FileKeyStore(
        rawStore: raw,
        secureStore: FakeSecureSecretStore(),
      ),
      chatHistory: history,
    );
  });
  tearDown(() => setDB(null));

  void seed(List<_Json> topics, {List<_Json>? rows}) {
    for (final topic in topics) {
      raw.seed(
        StorageKeys.chatArchiveKey(topic['id'] as String),
        jsonEncode(topic),
      );
    }
    raw.seed(
      StorageKeys.chatArchiveIndex,
      jsonEncode(_index(rows ?? topics.map(_summary).toList())),
    );
  }

  Future<void> expectRejected() async {
    final before = raw.disk;
    final result = await service.exportBackup();
    expect(result.ok, isFalse);
    expect(result.reason, 'chatArchivesReadFailed');
    expect(result.json, isNull);
    expect(raw.disk, before);
  }

  Future<void> expectTopics(List<_Json> expected) async {
    final listed = await history.listArchives();
    expect(listed.map((e) => e.toJson()), expected.map(_summary));
    for (final topic in expected) {
      final id = topic['id'] as String;
      final saved = raw.disk[StorageKeys.chatArchiveKey(id)]! as String;
      expect(jsonDecode(saved), topic, reason: id);
      final entries = await history.loadArchive(id);
      final messages = (topic['entries'] as List<dynamic>).cast<_Json>();
      expect(
        entries.map((e) => e.id),
        messages.map((e) => e['id']),
        reason: id,
      );
      expect(
        entries.map((e) => e.text),
        messages.map((e) => e['text']),
        reason: id,
      );
    }
  }

  test('v10 归档正文删除失败回滚，重试后删除当前对话与全部归档', () async {
    seed([
      _topic('one', [_entry(100)]),
      _topic('two', [_entry(200)]),
    ]);
    raw.seed(StorageKeys.chat, 'conversation');
    final before = Map.of(raw.disk);
    final body = StorageKeys.chatArchiveKey('two');
    raw.failRemoveKeys.add(body);
    expect((await service.clearAll()).ok, isFalse);
    expect(raw.disk, before);
    raw.failRemoveKeys.clear();
    expect((await service.clearAll()).ok, isTrue);
    expect(raw.has(StorageKeys.chat), isFalse);
    expect(raw.has(StorageKeys.chatArchiveIndex), isFalse);
    expect(raw.has(StorageKeys.chatArchiveKey('one')), isFalse);
    expect(raw.has(body), isFalse);
  });

  group('归档恢复', () {
    test('同 id 覆盖，保留本机独有行和索引外文件，正文先写，索引只写一次，重复恢复幂等', () async {
      final local = _topic('local', [_entry(1)]);
      final old = _topic('same', [_entry(2)]);
      final localRow = _summary(local)..['extra'] = '本机附加字段';
      seed([old, local], rows: [_summary(old), localRow]);
      final orphan = StorageKeys.chatArchiveKey('orphan');
      raw.seed(orphan, '索引外残留');
      final before = raw.disk;
      final incoming = [
        _topic('same', [_entry(3), _entry(4)]),
        _topic('new', [_entry(5)]),
      ];
      final json = _backup(_archiveBackup(incoming));
      raw.readLog.clear();
      final preview = await ops.inspectBackupJson(json);
      expect(preview.ok, isTrue, reason: preview.reason);
      expect(preview.lines, contains('归档话题：2 个（与本机同 id 的话题会被覆盖，其余本机归档话题保留）'));
      expect(raw.readLog, isEmpty);
      expect(raw.disk, before);
      for (var i = 0; i < 2; i++) {
        raw.writeLog.clear();
        raw.removeLog.clear();
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.lines, contains('归档话题：已恢复 2 个，本机其余归档话题保留'));
        expect(raw.writeLog, [
          RestoreSnapshot.key,
          StorageKeys.chatArchiveKey('same'),
          StorageKeys.chatArchiveKey('new'),
          StorageKeys.chatArchiveIndex,
        ]);
        expect(raw.removeLog, [RestoreSnapshot.key]);
        final index = jsonDecode(
          raw.disk[StorageKeys.chatArchiveIndex]! as String,
        ) as _Json;
        expect(index['sessions'], [...incoming.map(_summary), localRow]);
        expect(index['version'], 1);
        expect(index['updatedAt'], isA<int>());
        expect(raw.disk[orphan], before[orphan]);
        final localKey = StorageKeys.chatArchiveKey('local');
        expect(raw.disk[localKey], before[localKey]);
        await expectTopics([...incoming, local]);
      }
    });

    test('缺键与显式空归档结果不同，均不改本机话题、索引或当前会话', () async {
      final local = _topic('only', [_entry(1)]);
      seed([local]);
      raw.seed(StorageKeys.chat, jsonEncode(_topic('current', [_entry(9)])));
      final before = raw.disk;
      for (final missing in [false, true]) {
        final json = missing
            ? jsonEncode({'schemaVersion': 5, 'crossDomainLinks': []})
            : _backup(_archiveBackup([]));
        final line = missing
            ? '归档话题：备份中无此键，未覆盖'
            : '归档话题：备份中没有可恢复的归档话题，本机归档话题未改动';
        raw.writeLog.clear();
        raw.removeLog.clear();
        for (final result in [
          await ops.inspectBackupJson(json),
          await ops.restoreBackup(json),
        ]) {
          expect(result.ok, isTrue, reason: result.reason);
          expect(result.lines, contains(line));
          expect(result.entries['chat.archives']!.count, 0);
          expect(result.entries['chat.archives']!.truncated, isFalse);
        }
        expect(raw.disk, before);
        expect(raw.writeLog, [RestoreSnapshot.key]);
        expect(raw.removeLog, [RestoreSnapshot.key]);
        await expectTopics([local]);
        expect((await history.loadOlder()).entries.single.id, 'm9');
      }
    });

    for (final mismatch in ['漏行', '多行', '标题、条数和时间不符']) {
      test('Q4 索引$mismatch，以话题为准补齐摘要并纠正首末时间', () async {
        final topics = [
          _topic('a', [_entry(3), _entry(4)]),
          _topic('b', [_entry(7)]),
        ];
        final rows = topics.map(_summary).toList();
        switch (mismatch) {
          case '漏行':
            rows.removeAt(0);
          case '多行':
            rows.add(_summary(_topic('extra', [_entry(0)])));
          default:
            rows.first = {
              ...rows.first,
              'title': '过期标题',
              'createdAt': 0,
              'updatedAt': 8,
              'messageCount': 99,
            };
        }
        final backup = _archiveBackup(topics, rows: rows);
        ((backup['archives'] as List<dynamic>).first as _Json)['updatedAt'] =
            999;
        final json = _backup(backup);
        final preview = await ops.inspectBackupJson(json);
        expect(preview.lines, contains(contains('备份的归档索引与内容不一致，以内容为准')));
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.lines, contains(contains('备份的归档索引与内容不一致，已按内容恢复')));
        expect(result.entries['chat.archives']!.count, 2);
        expect(raw.has(StorageKeys.chatArchiveKey('extra')), isFalse);
        await expectTopics(topics);
        final value = _archives(await service.exportBackup());
        expect(
          (value['index'] as _Json)['sessions'],
          topics.map(_summary).toList(),
        );
      });
    }

    test('12 个先全量校验，只写入最新 10 个，合并后按归档时刻倒序重导', () async {
      final newer = _topic('a101_0', [_entry(1)]);
      final sameTime = _topic('a100_1', [_entry(2)]);
      final older = _topic('a10_0', [_entry(99)]);
      seed([newer, sameTime, older]);
      final topics = List.generate(
        12,
        (i) => _topic('a${100 - i}_0', [_entry(10 + i)]),
      );
      final json = _backup(_archiveBackup(topics));
      final preview = await ops.inspectBackupJson(json);
      final result = await ops.restoreBackup(json);
      for (final outcome in [preview, result]) {
        expect(outcome.ok, isTrue, reason: outcome.reason);
        expect(outcome.entries['chat.archives']!.count, 10);
        expect(outcome.entries['chat.archives']!.truncated, isTrue);
        expect(
          outcome.lines,
          contains(contains('备份共 12 个，受数量或体积限制，只恢复最新 10 个')),
        );
      }
      for (final omitted in topics.skip(10)) {
        final key = StorageKeys.chatArchiveKey(omitted['id'] as String);
        expect(raw.has(key), isFalse);
        expect(raw.readLog, isNot(contains(key)), reason: '裁掉的话题不交给快照');
      }
      await expectTopics([newer, sameTime, ...topics.take(10), older]);
      final exported = _archives(await service.exportBackup());
      final latest = [newer, sameTime, ...topics.take(8)];
      expect(exported['archives'], _archiveBackup(latest)['archives']);
    });

    test('正文和索引乱序且冲突，数量裁剪按归档时刻与序号，旧 id 仍稳定', () async {
      final known = [
        _topic('a20_2', [_entry(1)]),
        _topic('a20_1', [_entry(2)]),
        for (var i = 19; i >= 13; i--) _topic('a${i}_0', [_entry(100 - i)]),
      ];
      final legacy = [
        _topic('legacy-z', [_entry(1000)]),
        _topic('legacy-a', [_entry(2000)]),
      ];
      final topics = [...legacy, ...known.reversed];
      final rows = [
        ...known.reversed.map(_summary),
        ...legacy.reversed.map(_summary),
      ];
      final json = _backup(_archiveBackup(topics, rows: rows));
      final expected = [...known, legacy.first];
      final preview = await ops.inspectBackupJson(json);
      expect(preview.entries['chat.archives']!.count, 10);
      expect(preview.lines, contains(contains('索引与内容不一致')));
      final restored = await ops.restoreBackup(json);
      expect(restored.ok, isTrue, reason: restored.reason);
      await expectTopics(expected);
      expect(raw.has(StorageKeys.chatArchiveKey('legacy-a')), isFalse);
      seed(topics);
      final exported = _archives(await service.exportBackup());
      expect(exported['archives'], _archiveBackup(expected)['archives']);
      expect(exported['index']['sessions'], expected.map(_summary).toList());
    });

    test('正文较新话题在末尾，索引反序，体积超限只丢旧话题', () async {
      final text = '字' * 50000;
      final newest = _topic('a500_2', [_entry(1, text), _entry(2, text)]);
      final oldest = _topic('a500_1', [_entry(3, text), _entry(4, text)]);
      final topics = [oldest, newest];
      final json = _backup(
        _archiveBackup(topics, rows: [_summary(newest), _summary(oldest)]),
      );
      expect((await ops.restoreBackup(json)).ok, isTrue);
      await expectTopics([newest]);
      expect(raw.has(StorageKeys.chatArchiveKey('a500_1')), isFalse);
      seed(topics);
      final exported = await service.exportBackup();
      expect(exported.chatArchiveTruncation, ChatArchiveTruncation.partial);
      expect(
        _archives(exported)['archives'],
        _archiveBackup([newest])['archives'],
      );
    });

    test('不能解析的归档 id 排在末尾，同刻同序号和未解析的话题都保留基础顺序', () async {
      final local = [
        _topic('local', [_entry(8)]),
        _topic('a02_01', [_entry(5)]),
      ];
      seed(local);
      final topics = [
        _topic('z', [_entry(9)]),
        _topic('a2_1', [_entry(1)]),
        _topic('b', [_entry(7)]),
      ];
      final result = await ops.restoreBackup(_backup(_archiveBackup(topics)));
      expect(result.ok, isTrue, reason: result.reason);
      await expectTopics([topics[1], local[1], topics[0], topics[2], local[0]]);
    });

    test('归档恢复重洗附件、去在途态，保留最新 500 条并按字符截断且不重复加标记', () async {
      final entries = List.generate(501, (i) => _entry(i));
      final text = '字' * 50000;
      entries.last = {
        ..._entry(500, '$text尾'),
        'voiceDeliveryPending': true,
        'attachment': {
          'kind': 'image',
          'name': 'test',
          'content': 1,
          'data': 2,
          'base64': 3,
        },
      };
      final result = await ops.restoreBackup(
        _backup(_archiveBackup([_topic('a', entries)])),
      );
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.entries['chat.archives']!.truncated, isTrue);
      expect(result.lines, contains(contains('已截断部分消息或消息列表')));
      expect(result.lines, isNot(contains(contains('归档索引与内容不一致'))));
      final kept = entries.skip(1).toList();
      kept.last = {
        ..._entry(500, '$text$kChatBackupTruncationMarker'),
        'attachment': {'kind': 'image', 'name': 'test'},
      };
      final expected = _topic('a', kept);
      await expectTopics([expected]);
      final reimport = await ops.restoreBackup(
        _backup(_archives(await service.exportBackup())),
      );
      expect(reimport.ok, isTrue, reason: reimport.reason);
      expect(reimport.entries['chat.archives']!.truncated, isFalse);
      await expectTopics([expected]);
    });

    for (final omitAll in [false, true]) {
      test('整键超过 512 KiB 从最旧话题整项裁剪，全部裁掉=$omitAll', () async {
        final local = _topic('local', [_entry(6)]);
        seed([local]);
        final before = raw.disk;
        final entries = List.generate(
          omitAll ? 4 : 2,
          (i) => _entry(i, '字' * 50000),
        );
        final topics = [_topic('new', entries), _topic('old', entries)];
        final json = _backup(_archiveBackup(topics));
        final count = omitAll ? 0 : 1;
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.entries['chat.archives']!.count, count);
        expect(result.entries['chat.archives']!.truncated, isTrue);
        expect(
          result.lines,
          contains(contains('备份共 2 个，受数量或体积限制，只恢复最新 $count 个')),
        );
        if (omitAll) {
          expect(raw.disk, before);
          expect(result.lines, contains(contains('本机归档话题未改动')));
        }
        expect(raw.has(StorageKeys.chatArchiveKey('old')), isFalse);
        await expectTopics([...topics.take(count), local]);
      });
    }
  });

  test('坏索引、坏归档及超上限后的坏话题均在快照前拒绝，逐键未动', () async {
    final local = [
      _topic('a', [_entry(8)]),
      _topic('b', [_entry(9)]),
    ];
    seed(local);
    final before = raw.disk;
    final first = _topic('a', [_entry(1)]);
    final second = _topic('b', [_entry(2)]);
    final good = _archiveBackup([first, second]);
    final row = _summary(first);
    final tooMany = List.generate(12, (i) => _topic('n$i', [_entry(i)]));
    tooMany[10]['entries'] = [_entry(10), null];
    final huge = _topic(
      'huge',
      List.generate(4, (i) => _entry(i, '话' * 50000)),
    );
    final bad = <Object?>[
      null,
      [],
      {...good, 'version': 0},
      {...good, 'version': 2},
      {...good, 'version': 1.0},
      {...good, 'archives': '坏'},
      {
        ...good,
        'archives': [null],
      },
      Map<String, dynamic>.of(good)..remove('index'),
      for (final index in <Object?>[
        null,
        {'version': 1},
        _index([])..['version'] = 2,
        _index([])..['sessions'] = '坏',
        _index([row, row]),
        _index([
          {...row, 'title': ''},
        ]),
        _index([
          {...row, 'id': '../bad'},
        ]),
        _index([
          {...row, 'messageCount': -1},
        ]),
        _index([
          {...row, 'createdAt': '坏'},
        ]),
      ])
        {...good, 'index': index},
      for (final replacement in <_Json>[
        {'id': 'a'},
        {'id': '../bad'},
        {'id': ''},
        {'title': ''},
        {'title': null},
        {'updatedAt': '坏'},
        {'entries': []},
        {'entries': '坏'},
        {
          'entries': [
            _entry(2),
            {'createdAt': 3},
          ],
        },
        {
          'entries': [_entry(8640000000000001)],
        },
        {
          'entries': [
            {..._entry(2), 'createdAt': 2.5},
          ],
        },
      ])
        _archiveBackup(
          [
            first,
            {...second, ...replacement},
          ],
          rows: [row, _summary(second)],
        ),
      _archiveBackup(tooMany),
      _archiveBackup([
        huge,
        {
          ...second,
          'entries': [null],
        },
      ]),
    ];
    raw.readLog.clear();
    raw.writeLog.clear();
    raw.removeLog.clear();
    for (final (i, archive) in bad.indexed) {
      final json = jsonEncode({
        'schemaVersion': 5,
        'threshold': 7,
        'chat.archives': archive,
      });
      for (final outcome in [
        await ops.inspectBackupJson(json),
        await ops.restoreBackup(json),
      ]) {
        expect(outcome.ok, isFalse, reason: '损坏样本 $i');
        expect(outcome.reasonCode, 'invalidKey', reason: '损坏样本 $i');
        expect(outcome.failedKey, 'chat.archives');
        expect(outcome.reason, '归档话题损坏或版本不兼容，拒绝恢复。');
        expect(outcome.rolledBack, isFalse);
        expect(raw.disk.keys.toSet(), before.keys.toSet());
        for (final key in before.keys) {
          expect(raw.disk[key], before[key], reason: '损坏样本 $i，$key');
        }
      }
    }
    expect(raw.readLog, isEmpty);
    expect(raw.writeLog, isEmpty);
    expect(raw.removeLog, isEmpty);
    await expectTopics(local);
  });

  test('本机归档索引行已损坏时不以空表合并，回滚同批主数据并说明原因', () async {
    final local = _topic('local', [_entry(1)]);
    seed([local], rows: [_summary(local)..['title'] = '']);
    final before = raw.disk;
    final json = jsonEncode({
      'schemaVersion': 5,
      'threshold': 7,
      'chat.archives': _archiveBackup([
        _topic('new', [_entry(2)]),
      ]),
    });
    expect((await ops.inspectBackupJson(json)).ok, isTrue);
    final result = await ops.restoreBackup(json);
    expect(result.ok, isFalse);
    expect(result.rolledBack, isTrue);
    expect(result.reasonCode, 'chatArchivesReadFailed');
    expect(result.reason, '本机归档列表读不出来，无法合并。已回滚，本机数据未改动。');
    expect(raw.writeLog, isNot(contains(StorageKeys.chatArchiveIndex)));
    expect(raw.disk, before);
    expect((await history.loadArchive('local')).single.id, 'm1');
  });

  for (final failKey in [
    StorageKeys.chatArchiveKey('new'),
    StorageKeys.chatArchiveIndex,
    StorageKeys.chat,
  ]) {
    test('写 $failKey 失败，回滚同 id 原件、索引和其他域，新增话题不残留', () async {
      final local = [
        _topic('same', [_entry(4)]),
        _topic('local', [_entry(3)]),
      ];
      seed(local);
      final before = raw.disk;
      final json = jsonEncode({
        'schemaVersion': 5,
        'threshold': 7,
        'chat.archives': _archiveBackup([
          _topic('same', [_entry(1)]),
          _topic('new', [_entry(2)]),
        ]),
        'chat': {
          'version': 1,
          'updatedAt': 1,
          'entries': [_entry(1)],
        },
      });
      raw.failWriteKeys.add(failKey);
      final result = await ops.restoreBackup(json);
      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect(result.reasonCode, 'writeFailed');
      expect(
        result.failedKey,
        failKey == StorageKeys.chat ? 'chat' : 'chat.archives',
      );
      expect(result.lines, isNot(contains(contains('已恢复'))));
      expect(raw.writeLog, contains(failKey));
      expect(
        raw.writeLog.where((key) => key == StorageKeys.chatArchiveKey('same')),
        hasLength(2),
      );
      expect(raw.writeLog, isNot(contains(StorageKeys.clearUndo)));
      expect(raw.disk, before);
      expect(raw.has(RestoreSnapshot.key), isFalse);
      expect(getDB()!['threshold'], 15);
      await expectTopics(local);
    });
  }

  test('Q9 清空全部删除归档索引和正文，导出为空', () async {
    final local = [
      _topic('a', [_entry(5)]),
      _topic('b', [_entry(3)]),
    ];
    seed(local);
    final result = await ops.clearAll();
    expect(result.ok, isTrue, reason: result.reason);
    for (final key in [
      StorageKeys.chatArchiveIndex,
      ...['a', 'b'].map(StorageKeys.chatArchiveKey),
    ]) {
      expect(raw.disk.containsKey(key), isFalse);
      expect(raw.removeLog, contains(key));
    }
    expect(await history.listArchives(), isEmpty);
    expect(_archives(await service.exportBackup())['archives'], isEmpty);
  });

  testWidgets('设置和归档页同步备份范围，清空全部确认单明示保留密钥', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // setUp 里建的 FakeRawStore / 写队列在测试区之外完成过 Future，FakeAsync 下队列链不再
    // 推进（设置页的 keyStore.load 会一直挂起）。这里在测试区内新建一份存储与会话。
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        ...coreDefaults(),
        'deviceId': 'local-test',
        'threshold': 15,
      }),
    );
    final queue = SerialWriteQueue();
    final freshService = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    final freshSession = StorageSession(freshService);
    await freshSession.ensureLoaded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(freshSession),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith(
            (_) async => MemorySettingsPrefs(),
          ),
          autoBackupControllerProvider.overrideWith(_NoBackupPrompt.new),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    void expectCurrentCopy() {
      expect(find.textContaining('暂不包含在备份中'), findsNothing);
      expect(find.textContaining('不进备份导出'), findsNothing);
    }

    const included =
        '备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
        '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。';
    expect(find.text('新开话题会把当前对话归档。$included'), findsOneWidget);
    expect(find.text(included), findsOneWidget);
    expectCurrentCopy();
    await tester.tap(find.text('清空全部数据'));
    await tester.pumpAndSettle();
    expect(find.text('不会被清掉：本机自动备份，可能仍含清空前的个人记忆、笔记等数据。'), findsOneWidget);
    expect(find.text('保留应用和模型密钥。如需删除密钥，请进入 AI 连接。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已归档的话题'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatArchivesPage), findsOneWidget);
    expect(find.text('归档话题只读。$included'), findsOneWidget);
    expectCurrentCopy();
  });

  test('索引缺席导出空信封，不扫描也不导出索引之外的原件', () async {
    final orphan = StorageKeys.chatArchiveKey('orphan');
    raw.seed(orphan, '{');
    final result = await service.exportBackup();
    expect(_archives(result), <String, dynamic>{
      'version': 1,
      'archives': <dynamic>[],
      'index': <String, dynamic>{'version': 1, 'sessions': <dynamic>[]},
    });
    expect(result.chatArchivesTruncated, isFalse);
    expect(raw.readLog, contains(StorageKeys.chatArchiveIndex));
    expect(raw.readLog, isNot(contains(orphan)));
    expect(raw.disk[orphan], '{');
  });

  test('真实归档 11 个，取索引最新 10 个，不按末条消息时间排序，索引副本同步', () async {
    expect(kChatArchiveBackupVersion, chatArchiveVersion);
    final newestFirst = <ChatSessionSummary>[];
    for (var i = 1; i <= 11; i++) {
      await history.append(
        ChatHistoryEntry(
          id: 'm$i',
          role: 'user',
          text: '第 $i 次归档',
          createdAt: DateTime.fromMillisecondsSinceEpoch(100 - i),
        ),
      );
      newestFirst.insert(0, (await history.archiveCurrent())!);
    }
    for (final topic in newestFirst) {
      final stamp = parseChatArchiveStamp(topic.id);
      expect(stamp, isNotNull);
      expect(stamp!.micros, greaterThan(0));
      expect('a${stamp.micros}_${stamp.sequence}', topic.id);
    }
    final before = raw.disk;
    raw.readLog.clear();
    final result = await service.exportBackup();
    final value = _archives(result);
    final topics = (value['archives'] as List<dynamic>).cast<_Json>();
    final index =
        jsonDecode(before[StorageKeys.chatArchiveIndex]! as String) as _Json;
    expect(topics, hasLength(10));
    expect(topics.map((e) => e['id']), newestFirst.take(10).map((e) => e.id));
    expect(
      topics.map((e) => e['title']),
      newestFirst.take(10).map((e) => e.title),
    );
    expect(topics.first['updatedAt'], 89);
    expect(topics.last['updatedAt'], 98);
    expect(value['index'], <String, dynamic>{
      'version': 1,
      'sessions': newestFirst.take(10).map((e) => e.toJson()).toList(),
      'updatedAt': index['updatedAt'],
    });
    expect(result.chatArchivesTruncated, isFalse);
    expect(
      raw.readLog,
      contains(StorageKeys.chatArchiveKey(newestFirst.last.id)),
    );
    expect(raw.disk, before);
    // 即使第 11 个注定不会入包，也不能掩盖损坏。
    raw.seed(StorageKeys.chatArchiveKey(newestFirst.last.id), '{');
    await expectRejected();
  });

  test('附件与分页只保留白名单，去在途态，单条按字符截到 50000 并加标记', () async {
    final text = '${'字' * 49999}🧡';
    final entry = <String, dynamic>{
      ..._entry(1, '${text}tail'),
      'voiceDeliveryPending': true,
      'attachment': <String, dynamic>{
        'kind': 'image',
        'name': 'sample.jpg',
        'bytes': 60,
        'data': '不导出',
        'base64': '不导出',
        'content': '不导出',
        'pages': <dynamic>[
          <String, dynamic>{
            'path': 'p1',
            'width': 8,
            'height': 9,
            'content': '不导出',
          },
        ],
      },
    };
    final topic = _topic('a', [entry])..['extra'] = '不导出';
    seed([topic], rows: [_summary(topic)..['extra'] = '不导出']);
    final result = await service.exportBackup();
    final archive =
        (_archives(result)['archives'] as List<dynamic>).single as _Json;
    expect(archive, <String, dynamic>{
      'id': 'a',
      'title': '话题 a',
      'updatedAt': 1,
      'entries': <dynamic>[
        <String, dynamic>{
          ..._entry(1, '$text……（导出时已截断）'),
          'attachment': <String, dynamic>{
            'kind': 'image',
            'name': 'sample.jpg',
            'bytes': 60,
            'pages': <dynamic>[
              <String, dynamic>{'path': 'p1', 'width': 8, 'height': 9},
            ],
          },
        },
      ],
    });
    expect(result.json, isNot(contains('不导出')));
    expect(result.json, isNot(contains('voiceDeliveryPending')));
    expect(result.chatArchivesTruncated, isFalse);
    final current = sanitizeChatBackupEnvelope(topic);
    final archived = sanitizeChatArchiveEnvelope(topic);
    expect(current.ok, isTrue);
    expect(archived.ok, isTrue);
    expect(archived.envelope, current.envelope);
    expect(archived.truncated, current.truncated);
  });

  test('每个归档和当前会话各留最新 500 条，索引保留原标题并重算两端时间与条数', () async {
    final entries = List<_Json>.generate(502, (i) => _entry(i));
    final a = _topic('a', entries)..['title'] = '消息 0';
    final b = _topic('b', entries);
    seed([a, b]);
    raw.seed(
      StorageKeys.chat,
      jsonEncode(<String, dynamic>{
        'version': 1,
        'updatedAt': 501,
        'entries': entries,
      }),
    );
    final result = await service.exportBackup();
    final value = _archives(result);
    final kept = entries.skip(2).toList();
    expect(kept, hasLength(500));
    expect((_payload(result)['chat'] as _Json)['entries'], kept);
    for (final topic in (value['archives'] as List<dynamic>).cast<_Json>()) {
      expect(topic['entries'], kept);
    }
    expect(
      value['index'],
      _index([
        for (final topic in [a, b])
          <String, dynamic>{
            ..._summary(topic),
            'createdAt': 2,
            'messageCount': 500,
          },
      ]),
    );
    expect(result.chatTruncated, isTrue);
    expect(result.chatArchivesTruncated, isFalse);
  });

  test('合计超限只留最新两个完整话题，连同索引副本计算 UTF-8 字节和截断标记', () async {
    final entries = List<_Json>.generate(2, (i) => _entry(i, '话' * 32000));
    final topics = [
      for (final id in ['a', 'b', 'c', 'd']) _topic(id, entries),
    ];
    seed(topics);
    final result = await service.exportBackup();
    final value = _archives(result);
    final kept = (value['archives'] as List<dynamic>).cast<_Json>();
    expect(kept.map((e) => e['id']), ['a', 'b']);
    for (final topic in kept) {
      expect(topic['entries'], entries);
    }
    expect(value['index'], _index(topics.take(2).map(_summary).toList()));
    expect(_bytes([...kept, kept.last]), greaterThan(512 * 1024));
    expect(result.chatTruncated, isFalse);
    expect(result.chatArchivesTruncated, isTrue);
    expect(result.chatArchiveTruncation, ChatArchiveTruncation.partial);
    final manual = await ops.exportBackup();
    expect(manual.ok, isTrue);
    expect(manual.chatArchivesTruncated, isTrue);
    expect(manual.chatArchiveTruncation, ChatArchiveTruncation.partial);
    expect((jsonDecode(manual.json!) as _Json)['chat.archives'], value);
  });

  test('流式读取大归档，保留正文与索引有界，体积截断后仍校验最旧原件', () async {
    final ids = [for (var i = 1; i <= 18; i++) 'a${1000000 + i}_1'];
    final index = _index([
      for (final id in ids) _summary(_topic(id, [_entry(1), _entry(2)])),
    ]);
    for (final broken in [false, true]) {
      final read = <String>[];
      final retained = <int>[];
      final result = await buildChatArchivesBackup(index, (id) async {
        read.add(id);
        final last = _entry(2, '乙' * 50000);
        if (broken && id == ids.first) last['role'] = '';
        return _topic(id, [_entry(1, '甲' * 50000), last]);
      }, onRetainedBytes: retained.add);
      expect(read, ids.reversed.toList());
      expect(retained.length, broken ? ids.length - 1 : ids.length);
      expect(retained.first, greaterThan(300000));
      expect(retained, everyElement(lessThanOrEqualTo(512 * 1024)));
      expect(retained.toSet(), {retained.first});
      if (broken) {
        expect(result, isNull);
      } else {
        expect(result!.truncation, ChatArchiveTruncation.partial);
        expect((result.envelope['archives'] as List).single['id'], ids.last);
        expect(_bytes(result.envelope), retained.first);
      }
    }
  });

  test('固定大小归档读到第 9 和 25 份时，历史原件、被裁正文和编码缓冲可回收', () async {
    final ids = [for (var i = 25; i > 0; i--) 'a${1000000 + i}_1'];
    final index = _index([
      for (final id in ids) _summary(_topic(id, [_entry(1), _entry(2)])),
    ]);
    final originals = <WeakReference<_Json>>[];
    final cleaned = <WeakReference<List<_Json>>>[];
    final bodies = <WeakReference<_Json>>[];
    final buffers = <WeakReference<List<int>>>[];
    final sizes = <int>[];
    final samples = <int>[];

    Future<void> sample() async {
      // 宿主 VM 完成回收后再看可达对象。一次回收可能只是新生代收集，旧对象要再过
      // 一两轮才释放，所以等到下面四项都成立再断言；循环只保留一小段分配，超时明确失败。
      final watch = Stopwatch()..start();
      final ring = List<List<int>?>.filled(32, null);
      var i = 0;
      bool released() {
        // 下一次读取尚在 await，VM 可合法保留上一轮局部变量。更早的被裁正文均应释放。
        final history = originals.length - 1;
        return originals.take(history).every((ref) => ref.target == null) &&
            cleaned.take(history).where((ref) => ref.target != null).length ==
                1 &&
            bodies.take(history).where((ref) => ref.target != null).length ==
                1 &&
            buffers.every((ref) => ref.target == null);
      }

      do {
        final start = reachabilityBarrier;
        while (reachabilityBarrier == start) {
          if (watch.elapsed > const Duration(seconds: 5)) fail('宿主 VM 未完成回收');
          ring[i++ % ring.length] = List<int>.filled(32768, i);
          if (i % 8 == 0) await Future<void>.delayed(Duration.zero);
        }
      } while (!released() && watch.elapsed < const Duration(seconds: 5));
      expect(ring.first, isNotNull);
      final history = originals.length - 1;
      expect(
        originals.take(history).where((ref) => ref.target != null),
        isEmpty,
      );
      expect(cleaned.take(history).where((ref) => ref.target != null), [
        cleaned.first,
      ]);
      expect(bodies.take(history).where((ref) => ref.target != null), [
        bodies.first,
      ]);
      expect(buffers.where((ref) => ref.target != null), isEmpty);
      samples.add(originals.length);
    }

    final result = await buildChatArchivesBackup(
      index,
      (id) async {
        if (originals.length == 8 || originals.length == 24) await sample();
        final card = <String, dynamic>{'label': id};
        final topic = _topic(id, [
          _entry(1, '甲' * 50000)..['card'] = card,
          _entry(2, '乙' * 50000),
        ]);
        originals.add(WeakReference(topic));
        // 清洗器保留 card 引用，即使另一个集合只留消息行，也能观察到正文未释放。
        bodies.add(WeakReference(card));
        return topic;
      },
      onCleaned: (entries) => cleaned.add(WeakReference(entries)),
      onEncoded: (bytes) {
        buffers.add(WeakReference(bytes));
        sizes.add(bytes.length);
      },
    );
    expect(samples, [8, 24]);
    expect(originals, hasLength(25));
    expect(cleaned, hasLength(25));
    expect(sizes, hasLength(2));
    expect(sizes.first, greaterThan(300000));
    expect(sizes.last, greaterThan(512 * 1024));
    expect(
      (result!.envelope['archives'] as List).single['entries'],
      same(cleaned.first.target),
    );
  });

  test('包含索引时恰好 512 KiB 保留，多 1 字节即移除整个话题', () async {
    final entries = List<_Json>.generate(10, (i) => _entry(i, 'a' * 50000));
    entries.add(_entry(10, ''));
    final topic = _topic('boundary', entries);
    seed([topic]);
    final room = 512 * 1024 - _bytes(_archives(await service.exportBackup()));
    expect(room, inInclusiveRange(1, 49999));
    entries.last['text'] = 'x' * room;
    seed([topic]);
    final atLimit = await service.exportBackup();
    expect(_bytes(_archives(atLimit)), 512 * 1024);
    expect(atLimit.chatArchivesTruncated, isFalse);
    entries.last['text'] = 'x' * (room + 1);
    seed([topic]);
    final over = await service.exportBackup();
    expect(_archives(over)['archives'], isEmpty);
    expect(_archives(over)['index'], _index([]));
    expect(over.chatArchiveTruncation, ChatArchiveTruncation.all);
  });

  test('最新话题本身放不下时不拆消息也不回填旧话题，活动对话保持独立上限', () async {
    final entries = List<_Json>.generate(4, (i) => _entry(i, '话' * 50000));
    final huge = _topic('huge', entries);
    final current = sanitizeChatBackupEnvelope(huge);
    final archived = sanitizeChatArchiveEnvelope(huge);
    expect(current.truncated, isTrue);
    expect(current.envelope!['entries'], entries.skip(1).toList());
    expect(_bytes(current.envelope!), lessThanOrEqualTo(512 * 1024));
    expect(archived.envelope!['entries'], entries);
    expect(archived.truncated, isFalse);
    raw.seed(StorageKeys.chat, jsonEncode(huge));
    seed([
      huge,
      _topic('old', [_entry(4)]),
    ]);
    final result = await service.exportBackup();
    final payload = _payload(result);
    expect(_archives(result), <String, dynamic>{
      'version': 1,
      'archives': <dynamic>[],
      'index': _index([]),
    });
    expect(payload['chat'], {
      ...current.envelope!,
      'backupCoverage': {'text': false, 'list': true, 'archives': 'all'},
    });
    expect(
      _bytes(payload['chat'] as _Json),
      lessThanOrEqualTo(kChatBackupMaxBytes),
    );
    expect(payload['threshold'], 15);
    expect(payload['crossDomainLinks'], isEmpty);
    expect(result.chatTruncated, isTrue);
    expect(result.chatArchivesTruncated, isTrue);
    final manual = await ops.exportBackup();
    expect(manual.ok, isTrue);
    expect(manual.chatArchivesTruncated, isTrue);
    expect(manual.chatArchiveTruncation, ChatArchiveTruncation.all);
    raw.failReadKeys.add(StorageKeys.chatArchiveKey('old'));
    await expectRejected();
  });

  test('原件条数少于摘要判损坏，多于摘要保留全部消息并重算摘要', () async {
    final topic = _topic('a', [_entry(1), _entry(2)]);
    seed([topic], rows: [_summary(topic)..['messageCount'] = 3]);
    await expectRejected();
    seed(
      [topic],
      rows: [
        {..._summary(topic), 'messageCount': 1, 'updatedAt': 1},
      ],
    );
    final value = _archives(await service.exportBackup());
    expect(value['index'], _index([_summary(topic)]));
    expect(
      ((value['archives'] as List<dynamic>).single as _Json)['entries'],
      topic['entries'],
    );
  });

  test('索引读失败、未来版本、损坏行、重复或非法 id 均整包失败', () async {
    final topic = _topic('a', [_entry(1)]);
    final row = _summary(topic);
    seed([topic]);
    raw.failReadKeys.add(StorageKeys.chatArchiveIndex);
    await expectRejected();
    raw.failReadKeys.clear();
    for (final bad in <Object>[
      '{',
      'null',
      '[]',
      _index([row])..['version'] = 2,
      _index([row])..['sessions'] = '坏',
      _index([row, <String, dynamic>{}]),
      _index([row, row]),
      _index([
        {...row, 'messageCount': -1},
      ]),
      _index([
        {...row, 'id': '../bad'},
      ]),
    ]) {
      raw.seed(StorageKeys.chatArchiveIndex, bad);
      await expectRejected();
    }
    expect(raw.readLog, isNot(contains(StorageKeys.chatArchiveKey('../bad'))));
    final manual = await ops.exportBackup();
    expect(manual.ok, isFalse);
    expect(manual.json, isNull);
    expect(manual.reason, '归档话题读不出来，导出没完成。');
  });

  test('原件缺席、IO 失败、损坏、版本过高或部分消息无效均拒绝整包，保留原盘', () async {
    final topic = _topic('a', [_entry(1), _entry(2)]);
    seed([
      _topic('good', [_entry(3)]),
      topic,
    ]);
    final key = StorageKeys.chatArchiveKey('a');
    raw.failReadKeys.add(key);
    await expectRejected();
    raw.failReadKeys.clear();
    expect(await raw.remove(key), isTrue);
    await expectRejected();
    for (final bad in <Object>[
      '{',
      'null',
      '[]',
      {...topic, 'version': 2},
      {...topic, 'version': '1'},
      {...topic, 'id': 'other'},
      {...topic, 'title': ''},
      {...topic, 'entries': '坏'},
      {
        ...topic,
        'entries': [
          _entry(1),
          <String, dynamic>{'createdAt': 2},
        ],
      },
      {
        ...topic,
        'entries': [null, _entry(2)],
      },
    ]) {
      raw.seed(key, bad);
      await expectRejected();
    }
  });
}
