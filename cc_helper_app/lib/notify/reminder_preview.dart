// ============================================================================
// notify/reminder_preview.dart —— 待办提醒的**可读预览**（批 10 · S10-8 / S03-2）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §4.7（「选择后立即给可读预览：截止 / 提醒选择 /
//       基础提醒点 / 免打扰后目标 / 当前状态」＋状态表文案与动作）
//       + docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md
//         「后续波次」S10-8 一行（S03-2：表单 / 详情缺同源可读预览）
//
// 【定位】S4 发布门 / 排程指挥器**同一套计算**的只读投影：
//   · 计划本身**不另算**——一律经 [planTodoReminder]（S1 Planner 唯一口径：
//     基础点 → DND 顺延 → 资格状态）；
//   · 状态判定**不另立规则**——沿 §4.7 状态表 + 发布门 / 指挥器的既有不变量：
//       `unplanned` 是**准终局**（不因时间流逝 / 换区复活，只有真编辑才重开）；
//       账仍是 scheduled / deferred 活账且仍在有效窗 → **窗内迟发归对账器**
//       （S10-2 / B04-5 / C07-2，预览不得抢先宣布「不补发」）；
//       挂起（timeNeedsConfirmation）**不消费**、仅该条挂起。
//   · **零副作用**：不写库、不排程、不消费；`now` 由调用方注入（受控时钟）。
//
// 【与 S10-2 / S10-6 的衔接】
//   · 免打扰等设置经 [buildTodoReminderSettings] 读取——与发布门 / 指挥器
//     **同一个合并函数**，本文件不另接第二套偏好读取；
//   · 任务未显式配置提醒（`reminder == null`）时**不替它编计划**：planner 判
//     `none`（迁移零追发，AD-029②），预览如实写「不提醒」；新建默认值由命令层
//     落库（`kTodoNewTaskDefaultReminder`），表单预览按落库后的形态算；
//   · 「待办到期提醒」总开关（AD-030 门 0）作为**投递面**事实参与状态行，
//     不改写计划数字（同一份 plan，两种投影）。
// ============================================================================

import '../core_logic/todo/todo.dart';
import '../storage/storage_service.dart' show TodoStore;
import 'publish_gate.dart' show TodoPublishGate, readTodoReminderSwitch;
import 'recovery_reconciler.dart' show RecoveryFacts, decideRecovery;
import 'reminder_commander.dart' show reminderTaskSpecOf;
import 'reminder_planner.dart';
import 'reminder_zone_tz.dart' show buildDeviceReminderZone;
import 'todo_alarm_bridge.dart'
    show buildTodoReminderSettings, loadTodoSettingsPrefs;

// ---------------------------------------------------------------------------
// 行标签（UI 与测试共用一份；改文案先改这里）
// ---------------------------------------------------------------------------

/// 预览第 1 行标签：基础提醒点（**免打扰前**的计划点，§4.7）。
const String kReminderPreviewBaseLabel = '基础提醒点';

/// 预览第 2 行标签：免打扰后目标（落窗才有顺延目标，§4.7）。
const String kReminderPreviewDeferredLabel = '免打扰后目标';

/// 预览第 3 行标签：当前状态（沿 §4.7 状态表，**不混称「已提醒」**）。
const String kReminderPreviewStatusLabel = '当前状态';

/// 预览区标题（表单 / 详情 / 测试共用一份）。
const String kReminderPreviewTitle = '提醒预览';

/// **输入拿不到时的如实行**（§4.7：预览不能静默消失）。
///
/// ⚠️ 预览只读且依赖设备时区 / 全局设置；任一段读不出来时**不编数字**，
///   但也不能整块消失（用户会误以为「没有提醒计划」）→ 统一给这一句 +
///   能算的部分照常给。
const String kReminderPreviewUnavailable =
    '预览暂时算不出来（读取设置或时区失败）；'
    '提醒仍按你选择的方式保存，实际结果以排程后的详情为准。';

/// 状态种类闭集（**稳定字符串**；测试 / 排障按它断言，不比对整句文案）。
const List<String> kReminderPreviewStatusKinds = <String>[
  'switchOff',
  'notConfigured',
  'off',
  'noDue',
  'timeNeedsConfirmation',
  'delivered',
  'publishUnconfirmed',
  'retryExpired',
  'retryAttempted',
  'skipped',
  'canceled',
  'lateWithinWindow',
  'basePointPassed',
  'deferred',
  'scheduled',
  'pendingSchedule',
];

// ---------------------------------------------------------------------------
// 输出结构
// ---------------------------------------------------------------------------

