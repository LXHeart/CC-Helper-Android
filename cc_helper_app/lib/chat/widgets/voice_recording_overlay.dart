import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// Recording feedback reported without changing the hold surface's geometry.
enum VoiceRecordingDisplay {
  /// No active hold; hide the overlay immediately.
  hidden,

  /// Recording while the pointer remains in the send area.
  recording,

  /// Pointer has entered the cancel area.
  cancelArmed,
}

/// Bottom recording glow. The bars show a rhythm, not measured microphone level.
///
/// Place above the composer in a Stack. Pointer events always pass through to
/// the original hold surface, including when the finger enters the cancel area.
class VoiceRecordingOverlay extends StatefulWidget {
  /// Creates recording feedback without receiving pointer input.
  const VoiceRecordingOverlay({super.key, required this.cancelArmed});

  /// Whether releasing the pointer will discard the recording.
  final bool cancelArmed;

  @override
  State<VoiceRecordingOverlay> createState() => _VoiceRecordingOverlayState();
}

class _VoiceRecordingOverlayState extends State<VoiceRecordingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rhythm = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _rhythm.stop();
      _rhythm.value = 0;
    } else if (!_rhythm.isAnimating) {
      _rhythm.repeat();
    }
  }

  @override
  void dispose() {
    _rhythm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final instruction = widget.cancelArmed ? '松手取消，移回继续' : '松手发送，上移取消';
    return IgnorePointer(
      key: const Key('voice-recording-overlay'),
      child: Semantics(
        liveRegion: true,
        label: instruction,
        child: ExcludeSemantics(
          child: SizedBox(
            width: double.infinity,
            height: 300 + bottom,
            child: CustomPaint(
              painter: _RecordingGlowPainter(
                blue: tokens.color('voice-glow-blue'),
                cyan: tokens.color('voice-glow-cyan'),
              ),
              child: Padding(
                padding: EdgeInsets.only(top: 144, bottom: bottom),
                child: Column(
                  children: <Widget>[
                    Text(
                      instruction,
                      key: const Key('voice-recording-instruction'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        height: AppFontScale.bodySmall.lineHeight,
                        color: tokens.color('chart-text'),
                        fontWeight: widget.cancelArmed
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 32),
                    AnimatedBuilder(
                      animation: _rhythm,
                      builder: (context, child) => CustomPaint(
                        key: const Key('voice-recording-rhythm'),
                        size: const Size(272, 20),
                        painter: _RecordingRhythmPainter(
                          phase: _rhythm.value,
                          color: tokens.color('chart-text'),
                          cancelArmed: widget.cancelArmed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordingGlowPainter extends CustomPainter {
  const _RecordingGlowPainter({required this.blue, required this.cyan});

  final Color blue;
  final Color cyan;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            blue.withValues(alpha: 0),
            blue.withValues(alpha: 0.08),
            blue,
            blue,
            cyan,
          ],
          stops: const <double>[0, 0.12, 0.40, 0.69, 1],
        ).createShader(rect),
    );
    // Side glows stay clear of the centre label's solid-blue contrast region.
    for (final center in <Offset>[
      Offset(-size.width * 0.17, size.height * 0.77),
      Offset(size.width * 1.17, size.height * 0.77),
    ]) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader =
              RadialGradient(colors: <Color>[cyan, cyan.withValues(alpha: 0)])
                  .createShader(
                    Rect.fromCircle(center: center, radius: size.width * 0.5),
                  ),
      );
    }
  }

  @override
  bool shouldRepaint(_RecordingGlowPainter oldDelegate) =>
      oldDelegate.blue != blue || oldDelegate.cyan != cyan;
}

class _RecordingRhythmPainter extends CustomPainter {
  const _RecordingRhythmPainter({
    required this.phase,
    required this.color,
    required this.cancelArmed,
  });

  final double phase;
  final Color color;
  final bool cancelArmed;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 57;
    final step = size.width / count;
    for (var i = 0; i < count; i++) {
      final edge = math.min(i, count - 1 - i);
      final opacity = (edge / 5).clamp(0.18, 1.0);
      final pulse = (math.sin(phase * math.pi * 2 + i * 0.55) + 1) / 2;
      final height = cancelArmed ? 5.0 : 5 + pulse * 4;
      final rect = Rect.fromCenter(
        center: Offset(step * (i + 0.5), size.height / 2),
        width: 2.6,
        height: height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()..color = color.withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_RecordingRhythmPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.color != color ||
      oldDelegate.cancelArmed != cancelArmed;
}
