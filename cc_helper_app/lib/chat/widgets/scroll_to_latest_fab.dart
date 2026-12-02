// ============================================================================
// chat/widgets/scroll_to_latest_fab.dart —— 回到最新浮动钮（+ 未读角标）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.7（回到最新钮 + AD-028 停靠避让）/ §7.3
//
// 【口径】
//   · 上滚离开底部后出现：**视觉 40dp、热区 ≥44dp**（§2.7；外层 44 命中区、
//     内层 40 视觉圆），底 `--surface`、`--shadow-float`、图标↓ `--primary-deep`；
//     停靠落点由 chat_page 的固定停靠带（AD-028 · S02-1）负责，本组件只画钮；
//   · 用户不在底部时 agent 新回复到达 → 角标显示未读数（>9 显示 9+；0 不显示）；
//     ⚠️ **S02-4（§7.3）**：角标两主题分流——浅色 = `--danger` 底 + 纯白字
//     （V22 深底纯白字面量）；深色 = `--danger-bg` 底 + `--danger` 字 +
//     `--line-danger` 1dp 描边（**不沿浅色红底白字**：深色 --danger 上白字
//     对比度仅约 2.5:1，低于 4.5:1）。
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
        child: SizedBox(
          width: 44, // 热区 ≥44（§2.7/§7.1）。
          height: 44,
          child: Center(
            child: Container(
              width: 40, // 视觉 40（§2.7「视觉40、热区≥44」）。
              height: 40,
              decoration: BoxDecoration(
                color: tokens.color('surface'),
                shape: BoxShape.circle,
                boxShadow: tokens.shadow('shadow-float'),
                border: Border.all(color: tokens.color('line'), width: 1),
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
                      child: _unreadBadge(context, tokens),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 未读角标（**两主题分流** · S02-4 / §7.3）。
  Widget _unreadBadge(BuildContext context, AppTokenSet tokens) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg;
    final Color fg;
    final Border? border;
    if (isDark) {
      // 深色档：--danger-bg 底 + --danger 字 + --line-danger 描边（§7.3）。
      bg = tokens.color('danger-bg');
      fg = tokens.color('danger');
      border = Border.all(color: tokens.color('line-danger'), width: 1);
    } else {
      // 浅色档：--danger 底 + 纯白字（V22 深底纯白字字面量）。
      bg = tokens.color('danger');
      fg = tokens.color('chart-text');
      border = null;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      constraints: const BoxConstraints(minWidth: 16),
      decoration: BoxDecoration(
        color: bg,
        border: border,
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        unread > 9 ? '9+' : '$unread',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: AppFontScale.micro.size, color: fg),
      ),
    );
  }
}
