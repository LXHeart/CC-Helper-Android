import '../agent/date_utils.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/schedule_rules.dart'
    show scheduleDisplayTime, scheduleOccurrencesInRange;
import '../core_logic/habit/habit.dart' as habit_fn;
import '../core_logic/sleep/sleep.dart' as sleep_fn;
import '../core_logic/todo/todo.dart' show todoNormalizeDueTime;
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

// ============================================================================
// PA-1A · 今日时间轴读侧投影与冲突检测（设计第三章 §3.3 :453-:462）
// ----------------------------------------------------------------------------
// 【纪律】
//   · 纯读侧投影：不写库、不改任何记录、不自动移动 / 重排任何项；冲突只提示、
//     备选只给建议，用户一键接受才由 update 改期（设计 §4 / §5）；
//   · 区间一律**左闭右开** `[start, end)`：相接不算冲突（上一项 10:00–11:00、
//     下一项 11:00–12:00 不冲突）；缓冲默认 0 分钟、可配 15 分钟（B3：判定
//     区间两侧各扩缓冲分钟数）；
//   · 块归属：待办按**落库日期**归当日；单场日程按 `[startDate, endDate]`
//     的日期跨度归当日（跨天两个方向各自裁到当日边界），重复日程只展开
//     当日发生场；待办倒推块起点早于当日 00:00 时裁剪为 `[00:00, dueTime)`；
//     裁剪后的空区间（`dueTime = 00:00` 的 B5 场景）在左闭右开语义下与任何
//     块都不相交，自然判不冲突；
//   · 全天事件、无 `dueTime` 待办、无 `estimatedMinutes` 待办等无法定块者进
//     「未排入时间轴」，不标冲突、不参与备选计算（B7）；
//   · 备选空档只在当日 08:00–22:00 窗口内找，**不跨天推荐**。
// ============================================================================

/// 当日可用窗口起点（08:00 = 第 480 分钟；第二章 A3 拍板默认窗口）。
const int kTodayWindowStartMinute = 8 * 60;

/// 当日可用窗口终点（22:00 = 第 1320 分钟；左闭右开、不跨天）。
const int kTodayWindowEndMinute = 22 * 60;

/// 冲突缓冲默认值（0 分钟；B3 拍板：相接不算冲突）。
const int kTodayConflictBufferMinutes = 0;

/// 冲突缓冲可配置值（15 分钟；B3 拍板：两侧各扩 15 分钟再判定）。
const int kTodayConflictBufferConfiguredMinutes = 15;

/// 备选时段默认最多给 3 个（设计 §3.3「2–3 个」）。
const int kTodayAlternativeLimit = 3;

/// 排入当日时间轴的一个时间块（读侧投影，不拥有第二份业务数据）。
///
/// 区间为**左闭右开** `[startMinute, endMinute)`，分钟数相对当日 00:00。
/// `endMinute == startMinute` 的空区间合法（`dueTime = 00:00` 的倒推块被
/// 裁剪成 `[00:00, 00:00)`），在冲突判定与空档计算里都不占位。
class TodayTimeBlock {
  /// 构造一个当日时间块。
  const TodayTimeBlock({
    required this.module,
    required this.id,
    required this.title,
    required this.startMinute,
    required this.endMinute,
  });

  /// 来源模块（日程 / 待办）。
  final DataCenterModule module;

  /// 来源记录 id。
  final String id;

  /// 来源记录标题。
  final String title;

  /// 区间起点（当日第几分钟，含）。
  final int startMinute;

  /// 区间终点（当日第几分钟，不含）。
  final int endMinute;

  /// 块时长（分钟；空区间为 0）。
  int get durationMinutes =>
      endMinute > startMinute ? endMinute - startMinute : 0;

  /// 是否空区间（左闭右开语义下与任何区间都不相交）。
  bool get isEmpty => endMinute <= startMinute;
}

/// 一对冲突的当日时间块（同一对只出现一次，[a] 不晚于 [b] 开始）。
class TodayBlockConflict {
  /// 构造一对冲突。
  const TodayBlockConflict({
    required this.a,
    required this.b,
    required this.overlapMinutes,
    required this.gapMinutes,
  });

  /// 时间靠前（同起点时终点也靠前）的一项。
  final TodayTimeBlock a;

  /// 另一项。
  final TodayTimeBlock b;

