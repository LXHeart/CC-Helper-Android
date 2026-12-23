// ============================================================================
// core_logic/ritual/daily_ritual_logic.dart —— 每日规划仪式的纯计算模块
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//     §3 步骤 3（:57）、§4 测试 3（:72）、§5 纪律对照 #2 / #9 / #14；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第二章 P1-A：标题行（:287）、Top3 排序（:288）、晚间复盘卡（:291）、
//     §3.3 空闲口径（:299-:303）、§3.5 负荷阈值（:318-:320）；
//     第三章 §3.2 日程侧预估时长语义（:450）。
//
// 【职责】只算不取数：不读盘、不落库、不发通知、不调 LLM；「今天」与全部
//   数据由调用方注入。
// 【本文件已给的事实文案】（步骤 5 / 8 直接复用，要改措辞只改这里）：
//   `ritualFormatHours`（N 的 1 位小数）、`ritualFreeBreakdownLines`（分项两
//   行）、`ritualOverloadText`（排不下 + 移走项）、`ritualUnplannedText`（件数
//   辅提示）、`ritualFactLines`（晚间三句话）。标题行整句、按钮与卡片版式
//   不在本文件（步骤 5 / 8）。
//
// 【输入形态】全部是裸 Map —— core_logic 不反向依赖 storage / agent 层：
//   · 日程事件 = storage 层 `ScheduleEvent.toMap()` 的形状
//     （`lib/storage/envelope.dart` 的 `ScheduleEvent`）；
//   · 待办 = L1 `TodoTask`（`lib/core_logic/todo/todo.dart`）；
//   · 习惯 / 打卡 = `HabitRecord` / `HabitCheckin`（`lib/core_logic/habit/`）。
//
// 【口径】
//   · X = 今日发生的日程事件数（有起止时间与全天事件都计）。「今日发生」
//     与今天页时间轴同口径（`lib/today/today_items.dart` 的 `_eventOccursOn`）：
//     重复事件只认当日发生场并**忽略 `endDate`**；单场事件按开始日–结束日的
//     日期跨度归属（昨天开始今天结束的，今天也算）。
//     ⚠️ 工单 :57 字面写「逐事件用 `scheduleOccurrencesInRange` 判今日发生」：
//     该函数在 agent 层（core_logic 不得反向依赖），且单场事件经它只认开始日，
//     与工单自己的测试行「跨天日程（昨 20:00–今 02:00）只计当日 2 小时」
//     对不上 → 落为**注入回调** `RitualRepeatOccursOn`（必填、无静默默认值），
//     经主会话授权（2026-12-13，**不是用户的决定**）。
//   · 日程占用 = 当日时间块长度之和：有起止用 `endTime − startTime`；只有
//     开始时刻用 `estimatedMinutes`（设计 :450）；跨天只计落入当日的部分
//     （裁到 00:00 / 24:00，**不**再裁到可用窗口内 —— 设计 :299 只写「只计
//     落入当日的部分」）；全天事件只计件不计时长。算不出时长的非全天事件
//     （时间非法 / 缺结束与预估）只计件并计入 `untimedCount`，**不猜时长**。
//   · Y = 未完成且到期日 ≤ 今天的待办数 = 今日到期 + 已逾期（字符串比较），
//     与简报待办块同口径（`services.todo.list(scope:'today' / 'overdue')` +
//     `BriefingCopy.todoDetail`，`lib/agent/briefing.dart`）；模块对传入列表
//     再按此归属一次（已完成 / 无到期日 / 未来到期的条目不计）。
//   · Z = `createdAtLocalDay` ≤ 今天的习惯数（与今天页习惯区同口径）。
//   · 待办预估 = Σ`estimatedMinutes`，**对 Y 全体求和**；有值按实值、无值按 0、
//     **不写回字段**（A6）。
//     ⚠️ 求和集合工单与设计都没写明：本口径是主会话 2026-12-13 按设计 :253
//     （对标原文对今天清单上的全部任务算超量）、:287（先说「Y 个待办」再说
//     「空闲 N 小时」）、:319（Top 3 外的项「只提示，不强制移走」）读出来的
//     （提问 dwfq-924e39dd-3，**不是用户的决定、用户尚未确认**）。参与求和的
//     列表因此是显式入参，将来改口径只动调用处与用例。
//   · 空闲 N = 可用窗口 − 日程占用 − 待办预估；负数归 0 并标超量；分项可
//     展开；习惯不进时长阈值（A4）。任一域读失败 → 该域计数为 null（由调用
//     方标「读取失败」）、缺失域按 0 参与估算并标 `estimateOnly`
//     （「按可读数据估算」），**绝不把读失败伪装成 0**（设计 :303）。
//   · Top3 = Y 内四档互斥排序：① 已逾期 ② 今日到期且带截止时刻 ③ 被今日
//     日程 `linkedTodoId` 关联 ④ 其余；同档创建早者在前。
//   · 超量 = 日程占用 + 待办预估 > 可用窗口（时长主阈值）。移走项只从 Top3
//     里选（待办域没有 priority 字段 → **推荐位次即优先级**）：档位低者先移
//     → 同档 `estimatedMinutes` 更长者先移 → 创建晚者先移 → id 降序；列 1–2
//     项（移走第 1 项后仍超量才列第 2 项）。Top3 外的项只进件数辅提示；
//     件数辅提示只数**今日到期**未排入（= 今日到期数 − Top3 里今日到期条数），
//     **已逾期项不冒充「今日到期未排入」**（设计 :319；评审 C9）。
//   · 晚间：A = 当天完成待办数（`done` 且 `doneAt` 落本地当日）+ 当天已结束
//     日程数（今日发生且结束时刻已过；全天事件在发生日计 1；算不出结束时长的
//     不计，不猜）；B = 未完成且到期日为今天的项数；三句话只呈现当日事实。
//
// 【步骤 5 接线约定】
//   · `repeatOccursOn` 必填，绑真实规则（`lib/agent/schedule_rules.dart`）：
//       (event, day) => scheduleOccurrencesInRange(
//         ScheduleEvent.fromMap(event), day, day).isNotEmpty
//   · `dueTasks` = `scope:'today'` 与 `scope:'overdue'` 两个列表的并集；
//     `completedTasks` = `scope:'done'`（该 scope 回的是全部历史已完成项，
//     模块内只数 `doneAt` 落当日的）；`services.todo.list()` 回的是工具层
//     `TodoRecord`（`completedAt`），本模块吃的是 L1 `TodoTask`（键名
//     `dueISO` / `done` / `doneAt` / `createdAt`）→ 调用处要转一次形状
//     （现无公开的 `TodoRecord → TodoTask` 转换函数，测试里的 `_toTask`
//     可作参照）；
//   · 域读失败传 `RitualDomain.failed()`，**不要传空列表**（空库与读失败必须
//     可区分）；可用窗口的默认值常量在调用处定义（本模块不内置默认窗口）。
//
// 【纯 Dart 纪律】只 import core_logic 内部模块（todo / habit）；不出现
//   `package:flutter`、`dart:ui` 与 storage / agent / notify / memory 的 import。
// ============================================================================

