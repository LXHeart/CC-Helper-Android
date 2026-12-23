// ============================================================================
// agent/daily_ritual.dart —— 每日规划仪式聚合层（P1-A · PA-2A 步骤 5）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//     §3 步骤 5、§4 测试 5、§5 纪律对照 #1 / #3 / #4 / #6 / #8 / #9 / #10 / #11；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第二章 §3.1 触发时间 / 触发条件 / 频控 / 开关、§3.2 标题行 / 确认动作 /
//     晚间复盘卡、§3.3 读失败处理、§3.4 顺延与改期的落库规则、§4 行为纪律；
//     总则「不说谎」。
//
// 【职责】本地聚合、零网络、不调 LLM（PRO-AC-15）；只做三件事：
//   ① 出草稿：[LocalDailyRitualBuilder.build] 逐域现读 → 交纯计算模块
//      `core_logic/ritual/daily_ritual_logic.dart` → 配标题行整句。
//      **只读不写**：不写待办 / 日程 / 提醒，不写草稿键，不发通知
//      （设计 §4 第 1 条「确认前不写任何字段、不发任何通知」）。
//   ② 频控：[DailyRitualFrequency]（晨 / 晚各一枚键，键 = 本地日）。
//   ③ 用户确认后的三个动作 —— **本文件唯一会写的入口**，全部经命令层：
//      [LocalDailyRitualBuilder.confirmPlan]（落提醒）/
//      [LocalDailyRitualBuilder.postponeTodo]（顺延）/
//      [LocalDailyRitualBuilder.rescheduleSchedule]（改期）。
//
// 【轻偏好】键常量在 [DailyRitualPrefKeys]（供步骤 6 / 7 消费），默认值见
//   文件常量区；值的解析只有 [DailyRitualSettings.resolve] 一处（未设置 /
//   非法回默认，与既有轻偏好同口径）。本文件**不 import settings 层**
//   （`settings_store.dart` 已 import `agent/briefing.dart`，反向会成环）：
//   频控与设置的轻偏好读写由步骤 7 仿 `SettingsBriefingFrequency` 接。
//
// 【取数口径】
//   · 「今天」= 注入时钟的**设备本地日**；一次 build 只取一次时钟（计算模块
//     的 dateKey 与晚间当日归属都取这一次，跨午夜不串日）。
//   · 待办：经 `services.todoCommands.store.loadState()` 读 L1 全量，再按
//     `PersistedTodoRepository._inScope` 同口径归属（今日到期 ∪ 已逾期 /
//     已完成）。⚠️ 不走 `services.todo.list()`：工具层 `TodoRecord` 没有
//     `postponeCount`，晚间卡「已顺延 N 天」会恒为 0（说谎）。
//   · 日程 / 习惯：经各自命令层的 store 读全量。命令层未接（过渡期内存
//     服务包）或读不出来 → 该域**读失败**（与简报运动块同款），不伪装成
//     空库。
//   · 体重：当日最新一条（`weight.latest(dateKey:)`），值文本的算法与简报
//     体重块同款；支出：当日支出合计（整数分累加）与笔数（只数支出方向）。
//   · 任一域读失败 → 该域如实标「读取失败」、其余域照常、空闲 N 标
//     「按可读数据估算」——由计算模块落地；这里只保证读失败传
//     `RitualDomain.failed()`，**不传空列表**。
//
// 【确认与提醒】
//   · 默认提醒配置 = [kRitualDefaultReminder]（`mode:'atDeadline'`：待办 /
//     日程的截止 / 开始时刻准点提醒），形状与 `kScheduleDefaultReminder`
//     同形；**不沿用**待办新建默认 `kTodoNewTaskDefaultReminder`
//     （`mode:'default'`，全局提前量）。
//   · 逐件落库、逐件回码，**不做跨件事务**（待办与日程是两个存储键，无法
//     原子）：一件失败不回滚其余件，结果里每件如实带 `CommandOutcome`。
//   · 用户没在卡片上改提醒时：该件原有 `reminder`（含用户显式配过的）**原样
//     保留**；「未显式配置」= `null` **或** `mode:'default'`（新建待办的缺省
//     配置，AD-018 由 `TodoCommands.add` / 待办工具恒写）——这两种落到
//     [kRitualDefaultReminder]，但**只替换 `mode`、其余键（`sound` /
//     `occurrence`）原样保留**（评审 M4）。确认结果逐件带回最终使用的提醒
//     配置（[RitualConfirmResult.reminder]），页面上也逐件显示当前提醒与
//     来源（「未配置 → 确认后设为截止准点」）。
//     ⚠️ 设计 :289 还写「用户可在卡片上改」：本批卡片没有改提醒入口，
//     属未交付项，需产品拍板是补入口还是保留「显式配置不覆盖」。
//     ⚠️ 2026-12-14 产品裁决：本批不做卡片编辑入口；已有数据通路
//     （`confirmPlan(reminder:)` / `RitualPlanItem.reminder`）保留，将来补
//     UI 不需要改存储与命令层；「显式配置不覆盖」按上面口径执行。
//     ⚠️ 把 `mode:'default'` 一律视为「未显式配置」，是**主会话按工单步骤 5
//     （「不沿用 `kTodoNewTaskDefaultReminder`」）的读法，用户尚未确认**：
//     数据中心表单的「按产品默认策略」是与「跟随全局（未单独配置）」并列的
//     **显式选项**（`data_center/module_form_page.dart` 的提醒选项），payload =
//     `{mode:'default', sound:<用户选>}`；按本口径确认后这条显式选择也落
//     atDeadline——**但只改 `mode`、声音不重置**（`sound` 原样保留，评审 M4）。
//     要彻底区分「命令层自动写入的 default」与「用户显式选的 default」需要
//     新增来源字段，本批不做。
//
// 【顺延 / 改期】只走命令层，本文件不碰 store 的写口：
//   · 顺延 = `TodoCommands.edit(id, {'dueISO': 明天})`（明天 = 今天 + 1）。
//     `deadlineRevision` / `postponeCount` 的 +1 与提醒重算
//     （`planOf` → `planTodoReminder`）都在命令层；这里**原样透传**它返回的
//     `task` 与 `plan`，不另起提醒计算管线。
//   · 改期 = `ScheduleCommands.update(id, startDate: +1 天, endDate: 有则
//     +1 天)`；时刻不传（保持原值）、`linkedTodoId` 不传（关联待办不同步
//     改期，设计 §3.4）。
//
// 【口径来由】（工单 / 设计没写明或两处不一致时，这里的取法与理由）
//   · 晚间标题行把设计 :291 的「顺延了 B」写成「B 件今天到期没完成」：B 的
//     定义（设计 :291、工单步骤 3）是「当天未完成且到期日为今天的项数」，
//     这些项此刻**还没顺延**（顺延是用户逐条点的动作，设计 §4 第 4 条）；
//     照抄会让人以为系统已经自动顺延。
//     ⚠️ 这是设计文档自相矛盾处的取舍，属主会话的读法、**不是用户的决定**
//     （用户尚未确认；设计 :291 模板句待用户确认后另行修订）。
//   · 顺延目标日 = **今天 + 1**（不是「到期日 + 1」）：按钮语义是「明天
//     继续」，已逾期多日的任务顺延后应落到明天，而不是仍落在过去。
//   · 确认落提醒**不覆盖用户显式配置**：用户在卡片上改过（
//     [RitualPlanItem.reminder] / `confirmPlan(reminder:)`）→ 按改后的写；
//     没改 → 原有 `reminder` 原样保留；原本未配置（null 或 `mode:'default'`）
//     → 用默认准点提醒（评审 M1），其中 `mode:'default'` 只换 `mode`、
//     `sound` / `occurrence` 保留（评审 M4）。`mode:'default'` 按「未显式
//     配置」处理是主会话按工单步骤 5 的读法、用户尚未确认（见上「确认与
//     提醒」）。
//     ⚠️ 设计 :289「用户可在卡片上改」的入口本批未做（见上「确认与提醒」）；
//     是否保留「显式配置」需产品拍板（评审 C3），本批取保留。
//   · 重复日程的改期按工单字面执行（`startDate` +1 天 = 系列起点平移）：
//     系列起点早于今天时，+1 天后今天这一场照常发生。**页面层已按评审 C13
//     收紧**：只有「非重复、单日、开始日 = 今天」的日程给「改期到明天」，
//     重复 / 跨天事件只说明不改期；本层方法保留通用写口，不另造“删单场”语义。
//
// 【不在本文件】触发与推送（步骤 6）、设置页读写接线（步骤 7）、今日规划页
//   版式 / 勾选 / 逐条「明天继续」入口与草稿键落盘（步骤 8）。
// ============================================================================

