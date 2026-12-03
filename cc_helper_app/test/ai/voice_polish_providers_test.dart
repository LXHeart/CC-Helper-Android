import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/ai/voice_polisher.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLlmClient implements LlmClient {
  final List<LlmRequest> requests = <LlmRequest>[];

  @override
  Stream<LlmEvent> chat(LlmRequest request) {
    requests.add(request);
    return Stream<LlmEvent>.fromIterable(<LlmEvent>[
      const TextDelta('记一笔午餐 35'),
      const Done(),
    ]);
  }
}

void main() {
  test(
    'voicePolisherProvider reuses LlmVoicePolisher with injected client',
    () async {
      final llm = _FakeLlmClient();
      final container = ProviderContainer(
        overrides: [llmClientProvider.overrideWithValue(llm)],
      );
      addTearDown(container.dispose);

      final polisher = container.read(voicePolisherProvider);
      expect(polisher, isA<LlmVoicePolisher>());
      expect(await polisher.polish('口述内容').toList(), <String>['记一笔午餐 35']);
      expect(llm.requests, hasLength(1));
      expect(llm.requests.single.messages.last.content, '口述内容');
    },
  );
}
