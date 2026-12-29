// ============================================================================
// ai/voice_recorder.dart —— 录音采集口（**接口在前、实现在后**）+ record 实装
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（按住说话 / 60s 上限 / 权限流）
//       + docs/android/architecture/development-plan.md §3 C-2（≤60s 截断）
//       + §4 批 5（record 7.2.0）
//
// 【采集口径】
//   · 采集阶段只使用内存。松手提交后，聊天服务单独保存本机回放文件。
//   · 音频不落业务库、不进导出、不进埋点。
//   · 参数：单声道 16 kHz / 16 位，
//     采集源 = `voiceRecognition`（Android 侧为语音识别调优的原始音频）；
//   · **60 秒上限**（AD-012 ⑫ 档位值，**开发期可调**）→ 由上层计时器到点
//     自动收尾（无需松手）。
//
// 【权限】
//   · `RECORD_AUDIO` 运行时权限；`record` 的 `hasPermission(request:)` 是
//     **唯一**通道（本期不引 `permission_handler`）；
//   · ⚠️ 该接口**不区分**「从未询问」与「已拒绝」→ 上层用三态
//     （未询问 / 已授权 / 本会话被拒）表达，详见 `lib/chat/voice_input.dart`。
// ============================================================================

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'streaming_asr.dart';

/// 单次录音时长上限（秒）—— AD-012 ⑫ 档位值 **60**（开发期可调）。
const int kVoiceMaxDurationSec = 60;

/// 单次录音缓冲硬上限（与 ASR 客户端的文件体积上限一致）。
const int kVoiceMaxBufferBytes = 50 * 1024 * 1024;

/// 录音采集口（**接口在前、实现在后**，§1.1 分层纪律）。
abstract class VoiceRecorder {
  /// 是否已获麦克风授权（**只读，不申请**）。
  ///
  /// ⚠️ 该接口**不区分**「从未询问」与「已拒绝」→ 调用方按三态处理。
  Future<bool> hasPermission();

  /// 申请麦克风授权（弹系统权限框；已授权则直接返回 true）。
  Future<bool> requestPermission();

  /// 提前加载本机模型，麦克风只在 [start] 时开启。
  void prepareTranscription();

  /// 录音期间持续返回当前全文。null 表示本机识别不可用。
  Future<void> start({void Function(String? text)? onTranscript});

  /// 停止录制并取回内存中的 WAV 音频（空字节表示没录到）。
  Future<Uint8List> stop();

  /// 放弃本次录制（**丢弃音频**，不取回、不发识别请求）。
  Future<void> cancel();

  /// 当前是否在录音。
  bool get isRecording;

  /// 释放资源（停录 + 释放平台句柄）。
  Future<void> dispose();
}

/// 只有本次录音完整结束、全部音频解码完毕后才可提供最终听写。
abstract interface class FinalizedTranscription {
  /// 识别不可用、超时或录音中断时返回 null。
  String? get finalTranscript;
}

/// record 7.2.0 版录音器。
///
/// ⚠️ 平台句柄**懒创建**：单测环境没有插件 → 平台通道调用会失败，
///   这里一律**如实降级**（授权读不到 = false、启动失败 = 抛
///   [VoiceRecorderUnavailable]），**不得**让异常冒到 provider 层
///   （Riverpod 3 的 provider 失败会自动重试 → 批 3 裁定 #6 的坑）。
class RecordVoiceRecorder implements VoiceRecorder, FinalizedTranscription {
  /// 构造（[recorder] 可注入；不注入则**懒创建**平台句柄）。
  RecordVoiceRecorder({this.recorder});

  /// 注入的平台句柄（null = **懒创建**）。
  final AudioRecorder? recorder;

  /// 自建的平台句柄（懒创建产物；[dispose] 时释放）。
  AudioRecorder? _owned;

  /// 平台调整后的**生效采集参数**（null = 未被调整；**仅供设备走查核对**）。
  RecordConfig? adjustedConfig;

  /// 采集缓冲（**只在内存**；停止后即清空）。
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  StreamSubscription<Uint8List>? _subscription;
  StreamingAsr? _live;
  String? _finalTranscript;

  @override
  String? get finalTranscript => _finalTranscript;

  Timer? _preloadExpiry;
  void Function(String?)? _onTranscript;
  int get _sampleRate => adjustedConfig?.sampleRate ?? 16000;
  Completer<void>? _streamClosed;
  Object? _streamError;
  bool _bufferLimitExceeded = false;

