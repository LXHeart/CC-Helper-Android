// ============================================================================
// agent/commands/habit_commands.dart —— 习惯域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】create / rename / checkIn / uncheckToday / delete（连带打卡）
//
// 【校验与唯一性（§2.1 / §15.2 候选口径，验收分层 HABIT-AC-13/14）】
//   · 名称：trim 后 1~30 Unicode 码点、**单行**（含换行拒绝）；超限不截断偷存；
//   · 同名可存在（不同 id）；操作歧义由入口先选对象；
//   · **打卡只许今天**：today = **提交时**设备本地日（`coreNow` 在队列临界区内
//     取 → 「23:59 发起、跨日提交」自然重核，不补昨日也不静默改今天，
//     HABIT-AC-11 候选口径）；过去 / 未来一律拒绝（HABIT-AC-03）；
//   · `(habitId, dateKey)` 唯一：**队列内重读 + 存在性检查**（§2.1）；2026-12-06
//     方向 C 复审修复起，整段读改写另包跨引擎 `rawStore.transaction`（小组件
//     headless 每次广播起新引擎，防两个引擎并发读改写互相覆盖丢打卡）；
//     重复打卡幂等（如实 `already_checked`）；
//   · 删除习惯**连带全部打卡**在同一提交内原子完成（两数组同信封，§2.1）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../storage/envelope.dart';
import '../../storage/storage_service.dart';
import 'command_outcome.dart';

/// 习惯名的码点上限（trim 后；HABIT-AC-14 候选）。
const int kHabitNameMaxCodePoints = 30;

/// 习惯域命令层（唯一落库入口；经 [HabitsStore] 的串行写队列）。
class HabitsCommands {
  /// 构造习惯命令层。
  HabitsCommands(this.store);

  /// 习惯存储层。
  final HabitsStore store;

  /// 新建习惯（创建本地日 = **提交时设备本地日**，冻结不漂移 HABIT-AC-10/12）。
  Future<CommandOutcome> create({required String name}) async {
    final failure = validateHabitName(name);
    if (failure != null) return CommandOutcome.failOf(failure);
    final now = coreNow().millisecondsSinceEpoch;
    final today = habitTodayKey();
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final habit = Habit(
        id: 'h$now-n${_habitSeq++}',
        name: name.trim(),
        createdAtLocalDay: today,
      );
      return (habits: <Habit>[...habits, habit], checkins: checkins);
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['habits']! as List<Habit>).last;
    return CommandOutcome.okOf(<String, dynamic>{'habit': created.toMap()});
  }

  /// 改名（id / 创建日不变；校验同新建）。
  Future<CommandOutcome> rename(String habitId, {required String name}) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final failure = validateHabitName(name);
    if (failure != null) return CommandOutcome.failOf(failure);
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final idx = habits.indexWhere((Habit h) => h.id == habitId);
      if (idx < 0) return null;
      final before = habits[idx];
      final renamed = Habit(
        id: before.id,
        name: name.trim(),
        createdAtLocalDay: before.createdAtLocalDay,
      );
      return (
        habits: <Habit>[
          ...habits.sublist(0, idx),
          renamed,
          ...habits.sublist(idx + 1),
        ],
        checkins: checkins,
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['habits']! as List<Habit>).firstWhere(
      (Habit h) => h.id == habitId,
      orElse: () => _emptyHabit,
    );
    return CommandOutcome.okOf(<String, dynamic>{'habit': updated.toMap()});
  }

  /// 今日打卡（**只打今天**；`(habitId, dateKey)` 唯一 → 幂等）。
  ///
  /// ⚠️ today 在**队列临界区内**现取（提交时设备本地日；跨日提交重核，
  ///   HABIT-AC-11）：fn 内调用 [habitTodayKey]。
  Future<CommandOutcome> checkIn(String habitId) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var alreadyChecked = false;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      if (!habits.any((Habit h) => h.id == habitId)) return null;
      final today = habitTodayKey();
      final exists = checkins.any(
        (CheckIn c) => c.habitId == habitId && c.dateKey == today,
      );
      if (exists) {
        alreadyChecked = true;
        return (habits: habits, checkins: checkins);
      } // (no-op return; keep identity)
      final checkin = CheckIn(
        habitId: habitId,
        dateKey: today,
        updatedAt: coreNow().millisecondsSinceEpoch,
      );
      return (habits: habits, checkins: <CheckIn>[...checkins, checkin]);
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'habitId': habitId,
      'alreadyChecked': alreadyChecked,
    });
  }

  /// 撤销**今天**的打卡（重复撤销幂等；未打如实说明；过去 / 未来不能撤，§15.2）。
  Future<CommandOutcome> uncheckToday(String habitId) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var wasChecked = false;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      if (!habits.any((Habit h) => h.id == habitId)) return null;
      final today = habitTodayKey();
      final exists = checkins.any(
        (CheckIn c) => c.habitId == habitId && c.dateKey == today,
      );
      if (!exists) {
        return (habits: habits, checkins: checkins);
      }
      wasChecked = true;
      return (
        habits: habits,
        checkins: checkins
            .where((CheckIn c) => !(c.habitId == habitId && c.dateKey == today))
            .toList(),
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'habitId': habitId,
      'wasChecked': wasChecked,
    });
  }

  /// 删除习惯（**连带全部打卡**在同一提交内；强确认在入口层，HABIT-AC-05）。
  Future<CommandOutcome> delete(String habitId) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var removedCheckins = 0;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final idx = habits.indexWhere((Habit h) => h.id == habitId);
      if (idx < 0) return null;
      removedCheckins = checkins
          .where((CheckIn c) => c.habitId == habitId)
          .length;
      return (
        habits: <Habit>[...habits.sublist(0, idx), ...habits.sublist(idx + 1)],
        checkins: checkins.where((CheckIn c) => c.habitId != habitId).toList(),
      );
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'deletedId': habitId,
      'removedCheckins': removedCheckins,
    });
  }
}

/// 「今天」（= **提交时**设备本地日 `YYYY-MM-DD`；唯一时间来源 [coreNow]）。
String habitTodayKey() {
  final d = coreNow();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// 习惯名校验（**新建 / 改名共用一份** → 两入口同因失败 AUX-AC-31）。
///
/// ⚠️ trim 后 1~30 码点、单行；超限 / 空白 / 多行 → 稳定原因码（不截断偷存）。
String? validateHabitName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return errHabitNameEmpty;
  if (trimmed.contains('\n') || trimmed.contains('\r')) {
    return errHabitNameMultiline;
  }
  if (trimmed.runes.length > kHabitNameMaxCodePoints) {
    return errHabitNameTooLong;
  }
  return null;
}

/// 同毫秒内建多条也不撞号的自增序号（只影响 id）。
int _habitSeq = 0;

/// 空习惯（`firstWhere` 的兜底形状）。
const Habit _emptyHabit = Habit(id: '', name: '', createdAtLocalDay: '');

/// 原因码：习惯名空白（HABIT-AC-14）。
const String errHabitNameEmpty = 'habit_name_empty';

/// 原因码：习惯名含换行（单行约束）。
const String errHabitNameMultiline = 'habit_name_multiline';

/// 原因码：习惯名超 30 码点（HABIT-AC-14）。
const String errHabitNameTooLong = 'habit_name_too_long';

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
