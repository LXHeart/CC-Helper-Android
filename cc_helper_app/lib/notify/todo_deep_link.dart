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
//
// 【PA-2A 扩展（步骤 8，工单 §3 步骤 8 / 设计第二章 §3.1）】
//   收件箱是通知**正文点击**的**唯一**消费挂件（app.dart 只挂这一层）→ 每日
//   规划仪式的晨 / 晚推送也在这里分流：载荷 itemId = `ritual:<phase>`（步骤 6
//   的 [DailyRitualPushPayload]）→ 落「今日规划」页 [openDailyPlanPage]。
//   判定只认 `ritual:` 值域；普通到期提醒 / todo 子通知的既有分支不动。
// ============================================================================

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../data_center/data_center_models.dart' show DataCenterModule;
import '../data_center/module_detail_page.dart' show ModuleDetailPage;
import '../today/daily_plan_page.dart' show DailyPlanPage;
import 'daily_ritual_trigger.dart' show DailyRitualPushPayload;
import 'notification_service.dart';
import 'schedule_reminder.dart' show scheduleEventIdOf;
import 'todo_complete_action.dart' show TodoReminderPayload;

/// 深链导航用的**全局 Navigator key**（app.dart 挂到 MaterialApp）。
final GlobalKey<NavigatorState> todoDeepLinkNavigatorKey =
    GlobalKey<NavigatorState>();

/// 订阅收件箱，把通知**正文点击**推到对应本地页面（todo 子通知 → 本地详情；
/// PA-2A 起：仪式晨 / 晚推送 → 「今日规划」页）。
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
    _subscription = NotificationInbox.instance
        .responsesFor(NotificationTarget.navigation)
        .listen(_onResponse);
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
    if (payload != null) {
      openTodoDetail(todoId: payload.todoId);
      return;
    }
    // PA-2A（步骤 8）：仪式晨 / 晚推送的正文点击 → 「今日规划」页。
    //   `tryParse` 只认 itemId 以 `ritual:` 开头且相位认识的载荷（步骤 6 的
    //   编码形态 `expiry-alert|ritual:<phase>|<dateKey>|<bucket>`）——普通
    //   到期提醒、摘要通知、空 payload → null → 不动作（不是本挂件的事）。
    if (DailyRitualPushPayload.tryParse(response.payload) != null) {
      openDailyPlanPage();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 打开「今日规划」页（PA-2A 步骤 8：仪式推送正文点击的落点；设计 §3.1）。
///
/// 与 [openTodoDetail] 同一条导航通道（[todoDeepLinkNavigatorKey]）；页面自己
/// 按设备本地日取今天、按当前数据现算（不依赖推送当时的数据快照）。
void openDailyPlanPage() {
  final navigator = todoDeepLinkNavigatorKey.currentState;
  if (navigator == null) return;
  navigator.push(IslandRoute<void>(builder: (_) => const DailyPlanPage()));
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
    IslandRoute<void>(
      builder: (_) => ModuleDetailPage(
        module: scheduleId == null
            ? DataCenterModule.todo
            : DataCenterModule.schedule,
        id: scheduleId ?? todoId,
      ),
    ),
  );
}
