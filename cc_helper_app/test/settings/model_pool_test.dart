import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/asr_client.dart' as asr;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';

void main() {
  test('待办 AI 选择与用途和接收方绑定，撤权后不能自动恢复', () {
    const cap = AiCapability.intent;
    final target = 'legacy::${legacyProvider.models.first.id}';
    final pool = ModelPoolConfig(
      providers: [legacyProvider],
      assignments: {cap: target},
    );
    expect(pool.withAiReminders(true).aiReminders, isFalse);
    final permitted = pool.withPermission(cap, true);
    expect(ModelPoolConfig.decode(permitted.encode()).aiReminders, isFalse);
    final active = permitted.withAiReminders(true);
    expect(ModelPoolConfig.decode(active.encode()).aiReminders, isTrue);
    expect(active.sameTargets(permitted, [cap]), isFalse);
    expect(
      active.withPermission(cap, false).withPermission(cap, true).aiReminders,
      isFalse,
    );
    expect(
      active.copyWith(assignments: {AiCapability.tools: target}).aiReminders,
      isFalse,
    );
    expect(
      active.copyWith(assignments: {cap: 'local::vl'}).aiReminders,
      isFalse,
    );
    expect(active.copyWith(rulePreferences: true).aiReminders, isTrue);
  });

  test('先创建输入框的识别客户端，再加载和切换模型，使用当次选中的供应商', () async {
    final secrets = FakeSecureSecretStore();
    final container = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(container.dispose);
    final client = container.read(asrClientProvider);
    for (final id in ['a', 'b']) {
      final config = ModelPoolConfig(
        providers: [
          PoolProvider(
            id: id,
            name: id,
            baseUrl: 'https://asr.example/v1',
            protocol: AiProtocol.chatCompletions,
            models: const [
              PoolModel(id: 'voice', features: {ModelFeature.asr}),
            ],
          ),
        ],
        assignments: {AiCapability.asr: '$id::voice'},
      );
      expect(
        await container.read(modelPoolProvider.notifier).save(config),
        isTrue,
      );
      final request = asr.AsrRequest(audio: Uint8List(12), format: 'wav');
      await expectLater(client.recognize(request), throwsA(isA<asr.NoKey>()));
      expect(secrets.readLog.last, '$kModelPoolSecretPrefix$id');
    }
  });

  test('assignments distinguish equal model ids from different providers', () {
    const config = ModelPoolConfig(
      providers: [
        PoolProvider(
          id: 'qwen',
          name: 'Qwen',
          baseUrl: 'https://qwen.example/v1',
          protocol: AiProtocol.chatCompletions,
          models: [
            PoolModel(
              id: 'vision-model',
              features: {ModelFeature.text, ModelFeature.vision},
            ),
          ],
        ),
        PoolProvider(
          id: 'glm',
          name: 'GLM',
          baseUrl: 'https://glm.example/v1',
          protocol: AiProtocol.chatCompletions,
          models: [
            PoolModel(
              id: 'vision-model',
              features: {ModelFeature.text, ModelFeature.vision},
            ),
          ],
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
          'preferences': {'text': 'cloud'},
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
