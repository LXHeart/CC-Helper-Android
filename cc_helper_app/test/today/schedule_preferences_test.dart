import 'dart:async';

import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/widgets/widget_preferences_signal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledPrefs extends MemorySettingsPrefs {
  _ControlledPrefs([super.initial]);

  bool failRead = false;
  bool failWrite = false;
  Completer<void>? writeGate;
  final List<String> writes = <String>[];

  @override
  String? getString(String key) {
    if (failRead) throw StateError('read unavailable');
    return super.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    writes.add(value);
    final gate = writeGate;
    writeGate = null;
    if (gate != null) await gate.future;
    if (failWrite) throw StateError('write unavailable');
    await super.setString(key, value);
  }
}

/// Models the legacy plugin's optimistic cache on failed platform writes.
class _RejectedPlatformPrefs implements SharedPreferences {
  String? cached = 'module';
  final String disk = 'module';
  bool throwOnWrite = false;
  int reloads = 0;

  @override
  String? getString(String key) => cached;

  @override
  Future<bool> setString(String key, String value) async {
    cached = value;
    if (throwOnWrite) throw StateError('platform write failed');
    return false;
  }

  @override
  Future<void> reload() async {
    reloads++;
    cached = disk;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProviderContainer _container(SettingsPrefs prefs) => ProviderContainer(
  overrides: [schedulePrefsProvider.overrideWith((_) async => prefs)],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'missing or unknown preference preserves module grouping without writes',
    () async {
      for (final value in <String?>[null, 'unexpected']) {
        final prefs = _ControlledPrefs(<String, Object>{
          SettingsPrefKeys.scheduleGrouping: ?value,
        });
        final container = _container(prefs);
        addTearDown(container.dispose);
        expect(
          await container.read(scheduleGroupingProvider.future),
          ScheduleGrouping.module,
        );
        expect(prefs.writes, isEmpty);
      }
    },
  );

  test('successful save survives a fresh provider container', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = ProviderContainer();
    expect(
      await first.read(scheduleGroupingProvider.future),
      ScheduleGrouping.module,
    );
    expect(
      await first
          .read(scheduleGroupingProvider.notifier)
          .setGrouping(ScheduleGrouping.date),
      isTrue,
    );
    first.dispose();

    final second = ProviderContainer();
    addTearDown(second.dispose);
    expect(
      await second.read(scheduleGroupingProvider.future),
      ScheduleGrouping.date,
    );
    expect(
      (await SharedPreferences.getInstance()).getString(
        SettingsPrefKeys.scheduleGrouping,
      ),
      'date',
    );
  });

  test(
    'failed write keeps saved value and a later retry can persist',
    () async {
      final prefs = _ControlledPrefs()..failWrite = true;
      final container = _container(prefs);
      addTearDown(container.dispose);
      await container.read(scheduleGroupingProvider.future);
      final notifier = container.read(scheduleGroupingProvider.notifier);
      final revision = widgetPreferencesRevision.value;

      expect(await notifier.setGrouping(ScheduleGrouping.date), isFalse);
      expect(widgetPreferencesRevision.value, revision);
      expect(
        container.read(scheduleGroupingProvider).asData?.value,
        ScheduleGrouping.module,
      );
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), isNull);

