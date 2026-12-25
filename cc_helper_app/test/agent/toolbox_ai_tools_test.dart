// ============================================================================
// test/agent/toolbox_ai_tools_test.dart
// 工具箱 AI 化：29 个计算 / 查询动作全部经 4 个合并入口可执行。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/l1_kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/tools/local_tool_registry.dart';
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
      kit: const L1KitService(),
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
        scope: ExecutionScope.message('toolbox-ai'),
      ),
    );
  }

  String visibleText(ToolResult result) {
    return <String>[
      result.card.summary,
      ...result.card.fields.map((field) => '${field.label}：${field.value}'),
      ...result.card.disclosures.map((disclosure) => disclosure.text),
    ].join('\n');
  }

  test('29 个计算 / 查询动作均可执行，并返回真实结果', () async {
    final calls =
        <
          ({
            String tool,
            String action,
            Map<String, Object> args,
            String expect,
          })
        >[
          (
            tool: 'kit.calc',
            action: 'convert',
            args: <String, Object>{'from': 'm', 'to': 'cm', 'value': 1.5},
            expect: '150',
          ),
          (
            tool: 'kit.calc',
            action: 'date_diff',
            args: <String, Object>{'from': '2026-11-22', 'to': '2026-11-30'},
            expect: '8 天',
          ),
          (
            tool: 'kit.calc',
            action: 'bmi',
            args: <String, Object>{'weightKg': 70, 'heightCm': 175},
            expect: 'BMI 22.9',
          ),
          (
            tool: 'kit.calc',
            action: 'scientific',
            args: <String, Object>{'expression': 'sin(30) + 2^3'},
            expect: '8.5',
          ),
          (
            tool: 'kit.calc',
            action: 'time_calc',
            args: <String, Object>{
              'mode': 'duration',
              'firstHours': 1,
              'secondMinutes': 30,
            },
            expect: '01:30:00',
          ),
          (
            tool: 'kit.calc',
            action: 'chinese_number',
            args: <String, Object>{'number': '1234.56'},
            expect: '壹仟贰佰叁拾肆',
          ),
          (
            tool: 'kit.finance',
            action: 'mortgage',
            args: <String, Object>{
              'principal': 1000000,
              'years': 30,
              'rate': 4.9,
            },
            expect: '月供',
          ),
          (
            tool: 'kit.finance',
            action: 'investment',
            args: <String, Object>{'monthly': 1000, 'years': 10, 'rate': 5},
            expect: '期末约',
          ),
          (
            tool: 'kit.finance',
            action: 'income_tax',
            args: <String, Object>{'monthlySalary': 10000},
            expect: '全年个税',
          ),
          (
            tool: 'kit.text',
            action: 'json_format',
            args: <String, Object>{'value': '{"a":1}'},
            expect: '"a": 1',
          ),
          (
            tool: 'kit.text',
            action: 'base64',
            args: <String, Object>{'value': 'CC Helper', 'direction': 'encode'},
            expect: '',
          ),
          (
            tool: 'kit.text',
            action: 'urlcode',
            args: <String, Object>{'value': 'a b', 'direction': 'encode'},
            expect: 'a%20b',
          ),
          (
            tool: 'kit.text',
            action: 'timestamp',
            args: <String, Object>{
              'value': '2026-11-22',
              'direction': 'to_unix',
            },
            expect: '',
          ),
          (
            tool: 'kit.text',
            action: 'cron',
            args: <String, Object>{'value': '*/15 * * * *'},
            expect: '近期触发时间',
          ),
          (
            tool: 'kit.text',
            action: 'color',
            args: <String, Object>{'value': '#ff0000'},
            expect: 'HEX #FF0000',
          ),
          (
            tool: 'kit.text',
            action: 'hash',
            args: <String, Object>{'value': 'abc', 'algorithm': 'sha256'},
            expect: 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
          ),
          (
            tool: 'kit.text',
            action: 'uuid',
            args: <String, Object>{'count': 1},
            expect: '',
          ),
          (
            tool: 'kit.text',
            action: 'radix',
            args: <String, Object>{
              'value': '255',
              'fromBase': 10,
              'toBase': 16,
            },
            expect: 'FF',
          ),
          (
            tool: 'kit.text',
            action: 'fullwidth',
            args: <String, Object>{
              'value': 'ABC123',
              'direction': 'half_to_full',
            },
            expect: 'ＡＢＣ１２３',
          ),
          (
            tool: 'kit.text',
            action: 'dedupe',
            args: <String, Object>{'value': 'b\na\nb'},
            expect: 'a\nb',
          ),
          (
            tool: 'kit.text',
            action: 'char_count',
            args: <String, Object>{'value': '你好 AI'},
            expect: '总字符数：5',
          ),
          (
            tool: 'kit.text',
            action: 'text_diff',
            args: <String, Object>{'original': 'a\nb', 'updated': 'a\nc'},
            expect: '删除 1 / 未变 1',
          ),
          (
            tool: 'kit.text',
            action: 'pangu',
            args: <String, Object>{'value': '使用AI3次'},
            expect: '使用 AI3 次',
          ),
          (
            tool: 'kit.text',
            action: 'morse',
            args: <String, Object>{'value': 'SOS', 'direction': 'encode'},
            expect: '... --- ...',
          ),
          (
            tool: 'kit.life',
            action: 'lunar',
            args: <String, Object>{'date': '2026-11-22'},
            expect: '丙午',
          ),
          (
            tool: 'kit.life',
            action: 'kinship',
            args: <String, Object>{
              'chain': <String>['爸爸', '哥哥'],
            },
            expect: '伯父',
          ),
          (
            tool: 'kit.life',
            action: 'random_pick',
            args: <String, Object>{
              'options': <String>['甲', '乙'],
              'seed': 42,
            },
            expect: '',
          ),
          (
            tool: 'kit.life',
            action: 'coin_dice',
            args: <String, Object>{'mode': 'dice', 'count': 2, 'sides': 6},
            expect: '总和',
          ),
          (
            tool: 'kit.life',
            action: 'random_number',
            args: <String, Object>{
              'minimum': 1,
              'maximum': 10,
              'count': 3,
              'allowDuplicates': false,
            },
            expect: '',
          ),
        ];

    expect(calls, hasLength(29));
    expect(
      calls.map((call) => '${call.tool}.${call.action}').toSet(),
      hasLength(29),
    );
    for (final call in calls) {
      final result = await run(call.tool, <String, Object>{
        ...call.args,
        'action': call.action,
      });
      expect(
        result.status,
        ToolStatus.ok,
        reason: '${call.tool}/${call.action} 应成功：${visibleText(result)}',
      );
      if (call.expect.isNotEmpty) {
        expect(
          visibleText(result),
          contains(call.expect),
          reason: '${call.tool}/${call.action} 的结果不符合预期',
        );
      }
    }
  });

  test('交互型工具箱不进入 AI 工具面，但界面入口保持 34 项', () {
    final ids = registeredToolIds();
    expect(ids.where((id) => id.startsWith('kit.')), hasLength(4));
    expect(ids.any((id) => id.startsWith('extra_')), isFalse);
    expect(registerLocalTools(), hasLength(34));
  });
}
