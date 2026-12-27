// ============================================================================
// test/settings/exact_alarm_guide_test.dart —— 准点提醒一次性引导（批 P0-3）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（设置页对「未授精确闹钟」给一次性引导，复用既有通知
// 权限引导的文案和跳转方式）+ `lib/settings/notification_permission.dart`
// （`exactAlarmGuideCopy`）+ `lib/settings/settings_page.dart`
// （`_refreshNotificationStates` 的一次性引导）。
//
//
// · 逻辑层：引导文案非空、说明后台延迟、不含「回来了」（与返回后
// 文案 `exactAlarmNotGrantedCopy` 区分：引导时用户还没去过授权页）；
// · 渲染层：打开设置页 → 引导出现（单测环境插件不可用 → `canScheduleExact`
// 回 false，与行「去授权」口径一致）；点「关闭」→ 消失；
// 再打开 → 不再出现（持久标志已写，只出现一次）；
// · 电池引导在单测环境不抢占（`readIncluded` → unknown，不引导）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/battery_optimization.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/app_settings_channel_mock.dart';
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

/// 可编排的**动作口**替身（注入 → 分支可控；本文件不点行，只需占位）。
class _FakeActions implements NotificationActions {
  @override
  Future<ExactAlarmJumpResult> requestExactAlarmsPermission() async =>
      ExactAlarmJumpResult.returnedWithoutGrant;

  @override
  Future<bool> openNotificationSettings() async => true;
}

/// 泵起设置页（与 `exact_alarm_feedback_test.dart` 同口径）。
Future<void> _pumpSettings(
  WidgetTester tester, {
  required StorageSession session,
}) async {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        // ⚠️ P0-1 之后密钥槽口默认是平台通道（flutter_secure_storage），
        //   单测里必须用内存替身，否则 FileKeyStore.load() 读槽抛错、
        //   设置页切失败态、一次性引导不出现（与 exact_alarm_feedback_test
        //   同口径）。
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        notificationActionsProvider.overrideWithValue(_FakeActions()),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotifySessionMemory.reset();
    // ⚠️ 通道必须 mock（见 `app_settings_channel_mock.dart`）：未 mock 时
    //   `readIncluded` 在 FakeAsync 里永远不回，刷新卡住、引导不出现。
    mockAppSettingsChannel();
  });

  tearDown(() {
    NotifySessionMemory.reset();
    clearAppSettingsChannelMock();
  });

  group('准点引导文案（逻辑层）', () {
    test('说明后台提醒可能延迟并指明授权入口', () {
      expect(NotificationPermission.exactAlarmGuideCopy, contains('准时提醒'));
      expect(NotificationPermission.exactAlarmGuideCopy, contains('后台提醒可能延迟'));
      expect(
        NotificationPermission.exactAlarmGuideCopy,
        isNot(contains('回来了')),
        reason: '引导时用户**还没去过**授权页，不能说「回来了」',
      );
    });
  });

  group('设置页 · 准点一次性引导（渲染层）', () {
    testWidgets('打开即出现一次；点「关闭」消失；再打开不再出现', (tester) async {
      final session = await _buildSession();
      await _pumpSettings(tester, session: session);

      // ① 打开即出现（单测环境插件不可用 → 未授权口径，与行「去授权」一致）。
      expect(
        find.text(NotificationPermission.exactAlarmGuideCopy),
        findsOneWidget,
      );
      // ② 电池引导不抢占（读不出来 → unknown，不引导）。
      expect(find.text(BatteryOptimization.guideCopy), findsNothing);

      // ③ 点「关闭」→ 提示消失。
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(
        find.text(NotificationPermission.exactAlarmGuideCopy),
        findsNothing,
      );

      // ④ 再打开设置页 → 不再出现（持久标志已写，只出现一次）。
      await _pumpSettings(tester, session: session);
      expect(
        find.text(NotificationPermission.exactAlarmGuideCopy),
        findsNothing,
      );
    });
  });
}
