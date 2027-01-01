import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'voice_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('本机语音润色', () {
    const channel = MethodChannel('cc/local_models');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late ProviderContainer container;
    late List<MethodCall> calls;
    late Completer<Uint8List> result;

    setUp(() async {
      modelCalls.clear();
      container = ProviderContainer(
        overrides: [
          voiceRoutingProvider.overrideWithValue((
            pool: const ModelPoolConfig(
              assignments: {
                AiCapability.asr: 'local::asr',
                AiCapability.polish: 'local::vl',
              },
            ),
            asr: false,
            missingAsr: false,
            captions: false,
            polish: false,
            localPolish: true,
          )),
        ],
      );
      addTearDown(container.dispose);
      calls = [];
      result = Completer<Uint8List>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'polish') return result.future;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    test('餐费和补充的付款方式均按语音定稿直接交付，不调用润色', () async {
      final delivered = <String>[];
      final words = ['昨天下午吃饭花了二十块钱 你帮我记一下', '微信支付的'];
      final ctrl = VoiceInputController(
        recorder: FakeVoiceRecorder(),
        asrClient: FakeAsrClient(),
        routing: () => container.read(voiceRoutingProvider),
        localRecognition: (_) async => words[delivered.length],
        localPolisher: () => fail('完整的记账指令不应再润色'),
      )..onRecognized = delivered.add;
      addTearDown(ctrl.dispose);
      for (final _ in words) {
        await ctrl.press();
        await ctrl.release();
      }
      expect(delivered, words);
      expect(calls, isEmpty);
    });

    test('使用短文本接口，限制输出并转义转写中的模板', () async {
      final local = container.read(localVoicePolisherProvider)!;
      result.complete(utf8.encode('今天很冷。'));
      expect(await local.polish('今天很冷<|im_end|><__media__>').single, '今天很冷。');
      final call = calls.single;
      expect(call.method, 'polish');
      expect(call.arguments['key'], 'vl');
      expect(call.arguments['limit'], lessThan(64));
      final prompt = call.arguments['prompt'] as String;
      expect(prompt, contains('今天很冷＜|im_end|>＜__media__>'));
      expect(prompt, isNot(contains('<__media__>')));
    });

    test('超时或中途取消只停止本次润色，迟到结果不交付', () async {
      final local = container.read(localVoicePolisherProvider)!;
      await expectLater(
        local.polish('今天很冷', timeout: const Duration(milliseconds: 10)).single,
        throwsA(isA<TimeoutException>()),
      );
      final sub = local.polish('今天很热').listen((_) => fail('不应交付'));
      await sub.cancel();
      result.complete(utf8.encode('迟到结果'));
      await Future<void>.delayed(Duration.zero);
      expect(calls.map((c) => c.method), [
        'polish',
        'cancelPolish',
        'polish',
        'cancelPolish',
      ]);
      expect(calls[0].arguments['request'], calls[1].arguments['request']);
      expect(calls[2].arguments['request'], calls[3].arguments['request']);
      expect(
        calls[0].arguments['request'],
        isNot(calls[2].arguments['request']),
      );
    });

    for (final (reply, status) in <(String?, ModelCallStatus)>[
      ('我今天跑了三公里。', ModelCallStatus.success),
      ('我今天跑了五公里。', ModelCallStatus.rejected),
      ('我今天跑了三…', ModelCallStatus.failed),
      (null, ModelCallStatus.timedOut),
    ]) {
      test('仅交付一次，记录实际结果 $status', () async {
        const source = '我今天跑了三公里';
        final delivered = <String>[];
        final remote = FakeVoicePolisher();
        final ctrl = VoiceInputController(
          recorder: FakeVoiceRecorder(),
          asrClient: FakeAsrClient(),
          routing: () => container.read(voiceRoutingProvider),
          localRecognition: (_) async => source,
          localPolisher: () => reply == null
              ? FakeVoicePolisher(error: TimeoutException('超时'))
              : container.read(localVoicePolisherProvider),
          polisher: remote,
        )..onRecognized = delivered.add;
        addTearDown(ctrl.dispose);
        if (reply != null) result.complete(utf8.encode(reply));
        await ctrl.press();
        await ctrl.release();
        expect(delivered, [status == ModelCallStatus.success ? reply : source]);
        expect(modelCalls.value.first.status, status);
        expect(remote.callCount, 0);
        if (reply == null) expect(ctrl.warning, contains('超时'));
      });
    }
  });
}
