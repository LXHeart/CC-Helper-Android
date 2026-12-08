// ============================================================================
// brand/brand_card.dart —— CC 品牌整卡图（**唯一**品牌图入口）
// ----------------------------------------------------------------------------
// 依据：docs/design/brand-2026-12-07/proposal.md §1~§3（CC 品牌改版）
//       + docs/design/brand-2026-12-07/preview/index.html（原型定稿）
//
// 【是什么】
//   一张**整卡圆角方**品牌图（assets/brand/cc_card.png，288×288 RGBA）：四角圆角
//   与透明外沿**已烘焙在位图里**（实测不透明包围盒 7..505 / 512，四周留 ~1.4%
//   透明边）→ 本组件**不再叠圆角裁剪**，避免二次裁角把圆角啃小。
//
// 【角色与偏好】
//   ① chatIcon：对话顶部浮层与空态入口，可独立设置或跟随头像；
//   ② avatar：入口页头像与语音录制头像，默认使用同一张品牌卡。
//   配置从 brandAppearanceProvider 读取，未读取成功时显示默认卡。
//   预览可传 source，只有保存成功的偏好才影响正式角色。
//
// 【零裸色纪律】
//   本文件不含任何色值字面量（scan_bare_colors 覆盖）；投影取令牌。
// ============================================================================

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'brand_models.dart';
import 'brand_preferences.dart';

export 'brand_models.dart' show BrandImageRole;

/// 浮层图标 → 入口页大头像的共享元素 tag（两条路由各挂一个，同屏唯一）。
const String kCcBrandHeroTag = 'cc-brand-hero';

/// 品牌整卡图的资源路径（pubspec 的 assets/brand/ 段已登记）。
const String kBrandCardAsset = 'assets/brand/cc_card.png';

/// 品牌整卡图（圆角方；尺寸可选）。
///
/// ⚠️ **不做二次圆角裁剪**：圆角已烘焙在位图里（见文件头实测），再叠一层
///   ClipRRect 会把已烘焙的圆角啃掉一圈、看起来更方。
class BrandCard extends ConsumerWidget {
  /// 构造品牌整卡图。
  const BrandCard({
    super.key,
    this.size = 84,
    this.semanticLabel,
    this.heroTag,
    this.circle = false,
    this.role = BrandImageRole.avatar,
    this.source,
  });

  /// 边长（px）；对话页浮层 84 / 空态 hero 88 / 入口页大头像 84。
  final double size;

  /// 无障碍语义（如「CC · 打开入口页」；可空）。
  final String? semanticLabel;

  /// Hero 共享元素 tag（**可空**：仅浮层 → 入口页这一跳用）。
  ///
  /// ⚠️ Hero 要求**同一时刻全树唯一**：对话页浮层与入口页大头像各挂一个，
  ///   但它们分属两条路由 → 不冲突。空态入口与顶部浮层互斥，均使用同一 tag。
  final Object? heroTag;

  /// 圆形裁剪（**仅语音浮层头像用**：原型 `.vava-img` 是 border-radius 50%，
  /// 与浮层图标的圆角方是**两种不同形状**——按原型截图逐张目视核对过）。
  ///
  /// ⚠️ 圆形档要**盖住**位图自带的圆角（否则方卡的角会露在圆外）；
  ///   圆角方档则**不能**再叠裁剪（会啃小已烘焙的圆角）。
  final bool circle;

  /// Defaults to the hub/voice avatar; chat consumers explicitly use chatIcon.
  final BrandImageRole role;

  /// An unsaved preview choice. Null follows the persisted choice for [role].
  final BrandImageSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final selected =
        source ??
        (ref.watch(brandAppearanceProvider).asData?.value ??
                const BrandAppearance())
            .imageFor(role);
    final image = _image(selected, tokens);
    final content = DecoratedBox(
      decoration: BoxDecoration(boxShadow: tokens.shadow('sh2')),
      child: circle ? ClipOval(child: image) : image,
    );
    final wrapped = heroTag == null
        ? content
        : Hero(
            tag: heroTag!,
            flightShuttleBuilder: _brandFlight,
            child: _BrandHeroImage(source: selected, child: content),
          );
    if (semanticLabel == null) return wrapped;
    return Semantics(image: true, label: semanticLabel, child: wrapped);
  }

  Widget _defaultImage() => Image.asset(
    kBrandCardAsset,
    width: size,
    height: size,
    fit: BoxFit.cover,
    // 语义交给外层 Semantics（图片本身不重复播报）。
    excludeFromSemantics: true,
  );

  Widget _image(BrandImageSource selected, AppTokenSet tokens) {
    if (selected.kind == BrandImageKind.card) return _defaultImage();
    if (selected.kind == BrandImageKind.photo) {
      if (!BrandImageSource.isOwnedPath(selected.path)) return _defaultImage();
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * .27),
        child: Image.file(
          File(selected.path!),
          key: ValueKey<String>(selected.path!),
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: 768,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => _defaultImage(),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.color(
          selected.kind == BrandImageKind.wordmark ? 'blue-bg' : 'ok-bg',
        ),
        borderRadius: BorderRadius.circular(size * .27),
      ),
      child: selected.kind == BrandImageKind.wordmark
          ? Text(
              'CC',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: tokens.color('blue-d'),
                fontSize: size * .40,
                fontWeight: FontWeight.w700,
                letterSpacing: -size * .025,
                decoration: TextDecoration.none,
              ),
            )
          : LineIcon('spark', size: size * .52, color: tokens.color('ok')),
    );
  }
}

class _BrandHeroImage extends StatelessWidget {
  const _BrandHeroImage({required this.source, required this.child});

  final BrandImageSource source;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

Widget _brandFlight(
  BuildContext context,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromContext,
  BuildContext toContext,
) {
  final from = (fromContext.widget as Hero).child;
  final to = (toContext.widget as Hero).child;
  if (from is! _BrandHeroImage ||
      to is! _BrandHeroImage ||
      from.source == to.source ||
      MediaQuery.maybeOf(context)?.disableAnimations == true) {
    return to;
  }
  // Flutter's shuttle receives the route animation, which decreases on pop.
  // Normalize it so the departing image always fades towards the arriving one.
  final progress = direction == HeroFlightDirection.push
      ? animation
      : ReverseAnimation(animation);
  return Stack(
    key: const Key('brand-image-flight'),
    fit: StackFit.expand,
    children: <Widget>[
      FadeTransition(
        key: const Key('brand-flight-from'),
        opacity: ReverseAnimation(progress),
        child: FittedBox(child: from),
      ),
      FadeTransition(
        key: const Key('brand-flight-to'),
        opacity: progress,
        child: FittedBox(child: to),
      ),
    ],
  );
}
