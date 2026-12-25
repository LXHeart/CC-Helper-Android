import 'dart:convert';

import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assignments distinguish equal model ids from different providers', () {
    const config = ModelPoolConfig(
      providers: [
        PoolProvider(
          id: 'qwen',
          name: 'Qwen',
          baseUrl: 'https://qwen.example/v1',
          protocol: AiProtocol.chatCompletions,
          models: [PoolModel(id: 'vision-model')],
        ),
        PoolProvider(
          id: 'glm',
          name: 'GLM',
          baseUrl: 'https://glm.example/v1',
          protocol: AiProtocol.chatCompletions,
          models: [PoolModel(id: 'vision-model')],
        ),
      ],
      assignments: {AiCapability.vision: 'glm::vision-model'},
    );

    expect(config.providerFor(AiCapability.vision)?.id, 'glm');
    expect(config.modelFor(AiCapability.vision), 'vision-model');
    expect(config.assignmentFor(AiCapability.vision), 'glm::vision-model');
  });

  test(
    'decodes persisted settings and keeps old unqualified assignments readable',
    () {
      final config = ModelPoolConfig.decode(
        jsonEncode({
          'providers': [
            {
              'id': 'legacy',
              'name': 'MiniMax',
              'baseUrl': 'https://api.minimaxi.com/v1',
              'protocol': 'chatCompletions',
              'models': [
                {'id': 'MiniMax-M2.7'},
              ],
            },
          ],
          'assignments': {'text': 'MiniMax-M2.7'},
        }),
      );

      expect(config.providerFor(AiCapability.text)?.id, 'legacy');
      expect(config.modelFor(AiCapability.text), 'MiniMax-M2.7');
    },
  );

  test('rejects invalid json as an empty model pool', () {
    expect(ModelPoolConfig.decode('{invalid').providers, isEmpty);
  });
}
