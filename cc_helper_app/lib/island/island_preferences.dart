import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data_center/data_center_models.dart';
import '../settings/strict_ui_preferences.dart';

/// Destinations exposed by the conversation's island menu.
enum IslandDestination {
  /// Cross-domain daily schedule.
  today('日常安排'),

  /// 待办事项。
  todo.record(DataCenterModule.todo, '待办'),

  /// 记账。
  ledger.record(DataCenterModule.ledger, '记账'),

  /// 日程安排。
  schedule.record(DataCenterModule.schedule, '日程'),

  /// Daily planning and evening review.
  plan('每日规划'),

  /// Scheduled task center.
  tasks('定时任务'),

  /// 数据中心的直达入口。
  expiry.record(DataCenterModule.expiry, '物品'),

  /// 习惯打卡。
  habits.record(DataCenterModule.habits, '习惯'),

  /// 笔记。
  notes.record(DataCenterModule.notes, '笔记'),

  /// 睡眠记录。
  sleep.record(DataCenterModule.sleep, '睡眠'),

  /// 体重记录。
  weight.record(DataCenterModule.weight, '体重'),

  /// Local toolbox.
  tools('工具箱'),

  /// 始终显示在最后。
  settings('设置');

  const IslandDestination(this._label) : module = null;
  const IslandDestination.record(this.module, [this._label]);

  final String? _label;

  /// 可从菜单直接打开的记录类型。
  final DataCenterModule? module;

  /// 菜单与设置共用同一标题。
  String get label => _label ?? module!.entryTitle;

  /// 应用内的主入口路径。
  String get route => switch (this) {
    IslandDestination.plan => '/daily-plan',
    IslandDestination.tasks => '/scheduled-tasks',
    _ => module == null ? '/$name' : '/records/$name',
  };

  /// Forward-compatible parsing of a stored identifier.
  static IslandDestination? parse(Object? raw) {
    for (final destination in values) {
      if (destination.name == raw) return destination;
    }
    return null;
  }
}

/// 默认菜单顺序，设置固定在末尾。
const List<IslandDestination> islandDefaultOrder = [
  IslandDestination.today,
  IslandDestination.schedule,
  IslandDestination.todo,
  IslandDestination.habits,
  IslandDestination.ledger,
  IslandDestination.expiry,
  IslandDestination.notes,
  IslandDestination.sleep,
  IslandDestination.weight,
  IslandDestination.tools,
  IslandDestination.tasks,
  IslandDestination.settings,
];

/// 支持排序和隐藏的菜单项。
final List<IslandDestination> islandConfigurableDestinations =
    islandDefaultOrder
        .where((item) => item != IslandDestination.settings)
        .toList(growable: false);

/// New versioned preference key.
const String islandPreferencesKey = 'cc.island.preferences.v1';

/// Legacy preference read only while [islandPreferencesKey] is absent.
const String legacyIslandPreferencesKey = 'cc.hub.preferences.v1';

const Set<String> _legacyDataIds = <String>{
  'expiry',
  'ledger',
  'todo',
  'weight',
  'notes',
  'habits',
};

/// 灵动岛轮播来源，提前量以分钟保存。
enum IslandHintKind {
  /// 未完成的待办。
  todo('待办', '按截止时间', true, 60),

  /// 待办、日程提醒及发送提醒的定时任务。
  reminder('提醒', '按提醒时间', true, 60),

  /// 即将开始的日程。
  schedule('日程', '按开始时间', false, 60),

  /// 未处理的物品。
  items('物品', '按到期日当天结束时间', false, 1440);

  const IslandHintKind(
    this.label,
    this.description,
    this.enabled,
    this.minutes,
  );

  /// 轮播标题。
  final String label;

  /// 筛选时间依据。
  final String description;

  /// 首次使用时是否轮播。
  final bool enabled;

  /// 默认提前时长。
  final int minutes;
}

/// 每个来源分别配置，关闭时保留提前量。
typedef IslandHintRule = ({bool enabled, int minutes});

/// 可选的提前量（分钟）。
const List<int> islandLeadMinutes = [
  15,
  30,
  60,
  120,
  180,
  360,
  720,
  1440,
  4320,
  10080,
];

/// Immutable island visibility and order. Settings are always present last.
class IslandPreferences {
  /// Creates normalized preferences.
  IslandPreferences({
    Iterable<IslandDestination> order = islandDefaultOrder,
    Iterable<IslandDestination> hidden = const <IslandDestination>[],
    Map<IslandHintKind, IslandHintRule> hints = const {},
  }) : hints = Map.unmodifiable(hints),
       order = _normalizeOrder(order),
       hidden = Set<IslandDestination>.unmodifiable(
         hidden.where(
           (destination) =>
               destination != IslandDestination.settings &&
               destination != IslandDestination.plan,
         ),
       );

