import 'dart:async';
import 'dart:io';

import 'package:cc_helper_app/brand/brand_image_channel.dart';
import 'package:cc_helper_app/brand/brand_models.dart';
import 'package:cc_helper_app/brand/brand_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends BrandPreferencesStore {
  String? raw;
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? gate;
  final writes = <String>[];

  @override
  Future<String?> read() async {
    if (failRead) throw StateError('read failed');
    return raw;
  }

  @override
  Future<void> write(String value) async {
    writes.add(value);
    final waiting = gate;
    gate = null;
    if (waiting != null) await waiting.future;
    if (failWrite) throw StateError('write failed');
    raw = value;
  }
}

class _Channel extends BrandImageChannel {
  final discarded = <String>[];
  bool cleanupThrows = false;

  @override
  Future<BrandImageSource?> pickImage() async => null;

  @override
  Future<bool> discardImage(String path) async {
    discarded.add(path);
    if (cleanupThrows) throw StateError('cleanup failed');
    return true;
  }
}

class _RejectedPrefs implements SharedPreferences {
  String? cache = 'original';
  int reloads = 0;

  @override
  Future<bool> setString(String key, String value) async {
    cache = value;
    return false;
  }

  @override
  String? getString(String key) => cache;

  @override
  Future<void> reload() async {
    reloads++;
    cache = 'original';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProviderContainer _container(_Store store, [_Channel? channel]) =>
    ProviderContainer(
      overrides: [
        brandPreferencesStoreProvider.overrideWith((_) async => store),
        brandImageChannelProvider.overrideWithValue(channel ?? _Channel()),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const wordmark = BrandImageSource(BrandImageKind.wordmark);
  const spark = BrandImageSource(BrandImageKind.spark);

  test('new, malformed and unsupported preferences retain safe defaults', () {
    for (final raw in <String?>[null, 'invalid', '{}', '{"version":2}']) {
      final appearance = BrandAppearance.decode(raw);
      expect(appearance.sameAsAvatar, isTrue);
      expect(appearance.avatar, BrandImageSource.defaultCard);
    }
    for (final path in <String>[
      '/tmp/file.png',
      'content://media/image/1',
      '/data/brand_images/../../private.png',
      '/data/brand_images/external.jpg',
    ]) {
      expect(
        BrandImageSource.fromJson(<String, Object>{
          'kind': 'photo',
          'path': path,
        }),
        BrandImageSource.defaultCard,
      );
    }
  });

  test(
    'independent choices and linking survive a new provider container',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final first = ProviderContainer();
      await first.read(brandAppearanceProvider.future);
      final writer = first.read(brandAppearanceProvider.notifier);
      expect(await writer.setImage(BrandImageRole.avatar, wordmark), isTrue);
      expect(await writer.setImage(BrandImageRole.chatIcon, spark), isTrue);
      expect(await writer.setSameAsAvatar(true), isTrue);
      first.dispose();

      final second = ProviderContainer();
      addTearDown(second.dispose);
      final restored = await second.read(brandAppearanceProvider.future);
      expect(restored.avatar, wordmark);
      expect(restored.chatIcon, spark);
      expect(restored.imageFor(BrandImageRole.chatIcon), wordmark);
      expect(
        await second
            .read(brandAppearanceProvider.notifier)
            .setSameAsAvatar(false),
        isTrue,
      );
      expect(
        second
            .read(brandAppearanceProvider)
            .asData!
            .value
            .imageFor(BrandImageRole.chatIcon),
        spark,
      );
    },
  );

  test(
    'failed platform commit reloads its speculative cache and throws',
    () async {
      final prefs = _RejectedPrefs();
      final store = SharedBrandPreferencesStore(prefs);
      await expectLater(store.write('new value'), throwsStateError);
      expect(prefs.cache, 'original');
      expect(prefs.reloads, 1);
    },
  );

  test('failed save preserves both choices and can be retried', () async {
    final store = _Store()..failWrite = true;
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(brandAppearanceProvider.future);
    final writer = container.read(brandAppearanceProvider.notifier);
    expect(await writer.setImage(BrandImageRole.chatIcon, spark), isFalse);
    final original = container.read(brandAppearanceProvider).asData!.value;
    expect(original.sameAsAvatar, isTrue);
    expect(original.chatIcon, BrandImageSource.defaultCard);
    expect(store.raw, isNull);
    store.failWrite = false;
    expect(await writer.setImage(BrandImageRole.chatIcon, spark), isTrue);
    final saved = BrandAppearance.decode(store.raw);
    expect(saved.sameAsAvatar, isFalse);
    expect(saved.chatIcon, spark);
  });

  test(
    'queued role edits merge against the most recently committed value',
    () async {
      final gate = Completer<void>();
      final store = _Store()..gate = gate;
      final container = _container(store);
      addTearDown(container.dispose);
      await container.read(brandAppearanceProvider.future);
      final writer = container.read(brandAppearanceProvider.notifier);
      final avatar = writer.setImage(BrandImageRole.avatar, wordmark);
      final icon = writer.setImage(BrandImageRole.chatIcon, spark);
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, hasLength(1));
      expect(
        container.read(brandAppearanceProvider).asData!.value.avatar,
        BrandImageSource.defaultCard,
      );
      gate.complete();
      expect(await avatar, isTrue);
      expect(await icon, isTrue);
      final saved = BrandAppearance.decode(store.raw);
      expect(saved.avatar, wordmark);
      expect(saved.chatIcon, spark);
      expect(saved.sameAsAvatar, isFalse);
    },
  );

  test(
    'read failure is explicit and cannot silently save default settings',
    () async {
      final store = _Store()..failRead = true;
      final container = _container(store);
      addTearDown(container.dispose);
      await expectLater(
        container.read(brandAppearanceProvider.future),
        throwsA(anything),
      );
      expect(container.read(brandAppearanceProvider).hasError, isTrue);
      expect(
        await container
            .read(brandAppearanceProvider.notifier)
            .restoreDefaults(),
        isFalse,
      );
      expect(store.writes, isEmpty);
      store.failRead = false;
      container.read(brandAppearanceProvider.notifier).retry();
      expect(
        (await container.read(brandAppearanceProvider.future)).sameAsAvatar,
        isTrue,
      );
    },
  );

  test('photo is retained while either role references it; reset cleans only after commit', () async {
    final directory = await Directory.systemTemp.createTemp('cc-brand-test-');
    addTearDown(() => directory.delete(recursive: true));
    final folder = await Directory('${directory.path}/brand_images').create();
    final file = await File('${folder.path}/abc-123.png')
        .writeAsBytes(<int>[1]);
    final photo = BrandImageSource(BrandImageKind.photo, path: file.path);
    final store = _Store();
    final channel = _Channel();
    final container = _container(store, channel);
    addTearDown(container.dispose);
    await container.read(brandAppearanceProvider.future);
    final writer = container.read(brandAppearanceProvider.notifier);
    expect(await writer.setImage(BrandImageRole.avatar, photo), isTrue);
    expect(await writer.setImage(BrandImageRole.chatIcon, photo), isTrue);
    expect(await writer.setImage(BrandImageRole.avatar, wordmark), isTrue);
    expect(channel.discarded, isEmpty);
    store.failWrite = true;
    expect(await writer.restoreDefaults(), isFalse);
    expect(channel.discarded, isEmpty);
    store.failWrite = false;
    channel.cleanupThrows = true;
    expect(await writer.restoreDefaults(), isTrue);
    expect(channel.discarded, <String>[file.path]);
    expect(
      BrandAppearance.decode(store.raw).avatar,
      BrandImageSource.defaultCard,
    );
  });

  test('missing imported image cannot replace the saved image', () async {
    final store = _Store();
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(brandAppearanceProvider.future);
    expect(
      await container
          .read(brandAppearanceProvider.notifier)
          .setImage(
            BrandImageRole.avatar,
            const BrandImageSource(
              BrandImageKind.photo,
              path: '/does-not-exist/brand_images/abc.png',
            ),
          ),
      isFalse,
    );
    expect(store.writes, isEmpty);
  });

  test(
    'picker cancellation and malformed platform paths are distinguished',
    () async {
      const method = MethodChannel('cc_helper/brand_image');
      const channel = MethodBrandImageChannel();
      Object? response;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(method, (call) async => response);
      addTearDown(() => messenger.setMockMethodCallHandler(method, null));
      expect(await channel.pickImage(), isNull);
      response = <String, Object>{'path': '/tmp/temporary.png'};
      await expectLater(channel.pickImage(), throwsFormatException);
      response = <String, Object>{'path': '/data/app/brand_images/abc-123.png'};
      expect(
        (await channel.pickImage())!.path,
        '/data/app/brand_images/abc-123.png',
      );
      expect(await channel.discardImage('/data/private.json'), isFalse);
    },
  );
}
