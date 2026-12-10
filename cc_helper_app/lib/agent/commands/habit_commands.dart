// ============================================================================
// agent/commands/habit_commands.dart —— 习惯域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】create / rename / checkIn / checkInOnDate / uncheckToday /
//          uncheckOnDate / delete（连带打卡）
//
// 【校验与唯一性（§2.1 / §15.2 候选口径，验收分层 HABIT-AC-13/14）】
//   · 名称：trim 后 1~30 Unicode 码点、**单行**（含换行拒绝）；超限不截断偷存；
//   · 同名可存在（不同 id）；操作歧义由入口先选对象；
//   · checkIn / uncheckToday 保持提交时设备本地日语义；历史日补记 / 撤销命令
//     则只允许创建日至今天，且在队列临界区核验真实日期、创建日与未来边界；
//   · `(habitId, dateKey)` 唯一：**队列内重读 + 存在性检查**（§2.1）；2026-12-06
//     方向 C 复审修复起，整段读改写另包跨引擎 `rawStore.transaction`（小组件
//     headless 每次广播起新引擎，防两个引擎并发读改写互相覆盖丢打卡）；
//     重复打卡幂等（如实 `already_checked`）；指定日无变化操作不写回。
//   · 删除习惯**连带全部打卡**在同一提交内原子完成（两数组同信封，§2.1）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/habit/habit.dart' as habit_fn;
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
  ///
  /// [kind] 仅供 P1-4 内置健康习惯（`water` / `exercise`）；用户自建习惯
  /// 不传（null）。同 kind 可存在多条时以第一条为准（不自动合并）。
  Future<CommandOutcome> create({required String name, String? kind}) async {
    final failure = validateHabitName(name);
    if (failure != null) return CommandOutcome.failOf(failure);
    final normKind = kind == 'water' || kind == 'exercise' ? kind : null;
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
        kind: normKind,
      );
      return (habits: <Habit>[...habits, habit], checkins: checkins);
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['habits']! as List<Habit>).last;
    return CommandOutcome.okOf(<String, dynamic>{'habit': created.toMap()});
  }

  /// 取内置健康习惯（按 [kind] 定位；没有 → 新建一个）。
  ///
  /// ⚠️ 定位只认 `kind`，不认名字 —— 用户改名后仍找得到；用户删了就重建
  ///   （重建后连续从新创建日算，旧打卡随删除已连带清掉，不虚增）。
  Future<(Habit?, String?)> ensureHealthHabit({
    required String kind,
    required String name,
  }) async {
    final state = await store.loadState();
    if (HabitsStore.isReadError(state.state)) {
      return (null, CommandOutcome.reasonReadFailed);
    }
    for (final habit in state.habits) {
      if (habit.kind == kind) return (habit, null);
    }
    final outcome = await create(name: name, kind: kind);
    if (!outcome.ok) return (null, outcome.reason);
    final map = (outcome.data! as Map<String, dynamic>)['habit']!
        as Map<String, dynamic>;
    return (
      Habit(
        id: map['id']! as String,
        name: map['name']! as String,
        createdAtLocalDay: map['createdAtLocalDay']! as String,
        kind: kind,
      ),
      null,
    );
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
        kind: before.kind,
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

  /// 今日**带量**打卡（P1-4；喝水 / 运动专用）。
  ///
  /// 与 [checkIn] 同一机制（只打今天、`(habitId, dateKey)` 唯一、连续天数
  /// 现算不变），区别是**量会累加**：同一天多次调用 → 当天同一条打卡的
  /// `amount` / `count` 累加（不是多建打卡）。
  /// [amount] / [count] 均为增量（≥ 0；null = 该维不记）；返回当天累计值。
  Future<CommandOutcome> checkInWithAmount(
    String habitId, {
    int? amount,
    int? count,
  }) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if ((amount != null && amount < 0) || (count != null && count < 0)) {
      return CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
    }
    var alreadyChecked = false;
    var totalAmount = 0;
    var totalCount = 0;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      if (!habits.any((Habit h) => h.id == habitId)) return null;
      final today = habitTodayKey();
      final idx = checkins.indexWhere(
        (CheckIn c) => c.habitId == habitId && c.dateKey == today,
      );
      final now = coreNow().millisecondsSinceEpoch;
      if (idx >= 0) {
        alreadyChecked = true;
        final old = checkins[idx];
        totalAmount = (old.amount ?? 0) + (amount ?? 0);
        totalCount = (old.count ?? 0) + (count ?? 0);
        final updated = CheckIn(
          habitId: habitId,
          dateKey: today,
          updatedAt: now,
          amount: totalAmount == 0 && old.amount == null && amount == null
              ? null
              : totalAmount,
          count: totalCount == 0 && old.count == null && count == null
              ? null
              : totalCount,
        );
        return (
          habits: habits,
          checkins: <CheckIn>[
            ...checkins.sublist(0, idx),
            updated,
            ...checkins.sublist(idx + 1),
          ],
        );
      }
      totalAmount = amount ?? 0;
      totalCount = count ?? 0;
      final checkin = CheckIn(
        habitId: habitId,
        dateKey: today,
        updatedAt: now,
        amount: amount,
        count: count,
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
      'totalAmount': totalAmount,
      'totalCount': totalCount,
    });
  }

  /// 按指定本地日补打卡（仅创建日至今天；重复操作幂等且不写盘）。
  ///
  /// 日期 / 创建日 / 未来边界和打卡存在性均在 [HabitsStore.mutate] 临界区内
  /// 检查，避免并发引擎基于旧快照覆盖。
  Future<CommandOutcome> checkInOnDate(String habitId, String dateKey) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var alreadyChecked = false;
    String? validationFailure;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final index = habits.indexWhere((Habit h) => h.id == habitId);
      if (index < 0) return null;
      final habit = habits[index];
      final failure = _dateValidationFailure(dateKey, habit);
      if (failure != null) {
        validationFailure = failure;
        // HabitsStore 对 null 结果直接短路，不写盘也不发变更信号。
        return null;
      }
      if (checkins.any(
        (CheckIn c) => c.habitId == habitId && c.dateKey == dateKey,
      )) {
        alreadyChecked = true;
        // 幂等补卡使用同一短路，避免无变化写回。
        return null;
      }
      final checkin = CheckIn(
        habitId: habitId,
        dateKey: dateKey,
        updatedAt: coreNow().millisecondsSinceEpoch,
      );
      return (habits: habits, checkins: <CheckIn>[...checkins, checkin]);
    });
    if (validationFailure != null) {
      return CommandOutcome.failOf(validationFailure!);
    }
    if (alreadyChecked &&
        result['reason'] == 'notFound' &&
        result['ok'] != true) {
      // HabitsStore 将 mutate 回调返回 null 作为无写入短路，并以 notFound
      // 作为该短路结果；只有走到这里才确定命令执行过且幂等操作无变化。
      return CommandOutcome.okOf(<String, dynamic>{
        'habitId': habitId,
        'dateKey': dateKey,
        'alreadyChecked': true,
      });
    }
    if (alreadyChecked && result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'readFailed') {
        return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
      }
      if (reason == 'busy' || reason == 'saveFailed') {
        return CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
      }
    }
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'habitId': habitId,
      'dateKey': dateKey,
      'alreadyChecked': alreadyChecked,
    });
  }

  /// 撤销指定日期打卡（重复撤销幂等且不写盘；仅创建日至今天可操作）。
  Future<CommandOutcome> uncheckOnDate(String habitId, String dateKey) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var wasChecked = false;
    var habitFound = false;
    var noChange = false;
    String? validationFailure;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final index = habits.indexWhere((Habit h) => h.id == habitId);
      if (index < 0) return null;
      habitFound = true;
      final habit = habits[index];
      final failure = _dateValidationFailure(dateKey, habit);
      if (failure != null) {
        validationFailure = failure;
        // HabitsStore 对 null 结果直接短路，不写盘也不发变更信号。
        return null;
      }
      final exists = checkins.any(
        (CheckIn c) => c.habitId == habitId && c.dateKey == dateKey,
      );
      if (!exists) {
        noChange = true;
        // 幂等撤销也通过 null 短路避免写回。
        return null;
      }
      wasChecked = true;
      return (
        habits: habits,
        checkins: checkins
            .where((CheckIn c) => !(c.habitId == habitId && c.dateKey == dateKey))
            .toList(),
      );
    });
    if (validationFailure != null) {
      return CommandOutcome.failOf(validationFailure!);
    }
    if (!habitFound) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (noChange) {
      // noChange 仅在 mutate 回调实际执行且找到习惯后置位；此时 null 是预期的
      // 幂等短路结果，不表示习惯不存在，也没有发生读写错误。
      return CommandOutcome.okOf(<String, dynamic>{
        'habitId': habitId,
        'dateKey': dateKey,
        'wasChecked': false,
      });
    }
    if (result['ok'] != true) {
      if (result['reason'] == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      final reason = result['reason'] as String?;
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'habitId': habitId,
      'dateKey': dateKey,
      'wasChecked': wasChecked,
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

/// 校验按日期补记 / 撤销的日期窗口（命令临界区内调用）。
String? _dateValidationFailure(String dateKey, Habit habit) {
  if (!_isValidHabitDateKey(dateKey)) return errHabitInvalidDate;
  if (dateKey.compareTo(habitTodayKey()) > 0) return errHabitFutureDate;
  if (dateKey.compareTo(habit.createdAtLocalDay) < 0) {
    return errHabitBeforeCreation;
  }
  return null;
}

/// 检查严格格式且真实存在的本地日期键。
bool _isValidHabitDateKey(String dateKey) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateKey) &&
    habit_fn.habitDayOrdinal(dateKey) != null;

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

/// 原因码：指定日期不是合法的 YYYY-MM-DD 日历日。
const String errHabitInvalidDate = 'habit_invalid_date';

/// 原因码：指定日期晚于提交时的本地今天。
const String errHabitFutureDate = 'habit_future_date';

/// 原因码：指定日期早于习惯创建日。
const String errHabitBeforeCreation = 'habit_before_creation';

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