import '../habit/habit.dart' show HabitCheckin, HabitRecord;
import '../todo/todo.dart'
    show
        TodoTask,
        todoDaysInMonth,
        todoFmtIso,
        todoMsPerDay,
        todoNormalizeDueTime,
        todoNormalizeEstimatedMinutes,
        todoNormalizePostponeCount,
        todoNormalizeReminder,
        todoToDate;

// ---------------------------------------------------------------------------
// 常量
// ---------------------------------------------------------------------------

/// 一天的分钟数（`24 * 60`；可用窗口与当日时间块的上界）。
const int kRitualDayMinutes = 24 * 60;

/// 推荐件数（「今天最重要的 3 件事」）。
const int kRitualTopPickCount = 3;

/// 超量时最多列出的移走项数（设计 :318「选 1–2 项列出」）。
const int kRitualMoveSuggestionMax = 2;

/// 域读失败的如实标记（与简报 `BriefingCopy.readFailed` 同文；由测试钉住）。
const String kRitualReadFailedText = '读取失败';

/// 有域读失败时空闲 N 的标注（设计 :303「按可读数据估算」）。
const String kRitualEstimateOnlyText = '按可读数据估算';

/// 超量提示的事实词（设计 :318「排不下」）。
const String kRitualOverloadText = '排不下';

/// 创建时刻解析不出来时的排序兜底值（排到「创建晚」的一端，不抢前）。
const int _kRitualUnknownCreatedAt = 1 << 62;

// ---------------------------------------------------------------------------
// 输入类型
// ---------------------------------------------------------------------------

/// 数据域的读取状态。
enum RitualDomainState {
  /// 读到了（可能是空库）。
  ok,

  /// 读不出来（如实标「读取失败」，不伪装为 0）。
  failed,
}

/// 一个数据域的读取结果：读到（空库也是「读到」）或读失败。
///
/// ⚠️ **读失败 ≠ 空库**：读失败必须用 [RitualDomain.failed] 表达，调用方
///   不得改成传空列表（否则会把「读不出来」伪装成「没有数据」）。
class RitualDomain<T> {
  /// 构造「读到」结果（[data] 可以是空列表 / 空结构 = 空库）。
  const RitualDomain.ok(T this.data) : state = RitualDomainState.ok;

  /// 构造「读失败」结果（[data] 为 null）。
  const RitualDomain.failed() : data = null, state = RitualDomainState.failed;

  /// 读取状态。
  final RitualDomainState state;

  /// 读到的数据（读失败时为 null）。
  final T? data;

  /// 是否读失败。
  bool get failed => state == RitualDomainState.failed;
}

/// 日程事件的裸 Map（storage 层 `ScheduleEvent.toMap()` 的形状）。
typedef RitualScheduleEvent = Map<String, dynamic>;

/// 「重复日程某日是否有发生场」的注入回调。
///
/// 步骤 5 绑真实规则（`lib/agent/schedule_rules.dart`）：
/// `(event, day) => scheduleOccurrencesInRange(
/// ScheduleEvent.fromMap(event), day, day).isNotEmpty`。
/// 本模块只对 `repeat` 非空且非 `none` 的事件调用它（与今天页时间轴一致）。
typedef RitualRepeatOccursOn = bool Function(
  RitualScheduleEvent event,
  String day,
);

/// 习惯域数据（习惯列表 + 打卡列表；两者同信封）。
class RitualHabitData {
  /// 构造习惯域数据。
  const RitualHabitData({required this.habits, required this.checkins});

  /// 习惯列表（`Habit.toMap()` 的形状）。
  final List<HabitRecord> habits;

  /// 打卡列表（`CheckIn.toMap()` 的形状）。
  final List<HabitCheckin> checkins;
}

/// 当日支出事实（整数分累加 + 笔数；由调用方按记账业务日期聚合）。
class RitualExpenseFact {
  /// 构造当日支出事实。
  const RitualExpenseFact({required this.expenseFen, required this.count});

  /// 当日支出合计（分）。
  final int expenseFen;

  /// 当日支出笔数。
  final int count;
}

/// 当日习惯打卡进度（已打卡数 / 应打卡数）。
class RitualHabitProgress {
  /// 构造当日习惯打卡进度。
  const RitualHabitProgress({required this.checked, required this.total});

  /// 今日已打卡的习惯数。
  final int checked;

  /// 今日应打卡的习惯数。
  final int total;
}

// ---------------------------------------------------------------------------
// 结果类型
// ---------------------------------------------------------------------------

/// 一条今日日程的当日切片（计件 + 当日时间块）。
class RitualScheduleSlice {
  /// 构建当日切片。
  const RitualScheduleSlice({
    required this.id,
    required this.title,
    required this.allDay,
    required this.startMinute,
    required this.endMinute,
    required this.linkedTodoId,
    this.reminder,
    this.reschedulable = false,
  });

  /// 事件 id。
  final String id;

  /// 事件标题。
  final String title;

  /// 是否全天事件（无开始时刻；只计件不计时长）。
  final bool allDay;

  /// 当日时间块起点（相对 00:00 的分钟数；全天 / 算不出时长时为 null）。
  final int? startMinute;

  /// 当日时间块终点（相对 00:00 的分钟数；全天 / 算不出时长时为 null）。
  final int? endMinute;

  /// 关联的待办 id（无关联为 null）。
  final String? linkedTodoId;

  /// 当前提醒配置（待办同形；null = 未配置）。只透传，不改写。
  final Map<String, dynamic>? reminder;

