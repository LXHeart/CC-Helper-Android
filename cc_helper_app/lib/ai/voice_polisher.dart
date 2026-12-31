import 'dart:async';

import 'dio_llm_client.dart' show kLlmModel;
import 'llm_client.dart';
import '../settings/model_pool.dart';
import 'prompts.dart' show AppPrompts;

/// A component that streams progressively polished voice transcript text.
abstract interface class VoicePolisher {
  /// Polishes [text], yielding the accumulated transcript as it arrives.
  ///
  /// Cancelling the returned stream cancels the underlying LLM subscription.
  Stream<String> polish(
    String text, {
    Duration timeout = const Duration(seconds: 8),
  });
}

/// A fixed, user-safe failure from voice transcript polishing.
class PolisherError implements Exception {
  /// Creates a polishing error with a safe message.
  const PolisherError(this.message);

  /// A user-safe description of the failure.
  final String message;

  @override
  String toString() => 'PolisherError: $message';
}

/// Polishes transcripts through the configured [LlmClient].
class LlmVoicePolisher implements VoicePolisher {
  /// Creates a polisher backed by an [LlmClient].
  LlmVoicePolisher({required this._client, this.pool});

  /// 为本次请求锁定分配，避免延迟订阅时改发到新服务。
  final ModelPoolConfig Function()? pool;

  final LlmClient _client;

  /// 同一次语音操作的识别与润色共享标识。
  Stream<String> polishFor(String text, String operationId) =>
      _polish(text, const Duration(seconds: 8), operationId);

  @override
  Stream<String> polish(
    String text, {
    Duration timeout = const Duration(seconds: 8),
  }) => _polish(text, timeout, null);

  Stream<String> _polish(String text, Duration timeout, String? operationId) {
    final snapshot = pool?.call();
    late final StreamController<String> output;
    StreamSubscription<LlmEvent>? subscription;
    Timer? timeoutTimer;
    var cancelled = false;
    var finished = false;
    var accumulated = '';
    late final Future<void> Function() finish;
    late final Future<void> Function(String message) failAndCancel;

    finish = () async {
      if (cancelled || finished) return;
      finished = true;
      timeoutTimer?.cancel();
      await subscription?.cancel();
      if (!cancelled && !output.isClosed) await output.close();
    };

    failAndCancel = (String message) async {
      if (cancelled || finished) return;
      finished = true;
      timeoutTimer?.cancel();
      await subscription?.cancel();
      if (cancelled || output.isClosed) return;
      output.addError(PolisherError(message));
      await output.close();
    };

    output = StreamController<String>(
      onListen: () {
        timeoutTimer = Timer(timeout, () {
          unawaited(failAndCancel('整理超时，请重试。'));
        });
        final request = LlmRequest(
          model: snapshot?.modelFor(AiCapability.polish) ?? kLlmModel,
          capability: AiCapability.polish,
          operationId: operationId,
          pinnedPool: snapshot,
          messages: <ChatMessage>[
            const ChatMessage(
              role: 'system',
              content: AppPrompts.voicePolishSystem,
            ),
            ChatMessage(role: 'user', content: text),
          ],
          tools: const <ToolSchema>[],
          stream: true,
          purpose: LlmPurpose.polish,
        );
        try {
          subscription = _client
              .chat(request)
              .listen(
                (event) {
                  if (cancelled || finished || output.isClosed) return;
                  switch (event) {
                    case TextDelta(:final text):
                      accumulated += text;
                      output.add(accumulated);
                    case Done():
                      if (accumulated.trim().isEmpty) {
                        unawaited(failAndCancel('整理结果为空，请重试。'));
                      } else {
                        unawaited(finish());
                      }
                    case Fail():
                      unawaited(failAndCancel('整理失败，请重试。'));
                    case ToolCallStart() ||
                        ToolCallName() ||
                        ToolCallArgsDelta() ||
                        ToolCallEnd():
                      unawaited(failAndCancel('整理结果无效，请重试。'));
                  }
                },
                onError: (Object _) {
                  unawaited(failAndCancel('整理失败，请重试。'));
                },
                onDone: () {
                  if (!finished && !cancelled) {
                    if (accumulated.isEmpty) {
                      unawaited(failAndCancel('整理结果为空，请重试。'));
                    } else {
                      unawaited(finish());
                    }
                  }
                },
              );
        } on Object catch (_) {
          unawaited(failAndCancel('整理失败，请重试。'));
        }
      },
      onCancel: () async {
        cancelled = true;
        finished = true;
        timeoutTimer?.cancel();
        await subscription?.cancel();
      },
    );

    return output.stream;
  }
}
