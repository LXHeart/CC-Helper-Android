// ============================================================================
// notify/reminder_planner.dart —— todo 提醒的**确定性计算层**（纯函数；批 9 S1）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.3（权威表示 / 基础点
//       派生顺序）、§3.1（分层总览第 1 层）、§3.7（DST 状态机的纯函数侧）
//       + docs/android/requirements/batch9-draft/01-analyst-requirements.md
//         §15.1（已答规则）/ §16.1 PRO-AC-16~22 / 45~50 / 63~72（确定性层断言）
//
// 【定位】
//   `(task, settings, zone, now) -> ReminderPlan` 的**唯一**计算入口：
//   基础点、顺延目标、D（截止）、[S,E) 分钟槽、有效窗判定全部在这里算一遍，
//   S4 的 ReminderCommander / PublishGate / RecoveryReconciler **只消费本层结果**，
//   不另算第二套数字（同源口径，PRO-AC-16/18/45/63/64 的确定性层）。
//
// 【纪律】
//   · **纯函数、受控时钟注入**：`now` 由调用方传入（毫秒）；本文件不自取时钟、
//     不碰存储、不发通知、零 Flutter 依赖；
//   · **派生顺序钉死**（§2.3 / PRO-AC-45/72）：先解析截止墙钟（gap/overlap 检测）
//     → 再做日历回退（1d/7d）或实际时长回退（10m/1h）→ 派生出的提醒墙钟
//     **再次**过 gap/overlap 检测（不静默归一化）；
//   · **zone 抽象**：墙钟 → 瞬间的解析只经 [ReminderZone]。本片提供
//     [FixedOffsetZone]（无 DST、恒有效）供单测与确定性层使用；
//     真实 IANA tzdata 的 gap/overlap 解析属 S4（DST 细节，§3.7）——
//     本层的 `gap` / `ambiguous` 分支即其挂起入口（timeNeedsConfirmation）。
//   · **零额度语义**：本层只算「计划点 / 有效窗」，不写账、不消费、不排程
//     （generation / consumed 归 S4 的账与门）。
// ============================================================================

import '../core_logic/todo/todo.dart';
import 'dnd_window.dart';

// ---------------------------------------------------------------------------
// 输入形状（全部不可变值对象；字段与 todo v2 信封同构，§2.2）
// ---------------------------------------------------------------------------

/// 参与规划的一条待办（**已解析形态**：调用方从任务 Map 提取，本层不重读库）。
class ReminderTaskSpec {
  /// 构造待办规格。
  const ReminderTaskSpec({
    this.dueDate,
    this.dueTime,
    this.reminder,
    this.occurrence,
  });

  /// 截止日期（`YYYY-MM-DD`；null / 非法 = 无截止 → 无提醒）。
  final String? dueDate;

  /// 截止时刻（`HH:mm`；null = **仅日期任务**，≠ 当日 00:00 截止，§2.2）。
  final String? dueTime;

  /// 提醒配置；**null = 未配置**（迁移记录）→ 永不规划（零追发，AD-029②）。
  final ReminderConfigSpec? reminder;

  /// overlap 消歧选择（1 = 第一次 / 2 = 第二次；null = 未选 → 挂起，U22）。
  final int? occurrence;
}

/// 提醒配置规格（工程设计 §2.2 `ReminderConfig` 的纯值形态）。
class ReminderConfigSpec {
  /// 构造提醒配置。
  const ReminderConfigSpec({
    required this.mode,
    this.offset,
    this.customDateKey,
    this.customTime,
    this.sound = 'inherit',
  });

  /// 模式（[todoReminderModes] 闭集之一）。
  final String mode;

  /// 显式提前量（`10m` / `1h` / `1d` / `7d`；仅 mode = offset 时有意义）。
  final String? offset;

  /// 自定义实际日期（`YYYY-MM-DD`；仅 mode = custom 时有意义）。
  final String? customDateKey;

  /// 自定义实际时刻（`HH:mm`；仅 mode = custom 时有意义）。
  final String? customTime;

  /// 声音覆盖（`inherit` / `silent` / `sound`；本层不消费，透传给通知面）。
  final String sound;
}

