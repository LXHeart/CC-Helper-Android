// ============================================================================
// test/agent/daily_plan_save_test.dart —— E1 每日规划：安放与一次事务保存
// ----------------------------------------------------------------------------
// 依据：开发手册 §7.2 / §7.3。
//
// 【覆盖】
//   · 窗口 09:00–11:00、已有 09:30–10:00，45 分钟待办排到 10:00–10:45，
//     保存前日程数量不变（且零写入）；
//   · 保存后新事件带 linkedTodoId 与时段，重复保存按幂等键跳过；
//   · 选中项在保存前被完成 → 回 ritual_item_changed、一件都不写。
// ============================================================================

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/in_memory_data.dart'
    show buildDefaultToolServices;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ritual/plan_placement.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 固定本地时钟（任何机器时区下本地日都是这一天）。
final DateTime _now = DateTime(2026, 12, 21, 9, 0);

/// 频控参照实现（本用例不消费）。
class _NoFrequency implements DailyRitualFrequency {
  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) async =>
      false;

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) async {}
}

void main() {
  late FakeRawStore raw;
  late TodoCommands todo;
  late ScheduleCommands schedule;
  late LocalDailyRitualBuilder builder;

  setUp(() {
    coreNow = () => _now;
    raw = FakeRawStore();
    todo = TodoCommands(TodoStore(rawStore: raw));
    schedule = ScheduleCommands(ScheduleStore(rawStore: raw));
    final defaults = buildDefaultToolServices();
    builder = LocalDailyRitualBuilder(
      services: ToolServices(
        ledger: defaults.ledger,
        expiry: defaults.expiry,
        todo: defaults.todo,
        weight: defaults.weight,
        kit: defaults.kit,
        sleep: defaults.sleep,
        todoCommands: todo,
        scheduleCommands: schedule,
      ),
      frequency: _NoFrequency(),
      clock: () => _now,
    );
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  Future<String> seedTodo(String title) async {
    final outcome = await todo.add(title: title, dueISO: todayIso(_now));
    expect(outcome.ok, isTrue, reason: outcome.reason);
    final task =
        (outcome.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
    return task['id'] as String;
  }

  Future<void> seedBusy() async {
    final outcome = await schedule.add(
      title: '已有会议',
      startDate: todayIso(_now),
      startTime: '09:30',
      endDate: todayIso(_now),
      endTime: '10:00',
    );
    expect(outcome.ok, isTrue, reason: outcome.reason);
  }

  test('45 分钟待办排在已有日程之后，保存前零写入', () async {
    final todoId = await seedTodo('写评审意见');
    await seedBusy();
    raw.writeLog.clear();
    raw.writeOrderLog.clear();

    final planned = await builder.planDay(
      windowStart: 9 * 60,
      windowEnd: 11 * 60,
      candidates: <PlanCandidate>[
        PlanCandidate(id: todoId, title: '写评审意见', minutes: 45),
      ],
    );
    expect(planned.failure, isNull);
    final placement = planned.placement!;
    expect(placement.placed.single.start, 10 * 60);
    expect(placement.placed.single.end, 10 * 60 + 45);
    expect(placement.freeMinutes, 90);
    expect(raw.writeLog, isEmpty, reason: '排布只读，不写库');
    expect((await schedule.store.loadState()).events.length, 1);
  });

  test('保存后新事件带关联与时段，重复保存按幂等键跳过', () async {
    final todoId = await seedTodo('写评审意见');
    await seedBusy();
    final placement = (await builder.planDay(
      windowStart: 9 * 60,
      windowEnd: 11 * 60,
      candidates: <PlanCandidate>[
        PlanCandidate(id: todoId, title: '写评审意见', minutes: 45),
      ],
    )).placement!;

    final first = await builder.saveDayPlan(placement);
    expect(first.ok, isTrue, reason: first.reason);
    final events = (await schedule.store.loadState()).events;
    expect(events.length, 2);
    final planned = events.firstWhere((event) => event.linkedTodoId == todoId);
    expect(planned.startTime, '10:00');
    expect(planned.endTime, '10:45');
    expect(planned.startDate, todayIso(_now));
    expect(planned.source, 'plan');

    final second = await builder.saveDayPlan(placement);
    expect(second.ok, isTrue);
    final data = second.data! as Map<String, dynamic>;
    expect((data['created']! as List<Object?>).length, 0);
    expect((data['skipped']! as List<Object?>).length, 1);
    expect((await schedule.store.loadState()).events.length, 2);
  });

  test('选中项在保存前被完成：回 ritual_item_changed 且不写日程', () async {
    final todoId = await seedTodo('写评审意见');
    await seedBusy();
    final placement = (await builder.planDay(
      windowStart: 9 * 60,
      windowEnd: 11 * 60,
      candidates: <PlanCandidate>[
        PlanCandidate(id: todoId, title: '写评审意见', minutes: 45),
      ],
    )).placement!;

    final done = await todo.complete(todoId);
    expect(done.ok, isTrue, reason: done.reason);
    final saved = await builder.saveDayPlan(placement);
    expect(saved.ok, isFalse);
    expect(saved.reason, errRitualItemChanged);
    expect((await schedule.store.loadState()).events.length, 1);
  });
}
