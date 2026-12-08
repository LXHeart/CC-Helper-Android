// ============================================================================
// chat/widgets/brand_mascot_overlay.dart —— 对话页顶部正中的**品牌浮层图标**
// ----------------------------------------------------------------------------
// 依据：docs/design/brand-2026-12-07/proposal.md §1~§2（用户 2026-12-07 裁决）
//       + docs/design/brand-2026-12-07/preview/index.html（原型 mascot-float）
//
// 【用户裁决（照抄，不二次解释）】
//   ① 浮层**一直挂在顶部正中**，**不避让遮挡**——首条消息照常从顶部开始，
//      头像直接压在消息上；
//   ② 图标用**整卡**、**圆角方**；
//   ③ 图标**下面不加任何文字**（名牌、标题、标签一律没有）。
//
// 【为什么是浮层而不是列表项】
//   它是**悬浮在消息流之上**的固定控件（原型 position:absolute 覆盖 .scroll）
//   → 滚动消息时它不动，且不占布局（不把首条消息往下推）。
//
// 【点击行为】
//   点图标 → 进入口页（/hub）。入口页顶部大头像用**同一 Hero tag** →
//   共享元素把图标「原位放大」成大头像，即用户裁决 ④「以图标为原点展开」。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../brand/brand_card.dart';

/// 对话页顶部正中的品牌浮层图标（整卡圆角方 · 无文字 · 可点）。
class BrandMascotOverlay extends StatelessWidget {
  /// 构造浮层图标。
  const BrandMascotOverlay({super.key, required this.onTap});

  /// 点击回调（进入口页）。
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'CC · 打开入口页',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const BrandCard(
          key: Key('chat-brand-mascot'),
          size: 84,
          role: BrandImageRole.chatIcon,
          heroTag: kCcBrandHeroTag,
        ),
      ),
    );
  }
}
