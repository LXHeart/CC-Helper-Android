// ============================================================================
// test/agent/ledger_tools_amount_test.dart —— 记账金额解析与同笔生意判据回归
// ----------------------------------------------------------------------------
// 【覆盖】
//   · B02-3 / C02-4：add/update 共用「文本/数值 → 整数分」解析（复用
//     core_logic ledgerParseAmount，全程整数运算）—— 1.15 / 19.99 / 0.29
//     这类合法两位小数不再被浮点误判拒绝（与数据中心表单 1e-9 容差同效）；
//     超两位小数（0.123）与越界拒绝；update 侧不再静默取整；
//   · B02-1 / C01-2：「同一笔生意」判据含解析后分类 + 收支方向 + 备注
//     （AD-017：同句同额两笔逐笔落库，旧 TOOL-AC-06「多笔只取第一笔」已推翻）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」。
const String kToday = '2026-11-22';

void main() {
  late InMemoryLedgerRepository repo;
  late ToolExecutor executor;

  setUp(() {
    repo = InMemoryLedgerRepository();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx() => ToolContext(
    services: ToolServices(
      ledger: repo,
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    ),
    today: kToday,
    now: DateTime(2026, 11, 22, 9),
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String scope = 'la',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(),
      scope: ExecutionScope.message(scope),
    ),
  );

  group('B02-3/C02-4 · add 金额共用解析（整数分，不再浮点误判）', () {
    test('1.15 → 115 分，落库成功（旧实现 1.15×100=114.99… 被误拒）', () async {
      final result = await run('ledger.add', <String, Object>{
        'amount': 1.15,
        'category': '餐饮',
        'date': kToday,
      }, scope: 'la-1');
      expect(result.status, ToolStatus.ok);
      expect(
        result.card.fields.firstWhere((f) => f.label == '金额').value,
        '¥1.15',
      );
      final records = await repo.list();
      expect(records.single.amountCents, 115);
    });

    test('19.99 → 1999 分，落库成功', () async {
      final result = await run('ledger.add', <String, Object>{
        'amount': 19.99,
        'category': '餐饮',
        'date': kToday,
      }, scope: 'la-2');
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.amountCents, 1999);
    });

    test('0.29 → 29 分，落库成功（0.29×100=28.99… 浮点陷阱）', () async {
      final result = await run('ledger.add', <String, Object>{
        'amount': 0.29,
        'category': '餐饮',
        'date': kToday,
      }, scope: 'la-2b');
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.amountCents, 29);
    });

    test('0.123（超两位小数）→ 拒绝，不落库', () async {
      final result = await run('ledger.add', <String, Object>{
        'amount': 0.123,
        'category': '餐饮',
        'date': kToday,
      }, scope: 'la-3');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('最多两位小数'));
      expect(await repo.list(), isEmpty);
    });

    test('越界（0 / -5 / 10000000）→ 拒绝并说明区间', () async {
      for (final amount in <Object>[0, -5, 10000000]) {
        final result = await run('ledger.add', <String, Object>{
          'amount': amount,
          'category': '餐饮',
          'date': kToday,
        }, scope: 'la-4-$amount');
        expect(result.status, ToolStatus.failed, reason: 'amount=$amount');
        expect(
          result.card.failureReason,
          contains('0.01 到 9,999,999.99'),
          reason: 'amount=$amount',
        );
      }
      expect(await repo.list(), isEmpty);
    });
  });

  group('B02-3/C02-4 · update 金额同源解析（不再静默取整）', () {
    Future<InMemoryLedgerRepository> seedOne() async {
      await repo.add(
        const LedgerRecord(
          id: 'L1',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: kToday,
        ),
      );
      return repo;
    }

    test('update 0.123 → 拒绝（旧实现静默取整成 0.12）', () async {
      await seedOne();
      final result = await run('ledger.update', <String, Object>{
        'id': 'L1',
        'amount': 0.123,
      }, scope: 'la-5');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('最多两位小数'));
      expect((await repo.list()).single.amountCents, 3500, reason: '原值不动');
    });

    test('update 1.15 → 115 分（与 add 同一口径，两位小数不再误拒）', () async {
      await seedOne();
      final result = await run('ledger.update', <String, Object>{
        'id': 'L1',
        'amount': 1.15,
      }, scope: 'la-6');
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.amountCents, 115);
    });
  });

  group('B02-1/C01-2 · 同一笔生意判据（解析后分类+方向+备注）', () {
    test('同句同额同分类同备注的重试 → 仍只落一条（消解双写，判据不放宽）', () async {
      final args = <String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'date': kToday,
      };
      await run('ledger.add', args, scope: 'lb-1');
      final second = await run('ledger.add', args, scope: 'lb-1');
      expect(second.status, ToolStatus.ok);
      expect(await repo.list(), hasLength(1));
      // ⚠️ 参数完全相同 → businessKey 等价 → 执行器**第①步**（精确命中消息级
      //    已执行标记）先命中，走 TOOL-AC-21 的通用幂等复述文案（kReplayDisclosure）；
      //    第②步「同一笔生意」的专属文案（kDuplicateWriteDisclosure「已经记过
      //    一笔」）只用于 businessKey 不同但业务同一的兜底（如一方缺 date）。
      expect(
        second.card.disclosures.map((d) => d.text).join(),
        contains('没有重复落库'),
      );
    });

    test('规则路径与 LLM 路径对同一笔账措辞不同（餐饮/food）→ 仍复述不重复', () async {
      await run('ledger.add', <String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'direction': 'out',
        'date': kToday,
      }, scope: 'lb-2');
      final llm = await run('ledger.add', <String, Object>{
        'amount': 35.0,
        'category': 'food',
        'direction': 'out',
        'date': kToday,
      }, scope: 'lb-2');
      expect(llm.status, ToolStatus.ok);
      expect(await repo.list(), hasLength(1), reason: '解析后同为 food → 同一笔生意');
    });

    test('同句同额不同分类 → 两笔均落库（AD-017 逐笔落库）', () async {
      await run('ledger.add', <String, Object>{
        'amount': 20.0,
        'category': '餐饮',
        'date': kToday,
      }, scope: 'lb-3');
      await run('ledger.add', <String, Object>{
        'amount': 20.0,
        'category': '交通',
        'date': kToday,
      }, scope: 'lb-3');
      expect(await repo.list(), hasLength(2));
    });

    test('同句同额不同方向（支出 500 / 收入 500）→ 两笔均落库', () async {
      await run('ledger.add', <String, Object>{
        'amount': 500.0,
        'category': '餐饮',
        'direction': 'out',
        'date': kToday,
      }, scope: 'lb-4');
      await run('ledger.add', <String, Object>{
        'amount': 500.0,
        'category': '工资',
        'direction': 'income',
        'date': kToday,
      }, scope: 'lb-4');
      expect(await repo.list(), hasLength(2));
    });

    test('isSameBusiness 单元：分类/方向/备注逐项参与判定', () {
      const tool = LedgerAddTool();
      final base = <String, Object>{
        'amount': 20.0,
        'category': '餐饮',
        'date': kToday,
      };
      // 同一笔（措辞不同：餐饮 / food）。
      expect(
        tool.isSameBusiness(base, <String, Object>{
          'amount': 20.0,
          'category': 'food',
          'date': kToday,
        }),
        isTrue,
      );
      // 分类不同。
      expect(
        tool.isSameBusiness(base, <String, Object>{...base, 'category': '交通'}),
        isFalse,
      );
      // 方向不同（同额 20，餐饮 out vs 工资 income）。
      expect(
        tool.isSameBusiness(base, <String, Object>{
          ...base,
          'category': '工资',
          'direction': 'income',
        }),
        isFalse,
      );
      // 备注不同（**两侧都有值**才参与判定）。
      //
      // ⚠️ 批 10 审查修正（REVIEW-CORRECT P2）：备注改为**弱比较**——规则路径
      //   （chat_rule_engine）产出的 args 没有 `note`；严格比较会让
      //   「LLM 失败 → 规则落库 → 重试 LLM 成功」两条路径都判不等 → 重复落库。
      //   故这里用「两侧都有备注且不同」验证备注是区分因素。
      final withNote = <String, Object>{...base, 'note': '午饭'};
      expect(
        tool.isSameBusiness(withNote, <String, Object>{
          ...withNote,
          'note': '咖啡',
        }),
        isFalse,
        reason: '两侧都有备注且不同 → 不是同一笔',
      );
      // 一侧未提供备注（规则路径形态）→ 不因子备注判不等。
      expect(
        tool.isSameBusiness(base, <String, Object>{...base, 'note': '咖啡'}),
        isTrue,
        reason: '一侧未提供备注 → 不比较备注（跨路径去重所需）',
      );
      // 金额不同。
      expect(
        tool.isSameBusiness(base, <String, Object>{...base, 'amount': 21.0}),
        isFalse,
      );
      // 日期不同（两方都显式给日期）。
      expect(
        tool.isSameBusiness(base, <String, Object>{
          ...base,
          'date': '2026-11-21',
        }),
        isFalse,
      );
    });
  });
}
