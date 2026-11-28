// ============================================================================
// test/agent/todo_tools_uncomplete_test.dart —— todo.uncomplete 工具级回归
// ----------------------------------------------------------------------------
// 【覆盖】（C02-1 + B08-3 · AD-032）
//   · 工具注册：todo.uncomplete 在默认工具面（聊天「撤销完成」入口的契约 id，
//     payload {id}）；
//   · 窗口内调用 → 成功卡「已取消完成」；只回退本条，已生成的下一期不动；
//   · 超 5 秒硬窗口 → 失败卡「已超时，可在数据中心编辑这条待办。」
//     （S10-5 聊天侧置灰提示同口径）；
//   · 未完成 → 如实 cancelled；
//   · B04-1 文案如实：todoReminderLabel(null) = 「不提醒」；
//   · B04-1 数据面：生产绑定（persisted 仓储 → 命令层）下未指定提醒的新建
//     落 AD-018 默认配置（mode default）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/todo_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 受控时钟基准（完成时刻）。
DateTime _t0() => DateTime.utc(2026, 11, 28, 2, 0, 0);

void main() {
  setUp(() {
    setDB(null);
    coreNow = _t0;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  /// 钉住时钟并**逐测试还原**（`addTearDown`，不受全局 tearDown 顺序影响）。
  ///
  /// ⚠️ 窗口用例一律走本方法注入固定时刻，**不依赖真实时钟**：`doneAt` 经
  ///   `todoToTimestamp`（ISO 串）往返，贴 4999ms 这类边界会因任何一次
  ///   秒/毫秒截断翻成超窗 → 正例取 1000ms 留足余量，负例才用 ≥5000ms。
  void pinClock(DateTime at) {
    coreNow = () => at;
    addTearDown(() {
      coreNow = _t0;
    });
  }

  Future<(ToolExecutor, ToolServices, PersistedTodoRepository)> rig() async {
    final raw = FakeRawStore();
    final todoStore = TodoStore(rawStore: raw);
    final session = StorageSession(
      StorageService(rawStore: raw, todoStore: todoStore),
    );
    final todoRepo = PersistedTodoRepository(session: session);
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: todoRepo,
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
      todoCommands: todoRepo.commands,
    );
    final executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    return (executor, services, todoRepo);
  }

  ToolContext ctx(ToolServices services) => ToolContext(
    services: services,
    today: '2026-11-28',
    now: _t0(),
    messageId: 'm-uncomplete',
  );

  ToolInvocation invoke(
    String toolId,
    Map<String, Object> args,
    ToolServices services,
  ) => ToolInvocation(
    toolId: toolId,
    args: args,
    ctx: ctx(services),
    scope: 'm-uncomplete',
  );

  test('todo.uncomplete 在默认工具面注册（S10-5 契约 id + payload {id}）', () async {
    final registry = buildDefaultToolRegistry();
    final spec = registry.byId('todo.uncomplete');
    expect(spec, isNotNull, reason: '聊天「撤销完成」按契约接线的前提');
    expect(spec!.isWrite, isTrue);
  });

  test('窗口内取消完成：成功卡 + 只回退本条（下一期不动）', () async {
    final (executor, services, todoRepo) = await rig();
    // 建一条每周重复任务。
    await executor.execute(
      invoke('todo.add', <String, Object>{
        'title': '跑步',
        'dueDate': '2030-06-20',
        'repeat': 'weekly',
      }, services),
    );
    final target = (await todoRepo.list()).single;
    final completeResult = await executor.execute(
      invoke('todo.complete', <String, Object>{'id': target.id}, services),
    );
    expect(completeResult.status, ToolStatus.ok);

    // 完成 1000ms 后取消（窗口内；⚠️ 不贴 4999 边界——`doneAt` 经 ISO 串
    //   往返，贴边界会因截断翻成超窗，见 pinClock 注释）。
    pinClock(_t0().add(const Duration(milliseconds: 1000)));
    final result = await executor.execute(
      invoke('todo.uncomplete', <String, Object>{'id': target.id}, services),
    );
    expect(
      result.status,
      ToolStatus.ok,
      reason: '窗口内（1000ms < 5000ms）应成功；失败即窗口判定/时钟源问题',
    );
    expect(result.card.summary, contains('已取消完成'));

    final all = await todoRepo.list();
    final reverted = all.firstWhere((t) => t.id == target.id);
    expect(reverted.completedAt, isNull, reason: '本条回到未完成');
    // 已生成的下一期：原样保留（uncomplete 不删下一期——C02-1 的核心语义）。
    //   ⚠️ 下一期的提醒继承断言在命令层（commands_test B3，AD-031）；
    //     persisted 仓储 complete 不经命令层的继承缺口已登记主理人。
    final others = all.where((t) => t.id != target.id).toList();
    expect(others, hasLength(1), reason: '只回退本条：下一期不动（C02-1）');
    expect(others.single.dueDate, '2030-06-27', reason: '每周顺延 7 天的下一期');
    expect(others.single.completedAt, isNull);
  });

  test('超 5 秒硬窗口：失败卡给明确文案「已超时，可在数据中心编辑这条待办。」', () async {
    final (executor, services, todoRepo) = await rig();
    await executor.execute(
      invoke('todo.add', <String, Object>{
        'title': '交报告',
        'dueDate': '2030-06-20',
      }, services),
    );
    final target = (await todoRepo.list()).single;
    await executor.execute(
      invoke('todo.complete', <String, Object>{'id': target.id}, services),
    );
    // 恰 5 秒整 = 已超窗（0 ≤ elapsed < 5000ms；负例贴边界正是要钉的语义）。
    pinClock(_t0().add(const Duration(seconds: 5)));
    final result = await executor.execute(
      invoke('todo.uncomplete', <String, Object>{'id': target.id}, services),
    );
    expect(result.status, ToolStatus.failed);
    expect(result.card.failureReason, '已超时，可在数据中心编辑这条待办。');
    final still = await todoRepo.find(target.id);
    expect(still?.completedAt, isNotNull, reason: '超窗拒绝：完成态不动');
  });

  test('未完成的待办 → 如实 cancelled（不用取消）', () async {
    final (executor, services, todoRepo) = await rig();
    await executor.execute(
      invoke('todo.add', <String, Object>{'title': '买菜'}, services),
    );
    final target = (await todoRepo.list()).single;
    final result = await executor.execute(
      invoke('todo.uncomplete', <String, Object>{'id': target.id}, services),
    );
    expect(result.status, ToolStatus.cancelled);
  });

  test('B04-1 文案如实：null（迁移存量）标签 = 「不提醒」', () {
    expect(todoReminderLabel(null), '不提醒');
    expect(
      todoReminderLabel(<String, dynamic>{'mode': 'default'}),
      '默认（跟随全局设置）',
      reason: 'mode default 仍按全局默认展开（新建默认配置）',
    );
  });

  test('B04-1 数据面（persisted 绑定）：新建未指定提醒 → 落 AD-018 默认配置', () async {
    final (executor, services, todoRepo) = await rig();
    await executor.execute(
      invoke('todo.add', <String, Object>{
        'title': '没配提醒的一条',
        'dueDate': '2030-06-20',
      }, services),
    );
    final record = (await todoRepo.list()).single;
    expect(record.reminder?['mode'], 'default', reason: '命令层写默认配置（不再是 null）');
  });
}
