part of 'extra_tools_pages.dart';

/// 可调字号、速度与令牌配色的手持弹幕配置。
class ExtraBarragePage extends StatefulWidget {
  /// 创建弹幕页面。
  const ExtraBarragePage({super.key});

  @override
  State<ExtraBarragePage> createState() => _BarrageState();
}

class _BarrageState extends _FormState<ExtraBarragePage> {
  double _fontSize = 96;
  double _seconds = 10;
  String _scheme = 'plain';

  @override
  Widget build(BuildContext context) => _toolPage(context, '手持弹幕', [
    field('barrage', '弹幕文案', initial: '你好，世界！', lines: 2),
    _slider('字号：${_fontSize.round()}', _fontSize, 48, 180, 22, (value) => setState(() => _fontSize = value)),
    _slider('滚动速度：每轮 ${_seconds.round()} 秒（越小越快）', _seconds, 3, 20, 17, (value) => setState(() => _seconds = value)),
    _choice('主题配色', _scheme, const {'plain': '随应用主题', 'blue': '蓝底白字', 'warm': '暖色醒目'}, (value) => setState(() => _scheme = value)),
    const Text('全屏时自动将竖屏画布旋转为横向大字，不修改系统方向。轻点屏幕可显示或隐藏返回按钮；多行文案按单行滚动。关闭动态效果时可滑动查看全文。'),
    _button('全屏展示', () {
      final value = text('barrage');
      if (value.isEmpty || value.length > 500) {
        run(() => throw const FormatException('文案须为 1–500 个字符'));
        return;
      }
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => BarrageDisplay(text: value.replaceAll(RegExp(r'\s+'), ' '), fontSize: _fontSize, seconds: _seconds.round(), scheme: _scheme),
      )).then((_) {}));
    }, id: 'fullscreen', primary: true),
    ...output,
  ]);
}

/// 全屏滚动或手动查阅已经校验的手持弹幕。
class BarrageDisplay extends StatefulWidget {
  /// 创建指定文案、字大小、轮播周期和配色的全屏预览。
  const BarrageDisplay({super.key, required this.text, required this.fontSize, required this.seconds, required this.scheme, this.onLayout});

  /// 真机性能测试统计实际排版次数，常规调用无需传入。
  final VoidCallback? onLayout;

  /// 已校验并压成一行的正文。
  final String text;

  /// 文案字号。
  final double fontSize;

  /// 一轮滚动耗时，单位为秒。
  final int seconds;

  /// 配色选项。
  final String scheme;

  @override
  State<BarrageDisplay> createState() => _BarrageDisplayState();
}

class _BarrageDisplayState extends State<BarrageDisplay> with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds));
  bool _showBack = true;
  TextPainter? _layout;

  TextPainter _measure(TextSpan span) {
    if (_layout?.text != span) {
      _layout?.dispose();
      _layout = TextPainter(text: span, textDirection: TextDirection.ltr)..layout();
      widget.onLayout?.call();
    }
    return _layout!;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      unawaited(_animation.repeat());
    }
  }

  @override
  void dispose() {
    _layout?.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _tokens(context);
    final background = t.color(switch (widget.scheme) { 'blue' => 'blue', 'warm' => 'warn-bg', _ => 'bg' });
    final foreground = t.color(switch (widget.scheme) { 'blue' => 'chart-text', 'warm' => 'warn', _ => 'text' });
    final style = TextStyle(
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w700,
      color: foreground,
    );
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: background,
      body: GestureDetector(
        key: const ValueKey('barrage-display'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showBack = !_showBack),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(builder: (context, constraints) => RotatedBox(
              quarterTurns: constraints.maxWidth < constraints.maxHeight ? 1 : 0,
              child: reduced
                  ? SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          key: const ValueKey('barrage-static'),
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(widget.text, style: style, softWrap: false),
                        ),
                      ),
                    )
                  : RepaintBoundary(
                      child: Semantics(
                        label: widget.text,
                        child: CustomPaint(
                          key: const ValueKey('barrage-scrolling'),
                          painter: _BarragePainter(
                            _measure(TextSpan(text: widget.text, style: style)),
                            _animation,
                          ),
                        ),
                      ),
                    ),
            )),
            if (_showBack)
              SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: FilledButton(
                      key: const ValueKey('leave-fullscreen'),
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: t.color('card'), foregroundColor: t.color('text')),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [LineIcon('back', color: t.color('text')), const SizedBox(width: 8), const Text('返回')]),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BarragePainter extends CustomPainter {
  _BarragePainter(this.layout, this.progress) : super(repaint: progress);

  final TextPainter layout;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    layout.paint(canvas, Offset(
      size.width - (size.width + layout.width) * progress.value,
      (size.height - layout.height) / 2,
    ));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BarragePainter oldDelegate) =>
      oldDelegate.layout != layout || oldDelegate.progress != progress;
}