  /// **原始区间**的重叠分钟数（缓冲触发的冲突为 0）。
  final int overlapMinutes;

  /// **原始区间**之间的空档分钟数（重叠时为 0；相接 = 0）。
  ///
  /// 缓冲触发的冲突（[overlapMinutes] = 0）据此区分「相接」与「间隔不足」。
  final int gapMinutes;
}

/// 「未排入时间轴」的原因（设计 §3.3：不标冲突、不参与备选计算，B7）。
enum TodayUnplacedReason {
  /// 全天日程：没有开始时刻，定不了块。
  allDaySchedule('全天日程，没有具体时刻'),

  /// 日程只有开始时刻，结束时刻与预估时长都没有。
  scheduleWithoutDuration('日程缺结束时刻与预估时长'),

  /// 待办没有截止时刻（B7：不参与冲突检测，只参与空闲合计）。
  todoWithoutDueTime('待办没有截止时刻'),

  /// 待办没有预估时长（无法定块）。
  todoWithoutEstimatedMinutes('待办没有预估时长'),

  /// 时刻 / 结束日期不合法（读侧不猜，如实列入未排入）。
  invalidTime('时刻或结束日期不合法');

  const TodayUnplacedReason(this.label);

  /// 中性原因文案（只陈述事实，不评价）。
  final String label;
}

/// 一条未排入时间轴的当日项（读侧投影）。
class TodayUnplacedItem {
  /// 构造未排入项。
  const TodayUnplacedItem({
    required this.module,
    required this.id,
    required this.title,
    required this.reason,
  });

  /// 来源模块。
  final DataCenterModule module;

  /// 来源记录 id。
  final String id;

  /// 来源记录标题。
  final String title;

  /// 未排入原因。
  final TodayUnplacedReason reason;
}

/// 一个本地日的读侧时间轴：已排入的块、未排入项与冲突对。
///
/// 纯投影：不写库、不移动任何项；备选时段按目标项另算（见
/// [todayAlternativeSlots]）。
class TodayTimeline {
  /// 构造时间轴投影。
  const TodayTimeline({
    required this.dateKey,
    required this.blocks,
    required this.unplaced,
    required this.conflicts,
    required this.bufferMinutes,
  });

  /// 投影的本地日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 已排入时间轴的块（按开始时刻升序；空区间也保留，见 [TodayTimeBlock]）。
  final List<TodayTimeBlock> blocks;

  /// 未排入时间轴的当日项（全天日程 / 无截止时刻待办 / 无预估时长待办等）。
  final List<TodayUnplacedItem> unplaced;

  /// 冲突对（[bufferMinutes] 口径；缓冲 0 时相接不算冲突）。
  final List<TodayBlockConflict> conflicts;

  /// 计算 [conflicts] 用的缓冲分钟数（0 = B3 默认，15 = 可配置档）。
  final int bufferMinutes;
}

/// 一个当日可用空档（左闭右开 `[startMinute, endMinute)`；只在窗口内）。
class TodayFreeSlot {
  /// 构造空档。
  const TodayFreeSlot({required this.startMinute, required this.endMinute});

  /// 空档起点（当日第几分钟，含）。
  final int startMinute;

  /// 空档终点（当日第几分钟，不含；不跨天）。
  final int endMinute;

  /// 空档可用时长（分钟）。
  int get durationMinutes => endMinute - startMinute;
}

