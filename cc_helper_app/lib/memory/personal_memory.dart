import 'memory_policy.dart';

/// A fact the user deliberately saved in the personal-memory page.
class PersonalMemory {
  /// Creates an immutable memory; AI use is opt-in for each item.
  const PersonalMemory({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.enabled = false,
    this.source = 'manual',
    this.sourceRef,
    this.privacy = MemoryPrivacy.ordinary,
    this.allowedUses = const <MemoryUse>[],
    this.expiresAt,
    this.revision = 1,
    this.retainedFromChat = false,
    this.occurredOn,
  });

  /// Stable identity used for updates and revocation.
  final String id;

  /// Short user-chosen label.
  final String title;

  /// User-authored fact or preference; never an app-setting override.
  final String content;

  /// Whether the user explicitly allowed relevant AI use.
  final bool enabled;

  /// Local creation timestamp in epoch milliseconds.
  final int createdAt;

  /// Last saved timestamp in epoch milliseconds.
  final int updatedAt;

  /// Explicitly known local calendar date of the experience, independent of saving.
  final String? occurredOn;

  static bool validOccurrenceDate(String value) {
    if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(value)) return false;
    final date = DateTime.tryParse(value);
    return date != null && date.toIso8601String().startsWith(value + 'T');
  }

  /// Monotonic revision for stale-editor and authorization checks.
  final int revision;

  /// 用户删除对话时明确保留了摘要。
  final bool retainedFromChat;

  /// Origin category for this record.
  final String source;

  /// Optional stable origin identifier, never the source text itself.
  final String? sourceRef;

  /// Privacy level selected or established when saving.
  final MemoryPrivacy privacy;

  /// Additional use permissions. [enabled] remains the legacy conversation
  /// permission so existing records keep their original narrow meaning.
  final List<MemoryUse> allowedUses;

  /// Optional absolute local epoch deadline. Expiry is checked before use.
  final int? expiresAt;

  /// Whether this record is authorized for [use] at [now].
  bool allows(MemoryUse use, int now) {
    if (memoryExpired(expiresAt, now) ||
        privacy == MemoryPrivacy.highlyConfidential) {
      return false;
    }
    return use == MemoryUse.conversation ? enabled : allowedUses.contains(use);
  }

  /// Versioned-storage representation without inferred fields.
  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'title': title,
    'content': content,
    'enabled': enabled,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'occurredOn': ?occurredOn,
    'revision': revision,
    if (retainedFromChat) 'retainedFromChat': true,
    'source': source,
    'sourceRef': ?sourceRef,
    'privacy': privacy.storageValue,
    'allowedUses': allowedUses.map((use) => use.storageValue).toList(),
    'expiresAt': ?expiresAt,
  };

  /// Strictly decodes an item; malformed records are not silently dropped.
  static PersonalMemory? decode(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final content = raw['content'];
    final enabled = raw['enabled'];
    final createdAt = raw['createdAt'];
    final updatedAt = raw['updatedAt'];
    final occurredOn = raw['occurredOn'];
    final revision = raw['revision'];
    final source = raw['source'];
    final sourceRef = raw['sourceRef'];
    final rawPrivacy = raw['privacy'];
    if (rawPrivacy != null && rawPrivacy is! String) return null;
    final privacy = rawPrivacy == null
        ? MemoryPrivacy.ordinary
        : MemoryPrivacy.fromStorage(rawPrivacy as String);
    final rawUses = raw['allowedUses'];
    final expiresAt = raw['expiresAt'];
    final uses = <MemoryUse>[];
    if (rawUses != null && rawUses is List) {
      for (final value in rawUses) {
        if (value is! String) return null;
        final use = MemoryUse.fromStorage(value);
        if (use == null || uses.contains(use)) return null;
        uses.add(use);
      }
    }
    if (id is! String ||
        id.trim().isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 40 ||
        content is! String ||
        content.trim().isEmpty ||
        content.length > 500 ||
        enabled is! bool ||
        createdAt is! int ||
        createdAt < 0 ||
        updatedAt is! int ||
        updatedAt < createdAt ||
        (occurredOn != null &&
            (occurredOn is! String || !validOccurrenceDate(occurredOn))) ||
        revision is! int ||
        revision < 1 ||
        source is! String ||
        !isMemorySource(source) ||
        (sourceRef != null &&
            (sourceRef is! String ||
                sourceRef.isEmpty ||
                sourceRef.length > 160)) ||
        privacy == null ||
        (rawUses != null && rawUses is! List) ||
        (expiresAt != null && (expiresAt is! int || expiresAt <= 0))) {
      return null;
    }
    return PersonalMemory(
      id: id,
      title: title,
      content: content,
      enabled: enabled,
      createdAt: createdAt,
      updatedAt: updatedAt,
      occurredOn: occurredOn as String?,
      revision: revision,
      retainedFromChat: raw['retainedFromChat'] == true,
      source: source,
      sourceRef: sourceRef is String ? sourceRef : null,
      privacy: privacy,
      allowedUses: List.unmodifiable(uses),
      expiresAt: expiresAt is int ? expiresAt : null,
    );
  }
}

/// Error messages contain fixed codes, never the user's saved text.
class PersonalMemoryException implements Exception {
  /// Creates a fixed-code error.
  const PersonalMemoryException(this.code);

  /// Non-sensitive failure code.
  final String code;
  @override
  String toString() => 'PersonalMemoryException($code)';
}
