// ============================================================================
// test/agent/todo_tools_v2_test.dart —— todo.add / todo.update 的批 9 参数
// ----------------------------------------------------------------------------
// 【覆盖】
//   · D00b / TOOL-AC-26：相对日期客户端换算（明天 → D+1；昨天 → D-1；
//     后天 → D+2），落库不依赖模型心算；
//   · CHAT-AC-38：词表外说法（「下下周」）→ 追问一次，未答不落库；
//   · U6：截止时刻需日期（只有时刻没有日期 → 追问，不猜日期）；
//   · 提醒参数闭集：offset 档 / custom 日期时刻 / off / 非法 → 稳定失败；
//   · 卡片时刻附显（TOOL-AC-10 修订）+ 提醒配置行；
//   · 提醒参数经 S1 命令层落库（v2 字段随同一份校验写入）。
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
  late ToolServices services;
  late ToolExecutor executor;
  late InMemoryTodoRepository repo;
  var scopeSeq = 0;

  setUp(() {
    repo = InMemoryTodoRepository();
    services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: repo,
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    scopeSeq = 0;
  });

  ToolContext ctx() => ToolContext(
    services: services,
    today: '2026-11-26',
    now: DateTime(2026, 11, 26, 10),
    messageId: 'm$scopeSeq',
  );

  Future<ToolResult> run(String toolId, Map<String, Object> args) {
    scopeSeq += 1;
    return executor.execute(
      ToolInvocation(
        toolId: toolId,
        args: args,
        ctx: ctx(),
        scope: ExecutionScope.message('m$scopeSeq'),
      ),
    );
  }

  group('D00b · 相对日期客户端换算（TOOL-AC-26）', () {
    test('①「明天」→ 到期 = D+1，卡片与落库一致', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '领外卖',
        'dueDate': '明天',
      });
      expect(result.status, ToolStatus.ok);
      final all = await repo.list();
      expect(
        all.single.dueDate,
        '2026-11-27',
        reason: '设备今天 2026-11-26 → 明天 D+1',
      );
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-27',
      );
    });

    test('③「后天」→ 到期 = D+2', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '取快递',
        'dueDate': '后天',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.dueDate, '2026-11-28');
    });

    test('「下下周」词表外 → 追问一次具体日期，未答不落库（CHAT-AC-38 / OV-5）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '交报告',
        'dueDate': '下下周',
      });
      expect(result.status, ToolStatus.needsInput, reason: '不猜：追问一次');
      expect(result.card.summary, isNot(contains('已加')));
      expect((await repo.list()), isEmpty, reason: '未答不落库');
    });

    test('显式 YYYY-MM-DD 原样放行（模型算好的日期也走同一校验口）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '体检',
        'dueDate': '2026-12-01',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.dueDate, '2026-12-01');
    });

    test('不存在的日期（2 月 30 日）→ 追问，不静默改（OV-5）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '体检',
        'dueDate': '2026-02-30',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((await repo.list()), isEmpty);
    });

    test('ledger.add 的「昨天」→ 业务日期 = D-1（TOOL-AC-26 ②）', () async {
      final ledger = services.ledger;
      final result = await run('ledger.add', <String, Object>{
        'amount': 20.0,
        'category': '餐饮',
        'date': '昨天',
      });
      expect(result.status, ToolStatus.ok);
      final records = await ledger.list();
      expect(records.single.dateKey, '2026-11-25', reason: '昨天 = D-1');
    });
  });

  group('U6 · 截止时刻与提醒参数', () {
    test('dueTime + dueDate 一起落库；卡片时刻附显（TOOL-AC-10 修订）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
      });
      expect(result.status, ToolStatus.ok);
      final saved = (await repo.list()).single;
      expect(saved.dueTime, '19:00');
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-28 19:00',
      );
    });

    test('H:mm 宽容补零（7:05 → 07:05）', () async {
      await run('todo.add', <String, Object>{
        'title': '服药',
        'dueDate': '2026-11-28',
        'dueTime': '7:05',
      });
      expect((await repo.list()).single.dueTime, '07:05');
    });

    test('只有时刻没有日期 → 追问一次（截止时刻需日期，不猜）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueTime': '19:00',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((await repo.list()), isEmpty, reason: '未答不落库');
    });

    test('时刻格式非法 → 如实失败', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'dueTime': '晚上七点',
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('HH:mm'));
    });

    test('提醒 offset 档落库（reminderMode=offset + reminderOffset=10m）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '取快递',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
        'reminderMode': 'offset',
        'reminderOffset': '10m',
        'reminderSound': 'silent',
      });
      expect(result.status, ToolStatus.ok);
      final reminder = (await repo.list()).single.reminder!;
      expect(reminder['mode'], 'offset');
      expect(reminder['offset'], '10m');
      expect(reminder['sound'], 'silent');
      expect(
        result.card.fields.firstWhere((f) => f.label == '提醒').value,
        contains('10 分钟'),
      );
    });

    test('提醒 custom（实际日期 + 时刻）落库', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'reminderMode': 'custom',
        'reminderDate': '2026-11-28',
        'reminderTime': '18:30',
      });
      final reminder = (await repo.list()).single.reminder!;
      expect(reminder['mode'], 'custom');
      expect((reminder['customAt']! as Map)['dateKey'], '2026-11-28');
      expect((reminder['customAt']! as Map)['time'], '18:30');
    });

    test('提醒 off（显式关闭）与未指定区分：off 照存；未指定落 AD-018 默认配置（B04-1）', () async {
      await run('todo.add', <String, Object>{
        'title': '关闭提醒的一条',
        'dueDate': '2026-11-28',
        'reminderMode': 'off',
      });
      await run('todo.add', <String, Object>{
        'title': '没配提醒的一条',
        'dueDate': '2026-11-28',
      });
      final all = await repo.list();
      final off = all.firstWhere((t) => t.title == '关闭提醒的一条');
      final none = all.firstWhere((t) => t.title == '没配提醒的一条');
      expect(off.reminder!['mode'], 'off', reason: '显式关闭 = mode off');
      // ⚠️ B04-1（AD-018）：新建未指定提醒 → 落默认配置（不再是 null）；
      //   null 只属于迁移存量（零追发，AD-029②）。
      expect(none.reminder!['mode'], 'default', reason: '新建默认提醒配置（AD-018）');
    });

    test('offset 缺提前档 / 枚举外 → 稳定失败（不落库）', () async {
      final missing = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'reminderMode': 'offset',
      });
      expect(missing.status, ToolStatus.failed);
      expect(missing.card.failureReason, contains('提前档'));
      final badMode = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'reminderMode': 'whenever',
      });
      expect(badMode.status, ToolStatus.failed);
      expect((await repo.list()), isEmpty, reason: '两次都未落库');
    });

    test('todo.update 改提醒配置（不改截止 → 语义上 revision 不动的入口面）', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'reminderMode': 'atDeadline',
      });
      expect(result.status, ToolStatus.ok);
      final saved = await repo.find(target.id);
      expect(saved!.reminder!['mode'], 'atDeadline');
      expect(saved.dueTime, '19:00', reason: '未提及的字段保持原样');
    });

    test('todo.update 的到期日也走相对词换算', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueDate': '明天',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.find(target.id))!.dueDate, '2026-11-27');
    });
  });
}
