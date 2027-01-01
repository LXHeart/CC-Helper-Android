// ============================================================================
// agent/commands/habit_commands.dart —— 习惯域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】create / rename / checkIn / checkInWithAmount / uncheckToday /
//          delete（连带打卡）
//
// 【校验与唯一性（§2.1 / §15.2 候选口径，验收分层 HABIT-AC-13/14）】
//   · 名称：trim 后 1~30 Unicode 码点、**单行**（含换行拒绝）；超限不截断偷存；
//   · 同名可存在（不同 id）；操作歧义由入口先选对象；
//   · checkIn / uncheckToday 校验发起日与实际提交日一致，日历可编辑创建日到今天的打卡；
//   · `(habitId, dateKey)` 唯一：**队列内重读 + 存在性检查**（§2.1）；2026-12-06
//     方向 C 复审修复起，整段读改写另包跨引擎 `rawStore.transaction`（小组件
//     headless 每次广播起新引擎，防两个引擎并发读改写互相覆盖丢打卡）；
//     重复打卡幂等（如实 `already_checked`）；指定日无变化操作不写回。
//   · 删除习惯**连带全部打卡**在同一提交内原子完成（两数组同信封，§2.1）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../storage/envelope.dart';
import '../../storage/storage_service.dart';
import 'command_outcome.dart';

/// 习惯名的码点上限（trim 后；HABIT-AC-14 候选）。
const int kHabitNameMaxCodePoints = 30;

/// 排队期间跨日，需用户重新确认。
const errHabitDayChanged = 'habit_day_changed';

/// 带量打卡只能在用户核对累计值后清除。
const errHabitAmountChanged = 'habit_amount_changed';

/// 当天累计喝水上限（毫升；超限拒绝，不落库）。
const int kWaterDayMaxMl = 10000;

/// 当天累计运动时长上限（分钟；超限拒绝，不落库）。
const int kExerciseDayMaxMinutes = 1440;

/// 当天累计运动次数上限（次）。
const int kExerciseDayMaxCount = 99;

/// 饮水累计超限。
const errWaterLimit = 'water_day_limit';

/// 运动累计超限。
const errExerciseLimit = 'exercise_day_limit';

