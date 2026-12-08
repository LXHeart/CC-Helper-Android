import 'package:shared_preferences/shared_preferences.dart';

import '../settings/settings_store.dart';
import '../theme/app_theme.dart';
import '../today/schedule_preferences.dart' show ScheduleGrouping;

/// Display preferences are device-local, shared by foreground and headless.
class WidgetDisplayPreferences {
  /// An explicit failed grouping read is not treated as a saved default.
  const WidgetDisplayPreferences({
    this.themeMode = AppThemeMode.system,
    this.grouping = ScheduleGrouping.module,
    this.groupingReadFailed = false,
  });

  /// Saved app theme, resolved against system brightness by the reader.
  final AppThemeMode themeMode;

  /// Saved app grouping used only by instances configured to follow the app.
  final ScheduleGrouping grouping;

  /// The native host can disclose a failed preference read.
  final bool groupingReadFailed;

  /// Reload avoids the legacy preferences cache diverging between isolates.
  static Future<WidgetDisplayPreferences> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      return WidgetDisplayPreferences(
        themeMode: AppThemeMode.fromName(
          prefs.getString(SettingsPrefKeys.themeMode),
        ),
        grouping: ScheduleGrouping.fromStored(
          prefs.getString(SettingsPrefKeys.scheduleGrouping),
        ),
      );
    } on Object {
      return const WidgetDisplayPreferences(groupingReadFailed: true);
    }
  }
}
