// ============================================================================
// test/settings/export_feedback_test.dart —— 导出通道的**三态反馈**（D-B7-03）
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B7-03-share-cancel-copy.md
//       （系统分享面板**成功调起**后用户 BACK 取消 → 界面却说
//        「系统分享没能调起来」→ **文案与事实不符**）
//       + requirements/overview.md OV-2（失败不假报成功 / 不谎报）
//
// 【覆盖】
//   F1 **模型级**：分享三态（成功 / 取消 / 失败）→ 文案 + 告警标志**各不相同**；
//   F2 **模型级**：取消态**不得**出现「没能调起来」字样；
//   F3 **页面级（呈现级）**：取消 → 中性文案 + **非危险色**；
//   F4 **页面级（呈现级）**：成功 → 成功文案（含字节数、不含密钥）+ 非危险色；
//   F5 **页面级（呈现级）**：调起失败 → 失败文案 + **危险色**；
//   F6 **页面级（呈现级）**：没能确认结果 → 如实文案 + 危险色；
//   F7 **同族核对**：通知授权两处的反馈口径**不被本次改动破坏**。
//
// 【通道层三码】已在 `test/settings/export_channels_test.dart` 覆盖
//   （`shareFailed` / `shareDismissed` / `shareUnavailable` 各自可区分）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/backup.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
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

/// 走一遍「导出 → 系统分享」并返回**反馈行**的呈现（文案 + 颜色）。
Future<(String, Color?)> _runShareExport(
  WidgetTester tester,
  StorageSession session,
) async {
  await _pumpSettings(tester, session);
  await tester.tap(find.text('导出数据'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('系统分享'));
  await tester.pumpAndSettle();
  // ⚠️ **呈现级断言**：取**渲染出来的那条反馈**（`SettingsNoteText`）→
  //   再取它渲染出的 `Text` 的**实际颜色**（危险色 / 普通色）。
  final note = tester.widget<SettingsNoteText>(find.byType(SettingsNoteText));
  final rendered = tester.widget<Text>(find.text(note.text));
  return (note.text, rendered.style?.color);
}

void main() {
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

  group('F1/F2 模型级 · 三态可区分', () {
    test('F1/F2 · 成功 / 取消 / 失败 → 文案与告警标志各不相同（含反向断言）', () {
      final success = exportChannelFeedback(
        channel: ExportChannel.share,
        ok: true,
        reason: null,
        byteSize: 128,
      );
      final dismissed = exportChannelFeedback(
        channel: ExportChannel.share,
        ok: false,
        reason: 'shareDismissed',
        byteSize: 128,
      );
      final failed = exportChannelFeedback(
        channel: ExportChannel.share,
        ok: false,
        reason: 'shareFailed',
        byteSize: 128,
      );
      final unavailable = exportChannelFeedback(
        channel: ExportChannel.share,
        ok: false,
        reason: 'shareUnavailable',
        byteSize: 128,
      );

      expect(success.text, contains('已导出数据'));
      expect(success.text, contains('128 字节'));
      expect(success.text, contains('不含密钥'));
      expect(success.danger, isFalse);

      expect(dismissed.text, contains('已取消分享'));
      expect(dismissed.text, contains('数据已生成'));
      expect(dismissed.danger, isFalse, reason: '**用户取消不是错误** → 不走危险色');

      expect(failed.text, contains('没能调起来'));
      expect(failed.danger, isTrue);

      expect(unavailable.text, contains('没能确认分享结果'));
      expect(unavailable.danger, isTrue);

      // ⚠️ **反向断言**：取消路径**不得**出现「没能调起来」。
      expect(dismissed.text, isNot(contains('没能调起来')));
      expect(dismissed.text, isNot(contains('没能确认')));
    });

    test('F1b · 剪贴板 / 文件通道口径不变（失败即如实失败）', () {
      final clipboard = exportChannelFeedback(
        channel: ExportChannel.clipboard,
        ok: false,
        reason: 'clipboardFailed',
        byteSize: 10,
      );
      final file = exportChannelFeedback(
        channel: ExportChannel.file,
        ok: false,
        reason: 'fileSaveFailed',
        byteSize: 10,
      );
      expect(clipboard.text, contains('没能复制到剪贴板'));
      expect(clipboard.danger, isTrue);
      expect(file.text, contains('没能存成文件'));
      expect(file.danger, isTrue);
    });
  });

  group('F3/F4/F5/F6 页面级（呈现级）', () {
    testWidgets('分享被取消 → 中性文案 + 非危险色（**没说没能调起来**）', (tester) async {
      // ⚠️ share_plus 的状态映射：`''` = dismissed（用户关掉面板）。
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            return '';
          });

      final session = await _buildSession(_seededStore());
      final (text, color) = await _runShareExport(tester, session);

      expect(text, contains('已取消分享'), reason: '取消 → 如实说取消');
      expect(text, contains('数据已生成'), reason: '导出数据本体确实生成了');
      expect(text, isNot(contains('没能调起来')), reason: '**反向断言**（D-B7-03）');
      expect(
        color,
        AppTokens.of(Brightness.light).color('sub'),
        reason: '取消 → **普通样式**（不是告警色）',
      );
      expect(color, isNot(AppTokens.of(Brightness.light).color('danger')));
    });

    testWidgets('分享完成 → 成功文案 + 普通样式', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            return 'success';
          });

      final session = await _buildSession(_seededStore());
      final (text, color) = await _runShareExport(tester, session);

      expect(text, contains('已导出数据'));
      expect(text, contains('不含密钥'));
      expect(text, isNot(contains('已取消分享')));
      expect(color, AppTokens.of(Brightness.light).color('sub'));
    });

    testWidgets('分享调起失败 → 失败文案 + 告警色', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            throw PlatformException(code: 'FAIL');
          });

      final session = await _buildSession(_seededStore());
      final (text, color) = await _runShareExport(tester, session);

      expect(text, contains('系统分享没能调起来'));
      expect(text, isNot(contains('已取消分享')));
      expect(
        color,
        AppTokens.of(Brightness.light).color('danger'),
        reason: '失败 → 告警样式保留',
      );
    });

    testWidgets('分享结果无法确认 → 如实文案 + 告警色', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
            return 'dev.fluttercommunity.plus/share/unavailable';
          });

      final session = await _buildSession(_seededStore());
      final (text, color) = await _runShareExport(tester, session);

      expect(text, contains('没能确认分享结果'));
      expect(text, isNot(contains('已取消分享')));
      expect(color, AppTokens.of(Brightness.light).color('danger'));
    });
  });

  group('F7 同族核对 · 通知授权口径不被破坏', () {
    testWidgets('准点提醒授权：回来了但没授权 → 中性文案（不走危险色）', (tester) async {
      final session = await _buildSession(_seededStore());
      await _pumpSettings(tester, session);

      // ⚠️ **D-B6-07 的三态口径**：本用例只核对**文案与危险色的呈现口径**
      //   不被本次改动破坏（导出通道的改动不碰通知这条链）。
      final granted = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.granted,
      );
      expect(granted.danger, isFalse);
      expect(granted.text, contains('已授权准点提醒'));

      final returnedWithoutGrant = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.returnedWithoutGrant,
      );
      expect(
        returnedWithoutGrant.danger,
        isFalse,
        reason: '回来了但没授权 → **中性**（不假装跳不过去）',
      );

      final failed = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.failed,
      );
      expect(failed.danger, isTrue, reason: '真跳不动 → 告警色');
    });
  });
}
