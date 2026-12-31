import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../brand/brand_card.dart';
import '../tokens/app_tokens.dart';
import 'island_hints.dart';
import 'island_preferences.dart';

String _remaining(int minutes) {
  if (minutes < 60) return '$minutes 分钟后';
  if (minutes >= 1440) return '${minutes ~/ 1440} 天后';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} 小时后' : '${minutes ~/ 60} 小时 $rest 分钟后';
}

/// Fixed-dark conversation capsule that toggles the island menu.
class IslandCapsule extends ConsumerWidget {
  /// Creates the capsule; the host owns its expanded state.
  const IslandCapsule({
    super.key,
    required this.expanded,
    required this.onTap,
    this.imageRole = BrandImageRole.avatar,
  });

  /// 对话页使用可单独设置的图标，其余入口使用头像。
  final BrandImageRole imageRole;

  /// Whether the anchored menu is currently open.
  final bool expanded;

  /// Toggles the menu without building a second state layer here.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hints = ref.watch(islandHintProvider);
    final hint = hints.firstOrNull;
    final prefs = ref.watch(islandPreferencesProvider).value;
    final off =
        prefs != null &&
        !IslandHintKind.values.any((kind) => prefs.rule(kind).enabled);
    final title = hints.length > 1
        ? hints
              .map(
                (item) =>
                    '${item.kind.label} ${_remaining(item.minutes)} ${item.title}',
              )
              .join(' · ')
        : hint?.title ?? (off ? '功能菜单' : '暂无近期事项');
    final caption = hints.length != 1 || hint == null
        ? null
        : '${hint.kind.label} · ${_remaining(hint.minutes)}';
    const tokens = AppTokens.dark;
    final border = tokens
        .color('chart-text')
        .withValues(alpha: expanded ? 0.24 : 0.14);
    return Semantics(
      container: true,
      button: true,
      expanded: expanded,
      onTap: onTap,
      label: expanded ? '收起功能菜单' : '打开功能菜单',
      value: caption == null ? title : '$caption，$title',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          key: const Key('island-capsule'),
          width: (MediaQuery.sizeOf(context).width * 0.72)
              .clamp(210.0, 260.0)
              .toDouble(),
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          decoration: BoxDecoration(
            color: tokens.color('island'),
            border: Border.all(color: border),
            borderRadius: BorderRadius.all(tokens.radius('r-pill')),
            boxShadow: tokens.shadow('sh2'),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BrandCard(size: 32, circle: true, role: imageRole),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption != null)
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Color.lerp(
                            tokens.color('chart-text'),
                            tokens.color('ok'),
                            0.3,
                          ),
                        ),
                      ),
                    _islandTitle(
                      context,
                      text: title,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: tokens.color('chart-text'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _islandTitle(
  BuildContext context, {
  required String text,
  required TextStyle style,
}) {
  if (MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context)) {
    return Text(
      text,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
  return _Marquee(text: text, style: style);
}

class _Marquee extends StatefulWidget {
  const _Marquee({required this.text, required this.style});
  final String text;
  final TextStyle style;

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this);
  static const _gap = 32.0;
  static const _speed = 50.0;
  bool _paused = false;

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    final label = Text(widget.text, style: style, softWrap: false, maxLines: 1);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (width <= constraints.maxWidth) {
          _animation.stop();
          return label;
        }
        final distance = width + _gap;
        final duration = Duration(
          microseconds: (distance * Duration.microsecondsPerSecond / _speed)
              .round(),
        );
        if (_animation.duration != duration ||
            !_animation.isAnimating && !_paused) {
          _animation.duration = duration;
          if (!_paused) _animation.repeat();
        }
        void resume() {
          if (!_paused) return;
          _paused = false;
          _animation.repeat();
        }

        return Listener(
          onPointerDown: (_) {
            _paused = true;
            _animation.stop();
          },
          onPointerUp: (_) => resume(),
          onPointerCancel: (_) => resume(),
          child: GestureDetector(
            onLongPress: () {},
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                fit: OverflowBoxFit.deferToChild,
                maxWidth: double.infinity,
                child: AnimatedBuilder(
                  animation: _animation,
                  builder: (context, child) => Transform.translate(
                    key: const Key('island-marquee'),
                    offset: Offset(-distance * _animation.value, 0),
                    child: child,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      label,
                      const SizedBox(width: _gap),
                      label,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