/// 全局提醒设置（设置页 todo 提醒行；设置层解析后传入）。
class ReminderGlobalSettings {
  /// 构造全局设置。
  const ReminderGlobalSettings({
    this.defaultLead = '1d',
    this.dndEnabled = true,
    this.dndStartMinute = kDefaultDndStartMinute,
    this.dndEndMinute = kDefaultDndEndMinute,
  });

  /// 有时刻任务的**全局默认提前量**（AD-018「默认提前 1 天」；集外收敛 1d）。
  final String defaultLead;

  /// 免打扰开关（应用内判定，U10）。
  final bool dndEnabled;

  /// 免打扰开始（自 00:00 起分钟数；默认 22:00）。
  final int dndStartMinute;

  /// 免打扰结束（自 00:00 起分钟数；默认 08:00）。
  final int dndEndMinute;
}

// ---------------------------------------------------------------------------
// zone 抽象（墙钟 ↔ 瞬间；gap / overlap 检测入口）
// ---------------------------------------------------------------------------

/// 墙钟解析结果（§3.7 状态机：valid / gap / ambiguous 三态，不猜第四种）。
sealed class ReminderWallClock {
  /// 构造墙钟解析结果。
  const ReminderWallClock();
}

/// 有效墙钟（已选定唯一瞬间）。
class ReminderWallClockValid extends ReminderWallClock {
  /// 构造有效墙钟。
  const ReminderWallClockValid({
    required this.epochMs,
    required this.offsetMinutes,
  });

  /// 该墙钟对应的瞬间（epoch 毫秒）。
  final int epochMs;

  /// 与 UTC 的偏移（分钟；正 = 东侧）。epoch + 偏移 = 墙钟（双存防漂移，§2.2）。
  final int offsetMinutes;
}

/// gap：该墙钟在本地**不存在**（春令时跳过的时段；PRO-AC-67）。
class ReminderWallClockGap extends ReminderWallClock {
  /// 构造 gap。
  const ReminderWallClockGap({required this.dateKey, required this.time});

  /// 原始墙钟日期。
  final String dateKey;

  /// 原始墙钟时刻。
  final String time;
}

/// overlap：该墙钟**出现两次**（秋令时重复时段；未消歧 → 挂起，PRO-AC-68）。
class ReminderWallClockAmbiguous extends ReminderWallClock {
  /// 构造 overlap（两个候选瞬间，按发生先后排列）。
  const ReminderWallClockAmbiguous({required this.candidates});

  /// 两次出现的**完整瞬间**（epoch + 各自偏移；`occurrence` 1 → 第一次，
  /// 2 → 第二次）。
  ///
  /// ⚠️ 候选必须是「**epoch + 偏移**」整体（不裸传偏移）—— 消歧产物直接就是
  ///   可排程的瞬间，zone 之外的代码**不做**第二次换算（单一换算出口）。
  final List<ReminderWallClockValid> candidates;
}

/// 时区抽象：墙钟 ↔ 瞬间的**唯一**出口（S4 接真实 tzdata；本片给确定性实现）。
abstract class ReminderZone {
  /// 构造时区抽象。
  const ReminderZone();

  /// 解析墙钟（日期 + `HH:mm` + 可选 overlap 消歧）。
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence});

  /// 把瞬间分解回**本地墙钟**（日期 + 当日分钟数；DND 判定用）。
  ({String dateKey, int minuteOfDay}) decompose(int epochMs);
}

/// **固定偏移 zone**（无 DST：墙钟恒有效、从不歧义）。
///
/// ⚠️ 单测与确定性层用它（PRO-AC-16~22 / 45 / 63/64 的非 DST 断言全部在此跑）；
///   真实 IANA 时区（含 gap / overlap）由 S4 的 tzdata 实现同一接口接入。
class FixedOffsetZone extends ReminderZone {
  /// 构造固定偏移 zone（[offsetMinutes] 正 = UTC 以东）。
  const FixedOffsetZone({this.offsetMinutes = 8 * 60});

