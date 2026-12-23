// ============================================================================
// core_logic/scheduled_task/scheduled_task.dart —— P1-C 定时任务的纯模型
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 1、§4 测试行 1、§2「命名口径」、§1 不做项 5（id 落名）；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §3.1（数据模型 :551-564）、§3.2（触发规则 :566-575）、
//     §3.4（执行结果 :594-595）、§8 口径表（:646-654）；
//     总则 :33 分层纪律、歧义阶梯（缺字段追问一次、不猜值）。
//
// 【职责】只定义形状与归一：不读盘、不落库、不发通知、不调 LLM、不算下次
//   执行时间（那是 `next_scheduled_run.dart` 的读侧投影）、不拼用户文案。
//
// 【触发规则形状】（设计 §3.2「结构化 Map，不存 Cron 表达式」）
//   `{repeat, time, weekday?, month?, dayOfMonth?}`
//   · repeat     = 五档闭集 `none` / `daily` / `weekly` / `monthly` / `yearly`；
//   · time       = 严格 `HH:mm`（必填）。宽容形 `H:mm` → `HH:mm` 的归一留给
//                  命令层的 `normalizeTimeArg`（agent 层），本模型只认严格形；
//   · weekday    = 1–7（1 = 周一），**仅 weekly 带**；
//   · month      = 1–12，**仅 yearly 带**；
//   · dayOfMonth = 1–31，**仅 monthly / yearly 带**；yearly 还要求该日在 month
//                  里真实存在（2 月 30 日这类不合法；2 月 29 日合法 —— 闰年由
//                  下次执行时间函数往后找年份，不降级成 3 月 1 日）。
//   · 与当前 repeat 无关的子字段**归一化时丢掉**（不落盘、不留误导值）。
//   · 缺必填子字段 = **缺口**（[ScheduledTaskTrigger.missingFields] /
//                  [ScheduledTaskTrigger.errorCode]，追问层用），**不猜值**；
//                  「有值但不合法」与缺口严格区分：缺口照常保留，
//                  **有值但不合法在落盘解码时算损坏**（见
//                  [ScheduledTaskRecord.decode]）。
//
// 【设计缺口（PA-2B 步骤 1 定）】设计 §3.2 :573 / §7 :636 给 yearly 只列了
//   `dayOfMonth`，没有月份 —— 没有月份就算不出「下次执行时间」，而本批步骤 2
//   的测试行要求 yearly 有确定的表驱动期望值。本模型按主会话 2026-12-14 的
//   裁决新增 `month`（1–12，仅 yearly 必有；缺失按缺口追问一次、不猜）。
//   这是**主会话的读法，用户尚未确认**；设计文档与工单原文未改。
//
// 【不落盘的字段】`nextRunAt` 不在本模型里：下次执行时间是**读侧投影**
//   （设计 §3.1 :559「不另存多份」），由 `next_scheduled_run.dart` 现算。
//   [ScheduledTaskRecord.toMap] 因此**永远不写 `nextRunAt`**。
//
// 【设计字段表之外的字段】`consumedThrough`（已消费水位，可空）：设计 §3.1
//   的字段表没有它。PA-2B 评审 C4 指出 `updatedAt` 兼任水位时，到点未扫描
//   之际编辑 / 暂停任务会让那次提醒无痕消失，故把两者拆开；null = 本字段
//   加入前的存量记录（水位按回退口径算，见 [ScheduledTaskRecord.consumedThroughMs]）。
//
// 【分层】纯 Dart、零 Flutter 依赖（总则 :33）。落盘 / 导出的唯一形状是
//   [ScheduledTaskRecord.toMap]；读写分态与信封由 `storage/scheduled_task_store.dart`
//   负责，存储只经 `RawStore`。
// ============================================================================

/// 重复档：一次（不重复）。
const String scheduledTaskRepeatNone = 'none';

/// 重复档：每天。
const String scheduledTaskRepeatDaily = 'daily';

/// 重复档：每周。
const String scheduledTaskRepeatWeekly = 'weekly';

/// 重复档：每月。
const String scheduledTaskRepeatMonthly = 'monthly';

/// 重复档：每年。
const String scheduledTaskRepeatYearly = 'yearly';

