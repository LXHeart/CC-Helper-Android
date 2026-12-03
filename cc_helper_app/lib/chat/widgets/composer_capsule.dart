import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// Theme-token styled shell for the bottom chat composer capsule.
class ComposerCapsule extends StatelessWidget {
  /// Creates a capsule with an optional focus outline.
  const ComposerCapsule({
    super.key,
    required this.child,
    required this.focused,
  });

  /// Capsule contents.
  final Widget child;

  /// Whether the text field currently owns focus.
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      key: const Key('chat-capsule'),
      decoration: BoxDecoration(
        color: tokens.color('bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
        border: Border.all(
          color: tokens.color(focused ? 'primary-deep' : 'line-input'),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