  /// 是否可在页面上「改期到明天」（评审 C13）：仅「非重复、单日、且开始日
  /// = 今天」的事件。重复日程改的是系列起点、跨天事件改的是整段，两者都
  /// 不会让今天这一场消失 → 页面不出按钮（只说明不在这里改期）。
  final bool reschedulable;

  /// 当日占用分钟数（算不出时长时为 0）。
  int get minutes {
    final start = startMinute;
    final end = endMinute;
    if (start == null || end == null) return 0;
    final span = end - start;
    return span <= 0 ? 0 : span;
  }
}

/// 日程域的晨间结果（X 与日程占用）。
class RitualScheduleSummary {
  /// 构建读到的结果。
  const RitualScheduleSummary({
    required this.state,
    required this.count,
    required this.occupiedMinutes,
    required this.untimedCount,
    required this.items,
  });

  /// 构建读失败结果（各项计数为 null，**不是 0**）。
  const RitualScheduleSummary.failed()
    : this(
        state: RitualDomainState.failed,
        count: null,
        occupiedMinutes: null,
        untimedCount: null,
        items: const <RitualScheduleSlice>[],
      );

  /// 读取状态。
  final RitualDomainState state;

  /// X = 今日发生的日程事件数（读失败为 null）。
  final int? count;

  /// 日程占用分钟数（读失败为 null）。
  final int? occupiedMinutes;

  /// 算不出时长的非全天事件数（读失败为 null）。
  final int? untimedCount;

  /// 今日发生的日程切片（读失败为空列表）。
  final List<RitualScheduleSlice> items;

  /// 是否读失败。
  bool get failed => state == RitualDomainState.failed;

  /// 今日日程关联的待办 id 集合（`linkedTodoId`）。
  Set<String> get linkedTodoIds {
    final out = <String>{};
    for (final item in items) {
      final id = item.linkedTodoId;
      if (id != null) out.add(id);
    }
    return out;
  }
}

/// 一条 Y 内待办的推荐位次信息。
class RitualTodoPick {
  /// 构建推荐条目。
  const RitualTodoPick({
    required this.id,
    required this.title,
    required this.dueISO,
    required this.dueTime,
    required this.overdue,
    required this.tier,
    required this.estimatedMinutes,
    required this.postponeCount,
    required this.createdAtMillis,
    this.reminder,
  });

  /// 待办 id。
  final String id;

  /// 待办标题。
  final String title;

  /// 到期日（`YYYY-MM-DD`）。
  final String dueISO;

  /// 截止时刻（`HH:mm`；null = 仅日期任务）。
  final String? dueTime;

  /// 是否已逾期（到期日早于今天）。
  final bool overdue;

  /// 推荐档位（1 = 已逾期、2 = 今日到期且带截止时刻、3 = 被今日日程关联、
  /// 4 = 其余）；**档位即优先级**，数值越大优先级越低。
  final int tier;

  /// 预估时长（分钟；null = 未填，按 0 计、不写回）。
  final int? estimatedMinutes;

  /// 连续顺延天数（供晚间卡如实展示；本模块只透传不改）。
  final int postponeCount;

  /// 创建时刻（毫秒；解析不出来时排到「创建晚」的一端）。
  final int createdAtMillis;

  /// 当前提醒配置（待办同形；null = 未配置）。供确认前展示与「不覆盖
  /// 用户显式配置」判断，本模块只透传、不改写。
  final Map<String, dynamic>? reminder;
}

/// 待办域的结果（Y、待办预估与 Top3）。
class RitualTodoSummary {
  /// 构建读到的结果。
  const RitualTodoSummary({
    required this.state,
    required this.dueTodayCount,
    required this.overdueCount,
    required this.estimateMinutes,
    required this.ranked,
  });

  /// 构建读失败结果（各项计数为 null，**不是 0**）。
  const RitualTodoSummary.failed()
    : this(
        state: RitualDomainState.failed,
        dueTodayCount: null,
        overdueCount: null,
        estimateMinutes: null,
        ranked: const <RitualTodoPick>[],
      );

  /// 读取状态。
  final RitualDomainState state;

  /// 今日到期未完成数（读失败为 null）。
  final int? dueTodayCount;

  /// 已逾期未完成数（读失败为 null）。
  final int? overdueCount;

  /// 待办预估分钟数（对 Y 全体求和；读失败为 null）。
  final int? estimateMinutes;

  /// Y 内全部待办按推荐位次排好序（读失败为空列表）。
  final List<RitualTodoPick> ranked;

  /// 是否读失败。
  bool get failed => state == RitualDomainState.failed;

  /// Y = 今日到期 + 已逾期未完成数（读失败为 null）。
  int? get dueCount {
    final today = dueTodayCount;
    final past = overdueCount;
    if (today == null || past == null) return null;
    return today + past;
  }

  /// Top3 = [ranked] 的前 [kRitualTopPickCount] 条。
  List<RitualTodoPick> get top3 =>
      ranked.take(kRitualTopPickCount).toList(growable: false);
}

/// 一条移走建议（只呈现事实；是否真移走由用户在卡片上点）。
class RitualMoveSuggestion {
  /// 构建移走建议。
  const RitualMoveSuggestion({
    required this.todo,
    required this.remainingOverloadMinutes,
  });

  /// 建议移走的待办（必在 Top3 内）。
  final RitualTodoPick todo;

  /// 移走本条（连同前面各条）之后仍超出可用窗口的分钟数（0 = 已排得下）。
  final int remainingOverloadMinutes;
}

/// 晨间规划的全部数字（X / Y / Z、日程占用、待办预估、空闲 N、Top3、
/// 超量与移走项）。
class RitualMorning {
  /// 构建晨间结果。
  const RitualMorning({
    required this.dateKey,
    required this.windowStartMinute,
    required this.windowEndMinute,
    required this.schedule,
    required this.todo,
    required this.habitState,
    required this.habitCount,
    required this.rawFreeMinutes,
    required this.estimateOnly,
    required this.unplannedDueCount,
    required this.moveSuggestions,
  });

  /// 「今天」（设备本地日，`YYYY-MM-DD`）。
  final String dateKey;

  /// 可用窗口起点（相对 00:00 的分钟数）。
  final int windowStartMinute;

  /// 可用窗口终点（相对 00:00 的分钟数）。
  final int windowEndMinute;

  /// 日程域结果（X 与日程占用）。
  final RitualScheduleSummary schedule;

  /// 待办域结果（Y、待办预估与 Top3）。
  final RitualTodoSummary todo;

