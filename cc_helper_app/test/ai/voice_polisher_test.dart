import 'dart:async';

import 'package:cc_helper_app/ai/dio_llm_client.dart' show kLlmModel;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/ai/voice_polisher.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

class _FakeLlmClient implements LlmClient {
  _FakeLlmClient({required this.events, this.error});

  final Stream<LlmEvent> events;
  final Object? error;
  final List<LlmRequest> requests = <LlmRequest>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    requests.add(req);
    final failure = error;
    if (failure != null) return Stream<LlmEvent>.error(failure);
    return events;
  }
}

void main() {
  group('LlmVoicePolisher', () {
    test('请求使用固定模型、无工具且不添加额外请求字段', () async {
      final client = _FakeLlmClient(
        events: Stream<LlmEvent>.fromIterable(<LlmEvent>[
          const TextDelta('整理后的文本'),
          const Done(),
        ]),
      );
      final polisher = LlmVoicePolisher(client: client);

      final values = await polisher.polish('原始口述').toList();
      expect(values, <String>['整理后的文本']);
      expect(client.requests, hasLength(1));
      final request = client.requests.single;
      expect(request.model, kLlmModel);
      expect(request.tools, isEmpty);
      expect(request.messages.last.content, '原始口述');
    });

    test('流式增量以累计文本输出', () async {
      final client = _FakeLlmClient(
        events: Stream<LlmEvent>.fromIterable(<LlmEvent>[
          const TextDelta('记一笔'),
          const TextDelta('午餐 35'),
          const Done(),
        ]),
      );
      final values = await LlmVoicePolisher(client: client)
          .polish('记一笔午餐三十五')
          .toList();

      expect(values, <String>['记一笔', '记一笔午餐 35']);
    });

    test('LLM 事件失败或异常抛出 PolisherError', () async {
      final failedClient = _FakeLlmClient(
        events: Stream<LlmEvent>.fromIterable(<LlmEvent>[
          const Fail(LlmError.network),
        ]),
      );
      await expectLater(
        LlmVoicePolisher(client: failedClient).polish('内容'),
        emitsError(isA<PolisherError>()),
      );

      final throwingClient = _FakeLlmClient(
        events: const Stream<LlmEvent>.empty(),
        error: StateError('private upstream detail'),
      );
      await expectLater(
        LlmVoicePolisher(client: throwingClient).polish('内容'),
        emitsError(isA<PolisherError>()),
      );
    });

    test('超时后取消底层订阅并返回 PolisherError', () async {
      var cancelled = false;
      final source = StreamController<LlmEvent>(
        onCancel: () => cancelled = true,
      );
      final client = _FakeLlmClient(events: source.stream);
      final stream = LlmVoicePolisher(client: client)
          .polish('内容', timeout: const Duration(milliseconds: 1));

      await expectLater(stream, emitsError(isA<PolisherError>()));
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(cancelled, isTrue);
      await source.close();
    });

    test('取消输出订阅后底层流被取消且不再转发增量', () async {
      var sourceCancelled = false;
      final source = StreamController<LlmEvent>(
        onCancel: () => sourceCancelled = true,
      );
      final client = _FakeLlmClient(events: source.stream);
      final polisher = LlmVoicePolisher(client: client);
      final values = <String>[];
      final subscription = polisher.polish('内容').listen(values.add);
      await Future<void>.delayed(Duration.zero);
      source.add(const TextDelta('首段'));
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      source.add(const TextDelta('后段'));
      await Future<void>.delayed(Duration.zero);

      expect(values, <String>['首段']);
      expect(sourceCancelled, isTrue);
      await source.close();
    });
  });
}
