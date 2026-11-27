// ============================================================================
// data_center/dc_writes.dart —— 数据中心的**写通道**（批 9 · S3）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.4 / §7 S3
//       + docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （两入口同源；删除强确认文案写明对象；todo 手动删除 = Android 增量）
//       + docs/design/design-spec.md §2.5 / §4.3~§4.4
//
// 【纪律】
//   · 写一律走**命令层 / 既有仓储**（§2.4）：todo/notes/habits 经
//     `lib/agent/commands/*`；expiry/ledger/weight 沿既有 `Persisted*Repository`
//     （§2.4「沿用既有 repositories，不重写」）—— 本文件**不开第二条落库路径**；
//   · **原因码 → 文案的字面与对话工具同一码表**（AUX-AC-31 两入口同因）：
//     notes/habits 对齐 `notes_tools.dart` / `habit_tools.dart` 的 `reasonText`，
//     改一处必须同步另一处（两文件互指注释登记）；
//   · **删除强确认文案 = 对象名 / 范围**，不泛「确定」（design-spec §2.5）；
//   · todo 的数据中心手动删除是 **Android 本地入口增量**（U13 / AD-019）：
//     只删这一条并连带取消其提醒；**不扩聊天单删**（TOOL-AC-23 边界不变）。
// ============================================================================

import '../agent/commands/command_outcome.dart';
import '../agent/commands/habit_commands.dart'
    show errHabitNameEmpty, errHabitNameMultiline, errHabitNameTooLong;
import '../agent/commands/notes_commands.dart'
    show errNoteBodyEmpty, errNoteBodyTooLong, errNoteTitleTooLong;
import '../agent/commands/todo_commands.dart' show errAlreadyDone, TodoCommands;
import '../agent/domain_models.dart';
import '../core_logic/core/core.dart';
import '../core_logic/todo/todo.dart';
import '../storage/storage_service.dart' show TodoStore;
import 'data_center_models.dart';

// ── 原因码 → 可读文案（两入口同因；字面对齐对话工具） ──────────────────────

/// 笔记域原因码 → 文案。
///
/// ⚠️ **字面与 `lib/agent/tools/notes_tools.dart` 的 `reasonText` 逐条一致**
///   （AUX-AC-31；改动需同步两个文件）。
String notesReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '没找到这条笔记，可能已经被删了。';
    case CommandOutcome.reasonReadFailed:
      return '笔记数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '笔记没能写进去，可以再试一次。';
    case CommandOutcome.reasonInvalidInput:
      return '这条笔记缺了要改的内容，标题或正文至少要给一个。';
    case errNoteBodyEmpty:
      return '正文不能是空的。';
    case errNoteBodyTooLong:
      return '正文最多 5000 字（追加后整篇也算），这条没有写入。';
    case errNoteTitleTooLong:
      return '标题最多 50 个字，这条没有写入。';
    default:
      return '这条没能记上（$code）。';
  }
}

/// 习惯域原因码 → 文案。
///
/// ⚠️ **字面与 `lib/agent/tools/habit_tools.dart` 的 `reasonText` 逐条一致**
///   （AUX-AC-31；改动需同步两个文件）。
String habitsReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '没找到这个习惯，可能已经被删了。';
    case CommandOutcome.reasonReadFailed:
      return '习惯数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '习惯数据没能写进去，可以再试一次。';
    case CommandOutcome.reasonInvalidInput:
      return '这条请求缺了必要内容。';
    case errHabitNameEmpty:
      return '习惯名称不能是空的。';
    case errHabitNameMultiline:
      return '习惯名称要一行写完，不能带换行。';
    case errHabitNameTooLong:
      return '习惯名称最多 30 个字，这条没有写入。';
    default:
      return '这条没能记上（$code）。';
  }
}

/// todo 域原因码 → 文案（命令层通用码 + L1 校验码；与聊天路径同因同码表）。
String todoReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '没找到这条待办，可能已经被删了。';
    case CommandOutcome.reasonReadFailed:
      return '待办数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '待办没能写进去，可以再试一次。';
    case CommandOutcome.reasonInvalidInput:
      return '这条待办缺了必要内容。';
    case errAlreadyDone:
      return '这条待办已经是完成状态。';
    case 'title_empty':
      return '标题不能是空的。';
    case 'title_too_long':
      return '标题最多 50 个字，这条没有写入。';
    case 'date_invalid':
      return '到期日期的格式不对（要 YYYY-MM-DD）。';
    case 'repeat_need_due':
      return '重复的待办要先有到期日期。';
    case 'due_time_invalid':
      return '截止时刻的格式不对（要 HH:mm）。';
    case 'reminder_invalid':
      return '提醒配置没被认出来，没有写入。';
    default:
      return '这条没能记上（$code）。';
  }
}

// ── 删除强确认文案（对象名 / 范围；不泛「确定」，design-spec §2.5） ─────────

/// 删除强确认的文案包。
class DeleteConfirmCopy {
  /// 构造文案包。
  const DeleteConfirmCopy({
    required this.title,
    required this.scopeLines,
    required this.confirmLabel,
  });

  /// 对话框标题（含对象名）。
  final String title;

  /// 范围正文（逐行：删什么 / 不动什么 / 不可撤销）。
  final List<String> scopeLines;

