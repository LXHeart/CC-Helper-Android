import 'dart:convert';

import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../memory/memory_policy.dart';
import '../memory/personal_memory.dart';
import '../notify/review_rhythm.dart';
import '../outreach/experience_rules.dart';
import 'envelope.dart';
import 'raw_store.dart';
import 'restore_snapshot.dart';

/// 删除确认时看到的版本和选择保留的条目。
typedef ExperienceDeletion = ({String version, Set<String> keep});

typedef _IndependentFact = ({
  String content,
  String noteId,
  String revision,
  String? occurredOn,
});
typedef _RemainingFact = ({
  Map<String, String?> sources,
  String? content,
  String? occurredOn,
});

/// 本机触达状态。与授权资料分开，不进备份。所有改动使用同一目录事务。
class OutreachState {
  /// 绑定当前会话。
  OutreachState(this.raw, {this.now = DateTime.now})
    : _business = RestoreBusinessStore(raw);

  /// 底层设备存储。
  final RawStore raw;

  /// 用于读取时作废过期线索。
  final DateTime Function() now;
  final RestoreBusinessStore _business;

  /// 独立键，不保存通知正文或日程副本。
  static const key = 'cc.outreach.v1';

  /// 临时线索独立存放，后台扫描和回顾不读取此键。
  static const cluesKey = 'cc.outreach.clues.v1';

  /// A revoked permission still has original schedule times to erase.
  static const historyCleanupPending = 'historyCleanupPending';

  /// 可在日程或待办写事务内直接读取。读取失败不放行。
  Future<Map<String, dynamic>> read({bool withClues = true}) async {
    if (!_business.accessAllowed) {
      final data = await _business.guarded<Map<String, dynamic>?>(
        null,
        () => read(withClues: withClues),
      );
      if (data == null) throw StateError('维护中');
      return data;
    }
    if ((await _business.read(StorageKeys.clearUndo)).state !=
        RawReadState.absent) {
      throw StateError('维护中');
    }
    final result = await _business.read(key);
    if (result.state == RawReadState.absent) return {'version': 1};
    final data = jsonDecode(result.value as String) as Map<String, dynamic>;
    if (data['version'] != 1) throw const FormatException();
    if (!withClues) return data;
    final clues = await _business.read(cluesKey);
    if (clues.state != RawReadState.absent) {
      final items = jsonDecode(clues.value as String) as Map;
      for (final k in ['trip', 'chair']) {
        if (items[k] != null) data[k] = items[k];
      }
    }
    final t = now();
    var changed = false;
    for (final name in ['trip', 'chair']) {
      final item = data[name] as Map<dynamic, dynamic>?;
      if (item != null &&
          (t.millisecondsSinceEpoch >= (item['until'] as int) ||
              t.millisecondsSinceEpoch < (item['created'] as int) ||
              t.timeZoneOffset.inMinutes != item['zone'] ||
              data['clues'] != true)) {
        data.remove(name);
        changed = true;
      }
    }
    if (changed && !await _writeClues(data)) throw StateError('临时线索清理失败');
    return data;
  }

  Map<String, dynamic> _clues(Map<String, dynamic> b) => {
    for (final k in ['trip', 'chair'])
      if (b[k] != null) k: b[k],
  };

  /// Current or archived location of each linked message.
  static Map<String, String?> sourceArchives(Map<dynamic, dynamic> item) {
    final sources = item['sourceArchives'];
    final source = item['source'];
    return {
      if (sources is Map)
        for (final entry in sources.entries)
          if (entry.key is String) entry.key as String: entry.value as String?,
      if (sources is! Map && source is String)
        source: item['archive'] as String?,
    };
  }

  Future<bool> _writeClues(Map<String, dynamic> data) => _clues(data).isEmpty
      ? _business.remove(cluesKey)
      : _business.write(cluesKey, jsonEncode(_clues(data)));

  /// 支持带外部投递的两阶段写入。提交前记认领，只有明确失败才释放。
  Future<T> locked<T>(
    Future<T> Function(Map<String, dynamic> box, Future<void> Function() save)
    action, {
    bool withClues = true,
  }) => _business.transaction(() async {
    final box = await read(withClues: withClues);
    var before = jsonEncode(_clues(box));
    Future<void> save() async {
      final after = jsonEncode(_clues(box));
      if (withClues && before != after && !await _writeClues(box)) {
        throw StateError('线索未保存');
      }
      before = after;
      final controls = {...box}
        ..remove('trip')
        ..remove('chair');
      if (!await _business.write(key, jsonEncode(controls))) {
        throw StateError('本机状态未保存');
      }
    }

    return action(box, save);
  });

