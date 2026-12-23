import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/date_utils.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/schedule_rules.dart';
import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../data_center/data_center_controller.dart';
import '../notify/dnd_window.dart';
import '../notify/reminder_planner.dart';
import '../notify/reminder_preview.dart';
import '../notify/schedule_reminder.dart';
import '../settings/settings_controller.dart' show reminderInputsProvider;
import '../storage/envelope.dart' show ScheduleEvent;
import '../today/scheduled_task_center_page.dart';
import 'island_preferences.dart';

/// 用记录和时间区分同名事项，同一记录的提醒和截止时间相同时只展示一次。
typedef IslandHint = ({IslandHintKind kind, String title, int at, int minutes});

int? _localTime(String? day, String? time, {int fallback = 0}) {
  final date = parseIsoDate(day);
  final minute = time == null ? fallback : parseHhMmToMinute(time);
  if (date == null || minute == null) return null;
  return DateTime(
    date.year,
    date.month,
    date.day,
    minute ~/ 60,
    minute % 60,
  ).millisecondsSinceEpoch;
}

/// 仅投影本地记录，提醒与系统排程使用同一套时区和免打扰规则。
List<IslandHint> upcomingHints({
  required IslandPreferences preferences,
  required DateTime now,
  List<TodoRecord> todos = const [],
  List<ExpiryRecord> items = const [],
  List<ScheduleEvent> events = const [],
  ReminderPreviewInputs? inputs,
  List<ScheduledTaskRecord> tasks = const [],
  int? Function(ScheduledTaskRecord)? nextRun,
}) {
  final start = now.millisecondsSinceEpoch;
  final ends = <IslandHintKind, int>{
    for (final kind in IslandHintKind.values)
      if (preferences.rule(kind).enabled)
        kind:
            start +
            preferences.rule(kind).minutes * Duration.millisecondsPerMinute,
  };
  final matches = <(IslandHintKind, String, int), IslandHint>{};
  void add(
    IslandHintKind source,
    String id,
    String title,
    int? at, {
    bool reminder = false,
  }) {
    final kind = reminder ? IslandHintKind.reminder : source;
    if (at == null || at <= start || at > (ends[kind] ?? -1)) return;
    matches.putIfAbsent(
      (source, id, at),
      () => (
        kind: kind,
        title: title,
        at: at,
        minutes: ((at - start) / Duration.millisecondsPerMinute).ceil(),
      ),
    );
  }

  int? trigger(ReminderPlan plan) => switch (plan.state) {
    'scheduled' => plan.basePointEpoch,
    'deferred' => plan.deferredToEpoch,
    _ => null,
  };
  final remind = ends.containsKey(IslandHintKind.reminder);
  for (final todo in todos) {
    if (todo.completedAt != null) continue;
    if (ends.containsKey(IslandHintKind.todo)) {
      add(
        IslandHintKind.todo,
        todo.id,
        todo.title,
        _localTime(todo.dueDate, todo.dueTime, fallback: 1439),
      );
    }
    if (remind &&
        inputs != null &&
        inputs.reminderSwitchOn &&
        todo.reminder != null) {
      final plan = planTodoReminder(
        task: reminderTaskSpecOfFields(
          dueDate: todo.dueDate,
          dueTime: todo.dueTime,
          reminder: todo.reminder,
        ),
        settings: inputs.settings,
        zone: inputs.zone,
        nowMs: start,
      );
      add(
        IslandHintKind.todo,
        todo.id,
        todo.title,
        trigger(plan),
        reminder: true,
      );
    }
  }
  final from = formatIsoDate(now);
  final until = ends[IslandHintKind.schedule];
  final to = until == null
      ? null
      : formatIsoDate(DateTime.fromMillisecondsSinceEpoch(until));
  for (final event in events) {
    if (to != null) {
      for (final date in scheduleOccurrencesInRange(event, from, to)) {
        add(
          IslandHintKind.schedule,
          event.id,
          event.title,
          _localTime(date, event.startTime),
        );
      }
    }
    if (remind && inputs != null && event.reminder != null) {
      final plan = planScheduleReminder(
        event: event,
        settings: inputs.settings,
        zone: inputs.zone,
        nowMs: start,
      );
      add(
        IslandHintKind.schedule,
        event.id,
        event.title,
        trigger(plan),
        reminder: true,
      );
    }
  }
  if (ends.containsKey(IslandHintKind.items)) {
    for (final item in items) {
      if (item.handledAt != null || item.ackAt != null) continue;
      add(
        IslandHintKind.items,
        item.id,
        item.name,
        _localTime(effectiveExpiryDate(item), null, fallback: 1440),
      );
    }
  }
  if (remind && nextRun != null) {
    for (final task in tasks) {
      if (task.isActive && task.actionKind == scheduledTaskActionRemind) {
        add(IslandHintKind.reminder, task.id, task.title, nextRun(task));
      }
    }
  }
  return matches.values.toList()..sort((a, b) => a.at.compareTo(b.at));
}

