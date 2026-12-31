// ============================================================================
// test/settings/export_channels_test.dart —— 批 7 · A **导出三通道**（AF-5）
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.A
//       + development-plan.md §3 C-8（`BackupExporter` 三通道）
//       + requirements/aux-ui.md §7 AUX-AC-05（12 键信封 · 不含密钥）
//       ⚠️ **批 9（§2.6 / AUX-AC-23）**：12 键 → **14 键**（+ notes + habits）；
//       加入 personalMemory 后为 15 键，P0-5 加入 `chat` 后为 16 键
//       （去图片数据、去密钥，最多 500 条 / 512 KiB）。
//       P1-4 在 19 键基础上加入 sleep 后为 20 键，三通道共用同一份导出结果。
//       ⚠️ **P1-C（PA-2B）**：21 键 → **22 键**（+ `scheduledTasks`；本文件只把
//         键数断言与覆盖口径随契约升级，通道行为断言不动）。
//       + requirements/overview.md OV-2（失败不假报成功）
//
// 【覆盖】
//   E1 剪贴板通道：内容 = 24 键 JSON（逐字一致，PA-3A 新增联动记录和归档话题）。
//   E2 `share_plus` 系统分享通道：把同一份 JSON 交给系统分享；
//   E3 SAF 文件保存通道（**自写 MethodChannel** · `ACTION_CREATE_DOCUMENT`）：
//      文件名 + 内容都对；
//   E4 **三通道失败降级**：各通道失败 → `ok == false` + 原因码（**不假报成功**）；
//   E5 导出本体 = 24 键（不含密钥，含对话、日程、睡眠、预算订阅、定时任务、联动记录与归档话题），任一域读失败 = 整体失败。
//
// 【平台通道替身】用 `TestDefaultBinaryMessengerBinding` 打桩（**不碰真机**）：
//   · 剪贴板 → `SystemChannels.platform` 的 `Clipboard.setData`；
//   · 分享 → `dev.fluttercommunity.plus/share`（share_plus 的通道名）；
//   · SAF → `cc_helper/saf_document`（**与 Kotlin 侧同名**，见 `backup.dart`）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/backup.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const MethodChannel _shareChannel = MethodChannel(
  'dev.fluttercommunity.plus/share',
);
const MethodChannel _safChannel = MethodChannel('cc_helper/saf_document');

/// 造一份**内存后端**的存储服务。
Future<StorageService> _newService(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  await service.load();
  return service;
}

