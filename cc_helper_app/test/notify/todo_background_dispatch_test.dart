// ============================================================================
// test/notify/todo_background_dispatch_test.dart —— 后台回调**共享分发器**
// （批 9 S5 · §4 / §3.6；PRO-AC-40 互不吞）
// ----------------------------------------------------------------------------
// 依据：工程设计 §4.2（动作→完成事务；划掉→仅移除显示）+ 批 6 既有 ack 链
//       （同一后台注册位按 actionId 路由，expiry 行为不变 PRO-AC-40）。
//
// 【分层纪律】
//   · 路由判定为**纯函数**（todoBackgroundRouteOf）逐分支断言；
//   · 划掉维护走真链路（mock SharedPreferences → 台账落键核对）；
//   · 完成事务本体在 todo_complete_action_test.dart（注入路径）；OS 层证据
//     归模拟器走查。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/notify/background_scan.dart'
    show isAckActionResponse;
import 'package:cc_helper_app/notify/notify_copy.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show
        loadTodoSettingsPrefs,
        todoGroupSummaryNotificationId,
        todoNotificationIdFor;
import 'package:cc_helper_app/notify/todo_complete_action.dart';
import 'package:cc_helper_app/notify/todo_reminder_publisher.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('路由判定（纯函数 · 三路互不吞）', () {
    test('complete 动作 → todoComplete', () {
      final route = todoBackgroundRouteOf(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: NotifyCopy.todoCompleteActionId,
          payload: 'todo-reminder|t-1|1|1',
        ),
      );
      expect(route, 'todoComplete');
    });

    test('ack 动作 → expiryAck（批 6 链路不变；PRO-AC-40）', () {
      const response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: NotifyCopy.ackActionId,
        payload: 'expiry|item-1|bucket-a',
      );
      expect(todoBackgroundRouteOf(response), 'expiryAck');
      expect(isAckActionResponse(response), isTrue);
    });

    test('划掉 → todoDismissed（正文点击/其它动作 → ignore）', () {
      expect(
        todoBackgroundRouteOf(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.notificationDismissed,
            id: 7,
          ),
        ),
        'todoDismissed',
      );
      expect(
        todoBackgroundRouteOf(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
            payload: 'todo-reminder|t-1|1|1',
          ),
        ),
        'ignore',
        reason: '正文点击走收件箱深链，不进后台链',
      );
      expect(
        todoBackgroundRouteOf(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: 'snooze',
          ),
        ),
        'ignore',
        reason: '无稍后/再次提醒动作（U20）：不认识的动作不处理',
      );
    });
  });

  group('划掉维护（真链路 · mock 轻偏好）', () {
    test('dismissed 子通知 → 台账移除（任务面不动，PRO-AC-60 组件面）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.todoNotifyChildren: jsonEncode(<Object?>[
          <String, Object?>{
            'todoId': 'a',
            'notificationId': todoNotificationIdFor('a'),
            'title': 'A',
          },
          <String, Object?>{
            'todoId': 'b',
            'notificationId': todoNotificationIdFor('b'),
            'title': 'B',
          },
        ]),
      });
      // 直接打生产维护口（dispatcher 的 dismissed 分支目标）。
      final publisher = GroupedTodoReminderPublisher(
        prefs: await loadTodoSettingsPrefs(),
      );
      await publisher.handleDismissed(todoNotificationIdFor('a'));
      final registry = TodoNotifyChildRegistry(await loadTodoSettingsPrefs());
      final entries = await registry.read();
      expect(entries.map((TodoNotifyChildEntry e) => e.todoId), <String>['b']);
    });

    test('dismissed 摘要 → 台账不动', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.todoNotifyChildren: jsonEncode(<Object?>[
          <String, Object?>{
            'todoId': 'a',
            'notificationId': todoNotificationIdFor('a'),
            'title': 'A',
          },
        ]),
      });
      final publisher = GroupedTodoReminderPublisher(
        prefs: await loadTodoSettingsPrefs(),
      );
      await publisher.handleDismissed(todoGroupSummaryNotificationId());
      final registry = TodoNotifyChildRegistry(await loadTodoSettingsPrefs());
      expect(await registry.read(), hasLength(1));
    });
  });

  group('runTodoCompleteAction 注入路径（后台回调的目标函数）', () {
    test('todoId 为空 → notFound（payloadInvalid；不写不撤）', () async {
      final outcome = await runTodoCompleteAction(
        todoId: '',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'notFound');
      expect(outcome.reason, 'payloadInvalid');
    });
  });
}
