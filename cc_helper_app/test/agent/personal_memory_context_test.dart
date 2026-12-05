import 'package:cc_helper_app/agent/personal_memory_context.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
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
}
