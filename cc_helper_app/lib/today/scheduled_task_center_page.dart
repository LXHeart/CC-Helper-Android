// ============================================================================
// today/scheduled_task_center_page.dart —— 定时任务中心页（P1-C · PA-2B 步骤 8）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 8（:110）、§4 测试行 8（:135-136）、§5 纪律 #3 / #4、§7 验收 #2 / #5 / #6；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §2 :540-545（独立任务中心）、§3.1 :551-564（字段表：`nextRunAt`
//     是读侧投影、`lastError` 为原因原文）、§3.3 :578-586（列表按 `nextRunAt`
//     排序、暂停置底、每行展示标题 / 下次执行 / 状态 / 上次执行结果、编辑只改
//     标题 / 触发规则 / 提醒内容三项、删除走确认门）、§3.5 :598-604（恢复时
//     询问一次是否补跑）、§6 :629（删除确认文案明示「历史执行结果随任务删除，
//     执行记录表未建之前无处可查」）、§9-C6 / C7 :679-680（无删除工具；
//     设置页 + 今日页双入口，模块数不变）；总则 :33（分层）、:34（读盘分态）、
//     「文案不写做不到的承诺」。
//
// 【职责】只做**呈现与用户动作入口**：
//   · 列表 / 下次执行 / 状态 / 上次执行结果 / 失败原因原文全部来自读侧投影：
//     任务来自 `ScheduledTaskCommands.list()`（活读），下次执行时间来自
//     `ScheduledTaskCommands.nextRunOf`（纯函数 `nextScheduledRun` 现算，
//     **不落盘、不缓存**）；文案复用 `agent/tools/scheduled_task_tools.dart`
//     的同一份标签函数（不在界面层另写一套说法）。
//   · 写动作只调命令层 `ScheduledTaskCommands`（`pause` / `resume` /
//     `previewResume` / `runNow` / `update` / `delete`），本文件不 import、
//     不 mutate 任何存储类型；到点执行语义全在引擎（本页只转接）。
//
// 【排序（设计 §3.3 :581）】三档：生效中 → 已结束的一次性任务（已执行完 /
//   已过期未执行，评审 C2）→ 暂停置底；同档按 `nextRunAt` **升序**；下次时间
//   算不出来的排在该档最后（不伪装成 0 / 今天 00:00）。排序算法与
//   `scheduled_task.query` 工具同一口径（那边是逐条读侧投影后排序，本页同样
//   现算，不新增第二套日历逻辑）。
//
// 【一次性任务的终态（评审 C2 / C9 / C11）】读侧由命令层 `oncePhaseOf` /
//   `nextRunOf` 判定：已执行完 / 已过期的一次性任务行上状态写「已执行完」/
//   「已过期未执行」（认领后失败的写「已执行完（失败）」、下次执行写「执行失败，
//   不会再执行」），不再显示「生效中 · 下次执行 …」，也不提供「暂停」；执行点
//   已过但仍在补发窗口内的写「某日 HH:mm（等下一次打开应用或后台扫描时补发）」，
//   不写「算不出来」也不暴露内部原因码；仍可手动执行 / 编辑标题 / 删除。
//
// 【编辑】支持五种周期和三种动作。已暂停任务经恢复弹窗决定是否补跑。
//   · 改触发规则后不用写下次执行时间：读侧投影按新规则重算（本页保存后重读）；
//   · 校验只在命令层一份（`validate`），对话框内的报错文案也来自同一码表。
//
// 【恢复（设计 §3.3 :583、§3.5 :601-603）】中心页直点「恢复」先经
//   `previewResume` 只读预览：有可补跑的点 → 弹窗提供补跑、跳过和取消，
//   再把答案一次性带进 `resume(catchUp: true / false)`（引擎文件头说明：
//   拿到 `catchUpPending` 后再调一次只会得到 `alreadyActive`，所以必须先问再调）。
//   与对话内 `scheduled_task.resume` 的确认卡路径分开（那条认确认卡 events 的
//   confirmationId，本页没有对话轮可承载确认单）。
//
// 【删除（设计 §3.3 :586、§6 :629）】没有 agent 工具；本页走强确认门
//   未确认不调命令层，删除后不再显示最近一次结果。
//
// 【读失败】`list()` 读失败（损坏 / 版本不认识 / IO 错误）→ 页面如实显示
//   「读不出来（读态：…）」+ 重试，**不伪装成「还没有定时任务」**；写动作
//   失败同样把原因原文 / 码表文案贴出来，不谎称成功。
//
// 【边界与准点（评审 C5）】「只在本机执行 / 关机强停后到点不执行」「到点后不
//   保证准点」与工具卡片共用引擎里的同一份常量（`kScheduledTaskBoundaryNote` /
//   `kScheduledTaskTimingNote` / `kScheduledTaskTimingShort`）：页脚写全句，生效中
//   的任务行在「下次执行」后面带一句短的；不在这里另写一套说法。
//
// 【分层】界面层：颜色 / 间距 / 圆角只走 `tokens/app_tokens.dart`；业务读
//   只经命令层（命令层再经 `ScheduledTaskStore` / RawStore）；不 import
//   `package:flutter`（经 `package:material_ui`）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/commands/command_outcome.dart' show CommandOutcome;
import '../agent/commands/scheduled_task_commands.dart'
    show
        ScheduledTaskCommands,
        ScheduledTaskListResult,
        errScheduledTaskActionTitleRequired,
        errScheduledTaskEngineMissing,
        errScheduledTaskMonthInvalid,
        errScheduledTaskTimeInvalid,
        scheduledTaskIsOnceTerminal,
        scheduledTaskOnceAwaitingScan;
