// ============================================================================
// test/agent/ledger_stats_d00d_test.dart —— ledger.stats 基线恢复（批 9 · D00d）
// ----------------------------------------------------------------------------
// 【覆盖（TOOL-AC-27~31 确定性层）】
//   · TOOL-AC-27：趋势锚定**所选月**（month=2026-09 → 2026-04~09 共 6 位，
//     不是 2026-06~11 —— F05-B6「不随本地当前月偷换」）；
//   · TOOL-AC-28：零月「无支出」可读说明（不画非零值）；120000 分 → 1.2k 且
//     完整 ¥1,200.00 可读；趋势标题写明起止年月与类型；无评价；
//   · TOOL-AC-29：卡片带 6 点趋势数据（升序、末位 = 所选月），折线渲染归
//     widget 层（test/chat/trend_line_chart_test.dart）；
//   · TOOL-AC-30：direction 接入 —— income 查询的汇总 / 趋势 / 标签遵从
//     direction，支出不混入收入；无效值被 schema 拒绝；
//   · TOOL-AC-31：F05-B7 尾差分配 —— 合计 100.0%；并列余数由固定分类顺序
//     较前者吸收；合并桶百分比 = 成员单位之和。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerRecord _record({
  required int cents,
  required LedgerDirection direction,
  required String category,
  required String dateKey,
}) => LedgerRecord(
  id: '',
  amountCents: cents,
  direction: direction,
  categoryId: category,
  categoryName: category,
  dateKey: dateKey,
);

