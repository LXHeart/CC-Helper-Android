// ============================================================================
// core_logic/scheduled_task/next_scheduled_run.dart
//   —— P1-C 定时任务的「下次执行时间」纯函数（**读侧投影**）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 2（:104）、§4 测试行 2（:128）；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §3.2（触发规则 / 下次时间 :566-575；31 日按月末钳制 :573）、
//     §3.1（`nextRunAt` 是读侧投影、不另存多份 :559）、
//     §3.3（试运行 / 手动执行 :584-586）、§7（Cron 只读参考 :635）；
//     总则 :29（歧义阶梯：缺字段追问一次、多候选让用户选、**不猜值**）、
//     :33（`core_logic/` 纯 Dart、零 Flutter 依赖）。
//
// 【职责】只回答两个问题：**给定触发规则 + 给定瞬时 + 给定时区，下一次执行
//   在何时**（[nextScheduledRun]）；以及**一个时间窗内已经有多少个执行点**
//   （[scheduledRunsBetween]，步骤 6 的暂停错过回算——同一套展开，不是第二套
//   日历逻辑）。不读盘、不落库、不发通知、不调 LLM、不看任务状态（暂停与否是
//   引擎的判断，设计 :559 要求暂停时仍展示「暂停前算出的下次时间」）。
//   结果**永不落盘**：`ScheduledTaskRecord.toMap` 里没有 `nextRunAt`。
//
// 【算法】照 `devCronNext`（`lib/core_logic/kit/dev_tools.dart:1147`）「从今天
//   往后一天一天扫」的遍历思路**独立实现**（不 import 开发工具：Cron 解析器
//   留在开发工具内，设计 :575 / :635）：
//     · 先把「今天」交给注入的 [ScheduledTaskZone] 换算（时区只有一个出口）；
//     · 再按重复档展开候选**日期**（daily / weekly / monthly / yearly；
//       日期推进走待办的日历 helper `todoAddDaysIso` / `todoDaysInMonth`，
//       与时区 / DST 无关），每个候选日解析成瞬间，取**严格晚于 `nowMs`**
//       的第一个。
//   ⚠️ 严格 `>`（与 `devCronNext` 的 `if (utcMs <= from) continue` 同口径）：
//     恰好在执行点上算「已经过了」。所以引擎判到期时**不要**用 now 当起点，
//     要用**已消费水位**（`ScheduledTaskRecord.consumedThroughMs`，评审 C4 之前
//     用 `lastRunAt ?? createdAt`）当起点迭代，第一个执行点 ≤ now 即到期
//     （否则恰好那一秒的执行点会被跳过）。步骤 5 / 6 按此接线。
//
// 【各档展开口径】
//   · `none`（一次）：**每次调用只认「今天」**这一个执行点 —— 触发规则里没有
//     日期字段，「明天」是猜的，不猜（总则 :29）。今天的时刻已过 →
//     「无法计算 / `scheduled_task_next_run_no_future`」，**不挪到明天**。
//     ⚠️ 由此有两条后果，调用方必须知道：
//     ① 跨日后按新的「今天」重新投影（例如 6/16 08:00 会给出 6/16 09:00）——
//        「只执行一次」不是本函数能表达的，**必须由调用方收口**：按「创建日
//        本身的那一个执行点」（[scheduledTaskOncePointMs]）判——已消费水位不早于
//        该点 = 执行过；过了补发窗口仍未执行 = 已过期。**不能**按「有没有任意
//        一次 `lastRunAt`」判：手动执行也写 `lastRunAt`，到点前手动执行过的一次
//        性任务到点仍该执行（PA-2B 评审 C2 / C3）；
//     ② 这是设计的缺口：§3.2 :572-573 的触发规则只有 `time` / `weekday` /
//        `dayOfMonth`，**一次性任务表达不了未来日期**；命令层（步骤 7）应在
//        创建时追问 / 拒绝已经过去的时刻。**需产品确认**，见步骤交接说明。
//   · `daily`：今天 → 次日（跨月 / 跨年由日历推进，不受时区或 DST 影响）。
//   · `weekly`：`weekday` 1–7 **直接等于** `DateTime.weekday`（1 = 周一）。
//     ⚠️ 不要照抄 `devCronNext` 的 `dd.weekday % 7`：那是 cron 的
//     「0 = 周日」口径，照抄会整体错一天。
//   · `monthly`：`dayOfMonth` 超当月天数 → **钳到月末**（设计 :573：
//     31 日的任务在 2 月按 28 / 29 日算，4 月按 30 日算），**不挪下月**；
//     而且每次都按规则重算日号（不是「上次执行日 + 1 个月」）→ 不漂移：
//     1/31 → 2/28 → 3/31 → 4/30 → 5/31。
//   · `yearly`：`month` + `dayOfMonth`（步骤 1 的触发规则把 `month` 定为
//     yearly 必填，见 `scheduled_task.dart` 文件头的设计缺口说明）。该年
//     该月**没有这个日号**（实际只有 2/29 这一种）→ **跳过该年、找下一个
//     闰年**，不降级成 2/28（步骤 1 已把 2/29 定为合法规则；「1–31 按月末
//     钳制」那句按设计 :573 的上下文只作用于 monthly 的「31 日在 2 月」）。
//     闰年规则走 `todoDaysInMonth`（4 年一闰、百年不闰、四百年再闰）。
//   · 缺必填子字段（`weekly` 缺 `weekday`、`monthly` / `yearly` 缺
//     `dayOfMonth`、`yearly` 缺 `month`、任何档缺 `time`）→ 直接返回
//     「无法计算」，原因码**原样复用** `ScheduledTaskTrigger.errorCode`
//     （`scheduled_task.dart` 的 `scheduled_task_*_required`）——
//     追问一次、不猜值。
//
// 【DST / 时区】
//   · 墙钟 → 瞬间只经 [ScheduledTaskZone]；本文件给两个实现：
//     [FixedOffsetTaskZone]（无 DST，单测 / 确定性层用）与
//     [DeviceLocalTaskZone]（生产用：走设备本地时间，跟随系统时区与 DST）。
//   · 候选墙钟在该时区**不存在**（春季 DST gap）：那一天的这个执行点
//     不执行 —— 重复档跳过该日继续找下一个，`none` 报
//     [scheduledTaskNextRunWallClockMissing]。**不**静默归一到相邻时刻
//     （reminder_planner 对 gap 的口径是「挂起待确认」，这里没有交互，
//     只能如实说「那一次不存在」）。
//   · 墙钟出现两次（秋季 overlap）：由 zone 决定取哪一次
//     （[DeviceLocalTaskZone] 交给平台的本地时间换算，通常是较早的那次）。
//   · `zone` 与 `nowMs` 都是**必填注入**、没有隐默默认值（照 PA-2A 的
//     注入纪律）：本文件不取系统时钟、不读环境。
//
// 【给后续步骤】
//   · 步骤 5（执行引擎）：`zone` 用 `DeviceLocalTaskZone()`；判到期从任务的
//     已消费水位（`ScheduledTaskRecord.consumedThroughMs`）起迭代（见上
//     「严格 `>`」）；到点提醒的计划点仍走 `reminder_planner`，本函数只回答
//     「什么时候」。
//   · 步骤 6（错过回算）：已落地为 [scheduledRunsBetween]——同一套逐点迭代，
//     统计**一个时间窗内**的执行点（点数即 `missedCount`、最后一个点即
//     「补跑哪一次」）；恢复后从「下一个执行点」继续（本函数的严格 `>`）。
//   · 步骤 7（`query.dryRun`）：直接取 `.nextRunAt`；`.isComputable == false`
//     时把 `.reasonCode` 交给追问 / 提示层，**不要把 null 当 0 或当成今天**。
//   · 步骤 8（中心页）：按 `.nextRunAt` 排序；算不出来的行显示原因，
//     不显示「今天 00:00」这类猜出来的时间。
//
// 【分层】纯 Dart、零 Flutter 依赖；只 import `core_logic/` 内部两个模块，
//   不碰 storage / agent / notify（由本步测试的「纯 Dart 守卫」扫描源码钉住）。
// ============================================================================