  /// 与 UTC 的偏移（分钟）。
  final int offsetMinutes;

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    final parts = todoParseIsoParts(dateKey);
    final hm = todoNormalizeDueTime(time);
    if (parts == null || hm == null) {
      // ⚠️ 输入墙钟本身非法 = 不存在该墙钟（与 gap 同一处置，不猜）。
      return ReminderWallClockGap(dateKey: dateKey, time: time);
    }
    final seg = hm.split(':');
    final utcMs = DateTime.utc(
      parts['y']!,
      parts['m']!,
      parts['d']!,
      int.parse(seg[0]),
      int.parse(seg[1]),
    ).millisecondsSinceEpoch;
    return ReminderWallClockValid(
      epochMs: utcMs - offsetMinutes * 60000,
      offsetMinutes: offsetMinutes,
    );
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      epochMs + offsetMinutes * 60000,
      isUtc: true,
    );
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      dateKey: '${local.year}-${two(local.month)}-${two(local.day)}',
      minuteOfDay: local.hour * 60 + local.minute,
    );
  }
}

// ---------------------------------------------------------------------------
// 计划输出
// ---------------------------------------------------------------------------

/// 一条待办的提醒计划（本层**唯一**产出；S4 的账 / 门 / 桥只消费它）。
class ReminderPlan {
  /// 构造提醒计划。
  const ReminderPlan({
    required this.state,
    required this.mode,
    this.basePointEpoch,
    this.deadlineEpoch,
    this.windowStartEpoch,
    this.windowEndEpoch,
    this.deferredToEpoch,
    this.deferralReason,
    this.unresolvedReason,
    this.reminderWallClock,
  });

  /// 计划态（与提醒账状态闭集同词表，§2.2）：
  ///   · `none` —— 无提醒（reminder = null 未配置 / mode = off）；
  ///   · `unplanned` —— 基础点已过（**过点不排、不补发**，U9 / PRO-AC-21/47）；
  ///   · `scheduled` —— 基础点未来，可建立排程；
  ///   · `deferred` —— 基础点未来但落免打扰窗（**挂起不消费**，U10）；
  ///   · `timeNeedsConfirmation` —— 派生 / 截止墙钟 gap 或 overlap 未消歧
  ///     （仅该条挂起，U22 / PRO-AC-67~72）。
  final String state;

  /// 已解析的有效模式（`default` 已按全局设置展开；`none` 态为原值）。
  final String mode;

  /// 基础点（计划点；epoch 毫秒）。`none` / 挂起态可为 null。
  final int? basePointEpoch;

  /// 已解析截止 D（epoch 毫秒；仅日期任务 = **隐含截止 D 23:59**，U16）。
  final int? deadlineEpoch;

  /// 截止时模式的有效窗起点 **S**（其它模式 null —— [isPublishableAt] 用
  ///   严格 `now < D`）。
  final int? windowStartEpoch;

  /// 截止时模式的有效窗终点 **E = S + 180s**（[S,E) 分钟槽，AD-033 修订 AD-026①）。
  final int? windowEndEpoch;

  /// DND 顺延目标（随后 08:05；用户窗结束更晚 → 窗结束时刻，U18）。
  final int? deferredToEpoch;

  /// 顺延原因（`dnd`）。
  final String? deferralReason;

  /// 挂起原因（`gap` / `ambiguous` / `invalidInput`）。
  final String? unresolvedReason;

  /// 参与挂起判定的派生墙钟（排查用；`dateKey` + `HH:mm`）。
  final (String, String)? reminderWallClock;

  /// **有效窗判定**（发布门第 5 关的确定性核心；PRO-AC-63/64 的 [S,E) 与严格截止）。
  ///
  /// · 截止时模式：`S <= now < E`（已选 occurrence 的瞬间区间，不按字符串比较）；
  /// · 其它模式：`now < D`（严格截止，无固定宽限，PRO-AC-44/64）。
  /// · 本函数只回答「**时间窗**这一关」；存在性 / 版本 / 消费 / DND 归 S4 的门。
  bool isPublishableAt(int nowMs) {
    if (deadlineEpoch == null) return false;
    if (windowStartEpoch != null && windowEndEpoch != null) {
      return nowMs >= windowStartEpoch! && nowMs < windowEndEpoch!;
    }
    return nowMs < deadlineEpoch!;
  }
}

