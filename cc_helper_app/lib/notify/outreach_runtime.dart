import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:outreach_android/outreach_android.dart';
import 'package:workmanager/workmanager.dart';
import 'package:path_provider/path_provider.dart';

import '../agent/commands/scheduled_task_commands.dart';
import '../outreach/notices.dart';
import '../settings/settings_store.dart';
import '../storage/file_raw_store.dart';
import '../storage/outreach_state.dart';
import '../storage/raw_store.dart';
import '../storage/restore_snapshot.dart';
import '../storage/scheduled_task_store.dart';
import '../storage/storage_service.dart';
import 'notification_service.dart';
import 'review_runtime.dart';

/// 不透明落点，载荷不含待办编号或标题。
const suggestionPrefix = 'cc-suggestion|';
const _channel = 'cc_local_suggestions';
int _id(String key) => 0x50000000 | int.parse(key.substring(0, 7), radix: 16);

/// 本机触达独立检查，不改变既有扫描或联网回顾的频率。
const localOutreachTaskName = 'cc_local_outreach';

/// 用户已约定的跟进独立于建议开关。
const followTaskName = 'cc_scheduled_follow';

Future<void> _work(String name, bool enabled) async {
  if (enabled) {
    await Workmanager().registerPeriodicTask(
      name,
      name,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } else {
    await Workmanager().cancelByUniqueName(name);
  }
}

Future<void> _workQueue = Future.value();

/// 依次取最新状态，避免先前的注册在关闭操作之后完成。
Future<void> registerLocalOutreach([RawStore? store]) => _workQueue = _workQueue
    .then((_) async {
      final raw =
          store ?? FileRawStore(await getApplicationDocumentsDirectory());
      try {
        final state = await OutreachState(raw).read(withClues: false);
        await _work(localOutreachTaskName, state['enabled'] != false);
      } on Object {
        // 建议设置读取失败不影响已约定的跟进。
      }
      final tasks = ScheduledTaskStore(rawStore: RestoreBusinessStore(raw));
      final read = await tasks.loadState();
      if (ScheduledTaskStore.isReadError(read.state)) return;
      final commands = ScheduledTaskCommands(tasks);
      await _work(
        followTaskName,
        read.tasks.any(
          (task) =>
              task.isActive &&
              task.id.startsWith('follow-') &&
              !commands.isOnceTerminal(task),
        ),
      );
    })
    .catchError((Object _) {
      // 系统调度不可用时留待下次启动重试。
    });

/// 工作线程只发本机建议。前台变更时只撤旧预览，不补投。
Future<void> syncSuggestions(StorageService db, {SettingsPrefs? prefs}) async {
  // Also retry on launch and periodic work, even when suggestions are disabled.
  await db.scheduleStore.finishHistoryCleanup();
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
