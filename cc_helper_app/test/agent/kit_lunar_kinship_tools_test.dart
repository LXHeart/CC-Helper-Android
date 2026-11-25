// ============================================================================
// test/agent/kit_lunar_kinship_tools_test.dart —— kit.lunar / kit.kinship 工具级测试
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit 纯计算族）+ §9
//       · **TOOL-AC-20**：「2 月 30 日换算农历」→ 表外 / 不存在日期**如实报
//         不支持，不猜**；
//       + docs/android/architecture/development-plan.md §2.2（L1 移植口径）
//       + miniprogram/utils/kit.js（亲戚关系族的**权威语义**）。
//
// 【覆盖】
//   · `kit.lunar`：正常查 / 缺省按设备本地今天 / 格式非法追问一次 /
//     **日期不存在**（2026-02-30）如实失败 / **表外**如实失败 /
//     闰月与干支生肖星座齐备 / 结果卡可复制；
//   · `kit.kinship`：中文步进词 / 原子键 / 多档称呼 / 反查 / 我方性别影响 /
//     缺链追问一次 / **超 4 层**如实失败 / **词表外**如实失败 /
//     不认识的关系词如实失败 / 结果卡可复制；
//   · 两族都**零出网**、输入输出皆文本。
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
        scope: ExecutionScope.message('k8'),
      ),
    );
  }

  /// 取卡片的某个字段值（按标签）。
  String fieldValue(ToolResult result, String label) {
    for (final f in result.card.fields) {
      if (f.label == label) return f.value;
    }
    fail('卡片里没有字段「$label」：${result.card.fields.map((f) => f.label).join(' / ')}');
  }

  /// 卡片全文（字段 + 披露）。
  String textOf(ToolResult result) =>
      result.card.fields.map((f) => '${f.label}：${f.value}').join('\n') +
      result.card.disclosures.map((d) => d.text).join('\n');

  group('kit.lunar', () {
    test('查得到：农历 / 干支 / 生肖 / 节气 / 星座齐备', () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2026-11-22',
      });
      expect(result.status, ToolStatus.ok);
      final text = textOf(result);
      expect(text, contains('农历'));
      expect(text, contains('干支'));
      expect(text, contains('生肖'));
      expect(text, contains('节气'));
      expect(text, contains('星座'));
    });

    test('**逐值断言**（2026-11-22 → 十月十四 / 丙午年 己亥月 庚子日 / 马 / 小雪 / 天蝎）',
        () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2026-11-22',
      });
      expect(result.status, ToolStatus.ok);
      expect(fieldValue(result, '公历'), '2026-11-22');
      expect(fieldValue(result, '农历'), '十月十四（2026 年）');
      expect(fieldValue(result, '干支'), '年 丙午 · 月 己亥 · 日 庚子');
      expect(fieldValue(result, '生肖'), '马');
      expect(fieldValue(result, '星座'), '天蝎');
      // ⚠️ **2026-11-22 本身就是小寒后的节气日** → 「今日节气 · 小雪」。
      expect(fieldValue(result, '节气'), '今日节气 · 小雪');
      // 下一个节气 = 大雪（距 15 天）。
      expect(fieldValue(result, '下一个节气'), '下一个节气 · 大雪（15 天后）');
    });

    test('缺省日期 = 设备本地今天（不另造时钟）', () async {
      final result = await run('kit.lunar', <String, Object>{});
      expect(result.status, ToolStatus.ok);
      expect(textOf(result), contains('2026-11-22'));
    });

    test('**日期不存在**（2026-02-30）→ 如实失败，不猜（TOOL-AC-20）', () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2026-02-30',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('没有'));
      expect(result.card.failureReason, contains('2026'));
      // 失败态**不得出现成功文案**（不猜一个近似农历）。
      expect(result.card.fields, isEmpty);
    });

    test('**表外**（1800 / 2101）→ 如实报不支持，不猜（TOOL-AC-20）', () async {
      for (final date in <String>['1800-01-01', '2101-01-01']) {
        final result = await run('kit.lunar', <String, Object>{'date': date});
        expect(result.status, ToolStatus.failed, reason: '$date 应如实失败');
        expect(result.card.failureReason, contains('1900-01-31'));
        expect(result.card.failureReason, contains('2100-12-31'));
        expect(result.card.fields, isEmpty);
      }
    });

    test('**格式非法** → 追问一次（needsInput），不猜', () async {
      for (final date in <String>['2026-2-2', '二〇二六年', '2026/02/02', 'abc']) {
        final result = await run('kit.lunar', <String, Object>{'date': date});
        expect(result.status, ToolStatus.needsInput, reason: '$date 应追问');
        expect(result.followUp, isA<MissingFieldFollowUp>());
        expect(
          (result.followUp! as MissingFieldFollowUp).question,
          contains('YYYY-MM-DD'),
        );
      }
    });

    test('闰月标出来（2025-08-01 → 闰六月初八）', () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2025-08-01',
      });
      expect(result.status, ToolStatus.ok);
      expect(fieldValue(result, '农历'), '闰六月初八（2025 年）');
      // 2025-08-01 在大暑（已过 10 天）与立秋（6 天后）之间 → 「所在节气」。
      expect(fieldValue(result, '节气'), '所在节气 · 大暑（已过 10 天）');
      expect(fieldValue(result, '下一个节气'), '下一个节气 · 立秋（6 天后）');
    });

    test('**表内边界 + 2/29**（2024-02-29 / 1900-01-31 / 2100-12-31 / 1900-01-30）',
        () async {
      // ① 闰年 2 月 29 日 → 农历正月二十。
      final leap = await run('kit.lunar', <String, Object>{'date': '2024-02-29'});
      expect(leap.status, ToolStatus.ok);
      expect(fieldValue(leap, '农历'), '正月二十（2024 年）');

      // ② 表首日 1900-01-31 → 农历正月初一。
      final first = await run('kit.lunar', <String, Object>{'date': '1900-01-31'});
      expect(first.status, ToolStatus.ok);
      expect(fieldValue(first, '农历'), '正月初一（1900 年）');

      // ③ 表末日 2100-12-31 → 农历腊月初一。
      final last = await run('kit.lunar', <String, Object>{'date': '2100-12-31'});
      expect(last.status, ToolStatus.ok);
      expect(fieldValue(last, '农历'), '腊月初一（2100 年）');
      // 表末日 = 本年已过冬至 → 下一个节气在**明年**（**不得写「表外」**）。
      expect(fieldValue(last, '节气'), '所在节气 · 冬至（已过 9 天）');
      expect(fieldValue(last, '下一个节气'), contains('明年'));

      // ④ 表首日的前一天 1900-01-30 → **如实失败**（表外），不猜。
      final before = await run('kit.lunar', <String, Object>{'date': '1900-01-30'});
      expect(before.status, ToolStatus.failed);
      expect(before.card.failureReason, contains('1900-01-31'));
      expect(before.card.failureReason, contains('2100-12-31'));
      expect(before.card.fields, isEmpty);
    });

    test('**年末**（2026-12-25，冬至后、表内、无下一个节气）→ 不出现「表外」',
        () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2026-12-25',
      });
      expect(result.status, ToolStatus.ok);
      final text = textOf(result);
      expect(text, isNot(contains('表外')));
      expect(text, isNot(contains('没有节气')));
      // 有「所在节气」（= 引擎给的上一节气：冬至，已过 3 天）。
      expect(fieldValue(result, '节气'), '所在节气 · 冬至（已过 3 天）');
      // 下一个节气在明年。
      expect(fieldValue(result, '下一个节气'), contains('明年'));
    });

    test('结果卡可复制', () async {
      final result = await run('kit.lunar', <String, Object>{
        'date': '2026-11-22',
      });
      expect(result.status, ToolStatus.ok);
      final copy = result.card.actions.where((a) => a.id == 'copy');
      expect(copy, isNotEmpty);
      final payload = copy.first.payload;
      expect(payload['text'], isA<String>());
      expect('${payload['text']}', contains('农历'));
    });
  });

  group('kit.kinship', () {
    test('中文步进词：爸爸的哥哥 → 伯父', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '哥哥'],
      });
      expect(result.status, ToolStatus.ok);
      final text = textOf(result);
      expect(text, contains('伯父'));
      expect(text, contains('爸爸的哥哥'));
    });

    test('原子键链与中文链同口径（f,ob → 伯父）', () async {
      final byAtom = await run('kit.kinship', <String, Object>{
        'chain': <String>['f', 'ob'],
      });
      final byWord = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '哥哥'],
      });
      expect(byAtom.status, ToolStatus.ok);
      expect(byAtom.card.fields.first.value, byWord.card.fields.first.value);
    });

    test('「老公 / 老婆」与「丈夫 / 妻子」同口径（别名映射唯一）', () async {
      final byHusband = await run('kit.kinship', <String, Object>{
        'chain': <String>['丈夫'],
      });
      final byHusbandNick = await run('kit.kinship', <String, Object>{
        'chain': <String>['老公'],
      });
      final byWife = await run('kit.kinship', <String, Object>{
        'chain': <String>['妻子'],
      });
      final byWifeNick = await run('kit.kinship', <String, Object>{
        'chain': <String>['老婆'],
      });
      expect(byHusband.status, ToolStatus.ok);
      expect(byHusbandNick.status, ToolStatus.ok);
      expect(byWife.status, ToolStatus.ok);
      expect(byWifeNick.status, ToolStatus.ok);
      expect(byHusbandNick.card.fields.first.value, byHusband.card.fields.first.value);
      expect(byWifeNick.card.fields.first.value, byWife.card.fields.first.value);
      expect(byHusband.card.fields.first.value, '老公');
      expect(byWife.card.fields.first.value, '老婆');
    });

    test('**空段忽略**（有意归一化）：["f",""] 按 ["f"] 算', () async {
      final withBlank = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '', '  '],
      });
      final plain = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸'],
      });
      expect(withBlank.status, ToolStatus.ok);
      expect(plain.status, ToolStatus.ok);
      expect(withBlank.card.fields.first.value, plain.card.fields.first.value);
    });

    test('反向称呼也给得出（他该叫我什么）', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '哥哥'],
      });
      expect(result.status, ToolStatus.ok);
      final text = textOf(result);
      expect(text, contains('我该叫他'));
      expect(text, contains('他该叫我'));
    });

    test('长幼未知 → **多档**称呼（如实列全，不只给一档）', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '兄弟'],
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.fields.first.value, contains('伯父'));
      expect(result.card.fields.first.value, contains('叔叔'));
    });

    test('我方性别影响反向称呼（女 / 男）', () async {
      final female = await run('kit.kinship', <String, Object>{
        'chain': <String>['哥哥', '儿子'],
        'mySex': 'female',
      });
      final male = await run('kit.kinship', <String, Object>{
        'chain': <String>['哥哥', '儿子'],
        'mySex': 'male',
      });
      expect(female.status, ToolStatus.ok);
      expect(male.status, ToolStatus.ok);
      expect(female.card.fields[1].value, isNot(male.card.fields[1].value));
    });

    test('缺链 → 追问一次（needsInput）', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>[],
      });
      expect(result.status, ToolStatus.needsInput);
      expect(result.followUp, isA<MissingFieldFollowUp>());
      expect((result.followUp! as MissingFieldFollowUp).question, isNotEmpty);
    });

    test('**超 4 层** → 如实失败，不给空白', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '爸爸', '爸爸', '爸爸', '爸爸'],
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('层数'));
      expect(result.card.fields, isEmpty);
    });

    test('**词表外**（4 层祖先）→ 如实失败，不给空白', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['爸爸', '爸爸', '爸爸', '爸爸'],
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, isNotEmpty);
      expect(result.card.fields, isEmpty);
    });

    test('不认识的关系词 → 如实失败', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['外星亲戚'],
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不认识'));
      expect(result.card.fields, isEmpty);
    });

    test('结果卡可复制', () async {
      final result = await run('kit.kinship', <String, Object>{
        'chain': <String>['妈妈', '姐姐'],
      });
      expect(result.status, ToolStatus.ok);
      final copy = result.card.actions.where((a) => a.id == 'copy');
      expect(copy, isNotEmpty);
      expect('${copy.first.payload['text']}', contains('姨妈'));
    });
  });
}
