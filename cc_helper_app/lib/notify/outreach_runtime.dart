import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:outreach_android/outreach_android.dart';
import 'package:workmanager/workmanager.dart';

import '../outreach/notices.dart';
import '../settings/settings_store.dart';
import '../storage/storage_service.dart';
import 'notification_service.dart';
import 'review_runtime.dart';

/// 不透明落点，载荷不含待办编号或标题。
const suggestionPrefix = 'cc-suggestion|';
const _channel = 'cc_local_suggestions';
int _id(String key) => 0x50000000 | int.parse(key.substring(0, 7), radix: 16);

/// 本机触达独立检查，不改变既有扫描或联网回顾的频率。
const localOutreachTaskName = 'cc_local_outreach';

/// 尽力在忙闲变化后复查，不把系统周期当作准点承诺。
Future<void> registerLocalOutreach() => Workmanager().registerPeriodicTask(
  localOutreachTaskName,
  localOutreachTaskName,
  frequency: const Duration(minutes: 15),
  existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
);

/// 工作线程只发本机建议。前台变更时只撤旧预览，不补投。
Future<void> syncSuggestions(StorageService db, {SettingsPrefs? prefs}) async {
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    await NoticeEngine(db).scan(
      prefs: prefs ?? MemorySettingsPrefs(),
      reconcileOnly: prefs == null,
      available: () async {
        if (ReviewForeground.active ||
            !await outreachAvailable() ||
            !await initializeNotificationPlugin(plugin)) {
          return false;
        }
        final channels = await plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.getNotificationChannels();
        return channels != null &&
            !channels.any(
              (c) => c.id == _channel && c.importance == Importance.none,
            );
      },
      cancel: (id) => plugin.cancel(id: _id(id)),
      post: (item, remaining) async {
        if (remaining <= 0 ||
            ReviewForeground.active ||
            !await outreachAvailable()) {
          return false;
        }
        await plugin.show(
          id: _id(item.id),
          title: 'CC',
          body: item.preview,
          payload: '$suggestionPrefix${item.id}',
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channel,
              '事务建议',
              icon: 'ic_notification',
              visibility: NotificationVisibility.private,
              onlyAlertOnce: true,
              timeoutAfter: remaining,
            ),
          ),
        );
        return true;
      },
    );
  } on Object {
    // 读取或发布不确定时不通过其他通道重试。
  }
}
