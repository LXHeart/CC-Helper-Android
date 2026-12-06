import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// Theme-token styled shell for the bottom chat composer capsule.
///
/// 方向 C（原型 .composer）：白卡底、r-composer 30 圆角、无描边、常驻 sh2
/// 投影；B 的「聚焦转 primary-deep 描边」随 line-input 描边一起移除。
class ComposerCapsule extends StatelessWidget {
  /// Creates a capsule.
  const ComposerCapsule({super.key, required this.child});

  /// Capsule contents.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      key: const Key('chat-capsule'),
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-composer')),
        boxShadow: tokens.shadow('sh2'),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