// ---------------------------------------------------------------------------
// 纯函数本体
// ---------------------------------------------------------------------------

/// 免打扰「顺延目标」的默认分钟（**08:05**；U18 / PRO-AC-16）。
const int kDndDeferredTargetMinute = 8 * 60 + 5;

/// 一天的分钟数（DND 判定用）。
const int kMinutesPerDay = 24 * 60;

/// 规划一条待办的提醒（**纯函数**；确定性层的唯一入口）。
///
/// ⚠️ **迁移记录零追发**：`reminder == null` → `none`（不产生排程 / 账）。
/// ⚠️ **过点不排**：基础点 `<= now` → `unplanned`（**顺延目标未到也救不了**，
///   PRO-AC-21/47）。
ReminderPlan planTodoReminder({
  required ReminderTaskSpec task,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
  required int nowMs,
}) {
  // ── ① 无提醒 / 显式关闭 → none（不排程、不建账）───────────────────────
  //   ⚠️ **迁移零追发语义（AD-029②）**：`reminder == null`（迁移 / 未配置的
  //     存量记录）→ none，迁移不赋予新提醒资格、不追发；**新建任务已由命令
  //     层写默认配置**（`TodoCommands.add` → kTodoNewTaskDefaultReminder，
  //     AD-018 / B04-1），不再落 null → 本分支只承接存量与显式 off。
  final config = task.reminder;
  if (config == null || config.mode == 'off') {
    return ReminderPlan(
      state: 'none',
      mode: config?.mode ?? 'off',
      reminderWallClock: null,
    );
  }

  // ── ② 截止缺失 → 无从谈起（提醒挂在截止上）───────────────────────────
  final dueDate = task.dueDate;
  if (!todoIsRealDate(dueDate)) {
    return ReminderPlan(
      state: 'none',
      mode: config.mode,
      unresolvedReason: 'invalidInput',
    );
  }
  final dueTime = todoNormalizeDueTime(task.dueTime);
  final isDateOnly = dueTime == null;

  // ── ③ 解析截止墙钟 D（**先**过 gap / overlap 检测，§2.3 派生顺序）──────
  //   仅日期任务：隐含截止 = **D 23:59**（显式偏移与有效窗共用这一墙钟，U16）。
  final deadlineWallKey = dueDate!;
  final deadlineWallTime = isDateOnly ? '23:59' : dueTime;
  final deadlineClock = zone.resolve(
    deadlineWallKey,
    deadlineWallTime,
    occurrence: task.occurrence,
  );
  final ReminderWallClockValid deadlineValid;
  if (deadlineClock is ReminderWallClockValid) {
    deadlineValid = deadlineClock;
  } else if (deadlineClock is ReminderWallClockGap) {
    return _suspended(config.mode, 'gap', (deadlineWallKey, deadlineWallTime));
  } else {
    // overlap 且未消歧（occurrence null / 越界）→ 挂起（PRO-AC-68）。
    final amb = deadlineClock as ReminderWallClockAmbiguous;
    final chosen = _pickCandidate(amb.candidates, task.occurrence);
    if (chosen == null) {
      return _suspended(config.mode, 'ambiguous', (
        deadlineWallKey,
        deadlineWallTime,
      ));
    }
    deadlineValid = chosen;
  }
  final deadlineEpoch = deadlineValid.epochMs;

  // ── ④ 已解析有效模式（`default` 在这里展开，编辑时按全局设置现算）──────
  final effectiveMode = _effectiveMode(config, isDateOnly, settings);

  // ── ⑤ 派生提醒墙钟（日历回退 / 实际时长回退），**再次**过 gap/overlap ──
  int? baseEpoch;
  String? baseDateKey;
  String? baseTime;
  if (effectiveMode == 'atDeadline') {
    baseEpoch = deadlineEpoch;
    final wall = zone.decompose(deadlineEpoch);
    baseDateKey = wall.dateKey;
    baseTime = deadlineWallTime;
  } else if (effectiveMode == 'custom') {
    final customDate = config.customDateKey;
    final customTime = todoNormalizeDueTime(config.customTime);
    if (customDate is! String ||
        !todoIsRealDate(customDate) ||
        customTime == null) {
      return _suspended(config.mode, 'invalidInput', null);
    }
    final derived = zone.resolve(
      customDate,
      customTime,
      occurrence: task.occurrence,
    );
    final picked = _acceptDerived(derived, task.occurrence);
    if (picked == null) {
      return _suspended(config.mode, _suspendReasonOf(derived), (
        customDate,
        customTime,
      ));
    }
    baseEpoch = picked;
    final wall = zone.decompose(picked);
    baseDateKey = wall.dateKey;
    baseTime = customTime;
  } else {
    // `offset`（含 default 展开后的提前量）：
    //   · `1d` / `7d` → **日历日回退**（按截止墙钟的 HH:mm，PRO-AC-46）；
    //   · `10m` / `1h` → **实际时长回退**（从已解析截止的瞬间减，PRO-AC-72）。
    final offset = _effectiveOffset(config.offset);
    final lead = offset ?? _normalizedDefaultLead(settings.defaultLead);
    final seg = deadlineWallTime.split(':');
    if (lead == '1d' || lead == '7d') {
      final days = lead == '1d' ? 1 : 7;
      // ⚠️ 日历日加减走 **UTC 日历**（`todoAddDaysIso`；不受夏令时影响）。
      final derivedKey = todoAddDaysIso(deadlineWallKey, -days);
      final derived = zone.resolve(
        derivedKey,
        deadlineWallTime,
        occurrence: task.occurrence,
      );
      final picked = _acceptDerived(derived, task.occurrence);
      if (picked == null) {
        return _suspended(config.mode, _suspendReasonOf(derived), (
          derivedKey,
          deadlineWallTime,
        ));
      }
      baseEpoch = picked;
      baseDateKey = derivedKey;
      baseTime = deadlineWallTime;
    } else {
      final minutes = lead == '10m' ? 10 : 60;
      baseEpoch = deadlineEpoch - minutes * 60000;
      final wall = zone.decompose(baseEpoch);
      baseDateKey = wall.dateKey;
      baseTime = '${seg[0]}:${seg[1]}';
    }
    // 日期-only + 显式偏移：基础点从**隐含截止 D 23:59** 回退
    //   （10m → D 23:49、1h → D 22:59、1d → (D-1) 23:59，PRO-AC-45）——
    //   上面统一按 deadlineWallTime 回退，无需特判（默认模式除外，见下）。
    if (config.mode == 'default' && isDateOnly) {
      // ⚠️ **默认模式不由 23:59 推导**：基础点 = **D-1 07:00**（AD-018 / U16）。
      final derivedKey = todoAddDaysIso(dueDate, -1);
      const derivedTime = '07:00';
      final derived = zone.resolve(
        derivedKey,
        derivedTime,
        occurrence: task.occurrence,
      );
      final picked = _acceptDerived(derived, task.occurrence);
      if (picked == null) {
        return _suspended(config.mode, _suspendReasonOf(derived), (
          derivedKey,
          derivedTime,
        ));
      }
      baseEpoch = picked;
      baseDateKey = derivedKey;
      baseTime = derivedTime;
    }
  }

  // ── ⑥ 基础点资格门（**过点不排**；顺延目标也救不了，PRO-AC-21/47）────
  //   ⚠️ 相等也算已过（零提前的排程不建立 —— 基础点「未来」才具资格，PRO-AC-18）。
  if (baseEpoch <= nowMs) {
    return ReminderPlan(
      state: 'unplanned',
      mode: config.mode,
      basePointEpoch: baseEpoch,
      deadlineEpoch: deadlineEpoch,
      windowStartEpoch: effectiveMode == 'atDeadline' ? deadlineEpoch : null,
      windowEndEpoch: effectiveMode == 'atDeadline'
          ? deadlineEpoch + kAtDeadlineSlotMs
          : null,
      reminderWallClock: (baseDateKey, baseTime),
    );
  }

  // ── ⑦ 截止时模式的有效窗 [S, E)（AD-033 修订 AD-026①：S = 截止，E = S + 180 秒）──
  final windowStart = effectiveMode == 'atDeadline' ? deadlineEpoch : null;
  final windowEnd = effectiveMode == 'atDeadline'
      ? deadlineEpoch + kAtDeadlineSlotMs
      : null;

  // ── ⑧ DND 判定（落窗 → deferred + 顺延目标；**挂起不消费**，U10）────────
  if (settings.dndEnabled) {
    final deferral = _dndDeferralTarget(
      baseEpoch: baseEpoch,
      settings: settings,
      zone: zone,
    );
    if (deferral != null) {
      return ReminderPlan(
        state: 'deferred',
        mode: config.mode,
        basePointEpoch: baseEpoch,
        deadlineEpoch: deadlineEpoch,
        windowStartEpoch: windowStart,
        windowEndEpoch: windowEnd,
        deferredToEpoch: deferral,
        deferralReason: 'dnd',
        reminderWallClock: (baseDateKey, baseTime),
      );
    }
  }

  return ReminderPlan(
    state: 'scheduled',
    mode: config.mode,
    basePointEpoch: baseEpoch,
    deadlineEpoch: deadlineEpoch,
    windowStartEpoch: windowStart,
    windowEndEpoch: windowEnd,
    reminderWallClock: (baseDateKey, baseTime),
  );
}

