import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/core_logic/core/core.dart'
    show coreExportPayload, setDB;
import 'package:cc_helper_app/storage/auto_backup_store.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _UnreadableBackup extends FileRawStore {
  _UnreadableBackup(super.directory);

  @override
  Future<RawRead> read(String key) async => const RawRead(RawReadState.ioError);
}

class _PruneFailure extends FileRawStore {
  _PruneFailure(super.directory);

  final attempts = <String>[];

  @override
  Future<bool> remove(String key) async {
    attempts.add(key);
    return false;
  }
}

void main() {
  SharedPreferences.setMockInitialValues({});
  late Directory documents;
  late Directory backups;
  late SerialWriteQueue queue;
  late AutoBackupStore store;

  AutoBackupStore openStore() =>
      AutoBackupStore(queue: queue, documentsDirectory: () async => documents);

  DateTime time(int day) => DateTime(2026, 1, day, 3, 4, 5);

  File package(int day) => File(
    '${backups.path}/cc-helper-backup-202601${day.toString().padLeft(2, '0')}-030405.json',
  );

  Future<void> save(int day, {int? keep}) async {
    final json = '{"day":$day}';
    final result = keep == null
        ? await store.write(json, now: time(day))
        : await store.write(json, now: time(day), keep: keep);
    expect(result.ok, isTrue, reason: result.reason);
    expect(await package(day).readAsString(), json);
  }

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('cc_auto_backup_');
    backups = Directory('${documents.path}/auto_backups');
    queue = SerialWriteQueue();
    store = openStore();
  });

  tearDown(() async {
    await queue.drain();
    await documents.delete(recursive: true);
  });

  test('首次查询不创建目录，空目录与目录读取失败分态', () async {
    final first = await store.list();
    expect(first.ok, isTrue);
    expect(first.lastBackupAt, isNull);
    expect(first.count, 0);
    expect(await backups.exists(), isFalse);

    await backups.create();
    final empty = await store.list();
    expect(empty.ok, isTrue);
    expect(empty.timestamps, isEmpty);
    expect(empty.lastBackupAt, isNull);
    await backups.delete();
    await File(backups.path).writeAsString('占位');
    final failed = await store.list();
    expect(failed.ok, isFalse);
    expect(failed.reason, 'autoBackupReadFailed');
    expect(failed.count, isNull);
    expect(failed.timestamps, isNull);
  });

  test('文件名精确到本地秒，原文逐字写入，重建实例仅凭目录推导时间和份数', () async {
    const text = '{"notes": ["备份测试"]}\n';
    final saved = await store.write(
      text,
      now: DateTime(2026, 1, 2, 3, 4, 5, 678),
    );
    expect(saved.ok, isTrue);
    expect(saved.lastBackupAt, time(2));
    expect(await package(2).readAsString(), text);
    expect(await documents.list().map((e) => e.path).toList(), [backups.path]);
    expect(await backups.list().map((e) => e.path).toList(), [package(2).path]);

    await package(2).rename(package(9).path);
    final listed = await openStore().list();
    expect(listed.ok, isTrue);
    expect(listed.count, 1);
    expect(listed.lastBackupAt, time(9));
    await package(9).delete();
    expect((await store.list()).lastBackupAt, isNull);
  });

  test('默认四份，第五份只删文件名最早的包，忽略写入顺序与修改时间', () async {
    for (final day in [3, 1, 4, 2]) {
      await save(day);
    }
    await package(1).setLastModified(DateTime(2030));
    await package(3).setLastModified(DateTime(2020));
    expect((await store.list()).count, 4);
    await save(5);
    expect(await package(1).exists(), isFalse);
    expect((await openStore().list()).timestamps, [
      time(5),
      time(4),
      time(3),
      time(2),
    ]);
    for (final day in [2, 3, 4, 5]) {
      expect(await package(day).readAsString(), '{"day":$day}');
    }
  });

  for (final keep in [2, 8]) {
    test('保留 $keep 份，在上限内一份不删，超过上限精确保留最新 $keep 份', () async {
      for (var day = 1; day <= keep; day++) {
        await save(day, keep: keep);
      }
      expect((await store.list()).count, keep);
      expect(await package(1).exists(), isTrue);
      await save(keep + 1, keep: keep);
      final listed = await openStore().list();
      expect(listed.count, keep);
      expect(listed.timestamps, List.generate(keep, (i) => time(keep + 1 - i)));
      expect(await package(1).exists(), isFalse);
    });
  }

  test('从八份降为两份时一次滚动到上限，非法档位不触发写入或删除', () async {
    for (var day = 1; day <= 8; day++) {
      await save(day, keep: 8);
    }
    await save(9, keep: 2);
    final invalid = await store.write('{}', now: time(10), keep: 1);
    expect(invalid.ok, isFalse);
    expect(invalid.reason, 'autoBackupInvalidKeep');
    expect((await store.list()).timestamps, [time(9), time(8)]);
    expect(await backups.list().length, 2);
  });

  test('原子写重命名失败，已有包逐一原样保留，无半包或临时文件', () async {
    await save(1, keep: 2);
    await save(2, keep: 2);
    // 用同名目录挡住 FileRawStore 的最终 rename，真正走到写盘失败分支。
    await Directory(package(3).path).create();
    final failed = await store.write('{}', now: time(3), keep: 2);
    expect(failed.ok, isFalse);
    expect(failed.reason, 'autoBackupWriteFailed');
    expect((await openStore().list()).timestamps, [time(2), time(1)]);
    expect(await package(1).readAsString(), '{"day":1}');
    expect(await package(2).readAsString(), '{"day":2}');
    expect(await backups.list().where((e) => e is File).length, 2);
  });

  test('写入后无法读回时清掉新包并原样保留旧包', () async {
    await save(1, keep: 2);
    await save(2, keep: 2);
    final failing = AutoBackupStore(
      queue: queue,
      openFiles: () async => _UnreadableBackup(backups),
    );
    final result = await failing.write('{}', now: time(3), keep: 2);
    expect(result.reason, 'autoBackupWriteFailed');
    expect(await package(3).exists(), isFalse);
    expect(await package(1).readAsString(), '{"day":1}');
    expect(await package(2).readAsString(), '{"day":2}');
  });

  test('新包已落盘但删除最旧包失败，重扫真实目录，下次成功滚动收敛', () async {
    await save(1, keep: 2);
    await save(2, keep: 2);
    final files = _PruneFailure(backups);
    final failing = AutoBackupStore(queue: queue, openFiles: () async => files);
    final result = await failing.write('{"day":3}', now: time(3), keep: 2);
    expect(result.ok, isFalse);
    expect(result.reason, 'autoBackupPruneFailed');
    expect(files.attempts, ['cc-helper-backup-20260101-030405']);
    expect(result.lastBackupAt, time(3));
    expect(result.timestamps, [time(3), time(2), time(1)]);
    expect(result.count, await backups.list().length);
    expect((await openStore().list()).timestamps, result.timestamps);
    for (final day in [1, 2, 3]) {
      expect(await package(day).readAsString(), '{"day":$day}');
    }
    await save(4, keep: 2);
    expect((await openStore().list()).timestamps, [time(4), time(3)]);
    expect(await backups.list().length, 2);
    expect(await package(3).readAsString(), '{"day":3}');
  });

  test('同秒并发不会覆盖首份，回拨到保留窗口之前不假报已保存', () async {
    final writes = await Future.wait([
      store.write('{"first":true}', now: time(2), keep: 2),
      openStore().write('{}', now: time(2), keep: 2),
    ]);
    expect(writes.first.ok, isTrue);
    expect(writes.last.reason, 'autoBackupNameConflict');
    expect(await package(2).readAsString(), '{"first":true}');
    await save(3, keep: 2);
    final old = await store.write('{}', now: time(1), keep: 2);
    expect(old.ok, isFalse);
    expect(old.reason, 'autoBackupInvalidTime');
    expect((await store.list()).timestamps, [time(3), time(2)]);
  });

  test('仅轮转目录内的合法备份包，保留其他文件、链接、子目录和目录外同名包', () async {
    await backups.create();
    final outside = File(
      '${documents.path}/cc-helper-backup-20260102-030405.json',
    );
    final extra = <File>[
      outside,
      File('${backups.path}/cc-helper-backup-20250230-030405.json'),
      File('${backups.path}/cc-helper-backup-20260102-240000.json'),
      File('${backups.path}/cc-helper-backup-20260102-030405.json.other.tmp'),
      File('${backups.path}/cc_helper_backup_20260102_030405.json'),
      File('${backups.path}/attachments/cc-helper-backup-20260102-030405.json'),
    ];
    for (final file in extra) {
      await file.create(recursive: true);
      await file.writeAsString('保留');
    }
    final link = await Link(package(1).path).create(outside.path);
    expect((await store.list()).timestamps, isEmpty);
    for (final day in [2, 3, 4]) {
      await save(day, keep: 2);
    }
    expect((await store.list()).timestamps, [time(4), time(3)]);
    expect(await package(2).exists(), isFalse);
    expect(await link.exists(), isTrue);
    for (final file in extra) {
      expect(await file.readAsString(), '保留');
    }
  });

  test('自动备份目录本身是链接时拒绝列举与写入，不触碰附件目录', () async {
    final attachments = await Directory('${documents.path}/attachments')
        .create();
    await Link(backups.path).create(attachments.path);
    expect((await store.list()).reason, 'autoBackupReadFailed');
    expect((await store.write('{}', now: time(1))).ok, isFalse);
    expect(await attachments.list().isEmpty, isTrue);
  });

  test('真实导出原样落盘，精确匹配 25 键且无密钥，clearAll 后备份与时间仍在', () async {
    setDB(null);
    addTearDown(() => setDB(null));
    final raw = FileRawStore(documents);
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    expect((await service.load()).writable, isTrue);
    // 仅在临时目录对应槽位写入非密钥标记，确认导出产物不含该字段或内容。
    expect(await raw.write(StorageKeys2.aiKey, 'private-slot-marker'), isTrue);
    final exported = await service.exportBackup(time(2).millisecondsSinceEpoch);
    expect(exported.ok, isTrue, reason: exported.reason);
    final written = await store.write(exported.json!, now: time(2));
    expect(written.ok, isTrue, reason: written.reason);
    final text = await package(2).readAsString();
    expect(text, exported.json);
    final payload = jsonDecode(text) as Map<String, dynamic>;
    const coreKeys = <String>{
      'schemaVersion',
      'exportedAt',
      'threshold',
      'notify',
      'dnd',
      'analytics',
      'categories',
      'items',
      'weights',
      'weightSettings',
      'ledgerEntries',
    };
    final core = jsonDecode(coreExportPayload()) as Map<String, dynamic>;
    expect(core.keys.toSet(), coreKeys);
    expect(payload.length, 25);
    expect(payload.keys.toSet(), <String>{'settings',
      ...coreKeys,
      'todo',
      'personalMemory',
      'preferences',
      'weeklySummaries',
      'notes',
      'habits',
      'chat',
      'schedule',
      'sleep',
      'ledgerBudget',
      'scheduledTasks',
      'crossDomainLinks',
      'chat.archives',
    });
    expect(text, isNot(contains(StorageKeys2.aiKey)));
    expect(text, isNot(contains('private-slot-marker')));
    expect(payload, isNot(contains('aiKey')));
    expect(payload, isNot(contains('apiKey')));

    final cleared = await service.clearAll();
    expect(cleared.ok, isTrue, reason: cleared.reason);
    expect((await raw.read(StorageKeys2.aiKey)).state, RawReadState.present);
    expect(await package(2).readAsString(), text);
    expect((await openStore().list()).timestamps, [time(2)]);
  });
}
