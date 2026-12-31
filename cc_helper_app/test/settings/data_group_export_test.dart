// ============================================================================
// test/settings/data_group_export_test.dart —— 批 7 · A 导出**通道选择**的界面行为
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.A
//       （入口 UX = 导出行点开**通道选择**；通道失败如实降级 · 不假报成功）
//       + requirements/aux-ui.md §7 AUX-AC-05 + requirements/overview.md OV-2
//
// 【覆盖】
//   S1 导出行点开 → **通道选择**（底部 sheet）列出三个通道；
//   S2 选「复制到剪贴板」→ 剪贴板拿到 24 键 JSON（PA-3A 新增联动记录和归档话题）+ 就地提示（成功）
//   S3 通道失败 → **就地失败提示**（**不假报成功**）；
//   S4 **取消选通道 → 什么都不改**（不落任何东西）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 分享通道（share_plus 的通道名）。
const MethodChannel _shareChannel = MethodChannel(
  'dev.fluttercommunity.plus/share',
);

/// SAF 通道（与 Kotlin 侧同名）。
const MethodChannel _safChannel = MethodChannel('cc_helper/saf_document');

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
  return store;
}

/// 打开设置页（高视口 → 八分组全渲染）。
Future<void> _pumpSettings(WidgetTester tester, StorageSession session) async {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  for (final (code, hint) in [
    ('fileCancelled', '已取消保存'),
    ('pickerUnavailable', '无法打开系统文件选择器'),
    ('writeFailed', '检查存储空间'),
    ('ok', '并存成文件'),
  ]) {
    testWidgets('CC-0054 选择系统文件保存 $code', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_safChannel, (call) async {
            if (code != 'ok') throw PlatformException(code: code);
            return true;
          });
      await _pumpSettings(tester, await _buildSession(_seededStore()));
      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存为文件'));
      await tester.pumpAndSettle();
      expect(find.textContaining(hint), findsOneWidget);
      expect(
        find.textContaining('已导出数据'),
        code == 'ok' ? findsOneWidget : findsNothing,
      );
    });
  }
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_safChannel, null);
  });

  group('S1 通道选择', () {
    testWidgets('点「导出数据」→ 底部 sheet 列出三个通道', (tester) async {
      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();

      expect(find.text('数据要导出到哪儿？'), findsOneWidget);
      expect(find.text('复制到剪贴板'), findsOneWidget);
      expect(find.text('系统分享'), findsOneWidget);
      expect(find.text('保存为文件'), findsOneWidget);
      expect(
        find.textContaining('不含密钥'),
        findsWidgets,
        reason: '文案如实（导出数据不含密钥）',
      );
    });
  });

  group('S2 选剪贴板 → 成功提示', () {
    testWidgets('复制到剪贴板 → 提示说清去了哪儿', (tester) async {
      String? copied;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            if (call.method == 'Clipboard.setData') {
              copied =
                  (call.arguments as Map<Object?, Object?>)['text'] as String?;
            }
            return null;
          });

      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制到剪贴板'));
      await tester.pumpAndSettle();

      expect(copied, isNotNull);
      final payload = jsonDecode(copied!) as Map<String, dynamic>;
      expect(
        payload.keys.length,
        24,
        reason: '24 键（原 22 键 + crossDomainLinks + chat.archives）',
      );
      expect(find.textContaining('已导出数据'), findsOneWidget);
      expect(find.textContaining('剪贴板'), findsOneWidget);
    });
  });

  group('S3 通道失败 → 如实失败提示', () {
    testWidgets('剪贴板写不进 → 就地报错（不假报成功）', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            // ⚠️ **只让剪贴板失败**（别的平台调用照常放行 → 不产生无关异常）。
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'FAIL');
            }
            return null;
          });

      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制到剪贴板'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('已导出数据'),
        findsNothing,
        reason: '**不出现成功文案**（OV-2）',
      );
      expect(find.textContaining('没能复制到剪贴板'), findsOneWidget);
    });
  });

  group('S4b 分享 / 文件通道失败的**渲染级**降级', () {
    testWidgets('系统分享失败 → 就地报错（无成功文案）', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            throw PlatformException(code: 'FAIL');
          });

      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('系统分享'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('已导出数据'),
        findsNothing,
        reason: '**不出现成功文案**（OV-2）',
      );
      expect(find.textContaining('系统分享没能调起来'), findsOneWidget);
    });

    testWidgets('SAF 保存失败 → 就地报错（无成功文案）', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_safChannel, (MethodCall call) async {
            return false;
          });

      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存为文件'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('已导出数据'),
        findsNothing,
        reason: '**不出现成功文案**（OV-2）',
      );
      expect(find.textContaining('没能存成文件'), findsOneWidget);
    });
  });

  group('S4 取消选通道 → 什么都不改', () {
    testWidgets('CC-0055 关掉通道选择时不读盘、不复制、不报成功', (tester) async {
      var clipboardCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            if (call.method == 'Clipboard.setData') clipboardCalls++;
            return null;
          });

      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);
      store.readLog.clear();
      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      // 点遮罩关闭 sheet（= 取消）。
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(store.readLog, isEmpty);
      expect(clipboardCalls, 0, reason: '取消 → **没复制**');
      expect(find.textContaining('已导出数据'), findsNothing);
      expect(find.textContaining('已取消导出'), findsOneWidget);
    });
  });
}
