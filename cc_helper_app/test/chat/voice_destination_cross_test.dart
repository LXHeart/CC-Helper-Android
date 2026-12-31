import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';
import 'voice_fakes.dart';

class _Recorder extends FakeVoiceRecorder {
  _Recorder() : super(granted: false);
  final hasAsked = Completer<void>();
  final allow = Completer<bool>();

  @override
  Future<bool> requestPermission() {
    hasAsked.complete();
    return allow.future;
  }
}

class _Secrets extends FakeSecureSecretStore {
  final readStarted = Completer<void>();
  final allow = Completer<void>();

  @override
  Future<String> read(String key) async {
    readLog.add(key);
    if (!readStarted.isCompleted) readStarted.complete();
    await allow.future;
    return 'fixture';
  }
}

void main() {
  late ProviderContainer container;
  late MemorySettingsPrefs prefs;
  late HttpServer server;
  late _Secrets secrets;
  late List<String> paths;

  ModelPoolConfig pool(
    String id, {
    bool localAsr = false,
    bool localPolish = false,
  }) => ModelPoolConfig(
    providers: [
      for (final p in ['a', 'b'])
        PoolProvider(
          id: p,
          name: '同名',
          baseUrl: 'http://127.0.0.1:${server.port}/$p',
          protocol: AiProtocol.chatCompletions,
          models: const [
            PoolModel(
              id: 'same',
              features: {ModelFeature.text, ModelFeature.asr},
            ),
          ],
        ),
    ],
    assignments: {
      AiCapability.asr: localAsr ? 'local::asr' : '$id::same',
      AiCapability.polish: localPolish ? 'local::vl' : '$id::same',
    },
  );

  Future<void> save(ModelPoolConfig pool) async {
    expect(await container.read(modelPoolProvider.notifier).save(pool), isTrue);
  }

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    paths = [];
    server.listen((request) async {
      paths.add(request.uri.path);
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'text': '示例'}));
      await request.response.close();
    });
    secrets = _Secrets();
    prefs = MemorySettingsPrefs({kModelPoolPref: pool('a').encode()});
    container = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        secureSecretStoreProvider.overrideWithValue(secrets),
        activeModelsProvider.overrideWith(
          (_) async => {'asr', 'vl', 'zipformer'},
        ),
      ],
    );
    await container.read(settingsPrefsProvider.future);
    await container.read(activeModelsProvider.future);
  });
  tearDown(() async {
    container.dispose();
    await server.close(force: true);
  });

  VoiceInputController create(
    FakeVoiceRecorder recorder, {
    Future<String> Function()? local,
    FakeVoicePolisher? localPolisher,
  }) {
    final ctrl = VoiceInputController(
      recorder: recorder,
      asrClient: container.read(asrClientProvider),
      routing: () => container.read(voiceRoutingProvider),
      localRecognition: (_) async => local?.call(),
      localPolisher: () => localPolisher,
      polisher: container.read(voicePolisherProvider),
    );
    addTearDown(ctrl.dispose);
    return ctrl;
  }

  test('等待录音权限时更换分配，既不启麦也不上传', () async {
    final recorder = _Recorder();
    final ctrl = create(recorder);
    final pressing = ctrl.press();
    await recorder.hasAsked.future;
    await save(pool('b'));
    recorder.allow.complete(true);
    await pressing;
    expect(recorder.startCalls, 0);
    expect(ctrl.state.phase, VoiceInputPhase.failed);
    expect(secrets.readLog, isEmpty);
    expect(paths, isEmpty);
  });

  for (final polish in [true, false]) {
    test('等待${polish ? '润色' : '识别'}密钥时取消，后续请求数为零', () async {
      await save(pool('a', localAsr: polish));
      final ctrl = create(FakeVoiceRecorder(), local: () async => '今天的天气怎么样');
      var delivered = false;
      ctrl.onRecognized = (_) => delivered = true;
      await ctrl.press();
      final release = ctrl.release();
      await secrets.readStarted.future.timeout(const Duration(seconds: 3));
      await ctrl.cancel();
      secrets.allow.complete();
      await release;
      expect(paths, isEmpty);
      expect(delivered, isFalse);
    });

    test('等待${polish ? '润色' : '识别'}密钥期间切换同名模型再切回，停止发送', () async {
      await save(pool('a', localAsr: polish));
      final ctrl = create(FakeVoiceRecorder(), local: () async => '今天的天气怎么样');
      await ctrl.press();
      final release = ctrl.release();
      await secrets.readStarted.future.timeout(const Duration(seconds: 3));
      await save(pool('b', localAsr: polish));
      await save(pool('a', localAsr: polish));
      secrets.allow.complete();
      await release;
      expect(ctrl.state.phase, VoiceInputPhase.failed);
      expect(secrets.readLog, ['${kModelPoolSecretPrefix}a']);
      expect(paths, isEmpty);
    });
  }
  test('本机识别期间修改云端润色分配，不能向任一目标发送转写文字', () async {
    await save(pool('a', localAsr: true));
    final started = Completer<void>();
    final release = Completer<String>();
    final ctrl = create(
      FakeVoiceRecorder(),
      local: () {
        started.complete();
        return release.future;
      },
    );
    await ctrl.press();
    final finishing = ctrl.release();
    await started.future;
    await save(pool('b', localAsr: true));
    release.complete('今天的天气怎么样');
    await finishing;
    expect(ctrl.state.phase, VoiceInputPhase.failed);
    expect(secrets.readLog, isEmpty);
    expect(paths, isEmpty);
  });
  test('要求仅在本机处理的原文不可被润色改写后发往云端', () async {
    await save(pool('a', localAsr: true, localPolish: true));
    const source = '仅本机讨论今天的计划';
    final ctrl = create(
      FakeVoiceRecorder(),
      local: () async => source,
      localPolisher: FakeVoicePolisher(text: '讨论今天的计划'),
    );
    String? received;
    ctrl.onRecognized = (value) => received = value;
    await ctrl.press();
    await ctrl.release();
    expect(received, isNotNull);
    expect(refusesCloud(received!), isTrue);
    expect(paths, isEmpty);
  });
  for (final local in [false, true]) {
    test('中间字幕要求仅本机、定稿漏掉该要求时，拦截${local ? '交付和润色' : '云端识别'}', () async {
      final config = pool('a', localAsr: local);
      await save(
        config.copyWith(
          assignments: {
            ...config.assignments,
            AiCapability.captions: 'local::zipformer',
          },
        ),
      );
      final recorder = FakeVoiceRecorder();
      final ctrl = create(recorder, local: () async => '讨论今天的计划');
      ctrl.onRecognized = (_) => fail('不应交付');
      await ctrl.press();
      recorder.emitTranscript!('仅本机讨论今天的计划');
      recorder.emitTranscript!('讨论今天的计划');
      secrets.allow.complete();
      await ctrl.release();
      expect(ctrl.state.phase, VoiceInputPhase.failed);
      expect(ctrl.state.message, contains(local ? '不一致' : '未上传'));
      expect(secrets.readLog, isEmpty);
      expect(paths, isEmpty);
    });
  }
  for (final cloudAsr in [false, true]) {
    test('只有旧单密钥和旧语音开关 $cloudAsr 时不得自动分配识别和润色', () async {
      prefs = MemorySettingsPrefs({SettingsPrefKeys.cloudAsr: cloudAsr});
      await container.refresh(settingsPrefsProvider.future);
      secrets.seed(kSecureApiKey, 'fixture');
      final route = container.read(voiceRoutingProvider);
      expect(route.asr, isFalse);
      expect(route.polish, isFalse);
      expect(route.missingAsr, isTrue);
      final recorder = FakeVoiceRecorder();
      final ctrl = create(recorder);
      await ctrl.press();
      expect(recorder.startCalls, 0);
      expect(secrets.readLog, isEmpty);
      expect(paths, isEmpty);
    });
  }
  test('旧版分配只有明确云端才可转成独立云识别，不带入自动润色', () async {
    final old = pool('a').toJson();
    for (final mode in ['local', 'cloud', 'auto']) {
      final migrated = ModelPoolConfig.decode(
        jsonEncode({
          ...old,
          'routingVersion': 2,
          'preferences': {'asr': mode, 'polish': 'auto'},
          'providers': [
            for (final p in pool('a').providers)
              {
                ...p.toJson(),
                'models': [
                  {'id': 'same', 'enabled': true},
                ],
              },
          ],
        }),
      );
      await save(migrated);
      final route = container.read(voiceRoutingProvider);
      expect(route.asr, mode == 'cloud');
      expect(route.missingAsr, mode == 'auto');
      expect(route.polish, isFalse);
      expect(route.captions, isFalse);
    }
  });
}
