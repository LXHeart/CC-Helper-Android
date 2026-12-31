// ============================================================================
// test/agent/ledger_budget_tools_test.dart —— P1-3 工具族
// ----------------------------------------------------------------------------
// · budget.set / query：设预算、已用百分比（整数千分比）、未设预算如实说
//   （已支出按所查月份整月聚合）、超 100% 只呈现数字、不给消费评价（文案钉住
//   无评价词）；预算周期自然月（默认）/ 自定义起止（缺起止追问一次、不被
//   同笔业务去重拦住；查询按周期区间找当期预算、已用 = 区间内支出合计；
//   周期键能被读侧收回）；区间重叠 → 失败卡明确给出去路且不落库；读侧数据
//   损坏（区间重叠）→ 查询如实失败、不显示任一金额；显式月份与「不填月份（本月）」
//   不被当成同一笔业务（否则本月预算会静默不落库）；
// · subscription.add / query：登记（首次扣款月由用户指定、缺它追问一次、
//   该字段进业务身份键 → 同消息只改锚是两笔登记，成功卡如实披露旧锚那条仍在）、
//   查询时按需生成当月待确认账单（每月只一条；扣款日未到不生成；季度以首次扣款
//   月为锚 → 2 月锚即 2/5/8/11 月）；查询卡的订阅行与待确认账单行都带扣款日
//   与首次扣款月（季度写「每季度 · 扣款日 N 号」，不写会自相矛盾的「每月 N 号」）；
// · subscription.confirm / dismiss：确认入账（账目落库 + 账单确认）、重复确认
//   幂等（不记第二笔）、指纹找回（账目已落、账单确认没落时重试复用）；
//   多候选行带「首次扣款 YYYY-MM」（同名同额同周期同扣款日的两条订阅在
//   同一月各有一张待确认账单时，候选行不能字面一样）；两张成功卡也带
//   「首次扣款月」字段（不可逆的一步要能核对处理的是哪一条锚；订阅已删、
//   只剩已确认账单时不写该字段，不编锚点）；
// · subscription.dismiss / delete：忽略；删除确认门（未确认不删，确认单问句与
//   候选行同口径写出锚点）；删除成功卡带「首次扣款月」；删除多候选行同口径
//   带首次扣款月（避免删错锚）；
// · subscription.setActive（PA-0D-gap Q4）：暂停 / 恢复（缺 active 追问一次、
//   缺 id 失败）、返回状态事实字段、停用不生成新账单 / 恢复后恢复生成、
//   暂停不停已生成账单的确认、业务身份键含 active（同 id 同 active 复述、
//   同消息先停后启两步都执行）。
//
// 内存路径用 `buildDefaultToolServices`（与 schedule_tools_test 同型）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

class _BillStore extends FakeRawStore {
  bool throwOnWrite = false;

