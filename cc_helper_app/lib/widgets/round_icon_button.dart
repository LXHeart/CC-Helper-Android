// ============================================================================
// widgets/round_icon_button.dart —— 40px 圆形卡底钮（带 sh1）
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md §1 C4 / §7 / §9.3
//       + AD-046（用户 2026-12-06 裁决：返回钮保留投影，跟参考图一致）
//
// 【用途】
//   二级页左上角 40px 圆形返回钮与 today 刷新钮等"卡底圆钮"的**统一底座**——
//   波次 2 各区域任务引用本件，不各自手搓。它是唯一带投影（sh1）的常驻
//   控件族；卡片 / 气泡 / 底栏仍无投影。
//
// 【规格】（真源 §7）
//   · 视觉 40、热区 ≥44（沿用 O-2 / §2.7 口径）；
//   · 底 `card`、投影 `sh1`、无边框；
//   · 内容缺省为 [LineIcon]（C2：24 栅格 / 1.8 描边 / currentColor），返回钮
//     原型用 22px `back`；
//   · 禁用态：投影保留、内容走 `faint`（置灰图形通道）。
// ============================================================================

import 'package:flutter/widgets.dart';

import '../tokens/app_tokens.dart';
import 'line_icons.dart';

/// 40px 圆形卡底钮（视觉 40 / 热区 44；投影 sh1；无边框）。
class RoundIconButton extends StatelessWidget {
  /// 构造圆钮。[icon] 与 [child] 二选一；都给时以 [child] 为准。
  const RoundIconButton({
    super.key,
    this.icon,
    this.child,
    this.onPressed,
    this.semanticLabel,
    this.iconSize = 22,
    this.iconColor,
  }) : assert((icon == null) != (child == null), 'icon 与 child 恰给其一');

  /// 线性图标 key（[LineIcon]；与原型 ICONS 表同名）。
  final String? icon;

  /// 自绘内容（需要徽章 / 多元素时用；盖过 [icon]）。
  final Widget? child;

  /// 点击回调（null = 禁用态）。
  final VoidCallback? onPressed;

  /// 无障碍语义（如「返回」「刷新」；必须给，按钮无文字）。
  final String? semanticLabel;

  /// 图标边长（缺省 22，与原型 `.backbtn` 的 `ic('back', 22)` 一致）。
  final double iconSize;

  /// 覆盖图标色（缺省 `text`；禁用时 `faint`）。
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final bool enabled = onPressed != null;
    final Widget content =
        child ??
        LineIcon(
          icon!,
          size: iconSize,
          color:
              iconColor ??
              (enabled ? tokens.color('text') : tokens.color('faint')),
        );
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44, // 热区 ≥44（§2.7 / O-2 口径）。
          height: 44,
          child: Center(
            child: Container(
              width: 40, // 视觉 40（真源 §7：唯一带投影常驻控件）。
              height: 40,
              decoration: BoxDecoration(
                color: tokens.color('card'),
                shape: BoxShape.circle,
                boxShadow: tokens.shadow('sh1'),
              ),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}
