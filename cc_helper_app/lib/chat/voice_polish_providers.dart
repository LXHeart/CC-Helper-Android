import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/voice_polisher.dart';
import '../ai/prompts.dart';
import '../local_agent/runtime.dart';
import '../local_agent/routing.dart';
import '../settings/model_pool.dart';
import '../settings/settings_store.dart';
import 'chat_controller.dart';

/// 首页和桌面小组件共用录音、转写文字两项独立的传输决定。
final voiceRoutingProvider =
    Provider<({bool asr, bool polish, bool missingAsr, bool requiresAsr})>((
      ref,
    ) {
      final pool = ref.watch(modelPoolProvider);
      final mode = ref.watch(aiModeProvider);
      final models = ref.watch(activeModelsProvider).value;
      final asr = pool.canUseVoiceCloud(
        AiCapability.asr,
        mode,
        models,
        legacyAsr: ref.watch(cloudAsrProvider),
      );
      return (
        asr: asr,
        requiresAsr: pool.modeFor(mode, AiCapability.asr) == AiMode.cloud,
        polish: pool.canUseVoiceCloud(AiCapability.polish, mode, models),
        missingAsr:
            !asr && pool.modeFor(mode, AiCapability.asr) == AiMode.cloud,
      );
    });

/// 只有本机模型已启用且允许本机处理时才可用，不会向云端重试。
final localVoicePolisherProvider = Provider<VoicePolisher?>((ref) {
  final mode = ref
      .watch(modelPoolProvider)
      .modeFor(ref.watch(aiModeProvider), AiCapability.polish);
  if (mode == AiMode.cloud ||
      ref.watch(activeModelsProvider).value?.contains('vl') != true) {
    return null;
  }
  return _LocalVoicePolisher(ref.watch(localRuntimeProvider));
});

class _LocalVoicePolisher implements VoicePolisher {
  _LocalVoicePolisher(this.runtime);
  final LocalRuntime runtime;

  @override
  Stream<String> polish(
    String text, {
    Duration timeout = const Duration(seconds: 8),
  }) {
    final input = text
        .replaceAll('<|', '＜|')
        .replaceAll('<__media__>', '＜__media__>');
    final prompt =
        '<|im_start|>system\n${AppPrompts.voicePolishSystem}<|im_end|>\n'
        '<|im_start|>user\n$input<|im_end|>\n<|im_start|>assistant\n';
    return runtime
        .generate(prompt, const [], (_) {})
        .timeout(timeout)
        .asStream();
  }
}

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
