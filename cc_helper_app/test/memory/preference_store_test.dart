// ============================================================================
// test/memory/preference_store_test.dart —— P1-2 偏好层
// ----------------------------------------------------------------------------
// 覆盖：提议（pending）→ 确认生效 → 停用/恢复 → 忘记；一次只一条待确认；
// 事实层纪律复用（stale 校验、损坏不静默清空、上限 50）。
// P1-D 增补：confidence / expiresAt 的序列化、严格校验与旧数据按来源补默认。
// P1-D 增补：信封内 7 天拒绝冷却表（rejectedCandidates）的序列化、旧信封补空表、
// 信封 version 恒 1、50 条上限淘汰最旧。
// P1-D 增补（命令层）：propose 的 confidence/expiresAt 初值与去重合并
// （created/merged）、reject 同事务写冷却记录、confirm 按来源重算、reconfirm。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/personal_memory_context.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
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

  test(
    'propose stays pending and is never sent; confirm activates it',
    () async {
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
    },
  );

  test('pending proposal can be edited, but stale input and active records are rejected', () async {
    await prefs.propose(
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: '做菜不放辣椒',
    );
    final pending = (await prefs.loadState()).items.single;
    await prefs.edit(
      pending,
      category: PreferenceCategory.schedule,
      title: '七点起床',
      content: '周末也七点起床',
      sourceDetail: '手动修改',
    );
    final edited = (await prefs.loadState()).items.single;
    expect(edited.status, PreferenceStatus.pending);
    expect(edited.category, PreferenceCategory.schedule);
    expect(edited.title, '七点起床');
    expect(edited.content, '周末也七点起床');
    expect(edited.sourceDetail, '手动修改');
    expect(edited.createdAt, pending.createdAt);
    expect(edited.confirmedAt, isNull);
    expect(edited.revision, pending.revision + 1);
    expect(await prefs.readEnabled(), isEmpty);

    await expectLater(
      prefs.edit(
        pending,
        category: PreferenceCategory.schedule,
        title: '八点起床',
        content: '八点起床',
      ),
      fails('stale'),
    );
    await prefs.confirm(edited);
    final active = (await prefs.loadState()).items.single;
    expect((await prefs.readEnabled()).single.content, '周末也七点起床');
    await expectLater(
      prefs.edit(
        active,
        category: PreferenceCategory.schedule,
        title: '八点起床',
        content: '八点起床',
      ),
      fails('notPending'),
    );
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

  test('edited then rejected proposal never reaches context; only the confirmed one does', () async {
    await prefs.propose(
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: '原本不放辣椒',
    );
    final pending = (await prefs.loadState()).items.single;
    await prefs.edit(
      pending,
      category: PreferenceCategory.diet,
      title: '不吃辣',
      content: 'REJECTED-SENTINEL',
    );
    await prefs.reject((await prefs.loadState()).items.single);

    await prefs.propose(
      category: PreferenceCategory.schedule,
      title: '七点起床',
      content: 'CONFIRMED-SENTINEL',
    );
    await prefs.confirm((await prefs.loadState()).items.single);

    const request = LlmRequest(
      model: 'test',
      messages: <ChatMessage>[ChatMessage(role: 'user', content: '忌口和起床怎么安排')],
    );
    final prepared = withCurrentPersonalMemory(
      request,
      const <PersonalMemory>[],
      preferences: await prefs.readEnabled(),
      userText: '忌口和起床怎么安排',
    );
    final body = prepared.messages.map((message) => message.content).join();
    expect(body, contains('CONFIRMED-SENTINEL'));
    expect(body, isNot(contains('REJECTED-SENTINEL')));
  });

  test('CC-0264 旧偏好与新确认项冲突时保留新项，发送只带一份', () async {
    Future<void> add(String title) async {
      await prefs.propose(category: PreferenceCategory.diet, title: title,
          content: '吃饭不放辣');
      await prefs.confirm((await prefs.loadState()).items.singleWhere(
          (e) => e.status == PreferenceStatus.pending));
    }
    await add('旧忌口');
    await prefs.setEnabled((await prefs.loadState()).items.single, false);
    final old = (await prefs.loadState()).items.single;
    await add('新忌口');
    await expectLater(prefs.setEnabled(old, true), fails('duplicateContent'));
    final items = (await prefs.loadState()).items;
    expect(items.singleWhere((p) => p.isActive).title, '新忌口');
    expect(items.singleWhere((p) => p.id == old.id).revision, old.revision);
    final message = withCurrentPersonalMemory(
      const LlmRequest(model: 'test', messages: [
        ChatMessage(role: 'user', content: '忌口是什么')
      ]), const [], preferences: await prefs.readEnabled(), userText: '忌口是什么',
    );
    expect('吃饭不放辣'.allMatches(message.messages.map((m)=>m.content).join()), hasLength(1));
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
    expect(
      (await prefs.loadState()).items.single.status,
      PreferenceStatus.disabled,
    );
    expect(await prefs.readEnabled(), isEmpty);
    item = (await prefs.loadState()).items.single;
    await prefs.setEnabled(item, true);
    expect(
      (await prefs.loadState()).items.single.status,
      PreferenceStatus.active,
    );
    item = (await prefs.loadState()).items.single;
    await prefs.forget(item);
    expect((await prefs.loadState()).items, isEmpty);
  });

  test(
    'pending items cannot be paused; stale revisions are rejected',
    () async {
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
    },
  );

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

  group('P1-D confidence and expiresAt', () {
    Map<String, Object?> row({
      String source = 'manual',
      bool includeConfidence = true,
      bool includeExpiresAt = true,
      Object? confidence = 0.7,
      Object? expiresAt,
    }) => <String, Object?>{
      'id': 'pref-1',
      'category': 'diet',
      'title': '不吃辣',
      'content': '做菜和点餐都不放辣椒',
      'status': 'active',
      'source': source,
      'sourceDetail': '',
      'createdAt': 1000,
      'updatedAt': 1000,
      'confirmedAt': 1000,
      'revision': 1,
      if (includeConfidence) 'confidence': confidence,
      if (includeExpiresAt) 'expiresAt': expiresAt,
    };

    test('new fields round-trip through toJson and decode', () {
      const original = UserPreference(
        id: 'pref-1',
        category: PreferenceCategory.diet,
        title: '不吃辣',
        content: '做菜和点餐都不放辣椒',
        status: PreferenceStatus.active,
        source: 'correction',
        sourceDetail: '对话中提到',
        createdAt: 1000,
        updatedAt: 2000,
        confirmedAt: 2000,
        confidence: 0.5,
        expiresAt: 5000,
        revision: 2,
      );
      final json = original.toJson();
      expect(json['confidence'], 0.5);
      expect(json['expiresAt'], 5000);
      final decoded = UserPreference.decode(jsonDecode(jsonEncode(json)));
      expect(decoded, isNotNull);
      final roundTrip = decoded!;
      expect(roundTrip.toJson(), original.toJson());
      expect(roundTrip.confidence, 0.5);
      expect(roundTrip.expiresAt, 5000);
    });

    test('confidence outside 0-1 or not a number is corruption', () {
      for (final value in <Object?>[1.5, -0.1, '0.5', true, null, double.nan]) {
        expect(
          UserPreference.decode(row(confidence: value)),
          isNull,
          reason: 'confidence=$value',
        );
      }
      // 0 与 1 是合法边界。
      expect(UserPreference.decode(row(confidence: 0))!.confidence, 0.0);
      expect(UserPreference.decode(row(confidence: 1))!.confidence, 1.0);
    });

    test('expiresAt must be a positive int, except null', () {
      for (final value in <Object?>[0, -1, 1.5, '5000']) {
        expect(
          UserPreference.decode(row(expiresAt: value)),
          isNull,
          reason: 'expiresAt=$value',
        );
      }
      expect(UserPreference.decode(row(expiresAt: 1))!.expiresAt, 1);
    });

    test('legacy rows without the new keys get source defaults', () {
      final manual = UserPreference.decode(
        row(
          source: 'manual',
          includeConfidence: false,
          includeExpiresAt: false,
        ),
      );
      expect(manual, isNotNull);
      final manualItem = manual!;
      expect(manualItem.confidence, 1.0);
      expect(manualItem.expiresAt, isNull);
      // 读侧补默认后，首次写盘即带出两个新键（整表重写）。
      expect(manualItem.toJson()['confidence'], 1.0);
      expect(manualItem.toJson().containsKey('expiresAt'), isTrue);
      expect(manualItem.toJson()['expiresAt'], isNull);

      final correction = UserPreference.decode(
        row(
          source: 'correction',
          includeConfidence: false,
          includeExpiresAt: false,
        ),
      );
      expect(correction, isNotNull);
      final correctionItem = correction!;
      expect(correctionItem.confidence, 0.7);
      expect(correctionItem.expiresAt, isNull);
    });

    test('expiresAt null is legal and survives a store round-trip', () {
      const item = UserPreference(
        id: 'pref-1',
        category: PreferenceCategory.diet,
        title: '不吃辣',
        content: '做菜和点餐都不放辣椒',
        status: PreferenceStatus.active,
        source: 'manual',
        sourceDetail: '',
        createdAt: 1000,
        updatedAt: 1000,
        confirmedAt: 1000,
      );
      expect(item.expiresAt, isNull);
      expect(item.toJson()['expiresAt'], isNull);
      final decoded = UserPreference.decode(
        jsonDecode(jsonEncode(item.toJson())),
      );
      expect(decoded, isNotNull);
      final roundTrip = decoded!;
      expect(roundTrip.expiresAt, isNull);
      expect(roundTrip.confidence, 1.0);
    });
  });

  group('P1-D rejection cooldown envelope', () {
    const first = RejectedCandidate(
      category: 'diet',
      content: '不吃辣',
      rejectedAt: 5000,
    );
    const second = RejectedCandidate(
      category: 'schedule',
      content: '七点起床',
      rejectedAt: 6000,
    );

    Map<String, Object?> row({
      Object? category = 'diet',
      Object? content = '不吃辣',
      Object? rejectedAt = 1,
    }) => <String, Object?>{
      'category': category,
      'content': content,
      'rejectedAt': rejectedAt,
    };

    test(
      'cooldown records round-trip through the preference envelope',
      () async {
        const read = PreferenceRead(
          'ok',
          rejectedCandidates: <RejectedCandidate>[first, second],
          updatedAt: 7000,
        );
        final json = read.toJson();
        expect(json['version'], 1);
        expect(json['rejectedCandidates'], hasLength(2));
        raw.seed(StorageKeys.preferences, jsonEncode(json));

        final loaded = await prefs.loadState();
        expect(loaded.state, 'ok');
        expect(loaded.items, isEmpty);
        expect(loaded.updatedAt, 7000);
        expect(loaded.rejectedCandidates, const <RejectedCandidate>[
          first,
          second,
        ]);
        expect(loaded.toJson(), json);
      },
    );

    test(
      'legacy envelope without the key reads ok with an empty table',
      () async {
        raw.seed(
          StorageKeys.preferences,
          jsonEncode(<String, Object>{
            'version': 1,
            'items': <Object>[],
            'updatedAt': 0,
          }),
        );
        final read = await prefs.loadState();
        expect(read.state, 'ok');
        expect(read.readable, isTrue);
        expect(read.rejectedCandidates, isEmpty);
      },
    );

    test(
      'envelope version stays 1; other versions are still badVersion',
      () async {
        expect(const PreferenceRead('ok').toJson()['version'], 1);

        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
        );
        final stored = raw.disk[StorageKeys.preferences]! as String;
        final written = jsonDecode(stored) as Map<String, dynamic>;
        // 整表重写也带出冷却表键（裁决 7：不省略默认值）。
        expect(written['version'], 1);
        expect(written['rejectedCandidates'], isEmpty);

        raw.seed(
          StorageKeys.preferences,
          jsonEncode(<String, Object>{
            'version': 2,
            'items': <Object>[],
            'rejectedCandidates': <Object>[],
            'updatedAt': 0,
          }),
        );
        final read = await prefs.loadState();
        expect(read.state, 'badVersion');
        expect(read.readable, isFalse);
      },
    );

    test('other preference writes keep the stored cooldown table', () async {
      raw.seed(
        StorageKeys.preferences,
        jsonEncode(
          const PreferenceRead(
            'ok',
            rejectedCandidates: <RejectedCandidate>[first],
            updatedAt: 0,
          ).toJson(),
        ),
      );
      await prefs.propose(
        category: PreferenceCategory.schedule,
        title: '早起',
        content: '七点起床',
      );
      final loaded = await prefs.loadState();
      expect(loaded.items.single.title, '早起');
      expect(loaded.rejectedCandidates, const <RejectedCandidate>[first]);
    });

    test(
      'malformed cooldown rows are corruption, never silently emptied',
      () async {
        final malformedRows = <Object?>[
          row(category: 'unknown'),
          row(content: '   '),
          row(rejectedAt: 0),
          row(rejectedAt: '1'),
          row(content: 'x' * 501),
          '不是对象',
        ];
        for (final entry in malformedRows) {
          raw.seed(
            StorageKeys.preferences,
            jsonEncode(<String, Object>{
              'version': 1,
              'items': <Object>[],
              'rejectedCandidates': <Object?>[entry],
              'updatedAt': 0,
            }),
          );
          final read = await prefs.loadState();
          expect(read.state, 'corrupted', reason: 'row=$entry');
          expect(read.readable, isFalse);
        }

        // 非列表 / 超过 50 条同样按损坏处理（与 items 超 maxItems 同口径）。
        const cap = PreferenceStore.maxRejectedCandidates;
        final oversized = <Object>[
          for (var index = 0; index <= cap; index++)
            row(content: '候选$index', rejectedAt: index + 1),
        ];
        for (final value in <Object>['不是列表', oversized]) {
          raw.seed(
            StorageKeys.preferences,
            jsonEncode(<String, Object>{
              'version': 1,
              'items': <Object>[],
              'rejectedCandidates': value,
              'updatedAt': 0,
            }),
          );
          final read = await prefs.loadState();
          expect(read.state, 'corrupted');
        }
      },
    );

    test('cooldown table keeps at most 50 records, evicting the oldest', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1000000000000);
      final nowMs = now.millisecondsSinceEpoch;
      const cap = PreferenceStore.maxRejectedCandidates;
      final existing = <RejectedCandidate>[
        for (var index = 0; index < cap; index++)
          RejectedCandidate(
            category: 'diet',
            content: '候选$index',
            rejectedAt: nowMs - (100 - index) * 1000,
          ),
      ];
      final next = PreferenceStore.recordRejection(
        existing,
        RejectedCandidate(
          category: 'schedule',
          content: '七点起床',
          rejectedAt: nowMs,
        ),
        now: now,
      );

      expect(next, hasLength(cap));
      final contents = next.map((entry) => entry.content).toList();
      expect(contents, isNot(contains('候选0'))); // 最旧被淘汰
      expect(contents.first, '候选1');
      expect(contents.last, '七点起床'); // 最新保留
      for (var index = 1; index < next.length; index++) {
        expect(next[index].rejectedAt, greaterThan(next[index - 1].rejectedAt));
      }
      // 入参列表不被修改。
      expect(existing, hasLength(cap));
      expect(existing.first.content, '候选0');
    });

    test('recording a rejection prunes records that reached seven days', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1000000000000);
      final nowMs = now.millisecondsSinceEpoch;
      final sevenDays = PreferenceStore.rejectedCooldown.inMilliseconds;
      final next = PreferenceStore.recordRejection(
        <RejectedCandidate>[
          RejectedCandidate(
            category: 'diet',
            content: '刚满七天',
            rejectedAt: nowMs - sevenDays,
          ),
          RejectedCandidate(
            category: 'diet',
            content: '差一毫秒满七天',
            rejectedAt: nowMs - sevenDays + 1,
          ),
        ],
        RejectedCandidate(
          category: 'schedule',
          content: '七点起床',
          rejectedAt: nowMs,
        ),
        now: now,
      );
      expect(next.map((entry) => entry.content).toList(), <String>[
        '差一毫秒满七天',
        '七点起床',
      ]);
    });
  });

  group('P1-D command layer', () {
    const note = PreferenceStore.duplicateDetailNote;

    UserPreference activeItem({
      String id = 'pref-expired',
      PreferenceCategory category = PreferenceCategory.diet,
      String title = '不吃辣',
      String content = '不放辣椒',
      String source = 'correction',
      double confidence = 0.5,
      int? expiresAt,
      int revision = 3,
    }) => UserPreference(
      id: id,
      category: category,
      title: title,
      content: content,
      status: PreferenceStatus.active,
      source: source,
      sourceDetail: '对话中检测到纠错句式',
      createdAt: 1000,
      updatedAt: 2000,
      confirmedAt: 2000,
      confidence: confidence,
      expiresAt: expiresAt,
      revision: revision,
    );

    void seedItems(
      List<UserPreference> items, {
      List<RejectedCandidate> rejected = const <RejectedCandidate>[],
    }) {
      raw.seed(
        StorageKeys.preferences,
        jsonEncode(
          PreferenceRead(
            'ok',
            items: items,
            rejectedCandidates: rejected,
            updatedAt: 2000,
          ).toJson(),
        ),
      );
    }

    test(
      'candidate proposal persists explicit confidence and expiry',
      () async {
        const expiresAt = 1893456000000;
        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '做菜和点餐都不放辣椒',
          source: 'correction',
          sourceDetail: '模型在对话中提议',
          confidence: 0.5,
          expiresAt: expiresAt,
        );
        expect(result, PreferenceProposeResult.created);
        final item = (await prefs.loadState()).items.single;
        expect(item.status, PreferenceStatus.pending);
        expect(item.source, 'correction');
        expect(item.sourceDetail, '模型在对话中提议');
        expect(item.confidence, 0.5);
        expect(item.expiresAt, expiresAt);

        final stored = jsonDecode(
          raw.disk[StorageKeys.preferences]! as String,
        ) as Map<String, dynamic>;
        final row = (stored['items'] as List).single as Map<String, dynamic>;
        expect(row['confidence'], 0.5);
        expect(row['expiresAt'], expiresAt);
      },
    );

    test('omitted confidence/expiry follow the source table', () async {
      await prefs.propose(
        category: PreferenceCategory.diet,
        title: '手动记录',
        content: '内容甲',
      );
      var item = (await prefs.loadState()).items.single;
      expect(item.source, 'manual');
      expect(item.confidence, 1.0);
      expect(item.expiresAt, isNull);
      await prefs.reject(item);

      await prefs.propose(
        category: PreferenceCategory.schedule,
        title: '纠错沉淀',
        content: '内容乙',
        source: 'correction',
      );
      item = (await prefs.loadState()).items.single;
      expect(item.source, 'correction');
      expect(item.confidence, 0.7);
      expect(item.expiresAt, isNull);
    });

    test('invalid confidence or expiry is rejected as invalidInput', () async {
      for (final confidence in <double>[-0.1, 1.1, double.nan]) {
        await expectLater(
          prefs.propose(
            category: PreferenceCategory.diet,
            title: 'a',
            content: 'b',
            confidence: confidence,
          ),
          fails('invalidInput'),
          reason: 'confidence=$confidence',
        );
      }
      for (final expiresAt in <int>[0, -1]) {
        await expectLater(
          prefs.propose(
            category: PreferenceCategory.diet,
            title: 'a',
            content: 'b',
            expiresAt: expiresAt,
          ),
          fails('invalidInput'),
          reason: 'expiresAt=$expiresAt',
        );
      }
    });

    test(
      'confirm recomputes confidence/expiry from the correction source',
      () async {
        final expiresAt =
            DateTime.now().millisecondsSinceEpoch +
            const Duration(days: 90).inMilliseconds;
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
          source: 'correction',
          sourceDetail: '模型在对话中提议',
          confidence: 0.5,
          expiresAt: expiresAt,
        );
        final pending = (await prefs.loadState()).items.single;
        expect(pending.confidence, 0.5);
        expect(pending.expiresAt, expiresAt);

        await prefs.confirm(pending);
        final active = (await prefs.loadState()).items.single;
        expect(active.status, PreferenceStatus.active);
        expect(active.source, 'correction');
        expect(active.confidence, 0.7);
        expect(active.expiresAt, isNull);
        expect(active.confirmedAt, greaterThanOrEqualTo(pending.createdAt));
        expect(active.revision, pending.revision + 1);
      },
    );

    test('confirm keeps manual records at 1.0 with no expiry', () async {
      await prefs.propose(
        category: PreferenceCategory.places,
        title: '常去超市',
        content: '楼下生鲜超市',
      );
      final pending = (await prefs.loadState()).items.single;
      expect(pending.confidence, 1.0);
      expect(pending.expiresAt, isNull);

      await prefs.confirm(pending);
      final active = (await prefs.loadState()).items.single;
      expect(active.source, 'manual');
      expect(active.confidence, 1.0);
      expect(active.expiresAt, isNull);
    });

    test(
      'reject deletes the proposal and writes a normalised cooldown record',
      () async {
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放   辣椒',
          source: 'correction',
          confidence: 0.5,
        );
        final pending = (await prefs.loadState()).items.single;
        final before = DateTime.now().millisecondsSinceEpoch;
        await prefs.reject(pending);
        final after = DateTime.now().millisecondsSinceEpoch;

        final state = await prefs.loadState();
        expect(state.items, isEmpty);
        final record = state.rejectedCandidates.single;
        expect(record.category, 'diet');
        expect(record.content, '不放 辣椒');
        expect(record.rejectedAt, inInclusiveRange(before, after));
      },
    );

    test('rejection and cooldown record land in one transaction', () async {
      await prefs.propose(
        category: PreferenceCategory.diet,
        title: '不吃辣',
        content: '不放辣椒',
        source: 'correction',
        confidence: 0.5,
      );
      final pending = (await prefs.loadState()).items.single;

      raw.failWriteKeys.add(StorageKeys.preferences);
      await expectLater(prefs.reject(pending), fails('saveFailed'));
      var state = await prefs.loadState();
      expect(state.items.single.status, PreferenceStatus.pending);
      expect(state.rejectedCandidates, isEmpty);

      raw.failWriteKeys.remove(StorageKeys.preferences);
      await prefs.reject(pending);
      state = await prefs.loadState();
      expect(state.items, isEmpty);
      expect(state.rejectedCandidates, hasLength(1));
    });

    test('same fingerprint inside the cooldown is silently dropped', () async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final record = RejectedCandidate(
        category: 'diet',
        content: '不放 辣椒',
        rejectedAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      seedItems(
        const <UserPreference>[],
        rejected: <RejectedCandidate>[record],
      );

      final result = await prefs.propose(
        category: PreferenceCategory.diet,
        title: '不吃辣',
        content: '不放   辣椒',
        source: 'correction',
        confidence: 0.5,
      );
      expect(result, PreferenceProposeResult.merged);
      final state = await prefs.loadState();
      expect(state.items, isEmpty);
      expect(state.rejectedCandidates, <RejectedCandidate>[record]);
    });

    test(
      'the same fingerprint can be proposed again after seven days',
      () async {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final record = RejectedCandidate(
          category: 'diet',
          content: '不放 辣椒',
          rejectedAt: nowMs - const Duration(days: 7, hours: 1).inMilliseconds,
        );
        seedItems(
          const <UserPreference>[],
          rejected: <RejectedCandidate>[record],
        );

        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放   辣椒',
          source: 'correction',
          confidence: 0.5,
        );
        expect(result, PreferenceProposeResult.created);
        expect((await prefs.loadState()).items, hasLength(1));
      },
    );

    test('manual recording ignores the candidate cooldown', () async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final record = RejectedCandidate(
        category: 'diet',
        content: '不放 辣椒',
        rejectedAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      seedItems(
        const <UserPreference>[],
        rejected: <RejectedCandidate>[record],
      );

      final result = await prefs.propose(
        category: PreferenceCategory.diet,
        title: '不吃辣',
        content: '不放   辣椒',
      );
      expect(result, PreferenceProposeResult.created);
      expect((await prefs.loadState()).items, hasLength(1));
    });

    test(
      'propose merges into an active entry with the same fingerprint',
      () async {
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放  辣椒',
          sourceDetail: '你手动记录',
        );
        await prefs.confirm((await prefs.loadState()).items.single);
        final before = (await prefs.loadState()).items.single;

        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放   辣椒',
          source: 'correction',
          sourceDetail: '模型在对话中提议',
          confidence: 0.5,
        );
        expect(result, PreferenceProposeResult.merged);

        final merged = (await prefs.loadState()).items.single;
        expect(merged.status, PreferenceStatus.active);
        expect(merged.confidence, 1.0);
        expect(merged.expiresAt, isNull);
        expect(merged.sourceDetail, '你手动记录；$note');
        expect(merged.revision, before.revision + 1);
      },
    );

    test(
      'manual-entry merge appends the manual note, not the dialogue one',
      () async {
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
          sourceDetail: '你手动记录',
        );
        await prefs.confirm((await prefs.loadState()).items.single);

        // 记忆页手动再次记录同内容：入口不是对话，追加句不得写成
        //   「对话中再次提到」（评审 C3）。内容须与首次提议完全一致才命中去重
        //   （归一化只折叠连续空白，不会去掉词内空格；见裁决 5）。
        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '新写的标题',
          content: '不放辣椒',
          sourceDetail: '这次是我手动补的',
        );
        expect(result, PreferenceProposeResult.merged);

        final merged = (await prefs.loadState()).items.single;
        expect(merged.title, '不吃辣', reason: '命中去重不新建、不覆盖原标题');
        expect(merged.sourceDetail, '你手动记录；再次记录，未新增重复条目');
        expect(merged.sourceDetail, isNot(contains('对话中再次提到')));
      },
    );

    test(
      'merge truncates the original detail but keeps the note intact',
      () async {
        final longDetail = '原' * 195;
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
          sourceDetail: longDetail,
        );
        await prefs.confirm((await prefs.loadState()).items.single);

        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
          source: 'correction',
          confidence: 0.5,
        );
        expect(result, PreferenceProposeResult.merged);

        final merged = (await prefs.loadState()).items.single;
        expect(
          merged.sourceDetail.length,
          PreferenceStore.maxSourceDetailLength,
        );
        expect(merged.sourceDetail.endsWith('；$note'), isTrue);
        expect(
          merged.sourceDetail.substring(
            0,
            merged.sourceDetail.length - '；$note'.length,
          ),
          '原' * 184,
        );
      },
    );

    test(
      'same content as the pending proposal merges instead of pendingExists',
      () async {
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放  辣椒',
          source: 'correction',
          confidence: 0.5,
        );
        final result = await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放   辣椒',
          source: 'correction',
          confidence: 0.5,
        );
        expect(result, PreferenceProposeResult.merged);

        final state = await prefs.loadState();
        expect(state.items, hasLength(1));
        expect(state.items.single.status, PreferenceStatus.pending);
        expect(state.items.single.sourceDetail, note);
      },
    );

    test('dedup ignores disabled entries', () async {
      await prefs.propose(
        category: PreferenceCategory.diet,
        title: '旧标题',
        content: '不放辣椒',
      );
      await prefs.confirm((await prefs.loadState()).items.single);
      await prefs.setEnabled((await prefs.loadState()).items.single, false);

      final result = await prefs.propose(
        category: PreferenceCategory.diet,
        title: '新标题',
        content: '不放辣椒',
        source: 'correction',
        confidence: 0.5,
      );
      expect(result, PreferenceProposeResult.created);
      expect((await prefs.loadState()).items, hasLength(2));
    });

    test('reconfirm restores an expired item', () async {
      final past =
          DateTime.now().millisecondsSinceEpoch -
          const Duration(days: 1).inMilliseconds;
      seedItems(<UserPreference>[activeItem(expiresAt: past)]);
      final expired = (await prefs.loadState()).items.single;

      await prefs.reconfirm(expired);
      final restored = (await prefs.loadState()).items.single;
      expect(restored.status, PreferenceStatus.active);
      expect(restored.expiresAt, isNull);
      expect(restored.confidence, 0.7);
      expect(restored.revision, expired.revision + 1);
      expect(restored.confirmedAt, greaterThan(expired.confirmedAt!));
    });

    test('reconfirm refuses a non-expired item with a fixed code', () async {
      seedItems(<UserPreference>[activeItem()]);
      await expectLater(
        prefs.reconfirm((await prefs.loadState()).items.single),
        fails('notExpired'),
      );

      final future =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(days: 1).inMilliseconds;
      seedItems(<UserPreference>[activeItem(expiresAt: future)]);
      await expectLater(
        prefs.reconfirm((await prefs.loadState()).items.single),
        fails('notExpired'),
      );
    });

    test('CC-0263 同内容到期后重提换新卡，其他候选仍需等待，旧卡不能确认新提议', () async {
      final past = DateTime.now().millisecondsSinceEpoch - 1000;
      await prefs.propose(
        category: PreferenceCategory.diet,
        title: '饮食',
        content: '不要   放辣',
        source: 'correction',
        expiresAt: past,
      );
      final old = (await prefs.loadState()).items.single;
      await expectLater(
        prefs.propose(
          category: PreferenceCategory.diet,
          title: '其他',
          content: '不要放糖',
        ),
        fails('pendingExists'),
      );
      final next = past + const Duration(days: 30).inMilliseconds;
      expect(
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '饮食',
          content: '不要 放辣',
          source: 'correction',
          sourceDetail: '这次提到',
          confidence: 0.5,
          expiresAt: next,
        ),
        PreferenceProposeResult.created,
      );
      final fresh = (await prefs.loadState()).items.single;
      expect(fresh.id, isNot(old.id));
      expect(fresh.expiresAt, next);
      expect(fresh.sourceDetail, '这次提到');
      expect(fresh.confidence, 0.5);
      expect(fresh.status, PreferenceStatus.pending);
      await expectLater(prefs.confirm(old), fails('notFound'));
      await expectLater(prefs.reject(old), fails('notFound'));
      expect(await prefs.readEnabled(), isEmpty);
      await prefs.confirm(fresh);
      expect((await prefs.readEnabled()).single.id, fresh.id);
    });

    test('pendingExists still fires for a different proposal', () async {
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
    });

    test(
      'duplicateTitle still fires for different content with the same title',
      () async {
        await prefs.propose(
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '不放辣椒',
        );
        await prefs.confirm((await prefs.loadState()).items.single);
        await expectLater(
          prefs.propose(
            category: PreferenceCategory.schedule,
            title: '不吃辣',
            content: '七点起床',
          ),
          fails('duplicateTitle'),
        );
      },
    );

    test('limit still fires at the existing 50-item bound', () async {
      final many = <UserPreference>[
        for (var index = 0; index < PreferenceStore.maxItems; index++)
          UserPreference(
            id: 'pref-$index',
            category: PreferenceCategory.other,
            title: '偏好$index',
            content: '内容$index',
            status: PreferenceStatus.active,
            source: 'manual',
            sourceDetail: '',
            createdAt: 1000,
            updatedAt: 1000,
            confirmedAt: 1000,
            revision: 1,
          ),
      ];
      seedItems(many);
      await expectLater(
        prefs.propose(
          category: PreferenceCategory.diet,
          title: '新的一',
          content: '新内容',
        ),
        fails('limit'),
      );
    });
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
