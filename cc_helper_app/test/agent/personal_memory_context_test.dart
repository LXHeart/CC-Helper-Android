import 'package:cc_helper_app/agent/personal_memory_context.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:flutter_test/flutter_test.dart';

PersonalMemory memory(
  String id,
  String title,
  String content, {
  bool enabled = true,
  int revision = 1,
}) => PersonalMemory(
  id: id,
  title: title,
  content: content,
  createdAt: 1,
  updatedAt: 1,
  enabled: enabled,
  revision: revision,
);

void main() {
  const request = LlmRequest(
    model: 'test',
    messages: <ChatMessage>[ChatMessage(role: 'user', content: '建一个买鞋待办')],
  );
  test('only relevant explicitly enabled facts are sent; no memory keeps request identity', () {
    final memories = <PersonalMemory>[
      memory('shoe', '鞋码', '42-SENTINEL'),
      memory('food', '饮食偏好', 'FOOD-SENTINEL'),
      memory('private', '鞋款', 'LOCAL-SENTINEL', enabled: false),
    ];
    final result = withCurrentPersonalMemory(
      request,
      memories,
      userText: '建一个买鞋待办',
    );
    final outbound = result.messages.map((item) => item.content).join();
    expect(outbound, contains('42-SENTINEL'));
    expect(outbound, isNot(contains('FOOD-SENTINEL')));
    expect(outbound, isNot(contains('LOCAL-SENTINEL')));
    expect(
      identical(
        withCurrentPersonalMemory(request, memories, userText: '记体重'),
        request,
      ),
      isTrue,
    );
  });
  test('update, disable and removal invalidate an existing continuation', () {
    final old = memory('shoe', '鞋码', '42');
    final prepared = withCurrentPersonalMemory(request, <PersonalMemory>[
      old,
    ], userText: '鞋码');
    for (final next in <List<PersonalMemory>>[
      <PersonalMemory>[],
      <PersonalMemory>[memory('shoe', '鞋码', '42', enabled: false)],
      <PersonalMemory>[memory('shoe', '鞋码', '43', revision: 2)],
      <PersonalMemory>[memory('shoe', '鞋码', '42', revision: 3)],
    ]) {
      expect(
        () => withCurrentPersonalMemory(prepared, next, userText: '鞋码'),
        throwsA(isA<PersonalMemoryChanged>()),
      );
    }
  });
  test('repeated preparation replaces rather than duplicates context', () {
    final facts = <PersonalMemory>[memory('shoe', '鞋码', '42')];
    final first = withCurrentPersonalMemory(request, facts, userText: '鞋码');
    final second = withCurrentPersonalMemory(first, facts, userText: '鞋码');
    expect(
      second.messages.where((item) => item.personalMemoryContext).length,
      1,
    );
    expect(second.messages.last.content, contains('不是本轮操作请求'));
  });

  group('P1-2 preference layer', () {
    UserPreference preference(
      String id,
      PreferenceCategory category,
      String title,
      String content, {
      PreferenceStatus status = PreferenceStatus.active,
      int revision = 1,
    }) => UserPreference(
      id: id,
      category: category,
      title: title,
      content: content,
      status: status,
      source: 'manual',
      sourceDetail: '',
      createdAt: 1,
      updatedAt: 1,
      confirmedAt: status == PreferenceStatus.pending ? null : 1,
      revision: revision,
    );

    test('pending preferences are never sent; active ones match by title', () {
      final prefs = <UserPreference>[
        preference(
          'p1',
          PreferenceCategory.diet,
          '不吃辣',
          'PREF-SENTINEL',
        ),
        preference(
          'p2',
          PreferenceCategory.schedule,
          '早起',
          'PENDING-SENTINEL',
          status: PreferenceStatus.pending,
        ),
      ];
      final result = withCurrentPersonalMemory(
        request,
        const <PersonalMemory>[],
        preferences: prefs,
        userText: '今天吃什么，不吃辣的',
      );
      final outbound = result.messages.map((item) => item.content).join();
      expect(outbound, contains('PREF-SENTINEL'));
      expect(outbound, isNot(contains('PENDING-SENTINEL')));
    });

    test('active preferences match by category keyword; disabled never match',
        () {
      final prefs = <UserPreference>[
        preference('p1', PreferenceCategory.diet, '忌口清单', 'DIET-SENTINEL'),
        preference(
          'p2',
          PreferenceCategory.diet,
          '旧偏好',
          'DISABLED-SENTINEL',
          status: PreferenceStatus.disabled,
        ),
      ];
      final result = withCurrentPersonalMemory(
        request,
        const <PersonalMemory>[],
        preferences: prefs,
        userText: '晚饭吃什么',
      );
      final outbound = result.messages.map((item) => item.content).join();
      expect(outbound, contains('DIET-SENTINEL'));
      expect(outbound, isNot(contains('DISABLED-SENTINEL')));
      // 无关问题不带偏好。
      expect(
        identical(
          withCurrentPersonalMemory(
            request,
            const <PersonalMemory>[],
            preferences: prefs,
            userText: '记体重',
          ),
          request,
        ),
        isTrue,
      );
    });

    test('confirming, pausing or forgetting a preference stops a continuation',
        () {
      final active = preference(
        'p1',
        PreferenceCategory.diet,
        '不吃辣',
        '不放辣椒',
      );
      final prepared = withCurrentPersonalMemory(
        request,
        const <PersonalMemory>[],
        preferences: <UserPreference>[active],
        userText: '吃什么，不吃辣',
      );
      for (final next in <List<UserPreference>>[
        const <UserPreference>[],
        <UserPreference>[
          preference(
            'p1',
            PreferenceCategory.diet,
            '不吃辣',
            '不放辣椒',
            status: PreferenceStatus.disabled,
          ),
        ],
        <UserPreference>[
          preference(
            'p1',
            PreferenceCategory.diet,
            '不吃辣',
            '不放辣椒',
            revision: 2,
          ),
        ],
      ]) {
        expect(
          () => withCurrentPersonalMemory(
            prepared,
            const <PersonalMemory>[],
            preferences: next,
            userText: '吃什么，不吃辣',
          ),
          throwsA(isA<PersonalMemoryChanged>()),
        );
      }
    });
  });

  group('P1-D sendable preferences（阈值与过期过滤）', () {
    UserPreference preference(
      String id,
      String title,
      String content, {
      PreferenceCategory category = PreferenceCategory.diet,
      PreferenceStatus status = PreferenceStatus.active,
      double confidence = 1.0,
      int? expiresAt,
    }) => UserPreference(
      id: id,
      category: category,
      title: title,
      content: content,
      status: status,
      source: 'manual',
      sourceDetail: '',
      createdAt: 1,
      updatedAt: 1,
      confirmedAt: status == PreferenceStatus.pending ? null : 1,
      confidence: confidence,
      expiresAt: expiresAt,
    );

    test('低于阈值被过滤，恰在阈值通过（≥ 阈值即通过）', () {
      final prefs = <UserPreference>[
        // 防御性构造（裁决 8）：active 但低可信度，正常路径不可达。
        preference('low', '不吃辣', 'LOW-SENTINEL', confidence: 0.4),
        preference('edge', '早起', 'EDGE-SENTINEL', confidence: 0.5),
        preference('high', '少喝奶茶', 'HIGH-SENTINEL'),
      ];
      expect(
        sendablePreferences(prefs, now: 1000, threshold: 0.5)
            .map((item) => item.id)
            .toList(),
        <String>['edge', 'high'],
      );
    });

    test('expiresAt <= now 被过滤；> now 与 null 通过', () {
      final prefs = <UserPreference>[
        preference('at-now', '刚好到期', 'EXPIRED-AT-NOW', expiresAt: 1000),
        preference('past', '早已到期', 'EXPIRED-PAST', expiresAt: 999),
        preference('future', '尚未到期', 'FUTURE', expiresAt: 1001),
        preference('never', '不过期', 'NEVER'),
      ];
      expect(
        sendablePreferences(prefs, now: 1000, threshold: 0.5)
            .map((item) => item.id)
            .toList(),
        <String>['future', 'never'],
      );
    });

    test('阈值档位 0.3 / 0.5 / 0.7 切换时过滤线随之移动', () {
      final prefs = <UserPreference>[
        preference('c03', 'a', 'A', confidence: 0.3),
        preference('c05', 'b', 'B', confidence: 0.5),
        preference('c07', 'c', 'C', confidence: 0.7),
        preference('c10', 'd', 'D'),
      ];
      List<String> idsAt(double threshold) => sendablePreferences(
        prefs,
        now: 1,
        threshold: threshold,
      ).map((item) => item.id).toList();
      expect(idsAt(0.3), <String>['c03', 'c05', 'c07', 'c10']);
      expect(idsAt(0.5), <String>['c05', 'c07', 'c10']);
      expect(idsAt(0.7), <String>['c07', 'c10']);

      // 同一实现下 relevantPreferences 的过滤线同样随档位移动
      //（分类关键词命中，与标题无关）。
      final diet = <UserPreference>[
        preference('mid-low', '低档', 'ML', confidence: 0.5),
        preference('mid', '中档', 'MD', confidence: 0.7),
        preference('top', '高档', 'TP'),
      ];
      expect(
        relevantPreferences(diet, '不吃', now: 1, threshold: 0.5)
            .map((item) => item.id)
            .toList(),
        <String>['mid-low', 'mid', 'top'],
      );
      expect(
        relevantPreferences(diet, '不吃', now: 1, threshold: 0.7)
            .map((item) => item.id)
            .toList(),
        <String>['mid', 'top'],
      );

      // 阈值经 withCurrentPersonalMemory 透传到过滤层。
      final candidate = <UserPreference>[
        preference('c05', '不吃辣', 'C05-SENTINEL', confidence: 0.5),
      ];
      expect(
        withCurrentPersonalMemory(
          request,
          const <PersonalMemory>[],
          preferences: candidate,
          userText: '不吃辣',
          now: 1,
          threshold: 0.5,
        ).messages.map((item) => item.content).join(),
        contains('C05-SENTINEL'),
      );
      expect(
        identical(
          withCurrentPersonalMemory(
            request,
            const <PersonalMemory>[],
            preferences: candidate,
            userText: '不吃辣',
            now: 1,
            threshold: 0.7,
          ),
          request,
        ),
        isTrue,
      );
    });

    test('低可信度与过期条目即使标题命中也不进匹配与发送上下文', () {
      final prefs = <UserPreference>[
        preference('low', '不吃辣', 'LOW-SENTINEL', confidence: 0.4),
        preference('expired', '不吃香菜', 'EXPIRED-SENTINEL', expiresAt: 999),
        preference('ok', '少喝奶茶', 'OK-SENTINEL', confidence: 0.7),
      ];
      const text = '晚饭不吃辣，也不吃香菜，少喝奶茶';
      expect(
        relevantPreferences(prefs, text, now: 1000, threshold: 0.5)
            .map((item) => item.id)
            .toList(),
        <String>['ok'],
      );
      // 缺省参数（阈值 0.5、当前时刻）同样过滤：chat 链现有调用不改也生效。
      expect(
        relevantPreferences(prefs, text).map((item) => item.id).toList(),
        <String>['ok'],
      );
      final prepared = withCurrentPersonalMemory(
        request,
        const <PersonalMemory>[],
        preferences: prefs,
        userText: text,
        now: 1000,
      );
      final outbound = prepared.messages.map((item) => item.content).join();
      expect(outbound, contains('OK-SENTINEL'));
      expect(outbound, isNot(contains('LOW-SENTINEL')));
      expect(outbound, isNot(contains('EXPIRED-SENTINEL')));
    });
  });
}
