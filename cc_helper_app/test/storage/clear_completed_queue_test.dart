// ============================================================================
// test/storage/clear_completed_queue_test.dart —— 批 10 S10-3 · C06-1
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C06-1（TodoStore.mutate 调用方整包写回队列外
//         旧读数，可覆盖在途写丢更新）。
//
// 【钉住的行为】
//   Q1 基础语义不回归：已完成照清、未完成与并发新增**全保留**、reportCount
//      从**队列内权威读数**统计；
//   Q2 无已完成 → ok + reportCount 0（合法空态，不是失败）；
//   Q3 待办键读不出来 → failed/readFailed，**不写盘**；
//   Q4 **并发交错不变量**（丢更新回归）：清空与另一条待办写（新增）以两种
//      提交顺序交错 → 两条顺序下新增待办都不丢（覆盖旧「队列外读 → 整包
//      写回」的丢更新形态）；
//   Q5 **队列纪律探针**：清空的权威读必须发生在**写队列任务内**（出队时
//      读盘，queue.dart 纪律②）——旧口径的队列外 loadState 在此探针下现形。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _todoKey = 'shelf-life-manager-v1_todo';

/// 一条待办（字段形状照搬 test/storage/data_clear_module_test.dart）。
Map<String, dynamic> _task(String id, String title, {bool done = false}) {
  return <String, dynamic>{
    'id': id,
    'title': title,
    'dueISO': done ? '2026-11-25' : '',
    'repeat': '',
    'note': '',
    'source': 'manual',
    'done': done,
    'doneAt': done ? 1700000000000 : null,
    'createdAt': '2026-11-22T00:00:00.000Z',
  };
}

/// 待办信封（一条已完成 + 一条未完成）。
String _todoEnvelope() {
  return jsonEncode(<String, dynamic>{
    'version': 2,
    'updatedAt': 1700000000000,
    'tasks': <dynamic>[_task('t1', '交周报', done: true), _task('t2', '买米')],
  });
}

/// 纪律探针 store：记录**第一个**待办键读发生时写队列是否在跑（Q5）。
class _QueueProbeStore extends FakeRawStore {
  /// 构造探针（需要队列引用以观测 `hasPendingWrites`）。
  _QueueProbeStore(this.queue);

  /// 与 TodoStore/StorageService 共用的同一条写队列。
  final WriteQueue queue;

  /// 第一个待办键读发生时队列是否有未完成任务。
  bool? firstTodoReadInsideQueue;

  @override
  Future<RawRead> read(String key) async {
    if (key == _todoKey && firstTodoReadInsideQueue == null) {
      firstTodoReadInsideQueue = queue.hasPendingWrites;
    }
    return super.read(key);
  }
}

/// 构造共享同一条队列的服务（清空与并发写同队串行 = 真实拓扑）。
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

/// 读盘上现存待办 id 列表。
Future<List<String>> _diskIds(FakeRawStore store) async {
  final raw = store.disk[_todoKey];
  if (raw == null) return <String>[];
  final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
  return (decoded['tasks']! as List<dynamic>)
      .map((t) => (t as Map<String, dynamic>)['id']!.toString())
      .toList();
}

void main() {
  group('C06-1 · clearCompletedTodos 写回进队列', () {
    test('Q1 已完成照清、未完成保留、reportCount = 1（队列内权威读数）', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, _todoEnvelope());
      final (service, _, _) = _newService(store);

      final result = await service.clearCompletedTodos();

      expect(result.ok, isTrue);
      expect(result.status, 'cleared');
      expect(result.reportCount, 1, reason: '**只清掉 1 条**（t1 已完成）');
      expect(await _diskIds(store), <String>[
        't2',
      ], reason: '已完成 t1 照清；未完成 t2 保留');
    });

    test('Q2 没有已完成待办 → ok + reportCount 0（合法空态）', () async {
      final store = FakeRawStore();
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'updatedAt': 1700000000000,
          'tasks': <dynamic>[_task('t2', '买米')],
        }),
      );
      final (service, _, _) = _newService(store);

      final result = await service.clearCompletedTodos();

      expect(result.ok, isTrue, reason: '没有可清 = 合法空态，不是失败');
      expect(result.reportCount, 0);
      expect(await _diskIds(store), <String>['t2'], reason: '数据原样');
    });

    test('Q3 待办键读不出来 → failed/readFailed 且不写盘（不拿空数组冒充清空）', () async {
      final store = FakeRawStore();
      store.seed(_todoKey, _todoEnvelope());
      store.failReadKeys.add(_todoKey);
      final (service, _, _) = _newService(store);

      final result = await service.clearCompletedTodos();

      expect(result.ok, isFalse);
      expect(result.status, 'failed');
      expect(result.reason, 'readFailed');
      expect(
        store.writeLog,
        isNot(contains(_todoKey)),
        reason: '**读不出来不写**（队列内 mutate 已保证）',
      );
      expect(store.has(_todoKey), isTrue, reason: '数据原样保留');
    });

    test('Q4 并发交错不变量：清空 × 新增待办两种提交顺序 → 新增都不丢', () async {
      // 顺序 A：新增先入队并完成 → 清空后入队。
      //   旧口径即在此形态丢数据：清空的队列外读发生在新增写**之前**时，
      //   `mutate((_) => next)` 会把「没有 t3」的旧盘面整包写回。
      {
        final store = FakeRawStore();
        store.seed(_todoKey, _todoEnvelope());
        final (service, todoStore, _) = _newService(store);

        final add = todoStore.mutate(
          (tasks) => <Map<String, dynamic>>[...tasks, _task('t3', '取快递')],
        );
        await add;
        final cleared = await service.clearCompletedTodos();

        expect(cleared.ok, isTrue);
        expect(cleared.reportCount, 1);
        final ids = await _diskIds(store);
        expect(
          ids,
          containsAll(<String>['t2', 't3']),
          reason: '**新增的 t3 不被清空写回覆盖**（丢更新回归）',
        );
        expect(ids, isNot(contains('t1')), reason: '已完成照清');
      }

      // 顺序 B：清空先入队 → 新增排队在其后（发起顺序 = 完成顺序）。
      {
        final store = FakeRawStore();
        store.seed(_todoKey, _todoEnvelope());
        final (service, todoStore, _) = _newService(store);

        final clearFuture = service.clearCompletedTodos();
        final add = todoStore.mutate(
          (tasks) => <Map<String, dynamic>>[...tasks, _task('t3', '取快递')],
        );
        final cleared = await clearFuture;
        await add;

        expect(cleared.ok, isTrue);
        final ids = await _diskIds(store);
        expect(
          ids,
          containsAll(<String>['t2', 't3']),
          reason: '清空先落盘、新增后补写 → t3 照样在（串行队列不变量）',
        );
        expect(ids, isNot(contains('t1')));
      }
    });

    test('Q5 队列纪律探针：清空的权威读发生在写队列任务内（出队时读盘）', () async {
      final queue = SerialWriteQueue();
      final store = _QueueProbeStore(queue);
      final todoStore = TodoStore(rawStore: store, queue: queue);
      final service = StorageService(
        rawStore: store,
        todoStore: todoStore,
        queue: queue,
      );
      store.seed(_todoKey, _todoEnvelope());

      final result = await service.clearCompletedTodos();

      expect(result.ok, isTrue);
      expect(
        store.firstTodoReadInsideQueue,
        isTrue,
        reason:
            '**权威读必须发生在队列内**（queue.dart 纪律②「任务出队时'
            '才基于当时状态计算」）——旧口径的队列外 loadState 在本探针下'
            '读到 hasPendingWrites=false，直接现形',
      );
    });
  });
}
