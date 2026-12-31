import 'dart:convert';
import 'dart:math';

import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../agent/schedule_rules.dart';
import '../memory/memory_policy.dart';
import '../memory/personal_memory.dart';
import '../storage/envelope.dart';
import '../storage/outreach_state.dart';
import '../storage/storage_service.dart';

/// 本机自然日。
String dayOf(DateTime d) => d.toIso8601String().substring(0, 10);

/// 日历日偏移，避免夏令时改变日期。
DateTime plusDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// 分钟转本地时间。
String clockText(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// 仅用于本地比较，从不向模型传送。
String stamp(Object? value) {
  // 旧摘要函数在负号左侧补零，先去掉这部分再转成无符号数。
  final digest = fnv1a64Hex(jsonEncode(value))
      .replaceFirst(RegExp('^0+-'), '-');
  return BigInt.parse(
    digest,
    radix: 16,
  ).toUnsigned(64).toRadixString(16).padLeft(16, '0');
}

/// 可确认的单场变更。
typedef Move = ({
  ScheduleEvent event,
  int start,
  int end,
  int latestStart,
  String version,
});

/// 冲突身份不受标题、排序和扫描时间影响。
typedef Conflict = ({
  String id,
  ScheduleEvent first,
  ScheduleEvent second,
  List<ScheduleEvent> members,
  int minute,
  List<int> reminderMinutes,
  String day,
  int overlap,
  ScheduleEvent? plan,
  bool notificationEnabled,
});

typedef _Occurrence = ({
  ScheduleEvent event,
  int start,
  int end,
  bool enabled,
  bool coordinated,
  bool movable,
});

/// 固定会议需有本人参会和协调的明确依据。
bool needsCoordination(ScheduleEvent e) =>
    e.note.contains('本人必须参加') &&
    e.note.contains('需要协调') &&
    !e.note.contains('不需要协调');

/// 将实际占用按当地日切分，未知时长不用于证明冲突。
List<ScheduleDayBlock> blocks(ScheduleEvent e, String day) =>
    scheduleDayBlocksOf(
      startDate: e.startDate,
      startTime: e.startTime,
      endDate: e.endDate,
      endTime: e.endTime,
      repeat: e.repeat,
      estimatedMinutes: e.estimatedMinutes,
      dateKey: day,
    );

/// 仅从当前可核对的记录产生建议。每次查看和执行都重建快照。
class PlanView {
  PlanView._(
    this.now,
    this.box,
    this.events,
    this.tasks,
    this.memories, {
    this.memoryUnavailable = false,
  });

  /// 调整方案无法复核时间偏好时暂停该类建议，其他事务仍然独立核对。
  final bool memoryUnavailable;

  /// 查询时刻。
  final DateTime now;

  /// 本机用途许可。
  final Map<String, dynamic> box;

  /// 当次可查的日程。
  final List<ScheduleEvent> events;

  /// 未完成的待办。
  final Map<String, Map<String, dynamic>> tasks;

  /// 明确允许本机日程建议使用的经历或偏好。
  final List<PersonalMemory> memories;

  /// 不在没有许可时查阅对应域。写入时复用事务中的日程列表。
  static Future<PlanView> read(
    StorageService db,
    DateTime now, {
    List<ScheduleEvent>? current,
    bool withMemory = false,
    bool forNotices = false,
  }) async {
    final box = await OutreachState(
      db.rawStore,
      now: () => now,
    ).read(withClues: false);
    final calendar = box['calendar'] == true;
    final todo = box['todos'] == true;
    final schedule = calendar && current == null
        ? await db.scheduleStore.loadState()
        : null;
    final tasks = todo ? await db.todoStore.loadState() : null;
    if (schedule != null && ScheduleStore.isReadError(schedule.state) ||
        tasks != null && TodoStore.isReadError(tasks.state)) {
      throw StateError('无法核对来源');
    }
    final view = PlanView._(
      now,
      box,
      calendar ? current ?? schedule!.events : [],
      {
        if (tasks != null)
          for (final t in tasks.tasks)
            if (t['done'] != true) t['id'] as String: t,
      },
      const [],
    );
    // 登记期限和固定会议不需要读取个人记忆。仅可移动的规划可能受时间偏好影响。
    final checkPreference =
        forNotices && view.allowed && view.conflicts.any((c) => c.plan != null);
    if (!calendar || !(withMemory || checkPreference)) return view;
    final memory = await db.personalMemoryStore.loadState();
    if (!memory.readable && !forNotices) throw StateError('无法核对来源');
    return PlanView._(now, box, view.events, view.tasks, [
      if (memory.readable)
        for (final m in memory.items)
          if (m.allows(
            MemoryUse.scheduleSuggestion,
            now.millisecondsSinceEpoch,
          ))
            m,
    ], memoryUnavailable: !memory.readable);
  }

  /// 当前用户允许建议。
  bool get allowed => OutreachState.suggestions(box, now);

  /// Checks whether the app owns this single occurrence and can move it.
  bool movable(ScheduleEvent e, {bool study = false}) {
    final start = scheduleMinuteOfDay(e.startTime);
    final end = scheduleMinuteOfDay(e.endTime);
    final t = tasks[e.linkedTodoId];
    return (e.source == 'plan' && t != null && t['title'] == e.title ||
            study &&
                e.source == 'confirmedStudy' &&
                e.linkedTodoId == null &&
                e.title == '英语学习') &&
        start != null &&
        end != null &&
        e.startDate == e.endDate &&
        (e.repeat == null || e.repeat == 'none') &&
        end > start;
  }

  /// 只取真实相交的场次，忽略全天、推算时长、相邻和已经开始的场次。
  /// 每份授权快照独立生成冲突，应用内打开或确认时按身份重新核对。
  late final List<Conflict> conflicts = List.unmodifiable([
    ..._conflictsOn(0),
    ..._conflictsOn(1),
  ]);

  late final Map<String, Conflict> _conflictById = {
    for (final conflict in conflicts) conflict.id: conflict,
  };

  /// 查询同一份授权快照中的冲突。
  Conflict? conflict(String? id) => _conflictById[id];

  List<Conflict> _conflictsOn(int offset) {
    final day = dayOf(plusDays(now, offset));
    final seen = <String>{};
    final cancelled = RegExp(r'取消|无需参加|不用参加|不参加');
    final rows = <_Occurrence>[];
    for (final e in events) {
      if (!seen.add(e.id) ||
          e.startTime == null ||
          e.endTime == null ||
          cancelled.hasMatch(e.note)) {
        continue;
      }
      final plan = movable(e);
      final meeting = needsCoordination(e);
      if (offset == 1 && (!meeting || plan)) continue;
      final enabled = e.reminder != null && e.reminder!['mode'] != 'off';
      for (final b in blocks(e, day)) {
        if ((offset == 0 && b.start <= now.hour * 60 + now.minute) ||
            b.start != scheduleMinuteOfDay(e.startTime)) {
          continue;
        }
        rows.add((
          event: e,
          start: b.start,
          end: b.end,
          enabled: enabled,
          coordinated: meeting,
          movable: plan,
        ));
      }
    }
    rows.sort((a, b) {
      final time = a.start.compareTo(b.start);
      return time == 0 ? a.event.id.compareTo(b.event.id) : time;
    });

    final result = <String, Conflict>{};
    void add(
      List<_Occurrence> related,
      int start,
      int end, {
      _Occurrence? plan,
      required bool enabled,
      List<int> reminderMinutes = const [],
    }) {
      final events = related.map((row) => row.event).toList(growable: false);
      final identity = [
        day,
        events.map((e) => e.id).toList()..sort(),
        start,
        end,
      ];
      if (plan != null && related.where((row) => row.movable).length > 1) {
        identity.add(plan.event.id);
      }
      final id = stamp(identity);
      result[id] = (
        id: id,
        first: events.first,
        second: events[1],
        members: events,
        minute: related.first.start + 1440 * offset,
        reminderMinutes: reminderMinutes,
        day: day,
        overlap: end - start,
        plan: plan?.event,
        notificationEnabled: enabled,
      );
    }

    final fixed = rows.where((row) => !row.movable).toList();
    void addFixed(List<_Occurrence> source) {
      final byEnd = [...source]..sort((a, b) => a.end.compareTo(b.end));
      final active = <_Occurrence>{};
      var i = 0;
      var j = 0;
      var changed = false;
      while (j < byEnd.length) {
        final end = byEnd[j].end;
        while (i < source.length && source[i].start < end) {
          active.add(source[i++]);
          changed = true;
        }
        // 每组内的场次都有共同重叠区间。场次只退出时，剩余冲突已在上一组展示。
        if (changed && active.length > 1) {
          add(
            active.toList(growable: false),
            active.last.start,
            end,
            enabled: active.every((row) => row.enabled && row.coordinated),
          );
        }
        changed = false;
        while (j < byEnd.length && byEnd[j].end == end) {
          active.remove(byEnd[j++]);
        }
      }
    }

    addFixed(fixed);
    // 普通安排与重要会议混排时，保留重要会议间的提醒资格。
    final coordinated = fixed.where((e) => e.enabled && e.coordinated).toList();
    if (coordinated.length > 1 && coordinated.length < fixed.length) {
      addFixed(coordinated);
    }

    for (final plan in rows.where((row) => row.movable)) {
      final overlaps = <_Occurrence>[];
      for (final candidate in rows) {
        if (candidate.start >= plan.end) break;
        if (candidate != plan && candidate.end > plan.start) {
          overlaps.add(candidate);
        }
      }
      void addPlan(List<_Occurrence> others, {required bool enabled}) {
        if (others.isEmpty) return;
        final firstOverlap = others.first;
        final related = [...others, plan]
          ..sort((a, b) => a.start.compareTo(b.start));
        add(
          related,
          max(plan.start, firstOverlap.start),
          min(plan.end, firstOverlap.end),
          plan: plan,
          enabled: enabled,
          reminderMinutes: enabled
              ? {for (final other in others) min(plan.start, other.start)}
                    .toList()
              : const [],
        );
      }

      final enabled = plan.enabled && overlaps.every((row) => row.enabled);
      addPlan(overlaps, enabled: enabled);
      if (plan.enabled && !enabled) {
        addPlan(overlaps.where((row) => row.enabled).toList(), enabled: true);
      }
    }
    return result.values.toList()..sort((a, b) {
      final time = a.minute.compareTo(b.minute);
      if (time != 0) return time;
      if ((a.plan == null) != (b.plan == null)) return a.plan == null ? 1 : -1;
      return a.id.compareTo(b.id);
    });
  }

  /// 找足整段，先穷举再排序。未知时长的安排按保守范围占用。
  List<int> slots(
    String day,
    int duration, {
    String? except,
    int until = 1260,
    int from = 480,
    int? prefer,
  }) {
    if (box['calendar'] != true ||
        duration <= 0 ||
        day.compareTo(dayOf(now)) < 0) {
      return [];
    }
    final busy = <ScheduleDayBlock>[];
    for (final e in events) {
      if (e.id == except) continue;
      if (e.endTime == null &&
          e.startTime != null &&
          e.estimatedMinutes == null &&
          (e.startDate == day ||
              (e.repeat != null &&
                  e.repeat != 'none' &&
                  scheduleNextOccurrence(e, day) == day))) {
        busy.add(ScheduleDayBlock(scheduleMinuteOfDay(e.startTime) ?? 0, 1440));
      }
      busy.addAll(blocks(e, day));
    }
    final floor = day == dayOf(now)
        ? max(from, now.hour * 60 + now.minute + 1)
        : from;
    final valid = <int>[];
    for (var m = ((floor + 4) ~/ 5) * 5; m + duration <= until; m += 5) {
      if (!busy.any((b) => m < b.end && m + duration > b.start)) valid.add(m);
    }
    if (prefer != null) {
      valid.sort((a, b) {
        final c = (a - prefer).abs().compareTo((b - prefer).abs());
        return c == 0 ? a.compareTo(b) : c;
      });
    }
    return valid;
  }

  /// 空档预览与确认使用同一时间范围，保留用户主动安排的入口。
  List<int> studySlots(String day, int from) =>
      slots(day, 30, from: from, until: from + 180, prefer: from);

  /// 用户口述原因经单独确认后保存。不能从时间相交推断因果。
  PersonalMemory? get experience => memories
      .where(
        (m) =>
            OutreachState.experiences(box).containsKey(m.id) &&
            m.sourceRef == 'self:english-overtime' &&
            m.content == '加班曾影响晚间英语学习' &&
            m.source == 'conversation' &&
            m.privacy == MemoryPrivacy.ordinary,
      )
      .firstOrNull;

  /// 下周本人可调整的单场英语学习。
  List<ScheduleEvent> get english {
    if (!allowed || experience == null || box['stopEnglish'] == true) return [];
    final start = dayOf(plusDays(now, 8 - now.weekday));
    final end = dayOf(plusDays(now, 15 - now.weekday));
    return events
        .where(
          (e) =>
              movable(e, study: true) &&
              e.startDate.compareTo(start) >= 0 &&
              e.startDate.compareTo(end) < 0 &&
              e.startTime!.compareTo('18:00') >= 0 &&
              RegExp(r'^(学英语|英语学习|学习英语|练英语)$').hasMatch(e.title),
        )
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  /// 根据本人授权的原计划记录核对次数，按场次去重。
  List<({String date, String original, String current})> get evidence {
    final result = <String, ({String date, String original, String current})>{};
    if (box['history'] != true) return [];
    for (final e in events) {
      final origin = e.originalStart;
      if (!movable(e, study: true) ||
          origin == null ||
          origin.length != 16 ||
          DateTime.tryParse(origin) == null ||
          !RegExp(r'^(学英语|英语学习|学习英语|练英语)$').hasMatch(e.title)) {
        continue;
      }
      final date = origin.substring(0, 10), time = origin.substring(11);
      if (date.compareTo(dayOf(plusDays(now, -28))) < 0 ||
          date.compareTo(dayOf(now)) >= 0 ||
          time.compareTo('18:00') < 0 ||
          e.startTime == null) {
        continue;
      }
      result[origin] = (
        date: date,
        original: time,
        current: e.startDate == date
            ? e.startTime!
            : '${e.startDate} ${e.startTime}',
      );
    }
    return result.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  /// 展示过的历史依据变化后，原时段需要用户重新确认。
  String get evidenceVersion => stamp([
    box['history'],
    box['stopEnglish'],
    box['englishCorrection'],
    now.timeZoneOffset.inMinutes,
    for (final e in evidence) [e.date, e.original, e.current],
  ]);

  /// 复核整个候选集合，包含后来新增以及刚刚变得可用的场次。
  List<Move> get englishMoves => [for (final e in english) ?propose(e)];

  /// 预览和确认共用同一套资格、偏好和空档规则。
  Move? propose(ScheduleEvent e, {String? conflictId}) {
    if (memoryUnavailable ||
        !allowed ||
        !movable(e, study: conflictId == null)) {
      return null;
    }
    final related = conflict(conflictId);
    if (conflictId == null
        ? !english.any((v) => v.id == e.id)
        : related?.plan?.id != e.id) {
      return null;
    }
    final task = tasks[e.linkedTodoId];
    final due = task?['dueISO'] as String? ?? '';
    if (due.isNotEmpty && due.compareTo(e.startDate) < 0) return null;
    final limit = due == e.startDate
        ? scheduleMinuteOfDay(task?['dueTime'] as String?)
        : null;
    final duration =
        scheduleMinuteOfDay(e.endTime)! - scheduleMinuteOfDay(e.startTime)!;
    final preference = memories
        .where(
          (m) =>
              m.title == '${e.title}时间' &&
              const ['上午', '下午'].contains(m.content),
        )
        .firstOrNull;
    final preferred = conflictId == null
        ? 480
        : preference?.content == '下午'
        ? 780
        : preference?.content == '上午'
        ? 540
        : scheduleMinuteOfDay(e.endTime)!;
    final available = slots(
      e.startDate,
      duration,
      except: e.id,
      until: min(limit ?? 1440, conflictId == null ? 720 : 1080),
      prefer: preferred,
    );
    if (available.isEmpty) return null;
    final start = available.first;
    return (
      event: e,
      start: start,
      end: start + duration,
      // 空档按偏好排序，首选时间未必是最后一次调整机会。
      latestStart: available.reduce(max),
      version: stamp([
        e.toMap(),
        task,
        related?.members.map((member) => member.toMap()).toList(),
        preference?.toJson(),
        if (conflictId == null) ...[experience?.toJson(), evidenceVersion],
        box['epoch'],
        now.timeZoneOffset.inMinutes,
      ]),
    );
  }
}
