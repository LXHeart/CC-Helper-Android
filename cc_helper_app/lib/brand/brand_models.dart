import 'dart:convert';

/// Where a personal image is displayed.
enum BrandImageRole {
  /// Hub identity and voice recording portrait.
  avatar,

  /// The conversation's floating and empty-state entrance.
  chatIcon,
}

/// Built-in images, plus an application-owned photograph.
enum BrandImageKind {
  /// Original CC card; its corners are already baked into the bitmap.
  card,

  /// CC initials.
  wordmark,

  /// A simple four-point star.
  spark,

  /// A normalized local image in the application's brand_images directory.
  photo,
}

/// One selected image. Photos never retain a picker URI or temporary path.
class BrandImageSource {
  /// Creates a built-in image, or an app-owned photograph.
  const BrandImageSource(this.kind, {this.path});

  /// Default image shared by both roles on first use.
  static const BrandImageSource defaultCard = BrandImageSource(
    BrandImageKind.card,
  );

  /// Image rendering variant.
  final BrandImageKind kind;

  /// Absolute path returned by the native image importer, when [kind] is photo.
  final String? path;

  /// Only generated PNG filenames within the private image directory qualify.
  static bool isOwnedPath(String? path) =>
      path != null &&
      path.startsWith('/') &&
      !path.split('/').contains('..') &&
      RegExp(r'/brand_images/[a-f0-9-]+\.png$').hasMatch(path);

  /// Reads a supported image choice; malformed values use the default card.
  static BrandImageSource fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return defaultCard;
    final kind = switch (value['kind']) {
      'wordmark' => BrandImageKind.wordmark,
      'spark' => BrandImageKind.spark,
      'photo' => BrandImageKind.photo,
      _ => BrandImageKind.card,
    };
    final path = value['path'];
    if (kind == BrandImageKind.photo) {
      if (path is! String || !isOwnedPath(path)) return defaultCard;
      return BrandImageSource(kind, path: path);
    }
    return BrandImageSource(kind);
  }

  /// Stable, versioned-preference representation.
  Map<String, Object> toJson() => <String, Object>{
    'kind': kind.name,
    if (kind == BrandImageKind.photo && path != null) 'path': path!,
  };

  @override
  bool operator ==(Object other) =>
      other is BrandImageSource && kind == other.kind && path == other.path;

  @override
  int get hashCode => Object.hash(kind, path);
}

/// Both image choices and their follow preference are committed together.
class BrandAppearance {
  /// Creates the stored choices; first use follows the default avatar.
  const BrandAppearance({
    this.avatar = BrandImageSource.defaultCard,
    this.chatIcon = BrandImageSource.defaultCard,
    this.sameAsAvatar = true,
  });

  /// Identity image, also used during voice recording.
  final BrandImageSource avatar;

  /// Independent chat image, preserved while following the avatar is enabled.
  final BrandImageSource chatIcon;

  /// Whether the conversation entrance follows [avatar].
  final bool sameAsAvatar;

  /// The actual image for a consumer's role.
  BrandImageSource imageFor(BrandImageRole role) =>
      role == BrandImageRole.avatar || sameAsAvatar ? avatar : chatIcon;

  /// All files still owned by either stored choice, including a hidden choice.
  Set<String> get imagePaths => <String>{
    if (avatar.kind == BrandImageKind.photo && avatar.path != null)
      avatar.path!,
    if (chatIcon.kind == BrandImageKind.photo && chatIcon.path != null)
      chatIcon.path!,
  };

  /// Replaces only the supplied fields.
  BrandAppearance copyWith({
    BrandImageSource? avatar,
    BrandImageSource? chatIcon,
    bool? sameAsAvatar,
  }) => BrandAppearance(
    avatar: avatar ?? this.avatar,
    chatIcon: chatIcon ?? this.chatIcon,
    sameAsAvatar: sameAsAvatar ?? this.sameAsAvatar,
  );

  /// Encodes one preference value so partial writes cannot split the choices.
  String encode() => jsonEncode(<String, Object>{
    'version': 1,
    'avatar': avatar.toJson(),
    'chatIcon': chatIcon.toJson(),
    'sameAsAvatar': sameAsAvatar,
  });

  /// Invalid or unsupported payloads safely retain the default appearance.
  static BrandAppearance decode(String? raw) {
    if (raw == null) return const BrandAppearance();
    try {
      final value = jsonDecode(raw);
      if (value is! Map<String, dynamic> || value['version'] != 1) {
        return const BrandAppearance();
      }
      return BrandAppearance(
        avatar: BrandImageSource.fromJson(value['avatar']),
        chatIcon: BrandImageSource.fromJson(value['chatIcon']),
        sameAsAvatar: value['sameAsAvatar'] is bool
            ? value['sameAsAvatar'] as bool
            : true,
      );
    } on Object {
      return const BrandAppearance();
    }
  }
}
