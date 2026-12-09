// Approved A navigation: every tab scrolls, long press reorders, settings
// controls visibility. Existing module pages remain the single data consumers.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../ai/llm_client.dart';
import '../brand/brand_card.dart';
import '../brand/brand_personalization_page.dart';
import '../chat/chat_controller.dart';
import '../data_center/module_list_page.dart';
import '../settings/settings_page.dart';
import '../settings/strict_ui_preferences.dart';
import '../today/today_page.dart';
import '../tokens/app_tokens.dart';
import '../tools/local_tools_page.dart';
import '../widgets/line_icons.dart';
import 'hub_preferences.dart';

/// Exact user-approved text, with two ASCII hyphens.
const String kCcShareText = 'CC--personal agent';

/// Injectable system-share boundary.
final hubShareProvider = Provider<Future<void> Function(String)>(
  (ref) => (text) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: 'CC'));
  },
);

/// Direct module content behind the chat's single brand entry point.
class HubPage extends ConsumerStatefulWidget {
  /// Restores the last visible tab, initially the daily schedule.
  const HubPage({super.key});
  @override
  ConsumerState<HubPage> createState() => _HubPageState();
}

class _HubPageState extends ConsumerState<HubPage> {
  final ScrollController _tabsController = ScrollController();
  final Set<HubTab> _visited = {};
  final Map<HubTab, GlobalKey> _tabVisibilityKeys = {
    for (final tab in HubTab.values) tab: GlobalKey(),
  };
  bool _initialSelectionVisibilityHandled = false;
  bool _saving = false;
  bool _sharing = false;
  @override
  void dispose() {
    _tabsController.dispose();
    super.dispose();
  }

