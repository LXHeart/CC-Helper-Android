// ============================================================================
// agent/commands/todo_commands.dart —— todo 域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】add / edit（含时刻、提醒配置）/ complete / undoComplete /
//           delete（数据中心手动删除，Android 增量）/ setReminder /
//           resolveReminderAmbiguity（DST 消歧）
//
// 【校验（唯一一份；两入口同因失败 AUX-AC-31）】
//   · 标题 / 到期日 / 重复规则沿 L1 `todoValidateTask`（错误码逐字沿用）；
//   · `dueTime`：'HH:mm' 严格两段两位；`reminder`：闭集校验
//     （[todoNormalizeReminder] 同一套收敛）；
//   · **deadlineRevision**：仅当本次编辑**显式修改** `dueDate` 或 `dueTime` 时 +1；
//     仅改提醒配置 / 完成撤销 / 重算**不得** +1（§2.2 / PRO-AC-42）。
//
// 【提醒计划（§3.3 前两步）】
//   · 注入 [ReminderPlanning]（S4 接线真实 gateway）→ 成功落库的写入会附带
//     `plan`（基础点资格 / [S,E) 窗 / DND 顺延目标）；
//   · 未注入 → `plan = null`（业务写入照常成功；排程资格判定是 S4 的门）。
//   · ⚠️ 本层**不排程、不写账**：`generation` / `ledger` 的生命周期归 S4。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/todo/todo.dart';
import '../../notify/reminder_planner.dart';
import '../../storage/storage_service.dart';
import 'command_outcome.dart';

/// 提醒规划的**注入口**（S4 接真实设置 / 时区；单测注入受控值）。
abstract class ReminderPlanning {
  /// 当前全局提醒设置。
  ReminderGlobalSettings settings();

  /// 当前时区（墙钟解析的唯一出口）。
  ReminderZone zone();
}

/// todo 域命令层（唯一落库入口；经 [TodoStore] 的串行写队列）。
class TodoCommands {
  /// 构造 todo 命令层。
  TodoCommands(this.store, {this.reminderPlanning});

  /// 待办存储层。
  final TodoStore store;

  /// 提醒规划注入（null = 不算计划；S4 接线）。
  final ReminderPlanning? reminderPlanning;

  /// 计划一条待办的提醒（**纯读取**；不含业务写入）。
  ///
  /// ⚠️ `reminder == null`（迁移 / 未配置）→ 计划态 `none`（零追发，AD-029②）。
  ReminderPlan planOf(TodoTask task) {
    final planning = reminderPlanning;
    if (planning == null) {
      return const ReminderPlan(state: 'none', mode: 'none');
    }
    final reminderRaw = task['reminder'];
    return planTodoReminder(
      task: ReminderTaskSpec(
        dueDate: task['dueISO'] as String?,
        dueTime: task['dueTime'] as String?,
        reminder: _configSpecOf(reminderRaw),
        occurrence: _occurrenceOf(reminderRaw),
      ),
      settings: planning.settings(),
      zone: planning.zone(),
      nowMs: coreNow().millisecondsSinceEpoch,
    );
  }

  ReminderConfigSpec? _configSpecOf(Object? raw) {
    final normalized = todoNormalizeReminder(raw);
    if (normalized == null) return null;
    final customAt = normalized['customAt'];
    return ReminderConfigSpec(
      mode: normalized['mode']! as String,
      offset: normalized['offset'] as String?,
      customDateKey: customAt is Map ? customAt['dateKey'] as String? : null,
      customTime: customAt is Map ? customAt['time'] as String? : null,
      sound: normalized['sound']! as String,
    );
  }

  int? _occurrenceOf(Object? raw) {
    final normalized = todoNormalizeReminder(raw);
    if (normalized == null) return null;
    final occurrence = normalized['occurrence'];
    return occurrence is num ? occurrence.toInt() : null;
  }