/// 预览的一行（标签 + 值；值**完整可见**，不截断）。
class ReminderPreviewRow {
  /// 构造一行。
  const ReminderPreviewRow({required this.label, required this.value});

  /// 行标签（[kReminderPreviewBaseLabel] 等）。
  final String label;

  /// 行值（已格式化的本地墙钟 / 状态句）。
  final String value;
}

/// 一条待办提醒的**三行可读预览**（+ 可选一行说明）。
///
/// ⚠️ `statusKind ∈ [kReminderPreviewStatusKinds]`；`state` 是 planner 的原样
///   计划态（`none` / `unplanned` / `scheduled` / `deferred` /
///   `timeNeedsConfirmation`）——两者分开：前者是**用户可读判定**，后者是
///   计划层事实，排障时能对回 S1 / S4。
class ReminderPlanPreview {
  /// 构造预览。
  const ReminderPlanPreview({
    required this.state,
    required this.statusKind,
    required this.basePointEpoch,
    required this.deferredToEpoch,
    required this.basePointText,
    required this.deferredText,
    required this.statusText,
    required this.rows,
    this.note,
  });

  /// planner 计划态（原样；`none` / `unplanned` / `scheduled` / `deferred` /
  /// `timeNeedsConfirmation`）。
  final String state;

  /// 状态种类（[kReminderPreviewStatusKinds] 之一）。
  final String statusKind;

  /// 基础点瞬间（epoch 毫秒；未知 → null）。
  final int? basePointEpoch;

  /// 免打扰顺延目标瞬间（epoch 毫秒；无顺延 → null）。
  final int? deferredToEpoch;

  /// 第 1 行值（`YYYY-MM-DD HH:mm`；不可算 → `—`）。
  final String basePointText;

  /// 第 2 行值（顺延目标 / 「不落免打扰」/ 「免打扰已关闭」）。
  final String deferredText;

  /// 第 3 行值（状态句）。
  final String statusText;

  /// 三行结构化预览（顺序：基础提醒点 / 免打扰后目标 / 当前状态）。
  final List<ReminderPreviewRow> rows;

  /// 补充说明（可空；如「改到未来时间才会重新计算」）。
  final String? note;
}

/// 预览所需的**运行期输入**（设置 + 时区 + 总开关；一次读齐、多行复用）。
class ReminderPreviewInputs {
  /// 构造输入束。
  const ReminderPreviewInputs({
    required this.settings,
    required this.zone,
    this.reminderSwitchOn = true,
  });

  /// 全局提醒设置（DND 窗 + 总开关，AD-030）。
  final ReminderGlobalSettings settings;

  /// 时区（墙钟解析 / 分解的唯一出口）。
  final ReminderZone zone;

  /// 「待办到期提醒」总开关（发布门第 0 关；关 → 不投递、不消费）。
  final bool reminderSwitchOn;
}

// ---------------------------------------------------------------------------
// 纯函数：计划 → 三行预览
// ---------------------------------------------------------------------------

