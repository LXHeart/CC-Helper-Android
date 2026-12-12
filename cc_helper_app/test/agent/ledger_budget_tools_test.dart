// ============================================================================
// test/agent/ledger_budget_tools_test.dart —— P1-3 工具族
// ----------------------------------------------------------------------------
// · budget.set / query：设预算、已用百分比（整数千分比）、未设预算如实说、
//   超 100% 只呈现数字、不给消费评价（文案钉住无评价词）；
//   Q1：periodType 显式 month 行为不变、custom 缺起止追问一次、自定义周期
//   查询按区间聚合已用（区间外 / 收入不计）、businessKey 含周期不去重；
// · subscription.add / query：登记、查询时按需生成当月待确认账单（每月只
//   一条；扣款日未到不生成）；
// · subscription.confirm：确认入账（账目落库 + 账单确认）、重复确认幂等
//   （不记第二笔）、指纹找回（账目已落、账单确认没落时重试复用）；
// · subscription.dismiss / delete：忽略、删除确认门（未确认不删）；
// · subscription.setActive（Q4）：停用 / 恢复——幂等键含 active（同 id 同
//   active = 复述既有结果；同消息先停后启两步都执行）、缺 active 追问一次、
//   缺 id 失败、停用后不生成新账单（已生成保留）、恢复后恢复生成、
//   返回值只有状态事实无评价词。
//
// 内存路径用 `buildDefaultToolServices`（与 schedule_tools_test 同型）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_budget_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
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

  ToolContext ctx({
    String? confirmationId,
    String messageId = 'm1',
    String today = '2026-12-09',
  }) => ToolContext(
    services: services,
    today: today,
    now: DateTime(2026, 12, 9, 9),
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

  Future<List<Map<String, dynamic>>> readSubscriptions() async {
    final outcome = await services.ledgerBudgetCommands!.read();
    final subs =
        (outcome.data! as Map<String, dynamic>)['subscriptions']
            as List<dynamic>;
    return subs.cast<Map<String, dynamic>>();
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

    test('Q1 schema：periodType / periodStart / periodEnd 进 properties；起止进 askable', () {
      const tool = LedgerBudgetSetTool();
      final properties = tool.jsonSchema['properties']! as Map<String, Object>;
      expect(
        properties.keys,
        containsAll(<String>['periodType', 'periodStart', 'periodEnd']),
      );
      expect(
        (properties['periodType']! as Map<String, Object>)['description'],
        contains('自然月'),
      );
      expect(
        tool.askableFields,
        containsAll(<String>['periodStart', 'periodEnd']),
      );
    });

    test('Q1 显式 periodType month → 行为与现状一致（落库自然月周期）', () async {
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
        'periodType': 'month',
      });
      expect(set.status, ToolStatus.ok);
      expect(set.card.summary, contains('已设置 2026-12 预算'));
      final outcome = await services.ledgerBudgetCommands!.read();
      final budget =
          ((outcome.data! as Map<String, dynamic>)['budgets'] as List).single
              as Map<String, dynamic>;
      expect(budget['monthKey'], '2026-12');
      expect(budget['periodType'], 'month');
    });

    test('Q1 custom 缺起止 → 追问一次（先缺哪项先问哪项）且不落库', () async {
      final missingBoth = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
      });
      expect(missingBoth.status, ToolStatus.needsInput);
      final followUpBoth = missingBoth.followUp! as MissingFieldFollowUp;
      expect(followUpBoth.field, 'periodStart');
      final missingEnd = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-11-25',
      });
      expect(missingEnd.status, ToolStatus.needsInput);
      final followUpEnd = missingEnd.followUp! as MissingFieldFollowUp;
      expect(followUpEnd.field, 'periodEnd');
      final outcome = await services.ledgerBudgetCommands!.read();
      expect(
        (outcome.data! as Map<String, dynamic>)['budgets'],
        isEmpty,
        reason: '追问不落库、不猜起止',
      );
    });

    test('Q1 custom 起止假日期 / 倒置 / periodType 集外 → 失败不落库', () async {
      final badDate = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-02-30',
        'periodEnd': '2026-03-05',
      });
      expect(badDate.status, ToolStatus.failed);
      final reversed = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-12-25',
        'periodEnd': '2026-11-25',
      });
      expect(reversed.status, ToolStatus.failed);
      final badType = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'week',
        'month': '2026-12',
      });
      expect(badType.status, ToolStatus.failed);
      final outcome = await services.ledgerBudgetCommands!.read();
      expect((outcome.data! as Map<String, dynamic>)['budgets'], isEmpty);
    });

    test('Q1 给了起止而 periodType 不是 custom → 追问一次周期类型，不静默丢弃', () async {
      // periodType 缺省（会落到自然月）：起止是显式输入，不得静默忽略。
      final implicit = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodStart': '2026-11-25',
        'periodEnd': '2026-12-24',
      });
      expect(implicit.status, ToolStatus.needsInput);
      expect(
        (implicit.followUp! as MissingFieldFollowUp).field,
        'periodType',
        reason: '追问周期类型，而不是按自然月悄悄设上',
      );
      // 显式 periodType: month + 起止 → 同因追问（输入自相矛盾，不猜）。
      final explicitMonth = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'month',
        'periodStart': '2026-11-25',
        'periodEnd': '2026-12-24',
      });
      expect(explicitMonth.status, ToolStatus.needsInput);
      expect(
        (explicitMonth.followUp! as MissingFieldFollowUp).field,
        'periodType',
      );
      // 纯自然月（无起止）不受影响：照常成功（现行为不变）。
      final plainMonth = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'month': '2026-12',
      });
      expect(plainMonth.status, ToolStatus.ok);
      final outcome = await services.ledgerBudgetCommands!.read();
      final budgets =
          (outcome.data! as Map<String, dynamic>)['budgets'] as List;
      expect(
        budgets,
        hasLength(1),
        reason: '两次追问都没落库，只有纯自然月那条设上',
      );
      expect(
        (budgets.single as Map<String, dynamic>)['monthKey'],
        '2026-12',
      );
    });

    test('Q1 自定义周期：查询按区间聚合已用（区间外 / 收入不计），文案仍只有事实无评价词；store 读侧收回不判损坏', () async {
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-11-25',
        'periodEnd': '2026-12-24',
      });
      expect(set.status, ToolStatus.ok);
      expect(set.card.summary, contains('2026-11-25..2026-12-24'));
      // 区间内支出两笔（3000 + 1000 = 4000）；区间外一笔（12-25 晚于
      // 周期结束 12-24）；区间内收入一笔（不计入已用）。
      await run('ledger.add', <String, Object>{
        'amount': 3000,
        'category': '餐饮',
        'date': '2026-12-01',
      });
      await run('ledger.add', <String, Object>{
        'amount': 1000,
        'category': '餐饮',
        'date': '2026-12-10',
      });
      await run('ledger.add', <String, Object>{
        'amount': 2000,
        'category': '餐饮',
        'date': '2026-12-25',
      });
      await run('ledger.add', <String, Object>{
        'amount': 9999,
        'category': '工资',
        'date': '2026-12-05',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.status, ToolStatus.ok);
      // 4000 / 5000 → 800‰ = 80.0%（若按自然月聚合会是 6000 / 5000 =
      // 120.0%——本断言同时钉住「已用 = 周期区间内支出」而非按月）。
      expect(query.card.summary, contains('已用 80.0%'));
      expect(query.data!['spentCents'], 400000);
      expect(query.data!['periodKey'], '2026-11-25..2026-12-24');
      final labels =
          query.card.fields.map((f) => f.label).join(' ');
      expect(labels, contains('预算'));
      expect(labels, contains('已支出'));
      expect(labels, contains('已用'));
      final visible =
          '${query.card.summary} '
          '${query.card.fields.map((f) => '${f.label}${f.value}').join(' ')}';
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(visible, isNot(contains(word)), reason: '自定义周期查询不得出现评价词「$word」');
      }
      // store 读侧收回自定义周期键（不判损坏；read 失败会在上一行抛）。
      final outcome = await services.ledgerBudgetCommands!.read();
      final budget =
          ((outcome.data! as Map<String, dynamic>)['budgets'] as List).single
              as Map<String, dynamic>;
      expect(budget['monthKey'], '2026-11-25..2026-12-24');
      expect(budget['periodType'], 'custom');
      expect(budget['periodStart'], '2026-11-25');
      expect(budget['periodEnd'], '2026-12-24');
    });

    test('Q1 跨 3 个月的自定义周期：已用 = 区间内逐月支出合计（逐月循环多月迭代）', () async {
      final set = await run('ledger.budget.set', <String, Object>{
        'amount': 5000,
        'periodType': 'custom',
        'periodStart': '2026-10-01',
        'periodEnd': '2026-12-31',
      });
      expect(set.status, ToolStatus.ok);
      // 区间覆盖 2026-10 / 11 / 12 三个月，每月各一笔支出：
      // 1000 + 2000 + 500 = 3500。
      await run('ledger.add', <String, Object>{
        'amount': 1000,
        'category': '餐饮',
        'date': '2026-10-15',
      });
      await run('ledger.add', <String, Object>{
        'amount': 2000,
        'category': '餐饮',
        'date': '2026-11-20',
      });
      await run('ledger.add', <String, Object>{
        'amount': 500,
        'category': '餐饮',
        'date': '2026-12-05',
      });
      // 区间外不计：起点前（9 月）一笔、区间内收入一笔（结束后月份不在
      // 覆盖月列表里，天然不取——未来日期账目 ledger.add 本就拒绝）。
      await run('ledger.add', <String, Object>{
        'amount': 8000,
        'category': '餐饮',
        'date': '2026-09-30',
      });
      await run('ledger.add', <String, Object>{
        'amount': 32000,
        'category': '工资',
        'date': '2026-11-10',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-11',
      });
      expect(query.status, ToolStatus.ok);
      expect(query.data!['periodKey'], '2026-10-01..2026-12-31');
      expect(
        query.data!['spentCents'],
        350000,
        reason: '已用 = 3 个月内逐月支出合计（1000+2000+500），'
            '不是只看查询月、也不计区间外与收入',
      );
      expect(query.card.summary, contains('已用 70.0%'), reason: '3500 / 5000');
    });

    test('Q1 读侧兜底：上限外的历史超长周期键 → 按查询月降级聚合，不做万级逐月展开', () async {
      // 绕过命令层跨度上限（该键在本用例只验证读侧兼容），直接经 store
      // 写入一条历史超长周期——store 读侧按格式校验，键合法即收回不判损坏。
      await services.ledgerBudgetCommands!.store.mutate((
        budgets,
        subscriptions,
        bills,
      ) {
        return (
          budgets: <MonthlyBudget>[
            MonthlyBudget(
              monthKey: '1000-01-01..9999-12-31',
              amountCents: 500000,
              periodType: 'custom',
              periodStart: '1000-01-01',
              periodEnd: '9999-12-31',
            ),
          ],
          subscriptions: subscriptions,
          bills: bills,
        );
      });
      await run('ledger.add', <String, Object>{
        'amount': 3000,
        'category': '餐饮',
        'date': '2026-12-01',
      });
      final query = await run('ledger.budget.query', <String, Object>{
        'month': '2026-12',
      });
      expect(query.status, ToolStatus.ok, reason: '超长键如实命中预算，不卡死');
      expect(query.data!['periodKey'], '1000-01-01..9999-12-31');
      expect(
        query.data!['spentCents'],
        300000,
        reason: '降级 = 按查询月（2026-12）聚合：当月一笔 3000 元；'
            '不是展开 10.8 万个月逐月拉取',
      );
    });

    test('Q1 businessKey 含周期：同周期同额重复 = 幂等复述；同额不同周期 = 两次都执行', () async {
      final first = await run(
        'ledger.budget.set',
        <String, Object>{
          'amount': 5000,
          'periodType': 'custom',
          'periodStart': '2026-11-25',
          'periodEnd': '2026-12-24',
        },
        messageId: 'm1',
      );
      final replay = await run(
        'ledger.budget.set',
        <String, Object>{
          'amount': 5000,
          'periodType': 'custom',
          'periodStart': '2026-11-25',
          'periodEnd': '2026-12-24',
        },
        messageId: 'm1',
      );
      expect(first.status, ToolStatus.ok);
      expect(replay.status, ToolStatus.ok);
      // 可区分观测（评审 T3）：覆盖语义下「复述既有结果」与「同参数重执行」
      // 的落库结果完全相同，只有复述卡上的披露行能区分两条路径——去重
      // 失效改成真执行的话，这里是全新成功卡、不含该披露。
      expect(
        replay.card.disclosures.map((d) => d.text),
        contains(kReplayDisclosure),
        reason: '同参数命中 → 复述首次执行的既有结果，不是静默重跑一遍',
      );
      // 覆写存在性钉子：原始参数不同（多带一个对本工具无生效的 month）但
      // 业务身份相同（同额同周期）→ 默认 fingerprint(args) 会判成不同键而
      // 重执行；覆写的 businessKey（规范化 cents + 周期）+ isSameBusiness
      // 命中 → 复述既有结果。删掉覆写本断言即红。
      final loose = await run(
        'ledger.budget.set',
        <String, Object>{
          'amount': 5000,
          'periodType': 'custom',
          'periodStart': '2026-11-25',
          'periodEnd': '2026-12-24',
          'month': '2026-12',
        },
        messageId: 'm1',
      );
      expect(loose.status, ToolStatus.ok);
      expect(
        loose.card.disclosures.map((d) => d.text),
        contains(kDuplicateWriteDisclosure),
        reason: 'businessKey/isSameBusiness 按业务身份（金额+周期）判同笔业务，'
            '原始参数措辞不同也复述，不重复执行',
      );
      final other = await run(
        'ledger.budget.set',
        <String, Object>{
          'amount': 5000,
          'periodType': 'custom',
          'periodStart': '2027-01-25',
          'periodEnd': '2027-02-24',
        },
        messageId: 'm1',
      );
      expect(
        other.status,
        ToolStatus.ok,
        reason: '同额但周期不同 = 两次不同设置，键含周期不去重',
      );
      expect(
        other.card.disclosures.map((d) => d.text),
        isNot(contains(kDuplicateWriteDisclosure)),
        reason: '不同周期是真执行的新设置，不是复述',
      );
      final outcome = await services.ledgerBudgetCommands!.read();
      final budgets =
          (outcome.data! as Map<String, dynamic>)['budgets'] as List;
      expect(budgets, hasLength(2), reason: '两次复述不落库，只有两条真设置');
    });
  });

  group('ledger.subscription.add / query', () {
    test('登记订阅 → 查询时生成当月待确认账单（扣款日 5 号已到）', () async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'monthly',
        'dayOfMonth': 5,
        'startMonthKey': '2026-12',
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
        'startMonthKey': '2026-12',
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
        'startMonthKey': '2026-12',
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

    test('Q5 schema：startMonthKey 进 properties / required / askable', () {
      const tool = LedgerSubscriptionAddTool();
      final properties = tool.jsonSchema['properties']! as Map<String, Object>;
      expect(properties.keys, contains('startMonthKey'));
      expect(
        (properties['startMonthKey']! as Map<String, Object>)['description'],
        contains('首次扣款月'),
      );
      final required = (tool.jsonSchema['required']! as List<Object>).cast<String>();
      expect(required, contains('startMonthKey'));
      expect(tool.askableFields, contains('startMonthKey'));
    });

    test('Q5 缺首次扣款月 → 追问一次且不落库（不再取登记月兜底）；非法格式 → 失败不落库', () async {
      final missing = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'quarterly',
        'dayOfMonth': 10,
      });
      expect(missing.status, ToolStatus.needsInput);
      final followUp = missing.followUp! as MissingFieldFollowUp;
      expect(followUp.field, 'startMonthKey');
      final bad = await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'period': 'quarterly',
        'dayOfMonth': 10,
        'startMonthKey': '2026-13',
      });
      expect(bad.status, ToolStatus.failed);
      final outcome = await services.ledgerBudgetCommands!.read();
      expect(
        (outcome.data! as Map<String, dynamic>)['subscriptions'],
        isEmpty,
        reason: '追问 / 非法格式都不落库',
      );
    });

    test('Q5 对话流程：2 月首次扣款的季度订阅 → 2/5/8/11 月各生成恰一条账单', () async {
      final add = await run('ledger.subscription.add', <String, Object>{
        'name': '季度会员',
        'amount': 90,
        'period': 'quarterly',
        'dayOfMonth': 10,
        'startMonthKey': '2027-02',
      });
      expect(add.status, ToolStatus.ok);
      for (final month in <String>['2027-02', '2027-05', '2027-08', '2027-11']) {
        final query = await run(
          'ledger.subscription.query',
          <String, Object>{},
          messageId: 'q_$month',
          today: '$month-11',
        );
        expect(query.status, ToolStatus.ok);
        expect(
          query.data!['pendingBills'],
          1,
          reason: '$month 是扣款月，当月待确认应恰一条',
        );
      }
      final mar = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'q_2027-03',
        today: '2027-03-11',
      );
      expect(
        mar.data!['pendingBills'],
        0,
        reason: '2027-03 不是 2 月锚季度订阅的扣款月',
      );
      final outcome = await services.ledgerBudgetCommands!.read();
      final bills = (outcome.data! as Map<String, dynamic>)['bills'] as List;
      expect(bills, hasLength(4));
      final months = bills
          .map((dynamic b) => (b as Map<String, dynamic>)['monthKey'] as String)
          .toSet();
      expect(months, <String>{'2027-02', '2027-05', '2027-08', '2027-11'});
    });
  });

  group('ledger.subscription.confirm', () {
    Future<void> seedBill() async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
        'startMonthKey': '2026-12',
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
        'startMonthKey': '2026-12',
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
        'startMonthKey': '2026-12',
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

  group('ledger.subscription.setActive', () {
    // 登记一项本月扣款日已到的订阅（今日 2026-12-09，扣款日 5 号），返回 id。
    Future<String> seedSubscription() async {
      await run('ledger.subscription.add', <String, Object>{
        'name': '视频会员',
        'amount': 25,
        'dayOfMonth': 5,
        'startMonthKey': '2026-12',
      });
      final subs = await readSubscriptions();
      return subs.single['id']! as String;
    }

    test('停用 / 恢复成功 → 返回订阅新状态事实字段（id、名称、状态）', () async {
      final id = await seedSubscription();
      final pause = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(pause.status, ToolStatus.ok);
      expect(pause.data!['id'], id);
      expect(pause.data!['active'], isFalse);
      expect(pause.data!['changed'], isTrue);
      expect(pause.card.summary, contains('已停用订阅 · 视频会员'));
      expect(
        pause.card.fields.singleWhere((f) => f.label == '状态').value,
        '已暂停',
      );
      final resume = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': true,
      }, messageId: 'm2');
      expect(resume.status, ToolStatus.ok);
      expect(resume.data!['active'], isTrue);
      expect(resume.card.summary, contains('已恢复订阅 · 视频会员'));
      expect(
        resume.card.fields.singleWhere((f) => f.label == '状态').value,
        '启用中',
      );
      final subs = await readSubscriptions();
      expect(subs, hasLength(1));
      expect(subs.single['active'], isTrue);
    });

    test('缺 id → 失败（required 且不可追问）；id 不认识 → 失败且不改状态', () async {
      await seedSubscription();
      final missing = await run('ledger.subscription.setActive', <String,
          Object>{'active': false});
      expect(missing.status, ToolStatus.failed);
      expect(missing.card.failureReason, contains('缺少「id」'));
      final unknown = await run('ledger.subscription.setActive', <String,
          Object>{'id': 'sub_nope', 'active': false});
      expect(unknown.status, ToolStatus.failed);
      final subs = await readSubscriptions();
      expect(subs, hasLength(1));
      expect(subs.single['active'], isTrue, reason: '缺 id / id 不认识都不改状态');
    });

    test('缺 active → 追问一次（停用还是恢复），不猜、不改状态', () async {
      final id = await seedSubscription();
      final ask = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
      });
      expect(ask.status, ToolStatus.needsInput);
      final followUp = ask.followUp! as MissingFieldFollowUp;
      expect(followUp.field, 'active');
      expect(followUp.question, contains('停用还是恢复'));
      final subs = await readSubscriptions();
      expect(subs.single['id'], id);
      expect(subs.single['active'], isTrue, reason: '追问不改状态');
    });

    test('停用后查询不生成待确认账单；恢复后恢复生成（对齐 store 层「暂停的订阅不生成新账单」）', () async {
      final id = await seedSubscription();
      final pause = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(pause.status, ToolStatus.ok);
      final paused = await run('ledger.subscription.query', <String, Object>{});
      expect(paused.data!['pendingBills'], 0, reason: '停用期间扣款日已到也不生成');
      expect(await pendingBillCount(), 0);
      final resume = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': true,
      }, messageId: 'm2');
      expect(resume.status, ToolStatus.ok);
      final resumed = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm3',
      );
      expect(resumed.data!['pendingBills'], 1, reason: '恢复后到扣款日重新生成');
      expect(await pendingBillCount(), 1);
    });

    test('已生成的待确认账单不受暂停影响（保留、不清、不重复生成）', () async {
      final id = await seedSubscription();
      await run('ledger.subscription.query', <String, Object>{});
      expect(await pendingBillCount(), 1);
      final pause = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(pause.status, ToolStatus.ok);
      final after = await run(
        'ledger.subscription.query',
        <String, Object>{},
        messageId: 'm2',
      );
      expect(after.data!['pendingBills'], 1, reason: '已生成的账单保留');
      expect(await pendingBillCount(), 1, reason: '暂停不清账单、也不重复生成');
      final outcome = await services.ledgerBudgetCommands!.read();
      expect(
        (outcome.data! as Map<String, dynamic>)['bills'] as List,
        hasLength(1),
      );
    });

    test('幂等：同订阅同 active 重复 setActive = 复述既有结果，不重复执行', () async {
      final id = await seedSubscription();
      final first = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      }, messageId: 'm1');
      expect(first.status, ToolStatus.ok);
      expect(first.data!['changed'], isTrue);
      final replay = await run('ledger.subscription.setActive', <String,
          Object>{'id': id, 'active': false}, messageId: 'm1');
      expect(replay.status, ToolStatus.ok);
      expect(
        replay.data!['changed'],
        isTrue,
        reason: '同键命中 → 复述首次执行的既有结果；若是再次执行会是 changed=false',
      );
      final subs = await readSubscriptions();
      expect(subs, hasLength(1), reason: '不产生第二条记录');
      expect(subs.single['active'], isFalse);
    });

    test('同一条消息先停用再恢复 → 两步都执行（键含 active，不被同订阅身份去重）', () async {
      final id = await seedSubscription();
      final pause = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      }, messageId: 'm1');
      expect(pause.status, ToolStatus.ok);
      final resume = await run('ledger.subscription.setActive', <String,
          Object>{'id': id, 'active': true}, messageId: 'm1');
      expect(
        resume.status,
        ToolStatus.ok,
        reason: '同 id 异 active 是两次不同设置，不按同订阅身份去重',
      );
      expect(resume.data!['active'], isTrue);
      expect(
        resume.data!['changed'],
        isTrue,
        reason: '恢复是真执行（先停后启两步都落库），不是复述停用那步',
      );
      final subs = await readSubscriptions();
      expect(subs.single['active'], isTrue, reason: '最终状态 = 恢复');
    });

    test('返回值无评价文案（状态事实卡，不含消费评价词）', () async {
      final id = await seedSubscription();
      final pause = await run('ledger.subscription.setActive', <String, Object>{
        'id': id,
        'active': false,
      });
      expect(pause.status, ToolStatus.ok);
      final visible =
          '${pause.card.summary} '
          '${pause.card.fields.map((f) => '${f.label}${f.value}').join(' ')} '
          '${pause.card.disclosures.map((d) => d.text).join(' ')}';
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(visible, isNot(contains(word)), reason: 'setActive 不得出现评价词「$word」');
      }
    });
  });
}