import '../agent/tools/date_arg.dart' show normalizeTimeArg;
import '../agent/tools/scheduled_task_tools.dart'
    show
        kScheduledTaskWeekdayNames,
        scheduledTaskActionLabel,
        scheduledTaskLastResultLabel,
        scheduledTaskLocalStamp,
        scheduledTaskNextRunLabel,
        scheduledTaskReasonText,
        scheduledTaskStatusLabel,
        scheduledTaskTriggerLabel;
import '../chat/chat_controller.dart' show toolServicesProvider;
import '../core_logic/scheduled_task/next_scheduled_run.dart'
    show NextScheduledRun;
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../notify/scheduled_task_engine.dart'
    show
        ScheduledTaskResumePreview,
        scheduledTaskChangeAlreadyActive,
        scheduledTaskChangeCatchUpAlreadyDone,
        scheduledTaskChangeCatchUpDone,
        scheduledTaskChangeCatchUpFailed,
        scheduledTaskChangeNotFound,
        scheduledTaskChangeReadFailed,
        scheduledTaskChangeResumed,
        kScheduledTaskBoundaryNote,
        kScheduledTaskTimingNote,
        kScheduledTaskTimingShort;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../theme/app_theme.dart' show choiceLabelStyle;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../data_center/data_center_controller.dart'
    show scheduledTaskRevisionProvider;
import '../data_center/data_center_widgets.dart';

// ---------------------------------------------------------------------------
// 一、常量（文案 / 状态码）
// ---------------------------------------------------------------------------

/// 读态：这个服务包没接定时任务命令层（**不是**「没有任务」）。
const String kScheduledTaskDataLayerMissing =
    'scheduled_task_data_layer_missing';

/// 删除确认标题（强确认门；无 agent 工具）。
const String kScheduledTaskDeleteConfirmTitle = '删除这条定时任务？';

/// 删除确认正文里的**历史结果声明**（设计 §6 :629 原文口径）。
///
/// 「执行记录表未建之前无处可查」是事实而非免责：P1-E 之前执行结果只存任务
/// 自身的 `lastRunAt` / `lastResult` / `lastError`，任务删掉就没了。
const String kScheduledTaskDeleteConfirmHistoryLine = '删除后将无法查看这条任务的最近一次执行结果。';

/// 页脚说明（读侧事实：只保留最近一次执行结果）。
const String kScheduledTaskCenterFooterNote =
    '每条任务只保留最近一次执行结果（时间 / 结果 / 失败原因）。';

/// 页脚的系统边界文案（设计 §5 :619「手机关机 / 应用强停后到点不执行是系统
/// 边界，如实写进任务行说明，不当成 bug 修」）。
///
/// 与工具卡片是**同一份原文**（评审 C5：不再一处写「关机 / 强停后到点不执行」、
/// 另一处写「应用没运行…到点不会执行」）：两边都引用引擎的
/// [kScheduledTaskBoundaryNote]；准点那句同样共用 [kScheduledTaskTimingNote]。
const String kScheduledTaskCenterBoundaryNote = kScheduledTaskBoundaryNote;

/// 排序占位：下次执行时间算不出来 → 排在该组最后（不伪装成 0）。
const int _kScheduledTaskFarFuture = 8640000000000000;

// ---------------------------------------------------------------------------
// 二、读侧 Provider（中心页 / 今日页入口 / 设置页入口共用）
// ---------------------------------------------------------------------------

/// 定时任务命令层（界面入口共用）。
///
/// 生产 = `toolServicesProvider.scheduledTaskCommands`（会话 + 引擎延迟工厂
/// 已在 `chat/chat_controller.dart` 接好）；null = 该服务包没接定时任务域 →
/// 页面如实说「数据层没接上」，**不伪装成没有任务**。单测可直接覆盖本
/// Provider 注入固定时钟 / 时区 / 引擎。
final Provider<ScheduledTaskCommands?> scheduledTaskCommandsProvider =
    Provider<ScheduledTaskCommands?>((ref) {
      return ref.watch(toolServicesProvider).scheduledTaskCommands;
    });

/// 定时任务列表（**活读**：每次现读盘；写动作后由调用方 `invalidate`）。
///
/// 读失败 → [ScheduledTaskListResult.ok] 为 false + 读态，页面 / 入口据此
/// 如实处理（中心页显示读失败，今日页入口不渲染——读失败不伪装成「没有任务」）。
final FutureProvider<ScheduledTaskListResult> scheduledTaskListProvider =
    FutureProvider<ScheduledTaskListResult>((Ref ref) async {
      ref.watch(scheduledTaskRevisionProvider);
      final commands = ref.watch(scheduledTaskCommandsProvider);
      if (commands == null) {
        return const ScheduledTaskListResult(
          ok: false,
          state: kScheduledTaskDataLayerMissing,
        );
      }
      return commands.list();
    });

// ---------------------------------------------------------------------------
// 三、排序（设计 §3.3 :581）
// ---------------------------------------------------------------------------

/// 中心页排序：生效中 → 已结束的一次性任务 → 暂停置底；同档按 `nextRunAt`
/// 升序（算不出的排后）。
///
/// 与 `scheduled_task.query` 工具同一口径；`nextRunOf` 注入是为了不在这里
/// 另算一套日历（调用方传命令层的读侧投影）。已结束的一次性任务靠读侧
/// 投影的原因码判定（`nextRunOf` 返回「已执行完 / 已过期」算不出下次时间），
/// 评审 C2：执行完 / 过期的一次性任务不再混在生效中里排。
int _centerRank(ScheduledTaskRecord task, NextScheduledRun next) {
  if (task.isPaused) return 2;
  if (scheduledTaskIsOnceTerminal(next.reasonCode)) return 1;
  return 0;
}

