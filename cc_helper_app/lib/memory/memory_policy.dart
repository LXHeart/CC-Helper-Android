/// Independent permissions attached to a saved memory.
///
/// A permission is intentionally narrower than the fact itself. Granting
/// normal conversation access does not grant background review or proactive
/// chat access.
enum MemoryUse {
  /// Use when answering a user-initiated conversation.
  conversation,

  /// Use when preparing a proactive chat opening.
  proactiveChat,

  /// Use during an autonomous background review.
  backgroundReview,

  /// Use while producing local schedule suggestions.
  scheduleSuggestion;

  /// Stable value for backup and restore.
  String get storageValue => switch (this) {
    MemoryUse.conversation => 'conversation',
    MemoryUse.proactiveChat => 'proactiveChat',
    MemoryUse.backgroundReview => 'backgroundReview',
    MemoryUse.scheduleSuggestion => 'scheduleSuggestion',
  };

  /// User-facing permission label.
  String get label => switch (this) {
    MemoryUse.conversation => '普通对话',
    MemoryUse.proactiveChat => '主动聊天',
    MemoryUse.backgroundReview => '后台回顾',
    MemoryUse.scheduleSuggestion => '日程建议',
  };

  /// Rejects unknown permissions.
  static MemoryUse? fromStorage(String value) {
    for (final use in values) {
      if (use.storageValue == value) return use;
    }
    return null;
  }
}

/// Privacy class of a memory. Highly confidential values are never eligible
/// for automatic memory use.
enum MemoryPrivacy {
  /// Ordinary, non-sensitive personal information.
  ordinary,

  /// Sensitive information that requires explicit consent before saving.
  private,

  /// Secrets such as passwords, codes and API keys. These are rejected.
  highlyConfidential;

  /// Stable value for backup and restore.
  String get storageValue => switch (this) {
    MemoryPrivacy.ordinary => 'ordinary',
    MemoryPrivacy.private => 'private',
    MemoryPrivacy.highlyConfidential => 'highlyConfidential',
  };

  /// User-facing permission label.
  String get label => switch (this) {
    MemoryPrivacy.ordinary => '普通',
    MemoryPrivacy.private => '私密',
    MemoryPrivacy.highlyConfidential => '高度机密',
  };

  /// Rejects unknown privacy classes.
  static MemoryPrivacy? fromStorage(String value) {
    for (final privacy in values) {
      if (privacy.storageValue == value) return privacy;
    }
    return null;
  }
}

/// Maximum length for a human-readable source note. The note is metadata and
/// must never become a copy of a complete chat message.
const int kMemorySourceDetailMaxLength = 200;

/// Returns whether a timestamp has expired. Expiry is checked at read time so
/// a clock change or app restart cannot extend a record's lifetime.
bool memoryExpired(int? expiresAt, int now) =>
    expiresAt != null && expiresAt <= now;

/// Validates the small, stable set of source identifiers used by memory rows.
bool isMemorySource(String source) =>
    source == 'manual' ||
    source == 'conversation' ||
    source == 'review' ||
    source == 'import' ||
    source == 'correction';
