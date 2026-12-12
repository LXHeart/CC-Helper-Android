// ============================================================================
// test/agent/commands/commands_test.dart —— 权威命令层（批 9 S1 · §2.4）
// ----------------------------------------------------------------------------
// 依据：工程设计 §2.4（统一权威写入口）+ 需求稿 §9.3「同源落库」+ AUX-AC-31
//       （两入口**同因失败**：校验只在命令层一份）+ §7 S1「六域命令层校验单测」。
//
// 【覆盖】
//   T1  todo add / edit 校验（L1 错误码沿用）+ v2 形状落库（revision 初始 1）；
//   T2  edit 的 **revision bump 只在显式改期**（dueDate / dueTime 真变了）；
//   T3  complete 幂等（already_done 不重写不再生）+ uncomplete 撤销语义
//       （批 10 收口：undoComplete 已删，uncomplete 是唯一撤销语义）；
//   T4  setReminder 不 bump revision；resolveReminderAmbiguity 写 occurrence；
//   T5  notes add / append / update / delete 校验（码点上限 / 不偷裁 / 同因失败）；
//   H1  habit create / rename 校验（trim 1~30 码点单行）+ checkIn 唯一性 / 幂等 +
//       uncheckToday / delete 连带打卡（原子）；
//   P1  ReminderPlanning 注入 → 命令结果附带确定性计划（过点 → unplanned）；
//   E1  PA-1A · `estimatedMinutes` 写侧校验（5–480、步进 5；B6 整次拒绝，
//       不截断、不钳制；null = 未填）。
//   E2  PA-1A · 日程命令层 `estimatedMinutes` 同口径校验（add / update 两入口
//       同因失败）+ `toTodo` 跟随转移（设计第三章 §7）。
//   M1  PA-1A · 重复日程「有 endTime、无 endDate」合法（忽略 endDate）；
//       update 只给时刻时不补写 endDate（非重复日程仍拒绝）。
//   M5  PA-1A · 取消重复后留下「有 endTime、无 endDate」→ 专用原因码
//       `errScheduleEndDateRequired`（不复用「结束早于开始」）。
//   M7  PA-1A · 只给结束时刻、没给开始时刻 → 专用原因码
//       `errScheduleEndTimeWithoutStart`（整次拒绝、不写库）。
//
// 【同因失败断言（AUX-AC-31）】两入口 = 同一命令对象 → 码表逐值一致。
// ============================================================================

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart'
    show
        errEstimatedMinutesInvalid,
        errUndoWindowExpired,
        kTodoEstimatedMinutesRangeText,
        ReminderPlanning,
        TodoCommands;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart'
    show TodoTask, todoMakeTaskV2, todoSourceManual;
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_raw_store.dart';

/// 受控时钟（2026-11-26 02:00 UTC = 本地 10:00，UTC+8）。
DateTime _fixedNow() => DateTime.utc(2026, 11, 26, 2, 0);

/// 测试注入的提醒规划（固定设置 + 固定偏移 zone）。
class _FixedPlanning implements ReminderPlanning {
  @override
  ReminderGlobalSettings settings() =>
      const ReminderGlobalSettings(defaultLead: '1d', dndEnabled: false);

  @override
  ReminderZone zone() => const FixedOffsetZone(offsetMinutes: 8 * 60);
}

TodoCommands _todoCommands(TodoStore store, {ReminderPlanning? planning}) {
  coreNow = _fixedNow;
  return TodoCommands(store, reminderPlanning: planning);
}

/// 日程命令层（`toTodo` 需要注入 todo 命令层）。
ScheduleCommands _scheduleCommands(ScheduleStore store, {TodoCommands? todos}) {
  coreNow = _fixedNow;
  return ScheduleCommands(store, todoCommands: todos);
}

/// 取日程命令结果里事件的 id（断言辅助）。
String _eventIdOf(CommandOutcome r) {
  final event =
      (r.data! as Map<String, dynamic>)['event']! as Map<String, dynamic>;
  return event['id']! as String;
}

/// 取库里第一条任务的 id（断言辅助）。
Future<String?> _findId(TodoCommands commands) async {
  final r = await commands.store.loadState();
  return r.tasks.isEmpty ? null : r.tasks.first['id'] as String;
}

/// 取命令结果里任务的 deadlineRevision（断言辅助）。
int _revisionOf(CommandOutcome r) =>
    ((r.data! as Map<String, dynamic>)['task']!
            as Map<String, dynamic>)['deadlineRevision']!
        as int;