import '../todo/todo.dart';
import 'scheduled_task.dart';

// ---------------------------------------------------------------------------
// 常量
// ---------------------------------------------------------------------------

/// 候选日期搜索的防御上限（候选**日期个数**，不是天数）。
///
/// 正常规则用不到：最多 2 个候选就命中（今天那一格被「严格晚于 now」淘汰
/// 时取下一个）；只有「注入的 zone 永远解析不出墙钟」这类异常才会触底。
/// 触底报 [scheduledTaskNextRunSearchExhausted] —— **不谎称「没有下次执行」**。
const int _maxCandidateDates = 1000;

/// `DateTime` 可表示范围的毫秒上界（±100,000,000 天）。
///
/// 折算墙钟前先挡一下，避免脏数据把换算函数打成异常（读侧不该因一个坏
/// 时间戳崩掉）。
const int _maxEpochMs = 8640000000000000;

/// 「无法计算」原因码：`repeat` 不在五档闭集内。
///
/// 落盘解码已把集外重复档判损坏（`ScheduledTaskTrigger.decode`）；只有
/// **直接构造**的触发规则可能带到这层 —— 仍不猜，如实说算不出来。
const String scheduledTaskNextRunRepeatInvalid =
    'scheduled_task_next_run_repeat_invalid';

