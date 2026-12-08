import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand_image_channel.dart';
import 'brand_models.dart';

/// Local presentation preference, excluded from business records and exports.
const String kBrandAppearancePreferenceKey = 'cc_helper.brand_appearance.v1';

/// Strict persistence boundary: a failed save must throw.
abstract class BrandPreferencesStore {
  /// Creates a store for appearance preferences only.
  const BrandPreferencesStore();

  /// Loads saved choices; null means no previous choice.
  Future<String?> read();

  /// Commits one encoded appearance value, or throws without claiming success.
  Future<void> write(String value);
}

/// SharedPreferences adapter that checks the platform's write result.
class SharedBrandPreferencesStore extends BrandPreferencesStore {
  /// Uses the application's shared preferences instance.
  const SharedBrandPreferencesStore(this.preferences);

  /// Underlying preference cache and platform bridge.
  final SharedPreferences preferences;

  @override
  Future<String?> read() async {
    await preferences.reload();
    return preferences.getString(kBrandAppearancePreferenceKey);
  }

  @override
  Future<void> write(String value) async {
    try {
      if (!await preferences.setString(kBrandAppearancePreferenceKey, value)) {
        throw StateError('头像与图标未保存');
      }
    } on Object {
      try {
        await preferences.reload();
      } on Object {
        // The original write failure remains authoritative.
      }
      rethrow;
    }
  }
}

/// No in-memory fallback is reported as a durable save.
final brandPreferencesStoreProvider = FutureProvider<BrandPreferencesStore>(
  (ref) async =>
      SharedBrandPreferencesStore(await SharedPreferences.getInstance()),
  retry: (_, _) => null,
);

/// Live saved appearance; cards use the original image while loading/failing.
final brandAppearanceProvider =
    AsyncNotifierProvider<BrandAppearanceNotifier, BrandAppearance>(
      BrandAppearanceNotifier.new,
      retry: (_, _) => null,
    );

/// Serializes writes and publishes only successfully persisted choices.
class BrandAppearanceNotifier extends AsyncNotifier<BrandAppearance> {
  Future<void> _tail = Future<void>.value();
  int _generation = 0;

  @override
  Future<BrandAppearance> build() async {
    _generation++;
    final store = await ref.watch(brandPreferencesStoreProvider.future);
    return BrandAppearance.decode(await store.read());
  }

  /// Saves an avatar or independent chat icon. Selecting an icon unlinks it.
  Future<bool> setImage(BrandImageRole role, BrandImageSource image) =>
      _queue((current) async {
        if (image.kind == BrandImageKind.photo &&
            (!BrandImageSource.isOwnedPath(image.path) ||
                !await File(image.path!).exists())) {
          throw StateError('图片已不可用，请重新选择');
        }
        return role == BrandImageRole.avatar
            ? current.copyWith(avatar: image)
            : current.copyWith(chatIcon: image, sameAsAvatar: false);
      });

  /// Changes linking without losing the previous independent chat image.
  Future<bool> setSameAsAvatar(bool value) =>
      _queue((current) async => current.copyWith(sameAsAvatar: value));

  /// Restores the default card for both roles and enables linking.
  Future<bool> restoreDefaults() =>
      _queue((_) async => const BrandAppearance());

  Future<bool> _queue(
    Future<BrandAppearance> Function(BrandAppearance) transform,
  ) {
    final operation = _tail.then((_) => _save(transform));
    _tail = operation.then((_) {});
    return operation;
  }

  Future<bool> _save(
    Future<BrandAppearance> Function(BrandAppearance) transform,
  ) async {
    if (!ref.mounted) return false;
    final current = state.asData?.value;
    if (current == null) return false;
    final generation = _generation;
    try {
      final next = await transform(current);
      final store = await ref.read(brandPreferencesStoreProvider.future);
      final channel = ref.read(brandImageChannelProvider);
      if (!ref.mounted || generation != _generation) return false;
      await store.write(next.encode());
      if (!ref.mounted || generation != _generation) return false;
      state = AsyncData(next);
      for (final path in current.imagePaths.difference(next.imagePaths)) {
        try {
          await channel.discardImage(path);
        } on Object {
          // Cleanup is best effort after a successful durable save. A stale
          // unreferenced image must not turn that save into a reported failure.
        }
      }
      return true;
    } on Object {
      return false;
    }
  }

  /// Retries an unsuccessful read from persistent storage.
  void retry() => ref.invalidate(brandPreferencesStoreProvider);
}