void main() {
  setUp(() {
    setDB(null);
    coreNow = DateTime.now;
  });

  group('T1 todo add / edit 校验 + v2 形状', () {
    test('标题空 → title_empty（L1 错误码沿用；不落库）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final r = await commands.add(title: '   ');
      expect(r.ok, isFalse);
      expect(r.reason, 'title_empty');
      expect(
        store.has('shelf-life-manager-v1_todo'),
        isFalse,
        reason: '校验失败不写盘',
      );
    });

    test('dueTime 形状非法 → due_time_invalid；合法 → v2 四字段齐全', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final bad = await commands.add(title: '买菜', dueTime: '25:99');
      expect(bad.ok, isFalse);
      expect(bad.reason, 'due_time_invalid');

      final good = await commands.add(
        title: '买菜',
        dueISO: '2030-06-20',
        dueTime: '19:00',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '1h',
          'sound': 'inherit',
        },
      );
      expect(good.ok, isTrue);
      final task =
          (good.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
      expect(task['dueTime'], '19:00');
      expect(task['deadlineRevision'], 1, reason: '新建 revision 初始 1');
      expect((task['reminder']! as Map<String, dynamic>)['mode'], 'offset');
      expect(task['ledger'], isNull, reason: 'S1 不建账（账归 S4 排程生命周期）');
    });

    test('reminder 形状非法 → reminder_invalid（集外 mode / offset）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final badMode = await commands.add(
        title: '买菜',
        reminder: <String, dynamic>{'mode': '每小时'},
      );
      expect(badMode.reason, 'reminder_invalid');
      final badOffset = await commands.add(
        title: '买菜',
        reminder: <String, dynamic>{'mode': 'offset', 'offset': '3d'},
      );
      expect(badOffset.reason, 'reminder_invalid');
    });
  });

  // ── PA-1A · 步骤 7：`estimatedMinutes` 写侧校验（B6：5–480、步进 5）。
  //   ⚠️ 工单 §4.7 的拒绝示例把「10」写成「< 5 范围外」，而 10 = 2×5、在
  //   5–480 内，按设计 §3.2 / B6 是**合法值**（`todoNormalizeEstimatedMinutes`
  //   也原样返回 10）。本组按设计口径钉住：合法 = 5 / 10 / 60 / 480；越界
  //   用 0 / 3（< 5）、485 / 500（> 480）、33（非 5 步进）钉住。
  group('PA-1A · E1 estimatedMinutes 写侧校验（5–480、步进 5；B6）', () {
    test('add: 60 落库成功；读回同值', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final r = await commands.add(
        title: '写评审材料',
        dueISO: '2030-06-20',
        estimatedMinutes: 60,
      );
      expect(r.ok, isTrue);
      final task =
          (r.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
      expect(task['estimatedMinutes'], 60);
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], 60, reason: '落盘后读回同值');
    });

    test('add: 缺省 → null（未填，不伪装 0 / 30；v3 键在场）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final r = await commands.add(title: '买菜', dueISO: '2030-06-20');
      expect(r.ok, isTrue);
      final task =
          (r.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
      expect(task.containsKey('estimatedMinutes'), isTrue, reason: 'v3 形状显式落键');
      expect(task['estimatedMinutes'], isNull, reason: 'null = 未填，不是 0');
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], isNull);
    });

    test('add: 无截止时刻也给时长（B7：时长与 dueTime 无耦合）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final r = await commands.add(title: '整理工具箱', estimatedMinutes: 30);
      expect(r.ok, isTrue);
      final task =
          (r.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
      expect(task['dueTime'], isNull);
      expect(task['estimatedMinutes'], 30);
    });

    test('add: 合法边界 5 / 10 / 480 原值落库（不钳制）', () async {
      for (final value in <int>[5, 10, 480]) {
        final store = FakeRawStore();
        final commands = _todoCommands(TodoStore(rawStore: store));
        final r = await commands.add(
          title: '边界 $value',
          estimatedMinutes: value,
        );
        expect(r.ok, isTrue, reason: '$value 在 5–480 且是 5 的倍数 → 合法');
        final state = await commands.store.loadState();
        expect(state.tasks.single['estimatedMinutes'], value);
      }
    });

    test('add: 0 / 3 / 485 / 500 / 33 → 整次拒绝且不写盘（不截断、不钳制）', () async {
      for (final value in <int>[0, 3, 485, 500, 33]) {
        final store = FakeRawStore();
        final commands = _todoCommands(TodoStore(rawStore: store));
        final r = await commands.add(
          title: '越界 $value',
          estimatedMinutes: value,
        );
        expect(r.ok, isFalse, reason: '$value 不在 5–480 或非 5 步进 → 拒绝');
        expect(r.reason, errEstimatedMinutesInvalid);
        expect(
          store.has('shelf-life-manager-v1_todo'),
          isFalse,
          reason: '整次拒绝：一个字节都不写',
        );
      }
    });

    test('edit: 60 → 90 只改时长；不 bump deadlineRevision', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(
        title: '写评审材料',
        dueISO: '2030-06-20',
        estimatedMinutes: 60,
      );
      final id = (await _findId(commands))!;
      final r = await commands.edit(id, <String, dynamic>{
        'estimatedMinutes': 90,
      });
      expect(r.ok, isTrue);
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], 90);
      expect(
        state.tasks.single['deadlineRevision'],
        1,
        reason: '时长不是改期：revision 保持 1（§2.2 / PRO-AC-42）',
      );
    });

    test('edit: 500 / 33 整次拒绝，库里原值不动', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(
        title: '写评审材料',
        dueISO: '2030-06-20',
        estimatedMinutes: 60,
      );
      final id = (await _findId(commands))!;
      for (final value in <int>[500, 33]) {
        final r = await commands.edit(id, <String, dynamic>{
          'estimatedMinutes': value,
        });
        expect(r.ok, isFalse);
        expect(r.reason, errEstimatedMinutesInvalid);
      }
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], 60, reason: '拒绝不改库');
    });

    test('edit: 显式 null → 清空为未填', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(
        title: '写评审材料',
        dueISO: '2030-06-20',
        estimatedMinutes: 60,
      );
      final id = (await _findId(commands))!;
      final r = await commands.edit(id, <String, dynamic>{
        'estimatedMinutes': null,
      });
      expect(r.ok, isTrue);
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], isNull);
    });

    test('edit: 非 int 形状（"60"）→ 同一原因码拒绝，不清掉已填时长', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(
        title: '写评审材料',
        dueISO: '2030-06-20',
        estimatedMinutes: 60,
      );
      final id = (await _findId(commands))!;
      final r = await commands.edit(id, <String, dynamic>{
        'estimatedMinutes': '60',
      });
      expect(r.ok, isFalse);
      expect(r.reason, errEstimatedMinutesInvalid);
      final state = await commands.store.loadState();
      expect(state.tasks.single['estimatedMinutes'], 60, reason: '不静默清空');
    });

    test('范围提示含「5–480」与「步进 5」（入口按同一码表渲染）', () {
      expect(errEstimatedMinutesInvalid, 'estimated_minutes_invalid');
      expect(kTodoEstimatedMinutesRangeText, contains('5–480'));
      expect(kTodoEstimatedMinutesRangeText, contains('步进 5'));
    });
  });

  // ── PA-1A · 步骤 10：日程命令层与 todo 命令层同一口径（5–480、步进 5；
  //   B6 写侧整次拒绝、不截断不钳制），`toTodo` 跟随转移（设计 §7）。
  group('PA-1A · E2 日程命令层 estimatedMinutes（5–480、步进 5）', () {
    test('add: 60 落库成功；读回同值，时刻不受影响', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final r = await commands.add(
        title: '写评审材料',
        startDate: '2030-06-20',
        startTime: '10:00',
        estimatedMinutes: 60,
      );
      expect(r.ok, isTrue);
      final event =
          (r.data! as Map<String, dynamic>)['event']! as Map<String, dynamic>;
      expect(event['estimatedMinutes'], 60);
      final state = await commands.store.loadState();
      expect(state.events.single.estimatedMinutes, 60);
      expect(
        state.events.single.startTime,
        '10:00',
        reason: '预估时长只作展示 / 空闲备用口径，不覆盖起止时刻',
      );
    });

    test('add: 缺省 → null（未填，不伪装 0 / 30；键在场）', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final r = await commands.add(title: '开会', startDate: '2030-06-20');
      expect(r.ok, isTrue);
      final event =
          (r.data! as Map<String, dynamic>)['event']! as Map<String, dynamic>;
      expect(
        event.containsKey('estimatedMinutes'),
        isTrue,
        reason: '信封形状携带该键（null = 未填）',
      );
      expect(event['estimatedMinutes'], isNull, reason: 'null = 未填，不是 0');
      final state = await commands.store.loadState();
      expect(state.events.single.estimatedMinutes, isNull);
    });

    test('add: 合法边界 5 / 10 / 480 原值落库（不钳制）', () async {
      for (final value in <int>[5, 10, 480]) {
        final raw = FakeRawStore();
        final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
        final r = await commands.add(
          title: '边界 $value',
          startDate: '2030-06-20',
          estimatedMinutes: value,
        );
        expect(r.ok, isTrue, reason: '$value 在 5–480 且是 5 的倍数 → 合法');
        final state = await commands.store.loadState();
        expect(state.events.single.estimatedMinutes, value);
      }
    });

    test('add: 0 / 3 / 485 / 500 / 33 → 整次拒绝且不写盘（不截断、不钳制）', () async {
      for (final value in <int>[0, 3, 485, 500, 33]) {
        final raw = FakeRawStore();
        final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
        final r = await commands.add(
          title: '越界 $value',
          startDate: '2030-06-20',
          estimatedMinutes: value,
        );
        expect(r.ok, isFalse, reason: '$value 越界或非 5 步进 → 拒绝');
        expect(r.reason, errEstimatedMinutesInvalid);
        expect(
          raw.has(ScheduleStore.scheduleKey),
          isFalse,
          reason: '整次拒绝：一个字节都不写',
        );
      }
    });

    test('update: 未提及时长 → 保持原值；60 → 90 只改时长', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final created = await commands.add(
        title: '评审会',
        startDate: '2030-06-20',
        startTime: '10:00',
        estimatedMinutes: 60,
      );
      final id = _eventIdOf(created);

      final renamed = await commands.update(id, title: '改个名');
      expect(renamed.ok, isTrue);
      var state = await commands.store.loadState();
      expect(
        state.events.single.estimatedMinutes,
        60,
        reason: '未提及时长 → 保持原值（不是被清空）',
      );

      final r = await commands.update(id, estimatedMinutes: 90);
      expect(r.ok, isTrue);
      state = await commands.store.loadState();
      final event = state.events.single;
      expect(event.estimatedMinutes, 90);
      expect(event.title, '改个名', reason: '只改时长，未提及字段保持');
      expect(event.startTime, '10:00');
    });

    test('update: 500 / 33 / 485 整次拒绝，库里原值不动', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final created = await commands.add(
        title: '评审会',
        startDate: '2030-06-20',
        estimatedMinutes: 60,
      );
      final id = _eventIdOf(created);
      for (final value in <int>[500, 33, 485]) {
        final r = await commands.update(id, estimatedMinutes: value);
        expect(r.ok, isFalse);
        expect(
          r.reason,
          errEstimatedMinutesInvalid,
          reason: '与 add 同因同码（AUX-AC-31）',
        );
      }
      final state = await commands.store.loadState();
      expect(state.events.single.estimatedMinutes, 60, reason: '拒绝不改库');
    });

    test('update: clearEstimatedMinutes → 清成未填（null 不伪装默认值）', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final created = await commands.add(
        title: '评审会',
        startDate: '2030-06-20',
        estimatedMinutes: 60,
      );
      final r = await commands.update(
        _eventIdOf(created),
        clearEstimatedMinutes: true,
      );
      expect(r.ok, isTrue);
      final state = await commands.store.loadState();
      expect(state.events.single.estimatedMinutes, isNull);
    });

    test('toTodo: 事件的 estimatedMinutes 跟随转移到新待办（设计 §7）', () async {
      final raw = FakeRawStore();
      final todos = _todoCommands(TodoStore(rawStore: raw));
      final schedules = _scheduleCommands(
        ScheduleStore(rawStore: raw),
        todos: todos,
      );
      final created = await schedules.add(
        title: '评审会',
        startDate: '2030-06-20',
        startTime: '10:00',
        estimatedMinutes: 90,
      );
      final r = await schedules.toTodo(_eventIdOf(created));
      expect(r.ok, isTrue);
      final todoId = (r.data! as Map<String, dynamic>)['todoId']! as String;
      final state = await todos.store.loadState();
      final task = state.tasks.firstWhere((t) => t['id'] == todoId);
      expect(task['estimatedMinutes'], 90, reason: '「跟随转移」');
      expect(task['dueISO'], '2030-06-20');
      expect(task['dueTime'], '10:00', reason: '截止时刻 = 开始时刻（既有口径）');
    });

    test('toTodo: 显式 estimatedMinutes 覆盖事件值；事件无时长 → 待办 null', () async {
      final raw = FakeRawStore();
      final todos = _todoCommands(TodoStore(rawStore: raw));
      final schedules = _scheduleCommands(
        ScheduleStore(rawStore: raw),
        todos: todos,
      );

      final withTime = await schedules.add(
        title: '评审会',
        startDate: '2030-06-20',
        estimatedMinutes: 90,
      );
      final override = await schedules.toTodo(
        _eventIdOf(withTime),
        estimatedMinutes: 30,
      );
      expect(override.ok, isTrue);
      final overrideId =
          (override.data! as Map<String, dynamic>)['todoId']! as String;
      var state = await todos.store.loadState();
      final overrideTask = state.tasks.firstWhere((t) => t['id'] == overrideId);
      expect(overrideTask['estimatedMinutes'], 30, reason: '显式传入 = 覆盖事件值');

      final noTime = await schedules.add(
        title: '无时长会',
        startDate: '2030-06-21',
      );
      final noTimeId = _eventIdOf(noTime);

      // 显式覆盖值仍经 TodoCommands.add 校验：非法 → 整次拒绝、不建待办。
      final bad = await schedules.toTodo(noTimeId, estimatedMinutes: 33);
      expect(bad.ok, isFalse);
      expect(bad.reason, errEstimatedMinutesInvalid);
      state = await todos.store.loadState();
      expect(state.tasks, hasLength(1), reason: '拒绝不建待办（只有上面那条）');

      final followed = await schedules.toTodo(noTimeId);
      expect(followed.ok, isTrue);
      final followedId =
          (followed.data! as Map<String, dynamic>)['todoId']! as String;
      state = await todos.store.loadState();
      final followedTask = state.tasks.firstWhere((t) => t['id'] == followedId);
      expect(
        followedTask['estimatedMinutes'],
        isNull,
        reason: '跟随事件 = 未填，不伪装默认值',
      );
    });
  });

  // ── PA-1A · M1：重复日程忽略 `endDate`（工单 §9.3）——「有 endTime、无
  //   endDate」是合法形状；update 只给时刻时不补写系列终点日期。
  group('PA-1A · M1 重复日程的 endTime 不配 endDate', () {
    test('add 每周 + endTime 无 endDate 合法；update 只给 startTime/endTime 成功且 endDate 仍为 null', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final created = await commands.add(
        title: '周会',
        startDate: '2030-06-20',
        startTime: '10:00',
        endTime: '11:00',
        repeat: 'weekly',
      );
      expect(created.ok, isTrue, reason: '重复日程忽略 endDate：有结束时刻、无结束日合法（M1）');
      final id = _eventIdOf(created);
      var state = await commands.store.loadState();
      expect(state.events.single.endDate, isNull);
      expect(state.events.single.repeat, 'weekly');

      final updated = await commands.update(
        id,
        startTime: '15:00',
        endTime: '16:00',
      );
      expect(updated.ok, isTrue);
      state = await commands.store.loadState();
      final event = state.events.single;
      expect((event.startTime, event.endTime), ('15:00', '16:00'));
      expect(event.endDate, isNull, reason: '只改时刻：不把系列起始日补写成 endDate（M1）');
      expect(event.repeat, 'weekly');
    });

    test('非重复日程「有 endTime、无 endDate」仍拒绝（不放宽）', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final r = await commands.add(
        title: '单场',
        startDate: '2030-06-20',
        startTime: '10:00',
        endTime: '11:00',
      );
      expect(r.ok, isFalse);
      expect(r.reason, errScheduleEndBeforeStart);
      expect(
        raw.has(ScheduleStore.scheduleKey),
        isFalse,
        reason: '整次拒绝：一个字节都不写',
      );
    });
  });

  // ── PA-1A · M5 / M7：结束时刻没有依附对象时给**专用**原因码，不复用
  //   「结束早于开始」（M5 的误报：只取消重复被说成时间顺序错；M7：开始
  //   时刻为空时结束时刻无所依附）。
  group('PA-1A · M5 / M7 结束时刻的专用拒绝', () {
    test(
      'M7：startTime 空 + endTime 非空 → errScheduleEndTimeWithoutStart、不写库',
      () async {
        final raw = FakeRawStore();
        final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
        final r = await commands.add(
          title: '单场',
          startDate: '2030-06-20',
          endDate: '2030-06-20',
          endTime: '11:00',
        );
        expect(r.ok, isFalse);
        expect(r.reason, errScheduleEndTimeWithoutStart);
        expect(
          raw.has(ScheduleStore.scheduleKey),
          isFalse,
          reason: '整次拒绝：一个字节都不写',
        );
      },
    );

    test('M5：重复日程取消重复 → errScheduleEndDateRequired；补结束日后可取消', () async {
      final raw = FakeRawStore();
      final commands = _scheduleCommands(ScheduleStore(rawStore: raw));
      final created = await commands.add(
        title: '周会',
        startDate: '2030-06-20',
        startTime: '10:00',
        endTime: '11:00',
        repeat: 'weekly',
      );
      expect(created.ok, isTrue);
      final id = _eventIdOf(created);

      final r = await commands.update(id, repeat: 'none');
      expect(r.ok, isFalse);
      expect(r.reason, errScheduleEndDateRequired, reason: '专用原因码：不复用「结束早于开始」');
      var state = await commands.store.loadState();
      var event = state.events.single;
      expect(event.repeat, 'weekly', reason: '失败不落库');
      expect(event.endTime, '11:00');
      expect(event.endDate, isNull);

      final cleared = await commands.update(id, clearRepeat: true);
      expect(
        cleared.reason,
        errScheduleEndDateRequired,
        reason: 'clearRepeat 入口同一原因码',
      );

      final withEndDate = await commands.update(
        id,
        repeat: 'none',
        endDate: '2030-06-20',
      );
      expect(withEndDate.ok, isTrue, reason: '补了结束日期就能只取消重复');
      state = await commands.store.loadState();
      event = state.events.single;
      expect(event.repeat, 'none');
      expect(event.endDate, '2030-06-20');
      expect(event.endTime, '11:00');
    });
  });

  group('T2 revision bump（**仅显式改期**；PRO-AC-42）', () {
    Future<TodoCommands> withSeededTask(FakeRawStore store) async {
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(title: '买菜', dueISO: '2030-06-20', dueTime: '19:00');
      return commands;
    }

    test('改 dueISO → +1；改 dueTime → +1；只改标题 → 不变', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);

      final rename = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'title': '买菜 x2'},
      );
      expect(rename.ok, isTrue);
      expect(_revisionOf(rename), 1, reason: '**只改标题不 bump**');

      final reschedule = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'dueISO': '2030-07-01'},
      );
      expect(reschedule.ok, isTrue);
      expect(_revisionOf(reschedule), 2, reason: '**显式改 dueDate → +1**');

      final retime = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'dueTime': '20:30'},
      );
      expect(retime.ok, isTrue);
      expect(_revisionOf(retime), 3, reason: '**显式改 dueTime → +1**');
    });

    test('写**相同的** dueISO → 不 bump（值没变 = 非显式改期）', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);
      final id = (await _findId(commands))!;
      final same = await commands.edit(id, <String, dynamic>{
        'dueISO': '2030-06-20',
      });
      expect(same.ok, isTrue);
      expect(_revisionOf(same), 1, reason: '相同截止的普通编辑不新增次数（PRO-AC-49 尾句）');
    });

    test('deadlineRevision / ledger 不许经 patch 直改（唯一入口是改期语义）', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);
      final r = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{
          'deadlineRevision': 99,
          'ledger': <String, dynamic>{'state': 'consumed'},
        },
      );
      expect(r.ok, isTrue);
      expect(_revisionOf(r), 1, reason: '直改被剥除');
      expect((r.data! as Map<String, dynamic>)['task']['ledger'], isNull);
    });
  });

  group('T3 complete 幂等 / uncomplete 撤销语义', () {
    test('重复任务完成生成**唯一一条**下一期；重放完成已删对象 → not_found', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '跑步',
        dueISO: '2030-06-20',
        repeat: 'weekly',
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;

      final done = await commands.complete(id);
      expect(done.ok, isTrue);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      expect(generatedId, isNotNull, reason: '每周任务 → 生成下一期');

      // 下一期独立账：revision 1、无 ledger。
      final state = await commands.store.loadState();
      final next = state.tasks.firstWhere((t) => t['id'] == generatedId);
      expect(next['deadlineRevision'], 1);

      // 重放完成（同一 id，已完成）→ already_done（幂等，不重写、不再生）。
      final replay = await commands.complete(id);
      expect(replay.ok, isFalse);
      expect(replay.reason, 'already_done');
      final after = await commands.store.loadState();
      expect(
        after.tasks.where((t) => t['repeat'] == 'weekly').length,
        2,
        reason: '**不多生**（本期 + 唯一一条下一期）',
      );

      // 删除后重放 → not_found（PRO-AC-56：无对象复活）。
      await commands.delete(id);
      final gone = await commands.complete(id);
      expect(gone.ok, isFalse);
      expect(gone.reason, CommandOutcome.reasonNotFound);
    });

    test('uncomplete：撤销完成只回退本条（下一期保留；整体回滚已随 undoComplete 删除）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '跑步',
        dueISO: '2030-06-20',
        repeat: 'weekly',
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;
      final done = await commands.complete(id);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      expect(generatedId, isNotNull);

      // 窗口内撤销（受控时钟 +4999ms）→ 只回退本条。
      final undo = await commands.uncomplete(
        id,
        clock: () => _fixedNow().add(const Duration(milliseconds: 4999)),
      );
      expect(undo.ok, isTrue);
      final state = await commands.store.loadState();
      expect(
        state.tasks.where((t) => t['id'] == generatedId).length,
        1,
        reason: '下一期**保留**（uncomplete 不删下一期；C02-1 / AD-032）',
      );
      final restored = state.tasks.firstWhere((t) => t['id'] == id);
      expect(restored['done'], isFalse);
      expect(restored['doneAt'], isNull);

      // 撤销后再完成 → 照常成功（撤销不保留已完成事实）。
      final redo = await commands.complete(id);
      expect(redo.ok, isTrue);
    });
  });

  group('T4 setReminder / resolveReminderAmbiguity', () {
    test('setReminder 不 bump revision（PRO-AC-42）；显式 off 与未配置区分', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '买菜',
        dueISO: '2030-06-20',
        dueTime: '19:00',
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;

      final set = await commands.setReminder(id, <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
      });
      expect(set.ok, isTrue);
      final task =
          (set.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(task['deadlineRevision'], 1, reason: '**只改提醒配置 → 不 +1**');
      expect((task['reminder']! as Map<String, dynamic>)['sound'], 'silent');

      final off = await commands.setReminder(id, <String, dynamic>{
        'mode': 'off',
      });
      final offTask =
          (off.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(
        (offTask['reminder']! as Map<String, dynamic>)['mode'],
        'off',
        reason: '**显式关闭**照保存',
      );

      final unset = await commands.setReminder(id, null);
      final unsetTask =
          (unset.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(unsetTask['reminder'], isNull, reason: '**未配置**（与 off 区分，U16）');
    });

    test('resolveReminderAmbiguity：occurrence 必须 1|2；未配置 → reminder_not_configured', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '买菜',
        dueISO: '2030-06-20',
        dueTime: '19:00',
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;

      final bad = await commands.resolveReminderAmbiguity(id, 3);
      expect(bad.reason, 'occurrence_invalid');

      // ⚠️ **B04-1 后「走 add 新建 → 未配置(null)」已不可构造**：add 未显式
      //   给提醒时落 `kTodoNewTaskDefaultReminder`（todo_commands.dart:123-124
      //   `reminder ?? kTodoNewTaskDefaultReminder`）→ 新任务恒有配置。
      //   null 只剩**迁移存量**（不经 add）→ 本用例显式构造该形态（与
      //   `B3 下一期提醒继承` 的迁移播种同法），保持 `reminder_not_configured`
      //   语义的覆盖不丢。
      await commands.store.mutate((List<TodoTask> tasks) {
        final idx = tasks.indexWhere((t) => t['id'] == id);
        final next = Map<String, dynamic>.of(tasks[idx]);
        next['reminder'] = null; // 迁移存量形态（未配置）
        final list = List<TodoTask>.of(tasks);
        list[idx] = next;
        return list;
      });

      final notConfigured = await commands.resolveReminderAmbiguity(id, 1);
      expect(notConfigured.ok, isFalse);
      expect(notConfigured.reason, 'reminder_not_configured');

      await commands.setReminder(id, <String, dynamic>{
        'mode': 'atDeadline',
        'sound': 'inherit',
      });
      final ok = await commands.resolveReminderAmbiguity(id, 2);
      expect(ok.ok, isTrue);
      final task =
          (ok.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(
        (task['reminder']! as Map<String, dynamic>)['occurrence'],
        2,
        reason: '消歧结果持久化（PRO-AC-68 的保存面）',
      );
    });
  });

  group('T5 notes 命令（码点上限 / 同因失败）', () {
    test(
      '正文空白 → note_body_empty；正文 5001 码点 → note_body_too_long（不偷裁）',
      () async {
        final store = FakeRawStore();
        final commands = NotesCommands(NotesStore(rawStore: store));

        final empty = await commands.add(body: '   ');
        expect(empty.reason, 'note_body_empty');

        final long = 'A' * 5001;
        final tooLong = await commands.add(body: long);
        expect(tooLong.reason, 'note_body_too_long');
        expect(
          store.has('shelf-life-manager-v1_notes'),
          isFalse,
          reason: '**不偷裁落库**',
        );
      },
    );

    test('5000 码点整好可存（含非 BMP 码点计数）', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      const emoji = '🈯'; // 1 个码点 = 2 个 UTF-16 代码单元
      final body = emoji * 2500; // 2500 码点
      final ok = await commands.add(body: body);
      expect(ok.ok, isTrue);
      final note =
          (ok.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
      expect(note['body'].toString().runes.length, 2500);

      final boundary = 'A' * 5000;
      final exact = await commands.add(body: boundary);
      expect(exact.ok, isTrue, reason: '5000 码点整好 = 合法（≤）');
    });

    test('显式标题 51 码点 → note_title_too_long；空标题 = 派生路径', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final tooLong = await commands.add(title: 'T' * 51, body: '正文');
      expect(tooLong.reason, 'note_title_too_long');

      final derived = await commands.add(title: null, body: '首行即标题');
      final note =
          (derived.data! as Map<String, dynamic>)['note']
              as Map<String, dynamic>;
      expect(note['title'], isNull, reason: '**派生标题不落库**（§2.1）');
    });

    test('append：合并超限整次拒绝（原文不动）；同因失败码一致（AUX-AC-31）', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final created = await commands.add(body: 'A' * 4990);
      final id =
          ((created.data! as Map<String, dynamic>)['note']
                  as Map<String, dynamic>)['id']!
              as String;

      final merged = await commands.append(id, text: 'B' * 11);
      expect(merged.ok, isFalse);
      expect(merged.reason, 'note_body_too_long', reason: '与 add 同因同码');
      final state = await commands.store.loadState();
      expect(state.notes.first.body.length, 4990, reason: '**原文不动**');

      final ghost = await commands.append('n-ghost', text: 'x');
      expect(ghost.reason, CommandOutcome.reasonNotFound);
    });

    test('update：空标题 = 回派生路径；删除后对象消失', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final created = await commands.add(title: '标题', body: '正文');
      final id =
          ((created.data! as Map<String, dynamic>)['note']
                  as Map<String, dynamic>)['id']!
              as String;

      final cleared = await commands.update(id, title: '');
      final note =
          (cleared.data! as Map<String, dynamic>)['note']
              as Map<String, dynamic>;
      expect(note['title'], isNull, reason: '清空显式标题 → 派生路径');

      final deleted = await commands.delete(id);
      expect(deleted.ok, isTrue);
      final again = await commands.delete(id);
      expect(again.ok, isFalse);
      expect(again.reason, CommandOutcome.reasonNotFound);
    });
  });

  group('H1 habit 命令（校验 / 唯一性 / 原子删除）', () {
    test(
      '名称校验：空白 → habit_name_empty；换行 → habit_name_multiline；31 码点 → too_long',
      () async {
        final store = FakeRawStore();
        final commands = HabitsCommands(HabitsStore(rawStore: store));
        expect((await commands.create(name: '  ')).reason, 'habit_name_empty');
        expect(
          (await commands.create(name: '跑\n步')).reason,
          'habit_name_multiline',
        );
        expect(
          (await commands.create(name: '跑' * 31)).reason,
          'habit_name_too_long',
        );
        expect(
          store.has('shelf-life-manager-v1_habits'),
          isFalse,
          reason: '校验失败不落库',
        );
      },
    );

    test('创建（创建日 = 提交时本地日）+ 今日打卡幂等（HABIT-AC-02）', () async {
      // ⚠️ **受控时钟**：habitTodayKey 走 `coreNow`（2026-11-26 冻结）——
      //   S2 时漏注入、真实日历翻天后暴露（2026-11-27 复跑发现，S3 修复）。
      coreNow = _fixedNow;
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: ' 跑步 ');
      final habit =
          (created.data! as Map<String, dynamic>)['habit']
              as Map<String, dynamic>;
      expect(habit['name'], '跑步', reason: 'trim 后落库');
      expect(
        habit['createdAtLocalDay'],
        '2026-11-26',
        reason: '**受控时钟的本地日**（冻结）',
      );

      final first = await commands.checkIn(habit['id']! as String);
      expect(first.ok, isTrue);
      expect((first.data! as Map<String, dynamic>)['alreadyChecked'], isFalse);

      final second = await commands.checkIn(habit['id']! as String);
      expect(second.ok, isTrue);
      expect(
        (second.data! as Map<String, dynamic>)['alreadyChecked'],
        isTrue,
        reason: '第二次如实「今天已打过卡」；数据不变',
      );

      final state = await commands.store.loadState();
      expect(
        state.checkins.where((c) => c.habitId == habit['id']).length,
        1,
        reason: '**(habitId, dateKey) 唯一**（队列内存在性检查）',
      );
    });

    test('uncheckToday：撤销 / 重复撤销幂等 / 未打如实（§15.2 候选口径）', () async {
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: '跑步');
      final id =
          (created.data! as Map<String, dynamic>)['habit']['id']! as String;

      final uncheckBefore = await commands.uncheckToday(id);
      expect(
        (uncheckBefore.data! as Map<String, dynamic>)['wasChecked'],
        isFalse,
        reason: '**未打如实**（数据不变）',
      );

      await commands.checkIn(id);
      final uncheck = await commands.uncheckToday(id);
      expect((uncheck.data! as Map<String, dynamic>)['wasChecked'], isTrue);
      final uncheckAgain = await commands.uncheckToday(id);
      expect(
        (uncheckAgain.data! as Map<String, dynamic>)['wasChecked'],
        isFalse,
        reason: '重复撤销幂等',
      );
    });

    test('delete 连带全部打卡（同一提交；范围如实回报）', () async {
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: '跑步');
      final id =
          (created.data! as Map<String, dynamic>)['habit']['id']! as String;
      await commands.checkIn(id);

      // 手工补一条历史打卡（模拟多日记录）→ 删除必须连带。
      final seeded = await commands.store.mutate(
        (List<Habit> habits, List<CheckIn> checkins) => (
          habits: habits,
          checkins: <CheckIn>[
            ...checkins,
            CheckIn(habitId: id, dateKey: '2026-11-20', updatedAt: 1),
          ],
        ),
      );
      expect(seeded['ok'], isTrue);

      final deleted = await commands.delete(id);
      expect(deleted.ok, isTrue);
      expect(
        (deleted.data! as Map<String, dynamic>)['removedCheckins'],
        2,
        reason: '**范围如实**（今日 + 历史 = 2 条）',
      );
      final state = await commands.store.loadState();
      expect(state.habits.where((h) => h.id == id).length, 0);
      expect(
        state.checkins.where((c) => c.habitId == id).length,
        0,
        reason: '**同信封同提交 → 无孤儿**',
      );
    });
  });

  group('P1 ReminderPlanning 注入（确定性层贯通命令层）', () {
    test('命令结果附带计划：过点 → unplanned；未来 → scheduled（无 DND）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(
        TodoStore(rawStore: store),
        planning: _FixedPlanning(),
      );

      // ⚠️ B04-1（AD-018）：新建未显式给提醒 → 命令层落**默认配置**
      //   （不再是 null）；现在 = 本地 2026-11-26 10:00，明天日期-only 默认
      //   → 基础点今天 07:00 已过 → unplanned（过点不排贯通命令层）。
      final past = await commands.add(title: '买菜', dueISO: '2026-11-27');
      final pastTask =
          (past.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(
        (pastTask['reminder']! as Map<String, dynamic>)['mode'],
        'default',
        reason: 'B04-1：新建默认提醒配置（AD-018）',
      );
      final pastPlan =
          (past.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(
        pastPlan.state,
        'unplanned',
        reason: '默认基础点 = 今天 07:00 已过（PRO-AC-21）',
      );

      // 显式未配置（迁移语义，setReminder(null)）→ reminder null → none
      //   （**零追发**贯通命令层，AD-029②）。
      final unset = await commands.setReminder(pastTask['id']! as String, null);
      final unsetTask =
          (unset.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(unsetTask['reminder'], isNull);
      expect(
        ((unset.data! as Map<String, dynamic>)['plan']! as ReminderPlan).state,
        'none',
        reason: 'reminder=null → none（迁移零追发）',
      );

      // 配置默认提醒后重算 → 基础点已过 → unplanned。
      final configured = await commands.setReminder(
        pastTask['id']! as String,
        <String, dynamic>{'mode': 'default', 'sound': 'inherit'},
      );
      final configuredPlan =
          (configured.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(
        configuredPlan.state,
        'unplanned',
        reason: '**过点不排**（PRO-AC-21 命令层贯通）',
      );
      expect(
        configuredPlan.basePointEpoch,
        DateTime.utc(2026, 11, 25, 23, 0).millisecondsSinceEpoch,
        reason: '基础点 = 今天 07:00 本地（UTC+8）→ 前一日 23:00 UTC',
      );

      // 未来截止 + 默认 → scheduled（计划点未来）。
      final future = await commands.add(
        title: '交报告',
        dueISO: '2027-01-20',
        reminder: <String, dynamic>{'mode': 'default', 'sound': 'inherit'},
      );
      final futurePlan =
          (future.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(futurePlan.state, 'scheduled');
    });
  });

  group('B1 新建默认提醒（B04-1 · AD-018）', () {
    test(
      '未显式给提醒：日期-only → mode default（planner 展开 D−1 07:00，未来 → scheduled）',
      () async {
        final store = FakeRawStore();
        final commands = _todoCommands(
          TodoStore(rawStore: store),
          planning: _FixedPlanning(),
        );
        // 现在 = 本地 2026-11-26 10:00；截止 11-30（仅日期）→ 基础点 11-29 07:00 未来。
        final r = await commands.add(title: '交房租', dueISO: '2026-11-30');
        expect(r.ok, isTrue);
        final task =
            (r.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
        expect(task['reminder'], <String, dynamic>{
          'mode': 'default',
          'sound': 'inherit',
        }, reason: '落库即默认配置（不是 null）');
        final plan = (r.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
        expect(plan.state, 'scheduled');
        expect(
          plan.basePointEpoch,
          DateTime.utc(2026, 11, 28, 23, 0).millisecondsSinceEpoch,
          reason: '默认基础点 = D−1 07:00 本地（AD-018 仅日期默认）',
        );
      },
    );

    test('有时刻任务未显式给提醒 → 同样落默认配置（有时刻默认提前 1 天经全局设置展开）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(
        TodoStore(rawStore: store),
        planning: _FixedPlanning(),
      );
      final r = await commands.add(
        title: '开会',
        dueISO: '2026-11-30',
        dueTime: '09:00',
      );
      expect(r.ok, isTrue);
      final task =
          (r.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect((task['reminder']! as Map<String, dynamic>)['mode'], 'default');
      // 有时刻 default → planner 按 defaultLead（1d）展开 → 基础点 11-29 09:00。
      final plan = (r.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(plan.state, 'scheduled');
      expect(
        plan.basePointEpoch,
        DateTime.utc(2026, 11, 29, 1, 0).millisecondsSinceEpoch,
        reason: '提前 1 天（日历日回退）= 11-29 09:00 本地',
      );
    });

    test('显式 reminder 形状非法 → reminder_invalid（默认注入不吞校验）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final bad = await commands.add(
        title: '买菜',
        reminder: <String, dynamic>{'mode': '每小时'},
      );
      expect(bad.ok, isFalse);
      expect(bad.reason, 'reminder_invalid');
    });
  });

  group('B2 edit 合并校验（B03-1 命令侧：空标题不落库、同因拒绝）', () {
    test('标题改空白 → title_empty 整次拒绝（不落库；库内原值不动）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(title: '买菜', dueISO: '2030-06-20');
      final id = (await _findId(commands))!;
      final r = await commands.edit(id, <String, dynamic>{'title': '   '});
      expect(r.ok, isFalse);
      expect(r.reason, 'title_empty');
      final state = await commands.store.loadState();
      expect(state.tasks.single['title'], '买菜', reason: '**原值不动**');
      expect(state.tasks.single['dueISO'], '2030-06-20');
    });

    test('重复 + 清空到期日 → repeat_need_due（与 add 同因，不再静默改不重复）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '跑步',
        dueISO: '2030-06-20',
        repeat: 'weekly',
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;
      final r = await commands.edit(id, <String, dynamic>{'dueISO': ''});
      expect(r.ok, isFalse);
      expect(r.reason, 'repeat_need_due', reason: '与新增路径同因失败（AUX-AC-31）');
      final state = await commands.store.loadState();
      expect(state.tasks.single['repeat'], 'weekly', reason: '不再被静默清成不重复');
    });

    test('改非法日期 → date_invalid；合法编辑照常（校验只在意图上，不动未提及字段）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(title: '买菜', dueISO: '2030-06-20');
      final id = (await _findId(commands))!;
      final bad = await commands.edit(id, <String, dynamic>{
        'dueISO': '2030-13-99',
      });
      expect(bad.ok, isFalse);
      expect(bad.reason, 'date_invalid');

      final ok = await commands.edit(id, <String, dynamic>{'note': '下班路上买'});
      expect(ok.ok, isTrue);
    });
  });

  group('B3 下一期提醒继承（B03-2 · AD-031）', () {
    test('父代显式配置 → 子代原样继承（同配置落库）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '跑步',
        dueISO: '2030-06-20',
        repeat: 'weekly',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '1d',
          'sound': 'silent',
        },
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;
      final done = await commands.complete(id);
      expect(done.ok, isTrue);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      expect(generatedId, isNotNull);
      final state = await commands.store.loadState();
      final child = state.tasks.firstWhere((t) => t['id'] == generatedId);
      expect(child['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '1d',
        'sound': 'silent',
      }, reason: 'AD-031：显式配置原样继承');
    });

    test('父代未配置（迁移存量 null）→ 子代同样不提醒（null 保持 null，不另配默认）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      // 迁移存量：直接播种 reminder=null 的重复任务（绕过 add 的默认注入）。
      await commands.store.mutate((List<TodoTask> tasks) {
        final task = todoMakeTaskV2(<String, dynamic>{
          'id': 't-mig',
          'title': '迁移的周任务',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2030-06-20',
          'repeat': 'weekly',
          'now': DateTime.now(),
        });
        task['reminder'] = null;
        return <TodoTask>[...tasks, task];
      });
      final done = await commands.complete('t-mig');
      expect(done.ok, isTrue);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      final state = await commands.store.loadState();
      final child = state.tasks.firstWhere((t) => t['id'] == generatedId);
      expect(
        child['reminder'],
        isNull,
        reason: 'AD-031：null 继承 null（不按新任务默认另配）',
      );
    });

    test('AD-035 协同：父代带时刻 → 下一期同推时刻（reminder 继承 AD-031 不变）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(
        title: '浇花',
        dueISO: '2030-06-20',
        dueTime: '19:15',
        repeat: 'daily',
        reminder: <String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
          'sound': 'inherit',
        },
      );
      final id =
          ((created.data! as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']!
              as String;
      final done = await commands.complete(id);
      expect(done.ok, isTrue);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      final state = await commands.store.loadState();
      final child = state.tasks.firstWhere((t) => t['id'] == generatedId);
      expect(
        child['dueISO'],
        '2030-06-21',
        reason: 'daily 下一期 = 日期 +1 天（`todoNextDue` 既有口径不动）',
      );
      expect(child['dueTime'], '19:15', reason: 'AD-035：时刻原样保留（不再漂移数小时）');
      expect(child['reminder'], <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'inherit',
      }, reason: 'AD-031：reminder 继承不受 AD-035 影响（分层协同）');
      expect(
        child['deadlineRevision'],
        1,
        reason: '下一期 = 新 task、新 revision（PRO-AC-28）',
      );
    });
  });

  group(
    'B4 取消完成（C02-1 + B08-3 · AD-032 立规、AD-034 修订 5s→15s：只回退本条 + 15 秒硬窗口）',
    () {
      Future<(TodoCommands, String, String?)> weeklyDone(
        FakeRawStore store,
      ) async {
        final commands = _todoCommands(TodoStore(rawStore: store));
        final created = await commands.add(
          title: '跑步',
          dueISO: '2030-06-20',
          repeat: 'weekly',
        );
        final id =
            ((created.data! as Map<String, dynamic>)['task']
                    as Map<String, dynamic>)['id']!
                as String;
        final done = await commands.complete(id);
        final generatedId =
            (done.data! as Map<String, dynamic>)['generatedId'] as String?;
        return (commands, id, generatedId);
      }

      test('窗口内取消：本条回未完成；下一期原样保留（不动、不删）', () async {
        final (commands, id, generatedId) = await weeklyDone(FakeRawStore());
        final r = await commands.uncomplete(
          id,
          clock: () => _fixedNow().add(const Duration(milliseconds: 4999)),
        );
        expect(r.ok, isTrue);
        final state = await commands.store.loadState();
        expect(state.tasks.firstWhere((t) => t['id'] == id)['done'], isFalse);
        expect(state.tasks.firstWhere((t) => t['id'] == id)['doneAt'], isNull);
        expect(
          state.tasks.where((t) => t['id'] == generatedId).length,
          1,
          reason: '只回退本条：已生成的下一期不动（C02-1）',
        );
      });

      test('恰 15 秒整 = 超窗拒绝（AD-034 修订）；超窗后下一期与本条完成态都不动', () async {
        final (commands, id, generatedId) = await weeklyDone(FakeRawStore());
        final r = await commands.uncomplete(
          id,
          clock: () => _fixedNow().add(const Duration(seconds: 15)),
        );
        expect(r.ok, isFalse);
        expect(
          r.reason,
          errUndoWindowExpired,
          reason: '0 ≤ elapsed < 15000ms（AD-034 硬窗口，恰窗整 = 已超窗）',
        );
        final state = await commands.store.loadState();
        expect(state.tasks.firstWhere((t) => t['id'] == id)['done'], isTrue);
        expect(state.tasks.where((t) => t['id'] == generatedId).length, 1);
      });

      test('缺 doneAt 的历史完成条 → 拒绝（无法证明窗口，不猜）', () async {
        final store = FakeRawStore();
        final commands = _todoCommands(TodoStore(rawStore: store));
        await commands.store.mutate((List<TodoTask> tasks) {
          final task = todoMakeTaskV2(<String, dynamic>{
            'id': 't-legacy',
            'title': '旧完成条',
            'source': todoSourceManual,
            'createdAt': 0,
            'dueISO': '2030-06-20',
            'now': DateTime.now(),
          });
          task['done'] = true;
          task['doneAt'] = null;
          return <TodoTask>[...tasks, task];
        });
        final r = await commands.uncomplete('t-legacy');
        expect(r.ok, isFalse);
        expect(r.reason, errUndoWindowExpired);
      });

      test('未完成 → todo_not_done；不存在 → not_found', () async {
        final store = FakeRawStore();
        final commands = _todoCommands(TodoStore(rawStore: store));
        final created = await commands.add(title: '买菜');
        final id =
            ((created.data! as Map<String, dynamic>)['task']
                    as Map<String, dynamic>)['id']!
                as String;
        final notDone = await commands.uncomplete(id);
        expect(notDone.ok, isFalse);
        expect(notDone.reason, 'todo_not_done');
        final gone = await commands.uncomplete('t-ghost');
        expect(gone.ok, isFalse);
        expect(gone.reason, CommandOutcome.reasonNotFound);
      });
    },
  );
}
