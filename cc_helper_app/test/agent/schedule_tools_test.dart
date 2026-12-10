// ============================================================================
// test/agent/schedule_tools_test.dart —— 日程工具族（P1-1 新域）
// ----------------------------------------------------------------------------
//
// · schedule.add 直接落库 + 结果卡（相对日期「明天」→ 2026-11-27；
// 未显式指定提醒 → 默认开始时刻准点 `atDeadline`）；
// · 校验失败如实失败卡（空标题 / 结束早于开始 / 非法时刻；不落库）；
// · schedule.query 按发生展开（today / upcoming / all；重复场次按场次出）；
// · schedule.update 按关键词定位 + 无改动 → 失败；
// · schedule.delete 确认门（未确认不删；确认后按绑定 id 删）+ 多候选不猜；
// · schedule.to_todo 互链（持久化路径：建待办、截止日=下一场、只建一次；
// 内存包无 TodoCommands → 如实失败）。
//
// 内存路径用 `buildDefaultToolServices`（与 notes_tools_test 同型）；
// to_todo 走 `buildPersistedToolServices` + FakeRawStore（真实仓）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;

  setUp(() {
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String? confirmationId}) => ToolContext(
    services: services,
    today: '2026-11-26',
    now: DateTime(2026, 11, 26, 9),
    messageId: 'm1',
    confirmationId: confirmationId,
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId),
      scope: ExecutionScope.message('m1'),
    ),
  );

  Future<int> eventCount() async {
    final state = await services.scheduleCommands!.store.loadState();
    return state.events.length;
  }

  group('schedule.add', () {
    test('「明天下午三点开会」落为日程：相对日期换算 + 默认开始时刻提醒', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '明天',
        'startTime': '15:00',
        'location': '三楼会议室',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已记一场日程 · 开会'));
      expect(result.data!['module'], 'schedule');
      final id = result.data!['id']! as String;
      expect(id, isNotEmpty);
      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events, hasLength(1));
      final event = state.events.first;
      expect(event.id, id);
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, '15:00');
      expect(event.location, '三楼会议室');
      // 未显式指定提醒 → 默认开始时刻准点（与待办默认跟随全局不同）。
      expect(event.reminder, <String, dynamic>{'mode': 'atDeadline'});
    });

    test('空标题 → 追问一次；超长标题 / 结束早于开始 / 非法时刻 → 失败卡且不落库', () async {
      final emptyTitle = await run('schedule.add', <String, Object>{
        'title': ' ',
        'startDate': '2026-11-27',
      });
      expect(emptyTitle.status, ToolStatus.needsInput);
      expect(emptyTitle.card.summary, contains('还差一点信息'));

      final tooLongTitle = await run('schedule.add', <String, Object>{
        'title': '开' * 51,
        'startDate': '2026-11-27',
      });
      expect(tooLongTitle.status, ToolStatus.failed);
      expect(tooLongTitle.card.summary, contains('没记上'));

      final endBeforeStart = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'endDate': '2026-11-26',
      });
      expect(endBeforeStart.status, ToolStatus.failed);

      final badTime = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '25:00',
      });
      expect(badTime.status, ToolStatus.failed);

      expect(await eventCount(), 0);
    });

    test('认不出的日期 → 追问一次，不落库', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '下下个蓝月亮',
      });
      expect(result.status, ToolStatus.needsInput);
      expect(await eventCount(), 0);
    });
  });

  group('schedule.query', () {
    test('today / upcoming / all：重复场次按场次展开', () async {
      await run('schedule.add', <String, Object>{
        'title': '晨跑',
        'startDate': '2026-11-26',
        'startTime': '07:00',
        'repeat': 'daily',
      });
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final today = await run('schedule.query', <String, Object>{
        'scope': 'today',
      });
      expect(today.data!['count'], 1);
      final upcoming = await run('schedule.query', <String, Object>{
        'scope': 'upcoming',
      });
      // 晨跑 2026-11-26..12-03 共 8 场 + 开会 1 场。
      expect(upcoming.data!['count'], 9);
      final all = await run('schedule.query', <String, Object>{'scope': 'all'});
      expect(all.data!['count'], 2);
      final keyword = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '开会',
      });
      expect(keyword.data!['count'], 1);
    });

    test('空态如实说没有，不伪装失败', () async {
      final result = await run('schedule.query', <String, Object>{
        'scope': 'today',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 0);
      expect(result.card.summary, contains('没有符合条件的日程'));
    });
  });

  group('schedule.update', () {
    test('按关键词定位改标题与地点；无改动 → 失败', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final updated = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'title': '项目会',
        'location': '线上',
      });
      expect(updated.status, ToolStatus.ok);
      expect(updated.card.summary, contains('已修改日程 · 项目会'));
      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events.first.title, '项目会');
      expect(state.events.first.location, '线上');

      final noChange = await run('schedule.update', <String, Object>{
        'keyword': '项目会',
      });
      expect(noChange.status, ToolStatus.failed);
    });
  });

  group('schedule.delete', () {
    test('确认门前无变更', () async {
      await run('schedule.add', <String, Object>{
        'title': '要删的日程',
        'startDate': '2026-11-27',
      });
      final result = await run('schedule.delete', <String, Object>{
        'keyword': '要删',
      });
      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.confirm, isNotNull);
      expect(result.card.confirm!.irreversible, contains('不可撤销'));
      final query = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '要删',
      });
      expect(query.data!['count'], 1);
    });

    test('确认后按绑定 id 删除', () async {
      final added = await run('schedule.add', <String, Object>{
        'title': '删除目标',
        'startDate': '2026-11-27',
      });
      final id = added.data!['id']! as String;
      final pending = await run('schedule.delete', <String, Object>{
        'keyword': '删除目标',
      });
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(registered.toolId, 'schedule.delete');
      expect(registered.targetId, id);

      final result = await run('schedule.delete', <String, Object>{
        ...registered.args,
        'id': registered.targetId!,
      }, confirmationId: confirmationId);
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已删除'));
      expect(executor.confirmations.byId(confirmationId), isNull);
      final query = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '删除目标',
      });
      expect(query.data!['count'], 0);
    });

    test('关键词多命中 → 候选卡，不猜', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会 A',
        'startDate': '2026-11-27',
      });
      await run('schedule.add', <String, Object>{
        'title': '开会 B',
        'startDate': '2026-11-28',
      });
      final result = await run('schedule.delete', <String, Object>{
        'keyword': '开会',
      });
      expect(result.status, ToolStatus.candidates);
      expect(result.card.summary, contains('2 场'));
      expect(await eventCount(), 2);
    });
  });

  group('schedule.to_todo', () {
    test('内存包无 TodoCommands → 如实失败，不假报成功', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final result = await run('schedule.to_todo', <String, Object>{
        'keyword': '开会',
      });
      expect(result.status, ToolStatus.failed);
    });

    test('持久化路径：建待办、截止日=下一场、只建一次', () async {
      setDB(null);
      final store = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      final persisted = buildPersistedToolServices(session: session);
      final persistedExecutor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      Future<ToolResult> runPersisted(
        String toolId,
        Map<String, Object> args,
      ) => persistedExecutor.execute(
        ToolInvocation(
          toolId: toolId,
          args: args,
          ctx: ToolContext(
            services: persisted,
            today: '2026-11-26',
            now: DateTime(2026, 11, 26, 9),
            messageId: 'm1',
          ),
          scope: ExecutionScope.message('m1'),
        ),
      );

      final added = await runPersisted('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      expect(added.status, ToolStatus.ok);
      final eventId = added.data!['id']! as String;

      final first = await runPersisted('schedule.to_todo', <String, Object>{
        'id': eventId,
      });
      expect(first.status, ToolStatus.ok);
      expect(first.card.summary, contains('已转成待办 · 开会'));
      final todoId = first.data!['todoId']! as String;
      expect(todoId, isNotEmpty);

      final todoState = await service.todoStore.loadState();
      final task = todoState.tasks.firstWhere((t) => t['id'] == todoId);
      expect(task['title'], '开会');
      // ⚠️ 待办存储形态的截止日键是 `dueISO`（不是 `dueDate`）。
      expect(task['dueISO'], '2026-11-27');
      expect(task['dueTime'], '15:00');
      expect(task['note'], contains('来自日程'));

      // 同一场第二次转 → 返回同一待办，不重复建。
      final second = await runPersisted('schedule.to_todo', <String, Object>{
        'id': eventId,
      });
      expect(second.status, ToolStatus.ok);
      expect(second.data!['todoId'], todoId);
      final todoState2 = await service.todoStore.loadState();
      expect(todoState2.tasks.where((t) => t['title'] == '开会'), hasLength(1));
    });
  });
}