/// 「无法计算」原因码：`time` 有值但不是严格 `HH:mm`（同上，只可能来自直接构造）。
const String scheduledTaskNextRunTimeInvalid =
    'scheduled_task_next_run_time_invalid';

/// 「无法计算」原因码：注入的 zone 给不出合法日期（返回空串或非法日期）。
const String scheduledTaskNextRunZoneInvalid =
    'scheduled_task_next_run_zone_invalid';

/// 「无法计算」原因码：触发规则完整，但**已经没有未来执行点**。
///
/// 目前只有一种来源：一次性任务（`none`）今天的时刻已过（见文件头）。
const String scheduledTaskNextRunNoFuture =
    'scheduled_task_next_run_no_future';

/// 「无法计算」原因码：一次性任务的那一个墙钟在该时区**不存在**（DST gap）。
const String scheduledTaskNextRunWallClockMissing =
    'scheduled_task_next_run_wall_clock_missing';

/// 「无法计算」原因码：候选日期搜索触到防御上限 [_maxCandidateDates]。
const String scheduledTaskNextRunSearchExhausted =
    'scheduled_task_next_run_search_exhausted';

// ---------------------------------------------------------------------------
// 一、时区出口（墙钟 ↔ 瞬间；受控注入）
// ---------------------------------------------------------------------------

/// 定时任务的时区出口：墙钟 ↔ 瞬间的**唯一**换算点。
///
/// 形态参照 `notify/reminder_planner.dart` 的 `ReminderZone`（纯函数层做受控
/// 注入），但 `core_logic` 不反向依赖 `notify`，故在此另立一个只含本函数
/// 需要两件事的窄接口；步骤 5 的引擎在两个接口之间做一次转接。
abstract class ScheduledTaskZone {
  /// 子类构造。
  const ScheduledTaskZone();

  /// 瞬间（epoch 毫秒）→ 该时区的本地日期 `YYYY-MM-DD`。
  ///
  /// 给不出（超出可表示范围 / 实现失败）→ 返回空串，由调用方按
  /// [scheduledTaskNextRunZoneInvalid] 处置，**不猜日期**。
  String localDateKey(int epochMs);

