// ============================================================================
// test/storage/habits_store_cross_engine_test.dart —— 方向 C 复审修复回归
// ----------------------------------------------------------------------------
// 【钉住的行为】HabitsStore.mutate 的**跨引擎互斥**：整段读改写包在
//   `rawStore.transaction` 内（与 TodoStore.mutate 同款，2026-12-06）。
//
// 【场景】小组件可操作版（proposal-c §5.2）：WidgetProjectionNative
//   startHeadless 每次广播起一个**新引擎**；前台引擎 + headless 引擎各自
//   读旧盘面再整包写回 → 无 transaction 时后写覆盖先写，先落库的打卡
//   被静默丢掉（复审阻塞项：用户可见数据丢失）。
//
// 【手法】同一目录两个 FileRawStore 实例 + 两个 HabitsStore（各自独立
//   SerialWriteQueue）= 两个引擎的最小对照；并发打卡不同习惯，双方都必须
//   落盘。真实文件 IO（手法同 file_raw_store_tmp_test.dart）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('两个引擎（两个 HabitsStore 实例）并发打卡 → 双方写入都落盘（不互相覆盖）',
      () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_habit_xengine');
    try {
      // 两个引擎各自完整一套（独立 FileRawStore 实例 + 独立写队列）。
      final foreground = HabitsStore(rawStore: FileRawStore(dir));
      final headless = HabitsStore(rawStore: FileRawStore(dir));

      // 种子：前台引擎建两个习惯（mutate 唯一写入口）。
      final seeded = await foreground.mutate((habits, checkins) {
        return (
          habits: <Habit>[
            ...habits,
            const Habit(id: 'h1', name: '跑步', createdAtLocalDay: '2026-12-01'),
            const Habit(id: 'h2', name: '读书', createdAtLocalDay: '2026-12-01'),
          ],
          checkins: checkins,
        );
      });
      expect(seeded['ok'], isTrue, reason: '前置：种子写入成功');

      // 5 轮并发：两引擎同时给**不同习惯**打卡（各自读到旧盘面再整包写回）。
      // 无跨引擎锁时后写覆盖先写 → 一方打卡静默丢失。
      final checkins = <CheckIn>[];
      for (var round = 1; round <= 5; round++) {
        final dateKey = '2026-12-0$round';
        final results = await Future.wait(<Future<Map<String, dynamic>>>[
          foreground.mutate((habits, checkins) {
            if (!habits.any((Habit h) => h.id == 'h1')) return null;
            if (checkins.any(
              (CheckIn c) => c.habitId == 'h1' && c.dateKey == dateKey,
            )) {
              return (habits: habits, checkins: checkins);
            }
            return (
              habits: habits,
              checkins: <CheckIn>[
                ...checkins,
                CheckIn(habitId: 'h1', dateKey: dateKey, updatedAt: round),
              ],
            );
          }),
          headless.mutate((habits, checkins) {
            if (!habits.any((Habit h) => h.id == 'h2')) return null;
            if (checkins.any(
              (CheckIn c) => c.habitId == 'h2' && c.dateKey == dateKey,
            )) {
              return (habits: habits, checkins: checkins);
            }
            return (
              habits: habits,
              checkins: <CheckIn>[
                ...checkins,
                CheckIn(habitId: 'h2', dateKey: dateKey, updatedAt: round),
              ],
            );
          }),
        ]);
        for (final r in results) {
          expect(r['ok'], isTrue, reason: 'round $round 两侧 mutate 都应成功');
          checkins.addAll(r['checkins']! as List<CheckIn>);
        }
      }

      // 终态（从盘面重读）：10 条打卡一条不少（5 轮 × 2 习惯）。
      final finalState = await foreground.loadState();
      expect(finalState.state, 'ok');
      final pairs = finalState.checkins
          .map((CheckIn c) => '${c.habitId}|${c.dateKey}')
          .toSet();
      for (var round = 1; round <= 5; round++) {
        expect(pairs, contains('h1|2026-12-0$round'),
            reason: '前台引擎 h1 第 $round 轮打卡不得被 headless 覆盖丢失');
        expect(pairs, contains('h2|2026-12-0$round'),
            reason: 'headless 引擎 h2 第 $round 轮打卡不得被前台覆盖丢失');
      }
      expect(finalState.checkins, hasLength(10));
      // 中途读数只作证据，不参与判定（收集自各轮 mutate 返回值）。
      expect(checkins, isNotEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
