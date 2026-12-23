// ============================================================================
// test/agent/scheduled_task_tools_test.dart —— P1-C · PA-2B 步骤 7
// 定时任务 5 个 agent 工具（add / query / pause / resume / run）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//       §3 步骤 7（:109）、§4 测试行 1（:126）与测试行 7（:133-134）、
//       §5 行为纪律 #1 / #2 / #3（:151-153）、§7 验收 1 / 3 / 4（:193/:195/:196）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §3.1 :551-564、§3.2 :566-575、§3.3 :578-586、§3.4 :590-595、
//       §3.5 :598-604、§8 :656-664。
//
// 【覆盖（每条都落到具体 expect）】
//   T1  5 个 id 在册 + description / jsonSchema 可用（module = schedule）；
//       **没有** `scheduled_task.delete`（删除只在界面走确认门）。
//   T2  `add` 缺 `time` → 追问恰一次、不猜、不落库、不发提醒。
//   T3  `add`（weekly）缺 `weekday` → 追问 `weekday`、不落库（本用例先追问，
//       **看不到**时刻归一的结果）；`time` 数字形 `9:00` 归一（宽容形）由 T3b
//       完整建一条来验（PA-2B 评审 T7：原标题说了归一却没断言）。
//   T4  `add` 完整 → **确认卡**；确认前任务表为空、无提醒；确认后恰建一条，
//       中文时刻「上午九点」→ 09:00、weekly / weekday=1 / remind 字段齐；
//       id 形如 `st<毫秒>n<序号>` 且与草稿 id 相同（创建后不变）；
//       下次执行 = 下周一 09:00（读侧投影）；确认卡 / 建成功卡带两句披露
//       （关机强停不执行 + 不保证准点，评审 C5）。
//   T5  `add` 标题超 50 码点：命令层 `validate` 拒（同因失败）；工具回失败卡。
//   T6  `add`（monthly）缺 `dayOfMonth` 追问；yearly 2 月 30 日 → 拒。
//   T7  `add` 一次性任务（none）今天的时刻已过 → 拒（不挪明天、不降级每天）；
//       时刻 "25:00" → 拒（非法值被拒，不走追问）；说了别的日期
//       （`onceDate` = 明天 / 认不出）→ 如实拒绝；确认卡写明只执行一次
//       （评审 C1）。
//   T8  `query` **活读**：同消息同参数先查一条、库里再写一条、再查 → 看到新值
//       （`scheduled_task.query` 已排除幂等重放）。
//   T9  `query.dryRun`：只算下次时间 + 预览内容；`lastRunAt` / `lastResult`
//       不变、无提醒发出。
//   T10 `pause` 后 `run` 拒绝（本步选定行为：暂停任务不手动执行）；
//       `run` 在生效任务上真发一条提醒 + 写 `lastRunAt` / `success`、
//       **`nextRunAt` 不变**；卡片说明「到点前手动不影响、已过点未执行算这次
//       做过」+ 两句披露（评审 C3 / C5）；集外动作类型拒绝。
//   T11 `resume` 没有错过 → 直接恢复、不询问；有错过 → 先恢复并出**确认卡**
//       （任务已恢复、计数保留、未发提醒），确认后补跑恰一次、重复确认不重投。
//   T12 读失败（损坏档）→ 如实失败（不伪装「没有任务」）。
//   T13 命令层删除（界面确认门在上层）：删掉目标、其余不受影响。
//
// 【PA-2B 评审修订追加】
//   T14 确认门与草稿（评审 T7）：伪造 confirmationId 被执行器挡（确认已失效、
//       任务表仍为空）；绕过执行器直接打到工具的「凭证不是这张草稿卡」分支；
//       草稿被清掉后再确认 → 草稿已没了。
//   T15 到期相对词（评审 C8）：循环任务 + 「明天」落库相对天数 `dueInDays`
//       （由引擎按执行当天解析）；「昨天」拒；一次性任务 / 具体日期仍落绝对日期。
//   T16 一次性任务读侧终态（评审 C2）：已执行完 / 已过期未执行不再冒充
//       「生效中 + 下次执行」；默认列表不列、报「已结束 N 条」；
//       执行点已过但仍在补发窗口内 → 「等下一次打开应用或后台扫描时补发」
//       （评审 C9，不暴露内部原因码）；认领后失败 → 「已执行完（失败）/
//       执行失败，不会再执行」（评审 C11）；关键词检索跳过终态、计数按命中
//       范围算（评审 C10）。
//   T17 引擎工厂分支（评审 T8）：工具和中心页共用生产命令层，首次暂停时
//       构建并缓存引擎、状态落盘。无工厂或工厂抛错时返回引擎不可用，盘上不变。
//   T18 编辑拒绝（评审 C3）：循环任务不能改成一次性；已结束的一次性任务不能改
//       时刻；一次性任务的新时刻已过 → 拒。都不写盘。
//       （评审 C4「暂停前的到期点当场记成错过」并进 T10 第一条。）
//
// 【夹具】`FakeRawStore` + 真实 `StorageService`（定时任务独立键）+
//   `FakeNotifyGateway`（记录发过什么）+ 固定偏移时区（+08:00，与机器本地
//   时区无关）+ 受控时钟（注入 `nowMs`）。时间点与步骤 5 引擎测试同源：
//   2026-12-14 是周一。
// ============================================================================

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/scheduled_task_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart'
    show TodoCommands;
import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/scheduled_task_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show notifyGatewayProvider, storageSessionProvider, toolServicesProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart'
    show FixedOffsetZone, ReminderGlobalSettings, ReminderZone;
import 'package:cc_helper_app/notify/reminder_scheduler.dart' show AlertPayload;
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/settings/settings_store.dart'
    show MemorySettingsPrefs, settingsPrefsProvider;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/today/scheduled_task_center_page.dart'
    show scheduledTaskCommandsProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';

// ── 受控时间（东八区 2026-12-14 是周一）──────────────────────────────────
/// 任务创建时刻：2026-12-14 00:00 +08:00。
const int _kCreatedMs = 1797177600000;

/// 2026-12-14 09:00 +08:00（每日任务的当日执行点）。
const int _kPointMs = 1797210000000;

/// 「现在」：2026-12-14 10:00 +08:00（当日执行点已过）。
const int _kNowMs = 1797213600000;

/// 下周一（2026-12-21）09:00 +08:00。
const int _kNextMondayPointMs = 1797814800000;

/// 12-15 09:00 +08:00（每日任务的下一个执行点）。
const int _kNextDayPointMs = 1797296400000;

/// 引擎的时区（+08:00）。
const ReminderZone _kReminderZone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 命令层 / 读侧投影的时区（+08:00；与引擎同一偏移）。
const ScheduledTaskZone _kTaskZone = FixedOffsetTaskZone(offsetMinutes: 8 * 60);

/// 设备本地「今天」（`ToolContext.today`）。
const String _kToday = '2026-12-14';

