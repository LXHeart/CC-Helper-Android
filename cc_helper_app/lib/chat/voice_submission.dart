/// The local state of a submitted voice message; audio is never persisted.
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
  const VoiceSubmission({required this.duration, required this.result});

  /// Recorded duration, capped by the recording controller.
  final Duration duration;

  /// Completes once with a transcript or a readable failure.
  final Future<VoiceSubmissionResult> result;
}

/// Recognition/polishing outcome. A failure never becomes a business command.
class VoiceSubmissionResult {
  /// A transcript, possibly too long to execute without the user's editing.
  const VoiceSubmissionResult.success(this.text, {this.tooLong = false})
    : failureReason = null;

  /// A failed submission; no placeholder text is executable.
  const VoiceSubmissionResult.failure(this.failureReason)
    : text = '',
      tooLong = false;

  /// Final validated transcript, or an empty string on recognition failure.
  final String text;

  /// Readable failure reason; null means recognition produced a transcript.
  final String? failureReason;

  /// The transcript must be edited instead of sent to a model or local rule.
  final bool tooLong;
}
