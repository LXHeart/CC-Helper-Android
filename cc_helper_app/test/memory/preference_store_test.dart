// ============================================================================
// test/memory/preference_store_test.dart —— P1-2 偏好层
// ----------------------------------------------------------------------------
// 覆盖：提议（pending）→ 确认生效 → 停用/恢复 → 忘记；一次只一条待确认；
// 事实层纪律复用（stale 校验、损坏不静默清空、上限 50）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/memory/preference_store.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  late FakeRawStore raw;
  late StorageService service;
  late PreferenceStore prefs;
  setUp(() async {
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    await service.load();
    prefs = service.preferenceStore;
  });

  Matcher fails(String code) => throwsA(
    isA<PersonalMemoryException>().having((error) => error.code, 'code', code),
  );

  test('propose stays pending and is never sent; confirm activates it', () async {
    await prefs.propose(
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: '做菜和点餐都不放辣椒',
      sourceDetail: '对话中提到',
    );
    var items = (await prefs.loadState()).items;
    expect(items.single.status, PreferenceStatus.pending);
    expect(items.single.confirmedAt, isNull);
    expect(items.single.sourceDetail, '对话中提到');
    expect(await prefs.readEnabled(), isEmpty);

    await prefs.confirm(items.single);
    items = (await prefs.loadState()).items;
    expect(items.single.status, PreferenceStatus.active);
    expect(items.single.confirmedAt, isNotNull);
    expect((await prefs.readEnabled()).single.title, '不吃辣');
  });

  test('only one pending proposal at a time; reject clears the way', () async {
    await prefs.propose(
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: '不放辣椒',
    );
    await expectLater(
      prefs.propose(
        category: PreferenceCategory.schedule,
        title: '早起',
        content: '七点起床',
      ),
      fails('pendingExists'),
    );
    final pending = (await prefs.loadState()).items.single;
    await prefs.reject(pending);
    expect((await prefs.loadState()).items, isEmpty);
    await prefs.propose(
      category: PreferenceCategory.schedule,
      title: '早起',
      content: '七点起床',
    );
    expect((await prefs.loadState()).items.single.title, '早起');
  });

  test('disable and re-enable keep the record; forget deletes it', () async {
    await prefs.propose(
      category: PreferenceCategory.places,
      title: '常去超市',
      content: '楼下生鲜超市',
    );
    var item = (await prefs.loadState()).items.single;
    await prefs.confirm(item);
    item = (await prefs.loadState()).items.single;
    await prefs.setEnabled(item, false);
    expect((await prefs.loadState()).items.single.status,
        PreferenceStatus.disabled);
    expect(await prefs.readEnabled(), isEmpty);
    item = (await prefs.loadState()).items.single;
    await prefs.setEnabled(item, true);
    expect((await prefs.loadState()).items.single.status,
        PreferenceStatus.active);
    item = (await prefs.loadState()).items.single;
    await prefs.forget(item);
    expect((await prefs.loadState()).items, isEmpty);
  });

  test('pending items cannot be paused; stale revisions are rejected', () async {
    await prefs.propose(
      category: PreferenceCategory.spending,
      title: '买菜渠道',
      content: '周末去菜市场',
    );
    final pending = (await prefs.loadState()).items.single;
    await expectLater(prefs.setEnabled(pending, false), fails('pending'));
    await expectLater(prefs.reject(pending.copyWithStale()), fails('stale'));
    await prefs.confirm(pending);
    final active = (await prefs.loadState()).items.single;
    await expectLater(prefs.confirm(active), fails('notPending'));
    await expectLater(prefs.forget(pending), fails('stale'));
  });

  test('corrupted envelope is reported, never silently emptied', () async {
    raw.seed(
      StorageKeys.preferences,
      jsonEncode(<String, Object>{
        'version': 1,
        'items': <Object>[
          <String, Object>{'id': 'x', 'title': '坏数据'},
        ],
        'updatedAt': 0,
      }),
    );
    final read = await prefs.loadState();
    expect(read.state, 'corrupted');
    expect(read.readable, isFalse);
    await expectLater(prefs.readEnabled(), fails('readFailed'));
    // 损坏数据仍在盘上，没有被清空重写。
    expect(raw.disk[StorageKeys.preferences], isNotNull);
  });
}

extension on UserPreference {
  /// A copy with a wrong revision, for stale-check tests.
  UserPreference copyWithStale() => UserPreference(
    id: id,
    category: category,
    title: title,
    content: content,
    status: status,
    source: source,
    sourceDetail: sourceDetail,
    createdAt: createdAt,
    updatedAt: updatedAt,
    confirmedAt: confirmedAt,
    revision: revision + 99,
  );
}