/// 重复档闭集（**五档**；与待办 / 日程同值，不另造第六档）。
///
/// ⚠️ 与 `core_logic/todo/todo.dart` 的 `todoRepeats` + `todoRepeatNone` 同值，
///   由 `test/core_logic/scheduled_task/scheduled_task_model_test.dart` 钉住
///   （core_logic 内部模块不互相 import，闭集在此**字面复述**）。
const List<String> scheduledTaskRepeats = <String>[
  scheduledTaskRepeatNone,
  scheduledTaskRepeatDaily,
  scheduledTaskRepeatWeekly,
  scheduledTaskRepeatMonthly,
  scheduledTaskRepeatYearly,
];

/// 任务状态：生效中。
const String scheduledTaskStatusActive = 'active';

/// 任务状态：已暂停（到点不执行，只记错过）。
const String scheduledTaskStatusPaused = 'paused';

/// 任务状态闭集（**两档**；新建默认 [scheduledTaskStatusActive]）。
const List<String> scheduledTaskStatuses = <String>[
  scheduledTaskStatusActive,
  scheduledTaskStatusPaused,
];

/// 动作：发一条提醒。
const String scheduledTaskActionRemind = 'remind';

/// 动作：到点自动建一条待办。
const String scheduledTaskActionCreateTodo = 'create_todo';

/// 动作：到点自动建一条日程。
const String scheduledTaskActionCreateSchedule = 'create_schedule';

/// 第一期动作闭集（**三档**；集外值读侧标「不支持」、**不执行**）。
const List<String> scheduledTaskActionKinds = <String>[
  scheduledTaskActionRemind,
  scheduledTaskActionCreateTodo,
  scheduledTaskActionCreateSchedule,
];

/// 动作版本键（`action.version`；缺键 = 旧记录，按原字段解释）。
const String scheduledTaskActionVersionKey = 'version';

/// `create_schedule` 新语义版本号。
///
/// 新语义：开始 = **该次计划触发时刻**、固定 30 分钟、`action.body` 进日程
/// 备注；旧记录（缺版本键）继续按 `action.startTime` / `action.endTime` 解释。
const int scheduledTaskCreateScheduleVersion = 2;

/// 新语义日程的固定时长（分钟）。
const int scheduledTaskCreateScheduleMinutes = 30;

/// 上次执行结果：成功。
const String scheduledTaskResultSuccess = 'success';

/// 上次执行结果：失败（原因原文在 `lastError`）。
const String scheduledTaskResultFailed = 'failed';

/// 上次执行结果：错过（暂停期间到点，不改 `lastRunAt`）。
const String scheduledTaskResultMissed = 'missed';

/// 上次执行结果闭集（**三档**；从未执行为 `null`，不伪装空串）。
const List<String> scheduledTaskResults = <String>[
  scheduledTaskResultSuccess,
  scheduledTaskResultFailed,
  scheduledTaskResultMissed,
];

/// 标题码点上限（设计 §3.1「必填单行，校验在命令层」）。
const int scheduledTaskTitleMaxCodePoints = 50;

/// 提醒正文档码点上限（设计 §3.1「`body` ≤ 200 字」；写侧校验在命令层）。
const int scheduledTaskBodyMaxCodePoints = 200;

/// 星期下限（1 = 周一）。
const int scheduledTaskWeekdayFirst = 1;

/// 星期上限（7 = 周日）。
const int scheduledTaskWeekdayLast = 7;

/// 月份下限。
const int scheduledTaskMonthFirst = 1;

/// 月份上限。
const int scheduledTaskMonthLast = 12;

/// 日号下限。
const int scheduledTaskDayOfMonthFirst = 1;

/// 日号上限（31；具体月份的真实天数由 [scheduledTaskDayExistsInMonth] 判）。
const int scheduledTaskDayOfMonthLast = 31;

/// 缺口键：时刻。
const String scheduledTaskGapTime = 'time';

/// 缺口键：星期（`weekly`）。
const String scheduledTaskGapWeekday = 'weekday';

/// 缺口键：月份（`yearly`）。
const String scheduledTaskGapMonth = 'month';

/// 缺口键：日号（`monthly` / `yearly`）。
const String scheduledTaskGapDayOfMonth = 'dayOfMonth';

/// 校验错误码：标题为空。
const String scheduledTaskErrorTitleEmpty = 'scheduled_task_title_empty';

/// 校验错误码：标题超长。
const String scheduledTaskErrorTitleTooLong = 'scheduled_task_title_too_long';

/// 校验错误码：缺时刻。
const String scheduledTaskErrorTimeRequired = 'scheduled_task_time_required';

/// 校验错误码：缺星期（`weekly`）。
const String scheduledTaskErrorWeekdayRequired =
    'scheduled_task_weekday_required';