/// 返回按状态分组、组内按下次执行时间升序排列的副本，保留 [tasks] 原顺序。
List<ScheduledTaskRecord> scheduledTaskCenterOrder(
  List<ScheduledTaskRecord> tasks,
  NextScheduledRun Function(ScheduledTaskRecord task) nextRunOf,
) {
  final ordered = List<ScheduledTaskRecord>.of(tasks);
  final nextAt = <String, int>{};
  final rank = <String, int>{};
  for (final task in tasks) {
    final next = nextRunOf(task);
    nextAt[task.id] = next.nextRunAt ?? _kScheduledTaskFarFuture;
    rank[task.id] = _centerRank(task, next);
  }
  ordered.sort((ScheduledTaskRecord a, ScheduledTaskRecord b) {
    final rankDiff = rank[a.id]!.compareTo(rank[b.id]!);
    if (rankDiff != 0) return rankDiff;
    return nextAt[a.id]!.compareTo(nextAt[b.id]!);
  });
  return ordered;
}

// ---------------------------------------------------------------------------
// 四、中心页
// ---------------------------------------------------------------------------

/// 定时任务中心页（设置页 / 今日页双入口；设计 §9-C7）。
class ScheduledTaskCenterPage extends ConsumerStatefulWidget {
  /// 构造中心页。
  const ScheduledTaskCenterPage({super.key, this.focusId});

  /// 从未送达提醒进入时，把对应任务排在最前。
  final String? focusId;

  @override
  ConsumerState<ScheduledTaskCenterPage> createState() =>
      _ScheduledTaskCenterPageState();
}

