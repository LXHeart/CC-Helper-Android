// ============================================================================
// agent/commands/schedule_commands.dart —— 日程域权威写入口（P1-1 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】add / update / delete / toTodo（事件转待办）/
//          markReminded / unmarkReminded（发布门认领标记）
//
// 【校验（唯一一份；两入口同因失败 AUX-AC-31）】
//   · **标题**：必填，1~50 Unicode 码点；
//   · **开始日**：必填真实日期（`YYYY-MM-DD`）；开始时刻可空（= 全天）；
//   · **结束**：结束日可空；有结束日时不得早于开始日；同日结束时刻不得早于
//     开始时刻；结束时刻无结束日 → 拒绝（不猜日期）；**例外**：重复日程
//     忽略 `endDate`（工单 §9.3），有结束时刻、无结束日合法（PA-1A · M1）；
//     只给结束时刻、没给开始时刻 → 专用原因码 [errScheduleEndTimeWithoutStart]
//     （PA-1A · M7，不复用「结束早于开始」）；取消重复后事件变成单场、留下
//     「有结束时刻、无结束日」→ 专用原因码 [errScheduleEndDateRequired]
//     （PA-1A · M5：只取消重复时给出可执行的提示，不误报「结束早于开始」）；
//   · **地点**：可空，≤100 码点；**备注**：≤200 码点；
//   · **重复**：五选一（none/daily/weekly/monthly/yearly），集外 → 拒绝；
//   · **提醒**：与待办同一形状（`todoNormalizeReminder` 归一化；形状非法 →
//     整次拒绝）；新建未显式指定 → 落默认 `{mode:'atDeadline'}`（开始时刻
//     准点提醒）；显式 `off` / null（清空）→ 不提醒；
//   · **预估时长**（PA-1A）：5–480 分钟、步进 5（B6）——非法**整次拒绝**
//     （[errEstimatedMinutesInvalid]，与 todo 命令层同一原因码），**不截断、
//     不钳制**；缺省 `null` = 未填（不伪装默认值）。读侧历史脏值收敛 `null`
//     是另一条路径（`ScheduleStore._normEvent`，不判损坏、不丢条目）；
//   · **转待办**：经 [TodoCommands.add] 落库（同一条待办只建一次：
//     `linkedTodoId` 已有 → 直接返回原待办，不重复建）；`estimatedMinutes`
//     跟随事件转移到新待办（设计第三章 §7「跟随转移」）；
//   · source：写侧产生 manual / voice / chat（AD-039①）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/ritual/plan_placement.dart';
import '../../core_logic/todo/todo.dart'
    show
        todoAddDaysIso,
        todoIsRealDate,
        todoNormalizeDueTime,
        todoNormalizeEstimatedMinutes,
        todoNormalizeReminder;
import '../../core_logic/record_image_names.dart';
import '../../storage/envelope.dart';
import '../../outreach/planning.dart';
import '../../storage/raw_store.dart' show sameRaw;
import '../../storage/storage_service.dart';
import '../date_utils.dart' show formatIsoDate, parseIsoDate;
import '../schedule_rules.dart'
    show
        scheduleDayBlocksOf,
        scheduleMinuteOfDay,
        kScheduleDefaultReminder,
        kScheduleRepeats,
        scheduleNextOccurrence;
import 'command_outcome.dart';
import 'todo_commands.dart';

/// 标题的码点上限。
const int kScheduleTitleMaxCodePoints = 50;

/// 地点的码点上限。
const int kScheduleLocationMaxCodePoints = 100;

/// 备注的码点上限。
const int kScheduleNoteMaxCodePoints = 200;

/// 原因码：标题空。
const String errScheduleTitleEmpty = 'schedule_title_empty';

/// 原因码：标题超 50 码点。
const String errScheduleTitleTooLong = 'schedule_title_too_long';

/// 原因码：开始日非法 / 缺失。
const String errScheduleStartDateInvalid = 'schedule_start_date_invalid';

/// 原因码：时刻形状非法（非 `HH:mm`）。
const String errScheduleTimeInvalid = 'schedule_time_invalid';

/// 原因码：结束早于开始。
const String errScheduleEndBeforeStart = 'schedule_end_before_start';

/// 原因码：只给结束时刻、没给开始时刻（结束时刻无所依附，PA-1A · M7）。
const String errScheduleEndTimeWithoutStart = 'schedule_end_time_without_start';

/// 原因码：取消重复后留下「有结束时刻、无结束日期」的单场形状（PA-1A · M5）。
const String errScheduleEndDateRequired = 'schedule_end_date_required';