/// 截止时模式的分钟槽宽（**180 秒**；AD-033 修订 AD-026①，[S,E)）。
const int kAtDeadlineSlotMs = 180 * 1000;

/// 挂起结果（不排、不消费；仅该条挂起）。
ReminderPlan _suspended(String mode, String reason, (String, String)? wall) {
  return ReminderPlan(
    state: 'timeNeedsConfirmation',
    mode: mode,
    unresolvedReason: reason,
    reminderWallClock: wall,
  );
}

/// overlap 两个候选按 `occurrence` 取一次（1 → 第一次 / 2 → 第二次）。
///
/// 未选 / 越界 → null（**不暗用库默认**，PRO-AC-68）。
ReminderWallClockValid? _pickCandidate(
  List<ReminderWallClockValid> candidates,
  int? occurrence,
) {
  if (occurrence == 1 && candidates.isNotEmpty) return candidates.first;
  if (occurrence == 2 && candidates.isNotEmpty) return candidates.last;
  return null;
}

/// 派生墙钟的接受判定：valid → epoch；gap / 未消歧 overlap → null（挂起）。
int? _acceptDerived(ReminderWallClock clock, int? occurrence) {
  if (clock is ReminderWallClockValid) return clock.epochMs;
  if (clock is ReminderWallClockAmbiguous) {
    return _pickCandidate(clock.candidates, occurrence)?.epochMs;
  }
  return null;
}