/// 预览和写入使用同一份累计上限。写入时在串行事务内按最新记录复核。
String? habitAmountError(String? kind, int amount, int count) {
  if (kind == 'water' && amount > kWaterDayMaxMl) return errWaterLimit;
  if (kind == 'exercise' &&
      (amount > kExerciseDayMaxMinutes || count > kExerciseDayMaxCount)) {
    return errExerciseLimit;
  }
  return null;
}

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
  Future<CommandOutcome> create({
    required String name,
    String? kind,
    String? expectedDay,
  }) async {
    final failure = validateHabitName(name);
    if (failure != null) return CommandOutcome.failOf(failure);
    final normKind = kind == 'water' || kind == 'exercise' ? kind : null;
    Habit? existing;
    var dayChanged = false;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      final today = habitTodayKey();
      if (expectedDay != null && expectedDay != today) {
        dayChanged = true;
        return null;
      }
      if (normKind != null) {
        // 复用首条，保留历史重复项及关联打卡，避免未经确认合并不同记录。
        existing = habits.where((h) => h.kind == normKind).firstOrNull;
        if (existing != null) return null;
      }
      final now = coreNow().millisecondsSinceEpoch;
      final habit = Habit(
        id: 'h$now-n${_habitSeq++}',
        name: name.trim(),
        createdAtLocalDay: today,
        kind: normKind,
      );
      return (habits: <Habit>[...habits, habit], checkins: checkins);
    });
    if (dayChanged) return CommandOutcome.failOf(errHabitDayChanged);
    if (existing != null) {
      return CommandOutcome.okOf({'habit': existing!.toMap()});
    }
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
    String? expectedDay,
  }) async {
    final outcome = await create(
      name: name,
      kind: kind,
      expectedDay: expectedDay,
    );
    if (!outcome.ok) return (null, outcome.reason);
    final map =
        (outcome.data! as Map<String, dynamic>)['habit']!
            as Map<String, dynamic>;
    return (Habit.fromMap(map), null);
  }

  /// 在等待写队列之前冻结请求日期，拿到事务锁后重新核对。
  Future<Map<String, dynamic>> _mutateToday(
    String? expectedDay,
    ({List<Habit>? habits, List<CheckIn>? checkins})? Function(
      List<Habit> habits,
      List<CheckIn> checkins,
      String today,
    )
    change,
  ) async {
    final requested = expectedDay ?? habitTodayKey();
    var changed = false;
    final result = await store.mutate((habits, checkins) {
      final today = habitTodayKey();
      if (today != requested) {
        changed = true;
        return null;
      }
      return change(habits, checkins, today);
    });
    return changed ? {'ok': false, 'reason': errHabitDayChanged} : result;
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
        reminderMinute: before.reminderMinute,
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

  /// 在同一笔习惯写入中保留并发改名、打卡的结果。
  Future<CommandOutcome> setReminder(String habitId, int? minute) async {
    if (minute != null && Habit.readReminder(minute) == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
    }
    final result = await store.mutate((habits, checkins) {
      final index = habits.indexWhere((h) => h.id == habitId);
      if (index < 0) return null;
      final old = habits[index];
      final updated = [...habits];
      updated[index] = Habit(
        id: old.id,
        name: old.name,
        createdAtLocalDay: old.createdAtLocalDay,
        kind: old.kind,
        reminderMinute: minute,
      );
      return (habits: updated, checkins: checkins);
    });
    if (result['ok'] == true) return CommandOutcome.okOf({'habitId': habitId});
    final reason = result['reason'] as String?;
    return CommandOutcome.failOf(
      reason == 'notFound'
          ? CommandOutcome.reasonNotFound
          : _saveReasonOf(reason),
    );
  }

  /// 今日打卡（**只打今天**；`(habitId, dateKey)` 唯一 → 幂等）。
  ///
  /// ⚠️ today 在**队列临界区内**现取（提交时设备本地日；跨日提交重核，
  ///   HABIT-AC-11）：fn 内调用 [habitTodayKey]。
  Future<CommandOutcome> checkIn(
    String habitId, {
    String? expectedDay,
    int? expectedMinute,
    String? expectedName,
  }) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var alreadyChecked = false;
    final result = await _mutateToday(expectedDay, (habits, checkins, today) {
      if (!habits.any(
        (h) =>
            h.id == habitId &&
            (expectedName == null || h.name == expectedName) &&
            (expectedMinute == null || h.reminderMinute == expectedMinute),
      )) {
        return null;
      }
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

  /// 在历史日历中切换指定日期的打卡。日期必须位于创建日到今天之间。
  /// 该入口只供详情页日历使用，聊天工具仍然只操作今天。
  Future<CommandOutcome> toggleDate(
    String habitId,
    String dateKey, {
    CheckIn? confirmed,
    String? expectedDay,
  }) async {
    if (habitId.isEmpty || !_isDateKey(dateKey)) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var checked = false;
    var amountChanged = false;
    var dayChanged = false;
    final result = await store.mutate((
      List<Habit> habits,
      List<CheckIn> checkins,
    ) {
      Habit? habit;
      for (final item in habits) {
        if (item.id == habitId) {
          habit = item;
          break;
        }
      }
      if (habit == null) return null;
      final today = habitTodayKey();
      if (expectedDay != null && today != expectedDay) {
        dayChanged = true;
        return null;
      }
      if (dateKey.compareTo(habit.createdAtLocalDay) < 0 ||
          dateKey.compareTo(today) > 0) {
        return null;
      }
      final previous = checkins
          .where((c) => c.habitId == habitId && c.dateKey == dateKey)
          .firstOrNull;
      if (confirmed != null ||
          previous?.amount != null ||
          previous?.count != null) {
        if (confirmed == null ||
            previous == null ||
            confirmed.habitId != habitId ||
            confirmed.dateKey != dateKey ||
            confirmed.updatedAt != previous.updatedAt ||
            confirmed.count != previous.count ||
            confirmed.amount != previous.amount) {
          amountChanged = true;
          return null;
        }
      }
      checked = previous == null;
      if (previous != null) {
        return (
          habits: habits,
          checkins: checkins
              .where(
                (CheckIn item) =>
                    !(item.habitId == habitId && item.dateKey == dateKey),
              )
              .toList(),
        );
      }
      return (
        habits: habits,
        checkins: <CheckIn>[
          ...checkins,
          CheckIn(
            habitId: habitId,
            dateKey: dateKey,
            updatedAt: coreNow().millisecondsSinceEpoch,
          ),
        ],
      );
    });
    if (dayChanged) return CommandOutcome.failOf(errHabitDayChanged);
    if (amountChanged) return CommandOutcome.failOf(errHabitAmountChanged);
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
      'checked': checked,
    });
  }

  /// 恢复刚清除的整条打卡。若用户已重新记录或换库，不覆盖新数据。
  Future<bool> restoreCheckIn(
    CheckIn original, {
    required bool Function() canRestore,
  }) async {
    final result = await store.mutate((habits, checkins) {
      if (!canRestore() ||
          !habits.any((h) => h.id == original.habitId) ||
          checkins.any(
            (c) =>
                c.habitId == original.habitId && c.dateKey == original.dateKey,
          )) {
        return null;
      }
      return (habits: habits, checkins: [...checkins, original]);
    });
    return result['ok'] == true;
  }

  /// 今日**带量**打卡（P1-4；喝水 / 运动专用）。
  ///
  /// 与 [checkIn] 同一机制（只打今天、`(habitId, dateKey)` 唯一、连续天数
  /// 现算不变），区别是**量会累加**：同一天多次调用 → 当天同一条打卡的
  /// `amount` / `count` 累加（不是多建打卡）。
  /// [amount] / [count] 均为增量（≥ 0；null = 该维不记）；返回当天累计值。
  Future<CommandOutcome> checkInWithAmount(
    String habitId, {
    String? expectedDay,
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
    String? failure;
    final result = await _mutateToday(expectedDay, (habits, checkins, today) {
      final habit = habits.where((h) => h.id == habitId).firstOrNull;
      if (habit == null) return null;
      final idx = checkins.indexWhere(
        (CheckIn c) => c.habitId == habitId && c.dateKey == today,
      );
      final old = idx >= 0 ? checkins[idx] : null;
      totalAmount = (old?.amount ?? 0) + (amount ?? 0);
      totalCount = (old?.count ?? 0) + (count ?? 0);
      failure = habitAmountError(habit.kind, totalAmount, totalCount);
      if (failure != null) return null;
      final now = coreNow().millisecondsSinceEpoch;
      if (old != null) {
        alreadyChecked = true;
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
      final checkin = CheckIn(
        habitId: habitId,
        dateKey: today,
        updatedAt: now,
        amount: amount,
        count: count,
      );
      return (habits: habits, checkins: <CheckIn>[...checkins, checkin]);
    });
    if (failure != null) return CommandOutcome.failOf(failure!);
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

  /// 撤销**今天**的打卡（重复撤销幂等；未打如实说明；过去 / 未来不能撤，§15.2）。
  Future<CommandOutcome> uncheckToday(
    String habitId, {
    String? expectedDay,
  }) async {
    if (habitId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    var wasChecked = false;
    var hasAmount = false;
    final result = await _mutateToday(expectedDay, (habits, checkins, today) {
      if (!habits.any((h) => h.id == habitId)) return null;
      final exists = checkins.any(
        (CheckIn c) => c.habitId == habitId && c.dateKey == today,
      );
      if (!exists) {
        return (habits: habits, checkins: checkins);
      }
      hasAmount = checkins.any(
        (c) =>
            c.habitId == habitId &&
            c.dateKey == today &&
            (c.amount != null || c.count != null),
      );
      if (hasAmount) return null;
      wasChecked = true;
      return (
        habits: habits,
        checkins: checkins
            .where((CheckIn c) => !(c.habitId == habitId && c.dateKey == today))
            .toList(),
      );
    });
    if (hasAmount) return CommandOutcome.failOf(errHabitAmountChanged);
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

bool _isDateKey(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed != null && parsed.toIso8601String().split('T').first == value;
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
    case errHabitDayChanged:
      return errHabitDayChanged;
    case 'readFailed':
      return CommandOutcome.reasonReadFailed;
    case 'saveFailed':
      return CommandOutcome.reasonSaveFailed;
    default:
      return CommandOutcome.reasonSaveFailed;
  }
}