void main() {
  late InMemoryLedgerRepository ledger;
  late ToolExecutor executor;

  setUp(() {
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String month = '2026-11'}) => ToolContext(
    services: ToolServices(
      ledger: ledger,
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    ),
    today: '$month-15',
    now: DateTime(2026, 11, 15, 9),
    messageId: 'm1',
  );

  Future<ToolResult> stats(
    Map<String, Object> args, {
    String month = '2026-11',
  }) {
    return executor.execute(
      ToolInvocation(
        toolId: 'ledger.stats',
        args: args,
        ctx: ctx(month: month),
        scope: ExecutionScope.message('m1'),
      ),
    );
  }

  group('TOOL-AC-27 · 所选月锚点', () {
    test('问 9 月统计 → 趋势为 2026-04~2026-09 共 6 位、末位 = 所选月', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          for (final month in <int>[4, 5, 6, 7, 8, 9])
            _record(
              cents: 10000 * month,
              direction: LedgerDirection.out,
              category: '餐饮',
              dateKey: '2026-${month.toString().padLeft(2, '0')}-10',
            ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      expect(result.status, ToolStatus.ok);
      final trend = result.card.trend;
      expect(trend.length, 6);
      expect(trend.first.month, '2026-04', reason: '所选月向前 5 个自然月起');
      expect(trend.last.month, '2026-09', reason: '末位 = 所选月');
      expect(trend.map((p) => p.month).toList(), <String>[
        '2026-04',
        '2026-05',
        '2026-06',
        '2026-07',
        '2026-08',
        '2026-09',
      ], reason: '升序 6 个自然月（不是 2026-06~2026-11）');
      // 逐月金额按月落位（锚定所选月而非当前月）。
      expect(trend.last.amountFen, 90000, reason: '10000 分 × 9 月 = 90000 分');
    });

    test('趋势标题写明起止年月与收支类型（F05-B6 / TOOL-AC-28）', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 120000,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-05',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      final disclosure = result.card.disclosures.single.text;
      expect(disclosure, contains('2026-04'));
      expect(disclosure, contains('2026-09'));
      expect(disclosure, contains('支出'));
    });
  });

  group('TOOL-AC-28 · k 缩写与零月', () {
    test('120000 分 → 卡片字段 1.2k 且完整 ¥1,200.00 可读；零月 → 无支出', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 120000,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-05',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      // 趋势数据位：8 月为 0，9 月 120000 分。
      final trend = result.card.trend;
      final aug = trend.firstWhere((p) => p.month == '2026-08');
      expect(aug.amountFen, 0, reason: '零月存 0（画法画在基线 + 无支出说明）');
      // k 缩写（F05-B12：k = 千元）。
      expect(formatTrendAmount(120000), '1.2 k');
      // 完整金额可读：卡片「支出」字段 + 折线图逐月金额展开区共同承载。
      expect(
        result.card.fields.firstWhere((f) => f.label == '支出').value,
        '¥1,200.00',
      );
      // 无评价。
      expect(result.card.summary, isNot(contains('多了')));
      expect(result.card.summary, isNot(contains('省')));
    });

    test('formatTrendAmount：999 元不用 k；10 万分 = 1 k；最多 1 位小数', () {
      expect(formatTrendAmount(99900), '¥999.00');
      expect(formatTrendAmount(100000), '1 k');
      expect(
        formatTrendAmount(125000),
        '1.25 k'.replaceAll('.25', '.3'),
        reason: '四舍五入最多 1 位小数 → 1.3 k',
      );
      expect(formatTrendAmount(0), '¥0.00', reason: '工具侧完整金额恒可读');
    });
  });

  group('TOOL-AC-30 · direction 接入', () {
    test('direction=income → 汇总 / 趋势 / 分类遵从收入，支出不混入', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 500000,
            direction: LedgerDirection.income,
            category: '工资',
            dateKey: '2026-09-01',
          ),
          _record(
            cents: 3000,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-02',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
        'direction': 'income',
      }, month: '2026-09');
      expect(result.status, ToolStatus.ok);
      final trend = result.card.trend;
      expect(trend.last.month, '2026-09');
      expect(trend.last.amountFen, 500000, reason: '趋势只按收入（不含支出 3000）');
      expect(result.data!['direction'], 'income');
      // 分类区只有收入分类。
      expect(result.card.rows.single.title, '工资');
    });

    test('默认（不给 direction）→ 支出口径（F05-B3 默认支出）', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 3000,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-02',
          ),
          _record(
            cents: 500000,
            direction: LedgerDirection.income,
            category: '工资',
            dateKey: '2026-09-01',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      expect(result.card.rows.single.title, '餐饮', reason: '默认支出分类');
    });

    test('无效 direction 被 schema 拒绝（原 schema 枚举）', () async {
      ledger = InMemoryLedgerRepository();
      final result = await stats(<String, Object>{
        'month': '2026-09',
        'direction': 'both',
      }, month: '2026-09');
      expect(result.status, ToolStatus.failed, reason: '枚举外 → 参数校验失败');
    });
  });

  group('TOOL-AC-31 · F05-B7 尾差分配', () {
    test('舍入总和不为 100.0% → 尾差加到金额最大类，合计恰为 100.0%', () async {
      // 3 类：33333 / 33333 / 33334（总 100000）→ 单位舍入 333+333+333=999
      // → 差 1 单位（0.1 个百分点）加给金额最大类（33334 餐饮）。
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 33333,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-01',
          ),
          _record(
            cents: 33333,
            direction: LedgerDirection.out,
            category: '交通',
            dateKey: '2026-09-02',
          ),
          _record(
            cents: 33334,
            direction: LedgerDirection.out,
            category: '购物',
            dateKey: '2026-09-03',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      final values = result.card.rows.map((row) => row.value!).toList();
      final percents = values
          .map(
            (v) =>
                double.parse(RegExp(r'（(\d+\.\d)%）').firstMatch(v)!.group(1)!),
          )
          .toList();
      final sum = percents.fold(0.0, (a, b) => a + b);
      expect(sum, closeTo(100.0, 0.001), reason: '真实类别总和为 100.0%（尾差已分配）');
      // 最大类（购物 33334）吸收尾差 → 33.4%（另两类 33.3%）。
      expect(
        values.firstWhere((v) => v.startsWith('¥333.34')),
        contains('33.4%'),
      );
    });

    test('并列最大 → 固定分类顺序较前者吸收尾差', () async {
      // 两类同额 500 / 500（总 1000）：单位 500.0 各自整 → 无尾差；
      // 构造 1/1/1（总 3）：单位 333.33…→ 333/333/333 = 999，差 1 给「固定
      // 分类顺序较前」的并列最大类（三类并列 → 餐饮最先）。
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 1,
            direction: LedgerDirection.out,
            category: '交通',
            dateKey: '2026-09-01',
          ),
          _record(
            cents: 1,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-02',
          ),
          _record(
            cents: 1,
            direction: LedgerDirection.out,
            category: '购物',
            dateKey: '2026-09-03',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      final values = result.card.rows.map((row) => row.value!).toList();
      final food = values.firstWhere((v) => v.startsWith('¥0.01'));
      expect(food, contains('33.4%'), reason: '并列最大按固定序餐饮吸收尾差');
      final total = values
          .map(
            (v) =>
                double.parse(RegExp(r'（(\d+\.\d)%）').firstMatch(v)!.group(1)!),
          )
          .fold(0.0, (a, b) => a + b);
      expect(total, closeTo(100.0, 0.001));
    });

    test('超 5 类合并桶：百分比 = 成员已分配单位之和（不再单独舍入）', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          // 6 类各 16667/16667/16667/16667/16666/16666（总 100000）。
          _record(
            cents: 16667,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-09-01',
          ),
          _record(
            cents: 16667,
            direction: LedgerDirection.out,
            category: '交通',
            dateKey: '2026-09-02',
          ),
          _record(
            cents: 16667,
            direction: LedgerDirection.out,
            category: '购物',
            dateKey: '2026-09-03',
          ),
          _record(
            cents: 16667,
            direction: LedgerDirection.out,
            category: '日用',
            dateKey: '2026-09-04',
          ),
          _record(
            cents: 16666,
            direction: LedgerDirection.out,
            category: '居家',
            dateKey: '2026-09-05',
          ),
          _record(
            cents: 16666,
            direction: LedgerDirection.out,
            category: '医疗',
            dateKey: '2026-09-06',
          ),
        ],
      );
      final result = await stats(<String, Object>{
        'month': '2026-09',
      }, month: '2026-09');
      expect(result.card.rows.length, 6, reason: '前 5 真实类 + 合并桶');
      final merged = result.card.rows.last;
      expect(merged.title, '其他（合并）');
      final allPercents = result.card.rows
          .map(
            (row) => double.parse(
              RegExp(r'（(\d+\.\d)%）').firstMatch(row.value!)!.group(1)!,
            ),
          )
          .fold(0.0, (a, b) => a + b);
      expect(
        allPercents,
        closeTo(100.0, 0.001),
        reason: '合并桶百分比 = 成员单位之和 → 展示总和 100.0%',
      );
    });
  });

  group('TOOL-AC-29 · 趋势数据位', () {
    test('卡片带 6 点趋势（升序、末位 = 所选月）；data 带 stat.trend[]', () async {
      ledger = InMemoryLedgerRepository(
        seed: <LedgerRecord>[
          _record(
            cents: 100,
            direction: LedgerDirection.out,
            category: '餐饮',
            dateKey: '2026-11-01',
          ),
        ],
      );
      final result = await stats(<String, Object>{});
      expect(result.card.trend.length, 6);
      expect(result.card.trend.last.month, '2026-11');
      final data = result.data!['trend']! as List<Object?>;
      expect(data.length, 6);
      expect((data.last! as Map)['month'], '2026-11');
      expect((data.last! as Map)['amountFen'], 100);
    });
  });
}
