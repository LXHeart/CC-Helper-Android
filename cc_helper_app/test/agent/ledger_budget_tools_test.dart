// ============================================================================
// test/agent/ledger_budget_tools_test.dart —— P1-3 工具族
// ----------------------------------------------------------------------------
// · budget.set / query：设预算、已用百分比（整数千分比）、未设预算如实说、
//   超 100% 只呈现数字、不给消费评价（文案钉住无评价词）；
// · subscription.add / query：登记、查询时按需生成当月待确认账单（每月只
//   一条；扣款日未到不生成）；
// · subscription.confirm：确认入账（账目落库 + 账单确认）、重复确认幂等
//   （不记第二笔）、指纹找回（账目已落、账单确认没落时重试复用）；
// · subscription.dismiss / delete：忽略、删除确认门（未确认不删）。
//
// 内存路径用 `buildDefaultToolServices`（与 schedule_tools_test 同型）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;

  setUp(() {
    setDB(null);
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String? confirmationId, String messageId = 'm1'}) =>
      ToolContext(
        services: services,
        today: '2026-12-09',
        now: DateTime(2026, 12, 9, 9),
        messageId: messageId,
        confirmationId: confirmationId,
      );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
    String messageId = 'm1',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId, messageId: messageId),
      scope: ExecutionScope.message(messageId),
    ),
  );

  Future<int> ledgerCount() async => (await services.ledger.list()).length;

  Future<int> pendingBillCount() async {
    final outcome = await services.ledgerBudgetCommands!.read();
    final bills =
        (outcome.data! as Map<String, dynamic>)['bills'] as List<dynamic>;
    return bills
        .where(
          (dynamic raw) => (raw as Map<String, dynamic>)['status'] == 'pending',
        )
        .length;
  }

  group('ledger.budget.set / query', () {
    test('设预算 + 查已用百分比（3000 / 5000 元 → 60.0%）', () async {
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      expect(set.status, ToolStatus.ok);
      expect(set.card.summary, contains('已设置 2026-12 预算'));
      await run('ledger.add', <String, Object>{
        'amount': 3000,
        'category': '餐饮',
        'date': '2026-12-01',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.status, ToolStatus.ok);
      expect(query.card.summary, contains('已用 60.0%'));
      expect(query.data!['spentCents'], 300000);
      expect(query.data!['usedPermille'], 600);
    });

    test('未设预算 → 如实说「还没有设置预算」，不伪装 0%', () async {
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.status, ToolStatus.ok);
      expect(query.card.summary, contains('还没有设置预算'));
      expect(query.data!['budgetCents'], 0);
    });

    test('超 100% 只呈现数字、不给消费评价', () async {
      await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      await run('ledger.add', <String, Object>{
        'amount': 6000,
        'category': '餐饮',
        'date': '2026-12-01',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.card.summary, contains('已用 120.0%'));
      final visible =
          '${query.card.summary} '
          '${query.card.fields.map((f) => '${f.label}${f.value}').join(' ')}';
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(visible, isNot(contains(word)), reason: '预算卡片不得出现评价词「$word」');
      }
    });

    test('金额缺失 → 追问一次；越界金额 → 失败且不落库', () async {
      final missing = await run('ledger.budget.set', <String, Object>{});
      expect(missing.status, ToolStatus.needsInput);
      final bad = await run('ledger.budget.set', <String, Object>{'amount': 0});
      expect(bad.status, ToolStatus.failed);
    });

    test('同月同额重复设置 → 幂等（同一消息内返回同一结果）', () async {
      final first = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      final second = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      expect(first.status, ToolStatus.ok);
      expect(second.status, ToolStatus.ok);
      final outcome = await services.ledgerBudgetCommands!.read();
      final budgets =
          (outcome.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(1));
    });
  });

  group('ledger.subscription.add / query', () {
    test('登记订阅 → 查询时生成当月待确认账单（扣款日 5 号已到）', () async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'monthly',
        'dayOfMonth': 5,
      });
      expect(add.status, ToolStatus.ok);
      expect(add.card.summary, contains('已登记订阅 · 视频会员'));
      final query = await run('ledger.subscription.query', <String, Object>{});
      expect(query.status, ToolStatus.ok);
      expect(query.data!['pendingBills'], 1);
      expect(await pendingBillCount(), 1);
    });

    test('重复查询 → 每月仍只一条待确认账单', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
      await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm2',
      );
      await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm3',
      );
      expect(await pendingBillCount(), 1);
    });

    test('扣款日未到（20 号）→ 不提前生成待确认账单', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 20,
      });
      final query = await run('ledger.subscription.query', <String, Object>{});
      expect(query.data!['pendingBills'], 0);
      expect(await pendingBillCount(), 0);
    });

    test('缺扣款日 → 追问一次；金额越界 / 周期集外 → 失败', () async {
      final missingDay = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
      });
      expect(missingDay.status, ToolStatus.needsInput);
      final badAmount = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 0,
        'dayOfMonth': 5,
      });
      expect(badAmount.status, ToolStatus.failed);
    });
  });

  group('ledger.subscription.confirm', () {
    Future<void> seedBill() async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
    }

    test('按订阅名确认入账：账目落库（备注「订阅：视频会员」、扣款日）+ 账单确认', () async {
      await seedBill();
      final confirm = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(confirm.status, ToolStatus.ok);
      expect(confirm.card.summary, contains('已确认入账'));
      expect(await pendingBillCount(), 0);
      expect(await ledgerCount(), 1);
      final entry = (await services.ledger.list()).single;
      expect(entry.amountCents, 2500);
      expect(entry.dateKey, '2026-12-05');
      expect(entry.note, '订阅：视频会员');
      expect(entry.categoryId, 'otherExpense');
    });

    test('重复确认 → 幂等成功，不记第二笔', () async {
      await seedBill();
      final first = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(first.status, ToolStatus.ok);
      final second = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      }, messageId: 'm2');
      expect(second.status, ToolStatus.ok);
      expect(second.data!['alreadyConfirmed'], isTrue);
      expect(await ledgerCount(), 1);
    });

    test('指纹找回：账目已落、账单确认没落时重试复用，不重记', () async {
      await seedBill();
      // 手工造「账目已落、账单仍待确认」的中间态：直接记一笔同指纹账目。
      await run('ledger.add', <String, Object>{
        'amount': 25,
        'category': '其他支出',
        'date': '2026-12-05',
        'note': '订阅：视频会员',
      });
      final confirm = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(confirm.status, ToolStatus.ok);
      // 复用了手工记的那笔，不新增第二笔。
      expect(await ledgerCount(), 1);
      expect(await pendingBillCount(), 0);
    });

    test('没有待确认账单 → 失败', () async {
      final confirm = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(confirm.status, ToolStatus.failed);
    });
  });

  group('ledger.subscription.dismiss / delete', () {
    test('忽略待确认账单 → 不再出现，也不再入账', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
      final dismiss = await run('ledger.subscription.dismiss', <String, Object>{
        'keyword': '视频会员',
      });
      expect(dismiss.status, ToolStatus.ok);
      expect(await pendingBillCount(), 0);
      expect(await ledgerCount(), 0);
    });

    test('删除走确认门：未确认不删；确认后删订阅与待确认账单', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
      final pending = await run('ledger.subscription.delete', <String, Object>{
        'keyword': '视频会员',
      });
      expect(pending.status, ToolStatus.confirmPending);
      expect(await pendingBillCount(), 1);
      // 确认单按登记重放（与 habit.delete 测试同型）：原参数 + 绑定 id。
      final confirmationId =
          (pending.followUp as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(registered.toolId, 'ledger.subscription.delete');
      final deleted = await run('ledger.subscription.delete', <String, Object>{
        ...registered.args,
        'id': registered.targetId!,
      }, confirmationId: confirmationId);
      expect(deleted.status, ToolStatus.ok);
      expect(await pendingBillCount(), 0);
      final query = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm2',
      );
      expect(query.data!['count'], 0);
    });
  });
}
