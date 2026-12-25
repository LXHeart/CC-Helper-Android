import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'island_preferences.dart';

/// 菜单打开动效时长。
const Duration islandMenuOpenDuration = Duration(milliseconds: 120);

/// 菜单关闭动效时长。
const Duration islandMenuCloseDuration = Duration(milliseconds: 100);

/// 菜单统一动效：从顶部锚点轻微放大并淡入，不回弹、不过冲。
Widget islandMenuTransition(Widget child, Animation<double> animation) {
  final curved = animation.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  return FadeTransition(
    opacity: curved,
    child: ScaleTransition(
      alignment: Alignment.topCenter,
      scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
      child: child,
    ),
  );
}

/// Anchored three-column menu driven by the persisted island preference.
class IslandMenu extends StatelessWidget {
  /// Creates the menu; the host owns positioning, outside taps and back.
  const IslandMenu({
    super.key,
    required this.preferences,
    required this.onSelected,
  });

  /// Current order and hidden destinations.
  final IslandPreferences preferences;

  /// Reports the destination chosen by the user.
  final ValueChanged<IslandDestination> onSelected;

  @override
  Widget build(BuildContext context) {
    const tokens = AppTokens.dark;
    final width = math.min(
      320.0,
      math.max(0.0, MediaQuery.sizeOf(context).width - 28),
    );
    final destinations = preferences.visible;
    return SizedBox(
      width: width,
      child: Container(
        key: const Key('island-menu-panel'),
        constraints: const BoxConstraints(maxHeight: 162),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: tokens.color('island').withValues(alpha: 0.96),
          border: Border.all(
            color: tokens.color('chart-text').withValues(alpha: 0.14),
          ),
          borderRadius: BorderRadius.all(tokens.radius('r-scenario')),
          boxShadow: tokens.shadow('sh3'),
        ),
        child: GridView.builder(
          key: const Key('island-menu-grid'),
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          primary: false,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 7,
            crossAxisSpacing: 7,
            mainAxisExtent: 44,
          ),
          itemCount: destinations.length,
          itemBuilder: (context, index) {
            final destination = destinations[index];
            return GestureDetector(
              key: Key('island-menu-${destination.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(destination),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.color('block'),
                  border: Border.all(
                    color: tokens.color('chart-text').withValues(alpha: 0.1),
                  ),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  destination.label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    fontWeight: AppFontScale.micro.weight,
                    height: AppFontScale.micro.lineHeight,
                    color: tokens.color('chart-text'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
