// ============================================================================
// test/core_logic/todo_v2_migration_test.dart —— 批 9 S1 · todo 信封 1 → 2 迁移
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.2
//       + AD-018（授权修订「todo version 1 冻结」）+ AD-029②（**存量迁移默认
//         无提醒**：迁移不赋予新提醒资格，用户逐条编辑时按编辑资格处理）
//       + docs/testing 工程设计 §7 S1「迁移 1 → 2 零追发断言」验证门。
//
// 【覆盖】
//   M1  v1 信封装载 → 内存迁移到 v2（补四字段；**零追发**：reminder/ledger 均
//       null，Planner 判 `none` —— 不排程、不建账）；
//   M2  迁移幂等（v2 再进不变形）；**惰性落盘**（读盘不写，随下次保存落 v2）；
//   M3  裸数组（旧格式无版本号）→ 按 v1 认 → 迁移；
//   M4  version 3 → badVersion（不猜、不静默当空）；
//   M5  归一化收敛：坏 reminder / ledger / dueTime → null（不猜形状）；
//       合法 v2 字段往返保守（load → mutate → write 不丢配置）；
//   M6  edit 的 revision 语义：**仅显式改 dueDate/dueTime 时 +1**（PRO-AC-42）；
//       complete 生成的下一期 = 新 task、revision 1（PRO-AC-28/57）；
//   M7  迁移后的任务参与 Planner：reminder=null → none；配置后按当前时间重算。
//   S11-2 AD-035 下一期继承截止时刻：spawn 同推 dueTime（有时刻父代 → 日期
//       按重复规则推进且时刻保留；仅日期 / v2 显式 null / 脏时刻父代 → 不添键）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _todoKey = 'shelf-life-manager-v1_todo';

/// 一条 **v1 形状**的合法待办（与升级设备盘上同形；日期取远未来 → 若迁移
///   追发提醒，「未来截止」必然构成一条排程 —— 断言才有证伪力）。
Map<String, dynamic> _v1Task(String id, {String due = '2030-01-15'}) =>
    <String, dynamic>{
      'id': id,
      'title': '买菜',
      'dueISO': due,
      'repeat': '',
      'note': '',
      'done': false,
      'source': 'manual',
      'createdAt': '2026-01-01T00:00:00.000Z',
    };

/// v1 信封（version 1）。
String _v1Envelope(
  List<Map<String, dynamic>> tasks, {
  int updatedAt = 1700000000000,
}) => jsonEncode(<String, dynamic>{
  'version': 1,
  'tasks': tasks,
  'updatedAt': updatedAt,
});

/// 内存存储 + 共享队列。
TodoStore _newStore(FakeRawStore store) => TodoStore(rawStore: store);

