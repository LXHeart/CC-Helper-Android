import 'dart:typed_data';

/// The local state of a submitted voice message.
enum VoiceMessageStatus {
  /// Recognition or polishing has not finished yet.
  processing,

  /// A validated transcript is available for the usual message flow.
  ready,

  /// No valid executable transcript was delivered.
  failed,
}

/// A recording is submitted synchronously, before stopping/recognizing it.
class VoiceSubmission {
  /// Captures duration and deferred transcript without retaining audio here.
  VoiceSubmission({
    required this.duration,
    required this.result,
    this.operationId,
    this.localOnly = false,
  });

  /// 录音开始后启用的限制不能被松手后的设置重置解除。
  final bool localOnly;

  /// 仅用于关联本次语音与后续聊天。
  final String? operationId;

  /// Recorded duration, capped by the recording controller.
  final Duration duration;

  /// Completes once with a transcript or a readable failure.
  final Future<VoiceSubmissionResult> result;

  /// 由接收队列在开始识别前绑定。非空结果直接交付，空结果才允许尝试润色。
  Future<String?> Function(String raw, String cleaned)? selectTranscript;

  void Function(Uint8List audio)? _audioReceiver;

  /// Registers the playback receiver before capture stops.
  void registerAudioReceiver(void Function(Uint8List audio) receiver) {
    _audioReceiver = receiver;
  }

  /// Delivers a transient owned copy to the playback service.
  void capture(Uint8List audio) {
    final receiver = _audioReceiver;
    if (receiver == null) {
      audio.fillRange(0, audio.length, 0);
      return;
    }
    try {
      receiver(audio);
    } finally {
      audio.fillRange(0, audio.length, 0);
    }
  }
}

/// Recognition/polishing outcome. A failure never becomes a business command.
class VoiceSubmissionResult {
  /// A transcript, possibly too long to execute without the user's editing.
  const VoiceSubmissionResult.success(
    this.text, {
    this.tooLong = false,
    this.original,
  }) : failureReason = null;

  /// A failed submission; no placeholder text is executable.
  const VoiceSubmissionResult.failure(this.failureReason)
    : text = '',
      original = null,
      tooLong = false;

  /// 未清洗、未润色的识别原文，只用于当前提交。
  final String? original;

  /// Final validated transcript, or an empty string on recognition failure.
  final String text;

  /// Readable failure reason; null means recognition produced a transcript.
  final String? failureReason;

  /// The transcript must be edited instead of sent to a model or local rule.
  final bool tooLong;
}
