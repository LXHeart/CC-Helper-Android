import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';
import 'voice_fakes.dart';

ModelPoolConfig _pool(String host, Map<AiCapability, String> assignments) =>
    ModelPoolConfig(
      providers: [
        for (final id in ['a', 'b'])
          PoolProvider(
            id: id,
            name: id,
            baseUrl: '$host/$id',
            protocol: AiProtocol.chatCompletions,
            models: const [
              PoolModel(id: 'speech', features: {ModelFeature.asr}),
              PoolModel(id: 'polish'),
            ],
          ),
      ],
      assignments: assignments,
    );

Future<ProviderContainer> _prepare(
  ModelPoolConfig pool, {
  Set<String> available = const {'asr', 'zipformer', 'tinyasr', 'vl'},
}) async {
  final prefs = MemorySettingsPrefs({kModelPoolPref: pool.encode()});
  final c = ProviderContainer(
    overrides: [
      settingsPrefsProvider.overrideWith((_) async => prefs),
      activeModelsProvider.overrideWith((_) async => available),
      secureSecretStoreProvider.overrideWithValue(
        FakeSecureSecretStore({
          for (final id in ['a', 'b']) '$kModelPoolSecretPrefix$id': 'test',
        }),
      ),
    ],
  );
  addTearDown(c.dispose);
  await c.read(settingsPrefsProvider.future);
  await c.read(activeModelsProvider.future);
  modelCalls.clear();
  return c;
}

