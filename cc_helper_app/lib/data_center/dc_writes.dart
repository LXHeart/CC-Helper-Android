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
    show errHabitDayChanged, errHabitAmountChanged, errHabitNameEmpty, errHabitNameMultiline, errHabitNameTooLong;
import '../agent/commands/notes_commands.dart'
    show
        errNoteBodyEmpty,
        errNoteBodyTooLong,
        errNoteSummaryEmpty,
        errNoteSummaryTooLong,
        errNoteTagDuplicate,
        errNoteTagInvalid,
        kNoteBodyMaxCodePoints,
        kNoteTitleMaxCodePoints,
        errNoteTitleTooLong,
        errNoteTooManyTags;
import '../agent/commands/schedule_commands.dart'
    show
        errScheduleEndBeforeStart,
        errScheduleEndDateRequired,
        errScheduleEndTimeWithoutStart,
        errScheduleLocationTooLong,
        errScheduleNoteTooLong,
        errScheduleReminderInvalid,
        errScheduleRepeatInvalid,
        errScheduleStartDateInvalid,
        errScheduleTimeInvalid,
        errScheduleTitleEmpty,
        errScheduleTitleTooLong;
import '../agent/commands/todo_commands.dart'
    show errAlreadyDone, errUndoWindowExpired, TodoCommands;
import '../agent/daily_ritual.dart'
    show
        errRitualItemChanged,
        errRitualItemInvalid,
        errRitualTooManyItems,
        errRitualUnavailable;
import '../agent/domain_models.dart';
import '../core_logic/ritual/daily_ritual_logic.dart' show kRitualTopPickCount;
import '../storage/envelope.dart' show kNoteMaxTags;
import 'data_center_models.dart';

// ── 原因码 → 可读文案（两入口同因；字面对齐对话工具） ──────────────────────

/// 撤销超窗的用户提示（聊天置灰与数据中心失败结果共用）。
///
/// 已完成待办详情页不提供编辑入口，因此只陈述撤销不可用，不承诺不可达操作
///（AUDIT-09）。
const String todoUndoExpiredCopy = '已超时，无法撤销这条已完成待办。';