/// 构造某个本地日的读侧时间轴（纯函数、无副作用、不写库）。
///
/// 只收落入当日的项：
/// · 日程按发生展开当日场：重复事件只展开当日一场，**忽略 `endDate`**
///   （既不作系列终点过滤，也不解释为当日块延伸到该日）；单场事件按
///   `[startDate, endDate]` 的日期跨度归属当日，只对确实跨入 / 跨出当日的
///   块做 00:00 / 24:00 裁剪
///   （如昨天 22:00 → 今天 02:00，今天计 `[00:00, 02:00)`）；
/// · 待办只取未完成且 `dueDate == dateKey` 者（块按**落库日期**归当日）；
///   倒推块起点早于当日 00:00 时裁剪为 `[00:00, dueTime)`。
///
/// [bufferMinutes] 只影响 [TodayTimeline.conflicts]；备选空档口径见
/// [todayFreeSlots]（同样支持缓冲）。
TodayTimeline buildTodayTimeline({
  required String dateKey,
  required List<ScheduleEvent> events,
  required List<TodoRecord> todos,
  int bufferMinutes = kTodayConflictBufferMinutes,
}) {
  final blocks = <TodayTimeBlock>[];
  final unplaced = <TodayUnplacedItem>[];
  for (final event in events) {
    if (!_eventOccursOn(event, dateKey)) continue;
    final outcome = _scheduleOutcome(event, dateKey);
    final block = outcome.block;
    if (block != null) {
      blocks.add(block);
    } else {
      unplaced.add(
        TodayUnplacedItem(
          module: DataCenterModule.schedule,
          id: event.id,
          title: event.title,
          reason: outcome.reason!,
        ),
      );
    }
  }
  for (final record in todos) {
    if (record.completedAt != null) continue;
    if (record.dueDate?.trim() != dateKey) continue;
    final outcome = _todoOutcome(record);
    final block = outcome.block;
    if (block != null) {
      blocks.add(block);
    } else {
      unplaced.add(
        TodayUnplacedItem(
          module: DataCenterModule.todo,
          id: record.id,
          title: record.title,
          reason: outcome.reason!,
        ),
      );
    }
  }
  blocks.sort(_compareTimeBlocks);
  unplaced.sort(_compareUnplaced);
  final buffer = bufferMinutes < 0 ? 0 : bufferMinutes;
  return TodayTimeline(
    dateKey: dateKey,
    blocks: List<TodayTimeBlock>.unmodifiable(blocks),
    unplaced: List<TodayUnplacedItem>.unmodifiable(unplaced),
    conflicts: List<TodayBlockConflict>.unmodifiable(
      todayBlockConflicts(blocks, bufferMinutes: buffer),
    ),
    bufferMinutes: buffer,
  );
}

/// 冲突对（左闭右开；相接不算冲突；缓冲默认 0、可配 15 —— B3）。
///
/// 判定区间 = 每块两侧各扩 [bufferMinutes] 分钟：缓冲触发的冲突报告
/// [TodayBlockConflict.overlapMinutes] = 0，`gapMinutes < 2 × 缓冲` 时判冲突。
/// 空区间（`end <= start`）不参与判定。
List<TodayBlockConflict> todayBlockConflicts(
  List<TodayTimeBlock> blocks, {
  int bufferMinutes = kTodayConflictBufferMinutes,
}) {
  final buffer = bufferMinutes < 0 ? 0 : bufferMinutes;
  final sorted = blocks.where((block) => !block.isEmpty).toList()
    ..sort(_compareTimeBlocks);
  final out = <TodayBlockConflict>[];
  for (var i = 0; i < sorted.length; i++) {
    final a = sorted[i];
    for (var j = i + 1; j < sorted.length; j++) {
      final b = sorted[j];
      final overlap = _overlapMinutes(
        a.startMinute,
        a.endMinute,
        b.startMinute,
        b.endMinute,
      );
      final gap = _gapMinutes(
        a.startMinute,
        a.endMinute,
        b.startMinute,
        b.endMinute,
      );
      // 原始区间重叠 → 必冲突；仅缓冲触发时要求空档 < 两侧缓冲之和。
      if (overlap <= 0 && gap >= buffer * 2) continue;
      out.add(
        TodayBlockConflict(
          a: a,
          b: b,
          overlapMinutes: overlap,
          gapMinutes: gap,
        ),
      );
    }
  }
  return out;
}