void main() {
  test('定稿预热只在开始录音后执行，取消、空录音或销毁均释放', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {AiCapability.asr: 'local::asr'}),
    );
    final recorder = FakeVoiceRecorder(granted: false, audio: Uint8List(0));
    var starts = 0, releases = 0;
    final ctrl = VoiceInputController(
      recorder: recorder,
      asrClient: FakeAsrClient(),
      routing: () => c.read(voiceRoutingProvider),
      prepareRecognition: () {
        starts++;
        return () => releases++;
      },
    );
    await ctrl.press();
    expect(starts, 0);
    recorder.granted = true;
    await ctrl.press();
    expect(starts, 1);
    await ctrl.cancel();
    expect(releases, 1);
    await ctrl.press();
    await ctrl.release();
    expect(releases, 2);
    await ctrl.press();
    ctrl.dispose();
    expect(starts, 3);
    expect(releases, 3);
  });

  test('松手后取消立即释放模型，迟到定稿不再交付', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {AiCapability.asr: 'local::asr'}),
    );
    final started = Completer<void>();
    final result = Completer<String>();
    var releases = 0;
    final ctrl = VoiceInputController(
      recorder: FakeVoiceRecorder(),
      asrClient: FakeAsrClient(),
      routing: () => c.read(voiceRoutingProvider),
      prepareRecognition: () =>
          () => releases++,
      localRecognition: (_) {
        started.complete();
        return result.future;
      },
    )..onRecognized = (_) => fail('取消后不应发送');
    addTearDown(ctrl.dispose);
    await ctrl.press();
    final release = ctrl.release();
    await started.future;
    await ctrl.cancel();
    expect(releases, 1);
    result.complete('今天下午吃饭花了二十块钱 帮我记一下');
    await release;
    expect(releases, 1);
  });

  test('A 的录音不能改发给 B，下一次录音按 B 的适配配置发送，名称不决定接口', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final host = 'http://127.0.0.1:${server.port}';
    final c = await _prepare(_pool(host, {AiCapability.asr: 'a::speech'}));
    final paths = <String>[];
    server.listen((r) async {
      paths.add(r.uri.path);
      final body = await utf8.decoder.bind(r).join();
      expect(body, contains('speech'));
      r.response.write(jsonEncode({'text': '今天是晴天'}));
      await r.response.close();
    });
    final ctrl = VoiceInputController(
      recorder: FakeVoiceRecorder(),
      asrClient: c.read(asrClientProvider),
      routing: () => c.read(voiceRoutingProvider),
    );
    addTearDown(ctrl.dispose);
    await ctrl.press();
    final b = _pool(host, {AiCapability.asr: 'b::speech'});
    expect(await c.read(modelPoolProvider.notifier).save(b), isTrue);
    await ctrl.release();
    expect(ctrl.state.message, contains('已更改'));
    expect(paths, isEmpty);
    await ctrl.press();
    await ctrl.release();
    final renamed = b.copyWith(
      providers: [
        for (final p in b.providers)
          PoolProvider.fromJson({...p.toJson(), 'name': 'MiniMax mock'}),
      ],
    );
    expect(await c.read(modelPoolProvider.notifier).save(renamed), isTrue);
    await ctrl.press();
    await ctrl.release();
    expect(paths, ['/b/audio/transcriptions', '/b/audio/transcriptions']);
    expect(ctrl.state.phase, VoiceInputPhase.idle);
  });

  for (final captions in [false, true]) {
    for (final asr in ['asr', 'zipformer', 'tinyasr']) {
      test('指定 $asr 定稿，字幕开关 $captions 只改变实时显示', () async {
        final c = await _prepare(
          _pool('https://example.invalid', {
            AiCapability.asr: 'local::$asr',
            if (captions) AiCapability.captions: 'local::zipformer',
          }),
        );
        final recorder = FakeVoiceRecorder();
        final remote = FakeAsrClient();
        final live = <String?>[];
        String? result;
        var calls = 0;
        final ctrl =
            VoiceInputController(
                recorder: recorder,
                asrClient: remote,
                routing: () => c.read(voiceRoutingProvider),
                localRecognition: (_) async {
                  calls++;
                  return '取消';
                },
              )
              ..onTranscript = live.add
              ..onRecognized = (text) => result = text;
        addTearDown(ctrl.dispose);
        await ctrl.press();
        expect(recorder.emitTranscript != null, captions || asr == 'zipformer');
        recorder.emitTranscript?.call('今天有哪些待办');
        await ctrl.release();
        expect(live, captions ? ['今天有哪些待办'] : isEmpty);
        expect(result, asr == 'zipformer' ? '今天有哪些待办' : '取消');
        expect(calls, asr == 'zipformer' ? 0 : 1);
        if (asr == 'zipformer' && captions) {
          expect(
            modelCalls.value.where((c) => c.status.attempted),
            hasLength(1),
          );
          expect(
            modelCalls.value.where((c) => c.status == ModelCallStatus.reused),
            hasLength(1),
          );
        }
        expect(
          modelCalls.value.map((c) => c.operationId).toSet(),
          hasLength(1),
        );
        expect(modelCalls.value.first.operationId, startsWith('private-m'));
        expect(remote.callCount, 0);
        expect(
          modelCalls.value.where((e) => e.capability == AiCapability.captions),
          hasLength(captions ? 1 : 0),
        );
        expect(modelCalls.value.first.status, ModelCallStatus.completeCommand);
      });
    }
  }

  for (final asr in ['tinyasr', 'zipformer', 'asr']) {
    test('TinyASR 只提供字幕，最终由 $asr 整段识别', () async {
      final c = await _prepare(
        _pool('https://example.invalid', {
          AiCapability.asr: 'local::$asr',
          AiCapability.captions: 'local::tinyasr',
        }),
      );
      final recorder = FakeVoiceRecorder();
      expect(c.read(voiceRoutingProvider).streamModel, 'tinyasr');
      final remote = FakeAsrClient();
      final texts = <String?>[];
      final ctrl =
          VoiceInputController(
              recorder: recorder,
              asrClient: remote,
              routing: () => c.read(voiceRoutingProvider),
              localRecognition: (_) async => '午饭花了32块五。',
            )
            ..onRecognized = texts.add
            ..onTranscript = texts.add;
      addTearDown(ctrl.dispose);
      await ctrl.press();
      recorder.emitTranscript!('取消');
      await ctrl.release();
      expect(texts, ['取消', '午饭花了32块五']);
      expect(remote.callCount, 0);
      expect(modelCalls.value.where((c) => c.status.attempted), hasLength(2));
    });
  }

  test('仅本机时拒绝云端识别，关闭开关也不能补发', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {AiCapability.asr: 'a::speech'}),
    );
    final recorder = FakeVoiceRecorder();
    final remote = FakeAsrClient();
    var restricted = true;
    final ctrl = VoiceInputController(
      recorder: recorder,
      asrClient: remote,
      localOnly: () => restricted,
      routing: () => c.read(voiceRoutingProvider),
    );
    addTearDown(ctrl.dispose);
    await ctrl.press();
    expect(recorder.startCalls, 0);
    restricted = false;
    await ctrl.press();
    ctrl.restrictToDevice();
    await ctrl.release();
    expect(remote.callCount, 0);
    expect(modelCalls.value.first.status, ModelCallStatus.blocked);
  });

  test('仅本机和无关模型切换不会引发云端润色', () async {
    final pool = _pool('https://example.invalid', {
      AiCapability.asr: 'local::tinyasr',
      AiCapability.polish: 'a::polish',
    });
    final c = await _prepare(pool);
    final remote = FakeVoicePolisher();
    var restricted = true;
    String? result;
    final ctrl = VoiceInputController(
      recorder: FakeVoiceRecorder(),
      asrClient: FakeAsrClient(),
      polisher: remote,
      localOnly: () => restricted,
      routing: () => c.read(voiceRoutingProvider),
      localRecognition: (_) async => '周末天气怎么样',
    )..onRecognized = (t) => result = t;
    addTearDown(ctrl.dispose);
    await ctrl.press();
    restricted = false;
    await c
        .read(modelPoolProvider.notifier)
        .save(
          pool.copyWith(
            assignments: {...pool.assignments, AiCapability.text: 'b::polish'},
          ),
        );
    await ctrl.release();
    expect(result, '周末天气怎么样');
    expect(remote.callCount, 0);
  });

  test('已分配的本机整段模型不可用，字幕和其他已装模型均不得替代', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {
        AiCapability.asr: 'local::asr',
        AiCapability.captions: 'local::zipformer',
      }),
      available: {'zipformer', 'vl'},
    );
    final recorder = FakeVoiceRecorder();
    final client = FakeAsrClient();
    final ctrl = VoiceInputController(
      recorder: recorder,
      asrClient: client,
      routing: () => c.read(voiceRoutingProvider),
    );
    addTearDown(ctrl.dispose);
    await ctrl.press();
    expect(ctrl.state.phase, VoiceInputPhase.failed);
    expect(recorder.startCalls, 0);
    expect(client.callCount, 0);
  });

  for (final cloudAsr in [false, true]) {
    test('识别到明确拒绝云端时，阻断后续上传，云端识别分配 $cloudAsr', () async {
      final c = await _prepare(
        _pool('https://example.invalid', {
          AiCapability.asr: cloudAsr ? 'a::speech' : 'local::asr',
          AiCapability.captions: 'local::zipformer',
          AiCapability.polish: 'b::polish',
        }),
      );
      final recorder = FakeVoiceRecorder();
      final remote = FakeAsrClient();
      final polish = FakeVoicePolisher();
      final ctrl = VoiceInputController(
        recorder: recorder,
        asrClient: remote,
        polisher: polish,
        routing: () => c.read(voiceRoutingProvider),
        localRecognition: (_) async => '请不要用云端',
      );
      addTearDown(ctrl.dispose);
      await ctrl.press();
      recorder.emitTranscript!('请不要用云端');
      await ctrl.release();
      expect(remote.callCount, 0);
      expect(polish.callCount, 0);
      expect(modelCalls.value.first.status, ModelCallStatus.blocked);
      expect(
        modelCalls.value.first.capability,
        cloudAsr ? AiCapability.asr : AiCapability.polish,
      );
    });
  }

  test('本机润色不可改写明确拒绝云端的原文', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {
        AiCapability.asr: 'local::asr',
        AiCapability.polish: 'local::vl',
      }),
    );
    final polish = FakeVoicePolisher(text: '请用云端处理我的录音');
    String? result;
    final ctrl = VoiceInputController(
      recorder: FakeVoiceRecorder(),
      asrClient: FakeAsrClient(),
      routing: () => c.read(voiceRoutingProvider),
      localRecognition: (_) async => '仅本机处理我的录音',
      localPolisher: () => polish,
    )..onRecognized = (text) => result = text;
    addTearDown(ctrl.dispose);
    await ctrl.press();
    await ctrl.release();
    expect(result, '仅本机处理我的录音');
    expect(polish.callCount, 0);
  });

  test('字幕识别到拒绝外发，但定稿没有保留此限制时，不交给聊天', () async {
    final c = await _prepare(
      _pool('https://example.invalid', {
        AiCapability.asr: 'local::asr',
        AiCapability.captions: 'local::zipformer',
        AiCapability.polish: 'a::polish',
      }),
    );
    final recorder = FakeVoiceRecorder();
    final polish = FakeVoicePolisher();
    final ctrl = VoiceInputController(
      recorder: recorder,
      asrClient: FakeAsrClient(),
      routing: () => c.read(voiceRoutingProvider),
      localRecognition: (_) async => '请用云端',
      polisher: polish,
    )..onRecognized = (_) => fail('不应继续发送');
    addTearDown(ctrl.dispose);
    await ctrl.press();
    recorder.emitTranscript!('请不要用云端');
    await ctrl.release();
    expect(ctrl.state.phase, VoiceInputPhase.failed);
    expect(polish.callCount, 0);
  });
}
