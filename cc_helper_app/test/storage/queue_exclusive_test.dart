// ============================================================================
// test/storage/queue_exclusive_test.dart —— 写队列**串行化**回归（批 5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/2026-11-23-storage-reload-ruling.md §1.3
//       （并发纪律 ③「发起顺序 = 完成顺序」；§1.3 ①「复用既有 SerialWriteQueue」
//        —— 独立互斥锁感知不到队列里排着的 commit/save/mutate → 会撕裂）。
//
// 【D-B4-01 根因（批 5 修）】
//   `SerialWriteQueue.submit` 的「临界区内直接执行」逃生口原先用**队列级标志**
//   （`_inCriticalSection`）判定 → 等于把「**本任务**的嵌套 submit 直跑」
//   放宽成「**任何**并发 submit 插队直跑」→ 别的任务正在跑时，外部 `submit`
//   会**插队**（不排队）→ 换库 / 重读临界段可能与在途写**交错** → 撕裂。
//   修法：逃生口改成 **Zone 按调用任务判定**（`queue.dart`）。
//
// 【覆盖】
//   Q1 在途慢任务执行期间外部 submit → **排其身后**执行（**不插队**）；
//   Q2 任务体内嵌套 submit → **直接执行**（不死锁；保住 reloadFromDisk 的
//      deviceIdFresh 同任务落盘、commit 内的 save 等既有依赖）；
//   Q3 发起顺序 = 完成顺序（多个 submit 的完成顺序与发起顺序一致）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/storage/queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('写队列串行化（D-B4-01 根因修复）', () {
    test('另一队列的临界区不能绕过本队列正在进行的写入', () async {
      final first = SerialWriteQueue();
      final second = SerialWriteQueue();
      final entered = Completer<void>();
      final release = Completer<void>();
      final order = <String>[];
      final pending = second.submit(() async {
        entered.complete();
        await release.future;
        order.add('existing');
      });
      await entered.future;
      final nested = first.submit(
        () => second.submit(() async {
          order.add('nested');
        }),
      );
      await Future<void>.delayed(Duration.zero);
      final overtook = order.isNotEmpty;
      release.complete();
      await Future.wait([pending, nested]);
      expect(overtook, isFalse);
      expect(order, ['existing', 'nested']);
    });

    test('Q1 在途慢任务执行期间外部 submit → 排其身后执行（不插队）', () async {
      final queue = SerialWriteQueue();
      final log = <String>[];

      // 在途慢任务（**正在执行** → 旧实现的队列级标志会让外部 submit 插队）。
      final inflight = queue.submit<void>(() async {
        log.add('inflight-start');
        await Future<void>.delayed(const Duration(milliseconds: 60));
        log.add('inflight-end');
      });

      // ⚠️ **等慢任务真的开始跑**（旧实现在这一刻会让下面的 submit 插队直跑）。
      while (!log.contains('inflight-start')) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }

      final after = queue.submit<void>(() async {
        log.add('after-start');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('after-end');
      });

      await Future.wait<void>(<Future<void>>[inflight, after]);

      expect(
        log.indexOf('inflight-end'),
        lessThan(log.indexOf('after-start')),
        reason: '外部 submit 必须**排在在途任务之后**（发起顺序 = 完成顺序）',
      );
      expect(
        log.indexOf('after-end'),
        greaterThan(log.indexOf('inflight-end')),
      );
    });

    test('Q2 任务体内嵌套 submit → 直接执行（不死锁）', () async {
      final queue = SerialWriteQueue();
      final log = <String>[];

      final outer = queue.submit<String>(() async {
        log.add('outer-start');
        // ⚠️ **临界区内再 submit** → 必须**直接执行**（排队会死锁：
        //   任务等 save、save 等任务完成）。
        final inner = await queue.submit<String>(() async {
          log.add('inner');
          return 'inner-done';
        });
        log.add('outer-end');
        return 'outer($inner)';
      });

      final result = await outer.timeout(const Duration(seconds: 5));

      expect(result, 'outer(inner-done)');
      expect(log, <String>[
        'outer-start',
        'inner',
        'outer-end',
      ], reason: '嵌套 submit 在外层任务**结束前**就执行了（没有排队等待）');
    });

    test('Q3 发起顺序 = 完成顺序（多个 submit 依次完成）', () async {
      final queue = SerialWriteQueue();
      final log = <String>[];

      final futures = <Future<void>>[
        for (var i = 0; i < 5; i++)
          queue.submit<void>(() async {
            log.add('start-$i');
            await Future<void>.delayed(Duration(milliseconds: (5 - i) * 5));
            log.add('end-$i');
          }),
      ];
      await Future.wait<void>(futures);

      final starts = <int>[];
      final ends = <int>[];
      for (final entry in log) {
        final index = int.parse(entry.split('-')[1]);
        if (entry.startsWith('start')) {
          starts.add(index);
        } else {
          ends.add(index);
        }
      }
      expect(starts, <int>[0, 1, 2, 3, 4], reason: '发起顺序');
      expect(ends, <int>[0, 1, 2, 3, 4], reason: '完成顺序 = 发起顺序');
    });
  });
}
