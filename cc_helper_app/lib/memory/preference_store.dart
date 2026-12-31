import 'dart:convert';

import '../core_logic/memory/preference_candidate_rules.dart';
import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import 'personal_memory.dart';
import 'user_preference.dart';

/// One entry of the seven-day rejection cooldown table（P1-D 裁决 1）。
///
/// 记录被用户拒绝过的候选：分类存储值与**归一化后**的内容构成指纹
/// `(category, content)`，提议前读侧现算冷却，满 7 天可再提议一次。
class RejectedCandidate {
  /// Creates one cooldown record.
  const RejectedCandidate({
    required this.category,
    required this.content,
    required this.rejectedAt,
  });

  /// [PreferenceCategory.storageValue] of the rejected proposal.
  final String category;

  /// Normalised proposal content（去首尾空白、折叠连续空白）。
  final String content;

  /// Rejection time in milliseconds since epoch.
  final int rejectedAt;

  /// Same bound as the preference content accepted by `propose`.
  static const int maxContentLength = 500;

  /// Serializable form.
  Map<String, Object> toJson() => <String, Object>{
    'category': category,
    'content': content,
    'rejectedAt': rejectedAt,
  };

  /// Strict decode; malformed rows return null so the reader reports
  /// corruption instead of silently dropping entries.
  static RejectedCandidate? decode(Object? raw) {
    if (raw is! Map) return null;
    final category = raw['category'];
    final content = raw['content'];
    final rejectedAt = raw['rejectedAt'];
    if (category is! String ||
        PreferenceCategory.fromStorage(category) == null ||
        content is! String ||
        content.trim().isEmpty ||
        content.length > maxContentLength ||
        rejectedAt is! int ||
        rejectedAt <= 0) {
      return null;
    }
    return RejectedCandidate(
      category: category,
      content: content,
      rejectedAt: rejectedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RejectedCandidate &&
      other.category == category &&
      other.content == content &&
      other.rejectedAt == rejectedAt;

  @override
  int get hashCode => Object.hash(category, content, rejectedAt);
}

/// [PreferenceStore.propose] 的结果（P1-D 裁决 4）。
enum PreferenceProposeResult {
  /// A brand-new pending proposal was persisted.
  created,

  /// Nothing new was persisted: an existing `pending` / `active` entry already
  /// has this normalised `(category, content)`, or the same content is still in
  /// the seven-day rejection cooldown. Callers show no candidate card.
  merged,
}

/// A versioned read result for the preference layer.
/// Broken data must never become an empty writable list.
///
/// P1-D 增补：信封内多存一张 7 天拒绝冷却表（[rejectedCandidates]），
/// 与条目同事务落盘；旧信封缺该键时读侧补空表，信封 `version` 仍为 1。
class PreferenceRead {
  /// Creates a read result without conflating failure and absence.
  const PreferenceRead(
    this.state, {
    this.items = const <UserPreference>[],
    this.rejectedCandidates = const <RejectedCandidate>[],
    this.updatedAt = 0,
  });

  /// One of empty, ok, corrupted, badVersion, ioError, or busy.
  final String state;

  /// Validated records, available only for readable states.
  final List<UserPreference> items;

  /// 7 天拒绝冷却表（P1-D 裁决 1）；旧信封缺该键时为空表。
  final List<RejectedCandidate> rejectedCandidates;

  /// Stored envelope timestamp.
  final int updatedAt;

  /// Whether reading succeeded, including an absent key.
  bool get readable => state == 'ok' || state == 'empty';

  /// Serializes the same envelope used in explicit app backups.
  Map<String, Object> toJson() => <String, Object>{
    'version': 1,
    'items': items.map((item) => item.toJson()).toList(),
    'rejectedCandidates': rejectedCandidates
        .map((entry) => entry.toJson())
        .toList(),
    'updatedAt': updatedAt,
  };
}

/// P1-2 偏好层存储：与事实层 [PersonalMemoryStore] 同一套纪律——
/// 共用应用写队列与维护闸门、事务内重读、损坏不静默清空、写成功后才发信号。
/// 唯一差别是状态机：提议（pending）→ 确认（active）→ 停用（disabled），
/// 且同一时刻最多一条待确认提议（“每次只写一条、需用户确认才生效”）。
///
/// P1-D 增补：信封内另存 7 天拒绝冷却表（[PreferenceRead.rejectedCandidates]），
/// 随条目同事务整表重写；[propose] 在事务内按归一化指纹现算冷却，过期判断
/// 由读侧（记忆页 / 上下文过滤）现算。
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

  /// 7 天拒绝冷却表的硬上限（与 [maxItems] 同值，裁决 1）。
  static const int maxRejectedCandidates = 50;

  /// 拒绝冷却期：同一指纹 7 天内不再提议，满 7 天可再提议一次。
  static const Duration rejectedCooldown = Duration(days: 7);

  /// `sourceDetail` 的硬上限（与入参校验、`UserPreference.decode` 同值）。
  static const int maxSourceDetailLength = 200;

  /// 命中去重时追加到原条目 [UserPreference.sourceDetail] 的固定句（裁决 4）。
  /// 对话检测路（`source == 'correction'`）用这一句。
  static const String duplicateDetailNote = '对话中再次提到，未新增重复条目';

  /// 记忆页手动记录命中去重时追加的固定句（评审 C3）：这次是用户主动
  /// 再记一次，不是「对话里再次提到」，来源说明不得写错入口。
  static const String duplicateDetailNoteManual = '再次记录，未新增重复条目';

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
      // 冷却表是 P1-D 新增的可选键：旧信封没有该键 → 补空表（不判损坏）；
      // 键存在则逐条严格校验，畸形按损坏处理（不静默丢弃）。
      final rejected = <RejectedCandidate>[];
      if (parsed.containsKey('rejectedCandidates')) {
        final rejectedRows = parsed['rejectedCandidates'];
        if (rejectedRows is! List ||
            rejectedRows.length > maxRejectedCandidates) {
          return const PreferenceRead('corrupted');
        }
        for (final row in rejectedRows) {
          final candidate = RejectedCandidate.decode(row);
          if (candidate == null) return const PreferenceRead('corrupted');
          rejected.add(candidate);
        }
      }
      return PreferenceRead(
        'ok',
        items: List.unmodifiable(items),
        rejectedCandidates: List.unmodifiable(rejected),
        updatedAt: updatedAt,
      );
    } on Object {
      return const PreferenceRead('corrupted');
    }
  }

  static String _fingerprint(UserPreference item) =>
      preferenceCandidateFingerprint(item.category.storageValue, item.content);

  /// Only confirmed (active) preferences may enter a conversation.
  Future<List<UserPreference>> readEnabled() => _transaction(() async {
    final current = await loadState();
    if (!current.readable) throw const PersonalMemoryException('readFailed');
    // 老版本已产生的重复行也不得重复进入请求。
    final seen = <String>{};
    return current.items.where((item) =>
        item.isActive && seen.add(_fingerprint(item))).toList(growable: false);
  });

  /// Proposes one preference. It stays pending until the user confirms it.
  ///
  /// P1-D：候选提议显式传 [confidence] / [expiresAt]（两路检测固定 0.5 +
  /// 设置档位换算的过期时刻）；记忆页手动记录不传，按来源补默认
  /// （manual → 1.0 / 不过期，correction → 0.7 / 不过期，设计 1.3.2 表）。
  ///
  /// 去重（裁决 4）：归一化 `(category, content)` 与已有 `pending` / `active`
  /// 相同时（过期待确认项除外）不新增条目，改为在原条目 `sourceDetail` 后追加固定句
  /// [duplicateDetailNote]（记忆页手动入口追加 [duplicateDetailNoteManual]；
  /// 必要时截断原文尾部，追加句完整、总长 ≤ 200）。
  ///
  /// 拒绝冷却（裁决 1）：`source == 'correction'`（两路检测）的同指纹在
  /// 7 天内被用户拒绝过 → 静默丢弃、不新增条目。记忆页手动记录是用户主动
  /// 动作，不受冷却影响。
  ///
  /// Throws `pendingExists` while another (different-content) proposal is still
  /// unreviewed: one proposal at a time, so nothing piles up unconfirmed.
  Future<PreferenceProposeResult> propose({
    required PreferenceCategory category,
    required String title,
    required String content,
    String source = 'manual',
    String sourceDetail = '',
    double? confidence,
    int? expiresAt,
  }) async {
    final name = title.trim();
    final value = content.trim();
    final detail = sourceDetail.trim();
    if (name.isEmpty ||
        name.length > 40 ||
        value.isEmpty ||
        value.length > 500 ||
        detail.length > maxSourceDetailLength ||
        (source != 'manual' && source != 'correction') ||
        (confidence != null && !(confidence >= 0 && confidence <= 1)) ||
        (expiresAt != null && expiresAt <= 0)) {
      throw const PersonalMemoryException('invalidInput');
    }
    final fingerprint = preferenceCandidateFingerprint(
      category.storageValue,
      value,
    );
    var result = PreferenceProposeResult.merged;
    await _mutate((current) {
      final items = current.items;
      final timestamp = now().millisecondsSinceEpoch;

      // 1) 去重：与已有 pending / active 同指纹 → 追加来源说明，不新增条目。
      final duplicate = items
          .where(
            (item) =>
                (item.status == PreferenceStatus.pending ||
                    item.status == PreferenceStatus.active) &&
                preferenceCandidateFingerprint(
                      item.category.storageValue,
                      item.content,
                    ) ==
                    fingerprint,
          )
          .firstOrNull;
      // 过期候选仍保留给用户处理。只有再次提出同一内容时才原子换新，
      // 重新走冷却与确认流程，用新 ID 隔离旧卡片上的操作。
      final renew =
          duplicate != null &&
          duplicate.status == PreferenceStatus.pending &&
          duplicate.expiresAt != null &&
          duplicate.expiresAt! <= timestamp;
      if (duplicate != null && !renew) {
        result = PreferenceProposeResult.merged;
        return _NextPreferences(
          _replace(
            items,
            duplicate,
            status: duplicate.status,
            updatedAt: timestamp < duplicate.updatedAt
                ? duplicate.updatedAt
                : timestamp,
            sourceDetail: _detailWithDuplicateNote(
              duplicate.sourceDetail,
              source == 'manual'
                  ? duplicateDetailNoteManual
                  : duplicateDetailNote,
            ),
          ),
        );
      }

      // 2) 拒绝冷却：仅对话检测路（correction）受冷却；满 7 天可再提议。
      if (source == 'correction' &&
          _cooledDown(current.rejectedCandidates, fingerprint, timestamp)) {
        result = PreferenceProposeResult.merged;
        return _NextPreferences(items);
      }

      // 3) 校验换新后的集合，失败时保留原候选。
      final retained = renew
          ? items.where((item) => item != duplicate).toList()
          : items;
      if (retained.any((item) => item.status == PreferenceStatus.pending)) {
        throw const PersonalMemoryException('pendingExists');
      }
      if (retained.any((item) => item.title == name)) {
        throw const PersonalMemoryException('duplicateTitle');
      }
      if (retained.length >= maxItems) {
        throw const PersonalMemoryException('limit');
      }
      var newId = 'preference_$timestamp';
      var suffix = 0;
      while (items.any((item) => item.id == newId)) {
        newId = 'preference_${timestamp}_${++suffix}';
      }
      result = PreferenceProposeResult.created;
      return _NextPreferences(<UserPreference>[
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
          confidence: confidence ?? UserPreference.defaultConfidenceFor(source),
          expiresAt: expiresAt,
        ),
        ...retained,
      ]);
    });
    return result;
  }

  /// Edits one pending proposal without activating it.
  ///
  /// The stored source, confidence and expiry stay with the proposal; the
  /// revision guard prevents an older editor from overwriting a newer change.
  Future<void> edit(
    UserPreference item, {
    required PreferenceCategory category,
    required String title,
    required String content,
    String? sourceDetail,
  }) async {
    final name = title.trim();
    final value = content.trim();
    final detail = (sourceDetail ?? item.sourceDetail).trim();
    if (name.isEmpty ||
        name.length > 40 ||
        value.isEmpty ||
        value.length > 500 ||
        detail.length > maxSourceDetailLength) {
      throw const PersonalMemoryException('invalidInput');
    }
    final fingerprint = preferenceCandidateFingerprint(
      category.storageValue,
      value,
    );
    await _mutate((current) {
      final existing = _requireCurrent(current.items, item);
      if (existing.status != PreferenceStatus.pending) {
        throw const PersonalMemoryException('notPending');
      }
      if (current.items.any(
        (entry) => entry.id != existing.id && entry.title == name,
      )) {
        throw const PersonalMemoryException('duplicateTitle');
      }
      if (current.items.any(
        (entry) =>
            entry.id != existing.id &&
            (entry.status == PreferenceStatus.pending ||
                entry.status == PreferenceStatus.active) &&
            preferenceCandidateFingerprint(
                  entry.category.storageValue,
                  entry.content,
                ) ==
                fingerprint,
      )) {
        throw const PersonalMemoryException('duplicateContent');
      }
      final timestamp = now().millisecondsSinceEpoch;
      final updated = timestamp < existing.updatedAt
          ? existing.updatedAt
          : timestamp;
      final next = UserPreference(
        id: existing.id,
        category: category,
        title: name,
        content: value,
        status: PreferenceStatus.pending,
        source: existing.source,
        sourceDetail: detail,
        createdAt: existing.createdAt,
        updatedAt: updated,
        confirmedAt: null,
        confidence: existing.confidence,
        expiresAt: existing.expiresAt,
        revision: existing.revision + 1,
      );
      return _NextPreferences(<UserPreference>[
        for (final entry in current.items)
          if (entry.id == existing.id) next else entry,
      ]);
    });
  }

  /// Confirms a pending proposal. Only this step makes it effective.
  ///
  /// 确认本身就是一次可信度背书（设计 1.3.3）：按来源重算可信度
  /// （correction → 0.7、manual → 1.0），并把过期时刻清为 `null`
  /// （设计 1.3.2 表「确认后按来源重算」）。
  Future<void> confirm(UserPreference item) => _mutate((current) {
    final existing = _requireCurrent(current.items, item);
    if (existing.status != PreferenceStatus.pending) {
      throw const PersonalMemoryException('notPending');
    }
    final timestamp = now().millisecondsSinceEpoch;
    final updated = timestamp < existing.updatedAt
        ? existing.updatedAt
        : timestamp;
    return _NextPreferences(
      _replace(
        current.items,
        existing,
        status: PreferenceStatus.active,
        confirmedAt: updated,
        updatedAt: updated,
        confidence: UserPreference.defaultConfidenceFor(existing.source),
        clearExpiresAt: true,
      ),
    );
  });

  /// Withdraws a pending proposal without confirming it.
  ///
  /// 删除提议与写入 7 天拒绝冷却记录在同一事务内完成（裁决 1）：删了才
  /// 记住这次拒绝；任一步失败都不落盘。
  Future<void> reject(UserPreference item) => _mutate((current) {
    final existing = _requireCurrent(current.items, item);
    if (existing.status != PreferenceStatus.pending) {
      throw const PersonalMemoryException('notPending');
    }
    final timestamp = now().millisecondsSinceEpoch;
    final rejected = recordRejection(
      current.rejectedCandidates,
      RejectedCandidate(
        category: existing.category.storageValue,
        content: normalizePreferenceCandidateContent(existing.content),
        rejectedAt: timestamp,
      ),
      now: DateTime.fromMillisecondsSinceEpoch(timestamp),
    );
    return _NextPreferences(
      current.items.where((entry) => entry.id != item.id).toList(),
      rejectedCandidates: rejected,
    );
  });

  /// 已过期条目一键恢复（设计 1.3.4 / 工单步骤 3）：
  /// 置 `active`、`confirmedAt` 更新、`expiresAt = null`、`confidence` 按
  /// 来源默认值重算、`revision + 1`。未过期条目调用抛 `notExpired`。
  Future<void> reconfirm(UserPreference item) => _mutate((current) {
    final existing = _requireCurrent(current.items, item);
    final timestamp = now().millisecondsSinceEpoch;
    final expires = existing.expiresAt;
    if (expires == null || expires > timestamp) {
      throw const PersonalMemoryException('notExpired');
    }
    final updated = timestamp < existing.updatedAt
        ? existing.updatedAt
        : timestamp;
    return _NextPreferences(
      _replace(
        current.items,
        existing,
        status: PreferenceStatus.active,
        confirmedAt: updated,
        updatedAt: updated,
        confidence: UserPreference.defaultConfidenceFor(existing.source),
        clearExpiresAt: true,
      ),
    );
  });

  /// 冷却表写入口径（P1-D 裁决 1）：先滤掉已满 [rejectedCooldown] 的旧
  /// 记录，再纳入本次拒绝记录，最后按 [maxRejectedCandidates] 淘汰
  /// `rejectedAt` 最旧的，返回按 `rejectedAt` 升序（同一时刻按
  /// 内容 / 分类定序，保证确定性）的新列表；入参列表不被修改。
  static List<RejectedCandidate> recordRejection(
    List<RejectedCandidate> existing,
    RejectedCandidate record, {
    required DateTime now,
  }) {
    final cutoff = now.millisecondsSinceEpoch - rejectedCooldown.inMilliseconds;
    final next = <RejectedCandidate>[
      for (final entry in existing)
        if (entry.rejectedAt > cutoff) entry,
      if (record.rejectedAt > cutoff) record,
    ];
    next.sort((a, b) {
      final byTime = a.rejectedAt.compareTo(b.rejectedAt);
      if (byTime != 0) return byTime;
      final byContent = a.content.compareTo(b.content);
      if (byContent != 0) return byContent;
      return a.category.compareTo(b.category);
    });
    if (next.length <= maxRejectedCandidates) {
      return List.unmodifiable(next);
    }
    return List.unmodifiable(next.sublist(next.length - maxRejectedCandidates));
  }

  /// One-tap pause / resume for a confirmed preference. Pending items
  /// cannot be paused: confirm or reject them first.
  Future<void> setEnabled(UserPreference item, bool enabled) =>
      _mutate((state) {
        final current = _requireCurrent(state.items, item);
        if (current.status == PreferenceStatus.pending) {
          throw const PersonalMemoryException('pending');
        }
        final target = enabled
            ? PreferenceStatus.active
            : PreferenceStatus.disabled;
        if (current.status == target) return _NextPreferences(state.items);
        final timestamp = now().millisecondsSinceEpoch;
        final updated = timestamp < current.updatedAt
            ? current.updatedAt
            : timestamp;
        return _NextPreferences(
          _replace(state.items, current, status: target, updatedAt: updated),
        );
      });

  /// Deletes the confirmed item and its AI permission (after UI confirmation).
  Future<void> forget(UserPreference item) => _mutate((state) {
    _requireCurrent(state.items, item);
    return _NextPreferences(
      state.items.where((entry) => entry.id != item.id).toList(),
    );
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
    double? confidence,
    bool clearExpiresAt = false,
    String? sourceDetail,
  }) {
    if (status == PreferenceStatus.active && current.status != status) {
      final fingerprint = _fingerprint(current);
      if (items.any((other) => other.id != current.id &&
          other.isActive && _fingerprint(other) == fingerprint)) {
        throw const PersonalMemoryException('duplicateContent');
      }
    }
    final next = UserPreference(
      id: current.id,
      category: current.category,
      title: current.title,
      content: current.content,
      status: status,
      source: current.source,
      sourceDetail: sourceDetail ?? current.sourceDetail,
      createdAt: current.createdAt,
      updatedAt: updatedAt,
      confirmedAt: confirmedAt ?? current.confirmedAt,
      confidence: confidence ?? current.confidence,
      expiresAt: clearExpiresAt ? null : current.expiresAt,
      revision: current.revision + 1,
    );
    return <UserPreference>[
      for (final entry in items)
        if (entry.id == current.id) next else entry,
    ];
  }

  // 归一化口径（设计 1.3.6）与去重 / 冷却指纹统一由
  // `core_logic/memory/preference_candidate_rules.dart` 导出（裁决 5）：
  // 检测路与命令层共用同一实现，本类不再另写一份。

  /// 同指纹是否仍在 7 天冷却期内（读侧现算，不依赖冷却表已被裁剪）。
  static bool _cooledDown(
    List<RejectedCandidate> records,
    String fingerprint,
    int nowMs,
  ) {
    final cutoff = nowMs - rejectedCooldown.inMilliseconds;
    return records.any(
      (entry) =>
          entry.rejectedAt > cutoff &&
          preferenceCandidateFingerprint(entry.category, entry.content) ==
              fingerprint,
    );
  }

  /// 在 `sourceDetail` 后追加固定句；超过 200 字时截断原文尾部
  /// （追加句永不截断，裁决 4）。原文为空时不加分隔符。
  ///
  /// [note] 按入口区分（评审 C3）：对话检测路用 [duplicateDetailNote]，
  /// 记忆页手动记录用 [duplicateDetailNoteManual]。
  static String _detailWithDuplicateNote(String detail, String note) {
    if (detail.isEmpty) return note;
    final suffix = '；$note';
    final room = maxSourceDetailLength - suffix.length;
    if (detail.length <= room) return '$detail$suffix';
    return '${detail.substring(0, room)}$suffix';
  }

  Future<void> _mutate(
    _NextPreferences Function(PreferenceRead current) apply,
  ) async {
    await _transaction(() async {
      final current = await loadState();
      if (!current.readable) throw const PersonalMemoryException('readFailed');
      final next = apply(current);
      final updated = now().millisecondsSinceEpoch;
      final ok = await rawStore.write(
        StorageKeys.preferences,
        jsonEncode(
          PreferenceRead(
            'ok',
            items: next.items,
            // 冷却表随整表重写一起落盘：任何偏好写都不能丢已有冷却记录。
            rejectedCandidates:
                next.rejectedCandidates ?? current.rejectedCandidates,
            updatedAt: updated,
          ).toJson(),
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

/// 一次事务后的下一状态；[rejectedCandidates] 为 null 时保持原冷却表。
class _NextPreferences {
  const _NextPreferences(this.items, {this.rejectedCandidates});

  final List<UserPreference> items;
  final List<RejectedCandidate>? rejectedCandidates;
}