/// 当日可用窗口内的空档：时长 ≥ [durationMinutes]、按开始时刻升序取前
/// [limit] 个（默认 3）。
///
/// · 窗口默认 08:00–22:00（[kTodayWindowStartMinute] /
///   [kTodayWindowEndMinute]），**不跨天推荐**；
/// · [bufferMinutes] > 0 时，每个已占区间两侧各扩 **2 × 缓冲**再算空档——
///   与 [todayBlockConflicts] 的判定口径一致（两块判定区间各扩 1 份缓冲 ⇒
///   候选块要与占用块保持 ≥ 2 × 缓冲 的空档，接受备选后才不会仍判冲突）；
///   空档起点因此相应后移（验收 §6 第 6 条）；
/// · [occupied] 是**除目标项之外**的当日全部块；给冲突项找备选用
///   [todayAlternativeSlots]（自动排除目标项自身）。
List<TodayFreeSlot> todayFreeSlots(
  List<TodayTimeBlock> occupied, {
  required int durationMinutes,
  int bufferMinutes = kTodayConflictBufferMinutes,
  int windowStartMinute = kTodayWindowStartMinute,
  int windowEndMinute = kTodayWindowEndMinute,
  int limit = kTodayAlternativeLimit,
}) {
  if (durationMinutes <= 0 || limit <= 0) return const <TodayFreeSlot>[];
  final start = windowStartMinute < 0 ? 0 : windowStartMinute;
  final end = windowEndMinute > 1440 ? 1440 : windowEndMinute;
  if (end - start < durationMinutes) return const <TodayFreeSlot>[];
  final buffer = bufferMinutes < 0 ? 0 : bufferMinutes;
  // ⚠️ C2：判定口径是 `gap < 2 × buffer`（每块两侧各扩 buffer），备选空档
  //   必须让出同样的间隔，否则会把仍冲突的起点推荐给用户。
  final spacing = buffer * 2;
  final ranges = <_MinuteRange>[];
  for (final block in occupied) {
    if (block.isEmpty) continue;
    final from = _maxInt(block.startMinute - spacing, start);
    final to = _minInt(block.endMinute + spacing, end);
    if (to > from) ranges.add(_MinuteRange(from, to));
  }
  ranges.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.end.compareTo(b.end);
  });
  final merged = <_MinuteRange>[];
  for (final range in ranges) {
    if (merged.isNotEmpty && range.start <= merged.last.end) {
      if (range.end > merged.last.end) merged.last.end = range.end;
    } else {
      merged.add(range);
    }
  }
  final slots = <TodayFreeSlot>[];
  var cursor = start;
  for (final range in merged) {
    if (range.start - cursor >= durationMinutes) {
      slots.add(TodayFreeSlot(startMinute: cursor, endMinute: range.start));
      if (slots.length >= limit) return slots;
    }
    if (range.end > cursor) cursor = range.end;
  }
  if (end - cursor >= durationMinutes) {
    slots.add(TodayFreeSlot(startMinute: cursor, endMinute: end));
  }
  return slots;
}

/// 目标项的备选时段：自动排除目标项自身，其余口径同 [todayFreeSlots]。
///
/// [durationMinutes] = **该项时长**；缺省取目标块在当日的几何时长。倒推块
/// 被 00:00 裁剪过（几何时长短于 `estimatedMinutes`）时应传该项自己的预估
/// 时长，否则备选空档会按较短的部分时长放行。
/// 目标块为空区间（如 `dueTime = 00:00` 的 B5 场景）且未传
/// [durationMinutes] 时没有时长，返回空列表。
List<TodayFreeSlot> todayAlternativeSlots(
  TodayTimeBlock target,
  List<TodayTimeBlock> blocks, {
  int? durationMinutes,
  int bufferMinutes = kTodayConflictBufferMinutes,
  int windowStartMinute = kTodayWindowStartMinute,
  int windowEndMinute = kTodayWindowEndMinute,
  int limit = kTodayAlternativeLimit,
}) {
  final others = blocks
      .where((block) => block.module != target.module || block.id != target.id)
      .toList();
  return todayFreeSlots(
    others,
    durationMinutes: durationMinutes ?? target.durationMinutes,
    bufferMinutes: bufferMinutes,
    windowStartMinute: windowStartMinute,
    windowEndMinute: windowEndMinute,
    limit: limit,
  );
}

/// 单个来源项 → 时间块或未排入原因（内部判定载体）。
class _BlockOutcome {
  const _BlockOutcome.block(TodayTimeBlock this.block) : reason = null;

  const _BlockOutcome.unplaced(TodayUnplacedReason this.reason) : block = null;

  final TodayTimeBlock? block;

  final TodayUnplacedReason? reason;
}

/// 一个可变的分钟区间（空档计算里的合并用）。
class _MinuteRange {
  _MinuteRange(this.start, this.end);

  final int start;

  int end;
}