/// 原因码：地点超 100 码点。
const String errScheduleLocationTooLong = 'schedule_location_too_long';

/// 原因码：备注超 200 码点。
const String errScheduleNoteTooLong = 'schedule_note_too_long';

/// 原因码：重复规则集外。
const String errScheduleRepeatInvalid = 'schedule_repeat_invalid';

/// 原因码：提醒配置形状非法。
const String errScheduleReminderInvalid = 'schedule_reminder_invalid';

/// 原因码：记录图片引用不合规（超过三张、非法名或重复）。
const String errScheduleImagesInvalid = 'schedule_images_invalid';

/// 原因码：该次提醒已认领（发布门重投防重）。
const String errScheduleAlreadyReminded = 'schedule_already_reminded';

/// 每日规划批量落库的一行（待办 id + 当日时段，分钟数相对 00:00）。
class PlanScheduleEntry {
  /// 构造一行。
  const PlanScheduleEntry({
    required this.todoId,
    required this.title,
    required this.start,
    required this.end,
  });

  /// 来源待办 id（保存身份；同一待办同一天只建一次）。
  final String todoId;

  /// 事件标题（按当前来源标题重新核对后传入）。
  final String title;

  /// 起点（含）。
  final int start;

  /// 终点（不含；1440 = 次日 00:00）。
  final int end;
}

/// 日程域命令层（唯一落库入口；经 [ScheduleStore] 的串行写队列）。
class ScheduleCommands {
  /// 构造日程命令层。
  ScheduleCommands(this.store, {this.todoCommands});

  /// 日程存储层。
  final ScheduleStore store;

  /// 待办命令层（`toTodo` 用；null = 本服务包未接 → 转待办如实失败）。
  final TodoCommands? todoCommands;

  /// 本机建议的唯一确认入口。在目录锁内重新推导整份方案，任何一项变化均不部分提交。
  Future<bool> confirmMoves(
    StorageService db,
    List<Move> offered,
    Set<String> chosen,
    DateTime Function() clock, {
    String? conflictId,
    void Function(List<ScheduleEvent>)? onCommitted,
  }) async {
    if (chosen.isEmpty ||
        offered.isEmpty ||
        !identical(store, db.scheduleStore)) {
      return false;
    }
    final result = await store.mutate((events) async {
      final view = await PlanView.read(
        db,
        clock(),
        current: events,
        withMemory: true,
      );
      if (conflictId == null && view.englishMoves.length != offered.length) {
        return null;
      }
      final changes = <String, Move>{};
      for (final old in offered) {
        final e = events.where((v) => v.id == old.event.id).firstOrNull;
        if (e == null) return null;
        final current = view.propose(e, conflictId: conflictId);
        if (current == null ||
            current.version != old.version ||
            current.start != old.start ||
            current.end != old.end) {
          return null;
        }
        if (!chosen.contains(e.id)) continue;
        if (changes.values.any(
          (m) =>
              m.event.startDate == e.startDate &&
              m.start < old.end &&
              m.end > old.start,
        )) {
          return null;
        }
        changes[e.id] = current;
      }
      if (changes.length != chosen.length) return null;
      return [
        for (final e in events)
          if (changes[e.id] case final move?)
            e.copyWith(
              startTime: clockText(move.start),
              endTime: clockText(move.end),
              updatedAt: clock().millisecondsSinceEpoch > e.updatedAt
                  ? clock().millisecondsSinceEpoch
                  : e.updatedAt + 1,
              clearLastRemindedAtMs: true,
            )
          else
            e,
      ];
    });
    if (result['ok'] != true) return false;
    onCommitted?.call(
      (result['events'] as List)
          .cast<ScheduleEvent>()
          .where((e) => chosen.contains(e.id))
          .toList(),
    );
    return true;
  }

  /// 仅对同一版本的调整提供一次撤销。若原时段出现其他占用则不覆盖。
  Future<bool> undoMoves(
    StorageService db,
    List<Move> original,
    List<ScheduleEvent> committed,
    DateTime Function() clock,
  ) async {
    if (!identical(store, db.scheduleStore) || committed.isEmpty) return false;
    final result = await store.mutate((events) async {
      final view = await PlanView.read(db, clock(), current: events);
      if (!view.allowed || view.box['calendar'] != true) return null;
      final undo = <String, ScheduleEvent>{};
      for (final saved in committed) {
        final current = events.where((e) => e.id == saved.id).firstOrNull;
        final old = original
            .where((m) => m.event.id == saved.id)
            .firstOrNull
            ?.event;
        if (current == null ||
            !sameRaw(current.toMap(), saved.toMap()) ||
            old == null ||
            !view.movable(old, study: true)) {
          return null;
        }
        final start = scheduleMinuteOfDay(old.startTime)!;
        final end = scheduleMinuteOfDay(old.endTime)!;
        if (!view
            .slots(
              old.startDate,
              end - start,
              from: start,
              until: end,
              except: old.id,
            )
            .contains(start)) {
          return null;
        }
        final ms = clock().millisecondsSinceEpoch;
        undo[old.id] = current.copyWith(
          startTime: old.startTime,
          endTime: old.endTime,
          updatedAt: ms > current.updatedAt ? ms : current.updatedAt + 1,
          clearLastRemindedAtMs: true,
        );
      }
      return [for (final e in events) undo[e.id] ?? e];
    });
    return result['ok'] == true;
  }