/// 笔记域原因码 → 文案。
///
/// ⚠️ **字面与 `lib/agent/tools/notes_tools.dart` 的 `reasonText` 逐条一致**
///   （AUX-AC-31；改动需同步两个文件）。
///
/// `maxTags`：超限文案里的标签个数上限（PA-0B-gap Q2：默认 [kNoteMaxTags]，
/// 界面链调用时传设置值——与命令层校验同值，文案不落后于校验；不出该码的
/// 路径（删除 / 改名）走默认，无害）。
String notesReasonText(String code, {int maxTags = kNoteMaxTags}) {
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
      return '正文最多 $kNoteBodyMaxCodePoints 字（追加后整篇也算），这条没有写入。';
    case errNoteTitleTooLong:
      return '标题最多 $kNoteTitleMaxCodePoints 个字，这条没有写入。';
    case errNoteTagDuplicate:
      return '已经有同名标签，请换一个名称。';
    case errNoteTagInvalid:
      return '标签要是 1 到 10 个字，不能有换行，也不能重名。';
    case errNoteTooManyTags:
      return '每条笔记最多 $maxTags 个标签。';
    case errNoteSummaryEmpty:
      return '附件摘要不能是空的。';
    case errNoteSummaryTooLong:
      return '附件摘要最多 2000 字，这条没有写入。';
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
    case errHabitDayChanged:
      return '日期已变化，本次未写入。请核对今天的日期后重试。';
    case errHabitAmountChanged:
      return '请在习惯详情的日历中核对累计用量后再清除。';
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

/// 日程域原因码 → 文案。
///
/// ⚠️ **字面与 `lib/agent/tools/schedule_tools.dart` 的 `reasonText` 逐条一致**
///   （AUX-AC-31；改动需同步两个文件）。
String scheduleReasonText(String code) {
  switch (code) {
    case CommandOutcome.reasonNotFound:
      return '没找到这场日程，可能已经被删了。';
    case CommandOutcome.reasonReadFailed:
      return '日程数据读不出来，这次没有改动任何数据。';
    case CommandOutcome.reasonSaveFailed:
      return '日程没能写进去，可以再试一次。';
    case CommandOutcome.reasonInvalidInput:
      return '这场日程缺了要改的内容，至少要给一项。';
    case errScheduleTitleEmpty:
      return '标题不能是空的。';
    case errScheduleTitleTooLong:
      return '标题最多 50 个字，这场没记上。';
    case errScheduleStartDateInvalid:
      return '开始日期要写成真实日期（YYYY-MM-DD，或者说今天 / 明天 / 后天 / 周几）。';
    case errScheduleTimeInvalid:
      return '时刻要写成 HH:mm（24 小时制），比如 09:30 或 15:00。';
    case errScheduleEndBeforeStart:
      return '结束不能早于开始；只给结束时刻时也要给结束日期。';
    case errScheduleEndTimeWithoutStart:
      return '只给了结束时刻、没给开始时刻：先补一个开始时刻；'
          '只记全天的话，结束时刻也不用给。';
    case errScheduleEndDateRequired:
      return '取消重复后这场就是单场日程，有结束时刻就要配结束日期：'
          '先补一个结束日期，或把结束时刻清掉再取消重复。';
    case errScheduleLocationTooLong:
      return '地点最多 100 个字，这场没记上。';
    case errScheduleNoteTooLong:
      return '备注最多 200 个字，这场没记上。';
    case errScheduleRepeatInvalid:
      return '重复只能是不重复 / 每天 / 每周 / 每月 / 每年。';
    case errScheduleReminderInvalid:
      return '提醒设置不对：提前档要选一个档位，自定义提醒要有日期和时刻。';
    default:
      return '这场没能记上（$code）。';
  }
}

/// todo 域原因码 → 文案（命令层通用码 + L1 校验码 + 仪式确认动作码；
/// 与聊天路径同因同码表）。
///
/// ⚠️ 仪式的三个原因码也走这里（评审 M2）：对话晨间卡与今日规划页的同一次
///   失败必须给同一句人类文案，**不把内部码展示给用户**。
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
    case errUndoWindowExpired:
      // ⚠️ AD-032 / B08-3：撤销硬窗口的超窗文案（15 秒，AD-034 修订；与聊天侧同口径）。
      return todoUndoExpiredCopy;
    case 'todo_not_done':
      return '这条待办本来就没完成，不用取消。';
    // ⚠️ 仪式确认的三个原因码（评审 M2）：与今日规划页同文案；对话与页面
    //   两条路都经本函数，不把 `ritual_*` 内部码展示给用户。
    case errRitualUnavailable:
      return '这条现在改不了（写入通道不可用），没有改动。';
    case errRitualItemInvalid:
      return '这条现在不适合这个操作（比如没有到期日），没有改动。';
    case errRitualItemChanged:
      return '选中的待办已经被完成或删除，草稿还在；重读后可以再保存。';
    case errRitualTooManyItems:
      return '一次最多 $kRitualTopPickCount 件，这次没有写入。';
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
  bool deviceSleep = false,
}) {
  switch (module) {
    case DataCenterModule.expiry:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>['将删除物品「$name」，它的到期提醒一并停止。', '删除后可在底部提示消失前撤销。'],
        confirmLabel: '删除这件物品',
      );
    case DataCenterModule.ledger:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除记账「$name」，相关统计将随之更新。',
          '只删这一笔，其他记账不受影响。',
          '删除后可在底部提示消失前撤销。',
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
          '删除后可在底部提示消失前撤销。',
        ],
        confirmLabel: '删除这条待办',
      );
    case DataCenterModule.weight:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除体重记录「$name」，相关统计将随之更新。',
          '只删这一条，其他记录与体重设置不受影响。',
          '删除后可在底部提示消失前撤销。',
        ],
        confirmLabel: '删除这条体重记录',
      );
    case DataCenterModule.notes:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>['将删除笔记「$name」。', '笔记没有回收站。', '删除后可在底部提示消失前撤销。'],
        confirmLabel: '删除这条笔记',
      );
    case DataCenterModule.habits:
      // ⚠️ 范围 = 该习惯及其全部打卡记录（HABIT-AC-05；不只删今天）。
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除习惯「$name」及其全部打卡记录（$checkinCount 条）。',
          '撤销时会一并恢复打卡历史。',
          '删除后可在底部提示消失前撤销。',
        ],
        confirmLabel: '删除这个习惯',
      );
    case DataCenterModule.schedule:
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除日程「$name」，它的提醒安排一并取消。',
          '关联的待办不会一起删；其他日程不受影响。',
          '删除后可在底部提示消失前撤销。',
        ],
        confirmLabel: '删除这场日程',
      );
    case DataCenterModule.sleep:
      if (deviceSleep) {
        return DeleteConfirmCopy(
          title: '在本机隐藏「$name」？',
          scopeLines: <String>[
            '这条记录将从本机睡眠记录和统计中移除，之后同步会跳过它。',
            'Health Connect 和来源应用中的记录不变。',
            '可在底部提示消失前撤销。',
          ],
          confirmLabel: '仅在本机隐藏',
        );
      }
      return DeleteConfirmCopy(
        title: '删除「$name」？',
        scopeLines: <String>[
          '将删除睡眠记录「$name」，相关统计将随之更新。',
          '只删这一条，其他记录不受影响。',
          '删除后可在底部提示消失前撤销。',
        ],
        confirmLabel: '删除这条睡眠记录',
      );
  }
}

