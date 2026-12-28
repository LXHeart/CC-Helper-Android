import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 在锚点外展示浮层，锚点本身始终保持原尺寸。
class AnchoredPanel extends StatelessWidget {
  const AnchoredPanel({
    super.key,
    required this.controller,
    required this.child,
    required this.panel,
    required this.onDismiss,
    this.above = false,
    this.inset = 0,
  });
  final OverlayPortalController controller;
  final Widget child;
  final Widget panel;
  final VoidCallback onDismiss;
  final bool above;
  final double inset;

  @override
  Widget build(BuildContext context) {
    // Scaffold 已消费底部键盘高度，浮层以整个视图为坐标系。
    return MediaQuery.fromView(
      view: View.of(context),
      child: Builder(builder: _buildPanel),
    );
  }

  Widget _buildPanel(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safe = MediaQuery.paddingOf(context);
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: controller,
      overlayChildBuilder: (context, info) {
        final anchor = MatrixUtils.transformPoint(
          info.childPaintTransform,
          Offset.zero,
        );
        final bottom = anchor.dy + info.childSize.height;
        final below = info.overlaySize.height - bottom - keyboard - safe.bottom;
        final up =
            (above && anchor.dy - safe.top >= 140) ||
            (below < 240 && anchor.dy - safe.top > below);
        final maxHeight = math.max(
          0.0,
          up
              ? math.min(anchor.dy, info.overlaySize.height - keyboard) -
                    safe.top
              : below,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
              ),
            ),
            Positioned(
              left: anchor.dx + inset,
              width: math.max(0.0, info.childSize.width - 2 * inset),
              top: up ? null : bottom,
              bottom: up
                  ? math.max(keyboard, info.overlaySize.height - anchor.dy)
                  : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: Material(type: MaterialType.transparency, child: panel),
              ),
            ),
          ],
        );
      },
      child: child,
    );
  }
}