/// 所有页面共用同一条提示。切换提示时复用列表，不重新读库或计算排程。
final NotifierProvider<IslandHintController, IslandHint?> islandHintProvider =
    NotifierProvider.autoDispose<IslandHintController, IslandHint?>(
      IslandHintController.new,
    );

/// 仅在前台刷新，按分钟更新筛选范围。
class IslandHintController extends Notifier<IslandHint?> {
  int _index = 0;

  @override
  IslandHint? build() {
    final preferences = ref.watch(islandPreferencesProvider).value;
    if (preferences == null) return null;
    bool enabled(IslandHintKind kind) => preferences.rule(kind).enabled;
    final remind = enabled(IslandHintKind.reminder);
    if (!IslandHintKind.values.any(enabled)) return null;
    final todos = remind || enabled(IslandHintKind.todo)
        ? ref.watch(todoListProvider).value?.value
        : null;
    final events = remind || enabled(IslandHintKind.schedule)
        ? ref.watch(scheduleListProvider).value?.value
        : null;
    final items = enabled(IslandHintKind.items)
        ? ref.watch(expiryListProvider).value?.value?.records
        : null;
    final tasks = remind
        ? ref.watch(scheduledTaskListProvider).value?.tasks
        : null;
    final commands = remind ? ref.watch(scheduledTaskCommandsProvider) : null;
    final hasPlans =
        remind &&
        ((todos?.any((t) => t.completedAt == null && t.reminder != null) ??
                false) ||
            (events?.any((e) => e.reminder != null) ?? false));
    final inputs = hasPlans ? ref.watch(reminderInputsProvider).value : null;
    Timer? refresh;
    Timer? rotate;
    void stop() {
      refresh?.cancel();
      rotate?.cancel();
    }

    final listener = AppLifecycleListener(
      onHide: stop,
      onResume: () {
        if (hasPlans) ref.invalidate(reminderInputsProvider);
        if (remind) ref.invalidate(scheduledTaskListProvider);
        ref.invalidateSelf();
      },
    );
    ref.onDispose(() {
      stop();
      listener.dispose();
    });
    if ((todos?.isEmpty ?? true) &&
        (events?.isEmpty ?? true) &&
        (items?.isEmpty ?? true) &&
        (tasks?.isEmpty ?? true)) {
      return null;
    }
    final now = coreNow();
    final hints = upcomingHints(
      preferences: preferences,
      now: now,
      todos: todos ?? const [],
      events: events ?? const [],
      items: items ?? const [],
      inputs: inputs,
      tasks: tasks ?? const [],
      nextRun: commands == null
          ? null
          : (task) => commands.nextRunOf(task).nextRunAt,
    );
    final active = WidgetsBinding.instance.lifecycleState;
    if (active == AppLifecycleState.resumed || active == null) {
      final delay = 60000 - now.millisecondsSinceEpoch % 60000;
      refresh = Timer(Duration(milliseconds: delay), ref.invalidateSelf);
      if (hints.length > 1) {
        rotate = Timer.periodic(const Duration(seconds: 5), (_) {
          state = hints[++_index % hints.length];
        });
      }
    }
    return hints.isEmpty ? null : hints[_index % hints.length];
  }
}