  /// 本地墙钟（`YYYY-MM-DD` + 严格 `HH:mm`）→ 瞬间（epoch 毫秒）。
  ///
  /// 该墙钟此时区**不存在**（DST gap）或输入非法 → null。
  int? resolveEpoch(String dateKey, String time);
}

/// **固定偏移时区**（无 DST：墙钟恒存在、从不歧义）。
///
/// 单测与确定性层用它（与 `reminder_planner.dart` 的 `FixedOffsetZone` 同形）；
/// 生产走 [DeviceLocalTaskZone]。
class FixedOffsetTaskZone extends ScheduledTaskZone {
  /// 构造固定偏移时区（[offsetMinutes] 正 = UTC 以东）。
  const FixedOffsetTaskZone({this.offsetMinutes = 8 * 60});

  /// 与 UTC 的偏移（分钟）。
  final int offsetMinutes;

  @override
  String localDateKey(int epochMs) {
    final shifted = epochMs + offsetMinutes * 60000;
    if (shifted.abs() > _maxEpochMs) return '';
    final wall = DateTime.fromMillisecondsSinceEpoch(shifted, isUtc: true);
    return todoFmtIso(wall.year, wall.month, wall.day);
  }

  @override
  int? resolveEpoch(String dateKey, String time) {
    if (!todoIsRealDate(dateKey)) return null;
    final hm = scheduledTaskNormalizeTime(time);
    if (hm == null) return null;
    final parts = todoParseIsoParts(dateKey)!;
    final seg = hm.split(':');
    final utc = DateTime.utc(
      parts['y']!,
      parts['m']!,
      parts['d']!,
      int.parse(seg[0]),
      int.parse(seg[1]),
    );
    return utc.millisecondsSinceEpoch - offsetMinutes * 60000;
  }
}

/// **设备本地时区**（生产用：跟随系统时区与 DST）。
class DeviceLocalTaskZone extends ScheduledTaskZone {
  /// 构建设备本地时区。
  const DeviceLocalTaskZone();

  @override
  String localDateKey(int epochMs) {
    if (epochMs.abs() > _maxEpochMs) return '';
    final local = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return todoFmtIso(local.year, local.month, local.day);
  }

  @override
  int? resolveEpoch(String dateKey, String time) {
    if (!todoIsRealDate(dateKey)) return null;
    final hm = scheduledTaskNormalizeTime(time);
    if (hm == null) return null;
    final parts = todoParseIsoParts(dateKey)!;
    final seg = hm.split(':');
    final year = parts['y']!;
    final month = parts['m']!;
    final day = parts['d']!;
    final hour = int.parse(seg[0]);
    final minute = int.parse(seg[1]);
    final local = DateTime(year, month, day, hour, minute);
    // ⚠️ DST gap 检测：不存在的本地墙钟会被平台归一到相邻时刻（如 02:30 → 03:30）
    //   → 回读字段与输入不一致 = 这个墙钟在本时区不存在。
    if (local.year != year ||
        local.month != month ||
        local.day != day ||
        local.hour != hour ||
        local.minute != minute) {
      return null;
    }
    return local.millisecondsSinceEpoch;
  }
}

// ---------------------------------------------------------------------------
// 二、结果
// ---------------------------------------------------------------------------

/// 「下次执行时间」的计算结果（读侧投影；**永不落盘**）。
///
/// 两种形态互斥：算得出（[nextRunAt] 非空、[reasonCode] 为 null）与算不出
/// （[nextRunAt] 为 null、[reasonCode] 非空）。**没有 0 值兜底**：
/// 「算不出」就是 null，不伪装成 1970 / 今天。
class NextScheduledRun {
  /// 算出了下次执行时间（[nextRunAt] = epoch 毫秒）。
  const NextScheduledRun.at(int this.nextRunAt) : reasonCode = null;

