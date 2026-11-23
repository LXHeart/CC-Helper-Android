// ============================================================================
// ai/voice_recorder.dart —— 录音采集口（**接口在前、实现在后**）+ record 实装
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（按住说话 / 60s 上限 / 权限流）
//       + docs/android/architecture/development-plan.md §3 C-2（≤60s 截断）
//       + §4 批 5（record 7.2.0 录 aac）
//
// 【采集口径】
//   · **流式采集**（`record` 的 `startStream` + `AudioEncoder.aacLc`）→
//     音频**只在本机内存**，**不落盘**、不落业务库、不进导出、不进埋点
//     （ai.js DoD 边界纪律③：音频不落盘）；
//   · 参数：单声道 16 kHz / 32 kbps（官方 ASR 文档建议「单声道 16 kHz」），
//     采集源 = `voiceRecognition`（Android 侧为语音识别调优的原始音频）；
//   · **60 秒上限**（AD-012 ⑫ 档位值，**开发期可调**）→ 由上层计时器到点
//     自动收尾（无需松手），整段照常送识别。
//
// 【权限】
//   · `RECORD_AUDIO` 运行时权限；`record` 的 `hasPermission(request:)` 是
//     **唯一**通道（本期不引 `permission_handler`）；
//   · ⚠️ 该接口**不区分**「从未询问」与「已拒绝」→ 上层用三态
//     （未询问 / 已授权 / 本会话被拒）表达，详见 `lib/chat/voice_input.dart`。
// ============================================================================

import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// 单次录音时长上限（秒）—— AD-012 ⑫ 档位值 **60**（开发期可调）。
const int kVoiceMaxDurationSec = 60;

/// 录音采集口（**接口在前、实现在后**，§1.1 分层纪律）。
abstract class VoiceRecorder {
  /// 是否已获麦克风授权（**只读，不申请**）。
  ///
  /// ⚠️ 该接口**不区分**「从未询问」与「已拒绝」→ 调用方按三态处理。
  Future<bool> hasPermission();

  /// 申请麦克风授权（弹系统权限框；已授权则直接返回 true）。
  Future<bool> requestPermission();

  /// 开始录制（**内存内流式采集**）。
  Future<void> start();

  /// 停止录制并取回音频字节（**空字节 = 没录到**）。
  Future<Uint8List> stop();

  /// 放弃本次录制（**丢弃音频**，不取回、不发识别请求）。
  Future<void> cancel();

  /// 当前是否在录音。
  bool get isRecording;

  /// 释放资源（停录 + 释放平台句柄）。
  Future<void> dispose();
}

/// record 7.2.0 版录音器（**aac 流式**）。
///
/// ⚠️ 平台句柄**懒创建**：单测环境没有插件 → 平台通道调用会失败，
///   这里一律**如实降级**（授权读不到 = false、启动失败 = 抛
///   [VoiceRecorderUnavailable]），**不得**让异常冒到 provider 层
///   （Riverpod 3 的 provider 失败会自动重试 → 批 3 裁定 #6 的坑）。
class RecordVoiceRecorder implements VoiceRecorder {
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
        created.hasPermission(request: false).then<void>(
          (_) {},
          onError: (Object _) {},
        ),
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
  Future<void> start() async {
    final recorder = _ensure();
    if (recorder == null) throw const VoiceRecorderUnavailable();
    if (_recording) return;
    _buffer.clear();
    // ⚠️ 平台可能把请求的参数调整成硬件支持的档位（如 16 kHz 不被支持时
    //   改采样率）→ 记录**生效参数**（设备走查时据此判断是否需要降档）。
    await recorder.setOnConfigChanged((RecordConfig config) {
      adjustedConfig = config;
    });
    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 32000,
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceRecognition,
        ),
      ),
    );
    _subscription = stream.listen(_buffer.add);
    _recording = true;
  }

  @override
  Future<Uint8List> stop() async {
    _recording = false;
    await _subscription?.cancel();
    _subscription = null;
    final handle = recorder ?? _owned;
    if (handle != null) {
      try {
        await handle.stop();
      } on Object {
        // 停不下来也**不丢已收到的字节**（如实把手上有的交出去）。
      }
    }
    return _buffer.takeBytes();
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    await _subscription?.cancel();
    _subscription = null;
    final handle = recorder ?? _owned;
    if (handle != null) {
      try {
        await handle.cancel();
      } on Object {
        // 取消失败**不报给用户**（本次音频已丢弃，无副作用可谈）。
      }
    }
    _buffer.clear();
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

/// 录音器不可用（平台句柄拿不到 / 插件缺失）。
class VoiceRecorderUnavailable implements Exception {
  /// 构造不可用错误。
  const VoiceRecorderUnavailable();

  @override
  String toString() => 'VoiceRecorderUnavailable：录音通道不可用';
}
