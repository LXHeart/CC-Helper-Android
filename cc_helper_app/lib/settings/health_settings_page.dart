import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../data_center/data_center_models.dart';
import '../data_center/module_list_page.dart';
import '../tokens/app_tokens.dart';
import 'health_connect_section.dart';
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
                '管理手动健康记录，并通过 Health Connect 读取设备睡眠与步数。',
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
              title: '手表/手环（通过手机健康同步）',
              children: <Widget>[
                const SettingsRow(
                  title: '数据接入方式',
                  icon: 'info',
                  valueText: '手机健康应用 → Health Connect',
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
            const HealthConnectSection(),
          ],
        ),
      ),
    );
  }
}

/// Current 手表/手环（通过手机健康同步） integration boundary.
class WearablesSettingsPage extends StatelessWidget {
  /// Opens the wearable integration explanation.
  const WearablesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '手表/手环（通过手机健康同步） 数据接入'),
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
                '1. 将手表或手环连接到手机健康应用，确认能看到睡眠或步数。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('sub'),
                  fontFamilyFallback: AppFontScale.sansStack,
                ),
              ),
            ),
            const HealthConnectSection(),
            const SettingsGroup(
              title: '手表/手环（通过手机健康同步）',
              children: <Widget>[
                SettingsRow(
                  title: '准备工作',
                  icon: 'flag',
                  valueText: '2. 在手机健康应用中开启与 Health Connect 的数据共享。',
                  showChevron: false,
                ),
                SettingsRow(
                  title: '支持范围',
                  icon: 'chart',
                  valueText: '3. 在 CC 中分别授权步数或睡眠，睡眠将自动导入。',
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
