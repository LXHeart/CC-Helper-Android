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
//     开始时刻；结束时刻无结束日 → 拒绝（不猜日期）；
//   · **地点**：可空，≤100 码点；**备注**：≤200 码点；
//   · **重复**：五选一（none/daily/weekly/monthly/yearly），集外 → 拒绝；
//   · **提醒**：与待办同一形状（`todoNormalizeReminder` 归一化；形状非法 →
//     整次拒绝）；新建未显式指定 → 落默认 `{mode:'atDeadline'}`（开始时刻
//     准点提醒）；显式 `off` / null（清空）→ 不提醒；
//   · **转待办**：经 [TodoCommands.add] 落库（同一条待办只建一次：
//     `linkedTodoId` 已有 → 直接返回原待办，不重复建）；
//   · source：写侧产生 manual / voice / chat（AD-039①）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/todo/todo.dart'
    show todoIsRealDate, todoNormalizeDueTime, todoNormalizeReminder;
import '../../storage/envelope.dart';
import '../../storage/storage_service.dart';
import '../date_utils.dart' show formatIsoDate, parseIsoDate;
import '../schedule_rules.dart'
    show kScheduleDefaultReminder, kScheduleRepeats, scheduleNextOccurrence;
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

/// 原因码：地点超 100 码点。
const String errScheduleLocationTooLong = 'schedule_location_too_long';

/// 原因码：备注超 200 码点。
const String errScheduleNoteTooLong = 'schedule_note_too_long';

/// 原因码：重复规则集外。
const String errScheduleRepeatInvalid = 'schedule_repeat_invalid';

/// 原因码：提醒配置形状非法。
const String errScheduleReminderInvalid = 'schedule_reminder_invalid';

/// 原因码：该次提醒已认领（发布门重投防重）。
const String errScheduleAlreadyReminded = 'schedule_already_reminded';

/// 日程域命令层（唯一落库入口；经 [ScheduleStore] 的串行写队列）。
class ScheduleCommands {
  /// 构造日程命令层。
  ScheduleCommands(this.store, {this.todoCommands});

  /// 日程存储层。
  final ScheduleStore store;

  /// 待办命令层（`toTodo` 用；null = 本服务包未接 → 转待办如实失败）。
  final TodoCommands? todoCommands;

  /// 新建一场日程事件。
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
  }) async {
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
    );
    if (failure != null) return CommandOutcome.failOf(failure);
    final now = coreNow().millisecondsSinceEpoch;
    final normalizedReminder =
        todoNormalizeReminder(reminder) ??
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
      );
      return <ScheduleEvent>[...events, event];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['events']! as List<ScheduleEvent>).last;
    return CommandOutcome.okOf(<String, dynamic>{'event': created.toMap()});
  }

  /// 更新一场事件（未提及字段保持；`clear*` 显式清掉可空字段）。
  ///
  /// ⚠️ 先读后校验：对**合并后的写入意图**做全量校验（与 add 同因；空标题 /
  ///   结束早于开始等在编辑路径同样整次拒绝，不落库），校验通过才进 mutate。
  Future<CommandOutcome> update(
    String eventId, {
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
    if (reminder != null && todoNormalizeReminder(reminder) == null) {
      return CommandOutcome.failOf(errScheduleReminderInvalid);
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
      reminder: reminder == null ? null : todoNormalizeReminder(reminder),
      clearReminder: clearReminder,
      linkedTodoId: linkedTodoId,
      clearLinkedTodoId: clearLinkedTodoId,
      linkedExpiryId: linkedExpiryId,
      clearLinkedExpiryId: clearLinkedExpiryId,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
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
    );
    if (failure != null) return CommandOutcome.failOf(failure);
    final result = await store.mutate((List<ScheduleEvent> events) {
      final i = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (i < 0) return null;
      return <ScheduleEvent>[
        ...events.sublist(0, i),
        next,
        ...events.sublist(i + 1),
      ];
    });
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
  /// · 同一事件只建一次：`linkedTodoId` 已有 → 直接返回原待办 id。
  Future<CommandOutcome> toTodo(
    String eventId, {
    String source = 'manual',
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
      note: '来自日程「${event.title}」',
      source: _normSource(source),
      dueTime: _normTime(event.startTime),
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
      //   下次转待办会因 linkedTodoId 为空重建一条——该残留态在 data 里明示）。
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
    int basePointEpoch,
  ) async {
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
    final result = await store.mutate((List<ScheduleEvent> events) {
      final idx = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (idx < 0) return null;
      final next = events[idx].copyWith(
        lastRemindedAtMs: basePointEpoch,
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

  /// 发布失败回滚认领（只清掉等于该 basePoint 的标记；不碰其他值）。
  Future<CommandOutcome> unmarkReminded(
    String eventId,
    int basePointEpoch,
  ) async {
    final result = await store.mutate((List<ScheduleEvent> events) {
      final idx = events.indexWhere((ScheduleEvent e) => e.id == eventId);
      if (idx < 0) return null;
      final before = events[idx];
      if (before.lastRemindedAtMs != basePointEpoch) return events;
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
    if (endDate != null && endDate.isNotEmpty) {
      if (!todoIsRealDate(endDate)) return errScheduleStartDateInvalid;
      if (endDate.compareTo(startDate) < 0) {
        return errScheduleEndBeforeStart;
      }
      if (endDate == startDate &&
          startTime != null &&
          startTime.isNotEmpty &&
          endTime != null &&
          endTime.isNotEmpty &&
          endTime.compareTo(startTime) < 0) {
        return errScheduleEndBeforeStart;
      }
    } else if (endTime != null && endTime.isNotEmpty) {
      // ⚠️ 结束时刻无结束日 → 不猜日期（同日也须显式给结束日）。
      return errScheduleEndBeforeStart;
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
    if (reminder != null && todoNormalizeReminder(reminder) == null) {
      return errScheduleReminderInvalid;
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
