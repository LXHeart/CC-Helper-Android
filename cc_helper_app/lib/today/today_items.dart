import '../agent/date_utils.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/schedule_rules.dart'
    show scheduleDisplayTime, scheduleOccurrencesInRange;
import '../core_logic/habit/habit.dart' as habit_fn;
import '../core_logic/sleep/sleep.dart' as sleep_fn;
import '../data_center/data_center_models.dart';
import '../storage/envelope.dart';

/// A projection of an existing record. Today never owns a second copy.
class TodayItem {
  /// Creates a source-linked action row.
  const TodayItem({
    required this.module,
    required this.id,
    required this.title,
    required this.reason,
    this.date,
    this.time,
    this.checked = false,
  });

  /// Authoritative source module.
  final DataCenterModule module;

  /// Authoritative record identity.
  final String id;

  /// Record title.
  final String title;

  /// Why the record appears today, including its source date.
  final String reason;

  /// Actual deadline/expiry day; null only for an undated task.
  final String? date;

  /// Optional task deadline time, used for ordering within a day.
  final String? time;

  /// Whether a habit has been checked in on the projected local day.
  final bool checked;
}

/// Unfinished tasks due today or earlier, using the existing local date rule.
List<TodayItem> todayTodos(List<TodoRecord> records, String dateKey) {
  final pending =
      records.where((record) {
        final due = record.dueDate;
        return record.completedAt == null &&
            due != null &&
            parseIsoDate(due) != null &&
            due.compareTo(dateKey) <= 0;
      }).toList()..sort((a, b) {
        final byDate = a.dueDate!.compareTo(b.dueDate!);
        if (byDate != 0) return byDate;
        final byTime = (a.dueTime ?? '24:00').compareTo(b.dueTime ?? '24:00');
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
  return <TodayItem>[
    for (final record in pending)
      TodayItem(
        module: DataCenterModule.todo,
        id: record.id,
        title: record.title,
        date: record.dueDate,
        time: record.dueTime,
        reason:
            '待办 · ${record.dueDate == dateKey ? '今天到期' : '已逾期'}'
            ' · ${record.dueDate}${record.dueTime == null ? '' : ' ${record.dueTime}'}',
      ),
  ];
}

/// Expired/expiring items, using the same threshold and earliest date as tools.
List<TodayItem> todayExpiry(
  List<ExpiryRecord> records,
  String dateKey,
  int threshold,
) {
  final today = parseIsoDate(dateKey)!;
  final attention =
      records.where((record) {
        if (record.handledAt != null) return false;
        final status = statusOf(record, today, threshold);
        return status == ExpiryStatus.expired ||
            status == ExpiryStatus.expiring;
      }).toList()..sort((a, b) {
        final byDate = effectiveExpiryDate(a)!
            .compareTo(effectiveExpiryDate(b)!);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
  return <TodayItem>[
    for (final record in attention)
      TodayItem(
        module: DataCenterModule.expiry,
        id: record.id,
        title: record.name,
        date: effectiveExpiryDate(record),
        reason:
            '物品 · ${remainingDaysLabel(remainingDaysOf(record, today))}'
            ' · 到期 ${effectiveExpiryDate(record)}'
            '（${switch (expirySource(record)) {
              'shelf' => '生产日期推算',
              'open' => '开封日期推算',
              _ => '填写的到期日',
            }}）',
      ),
  ];
}

/// All habits created by this local day, for interactive schedule rows.
///
/// Unchecked habits are listed first; checked habits remain available to undo.
List<TodayItem> scheduleTodayHabits(
  List<Habit> habits,
  List<CheckIn> checkins,
  String dateKey,
) {
  final checked = checkins
      .where((item) => item.dateKey == dateKey)
      .map((item) => item.habitId)
      .toSet();
  final eligible =
      habits
          .where((habit) => habit.createdAtLocalDay.compareTo(dateKey) <= 0)
          .toList()
        ..sort((a, b) {
          final statusOrder = (checked.contains(a.id) ? 1 : 0).compareTo(
            checked.contains(b.id) ? 1 : 0,
          );
          if (statusOrder != 0) return statusOrder;
          final byName = a.name.compareTo(b.name);
          return byName != 0 ? byName : a.id.compareTo(b.id);
        });
  final maps = <Map<String, dynamic>>[
    for (final item in checkins)
      <String, dynamic>{
        'habitId': item.habitId,
        'dateKey': item.dateKey,
        'updatedAt': item.updatedAt,
      },
  ];
  CheckIn? todayCheckIn(String habitId) {
    for (final c in checkins) {
      if (c.habitId == habitId && c.dateKey == dateKey) return c;
    }
    return null;
  }

  String amountLabel(Habit habit) {
    final checkin = todayCheckIn(habit.id);
    if (checkin == null) return '';
    if (habit.kind == 'water' && checkin.amount != null) {
      final cups = (checkin.amount! / 250).toStringAsFixed(1);
      return ' · ${checkin.amount} 毫升（$cups 杯）';
    }
    if (habit.kind == 'exercise' &&
        (checkin.amount != null || checkin.count != null)) {
      return ' · ${checkin.count ?? 0} 次 · ${checkin.amount ?? 0} 分钟';
    }
    return '';
  }

  return <TodayItem>[
    for (final habit in eligible)
      TodayItem(
        module: DataCenterModule.habits,
        id: habit.id,
        title: habit.name,
        date: dateKey,
        checked: checked.contains(habit.id),
        reason: checked.contains(habit.id)
            ? '习惯 · 今天已打卡${amountLabel(habit)} · 连续 ${habit_fn.habitStreak(habit.toMap(), maps, dateKey)} 天'
            : '习惯 · 今天未打卡 · $dateKey',
      ),
  ];
}

/// Existing daily habits that have not been checked in on this local date.
List<TodayItem> todayHabits(
  List<Habit> habits,
  List<CheckIn> checkins,
  String dateKey,
) {
  final checked = checkins
      .where((item) => item.dateKey == dateKey)
      .map((item) => item.habitId)
      .toSet();
  return <TodayItem>[
    for (final habit in habits)
      if (!checked.contains(habit.id) &&
          habit.createdAtLocalDay.compareTo(dateKey) <= 0)
        TodayItem(
          module: DataCenterModule.habits,
          id: habit.id,
          title: habit.name,
          date: dateKey,
          reason: '习惯 · 今天尚未打卡 · $dateKey',
        ),
  ];
}

/// 日程在某范围内的发生投影（P1-1；重复事件按场次展开，只读投影不落库）。
///
/// · today → 仅当天发生场；next7Days → 明天起 7 天内发生场（不含今天）；
///   undated → 日程没有「未定日期」形态，恒为空；
/// · 同一场重复事件在区间内可出多行（行键由调用方按发生日区分，见
///   `today_page.dart` 的 `_row`）。
List<TodayItem> scheduleEvents(
  List<ScheduleEvent> events,
  String today,
  ScheduleRange range,
) {
  if (range == ScheduleRange.undated) return const <TodayItem>[];
  final lastDay = range == ScheduleRange.today
      ? today
      : formatIsoDate(addDays(parseIsoDate(today)!, 7));
  // next7Days 不含今天：发生区间从明天起算。
  final fromDate = range == ScheduleRange.today
      ? today
      : formatIsoDate(addDays(parseIsoDate(today)!, 1));
  final items = <TodayItem>[];
  for (final event in events) {
    for (final occurrence in scheduleOccurrencesInRange(
      event,
      fromDate,
      lastDay,
    )) {
      final allDay = event.startTime == null || event.startTime!.isEmpty;
      final location = event.location;
      items.add(
        TodayItem(
          module: DataCenterModule.schedule,
          id: event.id,
          title: event.title,
          date: occurrence,
          time: event.startTime,
          reason:
              '日程 · $occurrence${allDay ? ' · 全天' : ' ${scheduleDisplayTime(event)}'}'
              '${location != null && location.isNotEmpty ? ' · $location' : ''}',
        ),
      );
    }
  }
  return items..sort(_compareScheduleItems);
}

/// 昨晚睡眠（P1-4）：起床日期 = 今天的那条（一天多条取最新一条）。
///
/// 有记录 → 一行事实（时长 + 起止时刻）；无记录 → 空列表（今天页用空态文案
/// 「昨晚还没有睡眠记录」，**不造一条假记录行**——空 id 的行点进去是死路）。
List<TodayItem> todaySleep(List<SleepEntry> entries, String dateKey) {
  final todays = entries
      .where((entry) => entry.dateKey == dateKey)
      .toList()
    ..sort((a, b) {
      final byCreated = b.createdAt.compareTo(a.createdAt);
      return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
    });
  if (todays.isEmpty) return const <TodayItem>[];
  final latest = todays.first;
  return <TodayItem>[
    TodayItem(
      module: DataCenterModule.sleep,
      id: latest.id,
      title: '昨晚睡眠',
      date: dateKey,
      reason:
          '睡眠 · ${sleep_fn.sleepFormatDuration(latest.minutes)}'
          '（${latest.bedtime}–${latest.wakeTime}） · $dateKey',
    ),
  ];
}

/// Views of the same source records, with explicit calendar-day boundaries.
enum ScheduleRange {
  /// Existing today attention rules (including overdue/near-expiry).
  today('今天'),

  /// Tomorrow through the seventh following calendar day, inclusive.
  next7Days('未来7天'),

  /// Pending tasks with no deadline; never habits or expiry items.
  undated('未定日期');

  const ScheduleRange(this.label);

  /// Visible range label.
  final String label;
}

/// Pending tasks in a range. Repeating tasks use only existing occurrences.
List<TodayItem> scheduleTodos(
  List<TodoRecord> records,
  String today,
  ScheduleRange range,
) {
  if (range == ScheduleRange.today) return todayTodos(records, today);
  final lastDay = formatIsoDate(addDays(parseIsoDate(today)!, 7));
  final items = <TodayItem>[];
  for (final record in records) {
    if (record.completedAt != null) continue;
    final rawDate = record.dueDate;
    final parsedDate = parseIsoDate(rawDate);
    final date = parsedDate == null ? null : formatIsoDate(parsedDate);
    final undated = rawDate == null || rawDate.trim().isEmpty;
    final included = range == ScheduleRange.undated
        ? undated
        : date != null &&
              date.compareTo(today) > 0 &&
              date.compareTo(lastDay) <= 0;
    if (!included) continue;
    items.add(
      TodayItem(
        module: DataCenterModule.todo,
        id: record.id,
        title: record.title,
        date: date,
        time: record.dueTime,
        reason: undated
            ? '待办 · 未定日期'
            : '待办 · $date${record.dueTime == null ? ' · 当天截止' : ' ${record.dueTime}'}',
      ),
    );
  }
  return items..sort(_compareScheduleItems);
}

/// Future expiry uses the actual effective date, independent of the alert threshold.
List<TodayItem> scheduleExpiry(
  List<ExpiryRecord> records,
  String today,
  int threshold,
  ScheduleRange range,
) {
  if (range == ScheduleRange.today) {
    return todayExpiry(records, today, threshold);
  }
  if (range == ScheduleRange.undated) return const <TodayItem>[];
  final lastDay = formatIsoDate(addDays(parseIsoDate(today)!, 7));
  final items = <TodayItem>[];
  for (final record in records) {
    if (record.handledAt != null) continue;
    final rawDate = effectiveExpiryDate(record);
    final parsedDate = parseIsoDate(rawDate);
    if (parsedDate == null) continue;
    final date = formatIsoDate(parsedDate);
    if (date.compareTo(today) <= 0 || date.compareTo(lastDay) > 0) continue;
    items.add(
      TodayItem(
        module: DataCenterModule.expiry,
        id: record.id,
        title: record.name,
        date: date,
        reason:
            '物品 · 到期 $date（${switch (expirySource(record)) {
              'shelf' => '生产日期推算',
              'open' => '开封日期推算',
              _ => '填写的到期日',
            }}）',
      ),
    );
  }
  return items..sort(_compareScheduleItems);
}

