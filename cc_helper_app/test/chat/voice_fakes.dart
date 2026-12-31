// ============================================================================
// test/chat/voice_fakes.dart —— 语音链路的**测试替身**（录音器 / 识别客户端 / 假时钟）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       （mock LlmClient / AsrClient / RawStore 的端到端）
//
// 【纪律】
//   · mock 只在 `test/` 内使用，**不进 lib/**；
//   · 行为**显式可编排**（按次返回脚本化结果 / 可注入错误）；
//   · 假时钟让 60s 计时边界**可精确断言**（不依赖额外依赖）。
// ============================================================================

import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/asr_client.dart';
import 'package:cc_helper_app/ai/voice_polisher.dart';
import 'package:cc_helper_app/ai/voice_recorder.dart';
import 'package:cc_helper_app/chat/voice_input.dart';

/// 假录音器（**可编排**）。
class FakeVoiceRecorder implements VoiceRecorder, FinalizedTranscription {
  /// 构造（[granted] = 授权结果；[audio] = 停止时交出的字节）。
  FakeVoiceRecorder({this.granted = true, this.audio});

  /// 授权结果。
  bool granted;

  /// 停止时交出的音频字节（空 = 没录到）。
  Uint8List? audio;

  /// 启动次数。
  int startCalls = 0;

  /// 停止次数。
  int stopCalls = 0;

  /// 取消次数。
  int cancelCalls = 0;

  /// 申请授权次数。
  int requestCalls = 0;

  /// 启动时抛错（模拟麦克风启动失败）。
  Object? startError;

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> requestPermission() async {
    requestCalls += 1;
    return granted;
  }

  /// 驱动当前录音的实时转写。
  void Function(String? text)? emitTranscript;

  String? _lastText;
  @override
  String? get finalTranscript => stopCalls > 0 ? _lastText : null;

  /// 模型预加载次数。
  int prepareCalls = 0;

  @override
  void prepareTranscription() => prepareCalls++;

  @override
  Future<void> start({void Function(String? text)? onTranscript}) async {
    final error = startError;
    if (error != null) throw error;
    final id = ++startCalls;
    _lastText = null;
    emitTranscript = onTranscript == null
        ? null
        : (text) {
            if (id == startCalls) _lastText = text;
            onTranscript(text);
          };
  }

  @override
  Future<Uint8List> stop() async {
    stopCalls += 1;
    return audio ?? Uint8List.fromList(<int>[1, 2, 3]);
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
  }

  @override
  bool get isRecording => startCalls > 0 && stopCalls == 0 && cancelCalls == 0;

  @override
  Future<void> dispose() async {}
}

/// 假识别客户端（**可编排**：成功文本 / 抛错）。
class FakeAsrClient implements AsrClient {
  /// 构造（[text] = 成功时的识别文本；[error] = 要抛的错误）。
  FakeAsrClient({this.text = '记一笔午餐 35', this.error});

  /// 成功时的识别文本。
  String text;

  /// 要抛出的错误（null = 成功）。
  Object? error;

  /// 调用次数（断言「零请求」用）。
  int callCount = 0;

  /// 收到的音频字节。
  Uint8List? received;

  /// **挂起闸**（模拟「识别在途」）：设置后 [recognize] 一直等到闸被放行。
  ///
  /// 用于生命周期/竞态回归（D-B5-01：识别在途时组件销毁）。
  Completer<void>? gate;

  /// 放行挂起的识别请求。
  void completeGate() {
    final pending = gate;
    gate = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<AsrResult> recognize(AsrRequest req) async {
    callCount += 1;
    received = Uint8List.fromList(req.audio);
    final pending = gate;
    if (pending != null) await pending.future;
    final failure = error;
    if (failure != null) throw failure;
    return AsrResult(text: text, durationSec: 3);
  }
}

/// Scripted voice polisher for deterministic flow tests.
class FakeVoicePolisher implements VoicePolisher {
  /// Uses [text] as the polished transcript, or throws [error].
  FakeVoicePolisher({this.text, this.error, this.gate});

  /// Polished output; null emits no chunks.
  String? text;

  /// Optional failure emitted by the stream.
  Object? error;

  /// Optional gate for lifecycle tests.
  Completer<void>? gate;

  /// Number of polish requests.
  int callCount = 0;

  @override
  Stream<String> polish(
    String source, {
    Duration timeout = const Duration(seconds: 8),
  }) async* {
    callCount++;
    final pending = gate;
    if (pending != null) await pending.future;
    final failure = error;
    if (failure != null) throw failure;
    final value = text;
    if (value != null) yield value;
  }
}

/// 假计时器（**手动推进** → 计时边界可精确断言）。
class FakeVoiceTimer implements VoiceTimer {
  /// 构造。
  FakeVoiceTimer(this.duration, this.onFire);

  /// 计划时长。
  final Duration duration;

  /// 到点回调。
  final void Function() onFire;

  /// 是否已取消。
  bool cancelled = false;

  /// 触发到点。
  void fire() => onFire();

  @override
  void cancel() => cancelled = true;
}

/// 假时钟（记录计划时长，可手动触发）。
class FakeVoiceClock {
  /// 最近一次计划的计时器。
  FakeVoiceTimer? timer;

  /// 计时工厂（注入控制器）。
  VoiceTimer factory(Duration duration, void Function() onFire) {
    timer = FakeVoiceTimer(duration, onFire);
    return timer!;
  }
}
