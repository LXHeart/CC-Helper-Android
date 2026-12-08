import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data_center/data_center_models.dart';
import '../settings/strict_ui_preferences.dart';

/// All destinations in the configurable hub; settings can move but not hide.
enum HubTab {
  /// Cross-module daily schedule.
  schedule('日程', '日常安排', 'calendar'),

  /// Offline calculations.
  tools('工具', '本地工具', 'filter'),

  /// Expiry items.
  expiry('物品', '物品', 'box', DataCenterModule.expiry),

  /// Ledger entries.
  ledger('记账', '记账', 'yen', DataCenterModule.ledger),

  /// Todos.
  todo('待办', '待办', 'todo', DataCenterModule.todo),

  /// Weight entries.
  weight('体重', '体重', 'scale', DataCenterModule.weight),

  /// Notes.
  notes('笔记', '笔记', 'note', DataCenterModule.notes),

  /// Habits.
  habits('习惯', '习惯', 'flame', DataCenterModule.habits),

  /// Always reachable so hidden modules can be restored.
  settings('设置', '设置', 'gear');

  const HubTab(this.label, this.title, this.icon, [this.module]);

  /// Compact tab label.
  final String label;

  /// Full accessible title.
  final String title;

  /// Shared line icon key.
  final String icon;

  /// Existing data-center destination, where applicable.
  final DataCenterModule? module;

  /// Forward-compatible parsing of a stored identifier.
  static HubTab? parse(Object? raw) {
    for (final tab in values) {
      if (tab.name == raw) return tab;
    }
    return null;
  }
}

/// Single persisted value keeps order, visibility and selection consistent.
const String hubPreferencesKey = 'cc.hub.preferences.v1';

/// Immutable navigation preferences. Hiding a tab never changes business data.
class HubPreferences {
  /// Creates normalized preferences.
  // The public named parameter stays descriptive while the field stays private.
  HubPreferences({
    Iterable<HubTab> order = HubTab.values,
    Iterable<HubTab> hidden = const [],
    HubTab selected = HubTab.schedule,
  }) : order = List.unmodifiable({...order, ...HubTab.values}),
       hidden = Set.unmodifiable(hidden.where((t) => t != HubTab.settings)),
       // ignore: prefer_initializing_formals
       _selected = selected;

  /// Restore known fields while rejecting a malformed envelope.
  factory HubPreferences.decode(String? source) {
    if (source == null) return HubPreferences();
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic> ||
        data['order'] is! List ||
        data['hidden'] is! List) {
      throw const FormatException('入口偏好无法读取');
    }
    return HubPreferences(
      order: (data['order'] as List).map(HubTab.parse).whereType<HubTab>(),
      hidden: (data['hidden'] as List).map(HubTab.parse).whereType<HubTab>(),
      selected: HubTab.parse(data['selected']) ?? HubTab.schedule,
    );
  }

  /// All modules, including hidden ones; unseen future modules append at load.
  final List<HubTab> order;

  /// Optional modules omitted from the tab strip.
  final Set<HubTab> hidden;
  final HubTab _selected;

  /// Visible tabs in user-defined order.
  List<HubTab> get visible => order.where((t) => !hidden.contains(t)).toList();

  /// Hidden active modules fall back to the first still-visible destination.
  HubTab get selected => hidden.contains(_selected) ? visible.first : _selected;

  /// Serialize the complete configuration atomically.
  String encode() => jsonEncode({
    'order': order.map((t) => t.name).toList(),
    'hidden': hidden.map((t) => t.name).toList(),
    'selected': selected.name,
  });

  /// Changes only visibility, retaining a hidden module's original position.
  HubPreferences showing(HubTab tab, bool show) => HubPreferences(
    order: order,
    hidden: show ? hidden.where((t) => t != tab) : {...hidden, tab},
    selected: selected,
  );

  /// Selection must be visible.
  HubPreferences selecting(HubTab tab) => HubPreferences(
    order: order,
    hidden: hidden,
    selected: hidden.contains(tab) ? selected : tab,
  );

  /// Reorders visible tabs while retaining hidden tabs' slots and data.
  HubPreferences reorderVisible(int oldIndex, int newIndex) {
    final shown = visible;
    if (oldIndex < 0 ||
        oldIndex >= shown.length ||
        newIndex < 0 ||
        newIndex >= shown.length) {
      return this;
    }
    final moved = shown.removeAt(oldIndex);
    shown.insert(newIndex, moved);
    var index = 0;
    return HubPreferences(
      order: order.map((t) => hidden.contains(t) ? t : shown[index++]),
      hidden: hidden,
      selected: selected,
    );
  }

  /// Settings can reorder every module, including currently hidden entries.
  HubPreferences reorderAll(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= order.length ||
        newIndex < 0 ||
        newIndex >= order.length) {
      return this;
    }
    final reordered = order.toList();
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    return HubPreferences(order: reordered, hidden: hidden, selected: selected);
  }
}

/// Persisted order and visibility; no business repositories are written.
final hubPreferencesProvider =
    AsyncNotifierProvider<HubPreferencesNotifier, HubPreferences>(
      HubPreferencesNotifier.new,
      retry: (_, _) => null,
    );

/// Serialized updates prevent hide/reorder/select operations losing each other.
class HubPreferencesNotifier extends AsyncNotifier<HubPreferences> {
  Future<void> _tail = Future.value();
  int _generation = 0;

  @override
  Future<HubPreferences> build() async {
    _generation++;
    final prefs = await ref.watch(strictUiPreferencesProvider.future);
    return HubPreferences.decode(prefs.getString(hubPreferencesKey));
  }

  /// Save a new selection.
  Future<bool> select(HubTab tab) => _update((v) => v.selecting(tab));

  /// Toggle an optional module.
  Future<bool> setVisible(HubTab tab, bool visible) =>
      _update((v) => v.showing(tab, visible));

  /// Reorder the currently visible strip.
  Future<bool> reorder(int oldIndex, int newIndex) =>
      _update((v) => v.reorderVisible(oldIndex, newIndex));

  /// Reorder the complete list shown in settings, retaining visibility.
  Future<bool> reorderAll(int oldIndex, int newIndex) =>
      _update((v) => v.reorderAll(oldIndex, newIndex));

  /// Explicit recovery also works if a stored configuration was malformed.
  Future<bool> reset() => _update((_) => HubPreferences(), allowReset: true);

  Future<bool> _update(
    HubPreferences Function(HubPreferences) change, {
    bool allowReset = false,
  }) {
    final operation = _tail.then((_) async {
      if (!ref.mounted) return false;
      final current = state.asData?.value;
      if (current == null && !allowReset) return false;
      final generation = _generation;
      try {
        final prefs = await ref.read(strictUiPreferencesProvider.future);
        if (!ref.mounted || generation != _generation) return false;
        final next = change(current ?? HubPreferences());
        if (current?.encode() == next.encode()) return true;
        await prefs.setString(hubPreferencesKey, next.encode());
        if (!ref.mounted || generation != _generation) return false;
        state = AsyncData(next);
        return true;
      } on Object {
        return false;
      }
    });
    _tail = operation.then((_) {});
    return operation;
  }
}
