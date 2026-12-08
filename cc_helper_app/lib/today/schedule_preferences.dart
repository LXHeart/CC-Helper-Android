import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/settings_store.dart';
import '../widgets/widget_preferences_signal.dart';

/// Two presentations of the same schedule records.
enum ScheduleGrouping {
  /// Mix records with the same date into one group.
  date('按日期混排'),

  /// Keep each source module in its own group.
  module('按模块分组');

  const ScheduleGrouping(this.label);

  /// User-facing name shown by the settings row and its picker.
  final String label;

  /// Missing or unrecognized values preserve the existing module layout.
  static ScheduleGrouping fromStored(String? value) => switch (value) {
    'date' => ScheduleGrouping.date,
    _ => ScheduleGrouping.module,
  };
}

/// Strict string persistence for this preference only.
///
/// Legacy SharedPreferences updates its cache before platform persistence.
/// A false result is a failed save; reload removes that speculative cache value.
class SharedSchedulePrefs extends SharedSettingsPrefs {
  /// Wraps the same local preference storage used by the app.
  const SharedSchedulePrefs(super.prefs);

  @override
  Future<void> setString(String key, String value) async {
    try {
      if (!await prefs.setString(key, value)) {
        throw StateError('日常安排分组未保存');
      }
    } on Object {
      try {
        await prefs.reload();
      } on Object {
        // Preserve the original save failure. The next provider load also
        // reloads from storage and must succeed before exposing a saved value.
      }
      rethrow;
    }
  }
}

/// This flow must not report an in-memory fallback as a saved preference.
/// Tests can inject a SettingsPrefs implementation explicitly.
final schedulePrefsProvider = FutureProvider<SettingsPrefs>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return SharedSchedulePrefs(prefs);
}, retry: (_, _) => null);

/// The saved grouping, or an explicit loading/read-error state.
final scheduleGroupingProvider =
    AsyncNotifierProvider<ScheduleGroupingNotifier, ScheduleGrouping>(
      ScheduleGroupingNotifier.new,
      retry: (_, _) => null,
    );

/// Writes are serialized, and visible state changes only after storage accepts
/// the write. Failed writes retain the last successfully read or saved value.
class ScheduleGroupingNotifier extends AsyncNotifier<ScheduleGrouping> {
  Future<void> _writeTail = Future<void>.value();
  int _generation = 0;

  @override
  Future<ScheduleGrouping> build() async {
    _generation++;
    final prefs = await ref.watch(schedulePrefsProvider.future);
    return ScheduleGrouping.fromStored(
      prefs.getString(SettingsPrefKeys.scheduleGrouping),
    );
  }

  /// Queues a selection; false means it was not saved and must not be displayed
  /// as the user's new preference.
  Future<bool> setGrouping(ScheduleGrouping grouping) {
    final operation = _writeTail.then((_) => _save(grouping));
    _writeTail = operation.then((_) {});
    return operation;
  }

  Future<bool> _save(ScheduleGrouping grouping) async {
    if (!ref.mounted) return false;
    final current = state.asData?.value;
    if (current == null) return false;
    if (current == grouping) return true;
    final generation = _generation;
    try {
      final prefs = await ref.read(schedulePrefsProvider.future);
      if (!ref.mounted || generation != _generation) return false;
      await prefs.setString(SettingsPrefKeys.scheduleGrouping, grouping.name);
      if (!ref.mounted || generation != _generation) return false;
      state = AsyncData(grouping);
      widgetPreferencesRevision.value++;
      return true;
    } on Object {
      return false;
    }
  }

  /// Reloads a failed read from the real preference store.
  void retry() {
    if (state.asData == null) ref.invalidate(schedulePrefsProvider);
  }
}