      prefs.failWrite = false;
      expect(await notifier.setGrouping(ScheduleGrouping.date), isTrue);
      expect(widgetPreferencesRevision.value, revision + 1);
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), 'date');
    },
  );

  test(
    'queued selections keep previous value until each disk write succeeds',
    () async {
      final gate = Completer<void>();
      final prefs = _ControlledPrefs()..writeGate = gate;
      final container = _container(prefs);
      addTearDown(container.dispose);
      await container.read(scheduleGroupingProvider.future);
      final seen = <ScheduleGrouping>[];
      final subscription = container.listen(scheduleGroupingProvider, (
        _,
        next,
      ) {
        if (next.asData != null) seen.add(next.asData!.value);
      });
      addTearDown(subscription.close);
      final notifier = container.read(scheduleGroupingProvider.notifier);
      final first = notifier.setGrouping(ScheduleGrouping.date);
      final second = notifier.setGrouping(ScheduleGrouping.module);
      await Future<void>.delayed(Duration.zero);

      expect(prefs.writes, <String>['date']);
      expect(
        container.read(scheduleGroupingProvider).asData?.value,
        ScheduleGrouping.module,
      );
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), isNull);
      gate.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(prefs.writes, <String>['date', 'module']);
      expect(seen, <ScheduleGrouping>[
        ScheduleGrouping.date,
        ScheduleGrouping.module,
      ]);
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), 'module');
    },
  );

  test('a failed queued selection does not poison subsequent saves', () async {
    final gate = Completer<void>();
    final prefs = _ControlledPrefs()
      ..writeGate = gate
      ..failWrite = true;
    final container = _container(prefs);
    addTearDown(container.dispose);
    await container.read(scheduleGroupingProvider.future);
    final notifier = container.read(scheduleGroupingProvider.notifier);
    final failed = notifier.setGrouping(ScheduleGrouping.date);
    final keepCurrent = notifier.setGrouping(ScheduleGrouping.module);
    gate.complete();
    expect(await failed, isFalse);
    expect(await keepCurrent, isTrue);
    prefs.failWrite = false;
    expect(await notifier.setGrouping(ScheduleGrouping.date), isTrue);
  });

  test(
    'read failure is explicit, never replaced by an in-memory default',
    () async {
      var available = false;
      var loads = 0;
      final persisted = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.scheduleGrouping: 'date',
      });
      final container = ProviderContainer(
        overrides: [
          schedulePrefsProvider.overrideWith((_) async {
            loads++;
            if (!available) throw StateError('storage unavailable');
            return persisted;
          }),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(scheduleGroupingProvider.future),
        throwsStateError,
      );
      expect(container.read(scheduleGroupingProvider).hasError, isTrue);
      expect(container.read(scheduleGroupingProvider).asData, isNull);
      final notifier = container.read(scheduleGroupingProvider.notifier);
      expect(await notifier.setGrouping(ScheduleGrouping.module), isFalse);
      available = true;
      notifier.retry();
      expect(
        await container.read(scheduleGroupingProvider.future),
        ScheduleGrouping.date,
      );
      expect(loads, 2);
    },
  );

  test(
    'a failing value read can retry after the storage adapter recovers',
    () async {
      final prefs = _ControlledPrefs(<String, Object>{
        SettingsPrefKeys.scheduleGrouping: 'date',
      })..failRead = true;
      final container = _container(prefs);
      addTearDown(container.dispose);
      await expectLater(
        container.read(scheduleGroupingProvider.future),
        throwsStateError,
      );
      prefs.failRead = false;
      container.read(scheduleGroupingProvider.notifier).retry();
      expect(
        await container.read(scheduleGroupingProvider.future),
        ScheduleGrouping.date,
      );
    },
  );

  for (final throwOnWrite in <bool>[false, true]) {
    test('platform ${throwOnWrite ? 'exception' : 'false'} is not saved; '
        'speculative cache is reloaded', () async {
      final platform = _RejectedPlatformPrefs()..throwOnWrite = throwOnWrite;
      final prefs = SharedSchedulePrefs(platform);
      final container = _container(prefs);
      addTearDown(container.dispose);
      await container.read(scheduleGroupingProvider.future);
      expect(
        await container
            .read(scheduleGroupingProvider.notifier)
            .setGrouping(ScheduleGrouping.date),
        isFalse,
      );
      expect(platform.reloads, 1);
      expect(platform.cached, 'module');
      expect(
        container.read(scheduleGroupingProvider).asData?.value,
        ScheduleGrouping.module,
      );
    });
  }
}