/// 派生墙钟的挂起原因（gap / ambiguous）。
String _suspendReasonOf(ReminderWallClock clock) {
  if (clock is ReminderWallClockGap) return 'gap';
  if (clock is ReminderWallClockAmbiguous) return 'ambiguous';
  return 'invalidInput';
}

/// 已解析有效模式（`default` 展开；§2.3 / AD-018）：
///   · 仅日期任务 → **产品固定默认** D-1 07:00（在主流程特判，不经偏移推导）；
///   · 有时刻任务 → 全局默认提前量（集外收敛 `1d`）。
String _effectiveMode(
  ReminderConfigSpec config,
  bool isDateOnly,
  ReminderGlobalSettings settings,
) {
  if (config.mode != 'default') return config.mode;
  return isDateOnly ? 'default' : 'offset';
}

/// 显式提前量归一化（集外 → null = 不认识，不猜）。
String? _effectiveOffset(String? offset) =>
    todoReminderOffsets.contains(offset) ? offset : null;

/// 全局默认提前量归一化（集外收敛 `1d`；AD-018 产品默认）。
String _normalizedDefaultLead(String lead) =>
    todoReminderOffsets.contains(lead) ? lead : '1d';

/// DND 顺延目标（落窗返回目标瞬间；不落窗返回 null）。
///
/// ⚠️ **合取规则**（U18 / §3.2）：目标 = **随后 08:05**；若用户窗结束**晚于**
///   08:05（更严窗），目标 = **窗结束时刻** —— 「不可绕免打扰」与「顺延到
///   随后 08:05」同时成立。
/// ⚠️ 窗判定与目标日都按**本地墙钟**（zone 分解）；跨午夜窗
///   （22:00–08:00）与同日窗（如 01:00–09:00）都覆盖。
int? _dndDeferralTarget({
  required int baseEpoch,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
}) {
  final wall = zone.decompose(baseEpoch);
  final minute = wall.minuteOfDay;
  final start = settings.dndStartMinute;
  final end = settings.dndEndMinute;
  final inWindow = _inDndWindow(minute, start, end);
  if (!inWindow) return null;
  final targetMinute = end > kDndDeferredTargetMinute
      ? end
      : kDndDeferredTargetMinute;
  // 目标所在的**本地日**：
  //   · 同日窗（start < end）：含 base 的当天即是窗尾日；
  //   · 跨午夜窗（start > end）：base 在窗尾段（minute < end）→ 尾日 = 当天；
  //     base 在窗首段（minute >= start）→ 尾日 = **次日**。
  var targetDateKey = wall.dateKey;
  if (start > end && minute >= start) {
    final parts = todoParseIsoParts(wall.dateKey)!;
    targetDateKey = todoAddDaysIso(
      todoFmtIso(parts['y']!, parts['m']!, parts['d']!),
      1,
    );
  }
  String two(int v) => v.toString().padLeft(2, '0');
  final targetTime = '${two(targetMinute ~/ 60)}:${two(targetMinute % 60)}';
  final resolved = zone.resolve(targetDateKey, targetTime);
  if (resolved is ReminderWallClockValid) return resolved.epochMs;
  // ⚠️ 顺延目标墙钟本身 gap / 歧义（极端时区样本）→ 返回 0 语义不可用 →
  //   保守挂起交给调用方的窗判定（不猜一个假目标）。此处返回 null 会丢
  //   「在窗内」这一事实 → 改为返回 baseEpoch 兜底目标并在 S4 由门复核。
  if (resolved is ReminderWallClockGap ||
      resolved is ReminderWallClockAmbiguous) {
    return baseEpoch;
  }
  return null;
}

