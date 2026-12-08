// ============================================================================
// widgets/widget_projection_actions.dart —— 小组件**可操作写路径**的薄封装
// （方向 C · 2026-12-06 proposal-c §5.2）
// ----------------------------------------------------------------------------
// 【路径定版】小组件按钮（PendingIntent 广播）→ 原生 WidgetActionReceiver →
//   startHeadless（bg 通道 `run` 载荷 {action, id}）→ 本文件执行命令层 →
//   同一读取器重算投影 → 既有 bg 通道 `commit` 原子提交。
//
// 【纪律】
//   · **不绕过命令层唯一校验**：todo 撤销 15 秒硬窗口（AD-032/AD-034，
//     `todoUndoMs`）、习惯撤销只许今天（habit_commands）——本文件只调用
//     `TodoCommands` / `HabitsCommands` 并读取结构化结果，不改命令层；
//   · **复用同一读取器**（前台 / headless / 写路径同一口径）+ 同一原子写
//     提交链（原生单写者）；写失败**不假装成功**：把稳定原因码置写目标行
//     `writeError`，随同一份投影提交 → 原生如实渲染操作失败提示（过期撤销只解释原因，不引导重试）；
//   · 失败的投影仍然提交（数据没动 + 失败标记如实上桌）；下一次任意重算
//     （不带 writeError）天然清除该标记；
//   · 本文件**零 IO、零时钟**：now / 读取器 / 命令层全部注入（纯分发 +
//     加工），headless 入口（widget_projection_headless.dart）负责自举。
// ============================================================================

import 'dart:convert' show jsonDecode, jsonEncode;

import '../agent/data_repositories.dart' show ToolServices;
import 'widget_projection_reader.dart';

/// 动作码（bg 通道 `run` 载荷 `action` 逐字值；Dart ↔ Kotlin 两端一致）。

/// 待办：行内勾选完成。
const String kWidgetActionTodoComplete = 'todo.complete';

/// 待办：撤销窗口内取消完成（15 秒硬窗口由命令层裁决）。
const String kWidgetActionTodoUncomplete = 'todo.uncomplete';

/// 习惯：今日打卡。
const String kWidgetActionHabitCheckin = 'habit.checkin';

/// 习惯：撤销今天的打卡（当天可撤、无窗口，由命令层裁决）。
const String kWidgetActionHabitUndoCheckin = 'habit.undoCheckin';

/// 全部合法动作码（未知动作如实失败，不猜）。
const Set<String> kWidgetActions = <String>{
  kWidgetActionTodoComplete,
  kWidgetActionTodoUncomplete,
  kWidgetActionHabitCheckin,
  kWidgetActionHabitUndoCheckin,
};

/// 一次小组件动作的执行报告（与 headless 报告同一形状）。
class WidgetActionReport {
  /// 构造报告。
  const WidgetActionReport({
    required this.ok,
    required this.reason,
    required this.projectionJson,
  });

  /// 命令层是否落库成功（投影提交结果另见调用方）。
  final bool ok;

  /// 稳定原因码（成功 = `committed` / `recomputed`；失败 = 命令层原因码）。
  final String reason;

  /// 本次应提交的投影 JSON（失败时已对目标行置写 writeError）。
  final String projectionJson;
}

/// 执行一次小组件动作（或纯重算）并产出应提交的投影 JSON。
///
/// ⚠️ [action] 为 null / 空 = 纯重算（日期 / 时区 / 开机事件与动作同链路复用）。
/// ⚠️ 命令层失败时：重算结果**不改数据**，但对 [id] 行置写 `writeError`
///   （稳定原因码逐字透传）后再编码——操作失败提示（过期撤销只解释原因，不引导重试）如实上桌。
Future<WidgetActionReport> runWidgetActionAndRecompute({
  required WidgetProjectionReader reader,
  required ToolServices services,
  required String? action,
  required String? id,
  required DateTime now,
}) async {
  if (action == null || action.isEmpty) {
    // 纯重算（事件面 / 兜底）。
    final json = await reader.readJson(now: now);
    return WidgetActionReport(
      ok: true,
      reason: 'recomputed',
      projectionJson: json,
    );
  }
  final reason = await _runCommand(services, action, id);
  // ⚠️ 无论成败都重算：成功 → 新投影（行离开 / 状态翻转）；失败 → 数据
  //    没动，但对目标行置写失败标记（如实显示，不假装已打卡 / 已撤销）。
  final projection = await reader.readObject(
    now: now,
    expiredUndoFeedbackId:
        action == kWidgetActionTodoUncomplete && reason == 'undo_window_expired'
        ? id
        : null,
  );
  var json = projection.encode();
  if (reason != null) {
    json = _withRowWriteError(json, action: action, id: id, reason: reason);
    return WidgetActionReport(ok: false, reason: reason, projectionJson: json);
  }
  return WidgetActionReport(
    ok: true,
    reason: 'committed',
    projectionJson: json,
  );
}

