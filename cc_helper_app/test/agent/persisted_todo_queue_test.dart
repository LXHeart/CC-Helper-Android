// ============================================================================
// test/agent/persisted_todo_queue_test.dart —— 批 10 收尾 · 队列纪律（发现自 S10-3）
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C06-1（同一形态：调用方**队列外**读旧读数 →
//         `mutate((_) => next)` 整包写回，可覆盖在途写 = 丢更新）
//       + storage/queue.dart 纪律②「任务**出队时**才基于当时状态计算下一状态」
//
// 【钉住的行为】
//   P1 **权威读在队列内**（探针）：complete / undo / clearCompleted 的读盘
//      必须发生在写队列任务内 —— 旧写法在队列外 `loadState()`，本探针读到
//      `hasPendingWrites=false` 直接现形；
//   P2 **并发交错不变量**（丢更新回归，确定性编排）：用闸门占住队列 + 让
//      另一笔写在**本位任务出队之前**落盘 → 本位任务必须看见它并保留；
//   P3 基础语义不回归：完成生成下一期、撤销只回退本条、清空只清已完成；
//   P4 读不出来 → 如实抛 ToolReadException（不伪装成「不在了 / 已清空」）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 待办独立键（与 `StorageKeys.todo` 同值）。
const String kTodoKey = 'shelf-life-manager-v1_todo';

/// 一条 v2 待办（字段形状照搬 `todoMigrateTaskToV2` 的输出）。
Map<String, dynamic> _task(
  String id,
  String title, {
  String dueISO = '',
  String repeat = 'none',
  bool done = false,
}) {
  return <String, dynamic>{
    'id': id,
    'title': title,
    'dueISO': dueISO,
    'repeat': repeat,
    'note': '',
    'source': 'manual',
    'done': done,
    'doneAt': done ? '2026-11-20T09:00:00.000Z' : null,
    'createdAt': '2026-11-01T00:00:00.000Z',
    'dueTime': null,
    'reminder': null,
    'deadlineRevision': 1,
    'ledger': null,
  };
}

/// 待办信封（version 2）。
String _envelope(List<Map<String, dynamic>> tasks) {
  return jsonEncode(<String, dynamic>{
    'version': 2,
    'updatedAt': 1700000000000,
    'tasks': tasks,
  });
}

/// 读盘上的待办（id → done）。
Map<String, bool> _diskTasks(FakeRawStore store) {
  final raw = store.disk[kTodoKey];
  if (raw == null) return <String, bool>{};
  final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
  final out = <String, bool>{};
  for (final item in decoded['tasks']! as List<dynamic>) {
    final task = item as Map<String, dynamic>;
    out[task['id']!.toString()] = task['done'] == true;
  }
  return out;
}

/// 纪律探针 store：记录**第一个**待办键读发生时写队列是否在跑（P1）。
class _QueueProbeStore extends FakeRawStore {
  /// 构造探针（需队列引用以观测 `hasPendingWrites`）。
  _QueueProbeStore(this.queue);

  /// 与 TodoStore / StorageService 共用的同一条写队列。
  final WriteQueue queue;

  /// 第一个待办键读发生时队列是否有未完成任务。
  bool? firstTodoReadInsideQueue;

  @override
  Future<RawRead> read(String key) async {
    if (key == kTodoKey && firstTodoReadInsideQueue == null) {
      firstTodoReadInsideQueue = queue.hasPendingWrites;
    }
    return super.read(key);
  }
}

/// 构造共享同一条队列的服务（与生产拓扑同形：所有写走一条链）。
(StorageService, TodoStore, SerialWriteQueue) _newService(FakeRawStore store) {
  final queue = SerialWriteQueue();
  final todoStore = TodoStore(rawStore: store, queue: queue);
  final service = StorageService(
    rawStore: store,
    todoStore: todoStore,
    queue: queue,
  );
  return (service, todoStore, queue);
}

/// 在共享队列上提交一笔「新增 t9」的写。
Future<Map<String, dynamic>> _addT9(TodoStore todoStore) {
  return todoStore.mutate(
    (List<Map<String, dynamic>> tasks) => <Map<String, dynamic>>[
      ...tasks,
      _task('t9', '并发新增'),
    ],
  );
}