  /// 习惯域读取状态。
  final RitualDomainState habitState;

  /// Z = 今日应打卡习惯数（读失败为 null）。
  final int? habitCount;

  /// 未归零的空闲分钟数（窗口 − 日程占用 − 待办预估；可为负）。
  final int rawFreeMinutes;

  /// 是否有域读失败（此时 N 是「按可读数据估算」）。
  final bool estimateOnly;

  /// 今日到期（非逾期）里不在 Top3 内的条数（件数辅提示用；设计 :319）。
  final int unplannedDueCount;

  /// 超量时的移走建议（未超量为空列表）。
  final List<RitualMoveSuggestion> moveSuggestions;

  /// 可用窗口分钟数。
  int get windowMinutes => windowEndMinute - windowStartMinute;

  /// 日程占用分钟数（读失败为 null）。
  int? get scheduleOccupiedMinutes => schedule.occupiedMinutes;

  /// 待办预估分钟数（读失败为 null）。
  int? get todoEstimateMinutes => todo.estimateMinutes;

  /// 空闲 N（分钟；负数归 0）。
  int get freeMinutes => rawFreeMinutes < 0 ? 0 : rawFreeMinutes;

  /// 是否超量（日程占用 + 待办预估 > 可用窗口）。
  bool get overloaded => rawFreeMinutes < 0;

  /// 超出可用窗口的分钟数（未超量为 0）。
  int get overloadMinutes => overloaded ? -rawFreeMinutes : 0;

  /// 习惯域是否读失败。
  bool get habitFailed => habitState == RitualDomainState.failed;
}

/// 晚间三句话的种类（体重 / 支出 / 习惯，顺序固定）。
enum RitualFactKind {
  /// 体重（当日最新一条）。
  weight,

  /// 支出（当日合计与笔数）。
  expense,

  /// 习惯（当日打卡数 / 应打卡数）。
  habit,
}

/// 晚间的一句话事实。
class RitualFactLine {
  /// 构建一句话事实。
  const RitualFactLine({
    required this.kind,
    required this.state,
    required this.text,
  });

  /// 种类。
  final RitualFactKind kind;

  /// 该域读取状态。
  final RitualDomainState state;

  /// 事实文本（只呈现事实，不评价）。
  final String text;
}

/// 晚间三句话的输入（每个域各一个读取结果）。
class RitualFactInput {
  /// 构建三句话的输入。
  const RitualFactInput({
    required this.weightTodayText,
    required this.expense,
    required this.habit,
  });

  /// 当日最新一条体重的值文本（如 `65.2kg`；当天没有记录传空串）。
  final RitualDomain<String> weightTodayText;

  /// 当日支出事实。
  final RitualDomain<RitualExpenseFact> expense;

  /// 当日习惯打卡进度。
  final RitualDomain<RitualHabitProgress> habit;
}

/// 晚间复盘的数字与三句话。
class RitualEvening {
  /// 构建晚间结果。
  const RitualEvening({
    required this.dateKey,
    required this.todosCompletedToday,
    this.completedTitles = const [],
    required this.schedulesEnded,
    required this.dueTodayCount,
    required this.dueItems,
    required this.habitCount,
    required this.habitsCheckedToday,
    required this.factLines,
  });

  /// 「今天」（设备本地日，`YYYY-MM-DD`）。
  final String dateKey;

  /// 当天完成待办数（待办域读失败为 null）。
  final int? todosCompletedToday;

  /// 与复盘计数使用同一组待办和日程。
  final List<String> completedTitles;

  /// 当天已结束日程数（日程域读失败为 null）。
  final int? schedulesEnded;

  /// B = 未完成且到期日为今天的项数（待办域读失败为 null）。
  final int? dueTodayCount;

  /// B 对应的条目（按推荐位次排序；供「明天继续」列出）。
  final List<RitualTodoPick> dueItems;

  /// 今日应打卡习惯数（习惯域读失败为 null）。
  final int? habitCount;

  /// 今日已打卡习惯数（习惯域读失败为 null）。
  final int? habitsCheckedToday;

  /// 三句话事实行（体重 / 支出 / 习惯；读失败的行如实标「读取失败」）。
  final List<RitualFactLine> factLines;

  /// A = 当天完成待办数 + 当天已结束日程数（任一域读失败为 null）。
  int? get completedCount {
    final todos = todosCompletedToday;
    final schedules = schedulesEnded;
    if (todos == null || schedules == null) return null;
    return todos + schedules;
  }

  /// 待办域是否读失败（B 与 [dueItems] 都数不出来 → 页面必须标「读取失败」，
  /// 不能把空列表说成「今天没有到期没完成的待办」）。
  bool get todoFailed => dueTodayCount == null;
}

// ---------------------------------------------------------------------------
// 公开函数
// ---------------------------------------------------------------------------