  /// 无法计算（[reasonCode] = 原因码：本文件 `scheduledTaskNextRun*` 常量，
  /// 或触发规则缺口 / 非法的 `scheduled_task_*` 校验错误码）。
  const NextScheduledRun.uncomputable(String this.reasonCode) : nextRunAt = null;

  /// 下次执行时间（epoch 毫秒）；算不出 = null。
  final int? nextRunAt;

  /// 算不出的原因码；算得出 = null。
  final String? reasonCode;

  /// 是否算出了下次执行时间。
  bool get isComputable => nextRunAt != null;

  /// 是否无法计算（此时 [reasonCode] 必非空）。
  bool get isUncomputable => reasonCode != null;

  @override
  bool operator ==(Object other) =>
      other is NextScheduledRun &&
      other.nextRunAt == nextRunAt &&
      other.reasonCode == reasonCode;

  @override
  int get hashCode => Object.hash(nextRunAt, reasonCode);

  @override
  String toString() => isComputable
      ? 'NextScheduledRun.at($nextRunAt)'
      : 'NextScheduledRun.uncomputable($reasonCode)';
}

// ---------------------------------------------------------------------------
// 三、纯函数
// ---------------------------------------------------------------------------

/// 按触发规则算**下一次执行时间**（epoch 毫秒；严格晚于 [nowMs]）。
///
/// · [trigger]：定时任务的触发规则（`ScheduledTaskTrigger`）；
/// · [nowMs]：当前瞬间（注入，本函数不取时钟）；
/// · [zone]：墙钟 ↔ 瞬间的唯一换算出口（注入；单测用
///   [FixedOffsetTaskZone]，生产用 [DeviceLocalTaskZone]）。
///
/// 返回 [NextScheduledRun]：算得出 → `.nextRunAt`（毫秒）；算不出 →
/// `.nextRunAt == null` 且 `.reasonCode` 说明原因（缺口、非法、无未来执行点、
/// 墙钟不存在、搜索触底）。**不猜值**：缺 `weekday` / `dayOfMonth` / `month` /
/// `time` 一律返回无法计算，原因码原样复用 `ScheduledTaskTrigger.errorCode`。
///
/// 口径详见文件头；重复档的展开与边界（31 日钳制、2/29 找闰年、
/// `weekday` 1 = 周一）都在那里逐条写明。
NextScheduledRun nextScheduledRun({
  required ScheduledTaskTrigger trigger,
  required int nowMs,
  required ScheduledTaskZone zone,
}) {
  if (!scheduledTaskRepeats.contains(trigger.repeat)) {
    return const NextScheduledRun.uncomputable(
      scheduledTaskNextRunRepeatInvalid,
    );
  }
  final triggerProblem = trigger.errorCode;
  if (triggerProblem != null) {
    // 缺口 / 跨字段不合法：原样报原因，**不猜值**（总则 :29）。
    return NextScheduledRun.uncomputable(triggerProblem);
  }
  final time = scheduledTaskNormalizeTime(trigger.time);
  if (time == null) {
    return const NextScheduledRun.uncomputable(
      scheduledTaskNextRunTimeInvalid,
    );
  }
  final todayKey = _localTodayKey(zone, nowMs);
  if (todayKey == null) {
    return const NextScheduledRun.uncomputable(scheduledTaskNextRunZoneInvalid);
  }

  // 一次性任务：只有今天这一个执行点（设计缺口，见文件头）。
  if (trigger.repeat == scheduledTaskRepeatNone) {
    final epoch = zone.resolveEpoch(todayKey, time);
    if (epoch == null) {
      return const NextScheduledRun.uncomputable(
        scheduledTaskNextRunWallClockMissing,
      );
    }
    if (epoch <= nowMs) {
      return const NextScheduledRun.uncomputable(
        scheduledTaskNextRunNoFuture,
      );
    }
    return NextScheduledRun.at(epoch);
  }

  var attempts = 0;
  for (final dateKey in _candidateDates(trigger, todayKey)) {
    if (attempts >= _maxCandidateDates) {
      return const NextScheduledRun.uncomputable(
        scheduledTaskNextRunSearchExhausted,
      );
    }
    attempts++;
    final epoch = zone.resolveEpoch(dateKey, time);
    if (epoch == null) continue; // 墙钟不存在（DST gap）→ 该日的执行点不存在
    if (epoch > nowMs) return NextScheduledRun.at(epoch);
  }
  return const NextScheduledRun.uncomputable(scheduledTaskNextRunNoFuture);
}