import '../core_logic/habit/habit.dart' show HabitCheckin, HabitRecord;
import '../core_logic/ritual/daily_ritual_logic.dart';
import '../core_logic/ritual/plan_placement.dart';
import '../core_logic/todo/todo.dart'
    show TodoTask, todoAddDaysIso, todoIsRealDate, todoNormalizeReminder;
import '../notify/dnd_window.dart' show parseHhMmToMinute;
import '../storage/daily_plan_store.dart'
    show DailyPlanItem, DailyPlanStore, DailyPlanWriteResult;
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/storage_service.dart'
    show HabitsStore, ScheduleStore, TodoStore;
import 'cards.dart';
import 'commands/command_outcome.dart';
import 'commands/schedule_commands.dart'
    show PlanScheduleEntry, errScheduleStartDateInvalid;
import 'commands/todo_commands.dart' show errAlreadyDone;
import 'data_repositories.dart';
import 'date_utils.dart';
import 'domain_models.dart' show LedgerDirection;
import 'schedule_rules.dart'
    show scheduleDayBlocksOf, scheduleOccurrencesInRange;
import 'tools/weight_tools.dart' show kWeightUnitFactors, weightUnitLabel;

// ---------------------------------------------------------------------------
// 轻偏好：键常量与默认值（步骤 6 / 7 消费）
// ---------------------------------------------------------------------------

/// 每日规划仪式的轻偏好键（**集中登记**；与 `SettingsPrefKeys` 同风格）。
///
/// 前五枚是设置项（步骤 7 读写），后两枚是频控日（经 [DailyRitualFrequency]
/// 读写）。
class DailyRitualPrefKeys {
  const DailyRitualPrefKeys._();

  /// 「每日规划仪式」开关（关 = 晨晚整段跳过；未设置 → 开）。
  static const String enabled = 'cc_helper.ritual_enabled';

  /// 晨间规划推送时刻（`HH:mm`）。
  static const String morningPushTime = 'cc_helper.ritual_morning_push_time';

  /// 晚间复盘推送时刻（`HH:mm`）。
  static const String eveningPushTime = 'cc_helper.ritual_evening_push_time';

  /// 可用窗口起点（`HH:mm`）。
  static const String windowStart = 'cc_helper.ritual_window_start';

  /// 可用窗口终点（`HH:mm`）。
  static const String windowEnd = 'cc_helper.ritual_window_end';

  /// 晨间规划的**频控日**（本地自然日 `YYYY-MM-DD`；每自然日一次）。
  static const String morningSentDate = 'cc_helper.ritual_morning_sent_date';

  /// 晚间复盘的**频控日**（本地自然日 `YYYY-MM-DD`；每自然日一次）。
  static const String eveningSentDate = 'cc_helper.ritual_evening_sent_date';
}

/// 仪式开关的默认值（**开**；设计 §3.1）。
const bool kRitualDefaultEnabled = true;

/// 晨间规划推送时刻的默认值（`HH:mm`；设计 §3.1「07:30」）。
const String kRitualDefaultMorningPushTime = '07:30';

/// 晚间复盘推送时刻的默认值（`HH:mm`；设计 §3.1「20:00」）。
const String kRitualDefaultEveningPushTime = '20:00';

/// 可用窗口起点的默认值（`HH:mm`；设计 §3.3「08:00–22:00」）。
const String kRitualDefaultWindowStart = '08:00';

/// 可用窗口终点的默认值（`HH:mm`；设计 §3.3「08:00–22:00」）。
const String kRitualDefaultWindowEnd = '22:00';

// ---------------------------------------------------------------------------
// 提醒默认值、原因码、动作 id
// ---------------------------------------------------------------------------

/// 仪式确认落提醒的**默认配置**：待办 / 日程的截止 / 开始时刻准点提醒。
///
/// 与 `kScheduleDefaultReminder`（`agent/schedule_rules.dart`）同形；
/// **不沿用**待办新建默认 `kTodoNewTaskDefaultReminder`（`mode:'default'`
/// → 按全局设置提前，`agent/commands/todo_commands.dart`）—— 仪式自定默认
/// （设计 §3.2「默认“开始 / 截止时刻准点提醒”」）。它只约束 `mode`：确认时
/// 若是覆盖到 `mode:'default'` 的原有配置，其余键（`sound` / `occurrence`）
/// 保留（评审 M4），落库后由命令层补 `sound`（无显式声音时 = `inherit`）。
const Map<String, dynamic> kRitualDefaultReminder = <String, dynamic>{
  'mode': 'atDeadline',
};

/// 提醒配置 → 一句中性事实（确认前展示「这件现在是什么提醒、确认后会写成
/// 什么」，评审 C3）。
///
/// [reminder] 为 null / shape 不合法 → 「未配置（确认后设为截止时刻准点）」。
String ritualReminderLabel(Map<String, dynamic>? reminder) {
  final normalized = todoNormalizeReminder(reminder);
  if (normalized == null) return '未配置（确认后设为截止时刻准点）';
  final mode = normalized['mode'];
  switch (mode) {
    case 'atDeadline':
      return '截止时刻准点';
    case 'off':
      return '已关闭';
    case 'default':
      return '按全局默认提前量';
    case 'offset':
      return switch (normalized['offset']) {
        '10m' => '提前 10 分钟',
        '1h' => '提前 1 小时',
        '1d' => '提前 1 天',
        '7d' => '提前 7 天',
        _ => '按提前量',
      };
    case 'custom':
      final at = normalized['customAt'];
      if (at is Map) {
        return '自定义 ${at['dateKey']} ${at['time']}';
      }
      return '自定义时刻';
    default:
      return '提醒关闭';
  }
}

/// 确认**前**展示用的提醒标签：这件现在是什么提醒 + 确认后会写成什么。
///
/// 与 [ritualReminderLabel] 的唯一差别：`mode:'default'`（新建待办的缺省
/// 配置，AD-018）在仪式确认时按「未显式配置」处理 → 会落 `atDeadline`，
/// 故标签同时说明确认后的结果（评审 M1：不能让用户以为确认也会沿用
/// 「按全局默认提前量」）。其余取值原样走 [ritualReminderLabel]。
String ritualPickReminderLabel(Map<String, dynamic>? reminder) {
  final normalized = todoNormalizeReminder(reminder);
  if (normalized != null && normalized['mode'] == 'default') {
    return '按全局默认提前量（确认后设为截止时刻准点）';
  }
  return ritualReminderLabel(normalized);
}

/// 原因码：仪式所需的命令层未接入（服务包没带 `todoCommands` /
/// `scheduleCommands`）—— 如实失败，不降级直写存储。
const String errRitualUnavailable = 'ritual_unavailable';

