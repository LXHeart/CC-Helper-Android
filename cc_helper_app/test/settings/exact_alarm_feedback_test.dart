// ============================================================================
// test/settings/exact_alarm_feedback_test.dart —— 准点授权跳转的**反馈口径**
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B6-07-exact-alarm-jump-false-failure-copy.md
//       （设备走查 TC-B6-304：跳转**成功**却显示红色「跳不过去」兜底文案 · P3）
//       + docs/android/requirements/aux-ui.md §2 通知组 + AUX-AC-13
//       + requirements/overview.md OV-2（失败才用失败样式）
//
// 【根因（插件语义 · 已核源码）】
//   插件 `requestExactAlarmsPermission` 的返回 bool = **返回时的授权现状**
//   （`onActivityResult` → `alarmManager.canScheduleExactAlarms()`），
//   **不是导航成败** → 「跳到系统页但没授权就返回」（引导路径最常见）必然 false，
//   而**导航事实上成功** → 原文案把它说成「跳不过去」= **误导**。
//
// 【覆盖】
//   · 逻辑层：三态 → 反馈文案 / 危险色（granted / returnedWithoutGrant / failed）；
//   · 渲染层：设置页点「准时提醒」行 → **有授权返回**与**未授权返回**两分支
//     的反馈**如实呈现**（不再出现「跳不过去」，且**不走危险色**）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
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

/// 可编排的**动作口**替身（注入 → 分支可控）。
class _FakeActions implements NotificationActions {
  _FakeActions(this.jumpResult);

  /// 准点授权跳转的结果。
  final ExactAlarmJumpResult jumpResult;

  @override
  Future<ExactAlarmJumpResult> requestExactAlarmsPermission() async =>
      jumpResult;

  @override
  Future<bool> openNotificationSettings() async => true;
}

