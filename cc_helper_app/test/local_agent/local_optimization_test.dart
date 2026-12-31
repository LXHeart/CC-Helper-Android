import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

PersonalMemory _doc(int i, {int rev = 1, bool on = true, int? expires}) =>
    PersonalMemory(
      id: '$i',
      title: '运动$i',
      content: '周末骑行 $i',
      enabled: on,
      createdAt: 1,
      updatedAt: rev,
      revision: rev,
      expiresAt: expires,
    );
Float32List _unit() => Float32List(512)..[0] = 1;
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('CC-0137 只展示本次冷校验进度，旧请求迟到的消息无效', () async {
    const channel = MethodChannel('cc/local_models');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final started = Completer<int>();
    final finish = Completer<Map<String, bool>>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      started.complete((call.arguments as Map)['ticket'] as int);
      return finish.future;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final result = LocalRuntime().verify();
    final ticket = await started.future;
    Future<void> emit(int id, int percent) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall('phase', [id, 'digest', percent])),
        (_) {},
      );
    }

    await emit(ticket, 31);
    expect(LocalRuntime.verification.value, 31);
    await emit(ticket - 1, 57);
    expect(LocalRuntime.verification.value, 31);
    finish.complete({'vl': true});
    expect(await result, {'vl': true});
    await emit(ticket, 99);
    expect(LocalRuntime.verification.value, isNull);
  });
  test('50 条授权记录首次、复查和修改一次分别调用 51、1、2 次，撤权立即失效', () async {
    final cache = MemoryVectors();
    final docs = List.generate(50, _doc);
    var n = 0;
    Future<List<MemoryHit>> query(String term) => findMemories(
      term,
      docs,
      active: () => true,
      now: () => 5,
      cache: cache,
      embed: (s) async {
        n++;
        return _unit();
      },
    );
    expect(await query('远足'), hasLength(50));
    expect(n, 51);
    await query('散步');
    expect(n, 52);
    docs[0] = _doc(0, rev: 2);
    await query('慢跑');
    expect(n, 54);
    docs[1] = _doc(1, on: false);
    docs[2] = _doc(2, expires: 5);
    docs.removeAt(3);
    expect(await query('户外'), hasLength(47));
    expect(n, 55);
    docs[1] = _doc(1);
    await query('游泳');
    expect(n, 57);
    await query('骑行');
    expect(n, 57);
    cache.clear();
    await query('爬山');
    expect(n, 106);
  });
  test('取消或清空时，旧推理回调不能复活向量', () async {
    final cache = MemoryVectors();
    var count = 0;
    Future<List<MemoryHit>> query() => findMemories(
      '游泳',
      [_doc(0)],
      active: () => true,
      now: () => 1,
      cache: cache,
      embed: (s) async {
        if (++count == 2) cache.clear();
        return _unit();
      },
    );
    expect(await query(), isEmpty);
    expect(await query(), hasLength(1));
    expect(count, 4);
  });
  test('相似度相同时，骑行次数、年份、时刻和日期需要对应的依据', () async {
    final samples = {
      '次数': '沿湖骑行三次',
      '年份': '2026 年骑行',
      '时刻': '骑行时间 08:15',
      '日期': '周末骑行在 12 号',
      '距离': '骑行 12.5 公里',
      '时长': '骑行四十分钟',
      '金额': '骑行花了 20 元',
    };
    final docs = [
      for (final e in samples.entries)
        PersonalMemory(
          id: e.key,
          title: '骑行',
          content: e.value,
          enabled: true,
          createdAt: 1,
          updatedAt: 1,
        ),
    ];
    for (final e in {
      '骑行几趟': '次数',
      '骑行多少趟': '次数',
      '骑行几次': '次数',
      '骑行多少次': '次数',
      '骑行哪一年': '年份',
      '骑行几点': '时刻',
      '骑行几号': '日期',
      '骑行几公里': '距离',
      '骑行多少公里': '距离',
      '骑行几分钟': '时长',
      '骑行花了多少钱': '金额',
    }.entries) {
      final hits = await findMemories(
        e.key,
        docs,
        active: () => true,
        now: () => 5,
        embed: (_) async => _unit(),
      );
      expect(hits.map((hit) => hit.id), [e.value], reason: e.key);
    }
  });
  test('相同向量下区分次数和日常短语、年份和里程、时刻和用时', () async {
    for (final (query, content, expected) in [
      ('骑行几趟', '2026 年骑行', false),
      ('骑行几次', '2026年骑行，一回家就洗澡', false),
      ('骑行几次', '2026年骑行，下一次想去海边', false),
      ('骑行哪年', '骑行 2026 公里', false),
      ('骑行几点', '骑行耗时2时30分', false),
      ('骑行几点', '骑行用时 2时30分，08:15 到家', true),
      ('骑行几点', '骑行从2时30分开始', true),
      ('骑行多少趟', '沿湖骑行一趟', true),
      ('骑行几次', '沿湖骑行 1 回', true),
    ]) {
      final hits = await findMemories(
        query,
        [
          PersonalMemory(
            id: 'x',
            title: '骑行',
            content: content,
            enabled: true,
            createdAt: 1,
            updatedAt: 1,
          ),
        ],
        active: () => true,
        now: () => 5,
        embed: (_) async => _unit(),
      );
      expect(hits.isNotEmpty, expected, reason: '$query / $content');
    }
  });

  test('询问年份或次数时，只有相似描述的记录不能作答', () async {
    for (final q in ['骑行几次', '骑行具体是哪年']) {
      final list = await findMemories(
        q,
        [
          const PersonalMemory(
            id: 'a',
            title: '骑行',
            content: '沿湖骑行',
            enabled: true,
            createdAt: 1,
            updatedAt: 1,
          ),
        ],
        active: () => true,
        now: () => 5,
        embed: (_) async => _unit(),
      );
      expect(list, isEmpty);
    }
  });
  test('分词器加载失败后可重试，取消复用，释放和删除后重新加载', () async {
    const channel = MethodChannel('cc/local_models');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var count = 0;
    messenger.setMockMethodCallHandler(channel, (c) async {
      if (c.method == 'vocab') {
        if (++count == 1) throw PlatformException(code: 'runtime');
        return List<String>.filled(21128, '我');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final r = LocalRuntime();
    await expectLater(r.encoder(), throwsA(isA<PlatformException>()));
    await Future.wait([r.encoder(), r.encoder()]);
    await r.cancel();
    await r.encoder();
    expect(count, 2);
    await r.release();
    await r.encoder();
    expect(count, 3);
    await r.delete('bge');
    await r.encoder();
    expect(count, 4);
  });
  test('追问不调用模型、不可见操作不会成为选项、范围冲突不任选其一', () async {
    final p = LocalPlanner((_, _) async => fail('不应推理'));
    final a = await p.advise('帮我记一下', [LocalAction.note, LocalAction.todo]);
    expect(a.code, 'clarify');
    expect(a.choices, unorderedEquals([LocalAction.note, LocalAction.todo]));
    expect(
      (await p.advise('查询上月和本月的支出', LocalAction.values)).choices,
      unorderedEquals([LocalAction.current, LocalAction.last]),
    );
    expect(await p.action('照旧', LocalAction.values), 'clarify');
    expect(await p.action('查待办和笔记', LocalAction.values), 'clarify');
  });
  test('提醒和口述添加代办不会误查，正常查询仍可用', () async {
    for (final text in ['提醒我稍后取快递', '帮我添加一个代办取快递']) {
      final planner = LocalPlanner((_, grammar) async {
        expect(grammar, contains('todo.add'));
        expect(grammar, isNot(contains('todo.today')));
        expect(grammar, isNot(contains('todo.open')));
        return 'todo.today';
      });
      expect(await planner.action(text, LocalAction.values), 'none');
    }
    final read = LocalPlanner((_, _) async => 'todo.today');
    expect(await read.action('查询今天的待办', LocalAction.values), 'todo.today');
  });
  test('缩小候选以后仍对模型输出重新检查', () async {
    final p = LocalPlanner((_, grammar) async {
      expect(grammar, contains('schedule.add'));
      expect(grammar, isNot(contains('schedule.today')));
      expect(grammar, isNot(contains('todo.add')));
      return 'todo.add';
    });
    expect(await p.action('新建周五的日程', LocalAction.values), 'none');
  });
}