/// 5 个工具 id（§8 :656-664）。
const List<String> _kToolIds = <String>[
  'scheduled_task.add',
  'scheduled_task.query',
  'scheduled_task.pause',
  'scheduled_task.resume',
  'scheduled_task.run',
];

/// 记录「尝试发了几次」的假网关（成功才进 `shown`，不够用）。
class _CountingGateway extends FakeNotifyGateway {
  /// 尝试发布的次数（成功 + 失败）。
  int showAttempts = 0;

  @override
  Future<bool> show(AlertPayload payload) async {
    showAttempts += 1;
    return super.show(payload);
  }
}

/// 测试台：一套会话 / 引擎 / 命令层 / 执行器 / 网关 / 可变时钟。
class _Rig {
  /// 构造装配。
  ///
  /// [engineFactory]：传了就用「延迟构建引擎」的命令层形态（生产装配同形），
  /// 不再直接挂本台的引擎——用来验「工厂拿不到引擎」的分支。
  _Rig({Map<String, Object>? initial, this.engineFactory}) {
    if (initial != null) raw = FakeRawStore(initial);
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
        settings: () => const ReminderGlobalSettings(dndEnabled: false),
        zone: _kReminderZone,
        nowMs: () => nowMs,
        todoCommands: todoCommands,
        scheduleCommands: ScheduleCommands(
          service.scheduleStore,
          todoCommands: todoCommands,
        ),
      ),
    );
    commands = ScheduledTaskCommands(
      service.scheduledTaskStore,
      engine: engineFactory == null ? engine : null,
      engineFactory: engineFactory,
      zone: _kTaskZone,
      nowMs: () => nowMs,
    );
    final defaults = buildDefaultToolServices();
    services = ToolServices(
      ledger: defaults.ledger,
      expiry: defaults.expiry,
      todo: defaults.todo,
      weight: defaults.weight,
      kit: defaults.kit,
      sleep: defaults.sleep,
      scheduleCommands: ScheduleCommands(service.scheduleStore),
      scheduledTaskCommands: commands,
    );
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
      confirmations: confirmations,
    );
  }

  /// 原始存储（可编排故障 / 看盘）。
  FakeRawStore raw = FakeRawStore();

  /// 存储编排层。
  late final StorageService service;

  /// 存储会话。
  late final StorageSession session;

  /// 假通知网关（记录发过什么 / 失败可编排）。
  late final _CountingGateway gateway;

  /// 执行引擎（暂停 / 恢复 / 补跑 / 手动执行的真实语义）。
  late final ScheduledTaskEngine engine;

  /// 定时任务命令层（工具层唯一写入口）。
  late final ScheduledTaskCommands commands;

  /// 工具层服务包（接上定时任务命令层）。
  late final ToolServices services;

  /// 待确认单登记（确认门）。
  final ConfirmationRegistry confirmations = ConfirmationRegistry();

  /// 延迟构建引擎的工厂（可空；传了命令层就不直接挂 [engine]）。
  final Future<ScheduledTaskEngine?> Function()? engineFactory;

  /// 工具执行引擎（唯一落库入口）。
  late final ToolExecutor executor;

  /// 当前时刻（可变：同一台机器里跨日）。
  int nowMs = _kNowMs;

  /// 执行一次工具。
  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
    String messageId = 'm1',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ToolContext(
        services: services,
        today: _kToday,
        now: DateTime.fromMillisecondsSinceEpoch(nowMs),
        messageId: messageId,
        confirmationId: confirmationId,
      ),
      scope: confirmationId == null
          ? ExecutionScope.message(messageId)
          : ExecutionScope.confirmation(confirmationId),
    ),
  );

  /// 读任务表。
  Future<List<ScheduledTaskRecord>> tasks() async =>
      (await service.scheduledTaskStore.loadState()).tasks;

  /// 直接写入任务表（前置状态）。
  Future<void> seed(List<ScheduledTaskRecord> list) async {
    final result = await service.scheduledTaskStore.mutate(
      (List<ScheduledTaskRecord> current) => list,
    );
    expect(result['ok'], isTrue, reason: '夹具写盘失败：${result['reason']}');
  }
}

/// 一条合法的任务（默认每日 09:00 提醒「交物业费」）。
///
/// [consumedThrough] = 已消费水位（评审 C4 之后与 `updatedAt` 是两个字段）。
/// 缺省 = `lastRunAt ?? createdAt`：引擎真跑出来的形状就是「最后执行到哪、
/// 水位就在哪」；显式传值可摆出「到点了还没执行」等前置状态。
ScheduledTaskRecord _task({
  String id = 'st100n0',
  String title = '提醒我交物业费',
  String repeat = scheduledTaskRepeatDaily,
  String time = '09:00',
  int? weekday,
  int? month,
  int? dayOfMonth,
  String actionKind = scheduledTaskActionRemind,
  Map<String, dynamic> action = const <String, dynamic>{
    'title': '交物业费',
    'body': '今天是最后一天',
  },
  String status = scheduledTaskStatusActive,
  int createdAt = _kCreatedMs,
  int? updatedAt,
  int missedCount = 0,
  int? lastRunAt,
  String? lastResult,
  String? lastError,
  int? consumedThrough,
}) {
  final base = ScheduledTaskRecord.newTask(
    id: id,
    title: title,
    trigger: ScheduledTaskTrigger(
      repeat: repeat,
      time: time,
      weekday: weekday,
      month: month,
      dayOfMonth: dayOfMonth,
    ),
    actionKind: actionKind,
    action: action,
    status: status,
    nowMs: createdAt,
  );
  return base.copyWith(
    updatedAt: updatedAt ?? createdAt,
    missedCount: missedCount,
    lastRunAt: lastRunAt,
    lastResult: lastResult,
    lastError: lastError,
    consumedThrough: consumedThrough ?? lastRunAt ?? createdAt,
  );
}