/// `HH:mm` → 当日分钟数（相对 00:00）；严格两位、越界 → null（不猜）。
int? _minuteOfDay(String? hhmm) {
  final normalized = todoNormalizeDueTime(hhmm);
  if (normalized == null) return null;
  final parts = normalized.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

/// 日程是否落在 [dateKey]：
/// · 重复事件 → 只认 [scheduleOccurrencesInRange] 展开的当日发生场，
///   **忽略 `endDate`**（本批不作系列终点过滤——T9 / T13）；
/// · 单场事件 → 按 `[startDate, endDate ?? startDate]` 的日期跨度归属
///   （昨天开始今天结束的事件，今天也要出现——C3 / T4）；
/// · 结束日非法 → 只在开始日出现，由 [_scheduleOutcome] 归入「未排入」。
bool _eventOccursOn(ScheduleEvent event, String dateKey) {
  final repeat = event.repeat;
  if (repeat != null && repeat != 'none') {
    return scheduleOccurrencesInRange(event, dateKey, dateKey).isNotEmpty;
  }
  final start = parseIsoDate(event.startDate);
  final day = parseIsoDate(dateKey);
  if (start == null || day == null) return false;
  final endText = event.endDate?.trim() ?? '';
  if (endText.isEmpty) return day.compareTo(start) == 0;
  final end = parseIsoDate(event.endDate);
  if (end == null || end.isBefore(start)) {
    return day.compareTo(start) == 0;
  }
  return day.compareTo(start) >= 0 && day.compareTo(end) <= 0;
}

/// 日程 → 当日时间块（设计 §3.2：有起止时间用实际时长；只有开始时刻时用
/// `estimatedMinutes`；跨天只计落入当日部分）。
///
/// ⚠️ C3 / T9：`endDate` 的口径按「是否重复」分开——
/// · **重复事件**：**忽略 `endDate`**（既不作系列终点过滤，也不参与当日块
///   长度）；当日块只用 `startTime` / `endTime`（或预估时长）计算，否则
///   「每周 09:00–10:00、endDate 远期」会被误判成 09:00–24:00 并制造假冲突；
/// · **单场事件**：按日期跨度裁两侧——开始日从 `startTime` 起、结束日到
///   `endTime` 止、中间整日全覆盖；昨天 22:00 → 今天 02:00 今天计
///   `[00:00, 02:00)`（反方向也不再整条跳过）。
_BlockOutcome _scheduleOutcome(ScheduleEvent event, String dateKey) {
  final startTime = event.startTime;
  if (startTime == null || startTime.trim().isEmpty) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.allDaySchedule);
  }
  final start = _minuteOfDay(startTime);
  if (start == null) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
  }
  final startDate = parseIsoDate(event.startDate);
  final day = parseIsoDate(dateKey);
  final rawEndDate = event.endDate;
  final endDateText = rawEndDate?.trim() ?? '';
  final endDate = parseIsoDate(rawEndDate);
  if (startDate == null ||
      day == null ||
      (endDateText.isNotEmpty && endDate == null) ||
      (endDate != null && endDate.isBefore(startDate))) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
  }
  final endTimeText = event.endTime?.trim() ?? '';
  final end = endTimeText.isEmpty ? null : _minuteOfDay(endTimeText);
  if (endTimeText.isNotEmpty && end == null) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
  }
  final estimated = event.estimatedMinutes;
  final repeat = event.repeat;
  final repeating = repeat != null && repeat != 'none';

  if (repeating) {
    // 重复日程只展开当日发生场（_eventOccursOn 已过滤）；endDate **不作
    // 系列终点、也不参与当日块长度**（C3① / T9）；非法 endDate 仍按读侧
    // 脏数据由上方校验列入「未排入」。跨午夜的重复场次只计当日部分。
    if (end != null) {
      // ⚠️ C8：`end == start` 与单场同日分支同口径判非法（命令层允许
      //   `end == start`，不能在这里扩成 09:00–24:00 的假块）；`end < start`
      //   仍是跨午夜场次，只计当日到 24:00 的部分。
      if (end == start) {
        return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
      }
      return _BlockOutcome.block(
        _scheduleBlock(event, start, end > start ? end : 1440),
      );
    }
    if (estimated == null || estimated <= 0) {
      return const _BlockOutcome.unplaced(
        TodayUnplacedReason.scheduleWithoutDuration,
      );
    }
    final rawEnd = start + estimated;
    return _BlockOutcome.block(
      _scheduleBlock(event, start, rawEnd > 1440 ? 1440 : rawEnd),
    );
  }

  // 单场：日期跨度 [startDate, endDate ?? startDate]，只裁跨入 / 跨出当日部分。
  final spanEnd = endDate ?? startDate;
  if (day.isBefore(startDate) || day.isAfter(spanEnd)) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
  }
  final isFirstDay = day.compareTo(startDate) == 0;
  final isLastDay = day.compareTo(spanEnd) == 0;
  if (isFirstDay && isLastDay) {
    if (end != null) {
      if (end <= start) {
        return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
      }
      return _BlockOutcome.block(_scheduleBlock(event, start, end));
    }
    if (estimated == null || estimated <= 0) {
      return const _BlockOutcome.unplaced(
        TodayUnplacedReason.scheduleWithoutDuration,
      );
    }
    final rawEnd = start + estimated;
    return _BlockOutcome.block(
      _scheduleBlock(event, start, rawEnd > 1440 ? 1440 : rawEnd),
    );
  }
  final blockStart = isFirstDay ? start : 0;
  final int blockEnd;
  if (!isLastDay) {
    blockEnd = 1440;
  } else if (end != null) {
    blockEnd = end;
  } else if (estimated != null && estimated > 0) {
    final dayOffset = day.difference(startDate).inDays;
    final rawEnd = start + estimated - 1440 * dayOffset;
    blockEnd = rawEnd <= 0 ? 0 : (rawEnd > 1440 ? 1440 : rawEnd);
  } else {
    return const _BlockOutcome.unplaced(
      TodayUnplacedReason.scheduleWithoutDuration,
    );
  }
  return _BlockOutcome.block(_scheduleBlock(event, blockStart, blockEnd));
}

