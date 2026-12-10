// ============================================================================
// notify/todo_deep_link.dart —— todo 子通知**正文深链**的落点接线（批 9 S5 · §4.2）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §4.2（正文点击 →
//       深链该待办**本地详情**——冷启动/运行中同可达；对象已删除 → 诚实失效态，
//       不伪造空任务、不跳对话，PRO-AC-27 / PRO-AC-59）+ AD-025（正文点击进入
//       对应本地待办详情，可离线编辑/完成）。
//
// 【落点】lib/data_center/ 的既有 [ModuleDetailPage]（S3 页面，不重构）：
//   · 对象存在 → 当前本地详情（可离线编辑/完成，与数据中心同源，AUX-AC-31）；
//   · 对象已删 / 读失败 → 详情页既有诚实态（「这条记录已经不在了」/ 读失败卡）；
//   · 旧版本 / 旧 generation 的通知正文 → 同样进**当前**详情（§4.2：以重读库
//     为准；失效反馈归「完成」动作回调路径，不在深链冒充）。
//
// 【挂接】app.dart（路由/落点**最小改动**，注释登记）：
//   · `MaterialApp.navigatorKey = todoDeepLinkNavigatorKey`（深链导航用它）；
//   · MaterialApp 外包一层 [TodoDeepLinkScope]（订阅收件箱 → 解析 → 推详情）。
// ============================================================================

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

import '../data_center/data_center_models.dart' show DataCenterModule;
import '../data_center/module_detail_page.dart' show ModuleDetailPage;
import 'notification_service.dart';
import 'schedule_reminder.dart' show scheduleEventIdOf;
import 'todo_complete_action.dart' show TodoReminderPayload;

/// 深链导航用的**全局 Navigator key**（app.dart 挂到 MaterialApp）。
final GlobalKey<NavigatorState> todoDeepLinkNavigatorKey =
    GlobalKey<NavigatorState>();

/// 订阅收件箱并把 todo 子通知正文点击推到**本地详情**的挂件。
///
/// ⚠️ 放在 MaterialApp **外层**：它只负责订阅与导航，不参与路由树本身。
/// ⚠️ 冷启动路径：NotificationService.init 的 `_handleLaunchDetails` 把首条
///   响应塞进收件箱 → 本挂件 initState 订阅时补发（不丢冷启动落点）。
class TodoDeepLinkScope extends StatefulWidget {
  /// 构造挂件。
  const TodoDeepLinkScope({super.key, required this.child});

  /// 子树（生产 = MaterialApp）。
  final Widget child;

  @override
  State<TodoDeepLinkScope> createState() => _TodoDeepLinkScopeState();
}

class _TodoDeepLinkScopeState extends State<TodoDeepLinkScope> {
  StreamSubscription<NotificationResponse>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = NotificationInbox.instance.responses.listen(_onResponse);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _onResponse(NotificationResponse response) {
    // 只认 todo 子通知的**正文点击**（动作按钮走后台完成事务，不进收件箱链）。
    if (response.notificationResponseType !=
        NotificationResponseType.selectedNotification) {
      return;
    }
    final payload = TodoReminderPayload.tryParse(response.payload);
    if (payload == null) return; // expiry / 摘要等其它通知 → 不是本挂件的事。
    openTodoDetail(todoId: payload.todoId);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 打开该待办的**本地详情**（对象已删 → 详情页诚实失效态，PRO-AC-59）。
///
/// ⚠️ P1-1：日程提醒载荷的 todoId 是 `schedule:<eventId>` 命名空间
///   → 落点改到**日程详情**（否则永远进待办失效态）。
void openTodoDetail({required String todoId}) {
  final navigator = todoDeepLinkNavigatorKey.currentState;
  if (navigator == null) return;
  final scheduleId = scheduleEventIdOf(todoId);
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => ModuleDetailPage(
        module: scheduleId == null
            ? DataCenterModule.todo
            : DataCenterModule.schedule,
        id: scheduleId ?? todoId,
      ),
    ),
  );
}