  /// Decodes the current versioned preference envelope.
  factory IslandPreferences.decode(String source) {
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic> ||
        data['order'] is! List ||
        data['hidden'] is! List) {
      throw const FormatException('灵动岛入口偏好无法读取');
    }
    final hints = <IslandHintKind, IslandHintRule>{};
    if (data['hints'] case final Map<String, dynamic> saved) {
      for (final kind in IslandHintKind.values) {
        if (saved[kind.name] case {
          'enabled': final bool enabled,
          'minutes': final int minutes,
        }) {
          if (islandLeadMinutes.contains(minutes)) {
            hints[kind] = (enabled: enabled, minutes: minutes);
          }
        }
      }
    }
    final order = (data['order'] as List)
        .map(IslandDestination.parse)
        .whereType<IslandDestination>()
        .where((item) => item != IslandDestination.plan);
    // 早期版本也会保存默认顺序。只在读旧配置时匹配，保留用户后续主动排序。
    const oldDefaults = {
      'today,tasks,tools,expiry,ledger,todo,weight,notes,habits,schedule,sleep,settings',
      'today,todo,ledger,schedule,tasks,expiry,habits,notes,sleep,weight,tools,settings',
    };
    final useDefault =
        data['orderVersion'] == null &&
        oldDefaults.contains(order.map((item) => item.name).join(','));
    return IslandPreferences(
      hints: hints,
      order: useDefault ? islandDefaultOrder : order,
      hidden: (data['hidden'] as List).map(IslandDestination.parse).whereType(),
    );
  }

  /// Maps the legacy nine-tab hub preference into the island model once.
  factory IslandPreferences.fromLegacyHub(String? source) {
    if (source == null) return IslandPreferences();
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      return IslandPreferences();
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['order'] is! List ||
        decoded['hidden'] is! List) {
      return IslandPreferences();
    }
    final legacyOrder = decoded['order'] as List;
    final legacyHidden = decoded['hidden'] as List;
    final order = <IslandDestination>[];
    for (final tab in legacyOrder) {
      final destination = _mapLegacyTab(tab);
      if (destination != null && !order.contains(destination)) {
        order.add(destination);
      }
    }
    _insertMissingInDefaultOrder(order);
    return IslandPreferences(
      order: order,
      hidden: <IslandDestination>{
        if (legacyHidden.contains('schedule')) IslandDestination.today,
        if (legacyHidden.contains('tools')) IslandDestination.tools,
        for (final id in _legacyDataIds)
          if (legacyHidden.contains(id)) IslandDestination.parse(id)!,
      },
    );
  }

  /// Complete normalized order, always ending in settings.
  final List<IslandDestination> order;

  /// Hidden configurable destinations; settings never enters this set.
  final Set<IslandDestination> hidden;

  /// Destinations rendered in the menu.
  List<IslandDestination> get visible => order
      .where(
        (destination) =>
            destination == IslandDestination.settings ||
            !hidden.contains(destination),
      )
      .toList(growable: false);

  /// User-editable order without the immovable settings entry.
  List<IslandDestination> get configurable => order
      .where((destination) => destination != IslandDestination.settings)
      .toList(growable: false);

  /// 用户覆盖的提示规则。
  final Map<IslandHintKind, IslandHintRule> hints;

  /// 老版本偏好和缺失字段按默认规则读取。
  IslandHintRule rule(IslandHintKind kind) =>
      hints[kind] ?? (enabled: kind.enabled, minutes: kind.minutes);

  /// Serializes one complete preference value.
  String encode() => jsonEncode(<String, Object>{
    'orderVersion': 2,
    if (hints.isNotEmpty)
      'hints': {
        for (final entry in hints.entries)
          entry.key.name: {
            'enabled': entry.value.enabled,
            'minutes': entry.value.minutes,
          },
      },
    'order': order.map((destination) => destination.name).toList(),
    'hidden': hidden.map((destination) => destination.name).toList(),
  });

  /// Changes visibility while retaining the destination's order position.
  IslandPreferences showing(IslandDestination destination, bool visible) {
    if (destination == IslandDestination.settings) return this;
    final next = <IslandDestination>{...hidden};
    if (visible) {
      next.remove(destination);
    } else {
      next.add(destination);
    }
    if (next.length == hidden.length) return this;
    return IslandPreferences(order: order, hidden: next, hints: hints);
  }

  /// Moves one configurable destination one slot earlier.
  IslandPreferences moveUp(IslandDestination destination) =>
      _move(destination, -1);

  /// Moves one configurable destination one slot later.
  IslandPreferences moveDown(IslandDestination destination) =>
      _move(destination, 1);

  /// Moves [oldIndex] directly to its final [newIndex].
  IslandPreferences reorder(int oldIndex, int newIndex) {
    final destinations = configurable.toList();
    if (oldIndex < 0 ||
        oldIndex >= destinations.length ||
        newIndex < 0 ||
        newIndex >= destinations.length) {
      return this;
    }
    if (newIndex == oldIndex) return this;
    final destination = destinations.removeAt(oldIndex);
    destinations.insert(newIndex, destination);
    return IslandPreferences(order: destinations, hidden: hidden, hints: hints);
  }

  IslandPreferences _move(IslandDestination destination, int delta) {
    if (destination == IslandDestination.settings) return this;
    final destinations = configurable.toList();
    final index = destinations.indexOf(destination);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= destinations.length) return this;
    destinations.insert(target, destinations.removeAt(index));
    return IslandPreferences(order: destinations, hidden: hidden, hints: hints);
  }

  static List<IslandDestination> _normalizeOrder(
    Iterable<IslandDestination> source,
  ) {
    final normalized = <IslandDestination>[];
    for (final destination in source) {
      if (destination != IslandDestination.plan &&
          destination != IslandDestination.settings &&
          !normalized.contains(destination)) {
        normalized.add(destination);
      }
    }
    for (final destination in islandConfigurableDestinations) {
      if (!normalized.contains(destination)) normalized.add(destination);
    }
    return List<IslandDestination>.unmodifiable(<IslandDestination>[
      ...normalized,
      IslandDestination.settings,
    ]);
  }

  static IslandDestination? _mapLegacyTab(Object? tab) => switch (tab) {
    'schedule' => IslandDestination.today,
    'tools' => IslandDestination.tools,
    _ when _legacyDataIds.contains(tab) => IslandDestination.parse(tab),
    _ => null,
  };

  static void _insertMissingInDefaultOrder(
    List<IslandDestination> destinations,
  ) {
    for (final destination in islandConfigurableDestinations) {
      if (destinations.contains(destination)) continue;
      final defaultIndex = islandConfigurableDestinations.indexOf(destination);
      var inserted = false;
      for (var cursor = defaultIndex - 1; cursor >= 0; cursor--) {
        final index = destinations.indexOf(
          islandConfigurableDestinations[cursor],
        );
        if (index >= 0) {
          destinations.insert(index + 1, destination);
          inserted = true;
          break;
        }
      }
      if (inserted) continue;
      for (
        var cursor = defaultIndex + 1;
        cursor < islandConfigurableDestinations.length;
        cursor++
      ) {
        final index = destinations.indexOf(
          islandConfigurableDestinations[cursor],
        );
        if (index >= 0) {
          destinations.insert(index, destination);
          inserted = true;
          break;
        }
      }
      if (!inserted) destinations.add(destination);
    }
  }
}