/// 双游标、单位切换与校准系数可调的屏幕尺子。
class ExtraRulerPage extends StatefulWidget {
  /// 创建屏幕尺子。
  const ExtraRulerPage({super.key});

  @override
  State<ExtraRulerPage> createState() => _RulerState();
}

class _RulerState extends State<ExtraRulerPage> {
  bool _inches = false;
  double _calibration = 1;
  double _first = 80;
  double _second = 260;
  bool _dragFirst = true;
  static const double _height = 400;

  void _move(double y) {
    setState(() {
      final position = y.clamp(24.0, _height - 24).toDouble();
      if (_dragFirst) {
        _first = position;
      } else {
        _second = position;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _tokens(context);
    final unit = _inches ? 'inch' : 'cm';
    final distance = rulerDistance(_second - _first, inches: _inches, calibration: _calibration);
    return _toolPage(context, '屏幕尺子', [
      const Text('不同屏幕密度可能略有偏差，可用标准卡片校准'),
      const Text('以标称 96 逻辑像素/英寸绘制，并非设备真实物理 DPI。标准卡片长边 8.56 cm；请先校准，再测量。'),
      _toggle('英寸 inch（关闭为厘米 cm）', _inches, (value) => setState(() => _inches = value)),
      _slider('校准系数：${_calibration.toStringAsFixed(2)}', _calibration, 0.8, 1.2, 40, (value) => setState(() => _calibration = value)),
      Text('游标间距：${distance.toStringAsFixed(2)} $unit', key: const ValueKey('ruler-distance'), style: TextStyle(fontSize: 24, color: t.color('text'))),
      const Text('拖动任一游标，或在尺面上拖动最近的游标。也可使用下方按钮微调。'),
      Semantics(
        label: '双游标尺面',
        child: GestureDetector(
          key: const ValueKey('ruler-surface'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragDown: (details) {
            _dragFirst = (details.localPosition.dy - _first).abs() <=
                (details.localPosition.dy - _second).abs();
          },
          onVerticalDragStart: (details) => _move(details.localPosition.dy),
          onVerticalDragUpdate: (details) => _move(details.localPosition.dy),
          child: Container(
            height: _height,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(color: t.color('card'), borderRadius: BorderRadius.all(t.radius('r-xl'))),
            child: CustomPaint(
              painter: _RulerPainter(_inches, _calibration, _first, _second, t.color('text'), t.color('blue-d'), t.color('line')),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
      for (final first in [true, false])
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('游标 ${first ? 'A' : 'B'} 微调'),
          _actions([
            _button('向上 1 px', () { _dragFirst = first; _move((first ? _first : _second) - 1); }),
            _button('向下 1 px', () { _dragFirst = first; _move((first ? _first : _second) + 1); }),
          ]),
        ]),
    ]);
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter(this.inches, this.calibration, this.first, this.second, this.ink, this.cursor, this.line);
  final bool inches;
  final double calibration;
  final double first;
  final double second;
  final Color ink;
  final Color cursor;
  final Color line;

  void _label(Canvas canvas, String text, Offset offset, Color color) {
    final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: 13, color: color)), textDirection: TextDirection.ltr)..layout();
    painter.paint(canvas, offset);
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink..strokeWidth = 1;
    final step = 96 * calibration / (inches ? 16 : 25.4);
    final major = inches ? 16 : 10;
    for (var tick = 0; tick * step < size.height; tick++) {
      final y = tick * step;
      final length = tick % major == 0 ? 36.0 : tick % (inches ? 8 : 5) == 0 ? 26.0 : 16.0;
      canvas.drawLine(Offset(0, y), Offset(length, y), paint);
      if (tick % major == 0) _label(canvas, '${tick ~/ major}', Offset(42, y + 2), ink);
    }
    paint.color = line;
    canvas.drawLine(const Offset(70, 0), Offset(70, size.height), paint);
    paint.color = cursor;
    paint.strokeWidth = 2;
    for (final entry in [(first, 'A'), (second, 'B')]) {
      canvas.drawLine(Offset(0, entry.$1), Offset(size.width, entry.$1), paint);
      _label(canvas, '↕ ${entry.$2}', Offset(size.width - 48, entry.$1 - 20), cursor);
    }
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) => oldDelegate.inches != inches || oldDelegate.calibration != calibration || oldDelegate.first != first || oldDelegate.second != second || oldDelegate.ink != ink || oldDelegate.cursor != cursor || oldDelegate.line != line;
}
