// ============================================================================
// test/agent/candidate_payload_replay_test.dart —— 候选卡 payload 新形态回归
// ----------------------------------------------------------------------------
// 【覆盖】（B05-1 / C03-1 配套 · 工具侧）
//   · todo / habit 共享 resolveTarget 产出的候选行带新形态 payload：
//     `originToolId`（发起工具自身 id）+ `originArgs`（原参数去目标定位字段
//     id/keyword/name/title/date）——与聊天侧 `candidateReplayOf`
//     （chat_controller）的重放契约逐键一致；
//   · 「新形态 payload 重放命中正确工具」：按契约重放
//     `originToolId + {…originArgs, id: 选中项}` → 由**原工具**执行且只命中
//     选中项（另一候选不受影响）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 受控时钟（与 ctx.today 同日，habit「只许今天」闸一致）。
DateTime _fixedNow() => DateTime.utc(2026, 11, 28, 2, 0, 0);

void main() {
  setUp(() {
    setDB(null);
    coreNow = _fixedNow;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  ToolContext ctx(ToolServices services) => ToolContext(
    services: services,
    today: '2026-11-28',
    now: _fixedNow(),
    messageId: 'm-candidate',
  );

  ToolInvocation invoke(
    String toolId,
    Map<String, Object> args,
    ToolServices services,
  ) => ToolInvocation(
    toolId: toolId,
    args: args,
    ctx: ctx(services),
    scope: 'm-candidate',
  );

  /// 按 chat_controller.candidateReplayOf 的契约重放（工具侧钉形状）。
  Map<String, Object> replayArgs(CardRow row, String selectedId) {
    final originArgs = <String, Object>{
      for (final item in (row.payload['originArgs']! as Map).entries)
        item.key.toString(): item.value! as Object,
    };
    return <String, Object>{...originArgs, 'id': selectedId};
  }

  group('候选 payload 新形态（originToolId + originArgs）', () {
    test('todo.complete：候选行带发起工具 id；按契约重放 → 只完成选中项', () async {
      final todoRepo = InMemoryTodoRepository();
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: todoRepo,
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final executor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      await executor.execute(
        invoke('todo.add', <String, Object>{
          'title': '买菜A',
          'dueDate': '2026-11-30',
        }, services),
      );
      await executor.execute(
        invoke('todo.add', <String, Object>{
          'title': '买菜B',
          'dueDate': '2026-11-30',
        }, services),
      );

      final result = await executor.execute(
        invoke('todo.complete', <String, Object>{'keyword': '买菜'}, services),
      );
      expect(result.status, ToolStatus.candidates);
      final followUp = result.followUp! as CandidatesFollowUp;
      expect(followUp.candidates, hasLength(2));

      final rowB = followUp.candidates.firstWhere((row) => row.title == '买菜B');
      expect(
        rowB.payload['originToolId'],
        'todo.complete',
        reason: '候选行携带发起工具自身 id（B05-1 契约键）',
      );
      // ⚠️ `keyword` 是**选择器定位信息**，选中后由 `id` 接手：
      //   `TodoCompleteTool` → `_TodoTool.resolveTarget`（todo_tools.dart）
      //   首段 `id` 分支 `repo.find(id)` 命中即返回记录，**不读 keyword**
      //   → 剥除 keyword 不影响重放（下方向 id 重放断言钉住）。
      expect(
        rowB.payload['originArgs'],
        <String, Object>{},
        reason: '原参数去目标定位字段（id/keyword/name/title/date 全剥；重放靠 id）',
      );
      // 结果卡与 followUp 的候选行同源（candidatesCard 直接收同一 rows）。
      expect(
        result.card.rows.every(
          (row) => row.payload['originToolId'] == 'todo.complete',
        ),
        isTrue,
      );

      // 按契约重放：originToolId + {…originArgs, id: 选中项} → 原工具执行。
      final selectedId = rowB.payload['id']! as String;
      final replay = await executor.execute(
        invoke(
          rowB.payload['originToolId']! as String,
          replayArgs(rowB, selectedId),
          services,
        ),
      );
      expect(replay.status, ToolStatus.ok);
      expect(replay.card.summary, contains('买菜B'), reason: '重放命中原工具（complete）');

      final all = await todoRepo.list();
      final a = all.firstWhere((t) => t.title == '买菜A');
      final b = all.firstWhere((t) => t.title == '买菜B');
      expect(b.completedAt, isNotNull, reason: '只完成选中项');
      expect(a.completedAt, isNull, reason: '另一候选不受影响');
    });

    test('habit.check_in：候选行带发起工具 id；按契约重放 → 只给选中项打卡', () async {
      final raw = FakeRawStore();
      final habitsCommands = HabitsCommands(HabitsStore(rawStore: raw));
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        habitsCommands: habitsCommands,
      );
      final executor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      await executor.execute(
        invoke('habit.add', <String, Object>{'name': '跑步A'}, services),
      );
      await executor.execute(
        invoke('habit.add', <String, Object>{'name': '跑步B'}, services),
      );

      final result = await executor.execute(
        invoke('habit.check_in', <String, Object>{'name': '跑步'}, services),
      );
      expect(result.status, ToolStatus.candidates);
      final followUp = result.followUp! as CandidatesFollowUp;
      expect(followUp.candidates, hasLength(2));

      final rowB = followUp.candidates.firstWhere((row) => row.title == '跑步B');
      expect(
        rowB.payload['originToolId'],
        'habit.check_in',
        reason: '候选行携带发起工具自身 id（B05-1 契约键）',
      );
      // ⚠️ `name` 是**选择器定位信息**，选中后由 `id` 接手：
      //   `HabitCheckInTool` → `_HabitTool.resolveTarget`（habit_tools.dart）
      //   首段 `id` 分支遍历 `habits` 命中即返回，**不读 name**
      //   → 剥除 name 不影响重放（下方向 id 重放断言钉住）。
      expect(
        rowB.payload['originArgs'],
        <String, Object>{},
        reason: '原参数去目标定位字段（id/name/keyword/title/date 全剥；重放靠 id）',
      );

      // 按契约重放：originToolId + {…originArgs, id: 选中项} → 原工具执行。
      final selectedId = rowB.payload['id']! as String;
      final replay = await executor.execute(
        invoke(
          rowB.payload['originToolId']! as String,
          replayArgs(rowB, selectedId),
          services,
        ),
      );
      expect(replay.status, ToolStatus.ok);
      expect(replay.card.summary, contains('跑步B'), reason: '重放命中原工具（check_in）');

      final state = await habitsCommands.store.loadState();
      final checkedB = state.checkins.where((c) => c.habitId == selectedId);
      final habitA = state.habits.firstWhere((h) => h.name == '跑步A');
      expect(checkedB, isNotEmpty, reason: '只给选中项打卡');
      expect(
        state.checkins.where((c) => c.habitId == habitA.id),
        isEmpty,
        reason: '另一候选不受影响',
      );
    });
  });
}
