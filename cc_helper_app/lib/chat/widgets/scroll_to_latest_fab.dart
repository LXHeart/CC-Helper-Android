// ============================================================================
// chat/widgets/scroll_to_latest_fab.dart —— 回到最新浮动钮（+ 未读角标）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.7（回到最新钮）
//
// 【口径】
//   · 上滚离开底部后，输入区上方右侧出现 40dp 圆钮（底 `--surface`、
//     `--shadow-float`、图标↓ `--primary-deep`、热区 ≥44dp）；
//   · 用户不在底部时 agent 新回复到达 → 角标显示未读数
//     （底 `--danger` + `#FFFFFF` 字；>9 显示 9+；0 不显示）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// 回到最新浮动钮。
class ScrollToLatestFab extends StatelessWidget {
  /// 构造回到最新浮动钮。
  const ScrollToLatestFab({
    super.key,
    required this.visible,
    required this.unread,
    required this.onPressed,
  });

  /// 是否可见（用户不在底部时）。
  final bool visible;

  /// 未读数。
  final int unread;

  /// 点击回调。
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    if (!visible) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: '回到最新消息',
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: tokens.color('surface'),
            shape: BoxShape.circle,
            boxShadow: tokens.shadow('shadow-float'),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Center(
                child: Icon(
                  Icons.arrow_downward,
                  size: 20,
                  color: tokens.color('primary-deep'),
                ),
              ),
              if (unread > 0)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 16),
                    decoration: BoxDecoration(
                      color: tokens.color('danger'),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        color: const Color(0xFFFFFFFF),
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