  /// 读改写，失败时绝不返回成功回执。
  Future<void> edit(void Function(Map<String, dynamic>) change) =>
      locked((box, save) async {
        change(box);
        await save();
      });

  /// 带来源的经历索引，兼容最初的单条格式。
  static Map<String, Map<dynamic, dynamic>> experiences(
    Map<dynamic, dynamic> box,
  ) => {
    if (box['experience'] case final Map<dynamic, dynamic> old)
      old['id'] as String: old,
    if (box['experiences'] case final Map<dynamic, dynamic> entries)
      for (final e in entries.entries)
        e.key as String: e.value as Map<dynamic, dynamic>,
  };

  /// 统一写入新格式。
  static void setExperiences(
    Map<dynamic, dynamic> box,
    Map<String, Map<dynamic, dynamic>> entries,
  ) {
    box.remove('experience');
    if (entries.isEmpty) {
      box.remove('experiences');
    } else {
      box['experiences'] = entries;
    }
  }

  /// 本机遗忘标记不存经历原文，阻止旧候选重建同一条记录。
  static void blockExperience(Map<dynamic, dynamic> box, String? ref) {
    if (ref == null || !ref.startsWith('experience:')) return;
    final blocked = <String>{
      ...?((box['forgottenExperiences'] as List?)?.cast<String>()),
      fnv1a64Hex(ref),
    };
    box['forgottenExperiences'] = blocked.toList();
  }

  /// 自动保存前在写事务内复查禁用标记。
  static bool experienceBlocked(Map<dynamic, dynamic> box, String? ref) =>
      ref != null &&
      (box['forgottenExperiences'] as List?)?.contains(fnv1a64Hex(ref)) == true;

  /// Save a bounded batch and its provenance under an existing directory lock.
  static Future<void> commitExperiences(
    RawStore raw,
    Map<String, dynamic> box,
    Map<String, dynamic> memory, {
    Future<bool> Function()? writeNotes,
  }) async {
    final keys = {
      StorageKeys.personalMemory,
      key,
      if (writeNotes != null) StorageKeys.notes,
    };
    final snapshot = await RestoreSnapshot.snapshot(raw, targets: keys);
    try {
      if (!await raw.write(StorageKeys.personalMemory, jsonEncode(memory)) ||
          !await raw.write(key, jsonEncode(box)) ||
          writeNotes != null && !await writeNotes() ||
          await snapshot.discard() != RawReadState.absent) {
        throw const PersonalMemoryException('saveFailed');
      }
    } on Object {
      if (await snapshot.rollback(keys)) await snapshot.discard();
      rethrow;
    }
  }

  /// A note-only fact loses its basis when the independent note is removed,
  /// edited or untagged. Never use an earlier version from note history.
  static Future<bool> writeWithNoteEvidence(
    RawStore raw,
    List<Note> notes,
    Future<bool> Function() writeNotes,
  ) async {
    final business = RestoreBusinessStore(raw);
    try {
      return await business.guarded(false, () async {
        final box = _decode(await raw.read(key));
        final links = experiences(box);
        if (!links.values.any((e) => e['note'] != null)) return writeNotes();
        final env = _decode(await raw.read(StorageKeys.personalMemory));
        final rows = _memoryRows(env);
        final kept = <PersonalMemory>[];
        var revised = false;
        for (final row in rows) {
          final noteId = links[row.id]?['note'];
          if (noteId == null || row.source == 'correction') {
            kept.add(row);
            continue;
          }
          ({String id, String content, String? day})? best;
          for (final note in notes) {
            if (note.source != 'manual' ||
                note.attachmentSummary != null ||
                !note.tags.contains(ExperienceFact.independentNoteTag)) {
              continue;
            }
            final fact = ExperienceFact.fromChat(note.body);
            if (fact == null || 'experience:${fact.key}' != row.sourceRef) {
              continue;
            }
            final content = fact.supportedContent(row.content);
            final day = ExperienceFact.absoluteOccurrence(note.body);
            if (content == null ||
                note.id != noteId &&
                    !fact.hasStableIdentity &&
                    (day == null || day != row.occurredOn) ||
                day != null &&
                    row.occurredOn != null &&
                    day != row.occurredOn) {
              continue;
            }
            final dated = day == row.occurredOn ? day : null;
            if (best == null ||
                content.length > best.content.length ||
                content.length == best.content.length &&
                    dated != null &&
                    best.day == null) {
              best = (id: note.id, content: content, day: dated);
            }
          }
          if (best != null) {
            links[row.id] = {'note': best.id};
            if (best.content == row.content && best.day == row.occurredOn) {
              kept.add(row);
            } else {
              revised = true;
              kept.add(
                PersonalMemory.decode({
                  ...row.toJson(),
                  'content': best.content,
                  'occurredOn': best.day,
                  'enabled': false,
                  'allowedUses': <String>[],
                  'revision': row.revision + 1,
                })!,
              );
            }
          } else {
            links.remove(row.id);
            blockExperience(box, row.sourceRef);
          }
        }
        if (!revised &&
            kept.length == rows.length &&
            jsonEncode(links) == jsonEncode(experiences(box))) {
          return writeNotes();
        }
        setExperiences(box, links);
        env['items'] = kept.map((m) => m.toJson()).toList();
        await commitExperiences(raw, box, env, writeNotes: writeNotes);
        return true;
      });
    } on Object {
      return false;
    }
  }

