// ============================================================================
// test/agent/confirm_gate_bypass_test.dart —— 确认门**不可被模型自行绕过**
// ----------------------------------------------------------------------------
// 缺陷：docs/testing/defects/D-B8-04-confirm-gate-model-bypass.md（P2 · 批 8）
//   设备实证（构建 b4ec41ee）：新会话里「delete the milk2 item」→ **无确认卡、
//   直接删除**（数据中心 5→4）；「delete the yogurt item, I confirm yes」→ 又直接删。
//
// 【根因】
//   五个确认门工具把 `confirmed` 暴露进**模型可见 schema**，`execute` 里只信
//   `args['confirmed']` → 模型自行传 true 就能越过确认卡直删。
//   真正的「用户已同意」凭证是**确认单**（`ctx.confirmationId`：由系统登记，
//   由确认卡「确认执行」/ 规则路径文字确认注入）→ 修复后门只认确认单。
//
// 【覆盖】
//   ① 构造层：六个确认门工具的 schema **不再有** `confirmed` 属性（模型不可见）；
//   ② expiry.delete / ledger.delete 正反各一对：
//      · args 带 confirmed:true 但 ctx **无**确认单 → **出确认卡、数据未删**；
//      · ctx **带**确认单 → **执行一次、数据已删**（确认通道不回退）；
//   ③ todo / weight：同款「模型自填 confirmed → 仍出确认卡、数据未删」；
//   ④ 执行器层（设备复现链路）：
//      · **无**待确认单时模型直传 confirmed:true → 出确认卡、**不删**（新会话）；
//      · 有待确认单且**同目标** → 执行一次、已删（文字确认通道仍通）；
//      · 有待确认单但**换目标** → 不执行（确认单只对签发它的那次调用有效）。
// ============================================================================

import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/agent/tools/todo_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/agent/tools/weight_tools.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」。
const String kToday = '2026-11-25';

/// 造一件物品（直填到期日）。
ExpiryRecord _item(String id, String name) => ExpiryRecord(
      id: id,
      name: name,
      categoryId: 'c_food',
      categoryName: '食品',
      directExpiryDate: '2026-12-01',
    );

/// 造一笔账目。
LedgerRecord _bill(String id, String category) => LedgerRecord(
      id: id,
      amountCents: 3500,
      direction: LedgerDirection.out,
      categoryId: 'c_food',
      categoryName: category,
      dateKey: kToday,
    );

/// 工具上下文（内存仓储 + 可选确认单）。
ToolContext _ctx(ToolServices services, {String? confirmationId}) => ToolContext(
      services: services,
      today: kToday,
      now: DateTime(2026, 11, 25, 9),
      messageId: 'm1',
      confirmationId: confirmationId,
    );

/// 造一套内存服务包（两件物品 + 两笔账目 + 一条已完成待办 + 一条体重）。
ToolServices _services() => ToolServices(
      ledger: InMemoryLedgerRepository(
        seed: <LedgerRecord>[_bill('L1', '午餐'), _bill('L2', '打车')],
      ),
      expiry: InMemoryExpiryRepository(
        items: <ExpiryRecord>[_item('E1', '牛奶'), _item('E2', '酸奶')],
      ),
      todo: InMemoryTodoRepository(
        seed: <TodoRecord>[
          const TodoRecord(id: 'T1', title: '买菜', completedAt: 111),
        ],
      ),
      weight: InMemoryWeightRepository(
        seed: <WeightEntry>[
          const WeightEntry(id: 'W1', grams: 65000, dateKey: kToday),
        ],
      ),
      kit: const TransitionalKitService(),
    );

