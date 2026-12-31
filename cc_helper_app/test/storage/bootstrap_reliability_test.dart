import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/bootstrap.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory root;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('cc-bootstrap-');
    setDB(null);
  });
  tearDown(() async {
    setDB(null);
    await root.delete(recursive: true);
  });

  test('CC-0005 超时后重试和原装载共享结果，迟到的首次装载保存设备标识', () async {
    final directory = Completer<Directory>();
    var attempts = 0;
    final boot = await bootstrapStorage(
      documentsDirectory: () {
        attempts++;
        return directory.future;
      },
      timeout: const Duration(milliseconds: 10),
    );
    final session = boot.session;
    expect(session.status.value.timedOut, isTrue);
    expect(boot.state.state, 'initializing');
    expect(boot.waitingForStorage, isTrue);
    expect(boot.backgroundSession, isNull);
    expect(boot.degradedReason, contains('超时'));
    var completed = 0;
    session.status.addListener(() {
      if (!session.status.value.loading) completed++;
    });
    final retry = session.reloadFromDisk();
    final other = session.load();
    directory.complete(root);
    expect(await retry, same(await other));
    expect(boot.state, same(await session.reloadFromDisk()));
    expect(boot.degraded, isFalse);
    expect(boot.waitingForStorage, isFalse);
    expect(boot.backgroundSession, same(session));
    expect(session.status.value.timedOut, isFalse);
    expect(completed, 1);
    expect(attempts, 1);
    final read = await FileRawStore(root).read(StorageKeys.main);
    expect(jsonDecode(read.value! as String)['deviceId'], getDB()!['deviceId']);
  });

  test('CC-0014 目录失败时读写均被拒，原会话重试找回原数据，新写入重启可见', () async {
    final files = FileRawStore(root);
    await files.write(StorageKeys.main, {
      ...coreDefaults(),
      'deviceId': 'original',
      'threshold': 15,
    });
    var attempts = 0;
    final boot = await bootstrapStorage(
      documentsDirectory: () async {
        if (++attempts == 1) throw const FileSystemException();
        return root;
      },
    );
    final service = boot.session.service;
    expect(boot.degradedReason, contains('文档目录不可用'));
    expect(boot.waitingForStorage, isTrue);
    expect(boot.backgroundSession, isNull);
    expect(service.canWrite, isFalse);
    expect(
      (await service.rawStore.read(StorageKeys.main)).state,
      RawReadState.ioError,
    );
    expect(await service.rawStore.write('test', 'blocked'), isFalse);
    expect(await service.rawStore.remove(StorageKeys.main), isFalse);
    await expectLater(
      defaultTodoCompleteJournal(store: service.todoStore),
      throwsA(isA<FileSystemException>()),
    );
    expect(attempts, 1);
    expect((await boot.session.reloadFromDisk()).writable, isTrue);
    expect(attempts, 2);
    expect(boot.backgroundSession, same(boot.session));
    final journal = await defaultTodoCompleteJournal(store: service.todoStore);
    expect(File(journal.path).parent.path, root.path);
    expect(boot.degraded, isFalse);
    expect(getDB()!['threshold'], 15);
    getDB()!['threshold'] = 3;
    expect(await service.save(getDB()!), isTrue);
    final next = await bootstrapStorage(documentsDirectory: () async => root);
    expect(next.state.db!['threshold'], 3);
    expect(next.state.db!['deviceId'], 'original');
    expect((await files.read('test')).state, RawReadState.absent);
  });
}