/// 原因码：一次确认的件数超过 [kRitualTopPickCount]（整次拒绝、不写）。
const String errRitualTooManyItems = 'ritual_too_many_items';

/// 原因码：条目的当前状态不允许本动作（待办没有到期日却要落提醒 / 到期日
/// 不早于明天却要顺延 / 日程的结束日算不出次日）—— 不写。
const String errRitualItemInvalid = 'ritual_item_invalid';

/// 原因码：规划草稿选中项在保存前被另一入口完成或删除 —— 草稿保留、提示重读。
const String errRitualItemChanged = 'ritual_item_changed';

/// 仪式卡 · 「确认今日计划」动作 id（点击才落提醒）。
const String ritualConfirmActionId = 'ritual_confirm';

/// 仪式卡 · 「查看今日规划」动作 id（落今日规划页）。
const String ritualOpenPlanActionId = 'ritual_open_plan';

/// 「确认今日计划」动作 payload 里的待办 id 列表键。
const String ritualTodoIdsPayloadKey = 'todoIds';

// ---------------------------------------------------------------------------
// 设置值对象
// ---------------------------------------------------------------------------

/// 默认窗口起点（08:00）的分钟数。
const int _kDefaultWindowStartMinute = 8 * 60;

/// 默认窗口终点（22:00）的分钟数。
const int _kDefaultWindowEndMinute = 22 * 60;

/// 分钟数 → `HH:mm`（[minute] 为 null → 用 [fallback]）。
String _hhmmOf(int? minute, String fallback) {
  if (minute == null) return fallback;
  final hour = (minute ~/ 60).toString().padLeft(2, '0');
  final rest = (minute % 60).toString().padLeft(2, '0');
  return '$hour:$rest';
}

/// 每日规划仪式的设置（开关 / 晨晚推送时刻 / 可用窗口）。
///
/// 只能经 [DailyRitualSettings.defaults] 或 [DailyRitualSettings.resolve]
/// 得到 → 时刻恒为合法 `HH:mm`、窗口恒满足 `起点 < 终点`。
class DailyRitualSettings {
  const DailyRitualSettings._({
    required this.enabled,
    required this.morningPushTime,
    required this.eveningPushTime,
    required this.windowStart,
    required this.windowEnd,
  });

  /// 解析轻偏好里的原始值：**未设置 / 非法回默认**（与既有轻偏好同口径）。
  ///
  /// · 时刻接受 `H:mm` 这类写法，输出一律规范成 `HH:mm`；
  /// · 窗口任一端非法 → 该端回默认；两端都合法但 `起点 ≥ 终点` → **整段**
  ///   回默认窗口（不带着非法窗口去算空闲 N）。
  factory DailyRitualSettings.resolve({
    bool? enabled,
    String? morningPushTime,
    String? eveningPushTime,
    String? windowStart,
    String? windowEnd,
  }) {
    final start = parseHhMmToMinute(windowStart) ?? _kDefaultWindowStartMinute;
    final end = parseHhMmToMinute(windowEnd) ?? _kDefaultWindowEndMinute;
    final windowValid = start < end;
    return DailyRitualSettings._(
      enabled: enabled ?? kRitualDefaultEnabled,
      morningPushTime: _hhmmOf(
        parseHhMmToMinute(morningPushTime),
        kRitualDefaultMorningPushTime,
      ),
      eveningPushTime: _hhmmOf(
        parseHhMmToMinute(eveningPushTime),
        kRitualDefaultEveningPushTime,
      ),
      windowStart: windowValid
          ? _hhmmOf(start, kRitualDefaultWindowStart)
          : kRitualDefaultWindowStart,
      windowEnd: windowValid
          ? _hhmmOf(end, kRitualDefaultWindowEnd)
          : kRitualDefaultWindowEnd,
    );
  }

  /// 全默认（开关开、07:30 / 20:00、08:00–22:00）。
  static const DailyRitualSettings defaults = DailyRitualSettings._(
    enabled: kRitualDefaultEnabled,
    morningPushTime: kRitualDefaultMorningPushTime,
    eveningPushTime: kRitualDefaultEveningPushTime,
    windowStart: kRitualDefaultWindowStart,
    windowEnd: kRitualDefaultWindowEnd,
  );

  /// 「每日规划仪式」开关（关 = 晨晚整段跳过）。
  final bool enabled;

  /// 晨间规划推送时刻（`HH:mm`）。
  final String morningPushTime;

  /// 晚间复盘推送时刻（`HH:mm`）。
  final String eveningPushTime;

  /// 可用窗口起点（`HH:mm`）。
  final String windowStart;

  /// 可用窗口终点（`HH:mm`）。
  final String windowEnd;

  /// 晨间推送时刻（相对 00:00 的分钟数）。
  int get morningPushMinute => parseHhMmToMinute(morningPushTime)!;

  /// 晚间推送时刻（相对 00:00 的分钟数）。
  int get eveningPushMinute => parseHhMmToMinute(eveningPushTime)!;

  /// 可用窗口起点（相对 00:00 的分钟数）。
  int get windowStartMinute => parseHhMmToMinute(windowStart)!;

  /// 可用窗口终点（相对 00:00 的分钟数）。
  int get windowEndMinute => parseHhMmToMinute(windowEnd)!;
}

// ---------------------------------------------------------------------------
// 频控与生成器接口（同形 BriefingFrequency / BriefingBuilder）
// ---------------------------------------------------------------------------

/// 两次仪式的相位（各有自己的推送时刻与频控键）。
enum DailyRitualPhase {
  /// 晨间规划（默认 07:30）。
  morning,

  /// 晚间复盘（默认 20:00）。
  evening,
}

/// 仪式频控**存储口**（实现：轻偏好；单测：内存）。
///
/// 同形 `BriefingFrequency`（`agent/briefing.dart`）：晨 / 晚各一枚键
/// （[DailyRitualPrefKeys.morningSentDate] /
/// [DailyRitualPrefKeys.eveningSentDate]），值 = 本地日 `YYYY-MM-DD`
/// （`todayIso()`），**每自然日一次**、晨晚互不影响。
abstract class DailyRitualFrequency {
  /// 该相位于该自然日是否已发过。
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey);

  /// 标记该相于该自然日**已发过**。
  Future<void> markSent(DailyRitualPhase phase, String dateKey);
}

/// 每日规划仪式生成器（本地聚合）。
abstract class DailyRitualBuilder {
  /// 聚合一次仪式的草稿（晨间 / 晚间）。**只读**：不写库、不发通知。
  Future<DailyRitual> build(DailyRitualPhase phase);

  /// 该相位于该自然日是否已发过（频控判定）。
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey);

  /// 标记该相于该自然日**已发过**（频控写入）。
  Future<void> markSent(DailyRitualPhase phase, String dateKey);
}

// ---------------------------------------------------------------------------
// 草稿模型
// ---------------------------------------------------------------------------

/// 「3 件最重要的事」里的一件的类型。
enum RitualItemKind {
  /// 待办（提醒 = 截止时刻准点）。
  todo,

  /// 日程事件（提醒 = 开始时刻准点）。
  schedule,
}

/// 仪式里的一件（用户确认后为它落一条提醒）。
class RitualPlanItem {
  /// 构建一件。
  const RitualPlanItem({
    required this.kind,
    required this.id,
    required this.title,
    this.reminder,
  });

  /// 件类型。
  final RitualItemKind kind;

  /// 待办 id / 日程事件 id（确认时按 id 现读当前记录）。
  final String id;

  /// 标题快照（只用于展示）。
  final String title;

  /// 用户在卡片上改过的提醒配置；null = 没改（保留该件原配置，原本未配置
  /// 才用 [kRitualDefaultReminder]）。
  final Map<String, dynamic>? reminder;
}

