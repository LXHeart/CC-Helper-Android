// ============================================================================
// test/notify/scheduled_task_engine_test.dart —— P1-C · PA-2B 步骤 5
// 定时任务执行引擎（到点触发 · 计划点复用 reminder_planner · 发布门防重投 ·
// 三动作 · 执行结果写回 · 失败不重试 · 触发挂接段）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//       §3 步骤 5（:107）、§4 测试行 5 与「5 挂接」（:131 / :137）、
//       §5 行为纪律 #3 / #4 / #5（:153-155）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §3.1（三动作 / 结果字段 :551-564）、§3.3 :584、§3.4 :590-595、
//       §3.5 :598-604、§6 :624-629、§7（提醒管线 / 存储键）。
//
// 【覆盖】
//   E1  到点 `remind`：发一条提醒（经发布门）+ 写 lastRunAt / success / 无错误。
//   E2  同一执行点重投不重发：同一 now 跑两次只有一条；且「lastRunAt == 计划点」
//       经 `evaluatePublishGate` 直接判 drop(alreadyConsumed)（防重投判据）。
//   E3  未到期 → 零次（不写、不发）。
//   E4  `create_todo`：到点建一条待办（到期日默认当天）+「已自动建待办」告知。
//   E5  `create_schedule`：到点建一条日程（开始日 = 当天）+「已自动建日程」告知。
//   E6  动作写盘失败 → lastResult=failed + lastError 原文；第二次扫描**不重试**。
//   E7  发布失败 → failed + 「提醒发布失败」；第二次扫描不重试。
//   E8  认领写盘失败 → 如实中止、**不发布**（否则会重投）。
//   E9  已暂停 → 到点不执行、不写（暂停期间错过计数归步骤 6）。
//   E10 集外 actionKind / 触发规则缺口 → 不执行、不写。
//   E11 免打扰：到点落窗 → 不认领不发；解除后的下一次扫描补发一次。
//   E12 超出补发窗口（执行点 > 1 天前）→ 不补发，但在任务行留痕（评审 C6）。
//   E13 计划点同源：引擎执行点 == planner `basePointEpoch` == `nextScheduledRun`。
//   E14 读盘失败（损坏档）→ 报告 readFailed、不执行、不覆盖坏档。
//   E15 触发挂接段 `runScheduledTaskDueSegment`（后台扫描段；前台的
//       `runScheduledTaskDueCheck` 直接调 `runDueTasks`，不走这个段）：到期执行
//       恰一次、未到期零次；段内抛错不外抛（下一次扫描照常）。
//   E16 一次性任务（`repeat = none`）只执行一次：次日扫描不再执行（按创建日
//       的那一个执行点收口）。
//   E17 通知权限被拒 → 受阻不认领（保留提醒资格），授权后下一次照常发。
//
// 【步骤 6 追加】S1–S14（暂停 / 恢复 / 错过，设计 §3.5 :598-604）：
//   S1  暂停期间跨 2 个执行点 → missedCount=2 / lastResult=missed /
//       lastRunAt 不变 / 不发；同一 now 重算幂等。
//   S2  区间起点 = 已消费水位：暂停前已消费的执行点不算（S2b：未处理的算）。
//   S3  暂停的 create_todo 到点也不建（无副作用）。
//   S4  恢复（对话内载体）：先恢复、有错过时签一张补跑确认单、询问恰一次。
//   S5  确认补跑：按原动作执行恰一次、记 lastRunAt / success；重复确认不重投。
//   S6  不确认：不补发、只保留计数；恢复后从下一周期继续、不自动补跑。
//   S7  中心页载体：catchUp=false 只恢复；catchUp=true 恢复并补跑一次。
//   S8  一次性任务暂停跨过那一个执行点 → 计数 1、补跑点 = 创建日。
//   S9  补跑凭证校验：伪造 / 串任务 / 计数或版本过期 / 非执行点一律拒绝。
//   S10 暂停期间的错过不进未送达中心（带对照组：待办表里真有一条错过的提醒，
//       未送达中心读得到它——定时任务的那一个点不被报成未送达；评审 T6）。
//   S11 暂停写入：status=paused、水位不动、暂停前未处理的到期点当场记成错过
//       （评审 C4）；再暂停计数归零；重复暂停不重置。
//   S12 回算写盘失败：不谎报（missedCountSaved=false）。
//   S13 恢复写盘失败：状态不变、不签发确认单。
//   S14 没有错过点时恢复不询问。
//   S15 后台扫描段（`runScheduledTaskDueSegment`）同样回算错过次数。
//   S16 恢复前只读预览（中心页弹窗用）：不写盘、给出计数与补跑点。
//
// 【PA-2B 评审修订追加】R1–R6（C3 / C4 / C5 / C6 / C8 / T4）：
//   R1  C4：到点未扫描 → 编辑标题（命令层 `update`）→ 下一次扫描照常执行。
//   R2  C3：手动执行按执行点算——到点前手动执行过的（循环 / 一次性）到点仍
//       执行；到点后未扫描时手动执行 = 那一次已消费、不补发。
//   R3  C6：超窗留痕只留一次；留痕写失败 → `traceSaved=false`、水位不动。
//   R4  C8：`action.dueInDays` 每次按执行当天解析；绝对 `dueDate` 原样用。
//   R5  C5：准点文案里的数字与 `background_scan.dart` 的调度常量对应。
//   R6  T4：`runHeadlessScan` 里定时任务段排在 todo 对账段之后（源码顺序）。
//
// 【夹具】`FakeRawStore`（内存 RawStore，可编排写失败）+ `FakeNotifyGateway`
//   （记录发过什么 / 可编排失败）。时钟经 `nowMs` 注入，时区用固定偏移
//   `FixedOffsetZone(+08:00)`（不用设备本地时区，断言不受机器时区影响）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/scheduled_task_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/background_scan.dart'
    show
        kDailyScanHour,
        kDailyScanMinute,
        kFallbackScanHours,
        runScheduledTaskDueSegment;
import 'package:cc_helper_app/notify/missed_reminders.dart'
    show MissedReason, MissedReminder, missedTodoReminders;
import 'package:cc_helper_app/notify/publish_gate.dart'
    show evaluatePublishGate;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart' show AlertPayload;
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/settings/notification_permission.dart'
    show NotificationPermissionState;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'notify_fakes.dart';

// ── 受控时间（东八区 2026-12-14 是周一）──────────────────────────────────
/// 任务创建时刻：2026-12-14 00:00 +08:00。
const int _kCreatedMs = 1797177600000;

/// 每日 09:00 任务在 2026-12-14 的执行点。
const int _kPointMs = 1797210000000;

/// 扫描时刻：2026-12-14 10:00 +08:00（执行点已过）。
const int _kScanMs = 1797213600000;

/// 2026-12-14 08:30 +08:00（执行点未到）。
const int _kBeforeMs = 1797208200000;

/// 2026-12-14 23:30 +08:00（免打扰窗内）。
const int _kDndScanMs = 1797262200000;

/// 2026-12-15 08:30 +08:00（免打扰窗已解除）。
const int _kAfterDndMs = 1797294600000;

/// 2026-12-17 08:30 +08:00（周四；周一的执行点已过去 3 天）。
const int _kThursdayMs = 1797467400000;

// ── 步骤 6（暂停 / 恢复 / 错过回算）用的受控时间 ──────────────────────────

/// 2026-12-15 09:00 +08:00（次日的执行点）。
const int _kNextDayPointMs = 1797296400000;

/// 2026-12-15 10:00 +08:00（次日扫描；12-15 09:00 已过）。
const int _kNextDayScanMs = 1797300000000;

/// 2026-12-14 11:00 +08:00（当天 09:00 已过、暂停后还没有新的执行点）。
const int _kSameDayLateMs = 1797217200000;

/// 2026-12-16 09:00 +08:00（再下一个周期的执行点）。
const int _kDayAfterNextPointMs = 1797382800000;

/// 2026-12-16 10:00 +08:00（再下一个周期的扫描）。
const int _kDayAfterNextScanMs = 1797386400000;

/// 固定偏移时区（+08:00；与机器本地时区无关）。
const ReminderZone _kZone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 固定扫描日（`_kScanMs` 的本地日）。
const String _kScanDate = '2026-12-14';

/// 记录「尝试发了几次」的假网关（`FakeNotifyGateway.show` 只记成功，不够）。
class _CountingGateway extends FakeNotifyGateway {
  /// 尝试发布的次数（成功 + 失败）。
  int showAttempts = 0;

  @override
  Future<bool> show(AlertPayload payload) async {
    showAttempts += 1;
    return super.show(payload);
  }
}

