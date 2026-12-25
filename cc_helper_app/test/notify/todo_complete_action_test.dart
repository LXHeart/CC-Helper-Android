// ============================================================================
// test/notify/todo_complete_action_test.dart —— 通知「完成」动作的**后台完成
// 事务**（批 9 S5 · §3.6 / §7 S5 验证门）
// ----------------------------------------------------------------------------
// 依据：工程设计 §3.6（opId 幂等 + journal + 串行队列内重读权威校验 + 同一
//       提交内完成/生成下一期；失败/结果不明不假报）+ PRO-AC-51~58 + AD-025
//       （重复点击、陈旧版本、已完成/已删除不得误写或重复生成下一期）。
//
// 【分层纪律】
//   · 本文件是**组件/集成层**：内存会话（SerialWriteQueue 真串行）+ 文件
//     journal（临时目录）+ fake 可见面；失败注入走 FakeRawStore 的
//     `failWriteKeys`（写失败 = 持久化失败）；
//   · PRO-AC-24/61/62（声音/分组）在 todo_reminder_publisher_test.dart；
//     模拟器走查另证（§8.2）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart' show seedTask, taskOf;

/// fake 可见面（记录撤销；失败可编排）。
class _FakeVisibleNotifications implements TodoCompleteNotifications {
  final List<String> retired = <String>[];

  @override
  Future<void> retireChild(String todoId) async {
    retired.add(todoId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;
  late TodoCompleteJournal journal;
  late _FakeVisibleNotifications visible;
  late TodoStore store;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp(
      'todo_complete_journal_test',
    );
    journal = TodoCompleteJournal('${tmpDir.path}/journal.json');
    visible = _FakeVisibleNotifications();
  });

  tearDown(() async {
    await tmpDir.delete(recursive: true);
  });

  TodoCompleteTransaction tx() => TodoCompleteTransaction(
    store: store,
    journal: journal,
    notifications: visible,
  );

  /// 建内存会话（主信封 + todo 信封共用一条真串行队列）。
  TodoStore buildStore([FakeRawStore? raw]) {
    final rawStore = raw ?? FakeRawStore();
    final todoStore = TodoStore(rawStore: rawStore);
    return todoStore;
  }

  const reminder = <String, dynamic>{'mode': 'atDeadline'};
  const weekly = <String, dynamic>{'mode': 'atDeadline'};

  /// 父代**显式**提醒配置（AD-031 继承断言用；形状与界面上可配的一致）。
  const explicitReminder = <String, dynamic>{
    'mode': 'offset',
    'offset': '1h',
    'sound': 'silent',
    'channel': 'notification',
  };

