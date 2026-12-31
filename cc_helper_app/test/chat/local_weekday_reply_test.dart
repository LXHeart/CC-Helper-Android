import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/local_weekday_reply.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  for (final text in <String>[
    '今天星期几',
    '今天是星期几？',
    '请问今天周几呀',
    '帮我查一下今天礼拜几？',
    '今日是星期几',
    '  告诉我今天是周几呢？  ',
  ]) {
    test('简单问句：$text', () {
      expect(
        localWeekdayReply(text, now: DateTime(2026, 12, 6, 23, 59)),
        contains('星期日'),
      );
    });
  }

  test('星期覆盖七天，并按每次传入的本地日历计算', () {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    for (var i = 0; i < 7; i++) {
      expect(
        localWeekdayReply('今天星期几', now: DateTime(2026, 11, 30 + i)),
        '今天是星期${names[i]}。',
      );
    }
    expect(
      localWeekdayReply('明天星期几', now: DateTime(2026, 12, 31, 23, 59)),
      '明天是星期五。',
    );
    expect(localWeekdayReply('昨天周几', now: DateTime(2027, 1, 1)), '昨天是星期四。');
  });

  for (final text in <String>[
    '今天星期几，再帮我记一笔午餐35',
    '今天星期几，农历几号',
    '今天农历几号',
    '不要告诉我今天星期几',
    '记个笔记：今天星期几',
    '“今天星期几”这句话怎么翻译',
    '今天星期几是任务标题',
    '今天',
  ]) {
    test('复合请求与引用保持普通对话：$text', () {
      expect(localWeekdayReply(text, now: DateTime(2026, 12, 6)), isNull);
    });
  }

  for (final key in <String?>[null, 'test-only']) {
    test('有无密钥都只回复文字、零卡片零模型，并保存对话：$key', () async {
      final llm = ScriptedLlmClient();
      final history = InMemoryChatHistorySource();
      final container = ProviderContainer(
        overrides: [
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore(key)),
          llmClientProvider.overrideWithValue(llm),
          chatHistoryProvider.overrideWithValue(history),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(chatControllerProvider.notifier);
      controller.send('今天星期几');
      await _settle();

      final state = container.read(chatControllerProvider);
      expect(state.entries.length, 2);
      expect(state.entries.first.text, '今天星期几');
      expect(state.entries.first.status, ChatStatus.done);
      expect(state.entries.last.role, ChatRole.agent);
      expect(state.entries.last.text, matches(r'^今天是星期[一二三四五六日]。$'));
      expect(state.entries.every((entry) => entry.card == null), isTrue);
      expect(state.processing, isFalse);
      expect(llm.callCount, 0);
      final persisted = await history.loadOlder();
      expect(persisted.entries.map((entry) => entry.text), [
        '今天星期几',
        state.entries.last.text,
      ]);

      // A second user message is a fresh question, not a globally cached reply.
      controller.send('明天星期几');
      await _settle();
      expect(container.read(chatControllerProvider).entries.length, 4);
      expect(llm.callCount, 0);
    });
  }

  test('语音转写共用本地文字回答路径，完成后持久化用户语音状态', () async {
    final llm = ScriptedLlmClient();
    final history = InMemoryChatHistorySource();
    final container = ProviderContainer(
      overrides: [
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        llmClientProvider.overrideWithValue(llm),
        chatHistoryProvider.overrideWithValue(history),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(chatControllerProvider.notifier)
        .sendVoice(
          VoiceSubmission(
            duration: const Duration(seconds: 2),
            result: Future.value(const VoiceSubmissionResult.success('今天星期几？')),
          ),
        );
    await _settle();
    final entries = container.read(chatControllerProvider).entries;
    expect(entries.length, 2);
    expect(entries.first.voiceStatus, VoiceMessageStatus.ready);
    expect(entries.first.status, ChatStatus.done);
    expect(entries.last.text, matches(r'^今天是星期[一二三四五六日]。$'));
    expect(llm.callCount, 0);
    final persisted = await history.loadOlder();
    expect(persisted.entries.first.voiceDeliveryPending, isFalse);
  });

  test('复合请求仍发送给模型，不丢弃后半句任务', () async {
    final llm = ScriptedLlmClient(
      responses: [
        const [TextDelta('按完整请求处理'), Done()],
      ],
    );
    final container = ProviderContainer(
      overrides: [
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        llmClientProvider.overrideWithValue(llm),
      ],
    );
    addTearDown(container.dispose);
    container.read(chatControllerProvider.notifier).send('今天星期几，再帮我记一笔午餐35');
    await _settle();
    expect(llm.callCount, 1);
    expect(llm.received.single, '今天星期几，再帮我记一笔午餐35');
  });
}
