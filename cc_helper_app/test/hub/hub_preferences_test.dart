import 'package:cc_helper_app/hub/hub_preferences.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RejectingPrefs extends MemorySettingsPrefs {
  bool fail = true;
  @override
  Future<void> setString(String key, String value) async {
    if (fail) throw StateError('disk failure');
    return super.setString(key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('default exposes all nine, settings last and schedule first', () {
    final prefs = HubPreferences();
    expect(prefs.visible, HubTab.values);
    expect(prefs.visible.last, HubTab.settings);
    expect(prefs.selected, HubTab.schedule);
  });

  test('settings moves with all tabs and cannot be hidden', () {
    final prefs = HubPreferences()
        .reorderVisible(8, 0)
        .showing(HubTab.settings, false);
    expect(prefs.visible.first, HubTab.settings);
    expect(prefs.visible.length, 9);
    final allHidden = HubTab.values.fold(prefs, (v, t) => v.showing(t, false));
    expect(allHidden.visible, [HubTab.settings]);
    expect(allHidden.selected, HubTab.settings);
  });

  test('hidden slots and selected record survive reorder and restore', () {
    final prefs = HubPreferences(selected: HubTab.ledger)
        .showing(HubTab.tools, false)
        .reorderVisible(2, 0);
    expect(prefs.visible.first, HubTab.ledger);
    expect(prefs.selected, HubTab.ledger);
    expect(prefs.order[1], HubTab.tools);
    final restored = prefs.showing(HubTab.tools, true);
    expect(restored.visible[1], HubTab.tools);
    expect(restored.selected, HubTab.ledger);
    final hiddenActive = prefs.showing(HubTab.ledger, false);
    expect(hiddenActive.selected, hiddenActive.visible.first);
  });

  test('reorderAll moves a leading module downward to the dropped index', () {
    final moved = HubPreferences().reorderAll(1, 3);
    expect(moved.order, [
      HubTab.schedule,
      HubTab.expiry,
      HubTab.ledger,
      HubTab.tools,
      HubTab.todo,
      HubTab.weight,
      HubTab.notes,
      HubTab.habits,
      HubTab.settings,
    ]);
  });

  test(
    'reorderVisible moves a visible module downward and keeps hidden slots',
    () {
      final moved = HubPreferences(
        hidden: [HubTab.expiry],
      ).reorderVisible(1, 3);
      expect(moved.visible, [
        HubTab.schedule,
        HubTab.ledger,
        HubTab.todo,
        HubTab.tools,
        HubTab.weight,
        HubTab.notes,
        HubTab.habits,
        HubTab.settings,
      ]);
      expect(moved.order[2], HubTab.expiry);
    },
  );

  test(
    'queued operations persist as one complete state across restarts',
    () async {
      SharedPreferences.setMockInitialValues({'unrelated': 'keep'});
      final first = ProviderContainer();
      await first.read(hubPreferencesProvider.future);
      final notifier = first.read(hubPreferencesProvider.notifier);
      expect(
        await Future.wait([
          notifier.setVisible(HubTab.weight, false),
          notifier.reorder(7, 0),
          notifier.select(HubTab.ledger),
        ]),
        everyElement(isTrue),
      );
      final expected = first.read(hubPreferencesProvider).requireValue.encode();
      first.dispose();
      final second = ProviderContainer();
      addTearDown(second.dispose);
      final loaded = await second.read(hubPreferencesProvider.future);
      expect(loaded.encode(), expected);
      expect(loaded.hidden, contains(HubTab.weight));
      expect(loaded.visible.first, HubTab.settings);
      expect(loaded.selected, HubTab.ledger);
      expect(
        (await SharedPreferences.getInstance()).getString('unrelated'),
        'keep',
      );
    },
  );

  test('failed reorder retains saved order and permits retry', () async {
    final prefs = _RejectingPrefs();
    final c = ProviderContainer(
      overrides: [strictUiPreferencesProvider.overrideWith((_) async => prefs)],
    );
    addTearDown(c.dispose);
    await c.read(hubPreferencesProvider.future);
    final notifier = c.read(hubPreferencesProvider.notifier);
    expect(await notifier.reorder(8, 0), isFalse);
    expect(c.read(hubPreferencesProvider).requireValue.order, HubTab.values);
    prefs.fail = false;
    expect(await notifier.reorder(8, 0), isTrue);
    expect(
      c.read(hubPreferencesProvider).requireValue.order.first,
      HubTab.settings,
    );
  });

  test(
    'corrupt preference has explicit error and user-triggered recovery',
    () async {
      final prefs = MemorySettingsPrefs({hubPreferencesKey: 'not json'});
      final c = ProviderContainer(
        overrides: [
          strictUiPreferencesProvider.overrideWith((_) async => prefs),
        ],
      );
      addTearDown(c.dispose);
      await expectLater(
        c.read(hubPreferencesProvider.future),
        throwsFormatException,
      );
      expect(c.read(hubPreferencesProvider).hasError, isTrue);
      expect(await c.read(hubPreferencesProvider.notifier).reset(), isTrue);
      expect(
        c.read(hubPreferencesProvider).requireValue.visible,
        HubTab.values,
      );
    },
  );

  test(
    'unknown, duplicate and missing ids normalize without losing settings',
    () {
      final loaded = HubPreferences.decode(
        '{"order":["ledger","ledger","future"],"hidden":["settings","todo"],"selected":"todo"}',
      );
      expect(loaded.order.length, 9);
      expect(loaded.order.first, HubTab.ledger);
      expect(loaded.hidden, {HubTab.todo});
      expect(loaded.selected, HubTab.ledger);
    },
  );
}