/// 取卡片某字段的值（不存在 → null）。
String? _fieldOf(ToolResult result, String label) {
  for (final item in result.card.fields) {
    if (item.label == label) return item.value;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setDB(null);
    coreNow = () => DateTime.fromMillisecondsSinceEpoch(_kNowMs);
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  group('T1 注册面', () {
    test('5 个 id 在册、description / jsonSchema 可用（module = schedule）；没有删除工具', () {
      final registry = buildDefaultToolRegistry();
      for (final id in _kToolIds) {
        final spec = registry.byId(id);
        expect(spec, isNotNull, reason: '$id 必须注册');
        expect(spec!.description.trim(), isNotEmpty, reason: '$id 缺说明');
        expect(
          spec.jsonSchema['type'],
          'object',
          reason: '$id schema 必须是 object',
        );
        expect(
          spec.jsonSchema['properties'],
          isA<Map<Object?, Object?>>(),
          reason: '$id 缺 properties',
        );
        // 卡片模块归属用既有闭集（不新增 CardModule 值）。
        expect(spec.module, CardModule.schedule, reason: '$id 的模块归属');
      }
      expect(
        registry.byId('scheduled_task.delete'),
        isNull,
        reason: '删除没有 agent 工具（§1 不做项 5 / §9-C6：只在界面走确认门）',
      );
      expect(
        const ScheduledTaskTools().specs().map((ToolSpec s) => s.id).toSet(),
        _kToolIds.toSet(),
        reason: '工具族恰好这 5 项（试运行并入 query.dryRun，不另设工具）',
      );
    });
  });

  group('T2 add 缺时刻', () {
    test('缺 time → 追问恰一次、不猜、不落库、不发提醒', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '提醒我交物业费',
        'repeat': 'daily',
      });
      expect(result.status, ToolStatus.needsInput);
      final followUp = result.followUp;
      expect(followUp, isA<MissingFieldFollowUp>());
      expect((followUp! as MissingFieldFollowUp).field, 'time');
      expect(await h.tasks(), isEmpty, reason: '追问未答不落库');
      expect(h.gateway.showAttempts, 0, reason: '不猜时刻、不发提醒');
      expect(h.confirmations.pending, isEmpty, reason: '缺字段不签确认单');
    });
  });

  group('T3 add（weekly）缺星期', () {
    test('缺 weekday → 追问 weekday、不落库（先追问，本用例看不到时刻归一结果）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '交物业费',
        'repeat': 'weekly',
        'time': '9:00',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((result.followUp! as MissingFieldFollowUp).field, 'weekday');
      expect(await h.tasks(), isEmpty);
    });

    test('T3b 宽容形 9:00 → 落库是 09:00（完整建一条 weekly）', () async {
      final h = _Rig();
      final first = await h.run('scheduled_task.add', <String, Object>{
        'title': '交物业费',
        'repeat': 'weekly',
        'weekday': 1,
        'time': '9:00',
      });
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final draftId = first.data!['id'] as String;
      final second = await h.run('scheduled_task.add', <String, Object>{
        'title': '交物业费',
        'repeat': 'weekly',
        'weekday': 1,
        'time': '9:00',
        'id': draftId,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);
      final task = (await h.tasks()).single;
      expect(task.trigger.time, '09:00', reason: '数字宽容形 9:00 归一成 09:00');
      expect(task.trigger.weekday, 1);
      expect(_fieldOf(second, '触发规则'), contains('09:00'));
    });
  });

  group('T4 add 草稿确认后生效', () {
    test('确认前任务表为空、无提醒；确认后恰建一条且字段与下次执行正确', () async {
      final h = _Rig();
      const args = <String, Object>{
        'title': '提醒我交物业费',
        'repeat': 'weekly',
        'weekday': 1,
        'time': '上午九点',
        'actionKind': 'remind',
        'actionTitle': '交物业费',
        'actionBody': '今天是最后一天',
      };

      // ① 未确认 → 确认卡（草稿只进进程内内存）。
      final first = await h.run('scheduled_task.add', args);
      expect(first.status, ToolStatus.confirmPending);
      expect(first.card.kind, CardKind.confirm);
      expect(first.followUp, isA<ConfirmFollowUp>());
      expect(await h.tasks(), isEmpty, reason: '确认前不写任务表');
      expect(h.gateway.showAttempts, 0, reason: '确认前不发提醒');
      final draftId = first.data!['id'] as String;
      expect(
        RegExp(r'^st\d+n\d+$').hasMatch(draftId),
        isTrue,
        reason: 'id 形如 st<毫秒>n<序号>：$draftId',
      );

      // ② 确认 → 生效（确认卡重放会带上 targetId = 草稿 id，与真实链路一致）。
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final second = await h.run('scheduled_task.add', <String, Object>{
        ...args,
        'id': draftId,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);
      final tasks = await h.tasks();
      expect(tasks, hasLength(1), reason: '确认后恰建一条');
      final task = tasks.single;
      expect(task.id, draftId, reason: 'id 创建后不变（草稿 id = 落库 id）');
      expect(task.title, '提醒我交物业费');
      expect(task.trigger.repeat, scheduledTaskRepeatWeekly);
      expect(task.trigger.weekday, 1);
      expect(task.trigger.time, '09:00', reason: '中文时刻「上午九点」→ 09:00');
      expect(task.actionKind, scheduledTaskActionRemind);
      expect(task.status, scheduledTaskStatusActive);
      expect(task.lastRunAt, isNull, reason: '从未执行不伪装 0');
      expect(task.lastResult, isNull);
      expect(h.gateway.showAttempts, 0, reason: '建任务不发提醒（到点才发）');
      // 下次执行 = 下周一 09:00（读侧投影现算）。
      expect(h.commands.nextRunOf(task).nextRunAt, _kNextMondayPointMs);
      expect(_fieldOf(second, '下次执行'), '2026-12-21 09:00');
      // 评审 C5：确认卡与建成功卡都带两句披露（系统边界 + 不保证准点），同一份原文。
      final confirmFollowUp = first.followUp! as ConfirmFollowUp;
      expect(confirmFollowUp.scope, contains(kScheduledTaskTimingNote));
      expect(
        confirmFollowUp.scope,
        isNot(contains('只执行一次')),
        reason: '循环任务不写「只执行一次」',
      );
      final addedNotes = second.card.disclosures
          .map((CardDisclosure d) => d.text)
          .toList();
      expect(
        addedNotes,
        containsAll(<String>[
          kScheduledTaskBoundaryNote,
          kScheduledTaskTimingNote,
        ]),
      );

      // ③ 同一确认单重复确认 → 复述结果，不产生第二条。
      final third = await h.run('scheduled_task.add', <String, Object>{
        ...args,
        'id': draftId,
      }, confirmationId: confirmationId);
      expect(third.status, ToolStatus.ok, reason: '同一确认单只执行一次（复述）');
      expect(await h.tasks(), hasLength(1));
    });
  });

  group('T5 标题长度在命令层被拒', () {
    test('超 50 码点：工具回失败卡；命令层 validate 同因失败', () async {
      final h = _Rig();
      final longTitle = List<String>.filled(51, '提').join();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': longTitle,
        'repeat': 'daily',
        'time': '09:00',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('50'));
      expect(await h.tasks(), isEmpty);

      // 命令层是校验的唯一一份（界面入口直接构记录也拦得住）。
      final record = ScheduledTaskRecord.newTask(
        id: 'stX',
        title: longTitle,
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '09:00',
        ),
        nowMs: _kNowMs,
      );
      expect(h.commands.validate(record), scheduledTaskErrorTitleTooLong);
    });

    test('50 码点恰好通过（边界不误拒）', () async {
      final h = _Rig();
      final okTitle = List<String>.filled(50, '提').join();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': okTitle,
        'repeat': 'daily',
        'time': '09:00',
      });
      expect(result.status, ToolStatus.confirmPending);
    });
  });

  group('T6 日号缺口与不真实日期', () {
    test('monthly 缺 dayOfMonth → 追问 dayOfMonth', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '交房租',
        'repeat': 'monthly',
        'time': '09:00',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((result.followUp! as MissingFieldFollowUp).field, 'dayOfMonth');
      expect(await h.tasks(), isEmpty);
    });

    test('yearly 2 月 30 日 → 拒（该月没有这一天，不猜、不挪月）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '纪念日',
        'repeat': 'yearly',
        'month': 2,
        'dayOfMonth': 30,
        'time': '09:00',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('2 月 30 日'));
      expect(await h.tasks(), isEmpty);
    });
  });

  group('T7 一次性任务与非法时刻', () {
    test('repeat = none 且今天的时刻已过 → 拒（不挪明天、不降级每天）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'none',
        'time': '09:00',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('一次性任务'));
      expect(await h.tasks(), isEmpty);
    });

    test('repeat = none 且时刻还没到 → 可以建（今天 11:00）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'none',
        'time': '11:00',
      });
      expect(result.status, ToolStatus.confirmPending);
    });

    test('未来的一次性任务确认卡包含明确日期', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'none',
        'onceDate': '2027-01-12',
        'time': '09:00',
      });
      expect(result.status, ToolStatus.confirmPending);
      expect(
        (result.followUp! as ConfirmFollowUp).scope,
        contains('2027-01-12 09:00'),
      );
      expect(await h.tasks(), isEmpty);
    });
    test('评审 C1：一次性任务的日期认不出 → 拒，请用户确认是不是今天', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'none',
        'onceDate': '某个日子',
        'time': '11:00',
      });
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskOnceDateUnknown),
      );
      expect(await h.tasks(), isEmpty);
    });

    test('评审 C1：一次性任务 + 今天 + 没到的时刻 → 确认卡写明「只执行一次」', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'none',
        'onceDate': '今天',
        'time': '11:00',
      });
      expect(result.status, ToolStatus.confirmPending);
      final followUp = result.followUp! as ConfirmFollowUp;
      expect(followUp.scope, contains('只执行一次'));
      expect(followUp.scope, contains(kScheduledTaskTimingNote));
    });

    test('时刻 "25:00" → 拒（有值非法就拒，不退回追问）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        'title': '关灯',
        'repeat': 'daily',
        'time': '25:00',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('HH:mm'));
      expect(await h.tasks(), isEmpty);
    });
  });

  group('T8 query 活读', () {
    test('同消息同参数：库里的新任务第二次查询就能看到（排除幂等重放）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[_task(id: 'st1n0')]);
      final first = await h.run('scheduled_task.query', <String, Object>{});
      expect(first.status, ToolStatus.ok);
      expect(first.data!['count'], 1);

      // 同一条消息里又写了一条（模拟「先写后查」）。
      await h.seed(<ScheduledTaskRecord>[
        _task(id: 'st1n0'),
        _task(id: 'st2n0', title: '提醒我交电费', time: '19:00'),
      ]);
      final second = await h.run('scheduled_task.query', <String, Object>{});
      expect(
        second.data!['count'],
        2,
        reason: 'scheduled_task.query 是活读：排除幂等重放（照 todo.query 先例）',
      );
      expect(second.card.summary, contains('2 条'));
      expect(second.card.rows, hasLength(2));
      expect(
        second.card.rows.map((CardRow row) => row.title).toList(),
        containsAll(<String>['提醒我交物业费', '提醒我交电费']),
      );
    });
  });

  group('T9 query.dryRun 试运行', () {
    test('只算下次时间 + 预览内容；lastRunAt / lastResult 不变、无提醒', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(lastRunAt: _kPointMs, lastResult: scheduledTaskResultSuccess),
      ]);

      final result = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st100n0',
        'dryRun': true,
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('试运行'));
      expect(result.data!['dryRun'], true);
      expect(_fieldOf(result, '下次执行'), '2026-12-15 09:00');
      expect(_fieldOf(result, '到点会做'), contains('交物业费'));
      expect(
        result.card.disclosures.map((CardDisclosure d) => d.text).join(),
        contains('只算不执行'),
      );

      // 只算不执行：盘上状态原样、没有任何提醒。
      final task = (await h.tasks()).single;
      expect(task.lastRunAt, _kPointMs);
      expect(task.lastResult, scheduledTaskResultSuccess);
      expect(h.gateway.showAttempts, 0, reason: '试运行不发提醒');
    });
  });

  group('T10 pause / run', () {
    test('pause 后到点不执行：run 拒绝、无提醒、状态不变', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[_task()]);

      final paused = await h.run('scheduled_task.pause', <String, Object>{
        'id': 'st100n0',
      });
      expect(paused.status, ToolStatus.ok);
      expect(paused.card.summary, contains('已暂停'));
      final afterPause = (await h.tasks()).single;
      expect(afterPause.status, scheduledTaskStatusPaused);
      // 评审 C4：任务 00:00 创建、09:00 到点时还没扫描就暂停 → 那一次当场记成
      // 错过（不无痕消失），暂停卡片如实带出来。
      expect(afterPause.missedCount, 1);
      expect(afterPause.lastResult, scheduledTaskResultMissed);
      expect(afterPause.lastRunAt, isNull);
      expect(_fieldOf(paused, '暂停期间错过'), '1 次');

      final run = await h.run('scheduled_task.run', <String, Object>{
        'id': 'st100n0',
      }, messageId: 'm2');
      expect(run.status, ToolStatus.failed, reason: '暂停任务不手动执行（本步选定行为）');
      expect(run.card.failureReason, contains('已暂停'));
      expect(h.gateway.showAttempts, 0, reason: '暂停 = 不执行、不发提醒');
      final afterRun = (await h.tasks()).single;
      expect(afterRun.lastRunAt, isNull, reason: '没执行就不写 lastRunAt');
      expect(afterRun.status, scheduledTaskStatusPaused);
    });

    test('run 真发一条提醒、写 lastRunAt / success，且 nextRunAt 不变', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[_task()]);
      final before = (await h.tasks()).single;
      final nextBefore = h.commands.nextRunOf(before).nextRunAt;
      expect(nextBefore, _kNextDayPointMs);

      final result = await h.run('scheduled_task.run', <String, Object>{
        'id': 'st100n0',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已执行一次'));
      expect(h.gateway.showAttempts, 1, reason: '手动执行真发一条提醒');
      expect(h.gateway.shown.single.title, '交物业费');
      expect(h.gateway.shown.single.body, '今天是最后一天');

      final after = (await h.tasks()).single;
      expect(after.lastRunAt, _kNowMs, reason: 'lastRunAt = 本次执行时刻');
      expect(after.lastResult, scheduledTaskResultSuccess);
      expect(after.lastError, isNull);
      expect(
        h.commands.nextRunOf(after).nextRunAt,
        nextBefore,
        reason: '手动执行不改变 nextRunAt（设计 §3.3 :584）',
      );
      expect(_fieldOf(result, '执行结果'), '上次执行成功');
      expect(_fieldOf(result, '下次执行'), '2026-12-15 09:00');
      // 评审 C3 / C5：手动执行卡说清「到点前手动不影响、已过点未执行算这次做过」
      // + 两句披露（系统边界 + 不保证准点）。
      final runNotes = result.card.disclosures
          .map((CardDisclosure d) => d.text)
          .join('\n');
      expect(runNotes, contains('还没到点的那一次（到点照常执行）'));
      expect(runNotes, contains('算这次手动执行做过、不再补发'));
      expect(runNotes, contains(kScheduledTaskBoundaryNote));
      expect(runNotes, contains('不保证准点'));
      expect(runNotes, isNot(contains('下次执行时间不变')));
    });

    test('集外动作类型 → run 拒绝、不执行、不发提醒', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[_task(actionKind: 'http_call')]);
      final result = await h.run('scheduled_task.run', <String, Object>{
        'id': 'st100n0',
      }, messageId: 'm2');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('动作类型不在支持范围'));
      expect(h.gateway.showAttempts, 0);
      final task = (await h.tasks()).single;
      expect(task.lastRunAt, isNull);
      expect(task.lastResult, isNull);
    });
  });

  group('T11 resume 与补跑询问', () {
    test('没有错过 → 直接恢复、不出确认卡', () async {
      final h = _Rig();
      // 09:00 那一次已执行、10:00 才暂停（水位 = 09:00 → 区间 (09:00, 10:00] 为空）。
      await h.seed(<ScheduledTaskRecord>[
        _task(
          status: scheduledTaskStatusPaused,
          updatedAt: _kNowMs,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);
      final result = await h.run('scheduled_task.resume', <String, Object>{
        'id': 'st100n0',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已恢复'));
      expect(result.followUp, isNull, reason: '没有错过就不询问补跑');
      final task = (await h.tasks()).single;
      expect(task.status, scheduledTaskStatusActive);
      expect(h.gateway.showAttempts, 0);
    });

    test('有错过 → 先恢复并出确认卡恰一次；确认后补跑恰一次、重复确认不重投', () async {
      final h = _Rig();
      // 暂停于 12-14 00:00 → 区间 (00:00, 10:00] 里有 09:00 → 错过 1 次。
      await h.seed(<ScheduledTaskRecord>[
        _task(status: scheduledTaskStatusPaused, updatedAt: _kCreatedMs),
      ]);

      final resume = await h.run('scheduled_task.resume', <String, Object>{
        'id': 'st100n0',
      });
      expect(resume.status, ToolStatus.confirmPending, reason: '有错过 → 询问一次补跑');
      expect(resume.card.kind, CardKind.confirm);
      final confirmationId =
          (resume.followUp! as ConfirmFollowUp).confirmationId;
      expect(confirmationId, startsWith('scheduled_task.resume:'));

      // 未确认：任务已恢复、计数保留、**没有补跑、没有提醒**。
      final afterResume = (await h.tasks()).single;
      expect(afterResume.status, scheduledTaskStatusActive);
      expect(afterResume.missedCount, 1);
      expect(afterResume.lastResult, scheduledTaskResultMissed);
      expect(afterResume.lastRunAt, isNull, reason: '错过不改 lastRunAt');
      expect(h.gateway.showAttempts, 0, reason: '不确认不补发');

      // 确认补跑 → 按原动作执行恰一次。
      final confirmed = await h.run('scheduled_task.resume', <String, Object>{
        'id': 'st100n0',
      }, confirmationId: confirmationId);
      expect(confirmed.status, ToolStatus.ok);
      expect(confirmed.card.summary, contains('已补跑一次'));
      expect(h.gateway.showAttempts, 1);
      expect(h.gateway.shown.single.title, '交物业费');
      final afterCatchUp = (await h.tasks()).single;
      expect(afterCatchUp.lastRunAt, _kPointMs, reason: '补跑的是暂停期间那个执行点');
      expect(afterCatchUp.lastResult, scheduledTaskResultSuccess);

      // 同一张确认卡再确认 → 复述结果，不重投。
      final again = await h.run('scheduled_task.resume', <String, Object>{
        'id': 'st100n0',
      }, confirmationId: confirmationId);
      expect(again.status, ToolStatus.ok);
      expect(h.gateway.showAttempts, 1, reason: '同一确认单只执行一次');
    });

    test('恢复后下次执行 = 下一周期（跳过暂停区间）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(status: scheduledTaskStatusPaused, updatedAt: _kCreatedMs),
      ]);
      final resume = await h.run('scheduled_task.resume', <String, Object>{
        'id': 'st100n0',
      });
      expect(resume.status, ToolStatus.confirmPending);
      final task = (await h.tasks()).single;
      // 恢复后水位 = 恢复时刻（10:00）→ 下一个执行点是明天 09:00，不是今天 09:00。
      expect(h.commands.nextRunOf(task).nextRunAt, _kNextDayPointMs);
    });
  });

  group('T12 读失败', () {
    test('损坏档 → 如实失败（不伪装「没有任务」、不覆盖坏档）', () async {
      final h = _Rig(
        initial: <String, Object>{StorageKeys.scheduledTasks: '{not json'},
      );
      final result = await h.run('scheduled_task.query', <String, Object>{});
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('读不出来'));
      expect(result.data, isNull);
      // 坏档原样留在盘上（没被悄悄清成空表）。
      expect(h.raw.disk[StorageKeys.scheduledTasks], '{not json');
    });
  });

  group('T13 删除（命令层；界面确认门在上层）', () {
    test('delete 删掉目标、其余不受影响；注册表里没有删除工具', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(id: 'st1n0'),
        _task(id: 'st2n0', title: '提醒我交电费', time: '19:00'),
      ]);
      final outcome = await h.commands.delete('st1n0');
      expect(outcome.ok, isTrue);
      final tasks = await h.tasks();
      expect(tasks, hasLength(1));
      expect(tasks.single.id, 'st2n0');
      expect(buildDefaultToolRegistry().byId('scheduled_task.delete'), isNull);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PA-2B 评审修订追加
  // ══════════════════════════════════════════════════════════════════════════

  group('T14 确认门与草稿（评审 T7）', () {
    const args = <String, Object>{
      'title': '提醒我交物业费',
      'repeat': 'daily',
      'time': '11:00',
    };

    test('伪造 confirmationId → 执行器挡（确认已失效），任务表仍为空', () async {
      final h = _Rig();
      final result = await h.run(
        'scheduled_task.add',
        args,
        confirmationId: 'scheduled_task.add:forged',
        messageId: 'm2',
      );
      expect(result.status, ToolStatus.failed);
      expect(result.card.summary, '确认已失效');
      expect(await h.tasks(), isEmpty, reason: '伪造凭证建不了任务');
      expect(h.gateway.showAttempts, 0);
    });

    test('绕过执行器直接打到工具：凭证不是这张草稿卡 → 草稿无效，不落库', () async {
      final h = _Rig();
      final spec = buildDefaultToolRegistry().byId('scheduled_task.add')!;
      final result = await spec.execute(
        args,
        ToolContext(
          services: h.services,
          today: _kToday,
          now: DateTime.fromMillisecondsSinceEpoch(h.nowMs),
          messageId: 'm-direct',
          confirmationId: 'some-other-confirmation',
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskConfirmationInvalid),
      );
      expect(await h.tasks(), isEmpty, reason: '凭证对不上就不提交');
    });

    test('草稿被清掉后再确认 → 草稿已没了（如实说，不凭参数重建）', () async {
      final h = _Rig();
      final first = await h.run('scheduled_task.add', args);
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final draftId = first.data!['id'] as String;

      // 会话草稿只在进程内：清掉（换会话 / 进程重启后的同形状态）。
      h.commands.dropDraft(confirmationId);

      final second = await h.run('scheduled_task.add', <String, Object>{
        ...args,
        'id': draftId,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.failed);
      expect(
        second.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskDraftMissing),
      );
      expect(await h.tasks(), isEmpty, reason: '没有草稿就不凭确认参数重建一条');
    });
  });

  group('T15 到期相对词（评审 C8）', () {
    Map<String, Object> createTodoArgs(String dueWord) => <String, Object>{
      'title': '写周报',
      'repeat': 'daily',
      'time': '11:00',
      'actionKind': scheduledTaskActionCreateTodo,
      'actionTitle': '写周报',
      'actionDueDate': dueWord,
    };

    test('循环任务 +「明天」→ 落库相对天数 dueInDays = 1，不固化成绝对日期', () async {
      final h = _Rig();
      final first = await h.run('scheduled_task.add', createTodoArgs('明天'));
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final second = await h.run('scheduled_task.add', <String, Object>{
        ...createTodoArgs('明天'),
        'id': first.data!['id'] as String,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);
      final task = (await h.tasks()).single;
      expect(task.action['dueInDays'], 1, reason: '相对天数：每次执行当天解析');
      expect(
        task.action.containsKey('dueDate'),
        isFalse,
        reason: '不再在创建那一刻固化成一个会过期的日期',
      );
      expect(_fieldOf(second, '动作'), contains('每次执行当天的明天'));
    });

    test('循环任务 +「昨天」→ 拒（到期日不能是过去的相对词）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', createTodoArgs('昨天'));
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskDueRelativeUnsupported),
      );
      expect(await h.tasks(), isEmpty);
    });

    test('循环任务 + 具体日期 → 落库绝对日期（原样）', () async {
      final h = _Rig();
      final first = await h.run(
        'scheduled_task.add',
        createTodoArgs('2026-12-20'),
      );
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final second = await h.run('scheduled_task.add', <String, Object>{
        ...createTodoArgs('2026-12-20'),
        'id': first.data!['id'] as String,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);
      final task = (await h.tasks()).single;
      expect(task.action['dueDate'], '2026-12-20');
      expect(task.action.containsKey('dueInDays'), isFalse);
    });

    test('一次性任务 +「明天」→ 仍落绝对日期（只在今天执行一次）', () async {
      final h = _Rig();
      final first = await h.run('scheduled_task.add', <String, Object>{
        ...createTodoArgs('明天'),
        'repeat': 'none',
      });
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final second = await h.run('scheduled_task.add', <String, Object>{
        ...createTodoArgs('明天'),
        'repeat': 'none',
        'id': first.data!['id'] as String,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);
      final task = (await h.tasks()).single;
      expect(task.action['dueDate'], '2026-12-15');
      expect(task.action.containsKey('dueInDays'), isFalse);
    });
  });

  group('T16 一次性任务的读侧终态（评审 C2）', () {
    test('已执行完：点名查看状态 = 已执行完，不再给「下次执行」时间', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);
      final result = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st100n0',
      });
      expect(result.status, ToolStatus.ok);
      expect(_fieldOf(result, '状态'), '已执行完');
      expect(
        _fieldOf(result, '下次执行'),
        scheduledTaskReasonText(scheduledTaskOnceExecuted),
      );
    });

    test('已过期未执行：状态如实；默认列表不列、报「已结束 1 条」', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        // 那一次到点后没执行、水位已越过执行点（超窗留痕 / 恢复时不补跑）。
        _task(repeat: scheduledTaskRepeatNone, consumedThrough: _kPointMs),
        _task(id: 'st2n0', title: '提醒我交电费', time: '19:00'),
      ]);
      final all = await h.run('scheduled_task.query', <String, Object>{});
      expect(all.status, ToolStatus.ok);
      expect(all.data!['count'], 1, reason: '默认列表不列已结束的一次性任务');
      expect(all.data!['finishedCount'], 1);
      expect(all.card.rows.single.title, '提醒我交电费');
      expect(_fieldOf(all, '已结束'), '1 条');

      final one = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st100n0',
      });
      expect(_fieldOf(one, '状态'), '已过期未执行');
      expect(
        _fieldOf(one, '下次执行'),
        scheduledTaskReasonText(scheduledTaskOnceExpired),
      );
    });

    test('只剩已结束的一次性任务 → 不说成「还没有定时任务」，如实报已结束几条', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(repeat: scheduledTaskRepeatNone, consumedThrough: _kPointMs),
      ]);
      final result = await h.run('scheduled_task.query', <String, Object>{});
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 0);
      expect(result.data!['finishedCount'], 1);
      expect(result.card.summary, contains('已结束 1 条'));
      expect(result.card.summary, isNot(contains('还没有定时任务')));
      expect(_fieldOf(result, '已结束'), '1 条');
    });

    test('到点前手动执行过的一次性任务不算「已执行完」（到点那一次还在）', () async {
      final h = _Rig()..nowMs = _kCreatedMs + 8 * 3600000; // 12-14 08:00
      await h.seed(<ScheduledTaskRecord>[
        _task(
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kCreatedMs + 7 * 3600000, // 07:00 手动过一次
          lastResult: scheduledTaskResultSuccess,
          consumedThrough: _kCreatedMs + 7 * 3600000,
        ),
      ]);
      final task = (await h.tasks()).single;
      expect(h.commands.oncePhaseOf(task), ScheduledTaskOncePhase.pending);
      expect(h.commands.isOnceTerminal(task), isFalse);
      expect(
        h.commands.nextRunOf(task).nextRunAt,
        _kPointMs,
        reason: '到点那一次还在',
      );
    });

    test('执行点已过、仍在补发窗口内：写「等下一次…补发」，不暴露内部原因码（评审 C9）', () async {
      final h = _Rig(); // now = 12-14 10:00
      await h.seed(<ScheduledTaskRecord>[
        _task(repeat: scheduledTaskRepeatNone),
      ]);

      final one = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st100n0',
      });
      expect(one.status, ToolStatus.ok);
      expect(_fieldOf(one, '状态'), '生效中');
      expect(
        _fieldOf(one, '下次执行'),
        '2026-12-14 09:00（等下一次打开应用或后台扫描时补发）',
        reason: '下一次扫描会补发，不能写「算不出来 / no_future」',
      );
      expect(
        _fieldOf(one, '下次执行'),
        isNot(contains('scheduled_task_next_run')),
        reason: '不把内部原因码暴露给用户',
      );

      // 暂停中的同一档：写「已暂停」，同样不暴露内部码。
      final paused = _Rig();
      await paused.seed(<ScheduledTaskRecord>[
        _task(
          repeat: scheduledTaskRepeatNone,
          status: scheduledTaskStatusPaused,
        ),
      ]);
      final pausedOne = await paused.run(
        'scheduled_task.query',
        <String, Object>{'id': 'st100n0'},
      );
      expect(_fieldOf(pausedOne, '状态'), '已暂停');
      expect(_fieldOf(pausedOne, '下次执行'), '2026-12-14 09:00（已暂停）');
    });

    test('认领后失败的一次性任务：写「已执行完（失败）」，不说成已成功执行（评审 C11）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultFailed,
          lastError: '自动建待办失败',
        ),
      ]);
      final one = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st100n0',
      });
      expect(_fieldOf(one, '状态'), '已执行完（失败）');
      expect(_fieldOf(one, '下次执行'), '执行失败，不会再执行');
      expect(_fieldOf(one, '上次执行'), '上次执行失败：自动建待办失败');
    });

    test('真实建待办 / 建日程失败后，详情动作仍是待执行语义（评审 C11）', () async {
      final h = _Rig();
      final cases =
          <
            ({
              String id,
              String actionKind,
              Map<String, dynamic> action,
              String storageKey,
              String expectedAction,
              String errorPrefix,
            })
          >[
            (
              id: 'st_todo',
              actionKind: scheduledTaskActionCreateTodo,
              action: <String, dynamic>{'title': '交物业费'},
              storageKey: StorageKeys.todo,
              expectedAction: '自动建待办：交物业费（到期日 当天）',
              errorPrefix: '自动建待办失败',
            ),
            (
              id: 'st_schedule',
              actionKind: scheduledTaskActionCreateSchedule,
              action: <String, dynamic>{
                'title': '晨会',
                'startTime': '11:00',
                'endTime': '12:00',
                'location': '会议室',
              },
              storageKey: StorageKeys.schedule,
              expectedAction: '自动建日程：晨会（当天 11:00–12:00 · 会议室）',
              errorPrefix: '自动建日程失败',
            ),
          ];
      await h.seed(<ScheduledTaskRecord>[
        for (final item in cases)
          _task(id: item.id, actionKind: item.actionKind, action: item.action),
      ]);
      h.raw.failWriteKeys.addAll(<String>{
        StorageKeys.todo,
        StorageKeys.schedule,
      });

      var messageIndex = 0;
      for (final item in cases) {
        final run = await h.run('scheduled_task.run', <String, Object>{
          'id': item.id,
        }, messageId: 'failed-action-${messageIndex++}');
        expect(run.status, ToolStatus.failed);
        final saved = (await h.tasks()).singleWhere(
          (ScheduledTaskRecord task) => task.id == item.id,
        );
        expect(saved.lastResult, scheduledTaskResultFailed);
        expect(saved.lastError, startsWith(item.errorPrefix));

        final detail = await h.run('scheduled_task.query', <String, Object>{
          'id': item.id,
        });
        expect(_fieldOf(detail, '动作'), item.expectedAction);
        expect(_fieldOf(detail, '动作'), isNot(contains('已自动建')));
        expect(
          _fieldOf(detail, '上次执行'),
          startsWith('上次执行失败：${item.errorPrefix}'),
        );
      }
    });

    test('按 id 查找时忽略 keyword，终态计数只看 id 命中项（评审 C10）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(id: 'st_active'),
        _task(
          id: 'st_done',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
        _task(
          id: 'st_other_done',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);

      final activeById = await h.run('scheduled_task.query', <String, Object>{
        'id': 'st_active',
      });
      final activeWithIgnoredKeyword = await h.run(
        'scheduled_task.query',
        <String, Object>{'id': 'st_active', 'keyword': '不匹配'},
      );
      expect(activeWithIgnoredKeyword.data, activeById.data);
      expect(activeWithIgnoredKeyword.data!['finishedCount'], 0);

      final doneWithIgnoredKeyword = await h.run(
        'scheduled_task.query',
        <String, Object>{'id': 'st_done', 'keyword': '不匹配'},
      );
      expect(doneWithIgnoredKeyword.data!['count'], 1);
      expect(doneWithIgnoredKeyword.data!['finishedCount'], 1);
      expect(_fieldOf(doneWithIgnoredKeyword, '状态'), '已执行完');
      expect(_fieldOf(doneWithIgnoredKeyword, '已结束'), isNull);
    });

    test('关键词过滤后只剩一条详情时仍显示被排除的终态数（评审 C10）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(id: 'st_active', title: '提醒我交物业费'),
        _task(
          id: 'st_done',
          title: '提醒我买牛奶',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
        _task(
          id: 'st_unrelated_done',
          title: '别的事项',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);

      final result = await h.run('scheduled_task.query', <String, Object>{
        'keyword': '提醒',
      });

      expect(result.data!['count'], 1);
      expect(result.data!['activeCount'], 1);
      expect(result.data!['finishedCount'], 1);
      expect(_fieldOf(result, '状态'), '生效中');
      expect(_fieldOf(result, '已结束'), '1 条');
      expect(result.card.rows, isEmpty, reason: '过滤后只有一条，使用详情字段');
    });

    test('关键词检索：终态不进列表、不计入生效中；已结束数按命中范围报（评审 C10）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(),
        _task(id: 'st2n0', title: '提醒我交电费'),
        // 命中关键词的终态一次性任务（不该出现在列表里）。
        _task(
          id: 'st3n0',
          title: '提醒我交水费',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
        // 不命中关键词的终态一次性任务（不该被算进本次查询）。
        _task(
          id: 'st4n0',
          title: '别的任务',
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);
      final result = await h.run('scheduled_task.query', <String, Object>{
        'keyword': '提醒',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 2, reason: '只列未结束的 2 条');
      expect(result.data!['activeCount'], 2, reason: '终态不算生效中');
      expect(result.data!['finishedCount'], 1, reason: '已结束数 = 命中范围内的终态');
      expect(result.card.rows, hasLength(2));
      expect(
        result.card.rows.map((CardRow row) => row.title),
        isNot(contains('提醒我交水费')),
        reason: '命中的终态一次性任务不进列表',
      );
      expect(_fieldOf(result, '已结束'), '1 条');
      expect(_fieldOf(result, '生效中'), '2 条');
    });
  });

  group('T17 引擎工厂分支（评审 T8）', () {
    test('工具与中心页共用生产命令层，首次暂停时构建引擎并缓存，暂停写回原会话', () async {
      final raw = FakeRawStore();
      final service = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw),
      );
      final session = StorageSession(service);
      await session.load();
      final gateway = _CountingGateway();
      var gatewayRequested = false;
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
          notifyGatewayProvider.overrideWith((ref) {
            gatewayRequested = true;
            return gateway;
          }),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsPrefsProvider.future);
      final commands = container
          .read(toolServicesProvider)
          .scheduledTaskCommands!;
      expect(container.read(scheduledTaskCommandsProvider), same(commands));
      expect(commands.engine, isNull);
      expect(commands.engineFactory, isNotNull);
      final task = _task();
      expect((await commands.add(task)).ok, isTrue);
      expect(gatewayRequested, isFalse, reason: '创建任务时还不需要执行引擎');

      final change = await commands.pause(task.id);
      expect(change.ok, isTrue, reason: change.reason);
      expect(change.state, scheduledTaskChangePaused);
      expect(gatewayRequested, isTrue);
      final saved = (await service.scheduledTaskStore.loadState()).tasks.single;
      expect(saved.id, task.id);
      expect(saved.status, scheduledTaskStatusPaused);
      expect(gateway.showAttempts, 0);
      final engine = await commands.engineOrNull();
      expect(engine?.deps.gateway, same(gateway));
      expect(await commands.engineOrNull(), same(engine), reason: '复用已构建的引擎');
    });

    test('直连命令层返回原引擎，无引擎也无工厂时恢复与确认补跑如实失败', () async {
      final h = _Rig();
      expect(await h.commands.engineOrNull(), same(h.engine));
      final task = _task(status: scheduledTaskStatusPaused);
      await h.seed(<ScheduledTaskRecord>[task]);
      final before = h.raw.disk[StorageKeys.scheduledTasks];
      final commands = ScheduledTaskCommands(h.service.scheduledTaskStore);
      expect(await commands.engineOrNull(), isNull);
      for (final result in [
        await commands.resume(task.id),
        await commands.confirmResume(task.id, 'test-confirmation'),
      ]) {
        expect(result.ok, isFalse);
        expect(result.taskId, task.id);
        expect(result.state, errScheduledTaskEngineMissing);
        expect(result.reason, errScheduledTaskEngineMissing);
      }
      expect(h.raw.disk[StorageKeys.scheduledTasks], before);
    });

    test('工厂抛错 → 暂停 / 手动执行 / 恢复预览如实失败（引擎没接上），盘上不变', () async {
      var attempts = 0;
      final h = _Rig(
        engineFactory: () async {
          attempts++;
          throw StateError('timezone init failed');
        },
      );
      await h.seed(<ScheduledTaskRecord>[_task()]);
      final before = h.raw.disk[StorageKeys.scheduledTasks];
      final writes = h.raw.writeLog.length;
      final change = await h.commands.pause('st100n0');
      expect(attempts, 1);
      expect(change.ok, isFalse);
      expect(change.taskId, 'st100n0');
      expect(change.state, 'scheduled_task_engine_unavailable');
      expect(change.reason, errScheduledTaskEngineMissing);
      expect(h.raw.disk[StorageKeys.scheduledTasks], before);
      expect(h.raw.writeLog, hasLength(writes), reason: '工厂失败时不写盘');

      final paused = await h.run('scheduled_task.pause', <String, Object>{
        'id': 'st100n0',
      });
      expect(paused.status, ToolStatus.failed);
      expect(
        paused.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskEngineMissing),
      );

      final run = await h.run('scheduled_task.run', <String, Object>{
        'id': 'st100n0',
      }, messageId: 'm2');
      expect(run.status, ToolStatus.failed);
      expect(
        run.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskEngineMissing),
      );

      final preview = await h.commands.previewResume('st100n0');
      expect(preview.state, errScheduledTaskEngineMissing);
      expect(preview.canResume, isFalse);

      final task = (await h.tasks()).single;
      expect(task.status, scheduledTaskStatusActive, reason: '没做成就不改状态');
      expect(task.lastRunAt, isNull);
      expect(h.gateway.showAttempts, 0);
    });
  });

  group('T18 编辑拒绝（评审 C3）', () {
    test('循环任务改成「只执行一次」→ 拒，盘上不变', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[_task()]);
      final outcome = await h.commands.update(
        'st100n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatNone,
          time: '11:00',
        ),
      );
      expect(outcome.ok, isFalse);
      expect(outcome.reason, errScheduledTaskRepeatToOnceUnsupported);
      final task = (await h.tasks()).single;
      expect(task.trigger.repeat, scheduledTaskRepeatDaily);
      expect(task.trigger.time, '09:00');
      expect(
        scheduledTaskReasonText(errScheduledTaskRepeatToOnceUnsupported),
        contains('不能直接改成「只执行一次」'),
      );
    });

    test('已执行完的一次性任务改时刻 → 拒（已经结束了）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(
          repeat: scheduledTaskRepeatNone,
          lastRunAt: _kPointMs,
          lastResult: scheduledTaskResultSuccess,
        ),
      ]);
      final outcome = await h.commands.update(
        'st100n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatNone,
          time: '11:00',
        ),
      );
      expect(outcome.ok, isFalse);
      expect(outcome.reason, errScheduledTaskOnceFinished);
      expect((await h.tasks()).single.trigger.time, '09:00');
    });

    test('一次性任务改成已经过的时刻 → 拒（等不到那一次）', () async {
      final h = _Rig();
      await h.seed(<ScheduledTaskRecord>[
        _task(repeat: scheduledTaskRepeatNone, time: '11:00'),
      ]);
      final outcome = await h.commands.update(
        'st100n0',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatNone,
          time: '09:00',
        ),
      );
      expect(outcome.ok, isFalse);
      expect(outcome.reason, errScheduledTaskOnceTimePassed);
      expect((await h.tasks()).single.trigger.time, '11:00');
    });
  });

  group('T19 建日程新语义（E2 · 版本 2）', () {
    Map<String, Object> args() => <String, Object>{
      'title': '晚上收拾厨房',
      'repeat': 'daily',
      'time': '23:45',
      'actionKind': scheduledTaskActionCreateSchedule,
      'actionTitle': '收拾厨房',
      'actionBody': '带垃圾下楼',
      'actionLocation': '厨房',
    };

    test('落库带版本 2 与正文；不再收起止时刻', () async {
      final h = _Rig();
      final first = await h.run('scheduled_task.add', args());
      expect(first.status, ToolStatus.confirmPending);
      final confirmationId =
          (first.followUp! as ConfirmFollowUp).confirmationId;
      final second = await h.run('scheduled_task.add', <String, Object>{
        ...args(),
        'id': first.data!['id'] as String,
      }, confirmationId: confirmationId);
      expect(second.status, ToolStatus.ok);

      final task = (await h.tasks()).single;
      expect(task.actionKind, scheduledTaskActionCreateSchedule);
      expect(task.action[scheduledTaskActionVersionKey], 2);
      expect(task.action['body'], '带垃圾下楼');
      expect(task.action['location'], '厨房');
      expect(
        task.action.containsKey('startTime'),
        isFalse,
        reason: '开始 = 执行时刻，不再单独保存起止',
      );
      expect(task.action.containsKey('endTime'), isFalse);
      expect(
        _fieldOf(second, '动作'),
        allOf(contains('执行时刻开始 · 30 分钟'), contains('带垃圾下楼'), contains('厨房')),
      );
    });

    test('正文超 200 字 → 拒（与提醒正文同一上限）', () async {
      final h = _Rig();
      final result = await h.run('scheduled_task.add', <String, Object>{
        ...args(),
        'actionBody': 'x' * (scheduledTaskBodyMaxCodePoints + 1),
      });
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        scheduledTaskReasonText(errScheduledTaskActionBodyTooLong),
      );
      expect(await h.tasks(), isEmpty);
    });
  });
}