/// 一次性（`repeat == none`）任务的**唯一执行点**（epoch 毫秒）。
///
/// 触发规则没有日期字段（设计缺口，见文件头），一次性任务只有「[createdAtMs]
/// 所在本地日的 [trigger] 时刻」这一个执行点——与 [scheduledRunsBetween] 的
/// `none` 分支同一口径（那边 `anchorMs` 传创建时刻）。
///
/// · 不是一次性任务 / 触发规则有缺口或非法 / 时区给不出日期 → null
///   （**不猜**另一个点）；
/// · 该墙钟在 [zone] 不存在（DST gap）→ null（那一次不存在）。
///
/// 引擎与读侧（中心页 / 今日页 / 对话工具）判「一次性任务执行过没有」都以这个
/// 点为准，不以「有没有任意一次 `lastRunAt`（含手动执行）」为准
/// （PA-2B 评审 C2 / C3）。
int? scheduledTaskOncePointMs({
  required ScheduledTaskTrigger trigger,
  required int createdAtMs,
  required ScheduledTaskZone zone,
}) {
  if (trigger.repeat != scheduledTaskRepeatNone) return null;
  if (trigger.errorCode != null) return null;
  final time = scheduledTaskNormalizeTime(trigger.time);
  if (time == null) return null;
  final dayKey = zone.localDateKey(createdAtMs);
  if (!todoIsRealDate(dayKey)) return null;
  return zone.resolveEpoch(dayKey, time);
}

// ---------------------------------------------------------------------------
// 四、时间窗内的执行点统计（PA-2B 步骤 6：暂停期间错过回算）
// ---------------------------------------------------------------------------

/// 一个时间窗内执行点的统计上限（**防御上限**，不是业务上限）。
///
/// 正常规则用不到：暂停几天 / 几周最多几十个点。只有「时间窗起点被脏数据
/// 拉到 1970 前后 + 按天重复」这类异常样本才可能触底；触底时**保留已数到的
/// 点数**并置 [ScheduledRunWindow.truncated]（不把「数不完」谎称「没有错过」）。
const int kScheduledTaskRunWindowLimit = 100000;

/// 时间窗内执行点的统计结果（**纯数据**；由 [scheduledRunsBetween] 产出）。
///
/// 两种形态互斥：数得出来（[reasonCode] 为 null）与数不出来（[reasonCode]
/// 说明原因，此时 [count] 恒 0）。**没有 0 值兜底**。
class ScheduledRunWindow {
  /// 数得出来：`count` 个执行点（`firstRunAt` / `lastRunAt` 为窗口内最早 /
  /// 最晚的一个；没有执行点时为 null）。
  const ScheduledRunWindow.at({
    required this.count,
    this.firstRunAt,
    this.lastRunAt,
    this.truncated = false,
  }) : reasonCode = null;

  /// 数不出来（触发规则缺口 / 非法 / 时区给不出日期）。
  const ScheduledRunWindow.uncomputable(String this.reasonCode)
    : count = 0,
      firstRunAt = null,
      lastRunAt = null,
      truncated = false;

  /// 窗口内执行点个数。
  final int count;

  /// 窗口内最早的执行点（epoch 毫秒）；没有 = null。
  final int? firstRunAt;

