// ============================================================================
// chat/voice_input.dart —— 「按住说话」流程控制器（**纯逻辑**，可单测）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（CHAT-AC-22/27/28/30）
//       + docs/android/architecture/development-plan.md §4 批 5
//       + AD-012 ⑫（60s 自动收尾）/ ⑬（打字与语音互斥）
//
// 【职责分层】
//   · 本文件只管**流程**（按下 / 松手 / 计时 / 权限 / 识别 / 失败口径）；
//   · **采集**在 `ai/voice_recorder.dart`，**识别**在 `ai/dio_asr_client.dart`；
//   · **界面**在 `chat/widgets/chat_composer.dart`（本文件不含控件）。
//
// 【关键口径】
//   · 按下 → 权限检查（未授权先申请；**被拒不碰麦克风**）→ 开始录音；
//   · 60s 到点 → **自动收尾**（无需松手）→ 整段照常送识别并回填（AD-012 ⑫）；
//   · 松手 → 停止 → 送识别 → **只回填输入框，不自动发送**（AD-011 ②）；
//   · 识别失败 → **如实提示 + 可读原因**，**不落库、无消息入流、无错误卡片**
//     （CHAT-AC-28 / OV-5 / OV-3）；失败后**丢弃音频**（不留在内存里更久），
//     「再按住说一次」即重试路径；
//   · 手势中断（pointercancel / 组件销毁）→ **丢弃本次录音**，不发识别请求。
//
// 【时钟可注入】
//   60s 计时用 [VoiceTimerFactory]（默认真实 [Timer]；单测注入手动推进的假
//   实现）→ 计时边界（59.9s / 60s）**可精确断言**，不依赖额外依赖。
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ai/asr_client.dart';
import '../ai/voice_recorder.dart';
import 'prompts.dart';

/// 语音输入阶段。
enum VoiceInputPhase {
  /// 空闲（无录音、无识别）。
  idle,

  /// 录音中（按住）。
  recording,

  /// 识别中（已松手，音频在上传）。
  recognizing,

  /// 失败（识别失败 / 权限被拒 / 录音启动失败）。
  failed,
}

/// 语音输入状态（**面向界面**）。
class VoiceInputState {
  /// 构造语音输入状态。
  const VoiceInputState({
    required this.phase,
    this.message,
    this.permissionDenied = false,
  });

  /// 空闲态。
  static const VoiceInputState idle = VoiceInputState(
    phase: VoiceInputPhase.idle,
  );

  /// 当前阶段。
  final VoiceInputPhase phase;

  /// 可读提示（**面向用户的中文**；不回显密钥/上游报文）。
  final String? message;

  /// 是否为**麦克风权限被拒**（→ 置灰 + 就地引导去系统设置，CHAT-AC-27）。
  final bool permissionDenied;
}

/// 可取消的延时句柄（**测试可注入假时钟**）。
abstract class VoiceTimer {
  /// 取消延时。
  void cancel();
}

/// 延时工厂（默认 = 真实 [Timer]；单测注入手动推进的假实现）。
typedef VoiceTimerFactory = VoiceTimer Function(
  Duration duration,
  void Function() onFire,
);

/// 默认延时工厂（真实 [Timer]）。
VoiceTimer defaultVoiceTimerFactory(Duration duration, void Function() onFire) {
  final timer = Timer(duration, onFire);
  return _RealVoiceTimer(timer);
}

