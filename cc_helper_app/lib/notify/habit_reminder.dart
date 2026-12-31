import 'dart:async';
import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../agent/commands/command_outcome.dart';
import '../agent/commands/habit_commands.dart';
import '../bootstrap.dart' show bootstrapStorage;
import '../core_logic/core/core.dart';
import '../settings/notification_permission.dart';
import '../storage/envelope.dart' show Habit;
import '../storage/storage_service.dart';
import 'reminder_planner.dart' show ReminderGlobalSettings;
import 'reminder_scheduler.dart' show isWithinDndWindow;
import 'todo_alarm_bridge.dart';

/// 习惯通知中打卡按钮的动作标识。
const String kHabitReminderActionId = 'habit.checkin';
const String _habitReminderIdsKey = 'cc_helper.habit_reminder_ids';
const AndroidNotificationDetails _habitNotificationDetails =
    AndroidNotificationDetails(
      'habit_reminders',
      '习惯提醒',
      channelDescription: '每日习惯打卡提醒',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_notification',
      category: AndroidNotificationCategory.reminder,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          kHabitReminderActionId,
          '打卡',
          showsUserInterface: true,
          cancelNotification: false,
        ),
      ],
    );

Future<void> _syncQueue = Future<void>.value();

String _dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _alarmKey(String habitId) => 'habit:$habitId';

/// 编码习惯通知载荷，通知点击时用于校验日期和提醒时间。
String habitReminderPayload(String habitId, String dateKey, int minute) =>
    'habit-reminder|$habitId|$dateKey|$minute';

/// 习惯提醒通知使用的稳定通知 id。
int habitReminderNotificationIdFor(String habitId) =>
    todoNotificationIdFor(_alarmKey(habitId));

/// 解析习惯通知载荷，格式不合法时返回 null。
HabitReminderNotification? parseHabitReminderNotification(String? payload) {
  if (payload == null || !payload.startsWith('habit-reminder|')) return null;
  final parts = payload.split('|');
  if (parts.length != 4) return null;
  final minute = int.tryParse(parts[3]);
  if (parts[1].isEmpty || minute == null || minute < 0 || minute > 1439) {
    return null;
  }
  return HabitReminderNotification(
    habitId: parts[1],
    dateKey: parts[2],
    minute: minute,
  );
}

/// 从通知载荷解析出的打卡请求。
class HabitReminderNotification {
  /// 创建通知请求。
  const HabitReminderNotification({
    required this.habitId,
    required this.dateKey,
    required this.minute,
  });

  /// 要打卡的习惯 id。
  final String habitId;

  /// 通知所属的本地日期。
  final String dateKey;

  /// 通知所属的提醒分钟数。
  final int minute;
}

/// 按本地日历推进，跨夏令时也保持原钟点。
DateTime nextHabitReminder(
  DateTime now,
  int minute, {
  required bool checkedToday,
}) {
  final today = DateTime(
    now.year,
    now.month,
    now.day,
    minute ~/ 60,
    minute % 60,
  );
  return !checkedToday && today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, minute ~/ 60, minute % 60);
}

/// 按当前习惯设置重排每日提醒，并撤掉已关闭或已删除习惯的提醒。
Future<bool> syncHabitReminders(
  HabitsStore store, {
  TodoAlarmGateway? bridge,
  DateTime Function()? clock,
}) {
  final completer = Completer<bool>();
  _syncQueue = _syncQueue.then((_) async {
    try {
      completer.complete(
        await _syncHabitReminders(
          store,
          bridge: bridge ?? MethodChannelTodoAlarmBridge(),
          clock: clock,
        ),
      );
    } on Object {
      completer.complete(false);
    }
  });
  return completer.future;
}