/// 规划一条待办的提醒并投影成**三行可读预览**（纯函数；零副作用）。
///
/// [ledgerState] / [publishState] 来自库内 `ledger`（详情页可查；表单草稿传
///   null = 尚未落库）。它们只影响**状态行**，不改变 [planTodoReminder] 的
///   计划数字——同一条任务在「表单未保存」与「已保存并排程」两种投影下，
///   基础点 / 顺延目标必须一致（同源不变量）。
/// [draft] = true 表示表单草稿（尚未提交）：`scheduled` 态写「保存后建立」，
///   绝不提前宣称「已安排」。
/// [reminderSwitchOn] = 「待办到期提醒」总开关（门 0；关 → 不投递不消费）。
/// [taskDone] = 任务已完成（完成即撤桥撤提醒，§4.7 状态表「已取消」一类）。
ReminderPlanPreview buildReminderPreview({
  required ReminderTaskSpec task,
  required ReminderGlobalSettings settings,
  required ReminderZone zone,
  required int nowMs,
  String? ledgerState,
  String? publishState,
  bool retryAttempted = false,
  bool publishInFlight = false,
  bool draft = false,
  bool reminderSwitchOn = true,
  bool taskDone = false,
}) {
  final plan = planTodoReminder(
    task: task,
    settings: settings,
    zone: zone,
    nowMs: nowMs,
  );
  final config = task.reminder;
  final notes = <String>[];

  // ── 状态判定（顺序 = 处置优先级；与发布门的关口顺序对齐）────────────────
  //   已完成 → 0 总开关 → 1 无提醒 / 关闭 / 无截止 → 3 DST 挂起 →
  //   账终局事实（consumed / skipped / canceled）→ 5 过点（含窗内迟发例外）→
  //   6 DND → 7/8 排程与投递。
  var kind = 'pendingSchedule';
  var status = '';

  // ── 过点但活账仍在有效窗（S10-2 不变量：迟发归对账器，不抢先作废）──────
  final liveWithinWindow =
      plan.state == 'unplanned' &&
      (ledgerState == 'scheduled' || ledgerState == 'deferred') &&
      plan.isPublishableAt(nowMs);

  if (taskDone) {
    kind = 'canceled';
    status = '任务已完成：提醒已取消，不会再排（完成即撤掉本条的提醒）。';
  } else if (!reminderSwitchOn) {
    kind = 'switchOff';
    status =
        '「待办到期提醒」总开关已关：这次不会投递（也不消费），'
        '重新开启后按当前计划重排。';
  } else if (config == null) {
    kind = 'notConfigured';
    status = draft ? '保存后本条不会配置提醒（不排提醒计划）。' : '不提醒：本条没有配置提醒（迁移存量保持不提醒）。';
    notes.add('没有配置就没有提醒计划，不会按任何默认值补发。');
  } else if (config.mode == 'off') {
    kind = 'off';
    status = '已关闭提醒：不排这次提醒，任务照常保存。';
  } else if (plan.state == 'none') {
    kind = 'noDue';
    status = '没有可用的截止日期，不排提醒（任务仍可保存，补上日期后才会算）。';
    notes.add('无截止日期不排提醒（§4.7 字段顺序：提醒挂在截止上）。');
  } else if (plan.state == 'timeNeedsConfirmation') {
    kind = 'timeNeedsConfirmation';
    status = _confirmationText(plan.unresolvedReason);
    notes.add('仅该条挂起，不消费、不影响其它提醒；改选有效时刻后重新评估。');
  } else if (ledgerState == 'consumed') {
    if (publishState == 'ok') {
      kind = 'delivered';
      status = '这次提醒已经投递过（同一截止版本只提醒一次）。';
    } else {
      final decision = decideRecovery(
        RecoveryFacts(
          taskExists: true,
          done: taskDone,
          reminderConfigured: true,
          plan: plan,
          ledgerState: ledgerState,
          ledgerPublishState: publishState,
          nowMs: nowMs,
          retryAttempted: retryAttempted,
          publishInFlight: publishInFlight,
        ),
      );
      (kind, status) = switch (decision.action) {
        'skip' => ('retryExpired', '已超过提醒有效期，未确认送达，不再补投。'),
        'republish' => ('publishUnconfirmed', '尚未确认送达。有效期内仍可补投一次，不保证送达。'),
        _ when retryAttempted => ('retryAttempted', '已尝试补投，尚未确认送达，不再重复投递。'),
        _ => ('publishUnconfirmed', '正在确认本次提醒的投递结果。'),
      };
    }
  } else if (ledgerState == 'skipped') {
    kind = 'skipped';
    final end = plan.windowEndEpoch ?? plan.deadlineEpoch;
    status = end != null
        ? '已跳过：提醒有效期在 ${_wallText(zone, end)} 结束，不补发。'
        : '已跳过：这次提醒不补发。';
  } else if (ledgerState == 'canceled') {
    kind = 'canceled';
    status = '已取消：提醒被关闭，或任务已完成 / 删除，不会再排。';
  } else if (plan.state == 'unplanned') {
    if (liveWithinWindow) {
      kind = 'lateWithinWindow';
      status =
          '基础提醒点已过，但仍在这次的有效窗内：由恢复对账按窗评估迟发'
          '（不保证送达）。';
      notes.add('已排程过的活账不会被时间流逝抢先作废（窗内迟发语义）。');
    } else {
      kind = 'basePointPassed';
      status = '基础提醒时间已过：本次不安排、不补发。';
      notes.add('改到未来时间才会重新计算提醒（过点不因顺延或换时区复活）。');
    }
  } else if (plan.state == 'deferred') {
    kind = 'deferred';
    final target = plan.deferredToEpoch;
    status = target == null
        ? '免打扰中：目标时刻不可用（不猜假目标）；本条挂起不消费。'
        : '免打扰中：目标顺延至 ${_wallText(zone, target)}；'
              '系统实际执行可能更晚，挂起不消费。';
    notes.add('免打扰窗内不发布、不消费本周期。');
  } else if (plan.state == 'scheduled') {
    if (ledgerState == 'unplanned') {
      // ⚠️ **unplanned 是准终局**（指挥器 / 恢复对账的既有不变量）：只有**真编辑**
      //   （截止 / 时刻 / 提醒配置变了）才重开排程；时间流逝或换时区不复活。
      //   能走到「计划未来 + 账 unplanned」这一组，通常正是刚改过截止 →
      //   如实说「按当前设置会重新建立」，不暗示「早就排好了」。
      kind = 'pendingSchedule';
      status =
          '这条曾记为过点；按当前截止与提醒设置会重新建立，'
          '不改期不会因时间流逝或换时区自行复活。';
    } else if (ledgerState == 'timeNeedsConfirmation') {
      // 账挂起但计划已可解（用户已消歧）→ 交恢复对账重评（PRO-AC-70 衔接）。
      kind = 'pendingSchedule';
      status = '上次因时间需确认挂起；确认后由恢复对账按当前计划重评。';
    } else if (ledgerState == 'scheduled') {
      kind = 'scheduled';
      status = '系统已接受安排，实际可能延迟或漏发。';
    } else if (ledgerState == 'deferred') {
      // 账还是免打扰挂起，但按当前设置已不落窗（例如免打扰刚关）→ 会重排。
      kind = 'pendingSchedule';
      status = '此前因免打扰挂起；按当前设置会重新排到基础点，尚未重新提交给系统。';
    } else {
      kind = 'pendingSchedule';
      status = draft
          ? '保存后按当前计划建立提醒（还没提交给系统，实际可能延迟或漏发）。'
          : '尚未建立排程：下次对账会按当前计划重评。';
    }
  }

  // ── 提醒选择说明（§4.7「提醒选择」一行的信息，落到说明行）───────────────
  //   ⚠️ 挂起态（自定义日期 / 时刻还没选完）不下「按选定的……」这类断言——
  //     那会把「还没选」说成「已按选择算」。
  final suspended = plan.state == 'timeNeedsConfirmation';
  // ⚠️ 账已记为过点、但按当前设置又能算出未来点（改期 / 免打扰设置变了）→
  //   只有真编辑才会重排；补一句，避免读者以为「马上就会响」。
  if (ledgerState == 'unplanned' && plan.state != 'unplanned' && !taskDone) {
    notes.add('这条提醒曾被记为过点：只有改截止 / 时刻或提醒方式才会重新计算。');
  }
  final windowEnd = plan.windowEndEpoch;
  if (windowEnd != null) {
    notes.add('截止时模式只在截止后三分钟内尝试。有效期在 ${_wallText(zone, windowEnd)} 结束，系统可能错过。');
  } else if (config != null && config.mode == 'offset') {
    notes.add('按${_leadLabel(config.offset)}的显式提前量。');
  } else if (config != null && config.mode == 'custom' && !suspended) {
    notes.add('自定义提醒：按选定的实际日期与时刻，不再叠减默认提前量。');
  }

  final baseText = _basePointText(plan, zone);
  final deferredText = config?.ringing != true
      ? _deferredText(plan, settings, zone)
      : switch (kind) {
          'scheduled' => '已提交响铃安排，实际可能延迟或漏响',
          'pendingSchedule' => '尚未提交响铃安排',
          'lateWithinWindow' => '有效期内可能补响',
          'timeNeedsConfirmation' => '确认时间后才评估响铃',
          'switchOff' => '总开关已关闭，本次不响铃',
          'delivered' => '这次提醒已投递',
          'publishUnconfirmed' || 'retryAttempted' => '响铃结果待确认',
          _ => '本次不安排响铃',
        };

  return ReminderPlanPreview(
    state: plan.state,
    statusKind: kind,
    basePointEpoch: plan.basePointEpoch,
    deferredToEpoch: plan.deferredToEpoch,
    basePointText: baseText,
    deferredText: deferredText,
    statusText: status,
    rows: <ReminderPreviewRow>[
      ReminderPreviewRow(label: kReminderPreviewBaseLabel, value: baseText),
      ReminderPreviewRow(
        label: kReminderPreviewDeferredLabel,
        value: deferredText,
      ),
      ReminderPreviewRow(label: kReminderPreviewStatusLabel, value: status),
    ],
    note: notes.isEmpty ? null : notes.join(' '),
  );
}

