// ============================================================================
// chat/voice_input.dart —— 「按住说话」流程控制器（**纯逻辑**，可单测）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（CHAT-AC-22/27/28/30）
//       + docs/android/architecture/development-plan.md §4 批 5
//       + AD-012 ⑫（60s 自动收尾）/ ⑬（打字与语音互斥）
//
// 【职责分层】
//   · 本文件只管**流程**（按下 / 松手 / 计时 / 权限 / 识别 / 失败口径）；
//   · 采集与本机听写由录音器负责，云端识别仅在用户主动选择时使用；
//   · **界面**在 `chat/widgets/chat_composer.dart`（本文件不含控件）。
//
// 【关键口径】
//   · 按下 → 权限检查（未授权先申请；**被拒不碰麦克风**）→ 开始录音；
//   · 录音中实时展示转写，松手或 60s 到点才提交语音消息；
//   · 结果原地更新；整理失败时回退本地清理；
//   · 识别失败 → 同一消息显示可读原因，不执行业务；原声交由对话页本机回放，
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
import '../settings/model_calls.dart';
import '../settings/model_pool.dart';
import '../local_agent/routing.dart' show refusesCloud;
import '../ai/voice_polisher.dart';
import '../ai/voice_recorder.dart';
import 'composer_rules.dart' show kMaxInputChars;
import 'prompts.dart';
import 'local_command.dart';
import 'action_routing.dart';
import 'voice_clean.dart';
import 'voice_submission.dart';

/// 录音开始前确定定稿、字幕和润色的分配。模型安装状态只用于判断可用性。
typedef VoiceRouting = ({
  ModelPoolConfig pool,
  bool asr,
  bool missingAsr,
  bool polish,
  bool captions,
  bool localPolish,
});

/// 两个语音入口共用的流式解码和提示逻辑。
extension VoiceRoutingStatus on VoiceRouting {
  /// 字幕关闭时，用户仍可以单独选择 Zipformer 定稿。
  bool get streaming =>
      captions || pool.localFor(AiCapability.asr) == 'zipformer';

  /// 字幕与定稿可以独立分配。未启用字幕时仅 Zipformer 需要边录边解码。
  String? get streamModel => captions
      ? pool.localFor(AiCapability.captions)
      : streaming
      ? 'zipformer'
      : null;

  /// 语音识别尚未分配或本机模型不可用时的处理建议。
  String get missingMessage => pool.localFor(AiCapability.asr) == null
      ? '请在设置的 AI 能力中选择语音识别模型。'
      : '所选语音识别模型不可用，请在模型管理中安装并启用。';
}

/// 语音输入阶段。
enum VoiceInputPhase {
  /// 空闲（无录音、无识别）。
  idle,

  /// 录音中（按住）。
  recording,

  /// 识别中（已松手，音频在上传）。
  recognizing,

