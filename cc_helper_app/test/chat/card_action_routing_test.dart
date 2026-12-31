// ============================================================================
// test/chat/card_action_routing_test.dart —— 卡片动作路由（批 10 · S10-5 修复面）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · B05-1 / C03-1：候选「确定」按发起工具重放——
//     ① 新形态（originToolId + originArgs）→ 修改类直接改 / 删除类落确认门；
//     ② 旧形态（payload 只有 id）→ **不猜不代删**：数据不变 + 引导句（钉住
//        旧实现「一律 $module.delete」的错删缺陷不再发生）；
//   · C03-2：习惯卡「撤销」→ `habit.uncheck` 真撤打卡（不再拼不存在的
//     `habits.undo` 出失败卡）；
//   · B08-3 契约：todo「撤销完成」映射 `todo.uncomplete`（S10-2 同波提供工具）；
//   · B05-2：retryLatestFailed 重发最近一条 failed 用户条目 / 无失败返回 false。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart'
    show TransitionalKitService;
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart'
    show InMemoryToolRegistry, ToolContext, ToolResult, ToolSpec;
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 找流里最近的一张多候选卡条目。
ChatEntry? candidatesEntry(ProviderContainer container) {
  final entries = container.read(chatControllerProvider).entries;
  for (final entry in entries.reversed) {
    if (entry.card?.kind == CardKind.candidates) return entry;
  }
  return null;
}

