import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/schedule_rules.dart'
    show ScheduleDayBlock, scheduleDayBlocksOf;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/envelope.dart' show ScheduleEvent;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

DateTime _fixedNow() => DateTime.utc(2026, 11, 26, 2, 0);

ScheduleCommands _commands(FakeRawStore raw, {TodoCommands? todos}) {
  coreNow = _fixedNow;
  return ScheduleCommands(ScheduleStore(rawStore: raw), todoCommands: todos);
}

List<ScheduleDayBlock> _blocksOf(ScheduleEvent event, String dateKey) =>
    scheduleDayBlocksOf(
      startDate: event.startDate,
      startTime: event.startTime,
      endDate: event.endDate,
      endTime: event.endTime,
      repeat: event.repeat,
      estimatedMinutes: event.estimatedMinutes,
      dateKey: dateKey,
    );

void main() {
  test('编辑只改指定字段，地点备注提醒图片与关联都保留', () async {
    final raw = FakeRawStore();
    final commands = _commands(raw);
    final created = await commands.add(
      title: '季度评审',
      startDate: '2030-06-20',
      startTime: '09:00',
      endDate: '2030-06-20',
      endTime: '10:00',
      location: '三号会议室',
      note: '带上预估表',
      estimatedMinutes: 60,
      images: const <String>['ri_20261221_a.jpg', 'ri_20261221_b.jpg'],
      reminder: const <String, dynamic>{'mode': 'atDeadline'},
    );
    expect(created.ok, isTrue);
    final id =
        ((created.data! as Map<String, dynamic>)['event']!
                as Map<String, dynamic>)['id']!
            as String;

    final updated = await commands.update(
      id,
      title: '季度评审（改期）',
      startTime: '09:30',
      endTime: '10:30',
    );
    expect(updated.ok, isTrue, reason: updated.reason);
    final event =
        (updated.data! as Map<String, dynamic>)['event']!
            as Map<String, dynamic>;
    expect(event['title'], '季度评审（改期）');
    expect(event['startTime'], '09:30');
    expect(event['endTime'], '10:30');
    expect(event['location'], '三号会议室');
    expect(event['note'], '带上预估表');
    expect(event['estimatedMinutes'], 60);
    expect(event['images'], <String>['ri_20261221_a.jpg', 'ri_20261221_b.jpg']);
    expect((event['reminder']! as Map<String, dynamic>)['mode'], 'atDeadline');

    final state = await commands.store.loadState();
    expect(state.events.single.location, '三号会议室');
    expect(state.events.single.note, '带上预估表');
    expect(state.events.single.images, <String>[
      'ri_20261221_a.jpg',
      'ri_20261221_b.jpg',
    ]);
  });

  test('同日结束早于开始整次拒绝且不写库', () async {
    final raw = FakeRawStore();
    final commands = _commands(raw);
    final r = await commands.add(
      title: '倒置',
      startDate: '2030-06-20',
      startTime: '10:00',
      endDate: '2030-06-20',
      endTime: '09:00',
    );
    expect(r.ok, isFalse);
    expect(r.reason, errScheduleEndBeforeStart);
    expect(raw.has(ScheduleStore.scheduleKey), isFalse);
  });

  test('转待办回填失败后重试复用同一条待办', () async {
    final raw = FakeRawStore();
    final todos = TodoCommands(TodoStore(rawStore: raw));
    final commands = _commands(raw, todos: todos);
    expect(
      (await commands.add(
        title: '核账',
        startDate: '2026-11-27',
        startTime: '09:00',
      )).ok,
      isTrue,
    );
    final id = (await commands.store.loadState()).events.single.id;
    raw.failWriteKeys.add(ScheduleStore.scheduleKey);
    final first = await commands.toTodo(id);
    expect((first.data as Map)['linkFailed'], isTrue);
    final todoId = (await todos.store.loadState()).tasks.single['id'];
    raw.failWriteKeys.clear();
    expect((await commands.toTodo(id)).ok, isTrue);
    expect((await todos.store.loadState()).tasks.single['id'], todoId);
    expect(
      (await commands.store.loadState()).events.single.linkedTodoId,
      todoId,
    );
  });

  test('转待办只建一次，重试返回已有关联', () async {
    final raw = FakeRawStore();
    final todos = TodoCommands(TodoStore(rawStore: raw));
    final commands = _commands(raw, todos: todos);
    final created = await commands.add(
      title: '交报销单',
      startDate: '2026-11-27',
      startTime: '14:00',
      estimatedMinutes: 30,
    );
    expect(created.ok, isTrue);
    final id =
        ((created.data! as Map<String, dynamic>)['event']!
                as Map<String, dynamic>)['id']!
            as String;

    final first = await commands.toTodo(id);
    expect(first.ok, isTrue, reason: first.reason);
    final firstData = first.data! as Map<String, dynamic>;
    expect(firstData['alreadyLinked'], isFalse);
    final todoId = firstData['todoId'] as String;

    final second = await commands.toTodo(id);
    expect(second.ok, isTrue);
    final secondData = second.data! as Map<String, dynamic>;
    expect(secondData['alreadyLinked'], isTrue);
    expect(secondData['todoId'], todoId);
    final tasks = await todos.store.loadState();
    expect(tasks.tasks.length, 1);
    final state = await commands.store.loadState();
    expect(state.events.single.linkedTodoId, todoId);
  });

  test('23:30 到次日 00:30 落库：当日 30 分钟、次日 30 分钟', () async {
    final raw = FakeRawStore();
    final commands = _commands(raw);
    final created = await commands.add(
      title: '夜间值班',
      startDate: '2030-06-20',
      startTime: '23:30',
      endDate: '2030-06-21',
      endTime: '00:30',
    );
    expect(created.ok, isTrue, reason: created.reason);
    final state = await commands.store.loadState();
    final event = state.events.single;
    expect(event.startTime, '23:30');
    expect(event.endTime, '00:30');
    expect(_blocksOf(event, '2030-06-20').single.minutes, 30);
    expect(_blocksOf(event, '2030-06-21').single.minutes, 30);
    expect(_blocksOf(event, '2030-06-22'), isEmpty);
  });

  test('只有开始时刻加 45 分钟改显式结束后按结束优先，关联仍在', () async {
    final raw = FakeRawStore();
    final todos = TodoCommands(TodoStore(rawStore: raw));
    final commands = _commands(raw, todos: todos);
    final created = await commands.add(
      title: '访谈',
      startDate: '2030-06-20',
      startTime: '09:00',
      estimatedMinutes: 45,
    );
    expect(created.ok, isTrue, reason: created.reason);
    final id =
        ((created.data! as Map<String, dynamic>)['event']!
                as Map<String, dynamic>)['id']!
            as String;
    final linked = await commands.toTodo(id);
    expect(linked.ok, isTrue);
    final before = (await commands.store.loadState()).events.single;
    expect(_blocksOf(before, '2030-06-20').single.minutes, 45);

    final updated = await commands.update(
      id,
      endDate: '2030-06-20',
      endTime: '09:30',
    );
    expect(updated.ok, isTrue, reason: updated.reason);
    final after = (await commands.store.loadState()).events.single;
    expect(after.estimatedMinutes, 45, reason: '预估保留但不再决定时长');
    expect(_blocksOf(after, '2030-06-20').single.minutes, 30, reason: '结束优先');
    expect(after.linkedTodoId, isNotEmpty);
  });
}
