import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;

import 'composer_rules.dart';

/// Creates a timer used by [VoiceHoldTracker].
typedef VoiceHoldTimerFactory = Timer Function(
  Duration delay,
  void Function() callback,
);

/// Current phase of a press tracked by [VoiceHoldTracker].
enum VoiceHoldPhase {
  /// No active pointer sequence.
  idle,

  /// Waiting for the long-press delay to elapse.
  waiting,

  /// A voice hold has started and is not armed for cancellation.
  holding,

  /// A voice hold is armed for cancellation by upward movement.
  cancelArmed,

  /// The press was rejected or cancelled.
  cancelled,
}

/// Tracks a primary pointer press and the voice-hold gesture lifecycle.
///
/// Movement greater than Flutter's touch slop before the hold delay rejects
/// the whole gesture. While holding, upward movement arms cancellation at
/// [kVoiceCancelArmDistance] and disarms it below
/// [kVoiceCancelDisarmDistance].
class VoiceHoldTracker {
  /// Creates a tracker with injectable timing and gesture callbacks.
  VoiceHoldTracker({
    required VoiceHoldTimerFactory createTimer,
    required this.onTap,
    required this.onHold,
    required this.onRelease,
    required this.onCancel,
    this.onCancelArmedChanged,
  }) : _createTimer = createTimer;

  final VoiceHoldTimerFactory _createTimer;
  Timer? _timer;
  int? _activePointer;
  double _startX = 0;
  double _startY = 0;
  bool _disposed = false;

  /// Invoked when the primary pointer is released before the hold delay.
  final void Function() onTap;

  /// Invoked once the hold delay elapses without invalidating movement.
  final void Function() onHold;

  /// Invoked when a started hold is released without being cancelled.
  final void Function() onRelease;

  /// Invoked when the active hold gesture is cancelled.
  final void Function() onCancel;

  /// Invoked when upward movement arms or disarms the cancellation area.
  final void Function(bool armed)? onCancelArmedChanged;

  VoiceHoldPhase _phase = VoiceHoldPhase.idle;

  /// The current gesture phase.
  VoiceHoldPhase get phase => _phase;

  /// Whether a voice hold has started and is still active.
  bool get isHolding =>
      _phase == VoiceHoldPhase.holding || _phase == VoiceHoldPhase.cancelArmed;

  /// Whether upward movement currently arms cancellation.
  bool get isCancelArmed => _phase == VoiceHoldPhase.cancelArmed;

  /// Starts tracking a pointer-down event.
  ///
  /// Non-primary pointers and additional pointers are ignored.
  void pointerDown({
    required int pointer,
    required bool isPrimary,
    required double globalX,
    required double globalY,
  }) {
    if (_disposed || !isPrimary || _activePointer != null) return;
    _activePointer = pointer;
    _startX = globalX;
    _startY = globalY;
    _phase = VoiceHoldPhase.waiting;
    _timer = _createTimer(kVoiceHoldDelay, _startHold);
  }

  /// Updates the active pointer position.
  void pointerMove({
    required int pointer,
    required double globalX,
    required double globalY,
  }) {
    if (_disposed || pointer != _activePointer) return;
    if (_phase == VoiceHoldPhase.waiting) {
      final dx = globalX - _startX;
      final dy = globalY - _startY;
      if (math.sqrt(dx * dx + dy * dy) > kTouchSlop) {
        _timer?.cancel();
        _timer = null;
        _phase = VoiceHoldPhase.cancelled;
        onCancel();
      }
      return;
    }

    if (!isHolding) return;
    final upwardDistance = _startY - globalY;
    if (_phase == VoiceHoldPhase.holding &&
        upwardDistance >= kVoiceCancelArmDistance) {
      _phase = VoiceHoldPhase.cancelArmed;
      onCancelArmedChanged?.call(true);
    } else if (_phase == VoiceHoldPhase.cancelArmed &&
        upwardDistance < kVoiceCancelDisarmDistance) {
      _phase = VoiceHoldPhase.holding;
      onCancelArmedChanged?.call(false);
    }
  }

  /// Ends tracking after the primary pointer is released.
  void pointerUp({required int pointer}) {
    if (_disposed || pointer != _activePointer) return;
    final phase = _phase;
    _clearSequence();
    switch (phase) {
      case VoiceHoldPhase.waiting:
        onTap();
        break;
      case VoiceHoldPhase.holding:
        onRelease();
        break;
      case VoiceHoldPhase.cancelArmed:
        onCancel();
        break;
      case VoiceHoldPhase.idle:
      case VoiceHoldPhase.cancelled:
        break;
    }
  }

  /// Cancels the active sequence in response to a pointer-cancel event.
  void pointerCancel({required int pointer}) {
    if (_disposed || pointer != _activePointer) return;
    final alreadyCancelled = _phase == VoiceHoldPhase.cancelled;
    _clearSequence();
    if (!alreadyCancelled) onCancel();
  }

  /// Stops tracking and prevents any pending timer callback from firing.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _clearSequence();
  }

  void _startHold() {
    if (_disposed || _phase != VoiceHoldPhase.waiting) return;
    _timer = null;
    _phase = VoiceHoldPhase.holding;
    onHold();
  }

  void _clearSequence() {
    _timer?.cancel();
    _timer = null;
    _activePointer = null;
    _phase = VoiceHoldPhase.idle;
  }
}