  /// 确认用户主动选择的一次学习时段。
  Future<bool> addStudySlot(
    StorageService db,
    String day,
    int start,
    Object? epoch,
    String evidenceVersion,
    DateTime Function() clock,
  ) async {
    if (!identical(store, db.scheduleStore)) return false;
    final result = await store.mutate((events) async {
      final v = await PlanView.read(db, clock(), current: events);
      if (v.evidenceVersion != evidenceVersion ||
          dayOf(plusDays(clock(), 1)) != day ||
          epoch != v.box['epoch'] ||
          ![480, 1200].any((from) => v.studySlots(day, from).contains(start))) {
        return null;
      }
      final ms = clock().millisecondsSinceEpoch;
      return [
        ...events,
        ScheduleEvent(
          id: 's$ms-s${_scheduleSeq++}',
          title: '英语学习',
          startDate: day,
          endDate: day,
          startTime: clockText(start),
          endTime: clockText(start + 30),
          source: 'confirmedStudy',
          reminder: const {'mode': 'off'},
          createdAt: ms,
          updatedAt: ms,
        ),
      ];
    });
    return result['ok'] == true;
  }

  /// 新建一场日程事件。
  ///
  /// [estimatedMinutes] = 预估时长（分钟；`null` = 未填，**不伪装默认值**）。
  /// 5–480、步进 5，非法 → 整次拒绝（[errEstimatedMinutesInvalid]），
  /// **不截断、不钳制**（PA-1A · B6）。有起止时间时它只作展示 / 空闲计算的
  /// 备用口径，**不覆盖** `endTime − startTime` 的实际时长（设计第三章 §3.2）。
  Future<CommandOutcome> add({
    required String title,
    required String startDate,
    String? startTime,
    String? endDate,
    String? endTime,
    String? location,
    String note = '',
    String? repeat,
    Map<String, dynamic>? reminder,
    String source = 'manual',
    int? estimatedMinutes,
    List<String> images = const <String>[],
  }) async {
    if (!recordImagesWritable(images)) {
      return CommandOutcome.failOf(errScheduleImagesInvalid);
    }
    final failure = _validateEvent(
      title: title,
      startDate: startDate,
      startTime: startTime,
      endDate: endDate,
      endTime: endTime,
      location: location,
      note: note,
      repeat: repeat,
      reminder: reminder,
      estimatedMinutes: estimatedMinutes,
    );
    if (failure != null) return CommandOutcome.failOf(failure);
    final now = coreNow().millisecondsSinceEpoch;
    final normalizedReminder =
        todoNormalizeReminder(reminder, legacyDefaultMode: 'atDeadline') ??
        Map<String, dynamic>.from(kScheduleDefaultReminder);
    final result = await store.mutate((List<ScheduleEvent> events) {
      final event = ScheduleEvent(
        id: 's$now-s${_scheduleSeq++}',
        title: title.trim(),
        startDate: startDate,
        startTime: _normTime(startTime),
        endDate: _normDate(endDate),
        endTime: _normTime(endTime),
        location: _blankToNull(location),
        note: note.trim(),
        repeat: _normRepeat(repeat),
        reminder: normalizedReminder,
        createdAt: now,
        updatedAt: now,
        source: _normSource(source),
        estimatedMinutes: estimatedMinutes,
        images: List<String>.of(images),
      );
      return <ScheduleEvent>[...events, event];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['events']! as List<ScheduleEvent>).last;
    return CommandOutcome.okOf(<String, dynamic>{'event': created.toMap()});
  }

  /// 每个指定星期对应一条周日程，整组在同一次写入中保存。
  Future<CommandOutcome> addAlarms({
    required String title,
    required List<String> dates,
    required String time,
    required String? repeat,
    required String source,
  }) async {
    if (dates.isEmpty || time.isEmpty) {
      return CommandOutcome.failOf(errScheduleTimeInvalid);
    }
    final reminder = todoNormalizeReminder(const {
      'mode': 'atDeadline',
      'channel': 'alarm',
    })!;
    for (final date in dates) {
      final failure = _validateEvent(
        title: title,
        startDate: date,
        startTime: time,
        repeat: repeat,
        reminder: reminder,
      );
      if (failure != null) return CommandOutcome.failOf(failure);
    }
    final now = coreNow().millisecondsSinceEpoch;
    final alarms = [
      for (final date in dates)
        ScheduleEvent(
          id: 's$now-s${_scheduleSeq++}',
          title: title.trim(),
          startDate: date,
          startTime: time,
          repeat: repeat,
          reminder: reminder,
          createdAt: now,
          updatedAt: now,
          source: _normSource(source),
        ),
    ];
    final result = await store.mutate((events) => [...events, ...alarms]);
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf({'ids': alarms.map((e) => e.id).toList()});
  }

  /// 更新一场事件（未提及字段保持；`clear*` 显式清掉可空字段）。
  ///
  /// ⚠️ 先读后校验：对**合并后的写入意图**做全量校验（与 add 同因；空标题 /
  ///   结束早于开始等在编辑路径同样整次拒绝，不落库），校验通过才进 mutate。
  /// ⚠️ `estimatedMinutes`（PA-1A）：与 add 同一份校验（5–480、步进 5；B6），
  ///   非法 → 整次拒绝；未提及 → 保持原值；`clearEstimatedMinutes` 显式清成
  ///   未填（null 不伪装默认值）。
  Future<CommandOutcome> update(
    String eventId, {
    ScheduleEvent? expectedEvent,
    String? title,
    String? startDate,
    String? startTime,
    bool clearStartTime = false,
    String? endDate,
    bool clearEndDate = false,
    String? endTime,
    bool clearEndTime = false,
    String? location,
    bool clearLocation = false,
    String? note,
    String? repeat,
    bool clearRepeat = false,
    Map<String, dynamic>? reminder,
    bool clearReminder = false,
    String? linkedTodoId,
    bool clearLinkedTodoId = false,
    String? linkedExpiryId,
    bool clearLinkedExpiryId = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    List<String>? images,
  }) async {
    if (eventId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (startTime != null &&
        startTime.trim().isNotEmpty &&
        todoNormalizeDueTime(startTime.trim()) == null) {
      return CommandOutcome.failOf(errScheduleTimeInvalid);
    }
    if (endTime != null &&
        endTime.trim().isNotEmpty &&
        todoNormalizeDueTime(endTime.trim()) == null) {
      return CommandOutcome.failOf(errScheduleTimeInvalid);
    }
    if (reminder != null &&
        todoNormalizeReminder(reminder, legacyDefaultMode: 'atDeadline') ==
            null) {
      return CommandOutcome.failOf(errScheduleReminderInvalid);
    }
    if (images != null && !recordImagesWritable(images)) {
      return CommandOutcome.failOf(errScheduleImagesInvalid);
    }
    final state = await store.loadState();
    if (ScheduleStore.isReadError(state.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    final idx = state.events.indexWhere((ScheduleEvent e) => e.id == eventId);
    if (idx < 0) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final before = state.events[idx];
    final next = before.copyWith(
      title: title?.trim(),
      startDate: startDate,
      startTime: _normTime(startTime),
      clearStartTime: clearStartTime,
      endDate: _normDate(endDate),
      clearEndDate: clearEndDate,
      endTime: _normTime(endTime),
      clearEndTime: clearEndTime,
      location: _blankToNull(location),
      clearLocation: clearLocation,
      note: note?.trim(),
      repeat: _normRepeat(repeat),
      clearRepeat: clearRepeat,
      reminder: reminder == null
          ? null
          : todoNormalizeReminder(reminder, legacyDefaultMode: 'atDeadline'),
      clearReminder: clearReminder,
      linkedTodoId: linkedTodoId,
      clearLinkedTodoId: clearLinkedTodoId,
      linkedExpiryId: linkedExpiryId,
      clearLinkedExpiryId: clearLinkedExpiryId,
      estimatedMinutes: estimatedMinutes,
      clearEstimatedMinutes: clearEstimatedMinutes,
      images: images,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    // ⚠️ PA-1A · M5：只取消重复（repeat → none / clearRepeat）时，如果这场
    //   原本靠重复日程的豁免才允许「有结束时刻、无结束日」，取消后会变成
    //   单场且形状非法。这里给**专用**原因码（提示补结束日或清结束时刻），
    //   不复用 [errScheduleEndBeforeStart] 的「结束不能早于开始」文案。
    final removingRepeat =
        clearRepeat || (repeat != null && repeat.trim() == 'none');
    if (removingRepeat &&
        next.endTime != null &&
        next.endTime!.isNotEmpty &&
        (next.endDate == null || next.endDate!.isEmpty)) {
      return CommandOutcome.failOf(errScheduleEndDateRequired);
    }
    final failure = _validateEvent(
      title: next.title,
      startDate: next.startDate,
      startTime: next.startTime,
      endDate: next.endDate,
      endTime: next.endTime,
      location: next.location,
      note: next.note,
      repeat: next.repeat,
      reminder: next.reminder,
      estimatedMinutes: next.estimatedMinutes,
    );
    if (failure != null) return CommandOutcome.failOf(failure);
    var changed = false;
    final result = await store.mutate((List<ScheduleEvent> events) {
      final i = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (i < 0) return null;
      // 在确认期间日程可能改为重复，不能把单场的操作应用到整组。
      if (expectedEvent != null &&
          !sameRaw(expectedEvent.toMap(), events[i].toMap())) {
        changed = true;
        return null;
      }
      return <ScheduleEvent>[
        ...events.sublist(0, i),
        next,
        ...events.sublist(i + 1),
      ];
    });
    if (changed) return CommandOutcome.failOf('plan_conflict');
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['events']! as List<ScheduleEvent>).firstWhere(
      (ScheduleEvent e) => e.id == eventId,
      orElse: () => _emptyEvent,
    );
    return CommandOutcome.okOf(<String, dynamic>{'event': updated.toMap()});
  }

  /// 删除一场事件（**强确认在入口层**；命令只执行已确认的删除）。
  ///
  /// ⚠️ 关联待办**不级联删除**（互链只记 id；删事件不删待办，删待办不删事件）。
  Future<CommandOutcome> delete(String eventId) async {
    if (eventId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await store.mutate((List<ScheduleEvent> events) {
      final idx = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (idx < 0) return null;
      return <ScheduleEvent>[
        ...events.sublist(0, idx),
        ...events.sublist(idx + 1),
      ];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'deletedId': eventId});
  }

  /// 事件转待办（互链入口）。
  ///
  /// · 待办标题 = 事件标题；截止日 = 下一场发生日；截止时刻 = 开始时刻；
  ///   备注记「来自日程」；提醒按待办新建默认；
  /// · `estimatedMinutes` **跟随转移**（设计第三章 §7）：不传 → 取事件自身的
  ///   值；显式传入 → 覆盖（仍经 [TodoCommands.add] 的 5–480 / 步进 5 校验）；
  /// · 同一事件只建一次：`linkedTodoId` 已有 → 直接返回原待办 id。
  Future<CommandOutcome> toTodo(
    String eventId, {
    String source = 'manual',
    int? estimatedMinutes,
  }) async {
    final commands = todoCommands;
    if (commands == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
    }
    final state = await store.loadState();
    if (ScheduleStore.isReadError(state.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    final idx = state.events.indexWhere((ScheduleEvent e) => e.id == eventId);
    if (idx < 0) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final event = state.events[idx];
    final linked = event.linkedTodoId;
    if (linked != null && linked.isNotEmpty) {
      return CommandOutcome.okOf(<String, dynamic>{
        'event': event.toMap(),
        'todoId': linked,
        'alreadyLinked': true,
      });
    }
    final today = formatIsoDate(coreToday());
    final dueDate = scheduleNextOccurrence(event, today) ?? event.startDate;
    final outcome = await commands.add(
      title: event.title,
      dueISO: dueDate,
      reuseMatching: true,
      note: '来自日程「${event.title}」',
      source: _normSource(source),
      dueTime: _normTime(event.startTime),
      estimatedMinutes: estimatedMinutes ?? event.estimatedMinutes,
    );
    if (!outcome.ok) return outcome;
    final task =
        (outcome.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
    final todoId = task['id']! as String;
    final link = await store.mutate((List<ScheduleEvent> events) {
      final i = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (i < 0) return null;
      final next = events[i].copyWith(
        linkedTodoId: todoId,
        updatedAt: coreNow().millisecondsSinceEpoch,
      );
      return <ScheduleEvent>[
        ...events.sublist(0, i),
        next,
        ...events.sublist(i + 1),
      ];
    });
    if (link['ok'] != true) {
      // ⚠️ 待办已建、回填失败 → 如实返回待办 id（不把互链失败报成全失败；
      //   重试时按标题和到期时间复用待办——该残留态在 data 里明示）。
      return CommandOutcome.okOf(<String, dynamic>{
        'event': event.toMap(),
        'todoId': todoId,
        'alreadyLinked': false,
        'linkFailed': true,
      });
    }
    final updated = (link['events']! as List<ScheduleEvent>).firstWhere(
      (ScheduleEvent e) => e.id == eventId,
      orElse: () => _emptyEvent,
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'event': updated.toMap(),
      'todoId': todoId,
      'alreadyLinked': false,
    });
  }

  /// 发布门认领：把本次计划的 basePoint 记为已提醒（防重投）。
  ///
  /// 已是同一 basePoint → [errScheduleAlreadyReminded]（不重复认领）。
  Future<CommandOutcome> markReminded(
    String eventId,
    int basePointEpoch, {
    ScheduleEvent? expectedEvent,
    int? Function(ScheduleEvent)? currentBasePoint,
  }) async {
    final state = await store.loadState();
    if (ScheduleStore.isReadError(state.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    final found = state.events.any((ScheduleEvent e) => e.id == eventId);
    if (!found) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final current = state.events.firstWhere(
      (ScheduleEvent e) => e.id == eventId,
    );
    if (current.lastRemindedAtMs == basePointEpoch) {
      return CommandOutcome.failOf(errScheduleAlreadyReminded);
    }
    final expected = expectedEvent ?? current;
    ScheduleEvent? claimed;
    var duplicate = false;
    final result = await store.mutate((List<ScheduleEvent> events) {
      final idx = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (idx < 0) return null;
      final live = events[idx];
      if (live.lastRemindedAtMs == basePointEpoch) {
        duplicate = true;
        return null;
      }
      if (!sameRaw(expected.toMap(), live.toMap()) ||
          (currentBasePoint != null &&
              currentBasePoint(live) != basePointEpoch)) {
        return null;
      }
      final next = live.copyWith(
        lastRemindedAtMs: basePointEpoch,
        updatedAt: coreNow().millisecondsSinceEpoch,
      );
      claimed = next;
      return <ScheduleEvent>[
        ...events.sublist(0, idx),
        next,
        ...events.sublist(idx + 1),
      ];
    });
    if (duplicate) return CommandOutcome.failOf(errScheduleAlreadyReminded);
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'eventId': eventId,
      'claimed': claimed,
    });
  }

  /// 发布失败回滚认领（只清掉等于该 basePoint 的标记；不碰其他值）。
  Future<CommandOutcome> unmarkReminded(
    String eventId,
    int basePointEpoch, {
    ScheduleEvent? expectedClaim,
  }) async {
    final result = await store.mutate((List<ScheduleEvent> events) {
      final idx = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (idx < 0) return null;
      final before = events[idx];
      if (before.lastRemindedAtMs != basePointEpoch ||
          (expectedClaim != null &&
              !sameRaw(expectedClaim.toMap(), before.toMap()))) {
        return null;
      }
      final next = before.copyWith(
        clearLastRemindedAtMs: true,
        updatedAt: coreNow().millisecondsSinceEpoch,
      );
      return <ScheduleEvent>[
        ...events.sublist(0, idx),
        next,
        ...events.sublist(idx + 1),
      ];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'eventId': eventId});
  }

  /// 每日规划的批量落库：**一次事务**建多场，同一待办同一天只建一次。
  ///
  /// · 每行 `[start, end)` 必须 `0 ≤ start < end ≤ 1440`，越界整次拒绝；
  /// · 幂等键 = `linkedTodoId` + `startDate`：已有同键事件 → 计入 `skipped`，
  ///   不重复建（草稿重试能找到上一次的结果）；
  /// · `end == 1440` 落成「结束日 = 次日、结束时刻 00:00」（左闭右开，
  ///   次日占用为零）；
  /// · 全部行只走一次 `store.mutate`：任一行写失败 → 整批不落。
  Future<CommandOutcome> addPlanBatch({
    required String dateKey,
    required List<PlanScheduleEntry> entries,
    required int windowStart,
    required int windowEnd,
    required String Function() today,
    required TodoStore todos,
    bool fromTimeline = false,
  }) async {
    if (parseIsoDate(dateKey) == null) {
      return CommandOutcome.failOf(errScheduleStartDateInvalid);
    }
    if (entries.isEmpty) {
      return CommandOutcome.okOf(<String, dynamic>{
        'created': const <String>[],
        'skipped': const <String>[],
      });
    }
    for (final entry in entries) {
      if (entry.todoId.trim().isEmpty) {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      final title = entry.title.trim();
      if (title.isEmpty) return CommandOutcome.failOf(errScheduleTitleEmpty);
      if (title.runes.length > kScheduleTitleMaxCodePoints) {
        return CommandOutcome.failOf(errScheduleTitleTooLong);
      }
      if (entry.start < 0 ||
          entry.end - entry.start < 5 ||
          entry.end - entry.start > 480 ||
          entry.end > 1440) {
        return CommandOutcome.failOf(errScheduleTimeInvalid);
      }
    }
    final now = coreNow().millisecondsSinceEpoch;
    final created = <String>[];
    final skipped = <String>[];
    String? failure;
    final result = await store.mutate((events) async {
      final current = await todos.loadState();
      if (TodoStore.isReadError(current.state)) {
        failure = CommandOutcome.reasonReadFailed;
        return null;
      }
      if (today() != dateKey) {
        failure = 'plan_expired';
        return null;
      }
      final tasks = {for (final task in current.tasks) task['id']: task};
      final linked = {
        for (final e in events)
          if (e.startDate == dateKey && e.linkedTodoId != null)
            e.linkedTodoId: e,
      };
      final busy = [
        for (final e in events)
          // 今天的时间轴将全天项列入未排入区，不占用具体时段。
          if (!fromTimeline || (e.startTime?.isNotEmpty ?? false))
            for (final block in scheduleDayBlocksOf(
              startDate: e.startDate,
              startTime: e.startTime,
              endDate: e.endDate,
              endTime: e.endTime,
              repeat: e.repeat,
              estimatedMinutes: e.estimatedMinutes,
              dateKey: dateKey,
            ))
              PlanBusyBlock(block.start, block.end),
      ];
      final rows = <PlanPlacement>[];
      final seen = <String>{};
      final next = List<ScheduleEvent>.of(events);
      for (final entry in entries) {
        final task = tasks[entry.todoId];
        if (task == null ||
            task['done'] == true ||
            task['title'] != entry.title ||
            !seen.add(entry.todoId)) {
          failure = 'ritual_item_changed';
          return null;
        }
        if (fromTimeline &&
            (task['dueISO'] != dateKey ||
                task['estimatedMinutes'] != entry.end - entry.start ||
                entry.end >
                    (scheduleMinuteOfDay(task['dueTime'] as String?) ?? -1))) {
          failure = 'plan_conflict';
          return null;
        }
        final old = linked[entry.todoId];
        if (old != null) {
          if (old.source != 'plan' ||
              old.title != entry.title ||
              old.startTime != planMinutesText(entry.start) ||
              old.endTime !=
                  (entry.end == 1440 ? '00:00' : planMinutesText(entry.end)) ||
              old.endDate !=
                  (entry.end == 1440 ? todoAddDaysIso(dateKey, 1) : dateKey)) {
            failure = 'plan_conflict';
            return null;
          }
          skipped.add(entry.todoId);
          continue;
        }
        rows.add(
          PlanPlacement(
            id: entry.todoId,
            title: entry.title,
            start: entry.start,
            end: entry.end,
          ),
        );
        final endsAtMidnight = entry.end >= 1440;
        final event = ScheduleEvent(
          id: 's$now-p${_scheduleSeq++}',
          title: entry.title.trim(),
          startDate: dateKey,
          startTime: planMinutesText(entry.start),
          endDate: endsAtMidnight ? todoAddDaysIso(dateKey, 1) : dateKey,
          endTime: endsAtMidnight ? '00:00' : planMinutesText(entry.end),
          note: '',
          repeat: 'none',
          // 只调整处理计划时沿用待办原提醒，不新增一条日程提醒。
          reminder: fromTimeline
              ? const {'mode': 'off'}
              : Map<String, dynamic>.from(kScheduleDefaultReminder),
          linkedTodoId: entry.todoId,
          createdAt: now,
          updatedAt: now,
          source: 'plan',
        );
        next.add(event);
        created.add(event.id);
      }
      if (planRowConflictText(
            windowStart: windowStart,
            windowEnd: windowEnd,
            busy: busy,
            rows: rows,
          ) !=
          null) {
        failure = 'plan_conflict';
        return null;
      }
      return next;
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(
        failure ?? _saveReasonOf(result['reason'] as String?),
      );
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'created': List<String>.unmodifiable(created),
      'skipped': List<String>.unmodifiable(skipped),
    });
  }

  /// 校验失败原因码（add / update 共用一份 → 两入口同因失败）。
  ///
  /// ⚠️ `reminder` 传入时才校验形状（update 未提及提醒 → 保持原值不校验）；
  ///   形状非法（`todoNormalizeReminder` → null）→ 拒绝。
  String? _validateEvent({
    required String title,
    required String startDate,
    String? startTime,
    String? endDate,
    String? endTime,
    String? location,
    String note = '',
    String? repeat,
    Map<String, dynamic>? reminder,
    int? estimatedMinutes,
  }) {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) return errScheduleTitleEmpty;
    if (trimmedTitle.runes.length > kScheduleTitleMaxCodePoints) {
      return errScheduleTitleTooLong;
    }
    if (!todoIsRealDate(startDate)) return errScheduleStartDateInvalid;
    if (startTime != null &&
        startTime.isNotEmpty &&
        todoNormalizeDueTime(startTime) == null) {
      return errScheduleTimeInvalid;
    }
    if (endTime != null &&
        endTime.isNotEmpty &&
        todoNormalizeDueTime(endTime) == null) {
      return errScheduleTimeInvalid;
    }
    final hasStartTime = startTime != null && startTime.isNotEmpty;
    final hasEndTime = endTime != null && endTime.isNotEmpty;
    // ⚠️ PA-1A · M7：结束时刻必须有开始时刻可依附——否则会落出
    //   `startTime == null && endTime != null`（时间轴按全天列入「未排入」、
    //   卡片只显示「全天」，结束时刻成了不可见数据）。专用原因码，
    //   不复用「结束早于开始」。
    if (hasEndTime && !hasStartTime) return errScheduleEndTimeWithoutStart;
    if (endDate != null && endDate.isNotEmpty) {
      if (!todoIsRealDate(endDate)) return errScheduleStartDateInvalid;
      if (endDate.compareTo(startDate) < 0) {
        return errScheduleEndBeforeStart;
      }
      if (endDate == startDate &&
          hasStartTime &&
          hasEndTime &&
          endTime.compareTo(startTime) < 0) {
        return errScheduleEndBeforeStart;
      }
    } else if (hasEndTime) {
      // ⚠️ 结束时刻无结束日 → 不猜日期（同日也须显式给结束日）。
      // ⚠️ 例外（PA-1A · M1）：**重复日程忽略 `endDate`**（工单 §9.3）——它的
      //   结束时刻是每场的墙钟时刻，不需要（也不应写）系列终点日期；否则
      //   「重复 + 有结束时刻、无 endDate」这种合法形状永远无法落库。
      final recurring = repeat != null && repeat.isNotEmpty && repeat != 'none';
      if (!recurring) return errScheduleEndBeforeStart;
    }
    if (location != null &&
        location.trim().runes.length > kScheduleLocationMaxCodePoints) {
      return errScheduleLocationTooLong;
    }
    if (note.trim().runes.length > kScheduleNoteMaxCodePoints) {
      return errScheduleNoteTooLong;
    }
    if (repeat != null && !kScheduleRepeats.contains(repeat)) {
      return errScheduleRepeatInvalid;
    }
    if (reminder != null &&
        todoNormalizeReminder(reminder, legacyDefaultMode: 'atDeadline') ==
            null) {
      return errScheduleReminderInvalid;
    }
    // ⚠️ PA-1A · B6：预估时长**写侧整次拒绝**（与 todo 命令层同一口径）——
    //   超 5–480 或非 5 步进都不写入；读侧 `todoNormalizeEstimatedMinutes`
    //   收敛 null 是给盘上历史脏值的，写侧照收敛就成了「静默丢值」。
    if (estimatedMinutes != null &&
        todoNormalizeEstimatedMinutes(estimatedMinutes) == null) {
      return errEstimatedMinutesInvalid;
    }
    return null;
  }
}

/// 同毫秒内建多场也不撞号的自增序号（只影响 id）。
int _scheduleSeq = 0;

/// 空事件（`firstWhere` 的兜底形状；不参与任何业务语义）。
const ScheduleEvent _emptyEvent = ScheduleEvent(
  id: '',
  title: '',
  startDate: '',
  createdAt: 0,
  updatedAt: 0,
);

/// 来源归一化（**写侧只产生 manual / voice / chat**；集外收敛 manual）。
String _normSource(Object? source) => source == 'voice'
    ? 'voice'
    : source == 'chat'
    ? 'chat'
    : 'manual';

String? _normTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  return todoNormalizeDueTime(raw.trim());
}

String? _normDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = parseIsoDate(raw.trim());
  return parsed == null ? raw.trim() : formatIsoDate(parsed);
}

String? _normRepeat(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  return raw.trim();
}

String? _blankToNull(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  return raw.trim();
}

/// 存储层 reason → 命令层原因码（稳定码表）。
String _saveReasonOf(String? reason) {
  switch (reason) {
    case 'readFailed':
      return CommandOutcome.reasonReadFailed;
    case 'saveFailed':
      return CommandOutcome.reasonSaveFailed;
    default:
      return CommandOutcome.reasonSaveFailed;
  }
}