void main() {
  late FakeRawStore store;
  late TodoStore todoStore;
  late SerialWriteQueue queue;
  late StorageSession session;
  late ToolServices services;

  /// 以指定的磁盘种子重建一整套（`clock` 决定「今天」）。
  Future<void> rebuild(List<Map<String, dynamic>> tasks) async {
    setDB(null);
    store = FakeRawStore();
    store.seed(kTodoKey, _envelope(tasks));
    final built = _newService(store);
    todoStore = built.$2;
    queue = built.$3;
    session = StorageSession(built.$1);
    await session.load();
    services = buildPersistedToolServices(session: session);
  }

  setUp(() async {
    // ⚠️ `core.getDB()` 是模块级状态 → 每例重置；时钟冻结保证到期日可断言。
    coreNow = () => DateTime(2026, 11, 26, 9);
    await rebuild(<Map<String, dynamic>>[
      _task('t1', '交周报', dueISO: '2026-11-25', repeat: 'daily'),
    ]);
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  group('P1 权威读在写队列任务内（complete / undo / clearCompleted）', () {
    /// 用探针 store 组一套（探针与 TodoStore 共用同一队列）。
    Future<(ToolServices, _QueueProbeStore)> probeServices(
      List<Map<String, dynamic>> tasks,
    ) async {
      final probeQueue = SerialWriteQueue();
      final probe = _QueueProbeStore(probeQueue);
      probe.seed(kTodoKey, _envelope(tasks));
      final tasksStore = TodoStore(rawStore: probe, queue: probeQueue);
      final service = StorageService(
        rawStore: probe,
        todoStore: tasksStore,
        queue: probeQueue,
      );
      final probeSession = StorageSession(service);
      await probeSession.load();
      return (buildPersistedToolServices(session: probeSession), probe);
    }

    test('complete 的第一个待办读发生在队列内', () async {
      final (svc, probe) = await probeServices(<Map<String, dynamic>>[
        _task('t1', '交周报', dueISO: '2026-11-25', repeat: 'daily'),
      ]);

      await svc.todo.complete('t1');

      expect(
        probe.firstTodoReadInsideQueue,
        isTrue,
        reason:
            '**权威读必须在队列内**（queue.dart 纪律②）——'
            '旧写法在队列外 loadState，本探针读到 hasPendingWrites=false',
      );
    });

    test('undo 的第一个待办读发生在队列内', () async {
      final (svc, probe) = await probeServices(<Map<String, dynamic>>[
        _task('t1', '交周报', dueISO: '2026-11-25', done: true),
      ]);

      expect(await svc.todo.undo('t1'), isTrue);

      expect(probe.firstTodoReadInsideQueue, isTrue);
    });

    test('clearCompleted 的第一个待办读发生在队列内', () async {
      final (svc, probe) = await probeServices(<Map<String, dynamic>>[
        _task('t1', '交周报', done: true),
        _task('t2', '买米'),
      ]);

      expect(await svc.todo.clearCompleted(), 1);

      expect(probe.firstTodoReadInsideQueue, isTrue);
    });
  });

  group('P2 并发交错：另一笔写先落盘 → 本位任务不得覆盖它', () {
    /// 让已排队的异步工作落定（定时器轮次 → 覆盖 `await` 链）。
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    /// 闸门占住队列 → 另一笔写排在闸门后、本位任务之前 → 放闸。
    ///
    /// ⚠️ **确定性编排**：`blocker` 先占住队列；`other` 入队（第 2 位）；
    ///   本位任务在 `ensureReady()` 之后入队（第 3 位）→ 出队顺序固定
    ///   `blocker → other → 本位`。**放闸前先 `settle()`**：旧写法的
    ///   「队列外读盘」此刻已读完（看不到 other 的写）→ 放闸后整包写回
    ///   会把 other 的写覆盖掉（本组断言即失败）；新写法在队列内出队时
    ///   才读 → 看得见 other。
    Future<void> runAfterConcurrentWrite(Future<void> Function() action) async {
      final gate = Completer<void>();
      final blocker = queue.submit<void>(() => gate.future);
      final other = _addT9(todoStore);
      final running = action();
      await settle();
      gate.complete();
      await blocker;
      await other;
      await running;
    }

    test('complete：并发新增 t9 与下一期同时存在', () async {
      // ⚠️ `complete` 的结果要跨闭包带出 → 用单元素盒（记录类不可变，
      //   这里只需要把返回值交给断言）。
      final box = <TodoRecord>[];
      await runAfterConcurrentWrite(() async {
        final next = await services.todo.complete('t1');
        if (next != null) box.add(next);
      });

      expect(box, hasLength(1), reason: '重复任务完成生成下一期');
      final next = box.first;
      final disk = _diskTasks(store);
      expect(
        disk.containsKey('t9'),
        isTrue,
        reason: '**并发新增不被 complete 的整包写回覆盖**（丢更新回归）',
      );
      expect(disk['t1'], isTrue, reason: '本条已完成');
      expect(disk[next.id], isFalse, reason: '下一期未完成');
    });

    test('undo：并发新增 t9 保留，本条回到未完成', () async {
      await rebuild(<Map<String, dynamic>>[
        _task('t1', '交周报', dueISO: '2026-11-25', done: true),
      ]);

      await runAfterConcurrentWrite(() async {
        expect(await services.todo.undo('t1'), isTrue);
      });

      final disk = _diskTasks(store);
      expect(disk.containsKey('t9'), isTrue, reason: '**并发新增不被 undo 的整包写回覆盖**');
      expect(disk['t1'], isFalse, reason: '本条回到未完成');
    });

    test('clearCompleted：并发新增 t9 保留，已完成照清、计数取自队列内', () async {
      await rebuild(<Map<String, dynamic>>[
        _task('t1', '交周报', done: true),
        _task('t2', '买米'),
      ]);

      var removed = -1;
      await runAfterConcurrentWrite(() async {
        removed = await services.todo.clearCompleted();
      });

      expect(removed, 1, reason: '只清完成 1 条（t9 未完成不计数）');
      final disk = _diskTasks(store);
      expect(
        disk.containsKey('t9'),
        isTrue,
        reason: '**并发新增不被 clearCompleted 的整包写回覆盖**',
      );
      expect(disk.containsKey('t1'), isFalse, reason: '已完成照清');
      expect(disk.containsKey('t2'), isTrue, reason: '未完成保留');
    });
  });

  group('P3 基础语义不回归', () {
    test('complete：重复任务生成下一期（到期日顺推）', () async {
      final next = await services.todo.complete('t1');

      expect(next, isNotNull);
      final created = next!;
      expect(created.dueDate, '2026-11-26');
      expect(created.title, '交周报');
      final disk = _diskTasks(store);
      expect(disk['t1'], isTrue);
      expect(disk[created.id], isFalse);
    });

    test('complete：单条（不重复）完成 → 返回 null，不生成多余条目', () async {
      await rebuild(<Map<String, dynamic>>[_task('t2', '倒垃圾')]);

      expect(await services.todo.complete('t2'), isNull);
      final disk = _diskTasks(store);
      expect(disk.keys, <String>['t2']);
      expect(disk['t2'], isTrue);
    });

    test('complete：已完成 → 幂等返回 null（不重写、不再生）', () async {
      await rebuild(<Map<String, dynamic>>[
        _task('t1', '交周报', dueISO: '2026-11-25', repeat: 'daily', done: true),
      ]);

      expect(await services.todo.complete('t1'), isNull);
      expect(_diskTasks(store).keys, <String>['t1'], reason: '不再生下一期');
    });

    test('complete：不存在 → 抛 ToolWriteException', () async {
      var failed = false;
      try {
        await services.todo.complete('nope');
      } on ToolWriteException {
        failed = true;
      }
      expect(failed, isTrue);
    });

    test('undo：未完成 / 不存在 → false 且不写盘', () async {
      final writesBefore = store.writeLog.length;
      expect(await services.todo.undo('t1'), isFalse, reason: 't1 未完成');
      expect(await services.todo.undo('nope'), isFalse);
      expect(store.writeLog.length, writesBefore, reason: '被拒的撤销不写盘');
      expect(_diskTasks(store)['t1'], isFalse, reason: '数据原样');
    });

    test('undo：完成 → 撤销只回退本条（命令层 AD-032 语义）', () async {
      await rebuild(<Map<String, dynamic>>[
        _task('t1', '交周报', dueISO: '2026-11-25', done: true),
      ]);

      expect(await services.todo.undo('t1'), isTrue);
      expect(_diskTasks(store)['t1'], isFalse);
    });

    test('clearCompleted：没有已完成 → 0 且不写盘（合法空态）', () async {
      final writesBefore = store.writeLog.length;
      expect(await services.todo.clearCompleted(), 0);
      expect(store.writeLog.length, writesBefore, reason: '空态不写盘');
      expect(_diskTasks(store).keys, <String>['t1']);
    });
  });

  group('P4 读不出来 → 如实抛（不伪装成「不在了 / 已清空」）', () {
    test('complete / undo / clearCompleted 一律抛 ToolReadException', () async {
      store.failReadKeys.add(kTodoKey);

      for (final action in <Future<Object?> Function()>[
        () => services.todo.complete('t1'),
        () => services.todo.undo('t1'),
        () => services.todo.clearCompleted(),
      ]) {
        var readFailed = false;
        try {
          await action();
        } on ToolReadException {
          readFailed = true;
        }
        expect(readFailed, isTrue);
      }
    });

    test('读不出来时**不写盘**（不拿空数组冒充已清空）', () async {
      store.failReadKeys.add(kTodoKey);
      final writesBefore = store.writeLog.length;

      try {
        await services.todo.clearCompleted();
      } on ToolReadException {
        // 预期
      }

      expect(store.writeLog.length, writesBefore, reason: '读不出来不写盘');
      expect(store.has(kTodoKey), isTrue, reason: '盘上数据原样保留');
    });
  });
}
