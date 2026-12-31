// ============================================================================
// test/notify/notification_response_test.dart —— 通知响应的**筛选**（顺手修 12）
// ----------------------------------------------------------------------------
// 依据：批 6 fix-attempt-1 · **顺手修 12**
//       （actionId 校验：仅认 'ack'；dismissed 响应类型过滤）
//       + 正确审 C-B6-07 / C-B6-08（动作按 id 区分；dismiss ≠ 点开）
//
// 【覆盖】
//   · 动作响应：**只认** `actionId == 'ack'`（通知体点击不算动作）；
//   · 收件箱：**过滤 dismissed**（用户划掉通知 ≠ 点开通知 → 不触发落点链）。
// ============================================================================

import 'package:cc_helper_app/notify/background_scan.dart';
import 'package:cc_helper_app/notify/notification_service.dart';
import 'package:cc_helper_app/notify/notify_copy.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('动作响应 · actionId 校验', () {
    test('`ack` → 是动作响应', () {
      expect(
        isAckActionResponse(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: NotifyCopy.ackActionId,
          ),
        ),
        isTrue,
      );
    });

    test('别的 actionId → **不是**动作响应（未来加动作不会误 ack）', () {
      expect(
        isAckActionResponse(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: 'snooze',
          ),
        ),
        isFalse,
      );
    });

    test('通知体点击（无 actionId）→ **不是**动作响应（走落点路径）', () {
      expect(
        isAckActionResponse(
          const NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
          ),
        ),
        isFalse,
      );
    });
  });

  group('收件箱 · dismissed 过滤', () {
    test('dismissed 响应**不进**收件箱（不触发落点链）', () async {
      final inbox = NotificationInbox.instance..reset();
      final received = <NotificationResponse>[];
      final sub = inbox
          .responsesFor(NotificationTarget.chat)
          .listen(received.add);
      addTearDown(() {
        sub.cancel();
        inbox.reset();
      });

      inbox.push(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.notificationDismissed,
          payload: 'expiry-alert|i1|2026-11-26|three',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, isEmpty, reason: '划掉通知 ≠ 点开通知');

      inbox.push(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'expiry-alert|i1|2026-11-26|three',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received.length, 1, reason: '点开通知照常进收件箱');
    });
  });
}
