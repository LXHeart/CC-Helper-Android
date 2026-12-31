// ============================================================================
// test/data_center/ledger_form_test.dart —— F1 记账表单侧验收
// ----------------------------------------------------------------------------
// 依据：docs/development/plans/2026-12-21-obsidian-island-136.md 的
//   · `ledger-add`：录入 12.34 元支出并选图 → 落库 1234 分；
//   · `ledger-edit`（表单侧一半）：改金额后未动图片仍在，旧图不丢。
//
// 金额只取用户输入：产品没有读图识别金额的链路，图片只作附件保存。
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedLedgerRepository, StorageSession;
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/record_image_names.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/records/record_image_cleanup.dart';
import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/records/record_images.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

Future<StorageSession> _buildSession(RawStore store) async {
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 假的图片通道：不管调哪一层，都把同一张本地图片交回来。
class _OneImageChannel implements AttachmentChannel {
  _OneImageChannel(this.path);

  final String path;

  AttachmentPickResult _result() => AttachmentPickResult.attached(
    ChatAttachment(
      kind: AttachmentKind.image,
      name: 'xueyuan.jpg',
      bytes: 2048,
      path: path,
      width: 640,
      height: 480,
    ),
  );

  @override
  Future<AttachmentPickResult> takePhoto() async => _result();

  @override
  Future<AttachmentPickResult> pickImages(int limit) async => _result();

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async => _result();
}

void main() {
  setUp(() => setDB(null));
  tearDown(() => setDB(null));

  late Directory temp;
  late String sourcePath;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('cc-ledger-form');
    final attachments = Directory(
      '${temp.path}${Platform.pathSeparator}attachments',
    );
    await attachments.create(recursive: true);
    sourcePath = '${attachments.path}${Platform.pathSeparator}pick.jpg';
    await File(sourcePath).writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
  });
  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  Future<ProviderContainer> newApp(
    WidgetTester tester,
    StorageSession session,
  ) async {
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        attachmentChannelProvider.overrideWithValue(
          _OneImageChannel(sourcePath),
        ),
        recordImageStoreProvider.overrideWithValue(
          RecordImageStore(directory: () async => temp),
        ),
        recordImageDirectoryProvider.overrideWithValue(() async => temp),
        attachmentCacheDirectoryProvider.overrideWithValue(() async => temp),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.ledger),
        ),
      ),
    );
    await _settle(tester);
    return container;
  }

  testWidgets('CC-0282 无图记账不发起图片清理查询', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await newApp(tester, session);
    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('module-form-input-amount')),
      '12.34',
    );
    store.readLog.clear();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(store.readLog, isNot(contains('record-image-cleanup')));
    expect(find.text('-12.34'), findsOneWidget);
  });

  testWidgets('ledger-add：12.34 元支出带一张图 → 落库 1234 分，图片只作附件', (tester) async {
    final session = await _buildSession(FakeRawStore());
    final repo = PersistedLedgerRepository(session: session);
    await newApp(tester, session);
    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-amount')),
      '12.34',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-note')),
      '午饭',
    );
    await tester.dragUntilVisible(
      find.byKey(const Key('record-image-add')),
      find.byType(ListView),
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    // 选图要走真实的复制与清理（File I/O）→ 放在 runAsync 里等它真的跑完。
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('record-image-add')));
      // 文件复制在真实事件循环执行。等待缩略图出现，保留单图和保存断言。
      final elapsed = Stopwatch()..start();
      while (elapsed.elapsed < const Duration(seconds: 5)) {
        await tester.pump();
        if (find.byType(RecordImageThumb).evaluate().isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await _settle(tester);
    final thumb = tester.widget<RecordImageThumb>(
      find.byType(RecordImageThumb),
    );
    expect(thumb.name, startsWith('ri_'));
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    final saved = (await repo.list()).single;
    expect(saved.amountCents, 1234);
    expect(saved.direction, LedgerDirection.out);
    expect(saved.note, '午饭');
    expect(saved.categoryName, '餐饮');
    // 图片只作附件：金额就是用户填的 1234 分，没有任何读图推导。
    expect(saved.images, hasLength(1));
    expect(isRecordImageName(saved.images.single), isTrue);
    expect(find.text('-12.34'), findsOneWidget);
  });

  testWidgets('CC-0281 登记失败不改账目，重试先登记后提交，暂时无法清理时保留候选', (tester) async {
    const key = 'record-image-cleanup';
    const old = 'ri_old.jpg';
    const shared = 'ri_shared.jpg';
    const kept = 'ri_kept.jpg';
    final disk = FakeRawStore();
    final session = await _buildSession(disk);
    final repo = PersistedLedgerRepository(session: session);
    final entry = await repo.add(
      const LedgerRecord(
        id: 'img',
        amountCents: 100,
        direction: LedgerDirection.out,
        categoryId: 'food',
        categoryName: '餐饮',
        dateKey: '2026-12-05',
        note: '原记录',
        images: [old, shared, kept],
      ),
    );
    await repo.add(
      const LedgerRecord(
        id: 'another',
        amountCents: 200,
        direction: LedgerDirection.out,
        categoryId: 'food',
        categoryName: '餐饮',
        dateKey: '2026-12-05',
        note: '共享记录',
        images: [shared],
      ),
    );
    await newApp(tester, session);
    await tester.tap(find.text('原记录'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    final remove = find.byKey(const Key('record-image-remove-0'));
    await tester.dragUntilVisible(
      remove,
      find.byType(ListView),
      const Offset(0, -180),
    );
    await _settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(remove);
      await _settle(tester);
      await tester.tap(remove.hitTestable());
      await _settle(tester);
    }
    disk.failWriteKeys.add(key);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect((await repo.find(entry.id))!.images, [old, shared, kept]);
    expect(find.textContaining('无法登记'), findsOneWidget);
    disk.failWriteKeys.clear();
    disk.writeLog.clear();
    disk.failReadKeys.add(StorageKeys.schedule);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(disk.writeLog.indexOf(key), greaterThanOrEqualTo(0));
    expect(
      disk.writeLog.indexOf(StorageKeys.main),
      greaterThan(disk.writeLog.indexOf(key)),
    );
    expect((await repo.find(entry.id))!.images, [kept]);
    expect(
      jsonDecode(disk.disk[key]! as String),
      unorderedEquals([old, shared]),
    );
  });

  test('CC-0281 隔离任务在提交后退出，重新读盘只清除无引用的旧图', () async {
    const names = [
      'ri_old.jpg',
      'ri_shared.jpg',
      'ri_kept.jpg',
      'ri_draft.jpg',
    ];
    final folder = await Directory('${temp.path}/record_images').create();
    final files = [for (final name in names) File('${folder.path}/$name')];
    for (final file in files) {
      await file.writeAsBytes([1]);
    }
    final path = temp.path;
    await Isolate.run(() => _saveThenExit(path));
    expect(files.every((file) => file.existsSync()), isTrue);
    final cold = await _buildSession(FileRawStore(temp));
    final images = RecordImageStore(directory: () async => temp);
    expect(await RecordImageCleanup(cold.service, images).finish(), isTrue);
    expect(files.map((file) => file.existsSync()), [false, true, true, true]);
  });

  testWidgets('ledger-edit：表单里改金额 30 → 80，旧图仍保留', (tester) async {
    final session = await _buildSession(FakeRawStore());
    final repo = PersistedLedgerRepository(session: session);
    final seeded = await repo.add(
      const LedgerRecord(
        id: 'led_move',
        amountCents: 3000,
        direction: LedgerDirection.out,
        categoryId: 'food',
        categoryName: '餐饮',
        dateKey: '2026-12-05',
        note: '搬家',
        images: <String>['ri_seed_1.jpg'],
      ),
    );
    await newApp(tester, session);
    await tester.tap(find.text('搬家'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-amount')),
      '80.00',
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    final saved = (await repo.list()).single;
    expect(saved.id, seeded.id);
    expect(saved.amountCents, 8000);
    expect(saved.dateKey, '2026-12-05');
    expect(saved.images, <String>['ri_seed_1.jpg']);
  });
}

Future<void> _saveThenExit(String path) async {
  final root = Directory(path);
  final session = await _buildSession(FileRawStore(root));
  final repo = PersistedLedgerRepository(session: session);
  const retired = ['ri_old.jpg', 'ri_shared.jpg'];
  const original = LedgerRecord(
    id: '',
    amountCents: 100,
    direction: LedgerDirection.out,
    categoryId: 'food',
    categoryName: '餐饮',
    dateKey: '2026-12-05',
    note: '原记录',
    images: retired,
  );
  final entry = await repo.add(original);
  await repo.add(original.copyWith(images: ['ri_shared.jpg'], note: '共享记录'));
  final cleanup = RecordImageCleanup(
    session.service,
    RecordImageStore(directory: () async => root),
  );
  cleanup.retain(retired);
  if (!await cleanup.prepare(retired)) throw StateError('登记失败');
  await cleanup.finish(); // 模拟另一项清理在提交前运行。
  await repo.update(entry.copyWith(images: ['ri_kept.jpg']));
  // 不调用 finish，直接退出当前 isolate。
}