/// 校验错误码：缺月份（`yearly`）。
const String scheduledTaskErrorMonthRequired = 'scheduled_task_month_required';

/// 校验错误码：缺日号（`monthly` / `yearly`）。
const String scheduledTaskErrorDayOfMonthRequired =
    'scheduled_task_day_of_month_required';

/// 校验错误码：日号在该月不存在（如 `month = 2` + `dayOfMonth = 30`）。
const String scheduledTaskErrorDayOfMonthInvalid =
    'scheduled_task_day_of_month_invalid';

/// 严格 `HH:mm`（模型只认这个形状；宽容形留给命令层）。
final RegExp _kStrictHhMm = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');

/// `copyWith` 的「没有传」标记（可空字段显式传 null = 清空）。
const Object _kUnset = Object();

/// 同毫秒内建多条也不会撞号的自增序号（**只影响 id**；照待办口径）。
int _idSeq = 0;

/// 重复档归一化（**集外 → `none`**；`none` / 空串同义）。
///
/// 口径照 `todoNormalizeRepeat`（`core_logic/todo/todo.dart`）：`null` / 空白 /
/// 集外值一律收敛 `none`，不做模糊匹配、不猜。
String scheduledTaskNormalizeRepeat(Object? raw) {
  if (raw == null) return scheduledTaskRepeatNone;
  final s = raw.toString().trim().toLowerCase();
  if (s.isEmpty || s == scheduledTaskRepeatNone) return scheduledTaskRepeatNone;
  return scheduledTaskRepeats.contains(s) ? s : scheduledTaskRepeatNone;
}

/// 时刻归一化（**只认严格 `HH:mm`**；其余 → null = 没有可用时刻）。
///
/// ⚠️ 宽容解析（`7:00` → `07:00`、中文「七点」）是命令层的活
///   （`agent/tools/date_arg.dart` 的 `normalizeTimeArg` / 中文时刻解析器），
///   不在纯模型里做 —— 模型只守住落盘形状。
String? scheduledTaskNormalizeTime(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  return _kStrictHhMm.hasMatch(text) ? text : null;
}

/// 星期归一化（1–7；集外 / 非整数 → null = 缺）。
int? scheduledTaskNormalizeWeekday(Object? raw) => _normalizeIntInRange(
  raw,
  scheduledTaskWeekdayFirst,
  scheduledTaskWeekdayLast,
);

/// 月份归一化（1–12；集外 / 非整数 → null = 缺）。
int? scheduledTaskNormalizeMonth(Object? raw) =>
    _normalizeIntInRange(raw, scheduledTaskMonthFirst, scheduledTaskMonthLast);

/// 日号归一化（1–31；集外 / 非整数 → null = 缺；该月是否真实存在另判）。
int? scheduledTaskNormalizeDayOfMonth(Object? raw) => _normalizeIntInRange(
  raw,
  scheduledTaskDayOfMonthFirst,
  scheduledTaskDayOfMonthLast,
);

/// 动作版本（`action.version`；缺键 / 非整数 → null = 旧记录）。
int? scheduledTaskActionVersionOf(ScheduledTaskRecord task) {
  final raw = task.action[scheduledTaskActionVersionKey];
  return raw is int ? raw : null;
}

/// `create_schedule` 是否新语义（`action.version` == 2）。
bool scheduledTaskCreateScheduleIsCurrent(ScheduledTaskRecord task) =>
    scheduledTaskActionVersionOf(task) == scheduledTaskCreateScheduleVersion;

/// 动作正文（`action.body`，去首尾空白；缺失 / 空白 → null）。
///
/// `remind` 用它做通知正文；新语义 `create_schedule` 用它做日程备注
/// （≤ 200 码点由命令层校验，读侧原样用）。
String? scheduledTaskActionBodyOf(ScheduledTaskRecord task) {
  final raw = task.action['body'];
  if (raw is! String) return null;
  final text = raw.trim();
  return text.isEmpty ? null : text;
}

/// 新语义日程的起止：开始 = [startTime]，固定 [scheduledTaskCreateScheduleMinutes]
/// 分钟；跨午夜时 [nextDay] = true 且结束时刻回绕到当日刻度。
///
/// [startTime] 非严格 `HH:mm` → null（调用方按「缺时刻」处置，不猜）。
({String endTime, bool nextDay})? scheduledTaskScheduleSpanOf(
  String? startTime,
) {
  final time = scheduledTaskNormalizeTime(startTime);
  if (time == null) return null;
  final hour = int.parse(time.substring(0, 2));
  final minute = int.parse(time.substring(3, 5));
  final end = hour * 60 + minute + scheduledTaskCreateScheduleMinutes;
  final nextDay = end >= 1440;
  final rest = nextDay ? end - 1440 : end;
  final hh = (rest ~/ 60).toString().padLeft(2, '0');
  final mm = (rest % 60).toString().padLeft(2, '0');
  return (endTime: '$hh:$mm', nextDay: nextDay);
}

