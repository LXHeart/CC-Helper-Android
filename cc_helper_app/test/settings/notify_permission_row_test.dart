// ============================================================================
// test/settings/notify_permission_row_test.dart —— 通知组权限状态行（§三·10）
// ----------------------------------------------------------------------------
// 依据：2026-11-23 批 6 派发简报 §三·10
//       （「设置页『系统通知权限』行现为静态『查看』——改为**状态如实显示**
//         （已允许/未允许/状态未知，沿 notification_permission.dart 三态）+
//         返回设置页时刷新；『准时提醒』行返回后授权状态如实更新」）
//       + docs/android/requirements/aux-ui.md §2（通知组）+ AUX-AC-13
//       + requirements/overview.md OV-3（读不出来就说读不出来）
//
// 【覆盖】
//   · 权限行**不再**是静态「查看」，而是**三态如实显示**；
//   · 平台通道不可用（单测环境）→ 显示「状态未知」（**不假装已允许**）；
//   · 「准时提醒」行显示授权态（未授权 → 「去授权」）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_settings_channel_mock.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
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

void main() {
  testWidgets('通知组：权限行**如实显示三态**；准时提醒行显示授权态', (tester) async {
    // ⚠️ 用**高视口**让通知组一次全渲染（默认 600 高只露头两组）。
    tester.view.physicalSize = const Size(900, 3400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // ⚠️ 通道必须 mock（见 `app_settings_channel_mock.dart`）：未 mock 时
    //   `readIncluded` 在 FakeAsync 里永远不回，刷新卡住、三行永远「状态未知」。
    mockAppSettingsChannel();
    addTearDown(clearAppSettingsChannelMock);
    final session = await _buildSession();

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

    expect(find.text('系统通知权限'), findsOneWidget);
    expect(find.text('查看'), findsNothing, reason: '权限行不再是静态「查看」（改为状态如实显示）');
    // ⚠️ 单测环境**平台通道不可用** → 三态里的 unknown → 「状态未知」
    //   （**不假装已允许**，OV-3）。
    // ⚠️ **批 P0-3**：电池白名单行同为 unknown → 「状态未知」共两处
    //   （权限行 + 电池行；准时提醒行是明确未授权 → 「去授权」，不算在内）。
    expect(find.text('状态未知'), findsNWidgets(2));
    expect(find.text('电池优化白名单'), findsOneWidget);

    expect(find.text('准时提醒'), findsOneWidget);
    expect(find.text('去授权'), findsOneWidget, reason: '未授权 → 显示「去授权」');
  });

  testWidgets('区分锁屏与跨应用显示，用户点击后才打开相应授权页', (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final jumps = <bool>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kAppSettingsTestChannel, (call) async {
          if (call.method == 'alarmDisplay') {
            return {'fullScreen': true, 'overApps': false};
          }
          if (call.method == 'openAlarmDisplay') {
            jumps.add(call.arguments['overApps'] as bool);
            return true;
          }
          return null;
        });
    addTearDown(clearAppSettingsChannelMock);
    final session = await _buildSession();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(jumps, isEmpty);
    for (final label in ['锁屏闹钟全屏显示', '使用其他应用时弹出闹钟']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(jumps, [false, true]);
  });

  group('「准时提醒」行 · 三态文案（S-B6-03）', () {
    test('null（还没读到）→「状态未知」（**不假装未授权**）', () {
      expect(NotificationPermission.exactAlarmLabel(null), '状态未知');
    });

    test('true → 「已授权」；false → 「去授权」', () {
      expect(NotificationPermission.exactAlarmLabel(true), '已授权');
      expect(NotificationPermission.exactAlarmLabel(false), '去授权');
    });
  });
}
