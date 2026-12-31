import 'dart:collection';

import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Counted<T> extends ListBase<T> {
  _Counted(this.data);
  final List<T> data;
  int reads = 0;
  @override
  int get length => data.length;
  @override
  T operator [](int index) {
    reads++;
    return data[index];
  }

  @override
  set length(int value) => throw UnsupportedError('read-only');
  @override
  void operator []=(int index, T value) => throw UnsupportedError('read-only');
}

void main() {
  testWidgets('CC-0007 长会话气泡首字和连续刷新耗时采样', (tester) async {
    for (final n in [100, 500, 2000]) {
      final list = ValueNotifier(
        List.generate(
          n,
          (i) => ChatEntry(
            id: '$i',
            role: ChatRole.agent,
            text: i == n - 1 ? '' : '历史 $i',
            status: i == n - 1 ? ChatStatus.streaming : ChatStatus.done,
            createdAt: DateTime(2026),
          ),
        ),
      );
      addTearDown(list.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<List<ChatEntry>>(
              valueListenable: list,
              builder: (context, entries, _) => ListView.builder(
                reverse: true,
                itemCount: entries.length,
                itemBuilder: (context, i) =>
                    MessageBubble(entry: entries[entries.length - 1 - i]),
              ),
            ),
          ),
        ),
      );
      var slow = 0;
      var first = 0;
      final watch = Stopwatch()..start();
      for (var i = 1; i <= 60; i++) {
        watch.reset();
        list.value = MessageUpdate.apply(
          list.value,
          '${n - 1}',
          (item) => item.copyWith(text: '字' * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
        final us = watch.elapsedMicroseconds;
        if (us > 16000) slow++;
        if (i == 1) {
          first = us;
          expect(find.text('字', findRichText: true), findsOneWidget);
        }
      }
      expect(find.text('字' * 60, findRichText: true), findsOneWidget);
      debugPrint('CC-0007 n=$n firstBubbleUs=$first pumpOver16ms=$slow/60');
    }
  });

  test('CC-0007 只在首次流式更新定位，交换目标后保留历史快照', () {
    for (final n in [100, 500, 2000]) {
      final history = _Counted(
        List.generate(
          n,
          (i) => ChatEntry(
            id: '$i',
            role: ChatRole.agent,
            text: '',
            status: ChatStatus.streaming,
            createdAt: DateTime(2026),
          ),
        ),
      );
      final target = '${n - 1}';
      final watch = Stopwatch()..start();
      final first = MessageUpdate.apply(
        history,
        target,
        (item) => item.copyWith(text: '1'),
      );
      final firstUs = watch.elapsedMicroseconds;
      final originalReads = history.reads;
      var state = first;
      var slow = 0;
      for (var i = 2; i <= 1000; i++) {
        watch.reset();
        state = MessageUpdate.apply(
          state,
          target,
          (item) => item.copyWith(text: '$i'),
        );
        if (watch.elapsedMicroseconds > 16000) slow++;
      }
      debugPrint('CC-0007 n=$n firstUs=$firstUs slow=$slow');
      expect(history.reads, originalReads);
      expect(first.last.text, '1');
      expect(state.last.text, '1000');
      final switched = MessageUpdate.apply(
        state,
        '0',
        (item) => item.copyWith(text: 'new'),
      );
      expect(switched.first.text, 'new');
      expect(switched.last.text, '1000');
      expect(state.first.text, '');
      expect(
        MessageUpdate.apply(switched, 'missing', (item) => item),
        same(switched),
      );
    }
  });

  test('CC-0316 40条授权记录只读取一轮，跳过撤权及修订后取三条即止', () {
    final items = _Counted(
      List.generate(
        40,
        (i) => PersonalMemory(
          id: '$i',
          title: '运动$i',
          content: '周末骑行 $i',
          enabled: i != 0,
          createdAt: 1,
          updatedAt: 1,
          revision: i == 1 ? 2 : 1,
        ),
      ),
    );
    final hits = _Counted<MemoryHit>(
      List.generate(
        40,
        (i) => (id: '$i', revision: 1, updated: 1, exact: true),
      ),
    );
    expect(resolveHits(hits, items, 3).map((e) => e.id), ['2', '3', '4']);
    expect(items.reads, 40);
    expect(hits.reads, 5);
  });

  test('CC-0313 仅按消息与工具复述结果，确认单别名不会重复记账', () {
    const result = ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '消费 1 元',
        statusLabel: '已记账',
      ),
    );
    final ledger = ExecutionLedger();
    final scope = ExecutionScope.message('current');
    final confirm = ExecutionScope.confirmation('c');
    void add(String id, {List<String> aliases = const []}) => ledger.record(
      scope: id,
      toolId: 'ledger.add',
      businessKey: 'key',
      result: result,
      args: const {},
      aliasScopes: aliases,
    );
    add(confirm, aliases: [scope, scope]);
    add(confirm, aliases: [scope]);
    var previous = 0;
    for (final n in [100, 10000, 100000]) {
      for (var i = previous; i < n; i++) {
        add(ExecutionScope.message('$i'));
      }
      previous = n;
      final watch = Stopwatch()..start();
      final cards = [
        for (var attempt = 0; attempt < 50; attempt++)
          replayCard(
            ledger.recordsOf(scope, 'ledger.add').single.result.card,
            disclosure: kReplayDisclosure,
          ),
      ];
      debugPrint('CC-0313 n=$n replay50Us=${watch.elapsedMicroseconds}');
      expect(
        cards.every(
          (c) =>
              c.summary == result.card.summary &&
              c.disclosures.single.text == kReplayDisclosure,
        ),
        isTrue,
      );
      expect(
        ledger.lookup(scope, 'ledger.add', 'key'),
        same(ledger.lookup(confirm, 'ledger.add', 'key')),
      );
      expect(ledger.recordsOf(scope, 'other'), isEmpty);
      expect(ledger.length, n + 2);
    }
    ledger.clear();
    expect(ledger.length, 0);
    expect(ledger.recordsOf(scope, 'ledger.add'), isEmpty);
  });
}
