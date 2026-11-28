// ============================================================================
// test/agent/weight_tools_test.dart —— 体重工具回归（换算权威 / MA7 口径 / 闭集）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · B02-4：weight.add/update 换算走 core_logic weightNormalizeInput 权威实现
//     —— 斤/磅取到克（148 磅 = 67132 g）、「四舍五入到 0.1kg」只在输入超过
//     1 位小数时发生并披露（不再一律取整）；
//   · C05-2：weight.stats 的 较上次 / MA7 使用**全部记录**（PRD §6.8），
//     窗口只圈「区间总变化 / 记录次数」——最近 7 条跨窗口起点的边界用例；
//   · B07-2：weight.settings 的身高 / 目标体重闭集校验走 core_logic 共享函数
//     （weight_settings_rules.dart），失败文案与共享函数同一句（两入口同源）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/weight/weight_settings_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」。
const String kToday = '2026-11-22';

void main() {
  late InMemoryWeightRepository weight;
  late ToolExecutor executor;

  setUp(() {
    weight = InMemoryWeightRepository();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx() => ToolContext(
    services: ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: weight,
      kit: const TransitionalKitService(),
    ),
    today: kToday,
    now: DateTime(2026, 11, 22, 9),
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String scope = 'wa',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(),
      scope: ExecutionScope.message(scope),
    ),
  );

  String disclosuresOf(ToolResult result) =>
      result.card.disclosures.map((d) => d.text).join(' | ');

  group('B02-4 · weight.add 权威换算（斤/磅取到克；0.1kg 取整只对超 1 位小数）', () {
    test('148 磅 → 67132 g（不是旧实现的 67100 g）', () async {
      final result = await run('weight.add', <String, Object>{
        'value': 148.0,
        'unit': 'lb',
        'date': kToday,
      }, scope: 'wa-1');
      expect(result.status, ToolStatus.ok);
      expect(result.data!['grams'], 67132, reason: 'B1.3 磅按整数化公式取到克');
      expect(disclosuresOf(result), contains('听到 148 磅 → 记为 67.1 公斤'));
      expect(
        disclosuresOf(result),
        isNot(contains('四舍五入')),
        reason: '输入无小数 → 不触发 0.1kg 取整披露（B1.5）',
      );
    });

    test('135.3 斤 → 67650 g（不是旧实现一律取整的 67700 g）', () async {
      final result = await run('weight.add', <String, Object>{
        'value': 135.3,
        'unit': 'jin',
        'date': kToday,
      }, scope: 'wa-2');
      expect(result.status, ToolStatus.ok);
      expect(result.data!['grams'], 67650, reason: '1 位小数 → 不取整，按 B1.3 取到克');
      expect(disclosuresOf(result), isNot(contains('四舍五入')));
    });

    test('67.55 公斤（2 位小数）→ 四舍五入到 0.1kg = 67600 g，且披露', () async {
      final result = await run('weight.add', <String, Object>{
        'value': 67.55,
        'unit': 'kg',
        'date': kToday,
      }, scope: 'wa-3');
      expect(result.status, ToolStatus.ok);
      expect(result.data!['grams'], 67600);
      expect(disclosuresOf(result), contains('按 0.1 公斤的精度四舍五入'));
    });

    test('67.5 公斤（1 位小数）→ 67500 g，无取整披露', () async {
      final result = await run('weight.add', <String, Object>{
        'value': 67.5,
        'unit': 'kg',
        'date': kToday,
      }, scope: 'wa-4');
      expect(result.status, ToolStatus.ok);
      expect(result.data!['grams'], 67500);
      expect(disclosuresOf(result), isNot(contains('四舍五入')));
    });

    test('weight.update 148 磅 → 存 67132 g（update 与 add 同一权威换算）', () async {
      await weight.add(
        const WeightEntry(id: 'W1', grams: 67500, dateKey: kToday, unit: 'jin'),
      );
      final result = await run('weight.update', <String, Object>{
        'id': 'W1',
        'value': 148.0,
        'unit': 'lb',
      }, scope: 'wa-5');
      expect(result.status, ToolStatus.ok);
      expect((await weight.list()).first.grams, 67132);
    });
  });

  group('C05-2 · weight.stats 较上次 / MA7 用全部记录（跨窗口边界）', () {
    setUp(() {
      // 窗口 30 天（起点 2026-10-24）：窗口内只剩最新 1 条，
      // 「较上次 / MA7」的其余记录都在窗口外 → 旧实现（窗口内算）必挂。
      weight = InMemoryWeightRepository(
        seed: <WeightEntry>[
          const WeightEntry(id: 'w1', grams: 70000, dateKey: '2026-11-22'),
          const WeightEntry(id: 'w2', grams: 69300, dateKey: '2026-10-20'),
          const WeightEntry(id: 'w3', grams: 68000, dateKey: '2026-10-10'),
        ],
      );
    });

    test('窗口 30 天：较上次 = 全部记录的最近两条差；MA7 = 全部记录均值', () async {
      final result = await run('weight.stats', <String, Object>{
        'window': '30',
      }, scope: 'wa-6');
      expect(result.status, ToolStatus.ok);
      final fields = <String, String>{
        for (final f in result.card.fields) f.label: f.value,
      };
      // 较上次：70000 − 69300 = +700 g（旧实现窗口内只有 1 条 → 不显示）。
      expect(fields['较上次'], '+0.7 公斤');
      // MA7：全部 3 条均值 = (70000+69300+68000)/3 = 69100 g
      // （旧实现按窗口内 take(7) → 只有 1 条 → 70.0）。
      expect(fields['MA7（最近 3 条）'], '69.1 公斤');
      // 最新 / 日期不变。
      expect(fields['最新'], '70.0 公斤');
      expect(fields['日期'], '2026-11-22');
      // 窗口只圈区间总变化 / 记录次数：窗口内 1 条 → +0.0、次数 1。
      expect(fields['区间总变化'], '+0.0 公斤');
      expect(fields['记录次数'], '1');
    });

    test('窗口 90 天：三条全在窗内 → 区间总变化 +2.0、次数 3（窗口语义不丢）', () async {
      final result = await run('weight.stats', <String, Object>{
        'window': '90',
      }, scope: 'wa-7');
      final fields = <String, String>{
        for (final f in result.card.fields) f.label: f.value,
      };
      expect(fields['区间总变化'], '+2.0 公斤');
      expect(fields['记录次数'], '3');
      // 较上次 / MA7 仍按全部记录（同上）。
      expect(fields['较上次'], '+0.7 公斤');
      expect(fields['MA7（最近 3 条）'], '69.1 公斤');
    });

    test('全部记录只有 1 条 → 较上次 / MA7 不显示（L1 口径：不足 2 条不显示）', () async {
      weight = InMemoryWeightRepository(
        seed: <WeightEntry>[
          const WeightEntry(id: 'w1', grams: 70000, dateKey: '2026-11-22'),
        ],
      );
      final result = await run('weight.stats', <String, Object>{
        'window': '30',
      }, scope: 'wa-8');
      final fields = <String, String>{
        for (final f in result.card.fields) f.label: f.value,
      };
      expect(fields.containsKey('较上次'), isFalse);
      expect(fields.containsKey('MA7（最近 1 条）'), isFalse);
      expect(fields['记录次数'], '1');
    });
  });

  group('B07-2 · weight.settings 身高 / 目标体重闭集（core_logic 共享校验）', () {
    test('身高 0.5 / 123.4 / 300 → 拒绝，文案 = 共享函数同一句', () async {
      for (final height in <double>[0.5, 123.4, 300]) {
        final result = await run('weight.settings', <String, Object>{
          'heightCm': height,
        }, scope: 'wa-9-$height');
        expect(result.status, ToolStatus.failed, reason: 'height=$height');
        expect(
          result.card.failureReason,
          weightSettingsHeightError,
          reason: 'height=$height：两入口同错（与设置页共享）',
        );
      }
      final profile = await weight.profile();
      expect(profile.heightCm, isNull, reason: '非法值不落库');
    });

    test('身高 175（整数，闭集内）→ 保存成功', () async {
      final result = await run('weight.settings', <String, Object>{
        'heightCm': 175.0,
      }, scope: 'wa-10');
      expect(result.status, ToolStatus.ok);
      expect((await weight.profile()).heightCm, 175.0);
    });

    test('目标体重 600 / 500.04 / 9.999 → 拒绝，文案 = 共享函数同一句', () async {
      for (final target in <double>[600, 500.04, 9.999]) {
        final result = await run('weight.settings', <String, Object>{
          'targetWeightKg': target,
        }, scope: 'wa-11-$target');
        expect(result.status, ToolStatus.failed, reason: 'target=$target');
        expect(
          result.card.failureReason,
          weightSettingsTargetWeightError,
          reason: 'target=$target：闭集边界不滑过（旧实现先取整再判会漏）',
        );
      }
      final profile = await weight.profile();
      expect(profile.targetWeightKg, isNull, reason: '非法值不落库');
    });

    test('目标体重 10.0 / 500.0（闭集端点）→ 保存成功；65.55 存 0.1kg 粒度', () async {
      final low = await run('weight.settings', <String, Object>{
        'targetWeightKg': 10.0,
      }, scope: 'wa-12');
      expect(low.status, ToolStatus.ok);
      expect((await weight.profile()).targetWeightKg, 10.0);

      final mid = await run('weight.settings', <String, Object>{
        'targetWeightKg': 65.55,
      }, scope: 'wa-13');
      expect(mid.status, ToolStatus.ok);
      expect(
        (await weight.profile()).targetWeightKg,
        65.6,
        reason: '存储保持 0.1kg 粒度（校验之外的存储口径不变）',
      );

      final high = await run('weight.settings', <String, Object>{
        'targetWeightKg': 500.0,
      }, scope: 'wa-14');
      expect(high.status, ToolStatus.ok);
      expect((await weight.profile()).targetWeightKg, 500.0);
    });
  });
}