  /// 危险按钮文案（**写明对象**）。
  final String confirmLabel;
}

/// 按模块组装删除强确认文案。
///
/// [name] = 列表 / 详情用的展示名（账目是「支出 · ¥35.00」这类摘要，
/// 笔记是派生标题）；[checkinCount] = 习惯的全部打卡条数（范围如实）。
DeleteConfirmCopy deleteConfirmCopyOf(
  DataCenterModule module, {
  required String name,
  int checkinCount = 0,
}) {
  switch (module) {
    case DataCenterModule.expiry:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除物品「$name」，它的到期提醒一并停止。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这件物品',
      );
    case DataCenterModule.ledger:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除记账「$name」，相关统计将随之更新。',
          '只删这一笔，其他记账不受影响。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这笔记账',
      );
    case DataCenterModule.todo:
      // ⚠️ 数据中心手动删除是 Android 增量（U13 / PRO-AC-41）：范围文案写明
      //   「只删这一条 + 提醒取消」，不顺带删下一期 / 历史；聊天单删不扩。
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除待办「$name」，它的提醒安排一并取消。',
          '不影响其他待办；重复任务生成的下一期与历史记录不会被删除。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这条待办',
      );
    case DataCenterModule.weight:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除体重记录「$name」，相关统计将随之更新。',
          '只删这一条，其他记录与体重设置不受影响。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这条体重记录',
      );
    case DataCenterModule.notes:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除笔记「$name」。',
          '笔记删除后没有回收站，找不回来。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这条笔记',
      );
    case DataCenterModule.habits:
      // ⚠️ 范围 = 该习惯及其全部打卡记录（HABIT-AC-05；不只删今天）。
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除习惯「$name」及其全部打卡记录（$checkinCount 条）。',
          '打卡历史无法恢复；其他习惯不受影响。',
          '此操作不可撤销。',
        ],
        confirmLabel: '删除这个习惯',
      );
  }
}

// ── todo 完成 / 撤销（统一走 TodoCommands；S2 移交裁量） ────────────────────

/// 数据中心的 todo 完成 / 撤销通道。
///
/// ⚠️ complete / undo 都走 [TodoCommands]（与聊天路径同因失败 AUX-AC-31）；
///   完成重复任务时记录生成的下一期 id，撤销时一并回滚 —— 聊天入口完成的
///   重复任务，按 L1 的确定性规则**反查**下一期（同 `PersistedTodoRepository`
///   的既有纪律：标题 / 来源 repeat / 到期日顺推 / 未完成）。
class TodoDcWrites {
  /// 构造通道。
  TodoDcWrites(this._commands);

  final TodoCommands _commands;

  /// 本通道完成的「原任务 id → 生成下一期 id」。
  final Map<String, String> _generatedBy = <String, String>{};

  /// 完成（重复任务生成唯一一条下一期；已完成 → 幂等失败 `already_done`）。
  Future<CommandOutcome> complete(String taskId) async {
    final outcome = await _commands.complete(taskId);
    if (outcome.ok) {
      final data = outcome.data;
      if (data is Map) {
        final generatedId = data['generatedId'];
        if (generatedId is String && generatedId.isNotEmpty) {
          _generatedBy[taskId] = generatedId;
        }
      }
    }
    return outcome;
  }

  /// 撤销完成（整体回滚，含已生成的下一期）。
  Future<CommandOutcome> undoComplete(String taskId) async {
    final generatedId = _generatedBy.remove(taskId) ?? await _reverseFindGenerated(taskId);
    return _commands.undoComplete(taskId, generatedId: generatedId);
  }

  /// 删除一条（数据中心手动删除；PRO-AC-41：确认在入口层，这里只执行）。
  Future<CommandOutcome> delete(String taskId) => _commands.delete(taskId);

  /// 确定性反查「本条完成时生成的下一期」。
  ///
  /// ⚠️ 生成规则：标题 / 备注同源、来源 = `repeat`、到期日 = 原到期日顺推、
  ///   未完成 —— 按同一规则反查（重启后仍成立；与聊天入口的撤销等价）。
  Future<String?> _reverseFindGenerated(String taskId) async {
    final state = await _commands.store.loadState();
    if (TodoStore.isReadError(state.state)) return null;
    TodoTask? origin;
    for (final task in state.tasks) {
      if (task['id'] == taskId) {
        origin = task;
        break;
      }
    }
    if (origin == null) return null;
    final today = _todayIso();
    final due = todoNextDue(origin['dueISO'], origin['repeat'], today);
    if (due.isEmpty) return null;
    final title = origin['title'];
    for (final task in state.tasks) {
      if (task['id'] == taskId) continue;
      if (task['source'] != 'repeat') continue;
      if (task['title'] != title) continue;
      if (task['dueISO'] != due) continue;
      if (task['done'] == true) continue;
      return task['id'] as String?;
    }
    return null;
  }
}

/// 设备本地今天（`YYYY-MM-DD`）。
String _todayIso() {
  final now = coreToday();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year.toString().padLeft(4, '0')}-'
      '${two(now.month)}-${two(now.day)}';
}

/// 待办记录是否已完成。
bool todoRecordDone(TodoRecord record) => record.completedAt != null;