/// Persisted island order and visibility.
final islandPreferencesProvider =
    AsyncNotifierProvider<IslandPreferencesNotifier, IslandPreferences>(
      IslandPreferencesNotifier.new,
      retry: (_, _) => null,
    );

/// Serializes updates and ignores a failed save without publishing new state.
class IslandPreferencesNotifier extends AsyncNotifier<IslandPreferences> {
  Future<void> _tail = Future<void>.value();
  int _generation = 0;

  @override
  Future<IslandPreferences> build() async {
    _generation++;
    final prefs = await ref.watch(strictUiPreferencesProvider.future);
    final stored = prefs.getString(islandPreferencesKey);
    if (stored != null) return IslandPreferences.decode(stored);
    final legacy = prefs.getString(legacyIslandPreferencesKey);
    final migrated = IslandPreferences.fromLegacyHub(legacy);
    if (legacy != null) {
      await prefs.setString(islandPreferencesKey, migrated.encode());
    }
    return migrated;
  }

  /// Toggles one optional destination; settings is a no-op.
  Future<bool> setVisible(IslandDestination destination, bool visible) =>
      _update((current) => current.showing(destination, visible));

  /// Moves one optional destination earlier.
  Future<bool> moveUp(IslandDestination destination) =>
      _update((current) => current.moveUp(destination));

  /// Moves one optional destination later.
  Future<bool> moveDown(IslandDestination destination) =>
      _update((current) => current.moveDown(destination));

  /// Applies one [ReorderableListView] drag result.
  Future<bool> reorder(int oldIndex, int newIndex) =>
      _update((current) => current.reorder(oldIndex, newIndex));

  /// 只修改指定提示，串行更新时使用最近一次已落盘的值。
  Future<bool> setHint(IslandHintKind kind, {bool? enabled, int? minutes}) {
    if (minutes != null && !islandLeadMinutes.contains(minutes)) {
      return Future.value(false);
    }
    return _update((current) {
      final old = current.rule(kind);
      return IslandPreferences(
        order: current.order,
        hidden: current.hidden,
        hints: {
          ...current.hints,
          kind: (
            enabled: enabled ?? old.enabled,
            minutes: minutes ?? old.minutes,
          ),
        },
      );
    });
  }

  /// 清除轮播偏好，保留菜单排序与显隐。
  Future<bool> resetHints() => _update(
    (current) =>
        IslandPreferences(order: current.order, hidden: current.hidden),
  );

  /// Restores default order and visibility, including after a malformed read.
  Future<bool> reset() => _update(
    (current) => IslandPreferences(hints: current.hints),
    allowReset: true,
  );

  Future<bool> _update(
    IslandPreferences Function(IslandPreferences current) change, {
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
        final next = change(current ?? IslandPreferences());
        if (current?.encode() == next.encode()) return true;
        await prefs.setString(islandPreferencesKey, next.encode());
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