  /// 窗口内最晚的执行点（epoch 毫秒；**补跑的目标点**）；没有 = null。
  final int? lastRunAt;

  /// 是否触到 [kScheduledTaskRunWindowLimit]（`count` 是已数到的下限）。
  final bool truncated;

  /// 数不出来的原因码；数得出来 = null。
  final String? reasonCode;

  /// 是否数得出来。
  bool get isComputable => reasonCode == null;

  /// 是否数不出来。
  bool get isUncomputable => reasonCode != null;

  @override
  String toString() => isComputable
      ? 'ScheduledRunWindow(count=$count, first=$firstRunAt, '
            'last=$lastRunAt, truncated=$truncated)'
      : 'ScheduledRunWindow.uncomputable($reasonCode)';
}

/// 统计 `(afterMs, untilMs]` 区间内的执行点（**纯函数**；不碰存储与时钟）。
///
/// 口径与 [nextScheduledRun] **同一套展开**（同一个「严格晚于」、同一个
/// 月末钳制 / 闰年 / 缺口规则），只是把「第一个」换成「区间内全部」——
/// 暂停期间每到一个执行点就算一次（设计 §3.5 :602），不为计数另写第二套
/// 日历逻辑。
///
/// · `untilMs <= afterMs` → 0 个点（数得出来）；
/// · 重复档（daily / weekly / monthly / yearly）：从 [afterMs] 起逐点向后
///   迭代，只要 `point <= untilMs` 就计数；该墙钟不存在的日子（DST gap）
///   由 [nextScheduledRun] 跳过，不计入；
/// · 一次性（`none`）：触发规则没有日期字段，唯一执行点 = **[anchorMs]
///   所在本地日的那个时刻**（`anchorMs` 传 `createdAt`；设计缺口见文件头），
///   落在区间内记 1 个、否则 0 个。⚠️ 不按「每一天的今天」重复计数；
/// · 缺必填子字段 / 触发规则非法 → 返回「数不出来」，原因码原样复用
///   [ScheduledTaskTrigger.errorCode] / 本文件的非法原因码（不猜）。
ScheduledRunWindow scheduledRunsBetween({
  required ScheduledTaskTrigger trigger,
  required int anchorMs,
  required int afterMs,
  required int untilMs,
  required ScheduledTaskZone zone,
}) {
  if (!scheduledTaskRepeats.contains(trigger.repeat)) {
    return const ScheduledRunWindow.uncomputable(
      scheduledTaskNextRunRepeatInvalid,
    );
  }
  final triggerProblem = trigger.errorCode;
  if (triggerProblem != null) {
    return ScheduledRunWindow.uncomputable(triggerProblem);
  }
  final time = scheduledTaskNormalizeTime(trigger.time);
  if (time == null) {
    return const ScheduledRunWindow.uncomputable(
      scheduledTaskNextRunTimeInvalid,
    );
  }
  if (untilMs <= afterMs) {
    return const ScheduledRunWindow.at(count: 0);
  }

  // 一次性任务：唯一执行点在 [anchorMs] 的本地日（不按每一天重投影）。
  if (trigger.repeat == scheduledTaskRepeatNone) {
    final dayKey = zone.localDateKey(anchorMs);
    if (!todoIsRealDate(dayKey)) {
      return const ScheduledRunWindow.uncomputable(
        scheduledTaskNextRunZoneInvalid,
      );
    }
    final point = zone.resolveEpoch(dayKey, time);
    if (point == null) {
      // 那一个墙钟在该时区不存在 → 没有执行点（不是「数不出来」）。
      return const ScheduledRunWindow.at(count: 0);
    }
    if (point > afterMs && point <= untilMs) {
      return ScheduledRunWindow.at(
        count: 1,
        firstRunAt: point,
        lastRunAt: point,
      );
    }
    return const ScheduledRunWindow.at(count: 0);
  }

  var cursor = afterMs;
  var count = 0;
  int? first;
  int? last;
  var truncated = false;
  for (var i = 0; i < kScheduledTaskRunWindowLimit; i++) {
    final next = nextScheduledRun(
      trigger: trigger,
      nowMs: cursor,
      zone: zone,
    );
    if (!next.isComputable) {
      // 数不出下一个点 = 这次统计不完整 → 如实报「数不出来」，不拿半截点数
      // 冒充完整计数（重复档正常不会走到这里：缺口 / 非法在循环前已挡下，
      // DST gap 由 `nextScheduledRun` 内部跳过）。
      return ScheduledRunWindow.uncomputable(next.reasonCode!);
    }
    final point = next.nextRunAt!;
    if (point > untilMs) break;
    count++;
    first ??= point;
    last = point;
    cursor = point;
    if (count >= kScheduledTaskRunWindowLimit) truncated = true;
  }
  return ScheduledRunWindow.at(
    count: count,
    firstRunAt: first,
    lastRunAt: last,
    truncated: truncated,
  );
}

