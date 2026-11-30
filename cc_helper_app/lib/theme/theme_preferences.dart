// ============================================================================
// theme/theme_preferences.dart —— 主题档位的**轻偏好读写**（独立键，不进主信封）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4（三档状态机）
//       + §4 批 4（mode 持久化 / 重启保持）+ docs/android/requirements/aux-ui.md
//       §2.1（深色模式三档 · **默认跟随系统**）与 AUX-AC-15 / AUX-AC-18
//
// 【为什么单独一个偏好库】
//   主题档位是**设备本地的界面偏好**，不是业务数据 → 走 `shared_preferences`
//   的**独立键**，**不进主信封**（主信封会进导出备份；主题档只要求「本机保存、
//   重启保持」，不该跟着数据迁移）。**密钥不入此库**（§1.3）。
//
// 【纪律】
//   · **读不出来 = 默认档（跟随系统）**，不阻断启动（AUX-AC-15 的默认口径）；
//   · **脏值回落默认档**，不猜、不抛（与 `InterfaceLanguage.fromCode` 同构）；
//   · 偏好通道不可用 → **降级为进程内偏好**（不谎报「已保存到磁盘」），
//     与 `settings_store.dart` 的 `MemorySettingsPrefs` 同口径；
//   · **provider 一律返回结果对象不抛**（Riverpod 3 异常自动重试坑，批 3 裁定 #6）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/settings_store.dart' show SettingsPrefKeys;
import 'app_theme.dart';

/// 主题偏好冷启动装载的**超时上限**（**不白屏阻塞**；同 bootstrap.dart 口径）。
const Duration kThemeBootstrapTimeout = Duration(seconds: 2);

/// 主题档位偏好键的兼容入口（唯一键值由 [SettingsPrefKeys] 集中登记）。
class ThemePrefKeys {
  const ThemePrefKeys._();

  /// 主题档位（`system` / `light` / `dark`；独立键，不进主信封）。
  static const String themeMode = SettingsPrefKeys.themeMode;
}

/// 主题偏好读写口（**读不出来 = 默认档，不抛异常**）。
abstract class ThemePrefs {
  /// 构造主题偏好。
  const ThemePrefs();

  /// 读字符串（未设置 = null）。
  String? getString(String key);

  /// 写字符串。
  Future<void> setString(String key, String value);
}

/// 进程内主题偏好（**测试与偏好通道不可用时的兜底**）。
class MemoryThemePrefs implements ThemePrefs {
  /// 构造内存偏好。
  MemoryThemePrefs([Map<String, Object>? initial]) {
    if (initial != null) _values.addAll(initial);
  }

  final Map<String, Object> _values = <String, Object>{};

  @override
  String? getString(String key) {
    final value = _values[key];
    return value is String ? value : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }
}

/// `shared_preferences` 实现（**生产口径**）。
class SharedThemePrefs implements ThemePrefs {
  /// 构造偏好实现。
  const SharedThemePrefs(this.prefs);

  /// 底层偏好实例。
  final SharedPreferences prefs;

  @override
  String? getString(String key) => prefs.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      prefs.setString(key, value);
}

/// 主题偏好 Provider（**生产 = shared_preferences**）。
///
/// ⚠️ 偏好通道不可用（平台通道未就绪 / 测试环境未装 mock）→ **降级为进程内
///   偏好**：不阻断启动，也不谎报「已保存到磁盘」。
final themePrefsProvider = FutureProvider<ThemePrefs>((ref) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return SharedThemePrefs(prefs);
  } on Object {
    return MemoryThemePrefs();
  }
});

/// 主题偏好冷启动装载结果。
class ThemeBootstrap {
  /// 构造装载结果。
  const ThemeBootstrap({required this.mode, required this.prefs});

  /// 冷启动初值（**首帧就用它 → 不闪白**；AUX-AC-15 默认跟随系统）。
  final AppThemeMode mode;

  /// 偏好实例（**与运行期写入同一个实例** → 写后即读得到）。
  final ThemePrefs prefs;
}

/// 装载主题偏好（**失败不阻断启动**：降级为默认档 + 进程内偏好）。
Future<ThemeBootstrap> bootstrapTheme() async {
  try {
    final shared = await SharedPreferences.getInstance().timeout(
      kThemeBootstrapTimeout,
    );
    return ThemeBootstrap(
      mode: AppThemeMode.fromName(shared.getString(ThemePrefKeys.themeMode)),
      prefs: SharedThemePrefs(shared),
    );
  } on Object {
    // 偏好读不出来 → 默认「跟随系统」，界面照常起来（AUX-AC-15）。
    return ThemeBootstrap(mode: AppThemeMode.system, prefs: MemoryThemePrefs());
  }
}
