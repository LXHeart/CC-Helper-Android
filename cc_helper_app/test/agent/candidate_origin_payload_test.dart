// ============================================================================
// test/agent/candidate_origin_payload_test.dart —— 候选行 payload 来源改造回归
// （B05-1 / C03-1 · 批 10：多候选卡「确定」按原工具重放）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · ledger / weight / notes 三个共享 resolveTarget 产出的候选行 payload 携带
//     `originToolId`（发起工具 id）与 `originArgs`（原始参数，剥离目标字段
//     id / keyword / name / title / date —— 与聊天侧 candidateReplayOf 的
//     防御性剥离同一张表）；
//   · 按 `{…originArgs, 'id': 选中项}` 重放 → 命中**正确工具**并按原语义生效
//     （ledger.update 真改金额、weight.update 真改克数、notes.append 真追加，
//     另一条候选不受影响）。
// 【已知口径（登记，不在本批修）】
//   · notes.update 的 `title` 兼作选择器 → 按｢目标字段｣剥离后，经候选卡重放
//     的 notes.update 只剩 {id} → 工具如实报「缺要改的内容」；聊天侧同口径。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」。
const String kToday = '2026-11-22';

void main() {
  late InMemoryLedgerRepository ledgerRepo;
  late InMemoryWeightRepository weightRepo;
  late ToolServices services;
  late ToolExecutor executor;

  setUp(() {
    ledgerRepo = InMemoryLedgerRepository();
    weightRepo = InMemoryWeightRepository();
    services = ToolServices(
      ledger: ledgerRepo,
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: weightRepo,
      kit: const TransitionalKitService(),
    );
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx() => ToolContext(
    services: services,
    today: kToday,
    now: DateTime(2026, 11, 22, 9),
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String scope = 'cp',
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(),
      scope: ExecutionScope.message(scope),
    ),
  );

  Map<String, Object> originArgsOfRow(CardRow row) =>
      Map<String, Object>.of(row.payload['originArgs']! as Map<String, Object>);

  group('ledger 候选行 payload（resolveTarget 共享产出）', () {
    test('originToolId=发起工具；keyword 剥离、amount 载荷保留；'
        '按原工具重放只改选中那条', () async {
      await ledgerRepo.add(
        const LedgerRecord(
          id: 'L1',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: kToday,
          note: '午饭',
        ),
      );
      await ledgerRepo.add(
        const LedgerRecord(
          id: 'L2',
          amountCents: 2000,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: kToday,
          note: '咖啡',
        ),
      );

      final result = await run('ledger.update', <String, Object>{
        'keyword': '餐饮',
        'amount': 99.99,
      }, scope: 'cp-ledger');
      expect(result.status, ToolStatus.candidates);
      expect(result.card.rows, hasLength(2));

      final row = result.card.rows.first; // repo 排序：L1 在前
      expect(row.payload['id'], 'L1');
      expect(
        row.payload['originToolId'],
        'ledger.update',
        reason: '携带发起工具 id，供「确定」按原工具重放',
      );
      final originArgs = originArgsOfRow(row);
      expect(originArgs.containsKey('keyword'), isFalse, reason: '目标字段剥离');
      expect(originArgs['amount'], 99.99, reason: '业务载荷保留');

      // 重放：{…originArgs, id: 选中项} → 命中 ledger.update，而非删除。
      final replay = await run(
        row.payload['originToolId']! as String,
        <String, Object>{...originArgs, 'id': row.payload['id']!},
        scope: 'cp-ledger-replay',
      );
      expect(replay.status, ToolStatus.ok);
      final records = await ledgerRepo.list();
      final updated = records.firstWhere((r) => r.id == 'L1');
      expect(updated.amountCents, 9999);
      expect(updated.edited, isTrue, reason: '走的是 ledger.update（重放命中正确工具）');
      expect(
        records.firstWhere((r) => r.id == 'L2').amountCents,
        2000,
        reason: '另一条候选不受影响',
      );
    });
  });

  group('weight 候选行 payload（同日多记录）', () {
    test('originToolId=发起工具；date 选择器剥离、value 载荷保留；'
        '按原工具重放只改选中那条', () async {
      await weightRepo.add(
        const WeightEntry(id: 'W1', grams: 70000, dateKey: kToday),
      );
      await weightRepo.add(
        const WeightEntry(id: 'W2', grams: 68000, dateKey: kToday),
      );

      final result = await run('weight.update', <String, Object>{
        'date': kToday,
        'value': 66.5,
      }, scope: 'cp-weight');
      expect(result.status, ToolStatus.candidates);
      expect(result.card.rows, hasLength(2));

      final row = result.card.rows.first; // 同日按 id 倒序：W2 在前
      expect(row.payload['id'], 'W2');
      expect(row.payload['originToolId'], 'weight.update');
      final originArgs = originArgsOfRow(row);
      expect(originArgs.containsKey('date'), isFalse, reason: '目标字段剥离');
      expect(originArgs['value'], 66.5, reason: '业务载荷保留');

      final replay = await run(
        row.payload['originToolId']! as String,
        <String, Object>{...originArgs, 'id': row.payload['id']!},
        scope: 'cp-weight-replay',
      );
      expect(replay.status, ToolStatus.ok);
      final entries = await weightRepo.list();
      final updated = entries.firstWhere((e) => e.id == 'W2');
      expect(updated.grams, 66500, reason: 'weight.update 真改了选中记录');
      expect(
        entries.firstWhere((e) => e.id == 'W1').grams,
        70000,
        reason: '另一条候选不受影响',
      );
    });
  });

  group('notes 候选行 payload（关键词多命中）', () {
    test('originToolId=发起工具；keyword/title 剥离；append 的 text 载荷保留；'
        '按原工具重放只改选中那条', () async {
      final notesServices = buildDefaultToolServices();
      final notesExecutor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      final notesCtx = ToolContext(
        services: notesServices,
        today: kToday,
        now: DateTime(2026, 11, 22, 9),
      );
      Future<ToolResult> runNotes(
        String toolId,
        Map<String, Object> args, {
        String scope = 'cpn',
      }) => notesExecutor.execute(
        ToolInvocation(
          toolId: toolId,
          args: args,
          ctx: notesCtx,
          scope: ExecutionScope.message(scope),
        ),
      );

      final add1 = await notesServices.notesCommands!.add(
        title: '充电器A',
        body: '桌上白色充电器',
        source: 'manual',
      );
      final add2 = await notesServices.notesCommands!.add(
        title: '充电器B',
        body: '包里备用充电器',
        source: 'manual',
      );
      final id1 =
          ((add1.data! as Map<String, dynamic>)['note']! as Map)['id']!
              as String;
      final id2 =
          ((add2.data! as Map<String, dynamic>)['note']! as Map)['id']!
              as String;

      final result = await runNotes('notes.append', <String, Object>{
        'keyword': '充电器',
        'text': '（补充）',
      }, scope: 'cpn-notes');
      expect(result.status, ToolStatus.candidates);
      expect(result.card.rows, hasLength(2));

      final row = result.card.rows.firstWhere((r) => r.payload['id'] == id2);
      expect(row.payload['originToolId'], 'notes.append');
      final originArgs = originArgsOfRow(row);
      expect(originArgs.containsKey('keyword'), isFalse, reason: '目标字段剥离');
      expect(originArgs['text'], '（补充）', reason: '业务载荷保留');

      final replay = await runNotes(
        row.payload['originToolId']! as String,
        <String, Object>{...originArgs, 'id': id2},
        scope: 'cpn-notes-replay',
      );
      expect(replay.status, ToolStatus.ok);
      final state = await notesServices.notesCommands!.store.loadState();
      expect(
        state.notes.firstWhere((n) => n.id == id2).body,
        contains('（补充）'),
        reason: 'notes.append 真追加到选中笔记',
      );
      expect(
        state.notes.firstWhere((n) => n.id == id1).body,
        isNot(contains('（补充）')),
        reason: '另一条候选不受影响',
      );
    });

    test('notes.update 的 title 兼作选择器 → originArgs 一律剥离（登记口径）', () async {
      final notesServices = buildDefaultToolServices();
      final notesExecutor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      final notesCtx = ToolContext(
        services: notesServices,
        today: kToday,
        now: DateTime(2026, 11, 22, 9),
      );
      await notesServices.notesCommands!.add(
        title: '充电器A',
        body: '桌上白色充电器',
        source: 'manual',
      );
      await notesServices.notesCommands!.add(
        title: '充电器B',
        body: '包里备用充电器',
        source: 'manual',
      );
      final result = await notesExecutor.execute(
        ToolInvocation(
          toolId: 'notes.update',
          args: <String, Object>{'keyword': '充电器', 'title': '新标题'},
          ctx: notesCtx,
          scope: ExecutionScope.message('cpn-upd'),
        ),
      );
      expect(result.status, ToolStatus.candidates);
      for (final row in result.card.rows) {
        final originArgs = originArgsOfRow(row);
        expect(originArgs.containsKey('keyword'), isFalse);
        expect(
          originArgs.containsKey('title'),
          isFalse,
          reason:
              'title 兼作选择器 → 按目标字段剥离（已知口径：'
              '经候选卡重放的 notes.update 只剩 id，由工具如实报缺参）',
        );
      }
    });
  });
}