/// 测试台：一套会话 / 引擎 / 网关 / 可变时钟。
class _Harness {
  _Harness() {
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    );
    session = StorageSession(service);
    gateway = _CountingGateway();
    final todoCommands = TodoCommands(service.todoStore);
    engine = ScheduledTaskEngine(
      ScheduledTaskEngineDeps(
        store: service.scheduledTaskStore,
        gateway: gateway,
        settings: () => settings,
        zone: _kZone,
        nowMs: () => nowMs,
        todoCommands: todoCommands,
        scheduleCommands: ScheduleCommands(
          service.scheduleStore,
          todoCommands: todoCommands,
        ),
      ),
    );
  }

  /// 原始存储（可编排故障 / 看盘）。
  final FakeRawStore raw = FakeRawStore();

  /// 存储编排层。
  late final StorageService service;

  /// 存储会话（后台段入口要）。
  late final StorageSession session;

  /// 假通知网关。
  late final _CountingGateway gateway;

  /// 被引擎使用的引擎实例。
  late final ScheduledTaskEngine engine;

  /// 当前扫描时刻（可变：同一台机器里跨日）。
  int nowMs = _kScanMs;

  /// 全局提醒设置（默认免打扰关；可改）。
  ReminderGlobalSettings settings = const ReminderGlobalSettings(
    dndEnabled: false,
  );

  /// 直接写入任务表（前置状态）。
  Future<void> seed(List<ScheduledTaskRecord> tasks) async {
    final result = await service.scheduledTaskStore.mutate(
      (List<ScheduledTaskRecord> current) => tasks,
    );
    expect(result['ok'], isTrue, reason: '夹具写盘失败：${result['reason']}');
  }

  /// 读回唯一任务。
  Future<ScheduledTaskRecord> taskOf(String id) async {
    final read = await service.scheduledTaskStore.loadState();
    return read.tasks.firstWhere((ScheduledTaskRecord t) => t.id == id);
  }
}

/// 一条合法的 `remind` 任务（默认每日 09:00）。
ScheduledTaskRecord _remindTask({
  String id = 'st1n0',
  String title = '提醒我交物业费',
  ScheduledTaskTrigger trigger = const ScheduledTaskTrigger(
    repeat: scheduledTaskRepeatDaily,
    time: '09:00',
  ),
  Map<String, dynamic> action = const <String, dynamic>{
    'title': '交物业费',
    'body': '今天是最后一天',
  },
  String status = scheduledTaskStatusActive,
  String actionKind = scheduledTaskActionRemind,
  int createdAt = _kCreatedMs,
}) {
  return ScheduledTaskRecord.newTask(
    id: id,
    title: title,
    trigger: trigger,
    actionKind: actionKind,
    action: action,
    status: status,
    nowMs: createdAt,
  );
}

/// 一条**已暂停**的任务（原生构造，形状 = 引擎 `pauseTask` 写出来的样子）。
///
/// 步骤 6 的暂停写入 = 「`status = paused` + `updatedAt = 暂停时刻`（只是
/// revision）+ `missedCount = 0`」，**水位不动**（评审 C4）。夹具默认
/// `consumedThrough = pausedAt`：表示「暂停之前到点的执行点都已被消费」——
/// 引擎真跑出这种状态时水位 = 最后一个已执行的点，它与暂停时刻之间没有别的
/// 执行点，取 `pausedAt` 等价。「暂停前还有没处理的到期点」的场景直接走
/// 引擎的 `pauseTask`（S11 / R1），不用夹具摆。
ScheduledTaskRecord _pausedTask({
  String id = 'st1n0',
  ScheduledTaskTrigger trigger = const ScheduledTaskTrigger(
    repeat: scheduledTaskRepeatDaily,
    time: '09:00',
  ),
  Map<String, dynamic> action = const <String, dynamic>{
    'title': '交物业费',
    'body': '今天是最后一天',
  },
  String actionKind = scheduledTaskActionRemind,
  int createdAt = _kCreatedMs,
  int pausedAt = _kCreatedMs,
  int? consumedThrough,
  int missedCount = 0,
  String? lastResult,
  int? lastRunAt,
}) {
  return ScheduledTaskRecord(
    id: id,
    title: '提醒我交物业费',
    trigger: trigger,
    actionKind: actionKind,
    action: action,
    status: scheduledTaskStatusPaused,
    createdAt: createdAt,
    updatedAt: pausedAt,
    consumedThrough: consumedThrough ?? pausedAt,
    missedCount: missedCount,
    lastResult: lastResult,
    lastRunAt: lastRunAt,
  );
}

