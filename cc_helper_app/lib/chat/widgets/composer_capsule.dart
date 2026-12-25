import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// Theme-token styled shell for the bottom chat composer capsule.
///
/// Obsidian chat input shell with a card surface, fine border and light shadow.
class ComposerCapsule extends StatelessWidget {
  /// Creates a capsule.
  const ComposerCapsule({
    super.key,
    required this.child,
    this.recording = false,
    this.cancelArmed = false,
  });

  /// 是否正在录音。
  final bool recording;

  /// 松开手指是否取消。
  final bool cancelArmed;

  /// Capsule contents.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      key: const Key('chat-capsule'),
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.fromLTRB(13, 6, 7, 6),
      decoration: BoxDecoration(
        color: tokens.color(
          recording ? (cancelArmed ? 'cancel-bg' : 'mint') : 'card',
        ),
        border: Border.all(
          color: tokens.color(
            recording ? (cancelArmed ? 'danger' : 'green') : 'line',
          ),
        ),
        borderRadius: BorderRadius.all(tokens.radius('r-composer')),
        boxShadow: tokens.shadow('sh1'),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
