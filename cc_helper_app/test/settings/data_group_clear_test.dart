// ============================================================================
// test/settings/data_group_clear_test.dart —— 批 7 · 设置页「数据」组的清空行为
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §三
//       + requirements/aux-ui.md §7
//         · AUX-AC-06（清空业务数据、对话和临时态，保留密钥）
//         · AUX-AC-07（**取消 = 无任何数据变更**）
//         · AUX-AC-14（模块级只清自己域；**取消则全保留**）
//
// 【覆盖】
//   D1 数据组的行都在（导出 + **六行**模块清空 + 清空全部；批 9 AD-019 扩自
//     四行，AUX-AC-21）；
//   D2 清空全部 → **取消** → 磁盘**原样**（AUX-AC-07；范围文案随批 9 六类化）；
//   D3 模块级清空 → **取消** → 磁盘**原样**（AUX-AC-14；「不会被清掉」清单
//     含笔记 / 习惯）；
//   D4 清空全部 → 确认 → 清空业务数据、对话和临时态，保留密钥（AUX-AC-06）+ 附件
//     缓存一并清（隔离缓存根 + 预置真实缓存文件 + 成功文案）；
//   D4b 清空全部 → 附件缓存清理失败 → 就地如实区分反馈（不假报成功）；
//   D4c 清空全部 → **确认后立刻返回离开设置页**（清空在途的两个时机：清数据
//     途中 / 删附件缓存途中）→ 不抛 StateError · 附件缓存照删 · 输入区通知
//     照发；清空在途时整棵树被收掉（容器已释放）→ 续体不抛 StateError。
//
// 【真实 IO 纪律】
//   清附件缓存走 dart:io（`Directory.exists` / `delete`）——`testWidgets` 的
//   FakeAsync 下真实 IO **不返回**：点确认后要走附件清理的用例，必须经
//   `_settleClearAllRealIo`（`runAsync` 让出真实事件循环 → `pump()` 刷续体，
//   交替）落定，否则 `clearAttachmentArtifacts` 之后的就地反馈在用例里根本
//   不出现（只断言存储键 = 附件分支空过）。
//   缓存根一律用 `_createCacheRoot` 的 **createTemp 隔离目录**（绝不把
//   `Directory.systemTemp` 本身当缓存根：清附件缓存会递归删 `<根>/attachments`）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/records/record_image_cleanup.dart';
import 'package:cc_helper_app/storage/backup.dart' show ModuleKey;

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart'
    show settingsProvider;
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart' show RawRead;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';
import '../chat/voice_fakes.dart';

const String _lsKey = 'shelf-life-manager-v1';
const String _prefsKey = 'shelf-life-manager-v1_prefs';
const String _todoKey = 'shelf-life-manager-v1_todo';
const String _aiKey = 'shelf-life-manager-v1_aikey';

