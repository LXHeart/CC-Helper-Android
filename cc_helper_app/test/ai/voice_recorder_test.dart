// ============================================================================
// test/ai/voice_recorder_test.dart —— 录音采集单测（**内存内、不落盘**）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5 + AD-012 ⑫（60s 上限）
//       + docs/android/architecture/development-plan.md §3 C-2（≤60s 截断）
//
// 【覆盖】
//   · 采集参数（16 位 PCM / 单声道 16 kHz / 每 50ms 一帧）；
//   · **音频只在本机内存**：停止后取回字节；取消后**丢弃**（无残留）；
//   · 授权读取与申请（**读不出来 = 按未授权处理**，不假装已授权）。
// ============================================================================

import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/voice_recorder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

/// 假平台句柄（**不碰真实录音**）。
class _FakeAudioRecorder extends AudioRecorder {
  _FakeAudioRecorder({this.granted = true});

  /// 授权结果。
  bool granted;

  /// 数据通道（测试往里塞字节）。
  final StreamController<Uint8List> controller =
      StreamController<Uint8List>.broadcast();

  /// 启动次数。
  int startCalls = 0;

  /// 停止次数。
  int stopCalls = 0;

  /// 取消次数。
  int cancelCalls = 0;

  /// 最后一次的采集参数。
  RecordConfig? lastConfig;

  /// Stop-time final chunk, emitted while stop is completing.
  Uint8List? stopTail;
  bool stopFails = false;

  @override
  Future<bool> hasPermission({bool request = true}) async => granted;

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    startCalls += 1;
    lastConfig = config;
    return controller.stream;
  }

  @override
  Future<String?> stop() async {
    stopCalls += 1;
    if (stopFails) throw StateError('stop failed');
    final tail = stopTail;
    if (tail != null) controller.add(tail);
    await controller.close();
    return null;
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  // 插件走方法通道 → 单测里要有 binding（否则通道调用直接抛）。
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // 插件的通道在单测里没有实现 → 挂一个空响应（避免「未处理异步异常」）。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'),
          (MethodCall call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'),
          null,
        );
  });

  group('RecordVoiceRecorder', () {
    test('每 50ms 采集一帧 16kHz 单声道 PCM，供流式识别', () async {
      final fake = _FakeAudioRecorder();
      final recorder = RecordVoiceRecorder(recorder: fake);
      await recorder.start();
      final config = fake.lastConfig!;
      expect(config.encoder, AudioEncoder.pcm16bits);
      expect(config.sampleRate, 16000);
      expect(config.numChannels, 1);
      expect(config.streamBufferSize, 1600);
      await recorder.dispose();
    });

    test('停止后取回音频字节（**只在内存**）', () async {
      final fake = _FakeAudioRecorder();
      final recorder = RecordVoiceRecorder(recorder: fake);
      await recorder.start();
      fake.controller.add(Uint8List.fromList(<int>[1, 2, 3, 4]));
      await pumpEventQueue();
      final bytes = await recorder.stop();
      expect(bytes.length, 48);
      final header = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes, 0, 4), 'RIFF');
      expect(String.fromCharCodes(bytes, 8, 12), 'WAVE');
      expect(header.getUint32(4, Endian.little), 40);
      expect(header.getUint32(24, Endian.little), 16000);
      expect(header.getUint32(40, Endian.little), 4);
      expect(bytes.skip(44), [1, 2, 3, 4]);
      expect(fake.stopCalls, 1);
      await recorder.dispose();
    });

    test(
      'stop-time final audio chunk is collected before stream cancellation',
      () async {
        final fake = _FakeAudioRecorder()
          ..stopTail = Uint8List.fromList(<int>[5, 6, 7, 8]);
        final recorder = RecordVoiceRecorder(recorder: fake);
        await recorder.start();
        fake.controller.add(Uint8List.fromList(<int>[1, 2]));
        await pumpEventQueue();

        final bytes = await recorder.stop();

        expect(bytes.skip(44), orderedEquals(<int>[1, 2, 5, 6, 7, 8]));
        await recorder.dispose();
      },
    );

    test('停录失败时丢弃已收到的半段录音，不交付识别', () async {
      final fake = _FakeAudioRecorder()..stopFails = true;
      final recorder = RecordVoiceRecorder(recorder: fake);
      await recorder.start();
      fake.controller.add(Uint8List.fromList([1, 2, 3, 4]));
      await pumpEventQueue();
      await expectLater(
        recorder.stop(),
        throwsA(isA<VoiceRecorderStreamFailed>()),
      );
      expect(fake.cancelCalls, 1);
      expect(recorder.finalTranscript, isNull);
      fake.stopFails = false;
      expect(await recorder.stop(), isEmpty);
      await recorder.dispose();
    });

    test('取消：丢弃音频（**停止后取不到任何字节**）', () async {
      final fake = _FakeAudioRecorder();
      final recorder = RecordVoiceRecorder(recorder: fake);
      await recorder.start();
      fake.controller.add(Uint8List.fromList(<int>[1, 2, 3, 4]));
      await pumpEventQueue();
      await recorder.cancel();
      expect(fake.cancelCalls, 1);
      final bytes = await recorder.stop();
      expect(bytes, isEmpty, reason: '取消后音频必须丢弃（不留在内存里更久）');
      await recorder.dispose();
    });

    test('授权：读取与申请都走插件（未授权 = false）', () async {
      final fake = _FakeAudioRecorder(granted: false);
      final recorder = RecordVoiceRecorder(recorder: fake);
      expect(await recorder.hasPermission(), isFalse);
      expect(await recorder.requestPermission(), isFalse);
      await recorder.dispose();
    });

    test('授权：已授权时为 true', () async {
      final fake = _FakeAudioRecorder(granted: true);
      final recorder = RecordVoiceRecorder(recorder: fake);
      expect(await recorder.hasPermission(), isTrue);
      await recorder.dispose();
    });

    test('录音中标记（isRecording）随 start/stop 变化', () async {
      final fake = _FakeAudioRecorder();
      final recorder = RecordVoiceRecorder(recorder: fake);
      expect(recorder.isRecording, isFalse);
      await recorder.start();
      expect(recorder.isRecording, isTrue);
      await recorder.stop();
      expect(recorder.isRecording, isFalse);
      await recorder.dispose();
    });
  });

  group('录音上限档位', () {
    test('单次录音上限 = 60 秒（AD-012 ⑫ 档位值，可调）', () {
      expect(kVoiceMaxDurationSec, 60);
    });
  });
}