void main() {
  // ── 纯函数：撤销工具 id 映射（C03-2 / B08-3 契约）──────────────────────
  group('undoToolIdFor', () {
    test('habits → habit.uncheck（注册表里没有 habits.undo）', () {
      expect(undoToolIdFor('habits'), 'habit.uncheck');
    });

    test('todo → todo.uncomplete（AD-032 契约：只回退本条，不删下一期）', () {
      expect(undoToolIdFor('todo'), 'todo.uncomplete');
    });

    test('其余模块沿 \$module.undo（旧入口不受影响）', () {
      expect(undoToolIdFor('ledger'), 'ledger.undo');
    });
  });

  // ── 纯函数：候选行 → 重放描述（B05-1）─────────────────────────────────
  group('candidateReplayOf', () {
    test('新形态：originToolId + originArgs → 按原工具重放，目标字段以选中项为准', () {
      final replay = candidateReplayOf(
        const CardRow(
          title: '午餐 · 餐饮',
          payload: <String, Object>{
            'id': 'L2',
            'originToolId': 'ledger.update',
            'originArgs': <String, Object>{
              'amount': 50.0,
              'keyword': '午餐', // 工具侧应去目标字段；这里验证兜底剥离。
            },
          },
        ),
      );
      expect(replay, isNotNull);
      expect(replay!.toolId, 'ledger.update');
      expect(replay.args['id'], 'L2');
      expect(replay.args['amount'], 50.0);
      // ⚠️ 批 10 审查修正（REVIEW-CORRECT P2）：`keyword` 现在**保留**。
      //   旧实现兜底剥掉 keyword/name/title/date，把 update 的**新值**当选择器
      //   丢掉 → 工具回「已修改」但实际没改（假成功）。各工具 `resolveTarget`
      //   首分支即 `id`（命中后直接 find 返回，不读 keyword），故保留不会落歧义。
      expect(
        replay.args['keyword'],
        '午餐',
        reason: '目标以选中项 id 为准；keyword 作为原参数保留（不再当选择器剥除）',
      );
    });

    test('旧形态：payload 只有 id → 返回 null（不猜不代删）', () {
      final replay = candidateReplayOf(
        const CardRow(title: '午餐 · 餐饮', payload: <String, Object>{'id': 'L2'}),
      );
      expect(replay, isNull, reason: '来源工具未知 → 不执行任何工具');
    });

    test('缺目标 id → 返回 null', () {
      final replay = candidateReplayOf(
        const CardRow(
          title: '午餐',
          payload: <String, Object>{'originToolId': 'ledger.delete'},
        ),
      );
      expect(replay, isNull);
    });
  });

  // ── 端到端：新形态重放 × 真执行器（删除类落确认门 / 修改类直接改）──────
  test('新形态重放：删除类候选 → 确认门（未确认不删）', () async {
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(
        items: <ExpiryRecord>[
          const ExpiryRecord(
            id: 'E1',
            name: '牛奶',
            categoryId: 'c1',
            categoryName: '食品',
          ),
          const ExpiryRecord(
            id: 'E2',
            name: '牛奶',
            categoryId: 'c1',
            categoryName: '食品',
          ),
        ],
      ),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    final confirmations = ConfirmationRegistry();
    final executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
      confirmations: confirmations,
    );

    // 候选行 = expiry.delete 发起的多候选（新形态 payload）。
    final replay = candidateReplayOf(
      const CardRow(
        title: '牛奶 · 食品',
        payload: <String, Object>{
          'id': 'E1',
          'originToolId': 'expiry.delete',
          'originArgs': <String, Object>{'keyword': '牛奶'},
        },
      ),
    );
    expect(replay, isNotNull);
    final result = await executor.execute(
      ToolInvocation(
        toolId: replay!.toolId,
        args: replay.args,
        ctx: ToolContext(
          services: services,
          today: '2026-11-28',
          messageId: 'm-replay-1',
        ),
        scope: ExecutionScope.message('m-replay-1'),
      ),
    );
    expect(
      result.status,
      ToolStatus.confirmPending,
      reason: '删除类候选重放 → 自然落入既有确认门（不直接删）',
    );
    expect(confirmations.pending.length, 1, reason: '待确认单已登记');
    expect((await services.expiry.list()).length, 2, reason: '未确认前不删');
  });

  test('新形态重放：修改类候选 → 直接改（不走确认门）', () async {
    final ledger = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        const LedgerRecord(
          id: 'L1',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'c_food',
          categoryName: '餐饮',
          dateKey: '2026-11-27',
        ),
        const LedgerRecord(
          id: 'L2',
          amountCents: 2000,
          direction: LedgerDirection.out,
          categoryId: 'c_food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
        ),
      ],
    );
    final executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    final replay = candidateReplayOf(
      const CardRow(
        title: '支出 · 餐饮',
        payload: <String, Object>{
          'id': 'L2',
          'originToolId': 'ledger.update',
          'originArgs': <String, Object>{'amount': 50.0, 'keyword': '餐饮'},
        },
      ),
    );
    final result = await executor.execute(
      ToolInvocation(
        toolId: replay!.toolId,
        args: replay.args,
        ctx: ToolContext(
          services: ToolServices(
            ledger: ledger,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            kit: const TransitionalKitService(),
          ),
          today: '2026-11-28',
          messageId: 'm-replay-2',
        ),
        scope: ExecutionScope.message('m-replay-2'),
      ),
    );
    expect(result.status, ToolStatus.ok, reason: '修改类候选按原工具直接改');
    final records = await ledger.list();
    final target = records.firstWhere((record) => record.id == 'L2');
    expect(target.amountCents, 5000, reason: '按发起的 ledger.update 语义改金额');
  });

  // ── 端到端（真控制器）：旧形态候选「确定」不再执行任何工具（B05-1 反例）──
  //
  // ⚠️ **为什么用桩工具**：生产工具侧（S10-1/S10-4）已全部补上 `originToolId`
  //   （ledger/expiry/weight/todo/notes/habit 的 `resolveTarget`）→ **现网已不会
  //   再产出旧形态候选**。本用例钉的是控制器对**旧形态**（payload 只有 id、
  //   无来源工具）的兜底纪律：不猜、不代删、零执行 + 如实引导。用桩工具产出
  //   旧形态卡才能稳定覆盖该分支；靠生产工具已不可达（此前用生产工具时实际
  //   走的是「新形态重放」，会把 L2 改成 ¥50.00 —— 那是**正确行为**）。
  test('旧形态候选「确定」：不执行任何工具（数据不变）+ 引导句', () async {
    final stub = _LegacyCandidatesTool();
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'stub.candidates', <String, Object>{
          'keyword': '餐饮',
        }),
        <LlmEvent>[const TextDelta('选一条'), const Done()],
      ],
    );
    final ledger = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        const LedgerRecord(
          id: 'L1',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'c_food',
          categoryName: '餐饮',
          dateKey: '2026-11-27',
        ),
        const LedgerRecord(
          id: 'L2',
          amountCents: 2000,
          direction: LedgerDirection.out,
          categoryId: 'c_food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        toolServicesProvider.overrideWithValue(
          ToolServices(
            ledger: ledger,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            kit: const TransitionalKitService(),
          ),
        ),
        // 桩工具并入默认注册表（其余工具照常可用）。
        toolRegistryProvider.overrideWithValue(
          InMemoryToolRegistry(<ToolSpec>[
            ...buildDefaultToolRegistry().tools,
            stub,
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(chatControllerProvider.notifier);
    controller.send('选一条餐饮账');
    await settle();

    final card = candidatesEntry(container);
    expect(card, isNotNull, reason: '桩工具产出旧形态多候选卡（payload 只有 id）');
    expect(stub.calls, 1, reason: '前置：候选卡由桩工具产出一次');
    final before = (await ledger.list()).length;
    expect(before, 2);

    // 选中第一行 → 确定（页面上 candidates_confirm 最终走这里）。
    controller.onSelectCandidate(card!.id, 0);
    await settle();

    // ① 零执行：旧形态**不得**重放任何工具（桩工具调用次数不增）。
    expect(stub.calls, 1, reason: '旧形态（无来源工具）→ 不重放任何工具');
    // ② 数据原样：两条都在、金额都没变（旧缺陷是「一律 $module.delete」）。
    final after = await ledger.list();
    expect(after.length, before, reason: '来源工具未知 → 不执行任何工具');
    // ⚠️ `ledger.list()` 按 **dateKey 降序** 排 → 不能断言 `first` 是 L1；
    //   按 id 逐条比对内容（误删 / 误改都会让本断言破）。
    final byId = <String, LedgerRecord>{
      for (final record in after) record.id: record,
    };
    expect(byId.containsKey('L1'), isTrue, reason: 'L1 未被删');
    expect(byId.containsKey('L2'), isTrue, reason: 'L2 未被删');
    expect(byId['L1']!.amountCents, 3500, reason: 'L1 金额未被改');
    expect(byId['L2']!.amountCents, 2000, reason: 'L2 金额未被改');
    // ③ 如实引导：请直接说要做什么。
    final agentTexts = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.role == ChatRole.agent)
        .map((ChatEntry entry) => entry.text)
        .join(' | ');
    expect(agentTexts, contains('没有带上来源操作'));
  });

  // ── 端到端（真控制器）：习惯卡「撤销」真撤打卡（C03-2）─────────────────
  test('C03-2：habit 卡「撤销」→ habit.uncheck → 今天的打卡被撤销', () async {
    final container = ProviderContainer(
      overrides: [
        toolServicesProvider.overrideWithValue(buildDefaultToolServices()),
      ],
    );
    addTearDown(container.dispose);

    final commands = container.read(toolServicesProvider).habitsCommands!;
    await commands.create(name: '跑步');
    final seeded = await commands.store.loadState();
    final habit = seeded.habits.firstWhere((h) => h.name == '跑步');
    final checked = await commands.checkIn(habit.id);
    expect(checked.ok, isTrue, reason: '先打上今天的卡');

    final controller = container.read(chatControllerProvider.notifier);
    // habit.check_in 结果卡的「撤销」动作（habit_tools.dart 同构 payload）。
    controller.onCardAction(
      CardAction(
        id: 'undo',
        label: '撤销',
        payload: <String, Object>{'module': 'habits', 'id': habit.id},
      ),
    );
    await settle();

    final after = await commands.store.loadState();
    final today = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final todayKey = '${today.year}-${two(today.month)}-${two(today.day)}';
    expect(
      after.checkins
          .where((c) => c.habitId == habit.id && c.dateKey == todayKey)
          .isEmpty,
      isTrue,
      reason: '撤销走 habit.uncheck（不再是必出失败卡的 habits.undo）',
    );
    // 流里出的是成功卡（不是「不在可用工具清单」失败卡）。
    final cardTexts = container
        .read(chatControllerProvider)
        .entries
        .map((ChatEntry entry) => entry.card?.failureReason ?? '')
        .join(' | ');
    expect(cardTexts, isNot(contains('不在当前可用的工具清单里')));
  });

  // ── 端到端（真控制器）：todo 卡「撤销」走 todo.uncomplete（B08-3 契约）──
  test('B08-3 契约接线：todo 卡「撤销」→ todo.uncomplete → 回退本条完成状态', () async {
    // 默认 provider 链 = persisted services（已接 todo 命令层）+ 内存存储。
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final services = container.read(toolServicesProvider);
    final commands = services.todoCommands!;
    final added = await commands.add(title: '交周报');
    expect(added.ok, isTrue, reason: '前置：待办已建');
    // ⚠️ 按 id 取（`list()` 按到期日→createdAt 排序，`first` 不保证是本条）。
    final id =
        ((added.data! as Map<String, dynamic>)['task']!
                as Map<String, dynamic>)['id']!
            as String;
    final completed = await commands.complete(id);
    expect(completed.ok, isTrue, reason: '前置：已完成');
    final doneRecord = (await services.todo.list()).firstWhere(
      (record) => record.id == id,
    );
    expect(doneRecord.completedAt, isNotNull, reason: '前置：完成时刻已落库');

    final controller = container.read(chatControllerProvider.notifier);
    // todo.complete 结果卡的「撤销」动作（undoAction('todo', id) 同构 payload）。
    controller.onCardAction(
      CardAction(
        id: 'undo',
        label: '撤销',
        payload: <String, Object>{'module': 'todo', 'id': id},
      ),
    );
    // ⚠️ 撤销是 `unawaited` 派发 + 命令层串行写队列（`store.mutate`）→
    //   仅靠 20 次零延迟 yield 可能读在写落盘之前（假红）→ 给足真实时间。
    await settle();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await settle();

    final after = (await services.todo.list()).firstWhere(
      (record) => record.id == id,
    );
    // 诊断信息：卡片失败时把失败原因带进断言（区分「命令层拒绝」与「接线错」）。
    final failureText = container
        .read(chatControllerProvider)
        .entries
        .map((ChatEntry entry) => entry.card?.failureReason ?? '')
        .where((String text) => text.isNotEmpty)
        .join(' | ');
    expect(
      after.completedAt,
      isNull,
      reason:
          '聊天撤销走 todo.uncomplete（只回退本条 · AD-032）；'
          '卡片失败原因：${failureText.isEmpty ? '（无失败卡）' : failureText}',
    );
    final cardTexts = container
        .read(chatControllerProvider)
        .entries
        .map((ChatEntry entry) => entry.card?.failureReason ?? '')
        .join(' | ');
    expect(cardTexts, isNot(contains('不在当前可用的工具清单里')));
  });

  // ── retryLatestFailed（B05-2 / S05-5）─────────────────────────────────
  test('retryLatestFailed：有失败条目 → 重发；无失败条目 → false', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const Fail(LlmError.network)],
        <LlmEvent>[const TextDelta('好了'), const Done()],
      ],
    );
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);

    // 没有任何失败条目 → false（视图据此隐藏「重试」钮）。
    expect(controller.retryLatestFailed(), isFalse);

    // 发送 → LLM 网络失败 → 用户条目标 failed；规则兜底接管。
    controller.send('记一笔午餐 35');
    await settle();
    final failedEntry = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry entry) => entry.role == ChatRole.user);
    expect(failedEntry.status, ChatStatus.failed);

    // 横幅「重试」→ 重发同一条（同一幂等作用域；LLM 第二段脚本成功）。
    expect(controller.retryLatestFailed(), isTrue);
    await settle();
    final entries = container.read(chatControllerProvider).entries;
    final retried = entries.firstWhere(
      (ChatEntry entry) => entry.role == ChatRole.user,
    );
    expect(retried.id, failedEntry.id, reason: '同一条重跑，不产生第二条记录');
    expect(llm.callCount, 2, reason: '重试真的发起了第二次 LLM 调用');
  });
}