/// 免打扰窗判定（**跨午夜**覆盖；start == end 视为无窗）。
///
/// ⚠️ 半开区间 `[start, end)`：恰在 end 时刻**不算**在窗内。
bool _inDndWindow(int minute, int start, int end) {
  if (start == end) return false;
  if (start < end) return minute >= start && minute < end;
  return minute >= start || minute < end;
}

/// 任意瞬间是否落在免打扰窗内（**S4 门第 6 关复用**；批 9 增补的公开纯函数）。
///
/// ⚠️ 与规划期 DND 判定**同一份窗逻辑**（[planTodoReminder] 内部同函数），
///   不另算第二套数字（§2.3 同源口径）。发布门在**触发时**判 `now` 是否落窗，
///   落窗 → deferred + 顺延目标（U10 / PRO-AC-65）。
bool isWithinDndAt({
  required int atMs,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
}) {
  if (!settings.dndEnabled) return false;
  final wall = zone.decompose(atMs);
  return _inDndWindow(
    wall.minuteOfDay,
    settings.dndStartMinute,
    settings.dndEndMinute,
  );
}

/// 任意瞬间的免打扰**顺延目标**（不在窗内 → null；**S4 门第 6 关复用**）。
///
/// ⚠️ 合取规则与规划期一致（随后 08:05；更严窗结束更晚 → 窗结束时刻，U18）；
///   极端样本（目标墙钟 gap/歧义）回落 `atMs` 兜底目标，由门复核（不猜假目标）。
int? dndDeferralTargetAt({
  required int atMs,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
}) {
  return _dndDeferralTarget(baseEpoch: atMs, settings: settings, zone: zone);
}
