// ============================================================================
// test/agent/l1_kit_service_tools_test.dart —— L1KitService 桥接层回归
// （B06-1 / C04-2 / B06-2：时间戳位数规则 / 进制支持集 / 随机候选管线）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · B06-1：to_date 不再硬传 unit:'s' —— 按 L1 位数规则解析（≤10 位按秒、
//     >10 位按毫秒），note 披露本次单位（13 位毫秒时间戳不再算错日期）；
//   · C04-2：进制域检查对齐 devRadixBases（2/8/10/16/32/36），fromBase=3
//     报「只支持…」而非误导的「不是 3 进制能表示的数」；fromBase 缺失 /
//     不可解析 → 如实报错，不静默折缺省 10；
//   · B06-2：random_pick 接 kitPrepareCandidates（去重 → 上限裁剪并披露），
//     「换一个」如实披露重抽不保证换得掉；同种子可复现。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/l1_kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart' show kitYmd;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const service = L1KitService();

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
      // ⚠️ 生产绑定同款（persisted_data 的 kit = L1KitService）；
      //   六基础族全量换挂归 S10-7，本文件只钉本批三处修复。
      kit: const L1KitService(),
    ),
    today: '2026-11-22',
    now: DateTime(2026, 11, 22, 9),
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String scope = 'k1',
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

  group('B06-1 · kit.text timestamp to_date（L1 位数规则，不硬传 unit）', () {
    test('13 位毫秒时间戳 → 按毫秒解析出正确日期（旧实现 ×1000 算成公元 5 万年）', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'timestamp',
        'direction': 'to_date',
        'value': '1766880000000',
      }, scope: 'k-ts-1');
      expect(result.status, ToolStatus.ok);
      final expected = kitYmd(
        DateTime.fromMillisecondsSinceEpoch(1766880000000),
      );
      expect(
        result.card.fields.first.value,
        expected,
        reason: '13 位 → 毫秒；不再被强制按秒乘 1000',
      );
      expect(disclosuresOf(result), contains('按毫秒解析'));
    });

    test('10 位秒级时间戳 → 按秒解析，note 披露单位', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'timestamp',
        'direction': 'to_date',
        'value': '1600000000',
      }, scope: 'k-ts-2');
      expect(result.status, ToolStatus.ok);
      final expected = kitYmd(
        DateTime.fromMillisecondsSinceEpoch(1600000000000),
      );
      expect(result.card.fields.first.value, expected);
      expect(disclosuresOf(result), contains('按秒解析'));
    });

    test('非数字 → 如实失败（位数规则不猜）', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'timestamp',
        'direction': 'to_date',
        'value': '12ab34',
      }, scope: 'k-ts-3');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('时间戳'));
    });
  });

  group('C04-2 · kit.text radix（进制域对齐 devRadixBases；不静默折缺省）', () {
    test('fromBase=3 → 报「进制只支持 2/8/10/16/32/36」，不再误导为数值问题', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'radix',
        'value': '10',
        'fromBase': 3,
        'toBase': 10,
      }, scope: 'k-rd-1');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('进制只支持 2/8/10/16/32/36'));
      expect(
        result.card.failureReason,
        isNot(contains('能表示的数')),
        reason: '不支持该进制 ≠ 数值表示不了',
      );
    });

    test('fromBase / toBase 缺失 → 追问一次，不按缺省 10/16 「成功」', () async {
      final result = await run('kit.text', <String, Object>{
        'action': 'radix',
        'value': '1010',
      }, scope: 'k-rd-2');
      expect(result.status, ToolStatus.needsInput);
      expect(
        (result.followUp! as MissingFieldFollowUp).question,
        contains('2、8、10、16、32、36'),
      );
    });

    test('支持集内的转换照常可用（16→10、10→32、10→2）', () async {
      final hex = await run('kit.text', <String, Object>{
        'action': 'radix',
        'value': 'FF',
        'fromBase': 16,
        'toBase': 10,
      }, scope: 'k-rd-3');
      expect(hex.status, ToolStatus.ok);
      expect(hex.card.fields.first.value, '255');

      final b32 = await run('kit.text', <String, Object>{
        'action': 'radix',
        'value': '255',
        'fromBase': 10,
        'toBase': 32,
      }, scope: 'k-rd-4');
      expect(b32.status, ToolStatus.ok);
      expect(b32.card.fields.first.value, '7V');

      final bin = await run('kit.text', <String, Object>{
        'action': 'radix',
        'value': '5',
        'fromBase': 10,
        'toBase': 2,
      }, scope: 'k-rd-5');
      expect(bin.status, ToolStatus.ok);
      expect(bin.card.fields.first.value, '101');
    });
  });

  group('B06-2 · randomPick（kitPrepareCandidates 管线 + 如实披露）', () {
    test('重复候选只算一次：5 个（含重复）→ note 披露去重为 3 个', () {
      final outcome = service.randomPick(
        options: <String>['甲', '乙', '甲', '乙', '丙'],
        seed: 7,
      );
      expect(outcome.ok, isTrue);
      expect(const <String>['甲', '乙', '丙'].contains(outcome.value), isTrue);
      expect(outcome.note, contains('重复候选只算一次（5 → 3 个）'));
    });

    test('候选超 20 → 只取前 20 参与并在 note 披露裁剪', () {
      final options = <String>[for (var i = 1; i <= 25; i++) '选项$i'];
      final outcome = service.randomPick(options: options, seed: 11);
      expect(outcome.ok, isTrue);
      expect(
        options.take(20).contains(outcome.value),
        isTrue,
        reason: '抽取只发生在参与的前 20 个候选里',
      );
      expect(outcome.note, contains('超出上限只取前 20 个参与抽取'));
      expect(outcome.note, contains('候选共 25 个'));
    });

    test('无种子 → note 如实披露「换一个」是重抽、不保证换得掉', () {
      final outcome = service.randomPick(options: <String>['甲', '乙', '丙']);
      expect(outcome.ok, isTrue);
      expect(outcome.note, contains('换一个'));
      expect(outcome.note, contains('不保证换到不同的项'));
    });

    test('同种子可复现（去重后的候选序列同种子同结果）', () {
      final a = service.randomPick(
        options: <String>['甲', '乙', '甲', '丙'],
        seed: 42,
      );
      final b = service.randomPick(
        options: <String>['甲', '乙', '甲', '丙'],
        seed: 42,
      );
      expect(a.value, b.value);
    });

    test('空候选 → 如实失败', () {
      final outcome = service.randomPick(options: <String>[]);
      expect(outcome.ok, isFalse);
    });
  });
}
