import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../settings/strict_ui_preferences.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'hub_preferences.dart';

/// Optional entry points can be hidden without deleting their records.
class HubModulesPage extends ConsumerStatefulWidget {
  /// Opens the hub's visibility and vertical ordering controls.
  const HubModulesPage({super.key});
  @override
  ConsumerState<HubModulesPage> createState() => _HubModulesPageState();
}

class _HubModulesPageState extends ConsumerState<HubModulesPage> {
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
    final t = AppTokens.of(Theme.of(context).brightness);
    final preference = ref.watch(hubPreferencesProvider);
    return Scaffold(
      appBar: const SettingsTopBar(title: '模块管理'),
      body: SafeArea(
        child: preference.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('模块设置读取失败'),
                TextButton(
                  onPressed: () {
                    ref.invalidate(strictUiPreferencesProvider);
                    ref.invalidate(hubPreferencesProvider);
                  },
                  child: const Text('重试'),
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => _save(
                          ref.read(hubPreferencesProvider.notifier).reset,
                        ),
                  child: const Text('恢复全部模块'),
                ),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: t.color('danger'))),
              ],
            ),
          ),
          data: (prefs) => ReorderableListView.builder(
            key: const Key('hub-module-order-list'),
            padding: const EdgeInsets.all(16),
            buildDefaultDragHandles: false,
            header: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(
                '勾选显示，拖动右侧手柄上下排序。隐藏模块会保留数据。',
                style: TextStyle(color: t.color('sub'), fontSize: 14),
              ),
            ),
            itemCount: prefs.order.length,
            onReorderItem: (from, to) => _save(
              () => ref
                  .read(hubPreferencesProvider.notifier)
                  .reorderAll(from, to),
            ),
            proxyDecorator: (child, _, _) => Material(
              color: t.color('card'),
              elevation: 6,
              borderRadius: BorderRadius.all(t.radius('r-md')),
              child: child,
            ),
            itemBuilder: (context, index) {
              final tab = prefs.order[index];
              return Material(
                key: ValueKey('hub-module-row-${tab.name}'),
                color: t.color('card'),
                borderRadius: BorderRadius.vertical(
                  top: index == 0 ? t.radius('r-xl') : Radius.zero,
                  bottom: index == prefs.order.length - 1
                      ? t.radius('r-xl')
                      : Radius.zero,
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        key: Key('hub-visible-${tab.name}'),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(tab.title),
                        subtitle: tab == HubTab.settings
                            ? const Text('始终保留')
                            : null,
                        value: !prefs.hidden.contains(tab),
                        onChanged: _saving || tab == HubTab.settings
                            ? null
                            : (show) => _save(
                                () => ref
                                    .read(hubPreferencesProvider.notifier)
                                    .setVisible(tab, show!),
                              ),
                      ),
                    ),
                    Semantics(
                      label: '上下拖动排序${tab.title}',
                      child: ReorderableDragStartListener(
                        key: Key('hub-reorder-${tab.name}'),
                        index: index,
                        enabled: !_saving,
                        child: SizedBox(
                          width: 48,
                          height: 56,
                          child: Center(
                            child: LineIcon('reorder', color: t.color('sub')),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
            footer: Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(color: t.color('danger')),
                    ),
                  ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => _save(
                          ref.read(hubPreferencesProvider.notifier).reset,
                        ),
                  child: const Text('恢复默认顺序并显示全部'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
