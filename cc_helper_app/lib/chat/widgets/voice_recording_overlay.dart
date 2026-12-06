import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';

/// Recording feedback reported without changing the hold surface's geometry.
enum VoiceRecordingDisplay {
  /// No active hold; hide the overlay immediately.
  hidden,

  /// Recording while the pointer remains in the send area.
  recording,

  /// Pointer has entered the cancel area.
  cancelArmed,
}

/// Recording overlay, Direction-C style (proposal §5.1 item 8, prototype
/// shots-chat.js `voiceOverlay`):
///
/// · 整屏淡化遮罩（`veil` 令牌）——按原型 `pointer-events:none`，不拦截指针；
/// · 顶部品牌头像（蓝圆 spark）+「CC Helper」+麦克风+「聆听中」状态胶囊；
/// · 底部穹顶 = 以底边中点为圆心的椭圆径向渐变（rx 随屏宽、ry 267）+
///   底部 75px 向青色提亮；取消态同几何，底色换 `cancel-bg`、文字与点阵换
///   `cancel-fg`（提案 §5.1 用户裁决：淡粉底 + 红字）。
///
/// Place above the composer in a Stack (full-screen). Pointer events always
/// pass through to the original hold surface, including when the finger
/// enters the cancel area.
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
    // 取消态：提示与点阵换 cancel-fg（红），正常态保持纯白。
    final frontColor = tokens.color(
      widget.cancelArmed ? 'cancel-fg' : 'chart-text',
    );
    return IgnorePointer(
      key: const Key('voice-recording-overlay'),
      child: Semantics(
        liveRegion: true,
        label: instruction,
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // 整屏淡化遮罩（veil 令牌；外层 IgnorePointer = 原型 pointer-events:none）。
              ColoredBox(
                key: const Key('voice-recording-veil'),
                color: tokens.mask('veil'),
              ),
              // 顶部品牌头像 + 状态胶囊（新增 UI；sh2 投影，真源 §4）。
              Positioned(
                left: 0,
                right: 0,
                top: 104,
                child: Column(
                  children: <Widget>[
                    Container(
                      key: const Key('voice-recording-avatar'),
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: tokens.color('blue'),
                        shape: BoxShape.circle,
                        boxShadow: tokens.shadow('sh2'),
                      ),
                      child: Center(
                        child: LineIcon(
                          'spark',
                          size: 36,
                          color: tokens.color('chart-text'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('voice-recording-pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.color('card'),
                        borderRadius: BorderRadius.all(tokens.radius('r-blk')),
                        boxShadow: tokens.shadow('sh2'),
                      ),
                      child: Column(
                        children: <Widget>[
                          Text(
                            'CC Helper',
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              fontWeight: FontWeight.w600,
                              color: tokens.color('text'),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              LineIcon(
                                'mic',
                                size: 16,
                                color: tokens.color('sub'),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '聆听中',
                                style: TextStyle(
                                  fontSize: AppFontScale.micro.size,
                                  color: tokens.color('sub'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // 底部穹顶光晕 + 提示 + 点阵（高度契约不变：300 + 底部安全区）。
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SizedBox(
                  width: double.infinity,
                  height: 300 + bottom,
                  child: CustomPaint(
                    painter: _RecordingGlowPainter(
                      glow: tokens.color('voice-glow-blue'),
                      cyan: tokens.color('voice-glow-cyan'),
                      cancelBase: tokens.color('cancel-bg'),
                      cancelArmed: widget.cancelArmed,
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
                              color: frontColor,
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
                                color: frontColor,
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
            ],
          ),
        ),
      ),
    );
  }
}

/// 穹顶画笔（提案 §5.1 第 8 条第 4 点）：
///
/// · 发送态 = 底色 `voice-glow-blue` 的椭圆穹顶（圆心 = 底边中点，rx 随屏宽
///   按原型 450/375 放缩、ry = 267；渐变沿原型 stops 0/.68/.77/.85/1）
///   叠一层「底部 75px 向 `voice-glow-cyan` 提亮」；
/// · 取消态 = 同几何、底色换 `cancel-bg`（淡粉 / 深酒红），无提亮层。
/// 上一版的全宽线性 + 左右径向侧光（方向与参考图相反）随方向 C 重写移除。
class _RecordingGlowPainter extends CustomPainter {
  const _RecordingGlowPainter({
    required this.glow,
    required this.cyan,
    required this.cancelBase,
    required this.cancelArmed,
  });

  final Color glow;
  final Color cyan;
  final Color cancelBase;
  final bool cancelArmed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _dome(canvas, rect, size, cancelArmed ? cancelBase : glow);
    if (cancelArmed) return;
    // 底部 75px 向浅色（青）过渡：原型 linear-gradient 0.75 → 1。
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            cyan.withValues(alpha: 0),
            cyan.withValues(alpha: .6),
          ],
          stops: const <double>[0.75, 1],
        ).createShader(rect),
    );
  }

  /// 以底边中点为圆心的椭圆穹顶（rx 随屏宽 450/375 比例、ry = 267）。
  void _dome(Canvas canvas, Rect rect, Size size, Color base) {
    final rx = size.width * 450 / 375;
    const ry = 267.0;
    canvas.save();
    canvas.translate(size.width / 2, size.height);
    canvas.scale(rx, ry);
    canvas.drawRect(
      // 缩放后坐标系：可见区域约 x ∈ ±0.42、y ∈ [-1.13, 0]；取裕量画满。
      const Rect.fromLTRB(-2, -2, 2, 0),
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            base,
            base,
            base.withValues(alpha: .76),
            base.withValues(alpha: .5),
            base.withValues(alpha: 0),
          ],
          stops: const <double>[0, 0.68, 0.77, 0.85, 1],
          // Rect.fromCircle 是 factory 构造（非 const）→ 这里不能带 const。
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RecordingGlowPainter oldDelegate) =>
      oldDelegate.glow != glow ||
      oldDelegate.cyan != cyan ||
      oldDelegate.cancelBase != cancelBase ||
      oldDelegate.cancelArmed != cancelArmed;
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