/// 日号在某月里是否真实存在（**2 月按 29 天**：闰年合法，年份由下次执行
/// 时间函数往后找；不在这里降级成 3 月 1 日）。
bool scheduledTaskDayExistsInMonth(int month, int dayOfMonth) {
  if (month < scheduledTaskMonthFirst || month > scheduledTaskMonthLast) {
    return false;
  }
  if (dayOfMonth < scheduledTaskDayOfMonthFirst ||
      dayOfMonth > scheduledTaskDayOfMonthLast) {
    return false;
  }
  const maxDays = <int>[31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return dayOfMonth <= maxDays[month - 1];
}

/// 校验任务标题（去首尾空白后 **1–50 码点**）。
///
/// 返回错误码（[scheduledTaskErrorTitleEmpty] / [scheduledTaskErrorTitleTooLong]）；
/// 通过返回 null。**命令层写侧调用**（设计 §3.1「校验在命令层」）。
/// ⚠️ 读侧**不**因标题超长判损坏（存量数据不静默丢）。
String? scheduledTaskValidateTitle(Object? raw) {
  final text = raw == null ? '' : raw.toString().trim();
  if (text.isEmpty) return scheduledTaskErrorTitleEmpty;
  if (text.runes.length > scheduledTaskTitleMaxCodePoints) {
    return scheduledTaskErrorTitleTooLong;
  }
  return null;
}

/// 生成任务 id：`st<毫秒>n<序号>`（创建后不变）。
///
/// 与待办 `t<毫秒>n<序号>`（`core_logic/todo/todo.dart` 的 `todoMakeTask`）、
/// 日程 `s<毫秒>-s<序号>` 同构：确定性、无随机、无下划线前缀。
/// 设计 §3.1 :553 推荐的 `st_<随机 / 时间戳>` 换成同构形态，见工单
/// 「八、风险与待定项」第 5 条。
String scheduledTaskMakeId(int nowMs) => 'st${nowMs}n${_idSeq++}';

/// 定时任务的触发规则（结构化；落盘形态见文件头）。
class ScheduledTaskTrigger {
  /// 构造触发规则。
  const ScheduledTaskTrigger({
    required this.repeat,
    this.time,
    this.onceDate,
    this.weekday,
    this.month,
    this.dayOfMonth,
  });

  /// 重复档（五档闭集之一）。
  final String repeat;

  /// 时刻（严格 `HH:mm`；null = 缺，见 [missingFields]）。
  final String? time;

  /// 星期（1–7，1 = 周一；只有 `weekly` 带）。
  final int? weekday;

  /// 一次性任务执行日，旧记录缺省时取创建日。
  final String? onceDate;

  /// 月份（1–12；只有 `yearly` 带）。
  final int? month;

  /// 日号（1–31；只有 `monthly` / `yearly` 带）。
  final int? dayOfMonth;

  /// 是否要星期（`weekly`）。
  bool get needsWeekday => repeat == scheduledTaskRepeatWeekly;

  /// 是否要月份（`yearly`）。
  bool get needsMonth => repeat == scheduledTaskRepeatYearly;

  /// 是否要日号（`monthly` / `yearly`）。
  bool get needsDayOfMonth =>
      repeat == scheduledTaskRepeatMonthly ||
      repeat == scheduledTaskRepeatYearly;

  /// 缺口键（按当前重复档缺的必填子字段；空 = 完整）。
  ///
  /// **不猜值**：缺什么就报什么，由追问层问一次；顺序固定为
  /// 时刻 → 星期 / 月份 / 日号。`yearly` 连月份都缺时，月份与日号**都会
  /// 列出**（两个都还不知道）；追问先问哪个看 [errorCode]（月份在前）。
  List<String> get missingFields {
    final out = <String>[];
    if (time == null) out.add(scheduledTaskGapTime);
    if (needsWeekday && weekday == null) out.add(scheduledTaskGapWeekday);
    if (needsMonth && month == null) out.add(scheduledTaskGapMonth);
    if (needsDayOfMonth && dayOfMonth == null) {
      out.add(scheduledTaskGapDayOfMonth);
    }
    return out;
  }

  /// 是否完整（没有缺口）。
  bool get isComplete => missingFields.isEmpty;

  /// 第一个问题对应的校验错误码（null = 既无缺口、日号也真实存在）。
  ///
  /// 追问层 / `scheduled_task.add`（工单步骤 7）用它产出「缺字段追问一次、
  /// 不落库」；单字段有值但取值域不合法的情况在落盘解码时已判损坏
  /// （[ScheduledTaskTrigger.decode]），这里只剩跨字段的「日号不在该月」
  /// （例如 `month = 2` + `dayOfMonth = 30`，设计 §3.2 的月末钳制管不到它）。
  String? get errorCode {
    if (time == null) return scheduledTaskErrorTimeRequired;
    if (needsWeekday && weekday == null) {
      return scheduledTaskErrorWeekdayRequired;
    }
    if (needsMonth && month == null) return scheduledTaskErrorMonthRequired;
    if (needsDayOfMonth && dayOfMonth == null) {
      return scheduledTaskErrorDayOfMonthRequired;
    }
    if (needsMonth && !scheduledTaskDayExistsInMonth(month!, dayOfMonth!)) {
      return scheduledTaskErrorDayOfMonthInvalid;
    }
    return null;
  }

  /// 宽容归一化（命令层 / 草稿用）：集外值收敛，不丢「缺哪个子字段」。
  ///
  /// · `repeat` 集外 → `none`；`time` 非严格 `HH:mm` → null（缺口）；
  /// · `weekday` / `month` / `dayOfMonth` 集外或非整数 → null（缺口）；
  /// · 与 `repeat` 无关的子字段**丢掉**（不落盘、不留误导值）。
  static ScheduledTaskTrigger normalize(Object? raw) {
    if (raw is! Map) {
      return const ScheduledTaskTrigger(repeat: scheduledTaskRepeatNone);
    }
    final repeat = scheduledTaskNormalizeRepeat(raw['repeat']);
    return ScheduledTaskTrigger(
      repeat: repeat,
      onceDate: repeat == scheduledTaskRepeatNone && raw['onceDate'] is String
          ? raw['onceDate'] as String
          : null,
      time: scheduledTaskNormalizeTime(raw['time']),
      weekday: repeat == scheduledTaskRepeatWeekly
          ? scheduledTaskNormalizeWeekday(raw['weekday'])
          : null,
      month: repeat == scheduledTaskRepeatYearly
          ? scheduledTaskNormalizeMonth(raw['month'])
          : null,
      dayOfMonth:
          (repeat == scheduledTaskRepeatMonthly ||
              repeat == scheduledTaskRepeatYearly)
          ? scheduledTaskNormalizeDayOfMonth(raw['dayOfMonth'])
          : null,
    );
  }

  /// 严格解码（落盘用）：**缺失**记缺口，**有值但不合法** → null（= 损坏）。
  ///
  /// ⚠️ 跨字段的「日号不在该月」（2 月 30 日）不在这里判损坏：单字段都在
  ///   取值域内，删整库比留一条读侧标不执行更糟；这类记录由 [errorCode]
  ///   报 [scheduledTaskErrorDayOfMonthInvalid]，读侧不得执行。
  static ScheduledTaskTrigger? decode(Object? raw) {
    if (raw is! Map) return null;
    final repeat = _readRepeatStrict(raw['repeat']);
    if (repeat == null) return null;
    final date = repeat == scheduledTaskRepeatNone ? raw['onceDate'] : null;
    if (date != null &&
        (date is! String ||
            date.length != 10 ||
            DateTime.tryParse(date)?.toIso8601String().substring(0, 10) !=
                date)) {
      return null;
    }
    final timeRaw = raw['time'];
    final String? time;
    if (timeRaw == null) {
      time = null;
    } else {
      time = scheduledTaskNormalizeTime(timeRaw);
      if (time == null) return null;
    }
    int? weekday;
    if (repeat == scheduledTaskRepeatWeekly) {
      final field = _readIntField(
        raw['weekday'],
        scheduledTaskWeekdayFirst,
        scheduledTaskWeekdayLast,
      );
      if (!field.absent && field.value == null) return null;
      weekday = field.value;
    }
    int? month;
    if (repeat == scheduledTaskRepeatYearly) {
      final field = _readIntField(
        raw['month'],
        scheduledTaskMonthFirst,
        scheduledTaskMonthLast,
      );
      if (!field.absent && field.value == null) return null;
      month = field.value;
    }
    int? dayOfMonth;
    if (repeat == scheduledTaskRepeatMonthly ||
        repeat == scheduledTaskRepeatYearly) {
      final field = _readIntField(
        raw['dayOfMonth'],
        scheduledTaskDayOfMonthFirst,
        scheduledTaskDayOfMonthLast,
      );
      if (!field.absent && field.value == null) return null;
      dayOfMonth = field.value;
    }
    return ScheduledTaskTrigger(
      repeat: repeat,
      time: time,
      onceDate: date as String?,
      weekday: weekday,
      month: month,
      dayOfMonth: dayOfMonth,
    );
  }

  /// 存储形态（只写当前重复档用得到的子字段；缺的键**不写成 null**）。
  ///
  /// 与 [needsWeekday] / [needsMonth] / [needsDayOfMonth] 对齐：即使有人直接
  /// 构造出「`daily` 却带着 `month`」的触发规则，也不会把无关子字段写进盘。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'repeat': repeat,
    if (repeat == scheduledTaskRepeatNone && onceDate != null)
      'onceDate': onceDate,
    if (time != null) 'time': time,
    if (needsWeekday && weekday != null) 'weekday': weekday,
    if (needsMonth && month != null) 'month': month,
    if (needsDayOfMonth && dayOfMonth != null) 'dayOfMonth': dayOfMonth,
  };

  @override
  bool operator ==(Object other) =>
      other is ScheduledTaskTrigger &&
      other.repeat == repeat &&
      other.time == time &&
      other.onceDate == onceDate &&
      other.weekday == weekday &&
      other.month == month &&
      other.dayOfMonth == dayOfMonth;

  @override
  int get hashCode =>
      Object.hash(repeat, onceDate, time, weekday, month, dayOfMonth);

  @override
  String toString() =>
      'ScheduledTaskTrigger($repeat, time=$time, weekday=$weekday, '
      'month=$month, dayOfMonth=$dayOfMonth)';
}