/// 一次确认里的一件的结果（逐件回码；一件失败不回滚其余件）。
///
/// [reminder] = 本次为该件实际使用（或本应使用，失败时）的提醒配置 ——
/// 用户没改过时是原配置（未配置才落到默认准点），见 [ritualReminderLabel]。
typedef RitualConfirmResult = ({
  RitualPlanItem item,
  CommandOutcome outcome,
  Map<String, dynamic>? reminder,
});

/// 一次仪式的草稿（晨间规划或晚间复盘）。
class DailyRitual {
  /// 构建草稿。
  const DailyRitual({
    required this.phase,
    required this.dateKey,
    required this.title,
    required this.quiet,
    this.morning,
    this.evening,
  });

  /// 相位。
  final DailyRitualPhase phase;

  /// 「今天」（设备本地日 `YYYY-MM-DD`；也是频控键）。
  final String dateKey;

  /// 标题行整句（晨间问句 / 晚间复盘句）。
  final String title;

  /// 当天是否「全空」（供步骤 6 的触发条件消费：晨间三域皆空 / 晚间无任何
  /// 当日记录与到期项 → 不推）。
  ///
  /// ⚠️ **读失败的域不按空算**：读不出来就无法确认「今天没有」，此时为
  ///   false（照常出草稿，卡上如实标「读取失败」）。
  final bool quiet;

  /// 晨间数字（仅晨间草稿非 null）。
  final RitualMorning? morning;

  /// 晚间数字与三句话（仅晚间草稿非 null）。
  final RitualEvening? evening;

  /// 晨间推荐的 3 件（Top3；全部是待办）—— 确认前的默认勾选。
  List<RitualPlanItem> get recommendations {
    final morningPart = morning;
    if (morningPart == null) return const <RitualPlanItem>[];
    return List<RitualPlanItem>.unmodifiable(<RitualPlanItem>[
      for (final pick in morningPart.todo.top3)
        RitualPlanItem(
          kind: RitualItemKind.todo,
          id: pick.id,
          title: pick.title,
        ),
    ]);
  }

  /// 可展开的事实行：晨间 = 空闲 N 的分项两行 + 超量提示 + 件数辅提示
  /// （后两行没有就不出现）；晚间 = 体重 / 支出 / 习惯三句话 + **逐条列出
  /// 今天到期没完成的项**（设计 :292「晚间卡列出未完成项」；每条带该任务
  /// 的「已顺延 N 天」，从未顺延的不写）。
  List<String> get detailLines {
    final morningPart = morning;
    if (morningPart != null) {
      final overload = ritualOverloadText(morningPart);
      final unplanned = ritualUnplannedText(morningPart);
      return List<String>.unmodifiable(<String>[
        ...ritualFreeBreakdownLines(morningPart),
        if (overload.isNotEmpty) overload,
        if (unplanned.isNotEmpty) unplanned,
      ]);
    }
    final eveningPart = evening;
    if (eveningPart == null) return const <String>[];
    return List<String>.unmodifiable(<String>[
      for (final line in eveningPart.factLines) line.text,
      for (final pick in eveningPart.dueItems)
        DailyRitualCopy.dueItemText(pick),
    ]);
  }
}

/// 一次仪式的**文案**（固定模板；中性陈述、不评价）。
class DailyRitualCopy {
  const DailyRitualCopy._();

  /// 域读失败的如实标记（与简报 `BriefingCopy.readFailed` 同文）。
  static const String readFailed = kRitualReadFailedText;

  /// 晨间草稿卡的状态文案（草稿未经确认 —— 状态不只靠颜色表意）。
  static const String pendingLabel = '待确认';

  /// 晚间复盘卡的状态文案。
  static const String summaryLabel = '已汇总';

  /// 「确认今日计划」按钮文案（设计 §3.2）。
  static const String confirmLabel = '确认今日计划';

  /// 「查看今日规划」按钮文案。
  static const String openPlanLabel = '查看今日规划';

  /// 空闲 N 算法行的字段名。
  static const String freeBreakdownLabel = '空闲怎么算';

  /// 晨间草稿卡的说明行（确认前不落任何提醒）。
  static const String morningNote = '推荐只是草稿，确认前不会写入任何提醒。';

  /// 晚间复盘卡的说明行（不顺延任何待办）。
  static const String eveningNote = '这里只做汇总，不会自动顺延任何待办。';

  /// 晨间标题行（设计 §3.2「今天有 X 个日程、Y 个待办、Z 个习惯，空闲
  /// N 小时，要排哪 3 件最重要的事？」）。
  ///
  /// 某域读失败 → 该域的数字位如实写「读取失败」（不写成 0）；任一域读
  /// 失败 → 空闲 N 后追加「（按可读数据估算）」（设计 §3.3）。
  static String morningTitle({
    required int? scheduleCount,
    required int? todoCount,
    required int? habitCount,
    required int freeMinutes,
    required bool estimateOnly,
    bool planning = false,
  }) {
    final estimate = estimateOnly ? '（$kRitualEstimateOnlyText）' : '';
    final summary =
        '今天有 ${_countText('日程', scheduleCount)}、'
        '${_countText(planning ? '待安排事项' : '待办', todoCount)}、'
        '${_countText('习惯', habitCount)}，'
        '空闲 ${ritualFormatHours(freeMinutes)}$estimate';
    return planning ? '$summary。' : '$summary，要排哪 $kRitualTopPickCount 件最重要的事？';
  }

  /// 晚间标题行：A = 当天完成数、B = 当天未完成且到期日为今天的件数，
  /// 问句「明天继续哪件？」（设计 §3.2）。
  ///
  /// ⚠️ B 写「今天到期没完成」而**不是**设计 :291 原句里的「顺延了 B」
  ///   （理由见文件头「口径来由」）。
  static String eveningTitle({
    required int? completed,
    required int? dueToday,
  }) {
    final completedText = completed == null
        ? '今天完成的件数$readFailed'
        : '今天完成 $completed 件';
    final dueText = dueToday == null
        ? '今天到期没完成的件数$readFailed'
        : '$dueToday 件今天到期没完成';
    return '$completedText，$dueText，明天继续哪件？';
  }

  /// 某任务「已顺延 N 天」的事实文本（从未顺延 → 空串；不评价、不催办）。
  static String postponeText(RitualTodoPick pick) =>
      pick.postponeCount > 0 ? '已顺延 ${pick.postponeCount} 天' : '';

  /// 晚间卡「今天到期没完成」的一行：任务名 + 该任务的顺延天数事实
  /// （从未顺延就只有任务名）。
  static String dueItemText(RitualTodoPick pick) {
    final postponed = postponeText(pick);
    return postponed.isEmpty ? '「${pick.title}」' : '「${pick.title}」$postponed';
  }

  /// 域计数 → 标题行片段（读失败如实标，不写 0）。
  static String _countText(String label, int? count) =>
      count == null ? '$label$readFailed' : '$count 个$label';
}

// ---------------------------------------------------------------------------
// 本地聚合的仪式生成器
// ---------------------------------------------------------------------------

/// 读一次存储域的结果：`failure` 为 null = 读到（`entries` 可为空 = 空库）；
/// 否则为稳定原因码。
typedef _ReadResult<T> = ({String? failure, List<T> entries});

/// 本地聚合的仪式生成器（**逐域现读**；零网络请求）。
class LocalDailyRitualBuilder implements DailyRitualBuilder {
  /// 构建生成器。
  ///
  /// [settingsProvider] = 当前仪式设置（可用窗口等；不传 = 全默认）；
  /// [clock] = 注入时钟（按设备本地日取「今天」）。
  LocalDailyRitualBuilder({
    required this.services,
    required this.frequency,
    DailyRitualSettings Function()? settingsProvider,
    DateTime Function()? clock,
  }) : _settings = settingsProvider ?? _defaultSettings,
       _clock = clock ?? DateTime.now;

