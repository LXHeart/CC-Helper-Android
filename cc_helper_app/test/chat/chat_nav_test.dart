import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/nav_intent.dart';
import 'package:cc_helper_app/core_logic/rule/chat_rule_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// Let controller-owned unawaited queue and history work finish.
Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _CountingRuleEngine extends ChatRuleEngine {
  int callCount = 0;

  @override
  RuleOutcome respond(String input) {
    callCount++;
    return super.respond(input);
  }
}

ProviderContainer _container({
  required ScriptedLlmClient llm,
  required FakeKeyStore keyStore,
  required InMemoryChatHistorySource history,
  required _CountingRuleEngine ruleEngine,
}) {
  return ProviderContainer(
    overrides: [
      llmClientProvider.overrideWithValue(llm),
      scriptedChatModels,
      keyStoreProvider.overrideWithValue(keyStore),
      chatHistoryProvider.overrideWithValue(history),
      ruleEngineProvider.overrideWithValue(ruleEngine),
    ],
  );
}

void main() {
  test('打开设置返回目标，只清草稿并单次通知，不改变既有消息或历史', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const TextDelta('已有回复'), const Done()],
      ],
    );
    final history = InMemoryChatHistorySource();
    final ruleEngine = _CountingRuleEngine();
    final container = _container(
      llm: llm,
      keyStore: FakeKeyStore('sk-test'),
      history: history,
      ruleEngine: ruleEngine,
    );
    addTearDown(container.dispose);

    final controller = container.read(chatControllerProvider.notifier);
    expect(controller.send('普通问题'), isNull);
    await _settle();
    final beforeEntries = container.read(chatControllerProvider).entries;
    final beforeHistoryLength = history.length;
    expect(beforeEntries, isNotEmpty);

    controller.setDraft('打开设置');
    var notifications = 0;
    container.listen(chatControllerProvider, (previous, next) {
      notifications++;
    });

    expect(controller.send('打开设置'), ChatNavTarget.settings);

    final after = container.read(chatControllerProvider);
    expect(after.entries, same(beforeEntries));
    expect(after.draft, isEmpty);
    expect(notifications, 1, reason: '导航只以一次状态更新清空草稿');
    expect(history.length, beforeHistoryLength);
    expect(llm.callCount, 1, reason: '既有普通消息可调用 LLM，导航本身不增加调用');
    expect(ruleEngine.callCount, 0);
  });

  test('打开数据中心在无密钥时仍返回目标且不会走本地规则', () async {
    final llm = ScriptedLlmClient();
    final history = InMemoryChatHistorySource();
    final ruleEngine = _CountingRuleEngine();
    final container = _container(
      llm: llm,
      keyStore: FakeKeyStore(null),
      history: history,
      ruleEngine: ruleEngine,
    );
    addTearDown(container.dispose);

    final controller = container.read(chatControllerProvider.notifier);
    controller.setDraft('待清除的草稿');

    expect(controller.send('打开数据中心'), ChatNavTarget.dataCenter);
    expect(controller.send('打开本机助手'), ChatNavTarget.localAssistant);

    final state = container.read(chatControllerProvider);
    expect(state.entries, isEmpty);
    expect(state.draft, isEmpty);
    expect(history.length, 0);
    expect(llm.callCount, 0);
    expect(ruleEngine.callCount, 0);
  });

  test('有待确认项时导航不改变 pending 项', () async {
    final llm = ScriptedLlmClient();
    final history = InMemoryChatHistorySource();
    final ruleEngine = _CountingRuleEngine();
    final container = _container(
      llm: llm,
      keyStore: FakeKeyStore(null),
      history: history,
      ruleEngine: ruleEngine,
    );
    addTearDown(container.dispose);
    const pending = PendingConfirmation(
      confirmationId: 'confirm-1',
      toolId: 'expiry.delete',
      args: <String, Object>{'id': 'item-1'},
      messageId: 'message-1',
      question: '要删除这件物品吗？',
      targetId: 'item-1',
    );
    final registry = container.read(confirmationRegistryProvider);
    registry.put(pending);

    final result = container.read(chatControllerProvider.notifier).send('打开设置');

    expect(result, ChatNavTarget.settings);
    expect(registry.pending, hasLength(1));
    expect(registry.pending.single, same(pending));
    expect(container.read(chatControllerProvider).entries, isEmpty);
    expect(history.length, 0);
    expect(llm.callCount, 0);
    expect(ruleEngine.callCount, 0);
  });

  test('怎么打开设置是普通消息并沿既有 LLM 流程入流', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const TextDelta('我可以继续帮你处理。'), const Done()],
      ],
    );
    final history = InMemoryChatHistorySource();
    final ruleEngine = _CountingRuleEngine();
    final container = _container(
      llm: llm,
      keyStore: FakeKeyStore('sk-test'),
      history: history,
      ruleEngine: ruleEngine,
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);

    expect(controller.send('怎么打开设置'), isNull);
    await _settle();

    final userEntries = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.role == ChatRole.user)
        .toList();
    expect(userEntries, hasLength(1));
    expect(userEntries.single.text, '怎么打开设置');
    expect(llm.callCount, 1);
    expect(llm.received, <String>['怎么打开设置']);
    expect(ruleEngine.callCount, 0);
    final historyPage = await history.loadOlder();
    expect(historyPage.entries.map((entry) => entry.text), contains('怎么打开设置'));
  });

  test('普通文本保持原发送语义', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const TextDelta('收到。'), const Done()],
      ],
    );
    final history = InMemoryChatHistorySource();
    final ruleEngine = _CountingRuleEngine();
    final container = _container(
      llm: llm,
      keyStore: FakeKeyStore('sk-test'),
      history: history,
      ruleEngine: ruleEngine,
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.setDraft('普通文本');

    expect(controller.send('普通文本'), isNull);
    expect(container.read(chatControllerProvider).draft, isEmpty);
    await _settle();

    expect(llm.callCount, 1);
    expect(llm.received, <String>['普通文本']);
    expect(ruleEngine.callCount, 0);
    expect((await history.loadOlder()).entries, hasLength(2));
  });
}