/// 一条定时任务（不可变；[id] 创建后不变）。
///
/// 字段表 = 设计 §3.1 :551-564。**没有 `nextRunAt` 字段**：下次执行时间是
/// 读侧投影（设计 §3.1 :559），[toMap] 不写这个键。
class ScheduledTaskRecord {
  /// 构造一条任务。
  const ScheduledTaskRecord({
    required this.id,
    required this.title,
    required this.trigger,
    required this.actionKind,
    required this.action,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.lastRunAt,
    this.lastResult,
    this.lastError,
    this.missedCount = 0,
    this.consumedThrough,
  });

  /// 新建一条生效中的任务（id 缺省时按 [scheduledTaskMakeId] 生成）。
  ///
  /// `createdAt` / `updatedAt` / `consumedThrough` = [nowMs]（新建时水位 =
  /// 创建时刻：创建之前不存在的执行点不算数）；`lastRunAt` / `lastResult` /
  /// `lastError` = null（从未执行，**不伪装 0 / 空串**）；`missedCount` = 0。
  /// 本工厂**不做校验**（标题与触发规则的校验在命令层，工单步骤 7）。
  factory ScheduledTaskRecord.newTask({
    String? id,
    required String title,
    required ScheduledTaskTrigger trigger,
    String actionKind = scheduledTaskActionRemind,
    Map<String, dynamic>? action,
    String status = scheduledTaskStatusActive,
    required int nowMs,
  }) => ScheduledTaskRecord(
    id: id ?? scheduledTaskMakeId(nowMs),
    title: title,
    trigger: trigger,
    actionKind: actionKind,
    action: action ?? const <String, dynamic>{},
    status: status,
    createdAt: nowMs,
    updatedAt: nowMs,
    consumedThrough: nowMs,
  );