  /// 新增一条待办（**校验在先，落库在后**；不假报成功）。
  Future<CommandOutcome> add({
    required String title,
    String dueISO = '',
    String repeat = '',
    String note = '',
    String source = todoSourceManual,
    String? dueTime,
    Map<String, dynamic>? reminder,
  }) async {
    final input = <String, dynamic>{
      'title': title,
      'dueISO': dueISO,
      'repeat': repeat,
      'note': note,
      'source': source,
    };
    final validation = todoValidateTask(input);
    if (validation['ok'] != true) {
      return CommandOutcome.failOf(validation['err']! as String);
    }
    final normalizedDueTime = todoNormalizeDueTime(dueTime);
    if (dueTime != null && normalizedDueTime == null) {
      return CommandOutcome.failOf(_errDueTimeInvalid);
    }
    final normalizedReminder = reminder == null ? null : todoNormalizeReminder(reminder);
    if (reminder != null && normalizedReminder == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    final result = await store.mutate((List<TodoTask> tasks) {
      final task = todoMakeTaskV2(<String, dynamic>{
        ...input,
        'now': coreNow(),
      });
      task['dueTime'] = normalizedDueTime;
      task['reminder'] = normalizedReminder;
      return <TodoTask>[...tasks, task];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['tasks']! as List<TodoTask>).last;
    return CommandOutcome.okOf(<String, dynamic>{'task': created, 'plan': planOf(created)});
  }

  /// 编辑一条待办（**id / createdAt 不变**；未提及字段保持原样）。
  ///
  /// ⚠️ **deadlineRevision 只在显式改期时 +1**（§2.2）：patch 提到 `dueISO`
  ///   或 `dueTime` 且**值真的变了** → +1；仅改提醒配置 / 标题等 → 不变。
  /// ⚠️ patch 的 `reminder` 传 Map（闭集校验，不合法 → 整次拒绝）。
  Future<CommandOutcome> edit(String taskId, Map<String, dynamic> patch) async {
    if (taskId.isEmpty) return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    final normalizedDueTime =
        patch.containsKey('dueTime') ? todoNormalizeDueTime(patch['dueTime']) : null;
    if (patch.containsKey('dueTime') &&
        patch['dueTime'] != null &&
        normalizedDueTime == null) {
      return CommandOutcome.failOf(_errDueTimeInvalid);
    }
    final normalizedReminder = todoNormalizeReminder(patch['reminder']);
    if (patch.containsKey('reminder') &&
        patch['reminder'] != null &&
        normalizedReminder == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      // ⚠️ 完成的任务**不可编辑**（工具层既有口径；完成 / 撤销走各自命令）。
      if (before['done'] == true) return null;
      final sanitized = Map<String, dynamic>.of(patch)
        ..remove('id')
        ..remove('createdAt')
        ..remove('source')
        ..remove('deadlineRevision') // ⚠️ 版本号不许直改（只能随改期 +1）
        ..remove('ledger'); // ⚠️ 提醒账归 S4 的排程生命周期
      final next = todoEditTask(before, sanitized);
      // ⚠️ 比较「**编辑前** vs **编辑后**」的落库值（不是 patch 原始值 ——
      //   patch 未提到的字段在 next 里保持原值 → 恒不 bump；PRO-AC-49 尾句：
      //   「相同截止的普通编辑不新增次数」）。
      final dueChanged = (before['dueISO'] ?? '') != (next['dueISO'] ?? '');
      final timeChanged = todoNormalizeDueTime(before['dueTime']) !=
          todoNormalizeDueTime(next['dueTime']);
      if (patch.containsKey('dueTime')) next['dueTime'] = normalizedDueTime;
      if (patch.containsKey('reminder')) next['reminder'] = normalizedReminder;
      if (dueChanged || timeChanged) {
        next['deadlineRevision'] =
            todoNormalizeDeadlineRevision(before['deadlineRevision']) + 1;
      } else {
        next['deadlineRevision'] = todoNormalizeDeadlineRevision(before['deadlineRevision']);
      }
      final nextList = List<TodoTask>.of(tasks);
      nextList[idx] = next;
      return nextList;
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>)
        .firstWhere((TodoTask t) => t['id'] == taskId, orElse: () => <String, dynamic>{});
    return CommandOutcome.okOf(<String, dynamic>{'task': updated, 'plan': planOf(updated)});
  }

  /// 完成（**1 步**；重复任务生成唯一一条下一期，沿 todo F-05 / PRO-AC-57）。
  ///
  /// ⚠️ 下一期 = **新 task、新 revision**（初始 1、独立账；PRO-AC-28）。
  /// ⚠️ 已完成 → 幂等失败（`already_done`），不重写、不再生（PRO-AC-53/55）。
  Future<CommandOutcome> complete(String taskId) async {
    String? l1Err;
    String? generatedId;
    final result = await store.mutate((List<TodoTask> tasks) {
      final r = todoCompleteTask(tasks, taskId, todoTodayIso(coreNow()), coreNow());
      if (r['ok'] != true) {
        l1Err = r['err'] as String?;
        return null;
      }
      final generated = r['generated'];
      final list = List<TodoTask>.of(r['tasks']! as List<TodoTask>);
      if (generated is Map) {
        final gid = generated['id'] as String?;
        final idx = gid == null ? -1 : list.indexWhere((TodoTask t) => t['id'] == gid);
        if (idx >= 0) {
          list[idx] = todoMigrateTaskToV2(list[idx])!;
          generatedId = list[idx]['id'] as String?;
        }
      }
      return list;
    });
    if (result['ok'] != true) {
      // ⚠️ mutate 的 `notFound` 覆盖「不存在」与「已完成」两种 fn 拒绝 →
      //   用闭包捕获的 L1 错误码区分（幂等态如实区分，PRO-AC-53/55）。
      if (l1Err == 'already_done') return CommandOutcome.failOf(errAlreadyDone);
      if (l1Err == 'not_found') return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      return CommandOutcome.failOf(
          _saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'completedId': taskId,
      'generatedId': generatedId,
      'tasks': result['tasks'],
    });
  }

  /// 撤销完成（整体回滚，含已生成的下一期；PRO-AC-42 不追历史额度）。
  ///
  /// [generatedId] = 完成时生成的下一期 id（一并撤销）；null → 只把本条改回未完成。
  Future<CommandOutcome> undoComplete(String taskId, {String? generatedId}) async {
    final result = await store.mutate((List<TodoTask> tasks) {
      final r = todoUndoComplete(tasks, taskId, generatedId);
      if (r['ok'] != true) return null;
      return List<TodoTask>.of(r['tasks']! as List<TodoTask>);
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'tasks': result['tasks']});
  }

  /// 删除一条（**数据中心手动删除**，Android 增量；PRO-AC-41）。
  ///
  /// ⚠️ 取消排程 / 滤旧回调归 S4（写成功后钩子）；本层只删数据。
  Future<CommandOutcome> delete(String taskId) async {
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      return <TodoTask>[
        ...tasks.sublist(0, idx),
        ...tasks.sublist(idx + 1),
      ];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'tasks': result['tasks']});
  }

