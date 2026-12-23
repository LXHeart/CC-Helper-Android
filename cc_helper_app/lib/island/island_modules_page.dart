import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data_center/data_center_widgets.dart' show recordActionStyle;
import '../settings/settings_widgets.dart';
import '../settings/strict_ui_preferences.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'island_preferences.dart';

/// Visibility and order controls for the island's five optional entries.
class IslandModulesPage extends ConsumerStatefulWidget {
  /// Creates the settings page backed by the live island preference.
  const IslandModulesPage({super.key});

  @override
  ConsumerState<IslandModulesPage> createState() => _IslandModulesPageState();
}

class _IslandModulesPageState extends ConsumerState<IslandModulesPage> {
  bool _saving = false;
  String? _error;

  Future<void> _save(Future<bool> Function() action) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await action();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = saved ? null : '没有保存成功，请重试。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final preference = ref.watch(islandPreferencesProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '模块显示与顺序'),
      body: SafeArea(
        top: false,
        child: preference.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => _buildReadError(tokens),
          data: (prefs) {
            final destinations = prefs.configurable;
            return ListView(
              key: const Key('island-module-order-list'),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
              children: <Widget>[
                SettingsGroup(
                  title: '灵动岛入口',
                  children: [
                    ReorderableListView.builder(
                      key: const Key('island-module-reorder-list'),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: destinations.length,
                      onReorderItem: (int oldIndex, int newIndex) => _save(
                        () => ref
                            .read(islandPreferencesProvider.notifier)
                            .reorder(oldIndex, newIndex),
                      ),
                      itemBuilder: (BuildContext context, int index) {
                        final destination = destinations[index];
                        return Column(
                          key: ValueKey<String>(
                            'island-module-reorder-${destination.name}',
                          ),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (index > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: tokens.color('line'),
                              ),
                            _DestinationRow(
                              destination: destination,
                              index: index,
                              count: destinations.length,
                              visible: !prefs.hidden.contains(destination),
                              saving: _saving,
                              onVisible: (value) => _save(
                                () => ref
                                    .read(islandPreferencesProvider.notifier)
                                    .setVisible(destination, value),
                              ),
                              onUp: () => _save(
                                () => ref
                                    .read(islandPreferencesProvider.notifier)
                                    .moveUp(destination),
                              ),
                              onDown: () => _save(
                                () => ref
                                    .read(islandPreferencesProvider.notifier)
                                    .moveDown(destination),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: tokens.color('line'),
                    ),
                    const _VisibilityRow(
                      key: Key('island-module-row-settings'),
                      destination: IslandDestination.settings,
                      visible: true,
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                    child: Text(
                      _error!,
                      style: TextStyle(color: tokens.color('danger')),
                    ),
                  ),
                const SizedBox(height: 18),
                OutlinedButton(
                  key: const Key('island-module-reset'),
                  onPressed: _saving
                      ? null
                      : () => _save(
                          ref.read(islandPreferencesProvider.notifier).reset,
                        ),
                  child: const Text('恢复默认'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildReadError(AppTokenSet tokens) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text('灵动岛入口读取失败'),
          TextButton(
            onPressed: () {
              ref.invalidate(strictUiPreferencesProvider);
              ref.invalidate(islandPreferencesProvider);
            },
            child: const Text('重试'),
          ),
          TextButton(
            onPressed: _saving
                ? null
                : () =>
                      _save(ref.read(islandPreferencesProvider.notifier).reset),
            child: const Text('恢复默认'),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: tokens.color('danger'))),
        ],
      ),
    );
  }
}

class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    required this.destination,
    required this.index,
    required this.count,
    required this.visible,
    required this.saving,
    required this.onVisible,
    required this.onUp,
    required this.onDown,
  });

  final IslandDestination destination;
  final int index;
  final int count;
  final bool visible;
  final bool saving;
  final ValueChanged<bool> onVisible;
  final VoidCallback onUp;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      key: ValueKey<String>('island-module-row-${destination.name}'),
      children: [
        _VisibilityRow(
          destination: destination,
          visible: visible,
          onChanged: saving ? null : onVisible,
        ),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              key: Key('island-module-up-${destination.name}'),
              style: recordActionStyle(tokens),
              onPressed: saving || index == 0 ? null : onUp,
              child: const Text('上移'),
            ),
            TextButton(
              key: Key('island-module-down-${destination.name}'),
              style: recordActionStyle(tokens),
              onPressed: saving || index == count - 1 ? null : onDown,
              child: const Text('下移'),
            ),
            ReorderableDragStartListener(
              index: index,
              enabled: !saving && count > 1,
              child: Semantics(
                button: true,
                label: '拖动${destination.label}排序',
                child: SizedBox.square(
                  key: Key('island-module-drag-${destination.name}'),
                  dimension: 44,
                  child: Center(
                    child: LineIcon(
                      'reorder',
                      size: 20,
                      color: tokens.color('sub'),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VisibilityRow extends StatelessWidget {
  const _VisibilityRow({
    super.key,
    required this.destination,
    required this.visible,
    this.onChanged,
  });
  final IslandDestination destination;
  final bool visible;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final fixed = destination == IslandDestination.settings;
    return SettingsRow(
      title: destination.label,
      description: fixed
          ? '始终保留'
          : visible
          ? '显示在灵动岛菜单'
          : '已隐藏',
      showChevron: false,
      onTap: onChanged == null ? null : () => onChanged!(!visible),
      trailing: Switch(
        key: Key('island-module-visible-${destination.name}'),
        value: visible,
        onChanged: onChanged,
      ),
    );
  }
}
