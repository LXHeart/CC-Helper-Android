import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../composer_rules.dart';

/// Adds the delayed press-and-hold voice gesture without replacing text input.
class VoiceHoldSurface extends StatefulWidget {
  /// Creates a voice-hold gesture surface around its child.
  const VoiceHoldSurface({
    super.key,
    required this.child,
    required this.onTap,
    required this.onHold,
    required this.onRelease,
    required this.onCancel,
    this.onCancelArmedChanged,
    this.enabled = true,
    this.semanticLabel = '按住说话',
    this.semanticHint = '长按开始录音，松开发送，上滑取消',
  });

  /// Editable field or recording prompt.
  final Widget child;

  /// Called when released before the hold threshold.
  final VoidCallback onTap;

  /// Called once after an uninterrupted long press.
  final VoidCallback onHold;

  /// Called after a started hold is released normally.
  final VoidCallback onRelease;

  /// Called when a started hold is cancelled.
  final VoidCallback onCancel;

  /// Called when upward movement toggles the cancel zone.
  final ValueChanged<bool>? onCancelArmedChanged;

  /// Whether voice capture is available.
  final bool enabled;

  /// Accessible description of the hold interaction.
  final String semanticLabel;

  /// Accessible instructions for the hold interaction.
  final String semanticHint;

  @override
  State<VoiceHoldSurface> createState() => _VoiceHoldSurfaceState();
}

class _VoiceHoldSurfaceState extends State<VoiceHoldSurface> {
  int? _pointer;
  Offset _start = Offset.zero;
  Timer? _timer;
  bool _waiting = false;
  bool _holding = false;
  bool _cancelArmed = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _clear();
    super.dispose();
  }

  void _onDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton || _pointer != null) return;
    _pointer = event.pointer;
    _start = event.position;
    _waiting = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
    if (!widget.enabled) return;
    _timer = Timer(kVoiceHoldDelay, () {
      if (!mounted || !_waiting || _pointer == null) return;
      _timer = null;
      _waiting = false;
      _holding = true;
      if (!widget.enabled) return;
      widget.onHold();
    });
  }

  void _onGlobalPointer(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      _onMove(event);
    } else if (event is PointerUpEvent) {
      _onUp();
    } else if (event is PointerCancelEvent) {
      _onCancelPointer();
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (_waiting) {
      if (!widget.enabled) return;
      final delta = event.position - _start;
      if (math.sqrt(delta.dx * delta.dx + delta.dy * delta.dy) > kTouchSlop) {
        _waiting = false;
        _timer?.cancel();
        _timer = null;
      }
      return;
    }
    if (!_holding) return;
    final upwardDistance = _start.dy - event.position.dy;
    if (!_cancelArmed && upwardDistance >= kVoiceCancelArmDistance) {
      _cancelArmed = true;
      widget.onCancelArmedChanged?.call(true);
    } else if (_cancelArmed && upwardDistance < kVoiceCancelDisarmDistance) {
      _cancelArmed = false;
      widget.onCancelArmedChanged?.call(false);
    }
  }

  void _onUp() {
    final wasWaiting = _waiting;
    final wasHolding = _holding;
    final wasCancelled = _pointer != null && !_waiting && !_holding;
    final cancelArmed = _cancelArmed;
    _clear();
    if (wasWaiting) {
      widget.onTap();
    } else if (wasHolding && cancelArmed) {
      widget.onCancel();
    } else if (wasHolding) {
      widget.onRelease();
    } else if (wasCancelled) {
      widget.onCancel();
    }
  }

  void _onCancelPointer() {
    final wasHolding = _holding;
    _clear();
    if (wasHolding) widget.onCancel();
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    if (_pointer != null) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    }
    _pointer = null;
    _waiting = false;
    _holding = false;
    final wasArmed = _cancelArmed;
    _cancelArmed = false;
    if (wasArmed && !_disposed) widget.onCancelArmedChanged?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticLabel,
      hint: widget.semanticHint,
      child: Listener(
        key: const Key('chat-voice-button'),
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onDown,
        child: widget.child,
      ),
    );
  }
}
