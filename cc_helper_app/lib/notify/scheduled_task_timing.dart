import '../core_logic/scheduled_task/next_scheduled_run.dart';
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../core_logic/todo/todo.dart' show todoAddDaysIso;

/// 一次到期检查对单条任务最多向后推进多少个执行点（防御上限）。
///
/// 正常规则用不到（水位最多落后几天）；只在「长期未运行 + 日推进」这类
/// 异常样本上触底 —— 触底时**返回已找到的最后一个执行点**（单调前进），
/// 不谎称「没有到点」。
const int kScheduledTaskMaxCatchUpPoints = 400;

/// 跳过原因：还没到点。
const String scheduledTaskSkipNotDue = 'notDue';

/// 补发窗口（自然日）：执行点所在本地日与扫描当日相差不超过该值（含当天）。
///
/// 见文件头「时点口径」：当天 + 次日（跨午夜免打扰顺延）可补发，更早不补。
const int kScheduledTaskCatchUpDays = 1;

/// 「最近一个已到点的执行点」的判定结果。
///
/// 两种形态互斥：到点（[pointMs] 非空、[reasonCode] 为 null）与不到点
/// （[pointMs] 为 null、[reasonCode] 说明原因）。**没有 0 值兜底**。
class ScheduledTaskDuePoint {
  /// 到点：最近一个 `<= nowMs` 的执行点。
  const ScheduledTaskDuePoint.due({
    required this.pointMs,
    required this.dateKey,
  }) : reasonCode = null;

  /// 不到点（[reasonCode] = `notDue` 或步骤 2 的原因码）。
  const ScheduledTaskDuePoint.none(this.reasonCode)
    : pointMs = null,
      dateKey = null;

  /// 执行点（epoch 毫秒）；不到点 = null。
  final int? pointMs;

  /// 执行点所在本地日（`YYYY-MM-DD`）；不到点 = null。
  final String? dateKey;

  /// 不到点的原因码；到点 = null。
  final String? reasonCode;

  /// 是否到点。
  bool get isDue => pointMs != null;
}

/// 从 [watermarkMs] 往后迭代，返回**最近一个 `<= nowMs` 的执行点**。
///
/// [watermarkMs] = 调用方给的**已消费水位**（引擎传 `consumedThroughMs` =
/// `ScheduledTaskRecord.consumedThroughMs`；严格晚于水位才算未消费 —— 与
/// `nextScheduledRun` 的严格 `>` 同口径，恰好落在执行点上也视为已过）。
///
/// 多个执行点同时过期时**取最近的那一个**（一次扫描最多补一条，不刷屏）；
/// 迭代上限 [kScheduledTaskMaxCatchUpPoints]（触底返回已找到的最后一个点，
/// 单调前进、不谎称没有到点）。
ScheduledTaskDuePoint latestScheduledRunAt({
  required ScheduledTaskTrigger trigger,
  required int watermarkMs,
  required int nowMs,
  required ScheduledTaskZone zone,
}) {
  var cursor = watermarkMs;
  int? lastPoint;
  String? lastDate;
  String? notDueReason;
  for (var i = 0; i <= kScheduledTaskMaxCatchUpPoints; i++) {
    final next = nextScheduledRun(trigger: trigger, nowMs: cursor, zone: zone);
    if (!next.isComputable) {
      // 没有更晚的执行点（一次档今天已过 / 缺口 / 无未来）。
      notDueReason = next.reasonCode;
      break;
    }
    final point = next.nextRunAt!;
    if (point > nowMs) break;
    lastPoint = point;
    lastDate = zone.localDateKey(point);
    cursor = point;
  }
  if (lastPoint == null) {
    return ScheduledTaskDuePoint.none(notDueReason ?? scheduledTaskSkipNotDue);
  }
  return ScheduledTaskDuePoint.due(pointMs: lastPoint, dateKey: lastDate!);
}

/// 执行点是否在补发窗口内（执行点本地日与扫描当日相差 ≤
/// [kScheduledTaskCatchUpDays]）。
///
/// ISO `YYYY-MM-DD` 等长 → 字典序即时间序，不另做日期运算。
bool scheduledTaskWithinCatchUp({
  required String executionDateKey,
  required String scanDateKey,
}) {
  if (executionDateKey.compareTo(scanDateKey) > 0) return false;
  final limit = todoAddDaysIso(executionDateKey, kScheduledTaskCatchUpDays);
  return scanDateKey.compareTo(limit) <= 0;
}

/// 仅由任务、时区和调用者给出的时间决定，不读系统时钟或存储。
class ScheduledTaskTiming {
  /// 注入日历时区。
  const ScheduledTaskTiming(this.zone);

  /// 本地日期与执行时刻的换算规则。
  final ScheduledTaskZone zone;

  /// 错过回算的区间：`(consumedThrough, nowMs]`（见文件头）。
  ScheduledRunWindow missedWindow(ScheduledTaskRecord task, int nowMs) =>
      scheduledRunsBetween(
        trigger: task.trigger,
        anchorMs: task.createdAt,
        afterMs: consumedThrough(task),
        untilMs: nowMs,
        zone: zone,
      );

  /// **已消费到的最晚时刻**（= 到期判断水位 = 暂停回算区间起点）。
  ///
  /// 读记录自己的水位字段（`ScheduledTaskRecord.consumedThroughMs`；本字段
  /// 加入之前写入的存量记录按 `max(lastRunAt ?? createdAt, updatedAt)` 回退）。
  /// `updatedAt` 只是 revision，不再兼任水位（评审 C4）。
  int consumedThrough(ScheduledTaskRecord task) => task.consumedThroughMs;

  /// 把 [task] 的水位抬到 [throughMs]（只抬不降）。
  int raiseWatermark(ScheduledTaskRecord task, int throughMs) {
    final current = task.consumedThroughMs;
    return throughMs > current ? throughMs : current;
  }

  /// 一次性任务自己的那一个执行点（不是一次性任务 / 算不出 → null）。
  int? oncePointOf(ScheduledTaskRecord task) => scheduledTaskOncePointMs(
    trigger: task.trigger,
    createdAtMs: task.createdAt,
    zone: zone,
  );

  /// [pointMs] 是不是这条任务触发规则产生的一个真实执行点。
  ///
  /// 一次性任务按它自己的那一个执行点复核（`scheduledTaskOncePointMs`）；
  /// 重复档用「执行点前 1 分钟的下一个执行点」复核（执行点都在 `HH:mm` 上，
  /// 前一个点至少早一天）。
  bool isExecutionPoint(ScheduledTaskRecord task, int pointMs) {
    final time = scheduledTaskNormalizeTime(task.trigger.time);
    if (time == null) return false;
    if (task.trigger.repeat == scheduledTaskRepeatNone) {
      return oncePointOf(task) == pointMs;
    }
    final probe = nextScheduledRun(
      trigger: task.trigger,
      nowMs: pointMs - 60000,
      zone: zone,
    );
    return probe.isComputable && probe.nextRunAt == pointMs;
  }
}
