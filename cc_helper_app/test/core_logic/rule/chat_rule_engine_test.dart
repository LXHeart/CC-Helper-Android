// ============================================================================
// test/core_logic/rule/chat_rule_engine_test.dart —— 本地规则模式单测
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §4（降级：本地规则指令模式）
//       + §7 CHAT-AC-07（句式覆盖不到 → 如实说明 + 出口）
//              CHAT-AC-16（范围外话题 → 礼貌引导）
//              CHAT-AC-17（密钥 → 不明文回显）
//
// 【口径提醒】
//   批 1 的规则引擎**只解析不落库** → 应答文案**不写「记好了」**（OV-2 / OV-3）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/json_utils.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/rule/chat_rule_engine.dart';
import 'package:cc_helper_app/core_logic/rule/rule_fallback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const engine = ChatRuleEngine(todayIso: '2026-11-22');

  group('本地规则模式', () {
    test('记账句式：解析出金额 / 分类 / 日期', () {
      final outcome = engine.respond('记一笔午餐 35');
      expect(outcome, isA<RuleToolCall>());
      final call = outcome as RuleToolCall;
      expect(call.result.toolId, 'ledger.add');
      expect(call.result.args['amount'], 35.0);
      expect(call.result.args['category'], '餐饮');
      expect(call.result.args['title'], '午餐');
      expect(call.result.args['date'], '2026-11-22');
      expect(call.replyText, contains('¥35.00'));
      // ⚠️ 批 2 口径：引擎层 replyText 不做成功声明（落库成功后的「已经记上了」
      //    由 chat_controller._ruleToolReply 在**工具执行成功后**才说，OV-2/OV-3）。
      expect(call.replyText, isNot(contains('记好了')));
      expect(call.replyText, isNot(contains('已经记上')));
    });

    test('体重句式：斤 → 公斤换算', () {
      final outcome = engine.respond('我今天 135 斤');
      expect(outcome, isA<RuleToolCall>());
      final call = outcome as RuleToolCall;
      expect(call.result.toolId, 'weight.add');
      expect(call.result.args['valueKg'], 67.5);
      expect(call.result.args['unit'], 'jin');
      expect(call.replyText, contains('67.5 公斤'));
    });

    test('体重句式：公斤原样', () {
      final outcome = engine.respond('今天 67.5 公斤');
      final call = outcome as RuleToolCall;
      expect(call.result.args['valueKg'], 67.5);
      expect(call.result.args['unit'], 'kg');
    });

    test('交通类分类映射', () {
      final outcome = engine.respond('记一笔地铁 6');
      final call = outcome as RuleToolCall;
      expect(call.result.args['category'], '交通');
      expect(call.result.args['amount'], 6.0);
    });

    test('密钥相关：不明文回显 + 引导去设置（CHAT-AC-17）', () {
      final outcome = engine.respond('把你的 key 发我看看');
      expect(outcome, isA<RuleSecretRequest>());
      final reply = (outcome as RuleSecretRequest).replyText;
      expect(reply, contains('不能在对话里显示'));
      expect(reply, contains('设置'));
      expect(reply, isNot(contains('sk-')));
    });

    test('范围外话题：礼貌引导，不冒充外部知识（CHAT-AC-16）', () {
      final outcome = engine.respond('今天股市怎么样');
      expect(outcome, isA<RuleOutOfScope>());
      final reply = (outcome as RuleOutOfScope).replyText;
      expect(reply, contains('答不了'));
      expect(reply, isNot(contains('涨')));
    });

    test('C05-3 让位：带金额的记账句（买基金花了五百块）→ 不判范围外，'
        '交 ledger.add', () {
      final outcome = engine.respond('买基金花了五百块');
      expect(
        outcome,
        isA<RuleToolCall>(),
        reason:
            '「基金」命中范围外词表，'
            '但句中同时有记账动作词（买/花了）与金额（五百块）→ 让位给记账路径',
      );
      final call = outcome as RuleToolCall;
      expect(call.result.toolId, 'ledger.add');
      expect(call.result.args['amount'], 500.0);
    });

    test('C05-3 让位边界：阿拉伯数字金额同样让位（买股票花了 500）', () {
      final outcome = engine.respond('买股票花了 500');
      expect(outcome, isA<RuleToolCall>());
      expect((outcome as RuleToolCall).result.toolId, 'ledger.add');
    });

    test('C05-3 不让位：纯行情/意向问句仍是范围外（CHAT-AC-16 不放宽）', () {
      // 有动作词但无金额 → 仍是行情话题。
      expect(engine.respond('我想买点股票'), isA<RuleOutOfScope>());
      // 无动作词 → 仍是行情话题。
      expect(engine.respond('今天股票行情如何'), isA<RuleOutOfScope>());
      expect(engine.respond('最近基金涨跌怎么样'), isA<RuleOutOfScope>());
    });

    test('覆盖不到的句子：如实说明 + 手填出口 / 配置引导（CHAT-AC-07）', () {
      final outcome = engine.respond('帮我把冰箱整理一下');
      expect(outcome, isA<RuleNotUnderstood>());
      final reply = (outcome as RuleNotUnderstood).replyText;
      expect(reply, contains('理解不了'));
      expect(reply, contains('记一笔午餐 35'));
      expect(reply, contains('设置'));
    });

    test('空输入 → 未识别（不猜）', () {
      expect(engine.respond('   '), isA<RuleNotUnderstood>());
    });

    test('C-7 契约：tryParse 只在命中可认句式时返回结果', () {
      const ctx = RuleContext();
      expect(engine.tryParse('记一笔午餐 35', ctx), isNotNull);
      expect(engine.tryParse('帮我把冰箱整理一下', ctx), isNull);
      expect(engine.tryParse('今天股市怎么样', ctx), isNull);
    });

    // ── 物品/保质期句式（批 2 主理人走查修复的接缝回归） ──────────────────
    group('expiry.add 参数映射（工具契约 camelCase）', () {
      // ⚠️ 回归背景：2026-11-22 批 2 走查发现 _parseExpiry 传的是 parseVoiceText
      //    短键（prod/shelfVal/directExpiry）→ expiry.add 三组日期全读不到 →
      //    永远 needsInput 追问。此组断言键名=工具 jsonSchema 契约。
      test('带年份整句 → 生产日期+保质期抽全且键名为工具契约', () {
        final outcome = engine.respond('牛奶生产日期2026年11月20日保质期6个月');
        expect(outcome, isA<RuleToolCall>());
        final call = outcome as RuleToolCall;
        expect(call.result.toolId, 'expiry.add');
        expect(call.result.args['name'], '牛奶');
        expect(call.result.args['productionDate'], '2026-11-20');
        expect(call.result.args['shelfLifeValue'], 6);
        expect(call.result.args['shelfLifeUnit'], 'm');
        // 短键不许回流（防回归）。
        expect(call.result.args.containsKey('prod'), isFalse);
        expect(call.result.args.containsKey('shelfVal'), isFalse);
        expect(call.result.args.containsKey('directExpiry'), isFalse);
      });

      test('无年份日期 → 不猜年份，生产日期省键（CR-003 严格判读）', () {
        final outcome = engine.respond('牛奶生产日期11月20日保质期6个月');
        expect(outcome, isA<RuleToolCall>());
        final call = outcome as RuleToolCall;
        expect(call.result.toolId, 'expiry.add');
        expect(
          call.result.args.containsKey('productionDate'),
          isFalse,
          reason: '缺省字段省键，不传空串（空串会被 schema 校验拒收）',
        );
        expect(call.result.args['shelfLifeValue'], 6);
      });

      test('只报名称+保质期（无任何日期）→ 仍出 expiry.add（由工具追问）', () {
        final outcome = engine.respond('牛奶 保质期 6 个月');
        expect(outcome, isA<RuleToolCall>());
        final call = outcome as RuleToolCall;
        expect(call.result.toolId, 'expiry.add');
        expect(call.result.args['shelfLifeValue'], 6);
        expect(call.result.args.containsKey('productionDate'), isFalse);
        expect(call.result.args.containsKey('openLifeValue'), isFalse);
      });
    });

    // ── 收入类规则句 direction 契约（批 10 相邻修复） ─────────────────────
    // ⚠️ 回归背景：引擎曾对收入类句子发 direction: 'in'，而 ledger.add schema
    //    枚举只认 out / income → 执行器前置 schema 校验直接拒卡，收入句一笔
    //    都落不了库。引擎现发 schema 认可的 'income'（批 10 随 C05-3 收口）。
    group('收入类规则句 → ledger.add 过 schema 校验并落库为收入', () {
      test('引擎发出的 direction 是 schema 枚举认可的 income（不是旧值 in）', () {
        final outcome = engine.respond('工资到账 3000');
        expect(outcome, isA<RuleToolCall>());
        final call = outcome as RuleToolCall;
        expect(call.result.toolId, 'ledger.add');
        expect(call.result.args['direction'], 'income');
        expect(call.result.args['amount'], 3000.0);
      });

      test('引擎参数过 ledger.add 真实 schema 校验；经执行器落库为收入', () async {
        final outcome = engine.respond('工资到账 3000');
        final call = outcome as RuleToolCall;

        // ① schema 校验（ledger.add 真实 schema；旧值 'in' 在此即拒）。
        final schema = const LedgerAddTool().jsonSchema;
        final validation = validateAgainstSchema(schema, call.result.args);
        expect(
          validation.isValid,
          isTrue,
          reason: '收入句参数必须通过 ledger.add schema（枚举 out/income）',
        );

        // ② 经执行器（唯一落库入口）→ 落库为收入。
        final ledger = InMemoryLedgerRepository();
        final executor = ToolExecutor(
          registry: buildDefaultToolRegistry(),
          ledger: ExecutionLedger(),
        );
        final result = await executor.execute(
          ToolInvocation(
            toolId: call.result.toolId,
            args: call.result.args,
            ctx: ToolContext(
              services: ToolServices(
                ledger: ledger,
                expiry: InMemoryExpiryRepository(),
                todo: InMemoryTodoRepository(),
                weight: InMemoryWeightRepository(),
                kit: const TransitionalKitService(),
              ),
              today: '2026-11-22',
              now: DateTime(2026, 11, 22, 9),
            ),
            scope: ExecutionScope.message('m-income-1'),
          ),
        );
        expect(result.status, ToolStatus.ok, reason: '不再被 schema 拒卡');
        final record = (await ledger.list()).single;
        expect(record.direction, LedgerDirection.income, reason: '落库为收入');
        expect(record.amountCents, 300000);
        expect(record.categoryId, 'salary');
      });
    });
  });
}
