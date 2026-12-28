import 'dart:typed_data';

import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('20 条记录各检查十种记忆授权和失效状态', () async {
    for (var i = 0; i < 20; i++) {
      PersonalMemory doc({
        bool enabled = true,
        MemoryPrivacy privacy = MemoryPrivacy.ordinary,
        int? expires,
        int revision = 1,
      }) => PersonalMemory(
        id: '$i',
        title: '乐器练习$i',
        content: '每周练习曲目$i',
        createdAt: 1,
        updatedAt: 1,
        revision: revision,
        enabled: enabled,
        privacy: privacy,
        expiresAt: expires,
        allowedUses: const [MemoryUse.backgroundReview],
      );
      final cache = MemoryVectors();
      var calls = 0;
      Future<List<MemoryHit>> lookup(List<PersonalMemory> items) =>
          findMemories(
            '音乐$i',
            items,
            cache: cache,
            active: () => true,
            now: () => 5,
            embed: (_) async {
              calls++;
              return Float32List(512)..[0] = 1;
            },
          );
      final original = await lookup([doc()]);
      expect(original.single.id, '$i');
      for (final items in [
        [doc(enabled: false)],
        [doc(privacy: MemoryPrivacy.private)],
        [doc(privacy: MemoryPrivacy.highlyConfidential)],
        [doc(expires: 5)],
        [doc(expires: 4)],
        <PersonalMemory>[],
      ]) {
        expect(resolveHits(original, items, 5), isEmpty);
        expect(await lookup(items), isEmpty);
      }
      expect(calls, 2);
      expect(await lookup([doc()]), hasLength(1));
      expect(calls, 4);
      expect(resolveHits(original, [doc(revision: 2)], 5), isEmpty);
      expect(await lookup([doc(expires: 6)]), hasLength(1));
      expect(calls, 6);
    }
  });

  test('20 个输入各注入五种异常，越界输出、截断和迟到结果不可用', () async {
    for (var i = 0; i < 20; i++) {
      for (final bad in ['ledger.out', 'todo.tod', 'todo.today {"n":$i}']) {
        final planner = LocalPlanner((_, _) async => bad);
        expect(await planner.action('看看今天第$i项待办', LocalAction.values), 'none');
      }
      final cache = MemoryVectors();
      for (final clear in [false, true]) {
        final hits = await findMemories(
          '公园$i',
          [
            PersonalMemory(
              id: '$i',
              title: '运动',
              content: '慢走',
              enabled: true,
              createdAt: 1,
              updatedAt: 1,
            ),
          ],
          active: () => true,
          now: () => 5,
          cache: cache,
          embed: (s) async {
            if (s.contains('慢走')) {
              if (clear) {
                cache.retain([], 5);
              } else {
                cache.clear();
              }
            }
            return Float32List(512)..[0] = 1;
          },
        );
        expect(hits, isEmpty);
      }
    }
  });

  test('收支方向不混用，签到情况只读，否定不推理', () async {
    final p = LocalPlanner((_, grammar) async {
      expect(grammar, isNot(contains('habit.check')));
      if (grammar.contains('ledger.out')) {
        expect(grammar, isNot(contains('ledger.income')));
        return 'ledger.income';
      }
      return 'habit.list';
    });
    expect(await p.action('记一笔买文具费用30元', LocalAction.values), 'none');
    expect(await p.action('看看跳绳签到情况', LocalAction.values), 'habit.list');
    expect(await p.action('我没让你查习惯', LocalAction.values), 'none');
    expect(await p.action('记一笔收入和支出', LocalAction.values), 'none');
    expect(await p.action('记一笔进账和支出', LocalAction.values), 'clarify');
  });
}
