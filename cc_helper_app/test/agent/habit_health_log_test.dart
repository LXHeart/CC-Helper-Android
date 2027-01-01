// ============================================================================
// test/agent/habit_health_log_test.dart —— 喝水 / 运动带量打卡（P1-4）
// ----------------------------------------------------------------------------
//
// · habit.water_log：按杯记（1 杯 = 250 毫升）、按毫升记；同一天多次累加；
// 单次超限（21 杯 / 5001 毫升）拒绝不落库；当天累计超 10000 毫升拒绝；
// · habit.exercise_log：一次打卡 = 次数 + 时长；同一天多次累加；
// 单次超限（601 分钟）拒绝；
// · 连续天数复用习惯域算法（昨天打过 → 连续 2 天）；
// · 改名后仍按 kind 找到内置习惯（定位只认 kind 不认名字）；
// · habit.check_in 保持纯布尔（不带量）。
// ============================================================================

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
    coreNow = () => DateTime(2026, 12, 9, 9);
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    scopeSeq = 0;
  });

  ToolContext ctx() => ToolContext(
    services: services,
    today: '2026-12-09',
    now: DateTime(2026, 12, 9, 9),
    messageId: 'm${scopeSeq + 1}',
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

  /// 注入昨天的打卡（绕过「只打今天」的命令层闸）。
  Future<void> seedYesterdayCheckin(String habitId, String dateKey) async {
    final commands = services.habitsCommands!;
    await commands.store.mutate((habits, checkins) {
      return (
        habits: habits,
        checkins: [
          ...checkins,
          CheckIn(habitId: habitId, dateKey: dateKey, updatedAt: 0),
        ],
      );
    });
  }

  for (final kind in ['water', 'exercise']) {
    test('CC-0229 $kind 并发初始化原子复用，累计到同一条', () async {
      final commands = services.habitsCommands!;
      final created = await Future.wait([
        for (var i = 0; i < 2; i++)
          commands.ensureHealthHabit(kind: kind, name: kind),
      ]);
      expect(created.first.$1!.id, created.last.$1!.id);
      final results = await Future.wait([
        for (final item in created)
          commands.checkInWithAmount(item.$1!.id, amount: 25, count: 1),
      ]);
      expect(results.every((r) => r.ok), isTrue);
      final state = await commands.store.loadState();
      expect(state.habits.single.kind, kind);
      expect(state.checkins.single.habitId, state.habits.single.id);
      expect(state.checkins.single.amount, 50);
      expect(state.checkins.single.count, 2);
    });
  }

  test('CC-0230 清除前数量变化、无确认、撤销时已有新打卡均不覆盖', () async {
    final commands = services.habitsCommands!;
    final (habit, _) = await commands.ensureHealthHabit(
      kind: 'water',
      name: '水',
    );
    final id = habit!.id;
    await commands.checkInWithAmount(id, amount: 725);
    final original = (await commands.store.loadState()).checkins.single;
    expect((await commands.uncheckToday(id)).ok, isFalse);
    expect((await commands.toggleDate(id, original.dateKey)).ok, isFalse);
    await commands.checkInWithAmount(id, amount: 5);
    expect(
      (await commands.toggleDate(id, original.dateKey, confirmed: original)).ok,
      isFalse,
    );
    final current = (await commands.store.loadState()).checkins.single;
    expect(current.amount, 730);
    expect(
      (await commands.toggleDate(id, current.dateKey, confirmed: current)).ok,
      isTrue,
    );
    expect(
      await commands.restoreCheckIn(current, canRestore: () => false),
      isFalse,
    );
    await commands.checkInWithAmount(id, amount: 15);
    expect(
      await commands.restoreCheckIn(current, canRestore: () => true),
      isFalse,
    );
    expect((await commands.store.loadState()).checkins.single.amount, 15);
  });

  for (final water in [true, false]) {
    test('并发记量在同一事务校验日上限 water=$water', () async {
      final tool = water ? 'habit.water_log' : 'habit.exercise_log';
      final args = water ? {'ml': 5000} : {'minutes': 600, 'count': 1};
      expect((await run(tool, args)).status, ToolStatus.ok);
      final results = await Future.wait([run(tool, args), run(tool, args)]);
      expect(results.where((r) => r.status == ToolStatus.ok), hasLength(1));
      expect(results.where((r) => r.status == ToolStatus.failed), hasLength(1));
      final state = await services.habitsCommands!.store.loadState();
      expect(state.checkins.single.amount, water ? 10000 : 1200);
    });
  }

  group('habit.water_log', () {
    test('按杯记：3 杯 = 750 毫升；再记 1 杯 → 当天累计 1000 毫升', () async {
      final first = await run('habit.water_log', <String, Object>{'cups': 3});
      expect(first.status, ToolStatus.ok);
      expect(first.data!['ml'], 750);
      expect(first.data!['totalMl'], 750);
      final second = await run('habit.water_log', <String, Object>{'cups': 1});
      expect(second.status, ToolStatus.ok);
      expect(second.data!['totalMl'], 1000);
    });

    test('按毫升记：500 毫升 → 2.0 杯派生展示', () async {
      final result = await run('habit.water_log', <String, Object>{'ml': 500});
      expect(result.status, ToolStatus.ok);
      expect(result.data!['ml'], 500);
      expect(result.card.fields[0].value, contains('2.0 杯'));
    });

    test('单次超限拒绝不落库（21 杯 / 5001 毫升）', () async {
      final cups = await run('habit.water_log', <String, Object>{'cups': 21});
      expect(cups.status, isNot(ToolStatus.ok));
      final ml = await run('habit.water_log', <String, Object>{'ml': 5001});
      expect(ml.status, isNot(ToolStatus.ok));
      final state = await services.habitsCommands!.store.loadState();
      expect(state.checkins, isEmpty);
    });

    test('当天累计超 10000 毫升拒绝（20 杯 + 20 杯 + 1 杯）', () async {
      expect(
        (await run('habit.water_log', <String, Object>{'cups': 20})).status,
        ToolStatus.ok,
      );
      expect(
        (await run('habit.water_log', <String, Object>{'cups': 20})).status,
        ToolStatus.ok,
      );
      final over = await run('habit.water_log', <String, Object>{'cups': 1});
      expect(over.status, isNot(ToolStatus.ok));
      final state = await services.habitsCommands!.store.loadState();
      expect(state.checkins.single.amount, 10000);
    });

    test('连续天数复用习惯算法：昨天打过 → 今天连续 2 天', () async {
      final first = await run('habit.water_log', <String, Object>{'cups': 2});
      final habitId = first.data!['id'] as String;
      // 习惯创建日默认 = 今天；昨天打卡在创建日之前不计连续（HABIT-AC-10）→
      // 先把创建日拨到昨天，再补昨天的打卡，今天再记：连续应为 2 天。
      final commands = services.habitsCommands!;
      await commands.store.mutate((habits, checkins) {
        return (
          habits: [
            for (final h in habits)
              h.id == habitId
                  ? Habit(
                      id: h.id,
                      name: h.name,
                      kind: h.kind,
                      createdAtLocalDay: '2026-12-08',
                    )
                  : h,
          ],
          checkins: checkins,
        );
      });
      await seedYesterdayCheckin(habitId, '2026-12-08');
      final second = await run('habit.water_log', <String, Object>{'cups': 1});
      expect(second.data!['streak'], 2);
    });
  });

  group('habit.exercise_log', () {
    test('一次打卡 = 次数 + 时长；同一天多次累加', () async {
      final first = await run('habit.exercise_log', <String, Object>{
        'minutes': 30,
        'count': 1,
      });
      expect(first.status, ToolStatus.ok);
      expect(first.data!['minutes'], 30);
      expect(first.data!['count'], 1);
      final second = await run('habit.exercise_log', <String, Object>{
        'minutes': 45,
        'count': 2,
      });
      expect(second.data!['totalMinutes'], 75);
      expect(second.data!['totalCount'], 3);
    });

    test('单次 601 分钟拒绝不落库', () async {
      final result = await run('habit.exercise_log', <String, Object>{
        'minutes': 601,
      });
      expect(result.status, isNot(ToolStatus.ok));
      final state = await services.habitsCommands!.store.loadState();
      expect(state.checkins, isEmpty);
    });
  });

  group('内置习惯按 kind 定位', () {
    test('改名后仍按 kind 找到（不按名字）', () async {
      final first = await run('habit.water_log', <String, Object>{'cups': 2});
      final habitId = first.data!['id'] as String;
      final commands = services.habitsCommands!;
      await commands.rename(habitId, name: '多喝水多喝水');
      final second = await run('habit.water_log', <String, Object>{'cups': 1});
      expect(second.status, ToolStatus.ok);
      expect(second.data!['id'], habitId);
      expect(second.data!['totalMl'], 750);
    });

    test('habit.check_in 保持纯布尔（不带量）', () async {
      final added = await run('habit.add', <String, Object>{'name': '跑步'});
      expect(added.status, ToolStatus.ok);
      final result = await run('habit.check_in', <String, Object>{
        'name': '跑步',
      });
      expect(result.status, ToolStatus.ok);
      final state = await services.habitsCommands!.store.loadState();
      final checkin = state.checkins.single;
      expect(checkin.amount, isNull);
      expect(checkin.count, isNull);
    });
  });
}
