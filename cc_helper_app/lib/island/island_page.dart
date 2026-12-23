import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'island_capsule.dart';
import 'island_menu.dart';
import 'island_preferences.dart';

/// 子页和命名路由共用同一个顶部安全区。
class IslandRoute<T> extends MaterialPageRoute<T> {
  /// 保留原页面的返回值类型。
  IslandRoute({required WidgetBuilder builder, super.settings})
    : super(builder: (context) => IslandPage(child: builder(context)));

  // 整页缩放和淡入会叠出两颗灵岛。直接换页，保持顶部图标原位。
  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

/// 菜单使用独立弹层，系统返回先关闭菜单，不触发表单的离开确认。
class IslandPage extends StatelessWidget {
  /// 在页面上方显示灵岛。
  const IslandPage({super.key, required this.child});

  /// 当前路由的正文。
  final Widget child;

  Future<void> _showMenu(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final current = ModalRoute.of(context);
    final destination = await showGeneralDialog<IslandDestination>(
      context: context,
      barrierLabel: '关闭菜单',
      barrierDismissible: true,
      barrierColor: Theme.of(context).scaffoldBackgroundColor
          .withValues(alpha: 0),
      transitionDuration: Duration.zero,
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
    if (!context.mounted ||
        destination == null ||
        current?.isCurrent != true ||
        current?.settings.name == destination.route) {
      return;
    }
    // 保留拦截返回的页面（例如未保存的编辑器），切换模块时复用已有入口。
    final navigator = Navigator.of(context);
    var alreadyOpen = false;
    navigator.popUntil((route) {
      alreadyOpen = route.settings.name == destination.route;
      return alreadyOpen ||
          route.isFirst ||
          route.popDisposition == RoutePopDisposition.doNotPop;
    });
    if (!alreadyOpen) navigator.pushNamed(destination.route);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.of(Theme.of(context).brightness).color('bg'),
    child: SafeArea(
      bottom: false,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(padding: const EdgeInsets.only(top: 68), child: child),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: IslandCapsule(
              expanded: false,
              onTap: () => _showMenu(context),
            ),
          ),
        ],
      ),
    ),
  );
}