class _ScheduledTaskCenterPageState
    extends ConsumerState<ScheduledTaskCenterPage> {
  /// 正在跑动作的任务 id（防重复点按；null = 空闲）。
  String? _busyTaskId;
  String _filter = '全部';

  bool get _busy => _busyTaskId != null;

  /// 重新读盘（读侧投影不缓存：下次执行时间随新规则现算）。
  void _reload() => ref.invalidate(scheduledTaskListProvider);

  void _snack(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 跑一个任务级写动作（统一 busy 标记 / 失败兜底 / 写后重读）。
  ///
  /// [body] 返回给用户的一句结果（成功事实或失败原因文案）；异常不冒充成功。
  Future<void> _runTaskAction(
    ScheduledTaskRecord task,
    String label,
    Future<String> Function(ScheduledTaskCommands commands) body,
  ) async {
    if (_busy) return;
    final commands = ref.read(scheduledTaskCommandsProvider);
    if (commands == null) {
      _snack('定时任务的数据层还没接上，这里现在没法读写。');
      return;
    }
    setState(() => _busyTaskId = task.id);
    try {
      final message = await body(commands);
      if (!mounted) return;
      _reload();
      if (message.isNotEmpty) _snack(message);
    } on Object {
      if (mounted) {
        _reload();
        _snack('$label没完成，请重试。');
      }
    } finally {
      if (mounted) setState(() => _busyTaskId = null);
    }
  }

  Future<void> _pause(ScheduledTaskRecord task) {
    return _runTaskAction(task, '暂停', (ScheduledTaskCommands commands) async {
      final change = await commands.pause(task.id);
      if (!change.ok) {
        return scheduledTaskReasonText(
          change.reason ?? CommandOutcome.reasonSaveFailed,
        );
      }
      // 暂停前已到点却还没执行的那几次当场记成错过（评审 C4），有就明说。
      final missed = change.missedCount;
      if (missed > 0) {
        return '已暂停「${task.title}」：到点不执行；暂停前到点却还没执行的那 '
            '$missed 次已记成错过。';
      }
      return '已暂停「${task.title}」：到点不执行，暂停期间错过几次会记下来。';
    });
  }

  Future<void> _resume(ScheduledTaskRecord task) {
    return _runTaskAction(task, '恢复', (ScheduledTaskCommands commands) async {
      // 先只读预览（不写盘、不发通知）：要不要问补跑由引擎回算决定。
      final preview = await commands.previewResume(task.id);
      if (preview.state == errScheduledTaskEngineMissing) {
        return scheduledTaskReasonText(errScheduledTaskEngineMissing);
      }
      if (preview.state == scheduledTaskChangeAlreadyActive) {
        return '「${task.title}」本来就是生效中。';
      }
      if (preview.state == scheduledTaskChangeNotFound) {
        return scheduledTaskReasonText(CommandOutcome.reasonNotFound);
      }
      if (preview.state == scheduledTaskChangeReadFailed) {
        return '定时任务的数据读不出来（这次没有改动任何数据，可以稍后再试一次）。';
      }
      var catchUp = false;
      if (preview.asksCatchUp) {
        if (!mounted) return '';
        final decision = await _askCatchUp(task, preview);
        if (!mounted || decision == null) return '';
        catchUp = decision;
      }
      final change = await commands.resume(
        task.id,
        catchUp: preview.asksCatchUp ? catchUp : false,
      );
      switch (change.state) {
        case scheduledTaskChangeCatchUpDone:
          return '已恢复「${task.title}」，并补跑了暂停期间错过的那一次。';
        case scheduledTaskChangeCatchUpAlreadyDone:
          return '已恢复「${task.title}」；那一次错过之前已经补跑过，不重复发。';
        case scheduledTaskChangeCatchUpFailed:
          return '已恢复「${task.title}」，但补跑没完成：'
              '${scheduledTaskReasonText(change.reason ?? CommandOutcome.reasonSaveFailed)}';
        case scheduledTaskChangeResumed:
          return '已恢复「${task.title}」，从下一个周期继续。';
        case scheduledTaskChangeAlreadyActive:
          return '「${task.title}」本来就是生效中。';
        default:
          return scheduledTaskReasonText(
            change.reason ?? CommandOutcome.reasonSaveFailed,
          );
      }
    });
  }

  /// 「恢复后要补跑吗」弹窗（**恰问一次**；取消保持暂停）。
  Future<bool?> _askCatchUp(
    ScheduledTaskRecord task,
    ScheduledTaskResumePreview preview,
  ) async {
    final point = preview.catchUpPointMs;
    final pointLabel = point == null ? '上一次' : scheduledTaskLocalStamp(point);
    return showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('恢复后要补跑错过的那一次吗？'),
        content: Text(
          '「${task.title}」暂停期间错过 ${preview.missedCount} 次，最近一次是 $pointLabel。补跑将执行一次${scheduledTaskActionLabel(task)}。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('scheduled-task-catchup-skip'),
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('跳过后恢复'),
          ),
          FilledButton(
            key: const Key('scheduled-task-catchup-confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('补跑后恢复'),
          ),
        ],
      ),
    );
  }

  Future<void> _runNow(ScheduledTaskRecord task) {
    return _runTaskAction(task, '手动执行', (ScheduledTaskCommands commands) async {
      final change = await commands.runNow(task.id);
      if (!change.ok) {
        return scheduledTaskReasonText(
          change.reason ?? CommandOutcome.reasonSaveFailed,
        );
      }
      // 与工具卡「手动执行」的说明同一口径（评审 C3）：还没到点的照常；已经过了点
      // 但还没执行的那一次算这次手动执行做过、不再补发。
      return '已手动执行一次「${task.title}」：还没到点的执行照常；已经过了点但还没'
          '执行的那一次，算这次做过、不再补发。$kScheduledTaskTimingShort';
    });
  }

  /// 编辑（标题、触发规则、动作与启用状态；对话框自己走命令层校验）。
  Future<void> _edit(
    ScheduledTaskRecord? task,
    ScheduledTaskCommands commands,
  ) async {
    if (_busy) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) => _ScheduledTaskEditDialog(
        creating: task == null,
        task:
            task ??
            ScheduledTaskRecord.newTask(
              title: '',
              trigger: const ScheduledTaskTrigger(
                repeat: scheduledTaskRepeatDaily,
                time: '09:00',
              ),
              nowMs: commands.nowMs(),
            ),
        commands: commands,
      ),
    );
    if (!mounted || saved != true) return;
    _reload();
    _snack('已保存修改。');
  }

  /// 删除（**强确认门**；未确认不调命令层）。
  Future<void> _delete(ScheduledTaskRecord task) async {
    if (_busy) return;
    final confirmed = await showStrongConfirm(
      context,
      title: kScheduledTaskDeleteConfirmTitle,
      scopeLines: <String>[
        '「${task.title}」删除后不再执行，这个操作不能撤销。',
        kScheduledTaskDeleteConfirmHistoryLine,
      ],
      confirmLabel: '删除',
      destructive: true,
      confirmButtonKey: const Key('scheduled-task-delete-confirm'),
    );
    if (!confirmed || !mounted) return;
    await _runTaskAction(task, '删除', (ScheduledTaskCommands commands) async {
      final outcome = await commands.delete(task.id);
      if (!outcome.ok) return scheduledTaskReasonText(outcome.reason);
      return '已删除「${task.title}」。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final commands = ref.watch(scheduledTaskCommandsProvider);
    final read = ref.watch(scheduledTaskListProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(
        primary: true,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Text('定时任务中心'),
        actions: <Widget>[
          if (commands != null)
            TextButton(
              key: const Key('scheduled-task-add'),
              onPressed: _busy ? null : () => _edit(null, commands),
              child: const Text('新增'),
            ),
          IconButton(
            icon: LineIcon('refresh', size: 18, color: tokens.color('sub')),
            tooltip: '刷新定时任务',
            onPressed: _reload,
          ),
        ],
      ),
      body: SafeArea(
        top: true,
        bottom: true,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          children: <Widget>[..._body(tokens, commands, read), _footer(tokens)],
        ),
      ),
    );
  }

  List<Widget> _body(
    AppTokenSet tokens,
    ScheduledTaskCommands? commands,
    AsyncValue<ScheduledTaskListResult> read,
  ) {
    if (commands == null) {
      return <Widget>[
        _notice(
          tokens,
          '定时任务的数据层还没接上，这里现在没法读写。',
          key: const ValueKey<String>('scheduled-task-data-layer-missing'),
        ),
      ];
    }
    final result = read.value;
    if (read.isLoading && !read.hasValue) {
      return <Widget>[_loading(tokens)];
    }
    if (read.hasError) {
      return <Widget>[_readFailure(tokens, '读取失败')];
    }
    if (result == null) return <Widget>[_loading(tokens)];
    if (!result.ok) {
      return <Widget>[_readFailure(tokens, result.state)];
    }
    if (result.tasks.isEmpty) return <Widget>[_empty(tokens)];
    String stateOf(ScheduledTaskRecord task) => task.isPaused
        ? '已暂停'
        : scheduledTaskIsOnceTerminal(commands.nextRunOf(task).reasonCode)
        ? '已结束'
        : '运行中';
    final ordered = scheduledTaskCenterOrder(
      result.tasks
          .where((t) => _filter == '全部' || stateOf(t) == _filter)
          .toList(),
      commands.nextRunOf,
    );
    final index = ordered.indexWhere((t) => t.id == widget.focusId);
    if (index > 0) ordered.insert(0, ordered.removeAt(index));
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final label in ['全部', '运行中', '已暂停', '已结束'])
              DataCenterChip(
                label: label,
                selected: _filter == label,
                onTap: () => setState(() => _filter = label),
              ),
          ],
        ),
      ),
      _card(tokens, <Widget>[
        _sectionTitle(tokens, '任务列表'),
        if (ordered.isEmpty) _sectionTitle(tokens, '这个条件下没有任务'),
        for (final (index, task) in ordered.indexed) ...<Widget>[
          if (index > 0) _divider(tokens),
          _taskRow(task, commands, tokens),
        ],
      ]),
    ];
  }

  /// 读失败（**不伪装成「还没有定时任务」**）。
  Widget _readFailure(AppTokenSet tokens, String state) {
    return _notice(
      tokens,
      '定时任务的数据读不出来（读态：$state）。这次没有改动任何数据。',
      key: const ValueKey<String>('scheduled-task-read-failure'),
      trailing: TextButton(onPressed: _reload, child: const Text('重试')),
    );
  }

  Widget _loading(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sp4,
      vertical: 14,
    ),
    child: Text(
      '正在读取…',
      style: TextStyle(
        fontSize: AppFontScale.micro.size,
        color: tokens.color('sub'),
      ),
    ),
  );

  Widget _empty(AppTokenSet tokens) {
    return _card(tokens, <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          14,
          AppSpacing.sp4,
          14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '还没有定时任务',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tokens.color('text'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '点右上角新增，或在对话里说「每周一 9 点提醒我交物业费」。',
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _notice(
    AppTokenSet tokens,
    String message, {
    Key? key,
    Widget? trailing,
  }) {
    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        12,
        AppSpacing.sp4,
        12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _sectionTitle(AppTokenSet tokens, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sp4,
      12,
      AppSpacing.sp4,
      AppSpacing.sp2,
    ),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: tokens.color('text'),
      ),
    ),
  );

  Widget _card(AppTokenSet tokens, List<Widget> children) => DataCenterCard(
    margin: const EdgeInsets.symmetric(horizontal: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _divider(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.sp4, right: AppSpacing.sp4),
    child: Container(height: 1, color: tokens.color('line')),
  );

  /// 一条任务（标题 / 触发规则 / 下次执行 / 状态 / 上次执行结果 / 动作）。
  Widget _taskRow(
    ScheduledTaskRecord task,
    ScheduledTaskCommands commands,
    AppTokenSet tokens,
  ) {
    final next = commands.nextRunOf(task);
    final oncePhase = commands.oncePhaseOf(task);
    // 已执行完 / 已过期的一次性任务（评审 C2）：不再写「下次执行 …」，也不给「暂停」。
    final onceTerminal = scheduledTaskIsOnceTerminal(next.reasonCode);
    // 执行点已过、仍在补发窗口内（评审 C9）：这一行是「等下一次扫描补发」，
    // 不是「下次执行某时刻」，也不再叠「不保证准点」的短句。
    final awaitingScan = next.reasonCode == scheduledTaskOnceAwaitingScan;
    final nextLabel = scheduledTaskNextRunLabel(task, next, commands.zone);
    final nextLine = (onceTerminal || awaitingScan)
        ? nextLabel
        : (task.isPaused
              ? '下次执行 $nextLabel'
              : '下次执行 $nextLabel$kScheduledTaskTimingShort');
    final lastLabel = _lastResultLine(task);
    return Container(
      key: ValueKey<String>('scheduled-task-row-${task.id}'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 10, AppSpacing.sp4, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: AppFontScale.rowTitle.weight,
                        height: AppFontScale.rowTitle.lineHeight,
                        color: tokens.color('text'),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${scheduledTaskStatusLabel(task, oncePhase: oncePhase)} · '
                      '${scheduledTaskTriggerLabel(task.trigger)}',
                      key: ValueKey<String>('scheduled-task-status-${task.id}'),
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: 1.45,
                        color: tokens.color('sub'),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nextLine,
                      key: ValueKey<String>('scheduled-task-next-${task.id}'),
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: 1.45,
                        color: tokens.color('text-2'),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lastLabel,
                      key: ValueKey<String>('scheduled-task-last-${task.id}'),
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: 1.45,
                        color: task.lastResult == scheduledTaskResultFailed
                            ? tokens.color('danger')
                            : tokens.color('sub'),
                      ),
                    ),
                    if (!task.isActionSupported) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        '动作类型不在支持范围（${task.actionKind}），到点不会执行。',
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          height: 1.45,
                          color: tokens.color('danger'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: <Widget>[
              if (task.isPaused)
                TextButton(
                  key: ValueKey<String>('scheduled-task-resume-${task.id}'),
                  onPressed: _busy ? null : () => _resume(task),
                  style: recordActionStyle(tokens),
                  child: const Text('恢复'),
                )
              else if (!onceTerminal)
                TextButton(
                  key: ValueKey<String>('scheduled-task-pause-${task.id}'),
                  onPressed: _busy ? null : () => _pause(task),
                  style: recordActionStyle(tokens),
                  child: const Text('暂停'),
                ),
              TextButton(
                key: ValueKey<String>('scheduled-task-run-${task.id}'),
                onPressed: _busy ? null : () => _runNow(task),
                style: recordActionStyle(tokens),
                child: const Text('手动执行'),
              ),
              TextButton(
                key: ValueKey<String>('scheduled-task-edit-${task.id}'),
                onPressed: _busy ? null : () => _edit(task, commands),
                style: recordActionStyle(tokens),
                child: const Text('编辑'),
              ),
              TextButton(
                key: ValueKey<String>('scheduled-task-delete-${task.id}'),
                onPressed: _busy ? null : () => _delete(task),
                style: recordActionStyle(tokens, danger: true),
                child: const Text('删除'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 上次执行结果一行（失败带原因原文；错过次数不只靠颜色表意）。
  ///
  /// `lastResult = missed` 时 [scheduledTaskLastResultLabel] 已经说「暂停期间
  /// 错过 N 次」，这里不再重复；`missedCount > 0` 但结果不是 missed 时补一句，
  /// 让「暂停期间错过 N 次」在任何状态下都出现在行上（设计 §3.5 :600）。
  String _lastResultLine(ScheduledTaskRecord task) {
    final base = scheduledTaskLastResultLabel(task);
    if (task.missedCount > 0 && task.lastResult != scheduledTaskResultMissed) {
      return '$base · 暂停期间错过 ${task.missedCount} 次';
    }
    return base;
  }

  /// 页脚：系统边界 + 不保证准点 + 执行记录表未建的事实（文案不写做不到的承诺）。
  Widget _footer(AppTokenSet tokens) => Padding(
    key: const ValueKey<String>('scheduled-task-boundary-note'),
    padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 14, AppSpacing.sp4, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          kScheduledTaskCenterBoundaryNote,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          kScheduledTaskTimingNote,
          key: const ValueKey<String>('scheduled-task-timing-note'),
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          kScheduledTaskCenterFooterNote,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// 五、编辑对话框（标题、触发规则、动作与启用状态）
// ---------------------------------------------------------------------------

/// 编辑一条任务的对话框（保存成功返回 true）。
///
/// 触发规则用**五档 repeat + 时刻 + 周几 / 月 / 日**（不引入 Cron 输入）；
/// 校验与写入都走命令层（`validate` / `update`）——本对话框不产生第二条写路径。
class _ScheduledTaskEditDialog extends StatefulWidget {
  const _ScheduledTaskEditDialog({
    required this.task,
    required this.commands,
    required this.creating,
  });
  final bool creating;

  final ScheduledTaskRecord task;
  final ScheduledTaskCommands commands;

  @override
  State<_ScheduledTaskEditDialog> createState() =>
      _ScheduledTaskEditDialogState();
}

class _ScheduledTaskEditDialogState extends State<_ScheduledTaskEditDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.task.title,
  );
  late final TextEditingController _time = TextEditingController(
    text: widget.task.trigger.time ?? '',
  );
  late final TextEditingController _month = TextEditingController(
    text: widget.task.trigger.month?.toString() ?? '',
  );
  late final TextEditingController _day = TextEditingController(
    text: widget.task.trigger.dayOfMonth?.toString() ?? '',
  );
  late final TextEditingController _remindTitle = TextEditingController(
    text: _actionText('title'),
  );
  late final TextEditingController _remindBody = TextEditingController(
    text: _actionText('body'),
  );
  late String _repeat = widget.task.trigger.repeat;
  late final _date = TextEditingController(
    text:
        widget.task.trigger.onceDate ??
        widget.commands.zone.localDateKey(
          widget.creating || _repeat != scheduledTaskRepeatNone
              ? widget.commands.nowMs()
              : widget.task.createdAt,
        ),
  );
  late String _kind = widget.task.actionKind;
  late bool _enabled = widget.task.isActive;
  String? get _onceDate =>
      _repeat != scheduledTaskRepeatNone ? null : _date.text.trim();
  late int? _weekday = widget.task.trigger.weekday;
  String? _error;
  bool _saving = false;

  bool get _isRemind => _kind == scheduledTaskActionRemind;

  bool get _isCreateSchedule => _kind == scheduledTaskActionCreateSchedule;

  bool get _legacySchedule =>
      widget.task.actionKind == scheduledTaskActionCreateSchedule &&
      widget.task.action[scheduledTaskActionVersionKey] == null;

  /// 到点建日程的落点预览（执行日 · 开始 · 30 分钟 · 结束；跨午夜标次日）。
  String? _schedulePreviewLabel() {
    final raw = _time.text.trim();
    final time = raw.isEmpty ? null : normalizeTimeArg(raw);
    if (time == null) return null;
    final span = scheduledTaskScheduleSpanOf(time);
    if (span == null) return null;
    final trigger = ScheduledTaskTrigger(
      repeat: _repeat,
      onceDate: _onceDate,
      time: time,
      weekday: _repeat == scheduledTaskRepeatWeekly ? _weekday : null,
      month: _repeat == scheduledTaskRepeatYearly ? _parseInt(_month) : null,
      dayOfMonth:
          _repeat == scheduledTaskRepeatMonthly ||
              _repeat == scheduledTaskRepeatYearly
          ? _parseInt(_day)
          : null,
    );
    final next = widget.commands.nextRunOf(
      widget.task.copyWith(trigger: trigger),
    );
    final at = next.nextRunAt;
    final date = at == null ? null : widget.commands.zone.localDateKey(at);
    if (date == null || date.isEmpty) return null;
    final end = span.nextDay ? '次日 ${span.endTime}' : span.endTime;
    return '到点建：$date $time 开始 · '
        '$scheduledTaskCreateScheduleMinutes 分钟（$end 结束）';
  }

  String _actionText(String key) {
    final value = widget.task.action[key];
    return value is String ? value : '';
  }

  @override
  void dispose() {
    _title.dispose();
    _time.dispose();
    _date.dispose();
    _month.dispose();
    _day.dispose();
    _remindTitle.dispose();
    _remindBody.dispose();
    super.dispose();
  }

  int? _parseInt(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      // ① 时刻：宽容数字形（`9:00` → `09:00`），认不出就如实报，不猜。
      final timeText = _time.text.trim();
      String? time;
      if (timeText.isNotEmpty) {
        time = normalizeTimeArg(timeText);
        if (time == null) {
          _failWith(errScheduledTaskTimeInvalid);
          return;
        }
      }
      // ② 单字段「有值但越界」要说清是哪个字段（命令层的缺口码只说「先定」，
      //    会把「输了 13」说成「没输」）。
      final monthText = _month.text.trim();
      final dayText = _day.text.trim();
      final isYearly = _repeat == scheduledTaskRepeatYearly;
      final isMonthly = _repeat == scheduledTaskRepeatMonthly;
      final month = isYearly ? _parseInt(_month) : null;
      final dayOfMonth = isMonthly || isYearly ? _parseInt(_day) : null;
      if (isYearly &&
          monthText.isNotEmpty &&
          scheduledTaskNormalizeMonth(month) == null) {
        _failWith(errScheduledTaskMonthInvalid);
        return;
      }
      if ((isMonthly || isYearly) &&
          dayText.isNotEmpty &&
          scheduledTaskNormalizeDayOfMonth(dayOfMonth) == null) {
        _failWith(scheduledTaskErrorDayOfMonthInvalid);
        return;
      }
      final trigger = ScheduledTaskTrigger(
        repeat: _repeat,
        onceDate: _onceDate,
        time: time,
        weekday: _repeat == scheduledTaskRepeatWeekly ? _weekday : null,
        month: month,
        dayOfMonth: dayOfMonth,
      );
      // ③ 提醒内容（仅 remind）：空标题 / 空正文 = 清掉该字段，发送时标题
      //    缺省用任务标题（与引擎 `scheduledTaskReminderCopy` 同口径）。
      Map<String, dynamic>? action;
      if (_isRemind) {
        final actionTitle = _remindTitle.text.trim();
        final actionBody = _remindBody.text.trim();
        action = <String, dynamic>{
          if (actionTitle.isNotEmpty) 'title': actionTitle,
          if (actionBody.isNotEmpty) 'body': actionBody,
        };
      } else if (_isCreateSchedule) {
        // 新语义：保存时写成版本 2 —— 开始 = 触发时刻、固定 30 分钟、
        // 正文进备注；地点沿用原值（不在本对话框里编辑）。
        final actionTitle = _remindTitle.text.trim();
        if (actionTitle.isEmpty) {
          _failWith(errScheduledTaskActionTitleRequired);
          return;
        }
        final actionBody = _remindBody.text.trim();
        final locationRaw = widget.task.action['location'];
        action = <String, dynamic>{
          'title': actionTitle,
          if (actionBody.isNotEmpty) 'body': actionBody,
          if (locationRaw is String && locationRaw.trim().isNotEmpty)
            'location': locationRaw.trim(),
          scheduledTaskActionVersionKey: scheduledTaskCreateScheduleVersion,
        };
        if (_legacySchedule &&
            actionTitle == _actionText('title') &&
            actionBody == _actionText('body')) {
          action = widget.task.action;
        }
      } else {
        action = {
          if (_kind == widget.task.actionKind) ...widget.task.action,
          'title': _remindTitle.text.trim(),
          'body': _remindBody.text.trim(),
        };
      }
      final title = _title.text.trim();
      final candidate = widget.task.copyWith(
        actionKind: _kind,
        status: _enabled
            ? scheduledTaskStatusActive
            : scheduledTaskStatusPaused,
        title: title,
        trigger: trigger,
        action: action,
      );
      // 唯一校验入口（编辑不重新套「一次性任务今天时刻已过」的创建时拦截）。
      final problem = widget.commands.validate(
        candidate,
        enforceOnceTime: widget.creating,
      );
      if (problem != null) {
        _failWith(problem);
        return;
      }
      final outcome = widget.creating
          ? await widget.commands.add(candidate)
          : await widget.commands.update(
              widget.task.id,
              actionKind: _kind,
              enabled: _enabled,
              title: title,
              trigger: trigger,
              action: action,
            );
      if (!outcome.ok) {
        _failWith(outcome.reason);
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object {
      if (mounted) _failWith(CommandOutcome.reasonSaveFailed);
    }
  }

  void _failWith(String code) {
    if (!mounted) return;
    setState(() {
      _error = code;
      _saving = false;
    });
  }

  String _repeatLabel(String repeat) {
    switch (repeat) {
      case scheduledTaskRepeatDaily:
        return '每天';
      case scheduledTaskRepeatWeekly:
        return '每周';
      case scheduledTaskRepeatMonthly:
        return '每月';
      case scheduledTaskRepeatYearly:
        return '每年';
      default:
        return '只执行一次';
    }
  }

  Widget _label(AppTokenSet tokens, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: AppFontScale.bodySmall.size,
        fontWeight: FontWeight.w600,
        color: tokens.color('sub'),
      ),
    ),
  );

  Widget _chip(
    String key,
    String label, {
    required bool selected,
    required VoidCallback onSelected,
  }) => ChoiceChip(
    key: ValueKey<String>(key),
    label: Text(label),
    selected: selected,
    labelStyle: choiceLabelStyle(
      AppTokens.of(Theme.of(context).brightness),
      selected,
    ),
    showCheckmark: false,
    onSelected: (_) => onSelected(),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final isWeekly = _repeat == scheduledTaskRepeatWeekly;
    final isMonthly = _repeat == scheduledTaskRepeatMonthly;
    final isYearly = _repeat == scheduledTaskRepeatYearly;
    return AlertDialog(
      backgroundColor: tokens.color('card'),
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-lg')),
      ),
      title: Text(widget.creating ? '新增定时任务' : '编辑定时任务'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _label(tokens, '标题（1–50 字）'),
          TextField(
            key: const ValueKey<String>('scheduled-task-edit-title'),
            controller: _title,
            maxLines: 1,
          ),
          const SizedBox(height: AppSpacing.sp4),
          _label(tokens, '触发规则'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final repeat in scheduledTaskRepeats)
                _chip(
                  'scheduled-task-edit-repeat-$repeat',
                  _repeatLabel(repeat),
                  selected: _repeat == repeat,
                  onSelected: () => setState(() => _repeat = repeat),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sp2),
          TextField(
            key: const ValueKey<String>('scheduled-task-edit-time'),
            controller: _time,
            // 落点预览跟着时刻走（建日程的预览要用当前输入现算）。
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '执行时刻',
              hintText: '09:00',
            ),
          ),
          if (_repeat == scheduledTaskRepeatNone)
            TextField(
              key: const Key('scheduled-task-edit-date'),
              controller: _date,
              decoration: const InputDecoration(labelText: '执行日期（YYYY-MM-DD）'),
              onChanged: (_) => setState(() {}),
            ),
          if (isWeekly) ...<Widget>[
            const SizedBox(height: AppSpacing.sp2),
            _label(tokens, '每周几'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (var weekday = 1; weekday <= 7; weekday++)
                  _chip(
                    'scheduled-task-edit-weekday-$weekday',
                    kScheduledTaskWeekdayNames[weekday - 1],
                    selected: _weekday == weekday,
                    onSelected: () => setState(() => _weekday = weekday),
                  ),
              ],
            ),
          ],
          if (isYearly) ...<Widget>[
            const SizedBox(height: AppSpacing.sp2),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-month'),
              controller: _month,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: '月份（1–12）',
                hintText: '12',
              ),
            ),
          ],
          if (isMonthly || isYearly) ...<Widget>[
            const SizedBox(height: AppSpacing.sp2),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-day'),
              controller: _day,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: '日号（1–31）',
                hintText: '31',
                helperText: '没有这一天的月份按月末算，不挪到下月',
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sp4),
          if (widget.creating || !widget.task.isPaused)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('启用'),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          Wrap(
            spacing: 6,
            children: [
              for (final kind in scheduledTaskActionKinds)
                _chip(
                  'scheduled-task-kind-$kind',
                  switch (kind) {
                    scheduledTaskActionRemind => '提醒',
                    scheduledTaskActionCreateSchedule => '建日程',
                    _ => '建待办',
                  },
                  selected: kind == _kind,
                  onSelected: () => setState(() => _kind = kind),
                ),
            ],
          ),
          if (_isRemind) ...<Widget>[
            _label(tokens, '提醒内容'),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-remind-title'),
              controller: _remindTitle,
              maxLines: 1,
              decoration: const InputDecoration(labelText: '提醒标题（留空则用任务标题）'),
            ),
            const SizedBox(height: AppSpacing.sp2),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-remind-body'),
              controller: _remindBody,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '提醒正文（最多 200 字，可留空）',
              ),
            ),
          ] else if (_isCreateSchedule) ...<Widget>[
            _label(tokens, '日程内容'),
            if (_legacySchedule) const Text('原日程保留原时段。修改日程标题或正文后，才改用下方预览的时段。'),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-schedule-title'),
              controller: _remindTitle,
              maxLines: 1,
              decoration: const InputDecoration(labelText: '日程标题（必填）'),
            ),
            const SizedBox(height: AppSpacing.sp2),
            TextField(
              key: const ValueKey<String>('scheduled-task-edit-schedule-body'),
              controller: _remindBody,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '正文（进日程备注，最多 200 字，可留空）',
              ),
            ),
            const SizedBox(height: AppSpacing.sp2),
            Text(
              _schedulePreviewLabel() ?? '先定好执行时刻，这里显示实际落点。',
              key: const ValueKey<String>(
                'scheduled-task-edit-schedule-preview',
              ),
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ] else ...[
            TextField(
              key: const Key('scheduled-task-edit-todo-title'),
              controller: _remindTitle,
              decoration: const InputDecoration(labelText: '待办标题（必填）'),
            ),
            TextField(
              key: const Key('scheduled-task-edit-todo-body'),
              controller: _remindBody,
              maxLines: 3,
              decoration: const InputDecoration(labelText: '待办备注（最多 200 字）'),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp3),
            Text(
              scheduledTaskReasonText(_error!),
              key: const ValueKey<String>('scheduled-task-edit-error'),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: 1.45,
                color: tokens.color('danger'),
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('scheduled-task-edit-cancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          key: const ValueKey<String>('scheduled-task-edit-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}
