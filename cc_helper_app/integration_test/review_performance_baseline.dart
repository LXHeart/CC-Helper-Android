// Baseline from ddb7c081. Used only by the device benchmark.
import 'dart:async';
import 'dart:math';

import 'package:cc_helper_app/agent/schedule_rules.dart';
import 'package:cc_helper_app/outreach/planning.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:material_ui/material_ui.dart';

class BaselineBarrageDisplay extends StatefulWidget {
  const BaselineBarrageDisplay({
    super.key,
    required this.text,
    required this.fontSize,
    required this.seconds,
    required this.scheme,
  });
  final String text;
  final double fontSize;
  final int seconds;
  final String scheme;

  @override
  State<BaselineBarrageDisplay> createState() => _BarrageDisplayState();
}

class _BarrageDisplayState extends State<BaselineBarrageDisplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.seconds),
  );
  bool _showBack = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _animation.stop();
      _animation.value = 0.5;
    } else if (!_animation.isAnimating) {
      unawaited(_animation.repeat());
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(Theme.of(context).brightness);
    final background = t.color(switch (widget.scheme) {
      'blue' => 'blue',
      'warm' => 'warn-bg',
      _ => 'bg',
    });
    final foreground = t.color(switch (widget.scheme) {
      'blue' => 'chart-text',
      'warm' => 'warn',
      _ => 'text',
    });
    return Scaffold(
      backgroundColor: background,
      body: GestureDetector(
        key: const ValueKey('barrage-display'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showBack = !_showBack),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => RotatedBox(
                quarterTurns: constraints.maxWidth < constraints.maxHeight
                    ? 1
                    : 0,
                child: AnimatedBuilder(
                  animation: _animation,
                  builder: (_, _) => Semantics(
                    label: widget.text,
                    child: CustomPaint(
                      painter: _BaselinePainter(
                        widget.text,
                        widget.fontSize,
                        _animation.value,
                        foreground,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            if (_showBack)
              SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: FilledButton(
                      key: const ValueKey('leave-fullscreen'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: t.color('card'),
                        foregroundColor: t.color('text'),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LineIcon('back', color: t.color('text')),
                          const SizedBox(width: 8),
                          const Text('返回'),
                        ],
                      ),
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

class _BaselinePainter extends CustomPainter {
  const _BaselinePainter(this.text, this.fontSize, this.progress, this.color);
  final String text;
  final double fontSize;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    painter.paint(
      canvas,
      Offset(
        size.width - (size.width + painter.width) * progress,
        (size.height - painter.height) / 2,
      ),
    );
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_BaselinePainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.fontSize != fontSize ||
      oldDelegate.progress != progress ||
      oldDelegate.color != color;
}

typedef BaselineConflict = ({
  String id,
  ScheduleEvent first,
  ScheduleEvent second,
  int minute,
  String day,
  int overlap,
  ScheduleEvent? plan,
});

class BaselineSchedule {
  BaselineSchedule(this.view);

  final PlanView view;

  /// 只取真实相交的两场，忽略全天、推算时长、相邻和已经开始的场次。
  List<BaselineConflict> get conflicts {
    return [..._conflictsOn(0), ..._conflictsOn(1)];
  }

  List<BaselineConflict> _conflictsOn(int offset) {
    final now = view.now;
    final day = dayOf(plusDays(now, offset));
    // 同一来源在同一天只展开一次。同名同时间的独立记录仍须判断冲突。
    final seen = <String>{};
    final rows = [
      for (final e in view.events)
        if (seen.add(e.id) &&
            e.startTime != null &&
            e.endTime != null &&
            !RegExp(r'取消|无需参加|不用参加|不参加').hasMatch(e.note))
          for (final b in blocks(e, day))
            if ((offset == 1 || b.start > now.hour * 60 + now.minute) &&
                b.start == scheduleMinuteOfDay(e.startTime))
              (e, b),
    ]..sort((a, b) => a.$2.start.compareTo(b.$2.start));
    final result = <BaselineConflict>[];
    for (var i = 0; i < rows.length; i++) {
      final (a, from) = rows[i];
      for (final (b, to) in rows.skip(i + 1)) {
        if (to.start >= from.end) break;
        if (offset != 0 &&
            (![a, b].every(needsCoordination) ||
                view.movable(a) ||
                view.movable(b))) {
          continue;
        }
        final id = stamp([
          day,
          ([a.id, b.id]..sort()),
          to.start,
          min(from.end, to.end),
        ]);
        result.add((
          id: id,
          first: a,
          second: b,
          minute: from.start + 1440 * offset,
          day: day,
          overlap: min(from.end, to.end) - to.start,
          plan: view.movable(a)
              ? a
              : view.movable(b)
              ? b
              : null,
        ));
      }
    }
    return result;
  }
}
