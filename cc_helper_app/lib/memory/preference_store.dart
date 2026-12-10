import 'dart:convert';

import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import 'personal_memory.dart';
import 'user_preference.dart';

/// A versioned read result for the preference layer.
/// Broken data must never become an empty writable list.
class PreferenceRead {
  /// Creates a read result without conflating failure and absence.
  const PreferenceRead(
    this.state, {
    this.items = const <UserPreference>[],
    this.updatedAt = 0,
  });

  /// One of empty, ok, corrupted, badVersion, ioError, or busy.
  final String state;

  /// Validated records, available only for readable states.
  final List<UserPreference> items;

  /// Stored envelope timestamp.
  final int updatedAt;

  /// Whether reading succeeded, including an absent key.
  bool get readable => state == 'ok' || state == 'empty';

  /// Serializes the same envelope used in explicit app backups.
  Map<String, Object> toJson() => <String, Object>{
    'version': 1,
    'items': items.map((item) => item.toJson()).toList(),
    'updatedAt': updatedAt,
  };
}

/// P1-2 偏好层存储：与事实层 [PersonalMemoryStore] 同一套纪律——
/// 共用应用写队列与维护闸门、事务内重读、损坏不静默清空、写成功后才发信号。
/// 唯一差别是状态机：提议（pending）→ 确认（active）→ 停用（disabled），
/// 且同一时刻最多一条待确认提议（“每次只写一条、需用户确认才生效”）。
class PreferenceStore {
  /// Uses the resolved application queue and gate, not independent defaults.
  PreferenceStore({
    required this.rawStore,
    required this.queue,
    required this.gate,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  /// Atomic file storage with cross-instance transaction support.
  final RawStore rawStore;

  /// Shared application write queue.
  final WriteQueue queue;

  /// Application maintenance gate.
  final MaintenanceGate gate;

  /// Injectable clock for deterministic revisions and tests.
  final DateTime Function() now;

  /// Called only after a successful persistent mutation.
  void Function()? onChanged;

  /// Bounded preference collection size (same bound as the fact layer).
  static const int maxItems = 50;

  /// Used by backup inside its existing queue. This method never queues writes.
  Future<PreferenceRead> loadState() async {
    try {
      final raw = await rawStore.read(StorageKeys.preferences);
      if (raw.state == RawReadState.absent) {
        return const PreferenceRead('empty');
      }
      if (raw.state == RawReadState.ioError) {
        return const PreferenceRead('ioError');
      }
      final parsed = raw.value is String
          ? jsonDecode(raw.value! as String)
          : raw.value;
      if (parsed is! Map) return const PreferenceRead('corrupted');
      if (parsed['version'] != 1 || parsed['version'] is! int) {
        return const PreferenceRead('badVersion');
      }
      final rows = parsed['items'];
      final updatedAt = parsed['updatedAt'];
      if (rows is! List ||
          rows.length > maxItems ||
          updatedAt is! int ||
          updatedAt < 0) {
        return const PreferenceRead('corrupted');
      }
      final items = <UserPreference>[];
      final ids = <String>{};
      final titles = <String>{};
      for (final row in rows) {
        final item = UserPreference.decode(row);
        if (item == null ||
            !ids.add(item.id) ||
            !titles.add(item.title.trim())) {
          return const PreferenceRead('corrupted');
        }
        items.add(item);
      }
      return PreferenceRead(
        'ok',
        items: List.unmodifiable(items),
        updatedAt: updatedAt,
      );
    } on Object {
      return const PreferenceRead('corrupted');
    }
  }

  /// Only confirmed (active) preferences may enter a conversation.
  Future<List<UserPreference>> readEnabled() => _transaction(() async {
    final current = await loadState();
    if (!current.readable) throw const PersonalMemoryException('readFailed');
    return current.items.where((item) => item.isActive).toList(growable: false);
  });

  /// Proposes one preference. It stays pending until the user confirms it.
  ///
  /// Throws `pendingExists` while another proposal is still unreviewed:
  /// one proposal at a time, so nothing piles up unconfirmed.
  Future<void> propose({
    required PreferenceCategory category,
    required String title,
    required String content,
    String source = 'manual',
    String sourceDetail = '',
  }) async {
    final name = title.trim();
    final value = content.trim();
    final detail = sourceDetail.trim();
    if (name.isEmpty ||
        name.length > 40 ||
        value.isEmpty ||
        value.length > 500 ||
        detail.length > 200 ||
        (source != 'manual' && source != 'correction')) {
      throw const PersonalMemoryException('invalidInput');
    }
    await _mutate((items) {
      if (items.any((item) => item.status == PreferenceStatus.pending)) {
        throw const PersonalMemoryException('pendingExists');
      }
      if (items.any((item) => item.title == name)) {
        throw const PersonalMemoryException('duplicateTitle');
      }
      if (items.length >= maxItems) {
        throw const PersonalMemoryException('limit');
      }
      final timestamp = now().millisecondsSinceEpoch;
      var newId = 'preference_$timestamp';
      var suffix = 0;
      while (items.any((item) => item.id == newId)) {
        newId = 'preference_${timestamp}_${++suffix}';
      }
      return <UserPreference>[
        UserPreference(
          id: newId,
          category: category,
          title: name,
          content: value,
          status: PreferenceStatus.pending,
          source: source,
          sourceDetail: detail,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
        ...items,
      ];
    });
  }

  /// Confirms a pending proposal. Only this step makes it effective.
  Future<void> confirm(UserPreference item) => _mutate((items) {
    final current = _requireCurrent(items, item);
    if (current.status != PreferenceStatus.pending) {
      throw const PersonalMemoryException('notPending');
    }
    final timestamp = now().millisecondsSinceEpoch;
    final updated = timestamp < current.updatedAt
        ? current.updatedAt
        : timestamp;
    return _replace(items, current, status: PreferenceStatus.active,
        confirmedAt: updated, updatedAt: updated);
  });

  /// Withdraws a pending proposal without confirming it.
  Future<void> reject(UserPreference item) => _mutate((items) {
    final current = _requireCurrent(items, item);
    if (current.status != PreferenceStatus.pending) {
      throw const PersonalMemoryException('notPending');
    }
    return items.where((entry) => entry.id != item.id).toList();
  });

  /// One-tap pause / resume for a confirmed preference. Pending items
  /// cannot be paused: confirm or reject them first.
  Future<void> setEnabled(UserPreference item, bool enabled) =>
      _mutate((items) {
        final current = _requireCurrent(items, item);
        if (current.status == PreferenceStatus.pending) {
          throw const PersonalMemoryException('pending');
        }
        final target = enabled
            ? PreferenceStatus.active
            : PreferenceStatus.disabled;
        if (current.status == target) return items;
        final timestamp = now().millisecondsSinceEpoch;
        final updated = timestamp < current.updatedAt
            ? current.updatedAt
            : timestamp;
        return _replace(
          items,
          current,
          status: target,
          updatedAt: updated,
        );
      });

  /// Deletes the confirmed item and its AI permission (after UI confirmation).
  Future<void> forget(UserPreference item) => _mutate((items) {
    _requireCurrent(items, item);
    return items.where((entry) => entry.id != item.id).toList();
  });

  UserPreference _requireCurrent(
    List<UserPreference> items,
    UserPreference item,
  ) {
    final current = items.where((entry) => entry.id == item.id).firstOrNull;
    if (current == null) throw const PersonalMemoryException('notFound');
    if (current.revision != item.revision) {
      throw const PersonalMemoryException('stale');
    }
    return current;
  }

  List<UserPreference> _replace(
    List<UserPreference> items,
    UserPreference current, {
    required PreferenceStatus status,
    required int updatedAt,
    int? confirmedAt,
  }) {
    final next = UserPreference(
      id: current.id,
      category: current.category,
      title: current.title,
      content: current.content,
      status: status,
      source: current.source,
      sourceDetail: current.sourceDetail,
      createdAt: current.createdAt,
      updatedAt: updatedAt,
      confirmedAt: confirmedAt ?? current.confirmedAt,
      revision: current.revision + 1,
    );
    return <UserPreference>[
      for (final entry in items) if (entry.id == current.id) next else entry,
    ];
  }

  Future<void> _mutate(
    List<UserPreference> Function(List<UserPreference>) apply,
  ) async {
    await _transaction(() async {
      final current = await loadState();
      if (!current.readable) throw const PersonalMemoryException('readFailed');
      final next = apply(current.items);
      final updated = now().millisecondsSinceEpoch;
      final ok = await rawStore.write(
        StorageKeys.preferences,
        jsonEncode(
          PreferenceRead('ok', items: next, updatedAt: updated).toJson(),
        ),
      );
      if (!ok) throw const PersonalMemoryException('saveFailed');
    });
    onChanged?.call();
  }

  Future<T> _transaction<T>(Future<T> Function() action) async {
    if (!gate.isOpen) throw const PersonalMemoryException('busy');
    try {
      return await queue.submit<T>(
        () => rawStore.transaction<T>(() async {
          if (!gate.isOpen) throw const PersonalMemoryException('busy');
          final journal = await rawStore.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) {
            throw const PersonalMemoryException('busy');
          }
          return action();
        }),
      );
    } on PersonalMemoryException {
      rethrow;
    } on Object {
      throw const PersonalMemoryException('saveFailed');
    }
  }
}