/// 基础点行（未算出 → 占位，**不编数字**）。
String _basePointText(ReminderPlan plan, ReminderZone zone) {
  final epoch = plan.basePointEpoch;
  return epoch == null ? _kNotComputable : _wallText(zone, epoch);
}

/// 免打扰后目标行（**只有真的顺延才写目标时刻**）。
///
/// · `deferred` → 顺延目标墙钟；
/// · `scheduled` → 是否落窗：窗开着写「不落免打扰，无需顺延」，关着写「已关闭」；
/// · 其余（本次不排 / 挂起）→ 如实写「本次不排」，不冒充「不受免打扰影响」。
String _deferredText(
  ReminderPlan plan,
  ReminderGlobalSettings settings,
  ReminderZone zone,
) {
  switch (plan.state) {
    case 'deferred':
      return '顺延到 ${_wallText(zone, plan.deferredToEpoch)}';
    case 'scheduled':
      return settings.dndEnabled ? '不落免打扰，无需顺延' : '免打扰已关闭，不做顺延';
    default:
      return _kNoDeferral;
  }
}

// ---------------------------------------------------------------------------
// 映射 / 读取辅助（两个入口共用；不复制规则）
// ---------------------------------------------------------------------------

/// 从**已解析字段**构造规划规格（详情 / 表单共用）。
///
/// ⚠️ 形状收敛**不在这里做第二套**：直接委托 [reminderTaskSpecOf]
///   （`reminder_commander.dart`）——它就是发布门 / 指挥器 / 对账器用的同一
///   映射（`todoNormalizeReminder` 收敛 mode / offset / customAt / occurrence）；
///   本函数只把「记录字段」拼成任务 Map 形状，不加任何新校验。
ReminderTaskSpec reminderTaskSpecOfFields({
  required String? dueDate,
  required String? dueTime,
  required Map<String, dynamic>? reminder,
}) {
  final task = <String, dynamic>{
    'dueISO': dueDate,
    'dueTime': dueTime,
    'reminder': reminder,
  };
  return reminderTaskSpecOf(task);
}

