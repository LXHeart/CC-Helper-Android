// ============================================================================
// test/notify/reminder_commander_test.dart —— 排程生命周期（批 9 S4 · §3.3）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.3（建立/不建立/
//       取消/重排 + 桥失败不冒称已排）+ §2.2（generation 重排 +1、业务提交成功
//       后才调桥、revision 不动）+ PRO-AC-19/21/22/26/41（取消 / 过点 / 额度）。
//
// 【分层】内存会话 + fake 桥；断言账写入与桥调用的真实效果与幂等性。
// ============================================================================

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/notify/missed_reminders.dart'
    show missedTodoReminders;
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);
const ReminderGlobalSettings dndOn = ReminderGlobalSettings(dndEnabled: true);

int local(int y, int m, int d, int hh, int mm, [int ss = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

void main() {
  setUp(resetCoreDb);

  group('期望态矩阵 · syncTask（§3.3）', () {
    late FakeRawStore raw;
    late TodoStore todoStore;
    late FakeTodoAlarmGateway bridge;
    late ReminderCommander commander;
    var nowMs = 0;

    setUp(() {
      raw = FakeRawStore();
      todoStore = TodoStore(rawStore: raw);
      bridge = FakeTodoAlarmGateway();
      final deps = TodoAlarmDeps(
        session: StorageSession(
          StorageService(rawStore: raw, todoStore: todoStore),
        ),
        zone: zone,
        settings: () => noDnd,
        bridge: bridge,
        publisher: FakeTodoReminderPublisher(),
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      commander = ReminderCommander(deps);
    });

    Future<void> seed(
      String id, {
      String? dueTime,
      Map<String, dynamic>? reminder,
      Map<String, dynamic>? ledger,
      int revision = 1,
      bool done = false,
    }) async {
      final result = await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final task = todoMakeTaskV2(<String, dynamic>{
          'id': id,
          'title': '买菜',
          'source': todoSourceManual,
          'createdAt': 0,
          'dueISO': '2030-06-20',
          'now': DateTime.now(),
        });
        task['dueTime'] = dueTime;
        task['reminder'] = todoNormalizeReminder(reminder);
        task['deadlineRevision'] = revision;
        if (done) task['done'] = true; // ⚠️ todoMakeTask 不读输入 done → 构建后补。
        task['ledger'] = todoNormalizeLedger(ledger);
        return <Map<String, dynamic>>[...tasks, task];
      });
      if (result['ok'] != true) throw StateError('seed failed');
    }

    test('reminder=null：不建账、不排程（迁移零追发，AD-029②）', () async {
      await seed('c-null');
      nowMs = local(2030, 6, 10, 12, 0);
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-null'))!,
      );
      expect(entry.decision, 'keep');
      expect(entry.reason, 'notConfigured');
      expect(await ledgerOfTask(todoStore, 'c-null'), isNull);
      expect(bridge.scheduled, isEmpty);
    });

    test('明确时刻的待办通知在首次排程与恢复时都标记，日期和系统时钟任务除外', () async {
      nowMs = local(2030, 6, 19, 12, 0);
      await seed(
        'timed',
        dueTime: '18:00',
        reminder: {'mode': 'offset', 'offset': '10m'},
      );
      await seed('date', reminder: {'mode': 'atDeadline'});
      await seed(
        'clock',
        dueTime: '18:00',
        reminder: {'mode': 'atDeadline', 'channel': 'alarm'},
      );
      await seed(
        'custom',
        reminder: {
          'mode': 'custom',
          'customAt': {'dateKey': '2030-06-20', 'time': '14:30'},
        },
      );
      for (final id in ['timed', 'date', 'clock', 'custom']) {
        await commander.syncTask((await load(todoStore, id))!);
        await commander.syncTask(
          (await load(todoStore, id))!,
          forceRearmBridge: true,
        );
      }
      expect(bridge.scheduled.map((alarm) => alarm.timedTodo), [
        true,
        true,
        false,
        false,
        false,
        false,
        true,
        true,
      ]);
      expect(bridge.scheduled.first.atMs, local(2030, 6, 20, 17, 50));
    });

    test('mode=off：撤桥 + 无账（显式关闭从未排程 → 只撤桥）', () async {
      await seed('c-off', reminder: {'mode': 'off'});
      nowMs = local(2030, 6, 10, 12, 0);
      final entry = await commander.syncTask((await load(todoStore, 'c-off'))!);
      expect(entry.decision, 'cancel');
      expect(
        await ledgerOfTask(todoStore, 'c-off'),
        isNull,
        reason: '从未排程不建 canceled 账',
      );
      expect(bridge.cancelled, isNotEmpty);
    });

    test('mode=off 且曾有活账：账 → canceled（PRO-AC-19/26）', () async {
      await seed(
        'c-off2',
        reminder: {'mode': 'off'},
        ledger: {'generation': 1, 'state': 'scheduled'},
      );
      nowMs = local(2030, 6, 10, 12, 0);
      await commander.syncTask((await load(todoStore, 'c-off2'))!);
      expect(((await ledgerOfTask(todoStore, 'c-off2')))?['state'], 'canceled');
    });

    test('过点（基础点已过）：不排、账 unplanned（U9 / PRO-AC-21/47）', () async {
      await seed(
        'c-past',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 18, 30); // 基础点 18:00 已过、截止 19:00 未到
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-past'))!,
      );
      expect(entry.decision, 'unplan');
      expect(
        ((await ledgerOfTask(todoStore, 'c-past')))?['state'],
        'unplanned',
      );
      expect(bridge.scheduled, isEmpty, reason: '顺延目标未到也救不了');
    });

    for (final state in ['consumed', 'skipped', 'canceled']) {
      test('过点保留 $state 终局，只撤残留桥', () async {
        final ledger = <String, dynamic>{
          'generation': 7,
          'state': state,
          'plannedAtEpoch': local(2030, 6, 20, 18, 0),
          'plannedAtZone': 'Asia/Shanghai',
          if (state == 'consumed') ...{
            'consumedAtEpoch': local(2030, 6, 20, 18, 0, 20),
            'publishState': 'ok',
          },
        };
        await seed(
          'terminal',
          dueTime: '18:00',
          reminder: {'mode': 'atDeadline'},
          ledger: ledger,
        );
        nowMs = local(2030, 6, 21, 12, 0);
        raw.writeLog.clear();
        final entry = await commander.syncTask(
          (await load(todoStore, 'terminal'))!,
        );
        expect(entry.decision, 'keep');
        expect(entry.reason, 'terminal:$state');
        expect(await ledgerOfTask(todoStore, 'terminal'), ledger);
        expect(raw.writeLog, isEmpty);
        expect(bridge.scheduled, isEmpty);
        expect(bridge.cancelled, [todoAlarmRequestCode('terminal')]);
      });
    }

    for (final state in ['consumed', 'skipped', 'canceled', 'publishFailed']) {
      test('真实编辑 $state 仅改标题、配置或切换时区不复活，改期后新版本排程', () async {
        nowMs = local(2030, 6, 21, 12, 0);
        final ledger = <String, dynamic>{
          'state': state == 'publishFailed' ? 'consumed' : state,
          'generation': 7,
          'plannedAtEpoch': local(2030, 6, 20, 18, 0),
          'plannedAtZone': 'Asia/Shanghai',
          if (state == 'consumed' || state == 'publishFailed') ...{
            'publishState': state == 'consumed' ? 'ok' : 'publishFailed',
            'consumedAtEpoch': local(2030, 6, 20, 18, 0, 20),
          },
        };
        await seed(
          'edit',
          dueTime: '18:00',
          reminder: {'mode': 'atDeadline'},
          ledger: ledger,
        );
        final commands = TodoCommands(todoStore);
        final missed = state == 'skipped' || state == 'publishFailed';
        Future<void> checkOld() async {
          final task = (await load(todoStore, 'edit'))!;
          expect(task['deadlineRevision'], 1);
          expect(task['ledger'], ledger);
          expect(
            missedTodoReminders([task], nowMs).map((item) => item.ackKey),
            [if (missed) 'edit|1'],
          );
        }

        await checkOld();
        expect((await commands.edit('edit', {'title': '新标题'})).ok, isTrue);
        await commander.syncAll();
        await checkOld();
        expect(
          (await commands.edit('edit', {
            'reminder': {'mode': 'atDeadline', 'sound': 'silent'},
          })).ok,
          isTrue,
        );
        final anotherZone = ReminderCommander(
          TodoAlarmDeps(
            session: StorageSession(
              StorageService(rawStore: raw, todoStore: todoStore),
            ),
            zone: const FixedOffsetZone(offsetMinutes: -480),
            settings: () => noDnd,
            bridge: bridge,
            publisher: FakeTodoReminderPublisher(),
            now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
          ),
        );
        await anotherZone.syncAll();
        await checkOld();
        expect(bridge.scheduled, isEmpty);
        expect(
          (await commands.edit('edit', {'dueISO': '2030-06-23'})).ok,
          isTrue,
        );
        expect(await ledgerOfTask(todoStore, 'edit'), {
          'state': 'unplanned',
          'generation': 7,
        });
        await commander.syncAll();
        final latest = (await load(todoStore, 'edit'))!;
        expect(latest['deadlineRevision'], 2);
        expect(latest['ledger']['state'], 'scheduled');
        expect(latest['ledger']['generation'], 8);
        expect(latest['ledger']['publishState'], isNull);
        expect(missedTodoReminders([latest], nowMs), isEmpty);
        expect(bridge.scheduled.single.payload.deadlineRevision, 2);
        expect(bridge.scheduled.single.atMs, local(2030, 6, 23, 18, 0));
      });
    }

    test('实际只改截止时刻也会开启新周期，重复保存同一时刻不递增', () async {
      nowMs = local(2030, 6, 20, 12, 0);
      await seed(
        'time',
        dueTime: '10:00',
        reminder: {'mode': 'atDeadline'},
        ledger: {'state': 'skipped', 'generation': 4},
      );
      final commands = TodoCommands(todoStore);
      for (var i = 0; i < 2; i++) {
        expect((await commands.edit('time', {'dueTime': '18:00'})).ok, isTrue);
        await commander.syncAll();
        expect((await load(todoStore, 'time'))!['deadlineRevision'], 2);
      }
      expect(bridge.scheduled.single.payload.generation, 5);
      expect(bridge.scheduled.single.atMs, local(2030, 6, 20, 18, 0));
    });

    test('歧义挂起写入前台账已被认领，事务内保留认领', () async {
      nowMs = local(2030, 6, 10, 12, 0);
      await seed(
        'overlap',
        dueTime: '07:00',
        reminder: {'mode': 'atDeadline'},
        ledger: {'generation': 7, 'state': 'scheduled'},
      );
      late Future<Map<String, dynamic>> claim;
      final racing = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: const _AmbiguousZone(),
          settings: () {
            claim = mutateTaskLedger(
              todoStore,
              'overlap',
              (current) => mergeLedgerPatch(current, {
                'state': 'consumed',
                'publishState': 'ok',
              }),
            );
            return noDnd;
          },
          bridge: bridge,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        ),
      );
      final result = await racing.syncTask((await load(todoStore, 'overlap'))!);
      expect((await claim)['ok'], isTrue);
      expect(result.reason, 'terminal:consumed');
      expect(await ledgerOfTask(todoStore, 'overlap'), {
        'generation': 7,
        'state': 'consumed',
        'publishState': 'ok',
      });
      expect(bridge.scheduled, isEmpty);
    });

    test('过点同步读完后对账先写了 skipped，事务内重查后报告保留终局', () async {
      await seed(
        'race',
        dueTime: '18:00',
        reminder: {'mode': 'atDeadline'},
        ledger: {'generation': 7, 'state': 'scheduled'},
      );
      nowMs = local(2030, 6, 21, 12, 0);
      final task = (await load(todoStore, 'race'))!;
      // 设置读取发生在 syncTask 校验最新任务后、提交过点写入前。
      late Future<Map<String, dynamic>> skipping;
      final racing = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: zone,
          settings: () {
            skipping = mutateTaskLedger(
              todoStore,
              'race',
              (ledger) => mergeLedgerPatch(ledger, {'state': 'skipped'}),
            );
            return noDnd;
          },
          bridge: bridge,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        ),
      );
      raw.writeLog.clear();
      final entry = await racing.syncTask(task);
      expect((await skipping)['ok'], isTrue);
      expect(entry.decision, 'keep');
      expect(entry.reason, 'terminal:skipped');
      expect(await ledgerOfTask(todoStore, 'race'), {
        'generation': 7,
        'state': 'skipped',
      });
      expect(raw.writeLog, [TodoStore.todoKey]);
      expect(bridge.scheduled, isEmpty);
      expect(bridge.cancelled, [todoAlarmRequestCode('race')]);
    });

    test('unplanned 准终局：时区漂移（同墙钟、epoch 移动）→ 不复活（keep）', () async {
      await seed(
        'c-drift',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 18, 30);
      await commander.syncTask(
        (await load(todoStore, 'c-drift'))!,
      ); // 记 unplanned + 墙钟指纹
      // 时区东移（epoch 变、墙钟不变）：新 zone 下重算基础点仍已过但墙钟相同。
      final drifted = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: const FixedOffsetZone(offsetMinutes: 9 * 60), // UTC+9
          settings: () => noDnd,
          bridge: bridge,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(
            DateTime.utc(2030, 6, 20, 9, 30).millisecondsSinceEpoch -
                9 * 60 * 60000,
            isUtc: true,
          ),
        ),
      );
      final entry = await drifted.syncTask((await load(todoStore, 'c-drift'))!);
      expect(entry.decision, 'keep');
      expect(entry.reason, 'unplanned-keeps', reason: '过点不因换区复活（PRO-AC-21 对偶）');
      expect(
        ((await ledgerOfTask(todoStore, 'c-drift')))?['state'],
        'unplanned',
      );
      expect(bridge.scheduled, isEmpty);
    });

    test('unplanned 重开：真编辑（墙钟基础点变了）→ 重新排程（§3.3 编辑资格）', () async {
      await seed(
        'c-reopen',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 18, 30);
      await commander.syncTask(
        (await load(todoStore, 'c-reopen'))!,
      ); // unplanned
      // 用户改期（命令层会 bump revision；此处模拟改后落库的任务）。
      await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final idx = tasks.indexWhere((t) => t['id'] == 'c-reopen');
        final next = Map<String, dynamic>.of(tasks[idx]);
        next['dueISO'] = '2030-06-25';
        next['deadlineRevision'] = 2;
        final list = List<Map<String, dynamic>>.of(tasks);
        list[idx] = next;
        return list;
      });
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-reopen'))!,
      );
      expect(entry.decision, 'schedule', reason: '真编辑 → 重开排程');
      final ledger = await ledgerOfTask(todoStore, 'c-reopen');
      expect(ledger?['state'], 'scheduled');
      expect(ledger?['generation'], 1);
    });

    test('基础点未来：建立排程（gen 1）+ 桥按载荷排程（§3.3 第 3 步）', () async {
      await seed(
        'c-sched',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0); // 基础点 18:00 未来
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-sched'))!,
      );
      expect(entry.decision, 'schedule');
      final ledger = await ledgerOfTask(todoStore, 'c-sched');
      expect(ledger?['state'], 'scheduled');
      expect(ledger?['generation'], 1);
      expect(ledger?['plannedAtEpoch'], local(2030, 6, 20, 18, 0));
      expect(bridge.scheduled.single.atMs, local(2030, 6, 20, 18, 0));
      expect(bridge.scheduled.single.payload.generation, 1);
      expect(bridge.scheduled.single.payload.deadlineRevision, 1);
    });

    test('落账失败不排桥；恢复写盘后可重试同一计划', () async {
      await seed(
        'c-save-fail',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final task = (await load(todoStore, 'c-save-fail'))!;
      final before = raw.disk[TodoStore.todoKey];
      raw.failWriteKeys.add(TodoStore.todoKey);

      final failed = await commander.syncTask(task);

      expect(failed.decision, 'drop');
      expect(failed.reason, 'ledgerSaveFailed');
      expect(bridge.scheduled, isEmpty);
      expect(raw.disk[TodoStore.todoKey], before);
      expect(await ledgerOfTask(todoStore, 'c-save-fail'), isNull);

      raw.failWriteKeys.remove(TodoStore.todoKey);
      final retried = await commander.syncTask(task);
      expect(retried.decision, 'schedule');
      expect(retried.reason, isNull);
      expect(bridge.scheduled, hasLength(1));
      expect((await ledgerOfTask(todoStore, 'c-save-fail'))?['generation'], 1);
    });

    for (final done in <bool>[true, false]) {
      test('${done ? '完成' : '关闭提醒'}撤账失败如实报告，仍尽力撤桥', () async {
        final id = done ? 'c-done-save-fail' : 'c-off-save-fail';
        await seed(
          id,
          done: done,
          dueTime: '19:00',
          reminder: done
              ? <String, dynamic>{'mode': 'offset', 'offset': '1h'}
              : <String, dynamic>{'mode': 'off'},
          ledger: <String, dynamic>{'generation': 1, 'state': 'scheduled'},
        );
        nowMs = local(2030, 6, 20, 10, 0);
        final task = (await load(todoStore, id))!;
        raw.failWriteKeys.add(TodoStore.todoKey);

        final failed = await commander.syncTask(task);

        expect(failed.decision, 'drop');
        expect(failed.reason, 'ledgerSaveFailed');
        expect(bridge.cancelled, contains(todoAlarmRequestCode(id)));
        expect((await ledgerOfTask(todoStore, id))?['state'], 'scheduled');

        raw.failWriteKeys.remove(TodoStore.todoKey);
        final retried = await commander.syncTask(task);
        expect(retried.decision, 'cancel');
        expect((await ledgerOfTask(todoStore, id))?['state'], 'canceled');
      });
    }

    test('旧计划快照不得覆盖后来已消费的台账或再次排桥', () async {
      await seed(
        'c-stale-consumed',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final stale = (await load(todoStore, 'c-stale-consumed'))!;
      await todoStore.mutate(
        (tasks) => <Map<String, dynamic>>[
          for (final task in tasks)
            if (task['id'] == 'c-stale-consumed')
              <String, dynamic>{
                ...task,
                'ledger': <String, dynamic>{
                  'generation': 2,
                  'state': 'consumed',
                  'publishState': 'ok',
                },
              }
            else
              task,
        ],
      );
      final before = raw.disk[TodoStore.todoKey];

      final entry = await commander.syncTask(stale);

      expect(entry.decision, 'drop');
      expect(entry.reason, 'staleTask');
      expect(raw.disk[TodoStore.todoKey], before);
      expect(bridge.scheduled, isEmpty);
      expect(
        (await ledgerOfTask(todoStore, 'c-stale-consumed'))?['state'],
        'consumed',
      );
    });

    test('旧计划快照不得重排已完成或已改期的任务', () async {
      nowMs = local(2030, 6, 20, 10, 0);
      for (final done in <bool>[true, false]) {
        final id = done ? 'c-stale-done' : 'c-stale-edited';
        await seed(
          id,
          dueTime: '19:00',
          reminder: {'mode': 'offset', 'offset': '1h'},
        );
        final stale = (await load(todoStore, id))!;
        await todoStore.mutate(
          (tasks) => <Map<String, dynamic>>[
            for (final task in tasks)
              if (task['id'] == id)
                <String, dynamic>{
                  ...task,
                  if (done) 'done': true,
                  if (!done) 'dueTime': '20:00',
                  if (!done) 'deadlineRevision': 2,
                }
              else
                task,
          ],
        );
        final before = raw.disk[TodoStore.todoKey];

        final entry = await commander.syncTask(stale);

        expect(entry.decision, 'drop');
        expect(entry.reason, 'staleTask');
        expect(raw.disk[TodoStore.todoKey], before);
        expect(bridge.scheduled, isEmpty);
      }
    });

    test('过期快照不得撤掉后来改期建立的新闹钟', () async {
      await seed(
        'c-stale-expired',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 20, 0);
      final stale = (await load(todoStore, 'c-stale-expired'))!;
      await todoStore.mutate(
        (tasks) => <Map<String, dynamic>>[
          for (final task in tasks)
            if (task['id'] == 'c-stale-expired')
              <String, dynamic>{
                ...task,
                'dueISO': '2030-06-25',
                'deadlineRevision': 2,
              }
            else
              task,
        ],
      );
      await commander.syncTask((await load(todoStore, 'c-stale-expired'))!);
      expect(bridge.scheduled, hasLength(1));
      final before = raw.disk[TodoStore.todoKey];

      final entry = await commander.syncTask(stale);

      expect(entry.reason, 'staleTask');
      expect(bridge.cancelled, isEmpty);
      expect(bridge.scheduled, hasLength(1));
      expect(raw.disk[TodoStore.todoKey], before);
    });

    test('幂等：同计划重跑 → keep（generation 不空转，PRO-AC-22）', () async {
      await seed(
        'c-idem',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      await commander.syncTask((await load(todoStore, 'c-idem'))!);
      final before = await ledgerOfTask(todoStore, 'c-idem');
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-idem'))!,
      );
      expect(entry.decision, 'keep');
      expect(entry.reason, 'samePlan');
      final after = await ledgerOfTask(todoStore, 'c-idem');
      expect(
        after?['generation'],
        before?['generation'],
        reason: 'generation 不变',
      );
      expect(bridge.scheduled, hasLength(1), reason: '桥不重复排');
    });

    for (final deferred in [false, true]) {
      test('同目标改期后更新载荷失败可重试，并发同步只成功一次，顺延=$deferred', () async {
        const id = 'revision-rearm';
        nowMs = local(2030, 6, 19, 12, 0);
        await seed(
          id,
          dueTime: deferred ? '07:30' : '18:00',
          reminder: {'mode': 'atDeadline'},
        );
        final sync = ReminderCommander(
          TodoAlarmDeps(
            session: StorageSession(
              StorageService(rawStore: raw, todoStore: todoStore),
            ),
            zone: zone,
            settings: () => dndOn,
            bridge: bridge,
            publisher: FakeTodoReminderPublisher(),
            now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
          ),
        );
        await sync.syncTask((await load(todoStore, id))!);
        final first = bridge.scheduled.single;
        expect(first.payload.deadlineRevision, 1);
        expect(first.payload.generation, 1);
        expect(
          first.atMs,
          deferred ? local(2030, 6, 20, 8, 5) : local(2030, 6, 20, 18, 0),
        );
        final commands = TodoCommands(todoStore);
        final patch = <String, dynamic>{
          'dueTime': deferred ? '08:30' : '19:00',
          'reminder': {'mode': 'offset', 'offset': '1h'},
        };
        Future<void> failEdit(Map<String, dynamic> changes) async {
          final before = raw.disk[TodoStore.todoKey];
          raw.writeLog.clear();
          raw.failWriteKeys.add(TodoStore.todoKey);
          final failed = await commands.edit(id, changes);
          raw.failWriteKeys.remove(TodoStore.todoKey);
          expect(failed.ok, isFalse);
          expect(failed.reason, 'save_failed');
          expect(raw.writeLog, [TodoStore.todoKey]);
          expect(raw.disk[TodoStore.todoKey], before);
        }

        await failEdit(patch);
        expect(
          todoStore.needsAlarmRefresh(id, 2, 1),
          isFalse,
          reason: '写盘失败不能提前登记版本 2',
        );
        expect(
          (await sync.syncTask((await load(todoStore, id))!)).reason,
          'samePlan',
        );
        expect(bridge.scheduled, hasLength(1));
        expect((await commands.edit(id, patch)).ok, isTrue);
        final updated = (await load(todoStore, id))!;
        expect(updated['deadlineRevision'], 2);
        bridge.scheduleSucceeds = false;
        expect((await sync.syncTask(updated)).reason, 'bridgeScheduleFailed');
        expect(todoStore.needsAlarmRefresh(id, 2, 1), isTrue);
        // 版本 2 仍待重挂。再一次改期没写成，不能丢掉原来的重试请求。
        await failEdit({'dueTime': deferred ? '09:30' : '20:00'});
        expect(
          todoStore.needsAlarmRefresh(id, 2, 1),
          isTrue,
          reason: '版本 3 写盘失败须保留版本 2 的重试请求',
        );
        expect(todoStore.needsAlarmRefresh(id, 3, 1), isFalse);
        expect(await load(todoStore, id), updated);
        bridge.scheduleSucceeds = true;
        final retries = await Future.wait([
          sync.syncTask(updated),
          sync.syncTask(updated),
        ]);
        expect(
          retries.map((e) => e.reason),
          unorderedEquals(['rearmBridge', 'samePlan']),
        );
        expect(todoStore.needsAlarmRefresh(id, 2, 1), isFalse);
        expect((await commands.edit(id, {'title': '只改标题'})).ok, isTrue);
        expect(
          (await sync.syncTask((await load(todoStore, id))!)).reason,
          'samePlan',
        );
        expect(bridge.scheduled.map((e) => e.payload.deadlineRevision), [
          1,
          2,
          2,
        ]);
        expect(
          bridge.scheduled.every((e) => e.payload.generation == 1),
          isTrue,
        );
        expect(bridge.scheduled.every((e) => e.atMs == first.atMs), isTrue);
        expect(await ledgerOfTask(todoStore, id), updated['ledger']);
      });
    }

    test('改期重排：计划目标变化 → generation+1（U11）', () async {
      await seed(
        'c-re',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      await commander.syncTask((await load(todoStore, 'c-re'))!);
      // 用户改期（数据中心/命令层先改库；此处直接模拟改后的任务）。
      await todoStore.mutate((List<Map<String, dynamic>> tasks) {
        final idx = tasks.indexWhere((t) => t['id'] == 'c-re');
        final next = Map<String, dynamic>.of(tasks[idx]);
        next['dueISO'] = '2030-06-25';
        next['deadlineRevision'] = 2;
        final list = List<Map<String, dynamic>>.of(tasks);
        list[idx] = next;
        return list;
      });
      final entry = await commander.syncTask((await load(todoStore, 'c-re'))!);
      expect(entry.decision, 'schedule');
      final ledger = await ledgerOfTask(todoStore, 'c-re');
      expect(ledger?['generation'], 2, reason: '重排 +1');
      expect(bridge.scheduled.last.atMs, local(2030, 6, 25, 18, 0));
      expect(bridge.scheduled.last.payload.deadlineRevision, 2);
    });

    test('DND：账 deferred + 桥排顺延 alarm（U10；挂起不消费）', () async {
      await seed('c-dnd', dueTime: '07:00', reminder: {'mode': 'atDeadline'});
      // dndOn 的指挥器（单独构造，settings 闭集）。
      final bridge2 = FakeTodoAlarmGateway();
      final commander2 = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: zone,
          settings: () => dndOn,
          bridge: bridge2,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(
            local(2030, 6, 19, 12, 0),
            isUtc: true,
          ),
        ),
      );
      final entry = await commander2.syncTask(
        (await load(todoStore, 'c-dnd'))!,
      );
      expect(entry.decision, 'deferSchedule');
      final ledger = await ledgerOfTask(todoStore, 'c-dnd');
      expect(ledger?['state'], 'deferred');
      expect(ledger?['deferredToEpoch'], local(2030, 6, 20, 8, 5));
      expect(ledger?['deferralReason'], 'dnd');
      expect(bridge2.scheduled.single.atMs, local(2030, 6, 20, 8, 5));
      expect(bridge2.scheduled.single.timedTodo, isFalse);
    });

    test('DST gap：撤无效排程 + 仅该条挂起（U22 / PRO-AC-67/68）', () async {
      // 用假歧义 zone（UTC+8 上叠一个 overlap 墙钟）钉挂起分支。
      final commander3 = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: const _AmbiguousZone(),
          settings: () => noDnd,
          bridge: bridge,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(
            local(2030, 6, 19, 12, 0),
            isUtc: true,
          ),
        ),
      );
      await seed('c-gap', dueTime: '07:00', reminder: {'mode': 'atDeadline'});
      final entry = await commander3.syncTask(
        (await load(todoStore, 'c-gap'))!,
      );
      expect(entry.decision, 'suspend');
      expect(
        ((await ledgerOfTask(todoStore, 'c-gap')))?['state'],
        'timeNeedsConfirmation',
      );
      expect(bridge.cancelled, isNotEmpty, reason: '无效排程不得站立');
      expect(bridge.scheduled, isEmpty);
    });

    test('已完成：撤桥 + 账 canceled（PRO-AC-25/41；已消费账保留）', () async {
      await seed(
        'c-done',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
        done: true,
        ledger: {'generation': 1, 'state': 'scheduled'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-done'))!,
      );
      expect(entry.decision, 'cancel');
      expect(((await ledgerOfTask(todoStore, 'c-done')))?['state'], 'canceled');
      expect(bridge.cancelled, isNotEmpty);
    });

    test('终局账（consumed）：保留事实、仅撤残留桥（§3.4 不复活）', () async {
      await seed(
        'c-term',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
        ledger: {'generation': 1, 'state': 'consumed', 'publishState': 'ok'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-term'))!,
      );
      expect(entry.decision, 'keep');
      expect(entry.reason, 'terminal:consumed');
      expect(((await ledgerOfTask(todoStore, 'c-term')))?['state'], 'consumed');
    });

    test('桥排程失败：账已落但 entry 如实报告（不冒称已排；§3.3 第 5 步）', () async {
      bridge.scheduleSucceeds = false;
      await seed(
        'c-bfail',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-bfail'))!,
      );
      expect(entry.decision, 'schedule');
      expect(entry.reason, 'bridgeScheduleFailed');
    });

    test('首次排程失败重启后普通同步仅重挂一次，保持原代，成功后不再调用', () async {
      nowMs = local(2030, 6, 19, 12, 0);
      await seed('retry', dueTime: '19:00', reminder: {'mode': 'atDeadline'});
      bridge.scheduleSucceeds = false;
      expect((await commander.syncAll()).single.bridgeOk, isFalse);
      final fresh = TodoStore(rawStore: raw);
      final read = await fresh.loadState();
      expect(read.alarms['retry']!.confirmed, isFalse);
      expect(read.alarms['retry']!.failures, 1);
      expect(read.envelope!.containsKey('localAlarms'), isFalse);
      final resumed = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: fresh),
          ),
          zone: zone,
          settings: () => noDnd,
          bridge: bridge,
          publisher: FakeTodoReminderPublisher(),
          now: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        ),
      );
      bridge.scheduleSucceeds = true;
      await Future.wait([resumed.syncAll(), resumed.syncAll()]);
      expect((await resumed.syncAll()).single.reason, 'samePlan');
      expect(bridge.scheduled.map((item) => item.payload.generation), [1, 1]);
      expect((await fresh.loadState()).alarms['retry']!.confirmed, isTrue);
    });

    test('CC-0205 首次排程失败，完成后马上撤销也能重试同一代', () async {
      nowMs = local(2030, 6, 19, 12, 0);
      await seed('undo', dueTime: '19:00', reminder: {'mode': 'atDeadline'});
      bridge.scheduleSucceeds = false;
      expect((await commander.syncAll()).single.bridgeOk, isFalse);

      // 两笔业务写在下一次同步前完成，台账仍是原来的 scheduled。
      final commands = TodoCommands(todoStore);
      expect((await commands.complete('undo')).ok, isTrue);
      expect((await commands.uncomplete('undo')).ok, isTrue);
      bridge.scheduleSucceeds = true;
      expect((await commander.syncAll()).single.bridgeOk, isTrue);
      expect((await commander.syncAll()).single.reason, 'samePlan');
      expect(bridge.scheduled.map((item) => item.payload.generation), [1, 1]);
    });

    for (final cancel in [false, true]) {
      test('连续原生故障限次重试，改期后允许新版本排程，撤销=$cancel', () async {
        nowMs = local(2030, 6, 19, 12, 0);
        await seed(
          'limit',
          dueTime: '19:00',
          reminder: {'mode': 'atDeadline'},
          done: cancel,
        );
        bridge.scheduleSucceeds = bridge.cancelSucceeds = false;
        for (var i = 0; i < 7; i++) {
          expect((await commander.syncAll()).single.bridgeOk, isFalse);
        }
        expect(cancel ? bridge.cancelled.length : bridge.scheduled.length, 3);
        expect((await todoStore.loadState()).alarms['limit']!.failures, 3);
        await todoStore.mutate(
          (tasks) => [
            {...tasks.single, 'deadlineRevision': 2, 'done': false},
          ],
        );
        bridge.scheduleSucceeds = true;
        expect((await commander.syncAll()).single.bridgeOk, isTrue);
        expect(bridge.lastPayload!.deadlineRevision, 2);
      });
    }

    test('B04-5/C07-2：已过基础点但仍在有效窗的活账 → 不降级不撤桥（迟发留给对账器）', () async {
      await seed(
        'c-live',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
        ledger: <String, dynamic>{
          'generation': 1,
          'state': 'scheduled',
          'plannedAtEpoch': local(2030, 6, 20, 18, 0),
          'plannedAtZone': 'UTC+08:00',
        },
      );
      nowMs = local(2030, 6, 20, 18, 30); // 基础点 18:00 已过、截止 19:00 未到
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-live'))!,
      );
      expect(entry.decision, 'keep');
      expect(
        entry.reason,
        'liveWithinWindow-awaits-recovery',
        reason: '受控迟发归 RecoveryReconciler（PRO-AC-30/44/50），任意写不抢先销毁',
      );
      final ledger = await ledgerOfTask(todoStore, 'c-live');
      expect(ledger?['state'], 'scheduled', reason: '账态保持，不翻终局 unplanned');
      expect(ledger?['generation'], 1);
      expect(bridge.cancelled, isEmpty, reason: '不撤桥');
      expect(bridge.scheduled, isEmpty);
    });

    test('B04-5 对照：过点且超窗的活账 → 仍降级 unplanned（原有语义不变）', () async {
      await seed(
        'c-live2',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
        ledger: <String, dynamic>{
          'generation': 1,
          'state': 'scheduled',
          'plannedAtEpoch': local(2030, 6, 20, 18, 0),
          'plannedAtZone': 'UTC+08:00',
        },
      );
      nowMs = local(2030, 6, 20, 19, 30); // 已过截止（超窗）
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-live2'))!,
      );
      expect(entry.decision, 'unplan');
      expect(
        ((await ledgerOfTask(todoStore, 'c-live2')))?['state'],
        'unplanned',
      );
    });

    test(
      'C07-1：同靶活账 + forceRearmBridge → 强制重发桥（同 generation 覆盖，不 +1）',
      () async {
        await seed(
          'c-rearm',
          dueTime: '19:00',
          reminder: {'mode': 'offset', 'offset': '1h'},
          ledger: <String, dynamic>{
            'generation': 1,
            'state': 'scheduled',
            'plannedAtEpoch': local(2030, 6, 20, 18, 0),
            'plannedAtZone': 'UTC+08:00',
          },
        );
        nowMs = local(2030, 6, 20, 10, 0); // 计划点仍未来 → sameTarget 命中
        final entry = await commander.syncTask(
          (await load(todoStore, 'c-rearm'))!,
          forceRearmBridge: true, // 恢复来源（boot 清掉 PendingIntent）
        );
        expect(entry.decision, 'schedule');
        expect(entry.reason, 'rearmBridge');
        expect(bridge.scheduled.single.atMs, local(2030, 6, 20, 18, 0));
        expect(
          bridge.scheduled.single.payload.generation,
          1,
          reason: '同 id 幂等覆盖，代不 +1',
        );
        final ledger = await ledgerOfTask(todoStore, 'c-rearm');
        expect(ledger?['generation'], 1, reason: 'PRO-AC-22：重排不加额度');
        expect(ledger?['state'], 'scheduled');
      },
    );

    test('C07-1 对照：业务写路径（无 force）同靶 → 仍幂等 keep 不重排桥', () async {
      await seed(
        'c-idem2',
        dueTime: '19:00',
        reminder: {'mode': 'offset', 'offset': '1h'},
        ledger: <String, dynamic>{
          'generation': 1,
          'state': 'scheduled',
          'plannedAtEpoch': local(2030, 6, 20, 18, 0),
          'plannedAtZone': 'UTC+08:00',
        },
      );
      nowMs = local(2030, 6, 20, 10, 0);
      final entry = await commander.syncTask(
        (await load(todoStore, 'c-idem2'))!,
      );
      expect(entry.decision, 'keep');
      expect(entry.reason, 'samePlan');
      expect(bridge.scheduled, isEmpty, reason: '幂等省电：桥不重发');
    });
  });

  group('syncAll · 读失败与全量幂等', () {
    test('读失败 → 如实放弃本轮（不把误判写进账）', () async {
      final raw = FakeRawStore();
      raw.failReadKeys.add(TodoStore.todoKey);
      final todoStore = TodoStore(rawStore: raw);
      final commander = ReminderCommander(
        TodoAlarmDeps(
          session: StorageSession(
            StorageService(rawStore: raw, todoStore: todoStore),
          ),
          zone: zone,
          settings: () => noDnd,
          bridge: FakeTodoAlarmGateway(),
          publisher: FakeTodoReminderPublisher(),
        ),
      );
      final entries = await commander.syncAll();
      expect(entries.single.decision, 'drop');
      expect(entries.single.reason, 'readFailed');
    });
  });
}

/// 读回任务。
Future<Map<String, dynamic>?> load(TodoStore store, String id) async {
  final read = await store.loadState();
  for (final t in read.tasks) {
    if (t['id'] == id) return t;
  }
  return null;
}

/// 读回任务的账。
Future<Map<String, dynamic>?> ledgerOfTask(TodoStore store, String id) async {
  final task = await load(store, id);
  return ledgerOf(task);
}

/// 假歧义 zone（固定偏移 + 特定墙钟永远两义）——挂起分支的确定性钉子。
class _AmbiguousZone implements ReminderZone {
  const _AmbiguousZone();

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    // 2030-06-20 07:00 钉成两义（两次发生）；其余走固定偏移。
    if (dateKey == '2030-06-20' && time == '07:00') {
      return const ReminderWallClockAmbiguous(
        candidates: [
          ReminderWallClockValid(epochMs: 1909894800000, offsetMinutes: 480),
          ReminderWallClockValid(epochMs: 1909898400000, offsetMinutes: 420),
        ],
      );
    }
    return const FixedOffsetZone().resolve(dateKey, time);
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) =>
      const FixedOffsetZone().decompose(epochMs);
}