  /// 工具层依赖包（仓储 + 权威命令层）。
  final ToolServices services;

  /// 频控存储口。
  final DailyRitualFrequency frequency;

  /// 当前仪式设置。
  final DailyRitualSettings Function() _settings;

  /// 注入时钟。
  final DateTime Function() _clock;

  @override
  Future<DailyRitual> build(
    DailyRitualPhase phase, {
    bool planning = false,
  }) async {
    // ⚠️ 全函数只取**一次**时钟：计算模块的 dateKey 与晚间当日归属必须同源。
    final now = _clock().toLocal();
    final dateKey = todayIso(now);
    final schedule = await _scheduleDomain();
    final todos = await _todoDomain();
    final habits = await _habitsDomain();
    if (phase == DailyRitualPhase.morning) {
      final settings = _settings();
      final morning = computeMorningRitual(
        now: now,
        repeatOccursOn: _scheduleOccursOn,
        schedule: schedule,
        planning: planning,
        dueTasks: planning
            ? todos
            : _select(todos, (TodoTask task) => _isDueBy(task, dateKey)),
        habits: habits,
        windowStartMinute: settings.windowStartMinute,
        windowEndMinute: settings.windowEndMinute,
      );
      return DailyRitual(
        phase: phase,
        dateKey: dateKey,
        title: DailyRitualCopy.morningTitle(
          scheduleCount: morning.schedule.count,
          planning: planning,
          todoCount: planning && morning.todo.dueCount != null
              ? morning.todo.ranked.length
              : morning.todo.dueCount,
          habitCount: morning.habitCount,
          freeMinutes: morning.freeMinutes,
          estimateOnly: morning.estimateOnly,
        ),
        quiet: _isQuietMorning(morning),
        morning: morning,
      );
    }
    final weight = await _weightTodayText(dateKey);
    final expense = await _expenseToday(dateKey);
    final evening = computeEveningRitual(
      now: now,
      repeatOccursOn: _scheduleOccursOn,
      schedule: schedule,
      dueTasks: _select(todos, (TodoTask task) => _isDueBy(task, dateKey)),
      completedTasks: _select(todos, (TodoTask task) => task['done'] == true),
      habits: habits,
      weightTodayText: weight,
      expense: expense,
    );
    return DailyRitual(
      phase: phase,
      dateKey: dateKey,
      title: DailyRitualCopy.eveningTitle(
        completed: evening.completedCount,
        dueToday: evening.dueTodayCount,
      ),
      quiet: _isQuietEvening(evening, weight, expense),
      evening: evening,
    );
  }

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) =>
      frequency.alreadySent(phase, dateKey);

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) =>
      frequency.markSent(phase, dateKey);

  /// 用户点「确认今日计划」后为每一件落一条提醒（**本方法才写库**）。
  ///
  /// · 待办件 → `TodoCommands.setReminder`（只动提醒，不动截止 /
  ///   `deadlineRevision` / `postponeCount`）；日程件 →
  ///   `ScheduleCommands.update(reminder:)`（其余字段保持）；
  /// · 提醒配置：逐件取 [reminder]（整体覆盖）→ [RitualPlanItem.reminder]
  ///   （卡片上改过的）→ **该件原有配置** → [kRitualDefaultReminder]
  ///   （用户没改过、原本也未显式配置时才落到默认准点；不静默覆盖显式
  ///   配置；`mode:'default'` = 新建待办的缺省值，按未显式配置处理——
  ///   只换 `mode`，`sound` / `occurrence` 保留，评审 M4）；
  /// · 逐件**按 id 现读当前记录**再落库：不存在 / 已完成 / 没有到期日的
  ///   待办不落提醒，如实回码；
  /// · 晨间推荐卡限三项，规划页按用户实际选择确认。
  /// · 逐件回码、不做跨件事务（一件失败不回滚其余件）。
  Future<List<RitualConfirmResult>> confirmPlan(
    List<RitualPlanItem> items, {
    bool planning = false,
    Map<String, dynamic>? reminder,
  }) async {
    if (!planning && items.length > kRitualTopPickCount) {
      return List<RitualConfirmResult>.unmodifiable(<RitualConfirmResult>[
        for (final item in items)
          (
            item: item,
            outcome: CommandOutcome.failOf(errRitualTooManyItems),
            reminder: _intendedReminder(reminder ?? item.reminder, null),
          ),
      ]);
    }
    final results = <RitualConfirmResult>[];
    for (final item in items) {
      final configured = reminder ?? item.reminder;
      final result = switch (item.kind) {
        RitualItemKind.todo => await _confirmTodo(item, configured),
        RitualItemKind.schedule => await _confirmSchedule(item, configured),
      };
      results.add((
        item: item,
        outcome: result.outcome,
        reminder: result.reminder,
      ));
    }
    return List<RitualConfirmResult>.unmodifiable(results);
  }

  /// 按窗口与已有日程占用安放候选（只读，不写库）。
  ///
  /// 占用来源：当天有实际占用的事件块（`scheduleDayBlocksOf`，与今天页
  /// 时间轴同一口径：前夜跨入、跨午夜重复场次都算）；读失败 → 回码，
  /// 不按空库计算。
  Future<({String? failure, PlanPlacementResult? placement})> planDay({
    required int windowStart,
    required int windowEnd,
    required List<PlanCandidate> candidates,
  }) async {
    final read = await _readSchedules();
    final failure = read.failure;
    if (failure != null) {
      return (failure: failure, placement: null);
    }
    final dateKey = todayIso(_clock().toLocal());
    final busy = <PlanBusyBlock>[];
    for (final event in read.entries) {
      for (final block in scheduleDayBlocksOf(
        startDate: event.startDate,
        startTime: event.startTime,
        endDate: event.endDate,
        endTime: event.endTime,
        repeat: event.repeat,
        estimatedMinutes: event.estimatedMinutes,
        dateKey: dateKey,
      )) {
        busy.add(PlanBusyBlock(block.start, block.end));
      }
    }
    return (
      failure: null,
      placement: ritualPlacePlan(
        windowStart: windowStart,
        windowEnd: windowEnd,
        busy: busy,
        candidates: candidates,
      ),
    );
  }

  /// 保存规划：选中项在保存前被完成 / 删除 → 回 [errRitualItemChanged]、
  /// **一件都不写**；否则经 `ScheduleCommands.addPlanBatch` 一次事务落库。
  Future<CommandOutcome> saveDayPlan(
    PlanPlacementResult placement, {
    String? dateKey,
  }) async {
    final commands = services.scheduleCommands;
    if (commands == null) {
      return CommandOutcome.failOf(errRitualUnavailable);
    }
    final todos = services.todoCommands?.store;
    if (todos == null) return CommandOutcome.failOf(errRitualUnavailable);
    return commands.addPlanBatch(
      todos: todos,
      windowStart: placement.windowStart,
      windowEnd: placement.windowEnd,
      today: () => todayIso(_clock().toLocal()),
      dateKey: dateKey ?? todayIso(_clock().toLocal()),
      entries: <PlanScheduleEntry>[
        for (final row in placement.placed)
          PlanScheduleEntry(
            todoId: row.id,
            title: row.title,
            start: row.start,
            end: row.end,
          ),
      ],
    );
  }

  /// 待办顺延到明天（**只经** `TodoCommands.edit`；「明天」= 今天 + 1）。
  ///
  /// `deadlineRevision` / `postponeCount` 的 +1 与提醒重算都在命令层
  /// （`edit()` 成功后回 `{'task', 'plan'}`，`plan` 即 `planOf` →
  /// `planTodoReminder` 的结果）；这里**原样透传**，不另起提醒计算管线。
  /// 顺延前按 id 现读：不存在 / 已完成 / 到期日不早于明天（或没有到期日）
  /// → 如实回码、不写。
  Future<CommandOutcome> postponeTodo(String todoId) async {
    final commands = services.todoCommands;
    if (commands == null) {
      return CommandOutcome.failOf(errRitualUnavailable);
    }
    if (todoId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final target = todoAddDaysIso(todayIso(_clock().toLocal()), 1);
    final read = await _readTodos();
    final failure = read.failure;
    if (failure != null) return CommandOutcome.failOf(failure);
    final task = _findTask(read.entries, todoId);
    if (task == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (task['done'] == true) {
      return CommandOutcome.failOf(errAlreadyDone);
    }
    final due = task['dueISO'];
    if (due is! String ||
        !todoIsRealDate(due) ||
        !todoIsRealDate(target) ||
        due.compareTo(target) >= 0) {
      return CommandOutcome.failOf(errRitualItemInvalid);
    }
    return commands.edit(todoId, <String, dynamic>{'dueISO': target});
  }

  /// 日程改期到明天（**只经** `ScheduleCommands.update`）。
  ///
  /// `startDate` / `endDate` 各 +1 天（事件没有结束日则不动结束日）、时刻
  /// 不传（保持原值）、`linkedTodoId` 不传（关联待办不同步改期，设计 §3.4）。
  Future<CommandOutcome> rescheduleSchedule(String eventId) async {
    final commands = services.scheduleCommands;
    if (commands == null) {
      return CommandOutcome.failOf(errRitualUnavailable);
    }
    if (eventId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final read = await _readSchedules();
    final failure = read.failure;
    if (failure != null) return CommandOutcome.failOf(failure);
    final event = _findEvent(read.entries, eventId);
    if (event == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final nextStart = todoAddDaysIso(event.startDate, 1);
    if (nextStart.isEmpty) {
      return CommandOutcome.failOf(errScheduleStartDateInvalid);
    }
    final endDate = event.endDate;
    String? nextEnd;
    if (endDate != null && endDate.isNotEmpty) {
      nextEnd = todoAddDaysIso(endDate, 1);
      if (nextEnd.isEmpty) {
        return CommandOutcome.failOf(errRitualItemInvalid);
      }
    }
    return commands.update(eventId, startDate: nextStart, endDate: nextEnd);
  }

  /// 待办件落提醒（按 id 现读 → 经命令层写）。
  ///
  /// 提醒取值顺序：卡片上改过的（[configured]）→ 该件原有配置 → 默认准点。
  /// 返回的 `reminder` 是**实际使用（或本应使用）**的配置（C3：确认结果
  /// 要能如实说明最终提醒）。
  Future<({CommandOutcome outcome, Map<String, dynamic>? reminder})>
  _confirmTodo(RitualPlanItem item, Map<String, dynamic>? configured) async {
    final commands = services.todoCommands;
    if (commands == null) {
      return (
        outcome: CommandOutcome.failOf(errRitualUnavailable),
        reminder: _intendedReminder(configured, null),
      );
    }
    final read = await _readTodos();
    final failure = read.failure;
    if (failure != null) {
      return (
        outcome: CommandOutcome.failOf(failure),
        reminder: _intendedReminder(configured, null),
      );
    }
    final task = _findTask(read.entries, item.id);
    if (task == null) {
      return (
        outcome: CommandOutcome.failOf(CommandOutcome.reasonNotFound),
        reminder: _intendedReminder(configured, null),
      );
    }
    if (task['done'] == true) {
      return (
        outcome: CommandOutcome.failOf(errAlreadyDone),
        reminder: _intendedReminder(configured, task['reminder']),
      );
    }
    // 没有到期日就无所谓「截止时刻」→ 落了提醒也永远不会响（不假装落了）。
    final due = task['dueISO'];
    if (due is! String || !todoIsRealDate(due)) {
      return (
        outcome: CommandOutcome.failOf(errRitualItemInvalid),
        reminder: _intendedReminder(configured, task['reminder']),
      );
    }
    final effective = _intendedReminder(configured, task['reminder'])!;
    return (
      outcome: await commands.setReminder(item.id, effective),
      reminder: Map<String, dynamic>.of(effective),
    );
  }

  /// 日程件落提醒（按 id 现读 → 经命令层写；其余字段保持）。
  Future<({CommandOutcome outcome, Map<String, dynamic>? reminder})>
  _confirmSchedule(
    RitualPlanItem item,
    Map<String, dynamic>? configured,
  ) async {
    final commands = services.scheduleCommands;
    if (commands == null) {
      return (
        outcome: CommandOutcome.failOf(errRitualUnavailable),
        reminder: _intendedReminder(configured, null),
      );
    }
    final read = await _readSchedules();
    final failure = read.failure;
    if (failure != null) {
      return (
        outcome: CommandOutcome.failOf(failure),
        reminder: _intendedReminder(configured, null),
      );
    }
    final event = _findEvent(read.entries, item.id);
    if (event == null) {
      return (
        outcome: CommandOutcome.failOf(CommandOutcome.reasonNotFound),
        reminder: _intendedReminder(configured, null),
      );
    }
    final effective = _intendedReminder(configured, event.reminder)!;
    return (
      outcome: await commands.update(item.id, reminder: effective),
      reminder: Map<String, dynamic>.of(effective),
    );
  }

  /// 本次要写入的提醒配置（一律拷贝一份：既不把常量交给命令层，也不把
  /// 调用方的 Map 交出去）。
  ///
  /// · [configured] 非 null（卡片上改过）→ 用改后的；
  /// · 否则该件 [existing] 有**显式**配置 → **原样保留**（不覆盖用户选择）；
  /// · `existing` 为 null 或 `mode:'default'`（新建待办的缺省值，AD-018）
  ///   → 以 [kRitualDefaultReminder] 覆盖 `mode`，**其余键（`sound` /
  ///   `occurrence`）保留**（评审 M1 + M4）：`default` 按未显式配置处理
  ///   （工单步骤 5：仪式默认 atDeadline、不沿用待办新建默认），但数据中心
  ///   表单的「按产品默认策略」是并列于「跟随全局（未单独配置）」的**显式
  ///   选项**，payload 带用户选的 `sound`——整份替换会把它归一成 `inherit`，
  ///   所以这里只换 `mode`。`existing` 为 null 时结果就是
  ///   [kRitualDefaultReminder] 原样（`sound` 缺省，由命令层补 `inherit`）。
  static Map<String, dynamic>? _intendedReminder(
    Map<String, dynamic>? configured,
    Object? existing,
  ) {
    if (configured != null) return Map<String, dynamic>.of(configured);
    final normalized = todoNormalizeReminder(existing);
    if (normalized != null && normalized['mode'] != 'default') {
      return Map<String, dynamic>.of(normalized);
    }
    return <String, dynamic>{...?normalized, ...kRitualDefaultReminder};
  }

  // ── 取数：每个域各自兜异常 → 读失败（不伪装成空库） ──────────────────

  /// 日程域（`ScheduleEvent.toMap()` 的形状）。
  Future<RitualDomain<List<RitualScheduleEvent>>> _scheduleDomain() async {
    final read = await _readSchedules();
    if (read.failure != null) {
      return const RitualDomain<List<RitualScheduleEvent>>.failed();
    }
    return RitualDomain<List<RitualScheduleEvent>>.ok(
      List<RitualScheduleEvent>.unmodifiable(<RitualScheduleEvent>[
        for (final event in read.entries) event.toMap(),
      ]),
    );
  }

  /// 待办域（L1 `TodoTask` 全量；[build] 内再按口径归属）。
  Future<RitualDomain<List<TodoTask>>> _todoDomain() async {
    final read = await _readTodos();
    if (read.failure != null) {
      return const RitualDomain<List<TodoTask>>.failed();
    }
    return RitualDomain<List<TodoTask>>.ok(read.entries);
  }

  /// 习惯域（习惯列表 + 打卡列表，两者同信封）。
  Future<RitualDomain<RitualHabitData>> _habitsDomain() async {
    final commands = services.habitsCommands;
    if (commands == null) return const RitualDomain<RitualHabitData>.failed();
    try {
      final state = await commands.store.loadState();
      if (HabitsStore.isReadError(state.state)) {
        return const RitualDomain<RitualHabitData>.failed();
      }
      return RitualDomain<RitualHabitData>.ok(
        RitualHabitData(
          habits: List<HabitRecord>.unmodifiable(<HabitRecord>[
            for (final habit in state.habits) habit.toMap(),
          ]),
          checkins: List<HabitCheckin>.unmodifiable(<HabitCheckin>[
            for (final checkin in state.checkins) checkin.toMap(),
          ]),
        ),
      );
    } on Object {
      return const RitualDomain<RitualHabitData>.failed();
    }
  }

  /// 当日最新一条体重的值文本（当日没有记录 = 空串；算法同简报体重块）。
  Future<RitualDomain<String>> _weightTodayText(String dateKey) async {
    try {
      final entry = await services.weight.latest(dateKey: dateKey);
      if (entry == null) return const RitualDomain<String>.ok('');
      final unit = (await services.weight.profile()).unit;
      final factor = kWeightUnitFactors[unit] ?? kWeightUnitFactors['kg']!;
      return RitualDomain<String>.ok(
        '${(entry.grams / factor).toStringAsFixed(1)}'
        '${weightUnitLabel(unit)}',
      );
    } on Object {
      return const RitualDomain<String>.failed();
    }
  }

  /// 当日支出事实（整数分累加；笔数只数支出方向）。
  Future<RitualDomain<RitualExpenseFact>> _expenseToday(String dateKey) async {
    try {
      final entries = await services.ledger.list(dateKey: dateKey);
      var fen = 0;
      var count = 0;
      for (final entry in entries) {
        if (entry.direction != LedgerDirection.out) continue;
        fen += entry.amountCents;
        count += 1;
      }
      return RitualDomain<RitualExpenseFact>.ok(
        RitualExpenseFact(expenseFen: fen, count: count),
      );
    } on Object {
      return const RitualDomain<RitualExpenseFact>.failed();
    }
  }

  /// 读一次待办域（命令层未接 / 读不出来 → 带原因码，不写不猜）。
  Future<_ReadResult<TodoTask>> _readTodos() async {
    final commands = services.todoCommands;
    if (commands == null) {
      return (failure: errRitualUnavailable, entries: const <TodoTask>[]);
    }
    try {
      final state = await commands.store.loadState();
      if (TodoStore.isReadError(state.state)) {
        return (
          failure: CommandOutcome.reasonReadFailed,
          entries: const <TodoTask>[],
        );
      }
      return (failure: null, entries: state.tasks);
    } on Object {
      return (
        failure: CommandOutcome.reasonReadFailed,
        entries: const <TodoTask>[],
      );
    }
  }

  /// 读一次日程域（口径同 [_readTodos]）。
  Future<_ReadResult<ScheduleEvent>> _readSchedules() async {
    final commands = services.scheduleCommands;
    if (commands == null) {
      return (failure: errRitualUnavailable, entries: const <ScheduleEvent>[]);
    }
    try {
      final state = await commands.store.loadState();
      if (ScheduleStore.isReadError(state.state)) {
        return (
          failure: CommandOutcome.reasonReadFailed,
          entries: const <ScheduleEvent>[],
        );
      }
      return (failure: null, entries: state.events);
    } on Object {
      return (
        failure: CommandOutcome.reasonReadFailed,
        entries: const <ScheduleEvent>[],
      );
    }
  }

  /// 晨间「三域皆空」（读失败的域不按空算）。
  static bool _isQuietMorning(RitualMorning morning) {
    if (morning.schedule.failed || morning.todo.failed || morning.habitFailed) {
      return false;
    }
    return morning.schedule.count == 0 &&
        morning.todo.dueCount == 0 &&
        morning.habitCount == 0;
  }

  /// 晚间「无任何当日记录与到期项」（读失败的域不按空算）。
  static bool _isQuietEvening(
    RitualEvening evening,
    RitualDomain<String> weight,
    RitualDomain<RitualExpenseFact> expense,
  ) {
    final weightText = weight.data;
    final expenseFact = expense.data;
    final completed = evening.completedCount;
    final dueToday = evening.dueTodayCount;
    final checked = evening.habitsCheckedToday;
    if (weightText == null ||
        expenseFact == null ||
        completed == null ||
        dueToday == null ||
        checked == null) {
      return false;
    }
    return completed == 0 &&
        dueToday == 0 &&
        checked == 0 &&
        weightText.trim().isEmpty &&
        expenseFact.count == 0;
  }
}

/// 全默认设置的提供方。
DailyRitualSettings _defaultSettings() => DailyRitualSettings.defaults;

// ---------------------------------------------------------------------------
// 今日规划页的草稿读写口（agent 层薄封装，评审 C4）
// ---------------------------------------------------------------------------

/// 当日草稿的读结果（**页面不接触 storage 类型**）。
class DailyRitualDraftRead {
  /// 构建读结果。
  const DailyRitualDraftRead({
    required this.readable,
    this.recommended = const <RitualPlanItem>[],
    this.selected,
    this.timing = const {},
    this.dismissed = const <String>[],
    this.eveningCompleted,
    this.eveningDueToday,
  });

  /// 草稿键是否读得出来（读失败 = false，不等于「没有草稿」）。
  final bool readable;

  /// 晨间推荐（展示用；真值仍以现算的 Top3 为准）。
  final List<RitualPlanItem> recommended;

  /// 用户勾选；null = 尚未勾选。
  final List<RitualPlanItem>? selected;

  /// 当日规划窗口和逐项时段。
  final Map<String, int> timing;

  /// 用户点过「不用了」的晚间条目 id。
  final List<String> dismissed;

  /// 已落盘的晚间复盘数 A；null = 尚未生成。
  final int? eveningCompleted;

  /// 已落盘的晚间复盘数 B；null = 尚未生成。
  final int? eveningDueToday;
}

/// 草稿写结果（如实回码，不谎报成功）。
class DailyRitualDraftWriteResult {
  /// 构建写结果。
  const DailyRitualDraftWriteResult({
    required this.ok,
    this.reason = '',
    this.written = false,
  });

  /// 是否成功。
  final bool ok;

  /// 失败原因码（`DailyPlanStore.mutate` 的同一码表）。
  final String reason;

  /// 本次是否真的落盘。
  final bool written;
}

/// 「今日规划」页的草稿读写口：页面只调这里的方法，不 import / mutate
/// `DailyPlanStore`（评审 C4：UI 不直接碰存储）。
class DailyRitualDraftPort {
  /// 构建草稿口（[store] = 独立草稿键的存储层）。
  const DailyRitualDraftPort(this.store);

  /// 草稿存储层（只在 agent / storage 层可见；页面不 import 其类型）。
  final DailyPlanStore store;

  /// 读当日草稿（读失败如实 `readable == false`）。
  Future<DailyRitualDraftRead> load() async {
    final read = await store.load();
    if (!read.readable) {
      return const DailyRitualDraftRead(readable: false);
    }
    final draft = read.draft;
    if (draft == null) {
      return const DailyRitualDraftRead(readable: true);
    }
    return DailyRitualDraftRead(
      readable: true,
      recommended: List<RitualPlanItem>.unmodifiable(<RitualPlanItem>[
        for (final item in draft.recommended) _planItemOf(item),
      ]),
      selected: draft.selected == null
          ? null
          : List<RitualPlanItem>.unmodifiable(<RitualPlanItem>[
              for (final item in draft.selected!) _planItemOf(item),
            ]),
      timing: draft.timing,
      dismissed: List<String>.unmodifiable(draft.dismissed),
      eveningCompleted: draft.eveningCompleted,
      eveningDueToday: draft.eveningDueToday,
    );
  }

  /// 写回勾选（`recommended` 同写为当前 Top3）。
  Future<DailyRitualDraftWriteResult> saveSelection({
    required List<RitualPlanItem> recommended,
    required List<RitualPlanItem> selected,
    Map<String, int>? timing,
    String? dateKey,
  }) async {
    final result = await store.saveSelection(
      timing: timing,
      dateKey: dateKey,
      recommended: <DailyPlanItem>[
        for (final item in recommended) _storedItemOf(item),
      ],
      selected: <DailyPlanItem>[
        for (final item in selected) _storedItemOf(item),
      ],
    );
    return _resultOf(result);
  }

  /// 写回「已关闭」的晚间条目 id（设计 :292：关闭本条、不再追问）。
  Future<DailyRitualDraftWriteResult> saveDismissed(
    Iterable<String> ids,
  ) async {
    return _resultOf(await store.saveDismissed(ids));
  }

  /// 写回晚间复盘数 A / B（页面装载时快照）。
  Future<DailyRitualDraftWriteResult> saveEveningSnapshot({
    required int completed,
    required int dueToday,
  }) async {
    return _resultOf(
      await store.saveEveningSnapshot(completed: completed, dueToday: dueToday),
    );
  }

  /// 存储层写结果 → agent 层写结果（如实回码，不谎报成功）。
  static DailyRitualDraftWriteResult _resultOf(DailyPlanWriteResult result) =>
      DailyRitualDraftWriteResult(
        ok: result.ok,
        reason: result.reason,
        written: result.written,
      );

  static DailyPlanItem _storedItemOf(RitualPlanItem item) =>
      DailyPlanItem(id: item.id, title: item.title);

  static RitualPlanItem _planItemOf(DailyPlanItem item) =>
      RitualPlanItem(kind: RitualItemKind.todo, id: item.id, title: item.title);
}

/// 重复日程「某日是否有发生场」—— 与今天页时间轴同口径（纯计算模块的
/// `repeatOccursOn` 注入点；单场事件不经这里）。
///
/// 单条事件解析异常时按「当日无发生场」处理（不因一条脏数据让整张卡出
/// 不来；与 `scheduleOccurrencesInRange` 对不认识的重复规则回空同口径）。
bool _scheduleOccursOn(RitualScheduleEvent event, String day) {
  try {
    return scheduleOccurrencesInRange(
      ScheduleEvent.fromMap(event),
      day,
      day,
    ).isNotEmpty;
  } on Object {
    return false;
  }
}

/// 待办是否属于「今日到期 ∪ 已逾期」（`PersistedTodoRepository._inScope`
/// 的 today + overdue 同口径：未完成、有到期日、到期日 ≤ 今天）。
bool _isDueBy(TodoTask task, String today) {
  if (task['done'] == true) return false;
  final due = task['dueISO'];
  return due is String && due.isNotEmpty && due.compareTo(today) <= 0;
}

/// 从读到的待办域里挑出满足条件的条目（读失败原样透传）。
RitualDomain<List<TodoTask>> _select(
  RitualDomain<List<TodoTask>> domain,
  bool Function(TodoTask task) keep,
) {
  final entries = domain.data;
  if (entries == null) return const RitualDomain<List<TodoTask>>.failed();
  return RitualDomain<List<TodoTask>>.ok(
    List<TodoTask>.unmodifiable(<TodoTask>[
      for (final task in entries)
        if (keep(task)) task,
    ]),
  );
}

/// 按 id 找一条待办（没有 = null）。
TodoTask? _findTask(List<TodoTask> tasks, String id) {
  for (final task in tasks) {
    if (task['id'] == id) return task;
  }
  return null;
}

/// 按 id 找一条日程事件（没有 = null）。
ScheduleEvent? _findEvent(List<ScheduleEvent> events, String id) {
  for (final event in events) {
    if (event.id == id) return event;
  }
  return null;
}

// ---------------------------------------------------------------------------
// 卡片
// ---------------------------------------------------------------------------

/// 仪式草稿 → **结果卡片**（`CardModule.ritual`；仿 `briefingCard`）。
///
/// · 晨间：摘要行 = 标题行整句，状态「待确认」（确认前不落任何提醒）；字段
///   区 = 推荐 3 件 + 空闲 N 的算法一行；披露行 = 超量提示 / 件数辅提示
///   （有才出现）+「确认前不写入」说明；动作 = 「确认今日计划」
///   「查看今日规划」。
/// · 晚间：摘要行 = 复盘句；披露行 = 体重 / 支出 / 习惯三句话 + 逐条列出
///   今天到期没完成的项（带各自的「已顺延 N 天」）；动作 = 「查看今日规划」
///   （逐条「明天继续」/「改期到明天」在今日规划页，逐条落库）。
///
/// ⚠️ 「确认今日计划」的 payload 只带**待办 id 列表**（稳定 id，不带快照）：
///   确认时按 id 现读当前记录，状态校验交给
///   [LocalDailyRitualBuilder.confirmPlan]。
CardPayload dailyRitualCard(DailyRitual ritual) {
  final morning = ritual.morning;
  if (morning != null) {
    final picks = morning.todo.top3;
    final overload = ritualOverloadText(morning);
    final unplanned = ritualUnplannedText(morning);
    return CardPayload(
      kind: CardKind.query,
      module: CardModule.ritual,
      summary: ritual.title,
      statusLabel: DailyRitualCopy.pendingLabel,
      status: ToolStatus.confirmPending,
      fields: <CardField>[
        for (var i = 0; i < picks.length; i += 1)
          CardField(label: '第 ${i + 1} 件', value: picks[i].title),
        for (var i = 0; i < picks.length; i += 1)
          CardField(
            label: '第 ${i + 1} 件提醒',
            value: ritualPickReminderLabel(picks[i].reminder),
          ),
        CardField(
          label: DailyRitualCopy.freeBreakdownLabel,
          value: ritualFreeBreakdownLines(morning).join(' · '),
        ),
      ],
      actions: <CardAction>[
        CardAction(
          id: ritualConfirmActionId,
          label: DailyRitualCopy.confirmLabel,
          payload: <String, Object>{
            ritualTodoIdsPayloadKey: <String>[
              for (final pick in picks) pick.id,
            ],
          },
        ),
        const CardAction(
          id: ritualOpenPlanActionId,
          label: DailyRitualCopy.openPlanLabel,
        ),
      ],
      disclosures: <CardDisclosure>[
        if (overload.isNotEmpty) CardDisclosure(text: overload),
        if (unplanned.isNotEmpty) CardDisclosure(text: unplanned),
        const CardDisclosure(text: DailyRitualCopy.morningNote),
      ],
    );
  }
  return CardPayload(
    kind: CardKind.query,
    module: CardModule.ritual,
    summary: ritual.title,
    statusLabel: DailyRitualCopy.summaryLabel,
    status: ToolStatus.ok,
    actions: const <CardAction>[
      CardAction(
        id: ritualOpenPlanActionId,
        label: DailyRitualCopy.openPlanLabel,
      ),
    ],
    disclosures: <CardDisclosure>[
      for (final line in ritual.detailLines) CardDisclosure(text: line),
      const CardDisclosure(text: DailyRitualCopy.eveningNote),
    ],
  );
}
