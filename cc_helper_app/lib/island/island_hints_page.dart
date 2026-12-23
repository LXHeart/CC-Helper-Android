import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import 'island_preferences.dart';

String _leadLabel(int minutes) {
  if (minutes >= 1440) return '${minutes ~/ 1440} 天';
  if (minutes >= 60) return '${minutes ~/ 60} 小时';
  return '$minutes 分钟';
}

/// 选择灵动岛展示的内容与每类的提前量。
class IslandHintsPage extends ConsumerWidget {
  /// 创建灵动岛提示设置页。
  const IslandHintsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(islandPreferencesProvider);
    final notifier = ref.read(islandPreferencesProvider.notifier);
    Future<void> save(Future<bool> operation) async {
      if (!await operation && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('没有保存成功，请重试。')));
      }
    }

    Future<void> choose(IslandHintKind kind, int current) async {
      final minutes = await showSettingsChoice<int>(
        context,
        title: '${kind.label}提前显示',
        options: islandLeadMinutes,
        selected: current,
        labelOf: _leadLabel,
      );
      if (context.mounted && minutes != null && minutes != current) {
        await save(notifier.setHint(kind, minutes: minutes));
      }
    }

    return Scaffold(
      backgroundColor: AppTokens.of(Theme.of(context).brightness).color('bg'),
      appBar: const SettingsTopBar(title: '灵动岛提示'),
      body: prefs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(islandPreferencesProvider),
            child: const Text('读取失败，点此重试'),
          ),
        ),
        data: (value) => ListView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
          children: [
            SettingsGroup(
              title: '轮播内容',
              note: '每 5 秒切换一条。这里只调整灵动岛显示，不改变系统通知。',
              children: [
                for (final kind in IslandHintKind.values) ...[
                  SettingsRow(
                    title: kind.label,
                    description: kind.description,
                    showChevron: false,
                    trailing: Switch(
                      value: value.rule(kind).enabled,
                      onChanged: (enabled) =>
                          save(notifier.setHint(kind, enabled: enabled)),
                    ),
                    onTap: () => save(
                      notifier.setHint(
                        kind,
                        enabled: !value.rule(kind).enabled,
                      ),
                    ),
                  ),
                  if (value.rule(kind).enabled)
                    SettingsRow(
                      title: '提前显示',
                      valueText: _leadLabel(value.rule(kind).minutes),
                      onTap: () => choose(kind, value.rule(kind).minutes),
                    ),
                ],
              ],
            ),
            TextButton(
              onPressed: () => save(notifier.resetHints()),
              child: const Text('恢复默认'),
            ),
          ],
        ),
      ),
    );
  }
}
