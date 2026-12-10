// ============================================================================
// test/agent/sleep_tools_test.dart —— 睡眠工具回归（P1-4）
// ----------------------------------------------------------------------------
//
// · sleep.add：跨午夜时长落库（23:30→07:00 = 450 分钟）；非法时刻 / 越界时长 /
// 未来日期拒绝不落库；
// · sleep.query：按日期取记录；空态如实报 0 条，不伪装；
// · sleep.update：改起床时刻重算时长；
// · sleep.delete：无确认单 → 不删（确认门）；有确认单 → 删除；
// · sleep.stats：区间条数 / 平均 / 变化；
// · 未接睡眠仓储（ToolServices.sleep = null）→ 工具如实失败，不伪装空库。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/sleep_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」。
const String kToday = '2026-12-09';

void main() {
  late InMemorySleepRepository sleep;
  late ToolExecutor executor;

  setUp(() {
    sleep = InMemorySleepRepository();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String? confirmationId, InMemorySleepRepository? repo}) =>
      ToolContext(
        services: ToolServices(
          ledger: InMemoryLedgerRepository(),
          expiry: InMemoryExpiryRepository(),
          todo: InMemoryTodoRepository(),
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
          sleep: repo ?? sleep,
        ),
        today: kToday,
        now: DateTime(2026, 12, 9, 9),
        confirmationId: confirmationId,
      );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String scope = 'sa',
    String? confirmationId,
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId),
      scope: ExecutionScope.message(scope),
    ),
  );

  Future<String> addOne({
    String bedtime = '23:30',
    String wakeTime = '07:00',
    String date = kToday,
    String scope = 'sa-add',
  }) async {
    final result = await run('sleep.add', <String, Object>{
      'bedtime': bedtime,
      'wakeTime': wakeTime,
      'date': date,
    }, scope: scope);
    expect(result.status, ToolStatus.ok);
    return result.data!['id'] as String;
  }

  group('sleep.add', () {
    test('跨午夜 23:30→07:00 落库 450 分钟', () async {
      final id = await addOne();
      final entry = await sleep.find(id);
      expect(entry, isNotNull);
      expect(entry!.minutes, 450);
      expect(entry.dateKey, kToday);
    });

    test('非法时刻拒绝不落库', () async {
      final result = await run('sleep.add', <String, Object>{
        'bedtime': '25:00',
        'wakeTime': '07:00',
        'date': kToday,
      });
      expect(result.status, isNot(ToolStatus.ok));
      expect(await sleep.list(), isEmpty);
    });

    test('时长 20 分钟拒绝不落库；未来日期拒绝不落库', () async {
      final short = await run('sleep.add', <String, Object>{
        'bedtime': '23:00',
        'wakeTime': '23:20',
        'date': kToday,
      }, scope: 'sa-short');
      expect(short.status, isNot(ToolStatus.ok));
      final future = await run('sleep.add', <String, Object>{
        'bedtime': '23:30',
        'wakeTime': '07:00',
        'date': '2026-12-10',
      }, scope: 'sa-future');
      expect(future.status, isNot(ToolStatus.ok));
      expect(await sleep.list(), isEmpty);
    });
  });

  group('sleep.query / sleep.stats', () {
    test('按日期取记录；空态如实报 0 条', () async {
      await addOne(scope: 'sa-q1');
      await addOne(date: '2026-12-08', scope: 'sa-q2');
      final result = await run('sleep.query', <String, Object>{
        'date': kToday,
      }, scope: 'sa-q3');
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 1);
      final empty = await run('sleep.query', <String, Object>{
        'date': '2026-12-01',
      }, scope: 'sa-q4');
      expect(empty.status, ToolStatus.ok);
      expect(empty.data, isNull, reason: '空态无 data，不伪装 0 条');
      expect(empty.card.summary, '这段时间没有睡眠记录');
    });

    test('stats：区间条数 / 平均 / 变化', () async {
      await addOne(bedtime: '23:30', wakeTime: '07:00', scope: 'sa-s1');
      await addOne(
        bedtime: '23:00',
        wakeTime: '07:30',
        date: '2026-12-08',
        scope: 'sa-s2',
      );
      final result = await run(
        'sleep.stats',
        <String, Object>{},
        scope: 'sa-s3',
      );
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 2);
      expect(result.data!['avgMinutes'], 480);
    });
  });

  group('sleep.update / sleep.delete', () {
    test('改起床时刻重算时长（07:00→08:00 = 510 分钟）', () async {
      final id = await addOne();
      final result = await run('sleep.update', <String, Object>{
        'id': id,
        'wakeTime': '08:00',
      }, scope: 'sa-u1');
      expect(result.status, ToolStatus.ok);
      expect((await sleep.find(id))!.minutes, 510);
    });

    test('删除无确认单 → confirmPending 不删；带确认单重入 → 删除', () async {
      final id = await addOne();
      final pending = await const SleepDeleteTool().execute(<String, Object>{
        'id': id,
      }, ctx());
      expect(pending.status, ToolStatus.confirmPending);
      expect(pending.followUp, isA<ConfirmFollowUp>());
      expect(await sleep.find(id), isNotNull);
      final confirmed = await const SleepDeleteTool().execute(
        <String, Object>{'id': id},
        ctx(
          confirmationId: (pending.followUp! as ConfirmFollowUp).confirmationId,
        ),
      );
      expect(confirmed.status, ToolStatus.ok);
      expect(await sleep.find(id), isNull);
    });
  });

  group('未接睡眠仓储', () {
    test('sleep = null → 工具如实失败，不伪装空库', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'sleep.query',
          args: <String, Object>{},
          ctx: ToolContext(
            services: ToolServices(
              ledger: InMemoryLedgerRepository(),
              expiry: InMemoryExpiryRepository(),
              todo: InMemoryTodoRepository(),
              weight: InMemoryWeightRepository(),
              kit: const TransitionalKitService(),
            ),
            today: kToday,
            now: DateTime(2026, 12, 9, 9),
          ),
          scope: ExecutionScope.message('sa-null'),
        ),
      );
      expect(result.status, isNot(ToolStatus.ok));
    });
  });
}