  @override
  Future<bool> write(String key, Object value) {
    if (throwOnWrite && key == StorageKeys.ledgerBudget) {
      throw StateError('模拟账单写入异常');
    }
    return super.write(key, value);
  }
}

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

  ToolContext ctx({
    String? confirmationId,
    String messageId = 'm1',
    String today = '2026-12-09',
  }) => ToolContext(
    services: services,
    today: today,
    now: DateTime(
      int.parse(today.substring(0, 4)),
      int.parse(today.substring(5, 7)),
      int.parse(today.substring(8, 10)),
      9,
    ),
    messageId: messageId,
    confirmationId: confirmationId,
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
    String messageId = 'm1',
    String today = '2026-12-09',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(
        confirmationId: confirmationId,
        messageId: messageId,
        today: today,
      ),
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

  Future<int> pendingBillCountForMonth(String monthKey) async {
    final outcome = await services.ledgerBudgetCommands!.read();
    final bills =
        (outcome.data! as Map<String, dynamic>)['bills'] as List<dynamic>;
    return bills.where((dynamic raw) {
      final bill = raw as Map<String, dynamic>;
      return bill['status'] == 'pending' && bill['monthKey'] == monthKey;
    }).length;
  }

  group('订阅写入异常', () {
    late _BillStore raw;

    setUp(() async {
      raw = _BillStore();
      services = ToolServices(
        ledger: services.ledger,
        expiry: services.expiry,
        todo: services.todo,
        weight: services.weight,
        kit: services.kit,
        ledgerBudgetCommands: LedgerBudgetCommands(
          LedgerBudgetStore(rawStore: raw),
        ),
      );
      final added = await run('ledger.subscription.add', {
        'name': '会员甲',
        'amount': 25,
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      expect(added.status, ToolStatus.ok);
    });

    test('CC-0010 确认写入失败时返回已落账入口，重试使用原账目', () async {
      await run('ledger.subscription.query', {});
      raw.failWriteKeys.add(StorageKeys.ledgerBudget);
      final partial = await run('ledger.subscription.confirm', {
        'keyword': '会员甲',
      });
      expect(partial.status, ToolStatus.failed);
      expect(partial.card.failureReason, contains('支出已入账'));
      final entry = (await services.ledger.list()).single;
      expect(partial.card.actions.single.payload['id'], entry.id);
      raw.failWriteKeys.clear();
      final retry = await run('ledger.subscription.confirm', {
        'keyword': '会员甲',
      });
      expect(retry.status, ToolStatus.ok);
      expect(retry.data!['ledgerEntryId'], entry.id);
      expect(await ledgerCount(), 1);
    });

    for (final tool in ['ledger.budget.query', 'ledger.subscription.query']) {
      for (final seeded in [false, true]) {
        test('CC-0269 $tool 生成失败时说明查询不完整，保留历史账单=$seeded，重试不重复', () async {
          if (seeded) {
            await run('ledger.subscription.query', {}, messageId: 'seed');
            await run('ledger.budget.set', {
              'amount': 5000,
              'month': '2026-12',
            });
            await run('ledger.subscription.add', {
              'name': '会员乙',
              'amount': 30,
              'startMonthKey': '2026-12',
              'dayOfMonth': 6,
            });
          }
          if (seeded) {
            raw.throwOnWrite = true;
          } else {
            raw.failWriteKeys.add(StorageKeys.ledgerBudget);
          }
          final failed = await run(tool, {});
          expect(failed.status, ToolStatus.failed);
          expect(failed.card.summary, contains('不完整'));
          expect(failed.card.failureReason, contains('重新查询'));
          expect(failed.data!['billsComplete'], isFalse);
          expect(failed.data!.containsKey('pendingBills'), isFalse);
          expect(failed.data!['knownPendingBills'], seeded ? 1 : 0);
          if (seeded && tool == 'ledger.subscription.query') {
            expect(failed.card.rows.first.title, contains('会员甲'));
            expect(failed.data!['bills'], hasLength(1));
          }
          if (seeded && tool == 'ledger.budget.query') {
            expect(failed.data!['budgetCents'], 500000);
            expect(
              failed.card.fields.map((field) => field.label),
              contains('待确认账单'),
            );
          }
          raw.throwOnWrite = false;
          raw.failWriteKeys.clear();
          final retry = await run(tool, {});
          expect(retry.status, ToolStatus.ok);
          expect(retry.data!['pendingBills'], seeded ? 2 : 1);
          final bills =
              (await services.ledgerBudgetCommands!.store.loadState()).bills;
          await run(tool, {}, messageId: 'after');
          final after =
              (await services.ledgerBudgetCommands!.store.loadState()).bills;
          expect(after.map((bill) => bill.id), bills.map((bill) => bill.id));
          expect(await ledgerCount(), 0);
        });
      }
    }
  });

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

    test('同消息「显式月份」+「不填月份」→ 本月也真的设上，不复述显式月份卡', () async {
      final november = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-11',
      });
      expect(november.status, ToolStatus.ok);
      expect(november.data!['month'], '2026-11');
      // 不填月份 = 本月（今天 2026-12-09）→ 不能被判成同一笔业务而静默丢掉。
      final current = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
      });
      expect(current.status, ToolStatus.ok);
      expect(
        current.data!['month'],
        '2026-12',
        reason: '本月预算要真的落库，不能回到 11 月的复述卡',
      );
      final read = await services.ledgerBudgetCommands!.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(2), reason: '11 月与本月各一条');
      expect(
        budgets.map((dynamic raw) => (raw as Map<String, dynamic>)['monthKey']),
        containsAll(<String>['2026-11', '2026-12']),
      );
    });

    test('传 periodType: month → 与现状一致（自然月覆盖 + 查询三事实）', () async {
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
        'periodType': 'month',
      });
      expect(set.status, ToolStatus.ok);
      expect(set.card.summary, contains('已设置 2026-12 预算'));
      expect(set.data!['periodType'], 'month');
      expect(set.data!['periodKey'], '2026-12');
      await run('ledger.add', <String, Object>{
        'amount': 3000,
        'category': '餐饮',
        'date': '2026-12-01',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.data!['periodType'], 'month');
      expect(query.data!['periodStart'], '2026-12-01');
      expect(query.data!['periodEnd'], '2026-12-31');
      expect(query.data!['spentCents'], 300000);
      expect(query.data!['usedPermille'], 600);
      expect(query.card.summary, contains('已用 60.0%'));
    });

    test('自定义周期缺起止 → 追问一次且不落库', () async {
      final missingStart = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
      });
      expect(missingStart.status, ToolStatus.needsInput);
      expect(
        (missingStart.followUp! as MissingFieldFollowUp).field,
        'periodStart',
      );
      final missingEnd = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-11-20',
      });
      expect(missingEnd.status, ToolStatus.needsInput);
      expect((missingEnd.followUp! as MissingFieldFollowUp).field, 'periodEnd');
      final read = await services.ledgerBudgetCommands!.read();
      expect((read.data! as Map<String, dynamic>)['budgets'], isEmpty);
    });

    test('同消息：已有自定义周期预算后再发同额缺起止 → 追问起止，不按同笔业务复述', () async {
      final first = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-11-20',
        'periodEnd': '2026-12-05',
      });
      expect(first.status, ToolStatus.ok);
      // 缺起止的一侧不是「同一笔业务」：必须走 execute 的 askField 追问，
      // 不能因「同额 + 部分字段相等」复述上一条成功卡。
      final second = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
      });
      expect(
        second.status,
        ToolStatus.needsInput,
        reason: '缺起止要追问，不能被判成同一笔业务去重',
      );
      expect((second.followUp! as MissingFieldFollowUp).field, 'periodStart');
      final read = await services.ledgerBudgetCommands!.read();
      expect((read.data! as Map<String, dynamic>)['budgets'], hasLength(1));
    });

    test('自定义周期预算：周期键读回、已用 = 区间内支出合计、文案无评价词', () async {
      // 周期 2026-11-20..2026-12-05（起止都在今天 2026-12-09 之前，可记账）。
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-11-20',
        'periodEnd': '2026-12-05',
      });
      expect(set.status, ToolStatus.ok);
      expect(set.data!['periodKey'], '2026-11-20..2026-12-05');
      expect(set.card.summary, contains('已设置 2026-11-20 至 2026-12-05 预算'));
      // 周期键能被读侧收回（不判损坏）。
      final read = await services.ledgerBudgetCommands!.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(
        (budgets.single as Map<String, dynamic>)['monthKey'],
        '2026-11-20..2026-12-05',
      );
      // 区间外两笔、起止端点各一笔、区间内一笔收入。
      await run('ledger.add', <String, Object>{
        'amount': 100,
        'category': '餐饮',
        'date': '2026-11-19',
      });
      await run('ledger.add', <String, Object>{
        'amount': 200,
        'category': '餐饮',
        'date': '2026-11-20',
      });
      await run('ledger.add', <String, Object>{
        'amount': 300,
        'category': '餐饮',
        'date': '2026-12-05',
      });
      await run('ledger.add', <String, Object>{
        'amount': 400,
        'category': '餐饮',
        'date': '2026-12-06',
      });
      await run('ledger.add', <String, Object>{
        'amount': 900,
        'category': '工资',
        'date': '2026-11-25',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.status, ToolStatus.ok);
      expect(query.data!['budgetCents'], 500000);
      expect(query.data!['spentCents'], 50000, reason: '200 + 300 元；区间外与收入不计');
      expect(query.data!['usedPermille'], 100);
      expect(query.data!['periodType'], 'custom');
      expect(query.data!['periodStart'], '2026-11-20');
      expect(query.data!['periodEnd'], '2026-12-05');
      expect(query.card.summary, contains('2026-11-20 至 2026-12-05 预算'));
      expect(query.card.summary, contains('已用 10.0%'));
      final visible =
          '${query.card.summary} '
          '${query.card.fields.map((f) => '${f.label}${f.value}').join(' ')}';
      expect(visible, contains('预算¥5,000.00'));
      expect(visible, contains('已支出¥500.00'));
      expect(visible, contains('已用10.0%'));
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(visible, isNot(contains(word)), reason: '预算卡片不得出现评价词「$word」');
      }
      // 同一条自定义预算压在 11 月：命中后按**整段周期**聚合（不是查询月与
      // 周期的交集）→ 与 12 月查询同一组数字（200 + 300 元）。
      final nov = await run('ledger.budget.query', <String, Object>{
        'month': '2026-11',
      }, messageId: 'm-nov');
      expect(nov.data!['budgetCents'], 500000);
      expect(nov.data!['spentCents'], 50000, reason: '整段周期合计，不按 11 月交集');
      expect(nov.data!['usedPermille'], 100);
      // 周期覆盖不到的月份仍如实说「还没有设置预算」（不拿别的周期凑数）。
      final outside = await run('ledger.budget.query', <String, Object>{
        'month': '2027-01',
      }, messageId: 'm-outside');
      expect(outside.card.summary, contains('还没有设置预算'));
      expect(outside.data!['budgetCents'], 0);
      expect(
        outside.data!['spentCents'],
        0,
        reason: '未设预算按所查月份（2027-01）整月聚合：夹具账目都在 11/12 月，一笔不计',
      );
      expect(outside.data!['usedPermille'], isNull, reason: '未设预算不伪装 0%');
    });

    test('CC-0270 同月两段预算倒序修改后按日期列出，支持周期键和起止日期精确查找', () async {
      for (final (start, end, amount) in [
        ('2026-11-01', '2026-11-10', 100),
        ('2026-11-11', '2026-11-20', 200),
        ('2026-11-11', '2026-11-20', 250),
        ('2026-11-01', '2026-11-10', 120),
      ]) {
        final set = await run('ledger.budget.set', {
          'periodType': 'custom',
          'periodStart': start,
          'periodEnd': end,
          'amount': amount,
        });
        expect(set.status, ToolStatus.ok);
      }
      await run('ledger.add', {
        'date': '2026-11-10',
        'category': '餐饮',
        'amount': 60,
      });
      await run('ledger.add', {
        'date': '2026-11-11',
        'category': '餐饮',
        'amount': 25,
      });
      final result = await run('ledger.budget.query', {'month': '2026-11'});
      expect(result.status, ToolStatus.ok);
      expect(result.card.rows.map((r) => r.title), [
        '2026-11-01 至 2026-11-10',
        '2026-11-11 至 2026-11-20',
      ]);
      expect(result.card.rows.map((r) => r.value), ['已用 50.0%', '已用 10.0%']);
      expect(result.data!['budgetCents'], isNull);
      final byKey = await run('ledger.budget.query', {
        'periodKey': '2026-11-11..2026-11-20',
      });
      expect(byKey.data!['budgetCents'], 25000);
      expect(byKey.data!['spentCents'], 2500);
      final byRange = await run('ledger.budget.query', {
        'periodStart': '2026-11-01',
        'periodEnd': '2026-11-10',
      });
      expect(byRange.data!['budgetCents'], 12000);
      expect(byRange.data!['spentCents'], 6000);
      final notFound = await run('ledger.budget.query', {
        'periodKey': '2026-11-05..2026-11-10',
      });
      expect(notFound.data!['budgetCents'], 0);
      final invalid = await run('ledger.budget.query', {
        'periodStart': '2026-11-10',
      });
      expect(invalid.status, ToolStatus.failed);
    });

    test('同消息两条不同自定义周期（同额）→ 都执行，不按同笔业务去重', () async {
      final first = await run('ledger.budget.set', <String, Object>{
        'amount': 1000,
        'periodType': 'custom',
        'periodStart': '2026-05-01',
        'periodEnd': '2026-05-31',
      });
      final second = await run('ledger.budget.set', <String, Object>{
        'amount': 1000,
        'periodType': 'custom',
        'periodStart': '2026-06-01',
        'periodEnd': '2026-06-30',
      });
      expect(first.status, ToolStatus.ok);
      expect(second.status, ToolStatus.ok);
      final read = await services.ledgerBudgetCommands!.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(2), reason: '两条不同周期是两笔预算');
    });

    test('预算区间重叠 → 失败卡如实说重叠并给出出路（含「待确认账单」），不落库', () async {
      final first = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      expect(first.status, ToolStatus.ok);
      final overlap = await run('ledger.budget.set', <String, Object>{
        'amount': 1000,
        'periodType': 'custom',
        'periodStart': '2026-11-20',
        'periodEnd': '2026-12-20',
      });
      expect(overlap.status, ToolStatus.failed);
      expect(overlap.card.failureReason, contains('重叠'));
      // 清空的真实后果要如实说全：订阅登记 + 待确认账单一起清（对齐设置页文案）。
      expect(overlap.card.failureReason, contains('待确认账单'));
      final read = await services.ledgerBudgetCommands!.read();
      final budgets = (read.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(1), reason: '被拒的预算不落库');
      expect((budgets.single as Map<String, dynamic>)['monthKey'], '2026-12');
    });

    test('预算数据损坏（两条区间重叠）→ 查询如实失败，不显示任一金额', () async {
      // 写侧不会落出重叠预算；手改 / 旧数据若真这样，读侧判损坏 →
      // 查询必须如实失败，不能吞掉异常返回空预算或任选一条。
      final raw = FakeRawStore()
        ..seed(StorageKeys.ledgerBudget, <String, dynamic>{
          'version': 1,
          'budgets': <dynamic>[
            <String, dynamic>{
              'monthKey': '2026-11-20..2026-12-20',
              'amountCents': 500000,
              'periodType': 'custom',
              'periodStart': '2026-11-20',
              'periodEnd': '2026-12-20',
            },
            <String, dynamic>{'monthKey': '2026-12', 'amountCents': 100000},
          ],
          'subscriptions': <dynamic>[],
          'bills': <dynamic>[],
          'updatedAt': 0,
        });
      final brokenServices = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        ledgerBudgetCommands: LedgerBudgetCommands(
          LedgerBudgetStore(rawStore: raw, queue: SerialWriteQueue()),
        ),
      );
      final brokenExecutor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      final result = await brokenExecutor.execute(
        ToolInvocation(
          toolId: 'ledger.budget.query',
          args: <String, Object>{'month': '2026-12'},
          ctx: ToolContext(
            services: brokenServices,
            today: '2026-12-09',
            now: DateTime(2026, 12, 9, 9),
            messageId: 'm-broken',
          ),
          scope: ExecutionScope.message('m-broken'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(result.card.summary, contains('读不出来'));
      expect(result.card.failureReason, contains('读不出来'));
      expect(result.card.fields, isEmpty, reason: '失败卡不显示任一预算 / 已支出金额');
      expect(result.card.failureReason, isNot(contains('5,000')));
      expect(result.card.failureReason, isNot(contains('1,000')));
    });
  });

  group('ledger.subscription.add / query', () {
    test('登记订阅 → 查询时生成当月待确认账单（扣款日 5 号已到）', () async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'monthly',
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      expect(add.status, ToolStatus.ok);
      expect(add.card.summary, contains('已登记订阅 · 视频会员'));
      final query = await run('ledger.subscription.query', <String, Object>{});
      expect(query.status, ToolStatus.ok);
      expect(query.data!['pendingBills'], 1);
      expect(await pendingBillCount(), 1);
      // 查询结果要能核对锚点（Q5：周期 + 扣款日已不足以推出扣款月份）。
      final subs = query.data!['subscriptions'] as List;
      expect(
        (subs.single as Map<String, Object>)['startMonthKey'],
        '2026-12',
        reason: '订阅查询 data 带首次扣款月',
      );
      // 用户看到的是 rows（聊天结果卡），行内 tag 也要带锚点与扣款日事实。
      final row = query.card.rows.firstWhere(
        (r) => r.payload['kind'] == 'subscription',
      );
      expect(row.tag, contains('扣款日 5 号'));
      expect(row.tag, contains('首次扣款 2026-12'));
      expect(
        row.tag,
        isNot(contains('每月 5 号')),
        reason: '扣款日不再写成「每月 N 号」（季度 / 年度会自相矛盾）',
      );
      // 查询卡的待确认账单行同样带锚点：同名同额同周期同扣款日的两张账单在这
      // 张卡上只差这一项（D1）。
      final billRow = query.card.rows.firstWhere(
        (r) => r.payload['kind'] == 'bill',
      );
      expect(
        billRow.tag,
        '2026-12-05 · 首次扣款 2026-12',
        reason: '待确认账单行与确认候选行同口径带出首次扣款月',
      );
    });

    test('重复查询 → 每月仍只一条待确认账单', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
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
        'startMonthKey': '2026-12',
        'dayOfMonth': 20,
      });
      final query = await run('ledger.subscription.query', <String, Object>{});
      expect(query.data!['pendingBills'], 0);
      expect(await pendingBillCount(), 0);
    });

    test('缺扣款日 → 追问一次；金额越界 / 周期集外 / 首次扣款月非法 → 失败', () async {
      final missingDay = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
      });
      expect(missingDay.status, ToolStatus.needsInput);
      expect(
        (missingDay.followUp! as MissingFieldFollowUp).field,
        'dayOfMonth',
      );
      final badAmount = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 0,
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      expect(badAmount.status, ToolStatus.failed);
      final badPeriod = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'daily',
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      expect(badPeriod.status, ToolStatus.failed);
      final badStartMonth = await run(
        'ledger.subscription.add',
        <String, Object>{
          'name': '视频会员',
          'amount': 25,
          'startMonthKey': '2026-13',
          'dayOfMonth': 5,
        },
      );
      expect(badStartMonth.status, ToolStatus.failed);
      // 失败一律不落库。
      final read = await services.ledgerBudgetCommands!.read();
      expect((read.data! as Map<String, dynamic>)['subscriptions'], isEmpty);
    });

    test('schema required 含首次扣款月；缺它 → 追问一次且不落库', () async {
      final spec = buildDefaultToolRegistry().byId('ledger.subscription.add')!;
      expect(
        spec.jsonSchema['required'],
        containsAll(<String>['name', 'amount', 'startMonthKey']),
      );
      expect(spec.askableFields, contains('startMonthKey'));
      final missing = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
      });
      expect(missing.status, ToolStatus.needsInput);
      expect(
        (missing.followUp! as MissingFieldFollowUp).field,
        'startMonthKey',
      );
      final read = await services.ledgerBudgetCommands!.read();
      expect((read.data! as Map<String, dynamic>)['subscriptions'], isEmpty);
    });

    test('2 月首次扣款的季度订阅：2/5/8/11 月各恰一条待确认账单', () async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '季度会员',
        'amount': 90,
        'period': 'quarterly',
        'startMonthKey': '2026-02',
        'dayOfMonth': 5,
      });
      expect(add.status, ToolStatus.ok);
      expect(add.data!['startMonthKey'], '2026-02');
      expect(
        add.card.fields.map((f) => '${f.label}${f.value}'),
        contains('首次扣款月2026-02'),
      );
      for (final month in <String>[
        '2026-01',
        '2026-02',
        '2026-05',
        '2026-08',
        '2026-11',
      ]) {
        final query = await run(
          'ledger.subscription.query',
          <String, Object>{'month': month},
          today: '$month-09',
          messageId: 'q-$month',
        );
        expect(query.status, ToolStatus.ok);
        expect(
          query.data!['pendingBills'],
          month == '2026-01' ? 0 : 1,
          reason: '$month 的待确认账单条数不对',
        );
      }
      expect(await pendingBillCount(), 4, reason: '四个扣款月各一条');
      // 重复查询同月 → 仍是一条（幂等）。
      final repeat = await run(
        'ledger.subscription.query',
        <String, Object>{'month': '2026-02'},
        today: '2026-02-09',
        messageId: 'q-2026-02-again',
      );
      expect(repeat.data!['pendingBills'], 1);
      expect(await pendingBillCountForMonth('2026-02'), 1);
      expect(await pendingBillCount(), 4);
      // 季度订阅的行文案：周期 / 扣款日 / 首次扣款月三者一致，不能说「每月」。
      final quarterRow = repeat.card.rows.firstWhere(
        (r) => r.payload['kind'] == 'subscription',
      );
      expect(quarterRow.tag, contains('每季度'));
      expect(quarterRow.tag, contains('扣款日 5 号'));
      expect(quarterRow.tag, contains('首次扣款 2026-02'));
      expect(
        quarterRow.tag,
        isNot(contains('每月')),
        reason: '季度订阅不能同时说「每月 5 号」',
      );
    });

    test('同消息两次登记：仅首次扣款月不同 → 两笔都登记，成功卡披露旧锚仍在', () async {
      Map<String, Object> argsOf(String startMonthKey) => <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'monthly',
        'startMonthKey': startMonthKey,
        'dayOfMonth': 5,
      };
      final first = await run('ledger.subscription.add', argsOf('2026-12'));
      expect(first.status, ToolStatus.ok);
      // 库里还没有同名同额同周期的订阅 → 成功卡不做多余披露。
      expect(first.data!['otherStartMonthKeys'], isEmpty);
      expect(
        first.card.disclosures.map((d) => d.text).join(' '),
        isNot(contains('已有同名同额同周期同扣款日的订阅')),
      );
      // 同一条消息里「删了重登、改成 2 月开始」的第二次登记：锚不同 = 另一笔
      // 业务，必须真的落库，不能复述第一条含旧锚的成功卡（Q5 后锚是用户输入）。
      final second = await run('ledger.subscription.add', argsOf('2027-02'));
      expect(second.status, ToolStatus.ok);
      // 改锚是合法操作，但旧锚那条会留在库里 → 成功卡如实披露，不假装只有一条。
      expect(second.data!['otherStartMonthKeys'], contains('2026-12'));
      final secondText = second.card.disclosures.map((d) => d.text).join(' ');
      expect(secondText, contains('已有同名同额同周期同扣款日的订阅'));
      expect(secondText, contains('2026-12'));
      expect(secondText, contains('删了重登'));
      final read = await services.ledgerBudgetCommands!.read();
      final subs =
          (read.data! as Map<String, dynamic>)['subscriptions'] as List;
      expect(subs, hasLength(2), reason: '锚不同 = 两笔登记，不能被去重');
      expect(
        subs.map(
          (dynamic raw) => (raw as Map<String, dynamic>)['startMonthKey'],
        ),
        containsAll(<String>['2026-12', '2027-02']),
      );
      // 完全同参数（含锚）再登记 → 仍是同一笔业务：复述，不落第三笔。
      final replay = await run('ledger.subscription.add', argsOf('2027-02'));
      expect(replay.status, ToolStatus.ok);
      final after = await services.ledgerBudgetCommands!.read();
      expect(
        (after.data! as Map<String, dynamic>)['subscriptions'] as List,
        hasLength(2),
        reason: '同锚同其余参数 = 同一笔业务，复述不重复登记',
      );
    });
  });

  group('ledger.subscription.confirm', () {
    Future<void> seedBill() async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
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
      // 入账不可逆：成功卡要带锚点，用户才能核对「记进来的是哪一条」
      // （同名同额同周期同扣款日的订阅只差锚点，C12）。
      expect(
        confirm.card.fields.map((f) => '${f.label}${f.value}'),
        contains('首次扣款月2026-12'),
      );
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

    test('订阅已删后，幂等成功卡仍展示历史首次扣款月', () async {
      await seedBill();
      final first = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(first.status, ToolStatus.ok);
      final read = await services.ledgerBudgetCommands!.read();
      final bills = (read.data! as Map<String, dynamic>)['bills'] as List;
      final bill = bills.single as Map<String, dynamic>;
      expect(bill['status'], 'confirmed');
      final billId = bill['id'] as String;
      // 删订阅只删待确认 / 已忽略账单：已确认那条留在库里，所属订阅则没了。
      final deleted = await services.ledgerBudgetCommands!.deleteSubscription(
        bill['subscriptionId'] as String,
      );
      expect(deleted.ok, isTrue);
      final again = await run('ledger.subscription.confirm', <String, Object>{
        'id': billId,
      }, messageId: 'm2');
      expect(again.status, ToolStatus.ok);
      expect(again.data!['alreadyConfirmed'], isTrue);
      final text = again.card.fields
          .map((f) => '${f.label}${f.value}')
          .join(' ');
      expect(
        text,
        contains('首次扣款月2026-12'),
      );
      expect(text, contains('金额¥25.00'));
    });

    test('CC-0273 修改订阅规则前后，旧账单扣款日和首次扣款月一致', () async {
      await seedBill();
      final commands = services.ledgerBudgetCommands!;
      final read = await commands.read();
      final data = read.data! as Map<String, dynamic>;
      final bill = (data['bills'] as List).single as Map<String, dynamic>;
      final id = bill['id'] as String;
      final before = await run('ledger.subscription.query', <String, Object>{});
      final beforeTag = before.card.rows.firstWhere((r) => (r.tag ?? '').contains('首次扣款 2026-12')).tag;
      expect(beforeTag, contains('2026-12-05'));
      final change = await commands.updateSubscription(
        bill['subscriptionId'] as String,
        startMonthKey: '2027-01',
      );
      expect(change.ok, isTrue);
      expect((change.data! as Map)['subscription']['startMonthKey'], '2027-01');
      final after = await run('ledger.subscription.query', <String, Object>{}, messageId: 'm2');
      expect(after.card.rows.map((r) => r.tag), contains(beforeTag));
      final confirmed = await run('ledger.subscription.confirm', <String, Object>{'id': id}, messageId: 'm3');
      expect(confirmed.status, ToolStatus.ok);
      expect(confirmed.card.fields.map((f) => '${f.label}${f.value}'), contains('首次扣款月2026-12'));
      expect((await services.ledger.list()).single.dateKey, '2026-12-05');
    });

    test('同内容的手工支出和订阅账单分别入账', () async {
      await seedBill();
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
      expect(await ledgerCount(), 2);
      expect(await pendingBillCount(), 0);
    });

    test('没有待确认账单 → 失败', () async {
      final confirm = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      });
      expect(confirm.status, ToolStatus.failed);
    });

    test('两条同名同额同周期同扣款日、仅首次扣款月不同 → 候选行带首次扣款月（C10）', () async {
      Map<String, Object> argsOf(String startMonthKey) => <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': startMonthKey,
        'dayOfMonth': 5,
      };
      // Q5 之后锚进业务身份 → 两条订阅合法并存，且每月各生成一张金额与
      // 扣款日都相同的待确认账单（C8 已披露的并存态）。
      await run('ledger.subscription.add', argsOf('2026-11'));
      await run('ledger.subscription.add', argsOf('2026-12'), messageId: 'm2');
      final query = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm3',
        today: '2026-12-09',
      );
      // 查询卡上的两张账单也必须能分开：同名 / 同扣款日 / 同金额，只差锚点（D1）。
      final billRows = query.card.rows
          .where((r) => r.payload['kind'] == 'bill')
          .toList();
      expect(billRows, hasLength(2));
      expect(
        billRows.map((r) => r.tag),
        containsAll(<String>[
          '2026-12-05 · 首次扣款 2026-11',
          '2026-12-05 · 首次扣款 2026-12',
        ]),
      );
      final confirm = await run(
        'ledger.subscription.confirm',
        <String, Object>{'keyword': '视频会员'},
        messageId: 'm4',
        today: '2026-12-09',
      );
      expect(confirm.status, ToolStatus.candidates);
      final rows = confirm.card.rows;
      expect(rows, hasLength(2), reason: '两条订阅在 2026-12 各一张待确认账单');
      // 名称 / 金额 / 扣款日三项字面完全一样 → 候选行必须靠首次扣款月区分，
      // 否则用户看到两行一模一样的选项、无从选择。
      expect(
        rows.map((row) => row.tag),
        containsAll(<String>[
          '2026-12-05 · 首次扣款 2026-11',
          '2026-12-05 · 首次扣款 2026-12',
        ]),
      );
      expect(
        rows.map((row) => row.tag).toSet(),
        hasLength(2),
        reason: '两行不能字面一样',
      );
    });
  });

  group('ledger.subscription.dismiss / delete', () {
    test('忽略待确认账单 → 不再出现，也不再入账', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
      final dismiss = await run('ledger.subscription.dismiss', <String, Object>{
        'keyword': '视频会员',
      });
      expect(dismiss.status, ToolStatus.ok);
      // 忽略也不可撤销：成功卡同确认入账卡口径带出锚点（C12）。
      expect(
        dismiss.card.fields.map((f) => '${f.label}${f.value}'),
        contains('首次扣款月2026-12'),
      );
      expect(await pendingBillCount(), 0);
      expect(await ledgerCount(), 0);
    });

    test('删除走确认门：未确认不删；确认后删订阅与待确认账单', () async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      await run('ledger.subscription.query', <String, Object>{});
      final pending = await run('ledger.subscription.delete', <String, Object>{
        'keyword': '视频会员',
      });
      expect(pending.status, ToolStatus.confirmPending);
      expect(await pendingBillCount(), 1);
      // 不可逆的一步：确认单问句与候选行同口径写出「周期 · 扣款日 · 首次扣款」，
      // 用户才能核对即将删的是哪一条锚（C12）。
      final pendingFollowUp = pending.followUp! as ConfirmFollowUp;
      expect(pendingFollowUp.question, contains('要删掉「视频会员」'));
      expect(pendingFollowUp.question, contains('每月 · 扣款日 5 号 · 首次扣款 2026-12'));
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
      // 删完订阅已不在库里 → 成功卡是核对「删掉的哪一条锚」的最后证据（C12）。
      expect(
        deleted.card.fields.map((f) => '${f.label}${f.value}'),
        contains('首次扣款月2026-12'),
      );
      expect(await pendingBillCount(), 0);
      final query = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm2',
      );
      expect(query.data!['count'], 0);
    });

    test('两条同名同额同周期同扣款日、仅首次扣款月不同 → 删除候选行带首次扣款月（C10）', () async {
      Map<String, Object> argsOf(String startMonthKey) => <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': startMonthKey,
        'dayOfMonth': 5,
      };
      await run('ledger.subscription.add', argsOf('2026-11'));
      await run('ledger.subscription.add', argsOf('2026-12'), messageId: 'm2');
      final pending = await run('ledger.subscription.delete', <String, Object>{
        'keyword': '视频会员',
      }, messageId: 'm3');
      expect(pending.status, ToolStatus.candidates);
      final rows = pending.card.rows;
      expect(rows, hasLength(2));
      // 名称 / 周期 / 扣款日 / 金额四项完全一样 → 删除候选若不带首次扣款月，
      // 用户是在两行同字之间选「删哪一行」，删错锚无从发现。
      expect(
        rows.map((row) => row.tag),
        containsAll(<String>[
          '每月 · 扣款日 5 号 · 首次扣款 2026-11',
          '每月 · 扣款日 5 号 · 首次扣款 2026-12',
        ]),
      );
      expect(
        rows.map((row) => row.tag).toSet(),
        hasLength(2),
        reason: '两行不能字面一样',
      );
      // 选定一行后，不可逆的确认单问句说的是「这一行」的锚，不是另一条（C12）。
      final picked = rows.firstWhere(
        (row) => (row.tag ?? '').contains('2026-11'),
      );
      final ask = await run('ledger.subscription.delete', <String, Object>{
        'id': picked.payload['id']!,
      }, messageId: 'm4');
      expect(ask.status, ToolStatus.confirmPending);
      final beforeConfirm = await services.ledgerBudgetCommands!.read();
      expect(
        (beforeConfirm.data! as Map<String, dynamic>)['subscriptions'] as List,
        hasLength(2),
        reason: '到确认门为止不删任何订阅',
      );
      final question = (ask.followUp! as ConfirmFollowUp).question;
      expect(question, contains('首次扣款 2026-11'));
      expect(
        question,
        isNot(contains('首次扣款 2026-12')),
        reason: '确认单只能指向用户选中的那一条锚',
      );
    });
  });

  group('ledger.subscription.setActive（PA-0D-gap Q4 暂停 / 恢复）', () {
    Future<String> seed() async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'startMonthKey': '2026-12',
        'dayOfMonth': 5,
      });
      expect(add.status, ToolStatus.ok);
      return add.data!['id']! as String;
    }

    Future<Map<String, dynamic>> subscriptionOf(String id) async {
      final read = await services.ledgerBudgetCommands!.read();
      final rows =
          (read.data! as Map<String, dynamic>)['subscriptions'] as List;
      return rows.cast<Map<String, dynamic>>().firstWhere(
        (Map<String, dynamic> row) => row['id'] == id,
      );
    }

    test('schema：id / active 必填，只有 active 可追问；在册且不进确认门', () {
      expect(registeredToolIds(), contains('ledger.subscription.setActive'));
      final spec = buildDefaultToolRegistry().byId(
        'ledger.subscription.setActive',
      )!;
      expect(spec.isWrite, isTrue);
      expect(spec.needsConfirm, isFalse, reason: '暂停 / 恢复可逆，不进确认门');
      expect(
        spec.jsonSchema['required'],
        containsAll(<String>['id', 'active']),
      );
      expect(spec.askableFields, contains('active'));
      expect(
        spec.askableFields,
        isNot(contains('id')),
        reason: '缺 id 按参数校验失败处理，不猜是哪一项订阅',
      );
    });

    test('暂停 → 返回状态事实字段（不触账目）；停用期间不生成新账单；恢复后恢复生成', () async {
      final id = await seed();
      final stop = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(stop.status, ToolStatus.ok);
      expect(stop.card.summary, contains('已暂停订阅'));
      expect(stop.data!['id'], id);
      expect(stop.data!['active'], isFalse);
      expect(stop.data!['previousActive'], isTrue);
      expect(stop.data!['changed'], isTrue);
      expect(
        stop.card.fields.map((f) => '${f.label}${f.value}'),
        contains('状态已暂停'),
      );
      expect((await subscriptionOf(id))['active'], isFalse);
      expect(await ledgerCount(), 0, reason: '只改启用状态，不触账目');
      final visible =
          '${stop.card.summary} '
          '${stop.card.fields.map((f) => '${f.label}${f.value}').join(' ')}';
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(visible, isNot(contains(word)), reason: '暂停卡片不得出现评价词「$word」');
      }

      // 暂停期间查询（扣款日已到）→ 不生成待确认账单。
      final paused = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm2',
      );
      expect(paused.data!['pendingBills'], 0);
      expect(await pendingBillCount(), 0);

      // 恢复 → 再查询恢复生成。
      final resume = await run(
        'ledger.subscription.setActive',
        <String, Object>{'id': id, 'active': true},
        messageId: 'm3',
      );
      expect(resume.status, ToolStatus.ok);
      expect(resume.card.summary, contains('已恢复订阅'));
      expect(resume.data!['active'], isTrue);
      expect(resume.data!['previousActive'], isFalse);
      expect(resume.data!['changed'], isTrue);
      final back = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm4',
      );
      expect(back.data!['pendingBills'], 1);
      expect(await pendingBillCount(), 1);
    });

    test('缺 active → 追问一次且不改状态；缺 id / 空 id → 失败', () async {
      final id = await seed();
      final missingActive = await run(
        'ledger.subscription.setActive',
        <String, Object>{'id': id},
      );
      expect(missingActive.status, ToolStatus.needsInput);
      expect((missingActive.followUp! as MissingFieldFollowUp).field, 'active');
      expect((await subscriptionOf(id))['active'], isTrue, reason: '未补答不改状态');

      final missingId = await run(
        'ledger.subscription.setActive',
        <String, Object>{'active': false},
      );
      expect(missingId.status, ToolStatus.failed);
      final emptyId = await run(
        'ledger.subscription.setActive',
        <String, Object>{'id': '  ', 'active': false},
      );
      expect(emptyId.status, ToolStatus.failed);
      expect((await subscriptionOf(id))['active'], isTrue);
    });

    test('id 不存在 → 失败（不伪造成功）', () async {
      final missing = await run(
        'ledger.subscription.setActive',
        <String, Object>{'id': 'sub_not_exist', 'active': false},
      );
      expect(missing.status, ToolStatus.failed);
      expect(missing.card.failureReason, contains('没找到'));
    });

    test('同订阅同 active 换一条消息再设置 → 如实说「已经是」，不改状态', () async {
      final id = await seed();
      final first = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      }, messageId: 'm-a');
      expect(first.data!['changed'], isTrue);
      final again = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      }, messageId: 'm-b');
      expect(again.status, ToolStatus.ok);
      expect(again.data!['changed'], isFalse);
      expect(again.data!['previousActive'], isFalse);
      expect(again.card.summary, contains('已经是暂停状态'));
      expect(
        again.card.disclosures.map((d) => d.text),
        contains('这项订阅本来就是目标状态，这次没有改动。'),
      );
      expect((await subscriptionOf(id))['active'], isFalse);
    });

    test('暂停只停新生成：暂停前已生成的待确认账单仍可确认入账', () async {
      final id = await seed();
      // 先查询生成当月待确认账单，再暂停。
      final before = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm-q1',
      );
      expect(before.data!['pendingBills'], 1);
      await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      }, messageId: 'm-stop');
      final confirm = await run('ledger.subscription.confirm', <String, Object>{
        'keyword': '视频会员',
      }, messageId: 'm-confirm');
      expect(confirm.status, ToolStatus.ok, reason: '暂停不停已有待确认账单的确认');
      expect(await ledgerCount(), 1);
      expect(await pendingBillCount(), 0);
    });

    test('业务身份键含 active：同订阅同 active = 复述；同消息先停后启两步都执行', () async {
      final id = await seed();
      final spec = buildDefaultToolRegistry().byId(
        'ledger.subscription.setActive',
      )!;
      expect(
        spec.businessKey(<String, Object>{'id': id, 'active': false}),
        isNot(spec.businessKey(<String, Object>{'id': id, 'active': true})),
        reason: '同 id 异 active 是两次不同设置',
      );
      expect(
        spec.isSameBusiness(
          <String, Object>{'id': id, 'active': false},
          <String, Object>{'id': id, 'active': false},
        ),
        isTrue,
      );
      expect(
        spec.isSameBusiness(
          <String, Object>{'id': id, 'active': false},
          <String, Object>{'id': id, 'active': true},
        ),
        isFalse,
        reason: '键里没有 active 时，同消息「先停用再恢复」会被误判同笔业务',
      );

      // 同一条消息：先停用。
      final stop = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(stop.status, ToolStatus.ok);
      // 同一条消息、同 active 再来一次 → 复述既有结果，不重复执行。
      final again = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(again.status, ToolStatus.ok);
      expect(
        again.card.disclosures.map((d) => d.text),
        contains(kReplayDisclosure),
      );
      expect(
        executor.ledger.recordsOf(
          ExecutionScope.message('m1'),
          'ledger.subscription.setActive',
        ),
        hasLength(1),
        reason: '同 active 重复设置不产生第二条执行记录',
      );

      // 同一条消息里再恢复 → 两步都执行（不被订阅身份去重）。
      final resume = await run(
        'ledger.subscription.setActive',
        <String, Object>{'id': id, 'active': true},
      );
      expect(resume.status, ToolStatus.ok);
      expect(resume.card.summary, contains('已恢复订阅'));
      expect(
        resume.card.disclosures.map((d) => d.text),
        isNot(contains(kReplayDisclosure)),
      );
      expect(
        executor.ledger.recordsOf(
          ExecutionScope.message('m1'),
          'ledger.subscription.setActive',
        ),
        hasLength(2),
        reason: '先停后启两步都执行',
      );
      expect((await subscriptionOf(id))['active'], isTrue);
    });
  });
}