/// 产出**旧形态**多候选卡的桩工具（B05-1 兜底分支专用）。
///
/// ⚠️ 生产工具侧已全部补 `originToolId`（S10-1/S10-4），现网不再产出旧形态
///   候选 → 该兜底分支**只能**用桩覆盖。桩的候选行 payload **只有 `id`**，
///   与历史生产形态（修 B05-1 之前的工具输出）逐字一致。
///
/// `calls` 记录 `execute` 次数：点为确定时**不得**增加（旧形态必须零执行）。
class _LegacyCandidatesTool extends ToolSpec {
  _LegacyCandidatesTool()
    : super(
        id: 'stub.candidates',
        description: '（测试桩）产出不含来源工具的旧形态候选卡。',
        module: CardModule.ledger,
        jsonSchema: const <String, Object>{
          'type': 'object',
          'properties': <String, Object>{
            'keyword': <String, Object>{'type': 'string'},
          },
        },
      );

  /// `execute` 被调用次数（旧形态点确定后必须保持 1，即只有首次出卡那次）。
  int calls = 0;

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    calls += 1;
    // ⚠️ payload **刻意只有 id**（无 originToolId / originArgs）= 旧形态。
    const rows = <CardRow>[
      CardRow(
        title: '支出 · 餐饮',
        tag: '2026-11-28',
        value: '¥20.00',
        payload: <String, Object>{'id': 'L2'},
      ),
      CardRow(
        title: '支出 · 餐饮',
        tag: '2026-11-27',
        value: '¥35.00',
        payload: <String, Object>{'id': 'L1'},
      ),
    ];
    return const ToolResult(
      status: ToolStatus.candidates,
      card: CardPayload(
        kind: CardKind.candidates,
        module: CardModule.ledger,
        summary: '找到 2 条相关的记账',
        statusLabel: '待选择',
        status: ToolStatus.candidates,
        rows: rows,
        actions: <CardAction>[
          CardAction(id: 'candidates_confirm', label: '确定'),
        ],
      ),
    );
  }
}
