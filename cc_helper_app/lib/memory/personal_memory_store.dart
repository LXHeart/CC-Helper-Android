import 'dart:convert';

import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import '../storage/outreach_state.dart';
import 'personal_memory.dart';
import 'memory_policy.dart';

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
  Future<List<PersonalMemory>> readEnabled({
    MemoryUse use = MemoryUse.conversation,
    int? at,
  }) => _transaction(() async {
    final current = await loadState();
    if (!current.readable) throw const PersonalMemoryException('readFailed');
    final timestamp = at ?? now().millisecondsSinceEpoch;
    return current.items
        .where((item) => item.allows(use, timestamp))
        .toList(growable: false);
  });

  /// Saves a new item or updates the exact existing ID. Stale editors are rejected.
  Future<PersonalMemory> save({
    String? id,
    int? expectedRevision,
    required String title,
    required String content,
    bool enabled = false,
    String? source,
    String? sourceRef,
    MemoryPrivacy? privacy,
    List<MemoryUse>? allowedUses,
    int? expiresAt,
    String? occurredOn,
    bool clearOccurrenceDate = false,
    bool clearExpiry = false,
    bool confirmPrivate = false,
    String? experienceSource,
    int? experienceGeneration,
    bool automaticExperience = false,
    ({String id, int revision})? requiredExperience,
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
    final chosenPrivacy = privacy ?? MemoryPrivacy.ordinary;
    if (chosenPrivacy == MemoryPrivacy.highlyConfidential) {
      throw const PersonalMemoryException('highlyConfidential');
    }
    if (chosenPrivacy == MemoryPrivacy.private && !confirmPrivate) {
      throw const PersonalMemoryException('privateConfirmation');
    }
    if (occurredOn != null && !PersonalMemory.validOccurrenceDate(occurredOn)) {
      throw const PersonalMemoryException('invalidInput');
    }
    if (source != null && !isMemorySource(source)) {
      throw const PersonalMemoryException('invalidInput');
    }
    if (sourceRef != null &&
        (sourceRef.trim().isEmpty || sourceRef.length > 160)) {
      throw const PersonalMemoryException('invalidInput');
    }
    if (allowedUses != null &&
        allowedUses.toSet().length != allowedUses.length) {
      throw const PersonalMemoryException('invalidInput');
    }
    PersonalMemory? saved;
    if (automaticExperience && experienceSource == null) {
      throw const PersonalMemoryException('invalidInput');
    }
    await _mutate(
      (items) {
        if (requiredExperience != null &&
            !items.any(
              (item) =>
                  item.id == requiredExperience.id &&
                  item.revision == requiredExperience.revision,
            )) {
          throw const PersonalMemoryException('stale');
        }
        final existing = id == null
            ? null
            : items.where((item) => item.id == id).firstOrNull;
        if (id != null && existing == null) {
          throw const PersonalMemoryException('notFound');
        }
        if (existing != null && existing.revision != expectedRevision) {
          throw const PersonalMemoryException('stale');
        }
        if (existing?.privacy == MemoryPrivacy.private &&
            privacy == null &&
            !confirmPrivate) {
          throw const PersonalMemoryException('privateConfirmation');
        }
        if (items.any((item) => item.id != id && item.title == name)) {
          throw const PersonalMemoryException('duplicateTitle');
        }
        if (existing == null && items.length >= maxItems) {
          throw const PersonalMemoryException('limit');
        }
        final timestamp = now().millisecondsSinceEpoch;
        // 允许原样保留已过期时间，不能借普通编辑续期或新增授权。
        final expiry = clearExpiry ? null : expiresAt ?? existing?.expiresAt;
        if (expiry != null &&
            expiry <= timestamp &&
            (existing == null ||
                expiry != existing.expiresAt ||
                (enabled && !existing.enabled) ||
                (allowedUses?.any(
                      (use) => !existing.allowedUses.contains(use),
                    ) ??
                    false))) {
          throw const PersonalMemoryException('invalidExpiry');
        }
        final updated = existing != null && timestamp < existing.updatedAt
            ? existing.updatedAt
            : timestamp;
        var newId = id ?? 'memory_$timestamp';
        var suffix = 0;
        while (id == null && items.any((item) => item.id == newId)) {
          newId = 'memory_${timestamp}_${++suffix}';
        }
        // 未提供来源类型的经历仍有聊天索引，不能写成独立手写记忆。
        final origin = source ?? existing?.source ?? 'manual';
        final next = PersonalMemory(
          id: newId,
          retainedFromChat: existing?.retainedFromChat ?? false,
          title: name,
          content: value,
          enabled: enabled,
          source: experienceSource != null && origin == 'manual'
              ? 'conversation'
              : origin,
          sourceRef: sourceRef ?? existing?.sourceRef,
          privacy: privacy ?? existing?.privacy ?? MemoryPrivacy.ordinary,
          allowedUses: List.unmodifiable(
            allowedUses ?? existing?.allowedUses ?? const <MemoryUse>[],
          ),
          expiresAt: expiry,
          createdAt: existing?.createdAt ?? updated,
          occurredOn: clearOccurrenceDate
              ? null
              : occurredOn ?? existing?.occurredOn,
          updatedAt: updated,
          revision: (existing?.revision ?? 0) + 1,
        );
        saved = next;
        // A corrected offer cannot continue to justify private compensation.
        final discardFields =
            source == 'correction' &&
            clearOccurrenceDate &&
            existing?.sourceRef?.startsWith('experience:offer:') == true &&
            !existing!.sourceRef!.contains(':private:');
        return <PersonalMemory>[
          if (existing == null) next,
          for (final item in items)
            if (item.id == id)
              next
            else if (!discardFields ||
                item.sourceRef?.startsWith('${existing.sourceRef}:private:') !=
                    true)
              item,
        ];
      },
      experience: experienceSource == null
          ? null
          : () => (
              id: saved!.id,
              source: experienceSource,
              automatic: automaticExperience,
              ref: saved!.sourceRef,
              generation: experienceGeneration,
            ),
    );
    return saved!;
  }

  /// Records another statement of the same fact without revising the memory
  /// or altering its permissions.
  Future<void> linkExperienceSource(
    PersonalMemory item,
    String source,
    int generation,
  ) => _transaction(() async {
    final current = await loadState();
    final row = current.items.where((m) => m.id == item.id).firstOrNull;
    if (!current.readable ||
        row == null ||
        row.revision != item.revision ||
        row.source != 'conversation' ||
        row.privacy != MemoryPrivacy.ordinary) {
      throw const PersonalMemoryException('stale');
    }
    final data = await rawStore.read(OutreachState.key);
    if (data.state != RawReadState.present) return;
    final box = jsonDecode(data.value as String) as Map<String, dynamic>;
    if (box['version'] != 1) throw const PersonalMemoryException('readFailed');
    if ((box['sourceGeneration'] as int? ?? 0) != generation ||
        box['autoExperiences'] != true ||
        OutreachState.experienceBlocked(box, row.sourceRef)) {
      throw const PersonalMemoryException('stale');
    }
    final entries = OutreachState.experiences(box);
    final entry = entries[row.id];
    if (entry == null || entry['retained'] == true) return;
    final sources = OutreachState.sourceArchives(entry);
    if (sources.containsKey(source)) return;
    entries[row.id] = {'sourceArchives': sources..[source] = null};
    OutreachState.setExperiences(box, entries);
    if (!await rawStore.write(OutreachState.key, jsonEncode(box))) {
      throw const PersonalMemoryException('saveFailed');
    }
  });

  /// Explicitly permits or stops AI use without deleting the record.
  Future<void> setEnabled(PersonalMemory item, bool enabled) => save(
    id: item.id,
    expectedRevision: item.revision,
    title: item.title,
    content: item.content,
    enabled: enabled,
    source: item.source,
    sourceRef: item.sourceRef,
    privacy: item.privacy,
    allowedUses: item.allowedUses,
    expiresAt: item.expiresAt,
    confirmPrivate: item.privacy == MemoryPrivacy.private,
  );

  /// Called only after the page's explicit confirmation, never exposed as a tool.
  Future<void> forget(PersonalMemory item) => _mutate((items) {
    final current = items.where((entry) => entry.id == item.id).firstOrNull;
    if (current == null) throw const PersonalMemoryException('notFound');
    if (current.revision != item.revision) {
      throw const PersonalMemoryException('stale');
    }
    final ref = current.sourceRef;
    return items
        .where(
          (entry) =>
              entry.id != item.id &&
              !(ref?.startsWith('experience:offer:') == true &&
                  entry.sourceRef?.startsWith('$ref:private:') == true),
        )
        .toList();
  });

  Future<void> _mutate(
    List<PersonalMemory> Function(List<PersonalMemory>) apply, {
    ({String id, String source, bool automatic, String? ref, int? generation})
    Function()?
    experience,
  }) async {
    await _transaction(() async {
      final current = await loadState();
      if (!current.readable) throw const PersonalMemoryException('readFailed');
      final next = apply(current.items);
      final updated = now().millisecondsSinceEpoch;
      final value = jsonEncode(
        PersonalMemoryRead('ok', items: next, updatedAt: updated).toJson(),
      );
      final addition = experience?.call();
      final removed = current.items.map((m) => m.id).toSet()
        ..removeAll(next.map((m) => m.id));
      Future<void> saveMemory() async {
        if (!await rawStore.write(StorageKeys.personalMemory, value)) {
          throw const PersonalMemoryException('saveFailed');
        }
      }

      // 无来源的手写记忆没有经历索引。只以事务中重读的记录判断，
      // 关联经历（含用户选择保留的摘要）必须连同来源一起提交。
      if (addition == null &&
          !current.items.any(
            (row) =>
                removed.contains(row.id) &&
                (row.source != 'manual' ||
                    row.sourceRef != null ||
                    row.retainedFromChat),
          )) {
        return saveMemory();
      }
      final data = await rawStore.read(OutreachState.key);
      if (data.state == RawReadState.ioError) {
        throw const PersonalMemoryException('readFailed');
      }
      final box = data.state == RawReadState.absent
          ? <String, dynamic>{'version': 1}
          : jsonDecode(data.value as String) as Map<String, dynamic>;
      if (box['version'] != 1) {
        throw const PersonalMemoryException('readFailed');
      }
      if (addition?.generation != null &&
          addition!.generation != (box['sourceGeneration'] as int? ?? 0)) {
        throw const PersonalMemoryException('stale');
      }
      if (addition?.automatic == true &&
          (box['autoExperiences'] != true ||
              OutreachState.experienceBlocked(box, addition?.ref))) {
        throw const PersonalMemoryException('notAuthorized');
      }
      final entries = OutreachState.experiences(box);
      if (addition != null &&
          next.any(
            (row) => row.id == addition.id && row.source == 'correction',
          )) {
        OutreachState.blockExperience(box, addition.ref);
      }
      if (addition == null &&
          !removed.any(entries.containsKey) &&
          !current.items.any(
            (r) =>
                removed.contains(r.id) &&
                r.sourceRef?.startsWith('experience:') == true,
          )) {
        return saveMemory();
      }
      for (final row in current.items) {
        if (removed.contains(row.id)) {
          entries.remove(row.id);
          OutreachState.blockExperience(box, row.sourceRef);
        }
      }
      if (addition != null && entries[addition.id]?['retained'] != true) {
        final previous =
            next.any(
              (row) =>
                  row.id == addition.id && row.privacy == MemoryPrivacy.private,
            )
            ? null
            : entries[addition.id];
        entries[addition.id] = {
          'sourceArchives': {
            if (previous?['source'] case final String source)
              source: previous?['archive'],
            ...?previous?['sourceArchives'] as Map?,
            addition.source: null,
          },
        };
      }
      OutreachState.setExperiences(box, entries);
      await OutreachState.commitExperiences(
        rawStore,
        box,
        jsonDecode(value) as Map<String, dynamic>,
      );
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