Future<bool> _syncHabitReminders(
  HabitsStore store, {
  required TodoAlarmGateway bridge,
  DateTime Function()? clock,
}) async {
  final prefs = await loadTodoSettingsPrefs();
  if (prefs == null) return false;
  final state = await store.loadState();
  if (HabitsStore.isReadError(state.state)) return false;
  final previous = _decodeIds(prefs.getString(_habitReminderIdsKey));
  final now = (clock ?? coreNow)();
  final plugin = FlutterLocalNotificationsPlugin();
  var ok = true;
  final checkedToday = state.checkins
      .where((checkin) => checkin.dateKey == _dayKey(now))
      .map((checkin) => checkin.habitId)
      .toSet();
  final notificationIds = <String>{
    ...previous.where(
      (id) => !state.habits.any(
        (habit) => habit.id == id && habit.reminderMinute != null,
      ),
    ),
    ...checkedToday,
  };
  for (final habitId in notificationIds) {
    try {
      await plugin.cancel(id: habitReminderNotificationIdFor(habitId));
    } on Object {
      ok = false;
    }
  }
  final scheduled = <String>[];
  for (final habit in state.habits) {
    final minute = habit.reminderMinute;
    if (minute == null) continue;
    final target = nextHabitReminder(
      now,
      minute,
      checkedToday: checkedToday.contains(habit.id),
    );
    scheduled.add(habit.id);
    final scheduledOk = await bridge.schedule(
      TodoAlarmPayload(
        source: 'alarm',
        todoId: _alarmKey(habit.id),
        dateKey: _dayKey(target),
        habitId: habit.id,
        reminderMinute: minute,
      ),
      target.millisecondsSinceEpoch,
    );
    if (!scheduledOk) {
      ok = false;
    }
  }
  for (final habitId in previous.where((id) => !scheduled.contains(id))) {
    if (!await bridge.cancel(_alarmKey(habitId))) ok = false;
  }
  if (!await prefs.trySetString(_habitReminderIdsKey, jsonEncode(scheduled))) {
    ok = false;
  }
  return ok;
}

List<String> _decodeIds(String? raw) {
  if (raw == null || raw.isEmpty) return const <String>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const <String>[];
    return decoded.whereType<String>().toList(growable: false);
  } on FormatException {
    return const <String>[];
  }
}