// ── todo 完成 / 取消完成（统一走 TodoCommands；S2 移交裁量） ────────────────

/// 数据中心的 todo 完成 / 取消完成通道。
///
/// ⚠️ complete / uncomplete 都走 [TodoCommands]（与聊天路径同因失败
///   AUX-AC-31）；「取消完成」= **只回退本条**（不动已生成的下一期、不增
///   提醒额度，AD-032 / C02-1）。⚠️ 批 10 收口：`undoComplete`（整体回滚含
///   下一期）已随 detail 页改线删除——该语义不再有数据中心入口；聊天工具面
///   的 `todo.undo` 留待文档波按 AD-032 修订时定夺。
class TodoDcWrites {
  /// 构造通道。
  TodoDcWrites(this._commands);

  final TodoCommands _commands;

  /// 完成（重复任务生成唯一一条下一期；已完成 → 幂等失败 `already_done`）。
  ///
  /// ⚠️ 已生成的下一期**不可经本通道回滚**（uncomplete 只回退本条；
  ///   AD-032「撤销只覆盖误点，不替代取消完成」）。
  Future<CommandOutcome> complete(String taskId) => _commands.complete(taskId);

  /// 取消完成（**AD-032 / C02-1**：只回退本条完成状态；不动已生成的下一期、
  /// 不增提醒额度；**15 秒硬窗口**（AD-034），超窗拒绝 `undo_window_expired`）。
  ///
  /// ⚠️ 详情页「取消完成」按钮经 module_detail_page 调本通道（改线已落，
  ///   文案与行为一致）；超窗失败文案与聊天侧 `todo.uncomplete` 同口径。
  Future<CommandOutcome> uncomplete(String taskId) =>
      _commands.uncomplete(taskId);

  /// 删除一条（数据中心手动删除；PRO-AC-41：确认在入口层，这里只执行）。
  Future<CommandOutcome> delete(String taskId) => _commands.delete(taskId);
}

/// 待办记录是否已完成。
bool todoRecordDone(TodoRecord record) => record.completedAt != null;
