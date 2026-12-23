import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../data_center/data_center_models.dart';
import '../data_center/module_list_page.dart';
import '../tokens/app_tokens.dart';
import 'settings_widgets.dart';

/// Settings entry for manual health records and wearable availability.
class HealthSettingsPage extends StatelessWidget {
  /// Opens the health settings page.
  const HealthSettingsPage({super.key, this.controls});

  /// 体重单位、身高和目标设置。
  final Widget? controls;

  void _openRecord(BuildContext context, DataCenterModule module) {
    Navigator.of(context).push<void>(
      IslandRoute<void>(builder: (_) => ModuleListPage(module: module)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '设置 · 健康'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp8,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sp4,
                AppSpacing.sp2,
                AppSpacing.sp4,
                AppSpacing.sp3,
              ),
              child: Text(
                '管理手动健康记录，并查看手表接入状态。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('sub'),
                  fontFamilyFallback: AppFontScale.sansStack,
                ),
              ),
            ),
            ?controls,
            SettingsGroup(
              title: '手动记录',
              children: <Widget>[
                SettingsRow(
                  title: '体重记录',
                  icon: 'scale',
                  description: '手动添加与查看趋势',
                  onTap: () => _openRecord(context, DataCenterModule.weight),
                ),
                SettingsRow(
                  title: '睡眠记录',
                  icon: 'moon',
                  description: '手动添加与查看趋势',
                  onTap: () => _openRecord(context, DataCenterModule.sleep),
                ),
              ],
            ),
            SettingsGroup(
              title: 'OPPO Watch 2',
              children: <Widget>[
                const SettingsRow(
                  title: '接入状态',
                  icon: 'info',
                  valueText: '未连接',
                  showChevron: false,
                ),
                const SettingsRow(
                  title: '当前能力',
                  icon: 'scale',
                  valueText: '手动记录体重与睡眠',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '查看接入说明',
                  icon: 'info',
                  onTap: () => Navigator.of(context).push<void>(
                    IslandRoute<void>(
                      builder: (_) => const WearablesSettingsPage(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Current OPPO Watch 2 integration boundary.
class WearablesSettingsPage extends StatelessWidget {
  /// Opens the wearable integration explanation.
  const WearablesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: 'OPPO Watch 2 数据接入'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp8,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sp4,
                AppSpacing.sp2,
                AppSpacing.sp4,
                AppSpacing.sp3,
              ),
              child: Text(
                '当前应用未接入手表数据，健康记录仍由手动输入。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('sub'),
                  fontFamilyFallback: AppFontScale.sansStack,
                ),
              ),
            ),
            const SettingsGroup(
              title: 'OPPO Watch 2',
              children: <Widget>[
                SettingsRow(
                  title: '连接状态',
                  icon: 'info',
                  valueText: '未连接',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '当前健康记录',
                  icon: 'scale',
                  valueText: '体重与睡眠可手动添加',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '接入说明',
                  icon: 'info',
                  valueText: '应用当前没有读取欢太健康数据的功能',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '可评估的数据',
                  icon: 'chart',
                  valueText: '运动、活动量、心率与睡眠，取决于欢太健康的共享接口和系统授权',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '下一步',
                  icon: 'flag',
                  valueText: '先确认欢太健康可用的授权与数据通道，再决定接入范围',
                  showChevron: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