// ---------------------------------------------------------------------------
// 五、内部实现
// ---------------------------------------------------------------------------

/// 注入的 zone 给出的「今天」（规范成 `YYYY-MM-DD`）；非法 → null。
String? _localTodayKey(ScheduledTaskZone zone, int nowMs) {
  final raw = zone.localDateKey(nowMs);
  if (!todoIsRealDate(raw)) return null;
  final parts = todoParseIsoParts(raw)!;
  return todoFmtIso(parts['y']!, parts['m']!, parts['d']!);
}

/// 按重复档展开候选**日期**（不设上限：调用方按 [_maxCandidateDates] 收口）。
///
/// 每个分支都从「今天」这一格开始逐个往后推：候选日 ≤ 今天的那个（今天）
/// 由调用方按「严格晚于 now」自然淘汰。
Iterable<String> _candidateDates(
  ScheduledTaskTrigger trigger,
  String todayKey,
) sync* {
  final parts = todoParseIsoParts(todayKey)!;
  final y0 = parts['y']!;
  final m0 = parts['m']!;
  if (trigger.repeat == scheduledTaskRepeatDaily) {
    for (var k = 0; ; k++) {
      yield todoAddDaysIso(todayKey, k);
    }
  } else if (trigger.repeat == scheduledTaskRepeatWeekly) {
    // weekday 1–7 与 DateTime.weekday 同口径（1 = 周一）。
    // ⚠️ 不照抄 devCronNext 的 `weekday % 7`（那是 cron 的 0 = 周日）。
    final todayWeekday = DateTime.utc(y0, m0, parts['d']!).weekday;
    final delta = (trigger.weekday! - todayWeekday) % 7;
    for (var k = delta; ; k += 7) {
      yield todoAddDaysIso(todayKey, k);
    }
  } else if (trigger.repeat == scheduledTaskRepeatMonthly) {
    final dom = trigger.dayOfMonth!;
    for (var k = 0; ; k++) {
      final total = y0 * 12 + (m0 - 1) + k;
      final year = total ~/ 12;
      final month = total % 12 + 1;
      final lastDay = todoDaysInMonth(year, month);
      // 超当月天数 → 钳到月末（设计 §3.2 :573），**不挪下月**。
      yield todoFmtIso(year, month, dom <= lastDay ? dom : lastDay);
    }
  } else if (trigger.repeat == scheduledTaskRepeatYearly) {
    final month = trigger.month!;
    final dom = trigger.dayOfMonth!;
    for (var k = 0; ; k++) {
      final year = y0 + k;
      // 该年该月没有这个日号（实际只有 2/29）→ 跳该年，找下一个闰年，
      // 不降级成 2/28（见文件头的 yearly 口径）。
      if (dom > todoDaysInMonth(year, month)) continue;
      yield todoFmtIso(year, month, dom);
    }
  } else {
    yield todayKey;
  }
}