/// 待办 → 当日时间块（设计 §3.2：`[dueTime − estimatedMinutes, dueTime)`；
/// 起点早于 00:00 裁剪为 `[00:00, dueTime)`，`dueTime = 00:00` 时为空区间）。
_BlockOutcome _todoOutcome(TodoRecord record) {
  final dueTime = record.dueTime;
  if (dueTime == null || dueTime.trim().isEmpty) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.todoWithoutDueTime);
  }
  final due = _minuteOfDay(dueTime);
  if (due == null) {
    return const _BlockOutcome.unplaced(TodayUnplacedReason.invalidTime);
  }
  final estimated = record.estimatedMinutes;
  if (estimated == null || estimated <= 0) {
    return const _BlockOutcome.unplaced(
      TodayUnplacedReason.todoWithoutEstimatedMinutes,
    );
  }
  final rawStart = due - estimated;
  return _BlockOutcome.block(
    TodayTimeBlock(
      module: DataCenterModule.todo,
      id: record.id,
      title: record.title,
      startMinute: rawStart < 0 ? 0 : rawStart,
      endMinute: due,
    ),
  );
}

TodayTimeBlock _scheduleBlock(ScheduleEvent event, int start, int end) =>
    TodayTimeBlock(
      module: DataCenterModule.schedule,
      id: event.id,
      title: event.title,
      startMinute: start,
      endMinute: end,
    );

/// 两个左闭右开区间的重叠分钟数（不相交 → 0）。
int _overlapMinutes(int aStart, int aEnd, int bStart, int bEnd) {
  final start = _maxInt(aStart, bStart);
  final end = _minInt(aEnd, bEnd);
  return end > start ? end - start : 0;
}

/// 两个左闭右开区间的空档分钟数（重叠 → 0；相接 → 0）。
int _gapMinutes(int aStart, int aEnd, int bStart, int bEnd) {
  if (aEnd <= bStart) return bStart - aEnd;
  if (bEnd <= aStart) return aStart - bEnd;
  return 0;
}

int _compareTimeBlocks(TodayTimeBlock a, TodayTimeBlock b) {
  final byStart = a.startMinute.compareTo(b.startMinute);
  if (byStart != 0) return byStart;
  final byEnd = a.endMinute.compareTo(b.endMinute);
  if (byEnd != 0) return byEnd;
  final byModule = a.module.index.compareTo(b.module.index);
  return byModule != 0 ? byModule : a.id.compareTo(b.id);
}

int _compareUnplaced(TodayUnplacedItem a, TodayUnplacedItem b) {
  final byModule = a.module.index.compareTo(b.module.index);
  return byModule != 0 ? byModule : a.id.compareTo(b.id);
}

int _maxInt(int a, int b) => a > b ? a : b;

int _minInt(int a, int b) => a < b ? a : b;