  /// 整理识别文本（整理器可能正在请求模型）。
  polishing,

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
    this.routing,
    this.useCloud,
    this.canUpload,
    this.localOnly,
    this.canPolish,
    this.localPolisher,
    this.localRecognition,
    this.prepareRecognition,
    this.polisher,
    this.maxDuration = const Duration(seconds: kVoiceMaxDurationSec),
    VoiceTimerFactory? timerFactory,
  }) : _timerFactory = timerFactory ?? defaultVoiceTimerFactory;

  /// 录音采集口。
  final VoiceRecorder recorder;

  /// 识别客户端。
  final AsrClient asrClient;

  /// 两个录音入口共用同一份分配快照。只在本次录音和后续识别期间持有。
  final VoiceRouting Function()? routing;
  VoiceRouting? _route;
  Object? _destination;
  Object? get _currentDestination => switch (asrClient) {
    RoutedAsrClient(:final destination) => destination,
    _ => null,
  };

  bool _unchanged(AiCapability cap) {
    if (_disposed || _cancelled) return false;
    const caps = [AiCapability.asr, AiCapability.captions, AiCapability.polish];
    final old = _destination, next = _currentDestination;
    final route = _route, live = routing?.call();
    final sameDestination =
        identical(old, next) ||
        (old is ModelPoolConfig &&
            next is ModelPoolConfig &&
            old.sameTargets(next, caps));
    if (sameDestination &&
        (route == live ||
            (route != null &&
                live != null &&
                route.asr == live.asr &&
                route.missingAsr == live.missingAsr &&
                route.captions == live.captions &&
                route.polish == live.polish &&
                route.localPolish == live.localPolish &&
                route.pool.sameTargets(live.pool, caps)))) {
      return true;
    }
    _record(cap, ModelCallStatus.blocked);
    _emit(
      const VoiceInputState(
        phase: VoiceInputPhase.failed,
        message: '模型设置已更改，本次语音已停止处理。请确认设置后重新录音。',
      ),
    );
    return false;
  }

  late String _operationId;
  final _timerWatch = Stopwatch();
  Duration _step = Duration.zero;
  final _warnings = <String>[];

  /// 本次录音中未能使用的辅助模型。
  String get warning => _warnings.join(' ');

  void _record(AiCapability capability, ModelCallStatus status) {
    final route = _route;
    if (route != null) {
      final elapsed = _timerWatch.elapsed;
      modelCalls.record(
        route.pool,
        capability,
        status,
        operationId: _operationId,
        elapsed: status.attempted ? elapsed - _step : null,
      );
      _step = elapsed;
    }
  }

  /// 单独注入识别和润色服务时也会在上传前复核权限。
  final bool Function()? useCloud;

  /// 显式的本机限制，无需依赖语音识别猜测。
  final bool Function()? localOnly;
  bool _private = false;
  bool _cancelled = false;
  Completer<void>? _cancelUpload;

  void _stopUpload() {
    final upload = _cancelUpload;
    if (upload != null && !upload.isCompleted) upload.complete();
  }

  bool get _restricted => _private || (localOnly?.call() ?? false);

  /// 正在等待的请求只能收紧权限，不能因开关复位而重新开放。
  void restrictToDevice() {
    _private = true;
    if (_stopping) unawaited(cancel());
  }

  void _selectStream(VoiceRouting? route) {
    final input = recorder;
    if (input is RecordVoiceRecorder) {
      input.selectTranscription(route?.streamModel);
    }
  }

  /// 按下时提前加载实际选择的字幕模型。
  void prepareTranscription() {
    if (_disposed || _busy || _stopping) return;
    _selectStream(routing?.call());
    recorder.prepareTranscription();
  }

  bool _cloud = false;
  bool _polishAllowed = false;

  /// Upload permission is checked both at press time and before every upload.
  final bool Function()? canUpload;

  /// 转写文字和原始录音分别授权。未指定时沿用旧版的统一权限。
  final bool Function()? canPolish;

  /// 只允许本机推理的整理器，未安装时保留基础清理结果。
  final VoicePolisher? Function()? localPolisher;
  bool get _mayPolish => canPolish?.call() ?? canUpload?.call() ?? true;

  /// 开始录音后预加载本机定稿模型，返回本次录音专用的释放函数。
  final void Function() Function()? prepareRecognition;
  void Function()? _discardRecognition;

  /// 整段定稿。返回 null 表示识别失败，禁止用字幕代替。
  final Future<String?> Function(Uint8List)? localRecognition;

  /// 可选语音整理器；未注入时只做本地清理。
  final VoicePolisher? polisher;

  /// 单次录音上限。
  final Duration maxDuration;

  final VoiceTimerFactory _timerFactory;

  VoiceInputState _state = VoiceInputState.idle;

  /// Whether the last delivered transcript exceeded the compose length limit.
  bool _lastTranscriptTooLong = false;

  /// 当前状态。
  VoiceInputState get state => _state;

  /// Whether the last delivered transcript exceeded the compose limit.
  bool get transcriptTooLong => _lastTranscriptTooLong;

  /// 识别与整理成功回调；由界面接入直发并清空草稿。
  void Function(String text)? onRecognized;

  /// Called before the first asynchronous stop/recognition operation. When set,
  /// this replaces [onRecognized]; its result future completes exactly once.
  void Function(VoiceSubmission submission)? onSubmitted;

  /// 仅供按住期间的浮层显示，不写入草稿或消息历史。
  ValueChanged<String?>? onTranscript;

  bool _captionRefusedCloud = false;
  int _recordingId = 0;
  VoiceSubmission? _activeSubmission;

  Completer<VoiceSubmissionResult>? _submissionCompletion;
  DateTime? _recordingStartedAt;
  bool _submittedImmediately = false;
  bool _durationLimitReached = false;

  /// 交付前询问界面：这段文本**会不会真的作为消息发出**（不设 = 会）。
  ///
  /// 返回 false = 这次交付不产生消息——例如命中本地导航命令「打开设置」，页面
  /// 只跳转、不入流（见 `ChatController.send`）。此时**不写**「语音已整理并发送。」：
  /// 那句话与事实不符（OV-3），而且会一直留在提示行里（下一次语音流程或改
  /// 输入框文字才会换掉），用户从设置页回来还能看到。
  bool Function(String text)? sendsAsMessage;

  VoiceTimer? _timer;

  StreamSubscription<String>? _polishSubscription;
  Completer<String?>? _polishCompletion;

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
    if (_disposed) return;
    if (_busy || _stopping) return;
    if (_state.phase == VoiceInputPhase.recording) return;
    if (_state.phase == VoiceInputPhase.recognizing) return;
    if (_state.phase == VoiceInputPhase.polishing) return;

    _pressed = true;
    _busy = true;
    _cancelled = false;
    _private = localOnly?.call() ?? false;
    _warnings.clear();
    _operationId = 'private-m${DateTime.now().microsecondsSinceEpoch}';
    _timerWatch
      ..reset()
      ..start();
    _step = Duration.zero;
    _lastTranscriptTooLong = false;
    try {
      _route = routing?.call();
      _destination = _currentDestination;
      _cloud =
          _route?.asr ??
          ((canUpload?.call() ?? true) && (useCloud?.call() ?? false));
      _polishAllowed = _route?.polish ?? _mayPolish;
      if (_cloud && _restricted) {
        _record(AiCapability.asr, ModelCallStatus.blocked);
        _emit(
          const VoiceInputState(
            phase: VoiceInputPhase.failed,
            message: '本次仅在本机处理，无法使用云端识别。请改选本机模型。',
          ),
        );
        _pressed = false;
        return;
      }
      if (_route?.missingAsr == true) {
        _record(AiCapability.asr, ModelCallStatus.unavailable);
        _emit(
          VoiceInputState(
            phase: VoiceInputPhase.failed,
            message: _route!.missingMessage,
          ),
        );
        _pressed = false;
        return;
      }
      var granted = await recorder.hasPermission();
      if (_cancelled || _disposed) return;
      if (!granted) {
        granted = await recorder.requestPermission();
        if (_cancelled || _disposed) return;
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
        final id = ++_recordingId;
        _captionRefusedCloud = false;
        if (!_unchanged(AiCapability.asr)) return;
        _selectStream(_route);
        _step = _timerWatch.elapsed;
        await recorder.start(
          onTranscript: (_route?.streaming ?? !_cloud)
              ? (text) {
                  if (_disposed || id != _recordingId) return;
                  if (text != null && refusesCloud(text)) {
                    _captionRefusedCloud = true;
                  }
                  if (_pressed && (_route?.captions ?? true)) {
                    onTranscript?.call(text);
                  }
                }
              : null,
        );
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
        _clearTranscript();
        await recorder.cancel();
        return;
      }
      _recordingStartedAt = DateTime.now();
      if (!_cloud && _route?.pool.localFor(AiCapability.asr) == 'asr') {
        try {
          _discardRecognition = prepareRecognition?.call();
        } on Object {
          // 预热失败时，松手后仍由所选模型识别。
        }
      }
      _durationLimitReached = false;
      _timer?.cancel();
      _timer = _timerFactory(maxDuration, _onMaxDurationReached);
      _emit(const VoiceInputState(phase: VoiceInputPhase.recording));
    } finally {
      if (_state.phase != VoiceInputPhase.recording) _clearTranscript();
      _busy = false;
    }
  }

  void _releaseRecognition() {
    _discardRecognition?.call();
    _discardRecognition = null;
  }

  void _clearTranscript() {
    _releaseRecognition();
    _route = null;
    _destination = null;
    _recordingId++;
    _captionRefusedCloud = false;
  }

  /// 松手提交本条语音。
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
    final elapsed = DateTime.now().difference(
      _recordingStartedAt ?? DateTime.now(),
    );
    final duration = _durationLimitReached || elapsed > maxDuration
        ? maxDuration
        : elapsed.isNegative
        ? Duration.zero
        : elapsed;
    final completion = Completer<VoiceSubmissionResult>();
    _submissionCompletion = completion;
    _submittedImmediately = onSubmitted != null;
    final submission = VoiceSubmission(
      operationId: _operationId,
      localOnly: _restricted,
      duration: duration,
      result: completion.future,
    );
    modelCalls.begin(_operationId, TurnInput.voice);
    _activeSubmission = submission;
    onSubmitted?.call(submission);
    try {
      await _recognize();
    } finally {
      if (!completion.isCompleted) {
        completion.complete(
          const VoiceSubmissionResult.failure('语音处理已中断，请重新说一次。'),
        );
      }
      if (identical(_submissionCompletion, completion)) {
        _submissionCompletion = null;
      }
      _activeSubmission = null;
      _clearTranscript();
      _stopping = false;
    }
  }

  /// 手势中断（pointercancel / 组件销毁）→ **丢弃本次录音**。
  ///
  /// ⚠️ **不发识别请求**、**不落库**、**不入流**；只如实提示「已取消」。
  Future<void> cancel() async {
    _pressed = false;
    _cancelled = true;
    _stopUpload();
    if (_stopping) {
      // 不重复调用 stop()。在途原生解码返回后，所有后续步骤均检查取消标记。
      _recordingId++;
      _releaseRecognition();
      unawaited(_polishSubscription?.cancel());
      final pending = _polishCompletion;
      if (pending != null && !pending.isCompleted) pending.complete(null);
      final submission = _submissionCompletion;
      if (submission != null && !submission.isCompleted) {
        submission.complete(
          const VoiceSubmissionResult.failure(ChatCopy.voiceCancelled),
        );
        _emit(
          const VoiceInputState(
            phase: VoiceInputPhase.idle,
            message: ChatCopy.voiceCancelled,
          ),
        );
      }
      return;
    }
    if (_state.phase != VoiceInputPhase.recording) return;
    _stopping = true;
    _clearTranscript();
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

  /// 停止录音 → 识别 → 整理与回退 → 交付 / 失败提示。
  Future<void> _recognize() async {
    Uint8List audio;
    try {
      audio = await recorder.stop();
      if (recorder case RecordVoiceRecorder(
        :final loadTime,
        :final drainTime,
      )) {
        modelCalls.timing(_operationId)
          ?..modelLoad = loadTime
          ..decoderDrain = drainTime;
      }
    } on Object {
      if (_disposed || _cancelled) return;
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceRecordFailed,
        ),
      );
      return;
    }
    if (_disposed || _cancelled) {
      audio.fillRange(0, audio.length, 0);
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
      audio.fillRange(0, audio.length, 0);
      return;
    }
    String transcript;
    try {
      _activeSubmission?.capture(Uint8List.fromList(audio));
      if (!_unchanged(AiCapability.asr)) return;
      final completed = switch (recorder) {
        FinalizedTranscription(:final finalTranscript) => finalTranscript,
        _ => null,
      };
      if (completed != null && refusesCloud(completed)) {
        _captionRefusedCloud = true;
      }
      final missingCaption =
          _route?.pool.assignmentFor(AiCapability.captions) != null &&
          (_route?.captions != true || completed == null);
      if (missingCaption) _warnings.add('实时字幕不可用。');
      if (_route?.captions == true) {
        _record(
          AiCapability.captions,
          completed == null ? ModelCallStatus.failed : ModelCallStatus.success,
        );
      } else if (_route?.pool.assignmentFor(AiCapability.captions) != null) {
        _record(AiCapability.captions, ModelCallStatus.unavailable);
      }
      final streamingFinal = _route == null
          ? localRecognition == null
          : _route!.pool.localFor(AiCapability.asr) == 'zipformer' &&
                _route!.streamModel == 'zipformer';
      if (!streamingFinal) _step = _timerWatch.elapsed;
      if (_cloud) {
        _emit(const VoiceInputState(phase: VoiceInputPhase.recognizing));
        if (!_unchanged(AiCapability.asr)) return;
        if (!(canUpload?.call() ?? true) || !(useCloud?.call() ?? true)) {
          throw AsrError.noKey;
        }
        if (_captionRefusedCloud || _restricted || missingCaption) {
          _record(AiCapability.asr, ModelCallStatus.blocked);
          _emit(
            VoiceInputState(
              phase: VoiceInputPhase.failed,
              message: missingCaption
                  ? '字幕不可用，录音未上传。请检查字幕模型或改选本机识别。'
                  : '听到不使用云端的要求，录音未上传。请改选本机识别模型。',
            ),
          );
          return;
        }
        final upload = _cancelUpload = Completer<void>();
        final result = await asrClient.recognize(
          AsrRequest(
            operationId: _operationId,
            audio: audio,
            format: 'wav',
            cancelled: upload.future,
            canSend: () =>
                !_disposed &&
                !_cancelled &&
                !_restricted &&
                !_captionRefusedCloud &&
                (canUpload?.call() ?? true),
          ),
        );
        transcript = result.text;
      } else if (streamingFinal) {
        // 只在用户指定同一流式模型定稿时复用完整解码。浮层的中间稿不能执行命令。
        transcript = completed ?? '';
      } else {
        _emit(const VoiceInputState(phase: VoiceInputPhase.recognizing));
        if (!_unchanged(AiCapability.asr)) return;
        transcript = await localRecognition?.call(audio) ?? '';
      }
      if (!_unchanged(AiCapability.asr)) return;
      if (!_cloud && transcript.isEmpty) {
        _record(
          AiCapability.asr,
          streamingFinal && _route?.captions == true
              ? ModelCallStatus.skipped
              : ModelCallStatus.failed,
        );
        _emit(
          const VoiceInputState(
            phase: VoiceInputPhase.failed,
            message: '本机识别未成功，请检查所选模型后重试，或直接打字。',
          ),
        );
        return;
      }
      _record(
        AiCapability.asr,
        streamingFinal && _route?.captions == true
            ? ModelCallStatus.reused
            : ModelCallStatus.success,
      );
    } on AsrError catch (error) {
      if (!_unchanged(AiCapability.asr)) return;
      _record(AiCapability.asr, ModelCallStatus.failed);
      _emit(
        VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceFailureCopy(error),
        ),
      );
      return;
    } on Object {
      if (_disposed || _cancelled) return;
      _record(AiCapability.asr, ModelCallStatus.failed);
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceFailed,
        ),
      );
      return;
    } finally {
      _cancelUpload = null;
      // Do not clear until an in-flight ASR has consumed the exact request bytes.
      audio.fillRange(0, audio.length, 0);
    }
    if (_disposed || _cancelled) return;
    modelCalls.timing(_operationId)?.mark(TurnStage.asr);
    final raw = transcript.trim();
    final overLimit = raw.runes.length > kMaxInputChars;
    final source = overLimit ? raw : cleanVoiceText(raw);
    if (source.isEmpty) {
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: ChatCopy.voiceNoValidSpeech,
        ),
      );
      return;
    }

    // 流式听写与定稿对传输限制有分歧时，不交付给后续聊天或工具。
    if (_captionRefusedCloud && !refusesCloud(source)) {
      _record(AiCapability.polish, ModelCallStatus.blocked);
      _emit(
        const VoiceInputState(
          phase: VoiceInputPhase.failed,
          message: '两次识别对是否允许外发的结果不一致，已暂停处理。请重新说一次或打字。',
        ),
      );
      return;
    }

    // 聊天与桌面提交由队列选择。独立听写组件不持有对话上下文。
    final select = _activeSubmission?.selectTranscript;
    final quick = overLimit
        ? raw
        : select != null
        ? await select(raw, source)
        : actionTopic(_route?.pool, source) != null
        ? source
        : refusesCloud(source)
        ? null
        : LocalCommand.transcript(source);
    if (_disposed || _cancelled) return;
    if (overLimit) {
      _record(AiCapability.polish, ModelCallStatus.blocked);
    } else if (quick != null) {
      _record(AiCapability.polish, ModelCallStatus.completeCommand);
    }
    final text = quick ?? await _polishOrFallback(source);
    modelCalls.timing(_operationId)?.mark(TurnStage.polished);
    if (text == null || text.isEmpty || !_unchanged(AiCapability.polish)) {
      return;
    }

    _lastTranscriptTooLong = text.runes.length > kMaxInputChars;
    // 「已发送」只说真的发了消息的交付：超长稿是回填（另一句提示）；界面判定这次
    // 不作为消息发出（如本地导航只跳页）时提示留空，不谎报。
    final sentAsMessage =
        !_lastTranscriptTooLong && (sendsAsMessage?.call(text) ?? true);
    _emit(
      VoiceInputState(
        phase: VoiceInputPhase.idle,
        message: _lastTranscriptTooLong
            ? ChatCopy.voiceTooLongFilled
            : sentAsMessage
            ? ChatCopy.voicePolishedAndSent
            : null,
      ),
    );
    // Recognition and polishing produce exactly one delivery. Never call back
    // after disposal because the consumer may own already-disposed controllers.
    if (_disposed || _cancelled) return;
    final completion = _submissionCompletion;
    if (completion != null && !completion.isCompleted) {
      completion.complete(
        VoiceSubmissionResult.success(
          text,
          tooLong: _lastTranscriptTooLong,
          original: raw,
        ),
      );
    }
    if (!_submittedImmediately) onRecognized?.call(text);
  }

  Future<String?> _polishOrFallback(String source) async {
    if (_cancelled || _disposed) return null;
    if (refusesCloud(source) || (_restricted && _polishAllowed)) {
      _record(AiCapability.polish, ModelCallStatus.blocked);
      return source;
    }
    final remote = _polishAllowed && _mayPolish;
    final activePolisher = remote ? polisher : localPolisher?.call();
    if (activePolisher == null) {
      if (_route?.pool.assignmentFor(AiCapability.polish) != null) {
        _warnings.add('润色模型不可用，已保留原转写。');
      }
      _record(
        AiCapability.polish,
        _route?.pool.assignmentFor(AiCapability.polish) == null
            ? ModelCallStatus.disabled
            : ModelCallStatus.unavailable,
      );
      return source;
    }

    _emit(const VoiceInputState(phase: VoiceInputPhase.polishing));
    if (!_unchanged(AiCapability.polish)) return null;

    final completion = Completer<String?>();
    _polishCompletion = completion;
    var latest = '';
    var timedOut = false;
    try {
      _step = _timerWatch.elapsed;
      final stream = activePolisher is LlmVoicePolisher
          ? activePolisher.polishFor(source, _operationId)
          : activePolisher.polish(source);
      _polishSubscription = stream.listen(
        (value) => latest = value,
        onError: (Object error) {
          timedOut = error is TimeoutException;
          if (!completion.isCompleted) completion.complete(null);
        },
        onDone: () {
          if (completion.isCompleted) return;
          final candidate = latest.trim();
          completion.complete(
            candidate.isNotEmpty &&
                    validatePolishedText(original: source, polished: candidate)
                ? candidate
                : null,
          );
        },
        cancelOnError: true,
      );
      final candidate = await completion.future;
      if (_disposed || _cancelled) return null;
      if (remote && candidate == null) {
        modelCalls.rejectResult(AiCapability.polish, _operationId);
      }
      if (!remote) {
        _record(
          AiCapability.polish,
          candidate != null
              ? ModelCallStatus.success
              : timedOut
              ? ModelCallStatus.timedOut
              : latest.isNotEmpty
              ? ModelCallStatus.rejected
              : ModelCallStatus.failed,
        );
      }
      if (candidate != null &&
          validatePolishedText(original: source, polished: candidate)) {
        return candidate;
      }
    } on Object {
      // Provider/model failures deliberately fall through to deterministic
      // local cleanup; voice capture must remain useful offline too.
      if (_disposed) return null;
    } finally {
      // ⚠️ 已结束的 async* 流再 `await cancel()` **永不返回**（流正常走完时 cancelOnError
      //   未触发，订阅仍挂起）→ 整理成功后卡在 polishing、永不直发。取消只做尽力释放。
      unawaited(_polishSubscription?.cancel());
      _polishSubscription = null;
      if (identical(_polishCompletion, completion)) _polishCompletion = null;
    }
    if (_route != null) {
      _warnings.add(timedOut ? '润色超时，已保留原转写。' : '润色失败或结果未通过校验，已保留原转写。');
    }
    return source;
  }

  /// 60s 到点 → **自动收尾**（无需松手；AD-012 ⑫）。
  void _onMaxDurationReached() {
    _durationLimitReached = true;
    unawaited(release());
  }

  /// 更新状态并通知界面。
  void _emit(VoiceInputState next) {
    // ⚠️ dispose 之后**不得**再通知（ChangeNotifier 会断言）。
    if (_disposed) return;
    _state = next;
    if (next.phase == VoiceInputPhase.failed) {
      final pending = _submissionCompletion;
      if (pending != null && !pending.isCompleted) {
        pending.complete(
          VoiceSubmissionResult.failure(next.message ?? ChatCopy.voiceFailed),
        );
      }
    }
    _notifyingListeners = true;
    try {
      notifyListeners();
    } finally {
      _notifyingListeners = false;
    }
  }

  /// 是否已释放。
  bool _disposed = false;
  bool _notifyingListeners = false;
  bool _notifierDisposeScheduled = false;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _stopUpload();
    _pressed = false;
    _timer?.cancel();
    _timer = null;
    unawaited(_polishSubscription?.cancel());
    _polishSubscription = null;
    final pendingPolish = _polishCompletion;
    if (pendingPolish != null && !pendingPolish.isCompleted) {
      pendingPolish.complete(null);
    }
    _polishCompletion = null;
    // ⚠️ **D-B5-01（C1 · P1）**：**清空回调** → 识别在途完成后不会再去碰
    //   已销毁的界面（与 `_disposed` 守卫双管）。
    onRecognized = null;
    onSubmitted = null;
    onTranscript = null;
    _clearTranscript();
    final pendingSubmission = _submissionCompletion;
    if (pendingSubmission != null && !pendingSubmission.isCompleted) {
      pendingSubmission.complete(
        const VoiceSubmissionResult.failure('语音处理已中断，请重新说一次。'),
      );
    }
    _submissionCompletion = null;
    // 释放时**只丢录音**，不发状态变更（避免 dispose 后 notifyListeners）。
    unawaited(_discard());
    if (_notifyingListeners) {
      // Flutter forbids disposing ChangeNotifier inside notifyListeners. Mark it
      // disposed synchronously (so the ASR branch is skipped), then release after
      // the listener iteration has returned.
      if (!_notifierDisposeScheduled) {
        _notifierDisposeScheduled = true;
        scheduleMicrotask(super.dispose);
      }
      return;
    }
    super.dispose();
  }

  /// 丢弃当前录音（**不发状态变更**；供 dispose 使用）。
  Future<void> _discard() async {
    if (_state.phase != VoiceInputPhase.recording) return;
    if (_stopping) return;
    try {
      await recorder.cancel();
    } on Object {
      // 取消失败不影响释放。
    }
  }
}
