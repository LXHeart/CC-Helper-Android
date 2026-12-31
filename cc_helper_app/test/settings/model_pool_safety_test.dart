import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';

class _PendingSecret extends FakeSecureSecretStore {
  final started = Completer<void>();
  final release = Completer<String?>();
  @override
  Future<String?> read(String key) {
    readLog.add(key);
    started.complete();
    return release.future;
  }
}

void main() {
  PoolProvider provider(
    String id, {
    bool enabled = true,
    AiProtocol protocol = AiProtocol.chatCompletions,
  }) => PoolProvider(
    id: id,
    name: id,
    baseUrl: 'http://127.0.0.1:1/$id',
    protocol: protocol,
    models: [
      PoolModel(
        id: 'same',
        enabled: enabled,
        features: ModelFeature.values.toSet(),
      ),
    ],
  );
  final original = ModelPoolConfig(
    providers: [provider('a'), provider('b')],
    assignments: const {AiCapability.text: 'a::same'},
  );
  test('同名模型、停用与重新启用不会改发或复活原绑定', () {
    final ambiguous = original.copyWith(
      assignments: {AiCapability.text: 'same'},
    );
    expect(ambiguous.providerFor(AiCapability.text), isNull);
    final changed = [provider('a', enabled: false), provider('b')];
    expect(
      ambiguous.copyWith(providers: changed).providerFor(AiCapability.text),
      isNull,
    );
    final disabled = ModelPoolConfig.decode(
      original.copyWith(providers: changed).encode(),
    );
    expect(disabled.assignments, isEmpty);
    expect(
      disabled
          .copyWith(providers: original.providers)
          .hasCloudModel(AiCapability.text),
      isFalse,
    );
    expect(
      ModelPoolConfig.decode(original.copyWith(providers: []).encode())
          .needsLegacyChoice,
      isFalse,
    );
  });

  test('新版配置缺失供应商标识时不猜测收件方', () {
    final invalid = jsonEncode({
      'routingVersion': 3,
      'providers': [provider('a').toJson()],
      'assignments': {'text': 'same'},
    });
    expect(
      ModelPoolConfig.decode(invalid).assignmentFor(AiCapability.text),
      isNull,
    );
  });

  test('旧自动分配待确认，显式选择和自定义窗口保留，旧默认参数升级', () {
    ModelPoolConfig migrated(int window) => ModelPoolConfig.decode(
      jsonEncode({
        'routingVersion': 2,
        'providers': [
          {
            ...provider('a').toJson(),
            'contextWindow': window,
            'compressionThreshold': 200,
            'models': [
              {'id': 'same'},
            ],
          },
        ],
        'preferences': {
          'text': 'auto',
          'asr': 'cloud',
          'vision': 'cloud',
          'polish': 'local',
        },
        'assignments': {
          'text': 'a::same',
          'asr': 'same',
          'vision': 'a::same',
          'polish': 'a::same',
        },
      }),
    );
    final pool = migrated(272);
    expect(pool.assignmentFor(AiCapability.text), isNull);
    expect(pool.assignmentFor(AiCapability.asr), 'a::same');
    expect(pool.assignmentFor(AiCapability.vision), 'a::same');
    expect(pool.localFor(AiCapability.polish), 'vl');
    expect(pool.supports(AiCapability.tools, 'a::same'), isFalse);
    expect(pool.providers.single.contextWindow, kDefaultContextWindow);
    expect(
      pool.providers.single.compressionThreshold,
      kDefaultCompressionThreshold,
    );
    expect(migrated(1200).providers.single.contextWindow, 1200);
    expect(migrated(1200).providers.single.compressionThreshold, 200);
    expect(ModelPoolConfig.decode(pool.encode()).assignments, pool.assignments);
  });

  test('未迁移的旧单密钥和旧开关只供展示，不能自动变成外发授权', () async {
    final legacy = ModelPoolConfig.read(MemorySettingsPrefs());
    expect(legacy.needsLegacyChoice, isTrue);
    final shown = legacy.withLegacyProvider(asr: true);
    expect(shown.providers.single.models.last.id, 'asr-1.0');
    for (final cap in AiCapability.values) {
      expect(legacy.hasCloudModel(cap), isFalse);
      expect(shown.assignmentFor(cap), isNull);
    }
    final secrets = FakeSecureSecretStore();
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => MemorySettingsPrefs()),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    final event = await c
        .read(poolLlmClientProvider)
        .chat(
          const LlmRequest(
            model: 'ignored',
            messages: [ChatMessage(role: 'user', content: '模拟问题')],
          ),
        )
        .single;
    expect(event, isA<Fail>());
    expect(secrets.readLog, isEmpty);
    for (final raw in [
      '{}',
      '{invalid',
      '',
      '{"routingVersion":4}',
      legacy.encode(),
    ]) {
      expect(ModelPoolConfig.decode(raw).needsLegacyChoice, isFalse);
    }
    expect(
      ModelPoolConfig.decode(
        null,
        protectLegacy: true,
      ).hasCloudModel(AiCapability.text),
      isFalse,
    );
  });

  test('能力声明还必须与本机运行时或供应商协议兼容', () {
    final pool = ModelPoolConfig(
      providers: [provider('a', protocol: AiProtocol.googleInteractions)],
    );
    for (final cap in [
      AiCapability.asr,
      AiCapability.vision,
      AiCapability.tools,
      AiCapability.pdf,
      AiCapability.receipt,
      AiCapability.semantic,
    ]) {
      expect(pool.supports(cap, 'a::same'), isFalse);
    }
    expect(pool.supports(AiCapability.text, 'a::same'), isTrue);
    expect(pool.supports(AiCapability.captions, 'local::zipformer'), isTrue);
    expect(pool.supports(AiCapability.captions, 'local::asr'), isFalse);
    expect(pool.supports(AiCapability.semantic, 'local::bge'), isTrue);
    expect(pool.supports(AiCapability.intent, 'local::bge'), isFalse);
    expect(pool.supports(AiCapability.review, 'local::vl'), isTrue);
    expect(pool.supports(AiCapability.preference, 'a::same'), isTrue);
  });

  test('取到密钥后再次检查资料授权，授权已撤销时终止请求', () async {
    final prefs = MemorySettingsPrefs({kModelPoolPref: original.encode()});
    final secrets = FakeSecureSecretStore({
      '${kModelPoolSecretPrefix}a': 'fixture',
    });
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    var checks = 0;
    final result = await c
        .read(poolLlmClientProvider)
        .chat(
          LlmRequest(
            capability: AiCapability.text,
            model: 'ignored',
            pinnedPool: c.read(modelPoolProvider),
            messages: const [ChatMessage(role: 'user', content: '模拟问题')],
            beforeDispatch: () async {
              if (secrets.readLog.length == 1) checks++;
              throw StateError('资料授权已被撤销');
            },
          ),
        )
        .single;
    expect(checks, 1);
    expect((result as Fail).error, isA<OutboundBlocked>());
  });

  test('读取密钥时取消，既不启动发送也不把取消计入调用次数', () async {
    final prefs = MemorySettingsPrefs({kModelPoolPref: original.encode()});
    final secrets = _PendingSecret();
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    var sends = 0;
    final sub = c
        .read(poolLlmClientProvider)
        .chat(
          LlmRequest(
            model: '',
            operationId: 'cancel-pending',
            capability: AiCapability.text,
            beforeDispatch: () async {
              sends++;
            },
            messages: const [ChatMessage(role: 'user', content: 'fixture')],
          ),
        )
        .listen((_) => fail('取消不应产生回复'));
    await secrets.started.future;
    await sub.cancel();
    secrets.release.complete('fixture');
    await Future<void>.delayed(Duration.zero);
    expect(sends, 0);
    final call = modelCalls.value
        .where((c) => c.operationId == 'cancel-pending')
        .single;
    expect(call.status, ModelCallStatus.skipped);
    expect(call.status.attempted, isFalse);
  });

  test('读取密钥期间修改地址、恢复原配置，旧请求仍在出站前拦截', () async {
    final prefs = MemorySettingsPrefs({kModelPoolPref: original.encode()});
    final secrets = _PendingSecret();
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    final client = c.read(poolLlmClientProvider);
    final request = LlmRequest(
      model: 'ignored',
      capability: AiCapability.text,
      pinnedPool: c.read(modelPoolProvider),
      messages: const [ChatMessage(role: 'user', content: '模拟问题')],
    );
    final first = client.chat(request).single;
    await secrets.started.future;
    final changed = original.copyWith(
      providers: [
        PoolProvider.fromJson({
          ...provider('a').toJson(),
          'baseUrl': 'http://127.0.0.1:1/new',
        }),
      ],
    );
    final notifier = c.read(modelPoolProvider.notifier);
    expect(await notifier.save(changed), isTrue);
    expect(await notifier.save(original), isTrue);
    secrets.release.complete('fixture');
    expect((await first as Fail).error, isA<OutboundBlocked>());
    expect(
      (await client.chat(request).single as Fail).error,
      isA<OutboundBlocked>(),
    );
    expect(secrets.readLog, ['${kModelPoolSecretPrefix}a']);
  });
}
