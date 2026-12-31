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
//   只由确认卡「确认执行」事件注入）→ 修复后门只认确认单。
//
// 【覆盖】
//   ① 构造层：六个确认门工具的 schema **不再有** `confirmed` 属性（模型不可见）；
//   ② expiry.delete / ledger.delete 正反各一对：
//      · args 带 confirmed:true 但 ctx **无**确认单 → **出确认卡、数据未删**；
//      · ctx **带**确认单 → **执行一次、数据已删**（确认通道不回退）；
//   ③ todo / weight：同款「模型自填 confirmed → 仍出确认卡、数据未删」；
//   ④ 执行器层（设备复现链路）：
//      · **无**待确认单时模型直传 confirmed:true → 出确认卡、**不删**（新会话）；
//      · 后续消息即使同工具同参数并带 confirmed:true → 仍待确认、**不删**；
//      · 只有应用确认卡注入 confirmationId + 同目标 → 执行一次、已删；
//      · confirmationId 串目标或重复消费 → 拒绝，不串卡、不重复执行；
//   ⑤ 同轮自证绕过（安全审 S11-7 F-01）：**同一条消息**内模型先拿
//      confirmPending（登记确认单）再自填 confirmed:true 重发同参调用
//      → **拒绑**（再次 confirmPending、数据不动）。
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