  bool _recording = false;

  @override
  bool get isRecording => _recording;

  /// 平台句柄（**懒创建**；失败 = null → 如实降级）。
  AudioRecorder? _ensure() {
    final injected = recorder;
    if (injected != null) return injected;
    final existing = _owned;
    if (existing != null) return existing;
    try {
      final created = AudioRecorder();
      // ⚠️ 插件内部的首次平台调用失败会落到它自己的 Future 上；这里**立刻**挂
      //   一个错误处理 → 不得变成「未处理异步异常」（单测环境无插件时必现）。
      unawaited(
        created
            .hasPermission(request: false)
            .then<void>((_) {}, onError: (Object _) {}),
      );
      _owned = created;
      return created;
    } on Object {
      // 平台不可用 → 如实降级（不假装可用）。
      return null;
    }
  }

  @override
  Future<bool> hasPermission() async {
    final recorder = _ensure();
    if (recorder == null) return false;
    try {
      return await recorder.hasPermission(request: false);
    } on Object {
      // 读不出来 = **按未授权处理**（不假装已授权）。
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    final recorder = _ensure();
    if (recorder == null) return false;
    try {
      return await recorder.hasPermission(request: true);
    } on Object {
      return false;
    }
  }

  @override
  void prepareTranscription() {
    if (_recording || _live != null) return;
    _live = StreamingAsr(
      _modelDirectory(),
      (text) => _onTranscript?.call(text),
    );
    // 如果手势最终没有进入录音，及时释放模型。
    _preloadExpiry = Timer(const Duration(seconds: 5), _discardTranscription);
  }

  void _discardTranscription() {
    _preloadExpiry?.cancel();
    _live?.cancel();
    _live = null;
    _onTranscript = null;
  }

  @override
  Future<void> start({void Function(String? text)? onTranscript}) async {
    final recorder = _ensure();
    if (recorder == null) throw const VoiceRecorderUnavailable();
    if (_recording) return;
    _finalTranscript = null;
    _buffer.clear();
    _bufferLimitExceeded = false;
    _streamError = null;
    _streamClosed = Completer<void>();
    adjustedConfig = null;
    // ⚠️ 平台可能把请求的参数调整成硬件支持的档位（如 16 kHz 不被支持时
    //   改采样率）→ 记录**生效参数**（设备走查时据此判断是否需要降档）。
    await recorder.setOnConfigChanged((RecordConfig config) {
      adjustedConfig = config;
    });
    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        streamBufferSize: 1600,
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceRecognition,
        ),
      ),
    );
    if (onTranscript != null) {
      prepareTranscription();
      _preloadExpiry?.cancel();
      _onTranscript = onTranscript;
      if (_live!.unavailable) onTranscript(null);
    } else {
      _discardTranscription();
    }
    _subscription = stream.listen(
      (chunk) {
        if (_bufferLimitExceeded) return;
        if (chunk.length > kVoiceMaxBufferBytes - _buffer.length) {
          _bufferLimitExceeded = true;
          final closed = _streamClosed;
          if (closed != null && !closed.isCompleted) closed.complete();
          unawaited(_subscription?.cancel());
          return;
        }
        _buffer.add(chunk);
        _live?.add(chunk, _sampleRate);
      },
      onError: (Object error, StackTrace stackTrace) {
        _streamError = error;
        final closed = _streamClosed;
        if (closed != null && !closed.isCompleted) closed.complete();
      },
      onDone: () {
        final closed = _streamClosed;
        if (closed != null && !closed.isCompleted) closed.complete();
      },
      cancelOnError: true,
    );
    _recording = true;
  }

  @override
  Future<Uint8List> stop() async {
    _recording = false;
    final handle = recorder ?? _owned;
    var stopped = false;
    if (handle != null) {
      try {
        // Keep consuming until the platform stop has flushed and closed its
        // stream. record documents that the final stream-close event contains
        // the complete capture; cancelling first loses stop-time tail chunks.
        await handle.stop();
        stopped = true;
      } on Object {
        // 停不下来也**不丢已收到的字节**（如实把手上有的交出去）。
      }
    }
    if (stopped) {
      // Observe our own completion signal instead of StreamSubscription.asFuture,
      // which replaces onDone/onError handlers and can fail before cleanup.
      await _streamClosed?.future;
    }
    final subscription = _subscription;
    _subscription = null;
    try {
      await subscription?.cancel();
    } on Object {
      // Keep cleanup and buffer extraction deterministic if plugin cancellation fails.
    }
    _streamClosed = null;
    final live = _live;
    final onTranscript = _onTranscript;
    _live = null;
    _onTranscript = null;
    if (_bufferLimitExceeded || _streamError != null || _buffer.isEmpty) {
      live?.cancel();
      _buffer.clear();
    }
    if (_bufferLimitExceeded) {
      _bufferLimitExceeded = false;
      throw const VoiceRecorderBufferLimitExceeded();
    }
    if (_streamError != null) {
      _streamError = null;
      throw const VoiceRecorderStreamFailed();
    }
    if (_buffer.isEmpty) return Uint8List(0);
    final bytes = _buffer.takeBytes();
    final rate = _sampleRate;
    if (live != null) {
      final text = await live.finish();
      if (stopped) _finalTranscript = text;
      onTranscript?.call(text);
    }
    final result = _wav(bytes, rate);
    bytes.fillRange(0, bytes.length, 0);
    return result;
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    _discardTranscription();
    final subscription = _subscription;
    _subscription = null;
    final closed = _streamClosed;
    if (closed != null && !closed.isCompleted) closed.complete();
    _streamClosed = null;
    _streamError = null;
    _bufferLimitExceeded = false;
    try {
      try {
        await subscription?.cancel();
      } on Object {
        // Cleanup must still clear captured bytes if stream cancellation fails.
      }
      final handle = recorder ?? _owned;
      if (handle != null) {
        try {
          await handle.cancel();
        } on Object {
          // 取消失败**不报给用户**（本次音频已丢弃，无副作用可谈）。
        }
      }
    } finally {
      _buffer.clear();
    }
  }

  @override
  Future<void> dispose() async {
    await cancel();
    final handle = recorder ?? _owned;
    _owned = null;
    if (handle != null) {
      try {
        await handle.dispose();
      } on Object {
        // 释放失败不影响进程退出。
      }
    }
  }
}