/// 算晨间规划的全部数字（X / Y / Z、日程占用、待办预估、空闲 N、Top3、
/// 超量与移走项）。
///
/// · [now] = 设备本地时刻（模块内部再 `toLocal()` 一次，取本地年月日当今天）；
/// · [repeatOccursOn] = 重复日程「某日是否发生」的注入回调（见文件头）；
/// · [schedule] / [dueTasks] / [habits] = 三个数据域的读取结果（读失败传
///   `RitualDomain.failed()`，不要传空列表）；
/// · [windowStartMinute] / [windowEndMinute] = 可用窗口（相对 00:00 的分钟
///   数，须满足 `0 ≤ start < end ≤ 1440`，否则抛 [ArgumentError] —— 配置
///   损坏在入口暴露，不静默换成默认窗口）。
RitualMorning computeMorningRitual({
  bool planning = false,
  required DateTime now,
  required RitualRepeatOccursOn repeatOccursOn,
  required RitualDomain<List<RitualScheduleEvent>> schedule,
  required RitualDomain<List<TodoTask>> dueTasks,
  required RitualDomain<RitualHabitData> habits,
  required int windowStartMinute,
  required int windowEndMinute,
}) {
  _checkWindow(windowStartMinute, windowEndMinute);
  final local = now.toLocal();
  final dateKey = todoFmtIso(local.year, local.month, local.day);
  final scheduleSummary = _scheduleSummaryOf(schedule, dateKey, repeatOccursOn);
  final todoSummary = _todoSummaryOf(
    dueTasks,
    dateKey,
    scheduleSummary.linkedTodoIds,
    planning: planning,
  );
  final habitFailed = habits.failed;
  final habitCount = habitFailed ? null : _habitTotalOf(habits.data!, dateKey);
  // 读失败的域按 0 参与估算（N 标「按可读数据估算」；分项行如实标读失败）。
  final occupied = scheduleSummary.occupiedMinutes ?? 0;
  final estimate = todoSummary.estimateMinutes ?? 0;
  final window = windowEndMinute - windowStartMinute;
  final rawFree = window - occupied - estimate;
  // 件数辅提示只数「今日到期未排入」（设计 :319）：Y 里的已逾期项即使不在
  // Top3 也不能说成「今日到期未排入」——所以用今天到期数减去 Top3 里今天
  // 到期（非逾期）的条数，而不是 dueCount − Top3 总条数（C9）。
  final topDueTodayCount = todoSummary.top3
      .where((RitualTodoPick pick) => !pick.overdue)
      .length;
  final dueTodayCount = todoSummary.dueTodayCount ?? 0;
  final unplannedDueCount = dueTodayCount > topDueTodayCount
      ? dueTodayCount - topDueTodayCount
      : 0;
  return RitualMorning(
    dateKey: dateKey,
    windowStartMinute: windowStartMinute,
    windowEndMinute: windowEndMinute,
    schedule: scheduleSummary,
    todo: todoSummary,
    habitState: habits.state,
    habitCount: habitCount,
    rawFreeMinutes: rawFree,
    estimateOnly: scheduleSummary.failed || todoSummary.failed || habitFailed,
    unplannedDueCount: unplannedDueCount,
    moveSuggestions: _moveSuggestionsOf(
      todoSummary,
      rawFree < 0 ? -rawFree : 0,
    ),
  );
}

/// 算晚间复盘的数字（A / B）与三句话事实行。
///
/// · [now] / [repeatOccursOn] / [schedule] / [dueTasks] / [habits] 同
///   [computeMorningRitual]；
/// · [completedTasks] = 待办域里已完成的条目（步骤 5 传 `scope:'done'`），
///   模块内只数 `doneAt` 落本地当日的；
/// · [weightTodayText] = 当日最新一条体重的值文本（无记录传空串）；
/// · [expense] = 当日支出事实。任一域读失败 → 对应计数为 null、对应事实
///   行如实标「读取失败」，其余域照常。
RitualEvening computeEveningRitual({
  required DateTime now,
  required RitualRepeatOccursOn repeatOccursOn,
  required RitualDomain<List<RitualScheduleEvent>> schedule,
  required RitualDomain<List<TodoTask>> dueTasks,
  required RitualDomain<List<TodoTask>> completedTasks,
  required RitualDomain<RitualHabitData> habits,
  required RitualDomain<String> weightTodayText,
  required RitualDomain<RitualExpenseFact> expense,
}) {
  final local = now.toLocal();
  final dateKey = todoFmtIso(local.year, local.month, local.day);
  final nowMinute = local.hour * 60 + local.minute;
  final scheduleSummary = _scheduleSummaryOf(schedule, dateKey, repeatOccursOn);
  final todoSummary = _todoSummaryOf(
    dueTasks,
    dateKey,
    scheduleSummary.linkedTodoIds,
  );
  final completed = completedTasks.data;
  final habitData = habits.data;
  final habitProgress = habitData == null
      ? const RitualDomain<RitualHabitProgress>.failed()
      : RitualDomain<RitualHabitProgress>.ok(
          _habitProgressOf(habitData, dateKey),
        );
  final done = completed == null ? null : _completedTodayOf(completed, dateKey);
  final ended = scheduleSummary.failed
      ? null
      : [
          for (final event in scheduleSummary.items)
            if (event.allDay ||
                (event.endMinute != null && event.endMinute! <= nowMinute))
              event.title,
        ];
  return RitualEvening(
    dateKey: dateKey,
    todosCompletedToday: done?.length,
    schedulesEnded: ended?.length,
    completedTitles: [...?done, ...?ended],
    dueTodayCount: todoSummary.dueTodayCount,
    dueItems: List<RitualTodoPick>.unmodifiable(<RitualTodoPick>[
      for (final pick in todoSummary.ranked)
        if (!pick.overdue) pick,
    ]),
    habitCount: habitProgress.data?.total,
    habitsCheckedToday: habitProgress.data?.checked,
    factLines: ritualFactLines(
      RitualFactInput(
        weightTodayText: weightTodayText,
        expense: expense,
        habit: habitProgress,
      ),
    ),
  );
}

/// 晚间三句话（体重 / 支出 / 习惯，顺序固定；只呈现事实，不评价）。
///
/// 当天没有记录 → 如实说「还没有 … 记录」；域读失败 → 该行如实标
/// 「读取失败」（[kRitualReadFailedText]），**不伪装成 0**。
List<RitualFactLine> ritualFactLines(RitualFactInput input) {
  return List<RitualFactLine>.unmodifiable(<RitualFactLine>[
    _weightLine(input.weightTodayText),
    _expenseLine(input.expense),
    _habitLine(input.habit),
  ]);
}

/// 分钟数 → 小时文本（保留 1 位小数，四舍五入；负数按 0）。
String ritualFormatHours(int minutes) {
  final safe = minutes < 0 ? 0 : minutes;
  final tenths = (safe + 3) ~/ 6;
  return '${tenths ~/ 10}.${tenths % 10} 小时';
}

/// 空闲 N 的分项（可展开；读失败的域如实标「读取失败」，不写成 0 小时）。
List<String> ritualFreeBreakdownLines(RitualMorning morning) {
  return List<String>.unmodifiable(<String>[
    '日程占用 ${_minutesText(morning.scheduleOccupiedMinutes)}',
    '待办预估 ${_minutesText(morning.todoEstimateMinutes)}',
  ]);
}

/// 超量提示文案（未超量为空串）。
///
/// 只呈现事实：占用 / 预估 / 超出窗口多少 + 建议移走的项名（设计 :318
/// 「排不下，建议把 XX 移到明天」）；有域读失败时该域写「读取失败」、末尾
/// 追加「按可读数据估算」。不出现任何评价词（工单 §5 纪律 #2）。
String ritualOverloadText(RitualMorning morning) {
  if (!morning.overloaded) return '';
  final names = <String>[
    for (final suggestion in morning.moveSuggestions) suggestion.todo.title,
  ];
  final parts = <String>[
    '$kRitualOverloadText：日程占用 '
        '${_minutesText(morning.scheduleOccupiedMinutes)}'
        ' + 待办预估 '
        '${_minutesText(morning.todoEstimateMinutes)}，'
        '超出可用窗口 ${ritualFormatHours(morning.overloadMinutes)}',
  ];
  if (names.isNotEmpty) parts.add('建议把 ${names.join('、')} 移到明天');
  if (morning.estimateOnly) parts.add(kRitualEstimateOnlyText);
  return parts.join('；');
}