  /// 设置提醒配置（**不改截止** → revision 不变，PRO-AC-42）。
  ///
  /// `reminder` 传 null = **未配置**（迁移语义）；传 Map = 显式配置
  /// （`mode:'off'` = 用户显式关闭 —— 两者区分保存，U16）。
  Future<CommandOutcome> setReminder(String taskId, Map<String, dynamic>? reminder) async {
    final normalized = reminder == null ? null : todoNormalizeReminder(reminder);
    if (reminder != null && normalized == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    return _patchReminderFields(taskId, <String, dynamic>{'reminder': normalized});
  }

  /// DST overlap 消歧（选第一次 / 第二次；PRO-AC-68/70 的持久化面）。
  ///
  /// ⚠️ 只写 `occurrence`；重过资格门 / 窗 / DND / 版本门归 S4（§3.7）。
  /// ⚠️ 仅对 `reminder != null` 的任务有意义：未配置 → `reminder_not_configured`。
  Future<CommandOutcome> resolveReminderAmbiguity(String taskId, int occurrence) async {
    if (occurrence != 1 && occurrence != 2) {
      return CommandOutcome.failOf(_errOccurrenceInvalid);
    }
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      final reminder = todoNormalizeReminder(before['reminder']);
      if (reminder == null) return null;
      final next = Map<String, dynamic>.of(before);
      next['reminder'] = <String, dynamic>{...reminder, 'occurrence': occurrence};
      return <TodoTask>[...tasks.sublist(0, idx), next, ...tasks.sublist(idx + 1)];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        // ⚠️ 「任务不存在」与「任务存在但未配置提醒」在 fn 里返回同一种 null
        //   → 读一次以区分（读失败如实失败）。
        final state = await store.loadState();
        if (TodoStore.isReadError(state.state)) {
          return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
        }
        final exists = state.tasks.any((TodoTask t) => t['id'] == taskId);
        return CommandOutcome.failOf(
            exists ? _errReminderNotConfigured : CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>)
        .firstWhere((TodoTask t) => t['id'] == taskId, orElse: () => <String, dynamic>{});
    return CommandOutcome.okOf(<String, dynamic>{'task': updated, 'plan': planOf(updated)});
  }

  /// 只动提醒两字段（不改截止 / 不 bump revision 的公共路径）。
  Future<CommandOutcome> _patchReminderFields(
    String taskId,
    Map<String, dynamic> fields,
  ) async {
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      final sanitized = Map<String, dynamic>.of(fields)
        ..remove('deadlineRevision')
        ..remove('ledger');
      final next = todoEditTask(before, sanitized);
      next['deadlineRevision'] = todoNormalizeDeadlineRevision(before['deadlineRevision']);
      final nextList = List<TodoTask>.of(tasks);
      nextList[idx] = next;
      return nextList;
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>)
        .firstWhere((TodoTask t) => t['id'] == taskId, orElse: () => <String, dynamic>{});
    return CommandOutcome.okOf(<String, dynamic>{'task': updated, 'plan': planOf(updated)});
  }
}

/// 原因码：`dueTime` 形状不合法（非 'HH:mm' 两段两位）。
const String _errDueTimeInvalid = 'due_time_invalid';

/// 原因码：提醒配置形状不合法（集外 mode / offset / customAt）。
const String _errReminderInvalid = 'reminder_invalid';

/// 原因码：overlap 消歧值不是 1 / 2。
const String _errOccurrenceInvalid = 'occurrence_invalid';

/// 原因码：任务存在但提醒未配置（消歧无处可写）。
const String _errReminderNotConfigured = 'reminder_not_configured';

/// 原因码：目标已完成（幂等拒绝：不重写、不再生，PRO-AC-53/55）。
const String errAlreadyDone = 'already_done';

/// 存储层 reason → 命令层原因码（稳定码表，两入口同因）。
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