  /// 仅迁移当前话题中的来源。同编号的旧归档条目不受影响。
  Future<void> sourceChange({String? archive, Set<String>? ids}) async {
    if ((await _business.read(key)).state == RawReadState.absent) return;
    await locked((b, save) async {
      var changed = false;
      final entries = experiences(b);
      for (final name in ['trip', 'chair', ...entries.keys]) {
        final item = (entries[name] ?? b[name]) as Map<dynamic, dynamic>?;
        if (item == null || item['retained'] == true) continue;
        final sources = sourceArchives(item);
        if (archive != null) {
          final matched = sources.keys
              .where((id) => sources[id] == null && ids?.contains(id) == true)
              .toList();
          if (matched.isEmpty) continue;
          for (final id in matched) {
            sources[id] = archive;
          }
          item['sourceArchives'] = sources;
          if (matched.contains(item['source'])) item['archive'] = archive;
        } else {
          if (entries.containsKey(name) || !sources.containsValue(null)) {
            continue;
          }
          b.remove(name);
        }
        changed = true;
      }
      if (changed) {
        setExperiences(b, entries);
        await save();
      }
    });
  }

  static Map<String, Map<dynamic, dynamic>> _affected(
    Map<dynamic, dynamic> box, {
    String? archive,
    bool activeOnly = false,
  }) => {
    for (final e in experiences(box).entries)
      if (e.value['retained'] != true &&
          e.value['note'] == null &&
          (archive == null && !activeOnly ||
              sourceArchives(e.value).containsValue(archive)))
        e.key: e.value,
  };

  static Map<String, dynamic> _decode(RawRead r) =>
      r.state == RawReadState.absent
      ? <String, dynamic>{}
      : jsonDecode(r.value as String) as Map<String, dynamic>;

  static List<PersonalMemory> _memoryRows(Map<dynamic, dynamic> env) => [
    for (final row in (env['items'] as List? ?? const []))
      PersonalMemory.decode(row) ?? (throw const FormatException()),
  ];

  static Future<_RemainingFact> _remainingChatSources(
    RawStore raw,
    PersonalMemory row,
    Map<dynamic, dynamic> links,
    String? archive,
  ) async {
    if (row.source != 'conversation' ||
        row.privacy != MemoryPrivacy.ordinary ||
        row.sourceRef?.startsWith('experience:') != true) {
      return (sources: <String, String?>{}, content: null, occurredOn: null);
    }
    final sources = sourceArchives(links);
    final result = <String, String?>{};
    String? content;
    String? occurredOn;
    for (final scope in sources.values.toSet()..remove(archive)) {
      try {
        final data = _decode(
          await raw.read(
            scope == null
                ? StorageKeys.chat
                : StorageKeys.chatArchiveKey(scope),
          ),
        );
        if (data['version'] != 1 || data['entries'] is! List) continue;
        for (final entry
            in (data['entries'] as List).whereType<Map<Object?, Object?>>()) {
          final id = entry['id'];
          final text = entry['text'];
          if (id is! String ||
              !sources.containsKey(id) ||
              sources[id] != scope ||
              text is! String ||
              entry['role'] != 'user' ||
              entry['notesDerived'] == true ||
              entry['memoryDerived'] == true ||
              entry['proactiveDerived'] == true ||
              entry['attachment'] != null ||
              entry['attachments'] is List &&
                  (entry['attachments'] as List).isNotEmpty) {
            continue;
          }
          final fact = ExperienceFact.fromChat(text);
          final supported = fact?.supportedContent(row.content);
          if (supported != null &&
              fact!.hasStableIdentity &&
              row.sourceRef == 'experience:${fact.key}') {
            final date = ExperienceFact.absoluteOccurrence(text);
            if (date != null &&
                row.occurredOn != null &&
                date != row.occurredOn) {
              continue;
            }
            result[id] = scope;
            // A stored chat timestamp alone does not give the original time zone.
            if (date != null && date == row.occurredOn) occurredOn = date;
            if (content == null || supported.length > content.length) {
              content = supported;
            }
          }
        }
      } on Object {
        // An unreadable source cannot justify preserving a memory.
      }
    }
    return (sources: result, content: content, occurredOn: occurredOn);
  }