/// 一份**四模块都有数据 + 有密钥**的盘面。
FakeRawStore _seededStore({bool withImages = false}) {
  final store = FakeRawStore();
  store.seed(
    _lsKey,
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[],
      'items': <dynamic>[
        <String, dynamic>{
          'id': 'i1',
          if (withImages) 'images': ['ri_123_1.jpg', 'ri_123_2.jpg'],
          'name': '牛奶',
          'categoryId': 'c1',
          'createdAt': 0,
          'expiresAt': 0,
          'status': 'fresh',
        },
      ],
      'weights': <dynamic>[
        <String, dynamic>{
          'id': 'w1',
          'weightG': 65000,
          'unit': 'kg',
          'date': '2026-08-08',
          'note': '',
          'source': 'manual',
          'edited': false,
          'createdAt': 0,
        },
      ],
      'ledgerEntries': <dynamic>[
        <String, dynamic>{
          'id': 'l1',
          if (withImages) 'images': ['ri_123_2.jpg'],
          'amountFen': 3500,
          'type': 'expense',
          'categoryId': 'food',
          'date': '2026-08-08',
          'note': '午餐',
          'source': 'manual',
          'edited': false,
          'createdAt': 0,
        },
      ],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  store.seed(
    _prefsKey,
    jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
  );
  store.seed(
    _todoKey,
    jsonEncode(<String, dynamic>{
      'version': 1,
      'tasks': <dynamic>[],
      'updatedAt': 0,
    }),
  );
  store.seed(_aiKey, 'sk-secret');
  return store;
}

/// 构造一个**内存后端**的存储会话。
Future<StorageSession> _buildSession(FakeRawStore store) async {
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

/// 打开设置页（高视口 → 八分组全渲染）。
///
/// [cacheDirectory]：附件缓存根目录解析器（注入
/// `attachmentCacheDirectoryProvider`）。**点确认走「清空全部数据」的用例必须
/// 传**——不传则默认 provider 走 path_provider 平台通道，测试里没有它的实现
/// → 拿不到缓存目录 → 成功文案永不出现（也别指望出现失败文案：平台通道的
/// 回复同样要真实事件循环才送达，只靠 `pumpAndSettle` 清理会卡在 `await` 上）。
Future<void> _pumpSettings(
  WidgetTester tester,
  StorageSession session, {
  AttachmentCacheDirectoryResolver? cacheDirectory,
  // P0-1：设置页经 fileKeyStoreProvider 读加密槽口 → 默认用新的内存替身；
  // 需要断言密钥去向的用例传自己的实例。
  FakeSecureSecretStore? secureStore,
}) async {
  // ⚠️ 加「健康」分组后整页约 4600 高，4600 已盖不住末组。
  tester.view.physicalSize = const Size(900, 5200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(
          secureStore ?? FakeSecureSecretStore(),
        ),
        if (cacheDirectory != null)
          recordImageDirectoryProvider.overrideWithValue(cacheDirectory),
        if (cacheDirectory != null)
          attachmentCacheDirectoryProvider.overrideWithValue(cacheDirectory),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 建一个**隔离的**缓存根目录（供用例注入 `attachmentCacheDirectoryProvider`）。
///
/// ⚠️ **绝不把 `Directory.systemTemp` 本身当缓存根**：清附件缓存会递归删
///    `<缓存根>/attachments`（`clearAttachmentArtifacts`）→ 那会删到本机共享的
///    `$TMPDIR/attachments`。一律 `createTemp` 隔离目录，用完整目录回收。
/// ⚠️ FakeAsync 下 `createTemp` 是真实 IO、不返回 → 必须走 `runAsync`。
Future<Directory> _createCacheRoot(WidgetTester tester) async {
  late Directory cacheRoot;
  await tester.runAsync(() async {
    cacheRoot = await Directory.systemTemp.createTemp('cch_data_clear_');
  });
  addTearDown(() => cacheRoot.delete(recursive: true));
  return cacheRoot;
}

/// 在缓存根下预置一个**真实的**附件缓存文件（`<根>/attachments/<name>`）。
///
/// ⚠️ 空目录下「`attachments` 本就不存在」也算清理成功 → 不预置文件的话，
///    「附件缓存已清空」就是空过（删掉实现里的附件清理分支也不会红）。
/// ⚠️ 建目录 / 写文件 / 回读都是真实 IO → 必须走 `runAsync`。
Future<File> _seedAttachmentCache(
  WidgetTester tester,
  Directory cacheRoot,
  String name,
) async {
  late File file;
  var seeded = false;
  await tester.runAsync(() async {
    final attachments = Directory(
      '${cacheRoot.path}${Platform.pathSeparator}attachments',
    );
    await attachments.create(recursive: true);
    file = File('${attachments.path}${Platform.pathSeparator}$name');
    await file.writeAsString('attachment-cache');
    seeded = await file.exists();
  });
  expect(seeded, isTrue, reason: '前提：点确认前缓存文件已在盘上');
  return file;
}

/// 真实 IO 的 `exists()`（走 `runAsync`；FakeAsync 下直接 `await` 不返回）。
Future<bool> _cacheFileExists(WidgetTester tester, File file) async {
  var exists = false;
  await tester.runAsync(() async {
    exists = await file.exists();
  });
  return exists;
}

/// 「清空全部数据」确认后**不等清空完成**就离开设置页的两个时机。
///
/// `_clearAll` 经两个 `await` 等真实 IO（先清数据、再删附件缓存），而设置页
/// **不拦返回**（`_busy` 只把行的 onTap 置空）→ 用户确认后随时能返回。
enum _LeaveWindow {
  /// 清数据那一步还没回（存储 IO 在途）：续体最容易在**已卸载的 ref** 上再读
  /// （抛 StateError → 附件缓存不删、无反馈）。
  duringDataClear,

  /// 数据已清、正在删附件缓存（真实 IO 在途）：目录删了却可能**不通知输入区**
  /// （附件条仍指向已删的文件）。
  duringAttachmentDelete,
}

/// 给「清空全部」的存储 IO 加一道闸的内存盘（派生自共享夹具，不改夹具本身）。
///
/// [arm] 之后读清空 undo journal 键（`clearAll` 协议的第一步原始 IO，早于任何
/// 删除）挂起到 [release]——模拟真实盘上「清数据那段 IO 还没回」的窗口。纯内存
/// 盘的 `ops.clearAll()` 只走微任务，用例里插不进「返回」这一步。
class _GatedClearStore extends FakeRawStore {
  /// 构造（盘面同 [FakeRawStore]：可带初始键值）。
  _GatedClearStore([super.initial]);

  Completer<void>? _journalReadGate;

  /// 让 journal 键读取挂起（直到 [release]）。
  void arm() {
    _journalReadGate = Completer<void>();
  }

  /// 放行被挂起的 journal 键读取（须先 [arm]）。
  void release() {
    _journalReadGate!.complete();
    _journalReadGate = null;
  }

  @override
  Future<RawRead> read(String key) async {
    // 只挂起 journal 键（清空协议里其余读写照常）；[release] 之后不再拦。
    if (key == 'shelf-life-manager-v1_clear_undo' && _journalReadGate != null) {
      await _journalReadGate!.future;
    }
    return super.read(key);
  }
}

/// 点「清空全部数据」确认后，让**清附件缓存的真实 IO 走完**再落定。
///
/// ⚠️ `_clearAll → clearAttachmentArtifacts` 里有 dart:io 真实 IO
///    （`Directory.exists` / `delete`，逐次往返）。`testWidgets` 的 FakeAsync
///    下 IO 响应送达后，续体排在假微任务队列里、没人刷 → 只靠
///    `pumpAndSettle()` 的话就地反馈不出现。每轮：`runAsync` 让出真实事件循环
///    （IO 响应送达）→ `pump()` 刷出续体（可能发起下一次真实 IO）；反馈文案
///    [untilText] 出现、或调用方给的落定条件 [isDone] 成立（设置页已卸载、
///    反馈无处可出时用）即停（或轮数用尽），最后 `pumpAndSettle()` 收掉
///    确认框动画。
Future<void> _settleClearAllRealIo(
  WidgetTester tester, {
  required String untilText,
  bool Function()? isDone,
}) async {
  final settled = find.text(untilText);
  await tester.pump();
  for (var i = 0; i < 40; i++) {
    if (settled.evaluate().isNotEmpty || (isDone?.call() ?? false)) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

class _BlockedImages extends RecordImageStore {
  _BlockedImages(Directory root) : super(directory: () async => root);

  @override
  Future<bool> removeIfPresent(String name) async => false;
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('清空全部删除两类业务引用过的图片，保留草稿文件', (tester) async {
    final store = _seededStore(withImages: true);
    final session = await _buildSession(store);
    final root = await _createCacheRoot(tester);
    final files = [
      for (final i in [1, 2, 3])
        File('${root.path}/record_images/ri_123_$i.jpg'),
    ];
    await tester.runAsync(() async {
      await files.first.parent.create();
      for (final file in files) {
        await file.writeAsBytes([1, 2, 3]);
      }
    });
    await _pumpSettings(tester, session, cacheDirectory: () async => root);
    await tester.tap(find.text('清空全部数据'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
    await _settleClearAllRealIo(tester, untilText: '已清空全部数据（含对话与归档，保留密钥）。');
    expect(store.has(_lsKey), isFalse);
    expect(
      await tester.runAsync(
        () => Future.wait(files.map((file) => file.exists())),
      ),
      [false, false, true],
    );
  });

  for (final action in ['清空物品', '恢复覆盖', '中断恢复', '删除失败后重试']) {
    test('清空物品后保留账目共享图片和草稿，$action', () async {
      final store = _seededStore(withImages: true);
      final session = await _buildSession(store);
      final root = await Directory.systemTemp.createTemp('record-cleanup-');
      addTearDown(() => root.delete(recursive: true));
      final images = RecordImageStore(directory: () async => root);
      final files = [
        for (final i in [1, 2, 3])
          File('${root.path}/record_images/ri_123_$i.jpg'),
      ];
      await files.first.parent.create();
      for (final file in files) {
        await file.writeAsBytes([1, 2, 3]);
      }
      if (action == '中断恢复') {
        expect(
          await RecordImageCleanup(session.service, images).prepare(),
          isTrue,
        );
        expect(
          (await session.service.clearEnvelopeCollection('items')).ok,
          isTrue,
        );
        final cold = await _buildSession(store);
        expect(await RecordImageCleanup(cold.service, images).finish(), isTrue);
      } else {
        final ops = DataOps(
          session: session,
          keyStore: FileKeyStore(
            rawStore: store,
            secureStore: FakeSecureSecretStore(),
          ),
          images: action == '删除失败后重试' ? _BlockedImages(root) : images,
        );
        if (action == '恢复覆盖') {
          final result = await ops.restoreBackup(
            jsonEncode({'schemaVersion': 5, 'items': []}),
          );
          expect(result.ok, isTrue);
          expect(result.imagesCleaned, isTrue);
        } else {
          final result = await ops.clearModule(ModuleKey.items);
          expect(result.ok, isTrue);
          if (action == '删除失败后重试') {
            expect(result.reason, contains('部分图片未能清理'));
            expect(await files.first.exists(), isTrue);
            final cold = await _buildSession(store);
            expect(
              await RecordImageCleanup(cold.service, images).finish(),
              isTrue,
            );
          } else {
            expect(result.reason, isNull);
          }
        }
      }
      expect(await Future.wait(files.map((file) => file.exists())), [
        false,
        true,
        true,
      ]);
    });
  }

  test('CC-0279 图片清理登记写失败时保留数据、引用图片和草稿', () async {
    final store = _seededStore(withImages: true);
    final session = await _buildSession(store);
    final root = await Directory.systemTemp.createTemp('image-cleanup-failed-');
    addTearDown(() => root.delete(recursive: true));
    final files = [
      for (final i in [1, 2, 3])
        File('${root.path}/record_images/ri_123_$i.jpg'),
    ];
    await files.first.parent.create();
    for (final file in files) {
      await file.writeAsBytes([1, 2, 3]);
    }
    final ops = DataOps(
      session: session,
      keyStore: FileKeyStore(
        rawStore: store,
        secureStore: FakeSecureSecretStore(),
      ),
      images: RecordImageStore(directory: () async => root),
    );
    final before = store.disk;
    store.failWriteKeys.add('record-image-cleanup');
    final failed = await ops.clearAll();
    expect(failed.ok, isFalse);
    expect(failed.reason, contains('数据未清空'));
    expect(store.disk, before);
    expect(await Future.wait(files.map((file) => file.exists())), [true, true, true]);
    store.failWriteKeys.clear();
    expect((await ops.clearAll()).ok, isTrue);
    expect(store.has(_lsKey), isFalse);
    expect(await Future.wait(files.map((file) => file.exists())), [false, false, true]);
  });

  group('D1 数据组的行', () {
    testWidgets('导出 + 八行模块清空 + 清空全部都在（AUX-AC-21）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      expect(find.text('导出数据'), findsOneWidget);
      expect(find.text('清空记账'), findsOneWidget);
      expect(find.text('清除已完成待办'), findsOneWidget);
      expect(find.text('清空物品'), findsOneWidget);
      expect(find.text('清空体重记录'), findsOneWidget);
      // 九项模块级清空中，本例检查原四项和笔记、习惯、睡眠，不覆盖日程和预算与订阅。
      expect(find.text('清空笔记'), findsOneWidget, reason: 'AUX-AC-21 新行');
      expect(find.text('清空习惯'), findsOneWidget, reason: 'AUX-AC-21 新行');
      expect(find.text('清空睡眠记录'), findsOneWidget, reason: 'P1-4 新行');
      expect(
        find.textContaining('含全部打卡记录'),
        findsOneWidget,
        reason: '清空习惯行的说明写明范围（HABIT-AC-05）',
      );
      expect(find.text('清空全部数据'), findsOneWidget);
    });
  });

  group('D2 清空全部 → 取消 = 无任何变更（AUX-AC-07）', () {
    testWidgets('强确认 → 系统返回取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      // P0-1：打开设置页即触发迁移（旧明文文件 → 加密存储）；取消的断言
      // 以「迁移后」为准：密钥在加密存储里保留，明文文件已不在。
      final secure = FakeSecureSecretStore();
      await _pumpSettings(tester, session, secureStore: secure);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      expect(find.text('要清空全部数据吗？'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(store.disk, before, reason: '系统返回 = 取消，持久数据原样');
      expect(store.has(_lsKey), isTrue);
      expect(
        secure.vault[kSecureApiKey],
        'sk-secret',
        reason: 'P0-1：取消 = 密钥保留在加密存储里',
      );
      expect(store.has(_aiKey), isFalse, reason: 'P0-1：明文文件早已迁移删除');
    });

    testWidgets('强确认 → 取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final secure = FakeSecureSecretStore();
      await _pumpSettings(tester, session, secureStore: secure);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      expect(find.text('要清空全部数据吗？'), findsOneWidget);
      // ⚠️ 批 9 六类化：范围文案含笔记与习惯（习惯写明含全部打卡）。
      expect(
        find.textContaining('物品、记账、待办、体重记录、笔记、习惯（含全部打卡）、日程、睡眠'),
        findsOneWidget,
      );

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(store.disk, before, reason: '**取消 = 无任何数据变更**（AUX-AC-07）');
      expect(store.has(_lsKey), isTrue);
      expect(
        secure.vault[kSecureApiKey],
        'sk-secret',
        reason: 'P0-1：取消 = 密钥保留在加密存储里',
      );
      expect(store.has(_aiKey), isFalse, reason: 'P0-1：明文文件早已迁移删除');
    });
  });

  group('D3 模块级清空 → 取消 = 全保留（AUX-AC-14）', () {
    testWidgets('清空物品 → 强确认 → 取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空物品'));
      await tester.pumpAndSettle();
      expect(find.text('要清空物品吗？'), findsOneWidget);
      // ⚠️ 批 9 S3 复核：「不会被清掉」清单如实补上笔记 / 习惯；P1-1 补上日程；P1-4 再加睡眠。
      expect(
        find.textContaining('不会被清掉：记账、待办、体重记录、笔记、习惯、日程、睡眠与密钥'),
        findsOneWidget,
      );

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(store.disk, before, reason: '**取消则全保留**');
    });
  });

  group('D4 清空全部 → 确认后清空业务数据与临时态，保留密钥（AUX-AC-06）', () {
    testWidgets('清空全部先取消在途语音，迟到 ASR 不得重新写入账目', (tester) async {
      final store = _GatedClearStore(_seededStore().disk);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpSettings(
        tester,
        session,
        cacheDirectory: () async => cacheRoot,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)),
        listen: false,
      );
      final chat = container.read(chatControllerProvider.notifier);
      final asr = FakeAsrClient(text: '记一笔午餐 35')..gate = Completer<void>();
      final voice = VoiceInputController(
        useCloud: () => true,
        recorder: FakeVoiceRecorder(),
        asrClient: asr,
      );
      addTearDown(voice.dispose);
      Future<Object?>? delivery;
      voice.onSubmitted = (submission) {
        delivery = chat.sendVoice(submission);
      };
      await voice.press();
      final release = voice.release();
      await tester.pump();
      expect(asr.callCount, 1, reason: '前提：已送识别，结果仍在途');
      final voiceId = container
          .read(chatControllerProvider)
          .entries
          .singleWhere((entry) => entry.role == ChatRole.user)
          .id;
      expect(
        container.read(chatControllerProvider).entries.single.voiceStatus,
        VoiceMessageStatus.processing,
      );

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      store.arm();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
      await tester.pumpAndSettle();
      expect(store.has(_lsKey), isTrue, reason: '前提：存储清空的第一步 IO 仍挂起');
      final statusDuringClear = container
          .read(chatControllerProvider)
          .entries
          .singleWhere((entry) => entry.id == voiceId)
          .status;
      store.release();
      await _settleClearAllRealIo(tester, untilText: '已清空全部数据（含对话与归档，保留密钥）。');
      expect(find.text('已清空全部数据（含对话与归档，保留密钥）。'), findsOneWidget);
      expect(store.has(_lsKey), isFalse);

      // 默认无模型密钥，识别结果若逃过取消会走真实本地记账规则并重写主信封。
      asr.completeGate();
      await release;
      await delivery;
      await tester.pumpAndSettle();
      expect(statusDuringClear, ChatStatus.abandoned, reason: '取消必须早于清空 IO 完成');
      expect(await container.read(toolServicesProvider).ledger.list(), isEmpty);
      expect(store.has(_lsKey), isFalse, reason: '迟到 ASR 不得把清空后的账目重新写回');
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.id == voiceId),
        isEmpty,
      );
    });

    testWidgets('确认 → 主键 / 待办 / 密钥 / 损坏副本 / journal 全清（偏好按 AD-014 保留、临时态清零）', (
      tester,
    ) async {
      final store = _seededStore();
      store.seed('shelf-life-manager-v1_corrupted', '{ 坏副本');
      final session = await _buildSession(store);
      // ⚠️ 附件缓存（「清空全部」的附件分支）：隔离缓存根 + **预置真实缓存文件**
      //    + 注入 provider。
      //    · 不注入 → 默认 provider 在测试里拿不到缓存目录（平台通道无实现）
      //      → 成功文案永不出现（只断言存储键 = 附件分支空过）。
      //    · 预置文件 → 空目录下「`attachments` 本就不存在」也算成功；不预置的话
      //      删掉实现里的清理分支，成功文案照样出现，用例不会红。
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'clear-all.jpg',
      );
      // P0-1：断言密钥去向（清空后保留加密槽）。
      final secure = FakeSecureSecretStore();
      await _pumpSettings(
        tester,
        session,
        cacheDirectory: () async => cacheRoot,
        secureStore: secure,
      );

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
      // ⚠️ 清附件缓存是真实 IO（FakeAsync 下不返回）→ 必须经 runAsync 落定。
      await _settleClearAllRealIo(tester, untilText: '已清空全部数据（含对话与归档，保留密钥）。');

      expect(store.has(_lsKey), isFalse, reason: '主键清空');
      expect(store.has(_todoKey), isFalse, reason: '待办清空');
      expect(store.has(_aiKey), isFalse, reason: '**旧明文文件已迁移**');
      expect(
        secure.vault.containsKey(kSecureApiKey),
        isTrue,
        reason: '清空全部保留加密密钥',
      );
      expect(
        store.has('shelf-life-manager-v1_corrupted'),
        isFalse,
        reason: '损坏副本一起删（隐私承诺）',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 也删了（删 journal = 提交）',
      );
      // ⚠️ **D-B8-02 · AD-014**：偏好**影子键被重写回来**（只含偏好、**临时态归零**）
      //   → 冷启动才不会把用户偏好回落成默认（阈值 30→7、deviceId 重生）。
      expect(
        store.has(_prefsKey),
        isTrue,
        reason: '偏好影子重写回来（AD-014：清数据 ≠ 恢复出厂）',
      );
      final shadow =
          jsonDecode(store.disk[_prefsKey]! as String) as Map<String, dynamic>;
      expect(shadow['everAdded'], 0, reason: '**临时态**（曾录入件数）清零');
      expect(shadow['favHintOff'], isFalse, reason: '**临时态**（引导条）清零');
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');

      // 「清空全部」的附件分支：预置的缓存文件确实被删 + 成功文案如实写明。
      expect(
        find.text('已清空全部数据（含对话与归档，保留密钥）。'),
        findsOneWidget,
        reason: '附件缓存清干净 → 成功文案写明「含对话与归档，保留密钥」',
      );
      expect(
        find.text('数据及对话已清空，但附件缓存未能全部删除。'),
        findsNothing,
        reason: '附件缓存清干净了 → 不走「未能全部删除」那一支',
      );
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '**预置的附件缓存文件确实被删**（不是空目录空过）',
      );
    });

    testWidgets('清空全部 → **密钥内存缓存保留**（F9 · 不留雷）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final secure = FakeSecureSecretStore();
      final keyStore = FileKeyStore(rawStore: store, secureStore: secure);
      await keyStore.load();
      expect(keyStore.currentKey, 'sk-secret', reason: '缓存里有密钥');

      final ops = DataOps(session: session, keyStore: keyStore);
      final outcome = await ops.clearAll();
      expect(outcome.ok, isTrue);
      expect(store.has(_aiKey), isFalse, reason: '盘上密钥已删');
      expect(
        secure.vault.containsKey(kSecureApiKey),
        isTrue,
        reason: '清空全部保留加密密钥',
      );
      expect(keyStore.currentKey, 'sk-secret', reason: '保留内存中的密钥');
    });
  });

  // =========================================================================
  group('D4b 清空全部 → 附件缓存清理失败 → 如实区分反馈（OV-2 不假报成功）', () {
    testWidgets('业务数据已清、密钥保留、附件缓存清理失败 → 就地提示部分完成', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      // P0-1：断言密钥去向（清空后保留加密槽）。
      final secure = FakeSecureSecretStore();
      // ⚠️ **注入附件缓存清理失败**：设置页只经
      //    `attachmentCacheDirectoryProvider` 这一个口触达附件清理 → 让缓存目录
      //    解析抛 `FileSystemException`。它与「删除时抛 FileSystemException」在
      //    `clearAttachmentArtifacts` 里走同一条 `on Object → false` 分支。
      //    （本路径在解析处即抛、不触达真实 IO。）
      await _pumpSettings(
        tester,
        session,
        cacheDirectory: () async =>
            throw const FileSystemException('注入：附件缓存目录不可用'),
        secureStore: secure,
      );

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
      // 与成功路径同口径落定（统一走 helper，免得注入方式一改就挂死在 FakeAsync 上）。
      await _settleClearAllRealIo(tester, untilText: '数据及对话已清空，但附件缓存未能全部删除。');

      expect(store.has(_lsKey), isFalse, reason: '业务数据照常清空（不是「清空没完成」）');
      expect(store.has(_aiKey), isFalse, reason: '密钥照常清除');
      expect(
        secure.vault.containsKey(kSecureApiKey),
        isTrue,
        reason: '清空全部保留加密密钥',
      );
      expect(
        find.text('数据及对话已清空，但附件缓存未能全部删除。'),
        findsOneWidget,
        reason: '**附件缓存没清干净 → 如实区分反馈**（OV-2：不假报成功）',
      );
      expect(
        find.text('已清空全部数据（含对话与归档，保留密钥）。'),
        findsNothing,
        reason: '附件缓存没清干净 → 不假报「全部清空」',
      );
    });
  });

  // =========================================================================
  group('D4c 清空全部 → 确认后立刻返回离开设置页（清空在途；不因本页卸载而漏掉）', () {
    // 缺陷背景：清数据与删附件缓存都是 `await` 的真实 IO，而设置页**不拦返回**
    // （`_busy` 只把行的 onTap 置空）。用户确认后立刻返回 → 本页 Element 卸载：
    //   ① 清数据途中离开 → 续体再读 `ref` 抛 StateError（附件缓存不删、无反馈）；
    //   ② 删附件缓存途中离开 → 本页已卸载，「附件缓存已删」的通知被跳过 →
    //      输入区的待发送附件仍指向已删的文件（随后发送报「附件文件已失效」）。
    // 【删掉修复时的预期失败】（settings_page.dart `_clearAll`）
    //   · 把缓存目录解析挪回 `await ops.clearAll()` 之后（读 `ref`）→ ① 抛 StateError；
    //   · 把通知挪回 `if (!mounted) return;` 之后 → ② 的通知计数停在 0；
    //   · 去掉「容器已释放」的兜底（`on StateError`）→ 整棵树被收掉那条抛 StateError。
    // 【真实 IO 纪律】「确认后立刻返回」之前的检查一律用**同步** IO
    //   （`existsSync`）：`runAsync` 会让出真实事件循环并刷出在途续体，清空就
    //   不在途了。

    /// 把设置页作为**压栈路由**打开（底下留一个宿主页）：这样「返回」才真正
    /// 卸载得了设置页，而 Provider 容器随宿主页继续存活——与真实应用「确认后
    /// 立刻回到对话页」同构（`home: SettingsPage()` 是根路由，返回不了）。
    Future<ProviderContainer> openSettingsAsRoute(
      WidgetTester tester,
      StorageSession session,
      Directory cacheRoot, {
      // P0-1：设置页经 fileKeyStoreProvider 读加密槽口 → 默认用新的内存替身；
      // 需要断言密钥去向的用例传自己的实例。
      FakeSecureSecretStore? secureStore,
    }) async {
      // ⚠️ 加「健康」分组后整页约 4600 高，4600 已盖不住末组。
      tester.view.physicalSize = const Size(900, 5200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              secureStore ?? FakeSecureSecretStore(),
            ),
            attachmentCacheDirectoryProvider.overrideWithValue(
              () async => cacheRoot,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                ),
                child: const Text('宿主页'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('宿主页'));
      await tester.pumpAndSettle();
      expect(
        find.byType(SettingsPage),
        findsOneWidget,
        reason: '前提：设置页已作为压栈路由打开',
      );
      return ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)),
      );
    }

    for (final window in _LeaveWindow.values) {
      final duringDataClear = window == _LeaveWindow.duringDataClear;
      final timing = duringDataClear ? '清数据途中（存储 IO 未回）' : '删附件缓存途中（真实 IO 未回）';

      testWidgets('清空全部 → 确认后立刻返回：$timing → 不抛 StateError；附件缓存照删、输入区通知照发', (
        tester,
      ) async {
        // 清数据在途那一条用加闸的内存盘（同一份四模块 + 密钥盘面）。
        final gated = duringDataClear
            ? _GatedClearStore(_seededStore().disk)
            : null;
        final store = gated ?? _seededStore();
        final session = await _buildSession(store);
        // P0-1：打开设置页即触发迁移（旧明文文件 → 加密存储）。
        final secure = FakeSecureSecretStore();
        final cacheRoot = await _createCacheRoot(tester);
        final cacheFile = await _seedAttachmentCache(
          tester,
          cacheRoot,
          'leave-${window.name}.jpg',
        );
        final container = await openSettingsAsRoute(
          tester,
          session,
          cacheRoot,
          // 清空前后密钥都在加密存储里。
          secureStore: secure,
        );
        expect(
          container.read(attachmentCacheClearedProvider),
          0,
          reason: '前提：还没通知过',
        );

        await tester.tap(find.text('清空全部数据'));
        await tester.pumpAndSettle();
        // 清数据在途那一条：此刻才上闸（早于确认点按）→ 只拦清空协议的第一步读。
        gated?.arm();
        await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
        // 确认框关闭；清空在途——按 [window] 卡在不同的真实 IO 上（FakeAsync 下
        // 不推进）。
        await tester.pumpAndSettle();
        expect(find.text('要清空全部数据吗？'), findsNothing, reason: '前提：已确认');
        if (duringDataClear) {
          expect(
            store.has(_lsKey),
            isTrue,
            reason: '前提：清空仍在途——清数据的存储 IO 还没回，什么都还没删',
          );
          expect(
            secure.vault[kSecureApiKey],
            'sk-secret',
            reason: 'P0-1：前提：清空仍在途——密钥还在加密存储里（明文文件早已迁移删除）',
          );
        } else {
          expect(
            secure.vault.containsKey(kSecureApiKey),
            isTrue,
            reason: '清空全部保留加密密钥',
          );
          expect(
            cacheFile.existsSync(),
            isTrue,
            reason: '前提：清空仍在途——卡在删附件缓存的真实 IO 上',
          );
        }

        // **不等清空完成**，立刻返回离开设置页（容器随宿主页存活）。
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsNothing, reason: '前提：设置页已卸载');

        // 让真实 IO 走完 → `_clearAll` 的续体在设置页**已卸载**之后才执行。
        gated?.release();
        await _settleClearAllRealIo(
          tester,
          untilText: '已清空全部数据（含对话与归档，保留密钥）。',
          // 设置页已卸载、就地反馈无处可出 → 以「输入区通知已发」为落定信号。
          isDone: () => container.read(attachmentCacheClearedProvider) > 0,
        );

        expect(
          tester.takeException(),
          isNull,
          reason: '设置页已卸载 → 续体不得再经 ref 读写（StateError）',
        );
        expect(store.has(_lsKey), isFalse, reason: '前提：清空确实走完（主键清空）');
        expect(store.has(_todoKey), isFalse, reason: '前提：清空确实走完（待办清空）');
        expect(store.has(_aiKey), isFalse, reason: '前提：清空确实走完（旧明文文件已迁移）');
        expect(
          secure.vault.containsKey(kSecureApiKey),
          isTrue,
          reason: '清空全部保留加密密钥',
        );
        expect(
          await _cacheFileExists(tester, cacheFile),
          isFalse,
          reason: '**附件缓存照删**（不因离开设置页而漏掉；预置文件确实被清）',
        );
        expect(
          container.read(attachmentCacheClearedProvider),
          1,
          reason: '**输入区通知照发**：设置页已卸载，仍要让输入区摘掉待发送附件',
        );
        expect(
          find.text('已清空全部数据（含对话与归档，保留密钥）。'),
          findsNothing,
          reason: '就地反馈归设置页：已卸载就不出',
        );
      });
    }

    testWidgets('清空在途时整棵树被收掉（容器已释放）→ 续体不抛 StateError', (tester) async {
      final store = _GatedClearStore(_seededStore().disk);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'teardown.jpg',
      );
      await _pumpSettings(
        tester,
        session,
        cacheDirectory: () async => cacheRoot,
      );

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      store.arm();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
      // 清空在途：卡在清数据的第一步存储 IO 上（什么都还没删）。
      await tester.pumpAndSettle();
      expect(find.text('要清空全部数据吗？'), findsNothing, reason: '前提：已确认');
      expect(store.has(_lsKey), isTrue, reason: '前提：清空在途（数据未清）');

      // 应用在清空完成前被整体收掉 → `ProviderScope`（容器）随之释放。
      await tester.pumpWidget(const SizedBox.shrink());
      expect(find.byType(SettingsPage), findsNothing, reason: '前提：整棵树已卸载');

      // 让清空走完 → 续体在**容器已释放**之后才执行到「通知输入区」。
      store.release();
      await _settleClearAllRealIo(
        tester,
        untilText: '已清空全部数据（含对话与归档，保留密钥）。',
        isDone: () => !cacheFile.existsSync(),
      );

      expect(store.has(_lsKey), isFalse, reason: '前提：清空确实走完（数据已清）');
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '前提：清空确实走完（附件缓存已删）',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: '容器已释放 → 没有输入区可通知，不得抛 StateError',
      );
    });
  });

  // =========================================================================
  group('D5 C09-4：清空成功后**不闪加载态**（refreshSilently 不置 loading）', () {
    /// ⚠️ 断言口径：`refreshSilently()`（settings_controller.dart:157-162）直接赋
    ///   `AsyncValue.data`、**从不置 loading**；`reload()` 才会先置 loading
    ///   （:145-148）。若实现退回 `reload()`，逐帧采样必捕获到 loading → 红。
    testWidgets('模块级清空确认后：provider 全程非 loading，且页面不出现加载文案', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)),
      );
      expect(
        container.read(settingsProvider).isLoading,
        isFalse,
        reason: '前提：首帧已 data（不是还在首读）',
      );

      await tester.tap(find.text('清空物品'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空物品').last);

      // ⚠️ 逐帧采样（不用 pumpAndSettle 一次到底——那会跳过中间的 loading 帧）。
      var sawLoading = false;
      var sawLoadingText = false;
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (container.read(settingsProvider).isLoading) sawLoading = true;
        if (find.text('正在读取设置…').evaluate().isNotEmpty) {
          sawLoadingText = true;
        }
      }
      await tester.pumpAndSettle();

      expect(
        sawLoading,
        isFalse,
        reason:
            'C09-4：清空后**不得**出现 AsyncValue.loading（refreshSilently 不置 loading）',
      );
      expect(sawLoadingText, isFalse, reason: 'C09-4：页面不得闪「正在读取设置…」（整页加载态）');
      expect(
        find.byType(SettingsPage),
        findsOneWidget,
        reason: '仍在设置页（没被换成加载态）',
      );
      expect(
        container.read(settingsProvider).hasValue,
        isTrue,
        reason: '结束后仍是 data',
      );
    });
  });
}
