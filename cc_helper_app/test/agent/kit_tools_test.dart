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
// 【⚠️ 批 10 S10-7 · C11-1 / B06-3：**挂的是生产实现 `L1KitService`**】
//   本文件此前注入 `TransitionalKitService`（过渡期最小实现）→ 生产适配层
//   （货币拒绝、单位中文名映射、时间戳调用、finance 映射、全部用户文案）
//   零工具级测试护住。现在与 `persisted_data.dart` 的生产绑定同款；
//   **新测试不得再挂 `TransitionalKitService`**（它只剩自身历史单测）。
//
// 【⚠️ 批 8 补齐的两族另见】
//   `kit.lunar` / `kit.kinship` 的工具级测试在
//   `test/agent/kit_lunar_kinship_tools_test.dart`（TOOL-AC-20 在那里钉住）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/l1_kit_service.dart';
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
      // ⚠️ **生产绑定同款**（persisted_data.dart 的 buildPersistedToolServices
      //   注入 `const L1KitService()`）；不得换回 TransitionalKitService。
      kit: const L1KitService(),
    ),
    today: '2026-11-22',
    now: DateTime(2026, 11, 22, 9),
  );

  Future<ToolResult> run(String toolId, Map<String, Object> args) {
    const legacyCalls = <String, (String, String)>{
      'kit.convert': ('kit.calc', 'convert'),
      'kit.datediff': ('kit.calc', 'date_diff'),
      'kit.bmi': ('kit.calc', 'bmi'),
      'kit.random_pick': ('kit.life', 'random_pick'),
    };
    final merged = legacyCalls[toolId];
    final effectiveArgs = <String, Object>{...args};
    switch (effectiveArgs['action']) {
      case 'base64_encode':
        effectiveArgs['action'] = 'base64';
        effectiveArgs['direction'] = 'encode';
      case 'base64_decode':
        effectiveArgs['action'] = 'base64';
        effectiveArgs['direction'] = 'decode';
      case 'url_encode':
        effectiveArgs['action'] = 'urlcode';
        effectiveArgs['direction'] = 'encode';
      case 'url_decode':
        effectiveArgs['action'] = 'urlcode';
        effectiveArgs['direction'] = 'decode';
    }
    if (merged != null) effectiveArgs['action'] = merged.$2;
    return executor.execute(
      ToolInvocation(
        toolId: merged?.$1 ?? toolId,
        args: effectiveArgs,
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
      final text =
          result.card.fields.first.value +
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
      final text =
          result.card.fields.first.value +
          result.card.disclosures.map((d) => d.text).join();
      expect(text, contains('月供'));
      expect(text, contains('利息'));
    });

    test('CC-0197 聊天定投的超大金额不产生成功卡', () async {
      final result = await run('kit.finance', <String, Object>{
        'type': 'compound',
        'monthly': 1e308,
        'years': 1.0,
        'rate': 5.0,
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('每月定投金额'));
      expect(result.card.fields, isEmpty);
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

  // ==========================================================================
  // C11-1 / B06-3：**生产适配层（L1KitService）的桥接行为**
  // --------------------------------------------------------------------------
  // 上面各组断言的是「工具 → 服务」的端到端结果；本组专钉**桥接层的口径**
  // ——单位 id 集合、中文名映射、finance 参数映射、text 分派、note 文案。
  // 这些正是「过渡实现 vs L1」漂移最容易复发的地方（C11-1 的根因）。
  // ==========================================================================
  group('L1 桥接口径（C11-1 / B06-3：挂生产实现，钉住漂移面）', () {
    test('L1 单位集：市制单位 li / chi / liang 与 wk / gal 认，过渡实现的 '
        'mi / mg / ha / in2 / tbsp **不认**（两表已漂移）', () async {
      // L1 认：市里 / 市尺 / 两（过渡表里没有）。
      final li = await run('kit.convert', <String, Object>{
        'from': 'li',
        'to': 'm',
        'value': 1.0,
      });
      expect(li.status, ToolStatus.ok);
      expect(
        li.card.fields.first.value,
        '0.3333 米',
        reason: '1 市里 = 1/3 米（L1 表 li k=1/3）',
      );
      expect(
        li.card.disclosures.map((d) => d.text).join(),
        contains('市里 → 米'),
        reason: '中文名映射走 L1 的 unit 表（不是 id 原样回显）',
      );

      final liang = await run('kit.convert', <String, Object>{
        'from': 'liang',
        'to': 'g',
        'value': 1.0,
      });
      expect(liang.status, ToolStatus.ok);
      expect(
        liang.card.fields.first.value,
        '50 克',
        reason: '1 两 = 50 克（L1 表：liang k=0.05 kg、g k=0.001 kg）',
      );

      final wk = await run('kit.convert', <String, Object>{
        'from': 'wk',
        'to': 'd',
        'value': 1.0,
      });
      expect(wk.status, ToolStatus.ok);
      expect(wk.card.fields.first.value, '7 天');

      // 过渡表独有（L1 没有）→ 必须如实失败（否则 = 生产口径被过渡表污染）。
      for (final unit in <String>['mi', 'mg', 'ha', 'in2', 'tbsp']) {
        final result = await run('kit.convert', <String, Object>{
          'from': unit,
          'to': 'm',
          'value': 1.0,
        });
        expect(
          result.status,
          ToolStatus.failed,
          reason: '「$unit」只在过渡实现里，L1 的换算表没有它',
        );
        expect(result.card.fields, isEmpty);
      }
    });

    test('单位中文名走 L1 的 id（如 gal → 加仑），未知 id 原样回显', () async {
      final gal = await run('kit.convert', <String, Object>{
        'from': 'l',
        'to': 'gal',
        'value': 3.785411784,
      });
      expect(gal.status, ToolStatus.ok);
      expect(gal.card.fields.first.value, '1 加仑');
      // note 里的单位名同样来自映射（不是 id 原样）。
      final note = gal.card.disclosures.map((d) => d.text).join();
      expect(note, contains('升 → 加仑'));
      expect(note, contains('不含汇率'));
    });

    test('存储按 L1 的 MB 基准（1 GB = 1024 MB）', () async {
      final result = await run('kit.convert', <String, Object>{
        'from': 'gb',
        'to': 'mb',
        'value': 1.0,
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, '1024 兆字节');
    });

    test('finance 参数映射：method=equal_principal → 等额本金分支', () async {
      final result = await run('kit.finance', <String, Object>{
        'type': 'mortgage',
        'principal': 600000.0,
        'years': 20.0,
        'rate': 4.9,
        'method': 'equal_principal',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, startsWith('等额本金：'));
      expect(result.card.fields.first.value, contains('月供逐月递减'));
      final note = result.card.disclosures.map((d) => d.text).join();
      expect(note, contains('总利息约'));
    });

    test('finance 超域 → 如实失败并给区间（年限 1–50 年 / 年利率 0–30%）', () async {
      final result = await run('kit.finance', <String, Object>{
        'type': 'mortgage',
        'principal': 1000000.0,
        'years': 80.0,
        'rate': 4.9,
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('1–50 年'));
    });

    test('text 的 action 受 schema enum 约束（非法值在**执行器层**就被拒）', () async {
      // ⚠️ `action` 在 schema 里是 enum → `ToolExecutor` 先跑
      //   `validateAgainstSchema`（json_utils.dart）→ 非法值**到不了** L1 的
      //   `default:` 分支。这条钉住的是「执行器先于适配层校验」这段接线，
      //   避免误以为 L1 的 default 文案是用户可见路径。
      final result = await run('kit.text', <String, Object>{
        'action': 'no_such_action',
        'value': 'x',
      });
      expect(result.status, ToolStatus.failed);
      // 卡头是执行器的通用失败摘要（tool_executor.dart 的 validation 分支），
      // 具体原因在 failureReason 里。
      expect(result.card.failureReason, contains('参数不对'));
      expect(result.card.failureReason, contains('action'));
      expect(
        result.card.failureReason,
        contains('json_format'),
        reason: '枚举值全列出来',
      );
    });

    test('URL 编解码往返（L1 手写 devUrl* + 严格 UTF-8）', () async {
      final encoded = await run('kit.text', <String, Object>{
        'action': 'url_encode',
        'value': '中文 a b',
      });
      expect(encoded.status, ToolStatus.ok);
      expect(encoded.card.fields.first.value, '%E4%B8%AD%E6%96%87%20a%20b');
      final decoded = await run('kit.text', <String, Object>{
        'action': 'url_decode',
        'value': encoded.card.fields.first.value,
      });
      expect(decoded.card.fields.first.value, '中文 a b');
    });

    test('timestamp to_unix 走 L1（毫秒之源，秒由桥接换算）', () async {
      // ⚠️ L1 的 devDateTimeToMs 按**设备本地时区**解释墙钟时间 → 期望值用
      //   Dart 自己的本地 `DateTime` 现算（两侧同一时区口径，跨时区 CI 不翻车）。
      final result = await run('kit.text', <String, Object>{
        'action': 'timestamp',
        'direction': 'to_unix',
        'value': '2026-11-22 09:00',
      });
      expect(result.status, ToolStatus.ok);
      final expectedSeconds =
          DateTime(2026, 11, 22, 9).millisecondsSinceEpoch ~/ 1000;
      expect(result.card.fields.first.value, '$expectedSeconds');
      final note = result.card.disclosures.map((d) => d.text).join();
      expect(note, contains('的 Unix 时间戳（秒）'));
    });
  });
}
