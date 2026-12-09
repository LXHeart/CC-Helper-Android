// ============================================================================
// test/agent/notes_tags_test.dart —— P1-6 笔记升级：全文检索 + 标签 + 附件摘要
// ----------------------------------------------------------------------------
//
// · notes.add / notes.update 带标签落库；非法标签（超 3 个 / 超 10 字 /
// 重名）整次拒绝、不静默丢标签；
// · notes.query 全文检索：多词分词 AND；关键词命中标签 / 附件摘要；
// `tag` 参数精确筛选标签；回填仍是 countOnly 最小集；
// · notes.attachSummary：追加摘要（换行接续）、超 2000 字拒绝原文不动、
// 不改正文；
// · 命令层标签管理：renameTag（改名作用于全部带该标签的笔记；重名拒绝）、
// removeTag（只摘标签、不删笔记）；
// · 100 条笔记检索耗时（P1-6 验收：100 条内秒回）。
//
// 服务包用 `buildDefaultToolServices`（命令层挂进程内 MemoryRawStore
// —— 与生产同一命令层代码路径，只是后端是内存）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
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

  // ⚠️ 执行器对「同一消息作用域 + 同工具 + 同参数」做幂等回放（TOOL-AC-21）：
  //   同一作用域里改完再查同一条件会复述旧结果 → 每次调用换新作用域，
  //   模拟真实对话里每条消息各走一次执行。
  var scopeSeq = 0;

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId),
      scope: ExecutionScope.message('m${scopeSeq++}'),
    ),
  );

  group('notes.add / notes.update 标签', () {
    test('add 带标签落库；query 按标签筛到', () async {
      final added = await run('notes.add', <String, Object>{
        'body': '牛奶 2026-12-01 过期',
        'tags': <String>['购物', '冰箱'],
      });
      expect(added.status, ToolStatus.ok);
      expect(added.card.summary, contains('已记一条笔记'));
      final byTag = await run('notes.query', <String, Object>{'tag': '冰箱'});
      expect(byTag.data!['count'], 1);
      final other = await run('notes.query', <String, Object>{'tag': '工作'});
      expect(other.data!['count'], 0);
    });

    test('add 超 3 个标签 → 如实失败，不落库', () async {
      final result = await run('notes.add', <String, Object>{
        'body': '标签太多',
        'tags': <String>['一', '二', '三', '四'],
      });
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('最多 3 个标签'));
      final query = await run('notes.query', <String, Object>{
        'keyword': '标签太多',
      });
      expect(query.data!['count'], 0);
    });

    test('add 标签超 10 字 / 重名 → 如实失败', () async {
      final long = await run('notes.add', <String, Object>{
        'body': '标签太长',
        'tags': <String>['一二三四五六七八九十一'],
      });
      expect(long.status, ToolStatus.failed);
      final dup = await run('notes.add', <String, Object>{
        'body': '标签重名',
        'tags': <String>['购物', '购物'],
      });
      expect(dup.status, ToolStatus.failed);
    });

    test('update 改标签组；空数组 = 清空全部标签', () async {
      final added = await run('notes.add', <String, Object>{
        'body': '要改标签的笔记',
        'tags': <String>['旧标签'],
      });
      final id = added.data!['id']! as String;
      final updated = await run('notes.update', <String, Object>{
        'id': id,
        'tags': <String>['新标签'],
      });
      expect(updated.status, ToolStatus.ok);
      expect(
        await run('notes.query', <String, Object>{
          'tag': '新标签',
        }).then((r) => r.data!['count']),
        1,
      );
      expect(
        await run('notes.query', <String, Object>{
          'tag': '旧标签',
        }).then((r) => r.data!['count']),
        0,
      );
      final cleared = await run('notes.update', <String, Object>{
        'id': id,
        'tags': <String>[],
      });
      expect(cleared.status, ToolStatus.ok);
      expect(
        await run('notes.query', <String, Object>{
          'tag': '新标签',
        }).then((r) => r.data!['count']),
        0,
      );
    });
  });

  group('notes.query 全文检索（P1-6）', () {
    test('多词分词 AND：两个词都命中才算', () async {
      await run('notes.add', <String, Object>{'body': '牛奶放在冰箱上层'});
      await run('notes.add', <String, Object>{'body': '牛奶已经喝完了'});
      final both = await run('notes.query', <String, Object>{
        'keyword': '牛奶 冰箱',
      });
      expect(both.data!['count'], 1);
      final one = await run('notes.query', <String, Object>{'keyword': '牛奶'});
      expect(one.data!['count'], 2);
    });

    test('关键词命中标签与附件摘要', () async {
      final added = await run('notes.add', <String, Object>{
        'body': '随手记',
        'tags': <String>['报销'],
      });
      final id = added.data!['id']! as String;
      await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': '发票金额 128 元',
      });
      expect(
        await run('notes.query', <String, Object>{
          'keyword': '报销',
        }).then((r) => r.data!['count']),
        1,
      );
      expect(
        await run('notes.query', <String, Object>{
          'keyword': '发票',
        }).then((r) => r.data!['count']),
        1,
      );
    });

    test('关键词 + 标签叠加筛选；回填仍是 countOnly 最小集', () async {
      await run('notes.add', <String, Object>{
        'body': '周报草稿',
        'tags': <String>['工作'],
      });
      await run('notes.add', <String, Object>{
        'body': '周报终稿',
        'tags': <String>['生活'],
      });
      final result = await run('notes.query', <String, Object>{
        'keyword': '周报',
        'tag': '工作',
      });
      expect(result.data!['count'], 1);
      expect(result.outboundPolicy, kOutboundPolicyCountOnly);
    });
  });

  group('notes.attachSummary 附件摘要（P1-6）', () {
    test('追加摘要；二次追加换行接续；正文不动', () async {
      final added = await run('notes.add', <String, Object>{'body': '会议白板'});
      final id = added.data!['id']! as String;
      final first = await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': '白板第一行',
      });
      expect(first.status, ToolStatus.ok);
      expect(first.card.summary, contains('已追加附件摘要'));
      final second = await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': '白板第二行',
      });
      expect(second.status, ToolStatus.ok);
      final total = second.card.fields.firstWhere((f) => f.label == '摘要总字数');
      expect(total.value, '11', reason: '白板第一行 5 字 + 换行 1 字 + 白板第二行 5 字');
    });

    test('摘要追加后超 2000 字 → 拒绝，原文不动', () async {
      final added = await run('notes.add', <String, Object>{'body': '长摘要目标'});
      final id = added.data!['id']! as String;
      final ok = await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': 'a' * 1999,
      });
      expect(ok.status, ToolStatus.ok);
      final overflow = await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': 'bb',
      });
      expect(overflow.status, ToolStatus.failed);
      expect(overflow.card.failureReason, contains('2000'));
      final query = await run('notes.query', <String, Object>{'keyword': 'bb'});
      expect(query.data!['count'], 0, reason: '超限追加未落库');
    });

    test('摘要为空 → 追问一次，不落库', () async {
      final added = await run('notes.add', <String, Object>{'body': '空摘要目标'});
      final id = added.data!['id']! as String;
      final result = await run('notes.attachSummary', <String, Object>{
        'id': id,
        'summary': ' ',
      });
      expect(result.status, ToolStatus.needsInput);
    });
  });

  group('命令层标签管理 renameTag / removeTag', () {
    test('renameTag 改名作用于全部带该标签的笔记；重名拒绝', () async {
      final commands = services.notesCommands!;
      await commands.add(body: '笔记一', tags: <String>['旧名']);
      await commands.add(body: '笔记二', tags: <String>['旧名', '其他']);
      await commands.add(body: '笔记三', tags: <String>['已有']);
      final renamed = await commands.renameTag('旧名', '新名');
      expect(renamed.ok, isTrue);
      expect((renamed.data! as Map<String, dynamic>)['count'], 2);
      final dup = await commands.renameTag('新名', '已有');
      expect(dup.ok, isFalse);
      expect(dup.reason, 'note_tag_invalid');
      final missing = await commands.renameTag('不存在', '新名');
      expect(missing.ok, isFalse);
      expect(missing.reason, CommandOutcome.reasonNotFound);
    });

    test('removeTag 只摘标签、不删笔记', () async {
      final commands = services.notesCommands!;
      await commands.add(body: '要摘标签的笔记', tags: <String>['待删', '保留']);
      final removed = await commands.removeTag('待删');
      expect(removed.ok, isTrue);
      expect((removed.data! as Map<String, dynamic>)['count'], 1);
      final query = await run('notes.query', <String, Object>{
        'keyword': '要摘标签的笔记',
      });
      expect(query.data!['count'], 1, reason: '笔记还在，只是标签没了');
      expect(
        await run('notes.query', <String, Object>{
          'tag': '待删',
        }).then((r) => r.data!['count']),
        0,
      );
      expect(
        await run('notes.query', <String, Object>{
          'tag': '保留',
        }).then((r) => r.data!['count']),
        1,
      );
    });
  });

  group('100 条笔记检索耗时（P1-6 验收：100 条内秒回）', () {
    test('100 条笔记多词检索 < 1 秒', () async {
      final commands = services.notesCommands!;
      for (var i = 0; i < 100; i++) {
        await commands.add(body: '第 $i 条笔记：牛奶 冰箱 购物清单', tags: <String>['标签$i']);
      }
      final stopwatch = Stopwatch()..start();
      final result = await run('notes.query', <String, Object>{
        'keyword': '牛奶 冰箱',
      });
      stopwatch.stop();
      expect(result.data!['count'], 100);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(1000),
        reason: '100 条笔记检索应秒回（实测 ${stopwatch.elapsedMilliseconds}ms）',
      );
    });
  });
}