  /// 播种一条**每周重复**任务（seedTask 不带 repeat → 播后补挂）。
  Future<void> seedWeekly(
    TodoStore todoStore, {
    required String id,
    required String dueISO,
    int deadlineRevision = 1,
    Map<String, dynamic>? ledger,
    bool done = false,
  }) async {
    await seedTask(
      todoStore,
      id: id,
      dueISO: dueISO,
      reminder: weekly,
      deadlineRevision: deadlineRevision,
      ledger: ledger,
      done: done,
    );
    final result = await todoStore.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == id);
      tasks[idx]['repeat'] = 'weekly';
      return tasks;
    });
    if (result['ok'] != true) throw StateError('seedWeekly failed');
  }

  /// 覆写某条的**父代提醒配置**（AD-031：显式配置 / 迁移存量 null 两种形态）。
  ///
  /// ⚠️ 走 [todoNormalizeReminder] 收敛 → 与生产落库形状一致（不手搓半成品）。
  Future<void> setReminder(
    TodoStore todoStore,
    String id,
    Map<String, dynamic>? config,
  ) async {
    final result = await todoStore.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == id);
      tasks[idx]['reminder'] = todoNormalizeReminder(config);
      return tasks;
    });
    if (result['ok'] != true) throw StateError('setReminder failed');
  }

  /// 给某条任务写顺延计数（PA-2A 测试辅助：构造「已顺延 N 天」的前置状态）。
  Future<void> setPostponeCount(
    TodoStore todoStore,
    String id,
    int count,
  ) async {
    final result = await todoStore.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == id);
      tasks[idx]['postponeCount'] = count;
      return tasks;
    });
    if (result['ok'] != true) throw StateError('setPostponeCount failed');
  }

  group('journal（提交意图序）', () {
    test('intent → done；同键 intent 不重复写；statusOf 可查', () async {
      final ok = await journal.writeIntent(
        opId: 'complete:t-1:1',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(ok, isTrue);
      expect(await journal.statusOf('complete:t-1:1'), 'intent');
      expect(await journal.markDone('complete:t-1:1'), isTrue);
      expect(await journal.statusOf('complete:t-1:1'), 'done');
      // 重放写 intent（崩溃恢复重试）→ 不覆盖 done。
      await journal.writeIntent(
        opId: 'complete:t-1:1',
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(await journal.statusOf('complete:t-1:1'), 'done');
      expect(await journal.statusOf('complete:t-2:1'), isNull);
    });

    test('坏文件/缺文件 → 空账如实降级，不抛', () async {
      final bad = TodoCompleteJournal('${tmpDir.path}/broken.json');
      await File(bad.path).writeAsString('not-json');
      expect(await bad.statusOf('x'), isNull);
      expect(await bad.markDone('x'), isFalse);
    });

    test(
      'hasPendingIntent：intent 未翻 done = true；done 后 = false（D-B9-02）',
      () async {
        expect(await journal.hasPendingIntent('t-1'), isFalse);
        await journal.writeIntent(
          opId: 'complete:t-1:1',
          todoId: 't-1',
          deadlineRevision: 1,
          generation: 1,
        );
        expect(
          await journal.hasPendingIntent('t-1'),
          isTrue,
          reason: 'intent 未确认 = 详情页示「通知完成」未确认状态行',
        );
        // 另一条待办的 intent 不影响本条。
        await journal.writeIntent(
          opId: 'complete:t-2:1',
          todoId: 't-2',
          deadlineRevision: 1,
          generation: 1,
        );
        expect(await journal.hasPendingIntent('t-1'), isTrue);
        expect(await journal.hasPendingIntent('t-9'), isFalse);
        // 翻 done → 未确认消失。
        await journal.markDone('complete:t-1:1');
        expect(await journal.hasPendingIntent('t-1'), isFalse);
      },
    );

    test('hasPendingIntent：坏文件 → 如实 false（状态行不出，不抛）', () async {
      final bad = TodoCompleteJournal('${tmpDir.path}/broken2.json');
      await File(bad.path).writeAsString('[broken');
      expect(await bad.hasPendingIntent('t-1'), isFalse);
    });

    test('连续写入 33 个未完成 intent 不抛 RangeError，且全部保留', () async {
      for (var i = 0; i < 33; i++) {
        expect(
          await journal.writeIntent(
            opId: 'pending-$i',
            todoId: 'pending-todo-$i',
            deadlineRevision: 1,
            generation: 1,
          ),
          isTrue,
        );
      }
      for (var i = 0; i < 33; i++) {
        expect(await journal.statusOf('pending-$i'), 'intent');
        expect(await journal.hasPendingIntent('pending-todo-$i'), isTrue);
      }
    });

    test('pending 与 done 混合压缩时不丢未决项，completed 历史最多保留 32 条', () async {
      for (var i = 0; i < 32; i++) {
        await journal.writeIntent(
          opId: 'done-$i',
          todoId: 'done-todo-$i',
          deadlineRevision: 1,
          generation: 1,
        );
        expect(await journal.markDone('done-$i'), isTrue);
      }
      for (var i = 0; i < 33; i++) {
        await journal.writeIntent(
          opId: 'mixed-pending-$i',
          todoId: 'mixed-todo-$i',
          deadlineRevision: 1,
          generation: 1,
        );
      }
      // The final write triggers compaction after the pending records exist.
      expect(await journal.statusOf('mixed-pending-0'), 'intent');
      expect(await journal.statusOf('mixed-pending-32'), 'intent');
      expect(await journal.statusOf('done-0'), 'done');
      expect(await journal.statusOf('done-31'), 'done');
    });
  });

  group('完成事务 · 通过与幂等（PRO-AC-51/53/55）', () {
    test('有效通知「完成」→ completed：任务完成、无下一期（非重复）、撤通知、journal done', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{
          'generation': 2,
          'state': 'consumed',
          'publishState': 'ok',
        },
      );
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 2,
      );
      expect(outcome.status, 'completed');
      expect(outcome.generatedId, isNull, reason: '非重复任务不生成下一期');
      expect((await taskOf(store, 't-1'))?['done'], true);
      expect(visible.retired, <String>['t-1'], reason: '提交成功才撤通知（§3.6）');
      expect(await journal.statusOf(todoCompleteOpId('t-1', 1)), 'done');
    });

    test('重复任务完成 → 生成**唯一一条**下一期（新 id、revision=1、无账；PRO-AC-57）', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'w-1',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      await setReminder(store, 'w-1', explicitReminder);
      final outcome = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'completed');
      expect(outcome.generatedId, isNotNull);
      final read = await store.loadState();
      final nextTasks = read.tasks
          .where(
            (TodoTask t) => t['id'] != 'w-1' && t['source'] == todoSourceRepeat,
          )
          .toList();
      expect(nextTasks, hasLength(1), reason: '至多一条下一期');
      final next = nextTasks.first;
      expect(next['id'], outcome.generatedId);
      expect(next['done'], isNot(true));
      expect(next['dueISO'], '2030-06-17', reason: '每周顺延 7 天');
      expect(
        next['deadlineRevision'],
        1,
        reason: '新 task、新 revision（PRO-AC-28）',
      );
      expect(next['ledger'], isNull, reason: '独立账（无账零追发）');
      // ⚠️ **AD-031**：下一期**原样继承父代提醒配置**（与命令层
      //   `TodoCommands.complete`、仓库层 `PersistedTodoRepository.complete`
      //   同源同一函数 `todoNormalizeReminder`）——通知完成不比命令层多给、
      //   也不比命令层少给资格。
      expect(
        (await taskOf(store, 'w-1'))?['reminder'],
        explicitReminder,
        reason: '父代确为显式配置',
      );
      expect(
        next['reminder'],
        explicitReminder,
        reason: 'AD-031：父代显式配置 → 下一期同配置（mode/offset/sound 逐字段）',
      );
    });

    test('父代未配置提醒（迁移存量 null）→ 下一期仍 null（不按新任务默认另配）', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'w-null',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      // 迁移存量形态：父代 reminder = null（AD-029② 迁移零追发）。
      await setReminder(store, 'w-null', null);
      expect(
        (await taskOf(store, 'w-null'))?['reminder'],
        isNull,
        reason: '父代确为 null',
      );
      final outcome = await tx().run(
        todoId: 'w-null',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'completed');
      expect(outcome.generatedId, isNotNull);
      final next = await taskOf(store, outcome.generatedId!);
      expect(next, isNotNull);
      expect(
        next!['reminder'],
        isNull,
        reason: 'AD-031：null 继承 null（不按新任务默认另配）',
      );
    });

    test('重复点击同通知（同 opId）→ alreadyDone：不重写、不重复生成下一期（PRO-AC-53）', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'w-1',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      final first = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(first.status, 'completed');
      final second = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(second.status, 'alreadyDone');
      expect(second.generatedId, isNull);
      final read = await store.loadState();
      expect(
        read.tasks.where((TodoTask t) => t['source'] == todoSourceRepeat),
        hasLength(1),
        reason: '不重复生成下一期',
      );
      expect(visible.retired, <String>['w-1'], reason: '第二次不再撤/重绘他人状态');
    });

    test('同一期已在别处完成（详情页）→ 旧通知完成动作幂等反馈（PRO-AC-55）', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
        done: true,
      );
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'alreadyDone');
      expect((await taskOf(store, 't-1'))?['done'], true, reason: '状态不变');
    });

    test('同 isolate 并发双投递（队列串行化）→ 至多一次有效完成（PRO-AC-53）', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'w-1',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      final outcomes = await Future.wait(<Future<TodoCompleteOutcome>>[
        tx().run(todoId: 'w-1', deadlineRevision: 1, generation: 1),
        tx().run(todoId: 'w-1', deadlineRevision: 1, generation: 1),
      ]);
      final completed = outcomes
          .where((TodoCompleteOutcome o) => o.status == 'completed')
          .length;
      expect(completed, 1, reason: '同键至多一次有效转换');
      final read = await store.loadState();
      expect(
        read.tasks.where((TodoTask t) => t['source'] == todoSourceRepeat),
        hasLength(1),
      );
    });

    // ── PA-2A · 工单漏项（经主会话授权补入，提问 dwfq-924e39dd-2；**不是用户
    //   的授权**）：完成清零顺延计数。依据：设计第二章 §3.4 / §9 A8（「任务
    //   完成时清零」不分入口）。完成待办有三条各自直接调 L1 `todoCompleteTask`
    //   的落库路径（命令层 / 仓库层 / 本通知旁路），三条同源——以下钉通知这条。
    test('顺延计数：通知完成 → 被完成的一条清零，同库另一条不动', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 'p-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      await seedTask(
        store,
        id: 'p-2',
        dueISO: '2030-06-21',
        reminder: reminder,
      );
      await setPostponeCount(store, 'p-1', 3);
      await setPostponeCount(store, 'p-2', 5);
      expect(
        (await taskOf(store, 'p-1'))?['postponeCount'],
        3,
        reason: '前置：已顺延 3 天',
      );

      final outcome = await tx().run(
        todoId: 'p-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'completed');
      final done = await taskOf(store, 'p-1');
      expect(done?['done'], true);
      expect(done?['postponeCount'], 0, reason: '任务完成时清零（与命令层同口径）');
      final other = await taskOf(store, 'p-2');
      expect(other?['done'], isNot(true));
      expect(other?['postponeCount'], 5, reason: '同库另一条的计数没被碰');
    });

    test('顺延计数：重复任务通知完成 → 本期清零，生成的下一期从 0 起', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'p-w',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      await setPostponeCount(store, 'p-w', 3);
      final outcome = await tx().run(
        todoId: 'p-w',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'completed');
      expect(outcome.generatedId, isNotNull, reason: '重复任务 → 生成下一期');
      expect(
        (await taskOf(store, 'p-w'))?['postponeCount'],
        0,
        reason: '被完成的本期清零',
      );
      final child = await taskOf(store, outcome.generatedId!);
      expect(
        todoNormalizePostponeCount(child?['postponeCount']),
        0,
        reason: '下一期 = 新一期，计数从 0 起',
      );
    });

    test('顺延计数：已完成再点一次 → alreadyDone，权威库不写、计数仍是 0', () async {
      final raw = FakeRawStore();
      store = buildStore(raw);
      await seedTask(
        store,
        id: 'p-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      await setPostponeCount(store, 'p-1', 3);
      final first = await tx().run(
        todoId: 'p-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(first.status, 'completed');
      final writesAfterFirst = raw.writeLog.length;
      final second = await tx().run(
        todoId: 'p-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(second.status, 'alreadyDone');
      expect(raw.writeLog.length, writesAfterFirst, reason: '幂等：权威库一次都不写');
      final task = await taskOf(store, 'p-1');
      expect(task?['done'], true);
      expect(task?['postponeCount'], 0);
    });
  });

  group('完成事务 · 失效身份（PRO-AC-54/56）', () {
    test('旧 deadlineRevision → staleNotification：不完成新版本、不改他条', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-21',
        reminder: reminder,
        deadlineRevision: 2,
        ledger: <String, dynamic>{'generation': 2, 'state': 'scheduled'},
      );
      await seedTask(
        store,
        id: 't-2',
        dueISO: '2030-06-22',
        reminder: reminder,
        deadlineRevision: 1,
      );
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 2,
      );
      expect(outcome.status, 'staleNotification');
      expect(
        (await taskOf(store, 't-1'))?['done'],
        isNot(true),
        reason: '不完成新版本',
      );
      expect(
        (await taskOf(store, 't-1'))?['dueISO'],
        '2030-06-21',
        reason: '不把旧动作重定向到当前版本',
      );
      expect(
        (await taskOf(store, 't-2'))?['done'],
        isNot(true),
        reason: '不错改他条',
      );
      expect(visible.retired, isEmpty, reason: '失效动作不撤通知');
    });

    test('旧 generation → staleNotification（诚实失效，§4.2）', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{'generation': 3, 'state': 'scheduled'},
      );
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 2,
      );
      expect(outcome.status, 'staleNotification');
      expect((await taskOf(store, 't-1'))?['done'], isNot(true));
    });

    test('已删除 → notFound：无复活、无旁路新增（PRO-AC-56）', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-2',
        dueISO: '2030-06-22',
        reminder: reminder,
        deadlineRevision: 1,
      );
      final outcome = await tx().run(
        todoId: 't-gone',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'notFound');
      final read = await store.loadState();
      expect(read.tasks, hasLength(1));
      expect(read.tasks.first['id'], 't-2', reason: '组内其余任务不变');
      expect(visible.retired, isEmpty);
    });

    test('下一期已存在（重复下一期可同时存在）→ 旧动作不把完成转到下一期（PRO-AC-54）', () async {
      store = buildStore();
      await seedWeekly(
        store,
        id: 'w-1',
        dueISO: '2030-06-03',
        ledger: <String, dynamic>{'generation': 2, 'state': 'consumed'},
        done: true,
      );
      await seedWeekly(store, id: 'w-next', dueISO: '2030-06-10');
      final outcome = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 2,
      );
      expect(outcome.status, 'alreadyDone');
      expect(outcome.generatedId, isNull, reason: '不生成第二条下一期');
      expect(
        (await taskOf(store, 'w-next'))?['done'],
        isNot(true),
        reason: '不完成下一期',
      );
    });
  });

  group('完成事务 · 失败注入与结果不明（PRO-AC-51/52）', () {
    test('持久化失败（写失败注入）→ failed：不假报成功、任务未完成、无下一期、通知不撤', () async {
      final raw = FakeRawStore();
      store = buildStore(raw);
      // ⚠️ 先播种（未挂失败位），事务前再挂失败位（failWriteKeys 是常开开关）。
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      raw.failWriteKeys.add('shelf-life-manager-v1_todo');
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'failed');
      expect(outcome.ok, isFalse);
      expect(
        (await taskOf(store, 't-1'))?['done'],
        isNot(true),
        reason: '明确失败不伪造已完成',
      );
      expect(visible.retired, isEmpty, reason: '未提交成功不撤通知（可重试）');
      expect(
        await journal.statusOf(todoCompleteOpId('t-1', 1)),
        'intent',
        reason: 'journal 残留 intent 支持幂等重试',
      );
    });

    test('失败后恢复（撤失败位）重试 → 成功且只生成一条下一期（PRO-AC-52 可重试）', () async {
      final raw = FakeRawStore();
      store = buildStore(raw);
      await seedWeekly(
        store,
        id: 'w-1',
        dueISO: '2030-06-10',
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      raw.failWriteKeys.add('shelf-life-manager-v1_todo');
      final failed = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(failed.status, 'failed');
      raw.failWriteKeys.remove('shelf-life-manager-v1_todo');
      final retried = await tx().run(
        todoId: 'w-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(retried.status, 'completed');
      final read = await store.loadState();
      expect(
        read.tasks.where((TodoTask t) => t['source'] == todoSourceRepeat),
        hasLength(1),
        reason: '重试不多生下一期',
      );
    });

    test('提交异常（结果不明）→ 核对持久状态：已完成则如实 alreadyDone（PRO-AC-52）', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      // 用一个读侧抛错的 store 包装：mutate 阶段异常 → 事务走
      // _resolveAfterUnknown；先把任务手工置 done 模拟「别人已提交」。
      final outcome = await _runWithStoreCrash(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
        crashDuringMutate: true,
        markDoneBeforeVerify: true,
      );
      expect(outcome.status, 'alreadyDone', reason: '核对持久状态后再处理');
    });

    test('提交异常且未落 → unconfirmed（不假报成功也不咬定失败）', () async {
      store = buildStore();
      await seedTask(
        store,
        id: 't-1',
        dueISO: '2030-06-20',
        reminder: reminder,
        deadlineRevision: 1,
        ledger: <String, dynamic>{'generation': 1, 'state': 'consumed'},
      );
      final outcome = await _runWithStoreCrash(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
        crashDuringMutate: true,
        markDoneBeforeVerify: false,
      );
      expect(outcome.status, 'unconfirmed');
      expect(outcome.ok, isFalse);
      expect((await taskOf(store, 't-1'))?['done'], isNot(true));
    });

    test('读失败（权威库读不出来）→ failed：不写、不假报', () async {
      final raw = FakeRawStore();
      raw.failReadKeys.add('shelf-life-manager-v1_todo');
      store = buildStore(raw);
      final outcome = await tx().run(
        todoId: 't-1',
        deadlineRevision: 1,
        generation: 1,
      );
      expect(outcome.status, 'failed');
    });
  });

  group('opId 与载荷（§3.6 身份最小化）', () {
    test('opId = complete:todoId:revision（同通知重复点击 → 同键）', () {
      expect(todoCompleteOpId('t-1', 2), 'complete:t-1:2');
      expect(todoCompleteOpId('t-1', 2), todoCompleteOpId('t-1', 2));
      expect(todoCompleteOpId('t-1', 2), isNot(todoCompleteOpId('t-2', 2)));
      expect(todoCompleteOpId('t-1', 2), isNot(todoCompleteOpId('t-1', 3)));
    });

    test('payload 解码：坏前缀/缺段/非整数 → null（不宽匹配，PRO-AC-54）', () {
      expect(
        TodoReminderPayload.tryParse('todo-reminder|t-1|1|2')?.todoId,
        't-1',
      );
      expect(TodoReminderPayload.tryParse('expiry|t-1|1|2'), isNull);
      expect(TodoReminderPayload.tryParse('todo-reminder|t-1|1'), isNull);
      expect(TodoReminderPayload.tryParse('todo-reminder|t-1|x|2'), isNull);
      expect(TodoReminderPayload.tryParse(''), isNull);
      expect(TodoReminderPayload.tryParse(null), isNull);
    });
  });
}