  /// 任务 id（`st<毫秒>n<序号>`；创建后不变）。
  final String id;

  /// 任务标题（1–50 码点；必填单行，写侧校验在命令层）。
  final String title;

  /// 触发规则。
  final ScheduledTaskTrigger trigger;

  /// 动作类型（**原值保留**：集外值读侧标「不支持」、不执行）。
  final String actionKind;

  /// 动作内容（按 `actionKind` 取字段：`remind` = `{title, body}`；
  /// `create_todo` = `{title, dueDate}`；`create_schedule` =
  /// `{title, startTime, endTime, location}`）。原样保留、不在模型里裁剪。
  final Map<String, dynamic> action;

  /// 状态（`active` / `paused`；新建默认 `active`）。
  final String status;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 最近更新时刻（毫秒；提醒排程的 revision 口径）。
  ///
  /// ⚠️ **不是已消费水位**：编辑标题 / 暂停都会改写它，但不得让尚未处理的
  /// 执行点消失。水位见 [consumedThrough] / [consumedThroughMs]。
  final int updatedAt;

  /// 上次执行时刻（毫秒；从未执行 = null）。
  final int? lastRunAt;

  /// 上次执行结果（`success` / `failed` / `missed`；从未执行 = null）。
  final String? lastResult;

  /// 失败原因原文（成功 / 从未执行 = null）。
  final String? lastError;

