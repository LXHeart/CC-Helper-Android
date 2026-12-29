import '../agent/chat_history.dart';
import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../memory/memory_policy.dart';
import '../memory/personal_memory.dart';
import '../memory/personal_memory_store.dart';
import '../outreach/experience_rules.dart';
import '../storage/maintenance_gate.dart';
import '../storage/outreach_state.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import '../storage/storage_service.dart' show NotesStore;

typedef _Statement = ({
  String id,
  String? archive,
  String text,
  DateTime at,
  bool note,
});

/// Local only. Discovery is independent of the prompt, model result and delivery.
/// Read, deduplicate and commit inside one transaction, before any network wait.
Future<int> discoverReviewExperiences(
  RawStore raw,
  DateTime now,
) => OutreachState(raw, now: () => now).locked((box, save) async {
  if (box['enabled'] == false ||
      box['autoExperiences'] != true ||
      box['reviewExperiences'] != true ||
      box['stopWorkChat'] == true ||
      box['reviewHistory'] != true && box['reviewNotes'] != true) {
    return 0;
  }
  final lower = now.subtract(const Duration(days: 2));
  bool recent(DateTime at) => !at.isBefore(lower) && !at.isAfter(now);
  final rows = <_Statement>[];
  void add(Iterable<ChatHistoryEntry> entries, String? archive) {
    for (final e in entries) {
      if (isPrivateChatId(e.id) ||
          e.role != 'user' ||
          !recent(e.createdAt) ||
          e.memoryDerived ||
          e.notesDerived ||
          e.proactiveDerived ||
          e.attachments.isNotEmpty ||
          e.voiceDeliveryPending) {
        continue;
      }
      rows.add((
        id: e.id,
        archive: archive,
        text: e.text.trim(),
        at: e.createdAt,
        note: false,
      ));
    }
  }

  if (box['reviewHistory'] == true) {
    final history = PersistedChatHistorySource(rawStore: raw);
    add((await history.loadOlder(limit: 30)).entries, null);
    for (final a
        in (await history.listArchives())
            .where((a) => recent(a.updatedAt))
            .take(3)) {
      add((await history.loadArchive(a.id)).reversed.take(30), a.id);
    }
  }
  if (box['reviewNotes'] == true) {
    final notes = await NotesStore(rawStore: raw).loadState();
    if (NotesStore.isReadError(notes.state)) return 0;
    for (final n
        in notes.notes
            .where(
              (n) =>
                  n.source == 'manual' &&
                  n.attachmentSummary == null &&
                  n.tags.contains(ExperienceFact.independentNoteTag),
            )
            .take(30)) {
      final at = DateTime.fromMillisecondsSinceEpoch(n.updatedAt);
      if (recent(at)) {
        rows.add((
          id: n.id,
          archive: null,
          text: n.body.trim(),
          at: at,
          note: true,
        ));
      }
    }
  }
  if (rows.isEmpty) return 0;
  final current = await PersonalMemoryStore(
    rawStore: raw,
    queue: SerialWriteQueue(),
    gate: MaintenanceGate(),
  ).loadState();
  if (!current.readable) return 0;
  final items = current.items.toList();
  final links = OutreachState.experiences(box);
  final stamp = now.millisecondsSinceEpoch;
  final stop = RegExp(
    r'说错了|搞错了|记错了|其实只|只过了终面|没收到录用|别记|不要记|别再提|别主动提|忘掉|忘了这|别保存|不保存|没有发生|并没有|并未|还没|没通过|没上线|更正|撤回',
  );
  rows.sort(
    (a, b) => a.note == b.note
        ? b.at.compareTo(a.at)
        : a.note
        ? 1
        : -1,
  );
  // Preserve a veto on this exact source while it could still be read.
  // Deleting a later correction must not resurrect an older statement.
  final vetoes = <String, int>{
    for (final e in (box['reviewExclusions'] as Map? ?? const {}).entries)
      if (e.value is int && (e.value as int) >= lower.millisecondsSinceEpoch)
        e.key as String: e.value as int,
  };
  var changed = false;
  var changedVetoes = false;
  for (final row in rows) {
    final fact = ExperienceFact.fromChat(row.text);
    if (fact == null) continue;
    final key = fnv1a64Hex(
      '${row.note}|${row.id}|${row.at.millisecondsSinceEpoch}|${fact.key}',
    );
    if (vetoes.containsKey(key)) continue;
    if (rows.any(
      (r) =>
          !r.at.isBefore(row.at) &&
          stop.hasMatch(r.text) &&
          (r.id == row.id ||
              !r.note && !row.note && r.archive == row.archive ||
              r.text.contains(fact.title) ||
              fact.key.startsWith('offer:') &&
                  RegExp('终面|录用').hasMatch(r.text)),
    )) {
      vetoes[key] = row.at.millisecondsSinceEpoch;
      changedVetoes = true;
      continue;
    }
    final ref = 'experience:${fact.key}';
    if (OutreachState.experienceBlocked(box, ref)) continue;
    final day = row.note
        ? ExperienceFact.absoluteOccurrence(row.text)
        : ExperienceFact.occurrence(row.text, row.at);
    if (ExperienceFact.hasAbsoluteDay(row.text) &&
        (day == null ||
            day.compareTo(row.at.toIso8601String().substring(0, 10)) > 0)) {
      continue;
    }
    final old = items.where((m) => m.sourceRef == ref).firstOrNull;
    if (old != null) {
      if (row.note ||
          old.source != 'conversation' ||
          !fact.hasStableIdentity ||
          old.retainedFromChat ||
          old.privacy != MemoryPrivacy.ordinary ||
          old.occurredOn != null && day != null && day != old.occurredOn ||
          memoryExpired(old.expiresAt, stamp) ||
          fact.supportedContent(old.content) == null) {
        continue;
      }
      final link = links[old.id];
      if (link == null || link['note'] != null || link['retained'] == true) {
        continue;
      }
      final sources = OutreachState.sourceArchives(link);
      if (sources.containsKey(row.id)) continue;
      links[old.id] = {'sourceArchives': sources..[row.id] = row.archive};
      changed = true;
      continue;
    }
    if (items.length >= PersonalMemoryStore.maxItems ||
        items.any((m) => m.title == fact.title) ||
        fact.title.length > 40 ||
        fact.content.length > 500 ||
        ref.length > 160) {
      continue;
    }
    var suffix = 0;
    var id = 'memory_${stamp}_review';
    while (items.any((m) => m.id == id)) {
      id = 'memory_${stamp}_review_${++suffix}';
    }
    items.insert(
      0,
      PersonalMemory(
        id: id,
        title: fact.title,
        content: fact.content,
        createdAt: stamp,
        updatedAt: stamp,
        source: row.note ? 'review' : 'conversation',
        sourceRef: ref,
        occurredOn: day,
      ),
    );
    links[id] = row.note
        ? {'note': row.id}
        : {
            'sourceArchives': {row.id: row.archive},
          };
    changed = true;
  }
  if (changedVetoes) box['reviewExclusions'] = vetoes;
  if (!changed && changedVetoes) await save();
  if (changed) {
    OutreachState.setExperiences(box, links);
    await OutreachState.commitExperiences(
      raw,
      box,
      PersonalMemoryRead('ok', items: items, updatedAt: stamp).toJson(),
    );
  }
  return items.length - current.items.length;
}, withClues: false);