/// 读 `lib/` 下源码并去掉整行注释（源码顺序断言只看代码）。
String _codeOf(String relative) {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i += 1) {
    final probe = File('${dir.path}/lib/notify/background_scan.dart');
    if (probe.existsSync()) {
      final source = File('${dir.path}/lib/$relative').readAsStringSync();
      return source
          .split('\n')
          .where((String line) => !line.trimLeft().startsWith('//'))
          .join('\n');
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 lib/notify/background_scan.dart）');
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime.fromMillisecondsSinceEpoch(_kScanMs);
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  test('AL3 跟进扫描仅执行当天一次约定，普通任务不提前运行，过日不补问', () async {
    final task = _remindTask(
      id: 'follow-1234567890abcdef',
      title: '跟进面试',
      trigger: const ScheduledTaskTrigger(
        repeat: scheduledTaskRepeatNone,
        onceDate: _kScanDate,
        time: '09:00',
      ),
      action: const {'body': '面试有消息了吗？', 'followUp': true},
    );
    final h = _Harness();
    await h.seed([_remindTask(), task]);
    final result = await h.engine.runDueTasks(followOnly: true);
    expect(result.executedCount, 1);
    expect((await h.taskOf('st1n0')).lastRunAt, isNull);
    expect(h.gateway.shown.single.body, '有一件你让我跟进的事');
    expect(
      h.gateway.shown.single.itemId,
      'scheduled-task:${task.id}:$_kPointMs',
    );
    expect((await h.engine.runDueTasks(followOnly: true)).executedCount, 0);
    final late = _Harness()..nowMs = _kNextDayScanMs;
    await late.seed([task]);
    expect((await late.engine.runDueTasks(followOnly: true)).executedCount, 0);
    expect(late.gateway.shown, isEmpty);
  });

  test('E1 到点 remind：发一条提醒（经发布门）+ 写 lastRunAt / success', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);

    final report = await h.engine.runDueTasks();

    expect(report.state, 'ok');
    expect(report.isReadError, isFalse);
    expect(report.runs, hasLength(1));
    expect(report.runs.single.verdict, scheduledTaskRunExecuted);
    expect(report.runs.single.executionPointMs, _kPointMs);
    expect(report.runs.single.executionDateKey, _kScanDate);
    expect(report.executedCount, 1);

    // 提醒内容取 action（标题 / 正文），走既有通知通道。
    expect(h.gateway.showAttempts, 1);
    final payload = h.gateway.shown.single;
    expect(payload.title, '交物业费');
    expect(payload.body, '今天是最后一天');
    expect(payload.itemId, scheduledTaskAlertItemId('st1n0'));
    expect(payload.dateKey, _kScanDate);
    expect(payload.bucket, kScheduledTaskPushBucket);

    // 执行结果写回。
    final task = await h.taskOf('st1n0');
    expect(task.lastRunAt, _kPointMs);
    expect(task.lastResult, scheduledTaskResultSuccess);
    expect(task.lastError, isNull);
  });

  test('E2 同一执行点重投不重发（认领在前 / 防重投）', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);

    await h.engine.runDueTasks();
    final second = await h.engine.runDueTasks();

    expect(h.gateway.showAttempts, 1, reason: '同一执行点只发一次');
    expect(h.gateway.shown, hasLength(1));
    expect(second.runs.single.verdict, scheduledTaskRunSkipped);
    expect(second.runs.single.reason, scheduledTaskSkipNotDue);
    expect(second.executedCount, 0);

    // 门侧判据：lastRunAt 已等于计划点 → drop(alreadyConsumed)。
    final task = await h.taskOf('st1n0');
    final plan = planTodoReminder(
      task: scheduledTaskReminderSpec(
        task: task,
        executionDateKey: _kScanDate,
        scanDateKey: _kScanDate,
      ),
      settings: const ReminderGlobalSettings(dndEnabled: false),
      zone: _kZone,
      nowMs: _kScanMs,
    );
    final decision = evaluatePublishGate(
      scheduledTaskGateFacts(
        task: task,
        plan: plan,
        nowMs: _kScanMs,
        notificationAllowed: true,
        settings: const ReminderGlobalSettings(dndEnabled: false),
        zone: _kZone,
      ),
    );
    expect(decision.verdict, 'drop');
    expect(decision.reason, 'alreadyConsumed');
  });

  test('E3 未到期 → 零次（不写、不发）', () async {
    final h = _Harness()..nowMs = _kBeforeMs;
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);
    h.raw.writeLog.clear(); // 夹具写盘不算「引擎写了盘」

    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunSkipped);
    expect(report.runs.single.reason, scheduledTaskSkipNotDue);
    expect(h.gateway.showAttempts, 0);
    final task = await h.taskOf('st1n0');
    expect(task.lastRunAt, isNull, reason: '未到期不写任何东西');
    expect(task.lastResult, isNull);
    expect(h.raw.writeLog, isEmpty, reason: '连写盘都不该发生');
  });

  test('E16 一次性任务（none）只执行一次：次日扫描不再执行', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatNone,
          time: '09:00',
        ),
      ),
    ]);

    final first = await h.engine.runDueTasks();
    expect(first.runs.single.verdict, scheduledTaskRunExecuted);
    expect(h.gateway.showAttempts, 1);

    // 次日扫描：水位已被认领抬到它自己的那一个执行点（创建日 09:00）→ 收口。
    h.nowMs = _kAfterDndMs; // 2026-12-15 08:30
    final second = await h.engine.runDueTasks();
    expect(second.runs.single.verdict, scheduledTaskRunSkipped);
    expect(second.runs.single.reason, scheduledTaskSkipAlreadyRun);
    expect(h.gateway.showAttempts, 1, reason: '一次性任务不重复提醒');
  });

  test('E4 create_todo：到点建一条待办（到期日默认当天）+ 告知', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        actionKind: scheduledTaskActionCreateTodo,
        action: const <String, dynamic>{'title': '买牛奶'},
      ),
    ]);

    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunExecuted);
    final todos = (await h.service.todoStore.loadState()).tasks;
    expect(todos, hasLength(1));
    expect(todos.single['title'], '买牛奶');
    expect(todos.single['dueISO'], _kScanDate, reason: '到期日默认当天');
    expect(h.gateway.shown.single.title, '已自动建待办：买牛奶');
    expect(h.gateway.shown.single.body, '到期日 $_kScanDate');
    final task = await h.taskOf('st1n0');
    expect(task.lastResult, scheduledTaskResultSuccess);
    expect(task.lastError, isNull);
  });

  test('E5 create_schedule：到点建一条日程 + 告知', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        actionKind: scheduledTaskActionCreateSchedule,
        action: const <String, dynamic>{
          'title': '晨会',
          'startTime': '09:30',
          'endTime': '10:00',
          'location': '会议室',
        },
      ),
    ]);

    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunExecuted);
    final events = (await h.service.scheduleStore.loadState()).events;
    expect(events, hasLength(1));
    expect(events.single.title, '晨会');
    expect(events.single.startDate, _kScanDate);
    expect(events.single.startTime, '09:30');
    expect(events.single.endTime, '10:00');
    expect(events.single.location, '会议室');
    expect(h.gateway.shown.single.title, '已自动建日程：晨会');
    expect(h.gateway.shown.single.body, contains('09:30'));
  });

  test('E5b create_schedule 新语义：执行时刻开始 · 30 分钟 · 正文进备注 · 跨午夜次日结束', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '23:45',
        ),
        actionKind: scheduledTaskActionCreateSchedule,
        action: const <String, dynamic>{
          'title': '收拾厨房',
          'body': '带垃圾下楼',
          'location': '厨房',
          scheduledTaskActionVersionKey: scheduledTaskCreateScheduleVersion,
        },
      ),
    ]);

    // 扫描时刻挪到当天 23:50（23:45 的执行点已过）。
    h.nowMs = 1797263400000;
    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunExecuted);
    final events = (await h.service.scheduleStore.loadState()).events;
    expect(events, hasLength(1));
    final event = events.single;
    expect(event.title, '收拾厨房');
    expect(event.startDate, _kScanDate, reason: '当天开始');
    expect(event.startTime, '23:45');
    expect(event.endDate, '2026-12-15', reason: '加 30 分钟跨到次日');
    expect(event.endTime, '00:15');
    expect(event.note, '带垃圾下楼', reason: '正文进日程备注');
    expect(event.location, '厨房');
    expect(h.gateway.shown.single.title, '已自动建日程：收拾厨房');
    expect(h.gateway.shown.single.body, '2026-12-14 23:45–00:15 · 厨房 · 带垃圾下楼');
  });

  test('E6 动作写盘失败 → failed + 原因原文；第二次扫描不重试', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        actionKind: scheduledTaskActionCreateTodo,
        action: const <String, dynamic>{'title': '买牛奶'},
      ),
    ]);
    h.raw.failWriteKeys.add(StorageKeys.todo);

    final first = await h.engine.runDueTasks();

    expect(first.runs.single.verdict, scheduledTaskRunFailed);
    expect(first.runs.single.reason, '自动建待办失败：save_failed');
    expect(h.gateway.showAttempts, 0, reason: '动作失败不发告知');
    final task = await h.taskOf('st1n0');
    expect(task.lastRunAt, _kPointMs);
    expect(task.lastResult, scheduledTaskResultFailed);
    expect(task.lastError, '自动建待办失败：save_failed');

    // 不自动重试：第二次扫描不再尝试写待办、也不再发提醒。
    final todoWritesBefore = h.raw.writeLog
        .where((String key) => key == StorageKeys.todo)
        .length;
    final second = await h.engine.runDueTasks();
    expect(second.runs.single.verdict, scheduledTaskRunSkipped);
    expect(second.runs.single.reason, scheduledTaskSkipNotDue);
    expect(
      h.raw.writeLog.where((String key) => key == StorageKeys.todo).length,
      todoWritesBefore,
    );
    expect((await h.service.todoStore.loadState()).tasks, isEmpty);
  });

  test('E7 发布失败 → failed + 原因原文；第二次扫描不重试', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);
    h.gateway.showSucceeds = false;

    final first = await h.engine.runDueTasks();

    expect(first.runs.single.verdict, scheduledTaskRunFailed);
    expect(first.runs.single.reason, kScheduledTaskErrorPublishFailed);
    final task = await h.taskOf('st1n0');
    expect(task.lastResult, scheduledTaskResultFailed);
    expect(task.lastError, kScheduledTaskErrorPublishFailed);
    expect(task.lastRunAt, _kPointMs);

    await h.engine.runDueTasks();
    expect(h.gateway.showAttempts, 1, reason: '失败不自动重试');
  });

  test('E8 认领写盘失败 → 中止、不发布（认领在前）', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);
    h.raw.failWriteKeys.add(StorageKeys.scheduledTasks);

    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunClaimFailed);
    expect(report.runs.single.reason, 'saveFailed');
    expect(h.gateway.showAttempts, 0, reason: '认领没落盘就不发布');
  });

  test('E17 通知权限被拒 → 受阻不认领，授权后下一次照常发', () async {
    final h = _Harness();
    h.gateway.permission = NotificationPermissionState.denied;
    await h.seed(<ScheduledTaskRecord>[_remindTask()]);

    final blocked = await h.engine.runDueTasks();

    expect(blocked.runs.single.verdict, scheduledTaskRunBlockedPermission);
    expect(h.gateway.showAttempts, 0);
    final task = await h.taskOf('st1n0');
    expect(task.lastRunAt, isNull, reason: '受阻不认领 → 保留提醒资格');

    // 授权后（下一次扫描）照常执行。
    h.gateway.permission = NotificationPermissionState.allowed;
    final again = await h.engine.runDueTasks();
    expect(again.runs.single.verdict, scheduledTaskRunExecuted);
    expect(h.gateway.showAttempts, 1);
  });

  test('E9 已暂停 → 到点不执行、不写执行结果（错过计数归步骤 6 回算）', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(status: scheduledTaskStatusPaused),
      _remindTask(
        id: 'st2n0',
        status: scheduledTaskStatusPaused,
        actionKind: scheduledTaskActionCreateTodo,
        action: const <String, dynamic>{'title': '买牛奶'},
      ),
    ]);

    final report = await h.engine.runDueTasks();

    expect(report.runs, hasLength(2));
    for (final run in report.runs) {
      expect(run.verdict, scheduledTaskRunSkipped);
      expect(run.reason, scheduledTaskSkipPaused);
    }
    expect(h.gateway.showAttempts, 0);
    expect((await h.service.todoStore.loadState()).tasks, isEmpty);

    // 步骤 6 起：暂停任务在扫描时回算错过次数（任务在 12-14 00:00 创建即暂停，
    // 12-14 09:00 是暂停窗口内已过的一个执行点）→ missedCount = 1、
    // lastResult = missed、**不改 lastRunAt**（从没执行过）。
    final first = await h.taskOf('st1n0');
    expect(first.lastRunAt, isNull, reason: '暂停不伪装成执行过');
    expect(first.lastResult, scheduledTaskResultMissed);
    expect(first.missedCount, 1);
    expect(first.updatedAt, _kCreatedMs, reason: '回算不改区间起点');
    expect(report.runs.first.missedCount, 1);
    expect(report.runs.first.missedCountSaved, isTrue);
  });

  test('E10 集外 actionKind / 触发规则缺口 → 不执行、不写', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(id: 'st1n0', actionKind: 'send_email'),
      _remindTask(
        id: 'st2n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatWeekly,
          time: '09:00',
        ),
      ),
    ]);
    h.raw.writeLog.clear(); // 夹具写盘不算「引擎写了盘」

    final report = await h.engine.runDueTasks();

    expect(report.runs, hasLength(2));
    expect(report.runs[0].verdict, scheduledTaskRunSkipped);
    expect(report.runs[0].reason, scheduledTaskSkipUnsupportedAction);
    expect(report.runs[1].verdict, scheduledTaskRunSkipped);
    expect(report.runs[1].reason, scheduledTaskErrorWeekdayRequired);
    expect(h.gateway.showAttempts, 0);
    expect(h.raw.writeLog, isEmpty);
  });

  test('E11 免打扰：落窗不发不认领；解除后下一次扫描补发一次', () async {
    final h = _Harness()..nowMs = _kDndScanMs;
    h.settings = const ReminderGlobalSettings(
      dndEnabled: true,
      dndStartMinute: 22 * 60,
      dndEndMinute: 8 * 60,
    );
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '23:00',
        ),
      ),
    ]);

    final first = await h.engine.runDueTasks();

    expect(first.runs.single.verdict, scheduledTaskRunDeferred);
    expect(first.runs.single.reason, 'dnd');
    expect(first.runs.single.deferredToMs, isNotNull);
    expect(h.gateway.showAttempts, 0);
    var task = await h.taskOf('st1n0');
    expect(task.lastRunAt, isNull, reason: '受阻不认领（保留提醒资格）');

    // 跨午夜解除后（次日 08:30）补发：执行点是昨晚 23:00。
    h.nowMs = _kAfterDndMs;
    final second = await h.engine.runDueTasks();

    expect(second.runs.single.verdict, scheduledTaskRunExecuted);
    expect(second.runs.single.executionPointMs, _kDndScanMs - 30 * 60000);
    expect(h.gateway.shown, hasLength(1));
    task = await h.taskOf('st1n0');
    expect(task.lastRunAt, _kDndScanMs - 30 * 60000);
    expect(task.lastResult, scheduledTaskResultSuccess);
  });

  test('E12 超出补发窗口（执行点 > 1 天前）→ 不补发，但在任务行留痕（评审 C6）', () async {
    final h = _Harness()..nowMs = _kThursdayMs;
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatWeekly,
          time: '09:00',
          weekday: 1,
        ),
      ),
    ]);

    final report = await h.engine.runDueTasks();

    expect(report.runs.single.verdict, scheduledTaskRunSkipped);
    expect(report.runs.single.reason, scheduledTaskSkipCatchUpExpired);
    expect(
      report.runs.single.executionPointMs,
      _kPointMs,
      reason: '判到了周一 09:00',
    );
    expect(report.runs.single.executionDateKey, _kScanDate);
    expect(report.runs.single.traceSaved, isTrue, reason: '留痕写盘成功');
    expect(h.gateway.showAttempts, 0);
    final task = await h.taskOf('st1n0');
    expect(task.lastRunAt, isNull, reason: '系统边界：那一次没执行，不伪装成执行过');
    // 评审 C6：那一次没执行要能在任务行上看到（上次执行结果 = 失败 + 原因原文）。
    expect(task.lastResult, scheduledTaskResultFailed);
    expect(
      task.lastError,
      scheduledTaskCatchUpExpiredError(
        executionDateKey: _kScanDate,
        time: '09:00',
      ),
    );
    expect(task.lastError, contains('$_kScanDate 09:00'), reason: '写明是哪一次');
    expect(task.lastError, contains('不补发'), reason: '写明不补发');
    expect(task.consumedThrough, _kPointMs, reason: '水位抬到该执行点（同一个点不重复留痕）');
  });

  test('E13 计划点同源：执行点 == planner 计划点 == nextScheduledRun', () async {
    final h = _Harness();
    final task = _remindTask();
    await h.seed(<ScheduledTaskRecord>[task]);

    final report = await h.engine.runDueTasks();
    final point = report.runs.single.executionPointMs;

    // ① reminder_planner 直接算（同一份适配输入）→ 计划点相同。
    final plan = planTodoReminder(
      task: scheduledTaskReminderSpec(
        task: task,
        executionDateKey: _kScanDate,
        scanDateKey: _kScanDate,
      ),
      settings: const ReminderGlobalSettings(dndEnabled: false),
      zone: _kZone,
      nowMs: _kScanMs,
    );
    expect(plan.basePointEpoch, point);
    // ② 步骤 2 的下次执行时间纯函数 → 同一个点（没有第二套数字）。
    final next = nextScheduledRun(
      trigger: task.trigger,
      nowMs: task.createdAt,
      zone: const ReminderZoneTaskZone(_kZone),
    );
    expect(next.nextRunAt, point);
    expect(point, _kPointMs);
  });

  test('E14 读盘失败（损坏档）→ readFailed、不执行、不覆盖坏档', () async {
    final h = _Harness();
    const broken = '{ 这不是合法 JSON';
    h.raw.seed(StorageKeys.scheduledTasks, broken);

    final report = await h.engine.runDueTasks();

    expect(report.isReadError, isTrue);
    expect(report.reason, 'corrupted');
    expect(report.runs, isEmpty);
    expect(h.gateway.showAttempts, 0);
    expect(h.raw.disk[StorageKeys.scheduledTasks], broken);
    expect(h.raw.writeLog, isEmpty);
  });

  test('E15 触发挂接段：到期恰一次、未到期零次；段内抛错不外抛', () async {
    final h = _Harness();
    await h.seed(<ScheduledTaskRecord>[
      _remindTask(id: 'st1n0'),
      _remindTask(
        id: 'st2n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '23:00',
        ),
      ),
    ]);

    ScheduledTaskDueReport? captured;
    // 走真正的后台扫描段入口（workmanager 的 runHeadlessScan 调它；前台的
    // `runScheduledTaskDueCheck` 不经这个段、直接调 `runDueTasks`——R6 钉住调用顺序）。
    await runScheduledTaskDueSegment(
      session: h.session,
      gateway: h.gateway,
      zone: _kZone,
      nowMs: () => h.nowMs,
      run: (ScheduledTaskEngine engine) async {
        captured = await engine.runDueTasks();
      },
    );

    expect(captured, isNotNull);
    expect(captured!.executedCount, 1, reason: '到期的那条执行一次');
    expect(h.gateway.showAttempts, 1, reason: '未到期的不发');
    final notDue = captured!.runs.firstWhere(
      (ScheduledTaskDueRun run) => run.taskId == 'st2n0',
    );
    expect(notDue.verdict, scheduledTaskRunSkipped);
    expect(notDue.reason, scheduledTaskSkipNotDue);

    // 段内抛错 → 不外抛（留给下一次扫描；其它段不被连累）。
    await runScheduledTaskDueSegment(
      session: h.session,
      gateway: h.gateway,
      zone: _kZone,
      nowMs: () => h.nowMs,
      run: (ScheduledTaskEngine engine) async {
        throw StateError('segment boom');
      },
    );
    expect(h.gateway.showAttempts, 1, reason: '抛错那次没有执行任何动作');

    // 下一次扫描照常（状态没被破坏）。
    h.nowMs = _kAfterDndMs;
    await runScheduledTaskDueSegment(
      session: h.session,
      gateway: h.gateway,
      zone: _kZone,
      nowMs: () => h.nowMs,
    );
    expect(h.gateway.showAttempts, 2, reason: '下一次扫描把 12-15 09:00 的那条发了');
    final late = await h.taskOf('st2n0');
    expect(late.lastResult, scheduledTaskResultSuccess);
    expect(late.lastRunAt, isNotNull);
  });

  // ══════════════════════════════════════════════════════════════════════════
  // 步骤 6：暂停 / 恢复与错过处理（设计 §3.3 :583、§3.5 :598-604；
  // 工单 §4 测试行 6）
  // ══════════════════════════════════════════════════════════════════════════

  group('S 暂停 / 恢复与错过（步骤 6）', () {
    test('S1 暂停期间跨过 2 个执行点：missedCount=2、lastResult=missed、'
        'lastRunAt 不变、不发提醒；回算幂等', () async {
      final h = _Harness();
      // 12-14 00:00 创建即暂停；12-15 10:00 扫描。
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;

      final report = await h.engine.runDueTasks();

      final run = report.runs.single;
      expect(run.verdict, scheduledTaskRunSkipped);
      expect(run.reason, scheduledTaskSkipPaused);
      expect(run.missedCount, 2, reason: '12-14 09:00 + 12-15 09:00');
      expect(run.missedCountSaved, isTrue);
      expect(h.gateway.showAttempts, 0, reason: '暂停期间不发提醒');

      final task = await h.taskOf('st1n0');
      expect(task.missedCount, 2);
      expect(task.lastResult, scheduledTaskResultMissed);
      expect(task.lastRunAt, isNull, reason: '错过不伪装成执行过');
      expect(task.updatedAt, _kCreatedMs, reason: '回算不改区间起点');

      // 幂等：同一个 now 再扫一次仍 2（全量重算，不是逐次累加）。
      final again = await h.engine.runDueTasks();
      expect(again.runs.single.missedCount, 2);
      expect((await h.taskOf('st1n0')).missedCount, 2);
      expect(h.gateway.showAttempts, 0);
    });

    test('S2 区间起点 = 已消费水位：暂停前已消费的执行点不算错过', () async {
      final h = _Harness();
      // 12-14 10:00 才暂停，且当天 09:00 那一次在暂停之前已经执行过（水位 = 10:00）。
      await h.seed(<ScheduledTaskRecord>[_pausedTask(pausedAt: _kScanMs)]);
      h.nowMs = _kNextDayScanMs;

      await h.engine.runDueTasks();

      final task = await h.taskOf('st1n0');
      expect(task.missedCount, 1, reason: '只有 12-15 09:00 在暂停区间内');
      expect(task.lastResult, scheduledTaskResultMissed);
    });

    test('S2b 暂停前到点却没执行的点也在区间里（水位仍是创建时刻）', () async {
      final h = _Harness();
      // 12-14 10:00 暂停，但当天 09:00 那一次还没被处理（水位 = 00:00）→ 它不会
      // 再执行了，必须算进错过（评审 C4：不让它无痕消失）。
      await h.seed(<ScheduledTaskRecord>[
        _pausedTask(pausedAt: _kScanMs, consumedThrough: _kCreatedMs),
      ]);
      h.nowMs = _kNextDayScanMs;

      await h.engine.runDueTasks();

      final task = await h.taskOf('st1n0');
      expect(task.missedCount, 2, reason: '12-14 09:00（暂停前未处理）+ 12-15 09:00');
      expect(task.lastResult, scheduledTaskResultMissed);
      expect(task.lastRunAt, isNull);
    });

    test('S3 暂停任务到点不建待办（create_todo 也不执行）', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[
        _pausedTask(
          actionKind: scheduledTaskActionCreateTodo,
          action: const <String, dynamic>{'title': '买牛奶'},
        ),
      ]);
      h.nowMs = _kNextDayScanMs;

      final report = await h.engine.runDueTasks();

      expect(report.runs.single.reason, scheduledTaskSkipPaused);
      expect((await h.service.todoStore.loadState()).tasks, isEmpty);
      expect(h.gateway.showAttempts, 0);
      expect((await h.taskOf('st1n0')).missedCount, 2);
    });

    test('S4 恢复（对话内载体）：先恢复、有错过时返回补跑询问恰一次', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks(); // 先把错过记成 2

      final resumed = await h.engine.resumeTask(taskId: 'st1n0');

      expect(resumed.state, scheduledTaskChangeCatchUpPending);
      expect(resumed.needsCatchUpConfirmation, isTrue);
      expect(resumed.isResumed, isTrue);
      expect(resumed.missedCount, 2);
      expect(resumed.catchUpPointMs, _kNextDayPointMs, reason: '最近一个错过的执行点');
      expect(resumed.confirmationId, isNotNull);
      expect(
        resumed.confirmationId,
        scheduledTaskResumeConfirmationId(
          taskId: 'st1n0',
          catchUpPointMs: _kNextDayPointMs,
          missedCount: 2,
          resumeRevisionMs: _kNextDayScanMs,
        ),
        reason: '确认单 id 由引擎签发、绑定任务 / 执行点 / 错过次数 / 恢复版本',
      );
      expect(h.gateway.showAttempts, 0, reason: '确认补跑之前不发');

      final task = await h.taskOf('st1n0');
      expect(task.status, scheduledTaskStatusActive, reason: '恢复立即生效');
      expect(task.missedCount, 2);
      expect(task.lastRunAt, isNull);
      expect(task.updatedAt, _kNextDayScanMs, reason: '恢复时刻 = 新 revision');
      expect(task.consumedThrough, _kNextDayScanMs, reason: '水位抬到恢复时刻');

      // 「询问一次」：已经生效中 → 不再重复问（也不签发第二张确认单）。
      final again = await h.engine.resumeTask(taskId: 'st1n0');
      expect(again.state, scheduledTaskChangeAlreadyActive);
      expect(again.confirmationId, isNull);
      expect(h.gateway.showAttempts, 0);
    });

    test('S5 确认补跑：按原动作执行恰一次并正常记执行结果；重复确认不重投', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks();
      final resumed = await h.engine.resumeTask(taskId: 'st1n0');

      final done = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: resumed.confirmationId!,
      );

      expect(done.state, scheduledTaskChangeCatchUpDone);
      expect(done.isCatchUpExecuted, isTrue);
      expect(done.catchUpPointMs, _kNextDayPointMs);
      expect(h.gateway.showAttempts, 1);
      final payload = h.gateway.shown.single;
      expect(payload.title, '交物业费');
      expect(payload.body, '今天是最后一天');

      final task = await h.taskOf('st1n0');
      expect(task.lastRunAt, _kNextDayPointMs);
      expect(task.lastResult, scheduledTaskResultSuccess);
      expect(task.lastError, isNull);
      expect(task.missedCount, 2, reason: '补跑不抹掉「暂停期间错过几次」的计数');

      // 同一张确认单重放 → 该执行点已认领，不重投。
      final replay = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: resumed.confirmationId!,
      );
      expect(replay.state, scheduledTaskChangeCatchUpAlreadyDone);
      expect(h.gateway.showAttempts, 1);
    });

    test('S6 不确认：不补发、只保留计数；恢复后从下一周期继续（不自动补跑）', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks();
      final resumed = await h.engine.resumeTask(taskId: 'st1n0');
      expect(resumed.state, scheduledTaskChangeCatchUpPending);

      // 恢复后的下一次扫描（同一 now）→ 不把 12-15 09:00 自动补跑。
      final sameNow = await h.engine.runDueTasks();
      expect(sameNow.runs.single.verdict, scheduledTaskRunSkipped);
      expect(sameNow.runs.single.reason, scheduledTaskSkipNotDue);
      expect(h.gateway.showAttempts, 0);

      // 读侧投影：恢复后下次时间 = 下一周期 12-16 09:00（跳过暂停区间）。
      final task = await h.taskOf('st1n0');
      final next = nextScheduledRun(
        trigger: task.trigger,
        nowMs: task.updatedAt,
        zone: const ReminderZoneTaskZone(_kZone),
      );
      expect(next.nextRunAt, _kDayAfterNextPointMs);

      // 下一周期到点 → 正常执行的是 12-16 09:00，不是错过的 12-15 09:00。
      h.nowMs = _kDayAfterNextScanMs;
      final report = await h.engine.runDueTasks();
      expect(report.runs.single.verdict, scheduledTaskRunExecuted);
      expect(report.runs.single.executionPointMs, _kDayAfterNextPointMs);
      expect(h.gateway.showAttempts, 1);
      expect((await h.taskOf('st1n0')).missedCount, 2);
    });

    test('S7 中心页载体：catchUp=false 只恢复不补跑；catchUp=true 恢复并补跑一次', () async {
      // 不补跑：恢复后计数保留、下一次扫描不补发。
      final quiet = _Harness();
      await quiet.seed(<ScheduledTaskRecord>[_pausedTask()]);
      quiet.nowMs = _kNextDayScanMs;
      await quiet.engine.runDueTasks();
      final declined = await quiet.engine.resumeTask(
        taskId: 'st1n0',
        catchUp: false,
      );
      expect(declined.state, scheduledTaskChangeResumed);
      expect(declined.confirmationId, isNull, reason: '界面弹窗路径不签发确认单');
      expect(declined.missedCount, 2);
      expect(quiet.gateway.showAttempts, 0);
      expect((await quiet.taskOf('st1n0')).status, scheduledTaskStatusActive);
      final scan = await quiet.engine.runDueTasks();
      expect(scan.runs.single.reason, scheduledTaskSkipNotDue);
      expect(quiet.gateway.showAttempts, 0);

      // 补跑：恢复后立即按原动作执行一次。
      final loud = _Harness();
      await loud.seed(<ScheduledTaskRecord>[_pausedTask()]);
      loud.nowMs = _kNextDayScanMs;
      await loud.engine.runDueTasks();
      final accepted = await loud.engine.resumeTask(
        taskId: 'st1n0',
        catchUp: true,
      );
      expect(accepted.state, scheduledTaskChangeCatchUpDone);
      expect(accepted.catchUpPointMs, _kNextDayPointMs);
      expect(loud.gateway.showAttempts, 1);
      final task = await loud.taskOf('st1n0');
      expect(task.lastRunAt, _kNextDayPointMs);
      expect(task.lastResult, scheduledTaskResultSuccess);
    });

    test('S8 一次性任务暂停期间跨过那一个执行点：计数 1、补跑点 = 创建日 09:00', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[
        _pausedTask(
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatNone,
            time: '09:00',
          ),
        ),
      ]);
      h.nowMs = _kDayAfterNextScanMs; // 12-16 10:00（跨了两天）

      final report = await h.engine.runDueTasks();
      expect(report.runs.single.missedCount, 1, reason: '一次性任务只有一个执行点');
      expect((await h.taskOf('st1n0')).lastResult, scheduledTaskResultMissed);

      final resumed = await h.engine.resumeTask(taskId: 'st1n0');
      expect(resumed.state, scheduledTaskChangeCatchUpPending);
      expect(resumed.catchUpPointMs, _kPointMs, reason: '12-14 09:00（创建那天）');

      final done = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: resumed.confirmationId!,
      );
      expect(done.state, scheduledTaskChangeCatchUpDone);
      expect(h.gateway.showAttempts, 1);
      expect((await h.taskOf('st1n0')).lastRunAt, _kPointMs);
    });

    test('S9 补跑凭证校验：伪造 / 串任务 / 计数过期 / 非执行点一律拒绝且不执行', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks();
      final resumed = await h.engine.resumeTask(taskId: 'st1n0');

      // ① 格式不对。
      var result = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: 'st1n0-resume-please',
      );
      expect(result.state, scheduledTaskChangeCredentialRejected);
      expect(result.reason, scheduledTaskReasonCredentialInvalid);

      // ② 串到别的任务。
      result = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: scheduledTaskResumeConfirmationId(
          taskId: 'st9n9',
          catchUpPointMs: _kNextDayPointMs,
          missedCount: 2,
          resumeRevisionMs: _kNextDayScanMs,
        ),
      );
      expect(result.state, scheduledTaskChangeCredentialRejected);
      expect(result.reason, scheduledTaskReasonCredentialInvalid);

      // ③ 错过次数对不上（过期卡）。
      result = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: scheduledTaskResumeConfirmationId(
          taskId: 'st1n0',
          catchUpPointMs: _kNextDayPointMs,
          missedCount: 99,
          resumeRevisionMs: _kNextDayScanMs,
        ),
      );
      expect(result.state, scheduledTaskChangeCredentialRejected);
      expect(result.reason, scheduledTaskReasonCredentialStale);

      // ③b 恢复版本对不上（另一轮恢复签发的旧卡）。
      result = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: scheduledTaskResumeConfirmationId(
          taskId: 'st1n0',
          catchUpPointMs: _kNextDayPointMs,
          missedCount: 2,
          resumeRevisionMs: _kScanMs,
        ),
      );
      expect(result.state, scheduledTaskChangeCredentialRejected);
      expect(result.reason, scheduledTaskReasonCredentialStale);

      // ④ 票面执行点不是这条规则产生的（12-15 08:30 不是 09:00 的执行点）。
      result = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: scheduledTaskResumeConfirmationId(
          taskId: 'st1n0',
          catchUpPointMs: _kNextDayScanMs - 5400000,
          missedCount: 2,
          resumeRevisionMs: _kNextDayScanMs,
        ),
      );
      expect(result.state, scheduledTaskChangeCredentialRejected);
      expect(result.reason, scheduledTaskReasonCredentialStale);

      // 全程没有执行、没有发布、没有伪造执行结果。
      expect(h.gateway.showAttempts, 0);
      expect((await h.taskOf('st1n0')).lastRunAt, isNull);

      // 正牌确认单仍然可用（拒绝不消耗凭证）。
      final done = await h.engine.confirmResumeCatchUp(
        taskId: 'st1n0',
        confirmationId: resumed.confirmationId!,
      );
      expect(done.state, scheduledTaskChangeCatchUpDone);
      expect(h.gateway.showAttempts, 1);
    });

    test('S10 暂停期间的错过不进未送达中心（有对照组：未送达中心本身能读到待办的错过）', () async {
      final h = _Harness();
      // 对照组（评审 T6：待办表为空时「未送达为空」恒真）：先放一条**真错过了**
      // 提醒的待办，证明未送达中心在这套夹具里读得到东西；再看定时任务的错过。
      h.raw.seed(StorageKeys.todo, <String, dynamic>{
        ...TodoStore.emptyEnvelope(),
        'tasks': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'td-control',
            'title': '对照组：真有一条错过的待办提醒',
            'done': false,
            'dueTime': '09:00', // 与账上的 _kPointMs 一致。
            'reminder': <String, dynamic>{
              'mode': 'atDeadline',
              'sound': 'silent',
            },
            'ledger': <String, dynamic>{
              'state': 'skipped',
              'generation': 3,
              'plannedAtEpoch': _kPointMs,
              'plannedAtZone': 'Asia/Shanghai',
            },
            'dueISO': _kScanDate,
            'deadlineRevision': 1,
          },
        ],
      });
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;

      await h.engine.runDueTasks();

      final task = await h.taskOf('st1n0');
      expect(task.missedCount, 2);
      expect(task.lastResult, scheduledTaskResultMissed);
      expect(h.gateway.shown, isEmpty, reason: '错过不发布 → 不可能进未送达中心');
      final todoTasks = (await h.service.todoStore.loadState()).tasks;
      expect(todoTasks, hasLength(1), reason: '定时任务的错过不往待办表里写');
      final missed = missedTodoReminders(todoTasks, _kNextDayScanMs);
      // 对照组成立：未送达中心读得到那条真错过的待办提醒。
      expect(missed, hasLength(1), reason: '对照组：未送达中心不为空，断言不是恒真');
      expect(missed.single.todoId, 'td-control');
      expect(missed.single.reason, MissedReason.outOfWindow);
      // 定时任务自己的那一个点（st1n0 / 12-14 09:00）没有被报成未送达。
      expect(missed.where((MissedReminder m) => m.todoId == 'st1n0'), isEmpty);
    });

    test('S11 暂停写入：status=paused、水位不动、暂停前未处理的到期点当场记成错过；'
        '再暂停计数归零；重复暂停不重置', () async {
      final h = _Harness(); // 12-14 10:00（当天 09:00 已到点、还没被扫描处理）
      await h.seed(<ScheduledTaskRecord>[_remindTask()]);

      final paused = await h.engine.pauseTask(taskId: 'st1n0');

      expect(paused.state, scheduledTaskChangePaused);
      expect(paused.missedCount, 1, reason: '评审 C4：暂停前到点却没执行的那一次不无痕消失');
      var task = await h.taskOf('st1n0');
      expect(task.status, scheduledTaskStatusPaused);
      expect(task.missedCount, 1);
      expect(task.lastResult, scheduledTaskResultMissed);
      expect(task.lastRunAt, isNull, reason: '记成错过，不伪装成执行过');
      expect(task.updatedAt, _kScanMs, reason: '暂停时刻只是 revision');
      expect(task.consumedThrough, _kCreatedMs, reason: '水位不动（区间起点仍是创建时刻）');

      // 12-15 10:00 扫描 → 12-14 09:00（暂停前未处理）+ 12-15 09:00（暂停期间）= 2。
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks();
      task = await h.taskOf('st1n0');
      expect(task.missedCount, 2);

      final again = await h.engine.pauseTask(taskId: 'st1n0');
      expect(again.state, scheduledTaskChangeAlreadyPaused);
      expect(again.missedCount, 2, reason: '重复暂停不重置计数');

      // 恢复（不补跑；水位 = 恢复时刻）后 12-15 11:00 再暂停：新的暂停窗口里
      // 没有执行点 → 计数按这一次窗口记（归零），不跨窗口累加。
      h.nowMs = _kNextDayScanMs + 3600000;
      final resumed = await h.engine.resumeTask(
        taskId: 'st1n0',
        catchUp: false,
      );
      expect(resumed.state, scheduledTaskChangeResumed);
      final second = await h.engine.pauseTask(taskId: 'st1n0');
      expect(second.state, scheduledTaskChangePaused);
      expect(second.missedCount, 0);
      task = await h.taskOf('st1n0');
      expect(task.missedCount, 0, reason: '计数按这一次暂停窗口记，不跨窗口累加');
      expect(
        task.consumedThrough,
        _kNextDayScanMs + 3600000,
        reason: '水位 = 恢复时刻',
      );
    });

    test('S12 回算写盘失败：不谎报（missedCountSaved=false、盘上仍是旧值）', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      h.raw.failWriteKeys.add(StorageKeys.scheduledTasks);

      final report = await h.engine.runDueTasks();

      expect(report.runs.single.reason, scheduledTaskSkipPaused);
      expect(report.runs.single.missedCount, 0);
      expect(report.runs.single.missedCountSaved, isFalse);
      expect((await h.taskOf('st1n0')).missedCount, 0);
      expect(h.gateway.showAttempts, 0);
    });

    test('S13 恢复写盘失败：状态不变、不签发补跑确认单', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      await h.engine.runDueTasks();
      h.raw.failWriteKeys.add(StorageKeys.scheduledTasks);

      final result = await h.engine.resumeTask(taskId: 'st1n0');

      expect(result.state, scheduledTaskChangeSaveFailed);
      expect(result.confirmationId, isNull);
      expect(h.gateway.showAttempts, 0);
      final task = await h.taskOf('st1n0');
      expect(task.status, scheduledTaskStatusPaused, reason: '没写进去就不谎称恢复');
      expect(task.missedCount, 2);
    });

    test('S14 没有错过点时恢复不询问：直接 resumed', () async {
      final h = _Harness();
      // 12-14 10:00 暂停；12-14 11:00 恢复 → 区间内没有执行点。
      await h.seed(<ScheduledTaskRecord>[_pausedTask(pausedAt: _kScanMs)]);
      h.nowMs = _kSameDayLateMs;

      final resumed = await h.engine.resumeTask(taskId: 'st1n0');

      expect(resumed.state, scheduledTaskChangeResumed);
      expect(resumed.missedCount, 0);
      expect(resumed.confirmationId, isNull);
      expect(resumed.catchUpPointMs, isNull);
      expect((await h.taskOf('st1n0')).status, scheduledTaskStatusActive);
    });

    test('S15 后台扫描段（runScheduledTaskDueSegment）同样回算错过次数', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;

      ScheduledTaskDueReport? captured;
      await runScheduledTaskDueSegment(
        session: h.session,
        gateway: h.gateway,
        zone: _kZone,
        nowMs: () => h.nowMs,
        run: (ScheduledTaskEngine engine) async {
          captured = await engine.runDueTasks();
        },
      );

      expect(captured, isNotNull);
      expect(captured!.runs.single.missedCount, 2);
      expect((await h.taskOf('st1n0')).missedCount, 2);
      expect(h.gateway.showAttempts, 0);
    });

    test('S16 恢复前只读预览：不写盘，给出错过次数与补跑点（中心页弹窗用）', () async {
      final h = _Harness();
      await h.seed(<ScheduledTaskRecord>[_pausedTask()]);
      h.nowMs = _kNextDayScanMs;
      h.raw.writeLog.clear(); // 夹具写盘不算「预览写了盘」

      final preview = await h.engine.previewResume(taskId: 'st1n0');

      expect(preview.canResume, isTrue);
      expect(preview.missedCount, 2);
      expect(preview.asksCatchUp, isTrue);
      expect(preview.catchUpPointMs, _kNextDayPointMs);
      expect(h.raw.writeLog, isEmpty, reason: '预览只读');
      expect(h.gateway.showAttempts, 0);

      // 没有错过点的暂停任务 → 不问补跑。
      final quiet = _Harness();
      await quiet.seed(<ScheduledTaskRecord>[_pausedTask(pausedAt: _kScanMs)]);
      quiet.nowMs = _kSameDayLateMs;
      final noAsk = await quiet.engine.previewResume(taskId: 'st1n0');
      expect(noAsk.canResume, isTrue);
      expect(noAsk.missedCount, 0);
      expect(noAsk.asksCatchUp, isFalse);
      expect(noAsk.catchUpPointMs, isNull);

      // 已生效中 → 不可恢复、不问。
      final active = await h.engine.resumeTask(taskId: 'st1n0', catchUp: false);
      expect(active.state, scheduledTaskChangeResumed);
      final after = await h.engine.previewResume(taskId: 'st1n0');
      expect(after.canResume, isFalse);
      expect(after.asksCatchUp, isFalse);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PA-2B 评审修订（C3 / C4 / C6 / C8 / C5 / T4）
  // ══════════════════════════════════════════════════════════════════════════

  group('R 评审修订（PA-2B）', () {
    /// 这套夹具上的命令层（编辑 / 手动执行走它，不绕过校验与写路径）。
    ScheduledTaskCommands commandsOf(_Harness h) => ScheduledTaskCommands(
      h.service.scheduledTaskStore,
      engine: h.engine,
      zone: const ReminderZoneTaskZone(_kZone),
      nowMs: () => h.nowMs,
    );

    test('R1 C4：到点还没扫描 → 编辑标题 → 下一次扫描照常执行那一次', () async {
      final h = _Harness(); // 12-14 10:00（09:00 已到点、还没扫描）
      await h.seed(<ScheduledTaskRecord>[_remindTask()]);

      final edited = await commandsOf(h).update('st1n0', title: '提醒我交物业费（改）');

      expect(edited.ok, isTrue, reason: '只改标题应当通过');
      final afterEdit = await h.taskOf('st1n0');
      expect(afterEdit.title, '提醒我交物业费（改）');
      expect(afterEdit.updatedAt, _kScanMs, reason: '编辑时刻只是 revision');
      expect(afterEdit.consumedThrough, _kCreatedMs, reason: '编辑标题不抬水位');
      expect(h.gateway.showAttempts, 0);

      final report = await h.engine.runDueTasks();

      expect(report.runs.single.verdict, scheduledTaskRunExecuted);
      expect(
        report.runs.single.executionPointMs,
        _kPointMs,
        reason: '编辑前到点的那一次没有因为编辑而消失',
      );
      expect(h.gateway.showAttempts, 1);
      final task = await h.taskOf('st1n0');
      expect(task.lastRunAt, _kPointMs);
      expect(task.lastResult, scheduledTaskResultSuccess);
      expect(task.title, '提醒我交物业费（改）', reason: '引擎按读后复核保留编辑后的标题');
      expect(task.consumedThrough, _kPointMs, reason: '认领把水位抬到执行点');
    });

    test('R1b C4：改触发规则（生效中）才把水位抬到编辑时刻；暂停中改规则不动水位', () async {
      // ① 生效中：12-14 10:00 把每日 09:00 改成每日 23:00 → 旧规则的 09:00 不回头执行。
      final live = _Harness(); // 12-14 10:00
      await live.seed(<ScheduledTaskRecord>[_remindTask()]);
      final edited = await commandsOf(live).update(
        'st1n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '23:00',
        ),
      );
      expect(edited.ok, isTrue);
      final liveTask = await live.taskOf('st1n0');
      expect(liveTask.trigger.time, '23:00');
      expect(liveTask.consumedThrough, _kScanMs, reason: '改规则 = 新规则从改动时刻起算');

      // ② 暂停中：只换规则，水位（错过回算的区间起点）不动。
      final paused = _Harness()..nowMs = _kNextDayScanMs;
      await paused.seed(<ScheduledTaskRecord>[_pausedTask()]); // 12-14 00:00 暂停
      final pausedEdit = await commandsOf(paused).update(
        'st1n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '10:00',
        ),
      );
      expect(pausedEdit.ok, isTrue);
      final pausedTask = await paused.taskOf('st1n0');
      expect(pausedTask.status, scheduledTaskStatusPaused);
      expect(pausedTask.consumedThrough, _kCreatedMs, reason: '暂停中编辑不动水位');
      expect(pausedTask.updatedAt, _kCreatedMs, reason: '暂停中编辑不改 revision');
    });

    test('R2 C3：手动执行按执行点算——到点前手动过照常到点；到点后未扫描时手动 = 那一次已消费', () async {
      // ① 循环任务：08:30 手动执行一次（09:00 还没到）→ 10:00 扫描仍执行 09:00 那一次。
      final early = _Harness()..nowMs = _kBeforeMs;
      await early.seed(<ScheduledTaskRecord>[_remindTask()]);
      final manualEarly = await early.engine.runTaskNow(taskId: 'st1n0');
      expect(manualEarly.verdict, scheduledTaskRunExecuted);
      expect(early.gateway.showAttempts, 1);
      var earlyTask = await early.taskOf('st1n0');
      expect(earlyTask.lastRunAt, _kBeforeMs, reason: '手动执行写的是执行时刻');
      expect(
        earlyTask.consumedThrough,
        _kBeforeMs,
        reason: '水位抬到「现在」，仍早于 09:00 的执行点',
      );

      early.nowMs = _kScanMs;
      final scanEarly = await early.engine.runDueTasks();
      expect(
        scanEarly.runs.single.verdict,
        scheduledTaskRunExecuted,
        reason: '到点那一次没有被到点前的手动执行吃掉',
      );
      expect(scanEarly.runs.single.executionPointMs, _kPointMs);
      expect(early.gateway.showAttempts, 2);
      earlyTask = await early.taskOf('st1n0');
      expect(earlyTask.lastRunAt, _kPointMs);

      // ② 一次性任务：到点前手动执行过 → 到点那一次照常；之后再扫不再执行。
      final once = _Harness()..nowMs = _kBeforeMs;
      await once.seed(<ScheduledTaskRecord>[
        _remindTask(
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatNone,
            time: '09:00',
          ),
        ),
      ]);
      final onceManual = await once.engine.runTaskNow(taskId: 'st1n0');
      expect(onceManual.verdict, scheduledTaskRunExecuted);
      once.nowMs = _kScanMs;
      final onceScan = await once.engine.runDueTasks();
      expect(onceScan.runs.single.verdict, scheduledTaskRunExecuted);
      expect(once.gateway.showAttempts, 2);
      final onceAgain = await once.engine.runDueTasks();
      expect(onceAgain.runs.single.reason, scheduledTaskSkipAlreadyRun);
      expect(once.gateway.showAttempts, 2);

      // ③ 循环任务：09:00 已到点但没扫描，10:00 手动执行 → 那一次算这次做过、不补发。
      final late = _Harness(); // 12-14 10:00
      await late.seed(<ScheduledTaskRecord>[_remindTask()]);
      final manualLate = await late.engine.runTaskNow(taskId: 'st1n0');
      expect(manualLate.verdict, scheduledTaskRunExecuted);
      final lateScan = await late.engine.runDueTasks();
      expect(lateScan.runs.single.verdict, scheduledTaskRunSkipped);
      expect(
        lateScan.runs.single.reason,
        scheduledTaskSkipNotDue,
        reason: '09:00 那一次已被这次手动执行消费',
      );
      expect(late.gateway.showAttempts, 1);
      final lateTask = await late.taskOf('st1n0');
      expect(lateTask.consumedThrough, _kScanMs);
      // 次日 09:00 的那一次不受影响。
      late.nowMs = _kNextDayScanMs;
      final nextDay = await late.engine.runDueTasks();
      expect(nextDay.runs.single.verdict, scheduledTaskRunExecuted);
      expect(nextDay.runs.single.executionPointMs, _kNextDayPointMs);
    });

    test('R3 C6：超窗留痕只留一次；留痕写失败 → traceSaved=false、盘上没改、下一次扫描补留', () async {
      ScheduledTaskRecord weekly() => _remindTask(
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatWeekly,
          time: '09:00',
          weekday: 1,
        ),
      );

      // ① 只留一次：水位已抬到该执行点 → 同一个 now 再扫不再判到它、不写盘。
      final once = _Harness()..nowMs = _kThursdayMs;
      await once.seed(<ScheduledTaskRecord>[weekly()]);
      final first = await once.engine.runDueTasks();
      expect(first.runs.single.reason, scheduledTaskSkipCatchUpExpired);
      expect(first.runs.single.traceSaved, isTrue);
      once.raw.writeLog.clear();
      final second = await once.engine.runDueTasks();
      expect(second.runs.single.reason, scheduledTaskSkipNotDue);
      expect(
        once.raw.writeLog.where(
          (String key) => key == StorageKeys.scheduledTasks,
        ),
        isEmpty,
        reason: '第二次扫描不重复留痕、不写盘',
      );
      expect(once.gateway.showAttempts, 0);

      // ② 留痕写失败：如实报 traceSaved=false，盘上水位不动（下一次扫描还会判到）。
      final fail = _Harness()..nowMs = _kThursdayMs;
      await fail.seed(<ScheduledTaskRecord>[weekly()]);
      fail.raw.failWriteKeys.add(StorageKeys.scheduledTasks);
      final failed = await fail.engine.runDueTasks();
      expect(failed.runs.single.reason, scheduledTaskSkipCatchUpExpired);
      expect(failed.runs.single.traceSaved, isFalse);
      var task = await fail.taskOf('st1n0');
      expect(task.lastRunAt, isNull);
      expect(task.lastResult, isNull, reason: '留痕没写进去就不假装留了');
      expect(task.consumedThrough, _kCreatedMs);
      expect(fail.gateway.showAttempts, 0);

      // 写恢复后下一次扫描补留（那一次不丢）。
      fail.raw.failWriteKeys.remove(StorageKeys.scheduledTasks);
      final retried = await fail.engine.runDueTasks();
      expect(retried.runs.single.reason, scheduledTaskSkipCatchUpExpired);
      expect(retried.runs.single.traceSaved, isTrue);
      task = await fail.taskOf('st1n0');
      expect(task.lastResult, scheduledTaskResultFailed);
      expect(task.consumedThrough, _kPointMs);
    });

    test('R4 C8：action.dueInDays 每次按执行当天解析；绝对 dueDate 原样用', () async {
      // ① 相对天数：每天到点建「明天到期」的待办 → 到期日跟着执行日走。
      final rel = _Harness();
      await rel.seed(<ScheduledTaskRecord>[
        _remindTask(
          actionKind: scheduledTaskActionCreateTodo,
          action: const <String, dynamic>{'title': '写周报', 'dueInDays': 1},
        ),
      ]);
      await rel.engine.runDueTasks(); // 12-14
      var todos = (await rel.service.todoStore.loadState()).tasks;
      expect(todos.single['dueISO'], '2026-12-15');

      rel.nowMs = _kNextDayScanMs; // 12-15
      await rel.engine.runDueTasks();
      todos = (await rel.service.todoStore.loadState()).tasks;
      expect(todos, hasLength(2));
      expect(
        todos.last['dueISO'],
        '2026-12-16',
        reason: '第二次按执行当天（12-15）解析，不是创建时定格的日期',
      );
      expect(rel.gateway.shown.last.body, contains('2026-12-16'));

      // ② 绝对日期：原样用（不按执行日平移）。
      final absolute = _Harness();
      await absolute.seed(<ScheduledTaskRecord>[
        _remindTask(
          actionKind: scheduledTaskActionCreateTodo,
          action: const <String, dynamic>{
            'title': '体检',
            'dueDate': '2026-12-20',
          },
        ),
      ]);
      await absolute.engine.runDueTasks();
      final absoluteTodos =
          (await absolute.service.todoStore.loadState()).tasks;
      expect(absoluteTodos.single['dueISO'], '2026-12-20');
    });

    test('R5 C5：准点文案里的数字与后台扫描的调度常量对应（改调度不改文案 → 红）', () {
      final daily =
          '${kDailyScanHour.toString().padLeft(2, '0')}:'
          '${kDailyScanMinute.toString().padLeft(2, '0')}';
      expect(kScheduledTaskTimingNote, contains('每天 $daily 一次'));
      expect(kScheduledTaskTimingNote, contains('约每 $kFallbackScanHours 小时一次'));
      expect(
        kScheduledTaskTimingNote,
        contains('只在 $kScheduledTaskCatchUpDays 天内补发'),
      );
      expect(kScheduledTaskTimingNote, contains('不保证准点'));
      expect(kScheduledTaskTimingShort, contains('不保证准点'));
      expect(kScheduledTaskBoundaryNote, contains('关机 / 强停后到点不执行'));
      // 与事实相反的那句不再出现在任何一句披露里（后台扫描仍会执行）。
      expect(kScheduledTaskTimingNote, isNot(contains('应用没运行')));
      expect(kScheduledTaskTimingShort, isNot(contains('应用没运行')));
      expect(kScheduledTaskBoundaryNote, isNot(contains('应用没运行')));
    });

    test('R6 T4：runHeadlessScan 里定时任务到期段排在 todo 对账段之后', () {
      final source = _codeOf('notify/background_scan.dart');
      final headAt = source.indexOf('Future<void> runHeadlessScan() async {');
      expect(headAt, greaterThan(0), reason: '找到后台 headless 扫描入口');
      final headEnd = source.indexOf(
        'Future<void> runTodoReconcileSegment({',
        headAt,
      );
      expect(headEnd, greaterThan(headAt));
      final body = source.substring(headAt, headEnd);
      final todoAt = body.indexOf('await runTodoReconcileSegment(');
      final taskAt = body.indexOf('await runScheduledTaskDueSegment(');
      expect(todoAt, greaterThan(0), reason: 'headless 扫描里有 todo 对账段');
      expect(taskAt, greaterThan(0), reason: 'headless 扫描里有定时任务到期段');
      expect(
        taskAt,
        greaterThan(todoAt),
        reason:
            '定时任务段在 todo 对账段之后（与前台 onAppResumed 先提醒扫描、'
            '再定时任务的顺序一致）',
      );
    });
  });
}
