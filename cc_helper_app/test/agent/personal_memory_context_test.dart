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
}
