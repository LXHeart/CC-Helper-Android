import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/voice_polisher.dart';
import 'chat_controller.dart';

/// Configured transcript polisher; construction is safe even without a key.
final voicePolisherProvider = Provider<VoicePolisher>((ref) {
  try {
    return LlmVoicePolisher(client: ref.read(llmClientProvider));
  } on Object {
    // Construction remains failure-safe; VoiceInputController locally cleans
    // the transcript when no remote polisher can be created.
    return _UnavailableVoicePolisher();
  }
});

/// Safe no-key fallback; never attempts an outbound request.
class _UnavailableVoicePolisher implements VoicePolisher {
  @override
  Stream<String> polish(
    String text, {
    Duration timeout = const Duration(seconds: 8),
  }) => Stream<String>.error(const PolisherError('语音整理暂不可用。'));
}