// sherpa-onnx 要求提供文件路径。缓存只包含随包发布的静态模型和词表。
// https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-streaming-zipformer-small-ctc-zh-int8-2025-04-01.tar.bz2
Future<Directory> _modelDirectory() async {
  final root = await getTemporaryDirectory();
  final dir = Directory('${root.path}/zipformer-zh-int8-2025-04-01');
  await dir.create(recursive: true);
  for (final name in ['model.int8.onnx', 'tokens.txt']) {
    final target = File('${dir.path}/$name');
    if (await target.exists()) continue;
    final asset = await rootBundle.load('assets/asr/$name');
    final temp = await dir.createTemp();
    try {
      final file = File('${temp.path}/$name');
      await file.writeAsBytes(Uint8List.sublistView(asset));
      await file.rename(target.path);
    } finally {
      await temp.delete(recursive: true);
    }
  }
  return dir;
}

// 为单声道 PCM 加上标准 WAV 文件头，回放与语音接口共用一份内存音频。
Uint8List _wav(Uint8List pcm, int rate) {
  final wav = Uint8List(44 + pcm.length);
  final header = ByteData.sublistView(wav);
  wav.setAll(0, 'RIFF'.codeUnits);
  header.setUint32(4, wav.length - 8, Endian.little);
  wav.setAll(8, 'WAVEfmt '.codeUnits);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, rate, Endian.little);
  header.setUint32(28, rate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  wav.setAll(36, 'data'.codeUnits);
  header.setUint32(40, pcm.length, Endian.little);
  wav.setAll(44, pcm);
  return wav;
}

/// 录音缓冲超过硬上限；本段录音已丢弃。
class VoiceRecorderBufferLimitExceeded implements Exception {
  /// 构造缓冲超限错误。
  const VoiceRecorderBufferLimitExceeded();
}

/// 平台音频流异常关闭；本段录音已丢弃。
class VoiceRecorderStreamFailed implements Exception {
  /// 构造音频流错误。
  const VoiceRecorderStreamFailed();
}

/// 录音器不可用（平台句柄拿不到 / 插件缺失）。
class VoiceRecorderUnavailable implements Exception {
  /// 构造不可用错误。
  const VoiceRecorderUnavailable();

  @override
  String toString() => 'VoiceRecorderUnavailable：录音通道不可用';
}
