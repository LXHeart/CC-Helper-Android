// ============================================================================
// app.dart —— MaterialApp（theme/darkTheme/themeMode 三档接线、导航）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1 目录树 + §3 C-4
//
// 【职责】
//   · `MaterialApp.theme = buildTheme(AppTokens.light)`；
//   · `MaterialApp.darkTheme = buildTheme(AppTokens.dark)`；
//   · `MaterialApp.themeMode` 由三档状态机解析（C-4）；
//   · 导航：对话页为唯一主入口（AD-002 对话为主）；**设置页 / 数据中心为正式
//     页面**（批 3 落地，替换批 1 的占位路由）。
//
// 【批 3 · 密钥口接入】
//   `ai/key_store.dart` 的默认实现恒为「未配置」（只有 `--dart-define` 联调
//   通道），它的注释写明「批 3（设置页）接入真实文件实现后，用 `Provider`
//   覆盖本实现即可」→ 本文件就是那个覆盖点。
//   ⚠️ **不覆盖已有的覆盖**：上层（测试 / 后续批次）已经换过密钥口时保持原样，
//     免得把上层给定的实现顶掉。
//
// 【批 1 口径】
//   · 深色三档**留批 4**：本批默认**浅色**（三档接线结构已就位，默认值批 4 改
//     为「跟随系统」并接偏好持久化）；
//   · 主题色板全部来自 `tokens/app_tokens.dart`（**零裸色值**）。
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat/chat_page.dart';
import 'data_center/data_center_page.dart';
import 'settings/settings_page.dart';
import 'theme/app_theme.dart';
import 'tokens/app_tokens.dart';

/// 应用根组件。
class CcHelperApp extends ConsumerWidget {
  /// 构造应用根组件。
  const CcHelperApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    // ⚠️ **D-B3-03 修正**：批 3 原在此用嵌套 ProviderScope 覆盖密钥口——实测
    //   该覆盖对 `connectivityProvider` 的依赖解析不可见（冷启动横幅误报无
    //   key）。密钥口覆盖已上移到 `main.dart` **根层**（测试在各自根层自带
    //   覆盖，同样优先）；此处不再嵌套。
    return MaterialApp(
      title: 'CC Helper',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(AppTokens.light),
      darkTheme: buildTheme(AppTokens.dark),
      themeMode: themeMode.themeMode,
      home: const ChatPage(),
      routes: <String, WidgetBuilder>{
        '/settings': (_) => const SettingsPage(),
        '/data-center': (_) => const DataCenterPage(),
      },
    );
  }
}

/// 三档主题模式 Notifier（批 1：默认**浅色**；批 4 落完整状态机）。
///
/// 批 4 落「即时切换 + 重启保持 + platformBrightness 实时响应」的完整状态机
/// （计划 §4 批 4），并把默认值改为「跟随系统」。
class AppThemeModeNotifier extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() => AppThemeMode.light;

  /// 设置三档中的某一档（即时切换；批 4 补偏好持久化）。
  void setMode(AppThemeMode mode) => state = mode;
}

/// 三档主题模式 Provider。
final NotifierProvider<AppThemeModeNotifier, AppThemeMode> appThemeModeProvider =
    NotifierProvider<AppThemeModeNotifier, AppThemeMode>(AppThemeModeNotifier.new);
