import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_store.dart';

/// UI preferences report success only after platform storage accepts the write.
class StrictUiPreferences extends SharedSettingsPrefs {
  /// Wraps the app's local preferences.
  const StrictUiPreferences(super.prefs);

  @override
  Future<void> setString(String key, String value) async {
    try {
      if (!await prefs.setString(key, value)) {
        throw StateError('偏好未保存');
      }
    } on Object {
      try {
        await prefs.reload();
      } on Object {
        // Keep the original failure; never expose a speculative cache value.
      }
      rethrow;
    }
  }
}

/// A failed read stays an error, instead of claiming a memory fallback is saved.
final strictUiPreferencesProvider = FutureProvider<SettingsPrefs>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return StrictUiPreferences(prefs);
}, retry: (_, _) => null);
