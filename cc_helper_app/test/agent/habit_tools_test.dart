// ============================================================================
// test/agent/habit_tools_test.dart —— 习惯工具族（批 9 新域 · HABIT-AC-01~08）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · habit.add 直接落库 + 结果卡（HABIT-AC-01）；
//   · 打卡幂等：第二次如实「已打过卡」，数据不变（HABIT-AC-02）；
//   · 过去 / 未来打卡拒绝（HABIT-AC-03：date 参数非今天 → 拒绝不落库）；
//   · 统计中性（无「失败 / 断签」词，HABIT-AC-04）+ 连续数现算一致（HABIT-AC-07）；
//   · habit.delete 确认卡写明范围 = 习惯 + 全部打卡（HABIT-AC-05）；
//   · uncheck 幂等 / 未打如实说明（§15.2 今日撤销候选口径）；
//   · 名称校验（空白 / 多行 / 超限 → 稳定原因码，HABIT-AC-14 口径）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/storage/envelope.dart' show CheckIn, Habit;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;
  var scopeSeq = 0;

  setUp(() {
    // ⚠️ **受控时钟对齐**：下方 `ctx.today / now` 冻结在 2026-11-26，而命令层
    //   的「今天」（`habitTodayKey → coreNow`）默认走真实时钟 —— 日历翻天后
    //   两者错位（check_in 写 11-27、卡片按 11-26 渲染 →「还没打卡」）。
    //   把 coreNow 一并冻结在本文件假设的本地日（2026-11-27 复跑发现，S3 修复）。
    coreNow = () => DateTime(2026, 11, 26, 9);
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    scopeSeq = 0;
  });

  ToolContext ctx({String? confirmationId, String today = '2026-11-26'}) =>
      ToolContext(
        services: services,
        today: today,
        now: DateTime(2026, 11, 26, 9),
        messageId: 'm${scopeSeq + 1}',
        confirmationId: confirmationId,
      );

  /// 每次调用用**独立消息作用域**（模拟用户分多次发起；同一作用域内的
  /// 重复写会命中执行器幂等复述，而不是工具的幂等分支）。
  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
    String today = '2026-11-26',
  }) {
    scopeSeq += 1;
    final invocation = ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId, today: today),
      scope: ExecutionScope.message('m$scopeSeq'),
    );
    return executor.execute(invocation);
  }

  /// 造一个「创建于 2026-11-20」的习惯（绕开命令层的「创建日 = 真实今天」，
  /// 以便注入创建日之后的连续打卡历史 —— HABIT-AC-10：创建前不计连续）。
  Future<String> seedHabitWithCreationDay(
    String name,
    String creationDay,
  ) async {
    final commands = services.habitsCommands!;
    await commands.create(name: name);
    var id = '';
    await commands.store.mutate((habits, checkins) {
      final next = [
        for (final h in habits)
          h.id.isNotEmpty && h.name == name
              ? Habit(id: h.id, name: h.name, createdAtLocalDay: creationDay)
              : h,
      ];
      for (final h in next) {
        if (h.name == name) id = h.id;
      }
      return (habits: next, checkins: checkins);
    });
    return id;
  }

  /// 注入若干打卡（dateKey 直接给定；绕过「只打今天」的命令层闸）。
  Future<void> seedCheckins(String habitId, List<String> dateKeys) async {
    final commands = services.habitsCommands!;
    await commands.store.mutate((habits, checkins) {
      final extra = <CheckIn>[
        for (final day in dateKeys)
          CheckIn(habitId: habitId, dateKey: day, updatedAt: 0),
      ];
      return (habits: habits, checkins: [...checkins, ...extra]);
    });
  }

  group('habit.add', () {
    test('直接落库 + 结果卡（HABIT-AC-01）', () async {
      final result = await run('habit.add', <String, Object>{'name': '跑步'});
      expect(result.status, ToolStatus.ok);
      expect(result.card.module, CardModule.habits);
      expect(result.card.summary, contains('已加一个习惯'));
      expect(result.card.summary, contains('跑步'));
      expect(result.card.recordId, result.data!['id']);
      expect(result.card.quickRecordId, result.data!['id']);
    });

    test('空白名 → 追问；多行 / 超限 → 稳定原因码失败（HABIT-AC-14 口径）', () async {
      final blank = await run('habit.add', <String, Object>{'name': '  '});
      expect(blank.status, ToolStatus.needsInput);
      final multiline = await run('habit.add', <String, Object>{
        'name': '跑\n步',
      });
      expect(multiline.status, ToolStatus.failed);
      expect(multiline.card.failureReason, contains('一行'));
      final tooLong = await run('habit.add', <String, Object>{
        'name': 'a' * 31,
      });
      expect(tooLong.status, ToolStatus.failed);
      expect(tooLong.card.failureReason, contains('30'));
    });
  });


  test('CC-0231 对话排队跨午夜不写，按新日期重试后只写当天', () async {
    final id = await seedHabitWithCreationDay('跑步', '2026-11-20');
    final commands = services.habitsCommands!;
    coreNow = () => DateTime(2026, 11, 26, 23, 59, 59);
    final gate = Completer<void>();
    final blocking = commands.store.queue.submit(() => gate.future);
    final pending = run('habit.check_in', {'id': id});
    final direct = commands.checkIn(id);
    final amount = commands.checkInWithAmount(id, amount: 20);
    await Future<void>.delayed(Duration.zero);
    coreNow = () => DateTime(2026, 11, 27, 0, 0, 1);
    gate.complete();
    await blocking;
    expect((await direct).reason, 'habit_day_changed');
    expect((await amount).reason, 'habit_day_changed');
    expect((await pending).card.failureReason, contains('日期已变化'));
    expect((await commands.store.loadState()).checkins, isEmpty);
    final retried = await run('habit.check_in', {'id': id}, today: '2026-11-27');
    expect(retried.status, ToolStatus.ok);
    expect((await commands.store.loadState()).checkins.single.dateKey, '2026-11-27');
  });

  group('habit.check_in', () {
    test('打卡成功 → 已打卡；再打 → 如实「已打过卡」且数据不变（HABIT-AC-02）', () async {
      await run('habit.add', <String, Object>{'name': '跑步'});
      final first = await run('habit.check_in', <String, Object>{'name': '跑步'});
      expect(first.status, ToolStatus.ok);
      expect(first.card.summary, contains('已打卡'));
      expect(first.card.recordId, first.data!['id']);
      expect(first.card.quickRecordId, first.data!['id']);
      final second = await run('habit.check_in', <String, Object>{
        'name': '跑步',
      });
      expect(second.status, ToolStatus.ok);
      expect(second.card.summary, contains('已经打过卡'));
      expect(second.data!['alreadyChecked'], isTrue);
    });

    test('给昨天 / 明天打卡 → 拒绝并说明只能打今天，无数据变更（HABIT-AC-03）', () async {
      await run('habit.add', <String, Object>{'name': '跑步'});
      final yesterday = await run('habit.check_in', <String, Object>{
        'name': '跑步',
        'date': '2026-11-25',
      });
      expect(yesterday.status, ToolStatus.failed);
      expect(yesterday.card.failureReason, contains('只能'));
      final tomorrow = await run('habit.check_in', <String, Object>{
        'name': '跑步',
        'date': '2026-11-27',
      });
      expect(tomorrow.status, ToolStatus.failed);
      final query = await run('habit.query', <String, Object>{});
      expect(query.card.rows.single.value, '今天还没打卡', reason: '拒绝补记 → 今天仍未打卡');
    });
  });

  group('habit.uncheck', () {
    test('撤销今天的打卡；未打时如实说明（幂等）', () async {
      await run('habit.add', <String, Object>{'name': '跑步'});
      await run('habit.check_in', <String, Object>{'name': '跑步'});
      final undo = await run('habit.uncheck', <String, Object>{'name': '跑步'});
      expect(undo.status, ToolStatus.ok);
      expect(undo.card.summary, contains('已撤销'));
      expect(undo.card.recordId, undo.data!['id']);
      expect(undo.card.quickRecordId, undo.data!['id']);
      final again = await run('habit.uncheck', <String, Object>{'name': '跑步'});
      expect(again.status, ToolStatus.cancelled);
      expect(again.card.summary, contains('还没打过卡'));
      expect(again.card.recordId, isNotNull);
      expect(again.card.quickRecordId, again.data!['id']);
      expect(again.card.supportsRecordActions, isTrue);
      final snapshot = again.card.historySnapshot();
      expect(snapshot.recordId, again.data!['id']);
      expect(snapshot.quickRecordId, again.data!['id']);
      expect(snapshot.supportsRecordActions, isTrue);
    });
  });

  group('habit.stats', () {
    test('连续数现算：今天已打 → 从今天向前数（HABIT-AC-07 工具面）', () async {
      final id = await seedHabitWithCreationDay('跑步', '2026-11-20');
      await seedCheckins(id, <String>[
        '2026-11-22',
        '2026-11-23',
        '2026-11-24',
        '2026-11-25',
        '2026-11-26',
      ]);
      final result = await run('habit.stats', <String, Object>{'name': '跑步'});
      expect(result.status, ToolStatus.ok);
      final streakField = result.card.fields.firstWhere((f) => f.label == '连续');
      expect(streakField.value, '5 天', reason: '11-22~11-26 连续 5 天');
      // 中性：无负面词（HABIT-AC-04）。
      expect(result.card.summary, isNot(contains('断签')));
      expect(result.card.summary, isNot(contains('落后')));
      expect(result.data!['streak'], 5);
      expect(result.card.recordId, id);
      expect(result.card.quickRecordId, id);
    });

    test('今天未打 → 从昨天向前数（今天未结束不算中断）', () async {
      final id = await seedHabitWithCreationDay('跑步', '2026-11-20');
      await seedCheckins(id, <String>[
        '2026-11-22',
        '2026-11-23',
        '2026-11-24',
        '2026-11-25',
      ]);
      final result = await run('habit.stats', <String, Object>{'name': '跑步'});
      final streakField = result.card.fields.firstWhere((f) => f.label == '连续');
      expect(streakField.value, '4 天', reason: '今天未打 → 截至昨天连续 4 天');
    });
  });

  test('CC-0235 空库、无匹配、命中分别表述', () async {
    final empty = await run('habit.query', {'keyword': '阅读'});
    expect(empty.card.summary, '还没有习惯');
    await run('habit.add', {'name': '晨跑'});
    final miss = await run('habit.query', {'keyword': '阅读'});
    expect(miss.card.summary, '没有找到包含「阅读」的习惯');
    expect(miss.card.actions.single.id, 'view_habits');
    final match = await run('habit.query', {'keyword': '跑'});
    expect(match.card.rows, hasLength(1));
  });

  group('habit.update / habit.delete', () {
    test('改名后打卡记录保持', () async {
      await run('habit.add', <String, Object>{'name': '跑步'});
      await run('habit.check_in', <String, Object>{'name': '跑步'});
      final renamed = await run('habit.update', <String, Object>{
        'name': '跑步',
        'newName': '晨跑',
      });
      expect(renamed.status, ToolStatus.ok);
      expect(renamed.card.recordId, renamed.data!['id']);
      expect(renamed.card.quickRecordId, renamed.data!['id']);
      final query = await run('habit.query', <String, Object>{'keyword': '晨跑'});
      expect(query.card.rows.single.value, '今天已打卡', reason: '改名不动打卡');
      expect(query.card.rows.single.payload['id'], renamed.data!['id']);
      expect(query.card.supportsRecordActions, isTrue);
      final multi = await run('habit.add', <String, Object>{'name': '慢跑'});
      expect(multi.card.quickRecordId, multi.data!['id']);
      final queried = await run('habit.query', <String, Object>{});
      expect(queried.card.rows.length, 2);
      expect(
        queried.card.rows.map((row) => row.payload['id']).toSet(),
        containsAll(<Object?>[renamed.data!['id'], multi.data!['id']]),
      );
    });

    test('删除确认卡写明范围 = 习惯 + 全部打卡（HABIT-AC-05）', () async {
      await run('habit.add', <String, Object>{'name': '跑步'});
      final result = await run('habit.delete', <String, Object>{'name': '跑步'});
      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.confirm!.scope, contains('全部打卡'));
      expect(result.card.confirm!.irreversible, contains('不可撤销'));
      // 未确认 → 习惯仍在。
      final query = await run('habit.query', <String, Object>{});
      expect(query.card.summary, contains('1 个习惯'));
    });

    test('真实待确认卡注入 confirmationId 后删除习惯及连带打卡', () async {
      final added = await run('habit.add', <String, Object>{'name': '跑步'});
      final id = added.data!['id']! as String;
      final checked = await run('habit.check_in', <String, Object>{'name': '跑步'});
      expect(checked.status, ToolStatus.ok);
      final pending = await run('habit.delete', <String, Object>{'name': '跑步'});
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(pending.card.confirm!.confirmationId, confirmationId);
      expect(registered.toolId, 'habit.delete');
      expect(registered.targetId, id);
      expect(registered.targetId, pending.data!['id']);
      expect(registered.args, <String, Object>{'name': '跑步'});

      final result = await run('habit.delete', <String, Object>{
        ...registered.args,
        'id': registered.targetId!,
      }, confirmationId: confirmationId);
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已删除'));
      expect(result.data!['id'], id);
      expect(executor.confirmations.byId(confirmationId), isNull);
      final removed = result.card.fields.firstWhere((f) => f.label == '连带打卡');
      expect(removed.value, '1 条');
      final query = await run('habit.query', <String, Object>{});
      expect(query.card.rows, isEmpty);
    });
  });
}
