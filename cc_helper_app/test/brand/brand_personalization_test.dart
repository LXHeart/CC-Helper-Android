import 'package:cc_helper_app/brand/brand_card.dart';
import 'package:cc_helper_app/brand/brand_image_channel.dart';
import 'package:cc_helper_app/brand/brand_models.dart';
import 'package:cc_helper_app/brand/brand_personalization_page.dart';
import 'package:cc_helper_app/brand/brand_preferences.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Store extends BrandPreferencesStore {
  String? raw;
  bool reject = false;
  int writes = 0;

  @override
  Future<String?> read() async => raw;

  @override
  Future<void> write(String value) async {
    writes++;
    if (reject) throw StateError('disk failed');
    raw = value;
  }
}

class _Picker extends BrandImageChannel {
  bool fail = false;
  int picks = 0;
  BrandImageSource? result;
  final discarded = <String>[];

  @override
  Future<BrandImageSource?> pickImage() async {
    picks++;
    if (fail) {
      throw PlatformException(
        code: 'too_large',
        message: '图片太大，请选择不超过 20 MB 的图片。',
      );
    }
    return result;
  }

  @override
  Future<bool> discardImage(String path) async {
    discarded.add(path);
    return true;
  }
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Store store, {
  _Picker? picker,
  Widget child = const BrandPersonalizationPage(),
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        brandPreferencesStoreProvider.overrideWith((_) async => store),
        brandImageChannelProvider.overrideWithValue(picker ?? _Picker()),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        builder: (_, child) => MediaQuery(
          data: MediaQueryData(
            size: Size(width, 844),
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

void main() {
  testWidgets(
    'built-in selection previews without saving, and cancel preserves both roles',
    (tester) async {
      final store = _Store();
      final container = await _pump(tester, store);
      await tester.tap(find.byKey(const Key('brand-change-avatar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-option-wordmark')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BrandCard>(find.byKey(const Key('brand-draft-preview')))
            .source!
            .kind,
        BrandImageKind.wordmark,
      );
      expect(store.writes, 0);
      await tester.tap(find.byKey(const Key('brand-image-cancel')));
      await tester.pumpAndSettle();
      expect(
        container.read(brandAppearanceProvider).asData!.value.avatar,
        BrandImageSource.defaultCard,
      );
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'applying the chat icon unlinks it and updates the separate preview',
    (tester) async {
      final store = _Store();
      final container = await _pump(tester, store);
      await tester.tap(find.byKey(const Key('brand-change-chatIcon')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-option-spark')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-image-apply')));
      await tester.pumpAndSettle();
      final saved = container.read(brandAppearanceProvider).asData!.value;
      expect(saved.sameAsAvatar, isFalse);
      expect(saved.avatar.kind, BrandImageKind.card);
      expect(
        saved.imageFor(BrandImageRole.chatIcon).kind,
        BrandImageKind.spark,
      );
      expect(find.byKey(const Key('brand-draft-preview')), findsNothing);
      expect(find.text('已保存，新形象已生效。'), findsOneWidget);
      expect(
        tester.widget<Switch>(find.byKey(const Key('brand-sync'))).value,
        isFalse,
      );
    },
  );

  testWidgets(
    'a failed save keeps the sheet open and the old appearance intact',
    (tester) async {
      final store = _Store()..reject = true;
      final container = await _pump(tester, store);
      await tester.tap(find.byKey(const Key('brand-change-avatar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-option-wordmark')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-image-apply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('brand-image-error')), findsOneWidget);
      expect(find.byKey(const Key('brand-draft-preview')), findsOneWidget);
      expect(
        container.read(brandAppearanceProvider).asData!.value.avatar.kind,
        BrandImageKind.card,
      );
      store.reject = false;
      await tester.tap(find.byKey(const Key('brand-image-apply')));
      await tester.pumpAndSettle();
      expect(
        container.read(brandAppearanceProvider).asData!.value.avatar.kind,
        BrandImageKind.wordmark,
      );
    },
  );

  testWidgets(
    'picker cancel is silent and picker failure is displayed without committing',
    (tester) async {
      final store = _Store();
      final picker = _Picker();
      await _pump(tester, store, picker: picker);
      await tester.tap(find.byKey(const Key('brand-change-avatar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-pick-photo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('brand-image-error')), findsNothing);
      expect(store.writes, 0);
      picker.fail = true;
      await tester.tap(find.byKey(const Key('brand-pick-photo')));
      await tester.pumpAndSettle();
      expect(find.text('图片太大，请选择不超过 20 MB 的图片。'), findsOneWidget);
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'default square card keeps baked corners and voice still clips to a circle',
    (tester) async {
      await _pump(
        tester,
        _Store(),
        child: const Scaffold(
          body: Row(
            children: <Widget>[
              BrandCard(key: Key('square')),
              BrandCard(key: Key('round'), circle: true),
            ],
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('square')),
          matching: find.byType(ClipRRect),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('square')),
          matching: find.byType(ClipOval),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('round')),
          matching: find.byType(ClipOval),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'saved updates repaint avatar and chat consumers according to role',
    (tester) async {
      final container = await _pump(
        tester,
        _Store(),
        child: const Scaffold(
          body: Row(
            children: <Widget>[
              BrandCard(key: Key('avatar')),
              BrandCard(key: Key('chat'), role: BrandImageRole.chatIcon),
            ],
          ),
        ),
      );
      await container
          .read(brandAppearanceProvider.notifier)
          .setImage(
            BrandImageRole.avatar,
            const BrandImageSource(BrandImageKind.wordmark),
          );
      await tester.pumpAndSettle();
      expect(find.text('CC'), findsNWidgets(2));
      await container
          .read(brandAppearanceProvider.notifier)
          .setImage(
            BrandImageRole.chatIcon,
            const BrandImageSource(BrandImageKind.spark),
          );
      await tester.pumpAndSettle();
      expect(find.text('CC'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('avatar')),
          matching: find.text('CC'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'narrow screens and enlarged text retain actionable controls without overflow',
    (tester) async {
      await _pump(tester, _Store(), width: 320, scale: 1.6);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const Key('brand-change-avatar')));
      await tester.tap(find.byKey(const Key('brand-change-avatar')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const Key('brand-image-cancel')));
      await tester.tap(find.byKey(const Key('brand-image-cancel')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'different role images crossfade during both shared-element directions',
    (tester) async {
      final store = _Store()
        ..raw = const BrandAppearance(
          avatar: BrandImageSource(BrandImageKind.wordmark),
          chatIcon: BrandImageSource(BrandImageKind.spark),
          sameAsAvatar: false,
        ).encode();
      await _pump(
        tester,
        store,
        child: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: <Widget>[
                const BrandCard(
                  role: BrandImageRole.chatIcon,
                  heroTag: kCcBrandHeroTag,
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Center(
                          child: BrandCard(heroTag: kCcBrandHeroTag),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Open hub'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open hub'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byKey(const Key('brand-image-flight')), findsOneWidget);
      double opacity(String key) =>
          tester.widget<FadeTransition>(find.byKey(Key(key))).opacity.value;
      expect(
        opacity('brand-flight-from'),
        greaterThan(opacity('brand-flight-to')),
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(opacity('brand-flight-from'), inExclusiveRange(0, 1));
      expect(opacity('brand-flight-to'), inExclusiveRange(0, 1));
      expect(
        opacity('brand-flight-from') + opacity('brand-flight-to'),
        closeTo(1, .001),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byKey(const Key('brand-image-flight')), findsOneWidget);
      expect(
        opacity('brand-flight-from'),
        greaterThan(opacity('brand-flight-to')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('brand-image-flight')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancelled photo candidates are discarded without changing saved choices',
    (tester) async {
      final picker = _Picker()
        ..result = const BrandImageSource(
          BrandImageKind.photo,
          path: '/missing/brand_images/abc-123.png',
        );
      final store = _Store();
      await _pump(tester, store, picker: picker);
      await tester.tap(find.byKey(const Key('brand-change-avatar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('brand-pick-photo')));
      await tester.pumpAndSettle();
      expect(store.writes, 0);
      await tester.tap(find.byKey(const Key('brand-image-cancel')));
      await tester.pumpAndSettle();
      expect(picker.discarded, <String>['/missing/brand_images/abc-123.png']);
      expect(store.raw, isNull);
    },
  );
}
