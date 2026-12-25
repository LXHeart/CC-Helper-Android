import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../brand/brand_card.dart';
import 'island_capsule.dart';
import 'island_menu.dart';
import 'island_preferences.dart';

/// 页面只预留顶部空间，胶囊由导航器上方的全局层绘制。
class IslandRoute<T> extends MaterialPageRoute<T> {
  /// 创建带灵岛安全区的业务页面。
  IslandRoute({required WidgetBuilder builder, super.settings})
    : super(
        builder: (context) => Material(
          color: AppTokens.of(Theme.of(context).brightness).color('bg'),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 68),
              child: Builder(builder: builder),
            ),
          ),
        ),
      );

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);
  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
    child: child,
  );
}

/// 同步顶层路由，弹窗、全屏预览和录音浮层优先处理输入。
class IslandObserver extends NavigatorObserver {
  final _top = ValueNotifier<Route<dynamic>?>(null);
  Route<dynamic>? _current;
  bool _recording = false;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _current = topRoute;
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  void _refresh() {
    if (navigator != null) _top.value = _recording ? null : _current;
  }

  /// 释放监听。
  void dispose() {
    _current = null;
    _top.dispose();
  }
}

/// 全局仅保留一个胶囊，菜单仍由导航栈处理返回与外部点击。
class IslandLayer extends StatelessWidget {
  /// 包在应用的 Navigator 外。
  const IslandLayer({super.key, required this.observer, required this.child});

  /// 根导航器的观察器。
  final IslandObserver observer;

  /// 根导航器。
  final Widget child;

  /// 对话页独立嵌入时可使用同一胶囊组件。
  static IslandLayer? of(BuildContext context) =>
      context.findAncestorWidgetOfExactType<IslandLayer>();

  /// 录音面板显示时让出整个屏幕。
  void setRecording(bool value) {
    observer._recording = value;
    observer._refresh();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      ValueListenableBuilder<Route<dynamic>?>(
        valueListenable: observer._top,
        builder: (context, route, _) {
          final menu = route is _MenuRoute;
          final current = menu ? route.source : route;
          if (current == null || !(current is IslandRoute || current.isFirst)) {
            return const SizedBox.shrink();
          }
          return SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  type: MaterialType.transparency,
                  child: IslandDock(route: current, expanded: menu),
                ),
              ),
            ),
          );
        },
      ),
    ],
  );
}

/// 菜单保留来源路由，用于校验异步返回和选择头像。
class _MenuRoute extends PageRouteBuilder<IslandDestination> {
  _MenuRoute(this.source)
    : super(
        opaque: false,
        barrierLabel: '关闭菜单',
        barrierDismissible: true,
        barrierColor: Colors.transparent,
        transitionDuration: islandMenuOpenDuration,
        reverseTransitionDuration: islandMenuCloseDuration,
        transitionsBuilder: (context, animation, _, child) =>
            islandMenuTransition(child, animation),
        pageBuilder: (context, _, _) => SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 62),
              child: Material(
                type: MaterialType.transparency,
                child: Consumer(
                  builder: (context, ref, _) => IslandMenu(
                    preferences:
                        ref.watch(islandPreferencesProvider).value ??
                        IslandPreferences(),
                    onSelected: (value) => Navigator.pop(context, value),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  final Route<dynamic> source;
}

/// 胶囊与菜单导航共用入口。
class IslandDock extends StatelessWidget {
  /// 使用当前业务路由打开菜单。
  const IslandDock({super.key, required this.route, this.expanded = false});

  /// 菜单下方页面。
  final Route<dynamic> route;

  /// 菜单是否打开。
  final bool expanded;

  Future<void> _toggle() async {
    final navigator = route.navigator;
    if (navigator == null) return;
    if (expanded) {
      navigator.maybePop();
      return;
    }
    if (!route.isCurrent) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final destination = await navigator.push(_MenuRoute(route));
    if (destination == null || !route.isCurrent || !navigator.mounted) return;
    var open = false;
    var blocked = false;
    navigator.popUntil((page) {
      open = page.settings.name == destination.route;
      blocked = page.popDisposition == RoutePopDisposition.doNotPop;
      return open || blocked || page.isFirst;
    });
    if (!open && !blocked) navigator.pushNamed(destination.route);
  }

  @override
  Widget build(BuildContext context) => IslandCapsule(
    expanded: expanded,
    onTap: _toggle,
    imageRole: route.isFirst ? BrandImageRole.chatIcon : BrandImageRole.avatar,
  );
}