  /// 暂停期间错过的执行次数（新建 0）。
  final int missedCount;

  /// 已消费水位（毫秒）：**不晚于它的执行点都已处理过**（已执行 / 已补跑 /
  /// 已记错过 / 已过期留痕），到期检查只认严格晚于它的执行点。
  ///
  /// 设计 §3.1 的字段表没有这一项；它把「最近更新时刻 [updatedAt]」与
  /// 「已消费到哪」拆开（PA-2B 评审 C4：`updatedAt` 兼任水位时，到点未扫描
  /// 之际编辑 / 暂停任务会让那次提醒无痕消失）。水位只由这几条路径抬：
  /// 新建（= 创建时刻）、到点执行（= 执行点）、手动执行（= max(原水位, 现在)）、
  /// 恢复（= 恢复时刻）、改触发规则（= 改动时刻）、超窗留痕（= 执行点）。
  ///
  /// null = 本字段加入之前写入的存量记录：水位回退为
  /// `max(lastRunAt ?? createdAt, updatedAt)`（存量行为不变）。
  final int? consumedThrough;

  /// 已消费水位（毫秒；[consumedThrough] 为 null 的存量记录按回退口径算）。
  int get consumedThroughMs {
    final explicit = consumedThrough;
    if (explicit != null) return explicit;
    final base = lastRunAt ?? createdAt;
    return base > updatedAt ? base : updatedAt;
  }

  /// 是否生效中。
  bool get isActive => status == scheduledTaskStatusActive;

  /// 是否已暂停。
  bool get isPaused => status == scheduledTaskStatusPaused;

  /// 动作类型是否在第一期闭集内（集外 → 读侧标「不支持」、不执行）。
  bool get isActionSupported => scheduledTaskActionKinds.contains(actionKind);

  /// 复制并替换部分字段（**`id` / `createdAt` 不可改**：创建后不变）。
  ///
  /// `lastRunAt` / `lastResult` / `lastError` 不传 = 保持原值，显式传 `null`
  /// = 清空（回到「从未执行 / 无错误」）；其余可空参数传 null = 保持原值。
  ///
  /// `consumedThrough` 不传 = 把**改动前**的水位（含存量回退）显式落下：改
  /// `updatedAt` 不会顺带抬水位，水位只能显式传参抬（不能经本方法清回 null）。
  ScheduledTaskRecord copyWith({
    String? title,
    ScheduledTaskTrigger? trigger,
    String? actionKind,
    Map<String, dynamic>? action,
    String? status,
    int? updatedAt,
    Object? lastRunAt = _kUnset,
    Object? lastResult = _kUnset,
    Object? lastError = _kUnset,
    int? missedCount,
    int? consumedThrough,
  }) {
    return ScheduledTaskRecord(
      id: id,
      title: title ?? this.title,
      trigger: trigger ?? this.trigger,
      actionKind: actionKind ?? this.actionKind,
      action: action ?? this.action,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      consumedThrough: consumedThrough ?? consumedThroughMs,
      lastRunAt: identical(lastRunAt, _kUnset)
          ? this.lastRunAt
          : lastRunAt as int?,
      lastResult: identical(lastResult, _kUnset)
          ? this.lastResult
          : lastResult as String?,
      lastError: identical(lastError, _kUnset)
          ? this.lastError
          : lastError as String?,
      missedCount: missedCount ?? this.missedCount,
    );
  }