  static Future<Map<String, _RemainingFact>> _remainingFacts(
    RawStore raw,
    Iterable<PersonalMemory> rows,
    Map<String, Map<dynamic, dynamic>> links,
    String? archive,
  ) async => {
    for (final row in rows)
      if (links[row.id] case final source?)
        row.id: await _remainingChatSources(raw, row, source, archive),
  };

  static Future<Map<String, _IndependentFact>> _independentFacts(
    RawStore raw,
    Iterable<PersonalMemory> candidates,
  ) async {
    final eligible = candidates.where(
      (row) =>
          row.source == 'conversation' &&
          row.privacy == MemoryPrivacy.ordinary &&
          row.sourceRef?.startsWith('experience:') == true &&
          row.sourceRef != 'experience:offer:',
    );
    if (eligible.isEmpty) return const {};
    final Map<String, dynamic> notes;
    try {
      notes = _decode(await raw.read(StorageKeys.notes));
    } on Object {
      return const {};
    }
    if (notes['version'] != 1 || notes['notes'] is! List) return const {};
    final result = <String, _IndependentFact>{};
    for (final rawNote in notes['notes'] as List) {
      if (rawNote is! Map<String, dynamic> ||
          (rawNote['source'] != 'manual' &&
              rawNote['independentNote'] != true)) {
        continue;
      }
      final note = Note.fromMap(rawNote);
      if (note.id.isEmpty ||
          !note.tags.contains(ExperienceFact.independentNoteTag) ||
          note.attachmentSummary != null) {
        continue;
      }
      final fact = ExperienceFact.fromChat(note.body);
      if (fact == null) continue;
      for (final row in eligible) {
        final supported = fact.supportedContent(row.content);
        if (row.sourceRef == 'experience:${fact.key}' && supported != null) {
          final date = ExperienceFact.absoluteOccurrence(note.body);
          if (!fact.hasStableIdentity &&
              (date == null || date != row.occurredOn)) {
            continue;
          }
          if (date != null &&
              row.occurredOn != null &&
              date != row.occurredOn) {
            continue;
          }
          final occurrence = date == row.occurredOn ? date : null;
          if (occurrence == null && result[row.id]?.occurredOn != null) {
            continue;
          }
          result[row.id] = (
            occurredOn: occurrence,
            content: supported,
            noteId: note.id,
            revision: fnv1a64Hex(jsonEncode(note.toMap())),
          );
        }
      }
    }
    return result;
  }