/// 处理习惯闹钟到点，发布通知并续排下一次提醒。
Future<Map<String, Object?>> runHabitReminderAlarm(
  TodoAlarmPayload payload,
  TodoAlarmDeps deps,
) async {
  final habitId = payload.habitId;
  final minute = payload.reminderMinute;
  final dateKey = payload.dateKey;
  if (habitId == null ||
      minute == null ||
      minute < 0 ||
      minute > 1439 ||
      dateKey == null) {
    return <String, Object?>{'ok': false, 'reason': 'payload_invalid'};
  }
  // 先排下一天。读库、通知授权或发布失败都不应切断后续提醒。
  final now = (deps.now ?? coreNow)();
  final next = nextHabitReminder(
    now,
    minute,
    checkedToday: _dayKey(now) == dateKey,
  );
  await deps.bridge.schedule(
    TodoAlarmPayload(
      source: 'alarm',
      todoId: _alarmKey(habitId),
      habitId: habitId,
      dateKey: _dayKey(next),
      reminderMinute: minute,
    ),
    next.millisecondsSinceEpoch,
  );
  final state = await deps.session.service.habitsStore.loadState();
  if (HabitsStore.isReadError(state.state)) {
    return <String, Object?>{'ok': false, 'reason': 'store_unavailable'};
  }
  Habit? habit;
  for (final item in state.habits) {
    if (item.id == habitId) {
      habit = item;
      break;
    }
  }
  if (habit == null || habit.reminderMinute != minute) {
    await deps.bridge.cancel(_alarmKey(habitId));
    await syncHabitReminders(
      deps.session.service.habitsStore,
      bridge: deps.bridge,
      clock: deps.now,
    );
    return <String, Object?>{'ok': true, 'stale': true};
  }
  if (dateKey != _dayKey((deps.now ?? coreNow)())) {
    await syncHabitReminders(
      deps.session.service.habitsStore,
      bridge: deps.bridge,
      clock: deps.now,
    );
    return <String, Object?>{'ok': true, 'stale': true};
  }
  final alreadyChecked = state.checkins.any(
    (checkin) => checkin.habitId == habitId && checkin.dateKey == dateKey,
  );
  if (alreadyChecked) {
    await syncHabitReminders(
      deps.session.service.habitsStore,
      bridge: deps.bridge,
      clock: deps.now,
    );
    return <String, Object?>{'ok': true, 'alreadyChecked': true};
  }
  final settings = deps.settings();
  final dndActive = isWithinDndWindow(
    enabled: settings.dndEnabled,
    startMinute: settings.dndStartMinute,
    endMinute: settings.dndEndMinute,
    nowMinute: now.hour * 60 + now.minute,
  );
  if (dndActive) {
    final end = _dndWindowEndAfter(now, settings);
    if (end != null && _dayKey(end) == dateKey) {
      final deferred = await deps.bridge.schedule(
        payload,
        end.millisecondsSinceEpoch,
      );
      return <String, Object?>{'ok': deferred, 'deferred': true};
    }
    await syncHabitReminders(
      deps.session.service.habitsStore,
      bridge: deps.bridge,
      clock: deps.now,
    );
    return <String, Object?>{'ok': true, 'suppressed': 'dnd'};
  }
  if (await NotificationPermission.readEnabled() !=
      NotificationPermissionState.allowed) {
    return <String, Object?>{'ok': false, 'reason': 'permissionBlocked'};
  }
  final plugin = FlutterLocalNotificationsPlugin();
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'habit_reminders',
      '习惯提醒',
      description: '每日习惯打卡提醒',
      importance: Importance.high,
    ),
  );
  try {
    await plugin.show(
      id: todoNotificationIdFor(_alarmKey(habitId)),
      title: habit.name,
      body: '今天还没有打卡',
      notificationDetails: const NotificationDetails(
        android: _habitNotificationDetails,
      ),
      payload: habitReminderPayload(habitId, dateKey, minute),
    );
  } on Object {
    return <String, Object?>{'ok': false, 'reason': 'notificationFailed'};
  }
  await syncHabitReminders(
    deps.session.service.habitsStore,
    bridge: deps.bridge,
    clock: deps.now,
  );
  return <String, Object?>{'ok': true, 'published': true};
}

DateTime? _dndWindowEndAfter(DateTime at, ReminderGlobalSettings settings) {
  final local = at.toLocal();
  final crossesMidnight = settings.dndStartMinute > settings.dndEndMinute;
  final endsNextDay =
      crossesMidnight &&
      local.hour * 60 + local.minute >= settings.dndStartMinute;
  final end = DateTime(
    local.year,
    local.month,
    local.day + (endsNextDay ? 1 : 0),
    settings.dndEndMinute ~/ 60,
    settings.dndEndMinute % 60,
  );
  return end.isAfter(local) ? end : null;
}

/// 在前台或后台执行通知中的打卡请求。
Future<CommandOutcome> checkInHabitFromNotification(
  HabitReminderNotification reminder, {
  HabitsStore? store,
}) async {
  final resolved =
      store ??
      (await bootstrapStorage()).backgroundSession?.service.habitsStore;
  if (resolved == null) {
    return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
  }
  return HabitsCommands(resolved).checkIn(
    reminder.habitId,
    expectedDay: reminder.dateKey,
    expectedMinute: reminder.minute,
  );
}

/// 处理后台通知动作，成功后撤掉对应通知。
Future<void> handleHabitReminderBackgroundResponse(
  NotificationResponse response,
) async {
  final reminder = parseHabitReminderNotification(response.payload);
  if (reminder == null) return;
  final outcome = await checkInHabitFromNotification(reminder);
  if (!outcome.ok) return;
  await FlutterLocalNotificationsPlugin().cancel(
    id: habitReminderNotificationIdFor(reminder.habitId),
  );
}
