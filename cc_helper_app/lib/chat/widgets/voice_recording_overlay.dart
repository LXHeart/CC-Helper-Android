import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// 按住录音时，手指所在区域决定松开后的动作。
enum VoiceRecordingDisplay {
  /// 隐藏录音提示。
  hidden,

  /// 松开发送。
  recording,

  /// 松开取消。
  cancelArmed,
}

/// 输入栏上方的聆听状态。浮层不参与手势命中。
class VoiceRecordingOverlay extends StatefulWidget {
  /// 创建录音浮层。
  const VoiceRecordingOverlay({
    super.key,
    required this.cancelArmed,
    this.transcript = '',
  });

  /// 当前整段听写。空串表示还没出字，null 表示本机听写不可用。
  final String? transcript;

  /// 上滑至取消区。
  final bool cancelArmed;

  @override
  State<VoiceRecordingOverlay> createState() => _VoiceRecordingOverlayState();
}

class _VoiceRecordingOverlayState extends State<VoiceRecordingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rhythm = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final Timer _clock;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _seconds = timer.tick);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _rhythm.stop();
    } else if (!_rhythm.isAnimating) {
      _rhythm.repeat();
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    _rhythm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final bottom =
        MediaQuery.paddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom;
    final bg = tokens.color('bg-chat');
    final accent = tokens.color(widget.cancelArmed ? 'danger' : 'green');
    final caption = TextStyle(fontSize: 12, color: tokens.color('sub'));
    final text = widget.transcript ?? '实时转写暂不可用';
    final maxHeight = math.max(
      65.0,
      MediaQuery.sizeOf(context).height - bottom - 390,
    );
    String digits(int n) => n.toString().padLeft(2, '0');
    return IgnorePointer(
      key: const Key('voice-recording-overlay'),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom + 106),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            key: const Key('voice-recording-panel'),
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [bg.withValues(alpha: 0), bg],
                stops: const [0, .21],
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 45, 12, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.color('green'),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 6),
                        ),
                        const SizedBox(width: 7),
                        Text('正在聆听', style: caption),
                        const SizedBox(width: 7),
                        Text(
                          '${digits(_seconds ~/ 60)}:${digits(_seconds % 60)}',
                          style: caption,
                        ),
                      ],
                    ),
                    const SizedBox(height: 17),
                    RepaintBoundary(
                      child: CustomPaint(
                        key: const Key('voice-recording-rhythm'),
                        size: const Size(130, 60),
                        painter: _RecordingWave(
                          _rhythm,
                          accent,
                          widget.cancelArmed || !_rhythm.isAnimating,
                        ),
                      ),
                    ),
                    const SizedBox(height: 13),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: 280,
                        maxWidth: 280,
                        minHeight: 65,
                        maxHeight: maxHeight,
                      ),
                      child: Center(
                        heightFactor: 1,
                        child: SingleChildScrollView(
                          primary: false,
                          reverse: true,
                          child: Text(
                            text,
                            key: const Key('voice-live-transcript'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: text.length > 110 ? 16 : 20,
                              fontWeight: FontWeight.w500,
                              height: 1.75,
                              letterSpacing: -.6,
                              color: tokens.color('text'),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      widget.cancelArmed ? '松开取消' : '松开发送，上滑取消',
                      key: const Key('voice-recording-instruction'),
                      style: widget.cancelArmed
                          ? caption.copyWith(color: accent)
                          : caption,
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

class _RecordingWave extends CustomPainter {
  _RecordingWave(this.rhythm, this.color, this.still)
    : super(repaint: still ? null : rhythm);
  final Animation<double> rhythm;
  final Color color;
  final bool still;
  static const _heights = [
    12,
    22,
    32,
    18,
    40,
    28,
    48,
    35,
    22,
    43,
    30,
    18,
    36,
    24,
    14,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final (i, height) in _heights.indexed) {
      final scale = still
          ? 1.0
          : .675 + .325 * math.cos(rhythm.value * 2 * math.pi - i * .38);
      final rect = Rect.fromCenter(
        center: Offset(2 + i * 9.0, size.height / 2),
        width: 4,
        height: height * scale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RecordingWave oldDelegate) =>
      oldDelegate.color != color || oldDelegate.still != still;
}
