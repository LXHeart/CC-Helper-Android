// ============================================================================
// chat/placeholder_pages.dart —— 设置页 / 数据中心的**占位路由**
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §4（无 key 引导要给「去设置入口」）
//
// 【归属说明】
//   · 设置页与数据中心页的**正式实现属批 3**（client-aux-b3，
//     `lib/settings/`、`lib/data_center/`）；本批只需要一个**能跳转的占位路由**
//     （批 1 退出条件：降级横幅的「去设置」入口可达）；
//   · 批 3 落地后，把本文件的占位页换成正式页面即可（路由名不变）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 设置页占位（批 3 替换为正式设置页）。
class SettingsPlaceholderPage extends StatelessWidget {
  /// 构造设置页占位。
  const SettingsPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(
        backgroundColor: tokens.color('bg'),
        foregroundColor: tokens.color('text'),
        title: Text(
          '设置',
          style: TextStyle(
            fontSize: AppFontScale.h2.size,
            fontWeight: AppFontScale.h2.weight,
            color: tokens.color('text'),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '设置页在后续批次开放。当前版本可先体验对话闭环与本地规则模式。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text-sub'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 数据中心占位（批 3 替换为正式数据中心）。
class DataCenterPlaceholderPage extends StatelessWidget {
  /// 构造数据中心占位。
  const DataCenterPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(
        backgroundColor: tokens.color('bg'),
        foregroundColor: tokens.color('text'),
        title: Text(
          '数据中心',
          style: TextStyle(
            fontSize: AppFontScale.h2.size,
            fontWeight: AppFontScale.h2.weight,
            color: tokens.color('text'),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '数据中心在后续批次开放。当前版本可先体验对话闭环与本地规则模式。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text-sub'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
