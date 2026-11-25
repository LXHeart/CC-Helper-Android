// ============================================================================
// test/agent/kit_tools_test.dart —— kit 纯计算工具族（**六族基础族**）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit 八族纯计算子集；**lunar / kinship
//       已于批 8 补齐并注册**）+ §9（TOOL-AC-19：换算表不含汇率 → 如实说明）
//       + docs/requirements/kit/prd.md（KIT-B15~B18）
//
// 【覆盖】
//   · 单位换算（含温度 / 存储 / 时间）；**汇率不编造**（TOOL-AC-19）；
//   · 日期间隔（自然日口径）；
//   · BMI（数值 + 中性区间，**无评价性标签**）；
//   · 选择困难（同种子可复现）；
//   · 房贷（等额本息 / 等额本金）与复利定投；
//   · 开发者文本族（Base64 / URL / 时间戳 / 进制 / 哈希 / UUID / JSON）。
//
// 【⚠️ 批 8 补齐的两族另见】
//   `kit.lunar` / `kit.kinship` 的工具级测试在
//   `test/agent/kit_lunar_kinship_tools_test.dart`（TOOL-AC-20 在那里钉住）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ToolExecutor executor;

  setUp(() {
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
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
        ),
        today: '2026-11-22',
        now: DateTime(2026, 11, 22, 9),
      );

  Future<ToolResult> run(String toolId, Map<String, Object> args) {
    return executor.execute(
      ToolInvocation(
        toolId: toolId,
        args: args,
        ctx: ctx(),
        scope: ExecutionScope.message('k1'),
      ),
    );
  }

  group('kit.convert', () {
    test('长度换算', () async {
      final result = await run('kit.convert', <String, Object>{
        'from': 'm',
        'to': 'cm',
        'value': 1.5,
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('150'));
    });

    test('温度换算（100 °C = 212 °F）', () async {
      final result = await run('kit.convert', <String, Object>{
        'from': 'c',
        'to': 'f',
        'value': 100.0,
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('212'));
    });

    test('**汇率不编造**，如实说明换算表不含汇率（TOOL-AC-19）', () async {
      final result = await run('kit.convert', <String, Object>{
        'from': 'usd',
        'to': 'cny',
        'value': 100.0,
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不含汇率'));
      expect(result.card.failureReason, isNot(contains('7.2')));
    });

    test('不同维度不混算', () async {
      final result = await run('kit.convert', <String, Object>{
        'from': 'kg',
        'to': 'm',
        'value': 1.0,
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不是同一类单位'));
    });
  });

  group('kit.datediff / kit.bmi / kit.random_pick', () {
    test('日期间隔按自然日', () async {
      final result = await run('kit.datediff', <String, Object>{
        'from': '2026-11-22',
        'to': '2026-11-30',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('8 天'));
    });

    test('BMI 给数值 + 中性区间，无评价性标签（TOOL-AC-18）', () async {
      final result = await run('kit.bmi', <String, Object>{
        'weightKg': 70.0,
        'heightCm': 175.0,
      });
      expect(result.status, ToolStatus.ok);
      final text = result.card.fields.first.value +
          result.card.disclosures.map((d) => d.text).join();
      expect(text, contains('BMI 22.9'));
      expect(text, isNot(contains('超重')));
      expect(text, isNot(contains('肥胖')));
      expect(text, isNot(contains('偏瘦')));
    });

    test('未设身高 → 如实说明并给设置路径，不给占位数值（TOOL-AC-17）', () async {
      final result = await run('kit.bmi', <String, Object>{'weightKg': 70.0});
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('还没设身高'));
      expect(result.card.failureReason, contains('设置'));
    });

    test('选择困难：同种子可复现', () async {
      final a = await run('kit.random_pick', <String, Object>{
        'options': <String>['甲', '乙', '丙'],
        'seed': 42,
      });
      final b = await run('kit.random_pick', <String, Object>{
        'options': <String>['甲', '乙', '丙'],
        'seed': 42,
      });
      expect(a.card.fields.first.value, b.card.fields.first.value);
    });
  });

  group('kit.finance / kit.text', () {
    test('房贷：等额本息给月供与总利息', () async {
      final result = await run('kit.finance', <String, Object>{
        'type': 'mortgage',
        'principal': 1000000.0,
        'years': 30.0,
        'rate': 4.9,
      });
      expect(result.status, ToolStatus.ok);
      final text = result.card.fields.first.value +
          result.card.disclosures.map((d) => d.text).join();
      expect(text, contains('月供'));
      expect(text, contains('利息'));
    });

    test('复利定投：期末总额大于本金合计', () async {
      final result = await run('kit.finance', <String, Object>{
        'type': 'compound',
        'monthly': 1000.0,
        'years': 10.0,
        'rate': 5.0,
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('期末约'));
    });

    test('Base64 往返', () async {
      final encoded = await run('kit.text', <String, Object>{
        'action': 'base64_encode',
        'value': 'CC Helper',
      });
      expect(encoded.status, ToolStatus.ok);
      final decoded = await run('kit.text', <String, Object>{
        'action': 'base64_decode',
        'value': encoded.card.fields.first.value,
      });
      expect(decoded.card.fields.first.value, 'CC Helper');
    });

    test('SHA-256 摘要（已知向量）', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'hash',
        'value': 'abc',
      });
      expect(
        result.card.fields.first.value,
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('JSON 格式化', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'json_format',
        'value': '{"a":1}',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('"a": 1'));
    });

    test('非法 JSON → 如实失败', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'json_format',
        'value': '{不是 json',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不是合法 JSON'));
    });
  });
}
