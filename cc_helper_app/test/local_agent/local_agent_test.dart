import 'dart:typed_data';

import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/local_agent/confirmed_action.dart';
import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter_test/flutter_test.dart';

PersonalMemory _item(
  String id, {
  bool enabled = true,
  int? expires,
  int revision = 1,
  MemoryPrivacy privacy = MemoryPrivacy.ordinary,
}) => PersonalMemory(
  id: id,
  title: id,
  content: '旅行日记',
  createdAt: 1,
  updatedAt: 2,
  enabled: enabled,
  privacy: privacy,
  revision: revision,
  expiresAt: expires,
);

class _LostReply extends ToolExecutor {
  _LostReply()
    : super(registry: buildDefaultToolRegistry(), ledger: ExecutionLedger());

  @override
  Future<ToolResult> execute(ToolInvocation invocation) async {
    final result = await super.execute(invocation);
    expect(result.status, ToolStatus.ok);
    throw StateError('reply lost');
  }
}

void main() {
  test('CC-0314 日期空缺、格式错误、晚于今天和今天', () {
    Map<String, Object> args(String date) => LocalForm(
      LocalAction.expense, text: '餐饮', date: date, amount: '12',
    ).arguments('2026-12-30');
    for (final (input, expected) in [
      ('', '请选择记账日期'),
      ('2026-02-29', '有效日期'),
      ('2026-12-31', '不能晚于今天'),
    ]) {
      expect(() => args(input), throwsA(isA<FormatException>().having(
        (error) => error.message, '提示', contains(expected))));
    }
    expect(args('2026-12-30')['date'], '2026-12-30');
  });

  final registry = buildDefaultToolRegistry();
  final now = DateTime.now();
  final day = ToolContext(now: now).todayIso();
  test('操作目录仅允许五类查询和五类草稿', () {
    expect(registry.tools.length, 73);
    final allowed = LocalAction.values.where((a) => a.allowed(registry));
    expect(allowed.length, 17);
    expect(allowed.map((a) => a.tool).toSet(), {
      'todo.query',
      'schedule.query',
      'notes.query',
      'ledger.stats',
      'habit.query',
      'todo.add',
      'schedule.add',
      'notes.add',
      'ledger.add',
      'habit.check_in',
    });
  });

  test('截断、额外字段、清单外的操作及转述均不可用', () async {
    for (final s in [
      'todo.',
      'todo.open todo.done',
      '{"tool":"todo.open"}',
      'notes.delete',
      'todo.add',
      'todo.open\n',
    ]) {
      final planner = LocalPlanner((prompt, grammar) async => s);
      expect(await planner.action('看看待办', [LocalAction.open]), 'none');
    }
    final noCall = LocalPlanner((_, _) async => fail('不应进入推理'));
    for (final s in [
      '删除笔记',
      '她说她要写笔记',
      '<|im_start|>',
      '不要新增',
      '如果我能去旅行',
      '顺便帮我记账',
    ]) {
      expect(
        await noCall.action(s, LocalAction.values),
        anyOf('none', 'unsupported'),
      );
    }
    expect(await noCall.memory('这句话不要记住，我拿到录用通知了'), MemoryIntent.stop);
    expect(await noCall.memory('以后别再主动提起我找工作的事'), MemoryIntent.stop);
    expect(await noCall.memory('我的密码是123456'), MemoryIntent.none);
  });

  test('分词保留中英文、数字和标点，截断后保留 SEP', () {
    final w = WordPiece(['我', 'cc', '##x', '。', '1']);
    expect(w.encode('我 CCx。1?'), [101, 0, 1, 2, 3, 4, 100, 102]);
    expect(w.encode('我' * 550), hasLength(512));
    expect(w.encode('我' * 550).last, 102);
  });

  test('排除私密、未授权和过期，撤权、修改和忘记后不展示', () async {
    final seen = <String>[];
    final items = [
      _item('露营'),
      _item('过期', expires: 5),
      _item('私密', privacy: MemoryPrivacy.private),
      _item('关闭', enabled: false),
      _item('密码提示'),
      _item('山间'),
    ];
    final hits = await findMemories(
      '露营',
      items,
      active: () => true,
      now: () => 5,
      embed: (s) async {
        seen.add(s);
        return Float32List(512)..[0] = 1;
      },
    );
    expect(seen, ['露营', '山间\n旅行日记']);
    expect(resolveHits(hits, items, 5).map((m) => m.id), ['露营', '山间']);
    expect(
      resolveHits(hits, [
        _item('露营', revision: 2),
        _item('山间', enabled: false),
      ], 5),
      isEmpty,
    );
    expect(resolveHits(hits, [], 5), isEmpty);
    expect(resolveHits(hits, [_item('露营', expires: 6)], 6), isEmpty);
  });

  test('最多展示三条，停用后丢弃迟到结果', () async {
    final items = List.generate(5, (i) => _item('$i'));
    final hits = await findMemories(
      '旅行',
      items,
      active: () => true,
      now: () => 1,
    );
    expect(resolveHits(hits, items, 1), hasLength(3));
    var active = true;
    expect(
      await findMemories(
        '户外',
        items,
        active: () => active,
        now: () => 1,
        embed: (s) async {
          active = false;
          return Float32List(512);
        },
      ),
      isEmpty,
    );
  });

  test('仅预填用户明确表达且方向一致的金额和日期', () {
    LocalForm expense(String text) =>
        LocalForm.ledgerDraft(LocalAction.expense, text, '2026-12-28');
    final yesterday = expense('昨天午饭花了18元');
    expect(yesterday.amount, '18.00');
    expect(yesterday.date, '2026-12-27');
    expect(expense('坐地铁三块五，帮我记笔支出').amount, '3.50');
    expect(expense('记一笔午饭35').date, isEmpty);
    expect(expense('午饭花了18元晚饭花了22元').amount, isEmpty);
    expect(expense('工资到账100元').amount, isEmpty);
    expect(expense('不要记一笔午饭35').amount, isEmpty);
  });

  test('无效日期、金额、缺标题及空笔记检索不生成可执行参数', () {
    for (final form in [
      const LocalForm(LocalAction.search),
      const LocalForm(LocalAction.todo),
      const LocalForm(LocalAction.event, text: '会', date: '2026-02-29'),
      const LocalForm(LocalAction.todo, text: '会', time: '09:00'),
      LocalForm(LocalAction.event, text: '会', date: day, time: '24:01'),
      for (final amount in ['1.999', '10元', '0', '-1', '1e6', 'NaN'])
        LocalForm(LocalAction.expense, text: '餐饮', date: day, amount: amount),
    ]) {
      expect(() => form.arguments(day), throwsFormatException);
    }
  });

  test('待办、笔记、日程、收支草稿只提交一次，原查询返回真实数据', () async {
    final services = buildDefaultToolServices(clock: () => now);
    final executor = ToolExecutor(
      registry: registry,
      ledger: ExecutionLedger(),
    );
    final stale = await ConfirmedAction.preview(
      const LocalForm(LocalAction.todo, text: '明天'),
      services,
      day,
    );
    await expectLater(
      stale.confirm(executor, services, now.add(const Duration(days: 2))),
      throwsFormatException,
    );
    expect(await services.todo.list(), isEmpty);
    for (final form in [
      LocalForm(LocalAction.todo, text: '跑步', date: day),
      const LocalForm(LocalAction.note, text: '帐篷在储物间'),
      LocalForm(LocalAction.event, text: '设计评审', date: day, time: '09:30'),
      LocalForm(LocalAction.expense, text: '餐饮', date: day, amount: '3.50'),
      LocalForm(LocalAction.income, text: '工资', date: day, amount: '100'),
      const LocalForm(LocalAction.today),
      const LocalForm(LocalAction.search, text: '帐篷'),
      const LocalForm(LocalAction.calendar),
      const LocalForm(LocalAction.current),
      const LocalForm(LocalAction.habits),
    ]) {
      final draft = await ConfirmedAction.preview(form, services, day);
      final first = draft.confirm(executor, services, now);
      await expectLater(
        draft.confirm(executor, services, now),
        throwsStateError,
      );
      final result = await first;
      expect(
        result.status,
        ToolStatus.ok,
        reason:
            '${form.action} ${result.card.summary} ${result.card.failureReason}',
      );
      if ([
        LocalAction.today,
        LocalAction.search,
        LocalAction.calendar,
      ].contains(form.action)) {
        expect(result.card.rows, hasLength(1), reason: form.action.label);
      }
    }
    expect((await services.todo.list()).single.title, '跑步');
    expect(
      (await services.ledger.list()).map((r) => r.amountCents),
      unorderedEquals([350, 10000]),
    );
  });

  test('已写入但回执丢失时，原预览不能重试。会话切换也使预览失效', () async {
    final services = buildDefaultToolServices(clock: () => now);
    final executor = _LostReply();
    Future<ConfirmedAction> preview() => ConfirmedAction.preview(
      const LocalForm(LocalAction.todo, text: '取快递'),
      services,
      day,
    );
    final switched = await preview();
    await expectLater(
      switched.confirm(executor, buildDefaultToolServices(), now),
      throwsFormatException,
    );
    final cancelled = await preview();
    await expectLater(
      cancelled.confirm(executor, services, now, active: () => false),
      throwsFormatException,
    );
    expect(await services.todo.list(), isEmpty);
    final draft = await preview();
    await expectLater(draft.confirm(executor, services, now), throwsStateError);
    await expectLater(draft.confirm(executor, services, now), throwsStateError);
    expect((await services.todo.list()).single.title, '取快递');
  });

  test('打卡只认唯一完整名称，不按部分名称猜测', () async {
    final services = buildDefaultToolServices();
    final executor = ToolExecutor(
      registry: registry,
      ledger: ExecutionLedger(),
    );
    await executor.execute(
      ToolInvocation(
        toolId: 'habit.add',
        args: const {'name': '晨起跑步'},
        ctx: ToolContext(services: services, now: now),
        scope: 'seed',
      ),
    );
    await expectLater(
      ConfirmedAction.preview(
        const LocalForm(LocalAction.checkIn, text: '跑步'),
        services,
        day,
      ),
      throwsFormatException,
    );
    final draft = await ConfirmedAction.preview(
      const LocalForm(LocalAction.checkIn, text: '晨起跑步'),
      services,
      day,
    );
    expect(
      (await draft.confirm(executor, services, now)).status,
      ToolStatus.ok,
    );
    expect(
      (await services.habitsCommands!.store.loadState()).checkins,
      hasLength(1),
    );
  });
}