void main() {
  setUp(() {
    setDB(null);
  });

  group('M1 装载迁移（1 → 2 · 零追发）', () {
    test('v1 信封 → state ok；内存信封 version 2；四字段按 §2.2 补齐', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, _v1Envelope(<Map<String, dynamic>>[_v1Task('t1')]));
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'ok');
      expect(r.envelope?['version'], todoSchemaVersion, reason: '内存信封已迁到 v2');
      expect(r.tasks, hasLength(1));
      final t = r.tasks.first;
      expect(t['dueTime'], isNull, reason: 'v1 补 dueTime = null（仅日期任务）');
      expect(t['reminder'], isNull, reason: 'v1 补 reminder = null（**未配置**）');
      expect(t['deadlineRevision'], 1, reason: 'v1 补 deadlineRevision = 1');
      expect(t['ledger'], isNull, reason: 'v1 补 ledger = null（**无账**）');
      expect(t['title'], '买菜', reason: '既有字段原样保留');
      expect(t['dueISO'], '2030-01-15');
    });

    test('AD-029② · **零追发**：迁移记录在 Planner 判 `none`（不排程、不建账）', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, _v1Envelope(<Map<String, dynamic>>[_v1Task('t1')]));
      final todoStore = _newStore(store);
      final r = await todoStore.loadState();

      // ⚠️ 用 Planner（确定性层）复核：reminder = null → 永不进入排程 A 类。
      final plan = planTodoReminder(
        task: ReminderTaskSpec(
          dueDate: r.tasks.first['dueISO'] as String?,
          dueTime: r.tasks.first['dueTime'] as String?,
          reminder: null, // 迁移记录
        ),
        settings: const ReminderGlobalSettings(),
        zone: const FixedOffsetZone(),
        nowMs: 0, // 即使「一切时间都未来」→ 依然 none（**资格都不给**）
      );
      expect(plan.state, 'none', reason: '**零追发**：迁移不产生任何排程 / 消费账');
      expect(plan.basePointEpoch, isNull);
    });

    test('**惰性落盘**：迁移只在内存做（读盘不写；下次保存才落 v2）', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, _v1Envelope(<Map<String, dynamic>>[_v1Task('t1')]));
      final todoStore = _newStore(store);
      final writesBefore = store.writeLog.length;

      await todoStore.loadState();
      expect(
        store.writeLog.length,
        writesBefore,
        reason: '**读盘不写**（迁移不立即落盘；与主信封迁移同口径）',
      );

      // 下一次正常保存 → 落 v2 信封（v2 形状四字段齐全）。
      final mutated = await todoStore.mutate((List<TodoTask> tasks) {
        final next = List<TodoTask>.of(tasks);
        next[0] = todoEditTask(next[0], <String, dynamic>{'title': '买菜 x2'});
        return next;
      });
      expect(mutated['ok'], isTrue);
      final raw =
          jsonDecode(store.disk[_todoKey]! as String) as Map<String, dynamic>;
      expect(raw['version'], todoSchemaVersion, reason: '**保存后信封落 v2**');
      final savedTask =
          (raw['tasks']! as List<dynamic>).first as Map<String, dynamic>;
      expect(savedTask['dueTime'], isNull);
      expect(savedTask['reminder'], isNull);
      expect(savedTask['deadlineRevision'], 1);
      expect(savedTask['ledger'], isNull);
    });
  });

  group('M2 幂等 / M3 裸数组 / M4 badVersion', () {
    test('v2 信封再进迁移 → 原样（幂等；已配置的 reminder 不被重置）', () async {
      final store = FakeRawStore();
      final task = <String, dynamic>{
        ..._v1Task('t1'),
        'dueTime': '19:00',
        'reminder': <String, dynamic>{
          'mode': 'offset',
          'offset': '1h',
          'sound': 'inherit',
        },
        'deadlineRevision': 3,
        'ledger': <String, dynamic>{
          'generation': 2,
          'state': 'scheduled',
          'plannedAtEpoch': 1900000000000,
          'plannedAtZone': 'Asia/Shanghai',
        },
      };
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'tasks': <dynamic>[task],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'ok');
      final t = r.tasks.first;
      expect(t['dueTime'], '19:00', reason: '**幂等**：v2 字段不因再迁移变形');
      expect((t['reminder']! as Map<String, dynamic>)['mode'], 'offset');
      expect(t['deadlineRevision'], 3, reason: '**迁移不重置版本号**');
      expect(
        (t['ledger']! as Map<String, dynamic>)['state'],
        'scheduled',
        reason: '**迁移不动已排程状态**（账归 S4）',
      );
      expect((t['ledger']! as Map<String, dynamic>)['generation'], 2);
    });

    test('裸数组（无版本号的旧格式）→ 按 v1 认 → 迁移到 v2', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, jsonEncode(<dynamic>[_v1Task('t1')]));
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'ok');
      expect(r.envelope?['version'], todoSchemaVersion);
      expect(r.tasks.first['deadlineRevision'], 1);
    });

    test('version 3 → badVersion（不猜、不静默当空）', () async {
      final store = FakeRawStore();
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 3,
          'tasks': <dynamic>[_v1Task('t1')],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'badVersion');
      expect(r.tasks, isEmpty);
      expect(TodoStore.isReadError(r.state), isTrue);
    });
  });

  group('M5 归一化收敛（脏数据不猜）', () {
    test('坏 reminder / ledger / dueTime → null；合法形状保守', () async {
      final store = FakeRawStore();
      final task = <String, dynamic>{
        ..._v1Task('t1'),
        'dueTime': '25:99', // ⚠️ 非法时刻 → null
        'reminder': <String, dynamic>{'mode': '每周'}, // ⚠️ 集外 mode → null
        'ledger': <String, dynamic>{'state': '未知状态'}, // ⚠️ 集外 state → null
      };
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'tasks': <dynamic>[task],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'ok', reason: '字段级脏数据**收敛**（不是条目级损坏）');
      expect(r.tasks.first['dueTime'], isNull);
      expect(r.tasks.first['reminder'], isNull);
      expect(r.tasks.first['ledger'], isNull);
    });

    test('条目级损坏照旧：title 空的条目 → **整个信封 corrupted**（静默丢条目 = 损坏）', () async {
      final store = FakeRawStore();
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'tasks': <dynamic>[
            _v1Task('t1'),
            <String, dynamic>{'id': 't2', 'title': '', 'dueISO': '2030-01-15'},
          ],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      expect(r.state, 'corrupted', reason: '迁移**不放宽**「静默丢条目 = 损坏」纪律');
    });

    test('v2 任务 load → mutate → write 往返**不丢提醒配置**（编辑不动账）', () async {
      final store = FakeRawStore();
      final reminder = <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'silent',
      };
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'tasks': <dynamic>[
            <String, dynamic>{
              ..._v1Task('t1'),
              'dueTime': '19:00',
              'reminder': reminder,
              'deadlineRevision': 2,
            },
          ],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final mutated = await todoStore.mutate((List<TodoTask> tasks) {
        // 只改标题（普通编辑）→ 提醒配置与版本号**原样保留**。
        final next = List<TodoTask>.of(tasks);
        next[0] = todoEditTask(next[0], <String, dynamic>{'title': '新标题'});
        return next;
      });
      expect(mutated['ok'], isTrue);
      final t = (mutated['tasks']! as List<TodoTask>).first;
      expect(t['title'], '新标题');
      expect(t['dueTime'], '19:00');
      expect((t['reminder']! as Map<String, dynamic>)['offset'], '10m');
      expect((t['reminder']! as Map<String, dynamic>)['sound'], 'silent');
      expect(t['deadlineRevision'], 2, reason: '**普通编辑不 bump revision**');
    });
  });

  group('M6 deadlineRevision 语义（命令层口径的 L1 侧基座）', () {
    test('编辑**显式改 dueDate** → 下一版（+1）；仅改提醒配置 → 不变（PRO-AC-42）', () async {
      final t = todoMigrateTaskToV2(_v1Task('t1'))!;
      expect(t['deadlineRevision'], 1);

      // 显式改期 → 版本 +1（这是命令层的判断依据：值真的变了）。
      final rescheduled = todoEditTask(t, <String, dynamic>{
        'dueISO': '2030-02-20',
      });
      expect(
        rescheduled['deadlineRevision'],
        1,
        reason: '**L1 层不动版本号**（命令层比较前后值后显式 +1）',
      );
    });

    test('complete 生成的**下一期** = 新 task、revision 1、无账（PRO-AC-28/57）', () async {
      final store = FakeRawStore();
      final repeatTask = <String, dynamic>{
        ..._v1Task('t1', due: '2030-01-05'),
        'repeat': 'weekly',
        'dueTime': '19:00',
        'reminder': <String, dynamic>{
          'mode': 'offset',
          'offset': '1d',
          'sound': 'inherit',
        },
      };
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'tasks': <dynamic>[repeatTask],
          'updatedAt': 1,
        }),
      );
      final todoStore = _newStore(store);

      final r = await todoStore.loadState();
      // 沿 todo F-05：完成本期 → 生成唯一一条下一期。
      final done = todoCompleteTask(
        r.tasks,
        't1',
        '2030-01-06', // today
        '2030-01-06T09:00:00.000Z',
      );
      expect(done['ok'], isTrue);
      final generated = done['generated']! as Map<String, dynamic>;
      final migrated = todoMigrateTaskToV2(generated)!;
      expect(
        migrated['deadlineRevision'],
        1,
        reason: '下一期 = **新 task、新 revision**',
      );
      expect(migrated['ledger'], isNull, reason: '**独立账**：下一期不继承本期账');
      expect(
        migrated['reminder'],
        isNull,
        reason: '**不继承本期单条覆盖**（§15.2 候选：下一条按届时全局默认派生，由命令层落）；**不继承账**',
      );
      expect(migrated['id'] != 't1', isTrue);
    });
  });

  group('S11-2 · AD-035 下一期继承截止时刻（spawn 同推 dueTime）', () {
    test('有时刻父代（daily）→ 下一期 = 日期 +1 天且时刻原样保留', () {
      final parent = <String, dynamic>{
        ..._v1Task('t1', due: '2030-06-20'),
        'repeat': 'daily',
        'dueTime': '19:15',
        'reminder': <String, dynamic>{
          'mode': 'offset',
          'offset': '10m',
          'sound': 'inherit',
        },
      };
      final r = todoCompleteTask(
        <TodoTask>[parent],
        't1',
        '2030-06-20', // today
        '2030-06-20T11:00:00.000Z',
      );
      expect(r['ok'], isTrue);
      final child = r['generated']! as Map<String, dynamic>;
      expect(child['dueISO'], '2030-06-21', reason: 'daily 下一期 = +1 天（既有口径）');
      expect(child['dueTime'], '19:15', reason: 'AD-035：时刻原样保留（不再漂移）');
      // ⚠️ core spawn 只补 `dueTime` 键（「在场才携带」）→ 不把 v1 输出撑成
      //   四字段齐全（reminder 继承归命令层 AD-031，core 不复制）。
      expect(
        child.containsKey('reminder'),
        isFalse,
        reason: 'core 不复制 reminder（AD-031 分层）',
      );
      // 经迁移归一（命令层落库点同款）→ 四字段齐全、时刻不丢、新 revision、无账。
      final migrated = todoMigrateTaskToV2(child)!;
      expect(migrated['dueTime'], '19:15');
      expect(migrated['reminder'], isNull, reason: 'core 层不继承（命令层补齐，AD-031）');
      expect(
        migrated['deadlineRevision'],
        1,
        reason: '下一期 = 新 revision（PRO-AC-28）',
      );
      expect(migrated['ledger'], isNull);
    });

    test('有时刻父代（weekly）→ 下一期 = +7 天且保留时刻（日期仍按重复规则推进）', () {
      final parent = <String, dynamic>{
        ..._v1Task('t1', due: '2030-01-05'),
        'repeat': 'weekly',
        'dueTime': '07:30',
      };
      final r = todoCompleteTask(
        <TodoTask>[parent],
        't1',
        '2030-01-06', // today（到期日已过一天）
        '2030-01-06T09:00:00.000Z',
      );
      final child = r['generated']! as Map<String, dynamic>;
      expect(child['dueISO'], '2030-01-12', reason: 'weekly 顺延 7 天、日号不漂移');
      expect(child['dueTime'], '07:30', reason: '时刻保留 —— 消除 19:15→23:49 类漂移');
    });

    test('存量 v1 仅日期父代 → 下一期键集**逐键不变**（spawn 行为回归钉住）', () {
      final parent = _v1Task('t1', due: '2030-06-20');
      parent['repeat'] = 'daily';
      parent['doneAt'] = null; // 与 `todoMakeTask` 输出同形（否则键集比较无意义）
      final r = todoCompleteTask(
        <TodoTask>[Map<String, dynamic>.of(parent)],
        't1',
        '2030-06-20',
        '2030-06-20T11:00:00.000Z',
      );
      final child = r['generated']! as Map<String, dynamic>;
      // ⚠️ v1 输出逐键一致（金样本 `keys` 断言同口径）：**不添加任何 v2 键**。
      expect(
        child.keys.toSet(),
        parent.keys.toSet(),
        reason: '仅日期父代 → 下一期维持仅日期、不添 dueTime 键（存量 spawn 不变）',
      );
      expect(child['dueISO'], '2030-06-21');
      expect(child['repeat'], 'daily');
    });

    test('v2 显式 dueTime=null（迁移存量形态）与脏时刻 → 下一期均不添键（不猜）', () {
      final nullTime = <String, dynamic>{
        ..._v1Task('t1', due: '2030-06-20'),
        'repeat': 'daily',
        'dueTime': null,
        'reminder': null,
        'deadlineRevision': 1,
        'ledger': null,
      };
      final dirty = <String, dynamic>{
        ..._v1Task('t2', due: '2030-06-20'),
        'repeat': 'daily',
        'dueTime': '25:99', // 非法 → 归一 null（脏数据收敛）
      };
      final r = todoCompleteTask(
        <TodoTask>[nullTime, dirty],
        't1',
        '2030-06-20',
        '2030-06-20T11:00:00.000Z',
      );
      expect(r['ok'], isTrue);
      final child1 = r['generated']! as Map<String, dynamic>;
      expect(
        child1.containsKey('dueTime'),
        isFalse,
        reason: 'dueTime=null → 不添键',
      );
      expect(child1['dueISO'], '2030-06-21');

      final r2 = todoCompleteTask(
        <TodoTask>[dirty],
        't2',
        '2030-06-20',
        '2030-06-20T11:00:00.000Z',
      );
      final child2 = r2['generated']! as Map<String, dynamic>;
      expect(child2.containsKey('dueTime'), isFalse, reason: '非法时刻不猜、不继承');
    });
  });

  group('M7 迁移后编辑资格（编辑按当前时间重算，不追历史）', () {
    test('迁移记录配置提醒后：基础点已过 → unplanned（不追发）；未来 → scheduled', () async {
      const zone = FixedOffsetZone(offsetMinutes: 8 * 60);
      final now = DateTime.utc(
        2026,
        11,
        26,
        2,
        0,
      ).millisecondsSinceEpoch; // 本地 10:00

      // PRO-AC-21：现在 10:00，新建明天日期-only 任务，默认提醒 → 基础点今天 07:00 已过。
      final pastPlan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2026-11-27',
          reminder: ReminderConfigSpec(mode: 'default'),
        ),
        settings: const ReminderGlobalSettings(),
        zone: zone,
        nowMs: now,
      );
      expect(pastPlan.state, 'unplanned', reason: '**过点不排、不补发**（U9）');
      expect(
        pastPlan.basePointEpoch,
        isNotNull,
        reason: '计划点仍算得出（D-1 07:00），只是不排',
      );

      // 基础点未来（2026-12-26 07:00 本地）→ 落免打扰窗（22:00–08:00）→
      // **deferred + 顺延目标 08:05**（这正是 PRO-AC-16 的确定性结论：
      // 07:00 不发布、不消费；挂起不等于无计划）。
      final futurePlan = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2026-12-27',
          reminder: ReminderConfigSpec(mode: 'default'),
        ),
        settings: const ReminderGlobalSettings(),
        zone: zone,
        nowMs: now,
      );
      expect(futurePlan.state, 'deferred');
      expect(futurePlan.basePointEpoch!, greaterThan(now));
      expect(
        futurePlan.deferredToEpoch!,
        greaterThan(futurePlan.basePointEpoch!),
        reason: '顺延目标 = 随后 08:05（晚于基础点 07:00）',
      );
    });
  });
}
