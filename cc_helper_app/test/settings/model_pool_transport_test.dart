import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';

void main() {
  test('本机模拟供应商收到各自分配的模型，切换纯本地后不再收到请求', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <String>[];
    server.listen((request) async {
      final data = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      received.add('${request.uri.path} ${data["model"]}');
      request.response
        ..headers.contentType = ContentType('text', 'event-stream')
        ..write(
          'data: {"choices":[{"delta":{"content":"ok"}}]}\n\ndata: [DONE]\n\n',
        );
      await request.response.close();
    });
    final config = ModelPoolConfig(
      providers: [
        for (final id in ['a', 'b'])
          PoolProvider(
            id: id,
            name: id,
            baseUrl: 'http://127.0.0.1:${server.port}/$id',
            protocol: AiProtocol.chatCompletions,
            models: const [
              PoolModel(id: 'first'),
              PoolModel(
                id: 'second',
                features: {ModelFeature.text, ModelFeature.vision},
              ),
            ],
          ),
      ],
      assignments: const {
        AiCapability.text: 'a::second',
        AiCapability.vision: 'b::second',
        AiCapability.polish: 'b::first',
      },
    );
    final prefs = MemorySettingsPrefs({kModelPoolPref: config.encode()});
    final secrets = FakeSecureSecretStore({
      for (final id in ['a', 'b'])
        '$kModelPoolSecretPrefix$id': 'local-test-only',
    });
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        secureSecretStoreProvider.overrideWithValue(secrets),
        activeModelsProvider.overrideWith((_) async => {'vl'}),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    final client = c.read(poolLlmClientProvider);
    Future<List<LlmEvent>> send(LlmPurpose purpose) => client
        .chat(
          LlmRequest(
            model: 'ignored',
            purpose: purpose,
            messages: [
              ChatMessage(
                role: 'user',
                content: '测试',
                images: purpose == LlmPurpose.vision
                    ? ['data:image/png;base64,AA==']
                    : [],
              ),
            ],
          ),
        )
        .toList();
    for (final purpose in [
      LlmPurpose.text,
      LlmPurpose.vision,
      LlmPurpose.polish,
    ]) {
      expect(await send(purpose), contains(isA<Done>()));
    }
    expect(received, [
      '/a/chat/completions second',
      '/b/chat/completions second',
      '/b/chat/completions first',
    ]);
    expect(
      await c
          .read(modelPoolProvider.notifier)
          .save(
            config.copyWith(
              assignments: {
                AiCapability.text: 'local::vl',
                AiCapability.vision: 'local::vl',
                AiCapability.polish: 'local::vl',
              },
            ),
          ),
      isTrue,
    );
    for (final purpose in LlmPurpose.values) {
      expect(await send(purpose), [isA<Fail>()]);
    }
    expect(received, hasLength(3));
    expect(secrets.readLog, hasLength(3));
  });
}
