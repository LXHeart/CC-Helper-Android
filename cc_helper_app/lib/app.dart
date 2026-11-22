// ============================================================================
// app.dart —— MaterialApp（theme/darkTheme/themeMode 三档接线、导航）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1 目录树
//
// 【职责】
//   · `MaterialApp.theme = buildTheme(AppTokens.light)`；
//   · `MaterialApp.darkTheme = buildTheme(AppTokens.dark)`；
//   · `MaterialApp.themeMode` 由三档状态机解析（C-4）；
//   · 导航：对话页为唯一主入口（AD-002 对话为主，传统图形界面为辅、可后置）。
//
// ⚠️ 批 0 为**骨架**：对话页为占位空壳（业务实现在批 1）。
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat/chat_page.dart';
import 'theme/app_theme.dart';
import 'tokens/app_tokens.dart';

/// 应用根组件。
class CcHelperApp extends ConsumerWidget {
  /// 构造应用根组件。
  const CcHelperApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    return MaterialApp(
      title: 'CC Helper',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(AppTokens.light),
      darkTheme: buildTheme(AppTokens.dark),
      themeMode: themeMode.themeMode,
      home: const ChatPage(),
    );
  }
}

/// 三档主题模式 Notifier（批 0 骨架：默认跟随系统）。
///
/// 批 4 落「即时切换 + 重启保持 + platformBrightness 实时响应」的完整状态机
/// （计划 §4 批 4）。
class AppThemeModeNotifier extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() => AppThemeMode.system;

  /// 设置三档中的某一档（即时切换；批 4 补偏好持久化）。
  void setMode(AppThemeMode mode) => state = mode;
}

/// 三档主题模式 Provider。
final NotifierProvider<AppThemeModeNotifier, AppThemeMode> appThemeModeProvider =
    NotifierProvider<AppThemeModeNotifier, AppThemeMode>(AppThemeModeNotifier.new);