  /// 存储形态（落盘 / 导出同一形状；**不含 `nextRunAt`**，读侧投影不落盘）。
  ///
  /// `lastRunAt` / `lastResult` / `lastError` / `consumedThrough` 写**显式
  /// null**（「从未执行 / 存量未落水位」是事实，不用 0 / 空串冒充）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'title': title,
    'trigger': trigger.toMap(),
    'actionKind': actionKind,
    'action': Map<String, dynamic>.from(action),
    'status': status,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'lastRunAt': lastRunAt,
    'lastResult': lastResult,
    'lastError': lastError,
    'missedCount': missedCount,
    'consumedThrough': consumedThrough,
  };

  /// 从存储形态解码一条任务；结构 / 身份字段 / 取值域不合法 → null（= 损坏）。
  ///
  /// 判损坏的：非 Map、`id` / `title` 非非空字符串、触发规则不合法
  /// （见 [ScheduledTaskTrigger.decode]）、`actionKind` 非非空字符串、
  /// `action` 不是 Map、`status` 不在闭集内。
  /// **不判**损坏的：标题过长（存量数据不静默丢）、`action` 内容形状
  ///（按动作类型校验在命令层）、跨字段的「日号不在该月」（见
  /// [ScheduledTaskTrigger.decode] 的说明）。
  /// 时间戳 / 计数 / 结果读不出来按「没有」收敛（0 / null），照
  /// `ScheduleStore` 的字段收敛先例。
  static ScheduledTaskRecord? decode(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final title = raw['title'];
    if (title is! String || title.isEmpty) return null;
    final trigger = ScheduledTaskTrigger.decode(raw['trigger']);
    if (trigger == null) return null;
    final actionKind = raw['actionKind'];
    if (actionKind is! String || actionKind.isEmpty) return null;
    final actionRaw = raw['action'];
    final Map<String, dynamic> action;
    if (actionRaw == null) {
      action = const <String, dynamic>{};
    } else if (actionRaw is Map) {
      action = Map<String, dynamic>.from(actionRaw);
    } else {
      return null;
    }
    final status = raw['status'];
    if (status is! String || !scheduledTaskStatuses.contains(status)) {
      return null;
    }
    final lastResultRaw = raw['lastResult'];
    final lastErrorRaw = raw['lastError'];
    final missedRaw = raw['missedCount'];
    final missedCount = _intOrZero(missedRaw);
    return ScheduledTaskRecord(
      id: id,
      title: title,
      trigger: trigger,
      actionKind: actionKind,
      action: action,
      status: status,
      createdAt: _intOrZero(raw['createdAt']),
      updatedAt: _intOrZero(raw['updatedAt']),
      lastRunAt: _intOrNull(raw['lastRunAt']),
      lastResult:
          lastResultRaw is String &&
              scheduledTaskResults.contains(lastResultRaw)
          ? lastResultRaw
          : null,
      lastError: lastErrorRaw is String && lastErrorRaw.isNotEmpty
          ? lastErrorRaw
          : null,
      missedCount: missedCount < 0 ? 0 : missedCount,
      consumedThrough: _intOrNull(raw['consumedThrough']),
    );
  }

  @override
  String toString() =>
      'ScheduledTaskRecord($id, $title, ${trigger.repeat}, $actionKind, '
      '$status, missed=$missedCount)';
}

/// 可选子字段的严格读取结果。
///
/// `absent = true` = 键缺失（记缺口）；`absent = false` 且 `value == null`
/// = 有值但不合法（落盘解码按损坏处理）。
typedef _FieldRead = ({bool absent, int? value});

/// 严格读重复档：缺失 / 空串 → `none`；有值但集外 → null（损坏）。
String? _readRepeatStrict(Object? raw) {
  if (raw == null) return scheduledTaskRepeatNone;
  final s = raw.toString().trim().toLowerCase();
  if (s.isEmpty) return scheduledTaskRepeatNone;
  return scheduledTaskRepeats.contains(s) ? s : null;
}

/// 严格读一个整数子字段：缺失 → `absent`；取值域内 → 值；否则 → 不合法。
_FieldRead _readIntField(Object? raw, int min, int max) {
  if (raw == null) return (absent: true, value: null);
  final n = _toInt(raw);
  if (n == null || n < min || n > max) return (absent: false, value: null);
  return (absent: false, value: n);
}

/// 整数归一化（int 或整值 num；其余 → null）。
int? _toInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num && raw.isFinite && raw == raw.truncateToDouble()) {
    return raw.toInt();
  }
  return null;
}

/// 取值域归一的共用实现（集外 / 非整数 → null）。
int? _normalizeIntInRange(Object? raw, int min, int max) {
  final n = _toInt(raw);
  if (n == null || n < min || n > max) return null;
  return n;
}

/// 读盘时间戳 / 计数：读不出来按 0（照 `ScheduleStore` 的字段收敛先例）。
int _intOrZero(Object? raw) {
  final n = _toInt(raw);
  return n ?? 0;
}

/// 读盘可选时间戳：读不出来按 null（「没有」不伪装 0）。
int? _intOrNull(Object? raw) => _toInt(raw);
