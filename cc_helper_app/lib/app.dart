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
//   · 深色三档**留批 4**：批 1 默认**浅色**——批 4 已把默认值改为「跟随系统」
//     并接偏好持久化（见下方 `AppThemeModeNotifier`）；
//   · 主题色板全部来自 `tokens/app_tokens.dart`（**零裸色值**）。
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat/chat_page.dart';
import 'island/island_page.dart';
import 'island/island_preferences.dart';
import 'data_center/module_list_page.dart';
import 'data_center/ledger_budget_card.dart' show budgetPage;
import 'data_center/data_center_page.dart';
import 'notify/todo_deep_link.dart'
    show TodoDeepLinkScope, todoDeepLinkNavigatorKey;
import 'settings/settings_page.dart';
import 'today/today_page.dart';
import 'today/daily_plan_page.dart';
import 'today/scheduled_task_center_page.dart';
import 'tools/local_tools_page.dart';
import 'tools/local_tool_registry.dart' show registerLocalTools;
import 'chat/nav_intent.dart' show ChatNavTarget;
import 'memory/personal_memory_page.dart';
import 'theme/app_theme.dart';
import 'theme/theme_preferences.dart';
import 'tokens/app_tokens.dart';

/// 应用根组件。
class CcHelperApp extends ConsumerStatefulWidget {
  /// 构造应用根组件。
  const CcHelperApp({super.key});

  @override
  ConsumerState<CcHelperApp> createState() => _CcHelperAppState();
}

class _CcHelperAppState extends ConsumerState<CcHelperApp> {
  final _island = IslandObserver();

  @override
  void dispose() {
    _island.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(appThemeModeProvider);
    // ⚠️ **D-B3-03 修正**：批 3 原在此用嵌套 ProviderScope 覆盖密钥口——实测
    //   该覆盖对 `connectivityProvider` 的依赖解析不可见（冷启动横幅误报无
    //   key）。密钥口覆盖已上移到 `main.dart` **根层**（测试在各自根层自带
    //   覆盖，同样优先）；此处不再嵌套。
    //
    // 【三档 → effective（C-4）】
    //   `themeMode` 与 Flutter 内建 `ThemeMode` **三值一一对应**：
    //   · 浅色 / 深色 = 固定档（不随系统变化，AUX-AC-16）；
    //   · 跟随系统 = `ThemeMode.system` → `MaterialApp` 按
    //     `platformBrightness` **实时**解析 effective 并即时重绘
    //     （AUX-AC-17；系统切换深浅色时应用同步跟随）。
    //
    // ⚠️ **批 9 S5**（路由/落点最小改动，注释登记）：外包 [TodoDeepLinkScope]
    //   —— todo 子通知**正文点击**深链本地详情（§4.2，PRO-AC-27/59；冷启动
    //   与运行中同可达）；`navigatorKey` 供深链导航定位路由栈。除此之外
    //   导航结构不变（对话页唯一主入口；不跳对话的落点在深链接线内）。
    return TodoDeepLinkScope(
      child: MaterialApp(
        title: 'CC',
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        navigatorKey: todoDeepLinkNavigatorKey,
        theme: buildTheme(AppTokens.light),
        darkTheme: buildTheme(AppTokens.dark),
        themeMode: themeMode.themeMode,
        navigatorObservers: [_island],
        builder: (context, child) =>
            IslandLayer(observer: _island, child: child!),
        home: const ScaffoldMessenger(child: ChatPage()),
        onGenerateRoute: (settings) {
          final builder = _islandRoutes[settings.name];
          return builder == null
              ? null
              : IslandRoute<void>(settings: settings, builder: builder);
        },
      ),
    );
  }
}

/// 三档主题模式 Notifier（批 4：**默认跟随系统 + 偏好持久化 + 冷启动初值注入**）。
///
/// 【状态机口径】（计划 §3 C-4 / aux-ui §2.1）
///   · **默认档 = 跟随系统**（AUX-AC-15：全新安装、未手动选过即此档）；
///   · **即时切换**：`setMode` 同步改状态 → `MaterialApp` 立刻按新档重绘
///     （AUX-AC-16：不重启、不退出重进、不丢草稿与滚动位置）；
///   · **重启保持**：`setMode` 落**轻偏好独立键**（不进主信封）→ 冷启动由
///     `main.dart` 经**根层 provider override** 注入初值（AUX-AC-18）；
///   · **跟随档实时响应**：跟随档映射 Flutter 内建 `ThemeMode.system`
///     → `MaterialApp` 随 `platformBrightness` 变化即时切换（AUX-AC-17）。
class AppThemeModeNotifier extends Notifier<AppThemeMode> {
  /// 构造（**冷启动初值**由根层 override 注入；未注入时 = 跟随系统）。
  AppThemeModeNotifier({this.initialMode = AppThemeMode.system});

  /// 冷启动注入的初值（默认 = 跟随系统）。
  final AppThemeMode initialMode;

  @override
  AppThemeMode build() => initialMode;

  /// 设置三档中的某一档（**即时生效 + 落偏好**）。
  ///
  /// ⚠️ **先改状态再落盘**：界面即时切换（AUX-AC-16）不依赖偏好写入是否成功；
  ///   偏好写失败**不回滚已生效的界面**（如实不落盘，不假报失败）。
  Future<void> setMode(AppThemeMode mode) async {
    if (mode == state) return;
    state = mode;
    await _persist(mode);
  }

  /// 落偏好（**失败不抛**：Riverpod 3 的 provider 异常会自动重试，见批 3 裁定 #6）。
  Future<void> _persist(AppThemeMode mode) async {
    try {
      final prefs = await ref.read(themePrefsProvider.future);
      await prefs.setString(ThemePrefKeys.themeMode, mode.name);
    } on Object {
      // 偏好通道不可用 → 本次不落盘（界面仍按新档生效）。
    }
  }
}

/// 三档主题模式 Provider。
final NotifierProvider<AppThemeModeNotifier, AppThemeMode>
appThemeModeProvider = NotifierProvider<AppThemeModeNotifier, AppThemeMode>(
  AppThemeModeNotifier.new,
);

final _islandRoutes = <String, WidgetBuilder>{
  IslandDestination.settings.route: (_) => const SettingsPage.overview(),
  '/data-center': (_) => const DataCenterPage(),
  IslandDestination.today.route: (_) => const TodayPage(),
  IslandDestination.plan.route: (_) => const DailyPlanPage(),
  IslandDestination.tools.route: (_) => const LocalToolsPage(),
  for (final item in registerLocalTools())
    if (ChatNavTarget.values.any(
      (target) => target.route == '/tools/${item.id}',
    ))
      '/tools/${item.id}': item.builder,
  IslandDestination.tasks.route: (_) => const ScheduledTaskCenterPage(),
  '/budget': (_) => budgetPage,
  for (final destination in islandDefaultOrder)
    if (destination.module case final module?)
      destination.route: (_) => ModuleListPage(module: module),
  '/local-assistant': (_) => const LocalAssistantEntry(),
  '/personal-memory': (_) => const PersonalMemoryPage(),
  '/hub': (_) => const TodayPage(),
};