/// 泵起设置页（注入动作口 → 跳转分支可控）。
Future<void> _pumpSettings(
  WidgetTester tester, {
  required StorageSession session,
  required NotificationActions actions,
}) async {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // ⚠️ 通道必须 mock（见 `app_settings_channel_mock.dart`）：未 mock 时
  //   设置页刷新卡在 `readIncluded()`（FakeAsync 里永远不回）。
  mockAppSettingsChannel();
  addTearDown(clearAppSettingsChannelMock);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        notificationActionsProvider.overrideWithValue(actions),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 点「准时提醒」行 → 等反馈落定。
Future<void> _tapExactAlarmRow(WidgetTester tester) async {
  await tester.tap(find.text('准时提醒'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  for (final receipt in [
    AlarmReceipt.exact,
    AlarmReceipt.approximate,
    AlarmReceipt.failed,
  ]) {
    testWidgets('CC-0131 设置页展示 ${receipt.name} 实际登记回执', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        kTodoAlarmChannel,
        (call) async =>
            call.method == 'lastScheduleResult' ? receipt.name : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(kTodoAlarmChannel, null),
      );
      await _pumpSettings(
        tester,
        session: await _buildSession(),
        actions: _FakeActions(ExactAlarmJumpResult.granted),
      );
      expect(find.textContaining(receipt.label), findsOneWidget);
    });
  }
  group('准点授权跳转结果 → 就地反馈（逻辑层 · D-B6-07）', () {
    test('granted → 「已授权准点提醒」+ 不走危险色', () {
      final feedback = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.granted,
      );
      expect(feedback.text, contains('已授权'));
      expect(feedback.danger, isFalse);
    });

    test('returnedWithoutGrant → **中性如实**（不说「跳不过去」）+ 不走危险色', () {
      final feedback = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.returnedWithoutGrant,
      );
      expect(feedback.text, contains('还没授权'));
      expect(feedback.text, contains('后台提醒可能延迟'));
      expect(feedback.text, contains('允许设置闹钟和提醒'));
      expect(
        feedback.text,
        isNot(contains('跳不过去')),
        reason: '**导航事实上成功了** → 不能说「跳不过去」（D-B6-07）',
      );
      expect(feedback.danger, isFalse, reason: '正常路径**不报红色失败**（OV-2）');
    });

    test('failed（真跳不动）→ 手动路径 + 危险色', () {
      final feedback = NotificationPermission.exactAlarmFeedback(
        ExactAlarmJumpResult.failed,
      );
      expect(feedback.text, NotificationPermission.manualPathHint);
      expect(feedback.danger, isTrue, reason: '真失败才走危险色');
    });

    test('插件回的 bool → 三态：**false = 回来了没授权**（不是「跳不动」）', () {
      expect(
        NotificationPermission.exactAlarmJumpResultOf(true),
        ExactAlarmJumpResult.granted,
      );
      expect(
        NotificationPermission.exactAlarmJumpResultOf(false),
        ExactAlarmJumpResult.returnedWithoutGrant,
        reason: '**false ≠ 跳不动**（D-B6-07 根因：插件回的是授权现状）',
      );
    });

    test('平台通道不可用（单测环境）→ failed（真跳不动 → 给手动路径）', () async {
      expect(
        await NotificationPermission.requestExactAlarmsPermission(),
        ExactAlarmJumpResult.failed,
      );
    });
  });

  group('设置页 · 准点提醒行跳转反馈（渲染级 · D-B6-07）', () {
    testWidgets('**有授权返回** → 显示「已授权准点提醒」', (tester) async {
      final session = await _buildSession();
      await _pumpSettings(
        tester,
        session: session,
        actions: _FakeActions(ExactAlarmJumpResult.granted),
      );

      await _tapExactAlarmRow(tester);

      expect(find.textContaining('已授权准点提醒'), findsOneWidget);
      expect(find.textContaining('跳不过去'), findsNothing);
    });

    testWidgets('**未授权返回**（跳转成功）→ 中性如实文案 + **非危险色**', (tester) async {
      final session = await _buildSession();
      await _pumpSettings(
        tester,
        session: session,
        actions: _FakeActions(ExactAlarmJumpResult.returnedWithoutGrant),
      );

      await _tapExactAlarmRow(tester);

      // ① 显示当前授权状态和后台延迟提示。
      expect(
        find.textContaining('还没授权准点提醒'),
        findsOneWidget,
        reason: '**中性如实**（D-B6-07：不要说「跳不过去」）',
      );
      expect(
        find.text(NotificationPermission.exactAlarmNotGrantedCopy),
        findsOneWidget,
        reason: '完整说明后台延迟风险和授权路径',
      );
      // ② **不再说「跳不过去」**（缺陷本身）。
      expect(
        find.textContaining('跳不过去'),
        findsNothing,
        reason: '跳转**事实上成功** → 兜底失败文案不该出现',
      );
      // ③ **不走危险色**（正常路径不报红色失败）。
      final note = tester.widget<SettingsNoteText>(
        find.widgetWithText(
          SettingsNoteText,
          NotificationPermission.exactAlarmNotGrantedCopy,
        ),
      );
      expect(note.danger, isFalse, reason: '「回来了但没授权」是正常路径 → 非危险色');

      // ④ 反馈**贴在「准时提醒」行下方**（就地反馈 · D-B3-05）。
      final rowY = tester.getTopLeft(find.text('准时提醒')).dy;
      final noteY = tester.getTopLeft(find.textContaining('还没授权准点提醒')).dy;
      expect(noteY, greaterThan(rowY), reason: '反馈在**触发行下方**');
    });

    testWidgets('**没跳成** → 手动路径说明 + 危险色', (tester) async {
      final session = await _buildSession();
      await _pumpSettings(
        tester,
        session: session,
        actions: _FakeActions(ExactAlarmJumpResult.failed),
      );

      await _tapExactAlarmRow(tester);

      expect(find.textContaining('跳不过去'), findsOneWidget);
      final note = tester.widget<SettingsNoteText>(
        find.widgetWithText(
          SettingsNoteText,
          NotificationPermission.manualPathHint,
        ),
      );
      expect(note.danger, isTrue, reason: '真失败才走危险色');
    });
  });
}
