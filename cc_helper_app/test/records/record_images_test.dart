import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/record_image_names.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

const _a = 'ri_a.jpg';
const _b = 'ri_b.png';
const _c = 'ri_c.webp';

ChatAttachment _image(String path) => ChatAttachment(
  kind: AttachmentKind.image,
  name: 'photo.jpg',
  bytes: 1,
  path: path,
  width: 1,
  height: 1,
);

void main() {
  group('记录图片引用规则', () {
    test('旧记录无字段为空，非法路径和重复项读取时被忽略', () {
      expect(normalizeRecordImageNames(null), isEmpty);
      expect(
        normalizeRecordImageNames(<dynamic>[
          '../../../private.jpg',
          'https://example.invalid/a.jpg',
          '/absolute/a.jpg',
          _a,
          _a,
          _b,
          _c,
          'ri_d.jpg',
        ]),
        <String>[_a, _b, _c],
      );
      expect(isRecordImageName('ri_a.jpg'), isTrue);
      expect(isRecordImageName('a.jpg'), isFalse);
    });

    test('写入口拒绝超过三张、非法名与重复项，空列表允许', () {
      expect(recordImagesWritable(<String>[]), isTrue);
      expect(recordImagesWritable(<String>[_a, _b, _c]), isTrue);
      expect(recordImagesWritable(<String>[_a, _b, _c, 'ri_d.jpg']), isFalse);
      expect(recordImagesWritable(<String>[_a, _a]), isFalse);
      expect(recordImagesWritable(<String>['../a.jpg']), isFalse);
    });
  });

  group('四类记录的读写保留图片', () {
    late FakeRawStore disk;
    late StorageSession session;
    late ToolServices services;

    setUp(() async {
      setDB(null);
      disk = FakeRawStore();
      final queue = SerialWriteQueue();
      final storage = StorageService(
        rawStore: disk,
        todoStore: TodoStore(rawStore: disk, queue: queue),
        queue: queue,
      );
      session = StorageSession(storage);
      await session.load();
      services = buildPersistedToolServices(session: session);
    });

    test('物品和记账新增、编辑、清空都能从磁盘读回', () async {
      final item = await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: '',
          categoryName: '未分类',
          directExpiryDate: '2026-12-31',
          images: <String>[_a, _b],
        ),
      );
      expect(item.images, <String>[_a, _b]);
      await services.expiry.update(item.copyWith(images: <String>[_b]));
      expect((await services.expiry.find(item.id))!.images, <String>[_b]);
      await services.expiry.update(item.copyWith(images: const <String>[]));
      expect((await services.expiry.find(item.id))!.images, isEmpty);

      final ledger = await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-20',
          images: <String>[_c],
        ),
      );
      expect(ledger.images, <String>[_c]);
      await services.ledger.update(ledger.copyWith(images: const <String>[]));
      expect((await services.ledger.find(ledger.id))!.images, isEmpty);
    });

    test('待办新增、编辑、完成、撤销和重复生成都保留图片', () async {
      final created = await services.todo.add(
        const TodoRecord(id: '', title: '复查', images: <String>[_a, _b]),
      );
      await services.todo.update(created.copyWith(images: <String>[_b, _c]));
      final completed = await services.todo.complete(created.id);
      expect(completed, isNull);
      expect((await services.todo.find(created.id))!.images, <String>[_b, _c]);
      expect(await services.todo.undo(created.id), isTrue);
      expect((await services.todo.find(created.id))!.images, <String>[_b, _c]);

      final repeating = await services.todo.add(
        const TodoRecord(
          id: '',
          title: '日报',
          dueDate: '2026-12-20',
          repeat: 'daily',
          images: <String>[_a],
        ),
      );
      final next = await services.todo.complete(repeating.id);
      expect(next!.images, <String>[_a]);
    });

    test('日程命令保存、编辑、清空图片，存储归一化忽略非法引用', () async {
      final commands = services.scheduleCommands!;
      final added = await commands.add(
        title: '体检',
        startDate: '2026-12-20',
        images: const <String>[_a, _b],
      );
      expect(added.ok, isTrue);
      final id =
          ((added.data! as Map<String, dynamic>)['event'] as Map)['id']
              as String;
      var state = await session.service.scheduleStore.loadState();
      expect(state.events.single.images, <String>[_a, _b]);

      final edited = await commands.update(id, images: <String>[_c]);
      expect(edited.ok, isTrue);
      state = await session.service.scheduleStore.loadState();
      expect(state.events.single.images, <String>[_c]);

      final rejected = await commands.update(
        id,
        images: const <String>[_a, _a],
      );
      expect(rejected.ok, isFalse);
      expect(rejected.reason, errScheduleImagesInvalid);
      final cleared = await commands.update(id, images: const <String>[]);
      expect(cleared.ok, isTrue);
      state = await session.service.scheduleStore.loadState();
      expect(state.events.single.images, isEmpty);
    });

    test('备份只携带引用摘要，恢复后仍能识别缺失图片', () async {
      await services.todo.add(
        const TodoRecord(id: '', title: '备份检查', images: <String>[_a]),
      );
      final exported = await session.service.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final json = exported.json!;
      final decoded = jsonDecode(json) as Map<String, dynamic>;
      final todo = decoded['todo'] as Map<String, dynamic>;
      final tasks = todo['tasks'] as List<dynamic>;
      expect((tasks.single as Map)['images'], <String>[_a]);
      expect(todo.containsKey('bytes') || todo.containsKey('base64'), isFalse);
      expect(json, isNot(contains('data:image')));

      final targetStore = FakeRawStore();
      final targetQueue = SerialWriteQueue();
      final target = StorageSession(
        StorageService(
          rawStore: targetStore,
          todoStore: TodoStore(rawStore: targetStore, queue: targetQueue),
          queue: targetQueue,
        ),
      );
      await target.load();
      final ops = DataOps(
        session: target,
        keyStore: FileKeyStore(
          rawStore: targetStore,
          secureStore: FakeSecureSecretStore(),
        ),
        chatHistory: PersistedChatHistorySource(rawStore: targetStore),
      );
      final restored = await ops.restoreBackup(json);
      expect(restored.ok, isTrue, reason: restored.reason);
      final tasksAfter = await target.service.todoStore.loadState();
      expect(tasksAfter.tasks.single['images'], <String>[_a]);
    });
  });

  group('记录图片文件存储', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('cc-record-images-');
    });

    tearDown(() async {
      await tmp.delete(recursive: true);
    });

    test('导入复制为私有文件，放弃草稿仅删本次新增，缺文件状态可区分', () async {
      final source = File('${tmp.path}${Platform.pathSeparator}source.jpg');
      await source.writeAsBytes(<int>[1, 2, 3]);
      final store = RecordImageStore(directory: () async => tmp);
      final name = await store.importImage(_image(source.path));
      expect(isRecordImageName(name), isTrue);
      expect(await store.deleteImage('ri_missing.jpg'), isFalse);
      final imported = Directory(
        '${tmp.path}${Platform.pathSeparator}record_images',
      ).listSync().whereType<File>().single;
      expect(await imported.readAsBytes(), <int>[1, 2, 3]);
      await store.discardNew(<String>[name!]);
      expect(await imported.exists(), isFalse);
      expect(await store.deleteImage('../outside.jpg'), isFalse);
    });

    test('清理不误删仍被另一条记录共享的文件', () async {
      final store = RecordImageStore(directory: () async => tmp);
      final source = File('${tmp.path}${Platform.pathSeparator}src.jpg');
      await source.writeAsBytes(<int>[1]);
      final shared = (await store.importImage(_image(source.path)))!;
      final only = (await store.importImage(_image(source.path)))!;
      await deleteUnreferencedRecordImages(
        store,
        <String>[shared, only],
        <String>{shared},
      );
      final files = Directory(
        '${tmp.path}${Platform.pathSeparator}record_images',
      ).listSync().whereType<File>().map((File f) => f.uri.pathSegments.last);
      expect(files, <String>[shared]);
      expect(only, isNot(shared));
    });

    test('引用查询遇到任一域失败时返回空未知且清理不删除文件', () async {
      final source = File('${tmp.path}${Platform.pathSeparator}src.jpg');
      await source.writeAsBytes(<int>[1]);
      final store = RecordImageStore(directory: () async => tmp);
      final name = (await store.importImage(_image(source.path)))!;
      final referenced = await referencedRecordImages(
        expiry: () async => <String>[],
        ledger: () async => throw StateError('read failed'),
        todo: () async => <String>[],
        schedule: () async => <String>[],
      );
      expect(referenced, isNull);
      await deleteUnreferencedRecordImages(store, <String>[name], referenced);
      final files = Directory(
        '${tmp.path}${Platform.pathSeparator}record_images',
      ).listSync().whereType<File>().map((File f) => f.uri.pathSegments.last);
      expect(files, <String>[name]);
    });
  });

  test('核心规则容器保持旧形状且带图时原样往返', () {
    final ledger = ledgerMakeEntry(<String, dynamic>{
      'amountFen': 100,
      'type': 'expense',
      'categoryId': 'food',
      'date': '2026-12-20',
      'images': <String>[_a],
    })!;
    expect(ledger['images'], <String>[_a]);
    expect(
      ledgerEditEntry(ledger, <String, dynamic>{
        'images': <String>[],
      })['images'],
      isEmpty,
    );
    final task = todoMakeTask(<String, dynamic>{'title': '旧任务'});
    expect(task.containsKey('images'), isFalse);
    final event = ScheduleEvent.fromMap(<String, dynamic>{
      'id': 's1',
      'title': '旧日程',
      'startDate': '2026-12-20',
      'images': <String>[_b],
    });
    expect(event.images, <String>[_b]);
    expect(jsonDecode(jsonEncode(event.toMap()))['images'], <String>[_b]);
  });
}