/// 「提交异常」注入路径：mutate 里抛错（模拟存储异常/结果不明），随后事务
/// 重读权威库核对持久状态（PRO-AC-52 的「结果不明」组件面）。
Future<TodoCompleteOutcome> _runWithStoreCrash({
  required String todoId,
  required int deadlineRevision,
  required int generation,
  required bool crashDuringMutate,
  required bool markDoneBeforeVerify,
}) async {
  final base = TodoStore(rawStore: FakeRawStore());
  await seedTask(
    base,
    id: todoId,
    dueISO: '2030-06-20',
    reminder: const <String, dynamic>{'mode': 'atDeadline'},
    deadlineRevision: deadlineRevision,
    ledger: <String, dynamic>{'generation': generation, 'state': 'consumed'},
  );

  final tmp = await Directory.systemTemp.createTemp('todo_complete_crash_test');
  addTearDown(() => tmp.delete(recursive: true));
  final journal = TodoCompleteJournal('${tmp.path}/journal.json');

  // 包装 store：mutate 抛错；loadState 可透传（核对持久状态）。
  final crashStore = _CrashingMutateTodoStore(base, crashDuringMutate);
  if (markDoneBeforeVerify) {
    // 模拟「异常发生前提交其实已落」（另一 isolate 已完成）。
    await base.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == todoId);
      tasks[idx]['done'] = true;
      return tasks;
    });
  }
  final outcome =
      await TodoCompleteTransaction(
        store: crashStore,
        journal: journal,
        notifications: _FakeVisibleNotifications(),
      ).run(
        todoId: todoId,
        deadlineRevision: deadlineRevision,
        generation: generation,
      );
  return outcome;
}

/// mutate 阶段抛错的 store 包装（读侧透传）。
class _CrashingMutateTodoStore implements TodoStore {
  _CrashingMutateTodoStore(this._inner, this.crashDuringMutate);

  final TodoStore _inner;
  final bool crashDuringMutate;

  @override
  Future<TodoReadResult> loadState() => _inner.loadState();

  @override
  Future<Map<String, dynamic>> mutate(
    List<TodoTask>? Function(List<TodoTask> tasks) fn,
  ) async {
    if (crashDuringMutate) {
      throw StateError('injected crash during mutate');
    }
    return _inner.mutate(fn);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
