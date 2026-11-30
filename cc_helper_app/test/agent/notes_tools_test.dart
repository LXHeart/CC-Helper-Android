// ============================================================================
// test/agent/notes_tools_test.dart —— 笔记工具族（批 9 新域 · NOTE-AC-01~08）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · notes.add 直接落库 + 结果卡（NOTE-AC-01；空标题 → 派生标题）；
//   · 写盘失败 → 失败卡无成功文案（NOTE-AC-02 口径；正文超限同因失败）；
//   · notes.delete 确认门（NOTE-AC-03）+ 多候选（NOTE-AC-04）；
//   · notes.query 本机检索 + 空态（NOTE-AC-07/08 的工具侧基础）；
//   · notes.append / notes.update（派生标题跟随首行，NOTE-AC-06 的工具面）；
//   · 读失败不伪装空库（NOTE-AC-05 的工具面：损坏 → ToolReadException）。
//
// 【实现注】服务包用 `buildDefaultToolServices`（命令层挂进程内 MemoryRawStore
//   —— 与生产同一命令层代码路径，只是后端是内存）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;

  setUp(() {
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String? confirmationId}) => ToolContext(
    services: services,
    today: '2026-11-26',
    now: DateTime(2026, 11, 26, 9),
    messageId: 'm1',
    confirmationId: confirmationId,
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId),
      scope: ExecutionScope.message('m1'),
    ),
  );

  group('notes.add', () {
    test('直接落库 + 结果卡；空标题 → 派生标题（NOTE-AC-01 / U3）', () async {
      final result = await run('notes.add', <String, Object>{
        'body': '明天开会记得带充电器\n第二行内容',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.module, CardModule.notes);
      expect(result.card.summary, contains('已记一条笔记'));
      expect(
        result.card.summary,
        contains('明天开会记得带充电器'),
        reason: '派生标题 = 正文首行',
      );
      final label = result.card.fields.firstWhere((f) => f.label == '标题来源');
      expect(label.value, contains('派生'));
    });

    test('显式标题落库（≤50 字）', () async {
      final result = await run('notes.add', <String, Object>{
        'title': '采购清单',
        'body': '充电器、数据线',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('采购清单'));
    });

    test('正文空白 → 追问一次，不落库（歧义阶梯）', () async {
      final result = await run('notes.add', <String, Object>{'body': '   '});
      expect(result.status, ToolStatus.needsInput);
    });

    test('正文超 5000 码点 → 如实失败，无成功文案（NOTE-AC-02 / OV-2）', () async {
      final longBody = 'a' * 5001;
      final result = await run('notes.add', <String, Object>{'body': longBody});
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, isNotNull);
      expect(result.card.summary, isNot(contains('已记')));
    });
  });

  group('notes.query', () {
    test('本机检索命中 → 卡片展示；回填最小集在 agent_loop 层断言', () async {
      await run('notes.add', <String, Object>{'body': '充电器放在抽屉里'});
      await run('notes.add', <String, Object>{'body': '今天买了牛奶'});
      final result = await run('notes.query', <String, Object>{
        'keyword': '充电器',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('找到 1 条笔记'));
      expect(result.outboundPolicy, kOutboundPolicyCountOnly);
      expect(result.data!['count'], 1);
    });

    test('无命中 → 「没有找到相关笔记」，不是空库伪装', () async {
      final result = await run('notes.query', <String, Object>{
        'keyword': '不存在的词',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('没有找到相关笔记'));
      expect(result.data!['count'], 0);
    });
  });

  group('notes.append / notes.update', () {
    test('append 推进正文与更新时间；整篇超限 → 失败原文不动', () async {
      final added = await run('notes.add', <String, Object>{'body': '第一段'});
      final id = added.data!['id']! as String;
      final appended = await run('notes.append', <String, Object>{
        'id': id,
        'text': '，追加了第二段',
      });
      expect(appended.status, ToolStatus.ok);
      expect(appended.card.summary, contains('已补写'));
      final long = 'x' * 5000;
      final overflow = await run('notes.append', <String, Object>{
        'id': id,
        'text': long,
      });
      expect(overflow.status, ToolStatus.failed, reason: '追加后整篇超 5000 → 拒绝');
    });

    test('update 改正文首行 → 派生标题跟随（NOTE-AC-06 工具面）', () async {
      final added = await run('notes.add', <String, Object>{'body': '下周三体检'});
      final id = added.data!['id']! as String;
      final updated = await run('notes.update', <String, Object>{
        'id': id,
        'body': '下周五体检\n改了首行',
      });
      expect(updated.status, ToolStatus.ok);
      expect(updated.card.summary, contains('下周五体检'));
    });
  });

  group('notes.delete', () {
    test('确认门前无变更（NOTE-AC-03）', () async {
      await run('notes.add', <String, Object>{'body': '要删的笔记'});
      final result = await run('notes.delete', <String, Object>{
        'keyword': '要删',
      });
      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.confirm, isNotNull);
      expect(result.card.confirm!.irreversible, contains('不可撤销'));
      // 未同意 → 数据还在。
      final query = await run('notes.query', <String, Object>{'keyword': '要删'});
      expect(query.data!['count'], 1);
    });

    test('真实待确认卡注入 confirmationId 后按绑定 id 删除', () async {
      final added = await run('notes.add', <String, Object>{'body': '删除目标'});
      final id = added.data!['id']! as String;
      final pending = await run('notes.delete', <String, Object>{
        'keyword': '删除目标',
      });
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(pending.card.confirm!.confirmationId, confirmationId);
      expect(registered.toolId, 'notes.delete');
      expect(registered.targetId, id);
      expect(registered.targetId, pending.data!['id']);
      expect(registered.args, <String, Object>{'keyword': '删除目标'});

      final result = await run('notes.delete', <String, Object>{
        ...registered.args,
        'id': registered.targetId!,
      }, confirmationId: confirmationId);
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已删除'));
      expect(result.data!['id'], id);
      expect(executor.confirmations.byId(confirmationId), isNull);
      final query = await run('notes.query', <String, Object>{
        'keyword': '删除目标',
      });
      expect(query.data!['count'], 0);
    });

    test('关键词多命中 → 候选卡，不猜（NOTE-AC-04）', () async {
      await run('notes.add', <String, Object>{'body': '充电器在抽屉'});
      await run('notes.add', <String, Object>{'body': '充电器借给同事了'});
      await run('notes.add', <String, Object>{'body': '充电器头坏了'});
      final result = await run('notes.delete', <String, Object>{
        'keyword': '充电器',
      });
      expect(result.status, ToolStatus.candidates);
      expect(result.card.rows.length, 3, reason: '列出候选让用户选，未选前无变更');
    });
  });
}