  // A message edit or a new chat while the dialog is open invalidates the
  // deletion choice, even when the list of memories has not changed.
  static Future<String> _chatVersion(RawStore raw, String? archive) async {
    Future<String> digest(String key) async {
      final read = await raw.read(key);
      if (read.state == RawReadState.absent) return '-';
      if (read.state != RawReadState.present) throw StateError('无法核对聊天');
      return fnv1a64Hex(read.value as String);
    }

    if (archive != null) return digest(StorageKeys.chatArchiveKey(archive));
    final index = _decode(await raw.read(StorageKeys.chatArchiveIndex));
    final versions = [await digest(StorageKeys.chat)];
    for (final row in (index['sessions'] as List? ?? const [])) {
      final id = (row as Map)['id'] as String;
      if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
        throw const FormatException();
      }
      versions.add('$id:${await digest(StorageKeys.chatArchiveKey(id))}');
    }
    return versions.join('|');
  }

  static String _version(
    String chatVersion,
    Map<String, Map<dynamic, dynamic>> links,
    List<PersonalMemory> rows,
    Map<String, _IndependentFact> independent,
    Map<String, _RemainingFact> remaining,
  ) => fnv1a64Hex(
    jsonEncode([
      chatVersion,
      for (final m in rows)
        if (links.containsKey(m.id))
          [
            m.id,
            m.revision,
            sourceArchives(links[m.id]!),
            independent[m.id]?.noteId,
            independent[m.id]?.revision,
            remaining[m.id]?.sources,
            remaining[m.id]?.content,
            remaining[m.id]?.occurredOn,
          ],
    ]),
  );

  /// 同一把锁下读取受影响的摘要和修订范围。
  Future<({String version, List<PersonalMemory> items})> deletionPreview({
    String? archive,
  }) => _business.transaction(() async {
    final links = _affected(await read(withClues: false), archive: archive);
    final rows = links.isEmpty
        ? <PersonalMemory>[]
        : _memoryRows(
            _decode(await _business.read(StorageKeys.personalMemory)),
          );
    final items = rows.where((row) => links.containsKey(row.id)).toList();
    final independent = await _independentFacts(raw, items);
    final remaining = archive == null
        ? const <String, _RemainingFact>{}
        : await _remainingFacts(raw, items, links, archive);
    return (
      version: _version(
        await _chatVersion(raw, archive),
        links,
        rows,
        independent,
        remaining,
      ),
      items: items,
    );
  });

  /// 兼容旧单条确认协议。
  Future<String?> affected({String? archive}) async {
    final links = _affected(await read(withClues: false), archive: archive);
    return links.length == 1
        ? sourceArchives(links.values.single).keys.firstOrNull
        : null;
  }

  /// 在调用方快照和目录锁内清除来源，已约定的提醒保持原样。
  static Future<void> eraseSources(
    RawStore raw, {
    String? archive,
    bool activeOnly = false,
    bool memoryOnly = false,
    String? retain,
    ExperienceDeletion? decision,
  }) async {
    final box = _decode(await raw.read(key));
    final entries = experiences(box);
    final affected = _affected(box, archive: archive, activeOnly: activeOnly);
    final env = affected.isEmpty || memoryOnly
        ? <String, dynamic>{}
        : _decode(await raw.read(StorageKeys.personalMemory));
    final rows = _memoryRows(env);
    final independent = memoryOnly
        ? const <String, _IndependentFact>{}
        : await _independentFacts(
            raw,
            rows.where((row) => affected.containsKey(row.id)),
          );
    final remaining = !memoryOnly && (archive != null || activeOnly)
        ? await _remainingFacts(raw, rows, affected, archive)
        : const <String, _RemainingFact>{};
    if (decision != null &&
        (decision.version !=
                _version(
                  await _chatVersion(raw, archive),
                  affected,
                  rows,
                  independent,
                  remaining,
                ) ||
            !rows
                .where((r) => affected.containsKey(r.id))
                .map((r) => r.id)
                .toSet()
                .containsAll(decision.keep))) {
      throw StateError('受影响的经历已变化，请重新确认');
    }
    final keep = decision?.keep ?? <String>{};
    if (retain != null) {
      if (decision != null ||
          affected.length != 1 ||
          !sourceArchives(affected.values.single).containsKey(retain) ||
          !rows.any((r) => affected.containsKey(r.id))) {
        throw StateError('经历来源已变化');
      }
      keep.add(affected.keys.single);
    }
    final remainingSources = Map.of(remaining)
      ..removeWhere((id, fact) => keep.contains(id) || fact.content == null);
    for (final e in affected.entries) {
      if (memoryOnly) break;
      if (remainingSources[e.key] case final fact?) {
        entries[e.key] = {'sourceArchives': fact.sources};
      } else if (keep.contains(e.key) || independent.containsKey(e.key)) {
        entries[e.key] = keep.contains(e.key)
            ? {'retained': true}
            : {'note': independent[e.key]!.noteId};
      } else {
        entries.remove(e.key);
      }
    }
    if (memoryOnly) {
      entries.clear();
      // Clearing all memories must not immediately repopulate them from old chats.
      box.remove('reviewExperiences');
    }
    if (affected.isNotEmpty && env.isNotEmpty) {
      env['items'] = [
        for (final r in rows)
          if (!affected.containsKey(r.id))
            r.toJson()
          else if (keep.contains(r.id))
            {
              ...r.toJson(),
              'retainedFromChat': true,
              'revision': r.revision + 1,
            }
          else if (remainingSources[r.id] case final fact?)
            {
              ...r.toJson(),
              'content': fact.content,
              'occurredOn': fact.occurredOn,
              'revision': r.revision + 1,
            }
          else if (independent.containsKey(r.id))
            {
              ...r.toJson(),
              'source': 'review',
              'content': independent[r.id]!.content,
              'occurredOn': independent[r.id]!.occurredOn,
              'enabled': false,
              'allowedUses': <String>[],
              'revision': r.revision + 1,
            },
      ];
      if (!await raw.write(StorageKeys.personalMemory, jsonEncode(env))) {
        throw StateError('记忆未清除');
      }
    }
    if (box.isNotEmpty) {
      if (!memoryOnly) {
        for (final row in rows) {
          if (affected.containsKey(row.id) &&
              !keep.contains(row.id) &&
              !remainingSources.containsKey(row.id)) {
            blockExperience(box, row.sourceRef);
          }
        }
      }
      setExperiences(box, entries);
      box['sourceGeneration'] = (box['sourceGeneration'] as int? ?? 0) + 1;
      if (archive == null) {
        box.remove('busyDay');
        box.remove('busyVersion');
      }
      if (!await raw.write(key, jsonEncode(box))) throw StateError('经历索引未清除');
    }
    for (final name in [cluesKey, 'cc.proactive.inbox.v1']) {
      final b = _decode(await raw.read(name));
      if (b.isEmpty) continue;
      var changed = false;
      if (name == 'cc.proactive.inbox.v1') {
        for (final field in [...ReviewRhythm.learnedFields, 'restBusy']) {
          changed = b.remove(field) != null || changed;
        }
      }
      for (final field in ['trip', 'chair', 'pending']) {
        final item = b[field] as Map<dynamic, dynamic>?;
        if (item != null &&
            (field == 'pending' ||
                memoryOnly ||
                archive == null && !activeOnly ||
                sourceArchives(item).containsValue(archive))) {
          b.remove(field);
          changed = true;
        }
      }
      if (changed && !await raw.write(name, jsonEncode(b))) {
        throw StateError('线索未清除');
      }
    }
  }

  /// 清空与恢复事务内清理设备专有资料，不复活旧授权，也不回退计数。
  static Future<void> invalidateDeviceData(RawStore raw) async {
    for (final name in [key, cluesKey, 'cc.proactive.inbox.v1']) {
      final r = await raw.read(name);
      if (r.state == RawReadState.absent) continue;
      final b = jsonDecode(r.value as String) as Map<String, dynamic>;
      for (final field in [
        'pending',
        'trip',
        'chair',
        'items',
        'busyDay',
        'experience',
        'experiences',
        'autoExperiences',
        'reviewExperiences',
        'reviewExclusions',
        'listenAtWork',
        'reviewGrants',
        'reviewGrantGeneration',
        'reviewRhythm',
        'progressChat',
        'reviewHistory',
        'reviewShifts',
        'reviewNotes',
        ...ReviewRhythm.learnedFields,
        'restBusy',
        'workRestFrom',
        'weekendRestFrom',
        'delivery',
        'noticeAttempts',
        'asked',
        'askedWishes',
        'unansweredCare',
        'stoppedWish',
        'stoppedWishes',
        'careStoppedAt',
        'progressStoppedAt',
        'progressTopicStops',
        'care',
        'wishChat',
        'emotionChat',
        'dailyChat',
        'scheduleThanks',
        'calendar',
        'todos',
        'history',
        'clues',
      ]) {
        b.remove(field);
      }
      if (name == key) {
        b['epoch'] = DateTime.now().microsecondsSinceEpoch;
        b['sourceGeneration'] = (b['sourceGeneration'] as int? ?? 0) + 1;
      }
      if (!await raw.write(name, jsonEncode(b))) throw StateError('无法清除本机建议');
    }
  }

  /// 当前指令只影响指定范围。
  static bool suggestions(Map<String, dynamic> box, DateTime time) =>
      box['enabled'] != false &&
      (box['quietUntil'] as int? ?? 0) <= time.millisecondsSinceEpoch;
}