/// 分发到命令层（唯一落库入口；返回 null = 成功，否则 = 稳定原因码）。
Future<String?> _runCommand(
  ToolServices services,
  String action,
  String? id,
) async {
  if (!kWidgetActions.contains(action)) return 'unsupported_action';
  if (id == null || id.isEmpty) return 'invalid_input';
  switch (action) {
    case kWidgetActionTodoComplete:
      final commands = services.todoCommands;
      if (commands == null) return 'commands_missing';
      final outcome = await commands.complete(id);
      return outcome.ok ? null : outcome.reason;
    case kWidgetActionTodoUncomplete:
      final commands = services.todoCommands;
      if (commands == null) return 'commands_missing';
      final outcome = await commands.uncomplete(id);
      return outcome.ok ? null : outcome.reason;
    case kWidgetActionHabitCheckin:
      final commands = services.habitsCommands;
      if (commands == null) return 'commands_missing';
      final outcome = await commands.checkIn(id);
      return outcome.ok ? null : outcome.reason;
    case kWidgetActionHabitUndoCheckin:
      final commands = services.habitsCommands;
      if (commands == null) return 'commands_missing';
      final outcome = await commands.uncheckToday(id);
      return outcome.ok ? null : outcome.reason;
  }
  return 'unsupported_action'; // 闭集穷尽后的兜底（switch 已覆盖全集）。
}

/// 对投影 JSON 里 [domain]（`todo` / `habits`）指定 [id] 行置写 `writeError`。
///
/// ⚠️ 只动这一行的这一个键；JSON 解不开（不可能路径）→ 原样返回
///   （失败标记丢失如实可查，不伪造标记破坏投影形状）。
String _withRowWriteError(
  String json, {
  required String action,
  required String? id,
  required String reason,
}) {
  if (id == null || id.isEmpty || !kWidgetActions.contains(action)) return json;
  try {
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, Object?>) return json;
    final map = decoded;
    final domain = action.startsWith('todo.') ? 'todo' : 'habits';
    final body = map[domain];
    if (body is Map<String, Object?>) {
      final rows = body['rows'];
      if (rows is List<Object?>) {
        body['rows'] = <Object?>[
          for (final row in rows)
            if (row is Map<String, Object?> && row['id'] == id)
              <String, Object?>{...row, 'writeError': reason}
            else
              row,
        ];
      }
    }
    final dashboard = map['dashboard'];
    if (dashboard is Map<String, Object?>) {
      final habits = dashboard['habits'];
      if (domain == 'habits' && habits is Map<String, Object?>) {
        _markRows(habits['rows'], id, reason);
      }
      final schedule = dashboard['schedule'];
      if (schedule is Map<String, Object?>) {
        for (final range in schedule.values.whereType<Map<String, Object?>>()) {
          _markRows(range['dateRows'], id, reason, module: domain);
          _markRows(range['moduleRows'], id, reason, module: domain);
        }
      }
    }
    return jsonEncode(map);
  } on Object {
    return json;
  }
}

void _markRows(Object? raw, String id, String reason, {String? module}) {
  if (raw is! List) return;
  for (final row in raw.whereType<Map<String, Object?>>()) {
    if (row['id'] == id && (module == null || row['module'] == module)) {
      row['writeError'] = reason;
    }
  }
}
