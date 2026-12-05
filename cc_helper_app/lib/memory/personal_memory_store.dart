import 'dart:convert';

import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import 'personal_memory.dart';

/// A versioned read result. Broken data must never become an empty writable list.
class PersonalMemoryRead {
  /// Creates a read result without conflating failure and absence.
  const PersonalMemoryRead(
    this.state, {
    this.items = const <PersonalMemory>[],
    this.updatedAt = 0,
  });

  /// One of empty, ok, corrupted, badVersion, ioError, or busy.
  final String state;

  /// Validated records, available only for readable states.
  final List<PersonalMemory> items;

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

/// User-controlled memories share the application's queue and maintenance gate.
/// Each mutation rereads inside the RawStore transaction, including across instances.
class PersonalMemoryStore {
  /// Uses the resolved application queue and gate, not independent defaults.
  PersonalMemoryStore({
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

  /// Bounded personal-memory collection size.
  static const int maxItems = 50;

  /// Used by backup inside its existing queue. This method never queues writes.
  Future<PersonalMemoryRead> loadState() async {
    try {
      final raw = await rawStore.read(StorageKeys.personalMemory);
      if (raw.state == RawReadState.absent) {
        return const PersonalMemoryRead('empty');
      }
      if (raw.state == RawReadState.ioError) {
        return const PersonalMemoryRead('ioError');
      }
      final parsed = raw.value is String
          ? jsonDecode(raw.value! as String)
          : raw.value;
      if (parsed is! Map) return const PersonalMemoryRead('corrupted');
      if (parsed['version'] != 1 || parsed['version'] is! int) {
        return const PersonalMemoryRead('badVersion');
      }
      final rows = parsed['items'];
      final updatedAt = parsed['updatedAt'];
      if (rows is! List ||
          rows.length > maxItems ||
          updatedAt is! int ||
          updatedAt < 0) {
        return const PersonalMemoryRead('corrupted');
      }
      final items = <PersonalMemory>[];
      final ids = <String>{};
      final titles = <String>{};
      for (final row in rows) {
        final item = PersonalMemory.decode(row);
        if (item == null ||
            !ids.add(item.id) ||
            !titles.add(item.title.trim())) {
          return const PersonalMemoryRead('corrupted');
        }
        items.add(item);
      }
      return PersonalMemoryRead(
        'ok',
        items: List.unmodifiable(items),
        updatedAt: updatedAt,
      );
    } on Object {
      return const PersonalMemoryRead('corrupted');
    }
  }

  /// Fresh, explicit opt-ins only. The caller must select relevant items and
  /// refresh at each outbound request; a previous snapshot is not authorization.
  Future<List<PersonalMemory>> readEnabled() => _transaction(() async {
    final current = await loadState();
    if (!current.readable) throw const PersonalMemoryException('readFailed');
    return current.items.where((item) => item.enabled).toList(growable: false);
  });

  /// Saves a new item or updates the exact existing ID. Stale editors are rejected.
  Future<void> save({
    String? id,
    int? expectedRevision,
    required String title,
    required String content,
    bool enabled = false,
  }) async {
    final name = title.trim();
    final value = content.trim();
    if (name.isEmpty ||
        name.length > 40 ||
        value.isEmpty ||
        value.length > 500) {
      throw const PersonalMemoryException('invalidInput');
    }
    if (_settingNames.contains(name)) {
      throw const PersonalMemoryException('appSetting');
    }
    await _mutate((items) {
      final existing = id == null
          ? null
          : items.where((item) => item.id == id).firstOrNull;
      if (id != null && existing == null) {
        throw const PersonalMemoryException('notFound');
      }
      if (existing != null && existing.revision != expectedRevision) {
        throw const PersonalMemoryException('stale');
      }
      if (items.any((item) => item.id != id && item.title == name)) {
        throw const PersonalMemoryException('duplicateTitle');
      }
      if (existing == null && items.length >= maxItems) {
        throw const PersonalMemoryException('limit');
      }
      final timestamp = now().millisecondsSinceEpoch;
      final updated = existing != null && timestamp < existing.updatedAt
          ? existing.updatedAt
          : timestamp;
      var newId = id ?? 'memory_$timestamp';
      var suffix = 0;
      while (id == null && items.any((item) => item.id == newId)) {
        newId = 'memory_${timestamp}_${++suffix}';
      }
      final next = PersonalMemory(
        id: newId,
        title: name,
        content: value,
        enabled: enabled,
        createdAt: existing?.createdAt ?? updated,
        updatedAt: updated,
        revision: (existing?.revision ?? 0) + 1,
      );
      return <PersonalMemory>[
        if (existing == null) next,
        for (final item in items)
          if (item.id == id) next else item,
      ];
    });
  }

  /// Explicitly permits or stops AI use without deleting the record.
  Future<void> setEnabled(PersonalMemory item, bool enabled) => save(
    id: item.id,
    expectedRevision: item.revision,
    title: item.title,
    content: item.content,
    enabled: enabled,
  );

  /// Called only after the page's explicit confirmation, never exposed as a tool.
  Future<void> forget(PersonalMemory item) => _mutate((items) {
    final current = items.where((entry) => entry.id == item.id).firstOrNull;
    if (current == null) throw const PersonalMemoryException('notFound');
    if (current.revision != item.revision) {
      throw const PersonalMemoryException('stale');
    }
    return items.where((entry) => entry.id != item.id).toList();
  });

  Future<void> _mutate(
    List<PersonalMemory> Function(List<PersonalMemory>) apply,
  ) async {
    await _transaction(() async {
      final current = await loadState();
      if (!current.readable) throw const PersonalMemoryException('readFailed');
      final next = apply(current.items);
      final updated = now().millisecondsSinceEpoch;
      final ok = await rawStore.write(
        StorageKeys.personalMemory,
        jsonEncode(
          PersonalMemoryRead('ok', items: next, updatedAt: updated).toJson(),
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

  static const _settingNames = <String>{
    '体重单位',
    '显示单位',
    '目标体重',
    '身高',
    '临期阈值',
    '免打扰',
    '免打扰时段',
    '待办默认提醒',
    '待办到期提醒',
    '物品到期提醒',
    '界面语言',
    '主题',
  };
}