class _RealVoiceTimer implements VoiceTimer {
  _RealVoiceTimer(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

/// 「按住说话」流程控制器。
///
/// ⚠️ **失败不抛异常**（批 3 裁定 #6：provider 失败返回**结果对象**不抛异常）
///   → 一切失败都落到 [state] 上（界面据此提示）。
class VoiceInputController extends ChangeNotifier {
  /// 构造流程控制器。
  ///
  /// [maxDuration] = 单次录音上限（默认 60 秒，AD-012 ⑫ 档位值，可调）。
  VoiceInputController({
    required this.recorder,
    required this.asrClient,
    this.maxDuration = const Duration(seconds: kVoiceMaxDurationSec),
    VoiceTimerFactory? timerFactory,
  }) : _timerFactory = timerFactory ?? defaultVoiceTimerFactory;

  /// 录音采集口。
  final VoiceRecorder recorder;

  /// 识别客户端。
  final AsrClient asrClient;

  /// 单次录音上限。
  final Duration maxDuration;

  final VoiceTimerFactory _timerFactory;

  VoiceInputState _state = VoiceInputState.idle;

  /// 当前状态。
  VoiceInputState get state => _state;

  /// 识别成功回调（**只回填输入框，不自动发送**；AD-011 ②）。
  void Function(String text)? onRecognized;

  VoiceTimer? _timer;

  bool _busy = false;

  /// 手指是否仍按着（**权限弹窗期间松手也要正确收尾**）。
  bool _pressed = false;

  /// 收尾闸（**同步置位**，D-B5-02）：同一段录音**只允许一路**进入收尾
  /// （停止+识别 / 取消）；避免 60s 自动收尾与用户松手同拍时双重 `stop()`。
  bool _stopping = false;

  /// 按下（**开始录音**）。
  ///
  /// · 未授权 → 先申请（弹系统框）；**被拒 → 不碰麦克风**，置灰 + 就地引导
  ///   （CHAT-AC-27）；
  /// · 已授权 → 开始录音并起 60s 计时（AD-012 ⑫）。
  ///
  /// ⚠️ **权限申请是异步的** → 用户可能在弹窗期间就松了手 → 每一步 await
  ///   之后都复查 `_pressed`：已松手就**不开始录音**（不留下"录上了却停不掉"
  ///   的悬空录音）。
  Future<void> press() async {
    if (_busy) return;
    if (_state.phase == VoiceInputPhase.recording) return;
    if (_state.phase == VoiceInputPhase.recognizing) return;

    _pressed = true;
    _busy = true;
    try {
      var granted = await recorder.hasPermission();
      if (!granted) {
        granted = await recorder.requestPermission();
      }
      if (!granted) {
        _pressed = false;
        _emit(
          const VoiceInputState(
            phase: VoiceInputPhase.failed,
            message: ChatCopy.voiceBlockedPermission,
            permissionDenied: true,
          ),
        );
        return;
      }
      if (!_pressed) return;
      try {
        await recorder.start();
      } on Object {
        _pressed = false;
        _emit(
          const VoiceInputState(
            phase: VoiceInputPhase.failed,
            message: ChatCopy.voiceRecordFailed,
          ),
        );
        return;
      }
      if (!_pressed) {
        // 录音启动期间用户已松手 → **立刻丢弃**（不识别、不回填）。
        await recorder.cancel();
        return;
      }
      _timer?.cancel();
      _timer = _timerFactory(maxDuration, _onMaxDurationReached);
      _emit(const VoiceInputState(phase: VoiceInputPhase.recording));
    } finally {
      _busy = false;
    }
  }

  /// 松手（**停止录音 → 送识别**）。
  ///
  /// ⚠️ **D-B5-02（C2 · P2）· 同步重入闸**：60s 自动收尾与用户松手**同拍**时，
  ///   phase 守卫失效（phase 要到 `stop()` 返回后才转 `recognizing`）→ 两路都
  ///   进入 [_recognize] → `stop()` 被调两次 → 第二路取到**空缓冲** → 以
  ///   「没听清」覆盖成功回填。
  ///   → 闸门**在任何 await 之前同步置位**（`release()` 是 async → 函数体在
  ///   第一个 await 前**同步**执行 → 同拍第二路必然看到闸门已置位）。
  Future<void> release() async {
    _pressed = false;
    if (_state.phase != VoiceInputPhase.recording) return;
    if (_stopping) return;
    _stopping = true;
    _timer?.cancel();
    _timer = null;
    try {
      await _recognize();
    } finally {
      _stopping = false;
    }
  }

  /// 手势中断（pointercancel / 组件销毁）→ **丢弃本次录音**。
  ///
  /// ⚠️ **不发识别请求**、**不落库**、**不入流**；只如实提示「已取消」。
  Future<void> cancel() async {
    _pressed = false;
    if (_state.phase != VoiceInputPhase.recording) return;
    // ⚠️ 已在收尾（stop 在途）→ **不重复动录音器**（否则与 stop 抢同一个句柄）。
    if (_stopping) return;
    _stopping = true;
    _timer?.cancel();
    _timer = null;
    try {
      try {
        await recorder.cancel();
      } on Object {
        // 取消失败也不报给用户（音频已丢弃，无副作用可谈）。
      }
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.idle,
          message: ChatCopy.voiceCancelled,
        ),
      );
    } finally {
      _stopping = false;
    }
  }

  /// 停止录音 → 送识别 → 回填 / 失败提示。
  Future<void> _recognize() async {
    Uint8List audio;
    try {
      audio = await recorder.stop();
    } on Object {
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceRecordFailed,
        ),
      );
      return;
    }
    if (audio.isEmpty) {
      // 没录到声音 → 「没听清」（**不是**「服务坏了」；CHAT-AC-28）。
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceNoValidSpeech,
        ),
      );
      return;
    }
    _emit(const VoiceInputState(phase: VoiceInputPhase.recognizing));
    AsrResult result;
    try {
      result = await asrClient.recognize(
        AsrRequest(audio: audio, format: 'aac'),
      );
    } on AsrError catch (error) {
      _emit(
        VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceFailureCopy(error),
        ),
      );
      return;
    } on Object {
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceFailed,
        ),
      );
      return;
    }
    final text = result.text.trim();
    if (text.isEmpty) {
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceNoValidSpeech,
        ),
      );
      return;
    }
    // 成功：**只回填输入框**（不自动发送、不落库）。
    _emit(
      const VoiceInputState(
        phase: VoiceInputPhase.idle,
        message: ChatCopy.voiceFilled,
      ),
    );
    // ⚠️ **D-B5-01（C1 · P1）**：识别在途时组件可能已销毁 → 此时**不得**再回调
    //   （回调会写已释放的 TextEditingController + setState → debug 必抛）。
    //   `_emit` 有 `_disposed` 守卫，但**回调在 `_emit` 之外** → 这里补同款守卫。
    if (_disposed) return;
    onRecognized?.call(text);
  }

  /// 60s 到点 → **自动收尾**（无需松手；AD-012 ⑫）。
  void _onMaxDurationReached() {
    unawaited(release());
  }

  /// 更新状态并通知界面。
  void _emit(VoiceInputState next) {
    // ⚠️ dispose 之后**不得**再通知（ChangeNotifier 会断言）。
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  /// 是否已释放。
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _pressed = false;
    _timer?.cancel();
    _timer = null;
    // ⚠️ **D-B5-01（C1 · P1）**：**清空回调** → 识别在途完成后不会再去碰
    //   已销毁的界面（与 `_disposed` 守卫双管）。
    onRecognized = null;
    // 释放时**只丢录音**，不发状态变更（避免 dispose 后 notifyListeners）。
    unawaited(_discard());
    super.dispose();
  }

  /// 丢弃当前录音（**不发状态变更**；供 dispose 使用）。
  Future<void> _discard() async {
    if (_state.phase != VoiceInputPhase.recording) return;
    try {
      await recorder.cancel();
    } on Object {
      // 取消失败不影响释放。
    }
  }
}