/// 件数辅提示文案（Top3 外没有待办时为空串）。
///
/// 设计 :319「另有 N 项今日到期未排入今日计划」；待办域读失败时为空串
/// （数不出来就不提示，不猜）。
String ritualUnplannedText(RitualMorning morning) {
  if (morning.todo.failed) return '';
  final count = morning.unplannedDueCount;
  if (count <= 0) return '';
  return '另有 $count 项今日到期未排入今日计划';
}

// ---------------------------------------------------------------------------
// 内部：入口校验与取值
// ---------------------------------------------------------------------------

/// 分钟数 → 小时文本；读失败（null）如实标「读取失败」，不写成 0 小时。
String _minutesText(int? minutes) =>
    minutes == null ? kRitualReadFailedText : ritualFormatHours(minutes);

/// 可用窗口必须是 `0 ≤ start < end ≤ 1440`（配置损坏在入口暴露）。
void _checkWindow(int start, int end) {
  final valid = start >= 0 && start < end && end <= kRitualDayMinutes;
  if (!valid) throw ArgumentError('可用窗口非法：$start-$end');
}

/// 取字符串值（非字符串 → 空串；不 trim，保持存储原样）。
String _textOf(Object? value) => value is String ? value : '';

/// `HH:mm` → 相对 00:00 的分钟数（非法 → null，不猜）。
int? _minuteOfDay(Object? hhmm) {
  final normalized = todoNormalizeDueTime(hhmm);
  if (normalized == null) return null;
  final parts = normalized.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

/// `YYYY-MM-DD` → UTC 日序数（非法 → null）。
///
/// 判定规则与今天页用的 `parseIsoDate`（`lib/agent/date_utils.dart`）一致
/// （先 trim、按 `-` 切三段、月日按真实日历校验），另加年份 0–9999 的防御；
/// 返回 UTC 日序数而不是本地 `DateTime` —— 日期比较不受夏令时影响（与习惯
/// 域「按 UTC 日历日取序数、禁用 `difference().inDays`」同纪律）。
int? _dayOrdinal(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  final parts = text.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  if (y < 0 || y > 9999 || m < 1 || m > 12) return null;
  if (d < 1 || d > todoDaysInMonth(y, m)) return null;
  return DateTime.utc(y, m, d).millisecondsSinceEpoch ~/ todoMsPerDay;
}

/// 只有开始时刻时按 `estimatedMinutes` 推当日终点（算不出 → null）。
int? _estimatedEnd(int start, int? estimated) {
  if (estimated == null || estimated <= 0) return null;
  final rawEnd = start + estimated;
  return rawEnd > kRitualDayMinutes ? kRitualDayMinutes : rawEnd;
}

// ---------------------------------------------------------------------------
// 内部：日程
// ---------------------------------------------------------------------------

/// 日程是否落在 [dateKey]（与今天页时间轴的 `_eventOccursOn` 同口径）：
/// 重复事件 → 只认注入回调的当日发生场，**忽略 `endDate`**；单场事件 →
/// 按 `[startDate, endDate ?? startDate]` 的日期跨度归属；结束日非法 →
/// 只在开始日出现。
bool _occursOn(
  RitualScheduleEvent event,
  String dateKey,
  RitualRepeatOccursOn repeatOccursOn,
) {
  final repeat = event['repeat'];
  if (repeat is String && repeat != 'none') {
    return repeatOccursOn(event, dateKey);
  }
  final day = _dayOrdinal(dateKey);
  final start = _dayOrdinal(event['startDate']);
  if (day == null || start == null) return false;
  final rawEnd = event['endDate'];
  final endText = rawEnd is String ? rawEnd.trim() : '';
  if (endText.isEmpty) return day == start;
  final end = _dayOrdinal(endText);
  if (end == null || end < start) return day == start;
  return day >= start && day <= end;
}

/// 日程 → 当日切片（与今天页时间轴的 `_scheduleOutcome` 逐分支同口径）。
///
/// 返回的切片恒非 null：全天 / 算不出时长的事件 `startMinute` 与
/// `endMinute` 均为 null（只计件、`minutes` 为 0）。
RitualScheduleSlice _sliceOf(RitualScheduleEvent event, String dateKey) {
  final id = _textOf(event['id']);
  final title = _textOf(event['title']);
  final linked = event['linkedTodoId'];
  final linkedTodoId = linked is String && linked.isNotEmpty ? linked : null;
  // C13：只有「非重复 + 单日 + 开始日就是今天」的事件，改期到明天才会让
  // 今天这一场真正消失；重复 / 跨天事件只说明不在此改期。
  final rawRepeat = event['repeat'];
  final repeating = rawRepeat is String && rawRepeat != 'none';
  final rawStartDate = event['startDate'];
  final startDateText = rawStartDate is String ? rawStartDate.trim() : '';
  final rawEndDate = event['endDate'];
  final endDateText = rawEndDate is String ? rawEndDate.trim() : '';
  final reschedulable =
      !repeating &&
      startDateText == dateKey &&
      (endDateText.isEmpty || endDateText == startDateText);
  RitualScheduleSlice make({bool allDay = false, int? start, int? end}) {
    return RitualScheduleSlice(
      id: id,
      title: title,
      allDay: allDay,
      startMinute: start,
      endMinute: end,
      linkedTodoId: linkedTodoId,
      reminder: todoNormalizeReminder(event['reminder']),
      reschedulable: reschedulable,
    );
  }

  final rawStart = event['startTime'];
  if (rawStart is! String || rawStart.trim().isEmpty) {
    return make(allDay: true);
  }
  final start = _minuteOfDay(rawStart);
  final day = _dayOrdinal(dateKey);
  final startDay = _dayOrdinal(event['startDate']);
  final endDay = _dayOrdinal(endDateText);
  final rawEnd = event['endTime'];
  final endTimeText = rawEnd is String ? rawEnd.trim() : '';
  final end = endTimeText.isEmpty ? null : _minuteOfDay(endTimeText);
  if (start == null ||
      day == null ||
      startDay == null ||
      (endDateText.isNotEmpty && endDay == null) ||
      (endDay != null && endDay < startDay) ||
      (endTimeText.isNotEmpty && end == null)) {
    return make();
  }
  final estimated = todoNormalizeEstimatedMinutes(event['estimatedMinutes']);

  if (repeating) {
    // 重复日程只展开当日发生场；endDate 既不作系列终点、也不参与当日块
    // 长度（否则「每周 09:00–10:00 + 远期 endDate」会被算成 09:00–24:00）。
    if (end != null) {
      if (end == start) return make();
      return make(start: start, end: end > start ? end : kRitualDayMinutes);
    }
    final estimatedEnd = _estimatedEnd(start, estimated);
    if (estimatedEnd == null) return make();
    return make(start: start, end: estimatedEnd);
  }

  // 单场：按日期跨度裁两侧 —— 开始日从 startTime 起、结束日到 endTime 止、
  // 中间整日全覆盖。
  final spanEnd = endDay ?? startDay;
  if (day < startDay || day > spanEnd) return make();
  final firstDay = day == startDay;
  final lastDay = day == spanEnd;
  if (firstDay && lastDay) {
    if (end != null) {
      if (end <= start) return make();
      return make(start: start, end: end);
    }
    final estimatedEnd = _estimatedEnd(start, estimated);
    if (estimatedEnd == null) return make();
    return make(start: start, end: estimatedEnd);
  }
  final blockStart = firstDay ? start : 0;
  final int blockEnd;
  if (!lastDay) {
    blockEnd = kRitualDayMinutes;
  } else if (end != null) {
    blockEnd = end;
  } else if (estimated != null && estimated > 0) {
    final offset = kRitualDayMinutes * (day - startDay);
    final estimatedEnd = start + estimated - offset;
    blockEnd = estimatedEnd <= 0
        ? 0
        : (estimatedEnd > kRitualDayMinutes ? kRitualDayMinutes : estimatedEnd);
  } else {
    return make();
  }
  return make(start: blockStart, end: blockEnd);
}

/// 日程域 → X 与日程占用（读失败 → 各项为 null）。
RitualScheduleSummary _scheduleSummaryOf(
  RitualDomain<List<RitualScheduleEvent>> schedule,
  String dateKey,
  RitualRepeatOccursOn repeatOccursOn,
) {
  final events = schedule.data;
  if (events == null) return const RitualScheduleSummary.failed();
  final items = <RitualScheduleSlice>[];
  var occupied = 0;
  var untimed = 0;
  for (final event in events) {
    if (!_occursOn(event, dateKey, repeatOccursOn)) continue;
    final slice = _sliceOf(event, dateKey);
    items.add(slice);
    occupied += slice.minutes;
    if (!slice.allDay && slice.minutes <= 0) untimed += 1;
  }
  return RitualScheduleSummary(
    state: RitualDomainState.ok,
    count: items.length,
    occupiedMinutes: occupied,
    untimedCount: untimed,
    items: List<RitualScheduleSlice>.unmodifiable(items),
  );
}

// ---------------------------------------------------------------------------
// 内部：待办
// ---------------------------------------------------------------------------

/// 待办 → 推荐条目（档位：1 已逾期、2 今日到期带截止时刻、3 被今日日程
/// 关联、4 其余）。
RitualTodoPick _pickOf(
  TodoTask task, {
  required String due,
  required bool overdue,
  required int? estimated,
  required Set<String> linkedTodoIds,
}) {
  final dueTime = todoNormalizeDueTime(task['dueTime']);
  var tier = 4;
  if (overdue) {
    tier = 1;
  } else if (dueTime != null) {
    tier = 2;
  } else if (linkedTodoIds.contains(task['id'])) {
    tier = 3;
  }
  final created = todoToDate(task['createdAt']);
  return RitualTodoPick(
    id: _textOf(task['id']),
    title: _textOf(task['title']),
    dueISO: due,
    dueTime: dueTime,
    overdue: overdue,
    tier: tier,
    estimatedMinutes: estimated,
    postponeCount: todoNormalizePostponeCount(task['postponeCount']),
    createdAtMillis: created == null
        ? _kRitualUnknownCreatedAt
        : created.millisecondsSinceEpoch,
    reminder: todoNormalizeReminder(task['reminder']),
  );
}

/// 推荐排序：档位升序（已逾期 > 今日到期带截止 > 关联 > 其余）→ 创建早
/// 者 → id 升序（保证结果确定）。
int _compareForRanking(RitualTodoPick a, RitualTodoPick b) {
  final byTier = a.tier.compareTo(b.tier);
  if (byTier != 0) return byTier;
  final byCreated = a.createdAtMillis.compareTo(b.createdAtMillis);
  if (byCreated != 0) return byCreated;
  return a.id.compareTo(b.id);
}

/// 移走排序（越靠前越先移）：档位低者 → 同档预估更长者 → 创建晚者 →
/// id 降序。
int _compareForMoving(RitualTodoPick a, RitualTodoPick b) {
  final byTier = b.tier.compareTo(a.tier);
  if (byTier != 0) return byTier;
  final byEstimate = (b.estimatedMinutes ?? 0).compareTo(
    a.estimatedMinutes ?? 0,
  );
  if (byEstimate != 0) return byEstimate;
  final byCreated = b.createdAtMillis.compareTo(a.createdAtMillis);
  if (byCreated != 0) return byCreated;
  return b.id.compareTo(a.id);
}

/// 待办域 → Y、待办预估与推荐序列（读失败 → 各项为 null）。
///
/// 只计未完成且到期日 ≤ 今天的条目（今日到期 + 已逾期，与简报待办块同
/// 口径）；预估对 Y 全体求和（见文件头）。
RitualTodoSummary _todoSummaryOf(
  RitualDomain<List<TodoTask>> dueTasks,
  String dateKey,
  Set<String> linkedTodoIds, {
  bool planning = false,
}) {
  final tasks = dueTasks.data;
  if (tasks == null) return const RitualTodoSummary.failed();
  final ranked = <RitualTodoPick>[];
  final later = <RitualTodoPick>[];
  var dueToday = 0;
  var overdue = 0;
  var estimate = 0;
  for (final task in tasks) {
    final due = task['dueISO'];
    if (task['done'] == true) continue;
    if (planning && linkedTodoIds.contains(task['id'])) continue;
    if (due is! String || due.isEmpty || due.compareTo(dateKey) > 0) {
      if (planning) {
        later.add(
          _pickOf(
            task,
            due: due is String ? due : '',
            overdue: false,
            estimated: todoNormalizeEstimatedMinutes(task['estimatedMinutes']),
            linkedTodoIds: linkedTodoIds,
          ),
        );
      }
      continue;
    }
    final isOverdue = due.compareTo(dateKey) < 0;
    if (isOverdue) {
      overdue += 1;
    } else {
      dueToday += 1;
    }
    final estimated = todoNormalizeEstimatedMinutes(task['estimatedMinutes']);
    estimate += estimated ?? 0;
    ranked.add(
      _pickOf(
        task,
        due: due,
        overdue: isOverdue,
        estimated: estimated,
        linkedTodoIds: linkedTodoIds,
      ),
    );
  }
  ranked.sort(_compareForRanking);
  ranked.addAll(later);
  return RitualTodoSummary(
    state: RitualDomainState.ok,
    dueTodayCount: dueToday,
    overdueCount: overdue,
    estimateMinutes: estimate,
    ranked: List<RitualTodoPick>.unmodifiable(ranked),
  );
}

/// 超量时的移走建议：只在 Top3 里选，列 1–2 项（移走第 1 项后仍超量才列
/// 第 2 项）；没有预估时长的条目移走不解决「排不下」，不列。
List<RitualMoveSuggestion> _moveSuggestionsOf(
  RitualTodoSummary todo,
  int overloadMinutes,
) {
  final out = <RitualMoveSuggestion>[];
  if (overloadMinutes > 0) {
    final candidates = List<RitualTodoPick>.of(todo.top3)
      ..sort(_compareForMoving);
    var remaining = overloadMinutes;
    for (final pick in candidates) {
      if (remaining <= 0 || out.length >= kRitualMoveSuggestionMax) break;
      final minutes = pick.estimatedMinutes ?? 0;
      if (minutes <= 0) continue;
      remaining -= minutes;
      out.add(
        RitualMoveSuggestion(
          todo: pick,
          remainingOverloadMinutes: remaining < 0 ? 0 : remaining,
        ),
      );
    }
  }
  return List<RitualMoveSuggestion>.unmodifiable(out);
}

/// 按设备本地日筛出当天完成的待办。
List<String> _completedTodayOf(List<TodoTask> tasks, String dateKey) {
  final titles = <String>[];
  for (final task in tasks) {
    if (task['done'] != true) continue;
    final local = todoToDate(task['doneAt'])?.toLocal();
    if (local != null &&
        todoFmtIso(local.year, local.month, local.day) == dateKey) {
      titles.add(task['title'] as String? ?? '待办');
    }
  }
  return titles;
}

// ---------------------------------------------------------------------------
// 内部：习惯
// ---------------------------------------------------------------------------

/// 习惯的创建本地日（缺 / 坏 → 空串 = 与今天页同口径，照样计入）。
String _habitCreatedOn(HabitRecord habit) {
  final created = habit['createdAtLocalDay'];
  return created is String ? created : '';
}

/// Z = `createdAtLocalDay` ≤ 今天的习惯数。
int _habitTotalOf(RitualHabitData data, String dateKey) {
  var total = 0;
  for (final habit in data.habits) {
    if (_habitCreatedOn(habit).compareTo(dateKey) <= 0) total += 1;
  }
  return total;
}

/// 当日习惯打卡进度（应打卡数 = Z，已打卡数按 `dateKey` 精确匹配）。
RitualHabitProgress _habitProgressOf(RitualHabitData data, String dateKey) {
  final checkedIds = {
    for (final c in data.checkins)
      if (c['dateKey'] == dateKey && c['habitId'] is String)
        c['habitId'] as String,
  };
  var checked = 0;
  var total = 0;
  for (final habit in data.habits) {
    if (_habitCreatedOn(habit).compareTo(dateKey) > 0) continue;
    total += 1;
    if (checkedIds.contains(habit['id'])) checked += 1;
  }
  return RitualHabitProgress(checked: checked, total: total);
}

// ---------------------------------------------------------------------------
// 内部：晚间三句话
// ---------------------------------------------------------------------------

/// 读失败的事实行（如实标「读取失败」，不伪装成 0）。
RitualFactLine _failedLine(RitualFactKind kind, String label) {
  return RitualFactLine(
    kind: kind,
    state: RitualDomainState.failed,
    text: '$label：$kRitualReadFailedText',
  );
}

/// 分 → 元（两位小数；与简报 `BriefingCopy.yuan` 同算法）。
String _yuan(int fen) {
  final negative = fen < 0;
  final abs = negative ? -fen : fen;
  final text = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
  return negative ? '-$text' : text;
}

/// 体重一句话（当日最新一条的值文本）。
RitualFactLine _weightLine(RitualDomain<String> weight) {
  if (weight.failed) return _failedLine(RitualFactKind.weight, '体重');
  final text = weight.data!.trim();
  return RitualFactLine(
    kind: RitualFactKind.weight,
    state: RitualDomainState.ok,
    text: text.isEmpty ? '今天还没有体重记录' : '今日体重 $text',
  );
}

/// 支出一句话（当日支出合计与笔数）。
RitualFactLine _expenseLine(RitualDomain<RitualExpenseFact> expense) {
  if (expense.failed) return _failedLine(RitualFactKind.expense, '支出');
  final fact = expense.data!;
  final text = fact.count <= 0
      ? '今天还没有支出记录'
      : '今日支出 ${_yuan(fact.expenseFen)} 元 · ${fact.count} 笔';
  return RitualFactLine(
    kind: RitualFactKind.expense,
    state: RitualDomainState.ok,
    text: text,
  );
}

/// 习惯一句话（当日打卡数 / 应打卡数）。
RitualFactLine _habitLine(RitualDomain<RitualHabitProgress> habit) {
  if (habit.failed) return _failedLine(RitualFactKind.habit, '习惯');
  final progress = habit.data!;
  final text = progress.total <= 0
      ? '今天没有要打卡的习惯'
      : '今日习惯打卡 ${progress.checked} / ${progress.total}';
  return RitualFactLine(
    kind: RitualFactKind.habit,
    state: RitualDomainState.ok,
    text: text,
  );
}
