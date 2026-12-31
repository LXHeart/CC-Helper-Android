// ============================================================================
// test/chat/voice_input_test.dart —— 「按住说话」流程控制器单测
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（CHAT-AC-22/27/28/30）
//       + AD-012 ⑫（60s 自动收尾）
//
// 【覆盖】
//   · 权限：未授权 → 申请；**被拒 → 不碰麦克风**（不录音、不发请求）；
//   · 60s 计时：到点**自动收尾**（无需松手）→ 整段照常送识别并回填；
//     59.9s 未到点 → 仍在录音（**不触达** TooLong 前置）；
//   · 识别失败**十个错误类**逐类断言：**如实提示 + 不回填 + 不入流**；
//   · 手势中断 → **丢弃本次录音**（不发识别请求）。
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:cc_helper_app/ai/asr_client.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import 'voice_fakes.dart';

/// 一段有内容的音频。
Uint8List _audio() => Uint8List.fromList(<int>[1, 2, 3, 4]);

void main() {
  group('权限流（CHAT-AC-27）', () {
    test('未授权 → 申请授权；被拒 → **不录音、不发请求**，提示去开启', () async {
      final recorder = FakeVoiceRecorder(granted: false);
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();

      expect(recorder.requestCalls, 1, reason: '首次使用应弹系统权限框');
      expect(recorder.startCalls, 0, reason: '未授权**不碰麦克风**');
      expect(asr.callCount, 0, reason: '未授权不发任何识别请求');
      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.permissionDenied, isTrue);
      expect(controller.state.message, ChatCopy.voiceBlockedPermission);
      controller.dispose();
    });

    test('已授权 → 直接开始录音（不弹框）', () async {
      final recorder = FakeVoiceRecorder(granted: true);
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();

      expect(recorder.requestCalls, 0);
      expect(recorder.startCalls, 1);
      expect(controller.state.phase, VoiceInputPhase.recording);
      controller.dispose();
    });

    test('麦克风启动失败 → 如实提示（不假装成功）', () async {
      final recorder = FakeVoiceRecorder()..startError = StateError('boom');
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();

      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.message, ChatCopy.voiceRecordFailed);
      expect(asr.callCount, 0);
      controller.dispose();
    });
  });

  group('60s 计时自动收尾（AD-012 ⑫ / CHAT-AC-30）', () {
    test('默认上限 = 60 秒', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: FakeAsrClient(),
        timerFactory: clock.factory,
      );
      await controller.press();
      expect(clock.timer!.duration, const Duration(seconds: 60));
      controller.dispose();
    });

    // ⚠️ **F6（review-testing-b5）**：本例断言的是「**计时入参原样透传** +
    //   未到点不收尾」，**不是**真实 59.9s 时序边界（假时钟不推进真实时间）。
    //   时序侧由「到点 fire 恰一次 → 自动收尾」用例承担。
    test('计时入参原样透传（59.9s 档位）→ 未到点不收尾', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        maxDuration: const Duration(milliseconds: 59900),
        timerFactory: clock.factory,
      );
      await controller.press();
      expect(clock.timer!.duration, const Duration(milliseconds: 59900));
      expect(controller.state.phase, VoiceInputPhase.recording);
      expect(asr.callCount, 0, reason: '未到点不发识别请求');
      controller.dispose();
    });

    test('到点自动收尾（**无需松手**）→ 识别、整理后交付一次', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
        timerFactory: clock.factory,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      clock.timer!.fire();
      await pumpEventQueue();

      expect(recorder.stopCalls, 1, reason: '到点自动停录');
      expect(asr.callCount, 1, reason: '整段照常送识别');
      expect(asr.received, _audio());
      expect(filled, <String>['记一笔午餐 35'], reason: '整理结果交付一次');
      expect(polisher.callCount, 1);
      expect(controller.state.phase, VoiceInputPhase.idle);
      expect(controller.state.message, ChatCopy.voicePolishedAndSent);
      controller.dispose();
    });

    test('到点自动收尾：**60s 客户端先行截断 → 不触达上游 500s 上限**', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        timerFactory: clock.factory,
      );
      await controller.press();
      clock.timer!.fire();
      await pumpEventQueue();
      // 采集侧上限 60s ≪ 上游 500s → 上游只会回正常结果，不会是「超限」类错误。
      expect(asr.callCount, 1);
      expect(controller.state.phase, VoiceInputPhase.idle);
      expect(controller.state.message, ChatCopy.voicePolishedAndSent);
      controller.dispose();
    });
  });

  group('识别结果流转（CHAT-AC-22 / AD-011 ②）', () {
    test('成功 → 识别后整理并交付一次（不保留确认步骤）', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '嗯，寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(polisher.callCount, 1);
      expect(delivered, <String>['记一笔午餐 35']);
      expect(controller.state.message, ChatCopy.voicePolishedAndSent);
      controller.dispose();
    });

    test('空文本 → 「没听清」（不是服务坏了）', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '   ');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      await controller.release();

      expect(filled, isEmpty);
      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.message, ChatCopy.voiceNoValidSpeech);
      controller.dispose();
    });

    test('没录到音频（0 字节）→ 「没听清」，不发识别请求', () async {
      final recorder = FakeVoiceRecorder(audio: Uint8List(0));
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();
      await controller.release();

      expect(asr.callCount, 0, reason: '没有音频就不该发识别请求');
      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.message, ChatCopy.voiceNoValidSpeech);
      controller.dispose();
    });
  });

  group('语音整理降级与安全校验', () {
    test('整理失败 → 本地清理后交付', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '嗯，记一笔午餐 35');
      final polisher = FakeVoicePolisher()..error = StateError('offline');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(delivered, <String>['记一笔午餐 35']);
      expect(controller.state.message, ChatCopy.voicePolishedAndSent);
      controller.dispose();
    });

    test('整理中 dispose → 取消整理且不回调', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35')
        ..gate = Completer<void>();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      unawaited(controller.release());
      await pumpEventQueue();
      expect(controller.state.phase, VoiceInputPhase.polishing);

      controller.dispose();
      polisher.gate!.complete();
      await pumpEventQueue();

      expect(delivered, isEmpty);
    });

    test('只含标点和语气词 → 没听清', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: FakeAsrClient(text: '嗯，啊……。'),
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(delivered, isEmpty);
      expect(controller.state.message, ChatCopy.voiceNoValidSpeech);
      controller.dispose();
    });

    test('整理稿破坏金额小数 → 拒绝模型稿并交付保留金额的本地稿', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: FakeAsrClient(text: '记一笔午饭 52.5 元'),
        polisher: FakeVoicePolisher(text: '记一笔午饭 52 元'),
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(delivered, <String>['记一笔午饭 52.5 元']);
      controller.dispose();
    });

    test('整理稿丢失否定词 → 拒绝模型稿并交付本地清理稿', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: FakeAsrClient(text: '不要删除物品'),
        polisher: FakeVoicePolisher(text: '删除物品'),
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(delivered, <String>['不要删除物品']);
      controller.dispose();
    });

    test('整理稿挪否定、换宾语或拆并列动作时只交付一次原稿', () async {
      const samples = <(String, String)>[
        ('牛奶不新鲜了删除牛奶', '牛奶新鲜了删除牛奶不要'),
        ('不要用力删除牛奶', '不要用力。删除牛奶。'),
        ('不要删除牛奶删除鸡蛋', '不要删除鸡蛋，删除牛奶'),
        ('不要修改或删除记录', '不要修改，或删除记录'),
      ];
      for (final (source, polished) in samples) {
        final polisher = FakeVoicePolisher(text: polished);
        final controller = VoiceInputController(
          useCloud: () => true,
          recorder: FakeVoiceRecorder(audio: _audio()),
          asrClient: FakeAsrClient(text: source),
          polisher: polisher,
        );
        final delivered = <String>[];
        controller.onRecognized = delivered.add;
        await controller.press();
        await controller.release();
        expect(polisher.callCount, 1);
        expect(delivered, <String>[source], reason: '$source → $polished');
        expect(controller.state.phase, VoiceInputPhase.idle);
        controller.dispose();
      }
    });

    test('整理结果超过 2000 字 → 标记为超限草稿并交付', () async {
      final longText = '请记录${'物品' * 1000}';
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: FakeVoiceRecorder(audio: _audio()),
        asrClient: FakeAsrClient(text: longText),
        polisher: FakeVoicePolisher(text: longText),
      );
      final delivered = <String>[];
      controller.onRecognized = delivered.add;

      await controller.press();
      await controller.release();

      expect(controller.transcriptTooLong, isTrue);
      expect(controller.state.message, ChatCopy.voiceTooLongFilled);
      expect(delivered.single, longText);
      controller.dispose();
    });
  });

  group('识别失败 · 十个错误类逐类断言（CHAT-AC-28）', () {
    /// 跑一次失败，断言「如实提示 + 不回填」。
    Future<void> expectFailure(AsrError error, String expectedCopy) async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient()..error = error;
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      await controller.release();

      expect(filled, isEmpty, reason: '失败不得回填（不猜值）');
      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.message, expectedCopy);
      controller.dispose();
    }

    test('NoKey → 鉴权类文案', () async {
      await expectFailure(const NoKey(), ChatCopy.voiceAuthFailed);
    });

    test('Auth → 鉴权类文案', () async {
      await expectFailure(const Auth(), ChatCopy.voiceAuthFailed);
    });

    test('Network → 网络类文案', () async {
      await expectFailure(const Network(), ChatCopy.voiceNetworkFailed);
    });

    test('Timeout → 超时文案', () async {
      await expectFailure(const Timeout(), ChatCopy.voiceTimeoutFailed);
    });

    test('NoValidSpeech → 没听清文案', () async {
      await expectFailure(const NoValidSpeech(), ChatCopy.voiceNoValidSpeech);
    });

    test('TooLong → 超限文案', () async {
      await expectFailure(const TooLong(), ChatCopy.voiceLimitFailed);
    });

    test('PayloadTooLarge → 超限文案', () async {
      await expectFailure(const PayloadTooLarge(), ChatCopy.voiceLimitFailed);
    });

    test('HttpOther → 其它文案', () async {
      await expectFailure(const HttpOther(500), ChatCopy.voiceFailed);
    });

    test('HttpOther(429 / 2056：限流或套餐用量到上限) → 额度文案，不劝重说', () async {
      await expectFailure(const HttpOther(429), ChatCopy.voiceRateLimited);
      await expectFailure(const HttpOther(2056), ChatCopy.voiceRateLimited);
    });

    test('HttpOther(402 / 1008：余额不足) → 余额文案', () async {
      await expectFailure(const HttpOther(402), ChatCopy.voiceBalanceFailed);
      await expectFailure(const HttpOther(1008), ChatCopy.voiceBalanceFailed);
    });

    test('BadResponse → 其它文案', () async {
      await expectFailure(const BadResponse(), ChatCopy.voiceFailed);
    });

    test('Unknown → 其它文案', () async {
      await expectFailure(const Unknown(), ChatCopy.voiceFailed);
    });

    test('非 AsrError 的意外异常 → 其它文案（不崩、不静默）', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient()..error = StateError('boom');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();
      await controller.release();

      expect(controller.state.phase, VoiceInputPhase.failed);
      expect(controller.state.message, ChatCopy.voiceFailed);
      controller.dispose();
    });
  });

  group('D-B5-01（C1 · P1）· 生命周期守卫', () {
    test('识别在途时 dispose → 识别完成**不触发回调**、不抛', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      // 挂起识别 → 复现「识别在途」窗口（D-B5-01 的触发面）。
      asr.gate = Completer<void>();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      unawaited(controller.release()); // 识别在途（挂起）
      await pumpEventQueue();
      expect(asr.callCount, 1, reason: '识别请求已在途');

      controller.dispose(); // 组件销毁
      asr.completeGate(); // 在途识别回来
      await pumpEventQueue();

      expect(filled, isEmpty, reason: 'dispose 后不得再回调（否则写已释放控件）');
    });

    test('recognizing 状态监听器重入 dispose → 不发 ASR 且擦除音频', () async {
      final retained = _audio();
      final recorder = FakeVoiceRecorder(audio: retained);
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      controller.addListener(() {
        if (controller.state.phase == VoiceInputPhase.recognizing) {
          controller.dispose();
        }
      });
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = oldHandler);

      await controller.press();
      await controller.release();

      expect(asr.callCount, 0, reason: '同步 dispose 后不得发起 ASR');
      expect(retained, everyElement(0), reason: '流程放弃时音频必须擦除');
    });

    test('dispose 后识别完成：不抛 FlutterError（回调指向已销毁界面）', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      asr.gate = Completer<void>();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      var called = 0;
      controller.onRecognized = (String _) => called += 1;

      await controller.press();
      unawaited(controller.release());
      await pumpEventQueue();
      controller.dispose();
      // 让在途识别回来（dispose 之后）。
      asr.completeGate();
      await pumpEventQueue();

      expect(called, 0, reason: 'dispose 后回调必须被清空/拦截');
    });
  });

  group('D-B5-02（C2 · P2）· 收尾重入闸', () {
    test('60s 自动收尾与松手同拍 → 只走一路（stop 只调一次）', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
        timerFactory: clock.factory,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      // 自动收尾与用户松手**同拍**：两个 release() 并发进入。
      final auto = controller.release();
      final manual = controller.release();
      await Future.wait(<Future<void>>[auto, manual]);
      await pumpEventQueue();

      expect(recorder.stopCalls, 1, reason: '同一段录音只允许一路 stop');
      expect(asr.callCount, 1, reason: '只发一次识别请求');
      expect(polisher.callCount, 1, reason: '只发一次整理请求');
      expect(filled.length, 1, reason: '只交付一次');
      controller.dispose();
    });

    test('连续两次 release() → 只走一路（审查席复现口径：stopCalls == 2 → 1）', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      await controller.press();
      await controller.release();
      await controller.release();
      await pumpEventQueue();

      expect(recorder.stopCalls, 1);
      expect(asr.callCount, 1);
      controller.dispose();
    });

    test('自动收尾与松手同拍 → 成功交付不被「没听清」覆盖', () async {
      final clock = FakeVoiceClock();
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient(text: '寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
        polisher: polisher,
        timerFactory: clock.factory,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      // 模拟「到点自动收尾」与「用户抬手」撞在一起。
      clock.timer!.fire();
      await controller.release();
      await pumpEventQueue();

      expect(filled, <String>['记一笔午餐 35'], reason: '成功交付必须保留');
      expect(polisher.callCount, 1);
      expect(
        controller.state.message,
        ChatCopy.voicePolishedAndSent,
        reason: '不得被第二路的「没听清」失败态覆盖',
      );
      expect(controller.state.phase, VoiceInputPhase.idle);
      controller.dispose();
    });
  });

  group('手势中断（口径：丢弃本次录音）', () {
    test('pointercancel → 丢弃音频、**不发识别请求**', () async {
      final recorder = FakeVoiceRecorder(audio: _audio());
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );
      final filled = <String>[];
      controller.onRecognized = filled.add;

      await controller.press();
      await controller.cancel();

      expect(recorder.cancelCalls, 1);
      expect(asr.callCount, 0, reason: '手势中断不发识别请求');
      expect(filled, isEmpty);
      expect(controller.state.message, ChatCopy.voiceCancelled);
      controller.dispose();
    });

    test('松手早于录音启动（权限弹窗期间松手）→ **不留悬空录音**', () async {
      final recorder = FakeVoiceRecorder(granted: true);
      final asr = FakeAsrClient();
      final controller = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: asr,
      );

      // 按下与松手之间不 await（模拟用户在权限/启动期间松手）。
      final pressing = controller.press();
      await controller.release();
      await pressing;
      await pumpEventQueue();

      expect(asr.callCount, 0);
      expect(controller.state.phase, VoiceInputPhase.idle);
      controller.dispose();
    });
  });
}
