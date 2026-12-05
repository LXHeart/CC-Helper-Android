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
    this.revision = 1,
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

  /// Monotonic revision for stale-editor and authorization checks.
  final int revision;

  /// The sole supported source is a deliberate save in the local UI.
  String get source => 'manual';

  /// Versioned-storage representation without inferred fields.
  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'title': title,
    'content': content,
    'enabled': enabled,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'revision': revision,
    'source': source,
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
    final revision = raw['revision'];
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
        revision is! int ||
        revision < 1 ||
        raw['source'] != 'manual') {
      return null;
    }
    return PersonalMemory(
      id: id,
      title: title,
      content: content,
      enabled: enabled,
      createdAt: createdAt,
      updatedAt: updatedAt,
      revision: revision,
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