/// 读一条待办的提醒账（详情页展开预览用）。
///
/// 读失败 / 任务不在 / 无账 → null（**不伪造排程态**；诚实按「尚未建立」展示）。
Future<Map<String, dynamic>?> loadTodoLedgerOf(
  TodoStore store,
  String todoId,
) async {
  try {
    final read = await store.loadState();
    if (TodoStore.isReadError(read.state)) return null;
    for (final task in read.tasks) {
      if (task['id'] != todoId) continue;
      final ledger = todoNormalizeLedger(task['ledger']);
      if (ledger == null) return null;
      final delivery = read.deliveries[todoId];
      return {
        ...ledger,
        'retryAttempted': delivery?.retry == true,
        'publishInFlight': TodoPublishGate.inFlight(delivery),
      };
    }
  } on Object {
    return null;
  }
  return null;
}

/// 预览运行期输入（设置 / 时区 / 总开关）——**与发布门同一读取路径**。
///
/// ⚠️ 三段读取各自已有降级（偏好读不出来 → 产品默认；时区失败 →
///   `FixedOffsetZone`；总开关读不出来 → **开**）——本函数不再加第三套默认值。
Future<ReminderPreviewInputs> loadReminderPreviewInputs() async {
  final prefs = await loadTodoSettingsPrefs();
  final zone = await buildDeviceReminderZone();
  return ReminderPreviewInputs(
    settings: buildTodoReminderSettings(prefs),
    zone: zone,
    reminderSwitchOn: await readTodoReminderSwitch(),
  );
}

// ---------------------------------------------------------------------------
// 文案 / 格式化（私有）
// ---------------------------------------------------------------------------

/// 不可算的占位（**不编数字**）。
const String _kNotComputable = '—';

/// 本次不排的顺延行占位（不冒充「不受免打扰影响」）。
const String _kNoDeferral = '本次不排，无顺延目标';

/// epoch → 本地墙钟 `YYYY-MM-DD HH:mm`（zone 是唯一换算出口）。
String _wallText(ReminderZone zone, int? epochMs) {
  if (epochMs == null) return _kNotComputable;
  final wall = zone.decompose(epochMs);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${wall.dateKey} ${two(wall.minuteOfDay ~/ 60)}:'
      '${two(wall.minuteOfDay % 60)}';
}

/// 挂起原因 → 文案（§4.7「时间需确认」一行）。
String _confirmationText(String? reason) {
  switch (reason) {
    case 'gap':
      return '时间需确认：这个墙钟在本地不存在（夏令时跳变），要改选一个有效时刻。';
    case 'ambiguous':
      return '时间需确认：这个墙钟出现两次（夏令时重复），要选第一次或第二次。';
    default:
      return '时间需确认：日期或时刻不完整，补齐后才会排提醒。';
  }
}

/// 提前量 → 可读文案（与表单选项同一套措辞）。
String _leadLabel(String? lead) {
  switch (lead) {
    case '10m':
      return '提前 10 分钟';
    case '1h':
      return '提前 1 小时';
    case '1d':
      return '提前 1 天';
    case '7d':
      return '提前 7 天';
    default:
      return '提前 1 天';
  }
}