/// A date section containing source-linked rows; no second business copy.
class ScheduleDateGroup {
  /// Creates a presentation-only group.
  const ScheduleDateGroup(this.date, this.items);

  /// Actual source day, or null for undated tasks.
  final String? date;

  /// Ordered rows in this day.
  final List<TodayItem> items;
}

/// Group task/expiry projections by actual date; habits stay in today's own section.
List<ScheduleDateGroup> groupScheduleByDate(Iterable<TodayItem> items) {
  final ordered =
      items.where((item) => item.module != DataCenterModule.habits).toList()
        ..sort(_compareScheduleItems);
  final groups = <String?, List<TodayItem>>{};
  for (final item in ordered) {
    groups.putIfAbsent(item.date, () => <TodayItem>[]).add(item);
  }
  return <ScheduleDateGroup>[
    for (final entry in groups.entries)
      ScheduleDateGroup(entry.key, List<TodayItem>.unmodifiable(entry.value)),
  ];
}

int _compareScheduleItems(TodayItem a, TodayItem b) {
  final byDate = (a.date ?? '9999-99-99').compareTo(b.date ?? '9999-99-99');
  if (byDate != 0) return byDate;
  final byTime = (a.time ?? '24:00').compareTo(b.time ?? '24:00');
  if (byTime != 0) return byTime;
  final byModule = a.module.index.compareTo(b.module.index);
  return byModule != 0 ? byModule : a.id.compareTo(b.id);
}
