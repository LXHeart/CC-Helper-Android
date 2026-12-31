import 'dart:convert';
import 'dart:io';

import '../support/sample_image.dart';

import 'package:shared_preferences/shared_preferences.dart';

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
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/image_bundle.dart';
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

    test('无文件后端的内存会话仍能往返记录引用', () async {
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

  group('五类图片的完整备份', () {
    late Directory tmp;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tmp = await Directory.systemTemp.createTemp('cc-image-backup-');
    });
    tearDown(() async {
      setDB(null);
      await tmp.delete(recursive: true);
    });
    Future<DataOps> open(String id) async {
      setDB(null);
      final raw = FileRawStore(Directory('${tmp.path}/$id/docs'));
      final queue = SerialWriteQueue();
      final session = StorageSession(
        StorageService(
          rawStore: raw,
          todoStore: TodoStore(rawStore: raw, queue: queue),
          queue: queue,
          imageSupportDirectory: () async => Directory('${tmp.path}/$id'),
        ),
      );
      await session.load();
      return DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: raw,
          secureStore: FakeSecureSecretStore(),
        ),
        chatHistory: PersistedChatHistorySource(rawStore: raw),
      );
    }

    Future<String> send(DataOps ops, String id) async {
      final temp = File('${tmp.path}/cache/attachments/$id.jpg');
      await temp.create(recursive: true);
      await temp.writeAsBytes(sampleImage(id));
      final path = retainChatImage(
        chatImageDirectory(ops.storage.rawStore)!,
        temp.path,
      );
      await ops.chatHistory!.append(
        ChatHistoryEntry(
          id: id,
          role: 'user',
          text: '图片',
          createdAt: DateTime.now(),
          attachments: [_image(path).toJson()],
        ),
      );
      expect(ops.chatHistory!.lastError, isNull);
      return path;
    }

    test('CC-0280 正常合成图能预检，合法编码的非图片明确报出图片名且零写入', () async {
      final source = await open('source');
      final repo = buildPersistedToolServices(session: source.session);
      final file = File('${tmp.path}/source/record_images/$_a');
      await file.create(recursive: true);
      await file.writeAsBytes(sampleImage(_a));
      await repo.todo.add(const TodoRecord(id: '', title: '图片', images: [_a]));
      final good = (await source.exportBackup()).json!;
      final dest = await open('dest');
      final old = await send(dest, 'old');
      expect((await dest.inspectBackupJson(good)).ok, isTrue);
      final data = jsonDecode(good);
      data['imageFiles'][_a] = base64Encode([
        255,
        216,
        255,
        ...utf8.encode('伪造头尾' * 30),
        255,
        217,
      ]);
      expect(
        (await dest.inspectBackupJson(jsonEncode(data))).reason,
        contains(_a),
      );
      data['imageFiles'][_a] = base64Encode(utf8.encode('纯文本' * 30));
      final invalid = jsonEncode(data);
      for (final op in [dest.inspectBackupJson, dest.restoreBackup]) {
        final result = await op(invalid);
        expect(result.ok, isFalse);
        expect(result.reason, contains(_a));
        expect(result.reason, contains('待办第1条'));
        expect(await File(old).readAsBytes(), sampleImage('old'));
        expect(
          Directory('${tmp.path}/dest/record_images').existsSync(),
          isFalse,
        );
        expect(
          await buildPersistedToolServices(session: dest.session).todo.list(),
          isEmpty,
        );
      }
    });

    test('CC-0013 图片编码后超过导入上限，不导出不可恢复的备份，不删原图', () async {
      final source = await open('large');
      final repo = buildPersistedToolServices(session: source.session);
      final file = File('${tmp.path}/large/record_images/$_a');
      await file.create(recursive: true);
      final handle = await file.open(mode: FileMode.write);
      await handle.truncate(48 * 1024 * 1024);
      await handle.close();
      await repo.todo.add(const TodoRecord(id: '', title: '超限', images: [_a]));
      for (final rescue in [false, true]) {
        final result = await source.exportBackup(rescue: rescue);
        expect(result.ok, isFalse);
        expect(result.json, isNull);
        expect(result.reason, contains('64 MiB'));
        expect(await file.length(), 48 * 1024 * 1024);
      }
    });

    test('CC-0016 完整导出报告缺图，救援备份恢复所有文字和其余图片', () async {
      final source = await open('source');
      final repo = buildPersistedToolServices(session: source.session);
      final file = File('${tmp.path}/source/record_images/$_a');
      await file.create(recursive: true);
      await file.writeAsBytes(sampleImage('kept'));
      await repo.todo.add(
        const TodoRecord(id: '', title: '买菜', images: [_a, _b]),
      );
      await repo.todo.add(const TodoRecord(id: '', title: '文字记录'));
      final strict = await source.exportBackup();
      expect(strict.ok, isFalse);
      expect(strict.json, isNull);
      expect(strict.missingImages, ['待办 · 买菜']);
      final rescue = await source.exportBackup(rescue: true);
      final json = rescue.json!;
      expect(jsonDecode(json)['missingImages'], 1);
      expect(json, isNot(contains(_b)));
      expect((await source.exportBackup()).ok, isFalse);
      final dest = await open('dest');
      final preview = await dest.inspectBackupJson(json);
      expect(preview.lines.join(), contains('救援备份缺少 1 张图片'));
      expect((await dest.restoreBackup(json)).ok, isTrue);
      final restored = await buildPersistedToolServices(session: dest.session)
          .todo
          .list();
      expect(restored.map((r) => r.title), unorderedEquals(['买菜', '文字记录']));
      final name = restored.firstWhere((r) => r.title == '买菜').images.single;
      expect(
        await File('${tmp.path}/dest/record_images/$name').readAsBytes(),
        sampleImage('kept'),
      );
    });

    test('跨目录还原四类业务记录及活动和归档聊天，预检不写盘，图片损坏回滚', () async {
      final source = await open('source');
      final repo = buildPersistedToolServices(session: source.session);
      const names = [_a, _b, _c, 'ri_d.jpg'];
      for (final name in names) {
        final file = File('${tmp.path}/source/record_images/$name');
        await file.create(recursive: true);
        await file.writeAsBytes(sampleImage(name));
      }
      await repo.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: '',
          categoryName: '未分类',
          directExpiryDate: '2027-01-01',
          images: [_a],
        ),
      );
      await repo.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 100,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-20',
          images: [_b],
        ),
      );
      await repo.todo.add(const TodoRecord(id: '', title: '买菜', images: [_c]));
      await repo.scheduleCommands!.add(
        title: '开会',
        startDate: '2027-01-01',
        images: [names.last],
      );
      await send(source, 'archive');
      final archived = await source.chatHistory!.archiveCurrent();
      await send(source, 'active');
      await Directory('${tmp.path}/cache').delete(recursive: true);
      final exported = await source.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final json = exported.json!;
      expect(json, isNot(contains(tmp.path)));
      final bad = jsonDecode(json) as Map<String, dynamic>;
      final files = bad['imageFiles'] as Map<String, dynamic>;
      expect(files, hasLength(6));
      files[files.keys.last] = '!';
      final dest = await open('dest');
      final old = await send(dest, 'old');
      expect((await dest.inspectBackupJson(json)).ok, isTrue);
      final records = Directory('${tmp.path}/dest/record_images');
      expect(records.existsSync(), isFalse);
      expect((await dest.restoreBackup(jsonEncode(bad))).ok, isFalse);
      expect(records.listSync(), isEmpty);
      expect(File(old).existsSync(), isTrue);
      final result = await dest.restoreBackup(json);
      expect(result.ok, isTrue, reason: result.reason);
      expect(File(old).existsSync(), isFalse);
      final restored = buildPersistedToolServices(session: dest.session);
      final images = [
        (await restored.expiry.list()).single.images.single,
        (await restored.ledger.list()).single.images.single,
        (await restored.todo.list()).single.images.single,
        (await dest.storage.scheduleStore.loadState())
            .events
            .single
            .images
            .single,
      ];
      for (var i = 0; i < 4; i++) {
        expect(images[i], isNot(names[i]));
        expect(
          await File('${records.path}/${images[i]}').readAsBytes(),
          sampleImage(names[i]),
        );
      }
      final history = PersistedChatHistorySource(
        rawStore: dest.storage.rawStore,
      );
      final active = File(
        (await history.loadOlder()).entries.single.attachments.single['path']!
            as String,
      );
      final saved = File(
        (await history.loadArchive(archived!.id))
                .single
                .attachments
                .single['path']!
            as String,
      );
      expect(await active.readAsBytes(), sampleImage('active'));
      expect(await saved.readAsBytes(), sampleImage('archive'));
      await history.clear();
      expect(active.existsSync(), isFalse);
      expect(saved.existsSync(), isTrue);
      await history.deleteArchive(archived.id);
      expect(saved.existsSync(), isFalse);
    });
    test('删除一条不误删其他消息，拒绝外部路径', () async {
      final ops = await open('delete');
      final a = await send(ops, 'a');
      final b = await send(ops, 'b');
      await ops.chatHistory!.remove('a');
      expect(File(a).existsSync(), isFalse);
      expect(File(b).existsSync(), isTrue);
      final data = {
        'chat': {
          'entries': [
            {
              'attachments': [_image('../other.jpg').toJson()],
            },
          ],
        },
      };
      expect(
        ImageBundle(
          chatImageDirectory(ops.storage.rawStore)!,
          () async => tmp,
        ).restore(data, commit: true),
        throwsFormatException,
      );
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
