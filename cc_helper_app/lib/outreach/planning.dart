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
typedef Move = ({ScheduleEvent event, int start, int end, String version});

/// 冲突身份不受标题、排序和扫描时间影响。
typedef Conflict = ({
  String id,
  ScheduleEvent first,
  ScheduleEvent second,
  int minute,
  String day,
  int overlap,
  ScheduleEvent? plan,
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
  PlanView._(this.now, this.box, this.events, this.tasks, this.memories);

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
    final memory = calendar && withMemory
        ? await db.personalMemoryStore.loadState()
        : null;
    if (schedule != null && ScheduleStore.isReadError(schedule.state) ||
        tasks != null && TodoStore.isReadError(tasks.state) ||
        memory != null && !memory.readable) {
      throw StateError('无法核对来源');
    }
    return PlanView._(
      now,
      box,
      calendar ? current ?? schedule!.events : [],
      {
        if (tasks != null)
          for (final t in tasks.tasks)
            if (t['done'] != true) t['id'] as String: t,
      },
      [
        if (memory != null)
          for (final m in memory.items)
            if (m.allows(
              MemoryUse.scheduleSuggestion,
              now.millisecondsSinceEpoch,
            ))
              m,
      ],
    );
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

  /// 只取真实相交的两场，忽略全天、推算时长、相邻和已经开始的场次。
  List<Conflict> get conflicts {
    return [..._conflictsOn(0), ..._conflictsOn(1)];
  }

  List<Conflict> _conflictsOn(int offset) {
    final day = dayOf(plusDays(now, offset));
    final rows = [
      for (final e in events)
        if (e.startTime != null &&
            e.endTime != null &&
            !RegExp(r'取消|无需参加|不用参加|不参加').hasMatch(e.note))
          for (final b in blocks(e, day))
            if ((offset == 1 || b.start > now.hour * 60 + now.minute) &&
                b.start == scheduleMinuteOfDay(e.startTime))
              (e, b),
    ]..sort((a, b) => a.$2.start.compareTo(b.$2.start));
    final result = <Conflict>[];
    for (var i = 0; i < rows.length; i++) {
      final (a, from) = rows[i];
      for (final (b, to) in rows.skip(i + 1)) {
        if (to.start >= from.end) break;
        if (a.id == b.id ||
            a.title == b.title &&
                from.start == to.start &&
                from.end == to.end) {
          continue;
        }
        if (offset != 0 &&
            (![a, b].every(needsCoordination) || movable(a) || movable(b))) {
          continue;
        }
        final id = stamp([
          day,
          ([a.id, b.id]..sort()),
          to.start,
          min(from.end, to.end),
        ]);
        result.add((
          id: id,
          first: a,
          second: b,
          minute: from.start + 1440 * offset,
          day: day,
          overlap: min(from.end, to.end) - to.start,
          plan: movable(a)
              ? a
              : movable(b)
              ? b
              : null,
        ));
      }
    }
    return result;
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
    if (!allowed || !movable(e, study: conflictId == null)) return null;
    final related = conflictId == null
        ? null
        : conflicts
              .where((c) => c.id == conflictId && c.plan?.id == e.id)
              .firstOrNull;
    if (conflictId == null
        ? !english.any((v) => v.id == e.id)
        : related == null) {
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
    final start = slots(
      e.startDate,
      duration,
      except: e.id,
      until: min(limit ?? 1440, conflictId == null ? 720 : 1080),
      prefer: preferred,
    ).firstOrNull;
    if (start == null) return null;
    return (
      event: e,
      start: start,
      end: start + duration,
      version: stamp([
        e.toMap(),
        task,
        related?.first.toMap(),
        related?.second.toMap(),
        preference?.toJson(),
        if (conflictId == null) ...[experience?.toJson(), evidenceVersion],
        box['epoch'],
        now.timeZoneOffset.inMinutes,
      ]),
    );
  }
}