  Future<void> _save(Future<bool> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await action();
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('入口设置没有保存成功，请重试。')));
    }
  }

  void _open(Widget page) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    unawaited(
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: t.color('bg'),
      body: SafeArea(
        child: Column(
          children: [
            _header(t),
            Expanded(
              child: ref
                  .watch(hubPreferencesProvider)
                  .when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('入口设置读取失败'),
                          TextButton(
                            onPressed: () {
                              ref.invalidate(strictUiPreferencesProvider);
                              ref.invalidate(hubPreferencesProvider);
                            },
                            child: const Text('重试'),
                          ),
                          TextButton(
                            onPressed: () => _open(const SettingsPage()),
                            child: const Text('打开设置'),
                          ),
                        ],
                      ),
                    ),
                    data: (prefs) {
                      final selected = prefs.selected;
                      _visited.add(selected);
                      if (!_initialSelectionVisibilityHandled) {
                        _initialSelectionVisibilityHandled = true;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          final tabContext =
                              _tabVisibilityKeys[selected]?.currentContext;
                          if (!mounted || tabContext == null) return;
                          unawaited(
                            Scrollable.ensureVisible(
                              tabContext,
                              alignmentPolicy: ScrollPositionAlignmentPolicy
                                  .keepVisibleAtEnd,
                            ),
                          );
                        });
                      }
                      return Column(
                        children: [
                          _rail(t, prefs),
                          Expanded(
                            child: IndexedStack(
                              // Content slots stay fixed when the tab rail moves or
                              // hides entries, retaining filters and scroll positions.
                              index: HubTab.values.indexOf(selected),
                              children: [
                                for (final tab in HubTab.values)
                                  KeyedSubtree(
                                    key: ValueKey('hub-content-${tab.name}'),
                                    child: _visited.contains(tab)
                                        ? _page(tab)
                                        : const SizedBox.shrink(),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppTokenSet t) {
    final label = switch (ref.watch(connectivityProvider)) {
      AgentAvailability.normal => '在线',
      AgentAvailability.noKey => '未配置密钥 · 本地规则模式',
      AgentAvailability.offline => '离线 · 本地规则模式',
      AgentAvailability.llmDegraded => '服务暂不可用 · 本地规则模式',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HubCircleButton(
                key: const Key('hub-close'),
                icon: 'close',
                semanticLabel: '关闭',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              Semantics(
                button: true,
                label: '修改入口页头像',
                child: InkWell(
                  key: const Key('hub-edit-avatar'),
                  onTap: () => _open(const BrandPersonalizationPage()),
                  borderRadius: BorderRadius.all(t.radius('r-xl')),
                  child: SizedBox(
                    width: 90,
                    height: 90,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const BrandCard(
                          size: 84,
                          heroTag: kCcBrandHeroTag,
                          semanticLabel: 'CC',
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: t.color('card'),
                              shape: BoxShape.circle,
                              boxShadow: t.shadow('sh1'),
                            ),
                            child: Center(
                              child: LineIcon(
                                'edit',
                                size: 13,
                                color: t.color('sub'),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              _HubSquareButton(
                key: const Key('hub-share'),
                icon: 'share',
                semanticLabel: '分享',
                onPressed: _share,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'CC',
            key: const Key('hub-name'),
            style: TextStyle(
              fontSize: AppFontScale.h3.size,
              fontWeight: FontWeight.w700,
              color: t.color('text'),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            key: const Key('hub-state'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              color: t.color('sub'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rail(AppTokenSet t, HubPreferences prefs) {
    final shown = prefs.visible;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          height: 46 + MediaQuery.textScalerOf(context).scale(12) * 1.5,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: t.color('card'),
            borderRadius: BorderRadius.all(t.radius('r-lg')),
          ),
          child: ReorderableListView.builder(
            key: const Key('hub-tab-strip'),
            scrollDirection: Axis.horizontal,
            scrollController: _tabsController,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.all(5),
            itemCount: shown.length,
            onReorderItem: (from, to) => _save(
              () => ref.read(hubPreferencesProvider.notifier).reorder(from, to),
            ),
            proxyDecorator: (child, _, _) => Material(
              color: t.color('card'),
              elevation: 6,
              borderRadius: BorderRadius.all(t.radius('r-md')),
              child: child,
            ),
            itemBuilder: (context, index) {
              final tab = shown[index];
              final selected = prefs.selected == tab;
              return ReorderableDelayedDragStartListener(
                key: ValueKey('hub-drag-${tab.name}'),
                index: index,
                enabled: !_saving,
                child: KeyedSubtree(
                  key: _tabVisibilityKeys[tab],
                  child: SizedBox(
                    width: 68,
                    child: Semantics(
                      button: true,
                      selected: selected,
                      label: tab.title,
                      hint: '长按拖动调整顺序',
                      child: InkWell(
                        key: Key('hub-tab-${tab.name}'),
                        onTap: _saving
                            ? null
                            : () => _save(
                                () => ref
                                    .read(hubPreferencesProvider.notifier)
                                    .select(tab),
                              ),
                        borderRadius: BorderRadius.all(t.radius('r-md')),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: t.color(selected ? 'block' : 'card'),
                            borderRadius: BorderRadius.all(t.radius('r-md')),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              LineIcon(
                                tab.icon,
                                size: 21,
                                color: t.color(selected ? 'text' : 'sub'),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                tab.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: t.color(selected ? 'text' : 'sub'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _page(HubTab tab) {
    if (tab.module != null) {
      return ModuleListPage(module: tab.module!, embedded: true);
    }
    return switch (tab) {
      HubTab.schedule => const TodayPage(embedded: true),
      HubTab.tools => const LocalToolsPage(embedded: true),
      _ => const SettingsPage(embedded: true),
    };
  }

  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    try {
      await ref.read(hubShareProvider)(kCcShareText);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法打开分享，请稍后重试。')));
      }
    } finally {
      _sharing = false;
    }
  }
}

/// 顶栏圆形卡底钮（42px，底 card + sh1）。
class _HubCircleButton extends StatelessWidget {
  /// 构造圆形钮。
  const _HubCircleButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
  });

  /// 线性图标 key。
  final String icon;

  /// 无障碍语义标签。
  final String semanticLabel;

  /// 点击回调。
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: tokens.color('card'),
            shape: BoxShape.circle,
            boxShadow: tokens.shadow('sh1'),
          ),
          child: Center(
            child: LineIcon(icon, size: 22, color: tokens.color('text')),
          ),
        ),
      ),
    );
  }
}

/// 顶栏圆角方卡底钮（42px，r14 圆角 + sh1）。
class _HubSquareButton extends StatelessWidget {
  /// 构造圆角方钮。
  const _HubSquareButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
  });

  /// 线性图标 key。
  final String icon;

  /// 无障碍语义标签。
  final String semanticLabel;

  /// 点击回调。
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: tokens.color('card'),
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            boxShadow: tokens.shadow('sh1'),
          ),
          child: Center(
            child: LineIcon(icon, size: 22, color: tokens.color('text')),
          ),
        ),
      ),
    );
  }
}