/// 一份有数据的盘面。
FakeRawStore _seededStore() {
  final store = FakeRawStore();
  store.seed(
    'shelf-life-manager-v1',
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[],
      'items': <dynamic>[],
      'weights': <dynamic>[],
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
  return store;
}

void main() {
  // ⚠️ 平台通道替身要靠测试绑定（**必须先初始化**）。
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setDB(null);
  });

  tearDown(() {
    // ⚠️ 拆掉通道替身（别漏到别的用例）。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_safChannel, null);
  });

  group('E1 剪贴板通道', () {
    test(
      '复制进去的**逐字**就是 24 键 JSON（原 22 键 + crossDomainLinks + chat.archives）',
      () async {
        String? copied;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (
              MethodCall call,
            ) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<Object?, Object?>;
                copied = args['text'] as String?;
              }
              return null;
            });

        final store = _seededStore();
        final service = await _newService(store);
        final exporter = StorageBackupExporter(service: service);

        final backup = await exporter.exportJson();
        expect(backup.ok, isTrue);
        final result = await exporter.toClipboard(backup.json!);
        expect(result.ok, isTrue);
        expect(copied, backup.json, reason: '剪贴板内容 = 导出 JSON（逐字一致）');
        final payload = jsonDecode(copied!) as Map<String, dynamic>;
        expect(
          payload.keys.length,
          24,
          reason: '24 键（原 22 键 + crossDomainLinks + chat.archives，PA-3A）',
        );
        expect(payload['personalMemory'], <String, Object>{
          'version': 1,
          'items': <Object>[],
          'updatedAt': 0,
        });
        // ⚠️ **P0-5**：盘上无对话键 → 合法空信封（不是缺键）。
        expect(payload['chat'], <String, Object>{
          'backupCoverage': {'text':false, 'list':false, 'archives':'none'},
          'version': 1,
          'entries': <Object>[],
          'updatedAt': isA<int>(),
        });
      },
    );
  });

  group('E2 系统分享通道', () {
    test('把同一份 JSON 交给系统分享', () async {
      Map<Object?, Object?>? shared;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            shared = (call.arguments as Map<Object?, Object?>);
            return 'success';
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);

      final backup = await exporter.exportJson();
      final result = await exporter.toShare(backup.json!);
      expect(result.ok, isTrue);
      expect(shared!['text'], backup.json, reason: '分享出去的 = 同一份 JSON');
    });
  });

  group('E3 SAF 文件保存通道', () {
    test('文件名 + 内容都对（自写 MethodChannel · ACTION_CREATE_DOCUMENT）', () async {
      Map<Object?, Object?>? args;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_safChannel, (MethodCall call) async {
            args = call.arguments as Map<Object?, Object?>;
            return true;
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);

      final backup = await exporter.exportJson();
      final result = await exporter.toFile(backup.json!);
      expect(result.ok, isTrue);
      expect(
        args!['content'],
        backup.json,
        reason: '写入内容 = 24 键 JSON（原 22 键 + crossDomainLinks + chat.archives）',
      );
      final name = args!['fileName'] as String;
      expect(name, endsWith('.json'), reason: '默认名带 .json 后缀');
      expect(name, startsWith('cc_helper_backup_'));
    });
  });

  group('E4 三通道失败降级（如实报错 · 不假报成功）', () {
    test('剪贴板失败 → ok=false + 原因码', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            // ⚠️ **只让剪贴板失败**（别的平台调用照常放行）。
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'FAIL');
            }
            return null;
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toClipboard('{"a":1}');
      expect(result.ok, isFalse);
      expect(result.reason, 'clipboardFailed');
    });

    test('系统分享失败 → ok=false + 原因码', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            throw PlatformException(code: 'FAIL');
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toShare('{"a":1}');
      expect(result.ok, isFalse);
      expect(result.reason, 'shareFailed');
    });

    test('旧版 SAF 只返回 false 时仍按保存失败处理', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_safChannel, (MethodCall call) async {
            return false;
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toFile('{"a":1}');
      expect(result.ok, isFalse);
      expect(result.reason, 'fileSaveFailed');
    });

    test('分享被**取消**（用户关掉面板）→ ok=false（与 SAF 的取消同口径）', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            // ⚠️ share_plus 的状态映射（`MethodChannelShare._statusFromResult`）：
            //   `''` = dismissed；`'…/unavailable'` = unavailable；其余 = success。
            return '';
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toShare('{"a":1}');
      expect(result.ok, isFalse, reason: '**取消 = 没分享成**（不假报成功）');
      expect(result.reason, 'shareDismissed');
    });

    test('分享结果**不可用**（平台没回报）→ ok=false（不猜）', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            return 'dev.fluttercommunity.plus/share/unavailable';
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toShare('{"a":1}');
      expect(result.ok, isFalse);
      expect(result.reason, 'shareUnavailable');
    });

    test('SAF 通道未实现（MissingPluginException）→ ok=false（不假报成功）', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_safChannel, (MethodCall call) async {
            throw MissingPluginException('no implementation');
          });

      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final result = await exporter.toFile('{"a":1}');
      expect(result.ok, isFalse);
      expect(result.reason, 'pickerUnavailable');
    });

    test('空载荷 → 各通道都拒（不写空文件 / 不分享空串）', () async {
      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      expect((await exporter.toClipboard('')).ok, isFalse);
      expect((await exporter.toShare('')).ok, isFalse);
      expect((await exporter.toFile('')).ok, isFalse);
    });
  });

  group('E5 导出本体 = 24 键（不含密钥，含对话、日程、睡眠、预算订阅、定时任务、联动记录与归档话题）', () {
    test('todo 读失败 → 整体导出失败（通道不产出内容）', () async {
      final store = _seededStore();
      store.seed('shelf-life-manager-v1_todo', '{ 这不是合法 JSON');
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);

      final backup = await exporter.exportJson();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'todoReadFailed');
      expect(backup.json, isNull, reason: '失败不产出内容（不拿空数据冒充）');
    });

    test('对话历史读失败 → 整体导出失败（不拿残缺历史冒充完整备份）', () async {
      final store = _seededStore();
      store.seed('shelf-life-manager-v1_chat', '{ 这不是合法 JSON');
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);

      final backup = await exporter.exportJson();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'chatReadFailed');
      expect(backup.json, isNull, reason: '失败不产出内容（不拿空数据冒充）');
    });

    test('导出内容不含密钥', () async {
      final store = _seededStore();
      final service = await _newService(store);
      final exporter = StorageBackupExporter(service: service);
      final backup = await exporter.exportJson();
      expect(backup.ok, isTrue);
      expect(
        backup.json!.contains('sk-secret'),
        isFalse,
        reason: '**不含密钥**（OV-7）',
      );
    });
  });
}