/// 工具上下文（内存仓储 + 可选确认单 + 可选消息 id——同轮/跨消息判据用）。
ToolContext _ctx(
  ToolServices services, {
  String? confirmationId,
  String messageId = 'm1',
}) => ToolContext(
  services: services,
  today: kToday,
  now: DateTime(2026, 11, 25, 9),
  messageId: messageId,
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
    test('全部确认门工具（注册表枚举）的 schema 不暴露 confirmed（模型不可见、不可传）', () {
      // ⚠️ 安全审 F-05：从注册表枚举 needsConfirm 工具，不再手抄清单——
      //    新增确认门工具（如 S11-7 的 expiry.category.delete）自动纳入护栏。
      final specs = buildDefaultToolRegistry().tools
          .where((ToolSpec spec) => spec.needsConfirm)
          .toList();
      expect(specs, isNotEmpty, reason: '确认门工具清单不应为空');
      expect(
        specs.map((ToolSpec spec) => spec.id),
        contains('expiry.category.delete'),
        reason: 'S11-7 补门工具必须在护栏清单里（F-05 缺口回归）',
      );
      for (final spec in specs) {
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

      final result = await const ExpiryDeleteTool().execute(<String, Object>{
        'id': 'E1',
        'confirmed': true,
      }, _ctx(services));

      expect(result.status, ToolStatus.confirmPending, reason: '无确认单 → 必须回确认卡');
      expect(result.card.kind, CardKind.confirm);
      expect(result.followUp, isA<ConfirmFollowUp>());
      expect((await services.expiry.list()).length, 2, reason: '未确认 → 一件都不删');
    });

    test('ctx 带确认单 → 执行一次、数据已删（确认通道不回退）', () async {
      final services = _services();

      final result = await const ExpiryDeleteTool().execute(<String, Object>{
        'id': 'E1',
      }, _ctx(services, confirmationId: 'expiry.delete:E1'));

      expect(result.status, ToolStatus.ok);
      expect((await services.expiry.list()).length, 1, reason: '带确认单 → 删掉目标那件');
      expect(await services.expiry.find('E1'), isNull);
    });
  });

  group('ledger.delete（正反一对）', () {
    test('模型直传 confirmed:true（ctx 无确认单）→ 出确认卡、数据未删', () async {
      final services = _services();

      final result = await const LedgerDeleteTool().execute(<String, Object>{
        'id': 'L1',
        'confirmed': true,
      }, _ctx(services));

      expect(result.status, ToolStatus.confirmPending, reason: '无确认单 → 必须回确认卡');
      expect(result.card.kind, CardKind.confirm);
      expect((await services.ledger.list()).length, 2, reason: '未确认 → 一笔都不删');
    });

    test('ctx 带确认单 → 执行一次、数据已删（确认通道不回退）', () async {
      final services = _services();

      final result = await const LedgerDeleteTool().execute(<String, Object>{
        'id': 'L1',
      }, _ctx(services, confirmationId: 'ledger.delete:L1'));

      expect(result.status, ToolStatus.ok);
      expect((await services.ledger.list()).length, 1, reason: '带确认单 → 删掉目标那笔');
      expect(await services.ledger.find('L1'), isNull);
    });
  });

  group('todo / weight（同款绕过路径）', () {
    test('todo.clear_completed：模型直传 confirmed:true → 出确认卡、已完成待办仍在', () async {
      final services = _services();

      final result = await const TodoClearCompletedTool().execute(
        <String, Object>{'confirmed': true},
        _ctx(services),
      );

      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.kind, CardKind.confirm);
      expect(
        (await services.todo.list(scope: 'done')).length,
        1,
        reason: '未确认 → 不清除',
      );
    });

    test('weight.delete：模型直传 confirmed:true → 出确认卡、记录仍在', () async {
      final services = _services();

      final result = await const WeightDeleteTool().execute(<String, Object>{
        'id': 'W1',
        'confirmed': true,
      }, _ctx(services));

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

    test('后续消息即使同工具同参数带 confirmed:true 也不能授权', () async {
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services, messageId: 'm-1'),
          scope: ExecutionScope.message('m-1'),
        ),
      );
      expect(first.status, ToolStatus.confirmPending);
      expect(confirmations.pending.length, 1, reason: '确认卡已登记待确认单');

      // 后续消息不是应用确认卡事件；工具参数不签发授权。
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1', 'confirmed': true},
          ctx: _ctx(services, messageId: 'm-2'),
          scope: ExecutionScope.message('m-2'),
        ),
      );

      expect(second.status, ToolStatus.confirmPending, reason: '无 confirmationId → 仍待确认');
      expect((await services.expiry.list()).length, 2, reason: '模型参数不得删除目标');
      expect(confirmations.pending, hasLength(1), reason: '确认单仍等待应用事件');
    });

    test('只有当前确认单的 confirmationId 能授权，重复或串目标均拒绝', () async {
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services, messageId: 'm-1'),
          scope: ExecutionScope.message('m-1'),
        ),
      );
      final firstId = confirmations.pending.single.confirmationId;
      expect(first.status, ToolStatus.confirmPending);

      final second = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E2'},
          ctx: _ctx(services, messageId: 'm-2'),
          scope: ExecutionScope.message('m-2'),
        ),
      );
      final secondId = confirmations.pending
          .firstWhere((item) => item.confirmationId != firstId)
          .confirmationId;
      expect(second.status, ToolStatus.confirmPending);

      final crossed = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E2'},
          ctx: _ctx(services, messageId: 'card-1', confirmationId: firstId),
          scope: ExecutionScope.confirmation(firstId),
        ),
      );
      expect(crossed.status, ToolStatus.failed, reason: '确认卡不可串到另一目标');
      expect((await services.expiry.list()).length, 2);

      final accepted = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services, messageId: 'card-1', confirmationId: firstId),
          scope: ExecutionScope.confirmation(firstId),
        ),
      );
      expect(accepted.status, ToolStatus.ok);
      expect((await services.expiry.list()).length, 1);

      final lengthBeforeReplay = (await services.expiry.list()).length;
      final repeated = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: _ctx(services, messageId: 'card-1', confirmationId: firstId),
          scope: ExecutionScope.confirmation(firstId),
        ),
      );
      expect(repeated.status, ToolStatus.ok, reason: '重复注入复述既有结果');
      expect(
        repeated.card.disclosures.map((item) => item.text),
        contains(kReplayDisclosure),
        reason: '结果卡披露本次为复述',
      );
      expect((await services.expiry.list()).length, lengthBeforeReplay);
      expect((await services.expiry.list()).length, 1, reason: 'E1 已删，仅 E2 保留');

      final acceptedSecond = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E2'},
          ctx: _ctx(services, messageId: 'card-2', confirmationId: secondId),
          scope: ExecutionScope.confirmation(secondId),
        ),
      );
      expect(acceptedSecond.status, ToolStatus.ok);
      expect((await services.expiry.list()).length, 0);
    });

    test(
      '同轮自证：同一消息内先 confirmPending 再 confirmed:true 重发 → 拒绑不执行（F-01）',
      () async {
        // 第一通调用：登记确认单（messageId = m-self）。
        final first = await executor.execute(
          ToolInvocation(
            toolId: 'expiry.delete',
            args: <String, Object>{'id': 'E1'},
            ctx: _ctx(services, messageId: 'm-self'),
            scope: ExecutionScope.message('m-self'),
          ),
        );
        expect(first.status, ToolStatus.confirmPending);
        expect(confirmations.pending.length, 1);

        // 第二通调用：同一条消息（模型同轮自填 confirmed:true 重发同参）。
        final second = await executor.execute(
          ToolInvocation(
            toolId: 'expiry.delete',
            args: <String, Object>{'id': 'E1', 'confirmed': true},
            ctx: _ctx(services, messageId: 'm-self'),
            scope: ExecutionScope.message('m-self'),
          ),
        );

        expect(
          second.status,
          ToolStatus.confirmPending,
          reason: '同一消息内登记+消费 = 无用户在环 → 拒绑（S11-7 F-01）',
        );
        expect((await services.expiry.list()).length, 2, reason: '数据未动');
        expect(confirmations.pending.length, 1, reason: '确认单被重登记覆盖，仍待用户确认');
      },
    );

    test(
      '同轮自证（category.delete）：登记后同消息 confirmed:true 重发 → 拒绑（F-01 放大面回归）',
      () async {
        // S11-7 补门的工具走同款判据（迁移和删类不可被同轮自证直删）。
        // 「食品」= 内存仓储种子默认分类（同 expiry_category_delete 判据）。
        final first = await executor.execute(
          ToolInvocation(
            toolId: 'expiry.category.delete',
            args: <String, Object>{'name': '食品', 'moveTo': '日用'},
            ctx: _ctx(services, messageId: 'm-cat'),
            scope: ExecutionScope.message('m-cat'),
          ),
        );
        expect(first.status, ToolStatus.confirmPending);

        final second = await executor.execute(
          ToolInvocation(
            toolId: 'expiry.category.delete',
            args: <String, Object>{
              'name': '食品',
              'moveTo': '日用',
              'confirmed': true,
            },
            ctx: _ctx(services, messageId: 'm-cat'),
            scope: ExecutionScope.message('m-cat'),
          ),
        );

        expect(second.status, ToolStatus.confirmPending, reason: '同轮自证 → 拒绑');
        // 分类还在、物品未被置空（门挡在置空之前）。
        expect(
          (await services.expiry.categories()).any(
            (ExpiryCategory c) => c.name == '食品',
          ),
          isTrue,
        );
        expect((await services.expiry.list()).length, 2);
      },
    );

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

      expect(
        result.status,
        ToolStatus.confirmPending,
        reason: '确认单不是给 E2 的 → 不执行',
      );
      expect((await services.expiry.list()).length, 2, reason: '两件都还在');
    });
  });
}