void main() {
  group('构造层：模型看不见 confirmed（D-B8-04 根因直锁）', () {
    test('六个确认门工具的 schema 不再暴露 confirmed（模型不可见、不可传）', () {
      final specs = <ToolSpec>[
        const ExpiryDeleteTool(),
        const ExpiryHandleTool(),
        const LedgerDeleteTool(),
        const LedgerClearTool(),
        const TodoClearCompletedTool(),
        const WeightDeleteTool(),
      ];
      expect(specs.length, 6);
      for (final spec in specs) {
        expect(spec.needsConfirm, isTrue, reason: '${spec.id} 是不可逆工具');
        final properties = spec.jsonSchema['properties'];
        expect(properties, isA<Map<String, Object>>(), reason: spec.id);
        final map = properties! as Map<String, Object>;
        expect(
          map.containsKey('confirmed'),
          isFalse,
          reason: '${spec.id} 的 schema 不得暴露 confirmed（模型可自填 → 绕过确认卡）',
        );
      }
    });
  });

  group('expiry.delete（正反一对）', () {
    test('模型直传 confirmed:true（ctx 无确认单）→ 出确认卡、数据未删', () async {
      final services = _services();

      final result = await const ExpiryDeleteTool().execute(
        <String, Object>{'id': 'E1', 'confirmed': true},
        _ctx(services),
      );

      expect(result.status, ToolStatus.confirmPending, reason: '无确认单 → 必须回确认卡');
      expect(result.card.kind, CardKind.confirm);
      expect(result.followUp, isA<ConfirmFollowUp>());
      expect((await services.expiry.list()).length, 2, reason: '未确认 → 一件都不删');
    });

    test('ctx 带确认单 → 执行一次、数据已删（确认通道不回退）', () async {
      final services = _services();

      final result = await const ExpiryDeleteTool().execute(
        <String, Object>{'id': 'E1'},
        _ctx(services, confirmationId: 'expiry.delete:E1'),
      );

      expect(result.status, ToolStatus.ok);
      expect((await services.expiry.list()).length, 1, reason: '带确认单 → 删掉目标那件');
      expect(await services.expiry.find('E1'), isNull);
    });
  });

  group('ledger.delete（正反一对）', () {
    test('模型直传 confirmed:true（ctx 无确认单）→ 出确认卡、数据未删', () async {
      final services = _services();

      final result = await const LedgerDeleteTool().execute(
        <String, Object>{'id': 'L1', 'confirmed': true},
        _ctx(services),
      );

      expect(result.status, ToolStatus.confirmPending, reason: '无确认单 → 必须回确认卡');
      expect(result.card.kind, CardKind.confirm);
      expect((await services.ledger.list()).length, 2, reason: '未确认 → 一笔都不删');
    });

    test('ctx 带确认单 → 执行一次、数据已删（确认通道不回退）', () async {
      final services = _services();

      final result = await const LedgerDeleteTool().execute(
        <String, Object>{'id': 'L1'},
        _ctx(services, confirmationId: 'ledger.delete:L1'),
      );

      expect(result.status, ToolStatus.ok);
      expect((await services.ledger.list()).length, 1, reason: '带确认单 → 删掉目标那笔');
      expect(await services.ledger.find('L1'), isNull);
    });
  });

  group('todo / weight（同款绕过路径）', () {
    test('todo.clear_completed：模型直传 confirmed:true → 出确认卡、已完成待办仍在',
        () async {
      final services = _services();

      final result = await const TodoClearCompletedTool().execute(
        <String, Object>{'confirmed': true},
        _ctx(services),
      );

      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.kind, CardKind.confirm);
      expect((await services.todo.list(scope: 'done')).length, 1, reason: '未确认 → 不清除');
    });

    test('weight.delete：模型直传 confirmed:true → 出确认卡、记录仍在', () async {
      final services = _services();

      final result = await const WeightDeleteTool().execute(
        <String, Object>{'id': 'W1', 'confirmed': true},
        _ctx(services),
      );

      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.kind, CardKind.confirm);
      expect((await services.weight.list()).length, 1, reason: '未确认 → 不删');
    });
  });

  group('执行器层（设备复现链路）', () {
    late ToolServices services;
    late ConfirmationRegistry confirmations;
    late ToolExecutor executor;

    setUp(() {
      services = _services();
      confirmations = ConfirmationRegistry();
      executor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
        confirmations: confirmations,
      );
    });

    test('新会话：模型直传 confirmed:true 且无待确认单 → 出确认卡、数据未删', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1', 'confirmed': true},
          ctx: _ctx(services),
          scope: ExecutionScope.message('m-new'),
        ),
      );

      expect(result.status, ToolStatus.confirmPending, reason: '没有确认单 → 不执行');
      expect((await services.expiry.list()).length, 2, reason: '设备实证场景：不得直删');
    });

    test('有待确认单且同目标 → 执行一次、数据已删（文字确认通道仍通）', () async {
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services),
          scope: ExecutionScope.message('m-1'),
        ),
      );
      expect(first.status, ToolStatus.confirmPending);
      expect(confirmations.pending.length, 1, reason: '确认卡已登记待确认单');

      final second = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1', 'confirmed': true},
          ctx: _ctx(services),
          scope: ExecutionScope.message('m-2'),
        ),
      );

      expect(second.status, ToolStatus.ok, reason: '有同目标的确认单 → 放行');
      expect((await services.expiry.list()).length, 1);
      expect(confirmations.pending, isEmpty, reason: '确认单被消费');
    });

    test('有待确认单但换目标 → 不执行（确认单只对签发它的那次调用有效）', () async {
      await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services),
          scope: ExecutionScope.message('m-3'),
        ),
      );

      final result = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E2', 'confirmed': true},
          ctx: _ctx(services),
          scope: ExecutionScope.message('m-4'),
        ),
      );

      expect(result.status, ToolStatus.confirmPending, reason: '确认单不是给 E2 的 → 不执行');
      expect((await services.expiry.list()).length, 2, reason: '两件都还在');
    });
  });
}
