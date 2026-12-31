import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_pool_service.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';

const _provider = PoolProvider(
  id: 'p',
  name: '示例',
  baseUrl: 'http://127.0.0.1:1',
  protocol: AiProtocol.chatCompletions,
  models: [
    PoolModel(id: 'alpha'),
    PoolModel(id: 'beta', features: {ModelFeature.text, ModelFeature.usage}),
  ],
);
const List<AiCapability> _private = [
  AiCapability.preference,
  AiCapability.intent,
  AiCapability.memoryClassify,
];

void main() {
  for (final version in [2, 3]) {
    test('升级模型配置 v$version 保留目标，区分独立 ASR，不猜测用量或授权', () {
      final raw = jsonEncode({
        'routingVersion': version,
        'providers': [
          {
            ..._provider.toJson(),
            'models': [
              {
                'id': 'voice',
                if (version == 3) 'features': ['text', 'asr'],
              },
              {'id': 'alpha'},
            ],
          },
        ],
        'assignments': {
          'text': 'p::alpha',
          'asr': 'p::voice',
          'preference': 'p::alpha',
        },
        'preferences': {'text': 'cloud', 'asr': 'cloud'},
      });
      final pool = ModelPoolConfig.decode(ModelPoolConfig.decode(raw).encode());
      expect(pool.assignmentFor(AiCapability.text), 'p::alpha');
      expect(pool.assignmentFor(AiCapability.asr), 'p::voice');
      expect(pool.supports(AiCapability.text, 'p::voice'), isFalse);
      for (final cap in _private) {
        expect(pool.supports(cap, 'p::alpha'), isTrue);
        expect(pool.supports(cap, 'local::vl'), isTrue);
        expect(pool.permits(cap), isFalse);
      }
      for (final cap in [AiCapability.review, AiCapability.opener]) {
        expect(pool.supports(cap, 'local::vl'), isTrue);
        expect(pool.supports(cap, 'p::alpha'), isFalse);
        expect(
          pool.unavailableReason(
            cap,
            pool.providers.single,
            pool.providers.single.models.last,
          ),
          contains('用量回执'),
        );
      }
      expect(pool.supports(AiCapability.captions, 'local::tinyasr'), isTrue);
      expect(pool.supports(AiCapability.asr, 'local::tinyasr'), isTrue);
    });
  }
  test('云端授权按功能绑定模型、供应商地址与协议，不能恢复旧许可', () {
    final original = ModelPoolConfig(
      providers: const [_provider],
      assignments: {for (final cap in _private) cap: 'p::alpha'},
    );
    for (final cap in _private) {
      final allowed = ModelPoolConfig.decode(
        original.withPermission(cap, true).encode(),
      );
      expect(allowed.permits(cap), isTrue);
      expect(_private.where(allowed.permits), [cap]);
      expect(original.sameTargets(allowed, [cap]), isFalse);
      final moved = allowed.copyWith(assignments: {cap: 'p::beta'});
      expect(moved.permits(cap), isFalse);
      expect(
        moved.copyWith(assignments: allowed.assignments).permits(cap),
        isFalse,
      );
      for (final change in [
        {'baseUrl': 'https://other.invalid'},
        {'protocol': 'responses'},
      ]) {
        expect(
          allowed
              .copyWith(
                providers: [
                  PoolProvider.fromJson({..._provider.toJson(), ...change}),
                ],
              )
              .permits(cap),
          isFalse,
        );
      }
    }
  });
  test('未授权或直接借用后台模型时不读取密钥、不发送', () async {
    final pool = ModelPoolConfig(
      providers: const [_provider],
      assignments: {
        for (final cap in [
          ..._private,
          AiCapability.review,
          AiCapability.opener,
        ])
          cap: 'p::beta',
      },
    );
    final secrets = FakeSecureSecretStore();
    final c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith(
          (_) async => MemorySettingsPrefs({kModelPoolPref: pool.encode()}),
        ),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    for (final cap in pool.assignments.keys) {
      final event = await c
          .read(poolLlmClientProvider)
          .chat(
            LlmRequest(
              model: '',
              capability: cap,
              messages: const [ChatMessage(role: 'user', content: 'fixture')],
            ),
          )
          .single;
      expect(event, isA<Fail>());
      expect(modelCalls.value.first.status, ModelCallStatus.blocked);
    }
    expect(secrets.readLog, isEmpty);
  });
  test('模拟请求只用固定样本，验证真实流式、合成图片、结构化工具、预算用量和静音接口', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      final response = request.response;
      response.headers.contentType = ContentType.json;
      final body = await const Utf8Decoder(allowMalformed: true)
          .bind(request)
          .join();
      if (request.uri.path.endsWith('/transcriptions')) {
        expect(body, contains('silence.wav'));
        response.write('{"text":""}');
      } else {
        final data = jsonDecode(body) as Map<String, Object?>;
        expect(data['model'], 'alpha');
        if (data['stream'] == false) {
          response.write(
            '{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"OK"}}],"usage":{"prompt_tokens":12,"completion_tokens":7,"total_tokens":19}}',
          );
        } else {
          response.headers.contentType = ContentType('text', 'event-stream');
          final tool = data.containsKey('tools');
          final delta = tool
              ? {
                  'tool_calls': [
                    {
                      'index': 0,
                      'id': 'synthetic',
                      'function': {
                        'name': 'cc_probe',
                        'arguments': '{"value":7}',
                      },
                    },
                  ],
                }
              : {
                  'content': body.contains('data:image/png;base64,')
                      ? 'blue'
                      : 'OK',
                };
          final frame = jsonEncode({
            'choices': [
              {'delta': delta, 'finish_reason': tool ? 'tool_calls' : 'stop'},
            ],
          });
          response.write('data: $frame\n\ndata: [DONE]\n\n');
        }
      }
      await response.close();
    });
    final result = await ModelPoolService().detect(
      provider: PoolProvider.fromJson({
        ..._provider.toJson(),
        'baseUrl': 'http://127.0.0.1:${server.port}',
      }),
      model: 'alpha',
      key: 'fixture',
      cancelToken: CancelToken(),
    );
    expect(paths, [
      ...List.filled(4, '/chat/completions'),
      '/audio/transcriptions',
    ]);
    expect(result.verified, ModelFeature.values.toSet());
    expect(result.unsupported, isEmpty);
  });
  test('取消检测不会再发后续探针', () async {
    final cancel = CancelToken();
    final dio = Dio();
    var requests = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests++;
          cancel.cancel();
          handler.reject(cancel.cancelError!);
        },
      ),
    );
    await expectLater(
      ModelPoolService(dio: dio).detect(
        provider: _provider,
        model: 'alpha',
        key: 'fixture',
        cancelToken: cancel,
      ),
      throwsA(isA<DioException>()),
    );
    expect(requests, 1);
  });
  test('只调整无关能力时保留请求，主动撤销或还原分配都使旧请求失效', () async {
    const original = ModelPoolConfig(
      providers: [_provider],
      assignments: {AiCapability.text: 'p::beta'},
    );
    final prefs = MemorySettingsPrefs({kModelPoolPref: original.encode()});
    final c = ProviderContainer(
      overrides: [settingsPrefsProvider.overrideWith((_) async => prefs)],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    final notifier = c.read(modelPoolProvider.notifier);
    final before = c.read(modelPoolProvider);
    await notifier.save(
      original.copyWith(
        assignments: {
          ...original.assignments,
          AiCapability.captions: 'local::tinyasr',
        },
      ),
    );
    expect(
      before.sameTargets(c.read(modelPoolProvider), [AiCapability.text]),
      isTrue,
    );
    expect(
      before.sameTargets(c.read(modelPoolProvider), [AiCapability.captions]),
      isFalse,
    );
    await notifier.save(original.copyWith(assignments: {}));
    await notifier.save(original);
    expect(
      before.sameTargets(c.read(modelPoolProvider), [AiCapability.text]),
      isFalse,
    );
  });
}
