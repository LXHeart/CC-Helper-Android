import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../composer_rules.dart';
import '../voice_hold_tracker.dart';

/// Adds the delayed press-and-hold voice gesture without replacing text input.
class VoiceHoldSurface extends StatefulWidget {
  /// Creates a voice-hold gesture surface around its child.
  const VoiceHoldSurface({
    super.key,
    required this.child,
    required this.onTap,
    this.onPrepare,
    required this.onHold,
    required this.onRelease,
    required this.onCancel,
    this.onCancelArmedChanged,
    this.onBlockedHold,
    this.enabled = true,
    this.holdDelay = kVoiceHoldDelay,
    this.canStartHold,
    this.semanticLabel = '按住说话',
    this.semanticHint = '长按开始录音，松开发送，上滑取消',
  });

  /// Editable field or recording prompt.
  final Widget child;

  /// Called when released before the hold threshold.
  final VoidCallback onTap;

  /// 在等待长按期间预加载听写模型。
  final VoidCallback? onPrepare;

  /// Called once after an uninterrupted long press.
  final VoidCallback onHold;

  /// Called after a started hold is released normally.
  final VoidCallback onRelease;

  /// Called when a started hold is cancelled.
  final VoidCallback onCancel;

  /// Called when upward movement toggles the cancel zone.
  final ValueChanged<bool>? onCancelArmedChanged;

  /// Explains unavailable voice on an intentional hold without recording.
  final VoidCallback? onBlockedHold;

  /// Whether voice capture is available.
  final bool enabled;

  /// Delay before voice capture begins.
  final Duration holdDelay;

  /// Optional check that the hold is still intentional at timeout.
  final bool Function()? canStartHold;

  /// Accessible description of the hold interaction.
  final String semanticLabel;

  /// Accessible instructions for the hold interaction.
  final String semanticHint;

  @override
  State<VoiceHoldSurface> createState() => _VoiceHoldSurfaceState();
}

class _VoiceHoldSurfaceState extends State<VoiceHoldSurface> {
  late final VoiceHoldTracker _tracker = VoiceHoldTracker(
    createTimer: (delay, callback) => Timer(delay, callback),
    onTap: () => widget.onTap(),
    onHold: () {
      if (!widget.enabled) {
        widget.onBlockedHold?.call();
        return;
      }
      _holdStarted = true;
      widget.onHold();
    },
    onRelease: () {
      if (!_holdStarted) return;
      _holdStarted = false;
      widget.onRelease();
    },
    onCancel: () {
      if (_holdStarted) widget.onCancel();
      _holdStarted = false;
    },
    onCancelArmedChanged: (armed) => widget.onCancelArmedChanged?.call(armed),
    canStartHold: () =>
        (widget.enabled || widget.onBlockedHold != null) &&
        (widget.canStartHold?.call() ?? true),
  );
  bool _holdStarted = false;
  Timer? _prepareTimer;
  bool _globalRouteRegistered = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _tracker.dispose();
    _removeGlobalPointerRoute();
    super.dispose();
  }

  void _removeGlobalPointerRoute() {
    _prepareTimer?.cancel();
    if (!_globalRouteRegistered) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    _globalRouteRegistered = false;
  }

  void _onDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    _tracker.pointerDown(
      pointer: event.pointer,
      isPrimary: event.buttons == kPrimaryButton,
      globalX: event.position.dx,
      globalY: event.position.dy,
      holdEnabled: widget.enabled || widget.onBlockedHold != null,
      holdDelay: widget.holdDelay,
    );
    if (_tracker.tracksPointer(event.pointer)) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
      _globalRouteRegistered = true;
      if ((!widget.enabled && widget.onBlockedHold == null) ||
          widget.canStartHold?.call() == false) {
        _tracker.cancelPendingHold();
      } else if (widget.enabled && widget.onPrepare != null) {
        _prepareTimer = Timer(const Duration(milliseconds: 100), () {
          if (widget.enabled && _tracker.phase == VoiceHoldPhase.waiting) {
            widget.onPrepare?.call();
          }
        });
      }
    }
  }

  void _onGlobalPointer(PointerEvent event) {
    if (_disposed || !_tracker.tracksPointer(event.pointer)) return;
    if (event is PointerMoveEvent) {
      _tracker.pointerMove(
        pointer: event.pointer,
        globalX: event.position.dx,
        globalY: event.position.dy,
      );
    } else if (event is PointerUpEvent) {
      _tracker.pointerUp(pointer: event.pointer);
      _removeGlobalPointerRoute();
    } else if (event is PointerCancelEvent) {
      _tracker.pointerCancel(pointer: event.pointer);
      _holdStarted = false;
      _removeGlobalPointerRoute();
    }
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
